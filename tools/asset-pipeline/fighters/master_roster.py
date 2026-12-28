"""Master fighter roster and reusable archetype pose templates for Living Fighters.

All 10 master fighters are real named cast characters with existing portraits in
``assets/portraits/cast/``. Archetype templates are designed to be reused for
subsequent bulk waves while preserving each character's own identity, build,
hairstyle, clothing, footwear, and natural anatomically grounded stance.
"""

from __future__ import annotations

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
CAST_PORTRAITS_DIR = REPO_ROOT / "assets" / "portraits" / "cast"
BUILD_DIR = REPO_ROOT / "build" / "living-fighters-masters"
ASSETS_FIGHTERS_DIR = REPO_ROOT / "assets" / "fighters"
DEMO_PAINTED_DIR = Path(r"C:\Users\xphuo\IdeaProjects\my-game\prototypes\fighter-style-demo\painted")
SCALE_REF_IMAGE = DEMO_PAINTED_DIR / "C-painted-real-left.png"

STYLE_DESC = {
    "painted": (
        "rich semi-realistic digital oil painting matching the reference portrait's own "
        "painterly rendering: realistic adult face and anatomy, luminous warm-and-cool "
        "front lighting, finely rendered silk and fabric folds, confident brushwork, "
        "premium xianxia fantasy illustration quality."
    ),
    "chibi": (
        "cute side-scrolling online RPG sprite look: big head, tiny body, about 2.5 heads "
        "tall, crisp clean pixel-art-like rendering with dark outlines, bright cheerful "
        "colours, simple expressive eyes, tiny hands, chunky readable gear."
    ),
}

BUILD_RULE = {
    "painted": (
        "Proportions (CRITICAL): full-size, life-like adult, SEVEN TO SEVEN AND A HALF "
        "HEADS TALL from soles to crown of the skull, long natural legs, waist well above "
        "the midpoint of the figure, realistic adult head and hand size relative to the "
        "body. Even stout, broad-shouldered, or elderly characters keep true 7-head adult "
        "proportions — broad in chest/shoulders/torso, NEVER oversized head, NEVER short "
        "legs, NEVER miniature or figurine-like."
    ),
    "chibi": "",
}

LIGHT_RULE = (
    "Lighting & Readability (CRITICAL): this fighter stands against a VERY DARK combat "
    "backdrop. Illuminate them cleanly with strong, even front-three-quarter studio key "
    "light so the face is the brightest, clearest focal point. Include clear light-value "
    "contrast (ivory, pale silk inner robes, light collar/cuff linings, silver/gold trim "
    "or sunlit skin highlights) alongside their signature colours so the figure reads as "
    "luminous middle-to-light value and NEVER sinks into a dark muddy mass."
)

REF_RULE = (
    "Image 2 is another finished fighter from the same game. Match Image 2 ONLY for "
    "camera distance, figure height in the frame, lighting brightness, and painterly "
    "finish. Do NOT copy Image 2's pose, limb placement, gender, billowing skirt/dress, "
    "white heeled boots, untied flying hair, or wind-tornado cloth. Paint THIS "
    "character's own authentic outfit, footwear, hairstyle, and natural grounded stance."
)

PAINT_PROMPT_TEMPLATE = """Use the built-in image_gen tool exactly once, then stop. Do not run shell commands, do not write files, do not retry.

Use case: stylized-concept
Asset type: one full-body 2D combat character sprite for a xianxia (Chinese immortal-cultivation) RPG
Image 1: exact character identity reference (face, age, expression, hairstyle, headgear, clothing colours and materials). Preserve this person's face, age, build, hair style (keep hair neatly tied/pinned if tied in Image 1), and clothing faithfully. Ignore Image 1's framing and background.
{ref_rule}
Primary request: one tall vertical portrait-format full-body painting of ONE complete standing fighter, head to feet, facing RIGHT in a natural slight three-quarter view with BOTH eyes clearly visible.
Fighter identity: {who}
Archetype & Stance: {pose}
Cloth & Motion: natural gravity and a gentle breeze softly trailing only loose sash ends, sleeve hems, or stray hair strands slightly to the LEFT — believable weight and drape, NEVER exaggerated tornado skirts or flying ribbons everywhere. Clear negative space between the forward weapon/arm and the torso so the silhouette reads cleanly at 290 pixels tall.
{build_rule}
{light_rule}
Composition: entire body, hair, headgear, robe hems, footwear, and full weapon completely inside the canvas with generous empty transparent margin on ALL FOUR sides (nothing cropped at any edge). Eye-level side-view battle camera. Both feet firmly planted on an invisible level floor line.
Background: genuinely transparent PNG alpha background. NO floor, NO ground shadow, NO scenery, NO glowing magic VFX/sparks/auras, NO text, NO border, NO watermark.
Finish: crisp commercial game art, clean natural five-fingered hands, dignified fully clothed adult, natural relaxed-yet-ready anatomy with zero awkward twisting or forced poses.
Style: {style_desc}"""


