extends RefCounted
## Shared Cycle 12 gameplay guards for milestone diversity (`AC-NA-19`), sworn-sibling duel safety,
## shattered-sect `top6_exit` suppression, cataclysmic era scoring variety, and calm-preset ruin floors.
## Zero `session.rng` draws and zero cyclic preloads.

const _FALLOUT_MEM_KINDS := {
	"betrayal": true,
	"betrayed_by_ally": true,
}

const _REL_MEM_BY_KIND := {
	"disciple_guidance": "took_protege",
	"rival_clash": "duel_win",
	"kin_moment": "kin_fellowship",
	"sect_drama": "prestige_gain",
}

const _SHATTERED_SECT_STATUSES := {
	"fallen": true,
	"shattered": true,
	"dead": true,
	"destroyed": true,
}

const _REF_ID_KEYS: PackedStringArray = [
	"other_id",
	"target_id",
	"partner_id",
	"betrayer_id",
	"master_id",
]


## Returns `true` when [param mem_counts] already records the primary memory kind produced by
## milestone [param kind_id].
static func milestone_mem_already_seen(kind_id: String, mem_counts: Dictionary) -> bool:
	if mem_counts.is_empty():
		return false
	match kind_id:
		"seclusion_trial":
			return mem_counts.has("seclusion_insight")
		"alchemy_grand_concoction":
			return mem_counts.has("alchemy_mastery")
		"pilgrimage_holy_peak":
			return mem_counts.has("holy_pilgrimage")
		"forge_signature_art_or_relic":
			return mem_counts.has("forged_art") or mem_counts.has("forged_relic")
		"take_protege":
			return mem_counts.has("took_protege") or mem_counts.has("sought_protege")
		"usurp_elder_seat", "claim_sect_elder_seat":
			return mem_counts.has("usurped_elder")
		"found_branch_clan":
			return mem_counts.has("founded_clan")
		"ruin_pilgrimage":
			return mem_counts.has("ruin_pilgrimage")
		"avenge_fallen_kin":
			return mem_counts.has("duel_win") and mem_counts.has("duel_defeat")
	return false


## Zero-weights already-seen milestone kinds while a Special Cast NPC has `< 6` distinct memory
## kinds and at least one unseen eligible candidate exists; prioritizes non-seclusion/non-pilgrimage
## unseen kinds ahead of `seclusion_trial` and `pilgrimage_holy_peak` when eligible; also suppresses
## repeat `seclusion_trial` whenever `seclusion_insight` is already recorded and another kind remains.
static func is_seclusion_or_pilgrimage_ms(kind_id: String) -> bool:
	return kind_id == "seclusion_trial" or kind_id == "pilgrimage_holy_peak"


static func apply_strict_unseen_filter(
	kinds_cfg: Array,
	weights: PackedFloat64Array,
	seen_flags: PackedByteArray,
	mem_counts: Dictionary,
	has_unseen_eligible: bool
) -> Dictionary:
	var n_k: int = mini(kinds_cfg.size(), mini(weights.size(), seen_flags.size()))
	var has_unseen_non_sp: bool = false
	if has_unseen_eligible:
		for i in n_k:
			if weights[i] > 0.0 and seen_flags[i] == 0 and kinds_cfg[i] is Dictionary:
				var kid_u: String = str((kinds_cfg[i] as Dictionary).get("id", ""))
				if not is_seclusion_or_pilgrimage_ms(kid_u):
					has_unseen_non_sp = true
					break
	var has_non_seclusion: bool = false
	var drop_seclusion_repeat: bool = mem_counts.has("seclusion_insight")
	if drop_seclusion_repeat and not has_unseen_eligible:
		for i in n_k:
			if weights[i] > 0.0 and kinds_cfg[i] is Dictionary:
				if str((kinds_cfg[i] as Dictionary).get("id", "")) != "seclusion_trial":
					has_non_seclusion = true
					break
	var total_w: float = 0.0
	var last_valid_id: String = ""
	for i in n_k:
		if weights[i] <= 0.0 or not (kinds_cfg[i] is Dictionary):
			continue
		var kid: String = str((kinds_cfg[i] as Dictionary).get("id", ""))
		if has_unseen_eligible and (seen_flags[i] != 0 or (has_unseen_non_sp and is_seclusion_or_pilgrimage_ms(kid))):
			weights[i] = 0.0
			continue
		if not has_unseen_eligible and drop_seclusion_repeat and has_non_seclusion and kid == "seclusion_trial":
			weights[i] = 0.0
			continue
		total_w += weights[i]
		last_valid_id = kid
	return {"total_w": total_w, "last_valid_id": last_valid_id}


