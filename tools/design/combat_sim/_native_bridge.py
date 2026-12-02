"""Stdlib ctypes bridge to the Godot-free C++17 combat engine (fight_core_py.dll / libfight_core_py.so).

Provides:
- Auto-build on first load (unless FC_NO_AUTOBUILD=1) if the shared library is missing or stale.
- Constants caching keyed by a fingerprint of (K, BUFF, DEBUFF, STATUS, TICK_TYPE, ELEM_TYPE, U, SUPP, BLOCK_UNIT),
  so in-place mutations (e.g. equalfit.py) automatically repack FcConstants*.
- Profile LRU cache keyed by (constants_fingerprint, profile_json).
- Fast production `fight(...)`, `fight_fast(...)`, and `run_batch(...)` entry points.
- Interactive `NativeFight` and `NativeSide` probe proxies over `FcProbe*` for unit tests and parity export.

Stdlib only (works under `python -I`).
"""
import collections
import ctypes
import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile

import _native_pack as _pack

FC_API_VERSION = 1
FC_FLAG_LOG = 1
FC_FLAG_TELEMETRY = 2
FC_FLAG_REPLAY = 4

_HERE = os.path.dirname(os.path.abspath(__file__))
_ROOT = os.path.normpath(os.path.join(_HERE, "..", "..", ".."))
_NATIVE_DIR = os.path.join(_ROOT, "native", "fight_core")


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


_LIB = None
_CONST_CACHE = {}  # fingerprint -> _ConstantsHandle
_PROFILE_CACHE = collections.OrderedDict()  # (const_fp, prof_json) -> _ProfileHandle
_PROFILE_CACHE_MAX = 256


def _lib_path():
    if sys.platform == "win32":
        return os.path.join(_ROOT, "bin", "windows", "fight_core_py.dll")
    if sys.platform == "darwin":
        return os.path.join(_ROOT, "bin", "macos", "libfight_core_py.dylib")
    return os.path.join(_ROOT, "bin", "linux", "libfight_core_py.so")


def _find_gxx():
    exe = shutil.which("g++")
    if exe:
        return exe
    if sys.platform == "win32":
        candidates = [
            os.path.join(os.path.expanduser("~"), "scoop", "apps", "mingw", "current", "bin", "g++.exe"),
            r"C:\msys64\mingw64\bin\g++.exe",
            r"C:\msys64\ucrt64\bin\g++.exe",
        ]
        for c in candidates:
            if os.path.isfile(c):
                return c
    return None


def _needs_build(path):
    if not os.path.isfile(path):
        return True
    lib_mtime = os.path.getmtime(path)
    patterns = (
        os.path.join(_NATIVE_DIR, "src", "*.hpp"),
        os.path.join(_NATIVE_DIR, "c_api", "*.h"),
        os.path.join(_NATIVE_DIR, "c_api", "*.hpp"),
        os.path.join(_NATIVE_DIR, "c_api", "*.cpp"),
    )
    for pat in patterns:
        for src in glob.glob(pat):
            if os.path.getmtime(src) > lib_mtime:
                return True
    return False


def _autobuild(out_path):
    gxx = _find_gxx()
    if not gxx:
        raise RuntimeError(
            "fight_core_py library missing/stale at %s and g++ not found on PATH or Scoop" % out_path
        )
    out_dir = os.path.dirname(out_path)
    os.makedirs(out_dir, exist_ok=True)
    srcs = [
        os.path.join(_NATIVE_DIR, "c_api", "fight_c_api.cpp"),
        os.path.join(_NATIVE_DIR, "c_api", "fight_c_probe.cpp"),
    ]
    common = [
        "-std=c++17", "-fno-exceptions", "-ffp-contract=off", "-Wall", "-Wextra",
        "-fvisibility=hidden", "-O2", "-DDEBUG_ENABLED", "-DFC_PROBE_ENABLED", "-DFC_BUILDING_DLL",
        "-I" + os.path.join(_NATIVE_DIR, "src"),
        "-I" + os.path.join(_NATIVE_DIR, "c_api"),
    ]
    if sys.platform == "win32":
        plat = []
        link = ["-Wl,--no-undefined", "-static", "-static-libgcc", "-static-libstdc++", "-fvisibility=hidden", "-s", "-shared"]
    else:
        plat = ["-fPIC"]
        link = ["-shared", "-s", "-fvisibility=hidden", "-Wl,--no-undefined"]

    with tempfile.TemporaryDirectory(prefix="fc_py_build_") as tmpdir:
        objs = []
        for s in srcs:
            obj = os.path.join(tmpdir, os.path.basename(s) + ".o")
            subprocess.check_call([gxx, "-c"] + common + plat + [s, "-o", obj])
            objs.append(obj)
        tmp_out = os.path.join(out_dir, ".%s.tmp.%d" % (os.path.basename(out_path), os.getpid()))
        try:
            subprocess.check_call([gxx] + link + ["-o", tmp_out] + objs)
            try:
                os.replace(tmp_out, out_path)
            except PermissionError:
                # Another worker process may already hold the freshly replaced DLL open on Windows.
                if not os.path.isfile(out_path):
                    raise
        finally:
            if os.path.exists(tmp_out):
                try:
                    os.remove(tmp_out)
                except OSError:
                    pass


def _load_lib():
    global _LIB
    if _LIB is not None:
        return _LIB
    path = _lib_path()
    if os.environ.get("FC_NO_AUTOBUILD") != "1" and _needs_build(path):
        _autobuild(path)
    if not os.path.isfile(path):
        raise RuntimeError("Missing native combat library: %s" % path)

    lib = ctypes.CDLL(path)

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
        raise RuntimeError("fight_core_py ABI version mismatch: expected %d, got %d" % (FC_API_VERSION, ver))
    _LIB = lib
    return lib


def _consume_str(lib, ptr):
    if not ptr:
        return None
    try:
        return ctypes.string_at(ptr).decode("utf-8")
    finally:
        lib.fc_free_str(ptr)


def _engine_mod():
    import engine as E
    return E


class _ConstantsHandle:
    __slots__ = ("lib", "ptr", "fp")

    def __init__(self, lib, ptr, fp):
        self.lib = lib
        self.ptr = ptr
        self.fp = fp

    def __del__(self):
        ptr = getattr(self, "ptr", None)
        lib = getattr(self, "lib", None)
        if ptr and lib is not None:
            self.ptr = None
            try:
                lib.fc_free_constants(ptr)
            except Exception:
                pass


class _ProfileHandle:
    __slots__ = ("lib", "ptr", "k_handle")

    def __init__(self, lib, ptr, k_handle):
        self.lib = lib
        self.ptr = ptr
        self.k_handle = k_handle

    def __del__(self):
        ptr = getattr(self, "ptr", None)
        lib = getattr(self, "lib", None)
        if ptr and lib is not None:
            self.ptr = None
            try:
                lib.fc_free_profile(ptr)
            except Exception:
                pass


