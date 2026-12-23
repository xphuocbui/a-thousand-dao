class_name LineageTreeCanvas
extends Control
## Procedural `Control._draw()` clickable 3-Generation Blood & Master-Disciple (*Sư Môn*)
## Lineage Tree widget for `CharacterWindow` Biography v2 (`design/ux/observer-and-chronicle.md`
## Surface 6, `ADR-0006`, `ADR-0010`).
##
## Consumes `GameQuery.character_biography_v2(s, pid)["lineage_tree"]` (read-only deep copy):
## - Top row: Grandparents (Blood) & Grandmasters (*Sư Môn*)
## - Middle row: Parents / Masters & highlighted Subject
## - Bottom row: Children & Disciples (plus optional 4th row when Grandchildren / Granddisciples exist)
## - Every node is `>= 32x32` layout px (`>= 72x56` card with `36x36` painted portrait medallion),
##   realm-ring tinted, muted ink border + painted memorial tablet pip when deceased (zero raw
##   Unicode skulls or dingbats), hover tooltip via [TooltipLayer], and emits [signal person_clicked].
## - Zero per-frame allocations inside [method _draw].

## Emitted when the user clicks or keyboard-activates a person node in the lineage tree.
signal person_clicked(person_id: String)

const FILTER_ALL := "all"
const FILTER_BLOOD := "blood"
const FILTER_SU_MON := "su_mon"

const PARCHMENT_BG := Color("#E3D4AE")
const ROW_BAND_BG := Color("#DAC9A1", 0.55)
const NODE_BG := Color("#EFE3C6")
const NODE_BG_SUBJECT := Color("#F7EED7")
const NODE_BG_DEAD := Color("#D8CCB2")
const NODE_BG_HOV := Color("#FAF3E0")
const AXIS_INK := Color("#2B2118")
const GILT_INK := Color("#5E4316")
const DEAD_BORDER := Color("#5A4F44")
const BLOOD_EDGE_COL := Color("#2B2118")
const SUMON_EDGE_COL := Color("#5E4316")

const _GREAT_SECT_DRESS_KEYS := {
	"thien_xu": "thien_xu",
	"tung_dao": "tung_dao",
	"lac_ha": "lac_ha",
	"thinh_vu": "thinh_vu",
	"bang_tam": "bang_tam",
	"thuy_vi": "thuy_vi",
	"phuong_minh": "phuong_minh",
}

const _FEMALE_GIVEN_HINTS: PackedStringArray = [
	"thi", "nuong", "nhi", "nguyet", "tuyen", "linh", "hoa", "bang", "ngoc",
	"yen", "suong", "lien", "huong", "lan", "mai", "dao", "diep", "nhu", "my",
]

const _VARIETY_DRESS_POOL: PackedStringArray = [
	"loose",
	"minor_chinh",
	"minor_trung",
	"minor_ma",
	"thien_xu",
	"tung_dao",
	"lac_ha",
	"thinh_vu",
	"bang_tam",
	"thuy_vi",
	"phuong_minh",
]

const _LOOK_ORDER: PackedStringArray = ["youth", "prime", "elder"]

## Realm ring tints for realms 0..4 (high contrast on parchment).
const REALM_RING_COLORS: Array[Color] = [
	Color("#4A5568"),  # 0: Qi Refining (Iron-Slate)
	Color("#007B5F"),  # 1: Foundation (Jade)
	Color("#9A6300"),  # 2: Core Formation (Ochre Gold)
	Color("#6B3A7D"),  # 3: Nascent Soul (Amethyst)
	Color("#A02C20"),  # 4: Deity Transformation (Imperial Vermilion)
]

const MIN_NODE_W := 66.0
const MAX_NODE_W := 118.0
const NODE_H := 58.0
const OVERFLOW_BADGE_W := 36.0
const OVERFLOW_BADGE_H := 24.0
const MEDALLION_PX := 34.0
const ROW_STRIDE := 84.0
const TOP_PAD := 22.0
const BOTTOM_PAD := 14.0

var _loc_ref: Loc = null
var _tree_dto: Dictionary = {}
var _filter_mode: String = FILTER_ALL

# Pre-computed layout geometry (read-only in _draw)
var _nodes: Array[Dictionary] = []
var _used_portrait_keys: Dictionary = {}
var _overflow_badges: Array[Dictionary] = []  # [{rect: Rect2, label: String, row_key: String, count: int}]
var _solid_edges: PackedVector2Array = PackedVector2Array()
var _dashed_edges: PackedVector2Array = PackedVector2Array()
var _row_headers: Array[Dictionary] = []  # [{y: float, band_rect: Rect2, label: String}]
var _empty_text: String = ""
var _hover_idx: int = -1
var _focus_idx: int = -1

# Cached painted textures
var _tex_default_char: Texture2D = null
var _tex_kin: Texture2D = null
var _tex_master: Texture2D = null
var _tex_disciple: Texture2D = null
var _tex_memorial: Texture2D = null


func _init() -> void:
	name = "LineageTreeCanvas"
	custom_minimum_size = Vector2(320.0, 220.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_on_resized)
	_ensure_textures()


## Sets the read-only `lineage_tree` DTO from [method GameQuery.character_biography_v2] and rebuilds
## all cached node/edge geometry.
func set_lineage_tree(tree_dto: Dictionary, loc_svc: Loc = null) -> void:
	if loc_svc != null:
		_loc_ref = loc_svc
	_tree_dto = tree_dto.duplicate(true)
	_hover_idx = -1
	_focus_idx = -1
	_rebuild_layout()


## Switches display filter (`"all"`, `"blood"`, or `"su_mon"`) and rebuilds layout.
func set_filter_mode(mode: String) -> void:
	var norm: String = mode.strip_edges().to_lower()
	if norm != FILTER_ALL and norm != FILTER_BLOOD and norm != FILTER_SU_MON:
		norm = FILTER_ALL
	if _filter_mode == norm and not _nodes.is_empty():
		return
	_filter_mode = norm
	_hover_idx = -1
	_rebuild_layout()


## Returns the active lineage filter mode (`"all"`, `"blood"`, or `"su_mon"`).
func get_filter_mode() -> String:
	return _filter_mode


## Returns the number of rendered clickable nodes (including the subject).
func get_node_count() -> int:
	return _nodes.size()


## Returns lightweight inspection descriptors `[{id, name, role, rect, alive, is_subject}]` for tests.
func get_node_descriptors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for nd in _nodes:
		out.append({
			"id": str(nd["id"]),
			"name": str(nd["name"]),
			"role": str(nd["role_key"]),
			"rect": nd["rect"] as Rect2,
			"medallion_rect": nd["medallion_rect"] as Rect2,
			"alive": bool(nd["alive"]),
			"is_subject": bool(nd["is_subject"]),
			"branch": str(nd["branch"]),
			"sex": str(nd.get("sex", "")),
			"portrait_key": str(nd.get("portrait_key", "")),
			"has_real_portrait": bool(nd.get("has_real_portrait", false)),
		})
	return out