## Selects a fallback quiet-life milestone from [param q_pool], strictly preferring unseen non-seclusion/
## non-pilgrimage kinds first, then any unseen kind, then avoiding repeat `seclusion_trial`.
static func pick_diverse_milestone_fallback(
	q_pool: PackedStringArray,
	ms_counts: Dictionary,
	has_ms_counts: bool,
	mem_counts: Dictionary,
	is_sc_pick: bool,
	rng: RandomNumberGenerator
) -> String:
	var pool := PackedStringArray()
	if is_sc_pick and mem_counts.size() < 6:
		for qk in q_pool:
			if not is_seclusion_or_pilgrimage_ms(qk) and not milestone_mem_already_seen(qk, mem_counts):
				pool.append(qk)
		if pool.is_empty():
			for qk in q_pool:
				if not milestone_mem_already_seen(qk, mem_counts):
					pool.append(qk)
		if pool.is_empty() and mem_counts.has("seclusion_insight"):
			for qk in q_pool:
				if qk != "seclusion_trial":
					pool.append(qk)
	if pool.is_empty():
		pool = q_pool
	var min_c: int = 999999
	for qk in pool:
		var qc: int = int(ms_counts.get(qk, 0)) if has_ms_counts else 0
		if qc < min_c:
			min_c = qc
	var cands: Array[String] = []
	for qk in pool:
		var qc: int = int(ms_counts.get(qk, 0)) if has_ms_counts else 0
		if qc == min_c:
			cands.append(qk)
	if cands.is_empty():
		return "pilgrimage_holy_peak" if (is_sc_pick and mem_counts.size() < 6 and mem_counts.has("seclusion_insight")) else "seclusion_trial"
	var q_idx: int = clampi(int(floorf(rng.randf() * float(cands.size()))), 0, cands.size() - 1)
	return cands[q_idx]


## Caps `seclusion_insight` repeats to `1` while a Special Cast NPC has `< 6` distinct memory kinds.
static func resolve_seclusion_mem_kind(is_sc: bool, mem_counts: Dictionary) -> Array:
	if is_sc and mem_counts.size() < 6 and mem_counts.has("seclusion_insight"):
		if not mem_counts.has("tribulation_scar"):
			return ["tribulation_scar", "scarred"]
		return ["prestige_gain", "prestige_gain"]
	return ["seclusion_insight", "seclusion_insight"]


## Counts distinct non-empty memory `kind` strings recorded on [param p].
static func distinct_mem_kinds_count(p: Dictionary) -> int:
	var mems_v: Variant = p.get("memories", null)
	if not (mems_v is Array):
		return 0
	var seen: Dictionary = {}
	for raw_m in mems_v as Array:
		if raw_m is Dictionary:
			var mk: String = str((raw_m as Dictionary).get("kind", "")).strip_edges().to_lower()
			if mk != "":
				seen[mk] = true
	return seen.size()


## Returns `true` when Special Cast NPC [param p] still holds fewer than 6 distinct memory kinds.
static func is_cast_low_diversity(p: Dictionary, is_sc: bool) -> bool:
	return is_sc and distinct_mem_kinds_count(p) < 6


## Exact `0.65x` integer launch-wait interval while a Special Cast NPC has `< 6` distinct memory kinds.
static func effective_ms_lull_start(p: Dictionary, base_lull_start: int, is_sc: bool) -> int:
	if is_sc and distinct_mem_kinds_count(p) < 6:
		return maxi(4, int((base_lull_start * 13) / 20))
	return base_lull_start


## Deterministic wake-up season matching C++17 `wc_milestone_next_wait_season` bit-for-bit.
static func milestone_next_wait_season_for(
	anchor: int, eff_lull_start: int, season_abs: int, is_sc: bool, quiet_sc: int, low_div: bool
) -> int:
	var eff_wait: int = maxi(4, int((eff_lull_start * 13) / 20)) if (is_sc and low_div) else eff_lull_start
	var next_w: int = anchor + eff_wait
	if is_sc:
		var t56: int = 36 if low_div else 56
		var t72: int = 46 if low_div else 72
		var lull_min: int = 5 if low_div else 8
		var reach56: int = season_abs + maxi(0, t56 - quiet_sc)
		var w_alt56: int = maxi(anchor + lull_min, reach56)
		var w_alt72: int = season_abs + maxi(0, t72 - quiet_sc)
		var w_alt: int = mini(w_alt56, w_alt72)
		if w_alt < next_w:
			next_w = w_alt
	return next_w


## Deterministic quiet-life cast trigger probability matching C++17 `wc_cast_quiet_trigger_prob`.
static func cast_quiet_trigger_prob_for(
	base_p_trig: float, quiet_s: int, lull_s: int, low_div: bool
) -> float:
	var t72: int = 46 if low_div else 72
	var t56: int = 36 if low_div else 56
	var lull_min: int = 5 if low_div else 8
	if quiet_s >= t72:
		return 1.0
	var p: float = base_p_trig
	if quiet_s >= t56 and lull_s >= lull_min and p < 0.50:
		p = 0.50
	if low_div and lull_s >= 10 and p < 0.06:
		p = 0.06
	return clampf(p, 0.0, 0.95)


