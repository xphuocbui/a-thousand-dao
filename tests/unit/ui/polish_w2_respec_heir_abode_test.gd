extends DaoTestSuite
## Wave 2 Lane A1 Verification (`W2-02`, `W2-11`, `W2-16[Plant All]`):
## - `W2-02`: `DaoDoScreen` & `SideTreeView` leaf respec (`MP-16b`) UI — refund button on outer leaves,
##   non-leaf disabled hint on interior/root nodes, Spirit Stones vs `1x Tay Tuy Dan` (`use_pill`)
##   emission (`tree_unallocate` / `side_tree_unallocate`), and zero stale `"never refunded"` copy.
## - `W2-11`: `KarmicRules.heir_candidates` structured `linh_can` / `thien_phu` / `perk_labels` DTO
##   and `SuccessionScreen` rendering of Spiritual Root, Top Talents, and Traits & Perks on heir cards.
## - `W2-16`: `AbodeScreen` 1-click `[Plant All (N)]` beside `[Harvest All Ripe]` emitting clean `plant`
##   actions across empty plots with affordability capping and failure-safe queue abort.

static var _gd: GameData = null
static var _tree: DaoDoTree = null


static func _data() -> GameData:
	if _gd == null:
		_gd = TestFixtures.game_data()
		_tree = TestFixtures.tree()
	return _gd


func _make_loc(locale_code: String = "en") -> Loc:
	var gd: GameData = _data()
	var l := Loc.new(
		gd.file("l10n_config"),
		TranslationDomain.new(),
		Loc.DEFAULT_CATALOG_DIR,
		Loc.DEFAULT_OVERLAY_ROOT,
		gd
	)
	l.set_locale(locale_code)
	return l


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _all_texts(root: Node) -> String:
	var out := PackedStringArray()
	if root is Label and (root as Label).text != "":
		out.append((root as Label).text)
	elif root is RichTextLabel and (root as RichTextLabel).get_parsed_text() != "":
		out.append((root as RichTextLabel).get_parsed_text())
	for l in root.find_children("*", "Label", true, false):
		var t: String = (l as Label).text
		if t != "":
			out.append(t)
	for r in root.find_children("*", "RichTextLabel", true, false):
		var rt: String = (r as RichTextLabel).get_parsed_text()
		if rt != "":
			out.append(rt)
	return "\n".join(out)


static func _assert_no_builtin_tooltips(suite: DaoTestSuite, root: Node, label: String) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Control:
			suite.assert_eq(
				(cur as Control).tooltip_text,
				"",
				"%s: %s must have empty tooltip_text (use TooltipLayer)" % [label, cur.name]
			)
		for ch in cur.get_children():
			stack.append(ch)


static func _find_tree_chain(t: DaoDoTree) -> Array[int]:
	var start_id: int = int(t.starts.values()[0])
	for raw_mid in t.neighbors(start_id):
		var mid_id: int = int(raw_mid)
		if mid_id == start_id:
			continue
		for raw_leaf in t.neighbors(mid_id):
			var leaf_id: int = int(raw_leaf)
			if leaf_id == start_id or leaf_id == mid_id:
				continue
			if not t.neighbors(start_id).has(leaf_id):
				return [start_id, mid_id, leaf_id]
	return []