def _get_constants_handle(E):
    lib = _load_lib()
    fp = _pack.constants_fingerprint(E)
    h = _CONST_CACHE.get(fp)
    if h is not None:
        return h
    k_json = json.dumps(_pack.constants_to_dict(E), separators=(",", ":")).encode("utf-8")
    err_ptr = ctypes.c_void_p()
    ptr = lib.fc_pack_constants_json(k_json, ctypes.byref(err_ptr))
    if not ptr:
        msg = _consume_str(lib, err_ptr.value) or "fc_pack_constants_json failed"
        raise E.EngineError(msg)
    if len(_CONST_CACHE) >= 32:
        _CONST_CACHE.clear()
    h = _ConstantsHandle(lib, ptr, fp)
    _CONST_CACHE[fp] = h
    return h


def _get_profile_handle(b, k_handle, E):
    lib = k_handle.lib
    p_json = json.dumps(_pack.profile_to_dict(b, E), separators=(",", ":"))
    cache_key = (k_handle.fp, p_json)
    cached = _PROFILE_CACHE.get(cache_key)
    if cached is not None:
        _PROFILE_CACHE.move_to_end(cache_key)
        return cached
    err_ptr = ctypes.c_void_p()
    ptr = lib.fc_pack_profile_json(k_handle.ptr, p_json.encode("utf-8"), ctypes.byref(err_ptr))
    if not ptr:
        msg = _consume_str(lib, err_ptr.value) or "fc_pack_profile_json failed"
        raise E.EngineError(msg)
    h = _ProfileHandle(lib, ptr, k_handle)
    _PROFILE_CACHE[cache_key] = h
    if len(_PROFILE_CACHE) > _PROFILE_CACHE_MAX:
        _PROFILE_CACHE.popitem(last=False)
    return h


def _encode_setup(setup, tags, E):
    if not setup and not tags:
        return None
    d = _pack.setup_to_dict(setup=setup, tags=tags, request_tags=E._C.get("REQUEST_TAGS", ["tribulation"]))
    return json.dumps(d, separators=(",", ":")).encode("utf-8")


def _parse_engine_counts(raw_counts):
    """Aggregate native 'step_unlocked|<art>|<step>' / 'empowered|<art>' string keys
    into Python engine.py's tuple keys ('step_unlocked', art_id) / ('empowered', art_id).
    """
    out = {}
    for k, v in (raw_counts or {}).items():
        parts = k.split("|")
        if len(parts) >= 2:
            tk = (parts[0], parts[1])
            out[tk] = out.get(tk, 0) + int(v)
    return out


# Normalize plog numeric types to match Python's engine.py plog conventions (e.g. float 0.0 vs int ms).
def _normalize_plog_row(row):
    if not row:
        return row
    kind = row[0]
    if kind == "pulse":
        # ["pulse", t, side, hp, qi]
        return [kind, int(row[1]), row[2], float(row[3]), float(row[4])]
    if kind == "art":
        # ["art", t, side, art_id, cost, hp, qi]
        return [kind, int(row[1]), row[2], row[3], float(row[4]), float(row[5]), float(row[6])]
    if kind == "hit":
        # ["hit", t, side, hit_kind, art_id, D_in, dealt, dfn.hp, dfn.qi, att.hp, att.qi]
        return [kind, int(row[1]), row[2], row[3], row[4],
                float(row[5]), float(row[6]), float(row[7]), float(row[8]), float(row[9]), float(row[10])]
    if kind == "tick":
        # ["tick", t, src, sid, amount, dealt, hp, qi]
        return [kind, int(row[1]), row[2], row[3], float(row[4]), float(row[5]), float(row[6]), float(row[7])]
    if kind == "qi_tick":
        # ["qi_tick", t, src, sid, tick, hp, qi]
        return [kind, int(row[1]), row[2], row[3], float(row[4]), float(row[5]), float(row[6])]
    if kind == "stacks":
        # ["stacks", t, src, tgt, el, n, until, is_buff]
        n_v = row[5]
        if isinstance(n_v, float) and n_v.is_integer():
            n_v = int(n_v)
        return [kind, int(row[1]), row[2], row[3], row[4], n_v, int(row[6]), int(row[7])]
    if kind == "status":
        # ["status", t, src, tgt, sid, stacks, until]
        st_v = row[5]
        if isinstance(st_v, float) and st_v.is_integer():
            st_v = int(st_v)
        return [kind, int(row[1]), row[2], row[3], row[4], st_v, int(row[6])]
    if kind == "soul":
        # ["soul", t, att, art_id, lh, lq, hp, qi]
        return [kind, int(row[1]), row[2], row[3], float(row[4]), float(row[5]), float(row[6]), float(row[7])]
    if kind == "cleanse":
        # ["cleanse", t, side, removed]
        rem_v = row[3]
        if isinstance(rem_v, float) and rem_v.is_integer():
            rem_v = int(rem_v)
        return [kind, int(row[1]), row[2], rem_v]
    if kind == "bank":
        # ["bank", t, side, eid, n]
        return [kind, int(row[1]), row[2], row[3], float(row[4])]
    if kind == "return":
        # ["return", t, side, amt, got, hp, qi]
        return [kind, int(row[1]), row[2], float(row[3]), float(row[4]), float(row[5]), float(row[6])]
    if kind == "reflect":
        # ["reflect", t, side, amt, got, hp, qi]
        return [kind, int(row[1]), row[2], float(row[3]), float(row[4]), float(row[5]), float(row[6])]
    if kind == "step":
        # ["step", t, side, art_id, step_num]
        return [kind, int(row[1]), row[2], row[3], int(row[4])]
    if kind == "movement":
        # ["movement", t, side, art_id, mv_num]
        return [kind, int(row[1]), row[2], row[3], int(row[4])]
    if kind == "meter":
        # ["meter", t, side, mid, ok_int, val_int]
        return [kind, int(row[1]), row[2], row[3], int(row[4]), int(row[5])]
    if kind == "feed":
        # ["feed", t, side, art_id, from_slot, to_slot, ms_cut]
        return [kind, int(row[1]), row[2], row[3], int(row[4]), int(row[5]), int(row[6])]
    if kind == "tal_ward":
        # ["tal_ward", t, side, art_id, shield_hp, until_ms]
        return [kind, int(row[1]), row[2], row[3], float(row[4]), int(row[5])]
    if kind == "pb_start":
        # ["pb_start", t, side, pb_id, qi_paid, hp_need, windup_until]
        return [kind, int(row[1]), row[2], row[3], float(row[4]), float(row[5]), int(row[6])]
    if kind == "pb_interrupt":
        # ["pb_interrupt", t, side, pb_id, ready_ms]
        return [kind, int(row[1]), row[2], row[3], int(row[4])]
    # effect, cull, down, escape, empower: [kind, t, side, ...]
    out = list(row)
    out[1] = int(out[1])
    return out


