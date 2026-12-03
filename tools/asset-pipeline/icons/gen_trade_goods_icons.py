"""Generate and install all 45 backgroundless (transparent RGBA) Trade Goods icons.

Assets produced:
  1. 36 Individual Raw Trade Good Icons (exact template ids from items_herbs.json + items_materials.json):
     - 11 herbs + 25 materials
     - Raw masters:  tools/asset-pipeline/icons/ai/openai/trade_goods/<id>.png (1024x1024, gitignored)
     - Installed:    assets/icons/trade_goods/<id>.png (128x128 RGBA, trimmed & centered in 112x112 box)
  2. 9 Raw Good Class Summary Icons:
     - class_herb1, class_herb2, class_herb3
     - class_ore1, class_ore2
     - class_beast1, class_beast2
     - class_special1, class_special2
     - Raw masters:  tools/asset-pipeline/icons/ai/openai/trade_goods/class_<band>.png (1024x1024, gitignored)
     - Installed:    assets/icons/trade_goods/class_<band>.png (128x128 RGBA)
  3. Visual QC Contact Sheet:
     - production/qa/evidence/trade-goods-icons-qc.png
       Shows all 45 icons in two sections (36 goods + 9 classes), each previewed on BOTH warm
       parchment (#E3D4AE) at 64px & 24px AND dark rosewood (#2A1A12) at 48px.

Note on OpenAI gpt-image-2 transparency:
  gpt-image-2 rejects background="transparent" (HTTP 400 "Transparent background is not supported for this model.").
  Following the repo's proven chroma-key pipeline (gen_buildings_and_gp_art.py / cut_symbols.py), each icon is
  generated with background="opaque" on a flat pure chroma key chosen per-icon to have zero overlap with the
  subject's palette:
    - pure chroma magenta (#FF00FF) for green/jade/blue/white/gold/brown/iron subjects
    - pure chroma green (#00FF00) for red/crimson/pink/rose/violet/purple subjects
  Post-processing performs border-seeded chroma-keying, Porter-Duff edge color decontamination, despill,
  transparent bounding-box trimming (alpha > 16), and LANCZOS scaling into 112x112 centered on 128x128 RGBA.

Usage (repo root):
  python -I tools/asset-pipeline/icons/gen_trade_goods_icons.py [--dry] [--only k1,k2]
                                                                [--force] [--install-only]
                                                                [--qc-only] [--jobs 8]
                                                                [--outline-alpha 0.0]
"""

import argparse
import base64
import collections
import concurrent.futures
import json
import os
import sys
import time
import urllib.error
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

HERBS_JSON = os.path.join(ROOT, "assets", "data", "items_herbs.json")
MATERIALS_JSON = os.path.join(ROOT, "assets", "data", "items_materials.json")

RAW_DIR = os.path.join(HERE, "ai", "openai", "trade_goods")
OUT_DIR = os.path.join(ROOT, "assets", "icons", "trade_goods")
QC_SHEET_PATH = os.path.join(ROOT, "production", "qa", "evidence", "trade-goods-icons-qc.png")

MODEL = "gpt-image-2"
SIZE = "1024x1024"
QUALITY = "low"
EST_COST_PER_IMAGE = 0.006  # USD estimate for gpt-image-2 1024x1024 quality="low"

CHROMA_SPEC = {
    "magenta": (
        "completely flat, uniform, solid pure chroma magenta (#FF00FF) background with ZERO gradients, "
        "ZERO vignette, ZERO lighting falloff, and ZERO shadow cast onto the magenta",
        "ZERO magenta, ZERO pink, and ZERO purple anywhere inside the object",
    ),
    "green": (
        "completely flat, uniform, solid pure chroma green (#00FF00) background with ZERO gradients, "
        "ZERO vignette, ZERO lighting falloff, and ZERO shadow cast onto the green",
        "ZERO green and ZERO lime anywhere inside the object",
    ),
}

STYLE_PROMPT = (
    "A single isolated painted trade-good icon for a historical East Asian cultivation (xianxia) "
    "grand-strategy game (in the classic strategy-game trade-good illustration style of Europa Universalis V "
    "and Victoria 3), centered with generous margin on a {bg_desc}: {subject}. "
    "Rich natural material shading and refined semi-realistic brushwork, warm directional key lighting from "
    "the upper left, a bold crisp immediately readable silhouette filling roughly 78%% of the square frame "
    "with clean solid margins on all four sides. Give dark surfaces crisp bright rim-light highlights so the "
    "object pops clearly on dark rosewood, and give the outer silhouette a subtle, crisp dark sepia-ink edge "
    "contour so pale materials stay razor-sharp on warm light parchment even at 24 pixels. "
    "CRITICAL: {forbid_desc}. Strictly a single floating isolated object or tight cluster with razor-crisp edges: "
    "ZERO background box, ZERO ground shadow blob, ZERO cast shadow, ZERO pedestal, ZERO frame, ZERO border, "
    "ZERO outer glow haze bleeding onto the chroma background, ZERO text, ZERO letters, ZERO numbers, "
    "ZERO Chinese characters, ZERO watermark."
)

