extends DaoTestSuite
## Multi-turn UI soak integration test across 8 consecutive seasons (2 full years: Xuân, Hạ, Thu, Đông × 2).
##
## Drives a real seeded GameSession with TurnController, FocusComparison, CentreWindow, MapView, PlacesPanel,
## WindowHost (CharacterWindow, ProvinceWindow, InventoryWindow, SectWindow, RelationshipsWindow, WikiWindow), and
## FullScreenHost (DaoDoScreen, AbodeScreen) across both 1080p full and 720p compact modes.
##
## Deterministic, headless, zero external I/O, clean teardown with 0 orphan nodes.

const SOAK_SEED := 7331
const SEASON_TURNS := 8
const FULL_SIZE := Vector2(1920, 1080)
const COMPACT_SIZE := Vector2(1280, 720)

const FORBIDDEN_LITERALS := [
	["raw warning emoji (U+26A0)", "⚠"],
	["raw lock emoji (U+1F512)", "🔒"],
	["raw CLI hint ('tree start)", "'tree start"],
	["raw ASCII route placeholder ( · ... · )", " · ... · "],
	["raw Unicode route placeholder ( · … · )", " · … · "],
]

## Matches raw element engine keys such as "el:kim", "el:hoa", "el:moc" without false-matching English words like "level:".
static var _raw_el_re: RegEx = null

const WIKI_KEYS := [
	"",
	"linh_thach",
	"trait:quick_minded",
	"formation:tam_tai",
]

const CHAR_TABS := ["overview", "combat", "equipment", "fate"]
const PROV_SECTIONS := ["overview", "places", "economy", "works", "modifiers"]

static var _cached_paper_built: Dictionary = {}
static var _cached_wood_built: Dictionary = {}
static var _cached_map_snap: Dictionary = {}


static func _ensure_map_snap(gd: GameData) -> Dictionary:
	if not _cached_map_snap.is_empty():
		return _cached_map_snap
	var grid := ContinentGrid.from_continent(gd)
	var hud_cfg: Dictionary = gd.file("ui_hud")
	var proto := MapView.new()
	proto.size = FULL_SIZE
	proto.setup(grid, _headless_map_cfg(gd), float(hud_cfg.get("bubbles", {}).get("region_zoom", 4.0)))
	_cached_map_snap = {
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
		"prov_lines": proto._prov_lines,
		"prov_region": proto._prov_region,
		"prov_names": proto._prov_names,
		"prov_name_by_id": proto._prov_name_by_id,
		"prov_kind_by_id": proto._prov_kind_by_id,
		"prov_at": proto._prov_at,
		"prov_ids": proto._prov_ids,
		"prov_bounds": proto._prov_bounds,
		"backdrop_far": proto._backdrop_far,
		"backdrop_near": proto._backdrop_near,
	}
	proto.free()
	return _cached_map_snap


static func _hydrate_map_view(map_view: MapView, snap: Dictionary) -> void:
	map_view._place_radius = float(snap["place_radius"])
	map_view._region_factor = float(snap["region_factor"])
	map_view._zcfg = snap["zcfg"] as Dictionary
	map_view._rank_scale = snap["rank_scale"] as Array
	map_view._rank_alpha = snap["rank_alpha"] as Array
	map_view._grid = snap["grid"] as ContinentGrid
	map_view._grid_size = snap["grid_size"] as Vector2i
	map_view._center = Vector2(map_view._grid_size) * 0.5
	map_view._regn = snap["regn"] as PackedInt32Array
	map_view._texture = snap["texture"] as ImageTexture
	map_view._place_art_on_map = bool(snap["place_art_on_map"])
	map_view._symbols = (snap["symbols"] as Dictionary).duplicate()
	map_view._symbol_px = (snap["symbol_px"] as Dictionary).duplicate()
	map_view._symbol_grow = float(snap["symbol_grow"])
	map_view._places_dir = str(snap["places_dir"])
	map_view._prov_lines = snap["prov_lines"] as Array
	map_view._prov_region = snap["prov_region"] as Dictionary
	map_view._prov_names = snap["prov_names"] as Array
	map_view._prov_name_by_id = snap["prov_name_by_id"] as Dictionary
	map_view._prov_kind_by_id = snap["prov_kind_by_id"] as Dictionary
	map_view._prov_at = snap["prov_at"] as Dictionary
	map_view._provinces_data_ver = 1
	map_view._prov_ids = snap["prov_ids"] as PackedByteArray
	map_view._prov_bounds = snap["prov_bounds"] as Dictionary
	map_view._backdrop_far = snap["backdrop_far"] as Color
	map_view._backdrop_near = snap["backdrop_near"] as Color
	map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	map_view._px = 0.0
	map_view._places_ver = 1
	map_view._bubbles_ver = 1
	map_view._gp_ver = 1
	map_view._relayout()


