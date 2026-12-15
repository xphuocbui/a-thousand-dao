extends SceneTree
## Phase 4 Story 4.3 Run-and-Observe Visual Evidence Capture (Emergent Arcs / Live Dramas).
##
## 100% REAL (unmocked live Vulkan Forward+ world & S8.4 Emergent Arcs simulation) capture for:
##   1. arcs-01-legends-live-dramas-en-1080p.png   (Observer 1080p EN: WorldLegendsWindow Tab 5 Live Dramas)
##   2. arcs-02-legends-live-dramas-vi-720p.png    (Observer  720p VI: WorldLegendsWindow Tab 5 Live Dramas)
##   3. arcs-03-watchlist-live-dramas-en-1080p.png (Observer 1080p EN: ObserverWatchlistPopover Live Dramas tab)
##   4. arcs-04-god-drawer-trigger-arc-en-720p.png (Observer  720p EN: GodModeDrawer Weave -> Trigger Emergent Arc)
##   5. arcs-05-map-arc-leads-overlay-en-1080p.png (Observer 1080p EN: MapView Traveler Overlay = arc_leads)
##   6. arcs-06-mortal-fog-live-dramas-en-720p.png (Mortal    720p EN: WorldLegendsWindow Tab 5 Mortal Fog-of-War)
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_emergent_arcs_evidence.gd -- --res=1080 --locale=en --mode=observer --seed=11
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_emergent_arcs_evidence.gd -- --res=720  --locale=vi --mode=observer --seed=11
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_emergent_arcs_evidence.gd -- --res=720  --locale=en --mode=observer --seed=11
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_emergent_arcs_evidence.gd -- --res=720  --locale=en --mode=mortal   --seed=11

const OUT_DIR := "res://production/qa/evidence/emergent-arcs"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const TMP_JOURNAL_FILE := "user://qa_phase4_arcs_journal_tmp.json"
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")


func _arg_value(prefix: String, fallback: String) -> String:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a.begins_with(prefix):
				return a.substr(prefix.length())
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _suppress_tooltips(ms: Control) -> void:
	var vp: Viewport = root.get_viewport()
	if vp != null:
		vp.warp_mouse(Vector2(2.0, 2.0))
	if ms != null and ms._tips != null:
		ms._tips.close_all()
		ms._tips.set_process(false)
		ms._tips.visible = false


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
		"ARCS_QA_SHOT %s -> %s (%dx%d, err=%d)"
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


