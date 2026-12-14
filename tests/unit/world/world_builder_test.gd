extends DaoTestSuite
## WorldBuilder (design/gdd/world-generation.md Core Rules 1-15, Formulas A-D): a new game's world is continent 11
## with its authored history. One world is built per suite (a full build takes seconds) and only read by the tests.

const SEED := "4242"

var _b: WorldBuilder
var _db: WorldDB


func before() -> void:
	super()
	var r := rng(4242)
	_b = WorldBuilder.new(game_data(), TestFixtures.tree())
	_db = _b.generate(r, SEED)


func _cloned_gd(patch_fn: Callable) -> GameData:
	var base := game_data()
	var files: Dictionary = base.registry.files().duplicate()
	patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func _hist() -> Dictionary:
	return game_data().file("world_history")


func test_the_world_builds_with_no_errors_at_the_authored_start_year() -> void:
	assert_true(_b.errors.is_empty(), "no errors: %s" % str(_b.errors))
	assert_eq(_b.current_year, 1200, "Core Rule 11: every game starts in year 1,200")


func test_the_base_is_the_authored_continent() -> void:
	var cont: Dictionary = game_data().file("world_continent")
	var base: Array = _db.find("places", func(p): return p.has("continent_id"))
	assert_eq(base.size(), cont.places.size(), "every continent place")
	assert_eq(_db.find("places", func(p): return bool(p.get("famous", false))).size(), _hist().famous_sites.size(), "the famous sites")
	assert_eq(_db.find("places", func(p): return bool(p.get("hidden", false))).size(), _hist().hidden_slots.size(), "a hidden place per slot")
	assert_eq(_db.count("regions"), cont.regions.size(), "every region")
	for p in _db.all("places"):
		assert_true(str(p.region_id) != "", "%s sits in a region" % p.name)
		assert_true(p.has("qi") and float(p.density) >= 0.3, "%s carries its Formula C qi" % p.name)


func test_hidden_places_sit_on_their_rolled_tiles_and_blessed_lands_give_layer_3() -> void:
	for s in _hist().hidden_slots:
		var roll: Dictionary = _b.ledger[str(s.slot)]
		var place: Dictionary = _db.get_record("places", str(roll.place_id))
		assert_eq(place.tile, roll.tile, "%s is at its rolled tile" % s.slot)
		assert_true(bool(place.hidden), "%s is hidden until found" % s.slot)
	var famous_land: Array = _db.find("places", func(p): return bool(p.get("famous", false)) and str(p.kind) == "blessed_land")
	assert_false(famous_land.is_empty(), "famous blessed lands are places")
	var l3: Array = LandQi.active_layer3(famous_land[0].qi)
	assert_false(l3.is_empty(), "a famous blessed land's layer 3 is active from the start")
	var hidden_l3: Array = _db.all("places").filter(func(p): return Array(p.qi.get("layer3", [])).any(func(x): return str(x.slot) != ""))
	for p in hidden_l3:
		for item in p.qi.layer3:
			if str(item.slot) != "":
				assert_false(bool(item.active), "a hidden blessed land's layer 3 waits until it is found")


func test_routes_become_symmetric_links_timed_by_formula_d() -> void:
	var travel: Dictionary = game_data().file("travel_rules")
	for p in _db.all("places"):
		for l in p.links:
			var back: Array = _db.get_record("places", str(l.to)).links.filter(func(x): return str(x.to) == str(p.id))
			assert_eq(back.size(), 1, "%s -> %s has its way back" % [p.name, l.to])
			assert_true(float(l.seasons) > 0.0, "a trip takes time")
	for rt in game_data().file("world_continent").routes:
		var a: Dictionary = _db.get_record("places", _b.place_ids[int(rt.a)])
		var link: Array = a.links.filter(func(x): return str(x.to) == _b.place_ids[int(rt.b)])
		assert_true(float(link[0].seasons) <= ContinentData.trip_seasons(rt, travel) + 0.001, "Formula D: the quicker of a pair's routes")