## Selects relational lull beat kind (`disciple_guidance`, `rival_clash`, `kin_moment`, `sect_drama`),
## prioritizing unseen memory kinds first while a Special Cast NPC has `< 6` distinct memory kinds.
static func pick_rel_lull_kind(
	p: Dictionary, has_discs: bool, has_rivals: bool, has_kin: bool, has_sect_peers: bool
) -> String:
	var mems_v: Variant = p.get("memories", null)
	var seen: Dictionary = {}
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if raw_m is Dictionary:
				var mk: String = str((raw_m as Dictionary).get("kind", "")).strip_edges().to_lower()
				if mk != "":
					seen[mk] = true
	if seen.size() < 6:
		if has_discs and not seen.has(str(_REL_MEM_BY_KIND["disciple_guidance"])):
			return "disciple_guidance"
		if has_kin and not seen.has(str(_REL_MEM_BY_KIND["kin_moment"])):
			return "kin_moment"
		if has_rivals and not seen.has(str(_REL_MEM_BY_KIND["rival_clash"])):
			return "rival_clash"
		if has_sect_peers and not seen.has(str(_REL_MEM_BY_KIND["sect_drama"])):
			return "sect_drama"
	if has_discs:
		return "disciple_guidance"
	if has_rivals:
		return "rival_clash"
	if has_kin:
		return "kin_moment"
	if has_sect_peers:
		return "sect_drama"
	return ""


## Returns `true` when `w_tie_queue` holds a pending `pinned` `ket_nghia`, `dao_lu`, or `su_do` tie
## between [param a] and [param b] that has not yet been committed to `ties`.
static func is_pending_tie_pair(db: WorldDB, a: String, b: String) -> bool:
	if db == null or a == "" or b == "" or a == b:
		return false
	var q_v: Variant = db.peek_record("world", "w_tie_queue").get("items", null)
	if not (q_v is Array):
		return false
	for raw_q in q_v as Array:
		if not (raw_q is Dictionary):
			continue
		var qd: Dictionary = raw_q as Dictionary
		if str(qd.get("kind", "")) != "pinned":
			continue
		var qpk: String = str(qd.get("pk", ""))
		if qpk != "ket_nghia" and qpk != "dao_lu" and qpk != "su_do":
			continue
		var qa: String = str(qd.get("a", ""))
		var qb: String = str(qd.get("b", ""))
		if (qa == a and qb == b) or (qa == b and qb == a):
			return true
	return false


## Merges any pending `ket_nghia`, `dao_lu`, or `su_do` ties in `w_tie_queue` into [param blocked_by_m]
## so same-season `take_protege` launches never pick a sworn sibling, spouse, or master.
static func merge_pending_tie_queue_blocks(db: WorldDB, blocked_by_m: Dictionary) -> void:
	if db == null:
		return
	var q_v: Variant = db.peek_record("world", "w_tie_queue").get("items", null)
	if not (q_v is Array):
		return
	for raw_q in q_v as Array:
		if not (raw_q is Dictionary):
			continue
		var qd: Dictionary = raw_q as Dictionary
		var qpk: String = str(qd.get("pk", ""))
		var qk_s: String = str(qd.get("kind", ""))
		var qa: String = ""
		var qb: String = ""
		if qk_s == "pinned" and (qpk == "ket_nghia" or qpk == "dao_lu" or qpk == "su_do"):
			qa = str(qd.get("a", "")).strip_edges()
			qb = str(qd.get("b", "")).strip_edges()
		elif qk_s == "betrayal":
			qa = str(qd.get("betrayer", "")).strip_edges()
			qb = str(qd.get("betrayed", "")).strip_edges()
		else:
			continue
		if qa == "" or qb == "" or qa == qb:
			continue
		var ba_v: Variant = blocked_by_m.get(qa, null)
		if ba_v is Dictionary:
			(ba_v as Dictionary)[qb] = true
		else:
			blocked_by_m[qa] = {qb: true}
		var bb_v: Variant = blocked_by_m.get(qb, null)
		if bb_v is Dictionary:
			(bb_v as Dictionary)[qa] = true
		else:
			blocked_by_m[qb] = {qa: true}


## Returns `true` when [param rec] holds a betrayal/feud/rival-clash memory referencing [param other_id].
static func has_fallout_memory_with(rec: Dictionary, other_id: String) -> bool:
	if rec.is_empty() or other_id == "":
		return false
	var mems_v: Variant = rec.get("memories", null)
	if not (mems_v is Array):
		return false
	for raw_m in mems_v as Array:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var mk: String = str(m.get("kind", "")).strip_edges().to_lower()
		if not _FALLOUT_MEM_KINDS.has(mk):
			continue
		var mp_v: Variant = m.get("params", null)
		if not (mp_v is Dictionary):
			continue
		var mp: Dictionary = mp_v as Dictionary
		var matched_id: bool = false
		for k in _REF_ID_KEYS:
			var rv: String = str(mp.get(k, "")).strip_edges()
			if rv != "":
				matched_id = true
				if rv == other_id:
					return true
		if not matched_id and str(mp.get("other", "")).strip_edges() == other_id:
			return true
	return false


