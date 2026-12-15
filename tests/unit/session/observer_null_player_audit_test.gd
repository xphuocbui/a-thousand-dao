extends DaoTestSuite
## Unit suite for Story 1.0 — Null-Player Audit, Detached Session Foundation, Persistence,
## Character.OWNED_OPTIONAL_KEYS closed-set contract, 19-field W8 sidecar schema, GameMenu
## Observer/Sandbox badges, and 8-key ADR-0007 "frontend" block (AC-OG-01, AC-OG-17, AC-OG-26).

const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MapSaveCoordinator := preload("res://src/ui/greybox/map_save_coordinator.gd")
const _GameMenu := preload("res://src/ui/windows/game_menu.gd")

const _SIDECAR_19_KEYS: Array[String] = [
	"name",
	"date",
	"realm",
	"year",
	"season",
	"realm_index",
	"stage",
	"time",
	"unix",
	"playthrough_mode",
	"playthrough_status",
	"version",
	"map_version",
	"provinces_version",
	"world_data_version",
	"save_mtime",
	"save_size",
	"seed",
	"sandbox_mode",
]


func _new_observer_session(seed_v: int, ratings_on: bool) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(ratings_on, 120, 60)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var res: Dictionary = s.new_game_with_world(seed_v, {}, TestFixtures.cached_world(seed_v, gd), "observer")
	assert_true(bool(res.get("ok", false)), "observer new_game_with_world succeeds (ratings=%s)" % str(ratings_on))
	return s


func _first_place_and_npc(s: GameSession) -> Dictionary:
	var place_id: String = ""
	var other_place_id: String = ""
	for p in s.db.all("places"):
		if p.has("tile"):
			if place_id == "":
				place_id = str(p.id)
			elif other_place_id == "":
				other_place_id = str(p.id)
				break
	var npc_id: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npc_id = str(p.id)
			break
	var sect_id: String = str(s.db.all("sects")[0].id) if not s.db.all("sects").is_empty() else ""
	return {"place": place_id, "other": other_place_id, "npc": npc_id, "sect": sect_id}


