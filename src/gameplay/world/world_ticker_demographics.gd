extends RefCounted
## NPC death/succession, seasonal intake/sect admission, settled-place weighting,
## and tick chronicle logging for [WorldTicker].

const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var player: Character = null
var ratings: RatingService = null
var tick_player_id: String = ""
var tick_met_set: Dictionary = {}
var in_tick: bool = false
var tick_active_consignors: Variant = null
static var settled_cache: Dictionary = {}

func _init(gd: GameData, db: WorldDB, builds: BuildGenerator) -> void:
	_gd = gd
	_db = db
	_builds = builds

## Marks the start of a tick pass for auction death-cleanup and news-filtering caches.
func begin_tick(player_id: String, met_set: Dictionary) -> void:
	tick_player_id = player_id
	tick_met_set = met_set
	in_tick = true
	tick_active_consignors = null

## Clears transient per-tick filters at the end of a tick pass.
func end_tick() -> void:
	tick_player_id = ""
	tick_met_set = {}
	in_tick = false
	tick_active_consignors = null

## Demographics helper `evict_db_cache` for [WorldTicker].
static func evict_db_cache(db_id: int) -> void:
	settled_cache.erase(db_id)

## Invalidates the cached settled-place distribution for [param db] (e.g. when a place is revealed).
static func invalidate_settled_cache(db: WorldDB) -> void:
	if db == null:
		return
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
					if raw_l is Dictionary:
						var lot: Dictionary = raw_l as Dictionary
						if str(lot.get("status", "pending")) == "pending":
							var cid: String = str(lot.get("consignor_id", ""))
							if cid != "":
								cons[cid] = true
		tick_active_consignors = cons
	return (tick_active_consignors as Dictionary).has(pid_s)

## An NPC dies of old age: the record is marked dead, and with no killer a close relationship or the sect successor
## inherits, else the items are Lost where the NPC died (item-database.md rule 14); a dead sect leader's successor
## takes the leadership. Returns the ids of the events logged.
func old_age_death(p: Dictionary, year: int, season: int, living_list: Variant = null, inh_idx: Variant = null, money_opt: MoneyLedger = null) -> Array:
	return npc_death(p, year, season, "Thọ nguyên cạn kiệt", "old_age", "", "tick_death", {"a": p.id, "realm": _gd.realm(int(p.realm_index)).name, "realm_index": int(p.realm_index)}, living_list, inh_idx, money_opt)

