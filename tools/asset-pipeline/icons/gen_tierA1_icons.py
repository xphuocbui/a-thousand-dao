"""Generate, install, and QC the 35 Tier A1 missing icons (gpt-image-2, quality="low").

Categories (35 total):
  - 9 Talismans in assets/icons/items/ (8 missing templates + talisman_phu_bao)
  - 2 Named Eclipse artifacts in assets/icons/items/
  - 5 Quang / Am / Eclipse techniques in assets/icons/techniques/
  - 19 Combat arts in assets/icons/arts/

Matches existing repository pipelines:
  - Item icons: gen_item_icons.py STYLE on dark warm-brown ground -> 128x128 RGB PNG
  - Technique & art icons: gen_ai.py STYLE with Palette v2 hues (Art Bible 7.5) -> 128x128 RGB PNG
  - STRICT QUALITY RULE: gpt-image-2 at quality="low" ONLY (never medium or high).

Usage (from repo root):
  python -I tools/asset-pipeline/icons/gen_tierA1_icons.py --dry-run
  python -I tools/asset-pipeline/icons/gen_tierA1_icons.py
  python -I tools/asset-pipeline/icons/gen_tierA1_icons.py --only talisman_thanh_tam,art_dawn_ray_palm --force
  python -I tools/asset-pipeline/icons/gen_tierA1_icons.py --contact-only
"""
from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
import zlib
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
AI_ROOT = HERE / "ai" / "openai"
USAGE_LOG = HERE / "ai" / "tierA1_usage.jsonl"
PROVENANCE_OUT = HERE / "provenance_tierA1.json"
CONTACT_OUT = ROOT / "production" / "qa" / "evidence" / "art-tierA1-icons-contact.png"

MODEL = "gpt-image-2"
QUALITY = "low"
SIZE = "1024x1024"
MAX_WORKERS = 6
EST_USD_PER_LOW_IMAGE = 0.006  # matches gen_ai.py OPENAI_PRICE["low"] & gen_item_icons.py

# Palette v2 (Art Bible §7.5)
HUE_V2: dict[str, tuple[str, str]] = {
    "light": ("pale radiant white-gold", "#FFFBE0"),
    "dark": ("dark violet", "#8A3AB8"),
    "phys": ("bone", "#BFB39A"),
    "force": ("rose", "#E58FB5"),
    "wind": ("pale mint", "#B5F5E0"),
    "soul": ("lavender white", "#CFC4FF"),
}

ITEM_STYLE = (
    "A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) "
    "world: {subject}. The object alone, centred and filling about 80% of the square, three-quarter view, on a plain "
    "very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong "
    "contrast so it reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it "
    "suits. No text, no letters, no Chinese characters, no numbers, no frame, no border, no watermark."
)

ART_STYLE = (
    "{subject}. Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese "
    "xianxia cultivation theme. The whole square is filled with a rich {hue_name} colour field ({hex}), darker toward "
    "the corners; nearly monochrome, one hue family from deep shadow to blazing white. The subject is caught "
    "mid-moment; solid forms are dark or mid-tone silhouettes cut against intense glowing energy, which is the "
    "brightest thing in the image. Strong bloom, sparks and motion streaks, a dynamic often diagonal composition "
    "cropped tight so the effect fills the frame and runs off its edges. Vivid and luminous, high contrast, readable "
    "at 48 pixels. No text, no letters, no Chinese characters, no numbers, no border, no frame, no UI, no watermark."
)

# Light (Quang) specialization: warm amber-bronze deep shadows prevent washed-out flat white tiles while keeping #FFFBE0 radiant core
LIGHT_ART_STYLE = (
    "{subject}. Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese "
    "xianxia cultivation theme. The whole square is filled with a rich luminous solar-gold and {hue_name} colour field "
    "({hex}), shading from deep warm bronze-umber shadows in the corners up to blazing radiant {hue_name} ({hex}) at "
    "the core; one cohesive light hue family with strong chiaroscuro contrast. The subject is caught mid-moment; solid "
    "forms are dark silhouettes cut against intense glowing solar light, which is the brightest thing in the image. "
    "Strong bloom, crisp rays and sparks, cropped tight so the effect fills the frame and runs off its edges. Vivid "
    "and luminous, high contrast, readable at 48 pixels. No text, no letters, no Chinese characters, no numbers, no "
    "border, no frame, no UI, no watermark."
)

