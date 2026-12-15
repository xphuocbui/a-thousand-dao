extends DaoTestSuite
## Dedicated Story 3.3 (`EPIC-OG-03`) UI Contract Suite:
## 1. `MapView` Traveler Overlay (`set_travelers`, `>= 32x32` hit rects, `AliveLayer.traveler_trail_count()`
##    strict Mortal Redaction, Cluster Picker Popover inspection / selection / close, and `"off"` clear).
## 2. `ProvinceWindow` collapsible `Incoming Travelers (N)` (Observer empty collapsed -> expanded empty label,
##    Observer populated expanded with names/origins/ETAs + `open_requested("person", pid, "")`, Mortal empty hidden).
## 3. `CharacterWindow` `Current Ambition & Route` inset (visible Observer readout with header, prominence pills
##    `Prominent`/`Notable`/`Ordinary`, goal, route/ETA, and `[Locate]` emitting `observer_locate_requested(pid)`;
##    veiled Mortal readout rendering ONLY `ui.char.ambition_veiled` with zero leakage).
## 4. `MapScreen` Z4 `MapTravelersFilterBtn` cycle (`off -> watched -> arc_leads -> elites -> off`), separate
##    per-mode (`observer` vs `mortal`) frontend save-block persistence, and canonical `Esc` Step 7 priority
##    closing an open Cluster Picker Popover before windows or Game Menu.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _SaveCoord := preload("res://src/ui/greybox/map_save_coordinator.gd")

static var _headless_gd_cached: GameData = null
static var _map_proto_snap: Dictionary = {}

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


static func _make_en_loc() -> Loc:
	var loc := Loc.new(
		{
			"enabled_locales": ["en"],
			"default_fallback_locale": "en",
			"strict_missing_markers": true,
		},
		TranslationDomain.new()
	)
	loc.set_locale("en")
	return loc


static func _key_ev(
	key: Key, ctrl: bool = false, alt: bool = false, meta: bool = false, shift: bool = false
) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = key
	ev.physical_keycode = key
	ev.ctrl_pressed = ctrl
	ev.alt_pressed = alt
	ev.meta_pressed = meta
	ev.shift_pressed = shift
	return ev


static func _ensure_map_proto_snap() -> Dictionary:
	if not _map_proto_snap.is_empty():
		return _map_proto_snap
	var gd: GameData = TestFixtures.small_game_data()
	var cfg: Dictionary = Dictionary(gd.file("ui_hud").get("greybox", {})).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
		cfg[k] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var proto := MapView.new()
	proto.size = Vector2(1280, 720)
	proto.setup(grid, cfg, 4.0)
	_map_proto_snap = {
		"grid": grid,
		"place_radius": proto._place_radius,
		"region_factor": proto._region_factor,
		"zcfg": proto._zcfg,
		"rank_scale": proto._rank_scale,
		"rank_alpha": proto._rank_alpha,
		"grid_size": proto._grid_size,
		"regn": proto._regn,
		"texture": proto._texture,
		"place_art_on_map": proto._place_art_on_map,
		"symbols": proto._symbols,
		"symbol_px": proto._symbol_px,
		"symbol_grow": proto._symbol_grow,
		"places_dir": proto._places_dir,
		"backdrop_far": proto._backdrop_far,
		"backdrop_near": proto._backdrop_near,
	}
	proto.free()
	return _map_proto_snap


func _make_map_view(loc: Loc, with_alive: bool = true) -> MapView:
	var snap: Dictionary = _ensure_map_proto_snap()
	var v: MapView = auto_free(MapView.new())
	v.loc = loc
	v.size = Vector2(1280, 720)
	v._place_radius = float(snap["place_radius"])
	v._region_factor = float(snap["region_factor"])
	v._zcfg = snap["zcfg"] as Dictionary
	v._rank_scale = snap["rank_scale"] as Array
	v._rank_alpha = snap["rank_alpha"] as Array
	v._grid = snap["grid"] as ContinentGrid
	v._grid_size = snap["grid_size"] as Vector2i
	v._center = Vector2(v._grid_size) * 0.5
	v._regn = snap["regn"] as PackedInt32Array
	v._texture = snap["texture"] as ImageTexture
	v._place_art_on_map = bool(snap["place_art_on_map"])
	v._symbols = (snap["symbols"] as Dictionary).duplicate()
	v._symbol_px = (snap["symbol_px"] as Dictionary).duplicate()
	v._symbol_grow = float(snap["symbol_grow"])
	v._places_dir = str(snap["places_dir"])
	v._backdrop_far = snap["backdrop_far"] as Color
	v._backdrop_near = snap["backdrop_near"] as Color
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	v._px = 0.0
	v._places_ver = 1
	v._bubbles_ver = 1
	v._gp_ver = 1
	add_child(v)
	v._relayout()
	if with_alive:
		v._load_alive({"enabled": true})
	return v