## An NPC dies of [param cause_key] (shown as [param cause]). With [param killer] "" a close relationship or the sect
## successor inherits; with a killer (a world duel), the killer takes the purse and the unbound items and the death is a
## known kill for NPC Relationships rule 13. Logs [param text_id] with [param args]. Returns the ids of the events.
func npc_death(p: Dictionary, year: int, season: int, cause: String, cause_key: String, killer: String, text_id: String, args: Dictionary, living_list: Variant = null, inh_idx: Variant = null, money_opt: MoneyLedger = null) -> Array:
	var texts: Dictionary = _gd.world_gen().history.texts
	var news: Array = []
	var pid_s: String = str(p.id)
	var is_beast_rec: bool = bool(p.get("is_beast", false))
	var heir: String = ""
	# Market Auctions (#20 Rule 10 Ch. 2C, AC-MK-13e, R3-B3): cancel pending lots across announced/open
	# auctions, refund escrowed deposits, and sweep Claim Box items strictly BEFORE estate_at_death & settle_death.
	if not is_beast_rec and needs_auction_death_cleanup(pid_s):
		_MarketAuctions.on_person_death(_db, pid_s, null)
	# Quests (#31, Rule 10, AC-QS-53..54): snapshot purse before settlement so orphaned quests can check estate solvency
	_db.sync_purse(pid_s)
	p["estate_at_death"] = float(p.get("linh_thach", 0.0))
	if not is_beast_rec or float(p.get("linh_thach", 0.0)) > 0.0:
		heir = killer if killer != "" else Inheritance.heir_of(_db, _gd, p, living_list, inh_idx)
		if _db.count(WorldEconomy.TABLE) > 0:   # the purse goes to the killer, the heir, the sect or the lost stash (Formula H)
			var m_ledger: MoneyLedger = money_opt if money_opt != null else MoneyLedger.new(_db, player)
			WorldMoney.settle_death(_gd, _db, m_ledger, p, heir)
	p["alive"] = false
	_db.mark_dead(pid_s)
	p["death_cause"] = cause
	p["death_year"] = year
	# Spirit Beasts (#19, Rule 6, AC-SB-23):
	# (1) Dead owned beast: erase its ID from owner's `beasts` array and clear `owner_id`/`is_natal`.
	# (2) Dead NPC owner: release every surviving owned beast to the wilds (`owner_id = ""`, `is_natal = false`).
	if is_beast_rec:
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
	_bereave(p, year, season)
	InteractionService.on_npc_death(_db, pid_s, year, season)
	news.append(log_event(year, season, text_id, texts, args))
	TieTick.enqueue(_db, {"kind": "death", "dead": pid_s, "killer": killer, "known": killer != "", "cause": cause_key,
		"place": str(p.get("location_id", "")), "event": str(news[-1])})   # NPC Relationships rule 13 at S8b
	if not is_beast_rec:
		_db.items_on_death(p.id, str(p.get("location_id", "")), killer, heir)
		var succ: String = _succeed_leader(p, living_list, inh_idx)
		if succ != "":
			news.append(log_event(year, season, "tick_succession", texts, {"a": succ, "b": p.id}))
	return news

# Releases every surviving Spirit Beast listed under a dying NPC's `beasts` array back to the wilds
# (`owner_id = ""`, `is_natal = false`, `bond_years = 0.0`) via `WorldDB.put`.
## Demographics helper `release_npc_beasts` for [WorldTicker].
func release_npc_beasts(dead_npc: Dictionary) -> void:
	_db.release_npc_beasts(dead_npc)

# NPC Traits rule 11 with the catalogue's trigger `bereaved`: the dead person's living close ties (NPC Relationships
# rule 13's set: master, disciples, kin, đạo lữ, kết nghĩa; user decision 2026-11-21) become Grieving. Read before S8b
# removes the dead's records.
func _bereave(dead: Dictionary, year: int, season: int) -> void:
	for pid in TieTick.close_ties(_db, str(dead.id)).all:
		var p: Dictionary = _db.get_record("people", str(pid))
		if bool(p.get("alive", false)):
			grant(p, "grieving", year, season)

# Grants gained trait [param id] to [param p] (NPC Traits rule 11), when the catalogue is loaded.
## Demographics helper `grant` for [WorldTicker].
func grant(p: Dictionary, id: String, year: int, season: int) -> void:
	if _gd.registry.has_file(NpcTraits.FILE) and not bool(p.get("is_player", false)):
		NpcTraits.grant(_gd, p, id, MapChange.abs_season(year, season), "", _db)
		_db.mark_s2_dirty(str(p.get("id", "")))

## Public entry for sect leader succession when a player or NPC sect leader dies (Tick rule 9).
func settle_sect_leader(dead: Dictionary) -> String:
	return _succeed_leader(dead)

## Public entry for bereaving close living ties of [param dead] before S8b removes the dead's ties.
func bereave_close_ties(dead: Dictionary, year: int, season: int) -> void:
	_bereave(dead, year, season)