# Eclipse (Quang + Am hybrid) specialization: dark violet #8A3AB8 field dramatically cut by blazing pale radiant white-gold #FFFBE0 corona
ECLIPSE_ART_STYLE = (
    "{subject}. Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese "
    "xianxia cultivation theme. The whole square is filled with a deep umbral dark violet colour field (#8A3AB8), "
    "near-black toward the corners, dramatically split by blazing pale radiant white-gold eclipse corona light "
    "(#FFFBE0); strictly those two eclipse hues with deep shadow and incandescent contrast. The subject is caught "
    "mid-moment; solid forms are crisp dark silhouettes rimmed by intense eclipse light, which is the brightest thing "
    "in the image. Strong bloom, crisp corona arcs and dark wisps, cropped tight so the effect fills the frame and "
    "runs off its edges. Vivid and luminous, high contrast, readable at 48 pixels. No text, no letters, no Chinese "
    "characters, no numbers, no border, no frame, no UI, no watermark."
)

# Ward specialization for defensive Light/Eclipse arts (symmetric, calm, protective)
LIGHT_WARD_STYLE = (
    "{subject}. Square game ability icon, semi-realistic painted concept art, cinematic protective spell still, Chinese "
    "xianxia cultivation theme. Symmetric and calm, no chaotic motion. The whole square is filled with a rich luminous "
    "solar-gold and {hue_name} colour field ({hex}), shading from deep warm bronze-umber shadows in the corners up to "
    "a bright centred {hue_name} ({hex}) core. Solid forms are crisp dark silhouettes rimmed by steady glowing dawn "
    "light. Soft concentric ripples, high contrast, readable at 48 pixels. No text, no letters, no Chinese characters, "
    "no numbers, no border, no frame, no UI, no watermark."
)

ECLIPSE_WARD_STYLE = (
    "{subject}. Square game ability icon, semi-realistic painted concept art, cinematic protective spell still, Chinese "
    "xianxia cultivation theme. Symmetric and calm, no chaotic motion. The whole square is filled with a deep umbral "
    "dark violet colour field (#8A3AB8), near-black toward the corners, framed by a serene centred rim of pale radiant "
    "white-gold eclipse corona light (#FFFBE0). Crisp dark reflective geometry cut against glowing eclipse light. "
    "Concentric ripples, high contrast, readable at 48 pixels. No text, no letters, no Chinese characters, no numbers, "
    "no border, no frame, no UI, no watermark."
)


