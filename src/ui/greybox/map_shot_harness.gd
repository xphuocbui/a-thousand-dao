extends RefCounted
## Visual screenshot & smoke-fixture harness (`--shot-and-quit`, `--batch-fixtures`, `--pan-bench`)
## extracted from MapScreen to keep `map_screen.gd` focused on live HUD presentation.


static func _open_kb_tip(ms: Variant, src: Control, tip: Dictionary) -> void:
	if ms._tips == null or src == null or tip.is_empty():
		return
	ms._tips.chain.open_keyboard(ms._tips._source_id(src, tip), tip)
	ms._tips._root_source = src
	ms._tips._sync()
	ms._tips._place_all()


static func _push_toasts(ms: Variant, list: Array) -> void:
	ms._toast_stack.clear_all()
	ms._toast_stack.set_deferred_mode(false)
	for b in list:
		ms._toast_stack.push_achievement(b)
	ms._toast_stack.tick(0.25)
	ms._layout_bottom_toolbar()


static func _reset_batch(ms: Variant) -> void:
	ms._close_full()
	if ms._fight != null:
		ms._fight.close_screen()
	ms._menu.close_menu()
	ms._win.close_panel()
	ms._panel.close_panel()
	ms._places.close_panel()
	ms._centre.hide_window()
	ms._centre.showing_event = false
	ms._centre.showing_mercy = false
	ms._perk_picker.close_picker()
	ms._way_glimpse_modal.close_modal()
	ms._close_z7_companion_modals()
	ms._tips.close_all()
	ms._toast_stack.clear_all()
	ms._hint_banner.clear_hint()
	ms.turn.check_focus_reason = ""
	ms.turn.check_focus_alert_id = ""


static func _open_win_fx(
	ms: Variant, kind: String, subj: String, sec: String, view: Dictionary, do_sync: bool = false
) -> GameWindow:
	ms._open_window(kind, subj, sec, ms._end_turn)
	await ms._frames(2)
	var w: GameWindow = ms._win.window(kind)
	if w != null:
		w.show_view(view, sec if sec != "" else subj, false)
		if do_sync:
			ms._win.sync_title()
	return w


static func _close_overlays(ms: Variant, sync_compact: bool = false) -> void:
	ms._close_full()
	ms._fight.close_screen()
	if sync_compact:
		ms._sync_compact_windows(false)
	else:
		ms._win.close_panel()