func test_the_fifty_sects_start_as_authored_with_their_leaders() -> void:
	var active: Array = _db.find("sects", func(s): return s.status == "active")
	assert_eq(active.size(), 50, "7 great and 23 minor sects, and the 20 provinces-v2 sects (2026-11-24)")
	for s in active:
		var leader: Dictionary = _db.get_record("people", str(s.leader_id))
		assert_true(bool(leader.get("alive", false)), "%s has a living leader" % s.name)
		assert_eq(str(leader.get("sect_rank", "")), "tong_chu", "%s's leader is its head" % s.name)
		assert_eq(str(_db.get_record("places", str(s.hq_place_id)).sect_id), str(s.id), "%s's seat is its place" % s.name)
	var tx: Dictionary = _db.find("sects", func(s): return str(s.get("key", "")) == "thien_xu")[0]
	assert_eq(int(tx.treasury), 140000, "Thiên Xu Tông's authored treasury")
	assert_eq(str(tx.alignment), "trung", "and its alignment")
	assert_eq(_db.find("sects", func(s): return s.status == "fallen").size(), _hist().fallen_sects.size(), "the fallen sects are history")


func test_the_chronicle_and_annals_are_the_event_log_in_order() -> void:
	var events: Array = _db.all("events")
	var chronicle: Array = []
	var way_facts: Array = []
	for e in events:
		if str(e.get("type", "")) == "npc_dao_way":
			way_facts.append(e)
		else:
			chronicle.append(e)
	assert_eq(chronicle.size(), _hist().events.size(), "every landmark and annal, nothing generated")
	var last: int = -1
	for e in chronicle:
		assert_true(int(e.year) >= last, "ordered by year")
		last = int(e.year)
		assert_true(bool(e.data.get("authored", false)), "authored")
	var c001: Array = chronicle.filter(func(e): return str(Dictionary(e.get("data", {})).get("id", "")) == "C001")
	assert_eq(c001.size(), 1, "C001 landmark present")
	assert_eq(str(c001[0].text), str(_hist().events.filter(func(e): return str(e.id) == "C001")[0].text_vi), "canon Vietnamese text")
	# AC-DAO-25 (dao.md Rule 11): each living Way-bearing NPC logs exactly one WorldDB npc_dao_way fact at start year.
	var way_holders: int = _db.find("people", func(p): return bool(p.get("alive", false)) and not Array(p.get("ways_unlocked", [])).is_empty()).size()
	assert_eq(way_facts.size(), way_holders, "exactly one npc_dao_way fact per living Way-bearing NPC")
	for wf in way_facts:
		assert_true(bool(Dictionary(wf.get("data", {})).get("fact", false)), "npc_dao_way marked as WorldDB fact")
		assert_eq(int(wf.year), 1200, "npc_dao_way fact stamped at start year 1200")


func test_the_fixed_cast_is_the_same_in_every_game() -> void:
	var odb: WorldDB = TestFixtures.cached_world(7)
	var other_by_key := {}
	for rec in odb.all("people"):
		var ck: String = str(rec.get("cast_key", ""))
		if ck != "":
			other_by_key[ck] = rec
	for p in _hist().people:
		var a: Dictionary = _db.get_record("people", _b.person_ids[str(p.key)])
		var b: Dictionary = other_by_key.get(str(p.key), {})
		assert_false(b.is_empty(), "%s exists in another game" % p.key)
		assert_eq(str(a.name), str(p.name), "%s by name" % p.key)
		assert_eq(bool(a.alive), bool(p.alive), "%s alive as authored" % p.key)
		if bool(p.alive):
			assert_eq(int(a.realm_index), game_data().realm_index(str(p.realm)), "%s at the authored realm" % p.key)
			assert_eq(int(a.age), 1200 - int(p.born), "%s at the authored age" % p.key)
			assert_eq(a.linh_can, b.linh_can, "%s has the same root in another game" % p.key)


