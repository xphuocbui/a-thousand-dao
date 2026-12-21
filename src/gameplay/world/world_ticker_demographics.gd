extends RefCounted
## NPC death/succession, seasonal intake/sect admission, settled-place weighting,
## and tick chronicle logging for [WorldTicker].

const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")
const _QCommon = preload("res://src/gameplay/session/query_common.gd")
const _CastLifeEngine = preload("res://src/gameplay/world/cast_life_engine.gd")

## Default seasons per year fallback when cultivation_rules does not override it.
const SEASONS_PER_YEAR := 4
## Fallback procedural mid-life marriage continuity parameters (overridden by `world_generation.json:marriage`).
const PROC_MARRIAGE_MIN_AGE := 18.0
const PROC_MARRIAGE_MAX_PER_YEAR := 6
const PROC_MARRIAGE_TARGET_SHARE := 0.30
const PROC_MARRIAGE_MAX_AGE_GAP := 45.0
const PROC_MARRIAGE_MAX_REALM_GAP := 1
const _MARITAL_BLOCKED := ["married", "vowed", "vowed_widow", "solitary"]
const _MARITAL_BLOCKED_SET := {"married": true, "vowed": true, "vowed_widow": true, "solitary": true}
const _STORY_DL_PROTECTED_KEYS := {
	"to_cam_loan": true,
	"ve_tinh_han": true,
	"tan_tuyet_cam": true,
	"hua_thanh_dao": true,
	"tieu_lac_anh": true,
	"tham_tich_vu": true,
	"bach_ngung_lo": true,
	"tham_chieu_anh": true,
	"do_thanh_tieu": true,
	"trieu_xich_ha": true,
	"vuong_kim_tri": true,
	"ninh_da_dang": true,
	"to_ngan_tuyet": true,
	"chu_hoa_linh": true,
	"diep_hoang_ha": true,
	"nguyet_thanh_tra": true,
}
## Static baseline of all 24 cast actors participating in `cast_life_events.json` `courtship_arcs`
## (also merged dynamically from `cast_life_events.json` at runtime so future arcs stay protected).
const _COURTSHIP_ARC_PROTECTED_KEYS := {
	"bach_ngung_lo": true,
	"cung_hoang_tinh": true,
	"diep_suong_ngai": true,
	"dinh_pha_son": true,
	"do_tieu_lien": true,
	"du_nguyet_giam": true,
	"hang_tinh_sa": true,
	"ho_dang_son": true,
	"khuong_truc_kiem": true,
	"luu_tung_nhai": true,
	"ly_khe_thu": true,
	"mac_tam_phong": true,
	"me_dien_nhi": true,
	"moc_tinh_hoai": true,
	"phan_kinh_dao": true,
	"ta_quy_yen": true,
	"tham_chieu_anh": true,
	"thang_vo_ta": true,
	"thuy_van_trieu": true,
	"tieu_lac_anh": true,
	"tong_mac_tinh": true,
	"trieu_xich_ha": true,
	"van_thanh_le": true,
	"van_to_khanh": true,
}

## Target wild Spirit Beast population bounds for [method replenish_wild_beasts] (FP-54).
const WILD_BEAST_TARGET := 48
const WILD_BEAST_CAP := 60
const WILD_BEAST_MAX_PER_PASS := 4
const WILD_BEAST_MIN_PLACES := 20
const WILD_PLACE_KINDS := [
	"beast_lair",
	"forest",
	"volcano",
	"ruin",
	"mine",
	"spirit_vein",
	"lava_vent",
	"hot_spring",
	"gorge",
	"peak",
	"lightning_wood",
	"lake",
	"island",
]
const WILD_PLACE_PREFERRED := ["beast_lair", "forest", "volcano", "ruin"]

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var player: Character = null
var ratings: RatingService = null
var tick_player_id: String = ""
var tick_met_set: Dictionary = {}
var tick_year: int = 0
var in_tick: bool = false
var tick_active_consignors: Variant = null
var _wild_beasts_dirty: bool = false
static var settled_cache: Dictionary = {}


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator) -> void:
	_gd = gd
	_db = db
	_builds = builds


## Marks the start of a tick pass for auction death-cleanup and news-filtering caches.
func begin_tick(player_id: String, met_set: Dictionary, year: int = 0) -> void:
	tick_player_id = player_id
	tick_met_set = met_set
	tick_year = year
	in_tick = true
	tick_active_consignors = null


## Clears transient per-tick filters at the end of a tick pass.
func end_tick() -> void:
	tick_player_id = ""
	tick_met_set = {}
	tick_year = 0
	in_tick = false
	tick_active_consignors = null


func _current_world_year() -> int:
	if in_tick and tick_year > 0:
		return tick_year
	var spy: int = (
		maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", SEASONS_PER_YEAR)))
		if _gd != null
		else SEASONS_PER_YEAR
	)
	if _db != null:
		var now_s: int = Ties.now(_db)
		if now_s > 0:
			@warning_ignore("integer_division")
			return int(now_s / spy)
		var clk: Dictionary = _db.peek_record("world", "w_clock")
		if not clk.is_empty():
			if int(clk.get("year", 0)) > 0:
				return int(clk.get("year", 0))
			var clk_s: int = int(clk.get("season", 0))
			if clk_s > 0:
				@warning_ignore("integer_division")
				return int(clk_s / spy)
	if _gd != null:
		var wg: Dictionary = _gd.world_gen()
		if wg.has("start_year"):
			return int(wg.get("start_year", 1200))
	return 0


