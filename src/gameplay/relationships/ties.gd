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
const DAO_LU_CELIBATE_ELDER_RANKS := [
	"tong_chu",
	"truong_lao",
	"thai_thuong",
	"pho_tong",
	"pho_tong_chu",
	"retired_head",
	"khach_khanh",
]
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
	"evicted": "evicted",
	"betrayed": "betrayal",
	"repaid": "debt_repaid",
	"parted": "parted"
}


## The data file's values.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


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
	return (
		0
		if part.is_empty()
		else maxi(0, int(part.get("s", 0)) - int(c.rate[rate_key]) * maxi(0, season - int(part.get("set", season))))
	)


## The current strength (hundredths) of the soft kind held by [param holder] on [param rec] (enmity per direction;
## friend and rival shared), 0 when absent or faded.
static func soft_s(c: Dictionary, rec: Dictionary, holder: String, season: int) -> int:
	var soft: Dictionary = rec.get("soft", {})
	if soft.is_empty():
		return 0
	return (
		s_now(c, "enmity", soft.get("dir", {}).get(holder, {}), season)
		if str(soft.kind) == "enmity"
		else s_now(c, str(soft.kind), soft, season)
	)


## Rule 1's record-level strength of the soft kind: the larger direction (hundredths).
static func soft_level(c: Dictionary, rec: Dictionary, season: int) -> int:
	return maxi(soft_s(c, rec, str(rec.a), season), soft_s(c, rec, str(rec.b), season))


## The current debt strength (hundredths), 0 when absent or faded.
static func debt_s(c: Dictionary, rec: Dictionary, season: int) -> int:
	return s_now(c, "debt", rec.get("debt", {}), season)


## Whether [param rec] counts as pinned for caps and eviction (a pinned kind, a blood feud, or a favour owed, rule 7).
static func is_pinned(rec: Dictionary) -> bool:
	return (
		not Dictionary(rec.get("pin", {})).is_empty()
		or not Dictionary(rec.get("feud", {})).is_empty()
		or str(rec.get("favour", "")) != ""
	)


## Formula A: the tie term of [param a]'s opinion of [param b] at [param season]. The largest positive pinned weight,
## plus a blood feud a holds toward b, plus a's soft kind and the debt at their current strengths. 0 with no record.
static func tie_value(gd: GameData, db: WorldDB, a: String, b: String, season: int) -> float:
	return float(_parts(gd, db, a, b, season).total)


static func _parts(gd: GameData, db: WorldDB, a: String, b: String, season: int) -> Dictionary:
	var rec: Dictionary = db.tie_between(a, b)
	if rec.is_empty():
		return {"total": 0.0, "enmity": 0.0}
	var c: Dictionary = cfg(gd)
	var best: float = 0.0
	for k in rec.get("pin", {}):
		best = maxf(best, float(c.pin.get(k, 0)))
	var feud: float = float(c.feud) if Dictionary(rec.get("feud", {})).has(a) else 0.0
	var soft: Dictionary = rec.get("soft", {})
	var sv: float = (
		float(c.soft.get(str(soft.kind), 0)) * float(soft_s(c, rec, a, season)) / 10000.0
		if not soft.is_empty()
		else 0.0
	)
	var debt: Dictionary = rec.get("debt", {})
	var ds: int = debt_s(c, rec, season)
	var dv: float = (
		(float(c.debt.debtor if str(debt.debtor) == a else c.debt.creditor) * float(ds) / 10000.0) if ds > 0 else 0.0
	)
	return {"total": best + feud + sv + dv, "enmity": feud + (sv if str(soft.get("kind", "")) == "enmity" else 0.0)}


## The feud plus soft enmity part of a -> b (F3 takes min(Grudge target, this) for the same person, Formula A).
static func enmity_value(gd: GameData, db: WorldDB, a: String, b: String, season: int) -> float:
	return float(_parts(gd, db, a, b, season).enmity)


## Whether [param a] and [param b] hold pinned kind [param kind] (su_do in either direction).
static func has_pin(db: WorldDB, a: String, b: String, kind: String) -> bool:
	return Dictionary(db.tie_between(a, b).get("pin", {})).has(kind)