func test_null_player_queries_actions_and_winter_to_spring_rollover_ratings_on_and_off() -> void:
	for ratings_enabled in [true, false]:
		var s: GameSession = _new_observer_session(7101, ratings_enabled)
		var refs: Dictionary = _first_place_and_npc(s)
		var place_id: String = str(refs.place)
		var other_id: String = str(refs.other)
		var npc_id: String = str(refs.npc)
		var sect_id: String = str(refs.sect)
		var place_rec: Dictionary = s.db.peek_record("places", place_id)
		var tile: Array = Array(place_rec.get("tile", [0, 0]))
		var tx: int = int(tile[0]) if tile.size() >= 1 else 0
		var ty: int = int(tile[1]) if tile.size() >= 2 else 0

		assert_true(s.player == null, "observer starts with player == null")
		assert_true(s.knowledge == null, "observer starts with knowledge == null")
		assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY)
		assert_true(s.is_observer_mode())
		assert_false(s.is_life_over())
		assert_eq(str(s.pending_blocker().get("kind", "")), "none")

		# StateSnapshot.of(s) must branch cleanly for detached Observer Mode.
		var snap_of: Dictionary = StateSnapshot.of(s)
		assert_eq(str(snap_of.get("playthrough_status", "")), "observer", "StateSnapshot.of returns observer status")
		assert_false(bool(snap_of.get("life_over", true)), "StateSnapshot.of returns life_over == false")
		assert_true(bool(snap_of.get("observer_mode", false)), "StateSnapshot.of marks observer_mode == true")
		var snap_take: Dictionary = StateSnapshot.take(s)
		assert_true(snap_take is Dictionary, "StateSnapshot.take runs safely with player == null")

		# Drive allowlisted Read-only queries across GameSession, GameQuery (incl. _place_view), and Advisor.
		var rng_before: int = s.rng.state
		var _sh: StatSheet = s.sheet()
		assert_true(_sh != null, "sheet() returns empty StatSheet when detached")
		var _cl: String = s.clock_label()
		assert_true(_cl != "", "clock_label non-empty")
		s.power_of_person(npc_id)
		s.player_power()
		s.place_density(place_id)
		s.clue_lines()
		s.abode_lines()
		s.work_lines()
		s.array_lines()
		s.tree_starts()
		s.tribulation_preview()
		s.succession_options()
		s.observer_state()
		s.observer_refresh_ratings()

		# GameQuery._place_view() exercised via GameQuery.place() and GameQuery.known_places().
		var pv: Dictionary = GameQuery.place(s, place_id)
		assert_eq(str(pv.get("id", "")), place_id, "GameQuery.place returns _place_view with player == null")
		assert_false(bool(pv.get("here", true)), "_place_view.here is false when detached")
		assert_eq(float(pv.get("land_match", -1.0)), 0.0, "_place_view.land_match is 0.0 when detached")
		var known: Array = GameQuery.known_places(s)
		assert_true(known.size() > 0, "Observer Mode has omniscient known_places visibility")

		GameQuery.clock(s)
		GameQuery.player(s)
		GameQuery.here(s)
		GameQuery.place_lines(s, place_id)
		GameQuery.place_land_details(s, place_id)
		GameQuery.tile_land_details(s, tx, ty)
		GameQuery.people_at(s, place_id)
		GameQuery.people_met_at(s, place_id)
		GameQuery.person(s, npc_id)
		GameQuery.person_verbs(s, npc_id)
		GameQuery.character(s)
		GameQuery.character(s, npc_id)
		GameQuery.inventory(s)
		GameQuery.relationships(s)
		GameQuery.rankings(s, 0)
		GameQuery.rankings(s, "top")
		GameQuery.sect(s, sect_id)
		GameQuery.abode(s)
		GameQuery.formations(s)
		GameQuery.dao_do(s)
		GameQuery.dao_ways(s)
		GameQuery.resources(s)
		GameQuery.playthrough_meta(s)
		GameQuery.event_news(s)
		GameQuery.quests_journal(s)
		GameQuery.biography(s, npc_id)
		GameQuery.world_ledgers(s, "eras")
		GameQuery.world_ledgers(s, "wars")
		GameQuery.world_ledgers(s, "dynasties")
		GameQuery.world_ledgers(s, "artifacts")
		GameQuery.can_do(s, "cultivate")
		GameQuery.focus_previews(s)
		GameQuery.modal_action_preflight(s, "cultivate")

		# Advisor queries must not crash with player == null.
		Advisor.goals(s)
		Advisor.progress(s)
		Advisor.breakthrough_odds(s)
		Advisor.actions(s)
		Advisor.can_work_here(s)
		Advisor.alerts(s)
		Advisor.nearest_work_place(s)
		Advisor.next_hop(s, place_id, other_id)
		Advisor.herb_ground_for(s, "hoang_tinh_sam")
		Advisor.plant_plan(s)
		Advisor.brew_plan(s)
		Advisor.focus_preview(s, "cultivate")
		assert_eq(s.rng.state, rng_before, "null-player read audit drew 0 RNG (ratings=%s)" % str(ratings_enabled))

		# Player-requiring ## Action. methods fail closed cleanly when player == null.
		for act_res in [
			s.cultivate(1),
			s.closed_door(1),
			s.meditate_heart_demon(),
			s.mission(),
			s.explore(),
			s.search(),
			s.travel(other_id),
			s.teleport(other_id),
			s.breakthrough(),
			s.commit_perk("dummy"),
			s.detach_to_observer(),
		]:
			assert_false(bool((act_res as Dictionary).get("ok", true)), "mortal action fails closed when detached")

		# Position at Winter (season 3) and seed pre-existing "open" auction, expiring event flag, & pavilion leak.
		s.season = 3
		var pre_year: int = s.year
		var exp_s: int = s.season_index() + 1
		_EventStore.set_flag(s.db, "world", "obs_audit_expiring_flag", exp_s, true)
		assert_true(
			_EventStore.has_flag(s.db, "world", "obs_audit_expiring_flag", s.season_index()),
			"precondition: flag set"
		)

		var open_auc_id: String = ""
		if s.db.count(WorldEconomy.TABLE) > 0:
			var irng := RandomNumberGenerator.new()
			irng.seed = 7101
			var house_item: Dictionary = s.items.artifact(irng, 0, 1)
			house_item["owner_id"] = "auction:auc_obs_open"
			var hid: String = s.db.add("items", house_item)
			open_auc_id = "auc_obs_open"
			s.db.put(_MarketAuctions.TABLE, {
				"id": open_auc_id,
				"place_id": place_id,
				"status": "open",
				"fire_season": s.season_index(),
				"announced_season": s.season_index() - 2,
				"is_grand": false,
				"lots": [{
					"id": "lot_obs_1",
					"item_id": hid,
					"consignor_id": "",
					"reserve": 50,
					"status": "pending",
					"reserved_listing_fee": 0,
				}],
				"live_state": {"active": false},
			})

		s.db.put("world", {
			"id": _MarketPavilion.LEAK_WORLD_RECORD,
			"next_seq": 1,
			"leaks": [{
				"id": "leak_1",
				"owner_sect_id": sect_id,
				"place_id": place_id,
				"seller_id": npc_id,
				"seasons_remaining": 3,
				"discovered": false,
			}],
		})

		# Step Winter -> Spring via observer_step() -> _pass_world_only_season().
		var step_res: Dictionary = s.observer_step("1x")
		assert_true(bool(step_res.get("ok", false)), "Winter -> Spring observer_step succeeds (ratings=%s)" % str(ratings_enabled))
		assert_eq(s.year, pre_year + 1, "year rolled over Winter -> Spring")
		assert_eq(s.season, 0, "season reset to Spring (0)")
		assert_true(s.player == null, "player remains null across rollover")
		assert_false(
			_EventStore.has_flag(s.db, "world", "obs_audit_expiring_flag", s.season_index()),
			"expiring event flag cleared on rollover"
		)
		var flag_still_in_db: bool = false
		for fl in s.db.all("event_flags"):
			if str((fl as Dictionary).get("name", "")) == "obs_audit_expiring_flag":
				flag_still_in_db = true
		assert_false(flag_still_in_db, "expired event flag removed from WorldDB")
		if open_auc_id != "":
			var auc_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, open_auc_id)
			assert_true(
				str(auc_after.get("status", "open")) != "open",
				"pre-existing open auction resolved before rollover"
			)
		var leak_rec: Dictionary = s.db.get_record("world", _MarketPavilion.LEAK_WORLD_RECORD)
		var leak0: Dictionary = Array(leak_rec.get("leaks", []))[0] as Dictionary
		assert_eq(int(leak0.get("seasons_remaining", 3)), 2, "pavilion manual leak ticked down by 1 season")
		s.shutdown()


