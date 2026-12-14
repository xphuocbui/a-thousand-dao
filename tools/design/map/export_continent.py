"""Export the authored continent to the game's data (design/gdd/travel-map.md; design/research/fixed-world-decisions.md).

Reads the approved design data of a continent (design/map/continent-11: regions, great and minor sects, places,
sacred places, sea lanes, teleport arrays, origins and roads.png) and writes one game data file,
assets/data/world_continent.json, that the game loads with ContinentData (src/gameplay/world/continent_data.gd).

Routes are derived here, because places.py saves its roads only as an index image (1 road, 2 trunk road, 3 sea lane):
- road routes: the road network split among the places by nearest place along the road (a Voronoi split by Dijkstra);
  two places are neighbours where their road areas meet, the length is the road distance between them through that
  meeting point, and the kind is "trunk" when both halves run on trunk road;
- a sea lane joins the two ports places.py named, measured along lane tiles from water next to one port to water
  next to the other;
- teleport arrays are listed, not routed (Travel & Map rule 11 sets who may use them and the fee).
Distances are in tiles and km (25 km a tile). Travel time is not computed here: Travel & Map Formula D owns it.

The output is data, not a decision: every name, holder and place was approved by the user (README of the continent).
The ground grid (biome mix, elevation, temperature, rain, features) stays in the index images and is not exported.

Usage:
    python tools/design/map/export_continent.py [--map design/map/continent-11] [--out assets/data/world_continent.json]
"""
import argparse
import heapq
import json
import math
import os
import struct
import sys
import zlib

from collections import deque
from PIL import Image

N8 = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
SETTLED = ("great_seat", "minor_seat", "city", "market", "town", "village", "mine")
SETTLED_WITH_HALLS = ("great_seat", "minor_seat", "sect_hall", "city", "market", "town", "village", "mine")
SEA_BIOME_ID = 18
LAKE_BIOME_ID = 17
RIVER_FEATURE_BIT = 8
ROAD_NONE = 0
ROAD_ROAD = 1
ROAD_TRUNK = 2
ROAD_LANE = 3


def _flat_pixels(im):
    return list(im.get_flattened_data()) if hasattr(im, "get_flattened_data") else list(im.getdata())


GRID_MAGIC = b"DAOGRID1"


def write_grid(m, roads, w, h, out_path):
    """The tile grid as a binary file the game reads exactly (Godot would import a PNG as a texture, and 16-bit values
    would not survive): "DAOGRID1", u16 width, u16 height, u16 layer count, then per layer a 4-byte tag, u8 bytes a
    value, u8 signed, u32 raw length, u32 compressed length and the zlib-compressed values in row order, little-endian.
    Layers: BIO1-3 the tile's biome ids largest first (255 none), SHR1-3 their shares in %, MAIN the main biome (sea when
    sea is half the tile or more), ELEV metres (signed), TEMP (annual mean C + 50) x 2, RAIN annual mm, FEAT feature
    bits, ROAD 0 none / 1 road / 2 trunk / 3 sea lane, REGN region id (0 sea)."""
    base = os.path.join(m, "base")
    mix_b = Image.open(os.path.join(base, "mix_biome.png")).convert("RGB")
    mix_s = Image.open(os.path.join(base, "mix_share.png")).convert("RGB")
    mb, ms = _flat_pixels(mix_b), _flat_pixels(mix_s)
    layers = []
    for k in range(3):
        layers.append((b"BIO%d" % (k + 1), 1, 0, [v[k] for v in mb]))
    for k in range(3):
        layers.append((b"SHR%d" % (k + 1), 1, 0, [v[k] for v in ms]))
    layers.append((b"MAIN", 1, 0, _flat_pixels(Image.open(os.path.join(base, "biome.png")))))
    layers.append((b"ELEV", 2, 1, [v - 10000 for v in _flat_pixels(Image.open(os.path.join(base, "elevation.png")))]))
    layers.append((b"TEMP", 1, 0, _flat_pixels(Image.open(os.path.join(base, "temperature.png")))))
    layers.append((b"RAIN", 2, 0, _flat_pixels(Image.open(os.path.join(base, "rainfall.png")))))
    layers.append((b"FEAT", 2, 0, _flat_pixels(Image.open(os.path.join(base, "features.png")))))
    layers.append((b"ROAD", 1, 0, roads))
    layers.append((b"REGN", 1, 0, _flat_pixels(Image.open(os.path.join(m, "regions.png")))))
    blob = bytearray(GRID_MAGIC + struct.pack("<HHH", w, h, len(layers)))
    for tag, nb, signed, vals in layers:
        assert len(vals) == w * h, tag
        fmt = {(1, 0): "B", (2, 0): "H", (2, 1): "h"}[(nb, signed)]
        raw = struct.pack("<%d%s" % (len(vals), fmt), *vals)
        comp = zlib.compress(raw, 9)
        blob += tag + struct.pack("<BBII", nb, signed, len(raw), len(comp)) + comp
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as fh:
        fh.write(blob)
    return len(blob)


def load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def track_routes(places, routes, m, travel, w, h):
    """Tracks (user decisions 2026-11-24, provinces-v2): a new settlement or mine with no route walks to the nearest
    place already on the network, along the cheapest land path walked at the wilderness speed over the full terrain
    cost (Formula D's c_wild x speed.road / speed.wilderness on the route scale), so it joins the route graph (place links); the map's tile travel reaches it either way. Each joins the network once tracked, so a later one may
    walk to it. Sea and lakes are walked around; a place on a landmass with no network stays without a route.
    Returns [(a_id, b_id, tiles, cost)]."""
    scale = float(travel["speed"]["road"]) / float(travel["speed"]["wilderness"])   # a track is walked, not ridden
    cw = [c * scale for c in road_tile_costs(m, dict(travel, road_terrain_share=1.0), w, h)]
    land, _ = PL_pixels(os.path.join(m, "regions.png"))
    lake_id = int(next(k for k, v in load(os.path.join(m, "base", "meta.json"))["legend"]["biome_ids"].items() if v == "lake"))
    main_b = _flat_pixels(Image.open(os.path.join(m, "base", "biome.png")))
    ok = [land[i] > 0 and main_b[i] != lake_id for i in range(w * h)]
    on_net = set()
    for r in routes:
        on_net.add(r["a"])
        on_net.add(r["b"])
    at = {}
    for p in places:
        if p["id"] in on_net:
            at.setdefault(p["tile"][1] * w + p["tile"][0], p["id"])
    out = []
    todo = [p for p in places if p.get("v2_slot") and p["kind"] in SETTLED and p["id"] not in on_net]
    for p in sorted(todo, key=lambda q: q["id"]):
        x0, y0 = p["tile"]
        i0 = y0 * w + x0
        best = {i0: 0.0}
        tl = {i0: 0.0}
        pq = [(0.0, i0)]
        hit = None
        while pq:
            c, i = heapq.heappop(pq)
            if c > best.get(i, float("inf")) or c > 1200:
                continue
            if i in at and at[i] != p["id"]:
                hit = (at[i], tl[i], c)
                break
            x, y = i % w, i // w
            for dx, dy in N8:
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    j = ny * w + nx
                    if not ok[j]:
                        continue
                    d = 1.4142 if dx and dy else 1.0
                    nc = c + d * cw[j]
                    if nc < best.get(j, float("inf")):
                        best[j] = nc
                        tl[j] = tl[i] + d
                        heapq.heappush(pq, (nc, j))
        if hit:
            out.append((min(p["id"], hit[0]), max(p["id"], hit[0]), hit[1], hit[2]))
            at.setdefault(i0, p["id"])
    return out


