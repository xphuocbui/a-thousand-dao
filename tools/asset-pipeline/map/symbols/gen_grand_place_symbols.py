"""Generate, post-process, install, and QC-sheet Grand Illuminated Ivory-White map symbols.

Uses OpenAI `gpt-image-2` (`quality="low"`, `size="1024x1024"`, `output_format="png"`).
Note: `gpt-image-2` returns HTTP 400 on `background="transparent"`, so we paint on a flat pure
chroma-magenta (`#FF00FF`) background (`background="opaque"`) and perform edge-protected chroma
matting + despill to clean RGBA transparency. Pure magenta avoids all collision with emerald-jade,
celadon-teal, azure, gold, vermilion, and pine foliage inside the symbols.

Batch 1 (24 icons):
  - generics    (7): assets/map/symbols/<kind>.png
  - great_sects (7): assets/map/symbols/places/<cid>.png
  - gp_symbols (10): assets/map/symbols/gp_<kind>.png

Batch 2 (56 icons — dynamically discovered from world_continent.json & world_place_lore.json):
  - minor_seats (43): assets/map/symbols/places/<cid>.png
  - sect_halls  (13): assets/map/symbols/places/<cid>.png

Raw masters are saved under `tools/asset-pipeline/map/symbols/ai/openai_grand/` (gitignored).
Installed assets are 256x256 RGBA PNGs with connected-component dust filtering, bottom-standing
tile anchor alignment (`PAD=18`), and unified warm-espresso drop shadow, plus `mipmaps/generate=true`
maintained in Godot `.png.import` files.

Usage (from repo root):
  python -I tools/asset-pipeline/map/symbols/gen_grand_place_symbols.py [options]

Options:
  --set batch1|generics|great_sects|gp_symbols|batch2|minor_seats|sect_halls|all
                                                     Asset group to run (default: batch1)
  --only id1,id2                                     Comma-separated IDs (e.g. great_seat,2,9,1)
  --install-only                                     Skip API calls; re-install from raw masters + QC
  --qc-only                                          Only rebuild the QC contact sheet(s)
  --force                                            Regenerate raw masters even if already on disk
  --dry                                              Print job list & sample prompts without API calls
  --jobs 6                                           ThreadPoolExecutor concurrency (default: 6)
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import glob
import json
import os
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))

RAW_ROOT = os.path.join(HERE, "ai", "openai_grand")
OUT_SYMBOLS = os.path.join(ROOT, "assets", "map", "symbols")
OUT_PLACES = os.path.join(OUT_SYMBOLS, "places")
MAP_OVERVIEW_PATH = os.path.join(ROOT, "assets", "map", "map_paper_overview.jpg")
WORLD_CONTINENT_PATH = os.path.join(ROOT, "assets", "data", "world_continent.json")
WORLD_PLACE_LORE_PATH = os.path.join(ROOT, "assets", "data", "world_place_lore.json")
QC_DIR = os.path.join(ROOT, "production", "qa", "evidence", "map-ux-overnight")
QC_SHEET_BATCH1 = os.path.join(QC_DIR, "qc_grand_symbols_batch1.png")
QC_SHEET_BATCH2A = os.path.join(QC_DIR, "qc_grand_symbols_batch2a.png")
QC_SHEET_BATCH2B = os.path.join(QC_DIR, "qc_grand_symbols_batch2b.png")

MODEL = "gpt-image-2"
IMAGE_SIZE = "1024x1024"
IMAGE_QUALITY = "low"
IMAGE_BG = "opaque"  # gpt-image-2 rejects background="transparent" (HTTP 400); keyed from flat #FF00FF

# Installed icon geometry (256x256 RGBA, bottom-standing tile anchor)
OUT_SIDE = 256
OUT_PAD = 18
SHADOW_COLOR = (40, 26, 14)
SHADOW_ALPHA_SCALE = 0.55
SHADOW_OFFSET = (5, 7)
SHADOW_BLUR_RADIUS = 5

STYLE_TEMPLATE = (
    "A single grand, iconic, borderless cartographic map landmark symbol for an East Asian "
    "cultivation (xianxia) grand-strategy painted map, centered with ~12%% clean margin on a "
    "completely flat, uniform pure neon chroma-magenta (#FF00FF) solid background (no gradients, "
    "no texture, no lighting variation, no shadow on the magenta). Elevated three-quarter "
    "architectural miniature with bold, chunky, heroic silhouette clarity designed to read crisply "
    "at 36-76 pixels against dark forests, mountains, and warm parchment terrain.\n"
    "SUBJECT: %s.\n"
    "STRICT COLOR, SCALE & INK STYLE:\n"
    "- Main color (~70-75%% of the icon): BRIGHT, luminous pure ivory-white and porcelain-cream "
    "(#FFFCF5 highlights, #FFF8EA primary body, with minimal soft warm cream shading #EAD9BC — "
    "keep walls and stonework crisp bright white, NOT yellow-tan!) for almost all walls, stonework, "
    "terraces, towers, mountain silhouettes, bridges, stairs, and cloud wisps so the silhouette pops "
    "vividly against dark map terrain.\n"
    "- Accent color (~20-30%% of the icon ONLY): rich, saturated glazed-tile or mineral accent color "
    "strictly limited to the signature architectural highlights described above (roof tiles, finials, "
    "ridge ornaments, awnings, spirit glow, or ice/lava details) so the piece remains unmistakably "
    "mostly bright ivory-white while instantly distinctive at a glance.\n"
    "- Linework & Composition: bold, crisp, dark sepia-walnut woodblock ink outlines (#28160A) "
    "cleanly enclosing every exterior edge against the flat #FF00FF magenta background. Use grand, "
    "bold, simplified monumental architectural masses with prominent sweeping roofs and clean flat-cel "
    "planes — avoid busy microscopic clutter, tiny crowded windows, or overly tiny fussy shrubs so "
    "the icon stays bold and readable at 44-56 pixels.\n"
    "HARD NEGATIVE CONSTRAINTS:\n"
    "- Completely borderless on pure #FF00FF magenta: ZERO magenta, ZERO hot pink, and ZERO fuchsia "
    "anywhere inside the icon; NO box, NO square border, NO badge, NO circle frame, NO oval ground "
    "disc, NO rectangular ground slab or pedestal plate, NO floating terrain island under the base, "
    "NO painted drop shadow or ambient shadow underneath (end the building base cleanly with a bold "
    "dark walnut outline directly against the flat #FF00FF magenta).\n"
    "- ZERO text, ZERO letters, ZERO Chinese characters, ZERO calligraphy plaques on gates, "
    "ZERO numbers, ZERO seals, ZERO watermarks, ZERO stray floating dots or specks."
)


@dataclass(frozen=True)
class SymbolSpec:
    """Declarative specification for one grand map symbol."""

    group: str
    key: str
    label: str
    subject: str
    dst_rel: str
    raw_rel: str


# A. 7 Generic Settlement Icons (assets/map/symbols/<kind>.png)
GENERICS: list[SymbolSpec] = [
    SymbolSpec(
        group="generics",
        key="great_seat",
        label="great_seat (Grand Sect Citadel)",
        subject=(
            "Grand Immortal Sect Citadel — soaring multi-tiered central pagoda and twin flanking "
            "mountain halls rising proudly above sculpted ivory cloud wisps, mostly luminous ivory-white "
            "stone and walls with imperial burnished-gold glazed roof tiles and a gleaming golden spire finial"
        ),
        dst_rel="assets/map/symbols/great_seat.png",
        raw_rel="generics/great_seat.png",
    ),
    SymbolSpec(
        group="generics",
        key="minor_seat",
        label="minor_seat (Minor Sect Sanctuary)",
        subject=(
            "Cultivation Minor Sect Sanctuary — proud three-tiered upturned-eave pagoda rising from a "
            "walled mountain courtyard with a formal arched gateway, mostly luminous ivory-white masonry "
            "and walls with deep celadon-jade teal glazed roof tiles and subtle burnished-gold ridge tips"
        ),
        dst_rel="assets/map/symbols/minor_seat.png",
        raw_rel="generics/minor_seat.png",
    ),
    SymbolSpec(
        group="generics",
        key="sect_hall",
        label="sect_hall (Sect Branch Hall)",
        subject=(
            "Formal Sect Branch Hall — stately two-story ceremonial hall with sweeping upturned eaves "
            "behind a carved courtyard gatehouse, mostly luminous ivory-white walls and stonework with "
            "rich royal-indigo slate-blue glazed roofs and warm brass ridge trim"
        ),
        dst_rel="assets/map/symbols/sect_hall.png",
        raw_rel="generics/sect_hall.png",
    ),
    SymbolSpec(
        group="generics",
        key="city",
        label="city (Imperial Walled City)",
        subject=(
            "Grand Imperial Walled City — imposing fortified stone city with thick crenelated ramparts, "
            "a soaring triple-eave main gatehouse tower, and clustered inner palace roofs, mostly bright "
            "ivory-white stone walls and courtyards with vivid vermilion-crimson glazed roofs and warm "
            "gold roof finials"
        ),
        dst_rel="assets/map/symbols/city.png",
        raw_rel="generics/city.png",
    ),
    SymbolSpec(
        group="generics",
        key="market",
        label="market (Riverside Market Town)",
        subject=(
            "Riverside Merchant Market Town — clean compact horizontal composition of a graceful "
            "arched luminous ivory-white stone bridge leading directly to bustling whitewashed "
            "trading pavilions and open market stalls, mostly bright pure ivory-white stone bridge "
            "and plaster walls with vivid saffron-ochre and cinnabar-red striped fabric awnings "
            "(empty #FF00FF magenta directly under the bridge arch; NO painted blue river water "
            "patch or boats below the bridge)"
        ),
        dst_rel="assets/map/symbols/market.png",
        raw_rel="generics/market.png",
    ),
    SymbolSpec(
        group="generics",
        key="town",
        label="town (Provincial Town)",
        subject=(
            "Walled Provincial Town — tidy cluster of pitched-roof courtyard houses enclosed by a modest "
            "crenelated town wall and simple arched gate, mostly luminous ivory-white plaster walls and "
            "stonework with muted charcoal-slate tiled roofs"
        ),
        dst_rel="assets/map/symbols/town.png",
        raw_rel="generics/town.png",
    ),
    SymbolSpec(
        group="generics",
        key="village",
        label="village (Farming Village)",
        subject=(
            "Quiet Farming Village — humble, low, compact cozy cluster of three small farmhouses "
            "with bright luminous pure porcelain-white plaster walls (#FFFCF5) and a simple low "
            "ivory-white stone-and-timber fence (NO green grass lawn, NO brown dirt ground slab), "
            "clearly humbler and simpler in silhouette than a walled town, with soft pale warm "
            "straw-ochre thatched roofs as the only colored accent (~25% of the icon)"
        ),
        dst_rel="assets/map/symbols/village.png",
        raw_rel="generics/village.png",
    ),
]

# B. 7 Great Sect Bespoke Icons (assets/map/symbols/places/<cid>.png)
GREAT_SECTS: list[SymbolSpec] = [
    SymbolSpec(
        group="great_sects",
        key="2",
        label="2 — Tung Dao Cung",
        subject=(
            "Tung Dao Cung — grand tiered immortal palace halls and a long dramatic sweeping covered "
            "ridge-gallery winding down a rocky mountain spine flanked by stylized mountain pines, mostly "
            "luminous ivory-white stone walls, cliffs, and gallery with deep slate-teal glazed roof tiles "
            "and subtle pale peach-blossom accents"
        ),
        dst_rel="assets/map/symbols/places/2.png",
        raw_rel="great_sects/2.png",
    ),
    SymbolSpec(
        group="great_sects",
        key="5",
        label="5 — Thien Xu Tong",
        subject=(
            "Thien Xu Tong — monumental seven-terrace imperial sect complex stepping proudly up a "
            "sweeping curved mountain ridge, crowned by a grand summit hall and a tall slender celestial "
            "spire, mostly luminous ivory-white marble terraces and rock with radiant imperial gold "
            "glazed roofs and an antique gold-bronze spire"
        ),
        dst_rel="assets/map/symbols/places/5.png",
        raw_rel="great_sects/5.png",
    ),
    SymbolSpec(
        group="great_sects",
        key="214",
        label="214 — Bang Tam Cac",
        subject=(
            "Bang Tam Cac — towering snow-white multi-tiered sanctuary halls and a tall slender "
            "octagonal pagoda crowning a dramatic jagged peak rising from frozen glacial ice sheets, "
            "mostly luminous pure ivory-white marble and snow with crisp glacial ice-cerulean glazed "
            "roof eaves and pale sapphire crystal-ice base accents"
        ),
        dst_rel="assets/map/symbols/places/214.png",
        raw_rel="great_sects/214.png",
    ),
    SymbolSpec(
        group="great_sects",
        key="449",
        label="449 — Phuong Minh Cung",
        subject=(
            "Phuong Minh Cung — dramatic grand tiered vermilion-and-ivory mountain citadel climbing a "
            "steep volcanic peak beneath a stylized curled white-and-amber smoke plume, mostly luminous "
            "ivory-white walls and mountain silhouette with rich cinnabar-crimson glazed roofs and warm "
            "amber-gold volcanic ridge glow"
        ),
        dst_rel="assets/map/symbols/places/449.png",
        raw_rel="great_sects/449.png",
    ),
    SymbolSpec(
        group="great_sects",
        key="558",
        label="558 — Lac Ha Tong",
        subject=(
            "Lac Ha Tong — majestic twin mountain-shoulder sanctuaries crowned with soaring tiered "
            "pagodas, linked dramatically across the central chasm by an ornate curving cloud-and-timber "
            "sky-bridge, mostly luminous ivory-white stone peaks and halls with warm sunset-rose and "
            "coral-vermilion glazed roof tiles and pale golden cloud accents"
        ),
        dst_rel="assets/map/symbols/places/558.png",
        raw_rel="great_sects/558.png",
    ),
    SymbolSpec(
        group="great_sects",
        key="874",
        label="874 — Thinh Vu Lau",
        subject=(
            "Thinh Vu Lau — commanding storm-peak citadel shaped like a monumental terraced drum-tower "
            "fortress with grand upturned-eave pavilions, dramatic draped bronze rain-chains, and a bold "
            "stylized golden lightning spire, mostly luminous ivory-white fortress masonry and mountain "
            "with deep storm-indigo royal-violet glazed roofs and gleaming bronze-gold chains and finial"
        ),
        dst_rel="assets/map/symbols/places/874.png",
        raw_rel="great_sects/874.png",
    ),
    SymbolSpec(
        group="great_sects",
        key="1110",
        label="1110 — Thuy Vi Tong",
        subject=(
            "Thuy Vi Tong — majestic grand mountain sanctuary featuring one soaring prominent "
            "double-eave main hall and three bold tiered sanctuary pavilions stepping up bright "
            "porcelain-white carved mountain terraces and ivory cloud wisps, framed by a few bold "
            "sculpted ancient spirit-pines and clean curved ivory terrace walls, mostly bright "
            "luminous pure ivory-white (#FFFCF5) halls, stairs, cliffs, and clouds with rich "
            "emerald-jade glazed roof tiles and antique gold eaves (keep shapes bold and monumental, "
            "avoid dense tiny crowded bushes)"
        ),
        dst_rel="assets/map/symbols/places/1110.png",
        raw_rel="great_sects/1110.png",
    ),
]

# C. 10 Great Project Monument Symbols (assets/map/symbols/gp_<kind>.png)
GP_SYMBOLS: list[SymbolSpec] = [
    SymbolSpec(
        group="gp_symbols",
        key="gp_tu_linh_dai_tran",
        label="gp_tu_linh_dai_tran",
        subject=(
            "Grand Spirit-Gathering Array Monument — grand central tiered spirit-gathering pagoda ringed "
            "symmetrically by four tall carved stone obelisks, mostly luminous ivory-white stonework and "
            "pagoda walls with luminous golden-jade formation runes and burnished gold pagoda roofs"
        ),
        dst_rel="assets/map/symbols/gp_tu_linh_dai_tran.png",
        raw_rel="gp_symbols/gp_tu_linh_dai_tran.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_linh_mach_cu",
        label="gp_linh_mach_cu",
        subject=(
            "Grand Spirit-Vein Aqueduct Monument — monumental three-arch white-jade spirit aqueduct "
            "crowned by an ornate curved-roof central sluice pavilion, mostly luminous ivory-white stone "
            "masonry with bright azure-cyan flowing spirit-water arch channels and deep teal pavilion roof"
        ),
        dst_rel="assets/map/symbols/gp_linh_mach_cu.png",
        raw_rel="gp_symbols/gp_linh_mach_cu.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_linh_dien",
        label="gp_linh_dien",
        subject=(
            "Grand Spirit-Herb Terraces Monument — grand stacked mountain spirit-herb terraces crowned "
            "by a sweeping curved-roof harvest shrine pavilion, mostly luminous ivory-white carved "
            "terraces and walls with vibrant emerald-jade spirit-herb bands and burnished gold shrine eaves"
        ),
        dst_rel="assets/map/symbols/gp_linh_dien.png",
        raw_rel="gp_symbols/gp_linh_dien.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_thien_the",
        label="gp_thien_the",
        subject=(
            "Heavenly Stairway Monument — monumental twin steep mountain peaks linked near the summit by "
            "a soaring sky-bridge and a dramatic zigzagging marble stairway of ten thousand steps climbing "
            "upward, mostly luminous ivory-white peaks and marble stairs with imperial gold archways and "
            "vermilion-trimmed sky-bridge roof"
        ),
        dst_rel="assets/map/symbols/gp_thien_the.png",
        raw_rel="gp_symbols/gp_thien_the.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_thuong_hoi_quan",
        label="gp_thuong_hoi_quan",
        subject=(
            "Imperial Trade Guild Palace Monument — grand imperial twin-gabled trade guild palace with "
            "a broad ceremonial arched gate and ornate tiered courtyards, mostly luminous ivory-white "
            "walls and stone steps with rich cinnabar-crimson and saffron-gold glazed roofs"
        ),
        dst_rel="assets/map/symbols/gp_thuong_hoi_quan.png",
        raw_rel="gp_symbols/gp_thuong_hoi_quan.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_hai_de",
        label="gp_hai_de",
        subject=(
            "Coastal Beacon Breakwater Monument — soaring tiered coastal beacon lighthouse pagoda "
            "standing atop a monumental curved stone harbour breakwater above sculpted stylized waves, "
            "mostly luminous ivory-white tower and stone breakwater with cerulean-blue wave accents and "
            "a glowing warm amber-gold beacon lantern crown"
        ),
        dst_rel="assets/map/symbols/gp_hai_de.png",
        raw_rel="gp_symbols/gp_hai_de.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_ho_thanh_dai_tran",
        label="gp_ho_thanh_dai_tran",
        subject=(
            "Citadel Protective Formation Monument — imposing fortified ivory-white citadel gatehouse "
            "with twin watchtowers and deep crimson glazed roofs, crowned by a single bold SOLID "
            "OPAQUE burnished-gold and pale-ivory sculpted protective arch band with crisp dark "
            "walnut ink outlines arcing cleanly from tower to tower (NO translucent semi-transparent "
            "dome glow, NO faint thin rays against the background)"
        ),
        dst_rel="assets/map/symbols/gp_ho_thanh_dai_tran.png",
        raw_rel="gp_symbols/gp_ho_thanh_dai_tran.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_tang_kinh_cac",
        label="gp_tang_kinh_cac",
        subject=(
            "Imperial Scripture Pavilion Monument — soaring majestic five-story octagonal imperial "
            "scripture library pagoda with grand sweeping upturned eaves and pointed spire, mostly "
            "luminous ivory-white pagoda walls with deep sapphire-indigo glazed eaves and a gleaming "
            "burnished gold spire"
        ),
        dst_rel="assets/map/symbols/gp_tang_kinh_cac.png",
        raw_rel="gp_symbols/gp_tang_kinh_cac.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_dan_lo",
        label="gp_dan_lo",
        subject=(
            "Sacred Grand Alchemy Furnace Monument — colossal sacred three-legged ritual alchemy "
            "furnace cauldron resting on a carved stepped stone plinth with swirling stylized steam "
            "rising above, mostly luminous ivory-white stonework, cauldron body, and steam with an "
            "antique bronze-gold cauldron band and glowing crimson-amber furnace core"
        ),
        dst_rel="assets/map/symbols/gp_dan_lo.png",
        raw_rel="gp_symbols/gp_dan_lo.png",
    ),
    SymbolSpec(
        group="gp_symbols",
        key="gp_tinh_that",
        label="gp_tinh_that",
        subject=(
            "Immortal Hermit Sanctuary Monument — serene elevated hexagonal immortal hermit pavilion "
            "perched atop a dramatic pinnacle peak beside a sculpted gnarled pine and ivory cloud wisps, "
            "mostly luminous ivory-white peak, pavilion walls, and clouds with celadon-jade roof tiles "
            "and a pale violet-indigo twilight spire accent"
        ),
        dst_rel="assets/map/symbols/gp_tinh_that.png",
        raw_rel="gp_symbols/gp_tinh_that.png",
    ),
]

BATCH1_SPECS: list[SymbolSpec] = GENERICS + GREAT_SECTS + GP_SYMBOLS

# D. Batch 2 Lore-Grounded Architectural Subjects (43 minor_seats + 13 sect_halls)
# Discovered dynamically from assets/map/symbols/places/*.png + world_continent.json + world_place_lore.json.
# Minor Seat tier palette: ~70-75% bright luminous ivory-white stonework/walls/cliffs/clouds + bold
# sepia-walnut outlines, accented with celadon-jade / teal glazed roofs (or tasteful canonical mineral
# accents where lore explicitly highlights frost-blue, volcanic-amber, or cinnabar-furnace) and subtle
# antique-brass finials; clearly proud & distinctive, slightly more compact than the 7 Great Sects.
MINOR_SEAT_SUBJECTS: dict[int, str] = {
    9: (
        "Hong Lo Coc — compact tiered coastal forge sanctuary climbing bright luminous ivory-white "
        "stepped stone terraces to a stout furnace chimney tower puffing a neat curled ivory-white "
        "steam plume, mostly bright pure ivory-white walls, rock terraces, and steam with deep "
        "cinnabar-terracotta glazed eave roofs, a warm glowing amber-coal furnace mouth, and antique-brass trim"
    ),
    10: (
        "Van Khoi Quan — wind-carved mountain-shoulder Taoist sanctuary with stepped bright luminous "
        "ivory-white stone halls climbing beside a cantilevered viewing pavilion jutting over sculpted "
        "curling ivory-white valley cloud wisps, mostly bright pure ivory-white walls, rock shoulder, "
        "and clouds with celadon-jade teal glazed curved roofs and subtle antique-brass finials"
    ),
    11: (
        "Van Hac Vien — dramatic chasm academy featuring a bold hexagonal pavilion perched atop a "
        "slender bright luminous ivory-white rock spire flanked by stepped courtyard academy halls and "
        "two bold sculpted mountain pines, mostly bright pure ivory-white stone spire and walls with "
        "deep celadon-jade teal glazed upturned roofs and antique-brass roof tips"
    ),
    12: (
        "Thai Chi Coc — sheltered herb-valley sanctuary with curved stepped bright luminous ivory-white "
        "stone terraces leading up to a serene courtyard pavilion flanked by two bold sculpted carved "
        "stone lingzhi-mushroom pedestals, mostly bright pure ivory-white terraces and walls with "
        "celadon-jade teal glazed roofs, emerald-jade terrace herb bands, and antique-brass finials"
    ),
    13: (
        "Lang Dao Mon — river-mariner sect sanctuary fronted by a bold iconic arched gateway built from "
        "two giant upright upturned wooden boat hulls meeting overhead, with tiered bright luminous "
        "ivory-white halls stepping behind it, mostly bright pure ivory-white hull-arch and walls with "
        "deep celadon-teal glazed roofs and antique-brass prow ornaments (NO painted water slab beneath)"
    ),
    14: (
        "Cuu Cao Phai — crane-sanctuary sect complex featuring a proud four-roofed pagoda rising behind "
        "two slender elevated roost towers topped with round watch-platforms and stylized perched white "
        "cranes, mostly bright luminous ivory-white towers, walls, and cranes with celadon-jade teal "
        "glazed pagoda roofs and subtle cinnabar-lacquer pillar accents"
    ),
    16: (
        "Da Quang Mon — fortified steppe bastion with bold crenelated bright luminous ivory-white "
        "ramparts and courtyard hall, crowned at front center by a proud tall carved stone pillar "
        "holding a broad ceremonial cup with a glowing emerald-jade flame-orb, mostly bright pure "
        "ivory-white bastion walls and pillar with celadon-teal glazed eaves and antique-brass trim"
    ),
    17: (
        "Trac Anh Dai — coastal knoll sanctuary with tiered bright luminous ivory-white stone halls "
        "stepping down to a broad carved stone terrace framed by sleek slender bamboo poles bearing "
        "short fluttering ribbons (ZERO text, NO painted river slab), mostly bright pure ivory-white "
        "stonework and walls with celadon-jade teal glazed roofs and antique-brass pole tips"
    ),
    19: (
        "Muc Van Trang — sweeping coastal-ridge equestrian manor stepping up bright luminous ivory-white "
        "stone-walled terraces to a tall prominent timber-framed stable-tower crowned with a broad "
        "sweeping curved roof and arched front gateway, mostly bright pure ivory-white walls and arches "
        "with celadon-jade teal glazed roofs and warm antique-brass ridge finials"
    ),
    20: (
        "Thien Bao Trai — artifact-refining hilltop sanctuary crowned by a proud tall three-tiered "
        "pagoda ringed by compact walled terrace chimneys venting tidy stylized curling ivory-white and "
        "pale-gold smoke wisps, mostly bright pure ivory-white pagoda walls and stone masonry with "
        "celadon-jade teal glazed roofs and gleaming burnished antique-gold ridges"
    ),
    21: (
        "Nam Pho Duong — forest talisman sanctuary featuring a stately sweeping double-eave hall framed "
        "by two bold sculpted pines and tidy hanging saffron-amber cloth tassels beneath the eaves "
        "(ZERO written text or symbols), mostly bright luminous ivory-white hall walls and carved stone "
        "base with celadon-jade teal glazed roofs and warm saffron-gold ridge accents"
    ),
    22: (
        "Cung Tinh Quan — highland astronomical abbey featuring a formal U-shaped bright luminous "
        "ivory-white courtyard sanctuary framing a prominent oversized sculpted celestial armillary "
        "sphere of nested bronze rings open to the sky, mostly bright pure ivory-white walls and stone "
        "plinth with deep celadon-teal glazed roofs and verdigris-bronze & gold armillary rings"
    ),
    23: (
        "Thoi Tinh Mon — mountain sword-quenching forge sanctuary with stepped bright luminous "
        "ivory-white granite halls climbing a rocky shoulder beside carved stone quenching troughs "
        "venting bold stylized curling ivory-white steam plumes, mostly bright pure ivory-white walls, "
        "rock, and steam with deep slate-teal celadon roofs and warm ember-amber forge glow"
    ),
    24: (
        "Phat Y Coc — serene sword-valley sanctuary fronted by a tall prominent freestanding bright "
        "luminous ivory-white carved stone pailou archway with a completely blank smooth lintel (ZERO "
        "text or characters) framing quiet tiered courtyard halls behind, mostly bright pure ivory-white "
        "stone arch and halls with celadon-jade teal glazed roofs and antique-brass eaves"
    ),
    25: (
        "Truc Thuc Vien — serene bamboo-estate sanctuary featuring a graceful central courtyard hall "
        "rising from clean curved bright luminous ivory-white stepped terraces flanked by bold clusters "
        "of tall stylized bamboo stalks, mostly bright pure ivory-white terrace walls and hall plaster "
        "with celadon-jade green bamboo-tiled roofs and warm golden-ochre bamboo accents"
    ),
    28: (
        "Xuyen Lam Mon — mountain-pass gatehouse sanctuary featuring a bold fortified bright luminous "
        "ivory-white stone gatehouse and curved-roof watch pavilion perched at the top of a dramatic "
        "descending carved stone stairway flanked by two bold jungle palms, mostly bright pure "
        "ivory-white stonework and stairs with celadon-jade teal glazed roofs and antique-brass finials"
    ),
    29: (
        "Phan Vu Duong — volcanic-vent martial sanctuary with tiered bright luminous ivory-white stone "
        "halls rising above sculpted rocky vents billowing neat ivory steam wisps and a proud slender "
        "mast flying a bold solid crimson triangular pennant (ZERO text), mostly bright pure ivory-white "
        "halls and stone with cinnabar-vermilion glazed roofs and warm amber volcanic vent glow"
    ),
    184: (
        "Le Hoa Am — high-altitude glacier-peak hermitage with bright pure snow-white ivory sanctuary "
        "halls nestled against a dramatic faceted glacier pyramid peak above ivory clouds beside a bold "
        "hanging antique-bronze bell in a stone belfry, mostly luminous pure ivory-white peak, clouds, "
        "and walls with crisp frost-cerulean ice-blue glazed roofs and gleaming bronze bell"
    ),
    193: (
        "Le Tuyen Phai — lakeside dawn sanctuary featuring a graceful elevated courtyard pavilion with "
        "stepped bright luminous ivory-white stone terraces and a prominent gleaming circular antique-gold "
        "bronze mirror mounted cleanly beneath the central gable (NO painted lake slab), mostly bright "
        "pure ivory-white halls and stone terraces with celadon-jade teal glazed roofs and warm gold mirror"
    ),
    230: (
        "Thu Phan Cac — hilltop memorial sanctuary featuring a stately central tiered pavilion flanked "
        "symmetrically by twin slender hexagonal stone lantern-towers and stylized bamboo fronds, mostly "
        "bright luminous pure ivory-white walls, stone plinth, and twin towers with deep celadon-teal "
        "glazed curved roofs and antique-brass lantern finials"
    ),
    260: (
        "Ham Nguyet Trang — stilt-built water-manor sanctuary featuring interconnected bright luminous "
        "ivory-white pavilions elevated on crisp sturdy carved pilings linked by a graceful arched "
        "covered gallery bridge (empty #FF00FF magenta below the stilts; NO painted blue lake slab), "
        "mostly bright pure ivory-white halls and gallery with celadon-teal glazed roofs and brass eaves"
    ),
    263: (
        "Hong Dau Trang — secluded tropical garden manor featuring a cozy tiered bright luminous "
        "ivory-white courtyard pavilion entered through a graceful round moon-arch trellised with bold "
        "stylized green leaves and vivid scarlet-red berry clusters, mostly bright pure ivory-white walls "
        "and stone terrace with deep celadon-jade glazed roofs and vivid scarlet-vermilion vine accents"
    ),
    302: (
        "Binh Thuy Mon — coastal stilt-hall sanctuary featuring a bold multi-gabled bright luminous "
        "ivory-white Tide Hall elevated on sturdy tall pilings above dramatic jagged sculpted "
        "crimson-terracotta wave-breaker baffles (empty #FF00FF magenta around base; NO painted mud or "
        "water slab), mostly bright pure ivory-white hall walls and stilts with celadon-teal glazed roofs "
        "and cinnabar-crimson weir accents"
    ),
    330: (
        "Bach Vu Cac — grand aviary sanctuary featuring a tall graceful octagonal bright luminous "
        "ivory-white pavilion flanked by symmetrical curved arched bamboo-lattice aviary domes and "
        "stylized perched emerald-tailed birds, mostly bright pure ivory-white pavilion walls and stone "
        "terraces with vivid emerald-teal glazed roofs and antique-gold dome finials"
    ),
    337: (
        "Vong Trieu Duong — coastal beacon sanctuary featuring a compact fortified bright luminous "
        "ivory-white stone walled compound dominated by a tall proud octagonal lantern watchtower crowned "
        "with a glowing warm amber-gold beacon brazier, mostly bright pure ivory-white walls and tower "
        "with celadon-teal glazed roofs and gleaming golden-amber beacon crown"
    ),
    359: (
        "Tran Sa Duong — frontier desert-edge fortress sanctuary featuring a bold compact bright luminous "
        "ivory-white crenelated walled compound with twin square parapet watchtowers and a proud central "
        "command hall, mostly bright pure ivory-white masonry and towers with celadon-teal glazed roofs "
        "and warm ochre-brass ridge trim"
    ),
    361: (
        "Lanh Giang Phai — northern frost-estuary sanctuary featuring sturdy steep-roofed bright luminous "
        "ivory-white hall buildings stepped on pale faceted frost-stone ledges framed by two stylized "
        "snow-dusted fir trees, mostly bright pure ivory-white walls and icy stone with crisp "
        "frost-cerulean glacial-teal glazed roofs and antique-brass ridge tips"
    ),
    364: (
        "Nhan Van Quan — breezy coastal cliffside abbey featuring sweeping curved bright luminous "
        "ivory-white colonnade galleries wrapping a tidy stepped stone terrace topped with sculpted "
        "drifting ivory cloud curls, mostly bright pure ivory-white walls, galleries, and clouds with "
        "celadon-jade teal glazed roofs and subtle antique-brass finials"
    ),
    367: (
        "Nhan Tran Mon — martial formation sanctuary arranged in a dramatic bold V-shaped wild-goose "
        "chevron of bright luminous ivory-white walled halls converging on a proud central command "
        "gatehouse with sweeping upturned eaves, mostly bright pure ivory-white masonry and courtyard "
        "walls with celadon-teal glazed roofs and antique-brass battle-finials"
    ),
    372: (
        "Vu Linh Duong — rain-chime hillside sanctuary featuring an elongated graceful double-eave bright "
        "luminous ivory-white ceremonial hall whose wide sweeping eaves are lined with bold sculpted "
        "hanging antique-bronze chime bells, mostly bright pure ivory-white walls and stepped stone "
        "terrace with celadon-jade teal glazed roofs and gleaming bronze-gold bells"
    ),
    376: (
        "Tuan Tung Duong — mountain-pass patrol sanctuary featuring a sturdy bright luminous ivory-white "
        "longhall anchored at both ends by tall proud twin gable watchtowers flanked by two bold sculpted "
        "pines, mostly bright pure ivory-white walls and stone foundation with celadon-teal glazed roofs "
        "and antique-brass finials"
    ),
    406: (
        "Tam Kiem Duong — frost-headland sword-seeker sanctuary featuring a sturdy elevated bright "
        "luminous ivory-white mountain hall with a bold prominent stepped stone chimney hearth rising "
        "beside its sweeping gable and twin stylized pines, mostly bright pure ivory-white hall walls "
        "and cliff rock with cool glacial-teal glazed roofs and subtle cinnabar-gold ridge finial"
    ),
    423: (
        "Yen Quang Cac — herbal-alchemy sanctuary featuring a charming tight cluster of bright luminous "
        "ivory-white apothecary furnace pavilions with slender vents puffing tidy curling ivory steam "
        "wisps beside a bold sculpted ancient mulberry crown, mostly bright pure ivory-white walls and "
        "steam with celadon-jade teal glazed roofs and antique-brass chimney caps"
    ),
    427: (
        "Chan Kim Cac — ore-refining foundry sanctuary featuring a stout two-storey bright luminous "
        "ivory-white dressed-stone pavilion flanked by twin compact domed smelting kilns venting neat "
        "curling ivory smoke plumes, mostly bright pure ivory-white masonry and kilns with deep "
        "celadon-teal glazed roofs and gleaming burnished copper-gold kiln bands"
    ),
    441: (
        "Coc Vu Quan — rain-blessing hilltop abbey featuring an airy elevated bright luminous ivory-white "
        "open-columned sanctuary pavilion beside a carved round stepped stone rain-altar over clean "
        "emerald terrace steps, mostly bright pure ivory-white walls, altar, and terraces with "
        "celadon-jade teal glazed roofs and emerald-jade terrace trim"
    ),
    519: (
        "Minh Loan Cac — limestone-ridge bell-casting sanctuary featuring tiered bright luminous "
        "ivory-white halls perched on a crisp stepped limestone crag with a bold prominent outdoor "
        "belfry rack displaying gleaming bronze ward-bells, mostly bright pure ivory-white crag and walls "
        "with celadon-teal glazed roofs and burnished antique-gold bells"
    ),
    565: (
        "Hoa Cai Duong — mountain-shelf alchemy sanctuary featuring a proud compact two-tiered bright "
        "luminous ivory-white stone hall crowned by three crisp sculpted stone alchemy chimneys releasing "
        "neat curling ivory-and-saffron steam wisps, mostly bright pure ivory-white walls, rock shelf, "
        "and steam with celadon-teal glazed roofs and warm saffron-amber chimney glow"
    ),
    948: (
        "Suong Tung Cac — frost-pine lantern sanctuary featuring a graceful three-tiered bright luminous "
        "ivory-white pagoda pavilion nestled beside two bold sculpted snow-tipped pines hung with "
        "gleaming warm amber-gold lanterns (ZERO text), mostly bright pure ivory-white pagoda walls and "
        "rock knoll with crisp frost-teal celadon glazed roofs and glowing amber-gold lanterns"
    ),
    1013: (
        "Chuc Ha Cac — proud grand two-tiered coastal silk-weaving sanctuary rising tall on stepped "
        "bright luminous ivory-white stone terraces into a towering double-eave central weaving pavilion "
        "flanked by arched upper and lower open galleries draped inside with vivid crimson-vermilion "
        "woven silk bolts (ZERO text; tall balanced heroic pyramidal silhouette, NOT a flat low bridge), "
        "mostly bright pure ivory-white walls, terraces, and columns with deep celadon-teal glazed roofs, "
        "vivid crimson silk gallery drapes, and burnished antique-gold ridge finials"
    ),
    1063: (
        "Vu An Mon — mist-veiled standing-stone sanctuary featuring compact bright luminous ivory-white "
        "courtyard halls encircled at front by a dramatic arc of tall upright carved ivory-white standing "
        "monoliths wreathed in sculpted curling celadon-ivory mist wisps, mostly bright pure ivory-white "
        "monoliths, halls, and mist with deep celadon-jade glazed roofs"
    ),
    1105: (
        "Ho Lam Duong — forest-warden sanctuary featuring sturdy bright luminous ivory-white courtyard "
        "halls cradling a bold monumental ancient oak whose sculpted crown supports a tiny elevated "
        "upturned-eave watch-platform, mostly bright pure ivory-white walls and stone foundation with "
        "rich celadon-jade glazed roofs and crisp emerald-jade canopy foliage"
    ),
    1262: (
        "Ngao Tuyet Phai — mountain-mine sword sanctuary featuring a crisp proud double-eave bright "
        "luminous ivory-white sword hall with a smoking corner forge chimney rising before dramatic "
        "stepped faceted rock crags, mostly bright pure ivory-white hall walls and crag stone with "
        "celadon-teal glazed roofs and warm antique-brass sword ridge crest"
    ),
    1328: (
        "Hoa Tinh Duong — northern star-scribes sanctuary featuring a clean gabled bright luminous "
        "ivory-white courtyard hall flanked by two sculpted tall northern firs and a bold freestanding "
        "astronomical tripod sighting frame (ZERO text or writing), mostly bright pure ivory-white walls "
        "and stone base with deep celadon-teal glazed roofs and antique-gold star finials"
    ),
}

# Sect Hall tier palette: ~70-75% bright luminous ivory-white masonry & formal courtyard gatehouse
# with bold sepia-walnut ink outlines, accented with rich royal-indigo / slate-blue glazed curved roofs
# and burnished antique-brass ridge trim (matching the generic sect_hall.png family).
SECT_HALL_SUBJECTS: dict[int, str] = {
    1: (
        "Thuy Vi Nhai Duong — mountain-cliff sect branch hall nestled between twin bright luminous "
        "ivory-white crag peaks linked by a dramatic spiraling carved ivory-white stone stairway and a "
        "gnarled cliffside pine beside a formal arched gatehouse, mostly bright pure ivory-white peaks, "
        "stairs, and walls with rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass trim"
    ),
    3: (
        "Cuu Cac — desert-rim frost-well sect branch hall featuring a tall stately bright luminous "
        "ivory-white multi-tiered pavilion rising from formal stepped stone terraces with a prominent "
        "round domed well-house and curling white chill-mist at its front courtyard, mostly bright pure "
        "ivory-white walls and terraces with rich royal-indigo slate-blue glazed curved roofs and "
        "burnished antique-brass finials"
    ),
    4: (
        "Cuu Ha Vien — steppe sect branch hall featuring formal tiered bright luminous ivory-white "
        "courtyard halls fronted prominently by a monumental freestanding circular ivory-white stone "
        "Sunset Ring moon-arch framing the courtyard, mostly bright pure ivory-white stone ring and "
        "walls with rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass ridge trim"
    ),
    6: (
        "Ngo Dong Dinh — crestline sect branch hall featuring formal tiered bright luminous ivory-white "
        "ceremonial pavilions wrapping around one colossal sculpted ancient wutong tree rising proudly "
        "above the central ridgepole, mostly bright pure ivory-white masonry and walls with rich "
        "royal-indigo slate-blue glazed curved roofs, burnished antique-brass trim, and crisp jade tree crown"
    ),
    7: (
        "Vu Lau — rain-tower sect branch hall featuring a tall slender five-eaved bright luminous "
        "ivory-white ceremonial spire perched atop a clean stepped stone terraced hill with dramatic "
        "gleaming antique-brass rain-chains hanging from every upturned eave, mostly bright pure "
        "ivory-white tower and stone terraces with rich royal-indigo slate-blue glazed curved roofs "
        "and burnished brass rain-chains"
    ),
    8: (
        "Ngan Duong — shore-pavilion sect branch hall featuring a stately low bright luminous ivory-white "
        "courtyard manor with a graceful protruding stone jetty framing a clean circular ring of sculpted "
        "white stones at its front (empty #FF00FF magenta outside the stone ring; NO painted blue lake "
        "slab), mostly bright pure ivory-white walls, pier, and stone ring with rich royal-indigo "
        "slate-blue glazed curved roofs and burnished antique-brass trim"
    ),
    15: (
        "Mon Am — frost-orchard sect branch hall featuring bright luminous ivory-white stepped hermitage "
        "halls crowned by a proud three-roofed bell pagoda nestled among sculpted snow-white frosted pear "
        "branches, mostly bright pure ivory-white walls, pagoda, and white blossoms with rich royal-indigo "
        "slate-blue glazed curved roofs and burnished antique-brass bell finial"
    ),
    18: (
        "Khach Tuong Duong — strait-headland sect branch hall featuring formal stepped bright luminous "
        "ivory-white stone courtyard halls rising to a proud two-story main hall beside a tall slender "
        "coastal beacon-mast hung with glowing antique-brass & jade lanterns, mostly bright pure "
        "ivory-white walls and stone quay base with rich royal-indigo slate-blue glazed curved roofs and "
        "burnished brass trim"
    ),
    26: (
        "Tuyen Phong — spring-basin sect branch hall featuring a formal bright luminous ivory-white "
        "three-roofed pagoda and flanking courtyard hall rising above a carved circular white-stone "
        "spring basin on its front terrace, mostly bright pure ivory-white masonry, pagoda, and stone "
        "basin with rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass finials"
    ),
    27: (
        "Nha Mon — coastal moon-gate sect branch hall featuring a stately three-tiered bright luminous "
        "ivory-white ceremonial manor entered through a bold prominent circular stone moon-gate archway "
        "accented with stylized crimson-berry vines, mostly bright pure ivory-white manor walls and "
        "gatehouse with rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass trim"
    ),
    284: (
        "Mai Mon — plum-grove sect branch hall featuring a formal bright luminous ivory-white courtyard "
        "gatehouse and symmetrical inner ceremonial halls framed by two bold sculpted gnarled plum trees "
        "dotted with crisp crimson-red winter blossoms, mostly bright pure ivory-white walls and stone "
        "courtyard with rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass trim"
    ),
    527: (
        "Chung Ben — harbor bell-yard sect branch hall featuring a formal bright luminous ivory-white "
        "walled stone courtyard and prominent central belfry pavilion displaying rows of gleaming "
        "antique-brass bronze bells beneath a tidy curl of ivory foundry smoke, mostly bright pure "
        "ivory-white walls and courtyard masonry with rich royal-indigo slate-blue glazed curved roofs "
        "and burnished antique-brass bells"
    ),
    537: (
        "Van Dien — steppe memorial sect branch hall featuring a quiet formal bright luminous ivory-white "
        "walled stone courtyard with an arched gatehouse, stately main hall, and a serene sculpted "
        "white-stone domed memorial mound rising cleanly behind it, mostly bright pure ivory-white walls "
        "and mound with rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass finials"
    ),
}


def load_batch2_specs() -> tuple[list[SymbolSpec], list[SymbolSpec]]:
    """Dynamically discover all bespoke minor_seat and sect_hall icons in assets/map/symbols/places/.

    Reads world_continent.json and world_place_lore.json so new bespoke places are picked up
    automatically while curated architectural prompts drive visual consistency.
    """
    with open(WORLD_CONTINENT_PATH, "r", encoding="utf-8") as f:
        wc = json.load(f)
    with open(WORLD_PLACE_LORE_PATH, "r", encoding="utf-8") as f:
        lore_places = json.load(f).get("places", {})

    wc_by_id = {int(p["id"]): p for p in wc.get("places", [])}
    png_ids = sorted(
        int(os.path.splitext(os.path.basename(p))[0])
        for p in glob.glob(os.path.join(OUT_PLACES, "*.png"))
        if os.path.splitext(os.path.basename(p))[0].isdigit()
    )

    minor_seats: list[SymbolSpec] = []
    sect_halls: list[SymbolSpec] = []

    for cid in png_ids:
        pdata = wc_by_id.get(cid, {})
        kind = pdata.get("kind")
        if kind not in ("minor_seat", "sect_hall"):
            continue
        ldata = lore_places.get(str(cid), {})
        name = pdata.get("name") or ldata.get("name") or f"Place {cid}"
        look = (ldata.get("look") or "").strip()

        if kind == "minor_seat":
            subject = MINOR_SEAT_SUBJECTS.get(cid)
            if not subject:
                subject = (
                    f"{name} — minor cultivation sect sanctuary inspired by: {look}; "
                    "mostly bright luminous pure ivory-white stone walls and terraces with "
                    "celadon-jade teal glazed curved roofs and subtle antique-brass finials"
                )
            minor_seats.append(
                SymbolSpec(
                    group="minor_seats",
                    key=str(cid),
                    label=f"{cid} — {name}",
                    subject=subject,
                    dst_rel=f"assets/map/symbols/places/{cid}.png",
                    raw_rel=f"batch2/{cid}.png",
                )
            )
        else:
            subject = SECT_HALL_SUBJECTS.get(cid)
            if not subject:
                subject = (
                    f"{name} — formal sect branch hall inspired by: {look}; "
                    "mostly bright luminous pure ivory-white masonry and courtyard gatehouse with "
                    "rich royal-indigo slate-blue glazed curved roofs and burnished antique-brass trim"
                )
            sect_halls.append(
                SymbolSpec(
                    group="sect_halls",
                    key=str(cid),
                    label=f"{cid} — {name}",
                    subject=subject,
                    dst_rel=f"assets/map/symbols/places/{cid}.png",
                    raw_rel=f"batch2/{cid}.png",
                )
            )

    return minor_seats, sect_halls


MINOR_SEAT_SPECS, SECT_HALL_SPECS = load_batch2_specs()
BATCH2_SPECS: list[SymbolSpec] = MINOR_SEAT_SPECS + SECT_HALL_SPECS
ALL_SPECS: list[SymbolSpec] = BATCH1_SPECS + BATCH2_SPECS


def select_specs(which_set: str, only_keys: set[str]) -> list[SymbolSpec]:
    """Return the filtered list of SymbolSpecs for the requested set and --only keys."""
    if which_set == "generics":
        pool = GENERICS
    elif which_set == "great_sects":
        pool = GREAT_SECTS
    elif which_set == "gp_symbols":
        pool = GP_SYMBOLS
    elif which_set == "batch1":
        pool = BATCH1_SPECS
    elif which_set == "minor_seats":
        pool = MINOR_SEAT_SPECS
    elif which_set == "sect_halls":
        pool = SECT_HALL_SPECS
    elif which_set == "batch2":
        pool = BATCH2_SPECS
    elif which_set == "all":
        pool = ALL_SPECS
    else:
        raise ValueError(f"Unknown set: {which_set}")

    if not only_keys:
        return list(pool)

    out: list[SymbolSpec] = []
    for spec in pool:
        aliases = {
            spec.key,
            f"{spec.group}/{spec.key}",
            f"places/{spec.key}",
            spec.key.removeprefix("gp_"),
        }
        if aliases & only_keys:
            out.append(spec)
    return out


def build_prompt(spec: SymbolSpec) -> str:
    """Build the full OpenAI prompt for a SymbolSpec."""
    return STYLE_TEMPLATE % spec.subject


def call_openai_image(prompt: str) -> dict:
    """Invoke OpenAI /v1/images/generations with retry on 429/5xx and transient errors."""
    api_key = os.environ.get("OPENAI_API_KEY", "")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY environment variable is not set")
    payload = {
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": IMAGE_SIZE,
        "quality": IMAGE_QUALITY,
        "output_format": "png",
        "background": IMAGE_BG,
    }
    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=body,
        headers={
            "Authorization": "Bearer " + api_key,
            "Content-Type": "application/json",
        },
    )
    last_err: str | None = None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=600) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")[:400]
            last_err = f"HTTP {e.code}: {err_body}"
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from e
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from e
    raise RuntimeError(last_err or "unknown error")


def paint_one(spec: SymbolSpec, force: bool) -> tuple[str, str, dict | None]:
    """Generate one raw master PNG + metadata sidecar if missing (or if force=True)."""
    raw_path = os.path.join(RAW_ROOT, spec.raw_rel)
    if os.path.exists(raw_path) and not force:
        return spec.key, "skip", None
    os.makedirs(os.path.dirname(raw_path), exist_ok=True)
    prompt = build_prompt(spec)
    try:
        resp = call_openai_image(prompt)
        img_bytes = base64.b64decode(resp["data"][0]["b64_json"])
        with open(raw_path, "wb") as f:
            f.write(img_bytes)
        meta_path = raw_path[:-4] + "-meta.json"
        usage = resp.get("usage")
        with open(meta_path, "w", encoding="utf-8") as f:
            json.dump(
                {
                    "group": spec.group,
                    "key": spec.key,
                    "label": spec.label,
                    "model": MODEL,
                    "size": IMAGE_SIZE,
                    "quality": IMAGE_QUALITY,
                    "background": IMAGE_BG,
                    "prompt": prompt,
                    "usage": usage,
                },
                f,
                ensure_ascii=False,
                indent=2,
            )
        return spec.key, "ok", usage
    except Exception as e:
        return spec.key, f"ERROR: {e}", None


def _connected_components_rle(mask: np.ndarray) -> tuple[np.ndarray, list[dict]]:
    """Fast 8-connected component labeling via row run-length union-find (no scipy needed).

    Returns (label_image_int32, component_stats_list) where each stat dict contains:
      label, area, x0, x1, y0, y1, cx, cy
    """
    h, w = mask.shape
    parent: list[int] = [0]
    runs_by_row: list[list[tuple[int, int, int]]] = [[] for _ in range(h)]

    def find(a: int) -> int:
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a: int, b: int) -> int:
        ra, rb = find(a), find(b)
        if ra == rb:
            return ra
        if ra < rb:
            parent[rb] = ra
            return ra
        parent[ra] = rb
        return rb

    for y in range(h):
        row = mask[y]
        if not row.any():
            continue
        padded = np.empty(w + 2, dtype=np.uint8)
        padded[0] = 0
        padded[1:-1] = row
        padded[-1] = 0
        diff = np.diff(padded.view(np.int8))
        starts = np.nonzero(diff == 1)[0]
        ends = np.nonzero(diff == -1)[0]
        prev_runs = runs_by_row[y - 1] if y > 0 else []
        prev_idx = 0
        n_prev = len(prev_runs)
        cur_runs: list[tuple[int, int, int]] = []
        for s_i, e_i in zip(starts.tolist(), ends.tolist()):
            # 8-connected overlap with previous row: [ps, pe) touches [s_i - 1, e_i + 1)
            while prev_idx < n_prev and prev_runs[prev_idx][1] < s_i:
                prev_idx += 1
            lbl = 0
            j = prev_idx
            while j < n_prev and prev_runs[j][0] <= e_i:
                p_lbl = prev_runs[j][2]
                lbl = p_lbl if lbl == 0 else union(lbl, p_lbl)
                j += 1
            if lbl == 0:
                lbl = len(parent)
                parent.append(lbl)
            cur_runs.append((s_i, e_i, lbl))
        runs_by_row[y] = cur_runs

    # Resolve root labels and paint label image + gather stats
    remap: dict[int, int] = {}
    next_id = 1
    for i in range(1, len(parent)):
        r = find(i)
        if r not in remap:
            remap[r] = next_id
            next_id += 1

    labels = np.zeros((h, w), dtype=np.int32)
    stats: dict[int, list[float]] = {}
    # [area, x0, x1, y0, y1, sum_x, sum_y]
    for y, cur_runs in enumerate(runs_by_row):
        for s_i, e_i, lbl in cur_runs:
            cid = remap[find(lbl)]
            labels[y, s_i:e_i] = cid
            length = e_i - s_i
            st = stats.get(cid)
            if st is None:
                stats[cid] = [
                    length,
                    s_i,
                    e_i,
                    y,
                    y + 1,
                    0.5 * (s_i + e_i - 1) * length,
                    y * length,
                ]
            else:
                st[0] += length
                if s_i < st[1]:
                    st[1] = s_i
                if e_i > st[2]:
                    st[2] = e_i
                if y + 1 > st[4]:
                    st[4] = y + 1
                st[5] += 0.5 * (s_i + e_i - 1) * length
                st[6] += y * length

    comp_list = []
    for cid, st in stats.items():
        area = int(st[0])
        comp_list.append(
            {
                "label": cid,
                "area": area,
                "x0": int(st[1]),
                "x1": int(st[2]),
                "y0": int(st[3]),
                "y1": int(st[4]),
                "cx": float(st[5] / area),
                "cy": float(st[6] / area),
            }
        )
    return labels, comp_list


def remove_stray_specks(rgba: np.ndarray) -> tuple[np.ndarray, int]:
    """Remove isolated dust specks and stray bottom/edge fragments via connected components.

    Keeps the main silhouette and legitimate detached elements (cloud wisps, flanking obelisks,
    smoke plumes) while stripping tiny debris (< 0.2% of main area, or < 0.6% if sitting isolated
    in the outer frame margin or detached below the main base).
    """
    alpha = rgba[..., 3]
    binary = (alpha > 24).astype(np.uint8)
    labels, comps = _connected_components_rle(binary)
    if not comps:
        return rgba, 0

    comps.sort(key=lambda c: c["area"], reverse=True)
    main = comps[0]
    main_area = main["area"]
    h, w = alpha.shape
    min_keep_area = max(32, int(round(main_area * 0.002)))
    edge_min_area = max(64, int(round(main_area * 0.006)))

    keep_ids: set[int] = {main["label"]}
    removed = 0
    for c in comps[1:]:
        area = c["area"]
        if area < min_keep_area:
            removed += 1
            continue
        near_outer_edge = (
            c["cx"] < w * 0.07
            or c["cx"] > w * 0.93
            or c["cy"] < h * 0.06
            or c["cy"] > h * 0.94
        )
        far_below_main = c["y0"] > main["y1"] + int(h * 0.015)
        if area < edge_min_area and (near_outer_edge or far_below_main):
            removed += 1
            continue
        keep_ids.add(c["label"])

    if removed == 0:
        return rgba, 0

    kept_mask = np.isin(labels, list(keep_ids))
    # Dilate kept mask slightly (3px radius) so anti-aliased edge halos of kept shapes stay intact
    kept_pil = Image.fromarray((kept_mask.astype(np.uint8) * 255), mode="L")
    kept_dilated = np.asarray(kept_pil.filter(ImageFilter.MaxFilter(7))) > 0

    cleaned = rgba.copy()
    cleaned[~kept_dilated, 3] = 0
    return cleaned, removed


def key_chroma_background(arr: np.ndarray) -> tuple[np.ndarray, str]:
    """Convert opaque chroma-magenta (#FF00FF) or chroma-green (#00FF00) master to clean RGBA.

    If the input already has transparent corners, returns it unchanged. Uses an edge-protected
    band around core background pixels so interior artwork colors (emerald jade, royal violet,
    sunset rose, etc.) are never accidentally keyed out, then un-premultiplies & despills the
    anti-aliased fringe.
    """
    orig_alpha = arr[..., 3]
    corners_a = [
        int(orig_alpha[0, 0]),
        int(orig_alpha[0, -1]),
        int(orig_alpha[-1, 0]),
        int(orig_alpha[-1, -1]),
    ]
    if max(corners_a) < 16:
        return arr, "native_alpha"

    f = arr.astype(np.float32)
    h, w = f.shape[:2]
    # Sample 16x16 patches from all four corners to measure actual generated chroma color
    patches = np.concatenate(
        [
            f[:16, :16, :3].reshape(-1, 3),
            f[:16, -16:, :3].reshape(-1, 3),
            f[-16:, :16, :3].reshape(-1, 3),
            f[-16:, -16:, :3].reshape(-1, 3),
        ],
        axis=0,
    )
    bg = np.median(patches, axis=0)
    bg_r, bg_g, bg_b = float(bg[0]), float(bg[1]), float(bg[2])
    r, g, b = f[..., 0], f[..., 1], f[..., 2]
    dist_bg = np.sqrt((r - bg_r) ** 2 + (g - bg_g) ** 2 + (b - bg_b) ** 2)

    is_magenta = (min(bg_r, bg_b) - bg_g) > 90.0
    is_green = (bg_g - max(bg_r, bg_b)) > 90.0

    if is_magenta:
        key_val = np.minimum(r, b) - g
        core_bg = (key_val > 72.0) & (dist_bg < 175.0)
        mode = f"chroma_magenta({int(bg_r)},{int(bg_g)},{int(bg_b)})"
    elif is_green:
        key_val = g - np.maximum(r, b)
        core_bg = (key_val > 80.0) & (dist_bg < 140.0)
        mode = f"chroma_green({int(bg_r)},{int(bg_g)},{int(bg_b)})"
    else:
        # Fallback: flood/distance from measured flat corner color
        core_bg = dist_bg < 36.0
        key_val = np.clip(100.0 - dist_bg * 2.0, 0.0, 100.0)
        mode = f"corner_color({int(bg_r)},{int(bg_g)},{int(bg_b)})"

    # Protect interior pixels: only apply soft alpha transition within 4px of core_bg
    core_pil = Image.fromarray((core_bg.astype(np.uint8) * 255), mode="L")
    edge_band = np.asarray(core_pil.filter(ImageFilter.MaxFilter(9))) > 0
    despill_band = np.asarray(core_pil.filter(ImageFilter.MaxFilter(11))) > 0

    alpha = np.ones((h, w), dtype=np.float32)
    alpha[core_bg] = 0.0
    trans = edge_band & (~core_bg)
    if is_magenta or is_green:
        alpha[trans] = np.clip(1.0 - (key_val[trans] - 24.0) / 72.0, 0.0, 1.0)
    else:
        alpha[trans] = np.clip((dist_bg[trans] - 28.0) / 36.0, 0.0, 1.0)

    # Un-premultiply semi-transparent edge pixels against measured bg color to eliminate halo
    out_rgb = f[..., :3].copy()
    semi = trans & (alpha > 0.02) & (alpha < 0.99)
    if semi.any():
        a_s = np.maximum(alpha[semi], 0.22)[:, None]
        inv_a = (1.0 - alpha[semi])[:, None]
        out_rgb[semi] = np.clip((out_rgb[semi] - inv_a * bg[None, :]) / a_s, 0.0, 255.0)

    # Secondary chroma despill on the narrow edge band so zero pink/green fringe survives
    if is_magenta:
        er, eg, eb = out_rgb[..., 0], out_rgb[..., 1], out_rgb[..., 2]
        spill = np.maximum(0.0, np.minimum(er, eb) - eg) * despill_band
        out_rgb[..., 0] = np.clip(er - spill * 0.92, 0.0, 255.0)
        out_rgb[..., 2] = np.clip(eb - spill * 0.92, 0.0, 255.0)
    elif is_green:
        er, eg, eb = out_rgb[..., 0], out_rgb[..., 1], out_rgb[..., 2]
        spill = np.maximum(0.0, eg - np.maximum(er, eb)) * despill_band
        out_rgb[..., 1] = np.clip(eg - spill * 0.95, 0.0, 255.0)

    rgba = np.dstack([out_rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8)
    return rgba, mode


def install_symbol(spec: SymbolSpec) -> dict:
    """Process one 1024x1024 master into a 256x256 RGBA map symbol with drop shadow."""
    raw_path = os.path.join(RAW_ROOT, spec.raw_rel)
    dst_path = os.path.join(ROOT, spec.dst_rel)
    if not os.path.exists(raw_path):
        raise FileNotFoundError(f"Raw master missing: {raw_path}")

    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im)
    keyed, key_mode = key_chroma_background(arr)

    # Check keyed corners before cleaning
    keyed_alpha = keyed[..., 3]
    raw_corner_max = int(
        max(keyed_alpha[0, 0], keyed_alpha[0, -1], keyed_alpha[-1, 0], keyed_alpha[-1, -1])
    )

    cleaned, specks_removed = remove_stray_specks(keyed)
    alpha_u8 = cleaned[..., 3]
    ys, xs = np.nonzero(alpha_u8 > 24)
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError(f"Symbol {spec.key} is completely transparent after cleaning!")

    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    cropped = Image.fromarray(cleaned[y0:y1, x0:x1], mode="RGBA")

    cw, ch = cropped.size
    inner_max = OUT_SIDE - 2 * OUT_PAD  # 220 on 256x256
    scale = inner_max / max(cw, ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    sp = cropped.resize((nw, nh), Image.LANCZOS)

    # Strip faint sub-24 alpha haze on the resized sprite
    sa = np.asarray(sp).copy()
    sa[..., 3] = np.where(sa[..., 3] < 24, 0, sa[..., 3])
    sp = Image.fromarray(sa, mode="RGBA")

    # Bottom-standing alignment matching cut_symbols.py so tile anchor sits cleanly at base
    ox = (OUT_SIDE - nw) // 2
    oy = OUT_SIDE - OUT_PAD - nh

    # Unified soft warm-espresso drop shadow
    shadow = Image.new("RGBA", (OUT_SIDE, OUT_SIDE), (0, 0, 0, 0))
    sh = Image.new("RGBA", sp.size, (*SHADOW_COLOR, 0))
    sh.putalpha(sp.getchannel("A").point(lambda v: int(v * SHADOW_ALPHA_SCALE)))
    sx = ox + SHADOW_OFFSET[0]
    sy = oy + SHADOW_OFFSET[1]
    shadow.alpha_composite(sh, (sx, sy))
    shadow = shadow.filter(ImageFilter.GaussianBlur(SHADOW_BLUR_RADIUS))

    canvas = Image.new("RGBA", (OUT_SIDE, OUT_SIDE), (0, 0, 0, 0))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(sp, (ox, oy))

    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    canvas.save(dst_path, "PNG")

    # Compute quality diagnostics on the unshadowed sprite + final canvas
    out_arr = np.asarray(canvas)
    out_corners = int(
        max(out_arr[0, 0, 3], out_arr[0, -1, 3], out_arr[-1, 0, 3], out_arr[-1, -1, 3])
    )
    sp_arr = np.asarray(sp).astype(np.float32)
    solid = sp_arr[..., 3] > 180
    solid_n = int(solid.sum())
    if solid_n > 0:
        rgb = sp_arr[solid, :3]
        mx = rgb.max(axis=1)
        mn = rgb.min(axis=1)
        sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1.0), 0.0)
        lum = 0.299 * rgb[:, 0] + 0.587 * rgb[:, 1] + 0.114 * rgb[:, 2]
        ivory_pct = float(((lum >= 170) & (sat <= 0.42)).mean() * 100.0)
        ink_pct = float((lum < 95).mean() * 100.0)
        accent_pct = float(((sat > 0.38) & (lum >= 60)).mean() * 100.0)
    else:
        ivory_pct = ink_pct = accent_pct = 0.0

    return {
        "key": spec.key,
        "dst": spec.dst_rel,
        "key_mode": key_mode,
        "raw_corner_max": raw_corner_max,
        "out_corner_max": out_corners,
        "specks_removed": specks_removed,
        "crop_size": (cw, ch),
        "placed_size": (nw, nh),
        "ivory_pct": round(ivory_pct, 1),
        "ink_pct": round(ink_pct, 1),
        "accent_pct": round(accent_pct, 1),
        "fill_pct": round(100.0 * solid_n / (OUT_SIDE * OUT_SIDE), 1),
    }


def ensure_mipmaps_enabled() -> list[str]:
    """Ensure all `.png.import` files in assets/map/symbols/ and places/ have mipmaps/generate=true."""
    updated: list[str] = []
    patterns = [
        os.path.join(OUT_SYMBOLS, "*.png.import"),
        os.path.join(OUT_PLACES, "*.png.import"),
    ]
    for pat in patterns:
        for path in sorted(glob.glob(pat)):
            with open(path, "r", encoding="utf-8", newline="") as f:
                text = f.read()
            if "mipmaps/generate=false" in text:
                new_text = text.replace("mipmaps/generate=false", "mipmaps/generate=true", 1)
                with open(path, "w", encoding="utf-8", newline="") as f:
                    f.write(new_text)
                updated.append(os.path.relpath(path, ROOT).replace("\\", "/"))
    return updated


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for name in ("segoeui.ttf", "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def _load_terrain_swatches() -> tuple[Image.Image, Image.Image]:
    """Load two representative terrain swatches (warm parchment land + darker forest/mountain)
    from assets/map/map_paper_overview.jpg, with clean solid fallbacks."""
    if os.path.exists(MAP_OVERVIEW_PATH):
        ov = Image.open(MAP_OVERVIEW_PATH).convert("RGB")
        w, h = ov.size
        # Warm parchment plain (c2) and deeper olive-forest/mountain tone (c4, gently darkened)
        light_crop = ov.crop((int(w * 0.55), int(h * 0.45), int(w * 0.55) + 256, int(h * 0.45) + 256))
        dark_raw = ov.crop((int(w * 0.62), int(h * 0.38), int(w * 0.62) + 256, int(h * 0.38) + 256))
        dark_arr = (np.asarray(dark_raw).astype(np.float32) * 0.72).clip(0, 255).astype(np.uint8)
        dark_crop = Image.fromarray(dark_arr, mode="RGB")
        return light_crop.convert("RGBA"), dark_crop.convert("RGBA")
    light = Image.new("RGBA", (256, 256), (196, 179, 138, 255))  # #C4B38A
    dark = Image.new("RGBA", (256, 256), (98, 108, 72, 255))     # deep forest-mountain
    return light, dark


def _tile_swatch(swatch: Image.Image, w: int, h: int) -> Image.Image:
    out = Image.new("RGBA", (w, h))
    sw, sh = swatch.size
    for y in range(0, h, sh):
        for x in range(0, w, sw):
            out.paste(swatch, (x, y))
    return out


def _render_qc_contact_sheet(
    sheet_title: str,
    sections: list[tuple[str, list[SymbolSpec], int]],
    out_path: str,
) -> str:
    """Render a high-resolution QC contact sheet on real map terrain swatches.

    Each icon is shown at 128px (2x preview) on warm parchment and 56px (actual map size)
    on both parchment and dark terrain side-by-side, clearly labeled with its ID/name.
    """
    font_title = _load_font(26)
    font_sec = _load_font(20)
    font_lbl = _load_font(13)
    font_sub = _load_font(12)

    light_swatch, dark_swatch = _load_terrain_swatches()

    pad = 24
    cell_w = 236
    cell_h = 186
    header_h = 64
    sec_title_h = 40
    sec_gap = 20

    max_cols = max(cols for _, _, cols in sections)
    sheet_w = pad * 2 + max_cols * cell_w + (max_cols - 1) * 10

    total_h = pad + header_h
    for _, items, cols in sections:
        rows = max(1, (len(items) + cols - 1) // cols)
        total_h += sec_title_h + rows * cell_h + (rows - 1) * 10 + 18 + sec_gap
    total_h += pad

    sheet = Image.new("RGBA", (sheet_w, total_h), (26, 20, 16, 255))
    draw = ImageDraw.Draw(sheet)

    draw.text(
        (pad, pad),
        sheet_title,
        fill=(248, 232, 194, 255),
        font=font_title,
    )
    draw.text(
        (pad, pad + 34),
        "Left: 128px (2x preview) on map parchment swatch  |  Right top: 56px map-scale on parchment  |  Right bottom: 56px on dark terrain",
        fill=(196, 178, 148, 255),
        font=font_sub,
    )

    y = pad + header_h
    for title, items, cols in sections:
        rows = max(1, (len(items) + cols - 1) // cols)
        sec_h = sec_title_h + rows * cell_h + (rows - 1) * 10 + 18
        draw.rectangle(
            [pad - 6, y, sheet_w - pad + 6, y + sec_h],
            fill=(38, 29, 22, 255),
            outline=(132, 98, 56, 255),
            width=2,
        )
        draw.text((pad + 6, y + 8), title, fill=(244, 222, 176, 255), font=font_sec)

        grid_w = cols * cell_w + (cols - 1) * 10
        gx0 = (sheet_w - grid_w) // 2
        gy0 = y + sec_title_h

        for idx, spec in enumerate(items):
            r, c = divmod(idx, cols)
            cx = gx0 + c * (cell_w + 10)
            cy = gy0 + r * (cell_h + 10)

            # Cell background card
            draw.rectangle(
                [cx, cy, cx + cell_w - 1, cy + cell_h - 1],
                fill=(48, 37, 28, 255),
                outline=(104, 78, 46, 255),
                width=1,
            )

            # 128px parchment tile (left)
            sw_main = _tile_swatch(light_swatch, 140, 140)
            sheet.alpha_composite(sw_main, (cx + 8, cy + 8))
            draw.rectangle([cx + 8, cy + 8, cx + 147, cy + 147], outline=(90, 68, 42, 255), width=1)

            # 56px parchment tile (right-top) + 56px dark terrain tile (right-bottom)
            sw_sm_light = _tile_swatch(light_swatch, 72, 66)
            sw_sm_dark = _tile_swatch(dark_swatch, 72, 66)
            sheet.alpha_composite(sw_sm_light, (cx + 156, cy + 8))
            sheet.alpha_composite(sw_sm_dark, (cx + 156, cy + 82))
            draw.rectangle([cx + 156, cy + 8, cx + 227, cy + 73], outline=(90, 68, 42, 255), width=1)
            draw.rectangle([cx + 156, cy + 82, cx + 227, cy + 147], outline=(90, 68, 42, 255), width=1)

            icon_path = os.path.join(ROOT, spec.dst_rel)
            if os.path.exists(icon_path):
                icon = Image.open(icon_path).convert("RGBA")
                p128 = icon.resize((128, 128), Image.LANCZOS)
                p56 = icon.resize((56, 56), Image.LANCZOS)
                sheet.alpha_composite(p128, (cx + 14, cy + 14))
                sheet.alpha_composite(p56, (cx + 164, cy + 13))
                sheet.alpha_composite(p56, (cx + 164, cy + 87))
            else:
                draw.rectangle([cx + 14, cy + 14, cx + 141, cy + 141], outline=(220, 60, 60, 255), width=2)
                draw.text((cx + 42, cy + 70), "MISSING", fill=(235, 80, 80, 255), font=font_lbl)

            # Label bar at bottom
            lbl = spec.label if len(spec.label) <= 26 else spec.label[:25] + "…"
            draw.text((cx + 8, cy + 154), lbl, fill=(246, 232, 204, 255), font=font_lbl)
            draw.text((cx + 186, cy + 168), "56px", fill=(180, 160, 130, 255), font=font_sub)

        y += sec_h + sec_gap

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    sheet.convert("RGB").save(out_path, "PNG")
    return out_path


def build_qc_contact_sheet(out_path: str = QC_SHEET_BATCH1) -> str:
    """Build high-resolution QC contact sheet for Batch 1 (24 icons)."""
    sections = [
        ("A. Generic Settlement Icons (7x — assets/map/symbols/<kind>.png)", GENERICS, 7),
        ("B. Great Sect Bespoke Icons (7x — assets/map/symbols/places/<cid>.png)", GREAT_SECTS, 7),
        ("C. Great Project Monument Symbols (10x — assets/map/symbols/gp_<kind>.png)", GP_SYMBOLS, 5),
    ]
    return _render_qc_contact_sheet(
        "Batch 1 Grand Illuminated Map Symbols QC Sheet (24 Icons — 256x256 RGBA installed)",
        sections,
        out_path,
    )


def build_qc_contact_sheets_batch2() -> list[str]:
    """Build two high-resolution QC contact sheets for Batch 2 (28 icons per sheet)."""
    part_a_minors = MINOR_SEAT_SPECS[:28]
    part_b_minors = MINOR_SEAT_SPECS[28:]

    out_a = _render_qc_contact_sheet(
        f"Batch 2A Grand Illuminated Map Symbols QC Sheet ({len(part_a_minors)} Icons — Minor Seats 1-28, 256x256 RGBA)",
        [
            (
                f"A. Minor Sect Bespoke Icons Part 1 ({len(part_a_minors)}x — celadon-jade/mineral roofs)",
                part_a_minors,
                7,
            ),
        ],
        QC_SHEET_BATCH2A,
    )
    out_b = _render_qc_contact_sheet(
        f"Batch 2B Grand Illuminated Map Symbols QC Sheet ({len(part_b_minors) + len(SECT_HALL_SPECS)} Icons — Minor Seats 29-43 & Sect Halls, 256x256 RGBA)",
        [
            (
                f"B. Minor Sect Bespoke Icons Part 2 ({len(part_b_minors)}x — celadon-jade/mineral roofs)",
                part_b_minors,
                7,
            ),
            (
                f"C. Sect Branch Hall Bespoke Icons ({len(SECT_HALL_SPECS)}x — royal-indigo roofs & brass trim)",
                SECT_HALL_SPECS,
                7,
            ),
        ],
        QC_SHEET_BATCH2B,
    )
    return [out_a, out_b]


def rebuild_qc_sheets_for_set(which_set: str) -> list[str]:
    """Rebuild the relevant QC sheet(s) for the selected --set."""
    out: list[str] = []
    if which_set in ("batch1", "generics", "great_sects", "gp_symbols", "all"):
        out.append(build_qc_contact_sheet())
    if which_set in ("batch2", "minor_seats", "sect_halls", "all"):
        out.extend(build_qc_contact_sheets_batch2())
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description="Generate & install Grand Illuminated map symbols.")
    ap.add_argument(
        "--set",
        default="batch1",
        choices=[
            "batch1",
            "generics",
            "great_sects",
            "gp_symbols",
            "batch2",
            "minor_seats",
            "sect_halls",
            "all",
        ],
        help="Symbol set to process (default: batch1).",
    )
    ap.add_argument(
        "--only",
        default="",
        help="Comma-separated keys to process (e.g. great_seat,2,gp_dan_lo,9,1).",
    )
    ap.add_argument(
        "--install-only",
        action="store_true",
        help="Skip API generation; re-run post-processing, mipmap fix, and QC sheet(s).",
    )
    ap.add_argument("--qc-only", action="store_true", help="Only rebuild the QC contact sheet(s).")
    ap.add_argument(
        "--force",
        action="store_true",
        help="Force API regeneration even if raw master already exists.",
    )
    ap.add_argument("--dry", action="store_true", help="Print selected jobs and a sample prompt.")
    ap.add_argument("--jobs", type=int, default=6, help="Max concurrent API requests (default: 6).")
    args = ap.parse_args()

    if args.qc_only:
        sheets = rebuild_qc_sheets_for_set(args.set)
        for qc in sheets:
            print(f"QC contact sheet written: {qc}")
        return 0

    only_keys = {k.strip() for k in args.only.split(",") if k.strip()}
    specs = select_specs(args.set, only_keys)
    if not specs:
        print("No symbols matched the given --set / --only filter.", file=sys.stderr)
        return 2

    if args.dry:
        print(f"Selected {len(specs)} symbols (model={MODEL}, quality={IMAGE_QUALITY}, size={IMAGE_SIZE}, bg={IMAGE_BG}):")
        for s in specs:
            raw_exists = os.path.exists(os.path.join(RAW_ROOT, s.raw_rel))
            print(f"  [{s.group:11s}] {s.key:22s} -> {s.dst_rel} (raw_exists={raw_exists})")
        print("\n--- Sample Prompt ---")
        print(build_prompt(specs[0]))
        return 0

    errors: list[tuple[str, str]] = []
    api_calls = 0
    if not args.install_only:
        todo = [
            s
            for s in specs
            if args.force or not os.path.exists(os.path.join(RAW_ROOT, s.raw_rel))
        ]
        print(
            f"Painting {len(todo)}/{len(specs)} symbols via {MODEL} (quality={IMAGE_QUALITY}, "
            f"bg={IMAGE_BG}, workers={args.jobs})...",
            flush=True,
        )
        if todo:
            with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
                futs = [ex.submit(paint_one, s, args.force) for s in todo]
                for fut in concurrent.futures.as_completed(futs):
                    key, status, usage = fut.result()
                    if status == "ok":
                        api_calls += 1
                    print(f"  [{status}] {key}", flush=True)
                    if status.startswith("ERROR"):
                        errors.append((key, status))
        else:
            print("All selected raw masters already exist (use --force to repaint).", flush=True)

    # Install every selected spec whose raw master exists
    installed_diags: list[dict] = []
    for s in specs:
        raw_path = os.path.join(RAW_ROOT, s.raw_rel)
        if not os.path.exists(raw_path):
            continue
        diag = install_symbol(s)
        installed_diags.append(diag)
        print(
            f"  [installed] {diag['key']:22s} placed={diag['placed_size']} "
            f"specks={diag['specks_removed']} corners={diag['out_corner_max']} "
            f"fill={diag['fill_pct']:4.1f}% ivory={diag['ivory_pct']:4.1f}% "
            f"ink={diag['ink_pct']:4.1f}% accent={diag['accent_pct']:4.1f}%",
            flush=True,
        )

    mip_updated = ensure_mipmaps_enabled()
    if mip_updated:
        print(f"Updated mipmaps/generate=true in {len(mip_updated)} .png.import files.", flush=True)

    sheets = rebuild_qc_sheets_for_set(args.set)
    for qc in sheets:
        print(f"QC contact sheet written: {qc}", flush=True)
    print(f"Summary: api_calls={api_calls}, installed={len(installed_diags)}/{len(specs)}, errors={len(errors)}", flush=True)

    if errors:
        print("ERRORS:", errors, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
