class_name FightPlayback
extends RefCounted
## The fight screen's playback model (design/ux/fight-screen.md, Data Requirements): rebuilds what each side looks
## like at a playback time from a recorded fight's rows ([method GameQuery.practice_fight]). It only reads and adds up
## recorded events, never computes combat, so scrubbing anywhere gives the same picture.
##
## Row layouts are FightLogRow's: PULSE [hp, qi]; ART [cost, hp, qi]; HIT [D, dealt, def_hp, def_qi, att_hp, att_qi];
## TICK [amount, dealt, hp, qi] on [code]other[/code]; QI_TICK [amount, hp, qi] of the foe (side is the status's
## source); SOUL [health removed, linh lực removed, hp, qi] of the foe; REFLECT [amount, dealt, hp, qi] (side reflects
## onto its attacker, the readings are the attacker's); RETURN [amount, dealt, hp, qi] (side's Effect strikes the foe,
## the readings are the foe's); STACKS [n, until_ms, buff 1/0] from side onto other; STATUS
## [stacks, until_ms] onto other; CLEANSE [removed]; STEP [next step]; EMPOWER []; FEED [from slot, to slot, ms];
## EFFECT []; BANK [scale]; DOWN [].
##
## Greybox limits: stacks are summed from their batches and cleanses remove the oldest debuffs first; caps and merges
## inside the engine are not recorded, so a count can differ from the engine's (production/plans/ui-greybox-build.md).

var rows: Array = []
var end_ms: int = 0
## Per side: the largest health and linh lực seen, used as the bars' maximums.
var max_hp := {"A": 1.0, "B": 1.0}
var max_qi := {"A": 1.0, "B": 1.0}
## Per side, per art id: the sorted times it fired.
var fires := {"A": {}, "B": {}}
## Per side, per art id: its cooldown in seconds (from the loadout).
var cooldowns := {"A": {}, "B": {}}
## Per side: true if the fighter carries any Soul art (drives E16 parallel Soul Integrity bar).
var has_soul_art := {"A": false, "B": false}
## Per side: true if native `LK_RHYTHM` rows were logged for this side.
var has_rhythm_rows := {"A": false, "B": false}
## True when the fight log contains any native `LK_RHYTHM` row (disables client-side guessed Composed timer).
var any_rhythm_rows: bool = false
## Per side: exact Qi exhaustion timestamp in ms (`-1` if sustained throughout).
var dry_at_ms := {"A": -1, "B": -1}
## Per side: first `LK_FATIGUE` timestamp in ms (`-1` if no fatigue ticks occurred).
var fatigue_start_ms := {"A": -1, "B": -1}
## Sorted timestamps (ms) of major combat beats (art casts, act transitions, ward breaks, rhythm shifts, KO) for Auto-Pace.
var major_event_times_ms: PackedFloat64Array = PackedFloat64Array()
## True when built for a zero-mutation Observer Mode spectator replay (`FightScreen.open_spectator_replay`).
var is_spectator_replay: bool = false
## Unique replay identifier from `w_observer_state` (`""` for live/practice fights).
var replay_id: String = ""
## Replay authenticity tag: `"authoritative"` (exact CombatService playback) or `"reenactment"` (outcome-conditioned).
var replay_kind: String = ""
## True when all reenactment seeds diverged and the replay opens directly to the outcome summary card.
var spectator_fallback: bool = false


## Builds the model from [param fight] (a practice_fight result).
## Optional [param art_tiers] maps art IDs -> VFX/power tier (0..4) so Auto-Pace slows for Tier 3-4 arts
## rather than every routine basic/Tier-1 cast.
static func from_fight(fight: Dictionary, art_tiers: Dictionary = {}) -> FightPlayback:
	var p := FightPlayback.new()
	p.rows = Array(fight.get("rows", []))
	var autopsy: Dictionary = Dictionary(fight.get("autopsy_summary", fight.get("autopsy", {})))
	var side_art_tiers := {"A": {}, "B": {}}
	for side in ["A", "B"]:
		var side_l: String = side.to_lower()
		var info: Dictionary = fight.get(side_l, {})
		var end_d: Dictionary = Dictionary(fight.get(side_l + "_end", {}))
		var init_hp_max: float = float(end_d.get("hp_max", info.get("hp_max", 0.0)))
		if init_hp_max > 0.0:
			p.max_hp[side] = maxf(float(p.max_hp[side]), init_hp_max)
		var aut_side: Dictionary = Dictionary(autopsy.get(side_l, {}))
		var dry_v: int = int(aut_side.get("dry_at_ms", end_d.get("dry_at_ms", -1)))
		if side == "A" and dry_v < 0 and autopsy.has("dry_at_ms"):
			dry_v = int(autopsy.get("dry_at_ms", -1))
		p.dry_at_ms[side] = dry_v
		if bool(info.get("has_soul_art", false)):
			p.has_soul_art[side] = true
		for art in Array(info.get("arts", [])):
			if art is Dictionary:
				var ad: Dictionary = art as Dictionary
				var aid_s: String = str(ad.id)
				p.cooldowns[side][aid_s] = float(ad.get("cd", 3.0))
				var explicit_tier: int = int(ad.get("tier", ad.get("vfx_tier", -1)))
				if explicit_tier < 0 and art_tiers.has(aid_s):
					explicit_tier = int(art_tiers[aid_s])
				if explicit_tier >= 0:
					(side_art_tiers[side] as Dictionary)[aid_s] = explicit_tier
				if (
					str(ad.get("dtype", "")).to_lower() == "soul"
					or str(ad.get("element", "")).to_lower() == "soul"
					or float(ad.get("soul_pct", 0.0)) > 0.0
				):
					p.has_soul_art[side] = true
		for comp in Array(info.get("companions", [])):
			if comp is Dictionary:
				var cid: String = str((comp as Dictionary).get("id", (comp as Dictionary).get("comp_id", "")))
				if cid != "":
					p.cooldowns[side][cid] = float((comp as Dictionary).get("cd", 1.0))
	var major_set: Dictionary = {}
	var pending_heavy_crits: Array[Dictionary] = []
	var seen_fatigue := {"A": false, "B": false}
	for r in p.rows:
		var tm_i: int = int(r.t_ms)
		var kind_s: String = str(r.kind)
		var side_s: String = str(r.side)
		p.end_ms = maxi(p.end_ms, tm_i)
		for reading in hp_qi(r):
			p.max_hp[reading[0]] = maxf(float(p.max_hp[reading[0]]), float(reading[1]))
			p.max_qi[reading[0]] = maxf(float(p.max_qi[reading[0]]), float(reading[2]))
		if kind_s == "art":
			var aid_f: String = str(r.art)
			var list: Array = p.fires[side_s].get(aid_f, [])
			list.append(tm_i)
			p.fires[side_s][aid_f] = list
			if _is_major_art_beat(aid_f, side_s, side_art_tiers, art_tiers, p.cooldowns):
				major_set[tm_i] = true
		elif kind_s == "hit":
			var hk_l: String = str(r.get("hit_kind", "")).strip_edges().to_lower()
			if hk_l == "companion":
				var ckey: String = str(r.art) if str(r.art) != "" else "companion"
				var clist: Array = p.fires[side_s].get(ckey, [])
				clist.append(tm_i)
				p.fires[side_s][ckey] = clist
			var hvals: Array = Array(r.get("values", []))
			var hit_crit: bool = (
				bool(r.get("is_crit", false))
				or bool(r.get("crit", false))
				or (hvals.size() >= 7 and float(hvals[6]) >= 0.5)
			)
			if hit_crit:
				var hit_art_l: String = str(r.get("art", "")).strip_edges().to_lower()
				var is_cast_crit: bool = (
					hk_l in ["art", "talisman", "phu_bao"]
					or hit_art_l.begins_with("tal:")
					or hit_art_l.begins_with("pb:")
					or hit_art_l.begins_with("phu_bao")
					or (
						hk_l == ""
						and hit_art_l != ""
						and not (hit_art_l in ["basic", "basic_attack", "companion"])
					)
				)
				if is_cast_crit:
					major_set[tm_i] = true
				else:
					var dealt_v: float = (
						float(hvals[1])
						if hvals.size() >= 2
						else (float(hvals[0]) if hvals.size() >= 1 else 0.0)
					)
					var tgt_s: String = str(r.get("other", "")).strip_edges().to_upper()
					if not (tgt_s in ["A", "B"]):
						tgt_s = foe_of(side_s)
					pending_heavy_crits.append({"t_ms": tm_i, "target": tgt_s, "dealt": dealt_v})
		elif kind_s == "rhythm":
			if side_s in ["A", "B"]:
				p.has_rhythm_rows[side_s] = true
			p.any_rhythm_rows = true
		elif kind_s == "fatigue":
			if side_s in ["A", "B"] and not bool(seen_fatigue[side_s]):
				seen_fatigue[side_s] = true
				p.fatigue_start_ms[side_s] = tm_i
				major_set[tm_i] = true
		elif kind_s in [
			"pb_start", "pb_interrupt", "ward_break", "ward_shatter",
			"cull", "down", "tribulation", "tribulation_strike"
		]:
			major_set[tm_i] = true
		elif kind_s == "escape":
			if str(r.get("art", "")).strip_edges().to_lower() != "failed":
				major_set[tm_i] = true
	for hc in pending_heavy_crits:
		var tgt_hp_max: float = maxf(1.0, float(p.max_hp.get(str(hc["target"]), 1.0)))
		if float(hc["dealt"]) >= 0.08 * tgt_hp_max:
			major_set[int(hc["t_ms"])] = true
	for side in ["A", "B"]:
		var d_ms: int = int(p.dry_at_ms.get(side, -1))
		if d_ms >= 0:
			major_set[d_ms] = true
	for act_ev in FightHudTelegraphs.derive_act_transitions(fight, p.rows):
		var act_t: int = int(round(float(act_ev.get("t_ms", -1.0))))
		if act_t >= 0:
			major_set[act_t] = true
	var m_keys: Array = major_set.keys()
	m_keys.sort()
	p.major_event_times_ms = PackedFloat64Array()
	for mk in m_keys:
		p.major_event_times_ms.append(float(mk))
	if bool(fight.get("spectator_replay", false)):
		p.is_spectator_replay = true
		p.replay_id = str(fight.get("replay_id", ""))
		p.replay_kind = str(fight.get("replay_kind", "reenactment"))
		p.spectator_fallback = bool(fight.get("spectator_fallback", false))
	return p