def apply_seat_moves(m, places):
    """The world-depth seat moves (seat_moves.json, user rulings 2026-11-25/26; Travel & Map rule 6 "Sect halls",
    Provinces rule 2a, World Generation rule 16): each moved sect's new seat place becomes its great or minor seat under
    the seat's names, keeping its own name as former_name and a production site's kind as site_kind; the old seat
    becomes a sect_hall under the name its page gives, keeping the seat's name as former_name. Applied after every
    place is appended (ids are positional) and before seats, origins and routes are read. Returns the moves."""
    path = os.path.join(m, "seat_moves.json")
    if not os.path.exists(path):
        return []
    moves = load(path)["moves"]
    by_id = {p["id"]: p for p in places}
    for mv in moves:
        old, new = by_id[mv["from"]], by_id[mv["to"]]
        if old.get("key") != mv["sect"] or old["kind"] not in ("great_seat", "minor_seat"):
            raise SystemExit("seat_moves.json: place %s is not %s's seat" % (mv["from"], mv["sect"]))
        if new.get("key"):
            raise SystemExit("seat_moves.json: place %s already holds a sect seat" % mv["to"])
        seat_kind = old["kind"]
        hall = mv["old_becomes"]
        if new["kind"] not in ("ruin", "peak"):
            new["site_kind"] = new["kind"]   # Travel & Map rule 6: a production site keeps its good as the seat's site
        new["former_name"] = new["name"]
        for k in ("name_han", "gloss"):
            new.pop(k, None)
            if old.get(k):
                new[k] = old[k]
        new.update({"kind": seat_kind, "key": mv["sect"], "name": old["name"], "holder": mv["sect"],
                    "seat_moved": int(mv["year"])})
        old.pop("key", None)
        old["former_name"] = old["name"]
        old.update({"kind": "sect_hall", "name": hall["name_hv"], "holder": mv["sect"], "hall_of": mv["sect"]})
        for k in ("name_han", "gloss"):
            old.pop(k, None)
            if hall.get(k):
                old[k] = hall[k]
    return moves


def land_path(a, b, cw, ok, w, h, path=None):
    """The cheapest path from place a to place b over the tiles [ok] allows (Formula D's walking cost, as track_routes):
    (tiles, cost), or None when no path joins them. With a list [path], the tile indices walked are appended to it."""
    i0, goal = a["tile"][1] * w + a["tile"][0], b["tile"][1] * w + b["tile"][0]
    best, tl, pq, prev = {i0: 0.0}, {i0: 0.0}, [(0.0, i0)], {}
    while pq:
        c, i = heapq.heappop(pq)
        if i == goal:
            if path is not None:
                while i in prev:
                    path.append(i)
                    i = prev[i]
                path.append(i0)
            return tl[goal], c
        if c > best.get(i, float("inf")):
            continue
        x, y = i % w, i // w
        for dx, dy in N8:
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h:
                j = ny * w + nx
                if not ok[j] and j != goal:
                    continue
                d = 1.4142 if dx and dy else 1.0
                nc = c + d * cw[j]
                if nc < best.get(j, float("inf")):
                    best[j], tl[j], prev[j] = nc, tl[i] + d, i
                    heapq.heappush(pq, (nc, j))
    return None


def seat_move_routes(moves, places, routes, m, travel, w, h):
    """The routes each seat_moves.json row names (a track walked, or a road ridden where the page says road), measured
    along the cheapest land path; a new seat still off the network then takes a track to its nearest routed place (as
    track_routes). Returns route records."""
    if not moves:
        return [], []
    by_id = {p["id"]: p for p in places}
    road_cw = road_tile_costs(m, travel, w, h)
    scale = float(travel["speed"]["road"]) / float(travel["speed"]["wilderness"])
    walk_cw = [c * scale for c in road_tile_costs(m, dict(travel, road_terrain_share=1.0), w, h)]
    land, _ = PL_pixels(os.path.join(m, "regions.png"))
    lake_id = int(next(k for k, v in load(os.path.join(m, "base", "meta.json"))["legend"]["biome_ids"].items() if v == "lake"))
    main_b = _flat_pixels(Image.open(os.path.join(m, "base", "biome.png")))
    # a seat route may cross a lake (by boat or on the ice: Lễ Tuyền's lake seat, 193); never the sea, which takes a lane
    ok = [land[i] > 0 for i in range(w * h)]
    water = [land[i] == 0 or main_b[i] == lake_id for i in range(w * h)]
    have = {(r["a"], r["b"]): r["kind"] for r in routes}
    out, lane_tiles = [], []
    for mv in moves:
        for r in mv.get("routes", []):
            a, b = sorted((r["a"], r["b"]))
            if (a, b) in have and not (r["kind"] == "road" and have[(a, b)] == "track"):
                continue
            if r["kind"] == "lane":   # a sea lane: measured along the water, Formula D's c_t = 1 at sea
                tiles = []
                got = land_path(by_id[a], by_id[b], [1.0] * (w * h), water, w, h, tiles)
                got = (got[0], got[0]) if got else None
                lane_tiles.extend(i for i in tiles if water[i])
            else:
                got = land_path(by_id[a], by_id[b], road_cw if r["kind"] == "road" else walk_cw, ok, w, h)
            if got is None:
                raise SystemExit("seat_moves.json: no %s path from %s to %s" % ("water" if r["kind"] == "lane" else "land", a, b))
            out.append({"a": a, "b": b, "kind": r["kind"], "tiles": got[0], "cost": got[1]})
            have[(a, b)] = r["kind"]
    # every new seat must reach the main network (the component of the first settled place), not only some route
    nb = {}
    for r in list(routes) + out:
        nb.setdefault(r["a"], set()).add(r["b"])
        nb.setdefault(r["b"], set()).add(r["a"])
    first = min(p["id"] for p in places if p["kind"] in SETTLED and p["id"] in nb)
    main, todo = {first}, [first]
    while todo:
        for y in nb.get(todo.pop(), ()):
            if y not in main:
                main.add(y)
                todo.append(y)
    on_net = main
    for mv in moves:
        if mv["to"] in on_net:
            continue
        seat = by_id[mv["to"]]
        best = None
        for q in places:
            if q["id"] in on_net and q["region"] == seat["region"]:
                got = land_path(seat, q, walk_cw, ok, w, h)
                if got and (best is None or got[1] < best[2]):
                    best = (q["id"], got[0], got[1])
        if best is None:
            raise SystemExit("seat_moves.json: %s's new seat %s cannot reach the network" % (mv["sect"], mv["to"]))
        a, b = sorted((mv["to"], best[0]))
        out.append({"a": a, "b": b, "kind": "track", "tiles": best[1], "cost": best[2]})
        on_net.add(mv["to"])
    return out, lane_tiles


def PL_pixels(path):
    im = Image.open(path)
    return _flat_pixels(im), im.size


def road_tile_costs(m, travel, w, h):
    """Travel & Map Formula D's road c_t per tile: 1 + r_share x (c_wild - 1), with c_wild the share-weighted biome
    cost of the tile's land parts (lake and sea parts are walked around and left out of the weights)."""
    legend = load(os.path.join(m, "base", "meta.json"))["legend"]["biome_ids"]
    cost = travel["biome_cost"]
    r_share = float(travel["road_terrain_share"])
    ids = Image.open(os.path.join(m, "base", "mix_biome.png")).convert("RGB").load()
    shares = Image.open(os.path.join(m, "base", "mix_share.png")).convert("RGB").load()
    out = [1.0] * (w * h)
    for y in range(h):
        for x in range(w):
            num = den = 0.0
            for b, sh in zip(ids[x, y], shares[x, y]):
                if b == 255 or sh == 0:
                    continue
                name = legend.get(str(b), "")
                if name in cost:
                    num += sh * float(cost[name])
                    den += sh
            c_wild = num / den if den > 0 else 1.0
            out[y * w + x] = 1.0 + r_share * (c_wild - 1.0)
    return out