## Whether [param pid] currently holds at least one pinned tie of [param kind] in [param db]
## (defaulting to living partners only so ended/deceased spouses do not count as active).
static func has_kind(db: WorldDB, pid: String, kind: String, living_only: bool = true) -> bool:
	if db == null or pid == "" or kind == "":
		return false
	for rec in db.ties_of(pid):
		if Dictionary(rec.get("pin", {})).has(kind):
			if not living_only:
				return true
			var other: String = _other(rec, pid)
			if bool(db.peek_record("people", other).get("alive", false)):
				return true
	return false


## The living đạo lữ partner id of [param pid] by the store, or "".
static func dao_lu_of(db: WorldDB, pid: String) -> String:
	if db == null or pid == "":
		return ""
	for rec in db.ties_of(pid):
		if Dictionary(rec.get("pin", {})).has("dao_lu"):
			var other: String = _other(rec, pid)
			if other != "" and bool(db.peek_record("people", other).get("alive", false)):
				return other
	return ""


## The living master of [param disciple_id] by the store, or "".
static func master_of(db: WorldDB, disciple_id: String) -> String:
	for rec in db.ties_of(disciple_id):
		var m: String = str(rec.get("pin", {}).get("su_do", ""))
		if m != "" and m != disciple_id and bool(db.peek_record("people", m).get("alive", false)):
			return m
	return ""


## Rule 6: whether [param pid] is notable now (fixed cast, sect head or elder, Nguyên Anh or higher, on the player's
## met list, or the player). Computed, never stored.
static func notable(_gd: GameData, db: WorldDB, pid: String) -> bool:
	var p: Dictionary = db.peek_record("people", pid)
	if p.is_empty():
		return false
	if (
		bool(p.get("is_player", false))
		or str(p.get("cast_key", "")) != ""
		or int(p.get("realm_index", 0)) >= 3
		or str(p.get("sect_rank", "")) in ["truong_lao", "tong_chu", "thai_thuong", "retired_head", "khach_khanh"]
		or str(p.get("authored_rank", "")) in ["truong_lao", "tong_chu", "thai_thuong", "retired_head", "khach_khanh"]
	):
		return true
	return met_list(db).has(pid)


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
	var c: Dictionary = cfg(gd)
	return int(c.cap_notable if notable(gd, db, pid) else c.cap_ordinary)


static func _soft_limit_from(c: Dictionary, is_not: bool, pinned: int) -> int:
	return maxi(
		int(c.soft_reserve["notable" if is_not else "ordinary"]),
		int(c.cap_notable if is_not else c.cap_ordinary) - pinned
	)


## Rule 5: [param pid]'s soft-only limit, max(soft_reserve, cap − pinned records).
static func soft_limit(gd: GameData, db: WorldDB, pid: String) -> int:
	var pinned: int = 0
	for r in db.ties_of_any(pid):
		if is_pinned(r):
			pinned += 1
	return _soft_limit_from(cfg(gd), notable(gd, db, pid), pinned)


## The soft-only records that count on [param pid]'s side (an outside_cap record does not count there, rule 7).
static func soft_only(db: WorldDB, pid: String) -> Array:
	var out: Array = []
	for r in db.ties_of_any(pid):
		if not is_pinned(r) and str(r.get("outside_cap", "")) != pid:
			out.append(r)
	return out


## Rule 7's eviction strength of a soft-only record: the larger of its soft kind's and debt's current strengths.
static func evict_s(c: Dictionary, rec: Dictionary, season: int) -> int:
	return maxi(soft_level(c, rec, season), debt_s(c, rec, season))


## Rule 7: the records [param pid] must evict to take a new soft-only record entering at [param entry] hundredths,
## weakest first (older set season, then lower partner id), each strictly weaker than the entry; null when it cannot
## make room. [] when there is a free slot.
static func room(gd: GameData, db: WorldDB, pid: String, entry: int, season: int) -> Variant:
	var c: Dictionary = cfg(gd)
	var mine: Array = []
	var pinned: int = 0
	for r in db.ties_of_any(pid):
		if is_pinned(r):
			pinned += 1
		elif str(r.get("outside_cap", "")) != pid:
			mine.append(r)
	var need: int = mine.size() - (_soft_limit_from(c, notable(gd, db, pid), pinned) - 1)
	if need <= 0:
		return []
	var cands: Array = []
	cands.resize(mine.size())
	for i in mine.size():
		var r: Dictionary = mine[i]
		cands[i] = [evict_s(c, r, season), _set_of(r), _other(r, pid), r]
	cands.sort_custom(
		func(x, y): return x[0] < y[0] or (x[0] == y[0] and (x[1] < y[1] or (x[1] == y[1] and str(x[2]) < str(y[2]))))
	)
	var out: Array = []
	for cd in cands:
		if out.size() >= need:
			break
		if int(cd[0]) >= entry:
			return null
		out.append(cd[3])
	return out if out.size() >= need else null


