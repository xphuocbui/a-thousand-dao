"""Scan live game data and existing assets on disk to emit batch manifests for
Antigravity `image-generator` sprite-sheet production (zero external image APIs).

Emits under tools/asset-pipeline/google_sub/manifests/:
  - traits_missing.json       (3x3 batches by trait group)
  - sects_missing.json        (2x2 batches of great_seat + minor_seat/sect_hall)
  - ui_missing.json           (map bubbles + high-frequency unmapped combat effects)
  - techniques_missing.json   (3x3 batches grouped by element & tech_kind)
  - arts_missing.json         (3x3 batches grouped by element / damage hue)
  - named_items_missing.json  (3x3 batches grouped by family / base)
  - summary.json              (counts and batch index)

Also generates 2x2 labelled reference collages for every sect batch under:
  tools/asset-pipeline/google_sub/refs/sects/collage_<batch_id>.png

Usage (repo root):
  python -I tools/asset-pipeline/google_sub/manifest_missing.py [--no-collages]
"""
from __future__ import annotations

import argparse
import collections
import json
import os
import re
import sys
from typing import Any

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MANIFEST_DIR = os.path.join(HERE, "manifests")
REF_SECT_DIR = os.path.join(HERE, "refs", "sects")
DATA_DIR = os.path.join(ROOT, "assets", "data")

# ---------------------------------------------------------------------------
# Palette & Style Constants (matching gen_traits.py, gen_ai.py, gen_item_icons.py)
# ---------------------------------------------------------------------------

FIELD_COLOR = {
    "teal": "a warm deep teal",
    "oxblood": "a deep oxblood red",
    "slate": "a muted slate blue",
}

TRAIT_GROUP_RIM = {
    "personality": "an aged bronze rim with fine engraving",
    "callings": "a carved green jade rim",
    "fate": "a gilded gold rim with tiny cloud scrolls",
    "gained": "a dark forged iron rim with rivets",
    "talent": "a bright gilded gold rim with crisp star-point notches",
    "upbringing": "a warm burnished copper rim with bamboo-knot engraving",
    "path": "a silver-inlaid obsidian rim with fine cloud-scroll filigree",
    "lifestyle": "a polished pale brass rim with lattice fretwork",
    "health": "a weathered dark pewter rim with cracked patina",
    "coping": "a blackened wrought-iron rim with twisted cord relief",
}

# Exact required order for talent batch 1 (3x3)
TALENT_BATCH1_ORDER = [
    "comely",
    "frail_frame",
    "homely",
    "keen_soul",
    "lucky",
    "quick_minded",
    "restless_heart",
    "slow_witted",
    "steady_heart",
]

# Hand-crafted (polarity, visual subject) for every missing v2 trait (80 total)
TRAIT_VISUALS: dict[str, tuple[str, str]] = {
    # talent (12)
    "quick_minded": ("teal", "a bright white spark flashing inside an open lotus crown"),
    "slow_witted": ("oxblood", "a heavy dull grey cloud veiling a dim lantern"),
    "sturdy_frame": ("teal", "a gleaming jade-white spine and broad ribcage pillar"),
    "frail_frame": ("oxblood", "a thin cracked porcelain reed bending in the wind"),
    "keen_soul": ("teal", "a luminous pale-blue spirit eye radiating sharp rays"),
    "thin_soul": ("oxblood", "a faint wisp of smoke flickering inside a cracked lantern"),
    "comely": ("teal", "a blooming crimson-and-gold peony framed by a crescent moon"),
    "homely": ("oxblood", "a weathered clay mask split by a jagged shadow line"),
    "lucky": ("teal", "a leaping golden koi arcing through an auspicious cloud ring"),
    "unlucky": ("oxblood", "a shattered black jade coin beneath a falling dark star"),
    "steady_heart": ("teal", "an unmoving golden heart resting atop a still lotus"),
    "restless_heart": ("oxblood", "a cracked heart trembling amidst jagged red lightning"),
    # upbringing (12)
    "sect_raised": ("slate", "a tiered mountain sect gate rising above morning mist"),
    "clan_heir": ("teal", "an ornate carved jade clan seal draped in a crimson tassel"),
    "mortal_noble": ("slate", "a lacquered official hat beside a bronze court tablet"),
    "scholar_family": ("teal", "a bamboo scroll unrolled beside an upright calligraphy brush"),
    "street_orphan": ("slate", "a chipped clay begging bowl beside a rusted coin on cobblestones"),
    "village_born": ("slate", "a tied sheaf of golden rice stalks and a wooden sickle"),
    "merchant_child": ("slate", "a wooden abacus crossed over a string of brass cash coins"),
    "temple_raised": ("teal", "a bronze temple bell beneath a curling ribbon of incense smoke"),
    "wild_raised": ("slate", "a wolf paw print beside an antlered bough in pine needles"),
    "war_orphan": ("oxblood", "a tattered war banner spear planted beside a broken wheel"),
    "servant_born": ("slate", "a worn bamboo broom leaning against a lacquered tray"),
    "hermit_taught": ("teal", "a lone gnarled pine leaning over a cliffside thatched hut"),
    # path (24)
    "sword_heart": ("teal", "a radiant straight jian sword piercing cleanly through a glowing heart"),
    "pill_fed": ("oxblood", "a spilled porcelain gourd pouring too many glowing crimson pills"),
    "perfect_foundation": ("teal", "a flawless nine-tier crystal lotus pedestal glowing bright"),
    "flawed_foundation": ("oxblood", "a stone foundation pillar split by a glowing fissure"),
    "body_tempered": ("teal", "a forged bronze forearm radiating metallic golden qi"),
    "formation_mind": ("teal", "a luminous octagonal bagua array of interlocking golden lines"),
    "beast_bonded": ("teal", "a cultivator palm touching a glowing spirit tiger paw"),
    "frost_veined": ("slate", "pale cyan frost crystals branching like meridians across a hand"),
    "fire_tempered": ("slate", "a swirling vermilion flame tempering a glowing ember heart"),
    "thunder_struck": ("slate", "a jagged violet lightning bolt branching across a dark torso"),
    "poison_proof": ("teal", "a jade chalice with green venom turning into clear pure droplets"),
    "deviation_survivor": ("slate", "a cracked yin-yang whirl stitched back together with gold light"),
    "heart_demon_victor": ("teal", "a shining lotus blade cleaving a shadowy horned demon mask"),
    "long_seclusion": ("slate", "a sealed stone cave door draped with cobwebs and glowing moss"),
    "dual_cultivator": ("teal", "twin spiralling streams of gold and azure qi entwined as a lotus"),
    "demonic_path": ("oxblood", "a black skull chalice wreathed in crimson-violet blood mist"),
    "buddhist_path": ("teal", "a golden prayer bead mala encircling a radiant lotus palm"),
    "tribulation_survivor": ("teal", "a triumphant silhouette standing unbroken under a parting thunderbolt"),
    "bloodline_awakened": ("teal", "a glowing crimson drop of blood unfurling into a golden dragon wing"),
    "reborn_soul": ("slate", "two overlapping spirit faces emerging from a spinning wheel of rebirth"),
    "pure_root_devotee": ("teal", "a single crystalline elemental core shining with undivided purity"),
    "array_bound": ("slate", "a glowing compass array tethered by golden chains to a stone stake"),
    "pill_master_tongue": ("teal", "a glowing golden elixir drop balanced on a silver tasting spoon"),
    "forge_scarred": ("slate", "a calloused blacksmith hand gripping glowing forge tongs and sparks"),
    # lifestyle (14)
    "tea_master": ("teal", "a clay teapot pouring a slender steaming arc into a jade teacup"),
    "poet": ("teal", "a plum blossom branch resting across a verse scroll and ink brush"),
    "calligrapher": ("teal", "an ink-tipped wolf-hair brush sweeping a bold luminous stroke"),
    "qin_player": ("teal", "a sleek seven-string guqin zither with floating golden ripples"),
    "go_player": ("slate", "black and white weiqi stones poised on a crossed wooden grid"),
    "collector": ("slate", "an open lacquer curio box overflowing with jade relics and scrolls"),
    "gambler": ("oxblood", "three carved ivory dice tumbling inside a wooden shaker cup"),
    "hunter": ("slate", "a drawn recurve bow with a fletched arrow aimed at a beast track"),
    "gardener": ("teal", "a flowering spirit herb sprouting from cupped soil with morning dew"),
    "drinker": ("oxblood", "a tilted clay wine jug splashing golden spirit liquor into a cup"),
    "chronicler": ("teal", "a bound bamboo-slip chronicle beside an open inkstone and seal"),
    "duel_seeker": ("slate", "two crossed jian swords clashing in a crisp shower of white sparks"),
    "teacher_at_heart": ("teal", "a bright oil lamp lighting a smaller candle beside an open manual"),
    "pilgrim": ("slate", "a traveller's bamboo hat and walking staff topped with a brass ring"),
    # health (10)
    "old_wound": ("oxblood", "a stitched jagged scar pulsing faintly beneath a linen wrap"),
    "cracked_dantian": ("oxblood", "a shattered lower-belly elixir orb leaking pale blue qi wisps"),
    "meridian_scar": ("oxblood", "a glowing golden qi channel knotted and severed by dark scars"),
    "lingering_poison": ("oxblood", "sickly green venom veins creeping up a pale withered leaf"),
    "cold_toxin": ("oxblood", "jagged pale-blue frost needles piercing a chilled dark heart"),
    "fire_poison": ("oxblood", "scorched blackened cracks oozing angry orange ember smoke"),
    "soul_wound": ("oxblood", "a pale-blue spirit flame torn in half with fading fragments"),
    "maimed": ("oxblood", "a shattered steel gauntlet resting beside a severed sword hilt"),
    "blind": ("slate", "a folded white silk blindfold with a faint silver third-eye glow above"),
    "waning_years": ("oxblood", "a nearly spent hourglass with its last grains falling beside a dying candle"),
    # coping (8)
    "drowns_in_wine": ("oxblood", "an overturned wine jar flooding a shadowed cup in crimson reflections"),
    "buried_in_seclusion": ("slate", "a heavy stone door bolted shut behind tall silent shadows"),
    "rage_flares": ("oxblood", "a clenched fist erupting in sudden jagged tongues of scarlet flame"),
    "obsessive_training": ("slate", "a blood-stained training dummy scored with dozens of frantic cuts"),
    "cold_detachment": ("slate", "a frozen mirror-still face carved from pale translucent ice"),
    "vengeance_vow": ("oxblood", "a blood-red silk oath ribbon knotted tightly around a dagger blade"),
    "faith_found": ("teal", "clasped hands holding a warm glowing incense stick before a lotus"),
    "hoarding": ("oxblood", "a tightly locked iron-bound chest clutching spilled spirit stones"),
}

# Negative-stat keywords used as fallback polarity inference if a new trait appears
NEG_STATS = {"qi_deviation_pct", "breakthrough_fail_pct", "pill_toxicity_pct"}