func test_observer_persistence_summary_one_life_post_death_reloaded_flag_and_empty_rating_current() -> void:
	var gd: GameData = TestFixtures.small_game_data(true, 120, 60)
	var llm := LlmService.new(gd)
	llm.enabled = false

	# 1. Detached observer save/load returns "Loaded Observer World — <clock>." and preserves _rating_batch == null
	#    when rating_current is explicitly empty.
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	assert_true(bool(s.new_game_with_world(7102, {}, TestFixtures.cached_world(7102, gd), "observer").get("ok", false)))
	var saved: Dictionary = s.to_dict()
	assert_eq(str(saved.get("player_id", "nonempty")), "", "detached observer to_dict emits empty player_id")
	saved["rating_current"] = {}

	var s_loaded := GameSession.new(gd, llm, TestFixtures.tree())
	s_loaded.ratings_background = false
	var lr: Dictionary = s_loaded.load_dict(saved)
	assert_true(bool(lr.get("ok", false)), "observer load_dict succeeds: %s" % str(lr.get("lines", [])))
	assert_true(s_loaded.player == null, "loaded observer session has player == null")
	var expected_line: String = "Loaded Observer World — %s." % s_loaded.clock_label()
	assert_true(Array(lr.get("lines", [])).has(expected_line), "load summary matches canonical observer line: %s" % str(lr.get("lines", [])))
	assert_true(s_loaded._rating_batch == null, "empty observer rating_current keeps _rating_batch == null")
	s.shutdown()
	s_loaded.shutdown()

	# 2. One-Life POST_DEATH_OBSERVER save/reload preserves death_reloaded == false even when CodexStore
	#    already contains a recorded death for this playthrough_id.
	var codex_store := CodexStore.new()
	var s_ol := GameSession.new(gd, llm, TestFixtures.tree(), codex_store)
	s_ol.ratings_background = false
	assert_true(bool(s_ol.new_game_with_world(7103, {
		"mode": "roll", "name": "Nhất Sinh Quan", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": KarmicRules.MODE_ONE_LIFE,
	}, TestFixtures.cached_world(7103, gd)).get("ok", false)))
	s_ol._end_life("Old age")
	assert_true(s_ol.life_over, "precondition: One-Life character died")
	var enter_res: Dictionary = s_ol.enter_observer_mode("post_death")
	assert_true(bool(enter_res.get("ok", false)), "post-death observer transition succeeds: %s" % str(enter_res))
	assert_eq(s_ol.session_mode(), GameSession.MODE_POST_DEATH_OBSERVER)
	assert_false(s_ol.death_reloaded, "death_reloaded is false before save")

	var pd_saved: Dictionary = s_ol.to_dict()
	var s_pd_reload := GameSession.new(gd, llm, TestFixtures.tree(), codex_store)
	s_pd_reload.ratings_background = false
	var pd_lr: Dictionary = s_pd_reload.load_dict(pd_saved)
	assert_true(bool(pd_lr.get("ok", false)), "POST_DEATH_OBSERVER reload succeeds: %s" % str(pd_lr.get("lines", [])))
	assert_eq(s_pd_reload.session_mode(), GameSession.MODE_POST_DEATH_OBSERVER)
	assert_false(s_pd_reload.death_reloaded, "reloading One-Life POST_DEATH_OBSERVER must keep death_reloaded == false")
	assert_true(Array(pd_lr.get("lines", [])).has("Loaded Observer World — %s." % s_pd_reload.clock_label()))
	s_ol.shutdown()
	s_pd_reload.shutdown()


