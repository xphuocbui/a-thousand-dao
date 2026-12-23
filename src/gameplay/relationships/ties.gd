class_name Ties
extends RefCounted
## NPC Relationships (design/gdd/npc-relationships.md, #46): the lasting ties between people, one record per pair in
## the World DB's "ties" table, indexed from both people (rule 1). Opinion stays computed (NPC Traits F3); this class
## stores only the named ties that formed and gives F3 its tie term (Formula A). Reading never writes (rule 3).
##
## A record (JSON-safe): {id, a, b (a < b),
##   pin: {kin: true, ket_nghia: true, dao_lu: true, companion: true, su_do: "<master id>"},
##   feud: {"<holder id>": {inherited, generation, cause}}                 (pinned, per direction),
##   soft: {kind: friend|rival, s, set, cause} or {kind: enmity, dir: {"<holder id>": {s, set, cause}}},
##   debt: {debtor, s, set, cause},
##   favour: "<caller id>" (favour_owed caller -> sibling, rule 15a) or "",
##   outside_cap: "<person id>" (mourner enmity held toward that person, rule 7) or ""}
## Strengths are hundredths (0-10,000), set seasons are absolute seasons (year x 4 + season), Formula B fades them lazily.
##
## Usage:
## [codeblock]
## Ties.set_master(gd, db, disciple_id, master_id, season_now)
## var r := Ties.write_soft(gd, db, "p1", "p2", "friend", 20, season_now)   # {ok, reason, evicted}
## var v: float = Ties.tie_value(gd, db, "p1", "p2", season_now)            # Formula A, p1 -> p2
## [/codeblock]

const FILE := "npc_relationships"
const TABLE := "ties"
const PINNED := ["kin", "su_do", "ket_nghia", "dao_lu", "companion"]
const SOFT := ["friend", "rival", "enmity"]
## Shared Dao Companion invariant constants (kept local to avoid cyclic class_name dependency with InteractionRules).
const DAO_LU_MIN_AGE := 18.0
const DAO_LU_VOW_BLOCKS := ["vowed", "vowed_widow", "solitary"]
const DAO_LU_CELIBATE_ELDER_RANKS := ["tong_chu", "truong_lao", "thai_thuong", "pho_tong", "pho_tong_chu", "retired_head", "khach_khanh"]
const _NOTABLE_RANKS := TiesFast.NOTABLE_RANKS
const _AgencyGuards := preload("res://src/gameplay/world/npc_agency_guards.gd")
## Rule 1b's table: the news kind of each end reason ("" for none).
const NEWS := {
	"avenged": "feud_end_avenged",
	"slain": "feud_end_slain",
	"target_died": "feud_end_natural",
	"holder_died": "feud_end_holder_died",
	"partner_died": "",
	"faded": "",
	"replaced": "",
	"cancelled": "",
	"evicted": "",
	"betrayed": "betrayal",
	"repaid": "debt_repaid",
	"parted": "parted"
}


## The data file's values (WeakRef-cached when [param gd] is frozen; live read when unfrozen).
static func cfg(gd: GameData) -> Dictionary:
	return TiesFast.cfg(gd)


## Whether the store is in use (the data file is loaded).
static func enabled(gd: GameData) -> bool:
	return gd.registry.has_file(FILE)


## The data load's checks (Formula B, rule 5): every fade rate above 0, each class's soft_reserve at most its cap.
## Returns the problems found ([] when the data is good).
static func validate(d: Dictionary) -> Array:
	var errs: Array = []
	for k in ["friend", "rival", "enmity", "debt"]:
		if int(d.get("rate", {}).get(k, 0)) <= 0:
			errs.append("rate.%s must be above 0 (a part at 0 never vacates its slot)" % k)
	var res: Dictionary = d.get("soft_reserve", {})
	for cls in ["ordinary", "notable"]:
		if int(res.get(cls, 0)) > int(d.get("cap_" + cls, 0)):
			errs.append("soft_reserve.%s is above cap_%s" % [cls, cls])
	return errs


## The world's current absolute season (year x 4 + season) for fades, as the tick last wrote it (0 with none).
static func now(db: WorldDB) -> int:
	return int(db.get_record("world", "w_clock").get("season", 0))


## Sets the world's current absolute season (the Living World Tick each season, World Generation at the start).
static func set_now(db: WorldDB, season: int) -> void:
	var rec: Dictionary = db.get_record("world", "w_clock")
	if rec.is_empty():
		db.add("world", {"id": "w_clock", "season": season})
	else:
		rec["season"] = season


## Formula B: a part's current strength in hundredths at [param season] (clamped at 0; a set season in the future
## reads as stored).
static func s_now(c: Dictionary, rate_key: String, part: Dictionary, season: int) -> int:
	return TiesFast.s_now(c, rate_key, part, season)


## The current strength (hundredths) of the soft kind held by [param holder] on [param rec] (enmity per direction;
## friend and rival shared), 0 when absent or faded.
static func soft_s(c: Dictionary, rec: Dictionary, holder: String, season: int) -> int:
	return TiesFast.soft_s(c, rec, holder, season)


## Rule 1's record-level strength of the soft kind: the larger direction (hundredths).
static func soft_level(c: Dictionary, rec: Dictionary, season: int) -> int:
	return TiesFast.soft_level(c, rec, season)


## The current debt strength (hundredths), 0 when absent or faded.
static func debt_s(c: Dictionary, rec: Dictionary, season: int) -> int:
	return TiesFast.debt_s(c, rec, season)


## Whether [param rec] counts as pinned for caps and eviction (a pinned kind, a blood feud, or a favour owed, rule 7).
static func is_pinned(rec: Dictionary) -> bool:
	return TiesFast.is_pinned(rec)

## Formula A: the tie term of [param a]'s opinion of [param b] at [param season]. The largest positive pinned weight,
## plus a blood feud a holds toward b, plus a's soft kind and the debt at their current strengths. 0 with no record.
static func tie_value(gd: GameData, db: WorldDB, a: String, b: String, season: int) -> float: return float(_parts(gd, db, a, b, season).total)

static func _parts(gd: GameData, db: WorldDB, a: String, b: String, season: int) -> Dictionary:
	var rec: Dictionary = db.tie_between(a, b)
	if rec.is_empty(): return {"total": 0.0, "enmity": 0.0}
	var c: Dictionary = cfg(gd)
	var best: float = 0.0
	for k in rec.get("pin", {}): best = maxf(best, float(c.pin.get(k, 0)))
	var feud: float = float(c.feud) if Dictionary(rec.get("feud", {})).has(a) else 0.0
	var soft: Dictionary = rec.get("soft", {})
	var sv: float = float(c.soft.get(str(soft.kind), 0)) * float(soft_s(c, rec, a, season)) / 10000.0 if not soft.is_empty() else 0.0
	var debt: Dictionary = rec.get("debt", {})
	var ds: int = debt_s(c, rec, season)
	var dv: float = (float(c.debt.debtor if str(debt.debtor) == a else c.debt.creditor) * float(ds) / 10000.0) if ds > 0 else 0.0
	return {"total": best + feud + sv + dv, "enmity": feud + (sv if str(soft.get("kind", "")) == "enmity" else 0.0)}

## The feud plus soft enmity part of a -> b (F3 takes min(Grudge target, this) for the same person, Formula A).
static func enmity_value(gd: GameData, db: WorldDB, a: String, b: String, season: int) -> float: return float(_parts(gd, db, a, b, season).enmity)

## Whether [param a] and [param b] hold pinned kind [param kind] (su_do in either direction).
static func has_pin(db: WorldDB, a: String, b: String, kind: String) -> bool: return Dictionary(db.tie_between(a, b).get("pin", {})).has(kind)

## Whether [param pid] currently holds at least one pinned tie of [param kind] in [param db]
## (defaulting to living partners only so ended/deceased spouses do not count as active).
static func has_kind(db: WorldDB, pid: String, kind: String, living_only: bool = true) -> bool:
	if db == null or pid == "" or kind == "": return false
	var ppl_tbl: Dictionary = db.table_view("people") if living_only else {}
	for rec in db.ties_of(pid):
		if Dictionary(rec.get("pin", {})).has(kind):
			if not living_only: return true
			var ov: Variant = ppl_tbl.get(_other(rec, pid), null)
			if ov is Dictionary and bool((ov as Dictionary).get("alive", false)): return true
	return false

## The living đạo lữ partner id of [param pid] by the store, or "".
static func dao_lu_of(db: WorldDB, pid: String) -> String:
	if db == null or pid == "": return ""
	var ppl_tbl: Dictionary = db.table_view("people")
	for rec in db.ties_of(pid):
		if Dictionary(rec.get("pin", {})).has("dao_lu"):
			var other: String = _other(rec, pid)
			var ov: Variant = ppl_tbl.get(other, null) if other != "" else null
			if ov is Dictionary and bool((ov as Dictionary).get("alive", false)): return other
	return ""


## The living master of [param disciple_id] by the store, or "".
static func master_of(db: WorldDB, disciple_id: String) -> String:
	var ppl_tbl: Dictionary = db.table_view("people")
	for rec in db.ties_of(disciple_id):
		var m: String = str(rec.get("pin", {}).get("su_do", ""))
		if m != "" and m != disciple_id:
			var mv: Variant = ppl_tbl.get(m, null)
			if mv is Dictionary and bool((mv as Dictionary).get("alive", false)):
				return m
	return ""


## Rule 6: whether [param pid] is notable now (fixed cast, sect head or elder, Nguyên Anh or higher, on the player's
## met list, or the player). Computed, never stored.
static func notable(_gd: GameData, db: WorldDB, pid: String) -> bool:
	return TiesFast.notable_tbl(db, db.table_view("people"), pid)


## The player's met list (rule 6), most recent first ([] when there is no player record). Reads WorldDB's O(1) player index.
static func met_list(db: WorldDB) -> Array:
	var pid: String = db.player_id()
	return [] if pid == "" else db.peek_record("people", pid).get("met_list", [])


## Rule 6: the met list [param met] after the player meets [param pid] (front of the list, trimmed to
## met_notable_max). Someone pushed off the end is returned in "dropped" so S8b can test their notability.
static func met_after(gd: GameData, met: Array, pid: String) -> Dictionary:
	var l: Array = met.duplicate()
	l.erase(pid)
	l.push_front(pid)
	var n: int = int(cfg(gd).met_notable_max)
	return {"list": l.slice(0, n), "dropped": l.slice(n)}


## Rule 5: [param pid]'s cap.
static func cap(gd: GameData, db: WorldDB, pid: String) -> int:
	var ce: Array = TiesFast.cfg_entry(gd)
	return int(ce[TiesFast.CE_CAP_NOT] if TiesFast.notable_tbl(db, db.table_view("people"), pid) else ce[TiesFast.CE_CAP_ORD])


## Rule 5: [param pid]'s soft-only limit, max(soft_reserve, cap − pinned records).
static func soft_limit(gd: GameData, db: WorldDB, pid: String) -> int:
	return TiesFast.soft_limit_fast(gd, db, pid)


## The soft-only records that count on [param pid]'s side (an outside_cap record does not count there, rule 7).
static func soft_only(db: WorldDB, pid: String) -> Array:
	return TiesFast.soft_only_fast(db, pid)


## Rule 7's eviction strength of a soft-only record: the larger of its soft kind's and debt's current strengths.
static func evict_s(c: Dictionary, rec: Dictionary, season: int) -> int:
	return maxi(TiesFast.soft_level(c, rec, season), TiesFast.debt_s(c, rec, season))