# Map bubble icons (6 total)
MAP_BUBBLES = [
    {
        "id": "bubble_abode",
        "key": "bubble_abode",
        "name": "Cave Abode",
        "subject": "a tranquil cliffside cultivation cave doorway framed by a curved tiled eave and a warm hanging spirit lantern",
        "accent": "warm cinnabar roof and golden lantern glow",
        "target": "assets/icons/ui/bubble_abode.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "bubble_market",
        "key": "bubble_market",
        "name": "Market",
        "subject": "a gleaming ancient gold cash coin with a crisp square centre hole tied with a red silk ribbon",
        "accent": "polished gold and cinnabar silk",
        "target": "assets/icons/ui/bubble_market.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "bubble_sect",
        "key": "bubble_sect",
        "name": "Sect",
        "subject": "a stately multi-tiered Chinese mountain sect pagoda silhouette crowned with curved eaves and a spirit spire",
        "accent": "gilded bronze and jade-tinted roofs",
        "target": "assets/icons/ui/bubble_sect.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "bubble_work",
        "key": "bubble_work",
        "name": "Work / Commissions",
        "subject": "an unrolled ivory mission scroll pinned by a glowing vermilion wax seal beside a calligraphy brush",
        "accent": "ivory parchment and cinnabar seal",
        "target": "assets/icons/ui/bubble_work.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "bubble_people",
        "key": "bubble_people",
        "name": "People",
        "subject": "two classic Chinese cultivator silhouettes facing one another in cupped-fist greeting",
        "accent": "warm ivory silhouettes with soft gold rim light",
        "target": "assets/icons/ui/bubble_people.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "bubble_explore",
        "key": "bubble_explore",
        "name": "Explore",
        "subject": "a jagged misty spirit-mountain peak with a glowing brass compass needle rising before it",
        "accent": "jade mist and gilded brass needle",
        "target": "assets/icons/ui/bubble_explore.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "prov_pop",
        "key": "prov_pop",
        "name": "Province Population",
        "subject": "a cozy cluster of traditional tiled village houses with warm lantern windows and curling chimney smoke",
        "accent": "slate roofs and warm lantern gold",
        "target": "assets/icons/ui/prov_pop.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "prov_dev",
        "key": "prov_dev",
        "name": "Province Development",
        "subject": "a grand tiered stone terrace and staircase ascending to a golden hilltop pavilion",
        "accent": "carved pale stone and gilded eaves",
        "target": "assets/icons/ui/prov_dev.png",
        "output_mode": "rgba_circle_128",
    },
    {
        "id": "prov_access",
        "key": "prov_access",
        "name": "Province Access / Roads",
        "subject": "a graceful arched stone bridge spanning a winding river valley road",
        "accent": "warm carved sandstone and golden road light",
        "target": "assets/icons/ui/prov_access.png",
        "output_mode": "rgba_circle_128",
    },
]

# Hue table aligned with gen_ai.py Palette v2
HUE_MAP: dict[str, tuple[str, str]] = {
    "fire": ("flame orange", "#FF7A1A"),
    "hoa": ("flame orange", "#FF7A1A"),
    "water": ("sapphire blue", "#2A50E0"),
    "thuy": ("sapphire blue", "#2A50E0"),
    "wood": ("qing blue-green", "#22B07A"),
    "moc": ("qing blue-green", "#22B07A"),
    "metal": ("silver white", "#DCE3EC"),
    "kim": ("silver white", "#DCE3EC"),
    "sword": ("silver white", "#DCE3EC"),
    "earth": ("ochre brown", "#B47A40"),
    "tho": ("ochre brown", "#B47A40"),
    "ice": ("frost white-cyan", "#C8F8FF"),
    "cold": ("frost white-cyan", "#C8F8FF"),
    "bang": ("frost white-cyan", "#C8F8FF"),
    "thunder": ("electric violet", "#B060FF"),
    "lightning": ("electric violet", "#B060FF"),
    "loi": ("electric violet", "#B060FF"),
    "wind": ("pale mint", "#B5F5E0"),
    "phong": ("pale mint", "#B5F5E0"),
    "soul": ("lavender", "#B49CFF"),
    "am": ("dark violet", "#8A3AB8"),
    "dark": ("dark violet", "#8A3AB8"),
    "force": ("rose", "#E58FB5"),
    "chaos": ("magenta", "#C02CA8"),
    "hon_don": ("magenta", "#C02CA8"),
    "phys": ("bone white", "#BFB39A"),
    "body": ("crimson bronze", "#C62839"),
    "heal": ("emerald jade", "#3FD078"),
    "light": ("pale radiant white-gold", "#FFFBE0"),
    "multi": ("iridescent five-colour gold", "#FFD24A"),
    "none": ("antique gold and bone", "#C9A25A"),
}

ELEMENT_WORDS = {
    "kim": "metal sword light and gleaming gold-silver steel",
    "moc": "jade vines, spirit leaves and living emerald qi",
    "thuy": "flowing sapphire tides, mist and moonlit water",
    "hoa": "blazing vermilion flames, embers and solar heat",
    "tho": "heavy ochre stone, mountain strata and earthen seals",
    "bang": "crystalline frost, rime icicles and glacial mist",
    "loi": "crackling electric violet lightning and storm clouds",
    "phong": "swirling pale-mint gales and swift wind ribbons",
    "am": "deep dark-violet shadow wisps and silent spirit mist",
    "hon_don": "swirling magenta chaos eddies and fractured void energy",
    "body": "forged bronze flesh, glowing bones and crimson body qi",
    "multi": "circling five-element light streams in golden harmony",
    "none": "pure golden-white spirit qi and ancient ink aura",
}

TIER_BINDING = {
    0: "plain yellow cloth-bound",
    1: "dark lacquered",
    2: "carved jade-bound",
    3: "gilded gold-ornamented",
    4: "celestial imperial gold-and-jade",
}

# Artifact base descriptions (default fallback form & material archetype per base)
ARTIFACT_BASES = {
    "phi_kiem": "a slender flying sword (phi kiếm) hovering point-down with a trail of spirit light",
    "an": "a square carved jade seal with a mythical beast knob",
    "chuong": "a cast bronze temple bell with incised cloud-scroll bands and a beast-handle loop",
    "ho_lo": "a lacquered calabash gourd bottle tied with silk cord",
    "thuan": "a round battle shield embossed with a tortoise-shell pattern",
    "giap": "a lamellar armour vest of interlocking scales",
    "phien": "a folding silk fan painted with ink mountains",
    "cham": "three slender spirit needles fanned out",
    "ky": "a small triangular formation banner on a dark pole",
    "phu": "a broad battle axe with a cloud-shaped blade",
    "tien_tieu": "a fan of throwing coin darts strung on a cord",
    "cam": "a seven-string guqin zither of dark polished wood",
    "mao": "a long serpent-bladed spear",
    "co": "a lacquered war drum with a taut hide face",
    "kinh": "a round bronze spirit mirror with a luminous face",
    "huong_lo": "a three-legged bronze incense burner with curling smoke",
    "dang": "a spirit lantern lamp glowing with a core flame",
    "lac_thiet": "a heavy forged iron chain flail",
    "loi_truong": "a thunder staff crackling with spirit arcs",
    "nhan": "a storage ring set with a luminous gem",
    "ngoc_boi": "a carved jade waist pendant on a silk tassel",
    "dao_bao": "a folded Daoist robe embroidered with cloud scrolls",
}

ARTIFACT_BASE_ARCHETYPE = {
    "dao_bao": "garment",
    "giap": "garment",
    "phi_kiem": "blade_weapon",
    "mao": "blade_weapon",
    "phu": "blade_weapon",
    "lac_thiet": "blade_weapon",
    "loi_truong": "blade_weapon",
    "thuan": "blade_weapon",
    "ho_lo": "vessel_tool",
    "huong_lo": "vessel_tool",
    "dang": "vessel_tool",
    "chuong": "vessel_tool",
    "co": "vessel_tool",
    "kinh": "vessel_tool",
    "an": "seal_ornament",
    "ngoc_boi": "seal_ornament",
    "nhan": "seal_ornament",
    "tien_tieu": "seal_ornament",
    "cham": "seal_ornament",
    "ky": "scroll_music",
    "phien": "scroll_music",
    "cam": "scroll_music",
}

# Title-driven physical form & archetype overrides (word-set / phrase matched before ARTIFACT_BASES)
# Tuple: (allowed_bases_or_None, required_words_tuple, forbidden_words_tuple, phrase_or_word_matches, form_desc, archetype)
_NAMED_ITEM_FORM_RULES: list[tuple[tuple[str, ...] | None, tuple[str, ...], tuple[str, ...], tuple[str, ...], str, str]] = [
    (None, (), (), ("umbrella",), "a traditional oiled-paper and spotted-bamboo folding umbrella with lacquered ribs", "scroll_music"),
    (("cam",), (), (), ("panpipes", "shao"), "an antique set of graduated bamboo-and-jade panpipes bound with silk cord", "scroll_music"),
    (("cam",), (), (), ("flute", "whistle", "pipe"), "a slender carved spirit flute with lacquered finger-holes and a braided silk tassel", "scroll_music"),
    (("cham",), (), (), ("brush",), "a fine traditional calligraphy brush with carved handle and luminous ink-tipped bristles", "vessel_tool"),
    (None, (), (), ("shuttle",), "a sleek boat-shaped weaver's shuttle carved from dense spirit-wood with inlaid metal tips", "vessel_tool"),
    (None, (), (), ("shears", "scissors"), "antique forged bronze candle-wick shears with ornate looped handles", "vessel_tool"),
    (None, (), ("elbow", "rainbow"), ("bow",), "a recurve xianxia horn-and-sinew war bow strung with taut spirit cord", "scroll_music"),
    (None, (), (), ("hook", "hooks"), "a curved crescent-tipped Chinese hook-sword (shuang gou) with ringed guard", "blade_weapon"),
    (("ky",), (), (), ("painting", "scroll"), "a partially unrolled hanging silk scroll painting fitted with carved jade roller rods", "scroll_music"),
    (("ky",), (), (), ("sail",), "a weathered folded junk-boat ribbed canvas sail bound with dark rigging cord", "scroll_music"),
    (None, (), (), ("anchor",), "a heavy forged iron-and-bronze river-ship anchor wrapped with braided hemp rope", "vessel_tool"),
    (None, (), (), ("punt-pole", "punt"), "a long iron-shod bamboo river punt-pole with cord-wrapped grip", "blade_weapon"),
    (None, (), (), ("harpoon",), "a barbed iron-and-bone sea-hunter's harpoon with coiled line", "blade_weapon"),
    (None, (), (), ("spear", "lance", "halberd"), "a long spirit-forged war spear with crimson horsehair tassel beneath a leaf-shaped blade", "blade_weapon"),
    (None, (), (), ("sabre", "saber"), "a curved broad-backed Chinese dao sabre with ringed pommel and sculpted guard", "blade_weapon"),
    (None, (), (), ("hammer",), "a heavy forged blacksmith's war-and-forge hammer with cord-wrapped hardwood haft", "blade_weapon"),
    (None, (), (), ("inkstone",), "a carved dark slate scholar's inkstone with recessed ink well and sculpted rim", "seal_ornament"),
    (("an",), (), (), ("weight",), "a solid cast-bronze balance weight with pierced top loop and bevelled facets", "seal_ornament"),
    (None, (), (), ("abacus",), "an antique hardwood-and-brass Chinese abacus with polished dark counting beads", "vessel_tool"),
    (None, (), (), ("whisk",), "a Daoist horsetail spirit whisk (phất trần) with a carved wood-and-jade handle", "scroll_music"),
    (None, (), (), ("tongs",), "heavy hinged blacksmith's iron forge tongs with glowing heat-tinted jaws", "vessel_tool"),
    (("lac_thiet",), (), (), ("brand",), "a long-handled forged iron branding rod with a glowing heated geometric head", "vessel_tool"),
    (None, (), (), ("rain-chain",), "a cascading vertical bronze rain-chain of linked lotus cups", "vessel_tool"),
    (None, (), (), ("drumstick",), "a turned hardwood war drumstick with a bound leather-and-bronze striking head", "vessel_tool"),
    (None, (), (), ("thimble",), "an antique engraved bronze-and-jade artisan's sewing thimble", "seal_ornament"),
    (None, (), (), ("knuckle",), "a heavy forged iron-and-bronze martial knuckle ring", "seal_ornament"),
    (None, (), (), ("scabbard",), "an ornate lacquered sword scabbard with metal chape and suspension rings", "blade_weapon"),
    (("thuan",), (), (), ("shell",), "a heavy ridged sea-beast carapace buckler shell reinforced with bronze rivets", "vessel_tool"),
    (("thuan",), (), (), ("lid",), "a heavy iron-bound circular carved hardwood shield-lid with central ring grip", "vessel_tool"),
    (("thuan",), (), (), ("bark",), "a thick gnarled ancient tree-bark buckler bound with hammered bronze straps", "vessel_tool"),
    (None, (), (), ("crucible",), "a thick heat-darkened refractory alchemy-and-forge crucible brimming with molten glow", "vessel_tool"),
    (("huong_lo",), (), (), ("ember",), "a blackened bronze ember-brazier cradling an undying white-hot coal core", "vessel_tool"),
    (None, (), (), ("candle",), "a tall chased-silver ceremonial candle set in a dark holder with a radiant core flame", "vessel_tool"),
    (None, (), (), ("fang",), "a curved ivory great-beast fang mounted in chased metal as a hanging amulet", "seal_ornament"),
    (None, (), (), ("lock",), "an antique horizontal Chinese brass padlock with sliding bolt and incised scrollwork", "seal_ornament"),
    (None, (), (), ("key",), "an ornate antique bronze-and-silver archive key with cloud-scrolled bow", "seal_ornament"),
    (None, (), (), ("beads", "bead"), "a coiled strand of polished spirit prayer beads (mala) finished with a silk tassel", "seal_ornament"),
    (None, (), (), ("pearl",), "a luminous polished spirit pearl cradled in delicate clawed metal prongs", "seal_ornament"),
    (None, (), (), ("knot",), "an intricate traditional braided silk-and-hemp auspicious knot talisman", "seal_ornament"),
    (None, (), (), ("tally",), "a split-halves antique cast-bronze and jade command tally tablet", "seal_ornament"),
    (("ngoc_boi", "mao"), (), (), ("touchstone", "plumb", "stone"), "a dense dark polished spirit stone pendant suspended from a braided cord", "seal_ornament"),
    (("ngoc_boi",), (), (), ("feather",), "a single iridescent spirit bird feather mounted in an antique bronze clasp", "seal_ornament"),
    (("ngoc_boi",), (), (), ("heart",), "a carved heartwood-and-jade relic core suspended on a braided silk cord", "seal_ornament"),
    (None, (), (), ("vase",), "a slender glazed porcelain-and-bronze spirit vase with flared neck", "vessel_tool"),
    (None, (), (), ("cup",), "a delicate carved wine-and-spirit chalice cup with ringed foot", "vessel_tool"),
    (None, (), (), ("cask",), "a banded hardwood spirit-wine cask bound with riveted bronze hoops", "vessel_tool"),
    (None, (), (), ("vessel",), "a lidded carved jade-and-bronze ceremonial spirit vessel", "vessel_tool"),
    (None, (), (), ("pot",), "a rounded antique clay-and-glaze spirit teapot with curved spout and handle", "vessel_tool"),
    (None, (), (), ("apron",), "a heavy oiled-leather blacksmith furnace apron with riveted brass buckles", "garment"),
    (None, (), (), ("oilskin",), "a weathered dark oiled-canvas river coat with stitched seams and horn toggles", "garment"),
    (None, ("straw", "cape"), (), (), "a layered woven dry-straw rain cape (tơi lá) with braided neck cord", "garment"),
    (None, (), (), ("cape",), "a heavy draped hooded traveller's rain cape with forged clasp", "garment"),
    (None, (), (), ("veil",), "a sheer layered silk spirit veil with fine weighted hem trim", "garment"),
    (None, (), (), ("sash",), "a coiled brocade waist sash with embroidered ends and a carved jade clasp", "garment"),
    (None, (), (), ("cloth",), "a neatly folded square of antique woven spirit cloth with stitched border", "garment"),
    (None, (), (), ("habit",), "an austere folded monastic abbey robe with wide sleeves and braided cord belt", "garment"),
    (None, (), (), ("pelt", "hide", "leather"), "a rugged stitched beast-hide and fur martial jerkin with bronze studwork", "garment"),
    (None, (), (), ("felt",), "a thick layered felted-wool frontier watch-coat with dark frog closures", "garment"),
    (None, (), (), ("coat", "jacket"), "a structured padded martial overcoat with armoured collar and corded fastenings", "garment"),
    (("giap",), (), (), ("robe",), "a draped armoured martial Daoist robe with wide reinforced sleeves and belted sash", "garment"),
    (None, (), (), ("plate",), "a sculpted breastplate cuirass of forged metal plates and dark leather straps", "blade_weapon"),
    (("tien_tieu",), (), (), ("copper",), "an antique cast-copper square-holed cash coin strung on a dark braided cord", "seal_ornament"),
]

