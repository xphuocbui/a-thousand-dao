extends SceneTree
## Phase 4 Live Vulkan Forward+ Visual Evidence Capture (`EPIC-GS-04` / Living World Grand-Sim v2).
##
## Captures 8 100% REAL (unmocked, Vulkan Forward+ windowed) screenshots into
## `production/qa/evidence/grand-sim-v2/`:
##   1. `p4-01-observer-sect-realms-en-1080p.png` — 1920x1080 EN default `sect_realms` launch lens + Z1 Era Pill + Z4 4-pinned + `[Lenses]`
##   2. `p4-02-live-dramas-and-popover-vi-720p.png` — 1280x720 VI `live_dramas` lens + open `[Lenses]` popover (`Z4 <= 480 px`, zero overlap)
##   3. `p4-03-titans-relics-en-1080p.png` — 1920x1080 EN `titans_relics` lens with titan & relic pins
##   4. `p4-04-legacy-ruins-vi-1080p.png` — 1920x1080 VI `legacy_ruins` lens with permanent Ruins & Dao Lineage seats
##   5. `p4-05-character-finder-en-1080p.png` — 1920x1080 EN `CharacterFinderWindow` (Preset Chips, portraits, columns, Watch/Locate/Intervene)
##   6. `p4-06-character-finder-compact-vi-720p.png` — 1280x720 VI `CharacterFinderWindow` compact beside `GodModeDrawer` (`>= 300 px` corridor)
##   7. `p4-07-world-ledger-charts-en-1080p.png` — 1920x1080 EN `WorldLegendsWindow` Tab 6 `"ledger"` (Okabe-Ito charts + Great Powers + Active Era after ~15y)
##   8. `p4-08-character-biography-v2-vi-1080p.png` — 1920x1080 VI `CharacterWindow` Biography v2 (2-Beat Ambition + `[Meddle]`, Memories, clickable 3-Gen `LineageTreeCanvas`)
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_grand_sim_v2_p4.gd -- --res=1080 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_grand_sim_v2_p4.gd -- --res=1080 --locale=vi
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_grand_sim_v2_p4.gd -- --res=720  --locale=vi

const OUT_DIR := "res://production/qa/evidence/grand-sim-v2"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const TMP_JOURNAL_FILE := "user://qa_grand_sim_v2_p4_journal_tmp.json"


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


func _save_shot(filename: String, settle_frames: int = 8) -> void:
	if settle_frames > 0:
		await _frames(settle_frames)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print("P4_QA_SHOT %s -> %s (%dx%d, err=%d)" % [filename, abs_out, img.get_width(), img.get_height(), int(err)])


static func _count_tree_generations(tree_d: Dictionary) -> Dictionary:
	var blood: Dictionary = tree_d.get("blood", {}) as Dictionary if tree_d.get("blood") is Dictionary else {}
	var sumon: Dictionary = tree_d.get("su_mon", {}) as Dictionary if tree_d.get("su_mon") is Dictionary else {}
	var top_n: int = Array(blood.get("grandparents", [])).size() + Array(sumon.get("grandmasters", [])).size()
	var mid_n: int = Array(blood.get("parents", [])).size() + Array(sumon.get("masters", [])).size()
	var bot_n: int = Array(blood.get("children", [])).size() + Array(sumon.get("disciples", [])).size()
	var ext_n: int = Array(blood.get("grandchildren", [])).size() + Array(sumon.get("granddisciples", [])).size()
	var gens: int = 1  # Subject row itself
	if top_n > 0:
		gens += 1
	if bot_n > 0:
		gens += 1
	if ext_n > 0:
		gens += 1
	var total_relatives: int = top_n + mid_n + bot_n + ext_n
	return {"gens": gens, "relatives": total_relatives, "top": top_n, "mid": mid_n, "bot": bot_n, "ext": ext_n}


