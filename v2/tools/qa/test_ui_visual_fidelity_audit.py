"""Deterministic unit tests for Wave 20 visual fidelity audit tool (`IC-W20-07`)."""
from __future__ import annotations

import json
import pathlib
import sys
import tempfile
import unittest

import numpy as np
from PIL import Image, ImageFilter

QA_DIR = pathlib.Path(__file__).resolve().parent
if str(QA_DIR) not in sys.path:
    sys.path.insert(0, str(QA_DIR))

import ui_visual_fidelity_audit as audit  # noqa: E402


def _checkerboard(size: int = 128, tile: int = 4) -> Image.Image:
    """Create a sharp high-contrast RGB checkerboard image."""
    y, x = np.indices((size, size))
    grid = (((x // tile) + (y // tile)) % 2).astype(np.uint8) * 255
    rgb = np.stack([grid, grid, grid], axis=-1)
    return Image.fromarray(rgb, mode="RGB")


def _solid(size: int, color: tuple[int, int, int]) -> Image.Image:
    arr = np.zeros((size, size, 3), dtype=np.uint8)
    arr[:, :] = color
    return Image.fromarray(arr, mode="RGB")


class UiVisualFidelityAuditTests(unittest.TestCase):
    def test_identical_images_have_unity_sharpness_and_zero_mad(self) -> None:
        img = _checkerboard()
        res = audit.compare_pair(img, img)
        self.assertEqual(res["sharpness_ratio"], 1.0)
        self.assertEqual(res["laplacian_ratio"], 1.0)
        self.assertEqual(res["sobel_ratio"], 1.0)
        self.assertEqual(res["rgb_mad_255"], 0.0)
        self.assertEqual(res["rgb_mad_160x90"], 0.0)

    def test_blurred_image_drops_all_sharpness_ratios(self) -> None:
        sharp = _checkerboard()
        blurry = sharp.filter(ImageFilter.GaussianBlur(radius=3.0))
        res = audit.compare_pair(sharp, blurry)
        self.assertLess(res["sharpness_ratio"], 0.5)
        self.assertLess(res["laplacian_ratio"], 0.5)
        self.assertLess(res["sobel_ratio"], 0.5)
        self.assertGreater(res["rgb_mad_255"], 20.0)

    def test_color_shift_reports_exact_rgb_mad(self) -> None:
        a = _solid(64, (100, 120, 140))
        b = _solid(64, (130, 120, 110))
        res = audit.compare_pair(a, b)
        self.assertEqual(res["rgb_mad_255"], 20.0)
        self.assertEqual(res["v1_mean_rgb"], [100.0, 120.0, 140.0])
        self.assertEqual(res["v2_mean_rgb"], [130.0, 120.0, 110.0])

    def test_roi_checks_wood_gutter_and_bright_pixels(self) -> None:
        v1 = _solid(100, (20, 15, 10))
        v2_dark = _solid(100, (24, 18, 12))
        v2_cream = _solid(100, (220, 210, 180))
        rois = [
            {"name": "left_gutter", "box": [0, 0, 50, 50], "maxMeanRgb": [35, 22, 16]},
            {
                "name": "canvas",
                "box": [0, 0, 100, 100],
                "brightLumaThreshold": 200,
                "brightPctMin": 1.0,
            },
        ]
        res_dark = audit.evaluate_rois(rois, v1, v2_dark)
        self.assertEqual(res_dark[0]["v2_mean_rgb"], [24.0, 18.0, 12.0])
        self.assertEqual(res_dark[1]["v2_bright_pct"], 0.0)
        res_cream = audit.evaluate_rois(rois, v1, v2_cream)
        self.assertGreater(res_cream[1]["v2_bright_pct"], 99.0)

        failures_dark = audit.evaluate_gate(
            [{"screen": "abode", "sharpness_ratio": 1.0, "rgb_mad_255": 4.0, "rois": res_dark}],
            None,
            {},
        )
        self.assertEqual([f["check"] for f in failures_dark], ["roi_bright_pct"])

        failures_cream = audit.evaluate_gate(
            [{"screen": "abode", "sharpness_ratio": 1.0, "rgb_mad_255": 4.0, "rois": res_cream}],
            None,
            {},
        )
        self.assertEqual([f["check"] for f in failures_cream], ["roi_max_mean_rgb"])

    def test_live_probe_gate_catches_blur_dpr_modal_and_frozen_wheel(self) -> None:
        probe = {
            "dpr": 1.5,
            "blurryImgs": [
                {
                    "screen": "22_refining",
                    "src": "/assets/art/ui_banners/event_alchemy.png",
                    "ratio": 0.51,
                    "aspectDistortion": 9.05,
                    "broken": False,
                }
            ],
            "canvases": [
                {
                    "screen": "01_map",
                    "effectiveDpr": 1.0,
                    "devicePixelRatio": 1.5,
                }
            ],
            "modalChecks": [
                {
                    "screen": "settings",
                    "found": True,
                    "scrollHeight": 900,
                    "clientHeight": 700,
                    "overflowOk": False,
                    "rawCheckboxCount": 2,
                }
            ],
            "daoDoAnimation": {
                "reducedMotion": False,
                "identicalFrames": True,
                "renderCountDelta": 0,
            },
        }
        checks = {f["check"] for f in audit.evaluate_gate([], probe, {})}
        self.assertEqual(
            checks,
            {
                "blurry_img",
                "canvas_dpr",
                "modal_overflow",
                "modal_raw_checkbox",
                "dao_do_animation_frozen",
            },
        )

    def test_dao_do_animation_passing_and_reduced_motion_freeze(self) -> None:
        animated = {
            "daoDoAnimation": {
                "reducedMotion": False,
                "identicalFrames": False,
                "renderCountDelta": 18,
            }
        }
        self.assertEqual(audit.evaluate_gate([], animated, {}), [])

        reduced_ok = {
            "daoDoAnimation": {
                "reducedMotion": True,
                "identicalFrames": True,
                "renderCountDelta": 0,
            }
        }
        self.assertEqual(audit.evaluate_gate([], reduced_ok, {}), [])

        reduced_bad = {
            "daoDoAnimation": {
                "reducedMotion": True,
                "identicalFrames": False,
                "renderCountDelta": 5,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_gate([], reduced_bad, {})],
            ["dao_do_reduced_motion_freeze"],
        )

    def test_live_probe_gate_catches_map_exclave_and_double_border_regressions(self) -> None:
        clean_probe = {
            "mapAudit": {
                "lens": "sect_realms",
                "totalProvinces": 705,
                "greatSectProvinces": 651,
                "minorInHeldRegionCount": 54,
                "untintedInHeldRegionCount": 0,
                "doubleBorderSegmentCount": 420,
                "intraRegionDoubleBorderCount": 0,
                "regionBorderSegmentCount": 310,
                "provinceBorderSegmentCount": 1820,
            }
        }
        self.assertEqual(audit.evaluate_probe_gates(clean_probe, {}), [])

        broken_untinted = {
            "mapAudit": {
                "lens": "sect_realms",
                "totalProvinces": 705,
                "untintedInHeldRegionCount": 54,
                "intraRegionDoubleBorderCount": 0,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(broken_untinted, {})],
            ["MAP_UNTINTED_EXCLAVES"],
        )

        broken_borders = {
            "mapAudit": {
                "lens": "sect_realms",
                "totalProvinces": 705,
                "untintedInHeldRegionCount": 0,
                "intraRegionDoubleBorderCount": 182,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(broken_borders, {})],
            ["MAP_INTRA_REGION_DOUBLE_BORDERS"],
        )

        broken_both = {
            "mapAudit": {
                "lens": "sect_realms",
                "totalProvinces": 705,
                "untintedInHeldRegionCount": 54,
                "intraRegionDoubleBorderCount": 182,
            }
        }
        self.assertEqual(
            {f["check"] for f in audit.evaluate_probe_gates(broken_both, {})},
            {"MAP_UNTINTED_EXCLAVES", "MAP_INTRA_REGION_DOUBLE_BORDERS"},
        )

    def test_roi_dark_ink_fragmentation_catches_exclave_box_and_passes_clean_interior(self) -> None:
        v1 = _solid(120, (140, 165, 110))
        v2_clean = _solid(120, (142, 164, 112))
        arr_frag = np.full((120, 120, 3), (140, 165, 110), dtype=np.uint8)
        # Draw a thick dark sovereign border ring around an untinted exclave patch.
        arr_frag[30:90, 30:90] = (195, 190, 170)
        arr_frag[28:34, 28:92] = (20, 18, 16)
        arr_frag[86:92, 28:92] = (20, 18, 16)
        arr_frag[28:92, 28:34] = (20, 18, 16)
        arr_frag[28:92, 86:92] = (20, 18, 16)
        v2_frag = Image.fromarray(arr_frag, mode="RGB")

        rois = [
            {
                "name": "sect_interior",
                "box": [0, 0, 120, 120],
                "darkInkLumaMax": 75.0,
                "darkInkRatioMax": 1.45,
            }
        ]
        res_clean = audit.evaluate_rois(rois, v1, v2_clean)
        self.assertEqual(res_clean[0]["v1_dark_ink_pct"], 0.0)
        self.assertEqual(res_clean[0]["v2_dark_ink_pct"], 0.0)
        self.assertEqual(
            audit.evaluate_gate(
                [{"screen": "map", "sharpness_ratio": 1.0, "rgb_mad_255": 2.0, "rois": res_clean}],
                None,
                {},
            ),
            [],
        )

        res_frag = audit.evaluate_rois(rois, v1, v2_frag)
        self.assertGreater(res_frag[0]["v2_dark_ink_pct"], 5.0)
        self.assertGreater(res_frag[0]["dark_ink_ratio"], 1.45)
        failures = audit.evaluate_gate(
            [{"screen": "map", "sharpness_ratio": 1.0, "rgb_mad_255": 6.0, "rois": res_frag}],
            None,
            {},
        )
        self.assertEqual([f["check"] for f in failures], ["interior_dark_ink_fragmentation"])

    def test_manifest_is_valid_with_unique_ids_and_32_v1_pairs(self) -> None:
        manifest = json.loads(audit.DEFAULT_MANIFEST.read_text(encoding="utf-8"))
        screens = manifest["screens"]
        ids = [s["id"] for s in screens]
        self.assertEqual(len(ids), len(set(ids)))
        paired = [s for s in screens if s.get("hasV1Pair")]
        self.assertGreaterEqual(len(paired), 32)
        for s in paired:
            self.assertTrue(s.get("v1"))
            self.assertTrue(s.get("v2"))

    def test_map_interaction_parity_gates_pass_and_catch_all_regressions(self) -> None:
        clean_probe = {
            "mapInteractionParity": {
                "hoverProvinceId": 142,
                "pxPerTile": 20.0,
                "provincesWindowOpened": True,
                "lockedTooltipOpened": False,
            }
        }
        self.assertEqual(audit.evaluate_probe_gates(clean_probe, {}), [])

        no_hover = {
            "mapInteractionParity": {
                "hoverProvinceId": 0,
                "pxPerTile": 20.0,
                "provincesWindowOpened": True,
                "lockedTooltipOpened": False,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(no_hover, {})],
            ["MAP_ZOOM_HOVER_MISSING"],
        )

        low_zoom = {
            "mapInteractionParity": {
                "hoverProvinceId": 142,
                "pxPerTile": 12.5,
                "provincesWindowOpened": True,
                "lockedTooltipOpened": False,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(low_zoom, {})],
            ["MAP_ZOOM_HOVER_MISSING"],
        )

        click_drift = {
            "mapInteractionParity": {
                "hoverProvinceId": 142,
                "pxPerTile": 19.0,
                "provincesWindowOpened": False,
                "lockedTooltipOpened": True,
            }
        }
        self.assertEqual(
            {f["check"] for f in audit.evaluate_probe_gates(click_drift, {})},
            {"MAP_PROVINCE_CLICK_NO_WINDOW", "MAP_PROVINCE_CLICK_LOCKED_TOOLTIP"},
        )

    def test_dao_do_hover_parity_gates_pass_and_catch_all_regressions(self) -> None:
        clean_probe = {
            "daoDoHoverParity": {
                "notableCardPresent": True,
                "notableTitle": "Fire Start",
                "notableHasMedallion": True,
                "roadCardPresent": True,
                "roadTitle": "Minor Qi Node",
                "roadHasStatsOrGrants": True,
                "genericTooltipVisible": False,
                "genericBreakdownVisible": False,
                "dualSurfaceDetected": False,
            }
        }
        self.assertEqual(audit.evaluate_probe_gates(clean_probe, {}), [])

        missing_cards = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "notableCardPresent": False,
                "roadCardPresent": True,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(missing_cards, {})],
            ["DAO_DO_HOVER_CARD_MISSING"],
        )

        missing_road = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "roadCardPresent": False,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(missing_road, {})],
            ["DAO_DO_HOVER_CARD_MISSING"],
        )

        blank_title = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "roadTitle": "   ",
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(blank_title, {})],
            ["DAO_DO_HOVER_BLANK_TITLE"],
        )

        missing_medallion = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "notableHasMedallion": False,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(missing_medallion, {})],
            ["DAO_DO_HOVER_MEDALLION_MISSING"],
        )

        generic_tooltip = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "genericTooltipVisible": True,
                "genericBreakdownVisible": False,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(generic_tooltip, {})],
            ["DAO_DO_HOVER_GENERIC_TOOLTIP"],
        )

        generic_breakdown = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "genericTooltipVisible": False,
                "genericBreakdownVisible": True,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(generic_breakdown, {})],
            ["DAO_DO_HOVER_GENERIC_TOOLTIP"],
        )

        dual_surface = {
            "daoDoHoverParity": {
                **clean_probe["daoDoHoverParity"],
                "dualSurfaceDetected": True,
            }
        }
        self.assertEqual(
            [f["check"] for f in audit.evaluate_probe_gates(dual_surface, {})],
            ["DAO_DO_CLICK_DUAL_SURFACE"],
        )

    def test_terrain_shader_is_seam_static_guard(self) -> None:
        self.assertEqual(
            audit.check_terrain_shader_no_is_seam(audit.DEFAULT_TERRAIN_SHADER),
            [],
        )
        with tempfile.TemporaryDirectory(prefix="ttd_shader_") as tmp:
            root = pathlib.Path(tmp)
            clean_shader = root / "clean.ts"
            clean_shader.write_text(
                "// removed isSeam check\n/* old isSeam */\nfloat edge = 0.0;\n",
                encoding="utf-8",
            )
            self.assertEqual(audit.check_terrain_shader_no_is_seam(clean_shader), [])

            dirty_shader = root / "dirty.ts"
            dirty_shader.write_text(
                "float isSeam = abs(idL - provId);\nif (isSeam > 0.5) land += 0.2;\n",
                encoding="utf-8",
            )
            failures = audit.check_terrain_shader_no_is_seam(dirty_shader)
            self.assertEqual([f["check"] for f in failures], ["MAP_TERRAIN_SHADER_IS_SEAM"])

    def test_end_to_end_cli_writes_lf_scorecard_and_gate_exit_code(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_vc00_") as tmp:
            root = pathlib.Path(tmp)
            v1_dir = root / "v1"
            v2_dir = root / "v2"
            v1_dir.mkdir()
            v2_dir.mkdir()
            sharp = _checkerboard()
            blurry = sharp.filter(ImageFilter.GaussianBlur(radius=3.0))
            sharp.save(v1_dir / "a.png")
            blurry.save(v2_dir / "a.png")
            manifest_path = root / "manifest.json"
            manifest_path.write_text(
                json.dumps(
                    {
                        "defaults": {"sharpnessRatioMin": 0.85, "rgbMadMax": 35.0},
                        "screens": [
                            {
                                "id": "a",
                                "v1": "a.png",
                                "v2": "a.png",
                                "mode": "mortal",
                                "hasV1Pair": True,
                            }
                        ],
                    }
                ),
                encoding="utf-8",
                newline="\n",
            )
            out_json = root / "scorecard.json"
            rc_audit = audit.main(
                [
                    "--v1-dir", str(v1_dir),
                    "--v2-dir", str(v2_dir),
                    "--manifest", str(manifest_path),
                    "--mode", "audit",
                    "--out", str(out_json),
                ]
            )
            self.assertEqual(rc_audit, 0)
            raw = out_json.read_bytes()
            self.assertNotIn(b"\r", raw)
            parsed = json.loads(raw.decode("utf-8"))
            self.assertFalse(parsed["gate_passed"])

            rc_gate = audit.main(
                [
                    "--v1-dir", str(v1_dir),
                    "--v2-dir", str(v2_dir),
                    "--manifest", str(manifest_path),
                    "--mode", "gate",
                    "--out", str(out_json),
                ]
            )
            self.assertEqual(rc_gate, 1)


if __name__ == "__main__":
    unittest.main()