ITEM_ARCHETYPE_CRAFT: dict[str, dict[int, str]] = {
    "garment": {
        1: "plain rough undyed hemp and coarse stitching",
        2: "practical worn cloth or dark leather with simple stitching",
        3: "finely dyed sect silk and clean stitching with a modest silver clasp",
        4: "masterwork embroidered brocade with gold-thread cloud trim and inlaid jade clasp",
        5: "sovereign imperial celestial silk brocade with intricate gold-thread dragon/phoenix embroidery and glowing jade-and-gold fittings",
        6: "immortal ethereal celestial silk woven with luminous heavenly threads",
    },
    "blade_weapon": {
        1: "plain utilitarian dark iron and unadorned matte wrap",
        2: "honest weathered steel with a simple cord-wrapped grip",
        3: "refined pattern-welded steel with clean silver guard and neat cord",
        4: "masterwork chased gold-and-jade guard, finely grooved steel, and sculpted pommel",
        5: "apex sovereign spirit-forged crystalline steel with dragon-carved gilded guard and inlaid luminous core gem",
        6: "immortal divine weapon forged of radiant celestial alloy",
    },
    "vessel_tool": {
        1: "plain matte clay or unadorned dark iron with worn patina",
        2: "honest patinated bronze or plain lacquer with simple bands",
        3: "refined lacquered wood or polished bronze with neat silver trim",
        4: "masterwork chased gold bands, inlaid celadon-jade accents, and sculpted relief handles",
        5: "sovereign imperial gilded bronze-and-jade cloisonné with intricate mythic relief and a glowing spirit core",
        6: "immortal ethereal celestial jade-and-gold vessel",
    },
    "seal_ornament": {
        1: "plain carved river stone or coarse wood with raw facets",
        2: "modest honed jade or aged bronze with minimal bevels",
        3: "refined translucent nephrite or burnished silver with clean filigree",
        4: "masterwork chased gold bezel, fine carved spirit-jade cresting, and crisp detail",
        5: "apex imperial mutton-fat jade and gilded gold filigree with sculpted mythic finial and glowing inner core",
        6: "immortal celestial crystal-jade divine talisman",
    },
    "scroll_music": {
        1: "plain unbleached cloth or raw split bamboo with coarse twine",
        2: "modest lacquered bamboo or plain hardwood with simple cord",
        3: "refined polished hardwood or dyed silk with clean silver fittings",
        4: "masterwork gilded mountings, jade or mother-of-pearl inlays, and fine carved motif",
        5: "sovereign imperial craft with carved celestial-jade mountings and intricate gilded cresting",
        6: "immortal ethereal celestial silk and jade treasure",
    },
}

ITEM_RARITY_ENERGY_CLAUSE: dict[int, str] = {
    1: "zero magical aura",
    2: "only a faint localized hint of {aura}",
    3: "a steady focused glow of {aura}",
    4: "strong surging wispy streams of {aura}",
    5: "an overwhelming radiant vortex of {aura} with bright bloom and drifting spirit motes",
    6: "a transcendent celestial halo of {aura} illuminating the surrounding darkness",
}

_ITEM_COLOR_ACCENTS: list[tuple[tuple[str, ...], str, str | None]] = [
    (("scorched", "charred", "ash"), "showing charred soot-blackened scorched edges", None),
    (("crimson", "vermilion", "red", "scarlet", "hồng"), "accented with rich vermilion-red hues", "blazing vermilion-red sword light and ember wisps"),
    (("frost", "snow", "ice", "glacier", "sương"), "rimmed with pale crystalline frost and silver sheen", None),
    (("blue", "azure", "sapphire", "indigo"), "tinted in deep cobalt-azure hues", None),
    (("moss", "pine", "bamboo", "emerald", "jade", "green", "locust", "wutong", "mulberry", "willow"), "accented with deep moss-jade and aged natural wood tones", None),
    (("coal", "soot", "black", "iron", "quenched"), "finished in soot-dark blackened iron and charcoal tones", None),
    (("silver", "white", "ivory", "pearl", "moon"), "highlighted in lustrous pale silver-ivory tones", None),
    (("gold", "amber", "copper", "brass", "bronze"), "gleaming with warm aged gold-and-bronze highlights", None),
    (("purple", "violet", "tử", "thunder", "lightning"), "laced with deep electric-violet highlights", None),
]

_ITEM_MOTIF_CLUES: list[tuple[str, str]] = [
    ("dragon", "coiling dragon"),
    ("phoenix", "phoenix"),
    ("luan", "luan bird"),
    ("crane", "lone crane"),
    ("swallow", "darting swallow"),
    ("geese", "migrating geese"),
    ("goose", "wild goose"),
    ("wolf", "wolf"),
    ("tiger", "tiger"),
    ("lynx", "lynx"),
    ("whale", "leviathan"),
    ("toad", "spirit toad"),
    ("plum", "plum blossom"),
    ("peach", "peach blossom"),
    ("apricot", "apricot blossom"),
    ("lotus", "lotus"),
    ("cloud", "scrolling cloud"),
    ("wave", "crested wave"),
    ("mountain", "mountain peak"),
    ("star", "constellation star"),
    ("sun", "solar"),
    ("moon", "crescent moon"),
]


def _item_title_accents(title: str, iid: str) -> tuple[str, str | None]:
    """Return a concise visual color/motif accent clause and optional aura override from an item's title."""
    combined = f"{title.lower()} {iid.lower().replace('-', ' ')}"
    word_set = set(re.findall(r"[a-zA-ZÀ-ỹ]+", combined))

    color_clause = ""
    aura_override: str | None = None
    for keys, desc, ov_aura in _ITEM_COLOR_ACCENTS:
        if any(k in word_set for k in keys):
            color_clause = desc
            if ov_aura and iid == "hd-phi-hong":
                aura_override = ov_aura
            break

    motif_clause = ""
    for kw, label in _ITEM_MOTIF_CLUES:
        if kw in word_set:
            motif_clause = f"featuring a subtle {label} motif"
            break

    parts = [p for p in (color_clause, motif_clause) if p]
    return (", ".join(parts), aura_override)


def _named_item_subject(rec: dict[str, Any], rarity: int) -> str:
    """Build a faithfully object-matched, rarity-scaled visual subject for a named artifact."""
    iid = str(rec["id"])
    base = str(rec.get("base", ""))
    family = str(rec.get("family", "general") or "general")
    title = english_title(str(rec.get("name", iid)))
    combined = f"{title.lower()} {iid.lower().replace('-', ' ')}"
    word_set = set(re.findall(r"[a-zA-ZÀ-ỹ]+", combined))

    form_desc = ARTIFACT_BASES.get(base, "a cultivation artifact")
    archetype = ARTIFACT_BASE_ARCHETYPE.get(base, "vessel_tool")
    for allowed_bases, req_words, forbid_words, any_words, f_desc, f_arch in _NAMED_ITEM_FORM_RULES:
        if allowed_bases is not None and base not in allowed_bases:
            continue
        if forbid_words and any(fw in word_set for fw in forbid_words):
            continue
        if req_words and not all(rw in word_set for rw in req_words):
            continue
        if any_words:
            matched = False
            for aw in any_words:
                if "-" in aw:
                    if aw in f"{title.lower()} {iid.lower()}":
                        matched = True
                        break
                elif aw in word_set:
                    matched = True
                    break
            if not matched:
                continue
        form_desc = f_desc
        archetype = f_arch
        break

    accent_part, aura_override = _item_title_accents(title, iid)
    aura = aura_override or FAMILY_AURA.get(family, "a refined warm golden aura")
    craft_desc = ITEM_ARCHETYPE_CRAFT.get(archetype, ITEM_ARCHETYPE_CRAFT["vessel_tool"]).get(
        rarity, ITEM_ARCHETYPE_CRAFT["vessel_tool"][3]
    )
    energy_desc = ITEM_RARITY_ENERGY_CLAUSE.get(rarity, ITEM_RARITY_ENERGY_CLAUSE[3]).format(aura=aura)
    tier_noun = ITEM_RARITY_TIER_NOUN[rarity]

    mid = f"{form_desc}, {accent_part}" if accent_part else form_desc
    return f"{tier_noun} '{title}': {mid}, {craft_desc}, with {energy_desc}"