func _new_session(seed_value: int = SOAK_SEED) -> GameSession:
	var s: GameSession = track_session(TestFixtures.cached_small_session(
		seed_value,
		{"mode": "roll", "name": "Hàn Lập", "gender": "male", "origin": "tan_tu"}
	))
	s.pending_event = {}
	return s


static func _headless_map_cfg(gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
		cfg[k] = ""
	cfg["terrain_shader"] = {}
	cfg["alive"] = {}
	return cfg


static func _build_places_rows(session: GameSession, gd: GameData) -> Dictionary:
	var here_id: String = str(GameQuery.player(session).get("location_id", ""))
	var here: Dictionary = GameQuery.here(session)
	var bcfg: Dictionary = gd.file("ui_hud").get("bubbles", {})
	var met_here: int = GameQuery.people_at(session, here_id).size()
	var rows: Array = []
	var here_actions: Array = []
	for p in GameQuery.known_places(session):
		var is_here: bool = str(p.id) == here_id
		var can_work: bool = Advisor.can_work_here(session) if is_here else bool(p.get("bounties", false))
		var kinds: Dictionary = BubbleModel.kinds_for(p, is_here, met_here, can_work, Array(bcfg.get("explore_kinds", [])))
		var acts: Array = []
		for k in BubbleModel.KINDS:
			if kinds.has(k):
				acts.append(k)
		if is_here:
			here_actions = acts.filter(func(k): return BubbleModel.is_free_here(k))
		var fee: Dictionary = session.teleport_fee(str(p.id))
		rows.append({
			"id": str(p.id),
			"name": str(p.name),
			"region": str(p.region_name),
			"kind": str(p.get("kind", "")),
			"danger": int(p.get("danger", 0)),
			"match": float(p.land_match),
			"holder": str(p.holder_name),
			"people": met_here if is_here else -1,
			"actions": acts,
			"here": is_here,
			"seasons": 0.0 if is_here else -1.0,
			"seasons_known": is_here,
			"fee": int(fee.get("fee", -1)) if not fee.is_empty() else -1,
		})
	var clues: Array = session.clue_lines() if GameQuery.has_clues(session) else []
	return {
		"here_name": str(here.get("name", "")),
		"here_actions": here_actions,
		"rows": rows,
		"clues": clues,
	}


static func _build_focus_options(session: GameSession) -> Array:
	var opts: Array = [
		{"id": TurnController.FOCUS_CULTIVATE, "label": "Cultivate", "note": "one season here", "enabled": true},
		{"id": TurnController.FOCUS_EXPLORE, "label": "Explore", "note": "search this place for a season", "enabled": true},
		{
			"id": TurnController.FOCUS_MISSION,
			"label": "Mission",
			"note": "a mission or bounty here",
			"enabled": Advisor.can_work_here(session),
			"reason": "No work here: go to your sect's headquarters or a town or city with bounties.",
		},
	]
	var here_id: String = str(GameQuery.player(session).get("location_id", ""))
	for p in GameQuery.known_places(session):
		if str(p.id) != here_id:
			opts.append({
				"id": TurnController.FOCUS_TRAVEL + ":" + str(p.id),
				"label": "Travel to " + str(p.name),
				"note": str(p.get("region_name", "")),
				"enabled": true,
			})
			break
	return opts


static func _collect_strings_from_tip(tip: Variant, out: Array) -> void:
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
			_collect_strings_from_tip(item, out)


static func _el_regex() -> RegEx:
	if _raw_el_re == null:
		_raw_el_re = RegEx.new()
		_raw_el_re.compile("(?<![A-Za-z0-9_])el:")
	return _raw_el_re


static func _check_text_forbidden(txt: String, context: String, where: String, hits: Array) -> void:
	for rule in FORBIDDEN_LITERALS:
		var label: String = str(rule[0])
		var needle: String = str(rule[1])
		if txt.contains(needle):
			hits.append("%s | %s matched %s in %s" % [context, where, label, JSON.stringify(txt.substr(0, 140))])
	if _el_regex().search(txt) != null:
		hits.append("%s | %s matched raw element key (el:) in %s" % [context, where, JSON.stringify(txt.substr(0, 140))])


static func _scan_subtree_for_forbidden(root: Node, context: String, hits: Array) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == null or not is_instance_valid(n):
			continue
		var texts: Array = []
		if n is Label:
			var t: String = (n as Label).text
			if t != "":
				texts.append(["Label(%s)" % n.name, t])
		elif n is RichTextLabel:
			var rt: String = (n as RichTextLabel).get_parsed_text()
			if rt != "":
				texts.append(["RichTextLabel(%s)" % n.name, rt])
		elif n is Button:
			var bt: String = (n as Button).text
			if bt != "":
				texts.append(["Button(%s)" % n.name, bt])
		elif n is LinkButton:
			var lt: String = (n as LinkButton).text
			if lt != "":
				texts.append(["LinkButton(%s)" % n.name, lt])
		elif n is LineEdit:
			var ph: String = (n as LineEdit).placeholder_text
			if ph != "":
				texts.append(["LineEdit.placeholder(%s)" % n.name, ph])
			var le: String = (n as LineEdit).text
			if le != "":
				texts.append(["LineEdit.text(%s)" % n.name, le])
		if n is Control and n.has_meta(TooltipLayer.META):
			var tip_strings: Array = []
			_collect_strings_from_tip(n.get_meta(TooltipLayer.META), tip_strings)
			for ts in tip_strings:
				texts.append(["Tooltip(%s)" % n.name, ts])
		for pair in texts:
			_check_text_forbidden(str(pair[1]), context, str(pair[0]), hits)
		for child in n.get_children():
			stack.append(child)


func _build_soak_rig(gd: GameData, session: GameSession) -> Dictionary:
	var hud_cfg: Dictionary = gd.file("ui_hud")
	var wcfg: Dictionary = gd.file("ui_windows")
	var tcfg: Dictionary = hud_cfg.get("theme", {})
	if _cached_paper_built.is_empty():
		_cached_paper_built = RosewoodTheme.build(tcfg, {}, "paper")
	if _cached_wood_built.is_empty():
		_cached_wood_built = RosewoodTheme.build(tcfg, {}, "wood")
	var paper_built: Dictionary = _cached_paper_built
	var wood_built: Dictionary = _cached_wood_built
	assert_eq(paper_built.errors.size(), 0, "paper RosewoodTheme loads cleanly: %s" % str(paper_built.errors))
	assert_eq(wood_built.errors.size(), 0, "wood RosewoodTheme loads cleanly: %s" % str(wood_built.errors))
	LinkStyle.configure(hud_cfg.get("link_styles", {}))

	var root := Control.new()
	root.name = "SoakRoot"
	root.size = FULL_SIZE
	root.theme = wood_built.theme
	add_child(root)

	var map_view := MapView.new()
	map_view.name = "MapView"
	map_view.size = FULL_SIZE
	root.add_child(map_view)
	var snap: Dictionary = _ensure_map_snap(gd)
	var grid: ContinentGrid = snap["grid"] as ContinentGrid
	assert_true(grid.errors.is_empty(), "ContinentGrid loads cleanly: %s" % str(grid.errors))
	_hydrate_map_view(map_view, snap)
	map_view.set_accessibility(true, false)

	var win_host := WindowHost.new()
	win_host.name = "WindowHost"
	win_host.theme = paper_built.theme
	win_host.theme_type_variation = &"WindowPanel"
	win_host.history_max = int(wcfg.get("history_max", 20))
	win_host.widths = wcfg.get("widths", {})
	win_host.default_share = float(wcfg.get("panel_share", 0.33))
	win_host.size = Vector2(640, 900)
	root.add_child(win_host)

	var char_win := CharacterWindow.new()
	char_win.style = wcfg.get("illustrated", {})
	char_win.lifespan_warn_share = float(hud_cfg.get("lifespan_warn_share", 0.1))
	var prov_win := ProvinceWindow.new()
	var inv_win := InventoryWindow.new()
	inv_win.cfg = wcfg
	var sect_win := SectWindow.new()
	sect_win.style = wcfg.get("illustrated", {})
	var rel_win := RelationshipsWindow.new()
	rel_win.cfg = wcfg
	var wiki_win := WikiWindow.new()

	for w in [char_win, prov_win, inv_win, sect_win, rel_win, wiki_win]:
		win_host.register(w)

	var places_panel := PlacesPanel.new()
	places_panel.name = "PlacesPanel"
	places_panel.theme = paper_built.theme
	places_panel.theme_type_variation = &"WindowPanel"
	places_panel.size = Vector2(480, 720)
	root.add_child(places_panel)

	var full_host := FullScreenHost.new()
	full_host.name = "FullScreenHost"
	full_host.theme = paper_built.theme
	full_host.size = FULL_SIZE
	root.add_child(full_host)

	var abode_screen := AbodeScreen.new()
	var dao_do_screen := DaoDoScreen.new()
	dao_do_screen.cfg = wcfg.get("dao_do", {})
	dao_do_screen.tree = TestFixtures.tree()
	dao_do_screen.node_reader = func(id: int, pending: Array) -> Dictionary:
		return GameQuery.dao_do_node(session, id, pending)
	full_host.register(abode_screen)
	full_host.register(dao_do_screen)

	var focus_cmp := FocusComparison.new()
	focus_cmp.name = "FocusComparison"
	focus_cmp.theme = paper_built.theme
	root.add_child(focus_cmp)

	var centre_win := CentreWindow.new()
	centre_win.name = "CentreWindow"
	centre_win.theme = paper_built.theme
	centre_win.theme_type_variation = &"WindowPanel"
	root.add_child(centre_win)

	var state := {"locked_override": false}
	var reader := func(kind: String, subject: String) -> Dictionary:
		match kind:
			"character":
				return GameQuery.character(session, subject)
			"provinces":
				var pid: int = int(subject) if subject != "" else 1
				return GameQuery.province(session, pid)
			"inventory":
				return GameQuery.inventory(session)
			"sect":
				return GameQuery.sect(session, subject)
			"relationships":
				return GameQuery.relationships(session)
			"wiki":
				var wv: Dictionary = WikiData.view(gd, subject)
				if subject != "":
					wv["nav"] = WikiData.categories(gd)
				return wv
			"abode":
				return GameQuery.abode(session)
			"dao_do":
				return GameQuery.dao_do(session)
		return {}

	var is_locked := func() -> bool:
		return bool(state.locked_override) or session.has_pending_event()

	win_host.reader = reader
	win_host.is_locked = is_locked
	full_host.reader = reader
	full_host.is_locked = is_locked

	return {
		"root": root,
		"map_view": map_view,
		"win_host": win_host,
		"full_host": full_host,
		"places_panel": places_panel,
		"focus_cmp": focus_cmp,
		"centre_win": centre_win,
		"char_win": char_win,
		"prov_win": prov_win,
		"inv_win": inv_win,
		"sect_win": sect_win,
		"rel_win": rel_win,
		"wiki_win": wiki_win,
		"abode_screen": abode_screen,
		"dao_do_screen": dao_do_screen,
		"region_font": paper_built.fonts.heading,
		"state": state,
	}


func _apply_layout_mode(rig: Dictionary, compact: bool) -> void:
	var vp_size: Vector2 = COMPACT_SIZE if compact else FULL_SIZE
	(rig.root as Control).size = vp_size
	(rig.map_view as MapView).size = vp_size
	(rig.win_host as WindowHost).size = Vector2(440, 560) if compact else Vector2(680, 900)
	(rig.places_panel as PlacesPanel).size = Vector2(390, 520) if compact else Vector2(480, 760)
	(rig.full_host as FullScreenHost).size = vp_size
	for k in ["char_win", "prov_win", "inv_win", "sect_win", "rel_win", "wiki_win", "abode_screen", "dao_do_screen"]:
		(rig[k] as GameWindow).compact = compact
	(rig.abode_screen as AbodeScreen).layout_h = vp_size.y
	(rig.places_panel as PlacesPanel).compact = compact


func _refresh_map_view(rig: Dictionary, session: GameSession, season_num: int, turn_idx: int) -> int:
	var map_view: MapView = rig.map_view
	map_view.set_regions(GameQuery.regions(session), rig.region_font)
	var known: Array = GameQuery.known_places(session)
	var places: Array = []
	for p in known:
		places.append({
			"id": str(p.id),
			"name": str(p.name),
			"tile": Vector2i(int(p.tile[0]), int(p.tile[1])),
			"kind": str(p.get("kind", "")),
			"rec": p,
		})
	var here: Dictionary = GameQuery.here(session)
	var here_id: String = str(GameQuery.player(session).get("location_id", ""))
	var tile := Vector2i(int(here.tile[0]), int(here.tile[1])) if here.has("tile") else Vector2i(-1, -1)
	map_view.set_state(places, tile, here_id, "")
	map_view.set_season(season_num)
	var bubbles: Array = []
	if tile.x >= 0:
		bubbles.append({
			"kind": "player",
			"place_id": here_id,
			"tile": tile,
			"tooltip": "%s — %s" % [str(GameQuery.player(session).get("name", "")), str(here.get("name", ""))],
		})
	map_view.set_bubbles(bubbles)
	if turn_idx % 2 == 0:
		map_view.zoom_fit()
		map_view.set_province_colours({})
	else:
		if tile.x >= 0:
			map_view.set_region_zoom(true, Vector2(tile.x + 0.5, tile.y + 0.5))
		var provs: Array = GameQuery.provinces(session)
		var colours: Dictionary = {}
		for pr in provs.slice(0, mini(12, provs.size())):
			colours[int(pr.id)] = Color(0.55, 0.36, 0.2, 0.7)
		map_view.set_province_colours(colours)
	var pid: int = 0
	if tile.x >= 0:
		pid = map_view.province_at(map_view.tile_to_local(tile))
	if pid <= 0:
		var all_provs: Array = GameQuery.provinces(session)
		assert_false(all_provs.is_empty(), "world has provinces")
		pid = int(all_provs[turn_idx % all_provs.size()].id)
	return pid


func _refresh_all_views_for_mode(
	rig: Dictionary,
	gd: GameData,
	session: GameSession,
	turn_idx: int,
	season_num: int,
	compact: bool,
	hits: Array
) -> void:
	var mode_tag: String = "T%d/S%d/%s" % [turn_idx + 1, season_num, "720p-compact" if compact else "1080p-full"]
	_apply_layout_mode(rig, compact)

	var pid: int = _refresh_map_view(rig, session, season_num, turn_idx)
	_scan_subtree_for_forbidden(rig.map_view, mode_tag + "/MapView", hits)

	var win_host: WindowHost = rig.win_host
	var full_host: FullScreenHost = rig.full_host
	var places_panel: PlacesPanel = rig.places_panel

	# 1. CharacterWindow (with scroll reset check and tab rotation)
	var char_win: CharacterWindow = rig.char_win
	char_win.scroll.scroll_vertical = 120
	var target_char_tab: String = str(CHAR_TABS[turn_idx % CHAR_TABS.size()])
	assert_true(win_host.open("character", "", ""), "%s: open CharacterWindow" % mode_tag)
	assert_eq(char_win.scroll.scroll_vertical, 0, "%s: CharacterWindow scroll resets to 0 on open" % mode_tag)
	char_win.open_tab(target_char_tab)
	assert_eq(char_win.scroll.scroll_vertical, 0, "%s: CharacterWindow scroll resets to 0 on tab switch (%s)" % [mode_tag, target_char_tab])
	_scan_subtree_for_forbidden(char_win, mode_tag + "/CharacterWindow", hits)

	# 2. ProvinceWindow (with scroll reset check and section check)
	var prov_win: ProvinceWindow = rig.prov_win
	prov_win.scroll.scroll_vertical = 120
	assert_true(win_host.open("provinces", str(pid), ""), "%s: open ProvinceWindow(%d)" % [mode_tag, pid])
	assert_eq(prov_win.scroll.scroll_vertical, 0, "%s: ProvinceWindow scroll resets to 0 on open" % mode_tag)
	assert_eq(prov_win.section_keys(), PROV_SECTIONS, "%s: ProvinceWindow builds all 5 sections" % mode_tag)
	_scan_subtree_for_forbidden(prov_win, mode_tag + "/ProvinceWindow", hits)

	# 3. InventoryWindow (with scroll reset check)
	var inv_win: InventoryWindow = rig.inv_win
	inv_win.scroll.scroll_vertical = 120
	assert_true(win_host.open("inventory", "", ""), "%s: open InventoryWindow" % mode_tag)
	assert_eq(inv_win.scroll.scroll_vertical, 0, "%s: InventoryWindow scroll resets to 0 on open" % mode_tag)
	_scan_subtree_for_forbidden(inv_win, mode_tag + "/InventoryWindow", hits)

	# 4. SectWindow (alternate loose view and an outsider Great Sect detail view)
	var sect_win: SectWindow = rig.sect_win
	var sect_subject: String = ""
	if turn_idx % 2 == 1:
		var greats: Array = []
		for raw_s in session.db.all("sects"):
			if raw_s is Dictionary and str((raw_s as Dictionary).get("kind", "")) == "great":
				greats.append(raw_s)
		if not greats.is_empty():
			sect_subject = str((greats[(turn_idx / 2) % greats.size()] as Dictionary).get("id", ""))
	sect_win.scroll.scroll_vertical = 120
	assert_true(win_host.open("sect", sect_subject, ""), "%s: open SectWindow(%s)" % [mode_tag, sect_subject])
	assert_eq(sect_win.scroll.scroll_vertical, 0, "%s: SectWindow scroll resets to 0 on open" % mode_tag)
	_scan_subtree_for_forbidden(sect_win, mode_tag + "/SectWindow", hits)

	# 5. RelationshipsWindow (with scroll reset check)
	var rel_win: RelationshipsWindow = rig.rel_win
	rel_win.scroll.scroll_vertical = 120
	assert_true(win_host.open("relationships", "", ""), "%s: open RelationshipsWindow" % mode_tag)
	assert_eq(rel_win.scroll.scroll_vertical, 0, "%s: RelationshipsWindow scroll resets to 0 on open" % mode_tag)
	_scan_subtree_for_forbidden(rel_win, mode_tag + "/RelationshipsWindow", hits)

	# 6. WikiWindow (rotate index and real entries, with scroll reset check)
	var wiki_win: WikiWindow = rig.wiki_win
	var wkey: String = str(WIKI_KEYS[turn_idx % WIKI_KEYS.size()])
	wiki_win.scroll.scroll_vertical = 120
	assert_true(win_host.open("wiki", wkey, ""), "%s: open WikiWindow(%s)" % [mode_tag, wkey])
	assert_eq(wiki_win.scroll.scroll_vertical, 0, "%s: WikiWindow scroll resets to 0 on open" % mode_tag)
	_scan_subtree_for_forbidden(wiki_win, mode_tag + "/WikiWindow", hits)

	win_host.close_panel()

	# 7. PlacesPanel (real known places + route fill + scroll reset check on open and filter change)
	var pdata: Dictionary = _build_places_rows(session, gd)
	var p_scroll: ScrollContainer = places_panel.find_child("PlaceScroll", true, false) as ScrollContainer
	if p_scroll != null:
		p_scroll.scroll_vertical = 240
	places_panel.open_panel(
		str(pdata.here_name),
		Array(pdata.here_actions),
		bool(rig.state.locked_override) or session.has_pending_event(),
		Array(pdata.rows),
		Array(pdata.clues),
		null
	)
	for pending_id in places_panel.pending_ids().slice(0, 2):
		places_panel.set_seasons(str(pending_id), GameQuery.route_seasons(session, str(pending_id)))
	assert_true(p_scroll != null, "%s: PlacesPanel has PlaceScroll" % mode_tag)
	assert_eq(p_scroll.scroll_vertical, 0, "%s: PlacesPanel opens at scroll_vertical == 0" % mode_tag)
	_scan_subtree_for_forbidden(places_panel, mode_tag + "/PlacesPanel", hits)
	var check_filter_reset: bool = not places_panel.visible_place_ids().is_empty()
	if check_filter_reset:
		p_scroll.scroll_vertical = 180
		places_panel.set_filter("towns" if turn_idx % 2 == 0 else "all")

	# 8. DaoDoScreen (full screen + real frontier hover card)
	var dao_do_screen: DaoDoScreen = rig.dao_do_screen
	assert_true(full_host.open("dao_do"), "%s: open DaoDoScreen" % mode_tag)
	var dv: Dictionary = dao_do_screen.view
	var frontier: Array = Array(dv.get("frontier", []))
	if not frontier.is_empty():
		var hov_id: int = int(frontier[turn_idx % frontier.size()])
		dao_do_screen.call("_show_card", hov_id, Vector2(240, 200))
	_scan_subtree_for_forbidden(dao_do_screen, mode_tag + "/DaoDoScreen", hits)

	# 9. AbodeScreen (full screen + scroll reset check)
	var abode_screen: AbodeScreen = rig.abode_screen
	abode_screen.scroll.scroll_vertical = 140
	assert_true(full_host.open("abode"), "%s: open AbodeScreen" % mode_tag)
	assert_eq(abode_screen.scroll.scroll_vertical, 0, "%s: AbodeScreen scroll resets to 0 on open" % mode_tag)
	_scan_subtree_for_forbidden(abode_screen, mode_tag + "/AbodeScreen", hits)

	# Flush deferred scroll/layout resets once per turn across all panels instead of per-panel awaits.
	await get_tree().process_frame
	if check_filter_reset:
		assert_eq(p_scroll.scroll_vertical, 0, "%s: PlacesPanel filter change resets scroll_vertical to 0" % mode_tag)
	places_panel.close_panel()
	full_host.close_screen()


func _resolve_pending_event(rig: Dictionary, session: GameSession, turn_idx: int, hits: Array) -> void:
	if not session.has_pending_event():
		return
	var ev: Dictionary = GameQuery.pending_event(session)
	var choices: Array = Array(ev.get("choices", []))
	var odds: Array = []
	var pick: int = -1
	for i in choices.size():
		var o: Dictionary = Advisor.choice_odds(session, i)
		odds.append(o)
		if pick < 0 and bool(o.get("ok", false)):
			pick = i
	if pick < 0:
		pick = 0
	var centre: CentreWindow = rig.centre_win
	centre.show_event(ev, odds)
	centre.fit_height(1080.0)
	_scan_subtree_for_forbidden(centre, "T%d/CentreWindow/Event" % (turn_idx + 1), hits)
	centre.hide_window()
	var res: Dictionary = session.run(session.choose.bind(pick))
	assert_true(bool(res.get("ok", false)), "T%d: pending event resolved cleanly: %s" % [turn_idx + 1, str(res.get("lines", []))])
	centre.show_summary("Outcome", Array(res.get("lines", [])))
	_scan_subtree_for_forbidden(centre, "T%d/CentreWindow/Outcome" % (turn_idx + 1), hits)
	centre.hide_window()


func test_forbidden_scanner_catches_all_required_patterns_without_false_positives() -> void:
	var probe_hits: Array = []
	for bad in ["⚠ Unslotted", "🔒 Locked", "Land: el:kim", "Run 'tree start", "Town · ... · Held", "Town · … · Held"]:
		_check_text_forbidden(bad, "probe", "Label", probe_hits)
	assert_eq(probe_hits.size(), 6, "scanner flags all 6 forbidden emoji/key patterns: %s" % str(probe_hits))
	var clean_hits: Array = []
	for ok in ["One level: complete as taught.", "Level 1 of 3 · next level: opens node 3", "Metal Land (Kim)"]:
		_check_text_forbidden(ok, "clean", "Label", clean_hits)
	assert_true(clean_hits.is_empty(), "scanner does not false-positive on normal prose: %s" % str(clean_hits))


func test_eight_season_two_year_ui_soak_full_and_compact_modes() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var gd: GameData = TestFixtures.small_game_data()
	var session: GameSession = _new_session(SOAK_SEED)
	var turn := TurnController.new(session)
	var rig: Dictionary = _build_soak_rig(gd, session)
	var hits: Array = []

	var start_clock: Dictionary = GameQuery.clock(session)
	var start_year: int = int(start_clock.year)
	var start_index: int = int(start_clock.index)
	assert_eq(int(start_clock.season), 0, "new game starts in season 0 (Xuân)")

	var seen_seasons: Array = []
	var seen_season_names: Array = []
	var resolved_events: int = 0
	var focus_cmp: FocusComparison = rig.focus_cmp
	var centre: CentreWindow = rig.centre_win

	for turn_idx in SEASON_TURNS:
		var clk: Dictionary = GameQuery.clock(session)
		var season_num: int = int(clk.season)
		seen_seasons.append(season_num)
		seen_season_names.append(str(clk.season_name))

		# Exercise FocusComparison modal in both 1080p full and 720p compact modes, verifying scroll reset & focus choice.
		var want_focus: String = TurnController.FOCUS_CULTIVATE if turn_idx % 2 == 0 else TurnController.FOCUS_EXPLORE
		var opts: Array = _build_focus_options(session)
		var picked_box: Array = [""]
		var on_confirmed := func(oid: String): picked_box[0] = oid
		focus_cmp.confirmed.connect(on_confirmed, CONNECT_ONE_SHOT)
		var opt_scroll: ScrollContainer = focus_cmp.find_child("OptionsScroll", true, false) as ScrollContainer
		if opt_scroll != null:
			opt_scroll.scroll_vertical = 90
		focus_cmp.open(opts, want_focus)
		focus_cmp.fit_height(720.0 if turn_idx % 2 == 1 else 1080.0)
		assert_eq(opt_scroll.scroll_vertical, 0, "T%d: FocusComparison scroll resets to 0 on open" % (turn_idx + 1))
		_scan_subtree_for_forbidden(focus_cmp, "T%d/FocusComparison" % (turn_idx + 1), hits)
		focus_cmp.confirm()
		assert_eq(str(picked_box[0]), want_focus, "T%d: FocusComparison confirmed %s" % [turn_idx + 1, want_focus])
		if want_focus == TurnController.FOCUS_EXPLORE:
			turn.choose_explore()
		else:
			turn.choose_cultivate()
		assert_true(bool(turn.gate().ok), "T%d: TurnController gate open before end_turn: %s" % [turn_idx + 1, str(turn.gate())])

		# Refresh and verify all 10 UI windows/views before advancing the season, alternating
		# 1080p full and 720p compact across the two years so every season (Xuân/Hạ/Thu/Đông)
		# is verified in BOTH 1920x1080 and 1280x720 without duplicating full 10-window rebuilds.
		var compact_pass: bool = (turn_idx % 2 == 1) if turn_idx < 4 else (turn_idx % 2 == 0)
		await _refresh_all_views_for_mode(rig, gd, session, turn_idx, season_num, compact_pass, hits)

		# Advance one season through TurnController.end_turn() (cultivate or explore).
		var before_idx: int = session.season_index()
		var res: Dictionary = turn.end_turn()
		if not bool(res.get("ok", false)) and session.season_index() == before_idx:
			# E.g. if an event moved the player to a sealed realm where explore() refuses, fall back to cultivate(1).
			turn.choose_cultivate()
			res = turn.end_turn()
		assert_true(bool(res.get("ok", false)), "T%d: turn resolved cleanly: %s" % [turn_idx + 1, str(res.get("lines", []))])
		assert_eq(session.season_index(), before_idx + 1, "T%d: season advanced by exactly 1" % (turn_idx + 1))
		turn.after_turn(res, str(GameQuery.player(session).get("location_id", "")))

		# Show season summary in CentreWindow and verify zero forbidden tokens.
		centre.show_summary("The season ends", Array(res.get("lines", [])))
		centre.fit_height(720.0 if turn_idx % 2 == 1 else 1080.0)
		_scan_subtree_for_forbidden(centre, "T%d/CentreWindow/Summary" % (turn_idx + 1), hits)
		centre.hide_window()

		# If the turn triggered a pending event (including chained post-fight hooks), resolve cleanly so the next season can run.
		var ev_guard: int = 0
		while session.has_pending_event() and ev_guard < 4:
			ev_guard += 1
			resolved_events += 1
			_resolve_pending_event(rig, session, turn_idx, hits)
		assert_false(session.life_over, "T%d: player remains alive during 2-year soak" % (turn_idx + 1))

	# Verify exact 2-year (8-season) progression: Xuân, Hạ, Thu, Đông × 2.
	assert_eq(seen_seasons, [0, 1, 2, 3, 0, 1, 2, 3], "visited 2 full years of seasons (Xuân, Hạ, Thu, Đông × 2)")
	var end_clock: Dictionary = GameQuery.clock(session)
	assert_eq(int(end_clock.index), start_index + SEASON_TURNS, "season index advanced by 8")
	assert_eq(int(end_clock.year), start_year + 2, "year advanced by 2 full years")
	assert_eq(int(end_clock.season), 0, "returned to Xuân after 2 full years")
	assert_true(hits.is_empty(), "forbidden emoji or raw engine keys found across 8-turn soak (%d hits):\n%s" % [hits.size(), "\n".join(hits.slice(0, 20))])

	# Clean teardown and zero-orphan verification.
	session.shutdown()
	(rig.full_host as FullScreenHost).close_screen()
	(rig.win_host as WindowHost).close_panel()
	(rig.places_panel as PlacesPanel).close_panel()
	await get_tree().process_frame
	await get_tree().process_frame
	(rig.root as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0,
		"zero orphan nodes leaked on free() (before=%d, after=%d, events_resolved=%d, seasons=%s)" % [
			orphans_before, orphans_after, resolved_events, str(seen_season_names)])


func test_locked_event_mode_renders_zero_raw_emoji_and_zero_orphans() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var gd: GameData = TestFixtures.small_game_data()
	var session: GameSession = _new_session(SOAK_SEED)
	var rig: Dictionary = _build_soak_rig(gd, session)
	rig.state["locked_override"] = true
	var hits: Array = []

	await _refresh_all_views_for_mode(rig, gd, session, 0, 0, false, hits)
	await _refresh_all_views_for_mode(rig, gd, session, 1, 1, true, hits)

	assert_true(hits.is_empty(), "locked look-only mode emitted forbidden emoji or raw keys:\n%s" % "\n".join(hits.slice(0, 20)))

	session.shutdown()
	(rig.full_host as FullScreenHost).close_screen()
	(rig.win_host as WindowHost).close_panel()
	(rig.places_panel as PlacesPanel).close_panel()
	await get_tree().process_frame
	await get_tree().process_frame
	(rig.root as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0,
		"locked-mode teardown leaked zero orphan nodes (before=%d, after=%d)" % [orphans_before, orphans_after])