# (prov_key, category, master_subdir, master_stem, game_relpath, style_kind, hue_key, subject)
SPECS: list[tuple[str, str, str, str, str, str, str, str]] = [
    # ---- 9 Talismans (assets/icons/items/) ----
    (
        "items/talisman_thanh_tam", "talisman", "items", "talisman_thanh_tam",
        "assets/icons/items/talisman_thanh_tam.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with deep sapphire-blue (#2A50E0) brushed abstract "
        "sigil swirls (not letters), a luminous pale-blue lotus blossom of pure cleansing water light blooming beside "
        "its lower edge and soft watery ripples lifting off the paper",
    ),
    (
        "items/talisman_liet_hoa_phu", "talisman", "items", "talisman_liet_hoa_phu",
        "assets/icons/items/talisman_liet_hoa_phu.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with fierce flame-orange (#FF7A1A) and vermilion "
        "brushed abstract sigil strokes (not letters), roaring twin jagged tongues of blazing orange-gold fire and "
        "rising glowing embers flaring upward along both edges of the paper",
    ),
    (
        "items/talisman_canh_kim_phu", "talisman", "items", "talisman_canh_kim_phu",
        "assets/icons/items/talisman_canh_kim_phu.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with gleaming silver-white (#FFFFFF) metallic brushed "
        "abstract sigil strokes (not letters), crossed by two razor-sharp luminous silver-white sword-qi slash arcs "
        "and crisp metallic sparks",
    ),
    (
        "items/talisman_doc_sat_phu", "talisman", "items", "talisman_doc_sat_phu",
        "assets/icons/items/talisman_doc_sat_phu.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with rich jade-green (#22B07A) and venom-lime "
        "(#D0F040) brushed abstract sigil strokes (not letters), coiled with thorny glowing emerald-venom spirit "
        "tendrils and drifting luminous poison droplets",
    ),
    (
        "items/talisman_thiet_cot_phu", "talisman", "items", "talisman_thiet_cot_phu",
        "assets/icons/items/talisman_thiet_cot_phu.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with bold ochre-brown (#B47A40) and burnished iron "
        "brushed abstract sigil strokes (not letters), backed by a glowing translucent iron-bronze armoured plate "
        "emblem radiating heavy earthen strength",
    ),
    (
        "items/talisman_huyen_thuan_phu", "talisman", "items", "talisman_huyen_thuan_phu",
        "assets/icons/items/talisman_huyen_thuan_phu.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with deep sapphire-blue (#2A50E0) brushed abstract "
        "sigil strokes (not letters), fronted by a translucent glowing curved hexagonal tortoise-shell water-ward "
        "buckler shimmering with cool azure energy",
    ),
    (
        "items/talisman_an_than", "talisman", "items", "talisman_an_than",
        "assets/icons/items/talisman_an_than.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with deep indigo-blue (#2A50E0) brushed abstract "
        "sigil strokes (not letters), its lower half fading and dissolving into curling translucent wisps of moonlit "
        "blue-grey mist and shadowy veil ripples",
    ),
    (
        "items/talisman_suc_dia", "talisman", "items", "talisman_suc_dia",
        "assets/icons/items/talisman_suc_dia.png", "item", "",
        "a yellow Daoist paper talisman strip angled diagonally with rich ochre-brown (#B47A40) and antique-gold "
        "brushed abstract sigil strokes (not letters), ringed by glowing golden-ochre concentric spatial-folding "
        "ripples and tiny floating stone mountain ridges drawn inward",
    ),
    (
        "items/talisman_phu_bao", "talisman", "items", "talisman_phu_bao",
        "assets/icons/items/talisman_phu_bao.png", "item", "",
        "an imperial Talisman Treasure (Phu Bao): a thick ornate gilded-jade and crimson-silk spirit talisman tablet "
        "hung with a braided gold silk tassel, edged in finely chased antique brass cloud-scroll fittings and inlaid "
        "at its centre with a blazing faceted celestial spirit core radiating luminous golden-white light, solid and "
        "precious like an heirloom relic",
    ),

    # ---- 2 Named Eclipse Artifacts (assets/icons/items/) ----
    (
        "items/named_nhat_nguyet_thuc_kinh", "named", "items", "named_nhat_nguyet_thuc_kinh",
        "assets/icons/items/named_nhat_nguyet_thuc_kinh.png", "item", "",
        "a legendary unique treasure, the Sun-Moon Eclipse Mirror: an ornate round ancient bronze-and-silver "
        "cultivation mirror tilted in three-quarter view, its rim embossed with delicate celestial cloud-and-star "
        "reliefs in burnished silver and dark obsidian, its reflective face displaying a luminous total solar "
        "eclipse—a dark-violet lunar disc (#8A3AB8) ringed by a blazing pale radiant white-gold solar corona "
        "(#FFFBE0)—wreathed in delicate twin ribbons of starlight and umbral violet mist",
    ),
    (
        "items/named_nhat_thuc_thien_quang_kiem", "named", "items", "named_nhat_thuc_thien_quang_kiem",
        "assets/icons/items/named_nhat_thuc_thien_quang_kiem.png", "item", "",
        "a legendary unique treasure, the Eclipse Heaven-Light Blade: a slender flying sword (phi kiem) hovering "
        "point-down at a slight diagonal in three-quarter view, its ornate crossguard forged as opposing crescent "
        "sun-and-moon wings in gleaming silver-gold and dark obsidian with a braided white-and-violet silk tassel "
        "trailing from the pommel, its narrow dual-edged blade blazing half pale radiant white-gold solar light "
        "(#FFFBE0) and half deep dark-violet lunar shadow (#8A3AB8), wreathed in orbiting eclipse corona sparks",
    ),

    # ---- 5 Quang / Am / Eclipse Techniques (assets/icons/techniques/) ----
    (
        "techniques/tech_khoi_minh_quang_quyet", "technique", "tech", "khoi_minh_quang_quyet",
        "assets/icons/techniques/tech_khoi_minh_quang_quyet.png", "light", "light",
        "Dawn-Light Pivot Primer: a closed cultivation scripture book with plain yellow cloth binding, seen at a "
        "slight diagonal angle, a simple rising dawn sun-ray emblem glowing brightly on its cover as crisp beams of "
        "morning light and golden motes stream outward from its pages",
    ),
    (
        "techniques/tech_tinh_quang_xu_kinh", "technique", "tech", "tinh_quang_xu_kinh",
        "assets/icons/techniques/tech_tinh_quang_xu_kinh.png", "light", "light",
        "Starlight Pivot Canon: a closed cultivation scripture book with dark lacquered binding, seen at a slight "
        "diagonal angle, a luminous celestial star-compass pivot emblem etched in radiant white-gold on its cover "
        "with sharp shafts of high-mountain starlight and constellation lines fanning outward",
    ),
    (
        "techniques/tech_u_xu_anh_kinh", "technique", "tech", "u_xu_anh_kinh",
        "assets/icons/techniques/tech_u_xu_anh_kinh.png", "art", "dark",
        "Umbral Pivot Shadow Canon: a closed cultivation scripture book with dark lacquered binding, seen at a slight "
        "diagonal angle, a spinning dark-violet shadow-pivot ring emblem glowing on its cover while silk-like ribbons "
        "of umbral violet shadow mist coil outward from its pages",
    ),
    (
        "techniques/tech_nhat_nguyet_phan_hanh_kinh", "technique", "tech", "nhat_nguyet_phan_hanh_kinh",
        "assets/icons/techniques/tech_nhat_nguyet_phan_hanh_kinh.png", "eclipse", "dark",
        "Sun-Moon Eclipse Stride Canon: a closed cultivation scripture book with carved jade covers, seen at a slight "
        "diagonal angle, twin interlocking crescent sun and eclipsed moon emblems blazing on its cover as a crescent "
        "arc of pale white-gold corona (#FFFBE0) and a trail of dark-violet lunar shadow (#8A3AB8) orbit around the tome",
    ),
    (
        "techniques/tech_nhat_thuc_huyen_quang_kinh", "technique", "tech", "nhat_thuc_huyen_quang_kinh",
        "assets/icons/techniques/tech_nhat_thuc_huyen_quang_kinh.png", "eclipse", "dark",
        "Eclipse Profound Radiance Canon: a grand closed cultivation scripture book with ornate gilded gold covers, "
        "seen at a slight diagonal angle, a blazing total-eclipse halo—a pitch-black lunar disc ringed by incandescent "
        "white-gold solar corona (#FFFBE0)—burning above its cover amid swirling torrents of deep dark-violet umbral "
        "energy (#8A3AB8) and radiant eclipse beams",
    ),

    # ---- 19 Combat Arts (assets/icons/arts/) ----
    (
        "arts/art_corona_lance_of_totality", "art", "art", "corona-lance-of-totality",
        "assets/icons/arts/art_corona_lance_of_totality.png", "light", "light",
        "Corona Lance of Totality: a colossal blinding spear of pure solar-corona fire erupting diagonally straight "
        "out of a pitch-black total-eclipse disc, twin parallel white-gold energy beams splitting off its blazing tip "
        "amid incandescent corona flares",
    ),
    (
        "arts/art_crescent_corona_arc", "art", "art", "crescent-corona-arc",
        "assets/icons/arts/art_crescent_corona_arc.png", "light", "light",
        "Crescent Corona Arc: a razor-sharp sweeping crescent arc of blazing solar corona light slashing across a "
        "dark eclipsed lunar curve, incandescent white-gold plasma streaks whipping off the curved edge",
    ),
    (
        "arts/art_dawn_ray_palm", "art", "art", "dawn-ray-palm",
        "assets/icons/arts/art_dawn_ray_palm.png", "light", "light",
        "Dawn-Ray Palm: a dark-silhouetted open palm thrust forward toward the viewer, a blinding starburst of "
        "morning sun-rays erupting straight from the centre of the palm in piercing diagonal shafts of radiant light",
    ),
    (
        "arts/art_eclipse_heaven_light_slash", "art", "art", "eclipse-heaven-light-slash",
        "assets/icons/arts/art_eclipse_heaven_light_slash.png", "eclipse", "dark",
        "Eclipse Heaven-Light Slash: a slender flying sword cleaving diagonally in twin intertwined crescent slash "
        "arcs—one blazing pale radiant white-gold solar light (#FFFBE0) and one deep dark-violet lunar shadow "
        "(#8A3AB8)—splitting the dark air in a dramatic crossing eclipse burst",
    ),
    (
        "arts/art_eclipse_mirror_reflection", "art", "art", "eclipse-mirror-reflection",
        "assets/icons/arts/art_eclipse_mirror_reflection.png", "eclipse", "dark",
        "Eclipse Mirror Reflection: an ornate round dark bronze mirror seen at an angle focusing and firing a "
        "blinding concentrated beam of pale white-gold light (#FFFBE0) coiled with dark-violet shadow spirals "
        "(#8A3AB8) diagonally across the frame",
    ),
    (
        "arts/art_empty_blade_feint", "art", "art", "empty-blade-feint",
        "assets/icons/arts/art_empty_blade_feint.png", "art", "phys",
        "Empty Blade Feint: a slim straight jian sword lunging lightly forward while its translucent ghostly "
        "bone-white phantom blade curves away in a deceptive false thrust, crisp delicate sparks flickering along "
        "the phantom tip",
    ),
    (
        "arts/art_hollow_palm_feint", "art", "art", "hollow-palm-feint",
        "assets/icons/arts/art_hollow_palm_feint.png", "art", "force",
        "Hollow Palm Feint: a nimble open palm thrusting lightly forward with a translucent hollow rose-tinted "
        "outline of a second phantom palm strike dissipating in thin concentric rings of force ripples",
    ),
    (
        "arts/art_mirage_step_feint", "art", "art", "mirage-step-feint",
        "assets/icons/arts/art_mirage_step_feint.png", "art", "wind",
        "Mirage Step Feint: a swift lunging boot and fluttering silk robe hem dissolving into a curling pale-mint "
        "wind mirage silhouette that veers aside in crisp green-white speed streaks",
    ),
    (
        "arts/art_morning_plumb_ward", "art", "art", "morning-plumb-ward",
        "assets/icons/arts/art_morning_plumb_ward.png", "light_ward", "light",
        "Morning Plumb Ward: a calm symmetric vertical plumb-line of bright dawn light hanging suspended inside a "
        "delicate circular golden-white halo barrier with soft sunlight ripples radiating evenly outward",
    ),
    (
        "arts/art_penumbra_eclipse_stride", "art", "art", "penumbra-eclipse-stride",
        "assets/icons/arts/art_penumbra_eclipse_stride.png", "eclipse", "dark",
        "Penumbra Eclipse Stride: a sleek robed cultivator mid-stride stepping cleanly from blinding white-gold "
        "noon light (#FFFBE0) into a trailing afterimage of dark-violet lunar shadow (#8A3AB8), crescent eclipse "
        "ripples flaring at their heels",
    ),
    (
        "arts/art_penumbra_mirror_ward", "art", "art", "penumbra-mirror-ward",
        "assets/icons/arts/art_penumbra_mirror_ward.png", "eclipse_ward", "dark",
        "Penumbra Mirror Stance: a serene hexagonal mirror-ward barrier floating centred, half rimmed in luminous "
        "white-gold solar corona (#FFFBE0) and half in deep dark-violet penumbra (#8A3AB8), reflecting a crisp "
        "counter-flare of starlight off its glassy face",
    ),
    (
        "arts/art_shadow_erosion_cut", "art", "art", "shadow-erosion-cut",
        "assets/icons/arts/art_shadow_erosion_cut.png", "art", "dark",
        "Shadow Erosion Cut: twin curved slashing arcs of corrosive dark-violet shadow energy carving diagonally "
        "through dark armour plates, edges dissolving into crumbling violet embers and shadowy wisps",
    ),
    (
        "arts/art_solstice_shadow_seal", "art", "art", "solstice-shadow-seal",
        "assets/icons/arts/art_solstice_shadow_seal.png", "eclipse", "dark",
        "Solstice Shadow Seal: an ancient circular solstice seal-disc descending heavily, divided cleanly like an "
        "eclipsed sun-and-moon emblem with glowing abstract sigil strokes (not letters) blazing pale white-gold "
        "(#FFFBE0) on one crescent and dark violet (#8A3AB8) on the other",
    ),
    (
        "arts/art_song_of_heavens_pipes", "art", "art", "song-of-heavens-pipes",
        "assets/icons/arts/art_song_of_heavens_pipes.png", "art", "soul",
        "Song of Heaven's Pipes: an iconic close-up of dark silhouetted ancient bamboo panpipes (paixiao) angled "
        "diagonally, unleashing twin sweeping ribbons of blazing lavender-white (#CFC4FF) sonic energy and crisp "
        "concentric acoustic resonance rings bursting outward from the pipe mouths; no people, no hands, no flowers, "
        "no landscape",
    ),
    (
        "arts/art_star_plucked_lance", "art", "art", "star-plucked-lance",
        "assets/icons/arts/art_star_plucked_lance.png", "light", "light",
        "Star-Plucked Lance: a razor-slender lance condensed from pure high-mountain starlight streaking diagonally "
        "from upper right to lower left, trailing a constellation of glittering white-gold star sparks and piercing "
        "through shattered dark mist",
    ),
    (
        "arts/art_starlight_pivot_aegis", "art", "art", "starlight-pivot-aegis",
        "assets/icons/arts/art_starlight_pivot_aegis.png", "light_ward", "light",
        "Starlight Pivot Aegis: a radiant octagonal astrolabe shield of woven starlight beams hovering centred, "
        "bright celestial pivot rings rotating softly around a glowing white-gold star core that flashes outward",
    ),
    (
        "arts/art_twin_orb_convergence", "art", "art", "twin-orb-convergence",
        "assets/icons/arts/art_twin_orb_convergence.png", "eclipse", "dark",
        "Twin-Orb Convergence: two colliding celestial spheres—a blazing pale white-gold sun orb (#FFFBE0) and a "
        "dark-violet lunar orb (#8A3AB8)—spiralling tightly into each other and detonating at the centre in a "
        "cataclysmic twin-ring shockwave",
    ),
    (
        "arts/art_umbral_eclipse_shroud", "art", "art", "umbral-eclipse-shroud",
        "assets/icons/arts/art_umbral_eclipse_shroud.png", "art", "dark",
        "Umbral Eclipse Shroud: a vast billowing cloak of deep lunar-umbra darkness sweeping across the frame "
        "beneath a darkened eclipsed moon rimmed in glowing dark-violet light, shadowy tendrils reaching outward",
    ),
    (
        "arts/art_umbral_pivot_veil", "art", "art", "umbral-pivot-veil",
        "assets/icons/arts/art_umbral_pivot_veil.png", "art", "dark",
        "Umbral Pivot Veil: a spinning dark-violet celestial pivot ring surrounded by billowing translucent silk "
        "veils of lunar shadow swirling around a faint elusive silhouette, violet rim light glowing on the ring",
    ),
]


