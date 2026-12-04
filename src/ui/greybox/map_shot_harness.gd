extends RefCounted
## Visual screenshot & smoke-fixture harness (`--shot-and-quit`, `--batch-fixtures`, `--pan-bench`)
## extracted from MapScreen to keep `map_screen.gd` focused on live HUD presentation.


## Executes the `--shot-and-quit` / `--batch-fixtures` / `--shots` / `--pan-bench` harness on [param ms] and quits.
static func run(ms: Variant, path: String) -> void:
	if not ms._args.has("--keep-centre"):
		ms._centre.hide_window()
		ms._on_centre_closed()
	if ms._args.has("--event-fixture"):   # display only: deterministic Z7 choice event with mixed odds + locked choice
		ms.turn.window_open = true
		ms._centre.show_event({
			"title": ms._t("ui.map.an_ancient_stele_by_the_mist_gorge"),
			"text": ms._t("ui.map.half_buried_beneath_gnarled_pines_stands_a_c"),
			"choices": [
				{"label": ms._t("ui.map.trace_the_outer_inscription_carefully_and_wi")},
				{"label": ms._t("ui.map.channel_linh_luc_into_the_core_to_awaken_the")},
				{"label": ms._t("ui.map.force_open_the_sealed_stone_chamber_beneath")},
				{"label": ms._t("ui.map.invoke_a_ket_an_seal_to_claim_the_array_inta")},
			],
		}, [
			{"ok": true, "chance": 0.84, "text": ms._t("ui.map.high_chance_steady_spirit_sense_reads_the_ou"), "reason": ""},
			{"ok": true, "chance": 0.55, "text": ms._t("ui.map.even_chance_success_yields_deeper_insight_ba"), "reason": ""},
			{"ok": true, "chance": 0.22, "text": ms._t("ui.map.low_chance_the_guardian_array_still_carries"), "reason": ""},
			{"ok": false, "chance": -1.0, "text": "", "reason": ms._t("ui.map.requires_ket_an_realm_or_higher")},
		])
		ms._centre.fit_height()
		await ms._frames(4)
	if ms._args.has("--open-focus-comparison"):   # display only: Z7 FocusComparison modal for screenshot audit
		ms._open_comparison(ms.turn.focus, ms._nearest_known_place())
		await ms._frames(4)
	if ms._args.has("--open-market"):   # display only: TextPanel Market view for the player's current place
		ms._sync_compact_windows(false)
		ms._open_market(ms._here_id())
		await ms._frames(4)
	if ms._args.has("--open-people"):   # display only: TextPanel People Here view for the player's current place
		ms._sync_compact_windows(false)
		ms._open_people_here(ms._here_id())
		await ms._frames(4)
	if ms._args.has("--sect-member-fixture"):   # display only: real Great Sect member view with rank ladder + formations taught
		ms._open_window("sect", "", "", ms._end_turn)
		await ms._frames(2)
		var sw: SectWindow = ms._win.window("sect") as SectWindow
		if sw != null:
			sw.show_view(ms._sect_member_fixture(), "", false)
		await ms._frames(4)
	# --open-window=kind[:section]: a Z6 window open in the shot; --window-chooser=slot:index opens the character
	# sheet's công pháp chooser there (design/ux/character-sheet.md screenshot criteria)
	var ow: PackedStringArray = ms._arg_value("--open-window", "").split(":")
	if ow[0] != "":
		ms._open_window(ow[0], ms._arg_value("--window-subject", ""), ow[1] if ow.size() > 1 else "", ms._end_turn)   # --window-subject=<id>
		await ms._frames(3)
		var ch: PackedStringArray = ms._arg_value("--window-chooser", "").split(":")
		if ch[0] != "" and ms._win.current() is CharacterWindow:
			(ms._win.current() as CharacterWindow).call("_open_chooser", ch[0], int(ch[1]) if ch.size() > 1 else 0)
			await ms._frames(3)
			ms._win.current().jump_to("cong_phap")
		if ms._args.has("--window-expand") and ms._win.current() is InventoryWindow:   # the first row's verbs open
			var inv_v: Dictionary = GameQuery.inventory(ms.session)
			if not Array(inv_v.get("items", [])).is_empty():
				(ms._win.current() as InventoryWindow).call("_toggle_row", str(inv_v.items[0].id))
		await ms._frames(3)
	if ms._args.has("--window-actions-smoke"):   # every window command once against the real session, its first answer line
		var dv0: Dictionary = GameQuery.dao_do(ms.session)
		var inv0: Dictionary = GameQuery.inventory(ms.session)
		var manual: String = ""
		for it in Array(inv0.get("items", [])):
			if str(it.kind) == "cong_phap":
				manual = str(it.id)
		var steps: Array = [["character", "set_slot", ["aux", 0, "", false]], ["character", "breakthrough", [false, true]],
			["inventory", "learn", [manual]], ["inventory", "equip", ["no_such_item", ""]], ["inventory", "unequip", ["no_such_item"]],
			["inventory", "use_item", ["no_such_item", ""]], ["inventory", "nurture", ["no_such_item"]],
			["sect", "promote", []], ["sect", "join_sect", [""]], ["sect", "leave_sect", [false]],
			["abode", "raise_abode", []], ["abode", "build_work", ["tended_abode", ""]], ["abode", "formation_build", ["no_such_array"]],
			["abode", "abode_sleep", ["tended_abode", ""]], ["abode", "claim_abode", []],
			["dao_do", "tree_apply", [[int(Array(dv0.get("frontier", [0]))[0])]]]]
		for st in steps:
			ms._on_window_action(str(st[0]), str(st[1]), Array(st[2]))
			await ms._wait_job()
			await ms._frames(1)
			print("ACTION %s.%s -> %s" % [st[0], st[1], str(ms._win.current().reply_text() if ms._win.current() != null else "") if false else ms._last_action_line])
		ms.get_tree().quit()
		return
	if ms._args.has("--menu-roundtrip"):   # saves, then loads that save through the menu's own jobs (game-menu.md)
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
		print("ROUNDTRIP load: menu open %s, same player %s, same clock %s, same stones %s" % [str(ms._menu.visible),
			str(before.get("name") == after.get("name")), str(GameQuery.clock(ms.session).label), str(before.get("linh_thach") == after.get("linh_thach"))])
		ms._centre.hide_window()
		ms._on_centre_closed()
		ms._open_menu("load", null)
		await ms._frames(5)
	if ms._args.has("--pin-nearby"):   # pins the first person at the player's place (the test run's pins live in memory)
		var near: Array = GameQuery.people_at(ms.session, ms._here_id())
		if not near.is_empty():
			ms._on_pin(str(near[0].id), true)
		await ms._frames(3)
	if ms._arg_value("--open-person", "") != "":   # --open-person=<id>, or "here": the first person at the player's place
		var who: String = ms._arg_value("--open-person", "here")
		if who == "here":
			var here_people: Array = GameQuery.people_at(ms.session, ms._here_id())
			who = str(here_people[0].id) if not here_people.is_empty() else ""
		if who != "":
			ms._open_person(who, ms._end_turn)
		await ms._frames(4)
	if ms._arg_value("--open-full", "") != "":   # --open-full=abode: a full screen in the shot
		ms._open_full(ms._arg_value("--open-full", "abode"))
		await ms._frames(4)
	if ms._args.has("--dao-do-plan") and ms._full.current() is DaoDoScreen:   # a two-step plan from the frontier and a selection
		var dv: Dictionary = GameQuery.dao_do(ms.session)
		var fr: Array = Array(dv.get("frontier", []))
		if not fr.is_empty():
			ms._dao_do_screen.call("_on_click", int(fr[0]))
			await ms._frames(2)
			# the hover card over the next mark out from the plan (a notable when one is near)
			var cv: DaoDoCanvas = ms._dao_do_screen.canvas()
			var hov: int = int(fr[1]) if fr.size() > 1 else int(fr[0])
			ms._dao_do_screen.call("_show_card", hov, cv.screen_pos_of(hov))
		await ms._frames(4)
	if ms._args.has("--dao-do-side-trees"):   # m2-gd-007 display fixture: Side-Trees tab with technique + item trees & planned rank
		if ms._perk_picker != null and ms._perk_picker.visible:
			ms._perk_picker.close_picker()
		ms._open_full("dao_do")
		ms._hint_banner.clear_hint()
		await ms._frames(2)
		var st_fix: Dictionary = ms._dao_do_side_trees_fixture()
		ms._dao_do_screen.side_trees_reader = func() -> Dictionary: return st_fix
		var dv_st: Dictionary = GameQuery.dao_do(ms.session)
		dv_st["points"] = int(st_fix.get("points", 8))
		dv_st["open_marks_count"] = int(st_fix.get("open_dao_marks", 5))
		dv_st["side_tree_points_spent"] = int(st_fix.get("side_tree_points_spent", 4))
		dv_st["points_total"] = int(st_fix.get("points_total", 17))
		ms._dao_do_screen.show_view(dv_st, DaoDoScreen.TAB_SIDE_TREES, false)
		await ms._frames(2)
		ms._dao_do_screen.side_tree_view().plan_add_rank("edge_1")
		ms._dao_do_screen.side_tree_view().plan_add_rank("pierce_2")
		ms._hint_banner.clear_hint()
		await ms._frames(4)
	if ms._args.has("--dao-do-polish"):   # m2-gd-007 display fixture: Đạo Đồ tab with D1 tab bar, D1 Points tooltip, D3 Node card & compact minimap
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
		dv_p["points_total"] = int(dv_p["points"]) + int(dv_p.get("open_marks_count", 0)) + int(dv_p["side_tree_points_spent"])
		dv_p["bt_tree_summary"] = {"raw_sum": 10.5, "curved_bt_tree": 6.7, "k": 8.0}
		dv_p["capabilities"] = [
			{"id": 2, "name": "Thần Thức Phân Hóa", "name_en": "Divided Divine Sense", "rule_text": "+1 magic treasure slot and +20% divine sense.", "suppressed": false, "reason": ""},
			{"id": 20, "name": "Liễm Tức Ẩn Thân", "name_en": "Concealed Breath", "rule_text": "Others see you two stages lower; hostile events -30% frequency.", "suppressed": true, "reason": "Suppressed by Sun That Never Sets (Bất Lạc Nhật): Concealed Breath cannot act."},
		]
		ms._dao_do_screen.show_view(dv_p, DaoDoScreen.TAB_DAO_DO, false)
		await ms._frames(2)
		var fr_p: Array = Array(dv_p.get("frontier", []))
		if not fr_p.is_empty():
			ms._dao_do_screen.call("_on_click", int(fr_p[0]))
			await ms._frames(2)
			var cv_p: DaoDoCanvas = ms._dao_do_screen.canvas()
			var hov_p: int = int(fr_p[1]) if fr_p.size() > 1 else int(fr_p[0])
			# Anchor D3 Node card cleanly on the left on compact 1280x720 (so it sits apart from both D1 Points tooltip and Minimap)
			# and on the right-centre on 1920x1080 where there is ample horizontal width.
			var card_pt: Vector2 = Vector2(20.0, 210.0) if cv_p.size.x < 1500.0 else Vector2(cv_p.size.x * 0.58, cv_p.size.y * 0.56)
			ms._dao_do_screen.call("_show_card", hov_p, card_pt)
		# Open the D1 Points TooltipLayer tooltip cleanly so both D1 Points tooltip & D3 Node card are verified visually
		if ms._tips != null:
			var pts_ctl: Control = ms._dao_do_screen.points_counter_control()
			var tip_dict: Dictionary = ms._dao_do_screen.points_tooltip_content()
			ms._tips.chain.open_keyboard(ms._tips._source_id(pts_ctl, tip_dict), tip_dict)
			ms._tips._root_source = pts_ctl
			ms._tips._sync()
			ms._tips._place_all()
		ms._hint_banner.clear_hint()
		await ms._frames(4)
	if ms._args.has("--abode-fixture"):   # AC-CA-21's grade-3 case from AbodeScreen.sample_view (display only)
		ms._open_full("abode")
		ms._full.open_view("abode", AbodeScreen.sample_view())
		await ms._frames(4)
	if ms._args.has("--inventory-fixture"):   # display only: a fuller bag than a new game carries, for the shot
		ms._open_window("inventory", "", "", ms._end_turn)
		await ms._frames(2)
		var iw: InventoryWindow = ms._win.window("inventory") as InventoryWindow
		if iw != null:
			iw.show_view(InventoryWindow.sample_view(ms._args.has("--crowded")), "", false)
			iw.call("_toggle_row", "a1")
		await ms._frames(4)
	if ms._args.has("--relationships-fixture"):   # display only: real people of this world with sample ties, for the shot
		ms._open_window("relationships", "", "", ms._end_turn)
		await ms._frames(2)
		var rw: RelationshipsWindow = ms._win.window("relationships") as RelationshipsWindow
		if rw != null:
			rw.show_view(ms._relationships_fixture(), "", false)
		await ms._frames(4)
	var codex_fix_val: String = ms._arg_value("--codex-fixture", "")
	if ms._args.has("--codex-fixture") or codex_fix_val != "":   # AC-CK-19 / AC-AC-20: 11-scroll ink-wash CodexWindow fixture
		var fx_book: String = codex_fix_val if codex_fix_val != "" else "secrets"
		ms._open_window("codex", fx_book, "", ms._end_turn)
		await ms._frames(2)
		var cw: CodexWindow = ms._win.window("codex") as CodexWindow
		if cw != null:
			cw.show_view(ms._codex_fixture(fx_book), fx_book, false)
			ms._win.sync_title()
		await ms._frames(4)
	if ms._args.has("--toast-fixture"):   # AC-AC-20: bottom-centre HUD ToastStack (3-capped stack above Z4)
		ms._toast_stack.clear_all()
		ms._toast_stack.set_deferred_mode(false)
		for b in ms._achievement_toast_fixture():
			ms._toast_stack.push_achievement(b)
		ms._toast_stack.tick(0.25)
		ms._layout_bottom_toolbar()
		await ms._frames(4)
	if ms._args.has("--quarantine-fixture"):   # AC-SL-25b: startup quarantine notice banner
		if ms._profile_notice_panel == null or not is_instance_valid(ms._profile_notice_panel):
			ms._show_profile_notice_alert([
				"Achievements file was unreadable; started with an empty Achievements record and saved a backup at user://achievements.json.corrupt.1733000000.bak.",
			])
		await ms._frames(4)
	if ms._args.has("--succession-fixture"):   # AC-CK-18: Continue-mode SuccessionScreen display fixture
		ms._open_full_fixture("succession", ms._succession_fixture())
		await ms._frames(4)
	if ms._args.has("--tribulation-confirm-fixture"):   # AC-TK-80..81: TribulationScreen confirmation display fixture
		ms._open_full_fixture("tribulation", ms._tribulation_confirm_fixture())
		await ms._frames(4)
	if ms._args.has("--tribulation-result-fixture"):   # AC-TK-82..83: TribulationScreen result display fixture
		ms._open_full_fixture("tribulation", ms._tribulation_result_fixture())
		await ms._frames(4)
	if ms._args.has("--hud-tooltip-fixture"):   # Story 009 display-only: HUD + Cultivation breakdown tooltip + toast
		ms._toast_stack.clear_all()
		ms._toast_stack.set_deferred_mode(false)
		for b in ms._achievement_toast_fixture().slice(0, 1):
			ms._toast_stack.push_achievement(b)
		ms._toast_stack.tick(0.25)
		ms._layout_bottom_toolbar()
		var cult_tip: Variant = ms._tip_cultivation(Vector2.ZERO)
		if cult_tip is Dictionary and ms._tips != null:
			ms._tips.chain.open_keyboard(ms._tips._source_id(ms._box_cult, cult_tip as Dictionary), cult_tip as Dictionary)
			ms._tips._root_source = ms._box_cult
			ms._tips._sync()
			ms._tips._place_all()
		await ms._frames(4)
	var batch_spec: String = ms._arg_value("--batch-fixtures", "")
	if batch_spec != "":   # single-launch batched evidence capture: tag=path,tag=path (zero temp scripts)
		for entry in batch_spec.split(",", false):
			var eq: int = entry.find("=")
			if eq <= 0:
				continue
			var tag_k: String = entry.substr(0, eq).strip_edges()
			var out_p: String = entry.substr(eq + 1).strip_edges()
			ms._close_full()
			ms._menu.close_menu()
			ms._win.close_panel()
			ms._panel.close_panel()
			ms._places.close_panel()
			ms._centre.hide_window()
			ms._centre.showing_event = false
			ms._centre.showing_mercy = false
			ms._perk_picker.close_picker()
			ms._way_glimpse_modal.close_modal()
			ms._tips.close_all()
			ms._toast_stack.clear_all()
			ms._hint_banner.clear_hint()
			ms.turn.check_focus_reason = ""
			ms.turn.check_focus_alert_id = ""
			await ms._frames(2)
			match tag_k:
				"tribulation_confirm":
					ms._open_full_fixture("tribulation", ms._tribulation_confirm_fixture())
				"tribulation_result":
					ms._open_full_fixture("tribulation", ms._tribulation_result_fixture())
				"codex_books":
					ms._open_window("codex", "secrets", "", ms._end_turn)
					await ms._frames(2)
					var cw2: CodexWindow = ms._win.window("codex") as CodexWindow
					if cw2 != null:
						cw2.show_view(ms._codex_fixture("secrets"), "secrets", false)
				"achievements_codex":
					ms._open_window("codex", "achievements", "", ms._end_turn)
					await ms._frames(2)
					var cw_ach: CodexWindow = ms._win.window("codex") as CodexWindow
					if cw_ach != null:
						cw_ach.show_view(ms._codex_fixture("achievements"), "achievements", false)
						ms._win.sync_title()
				"achievements_toast":
					ms._toast_stack.clear_all()
					ms._toast_stack.set_deferred_mode(false)
					for b in ms._achievement_toast_fixture():
						ms._toast_stack.push_achievement(b)
					ms._toast_stack.tick(0.25)
					ms._layout_bottom_toolbar()
				"achievements_quarantine":
					ms._show_profile_notice_alert([
						"Achievements file was unreadable; started with an empty Achievements record and saved a backup at user://achievements.json.corrupt.1733000000.bak.",
					])
				"codex_succession":
					ms._open_full_fixture("succession", ms._succession_fixture())
					ms._succession_screen.select_heir("h_kd")
					ms._succession_screen.set_perk_extra(1)
				"events_card":
					var efx: Dictionary = ms._event_card_fixture()
					ms._centre.show_event(efx.event, efx.odds)
				"events_mercy":
					var mfx: Dictionary = ms._event_mercy_fixture()
					ms._centre.show_mercy_result(mfx.title, mfx.check_line, mfx.effect_lines, mfx.outcome_text, mfx.mercy_info)
				"quests_offer":
					ms._open_window("quests", "", "offers", ms._end_turn)
					await ms._frames(2)
					var qw_o: GameWindow = ms._win.window("quests")
					if qw_o != null:
						qw_o.show_view(ms._quests_offer_fixture(), "offers", false)
						ms._win.sync_title()
				"quests_journal":
					ms._open_window("quests", "", "journal", ms._end_turn)
					await ms._frames(2)
					var qw_j: GameWindow = ms._win.window("quests")
					if qw_j != null:
						qw_j.show_view(ms._quests_journal_fixture(), "journal", false)
						ms._win.sync_title()
					ms._outliner.set_open(true)
					ms._outliner.show_view(ms._outliner_quests_fixture())
				"news_chronicle":
					ms._open_window("news", "", "all", ms._end_turn)
					await ms._frames(2)
					var nw: GameWindow = ms._win.window("news")
					if nw != null:
						nw.show_view(ms._news_chronicle_fixture(), "all", false)
						ms._win.sync_title()
				"beasts_tab1", "beasts_tab2", "beasts_picker":
					ms._close_z7_companion_modals()
					ms._sync_compact_windows(false)
					var bfx: Dictionary = ms._BeastsWindow.sample_view()
					if ms._beasts_win != null and "cfg" in ms._beasts_win:
						ms._beasts_win.set("cfg", ms._wcfg)
					var sec_b: String = "insects" if tag_k == "beasts_tab2" else "beasts"
					ms._win.open_view("beasts", bfx, sec_b, ms._end_turn)
					await ms._frames(2)
					if tag_k == "beasts_picker" and ms._mat_picker != null:
						var pfx: Dictionary = ms._BeastsWindow.sample_material_picker_view("colony")
						ms._mat_picker.call("open_picker", pfx, {"title": ms._t("ui.map.devouring_evolution_thiet_khai_giap_trung_t2"), "current_count": 620}, ms._end_turn)
						ms._mat_picker.call("set_item_qty", "m_tukim", 1)
						ms._process_dim()
						await ms._frames(2)
				"talisman_tab1", "talisman_tab2", "talisman_tab3", "talisman_confirm_seal", "talisman_locked_tab3":
					var tvar: String = "default"
					if tag_k == "talisman_tab2":
						tvar = "tab2"
					elif tag_k == "talisman_tab3":
						tvar = "tab3"
					elif tag_k == "talisman_confirm_seal":
						tvar = "confirm_seal"
					elif tag_k == "talisman_locked_tab3":
						tvar = "locked_tab3"
					ms._talisman_screen.preview_reader = Callable()
					ms._talisman_screen.seal_preview_reader = Callable()
					ms._talisman_screen.reduced_motion = true
					ms._talisman_screen.layout_w = ms.get_viewport_rect().size.x
					var tfx: Dictionary = ms._TalismanScreen.sample_view(tvar)
					ms._open_full_fixture("talismans", tfx)
				"talisman_touchpoints_combat":
					ms._close_full()
					ms._fight.close_screen()
					ms._sync_compact_windows(false)
					var cv_tp: Dictionary = GameQuery.character(ms.session, "")
					cv_tp["talisman_pouch"] = {
						"slotted_combat": [
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "owned_qty": 4, "guard_spec": [{"read": "fight.time", "op": ">=", "value": 5.0}]},
						],
						"slot_cap": 2,
						"free_slots_talisman": 1,
						"fight_stock_cap": 3,
						"slotted_phu_bao": {
							"item_id": "pb_fx_1",
							"name": "Thanh Long Kiếm Phù Bảo",
							"tier": 3,
							"charges": 2,
							"max_charges": 3,
							"blind_auto_arm": true,
							"pb_windup_s": 1.5,
							"qi_cost_share": 0.35,
							"guard_spec": [{"read": "fight.time", "op": ">=", "value": 0.0}],
						},
						"owned_combat": [
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "owned_qty": 5, "slotted": true},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "owned_qty": 4, "slotted": true},
							{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 2, "owned_qty": 6, "slotted": false},
						],
						"owned_phu_baos": [
							{"item_id": "pb_fx_1", "name": "Thanh Long Kiếm Phù Bảo", "tier": 3, "charges": 2, "max_charges": 3, "slotted": true},
						],
						"realm_index": 2,
					}
					ms._win.open_view("character", cv_tp, "formation", ms._end_turn)
					var cw_cur: Node = ms._win.current()
					if cw_cur is CharacterWindow:
						(cw_cur as CharacterWindow).set_guard_inspector_open(true, "phu_bao")
						await ms._frames(2)
						if (cw_cur as CharacterWindow).compact:
							var tp_row: Control = (cw_cur as CharacterWindow).find_child("TalismanPouchRow", true, false) as Control
							if tp_row != null:
								(cw_cur as CharacterWindow).scroll.ensure_control_visible(tp_row)
						else:
							var gi_p: Control = (cw_cur as CharacterWindow).find_child("GuardInspectorPanel", true, false) as Control
							if gi_p != null:
								(cw_cur as CharacterWindow).scroll.ensure_control_visible(gi_p)
					await ms._frames(2)
				"talisman_touchpoints_fight":
					ms._close_full()
					ms._win.close_panel()
					var pl_port: Dictionary = GameQuery.character(ms.session, "").get("portrait", {})
					var fx_fight: Dictionary = {
						"winner": "A", "ending": "knockout", "seconds": 12.0,
						"a": {"name": "Lâm Phong", "realm": "Trúc Cơ", "roots": "Kim · Hỏa", "portrait": pl_port, "max_hp": 1200.0, "max_qi": 800.0, "arts": [], "wards": []},
						"b": {"name": "Hắc Sát Đạo Nhân", "realm": "Trúc Cơ", "roots": "Thổ", "portrait": pl_port, "max_hp": 1100.0, "max_qi": 700.0, "arts": [], "wards": []},
						"rows": [
							{"t_ms": 0, "side": "A", "other": "B", "kind": "pulse", "art": "", "values": [1200.0, 800.0]},
							{"t_ms": 0, "side": "B", "other": "A", "kind": "pulse", "art": "", "values": [1100.0, 700.0]},
							{"t_ms": 2000, "side": "A", "other": "B", "kind": "pb_start", "art": "phu_bao", "values": [240.0, 95.0, 3500.0]},
							{"t_ms": 4000, "side": "A", "other": "B", "kind": "talisman", "art": "kim_cuong", "values": []},
							{"t_ms": 12000, "side": "A", "other": "B", "kind": "pulse", "art": "", "values": [910.0, 420.0]},
							{"t_ms": 12000, "side": "B", "other": "A", "kind": "pulse", "art": "", "values": [0.0, 120.0]},
						],
					}
					fx_fight["blind"] = true
					fx_fight["tribulation_wave"] = 2
					fx_fight["tribulation_wave_count"] = 3
					if fx_fight.get("a") is Dictionary:
						var fa: Dictionary = fx_fight["a"] as Dictionary
						fa["talismans"] = [
							{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 2, "remaining": 2},
							{"template": "than_hanh", "name": "Thần Hành Phù", "tier": 2, "remaining": 3},
						]
						fa["phu_bao"] = {"name": "Thanh Long Kiếm Phù Bảo", "tier": 3, "owner_realm": 2, "gap": 1, "charges": 2, "start_charges": 3, "max_charges": 3, "armed": true}
					fx_fight["talisman_usages"] = [
						{"template": "kim_cuong", "name": "Kim Cương Phù", "fired": 2, "preserved": 1},
					]
					fx_fight["phu_bao_charges_used"] = 1
					fx_fight["blood_essence_hp_paid"] = 95.0
					fx_fight["talisman_non_fire_reasons"] = {
						"A": ["Guard not met", "Blind Auto-Arm OFF"],
						"B": [],
					}
					ms._fight.open_fight(fx_fight, "Blind")
					ms._fight._skip()
					await ms._frames(2)
				"talisman_touchpoints_inventory":
					ms._close_full()
					ms._fight.close_screen()
					ms._sync_compact_windows(false)
					var inv_fx: Dictionary = InventoryWindow.sample_view(false)
					var items_fx: Array = Array(inv_fx.get("items", []))
					items_fx.append({
						"id": "pb_inv_1", "kind": "talisman", "template": "phu_bao", "name": "Thanh Long Kiếm Phù Bảo",
						"rarity": 5, "qty": 1, "is_phu_bao": true, "charges": 2, "max_charges": 3, "base_value": 1500,
						"equipped": false, "slot": "", "known": false, "fact": "Phù Bảo · 2/3 charges",
						"fits": [], "displaces": {}, "compare": [], "verbs": [], "icon": "res://assets/icons/items/talisman_pha_canh.png",
					})
					items_fx.append({
						"id": "pat_inv_1", "kind": "talisman_pattern", "template": "kim_cuong", "name": "Kim Cương Phù Pattern",
						"rarity": 3, "qty": 1, "equipped": false, "slot": "", "known": false, "fact": "Pattern · T2",
						"fits": [], "displaces": {}, "compare": [], "verbs": [{"id": "learn_talisman_pattern", "label": "Learn Pattern", "reason": ""}],
						"icon": "res://assets/icons/items/talisman_pha_canh.png",
					})
					items_fx.append({
						"id": "mat_res_1", "kind": "material", "name": "Lôi Kích Mộc", "rarity": 4, "qty": 1,
						"reserved_sealing": true, "sellable": false, "equipped": false, "slot": "", "known": false,
						"fact": "Reserved for sealing", "fits": [], "displaces": {}, "compare": [], "verbs": [],
						"icon": "res://assets/icons/items/material_tinh_thiet.png",
					})
					inv_fx["items"] = items_fx
					inv_fx = InventoryWindow.enrich_from_talismans(inv_fx, {"templates": [], "known_patterns": []}, {"slotted_phu_bao": {"item_id": "pb_inv_1"}})
					ms._win.open_view("inventory", inv_fx, "talisman", ms._end_turn)
					var iw_cur: Node = ms._win.current()
					if iw_cur is InventoryWindow:
						(iw_cur as InventoryWindow)._toggle_row("pb_inv_1")
					await ms._frames(2)
				"market_desktop":
					ms._close_full()
					ms._fight.close_screen()
					ms._sync_compact_windows(false)
					if ms._market_win != null:
						ms._market_win.cfg = ms._wcfg
					var mv_desk: Dictionary = MarketWindow.sample_view("plain", false)
					ms._win.open_view("market", mv_desk, "buy", ms._end_turn)
					if ms._market_win != null:
						ms._market_win.select_item("mat_1", "buy")
					await ms._frames(3)
				"market_compact_720p":
					ms._close_full()
					ms._fight.close_screen()
					ms._sync_compact_windows(false)
					if ms._settings != null:
						ms._settings.set_value("spirit_stone_format", "graded")
					ms._stones.show_value(HudReadouts.decompose_lt(999999, "graded", false, true), "▲", ms._t("ui.map.linh_thach") + " " + HudReadouts.format_stones_tooltip(999999))
					if ms._market_win != null:
						ms._market_win.cfg = ms._wcfg
					var mv_cmp: Dictionary = MarketWindow.sample_view("graded", false)
					ms._win.open_view("market", mv_cmp, "buy", ms._end_turn)
					if ms._market_win != null:
						ms._market_win.select_item("mat_1", "buy")
					await ms._frames(3)
				"market_pavilion_and_claim":
					ms._close_full()
					ms._fight.close_screen()
					ms._sync_compact_windows(false)
					if ms._market_win != null:
						ms._market_win.cfg = ms._wcfg
					var mv_pav: Dictionary = MarketWindow.sample_view("plain", false)
					ms._win.open_view("market", mv_pav, "pavilion", ms._end_turn)
					if ms._market_win != null:
						ms._market_win.set_claim_box_open(true)
						ms._market_win.select_item("pw_1", "pawn")
						var pb_btn: Button = ms._market_win.find_child("PawnCommitBtn", true, false) as Button
						if pb_btn != null:
							pb_btn.pressed.emit()
					await ms._frames(3)
				"barter_desktop", "barter_compact_720p", "barter_tier1_desktop":
					ms._close_full()
					ms._fight.close_screen()
					ms._sync_compact_windows(false)
					if ms._barter_win != null:
						ms._barter_win.cfg = ms._wcfg
					var bv_fx: Dictionary = BarterWindow.sample_view("plain", false, 18)
					var b_sec: String = "tier1" if tag_k == "barter_tier1_desktop" else "tier2"
					ms._win.open_view("barter", bv_fx, b_sec, ms._end_turn)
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
					ms._close_full()
					ms._fight.close_screen()
					ms._win.close_panel()
					if ms._auction_screen != null:
						ms._auction_screen.cfg = ms._wcfg
					var avar: String = "live"
					if tag_k == "auction_settled":
						avar = "lot_settled"
					elif tag_k == "auction_summary":
						avar = "concluded"
					var av_fx: Dictionary = AuctionHouse.sample_view(avar, "plain")
					ms._open_full_fixture("auction", av_fx)
					await ms._frames(3)
				"birth_perk_picker":
					ms._close_full()
					ms._fight.close_screen()
					ms._win.close_panel()
					var bp_view: Dictionary = ms._PerkPickerOverlay.sample_view("birth_fated", ms.gd)
					ms._perk_picker.open_picker(bp_view, ms._end_turn)
					ms._perk_picker.select_perk("dao_cot")
					ms._process_dim()
					await ms._frames(4)
				"succession_perk_picker":
					ms._close_full()
					ms._fight.close_screen()
					ms._win.close_panel()
					var sp_view: Dictionary = ms._PerkPickerOverlay.sample_view("succession_heir", ms.gd)
					sp_view["resumed"] = true
					ms._perk_picker.open_picker(sp_view, ms._end_turn)
					ms._perk_picker.select_perk("thien_do_ky_duyen")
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
					dv_w["points"] = int(wf.get("points", 5))
					dv_w["open_marks_count"] = int(wf.get("open_dao_marks", 12))
					dv_w["side_tree_points_spent"] = int(wf.get("side_tree_points_spent", 4))
					dv_w["way_points_spent"] = int(wf.get("way_points_spent", 26))
					dv_w["points_total"] = int(wf.get("points_total", 47))
					ms._dao_do_screen.show_view(dv_w, DaoDoScreen.TAB_THE_WAY, false)
					await ms._frames(2)
					var wgv: WayGraphView = ms._dao_do_screen.way_graph_view()
					wgv.fit_graph()
					# Plan a 2-node (4 pts) route in Kiếm Đạo (nodes #2 & #11 on Sword Heart branch), leaving 1 pt unspent
					# so adjacent frontier nodes display shortfall markers (-1), and inspect Nhất Kiếm (#155)
					wgv.plan_route_to(11)
					await ms._frames(2)
					wgv.fit_graph()
					var wcan: Control = wgv.graph_canvas()
					var card_anchor: Vector2 = Vector2(12.0, 12.0) if wcan.size.x < 1200.0 else Vector2(20.0, 18.0)
					wgv.call("_show_card", 155, card_anchor)
					# Open compact TooltipLayer capstone breakdown anchored to the Way header's Capstones button (top-right)
					if ms._tips != null and wgv._btn_capstones != null:
						var ctip: Dictionary = wgv.capstone_tooltip_content()
						ms._tips.chain.open_keyboard(ms._tips._source_id(wgv._btn_capstones, ctip), ctip)
						ms._tips._root_source = wgv._btn_capstones
						ms._tips._sync()
						ms._tips._place_all()
					ms._hint_banner.clear_hint()
					await ms._frames(4)
				"the_way_glimpse_modal":
					ms._close_full()
					ms._fight.close_screen()
					ms._win.close_panel()
					ms._perk_picker.close_picker()
					var gm_view: Dictionary = ms._WayGlimpseModal.sample_view(ms.gd, ["kiem", "hoa", "thoi"])
					ms._way_glimpse_modal.open_modal(gm_view, ms._end_turn)
					ms._way_glimpse_modal.select_way("kiem")
					ms._process_dim()
					await ms._frames(3)
					# Open compact TooltipLayer card breakdown: on 1080p beside card 3 (right margin),
					# on 720p anchored at bottom-right beside Decline so all 3 cards' names/titles/requirements/descriptions stay 100% readable
					if ms._tips != null:
						var is_wide: bool = ms.get_viewport_rect().size.x >= 1500.0
						var tip_src: Control = ms._way_glimpse_modal.card_control("thoi") if is_wide else ms._way_glimpse_modal._decline_btn
						var gtip: Dictionary = ms._way_glimpse_modal.card_tooltip_content("thoi")
						if tip_src != null and not gtip.is_empty():
							if not is_wide:
								gtip["summary"] = ""
								gtip["lines"] = Array(gtip.get("lines", [])).slice(0, 2)
							ms._tips.chain.open_keyboard(ms._tips._source_id(tip_src, gtip), gtip)
							ms._tips._root_source = tip_src
							ms._tips._sync()
							ms._tips._place_all()
					ms._hint_banner.clear_hint()
					await ms._frames(4)
				"character_fate_tab":
					ms._close_full()
					ms._fight.close_screen()
					ms._perk_picker.close_picker()
					ms._sync_compact_windows(false)
					var cf_view: Dictionary = GameQuery.character(ms.session, "")
					if cf_view.get("fate") is Dictionary:
						var cf_fate: Dictionary = (cf_view["fate"] as Dictionary).duplicate(true)
						var dc_def: Dictionary = ProgressionEdges.perk(ms.gd, "dao_cot")
						cf_fate["perks"] = [{
							"id": "dao_cot",
							"name": str(dc_def.get("name", "Đạo Cốt Thiên Sinh")),
							"text": str(dc_def.get("desc", "")),
						}]
						cf_fate["edge_on"] = true
						cf_fate["gate_bonus_pp"] = ProgressionEdges.protagonist_gate_bonus(ms.gd, 0)
						cf_fate["co_duyen_left"] = ProgressionEdges.co_duyen_limit(ms.gd, 0)
						cf_fate["co_duyen_limit"] = ProgressionEdges.co_duyen_limit(ms.gd, 0)
						cf_view["fate"] = cf_fate
					ms._win.open_view("character", cf_view, "fate", ms._end_turn)
					await ms._frames(4)
				"talisman_touchpoints_travel":
					ms._close_full()
					ms._fight.close_screen()
					ms._win.close_panel()
					var topts: Array = [
						{"id": "cultivate", "label": ms._t("ui.map.cultivate"), "note": ms._t("ui.map.one_season_here"), "enabled": true},
						{
							"id": "travel:north_city", "label": ms._t("ui.map.travel_to_bac_minh_thanh"), "note": ms._t("ui.map.market_bounties"), "enabled": true,
							"travel_talismans": {
								"held_suc_dia": 2, "held_an_than": 3, "suc_dia_on": true, "an_than_on": true,
								"is_teleport_array": false, "base_seasons": 2.5, "base_stretches": 5, "base_hazard_pct": 35.0,
							},
						},
					]
					ms._comparison.open(topts, "travel:north_city")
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
							ms._refining_screen.sub_mode = ms._RefiningWindow.SUB_TIER_RAISE
							ms._refining_screen.selected_mats = {"m_han_thiet": 6, "m_thuy_ngoc": 1}
						"refining_tab4":
							ms._refining_screen.tab_idx = ms._RefiningWindow.TAB_NATAL
							ms._refining_screen.selected_mats = {}
					ms._open_full_fixture("refining", rfx)
					if tag_k == "refining_result":
						ms._refining_screen.show_attempt_result({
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
							"lines": ["Khí Vận Crit! Forged Cực phẩm Thanh Phong Phi Kiếm."],
						})
				"refining_inv_char":
					var inv_fx: Dictionary = InventoryWindow.sample_view(false)
					inv_fx["refining_ready"] = true
					inv_fx["refining_locks"] = {"event_waiting": false, "focus_yield_share": 1.0, "can_timed_action": true, "can_free_action": true}
					inv_fx["natal"] = {"natal_item_id": "a1", "natal_seasons": 14, "natal_paused": false, "natal_bonus_pct": 14.5}
					(inv_fx["items"][0] as Dictionary)["is_natal"] = true
					(inv_fx["items"][0] as Dictionary)["bound"] = true
					(inv_fx["items"][0] as Dictionary)["can_discard"] = true
					(inv_fx["items"][0] as Dictionary)["verbs"] = [
						{"id": "unequip", "label": "Unequip", "reason": ""},
						{"id": "attune_natal", "label": "Attune Natal… (1 season)", "reason": ""},
						{"id": "upgrade_temper", "label": "Upgrade / Temper…", "reason": ""},
						{"id": "discard_bound", "label": "Discard / Relinquish", "reason": ""},
					]
					inv_fx["items"].append({
						"id": "bp_demo", "kind": "artifact_blueprint", "name": "Hàn Giang Ngư Kiếm Đồ Phổ",
						"rarity": 3, "text": "Repeatable blueprint", "qty": 1, "equipped": false, "slot": "",
						"known": false, "fact": "blueprint · grade 2", "fits": [], "displaces": {},
						"compare": [], "verbs": [{"id": "learn_blueprint", "label": "Learn Blueprint", "reason": ""}],
						"icon": "res://assets/icons/items/missing_icon_placeholder.png",
					})
					ms._open_window("inventory", "", "", ms._end_turn)
					await ms._frames(2)
					var iw_ref: InventoryWindow = ms._win.window("inventory") as InventoryWindow
					if iw_ref != null:
						iw_ref.show_view(inv_fx, "", false)
						iw_ref.call("_toggle_row", "a1")
				"refining_char":
					var cv_ref: Dictionary = CharacterWindow.enrich_from_refining(GameQuery.character(ms.session, ""), ms._RefiningWindow.sample_view())
					cv_ref["gear"] = [{
						"id": "a_natal_sword", "name": "Thanh Phong Phi Kiếm", "slot": "weapon", "rarity": 4,
						"is_natal": true, "natal_seasons": 14, "natal_paused": false, "natal_bonus_pct": 14.5,
						"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					}]
					ms._open_window("character", "", "equipment", ms._end_turn)
					await ms._frames(2)
					var cw_ref: CharacterWindow = ms._win.window("character") as CharacterWindow
					if cw_ref != null:
						cw_ref.show_view(cv_ref, "equipment", false)
				"guidance_hud_z1a_hints":
					ms._toast_stack.clear_all()
					ms._toast_stack.set_deferred_mode(false)
					var sample_alerts: Array = [
						{"id": "event_waiting", "group": "blocking", "kind": "modal", "severity": "urgent", "icon_key": "event", "summary": ms._t("ui.map.event_waiting_rival_scout_on_the_ridge"), "target_window": "event", "escalate_seasons": 0},
						{"id": "lifespan_low", "group": "warning", "kind": "warning", "severity": "warn", "icon_key": "lifespan", "summary": ms._t("ui.map.little_lifespan_left_9_remaining"), "target_window": "character", "target_subject": "lifespan", "escalate_seasons": 2},
						{"id": "bottleneck_ready", "group": "warning", "kind": "bottleneck", "severity": "warn", "icon_key": "bottleneck", "summary": ms._t("ui.map.cultivation_full_breakthrough_ready"), "target_window": "character", "target_subject": "cultivation", "escalate_seasons": 2},
						{"id": "herbs_ripe", "group": "opportunity", "kind": "harvest", "severity": "info", "icon_key": "harvest", "summary": ms._t("ui.map.spirit_field_herbs_ready_to_harvest"), "target_window": "abode", "escalate_seasons": 0},
						{"id": "dao_do_points", "group": "opportunity", "kind": "dao_do", "severity": "info", "icon_key": "dao_do", "summary": ms._t("ui.map.unspent_ao_o_points_available"), "target_window": "dao_do", "escalate_seasons": 0},
						{"id": "auction_open", "group": "opportunity", "kind": "market", "severity": "info", "icon_key": "auction", "summary": ms._t("ui.map.triennial_pavilion_auction_is_open"), "target_window": "market", "escalate_seasons": 0},
					]
					var avail_fx: float = 520.0 if ms._is_compact() else 720.0
					ms._alert_row.show_alerts(sample_alerts, ms._is_compact(), avail_fx)
					ms._position_alert_row()
					ms.turn.check_focus_reason = ms._t("ui.map.bottleneck_reached")
					ms.turn.reminder_alerts = [sample_alerts[3], sample_alerts[4]]
					ms._refresh_turn_button()
					ms._toast_stack.push_toast({"text": ms._t("ui.map.free_action_120_linh_thach_bought_azure_spir")})
					ms._toast_stack.tick(0.15)
					ms._hint_banner.show_hint({
						"id": "hint_first_focus_turn",
						"summary": ms._t("ui.map.pick_a_season_focus_at_bottom_right_then_pre"),
						"wiki_key": "mua",
					})
					ms._layout_bottom_toolbar()
				"guidance_plant_plan":
					ms._abode_screen.manual_sow_evaluator = func(_pi: int, _hid: String) -> Dictionary:
						return {"ok": true, "downgrade": true, "b_plan": 2, "b_manual": 1, "warning": ms._t("ui.map.manual_sow_drops_full_pill_batches_from_2_to")}
					ms._open_full_fixture("abode", AbodeScreen.sample_plant_plan_view())
					ms._position_alert_row()
					var ab_node: AbodeScreen = ms._full.current() as AbodeScreen
					if ab_node != null:
						await ms._frames(3)
						var scs: Array = ab_node.find_children("*", "ScrollContainer", true, false)
						var sec_pp: Control = ab_node.find_child("Section_plant_plan", true, false) as Control
						if not scs.is_empty() and sec_pp != null:
							var sc_ab: ScrollContainer = scs[0] as ScrollContainer
							sc_ab.scroll_vertical = int(maxf(0.0, sec_pp.get_global_rect().position.y - sc_ab.get_global_rect().position.y + sc_ab.scroll_vertical - 12.0))
				"guidance_fight_prep_foreseen_vs_ambush_w6":
					var g_ev := {
						"title": ms._t("ui.map.ambush_on_the_misty_ridge"),
						"text": ms._t("ui.map.a_rival_foundation_disciple_blocks_the_mount"),
						"choices": [
							{"index": 0, "text": ms._t("ui.map.stand_and_fight_foreseen_duel"), "label": ms._t("ui.map.stand_and_fight_foreseen_duel"), "hint": ms._t("ui.map.foreseen_combat_laid_formation_simulated_tri"), "enabled": true},
							{"index": 1, "text": ms._t("ui.map.break_through_the_flank_ambush_clash"), "label": ms._t("ui.map.break_through_the_flank_ambush_clash"), "hint": ms._t("ui.map.ambush_combat_qualitative_band_only_zero_per"), "enabled": true},
						],
					}
					var g_odds := [
						{
							"has_fight": true,
							"fight_odds": {
								"mode": "trial_fights", "situation": "foreseen", "p_hat": 0.74, "chance": 0.74, "ci_95": 0.06, "ci_half_width": 0.06, "wilson_lo": 0.65,
								"samples": 24, "enemy_talisman_caution": false, "alarm_stepped": true,
							},
						},
						{
							"has_fight": true,
							"fight_odds": {
								"mode": "qualitative_band", "situation": "ambush", "chance": -1.0, "band_key": "even", "band": "even",
								"e_qual": 0.52, "enemy_talisman_caution": true, "alarm_stepped": false,
							},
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
					ms._open_window("character", "", "formation", ms._end_turn)
					await ms._frames(2)
					var cw_dp: CharacterWindow = ms._win.window("character") as CharacterWindow
					if cw_dp != null:
						cw_dp.show_view(cv_dp, "formation", false)
					ms._position_alert_row()
				"l10n_typo_map":
					TranslationServer.set_locale("vi")
					if ms._settings != null:
						ms._settings.set_value("spirit_stone_format", "graded")
					ms._stones.show_value(HudReadouts.decompose_lt(99999, "graded", false, true), "▲", ms._t("ui.map.linh_thach") + " 99.999")
					ms._box_sect.visible = true
					ms._box_sect.show_value("1.240", "▲", ms._t("ui.hud.box.sect"))
					TooltipLayer.set_tip(ms._stones, {
						"title": "Lạc Hà Tông (落霞宗) · Ầ Ấ Ẩ Ẫ Ậ Ự",
						"fact": "Thiên Nguyên 1204 · Xuân · 9,9Th ▲",
						"summary": "Vân Hải Chi Địa — kiểm chứng không tofu & nghiêng thật.",
						"body": [
							{"type": "text", "text": "Tông môn: "},
							{"type": "link", "kind": "sect", "key": "sect", "text": "Lạc Hà Tông (落霞宗)"},
							{"type": "text", "text": " tại "},
							{"type": "link", "kind": "place", "key": "place", "text": "Thanh Vân Phong (青雲峰)"},
							{"type": "text", "text": " · Ngũ hành: 金 木 水 火 土 · 宗 · UI: ✓ ✗ ▸ ▾ ● ○ ◈ ✦ ↗ │ ❖"},
						],
						"lines": ["Chữ nghiêng Literata Italic VF & Hán tự không tofu (G_tofu = 0)."],
					})
					ms._stones.grab_focus()
					await ms._frames(2)
					await ms._key(KEY_Q)
					await ms._frames(3)
				"l10n_typo_char":
					TranslationServer.set_locale("vi")
					if ms._settings != null:
						ms._settings.set_value("spirit_stone_format", "graded")
					ms._stones.show_value(HudReadouts.decompose_lt(999999999, "graded", false, true), "▲", ms._t("ui.map.linh_thach") + " 999.999.999")
					ms._box_sect.visible = true
					ms._box_sect.show_value("1.240", "▲", ms._t("ui.hud.box.sect"))
					ms._open_window("character", "", "", ms._end_turn)
					await ms._frames(3)
				"l10n_typo_rel":
					TranslationServer.set_locale("vi")
					if ms._settings != null:
						ms._settings.set_value("spirit_stone_format", "graded")
					ms._stones.show_value(HudReadouts.decompose_lt(99999, "graded", false, true), "▲", ms._t("ui.map.linh_thach") + " 99.999")
					ms._open_window("relationships", "", "", ms._end_turn)
					await ms._frames(2)
					var rw_l10n: RelationshipsWindow = ms._win.window("relationships") as RelationshipsWindow
					if rw_l10n != null:
						rw_l10n.show_view(ms._relationships_fixture(), "", false)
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
					var sc_m: ScrollContainer = ms._menu.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer if not ms._menu.find_children("*", "ScrollContainer", true, false).is_empty() else null
					if sc_m != null:
						sc_m.scroll_vertical = 9999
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
							"mismatch": false,
						},
						{
							"slot": "slot_legacy_sweep",
							"name": "Cố Nhân",
							"player": "Cố Nhân",
							"realm": "Trúc Cơ",
							"date": "Thiên Nguyên 1201 · Thu",
							"saved_at": "2026-11-20 18:30",
							"mismatch": false,
						},
					]
					ms._menu.open_menu("load", ms._end_turn)
				"l10n_sweep_person":
					var near_p: Array = GameQuery.people_at(ms.session, ms._here_id())
					if not near_p.is_empty():
						var target_id: String = str((near_p[0] as Dictionary).get("id", ""))
						if target_id != "":
							ms._open_person(target_id, ms._end_turn)
							await ms._frames(3)
							ms._win.show_reply([
								ms._t("ui.map.a_rival_foundation_disciple_blocks_the_mount"),
								ms._t("ui.way.capstones_summary", {"cost": 2}),
							])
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
					ms._open_window("codex", "achievements", "", ms._end_turn)
					await ms._frames(2)
					var cw_s: CodexWindow = ms._win.window("codex") as CodexWindow
					if cw_s != null:
						cw_s.show_view(ms._codex_fixture("achievements"), "achievements", false)
						ms._win.sync_title()
					ms._toast_stack.clear_all()
					ms._toast_stack.set_deferred_mode(false)
					var toasts_s: Array = ms._achievement_toast_fixture()
					if not toasts_s.is_empty():
						ms._toast_stack.push_achievement(toasts_s[0])
					ms._toast_stack.tick(0.25)
					ms._layout_bottom_toolbar()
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
				_:
					continue
			await ms._frames(8)
			await RenderingServer.frame_post_draw
			var abs_out: String = ProjectSettings.globalize_path(out_p)
			DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
			ms.get_viewport().get_texture().get_image().save_png(abs_out)
			print("BATCH_SHOT %s -> %s (%s)" % [tag_k, abs_out, str(ms.get_viewport_rect().size)])
		ms.get_tree().quit()
		return
	if ms._arg_value("--open-menu", "") != "":   # --open-menu=menu|save|load|settings: the game menu in the shot
		ms._open_menu(ms._arg_value("--open-menu", "menu"), null, ms._args.has("--menu-fight"))
		await ms._frames(5)
	if ms._args.has("--formations-fixture"):   # display only: a few more known formations for the Combat tab's shot
		for fid in ["luong_nghi", "tam_tai", "loi_dinh", "ngu_hanh", "quy_giap"]:   # Five Phases and Turtle Shell cannot be set yet
			ms.session.learn_diagram(fid)
		ms.session.set_diagram(ms._arg_value("--formation", "luong_nghi"))
		ms._open_window("character", "", "formation", ms._end_turn)
		await ms._frames(4)
	if ms._args.has("--formation-gallery"):   # every catalogue formation on the in-engine board (the port check of the figures)
		var grid := GridContainer.new()
		grid.columns = 10
		grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		grid.add_theme_constant_override("h_separation", 2)
		grid.add_theme_constant_override("v_separation", 2)
		ms.add_child(grid)
		for fv in GameQuery.formation_catalogue(ms.session):
			var b := FormationBoard.new()
			b.node_px = 12.0
			b.labels = false
			b.custom_minimum_size = Vector2(ms.get_viewport_rect().size.x / 10.0 - 2.0, ms.get_viewport_rect().size.y / 5.0 - 2.0)
			b.show_view(fv)
			grid.add_child(b)
		await ms._frames(4)
	if ms._args.has("--practice-fight"):   # the fight screen in the shot: a practice fight with the first person here, played
		var here_people: Array = GameQuery.people_at(ms.session, ms._here_id())   # to --fight-at-ms (default 6000)
		if not here_people.is_empty():
			ms._open_practice_fight(str(here_people[0].id))
			await ms._frames(3)
			ms._fight.call("_seek", float(ms._arg_value("--fight-at-ms", "6000")))
			await ms._frames(4)
	if ms._args.has("--open-dropdown"):   # the first dropdown on screen opened (the themed PopupMenu in the shot)
		var opts: Array = ms.find_children("*", "OptionButton", true, false).filter(func(o): return (o as Control).is_visible_in_tree())
		if not opts.is_empty():
			(opts[0] as OptionButton).show_popup()
		await ms._frames(4)
	if ms._arg_value("--zoom", "") == "region":
		ms._toggle_zoom()
	# --zoom-px=N: N screen px per tile, centred on the player (hud.md Map zoom); --cb: the red-green palette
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
	# --pan-bench=N: pans the map steadily for N frames at the --zoom-px zoom and prints the frame and map-draw times
	# (a dev probe for the map's framerate; user 2026-11-24: "the framerate is horrible when zoomed in and moving")
	var bench: int = int(ms._arg_value("--pan-bench", "0"))
	if bench > 0:
		await ms._frames(30)
		var frames: Array = []
		var draws: Array = []
		var last: int = Time.get_ticks_usec()
		var parts: Dictionary = {}
		var zoom_bench: bool = ms._args.has("--zoom-bench")   # zoom in and out between the fit and 30 px instead of panning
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
		var mean := func(a: Array) -> float: return float(a.reduce(func(x, y): return x + y, 0)) / maxf(1.0, a.size()) / 1000.0
		print("PANBENCH px %.1f known %d frames %d: frame mean %.1f ms p95 %.1f ms max %.1f ms (%.0f fps); map draw mean %.1f ms p95 %.1f ms" % [
			ms._map.tile_scale(), ms._known_cache.size(), bench, mean.call(frames), frames[int(frames.size() * 0.95)] / 1000.0,
			frames[-1] / 1000.0, 1000.0 / maxf(0.001, mean.call(frames)), mean.call(draws), draws[int(draws.size() * 0.95)] / 1000.0])
		print("PANBENCH parts (mean ms): ", ", ".join(parts.keys().map(func(k): return "%s %.1f" % [k, float(parts[k]) / bench / 1000.0])))
		ms.get_tree().quit()
		return
	# --turns=N: ends N seasons first (answering events with the first affordable option), printing each End turn wait,
	# so the default path (rating fights on) can be timed; --quit-in-turn quits while the last season is resolving.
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
		for i in 10:
			await ms.get_tree().process_frame
	if ms._args.has("--tip"):
		ms._stones.grab_focus()
		await ms._frames(2)
		await ms._key(KEY_Q)
		await ms._key(KEY_ENTER)
	for i in 20:
		await ms.get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("SCALE window=%s factor=%.3f layout=%s end_turn_font=%d" % [str(ms.get_window().size), ms.get_window().content_scale_factor, str(ms.size), ms._end_turn.get_theme_font_size("font_size")])
	# --shots=tag:px,tag:px: several zoom states from one launch, saved as <path without .png>-<tag>.png (px 0 = the fit)
	var shots: String = ms._arg_value("--shots", "")
	if shots != "":
		ms._apply_accessibility(true, ms._args.has("--cb"))
		# --alive-at=S: the alive layer runs in the shots, its clock at S seconds (smoke and clouds show; zooms stay
		# instant); --season=N shows season N's snow (0 Xuan .. 3 Dong)
		if ms._arg_value("--alive-at", "") != "" and ms._map.alive_layer() != null:
			ms._map.alive_layer().set_reduced_motion(false)
			ms._map.alive_layer().set_clock(float(ms._arg_value("--alive-at", "0")))
		if ms._arg_value("--place", "") != "":   # --place=CID: a known place's panel open in the shots (by continent id)
			ms._open_place_by_continent_id(int(ms._arg_value("--place", "0")))
		if ms._arg_value("--province", "") != "":   # --province=ID: the province panel open in the shots
			ms._open_province(int(ms._arg_value("--province", "0")))
			if ms._arg_value("--province-tab", "") != "":
				ms._province.jump_to(str(ProvinceWindow.SECTIONS[clampi(int(ms._arg_value("--province-tab", "0")), 0, 4)][0]))
		if ms._arg_value("--map-mode", "") != "":   # --map-mode=development|goods in the shots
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
				if kv.size() > 3:   # tag:px:x:y aims the shot at tile (x, y) instead of the player
					ms._map.set_region_zoom(true, Vector2(float(kv[2]), float(kv[3])) + Vector2(0.5, 0.5))
				elif here.has("tile"):
					ms._map.set_region_zoom(true, Vector2(int(here.tile[0]), int(here.tile[1])) + Vector2(0.5, 0.5))
				ms._map.zoom_by(px / ms._map.tile_scale())
			ms._refresh()
			await ms._frames(4)
			# zoomed in close: wait (up to 10 s) for the streamed near tiles in view to load (MapView near_hi)
			var waited: int = 0
			while ms._map.hi_probe().active and (int(ms._map.hi_probe().pending) > 0 or waited < 3) and waited < 600:
				await ms.get_tree().process_frame
				waited += 1
			await ms._frames(2)
			var al: AliveLayer = ms._map.alive_layer()
			print("SHOT %s px %.1f weight %.2f streamed %s alive %s" % [kv[0], ms._map.tile_scale(), ms._map.near_weight(), str(ms._map.hi_probe()),
				"off" if al == null else ("running %s smoke %d t %.1f" % [str(al.is_running()), al.smoke_count(), al.clock()])])
			await RenderingServer.frame_post_draw
			ms.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path.get_basename() + "-" + kv[0] + ".png"))
		ms.get_tree().quit()
		return
	ms.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	ms.get_tree().quit()


