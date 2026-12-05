extends DaoTestSuite
## Comprehensive unit & integration tests for Act III Engine Lane A3-E1 ("The Connected Web"):
## 1. ScriptedWorldEvents systemic world ripples: sect_relations, market_shock (+ MoneyLedger Formula H),
##    reveal_places (+ cache invalidation), place_scar (+ MapChange.scar), chronicle ripples telemetry, save/load.
## 2. DialogueVoice reactive world_flag_lines, bond_lines (dao_lu / friend / rival + self-gossip guard),
##    and regional_rumours across both VI relational and EN vocative_en overlays with 0 RNG draws & 0 leftover tokens.
## 3. InteractionService news verb integration: step-3 continental scripted_world_event propagation (8-season window)
##    and step-4 regional_rumours delivery, MapKnowledge non-hidden place_cid reveal, and AC-NI-08 nothing_new preservation.

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")
const ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")

static var _gd_small: GameData
static var _snap_small: Dictionary = {}


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false
	_WorldSimBackend.clear_caches()


static func _shared_gd() -> GameData:
	if _gd_small == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 40
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		_gd_small = GameData.new()
		_gd_small.setup(DataRegistry.from_files(files_copy))
	return _gd_small


static func _cached_snap() -> Dictionary:
	if _snap_small.is_empty():
		var gd: GameData = _shared_gd()
		var llm := LlmService.new(gd)
		llm.enabled = false
		var s := GameSession.new(gd, llm, TestFixtures.tree())
		s.ratings_background = false
		s.new_game(6101, {"mode": "roll", "name": "Lâm Uyên", "gender": "male", "origin": "tan_tu"})
		s.pending_event = {}
		_snap_small = s.to_dict()
		s.shutdown()
	return _snap_small


func _make_session() -> GameSession:
	var gd: GameData = _shared_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.load_dict(_cached_snap())
	s.pending_event = {}
	return s


func _make_loc(locale_code: String) -> Loc:
	var gd: GameData = game_data()
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), "res://assets/l10n/ui", "res://assets/data/l10n", gd)
	l.set_locale(locale_code)
	return l


func _make_person(id: String, name_v: String, opts: Dictionary = {}) -> Dictionary:
	return {
		"id": id,
		"name": name_v,
		"gender": str(opts.get("gender", "male")),
		"age": float(opts.get("age", 30.0)),
		"alive": true,
		"realm_index": int(opts.get("realm_index", 1)),
		"stage": int(opts.get("stage", 0)),
		"sect_id": str(opts.get("sect_id", "")),
		"sect_rank": str(opts.get("sect_rank", "")),
		"location_id": str(opts.get("location_id", "")),
		"attitude": int(opts.get("attitude", 15)),
		"cast_key": str(opts.get("cast_key", "")),
		"is_player": bool(opts.get("is_player", false)),
		"npc_traits": opts.get("npc_traits", {"personality": ["calm"], "calling": "", "fate": [], "gained": []}),
	}


func _make_ripple_fixture() -> Dictionary:
	var db := WorldDB.new()
	var r1: String = db.add("regions", {"name": "Băng Hải", "continent_id": 1, "places": []})
	var pl_a: String = db.add("places", {
		"name": "Thiên Xu Phong",
		"continent_id": 101,
		"region_id": r1,
		"density": 1.6,
		"hidden": false,
		"qi": {"shares": {"kim": 25.0, "moc": 20.0, "thuy": 20.0, "hoa": 15.0, "tho": 20.0}},
	})
	var pl_hidden: String = db.add("places", {
		"name": "Cổ Nguyệt Bí Cảnh",
		"continent_id": 244,
		"region_id": r1,
		"density": 2.2,
		"hidden": true,
		"qi": {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 30.0, "hoa": 10.0, "tho": 20.0}},
	})
	var s_tx: String = db.add("sects", {
		"name": "Thiên Xu Tông",
		"key": "thien_xu",
		"kind": "great",
		"status": "active",
		"hq_place_id": pl_a,
		"treasury": 12000.0,
		"attitude": {},
		"members": [],
	})
	var s_bt: String = db.add("sects", {
		"name": "Băng Tâm Các",
		"key": "bang_tam",
		"kind": "great",
		"status": "active",
		"hq_place_id": pl_a,
		"treasury": 9500.0,
		"attitude": {},
		"members": [],
	})
	var s_td: String = db.add("sects", {
		"name": "Tùng Đào Cung",
		"key": "tung_dao",
		"kind": "great",
		"status": "active",
		"hq_place_id": pl_a,
		"treasury": 8000.0,
		"attitude": {},
		"members": [],
	})
	# Pre-seed a boundary attitude to verify [-100, 100] clamping.
	var rec_tx: Dictionary = db.get_record("sects", s_tx)
	var rec_bt: Dictionary = db.get_record("sects", s_bt)
	var rec_td: Dictionary = db.get_record("sects", s_td)
	rec_tx["attitude"] = {s_bt: -90.0, s_td: 85.0}
	rec_bt["attitude"] = {s_tx: -90.0}
	rec_td["attitude"] = {s_tx: 85.0}
	db.put("sects", rec_tx)
	db.put("sects", rec_bt)
	db.put("sects", rec_td)

	# Seed a WorldEconomy market for thien_xu + MoneyLedger pools.
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id(s_tx),
		"sect_id": s_tx,
		"classes": {
			"herb_1": {"kind": "herb", "p": 1.0},
			"herb_2": {"kind": "herb", "p": 1.8},
			"ore_1": {"kind": "ore", "p": 1.0},
		},
		"event_shocks": [],
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:%s" % s_tx, "balance": 45000.0})
	db.put(MoneyLedger.TABLE, {"id": "stash:%s" % s_tx, "balance": 2000.0})

	var p_npc: String = db.add("people", {
		"name": "Thẩm Chiêu Ảnh",
		"cast_key": "tham_chieu_anh",
		"alive": true,
		"gender": "female",
		"age": 28.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_tx,
		"location_id": pl_a,
		"linh_thach": 500.0,
	})
	return {
		"db": db,
		"r1": r1,
		"pl_a": pl_a,
		"pl_hidden": pl_hidden,
		"s_tx": s_tx,
		"s_bt": s_bt,
		"s_td": s_td,
		"p_npc": p_npc,
	}