func test_realm_headcounts_meet_formula_a_exactly() -> void:
	var weights: Array = [3882.0, 844.0, 220.0, 50.0, 4.0]
	assert_eq(WorldBuilder.realm_targets(5000, weights), [3882, 844, 220, 50, 4], "Formula A's canonical targets at 5,000")
	assert_eq(WorldBuilder.realm_targets(2500, weights), [1941, 422, 110, 25, 2], "and at 2,500")
	var lr_weights: Array = [3936.0, 844.0, 191.0, 27.0, 3.0]
	assert_eq(WorldBuilder.realm_targets(5000, lr_weights), [3935, 844, 191, 27, 3], "Formula A largest-remainder rounding at 5,000")
	# the test data's world is small (fast fixtures), so the cast can exceed a realm's target there
	var pc: Dictionary = game_data().world_gen().people
	var n: int = maxi(int(pc.world_cultivators), int(pc.world_cultivators_min))
	var targets: Array = WorldBuilder.realm_targets(n, game_data().world_gen().realm_distribution.map(func(x): return float(x.weight)))
	var cast := [0, 0, 0, 0, 0]
	for p in _hist().people:
		if bool(p.alive):
			cast[game_data().realm_index(str(p.realm))] += 1
	var by := [0, 0, 0, 0, 0]
	for p in _db.find("people", func(x): return x.alive and not x.get("is_beast", false)):
		by[int(p.realm_index)] += 1
	for r in 5:
		assert_eq(by[r], maxi(int(targets[r]), int(cast[r])), "realm %d: the cast plus F_r = T_r - K_r (Formula B)" % r)


func test_hidden_spots_are_keyed_on_seed_and_slot_alone() -> void:
	var places_and_secrets: int = _b.ledger.values().filter(func(x): return str(x.family) in ["slot", "tile_secret"]).size()
	assert_eq(places_and_secrets, _hist().hidden_slots.size() + _hist().tile_secrets.size(), "every slot and tile secret rolled")
	var again := WorldBuilder.new(game_data(), TestFixtures.tree())
	again._seed = SEED
	for s in _hist().hidden_slots:
		var i: int = again.slot_pick("slot", str(s.slot), s.candidates.size())
		assert_eq(_b.ledger[str(s.slot)].tile, s.candidates[i], "%s: the same pick, whatever else ran" % s.slot)
	var meta: Dictionary = _db.get_record("world", "w_meta")
	assert_eq(meta.ledger.size(), _b.ledger.size(), "the ledger is saved with the world")
	var changed: int = 0
	again._seed = "another"
	for s in _hist().hidden_slots:
		if again.slot_pick("slot", str(s.slot), s.candidates.size()) != int(_b.ledger[str(s.slot)].candidate):
			changed += 1
	assert_true(changed > 0, "another seed moves some hidden places")


func test_random_members_join_inside_the_history() -> void:
	var checked: int = 0
	for s in _db.find("sects", func(x): return x.status == "active"):
		for mid in s.members:
			var m: Dictionary = _db.get_record("people", str(mid))
			if not m.has("joined_year"):
				continue
			checked += 1
			assert_true(int(m.joined_year) >= int(s.founded_year), "no one joins before the founding")
			assert_true(int(m.joined_year) <= 1200, "or after the start")
			assert_true(int(m.joined_year) - int(m.born_year) >= 16, "or before 16")
			if str(m.get("master_id", "")) != "":
				var master: Dictionary = _db.get_record("people", str(m.master_id))
				assert_true(int(master.realm_index) > int(m.realm_index), "a master is of a higher realm")
	var random: int = _db.find("people", func(x): return x.alive and str(x.get("created_by", "")) == "worldgen").size()
	assert_true(checked > 0, "random cultivators join sects")
	assert_eq(checked, random, "in the small test world every random cultivator finds a sect place (F17 targets exceed it)")