func test_character_owned_optional_keys_reflection_and_sync_player_contract() -> void:
	# (a) Reflection test: Character.OWNED_OPTIONAL_KEYS equals exact diff between maximal populated & default to_dict().
	var c_def := Character.new()
	c_def.is_player = true
	var d_def: Dictionary = c_def.to_dict()

	var c_max := Character.new()
	c_max.is_player = true
	c_max.gp_access_toggles = {"pl_1": 1}
	c_max.dao_do_masteries = {"0": "mastery_alpha"}
	c_max.bonus_mastery_points = 3
	c_max.canonical_dao = "sword_dao"
	c_max.dao_facet = "blade_edge"
	c_max.scripted_dao = {"id": "sd_1", "stage": 1}
	c_max.avatar_way_id = "way_sword"
	c_max.prep_choice_presets = {"preset_1": "stance_aggressive"}
	c_max.stored_jade_art = "sword_slash"
	c_max.si_chosen_tag = "righteous"
	c_max.former_sect_id = "s_old"
	c_max.marital_status = "widowed"
	c_max.late_spouse = "p_late_1"
	c_max.late_dao_lu = "p_late_2"
	var d_max: Dictionary = c_max.to_dict()

	var diff_keys: Array[String] = []
	for k in d_max.keys():
		if not d_def.has(k):
			diff_keys.append(str(k))
	diff_keys.sort()
	var owned_sorted: Array[String] = []
	for k in Character.OWNED_OPTIONAL_KEYS:
		owned_sorted.append(str(k))
	owned_sorted.sort()
	assert_eq(diff_keys, owned_sorted, "Character.OWNED_OPTIONAL_KEYS must equal exact diff of maximal vs default to_dict()")

	# (b), (c), (d): sync_player() closed-set contract + save/load + created_by preservation across detach.
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(7104, {"mode": "roll", "name": "Đồng Bộ", "gender": "male", "origin": "tan_tu"}, gd)
	var pid: String = s.player.id

	# Populate all 10 Character-owned optional keys, sync, verify present in DB.
	s.player.gp_access_toggles = {"pl_test": 1}
	s.player.dao_do_masteries = {"0": "mastery_test"}
	s.player.bonus_mastery_points = 2
	s.player.canonical_dao = "dao_test"
	s.player.dao_facet = "facet_test"
	s.player.scripted_dao = {"id": "sd_test", "stage": 1}
	s.player.avatar_way_id = "way_test"
	s.player.prep_choice_presets = {"p1": "stance_test"}
	s.player.stored_jade_art = "jade_art_test"
	s.player.si_chosen_tag = "tag_test"
	s.sync_player()

	var ten_keys: Array[String] = [
		"gp_access_toggles", "dao_do_masteries", "bonus_mastery_points", "canonical_dao", "dao_facet",
		"scripted_dao", "avatar_way_id", "prep_choice_presets", "stored_jade_art", "si_chosen_tag",
	]
	var rec_pop: Dictionary = s.db.get_record("people", pid)
	for k in ten_keys:
		assert_true(rec_pop.has(k), "precondition: populated optional key '%s' stored in DB" % k)

	# Inject 4 tick-written keys + world-owned NPC metadata + "cast" provenance into DB record directly.
	rec_pop["former_sect_id"] = "s_fallen_99"
	rec_pop["marital_status"] = "widowed"
	rec_pop["late_spouse"] = "p_spouse_99"
	rec_pop["late_dao_lu"] = "p_daolu_99"
	rec_pop["evergreen_prodigy"] = true
	rec_pop["thien_xu_heat"] = 17
	rec_pop["co_parent_id"] = "p_coparent_99"
	rec_pop["tournament_champion_title"] = "First Under Heaven"
	rec_pop["expelled_from_sect"] = "s_old_expel"
	rec_pop["observer_watched"] = true
	rec_pop["divine_touched"] = true
	rec_pop["prior_player"] = true
	rec_pop["has_ledger_or_biography_milestone"] = true
	rec_pop["agent"] = {"tier": 0, "state": "roaming"}
	rec_pop["created_by"] = "cast"
	s.db.put("people", rec_pop)

	# Clear all 10 Character-owned optional keys on live s.player (leaving 4 tick-written keys empty on Character).
	s.player.gp_access_toggles = {}
	s.player.dao_do_masteries = {}
	s.player.bonus_mastery_points = 0
	s.player.canonical_dao = ""
	s.player.dao_facet = ""
	s.player.scripted_dao = {}
	s.player.avatar_way_id = ""
	s.player.prep_choice_presets = {}
	s.player.stored_jade_art = ""
	s.player.si_chosen_tag = ""
	s.player.former_sect_id = ""
	s.player.marital_status = ""
	s.player.late_spouse = ""
	s.player.late_dao_lu = ""
	s.sync_player()

	# Save and reload to verify persistence of cleared 10 keys, pulled 4 tick-written keys, and preserved world metadata.
	var saved: Dictionary = s.to_dict()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s2 := GameSession.new(gd, llm, TestFixtures.tree())
	s2.ratings_background = false
	assert_true(bool(s2.load_dict(saved).get("ok", false)), "reload after sync_player succeeds")
	var rec_after: Dictionary = s2.db.get_record("people", pid)

	for k in ten_keys:
		assert_false(rec_after.has(k), "cleared Character-owned optional key '%s' must stay cleared after sync_player + reload" % k)
	assert_eq(str(rec_after.get("former_sect_id", "")), "s_fallen_99", "tick-written former_sect_id pulled through")
	assert_eq(str(rec_after.get("marital_status", "")), "widowed", "tick-written marital_status pulled through")
	assert_eq(str(rec_after.get("late_spouse", "")), "p_spouse_99", "tick-written late_spouse pulled through")
	assert_eq(str(rec_after.get("late_dao_lu", "")), "p_daolu_99", "tick-written late_dao_lu pulled through")
	assert_eq(s2.player.former_sect_id, "s_fallen_99")
	assert_eq(s2.player.marital_status, "widowed")
	assert_eq(s2.player.late_spouse, "p_spouse_99")
	assert_eq(s2.player.late_dao_lu, "p_daolu_99")

	# World-owned NPC metadata survives untouched.
	assert_true(bool(rec_after.get("evergreen_prodigy", false)), "evergreen_prodigy survives sync_player")
	assert_eq(int(rec_after.get("thien_xu_heat", 0)), 17, "thien_xu_heat survives sync_player")
	assert_eq(str(rec_after.get("co_parent_id", "")), "p_coparent_99", "co_parent_id survives sync_player")
	assert_eq(str(rec_after.get("tournament_champion_title", "")), "First Under Heaven", "tournament title survives")
	assert_eq(str(rec_after.get("expelled_from_sect", "")), "s_old_expel", "expelled_from_sect survives")
	assert_true(bool(rec_after.get("observer_watched", false)), "observer_watched survives")
	assert_true(bool(rec_after.get("divine_touched", false)), "divine_touched survives")
	assert_true(bool(rec_after.get("prior_player", false)), "prior_player survives")
	assert_true(bool(rec_after.get("has_ledger_or_biography_milestone", false)), "milestone flag survives")
	assert_eq(str(Dictionary(rec_after.get("agent", {})).get("state", "")), "roaming", "agent dict survives")
	assert_eq(str(rec_after.get("created_by", "")), "cast", "cast created_by provenance preserved across sync_player")

	# Detach and confirm "cast" provenance survives detach_to_observer().
	assert_true(bool(s2.detach_to_observer().get("ok", false)), "detach_to_observer succeeds")
	assert_eq(str(s2.db.get_record("people", pid).get("created_by", "")), "cast", "cast created_by survives detach")

	# Also verify "worldgen" created_by provenance survives sync_player().
	var s3: GameSession = TestFixtures.cached_session(7105, {"mode": "roll", "name": "Thế Giới", "gender": "female", "origin": "tan_tu"}, gd)
	var rec3: Dictionary = s3.db.get_record("people", s3.player.id)
	rec3["created_by"] = "worldgen"
	s3.db.put("people", rec3)
	s3.sync_player()
	assert_eq(str(s3.db.get_record("people", s3.player.id).get("created_by", "")), "worldgen", "worldgen created_by preserved")
	s.shutdown()
	s2.shutdown()
	s3.shutdown()


