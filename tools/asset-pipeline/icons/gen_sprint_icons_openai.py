"""Direct OpenAI API icon sprint generator, QC sheet builder, and installer.

Generates, visually QCs, and installs the 105 sprint icons:
  - 30 cloned Combat Arts (masters -> ai/openai/art/<art_id>_0.png)
  - 10 cloned Artifact Weapon Bases (masters -> ai/openai/items/artifact_<base_id>.png)
  - 65 missing Named Items (masters -> ai/openai/items/named_<item_id>.png)

Strictly enforces model="gpt-image-2", quality="low", size="1024x1024",
output_format="png", background="opaque", matching openai_batch_icons.py and
openai_batch_redo.py. Resolves OPENAI_API_KEY in-memory via _resolve_api_key()
and NEVER prints or logs the key.

Usage (repo root):
  python -I tools/asset-pipeline/icons/gen_sprint_icons_openai.py paint [--dry] [--force] [--only id1,id2] [--workers 8]
  python -I tools/asset-pipeline/icons/gen_sprint_icons_openai.py qc
  python -I tools/asset-pipeline/icons/gen_sprint_icons_openai.py install [--only id1,id2]
  python -I tools/asset-pipeline/icons/gen_sprint_icons_openai.py verify
"""
from __future__ import annotations

import argparse
import base64
from collections import defaultdict
import concurrent.futures
import hashlib
import json
import math
from pathlib import Path
import sys
import threading
import time
from typing import Any
import urllib.error
import urllib.request

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
GOOGLE_SUB = ROOT / "tools" / "asset-pipeline" / "google_sub"
QC_DIR = GOOGLE_SUB / "qc"

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(GOOGLE_SUB))

from openai_batch_icons import (  # type: ignore  # noqa: E402
    ART_STYLE,
    ARTS_SUBJECTS_FILE,
    ITEM_STYLE,
    MASTERS_ART_DIR,
    MASTERS_ITEM_DIR,
    NAMED_CREATIVE_FILE,
    RARITY_GLOW,
    _lower_lead,
    _resolve_api_key,
)
from manifest_missing import HUE_MAP, _art_hue_key, english_title  # type: ignore  # noqa: E402

MODEL = "gpt-image-2"
QUALITY = "low"
SIZE = "1024x1024"
OUTPUT_FORMAT = "png"
BACKGROUND = "opaque"
API_URL = "https://api.openai.com/v1/images/generations"

# Published OpenAI gpt-image-2 / image token rates (non-batch direct API):
# ~$0.01/img at 1024x1024 low (approx $30/1M image output tokens + $5/1M text input tokens)
DIRECT_IMAGE_OUT_USD_PER_M = 30.0
DIRECT_TEXT_IN_USD_PER_M = 5.0

TARGET_ARTS: tuple[str, ...] = (
    "abacus-coin-barrage",
    "aloud-verse-chime",
    "blazing-heaven-cut",
    "blood-ink-edict",
    "boiling-wake-harpoon",
    "canal-skiff-omen",
    "cavalry-lance-charge",
    "cold-geese-sword",
    "ember-quench-blood-sabre",
    "evening-market-fan",
    "ferry-anchor-strike",
    "fire-silk-needle",
    "frost-sand-needle",
    "frost-tomb-seal",
    "grave-lining-curse",
    "hunters-volley",
    "meltwater-ice-sword",
    "mind-blanking-ink-curse",
    "oath-sluice-seal",
    "pack-fang-pounce",
    "quick-flaw-strike",
    "rain-veil-sword-cut",
    "roadside-snap-palm",
    "sun-stele-verdict",
    "tally-sack-stash",
    "tidal-surge-immersion",
    "unbroken-shao-note",
    "vault-shears-snip",
    "vermilion-brushstroke",
    "white-sail-sweep",
)