# Each entry: key -> (chroma_key, subject_description)
# 11 Herbs (exact ids from assets/data/items_herbs.json)
HERB_SUBJECTS: dict[str, tuple[str, str]] = {
    "ngung_khi_thao": (
        "magenta",
        "a freshly harvested upright fanning tuft of lush emerald-jade qi-gathering grass blades tied neatly "
        "near the base with fine tan hemp twine, speckled with tiny glistening white-gold dew pearls",
    ),
    "thiet_tuyen_thao": (
        "magenta",
        "a taut upright sheaf of stiff wiry metallic steel-grey iron-thread grass blades bound around the middle "
        "with a dark cord, its sharp needle-like metallic tips catching crisp bright silver-steel specular glints",
    ),
    "thanh_tam_lien": (
        "magenta",
        "a pristine open sky-blue and pale-turquoise heart-cleansing water lotus blossom with layered curved "
        "petals and a bright pale-gold stamen center resting neatly atop a single curled deep-jade lotus leaf",
    ),
    "hoa_linh_chi": (
        "green",
        "a bold tiered cluster of glossy vermilion-red and warm amber-lacquered fire lingzhi shelf mushrooms "
        "with sculpted concentric ridged rims and sturdy dark-crimson stalks, glowing warmly along the rims",
    ),
    "hoang_tinh_sam": (
        "magenta",
        "a plump, forked, aged golden-ochre earth ginseng root with gnarled branching rootlets and natural "
        "horizontal growth rings, crowned by a small neat spray of three serrated deep-forest-green leaves",
    ),
    "xich_huyet_dang": (
        "green",
        "a tight coiled ring of gnarled deep crimson-scarlet blood-vine stems studded with small curved thorns "
        "and glossy ruby-red leaf buds, rich dark burgundy shading with bright scarlet specular ridges",
    ),
    "bang_tam_thao": (
        "magenta",
        "a crisp spiky star-shaped rosette of translucent frosted glacier-blue and silver-cyan ice-heart grass "
        "blades radiating around a small luminous crystalline frost bud at its center, edged with white rime",
    ),
    "kim_tuy_qua": (
        "magenta",
        "a plump lustrous antique-gold spirit peach fruit hanging on a short gnarled dark-wood twig with two "
        "small bronze-veined jade leaves, a slight natural seam at its crown revealing gleaming honey-gold marrow",
    ),
    "van_nien_moc_linh": (
        "magenta",
        "an ancient knotted miniature living wood-spirit root sculpted like a tiny serene crouching root figure "
        "of dark weathered cedar bark with lush sprouting jade-green moss tendrils and two tiny glowing amber eyes",
    ),
    "anh_tam_lien": (
        "green",
        "an exquisite radiant rose-pink and pearl-ivory multi-petalled celestial lotus blossom cradling a tiny "
        "luminous translucent golden-white infant spirit-bud silhouette nestled cleanly inside its glowing heart",
    ),
    "hoa_than_qua": (
        "green",
        "a sacred faceted alabaster-and-gold gourd-pear spirit fruit crowned with a slender golden calyx, "
        "tightly embraced by crisp sculpted licking tongues of incandescent vermilion-orange and white-gold flame",
    ),
}