func test_w8_sidecar_19_fields_game_menu_badges_and_8_key_frontend_block() -> void:
	var s: GameSession = _new_observer_session(7106, false)
	# Use a 64-bit seed above 2^53 to prove String serialization avoids float64 precision loss.
	var big_seed: int = 9007199254740993
	s.seed_value = big_seed
	var versions := {
		"map_version": str(s.gd.file(ContinentData.DATA_FILE).get("map_version", "")),
		"provinces_version": int(s.gd.file(Provinces.FILE).get("provinces_version", 0)),
		"world_data_version": int(s.gd.file("world_history").get("world_data_version", 0)),
	}
	var loc_en: Loc = TestFixtures.shared_loc("en", s.gd)
	var tmp_dir: String = "user://test_obs_w8_sidecar_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tmp_dir))

	var fe_input := {
		"outliner_pins": ["p1", "p2"],
		"focus_baselines": {"cultivate": "low"},
		"once_per_bottleneck": true,
		"once_per_lifespan": true,
		"observer_last_run_speed": "10x",
		"observer_auto_pause": {
			"preset": "quiet",
			"spoiler_safe_duels": false,
			"watched_npc_death": false,
			"world_era_change": true,
		},
		"observer_drawer_open": true,
		"map_traveler_filter": {"mortal": "arc_leads", "observer": "elites"},
	}

	var req: Dictionary = _MapSaveCoordinator.build_save_request(
		s, tmp_dir, "obs_slot", "Observer Chronicle", false, fe_input, versions, loc_en
	)
	var job: Dictionary = _MapSaveCoordinator.execute_save_job(s, req)
	assert_true(bool(job.get("ok", false)), "execute_save_job succeeds for detached observer")
	assert_eq(int(job.get("meta_err", -1)), OK, "sidecar write returns OK")

	# Verify exact 19-field W8 meta/<slot>.json schema on disk.
	var meta_raw: Variant = SaveStore.new(tmp_dir.path_join("meta")).read("obs_slot")
	assert_true(meta_raw is Dictionary, "meta/<slot>.json is a Dictionary")
	var meta_d: Dictionary = meta_raw as Dictionary
	var got_keys: Array[String] = []
	for k in meta_d.keys():
		got_keys.append(str(k))
	got_keys.sort()
	var exp_keys: Array[String] = _SIDECAR_19_KEYS.duplicate()
	exp_keys.sort()
	assert_eq(got_keys, exp_keys, "sidecar has exact 19 canonical W8 keys")
	assert_true(meta_d["seed"] is String, "sidecar seed is strictly String")
	assert_eq(str(meta_d["seed"]), str(big_seed), "64-bit seed preserved verbatim without float64 loss")
	assert_true(meta_d["sandbox_mode"] is bool, "sidecar sandbox_mode is bool")
	assert_false(bool(meta_d["sandbox_mode"]), "read-only observer sidecar has sandbox_mode == false")
	assert_eq(str(meta_d["playthrough_status"]), "observer")
	assert_eq(int(meta_d["realm_index"]), -1, "detached observer sidecar realm_index == -1")
	assert_eq(int(meta_d["stage"]), -1, "detached observer sidecar stage == -1")
	var expected_obs_view: String = loc_en.t("ui.menu.observer_view") if loc_en.has_key("ui.menu.observer_view") else "Observer View"
	assert_eq(str(meta_d["realm"]), expected_obs_view, "detached observer sidecar uses ui.menu.observer_view")

	# Verify build_save_rows reads the 19-field sidecar & coerces legacy integer seed + missing sandbox_mode.
	var rows: Array = _MapSaveCoordinator.build_save_rows(tmp_dir, versions)
	assert_eq(rows.size(), 1, "build_save_rows returns 1 row")
	var row0: Dictionary = rows[0] as Dictionary
	assert_true(bool(row0.get("ok", false)))
	assert_eq(str(row0.get("seed", "")), str(big_seed))
	assert_false(bool(row0.get("sandbox_mode", true)))
	assert_eq(int(row0.get("realm_index", 0)), -1)

	# Simulate legacy sidecar with integer seed and omitted sandbox_mode.
	var legacy_meta: Dictionary = meta_d.duplicate(true)
	legacy_meta["seed"] = 424242
	legacy_meta.erase("sandbox_mode")
	SaveStore.new(tmp_dir.path_join("meta")).write("obs_slot", legacy_meta)
	var legacy_rows: Array = _MapSaveCoordinator.build_save_rows(tmp_dir, versions)
	assert_eq(str((legacy_rows[0] as Dictionary).get("seed", "")), "424242", "legacy integer seed coerced to String")
	assert_false(bool((legacy_rows[0] as Dictionary).get("sandbox_mode", true)), "omitted sandbox_mode defaults false")

	# Verify GameMenu helpers (mode_badge, _save_realm_index, format_save_row_realm, _row_a11y_name).
	var menu: Control = auto_free(_GameMenu.new())
	menu.loc = loc_en
	var obs_row := {"slot": "obs_slot", "playthrough_status": "observer", "playthrough_mode": KarmicRules.MODE_ONE_LIFE, "realm_index": -1, "stage": -1, "sandbox_mode": false}
	var obs_sb_row := {"slot": "obs_sb", "playthrough_status": "observer", "playthrough_mode": KarmicRules.MODE_ONE_LIFE, "realm_index": -1, "stage": -1, "sandbox_mode": true}
	var act_sb_row := {"slot": "act_sb", "playthrough_status": KarmicRules.STATUS_ACTIVE, "playthrough_mode": KarmicRules.MODE_CONTINUE, "realm_index": 2, "stage": 1, "sandbox_mode": true}

	assert_eq(_GameMenu._save_realm_index(obs_row, "Qi Refining Layer 1"), -1, "observer row realm index guarded to -1")
	assert_eq(menu.format_save_row_realm(obs_row), expected_obs_view, "format_save_row_realm renders observer_view")
	var badge_obs: String = _GameMenu.mode_badge(obs_row, loc_en)
	var badge_obs_sb: String = _GameMenu.mode_badge(obs_sb_row, loc_en)
	var badge_act_sb: String = _GameMenu.mode_badge(act_sb_row, loc_en)
	assert_true(badge_obs.to_lower().contains("observer"), "observer badge mentions Observer: %s" % badge_obs)
	assert_false(badge_obs.to_lower().contains("one life"), "observer badge never falls through to One Life")
	assert_true(badge_obs_sb.to_lower().contains("observer") and badge_obs_sb.to_lower().contains("sandbox"), "observer+sandbox badge: %s" % badge_obs_sb)
	assert_true(badge_act_sb.to_lower().contains("sandbox"), "active+sandbox badge: %s" % badge_act_sb)
	var a11y_obs: String = menu._row_a11y_name("Observer Chronicle\nY1200", obs_sb_row)
	assert_true(a11y_obs.contains(badge_obs_sb), "_row_a11y_name includes localized Observer · Sandbox badge")

	# Verify 8-key "frontend" block validation & Continue-mode succession preservation on BOTH
	# MapSaveCoordinator and GameSession, plus independent rejection of malformed keys.
	var gs_val: Dictionary = GameSession.validate_frontend_block(fe_input)
	var msc_val: Dictionary = _MapSaveCoordinator.parse_frontend_block(fe_input)
	for parsed in [gs_val, msc_val]:
		assert_eq(str(parsed.get("observer_last_run_speed", "")), "10x")
		assert_true(bool(parsed.get("observer_drawer_open", false)))
		var ap_d: Dictionary = parsed.get("observer_auto_pause", {}) as Dictionary
		assert_eq(str(ap_d.get("preset", "")), "quiet")
		assert_false(bool(ap_d.get("spoiler_safe_duels", true)))
		assert_false(bool(ap_d.get("watched_npc_death", true)))
		assert_true(bool(ap_d.get("world_era_change", false)))
		var tf_d: Dictionary = parsed.get("map_traveler_filter", {}) as Dictionary
		assert_eq(str(tf_d.get("mortal", "")), "arc_leads")
		assert_eq(str(tf_d.get("observer", "")), "elites")

	# Continue-mode succession clears life-scoped keys while preserving all 4 Observer keys + outliner_pins.
	var gs_clr: Dictionary = GameSession.clear_frontend_life_block(fe_input)
	var msc_clr: Dictionary = _MapSaveCoordinator.clear_frontend_life_block(fe_input)
	for clr in [gs_clr, msc_clr]:
		assert_eq(Dictionary(clr.get("focus_baselines", {})), {}, "focus_baselines cleared on succession")
		assert_false(bool(clr.get("once_per_bottleneck", true)), "once_per_bottleneck cleared")
		assert_false(bool(clr.get("once_per_lifespan", true)), "once_per_lifespan cleared")
		assert_eq(Array(clr.get("outliner_pins", [])), ["p1", "p2"], "outliner_pins preserved")
		assert_eq(str(clr.get("observer_last_run_speed", "")), "10x", "observer_last_run_speed preserved")
		assert_true(bool(clr.get("observer_drawer_open", false)), "observer_drawer_open preserved")
		assert_eq(str(Dictionary(clr.get("observer_auto_pause", {})).get("preset", "")), "quiet", "observer_auto_pause preserved")
		assert_eq(str(Dictionary(clr.get("map_traveler_filter", {})).get("observer", "")), "elites", "map_traveler_filter preserved")

	# Independent per-key validation: malformed observer_last_run_speed falls back to "1x" without dropping valid siblings.
	var malformed := {
		"observer_last_run_speed": "999x",
		"observer_drawer_open": "not_a_bool",
		"observer_auto_pause": {"preset": "bogus", "watched_npc_death": false, "evil_key": true},
		"map_traveler_filter": {"mortal": "bad_val", "observer": "elites"},
	}
	for bad_parsed in [GameSession.validate_frontend_block(malformed), _MapSaveCoordinator.parse_frontend_block(malformed)]:
		assert_eq(str(bad_parsed.get("observer_last_run_speed", "")), "1x", "invalid speed falls back to 1x")
		assert_false(bool(bad_parsed.get("observer_drawer_open", true)), "invalid drawer bool falls back to false")
		var bad_ap: Dictionary = bad_parsed.get("observer_auto_pause", {}) as Dictionary
		assert_eq(str(bad_ap.get("preset", "")), "story", "invalid preset falls back to story")
		assert_false(bool(bad_ap.get("watched_npc_death", true)), "valid sibling bool preserved")
		assert_false(bad_ap.has("evil_key"), "unknown sub-key stripped by 15-key allowlist")
		var bad_tf: Dictionary = bad_parsed.get("map_traveler_filter", {}) as Dictionary
		assert_eq(str(bad_tf.get("mortal", "")), "off", "invalid mortal filter falls back to off")
		assert_eq(str(bad_tf.get("observer", "")), "elites", "valid observer filter preserved")

	# Clean up temp save folder.
	_MapSaveCoordinator.delete_save_slot(tmp_dir, "obs_slot")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_dir.path_join("meta")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_dir))
	s.shutdown()