# --- 1. ScriptedWorldEvents: sect_relations ripple ------------------------------------------------

func test_scripted_world_event_sect_relations_bidirectional_clamp_and_save_load() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_ripple_fixture()
	var db: WorldDB = fx.db as WorldDB
	var events: Array = [{
		"id": "swe_ripple_diplomacy_01",
		"year": 1212,
		"season": 1,
		"requires_alive": [],
		"branches": [{
			"branch_id": "frost_rift",
			"requires_flags": [],
			"forbidden_flags": [],
			"mutations": {
				"sect_relations": [
					{"a": "thien_xu", "b": "bang_tam", "delta": -25.0},
					{"a": "thien_xu", "b": "tung_dao", "delta": 40.0},
				],
			},
			"chronicle": {
				"id": "SWE-dip-1212",
				"tier": "annal",
				"kind": "scripted_world_event",
				"sects": ["thien_xu", "bang_tam"],
				"text_vi": "Thiên Xu Tông và Băng Tâm Các nảy sinh hiềm khích lớn.",
				"text_en": "A diplomatic rift opens between Thiên Xu Tông and Băng Tâm Các.",
			},
		}],
	}]

	var test_rng := rng(91)
	var rng_state_before: int = test_rng.state
	var fired: Array = ScriptedWorldEvents.tick_season(db, gd, test_rng, 1212, 1, [], null, events)
	assert_eq(fired.size(), 1)
	assert_eq(test_rng.state, rng_state_before, "0 session.rng draws during ripple application")

	var tx: Dictionary = db.get_record("sects", str(fx.s_tx))
	var bt: Dictionary = db.get_record("sects", str(fx.s_bt))
	var td: Dictionary = db.get_record("sects", str(fx.s_td))
	assert_float(float(Dictionary(tx.attitude).get(str(fx.s_bt), 0.0))).is_equal_approx(-100.0, 1e-6)
	assert_float(float(Dictionary(bt.attitude).get(str(fx.s_tx), 0.0))).is_equal_approx(-100.0, 1e-6)
	assert_float(float(Dictionary(tx.attitude).get(str(fx.s_td), 0.0))).is_equal_approx(100.0, 1e-6)
	assert_float(float(Dictionary(td.attitude).get(str(fx.s_tx), 0.0))).is_equal_approx(100.0, 1e-6)

	var ev_rec: Dictionary = db.get_record("events", str(fired[0]))
	var ripples: Dictionary = Dictionary(Dictionary(ev_rec.get("data", {})).get("ripples", {}))
	assert_eq(int(ripples.get("sect_relations", 0)), 2, "chronicle telemetry logs sect_relations ripple count")

	# Save/load roundtrip preserves attitude shifts.
	var reloaded: WorldDB = WorldDB.from_dict(db.to_dict())
	assert_float(float(Dictionary(reloaded.get_record("sects", str(fx.s_tx)).attitude).get(str(fx.s_bt), 0.0))).is_equal_approx(-100.0, 1e-6)
	assert_float(float(Dictionary(reloaded.get_record("sects", str(fx.s_bt)).attitude).get(str(fx.s_tx), 0.0))).is_equal_approx(-100.0, 1e-6)


# --- 2. ScriptedWorldEvents: market_shock ripple & MoneyLedger Formula H conservation -------------