## Returns the clickable bounding rect for person [param pid], or an empty [Rect2] if absent.
func get_node_rect(pid: String) -> Rect2:
	for nd in _nodes:
		if str(nd["id"]) == pid:
			return nd["rect"] as Rect2
	return Rect2()


## Returns rendered `+N` overflow badge descriptors `[{row_key, count, label, rect}]` for tests.
func get_overflow_badges() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ob in _overflow_badges:
		out.append(ob.duplicate(true))
	return out


## Returns the cached solid and dashed edge line-segment counts (for tests verifying parentage edges).
func get_edge_segments() -> Dictionary:
	return {
		"solid": _solid_edges.duplicate(),
		"dashed": _dashed_edges.duplicate(),
	}


## Programmatically clicks at local point [param pos] (useful for tests); returns true if a node fired.
func click_at(pos: Vector2) -> bool:
	var idx: int = _hit_node(pos)
	if idx >= 0 and idx < _nodes.size():
		var pid: String = str(_nodes[idx]["id"])
		if pid != "":
			person_clicked.emit(pid)
			return true
	return false


func _on_resized() -> void:
	_rebuild_layout()


func _ensure_textures() -> void:
	if _tex_default_char == null:
		_tex_default_char = _load_ui_tex("win_character")
	if _tex_kin == null:
		_tex_kin = _load_ui_tex("tie_kin")
	if _tex_master == null:
		_tex_master = _load_ui_tex("tie_master")
	if _tex_disciple == null:
		_tex_disciple = _load_ui_tex("tie_disciple")
	if _tex_memorial == null:
		_tex_memorial = _load_ui_tex("badge_memorial_tablet")


static func _load_ui_tex(sym_id: String) -> Texture2D:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		return t
	var p: String = "res://assets/icons/ui/%s.png" % sym_id
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _gl(record_id: String, fallback: String, params: Dictionary = {}, field: String = "name") -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data("grand_sim_ledger", record_id, field)
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


func _role_label(role_key: String) -> String:
	match role_key:
		"subject":
			return _gl("bio_role_subject", "Subject")
		"grandparent":
			return _gl("bio_role_grandparent", "Grandparent")
		"parent":
			return _gl("bio_role_parent", "Parent")
		"sibling":
			return _gl("bio_role_sibling", "Sibling")
		"child":
			return _gl("bio_role_child", "Child")
		"grandchild":
			return _gl("bio_role_grandchild", "Grandchild")
		"grandmaster":
			return _gl("bio_role_grandmaster", "Grandmaster")
		"master":
			return _gl("bio_role_master", "Master")
		"disciple":
			return _gl("bio_role_disciple", "Disciple")
		"granddisciple":
			return _gl("bio_role_granddisciple", "Granddisciple")
	return role_key.capitalize()


static func _append_dashed_line(out: PackedVector2Array, a: Vector2, b: Vector2, dash: float = 6.0, gap: float = 4.0) -> void:
	var dist: float = a.distance_to(b)
	if dist <= 0.5:
		return
	var dir: Vector2 = (b - a) / dist
	var step: float = dash + gap
	var t: float = 0.0
	while t < dist:
		out.append(a + dir * t)
		out.append(a + dir * minf(dist, t + dash))
		t += step