func test_a_game_never_writes_into_the_shared_continent_data() -> void:
	# a regression: place qi was shared with the loaded world_continent.json, so works, rents and found blessed lands
	# leaked into the game data and into later games
	var p: Dictionary = _db.find("places", func(x): return x.has("continent_id"))[0]
	p.qi["residences"] = {"probe": {"grade": 1}}
	var src: Array = game_data().file("world_continent").places.filter(func(x): return int(x.id) == int(p.continent_id))
	assert_false(src[0].qi.has("residences"), "the game's place qi is its own copy")
	p.qi.erase("residences")


func test_a_game_never_writes_into_the_shared_sect_history() -> void:
	# a regression: sect levels were the loaded world_history.json dictionary, so a sect's growth in one game
	# (Sects F1's level refresh) became the next game's authored start (seen as balance lives depending on the lives
	# run before them in one process)
	var rec: Dictionary = _db.find("sects", func(x): return str(x.get("status", "")) == "active")[0]
	var src: Dictionary = _hist().sects.filter(func(x): return str(x.key) == str(rec.key))[0]
	var authored: int = int(src.levels.military)
	rec.levels["military"] = authored + 5
	assert_eq(int(src.levels.military), authored, "the game's sect levels are its own copy")
	rec.levels["military"] = authored
	if rec.leans is Array:
		assert_false(is_same(rec.leans, src.get("leans")), "the game's sect leans are its own copy")


# --- Social schema, master ties, fallen sect ruins, and canonical legendary item spawning --------


func test_master_ties_import_unmirrored_flagship_bonds_without_stomping_conflicts() -> void:
	# Unmirrored ties[kind="master"] in world_history.json (a=disciple, b=master) must populate
	# BOTH person["master_id"] and the pinned su_do tie in Ties.
	var unmirrored_pairs := [
		["tham_chieu_anh", "tu_nhat_minh"],
		["van_thanh_le", "thai_le_tuyet"],
		["do_thanh_tieu", "bo_hanh_lam"],
		["tong_hong_tu", "nghe_hong_dau"],
	]
	for pair in unmirrored_pairs:
		var d_key: String = pair[0]
		var m_key: String = pair[1]
		var did: String = str(_b.person_ids.get(d_key, ""))
		var mid: String = str(_b.person_ids.get(m_key, ""))
		assert_true(did != "" and mid != "", "%s and %s exist" % [d_key, m_key])
		var disciple: Dictionary = _db.get_record("people", did)
		assert_eq(str(disciple.get("master_id", "")), mid, "%s master_id set to %s" % [d_key, m_key])
		assert_eq(Ties.master_of(_db, did), mid, "Ties.master_of(%s) sees %s" % [d_key, m_key])
		assert_true(Ties.has_pin(_db, mid, did, "su_do"), "su_do pin exists for %s -> %s" % [m_key, d_key])

	# Mirrored master tie remains intact.
	var vth_id: String = str(_b.person_ids.get("ve_tinh_han", ""))
	var tnm_id: String = str(_b.person_ids.get("tu_nhat_minh", ""))
	assert_eq(str(_db.get_record("people", vth_id).get("master_id", "")), tnm_id, "mirrored ve_tinh_han master preserved")
	assert_eq(Ties.master_of(_db, vth_id), tnm_id, "mirrored ve_tinh_han su_do preserved")

	# Conflict protection: du_chuc_nhi already has people[].master = "phan_co_dang"; ties[kind="master"]
	# pointing to chu_xich_thiet must NOT stomp existing valid master_id.
	var dcn_id: String = str(_b.person_ids.get("du_chuc_nhi", ""))
	var pcd_id: String = str(_b.person_ids.get("phan_co_dang", ""))
	assert_eq(str(_db.get_record("people", dcn_id).get("master_id", "")), pcd_id, "existing master_id not stomped on conflict")
	assert_eq(Ties.master_of(_db, dcn_id), pcd_id, "Ties.master_of keeps non-stomped master")