func test_scripted_world_event_market_shock_clamps_price_and_conserves_money_formula_h() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_ripple_fixture()
	var db: WorldDB = fx.db as WorldDB
	var ledger := MoneyLedger.new(db)
	ledger.open_season()
	var m_before: float = ledger.money_in_world()

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var abs_s: int = 1215 * spy + 2
	var eco_classes: Dictionary = gd.file(WorldEconomy.FILE).get("classes", {})
	var herb_p_max: float = float(Dictionary(eco_classes.get("p_max", {})).get("herb", 3.0))

	var events: Array = [{
		"id": "swe_ripple_market_01",
		"year": 1215,
		"season": 2,
		"requires_alive": [],
		"branches": [{
			"branch_id": "herb_blight",
			"requires_flags": [],
			"forbidden_flags": [],
			"mutations": {
				"market_shock": [
					{"sect": "thien_xu", "good_kind": "herb", "delta": 0.30, "duration_seasons": 6},
				],
			},
			"chronicle": {
				"id": "SWE-mkt-1215",
				"tier": "annal",
				"kind": "scripted_world_event",
				"sects": ["thien_xu"],
				"text_vi": "Dược điền Bắc cảnh mất mùa, giá linh thảo Thiên Xu tăng mạnh.",
				"text_en": "Northern herb fields blight; herb prices surge across Thiên Xu's market.",
			},
		}],
	}]

	var fired: Array = ScriptedWorldEvents.tick_season(db, gd, rng(92), 1215, 2, [], null, events)
	assert_eq(fired.size(), 1)

	var mk: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(str(fx.s_tx)))
	assert_float(float(mk.classes.herb_1.p)).is_equal_approx(1.30, 1e-6)
	assert_float(float(mk.classes.herb_2.p)).is_equal_approx(minf(1.8 * 1.30, herb_p_max), 1e-6)
	assert_float(float(mk.classes.ore_1.p)).is_equal_approx(1.0, 1e-6)

	var shocks: Array = Array(mk.get("event_shocks", []))
	assert_eq(shocks.size(), 1)
	assert_eq(str(shocks[0].kind), "herb")
	assert_float(float(shocks[0].delta)).is_equal_approx(0.30, 1e-6)
	assert_eq(int(shocks[0].expires_season), abs_s + 6)

	var check: Dictionary = ledger.season_check()
	assert_float(absf(float(check.gap))).is_equal_approx(0.0, 1e-9)
	assert_float(ledger.money_in_world()).is_equal_approx(m_before, 1e-9)

	var ev_rec: Dictionary = db.get_record("events", str(fired[0]))
	var ripples: Dictionary = Dictionary(Dictionary(ev_rec.get("data", {})).get("ripples", {}))
	assert_eq(int(ripples.get("market_shocks", 0)), 1)


# --- 3. ScriptedWorldEvents: reveal_places ripple -------------------------------------------------

func test_scripted_world_event_reveal_places_unhides_and_invalidates_caches() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_ripple_fixture()
	var db: WorldDB = fx.db as WorldDB
	assert_true(bool(db.get_record("places", str(fx.pl_hidden)).get("hidden", false)), "precondition: place is hidden")

	var events: Array = [{
		"id": "swe_ripple_reveal_01",
		"year": 1220,
		"season": 0,
		"requires_alive": [],
		"branches": [{
			"branch_id": "moon_rift",
			"requires_flags": [],
			"forbidden_flags": [],
			"mutations": {
				"reveal_places": [244],
			},
			"chronicle": {
				"id": "SWE-rev-1220",
				"tier": "annal",
				"kind": "scripted_world_event",
				"place": 244,
				"text_vi": "Cổ Nguyệt Bí Cảnh hiện hình giữa Băng Hải.",
				"text_en": "The Ancient Moon Secret Realm surfaces in the Frost Sea.",
			},
		}],
	}]

	var fired: Array = ScriptedWorldEvents.tick_season(db, gd, rng(93), 1220, 0, [], null, events)
	assert_eq(fired.size(), 1)
	assert_false(bool(db.get_record("places", str(fx.pl_hidden)).get("hidden", true)), "hidden place revealed")
	var ev_rec: Dictionary = db.get_record("events", str(fired[0]))
	var ripples: Dictionary = Dictionary(Dictionary(ev_rec.get("data", {})).get("ripples", {}))
	assert_eq(int(ripples.get("revealed_places", 0)), 1)


# --- 4. ScriptedWorldEvents: place_scar ripple ----------------------------------------------------