func _stamp_born_year(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	if rec.has("born_year") and int(rec.get("born_year", 0)) > 0:
		return
	var cur_year: int = _current_world_year()
	if cur_year > 0:
		rec["born_year"] = cur_year - int(floor(float(rec.get("age", 16.0))))


## Demographics helper `evict_db_cache` for [WorldTicker].
static func evict_db_cache(db_id: int) -> void:
	settled_cache.erase(db_id)


## Invalidates the cached settled-place distribution for [param db] (e.g. when a place is revealed).
static func invalidate_settled_cache(db: WorldDB) -> void:
	if db != null:
		settled_cache.erase(db.get_instance_id())


## Demographics helper `needs_auction_death_cleanup` for [WorldTicker].
func needs_auction_death_cleanup(pid_s: String) -> bool:
	if _db.has_claim_items(pid_s):
		return true
	if _db.count("auctions") == 0:
		return false
	if not in_tick:
		return true
	if tick_active_consignors == null:
		var cons := {}
		for raw_auc in _MarketAuctions._active_auctions(_db):
			if not (raw_auc is Dictionary):
				continue
			var auc: Dictionary = raw_auc as Dictionary
			var st: String = str(auc.get("status", ""))
			if st != "announced" and st != "open":
				continue
			var lots_v: Variant = auc.get("lots")
			if lots_v is Array:
				for raw_l in lots_v as Array:
					if raw_l is Dictionary and str((raw_l as Dictionary).get("status", "pending")) == "pending":
						var cid: String = str((raw_l as Dictionary).get("consignor_id", ""))
						if cid != "":
							cons[cid] = true
		tick_active_consignors = cons
	return (tick_active_consignors as Dictionary).has(pid_s)


## An NPC dies of old age: delegates to [method npc_death]. Returns the ids of the events logged.
func old_age_death(
	p: Dictionary,
	year: int,
	season: int,
	living_list: Variant = null,
	inh_idx: Variant = null,
	money_opt: MoneyLedger = null
) -> Array:
	return npc_death(
		p,
		year,
		season,
		"Thọ nguyên cạn kiệt",
		"old_age",
		"",
		"tick_death",
		{"a": p.id, "realm": _gd.realm(int(p.realm_index)).name, "realm_index": int(p.realm_index)},
		living_list,
		inh_idx,
		money_opt
	)


## An NPC dies of [param cause_key] (shown as [param cause]). Returns the ids of the events.
func npc_death(
	p: Dictionary,
	year: int,
	season: int,
	cause: String,
	cause_key: String,
	killer: String,
	text_id: String,
	args: Dictionary,
	living_list: Variant = null,
	inh_idx: Variant = null,
	money_opt: MoneyLedger = null
) -> Array:
	var texts: Dictionary = _gd.world_gen().history.texts
	var news: Array = []
	var pid_s: String = str(p.id)
	var is_beast_rec: bool = bool(p.get("is_beast", false))
	var prev_sid: String = str(p.get("sect_id", "")).strip_edges()
	var was_leader: bool = (
		not is_beast_rec and prev_sid != "" and str(_db.peek_record("sects", prev_sid).get("leader_id", "")) == pid_s
	)
	var death_place: String = str(p.get("location_id", ""))
	var heir: String = ""
	if not is_beast_rec and needs_auction_death_cleanup(pid_s):
		_MarketAuctions.on_person_death(_db, pid_s, null)
	_db.sync_purse(pid_s)
	p["estate_at_death"] = float(p.get("linh_thach", 0.0))
	if not is_beast_rec or float(p.get("linh_thach", 0.0)) > 0.0:
		heir = killer if killer != "" else Inheritance.heir_of(_db, _gd, p, living_list, inh_idx)
		if _db.count(WorldEconomy.TABLE) > 0:
			var defer_ht: bool = (
				not is_beast_rec
				and int(p.get("realm_index", 0)) >= 4
				and cause_key != "old_age"
				and _db.has_record("world", "w_meta")
			)
			WorldMoney.settle_death(
				_gd, _db, money_opt if money_opt != null else MoneyLedger.new(_db, player), p, heir, defer_ht
			)
	p["alive"] = false
	_db.mark_dead(pid_s)
	p["death_cause"] = cause
	p["death_year"] = year
	if is_beast_rec:
		_set_wild_beasts_dirty(true)
		var owner_id: String = str(p.get("owner_id", ""))
		if owner_id != "":
			var owner_rec: Dictionary = _db.get_record("people", owner_id)
			if not owner_rec.is_empty():
				var ob: Array = Array(owner_rec.get("beasts", []))
				if ob.has(pid_s):
					ob.erase(pid_s)
					owner_rec["beasts"] = ob
					_db.sync_purse(owner_id)
					_db.put("people", owner_rec)
		p["owner_id"] = ""
		p["is_natal"] = false
		p["bond_years"] = 0.0
	else:
		release_npc_beasts(p)
		BuildGenerator.clear_natal_bond(p)
	_db.put("people", p)
	if not is_beast_rec:
		DaoLineages.on_person_death(_db, pid_s, p)
	_bereave(p, year, season, cause_key, killer)
	InteractionService.on_npc_death(_db, pid_s, year, season)
	var death_eid: String = log_event(year, season, text_id, texts, args)
	news.append(death_eid)
	TieTick.enqueue(
		_db,
		{
			"kind": "death",
			"dead": pid_s,
			"killer": killer,
			"known": killer != "",
			"cause": cause_key,
			"place": death_place,
			"event": death_eid
		}
	)
	if not is_beast_rec:
		var moved_ids: Array = _db.items_on_death(p.id, death_place, killer, heir)
		for mid_v in moved_ids:
			var mid: String = str(mid_v)
			var it_after: Dictionary = _db.peek_record("items", mid)
			if it_after.is_empty():
				continue
			var new_owner: String = str(it_after.get("owner_id", ""))
			var prov_action: String = "lost"
			var new_holder: String = ""
			if killer != "" and new_owner == killer:
				prov_action = "looted"
				new_holder = killer
			elif heir != "" and new_owner == heir:
				prov_action = "inherited"
				new_holder = heir
			var prov_res: Dictionary = ItemFactory.record_provenance(
				_db,
				mid,
				prov_action,
				year,
				season,
				{
					"person_id": new_holder,
					"from_person_id": pid_s,
					"place_id": death_place,
					"cause_ref": death_eid,
				},
				prov_action != "lost"
			)
			var prov_eid: String = str(prov_res.get("event_id", ""))
			if prov_eid != "":
				news.append(prov_eid)
		var succ: String = _succeed_leader(p, living_list, inh_idx, MapChange.abs_season(year, season, _gd))
		if succ != "":
			news.append(log_event(year, season, "tick_succession", texts, {"a": succ, "b": p.id}))
		if was_leader or (succ != "" and prev_sid != ""):
			var succ_cause: String = cause_key if cause_key != "" else "death"
			var succ_eid: String = SectPolitics.record_sect_succession_change(
				_db, prev_sid, pid_s, succ, succ_cause, year, season, succ == "", death_eid
			)
			if succ_eid != "":
				news.append(succ_eid)
	return news


## Demographics helper `release_npc_beasts` for [WorldTicker].
func release_npc_beasts(dead_npc: Dictionary) -> void:
	_db.release_npc_beasts(dead_npc)


## Transitions any surviving living `dao_lu` spouse of [param dead] to `"vowed_widow"`
## (if elderly/aged) or `"widowed_open"` (if young/prime or player), recording `late_spouse`
## and `late_dao_lu`. Delegates to [method Families.apply_widow_transition].
static func apply_widow_transition(gd: GameData, db: WorldDB, dead: Dictionary) -> Array:
	return Families.apply_widow_transition(gd, db, dead)


func _bereave(dead: Dictionary, year: int, season: int, cause_key: String = "", killer: String = "") -> void:
	apply_widow_transition(_gd, _db, dead)
	var is_violent_kill: bool = killer != "" and (cause_key == "duel" or cause_key == "murder" or cause_key == "combat")
	for pid in TieTick.close_ties(_db, str(dead.id)).all:
		var spid: String = str(pid)
		var p: Dictionary = _db.get_record("people", spid)
		if bool(p.get("alive", false)):
			if is_violent_kill and spid != killer:
				grant(p, "grudge", year, season, killer)
			grant(p, "grieving", year, season)


## Demographics helper `grant` for [WorldTicker].
func grant(p: Dictionary, id: String, year: int, season: int, target: String = "") -> void:
	if _gd.registry.has_file(NpcTraits.FILE) and not bool(p.get("is_player", false)):
		var pid: String = str(p.get("id", ""))
		_db.sync_purse(pid)
		NpcTraits.grant(_gd, p, id, MapChange.abs_season(year, season), target, _db)
		_db.put("people", p)
		_db.mark_s2_dirty(pid)


## Public entry for sect leader succession when a player or NPC sect leader dies (Tick rule 9).
func settle_sect_leader(dead: Dictionary, season_idx: int = -1) -> String:
	var prev_sid: String = str(dead.get("sect_id", "")).strip_edges()
	var dead_id: String = str(dead.get("id", "")).strip_edges()
	var was_leader: bool = (
		prev_sid != "" and dead_id != "" and str(_db.peek_record("sects", prev_sid).get("leader_id", "")) == dead_id
	)
	var succ: String = _succeed_leader(dead, null, null, season_idx)
	if was_leader or (succ != "" and prev_sid != ""):
		var spy: int = (
			maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", SEASONS_PER_YEAR)))
			if _gd != null
			else SEASONS_PER_YEAR
		)
		@warning_ignore("integer_division")
		var y: int = int(season_idx / spy) if season_idx >= 0 else -1
		var s: int = posmod(season_idx, spy) if season_idx >= 0 else -1
		SectPolitics.record_sect_succession_change(
			_db, prev_sid, dead_id, succ, "death", y, s, succ == "", "settle_sect_leader"
		)
	return succ


## Public entry for bereaving close living ties of [param dead] before S8b removes the dead's ties.
func bereave_close_ties(dead: Dictionary, year: int, season: int) -> void:
	_bereave(dead, year, season)


## Resolves sect leader succession when [param dead] led a sect.
func succeed_leader(
	dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null, season_idx: int = -1
) -> String:
	return _succeed_leader(dead, living_list, inh_idx, season_idx)


func _succeed_leader(
	dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null, season_idx: int = -1
) -> String:
	return Inheritance.settle_sect_leader(_gd, _db, dead, living_list, inh_idx, season_idx)


func _parent_traits_for(parent: Dictionary, co_parent: Dictionary = {}) -> Array:
	var out: Array = [parent.get("npc_traits", {})]
	if not co_parent.is_empty():
		out.append(co_parent.get("npc_traits", {}))
	return out


func _enroll_newborn_blood_lineage(child_id: String, parent: Dictionary, co_parent: Dictionary = {}) -> void:
	if _db == null or child_id == "":
		return
	var w_rec: Dictionary = _db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec.is_empty() or not (w_rec.get("dao_lineages") is Dictionary):
		return
	var lineages: Dictionary = w_rec["dao_lineages"] as Dictionary
	if lineages.is_empty():
		return
	for par in [parent, co_parent]:
		if not (par is Dictionary) or (par as Dictionary).is_empty():
			continue
		var lid: String = str((par as Dictionary).get("dao_lineage_id", "")).strip_edges()
		if lid == "":
			continue
		var lin_v: Variant = lineages.get(lid, null)
		if lin_v is Dictionary and str((lin_v as Dictionary).get("kind", "")) == DaoLineages.KIND_BLOOD:
			DaoLineages.enroll_member(_db, lid, child_id)
			return


func _spawn_stub(
	rng: RandomNumberGenerator,
	stub: Dictionary,
	skip_pow: bool,
	idx: Dictionary,
	sect: Dictionary = {},
	master_id: String = ""
) -> Dictionary:
	var has_sect: bool = not sect.is_empty()
	var opts := {
		"realm_index": 0,
		"stage": 0,
		"age": 16.0,
		"sect_id": str(sect.id) if has_sect else "",
		"sect_rank": "ngoai_mon" if has_sect else "",
		"location_id": str(sect.get("hq_place_id", "")) if has_sect else str(stub.location_id),
		"birthplace": str(stub.birthplace),
		"linh_can": stub.linh_can,
		"take_linh_can": true,
		"skip_power": skip_pow,
		"thien_phu": stub.thien_phu,
	}
	if has_sect:
		opts["master_id"] = master_id
	var par_rec: Dictionary = stub.parent_rec as Dictionary
	var co_par: Dictionary = {}
	if not par_rec.is_empty():
		co_par = Families.eligible_co_parent(_gd, _db, par_rec, 16.0)
		opts["parent_traits"] = _parent_traits_for(par_rec, co_par)
	var pid: String = _builds.create_person(rng, opts)
	if has_sect:
		sect.members.append(pid)
	var rec: Dictionary = _db.get_record("people", pid)
	_stamp_born_year(rec)
	if not par_rec.is_empty():
		Families.link_with_spouse(_gd, _db, rec, par_rec, Ties.now(_db), false, idx, str(co_par.get("id", "")))
		_enroll_newborn_blood_lineage(pid, par_rec, co_par)
	return rec


static func _inc_realm_bucket(map: Dictionary, key: String, r_cnt: int, rl: int) -> void:
	var arr: Variant = map.get(key)
	if arr == null:
		arr = []
		(arr as Array).resize(r_cnt)
		(arr as Array).fill(0)
		map[key] = arr
	(arr as Array)[rl] = int((arr as Array)[rl]) + 1


## New cultivators (canh-gioi.md rule 12; Living World Tick rule 5 & Formulas D; Sects F21).
func intake(
	rng: RandomNumberGenerator,
	cultivators: int,
	place_region: Dictionary = {},
	heads_by_region: Dictionary = {},
	nonplayer_heads_by_region: Dictionary = {},
	region_pop_count: Dictionary = {},
	sect_realm_counts: Dictionary = {},
	living_opt: Array = [],
	prebuilt_fam: Dictionary = {}
) -> Array:
	var people: Dictionary = _gd.world_gen().people
	replenish_wild_beasts(false)
	var n: int = maxi(maxi(int(people.world_cultivators), int(people.world_cultivators_min)) - cultivators, 0)
	if n <= 0:
		return []
	var track_counts: bool = not place_region.is_empty()
	var skip_pow: bool = ratings != null and ratings.enabled()
	var share: float = float(Families.cfg(_gd).get("birth_share", 0.0))
	var idx: Dictionary = {}
	if share > 0.0:
		if not prebuilt_fam.is_empty():
			idx = Families.index_from_prebuilt(
				prebuilt_fam.kids, prebuilt_fam.eligible, float(prebuilt_fam.min_age), int(prebuilt_fam.cap)
			)
		else:
			var fam_src: Array = living_opt
			if (
				not fam_src.is_empty()
				and tick_player_id != ""
				and str(_db.peek_record("people", tick_player_id).get("parent_id", "")) != ""
			):
				fam_src = []
			idx = Families.index_star(_gd, _db, 16.0, fam_src)
	var settled_info: Dictionary = settled_places()
	var settled: Array = settled_info.places
	var settled_cum: PackedFloat64Array = settled_info.cum
	var settled_tot: float = float(settled_info.total)
	var master_cache: Dictionary = {}
	var pool: Array = []
	var all_born: Array = []
	for i in n:
		var parent: Dictionary = (
			Families.pick_parent(_gd, idx, "*", 16.0, "birth:%d:%d" % [Ties.now(_db), i])
			if (not idx.is_empty() and rng.randf() < share)
			else {}
		)
		if not parent.is_empty():
			var bp_id: String = str(parent.get("location_id", ""))
			var parent_place: Dictionary = _db.get_record("places", bp_id) if bp_id != "" else {}
			var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, parent_place))
			var psect: Dictionary = (
				_db.get_record("sects", str(parent.get("sect_id", ""))) if str(parent.get("sect_id", "")) != "" else {}
			)
			if not psect.is_empty() and str(psect.get("status", "active")) != "active":
				psect = {}
			if not psect.is_empty() and SectAdmission.admits_outer(_gd, psect, lc):
				var co_par_p: Dictionary = Families.eligible_co_parent(_gd, _db, parent, 16.0)
				var pid_p: String = (
					_builds
					. create_person(
						rng,
						{
							"realm_index": 0,
							"stage": 0,
							"age": 16.0,
							"sect_id": str(psect.id),
							"sect_rank": "ngoai_mon",
							"location_id": str(psect.hq_place_id),
							"birthplace": bp_id,
							"linh_can": lc,
							"take_linh_can": true,
							"skip_power": skip_pow,
							"master_id": SectEconomy.pick_master(_gd, _db, psect, 0, rng, master_cache),
							"parent_traits": _parent_traits_for(parent, co_par_p),
						}
					)
				)
				psect.members.append(pid_p)
				var rec_p: Dictionary = _db.get_record("people", pid_p)
				_stamp_born_year(rec_p)
				Families.link_with_spouse(
					_gd, _db, rec_p, parent, Ties.now(_db), false, idx, str(co_par_p.get("id", ""))
				)
				_enroll_newborn_blood_lineage(pid_p, parent, co_par_p)
				all_born.append(rec_p)
			else:
				pool.append(
					{
						"id": "stub_%06d" % i,
						"birthplace": bp_id,
						"location_id": bp_id,
						"linh_can": lc,
						"thien_phu": CharacterFactory.roll_thien_phu(_gd, rng),
						"parent_id": str(parent.get("id", "")),
						"parent_rec": parent
					}
				)
		else:
			var bp_rec: Dictionary = _weighted_place_cum(rng, settled, settled_cum, settled_tot)
			var bp_id: String = str(bp_rec.get("id", ""))
			pool.append(
				{
					"id": "stub_%06d" % i,
					"birthplace": bp_id,
					"location_id": bp_id,
					"linh_can": LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, bp_rec)),
					"thien_phu": CharacterFactory.roll_thien_phu(_gd, rng),
					"parent_id": "",
					"parent_rec": {}
				}
			)
	if not pool.is_empty():
		var active_sects: Array = []
		for s in _db.all("sects"):
			if str(s.get("status", "active")) == "active":
				active_sects.append(s)
		if not active_sects.is_empty():
			active_sects.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool:
					var ga: int = 0 if str(a.get("kind", "")) == "great" else 1
					var gb: int = 0 if str(b.get("kind", "")) == "great" else 1
					return ga < gb if ga != gb else str(a.id) < str(b.id)
			)
			var has_inv: bool = active_sects.any(func(s): return s.has("invested"))
			var claims: Dictionary = {}
			if has_inv:
				var living_count: Dictionary = {}
				if track_counts:
					for sid_k in sect_realm_counts:
						var lc_sum: int = 0
						for sc_cnt in sect_realm_counts[sid_k]:
							lc_sum += int(sc_cnt)
						living_count[sid_k] = lc_sum
					for rec_b in all_born:
						var bsid: String = str(rec_b.get("sect_id", ""))
						if bsid != "":
							living_count[bsid] = int(living_count.get(bsid, 0)) + 1
				else:
					for p in _db.living_raw():
						if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)):
							var sid: String = str(p.get("sect_id", ""))
							if sid != "":
								living_count[sid] = int(living_count.get(sid, 0)) + 1
				var demands: Dictionary = {}
				for s in active_sects:
					var sid: String = str(s.id)
					var st: String = str(s.get("state", "steady"))
					demands[sid] = (
						0
						if (st == "strained" or st == "collapsing")
						else SectEconomy.intake(_gd, _db, s, int(living_count.get(sid, 0)))
					)
				claims = allocate_claims(active_sects, demands, pool.size())
			else:
				var target_total: int = clampi(
					int(
						round(
							float(pool.size()) * float(ProgressionEdges.config(_gd).npc.get("intake_sect_share", 0.9))
						)
					),
					0,
					pool.size()
				)
				var demands: Dictionary = {}
				for s in active_sects:
					demands[str(s.id)] = maxi(target_total, 1)
				claims = allocate_claims(active_sects, demands, target_total)
			var cand_bp := {}
			var cand_kin := {}
			var sect_hq_prov := {}
			var sect_reg_set := {}
			for cp in pool:
				var cpid: String = str(cp.id)
				var bp_id_c: String = str(cp.get("birthplace", cp.get("location_id", "")))
				if bp_id_c != "":
					var bp_r: Dictionary = _db.get_record("places", bp_id_c)
					if not bp_r.is_empty():
						cand_bp[cpid] = bp_r
				var par_id_c: String = str(cp.get("parent_id", ""))
				if par_id_c != "":
					var par_r: Dictionary = _db.peek_record("people", par_id_c)
					if not par_r.is_empty():
						var ps1: String = str(par_r.get("sect_id", "")) if bool(par_r.get("alive", false)) else ""
						var ps2: String = ""
						var gp_id_c: String = str(par_r.get("parent_id", ""))
						if gp_id_c != "":
							var gp_r: Dictionary = _db.peek_record("people", gp_id_c)
							if not gp_r.is_empty() and bool(gp_r.get("alive", false)):
								ps2 = str(gp_r.get("sect_id", ""))
						if ps1 != "" or ps2 != "":
							cand_kin[cpid] = [ps1, ps2]
			for s in active_sects:
				var sid_s: String = str(s.id)
				if str(s.get("kind", "")) == "great":
					var rset := {}
					for r_id in Array(s.get("regions", [])):
						rset[str(r_id)] = true
					sect_reg_set[sid_s] = rset
				else:
					var hq_id_s: String = str(s.get("hq_place_id", ""))
					var hq_r: Dictionary = _db.get_record("places", hq_id_s) if hq_id_s != "" else {}
					sect_hq_prov[sid_s] = str(hq_r.get("province_id", "")) if not hq_r.is_empty() else ""
			var home_fn := func(sect: Dictionary, person: Dictionary) -> bool:
				var bp_v: Variant = cand_bp.get(str(person.id))
				if bp_v == null:
					return false
				var bp: Dictionary = bp_v as Dictionary
				var sid: String = str(sect.id)
				if str(sect.get("kind", "")) == "great":
					return (
						str(bp.get("territory", "")) == sid
						or (sect_reg_set[sid] as Dictionary).has(str(bp.get("region_id", "")))
					)
				if (
					str(bp.get("holder", "")) == sid
					or str(bp.get("sect_id", "")) == sid
					or str(bp.get("territory", "")) == sid
				):
					return true
				var hq_prov: String = str(sect_hq_prov.get(sid, ""))
				if hq_prov != "":
					return str(bp.get("province_id", "")) == hq_prov
				var lord_id: String = str(sect.get("lord_id", ""))
				if (
					lord_id != ""
					and str(bp.get("territory", "")) == lord_id
					and str(bp.get("region_id", "")) == str(sect.get("region_id", ""))
				):
					return true
				var s_reg: String = str(sect.get("region_id", ""))
				return s_reg != "" and str(bp.get("region_id", "")) == s_reg
			var kin_fn := func(sect: Dictionary, person: Dictionary) -> bool:
				var kv: Variant = cand_kin.get(str(person.id))
				if kv == null:
					return false
				var sid: String = str(sect.id)
				var ka: Array = kv as Array
				return ka[0] == sid or ka[1] == sid
			var res: Dictionary = SectAdmission.fill_claims(_gd, active_sects, claims, pool, home_fn, kin_fn)
			for s in active_sects:
				for stub in res.admitted.get(str(s.id), []):
					all_born.append(
						_spawn_stub(
							rng, stub, skip_pow, idx, s, SectEconomy.pick_master(_gd, _db, s, 0, rng, master_cache)
						)
					)
			for stub in res.loose:
				all_born.append(_spawn_stub(rng, stub, skip_pow, idx))
		else:
			for stub in pool:
				all_born.append(_spawn_stub(rng, stub, skip_pow, idx))
	if track_counts:
		var r_cnt_in: int = maxi(1, _gd.realms().size())
		var max_rl_in: int = r_cnt_in - 1
		for rec_b in all_born:
			var brl: int = clampi(int(rec_b.get("realm_index", 0)), 0, max_rl_in)
			var brid: String = str(place_region.get(str(rec_b.get("location_id", "")), ""))
			if brid != "":
				_inc_realm_bucket(heads_by_region, brid, r_cnt_in, brl)
				_inc_realm_bucket(nonplayer_heads_by_region, brid, r_cnt_in, brl)
				region_pop_count[brid] = int(region_pop_count.get(brid, 0)) + 1
			var bsid: String = str(rec_b.get("sect_id", ""))
			if bsid != "":
				_inc_realm_bucket(sect_realm_counts, bsid, r_cnt_in, brl)
	return all_born


