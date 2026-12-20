#!/usr/bin/env python3
"""Unit tests and real-repo smoke tests for tools/qa/gd_index.py.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_gd_index.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_module():
    spec = importlib.util.spec_from_file_location(
        "gd_index", REPO_ROOT / "tools" / "qa" / "gd_index.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


gdi = _load_module()


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out = io.StringIO()
    err = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = gdi.main(argv)
    return rc, out.getvalue(), err.getvalue()


def _write(root: pathlib.Path, rel: str, content: str) -> pathlib.Path:
    p = root / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(content, encoding="utf-8", newline="\n")
    return p


def _build_fixture_repo(root: pathlib.Path) -> None:
    """Create a rich synthetic Godot repo with classes, signals, preloads, inner classes, tscns, and tests."""
    _write(
        root,
        "src/core/base_entity.gd",
        """@tool
class_name BaseEntity
extends RefCounted

## Emitted when entity health changes.
signal health_changed(new_hp: int, old_hp: int)
signal died

enum State {
\tIDLE,
\tACTIVE,
}

const MAX_HP := 100
const _SHADER := \"\"\"shader_type canvas_item;
func fake_inside_triple_string() -> void:
\tpass
\"\"\"

# func commented_out_func() -> void:
# var commented_out_var := 1
# const COMMENTED_OUT_CONST := 2

@export var display_name: String = "Unnamed"
@export_range(0, 100)
var hp: int = MAX_HP:
\tget:
\t\tvar local_in_getter := hp
\t\treturn local_in_getter
\tset(v):
\t\tvar local_in_setter := clampi(v, 0, MAX_HP)
\t\thp = local_in_setter

@onready var tag_label: Label = null
static var instance_count: int = 0


## Multiline signature with default strings and comments.
static func compute_damage(
\tbase_dmg: int, # raw hit
\tlabel: String = "hit, #not_comment",
\tmult: float = 1.0,
) -> int:
\tvar local_var := base_dmg
\tconst LOCAL_CONST := 2
\tvar helper := func(x: int) -> int:
\t\treturn x * LOCAL_CONST
\treturn int(round(float(helper.call(local_var)) * mult))


func take_damage(amount: int) -> void:
\tvar old_hp := hp
\thp = maxi(0, hp - amount)
\thealth_changed.emit(hp, old_hp)
\tvar shader_txt := \"\"\"shader_type canvas_item;
uniform float flash = 1.0;
void fragment() {
\tCOLOR = vec4(1.0);
}\"\"\"
\tif hp == 0 and shader_txt != "":
\t\temit_signal(&"died")


func is_alive() -> bool: return hp > 0


class InlineBadge extends Control:
\tvar badge_value: int = 0

\tfunc render_badge() -> void:
\t\tvar tmp := badge_value
\t\tprint(tmp)


class DeferredExtendsLayer:
\textends Node2D
\tconst LAYER_ID := 7

\tfunc draw_layer() -> void:
\t\tpass
""",
    )

    _write(
        root,
        "src/gameplay/hero.gd",
        """class_name Hero
extends BaseEntity

const _WeaponHelper := preload("res://src/gameplay/weapon_helper.gd")
const _DYN_PATH := "res://src/gameplay/dynamic_plugin.gd"

func attack_target(target: BaseEntity) -> int:
\tvar plugin := load(_DYN_PATH)
\tvar dmg := _WeaponHelper.roll_damage(12)
\t# compute_damage should be ignored in comments
\tvar msg := "compute_damage should be ignored in strings"
\tvar final_dmg := BaseEntity.compute_damage(dmg, msg)
\ttarget.take_damage(final_dmg)
\tif plugin != null:
\t\treturn final_dmg
\treturn final_dmg


func bind_events(other: BaseEntity) -> void:
\tother.health_changed.connect(_on_other_hp)
\tother.connect("died", _on_other_died)


func _on_other_hp(_new_hp: int, _old_hp: int) -> void:
\tpass