class SideEnd:
    """Lightweight immutable-ish end-of-fight side snapshot returned by native_fight()."""

    def __init__(self, b, label, data):
        self.b = b
        self.label = label
        self.hp = float(data["hp"])
        self.hp_max = float(data["hp_max"])
        self.qi = float(data["qi"])
        self.qi_max_val = float(data["qi_max"])
        self.qi_base = float(data["qi_base"])
        self.dealt = float(data["dealt"])
        self.spent = float(data["spent"])
        self.fat = float(data["fat"])
        self.healed = float(data["healed"])
        self.ward_paid = float(data["ward_paid"])
        self.dry_at = None if data.get("dry_at") is None else float(data["dry_at"])
        self.fired = [int(x) for x in data.get("fired", [])]
        self.down = bool(data.get("down", False))
        self.fled = bool(data.get("fled", False))
        self.crossed = bool(data.get("crossed", False))
        self.meters = {str(k): float(v) for k, v in (data.get("meters") or {}).items()}
        self.pb_charges_used = int(data.get("pb_charges_used", 0))
        self.pb_blood_hp_paid = float(data.get("pb_blood_hp_paid", 0.0))
        self.clipped = {str(k): int(v) for k, v in (data.get("clipped") or {}).items()}
        self.engine_counts_raw = {str(k): int(v) for k, v in (data.get("engine_counts") or {}).items()}
        self.engine_counts = _parse_engine_counts(self.engine_counts_raw)
        self.effect_counts = {str(k): int(v) for k, v in (data.get("effect_counts") or {}).items()}

    def qi_max(self):
        return self.qi_max_val

    def end_meters(self):
        return dict(self.meters)

    def __repr__(self):
        return "SideEnd(%s)" % self.label


def _win_from_summary(s):
    if s.ending == 2:
        return "flight"
    if s.timed_out:
        return "time"
    if s.winner == 0:
        return "A"
    if s.winner == 1:
        return "B"
    return "draw"


def _fled_from_code(code):
    return "both" if code == 3 else ("a" if code == 1 else ("b" if code == 2 else "none"))


def _side_end_from_summary(b, label, s):
    return SideEnd(b, label, {
        "hp": s.hp,
        "hp_max": s.hp_max,
        "qi": s.qi,
        "qi_max": s.qi_max,
        "qi_base": s.qi_base,
        "dealt": s.dealt,
        "spent": s.spent,
        "fat": s.fat,
        "healed": s.healed,
        "ward_paid": s.ward_paid,
        "dry_at": None if s.dry_at < 0 else (s.dry_at / 1000.0),
        "fired": [0] * len(b.arts),
        "down": bool(s.down),
        "fled": bool(s.fled),
        "crossed": bool(s.crossed),
        "meters": {},
        "pb_charges_used": int(s.pb_charges_used),
        "pb_blood_hp_paid": float(s.pb_blood_hp_paid),
    })


def fight_fast(b1, b2, seed=1, order="random", setup=None, tags=()):
    """Zero-JSON fast fight entry point using fc_run_fast()."""
    E = _engine_mod()
    for b in (b1, b2):
        E.validate(b)
    if order not in ("random", "fixed"):
        raise E.EngineError("order %r is not random or fixed" % order)
    kh = _get_constants_handle(E)
    pa = _get_profile_handle(b1, kh, E)
    pb = _get_profile_handle(b2, kh, E)
    setup_b = _encode_setup(setup, tags, E)
    out = FcRunSummary()
    err_ptr = ctypes.c_void_p()
    rc = kh.lib.fc_run_fast(
        pa.ptr, pb.ptr, kh.ptr,
        int(seed), 1 if order == "fixed" else 0, setup_b,
        ctypes.byref(out), ctypes.byref(err_ptr),
    )
    if rc != 0:
        msg = _consume_str(kh.lib, err_ptr.value) or "fc_run_fast failed"
        raise E.EngineError(msg)
    return {
        "t": out.t_ms / 1000.0,
        "t_ms": int(out.t_ms),
        "win": _win_from_summary(out),
        "winner": int(out.winner),
        "ending": int(out.ending),
        "timed_out": bool(out.timed_out),
        "fled_side": _fled_from_code(out.fled_side),
        "deciding_layer": int(out.deciding_layer),
        "A": _side_end_from_summary(b1, "A", out.a),
        "B": _side_end_from_summary(b2, "B", out.b),
        "rows": [],
        "plog": None,
    }


def run_batch(b1, b2, seed0=0, count=100, alternate_sides=False, order="random", setup=None, tags=()):
    """Run count fights in C++ via fc_run_batch() and return aggregated stats dict."""
    E = _engine_mod()
    for b in (b1, b2):
        E.validate(b)
    if order not in ("random", "fixed"):
        raise E.EngineError("order %r is not random or fixed" % order)
    kh = _get_constants_handle(E)
    pa = _get_profile_handle(b1, kh, E)
    pb = _get_profile_handle(b2, kh, E)
    setup_b = _encode_setup(setup, tags, E)
    out = FcBatchStats()
    err_ptr = ctypes.c_void_p()
    rc = kh.lib.fc_run_batch(
        pa.ptr, pb.ptr, kh.ptr,
        int(seed0), int(count), 1 if alternate_sides else 0,
        1 if order == "fixed" else 0, setup_b,
        ctypes.byref(out), ctypes.byref(err_ptr),
    )
    if rc != 0:
        msg = _consume_str(kh.lib, err_ptr.value) or "fc_run_batch failed"
        raise E.EngineError(msg)
    return {
        "n_fights": int(out.n_fights),
        "wins_a": int(out.wins_a),
        "wins_b": int(out.wins_b),
        "draws": int(out.draws),
        "timeouts": int(out.timeouts),
        "flights": int(out.flights),
        "sum_t_sec": float(out.sum_t_sec),
        "sum_hp_left_share_a": float(out.sum_hp_left_share_a),
        "sum_fat_a": float(out.sum_fat_a),
    }


def native_fight(b1, b2, seed=1, trace=False, order="random", parity=False,
                 tags=(), setup=None, log=False, telemetry=True, replay=False, fast=False):
    """Production fight entry point backed by C++17 fc_run_json / fc_run_fast."""
    want_log = bool(parity or log)
    if fast and not want_log and not telemetry and not replay:
        return fight_fast(b1, b2, seed=seed, order=order, setup=setup, tags=tags)

    E = _engine_mod()
    for b in (b1, b2):
        E.validate(b)
    if order not in ("random", "fixed"):
        raise E.EngineError("order %r is not random or fixed" % order)

    kh = _get_constants_handle(E)
    pa = _get_profile_handle(b1, kh, E)
    pb = _get_profile_handle(b2, kh, E)
    setup_b = _encode_setup(setup, tags, E)

    flags = 0
    if want_log:
        flags |= FC_FLAG_LOG
    if telemetry:
        flags |= FC_FLAG_TELEMETRY
    if replay:
        flags |= FC_FLAG_REPLAY

    err_ptr = ctypes.c_void_p()
    raw_ptr = kh.lib.fc_run_json(
        pa.ptr, pb.ptr, kh.ptr,
        int(seed), 1 if order == "fixed" else 0, setup_b, int(flags),
        ctypes.byref(err_ptr),
    )
    if not raw_ptr:
        msg = _consume_str(kh.lib, err_ptr.value) or "fc_run_json failed"
        raise E.EngineError(msg)
    raw = _consume_str(kh.lib, raw_ptr)
    data = json.loads(raw)

    a_end = SideEnd(b1, "A", data["a_end"])
    b_end = SideEnd(b2, "B", data["b_end"])
    plog = [_normalize_plog_row(r) for r in data["plog"]] if want_log and "plog" in data else None

    out = {
        "t": float(data["seconds"]),
        "t_ms": int(data["t_ms"]),
        "win": data["win"],
        "winner": int(data["winner"]),
        "ending": int(data["ending"]),
        "timed_out": bool(data["timed_out"]),
        "fled_side": data["fled_side"],
        "deciding_layer": int(data["deciding_layer"]),
        "A": a_end,
        "B": b_end,
        "rows": [],
        "plog": plog,
        "meters_a": {str(k): float(v) for k, v in (data.get("meters_a") or {}).items()},
        "meters_b": {str(k): float(v) for k, v in (data.get("meters_b") or {}).items()},
        "talisman_usages": data.get("talisman_usages", {"A": [], "B": []}),
        "phu_bao_charges_used": data.get("phu_bao_charges_used", {"A": 0, "B": 0}),
        "blood_essence_hp_paid": data.get("blood_essence_hp_paid", {"A": 0.0, "B": 0.0}),
        "talisman_non_fire_reasons": data.get("talisman_non_fire_reasons", {"A": [], "B": []}),
        "life_costs": data.get("life_costs", {"A": 0.0, "B": 0.0}),
        "last_seen_foe_art_id": data.get("last_seen_foe_art_id", {"A": "", "B": ""}),
    }
    if telemetry:
        out["clipped"] = data.get("clipped", {"A": {}, "B": {}})
        out["engine_counts"] = data.get("engine_counts", {"A": {}, "B": {}})
        out["effect_counts"] = data.get("effect_counts", {"A": {}, "B": {}})
    if replay:
        out["replay_log"] = data.get("replay_log", [])
        out["replay_snaps"] = data.get("replay_snaps", [])
    return out


