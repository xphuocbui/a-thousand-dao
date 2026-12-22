#!/usr/bin/env python3
"""Static export-preset gate (FP-57 / TR-11): no staging leaks and valid filter rules, without exporting.

Checks ``tools/build/export_presets.template.cfg`` (committed) and, when present, the gitignored local
``export_presets.cfg`` (which the template seeds):
  - every preset has name, platform, export_filter, include_filter, exclude_filter and an export_path under build/
  - filters are well formed: comma-separated, no empty or duplicate tokens, relative (no res://, no leading /,
    no backslashes)
  - every runnable (shipping) preset excludes each dev-only prefix ``tools/build/verify_export_pck.py`` forbids in a
    .pck (FORBIDDEN_PCK_PREFIXES, one list), and excludes nothing the game loads at runtime (src/, assets/data/,
    assets/l10n/, assets/audio/, addons/ other than gdUnit4)
  - every runnable preset includes the non-resource files the game reads (*.json data, *.po L10n catalogues)
  - every non-runnable preset still keeps the authoring trees out (design/, production/, tools/, prototypes/,
    .agents/, .claude/, native/, build/); a non-shipping `headless_qa` preset (`custom_features` includes
    `headless_qa` and `export_path` is under `build/qa/`) must keep `runnable=false`, exclude the other authoring
    trees, and exclude non-QA tool trees (tools/{design,site,release,build,l10n,dev}/*)

Run: ``python -I tests/unit/tools/test_export_presets_static.py -v``
"""

from __future__ import annotations

import configparser
import re
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
BUILD_TOOLS = REPO_ROOT / "tools" / "build"
if str(BUILD_TOOLS) not in sys.path:
    sys.path.insert(0, str(BUILD_TOOLS))

from verify_export_pck import FORBIDDEN_PCK_PREFIXES  # noqa: E402

TEMPLATE = BUILD_TOOLS / "export_presets.template.cfg"
LOCAL = REPO_ROOT / "export_presets.cfg"
REQUIRED_KEYS = ("name", "platform", "export_filter", "include_filter", "exclude_filter", "export_path")
RUNTIME_PREFIXES = ("src/", "assets/data/", "assets/l10n/", "assets/audio/", "addons/")
ALLOWED_RUNTIME_EXCLUDES = ("addons/gdUnit4/",)
SHIPPING_INCLUDES = ("*.json", "*.po")
AUTHORING_PREFIXES = ("design/", "production/", "tools/", "prototypes/", ".agents/", ".claude/", "native/", "build/")
HEADLESS_QA_EXCLUDED_TOOLS = (
    "tools/design/",
    "tools/site/",
    "tools/release/",
    "tools/build/",
    "tools/l10n/",
    "tools/dev/",
)


def _unquote(v: str) -> str:
    v = v.strip()
    return v[1:-1] if len(v) >= 2 and v[0] == v[-1] == '"' else v


def load_presets(path: Path) -> dict[str, dict[str, str]]:
    """Parse a Godot export_presets.cfg into {section: {key: unquoted value}} for the [preset.N] sections."""
    cp = configparser.RawConfigParser(strict=False, interpolation=None)
    cp.optionxform = str  # keep key case
    cp.read(path, encoding="utf-8")
    return {s: {k: _unquote(v) for k, v in cp.items(s)}
            for s in cp.sections() if s.startswith("preset.") and s.count(".") == 1}


def filter_tokens(raw: str) -> list[str]:
    return [t.strip() for t in raw.split(",")] if raw.strip() else []


def _covers(tokens: list[str], prefix: str) -> bool:
    """True when an exclude token keeps everything under `prefix` out (`prefix*` or a shorter parent glob)."""
    for t in tokens:
        if t.endswith("*") and prefix.startswith(t[:-1]) and t[:-1].endswith("/"):
            return True
    return False


def _is_headless_qa_preset(p: dict[str, str]) -> bool:
    """True only for non-shipping QA presets explicitly tagged `headless_qa` and exported under `build/qa/`."""
    return "headless_qa" in filter_tokens(p.get("custom_features", "")) and p.get("export_path", "").startswith("build/qa/")