func _rebuild_layout() -> void:
	_ensure_textures()
	_nodes.clear()
	_used_portrait_keys.clear()
	_overflow_badges.clear()
	_solid_edges = PackedVector2Array()
	_dashed_edges = PackedVector2Array()
	_row_headers.clear()
	_empty_text = _gl("bio_lineage_empty", "No blood or master-disciple lineage recorded yet.")

	var subj_v: Variant = _tree_dto.get("subject", null)
	var subj: Dictionary = subj_v as Dictionary if subj_v is Dictionary else {}
	var blood: Dictionary = _tree_dto.get("blood", {}) as Dictionary if _tree_dto.get("blood") is Dictionary else {}
	var sumon: Dictionary = _tree_dto.get("su_mon", {}) as Dictionary if _tree_dto.get("su_mon") is Dictionary else {}

	var show_blood: bool = _filter_mode != FILTER_SU_MON
	var show_sumon: bool = _filter_mode != FILTER_BLOOD

	var subj_id: String = str(subj.get("id", "")).strip_edges()
	# Reserve the subject's exact portrait key first so earlier relative rows never steal or collide with it.
	if subj_id != "":
		var s_pf_v: Variant = subj.get("portrait_fields", subj.get("portrait", null))
		var s_pf_d: Dictionary = (
			(s_pf_v as Dictionary).duplicate(false)
			if (s_pf_v is Dictionary and not (s_pf_v as Dictionary).is_empty())
			else _synthesize_portrait_fields(subj, "subject", subj_id, str(subj.get("name", subj_id)), bool(subj.get("alive", true)), clampi(int(subj.get("realm_index", 0)), 0, REALM_RING_COLORS.size() - 1), str(subj.get("sect_name", "")))
		)
		if str(s_pf_d.get("id", "")).strip_edges() == "":
			s_pf_d["id"] = subj_id
		var s_pkey: String = PortraitPicker.key_for(s_pf_d)
		if s_pkey == "" and str(s_pf_d.get("cast", "")).strip_edges() != "":
			var s_pf_fb: Dictionary = s_pf_d.duplicate(false)
			s_pf_fb["cast"] = ""
			s_pkey = PortraitPicker.key_for(s_pf_fb)
		if s_pkey != "":
			_used_portrait_keys[s_pkey] = true

	# Collect blood & su_mon branches separately first so 6+ children NEVER starve disciples (and vice versa),
	# while accurately counting hidden overflow for crisp `+N` row badges.
	var top_blood_all: Array[Dictionary] = []
	var top_sumon_all: Array[Dictionary] = []
	var mid_left_all: Array[Dictionary] = []
	var mid_right_all: Array[Dictionary] = []
	var bot_blood_all: Array[Dictionary] = []
	var bot_sumon_all: Array[Dictionary] = []
	var ext_blood_all: Array[Dictionary] = []
	var ext_sumon_all: Array[Dictionary] = []

	var seen_top: Dictionary = {}
	var seen_mid: Dictionary = {}
	var seen_bot: Dictionary = {}
	var seen_ext: Dictionary = {}

	if show_blood:
		for raw_gp in Array(blood.get("grandparents", [])):
			_collect_unique_uncapped(top_blood_all, seen_top, raw_gp, "grandparent", "blood", subj_id)
		for raw_p in Array(blood.get("parents", [])):
			_collect_unique_uncapped(mid_left_all, seen_mid, raw_p, "parent", "blood", subj_id)
		for raw_c in Array(blood.get("children", [])):
			_collect_unique_uncapped(bot_blood_all, seen_bot, raw_c, "child", "blood", subj_id)
		for raw_gc in Array(blood.get("grandchildren", [])):
			_collect_unique_uncapped(ext_blood_all, seen_ext, raw_gc, "grandchild", "blood", subj_id)
	if show_sumon:
		for raw_gm in Array(sumon.get("grandmasters", [])):
			_collect_unique_uncapped(top_sumon_all, seen_top, raw_gm, "grandmaster", "su_mon", subj_id)
		for raw_m in Array(sumon.get("masters", [])):
			_collect_unique_uncapped(mid_right_all, seen_mid, raw_m, "master", "su_mon", subj_id)
		for raw_d in Array(sumon.get("disciples", [])):
			_collect_unique_uncapped(bot_sumon_all, seen_bot, raw_d, "disciple", "su_mon", subj_id)
		for raw_gd in Array(sumon.get("granddisciples", [])):
			_collect_unique_uncapped(ext_sumon_all, seen_ext, raw_gd, "granddisciple", "su_mon", subj_id)

	var top_pack: Dictionary = _merge_balanced_pair(top_blood_all, top_sumon_all, 3, 3, 6)
	var top_items: Array[Dictionary] = top_pack["items"] as Array[Dictionary]
	var top_overflow: int = int(top_pack["overflow"])

	var mid_left_cap: int = 3 if not mid_right_all.is_empty() else 4
	var mid_right_cap: int = 3 if not mid_left_all.is_empty() else 4
	var mid_left_items: Array[Dictionary] = mid_left_all.slice(0, mini(mid_left_all.size(), mid_left_cap))
	var mid_right_items: Array[Dictionary] = mid_right_all.slice(0, mini(mid_right_all.size(), mid_right_cap))
	var mid_overflow: int = maxi(0, mid_left_all.size() - mid_left_items.size()) + maxi(0, mid_right_all.size() - mid_right_items.size())

	# Children & Disciples: up to 4 children + up to 3 disciples when both exist (total <= 7; single side up to 6).
	var bot_pack: Dictionary = _merge_balanced_pair(bot_blood_all, bot_sumon_all, 4, 3, 6)
	var bot_items: Array[Dictionary] = bot_pack["items"] as Array[Dictionary]
	var bot_overflow: int = int(bot_pack["overflow"])

	var ext_pack: Dictionary = _merge_balanced_pair(ext_blood_all, ext_sumon_all, 4, 3, 6)
	var ext_items: Array[Dictionary] = ext_pack["items"] as Array[Dictionary]
	var ext_overflow: int = int(ext_pack["overflow"])

	var has_relatives: bool = not (
		top_items.is_empty()
		and mid_left_items.is_empty()
		and mid_right_items.is_empty()
		and bot_items.is_empty()
		and ext_items.is_empty()
	)
	if subj_id == "" and not has_relatives:
		custom_minimum_size = Vector2(320.0, 96.0)
		queue_redraw()
		return

	# Build ordered rows:
	# Row 0 (Top): Grandparents / Grandmasters (only when present)
	# Row 1 (Anc): Parents & Masters strictly ABOVE the Subject root node (only when present)
	# Row 2 (Mid): Subject highlighted cleanly on its own root row
	# Row 3 (Bot): Children & Disciples
	# Optional Row 4 (Ext): Grandchildren & Granddisciples (only when present)
	var rows_spec: Array[Dictionary] = []
	if not top_items.is_empty():
		rows_spec.append({
			"key": "top",
			"label": _gl("bio_lineage_row_top", "Grandparents & Grandmasters"),
			"items": top_items,
			"overflow": top_overflow,
		})

	var anc_items: Array[Dictionary] = []
	for it in mid_left_items:
		anc_items.append(it)
	for it2 in mid_right_items:
		anc_items.append(it2)
	if not anc_items.is_empty():
		rows_spec.append({
			"key": "anc",
			"label": _gl("bio_lineage_row_anc", "Parents & Masters"),
			"items": anc_items,
			"overflow": mid_overflow,
		})

	var mid_items: Array[Dictionary] = []
	if subj_id != "":
		var s_entry: Dictionary = _make_node_entry(subj, "subject", "subject", true)
		mid_items.append(s_entry)
	rows_spec.append({
		"key": "mid",
		"label": _gl("bio_lineage_row_mid", "Subject"),
		"items": mid_items,
		"overflow": 0,
	})

	if not bot_items.is_empty():
		rows_spec.append({
			"key": "bot",
			"label": _gl("bio_lineage_row_bot", "Children & Disciples"),
			"items": bot_items,
			"overflow": bot_overflow,
		})
	if not ext_items.is_empty():
		rows_spec.append({
			"key": "ext",
			"label": _gl("bio_lineage_row_ext", "Grandchildren & Granddisciples"),
			"items": ext_items,
			"overflow": ext_overflow,
		})

	var avail_w: float = maxf(size.x, custom_minimum_size.x)
	var total_h: float = TOP_PAD + float(rows_spec.size()) * ROW_STRIDE + BOTTOM_PAD
	if not is_equal_approx(custom_minimum_size.y, total_h):
		custom_minimum_size = Vector2(320.0, total_h)

	var pad_x: float = 12.0
	var inner_w: float = maxf(180.0, avail_w - pad_x * 2.0)
	var row_nodes_by_key: Dictionary = {}

	for ri in rows_spec.size():
		var rspec: Dictionary = rows_spec[ri]
		var rkey: String = str(rspec["key"])
		var r_top: float = TOP_PAD + float(ri) * ROW_STRIDE
		var ov_cnt: int = int(rspec.get("overflow", 0))
		_row_headers.append({
			"y": r_top + 10.0,
			"band_rect": Rect2(6.0, r_top - 4.0, avail_w - 12.0, ROW_STRIDE - 8.0),
			"label": str(rspec["label"]),
		})
		var items: Array = rspec["items"] as Array
		var cnt: int = items.size()
		var placed_indices: Array[int] = []
		if cnt > 0:
			var gap: float = 6.0 if cnt >= 6 else 8.0
			var badge_reserve: float = (OVERFLOW_BADGE_W + gap) if ov_cnt > 0 else 0.0
			var row_budget_w: float = maxf(140.0, inner_w - badge_reserve)
			var node_w: float = clampf((row_budget_w - gap * float(cnt - 1)) / float(cnt), MIN_NODE_W, MAX_NODE_W)
			var total_row_w: float = node_w * float(cnt) + gap * float(cnt - 1) + badge_reserve
			var start_x: float = pad_x + maxf(0.0, (inner_w - total_row_w) * 0.5)
			var node_y: float = r_top + 16.0
			for ci in cnt:
				var nd: Dictionary = (items[ci] as Dictionary).duplicate(false)
				var nx: float = start_x + float(ci) * (node_w + gap)
				var rect := Rect2(nx, node_y, node_w, NODE_H)
				var med_x: float = nx + (node_w - MEDALLION_PX) * 0.5
				var med_rect := Rect2(med_x, node_y + 3.0, MEDALLION_PX, MEDALLION_PX)
				nd["rect"] = rect
				nd["medallion_rect"] = med_rect
				nd["center_top"] = Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y)
				nd["center_bot"] = Vector2(rect.position.x + rect.size.x * 0.5, rect.end.y)
				nd["center_left"] = Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5)
				nd["center_right"] = Vector2(rect.end.x, rect.position.y + rect.size.y * 0.5)
				nd["short_name"] = _fit_name(str(nd["name"]), node_w - 8.0)
				var idx_out: int = _nodes.size()
				_nodes.append(nd)
				placed_indices.append(idx_out)
			if ov_cnt > 0:
				var bx: float = start_x + float(cnt) * (node_w + gap)
				var by: float = node_y + (NODE_H - OVERFLOW_BADGE_H) * 0.5
				_overflow_badges.append({
					"row_key": rkey,
					"count": ov_cnt,
					"label": "+%d" % ov_cnt,
					"rect": Rect2(bx, by, OVERFLOW_BADGE_W, OVERFLOW_BADGE_H),
				})
		row_nodes_by_key[rkey] = placed_indices

	# Compute Subject index and edges across generations
	var subj_node_idx: int = -1
	for i in _nodes.size():
		if bool(_nodes[i]["is_subject"]):
			subj_node_idx = i
			break

	var top_idxs: Array = row_nodes_by_key.get("top", [])
	var anc_idxs: Array = row_nodes_by_key.get("anc", [])
	var bot_idxs: Array = row_nodes_by_key.get("bot", [])
	var ext_idxs: Array = row_nodes_by_key.get("ext", [])

	# Connect Top (Grandparents/Grandmasters) -> matching Ancestors (Parents/Masters) or Subject
	var parent_idxs: Array[int] = []
	var master_idxs: Array[int] = []
	for ai in anc_idxs:
		var a_nd: Dictionary = _nodes[int(ai)]
		var rk: String = str(a_nd["role_key"])
		if rk == "parent":
			parent_idxs.append(int(ai))
		elif rk == "master":
			master_idxs.append(int(ai))

	for ti in top_idxs:
		var t_nd: Dictionary = _nodes[int(ti)]
		var tid: String = str(t_nd["id"])
		var is_sm: bool = str(t_nd["branch"]) == "su_mon"
		var pool: Array[int] = master_idxs if is_sm else parent_idxs
		var targets: Array[int] = []
		var any_pool_has_links: bool = false
		for pi_cand in pool:
			var cand_nd: Dictionary = _nodes[pi_cand]
			var cand_links: Array = (
				cand_nd.get("master_ids", []) as Array if is_sm else cand_nd.get("parent_ids", []) as Array
			)
			if not cand_links.is_empty():
				any_pool_has_links = true
				if cand_links.has(tid):
					targets.append(pi_cand)
		if targets.is_empty() and not any_pool_has_links:
			targets = pool.duplicate()
		if targets.is_empty() and pool.is_empty() and subj_node_idx >= 0:
			targets = [subj_node_idx]
		for tgt_i in targets:
			_add_stepped_edge(t_nd["center_bot"] as Vector2, _nodes[tgt_i]["center_top"] as Vector2, is_sm)

	# Connect Parents / Masters (strictly above) -> Subject
	if subj_node_idx >= 0:
		var s_nd: Dictionary = _nodes[subj_node_idx]
		for pi in parent_idxs:
			var p_nd: Dictionary = _nodes[pi]
			_add_stepped_edge(p_nd["center_bot"] as Vector2, s_nd["center_top"] as Vector2, false)
		for mi2 in master_idxs:
			var m_nd2: Dictionary = _nodes[mi2]
			_add_stepped_edge(m_nd2["center_bot"] as Vector2, s_nd["center_top"] as Vector2, true)

		# Connect Subject -> Bottom (Children / Disciples)
		for bi in bot_idxs:
			var b_nd: Dictionary = _nodes[int(bi)]
			var is_sm_b: bool = str(b_nd["branch"]) == "su_mon"
			_add_stepped_edge(s_nd["center_bot"] as Vector2, b_nd["center_top"] as Vector2, is_sm_b)

	# Connect Bottom -> Extended (Grandchildren / Granddisciples) strictly using real parent_id / master_id!
	if not ext_idxs.is_empty():
		var child_idxs: Array[int] = []
		var disc_idxs: Array[int] = []
		var bot_idx_by_id: Dictionary = {}
		for bi2 in bot_idxs:
			var b_i: int = int(bi2)
			var b_nd2: Dictionary = _nodes[b_i]
			bot_idx_by_id[str(b_nd2["id"])] = b_i
			if str(b_nd2["branch"]) == "su_mon":
				disc_idxs.append(b_i)
			else:
				child_idxs.append(b_i)
		for ei in ext_idxs:
			var e_nd: Dictionary = _nodes[int(ei)]
			var is_sm_e: bool = str(e_nd["branch"]) == "su_mon"
			var src_list: Array[int] = disc_idxs if is_sm_e else child_idxs
			var link_ids: Array = (
				e_nd.get("master_ids", []) as Array if is_sm_e else e_nd.get("parent_ids", []) as Array
			)
			var matched_srcs: Array[int] = []
			for lid in link_ids:
				var lid_s: String = str(lid).strip_edges()
				if lid_s != "" and bot_idx_by_id.has(lid_s):
					var m_idx: int = int(bot_idx_by_id[lid_s])
					if not matched_srcs.has(m_idx):
						matched_srcs.append(m_idx)
			if not matched_srcs.is_empty():
				for m_src in matched_srcs:
					_add_stepped_edge(_nodes[m_src]["center_bot"] as Vector2, e_nd["center_top"] as Vector2, is_sm_e)
			elif link_ids.is_empty():
				# Legacy DTO without parent_id/master_id: only connect when unambiguous (single child/disciple);
				# never draw a false parentage line to child 0 when multiple children exist!
				if src_list.size() == 1:
					_add_stepped_edge(_nodes[src_list[0]]["center_bot"] as Vector2, e_nd["center_top"] as Vector2, is_sm_e)
				elif src_list.is_empty() and subj_node_idx >= 0:
					_add_stepped_edge(_nodes[subj_node_idx]["center_bot"] as Vector2, e_nd["center_top"] as Vector2, true)

	queue_redraw()