func _is_wild_beasts_dirty() -> bool:
	if _wild_beasts_dirty:
		return true
	if _db != null and _db.has_record("world", "w_meta"):
		return bool(_db.get_record("world", "w_meta").get("wild_beasts_dirty", false))
	return false


func _set_wild_beasts_dirty(dirty: bool) -> void:
	_wild_beasts_dirty = dirty
	if _db != null and _db.has_record("world", "w_meta"):
		var meta_rec: Dictionary = _db.get_record("world", "w_meta")
		if bool(meta_rec.get("wild_beasts_dirty", false)) != dirty:
			meta_rec["wild_beasts_dirty"] = dirty
			_db.put("world", meta_rec)


## Deterministic wild Spirit Beast replenishment pass (FP-54): keeps living wild beasts gently
## replenished toward [constant WILD_BEAST_TARGET] (~40-60 across the continent) so the wild
## ecosystem never depletes to 0 over multi-century or multi-generation runs. Uses its own keyed
## RNG so it never perturbs the cultivator intake RNG stream. Returns newly spawned beast records.
func replenish_wild_beasts(force_check: bool = false, target_count: int = WILD_BEAST_TARGET) -> Array:
	if _db == null or _gd == null or _builds == null:
		return []
	var now_s: int = Ties.now(_db)
	if not force_check:
		if _db.count("places") < WILD_BEAST_MIN_PLACES:
			return []
		if not _is_wild_beasts_dirty() and (now_s % 4) != 0:
			return []
	_set_wild_beasts_dirty(false)
	var cap: int = mini(maxi(target_count, 0), WILD_BEAST_CAP)
	if cap <= 0:
		return []
	var wild_count: int = 0
	for p in _db.living_raw():
		if bool(p.get("alive", false)) and bool(p.get("is_beast", false)) and str(p.get("owner_id", "")) == "":
			wild_count += 1
	var deficit: int = cap - wild_count
	if deficit <= 0:
		return []
	var to_spawn: int = mini(deficit, WILD_BEAST_MAX_PER_PASS)
	var wild_places: Array = []
	var wild_weights: Array = []
	for pl in _db.all("places"):
		if bool(pl.get("hidden", false)):
			continue
		var pk: String = str(pl.get("kind", pl.get("type", "")))
		if pk in WILD_PLACE_KINDS:
			wild_places.append(pl)
			wild_weights.append(2.0 if pk in WILD_PLACE_PREFERRED else 1.0)
	if wild_places.is_empty():
		for pl in _db.all("places"):
			if not bool(pl.get("hidden", false)):
				wild_places.append(pl)
				wild_weights.append(1.0)
	if wild_places.is_empty():
		return []
	wild_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	wild_weights.resize(wild_places.size())
	for wi in wild_places.size():
		var wpk: String = str((wild_places[wi] as Dictionary).get("kind", (wild_places[wi] as Dictionary).get("type", "")))
		wild_weights[wi] = 2.0 if wpk in WILD_PLACE_PREFERRED else 1.0

	var beast_cfg: Dictionary = _gd.file("creatures_linh_thu") if _gd.registry.has_file("creatures_linh_thu") else {}
	var fam_dict: Dictionary = Dictionary(beast_cfg.get("beast_families", {}))
	var fam_ids: Array = fam_dict.keys()
	fam_ids.sort()
	var beast_lifespans: Array = Array(beast_cfg.get("beast_lifespan", [150, 300, 650, 1400, 2600]))
	var max_realm: int = maxi(0, mini(3, _gd.realms().size() - 1))
	var skip_pow: bool = ratings != null and ratings.enabled()

	var world_seed_s: String = (
		str(_db.get_record("world", "w_meta").get("seed", ""))
		if _db.has_record("world", "w_meta")
		else ""
	)
	var brng := RandomNumberGenerator.new()
	brng.seed = RngUtils.stable_hash("wild_beast_refill:%s:%d:%d:%d" % [world_seed_s, now_s, wild_count, _db.next_id_of("people")])
	var spawned: Array = []
	for _i in to_spawn:
		var pl_rec: Dictionary = _weighted_place(brng, wild_places, wild_weights)
		var loc_id: String = str(pl_rec.get("id", ""))
		# Mirror initial continental realm distribution (~48% LK, ~34% TC, ~14% KD, ~4% NA).
		var r_roll: float = brng.randf()
		var r_idx: int = 0
		if r_roll >= 0.96:
			r_idx = mini(3, max_realm)
		elif r_roll >= 0.82:
			r_idx = mini(2, max_realm)
		elif r_roll >= 0.48:
			r_idx = mini(1, max_realm)
		var b_life: float = float(beast_lifespans[mini(r_idx, beast_lifespans.size() - 1)]) if not beast_lifespans.is_empty() else 150.0
		var age_lo: float = maxf(6.0, b_life * 0.06)
		var age_hi: float = maxf(age_lo + 4.0, b_life * 0.30)
		var fid: String = str(fam_ids[brng.randi_range(0, fam_ids.size() - 1)]) if not fam_ids.is_empty() else ""
		var ftags: Array = Array(Dictionary(fam_dict.get(fid, {})).get("tags", [])).duplicate()
		var pid: String = _builds.create_person(
			brng,
			{
				"realm_index": r_idx,
				"is_beast": true,
				"location_id": loc_id,
				"age": brng.randf_range(age_lo, age_hi),
				"created_by": "wild_refill",
				"skip_power": skip_pow,
			}
		)
		var rec: Dictionary = _db.get_record("people", pid)
		if not rec.is_empty():
			_stamp_born_year(rec)
			rec.merge(
				{
					"owner_id": "",
					"loyalty": 0,
					"tags": ftags,
					"family_id": fid,
					"tu_vi": 0.0,
					"is_natal": false,
					"bond_years": 0.0,
					"injured_seasons": 0,
					"injured_this_season": false,
					"hatched_this_season": false,
					"advance_insight_pp": 0.0,
					"active_in_combat": false,
					"nickname": "",
				},
				true
			)
			_db.put("people", rec)
			spawned.append(rec)
	return spawned