## Rule 7: the records [param pid] must evict to take a new soft-only record entering at [param entry] hundredths,
## weakest first (older set season, then lower partner id), each strictly weaker than the entry; null when it cannot
## make room. [] when there is a free slot.
static func room(gd: GameData, db: WorldDB, pid: String, entry: int, season: int) -> Variant:
	if not db.is_tie_index_ready():
		db.tie_pair_view()
	return TiesFast.room_fast(
		TiesFast.cfg_entry(gd), db, db.table_view(TABLE), db.table_view("people"), db.tie_index_view(), pid, entry, season
	)


static func _make_room(
	gd: GameData,
	db: WorldDB,
	a: String,
	b: String,
	entry: int,
	season: int,
	outside_cap_b: bool = false,
	ce_opt: Array = [],
	ties_tbl_opt: Dictionary = {}
) -> Variant:
	if not db.is_tie_index_ready():
		db.tie_pair_view()
	var ce: Array = ce_opt if not ce_opt.is_empty() else TiesFast.cfg_entry(gd)
	var ties_tbl: Dictionary = ties_tbl_opt if not ties_tbl_opt.is_empty() else db.table_view(TABLE)
	var ev_v: Variant = TiesFast.collect_evict_pair(
		ce, db, ties_tbl, db.table_view("people"), db.tie_index_view(), a, b, entry, season, outside_cap_b
	)
	if ev_v == null:
		return null
	var to_evict: Array = ev_v as Array
	if to_evict.is_empty():
		return []
	var evicted: Array = []
	evicted.resize(to_evict.size())
	for i in to_evict.size():
		var r: Dictionary = to_evict[i] as Dictionary
		evicted[i] = str(r["id"])
		end_record(gd, db, r, "evicted", season)
	return evicted


static func _set_of(rec: Dictionary) -> int:
	return TiesFast.set_of(rec)


static func _other(rec: Dictionary, pid: String) -> String:
	return TiesFast.other_of(rec, pid)


static func _record(db: WorldDB, a: String, b: String) -> Dictionary:
	var rec: Dictionary = db.tie_between(a, b)
	if not rec.is_empty():
		return rec
	return {
		"a": a if a < b else b,
		"b": b if a < b else a,
		"pin": {},
		"feud": {},
		"soft": {},
		"debt": {},
		"favour": "",
		"outside_cap": ""
	}


static func _store(db: WorldDB, rec: Dictionary) -> void:
	if str(rec.get("id", "")) == "":
		db.add(TABLE, rec)
	else:
		db.put(TABLE, rec)


## Whether [param rec] holds nothing (no pinned kind, feud, soft kind, debt or favour).
static func is_empty_record(rec: Dictionary) -> bool:
	return (
		not TiesFast.nonempty_dict(rec.get("pin", null))
		and not TiesFast.nonempty_dict(rec.get("feud", null))
		and not TiesFast.nonempty_dict(rec.get("soft", null))
		and not TiesFast.nonempty_dict(rec.get("debt", null))
		and str(rec.get("favour", "")) == ""
	)


static func _drop_if_empty(db: WorldDB, rec: Dictionary) -> void:
	if is_empty_record(rec) and str(rec.get("id", "")) != "":
		db.remove(TABLE, str(rec.id))


static func _sync_married_status(db: WorldDB, a: String, b: String) -> void:
	if db == null:
		return
	for pair in [[a, b], [b, a]]:
		var pid: String = str(pair[0])
		var oid: String = str(pair[1])
		if pid == "":
			continue
		var rec: Dictionary = db.get_record("people", pid)
		if not rec.is_empty():
			rec["marital_status"] = "married"
			if oid != "" and oid != pid and str(rec.get("spouse_id", "")).strip_edges() == "":
				rec["spouse_id"] = oid


static func _dao_lu_vow_or_celibacy_block(db: WorldDB, rec: Dictionary) -> Dictionary:
	if rec.is_empty():
		return {}
	var ms: String = str(rec.get("marital_status", "single")).strip_edges().to_lower()
	if ms in DAO_LU_VOW_BLOCKS:
		return {"code": ms, "reason": "bound by a vow or solitary path"}
	if bool(rec.get("romance_open", false)):
		return {}
	var sid: String = str(rec.get("sect_id", ""))
	if db != null and sid != "":
		var sect: Dictionary = db.peek_record("sects", sid)
		var pol: String = str(sect.get("marriage_policy", "open")).strip_edges().to_lower()
		if pol == "celibate_strict":
			return {"code": "celibate_strict", "reason": "bound by a strict celibate sect vow"}
		if pol == "celibate_elders":
			for rk_key in ["authored_rank", "sect_rank", "rank"]:
				var rk: String = str(rec.get(rk_key, "")).strip_edges().to_lower()
				if rk != "" and rk in DAO_LU_CELIBATE_ELDER_RANKS:
					return {"code": "celibate_elders", "reason": "senior elders of this sect are bound by a celibate vow"}
	return {}


## Returns `true` when [param a] and [param b] are currently spouses OR share a prior marriage
## (`past_spouses`, `late_dao_lu`, or marriage history in `life_ledger`/`memories`).
static func is_past_or_current_spouse(db: WorldDB, a: String, b: String) -> bool:
	if db == null or a == "" or b == "" or a == b:
		return false
	if has_pin(db, a, b, "dao_lu"):
		return true
	var pa: Dictionary = db.peek_record("people", a)
	var pb: Dictionary = db.peek_record("people", b)
	var cka: String = str(pa.get("cast_key", "")).strip_edges()
	var ckb: String = str(pb.get("cast_key", "")).strip_edges()
	if str(pa.get("spouse_id", "")).strip_edges() == b or (ckb != "" and str(pa.get("spouse_id", "")).strip_edges() == ckb) or str(pb.get("spouse_id", "")).strip_edges() == a or (cka != "" and str(pb.get("spouse_id", "")).strip_edges() == cka):
		return true
	if NpcMemories.has_marriage_history_with(pa, b, ckb) or NpcMemories.has_marriage_history_with(pb, a, cka):
		return true
	return false


## Returns `true` when [param pid] already has a pending `pinned` `dao_lu` entry in the current
## season's S8b queue ([param tie_queue_box] and/or `TieTick.queued(db)`).
static func has_pending_dao_lu_in_queue(db: WorldDB, pid: String, tie_queue_box: Array = []) -> bool:
	if pid == "":
		return false
	var checked_arr: Array = []
	if not tie_queue_box.is_empty() and tie_queue_box[0] is Array:
		checked_arr = tie_queue_box[0] as Array
	elif db != null:
		checked_arr = TieTick.queued(db)
	for q_v in checked_arr:
		if not (q_v is Dictionary):
			continue
		var qd: Dictionary = q_v as Dictionary
		if str(qd.get("kind", "")) == "pinned" and str(qd.get("pk", "")) == "dao_lu":
			if str(qd.get("a", "")) == pid or str(qd.get("b", "")) == pid:
				return true
	return false


static func _append_past_spouse(rec: Dictionary, spouse_id: String) -> void:
	if spouse_id == "":
		return
	var ps_v: Variant = rec.get("past_spouses", null)
	var ps: Array = (ps_v as Array).duplicate(false) if ps_v is Array else []
	if not ps.has(spouse_id):
		ps.append(spouse_id)
		rec["past_spouses"] = ps


static func _on_dao_lu_ended(
	db: WorldDB, aid: String, bid: String, reason: String, season: int, death: Dictionary = {}
) -> void:
	if db == null or aid == "" or bid == "" or aid == bid:
		return
	var clean_reason: String = reason.strip_edges().to_lower()
	var is_death_reason: bool = clean_reason in [
		"partner_died", "target_died", "holder_died", "slain", "avenged", "died", "natural_death"
	]
	@warning_ignore("integer_division")
	var ev_year: int = int(season / 4) if season > 0 else 1200
	var ev_season: int = posmod(season, 4) if season >= 0 else 0
	var pairs: Array = [[aid, bid], [bid, aid]]
	for pair in pairs:
		var who_id: String = str(pair[0])
		var other_id: String = str(pair[1])
		var who_rec: Dictionary = db.get_record("people", who_id)
		if who_rec.is_empty() or bool(who_rec.get("is_beast", false)):
			continue
		var other_rec: Dictionary = db.peek_record("people", other_id)
		var other_alive: bool = not other_rec.is_empty() and bool(other_rec.get("alive", false))
		var ended_by_death: bool = is_death_reason or (not other_rec.is_empty() and not other_alive)
		_append_past_spouse(who_rec, other_id)
		if str(who_rec.get("spouse_id", "")).strip_edges() == other_id:
			who_rec["spouse_id"] = ""
		if not bool(who_rec.get("alive", false)):
			db.put("people", who_rec)
			continue
		var other_name: String = str(other_rec.get("name", other_id)) if not other_rec.is_empty() else other_id
		var other_ck: String = str(other_rec.get("cast_key", "")).strip_edges() if not other_rec.is_empty() else ""
		var other_ref: String = other_ck if other_ck != "" else other_id
		var ms_cur: String = str(who_rec.get("marital_status", "")).strip_edges().to_lower()
		var dy: int = ev_year
		var dsn: int = ev_season
		if ended_by_death:
			var o_dy: int = int(other_rec.get("death_year", other_rec.get("died_year", -1)))
			if o_dy >= 0:
				dy = o_dy
			var o_dsn: int = int(other_rec.get("death_season", other_rec.get("died_season", -1)))
			if o_dsn >= 0 and o_dsn <= 3:
				dsn = o_dsn
			elif death.has("season"):
				var ds_abs: int = int(death.get("season", season))
				@warning_ignore("integer_division")
				dy = int(ds_abs / 4) if ds_abs > 0 else dy
				dsn = posmod(ds_abs, 4) if ds_abs >= 0 else dsn
			if ms_cur == "married":
				var vab: String = str(who_rec.get("visual_age_band", "")).strip_edges().to_lower()
				var is_aged: bool = (vab == "elderly" or bool(who_rec.get("aged_old", false))) and not bool(who_rec.get("is_player", false))
				who_rec["marital_status"] = "vowed_widow" if is_aged else "widowed_open"
			who_rec["late_spouse"] = other_name
			who_rec["late_dao_lu"] = other_ref
			db.put("people", who_rec)
			NpcMemories.record_memory(
				db,
				who_id,
				"widowed",
				"widowed:%s:%d:%d" % [other_id, dy, dsn],
				"mem.widowed",
				{
					"other_id": other_id,
					"other_name": other_name,
					"other": other_name,
					"place_id": str(who_rec.get("location_id", "")),
					"sect_id": str(who_rec.get("sect_id", "")),
					"detail": "spouse_died",
				},
				dy,
				dsn
			)
			if NpcMemories.is_life_ledger_eligible(who_rec) or NpcMemories.has_marriage_history_with(who_rec, other_id, other_ck):
				NpcMemories.append_life_ledger(db, who_id, {
					"y": dy,
					"sn": dsn,
					"kind": "widowed",
					"other_id": other_id,
					"other_name": other_name,
					"place_id": str(who_rec.get("location_id", "")),
					"sect_id": str(who_rec.get("sect_id", "")),
					"item_name": "",
					"detail": "spouse_died",
					"ev_id": "widowed:%s:%d:%d" % [other_id, dy, dsn],
				})
		else:
			if ms_cur == "married":
				who_rec["marital_status"] = "single"
			db.put("people", who_rec)
			NpcMemories.record_memory(
				db,
				who_id,
				"divorced",
				"divorced:%s:%d:%d" % [other_id, dy, dsn],
				"mem.divorced",
				{
					"other_id": other_id,
					"other_name": other_name,
					"other": other_name,
					"place_id": str(who_rec.get("location_id", "")),
					"sect_id": str(who_rec.get("sect_id", "")),
					"detail": clean_reason if clean_reason != "" else "parted",
				},
				dy,
				dsn
			)
			if NpcMemories.is_life_ledger_eligible(who_rec) or NpcMemories.has_marriage_history_with(who_rec, other_id, other_ck):
				NpcMemories.append_life_ledger(db, who_id, {
					"y": dy,
					"sn": dsn,
					"kind": "divorced",
					"other_id": other_id,
					"other_name": other_name,
					"place_id": str(who_rec.get("location_id", "")),
					"sect_id": str(who_rec.get("sect_id", "")),
					"item_name": "",
					"detail": clean_reason if clean_reason != "" else "parted",
					"ev_id": "divorced:%s:%d:%d" % [other_id, dy, dsn],
				})


