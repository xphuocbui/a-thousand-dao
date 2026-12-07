"""Hand-authored xianxia Heavenly Tribulation (Thiên Kiếp) 2-phase boss portrait pipeline.

Reads design/world/depth/art/portraits/x-tribulation/1.json, assembles each boss's portrait prompt for:
  - Phase 1 (Gathering Storm Vortex): TRIBULATION_PHASE1_STYLE + TRIBULATION_PHASE1_USAGE + entry["phase1_subject"]
    -> master tools/asset-pipeline/portraits/out/authored/x-tribulation/<key>__p1.png
    -> installed assets/portraits/tribulation/<key>.webp (portraits.json["tribulation"] key: <key>)
  - Phase 2 (Manifested Boss Avatar): TRIBULATION_XIANXIA_STYLE + TRIBULATION_USAGE + entry["subject"]
    -> master tools/asset-pipeline/portraits/out/authored/x-tribulation/<key>__p2.png
    -> installed assets/portraits/tribulation/<key>__p2.webp (portraits.json["tribulation"] key: <key>__p2)

Commands:
  prompts                                       write design/world/depth/art/x-tribulation-prompts.md (Phase 1 + Phase 2)
  paint [--phase 1|2|both] [--only k1,k2]       paint masters via OpenAI /v1/images/generations
        [--force] [--dry] [--jobs 6]            into tools/asset-pipeline/portraits/out/authored/x-tribulation/<key>__p{1,2}.png
        [--quality low] [--key-file PATH]
  contact-sheet [--phase 1|2|pair] [--out PATH] build a labeled QA grid (5x3 for 1/2, 3x5 side-by-side pairs for pair)
  install [--phase 1|2|both] [--partial]        convert masters to 1024x1536 WebP (q=90) and update portraits.json["tribulation"]

Default quality is "low" (memory: image-quality-low); API key comes from --key-file or OPENAI_API_KEY
and is never printed or stored in metadata.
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

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
ART = os.path.join(ROOT, "design", "world", "depth", "art")
TRIBULATION_JSON = os.path.join(ART, "portraits", "x-tribulation", "1.json")
PROMPTS_MD = os.path.join(ART, "x-tribulation-prompts.md")
OUT_DIR = os.path.join(HERE, "out", "authored", "x-tribulation")
CONTACT_SHEET_BY_PHASE = {
    "1": os.path.join(OUT_DIR, "contact_sheet_p1.png"),
    "2": os.path.join(OUT_DIR, "contact_sheet_p2.png"),
    "pair": os.path.join(OUT_DIR, "contact_sheet_pairs.png"),
}
TRIBULATION_DIR = os.path.join(ROOT, "assets", "portraits", "tribulation")
PORTRAITS_INDEX = os.path.join(ROOT, "assets", "portraits", "portraits.json")

MODEL = "gpt-image-2"
DEFAULT_QUALITY = "low"
SIZE = "1024x1536"
TARGET_PX = (1024, 1536)
PRICE_BY_QUALITY = {
    "low": 0.01,      # USD estimate per low 1024x1536 image (matches gen_portraits.py / paint_beasts.py)
    "medium": 0.09,   # ~8.7x low output image tokens
    "high": 0.25,
}
REQUIRED_FIELDS = (
    "key",
    "step",
    "name_hv",
    "name_en",
    "main_threat_kind",
    "style",
    "imagined",
    "subject",
    "phase1_imagined",
    "phase1_subject",
)
VALID_STEPS = ("ket_dan_to_nguyen_anh", "nguyen_anh_to_hoa_than")
VALID_THREAT_KINDS = ("body", "qi", "soul")
STEP_LABELS = {
    "ket_dan_to_nguyen_anh": "S1 · Kết Đan -> Nguyên Anh",
    "nguyen_anh_to_hoa_than": "S2 · Nguyên Anh -> Hóa Thần",
}
STEP_SHORT = {
    "ket_dan_to_nguyen_anh": "S1",
    "nguyen_anh_to_hoa_than": "S2",
}

# Phase 1: Gathering storm-sky vortex / celestial tempest phenomenon (harmonized with TRIBULATION_XIANXIA_STYLE).
TRIBULATION_PHASE1_STYLE = (
    "A single painted Heavenly Tribulation (Thiên Kiếp) Phase-1 gathering storm sky-vortex illustration for a "
    "historical grand-strategy game set in an original Chinese cultivation (xianxia) world of immortal cultivators. "
    "Refined semi-realistic oil painting with visible soft brushwork, in the exact luminous xianxia illustration "
    "style of the game's boss portraits: dramatic ethereal spirit-light key light cutting diagonally from the upper "
    "left, intense glowing elemental energy lighting turbulent dark storm clouds, swirling mist, lightning, skyfire, "
    "frost squalls, and elemental qi motes matching the tribulation's wrath. Monumental, awe-inspiring purely "
    "atmospheric celestial tempest phenomenon — ONLY storm clouds, sky vortexes, lightning, fire, ice, mist, and "
    "orbiting raw elemental shards; never cartoonish, sci-fi, modern, or generic Western fantasy. Vertical portrait "
    "orientation (1024x1536), with the focal storm vortex eye or elemental phenomenon placed prominently in the "
    "upper half. Strictly zero humanoid figures, zero faces, zero eyes, zero skulls, zero hands, zero silhouettes, "
    "zero armor, zero crowns, zero bells, zero cauldrons, zero scales, zero animals, zero text, zero Chinese or "
    "Vietnamese characters, zero runes or glyphs that resemble letters, zero numbers, zero signatures, zero frames, "
    "zero borders, and zero watermarks."
)

TRIBULATION_PHASE1_USAGE = (
    "How it is used: this is the Phase-1 gathering-storm portrait for one Heavenly Tribulation encounter in the "
    "game's UI, shown vertically inside a carved rosewood and brass encounter frame and cropped tightly into "
    "92-pixel and 36-pixel circular medallions on the FightScreen combat banner and tribulation roster before the "
    "Phase-2 boss avatar manifests. Therefore the storm vortex's glowing focal eye and signature elemental pattern "
    "must sit clearly in the upper half of the frame, boldly separated by high-contrast dramatic lighting against "
    "the darker outer storm clouds, with a single unmistakable palette and elemental motif that reads "
    "instantaneously even at 36-pixel circular crop. Keep the sky purely unformed atmospheric phenomenon with "
    "strictly zero humanoid figures, faces, eyes, skulls, hands, silhouettes, armor, crowns, bells, cauldrons, "
    "scales, animals, mortal bystanders, text, characters, runes, numbers, borders, or decorative frames."
)

# Phase 2: Manifested boss avatar (harmonized with paint_authored.py XIANXIA_STYLE and paint_beasts.py BEAST_XIANXIA_STYLE).
TRIBULATION_XIANXIA_STYLE = (
    "A single painted Heavenly Tribulation (Thiên Kiếp) boss portrait for a historical grand-strategy game set in an "
    "original Chinese cultivation (xianxia) world of immortal cultivators. Refined semi-realistic oil painting with "
    "visible soft brushwork, in the manner of a luminous xianxia illustration: dramatic ethereal spirit-light key "
    "light from the upper left, a crisp glowing elemental rim light tracing the head and upper torso, and a dark "
    "softly blurred painterly background of churning storm clouds, drifting mist, and elemental qi motes matching the "
    "tribulation's wrath. Monumental, awe-inspiring celestial storm manifestation — sovereign avatar, elemental "
    "apparition, or soul phantom — never cartoonish, sci-fi, modern, or generic Western fantasy. Vertical portrait "
    "orientation (1024x1536), with the manifestation filling the frame cleanly and its head, crown, or focal visage "
    "placed prominently in the upper half. Strictly zero text, zero Chinese or Vietnamese characters, zero runes or "
    "glyphs that resemble letters, zero numbers, zero signatures, zero frames, zero borders, and zero watermarks."
)

TRIBULATION_USAGE = (
    "How it is used: this is one Heavenly Tribulation boss's own portrait in the game's UI, shown vertically inside a "
    "carved rosewood and brass encounter frame and cropped tightly into 92-pixel and 36-pixel circular medallions on "
    "the FightScreen combat banner and tribulation roster. Therefore the boss's head, crown, or focal visage and "
    "upper-body silhouette must sit clearly in the upper half of the frame, boldly separated by dramatic rim light "
    "against the darker storm-cloud background, with a single unmistakable silhouette, focal motif, and dominant "
    "palette that reads instantaneously even at 36-pixel circular crop. Keep the tribulation manifestation alone in "
    "frame with zero mortal bystanders and strictly zero text, characters, runes, numbers, borders, or decorative "
    "frames."
)


def parse_phases(phase_arg):
    """Expand --phase ('1', '2', or 'both') into an ordered list of integer phases."""
    if phase_arg == "1":
        return [1]
    if phase_arg == "2":
        return [2]
    if phase_arg == "both":
        return [1, 2]
    raise SystemExit(f"invalid phase: {phase_arg!r}")


def master_png_path(key, phase):
    """Return the master PNG path for a boss key and phase (1 or 2)."""
    return os.path.join(OUT_DIR, f"{key}__p{phase}.png")


def master_meta_path(key, phase):
    """Return the metadata JSON path for a boss key and phase (1 or 2)."""
    return os.path.join(OUT_DIR, f"{key}__p{phase}-meta.json")


def installed_key(key, phase):
    """Return the installed portrait key registered in portraits.json['tribulation']."""
    return key if phase == 1 else f"{key}__p2"


def installed_webp_path(key, phase):
    """Return the installed WebP asset path for a boss key and phase."""
    return os.path.join(TRIBULATION_DIR, installed_key(key, phase) + ".webp")


def subject_for_phase(entry, phase):
    """Return the subject prompt text for phase 1 or phase 2."""
    return entry["phase1_subject"] if phase == 1 else entry["subject"]


def load_bosses():
    """Load and validate all Heavenly Tribulation boss prompt records from x-tribulation/1.json."""
    with open(TRIBULATION_JSON, encoding="utf-8") as fh:
        data = json.load(fh)
    bosses = data.get("bosses", [])
    if not bosses:
        raise SystemExit(f"no bosses found in {TRIBULATION_JSON}")
    seen = set()
    for idx, entry in enumerate(bosses, 1):
        for field in REQUIRED_FIELDS:
            val = entry.get(field)
            if not isinstance(val, str) or not val.strip():
                raise SystemExit(f"entry #{idx} ({entry.get('key', '?')}) missing or empty field: {field}")
        key = entry["key"]
        if key in seen:
            raise SystemExit(f"duplicate boss key in {TRIBULATION_JSON}: {key}")
        seen.add(key)
        if entry["step"] not in VALID_STEPS:
            raise SystemExit(f"entry #{idx} ({key}) invalid step: {entry['step']}")
        if entry["main_threat_kind"] not in VALID_THREAT_KINDS:
            raise SystemExit(f"entry #{idx} ({key}) invalid main_threat_kind: {entry['main_threat_kind']}")
        if entry["style"] != "xianxia_tribulation":
            raise SystemExit(f"entry #{idx} ({key}) expected style='xianxia_tribulation', got {entry['style']!r}")
    return bosses


def assemble_prompt(entry, phase=2):
    """Assemble the complete prompt sent to OpenAI for one tribulation boss entry and phase."""
    if phase == 1:
        return TRIBULATION_PHASE1_STYLE + "\n\n" + TRIBULATION_PHASE1_USAGE + "\n\n" + entry["phase1_subject"]
    if phase == 2:
        return TRIBULATION_XIANXIA_STYLE + "\n\n" + TRIBULATION_USAGE + "\n\n" + entry["subject"]
    raise ValueError(f"unsupported phase: {phase!r}")


def resolve_api_key(key_file):
    """Resolve OpenAI API key from --key-file (if given) or OPENAI_API_KEY. Never prints the key."""
    if key_file:
        if not os.path.exists(key_file):
            raise SystemExit(f"API key file not found: {key_file}")
        with open(key_file, encoding="utf-8") as fh:
            key = fh.read().strip()
        if not key:
            raise SystemExit(f"API key file is empty: {key_file}")
        return key
    key = os.environ.get("OPENAI_API_KEY", "").strip()
    if not key:
        raise SystemExit("OpenAI API key not provided: pass --key-file PATH or set OPENAI_API_KEY")
    return key


def cmd_prompts(_args):
    """Generate design/world/depth/art/x-tribulation-prompts.md with both Phase-1 and Phase-2 prompts."""
    bosses = load_bosses()
    s1_count = sum(1 for b in bosses if b["step"] == "ket_dan_to_nguyen_anh")
    s2_count = sum(1 for b in bosses if b["step"] == "nguyen_anh_to_hoa_than")
    lines = [
        "# Assembled Heavenly Tribulation Boss Portrait Prompts: x-tribulation (2 Visual Phases)",
        "",
        "Generated by `tools/asset-pipeline/portraits/paint_tribulation.py prompts` from "
        "`design/world/depth/art/portraits/x-tribulation/1.json`.",
        f"Total Heavenly Tribulation bosses: **{len(bosses)}** (`{s1_count}` Step-1 `ket_dan_to_nguyen_anh` + "
        f"`{s2_count}` Step-2 `nguyen_anh_to_hoa_than`), **{len(bosses) * 2} total portraits** across 2 visual phases:",
        "",
        "- **Phase 1 — Gathering Storm Vortex** (`<key>__p1.png` -> `assets/portraits/tribulation/<key>.webp`): "
        "`TRIBULATION_PHASE1_STYLE + \"\\n\\n\" + TRIBULATION_PHASE1_USAGE + \"\\n\\n\" + phase1_subject`.",
        "- **Phase 2 — Manifested Boss Avatar** (`<key>__p2.png` -> `assets/portraits/tribulation/<key>__p2.webp`): "
        "`TRIBULATION_XIANXIA_STYLE + \"\\n\\n\" + TRIBULATION_USAGE + \"\\n\\n\" + subject`.",
        "",
        "## Phase 1 Style Block (`TRIBULATION_PHASE1_STYLE`)",
        "",
        TRIBULATION_PHASE1_STYLE,
        "",
        "## Phase 1 Usage Block (`TRIBULATION_PHASE1_USAGE`)",
        "",
        TRIBULATION_PHASE1_USAGE,
        "",
        "## Phase 2 Style Block (`TRIBULATION_XIANXIA_STYLE`)",
        "",
        TRIBULATION_XIANXIA_STYLE,
        "",
        "## Phase 2 Usage Block (`TRIBULATION_USAGE`)",
        "",
        TRIBULATION_USAGE,
        "",
        "---",
        "",
    ]
    for idx, b in enumerate(bosses, 1):
        p1_wc = len(b["phase1_subject"].split())
        p2_wc = len(b["subject"].split())
        lines += [
            f"## {idx:02d}. {b['name_hv']} (`{b['key']}`) — {b['name_en']}",
            "",
            f"- **Step:** `{b['step']}` ({STEP_LABELS[b['step']]})",
            f"- **Main Threat Kind:** `{b['main_threat_kind']}`",
            f"- **Style:** `{b['style']}`",
            f"- **Word Counts:** Phase 1 `{p1_wc}w` · Phase 2 `{p2_wc}w`",
            "",
            f"### Phase 1 — Gathering Storm Vortex (`{b['key']}__p1.png` -> `{b['key']}.webp`)",
            "",
            f"*Imagined (not sent):* {b['phase1_imagined']}",
            "",
            b["phase1_subject"],
            "",
            f"### Phase 2 — Manifested Boss Avatar (`{b['key']}__p2.png` -> `{b['key']}__p2.webp`)",
            "",
            f"*Imagined (not sent):* {b['imagined']}",
            "",
            b["subject"],
            "",
        ]
    os.makedirs(os.path.dirname(PROMPTS_MD), exist_ok=True)
    with open(PROMPTS_MD, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))
    print(
        f"wrote {os.path.relpath(PROMPTS_MD, ROOT)}: "
        f"{len(bosses)} tribulation bosses ({len(bosses) * 2} prompts: {len(bosses)} Phase 1 + {len(bosses)} Phase 2)"
    )
    return 0


def paint_one(entry, phase, quality, force, api_key):
    """Call OpenAI /v1/images/generations for one boss phase and save PNG + meta JSON."""
    key = entry["key"]
    tag = f"{key}__p{phase}"
    dst = master_png_path(key, phase)
    if os.path.exists(dst) and not force:
        return tag, "skip"
    prompt = assemble_prompt(entry, phase=phase)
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
            return tag, f"HTTP {exc.code} {msg}"
        except Exception as exc:
            if attempt < 2:
                time.sleep(10 * (attempt + 1))
                continue
            return tag, f"error {exc}"
    raw = base64.b64decode(resp["data"][0]["b64_json"])
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(dst, "wb") as fh:
        fh.write(raw)
    meta = {
        "key": key,
        "phase": phase,
        "installed_key": installed_key(key, phase),
        "step": entry["step"],
        "main_threat_kind": entry["main_threat_kind"],
        "prompt": prompt,
        "model": MODEL,
        "quality": quality,
        "size": SIZE,
        "usage": resp.get("usage"),
    }
    with open(master_meta_path(key, phase), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(meta, fh, ensure_ascii=False, indent=1)
    return tag, "ok"


def cmd_paint(args):
    """Paint all (or --only) tribulation bosses for --phase via OpenAI, or validate and report on --dry."""
    bosses = load_bosses()
    phases = parse_phases(args.phase)
    by_key = {b["key"]: b for b in bosses}
    if args.only:
        wanted = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in wanted if k not in by_key]
        if unknown:
            raise SystemExit(f"unknown boss key(s) in --only: {', '.join(unknown)}")
        selected = [by_key[k] for k in wanted]
    else:
        selected = bosses

    jobs = [(b, phase) for phase in phases for b in selected]
    todo = [
        (b, phase) for b, phase in jobs
        if args.force or not os.path.exists(master_png_path(b["key"], phase))
    ]
    todo_set = {(b["key"], phase) for b, phase in todo}
    unit_price = PRICE_BY_QUALITY[args.quality]
    est_cost = len(todo) * unit_price
    print(
        f"x-tribulation (phase={args.phase}): {len(jobs)} selected, {len(todo)} to paint "
        f"(model={MODEL}, quality={args.quality}, size={SIZE}, est=${est_cost:.2f})"
    )

    if args.dry:
        for phase in phases:
            lo, hi = (95, 135) if phase == 1 else (90, 140)
            subj_wcs = [len(subject_for_phase(b, phase).split()) for b in selected]
            full_wcs = [len(assemble_prompt(b, phase=phase).split()) for b in selected]
            out_of_range = [
                (b["key"], len(subject_for_phase(b, phase).split()))
                for b in selected
                if not (lo <= len(subject_for_phase(b, phase).split()) <= hi)
            ]
            p_todo = sum(1 for b in selected if (b["key"], phase) in todo_set)
            print(
                f"dry-run validation OK [Phase {phase}]: {len(selected)}/{len(bosses)} bosses ready "
                f"({p_todo} to paint, {len(selected) - p_todo} existing) | "
                f"subject words min={min(subj_wcs)} avg={sum(subj_wcs)/len(subj_wcs):.1f} max={max(subj_wcs)} | "
                f"assembled words min={min(full_wcs)} max={max(full_wcs)}"
            )
            if out_of_range:
                print(
                    f"WARNING [Phase {phase}]: subject word count outside {lo}-{hi}: "
                    + ", ".join(f"{k}({w}w)" for k, w in out_of_range)
                )
            for b in selected:
                status = "paint" if (b["key"], phase) in todo_set else "skip (exists)"
                wc = len(subject_for_phase(b, phase).split())
                out_name = os.path.basename(master_png_path(b["key"], phase))
                print(
                    f"  - {out_name:31s} [P{phase}|{STEP_SHORT[b['step']]}|{b['main_threat_kind']:4s}] "
                    f"{wc:3d}w  {status}  ({b['name_hv']} / {b['name_en']})"
                )
        return 0

    api_key = resolve_api_key(args.key_file)
    os.makedirs(OUT_DIR, exist_ok=True)
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
        for tag, res in ex.map(lambda job: paint_one(job[0], job[1], args.quality, args.force, api_key), todo):
            print(f"tribulation {tag} {res}", flush=True)
            if res not in ("ok", "skip"):
                failures.append((tag, res))
    if failures:
        print(f"FAILED ({len(failures)}): " + ", ".join(f"{k}: {r}" for k, r in failures), file=sys.stderr)
        return 1
    return 0


def _load_font(size):
    """Load a crisp sans/mono TrueType font if installed, else fall back to Pillow default."""
    candidates = [
        "C:/Windows/Fonts/consola.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arial.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def _paste_tile(sheet, draw, src, x, y, tile_w, tile_h, missing_font, missing_msg="MISSING"):
    """Paste a resized portrait PNG tile or draw a labeled missing placeholder; return 1 if present else 0."""
    if os.path.exists(src):
        img = Image.open(src).convert("RGB").resize((tile_w, tile_h), Image.LANCZOS)
        sheet.paste(img, (x, y))
        return 1
    draw.rectangle([x, y, x + tile_w - 1, y + tile_h - 1], fill=(38, 24, 30), outline=(140, 56, 70), width=2)
    bbox = draw.textbbox((0, 0), missing_msg, font=missing_font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text((x + (tile_w - tw) // 2, y + (tile_h - th) // 2), missing_msg, fill=(215, 130, 140), font=missing_font)
    return 0


def cmd_contact_sheet(args):
    """Build a labeled QA grid PNG: 5x3 for phase 1 or 2, or 3x5 side-by-side [P1 | P2] pairs."""
    bosses = load_bosses()
    phase_mode = args.phase
    out_path = os.path.abspath(args.out) if args.out else CONTACT_SHEET_BY_PHASE[phase_mode]
    os.makedirs(os.path.dirname(out_path), exist_ok=True)

    if phase_mode in ("1", "2"):
        phase_num = int(phase_mode)
        cols, rows = 5, 3
        tile_w, tile_h = 368, 552   # exact 2:3 ratio matching 1024x1536
        label_h = 38
        gap = 20
        margin = 28

        sheet_w = margin * 2 + cols * tile_w + (cols - 1) * gap
        sheet_h = margin * 2 + rows * (tile_h + label_h) + (rows - 1) * gap
        sheet = Image.new("RGB", (sheet_w, sheet_h), (18, 18, 22))
        draw = ImageDraw.Draw(sheet)
        font = _load_font(18)
        missing_font = _load_font(24)

        found = 0
        for idx, b in enumerate(bosses[: cols * rows]):
            r, c = divmod(idx, cols)
            x = margin + c * (tile_w + gap)
            y = margin + r * (tile_h + label_h + gap)
            src = master_png_path(b["key"], phase_num)
            found += _paste_tile(sheet, draw, src, x, y, tile_w, tile_h, missing_font, f"MISSING P{phase_num}")

            draw.rectangle([x, y + tile_h, x + tile_w - 1, y + tile_h + label_h - 1], fill=(28, 28, 34))
            label = f"{b['key']} [P{phase_num}]"
            bbox = draw.textbbox((0, 0), label, font=font)
            lw, lh = bbox[2] - bbox[0], bbox[3] - bbox[1]
            draw.text(
                (x + (tile_w - lw) // 2, y + tile_h + (label_h - lh) // 2 - 1),
                label,
                fill=(232, 228, 218),
                font=font,
            )

        sheet.save(out_path, "PNG")
        print(
            f"wrote contact sheet {os.path.relpath(out_path, ROOT)} "
            f"(phase={phase_mode}, {sheet_w}x{sheet_h}, {found}/{len(bosses)} masters present)"
        )
        return 0

    # Paired 3-column x 5-row grid showing [Phase 1 | Phase 2] side-by-side for all 15 bosses.
    cols, rows = 3, 5
    tile_w, tile_h = 280, 420   # exact 2:3 ratio matching 1024x1536
    inner_gap = 6
    cell_w = tile_w * 2 + inner_gap
    label_h = 38
    gap_x = 24
    gap_y = 20
    margin = 28

    sheet_w = margin * 2 + cols * cell_w + (cols - 1) * gap_x
    sheet_h = margin * 2 + rows * (tile_h + label_h) + (rows - 1) * gap_y
    sheet = Image.new("RGB", (sheet_w, sheet_h), (18, 18, 22))
    draw = ImageDraw.Draw(sheet)
    font = _load_font(18)
    badge_font = _load_font(14)
    missing_font = _load_font(22)

    found_p1 = 0
    found_p2 = 0
    for idx, b in enumerate(bosses[: cols * rows]):
        r, c = divmod(idx, cols)
        x = margin + c * (cell_w + gap_x)
        y = margin + r * (tile_h + label_h + gap_y)

        p1_x = x
        p2_x = x + tile_w + inner_gap
        found_p1 += _paste_tile(
            sheet, draw, master_png_path(b["key"], 1), p1_x, y, tile_w, tile_h, missing_font, "MISSING P1"
        )
        found_p2 += _paste_tile(
            sheet, draw, master_png_path(b["key"], 2), p2_x, y, tile_w, tile_h, missing_font, "MISSING P2"
        )

        # Subtle P1 / P2 corner badges in top-left of each half-tile.
        for bx, tag in ((p1_x, "P1"), (p2_x, "P2")):
            draw.rectangle([bx + 6, y + 6, bx + 38, y + 26], fill=(18, 18, 22))
            draw.text((bx + 12, y + 8), tag, fill=(236, 214, 152), font=badge_font)

        draw.rectangle([x, y + tile_h, x + cell_w - 1, y + tile_h + label_h - 1], fill=(28, 28, 34))
        label = f"{b['key']}  (P1 | P2)"
        bbox = draw.textbbox((0, 0), label, font=font)
        lw, lh = bbox[2] - bbox[0], bbox[3] - bbox[1]
        draw.text(
            (x + (cell_w - lw) // 2, y + tile_h + (label_h - lh) // 2 - 1),
            label,
            fill=(232, 228, 218),
            font=font,
        )

    sheet.save(out_path, "PNG")
    print(
        f"wrote contact sheet {os.path.relpath(out_path, ROOT)} "
        f"(phase=pair, {sheet_w}x{sheet_h}, P1={found_p1}/{len(bosses)}, P2={found_p2}/{len(bosses)})"
    )
    return 0


def cmd_install(args):
    """Convert painted boss PNG masters (Phase 1 -> <key>.webp, Phase 2 -> <key>__p2.webp) and update portraits.json."""
    bosses = load_bosses()
    phases = parse_phases(args.phase)
    expected = [(b, phase) for phase in phases for b in bosses]
    missing = [
        f"{b['key']}__p{phase}.png"
        for b, phase in expected
        if not os.path.exists(master_png_path(b["key"], phase))
    ]
    if missing and not args.partial:
        raise SystemExit(
            f"missing {len(missing)}/{len(expected)} painted boss master(s) in {os.path.relpath(OUT_DIR, ROOT)}: "
            + ", ".join(missing)
        )
    present = [(b, phase) for b, phase in expected if os.path.exists(master_png_path(b["key"], phase))]
    os.makedirs(TRIBULATION_DIR, exist_ok=True)
    total_bytes = 0
    installed_keys = []
    for b, phase in present:
        src = master_png_path(b["key"], phase)
        dst = installed_webp_path(b["key"], phase)
        img = Image.open(src).convert("RGB")
        if img.size != TARGET_PX:
            img = img.resize(TARGET_PX, Image.LANCZOS)
        img.save(dst, "WEBP", quality=90, method=6)
        total_bytes += os.path.getsize(dst)
        installed_keys.append(installed_key(b["key"], phase))

    with open(PORTRAITS_INDEX, encoding="utf-8") as fh:
        idx = json.load(fh)
    # Preserve portraits.json["type"] and portraits.json["cast"] untouched; only update "tribulation".
    existing_trib = set(idx.get("tribulation", []))
    idx["tribulation"] = sorted(existing_trib | set(installed_keys))
    with open(PORTRAITS_INDEX, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(json.dumps(idx, ensure_ascii=False, indent=1))
    print(
        f"installed {len(installed_keys)} tribulation portrait(s) ({total_bytes / 1e6:.2f} MB) -> "
        f"{os.path.relpath(TRIBULATION_DIR, ROOT)}; portraits.json tribulation={len(idx['tribulation'])}"
    )
    return 0


def build_parser():
    parser = argparse.ArgumentParser(
        description="Heavenly Tribulation (Thiên Kiếp) 2-phase boss portrait prompt & paint pipeline (x-tribulation)."
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("prompts", help="Write design/world/depth/art/x-tribulation-prompts.md (Phase 1 + Phase 2).")

    p_paint = sub.add_parser("paint", help="Paint boss masters via OpenAI /v1/images/generations.")
    p_paint.add_argument(
        "--phase",
        choices=("1", "2", "both"),
        default="both",
        help="Which visual phase(s) to paint: 1 (storm vortex), 2 (boss avatar), or both (default: both).",
    )
    p_paint.add_argument("--only", default="", help="Comma-separated list of boss keys to paint.")
    p_paint.add_argument("--force", action="store_true", help="Repaint even if PNG already exists.")
    p_paint.add_argument("--dry", action="store_true", help="Validate and report cost without calling OpenAI.")
    p_paint.add_argument("--jobs", type=int, default=6, help="Concurrent worker threads (default: 6).")
    p_paint.add_argument(
        "--quality",
        choices=("low", "medium", "high"),
        default=DEFAULT_QUALITY,
        help="OpenAI image quality (default: low).",
    )
    p_paint.add_argument(
        "--key-file",
        default="",
        help="Optional path to a text file containing the OpenAI API key (overrides OPENAI_API_KEY).",
    )

    p_cs = sub.add_parser("contact-sheet", help="Build a labeled QA grid PNG (5x3 for 1/2, 3x5 pairs for pair).")
    p_cs.add_argument(
        "--phase",
        choices=("1", "2", "pair"),
        default="pair",
        help="Grid mode: 1 (5x3 Phase 1), 2 (5x3 Phase 2), or pair (3x5 [Phase 1 | Phase 2], default: pair).",
    )
    p_cs.add_argument(
        "--out",
        default="",
        help="Output PNG path (default: contact_sheet_p1.png, contact_sheet_p2.png, or contact_sheet_pairs.png).",
    )

    p_inst = sub.add_parser("install", help="Convert masters to WebP and update assets/portraits/portraits.json.")
    p_inst.add_argument(
        "--phase",
        choices=("1", "2", "both"),
        default="both",
        help="Which visual phase(s) to install: 1 (<key>.webp), 2 (<key>__p2.webp), or both (default: both).",
    )
    p_inst.add_argument("--partial", action="store_true", help="Allow installing when only a subset is painted.")
    return parser


def main():
    args = build_parser().parse_args()
    if args.cmd == "prompts":
        return cmd_prompts(args)
    if args.cmd == "paint":
        return cmd_paint(args)
    if args.cmd == "contact-sheet":
        return cmd_contact_sheet(args)
    if args.cmd == "install":
        return cmd_install(args)
    raise SystemExit(f"unknown command: {args.cmd}")


if __name__ == "__main__":
    sys.exit(main())