## Builds a zero-mutation spectator replay [FightPlayback] model directly from a
## [method GameSession.replay_spectator_fight] result dictionary (or pre-serialized fight payload).
static func from_spectator_replay(replay_result: Dictionary, art_tiers: Dictionary = {}) -> FightPlayback:
	var fight_dict: Dictionary = spectator_replay_to_fight_dict(replay_result)
	var p: FightPlayback = from_fight(fight_dict, art_tiers)
	p.is_spectator_replay = true
	p.replay_id = str(fight_dict.get("replay_id", ""))
	p.replay_kind = str(fight_dict.get("replay_kind", "reenactment"))
	p.spectator_fallback = bool(fight_dict.get("spectator_fallback", false))
	return p


## Pure read-only converter translating a [method GameSession.replay_spectator_fight] payload into
## the standard `fight` dictionary consumed by [method from_fight] and [method FightScreen.open_fight].
## Performs zero mutation to [param replay_result] or any game state.
static func spectator_replay_to_fight_dict(replay_result: Dictionary) -> Dictionary:
	var rid: String = str(replay_result.get("replay_id", "")).strip_edges()
	var rkind: String = str(replay_result.get("replay_kind", "reenactment")).strip_edges().to_lower()
	if rkind != "authoritative":
		rkind = "reenactment"
	var is_fallback: bool = bool(replay_result.get("fallback", false))
	var lethal: bool = bool(replay_result.get("lethal", false))

	# Case 1: Caller supplied a pre-serialized fight dictionary under `"fight"` or directly at top-level.
	var pre_v: Variant = replay_result.get("fight", null)
	if pre_v is Dictionary and not (pre_v as Dictionary).is_empty():
		var pre: Dictionary = (pre_v as Dictionary).duplicate(true)
		pre["spectator_replay"] = true
		pre["replay_id"] = rid if rid != "" else str(pre.get("replay_id", ""))
		pre["replay_kind"] = rkind
		pre["spectator_fallback"] = is_fallback
		pre["lethal"] = lethal or bool(pre.get("lethal", false))
		return pre
	if replay_result.has("rows") and replay_result.get("a") is Dictionary and replay_result.get("b") is Dictionary:
		var direct: Dictionary = replay_result.duplicate(true)
		direct["spectator_replay"] = true
		direct["replay_id"] = rid
		direct["replay_kind"] = rkind
		direct["spectator_fallback"] = is_fallback
		direct["lethal"] = lethal
		return direct

	# Case 2: Raw `GameSession.replay_spectator_fight()` result with `FightResult` and `descriptor`.
	var desc: Dictionary = (
		(replay_result.get("descriptor") as Dictionary)
		if replay_result.get("descriptor") is Dictionary
		else {}
	)
	var a_id: String = str(replay_result.get("a_id", desc.get("a_id", "A")))
	var b_id: String = str(replay_result.get("b_id", desc.get("b_id", "B")))
	var build_a: Dictionary = (
		(desc.get("build_a") as Dictionary) if desc.get("build_a") is Dictionary else {}
	)
	var build_b: Dictionary = (
		(desc.get("build_b") as Dictionary) if desc.get("build_b") is Dictionary else {}
	)
	var a_name: String = str(
		replay_result.get("a_name", desc.get("a_name", build_a.get("name", a_id)))
	).strip_edges()
	var b_name: String = str(
		replay_result.get("b_name", desc.get("b_name", build_b.get("name", b_id)))
	).strip_edges()
	if a_name == "":
		a_name = a_id if a_id != "" else "Fighter A"
	if b_name == "":
		b_name = b_id if b_id != "" else "Fighter B"

	var raw_res: Variant = replay_result.get("result", null)
	var rows: Array = []
	var winner_code: String = ""
	var ending_s: String = "ko"
	var t_ms_v: int = 0
	var seconds_v: float = 0.0
	var a_end_d: Dictionary = {}
	var b_end_d: Dictionary = {}
	var miss_sum: Dictionary = {"A": {}, "B": {}}
	var life_costs_d: Dictionary = {"A": 0.0, "B": 0.0}

	if raw_res is FightResult:
		var fr: FightResult = raw_res as FightResult
		winner_code = fr.win_code()
		var end_keys: PackedStringArray = FightResult.Ending.keys()
		var e_idx: int = clampi(int(fr.ending), 0, maxi(0, end_keys.size() - 1))
		ending_s = str(end_keys[e_idx]).to_lower()
		t_ms_v = int(fr.t_ms)
		seconds_v = float(fr.seconds)
		miss_sum = Dictionary(fr.art_miss_summary).duplicate(true)
		life_costs_d = Dictionary(fr.life_costs).duplicate(true)
		a_end_d = _spectator_fighter_end(fr.a_end)
		b_end_d = _spectator_fighter_end(fr.b_end)
		var kind_keys: PackedStringArray = FightLogRow.Kind.keys()
		for row in fr.log_rows:
			if row == null:
				continue
			var vals: Array = Array(row.values)
			var k_idx: int = clampi(int(row.kind), 0, maxi(0, kind_keys.size() - 1))
			var rdict := {
				"kind": str(kind_keys[k_idx]).to_lower(),
				"t_ms": int(row.t_ms),
				"side": str(row.side),
				"other": str(row.other),
				"art": str(row.art_id),
				"hit_kind": str(row.hit_kind),
				"values": vals,
			}
			if row.kind == FightLogRow.Kind.HIT:
				rdict["is_crit"] = row.is_crit or (vals.size() > 6 and float(vals[6]) > 0.5)
				rdict["ward_sh"] = row.ward_sh if not is_zero_approx(row.ward_sh) else (float(vals[7]) if vals.size() > 7 else 0.0)
				rdict["body_sh"] = row.body_sh if not is_zero_approx(row.body_sh) else (float(vals[8]) if vals.size() > 8 else 0.0)
				rdict["ward_drain"] = row.ward_drain if not is_zero_approx(row.ward_drain) else (float(vals[9]) if vals.size() > 9 else 0.0)
			rows.append(rdict)
	else:
		var wid_str: String = str(replay_result.get("winner_id", replay_result.get("expected_winner_id", "")))
		if wid_str != "" and wid_str == a_id:
			winner_code = "A"
		elif wid_str != "" and wid_str == b_id:
			winner_code = "B"
		else:
			winner_code = ""
		is_fallback = true

	var side_a: Dictionary = _spectator_side_info(a_id, a_name, build_a, a_end_d)
	var side_b: Dictionary = _spectator_side_info(b_id, b_name, build_b, b_end_d)
	return {
		"ok": bool(replay_result.get("ok", true)),
		"spectator_replay": true,
		"replay_id": rid,
		"replay_kind": rkind,
		"spectator_fallback": is_fallback,
		"lethal": lethal,
		"situation": str(desc.get("situation", "world_duel")),
		"rows": rows,
		"a": side_a,
		"b": side_b,
		"winner": winner_code,
		"ending": ending_s,
		"t_ms": t_ms_v,
		"seconds": seconds_v,
		"a_end": a_end_d,
		"b_end": b_end_d,
		"art_miss_summary": miss_sum,
		"life_costs": life_costs_d,
		"autopsy_summary": {},
		"notes": [],
	}