def resolve_api_key() -> str:
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    try:
        import winreg  # type: ignore

        for hive, subkey in (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        ):
            try:
                with winreg.OpenKey(hive, subkey) as kh:
                    val, _ = winreg.QueryValueEx(kh, "OPENAI_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                pass
    except ImportError:
        pass
    raise RuntimeError("OPENAI_API_KEY is not set.")


def build_prompt(spec: tuple[str, str, str, str, str, str, str, str]) -> str:
    _pk, _cat, _sub, _mstem, _grel, style_kind, hue_key, subject = spec
    if style_kind == "item":
        return ITEM_STYLE.format(subject=subject)
    hn, hx = HUE_V2[hue_key]
    if style_kind == "light":
        return LIGHT_ART_STYLE.format(subject=subject, hue_name=hn, hex=hx)
    if style_kind == "light_ward":
        return LIGHT_WARD_STYLE.format(subject=subject, hue_name=hn, hex=hx)
    if style_kind == "eclipse":
        return ECLIPSE_ART_STYLE.format(subject=subject)
    if style_kind == "eclipse_ward":
        return ECLIPSE_WARD_STYLE.format(subject=subject)
    return ART_STYLE.format(subject=subject, hue_name=hn, hex=hx)


def seed_for(prov_key: str) -> int:
    return zlib.crc32(prov_key.encode("utf-8")) % 100000


def master_path(spec: tuple[str, str, str, str, str, str, str, str]) -> Path:
    return AI_ROOT / spec[2] / f"{spec[3]}.png"


def meta_path(spec: tuple[str, str, str, str, str, str, str, str]) -> Path:
    return AI_ROOT / spec[2] / f"{spec[3]}-meta.json"


def paint_one(
    spec: tuple[str, str, str, str, str, str, str, str],
    api_key: str,
    force: bool,
    log_lock: threading.Lock,
) -> tuple[str, str, dict[str, Any]]:
    prov_key = spec[0]
    mpath = master_path(spec)
    metapath = meta_path(spec)
    if not force and mpath.exists() and metapath.exists():
        return prov_key, "skip", {}
    prompt = build_prompt(spec)
    body = json.dumps({
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": SIZE,
        "quality": QUALITY,
        "output_format": "png",
        "background": "opaque",
    }).encode("utf-8")
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=body,
        headers={
            "Authorization": "Bearer " + api_key,
            "Content-Type": "application/json",
        },
        method="POST",
    )
    resp = None
    last_err = ""
    for attempt in range(5):
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                resp = json.loads(r.read().decode("utf-8"))
            break
        except urllib.error.HTTPError as e:
            err_body = e.read()[:300].decode("utf-8", "replace")
            last_err = f"HTTP {e.code} {err_body}"
            if e.code in (429, 500, 502, 503) and attempt < 4:
                time.sleep(15 * (attempt + 1))
                continue
            return prov_key, f"FAIL {last_err}", {}
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(8 * (attempt + 1))
                continue
            return prov_key, f"FAIL {last_err}", {}

    assert resp is not None
    raw_png = base64.b64decode(resp["data"][0]["b64_json"])
    mpath.parent.mkdir(parents=True, exist_ok=True)
    mpath.write_bytes(raw_png)

    usage = resp.get("usage") or {}
    meta = {
        "prov_key": prov_key,
        "provider": "openai",
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "seed": seed_for(prov_key),
        "prompt": prompt,
        "usage": usage,
        "is_repaint": bool(force),
        "timestamp": time.time(),
    }
    metapath.write_text(json.dumps(meta, ensure_ascii=False, indent=1), encoding="utf-8")

    with log_lock:
        USAGE_LOG.parent.mkdir(parents=True, exist_ok=True)
        with USAGE_LOG.open("a", encoding="utf-8") as fh:
            fh.write(json.dumps({
                "t": meta["timestamp"],
                "prov_key": prov_key,
                "model": MODEL,
                "quality": QUALITY,
                "is_repaint": bool(force),
                "usage": usage,
            }, ensure_ascii=False) + "\n")
    return prov_key, "ok", usage


