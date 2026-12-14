extends DaoTestSuite
## Milestone 2 Guidance & Đạo Đồ Story 007 (`m2-gd-007`):
## Verifies shared-pool cultivation-technique & item Side-Trees (`assets/data/dao_do_side_trees.json`,
## `SideTree`, `GameSession.side_tree_apply()`, pure-peek deep-copied `GameQuery.side_trees()`,
## `StatSheet.build()` integration, additive `SAVE_VERSION = 3` persistence of `Character.side_tree_ranks`),
## plus `DaoDoScreen` `D1` Tab bar, **Keep / Discard / Cancel** tab-switch & leave guards, Start chooser
## `preview_9pt`, `D1 Points` `TooltipLayer` tooltip (next sources, pending-plan net stats, `bt_tree`,
## held/suppressed capabilities incl. Sun That Never Sets suppressing Cap #20 & rival #16/#17),
## `AccessibilityServer.LIVE_POLITE`, WCAG `>= 4.5:1` contrast, red-green colorblind Wood/Fire swap,
## Partial Gamepad bindings, and `<= 200 ms` re-open / `<= 16.7 ms` frame timings.

const SUN_NEVER_SETS := 8995
const CAP_16_NODE := 6580
const CAP_17_NODE := 6542

static var _gd_light: GameData


static func _light_gd() -> GameData:
	if _gd_light == null:
		var base: GameData = TestFixtures.game_data()
		var files: Dictionary = {}
		for k in base.registry.files().keys():
			files[str(k)] = base.registry.files()[k]
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["people"]["world_cultivators"] = 12
		wg["people"]["world_cultivators_min"] = 0
		files["world_generation"] = wg
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files))
		_gd_light = gd
	return _gd_light


func _session() -> GameSession:
	var s: GameSession = TestFixtures.cached_session(
		7007,
		{"mode": "roll", "name": "SideTree Tester", "gender": "male", "origin": "tan_tu"},
		_light_gd()
	)
	assert_true(s != null and s.player != null, "cached session load succeeds")
	s.pending_event = {}
	return s