## Atomically validates and commits a living [code]dao_lu[/code] tie between [param a] and [param b],
## writing [code]marital_status = "married"[/code] on BOTH endpoints ONLY inside the confirmed pin.
##
## Enforces shared invariants: living endpoints, age >= 18 on both sides, not kin or [code]su_do[/code]
## (unless [code]opts.allow_taboo == true[/code]), no competing living [code]dao_lu[/code], not bound by
## an incompatible vow or sect celibacy (unless [code]opts.allow_vow_override == true[/code]), and
## notability on non-authored calls. Handles an existing identical living pair idempotently with
## [code]{ok: true, already_spouses: true}[/code]. Returns [code]{ok, already_spouses, reason, code}[/code].
static func pin_dao_lu(
	gd: GameData,
	db: WorldDB,
	a: String,
	b: String,
	_season: int,
	authored: bool = false,
	opts: Dictionary = {}
) -> Dictionary:
	if db == null or a == "" or b == "" or a == b:
		return {"ok": false, "already_spouses": false, "reason": "bad tie", "code": "invalid_pair"}
	var pa: Dictionary = db.peek_record("people", a)
	var pb: Dictionary = db.peek_record("people", b)
	var pa_alive: bool = pa.is_empty() or bool(pa.get("alive", true))
	var pb_alive: bool = pb.is_empty() or bool(pb.get("alive", true))
	if not authored and (not pa_alive or not pb_alive):
		return {"ok": false, "already_spouses": false, "reason": "partner is deceased", "code": "missing_or_dead"}
	var age_a: float = float(pa.get("age", DAO_LU_MIN_AGE))
	var age_b: float = float(pb.get("age", DAO_LU_MIN_AGE))
	if age_a < DAO_LU_MIN_AGE or age_b < DAO_LU_MIN_AGE:
		return {
			"ok": false,
			"already_spouses": false,
			"reason": "requires both parties to be at least 18",
			"code": "underage",
		}
	var allow_taboo: bool = bool(opts.get("allow_taboo", false))
	if not allow_taboo:
		if (
			has_pin(db, a, b, "kin")
			or str(pa.get("parent_id", "")) == b
			or str(pb.get("parent_id", "")) == a
			or db.children_of(a).has(b)
			or db.children_of(b).has(a)
		):
			return {"ok": false, "already_spouses": false, "reason": "kin cannot become đạo lữ", "code": "kin"}
		if _AgencyGuards.is_past_or_current_su_do(db, pa, pb, a, b):
			return {"ok": false, "already_spouses": false, "reason": "master and disciple cannot become đạo lữ", "code": "su_do"}
	# Strict mutual exclusion: sworn siblings (`ket_nghia`) can NEVER become Dao Companions (`dao_lu`).
	if _AgencyGuards.is_past_or_current_ket_nghia(db, pa, pb, a, b):
		return {
			"ok": false,
			"already_spouses": false,
			"reason": "sworn siblings cannot become đạo lữ",
			"code": "ket_nghia",
		}
	# Existing identical living pair: idempotent success without double-pinning.
	if has_pin(db, a, b, "dao_lu"):
		if pa_alive and pb_alive:
			_sync_married_status(db, a, b)
		return {"ok": true, "already_spouses": true, "reason": "", "code": ""}
	# Never remarry a past spouse unless an explicit `"rekindled"` beat authorizes it (`#3a`).
	if not bool(opts.get("rekindled", false)) and is_past_or_current_spouse(db, a, b):
		return {
			"ok": false,
			"already_spouses": false,
			"reason": "cannot remarry a past spouse without a rekindled bond",
			"code": "past_spouse",
		}
	# Competing living dao_lu on either side (via ties OR spouse_id field OR unclosed marriage ledger).
	for who in [a, b]:
		var other_target: String = b if who == a else a
		var who_rec: Dictionary = pa if who == a else pb
		var sp_field: String = str(who_rec.get("spouse_id", "")).strip_edges()
		if (
			sp_field != ""
			and sp_field != other_target
			and bool(db.peek_record("people", sp_field).get("alive", false))
		):
			return {
				"ok": false,
				"already_spouses": false,
				"reason": "already has a living đạo lữ",
				"code": "married",
			}
		for r in db.ties_of(who):
			var o: String = _other(r, who)
			if (
				Dictionary(r.get("pin", {})).has("dao_lu")
				and o != other_target
				and bool(db.peek_record("people", o).get("alive", false))
			):
				return {
					"ok": false,
					"already_spouses": false,
					"reason": "already has a living đạo lữ",
					"code": "married",
				}
		# Ensure any prior marriage in `life_ledger` is closed by `widowed`/`divorced` before remarriage (`#3a`).
		if _season > 4800 or not authored:
			@warning_ignore("integer_division")
			var now_y_m: int = int(_season / 4) if _season > 0 else 1200
			var now_sn_m: int = posmod(_season, 4) if _season >= 0 else 0
			# Refuse non-authored remarriage in the exact same `(year, season)` as a widowed/divorced beat
			# so event-id sort order can never place the new marriage ahead of the prior closure.
			if not authored:
				var ll_chk_v: Variant = who_rec.get("life_ledger", null)
				if ll_chk_v is Array:
					for raw_lc in ll_chk_v as Array:
						if raw_lc is Dictionary:
							var lck: String = str((raw_lc as Dictionary).get("kind", "")).strip_edges().to_lower()
							if (lck == "widowed" or lck == "divorced") and int((raw_lc as Dictionary).get("y", -1)) == now_y_m and int((raw_lc as Dictionary).get("sn", -1)) == now_sn_m:
								return {
									"ok": false,
									"already_spouses": false,
									"reason": "cannot remarry in the same season as a prior union ended",
									"code": "mourning_cooldown",
								}
			var unclosed_sp: String = NpcMemories.unclosed_marriage_partner(who_rec)
			if unclosed_sp != "" and unclosed_sp != other_target:
				var prev_rec: Dictionary = db.peek_record("people", unclosed_sp)
				if not prev_rec.is_empty() and bool(prev_rec.get("alive", false)):
					return {
						"ok": false,
						"already_spouses": false,
						"reason": "already has an unclosed living đạo lữ",
						"code": "married",
					}
				# Prior spouse is already deceased: backfill missing widowed ledger beat strictly prior to remarriage.
				if NpcMemories.is_life_ledger_eligible(who_rec) or NpcMemories.has_marriage_history_with(who_rec, unclosed_sp):
					var p_dy: int = int(prev_rec.get("death_year", prev_rec.get("died_year", now_y_m)))
					var p_dsn: int = clampi(int(prev_rec.get("death_season", prev_rec.get("died_season", now_sn_m))), 0, 3)
					if p_dy > now_y_m or (p_dy == now_y_m and p_dsn >= now_sn_m):
						p_dsn = now_sn_m - 1
						p_dy = now_y_m
						if p_dsn < 0:
							p_dsn = 3
							p_dy -= 1
					var prev_nm: String = str(prev_rec.get("name", unclosed_sp)) if not prev_rec.is_empty() else unclosed_sp
					NpcMemories.append_life_ledger(db, who, {
						"y": p_dy,
						"sn": p_dsn,
						"kind": "widowed",
						"other_id": unclosed_sp,
						"other_name": prev_nm,
						"place_id": str(who_rec.get("location_id", "")),
						"sect_id": str(who_rec.get("sect_id", "")),
						"item_name": "",
						"detail": "spouse_died",
						"ev_id": "widowed:%s:%d:%d" % [unclosed_sp, p_dy, p_dsn],
					})
	if not authored and not (notable(gd, db, a) or notable(gd, db, b)):
		return {
			"ok": false,
			"already_spouses": false,
			"reason": "kết nghĩa and đạo lữ need a notable person",
			"code": "not_notable",
		}
	var allow_vow_override: bool = bool(opts.get("allow_vow_override", false))
	if not allow_vow_override:
		var blk_a: Dictionary = _dao_lu_vow_or_celibacy_block(db, pa)
		if not blk_a.is_empty():
			return {
				"ok": false,
				"already_spouses": false,
				"reason": str(blk_a.reason),
				"code": str(blk_a.code),
			}
		var blk_b: Dictionary = _dao_lu_vow_or_celibacy_block(db, pb)
		if not blk_b.is_empty():
			return {
				"ok": false,
				"already_spouses": false,
				"reason": str(blk_b.reason),
				"code": str(blk_b.code),
			}
		var ms_a: String = str(pa.get("marital_status", "")).strip_edges().to_lower()
		var ms_b: String = str(pb.get("marital_status", "")).strip_edges().to_lower()
		# Non-authored calls block unpaired raw "married" status; authored worldgen/test hydration
		# relies on the competing-living-dao_lu check above so pre-tagged spouses succeed cleanly.
		if not authored and (ms_a == "married" or ms_b == "married"):
			return {
				"ok": false,
				"already_spouses": false,
				"reason": "already bound to another Dao Companion",
				"code": "married",
			}
	var rec: Dictionary = _record(db, a, b)
	var updated: Dictionary = rec.duplicate(false)
	var new_pin: Dictionary = (rec.get("pin", {}) as Dictionary).duplicate(false)
	new_pin["dao_lu"] = true
	updated["pin"] = new_pin
	updated["outside_cap"] = ""
	_store(db, updated)
	if pa_alive and pb_alive:
		_sync_married_status(db, a, b)
	return {"ok": true, "already_spouses": false, "reason": "", "code": ""}


## Alias for [method pin_dao_lu] for explicit atomic marriage commit call sites.
static func commit_dao_lu(
	gd: GameData,
	db: WorldDB,
	a: String,
	b: String,
	season: int,
	authored: bool = false,
	opts: Dictionary = {}
) -> Dictionary:
	return pin_dao_lu(gd, db, a, b, season, authored, opts)


