"""Production auto-rigger & asset installer for Living Fighters.

Adapts the prototype rig/autorig math into clean production assets:
- Canonical right-facing orientation for every fighter in ``assets/fighters/``
- Padded RGBA sprite (``<key>.webp``, q=94, alpha-bleed RGB so mipmaps stay clean)
- Lossless sway map (``<key>-map.png``, RGBA: R=looseness, G=distance, BA=flow dir)
- Lossless outside distance map (``<key>-out.png``, L: 0=body, 1=margin)
- Optional flying weapon cut-out pieces (``-open.webp``, ``-weapon.webp``, ``-weapon-held.webp``)
- Unified manifest ``assets/fighters/fighters.json`` including demo women, masters,
  custom cast batches, D7 player presets, and all 15 tribulation bosses + 16 spirit beasts.

Usage:
    python -I tools/asset-pipeline/fighters/autorig.py install-demos
    python -I tools/asset-pipeline/fighters/autorig.py install-all [key ...]
    python -I tools/asset-pipeline/fighters/autorig.py install-batch --manifest <json_or_dir> --raw-dir <dir> [--style painted] [--include-bosses] [--dry]
    python -I tools/asset-pipeline/fighters/autorig.py register-bosses [--points-dir <dir>] [--dry]
"""

from __future__ import annotations

import argparse
import heapq
import json
import os
import sys
import uuid
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import master_roster as R  # noqa: E402

Q = 4  # working grid in picture pixels (matches living.gdshader)
WORK_BODY_H = {"painted": 980, "chibi": 760}
DESIGN_H = {"painted": 290, "chibi": 235}
TUNED_H = {"painted": 388, "chibi": 300}
WEBP_QUALITY = 94

TRIBULATION_PORTRAITS_DIR = R.REPO_ROOT / "assets" / "portraits" / "tribulation"
BEAST_PORTRAITS_DIR = R.REPO_ROOT / "assets" / "portraits" / "beasts"
TRIBULATION_DATA_PATH = R.REPO_ROOT / "assets" / "data" / "tribulation_bosses.json"
WORLD_HISTORY_PATH = R.REPO_ROOT / "assets" / "data" / "world_history.json"
DEFAULT_MANIFEST_PATH = R.ASSETS_FIGHTERS_DIR / "fighters.json"

NB = [
    (-1, 0, 1.0),
    (1, 0, 1.0),
    (0, -1, 1.0),
    (0, 1, 1.0),
    (-1, -1, 1.4142),
    (-1, 1, 1.4142),
    (1, -1, 1.4142),
    (1, 1, 1.4142),
]

ELEMENT_ALIASES = {
    "metal": "kim",
    "kim": "kim",
    "wood": "moc",
    "moc": "moc",
    "water": "thuy",
    "thuy": "thuy",
    "fire": "hoa",
    "hoa": "hoa",
    "earth": "tho",
    "tho": "tho",
    "ice": "bang",
    "cold": "bang",
    "bang": "bang",
    "thunder": "loi",
    "lightning": "loi",
    "loi": "loi",
    "wind": "phong",
    "phong": "phong",
    "light": "quang",
    "quang": "quang",
    "dark": "am",
    "darkness": "am",
    "shadow": "am",
    "soul": "am",
    "am": "am",
    "chaos": "hon_don",
    "hon_don": "hon_don",
    "blood": "huyet",
    "huyet": "huyet",
    "phys": "phys",
    "physical": "phys",
}

BEAST_ELEMENTS = {
    "bach_ho_vuong": "kim",
    "bich_lam_dieu": "phong",
    "family_cattle_turtle": "tho",
    "family_crane_raptor": "phong",
    "family_lynx_tiger": "kim",
    "family_sable_marten": "moc",
    "family_seal_aquatic": "thuy",
    "family_spirit_bird": "hoa",
    "family_spirit_steed": "phong",
    "family_wolf_hound": "kim",
    "han_suong_lang": "bang",
    "huyen_bang_quy": "bang",
    "loi_van_ky": "loi",
    "thanh_phong_bang": "phong",
    "thuong_hai_giao": "thuy",
    "xich_diem_loan": "hoa",
}

TRIBULATION_FALLBACK_ELEMENTS = {
    "tk_cuu_tieu_hinh": "loi",
    "tk_huyen_bang_loi": "bang",
    "tk_huyen_nhac_loi": "tho",
    "tk_kim_loi_ton": "kim",
    "tk_na_am_phong_hon": "am",
    "tk_na_canh_loi_chuy": "kim",
    "tk_na_cuu_viem_hoa": "hoa",
    "tk_na_tam_ma_dao_anh": "am",
    "tk_na_thanh_loi_kiet": "loi",
    "tk_na_xich_phong_tuy": "phong",
    "tk_nghiep_hoa_loi_kiep": "hoa",
    "tk_ngu_hanh_loi": "loi",
    "tk_tam_ma_loi_anh": "am",
    "tk_thien_hoa_kiem": "hoa",
    "tk_u_minh_than_kiep": "am",
}

D7_PLAYER_PRESET_NAMES = {
    "tan_tu_m": "Tán Tu (Nam)",
    "tan_tu_f": "Tán Tu (Nữ)",
    "tong_mon_m": "Tông Môn (Nam)",
    "tong_mon_f": "Tông Môn (Nữ)",
    "gia_toc_m": "Gia Tộc (Nam)",
    "gia_toc_f": "Gia Tộc (Nữ)",
}

BOSS_METADATA = {
    "tk_huyen_bang_loi": {
        "kind": "tribulation",
        "element": "bang",
        "storm_tex": "res://assets/portraits/tribulation/tk_huyen_bang_loi.webp",
        "lord_tex": "res://assets/portraits/tribulation/tk_huyen_bang_loi__p2.webp",
        "w": 1024,
        "h": 1536,
        "m": 0,
        "pic_w": 1024,
        "pic_h": 1536,
        "design_height": 430,
        "stand": [512.0, 1536.0],
        "sockets": {
            "ground": [512.0, 1536.0],
            "head": [490.0, 560.0],
            "neck": [480.0, 730.0],
            "chest": [440.0, 800.0],
            "core": [440.0, 860.0],
            "hand": [230.0, 660.0],
            "weapon_base": [230.0, 660.0],
            "weapon_tip": [230.0, 660.0],
            "back": [580.0, 760.0],
            "above": [490.0, 320.0],
        },
    }
}


