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
	var here: String = str(s.player.location_id)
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
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)):
			npc = str(p.id)
			break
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
		"StateSnapshot.take": func(): return StateSnapshot.take(s),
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
		"GameQuery.rankings": func(): return GameQuery.rankings(s, s.player.realm_index),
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
		"GameQuery.dao_do_node": func(): return GameQuery.dao_do_node(s, int(s.tree.frontier(s.player, s.gd)[0]) if not s.tree.frontier(s.player, s.gd).is_empty() else 0, []),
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
	for r in top.rows:
		assert_true(["Nguyên Anh", "Hóa Thần"].has(str(r.realm)), "the top list is Nguyên Anh and Hóa Thần only")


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
