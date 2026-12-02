"""Painted item icons for the inventory (user 2026-11-24, the illustrated windows: "Inventory: needs item icons").
One square icon per item template the game makes (item_factory.gd kinds): the 22 artifact bases, 11 herbs, 25
materials (13 original + 12 Phase D refining/beast materials), 12 pills, 4 talismans, 2 treasures and the công pháp
manual by element (6); and (user 2026-11-24, "go do all 3") one per named legendary item in items_named.json (171,
key named_<id>): its base's object made legendary, coloured by its element and themed by its name and family. Painted
by OpenAI's image model at low quality; the rarity frame is drawn by the UI, so every icon is the object alone on the
same dark ground.

Masters: tools/asset-pipeline/icons/ai/openai/items/<key>.png (git-ignored with ai/). Game copies:
assets/icons/items/<key>.png at 128 px, key = <kind>_<template id>.
Usage:
  python -I tools/asset-pipeline/icons/gen_item_icons.py [test | named-test]
  python -I tools/asset-pipeline/icons/gen_item_icons.py --only key1,key2 [--dry] [--force]
"""
import argparse, base64, concurrent.futures, json, os, sys, time, urllib.error, urllib.request
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(HERE, "ai", "openai", "items")
GAME = os.path.join(ROOT, "assets", "icons", "items")
MODEL = "gpt-image-2"
QUALITY = "low"
SIZE = "1024x1024"
EST_COST_PER_IMAGE = 0.006  # USD estimate for gpt-image-2 1024x1024 low (matches gen_ai.py OPENAI_PRICE["low"])
STYLE = ("A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) "
         "world: %s. The object alone, centred and filling about 80 %% of the square, three-quarter view, on a plain very dark "
         "warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it "
         "reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no "
         "letters, no characters, no frame, no border, no watermark.")