# Reusable natural-pose archetype templates (for Wave 1 masters + future bulk waves)
ARCHETYPE_POSES: dict[str, dict[str, str]] = {
    "poised_swordsman": {
        "label": "Poised Male Swordsman",
        "weapon_kind": "sword",
        "pose": (
            "Classic poised xianxia swordsman guard: upright, tall, naturally balanced "
            "heroic stance with feet planted shoulder-width apart (left foot slightly back, "
            "right foot slightly forward, knees gently relaxed, zero deep lunge). Right arm "
            "extends naturally forward-right holding a straight steel jian sword angled "
            "cleanly upward and forward-right away from the body; left hand held relaxed "
            "near chest/waist in a composed two-finger sword-seal. Calm, dignified carriage, "
            "neat practical martial boots planted firmly."
        ),
    },
    "polearm_warrior": {
        "label": "Broad Halberd Warrior",
        "weapon_kind": "polearm",
        "pose": (
            "Grounded, sturdy martial polearm guard: solid broad-shouldered upright stance "
            "with feet planted wide and flat on the floor, weight evenly balanced through "
            "strong rooted legs (NO awkward torso twist, NO dancer knee-lift). Holds a long "
            "heavy iron-shod halberd naturally in both hands across the body, shaft slanting "
            "cleanly up and forward-right with the crescent halberd head clearly separated "
            "in open space above and to the right, well inside the frame. Heavy practical "
            "leather-and-bronze war boots."
        ),
    },
    "silk_swordswoman": {
        "label": "Flowing Swordswoman",
        "weapon_kind": "sword",
        "pose": (
            "Graceful, athletic swordswoman combat-ready stance: tall, poised upright "
            "posture with a clean natural step (front foot forward, back foot grounded flat, "
            "balanced weight, no over-bent lunge). Forward hand holds a slender xianxia "
            "longsword angled cleanly forward and slightly upward to the right with clear "
            "open space around the blade; rear hand poised lightly near waist/hip for "
            "balance. Flowing layered silk robes and martial sash drape gracefully with "
            "natural weight, martial silk-and-leather boots."
        ),
    },
    "elder_taoist": {
        "label": "Elder Taoist Master",
        "weapon_kind": "whisk",
        "pose": (
            "Dignified, serene Daoist grandmaster stance: tall, straight-backed upright "
            "elder posture with both cloth-shod feet planted calmly and solidly on the "
            "floor, relaxed shoulders, composed authority. Forward right hand raised at "
            "chest-to-shoulder height holding a pale horsetail Daoist whisk (fuchen) angled "
            "gently forward-right with clear silhouette separation; left hand resting calmly "
            "near his waist or forming a quiet Daoist finger-seal. Simple flowing pale hemp "
            "Daoist robes hanging naturally with soft sleeves."
        ),
    },
    "elder_healer": {
        "label": "Warm Elder Healer",
        "weapon_kind": "none",
        "pose": (
            "Dignified, warm, naturally planted stance of a respected elder matriarch "
            "healer: standing comfortably upright on both flat-soled embroidered cloth shoes "
            "planted naturally apart (ZERO dancer S-curve, ZERO deep bend, ZERO heeled "
            "boots). Left hand rests calmly holding a pale jade medicine gourd against her "
            "hip/waist; right hand extends gently forward-right at mid-chest height in a "
            "calm open healing palm with relaxed fingers and draped silk sleeve hanging "
            "naturally beneath the forearm. Warm, steady, believable grandmotherly grace."
        ),
    },
    "scholar_musician": {
        "label": "Scholar Flute Cultivator",
        "weapon_kind": "flute",
        "pose": (
            "Composed aristocratic scholar stance: tall, slim, refined upright posture with "
            "both dark cloth-booted feet planted neatly in a natural balanced stance (NO "
            "heroic lunge, NO billowing tornado skirt). Right hand extends calmly forward-"
            "right at chest height holding a slender dark bamboo flute angled slightly "
            "upward like a conductor's baton in clear open space; left hand rests gracefully "
            "near his sash or sleeve fold. Keep his hair neatly pinned in a low scholar "
            "topknot just like Image 1, with long structured silk robes draping cleanly."
        ),
    },
    "talisman_priest": {
        "label": "Talisman Formation Priest",
        "weapon_kind": "talisman",
        "pose": (
            "Authoritative upright ritual casting stance: composed mature formation master "
            "standing straight and balanced with both dark-shod feet planted steadily on "
            "the ground. Forward right hand raised naturally at chest-to-eye level pinching "
            "a crisp painted yellow-gold paper Daoist talisman slip upright between index "
            "and middle fingers (clearly visible against empty space, NO digital glow/VFX); "
            "left hand holds his stone seal or rests in a crisp hand seal at waist level. "
            "Wide structured Daoist sleeves and layered slate-and-gold robes with pale "
            "ivory inner collar/linings."
        ),
    },
    "body_fist": {
        "label": "Bare-Hand Body Cultivator",
        "weapon_kind": "none",
        "pose": (
            "Rooted, powerful bare-handed martial arts fist guard: broad, muscular upright "
            "fighting stance with sturdy legs planted solidly apart, knees slightly bent "
            "in a real traditional kung-fu horse/bow transition, both wrapped martial boots "
            "firmly on the floor. Lead right fist raised forward-right in a compact, "
            "realistic bare-knuckle guard with clear daylight between arm and torso; rear "
            "left fist chambered solidly near ribs/waist. Natural heavy athletic anatomy, "
            "NO weapon, NO exaggerated twist."
        ),
    },
    "shadow_cultivator": {
        "label": "Dark Shadow Cultivator",
        "weapon_kind": "sword",
        "pose": (
            "Menacing, razor-composed upright assassin-swordmaster stance: lean, tall "
            "still posture with both dark-booted feet planted cleanly in a poised ready "
            "step. Right hand holds a sleek, pale-silver-edged straight dark blade angled "
            "low-forward-right in clear negative space away from his cloak; left hand "
            "poised calmly near his waist sash. Dark obsidian-black oiled-silk cloak and "
            "robes feature crisp pale silver-grey silk inner linings, silver-white cloud "
            "embroidery, ivory under-collar, and bright front-lit pale face so his entire "
            "silhouette pops sharply off a dark backdrop."
        ),
    },
    "young_prodigy": {
        "label": "Young Agile Disciple",
        "weapon_kind": "twin_blades",
        "pose": (
            "Light-footed, alert martial youth stance: lean, energetic eighteen-year-old "
            "cultivator standing tall on the balls/soles of both laced travel boots in a "
            "natural agile guard (athletic, upright, balanced — not crouching low). Holds "
            "a pair of sleek steel short-blades (twin daggers/short swords): lead right "
            "blade angled cleanly forward-right in open space, rear left blade held ready "
            "near hip/side with clear silhouette separation. Practical fitted travel tunic "
            "with pale cream inner wraps and russet sash fluttering lightly."
        ),
    },
}


