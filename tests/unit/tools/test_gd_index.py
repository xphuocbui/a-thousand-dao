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

    def test_real_repo_native_cpp_parse_slice_and_rdeps(self) -> None:
        # 1. Fast parse + accurate extraction on 1.06 MB world_sim_core.cpp
        t0 = time.perf_counter()
        rc, out, _ = _run_cli(
            [
                "outline",
                "native/world_core/src/world_sim_core.cpp",
                "--funcs-only",
                "--no-cache",
                "--root",
                str(REPO_ROOT),
                "--json",
            ]
        )
        dt_world = time.perf_counter() - t0
        self.assertEqual(rc, 0)
        w = json.loads(out)
        self.assertTrue(w["ok"])
        self.assertEqual(w["language"], "cpp")
        self.assertGreaterEqual(w["counts"]["functions"], 200)
        self.assertLess(dt_world, 2.0)
        fn_names = {f["name"] for f in w["functions"]}
        self.assertIn("bake", fn_names)
        self.assertIn("_bind_methods", fn_names)

        # 2. Fast parse + slice on 196 KB fight_engine.hpp
        t1 = time.perf_counter()
        rc2, out2, _ = _run_cli(
            [
                "outline",
                "native/fight_core/src/fight_engine.hpp",
                "--no-cache",
                "--root",
                str(REPO_ROOT),
                "--json",
            ]
        )
        dt_fight = time.perf_counter() - t1
        self.assertEqual(rc2, 0)
        fe = json.loads(out2)
        self.assertTrue(fe["ok"])
        self.assertGreaterEqual(fe["counts"]["functions"], 100)
        self.assertLess(dt_fight, 1.0)
        self.assertIn("Fight", {c["name"] for c in fe["classes"]})

        rc3, out3, _ = _run_cli(
            [
                "slice",
                "native/fight_core/src/fight_engine.hpp",
                "Fight::reset",
                "--max-lines",
                "25",
                "--root",
                str(REPO_ROOT),
                "--json",
            ]
        )
        self.assertEqual(rc3, 0)
        sl = json.loads(out3)
        self.assertTrue(sl["ok"])
        self.assertEqual(len(sl["matches"]), 1)
        m = sl["matches"][0]
        self.assertEqual(m["name"], "reset")
        self.assertEqual(m["owner_class"], "fc::Fight")
        self.assertNotIn("lines", m)
        self.assertEqual(m["line_count"], 25)
        self.assertEqual(len(m["text"].splitlines()), 25)
        self.assertTrue(m["truncated"])

        # 3. Real rdeps on native/world_core/src/world_agency_solver.hpp & godot-cpp exclusion
        rc4, out4, _ = _run_cli(
            ["rdeps", "native/world_core/src/world_agency_solver.hpp", "--depth", "2", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc4, 0)
        rd = json.loads(out4)
        dep_files = {d["file"] for d in rd["dependencies"]}
        self.assertIn("native/world_core/src/world_sim_core.h", dep_files)
        self.assertIn("native/world_core/src/world_sim_core.cpp", dep_files)
        self.assertIn("native/sim_cli/world_runner.cpp", dep_files)

        idx, _ = gdi.load_or_build_index(REPO_ROOT)
        self.assertFalse(any(p.startswith("native/godot-cpp/") for p in idx["cpp_files"]))


def _build_native_cpp_fixture(root: pathlib.Path) -> None:
    """Add synthetic native C++ modules plus a vendored native/godot-cpp/ trap."""
    _write(
        root,
        "native/world_core/src/math_util.hpp",
        """#pragma once
#include <cstdint>
#include <string>

#define WC_VERSION 2
#define WC_ADD(a, b) \\
    ((a) + (b))

/*
#include "commented_fake.hpp"
void fake_in_block_comment() { }
*/

namespace wc {

static constexpr double WC_EPS = 1e-6;
const int WC_LIMIT = 42;

enum class Mode : uint8_t {
    FAST = 0,
    EXACT = 1
};

class ForwardOnly;
struct ForwardStruct;

struct Vec2 {
    double x = 0.0;
    double y = 0.0;

    explicit Vec2(double xx, double yy) noexcept : x{xx}, y{yy} {}

    double norm_sq() const noexcept {
        return x * x + y * y;
    }
};

template <typename T>
inline auto clamp_val(T v, T lo, T hi) -> T {
    if (v < lo) {
        return lo;
    }
    if (v > hi) {
        return hi;
    }
    return v;
}

inline const char *raw_banner() {
    // compute_total should be ignored in line comment
    /* compute_total should be ignored in block comment */
    const char *a = "compute_total { } in regular string";
    const char *b = R"delim(
void fake_inside_raw_string() {
    compute_total(1, 2);
}
)delim";
    return a[0] ? b : a;
}

} // namespace wc
""",
    )

    _write(
        root,
        "native/world_core/src/sim_engine.h",
        """#pragma once
#include "math_util.hpp"
#include <vector>

namespace wc {

class SimEngine {
    GDCLASS(SimEngine, RefCounted)

public:
    SimEngine(int seed);
    double tick(double dt) const;
    int overload_fn(int x) { return x + 1; }
    double overload_fn(double x) { return x * 2.0; }
};

} // namespace wc
""",
    )

    _write(
        root,
        "native/world_core/src/sim_engine.cpp",
        """#include "sim_engine.h"

namespace wc {

SimEngine::SimEngine(int seed) : _seed(seed) {
    for (int i = 0; i < 3; ++i) {
        if (i == 2) {
            break;
        }
    }
}

double SimEngine::tick(double dt) const {
    Vec2 v(dt, WC_EPS);
    double total = compute_total(v.norm_sq(), WC_LIMIT);
    return clamp_val<double>(total, 0.0, 100.0);
}

double compute_total(double a, double b) {
    return a + b;
}

} // namespace wc
""",
    )

    _write(
        root,
        "native/fight_core/c_api/c_bridge.cpp",
        """#include "../src/fight_shim.hpp"

extern "C" {

int fc_bridge_ping(void) {
    return 7;
}

}
""",
    )

    _write(
        root,
        "native/fight_core/src/fight_shim.hpp",
        """#pragma once
inline int shim_helper(int x) { return x * 3; }
""",
    )

    _write(
        root,
        "native/sim_cli/runner.cpp",
        """#include "math_util.hpp"
#include "fight_shim.hpp"

int main() {
    wc::Vec2 v(1.0, 2.0);
    return shim_helper(static_cast<int>(v.norm_sq()));
}
""",
    )

    # MUST be strictly excluded!
    _write(
        root,
        "native/godot-cpp/include/godot_cpp/core/class_db.hpp",
        """#pragma once
namespace godot {
class IgnoredGodotCppClass {
public:
    void compute_total() {}
};
}
""",
    )
    _write(
        root,
        "native/other_vendor/ignored.cpp",
        """void ignored_vendor_fn() {}
""",
    )


class SliceSubcommandTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)
        _build_fixture_repo(self.root)
        _build_native_cpp_fixture(self.root)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_slice_gd_top_level_inner_context_max_lines_and_miss(self) -> None:
        # 1. Multiline signature GDScript func + JSON schema contract
        rc, out, _ = _run_cli(
            ["slice", "src/core/base_entity.gd", "compute_damage", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        data = json.loads(out)
        self.assertTrue(data["ok"])
        self.assertEqual(data["file"], "src/core/base_entity.gd")
        self.assertEqual(len(data["matches"]), 1)
        m = data["matches"][0]
        for key in ("name", "kind", "owner_class", "start_line", "end_line", "signature", "line_count", "text", "truncated"):
            self.assertIn(key, m)
        self.assertNotIn("lines", m)
        self.assertEqual(m["line_count"], len(m["text"].splitlines()))
        self.assertEqual(m["name"], "compute_damage")
        self.assertEqual(m["kind"], "func")
        self.assertEqual(m["owner_class"], "BaseEntity")
        self.assertFalse(m["truncated"])
        self.assertIn("static func compute_damage(", m["text"])
        self.assertIn("return int(round(", m["text"])
        self.assertTrue(m["text"].startswith(f"L{m['start_line']}: "))

        # 2. Inner class qualified name `InlineBadge.render_badge`
        rc2, out2, _ = _run_cli(
            ["slice", "src/core/base_entity.gd", "InlineBadge.render_badge", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc2, 0)
        d2 = json.loads(out2)
        self.assertEqual(len(d2["matches"]), 1)
        self.assertEqual(d2["matches"][0]["owner_class"], "InlineBadge")
        self.assertIn("func render_badge()", d2["matches"][0]["text"])

        # 3. --context N and --max-lines N truncation in text & JSON modes
        rc3, out3, _ = _run_cli(
            [
                "slice",
                "src/core/base_entity.gd",
                "compute_damage",
                "--context",
                "2",
                "--max-lines",
                "4",
                "--root",
                str(self.root),
                "--json",
            ]
        )
        self.assertEqual(rc3, 0)
        d3 = json.loads(out3)
        m3 = d3["matches"][0]
        self.assertEqual(m3["start_line"], m["start_line"] - 2)
        self.assertEqual(m3["end_line"], m["end_line"] + 2)
        self.assertNotIn("lines", m3)
        self.assertEqual(m3["line_count"], 4)
        self.assertEqual(len(m3["text"].splitlines()), 4)
        self.assertTrue(m3["truncated"])

        rc3_txt, out3_txt, _ = _run_cli(
            [
                "slice",
                "src/core/base_entity.gd",
                "compute_damage",
                "--max-lines",
                "3",
                "--root",
                str(self.root),
            ]
        )
        self.assertEqual(rc3_txt, 0)
        self.assertIn("truncated to 3 lines", out3_txt)

        # 4. Multiline GDScript enum slice
        rc_enum, out_enum, _ = _run_cli(
            ["slice", "src/core/base_entity.gd", "State", "--kind", "enum", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_enum, 0)
        de = json.loads(out_enum)
        self.assertEqual(de["matches"][0]["kind"], "enum")
        self.assertIn("ACTIVE,", de["matches"][0]["text"])

        # 5. Missing symbol returns exit code 1 + candidates
        rc_miss, out_miss, _ = _run_cli(
            ["slice", "src/core/base_entity.gd", "compute_damag", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_miss, 1)
        dm = json.loads(out_miss)
        self.assertFalse(dm["ok"])
        self.assertTrue(any("compute_damage" in c for c in dm["candidates"]))

    def test_slice_cpp_free_qualified_inline_overloads_and_raw_strings(self) -> None:
        # 1. Free function with raw string & comments containing braces
        rc, out, _ = _run_cli(
            ["slice", "native/world_core/src/math_util.hpp", "raw_banner", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        d = json.loads(out)
        self.assertTrue(d["ok"])
        self.assertEqual(len(d["matches"]), 1)
        m = d["matches"][0]
        self.assertEqual(m["owner_class"], "wc")
        self.assertIn("return a[0] ? b : a;", m["text"])

        # 2. Qualified out-of-line C++ method `SimEngine::tick`
        rc2, out2, _ = _run_cli(
            ["slice", "native/world_core/src/sim_engine.cpp", "SimEngine::tick", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc2, 0)
        d2 = json.loads(out2)
        self.assertEqual(len(d2["matches"]), 1)
        self.assertEqual(d2["matches"][0]["owner_class"], "wc::SimEngine")
        self.assertIn("clamp_val<double>", d2["matches"][0]["text"])

        # 3. Inline struct method `Vec2::norm_sq` and `--kind struct`
        rc3, out3, _ = _run_cli(
            ["slice", "native/world_core/src/math_util.hpp", "Vec2::norm_sq", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc3, 0)
        self.assertEqual(json.loads(out3)["matches"][0]["owner_class"], "wc::Vec2")

        rc4, out4, _ = _run_cli(
            ["slice", "native/world_core/src/math_util.hpp", "Vec2", "--kind", "struct", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc4, 0)
        m4 = json.loads(out4)["matches"][0]
        self.assertEqual(m4["kind"], "struct")
        self.assertIn("double norm_sq()", m4["text"])

        # 4. Overloaded methods + --index disambiguation
        rc5, out5, _ = _run_cli(
            ["slice", "native/world_core/src/sim_engine.h", "overload_fn", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc5, 0)
        d5 = json.loads(out5)
        self.assertEqual(len(d5["matches"]), 2)

        rc6, out6, _ = _run_cli(
            [
                "slice",
                "native/world_core/src/sim_engine.h",
                "overload_fn",
                "--index",
                "2",
                "--root",
                str(self.root),
                "--json",
            ]
        )
        self.assertEqual(rc6, 0)
        d6 = json.loads(out6)
        self.assertEqual(len(d6["matches"]), 1)
        self.assertIn("double x", d6["matches"][0]["text"])

    def test_slice_default_max_lines_cap_override_and_compact_json(self) -> None:
        # Build a 240-line GDScript function (1 header + 239 body lines) to test default 200-line cap.
        body_lines = [f"\tacc += {i}" for i in range(1, 239)]
        giant_src = (
            "class_name GiantHolder\nextends RefCounted\n\n"
            "func giant_fn() -> int:\n\tvar acc := 0\n"
            + "\n".join(body_lines)
            + "\n\treturn acc\n"
        )
        # Function spans L4..L244 -> 241 lines total.
        _write(self.root, "src/gameplay/giant_holder.gd", giant_src)

        # 1. Default slice caps at 200 lines and emits compact single-line JSON with no duplicate "lines" key.
        rc_def, out_def, _ = _run_cli(
            ["slice", "src/gameplay/giant_holder.gd", "giant_fn", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_def, 0)
        self.assertNotIn("\n", out_def.strip())
        d_def = json.loads(out_def)
        self.assertEqual(d_def["max_lines"], 200)
        m_def = d_def["matches"][0]
        self.assertNotIn("lines", m_def)
        self.assertTrue(m_def["truncated"])
        self.assertEqual(m_def["line_count"], 200)
        self.assertEqual(m_def["omitted_lines"], 41)
        self.assertEqual(len(m_def["text"].splitlines()), 200)

        # 2. Default text output includes the truncation footer referencing --max-lines 0.
        rc_txt, out_txt, _ = _run_cli(
            ["slice", "src/gameplay/giant_holder.gd", "giant_fn", "--root", str(self.root)]
        )
        self.assertEqual(rc_txt, 0)
        self.assertIn(
            "... (truncated to 200 lines; 41 more lines through L244 — pass --max-lines 0 for full body)",
            out_txt,
        )

        # 3. Explicit --max-lines 0 overrides the cap and returns the full 241-line body.
        rc_full, out_full, _ = _run_cli(
            [
                "slice",
                "src/gameplay/giant_holder.gd",
                "giant_fn",
                "--max-lines",
                "0",
                "--root",
                str(self.root),
                "--json",
            ]
        )
        self.assertEqual(rc_full, 0)
        d_full = json.loads(out_full)
        self.assertEqual(d_full["max_lines"], 0)
        m_full = d_full["matches"][0]
        self.assertNotIn("lines", m_full)
        self.assertFalse(m_full["truncated"])
        self.assertEqual(m_full["omitted_lines"], 0)
        self.assertEqual(m_full["line_count"], 241)
        self.assertEqual(len(m_full["text"].splitlines()), 241)
        self.assertIn("return acc", m_full["text"])

        # 4. Compact JSON applies across other subcommands too (e.g. outline).
        rc_out, out_out, _ = _run_cli(
            ["outline", "src/core/base_entity.gd", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_out, 0)
        self.assertNotIn("\n", out_out.strip())
        self.assertTrue(json.loads(out_out)["ok"])


class NativeCppIndexingTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self._tmp.name)
        _build_fixture_repo(self.root)
        _build_native_cpp_fixture(self.root)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_cpp_parser_outline_def_refs_and_godot_cpp_exclusion(self) -> None:
        # 1. Outline of math_util.hpp
        rc, out, _ = _run_cli(
            ["outline", "native/world_core/src/math_util.hpp", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc, 0)
        o = json.loads(out)
        self.assertEqual(o["language"], "cpp")
        self.assertEqual([n["name"] for n in o["namespaces"]], ["wc"])
        # Forward declarations ForwardOnly / ForwardStruct must be skipped
        cls_names = [c["name"] for c in o["classes"]]
        self.assertEqual(cls_names, ["Vec2"])
        self.assertEqual(o["classes"][0]["kind"], "struct")
        self.assertEqual([e["name"] for e in o["enums"]], ["Mode"])
        const_names = {c["name"] for c in o["consts"]}
        self.assertTrue({"WC_VERSION", "WC_ADD", "WC_EPS", "WC_LIMIT"}.issubset(const_names))
        fn_names = {f["name"] for f in o["functions"]}
        self.assertEqual(fn_names, {"Vec2", "norm_sq", "clamp_val", "raw_banner"})
        # Fake functions inside block comments or raw strings must NOT be extracted
        self.assertNotIn("fake_in_block_comment", fn_names)
        self.assertNotIn("fake_inside_raw_string", fn_names)
        # Commented-out #include must NOT be extracted
        self.assertEqual(o["includes"], [])

        # 2. `def` with `--scope native` and exclusion of `native/godot-cpp/` + `native/other_vendor/`
        rc_def, out_def, _ = _run_cli(
            ["def", "compute_total", "--scope", "native", "--exact", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_def, 0)
        dd = json.loads(out_def)
        self.assertEqual(dd["count"], 1)
        self.assertEqual(dd["matches"][0]["file"], "native/world_core/src/sim_engine.cpp")

        rc_ign, out_ign, _ = _run_cli(
            ["def", "IgnoredGodotCppClass", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_ign, 0)
        self.assertEqual(json.loads(out_ign)["count"], 0)

        rc_ext, out_ext, _ = _run_cli(
            ["def", "fc_bridge_ping", "--scope", "native", "--exact", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_ext, 0)
        self.assertEqual(json.loads(out_ext)["count"], 1)

        # 3. `refs` ignores //, /* */, "...", and R"delim(...)delim" in C++ files
        rc_refs, out_refs, _ = _run_cli(
            ["refs", "compute_total", "--scope", "native", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_refs, 0)
        dr = json.loads(out_refs)
        # Only sim_engine.cpp (call in wc::SimEngine::tick + def in wc::compute_total) — ZERO hits in math_util.hpp or godot-cpp!
        self.assertEqual(dr["files_matched"], 1)
        self.assertEqual(dr["total"], 2)
        self.assertTrue(all(h["file"] == "native/world_core/src/sim_engine.cpp" for h in dr["refs"]))
        enclosing_funcs = {h["enclosing_func"] for h in dr["refs"]}
        self.assertEqual(enclosing_funcs, {"wc::SimEngine::tick", "wc::compute_total"})

    def test_cpp_deps_rdeps_affected_isolation_stats_and_v1_cache_upgrade(self) -> None:
        # 1. `deps` & `rdeps` across relative, module src/, and sim_cli cross-module includes
        rc_d, out_d, _ = _run_cli(
            ["deps", "native/fight_core/c_api/c_bridge.cpp", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_d, 0)
        dep_files = {d["file"] for d in json.loads(out_d)["dependencies"]}
        self.assertEqual(dep_files, {"native/fight_core/src/fight_shim.hpp"})

        rc_r, out_r, _ = _run_cli(
            ["rdeps", "native/world_core/src/math_util.hpp", "--depth", "2", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_r, 0)
        rdep_files = {d["file"] for d in json.loads(out_r)["dependencies"]}
        self.assertEqual(
            rdep_files,
            {
                "native/world_core/src/sim_engine.h",
                "native/world_core/src/sim_engine.cpp",
                "native/sim_cli/runner.cpp",
            },
        )

        # 2. `affected` places native C++ files in `affected_native` and NEVER pollutes `affected_src`/`affected_tools`/`affected_tests`
        rc_a, out_a, _ = _run_cli(
            ["affected", "--files", "native/world_core/src/math_util.hpp", "--root", str(self.root), "--json"]
        )
        self.assertEqual(rc_a, 0)
        da = json.loads(out_a)
        self.assertEqual(da["affected_src"], [])
        self.assertEqual(da["affected_tools"], [])
        self.assertEqual(da["affected_tests"], [])
        native_files = {x["file"] for x in da["affected_native"]}
        self.assertEqual(
            native_files,
            {
                "native/world_core/src/math_util.hpp",
                "native/world_core/src/sim_engine.h",
                "native/world_core/src/sim_engine.cpp",
                "native/sim_cli/runner.cpp",
            },
        )

        # 3. `stats` reports C++ counts & symbols and excludes godot-cpp / other_vendor
        rc_s, out_s, _ = _run_cli(["stats", "--root", str(self.root), "--json"])
        self.assertEqual(rc_s, 0)
        ds = json.loads(out_s)
        self.assertEqual(ds["schema_version"], 2)
        self.assertEqual(ds["files"]["cpp_total"], 6)
        self.assertGreater(ds["files"]["total_cpp_lines"], 50)
        self.assertGreaterEqual(ds["cpp_symbols"]["functions"], 8)

        # 4. Schema v1 -> v2 cache auto-rebuild compatibility
        cache_path = self.root / gdi.CACHE_REL_PATH
        v1_payload = {
            "schema_version": 1,
            "generated_at": 0.0,
            "known_class_names": [],
            "gd_files": {},
            "tscn_files": {},
        }
        cache_path.write_text(json.dumps(v1_payload), encoding="utf-8")
        idx, meta = gdi.load_or_build_index(self.root)
        self.assertEqual(meta["cache_status"], "rebuilt")
        self.assertEqual(idx["schema_version"], 2)
        self.assertEqual(len(idx["cpp_files"]), 6)
        self.assertFalse(any("godot-cpp" in p for p in idx["cpp_files"]))


class ReviewFixesRegressionTest(unittest.TestCase):
    def test_slice_gd_triple_quoted_const_and_multiline_var_property(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "src/ui/shader_holder.gd",
                '''class_name ShaderHolder
extends Node

const MULTI_SHADER := """shader_type canvas_item;
uniform float alpha = 1.0;
void fragment() {
\tCOLOR = vec4(1.0, 1.0, 1.0, alpha);
}
"""

var prop_paren: int = (
\t1 + 2
):
\tget:
\t\tvar s := """line0
line1"""
\t\treturn prop_paren if s != "" else 0
\tset(v):
\t\tprop_paren = v

var prop_tq: String = """hello
world""":
\tget:
\t\treturn prop_tq

func after_props() -> int:
\treturn prop_paren
''',
            )

            # 1. Multiline triple-quoted const slices to closing `"""`
            rc1, out1, _ = _run_cli(
                ["slice", "src/ui/shader_holder.gd", "MULTI_SHADER", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc1, 0)
            m1 = json.loads(out1)["matches"][0]
            self.assertEqual(m1["start_line"], 4)
            self.assertEqual(m1["end_line"], 9)
            self.assertNotIn("lines", m1)
            self.assertEqual(m1["line_count"], 6)
            self.assertIn("COLOR = vec4", m1["text"])
            self.assertEqual(m1["text"].splitlines()[-1], 'L9: """')

            # 2. Multiline parenthesized var with get/set property block (including column-0 triple-quoted string)
            rc2, out2, _ = _run_cli(
                ["slice", "src/ui/shader_holder.gd", "prop_paren", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc2, 0)
            m2 = json.loads(out2)["matches"][0]
            self.assertEqual(m2["start_line"], 11)
            self.assertEqual(m2["end_line"], 19)
            self.assertIn("set(v):", m2["text"])
            self.assertIn("prop_paren = v", m2["text"])

            # 3. Multiline triple-quoted var with get block
            rc3, out3, _ = _run_cli(
                ["slice", "src/ui/shader_holder.gd", "prop_tq", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc3, 0)
            m3 = json.loads(out3)["matches"][0]
            self.assertEqual(m3["start_line"], 21)
            self.assertEqual(m3["end_line"], 24)
            self.assertIn("return prop_tq", m3["text"])

        # 4. Real-repo regression check: border_mesh.gd SHADER spans L12-L54 (43 lines)
        rc_real, out_real, _ = _run_cli(
            ["slice", "src/ui/map/border_mesh.gd", "SHADER", "--no-cache", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc_real, 0)
        mr = json.loads(out_real)["matches"][0]
        self.assertEqual(mr["start_line"], 12)
        self.assertEqual(mr["end_line"], 54)
        self.assertNotIn("lines", mr)
        self.assertEqual(mr["line_count"], 43)
        self.assertEqual(len(mr["text"].splitlines()), 43)

    def test_cpp_templated_and_multiline_header_refs_is_def(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "native/world_core/src/tpl_defs.hpp",
                """#pragma once

namespace demo {

template <typename T>
struct TplBox {
    T val;
};

template <typename T>
inline T
tpl_helper(T v) {
    TplBox<T> box{v};
    return box.val;
}

inline int use_helper() {
    return tpl_helper(42);
}

} // namespace demo
""",
            )
            rc1, out1, _ = _run_cli(
                ["refs", "tpl_helper", "--scope", "native", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc1, 0)
            refs1 = json.loads(out1)["refs"]
            by_line1 = {r["line"]: r for r in refs1}
            self.assertIn(12, by_line1)
            self.assertTrue(by_line1[12]["is_def"])
            self.assertIn(18, by_line1)
            self.assertFalse(by_line1[18]["is_def"])

            rc2, out2, _ = _run_cli(
                ["refs", "TplBox", "--scope", "native", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc2, 0)
            refs2 = json.loads(out2)["refs"]
            by_line2 = {r["line"]: r for r in refs2}
            self.assertIn(6, by_line2)
            self.assertTrue(by_line2[6]["is_def"])
            self.assertIn(13, by_line2)
            self.assertFalse(by_line2[13]["is_def"])

        # Real-repo regression check: pack_common.hpp:58 adapter_is_string must have is_def: True
        rc_real, out_real, _ = _run_cli(
            ["refs", "adapter_is_string", "--scope", "native", "--no-cache", "--root", str(REPO_ROOT), "--json"]
        )
        self.assertEqual(rc_real, 0)
        real_refs = json.loads(out_real)["refs"]
        pack_hits = [r for r in real_refs if r["file"] == "native/fight_core/src/pack_common.hpp" and r["line"] == 58]
        self.assertEqual(len(pack_hits), 1)
        self.assertTrue(pack_hits[0]["is_def"])

    def test_cpp_operators_shift_and_compound_assignment(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "native/world_core/src/ops.hpp",
                """#pragma once
#include <ostream>

namespace ops {

struct Bits {
    unsigned v = 0;

    Bits &operator+=(unsigned x) { v += x; return *this; }
    Bits &operator-=(unsigned x) { v -= x; return *this; }
    Bits &operator*=(unsigned x) { v *= x; return *this; }
    Bits &operator/=(unsigned x) { v /= x; return *this; }
    Bits &operator%=(unsigned x) { v %= x; return *this; }
    Bits &operator&=(unsigned x) { v &= x; return *this; }
    Bits &operator|=(unsigned x) { v |= x; return *this; }
    Bits &operator^=(unsigned x) { v ^= x; return *this; }
    Bits &operator<<=(unsigned n) { v <<= n; return *this; }
    Bits &operator>>=(unsigned n) { v >>= n; return *this; }
    int operator<=>(const Bits &o) const { return int(v) - int(o.v); }
};

inline std::ostream &operator<<(std::ostream &os, const Bits &b) {
    return os << b.v;
}

inline std::istream &operator>>(std::istream &is, Bits &b) {
    return is >> b.v;
}

} // namespace ops
""",
            )
            rc, out, _ = _run_cli(
                ["outline", "native/world_core/src/ops.hpp", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc, 0)
            fn_names = {f["name"] for f in json.loads(out)["functions"]}
            expected = {
                "operator+=",
                "operator-=",
                "operator*=",
                "operator/=",
                "operator%=",
                "operator&=",
                "operator|=",
                "operator^=",
                "operator<<=",
                "operator>>=",
                "operator<=>",
                "operator<<",
                "operator>>",
            }
            self.assertTrue(expected.issubset(fn_names), f"Missing operators: {expected - fn_names}")

            rc_sl, out_sl, _ = _run_cli(
                ["slice", "native/world_core/src/ops.hpp", "operator<<", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc_sl, 0)
            self.assertIn("os << b.v", json.loads(out_sl)["matches"][0]["text"])

            rc_pe, out_pe, _ = _run_cli(
                ["slice", "native/world_core/src/ops.hpp", "Bits::operator+=", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc_pe, 0)
            self.assertIn("v += x", json.loads(out_pe)["matches"][0]["text"])

    def test_cpp_single_line_nested_signature_and_default_string_brace(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "native/world_core/src/sig_edge.hpp",
                """#pragma once
namespace ns { struct S { int get() const { return 1; } }; }

inline int with_brace_default(const char *s = "hello { world", int n = 1) /* note */ {
    return s[0] ? n : 0;
}
""",
            )
            rc, out, _ = _run_cli(
                ["outline", "native/world_core/src/sig_edge.hpp", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc, 0)
            fns = {f["name"]: f for f in json.loads(out)["functions"]}
            self.assertEqual(fns["get"]["owner_class"], "ns::S")
            self.assertEqual(fns["get"]["signature"], "int get() const")
            self.assertEqual(
                fns["with_brace_default"]["signature"],
                'inline int with_brace_default(const char *s = "hello { world", int n = 1)',
            )

    def test_cpp_case_char_literal_and_digit_separators(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "native/world_core/src/lex_edge.cpp",
                """int switch_and_sep(char c) {
    int million = 1'000'000 + 0xFF'AA + 0b1010'0101;
    double pi = 3.141'592e-1'0;
    switch (c) {
        case'{': return million;
        case'}': return -million;
        default: return pi > 0.0 ? 1 : 0;
    }
}

int after_switch() {
    return 7;
}
""",
            )
            rc, out, _ = _run_cli(
                ["outline", "native/world_core/src/lex_edge.cpp", "--no-cache", "--root", str(root), "--json"]
            )
            self.assertEqual(rc, 0)
            fns = {f["name"]: f for f in json.loads(out)["functions"]}
            self.assertEqual(set(fns.keys()), {"switch_and_sep", "after_switch"})
            self.assertEqual(fns["switch_and_sep"]["line"], 1)
            self.assertEqual(fns["switch_and_sep"]["end_line"], 9)
            self.assertEqual(fns["after_switch"]["line"], 11)
            self.assertEqual(fns["after_switch"]["end_line"], 13)


class SignatureCompactionTest(unittest.TestCase):
    def test_compact_signature_unit_cases(self) -> None:
        # 1. Short signatures (including exact 120-char boundary) are returned unchanged.
        short_sig = "func foo(a: int, b: String) -> Dictionary"
        self.assertEqual(gdi._compact_signature(short_sig), short_sig)
        exact_120 = "func " + ("a" * 100) + "() -> Dictionary"
        exact_120 = exact_120[:120]
        self.assertEqual(len(exact_120), 120)
        self.assertEqual(gdi._compact_signature(exact_120), exact_120)

        # 2. Overlong GDScript signature (>120 chars) preserves ` -> Dictionary` and compacts params with `...`.
        gd_long = (
            "static func call_money_world_cache_sync_and_step("
            "core: RefCounted, db_id: int, slot_refs: Array, "
            "season_idx: int, flags: PackedByteArray = PackedByteArray(), "
            "cache_epoch: int = -1) -> Dictionary"
        )
        self.assertGreater(len(gd_long), 120)
        gd_compact = gdi._compact_signature(gd_long)
        self.assertLessEqual(len(gd_compact), 120)
        self.assertTrue(gd_compact.endswith("...) -> Dictionary"), gd_compact)
        self.assertIn("core: RefCounted", gd_compact)
        self.assertNotIn("cache_epoch", gd_compact)

        # 3. Overlong C++ signature preserves trailing `const` / `noexcept` / `override` qualifiers when <= 28 chars.
        cpp_long = (
            "Dictionary WorldSimCore::compute_long_step("
            "const PackedFloat64Array &purses, const PackedByteArray &alive_mask, "
            "const std::unordered_map<std::string, int32_t> &tok_map, double init_sum) const noexcept override"
        )
        cpp_compact = gdi._compact_signature(cpp_long)
        self.assertLessEqual(len(cpp_compact), 120)
        self.assertTrue(cpp_compact.endswith("...) const noexcept override"), cpp_compact)
        self.assertIn("const PackedFloat64Array &purses", cpp_compact)

        # 4. Overlong non-paren const or overly long return type (>28 chars) falls back cleanly to `…`.
        const_long = "static constexpr uint32_t MASK = " + " | ".join(f"FLAG_{i:02d}" for i in range(20)) + ";"
        const_compact = gdi._compact_signature(const_long)
        self.assertLessEqual(len(const_compact), 120)
        self.assertTrue(const_compact.endswith("…"), const_compact)

        long_ret = "func compute(" + ", ".join(f"p{i}: int" for i in range(20)) + ") -> ExtremelyLongCustomReturnTypeName"
        long_ret_compact = gdi._compact_signature(long_ret)
        self.assertLessEqual(len(long_ret_compact), 120)
        self.assertTrue(long_ret_compact.endswith("…"), long_ret_compact)

    def test_outline_and_def_full_sigs_opt_in_and_json_contract(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write(
                root,
                "src/gameplay/wide_sig.gd",
                (
                    "class_name WideSig\n"
                    "extends RefCounted\n\n"
                    "static func wide_bridge("
                    "a_alpha: int, b_beta: String, c_gamma: Dictionary, d_delta: PackedInt32Array, "
                    "e_epsilon: PackedFloat64Array, f_zeta: PackedStringArray, g_eta: bool = false) -> Dictionary:\n"
                    "\treturn {}\n"
                ),
            )

            # Default outline plain text compacts signature to <=120 chars and preserves `-> Dictionary`.
            rc1, out1, _ = _run_cli(["outline", "src/gameplay/wide_sig.gd", "--funcs-only", "--root", str(root)])
            self.assertEqual(rc1, 0)
            self.assertIn("...) -> Dictionary", out1)
            self.assertNotIn("g_eta: bool", out1)

            # `--full-sigs` restores the full signature in outline plain text.
            rc2, out2, _ = _run_cli(
                ["outline", "src/gameplay/wide_sig.gd", "--funcs-only", "--full-sigs", "--root", str(root)]
            )
            self.assertEqual(rc2, 0)
            self.assertIn("g_eta: bool = false) -> Dictionary", out2)

            # `--json` ALWAYS keeps the full untruncated signature.
            rc3, out3, _ = _run_cli(["outline", "src/gameplay/wide_sig.gd", "--root", str(root), "--json"])
            self.assertEqual(rc3, 0)
            self.assertIn("g_eta: bool = false) -> Dictionary", json.loads(out3)["functions"][0]["signature"])

            # `def` compacts by default, restores full with `--full-sigs`, and keeps full in `--json`.
            rc4, out4, _ = _run_cli(["def", "wide_bridge", "--exact", "--root", str(root)])
            self.assertEqual(rc4, 0)
            self.assertIn("...) -> Dictionary", out4)
            self.assertNotIn("g_eta: bool", out4)

            rc5, out5, _ = _run_cli(["def", "wide_bridge", "--exact", "--full-sigs", "--root", str(root)])
            self.assertEqual(rc5, 0)
            self.assertIn("g_eta: bool = false) -> Dictionary", out5)

            rc6, out6, _ = _run_cli(["def", "wide_bridge", "--exact", "--root", str(root), "--json"])
            self.assertEqual(rc6, 0)
            self.assertIn("g_eta: bool = false) -> Dictionary", json.loads(out6)["matches"][0]["signature"])

    def test_real_repo_signature_compaction_world_money_and_world_sim_core(self) -> None:
        # 1. GDScript wide native bridge file: world_money_fast.gd
        rc_c, out_c, _ = _run_cli(
            ["outline", "src/gameplay/economy/world_money_fast.gd", "--funcs-only", "--root", str(REPO_ROOT)]
        )
        rc_f, out_f, _ = _run_cli(
            [
                "outline",
                "src/gameplay/economy/world_money_fast.gd",
                "--funcs-only",
                "--full-sigs",
                "--root",
                str(REPO_ROOT),
            ]
        )
        rc_j, out_j, _ = _run_cli(
            [
                "outline",
                "src/gameplay/economy/world_money_fast.gd",
                "--funcs-only",
                "--root",
                str(REPO_ROOT),
                "--json",
            ]
        )
        self.assertEqual((rc_c, rc_f, rc_j), (0, 0, 0))
        self.assertLess(len(out_c), len(out_f))
        self.assertIn("...) -> Dictionary", out_c)
        # Every function line's signature portion in compacted outline must be <= 120 chars.
        for line in out_c.splitlines():
            if line.startswith("  L"):
                sig_part = line.split("  ", 2)[-1].strip()
                self.assertLessEqual(len(sig_part), 120, f"Overlong compacted sig: {sig_part}")
        # JSON still carries the full 1000+ char signature for call_money_world_cache_sync_and_step.
        fns = {f["name"]: f["signature"] for f in json.loads(out_j)["functions"]}
        self.assertGreater(len(fns["call_money_world_cache_sync_and_step"]), 500)
        self.assertIn(fns["call_money_world_cache_sync_and_step"], out_f)

        # 2. Native C++ monolith: world_sim_core.cpp
        rc_cc, out_cc, _ = _run_cli(
            ["outline", "native/world_core/src/world_sim_core.cpp", "--funcs-only", "--root", str(REPO_ROOT)]
        )
        rc_cf, out_cf, _ = _run_cli(
            [
                "outline",
                "native/world_core/src/world_sim_core.cpp",
                "--funcs-only",
                "--full-sigs",
                "--root",
                str(REPO_ROOT),
            ]
        )
        self.assertEqual((rc_cc, rc_cf), (0, 0))
        self.assertLess(len(out_cc), len(out_cf))
        self.assertIn("...", out_cc)


if __name__ == "__main__":
    unittest.main()