func _on_other_died() -> void:
\tpass
""",
    )

    _write(
        root,
        "src/gameplay/weapon_helper.gd",
        """extends RefCounted

static func roll_damage(base_val: int) -> int:
\treturn base_val + 3
""",
    )

    _write(
        root,
        "src/gameplay/dynamic_plugin.gd",
        """extends RefCounted

func apply() -> bool:
\treturn true
""",
    )

    _write(
        root,
        "src/ui/hero_panel.gd",
        """extends Control

func show_hero(h: Hero) -> int:
\treturn h.hp
""",
    )

    _write(
        root,
        "src/ui/hero_panel.tscn",
        """[gd_scene load_steps=3 format=3]

[ext_resource type="Script" uid="uid://abc" path="res://src/ui/hero_panel.gd" id="1_script"]
[ext_resource type="Texture2D" path="res://assets/icon.png" id="2_tex"]
[ext_resource path="res://src/ui/sub_badge.tscn" type="PackedScene" id="3_sub"]

[node name="HeroPanel" type="Control"]
script = ExtResource("1_script")
""",
    )

    _write(
        root,
        "src/ui/sub_badge.tscn",
        """[gd_scene format=3]

[node name="SubBadge" type="Control"]
""",
    )

    _write(
        root,
        "tests/unit/gameplay/hero_test.gd",
        """extends GdUnitTestSuite

const _Weapon := preload("res://src/gameplay/weapon_helper.gd")

func test_hero_attack() -> void:
\tvar h := Hero.new()
\tvar dmg := BaseEntity.compute_damage(_Weapon.roll_damage(5))
\tassert_int(dmg).is_greater(0)
""",
    )

    _write(
        root,
        "tests/unit/gameplay/dynamic_plugin_test.gd",
        """extends GdUnitTestSuite

func test_stem_matched_dynamically() -> void:
\tvar p := "res://src/gameplay/" + "dynamic_plugin.gd"
\tassert_str(p).is_not_empty()
""",
    )

    _write(
        root,
        "tools/dev/debug_probe.gd",
        """extends SceneTree

