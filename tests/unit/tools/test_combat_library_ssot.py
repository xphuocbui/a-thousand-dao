#!/usr/bin/env python3
"""Unit tests for the canonical combat-library SSOT validator (FP-02 / TR-01).

``assets/data/combat_library.json`` is canonical; ``tools/design/combat_sim/export_combat_library.py --check`` validates
it (schema, fight.py constant alignment, referential integrity, fight.py coverage) and the write path refuses. These
tests run ``validate()`` on the committed file (must be clean) and on in-memory mutated copies (each defect must be
caught under the right check). No file is written.

Run: ``python -I tests/unit/tools/test_combat_library_ssot.py -v``
"""

from __future__ import annotations

import copy
import io
import json
import os
import sys
import unittest
from contextlib import redirect_stderr
from pathlib import Path

os.environ.setdefault("FC_NO_AUTOBUILD", "1")
REPO_ROOT = Path(__file__).resolve().parents[3]
SIM_DIR = REPO_ROOT / "tools" / "design" / "combat_sim"
if str(SIM_DIR) not in sys.path:
    sys.path.insert(0, str(SIM_DIR))

import export_combat_library as X  # noqa: E402


class CombatLibrarySsotTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.doc = X._load("combat_library.json")
        cls.named = X._load("items_named.json").get("named", [])
        cls.cong_phap = X._load("items_cong_phap.json")
        cls.effects = X._load("combat_effects.json").get("effects", {})
        cls.ref = json.loads(X.dumps(X.build_all()))

    def _run(self, doc=None, named=None, cong_phap=None, effects=None, ref=None):
        return X.validate(
            self.doc if doc is None else doc,
            self.named if named is None else named,
            self.cong_phap if cong_phap is None else cong_phap,
            self.effects if effects is None else effects,
            self.ref if ref is None else ref,
        )

    def _assert_caught(self, check: str, probs: dict) -> None:
        self.assertTrue(probs.get(check), "expected a %r problem, got %r" % (check, probs))

    def test_committed_library_is_clean(self) -> None:
        probs, _notes = self._run()
        self.assertEqual(probs, {})

    def test_committed_library_counts_are_non_empty(self) -> None:
        for sec in ("arts", "items", "bases", "tech_effects"):
            self.assertGreater(len(self.doc[sec]), 0, sec)

    def test_canonical_is_a_superset_of_fight_py(self) -> None:
        for sec in ("arts", "items", "bases", "tech_effects"):
            self.assertLessEqual(set(self.ref[sec]), set(self.doc[sec]), sec)

    def test_dropped_art_still_in_fight_py_is_a_coverage_failure(self) -> None:
        doc = copy.deepcopy(self.doc)
        aid = sorted(self.ref["arts"])[0]
        for it in doc["items"].values():   # keep refs intact so only coverage trips
            if aid in it["arts"]:
                idx = it["arts"].index(aid)
                it["arts"].pop(idx)
                it["art_tags"].pop(idx)
        del doc["arts"][aid]
        probs, _ = self._run(doc=doc)
        self._assert_caught("coverage", probs)

    def test_constant_drift_is_caught(self) -> None:
        doc = copy.deepcopy(self.doc)
        doc["constants"]["w_ref"] = -1
        probs, _ = self._run(doc=doc)
        self._assert_caught("constants", probs)

    def test_broken_item_art_ref_is_caught(self) -> None:
        doc = copy.deepcopy(self.doc)
        iid = next(i for i, it in doc["items"].items() if it["arts"])
        doc["items"][iid]["arts"][0] = "no-such-art"
        probs, _ = self._run(doc=doc)
        self._assert_caught("refs", probs)

    def test_item_missing_from_items_named_is_caught(self) -> None:
        named = [n for n in self.named if n["id"] != self.named[0]["id"]]
        probs, _ = self._run(named=named)
        self._assert_caught("refs", probs)

    def test_unknown_effect_is_caught(self) -> None:
        doc = copy.deepcopy(self.doc)
        iid = next(i for i, it in doc["items"].items() if it["effects"])
        doc["items"][iid]["effects"][0] = "An Effect Nobody Wrote"
        named = copy.deepcopy(self.named)
        for n in named:
            if n["id"] == iid:
                n["effects"][0] = "An Effect Nobody Wrote"
        probs, _ = self._run(doc=doc, named=named)
        self._assert_caught("refs", probs)

    def test_bad_art_kind_and_element_are_schema_failures(self) -> None:
        doc = copy.deepcopy(self.doc)
        aid = sorted(doc["arts"])[0]
        doc["arts"][aid]["kind"] = "magic"
        doc["arts"][aid]["element"] = "plasma"
        probs, _ = self._run(doc=doc)
        self.assertGreaterEqual(len(probs.get("schema", [])), 2)

    def test_empty_section_is_a_schema_failure(self) -> None:
        doc = copy.deepcopy(self.doc)
        doc["bases"] = {}
        probs, _ = self._run(doc=doc)
        self._assert_caught("schema", probs)

    def test_cong_phap_ability_must_be_a_library_art(self) -> None:
        cp = copy.deepcopy(self.cong_phap)
        t = next(t for t in cp["templates"] if t.get("abilities"))
        t["abilities"][0]["ability_id"] = "no-such-ability"
        probs, _ = self._run(cong_phap=cp)
        self._assert_caught("refs", probs)

    def test_write_path_refuses(self) -> None:
        with redirect_stderr(io.StringIO()):
            self.assertEqual(X.main([]), 2)


if __name__ == "__main__":
    unittest.main()