# 25 Materials (exact ids from assets/data/items_materials.json)
MATERIAL_SUBJECTS: dict[str, tuple[str, str]] = {
    "linh_thach_khoang": (
        "magenta",
        "a rugged cleaved lump of raw slate-grey quarry ore stone split open across its upper face to expose "
        "a dense cluster of sharp gleaming sky-blue and pale-azure faceted spirit-stone crystals",
    ),
    "tinh_thiet": (
        "magenta",
        "two heavy forged trapezoid ingots of refined bright steel-iron stacked cleanly at a crisp crossed "
        "three-quarter angle, with brushed metallic planes, beveled edges, and sharp bright silver highlights",
    ),
    "yeu_dan": (
        "green",
        "a single glossy spherical crimson-vermilion demon-beast core pearl with a smooth lacquered orb surface, "
        "swirling deep-ruby internal veins, and a crisp bright warm-white upper-left crescent reflection",
    ),
    "han_ngoc": (
        "magenta",
        "a rough-hewn tilted rectangular block of frosted milky-white and pale-celadon cold jade with crisp "
        "cleaved translucent facets, fine dark-slate mineral veining, and delicate frost edges",
    ),
    "xich_dong": (
        "green",
        "a solid forged rectangular bar ingot of rich burnished red copper resting beside a rough native copper "
        "nugget, glowing warmly with deep vermilion-bronze patina and bright rose-gold metallic specular edges",
    ),
    "linh_moc_tam": (
        "magenta",
        "a cleanly split thick wedge of deep-mahogany ancient spirit-tree heartwood showing vivid glowing "
        "emerald-jade concentric growth rings along its cut face and one small fresh green sprout at the bark edge",
    ),
    "huyen_hoang_thach": (
        "magenta",
        "a dense angular block of weathered dark-ochre and antique-bronze earth formation stone naturally "
        "inscribed with crisp recessed geometric golden-amber vein lines catching warm upper-left light",
    ),
    "loi_kich_moc": (
        "green",
        "a jagged gnarly length of dark charred black-brown lightning-struck spirit wood branch split along its "
        "core by bright crackling electric-violet and pale-lavender crystal-like lightning fissures",
    ),
    "tu_kim_sa": (
        "green",
        "a sculpted compact conical heap of coarse glittering royal-violet and metallic-gold mineral sand studded "
        "with tiny bright amethyst-purple and gleaming antique-gold ore grains and small angular gold flecks",
    ),
    "yeu_cot": (
        "magenta",
        "a thick heavy curved demon-beast femur bone of weathered warm cream-ivory with sculpted knuckle joints, "
        "fine sepia bone-grain shading, and a dark hollow marrow notch at one end",
    ),
    "yeu_thu_bi": (
        "magenta",
        "a sturdy neatly rolled cylindrical bundle of thick shaggy dark-russet and charcoal-brown demon-beast "
        "furred hide bound tightly around its waist with two crossed braided tan leather straps",
    ),
    "linh_tuyen_thuy": (
        "magenta",
        "a graceful faceted translucent crystal gourd-vial stoppered with a carved dark-rosewood plug and a braided "
        "antique-gold neck cord, filled with sparkling luminous azure-cyan spirit-spring water and tiny rising bubbles",
    ),
    "dia_hoa_tinh": (
        "green",
        "a jagged angular chunk of matte black volcanic obsidian stone split open around a blazing molten "
        "vermilion-orange and incandescent amber earth-fire crystal heart with crisp glowing magma cracks",
    ),
    "huyen_thiet": (
        "magenta",
        "a squat massive hexagonal forged billet of meteorite-dark charcoal iron standing slightly angled, "
        "covered in shallow hammered facets with razor-crisp gleaming gunmetal-silver beveled top ridges",
    ),
    "han_thiet": (
        "magenta",
        "a sleek slender double-tapered bar of forged cold-vein spirit iron tilted diagonally with a sharp "
        "diamond cross-section in gleaming frosted silver-blue metal laced with bright icy-white mineral veins",
    ),
    "huyen_bang_thach": (
        "magenta",
        "a wide jagged chunk of raw glacial ore cleaved in terraced dark slate-indigo rock ledges threaded "
        "with thick gleaming bands of translucent sapphire-blue and pale glacier-cyan ice dusted with crisp frost",
    ),
    "yeu_vuong_cot": (
        "magenta",
        "a monumental sweeping crescent-curved ancient rib-horn bone of dense weathered ivory with burnished "
        "bronze-gold spiral growth ridges along its arc and a warm glowing golden-amber marrow core at its base",
    ),
    "thien_hoa_tinh": (
        "green",
        "a pure floating multi-pointed celestial star-prism crystal cluster of razor-sharp translucent faceted "
        "vermilion-orange and incandescent white-gold flame crystal needles radiating from a bright solar core, "
        "completely free of any stone or rock",
    ),
    "thien_thuy_ngoc": (
        "magenta",
        "a smooth flawlessly polished upright teardrop cabochon gemstone of translucent deep-cerulean and "
        "celadon-azure celestial water jade containing delicate glowing concentric water ripples inside its heart",
    ),
    "cuu_u_hoang_thach": (
        "magenta",
        "a heavy uncarved stepped monolith block of dense dark-umber and iron-brown abyssal earth stone with "
        "broad angular cleavage ledges veined throughout with crisp gleaming antique-gold and warm-ochre seams",
    ),
    "hoa_hinh_yeu_dan": (
        "green",
        "a lustrous levitating pearlescent moonlit-opal and rose-crimson demon-beast core orb with shifting "
        "iridescent spirit mist swirls inside, encircled diagonally by two crisp slender luminous antique-gold rings",
    ),
    "yeu_dan_kim": (
        "magenta",
        "a perfectly round burnished antique-gold demon-beast core sphere with mirror-smooth metallic luster, "
        "intense warm honey-amber internal radiance, swirling golden filaments beneath the surface, and a bright "
        "white-gold upper-left specular crescent",
    ),
    "yeu_hon_tinh": (
        "green",
        "an asymmetric upright twin-spire cluster of razor-sharp jagged translucent deep-indigo and spectral "
        "amethyst-violet spirit crystal shards trapping a bright pale silver-cyan soul flame wisp inside",
    ),
    "huyen_bang_tinh": (
        "magenta",
        "a pure symmetrical blooming lotus-crown cluster of razor-sharp diamond-faceted eternal ice crystals "
        "with zero rock base, deep sapphire-blue at the core fading to brilliant frost-cyan and crisp white tips",
    ),
    "hau_tho_tinh": (
        "magenta",
        "a sturdy geometric cluster of three staggered thick hexagonal prism crystal pillars with beveled "
        "six-sided caps in rich translucent amber-ochre and glowing honey-topaz rooted in a small dark basalt bed",
    ),
}

# 9 Raw Good Class Summary Icons (visually distinct rarity bands across the 4 resource classes)
CLASS_SUBJECTS: dict[str, tuple[str, str]] = {
    "class_herb1": (
        "magenta",
        "a rustic tied market bundle of common fresh green cultivation herbs: lush jade-green qi-gathering "
        "grass blades, a pale ochre root sprig, and a small sky-blue lotus bud bound together with tan hemp twine",
    ),
    "class_herb2": (
        "green",
        "a rare matched pair of potent spirit herbs intertwined cleanly: a coiled crimson blood-vine crowned "
        "with a glossy vermilion fire-lingzhi cap beside sharp frosted ice-blue spirit grass blades",
    ),
    "class_herb3": (
        "green",
        "a transcendent celestial spirit-herb composition: an open luminous rose-pink and gold immortal lotus "
        "blossom cradling a radiant golden spirit fruit with crisp bright golden-white spiritual highlights",
    ),
    "class_ore1": (
        "magenta",
        "a compact clustered trio of raw common mineral ores: a rough dark steel-iron ingot, a warm burnished "
        "orange-copper nugget, and a cleaved chunk of frosted white-celadon cold jade resting snugly together",
    ),
    "class_ore2": (
        "green",
        "a radiant high-tier spirit mineral cluster: sharp faceted azure-sapphire and amber-gold crystal spires "
        "bursting from a dark abyssal ore chunk richly veined with gleaming violet-gold mineral seams",
    ),
    "class_beast1": (
        "magenta",
        "a classic hunter's bundle of common demon-beast spoils: a chunky weathered ivory beast bone resting "
        "diagonally against a neatly strapped rolled cylinder of rough dark-brown furred beast hide",
    ),
    "class_beast2": (
        "green",
        "a prestigious trophy pair of ancient beast-king treasures: a sweeping bronze-ridged ivory demon-lord "
        "horn curving gracefully around a gleaming burnished golden-crimson beast core pearl",
    ),
    "class_special1": (
        "magenta",
        "a gleaming faceted crystal apothecary vial stoppered with carved dark wood and antique-gold cord, "
        "brimming with luminous sparkling azure spirit-spring water beside a small glowing amber-orange fire crystal",
    ),
    "class_special2": (
        "green",
        "a dazzling celestial essence cluster combining a jagged dark charred branch crackling with bright "
        "violet lightning cradling a sharp vermilion heavenly-fire star crystal and a smooth cerulean celestial water-jade drop",
    ),
}