static func _make_room(
	gd: GameData, db: WorldDB, a: String, b: String, entry: int, season: int, outside_cap_b: bool = false
) -> Variant:
	var ra: Variant = room(gd, db, a, entry, season)
	var rb: Variant = [] if outside_cap_b else room(gd, db, b, entry, season)
	if ra == null or rb == null:
		return null
	var evicted: Array = []
	for r in Array(ra) + Array(rb):
		if not evicted.has(str(r.id)):
			evicted.append(str(r.id))
			end_record(gd, db, r, "evicted", season)
	return evicted


static func _set_of(rec: Dictionary) -> int:
	var s: int = -1
	var soft: Dictionary = rec.get("soft", {})
	if not soft.is_empty():
		if str(soft.kind) == "enmity":
			for h in soft.get("dir", {}):
				s = maxi(s, int(soft.dir[h].get("set", -1)))
		else:
			s = int(soft.get("set", -1))
	if not Dictionary(rec.get("debt", {})).is_empty():
		s = maxi(s, int(rec.debt.get("set", -1)))
	return s


static func _other(rec: Dictionary, pid: String) -> String:
	return str(rec.b) if str(rec.a) == pid else str(rec.a)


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
		Dictionary(rec.get("pin", {})).is_empty()
		and Dictionary(rec.get("feud", {})).is_empty()
		and Dictionary(rec.get("soft", {})).is_empty()
		and Dictionary(rec.get("debt", {})).is_empty()
		and str(rec.get("favour", "")) == ""
	)


static func _drop_if_empty(db: WorldDB, rec: Dictionary) -> void:
	if is_empty_record(rec) and str(rec.get("id", "")) != "":
		db.remove(TABLE, str(rec.id))


static func _sync_married_status(db: WorldDB, a: String, b: String) -> void:
	if db == null:
		return
	for pid in [a, b]:
		if pid == "":
			continue
		var rec: Dictionary = db.get_record("people", pid)
		if not rec.is_empty():
			rec["marital_status"] = "married"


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
		if (
			has_pin(db, a, b, "su_do")
			or str(pa.get("master_id", "")) == b
			or str(pb.get("master_id", "")) == a
			or master_of(db, a) == b
			or master_of(db, b) == a
		):
			return {
				"ok": false,
				"already_spouses": false,
				"reason": "master and disciple cannot become đạo lữ",
				"code": "su_do",
			}
	# Existing identical living pair: idempotent success without double-pinning.
	if has_pin(db, a, b, "dao_lu"):
		if pa_alive and pb_alive:
			_sync_married_status(db, a, b)
		return {"ok": true, "already_spouses": true, "reason": "", "code": ""}
	# Competing living dao_lu on either side.
	for who in [a, b]:
		for r in db.ties_of(who):
			var o: String = _other(r, who)
			if (
				Dictionary(r.get("pin", {})).has("dao_lu")
				and o != (b if who == a else a)
				and bool(db.peek_record("people", o).get("alive", false))
			):
				return {
					"ok": false,
					"already_spouses": false,
					"reason": "already has a living đạo lữ",
					"code": "married",
				}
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
	if a == b or not kind in PINNED:
		return {"ok": false, "reason": "bad tie"}
	if kind == "dao_lu":
		return pin_dao_lu(gd, db, a, b, _season, authored, {"allow_taboo": allow_taboo})
	var pa: Dictionary = db.peek_record("people", a)
	var pb: Dictionary = db.peek_record("people", b)
	if kind == "companion" and not (bool(pa.get("is_player", false)) or bool(pb.get("is_player", false))):
		return {"ok": false, "reason": "a companion is the player's"}
	if kind in ["ket_nghia", "dao_lu"] and not authored and not (notable(gd, db, a) or notable(gd, db, b)):
		return {"ok": false, "reason": "kết nghĩa and đạo lữ need a notable person"}
	if kind == "su_do":
		var m: String = master_of(db, b)
		if m != "" and m != a:
			return {"ok": false, "reason": "the disciple has a living master"}
	var rec: Dictionary = _record(db, a, b)
	var updated: Dictionary = rec.duplicate(false)
	var new_pin: Dictionary = (rec.get("pin", {}) as Dictionary).duplicate(false)
	new_pin[kind] = a if kind == "su_do" else true
	updated["pin"] = new_pin
	updated["outside_cap"] = ""
	_store(db, updated)
	return {"ok": true, "reason": ""}


