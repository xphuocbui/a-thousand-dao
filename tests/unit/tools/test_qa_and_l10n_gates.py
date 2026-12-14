#!/usr/bin/env python3
"""Synthetic fixture unit tests for static QA and L10n CI gate scripts.

Covers:
  - tools/qa/check_event_hooks.py
  - tools/qa/check_world_flags.py
  - tools/qa/check_player_prose_tokens.py
  - tools/l10n/lint_strings.py

Run: ``python -I -m unittest tests/unit/tools/test_qa_and_l10n_gates.py -v``
"""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
QA_DIR = REPO_ROOT / "tools" / "qa"
L10N_DIR = REPO_ROOT / "tools" / "l10n"
for _p in (str(QA_DIR), str(L10N_DIR)):
    if _p not in sys.path:
        sys.path.insert(0, _p)

import check_event_hooks  # noqa: E402
import check_player_prose_tokens  # noqa: E402
import check_world_flags  # noqa: E402
import lint_strings  # noqa: E402
import run_l10n_ci  # noqa: E402


def _write_json(path: pathlib.Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")


def _write_text(path: pathlib.Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


class CheckEventHooksGateTest(unittest.TestCase):
    def _make_clean_repo(self, root: pathlib.Path) -> None:
        _write_json(
            root / "assets/data/events_hooks.json",
            {
                "hooks": {"travel_step": {}, "interaction": {}},
                "templates": [{"id": "tpl_walk", "hook": "travel_step"}],
            },
        )
        _write_json(
            root / "assets/data/events_stories.json",
            {
                "stories": [
                    {"id": "story_road", "start": {"mode": "hook", "hook": "travel_step"}},
                ]
            },
        )
        _write_text(
            root / "src/gameplay/world/travel.gd",
            'extends RefCounted\nfunc step() -> void:\n\tevent_engine.raise_hook("travel_step", {})\n',
        )

    def test_clean_fixture_passes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="qa_hooks_ok_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = check_event_hooks.main(["--root", str(root)])
            self.assertEqual(rc, 0, buf.getvalue())
            self.assertIn("0 orphaned", buf.getvalue())

    def test_orphaned_template_and_story_hooks_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="qa_hooks_bad_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            _write_json(
                root / "assets/data/events_hooks.json",
                {
                    "hooks": {"travel_step": {}, "dangling_reg": {}},
                    "templates": [
                        {"id": "tpl_ghost", "hook": "ghost_hook"},
                        {"id": "tpl_ded", "hook": "interaction"},
                    ],
                },
            )
            _write_json(
                root / "assets/data/events_stories.json",
                {
                    "stories": [
                        {"id": "story_lost", "start": {"mode": "hook", "hook": "unemitted_story"}},
                    ]
                },
            )
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = check_event_hooks.main(["--root", str(root)])
            out = buf.getvalue()
            self.assertEqual(rc, 1, out)
            self.assertIn("ORPHAN hook 'ghost_hook'", out)
            self.assertIn("ORPHAN hook 'unemitted_story'", out)
            self.assertIn("ORPHAN registry hook 'dangling_reg'", out)
            self.assertIn("DEDICATED hook 'interaction'", out)


class CheckWorldFlagsGateTest(unittest.TestCase):
    def _make_clean_repo(self, root: pathlib.Path) -> None:
        _write_json(
            root / "assets/data/world_scripted_events.json",
            {
                "events": [
                    {
                        "id": "ev_sect_war",
                        "branches": [
                            {
                                "branch_id": "war_active",
                                "requires_flags": ["sect_war_started"],
                                "forbidden_flags": ["gd_peace_treaty"],
                                "mutations": {"set_world_flags": ["war_aftermath"]},
                            },
                            {
                                "branch_id": "fallback",
                                "requires_flags": [],
                                "mutations": {"set_world_flags": ["sect_war_started"]},
                            },
                        ],
                    }
                ]
            },
        )
        _write_json(
            root / "assets/data/npc_dialogue_lines.json",
            {
                "world_flag_lines": {"sect_war_started": ["War has begun."]},
                "regional_rumours": [{"id": "rumour_1", "requires_world_flag": "gd_peace_treaty"}],
            },
        )
        _write_text(
            root / "src/gameplay/world/diplomacy.gd",
            'extends RefCounted\nfunc sign_treaty(w) -> void:\n\tset_world_flag(w, "gd_peace_treaty")\n',
        )

    def test_clean_fixture_passes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="qa_wflags_ok_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = check_world_flags.main(["--root", str(root)])
            self.assertEqual(rc, 0, buf.getvalue())
            self.assertIn("0 error(s)", buf.getvalue())

    def test_unset_flag_missing_fallback_and_duplicate_requires_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="qa_wflags_bad_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            _write_json(
                root / "assets/data/world_scripted_events.json",
                {
                    "events": [
                        {
                            "id": "ev_broken",
                            "branches": [
                                {"branch_id": "b1", "requires_flags": ["never_set_flag"]},
                                {"branch_id": "b2", "requires_flags": ["never_set_flag"]},
                            ],
                        }
                    ]
                },
            )
            _write_json(
                root / "assets/data/npc_dialogue_lines.json",
                {
                    "world_flag_lines": {"phantom_dialogue_flag": ["Oops."]},
                    "regional_rumours": [{"id": "r_bad", "requires_world_flag": "phantom_rumour_flag"}],
                },
            )
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = check_world_flags.main(["--root", str(root)])
            out = buf.getvalue()
            self.assertEqual(rc, 1, out)
            self.assertIn("UNSET requires_flags 'never_set_flag'", out)
            self.assertIn("DUPLICATE requires_flags in ev_broken", out)
            self.assertIn("NO FALLBACK branch", out)
            self.assertIn("UNSET world_flag_lines key 'phantom_dialogue_flag'", out)
            self.assertIn("UNSET regional_rumours flag 'phantom_rumour_flag'", out)