func test_detached_observer_semantic_non_empty_continental_views_and_queries() -> void:
	var s: GameSession = _new_observer_session(7109, false)
	assert_true(s.player == null, "detached Observer Mode has s.player == null")
	assert_true(s.is_observer_mode(), "session is in Observer Mode")

	# Step 4 seasons so WorldEconomy markets produce stock, diverge prices, and schedule/announce auctions.
	for _i in range(4):
		assert_true(bool(s.observer_step("1x", {"preset": "quiet"}, {}).get("ok", false)), "observer_step advances economy")

	# Ensure at least one announced auction exists if RNG happened to clear/skip auctions on this small seed.
	var has_active_auc: bool = false
	for raw_a in s.db.all(_MarketAuctions.TABLE):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("status", "")) in ["announced", "open"]:
			has_active_auc = true
			break
	if not has_active_auc:
		var refs: Dictionary = _first_place_and_npc(s)
		var irng := RandomNumberGenerator.new()
		irng.seed = 7109
		var a_it: Dictionary = s.items.artifact(irng, 1, 2)
		a_it["owner_id"] = _MarketAuctions.auction_owner("auc_obs_sem_1")
		var a_iid: String = s.db.add("items", a_it)
		s.db.put(_MarketAuctions.TABLE, {
			"id": "auc_obs_sem_1",
			"place_id": str(refs.place),
			"status": "announced",
			"announced_season": s.season_index(),
			"fire_season": s.season_index() + 4,
			"is_grand": false,
			"lots": [{
				"lot_id": "lot_sem_1",
				"item_id": a_iid,
				"consignor_id": "",
				"reserve": 200,
				"status": "pending",
			}],
		})

	var rng_before: int = s.rng.state

	# 1. GameQuery.continental_auctions_view(s)
	var cav: Dictionary = GameQuery.continental_auctions_view(s)
	assert_true(bool(cav.get("ok", false)), "continental_auctions_view ok in Observer Mode")
	assert_true(bool(cav.get("observer_mode", false)), "continental_auctions_view sets observer_mode == true")
	var auc_rows: Array = Array(cav.get("auctions", []))
	assert_true(auc_rows.size() > 0, "continental_auctions_view returns non-empty auctions list when detached")
	assert_eq(int(cav.get("total", 0)), auc_rows.size())
	var a0: Dictionary = auc_rows[0] as Dictionary
	assert_true(str(a0.get("id", "")) != "" and str(a0.get("place_id", "")) != "", "auction row carries id and place_id")
	assert_false(bool(a0.get("can_attend", true)), "detached observer auction row sets can_attend == false")
	assert_false(bool(a0.get("can_consign", true)), "detached observer auction row sets can_consign == false")

	# 2. GameQuery.net_arbitrage_view(s)
	var nav: Dictionary = GameQuery.net_arbitrage_view(s)
	assert_true(bool(nav.get("ok", false)), "net_arbitrage_view ok in Observer Mode")
	assert_true(bool(nav.get("observer_mode", false)), "net_arbitrage_view sets observer_mode == true")
	var arb_routes: Array = Array(nav.get("routes", []))
	assert_true(arb_routes.size() > 0, "net_arbitrage_view computes non-empty continental routes when detached")
	assert_true(int(nav.get("profitable_count", 0)) > 0, "net_arbitrage_view profitable_count > 0 when detached")
	var r0: Dictionary = arb_routes[0] as Dictionary
	assert_true(str(r0.get("origin_market_id", "")) != "" and str(r0.get("dest_market_id", "")) != "", "arbitrage route names origin and dest markets")
	assert_true(int(r0.get("realized_net_profit", 0)) > 0, "arbitrage route reports positive spread profit")

	# 3. GameQuery.economy_view(s)
	var ev: Dictionary = GameQuery.economy_view(s)
	assert_true(bool(ev.get("observer_mode", false)), "economy_view sets observer_mode == true when detached")
	var ev_sum: Dictionary = ev.get("summary", {}) as Dictionary
	assert_true(float(ev_sum.get("world_money_m", 0.0)) > 0.0, "economy_view summary.world_money_m > 0")
	assert_true(int(ev_sum.get("market_count", 0)) > 0, "economy_view summary.market_count > 0")
	assert_true(float(ev_sum.get("avg_price_index", 0.0)) > 0.0, "economy_view summary.avg_price_index > 0")
	var ev_goods: Array = Array(ev.get("goods", []))
	var ev_classes: Array = Array(ev.get("classes", []))
	var ev_markets: Array = Array(ev.get("markets", []))
	assert_true(ev_goods.size() > 0, "economy_view returns non-empty goods")
	assert_true(ev_classes.size() > 0, "economy_view returns non-empty classes")
	assert_true(ev_markets.size() > 0, "economy_view returns non-empty markets")
	var total_good_stock: float = 0.0
	var positive_price_goods: int = 0
	for g_v in ev_goods:
		var gd_row: Dictionary = g_v as Dictionary
		total_good_stock += float(gd_row.get("world_stock", 0.0))
		if float(gd_row.get("avg_price_mult", 0.0)) > 0.0:
			positive_price_goods += 1
	assert_true(total_good_stock > 0.0, "economy_view goods carry real continental world_stock > 0")
	assert_eq(positive_price_goods, ev_goods.size(), "every economy_view good has real avg_price_mult > 0")
	var total_cls_stock: float = 0.0
	for c_v in ev_classes:
		var cd_row: Dictionary = c_v as Dictionary
		total_cls_stock += float(cd_row.get("world_stock", 0.0))
		assert_true(float(cd_row.get("avg_price_mult", 0.0)) > 0.0, "class row has avg_price_mult > 0")
	assert_true(total_cls_stock > 0.0, "economy_view classes carry real continental world_stock > 0")

	# 4. GameQuery.historical_borders(s, 1200, 0)
	var hb: Dictionary = GameQuery.historical_borders(s, 1200, 0)
	assert_true(bool(hb.get("ok", false)), "historical_borders(s, 1200, 0) ok when detached")
	assert_eq(int(hb.get("year", -1)), 1200)
	assert_eq(int(hb.get("season", -1)), 0)
	assert_true((hb.get("places", {}) as Dictionary).size() > 0, "historical_borders returns non-empty places map")
	assert_true((hb.get("regions", {}) as Dictionary).size() > 0, "historical_borders returns non-empty regions map")
	assert_true((hb.get("sects", {}) as Dictionary).size() > 0, "historical_borders returns non-empty sects metadata")

	# 5. GameQuery.ones_to_watch(s)
	var otw: Array = GameQuery.ones_to_watch(s)
	assert_true(otw.size() > 0, "ones_to_watch returns non-empty curated cultivators list when detached")
	for row_v in otw:
		var row: Dictionary = row_v as Dictionary
		assert_true(str(row.get("pid", "")) != "", "ones_to_watch entry has pid")
		assert_true(str(row.get("name", "")) != "", "ones_to_watch entry has name")
		assert_true(str(row.get("realm_label", "")) != "", "ones_to_watch entry has realm_label")
		assert_true(str(row.get("category", "")) in ["prodigies", "relics", "successors", "arc_leads"], "ones_to_watch entry has valid category")
		assert_true(str(row.get("reason", "")) != "", "ones_to_watch entry has reason")
		assert_true(row.get("portrait", null) is Dictionary, "ones_to_watch entry has portrait Dictionary")

	assert_eq(s.rng.state, rng_before, "all semantic Observer queries drew 0 RNG")
	s.shutdown()