static func _merge_balanced_pair(
	primary_all: Array[Dictionary],
	secondary_all: Array[Dictionary],
	primary_shared_cap: int,
	secondary_shared_cap: int,
	single_side_cap: int
) -> Dictionary:
	var out: Array[Dictionary] = []
	var overflow: int = 0
	if secondary_all.is_empty():
		var lim_p: int = mini(primary_all.size(), single_side_cap)
		out = primary_all.slice(0, lim_p)
		overflow = maxi(0, primary_all.size() - lim_p)
	elif primary_all.is_empty():
		var lim_s: int = mini(secondary_all.size(), single_side_cap)
		out = secondary_all.slice(0, lim_s)
		overflow = maxi(0, secondary_all.size() - lim_s)
	else:
		var total_cap: int = primary_shared_cap + secondary_shared_cap
		var take_s: int = mini(secondary_all.size(), secondary_shared_cap)
		var take_p: int = mini(primary_all.size(), maxi(primary_shared_cap, total_cap - take_s))
		# Re-check if secondary can use leftover slots when primary has fewer than primary_shared_cap
		take_s = mini(secondary_all.size(), maxi(secondary_shared_cap, total_cap - take_p))
		for i in take_p:
			out.append(primary_all[i])
		for j in take_s:
			out.append(secondary_all[j])
		overflow = maxi(0, primary_all.size() - take_p) + maxi(0, secondary_all.size() - take_s)
	return {"items": out, "overflow": overflow}