TARGET_BASES: dict[str, dict[str, str]] = {
    "ban_tinh": {
        "title": "Bronze-Bound Abacus",
        "pose_and_angle": "tilted slightly right in crisp three-quarter view",
        "subject": "a sturdy rectangular counting abacus of dark aged rosewood framed with riveted brass corner brackets, fitted with slender iron rods and smooth polished boxwood and brass beads",
    },
    "bua_ren": {
        "title": "Forged Smithing Hammer",
        "pose_and_angle": "angled diagonally from lower left to upper right in three-quarter view",
        "subject": "a heavy flat-faced blacksmith forging hammer with a soot-darkened octagonal forged iron head, beveled striking face, and oiled hardwood handle wrapped near the grip in worn leather",
    },
    "but_long": {
        "title": "Spirit Calligraphy Brush",
        "pose_and_angle": "leaning diagonally from lower left to upper right in three-quarter view",
        "subject": "a slender traditional calligraphy brush with a dark mottled bamboo shaft, a turned pale-jade ferrule collar, and a neat pointed tuft of dark wolf-hair bristles",
    },
    "chuong_rong": {
        "title": "Hollow Dragon Bell",
        "pose_and_angle": "suspended upright in balanced three-quarter view",
        "subject": "a stout hollow cast-bronze dragon bell with flared rim, raised cloud-scroll bands around its dark patinated body, and a coiled twin-dragon suspension loop at the crown",
    },
    "con": {
        "title": "Iron-Shod Fighting Staff",
        "pose_and_angle": "angled cleanly corner-to-corner from lower left to upper right",
        "subject": "a long straight martial fighting staff of dense dark red-oak hardwood, reinforced at both ends with hammered iron ferrules and ringed brass bands along the centre grip",
    },
    "cung": {
        "title": "Horn-and-Sinew Recurve Bow",
        "pose_and_angle": "presented upright in dynamic three-quarter profile facing right",
        "subject": "a classic East Asian composite recurve bow laminated from dark water-buffalo horn and wrapped birch-bark limbs, braced with a taut braided hemp bowstring and rawhide-bound central grip",
    },
    "keo_cat": {
        "title": "Forged Vault Shears",
        "pose_and_angle": "angled diagonally with blades slightly parted in three-quarter view",
        "subject": "a heavy pair of traditional forged black-iron tailor and vault shears with thick leaf-shaped steel blades, a stout brass pivot rivet, and looped wrought-iron finger rings",
    },
    "quat_so": {
        "title": "Pleated Ledger Fan",
        "pose_and_angle": "held half-open tilted gently right in three-quarter view",
        "subject": "a crisp folding fan with dark lacquered bamboo ribs and stiff pleated pale-cream silk leaves edged with fine dark-brown binding trim and a simple brass pivot pin",
    },
    "sao_do": {
        "title": "Iron-Ferruled Ferry Pole",
        "pose_and_angle": "angled diagonally corner-to-corner from lower left to upper right",
        "subject": "a long weathered river ferrying pole of dark seasoned ironwood bound with tarred hemp lashings, tipped at one end with a forged iron punting prong and blunt mooring hook",
    },
    "thuong": {
        "title": "Crimson-Tasseled Leaf Spear",
        "pose_and_angle": "angled diagonally from lower left to upper right in crisp three-quarter view",
        "subject": "a classic leaf-bladed steel spear with a sharp central ridge and dark iron socket, bound just beneath the blade with a vivid braided crimson horsehair tassel on a dark lacquered ash shaft",
    },
}