EL = {"kim": "pale gold metal", "moc": "jade green wood", "thuy": "deep blue water", "hoa": "vermilion fire", "tho": "ochre earth", "": ""}
SUBJECT = {
    # artifact bases (items_artifacts.json bases)
    "artifact_phi_kiem": "a slender flying sword (phi kiếm) hovering point-down with a faint trail of light",
    "artifact_an": "a square jade seal with a carved beast knob",
    "artifact_chuong": "a small bronze temple bell with engraved runes",
    "artifact_ho_lo": "a lacquered calabash gourd bottle tied with red cord",
    "artifact_thuan": "a round bronze shield with a tortoise-shell pattern",
    "artifact_giap": "a lamellar armour vest of dark scales",
    "artifact_phien": "a folding fan of white silk with ink mountains",
    "artifact_cham": "three silver needles fanned out",
    "artifact_ky": "a small formation banner on a black pole",
    "artifact_phu": "a broad battle axe with a cloud-shaped blade",
    "artifact_tien_tieu": "a set of throwing coin darts on a string",
    "artifact_cam": "a seven-string zither (cầm) of dark wood",
    "artifact_mao": "a long serpent spear",
    "artifact_co": "a war drum with a red hide face",
    "artifact_kinh": "a round bronze mirror with a glowing face",
    "artifact_huong_lo": "a three-legged bronze incense burner with smoke",
    "artifact_dang": "a paper lantern lamp with a spirit flame",
    "artifact_lac_thiet": "a heavy iron chain flail",
    "artifact_loi_truong": "a thunder staff crackling with violet lightning",
    "artifact_nhan": "a storage ring of silver set with a dark gem",
    "artifact_ngoc_boi": "a carved jade pendant on a silk tassel",
    "artifact_dao_bao": "a folded Daoist robe embroidered with a taiji",
    # herbs (items_herbs.json)
    "herb_ngung_khi_thao": "a tuft of pale green qi-gathering grass with dew",
    "herb_thiet_tuyen_thao": "wiry iron-grey grass blades like thread",
    "herb_thanh_tam_lien": "a pale blue lotus flower",
    "herb_hoa_linh_chi": "a fire-red lingzhi mushroom",
    "herb_hoang_tinh_sam": "an ochre earth ginseng root with leaves",
    "herb_xich_huyet_dang": "a coil of blood-red vine",
    "herb_bang_tam_thao": "frosted ice-blue grass",
    "herb_kim_tuy_qua": "a golden glowing fruit",
    "herb_van_nien_moc_linh": "an ancient knotted wood spirit root with a tiny face of light",
    "herb_anh_tam_lien": "a pink lotus with a tiny glowing infant shape in its heart",
    "herb_hoa_than_qua": "a radiant fruit wreathed in white spirit flame",
    # materials (items_materials.json)
    "material_linh_thach_khoang": "a lump of raw spirit-stone ore with blue crystal veins",
    "material_tinh_thiet": "a refined iron ingot",
    "material_yeu_dan": "a glowing demon beast core, a red pearl",
    "material_han_ngoc": "a block of cold white jade with frost",
    "material_xich_dong": "a red copper ingot glowing warm",
    "material_linh_moc_tam": "a piece of spirit-tree heartwood with green grain",
    "material_huyen_hoang_thach": "a dark-yellow formation stone carved with lines",
    "material_loi_kich_moc": "a lightning-struck branch scorched with violet cracks",
    "material_tu_kim_sa": "a small heap of purple-gold sand",
    "material_yeu_cot": "a large demon-beast bone",
    "material_yeu_thu_bi": "a rolled demon-beast hide",
    "material_linh_tuyen_thuy": "a glass vial of shining spirit-spring water",
    "material_dia_hoa_tinh": "a molten earth-fire crystal",
    # refining & companion advancement materials (items_materials.json — Phase D 12 newer materials)
    "material_huyen_thiet": (
        "a squat, heavy hexagonal billet of forged meteorite-dark iron standing slightly angled, its dense "
        "charcoal-black surface covered in shallow hammered facets and rough cast texture, with sharp beveled "
        "top ridges catching crisp bright gunmetal-silver specular highlights under upper-left light and a faint "
        "cool steel sheen separating its dark mass cleanly from the background"
    ),
    "material_han_thiet": (
        "a long, slender, double-tapered bar of forged cold-vein spirit iron tilted diagonally, shaped with a "
        "crisp diamond cross-section in gleaming frosted silver-blue metal, laced along its length with luminous "
        "pale ice-white crystalline mineral veins and rimmed along its sharp metallic chamfers with delicate "
        "crisp hoarfrost needles and a faint icy-white glint"
    ),
    "material_huyen_bang_thach": (
        "a wide, jagged chunk of raw glacial ore cleaved in terraced horizontal stone ledges of dark slate-indigo "
        "rock, deeply threaded with thick translucent mineral strata of rich sapphire-blue and pale glacier-cyan "
        "ice catching bright upper-left highlights, dusted with crisp white frost along its rough upper ridges "
        "and faint pale chill mist curling from its crevices"
    ),
    "material_yeu_vuong_cot": (
        "a massive, sweeping crescent-curved ancient rib-horn bone from a demon-beast lord, formed of dense "
        "weathered warm-ivory bone with burnished bronze-tinged patina and deep sculpted natural spiral ridges "
        "running along its monumental arc, catching bright ivory highlights along its upper curve while a faint "
        "warm golden-amber marrow glow radiates softly from its fractured hollow base"
    ),
    "material_thien_hoa_tinh": (
        "an ethereal floating multi-pointed celestial star-prism crystal cluster of pure heavenly fire essence, "
        "composed of razor-sharp translucent faceted needles radiating outward from a blindingly bright "
        "incandescent white-gold core into luminous vermilion-orange flame crystal tips, completely free of rock "
        "or stone, wreathed in crisp delicate curling wisps of pure golden-white solar fire"
    ),
    "material_thien_thuy_ngoc": (
        "a smooth, lustrous upright teardrop-shaped cabochon gemstone of pure translucent azure-celadon and deep "
        "cerulean celestial spirit jade, flawlessly polished without any metal setting, containing delicate "
        "concentric glowing water ripples suspended inside its crystal-clear liquid heart, catching a crisp "
        "bright white upper-left specular reflection and surrounded by a soft luminous sky-blue water-qi halo"
    ),
    "material_cuu_u_hoang_thach": (
        "a heavy, uncarved stepped monolith block of dense abyssal earth stone with stark angular natural "
        "cleavage ledges and broad flat shoulders, coloured in rich dark umber and weathered iron-brown rock "
        "threaded with crisp gleaming antique-gold and warm-ochre mineral veins, catching warm upper-left rim "
        "light while subtle low smoky-ochre earth qi settles heavily around its base"
    ),
    "material_hoa_hinh_yeu_dan": (
        "an unmounted levitating iridescent demon beast core orb shifting across lustrous pearlescent "
        "celadon-jade, moonlit opal, and deep rose-crimson sheen, its semi-translucent swirling mist interior "
        "hinting at a faint shifting spirit silhouette within, encircled at a crisp diagonal tilt by two slender "
        "luminous spirit-qi rings with bright specular upper-left highlights"
    ),
    "material_yeu_dan_kim": (
        "a perfectly round, unadorned burnished-gold demon beast core sphere with mirror-smooth metallic-luster "
        "surface and rich warm antique-gold tone, glowing from within with intense honey-amber internal radiance "
        "and fine natural golden spirit filaments swirling visibly beneath its translucent glossy outer shell, "
        "accented by a crisp bright white-gold crescent highlight on its upper-left curve"
    ),
    "material_yeu_hon_tinh": (
        "an asymmetric upright cluster of razor-sharp jagged twin-spire dagger crystal shards formed of "
        "translucent ghostly deep-indigo and spectral amethyst-violet spirit glass, leaning gently to the right, "
        "with crisp icy-lavender faceted edges catching upper-left light and a bright flickering wisp of pale "
        "silver-cyan soul-light visibly trapped glowing inside the taller central shard"
    ),
    "material_huyen_bang_tinh": (
        "a pure, symmetrical blooming lotus-crown cluster of sharp diamond-faceted eternal ice crystals with zero "
        "rock base, featuring a central upright faceted prism flanked by splayed translucent crystal petals in "
        "deep sapphire-blue fading to brilliant frost-cyan at the tips, gleaming with razor-crisp white specular "
        "edge highlights and faint delicate wisps of frozen vapour"
    ),
    "material_hau_tho_tinh": (
        "a sturdy geometric cluster of three staggered thick hexagonal prism crystal pillars with flat beveled "
        "six-sided caps, coloured in rich translucent warm amber-ochre and glowing honey-topaz primeval earth "
        "crystal, firmly rooted at the bottom in a small rough dark charcoal-basalt rock bed, shining with bright "
        "warm golden-amber inner radiance and crisp upper-left facet highlights"
    ),
    # pills (items_recipes.json recipes): a small porcelain bottle or pills in a dish, coloured by effect
    "pill_tu_khi_dan": "three pale green pills in a small porcelain dish",
    "pill_thanh_doc_dan": "blue cleansing pills beside a white porcelain bottle",
    "pill_hoi_xuan_dan": "red healing pills glowing warmly",
    "pill_hoang_long_dan": "a golden pill with a dragon pattern",
    "pill_tinh_tam_dan": "a calm white pill on a lotus leaf",
    "pill_truc_co_dan": "a large earth-brown foundation pill with rings",
    "pill_huyet_khi_dan": "a deep crimson pill with a pulse of light",
    "pill_ngung_nguyen_dan": "a golden core pill in a jade box",
    "pill_tay_tuy_dan": "a translucent marrow-washing pill",
    "pill_dien_tho_dan": "a peach-shaped longevity pill",
    "pill_hoa_anh_dan": "a violet pill with a tiny infant glow",
    "pill_hoa_than_dan": "a white pill wreathed in spirit flame",
    # talismans (crafting_talismans.json)
    "talisman_hoa_cau": "a yellow paper talisman with red glyph strokes and a small fireball",
    "talisman_kim_cuong": "a yellow paper talisman with gold strokes and a diamond glint",
    "talisman_than_hanh": "a yellow paper talisman with green strokes and wind lines",
    "talisman_pha_canh": "a yellow paper talisman with violet strokes breaking a barrier",
    # treasures (items_treasures.json)
    "treasure_linh_can_qua": "a millennium fruit glowing with five colours",
    "treasure_dao_an": "a Dao seal of black jade with a glowing rune",
    # công pháp manuals by element
    "cong_phap_": "a bound cultivation manual with a silk cover",
    "diagram_manual": "a half-unrolled silk scroll showing a glowing golden formation diagram of linked circles (a combat formation manual)",
    "cong_phap_kim": "a bound cultivation manual with a pale gold metal cover",
    "cong_phap_moc": "a bound cultivation manual with a jade green cover",
    "cong_phap_thuy": "a bound cultivation manual with a deep blue cover",
    "cong_phap_hoa": "a bound cultivation manual with a vermilion cover",
    "cong_phap_tho": "a bound cultivation manual with an ochre cover",
}