## Executes the `--shot-and-quit` / `--batch-fixtures` / `--shots` / `--pan-bench` harness on [param ms] and quits.
static func run(ms: Variant, path: String) -> void:
	if not ms._args.has("--keep-centre"):
		ms._centre.hide_window()
		ms._on_centre_closed()
	if ms._args.has("--event-fixture"):
		ms.turn.window_open = true
		(
			ms
			. _centre
			. show_event(
				{
					"title": ms._t("ui.map.an_ancient_stele_by_the_mist_gorge"),
					"text": ms._t("ui.map.half_buried_beneath_gnarled_pines_stands_a_c"),
					"choices":
					[
						{"label": ms._t("ui.map.trace_the_outer_inscription_carefully_and_wi")},
						{"label": ms._t("ui.map.channel_linh_luc_into_the_core_to_awaken_the")},
						{"label": ms._t("ui.map.force_open_the_sealed_stone_chamber_beneath")},
						{"label": ms._t("ui.map.invoke_a_ket_an_seal_to_claim_the_array_inta")},
					],
				},
				[
					{
						"ok": true,
						"chance": 0.84,
						"text": ms._t("ui.map.high_chance_steady_spirit_sense_reads_the_ou"),
						"reason": ""
					},
					{
						"ok": true,
						"chance": 0.55,
						"text": ms._t("ui.map.even_chance_success_yields_deeper_insight_ba"),
						"reason": ""
					},
					{
						"ok": true,
						"chance": 0.22,
						"text": ms._t("ui.map.low_chance_the_guardian_array_still_carries"),
						"reason": ""
					},
					{
						"ok": false,
						"chance": -1.0,
						"text": "",
						"reason": ms._t("ui.map.requires_ket_an_realm_or_higher")
					},
				]
			)
		)
		ms._centre.fit_height()
		await ms._frames(4)
	if ms._args.has("--open-focus-comparison"):
		ms._open_comparison(ms.turn.focus, ms._nearest_known_place())
		await ms._frames(4)
	if ms._args.has("--open-market"):
		ms._sync_compact_windows(false)
		ms._open_market(ms._here_id())
		await ms._frames(4)
	if ms._args.has("--open-people"):
		ms._sync_compact_windows(false)
		ms._open_people_here(ms._here_id())
		await ms._frames(4)
	if ms._args.has("--sect-member-fixture"):
		await _open_win_fx(ms, "sect", "", "", ms._sect_member_fixture())
		await ms._frames(4)
	var ow: PackedStringArray = ms._arg_value("--open-window", "").split(":")
	if ow[0] != "":
		var win_kind: String = ow[0]
		var win_subj: String = ms._arg_value("--window-subject", "")
		var win_sec: String = ow[1] if ow.size() > 1 else ""
		if win_kind == "province" or win_kind == "provinces":
			win_kind = "provinces"
			if win_subj == "":
				var provs_ow: Array = GameQuery.provinces(ms.session)
				var picked_pid: int = 0
				for pr_d in provs_ow:
					if (
						pr_d is Dictionary
						and str((pr_d as Dictionary).get("kind", "")) == "settlement"
						and int((pr_d as Dictionary).get("id", 0)) > 0
					):
						picked_pid = int((pr_d as Dictionary).get("id", 0))
						break
				if picked_pid <= 0 and not provs_ow.is_empty() and provs_ow[0] is Dictionary:
					picked_pid = int((provs_ow[0] as Dictionary).get("id", 1))
				win_subj = str(maxi(1, picked_pid))
		ms._open_window(win_kind, win_subj, win_sec, ms._end_turn)
		await ms._frames(3)
		var ch: PackedStringArray = ms._arg_value("--window-chooser", "").split(":")
		if ch[0] != "" and ms._win.current() is CharacterWindow:
			(ms._win.current() as CharacterWindow).call("_open_chooser", ch[0], int(ch[1]) if ch.size() > 1 else 0)
			await ms._frames(3)
			ms._win.current().jump_to("cong_phap")
		if ms._args.has("--window-expand") and ms._win.current() is InventoryWindow:
			var inv_v: Dictionary = GameQuery.inventory(ms.session)
			if not Array(inv_v.get("items", [])).is_empty():
				(ms._win.current() as InventoryWindow).call("_toggle_row", str(inv_v.items[0].id))
		await ms._frames(3)
	if ms._args.has("--window-actions-smoke"):
		var dv0: Dictionary = GameQuery.dao_do(ms.session)
		var manual: String = ""
		for it in Array(GameQuery.inventory(ms.session).get("items", [])):
			if str(it.kind) == "cong_phap":
				manual = str(it.id)
		var steps: Array = [
			["character", "set_slot", ["aux", 0, "", false]],
			["character", "breakthrough", [false, true]],
			["inventory", "learn", [manual]],
			["inventory", "equip", ["no_such_item", ""]],
			["inventory", "unequip", ["no_such_item"]],
			["inventory", "use_item", ["no_such_item", ""]],
			["inventory", "nurture", ["no_such_item"]],
			["sect", "promote", []],
			["sect", "join_sect", [""]],
			["sect", "leave_sect", [false]],
			["abode", "raise_abode", []],
			["abode", "build_work", ["tended_abode", ""]],
			["abode", "formation_build", ["no_such_array"]],
			["abode", "abode_sleep", ["tended_abode", ""]],
			["abode", "claim_abode", []],
			["dao_do", "tree_apply", [[int(Array(dv0.get("frontier", [0]))[0])]]]
		]
		for st in steps:
			ms._on_window_action(str(st[0]), str(st[1]), Array(st[2]))
			await ms._wait_job()
			await ms._frames(1)
			print("ACTION %s.%s -> %s" % [st[0], st[1], ms._last_action_line])
		ms.get_tree().quit()
		return
	if ms._args.has("--menu-roundtrip"):
		var before: Dictionary = StateSnapshot.take(ms.session)
		ms._open_menu("save", null)
		ms._on_save_requested("Roundtrip test", "roundtrip_test")
		await ms._wait_job()
		await ms._frames(2)
		print("ROUNDTRIP save status: %s" % ms._menu.status_text())
		ms._on_load_requested("roundtrip_test")
		await ms._wait_job()
		await ms._frames(2)
		var after: Dictionary = StateSnapshot.take(ms.session)
		print(
			(
				"ROUNDTRIP load: menu open %s, same player %s, same clock %s, same stones %s"
				% [
					str(ms._menu.visible),
					str(before.get("name") == after.get("name")),
					str(GameQuery.clock(ms.session).label),
					str(before.get("linh_thach") == after.get("linh_thach"))
				]
			)
		)
		ms._centre.hide_window()
		ms._on_centre_closed()
		ms._open_menu("load", null)
		await ms._frames(5)
	if ms._args.has("--pin-nearby"):
		var near: Array = GameQuery.people_at(ms.session, ms._here_id())
		if not near.is_empty():
			ms._on_pin(str(near[0].id), true)
		await ms._frames(3)
	if ms._arg_value("--open-person", "") != "":
		var who: String = ms._arg_value("--open-person", "here")
		if who == "here":
			var hp: Array = GameQuery.people_at(ms.session, ms._here_id())
			who = str(hp[0].id) if not hp.is_empty() else ""
		if who != "":
			ms._open_person(who, ms._end_turn)
		await ms._frames(4)
	if ms._arg_value("--open-full", "") != "":
		ms._open_full(ms._arg_value("--open-full", "abode"))
		await ms._frames(4)
	if ms._args.has("--dao-do-plan") and ms._full.current() is DaoDoScreen:
		var fr: Array = Array(GameQuery.dao_do(ms.session).get("frontier", []))
		if not fr.is_empty():
			ms._dao_do_screen.call("_on_click", int(fr[0]))
			await ms._frames(2)
			var hov: int = int(fr[1]) if fr.size() > 1 else int(fr[0])
			ms._dao_do_screen.call("_show_card", hov, ms._dao_do_screen.canvas().screen_pos_of(hov))
		await ms._frames(4)
	if ms._args.has("--dao-do-side-trees"):
		if ms._perk_picker != null and ms._perk_picker.visible:
			ms._perk_picker.close_picker()
		ms._open_full("dao_do")
		ms._hint_banner.clear_hint()
		await ms._frames(2)
		var st_fix: Dictionary = ms._dao_do_side_trees_fixture()
		ms._dao_do_screen.side_trees_reader = func() -> Dictionary: return st_fix
		var dv_st: Dictionary = GameQuery.dao_do(ms.session)
		dv_st.merge(
			{
				"points": int(st_fix.get("points", 8)),
				"open_marks_count": int(st_fix.get("open_dao_marks", 5)),
				"side_tree_points_spent": int(st_fix.get("side_tree_points_spent", 4)),
				"points_total": int(st_fix.get("points_total", 17))
			},
			true
		)
		ms._dao_do_screen.show_view(dv_st, DaoDoScreen.TAB_SIDE_TREES, false)
		await ms._frames(2)
		ms._dao_do_screen.side_tree_view().plan_add_rank("edge_1")
		ms._dao_do_screen.side_tree_view().plan_add_rank("pierce_2")
		ms._hint_banner.clear_hint()
		await ms._frames(4)
	if ms._args.has("--dao-do-polish"):
		if ms._perk_picker != null and ms._perk_picker.visible:
			ms._perk_picker.close_picker()
		ms._open_full("dao_do")
		ms._hint_banner.clear_hint()
		await ms._frames(2)
		var st_fix2: Dictionary = ms._dao_do_side_trees_fixture()
		ms._dao_do_screen.side_trees_reader = func() -> Dictionary: return st_fix2
		var dv_p: Dictionary = GameQuery.dao_do(ms.session)
		dv_p["points"] = maxi(7, int(dv_p.get("points", 0)))
		dv_p["side_tree_points_spent"] = 3
		dv_p["points_total"] = int(dv_p["points"]) + int(dv_p.get("open_marks_count", 0)) + 3
		dv_p["bt_tree_summary"] = {"raw_sum": 10.5, "curved_bt_tree": 6.7, "k": 8.0}
		dv_p["capabilities"] = [
			{
				"id": 2,
				"name": "Thần Thức Phân Hóa",
				"name_en": "Divided Divine Sense",
				"rule_text": "+1 magic treasure slot and +20% divine sense.",
				"suppressed": false,
				"reason": ""
			},
			{
				"id": 20,
				"name": "Liễm Tức Ẩn Thân",
				"name_en": "Concealed Breath",
				"rule_text": "Others see you two stages lower; hostile events -30% frequency.",
				"suppressed": true,
				"reason": "Suppressed by Sun That Never Sets (Bất Lạc Nhật): Concealed Breath cannot act."
			},
		]
		ms._dao_do_screen.show_view(dv_p, DaoDoScreen.TAB_DAO_DO, false)
		await ms._frames(2)
		var fr_p: Array = Array(dv_p.get("frontier", []))
		if not fr_p.is_empty():
			ms._dao_do_screen.call("_on_click", int(fr_p[0]))
			await ms._frames(2)
			var cv_p: DaoDoCanvas = ms._dao_do_screen.canvas()
			var hov_p: int = int(fr_p[1]) if fr_p.size() > 1 else int(fr_p[0])
			var card_anchor: Vector2 = (
				Vector2(maxf(20.0, cv_p.size.x - 360.0), 110.0)
				if cv_p.size.x < 1500.0
				else Vector2(cv_p.size.x * 0.68, cv_p.size.y * 0.42)
			)
			ms._dao_do_screen.call("_show_card", hov_p, card_anchor)
			await ms._frames(1)
		var pts_ctl: Control = ms._dao_do_screen.points_counter_control()
		_open_kb_tip(ms, pts_ctl, ms._dao_do_screen.points_tooltip_content())
		if ms._tips != null and pts_ctl != null:
			var tip_v: Control = ms._tips.view(0)
			if tip_v != null:
				var anchor_ctl: Control = pts_ctl.get_parent().get_parent() as Control
				var pts_r: Rect2 = (anchor_ctl if anchor_ctl != null else pts_ctl).get_global_rect()
				var vp_sz: Vector2 = ms.get_viewport_rect().size
				var tx: float = clampf(pts_r.position.x, 16.0, maxf(16.0, vp_sz.x - tip_v.size.x - 16.0))
				var ty: float = minf(maxf(74.0, vp_sz.y - tip_v.size.y - 16.0), pts_r.end.y + 8.0)
				tip_v.global_position = Vector2(tx, ty)
		ms._hint_banner.clear_hint()
		await ms._frames(4)
	if ms._args.has("--abode-fixture"):
		ms._open_full("abode")
		ms._full.open_view("abode", AbodeScreen.sample_view())
		await ms._frames(4)
	if ms._args.has("--inventory-fixture"):
		var iw: GameWindow = await _open_win_fx(
			ms, "inventory", "", "", InventoryWindow.sample_view(ms._args.has("--crowded"))
		)
		if iw != null:
			iw.call("_toggle_row", "a1")
		await ms._frames(4)
	if ms._args.has("--relationships-fixture"):
		await _open_win_fx(ms, "relationships", "", "", ms._relationships_fixture())
		await ms._frames(4)
	var codex_fix_val: String = ms._arg_value("--codex-fixture", "")
	if ms._args.has("--codex-fixture") or codex_fix_val != "":
		var fx_book: String = codex_fix_val if codex_fix_val != "" else "secrets"
		await _open_win_fx(ms, "codex", fx_book, "", ms._codex_fixture(fx_book), true)
		await ms._frames(4)
	if ms._args.has("--toast-fixture"):
		_push_toasts(ms, ms._achievement_toast_fixture())
		await ms._frames(4)
	if ms._args.has("--quarantine-fixture"):
		if ms._profile_notice_panel == null or not is_instance_valid(ms._profile_notice_panel):
			(
				ms
				. _show_profile_notice_alert(
					[
						"Achievements file was unreadable; started with an empty Achievements record and saved a backup at user://achievements.json.corrupt.1733000000.bak."
					]
				)
			)
		await ms._frames(4)
	if ms._args.has("--succession-fixture"):
		ms._open_full_fixture("succession", ms._succession_fixture())
		await ms._frames(4)
	if ms._args.has("--tribulation-confirm-fixture"):
		ms._open_full_fixture("tribulation", ms._tribulation_confirm_fixture())
		await ms._frames(4)
	if ms._args.has("--tribulation-result-fixture"):
		ms._open_full_fixture("tribulation", ms._tribulation_result_fixture())
		await ms._frames(4)
	if ms._args.has("--hud-tooltip-fixture"):
		_push_toasts(ms, ms._achievement_toast_fixture().slice(0, 1))
		var cult_tip: Variant = ms._tip_cultivation(Vector2.ZERO)
		if cult_tip is Dictionary:
			_open_kb_tip(ms, ms._box_cult, cult_tip as Dictionary)
		await ms._frames(4)
	var batch_spec: String = ms._arg_value("--batch-fixtures", "")
	if batch_spec != "":
		await _run_batch_fixtures(ms, batch_spec)
		ms.get_tree().quit()
		return
	if ms._arg_value("--open-menu", "") != "":
		ms._open_menu(ms._arg_value("--open-menu", "menu"), null, ms._args.has("--menu-fight"))
		await ms._frames(5)
	if ms._args.has("--formations-fixture"):
		for fid in ["luong_nghi", "tam_tai", "loi_dinh", "ngu_hanh", "quy_giap"]:
			ms.session.learn_diagram(fid)
		ms.session.set_diagram(ms._arg_value("--formation", "luong_nghi"))
		ms._open_window("character", "", "formation", ms._end_turn)
		await ms._frames(4)
	if ms._args.has("--formation-gallery"):
		var grid := GridContainer.new()
		grid.columns = 10
		grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		grid.add_theme_constant_override("h_separation", 2)
		grid.add_theme_constant_override("v_separation", 2)
		ms.add_child(grid)
		var cell_sz := Vector2(ms.get_viewport_rect().size.x / 10.0 - 2.0, ms.get_viewport_rect().size.y / 5.0 - 2.0)
		for fv in GameQuery.formation_catalogue(ms.session):
			var b := FormationBoard.new()
			b.node_px = 12.0
			b.labels = false
			b.custom_minimum_size = cell_sz
			b.show_view(fv)
			grid.add_child(b)
		await ms._frames(4)
	if ms._args.has("--practice-fight"):
		var hp2: Array = GameQuery.people_at(ms.session, ms._here_id())
		if not hp2.is_empty():
			ms._open_practice_fight(str(hp2[0].id))
			await ms._frames(3)
			ms._fight.call("_seek", float(ms._arg_value("--fight-at-ms", "6000")))
			await ms._frames(4)
	if ms._args.has("--open-dropdown"):
		var opts: Array = ms.find_children("*", "OptionButton", true, false).filter(
			func(o): return (o as Control).is_visible_in_tree()
		)
		if not opts.is_empty():
			(opts[0] as OptionButton).show_popup()
		await ms._frames(4)
	if ms._arg_value("--zoom", "") == "region":
		ms._toggle_zoom()
	var zpx: float = float(ms._arg_value("--zoom-px", "0"))
	if zpx > 0.0 or ms._args.has("--cb"):
		ms._apply_accessibility(true, ms._args.has("--cb"))
		ms._refresh()
	if zpx > 0.0:
		var here: Dictionary = GameQuery.here(ms.session)
		if here.has("tile"):
			ms._map.set_region_zoom(true, Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5))
		ms._map.zoom_by(zpx / ms._map.tile_scale())
		await ms._frames(3)
	var bench: int = int(ms._arg_value("--pan-bench", "0"))
	if bench > 0:
		await _run_pan_bench(ms, bench)
		ms.get_tree().quit()
		return
	var turns: int = int(ms._arg_value("--turns", "0"))
	for t in turns:
		await ms._demo_answer_events(ProjectSettings.globalize_path("user://"), "turns")
		await ms._demo_wait_cooldown()
		var t0: int = Time.get_ticks_msec()
		ms._try_end_turn()
		if t == turns - 1 and ms._args.has("--quit-in-turn"):
			await ms._frames(30)
			print("TURN %d quitting while it resolves" % (t + 1))
			ms.get_tree().quit()
			return
		await ms._wait_job()
		print("TURN %d End turn wait %d ms" % [t + 1, Time.get_ticks_msec() - t0])
		await ms._frames(3)
		await ms._demo_close_centre()
	var resize: String = ms._arg_value("--resize-to", "")
	if resize != "":
		var wh: PackedStringArray = resize.split("x")
		ms.get_window().size = Vector2i(int(wh[0]), int(wh[1]))
		await ms._frames(10)
	if ms._args.has("--tip"):
		ms._stones.grab_focus()
		await ms._frames(2)
		await ms._key(KEY_Q)
		await ms._key(KEY_ENTER)
	var ctx_tile_s: String = ms._arg_value("--open-map-context", "")
	if ctx_tile_s != "":
		var parts: PackedStringArray = ctx_tile_s.split(",")
		var target_tile := Vector2i(-1, -1)
		if parts.size() >= 2:
			target_tile = Vector2i(int(parts[0]), int(parts[1]))
		else:
			var here_d: Dictionary = GameQuery.here(ms.session)
			if here_d.has("tile") and Array(here_d["tile"]).size() >= 2:
				target_tile = Vector2i(int(here_d["tile"][0]), int(here_d["tile"][1]))
		if target_tile.x >= 0 and target_tile.y >= 0:
			if zpx > 0.0:
				ms._map.set_region_zoom(true, Vector2(target_tile) + Vector2(0.5, 0.5))
				ms._map.zoom_by(zpx / ms._map.tile_scale())
				await ms._frames(4)
			var local_p: Vector2 = ms._map.tile_to_local(target_tile)
			var info: Dictionary = ms._map.context_info_at(local_p)
			ms._on_map_context_requested(ms._map.global_position + local_p, info)
			await ms._frames(4)
	var tile_det_s: String = ms._arg_value("--open-tile-details", "")
	if tile_det_s != "":
		var parts: PackedStringArray = tile_det_s.split(",")
		var target_tile := Vector2i(-1, -1)
		if parts.size() >= 2:
			target_tile = Vector2i(int(parts[0]), int(parts[1]))
		else:
			var here_d: Dictionary = GameQuery.here(ms.session)
			if here_d.has("tile") and Array(here_d["tile"]).size() >= 2:
				target_tile = Vector2i(int(here_d["tile"][0]), int(here_d["tile"][1]))
		if target_tile.x >= 0 and target_tile.y >= 0:
			if zpx > 0.0:
				ms._map.set_region_zoom(true, Vector2(target_tile) + Vector2(0.5, 0.5))
				ms._map.zoom_by(zpx / ms._map.tile_scale())
				await ms._frames(4)
			ms._open_tile_details(target_tile, ms._map)
			await ms._frames(4)
	await ms._frames(20)
	await RenderingServer.frame_post_draw
	print(
		(
			"SCALE window=%s factor=%.3f layout=%s end_turn_font=%d"
			% [
				str(ms.get_window().size),
				ms.get_window().content_scale_factor,
				str(ms.size),
				ms._end_turn.get_theme_font_size("font_size")
			]
		)
	)
	var shots: String = ms._arg_value("--shots", "")
	if shots != "":
		await _run_multi_shots(ms, path, shots)
		ms.get_tree().quit()
		return
	ms.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	ms.get_tree().quit()