CLASS_META: dict[str, tuple[str, str]] = {
    "class_herb1": ("herb", "T1 Common"),
    "class_herb2": ("herb", "T2 Rare"),
    "class_herb3": ("herb", "T3 Transcend"),
    "class_ore1": ("ore", "T1 Common"),
    "class_ore2": ("ore", "T2 Precious"),
    "class_beast1": ("beast", "T1 Common"),
    "class_beast2": ("beast", "T2 Beast-King"),
    "class_special1": ("special", "T1 Spring"),
    "class_special2": ("special", "T2 Celestial"),
}


def load_catalog() -> tuple[list[dict], list[dict]]:
    """Load and validate all 36 individual trade goods from JSON + 9 class summary icons."""
    with open(HERBS_JSON, encoding="utf-8") as f:
        herbs_data = json.load(f)["herbs"]
    with open(MATERIALS_JSON, encoding="utf-8") as f:
        mats_data = json.load(f)["materials"]

    herb_ids = [h["id"] for h in herbs_data]
    mat_ids = [m["id"] for m in mats_data]

    if set(herb_ids) != set(HERB_SUBJECTS):
        missing = set(herb_ids) - set(HERB_SUBJECTS)
        extra = set(HERB_SUBJECTS) - set(herb_ids)
        raise RuntimeError(f"HERB_SUBJECTS mismatch! missing={missing}, extra={extra}")
    if set(mat_ids) != set(MATERIAL_SUBJECTS):
        missing = set(mat_ids) - set(MATERIAL_SUBJECTS)
        extra = set(MATERIAL_SUBJECTS) - set(mat_ids)
        raise RuntimeError(f"MATERIAL_SUBJECTS mismatch! missing={missing}, extra={extra}")

    goods: list[dict] = []
    for h in herbs_data:
        kid = h["id"]
        chroma, subj = HERB_SUBJECTS[kid]
        goods.append({
            "key": kid,
            "name": h["name"],
            "kind": "herb",
            "rarity": int(h.get("rarity", 1)),
            "section": "goods",
            "chroma": chroma,
            "subject": subj,
        })
    for m in mats_data:
        kid = m["id"]
        chroma, subj = MATERIAL_SUBJECTS[kid]
        goods.append({
            "key": kid,
            "name": m["name"],
            "kind": str(m.get("resource_kind", "ore")),
            "rarity": int(m.get("rarity", 1)),
            "section": "goods",
            "chroma": chroma,
            "subject": subj,
        })

    kind_order = {"herb": 0, "ore": 1, "beast": 2, "special": 3}
    goods.sort(key=lambda g: (kind_order.get(g["kind"], 9), g["rarity"], g["key"]))

    classes: list[dict] = []
    for kid, (chroma, subj) in CLASS_SUBJECTS.items():
        ckind, cband = CLASS_META[kid]
        classes.append({
            "key": kid,
            "name": cband,
            "kind": ckind,
            "rarity": 0,
            "section": "classes",
            "chroma": chroma,
            "subject": subj,
        })

    return goods, classes


def build_prompt(item: dict) -> str:
    bg_desc, forbid_desc = CHROMA_SPEC[item["chroma"]]
    return STYLE_PROMPT.format(bg_desc=bg_desc, subject=item["subject"], forbid_desc=forbid_desc)


def call_openai_image(prompt: str) -> dict:
    """Call OpenAI Images API with model=gpt-image-2, size=1024x1024, quality=low, background=opaque."""
    api_key = os.environ.get("OPENAI_API_KEY", "")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY environment variable is not set")

    payload = {
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": SIZE,
        "quality": QUALITY,
        "output_format": "png",
        "background": "opaque",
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
    last_err = None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=600) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")[:500]
            last_err = f"HTTP {e.code}: {err_body}"
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
    raise RuntimeError(last_err or "unknown error")


def paint_item(item: dict, force: bool = False) -> tuple[str, str]:
    """Generate a single 1024x1024 master PNG if missing (or if force=True)."""
    key = item["key"]
    raw_path = os.path.join(RAW_DIR, f"{key}.png")
    if not force and os.path.exists(raw_path):
        return key, "skip"

    os.makedirs(RAW_DIR, exist_ok=True)
    prompt = build_prompt(item)
    try:
        resp = call_openai_image(prompt)
        img_bytes = base64.b64decode(resp["data"][0]["b64_json"])
        with open(raw_path, "wb") as f:
            f.write(img_bytes)
        meta_path = os.path.join(RAW_DIR, f"{key}-meta.json")
        with open(meta_path, "w", encoding="utf-8") as f:
            json.dump(
                {
                    "key": key,
                    "chroma": item["chroma"],
                    "model": MODEL,
                    "size": SIZE,
                    "quality": QUALITY,
                    "background": "opaque",
                    "output_format": "png",
                    "prompt": prompt,
                    "usage": resp.get("usage"),
                },
                f,
                ensure_ascii=False,
                indent=2,
            )
        return key, "ok"
    except Exception as e:
        return key, f"ERROR: {e}"