## Rules 2 and 6: adds pinned kind [param kind] between [param a] and [param b] (for su_do, a is the master). Refuses
## a second living master or đạo lữ, a companion that is not the player's, đạo lữ on kin or su_do pairs (unless
## [param allow_taboo] is explicitly passed by worldgen/tests), and kết nghĩa or đạo lữ between two ordinary people
## unless [param authored]. A new pinned tie always forms (overflow, rule 7). Returns {ok, reason}.
static func add_pinned(
	gd: GameData,
	db: WorldDB,
	a: String,
	b: String,
	kind: String,
	_season: int,
	authored: bool = false,
	allow_taboo: bool = false
) -> Dictionary:
	if a == b or not TiesFast.is_pinned_part(kind):
		return {"ok": false, "reason": "bad tie"}
	if kind == "dao_lu":
		return pin_dao_lu(gd, db, a, b, _season, authored, {"allow_taboo": allow_taboo})
	var ppl_tbl: Dictionary = db.table_view("people")
	var pa_v: Variant = ppl_tbl.get(a, null)
	var pb_v: Variant = ppl_tbl.get(b, null)
	var pa: Dictionary = pa_v as Dictionary if pa_v is Dictionary else {}
	var pb: Dictionary = pb_v as Dictionary if pb_v is Dictionary else {}
	if kind == "companion" and not (bool(pa.get("is_player", false)) or bool(pb.get("is_player", false))):
		return {"ok": false, "reason": "a companion is the player's"}
	var pair_v: Variant = db.tie_pair_view().get(WorldDB.tie_key(a, b), null)
	var ties_tbl: Dictionary = db.table_view(TABLE)
	var rec_v: Variant = ties_tbl.get(pair_v, null) if pair_v != null else null
	var is_new: bool = not (rec_v is Dictionary)
	var existing_pin: Dictionary = {}
	if not is_new:
		var ep_v: Variant = (rec_v as Dictionary).get("pin", null)
		if ep_v is Dictionary:
			existing_pin = ep_v as Dictionary
	if kind == "ket_nghia":
		if (
			existing_pin.has("dao_lu")
			or is_past_or_current_spouse(db, a, b)
			or str(pa.get("spouse_id", "")).strip_edges() == b
			or str(pb.get("spouse_id", "")).strip_edges() == a
			or _AgencyGuards.is_pending_tie_pair_kind(db, a, b, "dao_lu")
		):
			return {"ok": false, "code": "dao_lu", "reason": "spouses cannot become sworn siblings"}
		if (
			existing_pin.has("su_do")
			or _AgencyGuards.is_past_or_current_su_do(db, pa, pb, a, b)
		):
			return {"ok": false, "code": "su_do", "reason": "master and disciple cannot become sworn siblings"}
		if not authored and not (TiesFast.notable_tbl(db, ppl_tbl, a) or TiesFast.notable_tbl(db, ppl_tbl, b)):
			return {"ok": false, "reason": "kết nghĩa and đạo lữ need a notable person"}
	elif kind == "su_do":
		if existing_pin.has("ket_nghia") or str(existing_pin.get("su_do", "")) == b or str(pa.get("master_id", "")).strip_edges() == b or _AgencyGuards.is_past_or_current_ket_nghia(db, pa, pb, a, b):
			return {"ok": false, "reason": "sworn siblings or existing master cannot become disciple"}
		if not allow_taboo and (existing_pin.has("dao_lu") or is_past_or_current_spouse(db, a, b) or str(pa.get("spouse_id", "")).strip_edges() == b or str(pb.get("spouse_id", "")).strip_edges() == a or _AgencyGuards.is_pending_tie_pair_kind(db, a, b, "dao_lu")):
			return {"ok": false, "reason": "spouses cannot become master and disciple"}
		var m: String = master_of(db, b)
		if m != "" and m != a:
			return {"ok": false, "reason": "the disciple has a living master"}
	if is_new:
		var new_rec := {
			"a": a if a < b else b,
			"b": b if a < b else a,
			"pin": {kind: a if kind == "su_do" else true},
			"feud": {},
			"soft": {},
			"debt": {},
			"favour": "",
			"outside_cap": "",
		}
		db.add(TABLE, new_rec)
	else:
		var updated: Dictionary = (rec_v as Dictionary).duplicate(false)
		var new_pin: Dictionary = existing_pin.duplicate(false)
		new_pin[kind] = a if kind == "su_do" else true
		updated["pin"] = new_pin
		updated["outside_cap"] = ""
		db.put(TABLE, updated)
	if kind == "su_do":
		_enroll_disciple_su_mon_lineage(db, a, b)
	return {"ok": true, "reason": ""}


static func _enroll_disciple_su_mon_lineage(db: WorldDB, master_id: String, disciple_id: String) -> void:
	if db == null or master_id == "" or disciple_id == "":
		return
	var m_rec: Dictionary = db.peek_record("people", master_id)
	if m_rec.is_empty():
		return
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec.is_empty() or not (w_rec.get("dao_lineages") is Dictionary):
		return
	var lineages: Dictionary = w_rec["dao_lineages"] as Dictionary
	if lineages.is_empty():
		return
	for lk in ["su_mon_lineage_id", "dao_lineage_id"]:
		var lid: String = str(m_rec.get(lk, "")).strip_edges()
		if lid == "":
			continue
		var lin_v: Variant = lineages.get(lid, null)
		if lin_v is Dictionary and str((lin_v as Dictionary).get("kind", "")) == DaoLineages.KIND_SU_MON:
			DaoLineages.enroll_member(db, lid, disciple_id)
			return


## The one writer of sư đồ (rule 2): the tie and the disciple's `master_id` together, so the two never disagree.
## Returns add_pinned's result.
static func set_master(gd: GameData, db: WorldDB, disciple_id: String, master_id: String, season: int) -> Dictionary:
	if master_id == "" or disciple_id == "":
		return {"ok": false, "reason": "no master"}
	var pm: Dictionary = db.peek_record("people", master_id)
	var pd: Dictionary = db.peek_record("people", disciple_id)
	var alive: bool = bool(pm.get("alive", true))
	var t_chk: Dictionary = db.tie_between(master_id, disciple_id)
	var same_su_do: bool = str(pd.get("master_id", "")).strip_edges() == master_id or (not t_chk.is_empty() and t_chk.get("pin") is Dictionary and str((t_chk["pin"] as Dictionary).get("su_do", "")) == master_id)
	if (not same_su_do and _AgencyGuards.has_su_do_fallout_or_feud_block(db, pm, pd, master_id, disciple_id)) or (same_su_do and (_AgencyGuards.has_fallout_memory_with(pm, disciple_id) or _AgencyGuards.has_fallout_memory_with(pd, master_id) or (not t_chk.is_empty() and t_chk.get("feud") is Dictionary and not (t_chk["feud"] as Dictionary).is_empty()))):
		return {"ok": false, "reason": "former su_do or fallout pair cannot become master and disciple"}
	if not alive and is_past_or_current_spouse(db, master_id, disciple_id):
		return {"ok": false, "reason": "spouses cannot become master and disciple"}
	var r: Dictionary = add_pinned(gd, db, master_id, disciple_id, "su_do", season, true) if enabled(gd) and alive else {"ok": true}
	if bool(r.ok):
		var d: Dictionary = db.get_record("people", disciple_id)
		if not d.is_empty():
			d["master_id"] = master_id
			db.mark_ag_dirty(disciple_id)
		_enroll_disciple_su_mon_lineage(db, master_id, disciple_id)
	return r


## Rules 11 and 13: sets a pinned blood feud held by [param holder] toward [param target]: the holder's soft enmity
## toward the target is removed (the other direction keeps its own), and a friend or rival kind on the record is
## replaced. opts: inherited (bool), generation (int), cause (Dictionary). A pinned tie always forms (rule 7).
static func set_feud(
	_gd: GameData, db: WorldDB, holder: String, target: String, season: int, opts: Dictionary = {}
) -> void:
	if holder == target:
		return
	var rec: Dictionary = _record(db, holder, target)
	var soft: Dictionary = rec.get("soft", {})
	if str(soft.get("kind", "")) == "enmity":
		if Dictionary(soft.dir).has(holder):
			end_part(db, rec, "enmity:%s" % holder, "replaced", season, soft.dir[holder].get("cause", {}))
		_clear_soft(rec, holder)
	elif not soft.is_empty():
		end_part(db, rec, str(soft.kind), "replaced", season, soft.get("cause", {}))
		rec["soft"] = {}
	rec.feud[holder] = {
		"inherited": bool(opts.get("inherited", false)),
		"generation": int(opts.get("generation", 0)),
		"cause": opts.get("cause", {}),
		"set": season
	}
	rec["outside_cap"] = ""
	_store(db, rec)


## An older save keeps masters only in `master_id`: writes the missing sư đồ records (once; a load calls it). Sets the
## clock from [param season] when the save has none. Returns the records added.
static func migrate(gd: GameData, db: WorldDB, season: int) -> int:
	if not enabled(gd):
		return 0
	if db.get_record("world", "w_clock").is_empty():
		set_now(db, season)
	var n: int = 0
	for p in db.living_raw():
		var m: String = str(p.get("master_id", ""))
		if (
			m != ""
			and bool(p.get("alive", true))
			and bool(db.peek_record("people", m).get("alive", false))
			and not has_pin(db, m, str(p.id), "su_do")
		):
			var rec: Dictionary = _record(db, m, str(p.id))
			var updated: Dictionary = rec.duplicate(false)
			var new_pin: Dictionary = (rec.get("pin", {}) as Dictionary).duplicate(false)
			new_pin["su_do"] = m
			updated["pin"] = new_pin
			_store(db, updated)
			n += 1
	return n