class CheckPlayerProseTokensGateTest(unittest.TestCase):
    def _make_clean_repo(self, root: pathlib.Path) -> None:
        talismans = [
            {"id": f"tal_{i:02d}", "name": f"Talisman {i}", "desc": f"Channels pure spirit flame #{i}."}
            for i in range(1, 13)
        ]
        _write_json(root / "assets/data/crafting_talismans.json", {"talismans": talismans})
        for loc in ("en", "vi", "zh_CN"):
            records = {t["id"]: {"desc": f"[{loc}] Pure spirit flame {t['id']}."} for t in talismans}
            _write_json(root / f"assets/data/l10n/{loc}/crafting_talismans.json", {"records": records})
        _write_text(
            root / "src/gameplay/session/query_talismans.gd",
            'extends RefCounted\n# Comment mentioning W4_tal is ignored\nconst LABEL := "Spirit Talisman"\n',
        )

    def test_clean_fixture_passes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="qa_prose_ok_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            buf = io.StringIO()
            with mock.patch.object(check_player_prose_tokens, "REPO_ROOT", root), contextlib.redirect_stdout(buf):
                rc = check_player_prose_tokens.main()
            self.assertEqual(rc, 0, buf.getvalue())
            self.assertIn("PASS: 0 violations", buf.getvalue())

    def test_leaked_tokens_and_missing_sidecar_desc_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="qa_prose_bad_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            # Inject leaked formula/debug tokens into JSON prose
            base = json.loads((root / "assets/data/crafting_talismans.json").read_text(encoding="utf-8"))
            base["talismans"][0]["desc"] = "Triggers W4_tal with ward_more and 0-Qi cost."
            _write_json(root / "assets/data/crafting_talismans.json", base)

            # Remove one talisman desc in vi sidecar
            vi_path = root / "assets/data/l10n/vi/crafting_talismans.json"
            vi_doc = json.loads(vi_path.read_text(encoding="utf-8"))
            vi_doc["records"]["tal_02"]["desc"] = "   "
            _write_json(vi_path, vi_doc)

            # Leak rarity debug tag in GDScript string literal
            _write_text(
                root / "src/gameplay/session/query_talismans.gd",
                'extends RefCounted\nconst BAD := "(R3 Rare) triggers W2_atk"\n',
            )

            buf = io.StringIO()
            with mock.patch.object(check_player_prose_tokens, "REPO_ROOT", root), contextlib.redirect_stdout(buf):
                rc = check_player_prose_tokens.main()
            out = buf.getvalue()
            self.assertEqual(rc, 1, out)
            self.assertIn("layer_token", out)
            self.assertIn("ward_more_token", out)
            self.assertIn("zero_qi_num", out)
            self.assertIn("empty_talisman_desc", out)
            self.assertIn("rarity_debug_tag", out)