func test_social_schema_passthrough_and_elderly_aged_old_consistency() -> void:
	# Real world: CANON_OLD_CAST members get aged_old=true AND visual_age_band=="elderly".
	for old_key in ["thoi_khinh_hong", "thai_le_tuyet"]:
		var pid: String = str(_b.person_ids.get(old_key, ""))
		var rec: Dictionary = _db.get_record("people", pid)
		assert_true(bool(rec.get("aged_old", false)), "%s has aged_old=true" % old_key)
		assert_eq(str(rec.get("visual_age_band", "")), "elderly", "%s aged_old backfills visual_age_band=elderly" % old_key)
	for s in _db.find("sects", func(x): return str(x.get("status", "")) == "active"):
		assert_true(str(s.get("marriage_policy", "")) != "", "active sect %s has marriage_policy" % s.key)

	# Synthetic check via _apply_social_fields:
	# 1. visual_age_band == "elderly" forces aged_old = true even when aged_old was absent/false.
	var rec_elderly := {"id": "p_syn_1", "age": 40.0}
	WorldBuilder._apply_social_fields(rec_elderly, {
		"visual_age_band": "elderly",
		"marital_status": "vowed_widow",
		"romance_open": false,
		"late_spouse": "Trần Minh",
		"late_dao_lu": "dead_spouse_key",
	})
	assert_true(bool(rec_elderly.get("aged_old", false)), "visual_age_band=elderly sets aged_old=true")
	assert_eq(str(rec_elderly.get("visual_age_band", "")), "elderly")
	assert_eq(str(rec_elderly.get("marital_status", "")), "vowed_widow")
	assert_false(bool(rec_elderly.get("romance_open", true)))
	assert_eq(str(rec_elderly.get("late_spouse", "")), "Trần Minh")
	assert_eq(str(rec_elderly.get("late_dao_lu", "")), "dead_spouse_key")

	# 2. aged_old == true with empty visual_age_band sets visual_age_band = "elderly".
	var rec_aged := {"id": "p_syn_2", "aged_old": true}
	WorldBuilder._apply_social_fields(rec_aged, {})
	assert_eq(str(rec_aged.get("visual_age_band", "")), "elderly", "aged_old=true backfills visual_age_band=elderly")
	assert_eq(str(rec_aged.get("marital_status", "")), "", "absent marital_status defaults to empty string")
	assert_false(bool(rec_aged.get("romance_open", true)), "absent romance_open defaults to false")
	assert_eq(str(rec_aged.get("late_spouse", "")), "", "absent late_spouse defaults to empty string")
	assert_eq(str(rec_aged.get("late_dao_lu", "")), "", "absent late_dao_lu defaults to empty string")

	# 3. Youthful romance_open flag passes through without setting aged_old.
	var rec_open := {"id": "p_syn_3"}
	WorldBuilder._apply_social_fields(rec_open, {"visual_age_band": "prime", "marital_status": "single", "romance_open": true})
	assert_false(bool(rec_open.get("aged_old", false)), "prime visual_age_band leaves aged_old false")
	assert_eq(str(rec_open.get("visual_age_band", "")), "prime")
	assert_eq(str(rec_open.get("marital_status", "")), "single")
	assert_true(bool(rec_open.get("romance_open", false)))