def install_all() -> int:
    count = 0
    for spec in SPECS:
        mpath = master_path(spec)
        if not mpath.exists():
            continue
        dst = ROOT / spec[4]
        dst.parent.mkdir(parents=True, exist_ok=True)
        im = Image.open(mpath).convert("RGB").resize((128, 128), Image.LANCZOS)
        im.save(dst, format="PNG")
        count += 1
    return count


def compute_usage_summary() -> dict[str, Any]:
    calls = 0
    repaints = 0
    in_tok = 0
    out_tok = 0
    tot_tok = 0
    in_text = 0
    out_img = 0
    if USAGE_LOG.exists():
        for line in USAGE_LOG.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            calls += 1
            if rec.get("is_repaint"):
                repaints += 1
            u = rec.get("usage") or {}
            in_tok += int(u.get("input_tokens", 0))
            out_tok += int(u.get("output_tokens", 0))
            tot_tok += int(u.get("total_tokens", 0))
            in_text += int((u.get("input_tokens_details") or {}).get("text_tokens", 0))
            out_img += int((u.get("output_tokens_details") or {}).get("image_tokens", 0))
    # OpenAI gpt-image-1/2 published token rates: $5/1M text input, $40/1M image output (~$0.008-$0.011 per low 1024x1024)
    # Also include repo's flat $0.006/low image estimate for cross-reference.
    token_est_usd = round((in_tok * 5.0 + out_tok * 40.0) / 1_000_000.0, 4)
    flat_est_usd = round(calls * EST_USD_PER_LOW_IMAGE, 4)
    return {
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "installed_icons": sum(1 for s in SPECS if (ROOT / s[4]).exists()),
        "total_api_calls": calls,
        "initial_calls": calls - repaints,
        "repaints": repaints,
        "input_tokens": in_tok,
        "input_text_tokens": in_text,
        "output_tokens": out_tok,
        "output_image_tokens": out_img,
        "total_tokens": tot_tok,
        "estimated_usd_token_rate_5in_40out": token_est_usd,
        "estimated_usd_repo_flat_0006": flat_est_usd,
    }


