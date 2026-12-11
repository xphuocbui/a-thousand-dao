"""Mechanism tests for engine.py, one per GDD acceptance criterion it implements.

Run: python -I tools/design/combat_sim/test_engine.py     (exit 1 on any failure)
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import engine as E  # noqa: E402

FAIL = []


def check(name, cond, detail=""):
    print(("PASS  " if cond else "FAIL  ") + name + ("" if cond else "  " + detail))
    if not cond:
        FAIL.append(name)


def dummy(**kw):
    kw.setdefault("arts", [])
    kw.setdefault("crit", 0.0)
    return E.Build("dummy", **kw)


def setup(a=None, b=None):
    f = E.Fight(a or dummy(), b or dummy(), seed=3)
    return f, f.A, f.B


def t_delay_falloff():   # AC-EF-71
    f, A, B = setup(b=dummy(arts=[E.Art("x", 1.0, 0.05, 4.0)]))
    e = {"id": "d", "on": "always", "do": []}
    base = B.ready[0]
    for _ in range(3):
        f.do(A, e, [{"timer": {"side": "foe", "by": 1.0}}], 1.0, {})
    check("AC-EF-71 delay falloff 1 + 0.5 + 0.25 s", B.ready[0] - base == 1750, str(B.ready[0] - base))
    f, A, B = setup(b=dummy(timer_resist=20, arts=[E.Art("x", 1.0, 0.05, 4.0)]))
    base = B.ready[0]
    f.do(A, e, [{"timer": {"side": "foe", "by": 1.0}}], 1.0, {})
    check("AC-EF-71 timer resistance 20 -> 0.8 s", B.ready[0] - base == 800, str(B.ready[0] - base))


def t_slowed_time():     # AC-EF-72
    f, A, B = setup()
    for _ in range(6):
        f.apply_status(A, B, {"id": "slowed_time"})
    check("AC-EF-72 Slowed Time 5 stacks -> x1.30", abs(f.slow(B) - 1.30) < 1e-9 and B.st("slowed_time") == 5, str(f.slow(B)))


def t_refusal_budget():  # AC-EF-75
    ref = lambda i: {"id": i, "on": "down", "limit": {"per_fight": 1}, "do": [{"refuse_down": True}]}
    f, A, B = setup(a=dummy(effects=[ref("r1"), ref("r2")]))
    A.hp = -5
    f.defeat_check()
    first = (not A.down) and A.hp == 1
    A.hp = -5
    f.defeat_check()
    check("AC-EF-75 one refusal per fight", first and A.down)
    f, A, B = setup(a=dummy(refusals=2, effects=[ref("r1"), ref("r2")]))
    A.hp = -1; f.defeat_check(); A.hp = -1; f.defeat_check(); two = not A.down
    A.hp = -1; f.defeat_check()
    check("AC-EF-75 'twice' capstone: two refusals", two and A.down)


def t_cull():            # AC-EF-76
    cull = {"id": "cull", "on": "always", "do": [{"cull": 0.08}]}
    ref = {"id": "r", "on": "down", "limit": {"per_fight": 1}, "do": [{"refuse_down": True}]}
    f, A, B = setup(a=dummy(effects=[cull]), b=dummy(effects=[ref]))
    B.hp = 0.07 * B.hp_max
    f.defeat_check()
    saved = not B.down and B.hp == 1
    f.defeat_check()
    check("AC-EF-76 cull refused once, then culled", saved and B.down)


def t_curse_clamp():     # AC-EF-77
    f, A, B = setup()
    f.apply_status(A, B, {"id": "sundered", "dur": 6})
    check("AC-EF-77 curse clamp to 5 pulses", B.statuses["sundered"]["until"] == 5000)
    f.apply_status(A, B, {"id": "exposed", "dur": 0.4})
    check("AC-EF-77 curse floor 1 pulse", B.statuses["exposed"]["until"] == 1000)


def t_curse_slots():
    f, A, B = setup()
    for sid in ("sundered", "exposed", "withering", "heavy_breath"):
        f.apply_status(A, B, {"id": sid})
    check("3 curse slots", "heavy_breath" not in B.statuses and len(B.statuses) == 3)


def t_strip_steal():     # AC-EF-73
    f, A, B = setup()
    B.buffs = [["fire", 2, 5000, B], ["fire", 4, 9000, B]]
    e = {"id": "s", "on": "always", "do": []}
    f.do(A, e, [{"strip": {"n": 3, "el": "fire", "steal": True}}], 1.0, {})
    check("AC-EF-73 strip oldest first, steal", B.count(B.buffs, "fire") == 3 and A.count(A.buffs, "fire") == 3)


def t_consume():         # AC-EF-74
    f, A, B = setup()
    B.debuffs = [["ice", 6, 9000, A]]
    got = {}
    e = {"id": "c", "on": "always", "do": []}
    f.do(A, e, [{"consume": {"el": "ice", "side": "foe", "n": 10, "then": [{"gain_qi": {"share": 0.01}}]}}], 1.0, {})
    check("AC-EF-74 consume takes 6 of 6", B.count(B.debuffs, "ice") == 0)


def t_granted_min_batch():  # AC-EF-78
    f, A, B = setup()
    f.add_stacks(A, B, "fire", 3, 1.0, buff=False)
    check("AC-EF-78 a 1-pulse batch lasts 2", B.debuffs[0][2] == 2000)


def t_held():            # AC-EF-79
    held = {"id": "h", "on": "crit", "held": {"until": "art_fired"}, "do": [{"mod": {"L5": 20}}]}
    f, A, B = setup(a=dummy(effects=[held]))
    f.fire_event(A, "crit", {})
    banked = len(A.banked) == 1 and f.mod(A, "L5") == 20
    f.spend_banked(A, "art_fired", {})
    check("AC-EF-79 held payload banked, then spent", banked and not A.banked and f.mod(A, "L5") == 0)


def t_trigger_budget():  # Combat Formulas G
    trig = {"id": "t", "on": "hit_landed", "do": [{"free_hit": {"c": 0.8}}]}
    f, A, B = setup(a=dummy(effects=[trig], M=3.0), b=dummy(ward_pts=0, block=0))
    A.direct_dmg = 10.0
    e = trig
    for _ in range(10):
        f.do(A, e, e["do"], 1.0, {})
    check("Formulas G trigger budget and trig_cap", A.trig_dmg <= 0.5 * 10.0 + 1e-6 and A.trig_count <= 6,
          "dmg %.2f count %d" % (A.trig_dmg, A.trig_count))


def t_ward_absorbed():   # Effects rule 5, world-depth Stage 5 (2026-11-26)
    soaked = {"id": "ws", "on": "ward_absorbed", "do": [{"counter": {"id": "soak", "add": 1}}]}
    f, A, B = setup(b=dummy(ward_pts=0, block=0, shields=[E.Shield(size=300 / (26 * E.U[0] * 1.053))],
                            effects=[soaked], counters=[{"id": "soak"}]))
    B.wshields[0]["left"] = 300.0
    f.event_trace_enable(True)
    f.defend(A, B, 120.0, "phys", None, {}, is_tick=False)
    f.defend(A, B, 50.0, "fire", None, {}, is_tick=True)   # a tick: no event
    seen = [(ev["event"], ev["ev"]["amount"]) for ev in f.get_event_trace() if ev["event"] == "ward_absorbed"]
    check("ward_absorbed fires once per hit with the soaked amount", seen == [("ward_absorbed", 120.0)] and B.counters["soak"] == 1, str(seen))
    f, A, B = setup(b=dummy(ward_pts=0, block=0, effects=[soaked], counters=[{"id": "soak"}]))
    f.defend(A, B, 120.0, "phys", None, {}, is_tick=False)
    check("no ward, no ward_absorbed", B.counters["soak"] == 0)


def t_stop_clock():      # Effects rule 6, world-depth Stage 5 (2026-11-26)
    f, A, B = setup(b=dummy(arts=[E.Art("x", 1.0, 0.05, 4.0)]))
    e = {"id": "s", "on": "always", "do": []}
    f.t = 500
    r0, b0 = B.ready[0], B.basic_ready
    B.debuffs.append(["fire", 2, 3000, A, 2500])
    B.debuffs.append(["fire", 1, None, A, None])
    f.do(A, e, [{"stop_clock": {"side": "foe", "seconds": 2.0}}], 1.0, {})
    check("stop_clock moves the foe's timers 2 s", B.ready[0] - r0 == 2000 and B.basic_ready == max(b0, 500) + 2000, "%d %d" % (B.ready[0] - r0, B.basic_ready))
    check("stop_clock moves stack timers, not fight-long batches", B.debuffs[0][2] == 5000 and B.debuffs[1][2] is None)
    f, A, B = setup(b=dummy(timer_resist=25, arts=[E.Art("x", 1.0, 0.05, 4.0)]))
    r0 = B.ready[0]
    f.do(A, e, [{"stop_clock": {"side": "foe", "seconds": 2.0}}], 1.0, {})
    check("timer resistance 25 shortens a stop to 1.5 s", B.ready[0] - r0 == 1500, str(B.ready[0] - r0))


def t_heal_overflow():   # Effects rule 5, world-depth Stage 5 (2026-11-26)
    f, A, B = setup()
    A.hp = A.hp_max - 10.0
    f.event_trace_enable(True)
    f.heal(A, 25.0)
    got = [ev["ev"] for ev in f.get_event_trace() if ev["event"] == "heal_restored"]
    check("heal_restored reports the overflow lost to full health", got and abs(got[0]["amount"] - 10.0) < 1e-9 and abs(got[0]["overflow"] - 15.0) < 1e-9, str(got))


def t_counter_decay_share():   # Effects rule 19's closes, world-depth Stage 5 (2026-11-26)
    f, A, B = setup(a=dummy(counters=[{"id": "store", "decay_share": 0.1}]))
    A.counters["store"] = 50.0
    f.pulse(A)
    check("a counter decays by its share each pulse", abs(A.counters["store"] - 45.0) < 1e-9, str(A.counters["store"]))


def t_event_alias():     # combat_engine.json EVENT_ALIAS (2026-11-26)
    b = dummy(effects=[{"id": "w", "on": "batch_expired", "do": []}, {"id": "h", "on": "healed", "do": []}])
    E.validate(b)
    check("batch_expired and healed load as batch_ended and heal_restored", [e["on"] for e in b.effects] == ["batch_ended", "heal_restored"])


# ---- world-depth Stage 5 slice 3 (2026-11-26): qi_drained, the leech source, lost_last, charge hours
def t_qi_drained():
    drain = {"id": "d", "on": "hit_landed", "do": [{"burn_qi": {"share": 0.1, "of": "max", "to_self": 0.5}}]}
    bank = {"id": "b", "on": "qi_drained", "scale": {"read": "event.amount", "per": 1}, "do": [{"counter": {"id": "catch", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[drain, bank], counters=[{"id": "catch"}]), b=dummy(ward_pts=0, block=0))
    A.qi = 0.5 * A.qi_max()
    q0, b0 = A.qi, B.qi
    f.hit(A, B, 0.01, "phys", None)
    moved = 0.1 * B.qi_max()
    check("a drain burns the foe's linh luc and moves half to you", abs(B.qi - (b0 - moved)) < 1e-9 and abs(A.qi - (q0 + moved / 2)) < 1e-9)
    check("qi_drained reports the points moved (scale counts whole points)", A.counters["catch"] == math.floor(moved / 2),
          "%s vs %s" % (A.counters["catch"], moved / 2))


def t_leech_source():
    count = {"id": "l", "on": "heal_restored", "filter": {"source": "leech"}, "do": [{"counter": {"id": "leeched", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[count], counters=[{"id": "leeched"}], leech_hp=0.2), b=dummy(ward_pts=0, block=0))
    A.hp = A.hp_max * 0.5
    f.hit(A, B, 1.0, "phys", None)
    f.heal(A, 10.0)
    check("a leech heal carries the source leech; another heal does not", A.counters["leeched"] == 1.0, str(A.counters["leeched"]))


def t_lost_last():
    f, A, B = setup()
    f.t = 1000
    f.pulse(A)              # the first pulse sets the baseline
    for t, hp_drop, qi_drop in [(2000, 30.0, 5.0), (3000, 20.0, 0.0), (4000, 10.0, 2.0)]:
        A.hp -= hp_drop
        A.qi -= qi_drop
        f.t = t
        f.pulse(A)
    A.hp -= 7.0              # since the last pulse
    lost3 = f.read(A, "own.lost_last.hp.3")
    check("lost_last: the last 3 s of pulses plus since the last pulse", abs(lost3 - (30 + 20 + 10 + 7)) < 1e-6, str(lost3))
    check("lost_last over 2 s", abs(f.read(A, "own.lost_last.hp.2") - (20 + 10 + 7)) < 1e-6, str(f.read(A, "own.lost_last.hp.2")))


def t_charge_hours():
    f, A, B = setup(a=dummy(counters=[{"id": "ring", "each_for": 12}]))
    for t in (1000, 2000, 6000, 11000):
        f.t = t
        f.do(A, {"id": "lay", "on": "always", "do": []}, [{"counter": {"id": "ring", "add": 1}}], 1.0, {})
    f.t = 11500
    check("charges laid in hours 0, 1 and 2: three distinct hours", f.read(A, "own.counter_hours.ring") == 3.0)
    check("one charge laid in the current hour (2)", f.read(A, "own.counter_this_hour.ring") == 1.0)


def t_burn_pill():   # Pill Smoke, smoke only (user 2026-11-26)
    burn = {"id": "p", "on": "always", "do": []}
    f, A, B = setup(a=dummy(pill={"element": "fire", "grade": 2}))
    f.event_trace_enable(True)
    f.do(A, burn, [{"burn_pill": {}}], 1.0, {})
    seen = [{"element": ev["ev"].get("element", ""), "grade": ev["ev"].get("grade", 0.0), "failed": ev["ev"].get("failed", 0.0)}
            for ev in f.get_event_trace() if ev["event"] == "pill_burned"]
    check("a grade-2 Fire pill smokes 8 Fire stacks onto the foe for 6 s",
          B.count(B.debuffs, "fire") == 8 and B.debuffs[0][2] == f.t + 6000, str(B.debuffs))
    check("pill_burned reports element, grade and success", seen == [{"element": "fire", "grade": 2.0, "failed": 0.0}], str(seen))
    f.do(A, burn, [{"burn_pill": {}}], 1.0, {})
    seen = [ev for ev in f.get_event_trace() if ev["event"] == "pill_burned"]
    check("one pill a fight", B.count(B.debuffs, "fire") == 8 and len(seen) == 1)
    f, A, B = setup(a=dummy(pill={"element": "water", "grade": 1, "fail": 1.0}))
    f.event_trace_enable(True)
    f.do(A, burn, [{"burn_pill": {}}], 1.0, {})
    seen = [ev["ev"] for ev in f.get_event_trace() if ev["event"] == "pill_burned"]
    check("a failed Water pill still smokes, as Ice", B.count(B.debuffs, "ice") == 4 and seen[0]["failed"] == 1.0, str(seen))
    f, A, B = setup()
    f.do(A, burn, [{"burn_pill": {}}], 1.0, {})
    check("with no pill nothing happens", not B.debuffs)


# ---- world-depth Stage 5 slice 8a (2026-11-26): the art-format words, part one
def t_vocab_8a():
    check("filter not_art_id", not E.match({"not_art_id": "thorn"}, {"art_id": "thorn"}) and E.match({"not_art_id": "thorn"}, {"art_id": "x"}))
    # fire_art: the last art of an element (Bronze Answers)
    arts = [E.Art("metal-cut", 1.0, 0.01, 2.0, element="metal"), E.Art("fire-cut", 1.0, 0.01, 2.0, element="fire")]
    f, A, B = setup(a=dummy(arts=list(arts)), b=dummy(ward_pts=0, block=0))
    A.fire_log = [[0, "metal-cut", (), ""], [1, "fire-cut", (), ""]]
    f.plog = []
    f.do(A, {"id": "x", "on": "always", "do": []}, [{"fire_art": {"which": "last", "filter": {"element": "metal"}, "share": 0.6}}], 1.0, {})
    seen = [r[4] for r in f.plog if r[0] == "hit"]
    check("fire_art filter element: the last Metal art, not the last art", seen == ["metal-cut"], str(seen))
    # a debuff laid on yourself, and tick_taken (Into the Vent)
    f, A, B = setup()
    f.do(A, {"id": "x", "on": "always", "do": []}, [{"stacks": {"el": "fire", "n": 10, "for": 6, "side": "own", "kind": "debuff"}}], 1.0, {})
    check("stacks kind debuff on side own: a Burn on yourself", A.count(A.debuffs, "fire") == 10 and not A.buffs)
    f.event_trace_enable(True)
    f.t = 1000
    f.pulse(A)
    took = [ev["side"] for ev in f.get_event_trace() if ev["event"] == "tick_taken"]
    check("its tick lands on you and raises tick_taken for you", took and took[0] == "A", str(took))
    # free_hit pass_shields
    lost = []
    for ps in (False, True):
        f, A, B = setup(b=dummy(ward_pts=0, block=0, shields=[E.Shield(size=1.0)]))
        B.wshields[0]["left"] = 1e9
        hp = B.hp
        f.do(A, {"id": "x", "on": "always", "do": []}, [{"free_hit": {"c": 1.0, "pass_shields": ps}}], 1.0, {})
        lost.append(hp - B.hp)
    check("free_hit pass_shields skips ward shields", lost[0] == 0 and lost[1] > 0, str(lost))
    # own.tech_layer.<id>
    f, A, B = setup(a=dummy(tech_layers={"withered-branch": 9}))
    check("own.tech_layer reads a technique's layer", f.read(A, "own.tech_layer.withered-branch") == 9 and f.read(A, "own.tech_layer.x") == 0)
    # counted curses (Black Under White)
    count = {"id": "bw", "on": "always", "do": [{"mod": {"counted_curse_per": 5, "element": "ice"}}]}
    f, A, B = setup(a=dummy(effects=[count]))
    f.add_stacks(A, B, "ice", 12, 10.0, buff=False)
    check("12 of your Ice stacks on the foe count as 2 curses", f.read(A, "foe.curses") == 2 and f.read(B, "own.curses") == 0,
          "%s %s" % (f.read(A, "foe.curses"), f.read(B, "own.curses")))


def piece_build(**kw):
    """A piece (slice 8b; Nine Shao, the Remnant Score): "next" plays movements 1-3 in order; in turn advances the
    counter, out of turn (past the last) restarts it; 2 lays a Shao stack on the foe, 3 makes the next piece art free."""
    arts = [E.Art("next", 0.5, 0.04, 2.0, group="g", tags=("song",), movement_counter="m",
                  movements=[{"n": 1, "do": []},
                             {"n": 2, "do": [{"counter": {"id": "shao", "side": "foe", "add": 1}}]},
                             {"n": 3, "do": [{"mod": {"next_art_cost": 0, "group": "g"}}]}])]
    effects = [{"id": "adv", "on": "art_fired", "filter": {"group": "g"}, "if": [{"read": "event.in_turn", "op": "==", "value": 1}],
                "do": [{"counter": {"id": "m", "add": 1}}]},
               {"id": "brk", "on": "art_fired", "filter": {"tags": ["song"]}, "if": [{"read": "event.in_turn", "op": "==", "value": 0}],
                "do": [{"counter": {"id": "m", "set": 0}}]}]
    return dummy(arts=arts, effects=effects, counters=[{"id": "m"}], **kw)


def t_movements():   # slice 8b (2026-11-26; Nine Shao, the Remnant Score)
    f = E.Fight(piece_build(), dummy(), seed=3, parity=True, order="fixed")
    f.run()
    mv = [r[4] for r in f.plog if r[0] == "movement" and r[2] == "A"]
    check("movements play 1, 2, 3; past the last nothing plays and the piece restarts", mv[:6] == [1, 2, 3, 1, 2, 3], str(mv[:8]))
    arts = [r for r in f.plog if r[0] == "art" and r[2] == "A"]
    check("the restarting firing plays nothing: 4 firings per 3 movements", len(arts) >= 8 and arts[3][1] < [r for r in f.plog if r[0] == "movement" and r[2] == "A"][3][1])
    check("movement 2 lays Shao stacks on the foe, a plain counter there", f.B.counters.get("shao", 0) >= 2, str(f.B.counters))
    check("after the third movement the next piece art costs nothing", arts[3][4] == 0.0 and arts[2][4] > 0, str(arts[:5]))
    check("and the one after pays again", arts[4][4] > 0)
    a = f.A.b.arts[0]
    check("match reads group", E.match({"group": "g"}, E.art_ctx(a)) and not E.match({"group": "h"}, E.art_ctx(a)))
    try:
        E.Fight(dummy(arts=[E.Art("x", 0.5, 0.04, 2.0, movements=[{"n": 1, "do": []}], movement_counter="nope")]), dummy())
        check("an undefined movement counter is refused", False)
    except E.EngineError:
        check("an undefined movement counter is refused", True)


def t_kept_meter():   # slice 8b (2026-11-26; Playing Past the Break): a counted chance kept between fights
    att = {"id": "eighth", "on": "art_fired", "do": [{"meter": {"id": "brk", "success": [{"gain_qi": {"share": 0.1}}],
                                                                "failure": [{"stacks": {"el": "fire", "n": 1, "for": 5, "side": "own", "kind": "debuff"}}]}}]}
    f = E.Fight(dummy(arts=[E.Art("x", 0.5, 0.04, 2.0)], effects=[att], meters={"brk": {"start": 0.6, "p": 0.3}}), dummy(),
                seed=3, parity=True, order="fixed")
    f.run()
    rows = [(r[4], r[5]) for r in f.plog if r[0] == "meter"]
    check("0.6 + 0.3 fails (900), then succeeds (1200 - 1000 = 200), then 500, 800, 1100 - 1000", rows[:5] == [(0, 900), (1, 200), (0, 500), (0, 800), (1, 100)], str(rows[:6]))
    check("the end value is the meter left", f.A.meters["brk"] == rows[-1][1])
    g = E.Fight(dummy(arts=[E.Art("x", 0.5, 0.04, 2.0)], effects=[att]), dummy(), seed=3, parity=True, order="fixed")
    g.run()
    check("without the meter no attempt is made", not [r for r in g.plog if r[0] == "meter"])


def t_spend_charges():   # regression (2026-11-26): a negative add or a set on an each_for counter did nothing
    f, A, B = setup(a=dummy(counters=[{"id": "seal", "each_for": 10}]))
    e = {"id": "x", "on": "always", "do": []}
    for t in (1000, 2000, 3000, 4000):
        f.t = t
        f.do(A, e, [{"counter": {"id": "seal", "add": 1}}], 1.0, {})
    f.do(A, e, [{"counter": {"id": "seal", "add": -2}}], 1.0, {})
    check("spending 2 charges removes the 2 nearest their end", A.counter_times["seal"] == [13000, 14000], str(A.counter_times["seal"]))
    f.do(A, e, [{"counter": {"id": "seal", "add": -5}}], 1.0, {})
    check("spending more than are held empties it", A.counter_times["seal"] == [])
    for t in (5000, 6000, 7000):
        f.t = t
        f.do(A, e, [{"counter": {"id": "seal", "add": 1}}], 1.0, {})
    f.do(A, e, [{"counter": {"id": "seal", "set": 1}}], 1.0, {})
    check("set 1 keeps the newest charge", A.counter_times["seal"] == [17000], str(A.counter_times["seal"]))
    f.do(A, e, [{"counter": {"id": "seal", "set": 0}}], 1.0, {})
    check("set 0 clears it", A.counter_times["seal"] == [])


def t_hit_carries_group():   # regression (2026-11-26, Twin Plums): hit events carry the art's technique
    eff = {"id": "g", "on": "hit_landed", "filter": {"group": "snow-plum-sword"}, "do": [{"counter": {"id": "n", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[eff], counters=[{"id": "n"}]))
    cut = E.Art("cut", 1.0, 0.03, 3.0, group="snow-plum-sword")
    f.hit(A, B, 1.0, "cold", cut)
    check("a hit_landed filter on group matches the art's technique", A.counters["n"] == 1, str(A.counters))
    f.hit(A, B, 1.0, "cold", E.Art("other", 1.0, 0.03, 3.0, group="else"))
    check("an art of another technique does not match", A.counters["n"] == 1, str(A.counters))


def t_stance_ward():   # Effects rule 6, Grow, Hold and Release a ward (W1, world-depth Băng Tâm, 2026-11-26)
    e = {"id": "w", "on": "always", "do": []}
    f, A, B = setup(b=dummy(effects=[{"id": "abs", "on": "ward_absorbed", "do": [{"counter": {"id": "n", "add": 1}}]}],
                            counters=[{"id": "n"}]))
    f.do(B, e, [{"ward_grow": {"share": 0.10, "of": "hp"}}], 1.0, {})
    check("grow by a share of health", abs(B.sward - 0.10 * B.hp_max) < 1e-6 and abs(f.read(B, "own.ward_share") - 0.10) < 1e-9)
    hp0 = B.hp
    f.hit(A, B, 0.5, "cold", E.Art("x", 0.5, 0.03, 3.0))
    check("the stance ward soaks a hit and raises ward_absorbed", B.sward < 0.10 * B.hp_max and B.counters["n"] == 1,
          "%s %s" % (B.sward, B.counters))
    left = B.sward
    f.do(B, e, [{"ward_grow": {"share": 1.0, "of": "peak"}}], 1.0, {})
    check("a refill of the peak stops at the peak", abs(B.sward - 0.10 * B.hp_max) < 1e-6, str(B.sward))
    f.do(B, e, [{"ward_grow": {"share": 0.5, "of": "peak", "past_peak": True}}], 1.0, {})
    check("past_peak grows past it and moves the peak", abs(f.read(B, "own.ward_peak") - 0.15) < 1e-6, str(f.read(B, "own.ward_peak")))
    f.do(B, {"id": "fx", "on": "pulse"}, [{"mod": {"ward_fixed": 1, "for": 3}}], 1.0, {})
    before = B.sward
    f.hit(A, B, 0.5, "cold", E.Art("x", 0.5, 0.03, 3.0))
    check("a held ward loses nothing", abs(B.sward - before) < 1e-9)
    f.add_stacks(B, A, "ice", 4, 8.0, buff=False)
    hpA = A.hp
    f.do(B, e, [{"release_ward": {"dtype": "cold", "more_per_stack": 0.04, "consume": "ice"}}], 1.0, {})
    check("release: the ward ends, the Ice is consumed and the foe is hit", B.sward == 0 and A.count(A.debuffs, "ice") == 0
          and A.hp < hpA, "%s %s %s" % (B.sward, A.count(A.debuffs, "ice"), hpA - A.hp))
    check("the peak stays after a release", f.read(B, "own.ward_peak") > 0)


def t_soul_reflect():   # Effects rule 6, Reflect a soul art (W2, 2026-11-26)
    f, A, B = setup(b=dummy(effects=[{"id": "st", "on": "soul_taken", "do": [{"counter": {"id": "n", "add": 1}}]}],
                            counters=[{"id": "n"}]))
    soul = E.Art("gaze", 0.0, 0.03, 3.0, soul_pct=0.05)
    f.do(B, {"id": "m", "on": "fight_start"}, [{"mod": {"soul_reflect": 1}}], 1.0, {})
    hpA, hpB = A.hp, B.hp
    f.soul_hit(A, B, soul)
    check("a reflected soul art does nothing to the reflector", B.hp == hpB, "%s" % (hpB - B.hp))
    check("its caster takes Cold damage", A.hp < hpA, "%s" % (hpA - A.hp))
    check("soul_taken is raised on the reflector", B.counters["n"] == 1)
    f.soul_hit(A, B, soul)
    check("the charge is spent: the next soul art lands", B.hp < hpB and B.counters["n"] == 2)


def t_curse_reflect():   # Effects rule 6, Reflect a curse (A Fair Copy, 2026-11-28)
    # 1. Incoming curse reflects onto caster with src=reflector, fires status_applied on reflector, consumes charge
    seen_a = {"id": "sa", "on": "status_applied", "do": [{"counter": {"id": "app", "add": 1}}]}
    seen_b = {"id": "sb", "on": "status_applied", "do": [{"counter": {"id": "app", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[seen_a], counters=[{"id": "app"}]),
                    b=dummy(effects=[seen_b], counters=[{"id": "app"}]))
    f.do(B, {"id": "m", "on": "fight_start"}, [{"mod": {"curse_reflect": 1}}], 1.0, {})
    f.apply_status(A, B, {"id": "heavy_breath", "dur": 3})
    check("curse_reflect: curse does not land on reflector", "heavy_breath" not in B.statuses)
    check("curse_reflect: curse lands on caster with src=reflector",
          "heavy_breath" in A.statuses and A.statuses["heavy_breath"]["src"] is B, str(A.statuses))
    check("curse_reflect: status_applied fires on reflector, not original caster",
          B.counters["app"] == 1 and A.counters["app"] == 0, "%s %s" % (A.counters, B.counters))
    # 2. Second curse lands on B normally
    f.apply_status(A, B, {"id": "sundered", "dur": 3})
    check("curse_reflect: charge spent, second curse lands on B",
          "sundered" in B.statuses and B.statuses["sundered"]["src"] is A)
    # 3. Non-curse tick (bleed) does NOT consume charge
    f, A, B = setup()
    f.do(B, {"id": "m", "on": "fight_start"}, [{"mod": {"curse_reflect": 1}}], 1.0, {})
    f.apply_status(A, B, {"id": "bleed", "stacks": 2})
    check("curse_reflect: tick status lands on B without spending charge",
          "bleed" in B.statuses and "bleed" not in A.statuses and len(B.curse_charges) == 1)
    # 4. Self-curse does NOT reflect or spend charge
    f.apply_status(B, B, {"id": "sundered", "dur": 3})
    check("curse_reflect: self-curse lands on B without spending charge",
          "sundered" in B.statuses and len(B.curse_charges) == 1)
    # 5. Mutual curse_reflect does NOT bounce back; A keeps its own charge
    f, A, B = setup()
    f.do(A, {"id": "ma", "on": "fight_start"}, [{"mod": {"curse_reflect": 1}}], 1.0, {})
    f.do(B, {"id": "mb", "on": "fight_start"}, [{"mod": {"curse_reflect": 1}}], 1.0, {})
    f.apply_status(A, B, {"id": "heavy_breath", "dur": 3})
    check("curse_reflect: mutual reflect lands once on A without bouncing, A keeps charge",
          "heavy_breath" in A.statuses and "heavy_breath" not in B.statuses
          and len(B.curse_charges) == 0 and len(A.curse_charges) == 1,
          "%s %s %s %s" % (A.statuses, B.statuses, A.curse_charges, B.curse_charges))
    # 6. Timed curse_reflect expires after `for` seconds
    f, A, B = setup()
    f.do(B, {"id": "mt", "on": "fight_start"}, [{"mod": {"curse_reflect": 1, "for": 2.0}}], 1.0, {})
    f.t = 2000
    f.apply_status(A, B, {"id": "sundered", "dur": 3})
    check("curse_reflect: expired timed charge does not reflect",
          "sundered" in B.statuses and "sundered" not in A.statuses and len(B.curse_charges) == 0)


def t_end_meters():   # Side.end_meters() / Fight.run() meters_a & meters_b parity with FighterEnd.meters
    eff = {"id": "m", "on": "fight_start", "do": [{"meter": {"id": "playing_past_the_break", "success": [], "failure": []}}]}
    a = dummy(effects=[eff], meters={"playing_past_the_break": {"start": 0.5, "p": 0.3}})
    b = dummy(effects=[eff], meters={"playing_past_the_break": {"start": 0.8, "p": 0.3}})
    res = E.Fight(a, b, seed=1, order="fixed").run()
    check("end_meters: meters_a advances 0.5 + 0.3 -> 0.8",
          abs(res["meters_a"].get("playing_past_the_break", -1) - 0.8) < 1e-9
          and res["meters_a"] == res["A"].end_meters(), str(res["meters_a"]))
    check("end_meters: meters_b wraps 0.8 + 0.3 -> 0.1",
          abs(res["meters_b"].get("playing_past_the_break", -1) - 0.1) < 1e-9
          and res["meters_b"] == res["B"].end_meters(), str(res["meters_b"]))


def t_diagram_always():   # Formations rule 9 (a-formation-that-walks): mf-carried-array sets diagram_always
    import fight as F
    F._library()
    pieces = ["mf-loom-of-letters-seal", "mf-carried-array-flag", "mf-paid-shield"]
    d2 = F.expand_library({"name": "t2", "realm": "ket_dan", "layers": [40, 40, 40, 20, 10], "arts": [], "items": pieces[:2]})
    b2 = F.to_build(d2, 2, [], "t2")
    check("diagram_always: 2 pieces of mf-carried-array stays False", not b2.diagram_always)
    d3 = F.expand_library({"name": "t3", "realm": "ket_dan", "layers": [40, 40, 40, 20, 10], "arts": [], "items": pieces})
    b3 = F.to_build(d3, 2, [], "t3")
    check("diagram_always: full 3-piece mf-carried-array sets True", bool(b3.diagram_always))


def t_decoy_struck():   # Effects rule 6, Avoid a hit: decoy {n} and decoy_struck (W3, 2026-11-26)
    f, A, B = setup(b=dummy(effects=[{"id": "d", "on": "decoy_struck", "do": [{"stacks": {"el": "ice", "n": 2, "for": 8, "side": "foe"}}]}]))
    f.do(B, {"id": "g", "on": "art_fired"}, [{"decoy": {"n": 1}}], 1.0, {})
    hpB = B.hp
    f.hit(A, B, 1.0, "cold", E.Art("x", 1.0, 0.03, 3.0))
    check("the decoy takes the hit", B.hp == hpB and B.decoys == 0)
    check("decoy_struck lays 2 Ice stacks on the striker", A.count(A.debuffs, "ice") == 2, str(A.count(A.debuffs, "ice")))


def t_live_stack_dur():   # the live stack_dur mod (W4, 2026-11-26; Master's Road)
    eff = {"id": "md", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
           "do": [{"mod": {"stack_dur": 100, "element": "ice", "kind": "debuff"}}]}
    f, A, B = setup(a=dummy(effects=[eff]))
    f.add_stacks(A, B, "ice", 1, 4.0, buff=False)
    plain = B.debuffs[-1][2] - f.t
    f.do(A, {"id": "w", "on": "always"}, [{"ward_grow": {"share": 0.1, "of": "hp"}}], 1.0, {})
    f.add_stacks(A, B, "ice", 1, 4.0, buff=False)
    held = B.debuffs[-1][2] - f.t
    check("Ice laid while the ward holds lasts twice as long", held == 2 * plain, "%s %s" % (plain, held))
    f.add_stacks(A, B, "fire", 1, 4.0, buff=False)
    check("another element keeps its time", B.debuffs[-1][2] - f.t == plain)


def t_move_own_debuffs():   # Move the Sickness (2026-11-26)
    f, A, B = setup()
    f.add_stacks(B, A, "fire", 3, 8.0, buff=False)
    f.t = 1000
    f.add_stacks(B, A, "wood", 4, 8.0, buff=False)
    f.apply_status(B, A, {"id": "sundered", "stacks": 2})
    A.qi = A.qi_max()
    f.move_own_debuffs(A, 0.005)
    check("all moved to the foe as A's own, with their time", A.count(A.debuffs, "fire") == 0 and B.count(B.debuffs, "fire") == 3
          and B.count(B.debuffs, "wood") == 4 and B.debuffs[0][3] is A and B.debuffs[0][2] == 8000 and B.st("sundered") == 2
          and "sundered" not in A.statuses, str(B.debuffs))
    check("each stack paid 0.5 % of maximum linh luc (9 stacks)", abs(A.qi - A.qi_max() * (1 - 9 * 0.005)) < 1e-9)
    f, A, B = setup()
    f.add_stacks(B, A, "fire", 3, 8.0, buff=False)
    f.t = 1000
    f.add_stacks(B, A, "wood", 4, 8.0, buff=False)
    A.qi = A.qi_max() * 0.005 * 5
    f.move_own_debuffs(A, 0.005)
    check("it stops at the first stack it cannot pay for: the oldest 3 Fire, then 2 of 4 Wood",
          B.count(B.debuffs, "fire") == 3 and B.count(B.debuffs, "wood") == 2 and A.count(A.debuffs, "wood") == 2, str(B.debuffs))
    f, A, B = setup()
    for sid in ("sundered", "exposed", "withering"):
        f.apply_status(A, B, {"id": sid})
    f.apply_status(B, A, {"id": "heavy_breath"})
    A.qi = A.qi_max()
    f.move_own_debuffs(A, 0.005)
    check("a curse with no free slot on the foe stays", "heavy_breath" in A.statuses and "heavy_breath" not in B.statuses)


def t_root_gates():   # requires.root_has / root_lacks (2026-11-26; Bronze Answers, Dawn Call)
    import fight as F
    arts_lib, _ = F._library()
    aid = sorted(arts_lib)[0]
    old = arts_lib[aid].get("requires")
    try:
        build = lambda pur: F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [{"lib": aid}], "purity": pur})
        arts_lib[aid]["requires"] = {"root_lacks": "thunder"}
        check("root_lacks thunder: a Metal root slots it", [a["id"] for a in build({"metal": 40})["arts"]] == [aid])
        d = build({"metal": 40, "thunder": 20})
        check("a Thunder root does not, and the build says why", d["arts"] == [] and any("without thunder" in u for u in d.get("unmodelled", [])),
              str(d.get("unmodelled")))
        arts_lib[aid]["requires"] = {"root_has": "light"}
        check("root_has light needs a Light root", build({"light": 30})["arts"] != [] and build({"fire": 30})["arts"] == [])
    finally:
        if old is None:
            arts_lib[aid].pop("requires", None)
        else:
            arts_lib[aid]["requires"] = old


# ---- world-depth Stage 5 slice 7 (2026-11-26): kept request tags (Combat rule 12, AC-CB-104)
def t_request_tags():
    trib = {"id": "t", "on": "always", "if": [{"read": "tag.tribulation", "op": ">=", "value": 1}], "do": [{"mod": {"block": 7}}]}
    f = E.Fight(dummy(effects=[trib]), dummy(), seed=3, tags=("tribulation", "own_abode", "vein"))
    check("tribulation is kept and read; place tags are not kept", f.tags == {"tribulation"} and f.mod(f.A, "block") == 7, str(f.tags))
    g = E.Fight(dummy(effects=[trib]), dummy(), seed=3)
    check("with no tag the rule sees nothing", g.mod(g.A, "block") == 0)


# ---- world-depth Stage 5 slice 5 (2026-11-26): the duel readings (Combat rule 25, Formulas L, its Example)
def t_readings():
    f, A, B = setup()
    r = lambda s, k: f.read(s, "own." + k)
    check("at the start nothing has acted: not Composed yet, nor Pressing", r(A, "composed") == 0 and r(A, "pressing") == 0)
    f.t = 2000
    check("Composed from 2 s with no act", r(A, "composed") == 1)
    f.t = 3100
    A.t_act = 3100                      # a damaging art at 3.100 s (as the act loop sets it)
    f.t = 4000
    check("3.1-5.1 s: neither Composed nor Pressing (a damaging art is not a move)", r(A, "composed") == 0 and r(A, "pressing") == 0)
    check("its foe reads foe_pressed until 4.099 s", r(B, "foe_pressed") == 1)
    f.t = 4100
    check("and not from 4.100 s", r(B, "foe_pressed") == 0)
    f.t = 5600
    check("Composed from 5.100 s; composed_time 0.5 at 5.600 s", r(A, "composed") == 1 and abs(r(A, "composed_time") - 0.5) < 1e-9)
    f.t = 6000
    A.t_act = A.t_move = 6000          # an evade at 6.000 s
    f.t = 6999
    check("the evade: Pressing until 6.999 s, not Composed", r(A, "pressing") == 1 and r(A, "composed") == 0)
    f.t = 7000
    check("Pressing ends at 7.000 s", r(A, "pressing") == 0)
    check("since_act 1.0 s", abs(r(A, "since_act") - 1.0) < 1e-9)


def t_reading_stances():
    states = [{"id": "still", "tags": ["composed"], "mods": {}}, {"id": "mist", "tags": ["field"], "mods": {}}]
    f, A, B = setup(a=dummy(states=states))
    f.t = 1000
    A.t_act = 1000
    f.do(A, {"id": "s", "on": "always", "do": []}, [{"state": {"set": "still"}}], 1.0, {})
    f.t = 1500
    check("a composed stance: Composed at once, composed_time from its start", f.read(A, "own.composed") == 1
          and abs(f.read(A, "own.composed_time") - 0.5) < 1e-9)
    f.do(A, {"id": "s", "on": "always", "do": []}, [{"state": {"set": "mist"}}], 1.0, {})
    check("a field stance: field_up", f.read(A, "own.field_up") == 1 and f.read(B, "own.field_up") == 0)


def t_broken_wounded():
    f, A, B = setup(b=dummy(ward_pts=0, block=0))
    f.event_trace_enable(True)
    seen = lambda: [(ev["side"], ev["event"]) for ev in f.get_event_trace() if ev["event"] in ("broken", "wounded")]
    B.hp = 0.3 * B.hp_max
    f.hit(A, B, 0.01, "phys", None)
    check("above 25 %: nothing", seen() == [])
    B.hp = 0.26 * B.hp_max
    f.hit(A, B, 2.0, "phys", None)
    check("the crossing: B is Wounded and A has Broken it", seen() == [("B", "wounded"), ("A", "broken")], str(seen()))
    check("read as broken (A) and wounded (B)", f.read(A, "own.broken") == 1 and f.read(B, "own.wounded") == 1)
    B.hp = 0.5 * B.hp_max
    B.hp = 0.1 * B.hp_max
    f.hit(A, B, 0.01, "phys", None)
    check("once a fight", len(seen()) == 2)


# ---- world-depth Stage 5 slice 4 (2026-11-26): Light, companion tags, talisman stacks held fast
def t_light():
    lost = []
    for resist in ({}, {"light": 300.0}):
        f, A, B = setup(b=dummy(ward_pts=0, block=0, resist=resist))
        hp = B.hp
        f.hit(A, B, 1.0, "light", E.Art("dawn", 1.0, 0.05, 3.0, element="light", dtype="light"))
        lost.append(hp - B.hp)
    check("a Light hit lands, and Light resistance cuts it", lost[0] > 0 and lost[1] < lost[0], str(lost))


def t_companion_tags():
    count = {"id": "c", "on": "hit_landed", "filter": {"tags": ["crane"]}, "do": [{"counter": {"id": "crane_hits", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[count], counters=[{"id": "crane_hits"}],
                            companions=[{"c": 0.3, "dtype": "phys", "cd": 1.0, "tags": ["crane", "bird"]},
                                        {"c": 0.3, "dtype": "phys", "cd": 1.0}]))
    f.t = 1000
    A.comp_ready = [1000, 1000]
    f.act(A)
    check("only the crane companion's hit carries crane", A.counters["crane_hits"] == 1.0, str(A.counters["crane_hits"]))


def t_talisman_fast():
    fast = {"id": "rain", "on": "always", "do": [{"mod": {"talisman_fast": 1}}]}
    for has, want in ((True, 3), (False, 0)):
        f, A, B = setup(a=dummy(effects=[fast] if has else []), b=dummy(ward_pts=0, block=0))
        f.hit(A, B, 0.01, "phys", E.Art("ink", 0.01, 0.05, 3.0, element="fire", debuff=(3, 10.0), tags=("talisman",)))
        f.hit(A, B, 0.01, "phys", E.Art("palm", 0.01, 0.05, 3.0, element="wood", debuff=(2, 10.0)))
        f.cleanse(B, 10)
        check("talisman stacks: %s" % ("held fast through a cleanse" if has else "cleansed without the Effect"),
              B.count(B.debuffs, "fire") == want and B.count(B.debuffs, "wood") == 0, str(B.debuffs))


# ---- world-depth Stage 5 slice E (2026-11-26): escape (Combat rule 10, Formulas I)
class _Roll:
    """A random stream that returns fixed values, and fails the test if drawn when it must not be."""
    def __init__(self, *vals):
        self.vals = list(vals)

    def random(self):
        if not self.vals:
            raise AssertionError("an escape roll was drawn when none was expected")
        return self.vals.pop(0)


def _escape_fight(e_art=0.55, a_kw=None, b_kw=None):
    run = E.Art("run", 0.0, 0.01, 4.0, escape=e_art, tags=("escape", "movement"))
    f, A, B = setup(a=dummy(arts=[run], **(a_kw or {})), b=dummy(**(b_kw or {})))
    f.t = 3000
    A.ready = [3000]
    f.act(A)
    return f, A, B


def t_escape():
    f, A, B = _escape_fight()
    check("an escape art opens a 1 s channel", A.channel_until == 4000)
    A.ready = [3000]
    f.act(A)
    check("one channel at a time: a ready escape art waits", A.fired[0] == 1, str(A.fired))
    f.event_trace_enable(True)
    f.rng_set_rolls([0.5], strict=True)
    f.t = 4000
    f.escape_rolls()
    check("p 0.55 against a draw of 0.5: it flees", A.fled and A.channel_until is None)
    f, A, B = _escape_fight(b_kw={"effects": [{"id": "l", "on": "always", "do": [{"mod": {"lock": 1}}]}]})
    f.event_trace_enable(True)
    f.rng_set_rolls([0.5], strict=True)
    f.t = 4000
    f.escape_rolls()
    failed = [ev["side"] for ev in f.get_event_trace() if ev["event"] == "escape_failed"]
    check("a locking pursuer: p 0.40, the draw of 0.5 fails and raises escape_failed", not A.fled and failed == ["A"])
    f, A, B = _escape_fight(a_kw={"realm": 2})
    f.rng_set_rolls([0.62], strict=True)
    f.t = 4000
    f.escape_rolls()
    check("one realm above the pursuer: p 0.65", A.fled)
    f, A, B = _escape_fight(e_art=2.0)
    f.rng_set_rolls([0.96], strict=True)
    f.t = 4000
    f.escape_rolls()
    check("p is capped at 0.95", not A.fled)
    f, A, B = _escape_fight()
    f.apply_status(B, A, {"id": "bound", "dur": 2})
    d0 = f.rng_draws()
    f.rng_set_rolls([], strict=True)
    f.t = 4000
    f.escape_rolls()
    check("Bound: the escape fails with no draw", not A.fled and f.rng_draws() == d0 and not f.rng_underrun())
    f, A, B = _escape_fight()
    A.hp = 0.0
    d0 = f.rng_draws()
    f.rng_set_rolls([], strict=True)
    f.t = 4000
    f.escape_rolls()
    check("a side at 0 health does not flee", not A.fled and f.rng_draws() == d0 and not f.rng_underrun())


def t_escape_result():
    run = E.Art("run", 0.0, 0.01, 2.0, escape=0.95, tags=("escape",))
    f = E.Fight(dummy(arts=[run]), dummy(), seed=3)
    f.rng_set_rolls([0.0] * 50)
    r = f.run()
    check("a successful escape ends the fight in flight, no winner", r["win"] == "flight" and f.A.fled, r["win"])
    f = E.Fight(dummy(arts=[run]), dummy(), seed=3)
    f.rng_set_rolls([0.0] * 50)
    f.B.hp = 0.0
    f.t = 2000
    f.A.ready = [2000]
    f.act(f.A)
    f.t = 3000
    f.escape_rolls()
    check("fleeing while the foe is at 0 health is a win", f.A.fled and f.B.hp <= 0)


# ---- world-depth Stage 5 slice 2c (2026-11-26): the extended last act (Effects rule 11, The Fifteenth Layer)
_PINE = {"id": "pine", "on": "down", "do": [{"last_act_window": {
    "seconds": 6, "every": 1.0, "spend": "waves", "hits": [{"c": 0.4, "dtype": "phys"}, {"c": 0.4, "dtype": "cold"}]}}]}


def t_last_act_window():
    f, A, B = setup(a=dummy(effects=[_PINE], counters=[{"id": "waves"}]), b=dummy(ward_pts=0, block=0))
    A.counters["waves"] = 3.0
    f.t = 10000
    A.hp = -5.0
    f.defeat_check()
    check("the window opens: not Down yet", A.window is not None and not A.down)
    check("it cannot be struck or healed", f.hit(B, A, 1.0, "phys", None) == 0.0 and (f.heal(A, 50.0) or A.hp) == -5.0)
    hp = B.hp
    f.t = 11000
    f.act(A)
    check("one round of its banked waves fires a second", B.hp < hp and A.counters["waves"] == 2.0)
    f.t = 13000
    f.act(A)
    f.defeat_check()
    check("the bank runs dry: the side is Down", A.counters["waves"] == 0.0 and A.down)
    # the foe goes Down within the window: a draw
    f, A, B = setup(a=dummy(effects=[_PINE], counters=[{"id": "waves"}]))
    A.counters["waves"] = 9.0
    A.hp = -1.0
    f.defeat_check()
    f.t = 2000
    B.hp = -1.0
    f.defeat_check()
    check("the foe goes Down inside the window: both Down, a draw", A.down and B.down)
    # the window ends on time with waves left, and opens only once
    f, A, B = setup(a=dummy(effects=[_PINE], counters=[{"id": "waves"}]))
    A.counters["waves"] = 99.0
    A.hp = -1.0
    f.defeat_check()
    for t in range(1000, 7001, 1000):
        f.t = t
        f.act(A)
    f.defeat_check()
    check("six rounds in 6 s, then Down", A.down and A.counters["waves"] == 93.0, str(A.counters["waves"]))
    # a refusal comes first
    refuse = {"id": "r", "on": "down", "do": [{"refuse_down": True}]}
    f, A, B = setup(a=dummy(effects=[refuse, _PINE], counters=[{"id": "waves"}], refusals=1))
    A.counters["waves"] = 3.0
    A.hp = -1.0
    f.defeat_check()
    check("a refusal holds it up first; no window", A.window is None and not A.down and A.hp > 0)


# ---- world-depth Stage 5 slice 2b (2026-11-26): tick to heal (Bitter Medicine) and upkeep on a self-counter
def t_tick_to_heal():
    bitter = {"id": "bm", "on": "always", "if": [{"read": "own.debuff.wood", "op": "<", "value": 10}],
              "do": [{"mod": {"tick_to_heal": 50, "element": "wood"}}]}
    f, A, B = setup(b=dummy(effects=[bitter], ward_pts=0, block=0))
    B.hp = B.hp_max - 100.0
    got = f.tick(A, B, 40.0, "chaos", "wood")
    check("a Poison tick deals nothing and heals half of it", got == 0.0 and abs(B.hp - (B.hp_max - 80.0)) < 1e-9, str(B.hp_max - B.hp))
    hp = B.hp
    f.tick(A, B, 40.0, "fire", "fire")
    check("a Burn tick still hurts", B.hp < hp)
    B.debuffs.append(["wood", 10, None, A, None])
    hp = B.hp
    f.tick(A, B, 40.0, "chaos", "wood")
    check("at 10 Poison stacks the tick hurts as usual", B.hp < hp)
    B.debuffs.clear()
    f.apply_status(A, B, {"id": "withering"})
    hp = B.hp
    f.tick(A, B, 40.0, "chaos", "wood")
    check("it counts as healing: Withering halves it", abs((B.hp - hp) - 10.0) < 1e-9, str(B.hp - hp))


def t_upkeep():
    f, A, B = setup(a=dummy(counters=[{"id": "ward", "upkeep": {"pool": "qi", "per_stack": 0.1}}]))
    A.counters["ward"] = 3.0
    A.qi = 0.35 * A.qi_max()
    f.upkeep(A, "ward", A.counter_def["ward"]["upkeep"])
    check("upkeep: 3 stacks at 10 % each are paid in full", A.counters["ward"] == 3.0 and abs(A.qi - 0.05 * A.qi_max()) < 1e-9)
    A.qi = 0.25 * A.qi_max()
    f.upkeep(A, "ward", A.counter_def["ward"]["upkeep"])
    check("upkeep: only 2 can be paid, the third ends", A.counters["ward"] == 2.0 and abs(A.qi - 0.05 * A.qi_max()) < 1e-9, str(A.counters["ward"]))
    f, A, B = setup(a=dummy(counters=[{"id": "stele", "each_for": 9, "upkeep": {"pool": "qi", "per_stack": 0.1}}]))
    f.t = 1000
    A.counter_times["stele"] = [5000, 3000, 4000]
    A.qi = 0.15 * A.qi_max()
    f.upkeep(A, "stele", A.counter_def["stele"]["upkeep"])
    check("upkeep on charges: the ones nearest their end go first", A.counter_times["stele"] == [5000], str(A.counter_times["stele"]))
    f, A, B = setup(a=dummy(counters=[{"id": "blood", "upkeep": {"pool": "hp", "per_stack": 0.5}}]))
    A.counters["blood"] = 3.0
    f.upkeep(A, "blood", A.counter_def["blood"]["upkeep"])
    check("upkeep in health never goes below pay_keep_health", A.counters["blood"] == 1.0 and A.hp >= E.K["pay_keep_health"], "%s %s" % (A.counters["blood"], A.hp))


# ---- world-depth Stage 5 slice 2a (2026-11-26): Effects Status Catalogue rows Off Guard, Bound, Charmed, Drunk, Sleep
def _hits_landed(f, A, B, n, kind="art"):
    landed = 0
    for _ in range(n):
        hp = B.hp
        f.hit(A, B, 0.01, "phys", None, kind=kind)
        landed += B.hp < hp
        B.hp = B.hp_max
    return landed


def t_off_guard():
    f, A, B = setup(b=dummy(evade=0.4, ward_pts=0, block=0))
    f.apply_status(A, B, {"id": "off_guard", "dur": 2})
    check("Off Guard: every hit lands against 40 % evade", _hits_landed(f, A, B, 40) == 40)
    check("Off Guard lasts its 2 s", B.statuses["off_guard"]["until"] == f.t + 2000)
    f, A, B = setup(b=dummy(evade=0.4, ward_pts=0, block=0))
    check("without it some hits are evaded", _hits_landed(f, A, B, 40) < 40)


def t_bound():
    f, A, B = setup()
    f.apply_status(A, B, {"id": "bound", "dur": 2})
    u = B.statuses["bound"]["until"]
    f.t = 500
    f.apply_status(A, B, {"id": "bound", "dur": 2})
    check("Bound holds; a recast while it runs does nothing (stacking None)", B.st("bound") == 1 and B.statuses["bound"]["until"] == u)


def t_drunk():
    f, A, B = setup(b=dummy(ward_pts=0, block=0))
    f.apply_status(A, B, {"id": "drunk"})
    f.t = 1000
    f.apply_status(A, B, {"id": "drunk"})
    check("Drunk: no stack cap, 2 stacks", B.st("drunk") == 2)
    check("Drunk: 8 % slower timers per stack", abs(f.slow(B) - 1.16) < 1e-12, str(f.slow(B)))
    f.t = 3000
    f.pulse(B)
    check("Drunk: the first stack ends on its own time, the second keeps its own", B.st("drunk") == 1, str(B.st("drunk")))
    f.t = 4000
    f.pulse(B)
    check("Drunk: gone when its last stack ends", "drunk" not in B.statuses)
    # aim: 3 stacks on the attacker raise the foe's evade chance by 30 points (from 0)
    f, A, B = setup(b=dummy(ward_pts=0, block=0))
    for _ in range(3):
        f.apply_status(B, A, {"id": "drunk"})
    got = _hits_landed(f, A, B, 400)
    check("Drunk 3: about 30 % of the drunk side's hits miss", 240 <= got <= 320, str(got))
    # Water parts at 3 stacks
    f, A, B = setup(b=dummy(ward_pts=0, block=0))
    f.plog = []
    water = E.Art("w", 1.0, 0.05, 3.0, element="water")
    f.hit(A, B, 1.0, "phys", water)
    for _ in range(3):
        f.apply_status(A, B, {"id": "drunk"})
    f.hit(A, B, 1.0, "phys", water)
    f.hit(A, B, 1.0, "phys", E.Art("m", 1.0, 0.05, 3.0, element="metal"))
    seen = [r[5] for r in f.plog if r[0] == "hit"]
    check("Drunk 3: Water parts deal 10 % more, others do not", abs(seen[1] / seen[0] - 1.10) < 1e-9 and abs(seen[2] / seen[0] - 1.0) < 1e-9,
          "%s" % [round(x / seen[0], 4) for x in seen])


def t_charmed():
    arts = [E.Art("cut", 1.0, 0.01, 2.0), E.Art("mend", 0.0, 0.01, 2.0, heal=0.05)]
    f, A, B = setup(a=dummy(arts=list(arts)), b=dummy(arts=list(arts)))
    f.t = 5000
    A.ready = [f.t, f.t]
    B.ready = [f.t, f.t]
    f.apply_status(A, B, {"id": "charmed"})
    check("Charmed lasts 2 s", B.statuses["charmed"]["until"] == 7000)
    f.act(B)
    check("Charmed: the target's arts all wait", B.fired == [0, 0], str(B.fired))
    f.act(A)
    check("the charmer is held: its damaging art waits, its heal fires", A.fired == [0, 1], str(A.fired))
    f.tick(A, B, 5.0, "fire", "burn")
    check("a tick does not end Charmed", B.st("charmed") == 1)
    f.hit(A, B, 0.01, "phys", None, kind="companion")
    check("the charmer's companion hit does not end it", B.st("charmed") == 1)
    f.hit(A, B, 0.01, "phys", None, kind="trigger", trig=True)
    check("the charmer's free hit ends it, and the lockout starts", B.st("charmed") == 0 and B.lockouts["charmed"] == f.t + 10000)
    f.act(B)
    check("freed, the target fires again", B.fired[0] == 1, str(B.fired))
    f, A, B = setup(b=dummy(timer_resist=50))
    f.apply_status(A, B, {"id": "charmed"})
    check("timer resistance 50 shortens Charmed to 1 s", B.statuses["charmed"]["until"] == f.t + 1000)
    f, A, B = setup(b=dummy(arts=[E.Art("x", 1.0, 0.05, 4.0)]))
    f.do(A, {"id": "d", "on": "always", "do": []}, [{"timer": {"side": "foe", "by": 0.2}}], 1.0, {})
    f.apply_status(A, B, {"id": "charmed"})
    check("the delay falloff halves Charmed after a delay (1 s)", B.statuses["charmed"]["until"] == f.t + 1000)


def t_sleep():
    arts = [E.Art("cut", 1.0, 0.01, 2.0)]
    f, A, B = setup(b=dummy(arts=list(arts), ward_pts=0, block=0))
    f.t = 5000
    B.ready = [4000]          # already ready: it must wait too
    B.basic_ready = 5500
    f.apply_status(A, B, {"id": "sleep"})
    check("Sleep: the clock stops 3 s, a ready art included", B.ready[0] == 8000 and B.basic_ready == 8500, "%d %d" % (B.ready[0], B.basic_ready))
    check("Sleep lasts 3 s", B.statuses["sleep"]["until"] == 8000)
    f.act(B)
    check("asleep, nothing fires", B.fired == [0])
    f.tick(A, B, 5.0, "fire", "burn")
    check("a tick does not wake it", B.st("sleep") == 1)
    B.hp = B.hp_max
    A.basic_ready = f.t
    f.act(A)
    check("the sleeper's caster is held (its basic attack does not hit)", B.hp == B.hp_max)
    f.t = 6000
    B.basic_ready = 9000      # set during the sleep: the wake must not pull it back
    f.plog = []
    f.hit(A, B, 1.0, "phys", None, kind="companion")
    check("a companion hit wakes it, and the lockout starts", B.st("sleep") == 0 and B.lockouts["sleep"] == 6000 + 6000)
    check("the unused 2 s come back to the timers the stop moved", B.ready[0] == 6000, str(B.ready[0]))
    check("a timer set during the sleep keeps its time", B.basic_ready == 9000, str(B.basic_ready))
    f.hit(A, B, 1.0, "phys", None, kind="companion")
    seen = [r[5] for r in f.plog if r[0] == "hit"]
    check("the waking hit deals 20 % less", abs(seen[0] / seen[1] - 0.8) < 1e-9, str(seen[0] / seen[1]))
    f, A, B = setup(b=dummy(arts=list(arts)))
    f.apply_status(A, B, {"id": "sleep"})
    f.t = 3000
    f.pulse(B)
    check("Sleep ends on its own after 3 s, with nothing given back", "sleep" not in B.statuses)


def t_pieces():          # AC-CD-82
    f, A, B = setup(b=dummy(ward_pts=0, block=0, shields=[E.Shield(size=300 / (26 * E.U[0] * 1.053), pieces=3)]))
    B.wshields[0]["left"] = 300.0
    hp0 = B.hp
    f.defend(A, B, 250.0, "phys", None, {}, is_tick=False)
    check("AC-CD-82 one piece soaks 100, 150 moves on", abs((hp0 - B.hp) - 150) < 1e-6, str(hp0 - B.hp))


def t_bypass():          # AC-CD-80
    f, A, B = setup(b=dummy(ward_pts=0, block=0, shields=[E.Shield(size=1.0)]))
    art = E.Art("b", bypass=0.6)
    hp0 = B.hp
    f.defend(A, B, 100.0, "phys", art, {}, is_tick=False)
    check("AC-CD-80 bypass capped at 50 %", abs((hp0 - B.hp) - 50) < 1e-6, str(hp0 - B.hp))


def t_crossing():        # AC-CD-83
    f, A, B = setup()
    B.hp = B.hp_max - 100
    f.apply_status(A, B, {"id": "withering", "crossing": True})
    hp0 = B.hp
    f.heal(B, 40)
    check("AC-CD-83 Crossing the Line: 40 heal -> 20 damage", abs((hp0 - B.hp) - 20) < 1e-6, str(hp0 - B.hp))


def t_soul_part():       # AC-CB-90
    f, A, B = setup(b=dummy(ward_pts=0, block=0, soul_res=50))
    art = E.Art("s", c=2.0, soul_part=0.3)
    hp0 = B.hp
    f.rng_set_rolls([0.99] * 10)   # no evade, no crit
    f.hit(A, B, 2.0, "phys", art)
    D = E.U[0] * 2.0 * A.b.M
    expect = D * 0.7 + D * 0.3 / 1.5
    check("AC-CB-90 added Soul part meets soul resistance only", abs((hp0 - B.hp) - expect) < 1e-6,
          "%.3f vs %.3f" % (hp0 - B.hp, expect))


def t_ward_bill():       # AC-CD-84
    f, A, B = setup(a=dummy(ward_bill_pct=30))
    q0 = B.qi
    f.defend(A, B, 100.0, "phys", None, {}, is_tick=False)
    bill = q0 - B.qi
    f2, A2, B2 = setup()
    q1 = B2.qi
    f2.defend(A2, B2, 100.0, "phys", None, {}, is_tick=False)
    check("AC-CD-84 ward_bill_pct 30 -> bill x1.3", abs(bill / (q1 - B2.qi) - 1.3) < 1e-6)


def t_stagnation():
    f, A, B = setup()
    B.qi = 0
    f.pulse(B)
    r0 = B.qi
    f2, A2, B2 = setup()
    for _ in range(100):
        f2.apply_status(A2, B2, {"id": "stagnation"})
    B2.qi = 0
    f2.pulse(B2)
    check("Stagnation 100 stacks halves regeneration", abs(B2.qi / r0 - 0.5) < 1e-6, str(B2.qi / r0))


def t_unknown_action():
    try:
        E.validate(dummy(effects=[{"id": "x", "on": "crit", "do": [{"teleport": {}}]}]))
        ok = False
    except E.EngineError:
        ok = True
    check("unknown action stops the run", ok)


def t_split():           # R23
    f, A, B = setup(a=dummy(arts=[E.Art("rain", 1.2, 0.05, 2.0, split=[0.4, 0.4, 0.4])]))
    f.event_trace_enable(True)
    f.t = A.ready[0]
    f.act(A)
    n = [ev["event"] for ev in f.get_event_trace() if ev["event"] == "hit_landed" and ev["side"] == "A"]
    check("R23 split hit: 3 sub-hits (plus the basic attack)", n.count("hit_landed") >= 3, str(n.count("hit_landed")))


def t_convert():         # art conversion: each part meets its own type's resistance
    f, A, B = setup(b=dummy(ward_pts=0, block=0, resist={"fire": 100}))
    f.rng_set_rolls([0.99] * 10)
    art = E.Art("spark", c=2.0, convert={"to": "fire", "share": 0.4})
    hp0 = B.hp
    f.hit(A, B, 2.0, "phys", art)
    D = E.U[0] * 2.0 * A.b.M
    check("art convert: 60 % Physical full, 40 % Fire at /2", abs((hp0 - B.hp) - (D * 0.6 + D * 0.4 / 2)) < 1e-6)


def t_hp_cost():
    f, A, B = setup(a=dummy(arts=[E.Art("blood", 1.0, 0.04, 3.0, hp_cost=0.1)]))
    f.t = A.ready[0]
    hp0 = A.hp
    f.act(A)
    check("art paid in health: 10 % of health_max", abs((hp0 - A.hp) - 0.1 * A.hp_max) < 1e-6)


def t_charges():
    f, A, B = setup(a=dummy(arts=[E.Art("twin", 1.0, 0.02, 4.0, charges=2)]))
    f.t = A.ready[0]
    f.act(A)
    second = A.ready[0] - f.t
    f.t = A.ready[0]
    f.act(A)
    check("charges: second firing after cooldown_min, then the full cooldown",
          second == 500 and A.ready[0] - f.t == 4000 and A.fired[0] == 2, "%d %d" % (second, A.ready[0] - f.t))


def t_states():          # R29
    st = [{"id": "storm", "mods": {"art_speed": 50}, "suppress": ["slow"]}]
    f, A, B = setup(a=dummy(states=st, arts=[E.Art("slow", 1.0, 0.02, 4.0)]))
    e = {"id": "s", "on": "always", "do": []}
    f.do(A, e, [{"state": {"set": "storm"}}], 1.0, {})
    f.t = A.ready[0]
    f.act(A)
    check("states: mods apply, suppressed art does not fire, state readable",
          f.mod(A, "art_speed") == 50 and A.fired[0] == 0 and f.read(A, "own.state.storm") == 1.0)


def t_summon_echo():
    f, A, B = setup(a=dummy(arts=[E.Art("pal", 1.0, 0.02, 4.0)]), b=dummy(ward_pts=0, block=0))
    f.rng_set_rolls([0.99] * 20)
    e = {"id": "s", "on": "always", "do": []}
    f.do(A, e, [{"summon": {"c": 0.5, "cd": 1.0, "for": 3}}], 1.0, {})
    hp0 = B.hp
    for t in (1000, 2000, 3000, 4000):
        f.t = t
        A.basic_ready = 10 ** 9
        A.ready[0] = 10 ** 9
        f.act(A)
    hits = round((hp0 - B.hp) / (E.U[0] * 0.5 * A.b.M), 3)
    A.last_art = 0
    hp1 = B.hp
    f.do(A, e, [{"fire_art": {"which": "last", "share": 0.5}}], 1.0, {})
    check("summon hits for its duration; fire_art echoes the last art",
          hits == 2.0 and abs((hp1 - B.hp) - E.U[0] * 0.5 * A.b.M) < 1e-6, "summon hits %s" % hits)


def t_or_guard():
    f, A, B = setup()
    g = [{"any": [{"read": "own.hp_share", "op": "<=", "value": 0.5}, {"read": "time", "op": ">=", "value": 10}]}]
    a = f.holds(A, g)
    f.t = 10000
    check("OR-guard: false, then true when one branch holds", (not a) and f.holds(A, g))


def t_cleanse_curses():
    f, A, B = setup()
    for sid in ("sundered", "exposed", "withering"):
        f.apply_status(B, A, {"id": sid})
    e = {"id": "c", "on": "always", "do": []}
    f.do(A, e, [{"cleanse": {"curses": 2}}], 1.0, {})
    check("cleanse 2 curses", len(A.statuses) == 1)


def t_multistep():
    # step 2 needs 3 fire debuff stacks on the foe and consumes them; step 3 needs a Fire art fired within 2 s
    art = E.Art("three-forms", 1.0, 0.02, 2.0, element="fire", tags=("palm",), group="red-sun", steps=[
        {"unlock": [{"read": "foe.debuff.fire", "op": ">=", "value": 3}],
         "pay": [{"consume": {"el": "fire", "side": "foe", "n": 3}}], "c_mult": 2.0},
        {"unlock": [{"read": "own.fired_within.2.group.red-sun", "op": ">=", "value": 1}], "c_mult": 4.0}])
    f, A, B = setup(a=dummy(arts=[art]), b=dummy(ward_pts=0, block=0))
    f.rng_set_rolls([0.99] * 20)
    unit = E.U[0] * A.b.M
    dealt = []
    for t, stacks in ((2000, 0), (4000, 3), (6000, 0), (8000, 0)):
        f.t = t
        if stacks:
            B.debuffs.append(["fire", stacks, 99000, A])
        A.ready[0] = t
        A.basic_ready = 10 ** 9
        hp0 = B.hp
        f.act(A)
        dealt.append(round((hp0 - B.hp) / unit, 3))
    check("multi-step: 1 (no stacks) -> 2 (consumes 3) -> 3 (group fired) -> back to 1",
          dealt == [1.0, 2.0, 4.0, 1.0] and B.count(B.debuffs, "fire") == 0, str(dealt))


def t_empower():
    art = E.Art("dry-strike", 1.0, 0.02, 2.0, empower=[{"if": [{"read": "foe.qi_share", "op": "<=", "value": 0.1}],
                                                       "c_mult": 3.0}])
    f, A, B = setup(a=dummy(arts=[art]), b=dummy(ward_pts=0, block=0))
    f.rng_set_rolls([0.99] * 20)
    unit = E.U[0] * A.b.M
    out = []
    for qi in (1.0, 0.05):
        B.qi = qi * B.qi_max()
        f.t = A.ready[0] = 2000 * (len(out) + 1)
        A.basic_ready = 10 ** 9
        hp0 = B.hp
        f.act(A)
        out.append(round((hp0 - B.hp) / unit, 3))
    check("empower: x3 when the foe's linh luc is dry", out == [1.0, 3.0], str(out))


def t_since():
    f, A, B = setup(a=dummy(arts=[E.Art("a1", 0.5, 0.02, 2.0)]))
    never = f.read(A, "own.since.a1")
    f.t = A.ready[0]
    A.basic_ready = 10 ** 9
    f.act(A)
    f.t += 1500
    check("since.<art>: never, then 1.5 s", never >= 1e8 and abs(f.read(A, "own.since.a1") - 1.5) < 1e-9)


def t_reserved():        # Combat Defence & Healing rule 10: usable linh lực is qi_max x (1 - reserved), costs read qi_max
    f, A, B = setup(a=dummy(reserved=0.25))
    check("reserved 0.25: the fight starts at 75 % of linh lực", abs(A.qi - 0.75 * A.qi_base) < 1e-9, str(A.qi / A.qi_base))
    e = {"id": "g", "on": "always", "do": []}
    f.do(A, e, [{"gain_qi": {"share": 1.0}}], 1.0, {})
    check("reserved 0.25: gains stop at the usable maximum", abs(A.qi - A.qi_use()) < 1e-9 and A.qi_use() < A.qi_max())
    f, A, B = setup(a=dummy(reserved=0.95))
    check("reserved above reserve_cap 0.9 is held at 0.9", abs(A.qi - 0.1 * A.qi_base) < 1e-9)


def t_stack_effect():    # modifiers.md stack_effect_pct, Effects rule 9a
    b = dummy(stack_eff={"fire|debuff": 100})
    base = E.stack_power(dummy(), "fire", "debuff")
    check("stack_effect_pct 100 [hoa, debuff] doubles Fire debuff stacks",
          abs(E.stack_power(b, "fire", "debuff") - 2 * base) < 1e-9)
    check("... and leaves Fire buff stacks and other elements alone",
          abs(E.stack_power(b, "fire", "buff") - base) < 1e-9 and abs(E.stack_power(b, "water", "debuff") - base) < 1e-9)
    b = dummy(stack_eff={"*|*": 50, "fire|*": 10})
    check("unscoped and element-only lines add up (+60 %)", abs(E.stack_power(b, "fire", "buff") - 1.6 * base) < 1e-9)


def t_stack_duration():  # modifiers.md stack_duration_pct
    f, A, B = setup(a=dummy(stack_dur={"fire|debuff": 50}))
    f.add_stacks(A, B, "fire", 2, 6.0, False)
    f.add_stacks(A, A, "fire", 2, 6.0, True)
    check("stack_duration_pct 50 [hoa, debuff]: a 6 s Burn batch lasts 9 s", B.debuffs[-1][2] - f.t == 9000,
          str(B.debuffs[-1][2] - f.t))
    check("... and a Fire buff batch keeps 6 s", A.buffs[-1][2] - f.t == 6000, str(A.buffs[-1][2] - f.t))


def t_extra_wards():     # Combat Defence & Healing rules 5-8: drain, per-hit, reserved and cast wards beside the main ward
    fire = {"id": "veil", "model": "per_hit", "payload": {"fire": 200.0}, "cost": 0.02}
    f, A, B = setup(b=dummy(wards=[fire], ward_pts=0.0))
    q0 = B.qi
    xs = f.extra_wards(B, "fire", False)
    check("per-hit ward: meets a Fire hit and pays its fee", len(xs) == 1 and abs(q0 - B.qi - 0.02 * B.qi_max()) < 1e-9)
    q1 = B.qi
    check("per-hit ward: a second part of the same hit pays no second fee (CD&H rule 6)",
          len(f.extra_wards(B, "fire", False)) == 1 and B.qi == q1)
    check("per-hit ward: meets no Physical part", f.extra_wards(B, "phys", False) == [])
    f.hit_fees = set()                       # a new tick
    q2 = B.qi
    check("per-hit ward: a tick pays one fee and is met (CD&H rule 6: one fee per tick)",
          len(f.extra_wards(B, "fire", True)) == 1 and abs(q2 - B.qi - 0.02 * B.qi_max()) < 1e-9)
    cast = {"id": "shell", "model": "cast", "payload": {"phys": 70.0}, "cost": 0.03, "cooldown": 5.0, "up": 2.0}
    f, A, B = setup(b=dummy(wards=[cast]))
    check("cast ward: down before it is cast", f.extra_wards(B, "phys", False) == [])
    f.cast_wards(B)
    up = f.extra_wards(B, "phys", False)
    f.t += 2500
    f.cast_wards(B)
    check("cast ward: up for its window, then down until its cooldown",
          len(up) == 1 and f.extra_wards(B, "phys", False) == [])
    shield = {"id": "gold", "model": "cast", "payload": {}, "shield": 0.1, "cost": 0.02, "cooldown": 4.0, "up": 3.0}
    f, A, B = setup(b=dummy(wards=[shield]))
    n0 = len(B.wshields)
    f.cast_wards(B)
    check("cast shield: casting adds a bar of 0.1 x qi", len(B.wshields) == n0 + 1
          and abs(B.wshields[-1]["left"] - 0.1 * B.qi_base) < 1e-9)
    f.t += 3500
    f.cast_wards(B)
    check("cast shield: the bar is gone when the window ends", len(B.wshields) == n0)
    res = {"id": "lake", "model": "reserved", "payload": {"all": 50.0}}
    f, A, B = setup(b=dummy(wards=[res]))
    B.qi = 0.0
    check("reserved ward: up even with no linh lực left", len(f.extra_wards(B, "phys", False)) == 1)


def t_parse_ward():      # fight.py parse_ward: ward records in the GDD's own words
    import fight as F
    w, skip = F.parse_ward({"payload": "Fire 240 points", "payment": "drain 0.176", "activation": "standing"})
    check("parse: Fire 240 points, drain 0.176", w["model"] == "drain" and w["payload"] == {"fire": 240.0}
          and w["drain_base"] == 0.176 and not skip)
    w, skip = F.parse_ward({"payload": "shield σ 0.135", "payment": "cast 0.036", "activation": "cast, cooldown 4 s, up 3 s"})
    check("parse: shield σ 0.135, cast, cooldown 4, up 3", w["model"] == "cast" and w["shield"] == 0.135
          and w["cooldown"] == 4.0 and w["up"] == 3.0 and w["cost"] == 0.036)
    w, skip = F.parse_ward({"payload": "block 60, evade +12 pp", "payment": "reserved 0.47"})
    check("parse: block 60 and evade +12 pp both run (evade wards, 2026-11-13)", w["block"] == 60.0
          and w["evade"] == 12.0 and w["reserve"] == 0.47 and not skip, str((w, skip)))
    f, A, B = setup(b=dummy(wards=[{"id": "ev", "model": "reserved", "evade": 40.0, "payload": {}}]))
    B.qi = 0.0
    dodged = sum(f.hit(A, B, 1.0, "phys", None, kind="basic") == 0.0 for _ in range(400))
    check("a reserved evade ward adds its points to evade (40 pp -> the 40 % cap)", 120 < dodged < 200, str(dodged))


def t_refresh_and_hold():   # the refresh action: Fan the Pyre (restart) and Verdict Stands (hold), 2026-11-13
    f, A, B = setup()
    f.add_stacks(A, B, "fire", 3, 6.0, False)
    f.add_stacks(B, B, "fire", 3, 6.0, False)            # a batch someone else laid
    f.t += 4000
    e = {"id": "r", "on": "always", "do": []}
    f.do(A, e, [{"refresh": {"el": "fire"}}], 1.0, {})
    check("refresh: my Burn batch restarts its 6 s at t = 4 s", B.debuffs[0][2] == 10000, str(B.debuffs[0][2]))
    check("refresh: another side's batch is left alone", B.debuffs[1][2] == 6000, str(B.debuffs[1][2]))
    f.do(A, e, [{"refresh": {"el": "fire", "hold": True}}], 1.0, {})
    check("hold: my batch never ends", B.debuffs[0][2] is None)


def t_new_readables():      # curses on a side; drain-ward bills paid (Weight of Names, Water Table), 2026-11-13
    wt = {"id": "wt", "on": "foe_ward_paid", "do": [{"gain_qi": {"of": "amount", "share": 0.3}}]}
    f, A, B = setup(a=dummy(effects=[wt]))
    B.statuses["withering"] = {"stacks": 1, "until": 1 << 40, "src": A, "batches": []}
    B.statuses["sundered"] = {"stacks": 2, "until": 1 << 40, "src": A, "batches": []}
    check("foe.curses counts curse statuses only", f.read(A, "foe.curses") == float(
        sum(1 for k in ("withering", "sundered") if E.STATUS[k].get("kind") == "curse")))
    A.qi = 0.0
    f.defend(A, B, 50.0, "phys", None, {})
    check("a drain-ward bill raises foe_ward_paid for the attacker (Water Table refills it)", B.ward_paid > 0
          and abs(A.qi - 0.3 * B.ward_paid) < 1e-9, "%s %s" % (B.ward_paid, A.qi))


def t_armour_ward_slot():   # AC-CD-14b: each worn armour brings a ward slot for its own ward (2026-11-13)
    import fight as F
    arts = [{"id": "a%d" % i} for i in range(3)]          # Qi Refining: 3 art slots, all full
    armour = {"name": "plate", "payload": "all 100 points", "payment": "drain 0.3", "own_slot": True}
    armour2 = dict(armour, name="second plate")
    bell = {"name": "bell", "payload": "all 100 points", "payment": "per hit 0.035"}
    d = {"realm": "luyen_khi", "arts": arts, "wards": [armour, armour2, bell]}
    notes = []
    out, _ = F.extra_wards(d, 0, notes, "t", 1.0, 0.0)
    names = [n.split("\t")[2].split(" (")[0] for n in notes]
    check("AC-CD-14b: two armour wards up beside the main ward at Qi Refining", names == ["plate", "second plate"],
          str(names))
    check("AC-CD-14b: the bell finds no slot (the realm's one slot holds the main ward, art slots full)",
          any("bell" in u and "no free ward or art slot" in u for u in d["unmodelled"]))


def t_static_lines():    # fight.py apply_static: item and technique lines that change the build itself
    import fight as F
    d, un = {"realm": "truc_co"}, []
    F.apply_static(d, [{"key": "khi_huyet_pct", "value": 10}, {"key": "linh_luc_pct", "value": 20},
                       {"key": "body_shield_pct", "value": 15}, {"key": "defense_pct", "value": 12},
                       {"key": "than_thuc_pct", "value": 50},
                       {"key": "stack_effect_pct", "value": 16, "scope": ["hoa", "debuff"]}], "test", un)
    ws = F.C["typical_ws"][1]
    check("apply_static: health and linh lực pools x1.10 and x1.20",
          abs(d["n_body"] - 1.0883 * 1.1) < 1e-9 and abs(d["n_qi"] - 1.053 * 1.2) < 1e-9)
    check("apply_static: body shield +0.15 of health, divine sense x1.5",
          abs(d["body"]["shield"] - 0.15) < 1e-9 and abs(d["divine_sense"] - 1.5) < 1e-9)
    check("apply_static: ward strength +12 points, efficiency kept", abs(d["ward"]["ws_base"] - (ws + 12)) < 1e-9
          and abs(d["ward"]["we"] - ws) < 1e-9)
    check("apply_static: stack effect keyed fire|debuff", d["stack_eff"] == {"fire|debuff": 16}, str(d.get("stack_eff")))
    F.apply_static(d, [{"key": "khi_huyet_pct", "value": 10}], "test", un)
    check("apply_static: pool % add up across calls (+10 +10 = x1.20, not x1.21)", abs(d["n_body"] - 1.0883 * 1.2) < 1e-9,
          str(d["n_body"] / 1.0883))


def t_scoped_art_reads():  # 2026-11-13: art speed, cost and soul reads use the art's own context (scoped modifiers)
    fire = E.Art("fire", 1.0, 0.05, 4.0, element="fire")
    other = E.Art("other", 1.0, 0.05, 4.0)
    fx = [{"id": "fast-fire", "on": "always", "do": [{"mod": {"art_speed": 100, "element": "fire"}},
                                                     {"mod": {"cost_red": 0.5, "element": "fire"}}]}]
    f, A, B = setup(a=dummy(arts=[fire, other], effects=fx))
    # MP-15 (SB-06 Phase 1): fastest active art (Fire, 2000 ms after +100% speed) opens at 0.45x CD (900 ms).
    check("a Fire-scoped art speed halves only the Fire art's opening cooldown", A.ready == [900, 4000], str(A.ready))
    A.qi = A.qi_max()
    q0 = A.qi
    f.pay(A, fire)
    paid_fire = q0 - A.qi
    A.qi = q0
    f.pay(A, other)
    paid_other = q0 - A.qi
    check("a Fire-scoped cost reduction halves only the Fire art's cost", abs(paid_fire - 0.5 * paid_other) < 1e-9,
          "%s %s" % (paid_fire, paid_other))


def _fx(*mods):
    return [{"id": "t", "on": "always", "do": [{"mod": m} for m in mods]}]


def t_status_duration_and_resist():   # modifiers.md status_duration_pct (scope curse) and status_resist_pct; Combat F
    f, A, B = setup(a=dummy(effects=_fx({"status_dur": 50, "tags": ["curse"]})))
    f.apply_status(A, B, {"id": "sundered", "dur": 2})
    check("status_duration_pct 50 on curses: 2 pulses -> 3", B.statuses["sundered"]["until"] == 3000,
          str(B.statuses["sundered"]["until"]))
    f.apply_status(A, B, {"id": "withering", "dur": 4})
    check("the curse clamp still holds after the raise (4 x 1.5 -> 5)", B.statuses["withering"]["until"] == 5000)
    landed = 0
    for seed in range(400):
        f, A, B = setup(b=dummy(effects=_fx({"status_resist": 60})))
        f.rng.seed(seed)
        f.apply_status(A, B, {"id": "sundered"})
        landed += "sundered" in B.statuses
    check("status_resist_pct 60: a guaranteed status lands about 40 % of the time", 0.33 < landed / 400 < 0.47,
          str(landed / 400))
    f, A, B = setup(b=dummy(effects=_fx({"status_resist": 200})))
    hits = 0
    for seed in range(2000):
        f.rng.seed(seed)
        B.statuses.clear()
        f.apply_status(A, B, {"id": "sundered"})
        hits += "sundered" in B.statuses
    check("status resistance above 100 leaves the 5 % floor", 0.03 < hits / 2000 < 0.07, str(hits / 2000))


def t_heal_taken():          # Combat Defence & Healing E: healing_taken_pct, floored at -50 %
    f, A, B = setup(a=dummy(effects=_fx({"heal_taken": 50})))
    A.hp = A.hp_max / 2
    h0 = A.hp
    f.heal(A, 10.0)
    check("healing_taken_pct 50: a heal of 10 restores 15", abs(A.hp - h0 - 15.0) < 1e-9, str(A.hp - h0))
    f, A, B = setup(a=dummy(effects=_fx({"heal_taken": -90})))
    A.hp = A.hp_max / 2
    h0 = A.hp
    f.heal(A, 10.0)
    check("healing taken never falls below -50 %", abs(A.hp - h0 - 5.0) < 1e-9, str(A.hp - h0))


def t_qi_on_crit():          # modifiers.md linh_luc_on_crit_pct: pp of maximum per crit
    f, A, B = setup(a=dummy(crit=1.0, effects=_fx({"qi_on_crit": 2.0})))
    A.qi = 0.0
    f.hit(A, B, 1.0, "phys", E.Art("x", 1.0))
    check("linh_luc_on_crit_pct 2: a crit restores 2 % of maximum", abs(A.qi - 0.02 * A.qi_max()) < 1e-9,
          "%s %s" % (A.qi, A.qi_max()))


def t_art_cost_health():     # Combat E: linh luc pays cost / (1 + X/100), health the rest point for point
    art = E.Art("x", 1.0, 0.05, 4.0)
    f, A, B = setup(a=dummy(arts=[art]))
    A.qi = A.qi_max()
    q0, h0 = A.qi, A.hp
    f.pay(A, art)
    full = q0 - A.qi
    f, A, B = setup(a=dummy(arts=[art], effects=_fx({"art_cost_hp": 100})))
    A.qi = A.qi_max()
    q0, h0 = A.qi, A.hp
    f.pay(A, art)
    check("art_cost_health_pct 100: linh luc pays half", abs((q0 - A.qi) - full / 2) < 1e-9)
    check("and health pays the other half point for point", abs((h0 - A.hp) - full / 2) < 1e-9, str(h0 - A.hp))


def t_pen_and_pierce():      # AC-CD-13 (penetration by final type), AC-CB-44 (pierce)
    def side(r):
        return E.Side(dummy(realm=r), "x")
    check("AC-CB-44 supp(2, 0.5) = 0.875", abs(E.supp(side(0), side(2), 0.5) - 0.875) < 1e-9)
    check("AC-CB-44 pierce 90 stops at P 0.75", abs(E.supp(side(0), side(4), 0.9) - (1 - 0.75 * 0.25)) < 1e-9)
    check("AC-CB-44 an actor above its target has supp 1", E.supp(side(3), side(1), 0.0) == 1.0)
    got = {}
    for pen in (0, 30):
        f, A, B = setup(a=dummy(effects=_fx({"pen": pen, "dtype": "fire"})), b=dummy(resist={"fire": 448.0, "cold": 448.0}))
        B.qi = 0.0
        for dt in ("fire", "cold"):
            B.hp = B.hp_max
            got[(pen, dt)] = f.defend(A, B, 100.0, dt, None, {"dtype": dt})
    blk = E.BLOCK_UNIT[B.b.realm] * B.b.block           # the default gear block, met after resistance
    base = 100.0 / (1 + (448.0 + B.b.body_pts * B.b.bs_mult) / 100) - blk
    check("AC-CD-13: Fire-scoped penetration 30 lowers a Fire part's R by 30 (448 -> 418)", abs(got[(30, "fire")] - (
        100.0 / (1 + (418.0 + B.b.body_pts * B.b.bs_mult) / 100) - blk)) < 1e-6, "%s" % got)
    check("AC-CD-13: a Cold part is unchanged", abs(got[(30, "cold")] - got[(0, "cold")]) < 1e-9 and
          abs(got[(0, "cold")] - base) < 1e-6)


def t_stack_grant():         # Effects rule 9a: stack_grant adds stacks to each grant of the element
    f, A, B = setup(a=dummy(effects=_fx({"stack_grant": 1, "element": "fire", "kind": "debuff"})))
    f.add_stacks(A, B, "fire", 2, 6.0, buff=False)
    f.add_stacks(A, B, "water", 2, 6.0, buff=False)
    check("stack_grant 1 on Fire debuffs: 2 -> 3, Water unchanged", [x[1] for x in B.debuffs] == [3, 2],
          str(B.debuffs))


def t_effects_library():   # assets/data/combat_effects.json (moved 2026-11-14, ADR-0001 decision 3)
    import json
    import fight as F
    lib = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "data", "combat_effects.json"),
                         encoding="utf-8"))["effects"]
    bad = []
    for name, entry in lib.items():
        if entry.get("not_run"):
            continue
        b = dummy(effects=entry.get("records", []), counters=entry.get("counters", []), states=entry.get("states", []))
        try:
            E.validate(b)
            E.Fight(b, dummy(arts=[E.Art("x", 1.0, 0.05, 2.0)]), seed=1).run()
        except Exception as ex:   # noqa: BLE001 (any failure is a finding)
            bad.append("%s: %s" % (name, ex))
    check("every library Effect validates and runs a fight", not bad, "; ".join(bad))
    F._library()
    named = {(e if isinstance(e, str) else e.get("name", "")).split(" (")[0]
             for it in F._LIB["items"].values() for e in it.get("effects", [])}
    missing = sorted(named - set(lib))
    check("every Effect the item catalogue names has a library entry", not missing, str(missing))
    item = next(i for i, it in F._LIB["items"].items() if any(
        (e if isinstance(e, str) else e.get("name", "")).startswith("Opening Cut") for e in it.get("effects", [])))
    d = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [], "items": [item]})
    check("a worn item's Effect is added from the library", any(e["id"] == "eff:Opening Cut" for e in d["effects"]))
    own = {"id": "eff:Opening Cut", "on": "crit", "do": [{"status": {"id": "bleed", "side": "foe", "stacks": 2}}]}
    d = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [], "items": [item], "effects": [own]})
    got = [e for e in d["effects"] if e["id"] == "eff:Opening Cut"]
    check("a build's own form of the Effect wins over the library", got == [own], str(got))
    d_st = F.expand_library({"name": "t", "realm": "ket_dan", "arts": [], "tree_effects": ["Five Turning"]})
    st_by_id = {s.get("id"): s for s in d_st.get("states", [])}
    check("a library Effect's states propagate through expand_library (with override_element)",
          {"nh_wood", "nh_fire", "nh_earth", "nh_metal", "nh_water"} <= set(st_by_id)
          and st_by_id["nh_fire"].get("override_element") == "fire",
          str(list(st_by_id.keys())))


def t_item_sets():   # Item Database rule 22, Formulas J (world-depth Stage 5 slice 6, 2026-11-26)
    import fight as F
    F._library()
    pieces = sorted(F._LIB["items"])[:3]
    full = {"id": "x", "on": "always", "do": [{"mod": {"block": 5}}]}
    old = F.SETS
    F.SETS = {"constants": {"set_bonus_min_pieces": 2}, "sets": [{"id": "trio", "name": "Trio", "pieces": pieces,
              "bonuses": [{"pieces": 2, "modifiers": [{"key": "attack_pct", "value": 10, "scope": []}]},
                          {"pieces": 3, "effect": "Trio Whole", "record": full}]}]}
    try:
        ids = lambda items: {e["id"] for e in F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [],
                                                                  "items": items})["effects"]}
        one, two, three = ids(pieces[:1]), ids(pieces[:2]), ids(pieces)
        twice = ids([pieces[0], pieces[0]])
        check("one piece: no set lines", not any(i.startswith("set:") for i in one), str(one))
        check("two pieces: the 2-piece modifiers, not the Effect", "set:trio" in two and "set:trio:full" not in two, str(two))
        check("the full set: the modifiers and its Effect", {"set:trio", "set:trio:full"} <= three, str(three))
        check("two records of one piece count once", not any(i.startswith("set:") for i in twice), str(twice))
        # a full set naming an Effect with no inline record runs it from combat_effects.json (ADR-0009, 2026-11-26)
        F.SETS = {"constants": {"set_bonus_min_pieces": 2}, "sets": [{"id": "duo", "name": "Duo", "pieces": pieces[:2],
                  "bonuses": [{"pieces": 2, "effect": "Rime Lock (Sương Tỏa)"}]}]}
        lib = ids(pieces[:2])
        check("a full-set Effect by name runs its library record", "eff:Rime Lock" in lib, str(lib))
    finally:
        F.SETS = old


def t_elem_type_scope():   # an "elem" art meets type-scoped filters as its element's usual type (2026-11-13)
    check("a Fire-type filter matches a Fire-element elem art", E.match({"dtype": "fire"}, {"dtype": "elem", "element": "fire"}))
    check("a Lightning-type filter matches a Thunder elem art", E.match({"dtype": "lightning"}, {"dtype": "elem", "element": "thunder"}))
    check("a Fire-type filter does not match a Water elem art", not E.match({"dtype": "fire"}, {"dtype": "elem", "element": "water"}))
    check("a Physical filter does not match an elem art", not E.match({"dtype": "phys"}, {"dtype": "elem", "element": "metal"}))


def t_layer_budget():      # fight.py layer budget (user decision 2026-11-13)
    import fight as F
    import io
    import contextlib
    for r in range(5):
        with contextlib.redirect_stdout(io.StringIO()):
            typ = F.layer_budget({"layers": F.enemy_file("typical", r)["layers"]}, r)
            top = F.layer_budget({"layers": F.enemy_file("top_end", r)["layers"]}, r)
        check("layer budget %s: typical claims 0 %%, top-end 100 %%" % F.REALMS[r], abs(typ) < 1e-9 and abs(top - 1) < 1e-9,
              "%s %s" % (typ, top))


def t_field_budget():      # fight.py hand-set field budget (user decision 2026-11-13)
    import fight as F
    import io
    import contextlib
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        typ = F.field_budget({}, 2)
        hot = F.field_budget({"art_speed_pct": 100, "crit": {"chance": 0.5, "mult": 3.0}}, 2)
    check("field budget: a typical build claims nothing", all(v == 0 for v in typ.values()), str(typ))
    check("field budget: speed 100 and capped crit claim their whole gaps and are flagged",
          hot["art speed %"] == 1.0 and hot["crit chance"] == 1.0 and buf.getvalue().count("FIELD_OVER") == 3,
          buf.getvalue())


def t_curse_fast():   # Stage 6 b01 (thien_xu): mod curse_fast >= 1 holds curses laid while it holds through cleanses
    fast = {"id": "ss", "on": "always", "if": [{"read": "foe.debuff.earth", "op": ">=", "value": 1}],
            "do": [{"mod": {"curse_fast": 1}}]}
    f, A, B = setup(a=dummy(effects=[fast]))
    f.add_stacks(A, B, "earth", 1, 10.0, False)
    f.apply_status(A, B, {"id": "heavy_breath", "dur": 3})   # laid while curse_fast holds
    B.debuffs.clear()
    f.apply_status(A, B, {"id": "sundered", "dur": 3})       # laid after curse_fast dropped
    e = {"id": "c", "on": "always", "do": []}
    f.do(B, e, [{"cleanse": {"status": "heavy_breath"}}], 1.0, {})
    check("curse_fast: named status cleanse cannot remove a fast curse", "heavy_breath" in B.statuses)
    f.do(B, e, [{"cleanse": {"curses": 2}}], 1.0, {})
    check("curse_fast: curses cleanse removes non-fast curse, keeps fast curse",
          "heavy_breath" in B.statuses and "sundered" not in B.statuses, str(list(B.statuses)))
    f.t = 3000
    f.pulse(B)
    check("curse_fast: fast curse still expires on time", "heavy_breath" not in B.statuses, str(list(B.statuses)))


def t_heal_overflow():   # Stage 6 b01 (thuy_vi): separate heal_overflow event; heal_restored stays gated on got > 0
    rest = {"id": "r", "on": "heal_restored", "do": [{"counter": {"id": "restored", "add": 1}}]}
    over = {"id": "o", "on": "heal_overflow", "scale": {"read": "event.share", "per": 0.05, "floor": False},
            "do": [{"counter": {"id": "ov", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[rest, over], counters=[{"id": "restored"}, {"id": "ov"}]))
    A.hp = A.hp_max
    f.heal(A, 0.10 * A.hp_max, source="regen")
    check("heal_overflow at full HP: heal_restored stays 0, heal_overflow adds 2.0",
          A.counters["restored"] == 0 and abs(A.counters["ov"] - 2.0) < 1e-6, str(A.counters))
    A.hp = 0.95 * A.hp_max
    f.heal(A, 0.10 * A.hp_max)
    check("heal_overflow on partial overshoot: both fire (restored 1, ov 3.0)",
          A.counters["restored"] == 1 and abs(A.counters["ov"] - 3.0) < 1e-6, str(A.counters))
    A.hp = 0.50 * A.hp_max
    f.heal(A, 0.10 * A.hp_max)
    check("heal_overflow under cap: heal_restored fires, ov unchanged",
          A.counters["restored"] == 2 and abs(A.counters["ov"] - 3.0) < 1e-6, str(A.counters))


def t_technique_effects():   # Stage 6 b01: technique.effects unlock by tech_layers and merge counters
    import fight as F
    F._library()
    efflib = F.effects_library()
    F._LIB["techs"]["_t_passive_canon"] = {
        "id": "_t_passive_canon", "layers": 12, "passives": [],
        "effects": [{"name": "_T Passive Art (Thử)", "unlock_layer": 4, "passive_art": True}],
    }
    efflib["_T Passive Art"] = {
        "counters": [{"id": "_t_p_cnt"}],
        "records": [{"id": "eff:_T Passive Art", "on": "pulse", "do": [{"counter": {"id": "_t_p_cnt", "add": 1}}]}],
    }
    try:
        low = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [],
                                "techniques": ["_t_passive_canon"], "tech_layers": {"_t_passive_canon": 3}})
        check("technique-effects below unlock_layer: not attached",
              not any(e["id"] == "eff:_T Passive Art" for e in low["effects"])
              and not any(c["id"] == "_t_p_cnt" for c in low["counters"]))
        hi = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [],
                               "techniques": ["_t_passive_canon"], "tech_layers": {"_t_passive_canon": 4}})
        check("technique-effects at unlock_layer: Effect and counter attached",
              any(e["id"] == "eff:_T Passive Art" for e in hi["effects"])
              and any(c["id"] == "_t_p_cnt" for c in hi["counters"]))
        direct = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [],
                                   "tech_effects": ["_T Passive Art (Thử)"]})
        check("tech_effects list attaches library Effect and counter directly",
              any(e["id"] == "eff:_T Passive Art" for e in direct["effects"])
              and any(c["id"] == "_t_p_cnt" for c in direct["counters"]))
    finally:
        F._LIB["techs"].pop("_t_passive_canon", None)
        efflib.pop("_T Passive Art", None)


def t_carried_meter():   # Stage 6 b01 (phuong_minh): Playing Past the Break seeds default meter and respects explicit
    import fight as F
    F._library()
    efflib = F.effects_library()
    had = "Playing Past the Break" in efflib
    old = efflib.get("Playing Past the Break")
    efflib["Playing Past the Break"] = {
        "records": [{"id": "eff:Playing Past the Break", "on": "fight_start",
                     "do": [{"meter": {"id": "playing_past_the_break", "success": [], "failure": []}}]}]
    }
    try:
        d = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [], "tech_effects": ["Playing Past the Break"]})
        check("carried-meter: default neutral meter seeded when absent",
              d.get("meters", {}).get("playing_past_the_break") == {"start": 0.0, "p": 0.25}, str(d.get("meters")))
        d2 = F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [], "tech_effects": ["Playing Past the Break"],
                               "meters": {"playing_past_the_break": {"start": 0.6, "p": 0.35}}})
        check("carried-meter: explicit meter preserved",
              d2.get("meters", {}).get("playing_past_the_break") == {"start": 0.6, "p": 0.35}, str(d2.get("meters")))
    finally:
        if had:
            efflib["Playing Past the Break"] = old
        else:
            efflib.pop("Playing Past the Break", None)


def t_partial_set_effect():   # Stage 6 b01 (tung_dao td-cold-ford-charge): 2pc Effect on 3pc set runs at 2 pieces
    import fight as F
    F._library()
    pieces = sorted(F._LIB["items"])[:3]
    full = {"id": "x", "on": "always", "do": [{"mod": {"block": 5}}]}
    old = F.SETS
    F.SETS = {"constants": {"set_bonus_min_pieces": 2}, "sets": [{"id": "charge", "name": "Charge", "pieces": pieces,
              "bonuses": [{"pieces": 2, "modifiers": [{"key": "attack_pct", "value": 8, "scope": []}],
                           "effect": "Rime Lock (Sương Tỏa)"},
                          {"pieces": 3, "effect": "Full Charge", "record": full}]}]}
    try:
        ids = lambda items: {e["id"] for e in F.expand_library({"name": "t", "realm": "luyen_khi", "arts": [],
                                                                  "items": items})["effects"]}
        one, two, three = ids(pieces[:1]), ids(pieces[:2]), ids(pieces)
        check("partial set 1pc: nothing", "eff:Rime Lock" not in one and "set:charge" not in one, str(one))
        check("partial set 2/3pc: 2pc modifiers and 2pc Effect run, 3pc Effect does not",
              {"set:charge", "eff:Rime Lock"} <= two and "set:charge:full" not in two, str(two))
        check("partial set 3/3pc: both 2pc and 3pc Effects run",
              {"set:charge", "eff:Rime Lock", "set:charge:full"} <= three, str(three))
    finally:
        F.SETS = old


def t_lint_element_free_techniques():   # Stage 6 b02: lint_techniques allows names: [] on element-free authored methods
    import importlib.util
    import json
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "arts", "lint_techniques.py")
    spec = importlib.util.spec_from_file_location("lint_techniques", p)
    lt = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(lt)
    data = json.load(open(os.path.join(lt.ROOT, "assets", "data", "items_cong_phap.json"), encoding="utf-8"))
    tiers = {x["rank"]: x for x in data["tiers"]}
    arts = {
        "free-art": {"id": "free-art", "element": ""},
        "fire-art": {"id": "fire-art", "element": "fire"},
    }
    base = {"id": "t", "name": "T", "tier": 0, "layers": 6, "bonuses": [], "passives": [], "origin": "authored"}
    ok_main = dict(base, tech_kind="main", names=[], abilities=[{"ability_id": "free-art", "unlock_layer": 1}])
    ok_secret = dict(base, id="s", tech_kind="secret", names=[], abilities=[{"ability_id": "free-art", "unlock_layer": 1}])
    bad_elem = dict(base, id="e", tech_kind="main", names=[], abilities=[{"ability_id": "fire-art", "unlock_layer": 1}])
    bad_body = dict(base, id="b", tech_kind="body", names=["hoa"], abilities=[{"ability_id": "free-art", "unlock_layer": 1}])
    check("element-free authored main passes lint_techniques",
          lt.lint([ok_main], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, []) == [])
    check("element-free authored secret passes lint_techniques",
          lt.lint([ok_secret], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, []) == [])
    check("names: [] with elemental ability is rejected",
          len(lt.lint([bad_elem], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, [])) >= 1)
    check("body technique with non-empty names is rejected",
          len(lt.lint([bad_body], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, [])) >= 1)


def t_foe_counter_read_and_write():   # Stage 6 b04 (van_hac): foe.counter.<id> reads foe's dynamic counter without own decl
    add_res = {"id": "add-res", "on": "pulse", "do": [{"counter": {"id": "resonance", "side": "foe", "add": 1}}]}
    fire_res = {"id": "fire-res", "on": "pulse", "if": [{"read": "foe.counter.resonance", "op": ">=", "value": 2}],
                "do": [{"counter": {"id": "triggered", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[add_res, fire_res], counters=[{"id": "triggered"}]))
    E.validate(A.b)
    f.pulse(A)
    check("foe.counter: 1 pulse -> resonance 1, triggered 0",
          B.counters.get("resonance", 0.0) == 1.0 and A.counters["triggered"] == 0.0,
          "%s %s" % (B.counters, A.counters))
    f.pulse(A)
    check("foe.counter: 2 pulses -> resonance 2, triggered 1",
          B.counters.get("resonance", 0.0) == 2.0 and A.counters["triggered"] == 1.0,
          "%s %s" % (B.counters, A.counters))


def t_lint_bleed_and_bow_scopes():   # Stage 6 b05 (da_quang / tuan_tung): bleed & bow scopes in lint_techniques + fight.py
    import importlib.util
    import json
    import fight as F
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "arts", "lint_techniques.py")
    spec = importlib.util.spec_from_file_location("lint_techniques", p)
    lt = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(lt)
    data = json.load(open(os.path.join(lt.ROOT, "assets", "data", "items_cong_phap.json"), encoding="utf-8"))
    tiers = {x["rank"]: x for x in data["tiers"]}
    arts = {"free-art": {"id": "free-art", "element": ""}, "fire-art": {"id": "fire-art", "element": "fire"}}
    base = {"id": "t", "name": "T", "tier": 1, "layers": 9, "bonuses": [{"stat": "attack_pct", "value": 10}], "origin": "authored"}
    t_bleed = dict(base, id="tb", tech_kind="main", names=["hoa"],
                   passives=[{"key": "status_duration_pct", "value": 15, "scope": ["bleed"]},
                             {"key": "attack_pct", "value": 10, "scope": ["bleed"]}],
                   abilities=[{"ability_id": "fire-art", "unlock_layer": 1}])
    t_bow = dict(base, id="tw", tech_kind="main", names=[],
                 passives=[{"key": "attack_pct", "value": 6, "scope": ["bow"]},
                           {"key": "crit_damage_pct", "value": 20, "scope": ["bow"]}],
                 abilities=[{"ability_id": "free-art", "unlock_layer": 1}])
    check("bleed scope passes lint_techniques",
          lt.lint([t_bleed], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, []) == [])
    check("bow scope passes lint_techniques",
          lt.lint([t_bow], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, []) == [])
    eff_b = F.passive_effect(t_bleed, [])
    eff_w = F.passive_effect(t_bow, [])
    check("passive_effect maps bleed/bow scopes to tags",
          eff_b["do"][0]["mod"] == {"status_dur": 15, "tags": ["bleed"]}
          and eff_b["do"][1]["mod"] == {"L1": 10, "tags": ["bleed"]}
          and eff_w["do"][0]["mod"] == {"L1": 6, "tags": ["bow"]}
          and eff_w["do"][1]["mod"] == {"crit_mult": 20, "tags": ["bow"]},
          "%s %s" % (eff_b, eff_w))


def t_lint_song_scope():   # Stage 6 b06 (hermits-sages / demonic): song scope in lint_techniques + fight.py
    import importlib.util
    import json
    import fight as F
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "arts", "lint_techniques.py")
    spec = importlib.util.spec_from_file_location("lint_techniques", p)
    lt = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(lt)
    data = json.load(open(os.path.join(lt.ROOT, "assets", "data", "items_cong_phap.json"), encoding="utf-8"))
    tiers = {x["rank"]: x for x in data["tiers"]}
    arts = {"song-art": {"id": "song-art", "element": "wind", "tags": ["wind", "song"]}}
    t_song = {"id": "ts", "name": "TS", "tier": 1, "layers": 9, "tech_kind": "main", "names": ["phong"],
              "bonuses": [{"stat": "attack_pct", "value": 10}], "origin": "authored",
              "passives": [{"key": "attack_pct", "value": 14, "scope": ["song"]},
                           {"key": "art_speed_pct", "value": 8, "scope": ["song"]}],
              "abilities": [{"ability_id": "song-art", "unlock_layer": 1}]}
    check("song scope passes lint_techniques",
          lt.lint([t_song], "catalogue-sect-test.json", arts, data["bonus_pool"], tiers, []) == [])
    eff = F.passive_effect(t_song, [])
    check("passive_effect maps song scope to tags",
          eff["do"][0]["mod"] == {"L1": 14, "tags": ["song"]}
          and eff["do"][1]["mod"] == {"art_speed": 8, "tags": ["song"]},
          "%s" % (eff,))


# ---- Stage 6 Step 1: curse_effect_pct, cast_ward_duration_pct, companion_power_pct, companion_speed_pct (summon), [art]
def t_curse_effect_pct():
    # Sundered (-150 -> -180 at +20%) and Exposed (-100 -> -120 at +20%)
    f, A, B = setup(a=dummy(effects=_fx({"curse_effect": 20})),
                    b=dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=100.0))
    f.apply_status(A, B, {"id": "sundered"})
    _, ro_sun = f.resistance(B, "phys", qi_live=False)
    check("curse_effect 20: sundered -150 -> -180", abs(ro_sun - (-180.0)) < 1e-9, str(ro_sun))
    got_sun = f.defend(A, B, 100.0, "phys", None, {"dtype": "phys", "tags": ()}, is_tick=False)
    check("curse_effect 20: sundered hit deals 280 from 100", abs(got_sun - 280.0) < 1e-6, str(got_sun))
    f.apply_status(A, B, {"id": "exposed"})
    _, ro_both = f.resistance(B, "phys", qi_live=False)
    check("curse_effect 20: exposed -100 -> -120 (total -300)", abs(ro_both - (-300.0)) < 1e-9, str(ro_both))

    # Stagnation (1%/stack -> 1.2%/stack at +20%)
    g, A2, B2 = setup(a=dummy(effects=_fx({"curse_effect": 20})), b=dummy())
    B2.qi = 0.0
    g.apply_status(A2, B2, {"id": "stagnation"})
    g.pulse(B2)
    base_regen = B2.qi_max() * E.K["regen_base"]
    check("curse_effect 20: stagnation 1 -> 1.2 pct per stack",
          abs(B2.qi - base_regen / 1.012) < 1e-6, "%s vs %s" % (B2.qi, base_regen / 1.012))

    # Heavy Breath (+25%/stack -> +30% at 1 stack, capped at curse_cost_raise_max = +50% at 2 stacks)
    art = E.Art("x", 1.0, 0.1, 3.0)
    h, A3, B3 = setup(a=dummy(effects=_fx({"curse_effect": 20})), b=dummy(arts=[art]))
    base_cost = art.cost * E.K["cost_scale"] * B3.qi_base
    h.apply_status(A3, B3, {"id": "heavy_breath"})
    q0 = B3.qi
    h.pay(B3, art)
    check("curse_effect 20: heavy_breath 1 stack +30%",
          abs((q0 - B3.qi) - base_cost * 1.30) < 1e-6, "%s vs %s" % (q0 - B3.qi, base_cost * 1.30))
    h.apply_status(A3, B3, {"id": "heavy_breath"})
    B3.qi = q0
    h.pay(B3, art)
    check("curse_effect 20: heavy_breath 2 stacks stays capped at +50%",
          abs((q0 - B3.qi) - base_cost * 1.50) < 1e-6, "%s vs %s" % (q0 - B3.qi, base_cost * 1.50))

    # Withering (-50% clamped at curse_heal_taken_max = -50% at +20%; scales toward 0 at -40%)
    w_pos, WA, WB = setup(a=dummy(effects=_fx({"curse_effect": 20})), b=dummy(n_body=100.0))
    w_pos.apply_status(WA, WB, {"id": "withering"})
    WB.hp = WB.hp_max / 2.0
    hp0 = WB.hp
    w_pos.heal(WB, 100.0)
    check("curse_effect 20: withering stays clamped at -50%",
          abs((WB.hp - hp0) - 50.0) < 1e-6, str(WB.hp - hp0))

    w_neg, WNA, WNB = setup(a=dummy(effects=_fx({"curse_effect": -40})), b=dummy(n_body=100.0))
    w_neg.apply_status(WNA, WNB, {"id": "withering"})
    WNB.hp = WNB.hp_max / 2.0
    hp0_n = WNB.hp
    w_neg.heal(WNB, 100.0)
    check("curse_effect -40: withering scales to -30% (70 healed)",
          abs((WNB.hp - hp0_n) - 70.0) < 1e-6, str(WNB.hp - hp0_n))

    # Leaking Ward (+50% capped at curse_drain_raise_max = +50% at +20%; +30% at -40%)
    lw_p, LWA, LWB = setup(a=dummy(effects=_fx({"curse_effect": 20})), b=dummy(ward_pts=100.0, block=0.0, evade=0.0, drain=1.0))
    lw_p.apply_status(LWA, LWB, {"id": "leaking_ward"})
    qp0 = LWB.qi
    lw_p.defend(LWA, LWB, 100.0, "phys", None, {"dtype": "phys", "tags": ()}, is_tick=False)
    base_bill = 50.0 * LWB.b.drain * E.K["drain_scale"] / LWB.b.ward_layer / LWB.g
    check("curse_effect 20: leaking_ward stays capped at +50%",
          abs((qp0 - LWB.qi) - base_bill * 1.5) < 1e-6, "%s vs %s" % (qp0 - LWB.qi, base_bill * 1.5))

    lw_n, LWNA, LWNB = setup(a=dummy(effects=_fx({"curse_effect": -40})), b=dummy(ward_pts=100.0, block=0.0, evade=0.0, drain=1.0))
    lw_n.apply_status(LWNA, LWNB, {"id": "leaking_ward"})
    qn0 = LWNB.qi
    lw_n.defend(LWNA, LWNB, 100.0, "phys", None, {"dtype": "phys", "tags": ()}, is_tick=False)
    check("curse_effect -40: leaking_ward scales to +30%",
          abs((qn0 - LWNB.qi) - base_bill * 1.3) < 1e-6, "%s vs %s" % (qn0 - LWNB.qi, base_bill * 1.3))

    # Slackened Soul (-15 -> -18 at +20%) and Slowed Time (6% -> 7.2% per stack at +20%)
    ss2, S2A, S2B = setup(a=dummy(effects=_fx({"curse_effect": 20}), divine_sense=100.0,
                                  arts=[E.Art("s", 0.0, 0.05, 3.0, soul_pct=0.05)]),
                          b=dummy(divine_sense=100.0))
    ss2.apply_status(S2A, S2B, {"id": "slackened_soul"})
    ss2.apply_status(S2A, S2B, {"id": "slowed_time"})
    check("curse_effect 20: slowed_time 0.06 -> 0.072",
          abs(ss2.slow(S2B) - 1.072) < 1e-9, str(ss2.slow(S2B)))
    s2b_hp0 = S2B.hp
    ss2.soul_hit(S2A, S2B, S2A.b.arts[0])
    expected_lh = 0.05 * (1.18 ** E.K["soul_beta"]) * S2B.hp_max
    check("curse_effect 20: slackened_soul -15 -> -18 in soul_hit",
          abs((s2b_hp0 - S2B.hp) - expected_lh) < 1e-6, "%s vs %s" % (s2b_hp0 - S2B.hp, expected_lh))

    # Negative floor: multiplier clamps at 0.0 (never flips curse into buff)
    neg, NA, NB = setup(a=dummy(effects=_fx({"curse_effect": -150})),
                        b=dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=100.0, arts=[art]))
    neg.apply_status(NA, NB, {"id": "sundered"})
    neg.apply_status(NA, NB, {"id": "stagnation"})
    neg.apply_status(NA, NB, {"id": "heavy_breath"})
    _, ro_zero = neg.resistance(NB, "phys", qi_live=False)
    NB.qi = 0.0
    neg.pulse(NB)
    qi_after = NB.qi
    q_hb0 = NB.qi_max()
    NB.qi = q_hb0
    neg.pay(NB, art)
    check("curse_effect -150 clamps multiplier to 0.0",
          abs(ro_zero) < 1e-9
          and abs(qi_after - NB.qi_max() * E.K["regen_base"]) < 1e-6
          and abs((q_hb0 - NB.qi) - base_cost) < 1e-6,
          "%s %s %s" % (ro_zero, qi_after, q_hb0 - NB.qi))


def t_cast_ward_duration_pct():
    ward = [{"id": "shell", "model": "cast", "payload": {"phys": 70.0}, "cost": 0.0, "cooldown": 5.0, "up": 2.0}]
    f1, A1, _ = setup(a=dummy(wards=ward, effects=_fx({"cast_ward_dur": 50})))
    f1.cast_wards(A1)
    check("cast_ward_duration_pct +50%: 2.0 s -> 3000 ms",
          A1.xwards[0]["up"] and A1.xwards[0]["until"] == 3000 and A1.xwards[0]["ready"] == 5000,
          str(A1.xwards[0]))

    f2, A2, _ = setup(a=dummy(wards=ward, effects=_fx({"cast_ward_dur": 200})))
    f2.cast_wards(A2)
    check("cast_ward_duration_pct +200%: clamped strictly below cooldown (4999 ms)",
          A2.xwards[0]["until"] == 4999 and A2.xwards[0]["ready"] == 5000,
          str(A2.xwards[0]))

    f3, A3, _ = setup(a=dummy(wards=ward, effects=_fx({"cast_ward_dur": -150})))
    f3.cast_wards(A3)
    check("cast_ward_duration_pct -150%: floored at 0 ms",
          A3.xwards[0]["until"] == 0, str(A3.xwards[0]))


def t_companion_power_and_speed():
    comp = [{"c": 0.4, "dtype": "phys", "cd": 2.0}]
    target = dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=100.0)
    unit = E.U[0] * 3.273

    f1, A1, B1 = setup(a=dummy(companions=comp, effects=_fx({"companion_power": 25}, {"companion_speed": 400})), b=target)
    A1.basic_ready = 1 << 40
    check("companion initial timer reads companion_speed (2.0s / 5 = 400ms -> clamped 500ms)",
          A1.comp_ready[0] == 500, str(A1.comp_ready))
    f1.t = 500
    f1.act(A1)
    check("companion_power_pct +25% multiplicative: c=0.4 -> 0.50; speed +400 clamps at cooldown_min 500 ms",
          abs((B1.hp_max - B1.hp) - unit * 0.50) < 1e-6 and A1.comp_ready[0] == 1000,
          "dmg=%s ready=%s" % (B1.hp_max - B1.hp, A1.comp_ready[0]))

    f2, A2, B2 = setup(a=dummy(companions=[{"c": 0.8, "dtype": "phys", "cd": 2.0}], effects=_fx({"companion_power": 80})), b=target)
    A2.basic_ready = 1 << 40
    f2.t = 2000
    f2.act(A2)
    check("companion_power_pct uncapped multiplicative (0.8 * 1.80 = 1.44)",
          abs((B2.hp_max - B2.hp) - unit * 1.44) < 1e-6, str(B2.hp_max - B2.hp))

    f3, A3, B3 = setup(a=dummy(companions=comp, effects=_fx({"companion_power": -200}, {"companion_speed": -150})), b=target)
    A3.basic_ready = 1 << 40
    check("negative companion_speed clamps cs at 0.01 (2.0s / 0.01 = 200000ms)",
          A3.comp_ready[0] == 200000, str(A3.comp_ready))
    f3.t = 200000
    f3.act(A3)
    check("negative companion_power (-200%) floors c_comp_eff at 0.0",
          abs(B3.hp_max - B3.hp) < 1e-9, str(B3.hp_max - B3.hp))

    # s.summons respects both companion_speed and multiplicative companion_power
    f4, A4, B4 = setup(a=dummy(effects=_fx({"companion_power": 25}, {"companion_speed": 100})), b=target)
    A4.basic_ready = 1 << 40
    eff = {"id": "s", "on": "always", "do": []}
    f4.do(A4, eff, [{"summon": {"c": 0.4, "dtype": "phys", "cd": 2.0, "for": 5.0}}], 1.0, {})
    check("summon initial timer reads companion_speed (2.0s / 2 = 1000ms)",
          A4.summons[0][3] == 1000, str(A4.summons[0]))
    f4.t = 1000
    f4.act(A4)
    check("summon hit reads multiplicative companion_power (0.4 * 1.25 = 0.50) and reschedules at 2000ms",
          abs((B4.hp_max - B4.hp) - unit * 0.50) < 1e-6 and A4.summons[0][3] == 2000,
          "dmg=%s next=%s" % (B4.hp_max - B4.hp, A4.summons[0][3]))
    # cooldown_min clamp on summon
    f5, A5, B5 = setup(a=dummy(effects=_fx({"companion_speed": 400})), b=target)
    A5.basic_ready = 1 << 40
    f5.do(A5, eff, [{"summon": {"c": 0.4, "dtype": "phys", "cd": 2.0, "for": 5.0}}], 1.0, {})
    check("summon interval clamps at cooldown_min 500ms",
          A5.summons[0][3] == 500, str(A5.summons[0]))


def t_attack_pct_art_scope():
    art = E.Art("slash", 1.0, 0.0, 3.0, tags=("sword",))
    f, A, B = setup(
        a=dummy(arts=[art], companions=[{"c": 1.0, "dtype": "phys", "cd": 2.0, "tags": ("bird",)}],
                effects=_fx({"L1": 50, "tags": ["art"]})),
        b=dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=100.0),
    )
    check("match tags=['art'] matches art_ctx", f.mod(A, "L1", E.art_ctx(art)) == 50.0)
    check("match not_tags=['art'] excludes art_ctx", not E.match({"not_tags": ["art"]}, E.art_ctx(art)))
    check("match not_tags=['art'] allows basic", E.match({"not_tags": ["art"]}, {"kind": "basic", "tags": ("basic",)}))

    hp0 = B.hp
    f.hit(A, B, 1.0, "phys", art, kind="art")
    dmg_art = hp0 - B.hp
    B.hp = hp0
    f.hit(A, B, 1.0, "phys", None, kind="basic")
    dmg_basic = hp0 - B.hp
    B.hp = hp0
    f.hit(A, B, 1.0, "phys", None, kind="companion", ctags=("bird",))
    dmg_comp = hp0 - B.hp
    B.hp = hp0
    f.hit(A, B, 1.0, "phys", None, kind="trigger", trig=True)
    dmg_trig = hp0 - B.hp

    unit = E.U[0] * A.b.M
    check("attack_pct [art] +50 scales art hit to 1.5x, leaves basic/companion/trigger at 1.0x",
          abs(dmg_art - unit * 1.5) < 1e-6
          and abs(dmg_basic - unit) < 1e-6
          and abs(dmg_comp - unit) < 1e-6
          and abs(dmg_trig - unit) < 1e-6,
          "art=%s basic=%s comp=%s trig=%s unit=%s" % (dmg_art, dmg_basic, dmg_comp, dmg_trig, unit))


def t_step1_passive_mods_compile():
    import fight as F
    lines = [
        {"key": "curse_effect_pct", "value": 20},
        {"key": "cast_ward_duration_pct", "value": 50},
        {"key": "companion_power_pct", "value": 10},
        {"key": "companion_speed_pct", "value": 15},
        {"key": "escape_pct", "value": 12},
        {"key": "attack_pct", "value": 8, "scope": ["art"]},
        {"key": "breakthrough_chance", "value": 5},
        {"key": "dao_tam", "value": 2},
        {"key": "can_cot", "value": 3},
        {"key": "pill_effect_pct", "value": 10},
        {"key": "artifact_attack_pct", "value": 10},
        {"key": "artifact_defense_pct", "value": 10},
        {"key": "element_affinity_pct", "value": 10},
        {"key": "artifact_power_pct", "value": 10},
        {"key": "bonus_slots", "value": 1},
    ]
    unmod = []
    d = {"realm": 0}
    F.apply_static(d, lines, "step1", unmod)
    eff = F.passive_effect({"id": "step1"}, unmod, lines=lines, what="character")
    b = dummy(effects=[eff] if eff else [])
    E.validate(b)
    f, A, _ = setup(a=b)
    ok = (unmod == [] and eff is not None
          and f.mod(A, "curse_effect") == 20.0
          and f.mod(A, "cast_ward_dur") == 50.0
          and f.mod(A, "companion_power") == 10.0
          and f.mod(A, "companion_speed") == 15.0
          and f.mod(A, "escape") == 12.0
          and f.mod(A, "L1", {"kind": "art", "tags": ()}) == 8.0)
    check("step1 passive mods + audited out_of_fight compile cleanly", ok,
          "unmod=%s eff=%s" % (unmod, eff))


def t_darkness_erosion_buff():
    # Darkness buff (Shadow Veil): +0.85 pp evade per stack, scales with purity["dark"], clamps at evade_cap (0.40),
    # zeroed by no_evade, and stripped from largest buff pile.
    f0, A0, B0 = setup(a=dummy(acc=0.0), b=dummy(evade=0.05, purity={"dark": 0.0}))
    f0.add_stacks(B0, B0, "dark", 10, 10.0, buff=True)
    check("10 dark buff stacks at purity 0 -> +0.085 evade",
          abs(B0.bsum("evade") - 0.085) < 1e-12, str(B0.bsum("evade")))

    f1, A1, B1 = setup(a=dummy(acc=0.0), b=dummy(evade=0.05, purity={"dark": 50.0}))
    f1.add_stacks(B1, B1, "dark", 10, 10.0, buff=True)
    check("10 dark buff stacks at purity 50 -> +0.0935 evade",
          abs(B1.bsum("evade") - 0.0935) < 1e-12, str(B1.bsum("evade")))

    # Verify evade_cap (0.40) clamp in hit() via high stacks + deterministic seed check & no_evade override
    f2, A2, B2 = setup(a=dummy(acc=0.0), b=dummy(evade=0.0, effects=_fx({"no_evade": 1})))
    f2.add_stacks(B2, B2, "dark", 100, 10.0, buff=True)
    check("100 dark buff stacks raw bsum=0.85 (> evade_cap 0.40)",
          abs(B2.bsum("evade") - 0.85) < 1e-9, str(B2.bsum("evade")))
    hp0 = B2.hp
    f2.hit(A2, B2, 1.0, "phys", None, kind="basic")
    check("no_evade forces hit to land despite 100 dark buff stacks", B2.hp < hp0, "hp=%s/%s" % (B2.hp, hp0))

    # strip removes Darkness buff stacks from largest pile
    f3, A3, B3 = setup(
        a=dummy(effects=[{"id": "st", "on": "fight_start", "do": [{"strip": {"n": 4}}]}]),
        b=dummy(),
    )
    f3.add_stacks(B3, B3, "dark", 6, 10.0, buff=True)
    f3.add_stacks(B3, B3, "fire", 2, 10.0, buff=True)
    f3.fire_event(A3, "fight_start", {})
    check("strip removes 4 from dark buff pile (6 -> 2)",
          abs(B3.count(B3.buffs, "dark") - 2.0) < 1e-9 and abs(B3.count(B3.buffs, "fire") - 2.0) < 1e-9,
          "dark=%s fire=%s" % (B3.count(B3.buffs, "dark"), B3.count(B3.buffs, "fire")))


def t_darkness_erosion_chaos_soul_taken():
    # Darkness debuff (Shadow Erosion): +3.4% Chaos & Soul damage taken per stack across all 7 paths,
    # leaves phys/fire unchanged, and does not amplify reflected soul_hit.
    target = dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0, n_qi=200.0)
    dark_art = E.Art("dark_bolt", 1.0, 0.0, 3.0, element="dark", dtype="elem")
    fire_art = E.Art("fire_bolt", 1.0, 0.0, 3.0, element="fire", dtype="elem")
    split_art = E.Art("split_blade", 1.0, 0.0, 3.0, element="", dtype="phys", soul_part=0.25,
                      convert={"to": "chaos", "share": 0.5})
    soul_art = E.Art("soul_spike", 0.0, 0.0, 3.0, element="dark", dtype="soul", soul_pct=0.08)

    f0, A0, B0 = setup(a=dummy(arts=[dark_art, fire_art, split_art, soul_art]), b=target)
    f1, A1, B1 = setup(a=dummy(arts=[dark_art, fire_art, split_art, soul_art]), b=target)
    f1.add_stacks(A1, B1, "dark", 10, 10.0, buff=False)   # dsum("chaos_soul_taken") = 0.34
    mult = 1.34

    # 1. Direct chaos hit in defend()
    d0 = f0.defend(A0, B0, 100.0, "chaos", None, {"dtype": "chaos"}, is_tick=False)
    d1 = f1.defend(A1, B1, 100.0, "chaos", None, {"dtype": "chaos"}, is_tick=False)
    check("direct chaos hit amplified x1.34", abs(d1 - d0 * mult) < 1e-9, "%s vs %s" % (d1, d0 * mult))

    # 2. dark elem art (ELEM_TYPE["dark"] == "chaos")
    d0 = f0.defend(A0, B0, 100.0, "elem", dark_art, E.art_ctx(dark_art), is_tick=False)
    d1 = f1.defend(A1, B1, 100.0, "elem", dark_art, E.art_ctx(dark_art), is_tick=False)
    check("dark elem art amplified x1.34", abs(d1 - d0 * mult) < 1e-9, "%s vs %s" % (d1, d0 * mult))

    # 3. Plain phys and fire elem art unchanged
    p0 = f0.defend(A0, B0, 100.0, "phys", None, {"dtype": "phys"}, is_tick=False)
    p1 = f1.defend(A1, B1, 100.0, "phys", None, {"dtype": "phys"}, is_tick=False)
    fe0 = f0.defend(A0, B0, 100.0, "elem", fire_art, E.art_ctx(fire_art), is_tick=False)
    fe1 = f1.defend(A1, B1, 100.0, "elem", fire_art, E.art_ctx(fire_art), is_tick=False)
    check("phys and fire elem hits unchanged by dark debuff",
          abs(p1 - p0) < 1e-9 and abs(fe1 - fe0) < 1e-9, "phys=%s/%s fire=%s/%s" % (p1, p0, fe1, fe0))

    # 4. Poison Chaos tick amplified
    t0 = f0.tick(A0, B0, 50.0, "chaos", "wood")
    t1 = f1.tick(A1, B1, 50.0, "chaos", "wood")
    check("chaos tick (poison) amplified x1.34", abs(t1 - t0 * mult) < 1e-9, "%s vs %s" % (t1, t0 * mult))

    # 5. Direct soul hit in defend()
    s0 = f0.defend(A0, B0, 40.0, "soul", None, {"dtype": "soul"}, is_tick=False)
    s1 = f1.defend(A1, B1, 40.0, "soul", None, {"dtype": "soul"}, is_tick=False)
    check("direct soul hit amplified x1.34", abs(s1 - s0 * mult) < 1e-9, "%s vs %s" % (s1, s0 * mult))

    # 6. Art with soul_part + convert-to-chaos (phys part unchanged, chaos & soul parts x1.34)
    B0.hp = B0.hp_max
    B1.hp = B1.hp_max
    h0 = f0.hit(A0, B0, 1.0, "phys", split_art, kind="art")
    h1 = f1.hit(A1, B1, 1.0, "phys", split_art, kind="art")
    # 0.75 * 0.5 = 0.375 phys (x1.0), 0.375 chaos (x1.34), 0.25 soul_part (x1.34) -> factor = 0.375 + 0.625 * 1.34 = 1.2125
    check("split_blade: phys x1.0, converted-chaos & soul_part x1.34",
          abs(h1 - h0 * 1.2125) < 1e-6, "%s vs %s" % (h1, h0 * 1.2125))

    # 7. Pure soul_hit (lh and lq amplified x1.34)
    B0.hp, B0.qi = B0.hp_max, B0.qi_use()
    B1.hp, B1.qi = B1.hp_max, B1.qi_use()
    qi0_before, qi1_before = B0.qi, B1.qi
    sh0 = f0.soul_hit(A0, B0, soul_art)
    sh1 = f1.soul_hit(A1, B1, soul_art)
    ql0 = qi0_before - B0.qi
    ql1 = qi1_before - B1.qi
    check("soul_hit lh and lq amplified x1.34",
          abs(sh1 - sh0 * mult) < 1e-6 and abs(ql1 - ql0 * mult) < 1e-6,
          "lh=%s/%s lq=%s/%s" % (sh1, sh0 * mult, ql1, ql0 * mult))

    # 8. Reflected soul_hit sends UN-amplified lh back to attacker
    fr0, Ar0, Br0 = setup(
        a=dummy(arts=[soul_art], ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0),
        b=dummy(effects=[{"id": "sr", "on": "fight_start", "do": [{"mod": {"soul_reflect": 1}}]}]),
    )
    fr1, Ar1, Br1 = setup(
        a=dummy(arts=[soul_art], ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0),
        b=dummy(effects=[{"id": "sr", "on": "fight_start", "do": [{"mod": {"soul_reflect": 1}}]}]),
    )
    fr0.fire_event(Br0, "fight_start", {})
    fr1.fire_event(Br1, "fight_start", {})
    fr1.add_stacks(Ar1, Br1, "dark", 10, 10.0, buff=False)
    hp_a0, hp_a1 = Ar0.hp, Ar1.hp
    fr0.soul_hit(Ar0, Br0, soul_art)
    fr1.soul_hit(Ar1, Br1, soul_art)
    check("reflected soul_hit sends unamplified damage back to attacker",
          abs((hp_a0 - Ar0.hp) - (hp_a1 - Ar1.hp)) < 1e-9 and (hp_a1 - Ar1.hp) > 0.0,
          "%s vs %s" % (hp_a0 - Ar0.hp, hp_a1 - Ar1.hp))


def t_darkness_erosion_heal_taken_down():
    # Darkness debuff healing dampen: amount /= 1 + dsum("heal_taken_down"), strictly positive, bypassed by ignore_taken.
    f, A, B = setup(a=dummy(), b=dummy(n_body=20.0))
    f.add_stacks(A, B, "dark", 10, 10.0, buff=False)   # dsum("heal_taken_down") = 0.50 -> / 1.50
    B.hp = 100.0
    f.heal(B, 150.0, source="art")
    check("10 dark debuffs divide art heal by 1.50 (150 -> 100)", abs(B.hp - 200.0) < 1e-9, str(B.hp))
    B.hp = 100.0
    f.heal(B, 150.0, source="regen")
    check("10 dark debuffs divide regen heal by 1.50", abs(B.hp - 200.0) < 1e-9, str(B.hp))
    B.hp = 100.0
    f.heal(B, 150.0, source="leech")
    check("10 dark debuffs divide leech heal by 1.50", abs(B.hp - 200.0) < 1e-9, str(B.hp))
    B.hp = 100.0
    f.heal(B, 150.0, source="art", ignore_taken=True)
    check("ignore_taken=True (Still Water) bypasses heal_taken_down", abs(B.hp - 250.0) < 1e-9, str(B.hp))

    # 500 stacks -> / 26.0, strictly positive (never inverts to damage)
    f2, A2, B2 = setup(a=dummy(), b=dummy(n_body=20.0))
    f2.add_stacks(A2, B2, "dark", 500, 10.0, buff=False)
    B2.hp = 100.0
    f2.heal(B2, 260.0)
    check("500 dark debuffs divide heal by 26.0 (strictly positive, never inverts)",
          abs((B2.hp - 100.0) - 10.0) < 1e-9 and B2.hp > 100.0, str(B2.hp - 100.0))

    # Composes with heal_taken (-50%) and Withering (-50%)
    f3, A3, B3 = setup(a=dummy(), b=dummy(n_body=20.0, effects=_fx({"heal_taken": -50})))
    f3.add_stacks(A3, B3, "dark", 10, 10.0, buff=False)
    f3.apply_status(A3, B3, {"id": "withering", "stacks": 1, "dur": 4})
    B3.hp = 100.0
    f3.heal(B3, 120.0)
    # 120 * 0.50 (heal_taken) / 1.50 (dark) * 0.50 (withering) = 20.0
    check("composes with heal_taken -50% and withering -50% (120 -> 20)",
          abs((B3.hp - 100.0) - 20.0) < 1e-9, str(B3.hp - 100.0))


def t_darkness_am_scope_and_banner():
    import fight as F
    # 1. attack_pct ["am"] compiles to {"L1": 14, "element": "dark"} and only boosts element="dark" arts
    unmod = []
    eff = F.passive_effect({"id": "tx-iron-horse-banner"}, unmod,
                           lines=[{"key": "attack_pct", "value": 14, "scope": ["am"]}], what="item")
    check("attack_pct [am] compiles cleanly to L1 element=dark",
          unmod == [] and eff is not None and eff["do"] == [{"mod": {"L1": 14, "element": "dark"}}],
          "unmod=%s eff=%s" % (unmod, eff))
    dark_art = E.Art("dark_bolt", 1.0, 0.0, 3.0, element="dark", dtype="elem")
    fire_art = E.Art("fire_bolt", 1.0, 0.0, 3.0, element="fire", dtype="elem")
    plain_art = E.Art("plain_cut", 1.0, 0.0, 3.0, element="", dtype="phys")
    f, A, _ = setup(a=dummy(arts=[dark_art, fire_art, plain_art], effects=[eff]))
    check("L1 [dark] matches dark art only",
          f.mod(A, "L1", E.art_ctx(dark_art)) == 14.0
          and f.mod(A, "L1", E.art_ctx(fire_art)) == 0.0
          and f.mod(A, "L1", E.art_ctx(plain_art)) == 0.0)

    # 2. The Banner Is Raised from combat_effects.json: companion & summon hits lay 1 dark debuff (8 s, per_pulse 2);
    # art/basic hits lay 0; cleanse & consume clear dark debuffs.
    lib = F.effects_library()
    banner = lib.get("The Banner Is Raised")
    check("The Banner Is Raised is active in combat_effects.json",
          banner is not None and not banner.get("not_run") and len(banner.get("records", [])) == 1,
          str(banner))
    fb, Ab, Bb = setup(
        a=dummy(arts=[plain_art], effects=banner["records"]),
        b=dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0, cleanse_share=0.25),
    )
    fb.hit(Ab, Bb, 0.5, "phys", plain_art, kind="art")
    fb.hit(Ab, Bb, 0.5, "phys", None, kind="basic")
    check("The Banner Is Raised ignores art and basic hits", Bb.count(Bb.debuffs, "dark") == 0.0)
    fb.hit(Ab, Bb, 0.4, "phys", None, kind="companion")
    fb.hit(Ab, Bb, 0.4, "phys", None, kind="companion")
    fb.hit(Ab, Bb, 0.4, "phys", None, kind="companion")   # per_pulse: 2 caps third hit in same pulse
    check("The Banner Is Raised lays 1 dark stack per companion hit, capped at per_pulse=2",
          abs(Bb.count(Bb.debuffs, "dark") - 2.0) < 1e-9, str(Bb.count(Bb.debuffs, "dark")))
    # cleanse_share thins dark debuff batches on pulse
    fb.t = 1000
    fb.pulse(Bb)
    check("cleanse_share=0.25 thins dark debuff stacks (2.0 -> 1.5)",
          abs(Bb.count(Bb.debuffs, "dark") - 1.5) < 1e-9, str(Bb.count(Bb.debuffs, "dark")))
    # consume clears dark debuffs
    fc, Ac, Bc = setup(
        a=dummy(effects=[{"id": "cons", "on": "fight_start", "do": [{"consume": {"el": "dark", "side": "foe", "kind": "debuff", "n": 10}}]}]),
        b=dummy(),
    )
    fc.add_stacks(Ac, Bc, "dark", 3, 8.0, buff=False)
    fc.fire_event(Ac, "fight_start", {})
    check("consume clears dark debuffs on foe", abs(Bc.count(Bc.debuffs, "dark")) < 1e-9)


def t_companions_v2_rules_and_compile():
    """Story 006 (m1-sb-006): companion layers_m (main + reflect), flood exclusions, comp_id plog,
    4-state fled_side, Bare Rack L5:5, and fight.py max_art_slots / max_companions BadInput."""
    import fight as F

    # 1. Bare Rack uses literal L5: 5 on companion hits
    lib = F.effects_library()
    br = lib.get("Bare Rack", {})
    check("Bare Rack updated to L5: 5 on companion",
          br.get("records", [{}])[0].get("do") == [{"mod": {"L5": 5, "kind": "companion"}}], str(br))

    # 2. layers_m applies to companion hits at both main hit and Returning Wave reflect
    comp = [{"c": 1.0, "dtype": "phys", "cd": 1.0, "tags": ("companion", "beast", "crane"), "comp_id": "beast:b1"}]
    fx_l5 = [{"id": "l5c", "on": "always", "do": [{"mod": {"L5": 50, "kind": "companion"}}]}]
    target = dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0)
    f1, A1, B1 = setup(a=dummy(layers=[0, 0, 0, 0, 0], M=1.0, companions=comp, effects=fx_l5), b=target)
    f1.plog = []
    f1.hit(A1, B1, 1.0, "phys", None, kind="companion", ctags=comp[0]["tags"], comp_id="beast:b1")
    check("companion hit reads layers_m (+50 L5 -> 1.5x)",
          abs((B1.hp_max - B1.hp) - A1.U_att * 1.5) < 1e-6, str(B1.hp_max - B1.hp))
    hit_rows = [r for r in f1.plog if r[0] == "hit"]
    check("companion plog stamps comp_id as art_id",
          len(hit_rows) == 1 and hit_rows[0][3] == "companion" and hit_rows[0][4] == "beast:b1", str(hit_rows))

    # Returning Wave reflect on companion hit also reads layers_m
    f_ref, Ar, Br = setup(
        a=dummy(layers=[0, 0, 0, 0, 0], M=1.0, ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0,
                companions=comp, effects=fx_l5),
        b=dummy(effects=_fx({"reflect_first": 1})),
    )
    f_ref.hit(Ar, Br, 1.0, "phys", None, kind="companion", ctags=comp[0]["tags"], comp_id="beast:b1")
    check("Returning Wave reflect on companion hit reads layers_m (+50 L5 -> 1.5x)",
          abs((Ar.hp_max - Ar.hp) - Ar.U_att * 1.5) < 1e-6, str(Ar.hp_max - Ar.hp))

    # 3. Companion hits skip gain_on_hit, decoys, PER_HIT ward fee, and stack_grant
    xw = [{"id": "ph", "model": "per_hit", "payload": {"phys": 100.0}, "cost": 0.10}]
    fx_sg = [
        {"id": "sg", "on": "always", "do": [{"mod": {"stack_grant": 2}}]},
        {"id": "comp_st", "on": "hit_landed", "filter": {"tags": ["beast:b1"]},
         "do": [{"stacks": {"el": "fire", "n": 0.5, "for": 4.0, "side": "foe", "kind": "debuff"}}]},
    ]
    f2, A2, B2 = setup(
        a=dummy(gain_on_hit=0.05, companions=comp, effects=fx_sg),
        b=dummy(ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=200.0, n_qi=2.0, wards=xw),
    )
    B2.decoys = 2
    A2.qi = 10.0
    b_qi0 = B2.qi
    f2.hit(A2, B2, 1.0, "phys", None, kind="companion", ctags=("beast:b1",), comp_id="beast:b1")
    check("companion hit skips decoys", B2.decoys == 2 and B2.avoided == 0, "decoys=%s avoided=%s" % (B2.decoys, B2.avoided))
    check("companion hit skips gain_on_hit", abs(A2.qi - 10.0) < 1e-9, str(A2.qi))
    check("companion hit skips PER_HIT ward fee while still meeting resistance",
          abs(B2.qi - b_qi0) < 1e-9 and (B2.hp_max - B2.hp) < A2.U_att * A2.b.M * 0.6,
          "b_qi=%s/%s dmg=%s" % (B2.qi, b_qi0, B2.hp_max - B2.hp))
    check("companion inline stacks skips owner stack_grant (+2)",
          abs(B2.count(B2.debuffs, "fire") - 0.5) < 1e-9, str(B2.count(B2.debuffs, "fire")))

    # 4. 4-state fled_side in Fight.run()
    f_flee = E.Fight(dummy(n_body=100.0), dummy(n_body=100.0), seed=1)
    f_flee.A.fled = True
    f_flee.B.fled = True
    # Run check via direct single-step: verify normal fight returns fled_side == "none"
    res_norm = E.Fight(dummy(M=5.0, n_body=0.5), dummy(M=1.0, n_body=0.5), seed=2).run()
    check("Fight.run() returns fled_side='none' on normal KO", res_norm.get("fled_side") == "none", str(res_norm.get("fled_side")))

    # 5. fight.py max_art_slots BadInput and max_companions BadInput naming second companion
    base_d = {
        "name": "cap17_test",
        "realm": 0,
        "layers": [0, 0, 0, 0, 0],
        "bonus_slots": -1,
        "arts": [
            {"id": "a1", "c_art": 1.0, "cost_share": 0.05, "cooldown": 2.0, "kind": "phys"},
            {"id": "a2", "c_art": 1.0, "cost_share": 0.05, "cooldown": 2.0, "kind": "phys"},
            {"id": "a3", "c_art": 1.0, "cost_share": 0.05, "cooldown": 2.0, "kind": "phys"},
        ],
    }
    raised_slots = False
    try:
        F.to_build(base_d, 0, [], "cap17_test")
    except F.BadInput:
        raised_slots = True
    check("fight.py raises BadInput when arts > max_art_slots (slots_by_realm + bonus_slots)", raised_slots)
    counts_c17 = F.build_counts({"realm": 0, "bonus_slots": -1, "arts": base_d["arts"][:2]})
    check("fight.py build_counts empty_art_slots respects bonus_slots=-1 (0 empty slots)",
          counts_c17["empty_art_slots"] == 0, str(counts_c17))

    comp_d = {
        "name": "cap17_comp",
        "realm": 0,
        "layers": [0, 0, 0, 0, 0],
        "max_companions": 1,
        "arts": [{"id": "a1", "c_art": 1.0, "cost_share": 0.05, "cooldown": 2.0, "kind": "phys"}],
        "companions": [
            {"c": 0.35, "dtype": "phys", "cd": 1.0, "comp_id": "beast:b1", "comp_name": "Alpha Wolf"},
            {"c": 0.35, "dtype": "cold", "cd": 1.0, "comp_id": "colony:c1", "comp_name": "Frost Swarm"},
        ],
    }
    err_msg = ""
    try:
        F.to_build(comp_d, 0, [], "cap17_comp")
    except F.BadInput as e:
        err_msg = str(e)
    check("fight.py raises BadInput naming second companion when len(companions) > max_companions",
          "Frost Swarm" in err_msg, err_msg)


# ---- Option B and Option A (user decision 2026-12-01): one Burn/Poison tick per applier and element a pulse;
# identical grants stored as one batch (Combat rule 7, Formulas F; Effects rule 9a; AC-EF-88)
def _ticks(f):
    f.plog = []
    return lambda: [(r[2], r[3], r[4]) for r in f.plog if r[0] == "tick"]


def _one_tick(a_eff=(), b_eff=(), src="A", el="fire", n=1):
    f, A, B = setup(a=dummy(effects=list(a_eff), counters=[{"id": "td"}]), b=dummy(effects=list(b_eff)))
    f.add_stacks(A if src == "A" else B, B, el, n, 6, False)
    seen = _ticks(f)
    f.t = 1000
    f.pulse(B)
    return seen()[0][2]


def t_dot_one_tick_per_applier():
    td = {"id": "td", "on": "tick_dealt", "do": [{"counter": {"id": "td", "add": 1}}]}
    f, A, B = setup(a=dummy(effects=[td], counters=[{"id": "td"}]), b=dummy())
    f.add_stacks(A, B, "fire", 2, 6, False)
    f.add_stacks(B, B, "fire", 4, 6, False)
    f.add_stacks(A, B, "fire", 3, 4, False)
    check("AC-EF-88: three batches, none identical to the last", len(B.debuffs) == 3, str(B.debuffs))
    get_seen = _ticks(f)
    f.t = 1000
    f.pulse(B)
    seen = get_seen()
    one_a = _one_tick([td])
    one_b = _one_tick(src="B")
    check("AC-EF-88: two Burn ticks, A's first (its first batch stands first), then B's",
          [(x[0], x[1]) for x in seen] == [("A", "fire"), ("B", "fire")], str(seen))
    check("AC-EF-88: A's tick is on 5 stacks, B's on 4",
          abs(seen[0][2] - 5 * one_a) <= 1e-9 * seen[0][2] and abs(seen[1][2] - 4 * one_b) <= 1e-9 * seen[1][2], str(seen))
    check("AC-EF-88: tick_dealt fires once for A", A.counters["td"] == 1, str(A.counters))
    # a group cleansed to 0 by an earlier tick's event does not tick; a partly cleansed one ticks on what is left
    for cut, left in ((100, 0), (1, 2)):
        robe = {"id": "robe", "on": "tick_taken", "filter": {"element": "fire"}, "do": [{"cleanse": {"el": "wood", "n": cut}}]}
        f, A, B = setup(b=dummy(effects=[robe]))
        f.add_stacks(A, B, "fire", 1, 6, False)
        f.add_stacks(A, B, "wood", 3, 6, False)
        get_seen = _ticks(f)
        f.t = 1000
        f.pulse(B)
        seen = get_seen()
        woods = [x for x in seen if x[1] == "wood"]
        if left == 0:
            check("a group cleansed to 0 by an earlier tick is skipped", seen and not woods, str(seen))
        else:
            one_w = _one_tick(b_eff=[robe], el="wood")
            check("a group cleansed mid-pulse ticks on the stacks left when it ticks (rule 7: read at the tick)",
                  len(woods) == 1 and abs(woods[0][2] - left * one_w) <= 1e-9 * woods[0][2], str(seen))


def t_identical_grants_merge():
    f, A, B = setup()
    f.add_stacks(A, B, "fire", 1, 6, False)
    f.add_stacks(A, B, "fire", 2, 6, False)
    check("Option A: an identical grant joins the last batch", len(B.debuffs) == 1 and B.debuffs[0][1] == 3, str(B.debuffs))
    f.add_stacks(A, B, "fire", 1, 4, False)
    f.add_stacks(A, B, "wood", 1, 6, False)
    f.add_stacks(A, B, "fire", 1, 6, False)
    check("another length or element stays apart; only the last batch is joined", len(B.debuffs) == 4, str(B.debuffs))
    f.add_stacks(A, B, "fire", 0.5, 6, False)
    check("a fractional debuff grant stays apart", len(B.debuffs) == 5, str(B.debuffs))
    f.add_stacks(A, B, "fire", 1, 6, False, mark="talisman")
    check("another mark stays apart", len(B.debuffs) == 6, str(B.debuffs))
    f.add_stacks(A, A, "fire", 1.5, 6, True)
    f.add_stacks(A, A, "fire", 1.5, 6, True)
    check("buffs join on any stacks", len(A.buffs) == 1 and A.buffs[0][1] == 3.0, str(A.buffs))
    ended = {"id": "e", "on": "batch_ended", "do": []}
    f, A, B = setup(a=dummy(effects=[ended]))
    f.add_stacks(A, B, "fire", 1, 6, False)
    f.add_stacks(A, B, "fire", 1, 6, False)
    check("a source with a batch_ended Effect keeps its batches apart", len(B.debuffs) == 2, str(B.debuffs))
    f, A, B = setup(b=dummy(effects=[ended]))
    f.add_stacks(A, B, "fire", 1, 6, False)
    f.add_stacks(A, B, "fire", 1, 6, False)
    check("so does a holder with one (Move the Sickness makes its batches the holder's)", len(B.debuffs) == 2, str(B.debuffs))
    f, A, B = setup(b=dummy(cleanse_share=0.5))
    f.add_stacks(A, B, "fire", 1, 6, False)
    f.add_stacks(A, B, "fire", 1, 6, False)
    check("no merging onto a side with a cleanse share", len(B.debuffs) == 2, str(B.debuffs))
    f, A, B = setup()
    A.protect["fire"] = {"for_first": None, "swap_buff": True}
    f.add_stacks(A, B, "fire", 1, 6, False)
    f.add_stacks(A, B, "fire", 1, 6, False)
    check("no merging under swap_buff (Embers Never Die)", len(B.debuffs) == 2, str(B.debuffs))


def t_m1_talismans_combat_and_phu_bao():
    """M1 Talismans Story 004 (m1-tl-004): AC-1..AC-3 Python engine parity tests."""
    # 1. AC-1: hoa_cau U_r[tier] * stage_eff scaling + zero-qi battery exemption
    hoa_t2 = E.Art("tal:hoa_cau:t2", c=2.6, cost=0.0, cd=3.0, element="fire", dtype="fire",
                   tags=("talisman", "hoa", "fire", "hit"), is_talisman=True, talisman_tier=2,
                   talisman_stock=3, talisman_template="hoa_cau", talisman_cost_cd_mult=1.21)
    hoa_t1 = E.Art("tal:hoa_cau:t1", c=2.6, cost=0.0, cd=3.0, element="fire", dtype="fire",
                   tags=("talisman", "hoa", "fire", "hit"), is_talisman=True, talisman_tier=1,
                   talisman_stock=2, talisman_template="hoa_cau", talisman_free_slot=True)
    target = dummy(realm=2, ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=20.0)
    a_cf = dummy(realm=2, stage_mult=1.30, M=1.0, layers=[0, 0, 0, 0, 0], crit=0.0,
                 gain_on_hit=0.05, leech_qi=0.05, leech_hp=0.05, arts=[hoa_t2, hoa_t1],
                 effects=[{"id": "qc", "on": "always", "do": [{"mod": {"qi_on_crit": 5.0}}]}])
    f1, A1, B1 = setup(a=a_cf, b=target)
    A1.qi = 10.0
    A1.hp = A1.hp_max * 0.5
    hp0_a = A1.hp
    hp0_b = B1.hp
    f1.hit(A1, B1, 2.6, "fire", hoa_t2, kind="art")
    dmg_t2 = hp0_b - B1.hp
    check("m1-tl-004 AC-1: T2 hoa_cau at CF stage 1.30 deals 134.56 pre-M",
          abs(dmg_t2 - 39.81 * 1.30 * 2.6) < 1e-6 and abs(round(dmg_t2, 2) - 134.56) < 1e-6, str(dmg_t2))
    check("m1-tl-004 AC-1: hoa_cau gains 0 spiritual power on hit/leech while keeping leech_hp",
          abs(A1.qi - 10.0) < 1e-9 and A1.hp > hp0_a, "qi=%s hp=%s->%s" % (A1.qi, hp0_a, A1.hp))
    hp1_b = B1.hp
    f1.hit(A1, B1, 2.6, "fire", hoa_t1, kind="art")
    dmg_t1 = hp1_b - B1.hp
    check("m1-tl-004 AC-1: T1 hoa_cau at CF uses stage_eff=1.0 -> 41.21",
          abs(dmg_t1 - 15.85 * 1.0 * 2.6) < 1e-6 and abs(round(dmg_t1, 2) - 41.21) < 1e-6, str(dmg_t1))
    check("m1-tl-004 AC-2: Formation +21% art_cost_pct sets hoa_cau opening cd to 3630 ms",
          A1.ready[0] == 3630, str(A1.ready[0]))

    # 2. AC-1: thanh_tam 0 RNG draws at supp=1.0 on 2-stack debuff, skips Embers Never Die & Moss Ledger & fatigue,
    #    and strips 1-stack Corpse Rot at 12.5% (supp=0.25)
    tt_t2 = E.Art("tal:thanh_tam:t2", c=0.0, cost=0.0, cd=6.0, element="water", dtype="phys",
                  tags=("talisman", "thuy", "cleanse"), is_talisman=True, talisman_tier=2,
                  talisman_stock=2, talisman_cleanse_share=0.5, talisman_cleanse_curses=1)
    f_cl, Ac, Bc = setup(
        a=dummy(realm=2, arts=[tt_t2]),
        b=dummy(realm=2, effects=[
            {"id": "end", "on": "fight_start", "do": [{"protect": {"el": "fire", "swap_buff": True}}]},
            {"id": "ml", "on": "fight_start", "do": [{"protect": {"el": "wood", "for_first": 4}}]},
        ]),
    )
    f_cl.fire_event(Bc, "fight_start", {})
    f_cl.add_stacks(Bc, Ac, "fire", 2, 10, False)
    f_cl.add_stacks(Bc, Ac, "wood", 2, 10, False)
    f_cl.add_stacks(Bc, Ac, "metal", 2, 10, False)
    f_cl.apply_status(Bc, Ac, {"id": "sundered", "stacks": 1, "dur": 5.0, "chance": 1.0})
    st_before = f_cl.rng_draws()
    rem_c = f_cl.talisman_cleanse(Ac, tt_t2)
    st_after = f_cl.rng_draws()
    check("m1-tl-004 AC-1: same-realm thanh_tam on 2-stack metal + 1 curse uses 0 RNG draws and skips Embers/Moss",
          st_before == st_after and abs(rem_c - 2.0) < 1e-9
          and abs(Ac.count(Ac.debuffs, "fire") - 2.0) < 1e-9
          and abs(Ac.count(Ac.debuffs, "wood") - 2.0) < 1e-9
          and abs(Ac.count(Ac.debuffs, "metal") - 1.0) < 1e-9
          and Ac.st("sundered") == 0,
          "rem=%s fire=%s wood=%s metal=%s sun=%s" % (rem_c, Ac.count(Ac.debuffs, "fire"),
                                                     Ac.count(Ac.debuffs, "wood"), Ac.count(Ac.debuffs, "metal"), Ac.st("sundered")))

    # T0 thanh_tam vs DT (realm 4, supp=0.25) on 1-stack Corpse Rot -> 12.5% roll
    tt_t0 = E.Art("tal:thanh_tam:t0", c=0.0, cost=0.0, cd=6.0, element="water", dtype="phys",
                  tags=("talisman", "thuy", "cleanse"), is_talisman=True, talisman_tier=0,
                  talisman_stock=2, talisman_cleanse_share=0.5, talisman_cleanse_curses=1)
    hits_cr = 0
    for sd in range(400):
        f_cr = E.Fight(dummy(realm=0, arts=[tt_t0]), dummy(realm=4), seed=sd + 10, order="fixed")
        f_cr.apply_status(f_cr.B, f_cr.A, {"id": "corpse_rot", "stacks": 1, "dur": 10.0, "chance": 1.0})
        if f_cr.talisman_cleanse(f_cr.A, tt_t0) > 0:
            hits_cr += 1
    check("m1-tl-004 AC-1: T0 vs DT 1-stack Corpse Rot strips ~12.5% (400 trials in [28, 75])",
          28 <= hits_cr <= 75, "hits=%d/400" % hits_cr)

    # 3. AC-2: W4_standing vs W4_shield separation on dual-payload ward in fight.py
    import fight as F
    d_dual = {
        "name": "dual_w4",
        "realm": 2,
        "layers": [0, 0, 0, 0, 0],
        "ward": {"ws_base": 0.0, "we": 0.0, "layers": [0, 0, 0, 0], "shield_prep_pts": 14.0},
        "wards": [{"id": "dual", "model": "reserved", "payload": "physical 100 points, shield 0.20", "payment": "reserved 0.10"}],
        "arts": [{"id": "a1", "c_art": 1.0, "cost_share": 0.05, "cooldown": 2.0, "kind": "phys"}],
    }
    b_dual = F.to_build(d_dual, 2, [], "dual_w4")
    w_ref = F.C["w_ref"]
    check("m1-tl-004 AC-2: huyen_thuan_phu scales shield payload (W4_shield=1.14) without altering resistance (W4_standing=1.00)",
          abs(b_dual.wards[0]["payload"]["phys"] - 100.0 / w_ref) < 1e-6
          and abs(b_dual.wards[0]["shield"] - 0.20 * 1.14 / w_ref) < 1e-6,
          str(b_dual.wards[0]))

    # 4. AC-3: Phu Bao blood-essence full-affordability (hp in {500, 121, 120, 2}), exemption from 3 Effects,
    #    Sleep stop_clock pause, mid-channel Silence interrupt, and direct hit 7768.62 / 6991.76 vs NS
    pb_spec = {
        "id": "pb:fire_t2", "tier": 2, "c_pb": 3.675, "M_pb": 53.10, "dtype": "fire", "element": "fire",
        "parts": [[1.0, "fire", "fire"]], "tags": ["talisman", "hit", "hoa", "fire"],
        "armed": True, "unarmed_reason": "Safety Latch SAFE",
        "ready_cd": 2.5, "ready_cd_ms": 2500, "windup_ms": 2000, "qi_share": 0.24, "blood_ratio": 0.50,
        "uses_per_fight": 1, "guards": [], "gate_conds": [], "neg_dmg_mult": 1.0,
    }
    three_fx = [
        {"id": "eff:Debt of Stone", "on": "art_fired", "scale": {"read": "event.hp_paid_share", "per": 0.02},
         "do": [{"stacks": {"el": "earth", "n": 1, "for": 15, "side": "own"}}]},
        {"id": "eff:Shield Pays the Blood", "on": "always", "do": [{"mod": {"shield_pays": 1, "healing": -20}}]},
        {"id": "eff:Whetstone Vow", "on": "always", "do": [{"mod": {"hp_cost_red": 0.5, "heal_cap": 0.8}}]},
    ]
    for hp_start, should_start in ((500.0, True), (121.0, True), (120.0, False), (2.0, False)):
        fp, Ap, Bp = setup(a=dummy(realm=0, body_shield=0.5, phu_bao=pb_spec, effects=three_fx), b=dummy(realm=2))
        Ap.hp_max = 1000.0
        Ap.hp = hp_start
        Ap.qi = 0.0
        bb0 = Ap.body_bar
        fp.t = 2500
        fp._try_start_pb(Ap, Bp)
        if should_start:
            check("m1-tl-004 AC-3: hp=%g affords 120 blood-essence HP (exempt from 3 Effects)" % hp_start,
                  Ap.pb_windup_until == 4500 and abs(Ap.hp - (hp_start - 120.0)) < 1e-6
                  and abs(Ap.body_bar - bb0) < 1e-6 and Ap.count(Ap.buffs, "earth") == 0.0
                  and abs(Ap.pb_blood_hp_paid - 120.0) < 1e-6,
                  "wu=%s hp=%s bb=%s/%s earth=%s" % (Ap.pb_windup_until, Ap.hp, Ap.body_bar, bb0, Ap.count(Ap.buffs, "earth")))
        else:
            check("m1-tl-004 AC-3: hp=%g waits cleanly (0 spend, 0 charge, no cd reset)" % hp_start,
                  Ap.pb_windup_until is None and abs(Ap.hp - hp_start) < 1e-6 and Ap.pb_ready == 2500
                  and "Insufficient Spiritual Power / Health for Blood-Essence" in Ap.pb_non_fire_reasons,
                  "wu=%s hp=%s ready=%s rsns=%s" % (Ap.pb_windup_until, Ap.hp, Ap.pb_ready, Ap.pb_non_fire_reasons))

    # Direct hit damage 7768.62 vs CF (realm 2) and 6991.76 vs NS (realm 3, supp=0.90)
    for foe_r, want_d in ((2, 7768.62), (3, 6991.76)):
        fd, Ad, Bd = setup(a=dummy(realm=0, phu_bao=pb_spec),
                           b=dummy(realm=foe_r, ward_pts=0.0, block=0.0, evade=0.0, body_pts=0.0, n_body=50.0))
        hp0 = Bd.hp
        fd._fire_phu_bao_strike(Ad, Bd)
        got_d = hp0 - Bd.hp
        check("m1-tl-004 AC-3: Phu Bao T2 Fire pre-defence damage vs realm %d = %.2f" % (foe_r, want_d),
              abs(round(got_d, 2) - want_d) < 1e-6, "got=%.6f" % got_d)

    # Sleep pauses pb_ready without resetting; mid-channel Silence aborts with 0 charge & resets pb_ready
    fs, As, Bs = setup(a=dummy(realm=0, phu_bao=pb_spec), b=dummy(realm=2))
    fs.t = 1000
    fs.stop_clock(As, 2000)
    check("m1-tl-004 AC-3: Sleep stop_clock pauses pb_ready (2500 + 2000 = 4500)", As.pb_ready == 4500, str(As.pb_ready))
    fs.t = 4500
    fs._try_start_pb(As, Bs)
    check("m1-tl-004 AC-3: windup opens at 4500 -> 6500", As.pb_windup_until == 6500, str(As.pb_windup_until))
    fs.t = 5000
    fs.apply_status(Bs, As, {"id": "silence", "stacks": 1, "dur": 2.0, "tag": "hoa", "chance": 1.0})
    check("m1-tl-004 AC-3: mid-channel Silence aborts windup, 0 charge spent, resets pb_ready to 7500",
          As.pb_windup_until is None and As.pb_charges_used == 0 and As.pb_ready == 7500
          and "Interrupted during windup" in As.pb_non_fire_reasons,
          "wu=%s used=%s ready=%s rsns=%s" % (As.pb_windup_until, As.pb_charges_used, As.pb_ready, As.pb_non_fire_reasons))


def _compile_beast_hook_py(hook, comp_id, scale, min_thresh, el_map):
    scaled_do = []
    for act in hook.get("do", []):
        if not isinstance(act, dict) or len(act) != 1:
            continue
        verb = next(iter(act.keys()))
        arg = act[verb] if isinstance(act[verb], dict) else {}
        if verb == "stacks":
            el = str(arg.get("el", ""))
            el_from = str(arg.get("el_from", ""))
            if el_from == "mapped_buff":
                mb = el_map.get("buff")
                if not mb:
                    continue
                el = str(mb)
            elif el_from == "mapped_debuff":
                md = el_map.get("debuff")
                if not md:
                    continue
                el = str(md)
            n_val = math.floor(float(arg.get("n", 0.0)) * scale * 100.0 + 1e-9) / 100.0
            if n_val < min_thresh:
                continue
            scaled_do.append({"stacks": {
                "el": el, "n": n_val, "for": float(arg.get("for", 4.0)),
                "side": str(arg.get("side", "foe")), "kind": str(arg.get("kind", "debuff")),
            }})
        elif verb == "status":
            raw_ch = float(arg.get("chance", 1.0)) * scale
            if raw_ch < min_thresh:
                continue
            scaled_do.append({"status": {
                "id": str(arg.get("id", "")), "stacks": int(arg.get("stacks", 1)),
                "dur": int(arg.get("dur", 3)), "chance": max(0.05, min(0.95, raw_ch)),
                "side": str(arg.get("side", "foe")),
            }})
        elif verb == "heal":
            sh = round(float(arg.get("share", 0.0)) * scale, 4)
            if sh > 0.0:
                scaled_do.append({"heal": {"of": str(arg.get("of", "health_max")), "share": sh}})
        elif verb == "gain_qi":
            sh_q = round(float(arg.get("share", 0.0)) * scale, 4)
            if sh_q > 0.0:
                scaled_do.append({"gain_qi": {"share": sh_q}})
        elif verb == "shield":
            bs = round(float(arg.get("body", 0.0)) * scale, 4)
            if bs > 0.0:
                scaled_do.append({"shield": {"body": bs}})
        elif verb == "mod":
            mod_out = {}
            has_stat = False
            for mk, mv_raw in arg.items():
                if mk in ("for", "stack"):
                    mod_out[mk] = mv_raw
                else:
                    mv = round(float(mv_raw) * scale, 2)
                    if abs(mv) > 1e-9:
                        mod_out[mk] = mv
                        has_stat = True
            if has_stat:
                scaled_do.append({"mod": mod_out})
    if not scaled_do:
        return None
    return {
        "id": "%s:%s" % (comp_id, str(hook.get("slot", "a"))),
        "on": str(hook.get("on", "hit_landed")),
        "filter": {"tags": [comp_id]},
        "limit": dict(hook.get("limit", {"per_pulse": 1})),
        "do": scaled_do,
    }


def _option_a_beast_build_file_py(beast_rec, assets_dir, injured_seasons=0, power_mult_override=None):
    with open(os.path.join(assets_dir, "combat_library.json"), encoding="utf-8") as fh:
        lib = json.load(fh)
    with open(os.path.join(assets_dir, "combat_engine.json"), encoding="utf-8") as fh:
        ce = json.load(fh)
    with open(os.path.join(assets_dir, "combat_rules.json"), encoding="utf-8") as fh:
        cr = json.load(fh)
    with open(os.path.join(assets_dir, "creatures_linh_thu.json"), encoding="utf-8") as fh:
        cfg_b = json.load(fh)
    with open(os.path.join(assets_dir, "cultivation_realms.json"), encoding="utf-8") as fh:
        realms_doc = json.load(fh)

    realm_ids = [r["id"] for r in realms_doc["realms"]]
    r_raw = realm_ids.index(beast_rec["realm"]) if beast_rec.get("realm") in realm_ids else 0
    r = max(0, min(len(lib["typical"]) - 1, r_raw))
    base = lib["typical"][r]
    stage = int(beast_rec.get("stage", 0))
    stage_step = float((realms_doc.get("ladder") or {}).get("stage_power_step", 0.37))
    base_stage_m = (1.0 + stage_step) ** max(0, min(3, stage))

    btags = list(beast_rec.get("tags", []))
    fid = str(beast_rec.get("family_id", ""))
    if not fid:
        for cand in cfg_b.get("family_inference_order", []):
            mt = cfg_b["beast_families"][cand].get("match_tags", [])
            if any(t in btags for t in mt):
                fid = cand
                break
    fdef = cfg_b["beast_families"].get(fid, {})

    # Rule 6 primary element resolution
    primary_el = str((beast_rec.get("combat") or {}).get("strikes", ""))
    if not primary_el:
        root = beast_rec.get("root") or {}
        for sub in ("variants", "elements"):
            m = root.get(sub) or {}
            if m:
                primary_el = sorted(m.keys(), key=lambda k: (-float(m[k]), k))[0]
                break
    if not primary_el and fdef:
        primary_el = str(fdef.get("default_element", ""))

    scope_el = ce["CHARACTER_MODS"]["scope_element"]
    elem_type = ce["ELEM_TYPE"]
    el = scope_el.get(primary_el, primary_el)
    if el not in E.ELEMENTS:
        el = ""
    art_el = "fire" if el == "light" else el
    if el in ("metal", "earth"):
        dtype = "phys"
    elif el and el in elem_type:
        dtype = elem_type[el]
    else:
        dtype = str(fdef.get("default_dtype", "phys"))
    art_kind = "phys" if dtype == "phys" else "elem"

    if power_mult_override is None:
        beast_cfg = cr.get("beast", {})
        pm_arr = beast_cfg.get("power_mult_by_realm")
        if isinstance(pm_arr, list) and len(pm_arr) > 0:
            pm = float(pm_arr[max(0, min(r, len(pm_arr) - 1))])
        else:
            pm = float(beast_cfg.get("power_mult", 1.1))
    else:
        pm = float(power_mult_override)
    m_beast = math.sqrt(max(0.01, pm))
    stage_mult = base_stage_m * m_beast
    n_body = float(base["n_body"]) * m_beast
    n_qi = float(base["n_qi"])
    ward = {"ws_base": float(base["ward"]["ws_base"])}

    purity = {}
    root = beast_rec.get("root") or {}
    for sub in ("elements", "variants"):
        for k, v in (root.get(sub) or {}).items():
            if k in scope_el and float(v) > 0.0:
                purity[scope_el[k]] = float(v)

    comp_id = "beast:" + str(beast_rec["key"])
    art_tags = [comp_id, "creature"] + ([fid] if fid else [])
    arts = [
        {
            "id": "beast_quick", "c_art": float(base["arts"][0]["c_art"]), "cost_share": 0.03,
            "cooldown": 2.0, "element": art_el, "kind": art_kind, "tags": list(art_tags),
        },
        {
            "id": "beast_heavy", "c_art": float(base["arts"][1]["c_art"]), "cost_share": 0.05,
            "cooldown": 4.0, "element": art_el, "kind": art_kind, "tags": list(art_tags),
        },
    ]

    effects = []
    if fdef:
        hook_min = float(cfg_b.get("hook_min_threshold", 0.10))
        inj_mult = float(cfg_b.get("injured_power_mult", 0.70))
        scale = 1.0 * (inj_mult if injured_seasons > 0 else 1.0)
        el_map = cfg_b.get("element_stack_map", {}).get(el, {})
        hooks_map = fdef.get("hooks", {})
        hooks = hooks_map.get(primary_el, hooks_map.get("default", []))
        for h in hooks:
            eff = _compile_beast_hook_py(h, comp_id, scale, hook_min, el_map)
            if eff is not None:
                effects.append(eff)

    return {
        "name": str(beast_rec.get("name_hv", beast_rec["key"])),
        "realm": r,
        "layers": list(base["layers"]),
        "n_body": n_body,
        "n_qi": n_qi,
        "ward": ward,
        "arts": arts,
        "purity": purity,
        "effects": effects,
        "stage_mult": stage_mult,
    }


def t_m2_nb_004_standalone_beast_compile_parity():
    """m2-nb-004 AC-3 / AC-NB-20: Option A standalone c.is_beast compilation & fight.py parity across all 21 beasts."""
    import fight as F
    root_dir = F.find_root()
    assets_dir = os.path.join(root_dir, "assets", "data")
    with open(os.path.join(assets_dir, "world_history.json"), encoding="utf-8") as fh:
        wh = json.load(fh)
    beasts = wh.get("beasts", [])
    # MP-31 expanded authored beasts beyond the original 36 (seeding wild authored Spirit Beasts).
    check("m2-nb-004 AC-3: world_history.json has at least 36 authored beasts", len(beasts) >= 36, "got=%d" % len(beasts))

    allowed_bfc_keys = {
        "name", "realm", "layers", "n_body", "n_qi", "ward", "arts", "purity", "effects", "stage_mult",
    }
    for b in beasts:
        d = _option_a_beast_build_file_py(b, assets_dir, injured_seasons=0)
        check("m2-nb-004 AC-3 (%s): strictly existing BuildFileCompiler.KEYS" % b["key"],
              set(d.keys()).issubset(allowed_bfc_keys) and set(d.keys()).issubset(F.TOP_KEYS),
              str(set(d.keys()) - allowed_bfc_keys))
        notes = []
        eb = F.to_build(d, d["realm"], notes, b["key"])
        check("m2-nb-004 AC-3 (%s): compiles in fight.py with 2 arts & valid M/ward_pts" % b["key"],
              len(eb.arts) == 2 and eb.M > 0.0 and eb.ward_pts > 0.0 and len(eb.effects) >= 1,
              "arts=%d M=%.4f ward=%.2f eff=%d" % (len(eb.arts), eb.M, eb.ward_pts, len(eb.effects)))

    # Exact ngoc_dieu assertions (healthy & injured) + headless native fight smoke
    with open(os.path.join(assets_dir, "combat_rules.json"), encoding="utf-8") as fh:
        cr_live = json.load(fh)
    bcfg_live = cr_live.get("beast", {})
    pm_arr_live = bcfg_live.get("power_mult_by_realm")
    pm_kd = float(pm_arr_live[2]) if isinstance(pm_arr_live, list) and len(pm_arr_live) > 2 else float(bcfg_live.get("power_mult", 1.1))
    m_kd = math.sqrt(max(0.01, pm_kd))
    ngoc = [b for b in beasts if b.get("key") == "ngoc_dieu"][0]
    d_ngoc = _option_a_beast_build_file_py(ngoc, assets_dir, injured_seasons=0)
    eb_ngoc = F.to_build(d_ngoc, 2, [], "ngoc_dieu")
    check("m2-nb-004 AC-3 ngoc_dieu: exact Option A F8 numbers",
          abs(d_ngoc["stage_mult"] - m_kd) <= 1e-4
          and abs(d_ngoc["n_body"] - 1.0883 * m_kd) <= 1e-4
          and abs(d_ngoc["stage_mult"] * (d_ngoc["n_body"] / 1.0883) - pm_kd) <= 1e-3
          and abs(d_ngoc["n_qi"] - 1.053) <= 1e-6
          and abs(d_ngoc["ward"]["ws_base"] - 47.9) <= 1e-6
          and d_ngoc["purity"] == {"water": 40.0, "ice": 52.0}
          and len(eb_ngoc.arts) == 2
          and eb_ngoc.arts[0].name == "beast_quick" and abs(eb_ngoc.arts[0].c - 1.773) <= 1e-6
          and eb_ngoc.arts[1].name == "beast_heavy" and abs(eb_ngoc.arts[1].c - 2.655) <= 1e-6
          and eb_ngoc.arts[0].element == "ice" and eb_ngoc.arts[0].dtype == "elem"
          and len(eb_ngoc.effects) == 2,
          "sm=%.5f nb=%.5f nq=%.4f ws=%.2f pur=%s eff=%d pm_kd=%.4f" % (
              d_ngoc["stage_mult"], d_ngoc["n_body"], d_ngoc["n_qi"],
              d_ngoc["ward"]["ws_base"], d_ngoc["purity"], len(eb_ngoc.effects), pm_kd))

    d_inj = _option_a_beast_build_file_py(ngoc, assets_dir, injured_seasons=2)
    check("m2-nb-004 AC-3 ngoc_dieu injured: scales Effects A & B by 0.70",
          abs(d_inj["effects"][0]["do"][0]["stacks"]["n"] - 0.70) <= 1e-6
          and abs(d_inj["effects"][1]["do"][0]["gain_qi"]["share"] - 0.0035) <= 1e-6,
          str(d_inj["effects"]))

    # Floor guard: power_mult <= 0 -> sqrt(max(0.01, pm)) == 0.1
    d_floor = _option_a_beast_build_file_py(ngoc, assets_dir, injured_seasons=0, power_mult_override=-2.0)
    check("m2-nb-004 AC-3 floor guard: power_mult <= 0 clamps to sqrt(0.01) == 0.1",
          abs(d_floor["stage_mult"] - 0.1) <= 1e-6 and abs(d_floor["n_body"] - 0.10883) <= 1e-5,
          "sm=%.5f nb=%.5f" % (d_floor["stage_mult"], d_floor["n_body"]))

    # Native C++ headless fight smoke with ngoc_dieu vs typical CF
    typ_cf = F.to_build(F.enemy_file("typical", 2), 2, [], "typical-r2")
    res_f = E.Fight(eb_ngoc, typ_cf, seed=42).run()
    check("m2-nb-004 AC-3 ngoc_dieu: headless fight resolves cleanly",
          isinstance(res_f, dict) and res_f.get("win") in ("A", "B", "draw") and float(res_f.get("t", 0.0)) > 0.0,
          str(res_f))


def t_m2_gd_006_tree_effects_and_burning_lifespan():
    """m2-gd-006 AC-2 & AC-3: Alchemist's Heart (pill_double), Earth Vein Tap (field_up/no_regen), Burning Lifespan (burn_life/life_costs)."""
    import fight as F
    root_dir = F.find_root()
    with open(os.path.join(root_dir, "assets", "data", "combat_effects.json"), encoding="utf-8") as fh:
        ce = json.load(fh)["effects"]

    # Zero Pending/not_run on the 4 out-of-fight/hybrid Effects + Burning Lifespan
    for ename in ("Spirit Garden", "Sun That Never Sets", "Alchemist's Heart", "Earth Vein Tap", "Burning Lifespan"):
        ed = ce[ename]
        check("m2-gd-006 %s: no not_run/pending" % ename,
              not ed.get("not_run") and not ed.get("pending"), str(ed))

    # 1) Alchemist's Heart (#2978): first combat burn_pill doubles stacks and fires pill_burned twice once per fight
    ah_recs = [dict(r) for r in ce["Alchemist's Heart"]["records"]]
    for r in ah_recs:
        r.pop("fixed", None)
    burn = {"id": "p", "on": "always", "do": []}
    f, A, B = setup(a=dummy(effects=ah_recs, pill={"element": "fire", "grade": 2}))
    f.event_trace_enable(True)
    f.do(A, burn, [{"burn_pill": {}}], 1.0, {})
    seen = [ev for ev in f.get_event_trace() if ev["event"] == "pill_burned"]
    check("m2-gd-006 Alchemist's Heart: grade-2 Fire pill doubled to 16 stacks & 2 pill_burned events",
          B.count(B.debuffs, "fire") == 16 and len(seen) == 2 and bool(A.pill_doubled),
          "stacks=%d seen=%d doubled=%s" % (B.count(B.debuffs, "fire"), len(seen), A.pill_doubled))
    # Even if pill_used is reset to simulate a second pill in the same fight, pill_double is once per fight
    f.do(A, burn, [{"burn_pill": {}}], 1.0, {})
    check("m2-gd-006 Alchemist's Heart: pill still single-use per fight",
          B.count(B.debuffs, "fire") == 16, str(B.count(B.debuffs, "fire")))

    # 2) Earth Vein Tap (#3839): +0.0175 regen when own.field_up >= 1, no_regen when own.field_up == 0
    evt_recs = [dict(r) for r in ce["Earth Vein Tap"]["records"]]
    for r in evt_recs:
        r.pop("fixed", None)

    # 2a) Standing laid formation (formation_standing=True) -> field_up == 1 -> regen +0.0175, no_regen == 0
    b_stand = dummy(effects=evt_recs)
    b_stand.formation_standing = True
    f_st, A_st, _ = setup(a=b_stand)
    check("m2-gd-006 Earth Vein Tap (laid formation): field_up == 1, regen +0.0175, no_regen == 0",
          f_st.read(A_st, "own.field_up") == 1.0
          and abs(f_st.mod(A_st, "regen") - 0.0175) <= 1e-9
          and f_st.mod(A_st, "no_regen") == 0.0,
          "fu=%.1f reg=%.6f nr=%.1f" % (f_st.read(A_st, "own.field_up"), f_st.mod(A_st, "regen"), f_st.mod(A_st, "no_regen")))

    # 2b) Ambush / no formation standing (formation_standing=False) -> field_up == 0 -> regen 0, no_regen >= 1
    b_amb = dummy(effects=evt_recs)
    b_amb.formation_standing = False
    f_am, A_am, _ = setup(a=b_amb)
    check("m2-gd-006 Earth Vein Tap (ambush/no formation): field_up == 0, regen 0, no_regen >= 1",
          f_am.read(A_am, "own.field_up") == 0.0
          and abs(f_am.mod(A_am, "regen")) <= 1e-9
          and f_am.mod(A_am, "no_regen") >= 1.0,
          "fu=%.1f reg=%.6f nr=%.1f" % (f_am.read(A_am, "own.field_up"), f_am.mod(A_am, "regen"), f_am.mod(A_am, "no_regen")))

    # 2c) Dynamic field stance activation/break mid-fight switches immediately between +0.0175 regen and no_regen
    states = [{"id": "vein_field", "tags": ["field"], "mods": {}, "dur": 3.0}]
    f_dyn, A_dyn, _ = setup(a=dummy(effects=evt_recs, states=states))
    qm = A_dyn.qi_max()
    A_dyn.qi = 0.5 * qm
    qi_0 = A_dyn.qi
    f_dyn.pulse(A_dyn)
    check("m2-gd-006 Earth Vein Tap (no field yet): 0 qi regen",
          abs(A_dyn.qi - qi_0) <= 1e-9, "qi=%.6f vs %.6f" % (A_dyn.qi, qi_0))
    f_dyn.do(A_dyn, {"id": "s", "on": "always", "do": []}, [{"state": {"set": "vein_field", "dur": 3.0}}], 1.0, {})
    check("m2-gd-006 Earth Vein Tap (field stance up): field_up == 1 & regen +0.0175",
          f_dyn.read(A_dyn, "own.field_up") == 1.0 and abs(f_dyn.mod(A_dyn, "regen") - 0.0175) <= 1e-9)
    qi_1 = A_dyn.qi
    f_dyn.pulse(A_dyn)
    # Base regen_base + curved Earth Vein Tap (+0.0175 = +50% linh_luc_regen_inc_pct)
    kk = float(E.K["regen_k"])
    expected_gain = (float(E.K["regen_base"]) + kk * math.log(1.0 + 0.0175 / kk)) * qm
    check("m2-gd-006 Earth Vein Tap (field stance up): qi regenerates with +0.0175 curved bonus",
          abs((A_dyn.qi - qi_1) - expected_gain) <= 1e-6,
          "gain=%.6f expected=%.6f" % (A_dyn.qi - qi_1, expected_gain))
    # Field breaks (state clears) -> immediately back to 0 regen
    f_dyn.do(A_dyn, {"id": "s", "on": "always", "do": []}, [{"state": {"clear": "vein_field"}}], 1.0, {})
    qi_2 = A_dyn.qi
    f_dyn.pulse(A_dyn)
    check("m2-gd-006 Earth Vein Tap (field broken): immediately switches back to 0 regen",
          f_dyn.read(A_dyn, "own.field_up") == 0.0 and abs(A_dyn.qi - qi_2) <= 1e-9,
          "fu=%.1f qi=%.6f vs %.6f" % (f_dyn.read(A_dyn, "own.field_up"), A_dyn.qi, qi_2))

    # 3) Burning Lifespan (#2893, AC-EF-39): fires at hp_share <= 0.30 once per fight, reports 0.02 * L_base on win & loss
    bl_recs = [dict(r) for r in ce["Burning Lifespan"]["records"]]
    for r in bl_recs:
        r.pop("fixed", None)
    bl_ctrs = [dict(c) for c in ce["Burning Lifespan"].get("counters", [])]

    # 3a) Winning fight where A drops <= 30% HP at realm 1 (L_base = 200 -> 4.0 years)
    strong_finisher = E.Art("finisher", 4.0, 0.01, 1.5, element="fire", dtype="elem")
    weak_poke = E.Art("poke", 0.3, 0.01, 1.0, element="metal", dtype="phys")
    a_win = dummy(realm=1, M=1.0, arts=[strong_finisher], effects=bl_recs, counters=bl_ctrs, ward_pts=0, block=0)
    b_lose = dummy(realm=1, M=0.4, arts=[weak_poke], ward_pts=0, block=0)
    res_win = E.Fight(a_win, b_lose, seed=7, setup={"start_health_share": 0.25}).run()
    check("m2-gd-006 Burning Lifespan (win, realm 1 L=200): life_costs.A == 4.0",
          res_win["win"] == "A"
          and abs(float(res_win["life_costs"]["A"]) - 4.0) <= 1e-6
          and abs(float(res_win["life_costs"]["B"])) <= 1e-6,
          str(res_win))

    # 3b) Losing fight where A drops <= 30% HP at realm 1 (L_base = 200 -> 4.0 years)
    a_lose = dummy(realm=1, M=0.2, arts=[weak_poke], effects=bl_recs, counters=bl_ctrs, ward_pts=0, block=0)
    b_win = dummy(realm=1, M=2.0, arts=[strong_finisher], ward_pts=0, block=0)
    res_loss = E.Fight(a_lose, b_win, seed=7).run()
    check("m2-gd-006 Burning Lifespan (loss, realm 1 L=200): life_costs.A == 4.0",
          res_loss["win"] == "B"
          and abs(float(res_loss["life_costs"]["A"]) - 4.0) <= 1e-6,
          str(res_loss))

    # 3c) Clean win where A never drops <= 30% HP -> life_costs.A == 0.0
    a_clean = dummy(realm=1, M=3.0, arts=[strong_finisher], effects=bl_recs, counters=bl_ctrs, ward_pts=500, block=50)
    b_fragile = dummy(realm=1, M=0.2, arts=[weak_poke], ward_pts=0, block=0)
    res_clean = E.Fight(a_clean, b_fragile, seed=7).run()
    check("m2-gd-006 Burning Lifespan (never <= 30% HP): life_costs.A == 0.0",
          res_clean["win"] == "A"
          and abs(float(res_clean["life_costs"]["A"])) <= 1e-6,
          str(res_clean))