func run_probe() -> void:
\tvar _h := Hero.new()
""",
    )

    # Excluded directories must NOT be indexed
    _write(root, "addons/fake_addon/ignored.gd", "class_name IgnoredAddon\nfunc nope():\n\tpass\n")
    _write(root, "prototypes/proto_a/ignored.gd", "class_name IgnoredProto\nfunc nope():\n\tpass\n")
    _write(root, "addons/fake_addon/ignored.tscn", '[ext_resource type="Script" path="res://src/gameplay/hero.gd" id="1"]\n')


class GdParserUnitTest(unittest.TestCase):
    def test_parse_gd_comprehensive_constructs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _build_fixture_repo(root)
            text = (root / "src/core/base_entity.gd").read_text(encoding="utf-8")
            entry, idents = gdi.parse_gd_source(text, "src/core/base_entity.gd")

            self.assertEqual(entry["class_name"], "BaseEntity")
            self.assertEqual(entry["extends"], "RefCounted")
            self.assertEqual(entry["scope"], "src")

            # Signals
            sig_names = [s["name"] for s in entry["signals"]]
            self.assertEqual(sig_names, ["health_changed", "died"])
            self.assertEqual(entry["signals"][0]["signature"], "signal health_changed(new_hp: int, old_hp: int)")

            # Enums
            self.assertEqual([e["name"] for e in entry["enums"]], ["State"])

            # Class-level consts only (not LOCAL_CONST, not commented-out)
            const_names = [c["name"] for c in entry["consts"]]
            self.assertEqual(const_names, ["MAX_HP", "_SHADER", "LAYER_ID"])
            self.assertEqual(entry["consts"][2]["owner_class"], "DeferredExtendsLayer")

            # Class-level vars only (not local vars in functions or get/set blocks, not commented-out)
            var_by_name = {v["name"]: v for v in entry["vars"]}
            self.assertEqual(
                set(var_by_name.keys()),
                {"display_name", "hp", "tag_label", "instance_count", "badge_value"},
            )
            self.assertTrue(var_by_name["display_name"]["exported"])
            self.assertTrue(var_by_name["hp"]["exported"])
            self.assertFalse(var_by_name["tag_label"]["exported"])
            self.assertFalse(var_by_name["instance_count"]["exported"])
            self.assertEqual(var_by_name["badge_value"]["owner_class"], "InlineBadge")

            # Inner classes (both inline extends and indented extends)
            ic_by_name = {c["name"]: c for c in entry["inner_classes"]}
            self.assertEqual(set(ic_by_name.keys()), {"InlineBadge", "DeferredExtendsLayer"})
            self.assertEqual(ic_by_name["InlineBadge"]["extends"], "Control")
            self.assertEqual(ic_by_name["DeferredExtendsLayer"]["extends"], "Node2D")
            self.assertLess(ic_by_name["InlineBadge"]["start_line"], ic_by_name["InlineBadge"]["end_line"])
            self.assertLess(
                ic_by_name["InlineBadge"]["end_line"], ic_by_name["DeferredExtendsLayer"]["start_line"]
            )

            # Functions: multiline signature, static, one-liner, inner-class methods, accurate end_line
            fn_by_name = {f["name"]: f for f in entry["functions"]}
            self.assertEqual(
                set(fn_by_name.keys()),
                {"compute_damage", "take_damage", "is_alive", "render_badge", "draw_layer"},
            )
            self.assertNotIn("fake_inside_triple_string", fn_by_name)
            self.assertNotIn("commented_out_func", fn_by_name)

            cd = fn_by_name["compute_damage"]
            self.assertTrue(cd["is_static"])
            self.assertEqual(cd["owner_class"], "BaseEntity")
            self.assertEqual(
                cd["signature"],
                'static func compute_damage(base_dmg: int, label: String = "hit, #not_comment", mult: float = 1.0) -> int',
            )
            # end_line must stop at `return ...`, not swallow blank lines before `take_damage`
            lines = text.splitlines()
            self.assertIn("return int(round(", lines[cd["end_line"] - 1])

            # take_damage contains column-0 multiline triple-quoted shader string and must NOT close early
            td = fn_by_name["take_damage"]
            self.assertIn('emit_signal(&"died")', lines[td["end_line"] - 1])

            # One-line function
            ia = fn_by_name["is_alive"]
            self.assertEqual(ia["line"], ia["end_line"])
            self.assertEqual(ia["signature"], "func is_alive() -> bool")

            # Inner class functions
            self.assertEqual(fn_by_name["render_badge"]["owner_class"], "InlineBadge")
            self.assertEqual(fn_by_name["draw_layer"]["owner_class"], "DeferredExtendsLayer")

            # Identifiers exclude comments and strings
            self.assertNotIn("fake_inside_triple_string", idents)
            self.assertNotIn("commented_out_func", idents)

    def test_parse_tscn_ext_resources(self) -> None:
        raw = """[gd_scene format=3]