func test_sect_marriage_policy_and_fallen_sect_ruin_resolution() -> void:
	# Clone game data to patch marriage_policy on a sect and fallen_sects[].ruin (int, numeric string, null, empty).
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var wh: Dictionary = (files["world_history"] as Dictionary).duplicate(true)
		for s in wh.get("sects", []):
			if str(s.get("key", "")) == "le_hoa":
				s["marriage_policy"] = "celibate_strict"
			elif str(s.get("key", "")) == "thien_xu":
				s.erase("marriage_policy")
		for f in wh.get("fallen_sects", []):
			match str(f.get("key", "")):
				"khong_son":
					f["ruin"] = 213
				"xich_thanh":
					f["ruin"] = "215"
				"han_giang":
					f["ruin"] = null
				"thon_hai":
					f["ruin"] = ""
		files["world_history"] = wh
	)
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	wb._db = WorldDB.new()
	wb._cd = ContinentData.from_game_data(gd)
	wb._hist = gd.file(WorldBuilder.HISTORY_FILE)
	wb._cfg = gd.world_gen().get("continent", {})
	wb._step_base()
	wb._step_sects()

	# Sect marriage_policy
	var le_hoa: Dictionary = wb._db.get_record("sects", str(wb.sect_ids["le_hoa"]))
	var thien_xu: Dictionary = wb._db.get_record("sects", str(wb.sect_ids["thien_xu"]))
	assert_eq(str(le_hoa.get("marriage_policy", "")), "celibate_strict", "authored marriage_policy passes through")
	assert_eq(str(thien_xu.get("marriage_policy", "")), "open", "missing marriage_policy defaults to open")

	# Fallen sect ruin mappings
	var p213: String = str(wb.place_ids[213])
	var p215: String = str(wb.place_ids[215])
	var ks: Dictionary = wb._db.get_record("sects", str(wb.sect_ids["khong_son"]))
	var xt: Dictionary = wb._db.get_record("sects", str(wb.sect_ids["xich_thanh"]))
	var hg: Dictionary = wb._db.get_record("sects", str(wb.sect_ids["han_giang"]))
	var th: Dictionary = wb._db.get_record("sects", str(wb.sect_ids["thon_hai"]))
	assert_eq(str(ks.get("hq_place_id", "")), p213, "int ruin 213 resolves to WorldDB place_id")
	assert_eq(str(ks.get("region_id", "")), str(wb._db.get_record("places", p213).get("region_id", "")), "fallen sect inherits ruin region_id")
	assert_eq(str(ks.get("ruin_slot", "")), "", "absent ruin_slot stays empty string (not <null>)")
	assert_eq(str(xt.get("hq_place_id", "")), p215, "string ruin '215' resolves to WorldDB place_id")
	assert_eq(str(xt.get("region_id", "")), str(wb._db.get_record("places", p215).get("region_id", "")))
	assert_eq(str(hg.get("hq_place_id", "")), "", "null ruin resolves to empty string")
	assert_eq(str(th.get("hq_place_id", "")), "", "empty string ruin resolves to empty string")