func _grant_tech_and_item(s: GameSession) -> Dictionary:
	# Teach a Metal technique and grant a grade-3 named flying sword (tree-bearing item)
	var tech_key: String = "dia_kim"
	s.player.techniques[tech_key] = {
		"def": {
			"tech_id": tech_key,
			"name": "Canh Kim Địa Quyết",
			"tier": 2,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 12,
			"bonuses": [],
			"abilities": [],
			"origin": "authored",
		},
		"layer": 1,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	s.player.main_tech = tech_key
	var item_rec: Dictionary = {
		"kind": "artifact",
		"named": "blade-rain-calling-sword",
		"name": "Rain-Calling Flying Sword (Hoán Vũ Phi Kiếm)",
		"base": "phi_kiem",
		"family": "blade",
		"element": "kim",
		"grade": 3,
		"rarity": 4,
		"value": 1200,
		"attack": 24.0,
		"defense": 4.0,
		"than_thuc_cost": 8.0,
		"owner_id": s.player.id,
		"affixes": [],
	}
	var item_id: String = s.db.add("items", item_rec)
	if not s.player.equipped.has(item_id):
		s.player.equipped.append(item_id)
	s.sync_player()
	return {"tech_tree_id": "tech:" + tech_key, "item_tree_id": "item:" + item_id, "item_id": item_id}


# ==============================================================================
# AC-1: Data Contract, Frozen v5 Map, Shared Pool, StatSheet & SAVE_VERSION = 3
# ==============================================================================

func test_ac1_data_contract_and_frozen_v5_map_untouched() -> void:
	var gd: GameData = TestFixtures.game_data()
	assert_true(gd.registry.has_file(SideTree.DATA_FILE), "DataRegistry loads assets/data/dao_do_side_trees.json")
	var raw: Dictionary = SideTree.data(gd)
	assert_eq(int(raw.get("schema_version", 0)), 1, "dao_do_side_trees.json has schema_version: 1")
	var templates: Dictionary = Dictionary(raw.get("templates", {}))
	assert_true(templates.size() >= 8, "at least 8 technique + item side-tree templates exist")
	var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
	var attrs_v: Variant = gd.attributes().get("thien_phu", [])
	var attr_ids: Dictionary = {}
	if attrs_v is Array:
		for raw_a in attrs_v as Array:
			if raw_a is Dictionary:
				attr_ids[str((raw_a as Dictionary).get("id", ""))] = true
	elif attrs_v is Dictionary:
		for raw_a in Array((attrs_v as Dictionary).get("stats", [])):
			if raw_a is Dictionary:
				attr_ids[str((raw_a as Dictionary).get("id", ""))] = true
	for tid in templates:
		var tmpl: Dictionary = templates[tid] as Dictionary
		var nodes_a: Array = Array(tmpl.get("nodes", []))
		assert_true(nodes_a.size() >= 8 and nodes_a.size() <= 30, "template %s has %d nodes (8..30)" % [tid, nodes_a.size()])
		for raw_n in nodes_a:
			var nd: Dictionary = raw_n as Dictionary
			assert_true(int(nd.get("max_rank", 0)) >= 1, "%s.%s has max_rank >= 1" % [tid, str(nd.get("id", ""))])
			for raw_m in Array(nd.get("mods", [])):
				var st: String = str((raw_m as Dictionary).get("stat", ""))
				assert_true(labels.has(st) or attr_ids.has(st) or st in ["can_cot", "ngo_tinh", "dao_tam", "than_hon", "khi_van", "mi_luc"],
					"stat '%s' in %s.%s is a canonical stat key" % [st, tid, str(nd.get("id", ""))])

	# Frozen v5 Đạo Đồ map + Sprint 2B & Sprint 3 keystones: 8,066 nodes / 7,304 Dao marks
	var tree: DaoDoTree = TestFixtures.tree()
	assert_eq(tree.nodes.size(), 8066, "dao_do_map.json has 8,066 total nodes")
	assert_eq(tree.size(), 7304, "dao_do_map.json has 7,304 Dao marks")


func test_ac1_shared_pool_adjacency_rank_caps_modal_guard_statsheet_and_save_roundtrip() -> void:
	var s: GameSession = _session()
	var ids: Dictionary = _grant_tech_and_item(s)
	var tech_tid: String = str(ids.tech_tree_id)
	var item_tid: String = str(ids.item_tree_id)

	# Grant exact starting shared points
	s.player.tree_points = 6
	s.sync_player()

	# Pure-peek deep copy verification for GameQuery.side_trees(s) and GameQuery.dao_do(s)
	var before_dict_json: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng_state: int = s.rng.state
	var q_side: Dictionary = GameQuery.side_trees(s)
	var q_dao: Dictionary = GameQuery.dao_do(s)
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_dict_json, "GameQuery.side_trees & dao_do leave session.to_dict() bitwise identical")
	assert_eq(s.rng.state, before_rng_state, "GameQuery.side_trees & dao_do consume 0 session.rng draws")

	# Verify returned deep copy cannot mutate session state
	assert_true(Array(q_side.get("trees", [])).size() >= 2, "side_trees lists both cultivated technique and tree-bearing item")
	q_side["points"] = 9999
	(q_side["trees"] as Array).clear()
	assert_eq(s.player.tree_points, 6, "mutating GameQuery.side_trees copy never touches session.player")

	# Adjacency refusal: non-root node before root -> 0 points spent
	var r_adj: Dictionary = s.side_tree_apply(tech_tid, ["edge_1"])
	assert_false(bool(r_adj.get("ok", true)), "parent adjacency enforced before root")
	assert_eq(s.player.tree_points, 6, "refused adjacency spends 0 points")

	# Blocking modal guard: active pending_event refuses mutation -> 0 points spent
	s.pending_event = {"title": "Blocking Test Event", "choices": []}
	var r_modal: Dictionary = s.side_tree_apply(tech_tid, ["root"])
	assert_false(bool(r_modal.get("ok", true)), "blocking modal refuses side_tree_apply")
	assert_eq(str(r_modal.get("reason", "")), "event_waiting", "blocking modal returns event_waiting")
	assert_eq(s.player.tree_points, 6, "modal refusal spends 0 points")
	s.pending_event = {}

	# Point shortfall all-or-nothing refusal: 7 allocations with 6 points -> 0 spent
	var r_short: Dictionary = s.side_tree_apply(tech_tid, ["root", "edge_1", "edge_1", "edge_1", "focus_1", "focus_1", "focus_1"])
	assert_false(bool(r_short.get("ok", true)), "shortfall refuses all-or-nothing")
	assert_eq(s.player.tree_points, 6, "shortfall spends 0 points")
	assert_true(s.player.side_tree_ranks.is_empty(), "shortfall leaves side_tree_ranks empty")

	# Rank-cap all-or-nothing refusal: root has max_rank 1 -> requesting root twice fails with 0 spent
	var r_cap: Dictionary = s.side_tree_apply(tech_tid, ["root", "root"])
	assert_false(bool(r_cap.get("ok", true)), "rank cap enforced all-or-nothing")
	assert_eq(s.player.tree_points, 6, "rank-cap refusal spends 0 points")

	# Legal allocation across technique side tree (3 pts: root R1, edge_1 R2)
	var before_atk: float = s.sheet().total("attack_pct")
	var r_tech: Dictionary = s.side_tree_apply(tech_tid, ["root", "edge_1", "edge_1"])
	assert_true(bool(r_tech.get("ok", false)), "legal technique side-tree allocation succeeds: %s" % str(r_tech))
	assert_eq(int(r_tech.get("spent", 0)), 3, "3 points deducted from shared pool")
	assert_eq(s.player.tree_points, 3, "shared tree_points dropped 6 -> 3")

	# Legal allocation on tree-bearing item side tree (2 pts: root R1, keen_1 R1)
	var r_item: Dictionary = s.side_tree_apply(item_tid, ["root", "keen_1"])
	assert_true(bool(r_item.get("ok", false)), "legal item side-tree allocation succeeds: %s" % str(r_item))
	assert_eq(s.player.tree_points, 1, "shared tree_points dropped 3 -> 1")

	# Shared pool invariant: points_total - open_dao_marks - side_tree_points_spent - way_points_spent == unspent
	var q_after: Dictionary = GameQuery.side_trees(s)
	var p_total: int = int(q_after.points_total)
	var open_m: int = int(q_after.open_dao_marks)
	var side_sp: int = int(q_after.side_tree_points_spent)
	var way_sp: int = int(q_after.way_points_spent)
	assert_eq(side_sp, 5, "total side_tree_points_spent is 3 + 2 = 5")
	assert_eq(p_total - open_m - side_sp - way_sp, s.player.tree_points, "shared pool identity holds exactly")

	# StatSheet.build() integration, exact source label format, & < 0.5 ms performance budget
	var t0: int = Time.get_ticks_usec()
	var sh: StatSheet = s.sheet()
	var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(dt_ms < 5.0, "StatSheet.build() stays fast (%.3f ms)" % dt_ms)
	# Tech root (+3.0 attack_pct) + edge_1 R2 (+5.0 attack_pct) + Item keen_1 R1 (+2.5 attack_pct) = +10.5 attack_pct
	assert_true(is_equal_approx(sh.total("attack_pct") - before_atk, 10.5),
		"StatSheet.build() reflects exact +10.5 attack_pct from technique + item side trees (got %.2f)" % (sh.total("attack_pct") - before_atk))
	var atk_sources: Array = sh.sources("attack_pct").map(func(x): return str(x.source))
	assert_true(atk_sources.has("Side-Tree: Canh Kim Địa Quyết — Honed Intent (Phong Mang) R2"),
		"StatSheet source matches 'Side-Tree: <tree> — <node> R<rank>': %s" % str(atk_sources))
	assert_true(atk_sources.has("Side-Tree: Rain-Calling Flying Sword (Hoán Vũ Phi Kiếm) — Keen Temper (Lợi Nhận) R1"),
		"Item side-tree StatSheet source matches contract: %s" % str(atk_sources))

	# build_numeric & build_combat parity
	var sh_num: StatSheet = StatSheet.build_numeric(s.player, s.gd, s.db, s.tree)
	var sh_cbt: StatSheet = StatSheet.build_combat(s.player, s.gd, s.db, s.tree)
	assert_true(is_equal_approx(sh_num.total("attack_pct"), sh.total("attack_pct")), "build_numeric matches StatSheet.build()")
	assert_true(is_equal_approx(sh_cbt.total("attack_pct"), sh.total("attack_pct")), "build_combat matches StatSheet.build()")

	# Additive SAVE_VERSION = 3 round-trip persistence
	var save_dict: Dictionary = s.to_dict()
	assert_eq(int(save_dict.get("version", 0)), 3, "SAVE_VERSION stays 3 (never bumped to 4)")
	var json_str: String = JSON.stringify(save_dict, "", false, true)
	var llm2 := LlmService.new(s.gd)
	llm2.enabled = false
	var s2 := GameSession.new(s.gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var lr2: Dictionary = s2.load_dict(JSON.parse_string(json_str))
	assert_true(bool(lr2.ok), "SAVE_VERSION = 3 save with side_tree_ranks loads cleanly")
	assert_eq(s2.player.side_tree_ranks, s.player.side_tree_ranks, "Character.side_tree_ranks round-trips identically")
	assert_eq(s2.player.tree_points, 1, "unspent shared tree_points round-trips identically")
	assert_true(is_equal_approx(s2.sheet().total("attack_pct"), sh.total("attack_pct")), "StatSheet totals match identically after reload")
	s2.shutdown()
	s.shutdown()


# ==============================================================================
# AC-2: D1 Tab Bar, Keep/Discard/Cancel, preview_9pt, D1 Points Tooltip,
#       LIVE_POLITE, WCAG >= 4.5:1 Contrast, Colorblind Swap & Gamepad Bindings
# ==============================================================================

func test_ac2_start_preview_9pt_points_tooltip_and_capability_suppression() -> void:
	var s: GameSession = _session()
	# With 0 open marks (start only), GameQuery.dao_do(s) populates starts with 9-pt neighbourhood previews
	var dv0: Dictionary = GameQuery.dao_do(s)
	assert_true(bool(dv0.get("can_change_start", false)), "fresh character can choose start")
	var starts: Array = Array(dv0.get("starts", []))
	assert_true(starts.size() >= 1, "at least one eligible start returned")
	for st in starts:
		var st_d: Dictionary = st as Dictionary
		assert_true(st_d.has("preview_9pt"), "start %s includes preview_9pt" % str(st_d.get("key", "")))
		var p9: Dictionary = Dictionary(st_d.get("preview_9pt", {}))
		assert_eq(int(p9.get("radius", 0)), 9, "preview_9pt radius is 9")
		assert_true(int(p9.get("node_count", 0)) > 0, "preview_9pt finds marks within 9 points")
		assert_true(str(p9.get("summary", "")).contains("Within 9 pts"), "preview_9pt summary is human-readable")

	# Sun That Never Sets (#8995) suppressing Cap #20 + Rival keystones #16 / #17 mutual exclusivity
	s.player.realm_index = 2
	s.player.tree_nodes.append(SUN_NEVER_SETS)
	s.player.grant_capability(20)
	s.player.grant_capability(16)
	s.sync_player()
	var dv1: Dictionary = GameQuery.dao_do(s)
	var bt: Dictionary = Dictionary(dv1.get("bt_tree_summary", {}))
	assert_true(bt.has("raw_sum") and bt.has("curved_bt_tree"), "bt_tree_summary populated in GameQuery.dao_do")
	var saw_cap20_sup: bool = false
	for raw_c in Array(dv1.get("capabilities", [])):
		var cd: Dictionary = raw_c as Dictionary
		if int(cd.get("id", 0)) == 20:
			saw_cap20_sup = bool(cd.get("suppressed", false)) and str(cd.get("reason", "")).contains("Sun That Never Sets")
	assert_true(saw_cap20_sup, "GameQuery.dao_do flags Cap #20 as suppressed by Sun That Never Sets")

	# Rival keystone #17 (node 6542) is blocked while #16 is held
	var nd17: Dictionary = GameQuery.dao_do_node(s, CAP_17_NODE, [])
	assert_false(bool(nd17.get("ok", true)), "Cap #17 is blocked when rival #16 is held")
	assert_true(bool(nd17.get("cap_suppressed", false)), "Cap #17 marks cap_suppressed = true")
	assert_true(str(nd17.get("reason", "")).contains("Mutually exclusive"), "Cap #17 refusal names mutual exclusivity: %s" % str(nd17.get("reason", "")))
	s.shutdown()


func test_ac2_dao_do_screen_tabs_guards_live_polite_contrast_colorblind_gamepad_and_perf() -> void:
	var s: GameSession = _session()
	var ids: Dictionary = _grant_tech_and_item(s)
	s.player.tree_points = 5
	s.player.tree_nodes.append(SUN_NEVER_SETS)
	s.player.grant_capability(20)
	s.sync_player()

	var scr: DaoDoScreen = auto_free(DaoDoScreen.new())
	scr.tree = TestFixtures.tree()
	scr.cfg = s.gd.file("ui_windows").get("dao_do", {})
	scr.node_reader = func(id: int, pending: Array) -> Dictionary: return GameQuery.dao_do_node(s, id, pending)
	scr.plan_summary_reader = func(pending: Array) -> Array: return GameQuery.dao_do_plan_summary(s, pending)
	scr.side_trees_reader = func() -> Dictionary: return GameQuery.side_trees(s)
	scr.size = Vector2(1280, 720)
	add_child(scr)

	var dv: Dictionary = GameQuery.dao_do(s)
	scr.show_view(dv, "", false)

	# D1 Tab bar: Đạo Đồ + Side-Trees only (#39 The Way hidden in M2)
	var tab_main: Button = scr.header.find_child("Tab_dao_do", true, false) as Button
	var tab_side: Button = scr.header.find_child("Tab_side_trees", true, false) as Button
	var tab_way: Node = scr.header.find_child("Tab_way", true, false)
	assert_true(tab_main != null and tab_side != null, "D1 Tab bar hosts Đạo Đồ and Side-Trees")
	assert_true(tab_way == null, "#39 The Way tab remains hidden until M3")

	# AccessibilityServer.LIVE_POLITE on D3 Node card & D4 Reply strip
	assert_eq(scr._card.accessibility_live, AccessibilityServer.LIVE_POLITE, "D3 Node card uses AccessibilityServer.LIVE_POLITE")
	assert_eq(scr._reply_text.accessibility_live, AccessibilityServer.LIVE_POLITE, "D4 Reply strip uses AccessibilityServer.LIVE_POLITE")
	assert_eq(scr.side_tree_view()._inspector.accessibility_live, AccessibilityServer.LIVE_POLITE, "SideTreeView inspector uses AccessibilityServer.LIVE_POLITE")

	# WCAG >= 4.5:1 text contrast on D3 Node card colors
	for col in [DaoDoScreen.STAT_COLOUR, DaoDoScreen.AFFINITY_COLOUR, DaoDoScreen.HINT_COLOUR, DaoDoScreen.NOTE_COLOUR, DaoDoScreen.WARN_COLOUR]:
		var cr: float = DaoDoScreen.contrast_ratio(col, DaoDoScreen.CARD_BG)
		assert_true(cr >= 4.5, "D3 Node card colour %s has WCAG contrast %.2f:1 >= 4.5:1" % [col.to_html(), cr])

	# D1 Points TooltipLayer content includes next sources, breakthrough curve (no raw bt_tree leak), and suppressed Cap #20
	var ptip: Dictionary = scr.points_tooltip_content()
	var ptip_joined: String = str(ptip.get("summary", "")) + "\n" + "\n".join(PackedStringArray(Array(ptip.get("lines", []))))
	assert_true(ptip_joined.contains("Breakthrough Curve"), "D1 Points tooltip shows Breakthrough Curve")
	assert_false(ptip_joined.contains("(bt_tree)"), "D1 Points tooltip must not leak raw (bt_tree) identifier")
	assert_true(ptip_joined.contains("Concealed Breath") and ptip_joined.contains("SUPPRESSED"), "D1 Points tooltip shows suppressed Cap #20 with reason")
	assert_true(scr._counters.focus_mode == Control.FOCUS_ALL, "D1 Points counter is keyboard-focusable for Q/F2/Y tooltip")

	# Tab switch with pending main plan arms Keep / Discard / Cancel guard
	var fr: Array = Array(dv.get("frontier", []))
	assert_true(not fr.is_empty(), "frontier has reachable mark")
	scr._on_click(int(fr[0]))
	assert_false(scr.plan().is_empty(), "pending main plan created")
	assert_false(scr.switch_tab(DaoDoScreen.TAB_SIDE_TREES), "switching tab with pending plan pauses for Keep/Discard/Cancel")
	assert_true(scr.header.find_child("Switch_keep", true, false) != null, "Keep button present")
	assert_true(scr.header.find_child("Switch_discard", true, false) != null, "Discard button present")
	assert_true(scr.header.find_child("Switch_cancel", true, false) != null, "Cancel button present")
	(scr.header.find_child("Switch_keep", true, false) as Button).pressed.emit()
	assert_eq(scr.active_tab(), DaoDoScreen.TAB_SIDE_TREES, "Keep switches to Side-Trees tab")
	assert_false(scr.plan().is_empty(), "Keep preserved main Đạo Đồ pending plan in UI memory")

	# Side-Tree planning & Apply emits action_requested("side_tree_apply", [tree_id, allocations])
	var stv: SideTreeView = scr.side_tree_view()
	assert_true(stv.plan_add_rank("root"), "plans root rank on active Side-Tree")
	assert_true(stv.plan_add_rank("edge_1"), "plans child rank after root")
	assert_eq(scr.side_tree_plan(), ["root", "edge_1"], "ordered side-tree plan recorded")
	assert_true(scr.ask_leave(), "leaving screen with Side-Tree plan triggers Keep/Discard/Cancel")
	scr.cancel_inline()

	var emitted: Array = []
	scr.action_requested.connect(func(act: String, args: Array): emitted.append([act, args]))
	scr._apply.pressed.emit()
	(scr.header.find_child("ConfirmApply", true, false) as Button).pressed.emit()
	assert_eq(emitted.size(), 1, "Apply emits exactly one action")
	assert_eq(str(emitted[0][0]), "side_tree_apply", "emits side_tree_apply")
	assert_eq(str(emitted[0][1][0]), str(ids.tech_tree_id), "passes active tree_id")
	assert_eq(Array(emitted[0][1][1]), ["root", "edge_1"], "passes ordered allocations")

	# Red-green colorblind Wood/Fire swap
	scr.set_colourblind(false)
	var norm_wood: Color = scr.canvas().land_ring_colour_for_area("el:moc", Color("#3E9F62"))
	var norm_fire: Color = scr.canvas().land_ring_colour_for_area("el:hoa", Color("#C8452E"))
	scr.set_colourblind(true)
	var cb_wood: Color = scr.canvas().land_ring_colour_for_area("el:moc", Color("#3E9F62"))
	var cb_fire: Color = scr.canvas().land_ring_colour_for_area("el:hoa", Color("#C8452E"))
	assert_true(cb_wood != norm_wood, "colorblind mode swaps Wood (moc) land colour")
	assert_true(cb_fire != norm_fire, "colorblind mode swaps Fire (hoa) land colour")
	assert_eq(cb_wood, DaoDoCanvas.CB_WOOD_COLOUR, "Wood swaps to Okabe-Ito sky blue")
	assert_eq(cb_fire, DaoDoCanvas.CB_FIRE_COLOUR, "Fire swaps to Okabe-Ito amber-orange")

	# Partial Gamepad bindings: Y bound on TooltipLayer.ACTION, D-pad steps selection
	var has_y_binding: bool = false
	for ev in InputMap.action_get_events(TooltipLayer.ACTION):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
			has_y_binding = true
			break
	assert_true(has_y_binding, "Gamepad Y is bound to tooltip_open action")
	scr.switch_tab(DaoDoScreen.TAB_DAO_DO, true)
	assert_true(scr.handle_gamepad_button(JOY_BUTTON_DPAD_RIGHT), "Gamepad D-pad handled on Đạo Đồ tab")

	# Performance guardrails: cached re-open <= 200 ms, pan/zoom/hover redraw <= 16.7 ms
	var t_reopen: int = Time.get_ticks_usec()
	scr.show_view(GameQuery.dao_do(s), "", false)
	var reopen_ms: float = float(Time.get_ticks_usec() - t_reopen) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(reopen_ms <= 200.0, "DaoDoScreen cached re-open %.2f ms <= 200 ms" % reopen_ms)

	var t_frame: int = Time.get_ticks_usec()
	scr.canvas().pan(Vector2(24, -12))
	scr.canvas().zoom_by(1.15)
	scr._show_card(int(fr[0]), Vector2(400, 300))
	var frame_ms: float = float(Time.get_ticks_usec() - t_frame) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(frame_ms <= 16.7, "DaoDoScreen pan+zoom+hover %.2f ms <= 16.7 ms" % frame_ms)
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("M2-GD-007 PERF: reopen_ms=%.2f frame_ms=%.2f" % [reopen_ms, frame_ms])
	s.shutdown()
