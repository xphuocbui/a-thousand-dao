#!/usr/bin/env python3
"""Pure Python ctypes unit tests for the FightCore C ABI (fight_core_py.dll / libfight_core_py.so).

Exercises `fc_api_version`, `fc_pack_constants_json`, `fc_pack_profile_json`,
`fc_run_fast`, `fc_run_batch`, and `fc_run_json` via `tools/design/combat_sim/_native_bridge.py`:

  1. Exact parity between `fc_run_fast` and `fc_run_json` (including `FC_FLAG_TELEMETRY` & `FC_FLAG_LOG`).
  2. `fc_run_batch` with `alternate_sides = 1` (and `0`, plus timeout batches) matching an explicit
     manual alternating-side `fc_run_fast` loop on every `FcBatchStats` field.
  3. Edge & adversarial calls: `count = 0`, `count = -1`, null handles/output pointers, and malformed
     `setup_json` / constants / profile JSON returning clean error codes without crashes.

Run:
    $env:FC_NO_AUTOBUILD="1"; python -I -W default -m unittest discover -s tests/unit/tools -p "test_fight_c_api.py" -v
"""

from __future__ import annotations

import ctypes
import json
import os
import sys
import unittest
from pathlib import Path

os.environ.setdefault("FC_NO_AUTOBUILD", "1")
REPO_ROOT = Path(__file__).resolve().parents[3]
SIM_DIR = REPO_ROOT / "tools" / "design" / "combat_sim"
if str(SIM_DIR) not in sys.path:
    sys.path.insert(0, str(SIM_DIR))

import _native_bridge as nb  # noqa: E402
import engine as E  # noqa: E402


def _make_attacker_build() -> E.Build:
    return E.Build(
        name="capi_fire_sword",
        realm=1,
        M=3.45,
        crit=0.22,
        crit_mult=1.75,
        n_body=1.12,
        n_qi=1.08,
        ward_pts=460.0,
        arts=[
            E.Art(
                name="ember_slash",
                c=1.15,
                cost=0.06,
                cd=2.2,
                element="fire",
                dtype="fire",
                debuff=(1.0, 6.0),
                tags=("sword",),
            ),
            E.Art(
                name="quick_thrust",
                c=0.72,
                cost=0.03,
                cd=1.6,
                element="metal",
                dtype="phys",
                tags=("sword",),
            ),
        ],
        effects=[
            {
                "id": "capi_fire_breath",
                "on": "art_fired",
                "do": [{"gain_qi": {"share": 0.02}}],
            }
        ],
    )


def _make_defender_build() -> E.Build:
    return E.Build(
        name="capi_frost_ward",
        realm=1,
        M=3.35,
        crit=0.14,
        crit_mult=1.65,
        n_body=1.18,
        n_qi=1.14,
        ward_pts=520.0,
        shields=[E.Shield(size=0.15, standing=True)],
        arts=[
            E.Art(
                name="frost_lance",
                c=1.05,
                cost=0.055,
                cd=2.4,
                element="ice",
                dtype="cold",
                debuff=(1.0, 5.0),
            ),
            E.Art(
                name="mend_breath",
                c=0.0,
                cost=0.05,
                cd=4.5,
                element="water",
                dtype="elem",
                heal=0.08,
            ),
        ],
        effects=[
            {
                "id": "capi_frost_guard",
                "on": "hit_landed",
                "do": [{"mod": {"dmg_more": 0.05, "for": 2.0}}],
            }
        ],
    )


def _make_pacifist_build(name: str) -> E.Build:
    return E.Build(
        name=name,
        realm=0,
        M=0.01,
        n_body=10.0,
        n_qi=2.0,
        ward_pts=2000.0,
        hregen=0.5,
        arts=[
            E.Art(name="breathe", c=0.0, cost=0.0, cd=1.0, heal=0.9),
        ],
    )


def _make_escape_build(name: str) -> E.Build:
    return E.Build(
        name=name,
        realm=1,
        M=3.2,
        n_body=1.2,
        n_qi=1.1,
        ward_pts=480.0,
        arts=[
            E.Art(name="wind_flee", c=0.0, cost=0.0, cd=1.0, escape=0.95),
        ],
    )