def write_provenance() -> dict[str, Any]:
    out: dict[str, Any] = {}
    for spec in SPECS:
        prov_key = spec[0]
        metapath = meta_path(spec)
        if not metapath.exists():
            continue
        meta = json.loads(metapath.read_text(encoding="utf-8"))
        out[prov_key] = {
            "source": f"ai/openai/{spec[2]}/{spec[3]}.png",
            "provider": "openai",
            "model": MODEL,
            "quality": QUALITY,
            "seed": int(meta.get("seed", seed_for(prov_key))),
            "prompt": str(meta.get("prompt", build_prompt(spec))),
            "picked_by": "tierA1-visual-qc (low quality, provisional until user review)",
            "usage": meta.get("usage") or {},
        }
    summary = compute_usage_summary()
    out["_summary"] = summary
    PROVENANCE_OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return summary


def build_contact_sheet() -> Path:
    groups = [
        ("Talismans & Phu Bao (9) - assets/icons/items/", [s for s in SPECS if s[1] == "talisman"]),
        ("Named Eclipse Artifacts (2) - assets/icons/items/", [s for s in SPECS if s[1] == "named"]),
        ("Quang / Am / Eclipse Techniques (5) - assets/icons/techniques/", [s for s in SPECS if s[1] == "technique"]),
        ("Combat Arts (19) - assets/icons/arts/", [s for s in SPECS if s[1] == "art"]),
    ]
    cols = 5
    tile = 128
    pad_x = 24
    pad_y = 14
    label_h = 34
    cell_w = tile + pad_x
    cell_h = tile + label_h + pad_y
    margin = 24
    header_h = 36
    title_h = 46

    total_h = margin + title_h
    for _hdr, items in groups:
        rows = (len(items) + cols - 1) // cols
        total_h += header_h + rows * cell_h + 12
    total_h += margin
    total_w = margin * 2 + cols * cell_w

    bg = (28, 19, 14)
    img = Image.new("RGB", (total_w, total_h), bg)
    dr = ImageDraw.Draw(img)
    try:
        font_title = ImageFont.truetype("arial.ttf", 20)
        font_hdr = ImageFont.truetype("arial.ttf", 15)
        font_lbl = ImageFont.truetype("arial.ttf", 11)
    except Exception:
        font_title = ImageFont.load_default()
        font_hdr = font_title
        font_lbl = font_title

    dr.text((margin, margin), "Tier A1 Missing Icons Contact Sheet (35 icons, gpt-image-2 quality=low, 128x128)", fill=(232, 217, 181), font=font_title)
    y = margin + title_h

    for hdr, items in groups:
        dr.line([(margin, y), (total_w - margin, y)], fill=(120, 96, 56), width=1)
        dr.text((margin, y + 8), hdr, fill=(201, 162, 90), font=font_hdr)
        y += header_h
        for idx, spec in enumerate(items):
            r = idx // cols
            c = idx % cols
            cx = margin + c * cell_w
            cy = y + r * cell_h
            dst = ROOT / spec[4]
            # brass border frame around tile
            dr.rectangle([cx - 2, cy - 2, cx + tile + 1, cy + tile + 1], outline=(160, 128, 72), width=1)
            if dst.exists():
                im = Image.open(dst).convert("RGB").resize((tile, tile), Image.LANCZOS)
                img.paste(im, (cx, cy))
            else:
                dr.rectangle([cx, cy, cx + tile - 1, cy + tile - 1], fill=(180, 0, 120))
            stem = Path(spec[4]).stem
            # Wrap long stems onto two lines so nothing overlaps
            if len(stem) > 20:
                mid = stem.rfind("_", 0, 20)
                if mid <= 4:
                    mid = 20
                line1, line2 = stem[:mid], stem[mid:]
                dr.text((cx, cy + tile + 3), line1, fill=(235, 224, 198), font=font_lbl)
                dr.text((cx, cy + tile + 16), line2, fill=(210, 195, 165), font=font_lbl)
            else:
                dr.text((cx, cy + tile + 5), stem, fill=(235, 224, 198), font=font_lbl)
        rows = (len(items) + cols - 1) // cols
        y += rows * cell_h + 12

    CONTACT_OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(CONTACT_OUT, format="PNG")
    return CONTACT_OUT


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Generate & install 35 Tier A1 icons at low quality.")
    ap.add_argument("--dry-run", action="store_true", help="Print all selected specs, prompts, and cost estimate.")
    ap.add_argument("--only", default="", help="Comma-separated prov_keys or file stems to paint.")
    ap.add_argument("--force", action="store_true", help="Repaint selected icons even if masters already exist.")
    ap.add_argument("--contact-only", action="store_true", help="Skip API calls; reinstall, write provenance & contact sheet.")
    args = ap.parse_args(argv)

    selected = SPECS
    if args.only:
        want = {x.strip() for x in args.only.split(",") if x.strip()}
        selected = [s for s in SPECS if s[0] in want or Path(s[4]).stem in want or s[3] in want]
        found = {s[0] for s in selected} | {Path(s[4]).stem for s in selected} | {s[3] for s in selected}
        missing = [w for w in want if w not in found]
        if missing:
            print("ERROR unknown keys:", ", ".join(missing), file=sys.stderr)
            return 2

    if args.dry_run:
        to_paint = [s for s in selected if args.force or not master_path(s).exists()]
        print(f"DRY RUN: {len(selected)} selected ({len(to_paint)} to paint, {len(selected) - len(to_paint)} skip)")
        print(f"Model={MODEL}, quality={QUALITY}, size={SIZE}, max_workers={MAX_WORKERS}")
        print(f"Repo flat est: ${len(to_paint) * EST_USD_PER_LOW_IMAGE:.4f} (token-based approx ${len(to_paint) * 0.009:.4f})")
        for i, s in enumerate(selected, 1):
            print(f"[{i:02d}/{len(selected):02d}] {s[0]} -> {s[4]}")
            print(f"  prompt: {build_prompt(s)}")
        return 0

    if not args.contact_only:
        api_key = resolve_api_key()
        log_lock = threading.Lock()
        t0 = time.time()
        ok = skip = fail = 0
        with concurrent.futures.ThreadPoolExecutor(max_workers=MAX_WORKERS) as ex:
            futs = [ex.submit(paint_one, s, api_key, args.force, log_lock) for s in selected]
            for fut in concurrent.futures.as_completed(futs):
                pk, status, usage = fut.result()
                if status == "ok":
                    ok += 1
                    print(f"OK   {pk} tokens={usage.get('total_tokens', '?')}", flush=True)
                elif status == "skip":
                    skip += 1
                else:
                    fail += 1
                    print(f"FAIL {pk}: {status}", flush=True)
        print(f"Paint pass done in {time.time() - t0:.1f}s: ok={ok}, skip={skip}, fail={fail}", flush=True)
        if fail:
            return 1

    installed = install_all()
    summary = write_provenance()
    sheet = build_contact_sheet()
    print(f"Installed: {installed}/{len(SPECS)}")
    print(f"Provenance: {PROVENANCE_OUT}")
    print(f"Contact sheet: {sheet}")
    print("Usage summary:", json.dumps(summary, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