func _make_dao_do_screen(l: Loc, open_ids: Array, start_id: int, extra_view: Dictionary = {}) -> DaoDoScreen:
	var gd: GameData = _data()
	var s: DaoDoScreen = auto_free(DaoDoScreen.new())
	s.loc = l
	s.tree = _tree
	s.cfg = gd.file("ui_windows").get("dao_do", {})
	s.size = Vector2(1280, 720)
	s.custom_minimum_size = Vector2(1280, 720)
	s.node_reader = func(id: int, pending: Array) -> Dictionary:
		var nd: Dictionary = _tree.node(id)
		var is_open: bool = open_ids.has(id)
		return {
			"id": id,
			"name": str(nd.get("name", "Mark #%d" % id)),
			"kind": str(nd.get("kind", "small")),
			"area": str(nd.get("area", "el:hoa")),
			"lines": "+4% attack",
			"open": is_open,
			"planned": pending.has(id),
			"route": [] if is_open else [id],
			"cost": 0 if is_open else 1,
			"gains": {},
			"purity_now": {},
			"route_lines": [],
			"stats": ["+4% attack"],
			"scale": 1.0,
			"cap": int(nd.get("cap", 0)),
			"cap_name": "",
			"cap_desc": "",
			"effect": str(nd.get("effect", "")),
			"effect_rule": "",
			"closes": str(nd.get("closes", "")),
			"ok": not is_open,
			"reason": "already open" if is_open else "",
		}
	add_child(s)
	var v: Dictionary = {
		"open": open_ids.duplicate(),
		"points": 5,
		"start": start_id,
		"starts": [],
		"frontier": [],
		"next_points": "",
		"gate_open": false,
		"realm": 1,
		"mastery_budget": 1,
		"mastery_remaining": 1,
		"unlocked_mastery_clusters": [],
		"masteries": {},
	}
	for k in extra_view:
		v[k] = extra_view[k]
	s.show_view(v, DaoDoScreen.TAB_DAO_DO, false)
	return s