TARGET_NAMED_IDS: tuple[str, ...] = (
    "s2a-a1-pear-blossom-frost-veil",
    "s2a-a2-simmer-lid-wood-ward",
    "s2a-a3-counter-thorns-ward",
    "s2a-a4-cornerstone-anchor-ward",
    "s2a-a5-dipper-metal-parry-ward",
    "s2a-a6-spirit-parasol-canopy-ward",
    "s2a-a7-glacier-lock-reserve",
    "s2a-a8-hundred-bell-eaves-reserve",
    "s2a-a9-silence-cadence-robe",
    "s2a-a10-furnace-ash-veil-armour",
    "s2a-a11-blood-debt-shroud",
    "s2a-a12-sun-stele-sanctuary-shield",
    "s2a-a13-grave-omen-veil-robe",
    "s2a-a14-storm-screen-armour",
    "s2a-a15-white-sail-wind-veil",
    "s2c-d1-napping-abbot-tavern-fan",
    "s2c-d1-soaring-crimson-vault-sword",
    "s2c-d1-falling-petal-sunset-blade",
    "s2c-d1-dipper-law-starlight-sword",
    "s2c-d1-black-lacquer-skiff-lantern",
    "s2c-d1-hollow-rib-cipher-needles",
    "s2c-d1-hao-nguyet-silver-mirror",
    "s2c-d1-vermilion-luan-shao-fan",
    "s2c-d2-celadon-steam-bowl",
    "s2c-d2-bitter-pine-flute-pendant",
    "s2c-d2-tide-jasper-pearl-spear",
    "s2c-d2-lingzhi-butterfly-gourd",
    "s2c-d2-spirit-peach-censer",
    "s2c-d2-brook-clear-abacus",
    "s2c-d2-orchid-sanctuary-bell",
    "s2c-d2-duckweed-lotus-blade",
    "s2c-d2-crimson-oasis-bell",
    "s2c-d2-wreck-oil-ferry-lantern",
    "s2c-d2-glacier-snow-zither",
    "s2c-d2-eclipse-bronze-shard",
    "s2c-d2-dusk-marker-blade",
    "s2c-d2-shadow-ledger-brush",
    "s2c-d10-iron-verdict-seal",
    "s2c-d10-iron-verdict-touchstone",
    "s2c-d10-star-plumb-line",
    "s2c-d10-star-plumb-jade",
    "s2c-d11-ferry-current-pole",
    "s2c-d11-ferry-current-cloak",
    "s2c-d11-rain-screen-blade",
    "s2c-d11-rain-screen-pendant",
    "s2c-d12-sulphur-plume-fan",
    "s2c-d12-sulphur-plume-mantle",
    "s2c-d12-jade-reed-chime",
    "s2c-d12-jade-reed-robe",
    "s2c-d12-hidden-string-pick",
    "s2c-d12-hidden-string-bell",
    "s2c-d14-cinnabar-furnace-gourd",
    "s2c-d14-green-dew-herb-satchel",
    "s2c-d14-venom-tasters-jade-vial",
    "s2c-d14-nine-turn-brass-pill-box",
    "s2c-d14-ash-sealed-cooling-poultice",
    "s2c-d14-clear-spirit-dew-phial",
    "s2c-d14-iron-marrow-bone-balm",
    "s2c-d14-smoke-woven-apothecary-belt",
    "s3-d8-pill-fire-tempered-ring",
    "s3-d8-apothecarys-mortar-charm",
    "s3-d8-spirit-dew-trowel",
    "s3-d8-cinnabar-brush-rest",
    "s3-d8-surveyors-array-compass",
    "s3-d8-current-riders-mile-boots",
)


def build_sprint_jobs() -> list[dict[str, Any]]:
    """Build the ordered 105-item job list with prompts, master paths, and install paths."""
    combat = json.loads((ROOT / "assets" / "data" / "combat_library.json").read_text(encoding="utf-8"))
    arts_by_id: dict[str, dict[str, Any]] = combat["arts"]
    arts_subjects: dict[str, str] = json.loads(ARTS_SUBJECTS_FILE.read_text(encoding="utf-8"))

    named_list = json.loads((ROOT / "assets" / "data" / "items_named.json").read_text(encoding="utf-8"))["named"]
    named_by_id: dict[str, dict[str, Any]] = {str(it["id"]): it for it in named_list}
    named_creative: dict[str, dict[str, str]] = json.loads(NAMED_CREATIVE_FILE.read_text(encoding="utf-8"))

    jobs: list[dict[str, Any]] = []

    # 1. 30 Combat Arts
    for aid in TARGET_ARTS:
        if aid not in arts_by_id:
            raise KeyError(f"Art {aid} missing from assets/data/combat_library.json")
        if aid not in arts_subjects:
            raise KeyError(f"Art {aid} missing from {ARTS_SUBJECTS_FILE}")
        rec = arts_by_id[aid]
        hk = _art_hue_key(aid, rec)
        hn, hx = HUE_MAP.get(hk, HUE_MAP["phys"])
        title = english_title(str(rec.get("name", aid)))
        subj = _lower_lead(arts_subjects[aid].strip().rstrip("."))
        prompt = f"{title}: {subj}. " + ART_STYLE.format(hue_name=hn, hex=hx)
        jobs.append({
            "category": "arts",
            "id": aid,
            "key": f"art:{aid}",
            "title": title,
            "hue_key": hk,
            "prompt": prompt,
            "master_path": MASTERS_ART_DIR / f"{aid}_0.png",
            "install_path": ROOT / "assets" / "icons" / "arts" / f"art_{aid.replace('-', '_')}.png",
        })

    # 2. 10 Artifact Weapon Bases
    for bid, spec in TARGET_BASES.items():
        subj = _lower_lead(spec["subject"].strip().rstrip("."))
        pose = _lower_lead(spec["pose_and_angle"].strip().rstrip("., "))
        prompt = ITEM_STYLE.format(
            title=spec["title"],
            subject=subj,
            pose_and_angle=pose,
            rarity_glow=RARITY_GLOW[2],
        )
        jobs.append({
            "category": "bases",
            "id": bid,
            "key": f"base:{bid}",
            "title": spec["title"],
            "prompt": prompt,
            "master_path": MASTERS_ITEM_DIR / f"artifact_{bid}.png",
            "install_path": ROOT / "assets" / "icons" / "items" / f"artifact_{bid}.png",
        })

    # 3. 65 Missing Named Items
    for iid in TARGET_NAMED_IDS:
        if iid not in named_by_id:
            raise KeyError(f"Named item {iid} missing from assets/data/items_named.json")
        if iid not in named_creative:
            raise KeyError(f"Named item {iid} missing from {NAMED_CREATIVE_FILE}")
        rec = named_by_id[iid]
        cb = named_creative[iid]
        title = english_title(str(rec.get("name", iid)))
        grade = int(rec.get("grade", 2))
        rarity = max(1, min(6, int(rec.get("rarity", grade + 1))))
        subj = _lower_lead(cb["subject"].strip().rstrip("."))
        pose = _lower_lead(cb["pose_and_angle"].strip().rstrip("., "))
        prompt = ITEM_STYLE.format(
            title=title,
            subject=subj,
            pose_and_angle=pose,
            rarity_glow=RARITY_GLOW[rarity],
        )
        jobs.append({
            "category": "named",
            "id": iid,
            "key": f"named:{iid}",
            "title": title,
            "rarity": rarity,
            "prompt": prompt,
            "master_path": MASTERS_ITEM_DIR / f"named_{iid}.png",
            "install_path": ROOT / "assets" / "icons" / "items" / f"named_{iid}.png",
        })

    assert len(jobs) == 105, f"Expected 105 jobs, got {len(jobs)}"
    return jobs