## Returns `true` when `w_tie_queue` (or [param tie_queue_box]) holds a pending `pinned` tie of
## [param want_pk] between [param a] and [param b] that has not yet been committed to `ties`.
static func is_pending_tie_pair_kind(
	db: WorldDB, a: String, b: String, want_pk: String, tie_queue_box: Array = []
) -> bool:
	if a == "" or b == "" or a == b or want_pk == "":
		return false
	var q_v: Variant = (
		tie_queue_box[0]
		if (not tie_queue_box.is_empty() and tie_queue_box[0] is Array)
		else (db.peek_record("world", "w_tie_queue").get("items", null) if db != null else null)
	)
	if not (q_v is Array):
		return false
	for raw_q in q_v as Array:
		if not (raw_q is Dictionary):
			continue
		var qd: Dictionary = raw_q as Dictionary
		if str(qd.get("kind", "")) != "pinned" or str(qd.get("pk", "")) != want_pk:
			continue
		var qa: String = str(qd.get("a", ""))
		var qb: String = str(qd.get("b", ""))
		if (qa == a and qb == b) or (qa == b and qb == a):
			return true
	return false


static func _record_has_su_do_history_with(rec: Dictionary, other_id: String) -> bool:
	if rec.is_empty() or other_id == "":
		return false
	var psd_v: Variant = rec.get("past_su_do", null)
	if psd_v is Array:
		for x in psd_v as Array:
			if str(x).strip_edges() == other_id:
				return true
	var ll_v: Variant = rec.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if not (raw_e is Dictionary):
				continue
			var e: Dictionary = raw_e as Dictionary
			var ek: String = str(e.get("kind", "")).strip_edges().to_lower()
			var edet: String = str(e.get("detail", "")).strip_edges().to_lower()
			if (ek == "took_protege" or (ek == "milestone_climax" and edet == "took_protege")) and str(e.get("other_id", "")).strip_edges() == other_id:
				return true
	var mems_v: Variant = rec.get("memories", null)
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = raw_m as Dictionary
			if str(m.get("kind", "")).strip_edges().to_lower() != "took_protege":
				continue
			var mp_v: Variant = m.get("params", null)
			if not (mp_v is Dictionary):
				continue
			var mp: Dictionary = mp_v as Dictionary
			for k in _REF_ID_KEYS:
				if str(mp.get(k, "")).strip_edges() == other_id:
					return true
	return false


## Returns `true` when `(a, b)` are currently OR were previously bound as master and disciple
## (`su_do` pin, `master_id`, `past_su_do`, `took_protege` ledger/memory, or pending queue entry).
static func is_past_or_current_su_do(
	db: WorldDB, pa: Dictionary, pb: Dictionary, a: String, b: String, tie_queue_box: Array = []
) -> bool:
	if a == "" or b == "" or a == b:
		return false
	if str(pa.get("master_id", "")).strip_edges() == b or str(pb.get("master_id", "")).strip_edges() == a:
		return true
	if db != null:
		var t_rec: Dictionary = db.tie_between(a, b)
		if not t_rec.is_empty():
			var pin_v: Variant = t_rec.get("pin", null)
			if pin_v is Dictionary and (pin_v as Dictionary).has("su_do"):
				return true
		if is_pending_tie_pair_kind(db, a, b, "su_do", tie_queue_box):
			return true
	return _record_has_su_do_history_with(pa, b) or _record_has_su_do_history_with(pb, a)


## Records `past_ket_nghia` on both endpoints when a `ket_nghia` pin ends so sworn siblings can
## never later become spouses (`dao_lu`) or master/disciple (`su_do`).
static func on_ket_nghia_ended(db: WorldDB, aid: String, bid: String) -> void:
	if db == null or aid == "" or bid == "" or aid == bid:
		return
	for pair in [[aid, bid], [bid, aid]]:
		var who_id: String = str(pair[0])
		var other_id: String = str(pair[1])
		var rec: Dictionary = db.get_record("people", who_id)
		if rec.is_empty() or bool(rec.get("is_beast", false)):
			continue
		var pk_v: Variant = rec.get("past_ket_nghia", null)
		var pk: Array = (pk_v as Array).duplicate(false) if pk_v is Array else []
		if not pk.has(other_id):
			pk.append(other_id)
			rec["past_ket_nghia"] = pk
			db.put("people", rec)


static func _record_has_ket_nghia_history_with(rec: Dictionary, other_id: String) -> bool:
	if rec.is_empty() or other_id == "":
		return false
	var pk_v: Variant = rec.get("past_ket_nghia", null)
	if pk_v is Array:
		for x in pk_v as Array:
			if str(x).strip_edges() == other_id:
				return true
	var ll_v: Variant = rec.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary:
				var e: Dictionary = raw_e as Dictionary
				if str(e.get("kind", "")).strip_edges().to_lower() == "sworn_bond" and str(e.get("other_id", "")).strip_edges() == other_id:
					return true
	var mems_v: Variant = rec.get("memories", null)
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = raw_m as Dictionary
			if str(m.get("kind", "")).strip_edges().to_lower() != "dao_lu_bond":
				continue
			var mp_v: Variant = m.get("params", null)
			if not (mp_v is Dictionary):
				continue
			var mp: Dictionary = mp_v as Dictionary
			if str(mp.get("tie_kind", "")).strip_edges().to_lower() != "ket_nghia":
				continue
			for k in _REF_ID_KEYS:
				if str(mp.get(k, "")).strip_edges() == other_id:
					return true
	return false