# ------------------------------------------------------------------ interactive probe proxies
class _RngProxy:
    def __init__(self, fight):
        self._f = fight

    def seed(self, s):
        self._f.rng_seed(s)

    def set_rolls(self, rolls, strict=False):
        self._f.rng_set_rolls(rolls, strict=strict)

    def clear_rolls(self):
        self._f.rng_clear_rolls()

    def draws(self):
        return self._f.rng_draws()

    def underrun(self):
        return self._f.rng_underrun()


class _ReadyListProxy:
    def __init__(self, side, op_set, field_name, key_idx):
        self._s = side
        self._op_set = op_set
        self._field = field_name
        self._key_idx = key_idx

    def _vals(self):
        return list(self._s._state()[self._field])

    def __getitem__(self, i):
        return self._vals()[i]

    def __setitem__(self, i, val):
        self._s._f._call({"op": self._op_set, "side": self._s._idx, self._key_idx: int(i), "ms": int(val)})

    def __len__(self):
        return len(self._vals())

    def __iter__(self):
        return iter(self._vals())

    def __eq__(self, other):
        return self._vals() == list(other) if isinstance(other, (list, tuple)) else False

    def __repr__(self):
        return repr(self._vals())


class _WShieldItemProxy:
    def __init__(self, side, idx, data):
        self._s = side
        self._idx = idx
        self._data = data

    def __getitem__(self, k):
        return self._data[k]

    def get(self, k, default=None):
        return self._data.get(k, default)

    def __setitem__(self, k, val):
        if k == "left":
            self._s._f._call({"op": "set_wshield_left", "side": self._s._idx, "idx": self._idx, "value": float(val)})
            self._data["left"] = float(val)
        else:
            raise KeyError("unsupported wshield mutation key: %r" % (k,))

    def __repr__(self):
        return repr(self._data)


class _WShieldsListProxy:
    def __init__(self, side):
        self._s = side

    def _items(self):
        return self._s._state()["wshields"]

    def __len__(self):
        return len(self._items())

    def __getitem__(self, i):
        items = self._items()
        n = len(items)
        idx = i if i >= 0 else n + i
        return _WShieldItemProxy(self._s, idx, items[i])

    def __iter__(self):
        items = self._items()
        for idx, d in enumerate(items):
            yield _WShieldItemProxy(self._s, idx, d)

    def __bool__(self):
        return bool(self._items())

    def __repr__(self):
        return repr(self._items())


class _CountersDictProxy:
    def __init__(self, side):
        self._s = side

    def _map(self):
        return dict(self._s._state()["counters"])

    def __getitem__(self, k):
        return self._map()[k]

    def __setitem__(self, k, val):
        self._s._f._call({"op": "set_counter", "side": self._s._idx, "cid": str(k), "value": float(val)})

    def get(self, k, default=None):
        return self._map().get(k, default)

    def __contains__(self, k):
        return k in self._map()

    def keys(self):
        return self._map().keys()

    def values(self):
        return self._map().values()

    def items(self):
        return self._map().items()

    def __len__(self):
        return len(self._map())

    def __iter__(self):
        return iter(self._map())

    def __eq__(self, other):
        return self._map() == other

    def __repr__(self):
        return repr(self._map())


class _CounterTimesDictProxy:
    def __init__(self, side):
        self._s = side

    def _map(self):
        return {k: list(v) for k, v in self._s._state()["counter_times"].items()}

    def __getitem__(self, k):
        return self._s._f._call({"op": "get_counter_times", "side": self._s._idx, "cid": str(k)})

    def __setitem__(self, k, vals):
        self._s._f._call({
            "op": "set_counter_times", "side": self._s._idx,
            "cid": str(k), "times": [int(x) for x in vals],
        })

    def get(self, k, default=None):
        return self._map().get(k, default)

    def __contains__(self, k):
        return k in self._map()

    def __iter__(self):
        return iter(self._map())

    def __repr__(self):
        return repr(self._map())


class _ProtectDictProxy:
    def __init__(self, side):
        self._s = side

    def _map(self):
        return dict(self._s._state()["protect"])

    def __getitem__(self, el):
        return self._map()[el]

    def __setitem__(self, el, spec):
        cmd = {"op": "set_protect", "side": self._s._idx, "el": str(el), "active": True}
        if isinstance(spec, dict):
            if "for_first" in spec:
                cmd["for_first"] = spec["for_first"]
            if "swap_buff" in spec:
                cmd["swap_buff"] = bool(spec["swap_buff"])
        self._s._f._call(cmd)

    def get(self, el, default=None):
        return self._map().get(el, default)

    def __contains__(self, el):
        return el in self._map()

    def __repr__(self):
        return repr(self._map())


def _batch_to_py(fight, b):
    src = fight.A if b["src_idx"] == 0 else fight.B
    until = None if b["until"] == -1 else int(b["until"])
    length = None if b["length"] == -1 else int(b["length"])
    row = [b["el"], b["n"], until, src, length]
    if b.get("mark"):
        row.append(b["mark"])
    return row


def _batch_from_py(item):
    if isinstance(item, dict):
        d = dict(item)
        if isinstance(d.get("src_idx"), NativeSide):
            d["src_idx"] = d["src_idx"]._idx
        return d
    # Tuple/list [el, n, until?, src?, length?, mark?]
    el = str(item[0])
    n = float(item[1])
    until = None if (len(item) < 3 or item[2] is None) else int(item[2])
    src_idx = None
    if len(item) >= 4 and item[3] is not None:
        s = item[3]
        if isinstance(s, NativeSide):
            src_idx = s._idx
        elif isinstance(s, str):
            src_idx = 0 if s in ("A", "a", "0") else 1
        else:
            src_idx = int(s)
    length = None if (len(item) < 5 or item[4] is None) else int(item[4])
    d = {"el": el, "n": n, "until": until}
    if src_idx is not None:
        d["src_idx"] = src_idx
    if length is not None:
        d["length"] = length
    if len(item) >= 6 and item[5]:
        d["mark"] = str(item[5])
    return d