def _filter_jobs(jobs: list[dict[str, Any]], only: str) -> list[dict[str, Any]]:
    if not only.strip():
        return jobs
    tokens = [t.strip() for t in only.split(",") if t.strip()]
    wanted = set(tokens)
    matched: list[dict[str, Any]] = []
    matched_tokens: set[str] = set()
    for j in jobs:
        aliases = {
            j["id"],
            j["key"],
            j["master_path"].stem,
            j["install_path"].stem,
        }
        hit = aliases & wanted
        if hit:
            matched.append(j)
            matched_tokens.update(hit)
    unknown = wanted - matched_tokens
    if unknown:
        raise SystemExit(f"Unknown --only selector(s): {', '.join(sorted(unknown))}")
    return matched


def _paint_one(job: dict[str, Any], api_key: str, force: bool, max_retries: int = 5) -> dict[str, Any]:
    master: Path = job["master_path"]
    if not force and master.exists() and master.stat().st_size > 1000:
        return {"key": job["key"], "status": "skip", "text_in": 0, "image_out": 0}

    payload = json.dumps({
        "model": MODEL,
        "prompt": job["prompt"],
        "size": SIZE,
        "quality": QUALITY,
        "n": 1,
        "output_format": OUTPUT_FORMAT,
        "background": BACKGROUND,
    }).encode("utf-8")

    last_err = ""
    for attempt in range(max_retries):
        req = urllib.request.Request(
            API_URL,
            data=payload,
            method="POST",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                body = json.loads(resp.read().decode("utf-8"))
            data_list = body.get("data") or []
            if not data_list or not data_list[0].get("b64_json"):
                raise RuntimeError("Missing data[0].b64_json in OpenAI response")
            img_bytes = base64.b64decode(data_list[0]["b64_json"])
            master.parent.mkdir(parents=True, exist_ok=True)
            tmp = master.with_suffix(".tmp.png")
            tmp.write_bytes(img_bytes)
            tmp.replace(master)

            u = body.get("usage") or {}
            in_d = u.get("input_tokens_details") or {}
            out_d = u.get("output_tokens_details") or {}
            text_in = int(in_d.get("text_tokens", u.get("input_tokens", 0)))
            image_out = int(out_d.get("image_tokens", u.get("output_tokens", 0)))
            return {"key": job["key"], "status": "ok", "text_in": text_in, "image_out": image_out}
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", "replace")[:400]
            last_err = f"HTTP {exc.code}: {err_body}"
            if exc.code in (429, 500, 502, 503, 504) and attempt + 1 < max_retries:
                backoff = min(60.0, 4.0 * (2 ** attempt))
                time.sleep(backoff)
                continue
            return {"key": job["key"], "status": "error", "error": last_err, "text_in": 0, "image_out": 0}
        except Exception as exc:
            last_err = str(exc)
            if attempt + 1 < max_retries:
                time.sleep(min(30.0, 3.0 * (2 ** attempt)))
                continue
            return {"key": job["key"], "status": "error", "error": last_err, "text_in": 0, "image_out": 0}
    return {"key": job["key"], "status": "error", "error": last_err, "text_in": 0, "image_out": 0}


def cmd_paint(args: argparse.Namespace) -> int:
    jobs = _filter_jobs(build_sprint_jobs(), args.only)
    to_paint = [j for j in jobs if args.force or not (j["master_path"].exists() and j["master_path"].stat().st_size > 1000)]
    if args.dry:
        print(f"DRY RUN: {len(jobs)} selected ({len(to_paint)} to paint, {len(jobs) - len(to_paint)} skipped)")
        print(f"Settings: model={MODEL}, quality={QUALITY}, size={SIZE}, format={OUTPUT_FORMAT}, bg={BACKGROUND}")
        print(f"Est. direct API cost: ~${len(to_paint) * 0.01:.2f} USD (@ ~$0.01/img)")
        for sample_cat in ("arts", "bases", "named"):
            samp = next((j for j in jobs if j["category"] == sample_cat), None)
            if samp:
                print(f"\n[{samp['key']}] -> {samp['master_path'].relative_to(ROOT)}")
                print(f"  {samp['prompt']}")
        return 0

    if not to_paint:
        print(f"Nothing to paint: all {len(jobs)} selected masters already exist (use --force to repaint).")
        return 0

    api_key = _resolve_api_key()
    t0 = time.monotonic()
    print(f"Painting {len(to_paint)}/{len(jobs)} icons with {MODEL} (quality={QUALITY}, workers={args.workers})...", flush=True)

    lock = threading.Lock()
    counts = {"ok": 0, "skip": 0, "error": 0}
    tokens = {"text_in": 0, "image_out": 0}
    errors: list[dict[str, Any]] = []
    done = 0

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        futs = [pool.submit(_paint_one, j, api_key, args.force) for j in jobs]
        for fut in concurrent.futures.as_completed(futs):
            res = fut.result()
            with lock:
                done += 1
                st = res["status"]
                counts[st] = counts.get(st, 0) + 1
                tokens["text_in"] += int(res.get("text_in", 0))
                tokens["image_out"] += int(res.get("image_out", 0))
                if st == "error":
                    errors.append(res)
                    print(f"[{done:03d}/{len(jobs):03d}] ERROR {res['key']}: {res.get('error')}", flush=True)
                elif st == "ok" and (done % 10 == 0 or done == len(jobs) or len(to_paint) <= 20):
                    print(f"[{done:03d}/{len(jobs):03d}] painted {res['key']} (ok={counts['ok']}, err={counts['error']})", flush=True)

    dt = time.monotonic() - t0
    usd_out = tokens["image_out"] * DIRECT_IMAGE_OUT_USD_PER_M / 1_000_000
    usd_in = tokens["text_in"] * DIRECT_TEXT_IN_USD_PER_M / 1_000_000
    total_usd = usd_out + usd_in
    print(f"\n=== Paint Summary ({dt:.1f}s) ===")
    print(f"ok={counts['ok']}, skip={counts['skip']}, error={counts['error']}")
    print(f"Tokens: text_in={tokens['text_in']:,}, image_out={tokens['image_out']:,}")
    print(f"Measured Direct API USD estimate: ${total_usd:.4f} (image_out=${usd_out:.4f} + text_in=${usd_in:.4f})")
    return 1 if errors else 0


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in (
        "C:/Windows/Fonts/consola.ttf",
        "C:/Windows/Fonts/arial.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
    ):
        if Path(candidate).exists():
            try:
                return ImageFont.truetype(candidate, size)
            except OSError:
                pass
    return ImageFont.load_default()


def _make_contact_sheet(jobs: list[dict[str, Any]], out_path: Path, cols: int, tile_px: int = 224) -> None:
    rows = math.ceil(len(jobs) / cols)
    pad = 12
    label_h = 34
    header_h = 38
    cell_w = tile_px + pad
    cell_h = tile_px + label_h + pad
    w = cols * cell_w + pad
    h = header_h + rows * cell_h + pad

    sheet = Image.new("RGB", (w, h), (22, 20, 18))
    draw = ImageDraw.Draw(sheet)
    font_hdr = _load_font(18)
    font_lbl = _load_font(12)

    draw.text((pad, 10), f"{out_path.stem} ({len(jobs)} icons — 224px + 48px inset)", fill=(235, 225, 205), font=font_hdr)

    for idx, j in enumerate(jobs):
        r, c = divmod(idx, cols)
        x = pad + c * cell_w
        y = header_h + pad + r * cell_h
        mp: Path = j["master_path"]
        if mp.exists():
            im = Image.open(mp).convert("RGB")
            tile = im.resize((tile_px, tile_px), Image.LANCZOS)
            sheet.paste(tile, (x, y))
            # 48px readability preview in bottom-right corner with subtle 1px divider
            mini = im.resize((48, 48), Image.LANCZOS)
            mx, my = x + tile_px - 50, y + tile_px - 50
            draw.rectangle((mx - 1, my - 1, mx + 48, my + 48), outline=(210, 195, 165))
            sheet.paste(mini, (mx, my))
        else:
            draw.rectangle((x, y, x + tile_px - 1, y + tile_px - 1), fill=(90, 20, 20), outline=(255, 80, 80))
            draw.text((x + 12, y + tile_px // 2), "MISSING", fill=(255, 220, 220), font=font_hdr)

        lbl = f"{idx + 1:02d} {j['id']}"
        if len(lbl) > 30:
            lbl = lbl[:29] + "…"
        draw.text((x + 2, y + tile_px + 4), lbl, fill=(235, 230, 220), font=font_lbl)
        sub = j["title"][:30]
        draw.text((x + 2, y + tile_px + 18), sub, fill=(165, 155, 140), font=font_lbl)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path)
    print(f"Wrote QC contact sheet: {out_path.relative_to(ROOT)} ({sheet.size[0]}x{sheet.size[1]}, {len(jobs)} icons)")


def cmd_qc(_args: argparse.Namespace) -> int:
    jobs = build_sprint_jobs()
    arts = [j for j in jobs if j["category"] == "arts"]
    bases = [j for j in jobs if j["category"] == "bases"]
    named = [j for j in jobs if j["category"] == "named"]

    _make_contact_sheet(arts, QC_DIR / "qc_sprint_arts_30.png", cols=6, tile_px=224)
    _make_contact_sheet(bases, QC_DIR / "qc_sprint_bases_10.png", cols=5, tile_px=240)
    _make_contact_sheet(named[:33], QC_DIR / "qc_sprint_named_65_p1.png", cols=6, tile_px=224)
    _make_contact_sheet(named[33:], QC_DIR / "qc_sprint_named_65_p2.png", cols=6, tile_px=224)
    return 0


def cmd_install(args: argparse.Namespace) -> int:
    jobs = _filter_jobs(build_sprint_jobs(), args.only)
    installed = {"arts": 0, "bases": 0, "named": 0}
    for j in jobs:
        mp: Path = j["master_path"]
        dp: Path = j["install_path"]
        if not mp.exists():
            raise FileNotFoundError(f"Master PNG missing for {j['key']}: {mp}")
        dp.parent.mkdir(parents=True, exist_ok=True)
        with Image.open(mp) as im:
            im.convert("RGB").resize((128, 128), Image.LANCZOS).save(dp)
        installed[j["category"]] += 1
    print(f"Installed {sum(installed.values())} icons (128x128 RGB PNG): {installed}")
    return 0


def cmd_verify(_args: argparse.Namespace) -> int:
    jobs = build_sprint_jobs()
    ok = True

    # 1. Arts uniqueness
    arts_dir = ROOT / "assets" / "icons" / "arts"
    art_pngs = sorted(arts_dir.glob("art_*.png"))
    art_hashes: dict[str, list[str]] = defaultdict(list)
    for p in art_pngs:
        art_hashes[hashlib.md5(p.read_bytes()).hexdigest()].append(p.name)
    art_dups = {h: names for h, names in art_hashes.items() if len(names) > 1}
    print(f"Arts: {len(art_hashes)}/{len(art_pngs)} unique MD5 hashes (dup groups={len(art_dups)})")
    if art_dups or len(art_pngs) != 664:
        ok = False
        for h, names in art_dups.items():
            print(f"  ART DUP {h[:8]}: {names}")

    # 2. Artifact bases uniqueness (both among 32 bases and across all items/)
    items_dir = ROOT / "assets" / "icons" / "items"
    base_pngs = sorted(items_dir.glob("artifact_*.png"))
    base_hashes: dict[str, list[str]] = defaultdict(list)
    for p in base_pngs:
        base_hashes[hashlib.md5(p.read_bytes()).hexdigest()].append(p.name)
    base_dups = {h: names for h, names in base_hashes.items() if len(names) > 1}
    print(f"Artifact bases: {len(base_hashes)}/{len(base_pngs)} unique MD5 hashes (dup groups={len(base_dups)})")
    if base_dups or len(base_pngs) != 32:
        ok = False
        for h, names in base_dups.items():
            print(f"  BASE DUP {h[:8]}: {names}")

    all_item_hashes: dict[str, list[str]] = defaultdict(list)
    for p in sorted(items_dir.glob("*.png")):
        all_item_hashes[hashlib.md5(p.read_bytes()).hexdigest()].append(p.name)
    for bid in TARGET_BASES:
        p = items_dir / f"artifact_{bid}.png"
        h = hashlib.md5(p.read_bytes()).hexdigest()
        if len(all_item_hashes[h]) > 1:
            ok = False
            print(f"  BASE CROSS-DUP {p.name}: {all_item_hashes[h]}")

    # 3. Named items completeness
    named_data = json.loads((ROOT / "assets" / "data" / "items_named.json").read_text(encoding="utf-8"))["named"]
    existing_named = {p.name for p in items_dir.glob("named_*.png")}
    missing_named = [it["id"] for it in named_data if f"named_{it['id']}.png" not in existing_named]
    print(f"Named items: {len(named_data) - len(missing_named)}/{len(named_data)} present (missing={len(missing_named)})")
    if missing_named:
        ok = False
        print(f"  MISSING NAMED: {missing_named[:10]}")

    # 4. Validate all 105 installed sprint PNGs
    bad_files: list[str] = []
    for j in jobs:
        dp: Path = j["install_path"]
        if not dp.exists() or dp.stat().st_size == 0:
            bad_files.append(f"{dp.name}: missing/empty")
            continue
        try:
            with Image.open(dp) as im:
                if im.size != (128, 128) or im.mode != "RGB":
                    bad_files.append(f"{dp.name}: {im.size} {im.mode}")
        except Exception as exc:
            bad_files.append(f"{dp.name}: {exc}")
    print(f"Sprint 105 PNG check: {105 - len(bad_files)}/105 valid 128x128 RGB PNGs")
    if bad_files:
        ok = False
        for bf in bad_files[:10]:
            print(f"  BAD: {bf}")

    print("VERIFY RESULT:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


def main() -> int:
    ap = argparse.ArgumentParser(description="105-icon OpenAI sprint generator, QC builder, and installer.")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_paint = sub.add_parser("paint", help="Paint masters via OpenAI /v1/images/generations (gpt-image-2 low).")
    p_paint.add_argument("--dry", action="store_true")
    p_paint.add_argument("--force", action="store_true")
    p_paint.add_argument("--only", default="")
    p_paint.add_argument("--workers", type=int, default=8)

    sub.add_parser("qc", help="Build labeled QC contact sheets under tools/asset-pipeline/google_sub/qc/.")

    p_inst = sub.add_parser("install", help="Install 128x128 RGB PNGs into assets/icons/{arts,items}/.")
    p_inst.add_argument("--only", default="")

    sub.add_parser("verify", help="Verify 664/664 arts, 32/32 bases, 731/731 named items, and 105 PNGs.")

    args = ap.parse_args()
    if args.cmd == "paint":
        return cmd_paint(args)
    if args.cmd == "qc":
        return cmd_qc(args)
    if args.cmd == "install":
        return cmd_install(args)
    return cmd_verify(args)


if __name__ == "__main__":
    raise SystemExit(main())