def road_routes(roads, w, h, places, ct=None, cw=None):
    """Road links between neighbouring places: a Dijkstra over road tiles (8 neighbours; a diagonal step counts sqrt 2
    tiles) from every place at once gives each road tile to its nearest place, and two places are joined where their
    road areas meet, with length = distance to the meeting tiles from each side plus the step between them. A place
    whose tile is off the road starts from its nearest road tile within 4 tiles, that far along. A link is "trunk" when
    both sides' paths to the meeting point run on trunk road. With [ct] (road c_t per tile) the split and the lengths are
    by travel cost (each step costs its length times the entered tile's c_t), and the tile length is tracked beside it.
    Returns {(a_id, b_id): (tiles, all_trunk, cost)}, a_id < b_id."""
    def is_road(i):
        return roads[i] in (1, 2)
    best = {}
    tl = {}
    owner = {}
    trunk = {}
    pq = []
    step_c = (lambda j, d: d * ct[j]) if ct is not None else (lambda j, d: d)
    for p in places:
        x0, y0 = p["tile"]
        i0 = y0 * w + x0
        seeds = []
        if is_road(i0):
            seeds = [(0.0, i0)]
        else:
            for y in range(y0 - 4, y0 + 5):
                for x in range(x0 - 4, x0 + 5):
                    if 0 <= x < w and 0 <= y < h and is_road(y * w + x):
                        seeds.append((math.dist((x, y), (x0, y0)), y * w + x))
            seeds = sorted(seeds)[:1]
        for d0, i in seeds:
            # a provinces-v2 place walks its off-road start at the full terrain cost (cw), so its route is never
            # quicker than the tile path; the authored places keep their old reading (cost = distance)
            c = d0 * cw[i0] if (cw is not None and p.get("v2_slot")) else d0
            if c < best.get(i, float("inf")):
                best[i] = c
                tl[i] = d0
                owner[i] = p["id"]
                trunk[i] = roads[i] == 2
                heapq.heappush(pq, (c, i))
    while pq:
        c, i = heapq.heappop(pq)
        if c > best[i]:
            continue
        x, y = i % w, i // w
        for ox, oy in N8:
            nx, ny = x + ox, y + oy
            if 0 <= nx < w and 0 <= ny < h:
                j = ny * w + nx
                if not is_road(j):
                    continue
                d = math.sqrt(2.0) if ox and oy else 1.0
                nc = c + step_c(j, d)
                if nc < best.get(j, float("inf")):
                    best[j] = nc
                    tl[j] = tl[i] + d
                    owner[j] = owner[i]
                    trunk[j] = trunk[i] and roads[j] == 2
                    heapq.heappush(pq, (nc, j))
    out = {}
    for i, a in owner.items():
        x, y = i % w, i // w
        for ox, oy in N8:
            nx, ny = x + ox, y + oy
            if 0 <= nx < w and 0 <= ny < h:
                j = ny * w + nx
                b = owner.get(j)
                if b is None or b == a:
                    continue
                d = math.sqrt(2.0) if ox and oy else 1.0
                cost = best[i] + best[j] + step_c(j, d)
                key = (min(a, b), max(a, b))
                t = trunk[i] and trunk[j]
                if key not in out or cost < out[key][2]:
                    out[key] = (tl[i] + tl[j] + d, t, cost)
    return out


def lane_length(roads, w, h, a, b):
    """Tiles along sea-lane tiles (3) from water next to port a to water next to port b (None if not joined)."""
    def docks(p):
        x0, y0 = p["tile"]
        return {(y * w + x) for x in range(x0 - 2, x0 + 3) for y in range(y0 - 2, y0 + 3)
                if 0 <= x < w and 0 <= y < h and roads[y * w + x] == 3}
    starts, goals = docks(a), docks(b)
    if not starts or not goals:
        return None
    best = {s: 0.0 for s in starts}
    pq = [(0.0, s) for s in starts]
    heapq.heapify(pq)
    while pq:
        c, i = heapq.heappop(pq)
        if c > best[i]:
            continue
        if i in goals:
            return c
        x, y = i % w, i // w
        for ox, oy in N8:
            nx, ny = x + ox, y + oy
            if 0 <= nx < w and 0 <= ny < h:
                j = ny * w + nx
                if roads[j] != 3:
                    continue
                nc = c + (math.sqrt(2.0) if ox and oy else 1.0)
                if nc < best.get(j, float("inf")):
                    best[j] = nc
                    heapq.heappush(pq, (nc, j))
    return None


def read_grid(path):
    """Parses a DAOGRID1 binary file (matching ContinentGrid._parse_file) and returns (w, h, layers_dict)."""
    with open(path, "rb") as fh:
        buf = fh.read()
    if len(buf) < 14 or buf[:8] != GRID_MAGIC:
        raise ValueError("%s: invalid DAOGRID1 header" % path)
    w, h, n_layers = struct.unpack("<HHH", buf[8:14])
    layers = {}
    at = 14
    for _ in range(n_layers):
        if at + 14 > len(buf):
            raise ValueError("%s: truncated layer header" % path)
        tag = buf[at:at + 4].decode("ascii")
        nb, signed, raw_len, comp_len = struct.unpack("<BBII", buf[at + 4:at + 14])
        at += 14
        if at + comp_len > len(buf):
            raise ValueError("%s: truncated layer %s" % (path, tag))
        raw = zlib.decompress(buf[at:at + comp_len])
        at += comp_len
        if len(raw) != raw_len or raw_len != w * h * nb:
            raise ValueError("%s: layer %s raw_len mismatch (%d vs %d)" % (path, tag, len(raw), w * h * nb))
        fmt = {(1, 0): "B", (2, 0): "H", (2, 1): "h"}[(nb, signed)]
        layers[tag] = struct.unpack("<%d%s" % (w * h, fmt), raw)
    return w, h, layers


def water_lane_path(pa, pb, water, w, h):
    """Shortest 8-neighbour water path between places pa and pb (sqrt(2) diagonal, 1.0 cardinal).
    Returns (distance_tiles, tile_indices) or None if no water path directly reaches both tiles."""
    i0 = pa["tile"][1] * w + pa["tile"][0]
    goal = pb["tile"][1] * w + pb["tile"][0]
    best = {i0: 0.0}
    prev = {}
    pq = [(0.0, i0)]
    while pq:
        c, i = heapq.heappop(pq)
        if i == goal:
            path = []
            cur = i
            while cur in prev:
                path.append(cur)
                cur = prev[cur]
            path.append(i0)
            path.reverse()
            return c, path
        if c > best.get(i, float("inf")):
            continue
        x, y = i % w, i // w
        for dx, dy in N8:
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h:
                j = ny * w + nx
                if not water[j] and j != goal:
                    continue
                d = math.sqrt(2.0) if dx and dy else 1.0
                nc = c + d
                if nc < best.get(j, float("inf")):
                    best[j] = nc
                    prev[j] = i
                    heapq.heappush(pq, (nc, j))
    return None


def apply_route_overrides(overrides_path, places, routes, roads, m, travel, km_per_tile, w, h):
    """Applies committed connectivity route overrides (design/map/continent-11/route_overrides.json) AFTER
    seat_move_routes and BEFORE merge_route_names, and deterministically rasterizes sea lanes into roads[].

    Supported rasterize modes:
    - 'sea_lane': traces shortest pure-water path and burns ROAD_LANE (3) on water tiles where roads[i] == 0
      (never overwriting ROAD_ROAD/ROAD_TRUNK or land tiles), matching seat_move_routes.
    - 'existing_sea_lane': reuses an existing roads.png sea lane adjacent to an inland island shore.
    - 'land_track': verifies a passable overland path exists; leaves roads[] unchanged (walked at wilderness speed).
    - 'graph_only_ferry': intentionally unrasterized open-sea ferry lane (explicitly tracked for --audit).

    Returns (added_count, newly_burned_tile_count, graph_only_ferry_pairs)."""
    if not overrides_path or not os.path.exists(overrides_path):
        return 0, 0, []
    doc = load(overrides_path)
    entries = doc.get("routes", [])
    if not isinstance(entries, list):
        raise SystemExit("route_overrides.json: 'routes' must be a list")
    by_id = {p["id"]: p for p in places}
    existing_keys = {(int(r["a"]), int(r["b"]), str(r["kind"])) for r in routes}
    land, _ = PL_pixels(os.path.join(m, "regions.png"))
    lake_id = int(next(k for k, v in load(os.path.join(m, "base", "meta.json"))["legend"]["biome_ids"].items() if v == "lake"))
    main_b = _flat_pixels(Image.open(os.path.join(m, "base", "biome.png")))
    ok_land = [land[i] > 0 for i in range(w * h)]
    water = [land[i] == 0 or main_b[i] == lake_id for i in range(w * h)]
    scale = float(travel["speed"]["road"]) / float(travel["speed"]["wilderness"])
    walk_cw = [c * scale for c in road_tile_costs(m, dict(travel, road_terrain_share=1.0), w, h)]
    burned = 0
    graph_only_ferries = []
    valid_modes = ("sea_lane", "existing_sea_lane", "land_track", "graph_only_ferry")
    for row in entries:
        a_id, b_id = sorted((int(row["a"]), int(row["b"])))
        kind = str(row["kind"])
        rast = str(row.get("rasterize", ""))
        if rast not in valid_modes:
            raise SystemExit("route_overrides.json: invalid rasterize mode '%s' for (%d, %d)" % (rast, a_id, b_id))
        if a_id not in by_id or b_id not in by_id:
            raise SystemExit("route_overrides.json: unknown place id in (%d, %d)" % (a_id, b_id))
        key = (a_id, b_id, kind)
        if key in existing_keys:
            raise SystemExit("route_overrides.json: duplicate route %s already generated" % (key,))
        pa, pb = by_id[a_id], by_id[b_id]
        tiles_val = float(row["tiles"])
        km_val = float(row["km"])
        cost_val = float(row["cost"])
        if rast == "sea_lane":
            got = water_lane_path(pa, pb, water, w, h)
            if got is None:
                raise SystemExit("route_overrides.json: no water path for sea_lane (%d, %d)" % (a_id, b_id))
            dist, path = got
            if abs(round(dist, 3) - tiles_val) > 0.002:
                raise SystemExit("route_overrides.json: sea_lane (%d, %d) tiles mismatch (traced %.3f vs declared %.3f)"
                                 % (a_id, b_id, dist, tiles_val))
            for i in path:
                if water[i] and roads[i] == ROAD_NONE:
                    roads[i] = ROAD_LANE
                    burned += 1
        elif rast == "land_track":
            got = land_path(pa, pb, walk_cw, ok_land, w, h)
            if got is None:
                raise SystemExit("route_overrides.json: no land path for land_track (%d, %d)" % (a_id, b_id))
            if abs(round(got[0], 3) - tiles_val) > 0.002:
                raise SystemExit("route_overrides.json: land_track (%d, %d) tiles mismatch (traced %.3f vs declared %.3f)"
                                 % (a_id, b_id, got[0], tiles_val))
        elif rast == "graph_only_ferry":
            graph_only_ferries.append((a_id, b_id))
        routes.append({
            "a": a_id,
            "b": b_id,
            "kind": kind,
            "tiles": round(tiles_val, 3),
            "km": round(km_val, 1),
            "cost": round(cost_val, 3),
        })
        existing_keys.add(key)
    return len(entries), burned, graph_only_ferries