[ext_resource type="Script" uid="uid://1" path="res://src/ui/hero_panel.gd" id="1"]
[ext_resource type="Texture2D" path="res://assets/icon.png" id="2"]
[ext_resource path="res://src/ui/sub_badge.tscn" type="PackedScene" id="3"]
[ext_resource type="Script" path="res://src/ui/hero_panel.gd" id="4"]
"""
        parsed = gdi.parse_tscn_source(raw)
        paths = [r["path"] for r in parsed["ext_resources"]]
        self.assertEqual(paths, ["res://src/ui/hero_panel.gd", "res://src/ui/sub_badge.tscn"])
        self.assertEqual(parsed["ext_resources"][0]["type"], "Script")
        self.assertEqual(parsed["ext_resources"][1]["type"], "PackedScene")


class CacheAndIncrementalTest(unittest.TestCase):
    def test_cache_hit_incremental_modify_add_class_and_delete(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _build_fixture_repo(root)

            # 1. Cold build
            idx1, meta1 = gdi.load_or_build_index(root)
            self.assertEqual(meta1["cache_status"], "rebuilt")
            self.assertGreater(meta1["parsed_gd"], 0)
            self.assertEqual(meta1["parsed_tscn"], 2)
            self.assertTrue((root / gdi.CACHE_REL_PATH).is_file())
            # Excluded dirs never appear
            self.assertNotIn("addons/fake_addon/ignored.gd", idx1["gd_files"])
            self.assertNotIn("prototypes/proto_a/ignored.gd", idx1["gd_files"])
            self.assertNotIn("addons/fake_addon/ignored.tscn", idx1["tscn_files"])

            # 2. Warm hit
            idx2, meta2 = gdi.load_or_build_index(root)
            self.assertEqual(meta2["cache_status"], "hit")
            self.assertEqual(meta2["parsed_gd"], 0)
            self.assertEqual(meta2["parsed_tscn"], 0)
            self.assertEqual(len(idx2["gd_files"]), len(idx1["gd_files"]))

            # 3. Modify 1 file (adding a new function + new class_name referenced elsewhere)
            # First add a reference in an UNCHANGED file before the class_name exists, or test adding a new class_name
            weapon_path = root / "src/gameplay/weapon_helper.gd"
            time.sleep(0.02)
            weapon_path.write_text(
                "class_name WeaponHelper\nextends RefCounted\n\nstatic func roll_damage(base_val: int) -> int:\n\treturn base_val + 5\n\nstatic func crit_damage(base_val: int) -> int:\n\treturn base_val * 2\n",
                encoding="utf-8",
            )
            idx3, meta3 = gdi.load_or_build_index(root)
            self.assertEqual(meta3["cache_status"], "incremental")
            self.assertEqual(meta3["parsed_gd"], 1)
            self.assertEqual(meta3["parsed_tscn"], 0)
            fn_names = [f["name"] for f in idx3["gd_files"]["src/gameplay/weapon_helper.gd"]["functions"]]
            self.assertIn("crit_damage", fn_names)
            self.assertIn("WeaponHelper", idx3["known_class_names"])

            # 3b. Add a brand-new class_name whose identifier already appears in an unchanged file
            _write(root, "src/gameplay/caller_ref.gd", "extends RefCounted\nfunc f() -> void:\n\tvar _x := LateClass.new()\n")
            _, meta3b1 = gdi.load_or_build_index(root)
            self.assertEqual(meta3b1["cache_status"], "incremental")
            _write(root, "src/gameplay/late_class.gd", "class_name LateClass\nextends RefCounted\n")
            idx3b2, meta3b2 = gdi.load_or_build_index(root)
            self.assertEqual(meta3b2["cache_status"], "incremental")
            self.assertEqual(meta3b2["parsed_gd"], 1)
            self.assertIn("LateClass", idx3b2["gd_files"]["src/gameplay/caller_ref.gd"]["class_refs"])

            # 4. Delete 1 file -> pruned cleanly
            (root / "tools/dev/debug_probe.gd").unlink()
            idx4, meta4 = gdi.load_or_build_index(root)
            self.assertEqual(meta4["cache_status"], "incremental")
            self.assertEqual(meta4["pruned_gd"], 1)
            self.assertNotIn("tools/dev/debug_probe.gd", idx4["gd_files"])

            # 5. Corrupted cache recovers cleanly
            (root / gdi.CACHE_REL_PATH).write_text("{corrupt json", encoding="utf-8")
            _, meta5 = gdi.load_or_build_index(root)
            self.assertEqual(meta5["cache_status"], "rebuilt")

            # 6. --no-cache does not write cache
            (root / gdi.CACHE_REL_PATH).unlink()
            _, meta6 = gdi.load_or_build_index(root, use_cache=False)
            self.assertEqual(meta6["cache_status"], "no-cache")
            self.assertFalse((root / gdi.CACHE_REL_PATH).is_file())


class SubcommandsEndToEndTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)
        _build_fixture_repo(self.root)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_outline_text_and_json_modes(self) -> None:
        rc, out, _ = _run_cli(["outline", "res://src/core/base_entity.gd", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        self.assertEqual(data["class_name"], "BaseEntity")
        self.assertEqual(len(data["functions"]), 5)

        rc2, out2, _ = _run_cli(
            ["outline", "src\\core\\base_entity.gd", "--funcs-only", "--filter", "damage", "--root", str(self.root)]
        )
        self.assertEqual(rc2, 0)
        self.assertIn("compute_damage", out2)
        self.assertIn("take_damage", out2)
        self.assertNotIn("is_alive", out2)
        self.assertNotIn("SIGNALS (", out2)

        rc3, out3, _ = _run_cli(["outline", "src/does_not_exist.gd", "--root", str(self.root), "--json"])
        self.assertEqual(rc3, 1)
        self.assertFalse(json.loads(out3)["ok"])

    def test_def_filters_and_exact(self) -> None:
        rc, out, _ = _run_cli(["def", "BaseEntity", "--kind", "class", "--exact", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["count"], 1)
        self.assertEqual(data["matches"][0]["file"], "src/core/base_entity.gd")

        rc2, out2, _ = _run_cli(["def", "damage", "--kind", "func", "--scope", "src", "--root", str(self.root)])
        self.assertEqual(rc2, 0)
        self.assertIn("compute_damage", out2)
        self.assertIn("take_damage", out2)
        self.assertIn("roll_damage", out2)
        self.assertNotIn("hero_test.gd", out2)

    def test_refs_ignores_comments_strings_and_reports_enclosing_func(self) -> None:
        rc, out, _ = _run_cli(["refs", "compute_damage", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        # Hits: def in base_entity.gd, call in hero.gd (ignoring comment & string lines!), call in hero_test.gd
        self.assertEqual(data["total"], 3)
        by_file = {r["file"]: r for r in data["refs"]}
        self.assertEqual(by_file["src/core/base_entity.gd"]["enclosing_func"], "compute_damage")
        self.assertTrue(by_file["src/core/base_entity.gd"]["is_def"])
        self.assertEqual(by_file["src/gameplay/hero.gd"]["enclosing_func"], "attack_target")
        self.assertFalse(by_file["src/gameplay/hero.gd"]["is_def"])
        self.assertEqual(by_file["tests/unit/gameplay/hero_test.gd"]["enclosing_func"], "test_hero_attack")

        # --limit caps output cleanly
        rc2, out2, _ = _run_cli(["refs", "compute_damage", "--limit", "1", "--root", str(self.root), "--json"])
        self.assertEqual(rc2, 0)
        data2 = json.loads(out2)
        self.assertTrue(data2["truncated"])
        self.assertEqual(len(data2["refs"]), 1)
        self.assertEqual(data2["total"], 3)

        # Text output renders cleanly
        rc3, out3, _ = _run_cli(["refs", "compute_damage", "--root", str(self.root)])
        self.assertEqual(rc3, 0)
        self.assertIn("(attack_target)", out3)

        # Enclosing function inside inner class reports InnerClass.method
        rc4, out4, _ = _run_cli(["--json", "--root", str(self.root), "refs", "badge_value"])
        self.assertEqual(rc4, 0)
        data4 = json.loads(out4)
        non_defs = [r for r in data4["refs"] if not r["is_def"]]
        self.assertEqual(len(non_defs), 1)
        self.assertEqual(non_defs[0]["enclosing_func"], "InlineBadge.render_badge")

    def test_signals_by_class_file_and_name(self) -> None:
        rc, out, _ = _run_cli(["signals", "BaseEntity", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertEqual(data["resolved_as"], "class")
        self.assertEqual(len(data["declarations"]), 2)
        self.assertEqual(len(data["emit_sites"]), 2)
        self.assertEqual(len(data["connect_sites"]), 2)
        emitted_sigs = {e["signal"] for e in data["emit_sites"]}
        connected_sigs = {c["signal"] for c in data["connect_sites"]}
        self.assertEqual(emitted_sigs, {"health_changed", "died"})
        self.assertEqual(connected_sigs, {"health_changed", "died"})

        # Lookup by file path
        rc2, out2, _ = _run_cli(["signals", "src/core/base_entity.gd", "--root", str(self.root), "--json"])
        self.assertEqual(rc2, 0)
        self.assertEqual(json.loads(out2)["resolved_as"], "file")

        # Lookup by signal name (text mode)
        rc3, out3, _ = _run_cli(["signals", "health_changed", "--root", str(self.root)])
        self.assertEqual(rc3, 0)
        self.assertIn("EMIT SITES:", out3)
        self.assertIn("CONNECT SITES:", out3)
        self.assertIn("bind_events", out3)

    def test_deps_and_rdeps(self) -> None:
        # Outgoing deps of hero.gd: extends BaseEntity, preloads weapon_helper.gd, loads dynamic_plugin.gd
        rc, out, _ = _run_cli(["deps", "src/gameplay/hero.gd", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        dep_files = {d["file"] for d in data["dependencies"]}
        self.assertEqual(
            dep_files,
            {"src/core/base_entity.gd", "src/gameplay/weapon_helper.gd", "src/gameplay/dynamic_plugin.gd"},
        )

        # Direct rdeps of hero.gd (depth 1): hero_panel.gd, hero_test.gd, debug_probe.gd
        rc2, out2, _ = _run_cli(["rdeps", "src/gameplay/hero.gd", "--depth", "1", "--root", str(self.root), "--json"])
        self.assertEqual(rc2, 0)
        rdep1 = {d["file"] for d in json.loads(out2)["dependencies"]}
        self.assertEqual(
            rdep1,
            {"src/ui/hero_panel.gd", "tests/unit/gameplay/hero_test.gd", "tools/dev/debug_probe.gd"},
        )

        # Transitive rdeps of hero.gd (depth 2) includes hero_panel.tscn via hero_panel.gd!
        rc3, out3, _ = _run_cli(["rdeps", "src/gameplay/hero.gd", "--depth", "2", "--root", str(self.root), "--json"])
        self.assertEqual(rc3, 0)
        rdep2 = {d["file"] for d in json.loads(out3)["dependencies"]}
        self.assertIn("src/ui/hero_panel.tscn", rdep2)

    def test_affected_files_and_git_since(self) -> None:
        # Explicit --files: weapon_helper.gd -> hero.gd -> hero_panel.gd -> hero_panel.tscn + hero_test.gd
        rc, out, _ = _run_cli(
            ["affected", "--files", "src/gameplay/weapon_helper.gd", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        data = json.loads(out)
        src_files = {x["file"] for x in data["affected_src"]}
        scene_files = {x["file"] for x in data["affected_scenes"]}
        test_files = {x["file"] for x in data["affected_tests"]}
        self.assertEqual(
            src_files, {"src/gameplay/weapon_helper.gd", "src/gameplay/hero.gd", "src/ui/hero_panel.gd"}
        )
        self.assertEqual(scene_files, {"src/ui/hero_panel.tscn"})
        self.assertEqual(test_files, {"tests/unit/gameplay/hero_test.gd"})

        # Stem-based test discovery for dynamic_plugin.gd -> dynamic_plugin_test.gd
        rc2, out2, _ = _run_cli(
            ["affected", "--files", "src/gameplay/dynamic_plugin.gd", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc2, 0)
        data2 = json.loads(out2)
        test_files2 = {x["file"] for x in data2["affected_tests"]}
        self.assertIn("tests/unit/gameplay/dynamic_plugin_test.gd", test_files2)

        # --since with a real temp git repo
        subprocess.run(["git", "-C", str(self.root), "init", "-q"], check=True)
        subprocess.run(["git", "-C", str(self.root), "config", "core.autocrlf", "false"], check=True)
        subprocess.run(["git", "-C", str(self.root), "config", "user.email", "test@example.com"], check=True)
        subprocess.run(["git", "-C", str(self.root), "config", "user.name", "Test"], check=True)
        subprocess.run(["git", "-C", str(self.root), "add", "."], check=True)
        subprocess.run(["git", "-C", str(self.root), "commit", "-q", "-m", "init"], check=True)

        # Modify weapon_helper.gd without committing
        p = self.root / "src/gameplay/weapon_helper.gd"
        p.write_text(p.read_text(encoding="utf-8") + "\n# tweak\n", encoding="utf-8")

        rc3, out3, _ = _run_cli(["affected", "--since", "HEAD", "--root", str(self.root), "--json"])
        self.assertEqual(rc3, 0)
        data3 = json.loads(out3)
        self.assertIn("src/gameplay/weapon_helper.gd", data3["changed_files"])
        self.assertIn("tests/unit/gameplay/hero_test.gd", {x["file"] for x in data3["affected_tests"]})

    def test_stats_text_and_json(self) -> None:
        rc, out, _ = _run_cli(["stats", "--root", str(self.root), "--json"])
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        self.assertEqual(data["files"]["gd_src"], 5)
        self.assertEqual(data["files"]["gd_tests"], 2)
        self.assertEqual(data["files"]["gd_tools"], 1)
        self.assertEqual(data["files"]["tscn_total"], 2)
        self.assertGreaterEqual(data["symbols"]["functions"], 10)

        rc2, out2, _ = _run_cli(["stats", "--root", str(self.root)])
        self.assertEqual(rc2, 0)
        self.assertIn("GD Index Stats (hit,", out2)


class RealRepoSmokeTest(unittest.TestCase):
    def test_real_repo_outline_game_session_and_map_screen(self) -> None:
        rc, out, _ = _run_cli(
            ["outline", "src/gameplay/session/game_session.gd", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc, 0)
        gs = json.loads(out)
        self.assertTrue(gs["ok"])
        self.assertEqual(gs["class_name"], "GameSession")
        self.assertEqual(gs["extends"], "RefCounted")
        self.assertGreaterEqual(gs["counts"]["functions"], 300)
        sig_names = {s["name"] for s in gs["signals"]}
        self.assertIn("life_ended", sig_names)
        self.assertIn("breakthrough_succeeded", sig_names)

        rc2, out2, _ = _run_cli(
            ["outline", "src/ui/greybox/map_screen.gd", "--funcs-only", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc2, 0)
        ms = json.loads(out2)
        self.assertTrue(ms["ok"])
        self.assertGreaterEqual(ms["counts"]["functions"], 500)

    def test_real_repo_def_refs_rdeps_affected(self) -> None:
        rc, out, _ = _run_cli(
            ["def", "GameSession", "--kind", "class", "--exact", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc, 0)
        d = json.loads(out)
        self.assertEqual(d["count"], 1)
        self.assertEqual(d["matches"][0]["file"], "src/gameplay/session/game_session.gd")

        rc2, out2, _ = _run_cli(["refs", "play_entrance_fade", "--root", str(REPO_ROOT), "--json"])
        self.assertEqual(rc2, 0)
        r = json.loads(out2)
        self.assertGreaterEqual(r["total"], 5)
        self.assertTrue(any(hit["enclosing_func"] for hit in r["refs"]))

        rc3, out3, _ = _run_cli(
            ["rdeps", "src/ui/windows/window_ui_helpers.gd", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc3, 0)
        rd = json.loads(out3)
        self.assertGreaterEqual(rd["count"], 20)

        rc4, out4, _ = _run_cli(
            ["affected", "--files", "src/debug_terminal/terminal_json.gd", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc4, 0)
        aff = json.loads(out4)
        self.assertIn("src/debug_terminal/terminal_app.gd", {x["file"] for x in aff["affected_src"]})
        self.assertGreaterEqual(aff["counts"]["affected_tests"], 2)


if __name__ == "__main__":
    unittest.main()