func test_dao_do_screen_leaf_respec_non_leaf_hint_and_zero_never_refunded() -> void:
	var l: Loc = _make_loc("en")
	HudReadouts.set_active_loc(l)
	var chain: Array[int] = _find_tree_chain(_tree)
	assert_eq(chain.size(), 3, "v5 DaoDoTree yields a 3-node chain start -> mid -> leaf")
	var start_id: int = chain[0]
	var mid_id: int = chain[1]
	var leaf_id: int = chain[2]

	var scr: DaoDoScreen = _make_dao_do_screen(l, [start_id, mid_id, leaf_id], start_id, {"respec_pills": 2})
	var got: Array = []
	scr.action_requested.connect(func(action: String, args: Array): got.append([action, args]))

	# 1. Outer leaf node is eligible for refund -> RefundNodeBtn visible & emits tree_unallocate
	var leaf_chk: Dictionary = scr.can_unallocate_node(leaf_id)
	assert_true(bool(leaf_chk.get("ok", false)), "outer leaf passes BFS connectivity check")
	assert_eq(int(leaf_chk.get("cost_lt", 0)), 120, "realm 1 respec cost matches DaoDoTree.RESPEC_COST_LT_BY_REALM[1]")

	scr.select_node(leaf_id)
	var refund_btn: Button = _find(scr, "RefundNodeBtn") as Button
	assert_true(refund_btn != null and refund_btn.visible and not refund_btn.disabled, "RefundNodeBtn visible & enabled on allocated leaf")
	assert_eq(refund_btn.text, l.t("ui.dao_do.unallocate_node"), "RefundNodeBtn uses ui.dao_do.unallocate_node key")
	assert_true(_find(scr, "RefundNotLeafHint") == null, "leaf node does not display non-leaf warning")

	# 720p viewport clamp check on pinned card
	await get_tree().process_frame
	var card_r: Rect2 = scr.hover_card_rect()
	assert_true(card_r.position.x >= DaoDoScreen.CARD_MARGIN - 1.0, "pinned card stays within left margin at 720p")
	assert_true(card_r.position.y >= DaoDoScreen.CARD_MARGIN - 1.0, "pinned card stays within top margin at 720p")
	assert_true(card_r.end.x <= 1280.0, "pinned card stays within 720p width")
	assert_true(card_r.end.y <= 720.0, "pinned card stays within 720p height")

	# Click RefundNodeBtn -> confirm options for Spirit Stones & Pill appear
	refund_btn.pressed.emit()
	var stones_btn: Button = _find(scr, "RefundStonesBtn") as Button
	var pill_btn: Button = _find(scr, "RefundPillBtn") as Button
	assert_true(stones_btn != null and stones_btn.visible, "RefundStonesBtn appears on confirm")
	assert_true(pill_btn != null and pill_btn.visible, "RefundPillBtn appears when player owns respec pills")
	assert_eq(stones_btn.text, l.t("ui.dao_do.refund_stones_btn", {"p0": 120}), "RefundStonesBtn formats realm cost")
	assert_eq(pill_btn.text, l.t("ui.dao_do.refund_pill_btn"), "RefundPillBtn uses ui.dao_do.refund_pill_btn key")

	stones_btn.pressed.emit()
	assert_eq(got.size(), 1, "RefundStonesBtn emits one action")
	assert_eq(got[0], ["tree_unallocate", [leaf_id, false]], "RefundStonesBtn emits tree_unallocate([nid, false])")

	# Re-select leaf and test use_pill = true path
	scr.select_node(leaf_id)
	(_find(scr, "RefundNodeBtn") as Button).pressed.emit()
	(_find(scr, "RefundPillBtn") as Button).pressed.emit()
	assert_eq(got.size(), 2, "RefundPillBtn emits one action")
	assert_eq(got[1], ["tree_unallocate", [leaf_id, true]], "RefundPillBtn emits tree_unallocate([nid, true])")

	# 2. When respec_pills == 0 explicitly, RefundPillBtn is hidden and stones-only hint renders
	var scr_no_pill: DaoDoScreen = _make_dao_do_screen(l, [start_id, mid_id, leaf_id], start_id, {"respec_pills": 0})
	scr_no_pill.select_node(leaf_id)
	(_find(scr_no_pill, "RefundNodeBtn") as Button).pressed.emit()
	assert_true(_find(scr_no_pill, "RefundStonesBtn") != null, "stones option still available with 0 pills")
	assert_true(_find(scr_no_pill, "RefundPillBtn") == null, "pill option hidden when respec_pills == 0")

	# 2b. When respec_pills key is omitted, fail closed (RefundPillBtn hidden)
	var scr_absent_pill: DaoDoScreen = _make_dao_do_screen(l, [start_id, mid_id, leaf_id], start_id)
	scr_absent_pill.select_node(leaf_id)
	(_find(scr_absent_pill, "RefundNodeBtn") as Button).pressed.emit()
	assert_true(_find(scr_absent_pill, "RefundStonesBtn") != null, "stones option still available when respec_pills omitted")
	assert_true(_find(scr_absent_pill, "RefundPillBtn") == null, "pill option hidden (fail-closed) when respec_pills omitted")

	# 3. Interior non-leaf node and starting root show disabled hint (no RefundNodeBtn)
	var mid_chk: Dictionary = scr.can_unallocate_node(mid_id)
	assert_false(bool(mid_chk.get("ok", true)), "interior node fails BFS leaf check")
	assert_eq(str(mid_chk.get("reason_code", "")), "would_disconnect", "interior node reports would_disconnect")
	scr.select_node(mid_id)
	assert_true(_find(scr, "RefundNodeBtn") == null, "non-leaf interior node hides RefundNodeBtn")
	var nl_hint: Label = _find(scr, "RefundNotLeafHint") as Label
	assert_true(nl_hint != null and nl_hint.visible, "non-leaf interior node displays disabled hint")
	assert_eq(nl_hint.text, l.t("ui.dao_do.unallocate_not_leaf"), "non-leaf hint uses ui.dao_do.unallocate_not_leaf key")

	var root_chk: Dictionary = scr.can_unallocate_node(start_id)
	assert_false(bool(root_chk.get("ok", true)), "root start node cannot be unallocated")
	assert_eq(str(root_chk.get("reason_code", "")), "root_node", "root start node reports root_node")

	# 4. Stale "never refunded" text is completely gone from Apply confirm row & tooltip
	var frontier_id: int = -1
	for raw_nb in _tree.neighbors(leaf_id):
		var nb: int = int(raw_nb)
		if nb != start_id and nb != mid_id and nb != leaf_id:
			frontier_id = nb
			break
	assert_true(frontier_id >= 0, "found an unallocated neighbor to plan")
	scr.select_node(frontier_id)
	var apply_tip: Dictionary = scr._apply_tooltip(Vector2.ZERO, "", DaoDoScreen.TAB_DAO_DO)
	var tip_summary: String = str(apply_tip.get("summary", ""))
	assert_false(tip_summary.to_lower().contains("never refunded"), "apply tooltip has zero 'never refunded' text")
	assert_eq(tip_summary, l.t("ui.dao_do.respec_footer_note"), "apply tooltip uses ui.dao_do.respec_footer_note")

	scr._arm_apply()
	var hdr_txt: String = _all_texts(scr.header)
	assert_false(hdr_txt.to_lower().contains("never refunded"), "apply confirm bar has zero 'never refunded' text")
	assert_true(hdr_txt.contains(l.t("ui.dao_do.respec_footer_note")), "apply confirm bar displays respec_footer_note")
	_assert_no_builtin_tooltips(self, scr, "DaoDoScreen")
	HudReadouts.set_active_loc(null)