## Formula C and rule 10: writes soft kind [param kind] held by [param holder] toward [param other] with change
## [param delta] (whole points). opts: deed (betrayal, crippling or killing, slight: replaces another soft kind),
## floor (inherited: s = max(s_now, 100 · delta)), cause (a Dictionary), outside_cap (mourner enmity held toward
## other: no room needed on other's side), force (test fixtures only, per the GDD's fixture note: a record written directly, past the caps; no game path may pass it, user decision 2026-11-21).
## Returns {ok, reason, evicted: [record ids]}.
static func write_soft(
	gd: GameData, db: WorldDB, holder: String, other: String, kind: String, delta: int, season: int, opts: Dictionary = {}
) -> Dictionary:
	if holder == other or (kind != "friend" and kind != "rival" and kind != "enmity"):
		return {"ok": false, "reason": "bad tie", "evicted": []}
	var ce: Array = TiesFast.cfg_entry(gd)
	var h_lt_o: bool = holder < other
	var pair_key: String = (holder + "|" + other) if h_lt_o else (other + "|" + holder)
	var pair_v: Variant = db.tie_pair_view().get(pair_key, null)
	var ties_tbl: Dictionary = db.table_view(TABLE)
	var rec_v: Variant = ties_tbl.get(pair_v, null) if pair_v != null else null
	var is_new: bool = not (rec_v is Dictionary)
	var rec: Dictionary = {} if is_new else rec_v as Dictionary
	var opts_empty: bool = opts.is_empty()
	var cause_v: Variant = null if opts_empty else opts.get("cause", null)
	var has_cause: bool = not opts_empty and TiesFast.nonempty_dict(cause_v)
	var cause: Dictionary = cause_v as Dictionary if has_cause else {}
	var r_en: int = int(ce[TiesFast.CE_R_ENMITY])
	var soft: Dictionary = {}
	var s_dir: Dictionary = {}
	var cur_kind: String = ""
	var cur: int = 0
	var prev_p: Dictionary = {}
	if not is_new:
		if kind == "enmity":
			var fv: Variant = rec.get("feud", null)
			if fv is Dictionary and not (fv as Dictionary).is_empty() and (fv as Dictionary).has(holder):
				return {"ok": false, "reason": "the feud already carries it", "evicted": []}
		var soft_v: Variant = rec.get("soft", null)
		if soft_v is Dictionary and not (soft_v as Dictionary).is_empty():
			soft = soft_v as Dictionary
			var sk_v: Variant = soft["kind"]
			cur_kind = sk_v as String if sk_v is String else str(sk_v)
			if cur_kind == "enmity":
				var dv: Variant = soft.get("dir", null)
				if dv is Dictionary:
					s_dir = dv as Dictionary
				if cur_kind == kind and not s_dir.is_empty():
					var pv: Variant = s_dir.get(holder, null)
					if pv is Dictionary:
						cur = TiesFast.s_now_rate(r_en, pv as Dictionary, season)
						if cur > 0:
							prev_p = pv as Dictionary
			elif cur_kind == kind:
				var k_rate: int = int(ce[TiesFast.CE_R_FRIEND]) if kind == "friend" else int(ce[TiesFast.CE_R_RIVAL])
				cur = TiesFast.s_now_rate(k_rate, soft, season)
				if cur > 0:
					prev_p = soft
			if cur_kind != kind:
				var level: int = TiesFast.soft_replace_level(ce, rec, cur_kind, soft, s_dir, season)
				if level > 0:
					var is_deed: bool = false if opts_empty else bool(opts.get("deed", false))
					if not is_deed and 100 * delta <= level:
						return {"ok": false, "reason": "a stronger soft kind holds", "evicted": []}
					end_part(db, rec, cur_kind, "replaced", season, soft.get("cause", {}) if cur_kind != "enmity" else {})
	var new_s: int
	if cur_kind == kind and cur > 0:
		var use_floor: bool = false if opts_empty else bool(opts.get("floor", false))
		new_s = maxi(cur, 100 * delta) if use_floor else clampi(cur + 100 * delta, 0, 10000)
	elif delta <= 0:
		return {"ok": false, "reason": "nothing to weaken", "evicted": []}
	else:
		new_s = clampi(100 * delta, 0, 10000)
	var out_cap: bool = false if opts_empty else bool(opts.get("outside_cap", false))
	var evicted: Array = []
	if is_new:
		var force_w: bool = false if opts_empty else bool(opts.get("force", false))
		if not force_w:
			var ev_v: Variant = TiesFast.collect_evict_pair(
				ce, db, ties_tbl, db.table_view("people"), db.tie_index_view(), holder, other, new_s, season, out_cap
			)
			if ev_v == null:
				return {"ok": false, "reason": "no room", "evicted": []}
			var to_evict: Array = ev_v as Array
			if not to_evict.is_empty():
				evicted.resize(to_evict.size())
				for ei in to_evict.size():
					var er: Dictionary = to_evict[ei] as Dictionary
					evicted[ei] = str(er["id"])
					end_record(gd, db, er, "evicted", season)
		var init_cause: Dictionary = cause if has_cause else {}
		var new_soft: Dictionary = (
			{"kind": "enmity", "dir": {holder: {"s": new_s, "set": season, "cause": init_cause}}}
			if kind == "enmity"
			else {"kind": kind, "s": new_s, "set": season, "cause": init_cause}
		)
		rec = {
			"a": holder if h_lt_o else other,
			"b": other if h_lt_o else holder,
			"pin": {},
			"feud": {},
			"soft": new_soft,
			"debt": {},
			"favour": "",
			"outside_cap": other if (out_cap and not force_w) else "",
		}
		db.add(TABLE, rec)
		return {"ok": true, "reason": "", "evicted": evicted}
	var oc_changed: bool = false
	if not out_cap:
		var oc_v: Variant = rec.get("outside_cap", "")
		if (oc_v as String != "") if oc_v is String else (str(oc_v) != ""):
			rec["outside_cap"] = ""
			oc_changed = true
	if new_s <= 0:
		_clear_soft(rec, holder)
		if is_empty_record(rec):
			_drop_if_empty(db, rec)
		else:
			db.put(TABLE, rec)
		return {"ok": true, "reason": "", "evicted": evicted}
	if not prev_p.is_empty() and new_s == cur and int(prev_p.get("set", -1)) == season and not oc_changed:
		if not has_cause:
			return {"ok": true, "reason": "", "evicted": evicted}
		var prev_c: Variant = prev_p.get("cause", {})
		if is_same(cause, prev_c) or cause == prev_c:
			return {"ok": true, "reason": "", "evicted": evicted}
	var write_cause: Variant = cause if has_cause else prev_p.get("cause", {})
	if kind == "enmity":
		if cur_kind != "enmity":
			s_dir = {}
			rec["soft"] = {"kind": "enmity", "dir": s_dir}
		s_dir[holder] = {"s": new_s, "set": season, "cause": write_cause}
	else:
		rec["soft"] = {"kind": kind, "s": new_s, "set": season, "cause": write_cause}
	db.put(TABLE, rec)
	return {"ok": true, "reason": "", "evicted": evicted}


static func _clear_soft(rec: Dictionary, holder: String) -> void:
	var soft: Dictionary = rec.get("soft", {})
	if str(soft.get("kind", "")) == "enmity":
		soft.dir.erase(holder)
		if Dictionary(soft.dir).is_empty():
			rec["soft"] = {}
	else:
		rec["soft"] = {}


## Rule 1a and Formula C: a debt of gratitude [param debtor] owes [param creditor], change [param delta]. The same way
## adds (or floors, opts.floor); the other way is netted (the larger remains at the difference, 0 removes it).
## Returns {ok, reason, evicted}.
static func write_debt(
	gd: GameData, db: WorldDB, debtor: String, creditor: String, delta: int, season: int, opts: Dictionary = {}
) -> Dictionary:
	if debtor == creditor:
		return {"ok": false, "reason": "bad tie", "evicted": []}
	var rec: Dictionary = _record(db, debtor, creditor)
	var ce: Array = TiesFast.cfg_entry(gd)
	var cur: int = TiesFast.debt_s(ce[TiesFast.CE_CFG] as Dictionary, rec, season)
	var debt: Dictionary = rec.get("debt", {})
	var cause: Dictionary = opts.get("cause", {})
	var new_s: int
	var new_debtor: String = debtor
	if cur > 0 and str(debt.debtor) != debtor:
		var net: int = cur - 100 * delta
		if net == 0:
			rec["debt"] = {}
			if is_empty_record(rec):
				end_record(gd, db, rec, "cancelled", season)
			else:
				end_part(db, rec, "debt", "cancelled", season, debt.get("cause", {}))
				_store(db, rec)
			return {"ok": true, "reason": "", "evicted": []}
		new_s = absi(net)
		new_debtor = str(debt.debtor) if net > 0 else debtor
	elif cur > 0:
		new_s = maxi(cur, 100 * delta) if bool(opts.get("floor", false)) else clampi(cur + 100 * delta, 0, 10000)
	else:
		if delta <= 0:
			return {"ok": false, "reason": "nothing to weaken", "evicted": []}
		new_s = clampi(100 * delta, 0, 10000)
	var evicted: Array = []
	if str(rec.get("id", "")) == "":
		var ev_v: Variant = _make_room(gd, db, debtor, creditor, new_s, season, false, ce)
		if ev_v == null:
			return {"ok": false, "reason": "no room", "evicted": []}
		evicted = ev_v as Array
	else:
		rec["outside_cap"] = ""
	var keep: Dictionary = debt.get("cause", {}) if cur > 0 and new_debtor == str(debt.get("debtor", "")) else {}
	rec["debt"] = {"debtor": new_debtor, "s": new_s, "set": season, "cause": keep if cause.is_empty() else cause}
	_store(db, rec)
	return {"ok": true, "reason": "", "evicted": evicted}


## Rule 4: removes the faded parts (current strength 0) of every record of [param pid], and records left empty.
## Returns the number of parts removed.
static func sweep(gd: GameData, db: WorldDB, pid: String, season: int) -> int:
	if not db.is_tie_index_ready():
		db.tie_pair_view()
	var b: Variant = db.tie_index_view().get(pid, null)
	if not TiesFast.nonempty_dict(b):
		return 0
	var ce: Array = TiesFast.cfg_entry(gd)
	var hit_recs: Array = TiesFast.sweep_collect_hits(ce, db.table_view(TABLE), b as Dictionary, season)
	var n: int = 0
	for rec_v in hit_recs:
		n += _sweep_rec(gd, db, ce, rec_v as Dictionary, season)
	return n


## Fast path for pre-filtered, canonically sorted tie record IDs from WorldSimCore.ties_sweep_and_harden_batch.
static func sweep_tie_rids(gd: GameData, db: WorldDB, tie_rids: PackedStringArray, season: int, c_opt: Dictionary = {}) -> int:
	if tie_rids.is_empty():
		return 0
	var ties_tbl: Dictionary = db.table_view(TABLE)
	var ce: Array = TiesFast.cfg_entry(gd) if c_opt.is_empty() else TiesFast.pack_raw_cfg(c_opt)
	var n: int = 0
	for rid in tie_rids:
		var rv: Variant = ties_tbl.get(rid, null)
		if rv is Dictionary:
			n += _sweep_rec(gd, db, ce, rv as Dictionary, season)
	return n


static func _sweep_rec(gd: GameData, db: WorldDB, ce: Array, rec: Dictionary, season: int) -> int:
	var faded: Array = TiesFast.sweep_rec_fade(ce, rec, season)
	if faded.is_empty():
		return 0
	if is_empty_record(rec):
		end_record(gd, db, rec, "faded", season)
	else:
		for f in faded:
			end_part(db, rec, str(f[0]), "faded", season, f[1])
		db.put(TABLE, rec)
	return faded.size()


## Rule 1b: one part of record [param rec] ended for [param reason] while the record lives on ([param part]: a pinned
## kind, a soft kind ("enmity:<holder>" for one direction), "debt" or "feud:<holder>"): a `tie_end` log entry with the
## reason, its news kind and the part's old cause. Removes nothing (the caller has).
static func _person_name(db: WorldDB, pid: String) -> String:
	return TiesFast.person_name_tbl(db.table_view("people"), pid)


static func _pair_introduced_in_ledger_or_memories(db: WorldDB, aid: String, bid: String) -> bool:
	return S8FastCache.pair_introduced_in_ledger_or_memories(db, aid, bid)


static func end_part(
	db: WorldDB, rec: Dictionary, part: String, reason: String, season: int, cause: Dictionary = {}
) -> void:
	if str(rec.get("id", "")) == "":
		return
	var aid: String = str(rec["a"])
	var bid: String = str(rec["b"])
	var clean_part: String = TiesFast.base_tie_part(part)
	var clean_reason: String = TiesFast.clean_end_reason(reason)
	if clean_part == "dao_lu":
		_on_dao_lu_ended(db, aid, bid, clean_reason, season, {})
	elif clean_part == "su_do":
		_AgencyGuards.on_su_do_ended(db, aid, bid, clean_reason)
	elif clean_part == "ket_nghia":
		_AgencyGuards.on_ket_nghia_ended(db, aid, bid)
	var bio_visible: bool = TiesFast.is_bio_visible_end_reason(clean_reason) and (
		TiesFast.is_major_part(clean_part) or _pair_introduced_in_ledger_or_memories(db, aid, bid)
	)
	var ppl_tbl: Dictionary = db.table_view("people")
	var ev_people: Array = [aid, bid]
	var tp_a: String = aid
	var tp_b: String = bid
	var has_betrayal_pair: bool = false
	var betrayer_id: String = ""
	var betrayed_id: String = ""
	if clean_reason == "betrayed" and not cause.is_empty():
		betrayer_id = str(cause.get("betrayer", "")).strip_edges()
		betrayed_id = str(cause.get("betrayed", "")).strip_edges()
		if betrayer_id != "" and betrayed_id != "" and betrayer_id != betrayed_id:
			has_betrayal_pair = true
			ev_people = [betrayer_id, betrayed_id]
			tp_a = betrayer_id
			tp_b = betrayed_id
	var ev_data := {
		"reason": reason,
		"news": str(NEWS.get(reason, "")),
		"part": part,
		"tie_kind": clean_part,
		"has_pin": TiesFast.is_pinned_part(clean_part),
		"bio_visible": bio_visible,
		"causes": [TiesFast.dup_owned_cause(cause)],
		"death": {},
		"pin": [],
		"text_key": "history.tie_end_part",
		"text_params": {
			"a": TiesFast.person_name_tbl(ppl_tbl, tp_a),
			"b": TiesFast.person_name_tbl(ppl_tbl, tp_b),
			"part": clean_part,
			"tie_kind": clean_part,
			"reason": clean_reason,
		},
	}
	if has_betrayal_pair:
		ev_data["betrayer"] = betrayer_id
		ev_data["betrayed"] = betrayed_id
	db.log_event_owned(
		int(season / 4),
		season % 4,
		"tie_end",
		"",
		ev_people,
		[],
		[],
		ev_data
	)