def t_track_b1_catalogue_statuses_and_r27_rules():
    """Track B Lane B1: 16 new catalogue statuses/curses + R27/R28 status extensions."""
    # 1) MAXST bump: > 32 statuses loaded cleanly
    check("B1: STATUS catalogue has >= 34 entries (> old MAXST 32)", len(E.STATUS) >= 34, str(len(E.STATUS)))

    # 2) eroded: curse, dur 4, cap 5, res_all -12 per stack
    f, A, B = setup(b=dummy(ward_pts=0, block=0))
    for _ in range(7):
        f.apply_status(A, B, {"id": "eroded", "stacks": 1})
    check("B1 eroded: capped at 5 stacks, dur 4s",
          B.statuses["eroded"]["stacks"] == 5 and B.statuses["eroded"]["until"] == f.t + 4000,
          str(B.statuses.get("eroded")))
    hp0 = B.hp
    f.defend(A, B, 100.0, "fire", None, False)
    check("B1 eroded: 5 stacks -> -60 res_all -> 100 dmg deals 160",
          abs((hp0 - B.hp) - 160.0) <= 1e-6, "dealt=%.4f" % (hp0 - B.hp))

    # 3) weighed (0.15), paralytic (0.10, tag poison), snared (0.03 speed, 0.01 evade, cap 10, not no_flee)
    art4 = E.Art("slow_test", 1.0, 0.01, 4.0)
    f, A, B = setup(a=dummy(arts=[art4]))
    f.apply_status(B, A, {"id": "weighed"})
    f.t = A.ready[0]
    f.act(A)
    expected_w = f.t + E.ms(4.0 / 0.85)
    check("B1 weighed: 4s art cooldown -> 4/0.85 s", A.ready[0] == expected_w,
          "got=%d exp=%d" % (A.ready[0], expected_w))

    f, A, B = setup(a=dummy(arts=[art4]))
    f.apply_status(B, A, {"id": "paralytic"})
    f.t = A.ready[0]
    f.act(A)
    expected_p = f.t + E.ms(4.0 / 0.90)
    check("B1 paralytic: 4s art cooldown -> 4/0.90 s", A.ready[0] == expected_p,
          "got=%d exp=%d" % (A.ready[0], expected_p))

    f, A, B = setup(a=dummy(arts=[art4], evade=0.30, ward_pts=0, block=0))
    for _ in range(12):
        f.apply_status(B, A, {"id": "snared", "stacks": 1})
    check("B1 snared: capped at 10 stacks", A.statuses["snared"]["stacks"] == 10, str(A.statuses.get("snared")))
    check("B1 snared: evade_chance reduced by 0.10 (0.30 -> 0.20)",
          abs(f.evade_chance(B, A) - 0.20) <= 1e-9, "ev=%.6f" % f.evade_chance(B, A))
    f.t = A.ready[0]
    f.act(A)
    expected_s = f.t + E.ms(4.0 / 0.70)
    check("B1 snared: 10 stacks -> 4/0.70 s cooldown", A.ready[0] == expected_s,
          "got=%d exp=%d" % (A.ready[0], expected_s))

    # 4) heat_haze (acc_down 0.05, refresh), blinded (acc_down 0.10, crit_down 0.05, cap 3), fogged (acc_down 0.01, cap 10)
    f, A, B = setup(a=dummy(acc=0.20, crit=0.25), b=dummy(evade=0.20, ward_pts=0, block=0))
    f.apply_status(B, A, {"id": "heat_haze"})
    check("B1 heat_haze: acc_down 0.05 raises defender evade_chance from 0.00 to 0.05",
          abs(f.evade_chance(A, B) - 0.05) <= 1e-9, "ev=%.6f" % f.evade_chance(A, B))
    f.t = 1000
    f.apply_status(B, A, {"id": "heat_haze"})
    check("B1 heat_haze: refreshes until to t + 2000", A.statuses["heat_haze"]["until"] == 3000)

    f, A, B = setup(a=dummy(acc=0.20, crit=0.15), b=dummy(evade=0.10, ward_pts=0, block=0))
    for _ in range(5):
        f.apply_status(B, A, {"id": "blinded", "stacks": 1})
    check("B1 blinded: capped at 3 stacks", A.statuses["blinded"]["stacks"] == 3)
    # p_ev = 0.10 - 0.20 + 0.30 = 0.20
    check("B1 blinded: 3 stacks acc_down 0.30 -> evade_chance 0.20",
          abs(f.evade_chance(A, B) - 0.20) <= 1e-9, "ev=%.6f" % f.evade_chance(A, B))
    # crit_down = 3 * 0.05 = 0.15 -> crit 0.15 - 0.15 = 0.00 (no crits over 40 hits)
    f_b, A_b, B_b = setup(a=dummy(crit=0.15, acc=1.0), b=dummy(evade=0.0, ward_pts=0, block=0))
    f_b.apply_status(B_b, A_b, {"id": "blinded", "stacks": 3})
    base_d = None
    all_non_crit = True
    for _ in range(40):
        h0 = B_b.hp
        f_b.hit(A_b, B_b, 1.0, "phys", None, "art")
        dealt = h0 - B_b.hp
        B_b.hp = B_b.hp_max
        if base_d is None:
            base_d = dealt
        elif abs(dealt - base_d) > 1e-6:
            all_non_crit = False
    check("B1 blinded: 3 stacks crit_down 0.15 eliminates 15% base crit", all_non_crit)

    f, A, B = setup(a=dummy(acc=0.10), b=dummy(evade=0.10))
    for _ in range(12):
        f.apply_status(B, A, {"id": "fogged", "stacks": 1})
    check("B1 fogged: capped at 10 stacks, acc_down 0.10 -> evade_chance 0.10",
          A.statuses["fogged"]["stacks"] == 10 and abs(f.evade_chance(A, B) - 0.10) <= 1e-9)

    # 5) veiled: self-buff (not a curse), foe_acc_down 0.25, ends_on_own_hit
    f, A, B = setup(a=dummy(acc=0.0, ward_pts=0, block=0), b=dummy(evade=0.0, ward_pts=0, block=0))
    f.apply_status(B, B, {"id": "veiled"})
    check("B1 veiled: not a curse (curses == 0)", f.read(B, "own.curses") == 0.0)
    check("B1 veiled: foe_acc_down 0.25 -> evade_chance(A, B) == 0.25",
          abs(f.evade_chance(A, B) - 0.25) <= 1e-9, "ev=%.6f" % f.evade_chance(A, B))
    # B lands a direct hit on A -> veiled ends immediately
    f.hit(B, A, 1.0, "phys", None, "art")
    check("B1 veiled: ends on own hit", "veiled" not in B.statuses, str(B.statuses))

    # 6) drowned: qi tick (not a curse), dur 3, cap 1, on_qi, qi_pct 0.006, skips shields
    f_d, A_d, B_d = setup(b=dummy(ward_pts=500, block=50, shields=[E.Shield(size=1.0)],
                                  effects=_fx({"no_regen": 1})))
    f_d.apply_status(A_d, B_d, {"id": "drowned"})
    check("B1 drowned: not a curse (curses == 0)", f_d.read(B_d, "own.curses") == 0.0)
    qm_d = B_d.qi_max()
    B_d.qi = qm_d * 0.5
    qi0 = B_d.qi
    sh0 = B_d.wshields[0]["left"]
    f_d.t = 1000
    f_d.pulse(B_d)
    check("B1 drowned: drains 0.006 * qi_max per pulse and skips ward shield",
          abs((qi0 - B_d.qi) - 0.006 * qm_d) <= 1e-6 and abs(B_d.wshields[0]["left"] - sh0) <= 1e-9,
          "drain=%.6f exp=%.6f" % (qi0 - B_d.qi, 0.006 * qm_d))

    # 7) rift: curse, dur 3, cap 5, ward_shield_stop_down 0.06 per stack
    f, A, B = setup(b=dummy(ward_pts=0, block=0, shields=[E.Shield(size=1.0)]))
    f.apply_status(A, B, {"id": "rift", "stacks": 5})
    hp0, sh0 = B.hp, B.wshields[0]["left"]
    f.defend(A, B, 100.0, "phys", None, False)
    check("B1 rift: 5 stacks drops ward shield stop from 1.00 to 0.70 (70 soaked, 30 to HP)",
          abs((sh0 - B.wshields[0]["left"]) - 70.0) <= 1e-6 and abs((hp0 - B.hp) - 30.0) <= 1e-6,
          "soak=%.4f hp_lost=%.4f" % (sh0 - B.wshields[0]["left"], hp0 - B.hp))

    # 8) pressed: curse, dur 2, cap 1, ignore_block: true
    f, A, B = setup(b=dummy(ward_pts=0, block=2000.0))
    hp0 = B.hp
    f.defend(A, B, 50.0, "phys", None, False)
    check("B1 pressed control: 2000 block stops 50 dmg completely", abs(hp0 - B.hp) <= 1e-9)
    f.apply_status(A, B, {"id": "pressed"})
    hp1 = B.hp
    f.defend(A, B, 50.0, "phys", None, False)
    check("B1 pressed: ignores block -> full 50 dmg reaches HP",
          abs((hp1 - B.hp) - 50.0) <= 1e-6, "lost=%.4f" % (hp1 - B.hp))

    # 9) sealed_qi: curse, dur 3, cap 1, qi_spend_cap_pulse 0.08 of qi_max per pulse
    # cost_scale = 0.5 -> art.cost = 0.10 spends 0.05 * qi_base (== 0.05 * qi_max with no Water stacks)
    art_small = E.Art("small", 1.0, 0.10, 1.0)
    art_big = E.Art("big", 1.0, 0.20, 1.0)
    f, A, B = setup(a=dummy(arts=[art_small, art_big]))
    f.apply_status(B, A, {"id": "sealed_qi"})
    ok1 = f.pay(A, art_small)
    ok2 = f.pay(A, art_small)
    ok_big = f.pay(A, art_big)
    check("B1 sealed_qi: first 0.05 art pays, second 0.05 in same pulse blocked (0.10 > 0.08), 0.10 art blocked",
          ok1 and (not ok2) and (not ok_big), "ok1=%s ok2=%s ok_big=%s" % (ok1, ok2, ok_big))
    f.t = 1000
    f.pulse(A)
    ok3 = f.pay(A, art_small)
    check("B1 sealed_qi: cap resets on next pulse", ok3)

    # 10) afraid: counted 1-in-4 hesitation delaying next art by 0.5 s via R1 delay_timer falloff/resist
    art_fast = E.Art("jab", 0.1, 0.0, 1.0)
    f, A, B = setup(a=dummy(arts=[art_fast], ward_pts=0, block=0), b=dummy(ward_pts=0, block=0))
    f.apply_status(B, A, {"id": "afraid", "dur": 10})
    # Attempt 1, 2, 3 fire at t=1000, 2000, 3000; attempt 4 at t=4000 hesitates -> ready becomes 4500!
    fired_counts = []
    for ts in (1000, 2000, 3000, 4000):
        f.t = ts
        A.ready[0] = ts
        f.act(A)
        fired_counts.append((ts, A.fired[0], A.ready[0]))
    check("B1 afraid: 1st-3rd fire, 4th hesitates by 500ms (4000 -> 4500)",
          fired_counts[0][1] == 1 and fired_counts[1][1] == 2 and fired_counts[2][1] == 3
          and fired_counts[3][1] == 3 and fired_counts[3][2] == 4500,
          str(fired_counts))
    # With timer_resist 50: 4th hesitates by 250ms
    f2, A2, B2 = setup(a=dummy(arts=[art_fast], timer_resist=50.0, ward_pts=0, block=0), b=dummy(ward_pts=0, block=0))
    f2.apply_status(B2, A2, {"id": "afraid", "dur": 10})
    for ts in (1000, 2000, 3000, 4000):
        f2.t = ts
        A2.ready[0] = ts
        f2.act(A2)
    check("B1 afraid: timer_resist 50 halves hesitation delay to 250ms", A2.fired[0] == 3 and A2.ready[0] == 4250,
          "fired=%d ready=%d" % (A2.fired[0], A2.ready[0]))

    # 11) possessed: foe's next fired damaging art also hits itself for 30% then consumes possessed
    art_heal = E.Art("mend", 0.0, 0.0, 1.0, heal=0.1)
    art_nuke = E.Art("nuke", 2.0, 0.0, 2.0, dtype="phys")
    f, A, B = setup(a=dummy(M=1.0, crit=0.0, arts=[art_heal, art_nuke], ward_pts=0, block=0),
                    b=dummy(crit=0.0, ward_pts=0, block=0))
    f.apply_status(B, A, {"id": "possessed"})
    # Fire non-damaging art first -> possessed stays!
    A.ready[0] = 1000
    A.ready[1] = 5000
    A.basic_ready = 99999
    f.t = 1000
    f.act(A)
    check("B1 possessed: non-damaging art does not consume possessed", "possessed" in A.statuses)
    # Now fire damaging art -> B takes 100%, A takes 30% self-echo, possessed consumed
    hp_a0, hp_b0 = A.hp, B.hp
    A.ready[0] = 99999
    A.ready[1] = 2000
    f.t = 2000
    f.act(A)
    b_lost = hp_b0 - B.hp
    a_lost = hp_a0 - A.hp
    check("B1 possessed: damaging art echoes 30% onto caster and consumes possessed",
          "possessed" not in A.statuses and b_lost > 0.0 and abs(a_lost - 0.30 * b_lost) <= 1e-6,
          "a_lost=%.4f b_lost=%.4f st=%s" % (a_lost, b_lost, A.statuses))

    # 12) hooked: no_flee + off_guard
    f, A, B = setup(a=dummy(ward_pts=0, block=0),
                    b=dummy(evade=0.4, ward_pts=0, block=0, arts=[E.Art("run", 0.0, 0.0, 1.0, escape=0.95)]))
    f.apply_status(A, B, {"id": "hooked"})
    check("B1 hooked: off_guard -> evade_chance 0 and all 40 hits land",
          f.evade_chance(A, B) == 0.0 and _hits_landed(f, A, B, 40) == 40)
    B.ready[0] = 1000
    f.t = 1000
    f.act(B)
    f.t = B.channel_until
    f.escape_rolls()
    check("B1 hooked: no_flee -> escape fails", not B.fled)

    # 13) ghost_fire: soul tick, c_tick 0.10, meets soul_res only (skips phys/ward/body shields)
    f, A, B = setup(a=dummy(M=1.0),
                    b=dummy(ward_pts=1000.0, block=500.0, body_shield=0.5, soul_res=100.0,
                            shields=[E.Shield(size=1.0)]))
    f.apply_status(A, B, {"id": "ghost_fire", "stacks": 2})
    hp0, sh0, body0 = B.hp, B.wshields[0]["left"], B.body_bar
    f.t = 1000
    f.pulse(B)
    expected_gf = A.U_att * 0.10 * 2.0 * 1.0 / (1.0 + 100.0 / 100.0)
    check("B1 ghost_fire: meets soul_res only, bypasses ward/body shields & block",
          abs((hp0 - B.hp) - expected_gf) <= 1e-6
          and abs(B.wshields[0]["left"] - sh0) <= 1e-9
          and abs(B.body_bar - body0) <= 1e-9,
          "lost=%.6f exp=%.6f" % (hp0 - B.hp, expected_gf))

    # 14) R27 dur_stack (StatusSpec + MK_STATUS_DUR_STACK)
    f, A, B = setup()
    f.t = 0
    f.apply_status(A, B, {"id": "exposed"})  # dur 3 -> until 3000
    f.t = 1000
    f.apply_status(A, B, {"id": "exposed", "dur_stack": True})  # rem 2000 + 3000 = 5000 -> until 6000 (at clamp t+5000)
    check("B1 R27 dur_stack on StatusSpec: exposed stacks to t + curse_duration_max (6000)",
          B.statuses["exposed"]["until"] == 6000, str(B.statuses["exposed"]))
    f.apply_status(A, B, {"id": "exposed", "dur_stack": True})
    check("B1 R27 dur_stack clamp: stays clamped at t + 5000 (6000)",
          B.statuses["exposed"]["until"] == 6000, str(B.statuses["exposed"]))

    f2, A2, B2 = setup(a=dummy(effects=_fx({"status_dur_stack": 1, "status": "exposed"})))
    f2.t = 0
    f2.apply_status(A2, B2, {"id": "exposed"})
    f2.t = 1000
    f2.apply_status(A2, B2, {"id": "exposed"})
    check("B1 R27 MK_STATUS_DUR_STACK mod: exposed duration stacks to 6000",
          B2.statuses["exposed"]["until"] == 6000, str(B2.statuses["exposed"]))

    # 15) R27 cleanse_resist (StatusSpec + MK_CLEANSE_RESIST)
    cl_fx = [{"id": "cl", "on": "fight_start", "do": [{"cleanse": {"curses": 2}}]}]
    f, A, B = setup(b=dummy(effects=cl_fx))
    f.apply_status(A, B, {"id": "eroded", "cleanse_resist": 1.0})
    f.apply_status(A, B, {"id": "pressed", "cleanse_resist": 0.0})
    f.do(B, cl_fx[0], cl_fx[0]["do"], 1.0, {})
    check("B1 R27 cleanse_resist=1.0 resists cleanse, 0.0 cleansed deterministically",
          "eroded" in B.statuses and "pressed" not in B.statuses, str(B.statuses))

    f2, A2, B2 = setup(a=dummy(effects=_fx({"cleanse_resist": 1.0, "status": "eroded"})),
                       b=dummy(effects=cl_fx))
    f2.apply_status(A2, B2, {"id": "eroded"})
    f2.do(B2, cl_fx[0], cl_fx[0]["do"], 1.0, {})
    check("B1 R27 MK_CLEANSE_RESIST=1.0 mod blocks curse cleanse", "eroded" in B2.statuses, str(B2.statuses))

    # 16) R27 per-dtype sundered without extra curse slot
    f, A, B = setup(b=dummy(ward_pts=0, block=0))
    f.apply_status(A, B, {"id": "sundered", "stacks": 1, "dtype": "phys"})
    f.apply_status(A, B, {"id": "sundered", "stacks": 2, "dtype": "fire"})
    check("B1 R27 per-dtype sundered: uses only 1 curse slot", f.read(B, "own.curses") == 1.0,
          "curses=%.1f" % f.read(B, "own.curses"))
    hp_p = B.hp
    f.defend(A, B, 100.0, "phys", None, False)
    phys_dmg = hp_p - B.hp
    hp_f = B.hp
    f.defend(A, B, 100.0, "fire", None, False)
    fire_dmg = hp_f - B.hp
    hp_c = B.hp
    f.defend(A, B, 100.0, "cold", None, False)
    cold_dmg = hp_c - B.hp
    check("B1 R27 per-dtype sundered: phys -150 (250), fire -300 (400), cold 0 (100)",
          abs(phys_dmg - 250.0) <= 1e-6 and abs(fire_dmg - 400.0) <= 1e-6 and abs(cold_dmg - 100.0) <= 1e-6,
          "phys=%.2f fire=%.2f cold=%.2f" % (phys_dmg, fire_dmg, cold_dmg))

    # 17) R28 tag/dtype-filtered MK_STATUS_IMMUNE
    f, A, B = setup(b=dummy(effects=[
        {"id": "im_poison", "on": "always", "do": [{"mod": {"status_immune": 1, "tags": ["poison"]}}]},
        {"id": "im_soul", "on": "always", "do": [{"mod": {"status_immune": 1, "dtype": "soul"}}]},
    ]))
    r_par = f.apply_status(A, B, {"id": "paralytic"})
    r_ero = f.apply_status(A, B, {"id": "eroded"})
    r_gf = f.apply_status(A, B, {"id": "ghost_fire"})
    r_bl = f.apply_status(A, B, {"id": "bleed"})
    check("B1 R28 tag/dtype status_immune: blocks paralytic(poison) & ghost_fire(soul), allows eroded & bleed",
          (not r_par) and r_ero and (not r_gf) and r_bl,
          "par=%s ero=%s gf=%s bl=%s" % (r_par, r_ero, r_gf, r_bl))

    # 18) status_chance / status_chance_pct mod key in apply_status()
    f, A, B = setup(a=dummy(effects=_fx({"status_chance": 50})))
    ok_100 = all(f.apply_status(A, B, {"id": "eroded", "chance": 0.50}) for _ in range(10))
    check("B1 status_chance +50 lifts 0.50 chance to guaranteed 1.00", ok_100)
    f2, A2, B2 = setup(a=dummy(effects=_fx({"status_chance_pct": -50})))
    ok_0 = all(not f2.apply_status(A2, B2, {"id": "eroded", "chance": 0.50}) for _ in range(10))
    check("B1 status_chance_pct -50 drops 0.50 chance to 0.00", ok_0)


