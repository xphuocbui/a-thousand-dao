extends DaoTestSuite
## ADR-0006 decision 1: reads never change the world. Every GameSession read method and Guidance read
## (StateSnapshot, Advisor, GameQuery) leaves to_dict() (which holds the World DB and the session random stream's state)
## exactly as it was. A small world with Power Rankings on, so the power reads have rating records to touch.

var _ro_session: GameSession = null

## Explicit non-query public hooks on GameQuery (config / cache eviction only; never state readers).
const _NON_QUERY_GAME_QUERY_ALLOWLIST: Array[String] = [
	"register_l10n_provider",
	"flush_pending_cache_evictions",
]


static func _gd_on() -> GameData:
	return TestFixtures.small_game_data(true, 240, 120)


func before() -> void:
	super.before()
	_ro_session = _session()


func after() -> void:
	if _ro_session != null and is_instance_valid(_ro_session):
		_ro_session.shutdown()
	_ro_session = null
	super.after()


func _session() -> GameSession:
	return TestFixtures.cached_session(
		5151,
		{"mode": "roll", "name": "Đọc Thử", "gender": "male", "origin": "tan_tu"},
		_gd_on()
	)


static func _state(s: GameSession) -> String:
	return TestFixtures.state_digest(s)


func test_reading_the_power_of_a_stale_player_changes_nothing() -> void:
	# The player's build moves ahead of its rating between actions; the HUD then reads the power number. Before ADR-0006
	# that read synced the record, marked it Stale and ran the player's panel: the world changed because the UI looked.
	var s := _session()
	assert_eq(str(s.ratings.refresh_person(s.db.get_record("people", s.player.id)).state), RatingService.RATED, "precondition: the player is rated at world generation")
	s.player.level += 1   # the build changed (as between two actions)
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	s.player_power()
	StateSnapshot.take(s)
	assert_eq(_state(s), before, "reading the power changed the world")
	assert_eq(s.rng.state, rng_before, "reading the power drew from session.rng")
	var td_check: Dictionary = s.to_dict()
	assert_false(td_check.has("_read_cache"), "to_dict never serializes _read_cache")
	assert_false(td_check.has("state_revision"), "to_dict never serializes state_revision")
	s.shutdown()


func _build_reads(s: GameSession) -> Dictionary:
	var here: String = str(s.player.location_id) if s.player != null else ""
	if here == "":
		for p in s.db.all("places"):
			if p.has("tile"):
				here = str(p.id)
				break
	var here_rec: Dictionary = s.db.peek_record("places", here)
	var here_tile: Array = Array(here_rec.get("tile", [0, 0]))
	var here_tx: int = int(here_tile[0]) if here_tile.size() >= 1 else 0
	var here_ty: int = int(here_tile[1]) if here_tile.size() >= 2 else 0
	var other: String = ""
	for p in s.db.all("places"):
		if str(p.id) != here and p.has("tile"):
			other = str(p.id)
			break
	var npc: String = ""
	var npc_human_a: String = ""
	var npc_human_b: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)):
			if npc == "":
				npc = str(p.id)
			if not bool(p.get("is_beast", false)):
				if npc_human_a == "":
					npc_human_a = str(p.id)
				elif npc_human_b == "":
					npc_human_b = str(p.id)
			if npc != "" and npc_human_a != "" and npc_human_b != "":
				break
	if npc_human_a == "":
		npc_human_a = npc
	if npc_human_b == "":
		npc_human_b = npc
	var provs_cfg: Array = Array(s.gd.file("world_provinces").get("provinces", []))
	var prov_id: int = int((provs_cfg[0] as Dictionary).get("id", 1)) if not provs_cfg.is_empty() else 1
	var first_sect: String = str(s.db.all("sects")[0].id) if not s.db.all("sects").is_empty() else ""
	var starter_diag: Dictionary = Diagrams.record_of(s.gd, str(Diagrams.cfg(s.gd).starter))
	return {
		"clock_label": func(): return s.clock_label(),
		"season_index": func(): return s.season_index(),
		"has_pending_event": func(): return s.has_pending_event(),
		"teleport_fee": func(): return s.teleport_fee(other),
		"clue_lines": func(): return s.clue_lines(),
		"abode_lines": func(): return s.abode_lines(),
		"work_lines": func(): return s.work_lines(),
		"array_lines": func(): return s.array_lines(),
		"ratings_on": func(): return s.ratings_on(),
		"player_power": func(): return s.player_power(),
		"power_of_person": func(): return s.power_of_person(npc),
		"place_density": func(): return s.place_density(here),
		"tree_starts": func(): return s.tree_starts(),
		"talisman_available": func(): return s.talisman_available(),
		"local_density": func(): return s.local_density(s.sheet()),
		"sheet": func(): return s.sheet(),
		"StateSnapshot.of": func(): return StateSnapshot.of(s),
		"StateSnapshot.take": func(): return StateSnapshot.take(s),
		"GameSession.session_mode": func(): return s.session_mode(),
		"GameSession.is_observer_mode": func(): return s.is_observer_mode(),
		"GameSession.is_sandbox_mode": func(): return s.is_sandbox_mode(),
		"GameSession.observer_state": func(): return s.observer_state(),
		"GameSession.observer_refresh_ratings": func(): return s.observer_refresh_ratings(),
		"Advisor.goals": func(): return Advisor.goals(s),
		"Advisor.progress": func(): return Advisor.progress(s),
		"Advisor.breakthrough_odds": func(): return Advisor.breakthrough_odds(s),
		"Advisor.actions": func(): return Advisor.actions(s),
		"Advisor.can_work_here": func(): return Advisor.can_work_here(s),
		"Advisor.alerts": func(): return Advisor.alerts(s),
		"Advisor.nearest_work_place": func(): return Advisor.nearest_work_place(s),
		"Advisor.next_hop": func(): return Advisor.next_hop(s, here, other),
		"Advisor.herb_ground_for": func(): return Advisor.herb_ground_for(s, "hoang_tinh_sam"),
		"Advisor.event_choice_preview": func(): return Advisor.event_choice_preview(s, s.pending_event, 0),
		"GameSession.precompute_pending_event_previews": func(): return s.precompute_pending_event_previews(),
		"Advisor.plant_plan": func(): return Advisor.plant_plan(s),
		"Advisor.brew_plan": func(): return Advisor.brew_plan(s),
		"Advisor.evaluate_manual_sow": func(): return Advisor.evaluate_manual_sow(s, 0, "hoang_tinh_sam"),
		"Advisor.evaluate_manual_layout": func(): return Advisor.evaluate_manual_layout(s, [["hoang_tinh_sam"], ["hoang_tinh_sam"], ["hoa_linh_chi"]]),
		"GameSession.is_safe_seclusion_location": func(): return s.is_safe_seclusion_location(),
		"GameSession.preview_retreat_until_ripe": func(): return s.preview_retreat_until_ripe(),
		"GameQuery.plant_plan": func(): return GameQuery.plant_plan(s),
		"GameQuery.retreat_until_ripe_preview": func(): return GameQuery.retreat_until_ripe_preview(s),
		"GameQuery.can_do": func(): return GameQuery.can_do(s, "retreat_until_ripe"),
		"GameQuery.preview": func(): return GameQuery.preview(s, "retreat_until_ripe"),
		"GameQuery.focus_previews": func(): return GameQuery.focus_previews(s),
		"GameQuery.clock": func(): return GameQuery.clock(s),
		"GameQuery.player": func(): return GameQuery.player(s),
		"GameQuery.here": func(): return GameQuery.here(s),
		"GameQuery.place": func(): return GameQuery.place(s, other),
		"GameQuery.known_places": func(): return GameQuery.known_places(s),
		"GameQuery.people_met_at": func(): return GameQuery.people_met_at(s, here),
		"GameQuery.route_seasons": func(): return GameQuery.route_seasons(s, other),
		"GameQuery.has_clues": func(): return GameQuery.has_clues(s),
		"GameQuery.has_clues_in_current_region": func(): return GameQuery.has_clues_in_current_region(s),
		"GameQuery.pending_event": func(): return GameQuery.pending_event(s),
		"GameQuery.choice_vitality_loss_pct": func(): return GameQuery.choice_vitality_loss_pct({}),
		"GameQuery.format_effect_tag": func(): return GameQuery.format_effect_tag({"type": "linh_thach", "amount": 10}),
		"GameQuery.summarize_choice_outcomes": func(): return GameQuery.summarize_choice_outcomes({}),
		"GameQuery.market_lines": func(): return GameQuery.market_lines(s, here),
		"GameQuery.market_items": func(): return GameQuery.market_items(s, here),
		"GameQuery.market_view": func(): return GameQuery.market_view(s, here),
		"GameQuery.auction_view": func(): return GameQuery.auction_view(s, ""),
		"GameQuery.continental_auctions_view": func(): return GameQuery.continental_auctions_view(s),
		"GameQuery.net_arbitrage_view": func(): return GameQuery.net_arbitrage_view(s),
		"GameQuery.claim_box": func(): return GameQuery.claim_box(s, here),
		"GameQuery.barter_view": func(): return GameQuery.barter_view(s, npc),
		"GameQuery.appraise_barter": func(): return GameQuery.appraise_barter(s, npc, [], []),
		"GameQuery.breakdown rate": func(): return GameQuery.breakdown(s, "rate"),
		"GameQuery.breakdown lifespan": func(): return GameQuery.breakdown(s, "lifespan"),
		"GameQuery.level_requirement": func(): return GameQuery.level_requirement(s),
		"GameQuery.travel_factor": func(): return GameQuery.travel_factor(s),
		"GameQuery.place_lines": func(): return GameQuery.place_lines(s, here),
		"GameQuery.place_land_details": func(): return GameQuery.place_land_details(s, here),
		"GameQuery.tile_land_details": func(): return GameQuery.tile_land_details(s, here_tx, here_ty),
		"GameQuery.place_lore": func(): return GameQuery.place_lore(s, here),
		"GameQuery.black_market_for_place": func(): return GameQuery.black_market_for_place(s, here),
		"GameQuery.continent_features": func(): return GameQuery.continent_features(s),
		"GameQuery.named_routes": func(): return GameQuery.named_routes(s),
		"GameQuery.named_route_between": func(): return GameQuery.named_route_between(s, 0, 1),
		"GameQuery.regions": func(): return GameQuery.regions(s),
		"GameQuery.provinces": func(): return GameQuery.provinces(s),
		"GameQuery.province": func(): return GameQuery.province(s, prov_id),
		"GameQuery.economy_view": func(): return GameQuery.economy_view(s),
		"GameQuery.province_orders": func(): return GameQuery.province_orders(s, prov_id),
		"GameQuery.resources": func(): return GameQuery.resources(s),
		"GameQuery.sheet_lines": func(): return GameQuery.sheet_lines(s),
		"GameQuery.person": func(): return GameQuery.person(s, npc),
		"GameQuery.person_verbs": func(): return GameQuery.person_verbs(s, npc),
		"GameQuery.known_people": func(): return GameQuery.known_people(s),
		"GameQuery.season_focus_yield": func(): return GameQuery.season_focus_yield(s),
		"has_pending_mercy": func(): return s.has_pending_mercy(),
		"GameQuery.event_stories": func(): return GameQuery.event_stories(s),
		"GameQuery.event_news": func(): return GameQuery.event_news(s),
		"GameQuery.quests_journal": func(): return GameQuery.quests_journal(s),
		"GameQuery.board_rumor_leads": func(): return GameQuery.board_rumor_leads(s),
		"GameQuery.quest_offer_view": func(): return GameQuery.quest_offer_view(s, ""),
		"GameQuery.people_at": func(): return GameQuery.people_at(s, here),
		"GameQuery.practice_fight": func(): return GameQuery.practice_fight(s, npc),
		"GameQuery.serialize_fight_view": func(): return GameQuery.serialize_fight_view(s, null, null, null, null, null, null, null),
		"GameQuery.fight_view_from_snapshot": func(): return GameQuery.fight_view_from_snapshot(s, {}),
		"GameQuery.inspect_event_combat_choice": func(): return GameQuery.inspect_event_combat_choice(s, 0),
		"GameQuery.fight_prep_context": func(): return GameQuery.fight_prep_context(s),
		"GameQuery.diagram_view": func(): return GameQuery.diagram_view(s.gd, s.player, starter_diag, 1, [], {}),
		"GameQuery.character": func(): return GameQuery.character(s),
		"GameQuery.character (another person)": func(): return GameQuery.character(s, npc),
		"GameQuery.world_seed": func(): return GameQuery.world_seed(s),
		"GameQuery.inventory": func(): return GameQuery.inventory(s),
		"GameQuery.relationships": func(): return GameQuery.relationships(s),
		"GameQuery.rankings": func(): return GameQuery.rankings(s, s.player.realm_index if s.player != null else 0),
		"GameQuery.rankings top": func(): return GameQuery.rankings(s, "top"),
		"GameQuery.in_calamity": func(): return GameQuery.in_calamity(s),
		"GameQuery.sect": func(): return GameQuery.sect(s, ""),
		"GameQuery.sect other": func(): return GameQuery.sect(s, first_sect),
		"GameQuery.sect_pavilion_and_treasury": func(): return GameQuery.sect_pavilion_and_treasury(s),
		"GameQuery.sect_politics_detail": func(): return GameQuery.sect_politics_detail(s),
		"GameQuery.sect_enforcement_view": func(): return GameQuery.sect_enforcement_view(s),
		"GameQuery.abode": func(): return GameQuery.abode(s),
		"GameQuery.field_plots": func(): return GameQuery.field_plots(s),
		"GameQuery.alchemy_view": func(): return GameQuery.alchemy_view(s),
		"GameQuery.blink_status": func(): return GameQuery.blink_status(s, other),
		"GameQuery.open_abode_preview": func(): return GameQuery.open_abode_preview(s, here_tx, here_ty),
		"GameQuery.formations": func(): return GameQuery.formations(s),
		"GameQuery.formation_catalogue": func(): return GameQuery.formation_catalogue(s),
		"GameSession.diagram_raise_check": func(): return s.diagram_raise_check(str(Diagrams.cfg(s.gd).starter)),
		"GameQuery.outliner": func(): return GameQuery.outliner(s, [npc]),
		"GameQuery.dao_do": func(): return GameQuery.dao_do(s),
		"GameQuery.dao_do_cluster_mastery": func(): return GameQuery.dao_do_cluster_mastery(s, 0),
		"GameQuery.dao_do_plan_summary": func(): return GameQuery.dao_do_plan_summary(s, []),
		"GameQuery.side_trees": func(): return GameQuery.side_trees(s),
		"GameQuery.side_tree": func(): return GameQuery.side_tree(s, ""),
		"GameQuery.dao_ways": func(): return GameQuery.dao_ways(s),
		"GameQuery.prep_choices": func(): return GameQuery.prep_choices(s),
		"GameQuery.next_points_line": func(): return GameQuery.next_points_line(s.gd, s.player),
		"GameQuery.dao_do_node": func():
			var nid: int = 0
			if s.player != null:
				var fr: Array = s.tree.frontier(s.player, s.gd)
				if not fr.is_empty():
					nid = int(fr[0])
			return GameQuery.dao_do_node(s, nid, []),
		"GameQuery.attitude_band": func(): return GameQuery.attitude_band(s.gd, 0),
		"GameQuery.combat_engine_rules": func(): return GameQuery.combat_engine_rules(s.gd),
		"GameQuery.default_combat_engine_rules": func(): return GameQuery.default_combat_engine_rules(),
		"GameQuery.art_icon": func(): return GameQuery.art_icon(""),
		"GameQuery.effect_of": func(): return GameQuery.effect_of(s.gd, "eff:Layered Earth"),
		"GameQuery.tech_icon": func(): return GameQuery.tech_icon({}),
		"GameQuery.item_icon": func(): return GameQuery.item_icon({}),
		"GameQuery.beast_portrait_path": func(): return GameQuery.beast_portrait_path({}),
		"GameQuery.format_talent_grade": func(): return GameQuery.format_talent_grade("B", "B", []),
		"GameQuery.traits_view": func(): return GameQuery.traits_view(s.gd, {}),
		"GameQuery.traits_data": func(): return GameQuery.traits_data(s),
		"GameQuery.talent_tier_map": func(): return GameQuery.talent_tier_map(s),
		"GameQuery.talent_tier_map_from_data": func(): return GameQuery.talent_tier_map_from_data(s.gd),
		"GameQuery.portrait_of": func(): return GameQuery.portrait_of(s, s.db.peek_record("people", npc)),
		"GameQuery.portrait_fields": func(): return GameQuery.portrait_fields(s.gd, s.db.peek_record("people", npc), {}),
		"GameSession.tribulation_preview": func(): return s.tribulation_preview(),
		"GameSession.succession_options": func(): return s.succession_options(),
		"GameQuery.tribulation_preview": func(): return GameQuery.tribulation_preview(s),
		"GameQuery.ascension_preview": func(): return GameQuery.ascension_preview(s),
		"GameQuery.tribulation_loadout_warnings": func(): return GameQuery.tribulation_loadout_warnings(s),
		"GameQuery.tribulation_result": func(): return GameQuery.tribulation_result(s),
		"GameQuery.codex_overview": func(): return GameQuery.codex_overview(s),
		"GameQuery.codex_book": func(): return GameQuery.codex_book(s, Codex.BOOK_RECIPES),
		"GameQuery.codex_view": func(): return GameQuery.codex_view(s),
		"GameQuery.achievements_view": func(): return GameQuery.achievements_view(s),
		"GameQuery.succession_view": func(): return GameQuery.succession_view(s),
		"GameQuery.recipes_view": func(): return GameQuery.recipes_view(s),
		"GameQuery.playthrough_meta": func(): return GameQuery.playthrough_meta(s),
		"GameQuery.refining_view": func(): return GameQuery.refining_view(s),
		"GameQuery.refining_preview": func(): return GameQuery.refining_preview(s, {}),
		"GameQuery.refining_autofill": func(): return GameQuery.refining_autofill(s, {}),
		"GameQuery.beasts": func(): return GameQuery.beasts(s),
		"GameQuery.beast_subject": func(): return GameQuery.beast_subject(s, ""),
		"GameQuery.companion_materials": func(): return GameQuery.companion_materials(s, "beast", ""),
		"GameQuery.talismans": func(): return GameQuery.talismans(s),
		"GameQuery.talisman_preview": func(): return GameQuery.talisman_preview(s, {}),
		"GameQuery.phu_bao_seal_preview": func(): return GameQuery.phu_bao_seal_preview(s, {}),
		"GameQuery.sealing_job": func(): return GameQuery.sealing_job(s),
		"GameQuery.talisman_material_hints": func(): return GameQuery.talisman_material_hints(s),
		"GameQuery.talisman_pouch": func(): return GameQuery.talisman_pouch(s),
		"GameQuery.province_great_projects": func(): return GameQuery.province_great_projects(s, prov_id),
		"GameQuery.great_project_access": func(): return GameQuery.great_project_access(s, here),
		"GameQuery.abode_great_project": func(): return GameQuery.abode_great_project(s),
		"GameQuery.map_great_projects": func(): return GameQuery.map_great_projects(s),
		"GameQuery.great_wonders_ledger": func(): return GameQuery.great_wonders_ledger(s),
		"GameQuery.resolve_wonder_identity": func(): return GameQuery.resolve_wonder_identity(s.gd, {"kind": "tu_linh_dai_tran"}),
		"GameQuery.last_event_resolve_meta": func(): return GameQuery.last_event_resolve_meta(s),
		"GameQuery.realm_count": func(): return GameQuery.realm_count(s),
		"GameQuery.person_last_event": func(): return GameQuery.person_last_event(s, npc),
		"GameQuery.combat_sustain_telemetry": func(): return GameQuery.combat_sustain_telemetry(s),
		"GameQuery.build_delta": func(): return GameQuery.build_delta(s, {}),
		"GameQuery.benchmark_vs_reference": func(): return GameQuery.benchmark_vs_reference(s, 1),
		"GameQuery.active_evergreen_cycles": func(): return GameQuery.active_evergreen_cycles(s),
		"GameQuery.preview_heir_estate": func(): return GameQuery.preview_heir_estate(s, npc),
		"GameQuery.modal_action_preflight": func(): return GameQuery.modal_action_preflight(s, "cultivate"),
		"GameQuery.diplo_war_lens": func(): return GameQuery.diplo_war_lens(s),
		"GameQuery.qi_danger_lens": func(): return GameQuery.qi_danger_lens(s),
		"GameQuery.discovery_clues_view": func(): return GameQuery.discovery_clues_view(s),
		"GameQuery.places_travel_comparison": func(): return GameQuery.places_travel_comparison(s, other),
		"GameQuery.retreat_wake_prefs": func(): return GameQuery.retreat_wake_prefs(s),
		"GameQuery.way_effect_not_run_map": func(): return GameQuery.way_effect_not_run_map(s),
		"GameQuery.preview_respec_subtree": func(): return GameQuery.preview_respec_subtree(s, 0),
		"GameQuery.is_pinnacle_ascension_ready": func(): return GameQuery.is_pinnacle_ascension_ready(s),
		"GameQuery.breakthrough_attempt_quote": func(): return GameQuery.breakthrough_attempt_quote(s),
		"GameQuery.watch_sample_spar": func(): return GameQuery.watch_sample_spar(s),
		"GameQuery.quote_dual_furnace_alchemy": func(): return GameQuery.quote_dual_furnace_alchemy(s, "tu_khi_dan"),
		"GameQuery.sect_hegemony_rankings": func(): return GameQuery.sect_hegemony_rankings(s),
		"GameQuery.tong_chu_steering_view": func(): return GameQuery.tong_chu_steering_view(s),
		"GameQuery.giang_ho_social_view": func(): return GameQuery.giang_ho_social_view(s, npc),
		"GameQuery.player_held_sets_for_rumor": func(): return GameQuery.player_held_sets_for_rumor(s),
		"GameQuery.beast_synergy_and_feed_view": func(): return GameQuery.beast_synergy_and_feed_view(s),
		"GameQuery.cave_abode_extras_view": func(): return GameQuery.cave_abode_extras_view(s),
		"GameQuery.shadow_desk_view": func(): return GameQuery.shadow_desk_view(s, here),
		"GameQuery.evergreen_tournament_view": func(): return GameQuery.evergreen_tournament_view(s),
		"GameQuery.biography": func(): return GameQuery.biography(s, npc),
		"GameQuery.world_headlines": func(): return GameQuery.world_headlines(s, {"limit": 10}),
		"GameQuery.localized_item_name": func(): return GameQuery.localized_item_name(s, {"name": "Test Blade"}),
		"GameQuery.world_ledgers": func(): return GameQuery.world_ledgers(s, "eras"),
		"GameQuery.world_ledgers wars": func(): return GameQuery.world_ledgers(s, "wars"),
		"GameQuery.world_ledgers dynasties": func(): return GameQuery.world_ledgers(s, "dynasties"),
		"GameQuery.world_ledgers artifacts": func(): return GameQuery.world_ledgers(s, "artifacts"),
		"GameQuery.world_ledgers ledger": func(): return GameQuery.world_ledgers(s, {"tab": "ledger"}),
		"GameQuery.find_characters": func(): return GameQuery.find_characters(s, {"preset": "top_titans"}, {}, 0),
		"GameQuery.map_lens_data": func(): return GameQuery.map_lens_data(s, "sect_realms"),
		"GameQuery.character_biography_v2": func(): return GameQuery.character_biography_v2(s, npc),
		"GameQuery.historical_borders": func(): return GameQuery.historical_borders(s, 1200, 0),
		"GameQuery.ones_to_watch": func(): return GameQuery.ones_to_watch(s, 12),
		"GameQuery.possession_compare": func(): return GameQuery.possession_compare(s, npc_human_a),
		"GameQuery.preview_duel_odds": func(): return GameQuery.preview_duel_odds(s, npc_human_a, npc_human_b),
		"GameQuery.preview_tribulation_odds": func(): return GameQuery.preview_tribulation_odds(s, npc_human_a),
		"GameQuery.god_mode_preview": func(): return GameQuery.god_mode_preview(s, "shift_land_qi", {"place_id": here, "qi_mult_divine": 2.0}),
		"GameQuery.god_mode_picker_candidates": func(): return GameQuery.god_mode_picker_candidates(s, "npc", "", 20),
		"GameQuery.intervention_log": func(): return GameQuery.intervention_log(s, {"page": 0, "page_size": 20}),
		"GameQuery.active_travelers": func(): return GameQuery.active_travelers(s, "elites"),
		"GameQuery.can_see_npc_agency": func(): return GameQuery.can_see_npc_agency(s, s.db.peek_record("people", npc)),
		"GameQuery.incoming_travelers": func(): return GameQuery.incoming_travelers(s, here),
		"GameQuery.incoming_travelers_by_places": func(): return GameQuery.incoming_travelers_by_places(s, [here, other]),
		"GameQuery.active_arcs": func(): return GameQuery.active_arcs(s, {}),
		"GameQuery.economy_trade_lens": func(): return GameQuery.economy_trade_lens(s),
		"GameQuery.observer_world_pulse": func(): return GameQuery.observer_world_pulse(s),
		"GameQuery.realm_power_lens": func(): return GameQuery.realm_power_lens(s),
		"GameQuery.sect_influence_lens": func(): return GameQuery.sect_influence_lens(s),
		"GameQuery.world_happenings_lens": func(): return GameQuery.world_happenings_lens(s, 4),
	}


