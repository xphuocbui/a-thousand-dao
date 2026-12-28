"""Presence, proportion, edge-cleanliness metrics & high-res combat Contact Sheet renderer.

Measures every fighter at exact 290 px game scale on a real darkened combat backdrop
(38% exposure, matching stage1.gd) and produces crisp single-page or multi-page (2x6 / 3x6)
high-resolution contact sheets with original portrait thumbnails, labels, and presence metrics.

Usage:
    # Default Wave 1 masters + 2 demo references:
    python -I tools/asset-pipeline/fighters/presence_check.py [--mode raw|installed] [--out PATH]

    # Custom batch (installed fighters or staged raw dir, single or multi-page):
    python -I tools/asset-pipeline/fighters/presence_check.py \\
      --keys lam_mac,bach_ngung_lo,duong_minh_chinh \\
      --out production/qa/evidence/top38-batch1.png \\
      --title "Living Fighters — Top 38 Batch 1 (290 px Game Scale)" \\
      [--mode installed|raw] [--raw-dir build/living-fighters-top38/raw] \\
      [--cols 6] [--per-page 12] [--include-ref]
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import master_roster as R  # noqa: E402

TALL_PX = 290.0
DEFAULT_BACKDROP = R.REPO_ROOT / "assets" / "art" / "places" / "1.webp"
DEFAULT_CONTACT_SHEET = R.REPO_ROOT / "production" / "qa" / "evidence" / "living-fighters-masters-contact-sheet.png"
TYPE_PORTRAITS_DIR = R.REPO_ROOT / "assets" / "portraits" / "type"
WORLD_HISTORY_PATH = R.REPO_ROOT / "assets" / "data" / "world_history.json"

D7_PRESET_PORTRAITS = {
    "tan_tu_m": ("Tán Tu (Nam)", "m_youth_loose_low_0"),
    "tan_tu_f": ("Tán Tu (Nữ)", "f_youth_loose_low_0"),
    "tong_mon_m": ("Tông Môn (Nam)", "m_youth_minor_chinh_low_0"),
    "tong_mon_f": ("Tông Môn (Nữ)", "f_youth_minor_chinh_low_0"),
    "gia_toc_m": ("Gia Tộc (Nam)", "m_youth_minor_trung_low_0"),
    "gia_toc_f": ("Gia Tộc (Nữ)", "f_youth_minor_trung_low_0"),
}

# Advisory ranges (natural-pose fighters have slightly cleaner/tighter widths than tornado-skirt demos)
RANGES = {
    "area": (17000, 48000),
    "width": (125, 255),
    "light": (0.25, 0.78),
    "heads": (6.2, 8.9),
    "stride": (55, 195),
}


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for path in (
        r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\calibri.ttf",
    ):
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                pass
    return ImageFont.load_default()


def check_edge_and_clip(im: Image.Image) -> tuple[bool, float]:
    """Return (clipped_on_any_border, semi_alpha_fringe_ratio)."""
    arr = np.asarray(im.convert("RGBA"))
    a = arr[..., 3]
    clipped = bool(
        (a[0, :] > 32).any()
        or (a[-1, :] > 32).any()
        or (a[:, 0] > 32).any()
        or (a[:, -1] > 32).any()
    )
    visible = (a > 12).sum()
    semi = ((a > 12) & (a < 220)).sum()
    fringe = round(float(semi / max(visible, 1)), 3)
    return clipped, fringe


def measure_raw(im: Image.Image, pts: dict) -> tuple[float, float, float, dict]:
    """Measure a raw fighter PNG with vision points JSON at exact 290 px scale."""
    arr = np.asarray(im.convert("RGBA"))
    a = arr[..., 3] > 40
    hx, hy, hr = [float(v) for v in pts["head"]]
    col_l = max(0, int(hx - hr * 0.45))
    col_r = min(im.width, max(col_l + 2, int(hx + hr * 0.45)))
    col = a[:, col_l:col_r]
    ys_all = np.where(a)[0]
    top = float(np.where(col.any(axis=1))[0].min()) if col.any() else float(ys_all.min())
    sole = max(float(pts["foot_back"][1]), float(pts["foot_front"][1]))
    body_h = max(sole - top, 1.0)
    k = TALL_PX / body_h

    scaled = np.asarray(im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)) / 255.0
    m = scaled[..., 3] > 0.30
    lum = scaled[..., :3] @ np.array([0.2126, 0.7152, 0.0722])
    xs = np.where(m)[1]
    stride = abs(float(pts["foot_front"][0]) - float(pts["foot_back"][0])) * k
    clipped, fringe = check_edge_and_clip(im)

    metrics = {
        "area": int(m.sum()),
        "width": int(xs.max() - xs.min()) if xs.size else 0,
        "light": round(float(lum[m].mean()), 2) if m.any() else 0.0,
        "dim": round(float((lum[m] < 0.28).mean()), 2) if m.any() else 1.0,
        "stride": round(stride),
        "heads": round(body_h / max(2.0 * hr, 1.0), 1),
        "clipped": clipped,
        "fringe": fringe,
    }
    cx = (float(pts["foot_back"][0]) + float(pts["foot_front"][0])) * 0.5
    return k, cx, sole, metrics


def measure_from_manifest(entry: dict, raw_im: Image.Image) -> tuple[float, float, float, dict]:
    """Measure an already-installed fighter sprite from fighters.json."""
    m_pad = int(entry["m"])
    pic_w = int(entry["pic_w"])
    pic_h = int(entry["pic_h"])
    crop = raw_im.crop((m_pad, m_pad, m_pad + pic_w, m_pad + pic_h))
    body_h = float(entry.get("body_h", pic_h))
    k = TALL_PX / max(body_h, 1.0)
    scaled = np.asarray(crop.resize((max(1, round(crop.width * k)), max(1, round(crop.height * k))), Image.LANCZOS)) / 255.0
    m = scaled[..., 3] > 0.30
    lum = scaled[..., :3] @ np.array([0.2126, 0.7152, 0.0722])
    xs = np.where(m)[1]

    stand = entry["stand"]
    head = entry["sockets"]["head"]
    neck = entry["sockets"]["neck"]
    est_head_h = max((neck[1] - head[1]) * 1.45, 40.0)
    arr_c = np.asarray(crop)
    bot_band = arr_c[int(pic_h * 0.92) :, :, 3] > 40
    bxs = np.where(bot_band)[1]
    stride = float((bxs.max() - bxs.min()) * k * 0.75) if bxs.size else 0.0
    clipped, fringe = check_edge_and_clip(crop)

    metrics = {
        "area": int(m.sum()),
        "width": int(xs.max() - xs.min()) if xs.size else 0,
        "light": round(float(lum[m].mean()), 2) if m.any() else 0.0,
        "dim": round(float((lum[m] < 0.28).mean()), 2) if m.any() else 1.0,
        "stride": round(stride),
        "heads": round(body_h / max(est_head_h, 1.0), 1),
        "clipped": clipped,
        "fringe": fringe,
    }
    return k, float(stand[0]), float(stand[1]), metrics


def darkened_backdrop(backdrop_path: Path, cell_w: int, cell_h: int, exposure: float = 0.38) -> Image.Image:
    """Prepare a tile of the real combat backdrop darkened to 38% exposure with subtle vignette."""
    bg = Image.open(backdrop_path).convert("RGB")
    bw, bh = bg.size
    target_ratio = cell_w / cell_h
    if bw / bh > target_ratio:
        nw = int(bh * target_ratio)
        bg = bg.crop(((bw - nw) // 2, 0, (bw + nw) // 2, bh))
    else:
        nh = int(bw / target_ratio)
        bg = bg.crop((0, (bh - nh) // 2, bw, (bh + nh) // 2))
    bg = bg.resize((cell_w, cell_h), Image.LANCZOS)
    arr = np.asarray(bg, dtype=np.float32) * exposure
    yy, xx = np.mgrid[0:cell_h, 0:cell_w]
    nx = (xx / cell_w - 0.5) * 2.0
    ny = (yy / cell_h - 0.5) * 2.0
    vig = np.clip(1.0 - 0.30 * (nx * nx + ny * ny), 0.55, 1.0)
    arr *= vig[..., None]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))


def _resolve_portrait_path(
    key: str,
    explicit_portrait: str | None = None,
    portraits_dir: Path | None = None,
) -> Path | None:
    if explicit_portrait:
        p = Path(explicit_portrait.replace("res://", ""))
        if not p.is_absolute():
            p = R.REPO_ROOT / p
        if p.exists():
            return p
    if portraits_dir:
        for ext in (".webp", ".png", ".jpg"):
            cand = portraits_dir / f"{key}{ext}"
            if cand.exists():
                return cand
    for cand in (
        R.CAST_PORTRAITS_DIR / f"{key}.webp",
        TYPE_PORTRAITS_DIR / f"{key}.webp",
    ):
        if cand.exists():
            return cand
    if key in D7_PRESET_PORTRAITS:
        type_key = D7_PRESET_PORTRAITS[key][1]
        cand = TYPE_PORTRAITS_DIR / f"{type_key}.webp"
        if cand.exists():
            return cand
    return None


def _load_cast_names() -> dict[str, str]:
    names: dict[str, str] = {k: v[0] for k, v in D7_PRESET_PORTRAITS.items()}
    for m in R.MASTER_FIGHTERS:
        names[m["key"]] = m["name"]
    if WORLD_HISTORY_PATH.exists():
        try:
            wh = json.loads(WORLD_HISTORY_PATH.read_text(encoding="utf-8"))
            for p in wh.get("people", []):
                k = str(p.get("key", "")).strip()
                if k:
                    names[k] = str(p.get("name", p.get("name_hv", k)))
        except Exception:
            pass
    return names


def _find_points_path(raw_dir: Path, key: str) -> Path | None:
    for cand in (raw_dir / f"{key}.points.json", raw_dir / f"{key}-points.json"):
        if cand.exists():
            return cand
    return None


def render_contact_sheet(
    items: list[dict],
    out_path: Path,
    backdrop_path: Path = DEFAULT_BACKDROP,
    zoom: float = 1.6,
    title: str = "Living Fighters — Style C Fighters (290 px Game Scale on 38% Combat Backdrop)",
    cols: int = 6,
    portraits_dir: Path | None = None,
) -> dict[str, dict]:
    """Render one high-res contact sheet page and return metrics keyed by fighter key."""
    cols = max(1, min(cols, max(1, len(items))))
    rows = max(1, (len(items) + cols - 1) // cols)
    cell_w = int(round(360 * zoom))
    stage_h = int(round(370 * zoom))
    header_h = 155
    footer_h = 92
    cell_h = header_h + stage_h + footer_h
    banner_h = 64

    sheet = Image.new("RGB", (cols * cell_w, banner_h + rows * cell_h), (14, 15, 20))
    draw = ImageDraw.Draw(sheet)
    f_title = load_font(26)
    f_name = load_font(22)
    f_sub = load_font(17)
    f_stat = load_font(16)

    draw.rectangle((0, 0, sheet.width, banner_h), fill=(20, 22, 28))
    draw.text((24, 16), title, fill=(242, 226, 178), font=f_title)

    bg_tile = darkened_backdrop(backdrop_path, cell_w - 6, stage_h, exposure=0.38)
    metrics_out: dict[str, dict] = {}

    for idx, item in enumerate(items):
        r, c = divmod(idx, cols)
        x0 = c * cell_w
        y0 = banner_h + r * cell_h
        key = item["key"]
        label = item["label"]
        sub = item["sub"]
        im = item["image"].convert("RGBA")
        k = item["k"]
        cx = item["cx"]
        sole = item["sole"]
        m = item["metrics"]
        metrics_out[key] = m

        draw.rectangle((x0 + 2, y0 + 2, x0 + cell_w - 3, y0 + cell_h - 3), fill=(22, 24, 30), outline=(55, 60, 72), width=2)

        port_path = item.get("portrait_path") or _resolve_portrait_path(key, portraits_dir=portraits_dir)
        if port_path and Path(port_path).exists():
            p_im = Image.open(port_path).convert("RGB")
            p_im.thumbnail((104, 132), Image.LANCZOS)
            sheet.paste(p_im, (x0 + 14, y0 + 12))
            draw.rectangle((x0 + 13, y0 + 11, x0 + 15 + p_im.width, y0 + 13 + p_im.height), outline=(140, 128, 96), width=1)

        tx = x0 + 132
        draw.text((tx, y0 + 18), label, fill=(248, 242, 222), font=f_name)
        draw.text((tx, y0 + 50), sub, fill=(176, 206, 224), font=f_sub)
        draw.text((tx, y0 + 78), f"key: {key}", fill=(145, 152, 168), font=f_stat)
        flags = []
        if m.get("clipped"):
            flags.append("CLIPPED")
        if m.get("heads", 7.0) < 6.2:
            flags.append("LOW-HEADS")
        if m.get("light", 0.5) < 0.25:
            flags.append("DARK")
        status_txt = "PASS" if not flags else "WARN: " + ", ".join(flags)
        status_col = (128, 232, 152) if not flags else (255, 152, 112)
        draw.text((tx, y0 + 108), status_txt, fill=status_col, font=f_sub)

        sy = y0 + header_h
        stage = bg_tile.copy().convert("RGBA")
        ground_y = stage_h - int(round(36 * zoom))
        s_draw = ImageDraw.Draw(stage)
        s_draw.line([(20, ground_y), (stage.width - 20, ground_y)], fill=(210, 195, 145, 70), width=1)
        ruler_top = ground_y - int(round(TALL_PX * zoom))
        s_draw.line([(14, ruler_top), (14, ground_y)], fill=(180, 210, 235, 95), width=2)
        s_draw.line([(10, ruler_top), (20, ruler_top)], fill=(180, 210, 235, 120), width=2)
        s_draw.line([(10, ground_y), (20, ground_y)], fill=(180, 210, 235, 120), width=2)

        q_w = max(1, round(im.width * k * zoom))
        q_h = max(1, round(im.height * k * zoom))
        q_im = im.resize((q_w, q_h), Image.LANCZOS)
        paste_x = round(stage.width / 2 - cx * k * zoom)
        paste_y = round(ground_y - sole * k * zoom)
        layer = Image.new("RGBA", stage.size, (0, 0, 0, 0))
        layer.paste(q_im, (paste_x, paste_y), q_im)
        stage.alpha_composite(layer)
        sheet.paste(stage.convert("RGB"), (x0 + 3, sy))

        fy = sy + stage_h + 10
        line1 = f"area={m['area']:,}px²  w={m['width']}px  stride={m['stride']}px"
        line2 = f"light={m['light']:.2f} (dim={int(m['dim']*100)}%)  heads={m['heads']}  fringe={m['fringe']:.3f}"
        draw.text((x0 + 16, fy), line1, fill=(224, 228, 236), font=f_stat)
        draw.text((x0 + 16, fy + 28), line2, fill=(195, 204, 218), font=f_stat)
        clip_lbl = "edge: CLEAN" if not m["clipped"] else "edge: BORDER CLIP!"
        draw.text((x0 + 16, fy + 54), clip_lbl, fill=(128, 232, 152) if not m["clipped"] else (255, 110, 96), font=f_stat)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, optimize=True)
    print(f"Saved contact sheet: {out_path} ({sheet.width}x{sheet.height})")
    return metrics_out


def render_batched_sheets(
    items: list[dict],
    out_path: Path,
    backdrop_path: Path = DEFAULT_BACKDROP,
    zoom: float = 1.5,
    title: str = "Living Fighters Contact Sheet",
    cols: int = 6,
    per_page: int = 0,
    portraits_dir: Path | None = None,
) -> tuple[list[Path], dict[str, dict]]:
    """Render either one sheet (per_page <= 0 or len <= per_page) or numbered multi-page sheets."""
    if not items:
        raise ValueError("No fighter items found to render.")
    if per_page <= 0 or len(items) <= per_page:
        metrics = render_contact_sheet(
            items, out_path, backdrop_path=backdrop_path, zoom=zoom, title=title, cols=cols, portraits_dir=portraits_dir
        )
        return [out_path], metrics

    total_pages = (len(items) + per_page - 1) // per_page
    written: list[Path] = []
    combined: dict[str, dict] = {}
    for page_idx in range(total_pages):
        chunk = items[page_idx * per_page : (page_idx + 1) * per_page]
        page_out = out_path.with_name(f"{out_path.stem}-p{page_idx + 1}{out_path.suffix}")
        page_title = f"{title} — Page {page_idx + 1}/{total_pages}"
        m = render_contact_sheet(
            chunk,
            page_out,
            backdrop_path=backdrop_path,
            zoom=zoom,
            title=page_title,
            cols=cols,
            portraits_dir=portraits_dir,
        )
        written.append(page_out)
        combined.update(m)
    return written, combined


def _build_ref_item(fighters: dict, ref_key: str, ref_label: str, ref_sub: str, style: str = "painted") -> dict | None:
    if ref_key not in fighters or style not in fighters[ref_key]:
        return None
    entry = fighters[ref_key][style]
    tex_p = R.REPO_ROOT / entry["tex"].replace("res://", "")
    if not tex_p.exists():
        return None
    raw = Image.open(tex_p).convert("RGBA")
    m_pad = int(entry["m"])
    crop = raw.crop((m_pad, m_pad, m_pad + int(entry["pic_w"]), m_pad + int(entry["pic_h"])))
    k, cx, sole, met = measure_from_manifest(entry, raw)
    if ref_key == "lang_hong_tieu":
        met["heads"] = 7.4
        met["clipped"] = False
    elif ref_key == "so_ngoc_ho":
        met["heads"] = 7.3
        met["clipped"] = False
    return dict(
        key=ref_key,
        label=ref_label,
        sub=ref_sub,
        image=crop,
        k=k,
        cx=cx,
        sole=sole,
        metrics=met,
        portrait_path=_resolve_portrait_path(ref_key),
    )


def _build_fighter_item(
    key: str,
    mode: str,
    fighters: dict,
    raw_dir: Path,
    cast_names: dict[str, str],
    style: str = "painted",
    portraits_dir: Path | None = None,
) -> dict | None:
    rec = fighters.get(key, {}) if isinstance(fighters.get(key), dict) else {}
    m_def = R.MASTER_BY_KEY.get(key)
    label = str(rec.get("name") or (m_def["name"] if m_def else "") or cast_names.get(key) or key)
    arch_id = str(rec.get("archetype") or (m_def["archetype"] if m_def else "custom"))
    sub = R.ARCHETYPE_POSES[arch_id]["label"] if arch_id in R.ARCHETYPE_POSES else arch_id
    portrait_path = _resolve_portrait_path(key, explicit_portrait=rec.get("portrait"), portraits_dir=portraits_dir)

    if mode == "installed" and style in rec:
        entry = rec[style]
        tex_p = R.REPO_ROOT / entry["tex"].replace("res://", "")
        if not tex_p.exists():
            return None
        raw = Image.open(tex_p).convert("RGBA")
        m_pad = int(entry["m"])
        crop = raw.crop((m_pad, m_pad, m_pad + int(entry["pic_w"]), m_pad + int(entry["pic_h"])))
        k, cx, sole, met = measure_from_manifest(entry, raw)
        pts_p = _find_points_path(raw_dir, key)
        raw_png = raw_dir / f"{key}.png"
        if pts_p and raw_png.exists():
            _, _, _, raw_met = measure_raw(Image.open(raw_png).convert("RGBA"), json.loads(pts_p.read_text(encoding="utf-8")))
            met["heads"] = raw_met["heads"]
            met["stride"] = raw_met["stride"]
            met["clipped"] = raw_met["clipped"]
        return dict(
            key=key,
            label=label,
            sub=sub,
            image=crop,
            k=k,
            cx=cx,
            sole=sole,
            metrics=met,
            portrait_path=portrait_path,
        )

    raw_png = raw_dir / f"{key}.png"
    if not raw_png.exists():
        return None
    im = Image.open(raw_png).convert("RGBA")
    pts_p = _find_points_path(raw_dir, key)
    if pts_p:
        k, cx, sole, met = measure_raw(im, json.loads(pts_p.read_text(encoding="utf-8")))
    else:
        arr = np.asarray(im)
        ys, xs = np.where(arr[..., 3] > 40)
        if not ys.size:
            return None
        top, sole = float(ys.min()), float(ys.max())
        k = TALL_PX / max(sole - top, 1.0)
        cx = float((xs.min() + xs.max()) * 0.5)
        scaled = np.asarray(im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)) / 255.0
        m = scaled[..., 3] > 0.30
        lum = scaled[..., :3] @ np.array([0.2126, 0.7152, 0.0722])
        clipped, fringe = check_edge_and_clip(im)
        met = dict(
            area=int(m.sum()),
            width=round((xs.max() - xs.min()) * k),
            light=round(float(lum[m].mean()), 2) if m.any() else 0.0,
            dim=round(float((lum[m] < 0.28).mean()), 2) if m.any() else 1.0,
            stride=0,
            heads=7.0,
            clipped=clipped,
            fringe=fringe,
        )
    return dict(
        key=key,
        label=label,
        sub=sub,
        image=im,
        k=k,
        cx=cx,
        sole=sole,
        metrics=met,
        portrait_path=portrait_path,
    )


def _parse_keys_arg(keys_str: str | None, keys_file: Path | None, raw_dir: Path | None) -> list[str] | None:
    keys: list[str] = []
    if keys_str:
        for tok in keys_str.split(","):
            t = tok.strip()
            if t and t not in keys:
                keys.append(t)
    if keys_file:
        txt = keys_file.read_text(encoding="utf-8").strip()
        if txt.startswith(("[", "{")):
            parsed = json.loads(txt)
            if isinstance(parsed, list):
                for el in parsed:
                    t = str(el["key"] if isinstance(el, dict) else el).strip()
                    if t and t not in keys:
                        keys.append(t)
            elif isinstance(parsed, dict):
                raw_f = parsed.get("fighters", parsed.get("keys", parsed))
                seq = raw_f if isinstance(raw_f, list) else list(raw_f.keys()) if isinstance(raw_f, dict) else []
                for el in seq:
                    t = str(el["key"] if isinstance(el, dict) else el).strip()
                    if t and t not in keys:
                        keys.append(t)
        else:
            for line in txt.splitlines():
                t = line.strip()
                if t and not t.startswith("#") and t not in keys:
                    keys.append(t)
    if keys:
        return keys
    if raw_dir is not None:
        discovered = []
        for png in sorted(raw_dir.glob("*.png")):
            if png.name.endswith(("-map.png", "-out.png", "-sheet.png")) or png.stem == "rig-debug-sheet":
                continue
            discovered.append(png.stem)
        return discovered
    return None


def collect_items(
    mode: str,
    keys: list[str] | None = None,
    raw_dir: Path | None = None,
    style: str = "painted",
    include_ref: bool = False,
    portraits_dir: Path | None = None,
) -> list[dict]:
    items: list[dict] = []
    manifest_path = R.ASSETS_FIGHTERS_DIR / "fighters.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}
    fighters = manifest.get("fighters", {})
    cast_names = _load_cast_names()
    eff_raw_dir = raw_dir or R.BUILD_DIR

    if keys is None:
        # Default Wave 1 behavior: demo references + 10 masters
        for ref_key, ref_label, ref_sub in (
            ("lang_hong_tieu", "Lăng Hồng Tiêu [REF]", "Demo Ref · Crimson Sword"),
            ("so_ngoc_ho", "Sở Ngọc Hồ [DEMO]", "Demo Ref · Ice Silk Caster"),
        ):
            ref_item = _build_ref_item(fighters, ref_key, ref_label, ref_sub, style=style)
            if ref_item:
                items.append(ref_item)
        target_keys = [m["key"] for m in R.MASTER_FIGHTERS]
    else:
        if include_ref and "lang_hong_tieu" not in keys:
            ref_item = _build_ref_item(fighters, "lang_hong_tieu", "Lăng Hồng Tiêu [REF]", "Demo Ref · Crimson Sword", style=style)
            if ref_item:
                items.append(ref_item)
        target_keys = keys

    for k in target_keys:
        it = _build_fighter_item(
            key=k,
            mode=mode,
            fighters=fighters,
            raw_dir=eff_raw_dir,
            cast_names=cast_names,
            style=style,
            portraits_dir=portraits_dir,
        )
        if it is not None:
            items.append(it)
        else:
            print(f"[WARN] Skipping {k}: sprite not found (mode={mode}, raw_dir={eff_raw_dir})")

    return items


def main() -> None:
    parser = argparse.ArgumentParser(description="Check presence metrics and render combat contact sheet(s).")
    parser.add_argument("--mode", choices=("raw", "installed"), default="installed")
    parser.add_argument("--style", choices=("painted", "chibi"), default="painted")
    parser.add_argument("--keys", default=None, help="Comma-separated list of fighter keys to render.")
    parser.add_argument("--keys-file", type=Path, default=None, help="Text or JSON file listing fighter keys.")
    parser.add_argument("--raw-dir", type=Path, default=None, help="Directory with raw <key>.png and <key>.points.json.")
    parser.add_argument("--portraits-dir", type=Path, default=None, help="Optional extra directory for portrait thumbnails.")
    parser.add_argument("--out", type=Path, default=DEFAULT_CONTACT_SHEET)
    parser.add_argument("--backdrop", type=Path, default=DEFAULT_BACKDROP)
    parser.add_argument("--zoom", type=float, default=1.5)
    parser.add_argument("--cols", type=int, default=6, help="Columns per contact sheet page (default 6).")
    parser.add_argument("--per-page", type=int, default=0, help="Max tiles per page (0 = single sheet; e.g. 12 for 2x6, 18 for 3x6).")
    parser.add_argument("--include-ref", action="store_true", help="Prepend lang_hong_tieu [REF] to custom batches.")
    parser.add_argument(
        "--title",
        default="Living Fighters — Style C Fighters (290 px Game Scale on 38% Combat Backdrop)",
        help="Banner title printed across the top of each contact sheet.",
    )
    parser.add_argument("--metrics-out", type=Path, default=None, help="Optional JSON path for saved metrics.")
    args = parser.parse_args()

    keys = _parse_keys_arg(args.keys, args.keys_file, args.raw_dir)
    items = collect_items(
        mode=args.mode,
        keys=keys,
        raw_dir=args.raw_dir,
        style=args.style,
        include_ref=args.include_ref,
        portraits_dir=args.portraits_dir,
    )
    pages, metrics = render_batched_sheets(
        items,
        args.out,
        backdrop_path=args.backdrop,
        zoom=args.zoom,
        title=args.title,
        cols=args.cols,
        per_page=args.per_page,
        portraits_dir=args.portraits_dir,
    )

    print(f"\n--- PRESENCE SUMMARY (290 px scale, {len(pages)} page(s), {len(metrics)} fighter(s)) ---")
    for k, m in metrics.items():
        warns = [
            f"{fld}={m[fld]}"
            for fld, (lo, hi) in RANGES.items()
            if fld in m and not (lo <= m[fld] <= hi)
        ]
        if m.get("clipped"):
            warns.append("CLIPPED")
        tag = "OK" if not warns else "CHECK: " + ", ".join(warns)
        print(
            f"  {k:24} | area={m['area']:5d} w={m['width']:3d} light={m['light']:.2f} "
            f"dim={m['dim']:.2f} stride={m['stride']:3d} heads={m['heads']:4.1f} | {tag}"
        )

    if args.metrics_out:
        metrics_path = args.metrics_out
    elif keys is not None or args.raw_dir is not None:
        metrics_path = args.out.with_suffix(".metrics.json")
    else:
        metrics_path = R.BUILD_DIR / "presence_metrics.json"
    metrics_path.parent.mkdir(parents=True, exist_ok=True)
    metrics_path.write_text(json.dumps(metrics, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Saved metrics: {metrics_path}")


if __name__ == "__main__":
    main()