def preset_problems(presets: dict[str, dict[str, str]]) -> list[str]:
    """Every rule violation in the parsed presets, as readable messages (empty when clean)."""
    probs: list[str] = []
    if not presets:
        return ["no [preset.N] sections"]
    for sec, p in sorted(presets.items()):
        name = p.get("name", sec)
        where = "%s (%s)" % (sec, name)
        for k in REQUIRED_KEYS:
            if k not in p:
                probs.append("%s: missing %s" % (where, k))
        if not p.get("export_path", "").startswith("build/"):
            probs.append("%s: export_path %r is not under build/" % (where, p.get("export_path")))
        inc, exc = filter_tokens(p.get("include_filter", "")), filter_tokens(p.get("exclude_filter", ""))
        for label, toks in (("include_filter", inc), ("exclude_filter", exc)):
            if any(not t for t in toks):
                probs.append("%s: %s has an empty token" % (where, label))
            dups = sorted({t for t in toks if toks.count(t) > 1})
            if dups:
                probs.append("%s: %s repeats %s" % (where, label, ", ".join(dups)))
            for t in toks:
                if t.startswith(("res://", "/")) or "\\" in t:
                    probs.append("%s: %s token %r must be a relative forward-slash glob" % (where, label, t))
        runnable = p.get("runnable", "false").lower() == "true"
        features = filter_tokens(p.get("custom_features", ""))
        has_headless_qa = "headless_qa" in features
        if has_headless_qa and sec == "preset.1":
            probs.append("%s: shipping preset [preset.1] must not carry custom_features 'headless_qa'" % where)
        if _is_headless_qa_preset(p):
            if runnable:
                probs.append("%s: headless_qa preset must keep runnable=false" % where)
            for pref in AUTHORING_PREFIXES:
                if pref != "tools/" and not _covers(exc, pref):
                    probs.append("%s: headless_qa preset does not exclude authoring tree %s*" % (where, pref))
            for pref in HEADLESS_QA_EXCLUDED_TOOLS:
                if not _covers(exc, pref):
                    probs.append("%s: headless_qa preset does not exclude non-QA tool tree %s*" % (where, pref))
        elif runnable:
            if has_headless_qa:
                probs.append("%s: shipping/runnable preset must not carry custom_features 'headless_qa'" % where)
            for pref in FORBIDDEN_PCK_PREFIXES:
                if not _covers(exc, pref):
                    probs.append("%s: shipping preset does not exclude %s* (staging leak)" % (where, pref))
            for t in exc:
                stem = t.rstrip("*")
                if stem.startswith(ALLOWED_RUNTIME_EXCLUDES):
                    continue
                for rp in RUNTIME_PREFIXES:
                    if rp.startswith(stem) or stem == rp:
                        probs.append("%s: shipping preset excludes runtime tree %s via %r" % (where, rp, t))
            for want in SHIPPING_INCLUDES:
                if want not in inc:
                    probs.append("%s: shipping preset include_filter lacks %s" % (where, want))
        else:
            if has_headless_qa:
                probs.append("%s: custom_features 'headless_qa' is only allowed on non-runnable presets under build/qa/" % where)
            for pref in AUTHORING_PREFIXES:
                if not _covers(exc, pref):
                    probs.append("%s: preset does not exclude authoring tree %s*" % (where, pref))
    return probs