## When [param dead] led a sect, its successor (Inheritance.sect_successor) becomes the leader. Returns the new
## leader's id, or "".
## Resolves sect leader succession when [param dead] led a sect.
func succeed_leader(dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	return _succeed_leader(dead, living_list, inh_idx)


func _succeed_leader(dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	return Inheritance.settle_sect_leader(_gd, _db, dead, living_list, inh_idx)

## New cultivators (canh-gioi.md rule 12; Living World Tick rule 5 & Formulas D; Sects F21): each season the world
## replaces that season's dead back up to max(world_cultivators, world_cultivators_min). Parent births roll their root
## from the parent's province and join the parent's sect only if they pass its outer admission test; failing births,
## loose-parent births, and random newcomers enter the seasonal pool and are allocated across active sects by Formulas D
## claims and Sects F21 admission/scoring.
func intake(rng: RandomNumberGenerator, cultivators: int, place_region: Dictionary = {}, heads_by_region: Dictionary = {}, nonplayer_heads_by_region: Dictionary = {}, region_pop_count: Dictionary = {}, sect_realm_counts: Dictionary = {}, living_opt: Array = [], prebuilt_fam: Dictionary = {}) -> Array:
	var people: Dictionary = _gd.world_gen().people
	var n: int = maxi(maxi(int(people.world_cultivators), int(people.world_cultivators_min)) - cultivators, 0)
	if n <= 0:
		return []
	var track_counts: bool = not place_region.is_empty()
	var skip_pow: bool = ratings != null and ratings.enabled()
	var share: float = float(Families.cfg(_gd).get("birth_share", 0.0))
	var idx: Dictionary = {}
	if share > 0.0:
		if not prebuilt_fam.is_empty():
			idx = Families.index_from_prebuilt(prebuilt_fam.kids, prebuilt_fam.eligible, float(prebuilt_fam.min_age), int(prebuilt_fam.cap))
		else:
			var fam_src: Array = living_opt
			if not fam_src.is_empty() and tick_player_id != "":
				var pr_f: Dictionary = _db.peek_record("people", tick_player_id)
				if str(pr_f.get("parent_id", "")) != "":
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
		var parent: Dictionary = {}
		if not idx.is_empty() and rng.randf() < share:   # Living World Tick rule 5, Births (user, 2026-11-21)
			parent = Families.pick_parent(_gd, idx, "*", 16.0, "birth:%d:%d" % [Ties.now(_db), i])
		if not parent.is_empty():
			var bp_id: String = str(parent.get("location_id", ""))
			var parent_place: Dictionary = _db.get_record("places", bp_id) if bp_id != "" else {}
			var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, parent_place))
			var psect: Dictionary = _db.get_record("sects", str(parent.get("sect_id", ""))) if str(parent.get("sect_id", "")) != "" else {}
			if not psect.is_empty() and str(psect.get("status", "active")) != "active":
				psect = {}
			if not psect.is_empty() and SectAdmission.admits_outer(_gd, psect, lc):
				# Parent's active sect admits child directly: single-pass build with final sect_id and master_id.
				var mid_p: String = SectEconomy.pick_master(_gd, _db, psect, 0, rng, master_cache)
				var opts_p := {
					"realm_index": 0, "stage": 0, "age": 16.0,
					"sect_id": str(psect.id), "sect_rank": "ngoai_mon",
					"location_id": str(psect.hq_place_id), "birthplace": bp_id,
					"linh_can": lc, "take_linh_can": true, "skip_power": skip_pow,
					"master_id": mid_p,
					"parent_traits": [parent.get("npc_traits", {})],
				}
				var pid_p: String = _builds.create_person(rng, opts_p)
				psect.members.append(pid_p)
				var rec_p: Dictionary = _db.get_record("people", pid_p)
				Families.link(_gd, _db, rec_p, parent, Ties.now(_db), false, idx)
				all_born.append(rec_p)
			else:
				# Pre-stub candidate (npc-builds.md Rule 8): resolve sect admission before single create_person().
				var tp_p: Dictionary = CharacterFactory.roll_thien_phu(_gd, rng)
				pool.append({
					"id": "stub_%06d" % i,
					"birthplace": bp_id,
					"location_id": bp_id,
					"linh_can": lc,
					"thien_phu": tp_p,
					"parent_id": str(parent.get("id", "")),
					"parent_rec": parent,
				})
		else:
			var bp_rec: Dictionary = _weighted_place_cum(rng, settled, settled_cum, settled_tot)
			var bp_id: String = str(bp_rec.get("id", ""))
			var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, bp_rec))
			var tp_r: Dictionary = CharacterFactory.roll_thien_phu(_gd, rng)
			pool.append({
				"id": "stub_%06d" % i,
				"birthplace": bp_id,
				"location_id": bp_id,
				"linh_can": lc,
				"thien_phu": tp_r,
				"parent_id": "",
				"parent_rec": {},
			})
	if not pool.is_empty():
		var active_sects: Array = []
		for s in _db.all("sects"):
			if str(s.get("status", "active")) == "active":
				active_sects.append(s)
		if not active_sects.is_empty():
			var sects_in_order: Array = active_sects
			sects_in_order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ga: int = 0 if str(a.get("kind", "")) == "great" else 1
				var gb: int = 0 if str(b.get("kind", "")) == "great" else 1
				if ga != gb:
					return ga < gb
				return str(a.id) < str(b.id))
			var claims: Dictionary = {}
			var has_inv: bool = false
			for s in sects_in_order:
				if s.has("invested"):
					has_inv = true
					break
			if has_inv:
				var living_count: Dictionary = {}
				if track_counts:
					for sid_k in sect_realm_counts:
						var sc_a: Array = sect_realm_counts[sid_k]
						var lc_sum: int = 0
						for sc_cnt in sc_a:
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
				for s in sects_in_order:
					var sid: String = str(s.id)
					var st: String = str(s.get("state", "steady"))
					if st == "strained" or st == "collapsing":
						demands[sid] = 0
					else:
						demands[sid] = SectEconomy.intake(_gd, _db, s, int(living_count.get(sid, 0)))
				claims = allocate_claims(sects_in_order, demands, pool.size())
			else:
				# Legacy non-continent WorldGenerator worlds lack invested tracks; preserve compatible intake share.
				var share_sect: float = float(ProgressionEdges.config(_gd).npc.get("intake_sect_share", 0.9))
				var target_total: int = clampi(int(round(float(pool.size()) * share_sect)), 0, pool.size())
				var demands: Dictionary = {}
				for s in sects_in_order:
					demands[str(s.id)] = maxi(target_total, 1)
				claims = allocate_claims(sects_in_order, demands, target_total)
			# Pre-resolve per-candidate birthplace & kin sects and per-sect HQ provinces once (zero DB lookups inside fill_claims)
			var cand_bp := {}
			var cand_kin := {}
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
			var sect_hq_prov := {}
			var sect_reg_set := {}
			for s in sects_in_order:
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
					return str(bp.get("territory", "")) == sid or (sect_reg_set[sid] as Dictionary).has(str(bp.get("region_id", "")))
				if str(bp.get("holder", "")) == sid or str(bp.get("sect_id", "")) == sid or str(bp.get("territory", "")) == sid:
					return true
				var hq_prov: String = str(sect_hq_prov.get(sid, ""))
				if hq_prov != "":
					return str(bp.get("province_id", "")) == hq_prov
				var lord_id: String = str(sect.get("lord_id", ""))
				if lord_id != "" and str(bp.get("territory", "")) == lord_id and str(bp.get("region_id", "")) == str(sect.get("region_id", "")):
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
			var res: Dictionary = SectAdmission.fill_claims(_gd, sects_in_order, claims, pool, home_fn, kin_fn)
			for s in sects_in_order:
				var sid: String = str(s.id)
				for stub in res.admitted.get(sid, []):
					var mid: String = SectEconomy.pick_master(_gd, _db, s, 0, rng, master_cache)
					var opts_a := {
						"realm_index": 0, "stage": 0, "age": 16.0,
						"sect_id": sid, "sect_rank": "ngoai_mon",
						"location_id": str(s.get("hq_place_id", "")),
						"birthplace": str(stub.birthplace),
						"linh_can": stub.linh_can, "take_linh_can": true, "skip_power": skip_pow,
						"thien_phu": stub.thien_phu,
						"master_id": mid,
					}
					var par_rec: Dictionary = stub.parent_rec as Dictionary
					if not par_rec.is_empty():
						opts_a["parent_traits"] = [par_rec.get("npc_traits", {})]
					var pid_a: String = _builds.create_person(rng, opts_a)
					s.members.append(pid_a)
					var rec_a: Dictionary = _db.get_record("people", pid_a)
					if not par_rec.is_empty():
						Families.link(_gd, _db, rec_a, par_rec, Ties.now(_db), false, idx)
					all_born.append(rec_a)
			for stub in res.loose:
				var opts_l := {
					"realm_index": 0, "stage": 0, "age": 16.0,
					"sect_id": "", "sect_rank": "",
					"location_id": str(stub.location_id),
					"birthplace": str(stub.birthplace),
					"linh_can": stub.linh_can, "take_linh_can": true, "skip_power": skip_pow,
					"thien_phu": stub.thien_phu,
				}
				var par_rec_l: Dictionary = stub.parent_rec as Dictionary
				if not par_rec_l.is_empty():
					opts_l["parent_traits"] = [par_rec_l.get("npc_traits", {})]
				var pid_l: String = _builds.create_person(rng, opts_l)
				var rec_l: Dictionary = _db.get_record("people", pid_l)
				if not par_rec_l.is_empty():
					Families.link(_gd, _db, rec_l, par_rec_l, Ties.now(_db), false, idx)
				all_born.append(rec_l)
		else:
			for stub in pool:
				var opts_f := {
					"realm_index": 0, "stage": 0, "age": 16.0,
					"sect_id": "", "sect_rank": "",
					"location_id": str(stub.location_id),
					"birthplace": str(stub.birthplace),
					"linh_can": stub.linh_can, "take_linh_can": true, "skip_power": skip_pow,
					"thien_phu": stub.thien_phu,
				}
				var par_rec_f: Dictionary = stub.parent_rec as Dictionary
				if not par_rec_f.is_empty():
					opts_f["parent_traits"] = [par_rec_f.get("npc_traits", {})]
				var pid_f: String = _builds.create_person(rng, opts_f)
				var rec_f: Dictionary = _db.get_record("people", pid_f)
				if not par_rec_f.is_empty():
					Families.link(_gd, _db, rec_f, par_rec_f, Ties.now(_db), false, idx)
				all_born.append(rec_f)
	if track_counts:
		var r_cnt_in: int = maxi(1, _gd.realms().size())
		var max_rl_in: int = r_cnt_in - 1
		for rec_b in all_born:
			var brl: int = clampi(int(rec_b.get("realm_index", 0)), 0, max_rl_in)
			var brid: String = str(place_region.get(str(rec_b.get("location_id", "")), ""))
			if brid != "":
				var bhr: Variant = heads_by_region.get(brid)
				if bhr == null:
					bhr = []
					(bhr as Array).resize(r_cnt_in)
					(bhr as Array).fill(0)
					heads_by_region[brid] = bhr
				(bhr as Array)[brl] = int((bhr as Array)[brl]) + 1
				var bnhr: Variant = nonplayer_heads_by_region.get(brid)
				if bnhr == null:
					bnhr = []
					(bnhr as Array).resize(r_cnt_in)
					(bnhr as Array).fill(0)
					nonplayer_heads_by_region[brid] = bnhr
				(bnhr as Array)[brl] = int((bnhr as Array)[brl]) + 1
				region_pop_count[brid] = int(region_pop_count.get(brid, 0)) + 1
			var bsid: String = str(rec_b.get("sect_id", ""))
			if bsid != "":
				var bsc: Variant = sect_realm_counts.get(bsid)
				if bsc == null:
					bsc = []
					(bsc as Array).resize(r_cnt_in)
					(bsc as Array).fill(0)
					sect_realm_counts[bsid] = bsc
				(bsc as Array)[brl] = int((bsc as Array)[brl]) + 1
	return all_born

