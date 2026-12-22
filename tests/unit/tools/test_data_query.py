#!/usr/bin/env python3
"""Unit tests and small real-repo sanity check for tools/qa/data_query.py.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_data_query.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import pathlib
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_module():
    spec = importlib.util.spec_from_file_location(
        "data_query", REPO_ROOT / "tools" / "qa" / "data_query.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


dq = _load_module()


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out = io.StringIO()
    err = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = dq.main(argv)
    return rc, out.getvalue(), err.getvalue()


def _write_json(root: pathlib.Path, rel: str, obj: object) -> pathlib.Path:
    p = root / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8", newline="\n")
    return p


def _build_fixture_repo(root: pathlib.Path) -> None:
    # Multi-collection list-of-dicts file
    _write_json(
        root,
        "assets/data/multi.json",
        {
            "schema_version": 1,
            "stories": [
                {
                    "id": "story_alpha",
                    "name": "Alpha Tale (Thiên Đạo)",
                    "tags": ["sect", "opening"],
                    "meta": {"tier": 1, "active": True},
                    "weight": 10,
                },
                {
                    "id": "story_beta",
                    "name": "Beta Tale",
                    "tags": ["rogue", "combat"],
                    "meta": {"tier": 3, "active": False},
                    "weight": 25.5,
                    "note": None,
                },
                {
                    "id": "story_gamma",
                    "name": "Gamma Tale",
                    "tags": ["sect", "finale"],
                    "meta": {"tier": 5, "active": True},
                    "weight": 5,
                    "extra": "sword manual",
                },
            ],
            "events": [
                {"id": "ev_1", "story_id": "story_alpha", "title": "First Meeting", "cost": 0},
                {"id": "ev_2", "story_id": "story_beta", "title": "Ambush at Dawn", "cost": 15},
            ],
        },
    )

    # Single dict-of-dicts file
    _write_json(
        root,
        "assets/data/effects_sample.json",
        {
            "schema_version": 1,
            "_doc": "Sample effects map",
            "effects": {
                "Iron Palm": {"power": 12, "element": "earth", "rule": "Deals strike damage"},
                "Ice Hook": {"power": 8, "element": "water", "rule": "Drains linh lực each second"},
                "Flame Step": {"power": 20, "element": "fire", "rule": "Blink with burn"},
            },
        },
    )

    # List-of-dicts without standard ID field
    _write_json(
        root,
        "assets/data/anon_list.json",
        {"items": [{"foo": "a"}, {"foo": "b"}]},
    )

    # Sharded directory matching docs/data-sharding-plan.md contract
    _write_json(
        root,
        "assets/data/sharded_pack/_shard_manifest.json",
        {
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "sharded_pack",
            "merge": {
                "schema_version": "meta",
                "entries": {"strategy": "concat_list", "unique_key": "id"},
                "lookup": "merge_dict",
            },
            "shards": ["01_first.json", "02_second.json"],
        },
    )
    _write_json(
        root,
        "assets/data/sharded_pack/_meta.json",
        {"schema_version": 2, "_doc": "Sharded fixture"},
    )
    _write_json(
        root,
        "assets/data/sharded_pack/01_first.json",
        {
            "entries": [
                {"id": "e1", "name": "One", "score": 10},
                {"id": "e2", "name": "Two", "score": 20},
            ],
            "lookup": {"k1": {"val": 100}},
        },
    )
    _write_json(
        root,
        "assets/data/sharded_pack/02_second.json",
        {
            "entries": [
                {"id": "e3", "name": "Three", "score": 30},
            ],
            "lookup": {"k2": {"val": 200}},
        },
    )

    # Duplicate-key broken shards for negative testing
    _write_json(
        root,
        "assets/data/bad_shard_dict/_shard_manifest.json",
        {
            "schema_version": 1,
            "merge": {"lookup": "merge_dict"},
            "shards": ["a.json", "b.json"],
        },
    )
    _write_json(root, "assets/data/bad_shard_dict/a.json", {"lookup": {"dup": {"v": 1}}})
    _write_json(root, "assets/data/bad_shard_dict/b.json", {"lookup": {"dup": {"v": 2}}})

    _write_json(
        root,
        "assets/data/bad_shard_list/_shard_manifest.json",
        {
            "schema_version": 1,
            "merge": {"entries": {"strategy": "concat_list", "unique_key": "id"}},
            "shards": ["a.json", "b.json"],
        },
    )
    _write_json(root, "assets/data/bad_shard_list/a.json", {"entries": [{"id": "x1"}]})
    _write_json(root, "assets/data/bad_shard_list/b.json", {"entries": [{"id": "x1"}]})

    _write_json(
        root,
        "assets/data/bad_shard_meta/_shard_manifest.json",
        {
            "schema_version": 1,
            "merge": {"schema_version": "scalar"},
            "shards": ["a.json"],
        },
    )
    _write_json(root, "assets/data/bad_shard_meta/_meta.json", {"schema_version": 1})
    _write_json(root, "assets/data/bad_shard_meta/a.json", {"schema_version": 2})

    # Key-named list records for testing lookup by `key` and `name`
    _write_json(
        root,
        "assets/data/sects_like.json",
        {
            "sects": [
                {"key": "thien_xu", "name": "Thiên Xu Tông", "alignment": "trung"},
                {"key": "thanh_van", "name": "Thanh Vân Môn", "alignment": "chinh"},
            ]
        },
    )

    # Nested l10n-style file
    _write_json(
        root,
        "assets/data/l10n/en/overlay.json",
        {"strings": {"hello": "Hello"}},
    )


class DataQueryUnitTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)
        _build_fixture_repo(self.root)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_list_sorts_descending_and_rolls_up_shard_dirs(self) -> None:
        rc, out, _ = _run_cli(["--root", str(self.root), "--json", "list"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        sizes = [e["size_bytes"] for e in data["entries"]]
        self.assertEqual(sizes, sorted(sizes, reverse=True))
        paths = [e["path"] for e in data["entries"]]
        self.assertIn("assets/data/sharded_pack", paths)
        self.assertIn("assets/data/l10n/en/overlay.json", paths)
        # Individual shards inside sharded_pack must not appear as standalone files
        self.assertFalse(any("sharded_pack/01_first.json" in p for p in paths))
        shard_entry = next(e for e in data["entries"] if e["path"] == "assets/data/sharded_pack")
        self.assertEqual(shard_entry["type"], "sharded")
        self.assertEqual(shard_entry["shard_count"], 2)

    def test_target_resolution_variants_and_errors(self) -> None:
        for target in (
            "multi",
            "multi.json",
            "assets/data/multi.json",
            "res://assets/data/multi.json",
            "assets/data/l10n/en/overlay.json",
            "sharded_pack",
            "sharded_pack.json",
        ):
            rc, out, _ = _run_cli(["summary", target, "--root", str(self.root), "--json"])
            self.assertEqual(rc, 0, msg=f"Failed for target={target}: {out}")
            self.assertTrue(json.loads(out)["ok"])

        rc_bad, out_bad, _ = _run_cli(["summary", "multii", "--root", str(self.root), "--json"])
        self.assertEqual(rc_bad, 1)
        err = json.loads(out_bad)
        self.assertFalse(err["ok"])
        self.assertTrue(any("multi" in s for s in err["suggestions"]))

    def test_summary_reports_types_counts_ids_and_sample_keys(self) -> None:
        rc, out, _ = _run_cli(["summary", "multi", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        by_name = {f["name"]: f for f in data["fields"]}
        self.assertEqual(by_name["schema_version"]["kind"], "scalar")
        self.assertEqual(by_name["stories"]["label"], "list[3]")
        self.assertEqual(by_name["stories"]["id_field"], "id")
        self.assertIn("meta", by_name["stories"]["sample_keys"])
        self.assertEqual(by_name["events"]["label"], "list[2]")

        rc_txt, out_txt, _ = _run_cli(["summary", "effects_sample", "--root", str(self.root)])
        self.assertEqual(rc_txt, 0)
        self.assertIn("effects: dict[3]", out_txt)
        self.assertIn("id=(dict_key)", out_txt)

    def test_keys_auto_select_ambiguous_filter_limit_offset(self) -> None:
        # Unambiguous single collection
        rc, out, _ = _run_cli(["keys", "effects_sample", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["collection"], "effects")
        self.assertEqual(data["keys"], ["Iron Palm", "Ice Hook", "Flame Step"])

        # Ambiguous multi-collection requires --collection
        rc_amb, out_amb, _ = _run_cli(["keys", "multi", "--root", str(self.root), "--json"])
        self.assertEqual(rc_amb, 1)
        amb = json.loads(out_amb)
        self.assertFalse(amb["ok"])
        self.assertIn("stories", amb["suggestions"])
        self.assertIn("events", amb["suggestions"])

        # Explicit --collection + --filter + --limit + --offset
        rc2, out2, _ = _run_cli(
            ["keys", "multi", "--collection", "stories", "--filter", "story_", "--limit", "1", "--offset", "1", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc2, 0)
        d2 = json.loads(out2)
        self.assertEqual(d2["total"], 3)
        self.assertEqual(d2["keys"], ["story_beta"])

        # Human output footer
        rc3, out3, _ = _run_cli(
            ["keys", "multi", "--collection", "stories", "--limit", "2", "--offset", "1", "--root", str(self.root)]
        )
        self.assertEqual(rc3, 0)
        self.assertIn("showing 2-3 of 3 keys", out3)

        # Fallback to numeric indices when list items lack ID field
        rc4, out4, _ = _run_cli(["keys", "anon_list", "--root", str(self.root), "--json"])
        self.assertEqual(rc4, 0)
        self.assertEqual(json.loads(out4)["keys"], ["0", "1"])

    def test_get_exact_projection_multi_collection_and_missing(self) -> None:
        # Dict key fetch with _key projection
        rc, out, _ = _run_cli(
            ["get", "effects_sample", "Ice Hook", "--fields", "_key,element,power", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        d = json.loads(out)
        self.assertEqual(d["records"][0]["record"], {"_key": "Ice Hook", "element": "water", "power": 8})

        # List fetch by `key` and `name`
        rc_k, out_k, _ = _run_cli(["get", "sects_like", "thien_xu", "Thanh Vân Môn", "--root", str(self.root), "--json"])
        self.assertEqual(rc_k, 0)
        dk = json.loads(out_k)
        self.assertEqual(dk["count"], 2)

        # Multi-collection auto-search without --collection + dotted projection
        rc_m, out_m, _ = _run_cli(
            ["get", "multi", "story_alpha", "ev_2", "--fields", "id,meta.tier,title", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_m, 0)
        dm = json.loads(out_m)
        self.assertEqual(dm["count"], 2)
        by_id = {r["id"]: r for r in dm["records"]}
        self.assertEqual(by_id["story_alpha"]["collection"], "stories")
        self.assertEqual(by_id["story_alpha"]["record"]["meta.tier"], 1)
        self.assertEqual(by_id["ev_2"]["collection"], "events")
        self.assertEqual(by_id["ev_2"]["record"]["title"], "Ambush at Dawn")

        # Missing ID returns exit 1 with closest match suggestions
        rc_miss, out_miss, _ = _run_cli(
            ["get", "multi", "story_alpa", "--collection", "stories", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_miss, 1)
        dmiss = json.loads(out_miss)
        self.assertFalse(dmiss["ok"])
        self.assertEqual(dmiss["missing"], ["story_alpa"])
        self.assertIn("story_alpha", dmiss["suggestions"]["story_alpa"])

        # --max-chars truncation stays valid JSON in --json mode
        rc_t, out_t, _ = _run_cli(
            ["get", "multi", "story_alpha", "--collection", "stories", "--max-chars", "40", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_t, 0)
        dt = json.loads(out_t)
        self.assertTrue(dt["truncated"])
        self.assertEqual(dt["max_chars"], 40)
        self.assertGreater(dt["original_chars"], 40)
        self.assertEqual(len(dt["preview"]), 40)

    def test_find_operators_contains_has_text_count_and_truncation(self) -> None:
        # Numeric >= and <= on dotted path
        rc, out, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "meta.tier>=3", "--where", "weight<20", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        d = json.loads(out)
        self.assertEqual([m["id"] for m in d["matches"]], ["story_gamma"])

        # Bool comparison case-insensitive
        rc_b, out_b, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "meta.active=FALSE", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_b, 0)
        self.assertEqual([m["id"] for m in json.loads(out_b)["matches"]], ["story_beta"])

        # List membership = and !=
        rc_l, out_l, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "tags=sect", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_l, 0)
        self.assertEqual([m["id"] for m in json.loads(out_l)["matches"]], ["story_alpha", "story_gamma"])

        rc_ln, out_ln, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "tags!=sect", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_ln, 0)
        self.assertEqual([m["id"] for m in json.loads(out_ln)["matches"]], ["story_beta"])

        # --where on dict _key
        rc_k, out_k, _ = _run_cli(
            ["find", "effects_sample", "--where", "_key=Ice Hook", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_k, 0)
        self.assertEqual([m["id"] for m in json.loads(out_k)["matches"]], ["Ice Hook"])

        # --contains with UTF-8 string
        rc_c, out_c, _ = _run_cli(
            ["find", "effects_sample", "--contains", "rule=linh lực", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_c, 0)
        self.assertEqual([m["id"] for m in json.loads(out_c)["matches"]], ["Ice Hook"])

        # --has skips missing and null values
        rc_h, out_h, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--has", "extra", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_h, 0)
        self.assertEqual([m["id"] for m in json.loads(out_h)["matches"]], ["story_gamma"])

        rc_hn, out_hn, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--has", "note", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_hn, 0)
        self.assertEqual(json.loads(out_hn)["total"], 0)

        # --text across whole record including multi-collection --count-only
        rc_t, out_t, _ = _run_cli(
            ["find", "multi", "--text", "alpha", "--count-only", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_t, 0)
        dt = json.loads(out_t)
        self.assertEqual(dt["total"], 2)
        self.assertEqual(dt["per_collection"], {"stories": 1, "events": 1})

        # --full with --max-chars truncation
        rc_f, out_f, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--full", "--max-chars", "50", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_f, 0)
        df = json.loads(out_f)
        self.assertTrue(df["truncated"])
        self.assertEqual(df["max_chars"], 50)

        # Invalid --where syntax
        rc_inv, _, err_inv = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "not_an_expr", "--root", str(self.root)]
        )
        self.assertEqual(rc_inv, 1)
        self.assertIn("Invalid --where", err_inv)

    def test_sharded_manifest_merge_and_duplicate_errors(self) -> None:
        rc, out, _ = _run_cli(["summary", "sharded_pack", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        ds = json.loads(out)
        self.assertTrue(ds["meta"]["sharded"])
        self.assertEqual(ds["meta"]["shard_count"], 2)
        by_name = {f["name"]: f for f in ds["fields"]}
        self.assertEqual(by_name["schema_version"]["value"], 2)
        self.assertEqual(by_name["entries"]["label"], "list[3]")
        self.assertEqual(by_name["lookup"]["label"], "dict[2]")

        # Ordered concat_list keys
        rc_k, out_k, _ = _run_cli(["keys", "sharded_pack", "--collection", "entries", "--root", str(self.root), "--json"])
        self.assertEqual(rc_k, 0)
        self.assertEqual(json.loads(out_k)["keys"], ["e1", "e2", "e3"])

        # Merged dict lookup
        rc_g, out_g, _ = _run_cli(["get", "sharded_pack", "k2", "--collection", "lookup", "--root", str(self.root), "--json"])
        self.assertEqual(rc_g, 0)
        self.assertEqual(json.loads(out_g)["records"][0]["record"], {"val": 200})

        # Duplicate key rejections across shards
        for bad in ("bad_shard_dict", "bad_shard_list", "bad_shard_meta"):
            rc_b, out_b, _ = _run_cli(["summary", bad, "--root", str(self.root), "--json"])
            self.assertEqual(rc_b, 1, msg=f"Expected failure for {bad}")
            self.assertIn("Duplicate", json.loads(out_b)["error"])

    def test_find_full_max_chars_zero_disables_truncation(self) -> None:
        big_items = [{"id": f"item_{i}", "body": "x" * 1000} for i in range(25)]
        _write_json(self.root, "assets/data/big_full.json", {"items": big_items})

        # Default cap (20000) still applies when --max-chars is omitted on --full
        rc_def, out_def, _ = _run_cli(
            ["find", "big_full", "--collection", "items", "--full", "--limit", "50", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_def, 0)
        d_def = json.loads(out_def)
        self.assertTrue(d_def.get("truncated"))
        self.assertEqual(d_def["max_chars"], dq._DEFAULT_FULL_MAX_CHARS)

        # Explicit --max-chars 0 disables truncation completely
        rc_unl, out_unl, _ = _run_cli(
            ["find", "big_full", "--collection", "items", "--full", "--limit", "50", "--max-chars", "0", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_unl, 0)
        d_unl = json.loads(out_unl)
        self.assertFalse(d_unl.get("truncated", False))
        self.assertEqual(len(d_unl["matches"]), 25)

        # Multi-collection --full measures rendered wrapper length (with collection & id)
        rc_mc, out_mc, _ = _run_cli(
            ["find", "multi", "--text", "alpha", "--full", "--max-chars", "10", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_mc, 0)
        d_mc = json.loads(out_mc)
        self.assertTrue(d_mc["truncated"])
        rc_mc0, out_mc0, _ = _run_cli(
            ["find", "multi", "--text", "alpha", "--full", "--max-chars", "0", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_mc0, 0)
        mc_items = [
            {"collection": m["collection"], "id": m["id"], **m["record"]}
            for m in json.loads(out_mc0)["matches"]
        ]
        expected_len = len(dq._format_compact_leaf(mc_items))
        self.assertEqual(d_mc["original_chars"], expected_len)

    def test_get_nested_dotted_dict_key_projection(self) -> None:
        _write_json(
            self.root,
            "assets/data/nested_dict.json",
            {
                "wrap": {
                    "items": {
                        "alpha_key": {"v": 42, "note": "first"},
                        "beta_key": {"v": 99, "note": "second"},
                    }
                }
            },
        )
        rc, out, _ = _run_cli(
            ["get", "nested_dict", "alpha_key", "--collection", "wrap.items", "--fields", "_key,v", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["records"][0]["record"], {"_key": "alpha_key", "v": 42})

    def test_list_malformed_shard_manifest_does_not_crash(self) -> None:
        d_nonlist = _write_json(
            self.root, "assets/data/malformed_nonlist/_shard_manifest.json", {"shards": 123}
        ).parent
        _write_json(self.root, "assets/data/malformed_nonlist/a.json", {"ok": True})

        d_nondict = _write_json(
            self.root, "assets/data/malformed_nondict/_shard_manifest.json", ["not", "a", "dict"]
        ).parent
        _write_json(self.root, "assets/data/malformed_nondict/a.json", {"ok": True})

        d_badjson = self.root / "assets/data/malformed_badjson"
        d_badjson.mkdir(parents=True, exist_ok=True)
        (d_badjson / "_shard_manifest.json").write_text("{broken", encoding="utf-8")
        _write_json(self.root, "assets/data/malformed_badjson/a.json", {"ok": True})

        rc, out, _ = _run_cli(["list", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        entries = {e["path"]: e for e in json.loads(out)["entries"]}
        for rel, folder in (
            ("assets/data/malformed_nonlist", d_nonlist),
            ("assets/data/malformed_nondict", d_nondict),
            ("assets/data/malformed_badjson", d_badjson),
        ):
            self.assertIn(rel, entries)
            self.assertEqual(entries[rel]["type"], "sharded")
            self.assertEqual(entries[rel]["shard_count"], 0)
            expected_bytes = sum(p.stat().st_size for p in folder.iterdir() if p.is_file() and p.suffix == ".json")
            self.assertEqual(entries[rel]["size_bytes"], expected_bytes)

    def test_list_default_limit_40_and_filter(self) -> None:
        for i in range(45):
            _write_json(self.root, f"assets/data/bulk/item_{i:02d}.json", {"i": i})

        rc_def, out_def, _ = _run_cli(["list", "--root", str(self.root)])
        self.assertEqual(rc_def, 0)
        self.assertIn("pass --limit 0 for all or --filter <substr>", out_def)
        self.assertIn("showing 40 of ", out_def)

        rc_j, out_j, _ = _run_cli(["list", "--root", str(self.root), "--json"])
        self.assertEqual(rc_j, 0)
        dj = json.loads(out_j)
        self.assertEqual(dj["returned"], 40)
        self.assertGreater(dj["count"], 40)
        self.assertEqual(len(dj["entries"]), 40)

        rc_all, out_all, _ = _run_cli(["list", "--limit", "0", "--root", str(self.root), "--json"])
        self.assertEqual(rc_all, 0)
        dall = json.loads(out_all)
        self.assertEqual(dall["returned"], dall["count"])
        self.assertEqual(len(dall["entries"]), dall["count"])

        rc_flt, out_flt, _ = _run_cli(["list", "--filter", "BULK/ITEM_0", "--limit", "0", "--root", str(self.root), "--json"])
        self.assertEqual(rc_flt, 0)
        dflt = json.loads(out_flt)
        self.assertEqual(dflt["count"], 10)
        self.assertTrue(all("bulk/item_0" in e["path"] for e in dflt["entries"]))

    def test_keys_default_limit_50(self) -> None:
        _write_json(
            self.root,
            "assets/data/many_keys.json",
            {"items": [{"id": f"k_{i:02d}"} for i in range(65)]},
        )
        rc_def, out_def, _ = _run_cli(["keys", "many_keys", "--root", str(self.root), "--json"])
        self.assertEqual(rc_def, 0)
        d_def = json.loads(out_def)
        self.assertEqual(d_def["total"], 65)
        self.assertEqual(d_def["returned"], 50)
        self.assertEqual(d_def["limit"], 50)

        rc_all, out_all, _ = _run_cli(["keys", "many_keys", "--limit", "0", "--root", str(self.root), "--json"])
        self.assertEqual(rc_all, 0)
        self.assertEqual(json.loads(out_all)["returned"], 65)

    def test_get_default_max_chars_20000_and_zero_override(self) -> None:
        big_rec = {"id": "huge", "body": "x" * 25000}
        _write_json(self.root, "assets/data/big_get.json", {"items": [big_rec]})

        rc_def, out_def, _ = _run_cli(["get", "big_get", "huge", "--root", str(self.root), "--json"])
        self.assertEqual(rc_def, 0)
        d_def = json.loads(out_def)
        self.assertTrue(d_def.get("truncated"))
        self.assertEqual(d_def["max_chars"], dq._DEFAULT_GET_MAX_CHARS)
        self.assertGreater(d_def["original_chars"], dq._DEFAULT_GET_MAX_CHARS)

        rc_unl, out_unl, _ = _run_cli(
            ["get", "big_get", "huge", "--max-chars", "0", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_unl, 0)
        d_unl = json.loads(out_unl)
        self.assertFalse(d_unl.get("truncated", False))
        self.assertEqual(d_unl["records"][0]["record"]["body"], big_rec["body"])

    def test_compact_leaf_human_output_and_compact_json_mode(self) -> None:
        # Compact-leaf keeps short leaf dicts/arrays on a single line while staying valid JSON
        rc_get, out_get, _ = _run_cli(
            ["get", "multi", "story_alpha", "--collection", "stories", "--root", str(self.root)]
        )
        self.assertEqual(rc_get, 0)
        parsed_get = json.loads(out_get)
        self.assertEqual(parsed_get["id"], "story_alpha")
        self.assertIn('"tags": ["sect", "opening"]', out_get)
        self.assertIn('"meta": {"tier": 1, "active": true}', out_get)
        self.assertLess(out_get.count("\n"), json.dumps(parsed_get, indent=2, ensure_ascii=False).count("\n"))

        # find --full and find --fields also use compact-leaf rendering
        rc_ff, out_ff, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "id=story_alpha", "--full", "--root", str(self.root)]
        )
        self.assertEqual(rc_ff, 0)
        self.assertIn('"meta": {"tier": 1, "active": true}', out_ff)

        rc_fl, out_fl, _ = _run_cli(
            ["find", "multi", "--collection", "stories", "--where", "id=story_alpha", "--fields", "id,tags", "--root", str(self.root)]
        )
        self.assertEqual(rc_fl, 0)
        self.assertIn('"tags": ["sect", "opening"]', out_fl)

        # --json output is compact single-line JSON (no indent whitespace)
        rc_j, out_j, _ = _run_cli(
            ["get", "multi", "story_alpha", "--collection", "stories", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_j, 0)
        self.assertEqual(len(out_j.strip().splitlines()), 1)
        self.assertNotIn("\n  ", out_j)
        self.assertTrue(json.loads(out_j)["ok"])

        # Error --json output is also compact single-line JSON
        rc_e, out_e, _ = _run_cli(["summary", "does_not_exist", "--root", str(self.root), "--json"])
        self.assertEqual(rc_e, 1)
        self.assertEqual(len(out_e.strip().splitlines()), 1)
        self.assertFalse(json.loads(out_e)["ok"])


class RealRepoSanityTest(unittest.TestCase):
    def test_combat_rules_small_file_sanity(self) -> None:
        rc, out, _ = _run_cli(["summary", "combat_rules", "--root", str(REPO_ROOT), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        names = {f["name"] for f in data["fields"]}
        self.assertIn("schema_version", names)
        self.assertIn("duel", names)
        self.assertIn("beast", names)


if __name__ == "__main__":
    unittest.main()
