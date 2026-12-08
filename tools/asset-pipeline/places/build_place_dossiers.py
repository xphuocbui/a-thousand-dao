"""Stage 1: Automated World-Context Dossier Builder for the Place Painting Pipeline.

Joins all live game data sources for all 1,494 continent places, marks already_painted
against assets/art/places/<id>.webp, and writes:
  - build/place-art-pipeline/dossiers.json               (all 1,183 unpainted places)
  - build/place-art-pipeline/dossiers_by_region/r01..r20.json
  - build/place-art-pipeline/region_summary.json

Usage (repo root):
  python -I tools/asset-pipeline/places/build_place_dossiers.py
"""
import collections
import glob
import json
import math
import os
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(ROOT, "build", "place-art-pipeline")

REALM_ORDER = {
    "hoa_than": 5,
    "nguyen_anh": 4,
    "ket_dan": 3,
    "truc_co": 2,
    "luyen_khi": 1,
    "mortal": 0,
}

REALM_LABELS = {
    "hoa_than": "Spirit Transformation (Hóa Thần)",
    "nguyen_anh": "Nascent Soul (Nguyên Anh)",
    "ket_dan": "Golden Core (Kết Đan)",
    "truc_co": "Foundation Establishment (Trúc Cơ)",
    "luyen_khi": "Qi Refining (Luyện Khí)",
}

ELEMENT_LABELS = {
    "moc": "Wood",
    "hoa": "Fire",
    "tho": "Earth",
    "kim": "Metal",
    "thuy": "Water",
    "quang": "Light",
    "loi": "Lightning",
    "bang": "Ice",
    "am": "Shadow/Yin",
    "phong": "Wind",
    "huyet": "Blood",
    "hu_khong": "Void",
    "hon_don": "Chaos",
}

GOOD_CODE_LABELS = {
    "herb1": "common spirit herbs & medicinal crops",
    "herb2": "refined mid-tier alchemy herbs",
    "herb3": "rare high-potency spirit herbs",
    "ore1": "common iron & spirit-vein ore",
    "ore2": "refined spirit metals & jade minerals",
    "beast1": "demon-beast hides, bones & hunting yield",
    "beast2": "high-tier demon cores & exotic beast materials",
    "special1": "regional spirit-spring, pearl, or artisan specialties",
    "special2": "rare spirit-stone, lightning-wood, or flame-essence specialties",
}

QI_BASE_TAGS = [
    ("moc", "S1MO"),
    ("hoa", "S1HO"),
    ("tho", "S1TH"),
    ("kim", "S1KI"),
    ("thuy", "S1TY"),
]

QI_VARIANT_TAGS = [
    ("phong", "V1PH"),
    ("huyet", "V1HU"),
    ("hu_khong", "V1HK"),
    ("loi", "V1LO"),
    ("am", "V1AM"),
    ("hon_don", "V1HD"),
    ("quang", "V1QU"),
    ("bang", "V1BA"),
]

COMPASS_DIRS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

COMPASS_FULL = {
    "N": "north",
    "NE": "northeast",
    "E": "east",
    "SE": "southeast",
    "S": "south",
    "SW": "southwest",
    "W": "west",
    "NW": "northwest",
}

ROAD_LABELS = {0: "none", 1: "road", 2: "trunk_road", 3: "sea_lane"}


def load_json(rel_path):
    with open(os.path.join(ROOT, rel_path), encoding="utf-8") as fh:
        return json.load(fh)


def parse_daogrid(rel_path):
    """Parse a DAOGRID1 binary file into (width, height, {tag: flat_tuple})."""
    path = os.path.join(ROOT, rel_path)
    data = open(path, "rb").read()
    if data[:8] != b"DAOGRID1":
        raise ValueError(f"{rel_path}: bad magic {data[:8]!r}")
    w, h, n_layers = struct.unpack_from("<HHH", data, 8)
    pos = 14
    layers = {}
    for _ in range(n_layers):
        tag = data[pos : pos + 4].decode("ascii")
        nb, signed, raw_len, comp_len = struct.unpack_from("<BBII", data, pos + 4)
        pos += 14
        raw = zlib.decompress(data[pos : pos + comp_len])
        pos += comp_len
        if len(raw) != raw_len:
            raise ValueError(f"{rel_path}:{tag} decompressed len {len(raw)} != {raw_len}")
        fmt_char = {(1, 0): "B", (1, 1): "b", (2, 0): "H", (2, 1): "h"}[(nb, signed)]
        count = raw_len // nb
        layers[tag] = struct.unpack(f"<{count}{fmt_char}", raw)
    return w, h, layers


