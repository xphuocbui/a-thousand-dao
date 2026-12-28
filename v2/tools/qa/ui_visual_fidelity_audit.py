#!/usr/bin/env python3
"""Wave 20 automated visual fidelity, sharpness, DPR & animation audit (`IC-W20-07`).

Computes per-screen v1-vs-v2 metrics across the 1920x1080 manifest:
  - PIL `FIND_EDGES` sharpness ratio (exact baseline formula: 01_map=0.807, 09_dao_do=0.790, 28_combat=0.520)
  - 4-neighbor discrete Laplacian sharpness ratio
  - Sobel gradient magnitude ratio
  - Full-resolution & 160x90 regional RGB MAD (0..255)
  - Optional ROI checks (ocean, hills, vortex, minimap, rosewood gutters, interior parchment)
  - Optional live DOM/WebGL probe evaluation (`blurryImgs`, DPR, modals, 650ms Đạo Đồ delta)

Outputs strictly LF JSON scorecard + Markdown summary table.
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import subprocess
import sys
from typing import Any

try:
    from PIL import Image, ImageChops, ImageFilter, ImageStat
except ImportError as exc:
    raise SystemExit(
        "Missing dependency 'Pillow'. Install with: python -I -m pip install pillow numpy"
    ) from exc

try:
    import numpy as np
except ImportError as exc:
    raise SystemExit(
        "Missing dependency 'numpy'. Install with: python -I -m pip install pillow numpy"
    ) from exc

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_MANIFEST = SCRIPT_DIR / "ui_visual_manifest.json"
DEFAULT_PROBE_SCRIPT = SCRIPT_DIR / "ui_live_probe.mjs"
DEFAULT_TERRAIN_SHADER = REPO_ROOT / "v2/apps/web/src/render/map/map_terrain_shader.ts"
DEFAULT_V1_DIR = pathlib.Path("production/qa/ui-visual-clone/v1-1080p")
DEFAULT_V2_DIR = pathlib.Path("production/qa/ui-visual-clone/v2-1080p")
DEFAULT_OUT = pathlib.Path("production/qa/ui-visual-clone/preflight_scorecard.json")


def find_edges_mean(img_rgb: Image.Image) -> float:
    """Mean edge response using PIL FIND_EDGES on luminance (matches baseline)."""
    gray = img_rgb.convert("L")
    return float(ImageStat.Stat(gray.filter(ImageFilter.FIND_EDGES)).mean[0])


def laplacian_mean(img_rgb: Image.Image) -> float:
    """Mean absolute 4-neighbor discrete Laplacian magnitude on luminance."""
    arr = np.asarray(img_rgb.convert("L"), dtype=np.float32)
    if arr.shape[0] < 3 or arr.shape[1] < 3:
        return 0.0
    lap = (
        arr[:-2, 1:-1]
        + arr[2:, 1:-1]
        + arr[1:-1, :-2]
        + arr[1:-1, 2:]
        - 4.0 * arr[1:-1, 1:-1]
    )
    return float(np.abs(lap).mean())


def sobel_mean(img_rgb: Image.Image) -> float:
    """Mean Sobel gradient magnitude on luminance."""
    arr = np.asarray(img_rgb.convert("L"), dtype=np.float32)
    if arr.shape[0] < 3 or arr.shape[1] < 3:
        return 0.0
    gx = (
        -arr[:-2, :-2]
        + arr[:-2, 2:]
        - 2.0 * arr[1:-1, :-2]
        + 2.0 * arr[1:-1, 2:]
        - arr[2:, :-2]
        + arr[2:, 2:]
    )
    gy = (
        -arr[:-2, :-2]
        - 2.0 * arr[:-2, 1:-1]
        - arr[:-2, 2:]
        + arr[2:, :-2]
        + 2.0 * arr[2:, 1:-1]
        + arr[2:, 2:]
    )
    return float(np.hypot(gx, gy).mean())


def mean_rgb(img_rgb: Image.Image) -> list[float]:
    """Mean [R, G, B] rounded to 1 decimal."""
    vals = ImageStat.Stat(img_rgb).mean[:3]
    return [round(float(v), 1) for v in vals]


def rgb_mad(img1: Image.Image, img2: Image.Image) -> float:
    """Mean absolute RGB difference (0..255) across aligned images."""
    if img1.size != img2.size:
        img2 = img2.resize(img1.size, Image.Resampling.BILINEAR)
    diff = ImageChops.difference(img1, img2)
    vals = ImageStat.Stat(diff).mean[:3]
    return float(sum(vals) / 3.0)


def bright_pixel_pct(img_rgb: Image.Image, threshold: float = 200.0) -> float:
    """Percentage of pixels whose Rec.709 luminance exceeds threshold."""
    arr = np.asarray(img_rgb, dtype=np.float32)
    luma = 0.2126 * arr[:, :, 0] + 0.7152 * arr[:, :, 1] + 0.0722 * arr[:, :, 2]
    return float((luma > threshold).mean() * 100.0)


def dark_ink_pct(img_rgb: Image.Image, luma_max: float = 75.0) -> float:
    """Percentage of dark ink pixels whose Rec.709 luminance is below luma_max."""
    arr = np.asarray(img_rgb, dtype=np.float32)
    luma = 0.2126 * arr[:, :, 0] + 0.7152 * arr[:, :, 1] + 0.0722 * arr[:, :, 2]
    return float((luma < luma_max).mean() * 100.0)


def safe_ratio(num: float, den: float) -> float:
    """Safe division rounded to 3 decimals (1.0 when both are 0)."""
    if den <= 1e-6:
        return 1.0 if num <= 1e-6 else 0.0
    return round(num / den, 3)


def _crop_box(img: Image.Image, box: list[int]) -> Image.Image:
    x1, y1, x2, y2 = box
    w, h = img.size
    return img.crop((max(0, x1), max(0, y1), min(w, x2), min(h, y2)))


def compare_pair(v1_img: Image.Image, v2_img: Image.Image) -> dict[str, Any]:
    """Compute full sharpness & color fidelity metrics for a pair of RGB images."""
    v1_edge = find_edges_mean(v1_img)
    v2_edge = find_edges_mean(v2_img)
    v1_lap = laplacian_mean(v1_img)
    v2_lap = laplacian_mean(v2_img)
    v1_sob = sobel_mean(v1_img)
    v2_sob = sobel_mean(v2_img)
    mad_full = rgb_mad(v1_img, v2_img)
    mad_160 = rgb_mad(
        v1_img.resize((160, 90), Image.Resampling.BILINEAR),
        v2_img.resize((160, 90), Image.Resampling.BILINEAR),
    )
    return {
        "v1_edge": round(v1_edge, 2),
        "v2_edge": round(v2_edge, 2),
        "sharpness_ratio": safe_ratio(v2_edge, v1_edge),
        "v1_laplacian": round(v1_lap, 2),
        "v2_laplacian": round(v2_lap, 2),
        "laplacian_ratio": safe_ratio(v2_lap, v1_lap),
        "v1_sobel": round(v1_sob, 2),
        "v2_sobel": round(v2_sob, 2),
        "sobel_ratio": safe_ratio(v2_sob, v1_sob),
        "rgb_mad_255": round(mad_full, 2),
        "rgb_mad_160x90": round(mad_160, 2),
        "v1_mean_rgb": mean_rgb(v1_img),
        "v2_mean_rgb": mean_rgb(v2_img),
    }


def evaluate_rois(
    rois: list[dict[str, Any]],
    v1_img: Image.Image,
    v2_img: Image.Image,
) -> list[dict[str, Any]]:
    """Evaluate all configured ROI bounding-box checks on a matched screen pair."""
    out: list[dict[str, Any]] = []
    for roi in rois:
        box = roi["box"]
        c1 = _crop_box(v1_img, box)
        c2 = _crop_box(v2_img, box)
        metrics = compare_pair(c1, c2)
        item: dict[str, Any] = {
            "name": roi["name"],
            "box": box,
            **metrics,
        }
        if "brightLumaThreshold" in roi:
            thr = float(roi["brightLumaThreshold"])
            item["v1_bright_pct"] = round(bright_pixel_pct(c1, thr), 3)
            item["v2_bright_pct"] = round(bright_pixel_pct(c2, thr), 3)
            if "brightPctMin" in roi:
                item["brightPctMin"] = float(roi["brightPctMin"])
        if "sharpnessRatioMin" in roi:
            item["sharpnessRatioMin"] = float(roi["sharpnessRatioMin"])
        if "rgbMadMax" in roi:
            item["rgbMadMax"] = float(roi["rgbMadMax"])
        if "maxMeanRgb" in roi:
            item["maxMeanRgb"] = [float(x) for x in roi["maxMeanRgb"]]
        if "darkInkLumaMax" in roi or "darkInkRatioMax" in roi:
            luma_max = float(roi.get("darkInkLumaMax", 75.0))
            v1_dark = dark_ink_pct(c1, luma_max)
            v2_dark = dark_ink_pct(c2, luma_max)
            item["darkInkLumaMax"] = luma_max
            item["v1_dark_ink_pct"] = round(v1_dark, 3)
            item["v2_dark_ink_pct"] = round(v2_dark, 3)
            item["dark_ink_ratio"] = safe_ratio(v2_dark, max(v1_dark, 0.25))
            if "darkInkRatioMax" in roi:
                item["darkInkRatioMax"] = float(roi["darkInkRatioMax"])
        out.append(item)
    return out


def _fmt_path(path: pathlib.Path) -> str:
    return str(path).replace("\\", "/")


def _matches_filter(entry: dict[str, Any], screens: set[str] | None) -> bool:
    if not screens:
        return True
    if entry["id"] in screens:
        return True
    for key in ("v1", "v2"):
        val = entry.get(key)
        if val and pathlib.PurePosixPath(val).stem in screens:
            return True
    return False


def audit_screens(
    manifest: dict[str, Any],
    v1_dir: pathlib.Path,
    v2_dir: pathlib.Path,
    screens_filter: set[str] | None = None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Compare all matched v1/v2 screenshots listed in manifest."""
    results: list[dict[str, Any]] = []
    missing: list[dict[str, Any]] = []
    for entry in manifest.get("screens", []):
        if not _matches_filter(entry, screens_filter):
            continue
        v1_rel = entry.get("v1")
        v2_rel = entry.get("v2")
        if not v1_rel or not v2_rel:
            continue
        v1_path = v1_dir / v1_rel
        v2_path = v2_dir / v2_rel
        if not v1_path.is_file() or not v2_path.is_file():
            missing.append(
                {
                    "screen": entry["id"],
                    "v1": _fmt_path(v1_path),
                    "v1_exists": v1_path.is_file(),
                    "v2": _fmt_path(v2_path),
                    "v2_exists": v2_path.is_file(),
                }
            )
            continue
        with Image.open(v1_path) as raw1, Image.open(v2_path) as raw2:
            img1 = raw1.convert("RGB")
            img2 = raw2.convert("RGB")
            metrics = compare_pair(img1, img2)
            roi_results = evaluate_rois(entry.get("rois", []), img1, img2)
        record: dict[str, Any] = {
            **metrics,
            "screen": entry["id"],
            "mode": entry.get("mode", "mortal"),
            "v1": _fmt_path(v1_path),
            "v2": _fmt_path(v2_path),
            "thresholds": entry.get("thresholds", {}),
        }
        if roi_results:
            record["rois"] = roi_results
        results.append(record)
    return results, missing