class ExportPresetsStaticTest(unittest.TestCase):
    def test_template_exists_with_a_shipping_preset(self) -> None:
        self.assertTrue(TEMPLATE.is_file(), TEMPLATE)
        presets = load_presets(TEMPLATE)
        self.assertTrue(any(p.get("runnable") == "true" for p in presets.values()), "no runnable preset")

    def test_template_has_no_leaks_and_valid_filters(self) -> None:
        self.assertEqual(preset_problems(load_presets(TEMPLATE)), [])

    def test_local_presets_when_present(self) -> None:
        if not LOCAL.is_file():
            self.skipTest("export_presets.cfg is gitignored and absent on clean checkouts")
        self.assertEqual(preset_problems(load_presets(LOCAL)), [])

    def test_gate_catches_a_leak(self) -> None:
        presets = load_presets(TEMPLATE)
        sec = next(s for s, p in presets.items() if p.get("runnable") == "true")
        presets[sec]["exclude_filter"] = presets[sec]["exclude_filter"].replace("tools/*, ", "")
        self.assertTrue(any("tools/" in m for m in preset_problems(presets)))

    def test_gate_catches_a_runtime_exclude_and_bad_token(self) -> None:
        presets = load_presets(TEMPLATE)
        sec = next(s for s, p in presets.items() if p.get("runnable") == "true")
        presets[sec]["exclude_filter"] += ", assets/data/*, res://x/*"
        msgs = preset_problems(presets)
        self.assertTrue(any("assets/data/" in m for m in msgs), msgs)
        self.assertTrue(any("res://x/*" in m for m in msgs), msgs)

    def test_gate_catches_missing_l10n_include(self) -> None:
        presets = load_presets(TEMPLATE)
        sec = next(s for s, p in presets.items() if p.get("runnable") == "true")
        presets[sec]["include_filter"] = "*.json"
        self.assertTrue(any("*.po" in m for m in preset_problems(presets)))

    def test_shipping_preset_still_fails_without_tools_exclude(self) -> None:
        presets = load_presets(TEMPLATE)
        sec = next(s for s, p in presets.items() if p.get("runnable") == "true")
        tokens = [t for t in filter_tokens(presets[sec]["exclude_filter"]) if t != "tools/*"]
        presets[sec]["exclude_filter"] = ", ".join(tokens)
        msgs = preset_problems(presets)
        self.assertTrue(any("shipping preset does not exclude tools/*" in m for m in msgs), msgs)

        # Even if tagged headless_qa, a preset outside build/qa/ still enforces tools/* exclusion.
        presets[sec]["custom_features"] = "headless_qa"
        msgs = preset_problems(presets)
        self.assertTrue(any("shipping preset does not exclude tools/*" in m for m in msgs), msgs)

    def test_non_shipping_non_qa_preset_still_fails_without_tools_exclude(self) -> None:
        qa_preset = {
            "preset.0": {
                "name": "Windows Combat Bench",
                "platform": "Windows Desktop",
                "runnable": "false",
                "custom_features": "combat_bench",
                "export_filter": "all_resources",
                "include_filter": "*.json",
                "exclude_filter": (
                    "design/*, production/*, prototypes/*, .agents/*, .claude/*, native/*, build/*, "
                    "tools/design/*, tools/site/*, tools/release/*, tools/build/*, tools/l10n/*, tools/dev/*"
                ),
                "export_path": "build/bench/combat_bench.exe",
            }
        }
        msgs = preset_problems(qa_preset)
        self.assertTrue(any("preset does not exclude authoring tree tools/*" in m for m in msgs), msgs)

    def test_headless_qa_preset_rules(self) -> None:
        base_exc = (
            "design/*, production/*, prototypes/*, .agents/*, .claude/*, native/*, build/*, "
            "tools/design/*, tools/site/*, tools/release/*, tools/build/*, tools/l10n/*, tools/dev/*"
        )
        preset = {
            "preset.2": {
                "name": "Windows Headless QA",
                "platform": "Windows Desktop",
                "runnable": "false",
                "custom_features": "headless_qa",
                "export_filter": "all_resources",
                "include_filter": "*.json",
                "exclude_filter": base_exc,
                "export_path": "build/qa/TenThousandDaosQA.exe",
            }
        }
        self.assertEqual(preset_problems(preset), [])

        runnable_qa = {"preset.2": {**preset["preset.2"], "runnable": "true"}}
        self.assertTrue(
            any("headless_qa preset must keep runnable=false" in m for m in preset_problems(runnable_qa))
        )

        missing_tool = {
            "preset.2": {
                **preset["preset.2"],
                "exclude_filter": base_exc.replace("tools/design/*, ", ""),
            }
        }
        self.assertTrue(
            any("headless_qa preset does not exclude non-QA tool tree tools/design/*" in m
                for m in preset_problems(missing_tool))
        )

        missing_authoring = {
            "preset.2": {
                **preset["preset.2"],
                "exclude_filter": base_exc.replace("design/*, ", ""),
            }
        }
        self.assertTrue(
            any("headless_qa preset does not exclude authoring tree design/*" in m
                for m in preset_problems(missing_authoring))
        )

    def test_template_mirrors_headless_qa_and_no_shipping_preset_has_headless_qa(self) -> None:
        template_presets = load_presets(TEMPLATE)
        self.assertEqual(preset_problems(template_presets), [])
        self.assertIn("preset.2", template_presets)
        self.assertEqual(template_presets["preset.2"].get("name"), "Windows Headless QA")
        self.assertEqual(template_presets["preset.2"].get("runnable"), "false")
        self.assertIn("headless_qa", filter_tokens(template_presets["preset.2"].get("custom_features", "")))

        for label, path in (("template", TEMPLATE), ("local", LOCAL)):
            if not path.is_file():
                continue
            presets = load_presets(path)
            for sec, p in presets.items():
                feats = filter_tokens(p.get("custom_features", ""))
                if sec == "preset.1" or p.get("runnable", "false").lower() == "true":
                    self.assertNotIn(
                        "headless_qa",
                        feats,
                        f"{label} {sec} ({p.get('name', sec)}) must never carry headless_qa custom feature",
                    )

    def test_gate_rejects_headless_qa_on_shipping_or_preset1(self) -> None:
        presets = load_presets(TEMPLATE)
        presets["preset.1"]["custom_features"] = "headless_qa"
        msgs = preset_problems(presets)
        self.assertTrue(
            any("shipping/runnable preset must not carry custom_features 'headless_qa'" in m for m in msgs),
            msgs,
        )
        self.assertTrue(
            any("shipping preset [preset.1] must not carry custom_features 'headless_qa'" in m for m in msgs),
            msgs,
        )

        # Even if runnable were toggled false on [preset.1], headless_qa must still be rejected.
        presets["preset.1"]["runnable"] = "false"
        msgs_nr = preset_problems(presets)
        self.assertTrue(
            any("shipping preset [preset.1] must not carry custom_features 'headless_qa'" in m for m in msgs_nr),
            msgs_nr,
        )

    def test_headless_qa_scripts_exist_and_define_run_from_args(self) -> None:
        bootstrap = REPO_ROOT / "src" / "app" / "bootstrap.gd"
        self.assertTrue(bootstrap.is_file(), bootstrap)
        text = bootstrap.read_text(encoding="utf-8")
        m = re.search(r"const\s+HEADLESS_QA_SCRIPTS\s*:?=\s*\{(?P<body>[^}]*)\}", text, re.DOTALL)
        self.assertIsNotNone(m, "HEADLESS_QA_SCRIPTS dictionary not found in src/app/bootstrap.gd")
        body = m.group("body")
        entries = re.findall(r'"([^"]+)"\s*:\s*"(res://[^"]+)"', body)
        self.assertTrue(entries, "HEADLESS_QA_SCRIPTS dictionary is empty")
        non_comment_lines = [
            ln.strip() for ln in body.splitlines()
            if ln.strip() and not ln.strip().startswith("#")
        ]
        self.assertEqual(
            len(entries),
            len(non_comment_lines),
            f"unparsed entries in HEADLESS_QA_SCRIPTS: {non_comment_lines}",
        )
        for qa_id, res_path in entries:
            self.assertTrue(res_path.endswith(".gd"), f"{qa_id}: expected .gd path, got {res_path}")
            script_path = REPO_ROOT / res_path[len("res://"):]
            self.assertTrue(script_path.is_file(), f"{qa_id}: allow-listed script missing: {script_path}")
            src = script_path.read_text(encoding="utf-8")
            self.assertRegex(
                src,
                r"(?m)^static func run_from_args\(",
                f"{qa_id}: {res_path} must define `static func run_from_args(`",
            )


if __name__ == "__main__":
    unittest.main()