func test_side_tree_view_leaf_respec_non_leaf_hint_and_dao_do_forwarding() -> void:
	var l: Loc = _make_loc("en")
	HudReadouts.set_active_loc(l)
	var side_dto: Dictionary = {
		"points": 4,
		"open_dao_marks": 2,
		"side_tree_points_spent": 3,
		"way_points_spent": 0,
		"points_total": 9,
		"realm": 1,
		"respec_pills": 1,
		"event_waiting": false,
		"trees": [
			{
				"tree_id": "tech:dia_kim",
				"kind": "technique",
				"source_id": "dia_kim",
				"name": "Canh Kim Kiếm Quyết",
				"badge": "Main Technique",
				"template_id": "tech_kim",
				"template_title": "Metal Edge Meridian",
				"subtitle": "Metal & Sword Mastery",
				"element": "kim",
				"active": true,
				"points_spent": 3,
				"max_points": 5,
				"free_allowance": 0,
				"free_remaining": 0,
				"nodes": [
					{
						"id": "root",
						"name": "Sword Breath Opening",
						"kind": "root",
						"x": 0.5,
						"y": 0.85,
						"rank": 1,
						"max_rank": 1,
						"parents": [],
						"mod_lines_per_rank": ["+3% Attack"],
						"mod_lines_active": ["+3% Attack"],
						"desc": "Root meridian.",
					},
					{
						"id": "edge_1",
						"name": "Honed Intent",
						"kind": "minor",
						"x": 0.35,
						"y": 0.55,
						"rank": 1,
						"max_rank": 2,
						"parents": ["root"],
						"mod_lines_per_rank": ["+4% Attack"],
						"mod_lines_active": ["+4% Attack"],
						"desc": "Branch node.",
					},
					{
						"id": "edge_cap",
						"name": "Splitting Blade",
						"kind": "keystone",
						"x": 0.35,
						"y": 0.2,
						"rank": 1,
						"max_rank": 1,
						"parents": ["edge_1"],
						"mod_lines_per_rank": ["+10% Crit Damage"],
						"mod_lines_active": ["+10% Crit Damage"],
						"desc": "Outer leaf capstone.",
					},
				],
			}
		],
	}

	var stv: SideTreeView = auto_free(SideTreeView.new())
	stv.loc = l
	add_child(stv)
	var got: Array = []
	stv.action_requested.connect(func(action: String, args: Array): got.append([action, args]))
	stv.set_view(side_dto, false)

	# 1. Outer leaf node ("edge_cap") can be refunded via Stones or Pill
	var leaf_chk: Dictionary = stv.can_unallocate_node("edge_cap")
	assert_true(bool(leaf_chk.get("ok", false)), "side-tree outer leaf passes DAG connectivity check")
	assert_eq(int(leaf_chk.get("cost_lt", 0)), 120, "side-tree leaf refund uses realm 1 cost (120 LT)")

	stv.select_node("edge_cap")
	var refund_btn: Button = _find(stv, "SideTreeRefundBtn") as Button
	assert_true(refund_btn != null and refund_btn.visible and not refund_btn.disabled, "SideTreeRefundBtn visible & enabled on leaf")
	assert_eq(refund_btn.text, l.t("ui.dao_do.unallocate_node"), "SideTreeRefundBtn uses ui.dao_do.unallocate_node key")

	refund_btn.pressed.emit()
	var confirm_box: Control = _find(stv, "SideTreeRefundConfirm") as Control
	var stones_btn: Button = _find(stv, "SideTreeRefundStonesBtn") as Button
	var pill_btn: Button = _find(stv, "SideTreeRefundPillBtn") as Button
	assert_true(confirm_box.visible, "SideTreeRefundConfirm expands on click")
	assert_true(stones_btn.visible and pill_btn.visible, "both Spirit Stones and Pill options visible")

	stones_btn.pressed.emit()
	assert_eq(got.size(), 1, "SideTreeRefundStonesBtn emits once")
	assert_eq(
		got[0],
		["side_tree_unallocate", ["tech:dia_kim", "edge_cap", false]],
		"SideTreeRefundStonesBtn emits side_tree_unallocate([tree_id, nid, false])"
	)

	# Pill toggle path (use_pill = true)
	(_find(stv, "SideTreeRefundBtn") as Button).pressed.emit()
	(_find(stv, "SideTreeRefundPillBtn") as Button).pressed.emit()
	assert_eq(got.size(), 2, "SideTreeRefundPillBtn emits once")
	assert_eq(
		got[1],
		["side_tree_unallocate", ["tech:dia_kim", "edge_cap", true]],
		"SideTreeRefundPillBtn emits side_tree_unallocate([tree_id, nid, true])"
	)

	# 1b. When respec_pills == 0 or key is omitted, SideTreeRefundPillBtn is hidden (fail-closed)
	var side_dto_zero: Dictionary = side_dto.duplicate(true)
	side_dto_zero["respec_pills"] = 0
	var stv_zero: SideTreeView = auto_free(SideTreeView.new())
	stv_zero.loc = l
	add_child(stv_zero)
	stv_zero.set_view(side_dto_zero, false)
	stv_zero.select_node("edge_cap")
	(_find(stv_zero, "SideTreeRefundBtn") as Button).pressed.emit()
	assert_true((_find(stv_zero, "SideTreeRefundStonesBtn") as Button).visible, "side-tree stones option visible with 0 pills")
	assert_false((_find(stv_zero, "SideTreeRefundPillBtn") as Button).visible, "side-tree pill option hidden when respec_pills == 0")

	var side_dto_absent: Dictionary = side_dto.duplicate(true)
	side_dto_absent.erase("respec_pills")
	var stv_absent: SideTreeView = auto_free(SideTreeView.new())
	stv_absent.loc = l
	add_child(stv_absent)
	stv_absent.set_view(side_dto_absent, false)
	stv_absent.select_node("edge_cap")
	(_find(stv_absent, "SideTreeRefundBtn") as Button).pressed.emit()
	assert_true((_find(stv_absent, "SideTreeRefundStonesBtn") as Button).visible, "side-tree stones option visible when respec_pills omitted")
	assert_false((_find(stv_absent, "SideTreeRefundPillBtn") as Button).visible, "side-tree pill option hidden (fail-closed) when respec_pills omitted")

	# 2. Interior node ("edge_1" rank 1 with allocated child "edge_cap") cannot be unallocated
	var mid_chk: Dictionary = stv.can_unallocate_node("edge_1")
	assert_false(bool(mid_chk.get("ok", true)), "interior side-tree node fails DAG check")
	assert_eq(str(mid_chk.get("reason_code", "")), "would_disconnect", "interior side-tree node reports would_disconnect")
	stv.select_node("edge_1")
	assert_false((_find(stv, "SideTreeRefundBtn") as Button).visible, "SideTreeRefundBtn hidden on non-leaf")
	var hint_lbl: Label = _find(stv, "SideTreeRefundHint") as Label
	assert_true(hint_lbl.visible, "SideTreeRefundHint visible on non-leaf")
	assert_eq(hint_lbl.text, l.t("ui.dao_do.unallocate_not_leaf"), "non-leaf hint uses ui.dao_do.unallocate_not_leaf key")

	# 3. Verify DaoDoScreen forwards SideTreeView.action_requested cleanly
	var start_id: int = int(_tree.starts.values()[0])
	var scr: DaoDoScreen = _make_dao_do_screen(l, [start_id], start_id)
	scr.side_trees_reader = func() -> Dictionary: return side_dto
	var fwd: Array = []
	scr.action_requested.connect(func(action: String, args: Array): fwd.append([action, args]))
	scr.switch_tab(DaoDoScreen.TAB_SIDE_TREES, true)
	scr.side_tree_view().select_node("edge_cap")
	(_find(scr.side_tree_view(), "SideTreeRefundBtn") as Button).pressed.emit()
	(_find(scr.side_tree_view(), "SideTreeRefundPillBtn") as Button).pressed.emit()
	assert_eq(fwd.size(), 1, "DaoDoScreen forwards SideTreeView refund action")
	assert_eq(fwd[0], ["side_tree_unallocate", ["tech:dia_kim", "edge_cap", true]])
	_assert_no_builtin_tooltips(self, stv, "SideTreeView")
	HudReadouts.set_active_loc(null)


