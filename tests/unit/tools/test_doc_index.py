#!/usr/bin/env python3
"""Hermetic unit tests for tools/qa/doc_index.py.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_doc_index.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_module():
    spec = importlib.util.spec_from_file_location(
        "doc_index", REPO_ROOT / "tools" / "qa" / "doc_index.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


di = _load_module()


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out = io.StringIO()
    err = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = di.main(argv)
    return rc, out.getvalue(), err.getvalue()


def _write(root: pathlib.Path, rel: str, content: str) -> pathlib.Path:
    p = root / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content, encoding="utf-8", newline="\n")
    return p


class ParserUnitTest(unittest.TestCase):
    def test_nested_h1_to_h6_spans_and_own_end_line(self) -> None:
        md = "\n".join(
            [
                "# Root",              # L1
                "intro line",          # L2
                "## Child A ##",       # L3
                "body a",              # L4
                "### Grandchild A1",   # L5
                "body a1",             # L6
                "#### Deep 4",         # L7
                "##### Deep 5",        # L8
                "###### Deep 6",       # L9
                "leaf line",           # L10
                "## Child B",          # L11
                "body b",              # L12
            ]
        ) + "\n"
        doc = di.parse_markdown_text(md, "design/gdd/sample.md")
        self.assertEqual(doc.total_lines, 12)
        by_title = {h.title: h for h in doc.headings}

        root_h = by_title["Root"]
        self.assertEqual((root_h.level, root_h.start_line, root_h.end_line, root_h.own_end_line), (1, 1, 12, 2))
        self.assertEqual(root_h.line_count, 12)
        self.assertEqual(root_h.own_line_count, 2)
        self.assertEqual(root_h.breadcrumb, "Root")

        child_a = by_title["Child A"]
        self.assertEqual((child_a.level, child_a.start_line, child_a.end_line, child_a.own_end_line), (2, 3, 10, 4))
        self.assertEqual(child_a.breadcrumb, "Root > Child A")

        deep6 = by_title["Deep 6"]
        self.assertEqual((deep6.level, deep6.start_line, deep6.end_line, deep6.own_end_line), (6, 9, 10, 10))
        self.assertEqual(
            deep6.breadcrumb,
            "Root > Child A > Grandchild A1 > Deep 4 > Deep 5 > Deep 6",
        )

        child_b = by_title["Child B"]
        self.assertEqual((child_b.start_line, child_b.end_line, child_b.own_end_line), (11, 12, 12))
        self.assertGreater(child_a.approx_bytes, 0)
        self.assertEqual(child_a.approx_tokens, child_a.approx_bytes // 4)

    def test_code_fence_immunity(self) -> None:
        md = "\n".join(
            [
                "# Real Top",
                "```markdown",
                "# Fake H1 in backticks",
                "## Fake H2 in backticks",
                "```",
                "````md",
                "```",
                "# Still inside 4-backtick fence",
                "```",
                "````",
                "   ~~~text",
                "### Fake H3 in tilde fence",
                "~~",
                "# Still inside 3-tilde fence",
                "   ~~~",
                "## Real After Fences",
                "done",
            ]
        ) + "\n"
        doc = di.parse_markdown_text(md, "fences.md")
        titles = [h.title for h in doc.headings]
        self.assertEqual(titles, ["Real Top", "Real After Fences"])
        self.assertEqual(doc.headings[0].start_line, 1)
        self.assertEqual(doc.headings[0].own_end_line, 15)
        self.assertEqual(doc.headings[0].end_line, 17)
        self.assertEqual(doc.headings[1].start_line, 16)
        self.assertEqual(doc.headings[1].end_line, 17)

    def test_trailing_hashes_c_sharp_and_vietnamese_unicode(self) -> None:
        md = "\n".join(
            [
                "# Guide ###",
                "## C# Interop #",
                "## Đạo Đồ & Linh Khí ###",
                "text with linh khi",
            ]
        ) + "\n"
        doc = di.parse_markdown_text(md, "unicode.md")
        titles = [h.title for h in doc.headings]
        self.assertEqual(titles, ["Guide", "C# Interop", "Đạo Đồ & Linh Khí"])
        self.assertIn("đạo", doc.headings[2].slug)
        self.assertEqual(di.normalize_match("Đạo Đồ & Linh Khí"), "dao do linh khi")
        self.assertEqual(doc.headings[2].approx_bytes, len("## Đạo Đồ & Linh Khí ###\ntext with linh khi\n".encode("utf-8")))


class CliSubcommandsTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)

        _write(
            self.root,
            "design/gdd/combat.md",
            "\n".join(
                [
                    "# Combat",
                    "Top intro about mitigation basics.",
                    "## 1. Overview",
                    "Overview line 1.",
                    "Overview line 2.",
                    "## Damage Formula",
                    "Formula intro.",
                    "### Mitigation",
                    "Defense reduces incoming dmg.",
                    "Line 2 of mitigation.",
                    "Line 3 of mitigation.",
                    "### Critical Hits",
                    "Crit doubles damage.",
                    "## Edge Cases",
                    "### Duplicate Note",
                    "First dup.",
                    "## Misc",
                    "### Duplicate Note",
                    "Second dup.",
                    "## Đạo Đồ Synergy",
                    "Special linh khí modifier.",
                ]
            )
            + "\n",
        )
        _write(
            self.root,
            "design/ux/hud.md",
            "# HUD Spec\n## Combat Bar\nDisplays mitigation shield.\n",
        )
        _write(
            self.root,
            "docs/architecture.md",
            "# Architecture\n## Data Flow\nLoads combat tables.\n",
        )
        _write(
            self.root,
            "design/reviews/old-review.md",
            "# Review\n## Mitigation Critique\nShould be excluded from design scope.\n",
        )
        # Ambiguous shorthand pair across gdd and docs
        _write(self.root, "design/gdd/shared.md", "# Shared GDD\n")
        _write(self.root, "docs/shared.md", "# Shared Docs\n")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_toc_depth_filter_shorthand_and_json(self) -> None:
        rc, out, _ = _run_cli(["--root", str(self.root), "toc", "combat", "--max-depth", "2", "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        self.assertEqual(data["file"], "design/gdd/combat.md")
        self.assertTrue(all(h["level"] <= 2 for h in data["headings"]))
        self.assertEqual(data["headings"][0]["title"], "Combat")

        rc2, out2, _ = _run_cli(["toc", "combat.md", "--filter", "mitigation", "--root", str(self.root)])
        self.assertEqual(rc2, 0)
        self.assertIn("Mitigation", out2)
        self.assertIn("L8-L11", out2)
        self.assertNotIn("Critical Hits", out2)

        # Ambiguous shorthand fails cleanly
        rc3, out3, _ = _run_cli(["toc", "shared", "--root", str(self.root), "--json"])
        self.assertEqual(rc3, 1)
        data3 = json.loads(out3)
        self.assertFalse(data3["ok"])
        self.assertEqual(len(data3["candidates"]), 2)

        # Missing file fails cleanly
        rc4, _, err4 = _run_cli(["toc", "nonexistent", "--root", str(self.root)])
        self.assertEqual(rc4, 1)
        self.assertIn("not found", err4.lower())

    def test_section_matching_shallow_truncate_index_and_errors(self) -> None:
        # Exact normalized / unnumbered match + compact JSON without duplicated "lines"
        rc, out, _ = _run_cli(["section", "combat", "Overview", "--exact", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        self.assertEqual(len(out.splitlines()), 1)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        self.assertEqual(data["file"], "design/gdd/combat.md")
        self.assertEqual(data["title"], "1. Overview")
        self.assertEqual(data["breadcrumb"], "Combat > 1. Overview")
        self.assertEqual(data["level"], 2)
        self.assertEqual((data["start_line"], data["end_line"], data["shown_end_line"]), (3, 5, 5))
        self.assertEqual(data["line_count"], 3)
        self.assertIn("approx_tokens", data)
        self.assertFalse(data["truncated"])
        self.assertFalse(data["shallow"])
        self.assertNotIn("lines", data)
        self.assertIn("Overview line 2.", data["text"])

        # Diacritic-folded Vietnamese query
        rc_vn, out_vn, _ = _run_cli(["section", "combat", "Dao Do Synergy", "--root", str(self.root), "--json"])
        self.assertEqual(rc_vn, 0)
        self.assertEqual(json.loads(out_vn)["title"], "Đạo Đồ Synergy")

        # Breadcrumb match
        rc_bc, out_bc, _ = _run_cli(
            ["section", "combat", "Damage Formula > Critical", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_bc, 0)
        self.assertEqual(json.loads(out_bc)["title"], "Critical Hits")

        # --shallow stops before child heading
        rc_sh, out_sh, _ = _run_cli(
            ["section", "combat", "Damage Formula", "--shallow", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_sh, 0)
        d_sh = json.loads(out_sh)
        self.assertEqual((d_sh["start_line"], d_sh["end_line"]), (6, 7))
        self.assertNotIn("Defense reduces", d_sh["text"])

        # --max-lines truncates cleanly with footer & line numbers toggle
        rc_tr, out_tr, _ = _run_cli(
            ["section", "combat", "Mitigation", "--max-lines", "2", "--root", str(self.root)]
        )
        self.assertEqual(rc_tr, 0)
        self.assertIn("L8: ### Mitigation", out_tr)
        self.assertIn("L9: Defense reduces incoming dmg.", out_tr)
        self.assertIn("2 more lines: L10-L11", out_tr)
        self.assertIn("--shallow", out_tr)
        self.assertIn("toc", out_tr)
        self.assertIn("--max-lines 0", out_tr)

        rc_noln, out_noln, _ = _run_cli(
            ["section", "combat", "Overview", "--no-line-numbers", "--root", str(self.root)]
        )
        self.assertEqual(rc_noln, 0)
        self.assertNotIn("L3:", out_noln)
        self.assertIn("## 1. Overview", out_noln)

        # Ambiguous match without --index lists candidates
        rc_amb, out_amb, _ = _run_cli(["section", "combat", "Duplicate Note", "--root", str(self.root), "--json"])
        self.assertEqual(rc_amb, 1)
        d_amb = json.loads(out_amb)
        self.assertFalse(d_amb["ok"])
        self.assertEqual(len(d_amb["candidates"]), 2)

        # --index disambiguates cleanly
        rc_idx, out_idx, _ = _run_cli(
            ["section", "combat", "Duplicate Note", "--index", "2", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_idx, 0)
        self.assertIn("Second dup.", json.loads(out_idx)["text"])

        # Out-of-range --index errors cleanly
        rc_oob, _, _ = _run_cli(
            ["section", "combat", "Duplicate Note", "--index", "9", "--root", str(self.root)]
        )
        self.assertEqual(rc_oob, 1)

        # Not found errors cleanly
        rc_nf, out_nf, _ = _run_cli(
            ["section", "combat", "NoSuchSection", "--exact", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_nf, 1)
        self.assertFalse(json.loads(out_nf)["ok"])

    def test_search_headings_and_body_and_scope_exclusions(self) -> None:
        # Default heading search
        rc, out, _ = _run_cli(["search", "Mitigation", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["mode"], "headings")
        self.assertEqual(data["total"], 1)
        self.assertEqual(data["matches"][0]["file"], "design/gdd/combat.md")
        self.assertEqual(data["matches"][0]["breadcrumb"], "Combat > Damage Formula > Mitigation")

        # Body search reports enclosing heading & line number across scopes
        rc_b, out_b, _ = _run_cli(["search", "mitigation", "--body", "--root", str(self.root), "--json"])
        self.assertEqual(rc_b, 0)
        d_b = json.loads(out_b)
        self.assertEqual(d_b["mode"], "body")
        body_hits = [m for m in d_b["matches"] if m["kind"] == "body"]
        self.assertEqual(len(body_hits), 4)  # combat L2, L10, L11, hud L3
        hud_hit = next(m for m in body_hits if m["file"] == "design/ux/hud.md")
        self.assertEqual(hud_hit["line"], 3)
        self.assertEqual(hud_hit["breadcrumb"], "HUD Spec > Combat Bar")

        # --scope design excludes design/reviews/
        rc_des, out_des, _ = _run_cli(["search", "Mitigation", "--scope", "design", "--root", str(self.root), "--json"])
        self.assertEqual(rc_des, 0)
        files = {m["file"] for m in json.loads(out_des)["matches"]}
        self.assertNotIn("design/reviews/old-review.md", files)
        self.assertIn("design/gdd/combat.md", files)

        # --limit truncates cleanly
        rc_lim, out_lim, _ = _run_cli(["--json", "search", "mitigation", "--body", "--limit", "2", "--root", str(self.root)])
        self.assertEqual(rc_lim, 0)
        d_lim = json.loads(out_lim)
        self.assertTrue(d_lim["truncated"])
        self.assertEqual(d_lim["returned"], 2)
        self.assertGreater(d_lim["total"], 2)

    def test_section_default_max_lines_200_and_unlimited(self) -> None:
        long_lines = ["# Long Doc", "## Big Section"] + [f"line {i}" for i in range(1, 260)]
        _write(self.root, "design/gdd/long.md", "\n".join(long_lines) + "\n")

        # Default caps at 200 lines and prints footer guidance
        rc_def, out_def, _ = _run_cli(["section", "long", "Big Section", "--root", str(self.root)])
        self.assertEqual(rc_def, 0)
        self.assertIn("L2: ## Big Section", out_def)
        self.assertIn("L201: line 199", out_def)
        self.assertNotIn("L202: line 200", out_def)
        self.assertIn("showing L2-L201 of L2-L261", out_def)
        self.assertIn("60 more lines: L202-L261", out_def)
        self.assertIn("--shallow", out_def)
        self.assertIn("toc", out_def)
        self.assertIn("--max-lines 0", out_def)

        # JSON reflects default cap and omits "lines"
        rc_json, out_json, _ = _run_cli(["section", "long", "Big Section", "--root", str(self.root), "--json"])
        self.assertEqual(rc_json, 0)
        self.assertEqual(len(out_json.splitlines()), 1)
        data = json.loads(out_json)
        self.assertTrue(data["truncated"])
        self.assertEqual(data["shown_end_line"], 201)
        self.assertEqual(data["remaining_lines"], 60)
        self.assertEqual(data["remaining_range"], "L202-L261")
        self.assertNotIn("lines", data)
        self.assertIn("line 199", data["text"])
        self.assertNotIn("line 200", data["text"])

        # Explicit --max-lines 0 disables truncation
        rc_unl, out_unl, _ = _run_cli(
            ["section", "long", "Big Section", "--max-lines", "0", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_unl, 0)
        d_unl = json.loads(out_unl)
        self.assertFalse(d_unl["truncated"])
        self.assertEqual(d_unl["shown_end_line"], 261)
        self.assertEqual(d_unl["remaining_lines"], 0)
        self.assertIn("line 259", d_unl["text"])

    def test_search_body_clips_long_paragraphs_around_match(self) -> None:
        prefix = "Alpha context " * 25  # 350 chars
        suffix = " omega trailing" * 25  # 375 chars
        mid_line = f"{prefix}NEEDLE_TOKEN{suffix}"
        start_line = f"START_NEEDLE {suffix}"
        end_line = f"{prefix}END_NEEDLE"
        vn_line = f"{prefix}Đạo Đồ{suffix}"
        _write(
            self.root,
            "design/gdd/long-paras.md",
            "\n".join(["# Long Paras", "## Dense Section", mid_line, start_line, end_line, vn_line]) + "\n",
        )

        # Middle match: both leading and trailing ellipses, <= 140 chars, contains match
        rc_mid, out_mid, _ = _run_cli(
            ["search", "NEEDLE_TOKEN", "--scope", "gdd", "--body", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_mid, 0)
        self.assertEqual(len(out_mid.splitlines()), 1)
        hit = json.loads(out_mid)["matches"][0]
        self.assertEqual(hit["line"], 3)
        self.assertEqual(hit["breadcrumb"], "Long Paras > Dense Section")
        snip = hit["snippet"]
        self.assertLessEqual(len(snip), 140)
        self.assertIn("NEEDLE_TOKEN", snip)
        self.assertTrue(snip.startswith("…"))
        self.assertTrue(snip.endswith("…"))

        # Start match: no leading ellipsis, trailing ellipsis
        rc_s, out_s, _ = _run_cli(
            ["search", "START_NEEDLE", "--scope", "gdd", "--body", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_s, 0)
        s_snip = json.loads(out_s)["matches"][0]["snippet"]
        self.assertLessEqual(len(s_snip), 140)
        self.assertIn("START_NEEDLE", s_snip)
        self.assertFalse(s_snip.startswith("…"))
        self.assertTrue(s_snip.endswith("…"))

        # End match: leading ellipsis, no trailing ellipsis
        rc_e, out_e, _ = _run_cli(
            ["search", "END_NEEDLE", "--scope", "gdd", "--body", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_e, 0)
        e_snip = json.loads(out_e)["matches"][0]["snippet"]
        self.assertLessEqual(len(e_snip), 140)
        self.assertIn("END_NEEDLE", e_snip)
        self.assertTrue(e_snip.startswith("…"))
        self.assertFalse(e_snip.endswith("…"))

        # Diacritic-folded Vietnamese match centers on the original text
        rc_vn, out_vn, _ = _run_cli(
            ["search", "dao do", "--scope", "gdd", "--body", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_vn, 0)
        vn_hit = next(m for m in json.loads(out_vn)["matches"] if m["file"] == "design/gdd/long-paras.md")
        self.assertLessEqual(len(vn_hit["snippet"]), 140)
        self.assertIn("Đạo Đồ", vn_hit["snippet"])
        self.assertTrue(vn_hit["snippet"].startswith("…"))
        self.assertTrue(vn_hit["snippet"].endswith("…"))

    def test_search_body_leaf_heading_truncation_and_default_limit(self) -> None:
        long_leaf = "Very Long Enclosing Subheading Title That Definitely Exceeds Sixty Four Characters Easily"
        lines = [
            "# Root Parent",
            "## Nested Mid",
            f"### {long_leaf}",
        ] + [f"needle item {i}" for i in range(1, 32)]
        _write(self.root, "design/gdd/many-hits.md", "\n".join(lines) + "\n")

        # Plain-text --body uses truncated leaf heading (<=64 chars) and defaults to 25 hits
        rc_txt, out_txt, _ = _run_cli(
            ["search", "needle item", "--scope", "gdd", "--body", "--root", str(self.root)]
        )
        self.assertEqual(rc_txt, 0)
        self.assertNotIn("Root Parent > Nested Mid", out_txt)
        expected_leaf = long_leaf[:63].rstrip() + "…"
        self.assertIn(f"[in {expected_leaf} L3-L34]", out_txt)
        self.assertIn("showing first 25 of 31 hits", out_txt)

        # JSON preserves full breadcrumb and respects default limit 25
        rc_json, out_json, _ = _run_cli(
            ["search", "needle item", "--scope", "gdd", "--body", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_json, 0)
        data = json.loads(out_json)
        self.assertEqual((data["total"], data["returned"], data["truncated"]), (31, 25, True))
        self.assertEqual(
            data["matches"][0]["breadcrumb"],
            f"Root Parent > Nested Mid > {long_leaf}",
        )

        # Heading-only plain-text search still prints full breadcrumb
        rc_h, out_h, _ = _run_cli(
            ["search", "Definitely Exceeds", "--scope", "gdd", "--root", str(self.root)]
        )
        self.assertEqual(rc_h, 0)
        self.assertIn(f"Root Parent > Nested Mid > {long_leaf}", out_h)

        # --limit 0 returns all hits
        rc_all, out_all, _ = _run_cli(
            ["search", "needle item", "--scope", "gdd", "--body", "--limit", "0", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_all, 0)
        d_all = json.loads(out_all)
        self.assertEqual((d_all["total"], d_all["returned"], d_all["truncated"]), (31, 31, False))

    def test_stats_text_and_json(self) -> None:
        rc, out, _ = _run_cli(["stats", "--top", "3", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        self.assertEqual(data["doc_count"], 5)
        self.assertEqual(len(data["top_docs"]), 3)
        self.assertEqual(data["top_docs"][0]["file"], "design/gdd/combat.md")
        self.assertIn("gdd", data["by_scope"])
        self.assertIn("ux", data["by_scope"])
        self.assertIn("docs", data["by_scope"])

        rc_txt, out_txt, _ = _run_cli(["stats", "--scope", "gdd", "--top", "2", "--root", str(self.root)])
        self.assertEqual(rc_txt, 0)
        self.assertIn("Doc Index Stats (scope=gdd): 2 docs", out_txt)
        self.assertIn("design/gdd/combat.md", out_txt)

    def test_default_root_resolves_repo_root_from_subdirectory(self) -> None:
        proc = subprocess.run(
            [sys.executable, "-I", "qa/doc_index.py", "stats", "--top", "3", "--json"],
            cwd=str(REPO_ROOT / "tools"),
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )
        self.assertEqual(proc.returncode, 0, msg=proc.stderr)
        data = json.loads(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertGreater(data["doc_count"], 0)


if __name__ == "__main__":
    unittest.main()