FAMILY_AURA = {
    "metal": "sharp gleaming silver-gold metal light",
    "body": "forged bronze and crimson body-qi aura",
    "force-chaos": "swirling magenta chaos-force wisps",
    "soul-song-seal": "ethereal lavender soul light and faint sound ripples",
    "water": "flowing deep sapphire water mist",
    "wood": "living jade-green leaves and emerald vines",
    "fire": "blazing vermilion flames and sparks",
    "thunder": "crackling electric violet lightning",
    "earth": "heavy ochre stone dust and golden earth glow",
    "general": "a refined warm golden aura",
    "wind": "swift pale-mint wind streaks",
    "blade": "keen cold sword light",
    "ice": "pale cyan frost crystals and cold mist",
}

# Canonical 6-rank rarity ladder (assets/data/items_rarity.json, item-database.md Formulas A)
RARITY_NAMES: dict[int, tuple[str, str]] = {
    1: ("Phàm", "Mortal"),
    2: ("Hạ", "Low"),
    3: ("Trung", "Middle"),
    4: ("Thượng", "High"),
    5: ("Cực", "Peak"),
    6: ("Thánh", "Sacred"),
}

ARTIFACT_GRADE_NAMES: dict[int, str] = {
    0: "Phàm phẩm",
    1: "Hạ phẩm",
    2: "Trung phẩm",
    3: "Thượng phẩm",
    4: "Cực phẩm",
}

TECH_TIER_NAMES: dict[int, str] = {
    0: "Hoàng giai",
    1: "Huyền giai",
    2: "Địa giai",
    3: "Thiên giai",
}

ITEM_RARITY_TIER_NOUN: dict[int, str] = {
    1: "humble mortal-grade artifact",
    2: "modest low-grade artifact",
    3: "refined middle-grade spirit artifact",
    4: "masterwork high-grade spirit treasure",
    5: "supreme peak-grade ancient relic",
    6: "transcendent sacred-grade immortal relic",
}

ITEM_RARITY_SUBJECT_CLAUSE: dict[int, str] = {
    1: "plain utilitarian craft with worn matte surfaces and zero magical aura",
    2: "modest practical craftsmanship with minimal simple trim and only a faint localized hint of {aura}",
    3: "refined sect-tier craftsmanship with clean silver or pale-jade inlays and a steady focused glow of {aura}",
    4: "masterwork elder-tier treasure with chased gold filigree, spirit-jade inlays, sculpted cresting, and strong surging streams of {aura}",
    5: "awe-inspiring apex sovereign relic with intricate imperial gilded filigree, a luminous spirit-crystal core, grand mythic relief work, and an overwhelming radiant vortex of {aura}",
    6: "transcendent immortal-realm divine relic of ethereal celestial jade and gold, radiating a sublime sovereign halo of {aura}",
}

TECH_TIER_VISUAL_TONE: dict[int, tuple[str, str]] = {
    0: ("humble novice", "with only a thin localized wisp of"),
    1: ("sect-tier", "with a clear steady aura of"),
    2: ("masterwork elder-tier", "with strong surging currents of"),
    3: ("supreme apex celestial", "unleashing an overwhelming blazing vortex of"),
}

ALIGNMENT_COLORS = {
    "chính đạo": ("#3D7A6E", "warm jade-teal"),
    "trung lập": ("#9E824C", "aged brass ochre"),
    "ma đạo": ("#8C2D42", "deep crimson-plum"),
    "tà đạo": ("#6E3A78", "shadowy purple"),
}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def load_json(path: str) -> Any:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_json(path: str, data: Any) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def slugify(text: str) -> str:
    s = text.lower().strip()
    s = re.sub(r"[^a-z0-9]+", "_", s)
    return s.strip("_")


def chunk(items: list[Any], size: int) -> list[list[Any]]:
    return [items[i : i + size] for i in range(0, len(items), size)]


def pos_label(slot: int, cols: int) -> str:
    r, c = divmod(slot, cols)
    if cols == 2:
        return ["TL", "TR", "BL", "BR"][slot] if slot < 4 else f"R{r + 1}C{c + 1}"
    return f"R{r + 1}C{c + 1}"


def clean_rule_phrase(rule: str, max_len: int = 140) -> str:
    """Turn a mechanical rule string into a concise visual-hint phrase."""
    if not rule:
        return ""
    # Take first sentence
    first = re.split(r"(?<=[.!?;])\s+", rule.strip())[0]
    first = re.sub(r"\([^)]*\)", "", first)
    first = re.sub(r"\s+", " ", first).strip(" ;.,")
    if len(first) > max_len:
        first = first[: max_len - 1].rsplit(" ", 1)[0] + "…"
    return first


def english_title(name: str) -> str:
    return name.split(" (")[0].strip()


# ---------------------------------------------------------------------------
# 1. TRAITS
# ---------------------------------------------------------------------------

def infer_trait_polarity(group: str, rec: dict[str, Any]) -> str:
    tid = str(rec["id"])
    if tid in TRAIT_VISUALS:
        return TRAIT_VISUALS[tid][0]
    if group == "talent":
        return "teal" if int(rec.get("direction", 1)) >= 0 else "oxblood"
    if group == "health":
        return "oxblood"
    score = 0.0
    for key in ("boon", "rows", "cost"):
        for m in rec.get(key, []) or []:
            stat = str(m.get("stat", ""))
            val = float(m.get("value", 0.0))
            score += (-val if stat in NEG_STATS else val)
    if score > 0.5:
        return "teal"
    if score < -0.5:
        return "oxblood"
    return "slate"


def build_traits_manifest() -> dict[str, Any]:
    data = load_json(os.path.join(DATA_DIR, "traits.json"))
    traits_dir = os.path.join(ROOT, "assets", "icons", "traits")
    existing = {
        os.path.splitext(f)[0]
        for f in os.listdir(traits_dir)
        if f.endswith(".png")
    } if os.path.isdir(traits_dir) else set()

    ordered_groups = [
        "talent", "upbringing", "path", "lifestyle", "health", "coping",
        "personality", "callings", "fate", "gained",
    ]
    batches: list[dict[str, Any]] = []
    by_group_counts: dict[str, int] = {}
    total_missing = 0

    for group in ordered_groups:
        recs = data.get(group, [])
        if not isinstance(recs, list):
            continue
        missing = [r for r in recs if isinstance(r, dict) and str(r.get("id", "")) not in existing]
        if not missing:
            continue

        if group == "talent":
            by_id = {str(r["id"]): r for r in missing}
            ordered = [by_id[tid] for tid in TALENT_BATCH1_ORDER if tid in by_id]
            ordered += [by_id[tid] for tid in sorted(by_id) if tid not in TALENT_BATCH1_ORDER]
            missing = ordered

        by_group_counts[group] = len(missing)
        total_missing += len(missing)

        for bi, grp_chunk in enumerate(chunk(missing, 9), start=1):
            batch_id = f"traits_{group}_{bi:02d}"
            items_out = []
            for slot, r in enumerate(grp_chunk):
                tid = str(r["id"])
                pol = infer_trait_polarity(group, r)
                subj = TRAIT_VISUALS.get(tid, (pol, f"a symbolic xianxia emblem for {r.get('name', tid)}"))[1]
                items_out.append({
                    "slot": slot,
                    "pos": pos_label(slot, 3),
                    "id": tid,
                    "key": tid,
                    "group": group,
                    "name": str(r.get("name", tid)),
                    "name_vi": str(r.get("name_vi", "")),
                    "meaning": str(r.get("meaning", "")),
                    "polarity": pol,
                    "field_color": FIELD_COLOR[pol],
                    "rim_style": TRAIT_GROUP_RIM[group],
                    "subject": subj,
                    "target": f"assets/icons/traits/{tid}.png",
                    "output_mode": "rgba_circle_128",
                })
            batches.append({
                "batch_id": batch_id,
                "category": "traits",
                "group": group,
                "rim_style": TRAIT_GROUP_RIM[group],
                "grid": [3, 3],
                "count": len(items_out),
                "sheet_path": f"tools/asset-pipeline/google_sub/sheets/traits/{batch_id}.png",
                "items": items_out,
            })

    return {
        "schema_version": 1,
        "category": "traits",
        "existing_count": len(existing),
        "missing_count": total_missing,
        "by_group": by_group_counts,
        "batch_count": len(batches),
        "style_note": (
            "3x3 grid of round painted trait medallions on plain pure black background, "
            "seen flat straight-on, matching gen_traits.py grammar. No text, letters, numbers, or outer borders."
        ),
        "batches": batches,
    }


# ---------------------------------------------------------------------------
# 2. SECTS + 2x2 REFERENCE COLLAGES
# ---------------------------------------------------------------------------

def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for rel in (
        "assets/fonts/literata/literata_vf.ttf",
        "assets/fonts/cormorant_garamond/cormorant_garamond_vf.ttf",
    ):
        fp = os.path.join(ROOT, rel)
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def make_sect_collage(batch: dict[str, Any]) -> str:
    os.makedirs(REF_SECT_DIR, exist_ok=True)
    batch_id = batch["batch_id"]
    out_path = os.path.join(REF_SECT_DIR, f"collage_{batch_id}.png")

    img_w, img_h = 768, 432
    bar_h = 38
    cell_w, cell_h = img_w, img_h + bar_h
    gap = 8
    W = cell_w * 2 + gap
    H = cell_h * 2 + gap

    canvas = Image.new("RGB", (W, H), (14, 11, 9))
    draw = ImageDraw.Draw(canvas)
    font_tag = _load_font(18)
    font_lbl = _load_font(17)

    tags = ["TL", "TR", "BL", "BR"]
    items = batch["items"]

    for slot in range(4):
        row, col = divmod(slot, 2)
        ox = col * (cell_w + gap)
        oy = row * (cell_h + gap)
        # Header bar
        draw.rectangle([ox, oy, ox + cell_w - 1, oy + bar_h - 1], fill=(28, 20, 15))
        # Tag pill
        draw.rectangle([ox + 6, oy + 5, ox + 48, oy + bar_h - 6], fill=(198, 156, 76))
        draw.text((ox + 14, oy + 8), tags[slot], fill=(20, 14, 10), font=font_tag)

        if slot < len(items):
            it = items[slot]
            label = f"#{it['id']} {it['name']}  [{it['kind']} · {it['sect_name']}]"
            draw.text((ox + 58, oy + 9), label, fill=(242, 232, 206), font=font_lbl)
            src = os.path.join(ROOT, it["painting"])
            if os.path.exists(src):
                im = Image.open(src).convert("RGB").resize((img_w, img_h), Image.LANCZOS)
                canvas.paste(im, (ox, oy + bar_h))
            else:
                draw.rectangle([ox, oy + bar_h, ox + img_w - 1, oy + cell_h - 1], fill=(45, 25, 25))
                draw.text((ox + 20, oy + bar_h + 20), "MISSING PAINTING", fill=(255, 160, 160), font=font_tag)
        else:
            draw.text((ox + 58, oy + 9), "EMPTY SLOT — LEAVE FLAT CHROMA GREEN (#00FF00)", fill=(150, 140, 120), font=font_lbl)
            draw.rectangle([ox, oy + bar_h, ox + img_w - 1, oy + cell_h - 1], fill=(22, 34, 22))

    canvas.save(out_path, optimize=True)
    return f"tools/asset-pipeline/google_sub/refs/sects/collage_{batch_id}.png"