## Living World Tick Formulas D: splits [param pool_size] across [param sects] given per-sect demands via largest remainder.
static func allocate_claims(sects: Array, demands: Dictionary, pool_size: int) -> Dictionary:
	var claims: Dictionary = {}
	var total_d: int = 0
	for s in sects:
		var sid: String = str(s.id)
		var d_s: int = maxi(0, int(demands.get(sid, 0)))
		claims[sid] = 0
		total_d += d_s
	if pool_size <= 0 or total_d <= 0:
		return claims
	if total_d <= pool_size:
		for s in sects:
			var sid: String = str(s.id)
			claims[sid] = maxi(0, int(demands.get(sid, 0)))
		return claims
	var rems: Array = []
	var used: int = 0
	for s in sects:
		var sid: String = str(s.id)
		var exact: float = float(pool_size) * float(maxi(0, int(demands.get(sid, 0)))) / float(total_d)
		var fl: int = int(floor(exact))
		claims[sid] = fl
		used += fl
		rems.append({"id": sid, "rem": exact - float(fl)})
	rems.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ra: float = float(a.rem)
			var rb: float = float(b.rem)
			return ra > rb if not is_equal_approx(ra, rb) else str(a.id) < str(b.id)
	)
	for k in mini(pool_size - used, rems.size()):
		var sid: String = str(rems[k].id)
		claims[sid] = int(claims[sid]) + 1
	return claims


## One new Qi Refining cultivator, age 16.
func new_cultivator(rng: RandomNumberGenerator, parent: Dictionary = {}, idx: Dictionary = {}) -> void:
	if not parent.is_empty():
		_birth_to_parent(rng, parent, idx)
		return
	var settled_info: Dictionary = settled_places()
	var bp_rec: Dictionary = _weighted_place(rng, settled_info.places, settled_info.weights)
	var bp_id: String = str(bp_rec.get("id", ""))
	var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, bp_rec))
	var opts := {"realm_index": 0, "stage": 0, "age": 16.0, "location_id": bp_id, "birthplace": bp_id, "linh_can": lc}
	var sects: Array = _db.all("sects").filter(func(s): return str(s.get("status", "active")) == "active")
	var sect: Dictionary = {}
	if not sects.is_empty() and rng.randf() < float(ProgressionEdges.config(_gd).npc.intake_sect_share):
		var cand: Dictionary = _intake_sect(rng, sects)
		if not cand.is_empty() and SectAdmission.admits_outer(_gd, cand, lc):
			sect = cand
			opts["sect_id"] = str(sect.id)
			opts["location_id"] = str(sect.hq_place_id)
			opts["sect_rank"] = "ngoai_mon"
			opts["master_id"] = SectEconomy.pick_master(_gd, _db, sect, 0, rng)
	var pid: String = _builds.create_person(rng, opts)
	if not sect.is_empty():
		sect.members.append(pid)
	_stamp_born_year(_db.get_record("people", pid))