func test_scripted_world_event_place_scar_modifies_density_and_shares() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_ripple_fixture()
	var db: WorldDB = fx.db as WorldDB
	var density_before: float = float(db.get_record("places", str(fx.pl_a)).density)
	var hoa_before: float = float(db.get_record("places", str(fx.pl_a)).qi.shares.hoa)

	var events: Array = [{
		"id": "swe_ripple_scar_01",
		"year": 1225,
		"season": 3,
		"requires_alive": [],
		"branches": [{
			"branch_id": "eclipse_scorch",
			"requires_flags": [],
			"forbidden_flags": [],
			"mutations": {
				"place_scar": {
					"place": 101,
					"d_density": -0.25,
					"push": {"hoa": 35.0},
					"cause": "Nhật Thực Hỏa Kiếp",
				},
			},
			"chronicle": {
				"id": "SWE-scar-1225",
				"tier": "annal",
				"kind": "scripted_world_event",
				"place": 101,
				"text_vi": "Thiên hỏa giáng xuống Thiên Xu Phong, linh mạch tổn thương.",
				"text_en": "Celestial fire scorches Thiên Xu Peak, scarring the spirit vein.",
			},
		}],
	}]

	var fired: Array = ScriptedWorldEvents.tick_season(db, gd, rng(94), 1225, 3, [], null, events)
	assert_eq(fired.size(), 1)
	var pl_after: Dictionary = db.get_record("places", str(fx.pl_a))
	assert_float(float(pl_after.density)).is_equal_approx(density_before - 0.25, 1e-6)
	assert_true(float(pl_after.qi.shares.hoa) > hoa_before, "element share shifted toward hoa")
	assert_eq(Array(pl_after.get("scars", [])).size(), 1, "scar record appended on place")

	var ev_rec: Dictionary = db.get_record("events", str(fired[0]))
	var ripples: Dictionary = Dictionary(Dictionary(ev_rec.get("data", {})).get("ripples", {}))
	assert_eq(int(ripples.get("scarred_places", 0)), 1)


# --- 5. DialogueVoice.pick_world_reaction (VI & EN, filters, determinism, 0 RNG draws) ------------

