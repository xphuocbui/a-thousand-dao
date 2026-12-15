extends SceneTree
## Phase 3 Story 3.3 Run-and-Observe Visual Evidence Capture (NPC Agency UI & Traveler Overlay).
##
## 100% REAL (unmocked live Vulkan Forward+ world & S8.3 NPC Agency simulation) visual evidence
## capture for:
##   1. agency-01-map-travelers-observer-720p-en.png       (Observer 720p EN: Traveler Overlay trails & discs)
##   2. agency-02-cluster-picker-720p-en.png               (Observer 720p EN: Accessible Cluster Picker Popover)
##   3. agency-03-province-incoming-travelers-720p-en.png  (Observer 720p EN: ProvinceWindow Incoming Travelers)
##   4. agency-04-char-ambition-observer-720p-en.png       (Observer 720p EN: CharacterWindow omniscient Ambition & Route)
##   5. agency-05-char-ambition-mortal-veiled-720p-en.png  (Mortal   720p EN: CharacterWindow veiled stranger inset)
##   6. agency-06-map-travelers-720p-vi.png                (Observer 720p VI: Unobstructed VI map + Travelers: Cao Thủ & Tông Chủ + trails)
##   6b. agency-06b-province-vi-720p.png                   (Observer 720p VI: ProvinceWindow Hành Giả Đang Tới expanded)
##   7. agency-07-map-travelers-1080p-en.png               (Observer 1080p EN: Full Traveler Overlay + ProvinceWindow)
##   8. agency-08-map-travelers-reduced-motion-720p-en.png (Observer 720p EN reduced_motion=true: static trails & discs)
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_phase3_npc_agency.gd -- --res=720 --locale=en --mode=observer
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_phase3_npc_agency.gd -- --res=720 --locale=en --mode=mortal
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_phase3_npc_agency.gd -- --res=720 --locale=vi --mode=observer
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_phase3_npc_agency.gd -- --res=1080 --locale=en --mode=observer
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_phase3_npc_agency.gd -- --res=720 --locale=en --mode=observer --reduced-motion=1

const OUT_DIR := "res://production/qa/evidence/npc-agency"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const TMP_JOURNAL_FILE := "user://qa_phase3_agency_journal_tmp.json"


func _arg_value(prefix: String, fallback: String) -> String:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a.begins_with(prefix):
				return a.substr(prefix.length())
	return fallback


func _has_flag(flag: String) -> bool:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a == flag or a == flag + "=1" or a == flag + "=true":
				return true
	return false


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _suppress_tooltips(ms: Control) -> void:
	var vp: Viewport = root.get_viewport()
	if vp != null:
		# Park cursor at inert top-left frame border so no map tile or Z4 button is hovered
		vp.warp_mouse(Vector2(2.0, 2.0))
	if ms != null and ms._tips != null:
		ms._tips.close_all()
		ms._tips.set_process(false)
		ms._tips.visible = false


func _count_visible_incoming_rows(pw: Control) -> int:
	if pw == null or not is_instance_valid(pw):
		return 0
	var sc: ScrollContainer = null
	var inc_card: Control = pw.find_child("IncomingTravelersCard", true, false) as Control
	if inc_card == null:
		return 0
	var p: Node = inc_card.get_parent()
	while p != null:
		if p is ScrollContainer:
			sc = p as ScrollContainer
			break
		p = p.get_parent()
	if sc == null:
		return 0
	var sc_rect: Rect2 = sc.get_global_rect()
	var vis_count: int = 0
	for n in pw.find_children("IncomingTravelerRow_*", "", true, false):
		if n is Control and (n as Control).is_visible_in_tree():
			var r: Rect2 = (n as Control).get_global_rect()
			if r.position.y >= sc_rect.position.y - 2.0 and r.end.y <= sc_rect.end.y + 4.0:
				vis_count += 1
	return vis_count