## Ends record [param rec] for [param reason] (rule 1b's table): removes it and writes a `tie_end` log entry with the
## reason and the old parts' causes. [param death] is the ending death's payload, when a death ends it.
static func end_record(
	_gd: GameData, db: WorldDB, rec: Dictionary, reason: String, season: int, death: Dictionary = {}
) -> void:
	if str(rec.get("id", "")) == "":
		return
	var info: Array = TiesFast.collect_end_record_info(rec)
	var has_pin_flag: bool = bool(info[1])
	var had_dao_lu: bool = bool(info[3])
	var has_feud_flag: bool = bool(info[4])
	var primary_tk: String = str(info[5])
	db.remove(TABLE, str(rec["id"]))
	var aid: String = str(rec["a"])
	var bid: String = str(rec["b"])
	var clean_reason: String = TiesFast.clean_end_reason(reason)
	if had_dao_lu:
		_on_dao_lu_ended(db, aid, bid, clean_reason, season, death)
	if rec.get("pin") is Dictionary and (rec["pin"] as Dictionary).has("su_do"):
		_AgencyGuards.on_su_do_ended(db, aid, bid, clean_reason)
	if rec.get("pin") is Dictionary and (rec["pin"] as Dictionary).has("ket_nghia"):
		_AgencyGuards.on_ket_nghia_ended(db, aid, bid)
	var bio_visible: bool = TiesFast.is_bio_visible_end_reason(clean_reason) and (
		has_pin_flag or has_feud_flag or _pair_introduced_in_ledger_or_memories(db, aid, bid)
	)
	var tk_end: String = (
		"history.tie_end." + clean_reason if TiesFast.KNOWN_END_REASONS.has(clean_reason) else "history.tie_end"
	)
	var ppl_tbl: Dictionary = db.table_view("people")
	var end_ev_data := {
		"reason": reason,
		"news": str(NEWS.get(reason, "")),
		"causes": info[0] as Array,
		"death": TiesFast.dup_owned_cause(death),
		"pin": info[2] as Array,
		"tie_kind": primary_tk,
		"has_pin": has_pin_flag,
		"bio_visible": bio_visible,
		"text_key": tk_end,
		"text_params": {
			"a": TiesFast.person_name_tbl(ppl_tbl, aid),
			"b": TiesFast.person_name_tbl(ppl_tbl, bid),
			"tie_kind": primary_tk,
			"reason": clean_reason,
		},
	}
	if not death.is_empty():
		var dead_id_d: String = str(death.get("dead", "")).strip_edges()
		if dead_id_d != "":
			end_ev_data["dead_id"] = dead_id_d
	db.log_event_owned(int(season / 4), season % 4, "tie_end", "", [aid, bid], [], [], end_ev_data)


## Formula F: a sworn sibling's chance to answer a help call, from their opinion [param op] of the caller; 0 while
## they are owed a favour by the caller.
static func p_help(gd: GameData, op: float, favour_owed: bool = false) -> float:
	if favour_owed:
		return 0.0
	var m: float = float(cfg(gd).help_min)
	return clampf((op - m) / (100.0 - m), 0.0, 1.0)


## Formula F: linh thạch to clear a favour early, ceil(stipend of the sibling's realm × favour_cost_mult), burned.
static func favour_cost(gd: GameData, sibling_realm: int) -> int:
	var st: Array = gd.file("economy").money.stipend
	return int(ceil(float(st[clampi(sibling_realm, 0, st.size() - 1)]) * float(cfg(gd).favour_cost_mult)))


## Formula F: an errand's cost at the higher of the player's and the disciple's realm, and its reward budget
## B_errand = floor(errand_margin × cost). {cost, budget}.
static func errand(gd: GameData, player_realm: int, disciple_realm: int) -> Dictionary:
	var st: Array = gd.file("economy").money.stipend
	var cost: int = int(
		ceil(float(st[clampi(maxi(player_realm, disciple_realm), 0, st.size() - 1)]) * float(cfg(gd).errand_cost_mult))
	)
	return {"cost": cost, "budget": int(floor(float(cfg(gd).errand_margin) * float(cost)))}


## Dao Companion Co-Reside (*Đồng Cư Động Phủ*, Council D5a): relocates and links a living `dao_lu` spouse
## to share [param player]'s abode/location so the `+8%` co-location cultivation aura stays active.
static func co_reside_dao_lu(
	gd: GameData, db: WorldDB, player: Character, spouse_id: String, home_place_id: String = ""
) -> Dictionary:
	if gd == null or db == null or player == null or spouse_id == "":
		return {"ok": false, "reason": "missing_context", "lines": ["Missing co-residence details."]}
	if not has_pin(db, player.id, spouse_id, "dao_lu"):
		return {"ok": false, "reason": "not_dao_lu", "lines": ["Only your Dao Companion (Đạo Lữ) may co-reside with you."]}
	var sp: Dictionary = db.get_record("people", spouse_id)
	if sp.is_empty() or not bool(sp.get("alive", false)):
		return {"ok": false, "reason": "spouse_unavailable", "lines": ["Your Dao Companion is unavailable."]}
	var target_home: String = home_place_id
	if target_home == "":
		target_home = player.home_id if player.home_id != "" else player.location_id
	if target_home == "" or not db.has_record("places", target_home):
		return {"ok": false, "reason": "invalid_home", "lines": ["No valid abode or home place to share."]}
	db.sync_purse(spouse_id)
	NpcTravelResolver.clear_travel(db, spouse_id)
	sp = db.get_record("people", spouse_id)
	sp["home_id"] = target_home
	sp["location_id"] = target_home
	sp["co_residing_with"] = player.id
	db.put("people", sp)
	db.mark_hook_dirty(player.id)
	db.mark_hook_dirty(spouse_id)
	TieTick.hook_pass(gd, db, now(db))
	var pl_name: String = str(db.peek_record("places", target_home).get("name", target_home))
	return {
		"ok": true,
		"spouse_id": spouse_id,
		"home_id": target_home,
		"co_located": player.location_id == target_home,
		"daolu_cult_pct": float(cfg(gd).get("daolu_cult_pct", 8.0)),
		"lines": ["%s now co-resides with you at %s (Đồng Cư Động Phủ)." % [str(sp.get("name", spouse_id)), pl_name]],
	}


## Breakthrough Protector (*Hộ Pháp*, Council D5a, Standing Ruling #3): checks for a co-located living
## `su_do` (Master/Disciple) or `dao_lu` who can guard [param player]'s breakthrough.
## STRICTLY mitigates failure backlash ONLY (`tu_vi_loss_mult = 0.70`, `tam_ma_gain_mult = 0.70`) —
## `breakthrough_chance_delta` is ALWAYS `0.0` (0% breakthrough probability drift).
static func breakthrough_protector_bonus(
	db: WorldDB, player: Character, protector_id: String = ""
) -> Dictionary:
	var none := {
		"active": false,
		"protector_id": "",
		"protector_name": "",
		"bond_kind": "",
		"tu_vi_loss_mult": 1.0,
		"tam_ma_gain_mult": 1.0,
		"breakthrough_chance_delta": 0.0,
	}
	if db == null or player == null or player.location_id == "":
		return none
	var candidates: Array = []
	for raw_rec in db.ties_of(player.id):
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		var pin: Dictionary = Dictionary(rec.get("pin", {}))
		var bond: String = ""
		if pin.has("su_do"):
			bond = "su_do"
		elif pin.has("dao_lu"):
			bond = "dao_lu"
		else:
			continue
		var oid: String = _other(rec, player.id)
		if protector_id != "" and oid != protector_id:
			continue
		var other: Dictionary = db.peek_record("people", oid)
		if other.is_empty() or not bool(other.get("alive", false)):
			continue
		if str(other.get("location_id", "")) != player.location_id:
			continue
		candidates.append({
			"id": oid,
			"name": str(other.get("name", oid)),
			"bond": bond,
			"realm": int(other.get("realm_index", 0)),
		})
	if candidates.is_empty():
		return none
	candidates.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.realm) != int(b.realm):
				return int(a.realm) > int(b.realm)
			return str(a.id) < str(b.id)
	)
	var pick: Dictionary = candidates[0] as Dictionary
	return {
		"active": true,
		"protector_id": str(pick.id),
		"protector_name": str(pick.name),
		"bond_kind": str(pick.bond),
		"tu_vi_loss_mult": 0.70,
		"tam_ma_gain_mult": 0.70,
		"breakthrough_chance_delta": 0.0,
	}


## Pure helper applying Breakthrough Protector (*Hộ Pháp*) failure backlash mitigation ONLY
## (reduces `tu_vi_loss` and `tam_ma_gain` by 30%; never touches breakthrough probability).
static func apply_protector_backlash_mitigation(
	db: WorldDB, player: Character, raw_tu_vi_loss: float, raw_tam_ma_gain: float, protector_id: String = ""
) -> Dictionary:
	var prot: Dictionary = breakthrough_protector_bonus(db, player, protector_id)
	var tv_loss: float = maxf(0.0, raw_tu_vi_loss) * float(prot.tu_vi_loss_mult)
	var tm_gain: float = maxf(0.0, raw_tam_ma_gain) * float(prot.tam_ma_gain_mult)
	return {
		"active": bool(prot.active),
		"protector_id": str(prot.protector_id),
		"protector_name": str(prot.protector_name),
		"bond_kind": str(prot.bond_kind),
		"tu_vi_loss": tv_loss,
		"tam_ma_gain": tm_gain,
		"tu_vi_saved": maxf(0.0, raw_tu_vi_loss) - tv_loss,
		"tam_ma_saved": maxf(0.0, raw_tam_ma_gain) - tm_gain,
		"breakthrough_chance_delta": 0.0,
	}