def build_sects_manifest(write_collages: bool = True) -> dict[str, Any]:
    wc = load_json(os.path.join(DATA_DIR, "world_continent.json"))
    wpl = load_json(os.path.join(DATA_DIR, "world_place_lore.json")).get("places", {})
    hud = load_json(os.path.join(DATA_DIR, "ui_hud.json"))
    sect_colours = hud.get("greybox", {}).get("map_zoom", {}).get("sect_colours", {})

    great_map = {s["key"]: s for s in wc.get("great_sects", [])}
    minor_map = {s["key"]: s for s in wc.get("minor_sects", [])}

    out_dir = os.path.join(ROOT, "assets", "map", "symbols", "places")
    existing = {
        os.path.splitext(f)[0]
        for f in os.listdir(out_dir)
        if f.endswith(".png")
    } if os.path.isdir(out_dir) else set()

    sect_places = [
        p for p in wc.get("places", [])
        if p.get("kind") in ("great_seat", "minor_seat", "sect_hall")
    ]

    records = []
    for p in sect_places:
        pid = int(p["id"])
        if str(pid) in existing:
            continue
        holder = str(p.get("holder", ""))
        gs = great_map.get(holder)
        ms = minor_map.get(holder)
        sect_rec = gs or ms or {}
        sect_name = str(sect_rec.get("name", p.get("name", holder)))
        alignment = str(sect_rec.get("alignment", "chính đạo" if gs else "trung lập"))
        leans = list(sect_rec.get("leans", []))
        lore_entry = wpl.get(str(pid), {}) if isinstance(wpl, dict) else {}

        # Derive accent palette
        primary_hex = sect_colours.get(holder)
        if not primary_hex and ms and ms.get("lord") in sect_colours:
            primary_hex = sect_colours[ms["lord"]]
        align_hex, align_word = ALIGNMENT_COLORS.get(alignment, ("#9E824C", "aged brass"))
        lean_hues = [HUE_MAP.get(l, ("antique gold", "#C9A25A")) for l in leans]
        accent_palette = {
            "primary_hex": primary_hex or (lean_hues[0][1] if lean_hues else align_hex),
            "alignment_hex": align_hex,
            "alignment_tone": align_word,
            "lean_hues": [{"element": l, "name": h[0], "hex": h[1]} for l, h in zip(leans, lean_hues)],
            "silhouette_base": "#F2EBDC",
            "outline_ink": "#3B2618",
        }

        records.append({
            "id": pid,
            "key": str(pid),
            "name": str(p.get("name", "")),
            "kind": str(p.get("kind", "")),
            "holder": holder,
            "sect_name": sect_name,
            "sect_gloss": str(sect_rec.get("gloss", p.get("gloss", ""))),
            "alignment": alignment,
            "leans": leans,
            "craft": str(sect_rec.get("craft", "")),
            "biome": str(p.get("biome", "")),
            "painting": f"assets/art/places/{pid}.webp",
            "look": str(lore_entry.get("look", "")),
            "lore": str(lore_entry.get("lore", "")),
            "accent_palette": accent_palette,
            "target": f"assets/map/symbols/places/{pid}.png",
            "output_mode": "sect_silhouette_128",
        })

    great_seats = sorted([r for r in records if r["kind"] == "great_seat"], key=lambda r: r["id"])
    others = sorted(
        [r for r in records if r["kind"] in ("sect_hall", "minor_seat")],
        key=lambda r: (0 if r["kind"] == "sect_hall" else 1, r["holder"], r["id"]),
    )

    batches: list[dict[str, Any]] = []

    for bi, grp in enumerate(chunk(great_seats, 4), start=1):
        batch_id = f"great_seat_{bi:02d}"
        items_out = []
        for slot, r in enumerate(grp):
            item = dict(r)
            item["slot"] = slot
            item["pos"] = pos_label(slot, 2)
            items_out.append(item)
        b = {
            "batch_id": batch_id,
            "category": "sects",
            "tier": "great_seat",
            "grid": [2, 2],
            "count": len(items_out),
            "sheet_path": f"tools/asset-pipeline/google_sub/sheets/sects/{batch_id}.png",
            "ref_collage": f"tools/asset-pipeline/google_sub/refs/sects/collage_{batch_id}.png",
            "items": items_out,
        }
        if write_collages:
            b["ref_collage"] = make_sect_collage(b)
        batches.append(b)

    for bi, grp in enumerate(chunk(others, 4), start=1):
        batch_id = f"sects_{bi:02d}"
        items_out = []
        for slot, r in enumerate(grp):
            item = dict(r)
            item["slot"] = slot
            item["pos"] = pos_label(slot, 2)
            items_out.append(item)
        b = {
            "batch_id": batch_id,
            "category": "sects",
            "tier": "minor_and_hall",
            "grid": [2, 2],
            "count": len(items_out),
            "sheet_path": f"tools/asset-pipeline/google_sub/sheets/sects/{batch_id}.png",
            "ref_collage": f"tools/asset-pipeline/google_sub/refs/sects/collage_{batch_id}.png",
            "items": items_out,
        }
        if write_collages:
            b["ref_collage"] = make_sect_collage(b)
        batches.append(b)

    return {
        "schema_version": 1,
        "category": "sects",
        "existing_count": len(existing),
        "missing_count": len(records),
        "counts_by_kind": dict(collections.Counter(r["kind"] for r in records)),
        "batch_count": len(batches),
        "style_note": (
            "2x2 grid of Style G bold simplified architectural silhouettes on flat pure chroma green (#00FF00), "
            "warm off-white body (#F2EBDC) with dark brown outline (#3B2618), single subtle shade and tiny sect-accent "
            "roof/banner hint, derived from each quadrant's reference painting collage. No text, letters, or labels."
        ),
        "batches": batches,
    }


# ---------------------------------------------------------------------------
# 3. UI BUBBLES + HIGH-FREQUENCY COMBAT EFFECTS
# ---------------------------------------------------------------------------

def infer_effect_hue(name: str, rule: str) -> tuple[str, str, str]:
    txt = f"{name} {rule}".lower()
    checks = [
        ("fire", ("fire", "burn", "ember", "pyre", "hearth", "flame", "scorch", "ash", "furnace")),
        ("ice", ("ice", "frost", "rime", "cold", "freeze", "snow", "winter")),
        ("thunder", ("lightning", "thunder", "storm", "bolt", "spark", "static", "charge")),
        ("water", ("water", "tide", "wave", "pool", "lake", "river", "spring", "sea", "rain", "dew", "mist")),
        ("wood", ("wood", "pine", "root", "sap", "thorn", "leaf", "bloom", "garden", "vine", "herb", "poison", "venom", "rot")),
        ("metal", ("metal", "sword", "blade", "steel", "iron", "gold", "whetstone", "anvil", "forge", "armour", "armor")),
        ("earth", ("earth", "stone", "mountain", "rock", "strata", "quake", "ground", "wall", "bulwark")),
        ("wind", ("wind", "gale", "breeze", "feather", "swallow", "gust", "evade", "step", "swift")),
        ("soul", ("soul", "bell", "toll", "lamp", "seal", "song", "mind", "dream", "silence", "breath")),
        ("chaos", ("chaos", "curse", "fray", "ruin", "wither", "demonic", "grave", "shroud")),
        ("body", ("blood", "marrow", "flesh", "wound", "body", "lifespan", "fist", "bone")),
        ("light", ("daybreak", "sun", "light", "radiant", "dawn")),
        ("heal", ("heal", "mend", "restore", "pill", "alchem")),
    ]
    for hkey, words in checks:
        if any(w in txt for w in words):
            hn, hx = HUE_MAP[hkey]
            return hkey, hn, hx
    return "none", HUE_MAP["none"][0], HUE_MAP["none"][1]


def build_ui_manifest() -> dict[str, Any]:
    ui_dir = os.path.join(ROOT, "assets", "icons", "ui")
    status_dir = os.path.join(ROOT, "assets", "icons", "status")
    existing_ui = {os.path.splitext(f)[0] for f in os.listdir(ui_dir) if f.endswith(".png")} if os.path.isdir(ui_dir) else set()
    existing_status = {os.path.splitext(f)[0] for f in os.listdir(status_dir) if f.endswith(".png")} if os.path.isdir(status_dir) else set()

    # 3a. Map bubbles
    missing_bubbles = [b for b in MAP_BUBBLES if b["id"] not in existing_ui]
    bubble_batches = []
    if missing_bubbles:
        items_out = []
        for slot, b in enumerate(missing_bubbles):
            item = dict(b)
            item["slot"] = slot
            item["pos"] = pos_label(slot, 3)
            items_out.append(item)
        bubble_batches.append({
            "batch_id": "ui_bubbles_01",
            "category": "ui",
            "sub_category": "ui",
            "grid": [3, 3],
            "count": len(items_out),
            "sheet_path": "tools/asset-pipeline/google_sub/sheets/ui/ui_bubbles_01.png",
            "items": items_out,
        })

    # 3b. High-frequency missing combat effects
    ce = load_json(os.path.join(DATA_DIR, "combat_effects.json")).get("effects", {})
    hud = load_json(os.path.join(DATA_DIR, "ui_hud.json"))
    mapped_effects = set(hud.get("fight_screen", {}).get("effect_icons", {}).keys()) - {"_doc"}

    # Count references across all data files
    ref_counts: collections.Counter[str] = collections.Counter()
    for fname in os.listdir(DATA_DIR):
        if not fname.endswith(".json") or fname == "combat_effects.json":
            continue
        txt = open(os.path.join(DATA_DIR, fname), encoding="utf-8").read()
        for ename in ce:
            if ename in mapped_effects:
                continue
            c = txt.count(f'"{ename}"')
            if c:
                ref_counts[ename] += c

    # High-frequency / core effects: all non-world-depth (core "", "Đạo Đồ", "authored") + world-depth with refs >= 3
    selected_effects = []
    for ename, rec in ce.items():
        if ename in mapped_effects:
            continue
        key = "effect_" + slugify(ename)
        if key in existing_status:
            continue
        src = str(rec.get("source", ""))
        refs = int(ref_counts[ename])
        is_core = not src.startswith("world-depth")
        if is_core or refs >= 3:
            hkey, hname, hhex = infer_effect_hue(ename, str(rec.get("rule", "")))
            selected_effects.append({
                "id": ename,
                "key": key,
                "name": ename,
                "source": src or "core",
                "ref_count": refs,
                "hue_key": hkey,
                "hue_name": hname,
                "hue_hex": hhex,
                "rule": clean_rule_phrase(str(rec.get("rule", "")), 160),
                "subject": f"{ename}: bold glowing xianxia combat emblem illustrating {clean_rule_phrase(str(rec.get('rule', ename)), 110)}",
                "target": f"assets/icons/status/{key}.png",
                "output_mode": "rgb_square_128",
                "_sort_core": 0 if is_core else 1,
            })

    selected_effects.sort(key=lambda e: (-e["ref_count"], e["_sort_core"], e["hue_key"], e["name"]))
    for e in selected_effects:
        e.pop("_sort_core", None)

    effect_batches = []
    for bi, grp in enumerate(chunk(selected_effects, 9), start=1):
        batch_id = f"effects_{bi:02d}"
        items_out = []
        for slot, e in enumerate(grp):
            item = dict(e)
            item["slot"] = slot
            item["pos"] = pos_label(slot, 3)
            items_out.append(item)
        effect_batches.append({
            "batch_id": batch_id,
            "category": "effects",
            "sub_category": "effects",
            "grid": [3, 3],
            "count": len(items_out),
            "sheet_path": f"tools/asset-pipeline/google_sub/sheets/effects/{batch_id}.png",
            "items": items_out,
        })

    return {
        "schema_version": 1,
        "category": "ui",
        "bubbles_missing_count": len(missing_bubbles),
        "effects_total_in_data": len(ce),
        "effects_already_mapped": len(mapped_effects),
        "effects_missing_high_freq_count": len(selected_effects),
        "batch_count": len(bubble_batches) + len(effect_batches),
        "style_notes": {
            "ui": "3x2 grid of round brass-rimmed xianxia medallions on pure black background matching gen_ui_icons.py.",
            "effects": "3x3 grid of square glowing combat-effect icons on dark hue-tinted grounds matching gen_ai.py CHIP/STYLE grammar.",
        },
        "batches": bubble_batches + effect_batches,
    }


