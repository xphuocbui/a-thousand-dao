"""Hand-authored xianxia Spirit Beast (Linh Thú) portrait pipeline (Phase D Art Integration).

Reads design/world/depth/art/portraits/x-beasts/1.json, assembles each beast's portrait prompt
from BEAST_XIANXIA_STYLE + BEAST_USAGE + entry["subject"], and supports three commands:

  prompts                                   write design/world/depth/art/x-beasts-prompts.md for review
  paint [--only k1,k2] [--force] [--dry]    paint masters via OpenAI /v1/images/generations
        [--jobs 6] [--quality low]          into tools/asset-pipeline/portraits/out/authored/x-beasts/<key>.png
  install [--partial]                       convert masters to assets/portraits/cast/<key>.webp (1024x1536, q=90)
                                            and update assets/portraits/portraits.json["cast"]

Default quality is "low" (memory: image-quality-low); API key is resolved in memory from
OPENAI_API_KEY (process env -> Windows HKCU -> HKLM) and never logged or printed.
"""
import argparse
import base64
import concurrent.futures
import json
import os
import sys
import time
import urllib.error
import urllib.request

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
ART = os.path.join(ROOT, "design", "world", "depth", "art")
BEASTS_JSON = os.path.join(ART, "portraits", "x-beasts", "1.json")
PROMPTS_MD = os.path.join(ART, "x-beasts-prompts.md")
OUT_DIR = os.path.join(HERE, "out", "authored", "x-beasts")
CAST_DIR = os.path.join(ROOT, "assets", "portraits", "cast")
PORTRAITS_INDEX = os.path.join(ROOT, "assets", "portraits", "portraits.json")

MODEL = "gpt-image-2"
DEFAULT_QUALITY = "low"
SIZE = "1024x1536"
TARGET_PX = (1024, 1536)
PRICE_BY_QUALITY = {
    "low": 0.01,      # USD estimate per low 1024x1536 image (matches gen_portraits.py PRICE_LOW)
    "medium": 0.09,   # ~8.7x low output image tokens (design/world/depth/art/README.md)
    "high": 0.25,
}
REQUIRED_FIELDS = ("key", "name_hv", "gloss", "species", "realm", "owner_id", "style", "imagined", "subject")

# Harmonized with paint_authored.py XIANXIA_STYLE for visual continuity beside human cast portraits.
BEAST_XIANXIA_STYLE = (
    "A single painted spirit-beast portrait for a historical grand-strategy game set in an original Chinese cultivation "
    "(xianxia) world of immortal cultivators and spirit animals. Refined semi-realistic oil painting with visible soft "
    "brushwork, in the manner of a luminous xianxia illustration: warm or ethereal spirit-light key light from the "
    "upper left, a gentle glowing rim light along fur, feathers, or mane, and a dark softly blurred painterly background "
    "with drifting mist and subtle elemental qi motes matching the beast's nature and habitat. Naturalistic, anatomically "
    "grounded animal form elevated by quiet xianxia majesty and living intelligence in the eyes — never cartoonish, "
    "chibi, anthropomorphic, or a generic Western fantasy monster. Vertical portrait orientation (1024x1536), with the "
    "beast as the sole portrait subject filling the frame cleanly and its head and face placed prominently in the upper "
    "half. Zero human figures, hands, arms, shoulders, or riders anywhere in the image (only natural perches, stone "
    "ledges, water, or a weathered wooden rail or sill where noted). No text, no letters, no runes, no signatures, "
    "no frames, no borders, no watermarks."
)

BEAST_USAGE = (
    "How it is used: this is one spirit beast's own portrait in the game's UI, shown vertically at 112x140 inside a "
    "carved rosewood and brass detail frame, and also cropped tightly into a 48x48 square thumbnail and a 36-pixel "
    "round medallion in rosters, tooltips, and combat banners. Therefore the beast's head, living eyes, and upper-body "
    "silhouette must sit clearly in the upper half of the frame, cleanly separated by light against the darker misty "
    "background, and its defining signature mark must be bold, simple, and unmistakable even at thumbnail size. "
    "Keep the beast alone in frame with zero human figures and zero text, numbers, borders, or decorative frames."
)


def load_beasts():
    """Load and validate all beast prompt records from x-beasts/1.json."""
    with open(BEASTS_JSON, encoding="utf-8") as fh:
        data = json.load(fh)
    beasts = data.get("beasts", [])
    seen = set()
    for idx, entry in enumerate(beasts, 1):
        for field in REQUIRED_FIELDS:
            val = entry.get(field)
            if not isinstance(val, str) or not val.strip():
                raise SystemExit(f"entry #{idx} ({entry.get('key', '?')}) missing or empty field: {field}")
        key = entry["key"]
        if key in seen:
            raise SystemExit(f"duplicate beast key in {BEASTS_JSON}: {key}")
        seen.add(key)
    return beasts