## Living World Tick Formulas D: splits [param pool_size] across [param sects] given per-sect demands
## `{sect_id: d_s}` via largest remainder (ties to lower `str(sect.id)`). Returns `{sect_id: claim_s}`.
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
		var d_s: int = maxi(0, int(demands.get(sid, 0)))
		var exact: float = float(pool_size) * float(d_s) / float(total_d)
		var fl: int = int(floor(exact))
		claims[sid] = fl
		used += fl
		rems.append({"id": sid, "rem": exact - float(fl)})
	rems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: float = float(a.rem)
		var rb: float = float(b.rem)
		if not is_equal_approx(ra, rb):
			return ra > rb
		return str(a.id) < str(b.id))
	var left: int = pool_size - used
	for k in mini(left, rems.size()):
		var sid: String = str(rems[k].id)
		claims[sid] = int(claims[sid]) + 1
	return claims

## One new Qi Refining cultivator, age 16. When [param parent] is non-empty, rolls the child's root from the parent's
## location province and joins the parent's active sect only if the root passes outer admission (sects.md F21); else
## starts loose at the parent's location.
func new_cultivator(rng: RandomNumberGenerator, parent: Dictionary = {}, idx: Dictionary = {}) -> void:
	if not parent.is_empty():
		_birth_to_parent(rng, parent, idx)
		return
	var settled_info: Dictionary = settled_places()
	var bp_rec: Dictionary = _weighted_place(rng, settled_info.places, settled_info.weights)
	var bp_id: String = str(bp_rec.get("id", ""))
	var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, bp_rec))
	var npc: Dictionary = ProgressionEdges.config(_gd).npc
	var opts := {"realm_index": 0, "stage": 0, "age": 16.0, "location_id": bp_id, "birthplace": bp_id, "linh_can": lc}
	var sects: Array = _db.all("sects").filter(func(s): return str(s.get("status", "active")) == "active")
	var sect: Dictionary = {}
	if not sects.is_empty() and rng.randf() < float(npc.intake_sect_share):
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