# ---------------------------------------------------------------------------
# 4. TECHNIQUES (items_cong_phap.json)
# ---------------------------------------------------------------------------

def _tech_element_bucket(t: dict[str, Any]) -> tuple[str, str]:
    kind = str(t.get("tech_kind", "main"))
    els = [str(e) for e in (t.get("names") or t.get("elements") or [])]
    if kind == "body":
        return "body", "body"
    if not els:
        return "none", "none"
    first = els[0]
    if first in ("kim", "moc", "thuy", "hoa", "tho"):
        return first, first
    if first in ("bang", "loi", "phong", "am", "hon_don"):
        return "variant", first
    return "multi", "multi"


def _tech_subject(t: dict[str, Any], primary_el: str) -> str:
    title = english_title(str(t.get("name", t["id"])))
    kind = str(t.get("tech_kind", "main"))
    tier = int(t.get("tier", 0))
    bind = TIER_BINDING.get(tier, "dark lacquered")
    tone, flow = TECH_TIER_VISUAL_TONE.get(tier, ("sect-tier", "with a clear steady aura of"))
    el_word = ELEMENT_WORDS.get(primary_el, ELEMENT_WORDS["none"])
    if kind == "body":
        return f"{title}, a {tone} body-refining cultivation manual: a resolute cultivator silhouette {flow} {el_word}"
    if kind == "secret":
        return f"{title}, a {tone} secret cultivation art manual: a {bind} scroll-manual {flow} {el_word}"
    return f"{title}, a {tone} cultivation scripture book seen at a three-quarter angle, {flow} {el_word}"


def build_techniques_manifest() -> dict[str, Any]:
    cp = load_json(os.path.join(DATA_DIR, "items_cong_phap.json"))
    tmps = cp.get("templates", [])
    tech_dir = os.path.join(ROOT, "assets", "icons", "techniques")
    existing = {f for f in os.listdir(tech_dir) if f.endswith(".png")} if os.path.isdir(tech_dir) else set()

    grouped: dict[tuple[str, str], list[dict[str, Any]]] = collections.defaultdict(list)
    total_missing = 0
    present = 0

    for t in tmps:
        raw_id = str(t.get("id", t.get("tech_id", "")))
        norm = raw_id.replace("-", "_").lower()
        key = f"tech_{norm}"
        fname = f"{key}.png"
        if fname in existing:
            present += 1
            continue
        total_missing += 1
        bucket, primary_el = _tech_element_bucket(t)
        kind = str(t.get("tech_kind", "main"))
        tier = int(t.get("tier", 0))
        rarity = max(1, min(6, tier + 2))
        rarity_vi, rarity_en = RARITY_NAMES[rarity]
        tier_name = TECH_TIER_NAMES.get(tier, f"Tier {tier}")
        hname, hhex = HUE_MAP.get(primary_el, HUE_MAP["none"])
        grouped[(bucket, kind)].append({
            "id": raw_id,
            "key": key,
            "name": str(t.get("name", raw_id)),
            "tech_kind": kind,
            "tier": tier,
            "tier_name": tier_name,
            "rarity": rarity,
            "rarity_name": rarity_vi,
            "rarity_en": rarity_en,
            "elements": list(t.get("names", t.get("elements", []))),
            "primary_element": primary_el,
            "hue_name": hname,
            "hue_hex": hhex,
            "subject": _tech_subject(t, primary_el),
            "target": f"assets/icons/techniques/{fname}",
            "output_mode": "rgb_square_128",
        })

    bucket_order = ["kim", "moc", "thuy", "hoa", "tho", "variant", "body", "none", "multi"]
    kind_order = ["main", "secret", "body"]

    batches: list[dict[str, Any]] = []
    group_counts: dict[str, int] = {}

    for bucket in bucket_order:
        for kind in kind_order:
            recs = grouped.get((bucket, kind), [])
            if not recs:
                continue
            recs.sort(key=lambda r: (r["primary_element"], -r["tier"], r["id"]))
            group_counts[f"{bucket}_{kind}"] = len(recs)
            for bi, grp in enumerate(chunk(recs, 9), start=1):
                batch_id = f"tech_{bucket}_{kind}_{bi:02d}"
                items_out = []
                for slot, r in enumerate(grp):
                    item = dict(r)
                    item["slot"] = slot
                    item["pos"] = pos_label(slot, 3)
                    items_out.append(item)
                batches.append({
                    "batch_id": batch_id,
                    "category": "techniques",
                    "element_group": bucket,
                    "tech_kind": kind,
                    "grid": [3, 3],
                    "count": len(items_out),
                    "sheet_path": f"tools/asset-pipeline/google_sub/sheets/techniques/{batch_id}.png",
                    "items": items_out,
                })

    return {
        "schema_version": 1,
        "category": "techniques",
        "total_templates": len(tmps),
        "existing_authored_count": present,
        "missing_count": total_missing,
        "by_group": group_counts,
        "batch_count": len(batches),
        "style_note": (
            "3x3 grid of square painted xianxia công pháp icons matching gen_tech_icons.py / gen_ai.py: "
            "rich monochrome element colour field darker toward corners, bold glowing focal subject readable at 48 px. "
            "No text, letters, numbers, borders, or frames."
        ),
        "batches": batches,
    }


# ---------------------------------------------------------------------------
# 5. ARTS (combat_library.json)
# ---------------------------------------------------------------------------

def _art_hue_key(aid: str, rec: dict[str, Any]) -> str:
    el = str(rec.get("element", "")).lower()
    if el in HUE_MAP:
        return el
    tags = [str(t).lower() for t in rec.get("tags", [])]
    for cand in ("fire", "water", "wood", "metal", "earth", "ice", "cold", "thunder", "lightning", "wind", "soul", "chaos", "force", "heal", "body", "sword", "physical"):
        if cand in tags:
            if cand == "cold":
                return "ice"
            if cand == "lightning":
                return "thunder"
            if cand == "physical":
                return "phys"
            if cand == "sword":
                return "metal"
            return cand
    return "phys"


_ART_HUE_ENERGY = {
    "wood": "blazing qing blue-green spirit energy, drifting emerald foliage motes, and billowing shadow-mist",
    "water": "crashing sapphire spirit-water surges, frothing white-blue spray, and swirling deep mist",
    "metal": "blinding razor-sharp white-silver blade arcs, incandescent sparks, and slicing light beams",
    "fire": "roaring flame-orange firestorms, white-hot embers, and rippling waves of scorched heat",
    "earth": "shattering ochre stone shards, booming subterranean shockwaves, and heavy glowing rock veins",
    "ice": "exploding frost white-cyan ice shards, freezing rime mist, and razor-sharp glacial glare",
    "thunder": "jagged blinding electric-violet lightning bolts, crackling ozone arcs, and dark storm clouds",
    "wind": "whipping pale-mint gale currents, swirling wind ribbons, and weightless rushing blur",
    "soul": "ethereal lavender-white spirit wisps, luminous phantom trails, and shimmering astral mist",
    "force": "concussive rose-gold kinetic shockwaves, shattering space ripples, and blinding impact core",
    "chaos": "searing magenta distortion fractures, writhing curse flames, and torn shadow-light",
    "body": "explosive crimson-bronze martial impact waves, glowing meridian heat, and cracked dark silhouettes",
    "heal": "warm radiant green-gold vitality streams, drifting luminous petals, and soft rising spirit mist",
    "phys": "stark bone-white kinetic motion blur, slashing impact arcs, and sharp sparks against deep shadow",
}

ART_SUBJECT_OVERRIDES = {
    "a-branch-in-spring": (
        "A slender dark blossoming spring twig whipping diagonally across the frame in a violent burst of blazing "
        "qing blue-green qi, glowing emerald pollen sparks and a tiny crimson-tipped seed streak piercing into "
        "billowing dark shadow-mist with luminous motion blur"
    ),
    "apricot-second-spring": (
        "Tight diagonal close-up of three slender glowing spirit needles plunging into swirling emerald mist over a "
        "dark shadowed silhouette, erupting into warm luminous streams of qing blue-green healing qi and drifting "
        "glowing apricot petals bathed in intense bloom and motion streaks; no magic circles, no runes"
    ),
    "dawn-flight": (
        "A sweeping diagonal surge of luminous billowing dawn spirit-clouds and mist bursting from a single dark "
        "flying cultivator silhouette's outstretched sleeve, blazing white-green light shafts and drifting energy "
        "motes filling the entire tight crop; no runes, no glyphs, no text"
    ),
}

_ART_ELEMENT_NOISE_WORDS = {
    "wood", "water", "fire", "metal", "earth", "ice", "cold", "wind", "thunder",
    "lightning", "soul", "chaos", "force", "body", "heal", "physical", "phys",
    "kim", "moc", "thuy", "hoa", "tho", "quick", "heavy", "cheap", "over_time",
    "artifact", "control", "cleanse", "companion", "curse", "burn", "blood",
    "still", "release", "stance", "formation", "over", "time", "elem",
}

_ART_HUE_FALLBACK = {
    "wood": "whipping dark emerald spirit-vines exploding diagonally through luminous mist and glowing spores",
    "water": "crashing sapphire spirit-water jets arcing diagonally out of churned dark depths",
    "metal": "razor-sharp diagonal flash of blinding metallic sparks slicing across deep dark mist",
    "fire": "erupting diagonal pillar of roaring incandescent embers and dark heat-distortion silhouettes",
    "earth": "rising diagonal wave of fractured dark monoliths glowing along deep earthen seams",
    "ice": "exploding diagonal shards of blinding frost crystal cutting through freezing mist",
    "thunder": "jagged violet lightning arcs snapping diagonally through dark billowing storm clouds",
    "wind": "whipping gale ribbons and torn mist currents streaking diagonally across darkness",
    "soul": "luminous astral wisps and phantom spirit ribbons surging diagonally through shadow",
    "force": "concussive rose-gold shockwave rings shattering diagonally across dark mist",
    "chaos": "writhing magenta distortion fractures tearing diagonally through billowing darkness",
    "body": "explosive crimson-bronze martial impact waves bursting from a braced dark silhouette",
    "heal": "rising streams of radiant emerald-gold vitality and glowing petals drifting diagonally through mist",
    "phys": "explosive diagonal shockwave arcs and flying bright sparks against a braced dark silhouette",
}