## The one writer of sư đồ (rule 2): the tie and the disciple's `master_id` together, so the two never disagree.
## Returns add_pinned's result.
static func set_master(gd: GameData, db: WorldDB, disciple_id: String, master_id: String, season: int) -> Dictionary:
	if master_id == "" or disciple_id == "":
		return {"ok": false, "reason": "no master"}
	var alive: bool = bool(db.peek_record("people", master_id).get("alive", true))
	var r: Dictionary = (
		add_pinned(gd, db, master_id, disciple_id, "su_do", season, true) if enabled(gd) and alive else {"ok": true}
	)
	if bool(r.ok):
		var d: Dictionary = db.get_record("people", disciple_id)
		if not d.is_empty():
			d["master_id"] = master_id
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
	for p in db.living():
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
	gd: GameData,
	db: WorldDB,
	holder: String,
	other: String,
	kind: String,
	delta: int,
	season: int,
	opts: Dictionary = {}
) -> Dictionary:
	if holder == other or not kind in SOFT:
		return {"ok": false, "reason": "bad tie", "evicted": []}
	var c: Dictionary = cfg(gd)
	var rec: Dictionary = _record(db, holder, other)
	if kind == "enmity" and Dictionary(rec.get("feud", {})).has(holder):
		return {"ok": false, "reason": "the feud already carries it", "evicted": []}
	var soft: Dictionary = rec.get("soft", {})
	var cur_kind: String = str(soft.get("kind", ""))
	var cur: int = soft_s(c, rec, holder, season) if cur_kind == kind else 0
	var level: int = soft_level(c, rec, season)
	var cause: Dictionary = opts.get("cause", {})
	if cur_kind != "" and cur_kind != kind and level > 0:
		if not bool(opts.get("deed", false)) and 100 * delta <= level:
			return {"ok": false, "reason": "a stronger soft kind holds", "evicted": []}
		end_part(db, rec, cur_kind, "replaced", season, soft.get("cause", {}) if cur_kind != "enmity" else {})
	var new_s: int
	if cur_kind == kind and cur > 0:
		new_s = maxi(cur, 100 * delta) if bool(opts.get("floor", false)) else clampi(cur + 100 * delta, 0, 10000)
	else:
		if delta <= 0:
			return {"ok": false, "reason": "nothing to weaken", "evicted": []}
		new_s = clampi(100 * delta, 0, 10000)
	var evicted: Array = []
	var out_cap: bool = bool(opts.get("outside_cap", false))
	if str(rec.get("id", "")) == "" and new_s > 0 and not bool(opts.get("force", false)):
		var ev_v: Variant = _make_room(gd, db, holder, other, new_s, season, out_cap)
		if ev_v == null:
			return {"ok": false, "reason": "no room", "evicted": []}
		evicted = ev_v as Array
		if out_cap:
			rec["outside_cap"] = other
	elif str(rec.get("outside_cap", "")) != "" and not out_cap:
		rec["outside_cap"] = ""
	if new_s <= 0:
		_clear_soft(rec, holder)
	elif kind == "enmity":
		if cur_kind != "enmity":
			rec["soft"] = {"kind": "enmity", "dir": {}}
		var keep_cause: Dictionary = rec.soft.dir.get(holder, {}).get("cause", {}) if cur > 0 else {}
		rec.soft.dir[holder] = {"s": new_s, "set": season, "cause": keep_cause if cause.is_empty() else cause}
	else:
		var keep: Dictionary = soft.get("cause", {}) if cur_kind == kind and cur > 0 else {}
		rec["soft"] = {"kind": kind, "s": new_s, "set": season, "cause": keep if cause.is_empty() else cause}
	if is_empty_record(rec):
		_drop_if_empty(db, rec)
	else:
		_store(db, rec)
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
	var cur: int = debt_s(cfg(gd), rec, season)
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
		var ev_v: Variant = _make_room(gd, db, debtor, creditor, new_s, season, false)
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
	var c: Dictionary = cfg(gd)
	var n: int = 0
	for rec in db.ties_of(pid):
		var soft: Dictionary = rec.get("soft", {})
		var faded: Array = []
		if not soft.is_empty():
			if str(soft.kind) == "enmity":
				for h in Dictionary(soft.dir).keys():
					if soft_s(c, rec, str(h), season) <= 0:
						faded.append(["enmity:%s" % h, soft.dir[h].get("cause", {})])
						soft.dir.erase(h)
				if Dictionary(soft.dir).is_empty():
					rec["soft"] = {}
			elif soft_s(c, rec, str(rec.a), season) <= 0:
				faded.append([str(soft.kind), soft.get("cause", {})])
				rec["soft"] = {}
		if not Dictionary(rec.get("debt", {})).is_empty() and debt_s(c, rec, season) <= 0:
			faded.append(["debt", rec.debt.get("cause", {})])
			rec["debt"] = {}
		n += faded.size()
		if faded.is_empty():
			continue
		if is_empty_record(rec):
			end_record(gd, db, rec, "faded", season)
		else:
			for f in faded:
				end_part(db, rec, str(f[0]), "faded", season, f[1])
			db.put(TABLE, rec)
	return n


