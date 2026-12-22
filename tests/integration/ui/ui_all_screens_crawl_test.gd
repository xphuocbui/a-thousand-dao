extends DaoTestSuite
## Comprehensive integration UI crawler test across all MapScreen states, WindowHost windows/tabs,
## FullScreenHost screens/tabs, FightScreen, HUD overlays, GameMenu, WindowHost history (incl. gone),
## dual resolutions (1920x1080 & 1280x720), live locale switch (en <-> vi), and save/reload post-load state.
##
## Deterministic, headless, zero residual disk state, verified 0 orphan nodes on teardown.
## test-shards: 3
## Sharded: tools/run-tests-balanced.py runs this file 3 times with TEST_SHARD=i/3; each shard
## takes every 3rd independent screen group across all 5 crawl passes, and WindowHost history
## runs on shard 0. With no TEST_SHARD env var it runs 100% of screens and checks.

const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const CRAWL_SEED := 7331
const RES_1080 := Vector2i(1920, 1080)
const RES_720 := Vector2i(1280, 720)

const FORBIDDEN_LITERALS := [
	["raw warning emoji (U+26A0)", "⚠"],
	["raw lock emoji (U+1F512)", "🔒"],
	["raw CLI hint ('tree start)", "'tree start"],
	["raw ASCII route placeholder ( · ... · )", " · ... · "],
	["raw Unicode route placeholder ( · … · )", " · … · "],
]

static var _re_l10n_key: RegEx = null
static var _re_missing: RegEx = null
static var _re_el_key: RegEx = null
static var _re_todo: RegEx = null
static var _re_emoji: RegEx = null
static var _clean_text_cache: Dictionary = {}


## This process's shard [i, n] from TEST_SHARD ("i/n"); [0, 1] when unset.
static func _shard() -> Vector2i:
	var v: String = OS.get_environment("TEST_SHARD")
	if v == "" or not v.contains("/"):
		return Vector2i(0, 1)
	var parts: PackedStringArray = v.split("/")
	if parts.size() < 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i(0, 1)
	var total: int = maxi(1, int(parts[1]))
	var idx: int = clampi(int(parts[0]), 0, total - 1)
	return Vector2i(idx, total)


## True when screen group [param idx] belongs to this shard.
static func _mine(idx: int) -> bool:
	var sh: Vector2i = _shard()
	return idx % sh.y == sh.x


## True on shard 0 (one-off history check) and when not sharded.
static func _first() -> bool:
	return _shard().x == 0


static func _ensure_regexes() -> void:
	if _re_l10n_key == null:
		_re_l10n_key = RegEx.new()
		_re_l10n_key.compile("\\b(?:ui|err|a11y|tip)\\.[a-z0-9_]+(?:\\.[a-z0-9_]+)+")
	if _re_missing == null:
		_re_missing = RegEx.new()
		_re_missing.compile("\\[MISSING:[^\\]]*\\]")
	if _re_el_key == null:
		_re_el_key = RegEx.new()
		_re_el_key.compile("(?<![A-Za-z0-9_])el:[a-z0-9_]*")
	if _re_todo == null:
		_re_todo = RegEx.new()
		_re_todo.compile("\\b(?:TODO|FIXME)\\b")
	if _re_emoji == null:
		_re_emoji = RegEx.new()
		_re_emoji.compile("[\\x{1F300}-\\x{1FAFF}\\x{26A0}\\x{2705}\\x{274C}\\x{2B50}]")


static func _build_headless_gd() -> GameData:
	# Clone small_game_data() with mutable ui_hud and combat_rankings so heavy map layers,
	# terrain/alive shaders, and province index tables stay disabled without mutating the frozen cache.
	var gd: GameData = TestFixtures.clone_game_data(
		["ui_hud", "combat_rankings"],
		TestFixtures.small_game_data()
	)
	var hud_cfg: Dictionary = gd.file("ui_hud")
	var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
		gb[k] = ""
	gb["terrain_shader"] = {}
	gb["alive"] = {}
	hud_cfg["greybox"] = gb
	var rk: Dictionary = gd.file("combat_rankings")
	if rk.has("enabled"):
		rk["enabled"] = false
	gd.freeze()
	return gd