# Spawns a child born to [param parent] at age 16 Qi Refining with root rolled from the parent's location province.
# Joins the parent's active sect at ngoai_mon iff the root passes SectAdmission.admits_outer; else stays loose.
func _birth_to_parent(rng: RandomNumberGenerator, parent: Dictionary, idx: Dictionary, master_cache: Variant = null, defer_pool_tp: bool = false) -> Dictionary:
	var bp_id: String = str(parent.get("location_id", ""))
	var parent_place: Dictionary = _db.get_record("places", bp_id) if bp_id != "" else {}
	var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, parent_place))
	var opts := {
		"realm_index": 0, "stage": 0, "age": 16.0,
		"location_id": bp_id, "birthplace": bp_id, "linh_can": lc,
		"parent_traits": [parent.get("npc_traits", {})],
	}
	var psect: Dictionary = _db.get_record("sects", str(parent.get("sect_id", ""))) if str(parent.get("sect_id", "")) != "" else {}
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
	Families.link(_gd, _db, rec, parent, Ties.now(_db), false, idx)
	return rec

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
		if is_instance_id_valid(db_id) and is_same(hd.get("db"), _db) and is_same(hd.get("gd"), _gd) \
				and int(hd.get("n_pl", -1)) == n_pl \
				and int(hd.get("h_cnt", -1)) == h_cnt \
				and int(hd.get("h_sig", -1)) == h_sig:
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
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("continent_id", 0))
		var cb: int = int(b.get("continent_id", 0))
		if ca != cb:
			return ca < cb
		return str(a.id) < str(b.id))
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