_BLOCK_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)
_LINE_COMMENT_RE = re.compile(r"//[^\n]*")
_IS_SEAM_RE = re.compile(r"\bisSeam\b")


def check_terrain_shader_no_is_seam(
    shader_path: pathlib.Path | None = None,
) -> list[dict[str, Any]]:
    """Static shift-left guard ensuring `map_terrain_shader.ts` has zero `isSeam` hover illumination."""
    target = shader_path if shader_path is not None else DEFAULT_TERRAIN_SHADER
    if not target.is_file():
        return []
    src = target.read_text(encoding="utf-8")
    stripped = _LINE_COMMENT_RE.sub("", _BLOCK_COMMENT_RE.sub("", src))
    matches = _IS_SEAM_RE.findall(stripped)
    if not matches:
        return []
    return [
        {
            "check": "MAP_TERRAIN_SHADER_IS_SEAM",
            "screen": "map",
            "actual": {"path": _fmt_path(target), "occurrences": len(matches)},
            "expected": "zero isSeam border-tile hover illumination in map_terrain_shader.ts",
        }
    ]


def evaluate_probe_gates(
    live_probe: dict[str, Any] | None,
    defaults: dict[str, Any],
) -> list[dict[str, Any]]:
    """Evaluate live DOM/WebGL/map-continuity probe gates."""
    failures: list[dict[str, Any]] = []
    if not live_probe:
        return failures
    def_dpr_ratio = float(defaults.get("dprRatioMin", 0.98))
    for img in live_probe.get("blurryImgs", []):
        failures.append(
            {
                "check": "blurry_img",
                "screen": img.get("screen", "unknown"),
                "actual": {
                    "src": img.get("src"),
                    "ratio": img.get("ratio"),
                    "aspectDistortion": img.get("aspectDistortion"),
                    "broken": img.get("broken", False),
                },
                "expected": f"ratio >= {defaults.get('blurRatioMin', 0.85)} and aspect <= {defaults.get('aspectDistortionMax', 2.0)}",
            }
        )
    for canvas in live_probe.get("canvases", []):
        dpr = float(canvas.get("devicePixelRatio", live_probe.get("dpr", 1.0)) or 1.0)
        eff = float(canvas.get("effectiveDpr", 0.0) or 0.0)
        if eff < dpr * def_dpr_ratio:
            failures.append(
                {
                    "check": "canvas_dpr",
                    "screen": canvas.get("screen", "unknown"),
                    "actual": {"effectiveDpr": eff, "devicePixelRatio": dpr},
                    "expected": f"effectiveDpr >= {round(dpr * def_dpr_ratio, 3)}",
                }
            )
    for modal in live_probe.get("modalChecks", []):
        if not modal.get("found", False):
            continue
        if not modal.get("overflowOk", True):
            failures.append(
                {
                    "check": "modal_overflow",
                    "screen": modal.get("screen", "unknown"),
                    "actual": {
                        "scrollHeight": modal.get("scrollHeight"),
                        "clientHeight": modal.get("clientHeight"),
                    },
                    "expected": "scrollHeight <= clientHeight + 2",
                }
            )
        if int(modal.get("rawCheckboxCount", 0)) > 0:
            failures.append(
                {
                    "check": "modal_raw_checkbox",
                    "screen": modal.get("screen", "unknown"),
                    "actual": modal.get("rawCheckboxCount"),
                    "expected": "== 0",
                }
            )
    anim = live_probe.get("daoDoAnimation")
    if isinstance(anim, dict):
        reduced = bool(anim.get("reducedMotion", False))
        identical = bool(anim.get("identicalFrames", True))
        delta = int(anim.get("renderCountDelta", 0))
        if reduced:
            if not identical:
                failures.append(
                    {
                        "check": "dao_do_reduced_motion_freeze",
                        "screen": "dao_do",
                        "actual": {"identicalFrames": identical, "renderCountDelta": delta},
                        "expected": "identicalFrames == true",
                    }
                )
        elif identical or delta == 0:
            failures.append(
                {
                    "check": "dao_do_animation_frozen",
                    "screen": "dao_do",
                    "actual": {"identicalFrames": identical, "renderCountDelta": delta},
                    "expected": "identicalFrames == false and renderCountDelta > 0",
                }
            )
    map_audit = live_probe.get("mapAudit")
    if isinstance(map_audit, dict) and map_audit.get("lens") == "sect_realms":
        untinted = int(map_audit.get("untintedInHeldRegionCount", 0) or 0)
        if untinted > 0:
            failures.append(
                {
                    "check": "MAP_UNTINTED_EXCLAVES",
                    "screen": "01_map",
                    "actual": {
                        "untintedInHeldRegionCount": untinted,
                        "lens": map_audit.get("lens"),
                    },
                    "expected": "untintedInHeldRegionCount == 0",
                }
            )
        intra_double = int(map_audit.get("intraRegionDoubleBorderCount", 0) or 0)
        if intra_double > 0:
            failures.append(
                {
                    "check": "MAP_INTRA_REGION_DOUBLE_BORDERS",
                    "screen": "01_map",
                    "actual": {
                        "intraRegionDoubleBorderCount": intra_double,
                        "lens": map_audit.get("lens"),
                    },
                    "expected": "intraRegionDoubleBorderCount == 0",
                }
            )
    map_interact = live_probe.get("mapInteractionParity")
    if isinstance(map_interact, dict):
        hover_prov = int(map_interact.get("hoverProvinceId", 0) or 0)
        px_per_tile = float(map_interact.get("pxPerTile", 0.0) or 0.0)
        if hover_prov <= 0 or px_per_tile < 16.0:
            failures.append(
                {
                    "check": "MAP_ZOOM_HOVER_MISSING",
                    "screen": "01_map",
                    "actual": {
                        "hoverProvinceId": hover_prov,
                        "pxPerTile": px_per_tile,
                    },
                    "expected": "hoverProvinceId > 0 and pxPerTile >= 16",
                }
            )
        if map_interact.get("provincesWindowOpened") is not True:
            failures.append(
                {
                    "check": "MAP_PROVINCE_CLICK_NO_WINDOW",
                    "screen": "01_map",
                    "actual": map_interact.get("provincesWindowOpened"),
                    "expected": True,
                }
            )
        if map_interact.get("lockedTooltipOpened") is True:
            failures.append(
                {
                    "check": "MAP_PROVINCE_CLICK_LOCKED_TOOLTIP",
                    "screen": "01_map",
                    "actual": True,
                    "expected": False,
                }
            )
    dao_hover = live_probe.get("daoDoHoverParity")
    if isinstance(dao_hover, dict):
        notable_present = dao_hover.get("notableCardPresent") is True
        road_present = dao_hover.get("roadCardPresent") is True
        if not notable_present or not road_present:
            failures.append(
                {
                    "check": "DAO_DO_HOVER_CARD_MISSING",
                    "screen": "dao_do",
                    "actual": {
                        "notableCardPresent": notable_present,
                        "roadCardPresent": road_present,
                    },
                    "expected": "notableCardPresent == true and roadCardPresent == true",
                }
            )
        notable_title = str(dao_hover.get("notableTitle") or "").strip()
        road_title = str(dao_hover.get("roadTitle") or "").strip()
        if notable_title == "" or road_title == "":
            failures.append(
                {
                    "check": "DAO_DO_HOVER_BLANK_TITLE",
                    "screen": "dao_do",
                    "actual": {
                        "notableTitle": notable_title,
                        "roadTitle": road_title,
                    },
                    "expected": "non-empty notableTitle and roadTitle",
                }
            )
        if dao_hover.get("notableHasMedallion") is not True:
            failures.append(
                {
                    "check": "DAO_DO_HOVER_MEDALLION_MISSING",
                    "screen": "dao_do",
                    "actual": dao_hover.get("notableHasMedallion"),
                    "expected": True,
                }
            )
        if (
            dao_hover.get("genericTooltipVisible") is True
            or dao_hover.get("genericBreakdownVisible") is True
        ):
            failures.append(
                {
                    "check": "DAO_DO_HOVER_GENERIC_TOOLTIP",
                    "screen": "dao_do",
                    "actual": {
                        "genericTooltipVisible": dao_hover.get("genericTooltipVisible"),
                        "genericBreakdownVisible": dao_hover.get("genericBreakdownVisible"),
                    },
                    "expected": "genericTooltipVisible == false and genericBreakdownVisible == false",
                }
            )
        if dao_hover.get("dualSurfaceDetected") is True:
            failures.append(
                {
                    "check": "DAO_DO_CLICK_DUAL_SURFACE",
                    "screen": "dao_do",
                    "actual": True,
                    "expected": False,
                }
            )
    return failures