func _birth_to_parent(
	rng: RandomNumberGenerator,
	parent: Dictionary,
	idx: Dictionary,
	master_cache: Variant = null,
	defer_pool_tp: bool = false
) -> Dictionary:
	var bp_id: String = str(parent.get("location_id", ""))
	var lc: LinhCan = LinhCan.roll(
		_gd, rng, LinhCan.province_land(_gd, _db.get_record("places", bp_id) if bp_id != "" else {})
	)
	var co_par: Dictionary = Families.eligible_co_parent(_gd, _db, parent, 16.0)
	var opts := {
		"realm_index": 0,
		"stage": 0,
		"age": 16.0,
		"location_id": bp_id,
		"birthplace": bp_id,
		"linh_can": lc,
		"parent_traits": _parent_traits_for(parent, co_par)
	}
	var psect: Dictionary = (
		_db.get_record("sects", str(parent.get("sect_id", ""))) if str(parent.get("sect_id", "")) != "" else {}
	)
	if not psect.is_empty() and str(psect.get("status", "active")) != "active":
		psect = {}
	var joined: Dictionary = {}
	if not psect.is_empty() and SectAdmission.admits_outer(_gd, psect, lc):
		joined = psect
		opts["sect_id"] = str(psect.id)
		opts["sect_rank"] = "ngoai_mon"
		opts["location_id"] = str(psect.hq_place_id)
		opts["master_id"] = SectEconomy.pick_master(_gd, _db, psect, 0, rng, master_cache)
	else:
		opts["sect_id"] = ""
		opts["sect_rank"] = ""
		if defer_pool_tp:
			opts["defer_traits_and_power"] = true
	var pid: String = _builds.create_person(rng, opts)
	if not joined.is_empty():
		joined.members.append(pid)
	var rec: Dictionary = _db.get_record("people", pid)
	_stamp_born_year(rec)
	Families.link_with_spouse(_gd, _db, rec, parent, Ties.now(_db), false, idx, str(co_par.get("id", "")))
	_enroll_newborn_blood_lineage(pid, parent, co_par)
	return rec


static var _surname_gd_ref: WeakRef = null
static var _surname_compound_set: Dictionary = {}
static var _surname_max_words: int = 2


static func _ensure_surname_cache(gd: GameData) -> void:
	if (
		_surname_gd_ref != null
		and is_same(_surname_gd_ref.get_ref(), gd)
		and not _surname_compound_set.is_empty()
	):
		return
	_surname_compound_set.clear()
	_surname_max_words = 2
	if gd != null:
		for raw_s in gd.names().get("surnames", []):
			var sn: String = str(raw_s).strip_edges()
			if sn.find(" ") >= 0:
				_surname_compound_set[sn] = true
				var wc: int = sn.count(" ") + 1
				if wc > _surname_max_words:
					_surname_max_words = wc
	for raw_cs in Families._COMPOUND_SURNAMES:
		var cs: String = str(raw_cs).strip_edges()
		if cs.find(" ") >= 0:
			_surname_compound_set[cs] = true
	_surname_gd_ref = weakref(gd) if gd != null else null


static func _fast_surname_low(gd: GameData, name: String) -> String:
	var trimmed: String = name.strip_edges()
	if trimmed == "":
		return ""
	var sp1: int = trimmed.find(" ")
	if sp1 < 0:
		return trimmed.to_lower()
	if _surname_max_words > 2:
		# Rare fallback if a 3+ word surname exists in GameData.
		return Families.surname_of(gd, trimmed).strip_edges().to_lower()
	var sp2: int = trimmed.find(" ", sp1 + 1)
	if sp2 > sp1:
		var two_w: String = trimmed.substr(0, sp2)
		if _surname_compound_set.has(two_w):
			return two_w.to_lower()
	return trimmed.substr(0, sp1).to_lower()


static func _collect_courtship_arc_keys(gd: GameData) -> Dictionary:
	var out: Dictionary = _COURTSHIP_ARC_PROTECTED_KEYS.duplicate()
	if gd == null:
		return out
	var cle: Dictionary = gd.file("cast_life_events")
	for raw_arc in Array(cle.get("courtship_arcs", [])):
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		for ak in ["actor_a", "actor_b"]:
			var ck: String = str(arc.get(ak, "")).strip_edges()
			if ck != "":
				out[ck] = true
	return out


static func _is_story_dl_protected(p: Dictionary, extra_protected: Dictionary = {}) -> bool:
	var ck: String = str(p.get("cast_key", "")).strip_edges()
	if ck != "" and (
		_STORY_DL_PROTECTED_KEYS.has(ck)
		or _COURTSHIP_ARC_PROTECTED_KEYS.has(ck)
		or extra_protected.has(ck)
	):
		return true
	var sid_tag: String = str(p.get("story_id", "")).strip_edges()
	return sid_tag.begins_with("story_dl_")