class LintStringsL10nGateTest(unittest.TestCase):
    EN_HEADER = (
        'msgid ""\n'
        'msgstr ""\n'
        '"Language: en\\n"\n'
        '"Plural-Forms: nplurals=2; plural=(n != 1);\\n"\n\n'
    )
    VI_HEADER = (
        'msgid ""\n'
        'msgstr ""\n'
        '"Language: vi\\n"\n'
        '"Plural-Forms: nplurals=1; plural=0;\\n"\n\n'
    )

    def _make_clean_repo(self, root: pathlib.Path) -> None:
        _write_text(
            root / "src/ui/hud_panel.gd",
            'extends Control\nfunc show_msg(loc) -> String:\n\treturn loc.t("ui.greeting")\n',
        )
        _write_json(root / "assets/data/glossary.json", {"terms": [{"id": "qi", "wiki_key": "qi"}]})
        _write_text(
            root / "assets/l10n/ui/en.po",
            self.EN_HEADER + 'msgid "ui.greeting"\nmsgstr "Hello {name}, cultivate [[qi|Qi]]."\n',
        )
        _write_text(
            root / "assets/l10n/ui/vi.po",
            self.VI_HEADER + 'msgid "ui.greeting"\nmsgstr "Xin chào {name}, tu luyện [[qi|Khí]]."\n',
        )

    def test_clean_fixture_passes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="l10n_ok_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = lint_strings.main(["--repo-root", str(root)])
            self.assertEqual(rc, 0, buf.getvalue())
            self.assertIn("ok=True", buf.getvalue())

    def test_placeholder_mismatch_printf_uncovered_key_and_banned_gd_calls_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="l10n_bad_") as td:
            root = pathlib.Path(td)
            self._make_clean_repo(root)

            # UI file with bare tr(), hardcoded locale check, and uncovered key
            _write_text(
                root / "src/ui/hud_panel.gd",
                (
                    "extends Control\n"
                    "func bad_ui(loc, locale: String) -> String:\n"
                    '\tif locale == "vi":\n'
                    '\t\treturn tr("raw")\n'
                    '\treturn loc.t("ui.greeting") + loc.t("ui.missing_key")\n'
                ),
            )
            # en.po vs vi.po placeholder mismatch + printf specifier + broken wiki link
            _write_text(
                root / "assets/l10n/ui/en.po",
                self.EN_HEADER
                + 'msgid "ui.greeting"\nmsgstr "Hello {name} ({count}), see [[broken_term]]."\n',
            )
            _write_text(
                root / "assets/l10n/ui/vi.po",
                self.VI_HEADER + 'msgid "ui.greeting"\nmsgstr "Xin chào {name} %s"\n',
            )
            # Overlay with raw engine token
            _write_json(
                root / "assets/data/l10n/en/sample_overlay.json",
                {"schema_version": 1, "locale": "en", "domain": "sample_overlay", "records": {"r1": {"desc": "Boosts damage_more"}}},
            )

            report = lint_strings.run_repo_lint(
                root,
                root / "src",
                root / "src/ui",
                root / "assets/l10n/ui",
                root / "assets/data",
            )
            self.assertFalse(report["ok"])
            rules = {v["rule"] for v in report["violations"]}
            self.assertIn("BANNED_TR", rules)
            self.assertIn("BANNED_LOCALE_BRANCH", rules)
            self.assertIn("PO_TOKEN_MISMATCH", rules)
            self.assertIn("PO_PRINTF_SPEC", rules)
            self.assertIn("PO_BROKEN_WIKI_LINK", rules)
            self.assertIn("PO_UNCOVERED_KEY", rules)
            self.assertIn("OVERLAY_RAW_ENGINE_TOKEN", rules)