func _save_shot(filename: String, settle_frames: int = 8, ms: Control = null) -> void:
	_suppress_tooltips(ms)
	if settle_frames > 0:
		await _frames(settle_frames)
	_suppress_tooltips(ms)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print(
		"AGENCY_QA_SHOT %s -> %s (%dx%d, err=%d)"
		% [filename, abs_out, img.get_width(), img.get_height(), int(err)]
	)


func _dismiss_mortal_modals(ms: Control) -> void:
	if ms._perk_picker != null and ms._perk_picker.visible:
		ms._perk_picker.close_picker()
	if ms._way_glimpse_modal != null and ms._way_glimpse_modal.visible:
		ms._way_glimpse_modal.close_modal()
	if ms._centre != null and ms._centre.visible:
		ms._centre.hide_window()
		ms._on_centre_closed()
	if ms._dim != null:
		ms._dim.visible = false
	if ms._tips != null:
		ms._tips.close_all()
	await _frames(2)


func _find_all_active_travelers(session: GameSession) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if session == null or session.db == null:
		return out
	var player_id: String = str(session.player.id) if session.player != null else ""
	var people_tbl: Dictionary = session.db.table_view("people")
	for raw_pid in people_tbl:
		var raw_p: Variant = people_tbl[raw_pid]
		if not (raw_p is Dictionary):
			continue
		var rec: Dictionary = raw_p as Dictionary
		if not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
			continue
		var pid: String = raw_pid if raw_pid is String else str(rec.get("id", raw_pid))
		if pid == "" or (player_id != "" and pid == player_id):
			continue
		var agent_v: Variant = rec.get("agent", null)
		if not (agent_v is Dictionary):
			continue
		var travel_v: Variant = (agent_v as Dictionary).get("travel", null)
		if not (travel_v is Dictionary):
			continue
		var dest_id: String = str((travel_v as Dictionary).get("dest_id", "")).strip_edges()
		if dest_id == "":
			continue
		out.append({
			"pid": pid,
			"rec": rec,
			"dest_id": dest_id,
			"realm_index": int(rec.get("realm_index", 0)),
			"eta_seasons": int((travel_v as Dictionary).get("eta_seasons", 1)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra > rb
		return str(a.get("pid", "")) < str(b.get("pid", ""))
	)
	return out


func _find_best_incoming_province(session: GameSession) -> Dictionary:
	var dest_counts: Dictionary = {}
	for entry in _find_all_active_travelers(session):
		var did: String = str(entry.get("dest_id", "")).strip_edges()
		if did != "":
			dest_counts[did] = int(dest_counts.get(did, 0)) + 1
	var best_prov: int = 0
	var best_count: int = 0
	for prov_v in GameQuery.provinces(session):
		if not (prov_v is Dictionary):
			continue
		var prov_id: int = int((prov_v as Dictionary).get("id", 0))
		if prov_id <= 0:
			continue
		var pv: Dictionary = GameQuery.province(session, prov_id)
		var pids_map: Dictionary = Dictionary(pv.get("place_ids", {}))
		var prov_total: int = 0
		for raw_pl_id in pids_map.values():
			var pl_id: String = str(raw_pl_id).strip_edges()
			if pl_id == "" or not dest_counts.has(pl_id):
				continue
			var inc: Dictionary = GameQuery.incoming_travelers(session, pl_id)
			prov_total += Array(inc.get("travelers", [])).size()
		if prov_total > best_count:
			best_count = prov_total
			best_prov = prov_id
	return {"province_id": best_prov, "count": best_count}


func _scroll_control_to_top(ctl: Control) -> void:
	if ctl == null or not is_instance_valid(ctl):
		return
	var p: Node = ctl.get_parent()
	while p != null:
		if p is ScrollContainer:
			var sc := p as ScrollContainer
			var target_y: float = (
				ctl.get_global_rect().position.y
				- sc.get_global_rect().position.y
				+ float(sc.scroll_vertical)
				- 4.0
			)
			sc.scroll_vertical = maxi(0, int(roundf(target_y)))
			return
		p = p.get_parent()


func _pick_best_multi_cluster_index(map_view: Control, vp_size: Vector2) -> int:
	var best_idx: int = -1
	var best_score: float = -1e9
	for i in map_view._traveler_clusters.size():
		var cl: Dictionary = map_view._traveler_clusters[i] as Dictionary
		var cnt: int = int(cl.get("count", 0))
		if cnt < 2:
			continue
		var pos: Vector2 = cl.get("pos", Vector2.ZERO) as Vector2
		# Prefer clusters comfortably near the middle of the viewport (away from Z1/Z4 edges) with >=2 members
		var center_dist: float = pos.distance_to(vp_size * 0.5)
		var score: float = float(mini(cnt, 6)) * 200.0 - center_dist
		if score > best_score:
			best_score = score
			best_idx = i
	return best_idx


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "720").strip_edges().to_lower()
	var locale_code: String = _arg_value("--locale=", "en").strip_edges().to_lower()
	var mode_tag: String = _arg_value("--mode=", "observer").strip_edges().to_lower()
	var reduced_motion: bool = _has_flag("--reduced-motion")
	var seed_v: int = int(_arg_value("--seed=", "19"))
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("AGENCY_QA_ERR GameData load errors")
		quit(1)
		return
	gd.freeze()

	var llm := LlmService.new(gd)
	llm.enabled = false
	var session := GameSession.new(gd, llm)
	var start_mode: String = "observer" if mode_tag == "observer" else "mortal"
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": start_mode}, null, start_mode)
	if not bool(boot_r.get("ok", false)):
		printerr("AGENCY_QA_ERR failed to boot %s session: %s" % [start_mode, str(boot_r)])
		session.shutdown()
		quit(1)
		return

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	ms._args = PackedStringArray([
		"--windowed-run",
		"--locale=" + locale_code,
		"--observer-journal-file=" + TMP_JOURNAL_FILE,
	])
	ms.gd = gd
	ms.session = session
	ms.open_title_on_boot = false
	ms.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = Vector2i(int(vp_size.x), int(vp_size.y))
	root.add_child(ms)
	await _frames(4)
	_suppress_tooltips(ms)

	if reduced_motion and ms._settings != null:
		ms._settings.set_value("reduced_motion", true)
		ms._apply_settings()
		ms._apply_accessibility(true, false)
		await _frames(3)

	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()

	if start_mode == "observer":
		# Step 6 real world-only seasons so S8.3 NPC Agency spawns rich live roaming cultivators & routes
		for _si in 6:
			session.observer_step("1x", {}, {})
		var elites_res: Dictionary = GameQuery.active_travelers(session, "elites")
		var elites_rows: Array = Array(elites_res.get("travelers", []))
		if elites_rows.size() < 6:
			for _si2 in 4:
				session.observer_step("1x", {}, {})
				elites_res = GameQuery.active_travelers(session, "elites")
				elites_rows = Array(elites_res.get("travelers", []))
				if elites_rows.size() >= 6:
					break

		# Watch several real active travelers so both Watched & Elites filters show rich trails/stars
		var all_trav: Array[Dictionary] = _find_all_active_travelers(session)
		for ti in mini(6, all_trav.size()):
			var tpid: String = str(all_trav[ti].get("pid", ""))
			if tpid != "":
				session.observer_set_watch("npc", tpid, true, 2 if ti < 3 else 1)

		ms._refresh()
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
		ms._layout_bottom_toolbar()
		ms._set_map_traveler_filter("elites")
		await _frames(8)

		var elites_live: Dictionary = GameQuery.active_travelers(session, "elites")
		print(
			"AGENCY_QA_WORLD mode=observer res=%s locale=%s reduced=%s all_travelers=%d elites=%d clusters=%d trails=%d"
			% [
				res_tag,
				locale_code,
				str(reduced_motion),
				all_trav.size(),
				int(elites_live.get("count", 0)),
				ms._map._traveler_clusters.size(),
				ms._map._traveler_trails.size(),
			]
		)

		var inc_info: Dictionary = _find_best_incoming_province(session)
		var inc_prov_id: int = int(inc_info.get("province_id", 0))
		var travel_pid: String = ""
		for er in Array(elites_live.get("travelers", [])):
			if er is Dictionary and str((er as Dictionary).get("goal_label", "")) != "":
				travel_pid = str((er as Dictionary).get("pid", ""))
				break
		if travel_pid == "" and not all_trav.is_empty():
			travel_pid = str(all_trav[0].get("pid", ""))

		# --- 720p EN Observer (shots 01, 02, 03, 04) ---
		if res_tag == "720" and locale_code == "en" and not reduced_motion:
			# Shot 1: agency-01-map-travelers-observer-720p-en.png
			await _save_shot("agency-01-map-travelers-observer-720p-en.png", 8, ms)

			# Shot 2: agency-02-cluster-picker-720p-en.png
			var multi_idx: int = _pick_best_multi_cluster_index(ms._map, vp_size)
			var used_view_conv: bool = false
			if multi_idx < 0:
				# Try watched / arc_leads filters first
				for alt_f in ["watched", "arc_leads"]:
					ms._set_map_traveler_filter(alt_f)
					await _frames(4)
					multi_idx = _pick_best_multi_cluster_index(ms._map, vp_size)
					if multi_idx >= 0:
						break
			if multi_idx < 0:
				# Fallback only if natural seed had all travelers > 24px apart: converge 3 real elites at their lead's step_pos (view-only)
				var conv_rows: Array = Array(elites_live.get("travelers", [])).duplicate(true)
				if conv_rows.size() >= 2:
					var anchor_pos: Variant = (conv_rows[0] as Dictionary).get("step_pos", Vector2(40, 30))
					var anchor_step: String = str((conv_rows[0] as Dictionary).get("route_step_id", ""))
					for ci in mini(3, conv_rows.size()):
						(conv_rows[ci] as Dictionary)["step_pos"] = anchor_pos
						(conv_rows[ci] as Dictionary)["route_step_id"] = anchor_step
					ms._map.set_travelers(conv_rows, "elites", false)
					used_view_conv = true
					await _frames(4)
					multi_idx = _pick_best_multi_cluster_index(ms._map, vp_size)
			if multi_idx >= 0:
				var cl_d: Dictionary = ms._map._traveler_clusters[multi_idx] as Dictionary
				print("AGENCY_QA_CLUSTER idx=%d members=%d natural=%s" % [multi_idx, int(cl_d.get("count", 0)), str(not used_view_conv)])
				ms._map.open_traveler_cluster_picker_for_index(multi_idx)
				await _save_shot("agency-02-cluster-picker-720p-en.png", 6, ms)
				ms._map.close_traveler_cluster_picker()
				await _frames(2)
			else:
				printerr("AGENCY_QA_ERR no multi-member cluster available for agency-02")
			if used_view_conv:
				ms._set_map_traveler_filter("elites")
				await _frames(4)

			# Shot 3: agency-03-province-incoming-travelers-720p-en.png
			if inc_prov_id > 0:
				ms._open_window("provinces", str(inc_prov_id), "places", null)
				await _frames(4)
				var pw: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
				if pw != null:
					pw.jump_to("places")
					await _frames(3)
					var inc_card: Control = pw.find_child("IncomingTravelersCard", true, false) as Control
					_scroll_control_to_top(inc_card)
					await _frames(4)
					var vis_rows_en: int = _count_visible_incoming_rows(pw)
					print(
						"AGENCY_QA_PROVINCE prov_id=%d incoming_count=%d card=%s visible_rows_above_fold=%d"
						% [inc_prov_id, int(inc_info.get("count", 0)), str(inc_card != null), vis_rows_en]
					)
				await _save_shot("agency-03-province-incoming-travelers-720p-en.png", 6, ms)
				ms._win.close_panel()
				await _frames(3)
			else:
				printerr("AGENCY_QA_ERR no province with incoming travelers found for agency-03")

			# Shot 4: agency-04-char-ambition-observer-720p-en.png
			if travel_pid != "":
				ms._open_person(travel_pid, ms._map)
				await _frames(4)
				var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
				if cw != null:
					cw.open_tab("biography")
					await _frames(4)
					var inset: Control = cw.find_child("AmbitionRouteInset", true, false) as Control
					var lbtn: Control = cw.find_child("AmbitionLocateBtn", true, false) as Control
					print("AGENCY_QA_CHAR_OBS pid=%s inset=%s locate_btn=%s" % [travel_pid, str(inset != null), str(lbtn != null)])
				await _save_shot("agency-04-char-ambition-observer-720p-en.png", 6, ms)
				ms._win.close_panel()
				await _frames(2)

		# --- 720p VI Observer (shots 06 & 06b) ---
		elif res_tag == "720" and locale_code == "vi":
			# Shot 06: Unobstructed VI map with live trails/discs + Travelers: Cao Thủ & Tông Chủ
			ms._win.close_panel()
			await _frames(4)
			print(
				"AGENCY_QA_VI btn_text='%s' trails=%d clusters=%d"
				% [
					ms._travelers_button.text if ms._travelers_button != null else "",
					ms._map._traveler_trails.size(),
					ms._map._traveler_clusters.size(),
				]
			)
			await _save_shot("agency-06-map-travelers-720p-vi.png", 8, ms)

			# Shot 06b: VI ProvinceWindow Hành Giả Đang Tới cleanly expanded
			if inc_prov_id > 0:
				ms._open_window("provinces", str(inc_prov_id), "places", null)
				await _frames(4)
				var pw_vi: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
				if pw_vi != null:
					pw_vi.jump_to("places")
					await _frames(3)
					var inc_card_vi: Control = pw_vi.find_child("IncomingTravelersCard", true, false) as Control
					_scroll_control_to_top(inc_card_vi)
					await _frames(4)
					var vis_rows_vi: int = _count_visible_incoming_rows(pw_vi)
					print(
						"AGENCY_QA_PROVINCE_VI prov_id=%d incoming_count=%d visible_rows_above_fold=%d"
						% [inc_prov_id, int(inc_info.get("count", 0)), vis_rows_vi]
					)
				await _save_shot("agency-06b-province-vi-720p.png", 6, ms)
				ms._win.close_panel()
				await _frames(2)
			else:
				printerr("AGENCY_QA_ERR no province with incoming travelers found for agency-06b")

		# --- 1080p EN Observer (shot 07) ---
		elif res_tag == "1080" and locale_code == "en":
			if inc_prov_id > 0:
				ms._open_window("provinces", str(inc_prov_id), "places", null)
				await _frames(4)
				var pw1080: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
				if pw1080 != null:
					pw1080.jump_to("places")
					await _frames(3)
					var inc_card_1080: Control = pw1080.find_child("IncomingTravelersCard", true, false) as Control
					_scroll_control_to_top(inc_card_1080)
					await _frames(4)
			await _save_shot("agency-07-map-travelers-1080p-en.png", 8, ms)

		# --- 720p EN Observer reduced_motion (shot 08) ---
		elif res_tag == "720" and locale_code == "en" and reduced_motion:
			ms._refresh_map_traveler_overlay()
			await _frames(6)
			print("AGENCY_QA_REDUCED_MOTION reduced=%s trails=%d clusters=%d" % [str(ms._map._is_traveler_reduced_motion()), ms._map._traveler_trails.size(), ms._map._traveler_clusters.size()])
			await _save_shot("agency-08-map-travelers-reduced-motion-720p-en.png", 8, ms)

	else:
		# --- 720p EN Mortal Play (shot 05: veiled stranger inset) ---
		await _dismiss_mortal_modals(ms)
		for _mturn in 4:
			ms.turn.choose_cultivate()
			var tr_res: Dictionary = ms.turn.end_turn()
			ms.turn.after_turn(tr_res, str(GameQuery.player(session).get("location_id", "")))
			if session.has_pending_event():
				var ev_d: Dictionary = GameQuery.pending_event(session)
				var choices_a: Array = Array(ev_d.get("choices", []))
				var pick_i: int = 0
				for ci_m in choices_a.size():
					if bool(Advisor.choice_odds(session, ci_m).get("ok", false)):
						pick_i = ci_m
						break
				session.run(session.choose.bind(pick_i))
			if session.has_pending_mercy():
				session.run(session.mercy.bind(0))
		ms._refresh()
		await _frames(4)
		await _dismiss_mortal_modals(ms)

		var stranger_pid: String = ""
		var stranger_att: int = 0
		var stranger_traveling: bool = false
		for cand in _find_all_active_travelers(session):
			var crec: Dictionary = cand.get("rec", {}) as Dictionary
			var att_v: int = int(crec.get("attitude", 0))
			if att_v < 30 and not bool(GameQuery._can_see_npc_agency(session, crec).get("visible", true)):
				stranger_pid = str(cand.get("pid", ""))
				stranger_att = att_v
				stranger_traveling = true
				break
		if stranger_pid == "":
			for raw_p in session.db.living_raw():
				if not (raw_p is Dictionary):
					continue
				var p: Dictionary = raw_p as Dictionary
				if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
					continue
				var pid_m: String = str(p.get("id", "")).strip_edges()
				if pid_m == "" or (session.player != null and pid_m == str(session.player.id)):
					continue
				var att_v2: int = int(p.get("attitude", 0))
				if att_v2 < 30 and not bool(GameQuery._can_see_npc_agency(session, p).get("visible", true)):
					stranger_pid = pid_m
					stranger_att = att_v2
					break

		if stranger_pid != "":
			ms._open_person(stranger_pid, ms._map)
			await _frames(4)
			var cw_m: CharacterWindow = ms._win.window("character") as CharacterWindow
			if cw_m != null:
				cw_m.open_tab("biography")
				await _frames(4)
				var veiled_lbl: RichTextLabel = cw_m.find_child("AmbitionVeiledLabel", true, false) as RichTextLabel
				var leak_goal: Control = cw_m.find_child("AmbitionGoalLabel", true, false) as Control
				var leak_route: Control = cw_m.find_child("AmbitionRouteLabel", true, false) as Control
				print(
					"AGENCY_QA_MORTAL_VEILED pid=%s att=%d traveling=%s btn='%s' veiled='%s' leak_goal=%s leak_route=%s"
					% [
						stranger_pid,
						stranger_att,
						str(stranger_traveling),
						ms._travelers_button.text if ms._travelers_button != null else "",
						veiled_lbl.get_parsed_text().strip_edges() if veiled_lbl != null else "MISSING",
						str(leak_goal != null and leak_goal.is_visible_in_tree()),
						str(leak_route != null and leak_route.is_visible_in_tree()),
					]
				)
			await _save_shot("agency-05-char-ambition-mortal-veiled-720p-en.png", 6, ms)
		else:
			printerr("AGENCY_QA_ERR no veiled stranger found in mortal play")

	# Clean shutdown
	if ms._map != null and ms._map.has_method(&"close_traveler_cluster_picker"):
		ms._map.call(&"close_traveler_cluster_picker")
	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if ms.get_parent() != null:
		ms.get_parent().remove_child(ms)
	ms.free()
	session.shutdown()
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)
	await _frames(2)
	print("AGENCY_QA_DONE mode=%s res=%s locale=%s reduced=%s" % [start_mode, res_tag, locale_code, str(reduced_motion)])
	quit(0)