def t_track_b2_ops_and_readables():
    """Track B Lane B2 + Lane B3b: combat ops, defence path hooks, STANDARD_TAGS, R13 readables."""
    _fx = lambda mod: [{"id": "m", "on": "always", "do": [{"mod": mod}]}]

    # 1) R24: tick_block percentage-point convention (0..100) + tick_evade (0..100) + double_block
    # tick_block=100 applies full block to Bleed tick; tick_block=50 applies half block.
    f0, A0, B0 = setup(a=dummy(M=1.0), b=dummy(ward_pts=0.0, block=50.0))
    f0.apply_status(A0, B0, {"id": "bleed", "stacks": 5})
    hp_base0 = B0.hp
    f0.t = 1000
    f0.pulse(B0)
    bleed_unblocked = hp_base0 - B0.hp

    f1, A1, B1 = setup(a=dummy(M=1.0), b=dummy(ward_pts=0.0, block=50.0, effects=_fx({"tick_block": 100.0})))
    f1.apply_status(A1, B1, {"id": "bleed", "stacks": 5})
    hp_base1 = B1.hp
    f1.t = 1000
    f1.pulse(B1)
    bleed_full_blk = hp_base1 - B1.hp

    f2, A2, B2 = setup(a=dummy(M=1.0), b=dummy(ward_pts=0.0, block=50.0, effects=_fx({"tick_block": 50.0})))
    f2.apply_status(A2, B2, {"id": "bleed", "stacks": 5})
    hp_base2 = B2.hp
    f2.t = 1000
    f2.pulse(B2)
    bleed_half_blk = hp_base2 - B2.hp
    check("B2 R24 tick_block pp 0/50/100 scales block share on ticks monotonically",
          bleed_unblocked > bleed_half_blk > bleed_full_blk >= 0.0
          and abs((bleed_unblocked - bleed_half_blk) - 0.5 * (bleed_unblocked - bleed_full_blk)) <= 1e-6,
          "unblk=%.4f half=%.4f full=%.4f" % (bleed_unblocked, bleed_half_blk, bleed_full_blk))

    # tick_evade: 0 -> never evades; 100 with high evade -> evades many ticks deterministically across 40 pulses
    evaded_off = 0
    f_noev, A_noev, B_noev = setup(a=dummy(M=1.0), b=dummy(evade=0.60, ward_pts=0.0, block=0.0))
    for i in range(40):
        f_noev.apply_status(A_noev, B_noev, {"id": "bleed", "stacks": 2})
        B_noev.hp = B_noev.hp_max
        f_noev.t = (i + 1) * 1000
        f_noev.pulse(B_noev)
        if B_noev.hp == B_noev.hp_max:
            evaded_off += 1
    evaded_on = 0
    f_ev, A_ev, B_ev = setup(a=dummy(M=1.0),
                             b=dummy(evade=0.60, ward_pts=0.0, block=0.0, effects=_fx({"tick_evade": 100.0})))
    for i in range(40):
        f_ev.apply_status(A_ev, B_ev, {"id": "bleed", "stacks": 2})
        B_ev.hp = B_ev.hp_max
        f_ev.t = (i + 1) * 1000
        f_ev.pulse(B_ev)
        if B_ev.hp == B_ev.hp_max:
            evaded_on += 1
    check("B2 R24 tick_evade: 0 -> 0 evaded, 100 -> evades ~60% of ticks",
          evaded_off == 0 and 12 <= evaded_on <= 36, "off=%d on=%d" % (evaded_off, evaded_on))

    # double_block: triggers strictly when blocked > 0.5 * av_before (Bronze Body)
    # Measure single block flat stop blk first (block=1000 -> blk ~ 63.1);
    # incoming 100 -> blocked > 50 -> double_block stops another blk -> 0 dealt!
    # incoming 200 -> blocked (~63.1) <= 100 -> NO double_block -> 200 - blk dealt!
    f_sb, A_sb, B_sb = setup(b=dummy(ward_pts=0.0, block=1000.0))
    hp_sb = B_sb.hp
    f_sb.defend(A_sb, B_sb, 200.0, "phys", None, False)
    blk_once = 200.0 - (hp_sb - B_sb.hp)

    f_db, A_db, B_db = setup(b=dummy(ward_pts=0.0, block=1000.0, effects=_fx({"double_block": 1.0})))
    hp0 = B_db.hp
    f_db.defend(A_db, B_db, 100.0, "phys", None, False)
    dealt_hi = hp0 - B_db.hp
    hp1 = B_db.hp
    f_db.defend(A_db, B_db, 200.0, "phys", None, False)
    dealt_lo = hp1 - B_db.hp
    check("B2 R24 double_block: >50% blocked applies block twice (0 dealt); <=50% does not (200-blk dealt)",
          blk_once > 50.0 and blk_once < 100.0
          and abs(dealt_hi - 0.0) <= 1e-6 and abs(dealt_lo - (200.0 - blk_once)) <= 1e-6,
          "blk=%.4f hi=%.4f lo=%.4f" % (blk_once, dealt_hi, dealt_lo))

    # 2) R10: convert_to="least_resisted" on Art + MK_CONVERT_LEAST_RESISTED + DTYPES tie-break + skip soul
    art_lr = E.Art("adapt", c=1.0, cost=0.0, cd=2.0, dtype="phys", convert={"to": "least_resisted", "share": 1.0})
    # Defender has high res on everything except cold (-20) and soul (-90); soul MUST be skipped -> picks cold!
    res_b = {"phys": 100.0, "fire": 50.0, "cold": -20.0, "lightning": 50.0, "force": 50.0, "chaos": 50.0, "light": 50.0}
    f_lr, A_lr, B_lr = setup(a=dummy(M=1.0, arts=[art_lr]),
                             b=dummy(ward_pts=0.0, block=0.0, resist=res_b, soul_res=-90.0))
    hp0 = B_lr.hp
    f_lr.hit(A_lr, B_lr, 1.0, "phys", art_lr)
    got_lr = hp0 - B_lr.hp
    # With cold res = -20 -> mult = 1.20 * U_att * 1.0
    exp_lr = A_lr.U_att * 1.20
    check("B2 R10 Art.convert_to=least_resisted picks cold (-20) and skips soul (-90)",
          abs(got_lr - exp_lr) <= 1e-6, "got=%.6f exp=%.6f" % (got_lr, exp_lr))

    # MK_CONVERT_LEAST_RESISTED (Like Water): converts phys art to least-resisted dtype
    art_plain = E.Art("slash", c=1.0, cost=0.0, cd=2.0, dtype="phys")
    f_lw, A_lw, B_lw = setup(a=dummy(M=1.0, arts=[art_plain], effects=_fx({"convert_least_resisted": 1.0})),
                             b=dummy(ward_pts=0.0, block=0.0, resist=res_b, soul_res=-90.0))
    hp0 = B_lw.hp
    f_lw.hit(A_lw, B_lw, 1.0, "phys", art_plain)
    check("B2 R10 MK_CONVERT_LEAST_RESISTED converts hit to least-resisted non-soul dtype",
          abs((hp0 - B_lw.hp) - A_lw.U_att * 1.20) <= 1e-6, "got=%.6f" % (hp0 - B_lw.hp))

    # Deterministic tie-break by DTYPES order: fire (idx 1) vs cold (idx 2) both at -10; fire wins ->
    # verify by giving attacker pen (+20, dtype=fire) so fire deals 1.30x while cold would deal 1.10x.
    res_tie = {"phys": 100.0, "fire": -10.0, "cold": -10.0, "lightning": 50.0, "force": 50.0, "chaos": 50.0, "light": 50.0}
    f_tie, A_tie, B_tie = setup(a=dummy(M=1.0, arts=[art_lr], effects=_fx({"pen": 20.0, "dtype": "fire"})),
                                b=dummy(ward_pts=0.0, block=0.0, resist=res_tie))
    hp0 = B_tie.hp
    f_tie.hit(A_tie, B_tie, 1.0, "phys", art_lr)
    # Tie-break chooses fire (DTYPES index 1 < cold index 2), so fire pen=20 applies: res -10 - 20 = -30 -> 1.30x
    check("B2 R10 least_resisted tie-break deterministically picks lower DTYPES index (fire < cold)",
          abs((hp0 - B_tie.hp) - A_tie.U_att * 1.30) <= 1e-6, "got=%.6f exp=%.6f" % (hp0 - B_tie.hp, A_tie.U_att * 1.30))

    # 3) R11 soul_part x_soul scaling + R32 soul_lockout_per_art
    sp_art = E.Art("sp", c=1.0, cost=0.0, cd=2.0, dtype="phys", soul_part=0.25)
    f_sp0, A_sp0, B_sp0 = setup(a=dummy(M=1.0, x_soul=0.0, arts=[sp_art]),
                                b=dummy(ward_pts=0.0, block=0.0, soul_res=0.0))
    hp0 = B_sp0.hp
    f_sp0.hit(A_sp0, B_sp0, 1.0, "phys", sp_art)
    d_sp0 = hp0 - B_sp0.hp

    f_sp1, A_sp1, B_sp1 = setup(a=dummy(M=1.0, x_soul=20.0, arts=[sp_art], effects=_fx({"x_soul": 30.0})),
                                b=dummy(ward_pts=0.0, block=0.0, soul_res=0.0))
    hp1 = B_sp1.hp
    f_sp1.hit(A_sp1, B_sp1, 1.0, "phys", sp_art)
    d_sp1 = hp1 - B_sp1.hp
    # Phys part 0.75 * U_att unchanged; soul part 0.25 * U_att * (1 + (20+30)/100) = 0.375 * U_att -> total 1.125 * U_att
    check("B2 R11 soul_part scales with base x_soul + MK_X_SOUL (1.50x on 25% soul part -> 1.125x total)",
          abs(d_sp0 - A_sp0.U_att) <= 1e-6 and abs(d_sp1 - A_sp1.U_att * 1.125) <= 1e-6,
          "d0=%.6f d1=%.6f exp=%.6f" % (d_sp0, d_sp1, A_sp1.U_att * 1.125))

    # R32 soul_lockout_per_art: 2 soul arts fire independently when mod > 0; blocked by shared soul_ready when mod == 0
    s1 = E.Art("s1", c=0.0, cost=0.0, cd=1.0, soul_pct=0.03)
    s2 = E.Art("s2", c=0.0, cost=0.0, cd=1.0, soul_pct=0.03)
    f_sl0, A_sl0, B_sl0 = setup(a=dummy(divine_sense=2.0, arts=[s1, s2]), b=dummy(divine_sense=1.0))
    A_sl0.ready[0] = 1000
    A_sl0.ready[1] = 1500
    A_sl0.basic_ready = 99999
    f_sl0.t = 1000
    f_sl0.act(A_sl0)
    hp_mid0 = B_sl0.hp
    f_sl0.t = 1500
    f_sl0.act(A_sl0)
    second_blocked_default = (B_sl0.hp == hp_mid0)

    f_sl1, A_sl1, B_sl1 = setup(a=dummy(divine_sense=2.0, arts=[s1, s2], effects=_fx({"soul_lockout_per_art": 1.0})),
                                b=dummy(divine_sense=1.0))
    A_sl1.ready[0] = 1000
    A_sl1.ready[1] = 1500
    A_sl1.basic_ready = 99999
    f_sl1.t = 1000
    f_sl1.act(A_sl1)
    hp_mid1 = B_sl1.hp
    f_sl1.t = 1500
    f_sl1.act(A_sl1)
    second_fired_per_art = (B_sl1.hp < hp_mid1)
    # Same art s1 at t=1600 (within 1000 ms soul_lockout from t=1000) MUST still be locked out!
    hp_after2 = B_sl1.hp
    A_sl1.ready[0] = 1600
    A_sl1.ready[1] = 99999
    f_sl1.t = 1600
    f_sl1.act(A_sl1)
    same_art_still_locked = (B_sl1.hp == hp_after2)
    check("B2 R32 soul_lockout_per_art: second soul art fires independently while first art stays on its own lockout",
          second_blocked_default and second_fired_per_art and same_art_still_locked,
          "blk0=%s fire1=%s lock1=%s" % (second_blocked_default, second_fired_per_art, same_art_still_locked))

    # 4) R6 Avoid step: MK_UNTARGETABLE + MK_COMPANION_SINK
    f_ut, A_ut, B_ut = setup(a=dummy(M=1.0, divine_sense=2.0),
                             b=dummy(ward_pts=0.0, block=0.0, divine_sense=1.0, effects=_fx({"untargetable": 1.0})))
    hp_start = B_ut.hp
    f_ut.hit(A_ut, B_ut, 1.0, "phys", None)
    f_ut.hit(A_ut, B_ut, 1.0, "phys", None)
    dropped_two = (B_ut.hp == hp_start and B_ut.avoided == 2)
    f_ut.hit(A_ut, B_ut, 1.0, "phys", None)
    third_landed = (B_ut.hp < hp_start)
    # Soul hit bypasses untargetable (fresh fight)
    soul_probe_art = E.Art("s_probe", c=0.0, cost=0.0, cd=1.0, soul_pct=0.05)
    f_uts, A_uts, B_uts = setup(a=dummy(divine_sense=2.0, arts=[soul_probe_art]),
                                b=dummy(divine_sense=1.0, effects=_fx({"untargetable": 1.0})))
    hp_s0 = B_uts.hp
    f_uts.soul_hit(A_uts, B_uts, soul_probe_art)
    soul_bypasses = (B_uts.hp < hp_s0 and B_uts.avoided == 0)
    check("B2 R6 untargetable: drops 2 hits up to avoid_budget, 3rd lands, soul bypasses",
          dropped_two and third_landed and soul_bypasses,
          "drop2=%s land3=%s soul=%s" % (dropped_two, third_landed, soul_bypasses))

    # companion_sink: diverts share when companion present within avoid_budget; 0% without companion/summon
    comp = {"id": "wolf", "c": 0.5, "cd": 2.0, "dtype": "phys"}
    f_cs1, A_cs1, B_cs1 = setup(a=dummy(M=1.0),
                                b=dummy(ward_pts=0.0, block=0.0, companions=[comp],
                                        effects=_fx({"companion_sink": 0.50})))
    hp0 = B_cs1.hp
    f_cs1.hit(A_cs1, B_cs1, 1.0, "phys", None)
    sunk_dmg = hp0 - B_cs1.hp
    f_cs0, A_cs0, B_cs0 = setup(a=dummy(M=1.0),
                                b=dummy(ward_pts=0.0, block=0.0, effects=_fx({"companion_sink": 0.50})))
    hp1 = B_cs0.hp
    f_cs0.hit(A_cs0, B_cs0, 1.0, "phys", None)
    unsunk_dmg = hp1 - B_cs0.hp
    check("B2 R6 companion_sink: diverts 50% with companion (increments avoided), 0% without companion",
          abs(sunk_dmg - 0.5 * unsunk_dmg) <= 1e-6 and B_cs1.avoided == 1 and B_cs0.avoided == 0,
          "sunk=%.4f unsunk=%.4f av1=%d av0=%d" % (sunk_dmg, unsunk_dmg, B_cs1.avoided, B_cs0.avoided))

    # 5) R3/R25: body_stops_chaos (cap 0.50), body_stops_soul (cap 0.30), shield_floor, shield_no_wear
    f_bc, A_bc, B_bc = setup(b=dummy(ward_pts=0.0, block=0.0, body_shield=0.5,
                                     effects=_fx({"body_stops_chaos": 0.80})))
    hp0, bb0 = B_bc.hp, B_bc.body_bar
    f_bc.defend(A_bc, B_bc, 100.0, "chaos", None, False)
    check("B2 R3 body_stops_chaos capped at 0.50 (50 absorbed by body, 50 to HP)",
          abs((bb0 - B_bc.body_bar) - 50.0) <= 1e-6 and abs((hp0 - B_bc.hp) - 50.0) <= 1e-6,
          "body=%.4f hp=%.4f" % (bb0 - B_bc.body_bar, hp0 - B_bc.hp))

    f_bs, A_bs, B_bs = setup(a=dummy(divine_sense=2.0, arts=[soul_probe_art]),
                             b=dummy(ward_pts=0.0, block=0.0, divine_sense=1.0, body_shield=0.5,
                                     effects=_fx({"body_stops_soul": 0.80})))
    hp0, bb0 = B_bs.hp, B_bs.body_bar
    f_bs.defend(A_bs, B_bs, 100.0, "soul", None, True)
    soul_tick_body = bb0 - B_bs.body_bar
    soul_tick_hp = hp0 - B_bs.hp
    # Also verify soul_hit respects body_stops_soul cap 0.30
    hp1, bb1 = B_bs.hp, B_bs.body_bar
    f_bs.soul_hit(A_bs, B_bs, soul_probe_art)
    sh_body = bb1 - B_bs.body_bar
    sh_hp = hp1 - B_bs.hp
    check("B2 R3 body_stops_soul capped at 0.30 on soul tick and soul_hit",
          abs(soul_tick_body - 30.0) <= 1e-6 and abs(soul_tick_hp - 70.0) <= 1e-6
          and abs(sh_body / (sh_body + sh_hp) - 0.30) <= 1e-6,
          "tick=(%.2f,%.2f) sh_ratio=%.4f" % (soul_tick_body, soul_tick_hp, sh_body / max(1e-9, sh_body + sh_hp)))

    # shield_floor (Eternal Glacier): once ward & body shields deplete to 0, each still stops floor=0.25 past 0
    f_sf, A_sf, B_sf = setup(b=dummy(ward_pts=0.0, block=0.0, body_shield=0.10,
                                     shields=[E.Shield(size=0.10)],
                                     effects=_fx({"shield_floor": 0.25})))
    wmax = B_sf.wshields[0]["left"]
    bmax = B_sf.body_bar
    # First hit depletes both shields to 0
    f_sf.defend(A_sf, B_sf, wmax + bmax + 10.0, "phys", None, False)
    hp_mid = B_sf.hp
    # Second hit of 100 while both shields are at 0: ward stops 25% -> 75, body stops 25% of 75 -> 56.25 to HP!
    f_sf.defend(A_sf, B_sf, 100.0, "phys", None, False)
    check("B2 R25 shield_floor 0.25 stops 25% past 0 on depleted ward and body shields (56.25 to HP)",
          abs(B_sf.wshields[0]["left"]) <= 1e-9 and abs(B_sf.body_bar) <= 1e-9
          and abs((hp_mid - B_sf.hp) - 56.25) <= 1e-5,
          "wleft=%.4f bleft=%.4f lost=%.4f" % (B_sf.wshields[0]["left"], B_sf.body_bar, hp_mid - B_sf.hp))

    # shield_no_wear (Diamond Body): filtered by dtype="fire" -> fire hit doesn't wear shield, phys hit does
    f_nw, A_nw, B_nw = setup(b=dummy(ward_pts=0.0, block=0.0,
                                     shields=[E.Shield(size=0.50)],
                                     effects=_fx({"shield_no_wear": 1.0, "dtype": "fire"})))
    sh0 = B_nw.wshields[0]["left"]
    hp0 = B_nw.hp
    f_nw.defend(A_nw, B_nw, 50.0, "fire", None, False)
    fire_intact = (abs(B_nw.wshields[0]["left"] - sh0) <= 1e-9 and abs(B_nw.hp - hp0) <= 1e-9)
    f_nw.defend(A_nw, B_nw, 50.0, "phys", None, False)
    phys_wore = (abs((sh0 - B_nw.wshields[0]["left"]) - 50.0) <= 1e-6)
    check("B2 R25 shield_no_wear [dtype=fire]: fire hit leaves shield intact, phys hit wears it",
          fire_intact and phys_wore, "fire_intact=%s phys_wore=%s" % (fire_intact, phys_wore))

    # 6) R26 sweep_wards + R7/R37 CounterDef.growing drain
    f_sw, A_sw, B_sw = setup(a=dummy(M=1.0, effects=_fx({"sweep_wards": 0.25})),
                             b=dummy(ward_pts=0.0, block=0.0,
                                     shields=[E.Shield(size=1.0), E.Shield(size=1.0)]))
    s0_before, s1_before = B_sw.wshields[0]["left"], B_sw.wshields[1]["left"]
    f_sw.hit(A_sw, B_sw, 1.0, "phys", None)
    d_in = A_sw.U_att * 1.0
    # Shield 0 takes normal path (d_in) + sweep (0.25 * d_in) = 1.25 * d_in; Shield 1 takes sweep (0.25 * d_in)
    check("B2 R26 sweep_wards 0.25 damages every active ward shield in addition to normal path",
          abs((s0_before - B_sw.wshields[0]["left"]) - 1.25 * d_in) <= 1e-5
          and abs((s1_before - B_sw.wshields[1]["left"]) - 0.25 * d_in) <= 1e-5,
          "s0=%.4f s1=%.4f din=%.4f" % (s0_before - B_sw.wshields[0]["left"], s1_before - B_sw.wshields[1]["left"], d_in))

    # R7/R37 CounterDef.growing drain
    drain_fx = [{"id": "calm", "on": "fight_start", "do": [{"counter": {"side": "foe", "tag": "growing", "add": -1}}]}]
    f_gr, A_gr, B_gr = setup(
        a=dummy(effects=drain_fx),
        b=dummy(counters=[{"id": "rage", "cap": 10, "growing": True},
                          {"id": "focus", "cap": 10, "growing": True},
                          {"id": "static", "cap": 10, "growing": False}]),
    )
    B_gr.counters["rage"] = 4
    B_gr.counters["focus"] = 3
    B_gr.counters["static"] = 5
    f_gr.do(A_gr, drain_fx[0], drain_fx[0]["do"], 1.0, {})
    check("B2 R7/R37 counter {side:foe, tag:growing, add:-1} drains all growing counters, leaves non-growing untouched",
          B_gr.counters["rage"] == 3 and B_gr.counters["focus"] == 2 and B_gr.counters["static"] == 5,
          str(B_gr.counters))

    # 7) R28: max_hit_hp_share, ignore_dampen, immune_foe_on_hit
    f_cap, A_cap, B_cap = setup(a=dummy(M=50.0),
                                b=dummy(ward_pts=0.0, block=0.0,
                                        effects=[{"id": "u1", "on": "always", "do": [{"mod": {"max_hit_hp_share": 0.25}}]},
                                                 {"id": "u2", "on": "always", "do": [{"mod": {"max_hit_hp_share": -0.10}}]}]))
    hp0 = B_cap.hp
    f_cap.hit(A_cap, B_cap, 10.0, "phys", None)
    check("B2 R28 max_hit_hp_share (0.25 - 0.10 = 0.15) clamps single-hit HP loss to 15% hp_max",
          abs((hp0 - B_cap.hp) - 0.15 * B_cap.hp_max) <= 1e-5,
          "lost=%.4f exp=%.4f" % (hp0 - B_cap.hp, 0.15 * B_cap.hp_max))

    # ignore_dampen: bypasses dampen_taken (Return to the True; dampen_taken is in pp 0..100)
    f_id0, A_id0, B_id0 = setup(a=dummy(M=1.0),
                                b=dummy(ward_pts=0.0, block=0.0, effects=_fx({"dampen_taken": 40.0})))
    hp0 = B_id0.hp
    f_id0.hit(A_id0, B_id0, 1.0, "phys", None)
    d_dampened = hp0 - B_id0.hp
    f_id1, A_id1, B_id1 = setup(a=dummy(M=1.0, effects=_fx({"ignore_dampen": 1.0})),
                                b=dummy(ward_pts=0.0, block=0.0, effects=_fx({"dampen_taken": 40.0})))
    hp1 = B_id1.hp
    f_id1.hit(A_id1, B_id1, 1.0, "phys", None)
    d_ignored = hp1 - B_id1.hp
    check("B2 R28 ignore_dampen bypasses defender dampen_taken (1.0x vs 1/1.4x)",
          abs(d_dampened - A_id0.U_att / 1.40) <= 1e-5 and abs(d_ignored - A_id1.U_att) <= 1e-5,
          "damp=%.4f ign=%.4f" % (d_dampened, d_ignored))

    # immune_foe_on_hit: suppresses attacker hit_landed & crit, defender was_hit still fires
    att_fx = [
        {"id": "hl", "on": "hit_landed", "do": [{"counter": {"id": "hl_c", "add": 1}}]},
        {"id": "cr", "on": "crit", "do": [{"counter": {"id": "cr_c", "add": 1}}]},
    ]
    def_fx = [
        {"id": "im", "on": "always", "do": [{"mod": {"immune_foe_on_hit": 1.0}}]},
        {"id": "wh", "on": "was_hit", "do": [{"counter": {"id": "wh_c", "add": 1}}]},
    ]
    f_im, A_im, B_im = setup(
        a=dummy(M=1.0, crit=1.0, counters=[{"id": "hl_c", "cap": 10}, {"id": "cr_c", "cap": 10}], effects=att_fx),
        b=dummy(ward_pts=0.0, block=0.0, counters=[{"id": "wh_c", "cap": 10}], effects=def_fx),
    )
    f_im.hit(A_im, B_im, 1.0, "phys", None)
    check("B2 R28 immune_foe_on_hit suppresses attacker hit_landed & crit while defender was_hit fires",
          A_im.counters["hl_c"] == 0 and A_im.counters["cr_c"] == 0 and B_im.counters["wh_c"] == 1,
          "A=%s B=%s" % (A_im.counters, B_im.counters))

    # 8) R29: StateDef.override_element + MK_NO_CONDITIONAL_L5
    wood_art = E.Art("leaf", c=1.0, cost=0.0, cd=2.0, element="wood", dtype="phys")
    st_fire = [{"id": "fire_phase", "start": True, "override_element": "fire"}]
    el_mods = [
        {"id": "m_fire", "on": "always", "do": [{"mod": {"L1": 50.0, "element": "fire"}}]},
        {"id": "m_wood", "on": "always", "do": [{"mod": {"L1": 100.0, "element": "wood"}}]},
    ]
    f_oe, A_oe, B_oe = setup(a=dummy(M=1.0, arts=[wood_art], states=st_fire, effects=el_mods),
                             b=dummy(ward_pts=0.0, block=0.0))
    A_oe.ready[0] = 1000
    A_oe.basic_ready = 99999
    hp0 = B_oe.hp
    f_oe.t = 1000
    f_oe.act(A_oe)
    # With override_element="fire", wood_art gets m_fire (+50% L1 -> 1.5x) and NOT m_wood (+100% -> 2.0x)
    check("B2 R29 StateDef.override_element swaps art element wood->fire for matching mods",
          abs((hp0 - B_oe.hp) - 1.50 * A_oe.U_att) <= 1e-5,
          "got=%.4f exp=%.4f" % (hp0 - B_oe.hp, 1.50 * A_oe.U_att))

    # no_conditional_l5: keeps unconditional flat L5 (+20), suppresses conditional/scaled L5 (+30)
    l5_fx = [
        {"id": "flat_l5", "on": "always", "do": [{"mod": {"L5": 20.0}}]},
        {"id": "cond_l5", "on": "always", "if": [{"read": "own.hp_share", "op": ">", "value": 0.5}],
         "do": [{"mod": {"L5": 30.0}}]},
        {"id": "no_cond", "on": "always", "do": [{"mod": {"no_conditional_l5": 1.0}}]},
    ]
    f_nc, A_nc, B_nc = setup(a=dummy(M=1.0, effects=l5_fx), b=dummy(ward_pts=0.0, block=0.0))
    hp0 = B_nc.hp
    f_nc.hit(A_nc, B_nc, 1.0, "phys", None)
    # Only flat +20 L5 applies -> 1.20x (NOT 1.50x)
    check("B2 R29 no_conditional_l5 keeps unconditional flat L5 (+20) and suppresses conditional L5 (+30)",
          abs((hp0 - B_nc.hp) - 1.20 * A_nc.U_att) <= 1e-5,
          "got=%.4f exp=%.4f" % (hp0 - B_nc.hp, 1.20 * A_nc.U_att))

    # 9) R33: escape_instant + escape_sure (still blocked by no_flee / bound)
    esc_art = E.Art("flee", c=0.0, cost=0.0, cd=2.0, escape=0.01)
    f_es, A_es, B_es = setup(
        a=dummy(arts=[esc_art], effects=_fx({"escape_instant": 1.0, "escape_sure": 1.0})),
        b=dummy(effects=_fx({"lock": 0.90})),
    )
    A_es.ready[0] = 1000
    A_es.basic_ready = 99999
    f_es.t = 1000
    f_es.act(A_es)
    chan_zero = (A_es.channel_until == 1000)
    f_es.escape_rolls()
    # Channel time is 0ms (channel_until == t) -> resolves at same timestamp with 100% sure escape!
    check("B2 R33 escape_instant + escape_sure resolves at 0ms channel with 100% flee despite lock",
          chan_zero and A_es.fled, "chan_zero=%s fled=%s ch=%s" % (chan_zero, A_es.fled, A_es.channel_until))

    f_eb, A_eb, B_eb = setup(
        a=dummy(arts=[esc_art], effects=_fx({"escape_instant": 1.0, "escape_sure": 1.0})),
        b=dummy(),
    )
    f_eb.apply_status(B_eb, A_eb, {"id": "bound"})
    A_eb.ready[0] = 1000
    A_eb.basic_ready = 99999
    f_eb.t = 1000
    f_eb.act(A_eb)
    f_eb.escape_rolls()
    check("B2 R33 escape_sure is still blocked by Bound (no_flee)", not A_eb.fled)

    # 10) R15d: own/foe.layer.L1..L5 readables + foe_layer_clip (Heaven Has No Favourites)
    f_lc, A_lc, B_lc = setup(
        a=dummy(M=1.0, ward_pts=0.0, block=0.0, effects=_fx({"L2": 20.0, "foe_layer_clip": 1.1})),
        b=dummy(M=1.0, ward_pts=0.0, block=0.0, effects=_fx({"L2": 100.0})),
    )
    check("B2 R15d own.layer.L2 & foe.layer.L2 read pre-cap layer totals",
          abs(f_lc.read(A_lc, "own.layer.L2") - 20.0) <= 1e-6
          and abs(f_lc.read(A_lc, "foe.layer.L2") - 100.0) <= 1e-6,
          "own=%.2f foe=%.2f" % (f_lc.read(A_lc, "own.layer.L2"), f_lc.read(A_lc, "foe.layer.L2")))
    # B hits A: B has L2=100, A has L2=20 and foe_layer_clip=1.1 -> B's effective L2 clipped to 22.0 -> 1.22x!
    hp0 = A_lc.hp
    f_lc.hit(B_lc, A_lc, 1.0, "phys", None)
    check("B2 R15d foe_layer_clip 1.1 clips foe L2 (100 -> 22.0 -> 1.22x)",
          abs((hp0 - A_lc.hp) - 1.22 * B_lc.U_att) <= 1e-5,
          "got=%.4f exp=%.4f" % (hp0 - A_lc.hp, 1.22 * B_lc.U_att))

    # 11) Lane B3b: STANDARD_TAGS + own/foe.has_tag.<tag> + own/foe.life.<key> + own/foe.divine_sense_lead
    import _native_pack as NP
    expected_new_tags = ("saber", "spear", "feint", "forbidden", "demonic", "ghost", "undead", "creature")
    check("B3b STANDARD_TAGS includes all 8 new canonical tags",
          all(tg in NP.STANDARD_TAGS for tg in expected_new_tags), str(NP.STANDARD_TAGS[-10:]))

    ts_art = E.Art("ts_spend", c=0.0, cost=0.50, cd=2.0, soul_pct=0.01, pool="than_thuc")
    f_r13, A_r13, B_r13 = setup(
        a=dummy(divine_sense=0.8, arts=[ts_art], tags=["demonic", "saber"],
                life={"dao_tam": 85.0, "dan_doc": 12.0, "age_years": 120.0, "soul_charges": 6.0}),
        b=dummy(divine_sense=0.4, tags=["creature", "ghost"],
                life={"dao_tam": 40.0}),
    )
    check("B3b own/foe.has_tag.<tag> returns 1.0 when present and 0.0 when absent",
          f_r13.read(A_r13, "own.has_tag.demonic") == 1.0
          and f_r13.read(A_r13, "own.has_tag.ghost") == 0.0
          and f_r13.read(A_r13, "foe.has_tag.creature") == 1.0
          and f_r13.read(A_r13, "foe.has_tag.undead") == 0.0)
    check("B3b own/foe.life.<key> reads present keys and defaults missing keys to 0.0",
          abs(f_r13.read(A_r13, "own.life.dao_tam") - 85.0) <= 1e-9
          and abs(f_r13.read(A_r13, "own.life.soul_charges") - 6.0) <= 1e-9
          and f_r13.read(A_r13, "own.life.missing_stat") == 0.0
          and abs(f_r13.read(A_r13, "foe.life.dao_tam") - 40.0) <= 1e-9
          and f_r13.read(A_r13, "foe.life.dan_doc") == 0.0)
    # divine_sense_lead = own_ds / foe_ds - 1.0 (works for sub-1.0 ds too: 0.8/0.4 - 1 = +1.0, 0.4/0.8 - 1 = -0.5)
    lead_before = f_r13.read(A_r13, "own.divine_sense_lead")
    foe_lead_before = f_r13.read(A_r13, "foe.divine_sense_lead")
    # Spend from A's than_thuc via pool="than_thuc" (cost=0.50 -> half-scaled ts_spent=0.25 -> A_live=0.6 -> 0.6/0.4 - 1 = 0.5)
    A_r13.ready[0] = 1000
    A_r13.basic_ready = 99999
    f_r13.t = 1000
    f_r13.act(A_r13)
    lead_after = f_r13.read(A_r13, "own.divine_sense_lead")
    check("B3b divine_sense_lead tracks live own_ds/foe_ds - 1.0 including ts_spent (sub-1.0 ds safe)",
          abs(lead_before - 1.0) <= 1e-9
          and abs(foe_lead_before - (-0.5)) <= 1e-9
          and abs(lead_after - 0.5) <= 1e-9,
          "before=%.4f foe=%.4f after=%.4f" % (lead_before, foe_lead_before, lead_after))