func _collect_unique_uncapped(
	out: Array[Dictionary],
	seen: Dictionary,
	raw_nd: Variant,
	role_key: String,
	branch: String,
	subj_id: String
) -> void:
	if not (raw_nd is Dictionary):
		return
	var nd: Dictionary = raw_nd as Dictionary
	var nid: String = str(nd.get("id", "")).strip_edges()
	if nid == "" or nid == subj_id or seen.has(nid):
		return
	seen[nid] = true
	out.append(_make_node_entry(nd, role_key, branch, false))


func _add_stepped_edge(a: Vector2, b: Vector2, dashed: bool) -> void:
	var mid_y: float = 0.5 * (a.y + b.y)
	var p1 := Vector2(a.x, mid_y)
	var p2 := Vector2(b.x, mid_y)
	if dashed:
		_append_dashed_line(_dashed_edges, a, p1)
		_append_dashed_line(_dashed_edges, p1, p2)
		_append_dashed_line(_dashed_edges, p2, b)
	else:
		_solid_edges.append(a)
		_solid_edges.append(p1)
		_solid_edges.append(p1)
		_solid_edges.append(p2)
		_solid_edges.append(p2)
		_solid_edges.append(b)


func _collect_unique(
	out: Array[Dictionary],
	seen: Dictionary,
	raw_nd: Variant,
	role_key: String,
	branch: String,
	subj_id: String,
	cap: int
) -> void:
	if out.size() >= cap or not (raw_nd is Dictionary):
		return
	var nd: Dictionary = raw_nd as Dictionary
	var nid: String = str(nd.get("id", "")).strip_edges()
	if nid == "" or nid == subj_id or seen.has(nid):
		return
	seen[nid] = true
	out.append(_make_node_entry(nd, role_key, branch, false))


func _make_node_entry(nd: Dictionary, role_key: String, branch: String, is_subject: bool) -> Dictionary:
	var nid: String = str(nd.get("id", "")).strip_edges()
	var nm: String = str(nd.get("name", nid)).strip_edges()
	var alive: bool = bool(nd.get("alive", true))
	var r_idx: int = clampi(int(nd.get("realm_index", 0)), 0, REALM_RING_COLORS.size() - 1)
	var r_lbl: String = str(nd.get("realm_label", "")).strip_edges()
	var s_nm: String = str(nd.get("sect_name", "")).strip_edges()

	var resolved_p: Dictionary = _resolve_node_portrait_info(nd, role_key, nid, nm, alive, r_idx, s_nm)
	var portrait_tex: Texture2D = resolved_p.get("texture", null) as Texture2D
	var portrait_key: String = str(resolved_p.get("key", ""))
	var resolved_sex: String = str(resolved_p.get("sex", ""))
	var has_real_portrait: bool = portrait_tex != null and portrait_tex != _tex_default_char
	if portrait_tex == null:
		portrait_tex = _tex_default_char

	var pip_tex: Texture2D = null
	if branch == "su_mon":
		pip_tex = _tex_master if role_key in ["master", "grandmaster"] else _tex_disciple
	elif branch == "blood":
		pip_tex = _tex_kin

	var parent_ids: Array[String] = []
	for pk in ["parent_id", "co_parent_id", "via_id", "link_parent_id"]:
		var pv_s: String = str(nd.get(pk, "")).strip_edges()
		if pv_s != "" and not parent_ids.has(pv_s):
			parent_ids.append(pv_s)
	if nd.get("parent_ids") is Array:
		for rp in nd["parent_ids"] as Array:
			var rp_s: String = str(rp).strip_edges()
			if rp_s != "" and not parent_ids.has(rp_s):
				parent_ids.append(rp_s)

	var master_ids: Array[String] = []
	for mk in ["master_id", "via_id", "link_master_id"]:
		var mv_s: String = str(nd.get(mk, "")).strip_edges()
		if mv_s != "" and not master_ids.has(mv_s):
			master_ids.append(mv_s)
	if nd.get("master_ids") is Array:
		for rm in nd["master_ids"] as Array:
			var rm_s: String = str(rm).strip_edges()
			if rm_s != "" and not master_ids.has(rm_s):
				master_ids.append(rm_s)

	return {
		"id": nid,
		"name": nm,
		"short_name": nm,
		"role_key": role_key,
		"role_label": _role_label(role_key),
		"branch": branch,
		"is_subject": is_subject,
		"alive": alive,
		"realm_index": r_idx,
		"realm_label": r_lbl,
		"sect_name": s_nm,
		"parent_ids": parent_ids,
		"master_ids": master_ids,
		"ring_color": REALM_RING_COLORS[r_idx],
		"sex": resolved_sex,
		"portrait_key": portrait_key,
		"portrait_tex": portrait_tex,
		"has_real_portrait": has_real_portrait,
		"pip_tex": pip_tex,
		"rect": Rect2(),
		"medallion_rect": Rect2(),
	}


func _resolve_node_portrait(
	nd: Dictionary,
	role_key: String,
	nid: String,
	nm: String,
	alive: bool,
	r_idx: int,
	sect_name: String
) -> Texture2D:
	var info: Dictionary = _resolve_node_portrait_info(nd, role_key, nid, nm, alive, r_idx, sect_name)
	return info.get("texture", null) as Texture2D