# Ordered from most specific physical objects/creatures/actions to broader weapon/verb families.
_ART_ACTION_RULES = [
    (("needle", "needles", "pin", "prick", "stitch"), "slender gleaming spirit needles slicing diagonally through luminous swirling qi vapor"),
    (("sword", "swords", "jian", "blade", "blades", "saber", "sabre"), "a sweeping dark sword silhouette unleashing a blinding crescent arc of blazing sword-qi and sparks"),
    (("axe", "axes", "chop", "cleaver", "pick"), "a heavy dark war-axe arcing downward mid-chop, splitting shadow in a cone of blinding impact light"),
    (("spear", "spears", "lance", "harpoon", "thrust"), "a sharp spearhead lunging straight forward in fierce foreshortening wrapped in spiralling luminous energy"),
    (("bow", "bows", "arrow", "arrows", "volley", "tiễn"), "glowing energy-tipped arrows streaking diagonally across billowing darkness with blazing comet trails"),
    (("staff", "rod", "cudgel", "punt"), "a sweeping dark quarterstaff arcing diagonally across the frame in a blazing kinetic shockwave"),
    (("coin", "coins", "copper", "price", "tax", "books", "debt", "abacus"), "spinning glowing bronze cash coins snapping diagonally through darkness in razor-bright metallic spark trails"),
    (("quicksilver", "mercury"), "splashing ribbons of blinding liquid-silver quicksilver whipping diagonally across deep shadow"),
    (("molten", "pour", "smelt", "quench", "casting", "crucible"), "a cascading diagonal torrent of white-hot molten metal crashing through billowing steam and incandescent sparks"),
    (("plumage", "feather", "feathers"), "a fanning diagonal cascade of incandescent luminous spirit feathers sweeping through swirling embers"),
    (("weigh", "balance", "scale", "scales", "judgement"), "suspended glowing bronze balance scales tipping violently in a slash of blinding luminous light"),
    (("plough", "furrow", "trench", "ridge"), "a heavy dark iron ploughshare ripping a glowing fissure diagonally through shattered dark earth and sparks"),
    (("wolf", "tiger", "dragon", "bear", "hound", "toad", "serpent", "snake", "whale", "koi", "beast", "horse"), "a fierce shadowy spirit-beast silhouette lunging diagonally through torn clouds of blazing elemental energy"),
    (("guardian", "statue", "ancestor", "warden", "gatekeeper"), "a towering luminous spirit-guardian silhouette unfurling through torn dark mist in intense backlit bloom"),
    (("bell", "bells", "chime", "chimes", "ring", "rings", "peal"), "a swinging dark bronze temple bell radiating concentric luminous shockwaves through mist"),
    (("lantern", "lanterns", "lamp", "lamps", "vigil", "beacon"), "a dark hanging spirit lantern blazing violently through fog with swirling embers and light shafts"),
    (("stele", "steles", "tablet", "monument"), "a towering carved dark stone stele crashing down through luminous cracks and dust-lit mist"),
    (("seal", "seals", "stamp", "imprint", "ledger"), "a heavy stone-and-jade seal descending mid-impact with blinding light erupting round its edges"),
    (("talisman", "talismans", "charm", "banner", "flag", "writ", "sheet", "sheets"), "a dark fluttering spirit-cloth talisman igniting mid-air into streaming ribbons of white-hot qi"),
    (("fan", "fans", "fanning", "screen"), "a dark folding fan snapped open mid-sweep, hurling a crescent torrent of luminous wind and sparks"),
    (("voice", "chorus", "hum", "echo", "chant", "zither", "qin", "lute", "string", "strings", "chord", "song", "songs", "flute", "drum", "drums", "shao", "tune", "tunes", "music", "pipes", "poem", "poems", "verse", "dirge", "cry"), "expanding concentric luminous soundwave ripples tearing through billowing dark mist"),
    (("bean", "beans", "seed", "seeds", "spore", "spores", "pollen"), "a volley of blazing incandescent energy darts and firefly-like sparks streaking diagonally through dark mist"),
    (("thread", "threads", "line", "lines", "cord", "silk", "reel", "bind", "snare", "wire", "chain", "anchor"), "taut razor-bright luminous spirit threads whipping across darkness to snare a shadowed form"),
    (("crane", "heron", "bird", "birds", "wing", "wings", "goose", "phoenix", "hawk", "eagle", "flight", "swallows"), "a sweeping dark spirit-bird silhouette diving diagonally through torn clouds of blazing elemental energy"),
    (("bamboo", "reed", "reeds", "willow", "culm"), "supple wind-bent dark bamboo stalks snapping back diagonally in luminous mist and stinging spray"),
    (("petal", "petals", "blossom", "plum", "lotus", "apricot", "flower", "flowers", "moss", "pine", "root", "roots", "bark", "branch", "leaf", "leaves", "mulberry", "shoot", "bramble", "thorn"), "wind-whipped dark botanical silhouettes torn through with blazing living light streaks and drifting luminous petals or spores"),
    (("vat", "indigo", "dye", "mordant", "steep", "rinse", "wash", "washings", "brook", "pool", "well", "cistern", "sluice", "ford"), "swirling luminous basin-ripples and splashing radiant liquid arcs erupting diagonally from dark water"),
    (("scroll", "ink", "brush", "stroke", "paper"), "a sweeping wet black ink-brush slash transforming mid-air into blinding luminous mist and flying droplets"),
    (("clock", "drip", "hour", "years", "year", "time"), "a suspended glowing spirit droplet radiating concentric luminous ripples across still dark mist"),
    (("oar", "oars", "ferry", "ferryman", "boat", "sail", "prow", "keel"), "sweeping dark wooden spirit oars cleaving luminous frothing spray diagonally across deep dark water"),
    (("cauldron", "furnace", "kiln", "censer", "hearth", "stove", "coal", "ember", "embers", "ash", "smoke", "fume", "burner", "heat"), "a billowing roar of incandescent glowing embers, smoke plumes, and swirling qi mist erupting from dark forge shapes"),
    (("gourd", "gourds", "draught", "brew", "brewing", "pill", "pills", "cup", "cups", "cask", "bucket", "broth", "vessel"), "a dark spirit vessel overflowing with luminous swirling medicinal mist and glowing light motes"),
    (("rain", "drizzle", "shower", "dew", "drop", "drops"), "slanting diagonal torrents of luminous glowing droplets tearing across dark billowing storm mist"),
    (("wave", "waves", "tide", "tides", "river", "flood", "surge", "ripples"), "a towering cresting wave silhouette roaring diagonally across darkness illuminated from deep within"),
    (("sky", "heaven", "bolt"), "a colossal jagged lightning bolt tearing diagonally downward through billowing dark storm clouds in blinding bloom"),
    (("millstone", "hammer", "anvil", "stone", "stones", "rock", "boulder", "crag", "mountain", "ore", "sand", "grit", "dust"), "massive jagged dark stone blocks exploding outward along glowing fissures of elemental force"),
    (("pillar", "column", "pole", "pivot", "yoke", "shoulder", "shoulders"), "an unmoving monolithic dark stone pillar and bracing martial silhouette cleaving a roaring luminous torrent"),
    (("watch", "gaze", "sight", "eye", "flaw", "mirror", "reflection"), "a piercing luminous beam of spirit-sight cutting diagonally across swirling nocturnal mist and dark water"),
    (("bridle", "rein", "reins", "grip", "grasp", "seize"), "taut blazing spirit-reins and a dark martial gauntlet clamping down in explosive sparks"),
    (("warm", "hands", "cupped", "shed", "belly", "breath", "exhale"), "dark cupped hands radiating soft rising luminous hearth-vapor and drifting warm sparks into darkness"),
    (("dipper", "handle", "wheel", "turn", "turns", "orbit", "star", "stars", "moon", "sun", "dawn", "dusk", "night"), "a sweeping luminous celestial arc of blazing starlight trails rotating diagonally across deep shadow"),
    (("mist", "haze", "fog", "cloud", "clouds", "gate", "snow", "frost", "hoarfrost"), "a cloaked silhouette vanishing diagonally into churning illuminated mist bursting with sharp light streaks"),
    (("file", "formation", "array", "rank", "wall", "bastion", "fortress"), "an interlocking diagonal phalanx of glowing qi-light shafts piercing dark billowing dust"),
    (("lid", "release", "burst", "shatter", "rupture", "vent", "nirvana"), "an explosive outward burst of blinding incandescent shards tearing through a cracked dark silhouette"),
    (("blood", "marrow", "vein"), "a violent diagonal slash of blazing crimson-lit vital sparks erupting against deep shadow"),
    (("cleave", "slash", "cut", "edge"), "a sweeping dark blade silhouette unleashing a blinding crescent arc of blazing qi and flying sparks"),
    (("palm", "palms", "strike", "strikes"), "an open-palm thrust silhouetted against an erupting cone of blinding shockwave light and flying sparks"),
    (("fist", "fists", "punch", "knuckle", "claw"), "a dark driving fist punching straight through shattered light rings and explosive motion streaks"),
    (("shield", "ward", "wards", "armour", "mantle", "guard", "cape", "robe"), "a curving barrier of luminous swirling energy deflecting a violent streak of sparks into darkness"),
    (("step", "steps", "stride", "foot", "pace", "pacing", "movement", "dash", "leap", "vault"), "a lunging martial silhouette dissolving diagonally into blazing afterimage trails and surging mist"),
]

_DRY_ART_CUE_RE = re.compile(
    r"(?i)(?:^(?:a|an|the|two|three|four|five)\s+(?:[a-z-]+\s+){0,3}(?:strike|strikes|blow|blows|cut|cuts|hit|hits|charm|verse|stance|field|wave|waves)$|"
    r"^(?:calls?|enters?|strikes?\s+with)\b|\b(?:field|red\s+beans?|beans?)\b)"
)

_BANNED_ART_TOKENS_RE = re.compile(
    r"(?i)(\bstack(?:s)?\b|\bdebuff(?:s)?\b|\bbuff(?:s)?\b|\bcooldown(?:s)?\b|linh\s*lực|\bpulse(?:s)?\b|"
    r"\bevade\b|\bdamage\b|\bhealth\b|\bhp\b|\baccuracy\b|\bresistance\b|\bstagnation\b|\bcomposed\b|"
    r"\bavoid\b|\btarget\b|\buncapped\b|\bfight\b|\bcharge(?:s)?\b|\bstance\b|\bsecond(?:s)?\b|"
    r"\bevery\b|\beach\b|\bwhile\b|\bwhen\b|\bif\b|\bonce\b|\bdelay(?:s|ed)?\b|\bcleanse(?:s|d)?\b|"
    r"\brestore(?:s|d)?\b|\bheal(?:s|ed|ing)?\b|\binflict(?:s|ed)?\b|\breduce(?:s|d)?\b|\braise(?:s|d)?\b|"
    r"\bgain(?:s|ed)?\b|\bgrant(?:s|ed)?\b|\bset(?:s)?\b|\blay(?:s)?\b|\benter(?:s|ed)?\b|\bdrain(?:s|ed)?\b|"
    r"\bpp\b|\bpercent\b|\btalisman(?:s)?\b|\bpoison\b|\bcurse(?:s|d)?\b|\boff\s+guard\b|"
    r"\bslowed\s+time\b|\bpassive\b|\bactive\b|\bfoe\b|\bholder\b|\bcounts?\s+as\b|\brequires?\b|"
    r"\bopen\s+only\b|\bbonus\b|\bstrength\b|\brepeat(?:s|ed)?\b|\bprior\b|\bcostly\b|\brewind\b|"
    r"\byour(?:self)?\b|\byou\b|\bcaster\b|\bart(?:s)?\b|\bhit(?:s)?\b|\bbuild(?:s)?\b|\bplays?\b|"
    r"\bspends?\b|\bheld\b|\bsustain(?:ed)?\b|\bmovement\b|\bnote(?:s)?\b|\bd\b|\d|%|…|\.\.\.)"
)


def _extract_art_visual_cue(rule: str) -> str:
    """Return a clean non-mechanical visual snippet from an art's rule, or ''."""
    s = re.sub(r"\([^)]*\)", " ", rule or "")
    s = re.sub(r"\s+", " ", s).strip()
    if not s:
        return ""
    if ":" in s:
        s = s.split(":", 1)[0].strip()
    s = re.split(r"[.!?;]", s)[0].strip()
    s = re.split(
        r",\s+(?:which|that|each|every|while|when|if|and|so|laying|dealing|granting|gaining|restoring|healing|"
        r"slowing|reducing|raising|cleansing|inflicting|pulling|pushing|stealing|draining)\b",
        s,
        maxsplit=1,
    )[0].strip()
    s = re.split(
        r"\s+that\s+(?:grants?|gains?|deals?|lays?|inflicts?|restores?|heals?|cleanses?|reduces?|raises?|"
        r"slows?|delays?|steals?|drains?|carries|repeats)\b",
        s,
        maxsplit=1,
    )[0].strip()
    s = re.sub(r"\s+for\s+\d+(?:\.\d+)?\s*s\b.*$", "", s, flags=re.I).strip(" ,.;:-")
    if not s or len(s) > 100 or len(s.split()) < 2:
        return ""
    if _BANNED_ART_TOKENS_RE.search(s) or _DRY_ART_CUE_RE.search(s):
        return ""
    return s