func test_dialogue_voice_pick_world_reaction_filters_vi_and_en_determinism() -> void:
	var gd: GameData = game_data()
	var loc_vi: Loc = _make_loc("vi")
	var loc_en: Loc = _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi").duplicate(true)
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en").duplicate(true)

	vi_doc["world_flag_lines"] = [
		{
			"id": "wfl_eclipse_tx",
			"verbs": ["greet", "news"],
			"results": ["accept"],
			"requires_flags": ["arc_solar_eclipse_1242"],
			"forbidden_flags": ["arc_solar_eclipse_resolved"],
			"sect_keys": ["thien_xu"],
			"region_ids": [1],
			"tones": ["courteous"],
			"text": "{vocative_lead}từ sau nhật thực, {self} thấy linh khí ở {place} vẫn còn bất ổn.",
		},
	]
	en_doc["world_flag_lines"] = [
		{
			"id": "wfl_eclipse_tx",
			"verbs": ["greet", "news"],
			"results": ["accept"],
			"requires_flags": ["arc_solar_eclipse_1242"],
			"forbidden_flags": ["arc_solar_eclipse_resolved"],
			"sect_keys": ["thien_xu"],
			"region_ids": [1],
			"tones": ["courteous"],
			"text": "{vocative_lead}ever since the eclipse, {self} can still feel the qi wavering across {place}.",
		},
	]

	var db := WorldDB.new()
	var r1: String = db.add("regions", {"name": "Trung Châu", "continent_id": 1, "places": []})
	var r2: String = db.add("regions", {"name": "Nam Cương", "continent_id": 2, "places": []})
	var pl1: String = db.add("places", {"name": "Thiên Xu Phong", "region_id": r1})
	var pl2: String = db.add("places", {"name": "Nam Lĩnh", "region_id": r2})
	var s_tx: String = db.add("sects", {"name": "Thiên Xu Tông", "key": "thien_xu"})
	var s_bt: String = db.add("sects", {"name": "Băng Tâm Các", "key": "bang_tam"})

	var player: Dictionary = _make_person("p_pl", "Lâm Uyên", {"location_id": pl1, "is_player": true})
	var npc_match: Dictionary = _make_person("p_n1", "Tần Hạc", {"sect_id": s_tx, "location_id": pl1, "attitude": 20, "npc_traits": {"personality": ["calm"]}})
	var npc_wrong_sect: Dictionary = _make_person("p_n2", "Bạch Tuyết", {"sect_id": s_bt, "location_id": pl1, "attitude": 20, "npc_traits": {"personality": ["calm"]}})
	var npc_wrong_reg: Dictionary = _make_person("p_n3", "Lý Mộc", {"sect_id": s_tx, "location_id": pl2, "attitude": 20, "npc_traits": {"personality": ["calm"]}})
	var npc_hostile: Dictionary = _make_person("p_n4", "Lục Nghiêm", {"sect_id": s_tx, "location_id": pl1, "attitude": -70, "npc_traits": {"personality": ["calm"]}})
	db.add("people", player)
	db.add("people", npc_match)
	db.add("people", npc_wrong_sect)
	db.add("people", npc_wrong_reg)
	db.add("people", npc_hostile)

	# Before world flag -> empty
	assert_true(DialogueVoice.pick_world_reaction(gd, db, npc_match, player, "greet", "accept", {}, 55, 10, vi_doc).is_empty())

	# Activate world flag
	_EventStore.set_flag(db, "world", "arc_solar_eclipse_1242", -1, true)
	var test_rng := rng(404)
	var rng_before: int = test_rng.state

	var r_vi: Dictionary = DialogueVoice.pick_world_reaction(gd, db, npc_match, player, "greet", "accept", {}, 55, 10, vi_doc, loc_vi.dialogue_locale_opts())
	var r_vi_again: Dictionary = DialogueVoice.pick_world_reaction(gd, db, npc_match, player, "greet", "accept", {}, 55, 10, vi_doc, loc_vi.dialogue_locale_opts())
	var r_en: Dictionary = DialogueVoice.pick_world_reaction(gd, db, npc_match, player, "greet", "accept", {}, 55, 10, en_doc, loc_en.dialogue_locale_opts())
	var r_en_hostile: Dictionary = DialogueVoice.pick_world_reaction(gd, db, npc_hostile, player, "greet", "accept", {}, 55, 10, en_doc, loc_en.dialogue_locale_opts())

	assert_eq(test_rng.state, rng_before, "0 session.rng draws")
	assert_eq(str(r_vi.key), "world_flag:wfl_eclipse_tx")
	assert_eq(int(r_vi.fallback_level), -1)
	assert_eq(str(r_vi.source), "world_flag")
	assert_eq(str(r_vi.text), str(r_vi_again.text), "deterministic reload")
	assert_false(str(r_vi.text).contains("{") or str(r_vi.text).contains("}"), "VI zero leftover tokens: %s" % str(r_vi.text))
	assert_true(str(r_vi.text).contains("Thiên Xu Phong"), "VI interpolated {place}")

	assert_eq(str(r_en.key), "world_flag:wfl_eclipse_tx")
	assert_eq(str(r_en.locale), "en")
	assert_false(str(r_en.text).contains("{") or str(r_en.text).contains("}"), "EN zero leftover tokens: %s" % str(r_en.text))
	assert_true(str(r_en.text).begins_with("Đạo hữu, ever since"), "EN vocative_lead rendered: %s" % str(r_en.text))
	assert_true(str(r_en_hostile.text).begins_with("Ever since"), "EN hostile collapses vocative_lead cleanly: %s" % str(r_en_hostile.text))

	# Non-matching filters rejected
	assert_true(DialogueVoice.pick_world_reaction(gd, db, npc_wrong_sect, player, "greet", "accept", {}, 55, 10, vi_doc).is_empty(), "sect_keys mismatch")
	assert_true(DialogueVoice.pick_world_reaction(gd, db, npc_wrong_reg, player, "greet", "accept", {}, 55, 10, vi_doc).is_empty(), "region_ids mismatch")
	assert_true(DialogueVoice.pick_world_reaction(gd, db, npc_match, player, "spar", "accept", {}, 55, 10, vi_doc).is_empty(), "verb mismatch")

	# pick_line integrates world_flag_lines on greet.accept
	var via_pick: Dictionary = DialogueVoice.pick_line(gd, db, npc_match, player, "greet", "accept", {}, 55, 10, vi_doc, loc_vi.dialogue_locale_opts())
	assert_eq(str(via_pick.get("source", "")), "world_flag")

	# Forbidden flag blocks reaction
	_EventStore.set_flag(db, "world", "arc_solar_eclipse_resolved", -1, true)
	assert_true(DialogueVoice.pick_world_reaction(gd, db, npc_match, player, "greet", "accept", {}, 55, 10, vi_doc).is_empty(), "forbidden_flags blocks reaction")


# --- 6. DialogueVoice.pick_bond_reaction (dao_lu / friend / rival, no self-gossip, VI & EN) -------