static func _weighted_place_cum(rng: RandomNumberGenerator, places: Array, cum: PackedFloat64Array, total: float) -> Dictionary:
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

# Sects F21 `home`: birthplace in a great sect's territory/regions, or a minor sect's seat province / held sites.
## Returns true if [param person] was born on [param sect]'s home ground (Sects F21).
func is_home_ground(sect: Dictionary, person: Dictionary) -> bool:
	return _is_home_ground(sect, person)


func _is_home_ground(sect: Dictionary, person: Dictionary) -> bool:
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
	if lord_id != "" and str(bp.get("territory", "")) == lord_id and str(bp.get("region_id", "")) == str(sect.get("region_id", "")):
		return true
	return str(sect.get("region_id", "")) != "" and str(bp.get("region_id", "")) == str(sect.get("region_id", ""))

# Sects F21 `kin`: true when a parent or grandparent in WorldDB is a living member of [param sect].
## Returns true if a living parent or grandparent of [param person] belongs to [param sect] (Sects F21).
func is_sect_kin(sect: Dictionary, person: Dictionary) -> bool:
	return _is_sect_kin(sect, person)


func _is_sect_kin(sect: Dictionary, person: Dictionary) -> bool:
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

# Sects F17: the sect a new cultivator joins, weighted by each sect's intake this season (a sect at or over its target
# takes none); any sect when none has room (as before the economy).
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
	if w.is_empty():
		return RngUtils.pick(rng, sects)
	return _db.get_record("sects", str(RngUtils.weighted_pick(rng, w).id))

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
	var is_news: bool = _is_newsworthy(type, people, refs)
	var text_key: String = "history." + type
	var eid: String = _db.log_event(year, season, type, text, people, places, [], {
		"refs": refs,
		"news": is_news,
		"text_key": text_key,
		"text_params": text_params,
	})
	var ev_rec: Dictionary = _db.get_record("events", eid)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = text_key
		ev_rec["text_params"] = text_params.duplicate(true)
	return eid