def _art_visual_subject(aid: str, rec: dict[str, Any], hkey: str) -> str:
    """Build a crisp painterly mid-moment visual subject for a combat art (zero stats/numbers)."""
    if aid in ART_SUBJECT_OVERRIDES:
        return ART_SUBJECT_OVERRIDES[aid]
    title = english_title(str(rec.get("name", aid)))
    title_words = set(re.findall(r"[a-zA-ZÀ-ỹ]+", f"{aid.lower()} {title.lower()}"))
    action_desc = ""
    for keys, desc in _ART_ACTION_RULES:
        if any(k in title_words for k in keys):
            action_desc = desc
            break

    if not action_desc:
        rule_raw = re.sub(r"\([^)]*\)", " ", str(rec.get("rule", "")))
        extra_tokens = re.findall(
            r"[a-zA-ZÀ-ỹ]+",
            " ".join([rule_raw.lower()] + [str(t).lower() for t in rec.get("tags", [])]),
        )
        rule_tag_words = {w for w in extra_tokens if w not in _ART_ELEMENT_NOISE_WORDS}
        for keys, desc in _ART_ACTION_RULES:
            if any(k in rule_tag_words for k in keys):
                action_desc = desc
                break

    if not action_desc:
        action_desc = _ART_HUE_FALLBACK.get(hkey, _ART_HUE_FALLBACK["phys"])

    cue = _extract_art_visual_cue(str(rec.get("rule", "")))
    energy = _ART_HUE_ENERGY.get(hkey, _ART_HUE_ENERGY["phys"])
    if cue:
        return f"{title}: {cue} — {action_desc}, charged with {energy}; no magic circles, no runes"
    return f"{title}: {action_desc}, surging diagonally with {energy}; no magic circles, no runes"


def _load_creative_briefs(filename: str) -> dict[str, dict[str, str]]:
    """Load bespoke creative briefs from creative_briefs/<filename> if present."""
    path = os.path.join(HERE, "creative_briefs", filename)
    if not os.path.isfile(path):
        return {}
    return json.loads(open(path, encoding="utf-8").read())


def build_arts_manifest() -> dict[str, Any]:
    cl = load_json(os.path.join(DATA_DIR, "combat_library.json"))
    arts = cl.get("arts", {})
    arts_cb = _load_creative_briefs("arts_creative.json")
    arts_dir = os.path.join(ROOT, "assets", "icons", "arts")
    existing = {
        f for f in os.listdir(arts_dir)
        if f.endswith(".png") and not f.endswith("@256.png")
    } if os.path.isdir(arts_dir) else set()

    grouped: dict[str, list[dict[str, Any]]] = collections.defaultdict(list)
    total_missing = 0
    present = 0

    for aid, rec in sorted(arts.items()):
        norm = aid.replace("-", "_").lower()
        key = f"art_{norm}"
        fname = f"{key}.png"
        if fname in existing:
            present += 1
            continue
        total_missing += 1
        hkey = _art_hue_key(aid, rec)
        hname, hhex = HUE_MAP.get(hkey, HUE_MAP["phys"])
        title = english_title(str(rec.get("name", aid)))
        rule_hint = clean_rule_phrase(str(rec.get("rule", "")), 130)
        cb = arts_cb.get(aid)
        subj = cb["subject"] if cb and cb.get("subject") else _art_visual_subject(aid, rec, hkey)
        entry: dict[str, Any] = {
            "id": aid,
            "key": key,
            "name": str(rec.get("name", aid)),
            "element": str(rec.get("element", "")),
            "kind": str(rec.get("kind", "")),
            "tags": list(rec.get("tags", [])),
            "hue_key": hkey,
            "hue_name": hname,
            "hue_hex": hhex,
            "rule": rule_hint,
            "subject": subj,
            "target": f"assets/icons/arts/{fname}",
            "target_256": f"assets/icons/arts/{key}@256.png",
            "output_mode": "rgb_art_128_256",
        }
        if cb:
            if cb.get("composition_type"):
                entry["composition_type"] = cb["composition_type"]
            if cb.get("framing"):
                entry["framing"] = cb["framing"]
            if cb.get("mood_lighting"):
                entry["mood_lighting"] = cb["mood_lighting"]
        grouped[hkey].append(entry)

    hue_order = ["wood", "water", "metal", "fire", "earth", "ice", "thunder", "wind", "soul", "force", "chaos", "body", "heal", "phys"]
    # Append any unexpected keys deterministically
    for k in sorted(grouped):
        if k not in hue_order:
            hue_order.append(k)

    batches: list[dict[str, Any]] = []
    by_hue: dict[str, int] = {}
    for hkey in hue_order:
        recs = grouped.get(hkey, [])
        if not recs:
            continue
        by_hue[hkey] = len(recs)
        for bi, grp in enumerate(chunk(recs, 9), start=1):
            batch_id = f"arts_{hkey}_{bi:02d}"
            items_out = []
            for slot, r in enumerate(grp):
                item = dict(r)
                item["slot"] = slot
                item["pos"] = pos_label(slot, 3)
                items_out.append(item)
            batches.append({
                "batch_id": batch_id,
                "category": "arts",
                "hue_key": hkey,
                "hue_name": HUE_MAP.get(hkey, HUE_MAP["phys"])[0],
                "hue_hex": HUE_MAP.get(hkey, HUE_MAP["phys"])[1],
                "grid": [3, 3],
                "count": len(items_out),
                "sheet_path": f"tools/asset-pipeline/google_sub/sheets/arts/{batch_id}.png",
                "items": items_out,
            })

    return {
        "schema_version": 1,
        "category": "arts",
        "total_arts": len(arts),
        "existing_count": present,
        "missing_count": total_missing,
        "by_hue": by_hue,
        "batch_count": len(batches),
        "style_note": (
            "3x3 grid of square painterly concept-art combat ability icons matching gen_ai.py STYLE: "
            "loose digital oil brushwork, soft atmospheric edges, heavy volumetric bloom over dark silhouettes, "
            "single-hue colour field darker at corners, diagonal crop readable at 48 px. Strictly NO cel shading, "
            "NO ink outlines, NO magic rune circles, NO text, NO letters, NO frames."
        ),
        "batches": batches,
    }


# ---------------------------------------------------------------------------
# 6. NAMED ITEMS (items_named.json)
# ---------------------------------------------------------------------------

def build_named_items_manifest() -> dict[str, Any]:
    nm = load_json(os.path.join(DATA_DIR, "items_named.json")).get("named", [])
    items_cb = _load_creative_briefs("named_items_creative.json")
    items_dir = os.path.join(ROOT, "assets", "icons", "items")
    existing = {f for f in os.listdir(items_dir) if f.endswith(".png")} if os.path.isdir(items_dir) else set()

    grouped: dict[str, list[dict[str, Any]]] = collections.defaultdict(list)
    total_missing = 0
    present = 0

    for t in nm:
        iid = str(t["id"])  # preserve exact id WITH hyphens!
        key = f"named_{iid}"
        fname = f"{key}.png"
        if fname in existing:
            present += 1
            continue
        total_missing += 1
        base = str(t.get("base", ""))
        family = str(t.get("family", "general") or "general")
        grade = int(t.get("grade", 0))
        rarity = max(1, min(6, grade + 1))
        rarity_vi, rarity_en = RARITY_NAMES[rarity]
        grade_name = ARTIFACT_GRADE_NAMES.get(grade, f"Grade {grade}")
        is_unique = bool(t.get("unique", False))
        title = english_title(str(t.get("name", iid)))
        cb = items_cb.get(iid)
        subj = cb["subject"] if cb and cb.get("subject") else _named_item_subject(t, rarity)
        entry: dict[str, Any] = {
            "id": iid,
            "key": key,
            "name": str(t.get("name", iid)),
            "base": base,
            "family": family,
            "element": str(t.get("element", "")),
            "grade": grade,
            "grade_name": grade_name,
            "rarity": rarity,
            "rarity_name": rarity_vi,
            "rarity_en": rarity_en,
            "unique": is_unique,
            "subject": subj,
            "target": f"assets/icons/items/{fname}",
            "output_mode": "rgb_square_128",
        }
        if cb:
            if cb.get("pose_type"):
                entry["pose_type"] = cb["pose_type"]
            if cb.get("pose_and_angle"):
                entry["pose_and_angle"] = cb["pose_and_angle"]
            if cb.get("lighting"):
                entry["lighting"] = cb["lighting"]
        grouped[family].append(entry)

    batches: list[dict[str, Any]] = []
    by_family: dict[str, int] = {}
    for family in sorted(grouped, key=lambda k: (-len(grouped[k]), k)):
        recs = grouped[family]
        recs.sort(key=lambda r: (r["base"], -r["grade"], r["id"]))
        by_family[family] = len(recs)
        fam_slug = slugify(family)
        for bi, grp in enumerate(chunk(recs, 9), start=1):
            batch_id = f"named_{fam_slug}_{bi:02d}"
            items_out = []
            for slot, r in enumerate(grp):
                item = dict(r)
                item["slot"] = slot
                item["pos"] = pos_label(slot, 3)
                items_out.append(item)
            batches.append({
                "batch_id": batch_id,
                "category": "named_items",
                "family": family,
                "bases_in_batch": sorted({r["base"] for r in items_out}),
                "grid": [3, 3],
                "count": len(items_out),
                "sheet_path": f"tools/asset-pipeline/google_sub/sheets/named_items/{batch_id}.png",
                "items": items_out,
            })

    return {
        "schema_version": 1,
        "category": "named_items",
        "total_named": len(nm),
        "existing_count": present,
        "missing_count": total_missing,
        "by_family": by_family,
        "batch_count": len(batches),
        "style_note": (
            "3x3 grid of square painted xianxia inventory item icons matching gen_item_icons.py: "
            "object alone centred filling ~80% of each cell in three-quarter view on a plain very dark warm-brown "
            "background with soft vignette, readable at 48 px. Visual grandeur, material intricacy, and qi radiance "
            "scale strictly by rarity rank (Phàm -> Thánh). No text, letters, frames, or rarity borders."
        ),
        "batches": batches,
    }


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main() -> int:
    ap = argparse.ArgumentParser(description="Generate missing-asset batch manifests and sect reference collages.")
    ap.add_argument("--no-collages", action="store_true", help="Skip generating 2x2 sect reference collage PNGs.")
    args = ap.parse_args()

    os.makedirs(MANIFEST_DIR, exist_ok=True)

    manifests = {
        "traits_missing.json": build_traits_manifest(),
        "sects_missing.json": build_sects_manifest(write_collages=not args.no_collages),
        "ui_missing.json": build_ui_manifest(),
        "techniques_missing.json": build_techniques_manifest(),
        "arts_missing.json": build_arts_manifest(),
        "named_items_missing.json": build_named_items_manifest(),
    }

    for fname, payload in manifests.items():
        write_json(os.path.join(MANIFEST_DIR, fname), payload)

    summary = {
        "traits": {
            "missing": manifests["traits_missing.json"]["missing_count"],
            "batches": manifests["traits_missing.json"]["batch_count"],
            "by_group": manifests["traits_missing.json"]["by_group"],
        },
        "sects": {
            "missing": manifests["sects_missing.json"]["missing_count"],
            "batches": manifests["sects_missing.json"]["batch_count"],
            "by_kind": manifests["sects_missing.json"]["counts_by_kind"],
        },
        "ui": {
            "bubbles_missing": manifests["ui_missing.json"]["bubbles_missing_count"],
            "effects_missing_high_freq": manifests["ui_missing.json"]["effects_missing_high_freq_count"],
            "batches": manifests["ui_missing.json"]["batch_count"],
        },
        "techniques": {
            "missing": manifests["techniques_missing.json"]["missing_count"],
            "existing_authored": manifests["techniques_missing.json"]["existing_authored_count"],
            "batches": manifests["techniques_missing.json"]["batch_count"],
        },
        "arts": {
            "missing": manifests["arts_missing.json"]["missing_count"],
            "existing": manifests["arts_missing.json"]["existing_count"],
            "batches": manifests["arts_missing.json"]["batch_count"],
        },
        "named_items": {
            "missing": manifests["named_items_missing.json"]["missing_count"],
            "existing": manifests["named_items_missing.json"]["existing_count"],
            "batches": manifests["named_items_missing.json"]["batch_count"],
        },
    }
    write_json(os.path.join(MANIFEST_DIR, "summary.json"), summary)

    print("=== Manifest Generation Summary ===")
    for cat, info in summary.items():
        print(f"  {cat:12s}: {info}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