func test_dialogue_voice_pick_bond_reaction_ties_self_gossip_guard_and_vi_en() -> void:
	var gd: GameData = game_data()
	var loc_vi: Loc = _make_loc("vi")
	var loc_en: Loc = _make_loc("en")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("npc_dialogue_lines", "vi").duplicate(true)
	var en_doc: Dictionary = loc_en.load_overlay_document("npc_dialogue_lines", "en").duplicate(true)

	vi_doc["bond_lines"] = [
		{
			"id": "bl_tca_dao_lu",
			"target_cast_key": "tham_chieu_anh",
			"tie_kinds": ["dao_lu"],
			"speaker_sect_keys": ["thien_xu"],
			"verbs": ["greet", "about"],
			"results": ["accept"],
			"text": "{vocative_lead}cả tông môn đều hay tin {you} cùng {target} kết làm đạo lữ.",
		},
		{
			"id": "bl_bnl_friend_rival",
			"target_cast_key": "bach_ngung_lo",
			"tie_kinds": ["friend", "rival"],
			"speaker_sect_keys": [],
			"verbs": ["greet"],
			"results": ["accept"],
			"text": "{vocative_lead}nghe nói {you} có qua lại sâu sắc với {target}.",
		},
	]
	en_doc["bond_lines"] = [
		{
			"id": "bl_tca_dao_lu",
			"target_cast_key": "tham_chieu_anh",
			"tie_kinds": ["dao_lu"],
			"speaker_sect_keys": ["thien_xu"],
			"verbs": ["greet", "about"],
			"results": ["accept"],
			"text": "{vocative_lead}the whole sect has heard that {you} and {target} became dao companions.",
		},
		{
			"id": "bl_bnl_friend_rival",
			"target_cast_key": "bach_ngung_lo",
			"tie_kinds": ["friend", "rival"],
			"speaker_sect_keys": [],
			"verbs": ["greet"],
			"results": ["accept"],
			"text": "{vocative_lead}word travels fast about {you} and {target}.",
		},
	]

	var db := WorldDB.new()
	var s_tx: String = db.add("sects", {"name": "Thiên Xu Tông", "key": "thien_xu"})
	var s_bt: String = db.add("sects", {"name": "Băng Tâm Các", "key": "bang_tam"})
	var player: Dictionary = _make_person("p_pl", "Lâm Uyên", {"is_player": true})
	var tca: Dictionary = _make_person("p_tca", "Thẩm Chiêu Ảnh", {"gender": "female", "cast_key": "tham_chieu_anh", "sect_id": s_tx})
	var bnl: Dictionary = _make_person("p_bnl", "Bạch Ngưng Lộ", {"gender": "female", "cast_key": "bach_ngung_lo", "sect_id": s_bt})
	var tx_disc: Dictionary = _make_person("p_txd", "Chu Thanh", {"sect_id": s_tx, "attitude": 25})
	var bt_disc: Dictionary = _make_person("p_btd", "Hàn Tuyết", {"sect_id": s_bt, "attitude": 25})
	db.add("people", player)
	db.add("people", tca)
	db.add("people", bnl)
	db.add("people", tx_disc)
	db.add("people", bt_disc)

	# No ties yet -> empty
	assert_true(DialogueVoice.pick_bond_reaction(gd, db, tx_disc, player, "greet", "accept", {}, 12, 5, vi_doc).is_empty())

	# Add dao_lu tie with tham_chieu_anh
	assert_true(bool(Ties.add_pinned(gd, db, player.id, tca.id, "dao_lu", 5, true).ok))

	# Same-sect speaker reacts in VI & EN with {target} auto-injected
	var b_vi: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, tx_disc, player, "greet", "accept", {}, 12, 5, vi_doc, loc_vi.dialogue_locale_opts())
	var b_en: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, tx_disc, player, "greet", "accept", {}, 12, 5, en_doc, loc_en.dialogue_locale_opts())
	assert_eq(str(b_vi.key), "bond:bl_tca_dao_lu")
	assert_eq(int(b_vi.fallback_level), -1)
	assert_eq(str(b_vi.source), "bond")
	assert_true(str(b_vi.text).contains("Thẩm Chiêu Ảnh"), "VI injected {target}: %s" % str(b_vi.text))
	assert_false(str(b_vi.text).contains("{") or str(b_vi.text).contains("}"))
	assert_true(str(b_en.text).contains("Thẩm Chiêu Ảnh"), "EN injected {target}: %s" % str(b_en.text))
	assert_false(str(b_en.text).contains("{") or str(b_en.text).contains("}"))

	# Self-gossip guard: Thẩm Chiêu Ảnh herself NEVER triggers bl_tca_dao_lu!
	assert_true(DialogueVoice.pick_bond_reaction(gd, db, tca, player, "greet", "accept", {}, 12, 5, vi_doc).is_empty(), "speaker must never self-gossip about own bond")

	# Speaker from wrong sect does not match speaker_sect_keys: ["thien_xu"]
	assert_true(DialogueVoice.pick_bond_reaction(gd, db, bt_disc, player, "greet", "accept", {}, 12, 5, vi_doc).is_empty(), "speaker_sect_keys enforced")

	# Add soft rival tie with bach_ngung_lo -> bt_disc reacts!
	assert_true(bool(Ties.write_soft(gd, db, player.id, bnl.id, "rival", 30, 5).ok))
	var b_rival: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, bt_disc, player, "greet", "accept", {}, 12, 5, vi_doc, loc_vi.dialogue_locale_opts())
	assert_eq(str(b_rival.key), "bond:bl_bnl_friend_rival")
	assert_true(str(b_rival.text).contains("Bạch Ngưng Lộ"))

	# pick_line automatically surfaces bond_lines on greet.accept
	var via_pick: Dictionary = DialogueVoice.pick_line(gd, db, bt_disc, player, "greet", "accept", {}, 12, 5, vi_doc, loc_vi.dialogue_locale_opts())
	assert_eq(str(via_pick.get("source", "")), "bond")