func test_real_world_legendary_items_spawn_canonically_for_held_and_lost() -> void:
	# Held relics not in cast_builds MUST spawn on their canonical living cast holders, NOT random non-cast NPCs!
	var held_checks := [
		["pm-tieu-thieu-quan", "hoa_trieu_duong"],
		["mf-peach-spring-painting", "lac_dan_thanh"],
	]
	for hc in held_checks:
		var named_id: String = hc[0]
		var holder_key: String = hc[1]
		var recs: Array = _db.named_items(named_id)
		assert_eq(recs.size(), 1, "%s spawned exactly once" % named_id)
		assert_eq(str(recs[0].get("owner_id", "")), str(_b.person_ids[holder_key]), "%s held by canonical %s" % [named_id, holder_key])
		assert_false(bool(recs[0].get("lost", false)), "%s is not marked lost" % named_id)

	# Lost relics at hidden slots (A-1..A-5) MUST spawn at their rolled ledger slot place_id!
	var slot_checks := [
		["hs-north-wind-breath", "A-1"],
		["hs-purple-smoke-furnace", "A-2"],
		["tx-iron-horse-banner", "A-3"],
		["hs-blazing-sun-fan", "A-4"],
		["hs-fifth-month-plum", "A-5"],
	]
	for sc in slot_checks:
		var named_id: String = sc[0]
		var slot_id: String = sc[1]
		var expected_place: String = str(_b.ledger[slot_id].get("place_id", ""))
		var recs: Array = _db.named_items(named_id)
		assert_eq(recs.size(), 1, "%s spawned exactly once" % named_id)
		assert_eq(str(recs[0].get("owner_id", "")), expected_place, "%s placed at hidden slot %s" % [named_id, slot_id])
		assert_true(bool(recs[0].get("lost", false)), "%s marked lost" % named_id)

	# Lost relic at continent place ID 219 (Kim Cốc Thành).
	var pearl_recs: Array = _db.named_items("mf-green-pearl")
	assert_eq(pearl_recs.size(), 1, "mf-green-pearl spawned once")
	assert_eq(str(pearl_recs[0].get("owner_id", "")), str(_b.place_ids[219]), "mf-green-pearl placed at #219 Kim Cốc Thành")
	assert_true(bool(pearl_recs[0].get("lost", false)), "mf-green-pearl marked lost")

	# Lost relic at famous_site ("Thiết Mã Cảnh").
	var famous_tmc: Array = _db.find("places", func(p): return bool(p.get("famous", false)) and str(p.get("name", "")) == "Thiết Mã Cảnh")
	assert_eq(famous_tmc.size(), 1, "Thiết Mã Cảnh famous site exists")
	var tally_recs: Array = _db.named_items("tx-iron-horse-tally")
	assert_eq(tally_recs.size(), 1, "tx-iron-horse-tally spawned once")
	assert_eq(str(tally_recs[0].get("owner_id", "")), str(famous_tmc[0].id), "tx-iron-horse-tally placed at Thiết Mã Cảnh")
	assert_true(bool(tally_recs[0].get("lost", false)), "tx-iron-horse-tally marked lost")

	# Lost relic at feature tile [244, 211] (Thanh Sương) spawns lost at the nearest wild place deterministically.
	var ts_recs: Array = _db.named_items("lh-thanh-suong")
	assert_eq(ts_recs.size(), 1, "lh-thanh-suong spawned once")
	assert_true(bool(ts_recs[0].get("lost", false)), "lh-thanh-suong marked lost")
	assert_eq(_db.table_of(str(ts_recs[0].get("owner_id", ""))), "places", "lh-thanh-suong placed at a place")