static func _collect_tip_strings(tip: Variant, out: Array[String]) -> void:
	if tip is String:
		var s: String = tip
		if s != "":
			out.append(s)
	elif tip is Dictionary:
		var d: Dictionary = tip
		for k in ["title", "fact", "summary", "text", "body", "reason"]:
			if d.has(k) and str(d[k]) != "":
				out.append(str(d[k]))
		if d.has("lines") and d.lines is Array:
			for ln in Array(d.lines):
				out.append(str(ln))
	elif tip is Array:
		for item in Array(tip):
			_collect_tip_strings(item, out)


static func _check_text(txt: String, ctx: String, where: String, hits: Array[String]) -> void:
	if txt.is_empty() or _clean_text_cache.has(txt):
		return
	if txt.strip_edges().is_empty():
		_clean_text_cache[txt] = true
		return
	var hits_before: int = hits.size()
	for rule in FORBIDDEN_LITERALS:
		if txt.contains(str(rule[1])):
			hits.append("%s | %s matched %s in %s" % [ctx, where, str(rule[0]), JSON.stringify(txt.substr(0, 120))])
	if txt.contains("[MISSING:") and _re_missing.search(txt) != null:
		hits.append("%s | %s matched missing l10n marker in %s" % [ctx, where, JSON.stringify(txt.substr(0, 120))])
	if txt.contains(".") and (txt.contains("ui.") or txt.contains("err.") or txt.contains("a11y.") or txt.contains("tip.")) and _re_l10n_key.search(txt) != null:
		hits.append("%s | %s matched raw l10n key in %s" % [ctx, where, JSON.stringify(txt.substr(0, 120))])
	if txt.contains("el:") and _re_el_key.search(txt) != null:
		hits.append("%s | %s matched raw el: key in %s" % [ctx, where, JSON.stringify(txt.substr(0, 120))])
	if (txt.contains("TODO") or txt.contains("FIXME")) and _re_todo.search(txt) != null:
		hits.append("%s | %s matched TODO/FIXME in %s" % [ctx, where, JSON.stringify(txt.substr(0, 120))])
	if _re_emoji.search(txt) != null:
		hits.append("%s | %s matched forbidden emoji in %s" % [ctx, where, JSON.stringify(txt.substr(0, 120))])
	if hits.size() == hits_before:
		_clean_text_cache[txt] = true


static func _audit_control_text(ctl: Control, ctx: String, where: String, text_hits: Array[String]) -> void:
	if ctl.tooltip_text != "":
		text_hits.append("%s | %s has built-in tooltip_text=%s" % [ctx, where, JSON.stringify(ctl.tooltip_text)])
	if ctl is Label:
		_check_text((ctl as Label).text, ctx, where, text_hits)
	elif ctl is RichTextLabel:
		_check_text((ctl as RichTextLabel).get_parsed_text(), ctx, where, text_hits)
	elif ctl is Button:
		_check_text((ctl as Button).text, ctx, where, text_hits)
	elif ctl is LinkButton:
		_check_text((ctl as LinkButton).text, ctx, where, text_hits)
	elif ctl is LineEdit:
		_check_text((ctl as LineEdit).placeholder_text, ctx, where + ".placeholder", text_hits)
		_check_text((ctl as LineEdit).text, ctx, where + ".text", text_hits)
	if ctl.has_meta(TooltipLayer.META):
		var tips: Array[String] = []
		_collect_tip_strings(ctl.get_meta(TooltipLayer.META), tips)
		for ts in tips:
			_check_text(ts, ctx, where + ".tooltip", text_hits)