func _resolve_node_portrait_info(
	nd: Dictionary,
	role_key: String,
	nid: String,
	nm: String,
	alive: bool,
	r_idx: int,
	sect_name: String
) -> Dictionary:
	var ptex: Texture2D = null
	var pkey: String = ""
	var synth_pf: Dictionary = _synthesize_portrait_fields(nd, role_key, nid, nm, alive, r_idx, sect_name)
	var resolved_sex: String = str(synth_pf.get("sex", "m"))
	var pf_v: Variant = nd.get("portrait_fields", nd.get("portrait", null))
	if pf_v is Dictionary and not (pf_v as Dictionary).is_empty():
		var pf_d: Dictionary = (pf_v as Dictionary).duplicate(false)
		var explicit_cast: String = str(pf_d.get("cast", "")).strip_edges()
		if str(pf_d.get("id", "")).strip_edges() == "" and nid != "":
			pf_d["id"] = nid
		if str(pf_d.get("sex", "")).strip_edges() != "":
			pf_d["sex"] = _normalize_sex_token(str(pf_d.get("sex", "")), resolved_sex)
			resolved_sex = str(pf_d["sex"])
		if explicit_cast != "":
			pkey = PortraitPicker.key_for(pf_d)
			if pkey != "":
				ptex = PortraitPicker.texture_for(pf_d)
				if ptex != null:
					_used_portrait_keys[pkey] = true
					return {"texture": Illustrated._square(ptex), "key": pkey, "sex": resolved_sex}
			# Match CharacterWindow.resolve_header_portrait_texture cast-missing fallback cleanly.
			var pf_fb: Dictionary = pf_d.duplicate(false)
			pf_fb["cast"] = ""
			pkey = PortraitPicker.key_for(pf_fb)
			if pkey != "":
				ptex = PortraitPicker.texture_for(pf_fb)
				if ptex != null:
					_used_portrait_keys[pkey] = true
					return {"texture": Illustrated._square(ptex), "key": pkey, "sex": resolved_sex}
		# When real PortraitPicker fields are present, match CharacterWindow / PortraitPicker 1:1
		# instead of scrambling sex/look/dress/id across lineage nodes.
		var has_real_pf: bool = (
			str(pf_d.get("sex", "")).strip_edges() != ""
			and str(pf_d.get("look", "")).strip_edges() != ""
			and (str(pf_d.get("dress", "")).strip_edges() != "" or pf_d.has("realm") or pf_d.has("age"))
		)
		if has_real_pf:
			pkey = PortraitPicker.key_for(pf_d)
			if pkey != "" and (role_key == "subject" or not _used_portrait_keys.has(pkey)):
				ptex = PortraitPicker.texture_for(pf_d)
				if ptex != null:
					_used_portrait_keys[pkey] = true
					return {"texture": Illustrated._square(ptex), "key": pkey, "sex": resolved_sex}
			if role_key != "subject" and pkey != "":
				var pf_base: Dictionary = pf_d.duplicate(false)
				pf_base["sex"] = _normalize_sex_token(str(pf_d.get("sex", "")), resolved_sex)
				pf_base["tier"] = str(pf_d.get("tier", synth_pf.get("tier", "low"))).strip_edges().to_lower()
				pf_base["look"] = str(pf_d.get("look", synth_pf.get("look", "prime"))).strip_edges().to_lower()
				pf_base["dress"] = str(pf_d.get("dress", synth_pf.get("dress", "loose"))).strip_edges().to_lower()
				var varied_pf: Dictionary = _pick_varied_portrait_fields(pf_base, role_key, nid)
				var vkey: String = PortraitPicker.key_for(varied_pf)
				var vtex: Texture2D = PortraitPicker.texture_for(varied_pf)
				if vtex != null:
					if vkey != "":
						_used_portrait_keys[vkey] = true
					return {"texture": Illustrated._square(vtex), "key": vkey, "sex": str(pf_base["sex"])}
		# For partial generic dicts, preserve stored sex/tier/look while synthesizing missing fields.
		if str(pf_d.get("sex", "")).strip_edges() != "":
			synth_pf["sex"] = _normalize_sex_token(str(pf_d.get("sex", "")), resolved_sex)
			resolved_sex = str(synth_pf["sex"])
		if str(pf_d.get("tier", "")).strip_edges() != "":
			synth_pf["tier"] = str(pf_d.get("tier", "")).strip_edges().to_lower()
		if str(pf_d.get("look", "")).strip_edges() != "":
			synth_pf["look"] = str(pf_d.get("look", "")).strip_edges().to_lower()

	# Try explicit cast from top-level node DTO first if present.
	if str(synth_pf.get("cast", "")).strip_edges() != "":
		pkey = PortraitPicker.key_for(synth_pf)
		if pkey != "":
			ptex = PortraitPicker.texture_for(synth_pf)
			if ptex != null:
				_used_portrait_keys[pkey] = true
				return {"texture": Illustrated._square(ptex), "key": pkey, "sex": resolved_sex}
		synth_pf["cast"] = ""

	# Never scramble the subject portrait away from the CharacterWindow header portrait.
	if role_key == "subject":
		pkey = PortraitPicker.key_for(synth_pf)
		ptex = PortraitPicker.texture_for(synth_pf)
		if ptex != null:
			if pkey != "":
				_used_portrait_keys[pkey] = true
			return {"texture": Illustrated._square(ptex), "key": pkey, "sex": resolved_sex}

	# Pick a deterministic varied portrait within the character's exact real sex & realm tier,
	# avoiding duplicate clones across relatives lacking full portrait_fields.
	var picked_pf: Dictionary = _pick_varied_portrait_fields(synth_pf, role_key, nid)
	pkey = PortraitPicker.key_for(picked_pf)
	ptex = PortraitPicker.texture_for(picked_pf)
	if ptex != null:
		if pkey != "":
			_used_portrait_keys[pkey] = true
		return {"texture": Illustrated._square(ptex), "key": pkey, "sex": resolved_sex}
	return {"texture": null, "key": "", "sex": resolved_sex}


func _pick_varied_portrait_fields(base_pf: Dictionary, role_key: String, nid: String) -> Dictionary:
	var base_key: String = PortraitPicker.key_for(base_pf)
	if base_key != "" and not _used_portrait_keys.has(base_key):
		return base_pf

	var sex_s: String = str(base_pf.get("sex", "m"))
	var tier_s: String = str(base_pf.get("tier", "low"))
	var base_look: String = str(base_pf.get("look", "prime"))
	var base_dress: String = str(base_pf.get("dress", "loose"))
	var seed_h: int = absi(RngUtils.stable_hash("%s:%s:%s:lineage_var" % [nid, role_key, base_dress]))

	# Order looks starting from the character's age-appropriate look, then adjacent plausible looks.
	var look_order: Array[String] = [base_look]
	if base_look == "youth":
		look_order.append("prime")
		look_order.append("elder")
	elif base_look == "elder":
		look_order.append("prime")
		look_order.append("youth")
	else:
		if (seed_h % 2) == 0:
			look_order.append("youth")
			look_order.append("elder")
		else:
			look_order.append("elder")
			look_order.append("youth")

	# Rotate dress pool deterministically from nid hash so siblings/children diverge cleanly within sex & tier.
	var pool_n: int = _VARIETY_DRESS_POOL.size()
	var start_d: int = seed_h % pool_n
	var dress_order: Array[String] = [base_dress]
	for step in pool_n:
		var cand_d: String = _VARIETY_DRESS_POOL[(start_d + step) % pool_n]
		if not dress_order.has(cand_d):
			dress_order.append(cand_d)

	# Pass 1: Keep exact sex, tier, and base look first; try variant salts + rotated dresses.
	# Pass 2: Allow adjacent age-bucket looks within exact sex & tier if all same-look slots are taken.
	for cand_look in look_order:
		for cand_dress in dress_order:
			for variant_salt in 3:
				var cand: Dictionary = base_pf.duplicate(false)
				cand["cast"] = ""
				cand["sex"] = sex_s
				cand["tier"] = tier_s
				cand["look"] = cand_look
				cand["dress"] = cand_dress
				cand["id"] = "%s#v%d" % [nid, (seed_h + variant_salt) % 7] if variant_salt > 0 else nid
				var ckey: String = PortraitPicker.key_for(cand)
				if ckey != "" and not _used_portrait_keys.has(ckey):
					return cand
	return base_pf


