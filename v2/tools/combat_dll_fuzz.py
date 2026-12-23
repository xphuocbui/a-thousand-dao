#!/usr/bin/env python3
"""Wave 0b Lane E: Deterministic fuzz & throughput harness over fight_core_py.dll.

Loads <oracle-root>/bin/windows/fight_core_py.dll via ctypes using the exact ABI
defined in tools/design/combat_sim/_native_bridge.py (fc_run_batch + fc_run_fast +
fc_run_json + fc_probe_*), runs a deterministic batch of packed fighter matchups
(default 1,000), benchmarks throughput (< 2 s target), and saves a compact
exact-trace JSONL seed pack (default 200 fights).

Stdlib only (runs under `python -I`). Sets sys.dont_write_bytecode = True and
FC_NO_AUTOBUILD = 1 so the frozen oracle worktree is never modified.
"""
from __future__ import annotations

import argparse
import ctypes
import json
import os
import random
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
os.environ["FC_NO_AUTOBUILD"] = "1"

FC_API_VERSION = 1
FC_FLAG_LOG = 1
FC_FLAG_TELEMETRY = 2
FC_FLAG_REPLAY = 4


class FcSideSummary(ctypes.Structure):
    _fields_ = [
        ("hp", ctypes.c_double),
        ("hp_max", ctypes.c_double),
        ("qi", ctypes.c_double),
        ("qi_max", ctypes.c_double),
        ("qi_base", ctypes.c_double),
        ("dealt", ctypes.c_double),
        ("spent", ctypes.c_double),
        ("fat", ctypes.c_double),
        ("healed", ctypes.c_double),
        ("ward_paid", ctypes.c_double),
        ("dry_at", ctypes.c_int64),
        ("down", ctypes.c_int32),
        ("fled", ctypes.c_int32),
        ("crossed", ctypes.c_int32),
        ("pb_charges_used", ctypes.c_int32),
        ("pb_blood_hp_paid", ctypes.c_double),
    ]


class FcRunSummary(ctypes.Structure):
    _fields_ = [
        ("winner", ctypes.c_int32),
        ("ending", ctypes.c_int32),
        ("timed_out", ctypes.c_int32),
        ("fled_side", ctypes.c_int32),
        ("deciding_layer", ctypes.c_int32),
        ("t_ms", ctypes.c_int64),
        ("a", FcSideSummary),
        ("b", FcSideSummary),
    ]


class FcBatchStats(ctypes.Structure):
    _fields_ = [
        ("n_fights", ctypes.c_int32),
        ("wins_a", ctypes.c_int32),
        ("wins_b", ctypes.c_int32),
        ("draws", ctypes.c_int32),
        ("timeouts", ctypes.c_int32),
        ("flights", ctypes.c_int32),
        ("sum_t_sec", ctypes.c_double),
        ("sum_hp_left_share_a", ctypes.c_double),
        ("sum_fat_a", ctypes.c_double),
    ]


def _dll_path(oracle_root: Path) -> Path:
    if sys.platform == "win32":
        return oracle_root / "bin" / "windows" / "fight_core_py.dll"
    if sys.platform == "darwin":
        return oracle_root / "bin" / "macos" / "libfight_core_py.dylib"
    return oracle_root / "bin" / "linux" / "libfight_core_py.so"