static func _audit_visible_subtree(ms: Control, scope: Node, ctx: String, vp_size: Vector2, text_hits: Array[String], layout_1080_hits: Array[String], visited: Array[String]) -> void:
	if not visited.has(ctx):
		visited.append(ctx)
	if scope == null or not is_instance_valid(scope):
		return
	var check_1080_layout: bool = int(vp_size.x) >= 1900
	if not check_1080_layout:
		var node_stack: Array[Node] = [scope]
		while not node_stack.is_empty():
			var n: Node = node_stack.pop_back()
			if n == null or not is_instance_valid(n):
				continue
			if n is Control:
				var ctl := n as Control
				if not ctl.is_visible_in_tree():
					continue
				_audit_control_text(ctl, ctx, "%s(%s)" % [ctl.name, ctl.get_class()], text_hits)
			for ch in n.get_children():
				node_stack.append(ch)
		return

	var vp_rect := Rect2(Vector2.ZERO, vp_size)
	var init_sc: ScrollContainer = null
	var init_sc_rect := Rect2()
	var init_sc_h_off: bool = false
	var init_has_clip: bool = false
	var ap: Node = scope.get_parent()
	while ap != null and ap != ms:
		if init_sc == null and ap is ScrollContainer:
			init_sc = ap as ScrollContainer
			init_sc_rect = init_sc.get_global_rect()
			init_sc_h_off = (
				init_sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
				or init_sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER
			)
		if not init_has_clip and ap is Control and (ap as Control).clip_contents:
			init_has_clip = true
		ap = ap.get_parent()

	var stack: Array = [[scope, init_sc, init_sc_rect, init_sc_h_off, init_has_clip]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var n: Node = entry[0] as Node
		if n == null or not is_instance_valid(n):
			continue
		var cur_sc: ScrollContainer = entry[1] as ScrollContainer
		var cur_sc_rect: Rect2 = entry[2] as Rect2
		var cur_sc_h_off: bool = bool(entry[3])
		var cur_has_clip: bool = bool(entry[4])
		var next_sc: ScrollContainer = cur_sc
		var next_sc_rect: Rect2 = cur_sc_rect
		var next_sc_h_off: bool = cur_sc_h_off
		var next_has_clip: bool = cur_has_clip
		if n is Control:
			var ctl := n as Control
			if not ctl.is_visible_in_tree():
				continue
			var where := "%s(%s)" % [ctl.name, ctl.get_class()]
			_audit_control_text(ctl, ctx, where, text_hits)

			if ctl.modulate.a > 0.01 and ctl.name != "A11yLiveRegion" and ctl.size.x > 0.5 and ctl.size.y > 0.5:
				var gr: Rect2 = ctl.get_global_rect()
				if cur_sc == null:
					if not cur_has_clip and (gr.position.x < vp_rect.position.x - 2.0 or gr.position.y < vp_rect.position.y - 2.0 or gr.end.x > vp_rect.end.x + 2.0 or gr.end.y > vp_rect.end.y + 2.0):
						layout_1080_hits.append("%s | %s viewport_overflow rect=%s vp=%s" % [ctx, where, str(gr), str(vp_size)])
				else:
					if cur_sc_h_off and (gr.position.x < cur_sc_rect.position.x - 2.0 or gr.end.x > cur_sc_rect.end.x + 2.0):
						layout_1080_hits.append("%s | %s scroll_horiz_overflow rect=%s scroll=%s" % [ctx, where, str(gr), str(cur_sc_rect)])
			if ctl != ms:
				if ctl is ScrollContainer:
					next_sc = ctl as ScrollContainer
					next_sc_rect = next_sc.get_global_rect()
					next_sc_h_off = (
						next_sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
						or next_sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER
					)
				if ctl.clip_contents:
					next_has_clip = true

		for ch in n.get_children():
			stack.append([ch, next_sc, next_sc_rect, next_sc_h_off, next_has_clip])


func _frames(n: int = 2) -> void:
	for _i in n:
		await get_tree().process_frame


func _resize_and_settle(ms: Control, res: Vector2i) -> Vector2:
	if get_tree().root.size != res:
		get_tree().root.size = res
		await _frames(2)
	else:
		await _frames(1)
	if ms._win != null and ms._win.visible:
		ms._win.sync_width()
		await _frames(1)
	if ms._full != null and ms._full.visible:
		ms._full._apply_full_bleed()
		await _frames(1)
	if ms._menu != null and ms._menu.visible:
		ms._menu.fit_height(float(res.y))
		await _frames(1)
	return ms.get_viewport_rect().size


func _dismiss_modals(ms: Control) -> void:
	var closed_any: bool = false
	if ms._perk_picker != null and ms._perk_picker.visible:
		ms._perk_picker.close_picker()
		closed_any = true
	if ms._way_glimpse_modal != null and ms._way_glimpse_modal.visible:
		ms._way_glimpse_modal.close_modal()
		closed_any = true
	if ms._centre != null and ms._centre.visible:
		ms._centre.hide_window()
		ms._on_centre_closed()
		closed_any = true
	if ms._dim.visible:
		ms._dim.visible = false
		closed_any = true
	if ms._tips != null and ms._tips.is_open():
		ms._tips.close_all()
		closed_any = true
	if closed_any:
		await _frames(1)


func _find_local_npc(s: GameSession) -> String:
	var here_id: String = str(GameQuery.player(s).get("location_id", ""))
	for rec in GameQuery.people_at(s, here_id):
		if rec is Dictionary and str(rec.get("id", "")) != "":
			return str(rec.get("id", ""))
	for p in GameQuery.known_places(s):
		for rec in GameQuery.people_at(s, str(p.get("id", ""))):
			if rec is Dictionary and str(rec.get("id", "")) != "":
				return str(rec.get("id", ""))
	return ""


func _enrich_mid_life(ms: Control) -> void:
	var s: GameSession = ms.session
	var gd: GameData = ms.gd
	var target_sect_id: String = ""
	var target_seat_id: String = ""
	for sec in s.db.all("sects"):
		if sec is Dictionary and str(sec.get("kind", "")) == "great" and str(sec.get("seat_id", "")) != "":
			target_sect_id = str(sec.get("id", ""))
			target_seat_id = str(sec.get("seat_id", ""))
			break
	if target_seat_id != "":
		s.player.location_id = target_seat_id
		s.db.discover_place(target_seat_id)
	s.player.realm_index = 1
	s.player.stage = 1
	s.player.level = Ladder.stage_first_level(gd, 1, 1)
	s.player.level_peak = s.player.level
	s.player.linh_thach = 25000
	s.player.tree_points = 35
	s.player.linh_can.elements["hoa"] = 55.0
	s.player.linh_can.elements["kim"] = 35.0
	s.sync_player()
	if target_sect_id != "":
		s.join_sect(target_sect_id)
	var t: DaoDoTree = ms._dao_do_screen.tree
	if t != null:
		var start_id: int = t.npc_start(s.player.linh_can, gd)
		if start_id >= 0 and not s.player.tree_nodes.has(start_id):
			s.player.tree_nodes.append(start_id)
	s.player.ways_unlocked = ["kiem", "hoa"]
	s.player.way_nodes_open = {"kiem": [0], "hoa": [0]}
	var mv_here: Dictionary = GameQuery.market_view(s, s.player.location_id)
	var bought_n: int = 0
	for row_v in Array(mv_here.get("buy", [])):
		if bought_n >= 6:
			break
		if row_v is Dictionary:
			var iid: String = str((row_v as Dictionary).get("id", ""))
			if iid != "" and bool(s.buy_bulk(iid, 1).get("ok", false)):
				bought_n += 1
	if str(s.player.home_id) == "":
		s.claim_abode()
	if str(s.player.home_id) == "":
		s.take_residence(0)
	ms.turn.choose_cultivate()
	var res: Dictionary = ms.turn.end_turn()
	ms.turn.after_turn(res, str(GameQuery.player(s).get("location_id", "")))
	if s.has_pending_event():
		s.run(s.choose.bind(0))
	if s.has_pending_mercy():
		s.run(s.mercy.bind(0))
	ms._refresh()
	await _frames(1)


func _crawl_pass(ms: Control, phase: String, res: Vector2i, npc_id: String, prov_id: int, text_hits: Array[String], layout_1080_hits: Array[String], visited: Array[String], cached_fight: Dictionary = {}) -> void:
	var vp: Vector2 = await _resize_and_settle(ms, res)
	var check_1080_layout: bool = int(vp.x) >= 1900
	var tag := "%s/%dx%d" % [phase, res.x, res.y]
	await _dismiss_modals(ms)
	ms._set_zones_shown(true)
	ms._refresh()
	await _frames(1)

	# 30 independent screen groups (0..29) partitioned deterministically across TEST_SHARD=i/n.
	if _mine(0):
		for pair in [["Z1", ms._z1], ["Z2", ms._z2_box], ["Outliner", ms._outliner_plate], ["Z3", ms._z3], ["Z4", ms._z4], ["Z5", ms._z5]]:
			_audit_visible_subtree(ms, pair[1], tag + "/HUD/" + str(pair[0]), vp, text_hits, layout_1080_hits, visited)

	# PlacesPanel + TextPanel + FocusComparison + CentreWindow + GameMenu + PerkPickerOverlay
	if _mine(1):
		ms._toggle_places(ms._places_button)
		await _frames(1)
		for fk in ["all", "seats", "towns", "markets", "natural"]:
			if ms._places.active_filter() != fk:
				ms._places.set_filter(fk)
				if check_1080_layout:
					await _frames(1)
			_audit_visible_subtree(ms, ms._places, tag + "/PlacesPanel:" + fk, vp, text_hits, layout_1080_hits, visited)
		ms._places.close_panel()

	if _mine(2):
		ms._open_place_details(ms._here_id())
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, ms._panel, tag + "/TextPanel:place", vp, text_hits, layout_1080_hits, visited)
		ms._panel.close_panel()

	if _mine(3):
		ms._open_comparison(TurnController.FOCUS_CULTIVATE, "")
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, ms._comparison, tag + "/FocusComparison", vp, text_hits, layout_1080_hits, visited)
		ms._comparison.cancel()
		ms._on_comparison_closed()

	if _mine(4):
		ms._centre.show_summary("Season Summary", ["Cultivated steadily."])
		ms._centre.fit_height(float(res.y))
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, ms._centre, tag + "/CentreWindow", vp, text_hits, layout_1080_hits, visited)
		ms._centre.hide_window()
		ms._on_centre_closed()

	if _mine(5):
		ms._open_menu("menu", ms._menu_button, false)
		for page in ["menu", "new_game", "save", "load", "settings"]:
			if page != "menu":
				ms._menu.show_page(page)
			ms._menu.fit_height(float(res.y))
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, ms._menu, tag + "/GameMenu:" + page, vp, text_hits, layout_1080_hits, visited)
		ms._menu.close_menu()

	if _mine(6):
		var pview: Dictionary = PerkPickerOverlay.build_offer_view(ms.gd, ["dao_cot", "dan_tam", "tho_nguyen"], "birth", "thien_dinh", false, {"name": "Vô Danh", "realm_label": "Luyện Khí", "origin": "tan_tu", "held_perks": []})
		ms._perk_picker.open_picker(pview, ms._end_turn)
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, ms._perk_picker, tag + "/PerkPickerOverlay", vp, text_hits, layout_1080_hits, visited)
		ms._perk_picker.close_picker()

	# All 15 WindowHost window kinds & tabs
	var wh: WindowHost = ms._win
	var any_win: bool = false
	if _mine(7):
		any_win = true
		ms._open_window("character", "", "", ms._sheet_button)
		var cw: CharacterWindow = wh.window("character") as CharacterWindow
		for tab in ["overview", "combat", "equipment", "fate"]:
			cw.open_tab(tab)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:character:player:" + tab, vp, text_hits, layout_1080_hits, visited)
	if _mine(8) and npc_id != "":
		any_win = true
		ms._open_window("character", npc_id, "interact", ms._end_turn)
		var cw_npc: CharacterWindow = wh.window("character") as CharacterWindow
		for tab in ["interact", "overview", "combat", "equipment", "fate"]:
			cw_npc.open_tab(tab)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:character:npc:" + tab, vp, text_hits, layout_1080_hits, visited)

	if _mine(9):
		any_win = true
		ms._open_window("provinces", str(prov_id), "overview", ms._end_turn)
		var pw: ProvinceWindow = wh.window("provinces") as ProvinceWindow
		for sec in ["overview", "places", "economy", "works", "modifiers"]:
			if sec != "overview":
				pw.jump_to(sec)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:provinces:" + sec, vp, text_hits, layout_1080_hits, visited)

	if _mine(10):
		any_win = true
		ms._open_window("inventory", "", "", ms._stones)
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, wh, tag + "/Window:inventory", vp, text_hits, layout_1080_hits, visited)

	if _mine(11):
		any_win = true
		ms._open_window("sect", "", "", ms._end_turn)
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, wh, tag + "/Window:sect", vp, text_hits, layout_1080_hits, visited)

	if _mine(12):
		any_win = true
		ms._open_window("relationships", "", "", ms._end_turn)
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, wh, tag + "/Window:relationships", vp, text_hits, layout_1080_hits, visited)

	if _mine(13):
		any_win = true
		ms._open_window("rankings", "", "", ms._box_power)
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, wh, tag + "/Window:rankings:off", vp, text_hits, layout_1080_hits, visited)
		var rk_win: RankingsWindow = wh.window("rankings") as RankingsWindow
		rk_win.realm_names = ms.gd.realms().map(func(r): return str(r.get("name", "")))
		wh.open_view("rankings", {
			"on": true, "which": "1", "title": "Trúc Cơ", "player_realm": 1, "player_rank": 4, "total": 120,
			"last_batch": {"panels": 4, "queued": 10, "panel_fights": 24, "pair_fights": 8},
			"rows": [
				{"rank": 1, "id": "r1", "name": "Lý Thanh Phong", "sect": "Lạc Hà Tông", "stage": "Late", "realm": "Trúc Cơ", "power": 182.0, "rating": 182.0, "base": 180.0, "offset": 2.0, "state": "rated", "delta": 4, "n": 6, "you": false, "portrait": {}},
				{"rank": 2, "id": "r2", "name": "Hàn Lập", "sect": "Hoàng Phong Cốc", "stage": "Mid", "realm": "Trúc Cơ", "power": 164.0, "rating": 164.0, "base": 164.0, "offset": 0.0, "state": "provisional", "delta": 0, "n": 2, "you": false, "portrait": {}},
				{"rank": 3, "id": "r3", "name": "Nam Cung Uyển", "sect": "Yểm Nguyệt Tông", "stage": "Mid", "realm": "Trúc Cơ", "power": 158.0, "rating": 158.0, "base": 156.0, "offset": 2.0, "state": "rated", "delta": -1, "n": 5, "you": false, "portrait": {}},
				{"rank": 4, "id": "r4", "name": "Vô Danh", "sect": "Tán tu", "stage": "Early", "realm": "Trúc Cơ", "power": 120.0, "rating": 120.0, "base": 120.0, "offset": 0.0, "state": "provisional", "delta": 2, "n": 3, "you": true, "portrait": {}},
			],
		}, "", ms._box_power)
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, wh, tag + "/Window:rankings:populated", vp, text_hits, layout_1080_hits, visited)

	if _mine(14):
		any_win = true
		for wk in ["", "linh_thach"]:
			ms._open_window("wiki", wk, "", ms._end_turn)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:wiki:" + (wk if wk != "" else "index"), vp, text_hits, layout_1080_hits, visited)

	if _mine(15):
		any_win = true
		ms._open_window("codex", "", "", ms._end_turn)
		var cx: CodexWindow = wh.window("codex") as CodexWindow
		for bk in CodexWindow.FALLBACK_BOOK_ORDER:
			cx.select_book(bk)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:codex:" + bk, vp, text_hits, layout_1080_hits, visited)

	if _mine(16):
		any_win = true
		ms._open_window("quests", "", "", ms._end_turn)
		var qw: QuestsWindow = wh.window("quests") as QuestsWindow
		for qt in QuestsWindow.TAB_ORDER:
			qw.select_tab(qt)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:quests:" + qt, vp, text_hits, layout_1080_hits, visited)

	if _mine(17):
		any_win = true
		ms._open_window("news", "", "", ms._end_turn)
		var nw: NewsWindow = wh.window("news") as NewsWindow
		for nf in NewsWindow.FILTER_ORDER:
			nw.select_filter(nf)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:news:" + nf, vp, text_hits, layout_1080_hits, visited)

	if _mine(18):
		any_win = true
		ms._open_window("beasts", "", "", ms._end_turn)
		var bw: BeastsWindow = wh.window("beasts") as BeastsWindow
		for bt in [BeastsWindow.TAB_BEASTS, BeastsWindow.TAB_INSECTS]:
			bw.set_tab(bt)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:beasts:" + bt, vp, text_hits, layout_1080_hits, visited)

	if _mine(19):
		any_win = true
		wh.open_view("market", MarketWindow.sample_view("plain", false), "buy", ms._end_turn)
		var mw: MarketWindow = wh.window("market") as MarketWindow
		for mt in MarketWindow.TABS:
			mw.set_tab(mt)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:market:" + mt, vp, text_hits, layout_1080_hits, visited)

	if _mine(20):
		any_win = true
		wh.open_view("barter", BarterWindow.sample_view("plain", false, 18), "tier1", ms._end_turn)
		var barw: BarterWindow = wh.window("barter") as BarterWindow
		for btab in BarterWindow.TABS:
			barw.set_tab(btab)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:barter:" + btab, vp, text_hits, layout_1080_hits, visited)

	if _mine(21):
		any_win = true
		ms._open_window("economy", "", "", ms._end_turn)
		var ew: EconomyWindow = wh.window("economy") as EconomyWindow
		for et in EconomyWindow.TABS:
			ew.set_tab(et)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, wh, tag + "/Window:economy:" + et, vp, text_hits, layout_1080_hits, visited)

	if any_win:
		wh.close_panel()

	# All 7 FullScreenHost screen kinds & tabs
	var fh: FullScreenHost = ms._full
	var any_full: bool = false
	if _mine(22):
		any_full = true
		ms._open_full("abode")
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, fh, tag + "/Full:abode", vp, text_hits, layout_1080_hits, visited)

	if _mine(23):
		any_full = true
		ms._open_full("dao_do")
		for dt in [DaoDoScreen.TAB_DAO_DO, DaoDoScreen.TAB_SIDE_TREES, DaoDoScreen.TAB_THE_WAY]:
			ms._dao_do_screen.switch_tab(dt, true)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, fh, tag + "/Full:dao_do:" + dt, vp, text_hits, layout_1080_hits, visited)

	if _mine(24):
		any_full = true
		ms._open_full("refining")
		for rt in [0, 1, 2, 3]:
			if ms._refining_screen.tab_idx != rt:
				ms._refining_screen.select_tab(rt)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, fh, tag + "/Full:refining:tab" + str(rt), vp, text_hits, layout_1080_hits, visited)

	if _mine(25):
		any_full = true
		ms._open_full("talismans")
		for tt in [0, 1, 2]:
			if ms._talisman_screen.tab_idx != tt:
				ms._talisman_screen.select_tab(tt)
			if check_1080_layout:
				await _frames(1)
			_audit_visible_subtree(ms, fh, tag + "/Full:talismans:tab" + str(tt), vp, text_hits, layout_1080_hits, visited)

	if _mine(26):
		any_full = true
		ms._open_full_fixture("auction", AuctionHouse.sample_view("live", "plain"))
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, fh, tag + "/Full:auction", vp, text_hits, layout_1080_hits, visited)

	if _mine(27):
		any_full = true
		ms._open_full("tribulation", "confirm")
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, fh, tag + "/Full:tribulation:confirm", vp, text_hits, layout_1080_hits, visited)

	if _mine(28):
		any_full = true
		ms._open_full_fixture("succession", {"karma": 5, "karma_earned": 3, "birth_mode": "thien_dinh", "heirs": [], "origins": []})
		if check_1080_layout:
			await _frames(1)
		_audit_visible_subtree(ms, fh, tag + "/Full:succession", vp, text_hits, layout_1080_hits, visited)

	if any_full:
		ms._close_full()

	# FightScreen (practice fight + fight prep)
	if _mine(29) and npc_id != "":
		if not cached_fight.is_empty():
			ms.debug_open_fight(cached_fight, ms._t("ui.map.practice_fight_a_preview_nothing_changes"))
		else:
			ms._open_practice_fight(npc_id)
		await _frames(1)
		assert_true(ms._fight.visible, "%s: FightScreen opens for NPC %s" % [tag, npc_id])
		_audit_visible_subtree(ms, ms._fight, tag + "/FightScreen", vp, text_hits, layout_1080_hits, visited)
		ms._fight.close_screen()