func test_karmic_rules_heir_dto_and_succession_screen_build_identity() -> void:
	var gd: GameData = _data()
	var l: Loc = _make_loc("en")
	HudReadouts.set_active_loc(l)

	var db := WorldDB.new()
	var dead_id: String = db.add("people", {"name": "Lâm Sư Tổ", "alive": false, "realm_index": 3})
	var heir_id: String = db.add(
		"people",
		{
			"name": "Lâm Thanh Nhi",
			"alive": true,
			"realm_index": 1,
			"stage": 2,
			"parent_id": dead_id,
			"age": 24.0,
			"linh_can": {
				"elements": {"kim": 82.0, "hoa": 64.0},
				"variants": {"loi": 73.0},
				"road": {},
				"rolled": ["loi"],
				"declined": [],
			},
			"thien_phu": {
				"ngo_tinh": 88,
				"can_cot": 74,
				"than_hon": 69,
				"khi_van": 52,
				"dao_tam": 61,
				"mi_luc": 45,
			},
			"traits": ["calm_mind"],
			"npc_traits": {"personality": ["diligent"], "calling": "sword_seeker", "fate": []},
			"perks": ["dao_cot"],
		}
	)

	var cands: Array = KarmicRules.heir_candidates(gd, db, dead_id, "", 5)
	assert_eq(cands.size(), 1, "KarmicRules returns the living heir")
	var dto: Dictionary = cands[0] as Dictionary

	# Verify structured linh_can DTO
	assert_true(dto.has("linh_can") and dto["linh_can"] is Dictionary, "heir DTO exposes structured linh_can")
	var lc_dto: Dictionary = dto["linh_can"] as Dictionary
	var lc_elems: Dictionary = Dictionary(lc_dto.get("elements", {}))
	var lc_vars: Dictionary = Dictionary(lc_dto.get("variants", {}))
	assert_true(is_equal_approx(float(lc_elems.get("kim", 0.0)), 82.0), "heir DTO preserves kim purity 82")
	assert_true(is_equal_approx(float(lc_elems.get("hoa", 0.0)), 64.0), "heir DTO preserves hoa purity 64")
	assert_true(is_equal_approx(float(lc_vars.get("loi", 0.0)), 73.0), "heir DTO preserves loi variant purity 73")
	assert_true(str(lc_dto.get("grade", "")) != "", "heir DTO includes spiritual root grade/tier")
	assert_eq(int(lc_dto.get("base_count", 0)), 2, "heir DTO exposes base_count")
	assert_eq(str(lc_dto.get("strongest", "")), "kim", "heir DTO exposes strongest element")

	# Verify structured thien_phu & top_talents DTO
	assert_true(dto.has("thien_phu") and dto["thien_phu"] is Dictionary, "heir DTO exposes thien_phu")
	var tp_dto: Dictionary = dto["thien_phu"] as Dictionary
	assert_eq(int(tp_dto.get("ngo_tinh", 0)), 88, "heir DTO preserves ngo_tinh")
	assert_eq(int(tp_dto.get("can_cot", 0)), 74, "heir DTO preserves can_cot")
	assert_eq(int(tp_dto.get("mi_luc", 0)), 45, "heir DTO preserves all 6 talents")
	var top_t: Array = Array(dto.get("top_talents", []))
	assert_eq(top_t.size(), 3, "heir DTO includes top 3 sorted talents")
	assert_eq(str((top_t[0] as Dictionary).get("id", "")), "ngo_tinh", "top talent #1 is ngo_tinh (88)")

	# Verify traits & perks preserved + npc_traits merged + perk_labels populated
	var traits_arr: Array = Array(dto.get("traits", []))
	assert_true(traits_arr.has("calm_mind"), "explicit trait preserved")
	assert_true(traits_arr.has("diligent"), "npc_traits personality merged into heir DTO")
	assert_true(Array(dto.get("perks", [])).has("dao_cot"), "perks array preserved")
	assert_eq(str(Dictionary(dto.get("perk_labels", {})).get("dao_cot", "")), "Đạo Cốt Thiên Sinh")

	# Render on SuccessionScreen and verify all 3 build-identity rows appear cleanly
	var ss: SuccessionScreen = auto_free(SuccessionScreen.new())
	ss.loc = l
	ss.size = Vector2(1280, 720)
	add_child(ss)
	ss.show_view(
		{
			"status": KarmicRules.STATUS_SUCCESSION,
			"epitaph": "Lâm Sư Tổ passed at age 220.",
			"karma": 5,
			"karma_earned": 3,
			"karma_carried": 2,
			"birth_mode": "thien_dinh",
			"dead_name": "Lâm Sư Tổ",
			"dead_realm": "Nguyên Anh",
			"total_perks": 8,
			"unheld_perks": 7,
			"perk_extra_max": 3,
			"lineage_cost": 3,
			"heirs": [dto],
			"rebirth": {"origins": [], "lineage_sect": {}, "lineage_clan": {}},
		},
		"",
		false
	)

	var card: Control = _find(ss, "HeirCard_" + heir_id) as Control
	assert_true(card != null, "HeirCard rendered")
	var lc_row: Control = _find(ss, "HeirLinhCanRow_" + heir_id) as Control
	assert_true(lc_row != null, "HeirLinhCanRow rendered on heir card")
	assert_true(_find(ss, "HeirRootGrade_" + heir_id) != null, "HeirRootGrade badge rendered")
	var lc_txt: String = _all_texts(lc_row)
	assert_true(lc_txt.contains("82") and lc_txt.contains("64") and lc_txt.contains("73"), "Linh Can purities rendered")

	var tp_node: Control = _find(ss, "HeirTalents_" + heir_id) as Control
	assert_true(tp_node != null, "HeirTalents rendered on heir card")
	var tp_txt: String = _all_texts(tp_node)
	assert_true(tp_txt.contains("88") and tp_txt.contains("74") and tp_txt.contains("69"), "top 3 talents rendered")

	var tr_row: Control = _find(ss, "HeirTraitsPerks_" + heir_id) as Control
	assert_true(tr_row != null, "HeirTraitsPerks row rendered on heir card")
	var tr_txt: String = _all_texts(tr_row)
	assert_true(tr_txt.contains("Đạo Cốt Thiên Sinh"), "heir perk name rendered on heir card")
	assert_true(tr_txt.contains(l.t("ui.succession.traits_perks")), "Traits & Perks heading uses shared key")
	_assert_no_builtin_tooltips(self, ss, "SuccessionScreen")
	HudReadouts.set_active_loc(null)