FAMILY = {"metal": "sharp gleaming metal", "body": "sinew, bone and blood-red qi", "force-chaos": "swirling magenta chaos force",
          "soul-song-seal": "ethereal lavender soul light and faint musical notes", "water": "flowing deep blue water",
          "wood": "living jade-green wood and leaves", "fire": "vermilion flame", "thunder": "crackling violet lightning",
          "earth": "heavy ochre stone", "general": "a warm golden aura", "wind": "pale mint wind streaks",
          "blade": "keen cold sword light", "ice": "pale cyan frost"}


def named_subjects():
    d = json.load(open(os.path.join(ROOT, "assets", "data", "items_named.json"), encoding="utf-8"))["named"]
    out = {}
    for t in d:
        base = SUBJECT.get("artifact_" + str(t["base"]), "a cultivation artifact")
        title = str(t["name"]).split(" (")[0]
        out["named_" + str(t["id"])] = ("a legendary unique treasure named '%s': %s, richly ornamented and finer than any "
                                        "common one, wreathed in %s") % (title, base, FAMILY.get(str(t.get("family", "")), "a golden aura"))
    return out


SUBJECT.update(named_subjects())


def paint(key, force=False):
    full = os.path.join(OUT, key + ".png")
    if not force and os.path.exists(full):
        return key, "skip"
    text = STYLE % SUBJECT[key]
    body = json.dumps({"model": MODEL, "prompt": text, "n": 1, "size": SIZE, "quality": QUALITY}).encode()
    req = urllib.request.Request("https://api.openai.com/v1/images/generations", data=body, headers={
        "Authorization": "Bearer " + os.environ["OPENAI_API_KEY"], "Content-Type": "application/json"})
    for attempt in range(3):
        try:
            r = json.load(urllib.request.urlopen(req, timeout=600))
            break
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503) and attempt < 2:
                time.sleep(20 * (attempt + 1))
                continue
            return key, "HTTP %d %s" % (e.code, e.read().decode()[:300])
        except Exception as e:
            if attempt < 2:
                continue
            return key, "error %s" % e
    os.makedirs(OUT, exist_ok=True)
    with open(full, "wb") as f:
        f.write(base64.b64decode(r["data"][0]["b64_json"]))
    meta = {
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "prompt": text,
        "usage": r.get("usage"),
    }
    with open(full[:-4] + "-meta.json", "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    return key, "ok"


def parse_args(argv):
    p = argparse.ArgumentParser(description="Generate and install painted 128x128 item icons via OpenAI.")
    p.add_argument("preset", nargs="?", choices=["test", "named-test"], help="Legacy preset (test or named-test).")
    p.add_argument("--only", default="", help="Comma-separated SUBJECT keys to process.")
    p.add_argument("--dry", action="store_true", help="Print selected keys, prompts preview, and estimated cost without calling OpenAI.")
    p.add_argument("--force", action="store_true", help="Repaint selected keys even if master PNG already exists.")
    return p.parse_args(argv)


def resolve_keys(args):
    if args.only:
        raw = [k.strip() for k in args.only.split(",") if k.strip()]
        seen = set()
        keys = []
        missing = []
        for k in raw:
            if k in seen:
                continue
            seen.add(k)
            if k not in SUBJECT:
                missing.append(k)
            else:
                keys.append(k)
        if missing:
            raise SystemExit("Unknown key(s) in --only: " + ", ".join(missing))
        if not keys:
            raise SystemExit("--only produced an empty key list.")
        return keys
    keys = list(SUBJECT)
    if args.preset == "test":
        keys = ["artifact_phi_kiem", "herb_hoa_linh_chi", "material_yeu_dan", "pill_truc_co_dan", "talisman_hoa_cau"]
    elif args.preset == "named-test":
        keys = [k for k in keys if k.startswith("named_")][:4]
    return keys


def main(argv=None):
    args = parse_args(sys.argv[1:] if argv is None else argv)
    keys = resolve_keys(args)
    to_paint = [k for k in keys if args.force or not os.path.exists(os.path.join(OUT, k + ".png"))]
    to_skip = [k for k in keys if k not in to_paint]
    if args.dry:
        est = len(to_paint) * EST_COST_PER_IMAGE
        print(f"DRY RUN: {len(keys)} selected ({len(to_paint)} to paint, {len(to_skip)} existing skipped)")
        print(f"Settings: model={MODEL}, quality={QUALITY}, size={SIZE} -> 128x128 RGB PNG")
        print(f"Estimated OpenAI cost: ${est:.4f} USD (${EST_COST_PER_IMAGE:.3f}/image x {len(to_paint)})")
        print("")
        for i, key in enumerate(keys, 1):
            status = "PAINT (force)" if (args.force and os.path.exists(os.path.join(OUT, key + ".png"))) else (
                "PAINT" if key in to_paint else "SKIP (master exists)")
            prompt = STYLE % SUBJECT[key]
            print(f"[{i:02d}/{len(keys):02d}] {key} [{status}] ({len(SUBJECT[key].split())}w subject)")
            print(f"  prompt: {prompt}")
        return
    print(len(keys), "item icons")
    with concurrent.futures.ThreadPoolExecutor(6) as ex:
        for key, res in ex.map(lambda k: paint(k, force=args.force), keys):
            if res not in ("ok", "skip"):
                print(key, res, flush=True)
    os.makedirs(GAME, exist_ok=True)
    install_keys = keys if args.only else list(SUBJECT)
    n = 0
    for key in install_keys:
        src = os.path.join(OUT, key + ".png")
        if os.path.exists(src):
            Image.open(src).convert("RGB").resize((128, 128), Image.LANCZOS).save(os.path.join(GAME, key + ".png"))
            n += 1
    print("installed", n)


if __name__ == "__main__":
    main()