static func _run_pan_bench(ms: Variant, bench: int) -> void:
	await ms._frames(30)
	var frames: Array = []
	var draws: Array = []
	var parts: Dictionary = {}
	var last: int = Time.get_ticks_usec()
	var zoom_bench: bool = ms._args.has("--zoom-bench")
	for i in bench:
		if zoom_bench:
			ms._map.zoom_by(1.04 if (i / 90) % 2 == 0 else 1.0 / 1.04, ms._map.size * 0.5)
		else:
			ms._map._center += Vector2(0.25, 0.08) * (1.0 if (i / 120) % 2 == 0 else -1.0)
			ms._map._relayout()
		await ms.get_tree().process_frame
		for k in ms._map.draw_parts:
			parts[k] = int(parts.get(k, 0)) + int(ms._map.draw_parts[k])
		var now: int = Time.get_ticks_usec()
		frames.append(now - last)
		draws.append(ms._map.draw_usec)
		last = now
	frames.sort()
	draws.sort()
	var mean := func(a: Array) -> float:
		return float(a.reduce(func(x, y): return x + y, 0)) / maxf(1.0, a.size()) / 1000.0
	print(
		(
			"PANBENCH px %.1f known %d frames %d: frame mean %.1f ms p95 %.1f ms max %.1f ms (%.0f fps); map draw mean %.1f ms p95 %.1f ms"
			% [
				ms._map.tile_scale(),
				ms._known_cache.size(),
				bench,
				mean.call(frames),
				frames[int(frames.size() * 0.95)] / 1000.0,
				frames[-1] / 1000.0,
				1000.0 / maxf(0.001, mean.call(frames)),
				mean.call(draws),
				draws[int(draws.size() * 0.95)] / 1000.0
			]
		)
	)
	print(
		"PANBENCH parts (mean ms): ",
		", ".join(parts.keys().map(func(k): return "%s %.1f" % [k, float(parts[k]) / bench / 1000.0]))
	)


static func _run_multi_shots(ms: Variant, path: String, shots: String) -> void:
	ms._apply_accessibility(true, ms._args.has("--cb"))
	if ms._arg_value("--alive-at", "") != "" and ms._map.alive_layer() != null:
		ms._map.alive_layer().set_reduced_motion(false)
		ms._map.alive_layer().set_clock(float(ms._arg_value("--alive-at", "0")))
	if ms._arg_value("--place", "") != "":
		ms._open_place_by_continent_id(int(ms._arg_value("--place", "0")))
	if ms._arg_value("--province", "") != "":
		ms._open_province(int(ms._arg_value("--province", "0")))
		if ms._arg_value("--province-tab", "") != "":
			ms._province.jump_to(
				str(ProvinceWindow.SECTIONS[clampi(int(ms._arg_value("--province-tab", "0")), 0, 4)][0])
			)
	if ms._arg_value("--map-mode", "") != "":
		ms._set_province_mode(ms._arg_value("--map-mode", ""))
	if ms._arg_value("--season", "") != "":
		ms._season_shot = int(ms._arg_value("--season", "0"))
		ms._map.set_season(ms._season_shot)
	for item in shots.split(","):
		var kv: PackedStringArray = item.split(":")
		var px: float = float(kv[1]) if kv.size() > 1 else 0.0
		ms._map.zoom_fit()
		if px > 0.0:
			var here: Dictionary = GameQuery.here(ms.session)
			if kv.size() > 3:
				ms._map.set_region_zoom(true, Vector2(float(kv[2]), float(kv[3])) + Vector2(0.5, 0.5))
			elif here.has("tile"):
				ms._map.set_region_zoom(true, Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5))
			ms._map.zoom_by(px / ms._map.tile_scale())
		ms._refresh()
		await ms._frames(4)
		var waited: int = 0
		while ms._map.hi_probe().active and (int(ms._map.hi_probe().pending) > 0 or waited < 3) and waited < 600:
			await ms.get_tree().process_frame
			waited += 1
		await ms._frames(2)
		var al: AliveLayer = ms._map.alive_layer()
		print(
			(
				"SHOT %s px %.1f weight %.2f streamed %s alive %s"
				% [
					kv[0],
					ms._map.tile_scale(),
					ms._map.near_weight(),
					str(ms._map.hi_probe()),
					(
						"off"
						if al == null
						else ("running %s smoke %d t %.1f" % [str(al.is_running()), al.smoke_count(), al.clock()])
					)
				]
			)
		)
		await RenderingServer.frame_post_draw
		ms.get_viewport().get_texture().get_image().save_png(
			ProjectSettings.globalize_path(path.get_basename() + "-" + kv[0] + ".png")
		)