## Returns `true` when `(a, b)` are currently OR were previously sworn siblings (`ket_nghia`).
static func is_past_or_current_ket_nghia(
	db: WorldDB, pa: Dictionary, pb: Dictionary, a: String, b: String, tie_queue_box: Array = []
) -> bool:
	if a == "" or b == "" or a == b:
		return false
	if db != null:
		var t_rec: Dictionary = db.tie_between(a, b)
		if not t_rec.is_empty():
			var pin_v: Variant = t_rec.get("pin", null)
			if pin_v is Dictionary and (pin_v as Dictionary).has("ket_nghia"):
				return true
		if is_pending_tie_pair_kind(db, a, b, "ket_nghia", tie_queue_box):
			return true
	return _record_has_ket_nghia_history_with(pa, b) or _record_has_ket_nghia_history_with(pb, a)


## Records `past_su_do` on both endpoints when a `su_do` pin ends and clears stale `master_id` on
## non-death endings so `Ties.migrate()` never resurrects a severed master-disciple bond.
static func on_su_do_ended(db: WorldDB, aid: String, bid: String, reason: String) -> void:
	if db == null or aid == "" or bid == "" or aid == bid:
		return
	var is_death: bool = reason in ["partner_died", "target_died", "holder_died", "slain", "avenged", "died", "natural_death"]
	for pair in [[aid, bid], [bid, aid]]:
		var who_id: String = str(pair[0])
		var other_id: String = str(pair[1])
		var rec: Dictionary = db.get_record("people", who_id)
		if rec.is_empty() or bool(rec.get("is_beast", false)):
			continue
		var ps_v: Variant = rec.get("past_su_do", null)
		var ps: Array = (ps_v as Array).duplicate(false) if ps_v is Array else []
		var dirty: bool = false
		if not ps.has(other_id):
			ps.append(other_id)
			rec["past_su_do"] = ps
			dirty = true
		if not is_death and str(rec.get("master_id", "")).strip_edges() == other_id:
			rec["master_id"] = ""
			dirty = true
		if dirty:
			db.put("people", rec)