def merge_route_names(routes, path):
    """Merges authored named-route metadata (design/world/route_names.json) into exported routes AFTER all
    route generation and seat-move replacements. Fails export if any named pair is missing or duplicated."""
    if not path or not os.path.exists(path):
        raise SystemExit("route_names.json missing at %s" % path)
    doc = load(path)
    entries = doc.get("routes", [])
    if not isinstance(entries, list) or not entries:
        raise SystemExit("route_names.json: 'routes' must be a non-empty list")
    by_pair = {}
    dup_exported = []
    for r in routes:
        pair = (min(int(r["a"]), int(r["b"])), max(int(r["a"]), int(r["b"])))
        if pair in by_pair:
            dup_exported.append(pair)
        by_pair.setdefault(pair, []).append(r)
    seen_pairs = set()
    seen_ids = set()
    for row in entries:
        pair = (min(int(row["a"]), int(row["b"])), max(int(row["a"]), int(row["b"])))
        rid = str(row.get("id", "")).strip()
        if not rid:
            raise SystemExit("route_names.json: empty route id for pair %s" % (pair,))
        if rid in seen_ids:
            raise SystemExit("route_names.json: duplicate route id '%s'" % rid)
        seen_ids.add(rid)
        if pair in seen_pairs:
            raise SystemExit("route_names.json: duplicate route pair %s (id '%s')" % (pair, rid))
        seen_pairs.add(pair)
        hits = by_pair.get(pair, [])
        if not hits:
            raise SystemExit("route_names.json: named pair %s (id '%s') missing from exported routes" % (pair, rid))
        if len(hits) > 1:
            raise SystemExit("route_names.json: named pair %s (id '%s') duplicated in exported routes (%d matches)" % (pair, rid, len(hits)))
        target = hits[0]
        target["id"] = rid
        target["name"] = str(row["name"])
        target["name_han"] = str(row["name_han"])
        target["lore"] = str(row["lore"])
    return len(entries)


def _source_input_paths(map_dir, route_names_path, route_overrides_path, repo_root):
    """Collects the design/ source inputs read by export_continent so the overwrite guard can compare mtimes."""
    paths = []
    for name in (
        "places.json",
        "regions.json",
        "politics_proposal.json",
        "minor_sects.json",
        "sacred.json",
        "origins_proposal.json",
        "route_overrides.json",
        "roads.png",
        "regions.png",
        "history_places.json",
        "sites.json",
        "provinces_v2_places.json",
        "seat_moves.json",
        "mine_resources.json",
        "land_qi.json",
    ):
        p = os.path.join(map_dir, name)
        if os.path.exists(p):
            paths.append(p)
    base_dir = os.path.join(map_dir, "base")
    for name in (
        "meta.json",
        "biome.png",
        "mix_biome.png",
        "mix_share.png",
        "elevation.png",
        "temperature.png",
        "rainfall.png",
        "features.png",
    ):
        p = os.path.join(base_dir, name)
        if os.path.exists(p):
            paths.append(p)
    seats_path = os.path.join(repo_root, "design", "world", "depth", "seats.json")
    for extra in (route_names_path, route_overrides_path, seats_path):
        if extra and os.path.exists(extra) and extra not in paths:
            paths.append(extra)
    return paths


EXPORTER_PLACE_KEYS = frozenset({
    "array",
    "biome",
    "coast",
    "danger",
    "density",
    "elevation_km",
    "former",
    "former_name",
    "founded",
    "gloss",
    "hall_of",
    "holder",
    "id",
    "key",
    "kind",
    "livability",
    "lived",
    "name",
    "name_han",
    "no_site",
    "note",
    "on_road",
    "port",
    "province",
    "qi",
    "region",
    "resource",
    "river",
    "seat_moved",
    "site_grade",
    "site_kind",
    "territory",
    "tile",
    "v2_slot",
})


def check_target_preserves_hand_edits(out_path, out_doc):
    """Refuses to overwrite out_path when the existing JSON carries live Phase A-D keys outside the exporter's
    inputs (e.g. 'features', place 'black_market*' fields, or sect seat_region/alignment edits) unless --force."""
    if not os.path.exists(out_path):
        return True, ""
    cur = load(out_path)
    missing_top = sorted(k for k in cur.keys() if k not in out_doc and k != "map_version")
    dropped_place_keys = set()
    removed_places_with_hand_edits = []
    cur_places = {p["id"]: p for p in cur.get("places", [])}
    out_places = {p["id"]: p for p in out_doc.get("places", [])}
    for pid, p in out_places.items():
        cp = cur_places.get(pid)
        if cp:
            for k in cp:
                if k not in p:
                    dropped_place_keys.add(k)
    for pid, cp in sorted(cur_places.items()):
        if pid not in out_places:
            extra_keys = [k for k in cp if k not in EXPORTER_PLACE_KEYS]
            if extra_keys:
                dropped_place_keys.update(extra_keys)
                removed_places_with_hand_edits.append(pid)
    if missing_top or dropped_place_keys or removed_places_with_hand_edits:
        details = "top-level: %s; place keys: %s" % (missing_top, sorted(dropped_place_keys))
        if removed_places_with_hand_edits:
            details += "; removed places with hand-authored keys: %s" % removed_places_with_hand_edits
        msg = (
            "REFUSED: target '%s' contains hand-authored keys not produced by current design inputs "
            "(%s). Pass --grid-only to regenerate only the binary grid, or --force to overwrite."
            % (out_path, details)
        )
        return False, msg
    return True, ""


def _graph_settled_components(places, routes):
    """Returns (settled_ids, components_list) for the route graph over SETTLED_WITH_HALLS."""
    settled_ids = sorted(p["id"] for p in places if p["kind"] in SETTLED_WITH_HALLS)
    settled_set = set(settled_ids)
    adj = {}
    for r in routes:
        a_id, b_id = int(r["a"]), int(r["b"])
        adj.setdefault(a_id, set()).add(b_id)
        adj.setdefault(b_id, set()).add(a_id)
    seen = set()
    comps = []
    for sid in settled_ids:
        if sid in seen:
            continue
        q = deque([sid])
        seen.add(sid)
        comp_settled = []
        while q:
            u = q.popleft()
            if u in settled_set:
                comp_settled.append(u)
            for v in adj.get(u, ()):
                if v not in seen:
                    seen.add(v)
                    q.append(v)
        comps.append(sorted(comp_settled))
    comps.sort(key=len, reverse=True)
    return settled_ids, comps


