extends DaoTestSuite
## WorldBuilder (design/gdd/world-generation.md Core Rules 1-15, Formulas A-D): a new game's world is continent 11
## with its authored history. One world is built per suite (a full build takes seconds) and only read by the tests.

const SEED := "4242"

var _b: WorldBuilder
var _db: WorldDB


func before() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	_b = WorldBuilder.new(game_data(), TestFixtures.tree())
	_db = _b.generate(r, SEED)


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