# The 10 Master Fighters (all real named cast characters with verified portraits)
MASTER_FIGHTERS: list[dict[str, str]] = [
    {
        "key": "mac_tam_phong",
        "name": "Mạc Tam Phong",
        "archetype": "poised_swordsman",
        "who": (
            "Mạc Tam Phong, a lean, weathered, resolute male swordsman in his late "
            "thirties with calm slate-dark eyes, light stubble, and grey-streaked black "
            "hair pinned neatly in a traditional topknot with a small bronze crown (keep "
            "hair neatly pinned like Image 1). Wears layered forest-green and moss-brown "
            "cultivator robes over a crisp pale ivory-cream silk inner robe with bright "
            "cream sleeve linings, dark leather belt, braided cord, and dark martial boots. "
            "Holds a clean bright-steel straight xianxia longsword in his forward right hand."
        ),
    },
    {
        "key": "cao_thiet_nhai",
        "name": "Cao Thiết Nhai",
        "archetype": "polearm_warrior",
        "who": (
            "Cao Thiết Nhai, a rugged, broad-chested, square-jawed thirty-six-year-old "
            "escort captain with short dark beard/stubble, determined eyes, and black hair "
            "tied neatly in a tight practical topknot (keep his hair neatly tied up like "
            "Image 1, NOT long loose flying hair). Wears a dark charcoal-iron outer coat "
            "over warm burnished-bronze and pale cream-gold inner martial robes, stout "
            "leather waist belt with a yellow jade tag, fitted martial trousers, and sturdy "
            "dark brown leather boots. Holds a long, heavy iron-shod crescent halberd "
            "naturally in both hands, the entire halberd head and shaft inside the frame."
        ),
    },
    {
        "key": "tieu_lac_anh",
        "name": "Tiêu Lạc Anh",
        "archetype": "silk_swordswoman",
        "who": (
            "Tiêu Lạc Anh, a striking, athletic young woman swordsman in her mid-twenties "
            "with bright fearless phoenix eyes and sleek dark raven hair swept into a high "
            "martial ponytail pinned with a gold cloud-crest (matching Image 1). Wears "
            "layered dusk-violet and warm sunset-crimson silk martial robes over pale "
            "cream-gold inner silk, cinched neatly with a bold scarlet-and-gold sash, "
            "fitted martial trousers/hem, and practical dark-crimson boots. Holds a slender "
            "bright gold-and-steel xianxia longsword cleanly forward-right in her right hand."
        ),
    },
    {
        "key": "tong_toa_van",
        "name": "Tống Tọa Vân",
        "archetype": "elder_taoist",
        "who": (
            "Tống Tọa Vân, a serene, dignified, lean white-haired Daoist grandmaster in "
            "his eighties with a long neat white beard, peaceful wise eyes, and white hair "
            "bound neatly in a classic topknot (matching Image 1). Wears layered pale "
            "ivory-white and soft mist-grey Daoist robes with subtle woven trim, simple "
            "grey cloth sash, and neat grey-black Daoist cloth shoes. Holds a graceful "
            "pale-ivory horsetail Daoist whisk (fuchen) with a carved wooden handle in his "
            "forward right hand."
        ),
    },
    {
        "key": "mai_le_tuyen",
        "name": "Mai Lễ Tuyền",
        "archetype": "elder_healer",
        "who": (
            "Mai Lễ Tuyền, a warm, jolly, stout seventy-two-year-old elder woman healer "
            "and sect head with rosy cheeks, bright open laughing eyes, and thick white "
            "hair coiled neatly in a high bun adorned with pink plum blossoms (keep her "
            "bun neat like Image 1, NOT wild streaming hair). Wears dignified layered "
            "spring-green silk robes over pale ivory-cream inner robes with pale jade "
            "gauze outer sleeves, a crisp white sash, and flat embroidered pale-green "
            "cloth shoes. Holds a pale white-jade medicine gourd in her left hand at her "
            "hip while extending her warm open right palm gently forward-right. NO weapon."
        ),
    },
    {
        "key": "bac_dich_thanh",
        "name": "Bạc Địch Thanh",
        "archetype": "scholar_musician",
        "who": (
            "Bạc Địch Thanh, a slim, pale, composed forty-year-old aristocratic scholar "
            "musician with a long serene face, calm dark eyes, and glossy black hair "
            "pinned neatly in a low scholar topknot with a slim jade hairpin (keep his "
            "hair neatly pinned like Image 1, NOT wild long flowing hair). Wears crisp "
            "layered vermilion-red silk scholar robes over a prominent pale cream-and-gold "
            "inner robe and wide cream sleeve linings, dark red waist sash with a green "
            "jade pendant, and neat dark scholar cloth boots. Holds a long slender dark "
            "bamboo flute gracefully in his forward right hand."
        ),
    },
    {
        "key": "doan_ngoc_hanh",
        "name": "Doãn Ngọc Hành",
        "archetype": "talisman_priest",
        "who": (
            "Doãn Ngọc Hành, a composed, dignified fifty-year-old sect head and formation "
            "priest with a neat short dark beard and moustache, perceptive calm eyes, and "
            "dark grey-streaked hair bound neatly under a small bronze Daoist crown "
            "(matching Image 1). Wears structured slate-grey and charcoal Daoist master "
            "robes richly trimmed with pale gold cloud-patterns over a bright pale ivory "
            "inner robe and light silk sleeve linings, a square carved stone seal hanging "
            "from a cord at his chest/waist, and dark cloth boots. Raises a crisp painted "
            "yellow-gold paper Daoist talisman slip vertically between two fingers of his "
            "forward right hand."
        ),
    },
    {
        "key": "hung_phan_vu",
        "name": "Hùng Phần Vũ",
        "archetype": "body_fist",
        "who": (
            "Hùng Phần Vũ, a powerful, broad-shouldered, bull-necked mature male body "
            "cultivator in his forties with a trimmed short beard, fierce steady eyes, "
            "thick muscular bronze-tanned bare arms and forearms, and black hair tied in a "
            "neat high warrior topknot (matching Image 1). Wears a rugged deep crimson-"
            "rust sleeveless martial vest with gold-trim edges over a pale ochre-cream "
            "sash and wrapped waist-cloth, sturdy loose martial trousers in dark earth-"
            "brown with light-tan shin wraps, and heavy dark martial boots. Fights "
            "bare-handed with strong realistic fists raised in a grounded martial guard. "
            "NO weapon."
        ),
    },
    {
        "key": "manh_da_vu",
        "name": "Mạnh Dạ Vũ",
        "archetype": "shadow_cultivator",
        "who": (
            "Mạnh Dạ Vũ, a lean, sharp-featured, menacingly composed mature male sect "
            "head in his early forties with a thin neat moustache and goatee, calculating "
            "eyes, and black hair pinned tightly in a silver-ringed topknot (matching "
            "Image 1). Wears a tailored midnight-black oiled-silk rain-cloak and dark "
            "obsidian robes richly accented with crisp pale silver-white filigree trim, a "
            "clearly visible pale silver-ivory silk inner collar and wide pale-grey sleeve "
            "linings so he never looks like a black blob, silver waist clasp, and sleek "
            "black-and-silver martial boots. Holds a sleek pale-silver-bladed straight "
            "sword angled cleanly forward-right in his right hand."
        ),
    },
    {
        "key": "han_truy_phong",
        "name": "Hàn Truy Phong",
        "archetype": "young_prodigy",
        "who": (
            "Hàn Truy Phong, a tall, lean, sun-bronzed eighteen-year-old agile steppe "
            "disciple with bright wind-keen hazel eyes, a lively confident half-grin, and "
            "wind-tousled dark hair bound high with a notched dark-iron ring (matching "
            "Image 1). Wears a crisp practical russet-brown and warm terracotta traveler's "
            "martial tunic layered over a bright pale cream-linen inner shirt, warm "
            "rust-red neck scarf tucked neatly, leather bracers and belt, fitted charcoal "
            "trousers, and sturdy laced leather steppe boots. Holds twin sleek steel short "
            "blades (one forward-right, one poised ready at his left side)."
        ),
    },
]

MASTER_BY_KEY: dict[str, dict[str, str]] = {m["key"]: m for m in MASTER_FIGHTERS}


def build_paint_prompt(key: str, style: str = "painted", extra_note: str = "") -> str:
    """Build the complete Codex image_gen prompt for a master fighter."""
    entry = MASTER_BY_KEY[key]
    arch = ARCHETYPE_POSES[entry["archetype"]]
    pose = arch["pose"]
    if extra_note:
        pose = f"{pose} IMPORTANT REFINEMENT: {extra_note}"
    return PAINT_PROMPT_TEMPLATE.format(
        ref_rule=REF_RULE if style == "painted" else "",
        who=entry["who"],
        pose=pose,
        build_rule=BUILD_RULE[style],
        light_rule=LIGHT_RULE if style == "painted" else "",
        style_desc=STYLE_DESC[style],
    )