def _bind_lib(path: Path) -> ctypes.CDLL:
    if not path.is_file():
        raise FileNotFoundError(f"Missing fight_core_py library: {path}")
    lib = ctypes.CDLL(str(path))
    lib.fc_api_version.argtypes = []
    lib.fc_api_version.restype = ctypes.c_int32
    lib.fc_free_str.argtypes = [ctypes.c_void_p]
    lib.fc_free_str.restype = None
    lib.fc_pack_constants_json.argtypes = [ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
    lib.fc_pack_constants_json.restype = ctypes.c_void_p
    lib.fc_free_constants.argtypes = [ctypes.c_void_p]
    lib.fc_free_constants.restype = None
    lib.fc_pack_profile_json.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
    lib.fc_pack_profile_json.restype = ctypes.c_void_p
    lib.fc_free_profile.argtypes = [ctypes.c_void_p]
    lib.fc_free_profile.restype = None
    lib.fc_run_fast.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
        ctypes.c_int64, ctypes.c_int32, ctypes.c_char_p,
        ctypes.POINTER(FcRunSummary), ctypes.POINTER(ctypes.c_void_p),
    ]
    lib.fc_run_fast.restype = ctypes.c_int32
    lib.fc_run_batch.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
        ctypes.c_int64, ctypes.c_int32, ctypes.c_int32, ctypes.c_int32, ctypes.c_char_p,
        ctypes.POINTER(FcBatchStats), ctypes.POINTER(ctypes.c_void_p),
    ]
    lib.fc_run_batch.restype = ctypes.c_int32
    lib.fc_run_json.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
        ctypes.c_int64, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32,
        ctypes.POINTER(ctypes.c_void_p),
    ]
    lib.fc_run_json.restype = ctypes.c_void_p
    lib.fc_probe_create.argtypes = [
        ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
        ctypes.c_int64, ctypes.c_int32, ctypes.c_char_p, ctypes.c_int32,
        ctypes.POINTER(ctypes.c_void_p),
    ]
    lib.fc_probe_create.restype = ctypes.c_void_p
    lib.fc_probe_call.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
    lib.fc_probe_call.restype = ctypes.c_void_p
    lib.fc_probe_free.argtypes = [ctypes.c_void_p]
    lib.fc_probe_free.restype = None

    ver = lib.fc_api_version()
    if ver != FC_API_VERSION:
        raise RuntimeError(f"ABI mismatch: expected {FC_API_VERSION}, got {ver}")
    return lib


def _consume(lib: ctypes.CDLL, ptr: int | None) -> str | None:
    if not ptr:
        return None
    try:
        return ctypes.string_at(ptr).decode("utf-8")
    finally:
        lib.fc_free_str(ptr)


def _probe_call(lib: ctypes.CDLL, h: int, cmd: dict) -> dict | int | bool | None:
    err_ptr = ctypes.c_void_p()
    raw = json.dumps(cmd, separators=(",", ":")).encode("utf-8")
    res_ptr = lib.fc_probe_call(h, raw, ctypes.byref(err_ptr))
    if not res_ptr:
        msg = _consume(lib, err_ptr.value) or f"fc_probe_call failed for {cmd}"
        raise RuntimeError(msg)
    text = _consume(lib, res_ptr)
    if text is None:
        return None
    obj = json.loads(text)
    if isinstance(obj, dict) and "ok" in obj and "result" in obj:
        if not obj["ok"]:
            raise RuntimeError(f"fc_probe_call error for {cmd}: {obj}")
        return obj["result"]
    return obj