static func _run_batch_fixtures(ms: Variant, batch_spec: String) -> void:
	for entry in batch_spec.split(",", false):
		var eq: int = entry.find("=")
		if eq <= 0:
			continue
		var tag_k: String = entry.substr(0, eq).strip_edges()
		var out_p: String = entry.substr(eq + 1).strip_edges()
		_reset_batch(ms)
		await ms._frames(2)
		match tag_k:
			"tribulation_confirm":
				ms._open_full_fixture("tribulation", ms._tribulation_confirm_fixture())
			"tribulation_result":
				ms._open_full_fixture("tribulation", ms._tribulation_result_fixture())
			"tk_step1_confirm_vi", "tk_step1_confirm_en", "tk_step2_confirm_vi", "tk_step2_confirm_en":
				var tk_loc: String = "vi" if tag_k.ends_with("_vi") else "en"
				var tk_sid: String = "ket_dan_to_nguyen_anh" if tag_k.contains("step1") else "nguyen_anh_to_hoa_than"
				ms._settings.set_value("locale", tk_loc)
				await ms._frames(2)
				ms._open_full_fixture("tribulation", ms._tribulation_confirm_fixture(tk_sid))
				await ms._frames(4)
				ms._hint_banner.clear_hint()
				if tag_k == "tk_step1_confirm_en" or tag_k == "tk_step2_confirm_vi":
					var bpool: Control = ms._tribulation_screen.find_child("BossPool", true, false) as Control
					if bpool != null:
						var rel_y: float = (
							bpool.global_position.y
							- ms._tribulation_screen.scroll.global_position.y
							+ float(ms._tribulation_screen.scroll.scroll_vertical)
						)
						ms._tribulation_screen.scroll.scroll_vertical = maxi(0, int(rel_y) - 8)
					else:
						ms._tribulation_screen.scroll.scroll_vertical = 760
					await ms._frames(3)
					var card_id: String = (
						"BossCard_tk_na_canh_loi_chuy"
						if tk_sid == "ket_dan_to_nguyen_anh"
						else "BossCard_tk_kim_loi_ton"
					)
					var bcard: Control = ms._tribulation_screen.find_child(card_id, true, false) as Control
					if bcard != null:
						var tip_v: Variant = bcard.get_meta(TooltipLayer.META, {})
						if tip_v is Dictionary and not (tip_v as Dictionary).is_empty():
							_open_kb_tip(ms, bcard, tip_v as Dictionary)
			"tk_step1_result_vi", "tk_step2_result_en":
				var r_loc: String = "vi" if tag_k.ends_with("_vi") else "en"
				var r_sid: String = "ket_dan_to_nguyen_anh" if tag_k.contains("step1") else "nguyen_anh_to_hoa_than"
				ms._settings.set_value("locale", r_loc)
				await ms._frames(2)
				ms._open_full_fixture("tribulation", ms._tribulation_result_fixture(r_sid))
				await ms._frames(4)
				ms._hint_banner.clear_hint()
				ms._tribulation_screen.scroll.scroll_vertical = 220
			"codex_books":
				await _open_win_fx(ms, "codex", "secrets", "", ms._codex_fixture("secrets"))
			"achievements_codex":
				await _open_win_fx(ms, "codex", "achievements", "", ms._codex_fixture("achievements"), true)
			"achievements_toast":
				_push_toasts(ms, ms._achievement_toast_fixture())
			"achievements_quarantine":
				(
					ms
					. _show_profile_notice_alert(
						[
							"Achievements file was unreadable; started with an empty Achievements record and saved a backup at user://achievements.json.corrupt.1733000000.bak."
						]
					)
				)
			"codex_succession":
				ms._open_full_fixture("succession", ms._succession_fixture())
				ms._succession_screen.select_heir("h_kd")
				ms._succession_screen.set_perk_extra(1)
			"events_card":
				var efx: Dictionary = ms._event_card_fixture()
				ms._centre.show_event(efx.event, efx.odds)
			"events_mercy":
				var mfx: Dictionary = ms._event_mercy_fixture()
				ms._centre.show_mercy_result(
					mfx.title, mfx.check_line, mfx.effect_lines, mfx.outcome_text, mfx.mercy_info
				)
			"quests_offer":
				await _open_win_fx(ms, "quests", "", "offers", ms._quests_offer_fixture(), true)
			"quests_journal":
				await _open_win_fx(ms, "quests", "", "journal", ms._quests_journal_fixture(), true)
				ms._outliner.set_open(true)
				ms._outliner.show_view(ms._outliner_quests_fixture())
			"news_chronicle":
				await _open_win_fx(ms, "news", "", "all", ms._news_chronicle_fixture(), true)
			"beasts_tab1", "beasts_tab2", "beasts_picker":
				ms._close_z7_companion_modals()
				ms._sync_compact_windows(false)
				if ms._beasts_win != null and "cfg" in ms._beasts_win:
					ms._beasts_win.set("cfg", ms._wcfg)
				ms._win.open_view(
					"beasts",
					ms._BeastsWindow.sample_view(),
					"insects" if tag_k == "beasts_tab2" else "beasts",
					ms._end_turn
				)
				await ms._frames(2)
				if tag_k == "beasts_picker" and ms._mat_picker != null:
					ms._mat_picker.call(
						"open_picker",
						ms._BeastsWindow.sample_material_picker_view("colony"),
						{"title": ms._t("ui.map.devouring_evolution_thiet_khai_giap_trung_t2"), "current_count": 620},
						ms._end_turn
					)
					ms._mat_picker.call("set_item_qty", "m_tukim", 1)
					ms._process_dim()
					await ms._frames(2)
			"talisman_tab1", "talisman_tab2", "talisman_tab3", "talisman_confirm_seal", "talisman_locked_tab3":
				const TVARS := {
					"talisman_tab2": "tab2",
					"talisman_tab3": "tab3",
					"talisman_confirm_seal": "confirm_seal",
					"talisman_locked_tab3": "locked_tab3"
				}
				ms._talisman_screen.preview_reader = Callable()
				ms._talisman_screen.seal_preview_reader = Callable()
				ms._talisman_screen.reduced_motion = true
				ms._talisman_screen.layout_w = ms.get_viewport_rect().size.x
				ms._open_full_fixture("talismans", ms._TalismanScreen.sample_view(str(TVARS.get(tag_k, "default"))))
			"talisman_touchpoints_combat":
				_close_overlays(ms, true)
				var cv_tp: Dictionary = GameQuery.character(ms.session, "")
				cv_tp["talisman_pouch"] = {
					"slotted_combat":
					[
						{
							"template": "kim_cuong",
							"name": "Kim Cương Phù",
							"tier": 2,
							"owned_qty": 5,
							"guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
						},
						{
							"template": "than_hanh",
							"name": "Thần Hành Phù",
							"tier": 2,
							"owned_qty": 4,
							"guard_spec": [{"read": "fight.time", "op": ">=", "value": 5.0}]
						},
					],
					"slot_cap": 2,
					"free_slots_talisman": 1,
					"fight_stock_cap": 3,
					"realm_index": 2,
					"slotted_phu_bao":
					{
						"item_id": "pb_fx_1",
						"name": "Thanh Long Kiếm Phù Bảo",
						"tier": 3,
						"charges": 2,
						"max_charges": 3,
						"blind_auto_arm": true,
						"pb_windup_s": 1.5,
						"qi_cost_share": 0.35,
						"guard_spec": [{"read": "fight.time", "op": ">=", "value": 0.0}]
					},
					"owned_combat":
					[
						{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "slotted": true},
						{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "owned_qty": 4, "slotted": true},
						{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 2, "owned_qty": 6, "slotted": false},
					],
					"owned_phu_baos":
					[
						{
							"item_id": "pb_fx_1",
							"name": "Thanh Long Kiếm Phù Bảo",
							"tier": 3,
							"charges": 2,
							"max_charges": 3,
							"slotted": true
						}
					],
				}
				ms._win.open_view("character", cv_tp, "formation", ms._end_turn)
				var cw_cur: Node = ms._win.current()
				if cw_cur is CharacterWindow:
					(cw_cur as CharacterWindow).set_guard_inspector_open(true, "phu_bao")
					await ms._frames(2)
					var target_c: Control = (
						(cw_cur as CharacterWindow).find_child(
							"TalismanPouchRow" if (cw_cur as CharacterWindow).compact else "GuardInspectorPanel",
							true,
							false
						)
						as Control
					)
					if target_c != null:
						(cw_cur as CharacterWindow).scroll.ensure_control_visible(target_c)
				await ms._frames(2)
			"talisman_touchpoints_fight":
				_close_overlays(ms)
				var pl_port: Dictionary = GameQuery.character(ms.session, "").get("portrait", {})
				var pl_key: String = PortraitPicker.key_for(pl_port)
				var foe_port: Dictionary = {}
				for np_raw in GameQuery.people_at(ms.session, ms._here_id()):
					if not (np_raw is Dictionary):
						continue
					var np_id: String = str((np_raw as Dictionary).get("id", ""))
					if np_id == "":
						continue
					var cand_p: Dictionary = GameQuery.character(ms.session, np_id).get("portrait", {})
					var cand_k: String = PortraitPicker.key_for(cand_p)
					if cand_k != "" and cand_k != pl_key:
						foe_port = cand_p
						break
				if foe_port.is_empty():
					var fallback_cands: Array[Dictionary] = [
						{"id": "hac_sat_dao_nhan_rival", "sex": "m", "look": "elder", "dress": "loose", "tier": "mid", "realm": 2, "age": 68},
						{"id": "hac_sat_dao_nhan_alt", "sex": "m", "look": "prime", "dress": "sect", "tier": "high", "realm": 2, "age": 48},
						{"id": "hac_sat_dao_nhan_fem", "sex": "f", "look": "prime", "dress": "loose", "tier": "mid", "realm": 2, "age": 42},
					]
					for fc in fallback_cands:
						var fk: String = PortraitPicker.key_for(fc)
						if fk != "" and fk != pl_key:
							foe_port = fc
							break
					if foe_port.is_empty():
						foe_port = fallback_cands[0]
				var fx_fight := {
					"winner": "A",
					"ending": "knockout",
					"seconds": 12.0,
					"blind": true,
					"tribulation_wave": 2,
					"tribulation_wave_count": 3,
					"a":
					{
						"name": "Lâm Phong",
						"realm": "Trúc Cơ",
						"roots": "Kim · Hỏa",
						"portrait": pl_port,
						"max_hp": 1200.0,
						"max_qi": 800.0,
						"arts": [],
						"wards": [],
						"talismans":
						[
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 2},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "remaining": 3}
						],
						"phu_bao":
						{
							"name": "Thanh Long Kiếm Phù Bảo",
							"tier": 3,
							"owner_realm": 2,
							"gap": 1,
							"charges": 2,
							"start_charges": 3,
							"max_charges": 3,
							"armed": true
						}
					},
					"b":
					{
						"name": "Hắc Sát Đạo Nhân",
						"realm": "Trúc Cơ",
						"roots": "Thổ",
						"portrait": foe_port,
						"max_hp": 1100.0,
						"max_qi": 700.0,
						"arts": [],
						"wards": []
					},
					"rows":
					[
						{"t_ms": 0, "side": "A", "other": "B", "kind": "pulse", "art": "", "values": [1200.0, 800.0]},
						{"t_ms": 0, "side": "B", "other": "A", "kind": "pulse", "art": "", "values": [1100.0, 700.0]},
						{
							"t_ms": 2000,
							"side": "A",
							"other": "B",
							"kind": "pb_start",
							"art": "phu_bao",
							"values": [240.0, 95.0, 3500.0]
						},
						{"t_ms": 4000, "side": "A", "other": "B", "kind": "talisman", "art": "kim_cuong", "values": []},
						{
							"t_ms": 12000,
							"side": "A",
							"other": "B",
							"kind": "pulse",
							"art": "",
							"values": [910.0, 420.0]
						},
						{"t_ms": 12000, "side": "B", "other": "A", "kind": "pulse", "art": "", "values": [0.0, 120.0]},
					],
					"talisman_usages": [{"template": "kim_cuong", "name": "Kim Cương Phù", "fired": 2, "preserved": 1}],
					"phu_bao_charges_used": 1,
					"blood_essence_hp_paid": 95.0,
					"talisman_non_fire_reasons": {"A": ["Guard not met", "Blind Auto-Arm OFF"], "B": []},
				}
				ms._fight.open_fight(fx_fight, "Blind")
				ms._fight._skip()
				await ms._frames(2)
			"talisman_touchpoints_inventory":
				_close_overlays(ms, true)
				var inv_fx: Dictionary = InventoryWindow.sample_view(false)
				var items_fx: Array = Array(inv_fx.get("items", []))
				(
					items_fx
					. append_array(
						[
							{
								"id": "pb_inv_1",
								"kind": "talisman",
								"template": "phu_bao",
								"name": "Thanh Long Kiếm Phù Bảo",
								"rarity": 5,
								"qty": 1,
								"is_phu_bao": true,
								"charges": 2,
								"max_charges": 3,
								"base_value": 1500,
								"equipped": false,
								"slot": "",
								"known": false,
								"fact": "Phù Bảo · 2/3 charges",
								"fits": [],
								"displaces": {},
								"compare": [],
								"verbs": [],
								"icon": "res://assets/icons/items/talisman_pha_canh.png"
							},
							{
								"id": "pat_inv_1",
								"kind": "talisman_pattern",
								"template": "kim_cuong",
								"name": "Kim Cương Phù Pattern",
								"rarity": 3,
								"qty": 1,
								"equipped": false,
								"slot": "",
								"known": false,
								"fact": "Pattern · T2",
								"fits": [],
								"displaces": {},
								"compare": [],
								"verbs": [{"id": "learn_talisman_pattern", "label": "Learn Pattern", "reason": ""}],
								"icon": "res://assets/icons/items/talisman_pha_canh.png"
							},
							{
								"id": "mat_res_1",
								"kind": "material",
								"name": "Lôi Kích Mộc",
								"rarity": 4,
								"qty": 1,
								"reserved_sealing": true,
								"sellable": false,
								"equipped": false,
								"slot": "",
								"known": false,
								"fact": "Reserved for sealing",
								"fits": [],
								"displaces": {},
								"compare": [],
								"verbs": [],
								"icon": "res://assets/icons/items/material_tinh_thiet.png"
							},
						]
					)
				)
				inv_fx["items"] = items_fx
				inv_fx = InventoryWindow.enrich_from_talismans(
					inv_fx, {"templates": [], "known_patterns": []}, {"slotted_phu_bao": {"item_id": "pb_inv_1"}}
				)
				ms._win.open_view("inventory", inv_fx, "talisman", ms._end_turn)
				if ms._win.current() is InventoryWindow:
					(ms._win.current() as InventoryWindow)._toggle_row("pb_inv_1")
				await ms._frames(2)
			"market_desktop", "market_compact_720p", "market_pavilion_and_claim":
				_close_overlays(ms, true)
				var is_cmp: bool = tag_k == "market_compact_720p"
				if is_cmp:
					if ms._settings != null:
						ms._settings.set_value("spirit_stone_format", "graded")
					ms._stones.show_value(
						HudReadouts.decompose_lt(999999, "graded", false, true),
						"▲",
						ms._t("ui.map.linh_thach") + " " + HudReadouts.format_stones_tooltip(999999)
					)
				if ms._market_win != null:
					ms._market_win.cfg = ms._wcfg
				var is_pav: bool = tag_k == "market_pavilion_and_claim"
				ms._win.open_view(
					"market",
					MarketWindow.sample_view("graded" if is_cmp else "plain", false),
					"pavilion" if is_pav else "buy",
					ms._end_turn
				)
				if ms._market_win != null:
					if is_pav:
						ms._market_win.set_claim_box_open(true)
						ms._market_win.select_item("pw_1", "pawn")
						var pb_btn: Button = ms._market_win.find_child("PawnCommitBtn", true, false) as Button
						if pb_btn != null:
							pb_btn.pressed.emit()
					else:
						ms._market_win.select_item("mat_1", "buy")
				await ms._frames(3)
			"barter_desktop", "barter_compact_720p", "barter_tier1_desktop":
				_close_overlays(ms, true)
				if ms._barter_win != null:
					ms._barter_win.cfg = ms._wcfg
				var bv_fx: Dictionary = BarterWindow.sample_view("plain", false, 18)
				ms._win.open_view(
					"barter", bv_fx, "tier1" if tag_k == "barter_tier1_desktop" else "tier2", ms._end_turn
				)
				if ms._barter_win != null:
					if tag_k == "barter_tier1_desktop":
						ms._barter_win.select_tier1_item("t1_pill_1", "buy")
					else:
						ms._barter_win.toggle_player_item("p_sword_1")
						ms._barter_win.toggle_npc_item("n_mirror_1")
						ms._barter_win.apply_appraisal(Dictionary(bv_fx.get("sample_appraisal", {})))
						ms._barter_win.match_balance()
				await ms._frames(3)
			"auction_live", "auction_settled", "auction_summary", "auction_compact_720p":
				_close_overlays(ms)
				if ms._auction_screen != null:
					ms._auction_screen.cfg = ms._wcfg
				var avar: String = (
					"lot_settled"
					if tag_k == "auction_settled"
					else ("concluded" if tag_k == "auction_summary" else "live")
				)
				ms._open_full_fixture("auction", AuctionHouse.sample_view(avar, "plain"))
				await ms._frames(3)
			"birth_perk_picker", "succession_perk_picker":
				_close_overlays(ms)
				var is_succ: bool = tag_k == "succession_perk_picker"
				var pv: Dictionary = ms._PerkPickerOverlay.sample_view(
					"succession_heir" if is_succ else "birth_fated", ms.gd
				)
				if is_succ:
					pv["resumed"] = true
				ms._perk_picker.open_picker(pv, ms._end_turn)
				ms._perk_picker.select_perk("thien_do_ky_duyen" if is_succ else "dao_cot")
				ms._process_dim()
				await ms._frames(4)
			"the_way_tab":
				ms._perk_picker.close_picker()
				ms._way_glimpse_modal.close_modal()
				ms._open_full("dao_do")
				ms._hint_banner.clear_hint()
				await ms._frames(2)
				var wf: Dictionary = ms._the_way_tab_fixture()
				var st_wf: Dictionary = ms._dao_do_side_trees_fixture()
				ms._dao_do_screen.side_trees_reader = func() -> Dictionary: return st_wf
				ms._dao_do_screen.ways_reader = func() -> Dictionary: return wf
				ms._dao_do_screen.way_effect_rules = ms._way_effect_rules_map()
				var dv_w: Dictionary = GameQuery.dao_do(ms.session)
				dv_w.merge(
					{
						"points": int(wf.get("points", 5)),
						"open_marks_count": int(wf.get("open_dao_marks", 12)),
						"side_tree_points_spent": int(wf.get("side_tree_points_spent", 4)),
						"way_points_spent": int(wf.get("way_points_spent", 26)),
						"points_total": int(wf.get("points_total", 47))
					},
					true
				)
				ms._dao_do_screen.show_view(dv_w, DaoDoScreen.TAB_THE_WAY, false)
				await ms._frames(2)
				var wgv: WayGraphView = ms._dao_do_screen.way_graph_view()
				wgv.fit_graph()
				wgv.plan_route_to(11)
				await ms._frames(2)
				wgv.fit_graph()
				wgv.call(
					"_show_card",
					155,
					Vector2(12.0, 12.0) if wgv.graph_canvas().size.x < 1200.0 else Vector2(20.0, 18.0)
				)
				if wgv._btn_capstones != null:
					_open_kb_tip(ms, wgv._btn_capstones, wgv.capstone_tooltip_content())
				ms._hint_banner.clear_hint()
				await ms._frames(4)
			"the_way_glimpse_modal":
				_close_overlays(ms)
				ms._perk_picker.close_picker()
				ms._way_glimpse_modal.open_modal(
					ms._WayGlimpseModal.sample_view(ms.gd, ["kiem", "hoa", "thoi"]), ms._end_turn
				)
				ms._way_glimpse_modal.select_way("kiem")
				ms._process_dim()
				await ms._frames(3)
				var is_wide: bool = ms.get_viewport_rect().size.x >= 1500.0
				var tip_src: Control = (
					ms._way_glimpse_modal.card_control("thoi") if is_wide else ms._way_glimpse_modal._decline_btn
				)
				var gtip: Dictionary = ms._way_glimpse_modal.card_tooltip_content("thoi")
				if not is_wide and not gtip.is_empty():
					gtip["summary"] = ""
					gtip["lines"] = Array(gtip.get("lines", [])).slice(0, 2)
				_open_kb_tip(ms, tip_src, gtip)
				ms._hint_banner.clear_hint()
				await ms._frames(4)
			"character_fate_tab":
				_close_overlays(ms, true)
				ms._perk_picker.close_picker()
				var cf_view: Dictionary = GameQuery.character(ms.session, "")
				if cf_view.get("fate") is Dictionary:
					var cf_fate: Dictionary = (cf_view["fate"] as Dictionary).duplicate(true)
					var dc_def: Dictionary = ProgressionEdges.perk(ms.gd, "dao_cot")
					cf_fate.merge(
						{
							"perks":
							[
								{
									"id": "dao_cot",
									"name": str(dc_def.get("name", "Đạo Cốt Thiên Sinh")),
									"text": str(dc_def.get("desc", ""))
								}
							],
							"edge_on": true,
							"gate_bonus_pp": ProgressionEdges.protagonist_gate_bonus(ms.gd, 0),
							"co_duyen_left": ProgressionEdges.co_duyen_limit(ms.gd, 0),
							"co_duyen_limit": ProgressionEdges.co_duyen_limit(ms.gd, 0)
						},
						true
					)
					cf_view["fate"] = cf_fate
				ms._win.open_view("character", cf_view, "fate", ms._end_turn)
				await ms._frames(4)
			"talisman_touchpoints_travel":
				_close_overlays(ms)
				(
					ms
					. _comparison
					. open(
						[
							{
								"id": "cultivate",
								"label": ms._t("ui.map.cultivate"),
								"note": ms._t("ui.map.one_season_here"),
								"enabled": true
							},
							{
								"id": "travel:north_city",
								"label": ms._t("ui.map.travel_to_bac_minh_thanh"),
								"note": ms._t("ui.map.market_bounties"),
								"enabled": true,
								"travel_talismans":
								{
									"held_suc_dia": 2,
									"held_an_than": 3,
									"suc_dia_on": true,
									"an_than_on": true,
									"is_teleport_array": false,
									"base_seasons": 2.5,
									"base_stretches": 5,
									"base_hazard_pct": 35.0
								}
							},
						],
						"travel:north_city"
					)
				)
				await ms._frames(2)
			"refining_tab1", "refining_tab2", "refining_tab3", "refining_tab4", "refining_result":
				var rfx: Dictionary = ms._RefiningWindow.sample_view()
				ms._refining_screen.preview_reader = Callable()
				ms._refining_screen.autofill_reader = Callable()
				ms._refining_screen.dismiss_result_card()
				ms._refining_screen.tab_idx = ms._RefiningWindow.TAB_FORGE
				ms._refining_screen.sub_mode = ms._RefiningWindow.SUB_TIER_RAISE
				ms._refining_screen.selected_mats = {"m_han_thiet": 14}
				ms._refining_screen.forge_bound_mode = false
				ms._refining_screen.tier = 2
				match tag_k:
					"refining_tab2":
						ms._refining_screen.tab_idx = ms._RefiningWindow.TAB_BLUEPRINTS
						ms._refining_screen.show_unknown_codex = true
						ms._refining_screen.selected_mats = {"m_han_thiet": 8, "m_thuy_ngoc": 1}
					"refining_tab3":
						ms._refining_screen.tab_idx = ms._RefiningWindow.TAB_UPGRADE
						ms._refining_screen.selected_mats = {"m_han_thiet": 6, "m_thuy_ngoc": 1}
					"refining_tab4":
						ms._refining_screen.tab_idx = ms._RefiningWindow.TAB_NATAL
						ms._refining_screen.selected_mats = {}
				ms._open_full_fixture("refining", rfx)
				if tag_k == "refining_result":
					ms._refining_screen.show_attempt_result(
						{
							"ok": true,
							"outcome_kind": "crit",
							"crit": true,
							"chance": 0.873,
							"item_id": "a_natal_sword",
							"fuel_burned": 1730,
							"commission_fee": 0,
							"xp_gained": 140.0,
							"leveled_up": true,
							"old_level": 6,
							"new_level": 7,
							"lines": ["Khí Vận Crit! Forged Cực phẩm Thanh Phong Phi Kiếm."]
						}
					)
			"refining_inv_char":
				var inv_fx: Dictionary = InventoryWindow.sample_view(false)
				inv_fx.merge(
					{
						"refining_ready": true,
						"refining_locks":
						{
							"event_waiting": false,
							"focus_yield_share": 1.0,
							"can_timed_action": true,
							"can_free_action": true
						},
						"natal":
						{"natal_item_id": "a1", "natal_seasons": 14, "natal_paused": false, "natal_bonus_pct": 14.5}
					},
					true
				)
				(
					(inv_fx["items"][0] as Dictionary)
					. merge(
						{
							"is_natal": true,
							"bound": true,
							"can_discard": true,
							"verbs":
							[
								{"id": "unequip", "label": "Unequip", "reason": ""},
								{"id": "attune_natal", "label": "Attune Natal… (1 season)", "reason": ""},
								{"id": "upgrade_temper", "label": "Upgrade / Temper…", "reason": ""},
								{"id": "discard_bound", "label": "Discard / Relinquish", "reason": ""},
							]
						},
						true
					)
				)
				inv_fx["items"].append(
					{
						"id": "bp_demo",
						"kind": "artifact_blueprint",
						"name": "Hàn Giang Ngư Kiếm Đồ Phổ",
						"rarity": 3,
						"text": "Repeatable blueprint",
						"qty": 1,
						"equipped": false,
						"slot": "",
						"known": false,
						"fact": "blueprint · grade 2",
						"fits": [],
						"displaces": {},
						"compare": [],
						"verbs": [{"id": "learn_blueprint", "label": "Learn Blueprint", "reason": ""}],
						"icon": "res://assets/icons/items/artifact_bua_ren.png"
					}
				)
				var iw_ref: GameWindow = await _open_win_fx(ms, "inventory", "", "", inv_fx)
				if iw_ref != null:
					iw_ref.call("_toggle_row", "a1")
			"refining_char":
				var cv_ref: Dictionary = CharacterWindow.enrich_from_refining(
					GameQuery.character(ms.session, ""), ms._RefiningWindow.sample_view()
				)
				cv_ref["gear"] = [
					{
						"id": "a_natal_sword",
						"name": "Thanh Phong Phi Kiếm",
						"slot": "weapon",
						"rarity": 4,
						"is_natal": true,
						"natal_seasons": 14,
						"natal_paused": false,
						"natal_bonus_pct": 14.5,
						"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png"
					}
				]
				await _open_win_fx(ms, "character", "", "equipment", cv_ref)
			"guidance_hud_z1a_hints":
				ms._toast_stack.clear_all()
				ms._toast_stack.set_deferred_mode(false)
				var sample_alerts: Array = [
					{
						"id": "event_waiting",
						"group": "blocking",
						"kind": "modal",
						"severity": "urgent",
						"icon_key": "event",
						"summary": ms._t("ui.map.event_waiting_rival_scout_on_the_ridge"),
						"target_window": "event",
						"escalate_seasons": 0
					},
					{
						"id": "lifespan_low",
						"group": "warning",
						"kind": "warning",
						"severity": "warn",
						"icon_key": "lifespan",
						"summary": ms._t("ui.map.little_lifespan_left_9_remaining"),
						"target_window": "character",
						"target_subject": "lifespan",
						"escalate_seasons": 2
					},
					{
						"id": "bottleneck_ready",
						"group": "warning",
						"kind": "bottleneck",
						"severity": "warn",
						"icon_key": "bottleneck",
						"summary": ms._t("ui.map.cultivation_full_breakthrough_ready"),
						"target_window": "character",
						"target_subject": "cultivation",
						"escalate_seasons": 2
					},
					{
						"id": "herbs_ripe",
						"group": "opportunity",
						"kind": "harvest",
						"severity": "info",
						"icon_key": "harvest",
						"summary": ms._t("ui.map.spirit_field_herbs_ready_to_harvest"),
						"target_window": "abode",
						"escalate_seasons": 0
					},
					{
						"id": "dao_do_points",
						"group": "opportunity",
						"kind": "dao_do",
						"severity": "info",
						"icon_key": "dao_do",
						"summary": ms._t("ui.map.unspent_ao_o_points_available"),
						"target_window": "dao_do",
						"escalate_seasons": 0
					},
					{
						"id": "auction_open",
						"group": "opportunity",
						"kind": "market",
						"severity": "info",
						"icon_key": "auction",
						"summary": ms._t("ui.map.triennial_pavilion_auction_is_open"),
						"target_window": "market",
						"escalate_seasons": 0
					},
				]
				ms._alert_row.show_alerts(sample_alerts, ms._is_compact(), 520.0 if ms._is_compact() else 720.0)
				ms._position_alert_row()
				ms.turn.check_focus_reason = ms._t("ui.map.bottleneck_reached")
				ms.turn.reminder_alerts = [sample_alerts[3], sample_alerts[4]]
				ms._refresh_turn_button()
				ms._toast_stack.push_toast({"text": ms._t("ui.map.free_action_120_linh_thach_bought_azure_spir")})
				ms._toast_stack.tick(0.15)
				ms._hint_banner.show_hint(
					{
						"id": "hint_first_focus_turn",
						"summary": ms._t("ui.map.pick_a_season_focus_at_bottom_right_then_pre"),
						"wiki_key": "mua"
					}
				)
				ms._layout_bottom_toolbar()
			"guidance_plant_plan":
				ms._abode_screen.manual_sow_evaluator = func(_pi: int, _hid: String) -> Dictionary:
					return {
						"ok": true,
						"downgrade": true,
						"b_plan": 2,
						"b_manual": 1,
						"warning": ms._t("ui.map.manual_sow_drops_full_pill_batches_from_2_to")
					}
				ms._open_full_fixture("abode", AbodeScreen.sample_plant_plan_view())
				ms._position_alert_row()
				var ab_node: AbodeScreen = ms._full.current() as AbodeScreen
				if ab_node != null:
					await ms._frames(3)
					var scs: Array = ab_node.find_children("*", "ScrollContainer", true, false)
					var sec_pp: Control = ab_node.find_child("Section_plant_plan", true, false) as Control
					if not scs.is_empty() and sec_pp != null:
						var sc_ab: ScrollContainer = scs[0] as ScrollContainer
						sc_ab.scroll_vertical = int(
							maxf(
								0.0,
								(
									sec_pp.get_global_rect().position.y
									- sc_ab.get_global_rect().position.y
									+ sc_ab.scroll_vertical
									- 12.0
								)
							)
						)
			"guidance_fight_prep_foreseen_vs_ambush_w6":
				var g_ev := {
					"title": ms._t("ui.map.ambush_on_the_misty_ridge"),
					"text": ms._t("ui.map.a_rival_foundation_disciple_blocks_the_mount"),
					"choices":
					[
						{
							"index": 0,
							"text": ms._t("ui.map.stand_and_fight_foreseen_duel"),
							"label": ms._t("ui.map.stand_and_fight_foreseen_duel"),
							"hint": ms._t("ui.map.foreseen_combat_laid_formation_simulated_tri"),
							"enabled": true
						},
						{
							"index": 1,
							"text": ms._t("ui.map.break_through_the_flank_ambush_clash"),
							"label": ms._t("ui.map.break_through_the_flank_ambush_clash"),
							"hint": ms._t("ui.map.ambush_combat_qualitative_band_only_zero_per"),
							"enabled": true
						},
					]
				}
				var g_odds := [
					{
						"has_fight": true,
						"fight_odds":
						{
							"mode": "trial_fights",
							"situation": "foreseen",
							"p_hat": 0.74,
							"chance": 0.74,
							"ci_95": 0.06,
							"ci_half_width": 0.06,
							"wilson_lo": 0.65,
							"samples": 24,
							"enemy_talisman_caution": false,
							"alarm_stepped": true
						}
					},
					{
						"has_fight": true,
						"fight_odds":
						{
							"mode": "qualitative_band",
							"situation": "ambush",
							"chance": -1.0,
							"band_key": "even",
							"band": "even",
							"e_qual": 0.52,
							"enemy_talisman_caution": true,
							"alarm_stepped": false
						}
					},
				]
				ms._current_event_view = g_ev.duplicate(true)
				ms._current_event_odds = g_odds.duplicate(true)
				ms._centre.show_event(g_ev, g_odds)
				ms._apply_guidance_event_card(g_ev, g_odds)
				ms._hint_banner.clear_hint()
				ms._process_dim()
			"guidance_diagram_presets":
				var cv_dp: Dictionary = GameQuery.character(ms.session, "")
				cv_dp["formations"] = CharacterWindow.sample_dual_presets_formations()
				await _open_win_fx(ms, "character", "", "formation", cv_dp)
				ms._position_alert_row()
			"l10n_typo_map", "l10n_typo_char", "l10n_typo_rel":
				TranslationServer.set_locale("vi")
				if ms._settings != null:
					ms._settings.set_value("spirit_stone_format", "graded")
				var lt_v: int = 999999999 if tag_k == "l10n_typo_char" else 99999
				ms._stones.show_value(
					HudReadouts.decompose_lt(lt_v, "graded", false, true),
					"▲",
					ms._t("ui.map.linh_thach") + (" 999.999.999" if tag_k == "l10n_typo_char" else " 99.999")
				)
				if tag_k != "l10n_typo_rel":
					ms._box_sect.visible = true
					ms._box_sect.show_value("1.240", "▲", ms._t("ui.hud.box.sect"))
				if tag_k == "l10n_typo_map":
					(
						TooltipLayer
						. set_tip(
							ms._stones,
							{
								"title": "Lạc Hà Tông (落霞宗) · Ầ Ấ Ẩ Ẫ Ậ Ự",
								"fact": "Thiên Nguyên 1204 · Xuân · 9,9Th ▲",
								"summary": "Vân Hải Chi Địa — kiểm chứng không tofu & nghiêng thật.",
								"body":
								[
									{"type": "text", "text": "Tông môn: "},
									{"type": "link", "kind": "sect", "key": "sect", "text": "Lạc Hà Tông (落霞宗)"},
									{"type": "text", "text": " tại "},
									{"type": "link", "kind": "place", "key": "place", "text": "Thanh Vân Phong (青雲峰)"},
									{"type": "text", "text": " · Ngũ hành: 金 木 水 火 土 · 宗 · UI: ✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖"}
								],
								"lines": ["Chữ nghiêng Literata Italic VF & Hán tự không tofu (G_tofu = 0)."],
							}
						)
					)
					ms._stones.grab_focus()
					await ms._frames(2)
					await ms._key(KEY_Q)
					await ms._frames(3)
				elif tag_k == "l10n_typo_char":
					ms._open_window("character", "", "", ms._end_turn)
					await ms._frames(3)
				else:
					await _open_win_fx(ms, "relationships", "", "", ms._relationships_fixture())
					await ms._frames(3)
			"tooltip_demo_release":
				ms._tips.close_all()
				ms._hint_banner.clear_hint()
				await ms._frames(3)
				ms._stones.grab_focus()
				await ms._frames(2)
				await ms._key(KEY_Q)
				for _lvl in 4:
					await ms._key(KEY_ENTER)
				await ms._frames(3)
			"l10n_sweep_map":
				ms._box_sect.visible = true
				ms._box_sect.show_value(ms._loc().fmt.format_int(1240), "▲", ms._t("ui.hud.box.sect"))
				ms._hint_banner.clear_hint()
			"l10n_sweep_menu_settings":
				ms._open_menu("settings", ms._end_turn)
				await ms._frames(3)
				var scs_m: Array = ms._menu.find_children("*", "ScrollContainer", true, false)
				if not scs_m.is_empty():
					(scs_m[0] as ScrollContainer).scroll_vertical = 9999
			"l10n_sweep_menu_load":
				ms._open_menu("load", ms._end_turn)
				ms._menu.saves = [
					{
						"slot": "slot_w8_sweep",
						"name": "Lâm Phong — Xuân 1204",
						"player": "Lâm Phong",
						"realm": "Core Formation",
						"date": "Year 1204, Spring",
						"year": 1204,
						"season": 0,
						"realm_index": 2,
						"stage": 1,
						"saved_at": "2026-12-02 09:00",
						"mismatch": false
					},
					{
						"slot": "slot_legacy_sweep",
						"name": "Cố Nhân",
						"player": "Cố Nhân",
						"realm": "Trúc Cơ",
						"date": "Thiên Nguyên 1201 · Thu",
						"saved_at": "2026-11-20 18:30",
						"mismatch": false
					},
				]
				ms._menu.open_menu("load", ms._end_turn)
			"l10n_sweep_person":
				var near_p: Array = GameQuery.people_at(ms.session, ms._here_id())
				var target_id: String = str((near_p[0] as Dictionary).get("id", "")) if not near_p.is_empty() else ""
				if target_id != "":
					ms._open_person(target_id, ms._end_turn)
					await ms._frames(3)
					ms._win.show_reply(
						[
							ms._t("ui.map.a_rival_foundation_disciple_blocks_the_mount"),
							ms._t("ui.way.capstones_summary", {"cost": 2})
						]
					)
				else:
					ms._open_window("character", "", "", ms._end_turn)
			"l10n_sweep_inventory":
				ms._open_window("inventory", "", "", ms._end_turn)
			"l10n_sweep_quests":
				ms._open_window("quests", "", "journal", ms._end_turn)
			"l10n_sweep_rankings":
				ms._open_window("rankings", "", "", ms._end_turn)
			"l10n_sweep_wiki":
				ms._open_wiki("linh_thach")
			"l10n_sweep_refining":
				ms._refining_screen.preview_reader = Callable()
				ms._refining_screen.autofill_reader = Callable()
				ms._refining_screen.dismiss_result_card()
				ms._refining_screen.tab_idx = ms._RefiningWindow.TAB_FORGE
				ms._open_full_fixture("refining", ms._RefiningWindow.sample_view())
			"l10n_sweep_codex":
				await _open_win_fx(ms, "codex", "achievements", "", ms._codex_fixture("achievements"), true)
				_push_toasts(ms, ms._achievement_toast_fixture().slice(0, 1))
			"gp_map_far":
				ms._setup_gp_map_far_fixture()
				await ms._frames(4)
			"gp_map_near":
				ms._setup_gp_map_near_fixture()
				await ms._frames(4)
			"gp_province":
				ms._setup_gp_province_fixture()
				await ms._frames(4)
			"gp_abode":
				ms._setup_gp_abode_fixture()
				await ms._frames(4)
				ms._scroll_gp_abode_fixture()
				await ms._frames(3)
			"wave_c_character_combat_sustain":
				_close_overlays(ms, true)
				ms._hint_banner.clear_hint()
				var cv_cs: Dictionary = GameQuery.character(ms.session, "")
				var fm_cs: Dictionary = CharacterWindow.sample_dual_presets_formations()
				fm_cs["art_guards"] = {
					"art_a": [{"read": "enemy.hp_share", "op": "<=", "value": 0.5}],
					"art_b": [{"read": "own.hp_share", "op": "<=", "value": 0.6}],
				}
				cv_cs["formations"] = fm_cs
				var sustain_fx: Dictionary = GameQuery.combat_sustain_telemetry(ms.session)
				if sustain_fx.is_empty() or not bool(sustain_fx.get("ok", false)):
					sustain_fx = {
						"ok": true,
						"qi_regen_per_s": 14.5,
						"qi_burn_per_s": 11.2,
						"net_qi_per_s": 3.3,
						"dry_at_s": -1.0,
						"sustainable": true,
						"no_regen": false,
						"art_speed_eff_pct": 18.0,
						"cost_red_eff": 0.12,
						"caps": {
							"cost_red": {"value_pct": 12.0, "cap_pct": 50.0, "capped": false},
							"evade": {"value_pct": 24.0, "cap_pct": 60.0, "capped": false},
							"crit": {"value_pct": 35.0, "cap_pct": 75.0, "capped": false},
							"pierce": {"value_pct": 20.0, "cap_pct": 80.0, "capped": false},
							"reserved": {"value_pct": 25.0, "cap_pct": 90.0, "capped": false},
						},
						"layers": [
							{"layer": "L1", "value": 42.0, "cap": 100.0, "capped": false, "past_soft_cap": false},
							{"layer": "L2", "value": 28.0, "cap": 80.0, "capped": false, "past_soft_cap": false},
							{"layer": "L3", "value": 64.0, "cap": 75.0, "capped": false, "past_soft_cap": true},
						],
					}
				cv_cs = CharacterWindow.enrich_from_sustain(cv_cs, sustain_fx)
				await _open_win_fx(ms, "character", "", "combat", cv_cs)
				ms._position_alert_row()
				await ms._frames(4)
			"wave_c_tribulation_ascension_vi":
				_close_overlays(ms)
				ms._hint_banner.clear_hint()
				if ms.loc != null:
					ms.loc.set_locale("vi")
				else:
					TranslationServer.set_locale("vi")
				await ms._frames(2)
				var asc_vi_fx := {
					"mode": TribulationScreen.MODE_ASCENSION,
					"ascension_preview": {
						"ok": true,
						"eligible": true,
						"required_level": 110,
						"current_level": 110,
						"step_id": TribulationRules.ASCENSION_STEP_ID,
						"step_name": "Cửu Thiên Phi Thăng Kiếp",
						"wave_count": 4,
						"rest_pulses": 3,
						"base_rest_pulses": 2,
						"bonus_rest_pulses": 1,
						"tribulation_enabled": true,
						"sanctuary_quote": {"eligible": true, "mult": 1.35, "fee_lt": 5000.0, "affordable": true},
						"sanctuary_fee_lt": 5000.0,
						"sanctuary_affordable": true,
						"loadout_warnings": {
							"has_suppressed_heals": true,
							"no_heal_active": true,
							"rest_pulses": 3,
							"suppressed_heal_sources": [
								{"category": "health_regen", "label": "Trường Sinh Tâm Pháp"},
								{"category": "life_leech", "label": "Huyết Sát Kiếm"},
								{"category": "pill_heal", "label": "Hồi Xuân Đan"},
							],
							"hp_carry_note": {"in_wave_heal_suppressed": true},
							"qi_recovery_note": {"rest_pulses": 3, "base_rest_pulses": 2, "bonus_rest_pulses": 1},
						},
						"omen_checklist": {
							"wave_count": 4,
							"dao_tam_readiness": {
								"band": "steady",
								"dao_tam": 78.0,
								"tam_ma": 10.0,
								"dao_tam_target": 70.0,
								"dao_tam_danger": 45.0,
								"tam_ma_warn": 25.0,
							},
							"wave_domains": [
								{"wave": 1, "domain": "body"},
								{"wave": 2, "domain": "qi"},
								{"wave": 3, "domain": "soul"},
								{"wave": 4, "domain": "realm_barrier"},
							],
							"checks": [
								{"id": "no_heal_loadout", "status": "warn"},
								{"id": "hp_carry_and_qi_rest", "status": "info"},
								{"id": "dao_tam_vs_tam_ma", "status": "ok"},
								{"id": "wave_domains", "status": "info"},
							],
						},
					},
				}
				ms._open_full_fixture("tribulation", asc_vi_fx)
				await ms._frames(4)
			_:
				continue
		await ms._frames(8)
		await RenderingServer.frame_post_draw
		var abs_out: String = ProjectSettings.globalize_path(out_p)
		DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
		ms.get_viewport().get_texture().get_image().save_png(abs_out)
		print("BATCH_SHOT %s -> %s (%s)" % [tag_k, abs_out, str(ms.get_viewport_rect().size)])