class RunL10nCiP1OverlayGuardTest(unittest.TestCase):
    def _write_overlay(self, data_dir: pathlib.Path, locale: str, domain: str, doc: object) -> None:
        _write_json(data_dir / "l10n" / locale / f"{domain}.json", doc)

    def test_valid_flat_and_nested_p1_records_pass(self) -> None:
        with tempfile.TemporaryDirectory(prefix="l10n_p1_ok_") as td:
            data_dir = pathlib.Path(td)
            expected = {"lore_sample": {"rec_flat", "rec_nested"}}
            for loc, text in (("vi", "Kiếm ý"), ("en", "Sword Intent")):
                self._write_overlay(
                    data_dir,
                    loc,
                    "lore_sample",
                    {
                        "schema_version": 1,
                        "locale": loc,
                        "domain": "lore_sample",
                        "records": {
                            "rec_flat": {"name": text},
                            "rec_nested": {"meta": {"count": 2}, "stages": [{"title": "", "body": text}]},
                        },
                    },
                )
            with mock.patch.object(run_l10n_ci, "_expected_p1_record_ids", return_value=expected):
                rep = run_l10n_ci.check_p1_overlays(data_dir)
            self.assertEqual(rep["violations"], [])
            self.assertEqual(rep["C_data_vi_p1"], 1.0)
            self.assertEqual(rep["C_data_en_p1"], 1.0)

    def test_empty_whitespace_missing_and_non_dict_p1_records_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="l10n_p1_bad_") as td:
            data_dir = pathlib.Path(td)
            expected = {
                "lore_sample": {"rec_ok", "rec_empty", "rec_ws", "rec_missing", "rec_nondict"},
            }
            self._write_overlay(
                data_dir,
                "vi",
                "lore_sample",
                {
                    "schema_version": 1,
                    "locale": "vi",
                    "domain": "lore_sample",
                    "records": {
                        "rec_ok": {"name": "Hợp lệ"},
                        "rec_empty": {},
                        "rec_ws": {"name": "   \t\n ", "nested": {"lines": ["", "   "]}},
                        "rec_nondict": "not a dict",
                    },
                },
            )
            self._write_overlay(
                data_dir,
                "en",
                "lore_sample",
                {
                    "schema_version": 1,
                    "locale": "en",
                    "domain": "lore_sample",
                    "records": {
                        "rec_ok": {"name": "Valid"},
                        "rec_empty": {"count": 7, "flag": True},
                        "rec_ws": {"desc": "   "},
                        "rec_nondict": ["list", "not", "dict"],
                    },
                },
            )
            with mock.patch.object(run_l10n_ci, "_expected_p1_record_ids", return_value=expected):
                rep = run_l10n_ci.check_p1_overlays(data_dir)

            # Only 1 of 5 required records is validly translated in each locale.
            self.assertAlmostEqual(rep["C_data_vi_p1"], 1.0 / 5.0)
            self.assertAlmostEqual(rep["C_data_en_p1"], 1.0 / 5.0)
            rules = {v["rule"] for v in rep["violations"]}
            self.assertIn("P1_OVERLAY_MISSING_RECORD", rules)
            self.assertIn("P1_OVERLAY_EMPTY_RECORD", rules)
            self.assertIn("P1_OVERLAY_INVALID_RECORD", rules)

    def test_invalid_overlay_schema_and_records_type_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="l10n_p1_schema_") as td:
            data_dir = pathlib.Path(td)
            expected = {"dom_schema": {"r1"}, "dom_records": {"r2"}}
            # vi: bool schema_version (invalid) and non-dict records (invalid)
            self._write_overlay(
                data_dir,
                "vi",
                "dom_schema",
                {"schema_version": True, "locale": "vi", "domain": "dom_schema", "records": {"r1": {"name": "A"}}},
            )
            self._write_overlay(
                data_dir,
                "vi",
                "dom_records",
                {"schema_version": 1, "locale": "vi", "domain": "dom_records", "records": ["not-a-dict"]},
            )
            # en: locale/domain mismatch + valid record, plus missing overlay file for dom_records
            self._write_overlay(
                data_dir,
                "en",
                "dom_schema",
                {"schema_version": 1, "locale": "fr", "domain": "wrong", "records": {"r1": {"name": "A"}}},
            )
            with mock.patch.object(run_l10n_ci, "_expected_p1_record_ids", return_value=expected):
                rep = run_l10n_ci.check_p1_overlays(data_dir)

            self.assertEqual(rep["C_data_vi_p1"], 0.0)
            self.assertAlmostEqual(rep["C_data_en_p1"], 0.5)
            rules = {v["rule"] for v in rep["violations"]}
            self.assertIn("P1_OVERLAY_SCHEMA", rules)
            self.assertIn("P1_OVERLAY_RECORDS", rules)
            self.assertIn("P1_OVERLAY_META", rules)
            self.assertIn("P1_OVERLAY_MISSING", rules)


if __name__ == "__main__":
    unittest.main()