static func _normalize_sex_token(raw_val: String, fallback: String = "") -> String:
	var low: String = TextNorm.fold(raw_val)
	if low in ["f", "female", "nu", "woman", "girl"]:
		return "f"
	if low in ["m", "male", "nam", "man", "boy"]:
		return "m"
	return fallback


static func _synthesize_portrait_fields(
	nd: Dictionary,
	role_key: String,
	nid: String,
	nm: String,
	alive: bool,
	r_idx: int,
	sect_name: String
) -> Dictionary:
	var pf_nested: Dictionary = (
		nd.get("portrait_fields", nd.get("portrait", {})) as Dictionary
		if (nd.get("portrait_fields", nd.get("portrait", null)) is Dictionary)
		else {}
	)
	var cast_k: String = str(nd.get("cast_key", nd.get("cast", pf_nested.get("cast", "")))).strip_edges()
	var eff_realm: int = int(nd.get("realm_index", nd.get("realm", r_idx)))
	var archetype_s: String = TextNorm.fold(str(nd.get("archetype", nd.get("role", role_key))))

	# 1. Strictly prefer real stored sex/gender from node DTO or nested portrait fields.
	var sex_s: String = _normalize_sex_token(str(nd.get("sex", "")))
	if sex_s == "":
		sex_s = _normalize_sex_token(str(nd.get("gender", "")))
	if sex_s == "":
		sex_s = _normalize_sex_token(str(pf_nested.get("sex", pf_nested.get("gender", ""))))
	if sex_s == "":
		var folded_nm: String = TextNorm.fold(nm)
		var tokens: PackedStringArray = folded_nm.split(" ", false)
		var inferred_f: bool = false
		for ti in range(1, tokens.size()):
			if _FEMALE_GIVEN_HINTS.has(tokens[ti]):
				inferred_f = true
				break
		if inferred_f:
			sex_s = "f"
		else:
			sex_s = "m" if (absi(RngUtils.stable_hash(nid + ":lineage_sex")) % 2 == 0) else "f"

	# 2. Age bucket / look: prefer stored look/age_bucket/age, else vary plausibly by role & id hash.
	var look_s: String = str(nd.get("look", nd.get("age_bucket", pf_nested.get("look", "")))).strip_edges().to_lower()
	if look_s != "youth" and look_s != "prime" and look_s != "elder":
		var aged_old_b: bool = bool(nd.get("aged_old", pf_nested.get("aged_old", false)))
		var lfrac: float = float(nd.get("lifespan_frac", pf_nested.get("lifespan_frac", 0.0)))
		if aged_old_b or lfrac >= 0.92:
			look_s = "elder"
		elif nd.has("age"):
			var age_v: float = float(nd.get("age", 30.0))
			look_s = "youth" if age_v < 24.0 else ("elder" if age_v >= 160.0 and eff_realm <= 1 else "prime")
		else:
			var look_h: int = absi(RngUtils.stable_hash("%s:%s:lineage_look" % [nid, role_key]))
			match role_key:
				"grandparent", "grandmaster":
					look_s = "elder" if (look_h % 3 != 0) else "prime"
				"grandchild", "granddisciple":
					look_s = "youth" if (look_h % 3 != 0) else "prime"
				"child", "disciple":
					look_s = "youth" if (eff_realm <= 1 and look_h % 2 == 0) else "prime"
				"parent", "master":
					look_s = "elder" if (not alive or eff_realm >= 3 or look_h % 3 == 0) else "prime"
				_:
					look_s = "elder" if (not alive and eff_realm >= 2) else ("youth" if (eff_realm == 0 and look_h % 2 == 0) else "prime")

	# 3. Dress / attire: prefer explicit dress or sect/archetype hint, deterministically diversified across relatives.
	var dress_s: String = str(nd.get("dress", pf_nested.get("dress", ""))).strip_edges().to_lower()
	var explicit_dress: bool = dress_s != ""
	if not explicit_dress:
		var sk_raw: String = str(nd.get("sect_key", nd.get("sect_id", ""))).strip_edges().to_lower()
		var sn_fold: String = TextNorm.fold(sect_name).replace(" ", "_")
		for gk in _GREAT_SECT_DRESS_KEYS:
			if sk_raw == gk or sk_raw.contains(gk) or sn_fold.contains(gk):
				dress_s = str(_GREAT_SECT_DRESS_KEYS[gk])
				break
		if dress_s == "":
			if archetype_s.contains("ma") or archetype_s.contains("demon") or archetype_s.contains("blood"):
				dress_s = "minor_ma"
			elif archetype_s.contains("chinh") or archetype_s.contains("righteous") or archetype_s.contains("sword"):
				dress_s = "minor_chinh"
			elif archetype_s.contains("loose") or archetype_s.contains("hermit") or archetype_s.contains("wander"):
				dress_s = "loose"
			elif sk_raw != "" or sect_name != "":
				var align_s: String = str(nd.get("alignment", "")).strip_edges().to_lower()
				if align_s in ["chinh", "trung", "ma"]:
					dress_s = "minor_" + align_s
				else:
					var minor_pool: Array[String] = ["minor_chinh", "minor_trung", "minor_ma", "loose"]
					dress_s = minor_pool[absi(RngUtils.stable_hash("%s:%s:dress" % [nid, archetype_s])) % minor_pool.size()]
			else:
				var loose_pool: Array[String] = ["loose", "minor_trung", "minor_chinh", "minor_ma"]
				dress_s = loose_pool[absi(RngUtils.stable_hash("%s:%s:dress" % [nid, archetype_s])) % loose_pool.size()]

	var out := {
		"id": nid,
		"cast": cast_k,
		"sex": sex_s,
		"look": look_s,
		"dress": dress_s,
		"tier": "high" if eff_realm >= 2 else "low",
		"alive": alive,
		"realm": eff_realm,
	}
	if nd.has("age"):
		out["age"] = int(nd.get("age", 30))
	if nd.has("lifespan_frac"):
		out["lifespan_frac"] = float(nd.get("lifespan_frac", 0.0))
	if nd.has("aged_old"):
		out["aged_old"] = bool(nd.get("aged_old", false))
	return out