def _dilate_mask(mask: np.ndarray, radius: int) -> np.ndarray:
    """Fast binary dilation via Pillow MaxFilter (avoids scipy dependency)."""
    if radius <= 0:
        return mask
    im = Image.fromarray((mask.astype(np.uint8) * 255), mode="L")
    im = im.filter(ImageFilter.MaxFilter(2 * radius + 1))
    return np.asarray(im) > 127


def _border_flood_mask(candidate: np.ndarray) -> np.ndarray:
    """4-connected flood fill starting from all border pixels where candidate is True."""
    h, w = candidate.shape
    visited = np.zeros((h, w), dtype=bool)
    q = collections.deque()

    for x in range(w):
        if candidate[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if candidate[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if candidate[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if candidate[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and candidate[cy - 1, cx] and not visited[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and candidate[cy + 1, cx] and not visited[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and candidate[cy, cx - 1] and not visited[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and candidate[cy, cx + 1] and not visited[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    return visited


def key_chroma_background(arr_rgba: np.ndarray, chroma: str) -> tuple[np.ndarray, dict]:
    """Border-seeded chroma-keying + interior pure-chroma hole punching + Porter-Duff edge decontamination."""
    rgb = arr_rgba[..., :3].astype(np.float32)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h, w, _ = rgb.shape

    # Sample actual corner median RGB so slight model color drift (e.g. #FE02FE or #02FD04) is handled cleanly
    border_samples = np.concatenate([
        rgb[0:8, 0:8].reshape(-1, 3),
        rgb[0:8, w - 8:w].reshape(-1, 3),
        rgb[h - 8:h, 0:8].reshape(-1, 3),
        rgb[h - 8:h, w - 8:w].reshape(-1, 3),
    ], axis=0)
    bg_rgb = np.median(border_samples, axis=0)

    if chroma == "green":
        excess = g - np.maximum(r, b)
        expected_ok = (bg_rgb[1] - max(bg_rgb[0], bg_rgb[2])) > 90.0
    else:  # magenta
        excess = np.minimum(r, b) - g
        expected_ok = (min(bg_rgb[0], bg_rgb[2]) - bg_rgb[1]) > 90.0

    bg_dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=-1)

    if expected_ok:
        # Pixels that are clearly background or anti-aliased edge transition into background
        bg_candidate = (excess > 18.0) | (bg_dist < 52.0)
        ext_bg = _border_flood_mask(bg_candidate)
        # Also punch enclosed chroma interior holes (including slightly shadowed gaps between stems/vines)
        pure_holes = excess > 42.0
        key_zone = _dilate_mask(ext_bg | pure_holes, radius=3)

        # Smooth alpha in the key zone based on chroma excess
        raw_alpha = np.clip(1.0 - (excess - 16.0) / 58.0, 0.0, 1.0)
        alpha = np.where(key_zone, raw_alpha, 1.0)
        # Kill near-zero residual haze in exterior background
        alpha = np.where(key_zone & (alpha < 0.08), 0.0, alpha)

        # Porter-Duff color decontamination on semi-transparent boundary pixels
        edge = key_zone & (alpha > 0.0) & (alpha < 0.995)
        a_safe = np.maximum(alpha, 0.18)[..., None]
        decontam = np.clip((rgb - (1.0 - alpha[..., None]) * bg_rgb[None, None, :]) / a_safe, 0.0, 255.0)
        out_rgb = np.where(edge[..., None], decontam, rgb)

        # Final directional despill on the boundary band (key_zone) so zero green/magenta tint survives
        despill_zone = _dilate_mask(alpha < 0.98, radius=2) & (alpha > 0.0)
        nr, ng, nb = out_rgb[..., 0], out_rgb[..., 1], out_rgb[..., 2]
        if chroma == "green":
            spill = np.maximum(0.0, ng - np.maximum(nr, nb))
            ng = np.where(despill_zone, ng - spill * 0.96, ng)
        else:
            spill = np.maximum(0.0, np.minimum(nr, nb) - ng)
            nr = np.where(despill_zone, nr - spill * 0.96, nr)
            nb = np.where(despill_zone, nb - spill * 0.96, nb)
        out_rgb = np.stack([nr, ng, nb], axis=-1)
        anomaly = None
    else:
        # Unexpected non-chroma background fallback: border color-distance flood fill
        bg_candidate = bg_dist < 38.0
        ext_bg = _border_flood_mask(bg_candidate)
        key_zone = _dilate_mask(ext_bg, radius=2)
        raw_alpha = np.clip((bg_dist - 22.0) / 30.0, 0.0, 1.0)
        alpha = np.where(key_zone, raw_alpha, 1.0)
        alpha = np.where(ext_bg & (bg_dist < 26.0), 0.0, alpha)
        out_rgb = rgb
        anomaly = f"unexpected corner bg RGB={np.round(bg_rgb).astype(int).tolist()} for chroma={chroma}; used color-distance fallback"

    # Zero out RGB in fully transparent pixels for clean LANCZOS downscaling
    out_rgb = np.where((alpha > 0.0)[..., None], out_rgb, 0.0)
    rgba = np.dstack([out_rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8)
    return rgba, {"bg_rgb": np.round(bg_rgb).astype(int).tolist(), "chroma_ok": expected_ok, "anomaly": anomaly}


def install_trade_good_icon(
    raw_path: str,
    dst_path: str,
    chroma: str,
    outline_alpha: float = 0.0,
) -> dict:
    """Key out chroma bg (or preserve native alpha), trim alpha > 16, scale to 112x112 centered on 128x128 RGBA."""
    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im)
    orig_alpha = arr[..., 3]
    orig_corners = [int(orig_alpha[0, 0]), int(orig_alpha[0, -1]), int(orig_alpha[-1, 0]), int(orig_alpha[-1, -1])]

    anomaly = None
    if int(orig_alpha.min()) == 0 and max(orig_corners) <= 16:
        rgba = arr.copy()
        key_info = {"mode": "native_alpha"}
    else:
        rgba, key_info = key_chroma_background(arr, chroma)
        anomaly = key_info["anomaly"]

    alpha = rgba[..., 3]

    # Trim transparent bounding box (alpha > 16)
    ys, xs = np.nonzero(alpha > 16)
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError(f"{raw_path} is completely transparent after keying!")

    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1

    # Check if stray border speckles expand the bbox far beyond the solid core (alpha > 96)
    cys, cxs = np.nonzero(alpha > 96)
    core_w = int(cxs.max()) - int(cxs.min()) + 1 if len(cxs) else (x1 - x0)
    core_h = int(cys.max()) - int(cys.min()) + 1 if len(cys) else (y1 - y0)
    trim_w, trim_h = x1 - x0, y1 - y0
    core_ratio = max(core_w, core_h) / max(1, max(trim_w, trim_h))
    if core_ratio < 0.78 and len(cxs) > 0:
        ys2, xs2 = np.nonzero(alpha > 48)
        if len(xs2) > 0:
            x0, x1 = int(xs2.min()), int(xs2.max()) + 1
            y0, y1 = int(ys2.min()), int(ys2.max()) + 1
            note = f"tightened faint speckles (core_ratio={core_ratio:.2f})"
            anomaly = f"{anomaly}; {note}" if anomaly else note

    cropped = Image.fromarray(rgba[y0:y1, x0:x1], mode="RGBA")
    cw, ch = cropped.size

    # Scale cleanly with LANCZOS into 112x112 inner box centered on 128x128 (8px margin)
    canvas_side = 128
    inner_max = 112
    scale = inner_max / max(cw, ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    scaled = cropped.resize((nw, nh), Image.LANCZOS)

    # Clean ultra-faint residual alpha < 12 introduced by Lanczos ringing
    s_arr = np.asarray(scaled).copy()
    s_arr[..., 3] = np.where(s_arr[..., 3] < 12, 0, s_arr[..., 3])
    scaled = Image.fromarray(s_arr, mode="RGBA")

    canvas = Image.new("RGBA", (canvas_side, canvas_side), (0, 0, 0, 0))
    ox = (canvas_side - nw) // 2
    oy = (canvas_side - nh) // 2

    if outline_alpha > 0.0:
        halo_src = Image.new("RGBA", (canvas_side, canvas_side), (0, 0, 0, 0))
        silhouette = Image.new("RGBA", scaled.size, (28, 16, 8, 0))
        silhouette.putalpha(scaled.getchannel("A"))
        halo_src.alpha_composite(silhouette, (ox, oy))
        dilated = halo_src.getchannel("A").filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.0))
        dilated = dilated.point(lambda v: int(min(255, v * outline_alpha)))
        halo = Image.new("RGBA", (canvas_side, canvas_side), (28, 16, 8, 0))
        halo.putalpha(dilated)
        canvas.alpha_composite(halo)

    canvas.alpha_composite(scaled, (ox, oy))

    out_arr = np.asarray(canvas)
    out_alpha = out_arr[..., 3]
    out_corners = [int(out_alpha[0, 0]), int(out_alpha[0, -1]), int(out_alpha[-1, 0]), int(out_alpha[-1, -1])]

    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    canvas.save(dst_path, "PNG")

    return {
        "out_min_alpha": int(out_alpha.min()),
        "out_corners": out_corners,
        "crop_size": (cw, ch),
        "placed_size": (nw, nh),
        "core_ratio": round(core_ratio, 3),
        "key_info": key_info,
        "anomaly": anomaly,
    }


def _load_font(size: int):
    for name in ("segoeui.ttf", "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def build_qc_contact_sheet(goods: list[dict], classes: list[dict]) -> str:
    """Build QC contact sheet showing all 45 icons on parchment (#E3D4AE at 64px & 24px) & rosewood (#2A1A12 at 48px)."""
    font_title = _load_font(22)
    font_sec = _load_font(17)
    font_key = _load_font(12)
    font_sub = _load_font(10)

    parchment = (227, 212, 174, 255)  # #E3D4AE
    rosewood = (42, 26, 18, 255)      # #2A1A12
    sheet_bg = (22, 15, 11, 255)
    card_bg = (34, 22, 16, 255)
    brass_border = (140, 106, 56, 255)
    divider_col = (104, 78, 42, 255)
    text_gold = (242, 220, 172, 255)
    text_main = (238, 226, 202, 255)
    text_muted = (182, 164, 134, 255)
    parch_lbl = (92, 68, 38, 255)
    wood_lbl = (176, 152, 118, 255)

    cols = 6
    cell_w = 224
    cell_h = 114
    gap_x = 10
    gap_y = 10
    pad = 24

    grid_w = cols * cell_w + (cols - 1) * gap_x
    sheet_w = grid_w + 2 * pad

    goods_rows = (len(goods) + cols - 1) // cols
    class_rows = (len(classes) + cols - 1) // cols

    header_h = 54
    sec1_h = 40 + goods_rows * cell_h + (goods_rows - 1) * gap_y + 18
    sec2_h = 40 + class_rows * cell_h + (class_rows - 1) * gap_y + 18
    total_h = pad + header_h + 14 + sec1_h + 20 + sec2_h + pad

    sheet = Image.new("RGBA", (sheet_w, total_h), sheet_bg)
    draw = ImageDraw.Draw(sheet)

    draw.rectangle([pad, pad, sheet_w - pad, pad + header_h], fill=card_bg, outline=brass_border, width=2)
    draw.text(
        (pad + 16, pad + 8),
        "Trade Goods Backgroundless Icons QC (45x 128x128 RGBA — gpt-image-2 low, chroma-keyed transparent)",
        fill=text_gold,
        font=font_title,
    )
    draw.text(
        (pad + 16, pad + 35),
        "Left swatch: Warm Parchment #E3D4AE (64px + 24px)   |   Right swatch: Dark Rosewood #2A1A12 (48px)",
        fill=text_muted,
        font=font_key,
    )

    def draw_section(y_top: int, title: str, items: list[dict], sec_h: int) -> int:
        draw.rectangle([pad, y_top, sheet_w - pad, y_top + sec_h], fill=(28, 18, 13, 255), outline=brass_border, width=2)
        draw.text((pad + 14, y_top + 10), title, fill=text_gold, font=font_sec)

        total_grid_w = cols * cell_w + (cols - 1) * gap_x
        gx0 = (sheet_w - total_grid_w) // 2
        gy0 = y_top + 38

        for idx, item in enumerate(items):
            r, c = divmod(idx, cols)
            cx = gx0 + c * (cell_w + gap_x)
            cy = gy0 + r * (cell_h + gap_y)

            draw.rectangle([cx, cy, cx + cell_w - 1, cy + cell_h - 1], fill=card_bg, outline=divider_col, width=1)

            swatch_y0 = cy + 2
            swatch_y1 = cy + 80
            parch_x0 = cx + 2
            parch_x1 = cx + 136
            draw.rectangle([parch_x0, swatch_y0, parch_x1, swatch_y1], fill=parchment)

            wood_x0 = parch_x1 + 1
            wood_x1 = cx + cell_w - 3
            draw.rectangle([wood_x0, swatch_y0, wood_x1, swatch_y1], fill=rosewood)
            draw.line([(parch_x1, swatch_y0), (parch_x1, swatch_y1)], fill=divider_col, width=1)

            icon_path = os.path.join(OUT_DIR, f"{item['key']}.png")
            if os.path.exists(icon_path):
                icon = Image.open(icon_path).convert("RGBA")
                ic64 = icon.resize((64, 64), Image.LANCZOS)
                ic24 = icon.resize((24, 24), Image.LANCZOS)
                ic48 = icon.resize((48, 48), Image.LANCZOS)

                sheet.alpha_composite(ic64, (parch_x0 + 10, swatch_y0 + 7))
                sheet.alpha_composite(ic24, (parch_x0 + 92, swatch_y0 + 21))
                draw.text((parch_x0 + 92, swatch_y0 + 50), "24px", fill=parch_lbl, font=font_sub)

                wood_cx = wood_x0 + ((wood_x1 - wood_x0) - 48) // 2
                sheet.alpha_composite(ic48, (wood_cx, swatch_y0 + 11))
                draw.text((wood_cx + 12, swatch_y0 + 62), "48px", fill=wood_lbl, font=font_sub)
            else:
                draw.rectangle([parch_x0 + 10, swatch_y0 + 7, parch_x0 + 73, swatch_y0 + 70], outline=(220, 50, 50, 255), width=2)

            draw.text((cx + 6, cy + 84), item["key"], fill=text_main, font=font_key)
            meta_txt = f"{item['kind']} · R{item['rarity']}" if item["section"] == "goods" else f"{item['kind']} · {item['name']}"
            draw.text((cx + 6, cy + 99), meta_txt, fill=text_muted, font=font_sub)

        return y_top + sec_h

    y = pad + header_h + 14
    y = draw_section(y, f"1. Individual Raw Trade Goods ({len(goods)} icons: 11 herbs + 25 materials)", goods, sec1_h)
    y += 20
    draw_section(y, f"2. Raw Good Class Summary Icons ({len(classes)} icons: rarity-band summaries)", classes, sec2_h)

    os.makedirs(os.path.dirname(QC_SHEET_PATH), exist_ok=True)
    sheet.convert("RGB").save(QC_SHEET_PATH, "PNG")
    return QC_SHEET_PATH


def verify_installed(all_items: list[dict]) -> tuple[bool, list[str]]:
    """Verify every installed PNG exists, is 128x128 RGBA, and has transparent corners (alpha == 0)."""
    issues: list[str] = []
    for item in all_items:
        key = item["key"]
        p = os.path.join(OUT_DIR, f"{key}.png")
        if not os.path.exists(p):
            issues.append(f"{key}: MISSING")
            continue
        im = Image.open(p)
        if im.mode != "RGBA":
            issues.append(f"{key}: mode={im.mode} (expected RGBA)")
            continue
        if im.size != (128, 128):
            issues.append(f"{key}: size={im.size} (expected 128x128)")
            continue
        arr = np.asarray(im)
        a = arr[..., 3]
        corners = [int(a[0, 0]), int(a[0, -1]), int(a[-1, 0]), int(a[-1, -1])]
        if any(c != 0 for c in corners):
            issues.append(f"{key}: non-zero corner alpha={corners}")
        if int(a.min()) != 0:
            issues.append(f"{key}: min_alpha={int(a.min())} (expected 0)")
        if int(a.max()) < 200:
            issues.append(f"{key}: max_alpha={int(a.max())} (too faint)")
    return (len(issues) == 0), issues


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Generate & install 45 backgroundless Trade Goods icons.")
    ap.add_argument("--dry", action="store_true", help="Print selected keys, sample prompts, and estimated cost without calling OpenAI.")
    ap.add_argument("--only", default="", help="Comma-separated keys to process (e.g. ngung_khi_thao,hoa_linh_chi).")
    ap.add_argument("--force", action="store_true", help="Repaint selected keys even if master PNG already exists.")
    ap.add_argument("--install-only", action="store_true", help="Skip OpenAI API calls; re-run post-processing, verification, and QC sheet.")
    ap.add_argument("--qc-only", action="store_true", help="Only rebuild the QC contact sheet.")
    ap.add_argument("--jobs", type=int, default=8, help="ThreadPoolExecutor worker count (default 8).")
    ap.add_argument("--outline-alpha", type=float, default=0.0, help="Optional subtle dark sepia halo strength (0.0 = off, e.g. 0.45).")
    args = ap.parse_args(argv)

    goods, classes = load_catalog()
    all_items = goods + classes
    by_key = {it["key"]: it for it in all_items}

    if args.qc_only:
        out = build_qc_contact_sheet(goods, classes)
        print(f"QC contact sheet written: {out}")
        return 0

    if args.only:
        wanted = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in wanted if k not in by_key]
        if unknown:
            print(f"ERROR: Unknown key(s): {', '.join(unknown)}", file=sys.stderr)
            return 2
        selected = [by_key[k] for k in wanted]
    else:
        selected = all_items

    to_paint = [it for it in selected if args.force or not os.path.exists(os.path.join(RAW_DIR, f"{it['key']}.png"))]
    to_skip = [it for it in selected if it not in to_paint]

    if args.dry:
        est = len(to_paint) * EST_COST_PER_IMAGE
        n_mag = sum(1 for it in selected if it["chroma"] == "magenta")
        n_grn = sum(1 for it in selected if it["chroma"] == "green")
        print(f"DRY RUN: {len(selected)} selected ({len(to_paint)} to paint, {len(to_skip)} existing skipped)")
        print(f"Chroma split: {n_mag} magenta (#FF00FF), {n_grn} green (#00FF00)")
        print(f"Settings: model={MODEL}, size={SIZE}, quality={QUALITY}, background=opaque -> chroma-keyed 128x128 RGBA")
        print(f"Estimated OpenAI cost: ${est:.4f} USD (${EST_COST_PER_IMAGE:.3f}/icon x {len(to_paint)})")
        for sample in [selected[0], next((it for it in selected if it["chroma"] == "green"), selected[-1])]:
            print(f"\n--- Sample [{sample['key']}] (chroma={sample['chroma']}) ---")
            print(build_prompt(sample))
        return 0

    api_calls = 0
    errors: list[tuple[str, str]] = []
    if not args.install_only:
        if to_paint:
            print(
                f"Painting {len(to_paint)}/{len(selected)} icons with ThreadPoolExecutor({args.jobs}) "
                f"[est. ${len(to_paint) * EST_COST_PER_IMAGE:.4f}]...",
                flush=True,
            )
            with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
                futs = [ex.submit(paint_item, it, args.force) for it in to_paint]
                for fut in concurrent.futures.as_completed(futs):
                    key, status = fut.result()
                    print(f"  [{status}] {key}", flush=True)
                    if status == "ok":
                        api_calls += 1
                    elif status.startswith("ERROR"):
                        errors.append((key, status))
        else:
            print(f"All {len(selected)} selected raw masters already exist (0 API calls).", flush=True)

    anomalies: list[tuple[str, str]] = []
    installed_count = 0
    for it in selected:
        key = it["key"]
        raw_path = os.path.join(RAW_DIR, f"{key}.png")
        dst_path = os.path.join(OUT_DIR, f"{key}.png")
        if not os.path.exists(raw_path):
            continue
        diag = install_trade_good_icon(raw_path, dst_path, chroma=it["chroma"], outline_alpha=args.outline_alpha)
        installed_count += 1
        if diag["anomaly"]:
            anomalies.append((key, diag["anomaly"]))

    print(
        f"\nInstalled {installed_count}/{len(selected)} icons to {OUT_DIR} "
        f"(API calls this run: {api_calls}, est. cost: ${api_calls * EST_COST_PER_IMAGE:.4f})",
        flush=True,
    )
    if anomalies:
        print(f"ANOMALIES ({len(anomalies)}):", flush=True)
        for k, msg in anomalies:
            print(f"  - {k}: {msg}", flush=True)

    qc_path = build_qc_contact_sheet(goods, classes)
    print(f"QC contact sheet written: {qc_path}", flush=True)

    verify_target = selected if args.only else all_items
    ok, issues = verify_installed(verify_target)
    if ok:
        print(f"VERIFICATION PASSED: {len(verify_target)}/{len(verify_target)} PNGs are 128x128 RGBA with transparent corners (alpha == 0).", flush=True)
    else:
        print(f"VERIFICATION FAILED ({len(issues)} issues):", file=sys.stderr)
        for iss in issues:
            print(f"  - {iss}", file=sys.stderr)

    if errors:
        print(f"FAILED API CALLS ({len(errors)}):", errors, file=sys.stderr)
        return 1
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