func test_all_public_game_query_methods_are_covered_by_purity_suite() -> void:
	var reads: Dictionary = _build_reads(_ro_session)
	var covered: Dictionary = {}
	for raw_k in reads.keys():
		var k: String = str(raw_k)
		if k.begins_with("GameQuery."):
			var rest: String = k.substr(10)
			var mname: String = rest.split(" ", false, 1)[0]
			covered[mname] = true
	var gq_script: Script = load("res://src/gameplay/session/game_query.gd")
	var methods: Array = gq_script.get_script_method_list()
	assert_true(methods.size() > 50, "GameQuery.get_script_method_list() exposes public static methods")
	var missing: Array[String] = []
	for raw_m in methods:
		if not (raw_m is Dictionary):
			continue
		var mname: String = str((raw_m as Dictionary).get("name", ""))
		if mname == "" or mname.begins_with("_") or mname.begins_with("@"):
			continue
		if _NON_QUERY_GAME_QUERY_ALLOWLIST.has(mname):
			continue
		if not covered.has(mname):
			missing.append(mname)
	missing.sort()
	assert_eq(missing, [], "every public GameQuery static func must appear in _build_reads() (ADR-0006)")


func test_cached_game_query_reads_resist_deep_copy_mutation_probes() -> void:
	var s := _ro_session
	var before: String = _state(s)
	var rng_before: int = s.rng.state

	# 1. GameQuery.beasts (cached in s._read_cache["beasts"])
	var b1: Dictionary = GameQuery.beasts(s)
	var orig_pen_state: String = str(Dictionary(b1.get("pen", {})).get("state", ""))
	var orig_mount_pct: int = int(Dictionary(b1.get("mount", {})).get("bonus_pct", 0))
	var orig_beasts_n: int = Array(b1.get("beasts", [])).size()
	(b1["pen"] as Dictionary)["state"] = "__CORRUPT__"
	(b1["mount"] as Dictionary)["bonus_pct"] = -999
	(b1["beasts"] as Array).append({"id": "__ghost_beast__"})
	var b2: Dictionary = GameQuery.beasts(s)
	assert_eq(str(Dictionary(b2.get("pen", {})).get("state", "")), orig_pen_state, "beasts cached pen dict is deep-copied")
	assert_eq(int(Dictionary(b2.get("mount", {})).get("bonus_pct", 0)), orig_mount_pct, "beasts cached mount dict is deep-copied")
	assert_eq(Array(b2.get("beasts", [])).size(), orig_beasts_n, "beasts cached array is deep-copied")

	# 2. GameQuery.refining_view (cached in s._read_cache["refining_view"])
	var r1: Dictionary = GameQuery.refining_view(s)
	var orig_bases_n: int = Array(r1.get("bases", [])).size()
	var orig_base0_id: String = str((Array(r1.get("bases", []))[0] as Dictionary).get("id", "")) if orig_bases_n > 0 else ""
	var orig_natal_seasons: int = int(Dictionary(r1.get("natal", {})).get("natal_seasons", 0))
	(r1["natal"] as Dictionary)["natal_seasons"] = -777
	if orig_bases_n > 0:
		(Array(r1["bases"])[0] as Dictionary)["id"] = "__CORRUPT__"
	(r1["bases"] as Array).clear()
	var r2: Dictionary = GameQuery.refining_view(s)
	assert_eq(int(Dictionary(r2.get("natal", {})).get("natal_seasons", 0)), orig_natal_seasons, "refining_view cached natal dict is deep-copied")
	assert_eq(Array(r2.get("bases", [])).size(), orig_bases_n, "refining_view cached bases array is deep-copied")
	if orig_bases_n > 0:
		assert_eq(str((Array(r2.get("bases", []))[0] as Dictionary).get("id", "")), orig_base0_id, "refining_view cached base element is deep-copied")

	# 3. GameQuery.talisman_pouch (cached in s._read_cache["talisman_pouch"])
	var tp1: Dictionary = GameQuery.talisman_pouch(s)
	var orig_slot_cap: int = int(tp1.get("slot_cap", 0))
	var orig_slotted_n: int = Array(tp1.get("slotted_combat", [])).size()
	var orig_bt_ov: Variant = Dictionary(tp1.get("utility_toggles", {})).get("breakthrough_override", null)
	tp1["slot_cap"] = -999
	(tp1["slotted_combat"] as Array).append({"template": "__ghost__"})
	(tp1["utility_toggles"] as Dictionary)["breakthrough_override"] = "__CORRUPT__"
	var tp2: Dictionary = GameQuery.talisman_pouch(s)
	assert_eq(int(tp2.get("slot_cap", 0)), orig_slot_cap, "talisman_pouch cached slot_cap is isolated")
	assert_eq(Array(tp2.get("slotted_combat", [])).size(), orig_slotted_n, "talisman_pouch cached slotted_combat is deep-copied")
	assert_eq(Dictionary(tp2.get("utility_toggles", {})).get("breakthrough_override", null), orig_bt_ov, "talisman_pouch cached utility_toggles is deep-copied")

	# 4. GameQuery.economy_view (uses cached world specialties & deep-copied view)
	var ev1: Dictionary = GameQuery.economy_view(s)
	var orig_total_goods: int = int(Dictionary(ev1.get("summary", {})).get("total_goods", 0))
	var orig_goods_n: int = Array(ev1.get("goods", [])).size()
	var orig_good0_id: String = str((Array(ev1.get("goods", []))[0] as Dictionary).get("id", "")) if orig_goods_n > 0 else ""
	(ev1["summary"] as Dictionary)["total_goods"] = -999
	if orig_goods_n > 0:
		(Array(ev1["goods"])[0] as Dictionary)["id"] = "__CORRUPT__"
	(ev1["goods"] as Array).clear()
	(ev1["classes"] as Array).clear()
	var ev2: Dictionary = GameQuery.economy_view(s)
	assert_eq(int(Dictionary(ev2.get("summary", {})).get("total_goods", 0)), orig_total_goods, "economy_view summary is isolated")
	assert_eq(Array(ev2.get("goods", [])).size(), orig_goods_n, "economy_view goods array is deep-copied")
	if orig_goods_n > 0:
		assert_eq(str((Array(ev2.get("goods", []))[0] as Dictionary).get("id", "")), orig_good0_id, "economy_view goods element is deep-copied")

	assert_eq(_state(s), before, "deep-copy mutation probes left WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "deep-copy mutation probes drew 0 RNG")


func test_every_read_method_and_guidance_read_leaves_the_world_unchanged() -> void:
	var s := _ro_session
	var reads := _build_reads(s)
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	for name in reads:
		(reads[name] as Callable).call()
		assert_eq(s.rng.state, rng_before, "%s drew from session.rng" % name)
	var after: String = _state(s)
	if after != before:
		var s_diag := _session()
		var diag_reads := _build_reads(s_diag)
		var d_before: String = _state(s_diag)
		var identified: bool = false
		for name in diag_reads:
			(diag_reads[name] as Callable).call()
			var d_after: String = _state(s_diag)
			if d_after != d_before:
				assert_eq(d_after, d_before, "%s changed the world" % name)
				identified = true
				d_before = d_after
		if not identified:
			assert_eq(after, before, "combined read methods changed the world")
		s_diag.shutdown()
	else:
		assert_eq(after, before, "all %d read methods left the world unchanged" % reads.size())


func test_a_build_changing_action_refreshes_the_rating_and_opening_the_number_runs_no_panel_ac_pr_39() -> void:
	var s := _session()
	s.player.level += 1   # the build changed (as cultivating does) ...
	var starts: Array = s.tree_starts().filter(func(x): return bool(x.current))
	assert_true(not starts.is_empty(), "precondition: the player has a Đạo Đồ start")
	assert_true(bool(s.tree_choose_start(str(starts[0].key)).ok), "... then an action that can change the build runs")
	var rec: Dictionary = s.db.get_record(RatingService.TABLE, s.player.id)
	assert_eq(str(rec.state), RatingService.RATED, "the action ran the player's panel for the new build")
	assert_eq(str(rec.get("sig", "")), s.ratings.build_sig(s.db.get_record("people", s.player.id)), "rated for the build it has now")
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	s.player_power()
	s.player_power()
	assert_eq(_state(s), before, "opening the power number twice runs no panel")
	assert_eq(s.rng.state, rng_before, "opening the power number drew from session.rng")
	s.shutdown()


func test_run_hands_back_the_events_of_the_action() -> void:
	var s := _session()
	var r: Dictionary = s.run(func():
		s._end_life("a test")
		return {"ok": true, "lines": []})
	var kinds: Array = Array(r.events).map(func(e): return str(e.kind))
	assert_true(kinds.has("life_ended"), "the end of the life is in the result")
	assert_eq(str((r.events[kinds.find("life_ended")] as Dictionary).summary.cause), "a test")
	var r2: Dictionary = s.run(func(): return null)
	assert_true(not bool(r2.ok) and Array(r2.events).is_empty(), "a non-Dictionary result is a failed action, and events do not carry over")
	s.shutdown()


func test_game_query_returns_deep_copies_so_changing_one_leaves_the_world_alone() -> void:
	var s := _session()
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	var h: Dictionary = GameQuery.here(s)
	assert_true(h.has("qi") and not (h.qi as Dictionary).is_empty(), "precondition: the place has a qi table")
	(h.qi as Dictionary)[(h.qi as Dictionary).keys()[0]] = -999   # a nested value
	h["name"] = "changed"
	for p in GameQuery.known_places(s):
		(p as Dictionary)["name"] = "changed"
	var ev: Dictionary = GameQuery.pending_event(s)
	ev["title"] = "changed"
	s.achievement_store.load_notice = "persist_notice"
	var av: Dictionary = GameQuery.achievements_view(s)
	av["notice"] = "changed"
	if not Array(av.get("categories", [])).is_empty():
		var cat0: Dictionary = av.categories[0]
		if not Array(cat0.get("entries", [])).is_empty():
			(cat0.entries[0] as Dictionary)["name"] = "changed"
	(av.hoa_than_root_tiers as Array).append(99)
	assert_eq(s.achievement_store.load_notice, "persist_notice", "achievements_view must peek load_notice without draining")
	assert_eq(Array(s.achievement_store.meta.get("hoa_than_root_tiers", [])), [], "mutating achievements_view did not touch store meta")
	assert_eq(_state(s), before, "a copy reached the world")
	assert_eq(s.rng.state, rng_before, "deep-copy queries drew from session.rng")
	assert_true(str(GameQuery.here(s).name) != "changed", "the place's name is untouched")
	s.shutdown()


func test_an_effect_record_id_resolves_to_its_effect_name_and_rule() -> void:
	var gd := _gd_on()
	var lib: Dictionary = gd.file("combat_effects").get("effects", {})
	assert_true(lib.has("Layered Earth"), "precondition: the Effect is in combat_effects.json")
	var e: Dictionary = GameQuery.effect_of(gd, "eff:Layered Earth block")
	assert_eq(e.name, "Layered Earth", "a suffixed record id belongs to the longest Effect name it starts with")
	assert_eq(e.rule, str(lib["Layered Earth"].rule), "and carries that Effect's rule for the tooltip")
	assert_eq(GameQuery.effect_of(gd, "eff:Not An Effect").name, "Not An Effect", "an unknown id comes back as its own name")
	assert_eq(GameQuery.effect_of(gd, "eff:Not An Effect").rule, "", "with no rule")


func test_the_practice_fight_carries_each_side_s_sheet_for_the_portrait() -> void:
	var s := _ro_session
	var npc: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npc = str(p.id)
			break
	var f: Dictionary = GameQuery.practice_fight(s, npc)
	assert_true(bool(f.get("ok", false)), "the practice fight runs")
	for side in ["a", "b"]:
		var sh: Dictionary = f[side].get("sheet", {})
		for key in ["ward_pts", "ward_layer", "drain", "resist", "soul_res", "divine_sense", "crit_mult", "power"]:
			assert_true(sh.has(key), "side %s's sheet has %s" % [side, key])
		assert_true(f[side].has("effect_info"), "side %s names its Effects" % side)


func test_a_place_carries_its_catalogue_look_and_lore() -> void:
	var s := _ro_session
	var here: String = str(s.player.location_id)
	var lore: Dictionary = GameQuery.place_lore(s, here)
	assert_true(str(lore.get("look", "")) != "" and str(lore.get("lore", "")) != "", "the player's place has a look and lore")
	var rec: Dictionary = s.db.get_record("places", here)
	var cat: Dictionary = s.gd.file("world_place_lore").places
	assert_eq(str(lore.get("name", "")), str(cat[str(int(rec.continent_id))].name), "keyed by the continent place id")
	assert_eq(GameQuery.place_lore(s, "no_such_place"), {}, "an unknown place has none")


func test_the_character_read_carries_every_section_of_the_sheet() -> void:
	# design/ux/character-sheet.md Acceptance Criteria: one read returns every field the window shows, Breakdowns included.
	var s := _ro_session
	var v: Dictionary = GameQuery.character(s)
	for key in ["name", "realm_label", "age", "lifespan", "power", "cultivation", "roots", "talents", "vitals", "combat", "slots",
			"known", "gear", "crafts", "dao_do", "fate", "breakdowns"]:
		assert_true(v.has(key), "the character read has %s" % key)
	assert_eq(Array(v.roots.elements).size(), 5, "all five elements, owned or not")
	assert_eq(Array(v.talents).size(), s.gd.thien_phu_defs().size(), "every talent")
	for key in ["rate", "lifespan", "health", "linh_luc", "than_thuc", "dan_doc", "backlash"]:
		assert_true(Array(v.breakdowns.get(key, {}).get("lines", [])).size() > 0, "a %s Breakdown with lines" % key)
	assert_eq(str(v.slots[0].slot), "main", "the main slot first")
	assert_eq((v.cultivation.bottleneck as Dictionary).is_empty(), not CultivationRules.at_great_perfection(s.player, s.gd),
		"the bottleneck block exactly at great perfection")


func test_the_character_read_shows_the_bottleneck_block_at_great_perfection() -> void:
	var s := _session()
	s.player.level = int(Ladder.band(s.gd, s.player.realm_index)[1])   # the realm's last level: great perfection
	s.player.stage = Ladder.stage_of_level(s.gd, s.player.level)
	s.player.tu_vi = Ladder.bar_cost(s.gd, s.player.realm_index)
	assert_true(CultivationRules.at_bottleneck(s.player, s.gd), "precondition: at the bottleneck")
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	var v: Dictionary = GameQuery.character(s)
	var bn: Dictionary = v.cultivation.bottleneck
	assert_false(bn.is_empty(), "the block is there at great perfection")
	assert_true(bool(bn.full) and bn.has("chance") and bn.has("backlash"), "a full bar, the chance and the risk")
	assert_eq(_state(s), before, "the read changed nothing")
	assert_eq(s.rng.state, rng_before, "bottleneck read drew from session.rng")
	s.shutdown()


func test_the_inventory_read_lists_owned_items_with_their_verbs() -> void:
	var s := _ro_session
	var v: Dictionary = GameQuery.inventory(s)
	var owned: int = 0
	for it in s.db.items_of(s.player.id):
		if not (str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0):
			owned += 1
	assert_eq(Array(v.items).size(), owned, "every owned item except planted herbs")
	for row in v.items:
		assert_true(int(row.rarity) >= 1 and str(row.text) != "", "%s has a rarity and its text" % str(row.id))
		if str(row.kind) == "artifact":
			assert_true(Array(row.verbs).size() > 0, "a pháp bảo has a verb")
	assert_true(int(v.gear.base_total) >= 5, "the base slots counted")


func test_the_relationships_read_matches_the_tie_store() -> void:
	var s := _ro_session
	var v: Dictionary = GameQuery.relationships(s)
	var pid: String = s.player.id
	assert_eq(int(v.cap), Ties.cap(s.gd, s.db, pid), "the cap")
	assert_eq(int(v.soft_limit), Ties.soft_limit(s.gd, s.db, pid), "the soft limit")
	assert_eq(Array(v.ties).size(), s.db.ties_of(pid).size(), "one row per tie record")
	for t in v.ties:
		assert_true(Array(t.kinds).size() > 0, "a tie row has a kind")


func test_the_rankings_read_orders_by_rating_lists_the_player_and_agrees_with_the_box() -> void:
	var s := _ro_session
	var v: Dictionary = GameQuery.rankings(s, s.player.realm_index)
	assert_true(bool(v.on), "ratings are on in this suite")
	assert_true(int(v.player_rank) > 0, "the player is listed")
	var rows: Array = v.rows
	for i in range(1, rows.size()):
		var a: Dictionary = rows[i - 1]
		var b: Dictionary = rows[i]
		if (a.state == RatingService.PROVISIONAL) == (b.state == RatingService.PROVISIONAL):
			assert_true(float(a.rating) >= float(b.rating), "rule 9 order at %d" % i)
	var me: Dictionary = rows[int(v.player_rank) - 1]
	assert_eq(int(me.power), int(GameQuery.resources(s).power), "the window and the rating box show one number")
	var top: Dictionary = GameQuery.rankings(s, "top")
	var top_realms: Array = RatingService.top_realms(s.gd)
	var active_loc: Loc = HudReadouts.active_loc()
	for r in top.rows:
		var ri: int = int(r.realm_index)
		var base_realm: String = str(s.gd.realm(ri).get("name", ""))
		assert_true(
			top_realms.has(ri) and ["Nguyên Anh", "Hóa Thần"].has(base_realm),
			"the top list is Nguyên Anh and Hóa Thần only"
		)
		assert_eq(
			str(r.realm),
			Loc.en_realm(base_realm, active_loc),
			"top row realm label matches active locale"
		)


func test_the_rankings_change_column_counts_places_since_the_snapshot() -> void:
	var s := _session()
	var realm: int = s.player.realm_index
	var v0: Dictionary = GameQuery.rankings(s, realm)
	assert_true(Array(v0.rows).all(func(r): return int(r.move) == 0 and not bool(r.new)), "no change before any season's results")
	s.ratings.snapshot_prev()   # what RatingService.apply_batch does before a season's results land
	# a stored record from the lower half climbs past everyone
	var climber: Dictionary = {}
	for r in Array(v0.rows).slice(int(v0.rows.size() / 2)):
		if not s.db.get_record(RatingService.TABLE, str(r.id)).is_empty() and not bool(r.you):
			climber = r
			break
	assert_false(climber.is_empty(), "a rated record to move")
	var rec: Dictionary = s.db.get_record(RatingService.TABLE, str(climber.id))
	rec["offset"] = float(rec.offset) + 100000.0
	var v1: Dictionary = GameQuery.rankings(s, realm)
	var now: Dictionary = Array(v1.rows).filter(func(r): return str(r.id) == str(climber.id))[0]
	assert_eq(int(now.rank), 1, "it leads now")
	assert_eq(int(now.move), int(climber.rank) - 1, "it climbed from its old place")
	assert_true(Array(v1.rows).filter(func(r): return int(r.move) < 0).size() > 0, "someone it passed fell")
	s.shutdown()


func test_the_abode_read_shows_the_starting_home() -> void:
	var s := _ro_session
	var v: Dictionary = GameQuery.abode(s)
	assert_true(bool(v.has_home), "a starting home (a free grade-1 room)")
	assert_eq(int(v.grade), 1)
	assert_true(int(v.slots) >= 1 and int(v.used) <= int(v.slots))
	assert_true(Array(v.catalogue).size() > 0, "home works to build")


func test_the_dao_do_node_route_is_the_tree_s_route() -> void:
	var s := _ro_session
	var fr: Array = s.tree.frontier(s.player, s.gd)
	assert_true(not fr.is_empty(), "a frontier")
	var far: int = -1
	for nb in s.tree.neighbors(int(fr[0])):
		if not s.player.tree_nodes.has(nb) and not fr.has(nb):
			far = int(nb)
	if far < 0:
		far = int(fr[0])
	var v: Dictionary = GameQuery.dao_do_node(s, far, [])
	assert_eq(Array(v.route), s.tree.path_to(s.player, s.gd, far), "the route is DaoDoTree.path_to's")
	var planned: Dictionary = GameQuery.dao_do_node(s, far, [int(fr[0])])
	assert_true(Array(planned.route).size() <= Array(v.route).size(), "a plan shortens the route from its end")
	assert_eq(int(GameQuery.dao_do(s).points), s.player.tree_points)


func test_a_sheet_about_someone_no_longer_in_the_world_says_gone() -> void:
	var s := _ro_session
	var v: Dictionary = GameQuery.character(s, "p_nobody")
	assert_true(bool(v.get("gone", false)), "a stale history entry reads as gone, not as an error")


func test_a_new_character_knows_and_sets_the_starter_formation_and_can_change_it() -> void:
	var s := _session()
	var starter: String = str(Diagrams.cfg(s.gd).starter)
	assert_eq(s.player.known_diagrams.map(func(k): return str(k.id)), [starter], "the starter is known")
	assert_eq(str(s.player.diagram.get("id", "")), starter, "and set")
	var v: Dictionary = GameQuery.formations(s)
	assert_eq(str(v.set), starter)
	assert_eq(Array(v.known).size(), 2, "the Plain Row and the starter")
	assert_true(int(v.current.open_nodes) == 2, "the Long Serpent Line opens with two nodes")
	var placed: Array = Array(v.current.nodes).filter(func(n): return str(n.art) != "")
	assert_true(placed.size() >= 1, "arts are placed by fit")
	# move an art to the other open node
	var art: String = str(placed[0].art)
	var other: int = 2 if int(placed[0].n) == 1 else 1
	assert_true(bool(s.place_diagram_art(other, art).ok))
	assert_eq(str(Array(s.player.diagram.placement)[other - 1]), art, "the art moved")
	assert_false(bool(s.place_diagram_art(3, art).ok), "node 3 opens at level 2")
	assert_true(bool(s.set_diagram_lay(false).ok))
	assert_false(bool(s.player.diagram.lay))
	assert_true(bool(s.set_diagram("").ok), "back to the Plain Row")
	assert_true(s.player.diagram.is_empty())
	assert_false(bool(s.set_diagram("bat_quai").ok), "an unknown formation is refused")
	s.shutdown()


func test_the_practice_fight_record_carries_the_player_s_formation() -> void:
	var s := _session()
	var people: Array = GameQuery.people_at(s, s.player.location_id)
	if people.is_empty():
		for p in s.db.living():
			if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
				p["location_id"] = s.player.location_id
				s.db.put("people", p)
				break
		people = GameQuery.people_at(s, s.player.location_id)
	assert_false(people.is_empty(), "precondition: at least one NPC at player's location for practice fight")
	var f: Dictionary = GameQuery.practice_fight(s, str(people[0].id))
	assert_true(bool(f.ok))
	assert_eq(str(f.a.diagram.id), str(Diagrams.cfg(s.gd).starter), "the player's side draws its formation")
	var b_diag: Dictionary = Dictionary(f.b.diagram)
	assert_true(b_diag.is_empty() or not Diagrams.record_of(s.gd, str(b_diag.get("id", ""))).is_empty(),
		"NPC side either keeps the default line or uses a valid catalogue formation")
	assert_true(Array(f.a.diagram_lines).any(func(l): return str(l).begins_with("node ")), "the starter's art sits where a node rule applies: %s" % str(f.a.diagram_lines))
	assert_eq(float(f.a.diagram.share), 1.0, "laid in a foreseen fight (the starter's fuel is affordable)")
	s.shutdown()


func test_raising_a_formation_needs_home_the_skill_and_the_stones() -> void:
	var s := _session()
	var sid: String = str(Diagrams.cfg(s.gd).starter)
	var chk: Dictionary = s.diagram_raise_check(sid)
	assert_eq(int(chk.target), 2)
	assert_eq(int(chk.cost), Diagrams.raise_cost(s.gd, 0, 2), "F3's raise cost")
	assert_false(bool(s.raise_diagram("bat_quai").ok), "an unknown formation cannot be raised")
	if not bool(chk.ok):
		assert_false(bool(s.raise_diagram(sid).ok), "refused for the reason the check gives: %s" % chk.reason)
	s.shutdown()



func test_a_sect_teaches_its_formations_by_rank_for_contribution() -> void:
	var s := _session()
	assert_false(bool(s.sect_teach_check("tam_tai").ok), "a loose cultivator has no sect to teach them")
	var sect: Dictionary = {}
	for r in s.db.all("sects"):
		if str(r.get("key", "")) == "thien_xu":
			sect = r
	assert_false(sect.is_empty(), "the formation sect is in the world")
	s.player.sect_id = str(sect.id)
	s.player.sect_rank = "ngoai_mon"
	s.sect_members.record(str(sect.id), s.player.id)["contribution"] = 100
	var v: Dictionary = GameQuery.sect(s, "")
	assert_true(Array(v.teaching).size() >= 5, "the sect window lists what it teaches")
	assert_true(bool(s.learn_sect_diagram("tam_tai").ok), "grade 0 at outer disciple")
	assert_true(s.player.known_diagrams.any(func(k): return str(k.id) == "tam_tai"))
	assert_eq(s.sect_members.contribution(str(sect.id), s.player.id), 100 - Diagrams.learn_cost(s.gd, 0), "the contribution is spent")
	var inner: Dictionary = s.sect_teach_check("tu_mon")
	assert_false(bool(inner.ok), "a grade 1 formation needs an inner disciple")
	assert_true(str(inner.reason).contains("inner") or str(inner.reason).contains("Nội") or str(inner.reason).to_lower().contains("taught to"), str(inner.reason))
	s.shutdown()


func test_a_formation_manual_teaches_its_formation_when_read() -> void:
	var s := _session()
	var m: Dictionary = s.items.diagram_manual("luong_nghi")
	m["owner_id"] = s.player.id
	var mid: String = s.db.add("items", m)
	assert_eq(ItemRarity.of(s.gd, s.db.get_record("items", mid)), 1, "a grade 0 manual is rarity 1")
	assert_true(bool(s.learn(mid).ok))
	assert_true(s.player.known_diagrams.any(func(k): return str(k.id) == "luong_nghi"))
	assert_false(bool(s.learn(mid).ok), "read twice: already known")
	var rng := RandomNumberGenerator.new()
	var special: Array = Diagrams.teaching(s.gd).special
	for i in 200:
		rng.seed = i
		var pick: String = Diagrams.manual_pick(s.gd, rng, 0)
		assert_false(special.has(pick), "the special five never drop")
		assert_true(int(Diagrams.record_of(s.gd, pick).realm_min) <= 1, "a Luyện Khí finder finds formations up to one realm ahead")
	s.shutdown()


func test_event_and_quest_queries_are_read_only_deep_copies_and_hide_secret_chronicles() -> void:
	var s := _session()
	# Add one hidden chronicle and one uncovered chronicle to verify AC-WG-56 filtering.
	s.db.log_event(s.year, s.season, "hidden", "Bí mật tuyệt đối", [s.player.id], [s.player.location_id], [], {
		"id": "chr_secret_read_test",
		"secret": true,
		"tier": "hidden",
	})
	s.db.log_event(s.year, s.season, "tale", "Sử ký đã giải mã", [s.player.id], [s.player.location_id], [], {
		"id": "chr_known_read_test",
		"secret": false,
		"uncovered": true,
		"tier": "annal",
	})
	# Set a synthetic pending event to verify enriched pending_event read purity.
	s.pending_event = {
		"id": "ev_read_test",
		"title": "Thử nghiệm đọc",
		"text": "Một tình huống thử nghiệm.",
		"place_id": s.player.location_id,
		"npc_id": "",
		"choices": [
			{
				"label": "Quan sát",
				"check": {"type": "stat", "stat": "than_thuc", "difficulty": 40.0},
				"always": [],
				"success": {"text": "Ổn.", "effects": [{"type": "tu_vi", "amount": 5.0}]},
				"failure": {"text": "Hụt.", "effects": []},
			},
		],
	}
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	var pev: Dictionary = GameQuery.pending_event(s)
	var stories: Array = GameQuery.event_stories(s)
	var news: Dictionary = GameQuery.event_news(s, 50)
	var journal: Dictionary = GameQuery.quests_journal(s)
	var outliner: Dictionary = GameQuery.outliner(s, [])
	assert_eq(_state(s), before, "all Wave 3 GameQuery reads leave to_dict() byte-identical")
	assert_eq(s.rng.state, rng_before, "all Wave 3 GameQuery reads leave rng.state unchanged")
	assert_eq(str(pev.get("title", "")), "Thử nghiệm đọc")
	assert_eq(Array(pev.get("choices", [])).size(), 1)
	assert_true(Dictionary(Array(pev.choices)[0]).has("check_breakdown"), "enriched choice preview includes check_breakdown")
	assert_true(stories is Array)
	assert_true(journal.has("active_cap") and journal.has("gain_cap_w") and journal.has("stories"))
	assert_true(outliner.has("quests") and outliner.has("stories"))
	# Verify hidden chronicle never leaks into event_news.
	for row in Array(news.get("news", [])) + Array(news.get("annals_uncovered", [])):
		assert_true(str(Dictionary(row.get("data", {})).get("id", "")) != "chr_secret_read_test", "hidden chronicle excluded (AC-WG-56)")
	assert_true(Array(news.get("annals_uncovered", [])).any(func(r): return str(Dictionary(r.get("data", {})).get("id", "")) == "chr_known_read_test"), "uncovered chronicle appears in annals_uncovered")
	# Mutating returned copies must not mutate session state.
	pev["title"] = "MUTATED"
	assert_eq(str(s.pending_event.get("title", "")), "Thử nghiệm đọc", "pending_event returns a deep copy")
	s.shutdown()


func test_stale_player_power_and_resources_show_question_mark_without_mutation() -> void:
	var s := _session()
	var rec: Dictionary = s.db.get_record(RatingService.TABLE, s.player.id)
	assert_false(rec.is_empty(), "precondition: player has rating record")
	rec["state"] = RatingService.RATED
	rec["sig"] = "stale_sig_for_test"
	var before: String = _state(s)
	var rng_before: int = s.rng.state

	var pw: Dictionary = s.player_power()
	var res: Dictionary = GameQuery.resources(s)
	assert_true(bool(pw.get("stale", false)), "player_power flags stale=true")
	assert_true(str(pw.get("text", "")).ends_with("?"), "player_power appends '?' on STALE")
	assert_true(bool(res.get("stale", false)), "GameQuery.resources flags stale=true")
	assert_true(str(res.get("power_text", "")).ends_with("?"), "GameQuery.resources exposes '?' text on STALE")
	assert_eq(_state(s), before, "reading STALE power leaves WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "reading STALE power leaves session.rng unchanged")
	s.shutdown()


func test_provinces_and_dao_ways_are_pure_deep_copies() -> void:
	var s := _ro_session
	var before: String = _state(s)
	var rng_before: int = s.rng.state

	var provs: Array = GameQuery.provinces(s)
	assert_true(provs.size() > 0, "provinces returns records")
	(provs[0] as Dictionary)["name"] = "MUTATED_PROV"
	((provs[0] as Dictionary)["stats"] as Dictionary)["population"] = -12345
	var provs2: Array = GameQuery.provinces(s)
	assert_true(str((provs2[0] as Dictionary).get("name", "")) != "MUTATED_PROV")
	assert_true(int(((provs2[0] as Dictionary)["stats"] as Dictionary).get("population", 0)) != -12345)

	var dw: Dictionary = GameQuery.dao_ways(s)
	if dw.has("ways") and dw["ways"] is Array and not (dw["ways"] as Array).is_empty():
		((dw["ways"] as Array)[0] as Dictionary)["name"] = "MUTATED_WAY"
		var dw2: Dictionary = GameQuery.dao_ways(s)
		assert_true(str(((dw2["ways"] as Array)[0] as Dictionary).get("name", "")) != "MUTATED_WAY")

	assert_eq(_state(s), before, "provinces() and dao_ways() leave WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "provinces() and dao_ways() leave session.rng unchanged")


func test_combat_engine_rules_and_default_combat_engine_rules_are_pure_deep_copies() -> void:
	var gd := _gd_on()
	var ce_rules: Dictionary = GameQuery.combat_engine_rules(gd)
	var def_rules: Dictionary = GameQuery.default_combat_engine_rules()
	for rules in [ce_rules, def_rules]:
		for key in ["K", "BUFF", "DEBUFF", "STATUS", "TICK_TYPE"]:
			assert_true(rules.has(key) and rules[key] is Dictionary, "combat engine rules expose %s" % key)
	assert_true(GameQuery.combat_engine_rules(null).is_empty(), "null GameData returns empty rules")

	# Deep-copy isolation: mutating returned dictionary does not affect GameData or subsequent calls.
	var k_dict: Dictionary = ce_rules["K"] as Dictionary
	k_dict["__mutated_probe__"] = 999
	var ce_again: Dictionary = GameQuery.combat_engine_rules(gd)
	assert_false((ce_again["K"] as Dictionary).has("__mutated_probe__"), "combat_engine_rules returns a deep copy")


func test_practice_fight_foe_side_skip_consumables_isolation_and_read_purity() -> void:
	var s := _session()
	var npc: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npc = str(p.id)
			break
	assert_true(npc != "", "world has a living human NPC")

	# Find a slotted_combat talisman template in catalogue.
	var combat_tpl: String = ""
	for tdef in Array(s.gd.file(Talismans.CONFIG_FILE).get("talismans", [])):
		if tdef is Dictionary and str((tdef as Dictionary).get("category", "")) == "slotted_combat":
			combat_tpl = str((tdef as Dictionary).get("id", ""))
			break
	assert_true(combat_tpl != "", "catalogue has a slotted_combat talisman")

	# Give both player and foe a slotted combat talisman and a slotted Phù Bảo.
	var p_tal := s.items.talisman(combat_tpl, 2)
	p_tal["owner_id"] = s.player.id
	p_tal["tier"] = 1
	s.db.add("items", p_tal)
	s.player.slotted_talismans = [{"template": combat_tpl, "tier": 1, "guard_spec": [], "free_slot": false}]
	var p_pb_id: String = s.db.add("items", {
		"kind": "talisman", "template": "phu_bao_test_p", "name": "Player Phù Bảo",
		"owner_id": s.player.id, "is_phu_bao": true, "tier": 2, "charges": 2, "max_charges": 2,
		"sealed_art_id": "sword_slash", "sealed_element": "kim", "blind_auto_arm": true, "qty": 1,
	})
	s.player.slotted_phu_bao = {"item_id": p_pb_id, "guard_spec": [], "blind_auto_arm": true, "free_slot": false}
	s.sync_player()

	var f_tal := s.items.talisman(combat_tpl, 2)
	f_tal["owner_id"] = npc
	f_tal["tier"] = 1
	s.db.add("items", f_tal)
	var f_pb_id: String = s.db.add("items", {
		"kind": "talisman", "template": "phu_bao_test_f", "name": "Foe Phù Bảo",
		"owner_id": npc, "is_phu_bao": true, "tier": 2, "charges": 2, "max_charges": 2,
		"sealed_art_id": "sword_slash", "sealed_element": "kim", "blind_auto_arm": true, "qty": 1,
	})
	var npc_rec: Dictionary = s.db.get_record("people", npc)
	npc_rec["slotted_talismans"] = [{"template": combat_tpl, "tier": 1, "guard_spec": [], "free_slot": false}]
	npc_rec["slotted_phu_bao"] = {"item_id": f_pb_id, "guard_spec": [], "blind_auto_arm": true, "free_slot": false}
	s.db.put("people", npc_rec)

	var before: String = _state(s)
	var rng_before: int = s.rng.state

	# With exclude_consumables / for_ranking on player fight_prep, player side skips consumables
	# while foe side MUST keep its own slotted consumables (side_prep = {} for foe).
	for prep in [{"exclude_consumables": true}, {"for_ranking": true}]:
		var f: Dictionary = GameQuery.practice_fight(s, npc, prep)
		assert_true(bool(f.get("ok", false)), "practice_fight succeeds with %s" % str(prep))
		assert_true(Array(f.a.get("slotted_combat", [])).is_empty(), "player slotted_combat skipped for %s" % str(prep))
		assert_true(Dictionary(f.a.get("slotted_phu_bao", {})).is_empty(), "player slotted_phu_bao skipped for %s" % str(prep))
		assert_eq(Array(f.b.get("slotted_combat", [])).size(), 1, "foe slotted_combat isolated from player fight_prep (%s)" % str(prep))
		assert_eq(str(Dictionary(f.b.get("slotted_phu_bao", {})).get("item_id", "")), f_pb_id,
			"foe slotted_phu_bao isolated from player fight_prep (%s)" % str(prep))

	assert_eq(_state(s), before, "practice_fight with side_skip_consumables leaves WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "practice_fight with side_skip_consumables leaves rng.state unchanged")
	s.shutdown()


func test_pending_blocker_precedence_and_read_purity() -> void:
	var s := _session()
	var npc: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npc = str(p.id)
			break
	assert_eq(str(s.pending_blocker().get("kind", "")), "none", "clean session reports none")

	s.pending_mercy = {"target_id": npc, "title": "Mercy Test"}
	assert_eq(str(s.pending_blocker().get("kind", "")), "mercy", "mercy beats none")

	s.pending_event = {"id": "ev_blk", "title": "Event Test", "choices": []}
	assert_eq(str(s.pending_blocker().get("kind", "")), "event", "event beats mercy")

	var wids: PackedStringArray = DaoWay.way_ids(s.gd)
	s.pending_way_glimpse = {"realm": 1, "offer": [str(wids[0])], "source_event": "Glimpse Test"}
	assert_eq(str(s.pending_blocker().get("kind", "")), "way_glimpse", "way_glimpse beats event")

	s.pending_perk_offer = ["dummy_perk"]
	s.pending_perk_context = "Birth"
	assert_eq(str(s.pending_blocker().get("kind", "")), "perk_pick", "perk_pick beats way_glimpse")

	s.life_over = true
	assert_eq(str(s.pending_blocker().get("kind", "")), "life_over", "life_over outranks all modals")

	var before: String = _state(s)
	var rng_before: int = s.rng.state
	var _blk: Dictionary = s.pending_blocker()
	assert_eq(_state(s), before, "pending_blocker leaves WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "pending_blocker leaves rng.state unchanged")
	s.shutdown()


func test_multi_latch_stop_pauses_active_retreat_at_next_season_boundary() -> void:
	var s := _session()
	# Set up safe location, level 2 Alchemy, fuel, and ripening herbs for truc_co_dan (takes >= 4 seasons).
	var safe_place: String = ""
	for p in s.db.all("places"):
		if str(p.get("kind", "")) in ["city", "town"]:
			safe_place = str(p.id)
			break
	if safe_place != "":
		s.player.location_id = safe_place
	s.player.realm_index = 0
	s.player.age = 20.0
	s.player.linh_thach = 5000
	s.player.skills[Alchemy.SKILL] = {"level": 2, "xp": 0.0}
	for it in s.db.items_of(s.player.id):
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))
	var h1 := s.items.herb("hoang_tinh_sam", 39.0)
	h1["owner_id"] = s.player.id
	h1["plot"] = 0
	s.db.add("items", h1)
	var h2 := s.items.herb("hoang_tinh_sam", 39.0)
	h2["owner_id"] = s.player.id
	h2["plot"] = 1
	s.db.add("items", h2)
	for _i in 2:
		var h3 := s.items.herb("hoa_linh_chi", 5.0)
		h3["owner_id"] = s.player.id
		h3["plot"] = -1
		s.db.add("items", h3)
	s.sync_player()

	var beg: Dictionary = s.multi_begin("retreat_until_ripe", {"recipe_id": "truc_co_dan"})
	assert_true(bool(beg.get("ok", false)), "retreat_until_ripe begins cleanly")
	assert_false(s._multi_stop_latched, "stop latch starts false")

	s.multi_latch_stop()
	assert_true(s._multi_stop_latched, "multi_latch_stop latches stop request")

	var st: Dictionary = s.multi_step({"suppress_events": true})
	assert_true(bool(st.get("ok", false)), "multi_step succeeds")
	assert_true(bool(st.get("paused", false)), "multi_step pauses at boundary after multi_latch_stop")
	assert_eq(str(st.get("stop_reason", "")), "player_stop", "stop_reason is player_stop")
	assert_false(s._multi_stop_latched, "stop latch resets after boundary pause")
	s.shutdown()


func test_way_apply_and_dao_ways_enriched_snapshot() -> void:
	var s := _session()
	var wids: PackedStringArray = DaoWay.way_ids(s.gd)
	assert_true(wids.size() >= 1, "catalogue has Dao Ways")
	var wid: String = str(wids[0])

	# Glimpse a Way and grant tree points.
	s.player.realm_index = 2
	s.player.tree_points = 10
	s.player.ways_unlocked = [wid]
	s.player.way_nodes_open[wid] = [0]
	s.sync_player()

	var nbs: Array = DaoWay.neighbors(s.gd, wid, 0)
	assert_true(not nbs.is_empty(), "start node 0 has at least one neighbor")
	var first_nid: int = int(nbs[0])

	# Blocking modal guard on way_apply.
	s.pending_event = {"id": "ev_blk_way", "title": "Block", "choices": []}
	var blk_res: Dictionary = s.way_apply(wid, [first_nid])
	assert_false(bool(blk_res.get("ok", true)), "way_apply blocked while pending_event active")
	s.pending_event = {}

	var rev_before: int = s.state_revision
	var cost: int = DaoWay.node_cost(s.gd)
	var apply_res: Dictionary = s.way_apply(wid, [first_nid])
	assert_true(bool(apply_res.get("ok", false)), "way_apply succeeds on adjacent node")
	assert_eq(int(apply_res.get("points_left", -1)), 10 - cost, "way_apply deducts dao_node_cost")
	assert_true(s.state_revision > rev_before, "way_apply advances state_revision")

	# Verify GameQuery.dao_ways() reflects opened node, points, and remains pure read-only.
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	var dw: Dictionary = GameQuery.dao_ways(s)
	assert_eq(int(dw.get("points", -1)), 10 - cost, "dao_ways reports updated unspent points")
	assert_eq(int(dw.get("way_points_spent", -1)), cost, "dao_ways reports way_points_spent")
	assert_eq(Array(dw.get("ways", [])).size(), 1, "dao_ways lists the glimpsed Way")
	var w0: Dictionary = Array(dw.get("ways", []))[0] as Dictionary
	assert_eq(str(w0.get("id", "")), wid)
	assert_true(Array(w0.get("open_nodes", [])).has(first_nid), "dao_ways reports newly opened node")
	assert_eq(_state(s), before, "dao_ways leaves WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "dao_ways leaves rng.state unchanged")
	s.shutdown()


func test_observer_mode_read_methods_leave_the_world_unchanged() -> void:
	var gd := _gd_on()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var init_res: Dictionary = s.new_game_with_world(5151, {}, TestFixtures.cached_world(5151, gd), "observer")
	assert_true(bool(init_res.get("ok", false)), "observer new_game_with_world succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_READONLY, "session enters OBSERVER_READONLY")
	assert_true(s.player == null, "observer session has player == null")
	assert_true(s.knowledge == null, "observer session has knowledge == null")

	var reads := _build_reads(s)
	var before: String = _state(s)
	var rng_before: int = s.rng.state
	for name in reads:
		(reads[name] as Callable).call()
		assert_eq(s.rng.state, rng_before, "observer %s drew from session.rng" % name)
	var after: String = _state(s)
	if after != before:
		var s_diag := GameSession.new(gd, llm, TestFixtures.tree())
		s_diag.ratings_background = false
		s_diag.new_game_with_world(5151, {}, TestFixtures.cached_world(5151, gd), "observer")
		var diag_reads := _build_reads(s_diag)
		var d_before: String = _state(s_diag)
		var identified: bool = false
		for name in diag_reads:
			(diag_reads[name] as Callable).call()
			var d_after: String = _state(s_diag)
			if d_after != d_before:
				assert_eq(d_after, d_before, "observer %s changed the world" % name)
				identified = true
				d_before = d_after
		if not identified:
			assert_eq(after, before, "combined observer read methods changed the world")
		s_diag.shutdown()
	else:
		assert_eq(after, before, "all %d observer read methods left WorldDB unchanged" % reads.size())
	s.shutdown()


func test_god_mode_and_possession_preview_queries_are_read_only_and_deep_copied() -> void:
	var gd := _gd_on()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var init_res: Dictionary = s.new_game_with_world(5151, {}, TestFixtures.cached_world(5151, gd), "observer")
	assert_true(bool(init_res.get("ok", false)), "observer session initialized")

	var humans: Array[String] = []
	var beast_id: String = ""
	for raw_p in s.db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)):
			continue
		if bool(p.get("is_beast", false)):
			if beast_id == "":
				beast_id = str(p.get("id", ""))
		else:
			if humans.size() < 4:
				humans.append(str(p.get("id", "")))
	assert_true(humans.size() >= 4, "world has at least 4 living human NPCs")
	var h0: String = humans[0]
	var h1: String = humans[1]
	var h_dead: String = humans[2]
	var h_stub: String = humans[3]

	# Seed a dead NPC, a compacted stub, a prior host in w_meta, a watched NPC, and intervention_log + ripples.
	var dead_rec: Dictionary = s.db.get_record("people", h_dead)
	dead_rec["alive"] = false
	s.db.put("people", dead_rec)

	var stub_rec: Dictionary = s.db.get_record("people", h_stub)
	stub_rec["alive"] = false
	stub_rec["compacted"] = true
	s.db.put("people", stub_rec)

	var h0_rec: Dictionary = s.db.get_record("people", h0)
	h0_rec["linh_thach"] = 123.75
	h0_rec["prior_player"] = true
	h0_rec["observer_watched"] = true
	s.db.put("people", h0_rec)

	var w_meta: Dictionary = s.db.get_record("world", "w_meta")
	if w_meta.is_empty():
		w_meta = {"id": "w_meta"}
	w_meta["prior_player_ids"] = [h_dead, h0]
	s.db.put("world", w_meta)

	var obs: Dictionary = s.observer_state()
	obs["intervention_count"] = 2
	obs["intervention_log"] = [
		{
			"intervention_id": "iv_1",
			"op": "grant_stones",
			"year": 1200,
			"season": 0,
			"summary": "Ban linh thạch cho Đạo Hữu",
			"target_id": h0,
		},
		{
			"intervention_id": "iv_2",
			"op": "force_duel",
			"year": 1201,
			"season": 2,
			"summary": "Ép tỷ thí quyết đấu",
			"target_id": h1,
		},
	]
	s.db.put("world", obs)

	# Log 14 downstream ripple events for iv_2 to verify chronological order and cap at 12.
	for i in range(14):
		s.db.log_event(
			1201 + int(i / 4),
			i % 4,
			"forced_duel",
			"Ripple %d" % i,
			[h0, h1],
			[],
			[],
			{"cause_ref": "iv_2"}
		)

	var before: String = _state(s)
	var rng_before: int = s.rng.state

	# 1. possession_compare (detached valid, dead, compacted, beast, prior host)
	var pc_ok: Dictionary = GameQuery.possession_compare(s, h0)
	assert_true(bool(pc_ok.get("ok", false)), "possession_compare ok for living human")
	assert_true(bool(pc_ok.get("can_possess", false)), "detached observer can possess living human")
	assert_eq(str(pc_ok.get("blocked_reason", "")), "", "no blocked_reason for valid target")
	assert_true(bool(pc_ok.get("requires_sandbox_consent", false)), "OBSERVER_READONLY requires sandbox consent")
	assert_true(Dictionary(pc_ok.get("current_host", {})).is_empty(), "current_host is empty when detached")
	assert_eq(str(pc_ok.get("previous_host_id", "")), h0, "previous_host_id picks living prior host")
	assert_true(bool(pc_ok.get("can_return_to_previous_host", false)), "can_return_to_previous_host true when detached")
	assert_eq(Array(pc_ok.get("prior_hosts", [])).size(), 1, "dead prior host excluded from prior_hosts")
	var tgt: Dictionary = Dictionary(pc_ok.get("target", {}))
	assert_eq(str(tgt.get("id", "")), h0)
	assert_true(is_equal_approx(float(tgt.get("linh_thach", 0.0)), 123.75), "linh_thach preserves float")
	assert_eq(int(tgt.get("linh_thach_floor", -1)), 123, "linh_thach_floor floors float purse")
	assert_true(bool(tgt.get("is_prior_player", false)), "target reports is_prior_player")
	for k in [
		"id", "name", "realm_index", "realm_name", "stage", "age", "lifespan",
		"sect_id", "sect_name", "location_id", "place_name", "linh_thach",
		"linh_thach_floor", "power_estimate", "traits", "natal_item_id",
		"natal_item_name", "tie_count", "item_count", "is_prior_player",
	]:
		assert_true(tgt.has(k), "possession_compare.target has %s" % k)

	var pc_dead: Dictionary = GameQuery.possession_compare(s, h_dead)
	assert_false(bool(pc_dead.get("can_possess", true)))
	assert_eq(str(pc_dead.get("blocked_reason", "")), "target_dead")

	var pc_stub: Dictionary = GameQuery.possession_compare(s, h_stub)
	assert_false(bool(pc_stub.get("can_possess", true)))
	assert_eq(str(pc_stub.get("blocked_reason", "")), "target_compacted_stub")

	if beast_id != "":
		var pc_beast: Dictionary = GameQuery.possession_compare(s, beast_id)
		assert_false(bool(pc_beast.get("can_possess", true)))
		assert_eq(str(pc_beast.get("blocked_reason", "")), "target_is_beast")

	# 2. preview_duel_odds
	var duel_ok: Dictionary = GameQuery.preview_duel_odds(s, h0, h1)
	assert_true(bool(duel_ok.get("ok", false)), "preview_duel_odds succeeds for two living humans")
	var aw: float = float(duel_ok.get("a_win_chance", -1.0))
	var bw: float = float(duel_ok.get("b_win_chance", -1.0))
	assert_true(aw >= 0.05 and aw <= 0.95, "a_win_chance clamped to 0.05..0.95")
	assert_true(is_equal_approx(aw + bw, 1.0), "a_win_chance + b_win_chance == 1.0")
	assert_true(bool(duel_ok.get("irreversible_if_lethal", false)), "irreversible_if_lethal is true")
	assert_true(bool(Dictionary(duel_ok.get("a", {})).get("watched", false)), "a.watched reflects observer_watched")
	assert_false(bool(GameQuery.preview_duel_odds(s, h0, h0).get("ok", true)), "identical fighters rejected")
	assert_false(bool(GameQuery.preview_duel_odds(s, h0, h_dead).get("ok", true)), "dead fighter rejected")
	if beast_id != "":
		assert_false(bool(GameQuery.preview_duel_odds(s, h0, beast_id).get("ok", true)), "beast fighter rejected")

	# 3. preview_tribulation_odds
	var trib_ok: Dictionary = GameQuery.preview_tribulation_odds(s, h0)
	assert_true(bool(trib_ok.get("ok", false)), "preview_tribulation_odds succeeds for living human")
	assert_true(bool(trib_ok.get("irreversible", false)), "preview_tribulation_odds sets irreversible=true")
	assert_true(bool(trib_ok.get("watched", false)), "preview_tribulation_odds reflects watched")
	assert_true(str(trib_ok.get("name", "")) != "", "preview_tribulation_odds includes name")

	# 4. god_mode_preview (graceful delegation or unavailable fallback, strictly read-only)
	var first_place: String = str((s.db.all("places")[0] as Dictionary).get("id", ""))
	var gm_prev: Dictionary = GameQuery.god_mode_preview(
		s, "shift_land_qi", {"place_id": first_place, "qi_mult_divine": 2.0}
	)
	assert_true(gm_prev is Dictionary and gm_prev.has("ok"), "god_mode_preview returns structured dict")

	# 5. intervention_log (newest-first, op_filter, diacritic-folded search, pagination, ripples cap 12)
	var log_all: Dictionary = GameQuery.intervention_log(s, {"page": 0, "page_size": 10})
	assert_true(bool(log_all.get("ok", false)))
	assert_eq(int(log_all.get("total", -1)), 2)
	assert_eq(int(log_all.get("intervention_count", -1)), 2)
	assert_eq(int(log_all.get("total_pages", -1)), 1)
	var items_all: Array = Array(log_all.get("items", []))
	assert_eq(items_all.size(), 2)
	assert_eq(str((items_all[0] as Dictionary).get("intervention_id", "")), "iv_2", "newest entry first")
	assert_eq(str((items_all[1] as Dictionary).get("intervention_id", "")), "iv_1", "older entry second")
	var iv2_ripples: Array = Array((items_all[0] as Dictionary).get("ripples", []))
	assert_eq(iv2_ripples.size(), 12, "ripples capped at 12 per entry")
	assert_eq(str((iv2_ripples[0] as Dictionary).get("title", "")), "Ripple 0", "ripples sorted chronologically")
	assert_eq(str((iv2_ripples[11] as Dictionary).get("title", "")), "Ripple 11", "ripples keep earliest 12 chronologically")

	var log_filt: Dictionary = GameQuery.intervention_log(s, {"op_filter": "grant_stones"})
	assert_eq(int(log_filt.get("total", -1)), 1, "op_filter narrows intervention_log")
	var log_search: Dictionary = GameQuery.intervention_log(s, {"search": "dao huu"})
	assert_eq(int(log_search.get("total", -1)), 1, "diacritic-folded search matches Đạo Hữu")
	var log_p1: Dictionary = GameQuery.intervention_log(s, {"page": 1, "page_size": 1})
	assert_eq(int(log_p1.get("total_pages", -1)), 2)
	assert_eq(Array(log_p1.get("items", [])).size(), 1)
	assert_eq(str((Array(log_p1.get("items", []))[0] as Dictionary).get("intervention_id", "")), "iv_1")

	# Deep-copy isolation probe
	(pc_ok["target"] as Dictionary)["name"] = "__CORRUPT__"
	(items_all[0] as Dictionary)["summary"] = "__CORRUPT__"
	assert_eq(_state(s), before, "all 5 new queries and deep-copy mutations left WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "all 5 new queries drew 0 RNG")
	s.shutdown()

	# Embodied mortal session checks: already_embodied, current_host + diff, and embodied-player rejections.
	var sm := _ro_session
	var m_before: String = _state(sm)
	var m_rng: int = sm.rng.state
	var m_npc: String = ""
	for raw_p in sm.db.all("people"):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			if bool(pd.get("alive", false)) and not bool(pd.get("is_player", false)) and not bool(pd.get("is_beast", false)):
				m_npc = str(pd.get("id", ""))
				break
	assert_true(m_npc != "", "mortal world has a living human NPC")
	var pc_emb: Dictionary = GameQuery.possession_compare(sm, m_npc)
	assert_true(bool(pc_emb.get("ok", false)))
	assert_false(bool(pc_emb.get("can_possess", true)), "cannot possess while already embodied")
	assert_eq(str(pc_emb.get("blocked_reason", "")), "already_embodied")
	assert_eq(str(Dictionary(pc_emb.get("current_host", {})).get("id", "")), sm.player.id)
	assert_true(Dictionary(pc_emb.get("diff", {})).has("realm_delta"), "diff includes realm_delta")
	assert_true(Dictionary(pc_emb.get("diff", {})).has("linh_thach_delta"), "diff includes linh_thach_delta")
	assert_true(Dictionary(pc_emb.get("diff", {})).has("age_delta"), "diff includes age_delta")

	var duel_pl: Dictionary = GameQuery.preview_duel_odds(sm, sm.player.id, m_npc)
	assert_false(bool(duel_pl.get("ok", true)), "preview_duel_odds rejects embodied player")
	assert_eq(str(duel_pl.get("reason", "")), "cannot_target_embodied_player")

	var trib_pl: Dictionary = GameQuery.preview_tribulation_odds(sm, sm.player.id)
	assert_false(bool(trib_pl.get("ok", true)), "preview_tribulation_odds rejects embodied player")
	assert_eq(str(trib_pl.get("reason", "")), "cannot_target_embodied_player")

	assert_eq(_state(sm), m_before, "embodied preview checks left WorldDB unchanged")
	assert_eq(sm.rng.state, m_rng, "embodied preview checks drew 0 RNG")


func test_npc_agency_travelers_and_mortal_visibility_gate_thresholds() -> void:
	# 1. Mortal Play: verify exact attitude thresholds (19, 20, 29 hidden vs 30 visible),
	# fresh (<= 8 seasons) vs expired (> 8 seasons) rumour_seen, Mortal Outliner pin non-bypass,
	# biography/person/character agency_readout, active_travelers redaction, incoming_travelers
	# filtering + ETA sorting, strict read-only purity, and deep-copy isolation.
	var s := _session()
	var places_with_tile: Array[String] = []
	for raw_pl in s.db.all("places"):
		if raw_pl is Dictionary and (raw_pl as Dictionary).has("tile"):
			var pl_tile: Array = Array((raw_pl as Dictionary).get("tile", []))
			if pl_tile.size() >= 2 and (int(pl_tile[0]) != 0 or int(pl_tile[1]) != 0):
				places_with_tile.append(str((raw_pl as Dictionary).get("id", "")))
				if places_with_tile.size() >= 2:
					break
	assert_true(places_with_tile.size() >= 2, "mortal world has at least 2 tiled places")
	var orig_id: String = places_with_tile[0]
	var dest_id: String = places_with_tile[1]

	var humans: Array[String] = []
	for raw_p in s.db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("alive", false)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			humans.append(str(p.get("id", "")))
			if humans.size() >= 6:
				break
	assert_true(humans.size() >= 6, "mortal world has at least 6 living human NPCs")
	var pid_19: String = humans[0]
	var pid_20: String = humans[1]
	var pid_29: String = humans[2]
	var pid_30: String = humans[3]
	var pid_rumour_fresh: String = humans[4]
	var pid_rumour_expired: String = humans[5]

	var clear_bootstrap_travelers := func(sess: GameSession) -> void:
		for tpid in NpcTravelResolver.active_traveler_ids(sess.db):
			NpcTravelResolver.clear_travel(sess.db, tpid)
		NpcTravelResolver.evict_db_cache(sess.db.get_instance_id())

	clear_bootstrap_travelers.call(s)
	var mortal_arcs_rec: Dictionary = s.db.ensure_npc_arcs()
	mortal_arcs_rec["active"] = []
	s.db.put("world", mortal_arcs_rec)

	var seed_traveler := func(
		sess: GameSession,
		pid: String,
		att: int,
		eta: int,
		tot: int,
		goal_id: String,
		tier: int,
		watched: bool,
		met_p: bool,
		arc_id: String
	) -> void:
		var rec: Dictionary = sess.db.get_record("people", pid)
		rec["location_id"] = orig_id
		rec["realm_index"] = 4
		rec["attitude"] = att
		rec["observer_watched"] = watched
		rec["met_player"] = met_p
		var agent := {
			"state": "TRAVELING",
			"tier": tier,
			"sticky_tier": tier,
			"ambitions": [{"id": goal_id}],
			"travel": {
				"origin_id": orig_id,
				"dest_id": dest_id,
				"route_step_id": orig_id,
				"eta_seasons": eta,
				"total_seasons": tot,
				"goal_id": goal_id,
				"hook_kind": "relic_contest",
			},
		}
		if arc_id != "":
			agent["arc_id"] = arc_id
		rec["agent"] = agent
		sess.db.put("people", rec)
		NpcTravelResolver.register_traveler(sess.db, pid)

	seed_traveler.call(s, pid_19, 19, 2, 4, "seek_breakthrough", 0, true, true, "")
	seed_traveler.call(s, pid_20, 20, 3, 4, "hunt_rival", 1, false, false, "")
	seed_traveler.call(s, pid_29, 29, 1, 3, "seek_treasure", 0, true, true, "")
	seed_traveler.call(s, pid_30, 30, 4, 5, "explore_secret_realm", 0, false, true, "arc_vis_01")
	seed_traveler.call(s, pid_rumour_fresh, 0, 2, 4, "trade_or_auction", 1, false, false, "")
	seed_traveler.call(s, pid_rumour_expired, 0, 1, 3, "serve_sect", 2, false, false, "")

	var cur_s: int = s.season_index()
	var w_meta: Dictionary = s.db.get_record("world", "w_meta")
	if w_meta.is_empty():
		w_meta = {"id": "w_meta"}
	w_meta["rumour_seen"] = {
		pid_rumour_fresh: cur_s - 8,
		pid_rumour_expired: cur_s - 9,
	}
	s.db.put("world", w_meta)

	var before: String = _state(s)
	var rng_before: int = s.rng.state

	var off_res: Dictionary = GameQuery.active_travelers(s, "off")
	assert_true(bool(off_res.get("ok", false)))
	assert_eq(str(off_res.get("filter", "")), "off")
	assert_eq(int(off_res.get("count", -1)), 0)
	assert_true(Array(off_res.get("travelers", [])).is_empty())

	var elites_res: Dictionary = GameQuery.active_travelers(s, "elites")
	assert_true(bool(elites_res.get("ok", false)))
	assert_eq(str(elites_res.get("filter", "")), "elites")
	var by_pid: Dictionary = {}
	for raw_t in Array(elites_res.get("travelers", [])):
		var td: Dictionary = raw_t as Dictionary
		by_pid[str(td.get("pid", ""))] = td

	for hidden_pid in [pid_19, pid_20, pid_29, pid_rumour_expired]:
		assert_false(
			by_pid.has(hidden_pid),
			"strict Mortal Fog-of-War excludes hidden elite traveler %s from active_travelers" % hidden_pid
		)

		var vis_h: Dictionary = GameQuery.can_see_npc_agency(s, s.db.peek_record("people", hidden_pid))
		assert_false(bool(vis_h.get("visible", true)), "can_see_npc_agency hidden for %s" % hidden_pid)
		assert_eq(str(vis_h.get("reason", "")), "hidden")

		var bio_h: Dictionary = GameQuery.biography(s, hidden_pid)
		var ar_h: Dictionary = Dictionary(bio_h.get("agency_readout", {}))
		assert_false(bool(ar_h.get("visible", true)), "biography.agency_readout hidden for %s" % hidden_pid)
		assert_eq(str(ar_h.get("reason", "")), "hidden")
		assert_eq(str(ar_h.get("veiled_key", "")), "ui.char.ambition_veiled")
		assert_eq(int(ar_h.get("tier", 0)), -1)
		assert_eq(str(ar_h.get("goal_id", "LEAK")), "")
		assert_eq(str(ar_h.get("goal_label", "LEAK")), "")
		assert_false(bool(Dictionary(ar_h.get("travel", {})).get("active", true)))

		var pers_h: Dictionary = GameQuery.person(s, hidden_pid)
		assert_false(bool(Dictionary(pers_h.get("agency_readout", {})).get("visible", true)), "person.agency_readout hidden for %s" % hidden_pid)

	# Attitude == 30 (VISIBLE via attitude)
	assert_true(by_pid.has(pid_30), "attitude 30 traveler present")
	var row_30: Dictionary = by_pid[pid_30] as Dictionary
	assert_true(bool(row_30.get("agency_visible", false)), "attitude 30 reveals agency")
	assert_eq(str(row_30.get("visibility_reason", "")), "attitude")
	assert_eq(str(row_30.get("dest_id", "")), dest_id)
	assert_true(str(row_30.get("dest_name", "")) != "")
	assert_eq(str(row_30.get("goal_id", "")), "explore_secret_realm")
	assert_true(str(row_30.get("goal_label", "")) != "")
	assert_eq(int(row_30.get("eta_seasons", -1)), 4)
	assert_eq(int(row_30.get("total_seasons", -1)), 5)
	assert_false((row_30.get("waypoints", PackedStringArray()) as PackedStringArray).is_empty(), "visible traveler has waypoints")
	assert_true(row_30.get("dest_pos", Vector2.ZERO) != Vector2.ZERO, "visible traveler exposes dest_pos")

	var bio_30: Dictionary = GameQuery.biography(s, pid_30)
	var ar_30: Dictionary = Dictionary(bio_30.get("agency_readout", {}))
	assert_true(bool(ar_30.get("visible", false)))
	assert_eq(str(ar_30.get("reason", "")), "attitude")
	assert_eq(int(ar_30.get("tier", -1)), 0)
	assert_eq(str(ar_30.get("prominence_key", "")), "ui.char.prominence.tier_0")
	assert_eq(str(ar_30.get("goal_id", "")), "explore_secret_realm")
	assert_eq(str(ar_30.get("arc_id", "")), "arc_vis_01")
	assert_true(bool(Dictionary(ar_30.get("travel", {})).get("active", false)))
	assert_eq(str(Dictionary(ar_30.get("travel", {})).get("dest_id", "")), dest_id)
	assert_eq(int(Dictionary(ar_30.get("travel", {})).get("eta_seasons", -1)), 4)

	# Fresh rumour (== 8 seasons old -> VISIBLE via rumour)
	assert_true(by_pid.has(pid_rumour_fresh), "fresh rumour traveler present")
	var row_rf: Dictionary = by_pid[pid_rumour_fresh] as Dictionary
	assert_true(bool(row_rf.get("agency_visible", false)), "rumour <= 8 seasons reveals agency")
	assert_eq(str(row_rf.get("visibility_reason", "")), "rumour")
	assert_eq(str(row_rf.get("dest_id", "")), dest_id)
	assert_eq(int(row_rf.get("eta_seasons", -1)), 2)
	assert_false((row_rf.get("waypoints", PackedStringArray()) as PackedStringArray).is_empty())

	var bio_rf: Dictionary = GameQuery.biography(s, pid_rumour_fresh)
	var ar_rf: Dictionary = Dictionary(bio_rf.get("agency_readout", {}))
	assert_true(bool(ar_rf.get("visible", false)))
	assert_eq(str(ar_rf.get("reason", "")), "rumour")
	assert_eq(str(ar_rf.get("prominence_key", "")), "ui.char.prominence.tier_1")

	# Player self readout is always visible with reason "self"
	var self_char: Dictionary = GameQuery.character(s)
	assert_true(bool(Dictionary(self_char.get("agency_readout", {})).get("visible", false)))
	assert_eq(str(Dictionary(self_char.get("agency_readout", {})).get("reason", "")), "self")

	# Mortal incoming_travelers: ONLY visible travelers, sorted prominence-first
	# (watched DESC, is_arc_lead DESC, is_elite DESC, realm_index DESC, eta_seasons ASC, pid ASC).
	# pid_30 carries arc_id = "arc_vis_01" (is_arc_lead == true) so it precedes pid_rumour_fresh.
	var inc_m: Dictionary = GameQuery.incoming_travelers(s, dest_id)
	assert_true(bool(inc_m.get("ok", false)))
	assert_eq(str(inc_m.get("place_id", "")), dest_id)
	assert_eq(int(inc_m.get("count", -1)), 2, "Mortal incoming_travelers omits hidden 19/20/29/expired travelers")
	var inc_m_rows: Array = Array(inc_m.get("travelers", []))
	assert_eq(str((inc_m_rows[0] as Dictionary).get("pid", "")), pid_30, "arc lead pid_30 sorted before non-arc pid_rumour_fresh")
	assert_eq(str((inc_m_rows[1] as Dictionary).get("pid", "")), pid_rumour_fresh)

	# Deep-copy isolation + strict read-only purity in Mortal Play
	row_30["dest_id"] = "__CORRUPT__"
	(ar_30["travel"] as Dictionary)["dest_id"] = "__CORRUPT__"
	(inc_m_rows[0] as Dictionary)["pid"] = "__CORRUPT__"
	var inc_m_again: Dictionary = GameQuery.incoming_travelers(s, dest_id)
	assert_eq(str((Array(inc_m_again.get("travelers", []))[0] as Dictionary).get("pid", "")), pid_30)
	assert_eq(_state(s), before, "Mortal traveler/visibility queries left WorldDB unchanged")
	assert_eq(s.rng.state, rng_before, "Mortal traveler/visibility queries drew 0 RNG")
	s.shutdown()

	# 2. Observer Mode: omniscient visibility even at attitude 0 with zero rumours,
	# watched / arc_leads filters, incoming_travelers ETA + pid sort, and strict read-only purity.
	var gd := _gd_on()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s_obs := GameSession.new(gd, llm, TestFixtures.tree())
	s_obs.ratings_background = false
	var obs_init: Dictionary = s_obs.new_game_with_world(5151, {}, TestFixtures.cached_world(5151, gd), "observer")
	assert_true(bool(obs_init.get("ok", false)), "observer session initialized")
	clear_bootstrap_travelers.call(s_obs)

	var obs_humans: Array[String] = []
	for raw_p in s_obs.db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("alive", false)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			obs_humans.append(str(p.get("id", "")))
			if obs_humans.size() >= 3:
				break
	obs_humans.sort()
	assert_true(obs_humans.size() >= 3, "observer world has at least 3 living human NPCs")
	var oa: String = obs_humans[0]
	var ob: String = obs_humans[1]
	var oc: String = obs_humans[2]

	seed_traveler.call(s_obs, oa, 0, 3, 5, "hunt_rival", 0, true, false, "")
	seed_traveler.call(s_obs, ob, 0, 1, 2, "seek_treasure", 1, false, false, "")
	seed_traveler.call(s_obs, oc, 0, 1, 3, "wander_for_fate", 2, false, false, "")

	# Place oc inside world:w_npc_arcs.active roles (without agent.arc_id) to verify arc_leads filter.
	var arcs_rec: Dictionary = s_obs.db.ensure_npc_arcs()
	arcs_rec["active"] = [
		{
			"arc_id": "arc_obs_99",
			"family": "blood_feud",
			"roles": {"lead": oc},
			"place_id": dest_id,
		}
	]
	s_obs.db.put("world", arcs_rec)

	var obs_before: String = _state(s_obs)
	var obs_rng_before: int = s_obs.rng.state

	var obs_watched: Dictionary = GameQuery.active_travelers(s_obs, "watched")
	assert_true(bool(obs_watched.get("ok", false)))
	assert_eq(int(obs_watched.get("count", -1)), 1)
	var ow0: Dictionary = Array(obs_watched.get("travelers", []))[0] as Dictionary
	assert_eq(str(ow0.get("pid", "")), oa)
	assert_true(bool(ow0.get("agency_visible", false)), "Observer Mode is omniscient at attitude 0")
	assert_eq(str(ow0.get("visibility_reason", "")), "observer")
	assert_eq(str(ow0.get("dest_id", "")), dest_id)
	assert_false((ow0.get("waypoints", PackedStringArray()) as PackedStringArray).is_empty())

	var obs_arcs: Dictionary = GameQuery.active_travelers(s_obs, "arc_leads")
	assert_eq(int(obs_arcs.get("count", -1)), 1)
	assert_eq(str((Array(obs_arcs.get("travelers", []))[0] as Dictionary).get("pid", "")), oc)
	assert_true(bool((Array(obs_arcs.get("travelers", []))[0] as Dictionary).get("is_arc_lead", false)))

	var inc_obs: Dictionary = GameQuery.incoming_travelers(s_obs, dest_id)
	assert_true(bool(inc_obs.get("ok", false)))
	assert_eq(int(inc_obs.get("count", -1)), 3, "Observer incoming_travelers returns all converging travelers")
	var inc_obs_rows: Array = Array(inc_obs.get("travelers", []))
	# Prominence-first order: oa (watched=true, ETA 3) -> oc (arc_lead=true, ETA 1) -> ob (elite only, ETA 1).
	assert_eq(str((inc_obs_rows[0] as Dictionary).get("pid", "")), oa, "watched oa sorted first despite ETA 3")
	assert_eq(int((inc_obs_rows[0] as Dictionary).get("eta_seasons", -1)), 3)
	assert_eq(str((inc_obs_rows[1] as Dictionary).get("pid", "")), oc, "arc lead oc sorted before non-arc ob")
	assert_eq(int((inc_obs_rows[1] as Dictionary).get("eta_seasons", -1)), 1)
	assert_eq(str((inc_obs_rows[2] as Dictionary).get("pid", "")), ob, "non-watched non-arc ob sorted last")
	assert_eq(int((inc_obs_rows[2] as Dictionary).get("eta_seasons", -1)), 1)

	var batch_obs: Dictionary = GameQuery.incoming_travelers_by_places(s_obs, [dest_id, orig_id])
	assert_true(bool(batch_obs.get("ok", false)))
	assert_eq(int(batch_obs.get("total", -1)), 3)
	var batch_dest_rows: Array = Array(Dictionary(batch_obs.get("by_place", {})).get(dest_id, []))
	assert_eq(batch_dest_rows.size(), 3)
	assert_eq(str((batch_dest_rows[0] as Dictionary).get("pid", "")), oa)
	assert_eq(str((batch_dest_rows[1] as Dictionary).get("pid", "")), oc)
	assert_eq(str((batch_dest_rows[2] as Dictionary).get("pid", "")), ob)

	var bio_obs: Dictionary = GameQuery.biography(s_obs, oc)
	var ar_obs: Dictionary = Dictionary(bio_obs.get("agency_readout", {}))
	assert_true(bool(ar_obs.get("visible", false)))
	assert_eq(str(ar_obs.get("reason", "")), "observer")
	assert_eq(str(ar_obs.get("arc_id", "")), "arc_obs_99")
	assert_eq(str(ar_obs.get("prominence_key", "")), "ui.char.prominence.tier_2")
	assert_true(bool(Dictionary(ar_obs.get("travel", {})).get("active", false)))

	# Deep-copy isolation + strict read-only purity in Observer Mode
	ow0["dest_id"] = "__CORRUPT__"
	(inc_obs_rows[0] as Dictionary)["pid"] = "__CORRUPT__"
	assert_eq(_state(s_obs), obs_before, "Observer traveler/visibility queries left WorldDB unchanged")
	assert_eq(s_obs.rng.state, obs_rng_before, "Observer traveler/visibility queries drew 0 RNG")
	s_obs.shutdown()


func test_ask_rumours_populates_map_knowledge_rumour_seen_and_preserves_sim_hash() -> void:
	# End-to-end verification of "Ask for news" (InteractionService verb "news") -> MapKnowledge.rumour_seen:
	# - Records current abs_season strictly on MapKnowledge (never WorldDB)
	# - Unlocks GameQuery.can_see_npc_agency() within 8 seasons (reason == "rumour")
	# - Expires at season + 9 (reason == "hidden")
	# - Survives MapKnowledge.to_dict() / from_dict() round-trip cleanly
	# - Produces zero WorldTicker.sim_projection_hash drift.
	var s := _session()
	assert_true(s.knowledge != null, "mortal session initializes MapKnowledge")
	var here: String = str(s.player.location_id)
	var other: String = ""
	for raw_pl in s.db.all("places"):
		if raw_pl is Dictionary:
			var pl_id: String = str((raw_pl as Dictionary).get("id", ""))
			if pl_id != "" and pl_id != here:
				other = pl_id
				break
	assert_true(other != "", "world has a second place for traveler route")

	var humans: Array[String] = []
	for raw_p in s.db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("alive", false)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			humans.append(str(p.get("id", "")))
			if humans.size() >= 2:
				break
	assert_true(humans.size() >= 2, "world has at least 2 living human NPCs")
	var speaker_id: String = humans[0]
	var traveler_id: String = humans[1]

	# Place speaker at player's location, met & receptive (< 30 so attitude alone never reveals agency).
	var sp_rec: Dictionary = s.db.get_record("people", speaker_id)
	sp_rec["location_id"] = here
	sp_rec["met_player"] = true
	sp_rec["attitude"] = 25
	s.db.put("people", sp_rec)

	# Give traveler attitude == 0 (< 30) and an active trip heading to `here`.
	var tr_rec: Dictionary = s.db.get_record("people", traveler_id)
	tr_rec["location_id"] = other
	tr_rec["attitude"] = 0
	tr_rec["met_player"] = false
	tr_rec["agent"] = {
		"state": "TRAVELING",
		"tier": 0,
		"sticky_tier": 0,
		"ambitions": [{"id": "trade_or_auction"}],
		"travel": {
			"origin_id": other,
			"dest_id": here,
			"route_step_id": other,
			"eta_seasons": 3,
			"total_seasons": 3,
			"goal_id": "trade_or_auction",
			"hook_kind": "auction",
		},
	}
	s.db.put("people", tr_rec)
	NpcTravelResolver.register_traveler(s.db, traveler_id)

	# Seed a recent local event involving `traveler_id` so `_pull_news_item` is guaranteed non-empty.
	s.db.log_event(
		s.year,
		s.season,
		"npc_agency",
		here,
		[traveler_id],
		[],
		[],
		{"news": true, "summary": "Rumor of a traveling cultivator heading this way."}
	)

	# Pre-condition: traveler is hidden before asking for rumours.
	var vis_before: Dictionary = GameQuery.can_see_npc_agency(s, s.db.peek_record("people", traveler_id))
	assert_false(bool(vis_before.get("visible", true)), "traveler starts hidden before Ask Rumours")
	assert_eq(str(vis_before.get("reason", "")), "hidden")

	var season_now: int = s.season_index()
	var res: Dictionary = s.interact(speaker_id, "news")
	assert_true(bool(res.get("ok", false)), "s.interact(speaker_id, 'news') succeeds")
	assert_true(bool(res.get("accepted", false)), "speaker accepts 'news' verb")
	assert_false(bool(res.get("nothing_new", true)), "speaker shares fresh news item")

	# Verify MapKnowledge.rumour_seen stamped both speaker and traveler at `season_now`, never WorldDB.
	assert_eq(s.knowledge.rumour_seen_season(traveler_id), season_now, "rumour_seen records traveler at season_now")
	assert_eq(s.knowledge.rumour_seen_season(speaker_id), season_now, "rumour_seen records speaker at season_now")
	assert_false(
		s.db.peek_record("world", "w_meta").has("rumour_seen"),
		"rumour_seen is never persisted into WorldDB w_meta"
	)
	assert_false(
		s.db.peek_record("people", traveler_id).has("rumour_seen_season"),
		"rumour_seen never mutates traveler person record in WorldDB"
	)

	# Immediately visible via rumour (delta == 0 <= 8).
	var vis_now: Dictionary = GameQuery.can_see_npc_agency(s, s.db.peek_record("people", traveler_id))
	assert_true(bool(vis_now.get("visible", false)), "Ask Rumours reveals traveler agency immediately")
	assert_eq(str(vis_now.get("reason", "")), "rumour")

	# Snapshot sim_projection_hash before testing MapKnowledge serialization & expiry window.
	var hash_before: String = WorldTicker.sim_projection_hash(s.db)

	# Round-trip MapKnowledge.to_dict() / from_dict() preserves rumour_seen cleanly.
	var kd: Dictionary = s.knowledge.to_dict()
	assert_eq(MapKnowledge.validate_dict(kd), "", "serialized MapKnowledge with rumour_seen validates cleanly")
	var restored: MapKnowledge = MapKnowledge.from_dict(kd)
	assert_true(restored != null, "MapKnowledge.from_dict restores cleanly")
	assert_eq(restored.rumour_seen_season(traveler_id), season_now, "rumour_seen survives to_dict/from_dict")
	assert_eq(restored.rumour_seen_season(speaker_id), season_now, "speaker rumour_seen survives to_dict/from_dict")
	s.knowledge = restored

	# Boundary check: still visible at season + 8, expired at season + 9.
	var orig_year: int = s.year
	var orig_season: int = s.season
	var s_plus_8: int = season_now + 8
	@warning_ignore("integer_division")
	s.year = int(s_plus_8 / 4)
	s.season = s_plus_8 % 4
	var vis_at_8: Dictionary = GameQuery.can_see_npc_agency(s, s.db.peek_record("people", traveler_id))
	assert_true(bool(vis_at_8.get("visible", false)), "rumour still visible at season + 8")
	assert_eq(str(vis_at_8.get("reason", "")), "rumour")

	var s_plus_9: int = season_now + 9
	@warning_ignore("integer_division")
	s.year = int(s_plus_9 / 4)
	s.season = s_plus_9 % 4
	var vis_at_9: Dictionary = GameQuery.can_see_npc_agency(s, s.db.peek_record("people", traveler_id))
	assert_false(bool(vis_at_9.get("visible", true)), "rumour expires cleanly at season + 9")
	assert_eq(str(vis_at_9.get("reason", "")), "hidden")

	s.year = orig_year
	s.season = orig_season

	# Additional MapKnowledge.mark_rumour_seen writes produce zero sim_projection_hash drift.
	s.knowledge.mark_rumour_seen(traveler_id, season_now + 2)
	assert_eq(
		WorldTicker.sim_projection_hash(s.db),
		hash_before,
		"MapKnowledge.rumour_seen updates & round-trip produce zero sim_projection_hash drift"
	)
	s.shutdown()


func test_phase_d_lane1_happenings_fog_war_classification_and_decree_l10n() -> void:
	var s: GameSession = _session()
	var db: WorldDB = s.db
	var spy: int = maxi(1, int(s.gd.cultivation_rules().get("seasons_per_year", 4)))

	# Pick two distinct sects with HQs and an unseen distant NPC for Mortal Fog checks.
	var sect_ids: Array[String] = []
	for raw_sec in db.table_view("sects").values():
		if raw_sec is Dictionary and str((raw_sec as Dictionary).get("status", "active")) == "active":
			var hq: String = str((raw_sec as Dictionary).get("hq_place_id", (raw_sec as Dictionary).get("seat_place_id", ""))).strip_edges()
			if hq != "":
				sect_ids.append(str((raw_sec as Dictionary).get("id", "")))
				if sect_ids.size() >= 2:
					break
	assert_true(sect_ids.size() >= 2, "at least two active sects with HQs exist")
	var sid_a: String = sect_ids[0]
	var sid_b: String = sect_ids[1]

	var hidden_place_id: String = ""
	for raw_pl in db.table_view("places").values():
		if raw_pl is Dictionary:
			var pl_d: Dictionary = raw_pl as Dictionary
			var pid_pl: String = str(pl_d.get("id", ""))
			if pid_pl != "" and pid_pl != s.player.location_id and not s.knowledge.knows_place(pid_pl):
				hidden_place_id = pid_pl
				break
	assert_true(hidden_place_id != "", "found an unknown place for Mortal Fog check")

	var hidden_apex_id: String = db.add("people", {
		"name": "Ẩn Thế Tôn Giả",
		"gender": "male",
		"alive": true,
		"is_beast": false,
		"realm_index": 4,
		"stage": 2,
		"location_id": hidden_place_id,
		"home_id": hidden_place_id,
		"attitude": 0,
	})

	# 1. Seed an emergent arc using `arc_id` (not `id`) and `stage_entered_season`.
	var target_entered_abs: int = s.year * spy + s.season - 1
	var arcs_rec: Dictionary = db.get_record("world", "w_npc_arcs")
	if arcs_rec.is_empty():
		arcs_rec = {"id": "w_npc_arcs", "active": []}
	var active_arcs_arr: Array = Array(arcs_rec.get("active", [])).duplicate(true)
	active_arcs_arr.append({
		"arc_id": "arc_lane1_test",
		"family": "rivalry",
		"variant_id": "rivalry_v1",
		"stage": 3,
		"state": "STAGE_ACTIVE",
		"roles": {"lead_a": hidden_apex_id},
		"place_id": hidden_place_id,
		"seeded_season": target_entered_abs - 2,
		"stage_entered_season": target_entered_abs,
		"last_event_id": "",
	})
	arcs_rec["active"] = active_arcs_arr
	db.put("world", arcs_rec)

	# 2. Log war/sect event with sect IDs in `people` & empty `sects`/`places`, plus `sect_war_ended` and `tribulation_death`.
	var war_eid: String = db.log_event(
		s.year, s.season, "sect_war", "War declared between sects.", [sid_a, sid_b], [], [], {"category": "sects", "newsworthy": true}
	)
	var war_end_eid: String = db.log_event(
		s.year, s.season, "sect_war_ended", "War concluded.", [sid_a, sid_b], [], [], {"category": "sects", "newsworthy": true}
	)
	var trib_death_eid: String = db.log_event(
		s.year, s.season, "tribulation_death", "Apex master perished in tribulation.", [hidden_apex_id], [hidden_place_id], [], {"realm_index": 4, "legend": true}
	)
	var decree_eid: String = db.log_event(
		s.year, s.season, "divine_intervention", "Thiên đạo can thiệp chính sự tông môn Test (set_relation).", [], [], [], {
			"divine": true,
			"op": "edit_sect_politics",
			"action": "set_relation",
			"sect_id": sid_a,
			"text_key": "history.divine_edit_sect_politics",
			"text_params": {"sect": "Test Sect", "action": "set_relation"},
		}
	)

	# 3. Verify Mortal Fog-of-War hides unseen arc and unrevealed apex master location.
	var wh_mortal: Dictionary = GameQuery.world_happenings_lens(s, 4)
	for raw_hm in Array(wh_mortal.get("hotspots", [])):
		var hm: Dictionary = raw_hm as Dictionary
		assert_true(str(hm.get("arc_id", "")) != "arc_lane1_test", "Mortal Fog hides unseen emergent arc")
	var rp_mortal: Dictionary = GameQuery.realm_power_lens(s)
	for raw_sm in Array(rp_mortal.get("seats", [])):
		assert_true(str((raw_sm as Dictionary).get("place_id", "")) != hidden_place_id, "Mortal Fog hides unrevealed apex master location")

	# 4. Switch to Observer Mode (omniscient) — cache key must invalidate on mode switch!
	var saved_player: Character = s.player
	s.player = null
	var wh_obs: Dictionary = GameQuery.world_happenings_lens(s, 4)
	var rp_obs: Dictionary = GameQuery.realm_power_lens(s)

	var found_arc: Dictionary = {}
	var found_war: Dictionary = {}
	var found_war_end: bool = false
	var found_trib_death: Dictionary = {}
	var found_decree: Dictionary = {}
	for raw_ho in Array(wh_obs.get("hotspots", [])):
		var ho: Dictionary = raw_ho as Dictionary
		if str(ho.get("arc_id", "")) == "arc_lane1_test":
			found_arc = ho
		if str(ho.get("event_id", "")) == war_eid:
			found_war = ho
		if str(ho.get("event_id", "")) == war_end_eid:
			found_war_end = true
		if str(ho.get("event_id", "")) == trib_death_eid:
			found_trib_death = ho
		if str(ho.get("event_id", "")) == decree_eid:
			found_decree = ho

	assert_false(found_arc.is_empty(), "Observer Mode reveals arc with arc_id key")
	assert_eq(str(found_arc.get("id", "")), "arc:arc_lane1_test:3", "Arc hotspot id uses stable arc_id:stage")
	@warning_ignore("integer_division")
	assert_eq(int(found_arc.get("year", -1)), int(target_entered_abs / spy), "Arc year derived from stage_entered_season")
	assert_eq(int(found_arc.get("season", -1)), posmod(target_entered_abs, spy), "Arc season derived from stage_entered_season")

	assert_false(found_war.is_empty(), "sect_war hotspot present with raw event_id")
	assert_eq(str(found_war.get("id", "")), war_eid, "Event hotspot id is raw event_id (not ev:-prefixed)")
	assert_false(Array(found_war.get("actor_ids", [])).has(sid_a), "Sect IDs extracted out of actor_ids")
	assert_true(str(found_war.get("place_id", "")) != "" or (found_war.get("tile", Vector2i.ZERO) as Vector2i) != Vector2i.ZERO, "sect_war derives location/tile from sect HQ")
	assert_false(found_war_end, "sect_war_ended is NOT counted as a battle hotspot")

	assert_false(found_trib_death.is_empty(), "tribulation_death hotspot present")
	assert_eq(str(found_trib_death.get("kind", "")), "legend_death", "tribulation_death classified as legend_death, not breakthrough")

	assert_false(found_decree.is_empty(), "divine decree hotspot present")
	var dec_sum: String = str(found_decree.get("summary", ""))
	assert_false(dec_sum.contains("(set_relation)"), "decree summary never leaks raw (set_relation)")
	assert_false(dec_sum.contains("can thiệp chính sự"), "decree summary never leaks Vietnamese into English mode")

	var found_hidden_seat_obs: bool = false
	for raw_so in Array(rp_obs.get("seats", [])):
		if str((raw_so as Dictionary).get("place_id", "")) == hidden_place_id:
			found_hidden_seat_obs = true
			break
	assert_true(found_hidden_seat_obs, "Observer Mode reveals apex master seat after mode switch cache invalidation")

	# 5. Verify observer_world_pulse suggested spotlights always expose a non-empty goal_label.
	var pulse: Dictionary = GameQuery.observer_world_pulse(s)
	var spots: Array = Array(pulse.get("suggested_spotlights", []))
	assert_false(spots.is_empty(), "observer_world_pulse returns suggested spotlights")
	for raw_sp in spots:
		assert_true(str((raw_sp as Dictionary).get("goal_label", "")).strip_edges() != "", "spotlight exposes non-empty goal_label")

	s.player = saved_player
	s.shutdown()