func _fit_name(raw_name: String, max_w: float) -> String:
	var font: Font = get_theme_default_font()
	if font == null or max_w <= 12.0:
		return raw_name.substr(0, 12)
	if font.get_string_size(raw_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x <= max_w:
		return raw_name
	var s: String = raw_name
	while s.length() > 3 and font.get_string_size(s + "...", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x > max_w:
		s = s.substr(0, s.length() - 1)
	return s + "..."


func _draw() -> void:
	if size.x <= 8.0 or size.y <= 8.0:
		return
	var font: Font = get_theme_default_font()

	# Warm parchment backing & subtle frame
	draw_rect(Rect2(Vector2.ZERO, size), PARCHMENT_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Illustrated.SEPIA, 0.8), false, 1.0)

	if _nodes.is_empty():
		if font != null:
			draw_string(
				font,
				Vector2(12.0, size.y * 0.54),
				_empty_text,
				HORIZONTAL_ALIGNMENT_CENTER,
				size.x - 24.0,
				12,
				Color(AXIS_INK, 0.74)
			)
		return

	# Generation row bands & subtle labels
	for rh in _row_headers:
		draw_rect(rh["band_rect"] as Rect2, ROW_BAND_BG, true)
		if font != null:
			draw_string(
				font,
				Vector2(12.0, float(rh["y"])),
				str(rh["label"]),
				HORIZONTAL_ALIGNMENT_LEFT,
				size.x - 24.0,
				10,
				GILT_INK
			)

	# Connector lines (solid ink = Blood, dashed gilt-ink = Master-Disciple)
	if _solid_edges.size() >= 2:
		draw_multiline(_solid_edges, BLOOD_EDGE_COL, 2.0, true)
	if _dashed_edges.size() >= 2:
		draw_multiline(_dashed_edges, SUMON_EDGE_COL, 2.0, true)

	# Render clickable person medallions
	for i in _nodes.size():
		var nd: Dictionary = _nodes[i]
		var rect: Rect2 = nd["rect"] as Rect2
		var med_rect: Rect2 = nd["medallion_rect"] as Rect2
		var alive: bool = bool(nd["alive"])
		var is_subj: bool = bool(nd["is_subject"])
		var is_hov: bool = i == _hover_idx
		var is_foc: bool = has_focus() and i == _focus_idx
		var ring_col: Color = nd["ring_color"] as Color if alive else DEAD_BORDER

		var bg_col: Color = (
			NODE_BG_HOV
			if is_hov
			else (NODE_BG_SUBJECT if is_subj else (NODE_BG if alive else NODE_BG_DEAD))
		)
		draw_rect(rect, bg_col, true)
		var border_col: Color = GILT_INK if is_subj else (AXIS_INK if is_hov else (ring_col if alive else DEAD_BORDER))
		var border_w: float = 2.2 if (is_subj or is_hov) else 1.3
		draw_rect(rect, border_col, false, border_w)
		if is_subj:
			draw_rect(rect.grow(-2.0), Color(GILT_INK, 0.45), false, 1.0)

		# Portrait medallion with realm ring tint (muted wash when deceased)
		draw_rect(med_rect, Color("#332318") if alive else Color("#3E3730"), true)
		var ptex: Texture2D = nd["portrait_tex"] as Texture2D
		if ptex != null:
			var mod_col: Color = Color.WHITE if alive else Color(0.68, 0.65, 0.60, 0.85)
			draw_texture_rect(ptex, med_rect.grow(-2.0), false, mod_col)
		draw_rect(med_rect, ring_col, false, 2.0)

		# Painted micro-pip (relationship kind or memorial tablet when deceased — zero raw Unicode!)
		if not alive and _tex_memorial != null:
			var d_pip := Rect2(med_rect.end.x - 11.0, med_rect.position.y - 1.0, 12.0, 12.0)
			draw_texture_rect(_tex_memorial, d_pip, false)
		elif nd["pip_tex"] != null:
			var r_pip := Rect2(med_rect.end.x - 11.0, med_rect.position.y - 1.0, 12.0, 12.0)
			draw_texture_rect(nd["pip_tex"] as Texture2D, r_pip, false)

		# Name label in dark ink on parchment (R-1)
		if font != null:
			var name_col: Color = AXIS_INK if alive else DEAD_BORDER
			draw_string(
				font,
				Vector2(rect.position.x + 3.0, rect.end.y - 5.0),
				str(nd["short_name"]),
				HORIZONTAL_ALIGNMENT_CENTER,
				rect.size.x - 6.0,
				10,
				name_col
			)

		# Art Bible §7.12 double focus ring on focused node
		if is_foc:
			draw_rect(rect.grow(2.0), Illustrated.BONE, false, 2.0)
			draw_rect(rect.grow(0.5), AXIS_INK, false, 1.0)

	# Crisp `+N` overflow badges when a generation row exceeds its visible cap
	for ob in _overflow_badges:
		var orect: Rect2 = ob["rect"] as Rect2
		draw_rect(orect, NODE_BG_SUBJECT, true)
		draw_rect(orect, GILT_INK, false, 1.4)
		if font != null:
			draw_string(
				font,
				Vector2(orect.position.x + 2.0, orect.position.y + orect.size.y * 0.68),
				str(ob["label"]),
				HORIZONTAL_ALIGNMENT_CENTER,
				orect.size.x - 4.0,
				11,
				GILT_INK
			)

	if has_focus() and _focus_idx < 0:
		draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), Illustrated.BONE, false, 2.0)
		draw_rect(Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0)), AXIS_INK, false, 1.0)


func _hit_node(pos: Vector2) -> int:
	for i in _nodes.size():
		if (_nodes[i]["rect"] as Rect2).has_point(pos):
			return i
	return -1


func _update_hover_tooltip() -> void:
	if _hover_idx < 0 or _hover_idx >= _nodes.size():
		TooltipLayer.set_tip(self, null)
		return
	var nd: Dictionary = _nodes[_hover_idx]
	var parts := PackedStringArray([str(nd["role_label"])])
	var rlbl: String = str(nd["realm_label"])
	if rlbl != "":
		parts.append(rlbl)
	var snm: String = str(nd["sect_name"])
	if snm != "":
		parts.append(snm)
	if not bool(nd["alive"]):
		parts.append(_gl("bio_lineage_node_deceased", "Deceased"))
	TooltipLayer.set_tip(
		self,
		{
			"id": "lineage_node_" + str(nd["id"]),
			"title": str(nd["name"]),
			"summary": " · ".join(parts),
		}
	)


func _gui_input(event: InputEvent) -> void:
	if _nodes.is_empty():
		return
	if event is InputEventMouseMotion:
		var pos: Vector2 = (event as InputEventMouseMotion).position
		var hit: int = _hit_node(pos)
		if hit != _hover_idx:
			_hover_idx = hit
			_update_hover_tooltip()
			queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if click_at(mb.position):
				accept_event()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_RIGHT or ke.keycode == KEY_DOWN:
				_focus_idx = 0 if _focus_idx < 0 else (_focus_idx + 1) % _nodes.size()
				_hover_idx = _focus_idx
				_update_hover_tooltip()
				queue_redraw()
				accept_event()
			elif ke.keycode == KEY_LEFT or ke.keycode == KEY_UP:
				_focus_idx = (_nodes.size() - 1) if _focus_idx <= 0 else (_focus_idx - 1)
				_hover_idx = _focus_idx
				_update_hover_tooltip()
				queue_redraw()
				accept_event()
			elif (ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER or ke.keycode == KEY_SPACE) and _focus_idx >= 0 and _focus_idx < _nodes.size():
				var pid: String = str(_nodes[_focus_idx]["id"])
				if pid != "":
					person_clicked.emit(pid)
					accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover_idx >= 0:
		_hover_idx = -1
		_update_hover_tooltip()
		queue_redraw()
	elif what == NOTIFICATION_FOCUS_ENTER and _focus_idx < 0 and not _nodes.is_empty():
		_focus_idx = 0
		queue_redraw()
	elif what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()