class _BatchesListProxy:
    def __init__(self, side, is_buff):
        self._s = side
        self._is_buff = is_buff

    def _raw(self):
        op = "get_buffs" if self._is_buff else "get_debuffs"
        return self._s._f._call({"op": op, "side": self._s._idx})

    def _py_list(self):
        return [_batch_to_py(self._s._f, b) for b in self._raw()]

    def append(self, item):
        raw = self._raw()
        raw.append(_batch_from_py(item))
        op = "set_buffs" if self._is_buff else "set_debuffs"
        self._s._f._call({"op": op, "side": self._s._idx, "batches": raw})

    def clear(self):
        op = "clear_buffs" if self._is_buff else "clear_debuffs"
        self._s._f._call({"op": op, "side": self._s._idx})

    def __len__(self):
        return len(self._raw())

    def __bool__(self):
        return len(self._raw()) > 0

    def __getitem__(self, i):
        return self._py_list()[i]

    def __iter__(self):
        return iter(self._py_list())

    def __eq__(self, other):
        if isinstance(other, (list, tuple)):
            return self._py_list() == list(other)
        return False

    def __repr__(self):
        return repr(self._py_list())


class _StatusesDictProxy:
    def __init__(self, side):
        self._s = side

    def _py_dict(self):
        raw = self._s._f._call({"op": "get_statuses", "side": self._s._idx})
        out = {}
        f = self._s._f
        for sid, st in raw.items():
            d = dict(st)
            d["until"] = None if st["until"] == -1 else int(st["until"])
            d["src"] = f.A if st["src_idx"] == 0 else f.B
            out[sid] = d
        return out

    def clear(self):
        self._s._f._call({"op": "clear_statuses", "side": self._s._idx})

    def __setitem__(self, sid, spec):
        cmd = {"op": "set_status", "side": self._s._idx, "id": str(sid)}
        if isinstance(spec, dict):
            if "stacks" in spec:
                cmd["stacks"] = float(spec["stacks"])
            if "until" in spec:
                cmd["until"] = None if spec["until"] is None else int(spec["until"])
            if "src" in spec and spec["src"] is not None:
                s = spec["src"]
                cmd["src_idx"] = s._idx if isinstance(s, NativeSide) else int(s)
            elif "src_idx" in spec:
                cmd["src_idx"] = int(spec["src_idx"])
            for k in ("layer", "crossing", "no_lockout", "fast", "tag"):
                if k in spec:
                    cmd[k] = spec[k]
        self._s._f._call(cmd)

    def __getitem__(self, sid):
        return self._py_dict()[sid]

    def get(self, sid, default=None):
        return self._py_dict().get(sid, default)

    def __contains__(self, sid):
        return sid in self._py_dict()

    def __len__(self):
        return len(self._py_dict())

    def __bool__(self):
        return len(self._py_dict()) > 0

    def __iter__(self):
        return iter(self._py_dict())

    def keys(self):
        return self._py_dict().keys()

    def values(self):
        return self._py_dict().values()

    def items(self):
        return self._py_dict().items()

    def __repr__(self):
        return repr(self._py_dict())