def _make_fighter_build(E, rng: random.Random, label: str, idx: int) -> dict:
    elements = ["", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark"]
    dtypes = ["phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light"]
    ward_models = ["drain", "per_hit", "reserved", "cast"]
    statuses_pool = [
        "bleed", "corpse_rot", "ghost_fire", "drowned", "eroded", "sundered",
        "exposed", "leaking_ward", "heavy_breath", "stagnation", "withering",
        "slackened_soul", "slowed_time", "silence", "sleep", "drunk", "blinded",
    ]
    realm = rng.randint(0, 4)
    n_arts = rng.randint(2, 4)
    arts = []
    for ai in range(n_arts):
        el = rng.choice(elements)
        dt = rng.choice(dtypes[:6]) if el == "" else rng.choice(["elem", "phys", "fire", "cold", "lightning"])
        art_st = []
        if rng.random() < 0.45:
            art_st.append({"id": rng.choice(statuses_pool), "stacks": rng.randint(1, 2), "dur": round(rng.uniform(3.0, 8.0), 1)})
        conv = {}
        if dt == "phys" and rng.random() < 0.25:
            conv = {"to": rng.choice(["fire", "cold", "lightning", "force", "chaos", "light"]), "share": rng.choice([0.14, 0.15, 0.25, 0.4])}
        split = [0.5, 0.5] if rng.random() < 0.18 else ([0.5, 0.25, 0.25] if rng.random() < 0.10 else [])
        buff = (rng.randint(1, 2), round(rng.uniform(4.0, 10.0), 1)) if (el and rng.random() < 0.35) else ()
        debuff = (rng.randint(1, 2), round(rng.uniform(4.0, 8.0), 1)) if (el and rng.random() < 0.35) else ()
        art = E.Art(
            name=f"{label}_a{ai}",
            c=round(rng.uniform(0.8, 3.0), 3),
            cost=round(rng.uniform(0.02, 0.10), 3),
            cd=round(rng.uniform(1.0, 5.5), 3),
            element=el,
            dtype=dt,
            buff=buff,
            debuff=debuff,
            heal=round(rng.uniform(0.0, 0.8), 2) if rng.random() < 0.2 else 0.0,
            qi_restore=round(rng.uniform(0.0, 0.2), 2) if rng.random() < 0.15 else 0.0,
            cleanse=1 if rng.random() < 0.15 else 0,
            statuses=art_st,
            split=split,
            soul_part=round(rng.uniform(0.0, 0.25), 2) if rng.random() < 0.18 else 0.0,
            bypass=round(rng.uniform(0.0, 0.5), 2) if rng.random() < 0.2 else 0.0,
            convert=conv,
            charges=rng.choice([1, 1, 1, 2]),
            tags=(el, "hit") if el else ("hit",),
        )
        arts.append(art)

    shields = []
    if rng.random() < 0.55:
        shields.append(E.Shield(
            size=round(rng.uniform(0.10, 0.35), 3),
            standing=rng.random() < 0.75,
            pieces=rng.choice([1, 2]),
            floor=round(rng.uniform(0.0, 0.15), 2) if rng.random() < 0.25 else 0.0,
        ))

    wards = []
    if rng.random() < 0.45:
        wm = rng.choice(ward_models)
        pay_key = rng.choice(["all", "phys", "fire", "cold", "lightning", "force"])
        w = {"model": wm, "payload": {pay_key: round(rng.uniform(5.0, 25.0), 1)}}
        if wm == "drain":
            w["drain"] = round(rng.uniform(0.3, 0.9), 2)
        elif wm == "per_hit":
            w["cost"] = round(rng.uniform(0.02, 0.08), 3)
            w["block"] = round(rng.uniform(8.0, 25.0), 1)
        elif wm == "reserved":
            w["block"] = round(rng.uniform(10.0, 30.0), 1)
            w["cost"] = round(rng.uniform(0.05, 0.15), 3)
        else:
            w["shield"] = round(rng.uniform(0.1, 0.25), 3)
            w["cost"] = round(rng.uniform(0.04, 0.1), 3)
            w["cooldown"] = round(rng.uniform(4.0, 8.0), 1)
            w["up"] = round(rng.uniform(2.0, 4.0), 1)
        wards.append(w)

    states = []
    if rng.random() < 0.35:
        states.append({
            "id": f"stance_{idx % 4}",
            "mods": rng.choice([
                {"dmg_more": 0.12, "dampen_taken": 0.05},
                {"art_speed": 10.0, "cost_red": 0.08},
                {"crit": 8.0, "evade": 6.0},
                {"ward_pct": 12.0, "hregen": 0.002},
            ]),
            "suppress": [],
            "start": True,
        })

    effects = []
    if rng.random() < 0.30:
        effects.append(rng.choice([
            {"id": "fuzz_refuse", "on": "down", "do": [{"refuse_down": {"share": 0.15}}]},
            {"id": "fuzz_gain_qi", "on": "hit_landed", "limit": {"cooldown": 2.0}, "do": [{"gain_qi": {"share": 0.03}}]},
            {"id": "fuzz_heal", "on": "pulse", "limit": {"cooldown": 4.0}, "do": [{"heal": {"c": 0.25}}]},
            {"id": "fuzz_cleanse", "on": "was_hit", "limit": {"cooldown": 5.0}, "do": [{"cleanse": 1}]},
        ]))

    res_dt = rng.choice(["phys", "fire", "cold", "lightning", "force", "chaos", "soul", "light"])
    resist = {res_dt: round(rng.uniform(-30.0, 80.0), 1)} if rng.random() < 0.6 else {}
    pur_el = rng.choice(elements[1:])
    purity = {pur_el: round(rng.uniform(0.0, 0.8), 2)} if rng.random() < 0.5 else {}

    b = E.Build(
        name=label,
        realm=realm,
        M=round(rng.uniform(2.0, 5.0), 3),
        crit=round(rng.uniform(0.0, 0.35), 3),
        crit_mult=round(rng.uniform(1.5, 2.2), 2),
        evade=round(rng.uniform(0.0, 0.25), 3),
        acc=round(rng.uniform(0.0, 0.25), 3),
        n_body=round(rng.uniform(0.8, 1.8), 3),
        n_qi=round(rng.uniform(0.8, 1.8), 3),
        ward_pts=round(rng.uniform(0.0, 600.0), 1),
        drain=round(rng.uniform(0.0, 1.0), 3),
        block=round(rng.uniform(0.0, 30.0), 1),
        regen_bonus=round(rng.uniform(0.0, 0.08), 3),
        hregen=round(rng.uniform(0.0, 0.006), 4),
        cost_red=round(rng.uniform(0.0, 0.30), 3),
        healing=round(rng.uniform(0.0, 0.25), 3),
        body_pts=round(rng.uniform(0.0, 250.0), 1),
        body_block=round(rng.uniform(0.0, 20.0), 1),
        body_shield=round(rng.uniform(0.0, 180.0), 1),
        divine_sense=round(rng.uniform(0.5, 3.0), 2),
        soul_res=round(rng.uniform(0.0, 40.0), 1),
        tam_ma=round(rng.uniform(0.0, 30.0), 1),
        resist=resist,
        shields=shields,
        arts=arts,
        purity=purity,
        effects=effects,
        states=states,
        wards=wards,
        refusals=1 if rng.random() < 0.7 else 0,
    )
    E.validate(b)
    return b


def main() -> int:
    ap = argparse.ArgumentParser(description="Fuzz & benchmark fight_core_py.dll.")
    ap.add_argument("--oracle-root", default="../my-game-oracle", help="Path to frozen my-game-oracle worktree")
    ap.add_argument("--count", type=int, default=1000, help="Total matchups to execute")
    ap.add_argument("--save", type=int, default=200, help="Number of exact-trace matchups to save as JSONL")
    ap.add_argument("--seed", type=int, default=20261223, help="Master PRNG seed")
    ap.add_argument(
        "--out",
        default="v2/tests/sim-oracle-tests/fixtures/combat_dll_fuzz_200.jsonl",
        help="Output JSONL path",
    )
    args = ap.parse_args()

    oracle_root = Path(args.oracle_root).resolve()
    sim_dir = oracle_root / "tools" / "design" / "combat_sim"
    if not sim_dir.is_dir():
        print(f"ERROR: combat_sim dir not found at {sim_dir}", file=sys.stderr)
        return 1
    sys.path.insert(0, str(sim_dir))
    import engine as E  # noqa: E402
    import _native_pack as pack  # noqa: E402

    dll_file = _dll_path(oracle_root)
    lib = _bind_lib(dll_file)

    k_dict = pack.constants_to_dict(E)
    k_json = json.dumps(k_dict, separators=(",", ":")).encode("utf-8")
    err_ptr = ctypes.c_void_p()
    k_handle = lib.fc_pack_constants_json(k_json, ctypes.byref(err_ptr))
    if not k_handle:
        raise RuntimeError(_consume(lib, err_ptr.value) or "fc_pack_constants_json failed")

    rng = random.Random(args.seed)
    matchups = []
    try:
        # Pre-generate and pack all fighter profiles before timing execution
        t_pack0 = time.perf_counter()
        for i in range(args.count):
            ba = _make_fighter_build(E, rng, f"fa_{i}", i * 2)
            bb = _make_fighter_build(E, rng, f"fb_{i}", i * 2 + 1)
            pa_dict = pack.profile_to_dict(ba, E)
            pb_dict = pack.profile_to_dict(bb, E)
            pa_json = json.dumps(pa_dict, separators=(",", ":")).encode("utf-8")
            pb_json = json.dumps(pb_dict, separators=(",", ":")).encode("utf-8")
            pa_h = lib.fc_pack_profile_json(k_handle, pa_json, ctypes.byref(err_ptr))
            if not pa_h:
                raise RuntimeError(f"pack A[{i}]: {_consume(lib, err_ptr.value)}")
            pb_h = lib.fc_pack_profile_json(k_handle, pb_json, ctypes.byref(err_ptr))
            if not pb_h:
                lib.fc_free_profile(pa_h)
                raise RuntimeError(f"pack B[{i}]: {_consume(lib, err_ptr.value)}")
            f_seed = rng.randint(1, 2_000_000_000)
            fixed_order = 1 if (i % 5 == 0) else 0
            setup = {"no_heal": (i % 7 == 0), "tags": ["tribulation"] if (i % 11 == 0) else [], "start_health_share": 1.0, "start_qi_share": 1.0}
            setup_bytes = json.dumps(setup, separators=(",", ":")).encode("utf-8")
            matchups.append((i, f_seed, fixed_order, setup, setup_bytes, pa_h, pb_h, pa_dict if i < args.save else None, pb_dict if i < args.save else None))
        pack_ms = (time.perf_counter() - t_pack0) * 1000.0

        # Benchmark all count fights via fc_run_fast
        summary = FcRunSummary()
        wins = {0: 0, 1: 0, 2: 0}
        timeouts = 0
        flights = 0
        t_run0 = time.perf_counter()
        for (i, f_seed, fixed_order, _setup, setup_bytes, pa_h, pb_h, _pd_a, _pd_b) in matchups:
            rc = lib.fc_run_fast(pa_h, pb_h, k_handle, f_seed, fixed_order, setup_bytes, ctypes.byref(summary), ctypes.byref(err_ptr))
            if rc != 0:
                raise RuntimeError(f"fc_run_fast[{i}]: {_consume(lib, err_ptr.value)}")
            wins[int(summary.winner)] = wins.get(int(summary.winner), 0) + 1
            if summary.timed_out:
                timeouts += 1
            if summary.ending == 2:
                flights += 1
        run_ms = (time.perf_counter() - t_run0) * 1000.0

        # Exercise fc_run_batch over the first matchup pair for args.count seeds (separate batch throughput check)
        batch_stats = FcBatchStats()
        t_batch0 = time.perf_counter()
        rc_b = lib.fc_run_batch(
            matchups[0][5], matchups[0][6], k_handle,
            1000, args.count, 1, 0, matchups[0][4],
            ctypes.byref(batch_stats), ctypes.byref(err_ptr),
        )
        batch_ms = (time.perf_counter() - t_batch0) * 1000.0
        if rc_b != 0:
            raise RuntimeError(f"fc_run_batch failed: {_consume(lib, err_ptr.value)}")

        # Save exact JSONL pack for first args.save fights with fc_run_json + fc_probe_* cross-check
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        saved = 0
        mismatches = 0
        with out_path.open("w", encoding="utf-8", newline="\n") as fh:
            for (i, f_seed, fixed_order, setup, setup_bytes, pa_h, pb_h, pd_a, pd_b) in matchups[: args.save]:
                raw_ptr = lib.fc_run_json(
                    pa_h, pb_h, k_handle, f_seed, fixed_order, setup_bytes,
                    FC_FLAG_TELEMETRY, ctypes.byref(err_ptr),
                )
                if not raw_ptr:
                    raise RuntimeError(f"fc_run_json[{i}]: {_consume(lib, err_ptr.value)}")
                data = json.loads(_consume(lib, raw_ptr))

                probe_h = lib.fc_probe_create(
                    pa_h, pb_h, k_handle, f_seed, fixed_order, setup_bytes,
                    FC_FLAG_TELEMETRY, ctypes.byref(err_ptr),
                )
                if not probe_h:
                    raise RuntimeError(f"fc_probe_create[{i}]: {_consume(lib, err_ptr.value)}")
                try:
                    p_res = _probe_call(lib, probe_h, {"op": "run"})
                    p_t = int(_probe_call(lib, probe_h, {"op": "get_t"}))
                    p_rng = _probe_call(lib, probe_h, {"op": "get_rng_state"})
                    p_ma = _probe_call(lib, probe_h, {"op": "get_meters", "side": 0})
                    p_mb = _probe_call(lib, probe_h, {"op": "get_meters", "side": 1})
                finally:
                    lib.fc_probe_free(probe_h)

                if (
                    int(p_res["winner"]) != int(data["winner"])
                    or int(p_res["ending"]) != int(data["ending"])
                    or int(p_res["t_ms"]) != int(data["t_ms"])
                    or int(p_t) != int(data["t_ms"])
                    or int(p_res["deciding_layer"]) != int(data["deciding_layer"])
                ):
                    mismatches += 1

                rec = {
                    "index": i,
                    "seed": f_seed,
                    "order": "fixed" if fixed_order else "random",
                    "setup": setup,
                    "a": pd_a,
                    "b": pd_b,
                    "winner": int(data["winner"]),
                    "ending": int(data["ending"]),
                    "timed_out": bool(data["timed_out"]),
                    "fled_side": data["fled_side"],
                    "t_ms": int(data["t_ms"]),
                    "deciding_layer": int(data["deciding_layer"]),
                    "a_end": data["a_end"],
                    "b_end": data["b_end"],
                    "probe": {
                        "t_ms": p_t,
                        "winner": int(p_res["winner"]),
                        "ending": int(p_res["ending"]),
                        "deciding_layer": int(p_res["deciding_layer"]),
                        "rng_draws": int(p_rng.get("draws", 0)),
                        "rng_state_end": str(p_rng.get("state", "")),
                        "meters_a": p_ma,
                        "meters_b": p_mb,
                    },
                }
                fh.write(json.dumps(rec, separators=(",", ":"), sort_keys=True) + "\n")
                saved += 1

        file_bytes = out_path.stat().st_size
        print(
            f"combat_dll_fuzz: OK | dll={dll_file} | count={args.count} | pack_ms={pack_ms:.2f} "
            f"| fast_1000_ms={run_ms:.2f} ({args.count / max(run_ms / 1000.0, 1e-9):.0f} fights/s) "
            f"| batch_ms={batch_ms:.2f} (batch wins_a={batch_stats.wins_a} wins_b={batch_stats.wins_b} draws={batch_stats.draws} to={batch_stats.timeouts} fl={batch_stats.flights})"
        )
        print(
            f"  outcomes: wins_a={wins[0]} wins_b={wins[1]} draws={wins[2]} timeouts={timeouts} flights={flights} "
            f"| probe_mismatches={mismatches}"
        )
        print(f"  saved: {out_path} ({saved} JSONL lines, {file_bytes:,} bytes)")
        if mismatches > 0:
            print(f"ERROR: {mismatches} fc_probe vs fc_run_json mismatches!", file=sys.stderr)
            return 1
        return 0
    finally:
        for row in matchups:
            lib.fc_free_profile(row[5])
            lib.fc_free_profile(row[6])
        lib.fc_free_constants(k_handle)


if __name__ == "__main__":
    raise SystemExit(main())