## Lightweight annual (Spring) procedural mid-life NPC-to-NPC marriage pass (Wave 1 / Phase C1).
## Pairs existing eligible single NPCs (same place & sect, opposite sex, `age >= 24`, non-kin,
## non-`su_do`, non-`celibate_strict`, non-elderly visage, non-player, non-`story_dl_` protected,
## not reserved in `world:w_npc_arcs.actor_claims`, not courted by player) into `dao_lu` unions
## (`marital_status = "married"`) with a concise 1-line chronicle — 0 extra NPCs spawned and 0 draws from caller RNG.
func tick_procedural_marriages(
	year: int, season: int, seed_str: String = "", news: Variant = null, max_pairs_override: int = -1
) -> Array:
	var logged: Array = []
	if _db == null or _gd == null or not Ties.enabled(_gd):
		return logged
	if max_pairs_override < 0 and season != 0:
		return logged
	var abs_season: int = MapChange.abs_season(year, season, _gd)
	var eff_player_id: String = tick_player_id if tick_player_id != "" else _db.player_id()

	var m_cfg: Dictionary = Families.marriage_cfg(_gd)
	var min_age: float = float(m_cfg.get("proc_min_age", PROC_MARRIAGE_MIN_AGE))
	var target_share: float = float(m_cfg.get("proc_target_married_share", PROC_MARRIAGE_TARGET_SHARE))
	var max_per_year: int = maxi(1, int(m_cfg.get("proc_max_couples_per_year", PROC_MARRIAGE_MAX_PER_YEAR)))
	var max_age_gap: float = float(m_cfg.get("proc_max_age_gap", PROC_MARRIAGE_MAX_AGE_GAP))
	var max_realm_gap: int = maxi(0, int(m_cfg.get("proc_max_realm_gap", PROC_MARRIAGE_MAX_REALM_GAP)))

	var use_s2_age: bool = _db.has_dirty_ages() and _db.is_people_soa_ready() and _db.are_person_slots_ready()
	var pslot_view: Dictionary = _db.person_slots_view() if use_s2_age else {}
	var s2_ages: PackedFloat64Array = _db.s2_age_view() if use_s2_age else PackedFloat64Array()
	var s2_ages_len: int = s2_ages.size()
	var realms_arr: Array = _gd.realms()
	var n_realms: int = realms_arr.size()
	var realm_lifespans := PackedFloat64Array()
	realm_lifespans.resize(n_realms)
	for ri_i in n_realms:
		var rd_v: Variant = realms_arr[ri_i]
		var ls_v: float = float((rd_v as Dictionary).get("lifespan", 120.0)) if rd_v is Dictionary else 120.0
		realm_lifespans[ri_i] = maxf(1.0, ls_v)

	var protected_courtship: Dictionary = _collect_courtship_arc_keys(_gd)
	var arcs_v: Variant = _db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	var claims_v: Variant = (arcs_v as Dictionary).get("actor_claims", null) if arcs_v is Dictionary else null
	var actor_claims: Dictionary = claims_v as Dictionary if claims_v is Dictionary else {}
	var old_frac: float = _QCommon.PORTRAIT_OLD_LIFESPAN_FRAC
	var canon_old: Dictionary = _QCommon.CANON_OLD_CAST
	var has_eff_player: bool = eff_player_id != ""
	var liv_tbl: Dictionary = _db.living_table_view()
	var ties_tbl: Dictionary = _db.table_view("ties")
	var dao_lu_set: Dictionary = {}
	var blocked_tie_pairs: Dictionary = {}
	var blocked_endpoints: Dictionary = {}
	var su_do_masters: Dictionary = {}
	var buckets := {}
	var age_by_pid := {}
	var adult_pool_total: int = 0
	var adult_married_total: int = 0

	var nat_pm: Dictionary = WorldSimBackend.scan_procedural_marriage_buckets({
		"ties_tbl": ties_tbl,
		"liv_tbl": liv_tbl,
		"living_raw": _db.living_raw(),
		"sects_tbl": _db.table_view("sects"),
		"actor_claims": actor_claims,
		"protected_courtship": protected_courtship,
		"story_dl_protected": _STORY_DL_PROTECTED_KEYS,
		"canon_old": canon_old,
		"pslot_view": pslot_view,
		"s2_ages": s2_ages,
		"use_s2_age": use_s2_age,
		"realm_lifespans": realm_lifespans,
		"min_age": min_age,
		"old_frac": old_frac,
		"abs_season": abs_season,
		"eff_player_id": eff_player_id,
	})
	if not nat_pm.is_empty():
		dao_lu_set = nat_pm["dao_lu_set"] as Dictionary
		blocked_tie_pairs = nat_pm["blocked_tie_pairs"] as Dictionary
		blocked_endpoints = nat_pm["blocked_endpoints"] as Dictionary
		su_do_masters = nat_pm["su_do_masters"] as Dictionary
		buckets = nat_pm["buckets"] as Dictionary
		age_by_pid = nat_pm["age_by_pid"] as Dictionary
		adult_pool_total = int(nat_pm["adult_pool_total"])
		adult_married_total = int(nat_pm["adult_married_total"])
		if has_eff_player and not buckets.is_empty():
			var drop_bkeys: Array = []
			for bk_pc in buckets:
				var pair_pc: Array = buckets[bk_pc] as Array
				for g_pc in 2:
					var arr_pc: Array = pair_pc[g_pc] as Array
					if arr_pc.is_empty():
						continue
					var kept_pc: Array = []
					var changed_pc: bool = false
					for raw_pc in arr_pc:
						var p_pc: Dictionary = raw_pc as Dictionary
						var pid_pc: String = str(p_pc.get("id", ""))
						if _CastLifeEngine.is_player_courting(_db, _gd, pid_pc, eff_player_id, [], abs_season):
							age_by_pid.erase(pid_pc)
							changed_pc = true
						else:
							kept_pc.append(raw_pc)
					if changed_pc:
						pair_pc[g_pc] = kept_pc
				if (pair_pc[0] as Array).is_empty() and (pair_pc[1] as Array).is_empty():
					drop_bkeys.append(bk_pc)
			for dbk in drop_bkeys:
				buckets.erase(dbk)
	else:
		# Single pass over ties table builds living dao_lu membership, su_do master map, and
		# blocked (su_do + kin) pair/endpoint sets so the O(M*F) candidate loop never calls tie_between().
		for tid_k in ties_tbl:
			var t_v: Variant = ties_tbl[tid_k]
			if not (t_v is Dictionary):
				continue
			var t: Dictionary = t_v as Dictionary
			var pin_v: Variant = t.get("pin", null)
			if not (pin_v is Dictionary) or (pin_v as Dictionary).is_empty():
				continue
			var pin: Dictionary = pin_v as Dictionary
			var is_dl: bool = pin.has("dao_lu")
			var is_su_do: bool = pin.has("su_do")
			var is_kin: bool = pin.has("kin")
			var is_ket_nghia: bool = pin.has("ket_nghia")
			if not is_dl and not is_su_do and not is_kin and not is_ket_nghia:
				continue
			var ta_v: Variant = t.get("a", "")
			var tb_v: Variant = t.get("b", "")
			var ta: String = ta_v as String if ta_v is String else str(ta_v)
			var tb: String = tb_v as String if tb_v is String else str(tb_v)
			if ta == "" or tb == "":
				continue
			if is_dl:
				if liv_tbl.has(ta) and liv_tbl.has(tb):
					dao_lu_set[ta] = true
					dao_lu_set[tb] = true
			if is_su_do or is_kin or is_ket_nghia:
				var pk: String = (ta + "|" + tb) if ta < tb else (tb + "|" + ta)
				blocked_tie_pairs[pk] = true
				blocked_endpoints[ta] = true
				blocked_endpoints[tb] = true
				if is_su_do:
					var m_v: Variant = pin["su_do"]
					var m_id: String = m_v as String if m_v is String else str(m_v)
					if m_id != "" and liv_tbl.has(m_id):
						if ta != m_id:
							su_do_masters[ta] = m_id
						if tb != m_id:
							su_do_masters[tb] = m_id

		var has_actor_claims: bool = not actor_claims.is_empty()
		var celibate_sects := {}
		for raw_s in _db.table_view("sects").values():
			if raw_s is Dictionary:
				var s: Dictionary = raw_s as Dictionary
				var mp_v: Variant = s.get("marriage_policy", null)
				if mp_v != null:
					var mp_s: String = mp_v as String if mp_v is String else str(mp_v)
					if mp_s == "celibate_strict" or mp_s.strip_edges().to_lower() == "celibate_strict":
						var sid_c_v: Variant = s.get("id", "")
						var sid_c: String = sid_c_v as String if sid_c_v is String else str(sid_c_v)
						if sid_c != "":
							celibate_sects[sid_c] = true
		var has_celibate_sects: bool = not celibate_sects.is_empty()

		for raw_p in _db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
				continue
			var pid_v: Variant = p.get("id", "")
			var pid: String = pid_v as String if pid_v is String else str(pid_v)
			if pid == "" or (has_eff_player and pid == eff_player_id):
				continue
			var age_raw: Variant = p.get("age", null)
			var has_age_field: bool = age_raw != null
			var age_val: float = float(age_raw) if has_age_field else 0.0
			if use_s2_age:
				var sl_v: Variant = pslot_view.get(pid, null)
				if sl_v != null:
					var sl_i: int = int(sl_v)
					if sl_i >= 0 and sl_i < s2_ages_len:
						var s2_a: float = s2_ages[sl_i]
						if s2_a > age_val:
							age_val = s2_a
							has_age_field = true
			if age_val < min_age:
				continue
			var sid_v: Variant = p.get("sect_id", "")
			var sid: String = sid_v as String if sid_v is String else str(sid_v)
			if has_celibate_sects and sid != "" and celibate_sects.has(sid):
				continue
			var vab_v: Variant = p.get("visual_age_band", null)
			if vab_v != null and vab_v != "":
				var vab_s: String = vab_v as String if vab_v is String else str(vab_v)
				if vab_s == "elderly" or vab_s.strip_edges().to_lower() == "elderly":
					continue
			if p.get("aged_old") == true:
				continue
			var ck_v: Variant = p.get("cast_key", null)
			var has_ck: bool = ck_v != null
			if not has_ck:
				ck_v = p.get("key", null)
			if ck_v != null and ck_v != "":
				var ck_s: String = ck_v as String if ck_v is String else str(ck_v)
				if canon_old.has(ck_s) or canon_old.has(ck_s.strip_edges()):
					continue
			if has_age_field:
				var ri_e: int = int(p.get("realm_index", 0))
				var ls_e: float = (
					realm_lifespans[ri_e]
					if (ri_e >= 0 and ri_e < n_realms)
					else maxf(1.0, float(_gd.realm(ri_e).get("lifespan", 120.0)))
				)
				if age_val / ls_e >= old_frac:
					continue
			adult_pool_total += 1
			var ms_v: Variant = p.get("marital_status", null)
			var ms: String = ""
			if ms_v != null and ms_v != "":
				var ms_raw: String = ms_v as String if ms_v is String else str(ms_v)
				ms = ms_raw if (ms_raw == "married" or ms_raw == "single" or ms_raw == "widowed_open" or ms_raw == "vowed_widow") else ms_raw.strip_edges().to_lower()
			var has_spouse: bool = dao_lu_set.has(pid)
			if ms == "married" and not has_spouse:
				# Stale married flag with no living dao_lu spouse: recover cleanly to widowed_open.
				ms = "widowed_open"
				p["marital_status"] = ms
			if has_spouse:
				adult_married_total += 1
				continue
			if ms != "" and _MARITAL_BLOCKED_SET.has(ms):
				continue
			if (has_ck or p.has("story_id")) and _is_story_dl_protected(p, protected_courtship):
				continue
			if has_actor_claims and actor_claims.has(pid):
				var claim_v: Variant = actor_claims[pid]
				if not (
					claim_v is Dictionary
					and (claim_v as Dictionary).has("until_season")
					and int((claim_v as Dictionary)["until_season"]) < abs_season
				):
					continue
			if sid != "":
				var rk_v: Variant = p.get("sect_rank", null)
				if rk_v != null and rk_v != "":
					var rk_raw: String = rk_v as String if rk_v is String else str(rk_v)
					if rk_raw == "thai_thuong" or rk_raw == "retired_head":
						continue
					if rk_raw != "ngoai_mon" and rk_raw != "noi_mon" and rk_raw != "chan_truyen" and rk_raw != "truong_lao" and rk_raw != "tong_chu":
						var rk: String = rk_raw.strip_edges().to_lower()
						if rk == "thai_thuong" or rk == "retired_head":
							continue
			if has_eff_player and _CastLifeEngine.is_player_courting(_db, _gd, pid, eff_player_id, [], abs_season):
				continue
			var g_v: Variant = p.get("gender", "")
			var g_idx: int = -1
			if g_v is String:
				var gs: String = g_v as String
				if gs == "male":
					g_idx = 0
				elif gs == "female":
					g_idx = 1
				else:
					var gl: String = gs.strip_edges().to_lower()
					if gl == "male":
						g_idx = 0
					elif gl == "female":
						g_idx = 1
			else:
				var gl2: String = str(g_v).strip_edges().to_lower()
				if gl2 == "male":
					g_idx = 0
				elif gl2 == "female":
					g_idx = 1
			if g_idx < 0:
				continue
			var loc_v: Variant = p.get("location_id", "")
			var loc_id: String = loc_v as String if loc_v is String else str(loc_v)
			if loc_id == "":
				continue
			age_by_pid[pid] = age_val
			var bkey: String = sid + "|" + loc_id
			var bpair_v: Variant = buckets.get(bkey, null)
			if bpair_v == null:
				var nbpair: Array = [[], []]
				(nbpair[g_idx] as Array).append(p)
				buckets[bkey] = nbpair
			else:
				((bpair_v as Array)[g_idx] as Array).append(p)

	if buckets.is_empty():
		return logged

	var cap_pairs: int = max_pairs_override
	if cap_pairs < 0:
		var cur_share: float = float(adult_married_total) / maxf(float(adult_pool_total), 1.0)
		if cur_share < target_share:
			var deficit_pairs: int = maxi(
				1,
				int(ceil((target_share - cur_share) * float(adult_pool_total) * 0.5))
			)
			cap_pairs = mini(max_per_year, deficit_pairs)
		else:
			cap_pairs = 2 if adult_pool_total >= 40 else 1
	if cap_pairs <= 0:
		return logged

	var kids_ready: bool = _db.is_kids_index_ready()
	var kids_view: Dictionary = _db.kids_index_view() if kids_ready else {}
	_ensure_surname_cache(_gd)
	var bkeys: Array = []
	for bk in buckets:
		var grp_chk: Array = buckets[bk] as Array
		if not (grp_chk[0] as Array).is_empty() and not (grp_chk[1] as Array).is_empty():
			bkeys.append(bk)
	if bkeys.is_empty():
		return logged
	bkeys.sort()

	var s_key: String = seed_str
	if s_key == "" and _db.has_record("world", "w_meta"):
		s_key = str(_db.get_record("world", "w_meta").get("seed", ""))
	var mrng: RandomNumberGenerator = RngUtils.keyed_rng("proc_marriage:%s:%d:%d" % [s_key, year, season])
	var active_bkeys: Array = RngUtils.shuffled(mrng, bkeys)
	var bucket_states: Dictionary = {}
	var formed: int = 0

	# Round-robin across deterministically shuffled buckets, lazily preparing only the ~cap_pairs
	# buckets needed and exiting immediately once `cap_pairs` couples are formed.
	while formed < cap_pairs and not active_bkeys.is_empty():
		var next_active: Array = []
		for bk_v in active_bkeys:
			if formed >= cap_pairs:
				break
			var bk: String = str(bk_v)
			var st: Dictionary
			if bucket_states.has(bk):
				st = bucket_states[bk] as Dictionary
			else:
				var grp: Array = buckets[bk] as Array
				var males: Array = grp[0] as Array
				var females: Array = grp[1] as Array
				var nm: int = males.size()
				if nm > 1:
					var m_keys: Array[String] = []
					m_keys.resize(nm)
					var m_by_id: Dictionary = {}
					for mi0 in nm:
						var m_id0_v: Variant = (males[mi0] as Dictionary).get("id", "")
						var m_id0: String = m_id0_v as String if m_id0_v is String else str(m_id0_v)
						m_keys[mi0] = m_id0
						m_by_id[m_id0] = males[mi0]
					m_keys.sort()
					for mi0 in nm:
						males[mi0] = m_by_id[m_keys[mi0]]
				var nf: int = females.size()
				if nf > 1:
					var f_keys: Array[String] = []
					f_keys.resize(nf)
					var f_by_id: Dictionary = {}
					for fi0 in nf:
						var f_id0_v: Variant = (females[fi0] as Dictionary).get("id", "")
						var f_id0: String = f_id0_v as String if f_id0_v is String else str(f_id0_v)
						f_keys[fi0] = f_id0
						f_by_id[f_id0] = females[fi0]
					f_keys.sort()
					for fi0 in nf:
						females[fi0] = f_by_id[f_keys[fi0]]
				var s_males: Array = RngUtils.shuffled(mrng, males)
				var s_females: Array = RngUtils.shuffled(mrng, females)
				var f_ids: Array[String] = []
				var f_ages := PackedFloat64Array()
				var f_rls := PackedInt32Array()
				var f_pars: Array[String] = []
				var f_mass: Array[String] = []
				var f_clans: Array[String] = []
				var f_surs: Array[String] = []
				var f_meta_init := PackedByteArray()
				var next_free := PackedInt32Array()
				f_ids.resize(nf)
				f_ages.resize(nf)
				f_rls.resize(nf)
				f_pars.resize(nf)
				f_mass.resize(nf)
				f_clans.resize(nf)
				f_surs.resize(nf)
				f_meta_init.resize(nf)
				next_free.resize(nf)
				for fi0 in nf:
					var f0: Dictionary = s_females[fi0] as Dictionary
					var fid0_v: Variant = f0.get("id", "")
					var fid0: String = fid0_v as String if fid0_v is String else str(fid0_v)
					f_ids[fi0] = fid0
					f_ages[fi0] = float(age_by_pid.get(fid0, f0.get("age", 24.0)))
					f_rls[fi0] = int(f0.get("realm_index", 0))
					next_free[fi0] = fi0 + 1 if fi0 + 1 < nf else -1
				st = {
					"males": s_males,
					"females": s_females,
					"f_ids": f_ids,
					"f_ages": f_ages,
					"f_rls": f_rls,
					"f_pars": f_pars,
					"f_mass": f_mass,
					"f_clans": f_clans,
					"f_surs": f_surs,
					"f_meta_init": f_meta_init,
					"next_free": next_free,
					"head_free": 0 if nf > 0 else -1,
					"mi": 0,
				}
				bucket_states[bk] = st
			var s_males: Array = st["males"] as Array
			var s_females: Array = st["females"] as Array
			var f_ids: Array[String] = st["f_ids"] as Array[String]
			var f_ages: PackedFloat64Array = st["f_ages"] as PackedFloat64Array
			var f_rls: PackedInt32Array = st["f_rls"] as PackedInt32Array
			var f_pars: Array[String] = st["f_pars"] as Array[String]
			var f_mass: Array[String] = st["f_mass"] as Array[String]
			var f_clans: Array[String] = st["f_clans"] as Array[String]
			var f_surs: Array[String] = st["f_surs"] as Array[String]
			var f_meta_init: PackedByteArray = st["f_meta_init"] as PackedByteArray
			var next_free: PackedInt32Array = st["next_free"] as PackedInt32Array
			var head_free: int = int(st["head_free"])
			var mi: int = int(st["mi"])
			var matched_here: bool = false
			while mi < s_males.size() and head_free >= 0 and not matched_here:
				var m: Dictionary = s_males[mi] as Dictionary
				mi += 1
				var mid_v: Variant = m.get("id", "")
				var mid: String = mid_v as String if mid_v is String else str(mid_v)
				var m_age: float = float(age_by_pid.get(mid, m.get("age", 24.0)))
				var m_rl: int = int(m.get("realm_index", 0))
				var m_par: String = ""
				var m_mas: String = ""
				var m_sudo_m: String = ""
				var m_clan: String = ""
				var m_sur: String = ""
				var m_kids: Variant = null
				var m_has_blocked: bool = false
				var m_init: bool = false
				var prev_fi: int = -1
				var fi: int = head_free
				while fi >= 0:
					var next_fi: int = next_free[fi]
					var f_rl: int = f_rls[fi]
					if absi(m_rl - f_rl) > max_realm_gap:
						prev_fi = fi
						fi = next_fi
						continue
					var f_age: float = f_ages[fi]
					var min_rl: int = mini(m_rl, f_rl)
					var eff_max_age_gap: float = (
						max_age_gap if (min_rl <= 1 or minf(m_age, f_age) < 60.0) else max_age_gap * float(min_rl)
					)
					if absf(m_age - f_age) > eff_max_age_gap:
						prev_fi = fi
						fi = next_fi
						continue
					if not m_init:
						m_init = true
						m_par = str(m.get("parent_id", ""))
						m_mas = str(m.get("master_id", ""))
						m_sudo_m = str(su_do_masters.get(mid, ""))
						var m_clan_raw: Variant = m.get("clan_id", "")
						m_clan = str(m_clan_raw).strip_edges().to_lower() if (m_clan_raw != null and m_clan_raw != "") else ""
						m_sur = _fast_surname_low(_gd, str(m.get("name", "")))
						m_kids = kids_view.get(mid, null) if kids_ready else null
						m_has_blocked = blocked_endpoints.has(mid)
					if f_meta_init[fi] == 0:
						f_meta_init[fi] = 1
						var f_d: Dictionary = s_females[fi] as Dictionary
						f_pars[fi] = str(f_d.get("parent_id", ""))
						f_mass[fi] = str(f_d.get("master_id", ""))
						var f_clan_raw: Variant = f_d.get("clan_id", "")
						f_clans[fi] = str(f_clan_raw).strip_edges().to_lower() if (f_clan_raw != null and f_clan_raw != "") else ""
						f_surs[fi] = _fast_surname_low(_gd, str(f_d.get("name", "")))
					if (m_clan != "" and m_clan == f_clans[fi]) or (m_sur != "" and m_sur == f_surs[fi]):
						prev_fi = fi
						fi = next_fi
						continue
					var fid: String = f_ids[fi]
					if m_par == fid or f_pars[fi] == mid or m_mas == fid or f_mass[fi] == mid:
						prev_fi = fi
						fi = next_fi
						continue
					if m_sudo_m == fid or str(su_do_masters.get(fid, "")) == mid:
						prev_fi = fi
						fi = next_fi
						continue
					if m_has_blocked and blocked_endpoints.has(fid):
						var pk: String = (mid + "|" + fid) if mid < fid else (fid + "|" + mid)
						if blocked_tie_pairs.has(pk):
							prev_fi = fi
							fi = next_fi
							continue
					if kids_ready:
						if m_kids is Array and (m_kids as Array).has(fid):
							prev_fi = fi
							fi = next_fi
							continue
						var f_kids: Variant = kids_view.get(fid, null)
						if f_kids is Array and (f_kids as Array).has(mid):
							prev_fi = fi
							fi = next_fi
							continue
					if Ties.is_past_or_current_spouse(_db, mid, fid):
						prev_fi = fi
						fi = next_fi
						continue
					var same_s_mourning: bool = false
					for mrec_chk in [m, _db.peek_record("people", fid)]:
						var ll_m_v: Variant = (mrec_chk as Dictionary).get("life_ledger", null)
						if ll_m_v is Array:
							for raw_lme in ll_m_v as Array:
								if raw_lme is Dictionary:
									var lmk: String = str((raw_lme as Dictionary).get("kind", "")).strip_edges().to_lower()
									if (lmk == "widowed" or lmk == "divorced") and int((raw_lme as Dictionary).get("y", -1)) == year and int((raw_lme as Dictionary).get("sn", -1)) == season:
										same_s_mourning = true
										break
						if same_s_mourning:
							break
					if same_s_mourning:
						prev_fi = fi
						fi = next_fi
						continue
					var b: Dictionary = s_females[fi] as Dictionary
					var res: Dictionary = Ties.add_pinned(_gd, _db, mid, fid, "dao_lu", abs_season, true)
					if not bool(res.get("ok", false)) or bool(res.get("already_spouses", false)):
						prev_fi = fi
						fi = next_fi
						continue
					if prev_fi < 0:
						head_free = next_fi
					else:
						next_free[prev_fi] = next_fi
					_db.sync_age(mid)
					_db.sync_age(fid)
					_db.sync_purse(mid)
					_db.sync_purse(fid)
					m["marital_status"] = "married"
					b["marital_status"] = "married"
					_db.put("people", m)
					_db.put("people", b)
					formed += 1
					matched_here = true
					var a_name: String = str(m.get("name", mid))
					var b_name: String = str(b.get("name", fid))
					var loc_id: String = str(m.get("location_id", ""))
					var loc_rec: Dictionary = _db.get_record("places", loc_id) if loc_id != "" else {}
					var pl_name: String = str(loc_rec.get("name", loc_id)) if not loc_rec.is_empty() else "Cửu Châu"
					var is_news: bool = (
						tick_met_set.has(mid)
						or tick_met_set.has(fid)
						or m_rl >= 2
						or f_rl >= 2
						or str(m.get("cast_key", "")) != ""
						or str(b.get("cast_key", "")) != ""
					)
					var tparams := {
						"year": year,
						"season": season,
						"a": a_name,
						"a_id": mid,
						"b": b_name,
						"b_id": fid,
						"place": pl_name,
						"place_id": loc_id,
					}
					var eid: String = _db.log_event(
						year,
						season,
						"tick_npc_marriage",
						"%s và %s kết thành đạo lữ tại %s." % [a_name, b_name, pl_name],
						[mid, fid],
						[loc_id] if loc_id != "" else [],
						[],
						{
							"news": is_news,
							"newsworthy": is_news,
							"text_key": "history.tick_npc_marriage",
							"text_params": tparams,
						}
					)
					logged.append(eid)
					if is_news and news is Array:
						(news as Array).append(eid)
					break
			st["mi"] = mi
			st["head_free"] = head_free
			if matched_here and mi < s_males.size() and head_free >= 0:
				next_active.append(bk)
		active_bkeys = next_active
	return logged