def evaluate_gate(
    screen_results: list[dict[str, Any]],
    live_probe: dict[str, Any] | None,
    defaults: dict[str, Any],
) -> list[dict[str, Any]]:
    """Return list of blocking gate failures across image metrics and live probe."""
    failures: list[dict[str, Any]] = []
    def_sharp = float(defaults.get("sharpnessRatioMin", 0.85))
    def_mad = float(defaults.get("rgbMadMax", 35.0))

    for rec in screen_results:
        sid = rec["screen"]
        thr = rec.get("thresholds") or {}
        min_sharp = float(thr.get("sharpnessRatioMin", def_sharp))
        max_mad = float(thr.get("rgbMadMax", def_mad))
        if rec["sharpness_ratio"] < min_sharp:
            failures.append(
                {
                    "check": "sharpness_ratio",
                    "screen": sid,
                    "actual": rec["sharpness_ratio"],
                    "expected": f">= {min_sharp}",
                }
            )
        if rec["rgb_mad_255"] > max_mad:
            failures.append(
                {
                    "check": "rgb_mad_255",
                    "screen": sid,
                    "actual": rec["rgb_mad_255"],
                    "expected": f"<= {max_mad}",
                }
            )
        for roi in rec.get("rois", []):
            rname = f"{sid}:{roi['name']}"
            if "sharpnessRatioMin" in roi and roi["sharpness_ratio"] < roi["sharpnessRatioMin"]:
                failures.append(
                    {
                        "check": "roi_sharpness_ratio",
                        "screen": rname,
                        "actual": roi["sharpness_ratio"],
                        "expected": f">= {roi['sharpnessRatioMin']}",
                    }
                )
            if "rgbMadMax" in roi and roi["rgb_mad_255"] > roi["rgbMadMax"]:
                failures.append(
                    {
                        "check": "roi_rgb_mad_255",
                        "screen": rname,
                        "actual": roi["rgb_mad_255"],
                        "expected": f"<= {roi['rgbMadMax']}",
                    }
                )
            if "brightPctMin" in roi and roi.get("v2_bright_pct", 0.0) < roi["brightPctMin"]:
                failures.append(
                    {
                        "check": "roi_bright_pct",
                        "screen": rname,
                        "actual": roi.get("v2_bright_pct", 0.0),
                        "expected": f">= {roi['brightPctMin']}",
                    }
                )
            if "maxMeanRgb" in roi:
                limit = roi["maxMeanRgb"]
                actual = roi["v2_mean_rgb"]
                if any(a >= b for a, b in zip(actual, limit)):
                    failures.append(
                        {
                            "check": "roi_max_mean_rgb",
                            "screen": rname,
                            "actual": actual,
                            "expected": f"< {limit}",
                        }
                    )
            if "darkInkRatioMax" in roi:
                ratio_max = float(roi["darkInkRatioMax"])
                d_ratio = float(roi.get("dark_ink_ratio", 0.0))
                v1_d = float(roi.get("v1_dark_ink_pct", 0.0))
                v2_d = float(roi.get("v2_dark_ink_pct", 0.0))
                if d_ratio > ratio_max and v2_d > v1_d + 1.0:
                    failures.append(
                        {
                            "check": "interior_dark_ink_fragmentation",
                            "screen": rname,
                            "actual": {
                                "dark_ink_ratio": d_ratio,
                                "v1_dark_ink_pct": v1_d,
                                "v2_dark_ink_pct": v2_d,
                            },
                            "expected": f"dark_ink_ratio <= {ratio_max} or v2_dark_ink_pct <= {round(v1_d + 1.0, 3)}",
                        }
                    )

    failures.extend(evaluate_probe_gates(live_probe, defaults))
    return failures