## Rule 1b: one part of record [param rec] ended for [param reason] while the record lives on ([param part]: a pinned
## kind, a soft kind ("enmity:<holder>" for one direction), "debt" or "feud:<holder>"): a `tie_end` log entry with the
## reason, its news kind and the part's old cause. Removes nothing (the caller has).
static func _person_name(db: WorldDB, pid: String) -> String:
	var rec: Dictionary = db.peek_record("people", pid)
	return str(rec.get("name", pid)) if not rec.is_empty() else pid


static func end_part(
	db: WorldDB, rec: Dictionary, part: String, reason: String, season: int, cause: Dictionary = {}
) -> void:
	if str(rec.get("id", "")) == "":
		return
	var aid: String = str(rec.a)
	var bid: String = str(rec.b)
	db.log_event(
		int(season / 4),
		season % 4,
		"tie_end",
		"",
		[aid, bid],
		[],
		[],
		{
			"reason": reason,
			"news": str(NEWS.get(reason, "")),
			"part": part,
			"causes": [cause],
			"death": {},
			"pin": [],
			"text_key": "history.tie_end_part",
			"text_params": {
				"a": _person_name(db, aid),
				"b": _person_name(db, bid),
				"part": part,
				"reason": reason,
			},
		}
	)


## Ends record [param rec] for [param reason] (rule 1b's table): removes it and writes a `tie_end` log entry with the
## reason and the old parts' causes. [param death] is the ending death's payload, when a death ends it.
static func end_record(
	_gd: GameData, db: WorldDB, rec: Dictionary, reason: String, season: int, death: Dictionary = {}
) -> void:
	if str(rec.get("id", "")) == "":
		return
	var causes: Array = []
	for h in rec.get("feud", {}):
		causes.append(rec.feud[h].get("cause", {}))
	var soft: Dictionary = rec.get("soft", {})
	if not soft.is_empty():
		if str(soft.kind) == "enmity":
			for h in soft.get("dir", {}):
				causes.append(soft.dir[h].get("cause", {}))
		else:
			causes.append(soft.get("cause", {}))
	if not Dictionary(rec.get("debt", {})).is_empty():
		causes.append(rec.debt.get("cause", {}))
	db.remove(TABLE, str(rec.id))
	var aid: String = str(rec.a)
	var bid: String = str(rec.b)
	db.log_event(
		int(season / 4),
		season % 4,
		"tie_end",
		"",
		[aid, bid],
		[],
		[],
		{
			"reason": reason,
			"news": str(NEWS.get(reason, "")),
			"causes": causes,
			"death": death,
			"pin": Dictionary(rec.get("pin", {})).keys(),
			"text_key": "history.tie_end",
			"text_params": {
				"a": _person_name(db, aid),
				"b": _person_name(db, bid),
				"reason": reason,
			},
		}
	)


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