def assemble_prompt(entry):
    """Assemble the complete prompt sent to OpenAI for one beast entry."""
    return BEAST_XIANXIA_STYLE + "\n\n" + BEAST_USAGE + "\n\n" + entry["subject"]


def cmd_prompts(_args):
    """Generate design/world/depth/art/x-beasts-prompts.md for orchestrator review."""
    beasts = load_beasts()
    lines = [
        "# Assembled Spirit Beast Portrait Prompts: x-beasts",
        "",
        "Generated by `tools/asset-pipeline/portraits/paint_beasts.py prompts` from "
        "`design/world/depth/art/portraits/x-beasts/1.json`.",
        f"Total spirit beasts: **{len(beasts)}**. The style block and usage block below are prepended to every "
        "beast's `subject` block when painting (`BEAST_XIANXIA_STYLE + \"\\n\\n\" + BEAST_USAGE + \"\\n\\n\" + subject`).",
        "",
        "## Style Block (`BEAST_XIANXIA_STYLE`)",
        "",
        BEAST_XIANXIA_STYLE,
        "",
        "## Usage Block (`BEAST_USAGE`)",
        "",
        BEAST_USAGE,
        "",
        "---",
        "",
    ]
    for idx, b in enumerate(beasts, 1):
        wc = len(b["subject"].split())
        lines += [
            f"## {idx:02d}. {b['name_hv']} (`{b['key']}`) — {b['gloss']}",
            "",
            f"- **Species:** {b['species']}",
            f"- **Realm:** `{b['realm']}`",
            f"- **Owner:** `{b['owner_id']}`",
            f"- **Style:** `{b['style']}`",
            f"- **Subject word count:** {wc}",
            "",
            f"*Imagined (not sent):* {b['imagined']}",
            "",
            b["subject"],
            "",
        ]
    os.makedirs(os.path.dirname(PROMPTS_MD), exist_ok=True)
    with open(PROMPTS_MD, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))
    print(f"wrote {os.path.relpath(PROMPTS_MD, ROOT)}: {len(beasts)} beast prompts")
    return 0


def _resolve_api_key():
    """Resolve OPENAI_API_KEY in memory (process env -> Windows HKCU -> HKLM)."""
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
                with winreg.OpenKey(hive, subkey) as key_handle:
                    val, _ = winreg.QueryValueEx(key_handle, "OPENAI_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                pass
    except ImportError:
        pass
    return ""


def paint_one(entry, quality, force, api_key):
    """Call OpenAI /v1/images/generations for one beast and save PNG + meta JSON."""
    key = entry["key"]
    dst = os.path.join(OUT_DIR, key + ".png")
    if os.path.exists(dst) and not force:
        return key, "skip"
    prompt = assemble_prompt(entry)
    payload = json.dumps({
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": SIZE,
        "quality": quality,
    }).encode("utf-8")
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=payload,
        headers={
            "Authorization": "Bearer " + api_key,
            "Content-Type": "application/json",
        },
    )
    resp = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=600) as fh:
                resp = json.load(fh)
            break
        except urllib.error.HTTPError as exc:
            msg = exc.read().decode("utf-8", errors="replace")[:300]
            if exc.code in (429, 500, 502, 503) and attempt < 2:
                time.sleep(20 * (attempt + 1))
                continue
            return key, f"HTTP {exc.code} {msg}"
        except Exception as exc:
            if attempt < 2:
                time.sleep(10 * (attempt + 1))
                continue
            return key, f"error {exc}"
    raw = base64.b64decode(resp["data"][0]["b64_json"])
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(dst, "wb") as fh:
        fh.write(raw)
    meta = {
        "key": key,
        "prompt": prompt,
        "model": MODEL,
        "quality": quality,
        "size": SIZE,
        "usage": resp.get("usage"),
    }
    with open(dst[:-4] + "-meta.json", "w", encoding="utf-8", newline="\n") as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=1)
    return key, "ok"