class FightCApiTest(unittest.TestCase):
    lib: ctypes.CDLL
    kh: nb._ConstantsHandle
    b_a: E.Build
    b_b: E.Build
    pa: nb._ProfileHandle
    pb: nb._ProfileHandle
    p_pac_a: nb._ProfileHandle
    p_pac_b: nb._ProfileHandle
    p_esc: nb._ProfileHandle

    @classmethod
    def setUpClass(cls) -> None:
        lib_path = nb._lib_path()
        if not os.path.isfile(lib_path):
            raise unittest.SkipTest(f"fight_core_py shared library absent at {lib_path}")
        cls.lib = nb._load_lib()
        cls.kh = nb._get_constants_handle(E)
        cls.b_a = _make_attacker_build()
        cls.b_b = _make_defender_build()
        cls.pa = nb._get_profile_handle(cls.b_a, cls.kh, E)
        cls.pb = nb._get_profile_handle(cls.b_b, cls.kh, E)
        pac_a = _make_pacifist_build("pacifist_a")
        pac_b = _make_pacifist_build("pacifist_b")
        cls.p_pac_a = nb._get_profile_handle(pac_a, cls.kh, E)
        cls.p_pac_b = nb._get_profile_handle(pac_b, cls.kh, E)
        cls.p_esc = nb._get_profile_handle(_make_escape_build("escaper"), cls.kh, E)

    def _call_fast(
        self,
        pa_ptr: int | None,
        pb_ptr: int | None,
        seed: int,
        fixed_order: int = 0,
        setup_b: bytes | None = None,
    ) -> nb.FcRunSummary:
        out = nb.FcRunSummary()
        err_ptr = ctypes.c_void_p()
        rc = self.lib.fc_run_fast(
            pa_ptr,
            pb_ptr,
            self.kh.ptr,
            seed,
            fixed_order,
            setup_b,
            ctypes.byref(out),
            ctypes.byref(err_ptr),
        )
        err = nb._consume_str(self.lib, err_ptr.value)
        self.assertEqual(rc, 0, f"fc_run_fast failed: {err}")
        self.assertIsNone(err)
        return out

    def _call_json(
        self,
        pa_ptr: int | None,
        pb_ptr: int | None,
        seed: int,
        fixed_order: int = 0,
        setup_b: bytes | None = None,
        flags: int = 0,
    ) -> dict:
        err_ptr = ctypes.c_void_p()
        raw_ptr = self.lib.fc_run_json(
            pa_ptr,
            pb_ptr,
            self.kh.ptr,
            seed,
            fixed_order,
            setup_b,
            flags,
            ctypes.byref(err_ptr),
        )
        err = nb._consume_str(self.lib, err_ptr.value)
        self.assertIsNotNone(raw_ptr, f"fc_run_json returned NULL: {err}")
        self.assertIsNone(err)
        raw = nb._consume_str(self.lib, raw_ptr)
        self.assertIsNotNone(raw)
        return json.loads(raw)

    def test_abi_version_matches_bridge(self) -> None:
        self.assertEqual(self.lib.fc_api_version(), nb.FC_API_VERSION)

    def test_fc_run_fast_matches_fc_run_json_including_telemetry(self) -> None:
        cases = [
            (7, 0, None),
            (19, 1, None),
            (42, 0, b'{"start_health_share":0.75,"start_qi_share":0.8,"no_heal":true}'),
            (108, 1, b'{"tags":["tribulation"]}'),
        ]
        for seed, fixed_order, setup_b in cases:
            with self.subTest(seed=seed, fixed_order=fixed_order, setup=setup_b):
                fast = self._call_fast(self.pa.ptr, self.pb.ptr, seed, fixed_order, setup_b)
                j_plain = self._call_json(self.pa.ptr, self.pb.ptr, seed, fixed_order, setup_b, flags=0)
                j_tel = self._call_json(
                    self.pa.ptr,
                    self.pb.ptr,
                    seed,
                    fixed_order,
                    setup_b,
                    flags=nb.FC_FLAG_TELEMETRY,
                )
                j_both = self._call_json(
                    self.pa.ptr,
                    self.pb.ptr,
                    seed,
                    fixed_order,
                    setup_b,
                    flags=nb.FC_FLAG_LOG | nb.FC_FLAG_TELEMETRY,
                )

                # Plain JSON has no telemetry or plog; telemetry flag emits them without altering results.
                self.assertNotIn("effect_counts", j_plain)
                self.assertNotIn("plog", j_plain)
                self.assertIn("clipped", j_tel)
                self.assertIn("engine_counts", j_tel)
                self.assertIn("effect_counts", j_tel)
                self.assertIn("effect_counts", j_tel["a_end"])
                self.assertGreater(
                    sum(j_tel["effect_counts"]["A"].values()) + sum(j_tel["effect_counts"]["B"].values()),
                    0,
                    "FC_FLAG_TELEMETRY must record live effect_counts",
                )
                self.assertIn("plog", j_both)
                self.assertGreater(len(j_both["plog"]), 0)

                for label, jd in (("plain", j_plain), ("telemetry", j_tel), ("log+telemetry", j_both)):
                    self.assertEqual(fast.winner, jd["winner"], label)
                    self.assertEqual(fast.ending, jd["ending"], label)
                    self.assertEqual(bool(fast.timed_out), bool(jd["timed_out"]), label)
                    self.assertEqual(nb._fled_from_code(fast.fled_side), jd["fled_side"], label)
                    self.assertEqual(fast.deciding_layer, jd["deciding_layer"], label)
                    self.assertEqual(fast.t_ms, jd["t_ms"], label)
                    self.assertEqual(nb._win_from_summary(fast), jd["win"], label)

                    for side_s, side_j in ((fast.a, jd["a_end"]), (fast.b, jd["b_end"])):
                        self.assertAlmostEqual(side_s.hp, side_j["hp"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.hp_max, side_j["hp_max"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.qi, side_j["qi"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.qi_max, side_j["qi_max"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.qi_base, side_j["qi_base"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.dealt, side_j["dealt"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.spent, side_j["spent"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.fat, side_j["fat"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.healed, side_j["healed"], places=12, msg=label)
                        self.assertAlmostEqual(side_s.ward_paid, side_j["ward_paid"], places=12, msg=label)
                        self.assertEqual(side_s.dry_at, side_j["dry_at_ms"], label)
                        self.assertEqual(bool(side_s.down), bool(side_j["down"]), label)
                        self.assertEqual(bool(side_s.fled), bool(side_j["fled"]), label)
                        self.assertEqual(bool(side_s.crossed), bool(side_j["crossed"]), label)
                        self.assertEqual(side_s.pb_charges_used, side_j["pb_charges_used"], label)
                        self.assertAlmostEqual(
                            side_s.pb_blood_hp_paid, side_j["pb_blood_hp_paid"], places=12, msg=label
                        )

        # High-level bridge wrappers must also agree with each other.
        hi_fast = nb.fight_fast(self.b_a, self.b_b, seed=7, order="random")
        hi_json = nb.native_fight(self.b_a, self.b_b, seed=7, order="random", telemetry=True, log=False)
        self.assertEqual(hi_fast["win"], hi_json["win"])
        self.assertEqual(hi_fast["t_ms"], hi_json["t_ms"])
        self.assertAlmostEqual(hi_fast["A"].hp, hi_json["A"].hp, places=12)
        self.assertAlmostEqual(hi_fast["B"].hp, hi_json["B"].hp, places=12)
        self.assertIn("effect_counts", hi_json)

    def _assert_batch_matches_manual_fast_loop(
        self,
        pa_ptr: int,
        pb_ptr: int,
        seed0: int,
        count: int,
        alternate_sides: int,
        fixed_order: int = 0,
    ) -> nb.FcBatchStats:
        stats = nb.FcBatchStats()
        err_ptr = ctypes.c_void_p()
        rc = self.lib.fc_run_batch(
            pa_ptr,
            pb_ptr,
            self.kh.ptr,
            seed0,
            count,
            alternate_sides,
            fixed_order,
            None,
            ctypes.byref(stats),
            ctypes.byref(err_ptr),
        )
        err = nb._consume_str(self.lib, err_ptr.value)
        self.assertEqual(rc, 0, f"fc_run_batch failed: {err}")
        self.assertIsNone(err)

        exp_wins_a = 0
        exp_wins_b = 0
        exp_draws = 0
        exp_timeouts = 0
        exp_flights = 0
        exp_sum_t_sec = 0.0
        exp_sum_hp_share_a = 0.0
        exp_sum_fat_a = 0.0

        for i in range(count):
            swapped = (alternate_sides != 0) and ((i & 1) != 0)
            s = self._call_fast(
                pb_ptr if swapped else pa_ptr,
                pa_ptr if swapped else pb_ptr,
                seed0 + i,
                fixed_order=fixed_order,
            )
            if s.ending == 2:
                exp_flights += 1
            elif s.timed_out:
                exp_timeouts += 1
            elif s.winner == 0:
                if swapped:
                    exp_wins_b += 1
                else:
                    exp_wins_a += 1
            elif s.winner == 1:
                if swapped:
                    exp_wins_a += 1
                else:
                    exp_wins_b += 1
            else:
                exp_draws += 1
            exp_sum_t_sec += s.t_ms / 1000.0
            sa = s.b if swapped else s.a
            if sa.hp_max > 0.0:
                exp_sum_hp_share_a += max(0.0, sa.hp) / sa.hp_max
            exp_sum_fat_a += sa.fat

        self.assertEqual(stats.n_fights, count)
        self.assertEqual(stats.wins_a, exp_wins_a)
        self.assertEqual(stats.wins_b, exp_wins_b)
        self.assertEqual(stats.draws, exp_draws)
        self.assertEqual(stats.timeouts, exp_timeouts)
        self.assertEqual(stats.flights, exp_flights)
        self.assertEqual(
            stats.wins_a + stats.wins_b + stats.draws + stats.timeouts + stats.flights,
            count,
        )
        self.assertAlmostEqual(stats.sum_t_sec, exp_sum_t_sec, places=12)
        self.assertAlmostEqual(stats.sum_hp_left_share_a, exp_sum_hp_share_a, places=12)
        self.assertAlmostEqual(stats.sum_fat_a, exp_sum_fat_a, places=12)
        return stats

    def test_fc_run_batch_alternate_sides_matches_manual_fast_loop(self) -> None:
        st_alt = self._assert_batch_matches_manual_fast_loop(
            self.pa.ptr, self.pb.ptr, seed0=500, count=24, alternate_sides=1, fixed_order=0
        )
        self.assertGreater(st_alt.sum_t_sec, 0.0)
        self.assertGreater(st_alt.wins_a + st_alt.wins_b, 0)

        # Also verify non-alternating fixed-order batch and bridge run_batch() wrapper parity.
        st_fixed = self._assert_batch_matches_manual_fast_loop(
            self.pa.ptr, self.pb.ptr, seed0=900, count=8, alternate_sides=0, fixed_order=1
        )
        hi_batch = nb.run_batch(self.b_a, self.b_b, seed0=900, count=8, alternate_sides=False, order="fixed")
        self.assertEqual(hi_batch["n_fights"], st_fixed.n_fights)
        self.assertEqual(hi_batch["wins_a"], st_fixed.wins_a)
        self.assertEqual(hi_batch["wins_b"], st_fixed.wins_b)
        self.assertAlmostEqual(hi_batch["sum_hp_left_share_a"], st_fixed.sum_hp_left_share_a, places=12)
        self.assertAlmostEqual(hi_batch["sum_fat_a"], st_fixed.sum_fat_a, places=12)

        # Symmetric pacifist matchup hits simultaneous fatigue draws under alternate_sides=1.
        st_draw = self._assert_batch_matches_manual_fast_loop(
            self.p_pac_a.ptr, self.p_pac_b.ptr, seed0=10, count=4, alternate_sides=1, fixed_order=0
        )
        self.assertEqual(st_draw.draws, 4)
        self.assertGreater(st_draw.sum_fat_a, 0.0)

        # Escape matchup verifies flights accounting under alternate_sides=1.
        st_flight = self._assert_batch_matches_manual_fast_loop(
            self.p_esc.ptr, self.pb.ptr, seed0=70, count=6, alternate_sides=1, fixed_order=0
        )
        self.assertGreater(st_flight.flights, 0)

    def test_edge_and_adversarial_calls_return_clean_errors(self) -> None:
        # 1. count = 0 zeroes FcBatchStats cleanly and returns 0.
        st_zero = nb.FcBatchStats(
            n_fights=77,
            wins_a=11,
            wins_b=22,
            draws=3,
            timeouts=4,
            flights=5,
            sum_t_sec=99.5,
            sum_hp_left_share_a=12.5,
            sum_fat_a=8.25,
        )
        err_ptr = ctypes.c_void_p()
        rc0 = self.lib.fc_run_batch(
            self.pa.ptr,
            self.pb.ptr,
            self.kh.ptr,
            1,
            0,
            1,
            0,
            None,
            ctypes.byref(st_zero),
            ctypes.byref(err_ptr),
        )
        self.assertEqual(rc0, 0)
        self.assertIsNone(nb._consume_str(self.lib, err_ptr.value))
        self.assertEqual(st_zero.n_fights, 0)
        self.assertEqual(st_zero.wins_a, 0)
        self.assertEqual(st_zero.wins_b, 0)
        self.assertEqual(st_zero.draws, 0)
        self.assertEqual(st_zero.timeouts, 0)
        self.assertEqual(st_zero.flights, 0)
        self.assertEqual(st_zero.sum_t_sec, 0.0)
        self.assertEqual(st_zero.sum_hp_left_share_a, 0.0)
        self.assertEqual(st_zero.sum_fat_a, 0.0)

        # 2. count = -1 (and -42) returns -1 with descriptive error.
        for bad_count in (-1, -42):
            st_neg = nb.FcBatchStats()
            ep = ctypes.c_void_p()
            rc_neg = self.lib.fc_run_batch(
                self.pa.ptr,
                self.pb.ptr,
                self.kh.ptr,
                1,
                bad_count,
                1,
                0,
                None,
                ctypes.byref(st_neg),
                ctypes.byref(ep),
            )
            msg = nb._consume_str(self.lib, ep.value)
            self.assertEqual(rc_neg, -1)
            self.assertTrue(msg and "count" in msg, f"unexpected err for count={bad_count}: {msg!r}")

        # 3. Null handles and null output pointers across fc_run_fast, fc_run_batch, fc_run_json.
        dummy_fast = nb.FcRunSummary()
        dummy_batch = nb.FcBatchStats()
        null_fast_cases = [
            (None, self.pb.ptr, self.kh.ptr, ctypes.byref(dummy_fast)),
            (self.pa.ptr, None, self.kh.ptr, ctypes.byref(dummy_fast)),
            (self.pa.ptr, self.pb.ptr, None, ctypes.byref(dummy_fast)),
            (self.pa.ptr, self.pb.ptr, self.kh.ptr, None),
        ]
        for a_p, b_p, k_p, out_p in null_fast_cases:
            ep = ctypes.c_void_p()
            rc = self.lib.fc_run_fast(a_p, b_p, k_p, 1, 0, None, out_p, ctypes.byref(ep))
            msg = nb._consume_str(self.lib, ep.value)
            self.assertEqual(rc, -1)
            self.assertTrue(msg, "fc_run_fast null arg should report error")

        null_batch_cases = [
            (None, self.pb.ptr, self.kh.ptr, ctypes.byref(dummy_batch)),
            (self.pa.ptr, None, self.kh.ptr, ctypes.byref(dummy_batch)),
            (self.pa.ptr, self.pb.ptr, None, ctypes.byref(dummy_batch)),
            (self.pa.ptr, self.pb.ptr, self.kh.ptr, None),
        ]
        for a_p, b_p, k_p, out_p in null_batch_cases:
            ep = ctypes.c_void_p()
            rc = self.lib.fc_run_batch(a_p, b_p, k_p, 1, 1, 0, 0, None, out_p, ctypes.byref(ep))
            msg = nb._consume_str(self.lib, ep.value)
            self.assertEqual(rc, -1)
            self.assertTrue(msg, "fc_run_batch null arg should report error")

        for a_p, b_p, k_p in (
            (None, self.pb.ptr, self.kh.ptr),
            (self.pa.ptr, None, self.kh.ptr),
            (self.pa.ptr, self.pb.ptr, None),
        ):
            ep = ctypes.c_void_p()
            raw_p = self.lib.fc_run_json(a_p, b_p, k_p, 1, 0, None, 0, ctypes.byref(ep))
            msg = nb._consume_str(self.lib, ep.value)
            self.assertIsNone(raw_p)
            self.assertTrue(msg, "fc_run_json null handle should report error")

        # 4. Malformed setup_json fails cleanly across all three entry points.
        for bad_setup in (b"{malformed", b"[1, 2, 3]", b"42", b'"not_an_object"'):
            with self.subTest(bad_setup=bad_setup):
                ep1 = ctypes.c_void_p()
                rc1 = self.lib.fc_run_fast(
                    self.pa.ptr, self.pb.ptr, self.kh.ptr, 1, 0, bad_setup, ctypes.byref(dummy_fast), ctypes.byref(ep1)
                )
                msg1 = nb._consume_str(self.lib, ep1.value)
                self.assertEqual(rc1, -1)
                self.assertTrue(msg1)

                ep2 = ctypes.c_void_p()
                rc2 = self.lib.fc_run_batch(
                    self.pa.ptr,
                    self.pb.ptr,
                    self.kh.ptr,
                    1,
                    2,
                    0,
                    0,
                    bad_setup,
                    ctypes.byref(dummy_batch),
                    ctypes.byref(ep2),
                )
                msg2 = nb._consume_str(self.lib, ep2.value)
                self.assertEqual(rc2, -1)
                self.assertTrue(msg2)

                ep3 = ctypes.c_void_p()
                raw3 = self.lib.fc_run_json(
                    self.pa.ptr, self.pb.ptr, self.kh.ptr, 1, 0, bad_setup, 0, ctypes.byref(ep3)
                )
                msg3 = nb._consume_str(self.lib, ep3.value)
                self.assertIsNone(raw3)
                self.assertTrue(msg3)

        # Valid empty/null setup_json forms succeed cleanly.
        for ok_setup in (b"", b"null", b"{}"):
            out_ok = self._call_fast(self.pa.ptr, self.pb.ptr, 3, 0, ok_setup)
            self.assertGreater(out_ok.t_ms, 0)

        # 5. Malformed constants/profile JSON and safe null free calls.
        for bad_json in (b"{bad", b"[]"):
            ep_k = ctypes.c_void_p()
            self.assertIsNone(self.lib.fc_pack_constants_json(bad_json, ctypes.byref(ep_k)))
            self.assertTrue(nb._consume_str(self.lib, ep_k.value))

            ep_p = ctypes.c_void_p()
            self.assertIsNone(self.lib.fc_pack_profile_json(self.kh.ptr, bad_json, ctypes.byref(ep_p)))
            self.assertTrue(nb._consume_str(self.lib, ep_p.value))

        ep_null_k = ctypes.c_void_p()
        self.assertIsNone(self.lib.fc_pack_profile_json(None, b"{}", ctypes.byref(ep_null_k)))
        self.assertTrue(nb._consume_str(self.lib, ep_null_k.value))

        self.lib.fc_free_str(None)
        self.lib.fc_free_constants(None)
        self.lib.fc_free_profile(None)


if __name__ == "__main__":
    unittest.main()