func _sample_abode_with_field(free_plots: int, stones: int, can_work: bool = true) -> Dictionary:
	var v: Dictionary = AbodeScreen.sample_view()
	var plots: Array = []
	for i in 3:
		var occ: bool = i < (3 - free_plots)
		plots.append(
			{
				"index": i,
				"occupied": occ,
				"frozen": false,
				"template": "ngung_khi_thao" if occ else "",
				"name": "Ngưng Khí Thảo" if occ else "",
				"age": 0.5 if occ else 0.0,
				"mature_years": 2.0 if occ else 0.0,
				"ripe": false,
				"fit": 1.2 if occ else 0.0,
				"fit_label": "good" if occ else "",
				"growth_per_year": 1.2 if occ else 0.0,
				"elements": ["moc"] if occ else [],
			}
		)
	v["field_plots"] = {
		"plot_count": 3,
		"occupied_count": 3 - free_plots,
		"free_plots": free_plots,
		"ripe_count": 0,
		"growth_mult": 1.25,
		"can_work_here": can_work,
		"linh_thach": stones,
		"plots": plots,
		"seed_catalog": [
			{
				"id": "ngung_khi_thao",
				"name": "Ngưng Khí Thảo",
				"rarity": 1,
				"seed_price": 10,
				"mature_years": 2.0,
				"elements": ["moc"],
				"fit": 1.2,
				"fit_label": "good",
				"plantable": true,
				"affordable": stones >= 10,
				"can_plant": can_work and free_plots > 0 and stones >= 10,
				"reason": "",
			},
			{
				"id": "hoa_linh_thao",
				"name": "Hỏa Linh Thảo",
				"rarity": 1,
				"seed_price": 25,
				"mature_years": 3.0,
				"elements": ["hoa"],
				"fit": 0.9,
				"fit_label": "normal",
				"plantable": true,
				"affordable": stones >= 25,
				"can_plant": can_work and free_plots > 0 and stones >= 25,
				"reason": "",
			},
		],
		"bag_herbs": [],
	}
	return v