## Demographics helper `settled_places` for [WorldTicker].
func settled_places() -> Dictionary:
	var db_id: int = _db.get_instance_id()
	var places_tbl: Dictionary = _db.table_view("places")
	var n_pl: int = places_tbl.size()
	var h_cnt: int = 0
	var h_sig: int = 0
	var idx_p: int = 0
	for p_v in places_tbl.values():
		idx_p += 1
		if bool((p_v as Dictionary).get("hidden", false)):
			h_cnt += 1
			h_sig = (h_sig * 31 + idx_p) & 0x3fffffff
	var hit: Variant = settled_cache.get(db_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if (
			is_instance_id_valid(db_id)
			and is_same(hd.get("db"), _db)
			and is_same(hd.get("gd"), _gd)
			and int(hd.get("n_pl", -1)) == n_pl
			and int(hd.get("h_cnt", -1)) == h_cnt
			and int(hd.get("h_sig", -1)) == h_sig
		):
			return hd.get("out", {}) as Dictionary
	var cont_cfg: Dictionary = _gd.world_gen().get("continent", {})
	var settled_kinds: Array = Array(cont_cfg.get("settled_kinds", []))
	var settle_w_cfg: Dictionary = Dictionary(cont_cfg.get("settle_weight", {}))
	var places: Array = []
	for p in _db.all("places"):
		if str(p.get("kind", "")) in settled_kinds and not bool(p.get("hidden", false)):
			places.append(p)
	if places.is_empty():
		places = _db.all("places").duplicate()
	places.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ca: int = int(a.get("continent_id", 0))
			var cb: int = int(b.get("continent_id", 0))
			return ca < cb if ca != cb else str(a.id) < str(b.id)
	)
	var weights: Array = []
	var cum := PackedFloat64Array()
	cum.resize(places.size())
	var total: float = 0.0
	for i in places.size():
		var wv: float = maxf(float(settle_w_cfg.get(str(places[i].get("kind", "")), 1.0)), 0.0)
		weights.append(wv)
		total += wv
		cum[i] = total
	var out := {"places": places, "weights": weights, "cum": cum, "total": total}
	settled_cache[db_id] = {"db": _db, "gd": _gd, "n_pl": n_pl, "h_cnt": h_cnt, "h_sig": h_sig, "out": out}
	return out