## Reads disciple errand tuning constants from `sects_members.json` (checking `disciple_errand` first,
## then `masters`, then top-level) with safe defaults so balance remains data-driven.
static func errand_tuning(gd: GameData) -> Dictionary:
	var sm: Dictionary = (
		Dictionary(gd.file("sects_members"))
		if (gd != null and gd.registry != null and gd.registry.has_file("sects_members"))
		else {}
	)
	var de_cfg: Dictionary = (
		Dictionary(sm.get("disciple_errand", {}))
		if sm.get("disciple_errand", null) is Dictionary
		else {}
	)
	var m_cfg: Dictionary = Dictionary(sm.get("masters", {})) if sm.get("masters", null) is Dictionary else {}
	var pick := func(k: String, fallback: Variant) -> Variant:
		if de_cfg.has(k):
			return de_cfg[k]
		if m_cfg.has(k):
			return m_cfg[k]
		if sm.has(k):
			return sm[k]
		return fallback
	var age_min: float = maxf(1.0, float(pick.call("errand_herb_age_min", 10.0)))
	var age_max: float = maxf(age_min, float(pick.call("errand_herb_age_max", 40.0)))
	return {
		"errand_cooldown_seasons": maxi(1, int(pick.call("errand_cooldown_seasons", 2))),
		"errand_herb_chance": clampf(float(pick.call("errand_herb_chance", 0.6)), 0.0, 1.0),
		"errand_herb_age_min": age_min,
		"errand_herb_age_max": age_max,
		"errand_tu_vi_budget_mult": maxf(0.0, float(pick.call("errand_tu_vi_budget_mult", 0.25))),
	}


static func _pick_budget_material(
	gd: GameData, item_f: ItemFactory, r: RandomNumberGenerator, r_cap: int, budget: int
) -> Dictionary:
	var all_m: Array = gd.materials()
	var affordable: Array = []
	for raw_m in all_m:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		if int(m.get("rarity", 1)) > r_cap:
			continue
		if budget <= 0 or int(m.get("base_value", 1)) <= budget:
			affordable.append({"id": str(m.get("id", "")), "weight": 1.0 / maxf(float(m.get("rarity", 1)), 1.0)})
	if not affordable.is_empty():
		var pick: Variant = RngUtils.weighted_pick(r, affordable)
		if pick is Dictionary and str((pick as Dictionary).get("id", "")) != "":
			return item_f.material(str((pick as Dictionary).id), 1)
	# Fallback: cheapest material available, clamped if budget is extremely tiny.
	var cheapest_id: String = ""
	var cheapest_v: int = 1 << 30
	for raw_m in all_m:
		if raw_m is Dictionary:
			var m: Dictionary = raw_m as Dictionary
			var bv: int = int(m.get("base_value", 1))
			if bv < cheapest_v:
				cheapest_v = bv
				cheapest_id = str(m.get("id", ""))
	var mat_it: Dictionary = item_f.material(cheapest_id, 1) if cheapest_id != "" else item_f.random_material(r, 1)
	if budget > 0 and item_f.value_of(mat_it) > budget:
		mat_it["value"] = budget
	return mat_it


static func _roll_errand_reward(
	gd: GameData,
	item_f: ItemFactory,
	r: RandomNumberGenerator,
	r_cap: int,
	budget: int,
	want_herb: bool,
	age_min: float,
	age_max: float
) -> Dictionary:
	if not want_herb:
		return _pick_budget_material(gd, item_f, r, r_cap, budget)
	# Try stepping down rarity cap and age range so herb value_of(item) genuinely stays <= budget.
	var try_cap: int = r_cap
	var hi_age: float = age_max
	for _attempt in 6:
		var cand: Dictionary = item_f.random_herb(r, try_cap, [minf(age_min, hi_age), hi_age])
		if not cand.is_empty() and (budget <= 0 or item_f.value_of(cand) <= budget):
			return cand
		try_cap = maxi(1, try_cap - 1)
		hi_age = maxf(1.0, hi_age * 0.5)
	# Deterministic fallback: pick from affordable herbs at or below r_cap and cap age to fit budget.
	var herbs_all: Array = gd.herbs()
	var affordable_herbs: Array = []
	for raw_h in herbs_all:
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		if int(h.get("rarity", 1)) > r_cap:
			continue
		var hid: String = str(h.get("id", ""))
		if hid == "":
			continue
		var min_it: Dictionary = item_f.herb(hid, 1.0)
		if budget <= 0 or item_f.value_of(min_it) <= budget:
			affordable_herbs.append({"id": hid, "weight": 1.0 / maxf(float(h.get("rarity", 1)), 1.0)})
	if not affordable_herbs.is_empty():
		var pick_v: Variant = RngUtils.weighted_pick(r, affordable_herbs)
		var picked_id: String = str((pick_v as Dictionary).get("id", "")) if pick_v is Dictionary else str(affordable_herbs[0].id)
		var lo: float = 1.0
		var hi: float = age_max
		var best_age: float = 1.0
		for _step in 12:
			var mid: float = 0.5 * (lo + hi)
			var probe: Dictionary = item_f.herb(picked_id, mid)
			if budget <= 0 or item_f.value_of(probe) <= budget:
				best_age = mid
				lo = mid
			else:
				hi = mid
		var target_lo: float = minf(age_min, best_age)
		var chosen_age: float = snappedf(r.randf_range(target_lo, best_age), 0.5)
		var herb_it: Dictionary = item_f.herb(picked_id, maxf(1.0, chosen_age))
		if budget <= 0 or item_f.value_of(herb_it) <= budget:
			return herb_it
		return item_f.herb(picked_id, maxf(1.0, snappedf(best_age, 0.5)))
	return _pick_budget_material(gd, item_f, r, 1, budget)


## Dispatches a living disciple (`su_do` where [param player] is master) on a regional errand using
## Formula F `Ties.errand()` with strictly `MoneyLedger`-conserved stipend transfer (0 LT minting).
static func dispatch_disciple_errand(
	gd: GameData,
	db: WorldDB,
	player: Character,
	disciple_id: String,
	rng: RandomNumberGenerator,
	now_season: int
) -> Dictionary:
	if gd == null or db == null or player == null or disciple_id == "":
		return {"ok": false, "reason": "missing_context", "lines": ["Missing errand details."]}
	var rec: Dictionary = db.tie_between(player.id, disciple_id)
	if rec.is_empty():
		return {"ok": false, "reason": "not_disciple", "lines": ["No master-disciple bond with this cultivator."]}
	var pin: Dictionary = Dictionary(rec.get("pin", {}))
	if not pin.has("su_do") or str(pin.get("su_do", "")) != player.id:
		return {"ok": false, "reason": "not_master", "lines": ["You must be their master (Sư Đồ) to dispatch an errand."]}
	var disc: Dictionary = db.get_record("people", disciple_id)
	if disc.is_empty() or not bool(disc.get("alive", false)):
		return {"ok": false, "reason": "disciple_unavailable", "lines": ["Your disciple is unavailable."]}
	var tune: Dictionary = errand_tuning(gd)
	var cd_seasons: int = int(tune.errand_cooldown_seasons)
	var last_s: int = int(rec.get("last_errand_season", -999999))
	if now_season - last_s < cd_seasons:
		return {"ok": false, "reason": "errand_cooldown", "lines": ["Your disciple is still recovering from their last errand."]}
	var e_cfg: Dictionary = errand(gd, player.realm_index, int(disc.get("realm_index", 0)))
	var cost: int = int(e_cfg.cost)
	var budget: int = int(e_cfg.budget)
	if player.linh_thach < cost:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"cost": cost,
			"lines": ["Need %d Spirit Stones to fund your disciple's errand." % cost],
		}
	var paid: int = int(MoneyLedger.player_pay(db, player, "npc:%s" % disciple_id, float(cost), "disciple_errand"))
	var r: RandomNumberGenerator = rng if rng != null else RngUtils.keyed_rng("errand:%s:%s:%d" % [player.id, disciple_id, now_season])
	var item_f := ItemFactory.new(gd)
	var r_cap: int = clampi(int(disc.get("realm_index", 0)) + 2, 1, 5)
	var want_herb: bool = r.randf() < float(tune.errand_herb_chance)
	var reward_item: Dictionary = _roll_errand_reward(
		gd, item_f, r, r_cap, budget, want_herb, float(tune.errand_herb_age_min), float(tune.errand_herb_age_max)
	)
	reward_item["owner_id"] = player.id
	reward_item["source"] = "disciple_errand"
	var reward_id: String = db.add("items", reward_item)
	reward_item["id"] = reward_id
	db.sync_purse(str(disc.get("id", "")))
	disc = db.get_record("people", disciple_id)
	disc["tu_vi"] = float(disc.get("tu_vi", 0.0)) + maxf(10.0, float(budget) * float(tune.errand_tu_vi_budget_mult))
	db.put("people", disc)
	rec["last_errand_season"] = now_season
	rec["errands_completed"] = int(rec.get("errands_completed", 0)) + 1
	db.put(TABLE, rec)
	return {
		"ok": true,
		"disciple_id": disciple_id,
		"cost": paid,
		"budget": budget,
		"reward_item_id": reward_id,
		"reward_item_name": str(reward_item.get("name", reward_id)),
		"reward_value": item_f.value_of(reward_item),
		"lines": [
			"Dispatched %s on a regional errand (%d Spirit Stones); they returned with %s."
			% [str(disc.get("name", disciple_id)), paid, str(reward_item.get("name", reward_id))]
		],
	}


## Lists living NPCs pinned as traveling `companion` of [param player_id].
static func active_companions(db: WorldDB, player_id: String) -> Array:
	var out: Array = []
	if db == null or player_id == "":
		return out
	for raw_rec in db.ties_of(player_id):
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		if not Dictionary(rec.get("pin", {})).has("companion"):
			continue
		var oid: String = _other(rec, player_id)
		var other: Dictionary = db.peek_record("people", oid)
		if not other.is_empty() and bool(other.get("alive", false)):
			out.append(oid)
	out.sort()
	return out


## Moves all living traveling `companion` NPCs of [param player_id] to [param place_id].
static func sync_companions_to_location(db: WorldDB, player_id: String, place_id: String) -> Array:
	var moved: Array = []
	if db == null or player_id == "" or place_id == "" or not db.has_record("places", place_id):
		return moved
	for cid in active_companions(db, player_id):
		var c_id: String = str(cid)
		var c_rec: Dictionary = db.get_record("people", c_id)
		if not c_rec.is_empty() and str(c_rec.get("location_id", "")) != place_id:
			db.sync_purse(c_id)
			NpcTravelResolver.clear_travel(db, c_id)
			c_rec = db.get_record("people", c_id)
			c_rec["location_id"] = place_id
			db.put("people", c_rec)
			db.mark_hook_dirty(c_id)
			moved.append(c_id)
	return moved


## Travel-hazard guard bonus from traveling `companion` (`pin.companion`): `-20%` road ambush hazard
## and `+15%` scouting rumor yield while at least one living companion travels with [param player_id].
static func companion_travel_guard(db: WorldDB, player_id: String) -> Dictionary:
	var comps: Array = active_companions(db, player_id)
	if comps.is_empty():
		return {"active": false, "companion_ids": [], "hazard_mult": 1.0, "scout_rumor_bonus": 0.0}
	return {
		"active": true,
		"companion_ids": comps,
		"hazard_mult": 0.80,
		"scout_rumor_bonus": 0.15,
	}