func test_abode_screen_plant_all_emits_clean_plant_actions_and_respects_affordability() -> void:
	var l: Loc = _make_loc("en")
	HudReadouts.set_active_loc(l)
	var w: AbodeScreen = auto_free(AbodeScreen.new())
	w.loc = l
	add_child(w)

	# 1. With 3 empty plots and 100 LT (seed price 10), PlantAllBtn shows Plant All (3) next to HarvestAllRipeBtn
	var state := {"free": 3, "stones": 100}
	var got: Array = []
	w.action_requested.connect(
		func(action: String, args: Array):
			got.append([action, args])
			if action == "plant" and int(state["free"]) > 0:
				state["free"] = int(state["free"]) - 1
				state["stones"] = int(state["stones"]) - 10
				w.show_view(_sample_abode_with_field(int(state["free"]), int(state["stones"])), "", false)
	)
	w.show_view(_sample_abode_with_field(3, 100), "", false)

	var harv_btn: Button = _find(w, "HarvestAllRipeBtn") as Button
	var plant_all_btn: Button = _find(w, "PlantAllBtn") as Button
	assert_true(harv_btn != null and plant_all_btn != null, "PlantAllBtn renders alongside HarvestAllRipeBtn")
	assert_eq(plant_all_btn.get_parent(), harv_btn.get_parent(), "PlantAllBtn sits in SpiritFieldHeaderRow next to HarvestAllRipeBtn")
	assert_false(plant_all_btn.disabled, "PlantAllBtn enabled when empty plots and seed exist")
	assert_eq(plant_all_btn.text, l.t("ui.abode.plant_all", {"p0": 3}), "PlantAllBtn uses ui.abode.plant_all with plot count 3")

	# Pressing PlantAllBtn plants all 3 empty plots sequentially without season-skip side effects
	plant_all_btn.pressed.emit()
	for _f in 5:
		await get_tree().process_frame
	assert_eq(got.size(), 3, "PlantAllBtn emits 3 sequential plant actions")
	for ev in got:
		assert_eq(ev, ["plant", ["ngung_khi_thao"]], "each action plants selected/best seed via existing plant action")
	assert_eq(w.pending_plant_all_count(), 0, "plant-all queue drains cleanly")
	assert_true(_find(w, "PlantAllBtn") == null, "PlantAllBtn hides once no empty plots remain")

	# 2. Affordability capping: 3 empty plots with 20 LT (seed price 10) -> Plant All (2)
	var w2: AbodeScreen = auto_free(AbodeScreen.new())
	w2.loc = l
	add_child(w2)
	w2.show_view(_sample_abode_with_field(3, 20), "", false)
	var p2: Button = _find(w2, "PlantAllBtn") as Button
	assert_true(p2 != null and not p2.disabled, "PlantAllBtn enabled for affordable subset")
	assert_eq(p2.text, l.t("ui.abode.plant_all", {"p0": 2}), "PlantAllBtn caps count to affordable plots (2)")

	# 3. Failure-safe abort: if free_plots does not decrease after an emission, queue aborts immediately
	var fail_got: Array = []
	w2.action_requested.connect(
		func(action: String, args: Array):
			fail_got.append([action, args])
			w2.show_view(_sample_abode_with_field(3, 20), "", false)
	)
	p2.pressed.emit()
	for _f in 3:
		await get_tree().process_frame
	assert_eq(fail_got.size(), 1, "plant-all aborts immediately if free_plots does not decrease")
	assert_eq(w2.pending_plant_all_count(), 0, "aborted plant-all queue clears cleanly")
	_assert_no_builtin_tooltips(self, w2, "AbodeScreen")
	HudReadouts.set_active_loc(null)