def _grid_settled_reachability(places, grid_w, grid_h, layers):
    """Replicates TravelGrid (src/gameplay/world/travel_grid.gd:102, 227-241) 8-neighbour passability flood fill
    and returns (main_component_size, settled_in_main, settled_outside_main)."""
    bio1, bio2, bio3 = layers["BIO1"], layers["BIO2"], layers["BIO3"]
    shr1, shr2, shr3 = layers["SHR1"], layers["SHR2"], layers["SHR3"]
    main_d = layers["MAIN"]
    road_d = layers["ROAD"]
    feat_d = layers["FEAT"]
    n = grid_w * grid_h
    place_tiles = {p["tile"][1] * grid_w + p["tile"][0] for p in places}
    mode = [0] * n
    for i in range(n):
        wt = 0
        if shr1[i] > 0 and bio1[i] not in (SEA_BIOME_ID, LAKE_BIOME_ID, 255):
            wt += shr1[i]
        if shr2[i] > 0 and bio2[i] not in (SEA_BIOME_ID, LAKE_BIOME_ID, 255):
            wt += shr2[i]
        if shr3[i] > 0 and bio3[i] not in (SEA_BIOME_ID, LAKE_BIOME_ID, 255):
            wt += shr3[i]
        rd = road_d[i]
        mn = main_d[i]
        if rd == ROAD_LANE:
            mode[i] = 4
        elif rd in (ROAD_ROAD, ROAD_TRUNK):
            mode[i] = 2
        elif (feat_d[i] & RIVER_FEATURE_BIT) != 0 or mn == LAKE_BIOME_ID:
            mode[i] = 3
        elif mn == SEA_BIOME_ID or wt <= 0:
            mode[i] = 1 if i in place_tiles else 0
        else:
            mode[i] = 1
    comp = [-1] * n
    comp_sizes = []
    cid = 0
    for i in range(n):
        if mode[i] == 0 or comp[i] != -1:
            continue
        q = deque([i])
        comp[i] = cid
        sz = 0
        while q:
            u = q.popleft()
            sz += 1
            ux, uy = u % grid_w, u // grid_w
            for dx, dy in N8:
                nx, ny = ux + dx, uy + dy
                if 0 <= nx < grid_w and 0 <= ny < grid_h:
                    v = ny * grid_w + nx
                    if mode[v] != 0 and comp[v] == -1:
                        comp[v] = cid
                        q.append(v)
        comp_sizes.append(sz)
        cid += 1
    main_comp = max(range(len(comp_sizes)), key=lambda c: comp_sizes[c])
    in_main, out_main = [], []
    for p in sorted(places, key=lambda q: q["id"]):
        if p["kind"] not in SETTLED_WITH_HALLS:
            continue
        idx = p["tile"][1] * grid_w + p["tile"][0]
        if comp[idx] == main_comp:
            in_main.append(p["id"])
        else:
            out_main.append(p["id"])
    return comp_sizes[main_comp], in_main, out_main


def run_audit(out_doc, expected_roads, w, h, out_path, grid_path, rn_path, graph_only_ferries, unresolved):
    """Non-writing audit verifying origins sync, 636-node graph connectivity, 28 named routes, and
    continent_11_grid.bin raster parity + TravelGrid reachability. Returns (ok, report_dict, errors_list)."""
    errors = []
    if not os.path.exists(out_path):
        errors.append("missing target JSON: %s" % out_path)
        return False, {"ok": False, "errors": errors}, errors
    if not os.path.exists(grid_path):
        errors.append("missing target grid: %s" % grid_path)
        return False, {"ok": False, "errors": errors}, errors
    cur = load(out_path)

    # 1. Origins sync (50 active sect origins + tan_tu + gia_toc)
    gen_tm = out_doc["origins"].get("tong_mon", {}).get("choices", [])
    cur_tm = cur.get("origins", {}).get("tong_mon", {}).get("choices", [])
    if len(gen_tm) != 50:
        errors.append("origins_proposal.json tong_mon choices=%d (expected 50)" % len(gen_tm))
    if len(cur_tm) != 50:
        errors.append("world_continent.json tong_mon choices=%d (expected 50)" % len(cur_tm))
    if out_doc["origins"] != cur.get("origins"):
        errors.append("origins_proposal.json origins differ from world_continent.json origins")
    if out_doc["origin_homes"] != cur.get("origin_homes"):
        errors.append("derived origin_homes differ from world_continent.json origin_homes")
    if unresolved:
        errors.append("unresolved origin homes: %s" % (unresolved,))

    # 2. Route graph reproducibility & 636 settled nodes in 1 connected component
    gen_routes = out_doc["routes"]
    cur_routes = cur.get("routes", [])
    gen_map = {(int(r["a"]), int(r["b"]), str(r["kind"])): r for r in gen_routes}
    cur_map = {(int(r["a"]), int(r["b"]), str(r["kind"])): r for r in cur_routes}
    if len(gen_routes) != len(gen_map):
        errors.append("duplicate (a, b, kind) in generated routes (%d vs %d)" % (len(gen_routes), len(gen_map)))
    if len(cur_routes) != len(cur_map):
        errors.append("duplicate (a, b, kind) in world_continent.json routes (%d vs %d)" % (len(cur_routes), len(cur_map)))
    missing_in_gen = sorted(cur_map.keys() - gen_map.keys())
    extra_in_gen = sorted(gen_map.keys() - cur_map.keys())
    route_diffs = [k for k in sorted(cur_map.keys() & gen_map.keys()) if cur_map[k] != gen_map[k]]
    if missing_in_gen:
        errors.append("routes in world_continent.json missing from exporter: %s" % (missing_in_gen[:5],))
    if extra_in_gen:
        errors.append("extra routes in exporter not in world_continent.json: %s" % (extra_in_gen[:5],))
    if route_diffs:
        errors.append("routes differing between exporter and world_continent.json: %d (first: %s)" % (len(route_diffs), route_diffs[0]))

    settled_ids, gen_comps = _graph_settled_components(out_doc["places"], gen_routes)
    cur_settled_ids, cur_comps = _graph_settled_components(cur.get("places", []), cur_routes)
    if len(settled_ids) != 636 or len(cur_settled_ids) != 636:
        errors.append("settled node count mismatch (exporter=%d, world_continent=%d, expected 636)" % (len(settled_ids), len(cur_settled_ids)))
    if len(gen_comps) != 1:
        errors.append("exporter route graph settled components=%d (expected 1)" % len(gen_comps))
    if len(cur_comps) != 1:
        errors.append("world_continent.json route graph settled components=%d (expected 1)" % len(cur_comps))

    # 3. Named routes (28 records: id, name, name_han, lore)
    rn_doc = load(rn_path)
    expected_named = len(rn_doc.get("routes", []))
    gen_named = {(int(r["a"]), int(r["b"])): {k: r.get(k) for k in ("id", "name", "name_han", "lore")} for r in gen_routes if "id" in r}
    cur_named = {(int(r["a"]), int(r["b"])): {k: r.get(k) for k in ("id", "name", "name_han", "lore")} for r in cur_routes if "id" in r}
    if len(gen_named) != 28 or len(cur_named) != 28 or expected_named != 28:
        errors.append("named routes count mismatch (source=%d, exporter=%d, world_continent=%d, expected 28)" % (expected_named, len(gen_named), len(cur_named)))
    if gen_named != cur_named:
        errors.append("named route metadata differs between exporter and world_continent.json")
    for pair, meta in cur_named.items():
        for field in ("id", "name", "name_han", "lore"):
            if not str(meta.get(field, "")).strip():
                errors.append("named route %s has empty '%s'" % (pair, field))

    # 4. Grid raster parity & TravelGrid reachability
    gw, gh, layers = read_grid(grid_path)
    if (gw, gh) != (w, h):
        errors.append("grid dimensions %dx%d != expected %dx%d" % (gw, gh, w, h))
    grid_roads = layers["ROAD"]
    road_mismatches = sum(1 for a, b in zip(expected_roads, grid_roads) if a != b)
    if road_mismatches > 0:
        errors.append("continent_11_grid.bin ROAD layer has %d tile mismatches vs exporter raster (run --grid-only)" % road_mismatches)
    bad_on_road = [p["id"] for p in cur.get("places", []) if p.get("on_road") and grid_roads[p["tile"][1] * gw + p["tile"][0]] == ROAD_NONE]
    if bad_on_road:
        errors.append("places marked on_road sitting on ROAD_NONE: %s" % (bad_on_road[:10],))
    main_sz, grid_in_main, grid_out_main = _grid_settled_reachability(cur.get("places", []), gw, gh, layers)
    documented_ferry_nodes = set()
    for a_id, b_id in graph_only_ferries:
        documented_ferry_nodes.add(a_id)
        documented_ferry_nodes.add(b_id)
    unexplained_grid_disconnected = [pid for pid in grid_out_main if pid not in documented_ferry_nodes]
    if unexplained_grid_disconnected:
        errors.append("unexplained disconnected settled nodes in continent_11_grid.bin (%d): %s"
                      % (len(unexplained_grid_disconnected), unexplained_grid_disconnected))

    report = {
        "ok": len(errors) == 0,
        "origins_tong_mon": len(gen_tm),
        "origins_match_world_continent": out_doc["origins"] == cur.get("origins") and out_doc["origin_homes"] == cur.get("origin_homes"),
        "settled_nodes": len(cur_settled_ids),
        "graph_connected_components": len(cur_comps),
        "routes_total": len(cur_routes),
        "routes_reproducible_match": len(missing_in_gen) == 0 and len(extra_in_gen) == 0 and len(route_diffs) == 0,
        "named_routes": len(cur_named),
        "grid_road_mismatches": road_mismatches,
        "grid_main_component_tiles": main_sz,
        "grid_settled_connected": len(grid_in_main),
        "grid_settled_outside_main": grid_out_main,
        "documented_graph_only_ferries": [list(p) for p in graph_only_ferries],
        "unexplained_grid_disconnected": unexplained_grid_disconnected,
        "errors": errors,
    }
    return len(errors) == 0, report, errors