static func _weighted_place_cum(
	rng: RandomNumberGenerator, places: Array, cum: PackedFloat64Array, total: float
) -> Dictionary:
	var n: int = places.size()
	if n == 0:
		return {}
	if total <= 0.0:
		return places[rng.randi_range(0, n - 1)]
	var target: float = rng.randf() * total
	var lo: int = 0
	var hi: int = n - 1
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if cum[mid] > target:
			hi = mid
		else:
			lo = mid + 1
	return places[lo]


static func _weighted_place(rng: RandomNumberGenerator, places: Array, weights: Array) -> Dictionary:
	if places.is_empty():
		return {}
	var total: float = 0.0
	for w in weights:
		total += maxf(float(w), 0.0)
	if total <= 0.0:
		return places[rng.randi_range(0, places.size() - 1)]
	var x: float = rng.randf() * total
	for i in places.size():
		x -= maxf(float(weights[i]), 0.0)
		if x < 0.0:
			return places[i]
	return places[-1]


## Returns true if [param person] was born on [param sect]'s home ground (Sects F21).
func is_home_ground(sect: Dictionary, person: Dictionary) -> bool:
	var bp_id: String = str(person.get("birthplace", person.get("location_id", "")))
	if bp_id == "":
		return false
	var bp: Dictionary = _db.get_record("places", bp_id)
	if bp.is_empty():
		return false
	var sid: String = str(sect.id)
	if str(sect.get("kind", "")) == "great":
		return str(bp.get("territory", "")) == sid or Array(sect.get("regions", [])).has(str(bp.get("region_id", "")))
	if str(bp.get("holder", "")) == sid or str(bp.get("sect_id", "")) == sid or str(bp.get("territory", "")) == sid:
		return true
	var hq: Dictionary = _db.get_record("places", str(sect.get("hq_place_id", "")))
	var hq_prov: String = str(hq.get("province_id", "")) if not hq.is_empty() else ""
	if hq_prov != "":
		return str(bp.get("province_id", "")) == hq_prov
	var lord_id: String = str(sect.get("lord_id", ""))
	if (
		lord_id != ""
		and str(bp.get("territory", "")) == lord_id
		and str(bp.get("region_id", "")) == str(sect.get("region_id", ""))
	):
		return true
	return str(sect.get("region_id", "")) != "" and str(bp.get("region_id", "")) == str(sect.get("region_id", ""))


## Returns true if a living parent or grandparent of [param person] belongs to [param sect] (Sects F21).
func is_sect_kin(sect: Dictionary, person: Dictionary) -> bool:
	var sid: String = str(sect.id)
	var par_id: String = str(person.get("parent_id", ""))
	if par_id == "":
		return false
	var par: Dictionary = _db.peek_record("people", par_id)
	if par.is_empty():
		return false
	if bool(par.get("alive", false)) and str(par.get("sect_id", "")) == sid:
		return true
	var gp_id: String = str(par.get("parent_id", ""))
	if gp_id == "":
		return false
	var gp: Dictionary = _db.peek_record("people", gp_id)
	return not gp.is_empty() and bool(gp.get("alive", false)) and str(gp.get("sect_id", "")) == sid


func _intake_sect(rng: RandomNumberGenerator, sects: Array) -> Dictionary:
	if not sects.any(func(s): return s.has("invested")):
		return RngUtils.pick(rng, sects)
	var counts := {}
	for p in _db.living():
		if bool(p.get("alive", false)) and str(p.get("sect_id", "")) != "":
			counts[str(p.sect_id)] = int(counts.get(str(p.sect_id), 0)) + 1
	var w: Array = []
	for s in sects:
		var k: int = SectEconomy.intake(_gd, _db, s, int(counts.get(str(s.id), 0)))
		if k > 0:
			w.append({"id": str(s.id), "weight": float(k)})
	return (
		RngUtils.pick(rng, sects) if w.is_empty() else _db.get_record("sects", str(RngUtils.weighted_pick(rng, w).id))
	)


## Demographics helper `log_event` for [WorldTicker].
func log_event(year: int, season: int, type: String, texts: Dictionary, refs: Dictionary) -> String:
	var text: String = str(texts.get(type, type))
	var people: Array = []
	var places: Array = []
	var text_params: Dictionary = {"year": year, "season": season}
	for key in refs.keys():
		var raw_v: Variant = refs[key]
		if raw_v is int or raw_v is float or raw_v is bool:
			text_params[key] = raw_v
			continue
		var v: String = str(raw_v)
		text_params[key] = v
		var tname: String = _db.table_of(v)
		var rec: Dictionary = {} if tname == "" else _db.peek_record(tname, v)
		var disp: String = str(rec.get("name", v)) if not rec.is_empty() else v
		text = text.replace("{%s}" % key, disp)
		if not rec.is_empty() and disp != v:
			text_params["%s_name" % str(key)] = disp
		if tname == "people":
			if not people.has(v):
				people.append(v)
		elif tname == "places":
			places.append(v)
	var text_key: String = "history." + type
	var eid: String = _db.log_event(
		year,
		season,
		type,
		text,
		people,
		places,
		[],
		{"refs": refs, "news": _is_newsworthy(type, people, refs), "text_key": text_key, "text_params": text_params}
	)
	var ev_rec: Dictionary = _db.get_record("events", eid)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = text_key
		ev_rec["text_params"] = text_params.duplicate(true)
	return eid


func _is_newsworthy(type: String, people: Array, refs: Dictionary) -> bool:
	for pid in people:
		var spid: String = str(pid)
		if spid == "":
			continue
		if (tick_player_id != "" and spid == tick_player_id) or tick_met_set.has(spid):
			return true
		var rec: Dictionary = _db.peek_record("people", spid)
		if not rec.is_empty() and (bool(rec.get("met_player", false)) or int(rec.get("attitude", 0)) != 0):
			return true
	match type:
		"tick_breakthrough":
			var p: Dictionary = _db.peek_record("people", str(refs.get("a", "")))
			return int(p.get("realm_index", 0)) >= 3 or str(p.get("cast_key", "")) != ""
		"tick_death", "tick_duel_kill":
			var vid: String = str(refs.get("b", refs.get("a", "")))
			var p: Dictionary = _db.peek_record("people", vid)
			if p.is_empty():
				return false
			if int(p.get("realm_index", 0)) >= 2 or str(p.get("cast_key", "")) != "":
				return true
			var sid: String = str(p.get("sect_id", ""))
			return sid != "" and str(_db.get_record("sects", sid).get("leader_id", "")) == vid
		"tick_succession":
			var sid: String = str(_db.peek_record("people", str(refs.get("a", ""))).get("sect_id", ""))
			return sid != "" and str(_db.get_record("sects", sid).get("kind", "")) == "great"
		"tick_duel":
			for k in ["a", "b"]:
				var p: Dictionary = _db.peek_record("people", str(refs.get(k, "")))
				if int(p.get("realm_index", 0)) >= 3 or str(p.get("cast_key", "")) != "":
					return true
	return false