func _pick_richest_bio_v2_npc(session: GameSession, loc_svc: Loc) -> String:
	var best_pid: String = ""
	var best_score: int = -1
	var candidate_pids: Array[String] = []
	var seen: Dictionary = {}

	# Scan Dao Lineage founders & heirs first (richest multi-generation trees).
	var led: Dictionary = GameQuery.world_ledgers(session, {"tab": "ledger", "loc": loc_svc})
	for raw_lin in Array(led.get("dao_lineages_top", [])):
		if raw_lin is Dictionary:
			var ld: Dictionary = raw_lin as Dictionary
			for k in ["founder_id", "heir_id"]:
				var lp: String = str(ld.get(k, "")).strip_edges()
				if lp != "" and not seen.has(lp):
					seen[lp] = true
					candidate_pids.append(lp)

	for q_opts in [
		{"living_only": true, "sort_by": "memories", "page": 0, "page_size": 50, "loc": loc_svc},
		{"preset": "top_titans", "page": 0, "page_size": 30, "loc": loc_svc},
		{"preset": "in_active_drama", "page": 0, "page_size": 30, "loc": loc_svc},
	]:
		var res: Dictionary = GameQuery.find_characters(session, q_opts)
		for raw_r in Array(res.get("rows", [])):
			if raw_r is Dictionary:
				var pid_c: String = str((raw_r as Dictionary).get("id", (raw_r as Dictionary).get("person_id", ""))).strip_edges()
				if pid_c != "" and not seen.has(pid_c):
					seen[pid_c] = true
					candidate_pids.append(pid_c)

	for pid in candidate_pids:
		var b2: Dictionary = GameQuery.character_biography_v2(session, pid, {"loc": loc_svc})
		if not bool(b2.get("found", false)):
			continue
		var mems: Array = Array(b2.get("memories", []))
		var tree_d: Dictionary = b2.get("lineage_tree", {}) as Dictionary if b2.get("lineage_tree") is Dictionary else {}
		var t_stats: Dictionary = _count_tree_generations(tree_d)
		var gens: int = int(t_stats["gens"])
		var rels: int = int(t_stats["relatives"])
		var sc: int = mini(mems.size(), 16) * 5
		if mems.size() >= 2:
			sc += 40
		# Strongly prioritize >= 2 generations (and 3+ generations even higher) so LineageTreeCanvas is rich.
		if gens >= 3:
			sc += 180
		elif gens >= 2:
			sc += 110
		sc += mini(rels, 12) * 12
		var ms_d: Variant = b2.get("active_milestone", null)
		if ms_d is Dictionary and bool((ms_d as Dictionary).get("active", false)):
			sc += 65
		if sc > best_score:
			best_score = sc
			best_pid = pid
	return best_pid