func test_synthetic_legendary_key_held_dead_fallback_and_lost_place_slot() -> void:
	# Isolated unit test of _step_named_items() with explicit legendary_key links:
	# - Held relic with living cast holder -> assigned to that cast holder.
	# - Held relic whose canonical holder is dead -> falls back to canonical place and marked lost.
	# - Lost relic with explicit place id and lost relic with explicit slot id -> spawned at exact place/slot.
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var named_doc: Dictionary = (files["items_named"] as Dictionary).duplicate(true)
		var base_tpl: Dictionary = (named_doc["named"][0] as Dictionary).duplicate(true)
		var mk_tpl := func(tid: String, tname: String, lkey: String) -> Dictionary:
			var d: Dictionary = base_tpl.duplicate(true)
			d["id"] = tid
			d["name"] = tname
			d["unique"] = true
			d["grade"] = 4
			d["effects"] = []
			d["arts"] = []
			d["wards"] = []
			d["reserve_arts"] = []
			if lkey != "":
				d["legendary_key"] = lkey
			return d
		named_doc["named"] = [
			mk_tpl.call("syn-leg-held", "Syn Held Relic", "syn_held"),
			mk_tpl.call("syn-leg-dead-holder", "Syn Dead Holder Relic", "syn_dead_holder"),
			mk_tpl.call("syn-leg-lost-place", "Syn Lost Place Relic", "syn_lost_place"),
			mk_tpl.call("syn-leg-lost-slot", "Syn Lost Slot Relic", "syn_lost_slot"),
		]
		files["items_named"] = named_doc
		var wh: Dictionary = (files["world_history"] as Dictionary).duplicate(true)
		wh["legendary_items"] = [
			{"key": "syn_held", "name": "Syn Held", "status": "held", "holder": "living_cast"},
			{"key": "syn_dead_holder", "name": "Syn Dead", "status": "held", "holder": "dead_cast", "place": 216},
			{"key": "syn_lost_place", "name": "Syn Place", "status": "lost", "place": 220},
			{"key": "syn_lost_slot", "name": "Syn Slot", "status": "lost", "slot": "A-6"},
		]
		files["world_history"] = wh
	)
	var db := WorldDB.new()
	Ties.set_now(db, 4800)
	var tree := TestFixtures.tree()
	var wb := WorldBuilder.new(gd, tree)
	wb._db = db
	wb._builds = BuildGenerator.new(gd, tree, db)
	wb._items = ItemFactory.new(gd)
	wb._hist = gd.file(WorldBuilder.HISTORY_FILE)
	wb._cfg = gd.world_gen().get("continent", {})
	wb.current_year = 1200

	var p_wild: String = db.add("places", {"name": "Wild Peak", "kind": "peak", "tile": [10, 10]})
	var p_216: String = db.add("places", {"name": "Hàn Giang Môn", "kind": "ruin", "continent_id": 216, "tile": [20, 20]})
	var p_220: String = db.add("places", {"name": "Vân Môn Thành", "kind": "ruin", "continent_id": 220, "tile": [30, 30]})
	var p_a6: String = db.add("places", {"name": "Động phủ A-6", "kind": "abode", "hidden": true, "slot": "A-6", "tile": [40, 40]})
	wb.place_ids = {216: p_216, 220: p_220}
	wb.ledger = {"A-6": {"family": "slot", "kind": "abode", "place_id": p_a6, "tile": [40, 40], "candidate": 0}}

	var r_gen := rng(99)
	var living_pid: String = wb._builds.create_person(r_gen, {"realm_index": 3, "location_id": p_wild, "name": "Living Master"})
	db.get_record("people", living_pid)["cast_key"] = "living_cast"
	var dead_pid: String = db.add("people", {"name": "Dead Master", "alive": false, "cast_key": "dead_cast", "realm_index": 3})
	wb.person_ids = {"living_cast": living_pid, "dead_cast": dead_pid}

	var r_items := rng(1234)
	wb._step_named_items(r_items)

	var r_held: Array = db.named_items("syn-leg-held")
	assert_eq(r_held.size(), 1, "syn-leg-held spawned")
	assert_eq(str(r_held[0].get("owner_id", "")), living_pid, "held relic assigned to canonical living cast holder")
	assert_false(bool(r_held[0].get("lost", false)), "held relic not marked lost")

	var r_dead: Array = db.named_items("syn-leg-dead-holder")
	assert_eq(r_dead.size(), 1, "syn-leg-dead-holder spawned")
	assert_eq(str(r_dead[0].get("owner_id", "")), p_216, "dead canonical holder falls back to canonical place 216")
	assert_true(bool(r_dead[0].get("lost", false)), "dead-holder fallback relic marked lost")

	var r_place: Array = db.named_items("syn-leg-lost-place")
	assert_eq(r_place.size(), 1, "syn-leg-lost-place spawned")
	assert_eq(str(r_place[0].get("owner_id", "")), p_220, "lost relic with place=220 spawns at #220")
	assert_true(bool(r_place[0].get("lost", false)))

	var r_slot: Array = db.named_items("syn-leg-lost-slot")
	assert_eq(r_slot.size(), 1, "syn-leg-lost-slot spawned")
	assert_eq(str(r_slot[0].get("owner_id", "")), p_a6, "lost relic with slot='A-6' spawns at ledger A-6 place")
	assert_true(bool(r_slot[0].get("lost", false)))