## Queues `{"kind": "betrayal", ...}` for every `coloc_betrayal` (`outcome == "betrayal"`) event
## touching a pinned `dao_lu`, `ket_nghia`, `su_do`, or active `spouse_id` pair so S8b severs it.
static func enqueue_coloc_betrayal_ties(
	db: WorldDB, events_tbl: Dictionary, eids: Array, tie_queue_box: Array = []
) -> void:
	if db == null or eids.is_empty():
		return
	for raw_eid in eids:
		var ev_v: Variant = events_tbl.get(raw_eid, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var data_v: Variant = ev.get("data", null)
		if not (data_v is Dictionary):
			continue
		var data: Dictionary = data_v as Dictionary
		var prose_v: Variant = data.get("prose", null)
		if not (prose_v is Dictionary):
			continue
		var prose: Dictionary = prose_v as Dictionary
		if str(prose.get("comp_id", "")) != "coloc_betrayal":
			continue
		var slots_v: Variant = prose.get("slots", null)
		if not (slots_v is Dictionary) or str((slots_v as Dictionary).get("outcome", "")) != "betrayal":
			continue
		var pid_a: String = str(data.get("a", "")).strip_edges()
		var pid_b: String = str(data.get("b", "")).strip_edges()
		if pid_a == "" or pid_b == "" or pid_a == pid_b:
			continue
		var t_rec: Dictionary = db.tie_between(pid_a, pid_b)
		var pin_v: Variant = t_rec.get("pin", null) if not t_rec.is_empty() else null
		var has_pin: bool = pin_v is Dictionary and (
			(pin_v as Dictionary).has("dao_lu")
			or (pin_v as Dictionary).has("ket_nghia")
			or (pin_v as Dictionary).has("su_do")
		)
		var pa: Dictionary = db.peek_record("people", pid_a)
		var pb: Dictionary = db.peek_record("people", pid_b)
		var has_sp: bool = (
			str(pa.get("spouse_id", "")).strip_edges() == pid_b
			or str(pb.get("spouse_id", "")).strip_edges() == pid_a
		)
		if not has_pin and not has_sp:
			continue
		if has_sp:
			for sp_pair in [[pa, pid_b], [pb, pid_a]]:
				var sp_rec: Dictionary = sp_pair[0] as Dictionary
				var sp_oid: String = str(sp_pair[1])
				if str(sp_rec.get("spouse_id", "")).strip_edges() == sp_oid:
					sp_rec["spouse_id"] = ""
					if str(sp_rec.get("marital_status", "")).strip_edges().to_lower() == "married":
						sp_rec["marital_status"] = "single"
					var ps_v: Variant = sp_rec.get("past_spouses", null)
					var ps_a: Array = (ps_v as Array).duplicate(false) if ps_v is Array else []
					if not ps_a.has(sp_oid):
						ps_a.append(sp_oid)
						sp_rec["past_spouses"] = ps_a
		enqueue_spouse_betrayal_tie(db, pid_a, pid_b, str(raw_eid), tie_queue_box)


## Queues a S8b `betrayal` entry (idempotent per `(betrayer, betrayed, event)`) into [param tie_queue_box]
## or `w_tie_queue` directly when zero cycle-safe `TieTick` preload is desired.
static func enqueue_spouse_betrayal_tie(
	db: WorldDB, betrayer_id: String, betrayed_id: String, event_id: String, tie_queue_box: Array = []
) -> void:
	if db == null or betrayer_id == "" or betrayed_id == "" or betrayer_id == betrayed_id:
		return
	var q_arr: Array
	if not tie_queue_box.is_empty() and tie_queue_box[0] is Array:
		q_arr = tie_queue_box[0] as Array
	else:
		var q_rec: Dictionary = db.get_record("world", "w_tie_queue")
		if q_rec.is_empty():
			q_rec = {"id": "w_tie_queue", "items": []}
			db.add("world", q_rec)
		q_arr = q_rec["items"] as Array
		if not tie_queue_box.is_empty():
			tie_queue_box[0] = q_arr
	for raw_it in q_arr:
		if raw_it is Dictionary:
			var it: Dictionary = raw_it as Dictionary
			if str(it.get("kind", "")) == "betrayal" and (
				(str(it.get("betrayer", "")) == betrayer_id and str(it.get("betrayed", "")) == betrayed_id)
				or (str(it.get("betrayer", "")) == betrayed_id and str(it.get("betrayed", "")) == betrayer_id)
			):
				return
	q_arr.append({
		"kind": "betrayal",
		"betrayer": betrayer_id,
		"betrayed": betrayed_id,
		"cause": {"kind": "betrayal", "event": event_id, "betrayer": betrayer_id, "betrayed": betrayed_id},
	})


## Returns `true` when [param rec] lists [param other_id] in `past_su_do`.
static func has_past_su_do_with(rec: Dictionary, other_id: String) -> bool:
	if rec.is_empty() or other_id == "":
		return false
	var psd_v: Variant = rec.get("past_su_do", null)
	if psd_v is Array:
		for x in psd_v as Array:
			if str(x).strip_edges() == other_id:
				return true
	return false


## Merges `past_su_do`, `betrayal`/`betrayed_by_ally` memory refs, `took_protege` memory/ledger refs,
## and active `feud` ties for [param master_id] into [param out] so `take_protege` never re-takes a
## former master/disciple or fallout/feud partner.
static func merge_master_protege_history_blocks(
	db: WorldDB, master_id: String, master: Dictionary, out: Dictionary
) -> void:
	var psd_v: Variant = master.get("past_su_do", null)
	if psd_v is Array:
		for raw_ps in psd_v as Array:
			var ps_s: String = str(raw_ps).strip_edges()
			if ps_s != "": out[ps_s] = true
	var mems_v: Variant = master.get("memories", null)
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if not (raw_m is Dictionary): continue
			var m: Dictionary = raw_m as Dictionary
			var mk: String = str(m.get("kind", "")).strip_edges().to_lower()
			if not _FALLOUT_MEM_KINDS.has(mk) and mk != "took_protege": continue
			var mp_v: Variant = m.get("params", null)
			if not (mp_v is Dictionary): continue
			var mp: Dictionary = mp_v as Dictionary
			var matched_id: bool = false
			for k in _REF_ID_KEYS:
				var rv: String = str(mp.get(k, "")).strip_edges()
				if rv != "":
					matched_id = true; out[rv] = true
			if not matched_id and _FALLOUT_MEM_KINDS.has(mk):
				var ov: String = str(mp.get("other", "")).strip_edges()
				if ov != "": out[ov] = true
	var ll_v: Variant = master.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if not (raw_e is Dictionary): continue
			var e: Dictionary = raw_e as Dictionary
			var ek: String = str(e.get("kind", "")).strip_edges().to_lower()
			var edet: String = str(e.get("detail", "")).strip_edges().to_lower()
			if ek == "took_protege" or (ek == "milestone_climax" and edet == "took_protege"):
				var oid: String = str(e.get("other_id", "")).strip_edges()
				if oid != "": out[oid] = true
	if db != null and master_id != "":
		var ties_tbl: Dictionary = db.table_view("ties")
		if db.is_tie_index_ready():
			var bkt_v: Variant = db.tie_index_view().get(master_id, null)
			if bkt_v is Dictionary and not (bkt_v as Dictionary).is_empty():
				for rid in bkt_v as Dictionary:
					var r: Variant = ties_tbl.get(rid, null)
					if r is Dictionary:
						var rd: Dictionary = r as Dictionary
						var pin_v: Variant = rd.get("pin", null)
						var feud_v: Variant = rd.get("feud", null)
						var is_blk: bool = (pin_v is Dictionary and ((pin_v as Dictionary).has("dao_lu") or (pin_v as Dictionary).has("ket_nghia") or (pin_v as Dictionary).has("su_do"))) or (feud_v is Dictionary and not (feud_v as Dictionary).is_empty())
						if is_blk:
							var ta: String = str(rd.get("a", ""))
							var other_id: String = str(rd.get("b", "")) if ta == master_id else ta
							if other_id != "": out[other_id] = true
		else:
			for r in db.ties_of(master_id):
				if r is Dictionary:
					var rd: Dictionary = r as Dictionary
					var pin_v: Variant = rd.get("pin", null)
					var feud_v: Variant = rd.get("feud", null)
					var is_blk: bool = (pin_v is Dictionary and ((pin_v as Dictionary).has("dao_lu") or (pin_v as Dictionary).has("ket_nghia") or (pin_v as Dictionary).has("su_do"))) or (feud_v is Dictionary and not (feud_v as Dictionary).is_empty())
					if is_blk:
						var ta: String = str(rd.get("a", ""))
						var other_id: String = str(rd.get("b", "")) if ta == master_id else ta
						if other_id != "": out[other_id] = true


## Returns `true` when candidate [param cand] holds one-sided `past_su_do` or fallout memory with [param master_id].
static func is_protege_candidate_blocked_by_self(cand: Dictionary, master_id: String) -> bool:
	return has_past_su_do_with(cand, master_id) or has_fallout_memory_with(cand, master_id)


## Returns `true` when `(master_id, cand_id)` are blocked from forming `su_do` due to fallout, feud, or past `su_do`.
static func has_su_do_fallout_or_feud_block(
	db: WorldDB, master: Dictionary, cand: Dictionary, master_id: String, cand_id: String
) -> bool:
	if is_past_or_current_su_do(db, master, cand, master_id, cand_id):
		return true
	if has_fallout_memory_with(master, cand_id) or has_fallout_memory_with(cand, master_id):
		return true
	if db != null:
		var t_rec: Dictionary = db.tie_between(master_id, cand_id)
		if not t_rec.is_empty():
			var feud_v: Variant = t_rec.get("feud", null)
			if feud_v is Dictionary and not (feud_v as Dictionary).is_empty():
				return true
	return false


## Returns `true` when `(pid_a, pid_b)` are active or pending sworn siblings (`ket_nghia`) with no
## active `feud` record, preventing sworn-sibling lethal kills lacking a severed-oath fallout.
static func is_protected_sworn_sibling_pair(
	db: WorldDB, _pa: Dictionary, _pb: Dictionary, pid_a: String, pid_b: String, tie_queue_box: Array = []
) -> bool:
	if pid_a == "" or pid_b == "" or pid_a == pid_b:
		return false
	if is_pending_tie_pair_kind(db, pid_a, pid_b, "ket_nghia", tie_queue_box):
		return true
	if db == null:
		return false
	var t_rec: Dictionary = db.tie_between(pid_a, pid_b)
	if t_rec.is_empty():
		return false
	var pin_v: Variant = t_rec.get("pin", null)
	if not (pin_v is Dictionary) or not (pin_v as Dictionary).has("ket_nghia"):
		return false
	var feud_v: Variant = t_rec.get("feud", null)
	if feud_v is Dictionary and not (feud_v as Dictionary).is_empty():
		return false
	return true


## Returns `true` when `(pid_a, pid_b)` are active or pending sworn siblings (`ket_nghia`) or
## master-disciple pairs (`su_do` / `master_id`) with no active `feud` and no prior falling-out
## memory (`betrayal` / `betrayed_by_ally`) referencing each other.
static func is_protected_bond_pair_for_kill(
	db: WorldDB, pa: Dictionary, pb: Dictionary, pid_a: String, pid_b: String, tie_queue_box: Array = []
) -> bool:
	if pid_a == "" or pid_b == "" or pid_a == pid_b:
		return false
	if has_fallout_memory_with(pa, pid_b) or has_fallout_memory_with(pb, pid_a):
		return false
	if db != null:
		var t_rec: Dictionary = db.tie_between(pid_a, pid_b)
		if not t_rec.is_empty():
			var pin_v: Variant = t_rec.get("pin", null)
			if pin_v is Dictionary:
				var pin_d: Dictionary = pin_v as Dictionary
				if bool(pin_d.get("ket_nghia", false)) or str(pin_d.get("su_do", "")).strip_edges() != "":
					return true
	if str(pa.get("master_id", "")).strip_edges() == pid_b or str(pb.get("master_id", "")).strip_edges() == pid_a:
		return true
	if is_pending_tie_pair_kind(db, pid_a, pid_b, "ket_nghia", tie_queue_box):
		return true
	return is_pending_tie_pair_kind(db, pid_a, pid_b, "su_do", tie_queue_box)


## Returns `true` when [param psid] is missing, shattered, fallen, dead, or inactive in [param sects_tbl].
static func is_sect_shattered_or_fallen(sects_tbl: Dictionary, psid: String) -> bool:
	if psid == "":
		return true
	var sv: Variant = sects_tbl.get(psid, null)
	if not (sv is Dictionary):
		return true
	var sd: Dictionary = sv as Dictionary
	var st: String = str(sd.get("status", "active")).strip_edges().to_lower()
	if st != "active" or _SHATTERED_SECT_STATUSES.has(st):
		return true
	if str(sd.get("state", "")).strip_edges().to_lower() == "fallen":
		return true
	if bool(sd.get("shattered", false)):
		return true
	return false


## Applies preset-scoped seed variance across thematic Era #2+ candidates (`peaceful_dao` and
## `cataclysmic_chaos`) so seeds diverge cleanly while staying strictly thematic.
static func apply_preset_era_variance(
	raw_idx: Dictionary,
	is_peaceful_st: bool,
	is_cataclysmic_st: bool,
	world_seed: String,
	epoch_p: int,
	cur_era_in: String,
	exiting_compact: bool
) -> void:
	if world_seed == "":
		return
	var preset_pool: Array = (
		["golden_trade", "immortal_ascendance", "waning_qi"]
		if is_peaceful_st
		else (["demon_tide", "warring_sects", "waning_qi", "immortal_ascendance"] if is_cataclysmic_st else [])
	)
	if preset_pool.is_empty():
		return
	var h_key: String = "era_preset_pri:%s:%d:%s" % [world_seed, epoch_p, cur_era_in]
	var p_pick: String = str(preset_pool[int(RngUtils.stable_hash(h_key) % preset_pool.size())])
	var p_boost: float = (
		(0.58 if exiting_compact else 0.52)
		if is_cataclysmic_st
		else (0.42 if exiting_compact else 0.38)
	)
	raw_idx[p_pick] = clampf(float(raw_idx[p_pick]) + p_boost, 0.0, 2.25)
	var jit_span: float = 0.40 if is_cataclysmic_st else 0.24
	for cand_p in preset_pool:
		var cj_key: String = "era_preset_jit:%s:%d:%s:%s" % [world_seed, epoch_p, cur_era_in, str(cand_p)]
		var cj: int = int(RngUtils.stable_hash(cj_key) % 1000)
		raw_idx[cand_p] = clampf(float(raw_idx[cand_p]) + (float(cj) / 999.0 - 0.5) * jit_span, 0.0, 2.25)


## Returns `world:w_world_ledgers.ruins.size()` without allocating or mutating records.
static func current_ruin_count(db: WorldDB) -> int:
	if db == null:
		return 0
	var wl: Dictionary = db.peek_record("world", "w_world_ledgers")
	var ruins_v: Variant = wl.get("ruins", null) if not wl.is_empty() else null
	return (ruins_v as Array).size() if ruins_v is Array else 0


## Returns adjusted `Vector2i(casualty_thr, high_realm_thr)` for mega-battle ruin stamping.
## Nudges calm presets (`war_mult <= 0.70`) strictly while `total_ruins < 2` so seeds like
## `peaceful_dao-seed23` record `>= 2` landmarks without inflating calm ruin counts past `standard`.
static func calm_ruin_thresholds(
	db: WorldDB,
	base_cas_thr: int,
	base_hi_thr: int,
	seed_s: String,
	war_id: String,
	st_war_mb: float
) -> Vector2i:
	if st_war_mb > 0.70:
		return Vector2i(base_cas_thr, base_hi_thr)
	if current_ruin_count(db) < 2:
		return Vector2i(clampi(base_cas_thr - 18, 6, 12), 1)
	var calm_mb_j: int = int(RngUtils.stable_hash("calm_mb_thr:%s:%s" % [seed_s, war_id]) % 15) - 10
	return Vector2i(clampi(base_cas_thr + calm_mb_j, 15, 28), base_hi_thr)


## Captures a natural Soul Formation (`realm_index >= 4`) passing as an `ht_fall` ancestral site
## strictly on calm presets (`war_mult <= 0.75`) while total ruins are below `2`.
static func maybe_record_calm_ht_passing(
	db: WorldDB,
	ev: Dictionary,
	ppl_tbl: Dictionary,
	ht_fallen_ids: Dictionary,
	ht_fallen_places: Dictionary,
	is_calm_preset: bool,
	ruins_below_floor: bool
) -> void:
	if not is_calm_preset or not ruins_below_floor:
		return
	var ppl_arr_v: Variant = ev.get("people", null)
	if not (ppl_arr_v is Array):
		return
	var edata_v: Variant = ev.get("data", null)
	var edata: Dictionary = edata_v as Dictionary if edata_v is Dictionary else {}
	for raw_pid in ppl_arr_v as Array:
		var spid: String = raw_pid as String if raw_pid is String else str(raw_pid)
		var pv: Variant = ppl_tbl.get(spid, null)
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		if pd.get("alive") != true and pd.get("is_beast") != true and int(pd.get("realm_index", 0)) >= 4:
			ht_fallen_ids[spid] = true
			var pl_d: String = str(edata.get("place", pd.get("location_id", ""))).strip_edges()
			if pl_d == "":
				var ev_pls_v: Variant = ev.get("places", null)
				if ev_pls_v is Array and not (ev_pls_v as Array).is_empty():
					pl_d = str((ev_pls_v as Array)[0]).strip_edges()
			ht_fallen_places[spid] = pl_d
			return