def _atomic_write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.parent / f".{path.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp"
    try:
        tmp.write_text(text, encoding="utf-8")
        os.replace(tmp, path)
    finally:
        if tmp.exists():
            try:
                tmp.unlink()
            except OSError:
                pass


def _atomic_save_image(im: Image.Image, path: Path, **save_kwargs) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.parent / f".{path.stem}.{os.getpid()}.{uuid.uuid4().hex[:8]}{path.suffix}"
    try:
        im.save(tmp, **save_kwargs)
        os.replace(tmp, path)
    finally:
        if tmp.exists():
            try:
                tmp.unlink()
            except OSError:
                pass


def _spread(seed: np.ndarray, allowed: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Dijkstra shortest path length from seed cells walking only where allowed."""
    h, w = seed.shape
    d = np.full((h, w), np.inf, dtype=np.float64)
    src = np.full((h, w), -1, dtype=np.int64)
    ys, xs = np.where(seed)
    q: list[tuple[float, int, int, int]] = []
    for y, x in zip(ys.tolist(), xs.tolist()):
        idx = y * w + x
        d[y, x] = 0.0
        src[y, x] = idx
        q.append((0.0, y, x, idx))
    heapq.heapify(q)
    while q:
        c, y, x, s = heapq.heappop(q)
        if c > d[y, x]:
            continue
        for dy, dx, k in NB:
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and allowed[ny, nx]:
                nc = c + k
                if nc < d[ny, nx]:
                    d[ny, nx] = nc
                    src[ny, nx] = s
                    heapq.heappush(q, (nc, ny, nx, s))
    return d, src


def _blur(a: np.ndarray, n: int) -> np.ndarray:
    for _ in range(n):
        p = np.pad(a, 1, mode="edge")
        a = (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + 2.0 * p[1:-1, 1:-1]) / 6.0
    return a


def _bleed_rgb_edges(arr: np.ndarray, passes: int = 4) -> np.ndarray:
    """Bleed opaque RGB outward into transparent pixels so linear filtering has no dark halo."""
    out = arr.copy()
    alpha = out[..., 3]
    for _ in range(passes):
        opaque = alpha > 16
        rgb = out[..., :3].astype(np.float32)
        acc = np.zeros_like(rgb)
        cnt = np.zeros(alpha.shape, dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            s_op = np.roll(np.roll(opaque, dy, axis=0), dx, axis=1)
            s_rgb = np.roll(np.roll(rgb, dy, axis=0), dx, axis=1)
            mask = s_op.astype(np.float32)
            acc += s_rgb * mask[..., None]
            cnt += mask
        fill = (~opaque) & (cnt > 0)
        if not np.any(fill):
            break
        out[fill, :3] = np.clip(acc[fill] / cnt[fill, None] + 0.5, 0, 255).astype(np.uint8)
        alpha = np.where(fill, 17, alpha)  # expand frontier without changing actual output alpha
    return out


def _complete_sockets(
    raw_at: dict[str, list[float] | tuple[float, float]],
    stand: tuple[float, float],
    body_h: float,
    has_weapon: bool,
) -> dict[str, list[float]]:
    """Populate the full canonical socket dictionary for a right-facing fighter."""
    sockets: dict[str, list[float]] = {k: [round(float(v[0]), 1), round(float(v[1]), 1)] for k, v in raw_at.items()}
    sockets["ground"] = [round(float(stand[0]), 1), round(float(stand[1]), 1)]
    hand = sockets.get("hand", sockets["chest"])
    if not has_weapon:
        sockets["weapon_base"] = list(hand)
        sockets["weapon_tip"] = list(hand)
    else:
        sockets.setdefault("weapon_base", list(hand))
        sockets.setdefault("weapon_tip", list(hand))
    chest = sockets["chest"]
    head = sockets["head"]
    # Canonical right-facing: back is to the left (-0.28 * body_h), above is above head (-0.22 * body_h)
    sockets["back"] = [round(chest[0] - 0.28 * body_h, 1), round(chest[1] - 0.05 * body_h, 1)]
    sockets["above"] = [round(head[0], 1), round(head[1] - 0.22 * body_h, 1)]
    return sockets


def build_rig_assets(
    im: Image.Image,
    out_dir: Path,
    file_stem: str,
    res_dir: str,
    rigid: list[tuple[float, float, float, float, float]],
    stand: tuple[float, float],
    body: tuple[float, float],
    focus: tuple[float, float, float, float],
    raw_at: dict[str, tuple[float, float] | list[float]],
    body_h: float,
    reach: float = 250.0,
    has_weapon: bool = True,
) -> dict:
    """Write <stem>.webp, <stem>-map.png, and <stem>-out.png atomically and return manifest entry."""
    out_dir.mkdir(parents=True, exist_ok=True)
    im = im.convert("RGBA")
    w, h = im.size
    m = int(round(h * 0.28 / Q)) * Q
    W = (w + 2 * m + Q - 1) // Q * Q
    H = (h + 2 * m + Q - 1) // Q * Q
    pad = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pad.paste(im, (m, m))
    arr = np.asarray(pad).copy()
    arr[arr[..., 3] < 10] = 0

    al = np.asarray(Image.fromarray(arr[..., 3]).resize((W // Q, H // Q), Image.BOX)) / 255.0
    solid = al > 0.18
    yy, xx = np.mgrid[0 : H // Q, 0 : W // Q]
    px = (xx + 0.5) * Q - m
    py = (yy + 0.5) * Q - m

    core = np.zeros_like(solid)
    for x0, y0, x1, y1, rad in rigid:
        dx, dy = x1 - x0, y1 - y0
        u = np.clip(((px - x0) * dx + (py - y0) * dy) / max(dx * dx + dy * dy, 1.0), 0.0, 1.0)
        core |= np.hypot(px - x0 - u * dx, py - y0 - u * dy) < rad

    seed = core & solid
    if not np.any(seed):
        seed = solid
    d, _ = _spread(seed, solid)
    out_dist, _ = _spread(solid, np.ones_like(solid))
    _, src = _spread(np.isfinite(d), np.ones_like(solid))
    d = d.reshape(-1)[src] * Q
    gy, gx = np.gradient(_blur(d, 14))
    g = np.hypot(gx, gy) + 1e-6
    gx = _blur((gx / g).reshape(-1)[src], 60)
    gy = _blur((gy / g).reshape(-1)[src], 60)
    d = _blur(d, 24)
    x = np.clip(d / reach, 0.0, 1.0)
    sway = np.stack([x * x * (3.0 - 2.0 * x), np.clip(d / 600.0, 0.0, 1.0), 0.5 + 0.5 * gx, 0.5 + 0.5 * gy], -1)

    map_path = out_dir / f"{file_stem}-map.png"
    out_path = out_dir / f"{file_stem}-out.png"
    tex_path = out_dir / f"{file_stem}.webp"

    _atomic_save_image(Image.fromarray(np.clip(sway * 255.0 + 0.5, 0, 255).astype(np.uint8)), map_path, optimize=True)
    o = _blur(np.clip(out_dist * Q / max(m, 1), 0.0, 1.0), 3)
    _atomic_save_image(Image.fromarray(np.clip(o * 255.0 + 0.5, 0, 255).astype(np.uint8)), out_path, optimize=True)

    bled = _bleed_rgb_edges(arr, passes=5)
    _atomic_save_image(Image.fromarray(bled), tex_path, format="WEBP", quality=WEBP_QUALITY, method=6)

    sockets = _complete_sockets(raw_at, stand, body_h, has_weapon=has_weapon)
    return {
        "tex": f"{res_dir}{file_stem}.webp",
        "sway_map": f"{res_dir}{file_stem}-map.png",
        "outline_map": f"{res_dir}{file_stem}-out.png",
        "w": int(W),
        "h": int(H),
        "m": int(m),
        "pic_w": int(w),
        "pic_h": int(h),
        "body_h": round(float(body_h), 1),
        "has_weapon": bool(has_weapon),
        "stand": [round(float(stand[0]), 1), round(float(stand[1]), 1)],
        "body": [round(float(body[0]), 1), round(float(body[1]), 1)],
        "focus": [round(float(v), 1) for v in focus],
        "sockets": sockets,
    }


def _flip_x_points(pic_w: float, rig_entry: dict) -> dict:
    """Mirror a prototype left-facing rig entry horizontally so it becomes canonical right-facing."""
    def fx(x: float) -> float:
        return round(pic_w - float(x), 1)

    out = json.loads(json.dumps(rig_entry))
    out["stand"] = [fx(out["stand"][0]), out["stand"][1]]
    out["body"] = [fx(out["body"][0]), out["body"][1]]
    f = out["focus"]
    out["focus"] = [fx(f[0]), f[1], fx(f[2]), f[3]]
    out["at"] = {k: [fx(v[0]), v[1]] for k, v in out["at"].items()}
    return out


def _flip_rigid(pic_w: float, rigid: list[tuple[float, float, float, float, float]]) -> list[tuple[float, float, float, float, float]]:
    return [(pic_w - x0, y0, pic_w - x1, y1, r) for (x0, y0, x1, y1, r) in rigid]


def install_demo_women() -> dict[str, dict]:
    """Install approved demo women (lang_hong_tieu + so_ngoc_ho) in painted + chibi styles."""
    demo_rig = json.loads((R.DEMO_PAINTED_DIR / "rig.json").read_text(encoding="utf-8"))
    demo_sword = json.loads((R.DEMO_PAINTED_DIR / "sword.json").read_text(encoding="utf-8"))

    # Prototype rigid skeletons from rig.py
    demo_rigid = {
        "C-painted-real-left": [
            (330, 100, 300, 80, 66), (335, 165, 400, 357, 50),
            (400, 357, 133, 937, 20), (400, 357, 532, 926, 20),
            (133, 937, 133, 965, 40), (532, 926, 532, 965, 40),
            (394, 223, 490, 218, 34), (490, 218, 666, 5, 30),
        ],
        "C-painted-real-right": [
            (350, 106, 375, 90, 64), (375, 40, 375, 60, 45),
            (370, 165, 393, 325, 52), (393, 325, 132, 937, 20),
            (393, 325, 531, 937, 20), (132, 937, 132, 960, 40),
            (531, 937, 531, 960, 40), (318, 197, 42, 165, 30),
            (393, 325, 446, 335, 28),
        ],
        "A-pixel-chibi-left": [
            (490, 190, 440, 160, 135), (460, 310, 447, 415, 60),
            (447, 415, 257, 735, 30), (447, 415, 542, 735, 30),
            (495, 340, 607, 340, 45), (607, 340, 832, 95, 34),
        ],
        "A-pixel-chibi-right": [
            (295, 183, 350, 170, 135), (375, 53, 375, 60, 70),
            (315, 313, 325, 423, 60), (325, 423, 160, 745, 30),
            (325, 423, 410, 748, 30), (245, 343, 35, 333, 45),
        ],
    }

    installed: dict[str, dict] = {
        "lang_hong_tieu": {"name": "Lăng Hồng Tiêu", "archetype": "crimson_swordswoman_ref", "is_master": True, "source": "demo_approved"},
        "so_ngoc_ho": {"name": "Sở Ngọc Hồ", "archetype": "ice_silk_caster_ref", "is_master": True, "source": "demo_approved"},
    }

    specs = [
        ("lang_hong_tieu", "painted", "C-painted-real-left", False, True, 250.0),
        ("lang_hong_tieu", "chibi", "A-pixel-chibi-left", False, True, 260.0),
        ("so_ngoc_ho", "painted", "C-painted-real-right", True, False, 250.0),
        ("so_ngoc_ho", "chibi", "A-pixel-chibi-right", True, False, 260.0),
    ]

    for key, style, proto_name, flip, has_weapon, reach in specs:
        out_dir = R.ASSETS_FIGHTERS_DIR / style
        res_dir = f"res://assets/fighters/{style}/"
        im = Image.open(R.DEMO_PAINTED_DIR / f"{proto_name}.png").convert("RGBA")
        rg = demo_rig[proto_name]
        rigid = demo_rigid[proto_name]
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
            rg = _flip_x_points(im.width, rg)
            rigid = _flip_rigid(im.width, rigid)

        entry = build_rig_assets(
            im=im,
            out_dir=out_dir,
            file_stem=key,
            res_dir=res_dir,
            rigid=rigid,
            stand=tuple(rg["stand"]),
            body=tuple(rg["body"]),
            focus=tuple(rg["focus"]),
            raw_at=rg["at"],
            body_h=float(im.height),
            reach=reach,
            has_weapon=has_weapon,
        )

        # Install flying-sword open-hand body + cut-out sword pieces if present
        open_src = R.DEMO_PAINTED_DIR / f"{proto_name}-open.png"
        sw_src = R.DEMO_PAINTED_DIR / f"{proto_name}-sword.png"
        sw_held_src = R.DEMO_PAINTED_DIR / f"{proto_name}-sword-held.png"
        if open_src.exists() and sw_src.exists() and proto_name in demo_sword:
            im_open = Image.open(open_src).convert("RGBA")
            build_rig_assets(
                im=im_open,
                out_dir=out_dir,
                file_stem=f"{key}-open",
                res_dir=res_dir,
                rigid=rigid[:-1],
                stand=tuple(rg["stand"]),
                body=tuple(rg["body"]),
                focus=(-9999.0, -9999.0, -9999.0, -9999.0),
                raw_at=rg["at"],
                body_h=float(im_open.height),
                reach=reach,
                has_weapon=True,
            )
            sw_im = Image.open(sw_src).convert("RGBA")
            sw_im = Image.fromarray(_bleed_rgb_edges(np.asarray(sw_im).copy(), passes=4))
            _atomic_save_image(sw_im, out_dir / f"{key}-weapon.webp", format="WEBP", quality=WEBP_QUALITY, method=6)
            if sw_held_src.exists():
                swh_im = Image.open(sw_held_src).convert("RGBA")
                swh_im = Image.fromarray(_bleed_rgb_edges(np.asarray(swh_im).copy(), passes=4))
                _atomic_save_image(swh_im, out_dir / f"{key}-weapon-held.webp", format="WEBP", quality=WEBP_QUALITY, method=6)
            sw_meta = demo_sword[proto_name]
            entry["weapon_piece"] = {
                "open_tex": f"{res_dir}{key}-open.webp",
                "open_sway_map": f"{res_dir}{key}-open-map.png",
                "open_outline_map": f"{res_dir}{key}-open-out.png",
                "weapon_tex": f"{res_dir}{key}-weapon.webp",
                "weapon_held_tex": f"{res_dir}{key}-weapon-held.webp" if sw_held_src.exists() else f"{res_dir}{key}-weapon.webp",
                "x": sw_meta["x"],
                "y": sw_meta["y"],
                "hilt": sw_meta["hilt"],
                "tip": sw_meta["tip"],
            }

        installed[key][style] = entry
        print(f"Installed demo {key} ({style}): {entry['w']}x{entry['h']} m={entry['m']}")

    return installed


def rig_fighter_from_files(
    key: str,
    src_png: Path,
    pts_json: Path,
    style: str = "painted",
    out_dir: Path | None = None,
) -> tuple[dict, Image.Image]:
    """Auto-rig one painted/chibi fighter from any raw PNG + points JSON into assets/fighters/<style>/."""
    if not src_png.exists() or not pts_json.exists():
        raise FileNotFoundError(f"Missing raw PNG or points JSON for {key}: {src_png} / {pts_json}")

    p = json.loads(pts_json.read_text(encoding="utf-8"))
    im = Image.open(src_png).convert("RGBA")
    arr_raw = np.asarray(im)
    a = arr_raw[..., 3] > 40
    if not np.any(a):
        raise ValueError(f"Image has no opaque pixels (alpha > 40): {src_png}")
    ys, xs = np.where(a)
    x0, x1, y0, y1 = int(xs.min()), int(xs.max()) + 1, int(ys.min()), int(ys.max()) + 1

    hx, hy, hr = [float(v) for v in p["head"]]
    col_l = max(0, int(hx - hr * 0.45))
    col_r = min(im.width, max(col_l + 2, int(hx + hr * 0.45)))
    col = a[:, col_l:col_r]
    head_top = int(np.where(col.any(axis=1))[0].min()) if col.any() else y0
    sole_y = max(float(p["foot_back"][1]), float(p["foot_front"][1]), float(y1 - 4))
    raw_body_h = max(sole_y - head_top, 100.0)

    B = float(WORK_BODY_H[style])
    scale = B / raw_body_h
    cropped = im.crop((x0, y0, x1, y1))
    resized = cropped.resize((max(1, round(cropped.width * scale)), max(1, round(cropped.height * scale))), Image.LANCZOS)

    def P(q: list[float]) -> tuple[float, float]:
        return (round((float(q[0]) - x0) * scale, 1), round((float(q[1]) - y0) * scale, 1))

    head = P(p["head"])
    neck = P(p["neck"])
    chest = P(p["chest"])
    waist = P(p["waist"])
    fb = P(p["foot_back"])
    ff = P(p["foot_front"])
    hand = P(p["hand_front"])
    sh = P(p["shoulder_front"])
    el = P(p["elbow_front"])
    wp_raw = p.get("weapon")
    wp = [P(q) for q in wp_raw] if wp_raw and len(wp_raw) == 2 else None
    has_weapon = wp is not None

    big = style == "chibi"
    L = lambda u, v, r: (u[0], u[1], v[0], v[1], r * B)
    rigid = [
        (head[0], head[1], neck[0], neck[1], hr * scale * (0.95 if big else 0.78)),
        L(neck, waist, 0.08 if big else 0.055),
        L(waist, fb, 0.035 if big else 0.022),
        L(waist, ff, 0.035 if big else 0.022),
        L(fb, fb, 0.05),
        L(ff, ff, 0.05),
        L(sh, el, 0.05 if big else 0.035),
        L(el, hand, 0.05 if big else 0.035),
        L(hand, hand, 0.06 if big else 0.04),
    ]
    if wp:
        rigid.append(L(wp[0], wp[1], 0.035 if big else 0.022))

    raw_at: dict[str, tuple[float, float]] = {
        "core": waist,
        "chest": chest,
        "head": head,
        "neck": neck,
        "hand": hand,
    }
    if wp:
        raw_at["weapon_base"] = wp[0]
        raw_at["weapon_tip"] = wp[1]

    stand = (round((fb[0] + ff[0]) * 0.5, 1), round(max(fb[1], ff[1]), 1))
    body = (round(waist[0], 1), round(waist[1] + 0.10 * B, 1))
    focus = (wp[0][0], wp[0][1], wp[1][0], wp[1][1]) if wp else (hand[0], hand[1], hand[0], hand[1])

    target_dir = out_dir or (R.ASSETS_FIGHTERS_DIR / style)
    res_dir = f"res://assets/fighters/{style}/"
    entry = build_rig_assets(
        im=resized,
        out_dir=target_dir,
        file_stem=key,
        res_dir=res_dir,
        rigid=rigid,
        stand=stand,
        body=body,
        focus=focus,
        raw_at=raw_at,
        body_h=B,
        reach=250.0 if style == "painted" else 260.0,
        has_weapon=has_weapon,
    )

    # Debug visualization thumbnail
    dbg = Image.new("RGBA", resized.size, (48, 56, 52, 255))
    dbg.alpha_composite(resized)
    d = ImageDraw.Draw(dbg)
    for seg in rigid:
        d.line(seg[:4], fill=(0, 235, 255, 255), width=3)
    for sk_name, pt in entry["sockets"].items():
        if sk_name in ("above", "back"):
            continue
        col_fill = (255, 70, 70, 255) if sk_name == "ground" else (255, 225, 0, 255)
        d.ellipse((pt[0] - 8, pt[1] - 8, pt[0] + 8, pt[1] + 8), fill=col_fill)
        d.text((pt[0] + 10, pt[1] - 6), sk_name, fill=(255, 255, 255, 255))
    dbg.thumbnail((420, 560))
    print(f"Auto-rigged {key} ({style}): {entry['w']}x{entry['h']} m={entry['m']} body_h={entry['body_h']} weapon={has_weapon}")
    return entry, dbg.convert("RGB")


def rig_master(key: str, style: str = "painted") -> tuple[dict, Image.Image]:
    """Auto-rig one generated master fighter from build/living-fighters-masters/<key>.png + .points.json."""
    return rig_fighter_from_files(
        key=key,
        src_png=R.BUILD_DIR / f"{key}.png",
        pts_json=R.BUILD_DIR / f"{key}.points.json",
        style=style,
    )


def _default_master_archetypes() -> dict:
    master_archetypes = {}
    for m in R.MASTER_FIGHTERS:
        arch_id = m["archetype"]
        arch = R.ARCHETYPE_POSES[arch_id]
        master_archetypes[arch_id] = {
            "master_key": m["key"],
            "master_name": m["name"],
            "label": arch["label"],
            "weapon_kind": arch["weapon_kind"],
        }
    return master_archetypes


def load_manifest(path: Path = DEFAULT_MANIFEST_PATH) -> dict:
    """Load existing fighters.json preserving ALL existing fighters, styles, presets, and bosses."""
    if path.exists():
        data = json.loads(path.read_text(encoding="utf-8"))
    else:
        data = {}

    data.setdefault("schema_version", 1)
    data.setdefault("canonical_facing", "right")
    data.setdefault(
        "styles",
        {
            "painted": {
                "design_height": DESIGN_H["painted"],
                "tuned_height": TUNED_H["painted"],
                "work_body_height": WORK_BODY_H["painted"],
                "dir": "res://assets/fighters/painted/",
            },
            "chibi": {
                "design_height": DESIGN_H["chibi"],
                "tuned_height": TUNED_H["chibi"],
                "work_body_height": WORK_BODY_H["chibi"],
                "dir": "res://assets/fighters/chibi/",
            },
        },
    )
    data.setdefault("master_archetypes", _default_master_archetypes())
    data.setdefault("fighters", {})
    data.setdefault("bosses", json.loads(json.dumps(BOSS_METADATA)))
    return data


def save_manifest(manifest: dict, path: Path = DEFAULT_MANIFEST_PATH) -> Path:
    """Atomically write fighters.json preserving UTF-8 Vietnamese names."""
    _atomic_write_text(path, json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    n_f = len(manifest.get("fighters", {}))
    n_b = len(manifest.get("bosses", {}))
    n_p = len(manifest.get("player_presets", {}))
    print(f"Wrote manifest: {path} ({n_f} fighters, {n_b} bosses, {n_p} player_presets)")
    return path


def write_manifest(fighters: dict[str, dict], path: Path = DEFAULT_MANIFEST_PATH) -> Path:
    """Merge fighters into existing manifest (never wiping unrelated entries or bosses) and save atomically."""
    manifest = load_manifest(path)
    existing = manifest.setdefault("fighters", {})
    for k, rec in fighters.items():
        if k in existing and isinstance(existing[k], dict):
            merged = dict(existing[k])
            merged.update(rec)
            existing[k] = merged
        else:
            existing[k] = rec
    return save_manifest(manifest, path)


def _load_cast_name_index() -> dict[str, str]:
    names: dict[str, str] = dict(D7_PLAYER_PRESET_NAMES)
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


def _find_points_file(raw_dir: Path, key: str, explicit: str | None = None) -> Path | None:
    if explicit:
        p = Path(explicit)
        if not p.is_absolute() and not p.exists():
            p = raw_dir / p
        return p if p.exists() else None
    for cand in (raw_dir / f"{key}.points.json", raw_dir / f"{key}-points.json"):
        if cand.exists():
            return cand
    return None


def _load_batch_spec(manifest_arg: Path, raw_dir: Path) -> tuple[list[dict], dict[str, str], str | None]:
    """Parse --manifest (JSON file or staging directory) into (items, player_presets, default_player_preset)."""
    items: list[dict] = []
    player_presets: dict[str, str] = {}
    default_preset: str | None = None

    if manifest_arg.is_file():
        data = json.loads(manifest_arg.read_text(encoding="utf-8"))
        if isinstance(data, list):
            items = [dict(x) for x in data if isinstance(x, dict)]
        elif isinstance(data, dict):
            if isinstance(data.get("player_presets"), dict):
                player_presets.update({str(k): str(v) for k, v in data["player_presets"].items()})
            if data.get("default_player_preset"):
                default_preset = str(data["default_player_preset"])
            raw_f = data.get("fighters", data.get("entries", data.get("items")))
            if isinstance(raw_f, list):
                items = [dict(x) for x in raw_f if isinstance(x, dict)]
            elif isinstance(raw_f, dict):
                for k, v in raw_f.items():
                    rec = dict(v) if isinstance(v, dict) else {}
                    rec.setdefault("key", str(k))
                    items.append(rec)
            elif "key" in data:
                items = [dict(data)]
        else:
            raise ValueError(f"Unsupported manifest JSON shape in {manifest_arg}")
    elif manifest_arg.is_dir():
        # Collect per-character staging JSONs (skipping *.points.json, *-points.json, *-meta.json, presence_metrics.json)
        staging_jsons = sorted(
            p
            for p in manifest_arg.glob("*.json")
            if not p.name.endswith((".points.json", "-points.json", "-meta.json"))
            and p.name != "presence_metrics.json"
        )
        seen_keys: set[str] = set()
        for jp in staging_jsons:
            sub_items, sub_presets, sub_def = _load_batch_spec(jp, raw_dir)
            player_presets.update(sub_presets)
            if sub_def and not default_preset:
                default_preset = sub_def
            for it in sub_items:
                k = str(it.get("key", "")).strip()
                if k and k not in seen_keys:
                    items.append(it)
                    seen_keys.add(k)
        # If no staging JSONs were present in the directory, auto-discover <key>.png + points in raw_dir
        if not items:
            for png in sorted(raw_dir.glob("*.png")):
                if png.name.endswith(("-map.png", "-out.png", "-sheet.png")) or png.stem == "rig-debug-sheet":
                    continue
                key = png.stem
                if _find_points_file(raw_dir, key) is not None:
                    items.append({"key": key})
    else:
        raise FileNotFoundError(f"--manifest path does not exist: {manifest_arg}")

    return items, player_presets, default_preset


def _save_debug_sheet(thumbs: list[tuple[str, str, Image.Image]], dbg_path: Path) -> None:
    if not thumbs:
        return
    cols = min(6, max(1, len(thumbs)))
    rows = (len(thumbs) + cols - 1) // cols
    cw, ch = 440, 590
    sheet = Image.new("RGB", (cols * cw, rows * ch), (20, 22, 26))
    draw = ImageDraw.Draw(sheet)
    for idx, (k, sub_lbl, im) in enumerate(thumbs):
        r, c = divmod(idx, cols)
        x, y = c * cw, r * ch
        sheet.paste(im, (x + (cw - im.width) // 2, y + 24))
        draw.text((x + 10, y + 6), f"{k} ({sub_lbl})", fill=(255, 235, 160))
    _atomic_save_image(sheet, dbg_path)
    print(f"Saved rig debug sheet: {dbg_path}")


def _load_tribulation_elements() -> dict[str, str]:
    elems = dict(TRIBULATION_FALLBACK_ELEMENTS)
    if not TRIBULATION_DATA_PATH.exists():
        return elems
    try:
        raw = json.loads(TRIBULATION_DATA_PATH.read_text(encoding="utf-8"))
        for b in raw.get("bosses", []):
            bid = str(b.get("id", "")).strip()
            if not bid:
                continue
            purity = b.get("build", {}).get("purity", {})
            if isinstance(purity, dict) and purity:
                top_elem = max(purity.items(), key=lambda kv: float(kv[1]))[0]
                norm = ELEMENT_ALIASES.get(str(top_elem).lower())
                if norm:
                    elems[bid] = norm
    except Exception:
        pass
    return elems


def _build_boss_sockets(w: int, h: int, pts: dict | None, existing_sockets: dict | None) -> dict[str, list[float]]:
    if pts:
        def _pt(name: str, default: tuple[float, float]) -> list[float]:
            v = pts.get(name)
            if isinstance(v, list) and len(v) >= 2:
                return [round(float(v[0]), 1), round(float(v[1]), 1)]
            return [round(default[0], 1), round(default[1], 1)]

        head = _pt("head", (w * 0.48, h * 0.36))
        neck = _pt("neck", (w * 0.47, h * 0.47))
        chest = _pt("chest", (w * 0.44, h * 0.52))
        core = _pt("core", (w * 0.44, h * 0.57))
        hand = _pt("hand", (w * 0.24, h * 0.44))
        return {
            "ground": [round(w * 0.5, 1), round(float(h), 1)],
            "head": head,
            "neck": neck,
            "chest": chest,
            "core": core,
            "hand": hand,
            "weapon_base": list(hand),
            "weapon_tip": list(hand),
            "back": [round(min(w - 20.0, chest[0] + w * 0.14), 1), round(chest[1] - h * 0.03, 1)],
            "above": [head[0], round(max(20.0, head[1] - h * 0.16), 1)],
        }
    if existing_sockets:
        return json.loads(json.dumps(existing_sockets))
    # Canonical default landmarks for 1024x1536 left-facing tribulation lords & spirit beasts
    return {
        "ground": [round(w * 0.5, 1), round(float(h), 1)],
        "head": [round(w * 0.48, 1), round(h * 0.36, 1)],
        "neck": [round(w * 0.47, 1), round(h * 0.47, 1)],
        "chest": [round(w * 0.44, 1), round(h * 0.52, 1)],
        "core": [round(w * 0.44, 1), round(h * 0.56, 1)],
        "hand": [round(w * 0.23, 1), round(h * 0.44, 1)],
        "weapon_base": [round(w * 0.23, 1), round(h * 0.44, 1)],
        "weapon_tip": [round(w * 0.23, 1), round(h * 0.44, 1)],
        "back": [round(w * 0.58, 1), round(h * 0.50, 1)],
        "above": [round(w * 0.48, 1), round(h * 0.21, 1)],
    }


def register_all_bosses_and_beasts(
    manifest: dict,
    points_dir: Path | None = None,
) -> tuple[int, int, int]:
    """Register all 15 tribulation bosses + 16 spirit beasts into manifest['bosses'] cleanly.

    Returns (tribulation_count, beast_count, custom_points_applied).
    """
    bosses = manifest.setdefault("bosses", {})
    trib_elems = _load_tribulation_elements()
    trib_count = 0
    beast_count = 0
    pts_applied = 0

    def _load_pts(boss_id: str) -> dict | None:
        if not points_dir:
            return None
        for cand in (points_dir / f"{boss_id}.points.json", points_dir / f"{boss_id}-points.json"):
            if cand.exists():
                return json.loads(cand.read_text(encoding="utf-8"))
        return None

    # 1. All 15 Heavenly Tribulation bosses (two-phase storm -> lord)
    if TRIBULATION_PORTRAITS_DIR.is_dir():
        for storm_p in sorted(TRIBULATION_PORTRAITS_DIR.glob("*.webp")):
            if storm_p.stem.endswith(("__p1", "__p2")):
                continue
            bid = storm_p.stem
            lord_p = TRIBULATION_PORTRAITS_DIR / f"{bid}__p2.webp"
            if not lord_p.exists():
                continue
            w, h = Image.open(lord_p).size
            existing = bosses.get(bid, {}) if isinstance(bosses.get(bid), dict) else {}
            pts = _load_pts(bid)
            if pts is not None:
                pts_applied += 1
            sockets = _build_boss_sockets(w, h, pts, existing.get("sockets"))
            bosses[bid] = {
                "kind": "tribulation",
                "element": trib_elems.get(bid, existing.get("element", "loi")),
                "storm_tex": f"res://assets/portraits/tribulation/{storm_p.name}",
                "lord_tex": f"res://assets/portraits/tribulation/{lord_p.name}",
                "w": int(w),
                "h": int(h),
                "m": 0,
                "pic_w": int(w),
                "pic_h": int(h),
                "design_height": int(existing.get("design_height", 430)),
                "stand": [round(w * 0.5, 1), round(float(h), 1)],
                "sockets": sockets,
            }
            trib_count += 1

    # 2. All 16 Spirit Beasts (single-painting living boss display, no storm_tex)
    if BEAST_PORTRAITS_DIR.is_dir():
        for beast_p in sorted(BEAST_PORTRAITS_DIR.glob("*.webp")):
            bid = beast_p.stem
            w, h = Image.open(beast_p).size
            existing = bosses.get(bid, {}) if isinstance(bosses.get(bid), dict) else {}
            pts = _load_pts(bid)
            if pts is not None:
                pts_applied += 1
            sockets = _build_boss_sockets(w, h, pts, existing.get("sockets"))
            res_tex = f"res://assets/portraits/beasts/{beast_p.name}"
            bosses[bid] = {
                "kind": "beast",
                "element": BEAST_ELEMENTS.get(bid, existing.get("element", "kim")),
                "tex": res_tex,
                "lord_tex": res_tex,
                "w": int(w),
                "h": int(h),
                "m": 0,
                "pic_w": int(w),
                "pic_h": int(h),
                "design_height": int(existing.get("design_height", 400)),
                "stand": [round(w * 0.5, 1), round(float(h), 1)],
                "sockets": sockets,
            }
            beast_count += 1

    return trib_count, beast_count, pts_applied


def cmd_install_batch(args: argparse.Namespace) -> None:
    raw_dir: Path = args.raw_dir
    manifest_in: Path = args.manifest
    manifest_out: Path = args.manifest_out
    default_style: str = args.style

    items, batch_presets, batch_default_preset = _load_batch_spec(manifest_in, raw_dir)
    name_index = _load_cast_name_index()
    manifest = load_manifest(manifest_out)
    existing_fighters = manifest.setdefault("fighters", {})

    rigged_count = 0
    skipped: list[str] = []
    thumbs: list[tuple[str, str, Image.Image]] = []

    for spec in items:
        key = str(spec.get("key", "")).strip()
        if not key:
            continue
        style = str(spec.get("style", default_style)).strip().lower()
        if style not in WORK_BODY_H:
            raise ValueError(f"Unsupported style '{style}' for {key}")

        png_spec = spec.get("png")
        src_png = Path(png_spec) if png_spec else (raw_dir / f"{key}.png")
        if not src_png.is_absolute() and not src_png.exists():
            src_png = raw_dir / src_png
        pts_json = _find_points_file(raw_dir, key, spec.get("points"))

        if not src_png.exists() or pts_json is None:
            skipped.append(f"{key} (png={src_png.exists()}, points={pts_json is not None})")
            continue

        # Infer source label from paint_character.py's <key>-meta.json when omitted
        source_lbl = str(spec.get("source", "")).strip()
        if not source_lbl:
            meta_p = raw_dir / f"{key}-meta.json"
            if meta_p.exists():
                try:
                    pm = json.loads(meta_p.read_text(encoding="utf-8"))
                    source_lbl = f"swarm_{pm.get('provider', 'painted')}_{pm.get('model', 'v1')}"
                except Exception:
                    source_lbl = "swarm_painted_v1"
            else:
                source_lbl = "swarm_painted_v1"

        prev = existing_fighters.get(key, {}) if isinstance(existing_fighters.get(key), dict) else {}
        display_name = str(spec.get("name") or prev.get("name") or name_index.get(key) or key)
        archetype = str(spec.get("archetype") or prev.get("archetype") or "custom")
        is_master = bool(spec["is_master"]) if "is_master" in spec else bool(prev.get("is_master", False))

        if args.dry:
            print(f"[DRY-RUN] would rig {key} ({style}) <- {src_png.name} + {pts_json.name} | name={display_name} | source={source_lbl}")
            rigged_count += 1
            if spec.get("preset_id"):
                batch_presets[str(spec["preset_id"])] = key
            continue

        entry, dbg = rig_fighter_from_files(key=key, src_png=src_png, pts_json=pts_json, style=style)
        merged = dict(prev)
        merged["name"] = display_name
        merged["archetype"] = archetype
        merged["is_master"] = is_master
        merged["source"] = source_lbl
        if spec.get("portrait"):
            merged["portrait"] = str(spec["portrait"])
        merged[style] = entry
        existing_fighters[key] = merged

        if spec.get("preset_id"):
            batch_presets[str(spec["preset_id"])] = key
        thumbs.append((key, archetype, dbg))
        rigged_count += 1

    if batch_presets:
        presets_map = manifest.setdefault("player_presets", {})
        presets_map.update(batch_presets)
    if batch_default_preset:
        manifest["default_player_preset"] = batch_default_preset

    if args.include_bosses:
        tc, bc, pc = register_all_bosses_and_beasts(manifest, points_dir=args.boss_points_dir)
        print(f"Registered bosses/beasts: {tc} tribulation + {bc} beasts ({pc} with custom vision points)")

    if args.dry:
        print(
            f"[DRY-RUN summary] ready={rigged_count}, skipped={len(skipped)}, "
            f"existing_preserved={len(existing_fighters)}, player_presets={len(manifest.get('player_presets', {}))}, "
            f"bosses={len(manifest.get('bosses', {}))}"
        )
        for s in skipped:
            print(f"  skipped: {s}")
        return

    dbg_path = args.debug_sheet or (raw_dir / "rig-debug-sheet.png")
    _save_debug_sheet(thumbs, dbg_path)
    save_manifest(manifest, manifest_out)
    print(f"Batch install complete: rigged={rigged_count}, skipped={len(skipped)}")
    for s in skipped:
        print(f"  skipped: {s}")


def cmd_register_bosses(args: argparse.Namespace) -> None:
    manifest = load_manifest(args.manifest_out)
    tc, bc, pc = register_all_bosses_and_beasts(manifest, points_dir=args.points_dir)
    if args.dry:
        print(
            f"[DRY-RUN register-bosses] {tc} tribulation bosses + {bc} spirit beasts "
            f"= {tc + bc} total ({pc} with custom points); existing fighters preserved={len(manifest.get('fighters', {}))}"
        )
        for bid, rec in sorted(manifest["bosses"].items()):
            print(f"  {bid:26} | {rec.get('kind', '?'):11} | elem={rec.get('element', '?'):5} | {rec['w']}x{rec['h']} | two_phase={'storm_tex' in rec}")
        return
    save_manifest(manifest, args.manifest_out)
    print(f"Registered {tc} tribulation bosses + {bc} spirit beasts ({pc} custom vision points).")


def main() -> None:
    parser = argparse.ArgumentParser(description="Auto-rig and install Living Fighters assets.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("install-demos", help="Install approved demo women (lang_hong_tieu & so_ngoc_ho).")

    p_all = sub.add_parser("install-all", help="Install demo women + auto-rig all available masters + merge into fighters.json.")
    p_all.add_argument("keys", nargs="*", help="Optional subset of master keys to rig.")

    p_batch = sub.add_parser(
        "install-batch",
        help="Incrementally rig staged fighters & merge into assets/fighters/fighters.json without wiping existing entries.",
    )
    p_batch.add_argument("--manifest", required=True, type=Path, help="Batch JSON file or staging directory.")
    p_batch.add_argument("--raw-dir", required=True, type=Path, help="Directory containing <key>.png and <key>.points.json.")
    p_batch.add_argument("--style", choices=("painted", "chibi"), default="painted")
    p_batch.add_argument("--debug-sheet", type=Path, default=None, help="Optional path for rig debug contact sheet.")
    p_batch.add_argument("--include-bosses", action="store_true", help="Also register all 15 tribulation bosses & 16 spirit beasts.")
    p_batch.add_argument("--boss-points-dir", type=Path, default=None, help="Optional dir with boss/beast <id>.points.json files.")
    p_batch.add_argument("--manifest-out", type=Path, default=DEFAULT_MANIFEST_PATH, help="Target fighters.json path.")
    p_batch.add_argument("--dry", action="store_true", help="Preview batch rigging & merge without writing files.")

    p_boss = sub.add_parser(
        "register-bosses",
        help="Register all 15 tribulation bosses & 16 spirit beasts into assets/fighters/fighters.json.",
    )
    p_boss.add_argument("--points-dir", type=Path, default=None, help="Optional dir with <boss_id>.points.json vision landmarks.")
    p_boss.add_argument("--manifest-out", type=Path, default=DEFAULT_MANIFEST_PATH, help="Target fighters.json path.")
    p_boss.add_argument("--dry", action="store_true", help="Preview boss/beast registrations without writing files.")

    args = parser.parse_args()

    if args.cmd == "install-batch":
        cmd_install_batch(args)
        return

    if args.cmd == "register-bosses":
        cmd_register_bosses(args)
        return

    fighters = install_demo_women()

    if args.cmd == "install-demos":
        write_manifest(fighters)
        return

    keys = args.keys or [m["key"] for m in R.MASTER_FIGHTERS]
    thumbs: list[tuple[str, str, Image.Image]] = []
    for k in keys:
        if not (R.BUILD_DIR / f"{k}.png").exists() or not (R.BUILD_DIR / f"{k}.points.json").exists():
            print(f"Skipping {k}: missing PNG or points JSON")
            continue
        meta = R.MASTER_BY_KEY[k]
        entry, dbg = rig_master(k, style="painted")
        fighters[k] = {
            "name": meta["name"],
            "archetype": meta["archetype"],
            "is_master": True,
            "source": "master_codex_v1",
            "painted": entry,
        }
        thumbs.append((k, meta["archetype"], dbg))

    _save_debug_sheet(thumbs, R.BUILD_DIR / "rig-debug-sheet.png")
    write_manifest(fighters)


if __name__ == "__main__":
    main()
