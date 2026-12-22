extends DaoTestSuite
## Regression suite for Observer World Pulse, Grand-Strategy Map Lenses, Watchlist/Spotlight layout,
## AliveLayer/MapView guardrails, and Window/Pager contracts:
## 1. Real emergent arc records (`arc_id`, `stage_entered_season`, evocative title, `arc_id:stage` dedupe),
##    real `sect_war` events (sect IDs in `people`, empty `sects`/`places`), `sect_war_ended` exclusion,
##    `tribulation_death` -> `legend_death` classification, Mortal Fog-of-War redaction, and mode/locale cache invalidation.
## 2. `ObserverWorldPulseDock` layout bounds at 1280x720 & 1920x1080, collapsed tab width & short label,
##    non-duplicating story subtitles, and raw `event_id` deep-link emission (never `"ev:"`-prefixed).
## 3. `ObserverWatchlistPopover` & `ObserverSpotlightStrip` zero-overlap against `Z4BottomToolbar` at 720p & 1080p,
##    equal `Sect · Place` deduplication, and `goal_label` rendering at 1080p + compact peek at 720p.
## 4. `AliveLayer` count-badge suppression (`"0"` / `0` / `""` / `"1"`) and `MapView` `Vector2i.ZERO` / `"weight"` priority.
## 5. `RankingsWindow` lazy portraits past rank 100, `GodModeDrawer` `Illustrated.medallion` + `_busy` guard,
##    and `NewsWindow` 250-item feed cap (not truncated to 40).

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _WindowRouter := preload("res://src/ui/greybox/map_window_router.gd")
const _ObserverWorldPulseDock := preload("res://src/ui/hud/observer_world_pulse_dock.gd")
const _ObserverWatchlistPopover := preload("res://src/ui/hud/observer_watchlist_popover.gd")
const _ObserverSpotlightStrip := preload("res://src/ui/hud/observer_spotlight_strip.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const _NewsWindow := preload("res://src/ui/windows/news_window.gd")

static var _headless_gd_cached: GameData = null

var _shared_ms: Control = null
var _shared_session: GameSession = null


static func _make_gd() -> GameData:
	if _headless_gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(["ui_hud"], TestFixtures.small_game_data())
		var hud_cfg: Dictionary = gd.file("ui_hud")
		var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
		for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
			gb[k] = ""
		gb["terrain_shader"] = {}
		gb["alive"] = {}
		hud_cfg["greybox"] = gb
		gd.freeze()
		_headless_gd_cached = gd
	return _headless_gd_cached


func before() -> void:
	super.before()
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null)
	var r: Dictionary = s.new_game(41, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
	assert_true(s.is_observer_mode(), "session is in detached Observer Mode")
	_shared_session = s

	var ms: Control = _MapScreen.new()
	ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
	ms.gd = gd
	ms.session = s
	ms.open_title_on_boot = false
	ms.size = Vector2(1280, 720)
	add_child(ms)
	ms._map.size = Vector2(1280, 720)
	_shared_ms = ms


func before_test() -> void:
	super.before_test()
	if _shared_ms != null and is_instance_valid(_shared_ms):
		if _shared_ms.turn != null:
			_shared_ms.turn.stop_observer()
			_shared_ms.turn.resolving = false
			_shared_ms.turn.observer_query_pending = false
		if _shared_ms._win != null:
			_shared_ms._win.close_panel()
		if _shared_ms._observer_watchlist_popover != null:
			if _shared_ms._observer_watchlist_popover is Popup:
				(_shared_ms._observer_watchlist_popover as Popup).hide()
			elif _shared_ms._observer_watchlist_popover is Control:
				(_shared_ms._observer_watchlist_popover as Control).visible = false
		if _shared_ms._god_drawer != null:
			_shared_ms._god_drawer.visible = false
			NonCombatVfxFx.cleanup_vfx_in(_shared_ms._god_drawer)
		_shared_ms._observer_drawer_open = false
		_shared_ms._job_kind = ""


func after() -> void:
	if _shared_ms != null and is_instance_valid(_shared_ms):
		if _shared_ms.turn != null:
			_shared_ms.turn.cancel_and_join()
		_shared_ms._reap_shutdown_jobs(true)
		if _shared_ms.get_parent() != null:
			_shared_ms.get_parent().remove_child(_shared_ms)
		_shared_ms.free()
		_shared_ms = null
	if _shared_session != null:
		_shared_session.shutdown()
		_shared_session = null
	super.after()


func _ensure_booted() -> Control:
	if _shared_ms != null and not _shared_ms._boot_completed:
		for _i in 4:
			await get_tree().process_frame
	return _shared_ms


static func _pick_living_npcs(s: GameSession, count: int = 3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_p in s.db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		if str(p.get("location_id", "")).strip_edges() == "":
			continue
		out.append(p)
		if out.size() >= count:
			break
	return out


static func _pick_sects_with_hq(s: GameSession, count: int = 2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var places_tbl: Dictionary = s.db.table_view("places")
	for raw_s in s.db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var sec: Dictionary = raw_s as Dictionary
		var hq_id: String = str(sec.get("hq_place_id", sec.get("seat_place_id", ""))).strip_edges()
		if hq_id == "" or not (places_tbl.get(hq_id) is Dictionary):
			continue
		var pl: Dictionary = places_tbl[hq_id] as Dictionary
		var t_arr: Array = Array(pl.get("tile", []))
		if t_arr.size() >= 2 and (int(t_arr[0]) != 0 or int(t_arr[1]) != 0):
			out.append(sec)
			if out.size() >= count:
				break
	return out


static func _find_hotspot_by_id(hotspots: Array, id_str: String) -> Dictionary:
	for h_v in hotspots:
		if h_v is Dictionary and str((h_v as Dictionary).get("id", "")) == id_str:
			return h_v as Dictionary
	return {}


static func _find_hotspot_by_arc(hotspots: Array, arc_id: String) -> Dictionary:
	for h_v in hotspots:
		if h_v is Dictionary and str((h_v as Dictionary).get("arc_id", "")) == arc_id:
			return h_v as Dictionary
	return {}


static func _count_hotspots_for_arc(hotspots: Array, arc_id: String) -> int:
	var n: int = 0
	for h_v in hotspots:
		if h_v is Dictionary and str((h_v as Dictionary).get("arc_id", "")) == arc_id:
			n += 1
	return n


static func _realm_power_contains_master(rp: Dictionary, pid: String) -> bool:
	for s_v in Array(rp.get("seats", [])):
		if s_v is Dictionary:
			for m_v in Array((s_v as Dictionary).get("top_masters", [])):
				if m_v is Dictionary and str((m_v as Dictionary).get("id", "")) == pid:
					return true
	var provs: Dictionary = Dictionary(rp.get("provinces", {}))
	for pk in provs:
		var pd: Dictionary = provs[pk] as Dictionary
		for m_v2 in Array(pd.get("top_masters", [])):
			if m_v2 is Dictionary and str((m_v2 as Dictionary).get("id", "")) == pid:
				return true
	return false


static func _collect_label_texts(root: Node) -> Array[String]:
	var out: Array[String] = []
	for lbl in root.find_children("*", "Label", true, false):
		out.append((lbl as Label).text)
	return out


func test_world_happenings_and_pulse_real_arc_and_sect_war_classification() -> void:
	var s: GameSession = track_session(GameSession.new(_make_gd(), null))
	var boot: Dictionary = s.new_game(43, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(boot.get("ok", false)), "isolated observer session booted")

	var npcs: Array[Dictionary] = _pick_living_npcs(s, 3)
	assert_true(npcs.size() >= 3, "session provides >= 3 living cultivators with locations")
	var pid_a: String = str(npcs[0]["id"])
	var pid_b: String = str(npcs[1]["id"])
	var pid_dead: String = str(npcs[2]["id"])
	var dead_name: String = str(npcs[2].get("name", pid_dead))
	var arc_place_id: String = str(npcs[0].get("location_id", ""))

	var sects: Array[Dictionary] = _pick_sects_with_hq(s, 2)
	assert_true(sects.size() >= 2, "session provides >= 2 sects with valid HQ tiles")
	var s1_id: String = str(sects[0]["id"])
	var s2_id: String = str(sects[1]["id"])
	var s1_name: String = str(sects[0].get("name", s1_id))
	var s2_name: String = str(sects[1].get("name", s2_id))
	var s1_hq_id: String = str(sects[0].get("hq_place_id", sects[0].get("seat_place_id", "")))
	var s1_hq_pl: Dictionary = s.db.peek_record("places", s1_hq_id)
	var s1_hq_tile := Vector2i(int(Array(s1_hq_pl["tile"])[0]), int(Array(s1_hq_pl["tile"])[1]))

	# 1. Inject real emergent arc record + exact duplicate (arc_id + stage) into world:w_npc_arcs.
	var spy: int = maxi(1, int(s.gd.cultivation_rules().get("seasons_per_year", 4)))
	var entered_abs: int = maxi(0, s.season_index() - 1)
	var expected_arc_year: int = int(entered_abs / spy)
	var expected_arc_season: int = posmod(entered_abs, spy)
	var arc_id: String = "arc_reg_vendetta_1"
	var arc_rec := {
		"arc_id": arc_id,
		"family": "blood_vendetta",
		"variant_id": "blood_vendetta_v1",
		"stage": 3,
		"stage_entered_season": entered_abs,
		"place_id": arc_place_id,
		"roles": {"lead_a": pid_a, "lead_b": pid_b},
		"last_event_id": "ev_arc_last_1",
	}
	var arcs_world: Dictionary = s.db.peek_record("world", "w_npc_arcs").duplicate(true)
	arcs_world["id"] = "w_npc_arcs"
	arcs_world["active"] = [arc_rec, arc_rec.duplicate(true)]
	s.db.put("world", arcs_world)

	# 2. Inject real sect_war (sect IDs in `people`, empty `sects` & `places`), sect_war_ended, and tribulation_death.
	var war_eid: String = s.db.add("events", {
		"year": s.year,
		"season": s.season,
		"type": "sect_war",
		"people": [s1_id, s2_id],
		"sects": [],
		"places": [],
		"text": "",
		"data": {
			"text_params": {"s1": s1_id, "s2": s2_id},
		},
	})
	var war_end_eid: String = s.db.add("events", {
		"year": s.year,
		"season": s.season,
		"type": "sect_war_ended",
		"people": [s1_id, s2_id],
		"sects": [],
		"places": [],
		"text": "",
		"data": {
			"outcome": "truce",
			"text_params": {"s1": s1_id, "s2": s2_id},
		},
	})
	var trib_eid: String = s.db.add("events", {
		"year": s.year,
		"season": s.season,
		"type": "tribulation_death",
		"people": [pid_dead],
		"sects": [],
		"places": [str(npcs[2].get("location_id", ""))],
		"text": "",
		"data": {
			"realm_index": 3,
			"legend": true,
			"step_id": "Nine-Heavens Lightning",
			"fatal_wave": 4,
			"text_params": {"a": pid_dead, "a_name": dead_name},
		},
	})
	s.state_revision += 1

	var wh: Dictionary = GameQuery.world_happenings_lens(s, 4)
	var hotspots: Array = Array(wh.get("hotspots", []))
	var counts: Dictionary = Dictionary(wh.get("counts", {}))

	# Verify emergent arc record fidelity & stable arc_id:stage deduplication.
	assert_eq(
		_count_hotspots_for_arc(hotspots, arc_id),
		1,
		"duplicate emergent arc entries with same arc_id:stage must dedupe to 1 hotspot"
	)
	var arc_h: Dictionary = _find_hotspot_by_arc(hotspots, arc_id)
	assert_false(arc_h.is_empty(), "emergent arc hotspot present in world_happenings_lens")
	assert_eq(str(arc_h.get("dedupe_key", "")), "%s:3" % arc_id, "dedupe_key follows stable arc_id:stage")
	assert_eq(str(arc_h.get("kind", "")), "arc_climax", "Stage 3 emergent arc classified as arc_climax")
	assert_eq(int(arc_h.get("year", -1)), expected_arc_year, "arc year derived from stage_entered_season")
	assert_eq(int(arc_h.get("season", -1)), expected_arc_season, "arc season derived from stage_entered_season")
	var arc_title: String = str(arc_h.get("title", "")).strip_edges()
	assert_true(
		arc_title != "" and arc_title != arc_id and arc_title != "blood_vendetta_v1",
		"emergent arc resolves evocative display title (got '%s')" % arc_title
	)

	# Verify sect_war event derives sect names & HQ tile cleanly despite empty sects/places.
	var war_h: Dictionary = _find_hotspot_by_id(hotspots, war_eid)
	assert_false(war_h.is_empty(), "sect_war event surfaced in world_happenings_lens")
	assert_eq(str(war_h.get("kind", "")), "battle", "sect_war classified as battle")
	assert_eq(war_h.get("tile", Vector2i.ZERO), s1_hq_tile, "sect_war derives HQ tile from sect IDs in people")
	assert_eq(str(war_h.get("place_id", "")), s1_hq_id, "sect_war derives HQ place_id cleanly")
	var war_text: String = "%s %s" % [str(war_h.get("title", "")), str(war_h.get("summary", ""))]
	assert_true(war_text.contains(s1_name), "sect_war summary/title derives attacker sect name '%s' (got '%s')" % [s1_name, war_text])
	assert_true(war_text.contains(s2_name), "sect_war summary/title derives defender sect name '%s' (got '%s')" % [s2_name, war_text])

	# Verify sect_war_ended is NOT classified as battle.
	var war_end_h: Dictionary = _find_hotspot_by_id(hotspots, war_end_eid)
	assert_true(war_end_h.is_empty(), "sect_war_ended must NOT be classified as a battle hotspot")

	# Verify tribulation_death is classified as legend_death and NOT breakthrough.
	var trib_h: Dictionary = _find_hotspot_by_id(hotspots, trib_eid)
	assert_false(trib_h.is_empty(), "tribulation_death surfaced in world_happenings_lens")
	assert_eq(str(trib_h.get("kind", "")), "legend_death", "tribulation_death classified as legend_death")
	assert_true(int(counts.get("deaths", 0)) >= 1, "tribulation_death increments deaths count")
	assert_eq(int(counts.get("breakthroughs", 0)), 0, "tribulation_death must NOT increment breakthroughs count")

	# Verify observer_world_pulse consumes the real arc & events consistently.
	var pulse: Dictionary = GameQuery.observer_world_pulse(s)
	assert_true(int(pulse.get("active_arcs_n", 0)) >= 1, "observer_world_pulse reports active_arcs_n >= 1")
	assert_true(int(pulse.get("climax_arcs_n", 0)) >= 1, "observer_world_pulse reports climax_arcs_n >= 1")
	assert_true(int(pulse.get("recent_deaths_n", 0)) >= 1, "observer_world_pulse reports recent_deaths_n >= 1")
	assert_false(
		_find_hotspot_by_arc(Array(pulse.get("highlights", [])), arc_id).is_empty(),
		"observer_world_pulse highlights include the active climax arc"
	)
	assert_false(
		_find_hotspot_by_id(Array(pulse.get("feed", [])), war_eid).is_empty(),
		"observer_world_pulse feed includes the sect_war battle event"
	)

	# Advancing stage updates stable dedupe_key to arc_id:4.
	var arc_s4: Dictionary = arc_rec.duplicate(true)
	arc_s4["stage"] = 4
	arcs_world["active"] = [arc_s4]
	s.db.put("world", arcs_world)
	s.state_revision += 1
	var wh_s4: Dictionary = GameQuery.world_happenings_lens(s, 4)
	var arc_h4: Dictionary = _find_hotspot_by_arc(Array(wh_s4.get("hotspots", [])), arc_id)
	assert_eq(str(arc_h4.get("dedupe_key", "")), "%s:4" % arc_id, "stage 4 updates dedupe_key to arc_id:4")


func test_mortal_fog_of_war_redaction_and_mode_locale_cache_invalidation() -> void:
	var s: GameSession = track_session(GameSession.new(_make_gd(), null))
	var boot: Dictionary = s.new_game(47, {"start_mode": "mortal"}, null, "mortal")
	assert_true(bool(boot.get("ok", false)), "mortal session booted cleanly")
	assert_false(s.is_observer_mode(), "mortal session is not observer mode")
	assert_false(s.is_sandbox_mode(), "mortal session starts outside sandbox mode")

	# Pick a distant place strictly outside Mortal fog-of-war knowledge.
	var hidden_place_id: String = ""
	var places_tbl: Dictionary = s.db.table_view("places")
	for raw_pl in places_tbl.values():
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		var pl_id: String = str(pl.get("id", "")).strip_edges()
		if pl_id == "" or pl_id == str(s.player.location_id):
			continue
		if s.knowledge != null and s.knowledge.places.has(pl_id):
			continue
		var t_arr: Array = Array(pl.get("tile", []))
		if t_arr.size() >= 2 and (int(t_arr[0]) != 0 or int(t_arr[1]) != 0):
			hidden_place_id = pl_id
			break
	assert_true(hidden_place_id != "", "found a hidden place outside Mortal Fog-of-War")

	# Plant an unrevealed apex master (Hoa Than, realm_index 4) and a hidden emergent arc at hidden_place_id.
	var secret_master_id: String = "p_fow_secret_master"
	var secret_rival_id: String = "p_fow_secret_rival"
	s.db.put("people", {
		"id": secret_master_id,
		"name": "Ẩn Thế Đại Năng",
		"alive": true,
		"is_beast": false,
		"realm_index": 4,
		"stage": 2,
		"age": 480.0,
		"location_id": hidden_place_id,
		"sect_id": "",
	})
	s.db.put("people", {
		"id": secret_rival_id,
		"name": "Huyền Minh Ma Đầu",
		"alive": true,
		"is_beast": false,
		"realm_index": 3,
		"stage": 1,
		"age": 310.0,
		"location_id": hidden_place_id,
		"sect_id": "",
	})
	var hidden_arc_id: String = "arc_fow_hidden_1"
	var arcs_world: Dictionary = s.db.peek_record("world", "w_npc_arcs").duplicate(true)
	arcs_world["id"] = "w_npc_arcs"
	arcs_world["active"] = [{
		"arc_id": hidden_arc_id,
		"family": "blood_vendetta",
		"variant_id": "blood_vendetta_v1",
		"stage": 4,
		"stage_entered_season": s.season_index(),
		"place_id": hidden_place_id,
		"roles": {"lead_a": secret_master_id, "lead_b": secret_rival_id},
	}]
	s.db.put("world", arcs_world)
	s.state_revision += 1

	# 1. Mortal Fog-of-War redaction: neither hidden arc nor unrevealed apex master leaks.
	var wh_mortal: Dictionary = GameQuery.world_happenings_lens(s, 4)
	assert_true(
		_find_hotspot_by_arc(Array(wh_mortal.get("hotspots", [])), hidden_arc_id).is_empty(),
		"Mortal Fog-of-War redacts hidden emergent arc from world_happenings_lens"
	)
	var rp_mortal: Dictionary = GameQuery.realm_power_lens(s)
	assert_false(
		_realm_power_contains_master(rp_mortal, secret_master_id),
		"Mortal Fog-of-War redacts unrevealed apex master from realm_power_lens"
	)

	# 2. Mode cache invalidation: latching sandbox mode without bumping state_revision invalidates both caches.
	var rev_before_mode: int = s.state_revision
	var obs_st: Dictionary = s.db.observer_state().duplicate(true)
	obs_st["id"] = GameSession.OBSERVER_STATE_RECORD_ID
	obs_st["sandbox_latched"] = true
	s.db.put("world", obs_st)
	assert_eq(s.state_revision, rev_before_mode, "state_revision unchanged before verifying mode cache key")
	assert_true(s.is_sandbox_mode(), "sandbox mode latched")

	var wh_omni: Dictionary = GameQuery.world_happenings_lens(s, 4)
	var arc_en: Dictionary = _find_hotspot_by_arc(Array(wh_omni.get("hotspots", [])), hidden_arc_id)
	assert_false(
		arc_en.is_empty(),
		"Mode flip invalidates world_happenings_lens cache and reveals omniscient arc"
	)
	var rp_omni: Dictionary = GameQuery.realm_power_lens(s)
	assert_true(
		_realm_power_contains_master(rp_omni, secret_master_id),
		"Mode flip invalidates realm_power_lens cache and reveals apex master"
	)

	# 3. Locale cache invalidation: switching EN -> VI without changing state_revision refreshes localized output.
	var sects: Array[Dictionary] = _pick_sects_with_hq(s, 2)
	assert_true(sects.size() >= 2, "sects available for locale cache check")
	var loc_eid: String = s.db.add("events", {
		"year": s.year,
		"season": s.season,
		"type": "tribulation_death",
		"people": [secret_master_id],
		"sects": [],
		"places": [hidden_place_id],
		"text": "",
		"data": {
			"realm_index": 4,
			"legend": true,
			"text_params": {"person": "Ẩn Thế Đại Năng"},
		},
	})
	var prev_provider: Object = GameQuery._active_l10n_provider(null)
	var en_loc: Loc = TestFixtures.shared_loc("en")
	en_loc.set_locale("en")
	HudReadouts.set_active_loc(en_loc)
	GameQuery.register_l10n_provider(en_loc)
	var rev_before_loc: int = s.state_revision
	var wh_en: Dictionary = GameQuery.world_happenings_lens(s, 4)
	var en_arc: Dictionary = _find_hotspot_by_arc(Array(wh_en.get("hotspots", [])), hidden_arc_id)
	var en_ev: Dictionary = _find_hotspot_by_id(Array(wh_en.get("hotspots", [])), loc_eid)

	var vi_loc: Loc = TestFixtures.shared_loc("vi")
	vi_loc.set_locale("vi")
	HudReadouts.set_active_loc(vi_loc)
	GameQuery.register_l10n_provider(vi_loc)
	assert_eq(s.state_revision, rev_before_loc, "state_revision unchanged across locale switch")
	var wh_vi: Dictionary = GameQuery.world_happenings_lens(s, 4)
	var vi_arc: Dictionary = _find_hotspot_by_arc(Array(wh_vi.get("hotspots", [])), hidden_arc_id)
	var vi_ev: Dictionary = _find_hotspot_by_id(Array(wh_vi.get("hotspots", [])), loc_eid)

	GameQuery.register_l10n_provider(prev_provider if prev_provider != null else en_loc)
	HudReadouts.set_active_loc(en_loc)

	var en_sig: String = "%s|%s|%s" % [str(en_arc.get("title", "")), str(en_arc.get("summary", "")), str(en_ev.get("summary", ""))]
	var vi_sig: String = "%s|%s|%s" % [str(vi_arc.get("title", "")), str(vi_arc.get("summary", "")), str(vi_ev.get("summary", ""))]
	assert_true(
		en_sig != vi_sig,
		"Locale switch EN -> VI must invalidate world_happenings_lens cache without revision bump (en='%s', vi='%s')" % [en_sig, vi_sig]
	)


func test_observer_world_pulse_dock_layout_subtitle_and_deep_link() -> void:
	var orig_win_sz: Vector2i = get_tree().root.size
	var dock: _ObserverWorldPulseDock = auto_free(_ObserverWorldPulseDock.new())
	add_child(dock)
	var en_loc: Loc = TestFixtures.shared_loc("en")
	en_loc.set_locale("en")
	dock.setup(en_loc)

	# Build a dense DTO with many highlights & feed items, including duplicate title/family and ev:-prefixed ids.
	var highlights: Array = [
		{
			"id": "arc:arc_sub_1:3",
			"arc_id": "arc_sub_1",
			"arc_family": "blood_vendetta",
			"kind": "arc_climax",
			"title": "Blood Vendetta",
			"summary": "Blood Vendetta",
			"place_id": "",
			"place_name": "",
			"stage": 0,
			"year": 1205,
			"season": 1,
		},
		{
			"id": "ev:e_story_dup",
			"event_id": "e_story_dup",
			"kind": "battle",
			"title": "Crimson Border Clash",
			"summary": "Crimson Border Clash",
			"place_id": "pl_border",
			"place_name": "Red Gorge",
			"tile": Vector2i(14, 22),
			"year": 1205,
			"season": 1,
		},
		{
			"id": "arc:arc_sub_3:2",
			"arc_id": "arc_sub_3",
			"arc_family": "prodigy_rivalry",
			"kind": "arc_active",
			"title": "Twin Peaks Rivalry",
			"summary": "Twin Peaks Rivalry",
			"place_id": "pl_peak",
			"place_name": "Cloud Peak",
			"stage": 2,
			"year": 1205,
			"season": 1,
		},
		{
			"id": "auc:a_1",
			"kind": "auction",
			"title": "Grand Pavilion Auction",
			"summary": "Grand Pavilion Auction",
			"place_id": "pl_pav",
			"place_name": "Lotus City",
			"year": 1205,
			"season": 1,
		},
	]
	var feed: Array = [
		{
			"id": "ev:e_raw_991",
			"event_id": "e_raw_991",
			"kind": "battle",
			"title": "Frontier Skirmish",
			"summary": "Frontier Skirmish broke out.",
			"place_id": "",
			"place_name": "",
			"actor_ids": [],
			"year": 1205,
			"season": 1,
		},
		{
			"id": "ev:e_prefixed_only_992",
			"kind": "relic",
			"title": "Ancient Seal Uncovered",
			"summary": "An ancient seal stirred.",
			"place_id": "",
			"place_name": "",
			"actor_ids": [],
			"year": 1205,
			"season": 1,
		},
	]
	for idx in 28:
		feed.append({
			"id": "ev:e_fill_%d" % idx,
			"event_id": "e_fill_%d" % idx,
			"kind": "battle",
			"title": "Clash %d" % idx,
			"summary": "Border clash #%d along the northern ridge." % idx,
			"place_id": "",
			"place_name": "",
			"actor_ids": [],
			"year": 1205,
			"season": 0,
		})

	var dto := {
		"year": 1205,
		"season": 1,
		"living_count": 320,
		"active_wars_n": 2,
		"active_arcs_n": 5,
		"climax_arcs_n": 2,
		"active_auctions_n": 1,
		"trade_volume_lt": 48500.0,
		"highlights": highlights,
		"feed": feed,
	}

	# 1. Verify layout bounds & collapsed tab contract at both 1280x720 and 1920x1080.
	for vp_target in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = vp_target
		dock.set_collapsed(true, false)
		dock.position = Vector2(float(vp_target.x) - dock.TAB_WIDTH - 12.0, 96.0)
		dock.size = Vector2(dock.TAB_WIDTH, dock.TAB_HEIGHT)
		dock.update_pulse(dto)
		await get_tree().process_frame

		var tab_panel: PanelContainer = dock.find_child("CollapsedPulseTab", true, false) as PanelContainer
		var tab_lbl: Label = dock.find_child("CollapsedPulseLabel", true, false) as Label
		assert_true(tab_panel != null and tab_panel.visible, "CollapsedPulseTab visible when collapsed at %s" % str(vp_target))
		assert_true(
			tab_panel.size.x >= 48.0,
			"CollapsedPulseTab width (%.1f) >= 48px at %s" % [tab_panel.size.x, str(vp_target)]
		)
		assert_eq(tab_lbl.text, "Pulse", "Collapsed EN tab label is short 'Pulse' at %s" % str(vp_target))

		# Expand dock with oversized initial height to prove clamping keeps bottom strictly inside viewport.
		dock.set_collapsed(false, false)
		dock.position = Vector2(float(vp_target.x) - dock.DOCK_WIDTH - 12.0, 90.0)
		dock.size = Vector2(dock.DOCK_WIDTH, float(vp_target.y) + 200.0)
		dock.update_pulse(dto)
		await get_tree().process_frame

		var exp_rect: Rect2 = dock.active_panel_rect()
		assert_true(
			exp_rect.position.y + exp_rect.size.y <= float(vp_target.y) + 0.5,
			"ExpandedPulsePanel bottom (%.1f) <= vp_h (%.1f) at %s" % [exp_rect.end.y, float(vp_target.y), str(vp_target)]
		)

	# 2. Verify VI / short-label resolution produces "Mạch" cleanly (both explicit short key and multi-word trim).
	var dom_short := TranslationDomain.new()
	var tr_short := Translation.new()
	tr_short.locale = "vi"
	tr_short.add_message("ui.pulse.tab_label_short", "Mạch")
	dom_short.add_translation(tr_short)
	var vi_short_loc := Loc.new({"enabled_locales": ["vi", "en"], "default_fallback_locale": "vi"}, dom_short, "", "")
	vi_short_loc._catalogs["vi"] = tr_short
	dock.setup(vi_short_loc)
	assert_eq(
		(dock.find_child("CollapsedPulseLabel", true, false) as Label).text,
		"Mạch",
		"Collapsed tab uses ui.pulse.tab_label_short ('Mạch')"
	)
	var dom_multi := TranslationDomain.new()
	var tr_multi := Translation.new()
	tr_multi.locale = "vi"
	tr_multi.add_message("ui.pulse.tab_label", "Mạch Thế Giới")
	dom_multi.add_translation(tr_multi)
	var vi_multi_loc := Loc.new({"enabled_locales": ["vi", "en"], "default_fallback_locale": "vi"}, dom_multi, "", "")
	vi_multi_loc._catalogs["vi"] = tr_multi
	dock.setup(vi_multi_loc)
	assert_eq(
		(dock.find_child("CollapsedPulseLabel", true, false) as Label).text,
		"Mạch",
		"Collapsed tab trims multi-word ui.pulse.tab_label to short first word ('Mạch')"
	)
	dock.setup(en_loc)

	# 3. Verify Stories to Watch subtitle NEVER repeats card title or family name.
	var arc_lines: Array[String] = dock._format_story_lines(highlights[0])
	assert_eq(arc_lines[0], "Blood Vendetta", "arc card title resolves family fallback")
	assert_eq(arc_lines[1], "", "arc card subtitle must NOT repeat identical family/title")
	var battle_lines: Array[String] = dock._format_story_lines(highlights[1])
	assert_eq(battle_lines[0], "Crimson Border Clash", "non-arc card title preserved")
	assert_eq(battle_lines[1], "Red Gorge", "non-arc subtitle drops duplicate summary equal to title")

	# 4. Verify Live World Feed entity click emits raw event_id (NEVER "ev:"-prefixed).
	var clicked: Array = []
	dock.entity_clicked.connect(func(kind: String, entity_id: String): clicked.append([kind, entity_id]))
	var open0: Button = dock.find_child("FeedOpenBtn_0", true, false) as Button
	var open1: Button = dock.find_child("FeedOpenBtn_1", true, false) as Button
	var click1: Button = dock.find_child("FeedClickBtn_1", true, false) as Button
	assert_true(open0 != null and open1 != null and click1 != null, "Feed action buttons mounted")
	open0.pressed.emit()
	open1.pressed.emit()
	click1.pressed.emit()
	assert_eq(
		clicked,
		[["event", "e_raw_991"], ["event", "e_prefixed_only_992"], ["event", "e_prefixed_only_992"]],
		"Feed entity_clicked emits raw event_id without 'ev:' prefix"
	)

	get_tree().root.size = orig_win_sz


func test_observer_watchlist_popover_and_spotlight_strip_zero_overlap_and_dedupe() -> void:
	var ms: Control = await _ensure_booted()
	var orig_win_sz: Vector2i = get_tree().root.size

	var spotlights: Array = []
	for i in 4:
		spotlights.append({
			"pid": "sp_%d" % i,
			"name": "Prodigy %d" % i,
			"alive": true,
			"realm_index": 2,
			"realm_label": "Kết Đan 1",
			"sect_name": "Thanh Vân Tông",
			"place_id": "pl_%d" % i,
			"place_name": "Vân Phong %d" % i,
			"goal_label": "Seeking Nascent Breakthrough %d" % i,
		})
	var watchlist_dto := {
		"watchlist_npcs": [
			{
				"id": "npc_dedupe_same",
				"name": "Lâm Thanh",
				"alive": true,
				"realm_index": 2,
				"realm_label": "Kết Đan 2",
				"sect_name": "Thanh Vân Tông",
				"place_name": "Thanh Vân Tông",
				"star_level": 2,
			},
			{
				"id": "npc_dedupe_diff",
				"name": "Tô Mặc",
				"alive": true,
				"realm_index": 1,
				"realm_label": "Trúc Cơ 3",
				"sect_name": "Thanh Vân Tông",
				"place_name": "Lạc Hà Thành",
				"star_level": 1,
			},
		],
		"ones_to_watch": [
			{
				"id": "ones_same",
				"name": "Hàn Lập",
				"alive": true,
				"realm_index": 3,
				"realm_label": "Nguyên Anh 1",
				"sect_name": "Lạc Vân Tông",
				"place_name": "Lạc Vân Tông",
			},
		],
		"watchlist_sects": [],
		"watchlist_arcs": [],
		"memorials": [],
	}
	for extra_i in 12:
		(watchlist_dto["watchlist_npcs"] as Array).append({
			"id": "npc_pad_%d" % extra_i,
			"name": "Disciple %d" % extra_i,
			"alive": true,
			"realm_index": 1,
			"realm_label": "Trúc Cơ 1",
			"sect_name": "Sect %d" % extra_i,
			"place_name": "Town %d" % extra_i,
			"star_level": 1,
		})

	var pop: _ObserverWatchlistPopover = ms._observer_watchlist_popover as _ObserverWatchlistPopover
	var sp: _ObserverSpotlightStrip = ms._observer_spotlight_strip as _ObserverSpotlightStrip
	assert_true(pop != null and sp != null, "Watchlist popover and Spotlight strip mounted on MapScreen")

	for vp_target in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_tree().root.size = vp_target
		ms.size = Vector2(vp_target)
		ms._map.size = Vector2(vp_target)
		sp.refresh(spotlights, "")
		pop.refresh(watchlist_dto)
		if not ms._is_watchlist_popover_open():
			ms._toggle_observer_watchlist()
		ms._layout_observer_hud()
		await get_tree().process_frame
		await get_tree().process_frame
		pop.call(&"_clamp_to_viewport_above_toolbar")
		await get_tree().process_frame

		var pop_rect := Rect2(Vector2(pop.position), Vector2(pop.size))
		var z4_rect: Rect2 = ms._z4.get_global_rect() if (ms._z4 != null and ms._z4.is_visible_in_tree()) else Rect2()
		var sp_rect: Rect2 = sp.get_global_rect() if sp.is_visible_in_tree() else Rect2()

		assert_true(pop.visible and pop_rect.size.x > 100.0 and pop_rect.size.y > 100.0, "Watchlist popover visible at %s" % str(vp_target))
		assert_true(sp.is_visible_in_tree() and sp_rect.size.x > 100.0, "Spotlight strip visible at %s" % str(vp_target))
		if z4_rect.size.x > 0.5 and z4_rect.size.y > 0.5:
			assert_false(
				pop_rect.intersects(z4_rect, false),
				"WatchlistPopover %s must have 0 overlap with Z4BottomToolbar %s at %s" % [str(pop_rect), str(z4_rect), str(vp_target)]
			)
		assert_false(
			pop_rect.intersects(sp_rect, false),
			"WatchlistPopover %s must have 0 overlap with ObserverSpotlightStrip %s at %s" % [str(pop_rect), str(sp_rect), str(vp_target)]
		)

		var cards_grid: GridContainer = sp.find_child("SpotlightGrid", true, false) as GridContainer
		var peek_btn: Button = sp.find_child("BtnSpotlightPeekToggle", true, false) as Button
		if vp_target.x >= 1600:
			assert_eq(cards_grid.get_child_count(), 4, "1080p ObserverSpotlightStrip renders all 4 spotlight cards")
			assert_false(peek_btn.visible, "1080p ObserverSpotlightStrip hides compact peek toggle")
			for gi in 4:
				var glbl: Label = sp.find_child("SpotlightGoal_sp_%d" % gi, true, false) as Label
				assert_true(glbl != null, "1080p Spotlight card %d renders goal_label micro-line" % gi)
				assert_eq(glbl.text, "Seeking Nascent Breakthrough %d" % gi, "1080p Spotlight card %d goal_label matches" % gi)
		else:
			assert_eq(cards_grid.get_child_count(), 2, "720p ObserverSpotlightStrip defaults to compact 2-card peek")
			assert_true(peek_btn.visible, "720p ObserverSpotlightStrip shows compact peek '+2' toggle")
			assert_eq(peek_btn.text, "+2", "720p peek button reports '+2' remaining spotlights")
			var glbl0: Label = sp.find_child("SpotlightGoal_sp_0", true, false) as Label
			assert_true(glbl0 != null, "720p peek card renders goal_label micro-line")

	# Verify equal Sect · Place deduplication in Watchlist Cultivators tab & Ones to Watch tab.
	var same_card: Node = pop.find_child("NpcRow_npc_dedupe_same", true, false)
	var diff_card: Node = pop.find_child("NpcRow_npc_dedupe_diff", true, false)
	assert_true(same_card != null and diff_card != null, "Watchlist cultivator rows built")
	var same_txt: String = "\n".join(_collect_label_texts(same_card))
	var diff_txt: String = "\n".join(_collect_label_texts(diff_card))
	assert_false(
		same_txt.contains("Thanh Vân Tông · Thanh Vân Tông"),
		"Watchlist Cultivators deduplicates equal Sect · Place (got '%s')" % same_txt
	)
	assert_true(
		same_txt.contains("Core Formation 2 · Thanh Vân Tông"),
		"Watchlist Cultivators keeps single Sect label when Place matches (got '%s')" % same_txt
	)
	assert_true(
		diff_txt.contains("Thanh Vân Tông · Lạc Hà Thành"),
		"Watchlist Cultivators keeps distinct Sect · Place (got '%s')" % diff_txt
	)

	var ones_tab_btn: Button = pop.find_child("Tab_ones_to_watch", true, false) as Button
	assert_true(ones_tab_btn != null, "Ones to Watch tab exists")
	ones_tab_btn.pressed.emit()
	var ones_card: Node = pop.find_child("OnesRow_ones_same", true, false)
	assert_true(ones_card != null, "Ones to Watch card rendered")
	var ones_txt: String = "\n".join(_collect_label_texts(ones_card))
	assert_false(
		ones_txt.contains("Lạc Vân Tông · Lạc Vân Tông"),
		"Watchlist Ones to Watch deduplicates equal Sect · Place (got '%s')" % ones_txt
	)

	pop.hide()
	get_tree().root.size = orig_win_sz


func test_alive_layer_count_badge_suppression_and_map_view_overlay_guardrails() -> void:
	# 1. AliveLayer suppresses "0" / 0 / "" / "1" count badges (05 Live Dramas regression guard).
	for suppressed in ["0", 0, 0.0, "", "  ", "1", 1, 1.0, null]:
		assert_eq(
			AliveLayer._clean_count_badge_text(suppressed),
			"",
			"AliveLayer._clean_count_badge_text(%s) must suppress badge" % str(suppressed)
		)
	assert_eq(AliveLayer._clean_count_badge_text(2), "2", "count badge preserves 2")
	assert_eq(AliveLayer._clean_count_badge_text("5"), "5", "count badge preserves '5'")

	for badge_zero in ["0", 0, 0.0, "", null]:
		assert_eq(
			AliveLayer._clean_badge_text(badge_zero),
			"",
			"AliveLayer._clean_badge_text(%s) must suppress zero/empty badge" % str(badge_zero)
		)
	assert_eq(AliveLayer._clean_badge_text("3 NA"), "3 NA", "text badge preserves non-zero label")

	# 2. MapView treats Vector2i.ZERO as missing overlay tile and preserves "weight" priority order.
	assert_eq(
		MapView._coerce_overlay_tile_vec2(Vector2i.ZERO),
		Vector2(-1.0, -1.0),
		"MapView treats Vector2i.ZERO as missing overlay tile"
	)
	assert_eq(
		MapView._coerce_overlay_tile_vec2(Vector2.ZERO),
		Vector2(-1.0, -1.0),
		"MapView treats Vector2.ZERO as missing overlay tile"
	)
	assert_eq(
		MapView._coerce_overlay_tile_vec2([0, 0]),
		Vector2(-1.0, -1.0),
		"MapView treats [0, 0] as missing overlay tile"
	)
	assert_eq(
		MapView._coerce_overlay_tile_vec2(Vector2i(10, 12)),
		Vector2(10.5, 12.5),
		"MapView preserves valid non-zero tile center"
	)

	var gd: GameData = _make_gd()
	var cfg: Dictionary = Dictionary(gd.file("ui_hud").get("greybox", {})).duplicate(true)
	var mv: MapView = auto_free(MapView.new())
	mv.size = Vector2(1280, 720)
	mv.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	add_child(mv)
	mv.zoom_fit()
	mv._process(1.0)

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var gw: int = maxi(40, grid.width)
	var gh: int = maxi(40, grid.height)
	var t_low := Vector2i(int(gw * 0.22), int(gh * 0.30))
	var t_high := Vector2i(int(gw * 0.50), int(gh * 0.50))
	var t_mid := Vector2i(int(gw * 0.78), int(gh * 0.70))
	mv.set_world_happenings([
		{"id": "h_zero", "kind": "battle", "tile": Vector2i.ZERO, "weight": 999.0},
		{"id": "h_low", "kind": "auction", "tile": t_low, "weight": 40.0},
		{"id": "h_high", "kind": "arc_climax", "tile": t_high, "weight": 95.0},
		{"id": "h_mid", "kind": "battle", "tile": t_mid, "weight": 70.0},
	], true)

	var prep: Array = mv._prepared_happenings
	assert_eq(prep.size(), 3, "Vector2i.ZERO happening is excluded; 3 valid happenings remain")
	assert_eq(str((prep[0] as Dictionary).get("id", "")), "h_high", "highest weight (95) placed first")
	assert_eq(str((prep[1] as Dictionary).get("id", "")), "h_mid", "middle weight (70) placed second")
	assert_eq(str((prep[2] as Dictionary).get("id", "")), "h_low", "lowest weight (40) placed third")


func test_rankings_lazy_portrait_god_mode_medallion_busy_guard_and_news_window_250_cap() -> void:
	# 1. RankingsWindow lazy portrait resolution past rank 100 returns valid non-placeholder texture.
	var rows: Array = []
	for i in 120:
		var rk: int = i + 1
		rows.append({
			"rank": rk,
			"id": "rk_p_%d" % rk,
			"name": "Cultivator %d" % rk,
			"sect": "",
			"stage": "Trúc Cơ Sơ kỳ",
			"realm": "Trúc Cơ",
			"realm_index": 1,
			"rating": 3000.0 - float(rk),
			"base": 3000.0 - float(rk),
			"offset": 0.0,
			"power": 5000 - rk * 5,
			"state": "rated",
			"n": 3,
			"age": 32.0,
			"you": false,
			"portrait": {},
		})
	var rk_win: RankingsWindow = auto_free(RankingsWindow.new())
	rk_win.cfg = {"rankings": {"top_rows": 5, "around": 2}}
	rk_win.realm_names = ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]
	rk_win.portrait_reader = func(pid: String) -> Dictionary:
		return {
			"id": pid,
			"cast": "",
			"sex": "f" if pid.ends_with("5") else "m",
			"look": "prime",
			"dress": "loose",
			"tier": "low",
			"alive": true,
			"realm": 1,
			"age": 32,
		}
	add_child(rk_win)
	rk_win.show_view({
		"on": true,
		"which": "1",
		"title": "Trúc Cơ",
		"total": 120,
		"player_rank": 0,
		"player_realm": -1,
		"observer_mode": true,
		"rows": rows,
	}, "", false)

	# Search for rank 105 (past top-100 portrait cutoff) and verify its medallion has a real portrait texture.
	rk_win._search.text = "Cultivator 105"
	rk_win._on_search(rk_win._search.text)
	var row105: Control = rk_win.row_of_rank(105)
	assert_true(row105 != null, "Rank 105 row materialized via search")
	var med105: TextureRect = row105.find_child("RowPortraitMedallion", true, false) as TextureRect
	assert_true(med105 != null, "Rank 105 row renders RowPortraitMedallion")
	assert_true(med105.texture != null, "Rank 105 lazy portrait texture is non-null")
	assert_false(
		med105.texture == PlaceholderArt.texture() or bool(med105.get_meta("placeholder", false)),
		"Rank 105 lazy portrait must NEVER fall back to magenta PLACEHOLDER"
	)

	# Also verify fallback lazy portrait resolution past rank 100 when portrait_reader is unset.
	var rk_win_fb: RankingsWindow = auto_free(RankingsWindow.new())
	rk_win_fb.cfg = {"rankings": {"top_rows": 5, "around": 2}}
	rk_win_fb.realm_names = rk_win.realm_names
	add_child(rk_win_fb)
	rk_win_fb.show_view({
		"on": true,
		"which": "1",
		"title": "Trúc Cơ",
		"total": 120,
		"player_rank": 0,
		"player_realm": -1,
		"observer_mode": true,
		"rows": rows,
	}, "", false)
	rk_win_fb._search.text = "Cultivator 115"
	rk_win_fb._on_search(rk_win_fb._search.text)
	var row115: Control = rk_win_fb.row_of_rank(115)
	assert_true(row115 != null, "Rank 115 row materialized via fallback search")
	var med115: TextureRect = row115.find_child("RowPortraitMedallion", true, false) as TextureRect
	assert_true(
		med115 != null and med115.texture != null and med115.texture != PlaceholderArt.texture() and not bool(med115.get_meta("placeholder", false)),
		"Rank 115 fallback lazy portrait returns real non-placeholder texture"
	)

	# 2. GodModeDrawer Illustrated.medallion passes faded = false & realm_idx cleanly + _busy suppresses queries.
	var npcs: Array[Dictionary] = _pick_living_npcs(_shared_session, 3)
	assert_true(npcs.size() >= 3, "shared observer session has >= 3 living cultivators")
	var target_pid: String = str(npcs[0]["id"])
	var fighter_b_pid: String = str(npcs[1]["id"])
	var other_pid: String = str(npcs[2]["id"])
	var expected_ridx: int = clampi(int(npcs[0].get("realm_index", 0)), 0, Illustrated.REALM_RING_COLORS.size() - 1)
	var expected_b_ridx: int = clampi(int(npcs[1].get("realm_index", 0)), 0, Illustrated.REALM_RING_COLORS.size() - 1)

	var drawer: _GodModeDrawer = auto_free(_GodModeDrawer.new())
	add_child(drawer)
	drawer.setup(_shared_session, TestFixtures.shared_loc("en"))
	drawer.open_for_target(_GodModeDrawer.TAB_SCULPT, "npc", target_pid)
	var sculpt_med: TextureRect = drawer.find_child("SculptTargetPortraitCard_Portrait", true, false) as TextureRect
	assert_true(sculpt_med != null, "GodModeDrawer Sculpt target portrait medallion mounted")
	if sculpt_med != null:
		var sculpt_mat: ShaderMaterial = sculpt_med.material as ShaderMaterial
		assert_true(sculpt_mat != null, "Sculpt portrait medallion carries round ShaderMaterial")
		if sculpt_mat != null:
			assert_near(float(sculpt_mat.get_shader_parameter("fade")), 0.0, 0.001, "Sculpt medallion passes faded = false (fade == 0.0)")
			assert_eq(sculpt_mat.get_shader_parameter("ring"), Illustrated.realm_ring_color(expected_ridx), "Sculpt medallion ring matches realm_idx")
		assert_eq(int(sculpt_med.get_meta("realm_ring_index", -1)), expected_ridx, "Sculpt medallion passes target realm_idx cleanly")

	# Verify Weave duel medallions also pass faded = false and respective realm_idx.
	drawer._fighter_a_id = target_pid
	drawer._fighter_b_id = fighter_b_pid
	drawer.open_for_target(_GodModeDrawer.TAB_WEAVE, "npc", target_pid)
	var med_a: TextureRect = drawer.find_child("FighterAPortrait", true, false) as TextureRect
	var med_b: TextureRect = drawer.find_child("FighterBPortrait", true, false) as TextureRect
	assert_true(med_a != null and med_b != null, "Weave duel fighter medallions mounted")
	if med_a != null and med_b != null:
		assert_near(float((med_a.material as ShaderMaterial).get_shader_parameter("fade")), 0.0, 0.001, "FighterA medallion faded = false")
		assert_near(float((med_b.material as ShaderMaterial).get_shader_parameter("fade")), 0.0, 0.001, "FighterB medallion faded = false")
		assert_eq(int(med_a.get_meta("realm_ring_index", -1)), expected_ridx, "FighterA medallion realm_idx matches")
		assert_eq(int(med_b.get_meta("realm_ring_index", -1)), expected_b_ridx, "FighterB medallion realm_idx matches")

	# Verify _busy guard suppresses queries while busy and defers refresh cleanly.
	drawer._target_person_cache.clear()
	drawer._cached_revision = -1
	drawer._npc_candidates_rev = -1
	drawer._event_candidates_rev = -1
	drawer.set_busy(true)
	drawer.refresh_from_session(_shared_session)
	var busy_person: Dictionary = drawer._person_summary(other_pid)
	drawer._ensure_npc_candidates_loaded()
	drawer._ensure_event_candidates_loaded()
	assert_true(drawer._deferred_refresh, "refresh_from_session defers while _busy == true")
	assert_true(busy_person.is_empty(), "_person_summary suppresses GameQuery while _busy == true")
	assert_true(drawer._target_person_cache.is_empty(), "zero person queries cached while _busy == true")
	assert_eq(drawer._cached_revision, -1, "_refresh_session_caches suppressed while _busy == true")
	assert_eq(drawer._npc_candidates_rev, -1, "_ensure_npc_candidates_loaded suppressed while _busy == true")
	assert_eq(drawer._event_candidates_rev, -1, "_ensure_event_candidates_loaded suppressed while _busy == true")
	drawer.set_busy(false)
	assert_false(drawer._deferred_refresh, "clearing _busy executes deferred refresh")
	assert_eq(drawer._cached_revision, _shared_session.get_state_revision(), "caches hydrated cleanly after unbusy")
	NonCombatVfxFx.cleanup_vfx_in(drawer)

	# 3. NewsWindow & MapWindowRouter receive up to 250 items (NOT truncated to 40).
	var ns: GameSession = track_session(GameSession.new(_make_gd(), null))
	var nboot: Dictionary = ns.new_game(53, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(nboot.get("ok", false)), "news test session booted")
	for ev_i in 260:
		ns.db.add("events", {
			"year": ns.year,
			"season": ns.season,
			"type": "world_news",
			"people": [],
			"sects": [],
			"places": [],
			"text": "Continental chronicle entry #%d" % ev_i,
			"data": {"newsworthy": true},
		})
	ns.state_revision += 1

	var news_dto: Dictionary = _WindowRouter.read_window("news", "", {"session": ns})
	var news_items: Array = Array(news_dto.get("news", []))
	assert_eq(int(news_dto.get("limit", 0)), 250, "MapWindowRouter news limit is 250")
	assert_eq(news_items.size(), 250, "NewsWindow receives full 250 items (not truncated to 40)")
	assert_true(int(news_dto.get("total_count", 0)) >= 260, "total_count reports full chronicle count >= 260")

	var nw: _NewsWindow = auto_free(_NewsWindow.new())
	add_child(nw)
	nw.show_view(news_dto, "", false)
	assert_eq(nw.total_pages(), 13, "NewsWindow paginates 250 items into ceil(250/20) == 13 pages")
	nw.select_page(12)
	assert_eq(nw.active_page(), 12, "NewsWindow navigates cleanly to page 13 (index 12)")