## Living World Tick Rule 12: determines whether a tick event reaches the player as tin đồn (`news: true`).
func _is_newsworthy(type: String, people: Array, refs: Dictionary) -> bool:
	for pid in people:
		var spid: String = str(pid)
		if spid == "":
			continue
		if spid == tick_player_id or tick_met_set.has(spid):
			return true
		var rec: Dictionary = _db.peek_record("people", spid)
		if rec.is_empty():
			continue
		if bool(rec.get("met_player", false)) or int(rec.get("attitude", 0)) != 0:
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
			if sid != "":
				var s: Dictionary = _db.get_record("sects", sid)
				if str(s.get("leader_id", "")) == vid:
					return true
			return false
		"tick_succession":
			var succ: Dictionary = _db.peek_record("people", str(refs.get("a", "")))
			var sid: String = str(succ.get("sect_id", ""))
			var s: Dictionary = _db.get_record("sects", sid) if sid != "" else {}
			return str(s.get("kind", "")) == "great"
		"tick_duel":
			for k in ["a", "b"]:
				var p: Dictionary = _db.peek_record("people", str(refs.get(k, "")))
				if int(p.get("realm_index", 0)) >= 3 or str(p.get("cast_key", "")) != "":
					return true
			return false
	return false


const _STUB_KEEP_KEYS: PackedStringArray = [
	"id", "name", "alive", "gender", "is_beast", "nickname", "species", "family_id",
	"realm_index", "stage", "sect_id", "sect_rank", "age", "born_year", "birthplace",
	"death_year", "died_year", "death_season", "died_season", "death_cause",
	"killer_id", "killer", "heir_id", "heir", "location_id", "death_place_id",
	"created_by", "parent_id", "master_id",
	"breakthrough_ages", "hoa_than_root_tier", "ever_joined_sect", "player_milestones",
]