def t_track_c_lane_c1():
    import fight as F

    def _fx(mod_d):
        return [{"id": "m", "on": "always", "do": [{"mod": mod_d}]}]

    # --- 1) R4: non-talisman free_slots[kind] + free_slot_kind ---
    base_d = {
        "name": "r4_ok", "realm": 0, "layers": [0, 0, 0, 0, 0],
        "free_slots": {"pill": 1, "escape": 1},
        "arts": [
            {"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"},
            {"id": "a2", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"},
            {"id": "a3", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"},
            {"id": "p1", "c_art": 0.5, "cost_share": 0.02, "cooldown": 3.0, "element": "wood", "kind": "elem",
             "tags": ["pill"], "free_slot_kind": "pill"},
            {"id": "e1", "c_art": 0.0, "cost_share": 0.02, "cooldown": 4.0, "element": "wind", "kind": "elem",
             "escape": 0.5, "free_slot_kind": "escape"},
        ],
    }
    b_r4 = F.to_build(F.expand_library(base_d), 0, [], "r4_ok")
    check("C1 R4 free_slots accepts 3 ordinary + 1 pill + 1 escape at realm 0",
          len(b_r4.arts) == 5 and b_r4.arts[3].free_slot_kind == "pill" and b_r4.arts[4].free_slot_kind == "escape")

    bad_kind = dict(base_d, arts=list(base_d["arts"][:3]) + [
        {"id": "bad", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem",
         "tags": ["sword"], "free_slot_kind": "pill"},
    ])
    rejected_mismatch = False
    try:
        F.to_build(F.expand_library(bad_kind), 0, [], "r4_bad_match")
    except F.BadInput:
        rejected_mismatch = True
    check("C1 R4 rejects art whose tags do not match free_slot_kind", rejected_mismatch)

    bad_budget = dict(base_d, free_slots={"pill": 0})
    rejected_budget = False
    try:
        F.to_build(F.expand_library(bad_budget), 0, [], "r4_bad_budget")
    except F.BadInput:
        rejected_budget = True
    check("C1 R4 rejects exceeding free_slots[kind] budget", rejected_budget)

    # --- 2) R8: prep_choices + situation gating + foe_no_refusal ---
    pc_foreseen = {
        "name": "r8_f", "realm": 0, "layers": [0, 0, 0, 0, 0],
        "arts": [{"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"}],
        "prep_choices": {
            "_situation": "foreseen",
            "hoang_tuyen_depth": "deep",
            "thien_vows": ["no_retreat", "no_heal"],
            "thien_dao_rule": "no_refusal",
            "kiep_trials": 3,
        },
    }
    b_f = F.to_build(F.expand_library(pc_foreseen), 0, [], "r8_f")
    check("C1 R8 foreseen prep_choices populates life readables and structural effects",
          b_f.life.get("prep.hoang_tuyen_depth.deep") == 1.0
          and b_f.life.get("prep.thien_vows.count") == 2.0
          and b_f.life.get("prep.kiep_trials") == 3.0
          and any(e.get("id") == "prep:thien_dao_rule:no_refusal" for e in b_f.effects))

    pc_ambush = dict(pc_foreseen, prep_choices=dict(pc_foreseen["prep_choices"], _situation="ambush"))
    b_amb = F.to_build(F.expand_library(pc_ambush), 0, [], "r8_amb")
    check("C1 R8 ambush gates out foreseen-only choices (thien_vows, kiep_trials) while keeping ambush-valid choices",
          "prep.thien_vows.count" not in b_amb.life
          and "prep.kiep_trials" not in b_amb.life
          and b_amb.life.get("prep.hoang_tuyen_depth.deep") == 1.0
          and any(e.get("id") == "prep:thien_dao_rule:no_refusal" for e in b_amb.effects))

    pc_blind = dict(pc_foreseen, prep_choices=dict(pc_foreseen["prep_choices"], _situation="blind"))
    b_bld = F.to_build(F.expand_library(pc_blind), 0, [], "r8_bld")
    check("C1 R8 blind gates out foreseen/ambush-only prep choices",
          "prep.hoang_tuyen_depth.deep" not in b_bld.life
          and "prep.thien_vows.count" not in b_bld.life
          and not any(e.get("id") == "prep:thien_dao_rule:no_refusal" for e in b_bld.effects))

    # foe_no_refusal runtime check: B has refuse_down effect, A has foe_no_refusal -> B cannot refuse Down
    refuse_fx = [{"id": "ref", "on": "down", "do": [{"refuse_down": {"hp_share": 0.25}}]}]
    f_nr, A_nr, B_nr = setup(
        a=dummy(effects=_fx({"foe_no_refusal": 1.0})),
        b=dummy(refusals=1, effects=refuse_fx),
    )
    B_nr.hp = -10.0
    f_nr.defeat_check()
    check("C1 R8 MK_FOE_NO_REFUSAL blocks foe Down refusal", B_nr.down and B_nr.hp < 0.0)

    # --- 3) R9: dynamic ground_tag + expiry ---
    dom_fx = [{"id": "unfold", "on": "fight_start", "do": [{"ground_tag": {"tag": "domain", "for": 3.0, "cost_qi_share": 0.10}}]}]
    f_g, A_g, B_g = setup(a=dummy(effects=dom_fx), b=dummy())
    qi_start = A_g.qi
    f_g.fire_event(A_g, "fight_start", {})
    tag_at_0 = f_g.read(A_g, "tag.domain")
    qi_paid = qi_start - A_g.qi
    f_g.t = 3000
    f_g.pulse(A_g)
    tag_at_3s = f_g.read(A_g, "tag.domain")
    check("C1 R9 ground_tag activates tag.domain, pays qi share, and expires at 3000ms",
          tag_at_0 == 1.0 and abs(qi_paid - 0.10 * A_g.qi_max()) <= 1e-6 and tag_at_3s == 0.0,
          "t0=%s paid=%.3f t3=%s" % (tag_at_0, qi_paid, tag_at_3s))

    # --- 4) R30: swap_loadout, remove_art, copy_foe_art, last_seen_foe_art_id, reset_side ---
    # 4a) swap_loadout on Down refusal (Luân Hồi)
    swap_fx = [
        {"id": "ref_swap", "on": "down", "do": [
            {"refuse_down": {"hp_share": 0.50}},
            {"swap_loadout": {"min_cd": 1.0}},
        ]},
    ]
    b_luan = dummy(
        refusals=1,
        arts=[E.Art("life1", 1.0, 0.02, 2.0)],
        alt_arts=[E.Art("life2", 2.0, 0.02, 3.0)],
        effects=swap_fx,
    )
    f_sw, A_sw, B_sw = setup(a=b_luan, b=dummy())
    A_sw.hp = -5.0
    f_sw.t = 2000
    f_sw.defeat_check()
    st_sw = f_sw._call({"op": "get_side_state", "side": 0})
    check("C1 R30 swap_loadout swaps arts to alt_arts on Down refusal",
          (not A_sw.down) and st_sw["using_alt_loadout"] and st_sw["art_ids"] == ["life2"] and A_sw.ready[0] >= 3000,
          str(st_sw["art_ids"]))

    # 4b) remove_art (Kỳ sacrifice: requires cd >= min_cd, default 6.0s)
    rem_fx = [{"id": "sac", "on": "fight_start", "do": [{"remove_art": {"slot": 0, "refund_qi_share": 0.20}}]}]
    f_rm, A_rm, B_rm = setup(
        a=dummy(arts=[E.Art("sac_art", 1.0, 0.02, 6.0), E.Art("keep_art", 1.0, 0.02, 2.0)], effects=rem_fx),
        b=dummy(),
    )
    A_rm.qi = 0.5 * A_rm.qi_max()
    q0 = A_rm.qi
    f_rm.fire_event(A_rm, "fight_start", {})
    q_after_rem = A_rm.qi
    st_rm = f_rm._call({"op": "get_side_state", "side": 0})
    A_rm.ready[0] = 1000
    A_rm.ready[1] = 1000
    A_rm.basic_ready = 99999
    f_rm.t = 1000
    f_rm.act(A_rm)
    check("C1 R30 remove_art disables slot 0 (cd>=6s), refunds qi, and skips slot 0 on act()",
          st_rm["art_removed"][0] == 1 and abs((q_after_rem - q0) - 0.20 * A_rm.qi_max()) <= 1e-4
          and A_rm.fired[0] == 0 and A_rm.fired[1] == 1,
          "rem=%s fired=%s dq=%.2f" % (st_rm["art_removed"], A_rm.fired, q_after_rem - q0))

    # 4c) foe_art_fired + copy_foe_art + last_seen_foe_art_id (Thâu & Ngọc)
    copy_fx = [{"id": "steal", "on": "foe_art_fired", "limit": {"per_fight": 1},
                "do": [{"copy_foe_art": {"dmg_mult": 0.75, "half_first_cd": True}}]}]
    b_steal = dummy(arts=[E.Art("own_slash", 1.0, 0.02, 4.0)], effects=copy_fx)
    b_steal.max_art_slots = 3
    b_foe = dummy(arts=[E.Art("foe_comet", 2.0, 0.02, 2.0, element="fire", dtype="elem")])
    f_cp, A_cp, B_cp = setup(a=b_steal, b=b_foe)
    B_cp.ready[0] = 1000
    B_cp.basic_ready = 99999
    f_cp.t = 1000
    f_cp.act(B_cp)
    st_cp = f_cp._call({"op": "get_side_state", "side": 0})
    check("C1 R30 foe_art_fired + copy_foe_art copies foe_comet into empty slot & records last_seen_foe_art_id",
          len(st_cp["art_ids"]) == 2 and st_cp["art_ids"][1] == "foe_comet"
          and st_cp["last_seen_foe_art_id"] == "foe_comet",
          "arts=%s seen=%r" % (st_cp["art_ids"], st_cp["last_seen_foe_art_id"]))

    # Full fight result exposes last_seen_foe_art_id and batch reset_side leaves zero leakage
    res_full = E.fight(b_steal, b_foe, seed=7, order="fixed")
    res_full2 = E.fight(b_steal, b_foe, seed=7, order="fixed")
    check("C1 R30 FightResult exposes last_seen_foe_art_id and repeated fights are identical (reset_side clean)",
          res_full["last_seen_foe_art_id"]["A"] == "foe_comet"
          and res_full["t_ms"] == res_full2["t_ms"] and res_full["win"] == res_full2["win"],
          str(res_full["last_seen_foe_art_id"]))

    # --- 5) R35: batch_grow, batch_decay_flat/share, merge_last guard ---
    grow_fx = [{"id": "grow", "on": "always", "do": [{"mod": {"batch_grow": 1.0, "element": "wood"}}]}]
    f_gr, A_gr, B_gr = setup(a=dummy(effects=grow_fx), b=dummy())
    f_gr.t = 0
    f_gr.add_stacks(A_gr, B_gr, "wood", 5.0, 8.0, False)
    f_gr.t = 1000
    f_gr.add_stacks(A_gr, B_gr, "wood", 5.0, 8.0, False)
    n_batches_grow = len(B_gr.debuffs)
    f_gr.t = 2000
    f_gr.pulse(B_gr)
    # Batch 0 started at t=0 with >=5 stacks -> grows at t=2000 (+1 -> 6.0); Batch 1 started at t=1000 -> still 5.0 at t=2000
    b0_n = B_gr.debuffs[0][1]
    b1_n = B_gr.debuffs[1][1]
    check("C1 R35 MK_BATCH_GROW grows wood debuff (>=5) every 2s and guards merge_last()",
          n_batches_grow == 2 and abs(b0_n - 6.0) <= 1e-9 and abs(b1_n - 5.0) <= 1e-9,
          "batches=%d b0=%.2f b1=%.2f" % (n_batches_grow, b0_n, b1_n))

    decay_fx = [
        {"id": "dec", "on": "always", "do": [{"mod": {"batch_decay_flat": 1.0, "element": "wood"}}]},
        {"id": "on_fade", "on": "batch_ended", "filter": {"kind": "buff", "element": "wood"},
         "do": [{"counter": {"id": "faded", "add": 1}}]},
    ]
    f_dc, A_dc, B_dc = setup(a=dummy(counters=[{"id": "faded"}], effects=decay_fx), b=dummy())
    f_dc.t = 0
    f_dc.add_stacks(A_dc, A_dc, "wood", 2.0, 2.0, True)
    f_dc.t = 2000
    f_dc.pulse(A_dc)
    s_after_1 = A_dc.count(A_dc.buffs, "wood")
    f_dc.t = 3000
    f_dc.pulse(A_dc)
    s_after_2 = A_dc.count(A_dc.buffs, "wood")
    faded_cnt = f_dc.read(A_dc, "own.counter.faded")
    check("C1 R35 MK_BATCH_DECAY_FLAT fades expired buff batch per pulse and emits batch_ended",
          abs(s_after_1 - 1.0) <= 1e-9 and s_after_2 == 0.0 and faded_cnt == 2.0,
          "s1=%.2f s2=%.2f faded=%.1f" % (s_after_1, s_after_2, faded_cnt))

    # MK_BATCH_DECAY_SHARE (Hoa Fading Bloom: 4 -> 2 -> 1 -> 0 at 50% share)
    share_fx = [{"id": "dsh", "on": "always", "do": [{"mod": {"batch_decay_share": 0.5, "element": "wood"}}]}]
    f_sh, A_sh, B_sh = setup(a=dummy(effects=share_fx), b=dummy())
    f_sh.t = 0
    f_sh.add_stacks(A_sh, A_sh, "wood", 4.0, 2.0, True)
    f_sh.t = 2000
    f_sh.pulse(A_sh)
    sh1 = A_sh.count(A_sh.buffs, "wood")
    f_sh.t = 3000
    f_sh.pulse(A_sh)
    sh2 = A_sh.count(A_sh.buffs, "wood")
    f_sh.t = 4000
    f_sh.pulse(A_sh)
    sh3 = A_sh.count(A_sh.buffs, "wood")
    check("C1 R35 MK_BATCH_DECAY_SHARE decays expired buff batch by ceil(n * share) (4 -> 2 -> 1 -> 0)",
          abs(sh1 - 2.0) <= 1e-9 and abs(sh2 - 1.0) <= 1e-9 and sh3 == 0.0,
          "sh=%.1f,%.1f,%.1f" % (sh1, sh2, sh3))

    # --- 6) R37: 5 micro-hooks ---
    # 6a) snap_cd_to_pulse (Vũ: snap to nearest pulse within tol share)
    f_sn, A_sn, B_sn = setup(
        a=dummy(arts=[E.Art("rain_in", 1.0, 0.02, 2.08), E.Art("rain_out", 1.0, 0.02, 2.25)],
                effects=_fx({"snap_cd_to_pulse": 0.05})),
        b=dummy(),
    )
    A_sn.ready[0] = 1000
    A_sn.ready[1] = 99999
    A_sn.basic_ready = 99999
    f_sn.t = 1000
    f_sn.act(A_sn)
    rdy_in = A_sn.ready[0]
    A_sn.ready[0] = 99999
    A_sn.ready[1] = 1000
    f_sn.act(A_sn)
    rdy_out = A_sn.ready[1]
    # 2.08s is within 5% of 2.0s -> snaps to 2.0s (ready=3000); 2.25s is outside 5% -> stays 2.25s (ready=3250)
    check("C1 R37 MK_SNAP_CD_TO_PULSE snaps within tolerance (2.08->2.0s) and preserves outside (2.25s)",
          rdy_in == 3000 and rdy_out == 3250, "in=%d out=%d" % (rdy_in, rdy_out))

    # 6b) cost_over_pulse (Huyết)
    f_cp2, A_cp2, B_cp2 = setup(
        a=dummy(arts=[E.Art("blood_art", 1.0, 0.0, 2.0, hp_cost=0.10)], effects=_fx({"cost_over_pulse": 1.0})),
        b=dummy(),
    )
    hp_before = A_cp2.hp
    A_cp2.ready[0] = 1000
    A_cp2.basic_ready = 99999
    f_cp2.t = 1000
    f_cp2.act(A_cp2)
    hp_mid = A_cp2.hp
    f_cp2.t = 2000
    f_cp2.pulse(A_cp2)
    hp_after = A_cp2.hp
    check("C1 R37 MK_COST_OVER_PULSE defers hp_cost from act() to next pulse()",
          abs(hp_mid - hp_before) <= 1e-6 and abs((hp_before - hp_after) - 0.10 * A_cp2.hp_max) <= 1e-4,
          "before=%.2f mid=%.2f after=%.2f cost=%.2f" % (hp_before, hp_mid, hp_after, 0.10 * A_cp2.hp_max))

    # 6c) body_as_L3 (Thể) via temporary library effect
    eff_lib = F.effects_library()
    eff_lib["_TestBodyAsL3"] = {"body_as_L3": True}
    try:
        d_bal3 = {
            "name": "bal3", "realm": 2, "layers": [0, 0, 0, 0, 0],
            "ward": {"layers": [40, 0, 20, 10]},
            "body": {"resistance": 20.0, "layers": [0, 0, 0, 0]},
            "arts": [{"id": "fist", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "", "kind": "phys"}],
            "tree_effects": ["_TestBodyAsL3"],
        }
        b_bal3 = F.to_build(F.expand_library(d_bal3), 2, [], "bal3")
        # Realm 2 body_as_l3_pts = 70 -> M=1.70, bs_mult=1.70
        check("C1 R37 body_as_L3 floors empty-gear offence L3 & body L3 to 70 at realm 2",
              abs(b_bal3.M - 1.70) <= 1e-6 and abs(b_bal3.bs_mult - 1.70) <= 1e-6,
              "M=%.4f bs_mult=%.4f" % (b_bal3.M, b_bal3.bs_mult))
    finally:
        eff_lib.pop("_TestBodyAsL3", None)

    # 6d) unscoped_to_scope + chosen_tag (Si)
    eff_lib["_TestSingleObsession"] = {"unscoped_to_scope": 0.5}
    try:
        d_si = {
            "name": "si_build", "realm": 0, "layers": [0, 0, 0, 0, 0],
            "chosen_tag": "sword",
            "effects": [{"id": "raw_l2", "on": "always", "do": [{"mod": {"L2": 40.0}}]}],
            "arts": [
                {"id": "sw", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "", "kind": "phys", "tags": ["sword"]},
                {"id": "pl", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "", "kind": "phys", "tags": ["palm"]},
            ],
            "tree_effects": ["_TestSingleObsession"],
        }
        b_si = F.to_build(F.expand_library(d_si), 0, [], "si_build")
        f_si, A_si, B_si = setup(a=b_si, b=dummy(ward_pts=0.0, block=0.0))
        f_si.rng_set_rolls([0.99] * 10)
        hp0 = B_si.hp
        f_si.hit(A_si, B_si, 1.0, "phys", b_si.arts[0])
        dmg_sw = hp0 - B_si.hp
        hp1 = B_si.hp
        f_si.hit(A_si, B_si, 1.0, "phys", b_si.arts[1])
        dmg_pl = hp1 - B_si.hp
        # Sword gets +20 L2 (40 * 0.5 -> 1.20x), palm gets 0 L2 (1.00x)
        check("C1 R37 unscoped_to_scope rewrites unscoped L2=40 to sword-only L2=20",
              abs(dmg_sw / dmg_pl - 1.20) <= 1e-5,
              "sw=%.3f pl=%.3f ratio=%.4f" % (dmg_sw, dmg_pl, dmg_sw / dmg_pl))
    finally:
        eff_lib.pop("_TestSingleObsession", None)

    # 6e) leech_on_ticks (Ma)
    f_lt0, A_lt0, B_lt0 = setup(a=dummy(M=1.0, leech_hp=0.20), b=dummy(ward_pts=0.0, block=0.0))
    A_lt0.hp = 0.5 * A_lt0.hp_max
    ahp0 = A_lt0.hp
    f_lt0.apply_status(A_lt0, B_lt0, {"id": "bleed", "stacks": 5})
    f_lt0.t = 1000
    f_lt0.pulse(B_lt0)
    healed_off = A_lt0.hp - ahp0

    f_lt1, A_lt1, B_lt1 = setup(
        a=dummy(M=1.0, leech_hp=0.20, effects=_fx({"leech_on_ticks": 1.0})),
        b=dummy(ward_pts=0.0, block=0.0),
    )
    A_lt1.hp = 0.5 * A_lt1.hp_max
    ahp1 = A_lt1.hp
    bhp1 = B_lt1.hp
    f_lt1.apply_status(A_lt1, B_lt1, {"id": "bleed", "stacks": 5})
    f_lt1.t = 1000
    f_lt1.pulse(B_lt1)
    tick_dealt = bhp1 - B_lt1.hp
    healed_on = A_lt1.hp - ahp1
    check("C1 R37 MK_LEECH_ON_TICKS heals caster on tick damage (0 without, 20%% with)",
          healed_off == 0.0 and tick_dealt > 0.0 and abs(healed_on - 0.20 * tick_dealt) <= 1e-4,
          "off=%.4f on=%.4f exp=%.4f" % (healed_off, healed_on, 0.20 * tick_dealt))


def main():
    for name, fn in sorted(globals().items()):
        if name.startswith("t_"):
            fn()
    print("%d failed" % len(FAIL))
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())