## Calls a living sworn sibling (`ket_nghia`) for emergency aid using Formula F `Ties.p_help()`.
## Strictly `MoneyLedger`-conserved (transfers from sibling purse if aiding with Spirit Stones, 0 minting).
static func call_sworn_sibling_help(
	gd: GameData,
	db: WorldDB,
	player: Character,
	sibling_id: String,
	rng: RandomNumberGenerator,
	now_season: int,
	opts: Dictionary = {}
) -> Dictionary:
	if gd == null or db == null or player == null or sibling_id == "":
		return {"ok": false, "reason": "missing_context", "lines": ["Missing sworn sibling details."]}
	var rec: Dictionary = db.tie_between(player.id, sibling_id)
	if rec.is_empty() or not Dictionary(rec.get("pin", {})).has("ket_nghia"):
		return {"ok": false, "reason": "not_ket_nghia", "lines": ["Only a sworn sibling (Kết Nghĩa) answers this call."]}
	var sib: Dictionary = db.get_record("people", sibling_id)
	if sib.is_empty() or not bool(sib.get("alive", false)):
		return {"ok": false, "reason": "sibling_unavailable", "lines": ["Your sworn sibling is unavailable."]}
	var favour_owed: bool = str(rec.get("favour", "")) == player.id
	var help_cd: int = maxi(1, int(cfg(gd).get("help_cooldown_seasons", 4)))
	var last_help: int = int(rec.get("last_help_season", -999999))
	var cd_left: int = maxi(0, help_cd - (now_season - last_help))
	var op: float = float(opts.get("opinion_override", float(sib.get("attitude", 50.0))))
	var chance: float = p_help(gd, op, favour_owed)
	if favour_owed:
		return {
			"ok": true,
			"answered": false,
			"reason": "favour_owed",
			"p_help": 0.0,
			"aid_lt": 0,
			"lines": ["You already owe %s a favour; clear it before calling on them again." % str(sib.get("name", sibling_id))],
		}
	if cd_left > 0:
		return {
			"ok": false,
			"answered": false,
			"reason": "help_cooldown",
			"cooldown_left": cd_left,
			"p_help": 0.0,
			"aid_lt": 0,
			"lines": ["%s cannot answer another emergency call for %d more season(s)." % [str(sib.get("name", sibling_id)), cd_left]],
		}
	var r: RandomNumberGenerator = rng if rng != null else RngUtils.keyed_rng("p_help:%s:%s:%d" % [player.id, sibling_id, now_season])
	var u: float = float(opts.get("roll_override", r.randf()))
	if u >= chance:
		rec["last_help_season"] = now_season
		db.put(TABLE, rec)
		return {
			"ok": true,
			"answered": false,
			"reason": "declined",
			"p_help": chance,
			"aid_lt": 0,
			"lines": ["%s could not spare aid right now." % str(sib.get("name", sibling_id))],
		}
	db.sync_purse(sibling_id)
	sib = db.get_record("people", sibling_id)
	var st: Array = gd.file("economy").money.stipend
	var sib_r: int = clampi(int(sib.get("realm_index", 0)), 0, st.size() - 1)
	var sib_lt: float = maxf(0.0, float(sib.get("linh_thach", 0.0)))
	var want_aid: float = floorf(minf(sib_lt * 0.25, float(st[sib_r])))
	var moved_lt: int = 0
	if want_aid >= 1.0:
		moved_lt = int(MoneyLedger.new(db, player).transfer("npc:%s" % sibling_id, "player", want_aid, "sworn_sibling_aid"))
	rec["favour"] = player.id
	rec["last_help_season"] = now_season
	db.put(TABLE, rec)
	var line: String = (
		"%s answered your sworn-sibling call with %d Spirit Stones (you now owe them a favour)."
		% [str(sib.get("name", sibling_id)), moved_lt]
		if moved_lt > 0
		else "%s answered your sworn-sibling call with timely regional intelligence (you now owe them a favour)."
		% str(sib.get("name", sibling_id))
	)
	return {
		"ok": true,
		"answered": true,
		"p_help": chance,
		"favour_set": true,
		"aid_lt": moved_lt,
		"lines": [line],
	}


## Commits the 8-season feud vendetta ambush cooldown on [param player] once the ambush encounter
## is actually scheduled or an early-detected ambush is genuinely foiled.
static func commit_vendetta_ambush_cooldown(player: Character, now_season: int, cooldown_seasons: int = 8) -> void:
	if player == null:
		return
	player.interaction_flags["feud_ambush_cooldown_until"] = now_season + maxi(1, cooldown_seasons)


## Evaluates whether a regional `feud` vendetta ambush triggers at [param place_id] (Council D5a),
## enforcing `avenger_max`, regional proximity, 8-season cooldown, and Ambush Preset / Alarm Array protection.
## Pass `commit_cooldown = false` (or `opts["commit_cooldown"] = false`) to defer cooldown commitment until
## the caller schedules the 2-choice ambush encounter or foils an early-detected ambush.
static func evaluate_feud_vendetta_ambush(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	rng: RandomNumberGenerator,
	now_season: int,
	opts: Dictionary = {},
	commit_cooldown: bool = true
) -> Dictionary:
	var none := {
		"triggered": false,
		"avenger_id": "",
		"avenger_name": "",
		"detected_early": false,
		"alarm_protected": false,
		"companion_guarded": false,
		"chance": 0.0,
		"reason": "",
	}
	if gd == null or db == null or player == null or place_id == "":
		return none
	var c: Dictionary = cfg(gd)
	var avenger_max: int = maxi(0, int(c.get("avenger_max", 1)))
	if avenger_max <= 0:
		none["reason"] = "avenger_max_zero"
		return none
	var cd_until: int = int(player.interaction_flags.get("feud_ambush_cooldown_until", -999999))
	if now_season < cd_until:
		none["reason"] = "cooldown"
		return none
	var pl_reg: String = str(db.peek_record("places", place_id).get("region_id", ""))
	if pl_reg == "":
		none["reason"] = "unknown_place"
		return none
	var candidates: Array = []
	for raw_rec in db.ties_of(player.id):
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		var soft: Dictionary = Dictionary(rec.get("soft", {}))
		var oid: String = _other(rec, player.id)
		var feud_v: Variant = rec.get("feud", null)
		var is_feud: bool = (
			(feud_v is Dictionary and (feud_v as Dictionary).has(oid))
			or (typeof(feud_v) == TYPE_BOOL and bool(feud_v))
			or str(soft.get("kind", "")) == "feud"
		)
		if not is_feud:
			continue
		var other: Dictionary = db.peek_record("people", oid)
		if other.is_empty() or not bool(other.get("alive", false)) or bool(other.get("is_beast", false)):
			continue
		var o_loc: String = str(other.get("location_id", ""))
		var o_reg: String = str(db.peek_record("places", o_loc).get("region_id", "")) if o_loc != "" else ""
		if o_reg != pl_reg:
			continue
		candidates.append(other)
	if candidates.is_empty():
		none["reason"] = "no_local_feuder"
		return none
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var chosen: Dictionary = candidates[0] as Dictionary
	var alarm_prot: bool = CaveAbode.has_alarm_array(db, place_id, player)
	var comp_guard: Dictionary = companion_travel_guard(db, player.id)
	var preset: String = str(opts.get("ambush_preset", "")).to_lower()
	var base_p: float = float(opts.get("base_chance", 0.25))
	if alarm_prot:
		base_p *= 0.5
	if bool(comp_guard.active):
		base_p *= float(comp_guard.hazard_mult)
	if preset in ["safe_roads", "evade", "defensive"]:
		base_p *= 0.65
	var r: RandomNumberGenerator = rng if rng != null else RngUtils.keyed_rng("feud_ambush:%s:%s:%d" % [player.id, place_id, now_season])
	var u: float = float(opts.get("roll_override", r.randf()))
	if u >= base_p:
		none["chance"] = base_p
		none["alarm_protected"] = alarm_prot
		none["companion_guarded"] = bool(comp_guard.active)
		none["reason"] = "roll_missed"
		return none
	var do_commit: bool = commit_cooldown and bool(opts.get("commit_cooldown", true))
	if do_commit:
		commit_vendetta_ambush_cooldown(player, now_season)
	var scout_guard: bool = bool(opts.get("scout_guard", false))
	var th_val: float = float(opts.get("than_hon", player.thien_phu.get("than_hon", 0.0)))
	var th_thr: float = float(opts.get("perception_detect_threshold", 85.0))
	var high_perception: bool = th_val >= th_thr
	var detected_early: bool = alarm_prot or bool(comp_guard.active) or scout_guard or high_perception
	return {
		"triggered": true,
		"avenger_id": str(chosen.id),
		"avenger_name": str(chosen.get("name", chosen.id)),
		"avenger_max": avenger_max,
		"detected_early": detected_early,
		"alarm_protected": alarm_prot,
		"companion_guarded": bool(comp_guard.active),
		"high_perception": high_perception,
		"cooldown_committed": do_commit,
		"chance": base_p,
		"reason": "vendetta_ambush",
		"line": "%s tracks you down in %s to settle a blood feud!" % [
			str(chosen.get("name", chosen.id)), str(db.peek_record("places", place_id).get("name", place_id))
		],
	}


## Evaluates whether a living grateful ally (owed debt/gratitude to [param player]) sends timely regional aid,
## respecting `gratitude_max` from `npc_relationships.json`.
static func evaluate_gratitude_aid(
	gd: GameData, db: WorldDB, player: Character, place_id: String, now_season: int
) -> Dictionary:
	var none := {"triggered": false, "helper_id": "", "helper_name": "", "gratitude_max": 0}
	if gd == null or db == null or player == null or place_id == "":
		return none
	var c_cfg: Dictionary = cfg(gd)
	var g_max: int = maxi(0, int(c_cfg.get("gratitude_max", 1)))
	none["gratitude_max"] = g_max
	if g_max <= 0:
		return none
	var cd_until: int = int(player.interaction_flags.get("gratitude_aid_cooldown_until", -999999))
	if now_season < cd_until:
		return none
	var pl_reg: String = str(db.peek_record("places", place_id).get("region_id", ""))
	var candidates: Array = []
	for raw_rec in db.ties_of(player.id):
		if not (raw_rec is Dictionary):
			continue
		var rec: Dictionary = raw_rec as Dictionary
		var debt: Dictionary = Dictionary(rec.get("debt", {}))
		if debt.is_empty():
			continue
		var oid: String = _other(rec, player.id)
		if oid == "":
			continue
		# Canonical write_debt schema: {debtor: oid, s: hundredths, set: season, cause: ...}.
		# Also honor legacy {creditor/to: player.id} fixtures when debtor is absent.
		var owes_player: bool = false
		if debt.has("debtor"):
			owes_player = (
				str(debt.get("debtor", "")) == oid
				and (debt_s(c_cfg, rec, now_season) > 0 if debt.has("s") else true)
			)
		else:
			owes_player = str(debt.get("creditor", "")) == player.id or str(debt.get("to", "")) == player.id
		if not owes_player:
			continue
		var other: Dictionary = db.peek_record("people", oid)
		if other.is_empty() or not bool(other.get("alive", false)) or bool(other.get("is_beast", false)):
			continue
		var o_loc: String = str(other.get("location_id", ""))
		var o_reg: String = str(db.peek_record("places", o_loc).get("region_id", "")) if o_loc != "" else ""
		if pl_reg != "" and o_reg != pl_reg:
			continue
		candidates.append(other)
	if candidates.is_empty():
		return none
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var chosen: Dictionary = candidates[0] as Dictionary
	var hid: String = str(chosen.get("id", ""))
	var hname: String = str(chosen.get("name", hid))
	player.interaction_flags["gratitude_aid_cooldown_until"] = now_season + 8
	return {
		"triggered": true,
		"helper_id": hid,
		"helper_name": hname,
		"gratitude_max": g_max,
		"line": "%s sends word out of gratitude, warning you of local dangers." % hname,
	}