def format_summary_markdown(report: dict[str, Any]) -> str:
    """Format a compact Markdown summary table of screen and live probe results."""
    lines = [
        "| Screen | Edge v1 | Edge v2 | Sharp | Lap | Sobel | MAD | Mean v1 | Mean v2 |",
        "|---|---:|---:|---:|---:|---:|---:|---|---|",
    ]
    for s in report.get("screens", []):
        m1 = ",".join(str(x) for x in s["v1_mean_rgb"])
        m2 = ",".join(str(x) for x in s["v2_mean_rgb"])
        lines.append(
            f"| `{s['screen']}` | {s['v1_edge']:.2f} | {s['v2_edge']:.2f} | "
            f"{s['sharpness_ratio']:.3f} | {s['laplacian_ratio']:.3f} | "
            f"{s['sobel_ratio']:.3f} | {s['rgb_mad_255']:.2f} | [{m1}] | [{m2}] |"
        )
    probe = report.get("live_probe")
    if probe:
        anim = probe.get("daoDoAnimation") or {}
        ma = probe.get("mapAudit")
        ma_summary = (
            f", `mapAudit.lens={ma.get('lens')}`, "
            f"`untinted={ma.get('untintedInHeldRegionCount')}`, "
            f"`intraDouble={ma.get('intraRegionDoubleBorderCount')}`"
            if isinstance(ma, dict)
            else ""
        )
        mip = probe.get("mapInteractionParity")
        mip_summary = (
            f", `mapInteract.hover={mip.get('hoverProvinceId')}@{mip.get('pxPerTile')}`, "
            f"`win={mip.get('provincesWindowOpened')}`, `locked={mip.get('lockedTooltipOpened')}`"
            if isinstance(mip, dict)
            else ""
        )
        ddh = probe.get("daoDoHoverParity")
        ddh_summary = (
            f", `daoHover.notable={ddh.get('notableCardPresent')}`, "
            f"`road={ddh.get('roadCardPresent')}`, `dual={ddh.get('dualSurfaceDetected')}`"
            if isinstance(ddh, dict)
            else ""
        )
        lines.extend(
            [
                "",
                f"Live probe: `blurryImgs={len(probe.get('blurryImgs', []))}`, "
                f"`canvases={len(probe.get('canvases', []))}`, "
                f"`daoDo.identicalFrames={anim.get('identicalFrames')}`, "
                f"`daoDo.renderCountDelta={anim.get('renderCountDelta')}`"
                f"{ma_summary}{mip_summary}{ddh_summary}",
            ]
        )
    failures = report.get("gate_failures", [])
    status = "PASS" if not failures else f"FAIL ({len(failures)} findings)"
    lines.extend(["", f"Gate status: **{status}**"])
    return "\n".join(lines) + "\n"