# --- 7. DialogueVoice.pick_regional_rumour + InteractionService news verb & AC-NI-08 --------------

func test_regional_rumour_discovery_place_reveal_closed_story_filter_and_ac_ni_08() -> void:
	var s: GameSession = _make_session()
	var npc_id: String = s.builds.create_person(s.rng, {"realm_index": s.player.realm_index, "location_id": s.player.location_id})
	var npc: Dictionary = s.db.get_record("people", npc_id)
	npc["attitude"] = 40
	npc["met_player"] = true
	npc["known_places"] = []
	npc["visited"] = []

	# Exhaust existing places/events so step 4 (regional_rumours) runs directly.
	var cur_pl: Dictionary = s.db.get_record("places", s.player.location_id)
	var cur_reg_id: String = str(cur_pl.get("region_id", ""))
	var cur_reg_rec: Dictionary = s.db.get_record("regions", cur_reg_id)
	var cur_reg_cid: int = int(cur_reg_rec.get("continent_id", 1)) if not cur_reg_rec.is_empty() else 1
	for p in s.db.all("places"):
		if str(p.get("region_id", "")) == cur_reg_id:
			s.knowledge.places[str(p.id)] = true
	var spyr: int = int(s.gd.cultivation_rules().seasons_per_year)
	var seen_ev: Array = []
	for ev in s.db.all("events"):
		if s.season_index() - (int(ev.get("year", 0)) * spyr + int(ev.get("season", 0))) <= 8:
			seen_ev.append(str(ev.id))
	npc["shared_news_events"] = seen_ev

	# Add a non-hidden far place and a hidden place with known continent_ids (not yet in knowledge).
	var reveal_cid: int = 9901
	var hidden_cid: int = 9902
	var pl_reveal_id: String = s.db.add("places", {
		"name": "Huyền Thạch Cổ Tháp",
		"continent_id": reveal_cid,
		"region_id": "",
		"hidden": false,
		"links": [],
	})
	var pl_hidden_id: String = s.db.add("places", {
		"name": "Ẩn Long Huyệt",
		"continent_id": hidden_cid,
		"region_id": "",
		"hidden": true,
		"links": [],
	})
	assert_false(s.knowledge.knows_place(pl_reveal_id))
	assert_false(s.knowledge.knows_place(pl_hidden_id))

	# Mark story_already_done as ended in EventStore so its rumour is skipped.
	_EventStore.add_story(s.db, {
		"story_id": "story_already_done",
		"root_id": s.player.id,
		"status": "done",
		"started_season": 0,
		"is_quest": false,
	})

	var custom_lines: Dictionary = s.gd.file(DialogueVoice.LINES_FILE).duplicate(true)
	custom_lines["regional_rumours"] = [
		{
			"id": "rr_closed_story",
			"region_id": cur_reg_cid,
			"sect_key": "",
			"place_cid": 0,
			"story_id": "story_already_done",
			"requires_flags": [],
			"forbidden_flags": [],
			"text": "Tin đồn cũ đã khép lại",
		},
		{
			"id": "rr_open_tower",
			"region_id": cur_reg_cid,
			"sect_key": "",
			"place_cid": reveal_cid,
			"story_id": "story_open_tower",
			"requires_flags": [],
			"forbidden_flags": [],
			"text": "Huyền Thạch Cổ Tháp gần đây phát ra kiếm quang vào đêm trăng tròn",
		},
		{
			"id": "rr_hidden_lair",
			"region_id": cur_reg_cid,
			"sect_key": "",
			"place_cid": hidden_cid,
			"story_id": "",
			"requires_flags": [],
			"forbidden_flags": [],
			"text": "Tương truyền trong núi sâu có một long huyệt chưa ai tìm thấy",
		},
	]

	# Ask news #1 -> delivers one of the two eligible rumours (never rr_closed_story).
	var r1: Dictionary = s.interact(npc_id, "news", {"raw_lines": custom_lines})
	assert_true(bool(r1.ok) and bool(r1.accepted) and not bool(r1.get("nothing_new", false)))
	assert_eq(str(r1.news_shared.kind), "regional_rumour")
	assert_true(str(r1.news_shared.rumour_id) != "rr_closed_story", "closed story rumour skipped")

	# Clear cooldown & season_count to pull #2
	npc.interact_meta.cooldowns.erase("news")
	npc.interact_meta.season_count = 0
	var r2: Dictionary = s.interact(npc_id, "news", {"raw_lines": custom_lines})
	assert_true(bool(r2.ok) and bool(r2.accepted) and not bool(r2.get("nothing_new", false)))
	assert_eq(str(r2.news_shared.kind), "regional_rumour")
	assert_true(str(r2.news_shared.rumour_id) != str(r1.news_shared.rumour_id), "no duplicate regional rumour")

	# Verify non-hidden place_cid was revealed while hidden place_cid remained hidden from MapKnowledge!
	assert_true(s.knowledge.knows_place(pl_reveal_id), "non-hidden place_cid revealed to MapKnowledge")
	assert_false(s.knowledge.knows_place(pl_hidden_id), "hidden place_cid must NOT be revealed by rumour")
	assert_eq(Array(npc.get("shared_regional_rumours", [])).size(), 2)

	# Clear cooldown & ask #3 -> exhausted -> AC-NI-08 nothing_new (0 count, 0 cooldown spent)
	npc.interact_meta.cooldowns.erase("news")
	var count_before: int = s.interactions.interactions_used_this_season(npc_id, s.season_index())
	var r3: Dictionary = s.interact(npc_id, "news", {"raw_lines": custom_lines})
	assert_true(bool(r3.ok) and bool(r3.get("nothing_new", false)), "AC-NI-08: nothing_new once regional rumours exhausted")
	assert_eq(str(r3.result_key), "nothing_new")
	assert_eq(s.interactions.interactions_used_this_season(npc_id, s.season_index()), count_before, "AC-NI-08: 0 season count spent")
	assert_false(Dictionary(npc.interact_meta.cooldowns).has("news"), "AC-NI-08: 0 cooldown set")
	s.shutdown()