static func _collect_all_text(root: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if root == null or not is_instance_valid(root):
		return ""
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is Label:
			var lt: String = (cur as Label).text
			if lt != "":
				parts.append(lt)
		elif cur is Button:
			var bt: String = (cur as Button).text
			if bt != "":
				parts.append(bt)
		elif cur is RichTextLabel:
			var rt: String = (cur as RichTextLabel).get_parsed_text()
			if rt == "":
				rt = (cur as RichTextLabel).text
			if rt != "":
				parts.append(rt)
		for child in cur.get_children():
			stack.append(child)
	return "\n".join(parts)


static func _traveler_row(
	pid: String,
	name_s: String,
	agency_visible: bool,
	origin_pos: Vector2,
	step_pos: Vector2,
	dest_pos: Vector2,
	dest_name: String,
	eta_seasons: int,
	goal_label: String,
	watched: bool = true,
	is_arc_lead: bool = false,
	is_elite: bool = false
) -> Dictionary:
	return {
		"pid": pid,
		"name": name_s,
		"realm_index": 3,
		"realm_name": "Kim Đan",
		"sect_id": "s_tung_dao",
		"sect_name": "Tùng Đào Cung",
		"origin_id": "pl_orig_" + pid,
		"origin_name": "Origin_" + pid,
		"dest_id": "pl_dest_" + pid,
		"dest_name": dest_name,
		"route_step_id": "pl_step_" + pid,
		"step_name": "Step_" + pid,
		"eta_seasons": eta_seasons,
		"total_seasons": maxi(eta_seasons, 2),
		"goal_id": "goal_" + pid,
		"goal_label": goal_label,
		"hook_kind": "travel",
		"tier": 0 if is_elite else 1,
		"watched": watched,
		"is_arc_lead": is_arc_lead,
		"is_elite": is_elite,
		"agency_visible": agency_visible,
		"visibility_reason": "observer" if agency_visible else "hidden",
		"waypoints": [],
		"origin_pos": origin_pos,
		"step_pos": step_pos,
		"dest_pos": dest_pos,
	}


static func _province_fixture(observer_mode: bool, incoming: Array) -> Dictionary:
	return {
		"id": 42,
		"key": "prov_agency_test",
		"region": 2,
		"kind": "settlement",
		"seat_kind": "city",
		"seat_place": null,
		"name": "Thanh Vân Thành",
		"name_han": "青雲城",
		"gloss": "Azure Cloud City",
		"lore": "A bustling trade city at the crossroads.",
		"tiles": 85,
		"centre": [120, 90],
		"land": {"grassland": 0.8, "temperate_forest": 0.2},
		"river_tiles": 3,
		"road_tiles": 5,
		"coast": false,
		"elev_mean": 110.0,
		"elev_max": 260.0,
		"region_name": "Thanh Vực",
		"holder_name": "Tùng Đào Cung",
		"place_ids": {"10": "pl_city"},
		"art_order": [-1],
		"observer_mode": observer_mode,
		"incoming_travelers": incoming,
		"places": [
			{"id": 10, "name": "Thanh Vân Thành", "name_han": "青雲城", "kind": "city", "new": false}
		],
		"stats": {
			"population": 5.2,
			"capacity": 6.0,
			"production": {"herb1": 220.0},
			"own_output": {"herb1": 200.0},
			"main_good": "herb1",
			"secondary_goods": [],
			"buildings": [{"kind": "road", "name": "Road", "level": 1}],
			"slots": 3,
			"infrastructure": 500,
			"infra_old": 0,
			"usage": 300,
			"access": 1.0,
			"development": 6,
		},
	}


static func _character_npc_fixture(
	pid: String, name_s: String, observer_mode: bool, agency_readout: Dictionary
) -> Dictionary:
	return {
		"id": pid,
		"name": name_s,
		"alive": true,
		"is_player": false,
		"observer_mode": observer_mode,
		"realm_label": "Kim Đan Trung kỳ",
		"level": 6,
		"layer": 2,
		"sect": "Tùng Đào Cung",
		"rank": "Trưởng lão",
		"age": 84.0,
		"lifespan": 300.0,
		"power": 3200,
		"provisional": false,
		"cultivation": {
			"tu_vi": 420.0,
			"requirement": 1000.0,
			"rate": 18.0,
			"seasons_to_next": 10,
			"held": false,
			"top": false,
			"bottleneck": {},
		},
		"roots": {
			"tier": "Song linh căn",
			"speed": 1.3,
			"elements": [{"id": "moc", "name": "Mộc", "purity": 74.0, "grade": "Thượng phẩm", "role": "growth"}],
			"variants": [],
		},
		"talents": [{"id": "can_cot", "name": "Căn cốt", "value": 68.0, "grade": "Thượng", "bonus": 3}],
		"vitals": [{"key": "health", "label": "Health", "value": 100.0, "max": 100.0}],
		"combat": [{"key": "block", "label": "Block", "value": 0.15}],
		"slots": [],
		"known": [],
		"speed_label": "wood = x1.00",
		"gear": [],
		"crafts": [],
		"dao_do": {"open": 2, "unspent": 0},
		"fate": {"origin": "Nội môn đệ tử", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"breakdowns": {
			"rate": {"total": 18.0, "lines": ["rate = 18"]},
			"lifespan": {"total": 300.0, "lines": ["lifespan = 300"]},
		},
		"agency_readout": agency_readout,
		"person": {
			"met": true,
			"attitude": 10,
			"band": "neutral",
			"place": "Tùng Hạ Thị",
			"place_id": "pl_origin",
			"here": false,
			"home": "Tùng Hạ Thị",
			"archetype": "Kiếm tu",
			"is_beast": false,
			"ties": [],
			"history": [],
			"verbs": {
				"interactions_used": 0,
				"interactions_max": 2,
				"season_time_used": 0.0,
				"season_time_left": 1.0,
				"focus_yield_pct": 100,
				"player_stones": 100,
				"npc_stones": 100,
				"open_loans": [],
				"flags": [],
				"groups": [],
			},
		},
	}


func before() -> void:
	super.before()
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null)
	var r: Dictionary = s.new_game(33, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly for Story 3.3 UI tests")
	assert_true(s.is_observer_mode(), "shared session is in Observer Mode")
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
		_shared_ms.session = _shared_session
		if _shared_ms.turn != null:
			_shared_ms.turn.stop_observer()
			_shared_ms.turn.resolving = false
			_shared_ms.turn.observer_query_pending = false
		if _shared_ms._menu != null and _shared_ms._menu.visible:
			_shared_ms._menu.close_menu()
		if _shared_ms._win != null:
			_shared_ms._win.close_panel()
		if _shared_ms._places != null:
			_shared_ms._places.close_panel()
		if _shared_ms._panel != null:
			_shared_ms._panel.close_panel()
		if _shared_ms._world_legends_win != null and _shared_ms._world_legends_win.has_method(&"close_window"):
			_shared_ms._world_legends_win.call(&"close_window")
		if _shared_ms._observer_watchlist_popover != null:
			if _shared_ms._observer_watchlist_popover is Popup:
				(_shared_ms._observer_watchlist_popover as Popup).hide()
			elif _shared_ms._observer_watchlist_popover is Control:
				(_shared_ms._observer_watchlist_popover as Control).visible = false
		if _shared_ms._season_pause_banner != null and _shared_ms._season_pause_banner.has_method(&"hide_banner"):
			_shared_ms._season_pause_banner.call(&"hide_banner")
		_shared_ms._close_sandbox_consent_modal(true)
		if _shared_ms._journal_win != null and _shared_ms._journal_win.visible:
			_shared_ms._journal_win.close_dialog()
		if _shared_ms._god_drawer != null:
			_shared_ms._god_drawer.visible = false
			NonCombatVfxFx.cleanup_vfx_in(_shared_ms._god_drawer)
		_shared_ms._observer_drawer_open = false
		_shared_ms._job_kind = ""
		_shared_ms._map_traveler_filter = {"mortal": "off", "observer": "watched"}
		if _shared_ms._map != null:
			if _shared_ms._map.has_method(&"close_traveler_cluster_picker"):
				_shared_ms._map.call(&"close_traveler_cluster_picker")
			if _shared_ms._map.has_method(&"set_travelers"):
				_shared_ms._map.call(&"set_travelers", [], "off", true)
		_shared_ms._sync_travelers_button()


func after() -> void:
	if _shared_ms != null and is_instance_valid(_shared_ms):
		_shared_ms.session = _shared_session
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


# ---------------------------------------------------------------------------
# 1. MapView Traveler Overlay & Cluster Picker
# ---------------------------------------------------------------------------


func test_map_view_traveler_overlay_hit_rects_trails_cluster_picker_and_off_clear() -> void:
	var loc: Loc = _make_en_loc()
	var v: MapView = _make_map_view(loc, true)
	assert_true(v._alive != null, "MapView mounted AliveLayer for traveler trail assertions")

	var cluster_step := Vector2(210.0, 140.0)
	var rows: Array = [
		_traveler_row(
			"p_cl_vis_1",
			"Lâm Thanh",
			true,
			Vector2(150.0, 140.0),
			cluster_step,
			Vector2(280.0, 140.0),
			"Thanh Vân Phong",
			2,
			"Seeking Spirit Herbs",
			true,
			false,
			false
		),
		_traveler_row(
			"p_cl_vis_2",
			"Tần Mộ",
			true,
			Vector2(210.0, 80.0),
			cluster_step,
			Vector2(210.0, 220.0),
			"Huyền Minh Cốc",
			4,
			"Avenging Fallen Master",
			false,
			true,
			false
		),
		_traveler_row(
			"p_cl_veiled",
			"Ẩn Danh Khách",
			false,
			Vector2(170.0, 100.0),
			cluster_step,
			Vector2(310.0, 200.0),
			"REDACTED_CLUSTER_CITADEL",
			3,
			"REDACTED_CLUSTER_GOAL",
			false,
			false,
			true
		),
		_traveler_row(
			"p_iso_vis",
			"Bạch Ngọc",
			true,
			Vector2(330.0, 210.0),
			Vector2(380.0, 210.0),
			Vector2(450.0, 210.0),
			"Thiên Xu Thành",
			1,
			"Attending Grand Auction",
			true,
			false,
			false
		),
		_traveler_row(
			"p_iso_veiled",
			"Vô Ảnh Nhân",
			false,
			Vector2(90.0, 240.0),
			Vector2(130.0, 240.0),
			Vector2(210.0, 240.0),
			"REDACTED_ISOLATED_VAULT",
			5,
			"REDACTED_ISOLATED_GOAL",
			false,
			false,
			true
		),
	]

	v.set_travelers(rows, "watched", false, true)

	var hits: Array[Dictionary] = v.get_traveler_hit_rects()
	assert_eq(hits.size(), 3, "5 travelers collapse into 1 cluster of 3 + 2 isolated singles")

	var cluster_idx: int = -1
	for i in hits.size():
		var h: Dictionary = hits[i]
		var r: Rect2 = h["rect"] as Rect2
		var sr: Rect2 = h["screen_rect"] as Rect2
		assert_true(r.size.x >= 32.0, "hit rect %d width >= 32.0 layout px (got %.1f)" % [i, r.size.x])
		assert_true(r.size.y >= 32.0, "hit rect %d height >= 32.0 layout px (got %.1f)" % [i, r.size.y])
		assert_true(sr.size.x >= 32.0, "screen hit rect %d width >= 32.0 layout px" % i)
		assert_true(sr.size.y >= 32.0, "screen hit rect %d height >= 32.0 layout px" % i)
		var cpids: Array = Array(h.get("cluster_pids", []))
		if cpids.size() == 3:
			cluster_idx = i
	assert_true(cluster_idx >= 0, "located the 3-member traveler cluster index")

	# Strict Mortal Redaction on AliveLayer trails: ONLY the 3 agency_visible == true travelers draw trails.
	assert_eq(v._alive.traveler_cluster_count(), 3, "AliveLayer tracks 3 clustered/single traveler discs")
	assert_eq(
		v._alive.traveler_trail_count(),
		3,
		"AliveLayer draws trails ONLY for the 3 agency_visible == true travelers (0 for veiled)"
	)
	for raw_tr in v._traveler_trails:
		var tr_d: Dictionary = raw_tr as Dictionary
		assert_true(bool(tr_d.get("agency_visible", false)), "every prepared trail has agency_visible == true")
		assert_true(str(tr_d.get("pid", "")) != "p_cl_veiled", "veiled clustered traveler has zero trail")
		assert_true(str(tr_d.get("pid", "")) != "p_iso_veiled", "veiled isolated traveler has zero trail")

	# Open Cluster Picker Popover on the 3-member cluster (Observer Mode -> Follow shown for visible rows only).
	assert_true(v.open_traveler_cluster_picker_for_index(cluster_idx), "opened Cluster Picker for 3-member cluster")
	assert_true(v.is_traveler_cluster_picker_open(), "is_traveler_cluster_picker_open() == true")

	var popup: PopupPanel = v._traveler_cluster_popup
	assert_true(popup != null and is_instance_valid(popup), "Cluster Picker PopupPanel exists")
	var veiled_txt: String = loc.t("ui.map.cluster_picker_veiled")
	var btn_vis_0: Button = popup.find_child("ClusterMemberSelect_0", true, false) as Button
	var btn_vis_1: Button = popup.find_child("ClusterMemberSelect_1", true, false) as Button
	var btn_veiled: Button = popup.find_child("ClusterMemberSelect_2", true, false) as Button
	assert_true(btn_vis_0 != null and btn_vis_1 != null and btn_veiled != null, "all 3 cluster member rows rendered")
	assert_true(btn_vis_0.text.contains("Thanh Vân Phong"), "visible member 0 renders destination")
	assert_true(btn_vis_0.text.contains("→"), "visible member 0 uses typographic → arrow")
	assert_true(btn_vis_0.text.contains("· Seeking Spirit Herbs"), "visible member 0 appends · {goal_label}")
	assert_true(btn_vis_1.text.contains("Huyền Minh Cốc"), "visible member 1 renders destination")
	assert_true(btn_vis_1.text.contains("→"), "visible member 1 uses typographic → arrow")
	assert_true(btn_vis_1.text.contains("· Avenging Fallen Master"), "visible member 1 appends · {goal_label}")
	assert_true(
		btn_veiled.text.contains(veiled_txt),
		"veiled cluster member displays ui.map.cluster_picker_veiled text"
	)
	assert_true(
		popup.find_child("ClusterMemberFollow_0", true, false) != null,
		"Observer Mode renders ClusterMemberFollow_0 on visible member"
	)
	assert_true(
		popup.find_child("ClusterMemberFollow_2", true, false) == null,
		"veiled cluster member never renders Follow button"
	)
	var all_popup_txt: String = _collect_all_text(popup)
	assert_false(
		all_popup_txt.contains("REDACTED_CLUSTER_CITADEL"),
		"Cluster Picker popup NEVER leaks redacted destination string"
	)
	assert_false(
		all_popup_txt.contains("REDACTED_CLUSTER_GOAL"),
		"Cluster Picker popup NEVER leaks redacted goal string"
	)

	# Activating a member row emits traveler_selected(pid) and closes the popover.
	var picked_pids: Array[String] = []
	v.traveler_selected.connect(func(pid: String) -> void: picked_pids.append(pid))
	btn_vis_0.pressed.emit()
	assert_eq(picked_pids, ["p_cl_vis_1"], "activating member row emits traveler_selected(pid)")
	assert_false(v.is_traveler_cluster_picker_open(), "activating member row closes Cluster Picker Popover")

	# Re-open and explicitly close via close_traveler_cluster_picker().
	assert_true(v.open_traveler_cluster_picker_for_index(cluster_idx), "re-opened Cluster Picker")
	assert_true(v.is_traveler_cluster_picker_open(), "Cluster Picker open before explicit close")
	v.close_traveler_cluster_picker()
	assert_false(v.is_traveler_cluster_picker_open(), "close_traveler_cluster_picker() closes popover cleanly")

	# Mortal Mode: set_travelers(rows, "watched", false, false) hides ClusterMemberFollow_* on all rows!
	v.set_travelers(rows, "watched", false, false)
	var m_hits: Array[Dictionary] = v.get_traveler_hit_rects()
	var m_cluster_idx: int = -1
	for i in m_hits.size():
		if Array(m_hits[i].get("cluster_pids", [])).size() == 3:
			m_cluster_idx = i
			break
	assert_true(m_cluster_idx >= 0, "located 3-member cluster in Mortal Mode")
	assert_true(v.open_traveler_cluster_picker_for_index(m_cluster_idx), "opened Cluster Picker in Mortal Mode")
	for mi in 3:
		assert_true(
			v._traveler_cluster_popup.find_child("ClusterMemberFollow_%d" % mi, true, false) == null,
			"Mortal Mode hides ClusterMemberFollow_%d in ClusterPicker" % mi
		)
	v.close_traveler_cluster_picker()

	# Keyboard/gamepad focus loop: cycle_traveler_focus(1) & activate_focused_traveler() + AliveLayer.traveler_focus_idx() >= 0.
	v.set_travelers(rows, "watched", false, true)
	assert_eq(v._alive.traveler_focus_idx(), -1, "focus starts cleared")
	var activated_cluster: bool = false
	var activated_single: bool = false
	var focus_before_n: int = picked_pids.size()
	var n_clusters: int = v.get_traveler_hit_rects().size()
	for target_step in range(1, n_clusters + 1):
		for _adv in target_step:
			assert_true(v.cycle_traveler_focus(1), "cycle_traveler_focus(1) advances focus across traveler discs")
		assert_true(v.has_focused_traveler(), "has_focused_traveler() == true after cycle")
		assert_true(v._alive.traveler_focus_idx() >= 0, "AliveLayer.traveler_focus_idx() >= 0 when focused")
		var fidx: int = v._alive.traveler_focus_idx()
		var before_picks: int = picked_pids.size()
		assert_true(v.activate_focused_traveler(), "activate_focused_traveler() activates focused disc %d" % fidx)
		if v.is_traveler_cluster_picker_open():
			activated_cluster = true
			v.close_traveler_cluster_picker()
		elif picked_pids.size() > before_picks:
			activated_single = true
			v.clear_traveler_focus()
	assert_true(activated_cluster, "keyboard/gamepad loop activated the multi-member cluster into ClusterPicker")
	assert_true(activated_single and picked_pids.size() > focus_before_n, "keyboard/gamepad loop activated a single traveler disc")

	# Reduced motion flag propagation: set_travelers(rows, "watched", true, true).
	v.set_travelers(rows, "watched", true, true)
	assert_true(v._traveler_reduced_motion, "MapView stores reduced_motion == true")
	assert_true(v._alive._traveler_reduced_motion, "AliveLayer propagates reduced_motion == true")

	# Setting filter to "off" clears all discs and trails cleanly.
	v.set_travelers(rows, "off", true, true)
	assert_true(v.get_traveler_hit_rects().is_empty(), "set_travelers(..., 'off', true) clears all hit rects")
	assert_eq(v._alive.traveler_trail_count(), 0, "set_travelers(..., 'off', true) clears all AliveLayer trails")
	assert_eq(v._alive.traveler_cluster_count(), 0, "set_travelers(..., 'off', true) clears all AliveLayer discs")
	assert_false(v.is_traveler_cluster_picker_open(), "Cluster Picker remains closed after off clear")

	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 2. ProvinceWindow Collapsible Incoming Travelers (N)
# ---------------------------------------------------------------------------


func test_province_window_incoming_travelers_observer_empty_populated_and_mortal_hidden() -> void:
	var loc: Loc = _make_en_loc()

	# Case A: Observer Mode with 0 incoming travelers -> visible, collapsed by default, empty copy on expand.
	var w_obs_empty: ProvinceWindow = auto_free(ProvinceWindow.new())
	w_obs_empty.loc = loc
	add_child(w_obs_empty)
	w_obs_empty.show_view(_province_fixture(true, []), "", false)

	var card_empty: Control = w_obs_empty.find_child("IncomingTravelersCard", true, false) as Control
	assert_true(card_empty != null and card_empty.visible, "Observer Mode with 0 incoming shows section card")
	var toggle_empty: Button = w_obs_empty.find_child("IncomingTravelersToggleBtn", true, false) as Button
	assert_true(toggle_empty != null, "IncomingTravelersToggleBtn exists")
	assert_false(toggle_empty.button_pressed, "Observer Mode with 0 incoming is collapsed by default")
	assert_false(toggle_empty.text.contains("▾"), "IncomingTravelersToggleBtn uses vector chevron, zero raw ▾")
	assert_false(toggle_empty.text.contains("▸"), "IncomingTravelersToggleBtn uses vector chevron, zero raw ▸")
	assert_true(
		w_obs_empty.find_child("IncomingTravelersList", true, false) == null,
		"collapsed empty section does not render list yet"
	)

	toggle_empty.pressed.emit()
	assert_false(toggle_empty.text.contains("▾"), "expanded toggle text still has zero raw ▾")
	assert_false(toggle_empty.text.contains("▸"), "expanded toggle text still has zero raw ▸")
	var empty_lbl: Label = w_obs_empty.find_child("IncomingTravelersEmptyLabel", true, false) as Label
	assert_true(empty_lbl != null, "expanding empty Observer section renders IncomingTravelersEmptyLabel")
	assert_eq(
		empty_lbl.text,
		loc.t("ui.province.incoming_travelers_empty"),
		"expanded empty Observer section renders ui.province.incoming_travelers_empty"
	)

	# Case B: Observer Mode with 2 incoming travelers -> visible, expanded by default, names/origins/ETAs + open_requested.
	var inc_rows: Array = [
		{
			"pid": "p_inc_1",
			"name": "Lý Thanh Vân",
			"realm_name": "Kim Đan",
			"origin_id": "pl_linh_khe",
			"origin_name": "Linh Khê Trấn",
			"eta_seasons": 1,
			"goal_label": "Seeking Spirit Stones",
		},
		{
			"pid": "p_inc_2",
			"name": "Tô Mộ Bạch",
			"realm_name": "Nguyên Anh",
			"origin_id": "pl_bach_hac",
			"origin_name": "Bạch Hạc Thành",
			"eta_seasons": 3,
			"goal_label": "Attending Sect Assembly",
		},
	]
	var w_obs_pop: ProvinceWindow = auto_free(ProvinceWindow.new())
	w_obs_pop.loc = loc
	add_child(w_obs_pop)
	w_obs_pop.show_view(_province_fixture(true, inc_rows), "", false)

	var card_pop: Control = w_obs_pop.find_child("IncomingTravelersCard", true, false) as Control
	assert_true(card_pop != null and card_pop.visible, "Observer Mode with 2 incoming shows section card")
	var toggle_pop: Button = w_obs_pop.find_child("IncomingTravelersToggleBtn", true, false) as Button
	assert_true(toggle_pop != null and toggle_pop.button_pressed, "Observer Mode with 2 incoming is expanded by default")
	assert_true(
		toggle_pop.text.contains(loc.t("ui.province.incoming_travelers_title", {"n": 2})),
		"header shows localized Incoming Travelers (2)"
	)

	var card_txt: String = _collect_all_text(card_pop)
	assert_true(card_txt.contains("Lý Thanh Vân"), "shows first incoming traveler name")
	assert_true(card_txt.contains("Tô Mộ Bạch"), "shows second incoming traveler name")
	assert_true(
		card_txt.contains(loc.t("ui.province.incoming_from", {"origin": "Linh Khê Trấn"})),
		"shows first incoming traveler origin"
	)
	assert_true(
		card_txt.contains(loc.t("ui.province.incoming_from", {"origin": "Bạch Hạc Thành"})),
		"shows second incoming traveler origin"
	)
	assert_true(card_txt.contains(loc.t("ui.province.incoming_eta_one")), "shows 1-season ETA badge")
	assert_true(card_txt.contains(loc.t("ui.province.incoming_eta", {"eta": 3})), "shows multi-season ETA badge")

	var opened: Array = []
	w_obs_pop.open_requested.connect(func(k: String, sub: String, sec: String) -> void: opened.append([k, sub, sec]))
	var btn_1: Button = w_obs_pop.find_child("IncomingTravelerBtn_p_inc_1", true, false) as Button
	var btn_2: Button = w_obs_pop.find_child("IncomingTravelerBtn_p_inc_2", true, false) as Button
	assert_true(btn_1 != null and btn_2 != null, "both incoming traveler name buttons exist")
	btn_1.pressed.emit()
	btn_2.pressed.emit()
	assert_eq(
		opened,
		[["person", "p_inc_1", ""], ["person", "p_inc_2", ""]],
		"clicking traveler buttons emits open_requested('person', pid, '')"
	)

	# Case C: Mortal Play with 0 incoming travelers -> section hidden cleanly.
	var w_mortal_empty: ProvinceWindow = auto_free(ProvinceWindow.new())
	w_mortal_empty.loc = loc
	add_child(w_mortal_empty)
	w_mortal_empty.show_view(_province_fixture(false, []), "", false)
	assert_true(
		w_mortal_empty.find_child("IncomingTravelersCard", true, false) == null,
		"Mortal Play with 0 incoming hides IncomingTravelersCard cleanly"
	)

	# Case D: Prominence-first sorting, 10-row cap + IncomingTravelersMoreBtn pagination, zero raw dingbats.
	var many_rows: Array = [
		{
			"pid": "p_ord_late",
			"name": "Ordinary Late",
			"realm_index": 1,
			"realm_name": "Trúc Cơ",
			"origin_id": "pl_a",
			"origin_name": "Alpha",
			"eta_seasons": 1,
			"watched": false,
			"is_arc_lead": false,
			"is_elite": false,
		},
		{
			"pid": "p_elite_r4",
			"name": "Elite R4",
			"realm_index": 4,
			"realm_name": "Hóa Thần",
			"origin_id": "pl_b",
			"origin_name": "Beta",
			"eta_seasons": 4,
			"watched": false,
			"is_arc_lead": false,
			"is_elite": true,
		},
		{
			"pid": "p_arc_lead",
			"name": "Arc Lead",
			"realm_index": 2,
			"realm_name": "Kết Đan",
			"origin_id": "pl_c",
			"origin_name": "Gamma",
			"eta_seasons": 5,
			"watched": false,
			"is_arc_lead": true,
			"is_elite": false,
		},
		{
			"pid": "p_watched_top",
			"name": "Watched Top",
			"realm_index": 0,
			"realm_name": "Luyện Khí",
			"origin_id": "pl_d",
			"origin_name": "Delta",
			"eta_seasons": 6,
			"watched": true,
			"is_arc_lead": false,
			"is_elite": false,
		},
	]
	for extra_i in 9:
		many_rows.append({
			"pid": "p_extra_%02d" % extra_i,
			"name": "Extra %02d" % extra_i,
			"realm_index": 1,
			"realm_name": "Trúc Cơ",
			"origin_id": "pl_x",
			"origin_name": "Outpost",
			"eta_seasons": 2 + (extra_i % 3),
			"watched": false,
			"is_arc_lead": false,
			"is_elite": false,
		})
	var w_many: ProvinceWindow = auto_free(ProvinceWindow.new())
	w_many.loc = loc
	add_child(w_many)
	w_many.show_view(_province_fixture(true, many_rows), "", false)

	var toggle_many: Button = w_many.find_child("IncomingTravelersToggleBtn", true, false) as Button
	assert_true(toggle_many != null, "IncomingTravelersToggleBtn rendered for 13-row fixture")
	assert_false(toggle_many.text.contains("▾"), "13-row toggle has zero raw ▾ dingbat")
	assert_false(toggle_many.text.contains("▸"), "13-row toggle has zero raw ▸ dingbat")

	var list_many: VBoxContainer = w_many.find_child("IncomingTravelersList", true, false) as VBoxContainer
	assert_true(list_many != null, "IncomingTravelersList rendered")
	var rendered_row_names: Array[String] = []
	for ch in list_many.get_children():
		if ch.name.begins_with("IncomingTravelerRow_"):
			rendered_row_names.append(ch.name)
	assert_eq(rendered_row_names.size(), 10, "ProvinceWindow caps initial incoming travelers list at 10 rows")
	assert_eq(rendered_row_names[0], "IncomingTravelerRow_p_watched_top", "watched traveler sorts 1st")
	assert_eq(rendered_row_names[1], "IncomingTravelerRow_p_arc_lead", "arc lead sorts 2nd")
	assert_eq(rendered_row_names[2], "IncomingTravelerRow_p_elite_r4", "elite sorts 3rd")
	assert_eq(rendered_row_names[3], "IncomingTravelerRow_p_ord_late", "ETA 1 ordinary sorts 4th before ETA 2+ extras")

	var more_btn: Button = w_many.find_child("IncomingTravelersMoreBtn", true, false) as Button
	assert_true(more_btn != null, "IncomingTravelersMoreBtn rendered when total > 10")
	assert_true(more_btn.text.contains("3"), "IncomingTravelersMoreBtn indicates 3 remaining rows")
	more_btn.pressed.emit()
	var expanded_row_count: int = 0
	for ch in list_many.get_children():
		if ch.name.begins_with("IncomingTravelerRow_"):
			expanded_row_count += 1
	assert_eq(expanded_row_count, 13, "clicking IncomingTravelersMoreBtn expands to all 13 rows")
	var less_btn: Button = w_many.find_child("IncomingTravelersMoreBtn", true, false) as Button
	assert_true(less_btn != null, "IncomingTravelersMoreBtn remains present as Show less after expanding")

	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 3. CharacterWindow Current Ambition & Route Inset
# ---------------------------------------------------------------------------


func test_character_window_ambition_route_inset_visible_prominence_follow_and_veiled() -> void:
	var loc: Loc = _make_en_loc()

	# Case A: Visible agency_readout in Observer Mode with active travel & all 3 prominence pills.
	var expected_pills := [
		[0, "ui.char.prominence.tier_0", "Prominent"],
		[1, "ui.char.prominence.tier_1", "Notable"],
		[2, "ui.char.prominence.tier_2", "Ordinary"],
	]
	for spec in expected_pills:
		var tier_i: int = int(spec[0])
		var prom_key: String = str(spec[1])
		var pill_text: String = str(spec[2])
		var ar_vis := {
			"visible": true,
			"reason": "observer",
			"tier": tier_i,
			"prominence_key": prom_key,
			"goal_id": "seek_breakthrough_pill",
			"goal_label": "Pursue Breakthrough Pill",
			"goal_desc": "Traveling to acquire a foundation elixir.",
			"arc_id": "",
			"travel": {
				"active": true,
				"origin_id": "pl_origin",
				"origin_name": "Tùng Hạ Thị",
				"dest_id": "pl_dest",
				"dest_name": "Thiên Xu Thành",
				"route_step_id": "pl_mid",
				"step_name": "Thanh Khê Độ",
				"eta_seasons": 2,
				"total_seasons": 3,
			},
		}
		var w_vis: CharacterWindow = auto_free(CharacterWindow.new())
		w_vis.loc = loc
		w_vis.observer_mode = true
		add_child(w_vis)
		w_vis.show_view(_character_npc_fixture("p_amb_%d" % tier_i, "Diệp Cô Thành", true, ar_vis), "", false)

		var inset: Control = w_vis.find_child("AmbitionRouteInset", true, false) as Control
		assert_true(inset != null, "visible readout renders AmbitionRouteInset (tier %d)" % tier_i)
		var hdr_lbl: Label = inset.find_child("AmbitionHeaderLabel", true, false) as Label
		assert_true(hdr_lbl != null, "AmbitionHeaderLabel rendered")
		assert_eq(hdr_lbl.text, loc.t("ui.char.ambition_header"), "renders ui.char.ambition_header")

		var prom_lbl: Label = inset.find_child("AmbitionProminenceLabel", true, false) as Label
		assert_true(prom_lbl != null, "AmbitionProminenceLabel rendered for tier %d" % tier_i)
		assert_eq(prom_lbl.text, pill_text, "tier %d renders prominence pill '%s'" % [tier_i, pill_text])

		var goal_lbl: Label = inset.find_child("AmbitionGoalLabel", true, false) as Label
		assert_true(goal_lbl != null and goal_lbl.text.contains("Pursue Breakthrough Pill"), "renders goal_label")

		var route_lbl: Label = inset.find_child("AmbitionRouteLabel", true, false) as Label
		assert_true(route_lbl != null, "AmbitionRouteLabel rendered")
		assert_true(route_lbl.text.contains("Tùng Hạ Thị"), "route renders origin")
		assert_true(route_lbl.text.contains("Thiên Xu Thành"), "route renders destination")
		assert_true(route_lbl.text.contains("2"), "route renders ETA seasons")

		if tier_i == 0:
			var locate_pids: Array[String] = []
			w_vis.observer_locate_requested.connect(func(pid: String) -> void: locate_pids.append(pid))
			var loc_btn: Button = inset.find_child("AmbitionLocateBtn", true, false) as Button
			assert_true(loc_btn != null, "Observer active travel renders AmbitionLocateBtn")
			loc_btn.pressed.emit()
			assert_eq(
				locate_pids,
				["p_amb_0"],
				"[Locate] button emits observer_locate_requested(pid)"
			)

	# Case B: Veiled agency_readout (visible == false, Mortal Play) -> ONLY ui.char.ambition_veiled, ZERO leakage.
	var ar_veiled := {
		"visible": false,
		"reason": "hidden",
		"veiled_key": "ui.char.ambition_veiled",
		"tier": 0,
		"prominence_key": "ui.char.prominence.tier_0",
		"goal_id": "secret_goal",
		"goal_label": "REDACTED_AMBITION_GOAL",
		"goal_desc": "REDACTED_AMBITION_DESC",
		"arc_id": "",
		"travel": {
			"active": true,
			"origin_id": "pl_origin",
			"origin_name": "Tùng Hạ Thị",
			"dest_id": "pl_secret",
			"dest_name": "REDACTED_AMBITION_DEST",
			"eta_seasons": 2,
			"total_seasons": 2,
		},
	}
	var w_veiled: CharacterWindow = auto_free(CharacterWindow.new())
	w_veiled.loc = loc
	w_veiled.observer_mode = false
	add_child(w_veiled)
	w_veiled.show_view(_character_npc_fixture("p_veiled_1", "Hàn Lập", false, ar_veiled), "", false)
	w_veiled.open_tab("biography")

	var veiled_inset: Control = w_veiled.find_child("AmbitionRouteInset", true, false) as Control
	assert_true(veiled_inset != null, "veiled Mortal readout renders AmbitionRouteInset on Biography tab")
	var veiled_rtl: RichTextLabel = veiled_inset.find_child("AmbitionVeiledLabel", true, false) as RichTextLabel
	assert_true(veiled_rtl != null, "veiled Mortal readout renders AmbitionVeiledLabel")
	assert_true(
		veiled_rtl.get_parsed_text().contains(loc.t("ui.char.ambition_veiled")),
		"veiled label displays ui.char.ambition_veiled text"
	)
	assert_true(veiled_inset.find_child("AmbitionProminenceBadge", true, false) == null, "no prominence badge when veiled")
	assert_true(veiled_inset.find_child("AmbitionGoalLabel", true, false) == null, "no goal label when veiled")
	assert_true(veiled_inset.find_child("AmbitionGoalDescLabel", true, false) == null, "no goal desc when veiled")
	assert_true(veiled_inset.find_child("AmbitionRouteLabel", true, false) == null, "no route label when veiled")
	assert_true(veiled_inset.find_child("AmbitionLocateBtn", true, false) == null, "no Locate button when veiled")
	assert_true(veiled_inset.find_child("AmbitionFollowBtn", true, false) == null, "no Follow button when veiled")

	var veiled_all_txt: String = _collect_all_text(veiled_inset)
	assert_false(veiled_all_txt.contains("REDACTED_AMBITION_GOAL"), "veiled inset never leaks goal")
	assert_false(veiled_all_txt.contains("REDACTED_AMBITION_DESC"), "veiled inset never leaks goal_desc")
	assert_false(veiled_all_txt.contains("REDACTED_AMBITION_DEST"), "veiled inset never leaks destination")
	assert_false(veiled_all_txt.contains("Prominent"), "veiled inset never leaks Prominent tier")
	assert_false(veiled_all_txt.contains("Notable"), "veiled inset never leaks Notable tier")
	assert_false(veiled_all_txt.contains("Ordinary"), "veiled inset never leaks Ordinary tier")

	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 4. MapScreen Z4 Traveler Filter Toggle & Esc Step 7
# ---------------------------------------------------------------------------


func test_map_screen_z4_traveler_filter_cycle_and_per_mode_persistence() -> void:
	var ms: Control = await _ensure_booted()
	var z4_btn: Button = ms._z4_controls_row.find_child("MapTravelersFilterBtn", true, false) as Button
	assert_true(z4_btn != null, "MapTravelersFilterBtn exists inside MapScreen Z4 controls row")
	assert_true(z4_btn.visible, "MapTravelersFilterBtn is visible in Z4")

	# Verify deterministic full cycle: off -> watched -> arc_leads -> elites -> off.
	ms._set_map_traveler_filter("off")
	assert_eq(ms._current_map_traveler_filter(), "off", "filter starts at off")
	assert_false(z4_btn.button_pressed, "off state sets toggle unpressed")

	z4_btn.pressed.emit()
	assert_eq(ms._current_map_traveler_filter(), "watched", "cycle 1: off -> watched")
	assert_true(z4_btn.button_pressed, "watched state sets toggle pressed")

	z4_btn.pressed.emit()
	assert_eq(ms._current_map_traveler_filter(), "arc_leads", "cycle 2: watched -> arc_leads")
	assert_true(z4_btn.button_pressed, "arc_leads state sets toggle pressed")

	z4_btn.pressed.emit()
	assert_eq(ms._current_map_traveler_filter(), "elites", "cycle 3: arc_leads -> elites")
	assert_true(z4_btn.button_pressed, "elites state sets toggle pressed")

	z4_btn.pressed.emit()
	assert_eq(ms._current_map_traveler_filter(), "off", "cycle 4: elites -> off")
	assert_false(z4_btn.button_pressed, "return to off sets toggle unpressed")

	# Verify separate per-mode (observer vs mortal) persistence in frontend save block.
	ms._set_map_traveler_filter("arc_leads")
	var snap_obs: Dictionary = ms._snapshot_frontend_block("w_story33")
	var tf_snap: Dictionary = Dictionary(snap_obs.get("map_traveler_filter", {}))
	assert_eq(str(tf_snap.get("observer", "")), "arc_leads", "frontend snapshot persists observer filter")
	assert_eq(str(tf_snap.get("mortal", "")), "off", "frontend snapshot keeps mortal filter separate")

	# Verify SaveCoordinator parser preserves valid per-mode values and sanitizes invalid ones.
	var parsed_mixed: Dictionary = _SaveCoord.parse_frontend_block({
		"map_traveler_filter": {"mortal": "elites", "observer": "arc_leads"}
	})
	assert_eq(
		Dictionary(parsed_mixed.get("map_traveler_filter", {})),
		{"mortal": "elites", "observer": "arc_leads"},
		"parse_frontend_block preserves separate mortal and observer filters"
	)
	var parsed_bad: Dictionary = _SaveCoord.parse_frontend_block({
		"map_traveler_filter": {"mortal": "invalid_mode", "observer": 999}
	})
	assert_eq(
		Dictionary(parsed_bad.get("map_traveler_filter", {})),
		{"mortal": "off", "observer": "watched"},
		"parse_frontend_block falls back to canonical defaults on invalid values"
	)

	# Restore a frontend block with distinct mortal ("elites") & observer ("arc_leads") values and verify live mode split.
	ms._restore_frontend_block("w_story33", {"map_traveler_filter": {"mortal": "elites", "observer": "arc_leads"}})
	assert_eq(ms._current_map_traveler_filter(), "arc_leads", "Observer Mode reads restored observer filter")

	var mortal_s := GameSession.new(_make_gd(), null)
	var mr: Dictionary = mortal_s.new_game(41, {"name": "Mortal Test"})
	assert_true(bool(mr.get("ok", false)), "mortal session booted cleanly")
	assert_false(mortal_s.is_observer_mode(), "mortal session is not observer mode")
	ms.session = mortal_s
	assert_eq(ms._current_map_traveler_filter(), "elites", "Mortal Mode reads restored mortal filter independently")
	z4_btn.pressed.emit()
	assert_eq(ms._current_map_traveler_filter(), "off", "Mortal toggle cycles mortal filter (elites -> off)")

	var snap_both: Dictionary = ms._snapshot_frontend_block("w_story33")
	assert_eq(
		Dictionary(snap_both.get("map_traveler_filter", {})),
		{"mortal": "off", "observer": "arc_leads"},
		"mutating Mortal filter never overwrites persisted Observer filter"
	)

	# Restore shared Observer session and shut down temporary mortal session cleanly.
	ms.session = _shared_session
	mortal_s.shutdown()
	assert_eq(ms._current_map_traveler_filter(), "arc_leads", "returning to Observer Mode preserves arc_leads")

	await get_tree().process_frame


func test_map_screen_escape_step7_closes_cluster_picker_before_windows_and_menu() -> void:
	# Pure pick_observer_escape_action priority ladder checks.
	assert_eq(
		_MapScreen.pick_observer_escape_action({
			"traveler_cluster_picker_open": true,
			"card_blocking": true,
			"observer_clock_running": true,
			"z6_open": true,
		}),
		"close_traveler_cluster_picker",
		"Step 7: open Cluster Picker wins over blocking card, running clock, Z6 windows, and Game Menu"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({
			"traveler_cluster_picker_open": true,
			"z6_open": true,
		}),
		"close_traveler_cluster_picker",
		"Step 7: open Cluster Picker wins over open Z6 window"
	)
	assert_eq(
		_MapScreen.pick_observer_escape_action({
			"watchlist_open": true,
			"traveler_cluster_picker_open": true,
		}),
		"close_watchlist",
		"Step 7: Watchlist Popover still closes before Cluster Picker when both are open"
	)

	# Live mounted Observer MapScreen Esc sequence: Cluster Picker -> Z6 window -> Game Menu.
	var ms: Control = await _ensure_booted()
	ms._unhandled_key_input(_key_ev(KEY_L, false))
	assert_true(ms._is_world_legends_open(), "Z6 WorldLegendsWindow opened")
	assert_false(ms._menu.visible, "GameMenu starts hidden")

	var cl_pos := Vector2(200.0, 140.0)
	var rows: Array = [
		_traveler_row("p_esc_1", "Triệu Vô Cực", true, Vector2(160.0, 140.0), cl_pos, Vector2(260.0, 140.0), "Đông Hải", 2, "Explore"),
		_traveler_row("p_esc_2", "Chu Chỉ Nhược", true, Vector2(200.0, 100.0), cl_pos, Vector2(200.0, 200.0), "Nga Mi", 3, "Visit"),
	]
	ms._map.set_travelers(rows, "watched", false)
	assert_true(ms._map.open_traveler_cluster_picker_for_index(0), "opened Cluster Picker on live MapScreen")
	assert_true(ms._is_traveler_cluster_picker_open(), "MapScreen reports Cluster Picker open")

	# 1st Esc: closes Cluster Picker ONLY (Z6 window stays open, GameMenu stays hidden).
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_false(ms._is_traveler_cluster_picker_open(), "1st Esc closes open Cluster Picker Popover")
	assert_true(ms._is_world_legends_open(), "1st Esc leaves Z6 WorldLegendsWindow open")
	assert_false(ms._menu.visible, "1st Esc does not open GameMenu")

	# 2nd Esc: closes Z6 WorldLegendsWindow (GameMenu still hidden).
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_false(ms._is_world_legends_open(), "2nd Esc closes Z6 WorldLegendsWindow")
	assert_false(ms._menu.visible, "2nd Esc does not open GameMenu")

	# 3rd Esc: opens GameMenu.
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE, false))
	assert_true(ms._menu.visible, "3rd Esc opens GameMenu once Cluster Picker and windows are closed")

	ms._menu.close_menu()
	ms._map.set_travelers([], "off", true)
	await get_tree().process_frame