def check_target_not_newer(out_path, input_paths):
    """Refuses to overwrite out_path when it is newer than all source design inputs (live Phase A-D edits guard)."""
    if not os.path.exists(out_path) or not input_paths:
        return True, ""
    target_mtime = os.path.getmtime(out_path)
    newest_src = max(input_paths, key=os.path.getmtime)
    newest_mtime = os.path.getmtime(newest_src)
    if target_mtime > newest_mtime:
        msg = (
            "REFUSED: target '%s' is newer than source design inputs (newest input: '%s'). "
            "Live Phase A-D hand edits exist in the target file and re-exporting would overwrite them. "
            "Pass --force to overwrite intentionally."
            % (out_path, newest_src)
        )
        return False, msg
    return True, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--map", default="design/map/continent-11")
    ap.add_argument("--out", default="assets/data/world_continent.json")
    ap.add_argument("--travel", default="assets/data/travel_rules.json")
    ap.add_argument("--grid", default="assets/map/continent_11_grid.bin")
    ap.add_argument("--route-names", default="design/world/route_names.json")
    ap.add_argument("--route-overrides", default="", help="path to route_overrides.json (default: <map>/route_overrides.json)")
    ap.add_argument("--check", action="store_true", help="non-writing validation and audit against world_continent.json and continent_11_grid.bin")
    ap.add_argument("--audit", action="store_true", help="non-writing full audit (origins, 636-node graph, 28 named routes, grid raster parity)")
    ap.add_argument("--grid-only", action="store_true", help="write only --grid (assets/map/continent_11_grid.bin) without modifying --out")
    ap.add_argument("--force", action="store_true", help="overwrite target JSON even when it is newer or contains extra hand-authored keys")
    a = ap.parse_args()
    m = a.map
    audit_mode = bool(a.check or a.audit)
    repo_root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
    rn_path_guard = a.route_names if os.path.isabs(a.route_names) else os.path.join(repo_root, a.route_names)
    ro_path = a.route_overrides if a.route_overrides else os.path.join(m, "route_overrides.json")
    if not os.path.isabs(ro_path) and not os.path.exists(ro_path):
        ro_path = os.path.join(repo_root, ro_path)
    if not audit_mode and not a.grid_only and not a.force:
        ok, warn_msg = check_target_not_newer(a.out, _source_input_paths(m, rn_path_guard, ro_path, repo_root))
        if not ok:
            print(warn_msg, file=sys.stderr)
            return 1
    places_doc = load(os.path.join(m, "places.json"))
    regions_doc = load(os.path.join(m, "regions.json"))
    politics = load(os.path.join(m, "politics_proposal.json"))
    minor = load(os.path.join(m, "minor_sects.json"))["minor_sects"]
    sacred = load(os.path.join(m, "sacred.json"))
    origins = load(os.path.join(m, "origins_proposal.json"))
    km_per_tile = float(places_doc["check"]["params"]["km_per_tile"])
    img = Image.open(os.path.join(m, "roads.png"))
    w, h = img.size
    roads = _flat_pixels(img)
    travel = load(a.travel)
    ct = road_tile_costs(m, travel, w, h)

    great = politics["great_sects"]
    great_by_name = {g["name_hv"]: g for g in great}
    minor_by_name = {s["name_hv"]: s for s in minor}

    def sect_key(name):
        """The great or minor sect key for a holder or territory name ("" for none)."""
        if not name:
            return ""
        return (great_by_name.get(name) or minor_by_name.get(name) or {}).get("key", "")
    places = []
    for p in places_doc["places"]:
        q = {k: p[k] for k in ("id", "kind", "tile", "region", "biome", "elevation_km", "port", "river", "coast",
                               "livability") if k in p}
        q["name"] = p.get("name_hv", "")
        for k in ("name_han", "gloss", "key", "note"):
            if p.get(k):
                q[k] = p[k]
        q["holder"] = sect_key(p.get("holder"))
        q["territory"] = sect_key(p.get("territory"))
        q["on_road"] = bool(p.get("on_road", False))
        q["array"] = bool(p.get("array", False))
        places.append(q)
    next_id = max(p["id"] for p in places) + 1
    for s in sacred["places"]:
        q = {"id": next_id, "kind": s["kind"], "tile": s["tile"], "region": s["region"], "biome": s.get("biome", ""),
             "elevation_km": s.get("elevation_km", 0.0), "port": False, "river": False, "coast": False,
             "livability": 0.0, "name": s.get("name_hv", ""), "on_road": False, "array": False}
        for k in ("name_han", "gloss", "note"):
            if s.get(k):
                q[k] = s[k]
        q["holder"] = sect_key(s.get("holder"))
        q["territory"] = sect_key(s.get("territory"))
        places.append(q)
        next_id += 1
    # the territory history's layer (history_places.py): promoted cities, city founding years, fixed ruins
    hp_path = os.path.join(m, "history_places.json")
    if os.path.exists(hp_path):
        hp = load(hp_path)
        by_id = {p["id"]: p for p in places}
        for pr in hp.get("promotions", []):
            q = by_id[pr["place_id"]]
            q["kind"] = "city"
            q["former_name"] = q["name"]   # sea lanes and origin choices in the earlier layers name the town
            q["name"] = pr["name_hv"]
            for k in ("name_han", "gloss"):
                if pr.get(k):
                    q[k] = pr[k]
            q["founded"] = pr["founded"]
        for cy in hp.get("city_years", []):
            by_id[cy["place_id"]]["founded"] = cy["founded"]
        for r in hp.get("ruins", []):
            q = {"id": next_id, "kind": "ruin", "tile": r["tile"], "region": r["region"], "biome": r.get("biome", ""),
                 "elevation_km": r.get("elevation_km", 0.0), "port": False, "river": r.get("river", False),
                 "coast": r.get("coast", False), "livability": r.get("livability", 0.0), "name": r["name_hv"],
                 "on_road": False, "array": False, "former": r["former"], "lived": r["lived"]}
            for k in ("name_han", "gloss", "note"):
                if r.get(k):
                    q[k] = r[k]
            q["holder"] = sect_key(r.get("holder"))
            q["territory"] = sect_key(r.get("territory"))
            places.append(q)
            next_id += 1
        for s in hp.get("minor_seats", []):
            q = {"id": next_id, "kind": "minor_seat", "tile": s["tile"], "region": s["region"], "biome": s.get("biome", ""),
                 "elevation_km": s.get("elevation_km", 0.0), "port": False, "river": s.get("river", False),
                 "coast": s.get("coast", False), "livability": s.get("livability", 0.0), "name": s["name_hv"],
                 "key": s["key"], "on_road": False, "array": False}
            for k in ("name_han", "gloss", "note"):
                if s.get(k):
                    q[k] = s[k]
            q["holder"] = s["key"]
            q["territory"] = sect_key(s.get("territory"))
            places.append(q)
            next_id += 1
            minor.append({k: s[k] for k in ("key", "name_hv", "name_han", "gloss", "alignment", "leans", "craft", "lord",
                                           "region") if k in s})
    # beast lairs and special sites (sites.py; approved by the user 2026-11-20): places of their authored good
    st_path = os.path.join(m, "sites.json")
    if os.path.exists(st_path):
        for s in load(st_path)["places"]:
            q = {"id": next_id, "kind": s["kind"], "tile": s["tile"], "region": s["region"], "biome": s.get("biome", ""),
                 "elevation_km": s.get("elevation_km", 0.0), "port": False, "river": False, "coast": False,
                 "livability": 0.0, "name": s.get("name_hv", ""), "on_road": False, "array": False,
                 "resource": s["good"]}
            for k in ("name_han", "gloss", "note"):
                if s.get(k):
                    q[k] = s[k]
            q["holder"] = sect_key(s.get("holder"))
            q["territory"] = sect_key(s.get("territory"))
            places.append(q)
            next_id += 1
    # the provinces-v2 places (tools/design/map/places_v2_merge.py; user decisions 2026-11-24): appended last, so no
    # earlier id moves; only their settlements join the roads (v2_road); kept sites carry site_grade, the others no_site
    v2_path = os.path.join(m, "provinces_v2_places.json")
    if os.path.exists(v2_path):
        v2 = load(v2_path)
        for s in v2["places"]:
            q = {"id": next_id, "kind": s["kind"], "tile": s["tile"], "region": s["region"], "biome": s.get("biome", ""),
                 "elevation_km": s.get("elevation_km", 0.0), "port": False, "river": bool(s.get("river", False)),
                 "coast": bool(s.get("coast", False)), "livability": s.get("livability", 0.0), "name": s["name_hv"],
                 "on_road": bool(s.get("v2_road", False)), "array": False, "province": s["province"],
                 "v2_slot": s["v2_slot"], "v2_road": bool(s.get("v2_road", False))}
            for k in ("name_han", "gloss", "key", "former", "lived", "site_grade", "no_site"):
                if s.get(k) not in (None, ""):
                    q[k] = s[k]
            q["holder"] = s.get("holder", "")
            q["territory"] = s.get("territory", "")
            places.append(q)
            next_id += 1
        for s in v2.get("minor_sects", []):
            minor.append({k: s[k] for k in ("key", "name_hv", "name_han", "gloss", "alignment", "leans", "craft", "lord",
                                           "region", "founded") if k in s})
    moves = apply_seat_moves(m, places)
    by_key = {p["key"]: p for p in places if p.get("key")}
    by_name = {p["name"]: p for p in places}
    for p in places:
        if p.get("former_name"):
            by_name.setdefault(p["former_name"], p)

    regions = []
    for r in regions_doc["regions"]:
        g = great_by_name.get(r.get("sect", ""), {})
        regions.append({"id": r["id"], "name": r.get("name_hv", ""), "name_han": r.get("name_han", ""),
                        "gloss": r.get("gloss", ""), "holder": g.get("key", ""), "centre_tile": r["centre_tile"],
                        "tiles": r["tiles"], "landmass": r.get("landmass", ""), "neighbours": r.get("neighbours", []),
                        "biomes": r.get("biomes", []), "mean_temp_c": r.get("mean_temp_c"),
                        "mean_rain_mm": r.get("mean_rain_mm")})
    great_out = []
    for g in great:
        seat = by_key.get(g["key"])
        great_out.append({"key": g["key"], "name": g["name_hv"], "name_han": g.get("name_han", ""),
                          "gloss": g.get("gloss", ""), "tier": g["tier"], "leans": g.get("leans", []),
                          "regions": g.get("regions", []), "seat_region": g.get("seat_region"),
                          "seat": seat["id"] if seat else None})
    minor_out = []
    for s in minor:
        seat = by_key.get(s["key"])
        minor_out.append({"key": s["key"], "name": s["name_hv"], "name_han": s.get("name_han", ""),
                          "gloss": s.get("gloss", ""), "alignment": s.get("alignment", ""), "leans": s.get("leans", []),
                          "craft": s.get("craft", ""), "lord": s.get("lord", ""), "region": s.get("region"),
                          "seat": seat["id"] if seat else None})
        if s.get("founded") is not None:   # the provinces-v2 sects carry their founding year
            minor_out[-1]["founded"] = s["founded"]
    # World-depth sect re-leans (design/world/depth/seats.json, R3/R4; World Generation rule 16, Sects rule 20d):
    # apply each sect's canonical leans ([] for the 11 no-lean sects, ["kim", "loi"] for thinh_vu, etc.)
    repo_root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
    seats_path = os.path.join(repo_root, "design", "world", "depth", "seats.json")
    if os.path.exists(seats_path):
        seats_leans = {s["key"]: list(s["leans"]) for s in load(seats_path).get("sects", [])}
        for rec in great_out + minor_out:
            if rec["key"] in seats_leans:
                rec["leans"] = seats_leans[rec["key"]]
    # World Generation rule 16a: a moved seat's record carries its founder's array and the move (from, year)
    sect_out = {s["key"]: s for s in great_out + minor_out}
    for mv in moves:
        rec = sect_out[mv["sect"]]
        rec["seat_moved"] = {"from": mv["from"], "year": int(mv["year"]), "events_at_old": mv.get("events_at_old", [])}
        arr = mv.get("array") or {}
        rec["seat_array_density"] = float(arr.get("density", 0.0))
        rec["seat_array"] = arr.get("name_hv") or arr.get("name_en", "")

    # origins: each approved home choice resolved to the place it starts at (fixed-world decisions: a sect disciple at
    # its sect's seat, a loose cultivator at a cultivator market, a clan heir in its clan's town)
    seat_by_name = {}
    for g in great_out + minor_out:
        if g["seat"] is not None:
            seat_by_name[g["name"]] = g["seat"]
    origin_homes = {}
    unresolved = []
    for oid, od in origins.get("origins", {}).items():
        homes = []
        for ch in od.get("choices", []):
            names = []
            if "sect" in ch:
                pid = seat_by_name.get(ch["sect"])
                homes.append(pid) if pid is not None else unresolved.append([oid, ch["sect"]])
                continue
            names = ch.get("market", []) if "market" in ch else [ch.get("town", "")]
            for nm in names:
                pl = by_name.get(nm)
                homes.append(pl["id"]) if pl is not None else unresolved.append([oid, nm])
        origin_homes[oid] = homes

    routes = []
    # off the road a traveller walks at the wilderness speed over the full terrain cost (Formula D): on the route's
    # road-speed scale that is c_wild x speed.road / speed.wilderness per tile
    wild_scale = float(travel["speed"]["road"]) / float(travel["speed"]["wilderness"])
    wild_costs = [c * wild_scale for c in road_tile_costs(m, dict(travel, road_terrain_share=1.0), w, h)]
    for p in places:   # "on road" means on a road tile (as the authored flag); v2_road only says the place is routed
        if p.get("v2_slot"):
            x0, y0 = p["tile"]
            p["on_road"] = bool(p.get("v2_road")) and roads[y0 * w + x0] in (1, 2)
    routed = [p for p in places if "v2_road" not in p or p["v2_road"]]   # new wild places stay off the roads
    for p in places:
        p.pop("v2_road", None)
    for (x, y), (tiles, trunk, cost) in sorted(road_routes(roads, w, h, routed, ct, wild_costs).items()):
        routes.append({"a": x, "b": y, "kind": "trunk" if trunk else "road", "tiles": round(tiles, 3),
                       "km": round(tiles * km_per_tile, 1), "cost": round(cost, 3)})
    missing_lanes = []
    for na, nb in places_doc.get("sea_lanes", []):
        pa, pb = by_name.get(na), by_name.get(nb)
        if pa is None or pb is None:
            missing_lanes.append([na, nb])
            continue
        tl = lane_length(roads, w, h, pa, pb)
        if tl is None:
            tl = math.dist(pa["tile"], pb["tile"])
            missing_lanes.append([na, nb])
        x, y = sorted((pa["id"], pb["id"]))
        routes.append({"a": x, "b": y, "kind": "lane", "tiles": round(tl, 3), "km": round(tl * km_per_tile, 1),
                       "cost": round(tl, 3)})   # Formula D: c_t = 1 at sea
    for a_id, b_id, tiles, cost in track_routes(places, routes, m, travel, w, h):
        routes.append({"a": a_id, "b": b_id, "kind": "track", "tiles": round(tiles, 3),
                       "km": round(tiles * km_per_tile, 1), "cost": round(cost, 3)})
    # the moved seats' routes after the tracks (Travel & Map rule 6), so every provinces-v2 place still walks to the
    # network first; a page's road over an existing track replaces it
    seat_routes, lane_tiles = seat_move_routes(moves, places, routes, m, travel, w, h)
    for i in lane_tiles:   # a moved seat's sea lane joins the grid's lane layer, so tile travel can sail it
        roads[i] = 3
    for r in seat_routes:
        rec = {"a": r["a"], "b": r["b"], "kind": r["kind"], "tiles": round(r["tiles"], 3),
               "km": round(r["tiles"] * km_per_tile, 1), "cost": round(r["cost"], 3)}
        old = next((i for i, q in enumerate(routes) if (q["a"], q["b"]) == (r["a"], r["b"])), None)
        if old is None:
            routes.append(rec)
        else:
            routes[old] = rec

    # Committed connectivity route overrides (design/map/continent-11/route_overrides.json):
    # applied AFTER seat_move_routes and BEFORE named-route metadata; burns sea-lane ROAD_LANE (3) tiles into roads[].
    override_routes_count, override_lane_tiles_burned, graph_only_ferries = apply_route_overrides(
        ro_path, places, routes, roads, m, travel, km_per_tile, w, h
    )

    # Authored named trunk highways, mountain passes, and sea lanes (design/world/route_names.json):
    # merged strictly AFTER all route generation, seat-move replacements, and route overrides; fails on missing/duplicate pairs.
    rn_path = a.route_names if os.path.isabs(a.route_names) else os.path.join(repo_root, a.route_names)
    named_routes_count = merge_route_names(routes, rn_path)

    # each mine's authored resource (user decision 2026-11-20: by its name; mine_resources.json)
    mr_path = os.path.join(m, "mine_resources.json")
    if os.path.exists(mr_path):
        by_pid = {p["id"]: p for p in places}
        for row in load(mr_path)["mines"]:
            q = by_pid.get(row["place"])
            if q is None or q["name"] != row["name"]:
                raise SystemExit("mine_resources.json: place %s is not %s" % (row["place"], row["name"]))
            q["resource"] = row["resource"]
    # Travel & Map Formula C (tools/design/map/land_qi.py, run after a first export): each place's qi, and the qi layer
    qi_file, mu = "", {}
    lq_path = os.path.join(m, "land_qi.json")
    if os.path.exists(lq_path):
        lq = load(lq_path)
        qi_by_id = {q["id"]: q for q in lq["places"] if isinstance(q["id"], int)}
        for p in places:
            q = qi_by_id.get(p["id"])
            if q is None or q["name"] != p["name"]:
                continue
            p["qi"] = {"part": q["part"], "part_biome": q["biome"], "shares": q["shares"], "variants": q["variants"],
                       "land_density": q["land_density"], "land_danger": q["land_danger"]}
            p["density"] = q["density"]
            p["danger"] = q["danger"]
        mu = lq["mu"]
        qi_file = "res://assets/map/continent_11_qi.bin"
    missing_qi = [p["name"] for p in places if "density" not in p]
    out = {
        "schema_version": 1,
        "_doc": ("The authored continent (design/map/continent-11, approved by the user 2026-11-13/14), exported by "
                 "tools/design/map/export_continent.py; do not edit by hand, edit the design data and re-export. "
                 "regions: id, name, holder (great sect key), centre tile, size, neighbours, biome shares. "
                 "great_sects / minor_sects: key, names, tier or lord, leans, seat (place id). places: id, kind, tile "
                 "[x, y] on the 540 x 360 grid (25 km tiles), region, holder and territory (great sect keys), land "
                 "flags, names (holder: the great or minor sect key holding the place, "" for an unheld wild site); sacred places follow the 204 settled and wild ones. routes: a, b (place ids, a < b), "
                 "kind road | trunk | lane, length in tiles and km, and cost: Travel & Map Formula D's sum of c_t "
                 "along the route (road tiles 1 + r_share x (c_wild - 1) from the tile's biome mix, sea 1; "
                 "ContinentData.trip_seasons divides it by the mode's speed). grid_file: the tile grid (ContinentGrid; "
                 "the layers are listed in the exporter); legend: biome ids and feature bits as the grid stores them. arrays: the teleport-array cities. origins: the origin home choices (approved); origin_homes: per origin id, the place ids a character of that origin may start at. "
                 "Each place also carries density, danger and qi (Travel & Map Formula C, tools/design/map/land_qi.py: the tile part it reads, its "
                 "biome, the five base shares summing to 100, variants outside the 100, land density and land danger before the kind's offset and "
                 "settlement cut); qi_file: the per-tile-part qi layer (S<k><el>, V<k><el> shares x 100, DEN<k> density x 1000, DAN<k> danger, k = 1..3 "
                 "the tile's parts); mu: Formula A's world mean shares over places."),
        "source": m.replace("\\", "/"),
        "grid": [w, h],
        "km_per_tile": km_per_tile,
        "regions": regions,
        "great_sects": great_out,
        "minor_sects": minor_out,
        "places": places,
        "routes": routes,
        "arrays": [p["id"] for p in places if p.get("array")],
        "origins": origins.get("origins", {}),
        "origin_homes": origin_homes,
        "grid_file": "res://" + a.grid.replace("\\", "/"),
        "qi_file": qi_file,
        "mu": mu,
        "legend": {"biome_ids": load(os.path.join(m, "base", "meta.json"))["legend"]["biome_ids"],
                   "feature_bits": load(os.path.join(m, "base", "meta.json"))["legend"]["feature_bits"]},
    }
    grid_bytes = 0
    written_json = False
    written_grid = False
    if audit_mode:
        ok, audit_report, audit_errors = run_audit(
            out, roads, w, h, a.out, a.grid, rn_path, graph_only_ferries, unresolved
        )
        kinds = {}
        for r in routes:
            kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
        summary = {
            "mode": "audit",
            "regions": len(regions),
            "great_sects": len(great_out),
            "minor_sects": len(minor_out),
            "places": len(places),
            "routes": kinds,
            "override_routes": override_routes_count,
            "override_lane_tiles_burned": override_lane_tiles_burned,
            "named_routes": named_routes_count,
            "arrays": len(out["arrays"]),
            "lanes_not_traced": missing_lanes,
            "places_without_qi": missing_qi,
            "origins_unresolved": unresolved,
            "written": False,
            "audit": audit_report,
        }
        print(json.dumps(summary, ensure_ascii=False, indent=2))
        if not ok:
            for err in audit_errors:
                print("AUDIT FAIL: %s" % err, file=sys.stderr)
            return 1
        return 0
    if a.grid_only:
        grid_bytes = write_grid(m, roads, w, h, a.grid)
        written_grid = True
    else:
        if not a.force:
            ok, warn_msg = check_target_preserves_hand_edits(a.out, out)
            if not ok:
                print(warn_msg, file=sys.stderr)
                return 1
        grid_bytes = write_grid(m, roads, w, h, a.grid)
        written_grid = True
        # the terrain's version (World Generation Core Rule 13): a save records it, and one made on another is refused
        import hashlib
        hh = hashlib.sha256()
        for f in (a.grid, os.path.join(os.path.dirname(a.grid), "continent_11_qi.bin")):
            if os.path.exists(f):
                with open(f, "rb") as fh:
                    hh.update(fh.read())
        out["map_version"] = hh.hexdigest()[:16]
        os.makedirs(os.path.dirname(a.out), exist_ok=True)
        with open(a.out, "w", encoding="utf-8") as fh:
            json.dump(out, fh, ensure_ascii=False, indent=1)
        written_json = True
    kinds = {}
    for r in routes:
        kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
    print(json.dumps({"regions": len(regions), "great_sects": len(great_out), "minor_sects": len(minor_out),
                      "places": len(places), "routes": kinds, "override_routes": override_routes_count,
                      "override_lane_tiles_burned": override_lane_tiles_burned, "named_routes": named_routes_count,
                      "arrays": len(out["arrays"]), "lanes_not_traced": missing_lanes, "places_without_qi": missing_qi,
                      "origins_unresolved": unresolved, "out": a.out, "grid": a.grid, "grid_bytes": grid_bytes,
                      "written": written_json, "written_grid": written_grid},
                     ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