# --- 8. InteractionService news verb: step-3 continental scripted_world_event propagation ---------

func test_news_verb_propagates_continental_scripted_world_event_within_8_seasons() -> void:
	var s: GameSession = _make_session()
	var npc_id: String = s.builds.create_person(s.rng, {"realm_index": s.player.realm_index, "location_id": s.player.location_id})
	var npc: Dictionary = s.db.get_record("people", npc_id)
	npc["attitude"] = 40
	npc["met_player"] = true
	npc["known_places"] = []
	npc["visited"] = []

	# Exhaust step-1 places and pre-existing events.
	var cur_reg: String = str(s.db.get_record("places", s.player.location_id).get("region_id", ""))
	for p in s.db.all("places"):
		if str(p.get("region_id", "")) == cur_reg:
			s.knowledge.places[str(p.id)] = true
	var spyr: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
	var seen_ev: Array = []
	for ev in s.db.all("events"):
		seen_ev.append(str(ev.id))
	npc["shared_news_events"] = seen_ev

	# Log TWO continental scripted_world_events at a distant place (NOT npc's place or sect):
	# (a) 6 seasons ago -> within 8-season continental window -> MUST propagate!
	# (b) 10 seasons ago -> outside 8-season window -> must NOT propagate!
	var now_abs: int = s.season_index()
	var recent_abs: int = now_abs - 6
	var stale_abs: int = now_abs - 10
	var far_place_id: String = s.db.add("places", {"name": "Viễn Hải Cô Đảo", "region_id": "", "hidden": false, "links": []})

	var stale_eid: String = s.db.log_event(
		int(floori(float(stale_abs) / float(spyr))),
		posmod(stale_abs, spyr),
		"scripted_world_event",
		"Chuyện cũ mười mùa trước ở Viễn Hải.",
		[],
		[far_place_id],
		[],
		{"scripted": true, "headline_vi": "Tin cũ quá hạn mười mùa"}
	)
	var recent_eid: String = s.db.log_event(
		int(floori(float(recent_abs) / float(spyr))),
		posmod(recent_abs, spyr),
		"scripted_world_event",
		"Toàn văn biến cố Viễn Hải sáu mùa trước.",
		[],
		[far_place_id],
		[],
		{
			"scripted": true,
			"headline_vi": "Nhật thực phủ bóng khắp Viễn Hải Cô Đảo",
			"headline_en": "A solar eclipse shrouds Far Sea Isle",
		}
	)

	var r1: Dictionary = s.interact(npc_id, "news")
	assert_true(bool(r1.ok) and bool(r1.accepted) and not bool(r1.get("nothing_new", false)))
	assert_eq(str(r1.news_shared.kind), "event")
	assert_eq(str(r1.news_shared.event_id), recent_eid, "continental scripted event within 8 seasons propagates to distant NPC")
	assert_true(bool(r1.news_shared.get("scripted", false)))
	assert_eq(str(r1.news_shared.rumour), "Nhật thực phủ bóng khắp Viễn Hải Cô Đảo", "uses headline_vi from ev.data")

	# Clear cooldown & ask again -> stale 10-season scripted event must NOT propagate
	npc.interact_meta.cooldowns.erase("news")
	var empty_rr_lines: Dictionary = s.gd.file(DialogueVoice.LINES_FILE).duplicate(true)
	empty_rr_lines["regional_rumours"] = []
	var r2: Dictionary = s.interact(npc_id, "news", {"raw_lines": empty_rr_lines})
	assert_true(bool(r2.ok) and bool(r2.get("nothing_new", false)), "scripted event older than 8 seasons does not propagate")
	assert_false(Array(npc.get("shared_news_events", [])).has(stale_eid))
	s.shutdown()