func _find_eligible_arc_actors(session: GameSession) -> Dictionary:
	var living: Array[Dictionary] = []
	for raw_p in session.db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		living.append(p)
	living.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ar: int = int(a.get("realm_index", 0))
		var br: int = int(b.get("realm_index", 0))
		if ar != br:
			return ar > br
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var sample_n: int = mini(160, living.size())
	for fam in _GodModeDrawer.ARC_FAMILIES:
		for i in sample_n:
			var pid: String = str(living[i].get("id", "")).strip_edges()
			if pid == "":
				continue
			var pv: Dictionary = GameQuery.god_mode_preview(session, "trigger_arc", {"target_id": pid, "family": fam})
			if not bool(pv.get("ok", false)):
				continue
			for j in sample_n:
				if j == i:
					continue
				var pid2: String = str(living[j].get("id", "")).strip_edges()
				if pid2 == "":
					continue
				var pv2: Dictionary = GameQuery.god_mode_preview(
					session,
					"trigger_arc",
					{"target_id": pid, "family": fam, "secondary_id": pid2, "lead_b": pid2}
				)
				if bool(pv2.get("ok", false)):
					return {"primary": pid, "secondary": pid2, "family": fam, "ok": true}
			return {"primary": pid, "secondary": "", "family": fam, "ok": true}
	return {"primary": "", "secondary": "", "family": "blood_vendetta", "ok": false}


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "1080").strip_edges().to_lower()
	var locale_code: String = _arg_value("--locale=", "en").strip_edges().to_lower()
	var mode_tag: String = _arg_value("--mode=", "observer").strip_edges().to_lower()
	var seed_v: int = int(_arg_value("--seed=", "11"))
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("ARCS_QA_ERR GameData load errors")
		quit(1)
		return
	gd.freeze()

	var llm := LlmService.new(gd)
	llm.enabled = false
	var session := GameSession.new(gd, llm)
	var start_mode: String = "observer" if mode_tag == "observer" else "mortal"
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": start_mode}, null, start_mode)
	if not bool(boot_r.get("ok", false)):
		printerr("ARCS_QA_ERR failed to boot %s session: %s" % [start_mode, str(boot_r)])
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

	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()

	if start_mode == "observer":
		var boot_dto: Dictionary = GameQuery.active_arcs(session, {"page_size": 0, "loc": ms.loc})
		var boot_n: int = int(boot_dto.get("total_all", Array(boot_dto.get("rows", [])).size()))

		# Tick 4+ real seasons so arc stage advances, climaxes, and arc-lead travelers populate across the continent
		for _si in 4:
			session.observer_step("1x", {}, {})
		var trav_arc: Dictionary = GameQuery.active_travelers(session, "arc_leads")
		var extra_steps: int = 0
		while int(trav_arc.get("count", 0)) < 6 and extra_steps < 6:
			session.observer_step("1x", {}, {})
			trav_arc = GameQuery.active_travelers(session, "arc_leads")
			extra_steps += 1

		var live_dto: Dictionary = GameQuery.active_arcs(session, {"page_size": 0, "loc": ms.loc})
		var live_rows: Array = Array(live_dto.get("rows", []))
		var live_n: int = int(live_dto.get("total_all", live_rows.size()))
		var climax_n: int = 0
		var stage_gt1_n: int = 0
		var watch_picks: Array[String] = []
		for r_v in live_rows:
			if r_v is Dictionary:
				var rd: Dictionary = r_v as Dictionary
				var stg: int = int(rd.get("stage", 1))
				if stg >= 4 or bool(rd.get("climax_imminent", false)):
					climax_n += 1
				if stg >= 2:
					stage_gt1_n += 1
				var aid: String = str(rd.get("arc_id", rd.get("id", ""))).strip_edges()
				if aid != "" and watch_picks.size() < 2:
					watch_picks.append(aid)

		for waid in watch_picks:
			session.observer_set_watch("arc", waid, true, 2)

		ms._refresh()
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
		ms._layout_bottom_toolbar()
		ms._refresh_map_traveler_overlay()
		await _frames(6)

		print(
			"ARCS_QA_WORLD seed=%d res=%s locale=%s boot_arcs=%d live_arcs=%d stage_gt1=%d climax=%d arc_lead_travelers=%d watched=%s"
			% [
				seed_v,
				res_tag,
				locale_code,
				boot_n,
				live_n,
				stage_gt1_n,
				climax_n,
				int(trav_arc.get("count", 0)),
				str(watch_picks),
			]
		)

		if res_tag == "1080" and locale_code == "en":
			# Shot 1: WorldLegendsWindow Tab 5 (Live Dramas) at 1920x1080 EN
			ms._open_world_legends_at("arcs", "", ms._observer_clock_bar)
			await _frames(6)
			await _save_shot("arcs-01-legends-live-dramas-en-1080p.png", 8, ms)
			if ms._world_legends_win != null and ms._world_legends_win.has_method(&"close_window"):
				ms._world_legends_win.call(&"close_window")
			await _frames(4)

			# Shot 3: ObserverWatchlistPopover Live Dramas tab open beneath Z1 at 1920x1080 EN
			ms._toggle_observer_watchlist()
			await _frames(4)
			var wl_pop: ObserverWatchlistPopover = ms._observer_watchlist_popover as ObserverWatchlistPopover
			if wl_pop != null:
				var tab_arcs_btn: Button = wl_pop._tab_buttons.get(ObserverWatchlistPopover.TAB_ARCS, null) as Button
				if tab_arcs_btn != null:
					tab_arcs_btn.pressed.emit()
					await _frames(4)
				print("ARCS_QA_WATCHLIST size=%s pos=%s" % [str(wl_pop.size), str(wl_pop.position)])
			await _save_shot("arcs-03-watchlist-live-dramas-en-1080p.png", 8, ms)
			ms._toggle_observer_watchlist()
			await _frames(4)

			# Shot 5: MapView with Arc Leads traveler overlay active at 1920x1080 EN
			ms._map.zoom_fit()
			ms._set_map_traveler_filter("arc_leads")
			ms._refresh_map_traveler_overlay()
			await _frames(6)
			print(
				"ARCS_QA_MAP_OVERLAY filter=%s clusters=%d trails=%d btn='%s'"
				% [
					ms._current_map_traveler_filter(),
					ms._map._traveler_clusters.size(),
					ms._map._traveler_trails.size(),
					ms._travelers_button.text if ms._travelers_button != null else "",
				]
			)
			await _save_shot("arcs-05-map-arc-leads-overlay-en-1080p.png", 8, ms)

		elif res_tag == "720" and locale_code == "vi":
			# Shot 2: WorldLegendsWindow Tab 5 (Live Dramas) at 1280x720 VI
			ms._open_world_legends_at("arcs", "", ms._observer_clock_bar)
			await _frames(6)
			await _save_shot("arcs-02-legends-live-dramas-vi-720p.png", 8, ms)
			if ms._world_legends_win != null and ms._world_legends_win.has_method(&"close_window"):
				ms._world_legends_win.call(&"close_window")
			await _frames(2)

		elif res_tag == "720" and locale_code == "en":
			# Shot 4: GodModeDrawer Tab 2 (Weave) -> Trigger Emergent Arc open at 1280x720 EN
			var elig: Dictionary = _find_eligible_arc_actors(session)
			var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
			if drawer != null:
				drawer._fold_states["weave_duel"] = true
				drawer._fold_states["weave_ties"] = true
				drawer._fold_states["weave_relocate"] = true
				drawer._fold_states["weave_event"] = false
				drawer._fold_states["weave_seeds"] = true
				drawer._selected_arc_family = str(elig.get("family", "blood_vendetta"))
				drawer._arc_secondary_actor_id = str(elig.get("secondary", ""))
				ms._open_god_drawer(_GodModeDrawer.TAB_WEAVE, "npc", str(elig.get("primary", "")))
				await _frames(4)
				var mode_arc_btn: Button = drawer.find_child("BtnEventModeArc", true, false) as Button
				if mode_arc_btn != null:
					mode_arc_btn.pressed.emit()
					await _frames(4)
				ms._layout_right_rail()
				ms._layout_observer_hud()
				ms._layout_bottom_toolbar()
				await _frames(4)
				var elig_lbl: Label = drawer.find_child("ArcEligibilityLabel", true, false) as Label
				var dr: Rect2 = drawer.get_global_rect()
				var z2r: Rect2 = ms._z2_box.get_global_rect() if (ms._z2_box != null and ms._z2_box.is_visible_in_tree()) else Rect2()
				var inter: Rect2 = dr.intersection(z2r)
				print(
					"ARCS_QA_GOD_DRAWER ok=%s fam=%s primary=%s secondary=%s elig='%s' drawer_w=%.1f z2_overlap=%.1fx%.1f"
					% [
						str(elig.get("ok", false)),
						drawer._selected_arc_family,
						str(elig.get("primary", "")),
						str(elig.get("secondary", "")),
						elig_lbl.text if elig_lbl != null else "MISSING",
						dr.size.x,
						inter.size.x,
						inter.size.y,
					]
				)
			await _save_shot("arcs-04-god-drawer-trigger-arc-en-720p.png", 8, ms)
			ms._close_god_drawer()
			await _frames(2)

	else:
		# Shot 6: Mortal Play WorldLegendsWindow Tab 5 (Live Dramas) at 1280x720 EN — Mortal Fog-of-War
		await _dismiss_mortal_modals(ms)
		ms._refresh()
		await _frames(4)
		ms._open_world_legends_at("arcs", "", null)
		await _frames(6)
		var wl_m: WorldLegendsWindow = ms._world_legends_win as WorldLegendsWindow
		var m_total: int = int(wl_m._last_payload.get("total_all", -1)) if wl_m != null else -1
		var m_is_obs: bool = bool(wl_m._last_payload.get("is_observer", true)) if wl_m != null else true
		print("ARCS_QA_MORTAL_FOG seed=%d total_all=%d is_observer=%s" % [seed_v, m_total, str(m_is_obs)])
		await _save_shot("arcs-06-mortal-fog-live-dramas-en-720p.png", 8, ms)

	# Clean shutdown
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._observer_watchlist_popover != null and ms._observer_watchlist_popover is Popup:
		(ms._observer_watchlist_popover as Popup).hide()
	if ms.has_method(&"_close_god_drawer"):
		ms._close_god_drawer()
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
	print("ARCS_QA_DONE mode=%s res=%s locale=%s" % [start_mode, res_tag, locale_code])
	quit(0)