def cmd_paint(args):
    """Paint all (or --only) spirit beasts via OpenAI, or validate and report on --dry."""
    beasts = load_beasts()
    by_key = {b["key"]: b for b in beasts}
    if args.only:
        wanted = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in wanted if k not in by_key]
        if unknown:
            raise SystemExit(f"unknown beast key(s) in --only: {', '.join(unknown)}")
        selected = [by_key[k] for k in wanted]
    else:
        selected = beasts

    todo = [
        b for b in selected
        if args.force or not os.path.exists(os.path.join(OUT_DIR, b["key"] + ".png"))
    ]
    unit_price = PRICE_BY_QUALITY[args.quality]
    est_cost = len(todo) * unit_price
    print(
        f"x-beasts: {len(selected)} selected, {len(todo)} to paint "
        f"(model={MODEL}, quality={args.quality}, size={SIZE}, est=${est_cost:.2f})"
    )

    if args.dry:
        subj_wcs = [len(b["subject"].split()) for b in selected]
        full_wcs = [len(assemble_prompt(b).split()) for b in selected]
        print(
            f"dry-run validation OK: {len(selected)}/{len(beasts)} beasts ready | "
            f"subject words min={min(subj_wcs)} avg={sum(subj_wcs)/len(subj_wcs):.1f} max={max(subj_wcs)} | "
            f"assembled words min={min(full_wcs)} max={max(full_wcs)}"
        )
        for b in selected:
            status = "paint" if b in todo else "skip (exists)"
            print(f"  - {b['key']:12s} [{b['realm']:9s}] {len(b['subject'].split()):3d}w  {status}  ({b['name_hv']} / {b['species']})")
        return 0

    api_key = _resolve_api_key()
    if not api_key:
        raise SystemExit("OPENAI_API_KEY is not set in the environment or Windows registry")

    os.makedirs(OUT_DIR, exist_ok=True)
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
        for key, res in ex.map(lambda b: paint_one(b, args.quality, args.force, api_key), todo):
            print(f"beast {key} {res}", flush=True)
            if res not in ("ok", "skip"):
                failures.append((key, res))
    if failures:
        print(f"FAILED ({len(failures)}): " + ", ".join(f"{k}: {r}" for k, r in failures), file=sys.stderr)
        return 1
    return 0


def cmd_install(args):
    """Convert painted beast PNG masters to 1024x1536 WebP (q=90) and register in portraits.json['cast']."""
    beasts = load_beasts()
    missing = [b["key"] for b in beasts if not os.path.exists(os.path.join(OUT_DIR, b["key"] + ".png"))]
    if missing and not args.partial:
        raise SystemExit(
            f"missing {len(missing)}/{len(beasts)} painted beast master(s) in {os.path.relpath(OUT_DIR, ROOT)}: "
            + ", ".join(missing)
        )
    present = [b for b in beasts if os.path.exists(os.path.join(OUT_DIR, b["key"] + ".png"))]
    os.makedirs(CAST_DIR, exist_ok=True)
    total_bytes = 0
    installed_keys = []
    for b in present:
        src = os.path.join(OUT_DIR, b["key"] + ".png")
        dst = os.path.join(CAST_DIR, b["key"] + ".webp")
        img = Image.open(src).convert("RGB")
        if img.size != TARGET_PX:
            img = img.resize(TARGET_PX, Image.LANCZOS)
        img.save(dst, "WEBP", quality=90, method=6)
        total_bytes += os.path.getsize(dst)
        installed_keys.append(b["key"])

    with open(PORTRAITS_INDEX, encoding="utf-8") as fh:
        idx = json.load(fh)
    existing_cast = set(idx.get("cast", []))
    idx["cast"] = sorted(existing_cast | set(installed_keys))
    with open(PORTRAITS_INDEX, "w", encoding="utf-8", newline="") as fh:
        fh.write(json.dumps(idx, ensure_ascii=False, indent=1))
    print(
        f"installed {len(installed_keys)} beast portrait(s) ({total_bytes / 1e6:.2f} MB) -> "
        f"{os.path.relpath(CAST_DIR, ROOT)}; portraits.json cast={len(idx['cast'])}"
    )
    return 0


def build_parser():
    parser = argparse.ArgumentParser(description="Spirit Beast portrait prompt & paint pipeline (x-beasts).")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("prompts", help="Write design/world/depth/art/x-beasts-prompts.md for review.")

    p_paint = sub.add_parser("paint", help="Paint beast masters via OpenAI /v1/images/generations.")
    p_paint.add_argument("--only", default="", help="Comma-separated list of beast keys to paint.")
    p_paint.add_argument("--force", action="store_true", help="Repaint even if PNG already exists.")
    p_paint.add_argument("--dry", action="store_true", help="Validate and report cost without calling OpenAI.")
    p_paint.add_argument("--jobs", type=int, default=6, help="Concurrent worker threads (default: 6).")
    p_paint.add_argument(
        "--quality",
        choices=("low", "medium", "high"),
        default=DEFAULT_QUALITY,
        help="OpenAI image quality (default: low).",
    )

    p_inst = sub.add_parser("install", help="Convert masters to WebP and update assets/portraits/portraits.json.")
    p_inst.add_argument("--partial", action="store_true", help="Allow installing when only a subset is painted.")
    return parser


def main():
    args = build_parser().parse_args()
    if args.cmd == "prompts":
        return cmd_prompts(args)
    if args.cmd == "paint":
        return cmd_paint(args)
    if args.cmd == "install":
        return cmd_install(args)
    raise SystemExit(f"unknown command: {args.cmd}")


if __name__ == "__main__":
    sys.exit(main())