def write_lf_text(path: pathlib.Path, content: str) -> None:
    """Write UTF-8 text strictly with LF line endings (0 CR bytes)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    normalized = content.replace("\r\n", "\n").replace("\r", "\n")
    path.write_text(normalized, encoding="utf-8", newline="\n")


def run_live_probe(args: argparse.Namespace) -> pathlib.Path:
    """Invoke `ui_live_probe.mjs` via node and return path to generated JSON."""
    json_out = args.probe_json or (args.v2_dir / "live_probe.json")
    cmd = [
        "node",
        str(DEFAULT_PROBE_SCRIPT),
        "--url",
        args.url,
        "--out-dir",
        str(args.v2_dir),
        "--manifest",
        str(args.manifest),
        "--dpr",
        str(args.dpr),
        "--json-out",
        str(json_out),
    ]
    if args.screens:
        cmd.extend(["--screens", args.screens])
    if args.reduced_motion:
        cmd.append("--reduced-motion")
    subprocess.run(cmd, check=True)
    return json_out


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Wave 20 visual fidelity, sharpness, DPR & animation pre-flight audit."
    )
    parser.add_argument("--v1-dir", type=pathlib.Path, default=DEFAULT_V1_DIR)
    parser.add_argument("--v2-dir", type=pathlib.Path, default=DEFAULT_V2_DIR)
    parser.add_argument("--manifest", type=pathlib.Path, default=DEFAULT_MANIFEST)
    parser.add_argument("--probe-json", type=pathlib.Path, default=None)
    parser.add_argument("--url", type=str, default=None)
    parser.add_argument("--run-probe", action="store_true")
    parser.add_argument("--dpr", type=float, default=1.0)
    parser.add_argument("--reduced-motion", action="store_true")
    parser.add_argument("--screens", type=str, default=None)
    parser.add_argument("--mode", choices=("audit", "gate"), default="audit")
    parser.add_argument("--out", type=pathlib.Path, default=DEFAULT_OUT)
    parser.add_argument("--markdown-out", type=pathlib.Path, default=None)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_arg_parser().parse_args(argv)
    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    screens_filter = (
        {s.strip() for s in args.screens.split(",") if s.strip()}
        if args.screens
        else None
    )

    probe_path = args.probe_json
    if args.run_probe or (args.url and probe_path is None):
        if not args.url:
            raise SystemExit("--run-probe requires --url")
        probe_path = run_live_probe(args)
    elif probe_path is None:
        candidate = args.v2_dir / "live_probe.json"
        if candidate.is_file():
            probe_path = candidate

    live_probe = (
        json.loads(probe_path.read_text(encoding="utf-8"))
        if probe_path and probe_path.is_file()
        else None
    )
    screen_results, missing = audit_screens(
        manifest, args.v1_dir, args.v2_dir, screens_filter
    )
    defaults = manifest.get("defaults", {})
    failures = evaluate_gate(screen_results, live_probe, defaults)
    failures.extend(check_terrain_shader_no_is_seam(DEFAULT_TERRAIN_SHADER))
    report: dict[str, Any] = {
        "schemaVersion": 1,
        "mode": args.mode,
        "v1_dir": _fmt_path(args.v1_dir),
        "v2_dir": _fmt_path(args.v2_dir),
        "screens_audited": len(screen_results),
        "missing_pairs": missing,
        "screens": screen_results,
        "live_probe": live_probe,
        "gate_failures": failures,
        "gate_passed": len(failures) == 0,
    }
    write_lf_text(args.out, json.dumps(report, indent=2) + "\n")
    summary_md = format_summary_markdown(report)
    if args.markdown_out:
        write_lf_text(args.markdown_out, summary_md)
    print(summary_md)
    if args.mode == "gate" and failures:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