func test_all_screens_crawl_dual_resolution_locale_history_reload_zero_orphans() -> void:
	_ensure_regexes()
	_clean_text_cache.clear()
	await _frames(1)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var orig_win_size: Vector2i = get_tree().root.size

	var gd: GameData = _build_headless_gd()
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	assert_true(packed != null, "map_screen.tscn loads")
	var boot_sess: GameSession = TestFixtures.cached_session(
		CRAWL_SEED,
		{"mode": "roll", "name": "Vô Danh", "gender": "male", "origin": "tan_tu"},
		gd
	)
	var ms: Control = packed.instantiate() as Control
	ms.gd = gd
	ms.session = boot_sess
	ms._llm = boot_sess.llm
	ms._args = PackedStringArray(["--windowed-run", "--ratings-off", "--seed=%d" % CRAWL_SEED, "--locale=en"])
	get_tree().root.size = RES_1080
	add_child(ms)

	var waited: int = 0
	while (ms.session == null or ms._loading.visible or ms._job.is_running()) and waited < 3600:
		await _frames(1)
		waited += 1
	assert_true(ms.session != null, "MapScreen booted GameSession within timeout")
	await _frames(2)

	var text_hits: Array[String] = []
	var layout_1080_hits: Array[String] = []
	var visited: Array[String] = []
	var npc_id: String = _find_local_npc(ms.session)

	# Early life (1080p)
	await _crawl_pass(ms, "early_en", RES_1080, npc_id, 1, text_hits, layout_1080_hits, visited)

	# Mid-life (en 1080p & 720p)
	var sh: Vector2i = _shard()
	await _enrich_mid_life(ms)
	npc_id = _find_local_npc(ms.session)
	var raw_mid_fight: Dictionary = GameQuery.practice_fight(ms.session, npc_id) if (npc_id != "" and _mine(29)) else {}
	var mid_fight: Dictionary = raw_mid_fight if bool(raw_mid_fight.get("ok", false)) else {}
	await _crawl_pass(ms, "mid_en", RES_1080, npc_id, 1, text_hits, layout_1080_hits, visited, mid_fight)
	await _crawl_pass(ms, "mid_en", RES_720, npc_id, 1, text_hits, layout_1080_hits, visited, mid_fight)

	# WindowHost Back/Forward & Gone-Record history check (shard 0 / unsharded)
	if _first():
		var wh: WindowHost = ms._win
		ms._open_window("character", "", "", ms._sheet_button)
		ms._open_window("inventory", "", "", ms._stones)
		ms._open_window("economy", "", "", ms._end_turn)
		wh.back()
		assert_eq(wh.current_kind(), "inventory", "WindowHost back() steps to inventory")
		wh.forward()
		assert_eq(wh.current_kind(), "economy", "WindowHost forward() steps to economy")
		var orig_reader: Callable = wh.reader
		wh.reader = func(k: String, sub: String) -> Dictionary:
			if k == "character" and sub == "__crawl_gone__":
				return {"id": "__crawl_gone__", "name": "Gone NPC", "is_player": false, "alive": true, "realm_label": "Qi", "person": {"met": true, "verbs": {}}}
			return orig_reader.call(k, sub)
		assert_true(wh.open("character", "__crawl_gone__", ""), "open ephemeral character entry")
		assert_true(wh.open("wiki", "", ""), "open wiki after ephemeral character")
		wh.reader = func(k: String, sub: String) -> Dictionary:
			if k == "character" and sub == "__crawl_gone__":
				return {}
			return orig_reader.call(k, sub)
		wh.back()
		await _frames(1)
		assert_eq(wh.current_kind(), "character", "WindowHost back() onto gone entry keeps kind without crash")
		wh.reader = orig_reader
		wh.close_panel()

	# Locale switch en -> vi -> en
	ms.loc.set_locale("vi")
	await _frames(1)
	assert_eq(ms.loc.active_locale(), "vi", "locale switched to vi")
	await _crawl_pass(ms, "mid_vi", RES_1080, npc_id, 1, text_hits, layout_1080_hits, visited, mid_fight)
	ms.loc.set_locale("en")
	await _frames(1)
	assert_eq(ms.loc.active_locale(), "en", "locale switched back to en")

	# Save & Reload (post-load) — unique slot per PID & shard so parallel shards never collide on user://
	var slot_name := "crawl_test_tmp_slot_%d_%d" % [OS.get_process_id(), sh.x]
	ms._on_save_requested("Crawl Test", slot_name)
	waited = 0
	while ms._job.is_running() and waited < 1200:
		await _frames(1)
		waited += 1
	ms._on_load_requested(slot_name)
	waited = 0
	while ms._job.is_running() and waited < 1200:
		await _frames(1)
		waited += 1
	await _frames(2)
	var store := SaveStore.new(ms._saves_dir())
	store.delete(slot_name)
	var meta_store := SaveStore.new(ms._saves_dir().path_join("meta"))
	meta_store.delete(slot_name)
	await _crawl_pass(ms, "post_load_en", RES_1080, npc_id, 1, text_hits, layout_1080_hits, visited)

	var min_visited: int = 150 if sh.y == 1 else int(ceili(150.0 / float(sh.y)))
	assert_true(visited.size() >= min_visited, "crawled >= %d screen/tab/resolution contexts (shard %d/%d, got %d)" % [min_visited, sh.x, sh.y, visited.size()])
	assert_true(text_hits.is_empty(), "zero raw keys/emoji/TODO/builtin tooltips found (%d hits):\n%s" % [text_hits.size(), "\n".join(text_hits.slice(0, 20))])
	assert_true(layout_1080_hits.is_empty(), "zero 1920x1080 viewport/scroll overflows found (%d hits):\n%s" % [layout_1080_hits.size(), "\n".join(layout_1080_hits.slice(0, 20))])

	# Clean teardown & 0 orphan nodes verification
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	ms._fight.close_screen()
	ms._reap_shutdown_jobs(true)
	if ms.session != null:
		ms.session.shutdown()
	await _frames(1)
	ms.queue_free()
	await _frames(4)
	get_tree().root.size = orig_win_size

	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0,
		"zero orphan nodes leaked after full crawl teardown (before=%d, after=%d)" % [orphans_before, orphans_after])