class NativeSide:
    """Interactive side proxy backed by FcProbe* (also usable standalone for E.supp(Side(...), Side(...)))."""

    def __init__(self, b, label="A", fight=None, idx=0):
        self.b = b
        self.label = label
        self._f = fight
        self._idx = idx
        self.foe = None
        self.counter_def = {c["id"]: c for c in (b.counters or ())}
        self._last_run_end = None

    def _state(self):
        if self._f is None:
            raise RuntimeError("NativeSide(%s) is standalone (no active Fight)" % self.label)
        return self._f._call({"op": "get_side_state", "side": self._idx})

    def __repr__(self):
        return "Side(%s)" % self.label

    # --- scalar properties ---
    @property
    def U(self):
        return float(self._state()["u"])

    @property
    def U_att(self):
        return float(self._state()["U_att"])

    @property
    def g(self):
        return float(self._state()["g"])

    @property
    def qi_base(self):
        return float(self._state()["qi_base"])

    @property
    def hp(self):
        return float(self._state()["hp"])

    @hp.setter
    def hp(self, val):
        self._f._call({"op": "set_hp", "side": self._idx, "value": float(val)})

    @property
    def hp_max(self):
        return float(self._state()["hp_max"])

    @hp_max.setter
    def hp_max(self, val):
        self._f._call({"op": "set_hp_max", "side": self._idx, "value": float(val)})

    @property
    def qi(self):
        return float(self._state()["qi"])

    @qi.setter
    def qi(self, val):
        self._f._call({"op": "set_qi", "side": self._idx, "value": float(val)})

    def qi_max(self):
        return float(self._state()["qi_max"])

    def qi_use(self):
        return float(self._state()["qi_use"])

    @property
    def down(self):
        return bool(self._state()["down"])

    @down.setter
    def down(self, val):
        self._f._call({"op": "set_down", "side": self._idx, "value": bool(val)})

    @property
    def fled(self):
        return bool(self._state()["fled"])

    @fled.setter
    def fled(self, val):
        self._f._call({"op": "set_fled", "side": self._idx, "value": bool(val)})

    @property
    def crossed(self):
        return bool(self._state()["crossed"])

    @property
    def body_bar(self):
        return float(self._state()["body_bar"])

    @body_bar.setter
    def body_bar(self, val):
        self._f._call({"op": "set_body_bar", "side": self._idx, "value": float(val)})

    @property
    def sward(self):
        return float(self._state()["sward"])

    @property
    def sward_peak(self):
        return float(self._state()["sward_peak"])

    @property
    def basic_ready(self):
        return int(self._state()["basic_ready"])

    @basic_ready.setter
    def basic_ready(self, val):
        self._f._call({"op": "set_basic_ready", "side": self._idx, "ms": int(val)})

    @property
    def ready(self):
        return _ReadyListProxy(self, "set_ready", "ready", "slot")

    @ready.setter
    def ready(self, vals):
        self._f._call({"op": "set_ready", "side": self._idx, "ready": [int(x) for x in vals]})

    @property
    def comp_ready(self):
        return _ReadyListProxy(self, "set_comp_ready", "comp_ready", "idx")

    @comp_ready.setter
    def comp_ready(self, vals):
        self._f._call({"op": "set_comp_ready", "side": self._idx, "comp_ready": [int(x) for x in vals]})

    @property
    def direct_dmg(self):
        return float(self._state()["direct_dmg"])

    @direct_dmg.setter
    def direct_dmg(self, val):
        self._f._call({"op": "set_direct_dmg", "side": self._idx, "value": float(val)})

    @property
    def last_art(self):
        v = int(self._state()["last_art"])
        return None if v < 0 else v

    @last_art.setter
    def last_art(self, val):
        self._f._call({"op": "set_last_art", "side": self._idx, "slot": -1 if val is None else int(val)})

    @property
    def decoys(self):
        return int(self._state()["decoys"])

    @decoys.setter
    def decoys(self, val):
        self._f._call({"op": "set_decoys", "side": self._idx, "value": int(val)})

    @property
    def avoided(self):
        return int(self._state()["avoided"])

    @property
    def t_act(self):
        v = int(self._state()["t_act"])
        return None if v < 0 else v

    @t_act.setter
    def t_act(self, val):
        self._f._call({"op": "set_t_act", "side": self._idx, "ms": -1 if val is None else int(val)})

    @property
    def t_move(self):
        v = int(self._state()["t_move"])
        return None if v < 0 else v

    @t_move.setter
    def t_move(self, val):
        self._f._call({"op": "set_t_move", "side": self._idx, "ms": -1 if val is None else int(val)})

    @property
    def window(self):
        return self._state()["window"]

    @window.setter
    def window(self, val):
        self._f._call({"op": "set_window", "side": self._idx, "window": val})

    @property
    def channel_until(self):
        v = int(self._state()["channel_until"])
        return None if v < 0 else v

    @property
    def dry_at(self):
        v = int(self._state()["dry_at_ms"])
        return None if v < 0 else (v / 1000.0)

    @property
    def dealt(self):
        return float(self._state()["dealt"])

    @property
    def spent(self):
        return float(self._state()["spent"])

    @property
    def fat(self):
        return float(self._state()["fat"])

    @property
    def healed(self):
        return float(self._state()["healed"])

    @property
    def ward_paid(self):
        return float(self._state()["ward_paid"])

    @property
    def trig_dmg(self):
        return float(self._state()["trig_dmg"])

    @property
    def trig_count(self):
        return int(self._state()["trig_count"])

    @property
    def fired(self):
        return [int(x) for x in self._state()["fired"]]

    @property
    def charges(self):
        return [int(x) for x in self._state()["charges"]]

    @property
    def step(self):
        return [int(x) for x in self._state()["step"]]

    @property
    def art_stock(self):
        return [int(x) for x in self._state()["art_stock"]]

    @property
    def lockouts(self):
        return {str(k): int(v) for k, v in self._state()["lockouts"].items()}

    @property
    def banked(self):
        return list(self._state()["banked"])

    @property
    def state(self):
        s = self._state()["state"]
        return s if s else None

    @property
    def state_since(self):
        return int(self._state()["state_since"])

    @property
    def pill_used(self):
        return bool(self._state()["pill_used"])

    @property
    def pill_doubled(self):
        return bool(self._state().get("pill_doubled", False))

    @property
    def life_cost_years(self):
        return float(self._state().get("life_cost_years", 0.0))

    @property
    def refusals_left(self):
        return int(self._state()["refusals_left"])

    @property
    def reflected(self):
        return bool(self._state()["reflected"])

    @property
    def soul_charges(self):
        return list(self._state()["soul_charges"])

    @property
    def curse_charges(self):
        return list(self._state()["curse_charges"])

    @property
    def meters(self):
        return {str(k): int(v) for k, v in self._state()["meters"].items()}

    def end_meters(self):
        return {k: v / 1000.0 for k, v in self.meters.items()}

    @property
    def pb_ready(self):
        v = int(self._state()["pb_ready"])
        return None if v < 0 else v

    @property
    def pb_windup_until(self):
        v = int(self._state()["pb_windup_until"])
        return None if v < 0 else v

    @property
    def pb_uses_left(self):
        return int(self._state()["pb_uses_left"])

    @property
    def pb_charges_used(self):
        return int(self._state()["pb_charges_used"])

    @property
    def pb_blood_hp_paid(self):
        return float(self._state()["pb_blood_hp_paid"])

    @property
    def pb_non_fire_reasons(self):
        return list(self._state()["pb_non_fire_reasons"])

    @property
    def talisman_non_fire_reasons(self):
        return list(self._state()["talisman_non_fire_reasons"])

    @property
    def wshields(self):
        return _WShieldsListProxy(self)

    @property
    def xwards(self):
        return list(self._state()["xwards"])

    @property
    def counters(self):
        return _CountersDictProxy(self)

    @property
    def counter_times(self):
        return _CounterTimesDictProxy(self)

    @property
    def protect(self):
        return _ProtectDictProxy(self)

    @property
    def summons(self):
        out = []
        for sm in self._state()["summons"]:
            out.append([
                float(sm["c"]), sm["dtype"], int(sm["cd_ms"]),
                int(sm["next_ms"]), int(sm["until_ms"]), float(sm["base_cd"]),
            ])
        return out

    @property
    def fire_log(self):
        raw = self._f._call({"op": "get_fire_log", "side": self._idx})
        return [[int(x["t"]), x["art_id"], tuple(x["tags"]), x["group"]] for x in raw]

    @fire_log.setter
    def fire_log(self, entries):
        packed = []
        for entry in entries:
            if isinstance(entry, dict):
                packed.append(entry)
            else:
                packed.append([
                    int(entry[0]),
                    str(entry[1]),
                    list(entry[2]) if len(entry) >= 3 else [],
                    str(entry[3]) if len(entry) >= 4 and entry[3] is not None else "",
                ])
        self._f._call({"op": "set_fire_log", "side": self._idx, "entries": packed})

    @property
    def buffs(self):
        return _BatchesListProxy(self, True)

    @buffs.setter
    def buffs(self, batches):
        self._f._call({
            "op": "set_buffs", "side": self._idx,
            "batches": [_batch_from_py(x) for x in batches],
        })

    @property
    def debuffs(self):
        return _BatchesListProxy(self, False)

    @debuffs.setter
    def debuffs(self, batches):
        self._f._call({
            "op": "set_debuffs", "side": self._idx,
            "batches": [_batch_from_py(x) for x in batches],
        })

    @property
    def statuses(self):
        return _StatusesDictProxy(self)

    @property
    def clipped(self):
        if self._last_run_end and "clipped" in self._last_run_end:
            return {str(k): int(v) for k, v in self._last_run_end["clipped"].items()}
        return {}

    @property
    def engine_counts_raw(self):
        if self._last_run_end and "engine_counts" in self._last_run_end:
            return {str(k): int(v) for k, v in self._last_run_end["engine_counts"].items()}
        return {}

    @property
    def engine_counts(self):
        return _parse_engine_counts(self.engine_counts_raw)

    @property
    def effect_counts(self):
        if self._last_run_end and "effect_counts" in self._last_run_end:
            return {str(k): int(v) for k, v in self._last_run_end["effect_counts"].items()}
        return {}

    def count(self, lst, el):
        is_buff = isinstance(lst, _BatchesListProxy) and lst._is_buff
        items = list(lst)
        n = sum(x[1] for x in items if x[0] == el)
        if is_buff and self.b.stack_alias:
            n += sum(x[1] for x in items if el in self.b.stack_alias.get(x[0], ()))
        return n

    def st(self, sid):
        raw = self._f._call({"op": "get_statuses", "side": self._idx})
        entry = raw.get(sid)
        return float(entry["stacks"]) if entry else 0.0

    def bsum(self, key):
        return float(self._f._call({"op": "bsum", "side": self._idx, "key": str(key)}))

    def dsum(self, key):
        return float(self._f._call({"op": "dsum", "side": self._idx, "key": str(key)}))