func _seed_world_grand_sim_features(session: GameSession, advance_seasons: int) -> void:
	# Advance real seasons so WorldLedgers builds multi-year curves, emergent dramas, memories, and lineages.
	for _i in advance_seasons:
		session.observer_step("10x", {}, {})

	# Use genuine God-Mode ops so relics, permanent ruins, and blessed Dao Lineages appear cleanly on lenses.
	var places: Array = GameQuery.known_places(session)
	if places.size() >= 2:
		var pl0: String = str((places[0] as Dictionary).get("id", ""))
		var pl1: String = str((places[1] as Dictionary).get("id", ""))
		if pl0 != "":
			session.god_mode_op("drop_relic_lure", {"place_id": pl0, "tier": 3, "element": "kim"})
		if pl1 != "":
			session.god_mode_op("drop_relic_lure", {"place_id": pl1, "tier": 2, "element": "hoa"})

	# Bless Dao Lineages (both su_mon and blood) so legacy_ruins shows Ancestral Lineage seats.
	var titans: Dictionary = GameQuery.find_characters(session, {"preset": "top_titans", "page": 0, "page_size": 10})
	var t_rows: Array = Array(titans.get("rows", []))
	if not t_rows.is_empty() and t_rows[0] is Dictionary:
		var founder_pid: String = str((t_rows[0] as Dictionary).get("id", ""))
		if founder_pid != "":
			session.god_mode_op("bless_bloodline", {"person_id": founder_pid, "kind": "su_mon"})
	if t_rows.size() >= 2 and t_rows[1] is Dictionary:
		var founder_pid2: String = str((t_rows[1] as Dictionary).get("id", ""))
		if founder_pid2 != "":
			session.god_mode_op("bless_bloodline", {"person_id": founder_pid2, "kind": "blood"})

	# Shatter up to 2 shatterable active sects (preferring non-hegemon sects) so Permanent Ruins are clearly
	# visible on the map in `p4-04-legacy-ruins-vi-1080p.png` alongside Scarred Landmarks & Lineage Seats.
	var sect_cands: Array = GameQuery.god_mode_picker_candidates(session, "sect", "", 64)
	var shattered_n: int = 0
	for i in range(sect_cands.size() - 1, -1, -1):
		if shattered_n >= 2:
			break
		var sc_v: Variant = sect_cands[i]
		if not (sc_v is Dictionary):
			continue
		var sid: String = str((sc_v as Dictionary).get("id", (sc_v as Dictionary).get("sect_id", ""))).strip_edges()
		if sid == "":
			continue
		var sh_res: Dictionary = session.god_mode_op("shatter_sect", {"sect_id": sid, "confirmed": true})
		if bool(sh_res.get("ok", false)):
			shattered_n += 1
			print("P4_QA_SEED shattered sect=%s hq=%s" % [sid, str(sh_res.get("hq_place_id", ""))])

	# Step 1 more season so ledgers and lenses reflect every newly formed feature.
	session.observer_step("1x", {}, {})


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "1080").strip_edges().to_lower()
	var locale_code: String = _arg_value("--locale=", "en").strip_edges().to_lower()
	var seed_v: int = int(_arg_value("--seed=", "42"))
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("P4_QA_ERR GameData load errors")
		quit(1)
		return
	var rk: Dictionary = gd.file("combat_rankings")
	if rk.has("enabled"):
		rk["enabled"] = false
	gd.freeze()

	var session := GameSession.new(gd, null)
	session.ratings_background = false
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
	if not bool(boot_r.get("ok", false)) or not session.is_observer_mode():
		printerr("P4_QA_ERR failed to boot Observer session: %s" % str(boot_r))
		session.shutdown()
		quit(1)
		return
	session.enable_sandbox_mode()

	# Advance ~15 years (60 seasons) for 1080p EN/VI (multi-point ledger charts, memories, ambitions, ruins)
	# and 16 seasons (4 years) for 720p VI.
	var advance_n: int = 60 if res_tag == "1080" else 16
	_seed_world_grand_sim_features(session, advance_n)

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	ms._args = PackedStringArray([
		"--windowed-run",
		"--ratings-off",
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

	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	ms._sync_observer_active_era()
	await _frames(6)

	if res_tag == "1080" and locale_code == "en":
		# Shot 1: p4-01-observer-sect-realms-en-1080p.png (default sect_realms launch lens + Z1 Era Pill + Z4 4-pinned + [Lenses])
		print("P4_QA_INFO p4-01 active_lens=%s pins=%d z4_w=%.1f" % [ms._map.get_active_strategic_lens(), ms._map.get_strategic_lens_pin_count(), ms._z4.size.x])
		await _save_shot("p4-01-observer-sect-realms-en-1080p.png")

		# Shot 3: p4-03-titans-relics-en-1080p.png (titans_relics lens with titan & relic pins)
		ms._set_province_mode("titans_relics", true)
		await _frames(4)
		print("P4_QA_INFO p4-03 active_lens=%s pins=%d" % [ms._map.get_active_strategic_lens(), ms._map.get_strategic_lens_pin_count()])
		await _save_shot("p4-03-titans-relics-en-1080p.png")

		# Shot 5: p4-05-character-finder-en-1080p.png (CharacterFinderWindow with Preset Chips, portraits, columns, Watch/Locate/Intervene)
		ms._set_province_mode("sect_realms", true)
		ms._open_window("character_finder", "", "", null)
		await _frames(6)
		print("P4_QA_INFO p4-05 finder_rows=%d compact=%s win_w=%.1f" % [ms._character_finder_win.get_visible_row_count(), str(ms._character_finder_win.compact), ms._win.size.x])
		await _save_shot("p4-05-character-finder-en-1080p.png")
		ms._win.close_panel()
		await _frames(3)

		# Shot 7: p4-07-world-ledger-charts-en-1080p.png (WorldLegendsWindow Tab 6 "ledger" with Okabe-Ito procedural charts + Great Powers + Active Era)
		ms._open_world_legends_at("ledger", "", null)
		await _frames(6)
		print("P4_QA_INFO p4-07 wl_tab=%s" % str(ms._world_legends_win.call(&"active_tab")))
		await _save_shot("p4-07-world-ledger-charts-en-1080p.png")
		if ms._world_legends_win.has_method(&"close_window"):
			ms._world_legends_win.call(&"close_window")

	elif res_tag == "1080" and locale_code == "vi":
		# Shot 4: p4-04-legacy-ruins-vi-1080p.png (legacy_ruins lens with permanent Ruins, Scarred Landmarks & Dao Lineage seats)
		ms._set_province_mode("legacy_ruins", true)
		await _frames(4)
		var lr_pins: Array = ms._map.get_strategic_lens_pins()
		var ruin_cnt: int = 0
		var scarred_cnt: int = 0
		var lin_cnt: int = 0
		for lp in lr_pins:
			var lpk: String = str((lp as Dictionary).get("pin_kind", ""))
			var lst: String = str((lp as Dictionary).get("status", ""))
			if lpk == "lineage_seat":
				lin_cnt += 1
			elif lst == "scarred_landmark" or lpk == "scarred_landmark":
				scarred_cnt += 1
			else:
				ruin_cnt += 1
		print(
			"P4_QA_INFO p4-04 active_lens=%s pins=%d ruins=%d scarred=%d lineages=%d"
			% [ms._map.get_active_strategic_lens(), lr_pins.size(), ruin_cnt, scarred_cnt, lin_cnt]
		)
		await _save_shot("p4-04-legacy-ruins-vi-1080p.png")

		# Shot 8: p4-08-character-biography-v2-vi-1080p.png (CharacterWindow Biography v2 with Memories AND 3-Gen LineageTreeCanvas visible above the fold)
		var bio_pid: String = _pick_richest_bio_v2_npc(session, ms._loc())
		if bio_pid != "":
			var b2_chk: Dictionary = GameQuery.character_biography_v2(session, bio_pid, {"loc": ms._loc()})
			var t_st: Dictionary = _count_tree_generations(
				b2_chk.get("lineage_tree", {}) as Dictionary if b2_chk.get("lineage_tree") is Dictionary else {}
			)
			print(
				"P4_QA_INFO p4-08 bio_pid=%s mems=%d gens=%d relatives=%d has_ms=%s"
				% [
					bio_pid,
					Array(b2_chk.get("memories", [])).size(),
					int(t_st["gens"]),
					int(t_st["relatives"]),
					str(b2_chk.get("active_milestone", null) is Dictionary and bool((b2_chk["active_milestone"] as Dictionary).get("active", false))),
				]
			)
			ms._open_window("character", bio_pid, "biography", null)
			await _frames(4)
			var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
			if cw != null:
				cw._bio_lineage_expanded = true
				cw._bio_lineage_user_toggled = true
				if cw.has_method(&"open_tab"):
					cw.call(&"open_tab", "biography")
				await _frames(6)
				# Frame scroll position so BOTH MemoriesTimelineInset AND LineageTreeCanvas sit visibly above the fold.
				var mem_ctl: Control = cw.find_child("MemoriesTimelineInset", true, false) as Control
				var tree_ctl: Control = cw.find_child("LineageTreeInset", true, false) as Control
				if cw.scroll != null and mem_ctl != null and tree_ctl != null:
					var mem_y: float = mem_ctl.get_global_rect().position.y - cw.body.get_global_rect().position.y
					var tree_end_y: float = tree_ctl.get_global_rect().end.y - cw.body.get_global_rect().position.y
					var view_h: float = cw.scroll.size.y
					if tree_end_y > view_h:
						var target_scroll: float = clampf(tree_end_y - view_h + 16.0, 0.0, maxf(0.0, mem_y + 140.0))
						cw.scroll.scroll_vertical = int(roundf(target_scroll))
			await _frames(4)
			await _save_shot("p4-08-character-biography-v2-vi-1080p.png")
			ms._win.close_panel()

	elif res_tag == "720" and locale_code == "vi":
		# Shot 2: p4-02-live-dramas-and-popover-vi-720p.png (1280x720 VI live_dramas lens + open [Lenses] popover, Z4 <= 480 px & zero overlap)
		ms._set_province_mode("live_dramas", true)
		await _frames(4)
		ms._toggle_lenses_popover()
		await _frames(6)
		var era_btn: Button = ms._observer_clock_bar.call(&"get_era_pill_button") as Button
		print(
			"P4_QA_INFO p4-02 active_lens=%s pins=%d z4_w=%.1f z1_clock_w=%.1f era_w=%.1f popover_vis=%s"
			% [
				ms._map.get_active_strategic_lens(),
				ms._map.get_strategic_lens_pin_count(),
				ms._z4.size.x,
				ms._observer_clock_bar.size.x,
				era_btn.size.x if era_btn != null else 0.0,
				str(ms._lenses_popover.visible),
			]
		)
		await _save_shot("p4-02-live-dramas-and-popover-vi-720p.png")
		ms._lenses_popover.close_popover()
		await _frames(3)

		# Shot 6: p4-06-character-finder-compact-vi-720p.png (1280x720 VI CharacterFinderWindow compact beside GodModeDrawer with >= 300 px corridor)
		ms._set_province_mode("sect_realms", true)
		ms._open_window("character_finder", "", "", null)
		await _frames(4)
		var bio_pid_720: String = _pick_richest_bio_v2_npc(session, ms._loc())
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", bio_pid_720)
		await _frames(6)
		var win_r: Rect2 = ms._win.get_global_rect()
		var drw_r: Rect2 = ms._god_drawer.get_global_rect()
		print(
			"P4_QA_INFO p4-06 finder_w=%.1f compact=%s drawer_x=%.1f corridor=%.1f"
			% [win_r.size.x, str(ms._character_finder_win.compact), drw_r.position.x, drw_r.position.x - win_r.end.x]
		)
		await _save_shot("p4-06-character-finder-compact-vi-720p.png")

	# Clean teardown
	if ms.turn != null:
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)
	root.remove_child(ms)
	ms.free()
	session.shutdown()
	quit(0)