static func _spectator_fighter_end(fe: FighterEnd) -> Dictionary:
	if fe == null:
		return {}
	return {
		"health": float(fe.health),
		"health_max": float(fe.health_max),
		"hp_max": float(fe.health_max),
		"linh_luc": float(fe.linh_luc),
		"linh_luc_base": float(fe.linh_luc_base),
		"down": bool(fe.down),
		"spent": float(fe.spent),
		"dealt": float(fe.dealt),
		"fatigue": float(fe.fatigue),
		"healed": float(fe.healed),
		"ward_paid": float(fe.ward_paid),
		"dry_at_ms": int(fe.dry_at_ms),
	}


static func _spectator_side_info(pid: String, display_name: String, build_d: Dictionary, end_d: Dictionary) -> Dictionary:
	var arts_out: Array = []
	for raw_a in Array(build_d.get("arts", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			var aid: String = str(ad.get("id", ""))
			if aid != "":
				arts_out.append({
					"id": aid,
					"name": str(ad.get("name", FightLog.humanize_id(aid))),
					"cd": float(ad.get("cd", 3.0)),
					"cost": float(ad.get("cost", 0.0)),
					"element": str(ad.get("element", "")),
					"dtype": str(ad.get("dtype", "")),
					"pool": str(ad.get("pool", "qi")),
				})
		elif str(raw_a) != "":
			var aid_s: String = str(raw_a)
			arts_out.append({
				"id": aid_s,
				"name": FightLog.humanize_id(aid_s),
				"cd": 3.0,
				"cost": 0.0,
				"element": "",
				"dtype": "",
				"pool": "qi",
			})
	return {
		"id": pid,
		"name": display_name,
		"realm": str(build_d.get("realm_label", build_d.get("realm", ""))),
		"roots": str(build_d.get("roots", "")),
		"sect_name": str(build_d.get("sect_name", "")),
		"portrait": Dictionary(build_d.get("portrait", {})) if build_d.get("portrait") is Dictionary else {},
		"arts": arts_out,
		"companions": [],
		"wards": [],
		"shields": [],
		"feeds": [],
		"effects": [],
		"effect_info": {},
		"items": [],
		"slotted_combat": [],
		"slotted_phu_bao": {},
		"hp_max": float(end_d.get("health_max", build_d.get("hp_max", 100.0))),
		"sheet": Dictionary(build_d.get("sheet", {})) if build_d.get("sheet") is Dictionary else {},
	}


static func _is_major_art_beat(
	aid: String, side_s: String, side_art_tiers: Dictionary, art_tiers: Dictionary, cds: Dictionary
) -> bool:
	var low_a: String = aid.strip_edges().to_lower()
	if low_a == "" or low_a == "basic" or low_a == "basic_attack":
		return false
	if low_a.begins_with("pb:") or low_a.begins_with("phu_bao"):
		return true
	var tier: int = -1
	if side_s in ["A", "B"] and (side_art_tiers[side_s] as Dictionary).has(aid):
		tier = int((side_art_tiers[side_s] as Dictionary)[aid])
	elif art_tiers.has(aid):
		tier = int(art_tiers[aid])
	if tier >= 0:
		return tier >= 3
	# Fallback when no tier metadata is provided: treat long-cooldown signature arts (>= 6.0 s) as major beats.
	if side_s in ["A", "B"] and (cds[side_s] as Dictionary).has(aid):
		return float((cds[side_s] as Dictionary)[aid]) >= 6.0
	return false


## The other side's label.
static func foe_of(side: String) -> String:
	return "B" if side == "A" else "A"


## The [side, hp, qi] readings a row carries.
static func hp_qi(r: Dictionary) -> Array:
	var v: Array = Array(r.values)
	var side: String = str(r.side)
	match str(r.kind):
		"pulse":
			return [[side, v[0], v[1]]] if v.size() >= 2 else []
		"art":
			return [[side, v[1], v[2]]] if v.size() >= 3 else []
		"hit":
			return [[foe_of(side), v[2], v[3]], [side, v[4], v[5]]] if v.size() >= 6 else []
		"tick", "soul":
			var target: String = str(r.other) if str(r.other) != "" else foe_of(side)
			return [[target, v[v.size() - 2], v[v.size() - 1]]] if v.size() >= 2 else []
		"reflect", "return":
			return [[foe_of(side), v[2], v[3]]] if v.size() >= 4 else []
		"qi_tick":
			var drained: String = str(r.other) if str(r.other) in ["A", "B"] else foe_of(side)
			return [[drained, v[1], v[2]]] if v.size() >= 3 else []
	return []


## How charged an art is at [param t] (0 just fired, 1 ready): the share of the gap between its last firing and its
## next one in the record, or of its cooldown after the last firing.
func charge(side: String, art_id: String, t: float) -> float:
	var times: Array = fires[side].get(art_id, [])
	var last: float = -1.0
	var nxt: float = -1.0
	for tm in times:
		if float(tm) <= t:
			last = float(tm)
		elif nxt < 0.0:
			nxt = float(tm)
	if last < 0.0:
		return clampf(t / nxt, 0.0, 1.0) if nxt > 0.0 else 1.0
	var span: float = (nxt - last) if nxt > 0.0 else float(cooldowns[side].get(art_id, 3.0)) * 1000.0
	return clampf((t - last) / maxf(1.0, span), 0.0, 1.0)


## Returns the deterministic Auto-Pace speed multiplier at playback time [param t_ms]:
## cruises at [param quiet_speed] (default `2.5x`) during quiet intervals and smoothly eases to
## [param action_speed] (default `1.0x`) around major casts and act transitions.
func recommended_pace(
	t_ms: float,
	quiet_speed: float = 2.5,
	action_speed: float = 1.0,
	lead_ms: float = 350.0,
	trail_ms: float = 650.0,
	ramp_ms: float = 400.0
) -> float:
	if major_event_times_ms.is_empty():
		return quiet_speed
	var min_dist: float = INF
	for ev_t in major_event_times_ms:
		if t_ms >= ev_t - lead_ms and t_ms <= ev_t + trail_ms:
			return action_speed
		var d: float = (ev_t - lead_ms) - t_ms if t_ms < ev_t - lead_ms else t_ms - (ev_t + trail_ms)
		if d < min_dist:
			min_dist = d
		if ev_t - lead_ms > t_ms + ramp_ms:
			break
	if min_dist >= ramp_ms or ramp_ms <= 0.001:
		return quiet_speed
	var u: float = clampf(min_dist / ramp_ms, 0.0, 1.0)
	var smooth: float = u * u * (3.0 - 2.0 * u)
	return lerpf(action_speed, quiet_speed, smooth)


## The state at playback time [param t] (ms): per side health, linh lực, down, each art's tally, stacks, statuses,
## fired Effects; the pulse count; the log rows up to t; and the recent hits, ticks, feeds and fires within
## [param recent_ms] for floating numbers, link lines and flashes.
func state_at(t: float, recent_ms: float = 900.0) -> Dictionary:
	var sides := {}
	for side in ["A", "B"]:
		sides[side] = {
			"hp": max_hp[side],
			"qi": max_qi[side],
			"soul_share": 1.0,
			"dealt_soul": bool(has_soul_art.get(side, false)),
			"last_act_ms": 0.0,
			"rhythm_state": "neutral",
			"rhythm_since_ms": 0.0,
			"rhythm_native": any_rhythm_rows or bool(has_rhythm_rows.get(side, false)),
			"art_holds": {},
			"fatigue_ticks": 0,
			"fatigue_total": 0.0,
			"fatigue_start_ms": -1.0,
			"evades": 0,
			"counters": {},
			"bind_flame_mode": "",
			"held_rest_until_ms": -1.0,
			"held_rest": false,
			"refuse_down_spent": false,
			"refuse_down_count": 0,
			"last_act_window": false,
			"down": false,
			"arts": {},
			"buffs": [],
			"debuffs": [],
			"statuses": {},
			"effects": {},
			"bank": {},
		}
	var log_rows: Array = []
	var recent: Array = []
	var heal_events: Array = []
	var has_hp_reading := {"A": false, "B": false}
	var pulses: int = 0
	for r in rows:
		var tm: float = float(r.t_ms)
		if tm > t:
			break
		var kind: String = str(r.kind)
		var side: String = str(r.side)
		var v: Array = Array(r.values)
		var prev_hp := {"A": float(sides["A"].hp), "B": float(sides["B"].hp)}
		var row_heal_recorded := {"A": false, "B": false}
		for reading in hp_qi(r):
			var r_side: String = str(reading[0])
			var new_hp: float = maxf(0.0, float(reading[1]))
			var new_qi: float = maxf(0.0, float(reading[2]))
			if has_hp_reading.get(r_side, false) and kind in ["art", "pulse", "heal", "heal_restored"]:
				var hp_delta: float = new_hp - float(prev_hp.get(r_side, new_hp))
				if hp_delta >= 1.0:
					row_heal_recorded[r_side] = true
					if t - tm <= recent_ms:
						heal_events.append({
							"side": r_side,
							"amount": hp_delta,
							"t_ms": tm,
							"kind": kind,
							"art": str(r.get("art", "")),
						})
			sides[r_side].hp = new_hp
			sides[r_side].qi = new_qi
			has_hp_reading[r_side] = true
		var target: String = str(r.other) if str(r.other) in ["A", "B"] else foe_of(side)
		# Explicit heal rows or self_heal art rows carrying heal_amt (without double-counting HP delta).
		if kind in ["heal", "heal_restored"]:
			var htarget: String = target if str(r.other) in ["A", "B"] else side
			var hamt: float = float(r.get("amount", float(v[0]) if v.size() > 0 else 0.0))
			if hamt >= 0.5 and htarget in ["A", "B"] and not bool(row_heal_recorded.get(htarget, false)):
				row_heal_recorded[htarget] = true
				if t - tm <= recent_ms:
					heal_events.append({
						"side": htarget,
						"amount": hamt,
						"t_ms": tm,
						"kind": kind,
						"art": str(r.get("art", "")),
					})
		elif kind == "art" and side in ["A", "B"] and not bool(row_heal_recorded.get(side, false)):
			var expl_heal: float = float(r.get("heal_amt", r.get("heal_delta", 0.0)))
			if expl_heal >= 1.0:
				row_heal_recorded[side] = true
				if t - tm <= recent_ms:
					heal_events.append({
						"side": side,
						"amount": expl_heal,
						"t_ms": tm,
						"kind": kind,
						"art": str(r.get("art", "")),
					})
		match kind:
			"pulse":
				if side == "A":
					pulses += 1
			"art":
				var aid_fired: String = str(r.art)
				var a: Dictionary = _art(sides[side], aid_fired)
				a.count += 1
				a.empowered = false
				if side in ["A", "B"]:
					sides[side].last_act_ms = tm
					(sides[side].art_holds as Dictionary).erase(aid_fired)
					if aid_fired == "the-held-rest":
						sides[side].held_rest_until_ms = maxf(float(sides[side].held_rest_until_ms), tm + 2000.0)
			"rhythm":
				if side in ["A", "B"]:
					var rname: String = str(r.get("art", "")).strip_edges().to_lower()
					if rname == "" and v.size() > 0:
						var rcode: int = int(round(float(v[0])))
						rname = "composed" if rcode == 2 else ("pressing" if rcode == 1 else "neutral")
					if rname in ["composed", "pressing", "neutral"]:
						sides[side].rhythm_state = rname
						sides[side].rhythm_since_ms = tm
						sides[side].rhythm_native = true
			"miss":
				if side in ["A", "B"]:
					var miss_aid: String = str(r.get("art", ""))
					var miss_rsn: String = str(r.get("hit_kind", "")).strip_edges().to_lower()
					if miss_aid != "" and miss_rsn != "":
						sides[side].art_holds[miss_aid] = {
							"reason": miss_rsn,
							"t_ms": tm,
							"count": int(v[0]) if v.size() > 0 else 1,
						}
			"fatigue":
				if side in ["A", "B"]:
					var f_dmg: float = float(v[0]) if v.size() > 0 else 0.0
					if v.size() >= 2:
						sides[side].hp = maxf(0.0, float(v[1]))
					sides[side].fatigue_ticks = int(sides[side].fatigue_ticks) + 1
					sides[side].fatigue_total = (
						float(v[2]) if v.size() >= 3 else (float(sides[side].fatigue_total) + f_dmg)
					)
					if float(sides[side].fatigue_start_ms) < 0.0:
						sides[side].fatigue_start_ms = tm
			"evade":
				var ev_s: String = str(r.get("other", "")).to_upper()
				if not (ev_s in ["A", "B"]):
					ev_s = side
				if ev_s in ["A", "B"]:
					sides[ev_s].evades = int(sides[ev_s].evades) + 1
			"hit":
				var hkind: String = str(r.get("hit_kind", ""))
				var key: String = str(r.art) if str(r.art) != "" else ("companion" if hkind == "companion" else "basic")
				var a2: Dictionary = _art(sides[side], key)
				if hkind == "companion":
					a2.count += 1
				a2.dmg += float(v[1]) if v.size() > 1 else 0.0
				if side in ["A", "B"] and hkind != "companion":
					sides[side].last_act_ms = tm
			"soul":
				if side in ["A", "B"]:
					sides[side].dealt_soul = true
				if target in ["A", "B"]:
					if r.has("soul_share"):
						sides[target].soul_share = clampf(float(r.get("soul_share", 1.0)), 0.0, 1.0)
					elif v.size() >= 1:
						var soul_dmg: float = maxf(0.0, float(v[0]))
						var denom: float = maxf(1.0, float(max_hp.get(target, 1.0)))
						sides[target].soul_share = clampf(float(sides[target].soul_share) - soul_dmg / denom, 0.0, 1.0)
			"meter":
				if side in ["A", "B"] and str(r.art) != "" and v.size() >= 1:
					sides[side].counters[str(r.art)] = float(v[0])
			"step":
				_art(sides[side], str(r.art)).step = int(v[0]) if v.size() > 0 else 0
			"empower":
				_art(sides[side], str(r.art)).empowered = true
			"stacks":
				if v.size() < 2:
					continue
				var batch := {"el": str(r.get("art", "")), "n": float(v[0]), "until": float(v[1])}
				sides[target]["buffs" if v.size() > 2 and float(v[2]) > 0.5 else "debuffs"].append(batch)
			"status":
				if v.size() < 2:
					continue
				sides[target].statuses[str(r.get("art", ""))] = {"stacks": float(v[0]), "until": float(v[1])}
			"cleanse":
				var left: float = float(v[0]) if v.size() > 0 else 0.0
				for b in sides[side].debuffs:
					var take: float = minf(left, float(b.n))
					b.n = float(b.n) - take
					left -= take
				if left > 0.0:
					var rem_keys: Array[String] = []
					for sid in sides[side].statuses:
						if left <= 0.0:
							break
						var st_d: Dictionary = sides[side].statuses[sid] as Dictionary
						var st_until: float = float(st_d.get("until", -1.0))
						if st_until >= 0.0 and st_until <= tm:
							continue
						var cur_s: float = maxf(0.0, float(st_d.get("stacks", 0.0)))
						var take_s: float = minf(left, cur_s)
						st_d["stacks"] = cur_s - take_s
						left -= take_s
						if float(st_d["stacks"]) <= 0.001:
							rem_keys.append(str(sid))
					for rk in rem_keys:
						sides[side].statuses.erase(rk)
			"effect":
				var eff_id: String = str(r.art)
				sides[side].effects[eff_id] = int(sides[side].effects.get(eff_id, 0)) + 1
				var eff_l: String = eff_id.to_lower()
				if eff_l == "bind-the-flame-fuse":
					sides[side].bind_flame_mode = "fuse"
				elif eff_l == "bind-the-flame-wall":
					sides[side].bind_flame_mode = "wall"
				elif eff_l == "held-rest-start":
					sides[side].held_rest_until_ms = maxf(float(sides[side].held_rest_until_ms), tm + 2000.0)
				elif bool(r.get("refuse_down", false)) or eff_l.contains("refuse_down") or eff_l.contains("grave-silk") or eff_l.contains("nine-wicks") or eff_l.contains("nine_wicks") or eff_l.contains("blood-debt") or eff_l.contains("last breath"):
					sides[side].refuse_down_spent = true
			"bank":
				sides[side].bank[str(r.art)] = float(v[0]) if v.size() > 0 else 0.0
				if side in ["A", "B"] and str(r.art) != "" and v.size() > 0:
					sides[side].counters[str(r.art)] = float(v[0])
			"down":
				var down_sub: String = str(r.get("art", "")).strip_edges().to_lower()
				if down_sub == "refused":
					sides[side].down = false
					sides[side].last_act_window = false
					sides[side].refuse_down_spent = true
					sides[side].refuse_down_count = int(sides[side].get("refuse_down_count", 0)) + 1
					if float(sides[side].hp) <= 0.0:
						sides[side].hp = maxf(1.0, float(v[0]) if v.size() > 0 else 1.0)
				elif down_sub == "window":
					sides[side].down = false
					sides[side].last_act_window = true
				else:
					sides[side].down = true
					sides[side].last_act_window = false
		log_rows.append(r)
		if t - tm <= recent_ms and kind in ["hit", "tick", "feed", "art", "heal", "heal_restored"]:
			if bool(row_heal_recorded.get("A", false)) or bool(row_heal_recorded.get("B", false)):
				var r_copy: Dictionary = r.duplicate()
				var h_side: String = "A" if bool(row_heal_recorded.get("A", false)) else "B"
				for he in heal_events:
					if is_equal_approx(float(he.t_ms), tm) and str(he.side) == h_side:
						r_copy["heal_delta"] = float(he.amount)
						break
				recent.append(r_copy)
			else:
				recent.append(r)
	for side in ["A", "B"]:
		sides[side].buff_totals = _totals(sides[side].buffs, t)
		sides[side].debuff_totals = _totals(sides[side].debuffs, t)
		var live := {}
		for sid in sides[side].statuses:
			var st: Dictionary = sides[side].statuses[sid]
			if float(st.until) < 0.0 or float(st.until) > t:
				live[sid] = st
		sides[side].statuses = live
		sides[side].held_rest = (
			float(sides[side].held_rest_until_ms) > t
			or live.has("held_rest")
			or float(sides[side].counters.get("held_rest", 0.0)) >= 1.0
		)
	return {"sides": sides, "pulses": pulses, "log": log_rows, "recent": recent, "heal_events": heal_events}


static func _art(side_state: Dictionary, id: String) -> Dictionary:
	if not side_state.arts.has(id):
		side_state.arts[id] = {"count": 0, "dmg": 0.0, "step": 0, "empowered": false}
	return side_state.arts[id]


## Live stacks per element at [param t]: {element: {n, until (the latest expiry, -1 none)}}.
static func _totals(batches: Array, t: float) -> Dictionary:
	var out := {}
	for b in batches:
		var live: bool = float(b.until) < 0.0 or float(b.until) > t
		if not live or float(b.n) <= 0.0:
			continue
		var cur: Dictionary = out.get(str(b.el), {"n": 0.0, "until": 0.0})
		cur.n = float(cur.n) + float(b.n)
		cur.until = -1.0 if float(b.until) < 0.0 or float(cur.until) < 0.0 else maxf(float(cur.until), float(b.until))
		out[str(b.el)] = cur
	return out


## Computes sorted per-art Damage Dealt, Incoming Damage Taken, and Qi Spent breakdowns for the
## 2-Tab Post-Fight Autopsy Scorecard (`fight_screen.gd`). Honors explicit breakdown arrays on
## `autopsy_summary` / `autopsy` if provided, otherwise aggregates deterministically from `rows`.
static func compute_autopsy_breakdowns(fight: Dictionary, loc_override: Loc = null) -> Dictionary:
	var dealt_map: Dictionary = {}
	var incoming_map: Dictionary = {}
	var qi_map: Dictionary = {}
	var sustain_map: Dictionary = {}
	var names_a: Dictionary = _art_name_map(Dictionary(fight.get("a", {})))
	var names_b: Dictionary = _art_name_map(Dictionary(fight.get("b", {})))
	var pools_a: Dictionary = _art_pool_map(Dictionary(fight.get("a", {})))
	var autopsy: Dictionary = Dictionary(fight.get("autopsy_summary", fight.get("autopsy", {})))
	var ward_abs_rows: float = 0.0
	var body_abs_rows: float = 0.0
	var healed_rows_a: float = 0.0

	for raw_r in Array(fight.get("rows", [])):
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var kind: String = str(r.get("kind", "")).to_lower()
		var side: String = str(r.get("side", "")).to_upper()
		var other: String = str(r.get("other", "")).to_upper()
		var aid: String = str(r.get("art", ""))
		var hk: String = str(r.get("hit_kind", "")).to_lower()
		var vals: Array = Array(r.get("values", []))

		if kind == "art" and side == "A":
			var cost: float = float(vals[0]) if vals.size() > 0 else 0.0
			var pool_s: String = str(pools_a.get(aid, "qi"))
			if cost > 0.0 and pool_s == "qi":
				var qkey: String = aid if aid != "" else "art"
				_accum_breakdown(qi_map, qkey, str(names_a.get(aid, FightLog.humanize_id(qkey))), cost)
		elif kind == "fatigue":
			# Fatigue is ALWAYS self-targeted for both side A and side B (never incoming damage to the foe).
			if side == "A":
				var fdmg: float = float(vals[0]) if vals.size() > 0 else 0.0
				if fdmg > 0.0:
					var fat_lbl: String = FightHudTelegraphs.tr_hud(loc_override, "ui.fight.autopsy_fatigue", "Fatigue")
					_accum_breakdown(incoming_map, "fatigue", fat_lbl, fdmg)
		elif kind in ["heal", "heal_restored"]:
			var h_tgt: String = other if other in ["A", "B"] else side
			if h_tgt == "A":
				var h_amt: float = float(r.get("amount", float(vals[0]) if vals.size() > 0 else 0.0))
				if h_amt > 0.0:
					healed_rows_a += h_amt
		elif kind == "ward_absorb" and side == "A":
			var wa_amt: float = float(r.get("amount", float(vals[0]) if vals.size() > 0 else 0.0))
			if wa_amt > 0.0:
				ward_abs_rows += wa_amt
		elif kind == "defend" and side == "A":
			ward_abs_rows += maxf(0.0, float(r.get("ward_sh", 0.0)))
			body_abs_rows += maxf(0.0, float(r.get("body_sh", r.get("body", 0.0))))
		else:
			if kind == "hit":
				var hit_tgt: String = other if other in ["A", "B"] else foe_of(side)
				if hit_tgt == "A":
					var ws_h: float = maxf(0.0, float(r.get("ward_sh", float(vals[7]) if vals.size() >= 8 else 0.0)))
					var bs_h: float = maxf(0.0, float(r.get("body_sh", float(vals[8]) if vals.size() >= 9 else 0.0)))
					ward_abs_rows += ws_h
					body_abs_rows += bs_h
			var d_amt: float = FightLog.dealt(r)
			if d_amt <= 0.0:
				continue
			var tgt: String = foe_of(side)
			if kind in ["tick", "soul"] and other in ["A", "B"]:
				tgt = other
			if side == "A" and tgt == "B":
				var dk: String = _source_key(kind, aid, hk)
				var dn: String = _source_label(kind, aid, hk, names_a)
				_accum_breakdown(dealt_map, dk, dn, d_amt)
			elif tgt == "A":
				var ik: String = _source_key(kind, aid, hk)
				var iname: String = _source_label(kind, aid, hk, names_b if side == "B" else names_a)
				_accum_breakdown(incoming_map, ik, iname, d_amt)

	var aut_a: Dictionary = Dictionary(autopsy.get("a", {}))
	var a_end: Dictionary = Dictionary(fight.get("a_end", {}))
	var ward_paid_v: float = float(aut_a.get("ward_paid", autopsy.get("ward_paid", a_end.get("ward_paid", 0.0))))
	var ward_drain_v: float = float(aut_a.get("ward_drain", autopsy.get("ward_drain", 0.0)))
	var ward_qi: float = float(autopsy.get("ward_qi_spent", maxf(ward_paid_v, ward_drain_v)))
	if ward_qi > 0.01:
		var ward_lbl: String = FightHudTelegraphs.tr_hud(loc_override, "ui.fight.ward", "Ward")
		_accum_breakdown(qi_map, "__ward__", ward_lbl, ward_qi)

	var ward_abs_total: float = (
		ward_abs_rows
		if ward_abs_rows > 0.01
		else float(aut_a.get("ward_qi_absorbed", autopsy.get("ward_qi_absorbed", 0.0)))
	)
	var body_abs_total: float = (
		body_abs_rows
		if body_abs_rows > 0.01
		else float(aut_a.get("body_sh_absorbed", autopsy.get("body_sh_absorbed", 0.0)))
	)
	var healed_total: float = maxf(
		healed_rows_a, float(a_end.get("healed", aut_a.get("healed", autopsy.get("healed", 0.0))))
	)
	var qi_restored_total: float = float(aut_a.get("qi_restored", autopsy.get("qi_restored", 0.0)))
	if ward_abs_total > 0.01:
		_accum_breakdown(
			sustain_map,
			"ward_absorbed",
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight.autopsy_ward_absorbed", "Ward Absorbed"),
			ward_abs_total
		)
	if body_abs_total > 0.01:
		_accum_breakdown(
			sustain_map,
			"body_absorbed",
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight.autopsy_body_absorbed", "Body Shield Absorbed"),
			body_abs_total
		)
	if healed_total > 0.01:
		_accum_breakdown(
			sustain_map,
			"healed",
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight.autopsy_healed", "Health Restored"),
			healed_total
		)
	if qi_restored_total > 0.01:
		_accum_breakdown(
			sustain_map,
			"qi_restored",
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight.autopsy_qi_restored", "Qi Restored"),
			qi_restored_total
		)

	var dealt_list: Array[Dictionary] = _finalize_breakdown(
		dealt_map, Array(autopsy.get("per_art_damage", []))
	)
	var incoming_list: Array[Dictionary] = _finalize_breakdown(
		incoming_map, Array(autopsy.get("per_art_incoming", []))
	)
	var qi_list: Array[Dictionary] = _finalize_breakdown(
		qi_map, Array(autopsy.get("per_art_qi", []))
	)
	var sustain_list: Array[Dictionary] = _finalize_breakdown(
		sustain_map, Array(autopsy.get("per_sustain", []))
	)
	return {
		"dealt": dealt_list,
		"incoming": incoming_list,
		"qi_spent": qi_list,
		"mitigation_sustain": sustain_list,
		"totals": {
			"dealt": _sum_rows(dealt_list),
			"incoming": _sum_rows(incoming_list),
			"qi_spent": _sum_rows(qi_list),
			"mitigation_sustain": _sum_rows(sustain_list),
		},
	}


## Collects sorted Missed-Cast Jump entries for [param side] from `art_miss_summary`, `autopsy_summary`,
## and raw `miss` rows: `[{art_id, art_name, first_t_ms, first_reason, total_count, by_reason}]`.
static func collect_missed_casts(fight: Dictionary, side: String = "A") -> Array[Dictionary]:
	var side_u: String = side.strip_edges().to_upper()
	var side_l: String = side_u.to_lower()
	var names: Dictionary = _art_name_map(Dictionary(fight.get(side_l, {})))
	var by_art: Dictionary = {}

	var autopsy: Dictionary = Dictionary(fight.get("autopsy_summary", fight.get("autopsy", {})))
	var raw_ams: Variant = fight.get("art_miss_summary", autopsy.get("art_miss_summary", {}))
	var side_ams: Dictionary = {}
	if raw_ams is Dictionary:
		var d_ams: Dictionary = raw_ams as Dictionary
		if d_ams.has(side_u) and d_ams[side_u] is Dictionary:
			side_ams = d_ams[side_u] as Dictionary
		elif d_ams.has(side_l) and d_ams[side_l] is Dictionary:
			side_ams = d_ams[side_l] as Dictionary

	for raw_aid in side_ams.keys():
		var aid: String = str(raw_aid)
		var ent_v: Variant = side_ams[raw_aid]
		if not (ent_v is Dictionary):
			continue
		var ent: Dictionary = ent_v as Dictionary
		var ft: int = int(ent.get("first_t_ms", ent.get("t_ms", -1)))
		if ft < 0:
			continue
		var br: Dictionary = Dictionary(ent.get("by_reason", {})).duplicate(true)
		var tot: int = 0
		for rk in br.keys():
			tot += int(br[rk])
		tot = maxi(tot, int(ent.get("count", 1)))
		var rsn: String = str(ent.get("first_reason", ent.get("reason", "")))
		if rsn == "" and not br.is_empty():
			rsn = str(br.keys()[0])
		var dom: Dictionary = _dominant_reason_info(br, rsn, maxi(1, tot))
		by_art[aid] = {
			"art_id": aid,
			"art_name": str(names.get(aid, FightLog.humanize_id(aid))),
			"first_t_ms": ft,
			"first_reason": rsn,
			"dominant_reason": str(dom["reason"]),
			"dominant_count": int(dom["count"]),
			"reason_count": int(dom["distinct"]),
			"total_count": maxi(1, tot),
			"by_reason": br,
		}

	if by_art.is_empty():
		var first_m: Dictionary = Dictionary(
			Dictionary(autopsy.get(side_l, {})).get("first_missed_art", autopsy.get("first_missed_art", {}))
		)
		var fm_aid: String = str(first_m.get("art_id", ""))
		var fm_t: int = int(first_m.get("t_ms", first_m.get("first_t_ms", -1)))
		if fm_aid != "" and fm_t >= 0:
			var fm_rsn: String = str(first_m.get("reason", first_m.get("first_reason", "")))
			var fm_cnt: int = maxi(1, int(first_m.get("count", 1)))
			var fm_br: Dictionary = {fm_rsn: fm_cnt} if fm_rsn != "" else {}
			var fm_dom: Dictionary = _dominant_reason_info(fm_br, fm_rsn, fm_cnt)
			by_art[fm_aid] = {
				"art_id": fm_aid,
				"art_name": str(first_m.get("art_name", names.get(fm_aid, FightLog.humanize_id(fm_aid)))),
				"first_t_ms": fm_t,
				"first_reason": fm_rsn,
				"dominant_reason": str(fm_dom["reason"]),
				"dominant_count": int(fm_dom["count"]),
				"reason_count": int(fm_dom["distinct"]),
				"total_count": fm_cnt,
				"by_reason": fm_br,
			}

	# Supplement with raw LK_MISS rows if any art wasn't already listed
	var from_rows: Dictionary = {}
	for raw_r in Array(fight.get("rows", [])):
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		if str(r.get("kind", "")).to_lower() != "miss" or str(r.get("side", "")).to_upper() != side_u:
			continue
		var aid_r: String = str(r.get("art", ""))
		if aid_r == "" or by_art.has(aid_r):
			continue
		var t_r: int = int(r.get("t_ms", 0))
		var rsn_r: String = str(r.get("hit_kind", "")).strip_edges().to_lower()
		var vals_r: Array = Array(r.get("values", []))
		var cnt_r: int = maxi(1, int(vals_r[0])) if not vals_r.is_empty() else 1
		if not from_rows.has(aid_r):
			from_rows[aid_r] = {
				"art_id": aid_r,
				"art_name": str(names.get(aid_r, FightLog.humanize_id(aid_r))),
				"first_t_ms": t_r,
				"first_reason": rsn_r,
				"by_reason": {rsn_r: cnt_r} if rsn_r != "" else {},
			}
		else:
			var cur_m: Dictionary = from_rows[aid_r] as Dictionary
			if t_r < int(cur_m["first_t_ms"]):
				cur_m["first_t_ms"] = t_r
				cur_m["first_reason"] = rsn_r
			if rsn_r != "":
				var cbr: Dictionary = cur_m["by_reason"] as Dictionary
				cbr[rsn_r] = maxi(int(cbr.get(rsn_r, 0)), cnt_r)
	for aid_fr in from_rows.keys():
		var ent_fr: Dictionary = from_rows[aid_fr] as Dictionary
		var br_fr: Dictionary = ent_fr["by_reason"] as Dictionary
		var tot_fr: int = 0
		for rk_fr in br_fr.keys():
			tot_fr += int(br_fr[rk_fr])
		tot_fr = maxi(1, tot_fr)
		var dom_fr: Dictionary = _dominant_reason_info(br_fr, str(ent_fr["first_reason"]), tot_fr)
		ent_fr["dominant_reason"] = str(dom_fr["reason"])
		ent_fr["dominant_count"] = int(dom_fr["count"])
		ent_fr["reason_count"] = int(dom_fr["distinct"])
		ent_fr["total_count"] = tot_fr
		by_art[aid_fr] = ent_fr

	var out: Array[Dictionary] = []
	for k in by_art.keys():
		out.append(by_art[k] as Dictionary)
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ta: int = int(a.get("first_t_ms", 0))
			var tb: int = int(b.get("first_t_ms", 0))
			return ta < tb if ta != tb else str(a.get("art_id", "")) < str(b.get("art_id", ""))
	)
	return out


static func _dominant_reason_info(by_reason: Dictionary, fallback_reason: String, fallback_total: int) -> Dictionary:
	var best_r: String = fallback_reason
	var best_c: int = -1
	var distinct: int = 0
	var keys: Array = by_reason.keys()
	keys.sort()
	for rk in keys:
		var r_str: String = str(rk).strip_edges()
		var c_val: int = int(by_reason[rk])
		if r_str == "" or c_val <= 0:
			continue
		distinct += 1
		if c_val > best_c or (c_val == best_c and r_str == fallback_reason):
			best_c = c_val
			best_r = r_str
	if best_c <= 0:
		best_c = maxi(1, fallback_total)
		distinct = maxi(distinct, 1 if best_r != "" else 0)
	return {"reason": best_r, "count": best_c, "distinct": distinct}


static func _art_name_map(side_info: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_a in Array(side_info.get("arts", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			var aid: String = str(ad.get("id", ""))
			if aid != "":
				var nm: String = str(ad.get("name", "")).strip_edges()
				out[aid] = nm if nm != "" else FightLog.humanize_id(aid)
	for raw_c in Array(side_info.get("companions", [])):
		if raw_c is Dictionary:
			var cd: Dictionary = raw_c as Dictionary
			var cid: String = str(cd.get("id", cd.get("comp_id", "")))
			if cid != "":
				var cnm: String = str(cd.get("name", "")).strip_edges()
				out[cid] = cnm if cnm != "" else FightLog.humanize_id(cid)
	return out


static func _art_pool_map(side_info: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_a in Array(side_info.get("arts", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			var aid: String = str(ad.get("id", ""))
			if aid != "":
				out[aid] = str(ad.get("pool", "qi"))
	return out


static func _source_key(kind: String, aid: String, hk: String) -> String:
	if kind == "hit":
		if aid != "":
			return aid
		return hk if hk != "" else "basic"
	return "%s:%s" % [kind, aid] if aid != "" else kind


static func _source_label(kind: String, aid: String, hk: String, names: Dictionary) -> String:
	if aid != "" and names.has(aid):
		return str(names[aid])
	if kind == "hit":
		if aid != "":
			return FightLog.humanize_id(aid)
		return FightLog.humanize_id(hk if hk != "" else "basic")
	return FightLog.humanize_id(aid if aid != "" else kind)


static func _accum_breakdown(bucket: Dictionary, key: String, label: String, amt: float) -> void:
	if bucket.has(key):
		var cur: Dictionary = bucket[key] as Dictionary
		cur["amount"] = float(cur["amount"]) + amt
		cur["count"] = int(cur["count"]) + 1
	else:
		bucket[key] = {"id": key, "name": label, "amount": amt, "count": 1}


static func _finalize_breakdown(bucket: Dictionary, explicit_rows: Array) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if not explicit_rows.is_empty():
		for raw_e in explicit_rows:
			if raw_e is Dictionary:
				var ed: Dictionary = raw_e as Dictionary
				var amt: float = float(ed.get("amount", ed.get("value", ed.get("damage", ed.get("qi", 0.0)))))
				if amt > 0.0:
					var eid: String = str(ed.get("id", ed.get("art_id", "")))
					items.append({
						"id": eid,
						"name": str(ed.get("name", FightLog.humanize_id(eid))),
						"amount": amt,
						"count": int(ed.get("count", 1)),
					})
	else:
		for k in bucket.keys():
			var d: Dictionary = bucket[k] as Dictionary
			if float(d.get("amount", 0.0)) > 0.0:
				items.append(d)
	items.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var aa: float = float(a.get("amount", 0.0))
			var bb: float = float(b.get("amount", 0.0))
			return aa > bb if not is_equal_approx(aa, bb) else str(a.get("id", "")) < str(b.get("id", ""))
	)
	var total: float = _sum_rows(items)
	for it in items:
		it["share"] = (float(it.get("amount", 0.0)) / total) if total > 0.0 else 0.0
	return items


static func _sum_rows(items: Array[Dictionary]) -> float:
	var s: float = 0.0
	for it in items:
		s += float(it.get("amount", 0.0))
	return s