class NativeFight:
    """Interactive fight proxy backed by FcProbe*."""

    def __init__(self, b1, b2, seed=1, trace=False, order="random", parity=False,
                 tags=(), setup=None, telemetry=False, replay=False):
        E = _engine_mod()
        for b in (b1, b2):
            E.validate(b)
        if order not in ("random", "fixed"):
            raise E.EngineError("order %r is not random or fixed" % order)

        self._E = E
        self._kh = _get_constants_handle(E)
        self._pa = _get_profile_handle(b1, self._kh, E)
        self._pb = _get_profile_handle(b2, self._kh, E)
        self._lib = self._kh.lib
        self._log_enabled = bool(parity)
        self._telemetry = bool(telemetry)
        self._replay = bool(replay)
        self.trace = trace
        self.rows = []
        self.fixed_order = (order == "fixed")

        flags = 0
        if self._log_enabled:
            flags |= FC_FLAG_LOG
        if self._telemetry:
            flags |= FC_FLAG_TELEMETRY
        if self._replay:
            flags |= FC_FLAG_REPLAY

        setup_b = _encode_setup(setup, tags, E)
        err_ptr = ctypes.c_void_p()
        ptr = self._lib.fc_probe_create(
            self._pa.ptr, self._pb.ptr, self._kh.ptr,
            int(seed), 1 if self.fixed_order else 0, setup_b, int(flags),
            ctypes.byref(err_ptr),
        )
        if not ptr:
            msg = _consume_str(self._lib, err_ptr.value) or "fc_probe_create failed"
            raise E.EngineError(msg)
        self._ptr = ptr

        self.A = NativeSide(b1, "A", fight=self, idx=0)
        self.B = NativeSide(b2, "B", fight=self, idx=1)
        self.A.foe = self.B
        self.B.foe = self.A
        self.rng = _RngProxy(self)

    def __del__(self):
        ptr = getattr(self, "_ptr", None)
        lib = getattr(self, "_lib", None)
        if ptr and lib is not None:
            self._ptr = None
            try:
                lib.fc_probe_free(ptr)
            except Exception:
                pass

    def _call(self, cmd):
        payload = json.dumps(cmd, separators=(",", ":")).encode("utf-8")
        err_ptr = ctypes.c_void_p()
        raw_ptr = self._lib.fc_probe_call(self._ptr, payload, ctypes.byref(err_ptr))
        if not raw_ptr:
            msg = _consume_str(self._lib, err_ptr.value) or ("fc_probe_call failed for op=%r" % cmd.get("op"))
            raise self._E.EngineError(msg)
        raw = _consume_str(self._lib, raw_ptr)
        resp = json.loads(raw)
        if not resp.get("ok", False):
            raise self._E.EngineError(resp.get("error", "probe call failed"))
        return resp.get("result")

    def _side_idx(self, s):
        if isinstance(s, NativeSide):
            return s._idx
        if isinstance(s, int):
            return s
        if isinstance(s, str):
            return 0 if s in ("A", "a", "0") else 1
        raise self._E.EngineError("invalid side: %r" % (s,))

    def _art_arg(self, art):
        if art is None:
            return {}
        if isinstance(art, int):
            return {"art_idx": art}
        return {"art": _pack.pack_art_base(art)}

    # --- properties ---
    @property
    def t(self):
        return int(self._call({"op": "get_t"}))

    @t.setter
    def t(self, val):
        self._call({"op": "set_t", "ms": int(val)})

    @property
    def tags(self):
        return set(self._call({"op": "get_tags"}))

    @tags.setter
    def tags(self, val):
        self._call({"op": "set_tags", "tags": list(val)})

    @property
    def plog(self):
        if not self._log_enabled:
            return None
        return [_normalize_plog_row(r) for r in self._call({"op": "get_plog"})]

    @plog.setter
    def plog(self, val):
        if val is None:
            self._log_enabled = False
            self._call({"op": "set_log_enabled", "enabled": False})
        else:
            self._log_enabled = True
            self._call({"op": "set_log_enabled", "enabled": True})
            self._call({"op": "clear_plog"})

    @property
    def hit_fees(self):
        return set()

    @hit_fees.setter
    def hit_fees(self, _val):
        self._call({"op": "reset_hit_id"})

    # --- run ---
    def run(self):
        data = self._call({"op": "run"})
        self.A._last_run_end = data.get("a_end")
        self.B._last_run_end = data.get("b_end")
        plog = [_normalize_plog_row(r) for r in data["plog"]] if self._log_enabled and "plog" in data else None
        out = {
            "t": float(data["seconds"]),
            "t_ms": int(data["t_ms"]),
            "win": data["win"],
            "winner": int(data["winner"]),
            "ending": int(data["ending"]),
            "timed_out": bool(data["timed_out"]),
            "fled_side": data["fled_side"],
            "deciding_layer": int(data["deciding_layer"]),
            "A": self.A,
            "B": self.B,
            "rows": self.rows,
            "plog": plog,
            "meters_a": {str(k): float(v) for k, v in (data.get("meters_a") or {}).items()},
            "meters_b": {str(k): float(v) for k, v in (data.get("meters_b") or {}).items()},
            "talisman_usages": data.get("talisman_usages", {"A": [], "B": []}),
            "phu_bao_charges_used": data.get("phu_bao_charges_used", {"A": 0, "B": 0}),
            "blood_essence_hp_paid": data.get("blood_essence_hp_paid", {"A": 0.0, "B": 0.0}),
            "talisman_non_fire_reasons": data.get("talisman_non_fire_reasons", {"A": [], "B": []}),
            "life_costs": data.get("life_costs", {"A": 0.0, "B": 0.0}),
        "last_seen_foe_art_id": data.get("last_seen_foe_art_id", {"A": "", "B": ""}),
        }
        if self._telemetry:
            out["clipped"] = data.get("clipped", {"A": {}, "B": {}})
            out["engine_counts"] = data.get("engine_counts", {"A": {}, "B": {}})
            out["effect_counts"] = data.get("effect_counts", {"A": {}, "B": {}})
        if self._replay:
            out["replay_log"] = data.get("replay_log", [])
            out["replay_snaps"] = data.get("replay_snaps", [])
        return out

    # --- combat & engine probe ops ---
    def pulse(self, s):
        self._call({"op": "pulse", "side": self._side_idx(s)})

    def act(self, s):
        self._call({"op": "act", "side": self._side_idx(s)})

    def hit(self, att, dfn, c, dtype="phys", art=None, kind="art", trig=False,
            comp_id="", pass_shields=False, ctags=None, extra_tags=None):
        cmd = {
            "op": "hit",
            "att": self._side_idx(att),
            "dfn": self._side_idx(dfn),
            "c": float(c),
            "dtype": str(dtype),
            "kind": str(kind),
            "trig": bool(trig),
            "pass_shields": bool(pass_shields),
        }
        cmd.update(self._art_arg(art))
        if comp_id:
            cmd["comp_id"] = str(comp_id)
        tags_arg = extra_tags if extra_tags is not None else ctags
        if tags_arg:
            cmd["extra_tags"] = [str(t) for t in tags_arg]
        return float(self._call(cmd))

    def defend(self, att, dfn, D, dtype="phys", art=None, ctx=None, is_tick=False,
               is_companion=False, pass_shields=False):
        cmd = {
            "op": "defend",
            "att": self._side_idx(att),
            "dfn": self._side_idx(dfn),
            "amt": float(D),
            "dtype": str(dtype),
            "is_tick": bool(is_tick),
            "is_companion": bool(is_companion),
            "pass_shields": bool(pass_shields),
        }
        cmd.update(self._art_arg(art))
        if ctx:
            cmd["ctx"] = _pack._to_plain(ctx)
        return float(self._call(cmd))

    def extra_wards(self, s, dtype, is_tick=False, is_companion=False):
        res = self._call({
            "op": "extra_wards",
            "side": self._side_idx(s),
            "dtype": str(dtype),
            "is_companion": bool(is_companion),
        })
        return list(res["pts"])

    def cast_wards(self, s):
        self._call({"op": "cast_wards", "side": self._side_idx(s)})

    def tick(self, src, tgt, amt, dtype, sid):
        return float(self._call({
            "op": "tick",
            "src": self._side_idx(src),
            "tgt": self._side_idx(tgt),
            "amt": float(amt),
            "dtype": str(dtype),
            "sid": str(sid),
        }))

    def soul_hit(self, att, dfn, art):
        cmd = {"op": "soul_hit", "att": self._side_idx(att), "dfn": self._side_idx(dfn)}
        cmd.update(self._art_arg(art))
        return float(self._call(cmd))

    def heal(self, s, amount, source=None, ignore_taken=False):
        cmd = {
            "op": "heal",
            "side": self._side_idx(s),
            "amt": float(amount),
            "ignore_taken": bool(ignore_taken),
        }
        if source:
            cmd["source"] = str(source)
        self._call(cmd)

    def pay(self, s, art):
        cmd = {"op": "pay", "side": self._side_idx(s)}
        cmd.update(self._art_arg(art))
        return bool(self._call(cmd))

    def add_stacks(self, src, tgt, el, n, dur, buff, mark=None, is_companion=False):
        cmd = {
            "op": "add_stacks",
            "src": self._side_idx(src),
            "tgt": self._side_idx(tgt),
            "el": str(el),
            "n": float(n),
            "dur": -1.0 if dur is None else float(dur),
            "is_buff": bool(buff),
            "is_companion": bool(is_companion),
        }
        if mark:
            cmd["mark"] = str(mark)
        self._call(cmd)

    def apply_status(self, src, tgt, spec, reflected=False):
        return bool(self._call({
            "op": "apply_status",
            "src": self._side_idx(src),
            "tgt": self._side_idx(tgt),
            "spec": _pack.pack_status_spec(spec),
        }))

    def cleanse(self, s, n, el=None):
        cmd = {"op": "cleanse", "side": self._side_idx(s), "n": int(n)}
        if el:
            cmd["el"] = str(el)
        return float(self._call(cmd))

    def talisman_cleanse(self, s, art):
        cmd = {"op": "talisman_cleanse", "side": self._side_idx(s)}
        cmd.update(self._art_arg(art))
        return float(self._call(cmd))

    def slow(self, s):
        return float(self._call({"op": "slow", "side": self._side_idx(s)}))

    def evade_chance(self, att, dfn):
        return float(self._call({"op": "evade_chance", "att": self._side_idx(att), "dfn": self._side_idx(dfn)}))

    def crit_chance(self, att, dfn):
        return float(self._call({"op": "crit_chance", "att": self._side_idx(att), "dfn": self._side_idx(dfn)}))

    def escape_rolls(self):
        self._call({"op": "escape_rolls"})

    def defeat_check(self):
        self._call({"op": "defeat_check"})

    def mod(self, s, key, ctx=None):
        cmd = {"op": "mod", "side": self._side_idx(s), "key": str(key)}
        if ctx:
            cmd["ctx"] = _pack._to_plain(ctx)
        return float(self._call(cmd))

    def read(self, s, key, ev=None):
        rdef = _pack.parse_read(key, self._E.EngineError)
        cmd = {"op": "read", "side": self._side_idx(s), "read": rdef}
        if ev:
            cmd["ev"] = _pack._to_plain(ev)
        return float(self._call(cmd))

    def holds(self, s, conds, ev=None):
        packed = [_pack.pack_cond(c, self._E.EngineError) for c in (conds or ())]
        cmd = {"op": "holds", "side": self._side_idx(s), "conds": packed}
        if ev:
            cmd["ev"] = _pack._to_plain(ev)
        return bool(self._call(cmd))

    def do(self, s, e, actions, n=1.0, ev=None):
        packed = [_pack.pack_action(a, self._E.EngineError) for a in actions]
        eid = str(e.get("id", "t")) if isinstance(e, dict) else "t"
        on_raw = str(e.get("on", "always")) if isinstance(e, dict) else "always"
        on_ev = self._E.EVENT_ALIAS.get(on_raw, on_raw)
        cmd = {
            "op": "do",
            "side": self._side_idx(s),
            "actions": packed,
            "effect_id": eid,
            "on": on_ev,
            "scale": float(n),
        }
        if ev:
            cmd["ev"] = _pack._to_plain(ev)
        self._call(cmd)

    def resistance(self, s, dtype, qi_live=True):
        res = self._call({
            "op": "resistance",
            "side": self._side_idx(s),
            "dtype": str(dtype),
            "qi_live": bool(qi_live),
        })
        return float(res["rw"]), float(res["ro"])

    def upkeep(self, s, cid, up=None):
        self._call({"op": "upkeep", "side": self._side_idx(s), "cid": str(cid)})

    def move_own_debuffs(self, s, per):
        self._call({"op": "move_own_debuffs", "side": self._side_idx(s), "per": float(per)})

    def fire_event(self, s, name, ev=None):
        on_ev = self._E.EVENT_ALIAS.get(name, name)
        cmd = {"op": "fire_event", "side": self._side_idx(s), "event": str(on_ev)}
        if ev:
            cmd["ev"] = _pack._to_plain(ev)
        self._call(cmd)

    def spend_banked(self, s, name, ev=None):
        on_ev = self._E.EVENT_ALIAS.get(name, name)
        cmd = {"op": "spend_banked", "side": self._side_idx(s), "event": str(on_ev)}
        if ev:
            cmd["ev"] = _pack._to_plain(ev)
        self._call(cmd)

    def stop_clock(self, s, d):
        self._call({"op": "stop_clock", "side": self._side_idx(s), "ms": int(d)})

    def _try_start_pb(self, s, o=None):
        si = self._side_idx(s)
        oi = self._side_idx(o) if o is not None else (1 - si)
        self._call({"op": "try_start_pb", "side": si, "foe": oi})

    def _fire_phu_bao_strike(self, att, dfn):
        return float(self._call({
            "op": "fire_phu_bao_strike",
            "att": self._side_idx(att),
            "dfn": self._side_idx(dfn),
        }))

    # --- probe RNG & event trace helpers ---
    def rng_seed(self, seed):
        self._call({"op": "rng_seed", "seed": int(seed)})

    def rng_set_rolls(self, rolls, strict=False):
        self._call({"op": "rng_set_rolls", "rolls": [float(x) for x in rolls], "strict": bool(strict)})

    def rng_clear_rolls(self):
        self._call({"op": "rng_clear_rolls"})

    def rng_draws(self):
        return int(self._call({"op": "rng_draws"}))

    def rng_underrun(self):
        return bool(self._call({"op": "rng_underrun"}))

    def event_trace_enable(self, enabled=True):
        self._call({"op": "event_trace_enable", "enabled": bool(enabled)})

    def get_event_trace(self):
        return list(self._call({"op": "get_event_trace"}))

    def clear_event_trace(self):
        self._call({"op": "clear_event_trace"})
