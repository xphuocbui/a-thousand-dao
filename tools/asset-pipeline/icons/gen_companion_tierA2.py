"""Tier A2 Companion Art Pipeline: 8 Spirit Insect species icons + 8 Wild Spirit Beast family portraits.

Sources of truth:
  - assets/data/creatures_linh_trung.json (8 Spirit Insect species -> assets/icons/insects/<species_id>.png, 128x128 RGB PNG)
  - assets/data/creatures_linh_thu.json   (8 wild beast_families   -> assets/portraits/beasts/family_<family_id>.webp, 1024x1536 RGB WebP)

STRICT QUALITY RULE:
  - OpenAI model="gpt-image-2" at quality="low" ONLY (never medium or high).
  - ThreadPoolExecutor(max_workers=6) for parallel generation.
  - Writes provenance sidecar to tools/asset-pipeline/icons/provenance_tierA2.json (never edits assets/icons/PROVENANCE.json).
  - Writes QC contact sheet to production/qa/evidence/art-tierA2-companions-contact.png.

Usage (from repo root):
  python -I tools/asset-pipeline/icons/gen_companion_tierA2.py --dry
  python -I tools/asset-pipeline/icons/gen_companion_tierA2.py
  python -I tools/asset-pipeline/icons/gen_companion_tierA2.py --only insect:han_tam,family:wolf_hound --force
  python -I tools/asset-pipeline/icons/gen_companion_tierA2.py --install-only
  python -I tools/asset-pipeline/icons/gen_companion_tierA2.py --qc-only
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
from typing import Dict, List, Tuple

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

INSECTS_JSON = os.path.join(ROOT, "assets", "data", "creatures_linh_trung.json")
BEASTS_JSON = os.path.join(ROOT, "assets", "data", "creatures_linh_thu.json")

RAW_INSECT_DIR = os.path.join(HERE, "ai", "openai", "insects")
RAW_FAMILY_DIR = os.path.join(ROOT, "tools", "asset-pipeline", "portraits", "out", "authored", "wild-families")

GAME_INSECT_DIR = os.path.join(ROOT, "assets", "icons", "insects")
GAME_FAMILY_DIR = os.path.join(ROOT, "assets", "portraits", "beasts")

PROVENANCE_PATH = os.path.join(HERE, "provenance_tierA2.json")
QC_PATH = os.path.join(ROOT, "production", "qa", "evidence", "art-tierA2-companions-contact.png")

MODEL = "gpt-image-2"
QUALITY = "low"  # HARD-ENFORCED: low quality ONLY
INSECT_SIZE = "1024x1024"
FAMILY_SIZE = "1024x1536"
INSECT_OUT_PX = (128, 128)
FAMILY_OUT_PX = (1024, 1536)

# OpenAI direct API token pricing (2x the 50% Batch API rates in openai_batch_icons.py):
#   $5.00 / 1M text input tokens + $30.00 / 1M output image tokens
PRICE_PER_1M_TEXT_IN = 5.0
PRICE_PER_1M_IMAGE_OUT = 30.0
EST_PER_INSECT = 0.006
EST_PER_FAMILY = 0.010

# Exact style & usage blocks harmonized with tools/asset-pipeline/portraits/paint_beasts.py
BEAST_XIANXIA_STYLE = (
    "A single painted spirit-beast portrait for a historical grand-strategy game set in an original Chinese cultivation "
    "(xianxia) world of immortal cultivators and spirit animals. Refined semi-realistic oil painting with visible soft "
    "brushwork, in the manner of a luminous xianxia illustration: warm or ethereal spirit-light key light from the "
    "upper left, a gentle glowing rim light along fur, feathers, or scales, and a dark softly blurred painterly background "
    "with drifting mist and subtle elemental qi motes matching the beast's nature and habitat. Naturalistic, anatomically "
    "grounded animal form elevated by quiet xianxia majesty and living intelligence in the eyes — never cartoonish, "
    "chibi, anthropomorphic, or a generic Western fantasy monster. Vertical portrait orientation (1024x1536), with the "
    "beast as the sole portrait subject filling the frame cleanly and its head and face placed prominently in the upper "
    "half. Zero human figures, hands, arms, shoulders, or riders anywhere in the image (only natural perches, stone "
    "ledges, water, or branches where noted). Zero collars, bells, saddles, harnesses, scrolls, or man-made props (this is "
    "a wild untamed spirit beast). No text, no letters, no runes, no signatures, no frames, no borders, no watermarks."
)

BEAST_USAGE = (
    "How it is used: this is a wild spirit-beast family portrait in the game's UI, shown vertically at 112x140 inside a "
    "carved rosewood and brass detail frame, and also top-cropped tightly into a 48x48 square thumbnail in rosters and "
    "tooltips. Therefore the beast's head, living eyes, and upper-body silhouette must sit clearly in the upper half of "
    "the frame, cleanly separated by light against the darker misty background, and its defining silhouette must be bold, "
    "simple, and unmistakable even at thumbnail size. Keep the beast alone in frame with zero human figures and zero text, "
    "numbers, borders, or decorative frames."
)

# Spirit Insect species icon style harmonized with gen_item_icons.py & Art Bible §7.1/§7.5
INSECT_ICON_STYLE = (
    "A single painted spirit-insect species icon emblem for a historical grand-strategy RPG set in an original Chinese "
    "cultivation (xianxia) world, in the refined xianxia ink-and-mineral painted concept-art style of the game's inventory "
    "and art tiles: {subject}. One unmistakable spirit insect alone, centered cleanly and filling about 78% of the square "
    "with breathing margin on all four sides, seen from a crisp dorsal three-quarter view so its wings, carapace, horn, "
    "or legs form an iconic silhouette readable even at 40x40 pixels. Rich mineral-and-ink painterly rendering with luminous "
    "element-tinted qi highlights ({palette}), warm-or-cool spirit light from the upper left, strong value contrast, and "
    "crisp specular rim light separating the insect cleanly from a deep very dark {bg_tint} vignette background. "
    "No text, no letters, no Chinese characters, no numbers, no square border, no circular frame, no medallion ring, "
    "no human hands, no watermark."
)

# 8 canonical Spirit Insect species (assets/data/creatures_linh_trung.json)
INSECT_SPECS: List[Dict[str, str]] = [
    {
        "id": "thiet_khai",
        "name": "Iron-Shell Beetle",
        "name_vi": "Thiết Khải Giáp Trùng",
        "element": "kim",
        "palette": "gleaming pale silver-white (#FFFFFF) metallic specular highlights, burnished gunmetal steel, and dark forged iron",
        "bg_tint": "steel-charcoal",
        "subject": (
            "an Iron-Shell Spirit Beetle (Thiết Khải Giáp Trùng), a stout heavily armored xianxia rhinoceros-beetle "
            "seen from an angled dorsal three-quarter view, with layered dark forged-iron segmented wing-plates riveted "
            "by natural metallic ridges, a bold upturned curved silver-steel horn on its head, sharp metallic legs tucked "
            "compactly, and crisp bright silver-white metal qi glinting along its beveled carapace seams"
        ),
    },
    {
        "id": "han_tam",
        "name": "Frost-Silk Worm",
        "name_vi": "Hàn Tằm",
        "element": "thuy",
        "palette": "luminous glacier frost-cyan (#C8F8FF), deep translucent sapphire-blue (#2A50E0), and crystalline ice-white rim light",
        "bg_tint": "midnight sapphire-indigo",
        "subject": (
            "a Frost-Silk Spirit Worm (Hàn Tằm), a plump gracefully S-curved translucent crystal-white and pale-sapphire "
            "spirit silkworm curled into a bold readable emblem, its smooth segmented ice-jade body glowing softly from "
            "within with delicate hoarfrost needles along its dorsal ridge, spinning a single luminous spiraling ribbon "
            "of radiant pale-cyan frost silk from its mouthparts"
        ),
    },
    {
        "id": "huyet_sat",
        "name": "Crimson-Leech Gnat",
        "name_vi": "Huyết Sát Duệ",
        "element": "moc",
        "palette": "vivid blood-crimson ruby (#E03040), translucent scarlet wing veins, dark obsidian chitin, and faint toxic jade-green (#22B07A) qi siphon wisps",
        "bg_tint": "deep dark burgundy-charcoal",
        "subject": (
            "a Crimson-Leech Spirit Gnat (Huyết Sát Duệ), a fierce predatory xianxia blood-gnat angled diagonally in "
            "mid-flight, featuring a needle-sharp gleaming crimson proboscis, two pairs of slender swept translucent "
            "veined wings glowing scarlet-red, a dark lacquered thorax, and a swollen translucent ruby-crimson abdomen "
            "pulsing with siphoned life essence and tiny swirling jade-emerald wood qi motes"
        ),
    },
    {
        "id": "xich_diem",
        "name": "Ember-Wing Moth",
        "name_vi": "Xích Diệm Nga",
        "element": "hoa",
        "palette": "blazing vermilion-orange (#FF7A1A), incandescent solar gold, white-hot flame eyespots, and charred velvety obsidian wing bases",
        "bg_tint": "very dark warm scorched-umber",
        "subject": (
            "an Ember-Wing Spirit Moth (Xích Diệm Nga), a majestic broad-winged xianxia fire moth viewed from a crisp "
            "dorsal three-quarter angle with wide scalloped wings spread open, dark soot-velvet wing roots flaring into "
            "vivid vermilion-orange and incandescent white-gold flame patterns like live hearth embers, crowned with "
            "delicate feathery golden antennae and delicate rising sparks"
        ),
    },
    {
        "id": "loi_cham",
        "name": "Thunder-Needle Hornet",
        "name_vi": "Lôi Châm Phong",
        "element": "loi",
        "palette": "crackling electric violet (#B060FF), blinding lavender-white lightning arcs, and sleek obsidian-amethyst chitin bands",
        "bg_tint": "deep storm-indigo charcoal",
        "subject": (
            "a Thunder-Needle Spirit Hornet (Lôi Châm Phong), a razor-sleek aggressive xianxia spirit hornet poised "
            "diagonally in mid-strike, banded in polished obsidian-black and luminous amethyst-violet armor segments, "
            "narrow swept translucent wings humming with energy, and a long spear-sharp blazing white-violet lightning "
            "needle stinger crackling with crisp forked electric arcs"
        ),
    },
    {
        "id": "thon_linh",
        "name": "Spirit-Siphon Cicada",
        "name_vi": "Thôn Linh Thiền",
        "element": "moc",
        "palette": "luminous emerald-jade (#22B07A), pale celadon-pearl wing veins, antique mineral malachite, and soft spirit-mint aura",
        "bg_tint": "deep dark forest-obsidian",
        "subject": (
            "a Spirit-Siphon Cicada (Thôn Linh Thiền), a sculptural carved-jade-like xianxia spirit cicada seen from a "
            "clean dorsal three-quarter view, with wide glassy translucent veined emerald-and-pearl wings swept back in "
            "an unmistakable triangular cicada silhouette, glowing amber-jade compound eyes, and delicate spiraling wisps "
            "of luminous pale-mint spiritual energy drawing smoothly into its head"
        ),
    },
    {
        "id": "bich_doc",
        "name": "Venom-Jade Scarab",
        "name_vi": "Bích Độc Trùng",
        "element": "tho",
        "palette": "warm antique earth-ochre bronze (#B47A40), weathered dark stone carapace, and glowing toxic malachite-emerald (#22B07A) venom seams",
        "bg_tint": "deep dark earth-umber",
        "subject": (
            "a Venom-Jade Scarab (Bích Độc Trùng), a broad flat-domed horned xianxia poison scarab beetle seen from "
            "dorsal three-quarter view, its rugged dark earth-ochre and burnished-bronze stone-like shell fractured with "
            "vivid glowing emerald-malachite venom veins, twin curved jade-tipped pincer mandibles glistening with a drop "
            "of luminous green toxin, and subtle earthy-jade miasma curling underneath"
        ),
    },
    {
        "id": "u_anh",
        "name": "Shadow-Veil Moth",
        "name_vi": "U Ảnh Điệp",
        "element": "am",
        "palette": "deep royal darkness-amethyst (#8A3AB8), spectral moonlight-lavender (#CFC4FF) wing crescents, and velvety midnight ink-black",
        "bg_tint": "near-black obsidian-violet",
        "subject": (
            "a Shadow-Veil Spirit Butterfly-Moth (U Ảnh Điệp), a haunting graceful xianxia dark-element swallowtail "
            "moth viewed dorsally with elongated flowing trailing hindwing tails, velvety ink-black and deep midnight-purple "
            "wings rimmed with luminous spectral amethyst-violet glow and twin pale silver-lavender moon-crescent markings, "
            "its wing edges trailing softly into delicate dark ink-smoke wisps"
        ),
    },
]

# 8 canonical Wild Spirit Beast families (assets/data/creatures_linh_thu.json)
FAMILY_SPECS: List[Dict[str, str]] = [
    {
        "id": "crane_raptor",
        "name": "Crane & Raptor",
        "name_vi": "Hạc Ưng",
        "element": "phong",
        "subject": (
            "The moment: perched regally atop a jagged pine-crowned limestone crag above sunlit highland clouds at crisp "
            "morning, a noble wild wind-spirit highland crane-eagle turns its sharp aristocratic head in three-quarter "
            "profile toward the viewer, wings half-folded with breeze-tossed crest plumes streaming back. Signature mark, "
            "most important: a commanding tall white-and-celadon spirit crane silhouette with sweeping pale snow-white "
            "neck and chest feathers, slate-jade and ink-black primary wingtips, a crisp crimson crown patch, and long "
            "wind-swept white head plumes lifting into the gale. Head and expression: keen pale-amber eyes brimming with "
            "aloof highland clarity, long straight honed ivory-slate beak held calmly level, sleek arched neck. Body and "
            "plumage: powerful wind-carved avian chest and layered pearl-white and celadon-grey wing coverts gripping the "
            "mossy cliff rock with strong dark talons. Qi and realm presence: untamed wild wind-element spirit beast, "
            "traced by graceful luminous ribbons of pale mint-silver wind qi (#B5F5E0) and drifting cloud motes curling "
            "around its wings. Setting and background: dark softly blurred highland cliff pines, rolling indigo-slate "
            "mountain peaks, and drifting dawn mist. Light: crisp silver-gold morning spirit-light from the upper left "
            "illuminating the white neck and keen eye, with a bright celadon-white rim light along the wind-tossed crest."
        ),
    },
    {
        "id": "spirit_bird",
        "name": "Spirit Bird",
        "name_vi": "Linh Điểu",
        "element": "moc",
        "subject": (
            "The moment: perched gracefully on a mossy blossoming bough of an ancient mountain plum-and-bamboo grove at "
            "luminous dawn, a radiant wild emerald-jade luan spirit bird turns its crowned head in three-quarter view "
            "toward the viewer with bright living curiosity. Signature mark, most important: an unmistakable graceful "
            "xianxia spirit-luan songbird-pheasant form adorned with an airy swept-back crown of three shimmering emerald "
            "and turquoise crest feathers, iridescent jade-green and teal-gold mantle plumage, and long flowing "
            "jade-and-gold tail ribbons cascading down past the mossy branch. Head and expression: refined sculpted avian "
            "head in luminous emerald and pale celadon, glossy dark-amber eyes catching a crisp bright highlight, slender "
            "warm-ivory beak closed serenely. Body and plumage: slender poised chest in warm golden-jade and turquoise "
            "feathers with fine painterly brushwork, delicate dark toes perched naturally on damp mossy bark. Qi and "
            "realm presence: untamed wild wood-element spirit beast, surrounded by gentle drifting emerald-jade (#22B07A) "
            "vitality motes and tiny floating pale blossom petals catching soft spirit light. Setting and background: "
            "dark softly blurred misty bamboo forest, shadowed deep-green mountain foliage, and warm forest haze. Light: "
            "warm emerald-gold morning spirit-light from the upper left lighting the iridescent cheek and chest, with a "
            "luminous jade-gold rim tracing the crest plumes and back."
        ),
    },
    {
        "id": "wolf_hound",
        "name": "Wolf & Hound",
        "name_vi": "Lang Khuyển",
        "element": "kim",
        "subject": (
            "The moment: standing tall and fiercely alert on a rugged dark granite outcrop above a misty mountain pass at "
            "silver twilight, a wild silver-iron mountain spirit wolf turns its broad noble head and heavy ruffed "
            "shoulders in three-quarter view toward the viewer, ears pricked sharply forward. Signature mark, most "
            "important: an unmistakable wild alpha spirit-wolf silhouette clad in dense metallic silver-grey and "
            "iron-charcoal fur with a wide bristling pale-silver neck ruff whose guard hairs gleam like spun steel, "
            "unblemished and wild with zero scars or collars. Head and expression: strong wolf muzzle in silver-ash and "
            "dark charcoal, piercing luminous pale-gold eyes locked steadily on the viewer with sharp wild intelligence, "
            "pointed upright ears edged in ink-black, firm closed jaws. Body and coat: deep muscular lupine chest and "
            "powerful forequarters coated in thick layered steel-grey and pale silver-white fur catching crisp moonlight. "
            "Qi and realm presence: untamed wild metal-element spirit beast, carrying a crisp cool silver-white (#FFFFFF) "
            "metallic sheen and subtle drifting sharp white-silver metal qi glints along its bristling shoulder ruff. "
            "Setting and background: dark softly blurred craggy alpine cliffs, shadowed mountain pines, and swirling cool "
            "silver-indigo mist. Light: cool silver-white spirit moonlight from the upper left sculpting the brow and "
            "steel-grey ruff, with a bright silver rim light along the ears and arched back."
        ),
    },
    {
        "id": "spirit_steed",
        "name": "Spirit Steed",
        "name_vi": "Linh Mã",
        "element": "phong",
        "subject": (
            "The moment: standing free and untamed atop a windswept highland ridge at bright misty dawn, a wild azure-grey "
            "and snow-white spirit stallion lifts its noble head high in heroic three-quarter chest-up portrait, long "
            "silky silver-white mane whipping backward in the mountain gale. Signature mark, most important: a majestic "
            "wild unharnessed xianxia spirit horse (strictly zero bridle, zero saddle, zero collar, zero reins) with a "
            "gleaming pale pearl-white and misty celadon-grey coat, sculpted arched crest, and an abundant wind-streamed "
            "silvery-white mane and forelock glowing softly with drifting wind wisps. Head and expression: refined "
            "equine profile with bright dark-teal intelligent eyes, alert pricked ears, flared nostrils tasting the morning "
            "gale, serene untamed nobility. Body and coat: powerful muscular equine chest and graceful sloping shoulders "
            "painted in luminous pearl, misty slate, and soft warm-cream brushwork. Qi and realm presence: untamed wild "
            "wind-element spirit beast, wreathed in delicate translucent ribbons of luminous pale mint-celadon wind qi "
            "(#B5F5E0) and fine silver air motes streaming off its tossing mane. Setting and background: dark softly "
            "blurred highland steppe ridge, distant rolling misty mountain ranges, and cool indigo-amber dawn sky. Light: "
            "clear golden-silver dawn spirit-light from the upper left illuminating the sculpted muzzle and shoulder, "
            "with a bright ethereal mint-white rim lighting the flying mane."
        ),
    },
    {
        "id": "sable_marten",
        "name": "Sable & Marten",
        "name_vi": "Điêu Thử",
        "element": "bang",
        "subject": (
            "The moment: perched alert and lithe along a frost-dusted dark cedar branch overlooking a misty winter gorge "
            "at twilight, a wild frosted silver-blue and cream-white spirit marten pauses mid-stride, lifting its slender "
            "neck and sharp triangular face toward the viewer in crisp three-quarter view. Signature mark, most important: "
            "an unmistakable agile mustelid spirit-marten silhouette with thick lustrous winter fur shaded from frosted "
            "slate-blue along the back to snowy pearl-cream across the throat and chest, rounded frost-tipped ears, "
            "delicate white whiskers beaded with tiny ice crystals, and a long plush silver-tipped tail curving beneath "
            "the branch. Head and expression: keen pointed sable face with luminous pale ice-cyan eyes full of sly wild "
            "cleverness, small dark-slate nose, alert forward-turned ears. Body and coat: sinuous nimble torso wrapped in "
            "rich multi-layered silky winter fur, fine agile dark paws gripping the frosted bark. Qi and realm presence: "
            "untamed wild ice-element spirit beast, surrounded by delicate curling tendrils of pale glacier-cyan frost "
            "vapour (#C8F8FF) and tiny sparkling ice motes hovering around its plush ruff and tail. Setting and "
            "background: dark softly blurred frost-laden pine needles, deep slate-blue winter ravine, and drifting cold "
            "mist. Light: crisp cool moonlight from the upper left catching the pale throat fur and icy eyes, with a "
            "luminous frost-cyan rim tracing the ears, back, and fluffy tail."
        ),
    },
    {
        "id": "lynx_tiger",
        "name": "Lynx & Tiger",
        "name_vi": "Báo Hổ",
        "element": "kim",
        "subject": (
            "The moment: crouched powerfully atop a dark mossy basalt ledge overlooking a misty bamboo mountain gorge at "
            "amber dusk, a fierce wild white-gold mountain spirit tiger-leopard fixes the viewer with a commanding "
            "three-quarter stare, broad shoulders coiled and whiskers fanned wide. Signature mark, most important: an "
            "unmistakable regal wild white-and-pale-ochre mountain spirit tiger silhouette marked with bold calligraphic "
            "ink-black stripes across its brow and broad cheeks, thick silver-white cheek ruffs, and gleaming ivory "
            "whiskers catching metallic light. Head and expression: broad sculpted feline head with intense luminous "
            "golden-amber eyes full of sovereign predatory poise, dark-rimmed alert rounded ears, closed powerful jaws, "
            "bold ink-like markings framing the forehead naturally (no written characters). Body and coat: massive "
            "muscular feline forequarters and heavy paws braced firmly on dark weathered rock, lush warm-ivory and "
            "silver-ochre pelt rendered with rich painterly strokes. Qi and realm presence: untamed wild metal-element "
            "spirit beast, rimmed by a razor-crisp cool silver-white (#FFFFFF) metallic spirit sheen and tiny gleaming "
            "pale-silver qi sparks drifting off its bristling ruff and claws. Setting and background: dark softly blurred "
            "mountain crags, misty deep-green valley pines, and brooding dusk haze. Light: dramatic warm-silver spirit "
            "key light from the upper left illuminating the striped brow and amber eyes, with a sharp pale-silver rim "
            "separating its shoulders from the dark gorge mist."
        ),
    },
    {
        "id": "cattle_turtle",
        "name": "Earth Ox & Tortoise",
        "name_vi": "Linh Ngưu / Huyền Quy",
        "element": "tho",
        "subject": (
            "The moment: resting solidly atop a mossy riverside boulder amid warm golden mountain mist at late afternoon, "
            "an ancient monumental wild earth-spirit tortoise (Huyền Quy) extends its heavy noble stone-scaled head and "
            "thick weathered neck in stately three-quarter portrait toward the viewer. Signature mark, most important: "
            "an unmistakable ancient xianxia earth-tortoise silhouette featuring a high domed carapace of weathered "
            "dark-basalt hexagonal plates veined with warm glowing ochre-amber mineral seams and tufts of old forest "
            "moss, paired with a rugged horned-brow reptilian head and thick column-like earth-armored forelegs planted "
            "firmly on rock. Head and expression: venerable sculpted tortoise head with craggy slate-and-ochre scales, "
            "calm deeply wise golden-amber eyes gleaming softly beneath heavy stony brows, serene immemorial patience. "
            "Body and shell: massive weighty earth-guardian build whose heavy sculpted shell rises behind its shoulders "
            "like a miniature mountain ridge. Qi and realm presence: untamed wild earth-element spirit beast, wreathed in "
            "slow heavy drifting motes of warm ochre-gold earth qi (#B47A40) and subtle golden mineral dust rising off "
            "its mossy shell crevices. Setting and background: dark softly blurred misty river cliffs, ancient gnarled "
            "roots, and warm amber-brown canyon haze. Light: warm golden-hour spirit light from the upper left grazing "
            "the craggy brow and ochre-veined shell ridges, with a soft antique-gold rim along the high carapace."
        ),
    },
    {
        "id": "seal_aquatic",
        "name": "Aquatic Spirit",
        "name_vi": "Thủy Thú",
        "element": "thuy",
        "subject": (
            "The moment: rising gracefully half out of dark misty spirit-lake water onto a wet black river boulder at "
            "moonlit dusk, a sleek wild river-spirit aquatic otter-seal beast (Thủy Thú) arches its supple neck and turns "
            "its whiskered head in luminous three-quarter portrait toward the viewer, glistening droplets clinging to its "
            "pelt. Signature mark, most important: an unmistakable streamlined aquatic spirit-beast silhouette with "
            "velvety wet deep sapphire-slate and dark-indigo fur transitioning to pale silver-azure along the throat "
            "and chest, sleek swept-back ears, long luminous translucent water-beaded whiskers, and webbed clawed "
            "forepaws resting on the slick stone. Head and expression: refined otter-seal head with large glossy "
            "sapphire-amber eyes full of serene watery intelligence, smooth dark muzzle catching bright specular droplets, "
            "graceful poised neck. Body and coat: supple muscular aquatic body glistening with wet painterly highlights "
            "against churning dark water below. Qi and realm presence: untamed wild water-element spirit beast, encircled "
            "by graceful luminous ribbons of deep sapphire-blue water qi (#2A50E0) and tiny glowing pale-cyan water "
            "beads hovering lightly above the dark lake ripples. Setting and background: dark softly blurred misty lake "
            "shore, shadowed reed banks, wet basalt stones, and deep midnight-blue water mist. Light: cool silver-azure "
            "moonlight from the upper left catching the wet brow and glistening whiskers, with a bright sapphire-cyan rim "
            "tracing the arched back and shoulders."
        ),
    },
]


def verify_against_data() -> None:
    """Assert INSECT_SPECS and FAMILY_SPECS match the exact 8+8 IDs in game data JSONs."""
    with open(INSECTS_JSON, encoding="utf-8") as fh:
        insects_data = json.load(fh)
    expected_insects = list(insects_data["species"].keys())
    actual_insects = [s["id"] for s in INSECT_SPECS]
    if set(expected_insects) != set(actual_insects) or len(expected_insects) != len(actual_insects):
        raise RuntimeError(f"Insect species mismatch! expected={expected_insects}, actual={actual_insects}")

    with open(BEASTS_JSON, encoding="utf-8") as fh:
        beasts_data = json.load(fh)
    expected_families = list(beasts_data["beast_families"].keys())
    actual_families = [s["id"] for s in FAMILY_SPECS]
    if set(expected_families) != set(actual_families) or len(expected_families) != len(actual_families):
        raise RuntimeError(f"Beast families mismatch! expected={expected_families}, actual={actual_families}")


def build_insect_prompt(spec: Dict[str, str]) -> str:
    return INSECT_ICON_STYLE.format(
        subject=spec["subject"],
        palette=spec["palette"],
        bg_tint=spec["bg_tint"],
    )


def build_family_prompt(spec: Dict[str, str]) -> str:
    return BEAST_XIANXIA_STYLE + "\n\n" + BEAST_USAGE + "\n\n" + spec["subject"]


def all_jobs() -> List[Dict[str, str]]:
    jobs: List[Dict[str, str]] = []
    for s in INSECT_SPECS:
        jobs.append({
            "job_key": f"insect:{s['id']}",
            "kind": "insect",
            "id": s["id"],
            "name": s["name"],
            "name_vi": s["name_vi"],
            "element": s["element"],
            "size": INSECT_SIZE,
            "raw_path": os.path.join(RAW_INSECT_DIR, f"{s['id']}.png"),
            "meta_path": os.path.join(RAW_INSECT_DIR, f"{s['id']}-meta.json"),
            "game_path": os.path.join(GAME_INSECT_DIR, f"{s['id']}.png"),
            "res_path": f"res://assets/icons/insects/{s['id']}.png",
            "prompt": build_insect_prompt(s),
        })
    for s in FAMILY_SPECS:
        jobs.append({
            "job_key": f"family:{s['id']}",
            "kind": "family",
            "id": s["id"],
            "name": s["name"],
            "name_vi": s["name_vi"],
            "element": s["element"],
            "size": FAMILY_SIZE,
            "raw_path": os.path.join(RAW_FAMILY_DIR, f"family_{s['id']}.png"),
            "meta_path": os.path.join(RAW_FAMILY_DIR, f"family_{s['id']}-meta.json"),
            "game_path": os.path.join(GAME_FAMILY_DIR, f"family_{s['id']}.webp"),
            "res_path": f"res://assets/portraits/beasts/family_{s['id']}.webp",
            "prompt": build_family_prompt(s),
        })
    return jobs


def call_openai_image(prompt: str, size: str) -> dict:
    """Call OpenAI /v1/images/generations with gpt-image-2 at quality='low' ONLY."""
    api_key = os.environ.get("OPENAI_API_KEY", "")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY is not set")
    assert MODEL == "gpt-image-2" and QUALITY == "low"

    payload = json.dumps({
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": size,
        "quality": QUALITY,
    }).encode("utf-8")

    last_err = None
    for attempt in range(4):
        req = urllib.request.Request(
            "https://api.openai.com/v1/images/generations",
            data=payload,
            headers={
                "Authorization": "Bearer " + api_key,
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=600) as fh:
                return json.load(fh)
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:400]
            last_err = f"HTTP {exc.code}: {err_body}"
            if exc.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
        except Exception as exc:
            last_err = str(exc)
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
    raise RuntimeError(last_err or "unknown error")


_lock = threading.Lock()
_run_calls: List[dict] = []


def _usage_cost(usage: dict | None) -> Tuple[int, int, float]:
    if not isinstance(usage, dict):
        return 0, 0, 0.0
    in_d = usage.get("input_tokens_details") or {}
    out_d = usage.get("output_tokens_details") or {}
    text_in = int(in_d.get("text_tokens", usage.get("input_tokens", 0)))
    img_out = int(out_d.get("image_tokens", usage.get("output_tokens", 0)))
    usd = text_in * PRICE_PER_1M_TEXT_IN / 1_000_000.0 + img_out * PRICE_PER_1M_IMAGE_OUT / 1_000_000.0
    return text_in, img_out, usd


def paint_one(job: Dict[str, str], force: bool = False) -> Tuple[str, str]:
    raw_path = job["raw_path"]
    if not force and os.path.exists(raw_path):
        return job["job_key"], "skip"

    resp = call_openai_image(job["prompt"], job["size"])
    raw_bytes = base64.b64decode(resp["data"][0]["b64_json"])
    os.makedirs(os.path.dirname(raw_path), exist_ok=True)
    with open(raw_path, "wb") as fh:
        fh.write(raw_bytes)

    usage = resp.get("usage")
    text_in, img_out, usd = _usage_cost(usage)

    # Preserve cumulative repaint history in meta JSON so provenance tracks actual total spend!
    history: List[dict] = []
    if os.path.exists(job["meta_path"]):
        try:
            old = json.load(open(job["meta_path"], encoding="utf-8"))
            if isinstance(old.get("call_history"), list):
                history = list(old["call_history"])
            elif old.get("usage"):
                t0, i0, u0 = _usage_cost(old.get("usage"))
                history = [{
                    "attempt": 1,
                    "usage": old.get("usage"),
                    "text_in_tokens": t0,
                    "image_out_tokens": i0,
                    "usd": round(u0, 6),
                }]
        except Exception:
            history = []

    history.append({
        "attempt": len(history) + 1,
        "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "usage": usage,
        "text_in_tokens": text_in,
        "image_out_tokens": img_out,
        "usd": round(usd, 6),
    })

    meta = {
        "job_key": job["job_key"],
        "kind": job["kind"],
        "id": job["id"],
        "model": MODEL,
        "quality": QUALITY,
        "size": job["size"],
        "prompt": job["prompt"],
        "usage": usage,
        "attempts": len(history),
        "call_history": history,
    }
    with open(job["meta_path"], "w", encoding="utf-8", newline="\n") as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=2)

    with _lock:
        _run_calls.append({
            "job_key": job["job_key"],
            "text_in_tokens": text_in,
            "image_out_tokens": img_out,
            "usd": usd,
        })
    return job["job_key"], f"ok (in={text_in}, out={img_out}, ${usd:.5f})"


def install_all(jobs: List[Dict[str, str]]) -> List[dict]:
    reports = []
    os.makedirs(GAME_INSECT_DIR, exist_ok=True)
    os.makedirs(GAME_FAMILY_DIR, exist_ok=True)
    for job in jobs:
        if not os.path.exists(job["raw_path"]):
            raise FileNotFoundError(f"Missing raw master: {job['raw_path']}")
        img = Image.open(job["raw_path"]).convert("RGB")
        if job["kind"] == "insect":
            out_img = img.resize(INSECT_OUT_PX, Image.LANCZOS)
            out_img.save(job["game_path"], "PNG", optimize=True)
        else:
            out_img = img if img.size == FAMILY_OUT_PX else img.resize(FAMILY_OUT_PX, Image.LANCZOS)
            out_img.save(job["game_path"], "WEBP", quality=90, method=6)
        reports.append({
            "job_key": job["job_key"],
            "out_path": os.path.relpath(job["game_path"], ROOT).replace("\\", "/"),
            "size": list(out_img.size),
            "bytes": os.path.getsize(job["game_path"]),
        })
    return reports


def write_provenance(jobs: List[Dict[str, str]]) -> dict:
    total_calls = 0
    total_repaints = 0
    total_text_in = 0
    total_image_out = 0
    total_usd = 0.0
    entries = {}

    for job in jobs:
        meta = {}
        if os.path.exists(job["meta_path"]):
            meta = json.load(open(job["meta_path"], encoding="utf-8"))
        history = meta.get("call_history") or []
        if not history and meta.get("usage"):
            t0, i0, u0 = _usage_cost(meta.get("usage"))
            history = [{"attempt": 1, "usage": meta.get("usage"), "text_in_tokens": t0, "image_out_tokens": i0, "usd": round(u0, 6)}]

        calls_here = len(history)
        total_calls += calls_here
        if calls_here > 1:
            total_repaints += (calls_here - 1)

        t_sum = sum(int(h.get("text_in_tokens", 0)) for h in history)
        i_sum = sum(int(h.get("image_out_tokens", 0)) for h in history)
        u_sum = sum(float(h.get("usd", 0.0)) for h in history)
        total_text_in += t_sum
        total_image_out += i_sum
        total_usd += u_sum

        rel_src = os.path.relpath(job["raw_path"], ROOT).replace("\\", "/")
        rel_out = os.path.relpath(job["game_path"], ROOT).replace("\\", "/")
        prov_key = f"insects/{job['id']}" if job["kind"] == "insect" else f"beasts/family_{job['id']}"
        entries[prov_key] = {
            "kind": job["kind"],
            "id": job["id"],
            "name": job["name"],
            "name_vi": job["name_vi"],
            "element": job["element"],
            "provider": "openai",
            "model": MODEL,
            "quality": QUALITY,
            "master_size": job["size"],
            "source_master": rel_src,
            "output_path": rel_out,
            "res_path": job["res_path"],
            "prompt": meta.get("prompt", job["prompt"]),
            "attempts": calls_here,
            "latest_usage": meta.get("usage"),
            "total_text_in_tokens": t_sum,
            "total_image_out_tokens": i_sum,
            "total_usd": round(u_sum, 6),
        }

    doc = {
        "_doc": "Tier A2 companion art provenance sidecar (8 Spirit Insect icons + 8 Wild Spirit Beast family portraits). Do not merge until post-barrier.",
        "lane": "A2",
        "provider": "openai",
        "model": MODEL,
        "quality": QUALITY,
        "pricing_formula_direct_api": {
            "text_input_usd_per_1m": PRICE_PER_1M_TEXT_IN,
            "image_output_usd_per_1m": PRICE_PER_1M_IMAGE_OUT,
        },
        "summary": {
            "assets_total": len(jobs),
            "insects_count": len(INSECT_SPECS),
            "beast_families_count": len(FAMILY_SPECS),
            "total_api_calls": total_calls,
            "repaints_count": total_repaints,
            "total_text_in_tokens": total_text_in,
            "total_image_out_tokens": total_image_out,
            "total_tokens": total_text_in + total_image_out,
            "total_usd_measured_tokens": round(total_usd, 6),
            "total_usd_repo_unit_estimate": round(
                sum((EST_PER_INSECT if j["kind"] == "insect" else EST_PER_FAMILY) * max(1, entries[("insects/" + j["id"]) if j["kind"] == "insect" else ("beasts/family_" + j["id"])]["attempts"]) for j in jobs),
                4,
            ),
        },
        "entries": entries,
    }
    os.makedirs(os.path.dirname(PROVENANCE_PATH), exist_ok=True)
    with open(PROVENANCE_PATH, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(doc, fh, ensure_ascii=False, indent=2)
    return doc


def _load_font(size: int):
    for name in ("arial.ttf", "DejaVuSans.ttf", "segoeui.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def build_contact_sheet(jobs: List[Dict[str, str]]) -> str:
    """Build production/qa/evidence/art-tierA2-companions-contact.png showing all 8 insect icons + 8 beast family portraits."""
    font_title = _load_font(24)
    font_sec = _load_font(18)
    font_lbl = _load_font(13)
    font_sub = _load_font(11)

    bg_sheet = (24, 17, 13)       # deep rosewood
    col_card = (42, 29, 21)       # carved wood card
    col_border = (138, 109, 59)   # antique brass
    col_tile = (30, 34, 39)       # #1E2227 dark tile bg
    col_bone = (232, 217, 181)    # bone text
    col_muted = (182, 164, 134)

    pad = 24
    gap = 14
    cols = 4

    insects = [j for j in jobs if j["kind"] == "insect"]
    families = [j for j in jobs if j["kind"] == "family"]

    ins_cell_w, ins_cell_h = 240, 198
    fam_cell_w, fam_cell_h = 240, 320

    sheet_w = pad * 2 + cols * ins_cell_w + (cols - 1) * gap
    hdr_h = 62
    sec1_h = 36 + 2 * ins_cell_h + gap
    sec2_h = 36 + 2 * fam_cell_h + gap
    sheet_h = pad + hdr_h + sec1_h + 24 + sec2_h + pad

    sheet = Image.new("RGB", (sheet_w, sheet_h), bg_sheet)
    draw = ImageDraw.Draw(sheet)

    draw.text((pad, pad), "Tier A2 Companion Art QC — 8 Spirit Insect Icons + 8 Wild Spirit Beast Family Portraits", fill=col_bone, font=font_title)
    draw.text((pad, pad + 32), "Model: gpt-image-2  |  Quality: low  |  Insects: 128x128 PNG (+ 48px UI tile)  |  Beasts: 1024x1536 WebP (+ 48px top-crop thumb)", fill=col_muted, font=font_lbl)

    # Section 1: Spirit Insects
    y = pad + hdr_h
    draw.text((pad, y + 4), "1. Spirit Insect Species Icons (8) — assets/icons/insects/<species_id>.png", fill=col_bone, font=font_sec)
    draw.line((pad, y + 29, sheet_w - pad, y + 29), fill=col_border, width=1)
    y += 36

    for idx, job in enumerate(insects):
        r, c = divmod(idx, cols)
        cx = pad + c * (ins_cell_w + gap)
        cy = y + r * (ins_cell_h + gap)
        draw.rounded_rectangle((cx, cy, cx + ins_cell_w - 1, cy + ins_cell_h - 1), radius=6, fill=col_card, outline=col_border, width=1)
        draw.text((cx + 10, cy + 8), f"{job['id']}  [{job['element']}]", fill=col_bone, font=font_lbl)
        draw.text((cx + 10, cy + 25), f"{job['name']} ({job['name_vi']})", fill=col_muted, font=font_sub)

        if os.path.exists(job["game_path"]):
            im = Image.open(job["game_path"]).convert("RGB")
            # 128px preview
            t1x, t1y = cx + 12, cy + 48
            draw.rectangle((t1x - 2, t1y - 2, t1x + 129, t1y + 129), fill=col_tile, outline=col_border, width=1)
            sheet.paste(im.resize((128, 128), Image.LANCZOS), (t1x, t1y))
            draw.text((t1x + 42, t1y + 132), "128px", fill=col_muted, font=font_sub)

            # 48px actual UI tile preview
            t2x, t2y = cx + 162, cy + 48
            draw.rectangle((t2x - 2, t2y - 2, t2x + 49, t2y + 49), fill=col_tile, outline=col_border, width=1)
            sheet.paste(im.resize((48, 48), Image.LANCZOS), (t2x, t2y))
            draw.text((t2x + 8, t2y + 53), "48px", fill=col_muted, font=font_sub)

            # 40px roster preview
            t3x, t3y = cx + 166, cy + 122
            draw.rectangle((t3x - 2, t3y - 2, t3x + 41, t3y + 41), fill=col_tile, outline=col_border, width=1)
            sheet.paste(im.resize((40, 40), Image.LANCZOS), (t3x, t3y))
            draw.text((t3x + 4, t3y + 44), "40px", fill=col_muted, font=font_sub)
        else:
            draw.text((cx + 16, cy + 90), "MISSING", fill=(229, 56, 79), font=font_lbl)

    # Section 2: Wild Spirit Beast Families
    y += 2 * ins_cell_h + gap + 24
    draw.text((pad, y + 4), "2. Wild Spirit Beast Family Portraits (8) — assets/portraits/beasts/family_<family_id>.webp", fill=col_bone, font=font_sec)
    draw.line((pad, y + 29, sheet_w - pad, y + 29), fill=col_border, width=1)
    y += 36

    for idx, job in enumerate(families):
        r, c = divmod(idx, cols)
        cx = pad + c * (fam_cell_w + gap)
        cy = y + r * (fam_cell_h + gap)
        draw.rounded_rectangle((cx, cy, cx + fam_cell_w - 1, cy + fam_cell_h - 1), radius=6, fill=col_card, outline=col_border, width=1)
        draw.text((cx + 10, cy + 8), f"family_{job['id']}  [{job['element']}]", fill=col_bone, font=font_lbl)
        draw.text((cx + 10, cy + 25), f"{job['name']} ({job['name_vi']})", fill=col_muted, font=font_sub)

        if os.path.exists(job["game_path"]):
            im = Image.open(job["game_path"]).convert("RGB")
            # Vertical 160x240 portrait preview (2:3 aspect)
            px, py = cx + 10, cy + 48
            draw.rectangle((px - 2, py - 2, px + 161, py + 241), fill=col_tile, outline=col_border, width=1)
            sheet.paste(im.resize((160, 240), Image.LANCZOS), (px, py))
            draw.text((px + 42, py + 244), "1024x1536", fill=col_muted, font=font_sub)

            # Top-anchored 48x48 square crop (exact BeastsWindow roster crop!)
            w0, h0 = im.size
            sq = im.crop((0, 0, w0, w0)).resize((48, 48), Image.LANCZOS)
            tx, ty = cx + 180, cy + 48
            draw.rectangle((tx - 2, ty - 2, tx + 49, ty + 49), fill=col_tile, outline=col_border, width=1)
            sheet.paste(sq, (tx, ty))
            draw.text((tx + 2, ty + 54), "48px top", fill=col_muted, font=font_sub)

            # 50x62 detail aspect (112x140 = 0.80 aspect top-crop)
            crop_h = int(round(w0 / (112.0 / 140.0)))
            det = im.crop((0, 0, w0, min(h0, crop_h))).resize((48, 60), Image.LANCZOS)
            dx, dy = cx + 180, cy + 128
            draw.rectangle((dx - 2, dy - 2, dx + 49, dy + 61), fill=col_tile, outline=col_border, width=1)
            sheet.paste(det, (dx, dy))
            draw.text((dx - 2, dy + 66), "112x140", fill=col_muted, font=font_sub)
        else:
            draw.text((cx + 16, cy + 120), "MISSING", fill=(229, 56, 79), font=font_lbl)

    os.makedirs(os.path.dirname(QC_PATH), exist_ok=True)
    sheet.save(QC_PATH, "PNG")
    return QC_PATH


def parse_args(argv: List[str]) -> argparse.Namespace:
    ap = argparse.ArgumentParser(description="Tier A2 Companion Art Pipeline (8 Spirit Insects + 8 Wild Beast Families).")
    ap.add_argument("--only", default="", help="Comma-separated job keys (e.g. insect:han_tam,family:wolf_hound) or raw ids.")
    ap.add_argument("--force", action="store_true", help="Repaint selected keys even if master PNG exists.")
    ap.add_argument("--dry", action="store_true", help="Validate specs and print estimated cost without calling OpenAI.")
    ap.add_argument("--install-only", action="store_true", help="Skip OpenAI API calls; install + provenance + QC sheet.")
    ap.add_argument("--qc-only", action="store_true", help="Only rebuild contact sheet and provenance.")
    ap.add_argument("--jobs", type=int, default=6, help="ThreadPoolExecutor concurrency (default 6).")
    return ap.parse_args(argv)


def main(argv: List[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    verify_against_data()
    jobs = all_jobs()

    if args.qc_only:
        qc = build_contact_sheet(jobs)
        prov = write_provenance(jobs)
        print(f"QC sheet: {qc}")
        print(f"Provenance: {PROVENANCE_PATH} | summary={prov['summary']}")
        return 0

    by_key = {j["job_key"]: j for j in jobs}
    by_id = {j["id"]: j for j in jobs}
    if args.only.strip():
        selected = []
        for raw_k in [k.strip() for k in args.only.split(",") if k.strip()]:
            if raw_k in by_key:
                selected.append(by_key[raw_k])
            elif raw_k in by_id:
                selected.append(by_id[raw_k])
            else:
                raise SystemExit(f"Unknown key in --only: {raw_k}")
    else:
        selected = jobs

    todo = [j for j in selected if args.force or not os.path.exists(j["raw_path"])]
    est_usd = sum(EST_PER_INSECT if j["kind"] == "insect" else EST_PER_FAMILY for j in todo)
    print(f"Tier A2: {len(selected)} selected, {len(todo)} to paint (model={MODEL}, quality={QUALITY}, workers={args.jobs}, est=${est_usd:.3f})")

    if args.dry:
        for j in selected:
            st = "PAINT" if j in todo else "SKIP"
            print(f"  [{st:5s}] {j['job_key']:24s} ({j['size']}) -> {j['res_path']}  [{len(j['prompt'].split())}w]")
        return 0

    if not args.install_only and todo:
        t0 = time.time()
        failures = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
            futs = {ex.submit(paint_one, j, args.force): j["job_key"] for j in todo}
            done = 0
            for fut in concurrent.futures.as_completed(futs):
                k = futs[fut]
                done += 1
                try:
                    _, msg = fut.result()
                    print(f"[{done:02d}/{len(todo):02d}] {k}: {msg}", flush=True)
                except Exception as exc:
                    print(f"[{done:02d}/{len(todo):02d}] {k}: ERROR {exc}", flush=True)
                    failures.append((k, str(exc)))
        elapsed = time.time() - t0
        run_in = sum(c["text_in_tokens"] for c in _run_calls)
        run_out = sum(c["image_out_tokens"] for c in _run_calls)
        run_usd = sum(c["usd"] for c in _run_calls)
        print(f"Paint done in {elapsed:.1f}s | calls={len(_run_calls)} | tokens(in={run_in}, out={run_out}) | run_usd=${run_usd:.5f} | failures={len(failures)}", flush=True)
        if failures:
            return 1

    reports = install_all(jobs)
    qc = build_contact_sheet(jobs)
    prov = write_provenance(jobs)
    print(f"Installed {len(reports)} assets (8 insects + 8 beast families).")
    print(f"QC sheet: {qc}")
    print(f"Provenance: {PROVENANCE_PATH}")
    print(f"Cumulative summary: {json.dumps(prov['summary'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