def compass_from_delta(dx, dy):
    """Map grid delta (x east, y south) to 8-point compass string."""
    if dx == 0 and dy == 0:
        return "here"
    # Angle clockwise from North (0, -1)
    ang = math.degrees(math.atan2(dx, -dy)) % 360.0
    idx = int((ang + 22.5) // 45.0) % 8
    return COMPASS_DIRS[idx]


def essence_tier(density):
    if density < 0.90:
        return "mundane"
    if density < 1.20:
        return "modest"
    if density < 1.55:
        return "rich"
    return "apex"


def climate_band(temp_c, rain_mm):
    if temp_c < -2.0:
        t_lbl = "polar/glacial"
    elif temp_c < 3.0:
        t_lbl = "subarctic/alpine"
    elif temp_c < 9.0:
        t_lbl = "cool temperate"
    elif temp_c < 16.0:
        t_lbl = "mild temperate"
    elif temp_c < 22.0:
        t_lbl = "warm subtropical"
    else:
        t_lbl = "hot tropical/arid"
    if rain_mm < 350:
        r_lbl = "arid"
    elif rain_mm < 700:
        r_lbl = "semi-arid"
    elif rain_mm < 1300:
        r_lbl = "moderate rainfall"
    else:
        r_lbl = "humid/monsoon"
    return f"{t_lbl}, {r_lbl}"


def compute_8_compass(x0, y0, w, h, grid_layers, biome_names, feat_bits):
    """Sample 8 compass directions at radius 2..10 tiles around (x0, y0)."""
    main_b = grid_layers["MAIN"]
    elev = grid_layers["ELEV"]
    feat = grid_layers["FEAT"]
    river_bit = feat_bits.get("river", 8)
    lake_bit = feat_bits.get("lake", 16)

    c_idx = y0 * w + x0
    c_elev = elev[c_idx]

    sectors = {
        d: {
            "biomes": collections.Counter(),
            "elevs": [],
            "sea": 0,
            "lake": 0,
            "river": 0,
            "mountain": 0,
            "snow_ice": 0,
            "total": 0,
        }
        for d in COMPASS_DIRS
    }

    r_min, r_max = 2, 10
    for dy in range(-r_max, r_max + 1):
        ny = y0 + dy
        if ny < 0 or ny >= h:
            continue
        for dx in range(-r_max, r_max + 1):
            nx = x0 + dx
            if nx < 0 or nx >= w:
                continue
            dist = math.hypot(dx, dy)
            if dist < r_min or dist > r_max:
                continue
            d = compass_from_delta(dx, dy)
            s = sectors[d]
            idx = ny * w + nx
            bid = main_b[idx]
            bname = biome_names.get(str(bid), str(bid))
            el = elev[idx]
            ft = feat[idx]
            # Weight closer tiles slightly higher (1.5x for r<=5, 1x for r>5)
            wt = 2 if dist <= 5.5 else 1
            s["biomes"][bname] += wt
            s["elevs"].append(el)
            s["total"] += 1
            if bid == 18:
                s["sea"] += 1
            if bid == 17 or (ft & lake_bit):
                s["lake"] += 1
            if ft & river_bit:
                s["river"] += 1
            if bid in (11, 12, 13) or el >= 1400:
                s["mountain"] += 1
            if bid in (14, 15):
                s["snow_ice"] += 1

    out_dirs = {}
    phrases = []
    water_dirs = []
    lake_dirs = []
    river_dirs = []
    high_dirs = []
    low_dirs = []

    for d in COMPASS_DIRS:
        s = sectors[d]
        if s["total"] == 0:
            out_dirs[d] = {
                "dominant_biome": "edge",
                "mean_elev_m": c_elev,
                "elev_delta_m": 0,
                "sea_share": 0.0,
                "lake_share": 0.0,
                "river_share": 0.0,
                "mountain_share": 0.0,
            }
            continue
        dom_biome = s["biomes"].most_common(1)[0][0]
        mean_el = sum(s["elevs"]) / len(s["elevs"])
        delta_el = round(mean_el - c_elev)
        sea_sh = round(s["sea"] / s["total"], 2)
        lake_sh = round(s["lake"] / s["total"], 2)
        river_sh = round(s["river"] / s["total"], 2)
        mtn_sh = round(s["mountain"] / s["total"], 2)

        out_dirs[d] = {
            "dominant_biome": dom_biome,
            "mean_elev_m": round(mean_el),
            "elev_delta_m": delta_el,
            "sea_share": sea_sh,
            "lake_share": lake_sh,
            "river_share": river_sh,
            "mountain_share": mtn_sh,
        }
        if sea_sh >= 0.18:
            water_dirs.append(d)
        if lake_sh >= 0.15:
            lake_dirs.append(d)
        if river_sh >= 0.12:
            river_dirs.append(d)
        if mtn_sh >= 0.22 or delta_el >= 350:
            high_dirs.append((d, dom_biome, delta_el))
        elif delta_el <= -300 and sea_sh < 0.18:
            low_dirs.append((d, dom_biome, delta_el))

    if water_dirs:
        phrases.append("open sea coastline to the " + "/".join(water_dirs))
    if lake_dirs:
        phrases.append("lake water to the " + "/".join(lake_dirs))
    if river_dirs:
        phrases.append("river valley to the " + "/".join(river_dirs))
    if high_dirs:
        top_hi = sorted(high_dirs, key=lambda t: -t[2])[:3]
        hi_str = "/".join(t[0] for t in top_hi)
        phrases.append(f"higher peaks/ridges to the {hi_str}")
    if low_dirs:
        top_lo = sorted(low_dirs, key=lambda t: t[2])[:2]
        lo_str = "/".join(t[0] for t in top_lo)
        phrases.append(f"lower valleys/slopes to the {lo_str}")
    # Also summarize dominant surrounding land biomes
    land_biomes = collections.Counter()
    for d, info in out_dirs.items():
        b = info["dominant_biome"]
        if b not in ("sea", "edge"):
            land_biomes[b] += 1
    if land_biomes:
        top_b = ", ".join(b.replace("_", " ") for b, _ in land_biomes.most_common(2))
        phrases.append(f"surrounding terrain mainly {top_b}")

    return out_dirs, "; ".join(phrases)


def decode_features(feat_val, feat_bits):
    return sorted([name for name, bit in feat_bits.items() if feat_val & bit])


def build_sect_catalog(cont, wh, sects_teaching):
    catalog = {}
    for s in cont.get("great_sects", []):
        catalog[s["key"]] = {
            "key": s["key"],
            "name": s["name"],
            "name_han": s.get("name_han", ""),
            "gloss": s.get("gloss", ""),
            "tier": "great",
            "alignment": "righteous/neutral",
            "leans": s.get("leans", []),
            "craft": "",
            "seat": s.get("seat"),
        }
    for s in cont.get("minor_sects", []):
        catalog[s["key"]] = {
            "key": s["key"],
            "name": s["name"],
            "name_han": s.get("name_han", ""),
            "gloss": s.get("gloss", ""),
            "tier": "minor",
            "alignment": s.get("alignment", ""),
            "leans": s.get("leans", []),
            "craft": s.get("craft", ""),
            "lord": s.get("lord", ""),
            "seat": s.get("seat"),
        }
    for s in wh.get("sects", []):
        k = s["key"]
        rec = catalog.setdefault(
            k,
            {
                "key": k,
                "name": s.get("name", k),
                "name_han": s.get("name_han", ""),
                "gloss": s.get("gloss", ""),
                "tier": s.get("kind", "minor"),
                "leans": s.get("leans", []),
                "craft": "",
                "seat": s.get("seat"),
            },
        )
        if s.get("alignment"):
            rec["alignment"] = s["alignment"]
        if s.get("accepted_variants"):
            rec["accepted_variants"] = s["accepted_variants"]
    teach_map = sects_teaching.get("sects", {})
    for k, info in teach_map.items():
        if k in catalog and isinstance(info, dict):
            if info.get("focus") or info.get("craft"):
                catalog[k]["teaching_focus"] = info.get("focus") or info.get("craft")
    return catalog


def translate_good_code(code, place_resource_name, dom_el, ore_by_el, mat_by_id):
    base = GOOD_CODE_LABELS.get(code, code)
    if code.startswith("ore"):
        ore_id = ore_by_el.get(dom_el, "tinh_thiet")
        ore_name = mat_by_id.get(ore_id, {}).get("name", ore_id)
        if place_resource_name:
            return f"{base} ({place_resource_name})"
        return f"{base} ({ore_name})"
    if place_resource_name and code.startswith("special"):
        return f"{base} ({place_resource_name})"
    return base


def main():
    print("Loading game data sources...")
    cont = load_json("assets/data/world_continent.json")
    place_lore_all = load_json("assets/data/world_place_lore.json")["places"]
    provs_data = load_json("assets/data/world_provinces.json")["provinces"]
    wh = load_json("assets/data/world_history.json")
    sects_teaching = load_json("assets/data/sects_teaching.json")
    gp_data = load_json("assets/data/great_projects.json")
    map_res = load_json("assets/data/map_resources.json")
    mats = load_json("assets/data/items_materials.json")["materials"]
    herbs = load_json("assets/data/items_herbs.json")["herbs"]

    mat_by_id = {m["id"]: m for m in mats}
    ore_by_el = map_res.get("ore_by_element", {})

    print("Parsing binary map layers (continent_11_grid.bin, continent_11_qi.bin, province_ids.bin)...")
    w, h, grid = parse_daogrid("assets/map/continent_11_grid.bin")
    qw, qh, qi_grid = parse_daogrid("assets/map/continent_11_qi.bin")
    assert (w, h) == (qw, qh), f"Grid mismatch {(w, h)} vs {(qw, qh)}"

    prov_id_bytes = open(os.path.join(ROOT, "assets/map/continent_11_province_ids.bin"), "rb").read()
    prov_id_grid = struct.unpack(f"<{w * h}H", prov_id_bytes)

    legend = cont["legend"]
    biome_names = legend["biome_ids"]
    feat_bits = legend["feature_bits"]

    # Painted place IDs
    painted_ids = set()
    for f in glob.glob(os.path.join(ROOT, "assets", "art", "places", "*.webp")):
        stem = os.path.splitext(os.path.basename(f))[0]
        if stem.isdigit():
            painted_ids.add(int(stem))

    # Region lookup
    regions_by_id = {r["id"]: r for r in cont["regions"]}

    # Province lookup
    prov_by_id = {pr["id"]: pr for pr in provs_data}
    place_to_prov = {}
    for pr in provs_data:
        if pr.get("seat_place") is not None:
            place_to_prov[int(pr["seat_place"])] = pr
        for pl in pr.get("places", []):
            place_to_prov[int(pl["id"])] = pr

    def find_province_for_place(pl):
        pid = int(pl["id"])
        if pid in place_to_prov:
            return place_to_prov[pid]
        x0, y0 = pl["tile"]
        # Direct tile lookup
        pr_id = prov_id_grid[y0 * w + x0]
        if pr_id in prov_by_id:
            return prov_by_id[pr_id]
        # Nearest non-zero province tile (for lakes)
        for rad in range(1, 15):
            for dy in range(-rad, rad + 1):
                ny = y0 + dy
                if ny < 0 or ny >= h:
                    continue
                for dx in range(-rad, rad + 1):
                    nx = x0 + dx
                    if nx < 0 or nx >= w:
                        continue
                    if max(abs(dx), abs(dy)) != rad:
                        continue
                    cand = prov_id_grid[ny * w + nx]
                    if cand in prov_by_id:
                        return prov_by_id[cand]
        # Fallback: nearest province centre in same region
        reg_provs = [pr for pr in provs_data if pr.get("region") == pl["region"]]
        if reg_provs:
            return min(reg_provs, key=lambda pr: math.hypot(pr["centre"][0] - x0, pr["centre"][1] - y0))
        return None

    # Sect catalog
    sect_catalog = build_sect_catalog(cont, wh, sects_teaching)

    # People by place (living stationed at home, plus birthplace)
    living_by_place = collections.defaultdict(list)
    born_by_place = collections.defaultdict(int)
    for person in wh.get("people", []):
        bp = person.get("birthplace")
        if bp is not None:
            born_by_place[int(bp)] += 1
        if person.get("alive", True) and person.get("home") is not None:
            living_by_place[int(person["home"])].append(person)

    # Events by place
    events_by_place = collections.defaultdict(list)
    for ev in wh.get("events", []):
        ep = ev.get("place")
        if ep is not None:
            events_by_place[int(ep)].append(ev)

    # Fallen sects by ruin place or region
    fallen_by_ruin = {}
    fallen_by_region = collections.defaultdict(list)
    for fs in wh.get("fallen_sects", []):
        if fs.get("ruin") is not None:
            fallen_by_ruin[int(fs["ruin"])] = fs
        for r_id in fs.get("land", []):
            fallen_by_region[int(r_id)].append(fs)

    # Great projects by place
    gp_kinds = gp_data.get("kinds", {})
    gp_by_place = collections.defaultdict(list)
    for sp in gp_data.get("starting_projects", []):
        cid = int(sp["continent_id"])
        kinfo = gp_kinds.get(sp["kind"], {})
        gp_by_place[cid].append(
            {
                "kind": sp["kind"],
                "name_en": kinfo.get("name_en", sp["kind"]),
                "name_vi": kinfo.get("name_vi", ""),
                "stage": sp.get("stage", 1),
                "founder_sect_key": sp.get("founder_sect_key", ""),
            }
        )

    # Index all painted places for nearest-3 lookup
    painted_places = [p for p in cont["places"] if int(p["id"]) in painted_ids]

    all_dossiers = []
    unpainted_dossiers = []
    by_region_unpainted = collections.defaultdict(list)
    by_region_painted = collections.defaultdict(list)

    missing_lore = 0
    missing_prov = 0

    for pl in sorted(cont["places"], key=lambda p: p["id"]):
        pid = int(pl["id"])
        is_painted = pid in painted_ids
        x, y = int(pl["tile"][0]), int(pl["tile"][1])
        idx = y * w + x

        # Grid layers at exact tile
        raw_temp = grid["TEMP"][idx]
        temp_c = round(raw_temp / 2.0 - 50.0, 1)
        rain_mm = int(grid["RAIN"][idx])
        elev_m = int(grid["ELEV"][idx])
        feat_val = int(grid["FEAT"][idx])
        features = decode_features(feat_val, feat_bits)
        road_val = int(grid["ROAD"][idx])
        road_type = ROAD_LABELS.get(road_val, "none")

        # 8-compass terrain surroundings
        compass_dirs, compass_summary = compute_8_compass(x, y, w, h, grid, biome_names, feat_bits)

        # Qi profile (prefer world_continent place.qi, cross-check with continent_11_qi.bin)
        pl_qi = pl.get("qi") or {}
        shares = dict(pl_qi.get("shares") or {})
        variants = dict(pl_qi.get("variants") or {})
        if not shares:
            for el, tag in QI_BASE_TAGS:
                shares[el] = round(qi_grid[tag][idx] / 100.0, 2)
        if not variants:
            for el, tag in QI_VARIANT_TAGS:
                v = round(qi_grid[tag][idx] / 100.0, 2)
                if v > 0:
                    variants[el] = v

        density = float(pl.get("density") if pl.get("density") is not None else round(qi_grid["DEN1"][idx] / 1000.0, 3))
        dom_el = max(shares, key=shares.get) if shares else "tho"
        sorted_els = sorted(shares.items(), key=lambda kv: -kv[1])
        sig_variants = {k: round(v, 2) for k, v in variants.items() if v >= 8.0}
        e_tier = essence_tier(density)

        # Province
        pr = find_province_for_place(pl)
        if pr is None:
            missing_prov += 1
            prov_info = None
        else:
            st = pr.get("stats") or {}
            res_id = pl.get("resource") or ""
            res_name = mat_by_id.get(res_id, {}).get("name", res_id) if res_id else ""
            main_g = st.get("main_good") or ""
            sec_g = st.get("secondary_goods") or []
            prov_info = {
                "id": pr["id"],
                "key": pr["key"],
                "name": pr["name"],
                "gloss": pr.get("gloss", ""),
                "lore": pr.get("lore", ""),
                "population": st.get("population", 0),
                "development": st.get("development", 0),
                "main_good": main_g,
                "main_good_label": translate_good_code(main_g, res_name, dom_el, ore_by_el, mat_by_id) if main_g else "",
                "secondary_goods": sec_g,
                "secondary_good_labels": [
                    translate_good_code(g, res_name, dom_el, ore_by_el, mat_by_id) for g in sec_g
                ],
                "production": st.get("production") or {},
                "buildings": [
                    f"{b['name']} (Lv.{b['level']})" for b in (st.get("buildings") or [])
                ],
            }

        # Place lore
        lore_rec = place_lore_all.get(str(pid)) or {}
        if not (lore_rec.get("look") and lore_rec.get("lore") and lore_rec.get("history")):
            missing_lore += 1

        # Controlling sect
        holder_key = pl.get("holder") or ""
        terr_key = pl.get("territory") or ""
        holder_sect = sect_catalog.get(holder_key) if holder_key else None
        terr_sect = sect_catalog.get(terr_key) if terr_key else None

        # Living people tied to place
        stationed = living_by_place.get(pid, [])
        stationed_sorted = sorted(
            stationed,
            key=lambda p: (
                -REALM_ORDER.get(p.get("realm") or p.get("peak_realm") or "", 0),
                p.get("born", 9999),
            ),
        )
        top_people = [
            {
                "name": p.get("name", ""),
                "realm": REALM_LABELS.get(p.get("realm") or "", p.get("realm") or "mortal"),
                "role": p.get("role") or p.get("rank") or "",
                "sect": p.get("sect") or "",
            }
            for p in stationed_sorted[:2]
        ]

        # Events referencing place
        pl_events = events_by_place.get(pid, [])
        event_notes = [
            f"Year {ev.get('year')}: {ev.get('text_en') or ev.get('text_vi') or ''}"
            for ev in sorted(pl_events, key=lambda e: e.get("year", 0))[:4]
        ]

        # Fallen sect connection
        fallen_note = None
        if pid in fallen_by_ruin:
            fs = fallen_by_ruin[pid]
            fallen_note = f"{fs['name']} ({fs.get('gloss', '')}, {fs.get('founded')}–{fs.get('fell')}): {fs.get('cause', '')}"
        elif pl["kind"] == "ruin":
            ltxt = (lore_rec.get("lore", "") + " " + lore_rec.get("history", "")).lower()
            for fs in fallen_by_region.get(int(pl["region"]), []):
                if fs["name"].lower() in ltxt:
                    fallen_note = f"{fs['name']} ({fs.get('gloss', '')}, {fs.get('founded')}–{fs.get('fell')}): {fs.get('cause', '')}"
                    break

        # Great projects
        projects = list(gp_by_place.get(pid, []))
        if lore_rec.get("projects"):
            for lp in lore_rec["projects"]:
                if isinstance(lp, dict):
                    projects.append(lp)
                elif isinstance(lp, str):
                    projects.append({"note": lp})

        # Nearest 3 already-painted neighbor places
        neighbors = []
        for pp in painted_places:
            if int(pp["id"]) == pid:
                continue
            dx = pp["tile"][0] - x
            dy = pp["tile"][1] - y
            dist_t = math.hypot(dx, dy)
            neighbors.append((dist_t, dx, dy, pp))
        neighbors.sort(key=lambda t: t[0])
        nearest_painted = [
            {
                "id": int(pp["id"]),
                "name": pp["name"],
                "kind": pp["kind"],
                "region": pp["region"],
                "dist_tiles": round(dist_t, 1),
                "dist_km": round(dist_t * 25),
                "direction": compass_from_delta(dx, dy),
            }
            for dist_t, dx, dy, pp in neighbors[:3]
        ]

        # Best-fit local herbs (for flavor on herb-producing villages/forests/peaks)
        res_id = pl.get("resource") or ""
        res_info = None
        if res_id:
            m = mat_by_id.get(res_id)
            res_info = {
                "id": res_id,
                "name": m["name"] if m else res_id,
                "desc": m.get("desc", "") if m else "",
                "kind": m.get("resource_kind", pl.get("site_kind", "")) if m else pl.get("site_kind", ""),
            }

        reg = regions_by_id[int(pl["region"])]
        dossier = {
            "id": pid,
            "name": pl["name"],
            "name_han": pl.get("name_han", ""),
            "gloss": pl.get("gloss", ""),
            "kind": pl["kind"],
            "already_painted": is_painted,
            "region": int(pl["region"]),
            "region_name": reg["name"],
            "region_gloss": reg.get("gloss", ""),
            "tile": [x, y],
            "biome": pl["biome"],
            "elevation_km": pl.get("elevation_km", round(elev_m / 1000.0, 2)),
            "elevation_m": elev_m,
            "temp_c": temp_c,
            "rain_mm": rain_mm,
            "climate_band": climate_band(temp_c, rain_mm),
            "port": bool(pl.get("port", False)),
            "river": bool(pl.get("river", False)),
            "coast": bool(pl.get("coast", False)),
            "on_road": bool(pl.get("on_road", False)),
            "road_type": road_type,
            "array": bool(pl.get("array", False)),
            "livability": pl.get("livability", 0.0),
            "features": features,
            "former_name": pl.get("former_name") or pl.get("former") or "",
            "hall_of": pl.get("hall_of") or "",
            "note": pl.get("note") or "",
            "resource": res_info,
            "site_kind": pl.get("site_kind") or "",
            "site_grade": pl.get("site_grade") or "",
            "qi": {
                "density": round(density, 3),
                "danger": int(pl.get("danger", 1)),
                "essence_tier": e_tier,
                "dominant_element": dom_el,
                "dominant_element_label": ELEMENT_LABELS.get(dom_el, dom_el),
                "top_elements": [
                    {"element": el, "label": ELEMENT_LABELS.get(el, el), "share": round(sh, 1)}
                    for el, sh in sorted_els[:2]
                ],
                "shares": {k: round(v, 2) for k, v in shares.items()},
                "significant_variants": {
                    k: {"label": ELEMENT_LABELS.get(k, k), "share": v}
                    for k, v in sig_variants.items()
                },
            },
            "compass": {
                "summary": compass_summary,
                "directions": compass_dirs,
            },
            "province": prov_info,
            "lore_record": {
                "look": lore_rec.get("look", ""),
                "lore": lore_rec.get("lore", ""),
                "history": lore_rec.get("history", ""),
                "special": lore_rec.get("special", ""),
                "levels": lore_rec.get("levels", ""),
            },
            "holder": holder_key,
            "territory": terr_key,
            "holder_sect": holder_sect,
            "territory_sect": terr_sect,
            "people": {
                "living_count": len(stationed),
                "born_count": born_by_place.get(pid, 0),
                "notable_living": top_people,
            },
            "historical_events": event_notes,
            "fallen_sect": fallen_note,
            "great_projects": projects,
            "nearest_painted": nearest_painted,
        }

        all_dossiers.append(dossier)
        if is_painted:
            by_region_painted[int(pl["region"])].append(dossier)
        else:
            unpainted_dossiers.append(dossier)
            by_region_unpainted[int(pl["region"])].append(dossier)

    # Write outputs
    os.makedirs(os.path.join(OUT_DIR, "dossiers_by_region"), exist_ok=True)

    dossiers_payload = {
        "schema_version": 1,
        "total_places": len(all_dossiers),
        "painted_count": len(all_dossiers) - len(unpainted_dossiers),
        "unpainted_count": len(unpainted_dossiers),
        "missing_lore_count": missing_lore,
        "missing_province_count": missing_prov,
        "places": unpainted_dossiers,
    }
    with open(os.path.join(OUT_DIR, "dossiers.json"), "w", encoding="utf-8") as fh:
        json.dump(dossiers_payload, fh, ensure_ascii=False, indent=1)

    region_summaries = []
    for reg in sorted(cont["regions"], key=lambda r: r["id"]):
        rid = int(reg["id"])
        unp = by_region_unpainted[rid]
        pnt = by_region_painted[rid]
        kinds_unp = dict(sorted(collections.Counter(p["kind"] for p in unp).items(), key=lambda kv: -kv[1]))
        kinds_pnt = dict(sorted(collections.Counter(p["kind"] for p in pnt).items(), key=lambda kv: -kv[1]))

        # Write per-region dossier file
        reg_file = os.path.join(OUT_DIR, "dossiers_by_region", f"r{rid:02d}.json")
        with open(reg_file, "w", encoding="utf-8") as fh:
            json.dump(
                {
                    "region_id": rid,
                    "region_name": reg["name"],
                    "region_han": reg.get("name_han", ""),
                    "region_gloss": reg.get("gloss", ""),
                    "unpainted_count": len(unp),
                    "painted_count": len(pnt),
                    "places": unp,
                },
                fh,
                ensure_ascii=False,
                indent=1,
            )

        # Aggregate controlling sects & goods across all places in this region
        sects_in_reg = collections.Counter()
        goods_in_reg = collections.Counter()
        biomes_unp = collections.Counter()
        temps = []
        rains = []
        for p in unp + pnt:
            if p["holder"]:
                sects_in_reg[p["holder"]] += 1
            if p["province"] and p["province"].get("main_good"):
                goods_in_reg[p["province"]["main_good"]] += 1
            temps.append(p["temp_c"])
            rains.append(p["rain_mm"])
        for p in unp:
            biomes_unp[p["biome"]] += 1

        # Pick diverse existing painted examples (preferring town/village/minor_seat/great_seat/city/natural)
        pnt_examples = [
            {
                "id": p["id"],
                "name": p["name"],
                "kind": p["kind"],
                "biome": p["biome"],
                "look": p["lore_record"]["look"][:180],
            }
            for p in pnt
        ]

        r_holder = sect_catalog.get(reg.get("holder", ""))
        region_summaries.append(
            {
                "region_id": rid,
                "name": reg["name"],
                "name_han": reg.get("name_han", ""),
                "gloss": reg.get("gloss", ""),
                "landmass": reg.get("landmass", "main"),
                "centre_tile": reg.get("centre_tile"),
                "mean_temp_c": reg.get("mean_temp_c"),
                "mean_rain_mm": reg.get("mean_rain_mm"),
                "place_temp_range_c": [round(min(temps), 1), round(max(temps), 1)] if temps else None,
                "climate_band": climate_band(reg.get("mean_temp_c", 12), reg.get("mean_rain_mm", 900)),
                "biomes": reg.get("biomes", []),
                "unpainted_biomes": dict(biomes_unp.most_common()),
                "region_holder": {
                    "key": reg.get("holder", ""),
                    "name": r_holder["name"] if r_holder else reg.get("holder", ""),
                    "gloss": r_holder.get("gloss", "") if r_holder else "",
                    "leans": r_holder.get("leans", []) if r_holder else [],
                },
                "controlling_sects": [
                    {
                        "key": k,
                        "name": sect_catalog[k]["name"] if k in sect_catalog else k,
                        "places": c,
                    }
                    for k, c in sects_in_reg.most_common(6)
                ],
                "top_goods": [
                    {"code": g, "label": GOOD_CODE_LABELS.get(g, g), "places": c}
                    for g, c in goods_in_reg.most_common(5)
                ],
                "unpainted_count": len(unp),
                "painted_count": len(pnt),
                "unpainted_by_kind": kinds_unp,
                "painted_by_kind": kinds_pnt,
                "painted_examples": pnt_examples,
            }
        )

    with open(os.path.join(OUT_DIR, "region_summary.json"), "w", encoding="utf-8") as fh:
        json.dump(
            {
                "schema_version": 1,
                "region_count": len(region_summaries),
                "total_unpainted": len(unpainted_dossiers),
                "total_painted": len(all_dossiers) - len(unpainted_dossiers),
                "regions": region_summaries,
            },
            fh,
            ensure_ascii=False,
            indent=1,
        )

    print(
        f"Done! Total places: {len(all_dossiers)} | Painted: {len(all_dossiers) - len(unpainted_dossiers)} | "
        f"Unpainted dossiers: {len(unpainted_dossiers)} across {len(region_summaries)} regions."
    )
    print(f"Coverage checks: missing_lore={missing_lore}, missing_province={missing_prov}")
    kind_totals = collections.Counter(p["kind"] for p in unpainted_dossiers)
    print("Unpainted by kind:", dict(kind_totals.most_common()))


if __name__ == "__main__":
    main()
