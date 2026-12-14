class_name DaoDoScreen
extends GameWindow
## The Đạo Đồ full screen (`design/ux/dao-do-view.md`, `m2-gd-007`), laid out like Path of Exile's passive tree:
## - `D1` grouped carved-rosewood header bar hosting the `Tab bar` (`Đạo Đồ` + `Side-Trees`; `#39` The Way hidden
##   until M3), unified shared `Points` counter with rich `TooltipLayer` tooltip (next point sources, pending-plan
##   net stats, `bt_tree` curve, held/suppressed capabilities), Search, Plan (`Apply` / `Reset`), View, and no-start
##   Start chooser with `9`-point neighbourhood previews (`preview_9pt`).
## - `D2` zoomable canvas ([DaoDoCanvas]: frozen v5 map, 8,051 nodes / 7,289 Dao marks, red-green colourblind
##   Wood/Fire swap, Godot 4.7 widened lines) + corner [DaoDoMinimap] (compact-scaled & non-overlapping).
## - Dedicated `Side-Trees` tab ([SideTreeView]) for cultivation-technique & tree-bearing item mini-trees sharing
##   the single Đạo Đồ point pool (`side_tree_apply`).
## - `D3` floating mouse-transparent Node card (`AccessibilityServer.LIVE_POLITE`, `>= 4.5:1` WCAG text contrast).
## - `D4` reply strip (`AccessibilityServer.LIVE_POLITE`, apply results, mid-plan refusal, v5 migration refund).
## - Canonical Partial Gamepad bindings (`Left stick` pan, `LT`/`RT` zoom, `D-pad` spatial step, `A` plan, `Y` tooltip,
##   `B` back) and `FEATURE_IME`-guarded text/hotkey safety.

## The leave prompt was answered: [param go] true to go back to the map (keep or discard), false to stay.
signal leave_decided(go: bool)
## Emitted when the active D1 tab switches (`"dao_do"`, `"side_trees"`, or `"the_way"`).
signal tab_changed(tab_id: String)

## Reads one Đạo Đồ node: func(node_id: int, pending: Array) -> Dictionary (GameQuery.dao_do_node).
var node_reader: Callable = func(_id: int, _p: Array) -> Dictionary: return {}
## Reads aggregated net stats for a pending main-tree plan: func(pending: Array) -> Array.
var plan_summary_reader: Callable = func(_p: Array) -> Array: return []
## Reads all held Side-Trees: func() -> Dictionary (GameQuery.side_trees).
var side_trees_reader: Callable = func() -> Dictionary: return {}
## Reads glimpsed Ways & shared-pool Way state: func() -> Dictionary (GameQuery.dao_ways).
var ways_reader: Callable = func() -> Dictionary: return {}
## Reads one Cluster Mastery popover DTO:
## func(cluster_id: int, pending_nodes: Array, pending_masteries: Dictionary) -> Dictionary (GameQuery.dao_do_cluster_mastery).
var mastery_reader: Callable = func(_cid: int, _pn: Array, _pm: Dictionary) -> Dictionary: return {}
## Read-only Effect rule lookup (`effect_name -> rule_text`) injected from frozen GameData for WayGraphView.
var way_effect_rules: Dictionary = {}
## Read-only Effect `not_run` lookup (`effect_name -> bool`) injected from frozen GameData for WayGraphView.
var way_effect_not_run: Dictionary = {}
## Optional read-only pre-commit build delta reader:
## func(pending_nodes: Array, pending_masteries: Dictionary) -> Dictionary OR func(change: Dictionary) -> Dictionary (GameQuery.build_delta).
var build_delta_reader: Callable = Callable()
## Optional read-only unified change-dict build delta reader:
## func(change: Dictionary) -> Dictionary (GameQuery.build_delta supporting pending_nodes, pending_masteries, pending_way_nodes, pending_side_ranks).
var build_delta_change_reader: Callable = Callable()
## Optional read-only on-demand 24-fight benchmark reader:
## func(samples: int) -> Dictionary (GameQuery.benchmark_vs_reference).
var benchmark_reader: Callable = Callable()
## Optional read-only subtree respec preview reader:
## func(root_node_id: int) -> Dictionary (DaoDoTree.preview_respec_subtree).
var subtree_respec_reader: Callable = Callable()
## Optional callback fired when hovering a canvas node so transient TooltipLayer hover tips close cleanly.
var on_canvas_hover: Callable = Callable()

var _minimap := DaoDoMinimap.new()  # the corner overview (weak-point review 2026-11-24 #11)
## The static map (DaoDoTree), set once by the map screen.
var tree: DaoDoTree = null
## ui_windows.json dao_do (families, colours, open_scale, icons).
var cfg: Dictionary = {}
## Accessibility flags propagated from PlayerSettings / MapScreen.
var reduced_motion: bool = false
var colourblind: bool = false

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const _Preflight := preload("res://src/ui/windows/build_preflight_strip.gd")
const TAB_DAO_DO := "dao_do"
const TAB_SIDE_TREES := "side_trees"
const TAB_THE_WAY := "the_way"
const CARD_BG := Color(0.11, 0.07, 0.05, 0.96)
const CLASS_COLOURS := {
	"notable": Color("#E9C46A"),
	"keystone": Color("#FF8A5C"),
	"start": Color("#F4F1EA"),
	"small": Color("#E8D9B5"),
	"road": Color("#C9B997")
}
const STAT_COLOUR := Color("#E8C678")
const AFFINITY_COLOUR := Color("#7EC8A4")
const HINT_COLOUR := Color("#D7C29E")
const NOTE_COLOUR := Color("#C9B99A")
const WARN_COLOUR := Color("#FF8A5C")
const TOOLBAR_CONTROL_H := 34.0
const TOOLBAR_GROUP_H := 44.0
const TOOLBAR_GAP := 6
const CARD_WIDTH := 320.0
const CARD_MARGIN := 12.0
const SEARCH_FILTER_ALL := "all"
const SEARCH_FILTER_NOTABLE := "notable"
const SEARCH_FILTER_KEYSTONE := "keystone"
const SEARCH_FILTER_MASTERY := "mastery"
const SEARCH_FILTER_CAPABILITY := "capability"
const SEARCH_FILTERS := [
	{"id": SEARCH_FILTER_ALL, "key": "ui.dao_do.filter.all"},
	{"id": SEARCH_FILTER_NOTABLE, "key": "ui.dao_do.filter.notable"},
	{"id": SEARCH_FILTER_KEYSTONE, "key": "ui.dao_do.filter.keystone"},
	{"id": SEARCH_FILTER_MASTERY, "key": "ui.dao_do.filter.mastery"},
	{"id": SEARCH_FILTER_CAPABILITY, "key": "ui.dao_do.filter.capability"},
]
const SEARCH_STAT_ALIASES := {
	"khi_huyet_pct": "health hp vitality sinh luc mau 生命 气血",
	"health_regen_pct": "health hp regen vitality hoi phuc mau 生命 回复",
	"health_regen_inc_pct": "health hp regen vitality hoi phuc mau 生命 回复",
	"leech_health_pct": "health hp leech lifesteal hut mau 吸血 生命",
	"art_cost_health_pct": "health hp cost vitality 生命",
	"companion_health_pct": "health hp companion vitality pet thu 生命 灵兽",
	"linh_luc_pct": "qi mana spiritual power linh khi 灵力 真气",
	"linh_luc_regen_pct": "qi mana regen linh khi hoi phuc 灵力 回复",
	"linh_luc_regen_inc_pct": "qi mana regen linh khi hoi phuc 灵力 回复",
	"linh_luc_on_hit_pct": "qi mana on hit linh khi 灵力",
	"linh_luc_on_crit_pct": "qi mana on crit linh khi 灵力",
	"leech_linh_luc_pct": "qi mana leech hut linh luc 灵力",
	"density_bonus": "qi density linh khi 灵气",
	"qi_deviation_pct": "qi deviation tau hoa nhap ma 走火入魔",
	"attack_pct": "attack damage sat thuong tan cong cong kich 攻击 伤害",
	"artifact_attack_pct": "attack damage artifact weapon phap bao sat thuong 攻击 法宝",
	"defense_pct": "defense defence armor armour phong thu phong ngu 防御 护甲",
	"artifact_defense_pct": "defense defence artifact phap bao phong thu 防御 法宝",
	"crit_chance_pct": "crit critical bao kich chi mang 暴击",
	"crit_damage_pct": "crit critical damage bao kich sat thuong chi mang 暴击 伤害",
	"evade_pct": "evade dodge ne tranh 闪避",
	"dan_doc_resist_pct": "pill toxicity dan doc khang doc 丹毒",
	"dan_doc_decay": "pill toxicity dan doc decay 丹毒",
	"dan_doc_no_penalty": "pill toxicity dan doc 丹毒",
	"tam_ma_resist_pct": "heart demon tam ma khang tam ma 心魔",
	"than_thuc_pct": "divine sense spirit sense than thuc 神识",
	"than_thuc_cost_pct": "divine sense than thuc 神识",
	"lifespan_pct": "lifespan longevity tho nguyen 寿元",
	"lifespan_years": "lifespan longevity tho nguyen 寿元",
	"breakthrough_chance": "breakthrough dot pha 突破",
	"cultivation_speed_pct": "cultivation speed tu luyen 修炼",
	"healing_pct": "heal healing hoi phuc tri lieu 治疗",
	"healing_taken_pct": "heal healing hoi phuc tri lieu 治疗",
	"ward_efficiency_pct": "ward shield ho thuat 护盾",
	"body_shield_pct": "shield body ho the 护盾",
	"block_rating": "block parry do don 格挡",
	"resist_pen_pct": "penetration pen xuyen khang 穿透",
	"pierce_pct": "pierce penetration xuyen giap 穿透",
	"x_soul": "soul damage than hon sat thuong 神魂 伤害",
	"soul_res_pct": "soul resist than hon khang 神魂",
	"convert_pct": "damage conversion chuyen hoa 转化",
}
const ACTIVE_START_BG := Color("#342116")
const ACTIVE_START_BORDER := Illustrated.BRASS
const LAND_LABELS := {
	"kim": "Metal (Kim)",
	"moc": "Wood (Mộc)",
	"thuy": "Water (Thủy)",
	"hoa": "Fire (Hỏa)",
	"tho": "Earth (Thổ)",
	"bang": "Ice (Băng)",
	"loi": "Thunder (Lôi)",
	"phong": "Wind (Phong)",
	"quang": "Light (Quang)",
	"am": "Darkness (Ám)",
	"chaos": "Chaos",
	"hub": "Central Hub",
}
const _SCOPE_FALLBACKS := {
	"kim": "Metal",
	"moc": "Wood",
	"thuy": "Water",
	"hoa": "Fire",
	"tho": "Earth",
	"bang": "Ice",
	"loi": "Thunder",
	"phong": "Wind",
	"quang": "Light",
	"am": "Darkness",
	"hon_don": "Chaos",
	"chaos": "Chaos",
	"fire": "Fire",
	"cold": "Ice",
	"lightning": "Thunder",
	"light": "Light",
	"physical": "Physical",
	"over_time": "Over Time",
	"sword": "Sword",
	"bow": "Bow",
	"palm": "Palm",
	"burn": "Burn",
	"poison": "Poison",
	"pill": "Pill",
	"talisman": "Talisman",
	"formation": "Formation",
	"companion": "Companion",
	"buff": "Buff",
	"debuff": "Debuff",
	"curse": "Curse",
	"force": "Force",
	"quick": "Quick",
	"slow": "Slow",
}
static var _re_scope_bracket: RegEx = null
const _KEY_DIRS := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
const _DPAD_DIRS := {
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT,
	JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2.UP,
	JOY_BUTTON_DPAD_DOWN: Vector2.DOWN
}

var _holder: Control = null
var _view_overlay: PanelContainer = null
var _canvas := DaoDoCanvas.new()
var _side_tree_view := SideTreeView.new()
var _way_graph_view := WayGraphView.new()
var _card := PanelContainer.new()
var _card_scroll := ScrollContainer.new()
var _card_box := VBoxContainer.new()
var _mastery_popover := PanelContainer.new()
var _mastery_scroll := ScrollContainer.new()
var _mastery_box := VBoxContainer.new()
var _benchmark_panel := PanelContainer.new()
var _benchmark_box := VBoxContainer.new()
var _seeds_panel := PanelContainer.new()
var _seeds_box := VBoxContainer.new()
var _benchmark_data: Dictionary = {}
var _benchmark_busy: bool = false
var _seeds_open: bool = false
var _cached_plan_delta: Dictionary = {}
var _cached_plan_delta_key: String = ""
var _plan_error_text: String = ""
var _armed_mastery_unalloc_cid: int = -1
var _mastery_badge := Button.new()
var _mastery_mode: bool = false
var _search := LineEdit.new()
var _search_prev := Button.new()
var _search_next := Button.new()
var _count := Label.new()
var _apply := Button.new()
var _reset := Button.new()
var _counters := Label.new()
var _plan: Array = []  # pending main-tree node ids, in the order they will open
var _mastery_plan: Dictionary = {}  # str(cluster_id) -> mastery_id staged for Apply
var _mastery_open_cid: int = -1  # cluster id currently open in the Mastery Picker popover (-1 closed)
var _hover_mastery_cid: int = -1
var _sel: int = -1
var _card_id: int = -2
var _card_pinned: bool = false
var _card_anchor_at: Vector2 = Vector2.ZERO
var _prev_open_ids: Dictionary = {}  # node_id -> true for local allocation celebration burst diffing
var _prev_mastery_count: int = -1  # committed mastery count for celebration burst diffing
var _matches: Array = []
var _match_at: int = -1
var _search_filter: String = SEARCH_FILTER_ALL
var _filter_btns: Dictionary = {}
var _armed: String = ""  # "apply", "leave", "start:<key>", "switch_tab:<tab>"
var _active_tab: String = TAB_DAO_DO
var _side_view_data: Dictionary = {}
var _ways_view_data: Dictionary = {}
var _set_up: bool = false
var _canvas_initialized: bool = false
var _names: Dictionary = {}  # node id -> folded localized search haystack
var _names_locale: String = ""  # active Loc locale used to build _names
var _migration_notice_shown: bool = false


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _invalidate_plan_delta_cache() -> void:
	_cached_plan_delta.clear()
	_cached_plan_delta_key = ""


## Queries pre-commit build delta (`GameQuery.build_delta`) for any supported [param change] dictionary
## (`pending_nodes`, `pending_masteries`, `pending_way_nodes`, `pending_side_ranks`).
func query_build_delta(change: Dictionary) -> Dictionary:
	if change.is_empty():
		return {}
	if build_delta_change_reader.is_valid():
		var raw_c: Variant = build_delta_change_reader.call(change)
		if raw_c is Dictionary:
			return (raw_c as Dictionary).duplicate(true)
	if build_delta_reader.is_valid():
		if build_delta_reader.get_argument_count() == 1:
			var raw_1: Variant = build_delta_reader.call(change)
			if raw_1 is Dictionary:
				return (raw_1 as Dictionary).duplicate(true)
		elif change.has("pending_nodes") or change.has("pending_masteries"):
			var raw_2: Variant = build_delta_reader.call(
				Array(change.get("pending_nodes", [])),
				Dictionary(change.get("pending_masteries", {}))
			)
			if raw_2 is Dictionary:
				return (raw_2 as Dictionary).duplicate(true)
	return {}


func _current_plan_delta() -> Dictionary:
	if _active_tab == TAB_THE_WAY:
		var way_ch: Dictionary = _way_graph_view.pending_way_nodes_change()
		if way_ch.is_empty():
			return {}
		var wkey: String = "way|%s" % str(way_ch)
		if _cached_plan_delta_key == wkey and not _cached_plan_delta.is_empty():
			return _cached_plan_delta
		var wd: Dictionary = query_build_delta({"pending_way_nodes": way_ch})
		_cached_plan_delta_key = wkey
		_cached_plan_delta = wd
		return wd
	if _active_tab == TAB_SIDE_TREES:
		var side_ch: Dictionary = _side_tree_view.pending_side_ranks_change()
		if side_ch.is_empty():
			return {}
		var skey: String = "side|%s" % str(side_ch)
		if _cached_plan_delta_key == skey and not _cached_plan_delta.is_empty():
			return _cached_plan_delta
		var sd: Dictionary = query_build_delta({"pending_side_ranks": side_ch})
		_cached_plan_delta_key = skey
		_cached_plan_delta = sd
		return sd
	if _plan.is_empty() and _mastery_plan.is_empty():
		return {}
	var key_s: String = "%s|%s" % [str(_plan), str(_mastery_plan)]
	if _cached_plan_delta_key == key_s and not _cached_plan_delta.is_empty():
		return _cached_plan_delta
	var d: Dictionary = query_build_delta(
		{"pending_nodes": _plan.duplicate(), "pending_masteries": _mastery_plan.duplicate()}
	)
	if d.is_empty() and view.get("plan_delta", null) is Dictionary:
		d = Dictionary(view.get("plan_delta", {})).duplicate(true)
	_cached_plan_delta_key = key_s
	_cached_plan_delta = d
	return d


## Formats a crisp 1-line `Δ Power · matched arts · Δ Qi OOM` preview ribbon from a [method GameQuery.build_delta] DTO.
static func format_build_delta_ribbon(delta: Dictionary, loc_override: Loc = null) -> String:
	if delta.is_empty() or not bool(delta.get("ok", true)):
		return ""
	var dp: float = float(delta.get("delta_power", 0.0))
	var sign_s: String = ("+%d" % roundi(dp)) if dp > 0.5 else (("%d" % roundi(dp)) if dp < -0.5 else "±0")
	var arts_n: int = _plan_delta_matched_arts(delta)
	var sd: Dictionary = Dictionary(delta.get("sustain_delta", {}))
	var oom_str: String = ""
	if not sd.is_empty() and (sd.has("est_oom_s_before") or sd.has("est_oom_s_after")):
		var ob: float = float(sd.get("est_oom_s_before", -1.0))
		var oa: float = float(sd.get("est_oom_s_after", -1.0))
		if ob < 0.0 and oa < 0.0:
			oom_str = _tf_static(loc_override, "ui.dao_do.delta_oom_sustainable", "Qi OOM: Sustainable")
		elif ob >= 0.0 and oa < 0.0:
			oom_str = _tf_static(
				loc_override,
				"ui.dao_do.delta_oom_to_sust",
				"Δ Qi OOM: {before}s → Sustainable",
				{"before": "%.0f" % ob}
			)
		elif ob < 0.0 and oa >= 0.0:
			oom_str = _tf_static(
				loc_override,
				"ui.dao_do.delta_oom_from_sust",
				"Δ Qi OOM: Sustainable → {after}s",
				{"after": "%.0f" % oa}
			)
		else:
			var diff: float = oa - ob
			var diff_s: String = ("%+.0fs" % diff) if absf(diff) >= 0.5 else "±0s"
			oom_str = _tf_static(
				loc_override,
				"ui.dao_do.delta_oom_shift",
				"Δ Qi OOM: {diff} ({after}s)",
				{"diff": diff_s, "after": "%.0f" % oa}
			)
	var head: String = _tf_static(
		loc_override,
		"ui.dao_do.delta_ribbon_core",
		"Δ Power {delta} · {arts} matched arts",
		{"delta": sign_s, "arts": arts_n}
	)
	return ("%s · %s" % [head, oom_str]) if oom_str != "" else head


static func _tf_static(l: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


static func _plan_delta_matched_arts(delta: Dictionary) -> int:
	if delta.has("matched_art_count"):
		return int(delta.get("matched_art_count", 0))
	var max_hits: int = 0
	for raw_m in Array(delta.get("matched_mods", [])):
		if raw_m is Dictionary:
			max_hits = maxi(max_hits, int((raw_m as Dictionary).get("matched_art_count", 0)))
	return max_hits


func _format_plan_delta_line(delta: Dictionary) -> String:
	if delta.is_empty() or not bool(delta.get("ok", true)):
		return ""
	var dp: float = float(delta.get("delta_power", 0.0))
	var bp: float = float(delta.get("before_power", 0.0))
	var ap: float = float(delta.get("after_power", 0.0))
	var sign_s: String = ("+%d" % roundi(dp)) if dp > 0.5 else (("%d" % roundi(dp)) if dp < -0.5 else "±0")
	var arts_n: int = _plan_delta_matched_arts(delta)
	var inact_n: int = int(delta.get("inactive_mod_count", 0))
	var base_s: String = _tf(
		"ui.dao_do.plan_delta_summary",
		"Pre-commit Δ Chiến lực: {delta} ({before} → {after}) · {arts} active art(s) matched",
		{"delta": sign_s, "before": "%d" % roundi(bp), "after": "%d" % roundi(ap), "arts": arts_n}
	)
	if inact_n > 0:
		base_s += " · " + _tf("ui.dao_do.plan_delta_unmatched", "{n} unmatched mod(s)", {"n": inact_n})
	return base_s


## Window kind identifier for FullScreenHost routing (`"dao_do"`).
func kind() -> String:
	return "dao_do"


## Localized title for the active D1 tab (`Đạo Đồ`, `Side-Trees`, or `The Way`).
func window_title(_v: Dictionary) -> String:
	return _t(
		{TAB_SIDE_TREES: "ui.dao_do.ao_o_side_trees", TAB_THE_WAY: "ui.dao_do.ao_o_the_way"}.get(
			_active_tab, "ui.dao_do.ao_o"
		)
	)


## Requests full-width FullScreenHost layout instead of a centered parchment column.
func full_width() -> bool:
	return true


## Returns the D1 shared points counter label control (for focus and tooltip anchoring).
func points_counter_control() -> Label:
	return _counters


## Active D1 tab (`"dao_do"`, `"side_trees"`, or `"the_way"`).
func active_tab() -> String:
	return _active_tab


## The main-tree plan (pending node ids), for tests and the leave prompt.
func plan() -> Array:
	return _plan.duplicate()


## The staged Cluster Mastery picks (`str(cluster_id) -> mastery_id`), for tests and the leave prompt.
func mastery_plan() -> Dictionary:
	return _mastery_plan.duplicate()


## The Cluster Mastery picker popover PanelContainer (for tests).
func mastery_popover() -> PanelContainer:
	return _mastery_popover


## True while the Cluster Mastery picker popover is open.
func is_mastery_popover_open() -> bool:
	return _mastery_popover.visible and _mastery_open_cid >= 0


## Cluster ID currently displayed in the Mastery picker popover, or -1 if closed.
func open_mastery_popover_cluster() -> int:
	return _mastery_open_cid if _mastery_popover.visible else -1


## Current text of the toolbar Cluster Mastery points badge (for tests).
func mastery_badge_text() -> String:
	return _mastery_badge.text


## True while interactive Cluster Mastery Mode is active on the Đạo Đồ canvas.
func is_mastery_mode() -> bool:
	return _mastery_mode


## Toggles interactive Cluster Mastery Mode on or off.
func set_mastery_mode(on: bool) -> void:
	var want: bool = on and (_active_tab == TAB_DAO_DO)
	if _mastery_mode == want:
		_mastery_badge.set_pressed_no_signal(_mastery_mode)
		return
	_mastery_mode = want
	_mastery_badge.set_pressed_no_signal(_mastery_mode)
	if _mastery_mode:
		_hide_card()
		_canvas.set_route([])
		_sel = -1
		_canvas.select(-1)
	else:
		close_mastery_popover()
		_hover_mastery_cid = -1
		_hide_card()
	_canvas.set_mastery_mode(_mastery_mode)
	_build_bar()


func _on_mastery_badge_pressed() -> void:
	set_mastery_mode(not _mastery_mode)


## The pending side-tree allocations for the active side tree, for tests.
func side_tree_plan() -> Array:
	return _side_tree_view.plan()


## The pending Way node allocations for the active Way, for tests.
func way_plan() -> Array:
	return _way_graph_view.plan()


## True while any of the three D1 tabs holds uncommitted edits (hud.md).
func has_uncommitted() -> bool:
	return (
		not _plan.is_empty()
		or not _mastery_plan.is_empty()
		or _side_tree_view.has_uncommitted()
		or _way_graph_view.has_uncommitted()
	)


## Clears the active tab's pending plan (Reset, or Discard).
func reset_plan() -> void:
	if _active_tab == TAB_SIDE_TREES:
		_side_tree_view.reset_plan()
		_build_bar()
		return
	if _active_tab == TAB_THE_WAY:
		_way_graph_view.reset_plan()
		_build_bar()
		return
	_plan.clear()
	_mastery_plan.clear()
	_refresh_state()
	_build_bar()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()


## Clears all three tabs' pending plans (Discard on leaving).
func reset_all_plans() -> void:
	_plan.clear()
	_mastery_plan.clear()
	close_mastery_popover()
	_side_tree_view.reset_plan()
	_way_graph_view.reset_plan()
	_refresh_state()
	_build_bar()


## The canvas (for tests and the shot arguments).
func canvas() -> DaoDoCanvas:
	return _canvas


## The Side-Trees tab view (for tests and the shot arguments).
func side_tree_view() -> SideTreeView:
	return _side_tree_view


## The Way (`Đạo`) tab view (for tests and the shot arguments).
func way_graph_view() -> WayGraphView:
	return _way_graph_view


## The hover card's text (for tests): every Label in it.
func card_text() -> String:
	return "\n".join(
		PackedStringArray(_card_box.find_children("*", "Label", true, false).map(func(l): return (l as Label).text))
	)


## The hover card control (for tests and viewport-clamp verification).
func hover_card_control() -> PanelContainer:
	return _card


## The hover card's current rect in canvas-holder space (for tests).
func hover_card_rect() -> Rect2:
	return Rect2(_card.position, _card.size)


## Current search match node IDs (for tests).
func search_matches() -> Array:
	return _matches.duplicate()


## Current match cursor index (`-1` before first jump; for tests).
func current_match_index() -> int:
	return _match_at


## Active search node-class filter (`"all"`, `"notable"`, `"keystone"`, `"mastery"`, or `"capability"`).
func search_filter() -> String:
	return _search_filter


## Updates the active Đạo Đồ node-class filter chip and refreshes matches immediately.
func set_search_filter(filter_id: String) -> void:
	var next_f: String = filter_id.strip_edges().to_lower()
	if not (
		next_f
		in [
			SEARCH_FILTER_ALL,
			SEARCH_FILTER_NOTABLE,
			SEARCH_FILTER_KEYSTONE,
			SEARCH_FILTER_MASTERY,
			SEARCH_FILTER_CAPABILITY
		]
	):
		next_f = SEARCH_FILTER_ALL
	if _search_filter == next_f:
		_sync_filter_chip_styles()
		return
	_search_filter = next_f
	_sync_filter_chip_styles()
	if _active_tab == TAB_DAO_DO:
		_on_search(_search.text)


## Cycles forward to the next search match and returns its node ID (`-1` when none).
func next_match() -> int:
	return _step_search_match(1)


## Cycles backward to the previous search match and returns its node ID (`-1` when none).
func prev_match() -> int:
	return _step_search_match(-1)


## Propagates reduced-motion and red-green colourblind accessibility settings to canvas, SideTreeView, & WayGraphView.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	reduced_motion = reduced_on
	colourblind = colourblind_on
	var eff_reduced: bool = reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)
	for v in [_canvas, _side_tree_view, _way_graph_view]:
		v.set_accessibility(eff_reduced, colourblind)


## Sets red-green colourblind mode (Wood/Fire land swap).
func set_colourblind(on: bool) -> void:
	set_accessibility(reduced_motion, on)


## True when OS/TSF IME composition is active (routed through [InputGuards]).
static func is_ime_active() -> bool:
	return InputGuards.is_ime_composing()


## Computes WCAG 2.1 relative contrast ratio between [param fg] and [param bg] (for contrast checks/tests).
static func contrast_ratio(fg: Color, bg: Color) -> float:
	var l1: float = _rel_luminance(fg)
	var l2: float = _rel_luminance(bg)
	return (maxf(l1, l2) + 0.05) / (minf(l1, l2) + 0.05)


static func _rel_luminance(c: Color) -> float:
	return 0.2126 * _srgb_lin(c.r) + 0.7152 * _srgb_lin(c.g) + 0.0722 * _srgb_lin(c.b)


static func _srgb_lin(v: float) -> float:
	return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)


## Returns the initial focus control for the currently active D1 tab.
func first_focus() -> Control:
	return (
		_side_tree_view.first_focus()
		if _active_tab == TAB_SIDE_TREES
		else (_way_graph_view.first_focus() if _active_tab == TAB_THE_WAY else _canvas)
	)


## Switches between `"dao_do"`, `"side_trees"`, and `"the_way"`. If the current tab has an uncommitted plan and
## [param force] is false, arms the inline Keep / Discard / Cancel guard instead of switching immediately.
func switch_tab(target_tab: String, force: bool = false) -> bool:
	if not (target_tab in [TAB_DAO_DO, TAB_SIDE_TREES, TAB_THE_WAY]):
		return false
	if target_tab == _active_tab:
		return true
	var current_dirty: bool = (
		(not _plan.is_empty() or not _mastery_plan.is_empty())
		if _active_tab == TAB_DAO_DO
		else (_side_tree_view.has_uncommitted() if _active_tab == TAB_SIDE_TREES else _way_graph_view.has_uncommitted())
	)
	if current_dirty and not force:
		_armed = "switch_tab:" + target_tab
		_build_bar()
		return false
	_armed = ""
	_active_tab = target_tab
	if _active_tab != TAB_DAO_DO and _mastery_mode:
		_mastery_mode = false
		_mastery_badge.set_pressed_no_signal(false)
		_hover_mastery_cid = -1
		_canvas.set_mastery_mode(false)
	_hide_card()
	close_mastery_popover()
	_way_graph_view.clear_selection()
	_sync_tab_visibility()
	if _active_tab == TAB_SIDE_TREES:
		_refresh_side_trees()
	elif _active_tab == TAB_THE_WAY:
		_refresh_ways()
	elif _active_tab == TAB_DAO_DO and not _canvas_initialized:
		_ensure_main_canvas_setup()
		_refresh_state()
		_canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0)))
	_build_bar()
	if _active_tab == TAB_DAO_DO or _active_tab == TAB_THE_WAY:
		_on_search(_search.text)
	tab_changed.emit(_active_tab)
	var f: Control = first_focus()
	if f != null:
		focus_later(f)
	return true


## Cancels active inline states (IME preedit, search focus, mastery popover, armed confirmation, mastery mode, or node selection).
func cancel_inline() -> bool:
	if InputGuards.is_ime_composing():
		InputGuards.cancel_text_input(get_viewport())
		return true
	if _search.has_focus():
		_search.release_focus()
		return true
	if _benchmark_panel.visible:
		_benchmark_panel.visible = false
		return true
	if _seeds_panel.visible:
		_seeds_open = false
		_seeds_panel.visible = false
		return true
	if is_mastery_popover_open():
		close_mastery_popover()
		return true
	if _armed != "":
		var was_refund: bool = _armed.begins_with("refund:") or _armed.begins_with("respec_subtree:")
		_armed = ""
		_build_bar()
		if was_refund and _card_pinned and _sel >= 0:
			_card_id = -2
			_show_card(_sel, _card_anchor_at)
		return true
	if _mastery_mode:
		set_mastery_mode(false)
		return true
	if _active_tab == TAB_SIDE_TREES and _side_tree_view.cancel_inline():
		return true
	if _active_tab == TAB_THE_WAY and _way_graph_view.cancel_inline():
		return true
	if _active_tab == TAB_THE_WAY and _way_graph_view.clear_selection():
		return true
	if _sel >= 0 or _card_pinned:
		_sel = -1
		_canvas.select(-1)
		_hide_card()
		return true
	return false


## Renders the Đạo Đồ screen from [param v], switching to [param section] if given and locking edits when [param is_locked].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	view = v
	locked = is_locked or bool(v.get("event_waiting", false))
	if not _set_up:
		_set_up_layout()
	refresh_chrome_locale()
	if section in [TAB_SIDE_TREES, TAB_THE_WAY, TAB_DAO_DO]:
		_active_tab = section
	if _active_tab != TAB_DAO_DO and _mastery_mode:
		_mastery_mode = false
		_mastery_badge.set_pressed_no_signal(false)
		_hover_mastery_cid = -1
		_canvas.set_mastery_mode(false)
	if _armed.begins_with("refund:") or _armed.begins_with("respec_subtree:"):
		_armed = ""
	_armed_mastery_unalloc_cid = -1
	_plan_error_text = ""
	_invalidate_plan_delta_cache()
	var open: Array = Array(v.get("open", []))
	_plan = _plan.filter(func(n): return not open.has(int(n)))
	_prune_mastery_plan()
	_refresh_side_trees()
	_refresh_ways()
	if _active_tab == TAB_DAO_DO:
		_ensure_main_canvas_setup()
	_refresh_state()
	_maybe_play_allocate_vfx(open, Dictionary(v.get("masteries", {})))
	_sync_tab_visibility()
	_update_minimap_size()
	_build_bar()
	_hide_card()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()
	if section == "" and _active_tab == TAB_DAO_DO:
		_canvas.centre_on_set(open, float(cfg.get("open_scale", 18.0)))
	var refund_pts: int = int(v.get("migration_refund_pts", 0))
	if refund_pts > 0 and not _migration_notice_shown:
		_migration_notice_shown = true
		show_reply([_t("ui.dao_do.ao_o_updated_to_v5_refunded", {"p0": points_text(refund_pts, _loc())})])


func _set_up_layout() -> void:
	_set_up = true
	_ensure_gamepad_tooltip_binding()
	_reply_text.accessibility_live = AccessibilityServer.LIVE_POLITE
	_card.accessibility_live = AccessibilityServer.LIVE_POLITE
	body_area().visible = false
	var holder := Control.new()
	holder.name = "CanvasHolder"
	_W.ctl(holder, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	add_child(holder)
	move_child(holder, body_area().get_index())
	_holder = holder
	holder.item_rect_changed.connect(_position_view_overlay)
	var l: Loc = _loc()
	_canvas.loc = l
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.colours = cfg.get("colours", {})
	_canvas.families = cfg.get("families", {})
	_canvas.set_accessibility(_W.is_reduced_motion(reduced_motion), colourblind)
	holder.add_child(_canvas)
	for tab_view in [[_side_tree_view, _on_side_tree_plan_changed], [_way_graph_view, _on_way_plan_changed]]:
		var tv: Control = tab_view[0]
		tv.loc = l
		tv.set_anchors_preset(Control.PRESET_FULL_RECT)
		tv.visible = false
		tv.plan_changed.connect(tab_view[1])
		tv.graph_interacted.connect(_close_transient_hover_tips)
		holder.add_child(tv)
	_side_tree_view.action_requested.connect(func(action: String, args: Array): action_requested.emit(action, args))
	_way_graph_view.action_requested.connect(func(action: String, args: Array): action_requested.emit(action, args))
	_way_graph_view.build_delta_reader = query_build_delta
	_side_tree_view.build_delta_reader = query_build_delta
	_way_graph_view.effect_rules = way_effect_rules
	_way_graph_view.effect_not_run = way_effect_not_run
	if _way_graph_view.graph_canvas() != null:
		_way_graph_view.graph_canvas().item_rect_changed.connect(_position_view_overlay)
	_card.add_theme_stylebox_override("panel", _W.sb(CARD_BG, Color("#C9A25A"), 2, 3, 10.0, 10.0))
	_card.clip_contents = true
	_W.ctl(_card, {"mf": Control.MOUSE_FILTER_IGNORE, "vis": false})
	_card_scroll.name = "CardScroll"
	_card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_card_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_W.ctl(_card_scroll, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_card_box.add_theme_constant_override("separation", 2)
	_card_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_scroll.add_child(_card_box)
	_card.add_child(_card_scroll)
	holder.add_child(_card)
	_minimap.name = "Minimap"
	_minimap.loc = l
	_minimap.canvas = _canvas
	_minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_update_minimap_size()
	holder.add_child(_minimap)
	_mastery_popover.name = "MasteryPopover"
	_mastery_popover.add_theme_stylebox_override(&"panel", _W.sb(CARD_BG, Illustrated.BRASS, 2, 4, 12.0, 12.0))
	_W.ctl(_mastery_popover, {"mf": Control.MOUSE_FILTER_STOP, "vis": false})
	_mastery_popover.accessibility_live = AccessibilityServer.LIVE_POLITE
	_mastery_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mastery_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_W.ctl(_mastery_scroll, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_mastery_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mastery_box.add_theme_constant_override("separation", 6)
	_mastery_scroll.add_child(_mastery_box)
	_mastery_popover.add_child(_mastery_scroll)
	holder.add_child(_mastery_popover)
	_benchmark_panel.name = "BenchmarkPanel"
	_benchmark_panel.add_theme_stylebox_override(&"panel", _W.sb(CARD_BG, Illustrated.BRASS, 2, 4, 12.0, 10.0))
	_W.ctl(_benchmark_panel, {"mf": Control.MOUSE_FILTER_STOP, "vis": false})
	_benchmark_panel.accessibility_live = AccessibilityServer.LIVE_POLITE
	_benchmark_box.name = "BenchmarkBox"
	_benchmark_box.add_theme_constant_override("separation", 6)
	_benchmark_panel.add_child(_benchmark_box)
	holder.add_child(_benchmark_panel)
	_seeds_panel.name = "BuildSeedsPanel"
	_seeds_panel.add_theme_stylebox_override(&"panel", _W.sb(CARD_BG, Illustrated.BRASS, 2, 4, 12.0, 10.0))
	_W.ctl(_seeds_panel, {"mf": Control.MOUSE_FILTER_STOP, "vis": false})
	_seeds_panel.accessibility_live = AccessibilityServer.LIVE_POLITE
	_seeds_box.name = "BuildSeedsBox"
	_seeds_box.add_theme_constant_override("separation", 6)
	_seeds_panel.add_child(_seeds_box)
	holder.add_child(_seeds_panel)
	_canvas.hovered.connect(_on_hover)
	_canvas.selected.connect(_on_click)
	_canvas.mastery_hovered.connect(_on_mastery_hover)
	_canvas.mastery_sigil_clicked.connect(_on_mastery_sigil_clicked)
	_canvas.mastery_cluster_clicked.connect(_on_mastery_cluster_clicked)
	_canvas.gui_input.connect(_canvas_keys)
	_search.placeholder_text = _t("ui.dao_do.search_ctrl_f")
	_W.ctl(
		_search,
		{
			"a11y": _t("ui.dao_do.search_the_ao_o"),
			"min": Vector2(148 if _is_compact_vp() else 188, TOOLBAR_CONTROL_H),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _t("ui.dao_do.search_marks_by_name_stat_or_capability_ctrl")
		}
	)
	var search_sb := _W.sb(Color("#150D09"), Illustrated.BRASS_DIM, 1, 3, 10.0, 5.0)
	_search.add_theme_stylebox_override(&"normal", search_sb)
	_search.add_theme_stylebox_override(&"read_only", search_sb)
	_search.add_theme_color_override(&"font_color", Illustrated.BONE)
	_search.add_theme_color_override(&"font_placeholder_color", Color(Illustrated.BRASS, 0.78))
	_search.add_theme_color_override(&"caret_color", Illustrated.BONE)
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(_on_search_enter)
	_search.gui_input.connect(_on_search_gui_input)
	_search_prev.name = "SearchPrevBtn"
	_search_prev.text = "<"
	_search_prev.disabled = true
	_search_prev.set_meta(&"keep_custom_style", true)
	_W.style_chrome_btn(_search_prev, Vector2(26, TOOLBAR_CONTROL_H))
	_W.ctl(
		_search_prev,
		{"a11y": _t("ui.dao_do.search_prev_tip"), "tip": _t("ui.dao_do.search_prev_tip")}
	)
	_search_prev.pressed.connect(_prev_match)
	_search_next.name = "SearchNextBtn"
	_search_next.text = ">"
	_search_next.disabled = true
	_search_next.set_meta(&"keep_custom_style", true)
	_W.style_chrome_btn(_search_next, Vector2(26, TOOLBAR_CONTROL_H))
	_W.ctl(
		_search_next,
		{"a11y": _t("ui.dao_do.search_next_tip"), "tip": _t("ui.dao_do.search_next_tip")}
	)
	_search_next.pressed.connect(_next_match)
	set_process(true)


## Refreshes static chrome labels and child tooltips in place for the active [Loc].
func refresh_chrome_locale() -> void:
	var l: Loc = _loc()
	for v in [_canvas, _minimap, _side_tree_view, _way_graph_view]:
		v.loc = l
	_canvas.refresh_locale()
	_minimap.refresh_locale()
	_side_tree_view.refresh_chrome_locale()
	_way_graph_view.refresh_chrome_locale()


## Refreshes Đạo Đồ chrome, canvas/minimap tooltips, and active tab views on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_names.clear()
	_names_locale = ""
	refresh_chrome_locale()
	_side_tree_view.refresh_locale()
	_way_graph_view.refresh_locale()
	if _set_up:
		_search.placeholder_text = _t("ui.dao_do.search_ctrl_f")
		_search.accessibility_name = _t("ui.dao_do.search_the_ao_o")
		TooltipLayer.set_tip(_search, _t("ui.dao_do.search_marks_by_name_stat_or_capability_ctrl"))
		_search_prev.accessibility_name = _t("ui.dao_do.search_prev_tip")
		TooltipLayer.set_tip(_search_prev, _t("ui.dao_do.search_prev_tip"))
		_search_next.accessibility_name = _t("ui.dao_do.search_next_tip")
		TooltipLayer.set_tip(_search_next, _t("ui.dao_do.search_next_tip"))
		_build_bar()
		if _search.text.strip_edges() != "" or _search_filter != SEARCH_FILTER_ALL:
			_on_search(_search.text)
		if not view.is_empty():
			_refresh_side_trees()
			_refresh_ways()
			_refresh_state()
			if is_mastery_popover_open():
				_refresh_open_mastery_popover()


func _detach_keepers() -> void:
	_W.detach([_search, _search_prev, _search_next, _count, _counters, _mastery_badge, _apply, _reset])


## Clears per-session Đạo Đồ state (including one-shot migration notice flag) on Load / New Game.
func reset_session() -> void:
	_migration_notice_shown = false
	_plan.clear()
	_mastery_plan.clear()
	_mastery_open_cid = -1
	_hover_mastery_cid = -1
	_sel = -1
	_card_id = -2
	_card_pinned = false
	_prev_open_ids.clear()
	_prev_mastery_count = -1
	NonCombatVfxFx.cleanup_vfx_in(self)
	_matches.clear()
	_match_at = -1
	_search_filter = SEARCH_FILTER_ALL
	_filter_btns.clear()
	_armed = ""
	_active_tab = TAB_DAO_DO
	_side_view_data.clear()
	_ways_view_data.clear()
	_names.clear()
	_names_locale = ""
	_mastery_mode = false
	_armed_mastery_unalloc_cid = -1
	_benchmark_data.clear()
	_benchmark_busy = false
	_seeds_open = false
	_invalidate_plan_delta_cache()
	_detach_keepers()
	if _set_up:
		_hide_card()
		close_mastery_popover()
		_benchmark_panel.visible = false
		_seeds_panel.visible = false
	if is_instance_valid(_canvas):
		_canvas.reset_vfx_state()
	if is_instance_valid(_way_graph_view):
		_way_graph_view.reset_vfx_state()
	if is_instance_valid(_search):
		_search.text = ""
	if is_instance_valid(_count):
		_count.text = ""
	_sync_search_nav()
	super.reset_session()


static func _ensure_gamepad_tooltip_binding() -> void:
	TooltipLayer.ensure_action()
	for ev in InputMap.action_get_events(TooltipLayer.ACTION):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
			return
	var ev_y := InputEventJoypadButton.new()
	ev_y.button_index = JOY_BUTTON_Y
	InputMap.action_add_event(TooltipLayer.ACTION, ev_y)


func _is_compact_vp() -> bool:
	var vw: float = get_viewport_rect().size.x
	return compact or (vw > 0.0 and vw < 1500.0)


func _update_minimap_size() -> void:
	var mpx: float = 160.0 if _is_compact_vp() else float(cfg.get("minimap_px", 220.0))
	_minimap.offset_left = -mpx - 14.0
	_minimap.offset_top = -mpx - 14.0
	_minimap.offset_right = -14.0
	_minimap.offset_bottom = -14.0


func _sync_tab_visibility() -> void:
	var is_main: bool = _active_tab == TAB_DAO_DO
	_canvas.visible = is_main
	_minimap.visible = is_main
	_side_tree_view.visible = _active_tab == TAB_SIDE_TREES
	_way_graph_view.visible = _active_tab == TAB_THE_WAY
	if not is_main:
		_card.visible = false
		close_mastery_popover()
	_position_view_overlay()


func _position_view_overlay() -> void:
	if _view_overlay == null or not is_instance_valid(_view_overlay):
		return
	var show_ov: bool = is_visible_in_tree() and (_active_tab == TAB_DAO_DO or _active_tab == TAB_THE_WAY)
	_view_overlay.visible = show_ov
	if not show_ov or _holder == null or not is_instance_valid(_holder):
		_way_graph_view.set_avoid_rects([])
		return
	var hr: Rect2 = (
		_way_graph_view.canvas_holder_global_rect()
		if _active_tab == TAB_THE_WAY
		else _holder.get_global_rect()
	)
	if hr.size.x < 40.0 or hr.size.y < 40.0:
		hr = _holder.get_global_rect()
	if hr.size.x < 40.0 or hr.size.y < 40.0:
		return
	var min_sz: Vector2 = _view_overlay.get_combined_minimum_size()
	_view_overlay.size = min_sz
	var ov_pos := Vector2(hr.position.x + 14.0, hr.end.y - min_sz.y - 14.0)
	_view_overlay.global_position = ov_pos
	if _active_tab == TAB_THE_WAY:
		_way_graph_view.set_avoid_rects([Rect2(ov_pos - hr.position, min_sz)])
	else:
		_way_graph_view.set_avoid_rects([])


func _set_btn_tex(b: Button, t: Texture2D, px: int = 16) -> void:
	b.icon = t
	if t != null:
		b.expand_icon = false
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 4)


func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	_set_btn_tex(b, UiSymbols.tex(sym_id, colourblind), px)


func _way_tab_icon_texture() -> Texture2D:
	var active_w: Dictionary = _way_graph_view.active_way()
	if not active_w.is_empty():
		var t_active: Texture2D = DaoWayIcons.icon_texture(active_w)
		if t_active != null:
			return t_active
	var ways_arr: Array = Array(_ways_view_data.get("ways", []))
	if not ways_arr.is_empty() and ways_arr[0] is Dictionary:
		var t_first: Texture2D = DaoWayIcons.icon_texture(ways_arr[0] as Dictionary)
		if t_first != null:
			return t_first
	return UiSymbols.tex("badge_star_dao", colourblind)


static func _start_elem_symbol(key: String) -> String:
	match key.strip_edges().to_lower():
		"earth", "tho":
			return "elem_tho"
		"metal", "kim":
			return "elem_kim"
		"water", "thuy":
			return "elem_thuy"
		"wood", "moc":
			return "elem_moc"
		"fire", "hoa":
			return "elem_hoa"
		"ice", "bang":
			return "elem_bang"
		"thunder", "lightning", "loi":
			return "elem_loi"
		"wind", "phong":
			return "elem_phong"
		"light", "quang":
			return "elem_quang"
		"dark", "darkness", "am":
			return "elem_am"
		"chaos", "hon_don":
			return "elem_hon_don"
	return ""


func _refresh_side_trees() -> void:
	if side_trees_reader.is_valid():
		var sd: Dictionary = side_trees_reader.call()
		if sd is Dictionary and not sd.is_empty():
			_side_view_data = sd
	if _active_tab != TAB_SIDE_TREES:
		return
	_side_tree_view.compact = _is_compact_vp()
	_side_tree_view.realm_index = int(view.get("realm", _side_tree_view.realm_index))
	if view.has("respec_pills"):
		_side_tree_view.set_respec_pills(int(view.get("respec_pills", 0)))
	else:
		_side_tree_view.clear_respec_pills_override()
	if view.has("respec_cost_lt"):
		_side_tree_view.respec_cost_lt_override = int(view.get("respec_cost_lt", -1))
	else:
		_side_tree_view.respec_cost_lt_override = -1
	_side_tree_view.set_accessibility(_W.is_reduced_motion(reduced_motion), colourblind)
	_side_tree_view.set_view(_side_view_data, locked)


func _refresh_ways() -> void:
	if ways_reader.is_valid():
		var wd: Dictionary = ways_reader.call()
		if wd is Dictionary and not wd.is_empty():
			_ways_view_data = wd
	if _active_tab != TAB_THE_WAY:
		return
	_way_graph_view.compact = _is_compact_vp()
	_way_graph_view.effect_rules = way_effect_rules
	_way_graph_view.effect_not_run = way_effect_not_run
	if view.has("respec_pills"):
		_way_graph_view.set_respec_pills(int(view.get("respec_pills", 0)))
	else:
		_way_graph_view.clear_respec_pills_override()
	_way_graph_view.set_accessibility(_W.is_reduced_motion(reduced_motion), colourblind)
	_way_graph_view.set_view(_ways_view_data, locked)


## Updates the Benchmark button busy state while `BackgroundCall` simulates fights off-thread.
func set_benchmark_busy(on: bool) -> void:
	_benchmark_busy = on
	var btn: Button = find_child("BenchmarkBtn", true, false) as Button
	if btn != null and is_instance_valid(btn):
		btn.disabled = on or locked
		btn.text = (
			_tf("ui.dao_do.benchmark_running", "Running benchmark...")
			if on
			else _tf("ui.dao_do.benchmark_btn", "Benchmark (24 Fights)")
		)


## True while an asynchronous arena benchmark is running.
func is_benchmark_busy() -> bool:
	return _benchmark_busy


## Runs the on-demand 24-fight reference benchmark (`GameQuery.benchmark_vs_reference`) and opens `BenchmarkPanel`.
func run_benchmark(samples: int = 24) -> Dictionary:
	if _benchmark_busy:
		return {}
	var n: int = maxi(1, samples)
	if benchmark_reader.is_valid():
		var raw: Variant = benchmark_reader.call(n)
		if raw is Dictionary:
			var rd: Dictionary = raw as Dictionary
			if bool(rd.get("_async", false)):
				set_benchmark_busy(true)
				return {}
			if rd.is_empty():
				return {}
			show_benchmark_result(rd)
			return _benchmark_data
	set_benchmark_busy(true)
	action_requested.emit("benchmark_vs_reference", [n])
	return {}


## Displays a pre-computed [method GameQuery.benchmark_vs_reference] result dictionary in `BenchmarkPanel`.
func show_benchmark_result(res: Dictionary) -> void:
	set_benchmark_busy(false)
	_benchmark_data = res.duplicate(true)
	if not _set_up:
		return
	_seeds_open = false
	_seeds_panel.visible = false
	_W.clear(_benchmark_box)
	var hdr := _W.hbox(_benchmark_box, 8, "BenchmarkHeader", true)
	var ic_tex: Texture2D = UiSymbols.tex("badge_combat_jian", colourblind)
	if ic_tex != null:
		var ic := _W.tex_rect(hdr, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var samp: int = int(res.get("samples", 24))
	var rlbl: String = str(res.get("realm_label", "")).strip_edges()
	var title_s: String = _tf(
		"ui.dao_do.benchmark_panel_title",
		"Arena Benchmark ({samples} Fights)",
		{"samples": samp}
	)
	if rlbl != "":
		title_s += " · " + rlbl
	_W.wlbl(hdr, title_s, 16, CLASS_COLOURS["notable"], &"", "BenchmarkTitle", true)
	var cls := _W.btn(
		hdr,
		"×",
		func(): _benchmark_panel.visible = false,
		"BenchmarkCloseBtn",
		&"",
		Vector2(26, 26),
		_t("ui.dao_do.cancel")
	)
	cls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_benchmark_box.add_child(HSeparator.new())
	if not bool(res.get("ok", false)):
		_W.wlbl(
			_benchmark_box,
			_tf("ui.dao_do.benchmark_unavailable", "Benchmark unavailable for the current build."),
			13,
			WARN_COLOUR,
			&"",
			"BenchmarkError"
		)
	else:
		for bspec in [
			["typical", _tf("ui.dao_do.benchmark_typical", "Typical Realm Foe")],
			["top_end", _tf("ui.dao_do.benchmark_top_end", "Top-End Realm Foe")],
		]:
			var bk: String = str(bspec[0])
			var blbl: String = str(bspec[1])
			var bd: Dictionary = Dictionary(res.get(bk, {}))
			var card := _W.panel(
				_benchmark_box,
				_W.sb(Color("#22150E"), Illustrated.BRASS_DIM, 1, 3, 8.0, 6.0),
				"BenchmarkBucket_" + bk,
				true
			)
			var bcol := _W.vbox(card, 2, "", true)
			_W.wlbl(bcol, blbl, 14, Illustrated.BONE, &"", "BucketTitle_" + bk)
			var line1: String = _tf(
				"ui.dao_do.benchmark_bucket_stats",
				"Win {win}% · Draw {draw}% · Score {score}% ± {ci}% (95% Wilson CI)",
				{
					"win": "%.1f" % float(bd.get("win_pct", 0.0)),
					"draw": "%.1f" % float(bd.get("draw_pct", 0.0)),
					"score": "%.1f" % float(bd.get("score_pct", 0.0)),
					"ci": "%.1f" % float(bd.get("ci_half", 0.0)),
				}
			)
			_W.wlbl(bcol, line1, 13, STAT_COLOUR, &"", "BucketStats_" + bk)
			var line2: String = _tf(
				"ui.dao_do.benchmark_bucket_detail",
				"{wins}W / {draws}D / {losses}L · Median {med}s · OOM {oom}%",
				{
					"wins": int(bd.get("wins", 0)),
					"draws": int(bd.get("draws", 0)),
					"losses": int(bd.get("losses", 0)),
					"med": "%.1f" % float(bd.get("median_s", 0.0)),
					"oom": "%.1f" % float(bd.get("oom_pct", 0.0)),
				}
			)
			_W.wlbl(bcol, line2, 12, NOTE_COLOUR, &"", "BucketDetail_" + bk)
	var note_s: String = _tf(
		"ui.dao_do.benchmark_pure_arena_note",
		"Pure-arena benchmark (exclude_consumables: consumables & talismans excluded; matches Power Rankings)."
	)
	_W.wlbl(_benchmark_box, note_s, 12, HINT_COLOUR, &"", "BenchmarkPureArenaNote")
	_style_wood_buttons(_benchmark_panel)
	var area: Vector2 = _floating_area()
	var pw: float = clampf(430.0, 340.0, area.x - 24.0)
	_benchmark_panel.custom_minimum_size = Vector2(pw, 0.0)
	_benchmark_panel.reset_size()
	var ph: float = minf(area.y - 24.0, _benchmark_box.get_combined_minimum_size().y + 24.0)
	_benchmark_panel.size = Vector2(pw, ph)
	_benchmark_panel.position = Vector2(maxf(12.0, area.x - pw - 14.0), 12.0)
	_benchmark_panel.visible = true


## Toggles the compact Build Seeds (Đạo Chủng) spiritual-root archetype guide panel (`Opus GP-04`).
func toggle_build_seeds() -> void:
	_seeds_open = not _seeds_open
	if not _set_up:
		return
	if not _seeds_open:
		_seeds_panel.visible = false
		_build_bar()
		return
	_benchmark_panel.visible = false
	_rebuild_build_seeds_panel()
	_build_bar()


func _rebuild_build_seeds_panel() -> void:
	_W.clear(_seeds_box)
	var hdr := _W.hbox(_seeds_box, 8, "BuildSeedsHeader", true)
	var ic_tex: Texture2D = UiSymbols.tex("sym_dao_mark", colourblind)
	if ic_tex != null:
		var ic := _W.tex_rect(hdr, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_W.wlbl(hdr, _tf("ui.dao_do.build_seeds_title", "Build Seeds (Đạo Chủng)"), 16, CLASS_COLOURS["notable"], &"", "BuildSeedsTitle", true)
	var cls := _W.btn(
		hdr,
		"×",
		func():
			_seeds_open = false
			_seeds_panel.visible = false
			_build_bar(),
		"BuildSeedsCloseBtn",
		&"",
		Vector2(26, 26),
		_t("ui.dao_do.cancel")
	)
	cls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_W.wlbl(
		_seeds_box,
		_tf("ui.dao_do.build_seeds_intro", "Suggested concept seeds drawn from your Spiritual Roots (optional guides, never locked classes)."),
		12,
		NOTE_COLOUR
	)
	_seeds_box.add_child(HSeparator.new())
	var purities: Dictionary = Dictionary(view.get("purities", {}))
	var ranked: Array = []
	var chaos_p: float = float(purities.get("hon_don", 0.0))
	for ek in ["kim", "moc", "thuy", "hoa", "tho"]:
		var pv: float = float(purities.get(ek, 0.0))
		if pv > 0.0:
			ranked.append({"id": ek, "purity": pv})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["purity"]) > float(b["purity"]))
	var pick_keys: Array[String] = []
	if chaos_p > 0.0 or ranked.size() >= 5:
		pick_keys.append("hon_don")
	for item in ranked.slice(0, 3):
		var k_id: String = str((item as Dictionary)["id"])
		if not pick_keys.has(k_id) and pick_keys.size() < 3:
			pick_keys.append(k_id)
	if pick_keys.is_empty():
		pick_keys = ["kim", "hoa", "thuy"]
	var seed_catalog := {
		"kim": {
			"title_key": "ui.dao_do.seed.kim.title",
			"title_fb": "Edge & Precision (Kiếm Phong)",
			"desc_key": "ui.dao_do.seed.kim.desc",
			"desc_fb": "Focus Crit, Pierce & Sword/Blade arts in Metal land; bridge into Fire burst or Earth counter-block.",
		},
		"moc": {
			"title_key": "ui.dao_do.seed.moc.title",
			"title_fb": "Vitality & Venom (Sinh Mộc)",
			"desc_key": "ui.dao_do.seed.moc.desc",
			"desc_fb": "Focus Regen, Poison/DoT & Companion sustain in Wood land; bridge into Water flow or Fire combustion.",
		},
		"thuy": {
			"title_key": "ui.dao_do.seed.thuy.title",
			"title_fb": "Flow & Control (Huyền Thủy)",
			"desc_key": "ui.dao_do.seed.thuy.desc",
			"desc_fb": "Focus Qi Regen, Art Speed & Ward/Ice control in Water land; bridge into Wood endurance or Metal edge.",
		},
		"hoa": {
			"title_key": "ui.dao_do.seed.hoa.title",
			"title_fb": "Blaze & Burst (Liệt Hỏa)",
			"desc_key": "ui.dao_do.seed.hoa.desc",
			"desc_fb": "Focus Attack%, Burn & Crit Damage in Fire land; bridge into Metal crit or Wood fuel.",
		},
		"tho": {
			"title_key": "ui.dao_do.seed.tho.title",
			"title_fb": "Bastion & Formation (Hậu Thổ)",
			"desc_key": "ui.dao_do.seed.tho.desc",
			"desc_fb": "Focus Ward, Block, Body Shield & Formation Power in Earth land; bridge into Metal thorns or Water sustain.",
		},
		"hon_don": {
			"title_key": "ui.dao_do.seed.hon_don.title",
			"title_fb": "Five-Element Convergence (Hỗn Độn)",
			"desc_key": "ui.dao_do.seed.hon_don.desc",
			"desc_fb": "Blend multi-element conversion & Penetration from the Central Hub toward the Chaos Gate.",
		},
	}
	for sk in pick_keys:
		var spec: Dictionary = Dictionary(seed_catalog.get(sk, {}))
		if spec.is_empty():
			continue
		var card := _W.panel(
			_seeds_box,
			_W.sb(Color("#22150E"), Illustrated.BRASS_DIM, 1, 3, 8.0, 6.0),
			"BuildSeedCard_" + sk,
			true
		)
		var scol := _W.vbox(card, 2, "", true)
		var srow := _W.hbox(scol, 6, "", true)
		var el_tex: Texture2D = UiSymbols.tex("elem:" + sk, colourblind)
		if el_tex != null:
			var etr := _W.tex_rect(srow, el_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			etr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var p_val: float = float(purities.get(sk, 0.0))
		var hdr_s: String = _tf(str(spec["title_key"]), str(spec["title_fb"]))
		if p_val > 0.0:
			hdr_s += " (%.0f)" % p_val
		_W.wlbl(srow, hdr_s, 14, STAT_COLOUR, &"", "SeedTitle_" + sk, true)
		_W.wlbl(scol, _tf(str(spec["desc_key"]), str(spec["desc_fb"])), 12, Illustrated.BONE, &"", "SeedDesc_" + sk)
	_style_wood_buttons(_seeds_panel)
	var area: Vector2 = _floating_area()
	var pw: float = clampf(400.0, 320.0, area.x - 24.0)
	_seeds_panel.custom_minimum_size = Vector2(pw, 0.0)
	_seeds_panel.reset_size()
	var ph: float = minf(area.y - 24.0, _seeds_box.get_combined_minimum_size().y + 24.0)
	_seeds_panel.size = Vector2(pw, ph)
	_seeds_panel.position = Vector2(maxf(12.0, area.x - pw - 14.0), 12.0)
	_seeds_panel.visible = true


func _on_side_tree_plan_changed() -> void:
	_invalidate_plan_delta_cache()
	_build_bar()


func _on_way_plan_changed() -> void:
	_invalidate_plan_delta_cache()
	_build_bar()


func _close_transient_hover_tips() -> void:
	if on_canvas_hover.is_valid():
		on_canvas_hover.call()


func _build() -> void:
	pass


## Builds the rich `TooltipLayer` content dictionary for the `D1 Points` counter badge.
func points_tooltip_content(_at: Vector2 = Vector2.INF) -> Dictionary:
	var v: Dictionary = view
	var pts: int = int(v.get("points", 0))
	var open_marks: int = int(v.get("open_marks_count", maxi(0, Array(v.get("open", [])).size() - 1)))
	var side_spent: int = int(v.get("side_tree_points_spent", _side_view_data.get("side_tree_points_spent", 0)))
	var way_spent: int = int(v.get("way_points_spent", _ways_view_data.get("way_points_spent", 0)))
	var total_pts: int = int(v.get("points_total", pts + open_marks + side_spent + way_spent))
	var lines: Array = [
		_t(
			"ui.way.shared_pool_line",
			{"total": total_pts, "dao": open_marks, "side": side_spent, "way": way_spent, "unspent": pts}
		)
	]
	var src_parts := PackedStringArray()
	for ns in Array(v.get("next_sources", [])):
		if ns is Dictionary:
			src_parts.append(
				"%s (+%d)" % [str((ns as Dictionary).get("label", "")), int((ns as Dictionary).get("points", 0))]
			)
	if not src_parts.is_empty():
		lines.append(_t("ui.dao_do.next_sources", {"p0": ", ".join(src_parts)}))
	if _active_tab == TAB_DAO_DO and (not _plan.is_empty() or not _mastery_plan.is_empty()):
		var psum: Array = plan_summary_reader.call(_plan) if plan_summary_reader.is_valid() else []
		lines.append(_t("ui.dao_do.pending_ao_o_plan_pts", {"p0": _plan.size()}))
		var pdelta: Dictionary = _current_plan_delta()
		var pdelta_line: String = _format_plan_delta_line(pdelta)
		if pdelta_line != "":
			lines.append("  " + pdelta_line)
		if psum.is_empty():
			lines.append("  " + _t("ui.dao_do.travel_effect_marks_queued"))
		else:
			for pl in psum.slice(0, 6):
				lines.append("  " + format_stat_line(str(pl), _loc()))
	elif _active_tab == TAB_SIDE_TREES and _side_tree_view.has_uncommitted():
		lines.append(_t("ui.dao_do.pending_side_tree_plan_pts", {"p0": _side_tree_view.plan().size()}))
		for sl in _side_tree_view.pending_plan_stat_lines().slice(0, 6):
			lines.append("  " + str(sl))
	elif _active_tab == TAB_THE_WAY and _way_graph_view.has_uncommitted():
		lines.append(
			_t(
				"ui.way.pending_way_plan_pts",
				{"nodes": _way_graph_view.plan_node_count(), "pts": _way_graph_view.plan_cost()}
			)
		)
		for wl in _way_graph_view.pending_plan_stat_lines().slice(0, 6):
			lines.append("  " + str(wl))
	var bt: Dictionary = Dictionary(v.get("bt_tree_summary", {}))
	var k_str: String = "%.0f" % float(bt.get("k", 8.0))
	var bt_line: String = _t(
		"ui.dao_do.breakthrough_curve_bt_tree_raw_curved_k",
		{
			"p0": "%.1f" % float(bt.get("raw_sum", 0.0)),
			"p1": "%.1f" % float(bt.get("curved_bt_tree", 0.0)),
			"p2": k_str
		}
	)
	bt_line = (
		bt_line
		. replace(" (bt_tree)", "")
		. replace("(bt_tree)", "")
		. replace("(k = %s)" % k_str, "(diminishing returns)")
	)
	lines.append(bt_line)
	var bt_ext_dict: Dictionary = Dictionary(v.get("breakthrough_extras", {}))
	for sk_l in _Preflight.format_breakthrough_soft_knee_lines(bt_ext_dict, _loc()):
		lines.append("  " + sk_l)
	var caps: Array = Array(v.get("capabilities", []))
	if caps.is_empty():
		lines.append(_t("ui.dao_do.capabilities_none_held_yet"))
	else:
		lines.append(_t("ui.dao_do.held_capabilities", {"p0": caps.size()}))
		for raw_cap in caps:
			if not (raw_cap is Dictionary):
				continue
			var cap_d: Dictionary = raw_cap as Dictionary
			var cname: String = str(cap_d.get("name_en", cap_d.get("name", "?")))
			lines.append(
				(
					("  {sym:status_lock} %s — {bad:SUPPRESSED}: %s" % [cname, str(cap_d.get("reason", _t("ui.dao_do.suppressed")))])
					if bool(cap_d.get("suppressed", false))
					else ("  %s: %s" % [cname, str(cap_d.get("rule_text", ""))])
				)
			)
	var next_line: String = str(v.get("next_points", ""))
	var summary_line: String = (
		_t("ui.way.shared_pool_summary")
		if not src_parts.is_empty()
		else (next_line if next_line != "" else _t("ui.way.shared_pool_summary"))
	)
	return {
		"id": "dao_do_points_summary",
		"icon": "win_dao_do",
		"title": _t("ui.dao_do.ao_o_points_shared_pool"),
		"fact":
		_t(
			"ui.way.shared_pool_fact",
			{"unspent": points_text(pts, _loc()), "dao": open_marks, "side": side_spent, "way": way_spent}
		),
		"summary": summary_line,
		"lines": lines
	}


static func _pad_box(
	bg: Color, border: Color, bw: int = 1, rad: int = 3, px: float = 10.0, py: float = 4.0
) -> StyleBoxFlat:
	var sb := Illustrated.box(bg, border, bw, 0.0, rad)
	sb.content_margin_left = px
	sb.content_margin_right = px
	sb.content_margin_top = py
	sb.content_margin_bottom = py
	return sb


func _build_bar() -> void:
	_detach_keepers()
	_view_overlay = null
	_W.clear(header)
	var v: Dictionary = view
	var is_main: bool = _active_tab == TAB_DAO_DO
	var is_side: bool = _active_tab == TAB_SIDE_TREES
	var is_way: bool = _active_tab == TAB_THE_WAY
	var node_cost: int = _plan.size()
	var mastery_cost: int = _mastery_plan.size()
	var cost: int = (
		node_cost if is_main else (_side_tree_view.plan().size() if is_side else _way_graph_view.plan_cost())
	)
	var pts: int = int(v.get("points", 0))
	var mastery_budget: int = int(v.get("mastery_budget", 0))
	var mastery_rem: int = int(v.get("mastery_remaining", 0))
	var mastery_rem_after: int = maxi(0, mastery_rem - mastery_cost)
	var open_marks: int = int(v.get("open_marks_count", maxi(0, Array(v.get("open", [])).size() - 1)))
	var side_spent: int = int(v.get("side_tree_points_spent", _side_view_data.get("side_tree_points_spent", 0)))
	var way_spent: int = int(v.get("way_points_spent", _ways_view_data.get("way_points_spent", 0)))
	var side_count: int = Array(_side_view_data.get("trees", [])).size()
	var way_count: int = Array(_ways_view_data.get("ways", [])).size()
	var is_compact: bool = _is_compact_vp()
	var icon_px: int = 14 if is_compact else 16
	var btn_pad_x: float = 3.0 if is_compact else 10.0
	var strip_col := _W.panel_vbox(
		header,
		_W.sb(Color("#1E120C"), Color(Illustrated.BRASS_DIM, 0.75), 1, 3, 2.0 if is_compact else 10.0, 4.0),
		4,
		"ToolbarStrip"
	)
	var vw: float = get_viewport_rect().size.x
	var use_flow: bool = vw > 0.0 and vw < 1260.0
	var row_sep: int = 2 if is_compact else 6
	var row: Container = _W.hflow(strip_col, row_sep, 4, "ToolbarRow") if use_flow else _W.hbox(strip_col, row_sep, "ToolbarRow")
	var group := func(gname: String) -> HBoxContainer:
		var gsb := Illustrated.recess(Color("#2A1A12"), Color(Illustrated.BRASS_DIM, 0.65), 1, 0.0, 3)
		gsb.content_margin_left = 2.0 if is_compact else 8.0
		gsb.content_margin_right = 2.0 if is_compact else 8.0
		gsb.content_margin_top = 4.0
		gsb.content_margin_bottom = 4.0
		var plate := _W.panel(row, gsb, "Group_" + gname)
		_W.ctl(plate, {"sfv": Control.SIZE_FILL, "min": Vector2(0, TOOLBAR_GROUP_H)})
		var h := _W.hbox(plate, TOOLBAR_GAP)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		return h
	var add_spacer := func() -> void:
		if not use_flow:
			var sp := Control.new()
			_W.ctl(sp, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
			row.add_child(sp)
	var g_tabs: HBoxContainer = group.call("tabs")
	g_tabs.name = "DaoDoTabBar"
	var way_tab_lbl: String = (
		_t("ui.dao_do.tab.the_way_count", {"count": way_count}) if way_count > 0 else _t("ui.dao_do.tab.the_way")
	)
	var has_fifth_slot: bool = (
		bool(_ways_view_data.get("has_fifth_dao_slot", false)) or str(_ways_view_data.get("avatar_way_id", "")) != ""
	)
	var way_tab_tip: String = (
		("%s %s" % [_t("ui.way.tab_tooltip"), _t("ui.way.avatar_stat_notice")])
		if has_fifth_slot
		else _t("ui.way.tab_tooltip")
	)
	for tab_spec in [
		[TAB_DAO_DO, _t("ui.dao_do.ao_o"), _t("ui.dao_do.main_frozen_v5_ao_o_passive_tree_8_051_nodes"), "win_dao_do"],
		[
			TAB_SIDE_TREES,
			_t("ui.dao_do.side_trees", {"p0": side_count}) if side_count > 0 else _t("ui.dao_do.side_trees_2"),
			_t("ui.dao_do.cultivation_technique_and_tree_bearing_item"),
			"win_codex"
		],
		[TAB_THE_WAY, way_tab_lbl, way_tab_tip, "way_icon"]
	]:
		var tid: String = str(tab_spec[0])
		var is_cur_tab: bool = _active_tab == tid
		var tb := _W.btn(
			g_tabs,
			str(tab_spec[1]),
			Callable() if is_cur_tab else switch_tab.bind(tid),
			"Tab_" + tid,
			&"",
			Vector2(0, TOOLBAR_CONTROL_H),
			{"title": str(tab_spec[1]), "summary": str(tab_spec[2])},
			is_cur_tab
		)
		if str(tab_spec[3]) == "way_icon":
			_set_btn_tex(tb, _way_tab_icon_texture(), icon_px)
		else:
			_set_btn_icon(tb, str(tab_spec[3]), icon_px)
		tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_cur_tab:
			tb.set_meta(&"active_start", true)
			tb.accessibility_name = tb.text + ", " + _t("ui.dao_do.active_tab")
		else:
			tb.accessibility_name = _t("ui.dao_do.switch_to_tab", {"p0": tb.text})
	var g_pts: HBoxContainer = group.call("points")
	var pts_line: String = (
		_t("ui.dao_do.unspent", {"p0": points_text(pts, _loc())})
		+ "  ·  "
		+ _t("ui.way.points_breakdown_short", {"dao": open_marks, "side": side_spent, "way": way_spent})
	)
	if cost > 0:
		pts_line += (
			"  ·  "
			+ _t(
				"ui.dao_do.plan",
				{
					"p0": cost,
					"p1": _t("ui.dao_do.covered") if cost <= pts else _t("ui.dao_do.short", {"p0": cost - pts})
				}
			)
		)
	_counters.text = pts_line
	_counters.theme_type_variation = &"WoodHeading"
	_W.ctl(
		_counters,
		{
			"fs": 14 if is_compact else 16,
			"valign": VERTICAL_ALIGNMENT_CENTER,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_STOP,
			"fm": Control.FOCUS_ALL,
			"a11y": pts_line + ". " + _t("ui.dao_do.press_q_or_f2_for_point_sources_breakthrough"),
			"tip": points_tooltip_content
		}
	)
	g_pts.add_child(_counters)
	if is_main:
		var g_mast: HBoxContainer = group.call("mastery")
		var has_unlocked: bool = not _effective_unlocked_mastery_clusters().is_empty()
		_mastery_badge.name = "MasteryBadge"
		_mastery_badge.toggle_mode = true
		_mastery_badge.set_pressed_no_signal(_mastery_mode)
		_mastery_badge.text = (
			_t(
				(
					("ui.dao_do.mastery.mode_badge_staged" if mastery_cost > 0 else "ui.dao_do.mastery.mode_badge")
					if _mastery_mode
					else ("ui.dao_do.mastery.badge_staged" if mastery_cost > 0 else "ui.dao_do.mastery.badge")
				),
				{
					"remaining": mastery_rem_after if mastery_cost > 0 else mastery_rem,
					"budget": mastery_budget,
					"staged": mastery_cost
				}
			)
			. replace("◆", "")
			. replace("◈", "")
			. strip_edges()
		)
		_set_btn_icon(_mastery_badge, "badge_star_dao", icon_px)
		_W.ctl(
			_mastery_badge,
			{
				"min": Vector2(0, TOOLBAR_CONTROL_H),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"mf": Control.MOUSE_FILTER_STOP,
				"fm": Control.FOCUS_ALL,
				"fs": 13 if is_compact else 15,
				"a11y": _t("ui.dao_do.mastery.badge_a11y", {"remaining": mastery_rem_after, "budget": mastery_budget}),
				"tip": mastery_badge_tooltip_content
			}
		)
		var m_norm: StyleBoxFlat = (
			_pad_box(ACTIVE_START_BG, ACTIVE_START_BORDER, 2, 3, btn_pad_x)
			if _mastery_mode
			else (
				_pad_box(Color("#2B1C12"), Color("#D9B25F"), 1, 3, btn_pad_x)
				if (mastery_rem_after > 0 and has_unlocked)
				else _pad_box(Color("#241710"), Color(Illustrated.BRASS_DIM, 0.85), 1, 3, btn_pad_x)
			)
		)
		var m_hov: StyleBoxFlat = (
			_pad_box(Color("#422A1B"), Color("#F3CE74"), 2, 3, btn_pad_x)
			if _mastery_mode
			else (
				_pad_box(Color("#382417"), Color("#F2CE74"), 1, 3, btn_pad_x)
				if (mastery_rem_after > 0 and has_unlocked)
				else _pad_box(Color("#322016"), Illustrated.BRASS, 1, 3, btn_pad_x)
			)
		)
		var m_fc: Color = Color("#FFE89C") if _mastery_mode else (STAT_COLOUR if mastery_rem_after > 0 else HINT_COLOUR)
		_W.apply_btn_styles(
			_mastery_badge,
			m_norm,
			m_hov,
			m_norm if _mastery_mode else m_hov,
			null,
			false,
			{
				"c": m_fc,
				"p":
				(
					Color("#FFE89C")
					if _mastery_mode
					else (STAT_COLOUR if (mastery_rem_after > 0 and has_unlocked) else Illustrated.BONE)
				),
				"h": Illustrated.BONE,
				"hp": Illustrated.BONE
			},
			0,
			m_hov
		)
		if not _mastery_badge.pressed.is_connected(_on_mastery_badge_pressed):
			_mastery_badge.pressed.connect(_on_mastery_badge_pressed)
		g_mast.add_child(_mastery_badge)
	add_spacer.call()
	if is_main or is_way:
		var g_find: HBoxContainer = group.call("search")
		_search.custom_minimum_size = Vector2(148.0 if is_compact else 188.0, TOOLBAR_CONTROL_H)
		g_find.add_child(_search)
		g_find.add_child(_search_prev)
		g_find.add_child(_search_next)
		_count.theme_type_variation = &"WoodLabel"
		_W.ctl(_count, {"sfv": Control.SIZE_SHRINK_CENTER, "vis": _count.text != ""})
		g_find.add_child(_count)
		_sync_search_nav()
	var g_plan: HBoxContainer = group.call("plan")
	_apply.text = (
		_t("ui.dao_do.mastery.apply_btn", {"count": mastery_cost})
		if (is_main and mastery_cost > 0 and node_cost == 0)
		else (
			_t("ui.dao_do.mastery.apply_both_btn", {"marks": node_cost, "masteries": mastery_cost})
			if (is_main and mastery_cost > 0 and node_cost > 0)
			else _t("ui.dao_do.apply", {"p0": cost})
		)
	)
	var why: String = ""
	if locked:
		why = _t("ui.window.locked_event_waits")
	elif is_main:
		if node_cost == 0 and mastery_cost == 0:
			why = _t("ui.dao_do.click_marks_to_plan_a_route_first")
		elif node_cost > pts:
			why = _t(
				"ui.dao_do.the_plan_costs_you_have_rule_3_nothing_is_sp",
				{"p0": points_text(node_cost, _loc()), "p1": pts}
			)
		elif mastery_cost > mastery_rem:
			why = _t("ui.dao_do.mastery.shortfall", {"staged": mastery_cost, "remaining": mastery_rem})
	elif cost == 0:
		why = _t(
			"ui.dao_do.select_a_side_tree_node_to_plan_a_rank_first" if is_side else "ui.way.click_nodes_to_plan_first"
		)
	elif cost > pts:
		why = _t("ui.dao_do.the_plan_costs_you_have_rule_3_nothing_is_sp", {"p0": points_text(cost, _loc()), "p1": pts})
	_apply.disabled = why != ""
	_apply.theme_type_variation = &"CommitButton"
	_set_btn_icon(_apply, "seal_way_mastered", icon_px)
	_W.ctl(
		_apply,
		{
			"min": Vector2(0, TOOLBAR_CONTROL_H),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"a11y": _apply.text + ((": " + why) if why != "" else ""),
			"tip": _apply_tooltip.bind(why, _active_tab)
		}
	)
	if not _apply.pressed.is_connected(_arm_apply):
		_apply.pressed.connect(_arm_apply)
	g_plan.add_child(_apply)
	_reset.text = _t("ui.dao_do.reset")
	_reset.disabled = (node_cost == 0 and mastery_cost == 0) if is_main else (cost == 0)
	_W.ctl(
		_reset,
		{
			"min": Vector2(0, TOOLBAR_CONTROL_H),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"tip": _t("ui.dao_do.clears_the_current_uncommitted_plan")
		}
	)
	if not _reset.pressed.is_connected(reset_plan):
		_reset.pressed.connect(reset_plan)
	g_plan.add_child(_reset)
	if is_main or is_way:
		# Float zoom/camera controls in a translucent bottom-left pill overlay on top of the canvas (freeing a toolbar row)
		# while keeping Group_view parented under strip_col so header queries and theme passes find it cleanly.
		var view_sb := _W.sb(
			Color("#1A100B", 0.88),
			Color(Illustrated.BRASS, 0.78),
			1,
			6,
			10.0,
			4.0,
			6,
			Color(0.03, 0.015, 0.008, 0.50)
		)
		var view_plate := _W.panel(strip_col, view_sb, "Group_view")
		view_plate.top_level = true
		view_plate.z_index = 4
		_W.ctl(view_plate, {"sfv": Control.SIZE_FILL, "min": Vector2(0, TOOLBAR_GROUP_H)})
		var g_view := _W.hbox(view_plate, TOOLBAR_GAP)
		g_view.alignment = BoxContainer.ALIGNMENT_CENTER
		g_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var view_btns: Array = (
			[
				["−", func(): _canvas.zoom_by(1.0 / 1.4), _t("ui.dao_do.zoom_out"), ""],
				["+", func(): _canvas.zoom_by(1.4), _t("ui.dao_do.zoom_in"), ""],
				[_t("ui.dao_do.whole_tree"), func(): _canvas.fit(), _t("ui.dao_do.fit_the_whole_ao_o_0"), "zoom_fit"],
				[
					_t("ui.dao_do.my_marks"),
					func(): _canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0))),
					_t("ui.dao_do.centre_on_your_open_marks_home"),
					"status_star"
				]
			]
			if is_main
			else [
				["−", func(): _way_graph_view.zoom_by(1.0 / 1.35), _t("ui.dao_do.zoom_out"), ""],
				["+", func(): _way_graph_view.zoom_by(1.35), _t("ui.dao_do.zoom_in"), ""],
				[_t("ui.way.whole_way"), func(): _way_graph_view.fit_graph(), _t("ui.way.fit_whole_way_tip"), "zoom_fit"],
				[_t("ui.way.my_nodes"), func(): _way_graph_view.centre_on_open(), _t("ui.way.centre_open_way_tip"), "status_star"]
			]
		)
		for zb in view_btns:
			var label_s: String = str(zb[0])
			var vb: Button = _W.btn(
				g_view,
				label_s,
				zb[1],
				"",
				&"",
				Vector2(TOOLBAR_CONTROL_H if label_s.length() <= 1 else 0.0, TOOLBAR_CONTROL_H),
				str(zb[2])
			)
			vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if str(zb[3]) != "":
				_set_btn_icon(vb, str(zb[3]), 16)
		_view_overlay = view_plate
		_position_view_overlay.call_deferred()
	if _armed == "apply":
		var prompt_s: String
		if is_way:
			prompt_s = _t(
				"ui.way.confirm_apply_prompt",
				{"nodes": _way_graph_view.plan_node_count(), "pts": points_text(cost, _loc())}
			)
		elif is_main and mastery_cost > 0:
			var m_unit: String = _t(
				"ui.dao_do.mastery.unit_one" if mastery_cost == 1 else "ui.dao_do.mastery.unit_many"
			)
			prompt_s = (
				_t("ui.dao_do.mastery.confirm_apply_prompt", {"count": mastery_cost, "unit": m_unit})
				if node_cost == 0
				else _t(
					"ui.dao_do.mastery.confirm_apply_both_prompt",
					{
						"marks": node_cost,
						"pts": points_text(node_cost, _loc()),
						"masteries": mastery_cost,
						"unit": m_unit
					}
				)
			)
		else:
			var noun: String = _t(
				(
					("ui.dao_do.mark" if cost == 1 else "ui.dao_do.marks")
					if is_main
					else ("ui.dao_do.rank" if cost == 1 else "ui.dao_do.ranks")
				)
			)
			prompt_s = "%d %s (%s) — %s" % [
				cost, noun, points_text(cost, _loc()), _t("ui.dao_do.respec_footer_note")
			]
		_confirm_row(
			prompt_s,
			[
				[_t("ui.dao_do.confirm"), "ConfirmApply", _apply_plan],
				[_t("ui.dao_do.cancel"), "CancelApply", cancel_inline]
			],
			strip_col
		)
	elif _armed == "leave":
		var total_pending: int = _plan.size() + _side_tree_view.plan().size() + _way_graph_view.plan_cost()
		var leave_msg: String = (
			_t("ui.dao_do.mastery.leave_prompt", {"marks": total_pending, "masteries": _mastery_plan.size()})
			if not _mastery_plan.is_empty()
			else _t(
				"ui.dao_do.you_have_a_pending_plan_of_keep_it_for_next",
				{"p0": total_pending, "p1": _t("ui.dao_do.point_2" if total_pending == 1 else "ui.dao_do.points")}
			)
		)
		_confirm_row(
			leave_msg,
			[
				[_t("ui.dao_do.keep_the_plan"), "Leave_keep", _leave_choice.bind("keep")],
				[_t("ui.dao_do.discard"), "Leave_discard", _leave_choice.bind("discard")],
				[_t("ui.dao_do.cancel"), "Leave_stay", _leave_choice.bind("stay")]
			],
			strip_col
		)
	elif _armed.begins_with("switch_tab:"):
		var target_tab: String = _armed.substr("switch_tab:".length())
		var tab_pending: int = (node_cost + mastery_cost) if is_main else cost
		_confirm_row(
			_t(
				"ui.dao_do.you_have_an_uncommitted_plan_of_on_this_tab",
				{"p0": tab_pending, "p1": _t("ui.dao_do.point_2" if tab_pending == 1 else "ui.dao_do.points")}
			),
			[
				[_t("ui.dao_do.keep"), "Switch_keep", _switch_tab_choice.bind(target_tab, "keep")],
				[_t("ui.dao_do.discard"), "Switch_discard", _switch_tab_choice.bind(target_tab, "discard")],
				[_t("ui.dao_do.cancel"), "Switch_cancel", _switch_tab_choice.bind(target_tab, "cancel")]
			],
			strip_col
		)
	if _plan_error_text != "":
		var err_banner := _W.panel(
			strip_col,
			_W.sb(Color("#3D1619"), Color("#E67A6E"), 2, 4, 8.0, 4.0),
			"PlanApplyErrorBanner",
			true
		)
		var err_row := _W.hbox(err_banner, 6, "", true)
		var err_tex: Texture2D = UiSymbols.tex("status_warn", colourblind)
		if err_tex != null:
			var eic := _W.tex_rect(err_row, err_tex, Vector2(15, 15))
			eic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			eic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var err_lbl := _W.wlbl(err_row, _plan_error_text, 12, Color("#FFE5E5"), &"", "PlanApplyErrorLabel", true)
		err_lbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_filter_btns.clear()
	if not is_main and ((_active_tab == TAB_THE_WAY and _way_graph_view.has_uncommitted()) or (_active_tab == TAB_SIDE_TREES and _side_tree_view.has_uncommitted())):
		var sub_delta: Dictionary = _current_plan_delta()
		var sub_delta_line: String = format_build_delta_ribbon(sub_delta, _loc())
		if sub_delta_line != "":
			var sub_row := _W.hbox(strip_col, 6, "SubTabPlanDeltaRow")
			var sdp_v: float = float(sub_delta.get("delta_power", 0.0))
			var sdp_bg: Color = Color("#173623") if sdp_v > 0.5 else (Color("#3D1619") if sdp_v < -0.5 else Color("#2A1A12"))
			var sdp_bd: Color = Color("#55C280") if sdp_v > 0.5 else (Color("#E06668") if sdp_v < -0.5 else Illustrated.BRASS_DIM)
			var sdp_fg: Color = Color("#DCFAEA") if sdp_v > 0.5 else (Color("#FFE5E5") if sdp_v < -0.5 else Color("#F4E5C0"))
			if colourblind:
				if sdp_v > 0.5:
					sdp_bg = Color("#122B42")
					sdp_bd = Color("#5AB4E8")
					sdp_fg = Color("#E2F4FF")
				elif sdp_v < -0.5:
					sdp_bg = Color("#42200C")
					sdp_bd = Color("#F08A38")
					sdp_fg = Color("#FFEAD6")
			_W.icon_pill(sub_row, "rating", sub_delta_line, sdp_bg, sdp_bd, sdp_fg, 11, 14, "PlanDeltaBadge")
	if is_main:
		var frow: Container = (
			_W.hflow(strip_col, 4, 3, "SearchFilterRow") if use_flow else _W.hbox(strip_col, 4, "SearchFilterRow")
		)
		var flbl := _W.lbl(frow, _t("ui.dao_do.filter_label"), 12, HINT_COLOUR, false, &"WoodLabel", "FilterRowLabel")
		flbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var f_tip: String = _t("ui.dao_do.filter_tip")
		for fspec in SEARCH_FILTERS:
			var fid: String = str(fspec["id"])
			var fb := _W.btn(
				frow,
				_t(str(fspec["key"])),
				set_search_filter.bind(fid),
				"FilterChip_" + fid,
				&"",
				Vector2(0, 26),
				f_tip
			)
			fb.toggle_mode = true
			fb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fb.set_meta(&"keep_custom_style", true)
			_filter_btns[fid] = fb
		_sync_filter_chip_styles()
		if not _plan.is_empty() or not _mastery_plan.is_empty():
			var bar_delta: Dictionary = _current_plan_delta()
			var bar_delta_line: String = _format_plan_delta_line(bar_delta)
			if bar_delta_line != "":
				var dp_v: float = float(bar_delta.get("delta_power", 0.0))
				var dp_bg: Color = Color("#173623") if dp_v > 0.5 else (Color("#3D1619") if dp_v < -0.5 else Color("#2A1A12"))
				var dp_bd: Color = Color("#55C280") if dp_v > 0.5 else (Color("#E06668") if dp_v < -0.5 else Illustrated.BRASS_DIM)
				var dp_fg: Color = Color("#DCFAEA") if dp_v > 0.5 else (Color("#FFE5E5") if dp_v < -0.5 else Color("#F4E5C0"))
				if colourblind:
					if dp_v > 0.5:
						dp_bg = Color("#122B42")
						dp_bd = Color("#5AB4E8")
						dp_fg = Color("#E2F4FF")
					elif dp_v < -0.5:
						dp_bg = Color("#42200C")
						dp_bd = Color("#F08A38")
						dp_fg = Color("#FFEAD6")
				_W.icon_pill(frow, "rating", bar_delta_line, dp_bg, dp_bd, dp_fg, 11, 14, "PlanDeltaBadge")
		var tool_sp := Control.new()
		tool_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tool_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frow.add_child(tool_sp)
		var seeds_btn := _W.btn(
			frow,
			_tf("ui.dao_do.build_seeds_btn", "Build Seeds (Đạo Chủng)"),
			toggle_build_seeds,
			"BuildSeedsBtn",
			&"",
			Vector2(0, 26),
			{
				"title": _tf("ui.dao_do.build_seeds_title", "Build Seeds (Đạo Chủng)"),
				"summary": _tf(
					"ui.dao_do.build_seeds_tip",
					"Concept directions matched to your Spiritual Roots to help shape your build."
				),
			}
		)
		seeds_btn.toggle_mode = true
		seeds_btn.set_pressed_no_signal(_seeds_open)
		seeds_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_set_btn_icon(seeds_btn, "sym_dao_mark", 14)
		var bench_btn := _W.btn(
			frow,
			(
				_tf("ui.dao_do.benchmark_running", "Running benchmark...")
				if _benchmark_busy
				else _tf("ui.dao_do.benchmark_btn", "Benchmark (24 Fights)")
			),
			run_benchmark.bind(24),
			"BenchmarkBtn",
			&"",
			Vector2(0, 26),
			{
				"title": _tf("ui.dao_do.benchmark_title", "Arena Benchmark (24 Fights)"),
				"summary": _tf(
					"ui.dao_do.benchmark_tip",
					"Simulates 24 pure-arena fights each against Typical and Top-End realm references (excludes consumables)."
				),
			},
			locked or _benchmark_busy
		)
		bench_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_set_btn_icon(bench_btn, "badge_combat_jian", 14)
	var starts: Array = Array(v.get("starts", []))
	if is_main and bool(v.get("can_change_start", false)) and starts.size() > 1:
		_W.rule(strip_col, Color(Illustrated.BRASS_DIM, 0.35), 1.0)
		var sr := _W.hbox(strip_col, TOOLBAR_GAP, "StartRow")
		sr.alignment = BoxContainer.ALIGNMENT_BEGIN
		_W.lbl(sr, _t("ui.dao_do.start_until_your_first_mark"), 0, null, false, &"WoodLabel").size_flags_vertical = (
			Control.SIZE_SHRINK_CENTER
		)
		for st in starts:
			var st_d: Dictionary = st as Dictionary
			var is_current: bool = bool(st_d.get("current", false))
			var key: String = str(st_d.key)
			var armed_here: bool = _armed == "start:" + key
			var b3 := _W.btn(
				sr,
				(
					_t("ui.dao_do.confirm_start_at", {"p0": str(st_d.name)})
					if armed_here
					else (str(st_d.name) + (" ✓" if is_current else ""))
				),
				_choose_start.bind(key) if armed_here else _arm.bind("start:" + key),
				"Start_" + key,
				&"",
				Vector2(0, TOOLBAR_CONTROL_H),
				_start_preview_tip(st_d),
				is_current or locked
			)
			b3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var st_sym: String = _start_elem_symbol(key)
			if st_sym != "":
				_set_btn_icon(b3, st_sym, icon_px)
			if is_current:
				b3.set_meta(&"active_start", true)
				b3.accessibility_name = str(st_d.name) + ", " + _t("ui.dao_do.selected")
	_wood_disabled()


func _apply_tooltip(_at: Vector2, why: String, tab_id: String) -> Dictionary:
	if why != "":
		return {"title": _t("ui.dao_do.apply_the_plan"), "summary": why}
	var lines: Array = (
		plan_summary_reader.call(_plan)
		if (tab_id == TAB_DAO_DO and plan_summary_reader.is_valid())
		else (
			_side_tree_view.pending_plan_stat_lines()
			if tab_id == TAB_SIDE_TREES
			else (_way_graph_view.pending_plan_stat_lines() if tab_id == TAB_THE_WAY else [])
		)
	)
	if tab_id == TAB_DAO_DO:
		var apply_delta: Dictionary = _current_plan_delta()
		var apply_delta_s: String = _format_plan_delta_line(apply_delta)
		if apply_delta_s != "":
			lines = [apply_delta_s] + lines
	var sum_s: String = (
		_t("ui.dao_do.commits_the_planned_side_tree_ranks_from_the")
		if tab_id == TAB_SIDE_TREES
		else (
			_t("ui.way.apply_plan_tip", {"cost": _way_graph_view.node_cost()})
			if tab_id == TAB_THE_WAY
			else _t("ui.dao_do.respec_footer_note")
		)
	)
	return {"title": _t("ui.dao_do.apply_the_plan"), "summary": sum_s, "lines": lines}


func _start_preview_tip(st: Dictionary) -> Dictionary:
	var prev: Dictionary = Dictionary(st.get("preview_9pt", {}))
	var lines: Array = []
	if int(prev.get("node_count", 0)) > 0:
		lines.append(
			_t(
				"ui.dao_do.within_9_pts_marks_across_clusters",
				{"p0": int(prev.get("node_count", 0)), "p1": int(prev.get("clusters", 0))}
			)
		)
	for pair in [
		["notables", "ui.dao_do.nearby_notables"],
		["keystones", "ui.dao_do.nearby_keystone"],
		["stat_families", "ui.dao_do.stat_focus"]
	]:
		var arr: Array = Array(prev.get(pair[0], []))
		if not arr.is_empty():
			lines.append(_t(pair[1], {"p0": ", ".join(PackedStringArray(arr))}))
	return {
		"id": "start_preview_" + str(st.get("key", "")),
		"title": str(st.get("name", "")),
		"fact": area_label(str(st.get("land", "el:" + str(st.get("key", "")))), _loc()),
		"summary": str(prev.get("summary", _t("ui.dao_do.choose_your_starting_homeland_on_the_ao_o_pe"))),
		"lines": lines
	}


func _wood_disabled() -> void:
	_style_wood_buttons(header)


func _confirm_row(text: String, buttons: Array, parent: Control = null) -> void:
	var r := _W.hflow(parent if parent != null else header, TOOLBAR_GAP, 4)
	_W.ctl(_W.lbl(r, text, 0, null, false, &"WoodLabel"), {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": text})
	var last: Button = null
	for b in buttons:
		last = _W.btn(r, str(b[0]), b[2], str(b[1]), &"", Vector2(0, TOOLBAR_CONTROL_H))
		last.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if last != null:
		focus_later(last)


## The leave prompt (FullScreenHost asks before going back while a plan is pending). Returns true when it showed.
func ask_leave() -> bool:
	if not has_uncommitted():
		return false
	_armed = "leave"
	_build_bar()
	return true


func _leave_choice(choice: String) -> void:
	_armed = ""
	if choice == "discard":
		reset_all_plans()
	_build_bar()
	leave_decided.emit(choice != "stay")


func _switch_tab_choice(target_tab: String, choice: String) -> void:
	_armed = ""
	if choice == "cancel":
		_build_bar()
		return
	if choice == "discard":
		reset_plan()
	switch_tab(target_tab, true)


func _choose_start(key: String) -> void:
	_armed = ""
	action_requested.emit("tree_choose_start", [key])


func _arm(what: String) -> void:
	_armed = what
	_build_bar()


func _arm_apply() -> void:
	_arm("apply")


func _apply_plan() -> void:
	_armed = ""
	if _active_tab == TAB_SIDE_TREES:
		var tid: String = _side_tree_view.plan_tree_id()
		var allocs: Array = _side_tree_view.plan()
		_side_tree_view.reset_plan()
		_build_bar()
		if tid != "" and not allocs.is_empty():
			action_requested.emit("side_tree_apply", [tid, allocs])
		return
	if _active_tab == TAB_THE_WAY:
		var wid: String = _way_graph_view.plan_way_id()
		var nids: Array = _way_graph_view.plan()
		_way_graph_view.reset_plan()
		_build_bar()
		if wid != "" and not nids.is_empty():
			action_requested.emit("way_apply", [wid, nids])
		return
	var ids: Array = _plan.duplicate()
	var picks: Dictionary = _mastery_plan.duplicate()
	close_mastery_popover()
	_plan_error_text = ""
	_build_bar()
	if not ids.is_empty() or not picks.is_empty():
		action_requested.emit("allocate_dao_do_plan", [ids, picks])


## Handles the result of an atomic `"allocate_dao_do_plan"` commit: on validation failure, preserves
## the uncommitted plan (`_plan` and `_mastery_plan`) untouched and renders an inline error notice.
func show_plan_apply_result(result: Dictionary) -> void:
	if bool(result.get("ok", false)):
		_plan_error_text = ""
		_build_bar()
		return
	var reason_s: String = str(result.get("reason", "")).strip_edges()
	if reason_s == "":
		var raw_lines: Array = Array(result.get("lines", []))
		if not raw_lines.is_empty():
			var parts: PackedStringArray = []
			for ln in raw_lines:
				var s: String = str(ln).strip_edges()
				if s != "":
					parts.append(s)
			reason_s = " ".join(parts)
	if reason_s == "":
		reason_s = _tf(
			"ui.dao_do.plan_apply_failed_preserved",
			"Plan could not be applied; your uncommitted plan has been preserved."
		)
	_plan_error_text = reason_s
	show_reply([_plan_error_text])
	_build_bar()


## Returns the active inline plan-apply error notice text (`""` when none).
func plan_error_text() -> String:
	return _plan_error_text


## Selects a Đạo Đồ node [param id] programmatically (pins the inspector card for allocated nodes, or plans unallocated ones).
func select_node(id: int) -> void:
	_on_click(id)


## Evaluates whether allocated Đạo Đồ node [param id] is a connectivity-safe outer leaf eligible for respec (`MP-16b`).
## Pure read-only BFS over [member view] and [member tree]; returns `{ok, reason_code, cost_lt}`.
func can_unallocate_node(id: int, nd: Dictionary = {}) -> Dictionary:
	return _eval_unallocate_node(id, nd)


func _respec_cost_lt() -> int:
	if view.has("respec_cost_lt") and int(view.get("respec_cost_lt", -1)) >= 0:
		return int(view.get("respec_cost_lt", 0))
	var realm_i: int = clampi(int(view.get("realm", 0)), 0, DaoDoTree.RESPEC_COST_LT_BY_REALM.size() - 1)
	return int(DaoDoTree.RESPEC_COST_LT_BY_REALM[realm_i])


func _can_offer_respec_pill() -> bool:
	if view.has("respec_pills"):
		return int(view.get("respec_pills", 0)) > 0
	return false


func _eval_unallocate_node(id: int, nd: Dictionary = {}) -> Dictionary:
	if nd.has("unallocate_preview") and nd.get("unallocate_preview") is Dictionary:
		var prev: Dictionary = (nd["unallocate_preview"] as Dictionary).duplicate()
		if not prev.has("cost_lt"):
			prev["cost_lt"] = _respec_cost_lt() if bool(prev.get("ok", false)) else 0
		return prev
	if nd.has("can_unallocate"):
		var ok_flag: bool = bool(nd.get("can_unallocate", false))
		var cost_override: int = int(nd.get("respec_cost_lt", _respec_cost_lt())) if ok_flag else 0
		return {
			"ok": ok_flag,
			"reason_code": str(nd.get("unallocate_reason_code", "" if ok_flag else "would_disconnect")),
			"cost_lt": cost_override,
		}
	var open_arr: Array = Array(view.get("open", []))
	var open_set: Dictionary = {}
	for raw_id in open_arr:
		open_set[int(raw_id)] = true
	if not open_set.has(id):
		return {"ok": false, "reason_code": "not_allocated", "cost_lt": 0}
	var start_id: int = int(view.get("start", -1))
	if start_id < 0 and not open_arr.is_empty():
		start_id = int(open_arr[0])
	if id == start_id:
		return {"ok": false, "reason_code": "root_node", "cost_lt": 0}
	if tree == null:
		return {"ok": false, "reason_code": "no_tree", "cost_lt": 0}
	var tnd: Dictionary = tree.node(id)
	var masteries: Dictionary = Dictionary(view.get("masteries", {}))
	if tnd.has("cluster") and tnd["cluster"] != null and str(tnd.get("kind", "")) == "notable":
		var cid: int = int(tnd["cluster"])
		if masteries.has(str(cid)) and str(masteries.get(str(cid), "")) != "":
			var other_notable: bool = false
			for raw_oid in open_set:
				var oid: int = int(raw_oid)
				if oid == id:
					continue
				var ond: Dictionary = tree.node(oid)
				if (
					ond.has("cluster")
					and ond["cluster"] != null
					and int(ond["cluster"]) == cid
					and str(ond.get("kind", "")) == "notable"
				):
					other_notable = true
					break
			if not other_notable:
				return {"ok": false, "reason_code": "would_orphan_mastery", "cost_lt": 0}
	var remain_set: Dictionary = {}
	for raw_aid in open_set:
		var aid: int = int(raw_aid)
		if aid != id:
			remain_set[aid] = true
	if start_id >= 0 and remain_set.has(start_id):
		var visited: Dictionary = {start_id: true}
		var queue: Array[int] = [start_id]
		var qh: int = 0
		while qh < queue.size():
			var cur: int = queue[qh]
			qh += 1
			for raw_nb in tree.neighbors(cur):
				var nb: int = int(raw_nb)
				if remain_set.has(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
		var disconnected: int = remain_set.size() - visited.size()
		if disconnected > 0:
			return {
				"ok": false,
				"reason_code": "would_disconnect",
				"disconnected": disconnected,
				"cost_lt": 0,
			}
	return {"ok": true, "reason_code": "", "cost_lt": _respec_cost_lt()}


func _arm_refund(id: int) -> void:
	if locked:
		return
	_armed = "refund:%d" % id
	_card_pinned = true
	_card_id = -2
	_show_card(id, _card_anchor_at if _card_anchor_at != Vector2.ZERO else _canvas.screen_pos_of(id))


func _cancel_refund(id: int) -> void:
	if _armed.begins_with("refund:") or _armed.begins_with("respec_subtree:"):
		_armed = ""
	if _card_pinned and id >= 0:
		_card_id = -2
		_show_card(id, _card_anchor_at if _card_anchor_at != Vector2.ZERO else _canvas.screen_pos_of(id))


func _commit_unallocate(id: int, use_pill: bool) -> void:
	if locked:
		return
	_armed = ""
	_hide_card()
	action_requested.emit("tree_unallocate", [id, use_pill])


## Previews pruning the connected Đạo Đồ subtree rooted at [param root_id] (`DaoDoTree.preview_respec_subtree` parity).
func preview_respec_subtree(root_id: int, nd: Dictionary = {}) -> Dictionary:
	if subtree_respec_reader.is_valid():
		var raw_p: Variant = subtree_respec_reader.call(root_id)
		if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
			return (raw_p as Dictionary).duplicate(true)
	if nd.get("subtree_preview", null) is Dictionary and not (nd["subtree_preview"] as Dictionary).is_empty():
		return (nd["subtree_preview"] as Dictionary).duplicate(true)
	var open_arr: Array = Array(view.get("open", []))
	var open_set: Dictionary = {}
	for raw_oid in open_arr:
		open_set[int(raw_oid)] = true
	if not open_set.has(root_id) or tree == null:
		return {"ok": false, "reason_code": "not_allocated", "cost_lt": 0}
	var start_id: int = int(view.get("start", -1))
	if start_id < 0 and not open_arr.is_empty():
		start_id = int(open_arr[0])
	if root_id == start_id:
		return {"ok": false, "reason_code": "root_node", "cost_lt": 0}
	var remain_set: Dictionary = {}
	for raw_aid in open_set:
		var aid: int = int(raw_aid)
		if aid != root_id:
			remain_set[aid] = true
	var visited: Dictionary = {}
	if start_id >= 0 and remain_set.has(start_id):
		visited[start_id] = true
		var queue: Array[int] = [start_id]
		var qh: int = 0
		while qh < queue.size():
			var cur: int = queue[qh]
			qh += 1
			for raw_nb in tree.neighbors(cur):
				var nb: int = int(raw_nb)
				if remain_set.has(nb) and not visited.has(nb):
					visited[nb] = true
					queue.append(nb)
	var to_remove: Array[int] = []
	for raw_oid in open_set:
		var oid: int = int(raw_oid)
		if not visited.has(oid):
			to_remove.append(oid)
	to_remove.sort()
	var orphaned_clusters: Array[int] = []
	var masteries: Dictionary = Dictionary(view.get("masteries", {}))
	if not masteries.is_empty():
		var surviving_cids: Dictionary = {}
		for raw_vid in visited:
			var vnd: Dictionary = tree.node(int(raw_vid))
			if vnd.has("cluster") and vnd["cluster"] != null and str(vnd.get("kind", "")) == "notable":
				surviving_cids[int(vnd["cluster"])] = true
		for raw_ck in masteries.keys():
			var ck_s: String = str(raw_ck).strip_edges()
			if ck_s.is_valid_int() and str(masteries[raw_ck]) != "":
				var cid: int = ck_s.to_int()
				if not surviving_cids.has(cid):
					orphaned_clusters.append(cid)
		orphaned_clusters.sort()
	var tmp_c := Character.new()
	tmp_c.realm_index = clampi(int(view.get("realm", 0)), 0, DaoDoTree.RESPEC_COST_LT_BY_REALM.size() - 1)
	var unit_lt: int = _respec_cost_lt()
	var cap_mult: int = maxi(1, int(view.get("subtree_respec_cap_mult", DaoDoTree.subtree_respec_cap_mult(null))))
	var cap_lt: int = cap_mult * unit_lt
	var node_cost_lt: int = DaoDoTree.subtree_respec_cost_lt(tmp_c, to_remove.size(), null)
	if view.has("respec_cost_lt") and int(view.get("respec_cost_lt", -1)) >= 0:
		var def_unit: int = DaoDoTree.respec_cost_lt(tmp_c, null)
		if def_unit > 0 and unit_lt != def_unit:
			node_cost_lt = roundi(float(node_cost_lt) * float(unit_lt) / float(def_unit))
	var mast_unit_lt: int = _mastery_reallocate_cost_lt()
	var mastery_cost_lt: int = mast_unit_lt * orphaned_clusters.size()
	var pill_cost: int = DaoDoTree.subtree_respec_pill_cost(to_remove.size())
	return {
		"ok": not to_remove.is_empty(),
		"root_node_id": root_id,
		"nodes_to_remove": to_remove,
		"refunded_points": to_remove.size(),
		"orphaned_mastery_clusters": orphaned_clusters,
		"node_cost_lt": node_cost_lt,
		"mastery_cost_lt": mastery_cost_lt,
		"cost_lt": node_cost_lt + mastery_cost_lt,
		"cap_cost_lt": cap_lt,
		"pill_cost": pill_cost,
	}


func _mastery_reallocate_cost_lt() -> int:
	if view.has("mastery_reallocate_cost_lt") and int(view.get("mastery_reallocate_cost_lt", -1)) >= 0:
		return int(view.get("mastery_reallocate_cost_lt", 0))
	var realm_i: int = clampi(int(view.get("realm", 0)), 0, DaoDoTree.RESPEC_COST_LT_BY_REALM.size() - 1)
	return int(DaoDoTree.RESPEC_COST_LT_BY_REALM[realm_i]) * 2


func _arm_respec_subtree(id: int) -> void:
	if locked:
		return
	_armed = "respec_subtree:%d" % id
	_card_pinned = true
	_card_id = -2
	_show_card(id, _card_anchor_at if _card_anchor_at != Vector2.ZERO else _canvas.screen_pos_of(id))


func _commit_respec_subtree(id: int, use_pill: bool) -> void:
	if locked:
		return
	_armed = ""
	_hide_card()
	action_requested.emit("respec_subtree", [id, use_pill])


func _commit_unallocate_mastery(cluster_id: int, use_pill: bool) -> void:
	if locked or cluster_id < 0:
		return
	_armed_mastery_unalloc_cid = -1
	close_mastery_popover()
	action_requested.emit("unallocate_mastery", [cluster_id, use_pill])


func _on_click(id: int) -> void:
	if is_mastery_popover_open():
		close_mastery_popover()
	if id < 0:
		_sel = -1
		_canvas.select(-1)
		if _armed.begins_with("refund:"):
			_armed = ""
		_hide_card()
		return
	_sel = id
	var is_open_node: bool = false
	for raw_oid in Array(view.get("open", [])):
		if int(raw_oid) == id:
			is_open_node = true
			break
	if is_open_node:
		_canvas.select(id)
		if _armed.begins_with("refund:") and _armed != "refund:%d" % id:
			_armed = ""
		_card_pinned = true
		_card_id = -2
		_show_card(id, _canvas.screen_pos_of(id))
		return
	_card_pinned = false
	if _armed.begins_with("refund:"):
		_armed = ""
	if locked:
		return
	var at: int = _plan.find(id)
	if at >= 0:
		_plan = _plan.slice(0, at)
		_prune_mastery_plan()
		_refresh_state()
		_build_bar()
		_card_id = -2
		_show_card(id, _canvas.screen_pos_of(id))
		return
	_plan_route(id)


func _plan_route(id: int) -> void:
	if locked:
		return
	var nd: Dictionary = node_reader.call(id, _plan)
	if nd.is_empty() or not bool(nd.get("ok", false)):
		show_reply([str(nd.get("reason", _t("ui.dao_do.that_mark_cannot_be_planned")))])
		return
	for n in Array(nd.get("route", [])):
		if not _plan.has(int(n)):
			_plan.append(int(n))
	_refresh_state()
	_build_bar()
	_card_id = -2
	_show_card(id, _canvas.screen_pos_of(id))


func _ensure_main_canvas_setup() -> void:
	if _canvas_initialized:
		return
	_canvas_initialized = true
	if tree != null:
		_canvas.setup(tree)
		_canvas.load_icons(str(cfg.get("icons", "res://assets/icons/dao_do/game/icons.json")))


func _refresh_state() -> void:
	if not _canvas_initialized:
		return
	_canvas.set_gate_open(bool(view.get("gate_open", false)))
	_canvas.set_state(Array(view.get("open", [])), Array(view.get("frontier", [])), _plan)
	_canvas.set_mastery_state(
		_effective_unlocked_mastery_clusters(),
		Dictionary(view.get("masteries", {})),
		_mastery_plan,
		maxi(0, int(view.get("mastery_remaining", 0)) - _mastery_plan.size())
	)


func _effective_unlocked_mastery_clusters() -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for raw_cid in Array(view.get("unlocked_mastery_clusters", [])):
		var cid: int = int(raw_cid)
		if not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	if tree != null:
		for raw_nid in _plan:
			var nd: Dictionary = tree.node(int(raw_nid))
			if str(nd.get("kind", "")) == "notable" and nd.has("cluster") and nd["cluster"] != null:
				var pcid: int = int(nd["cluster"])
				if not seen.has(pcid) and DaoDoMastery.cluster_group(tree, pcid) != "":
					seen[pcid] = true
					out.append(pcid)
	return out


func _prune_mastery_plan() -> void:
	if _mastery_plan.is_empty():
		return
	var committed: Dictionary = Dictionary(view.get("masteries", {}))
	var committed_mids: Dictionary = {}
	var unlocked_set: Dictionary = {}
	for ck in committed:
		if str(committed[ck]).strip_edges() != "":
			committed_mids[str(committed[ck]).strip_edges()] = true
	for ucid in _effective_unlocked_mastery_clusters():
		unlocked_set[str(int(ucid))] = true
	var allow_realloc: bool = bool(view.get("mastery_allow_reallocate", false))
	var drop_keys: Array = []
	for pk in _mastery_plan:
		var pks: String = str(pk)
		var pmid: String = str(_mastery_plan[pk]).strip_edges()
		if (
			pmid == ""
			or (committed.has(pks) and (not allow_realloc or str(committed[pks]) == pmid))
			or (committed_mids.has(pmid) and str(committed.get(pks, "")) != pmid)
			or (not unlocked_set.is_empty() and not unlocked_set.has(pks))
		):
			drop_keys.append(pk)
	for dk in drop_keys:
		_mastery_plan.erase(dk)


func _on_hover(id: int, at: Vector2) -> void:
	if _card_pinned:
		return
	if id < 0:
		if _hover_mastery_cid < 0:
			_hide_card()
		return
	_hover_mastery_cid = -1
	if not is_mastery_popover_open():
		_close_transient_hover_tips()
		_show_card(id, at)


func _on_mastery_hover(cluster_id: int, at: Vector2) -> void:
	if is_mastery_popover_open():
		return
	if cluster_id < 0:
		if _hover_mastery_cid >= 0:
			_hover_mastery_cid = -1
			_hide_card()
		return
	_hover_mastery_cid = cluster_id
	_close_transient_hover_tips()
	_show_mastery_card(cluster_id, at)


func _on_mastery_sigil_clicked(cluster_id: int) -> void:
	if not _mastery_mode and cluster_id >= 0 and _active_tab == TAB_DAO_DO:
		_close_transient_hover_tips()
		open_mastery_popover(cluster_id, _mastery_popover_anchor(cluster_id))


func _on_mastery_cluster_clicked(cluster_id: int, at: Vector2) -> void:
	if _active_tab != TAB_DAO_DO:
		return
	if cluster_id < 0:
		close_mastery_popover()
		return
	_close_transient_hover_tips()
	open_mastery_popover(cluster_id, at)


func _mastery_popover_anchor(cluster_id: int) -> Vector2:
	return (
		_canvas.mastery_sigil_screen_pos(cluster_id)
		if _canvas.show_mastery_sigils
		else _canvas.cluster_screen_anchor(cluster_id)
	)


## Opens the Cluster Mastery Picker popover for [param cluster_id] beside [param at] (canvas coords).
func open_mastery_popover(cluster_id: int, at: Vector2 = Vector2.INF) -> bool:
	if not mastery_reader.is_valid() or cluster_id < 0:
		return false
	var dto: Dictionary = mastery_reader.call(cluster_id, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		return false
	var pos_at: Vector2 = at if at != Vector2.INF else _mastery_popover_anchor(cluster_id)
	if not bool(dto.get("unlocked", false)) and str(dto.get("chosen_mastery_id", "")) == "":
		if is_mastery_popover_open():
			close_mastery_popover()
			_canvas.select_mastery(cluster_id)
		_show_mastery_card(cluster_id, pos_at)
		return false
	_hide_card()
	_hover_mastery_cid = -1
	_mastery_open_cid = cluster_id
	_canvas.select_mastery(cluster_id)
	_build_mastery_popover(dto, pos_at)
	return true


## Dismisses the Cluster Mastery Picker popover. Returns true if it was open.
func close_mastery_popover() -> bool:
	var was_open: bool = _mastery_popover.visible or _mastery_open_cid >= 0
	_mastery_popover.visible = false
	_mastery_open_cid = -1
	_canvas.select_mastery(-1)
	return was_open


## Stages [param mastery_id] for [param cluster_id] in the pending Mastery plan (or clears when empty / already staged).
func stage_mastery(cluster_id: int, mastery_id: String) -> bool:
	if locked or cluster_id < 0 or not mastery_reader.is_valid():
		return false
	var ckey: String = str(cluster_id)
	var mid: String = mastery_id.strip_edges()
	if mid == "" or str(_mastery_plan.get(ckey, "")) == mid:
		return unstage_mastery(cluster_id)
	var dto: Dictionary = mastery_reader.call(cluster_id, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		return false
	var od: Dictionary = _find_mastery_option(dto, mid)
	if (
		od.is_empty()
		or not (
			bool(od.get("selectable", false))
			and not bool(od.get("taken_elsewhere", false))
			and not bool(od.get("committed", false))
		)
	):
		if str(od.get("disable_reason", "")) != "":
			show_reply([str(od["disable_reason"])])
		return false
	_mastery_plan[ckey] = mid
	_card_id = -2
	_refresh_state()
	_build_bar()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()
	return true


## Removes any staged Cluster Mastery pick for [param cluster_id]. Returns true if removed.
func unstage_mastery(cluster_id: int) -> bool:
	var ckey: String = str(cluster_id)
	if not _mastery_plan.has(ckey):
		return false
	_mastery_plan.erase(ckey)
	_card_id = -2
	_refresh_state()
	_build_bar()
	if is_mastery_popover_open():
		_refresh_open_mastery_popover()
	return true


func _refresh_open_mastery_popover() -> void:
	if _mastery_open_cid < 0 or not mastery_reader.is_valid():
		close_mastery_popover()
		return
	var dto: Dictionary = mastery_reader.call(_mastery_open_cid, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		close_mastery_popover()
		return
	_build_mastery_popover(dto, _mastery_popover_anchor(_mastery_open_cid))


## Builds the rich TooltipLayer content dictionary for the D1 Cluster Mastery badge.
func mastery_badge_tooltip_content(_at: Vector2 = Vector2.INF) -> Dictionary:
	var v: Dictionary = view
	var budget: int = int(v.get("mastery_budget", 0))
	var spent: int = int(v.get("mastery_spent", 0))
	var rem: int = int(v.get("mastery_remaining", 0))
	var staged: int = _mastery_plan.size()
	var fact_s: String = (
		_t(
			"ui.dao_do.mastery.tip_fact_staged",
			{"remaining": maxi(0, rem - staged), "staged": staged, "spent": spent, "budget": budget}
		)
		if staged > 0
		else _t("ui.dao_do.mastery.tip_fact", {"remaining": rem, "spent": spent, "budget": budget})
	)
	var lines: Array = [
		_t("ui.dao_do.mastery.mode_hint"),
		_t(
			"ui.dao_do.mastery.tip_curve",
			{
				"curve":
				" / ".join(
					PackedStringArray(
						Array(v.get("mastery_budget_by_realm", [0, 1, 2, 4, 8])).map(func(cv): return str(int(cv)))
					)
				)
			}
		)
	]
	var active_entries: Array = []
	for raw_mc in Array(v.get("mastery_clusters", [])):
		if raw_mc is Dictionary and str((raw_mc as Dictionary).get("mastery_id", "")) != "":
			var mc: Dictionary = raw_mc as Dictionary
			active_entries.append(
				"  {sym:badge_star_dao} %s: %s"
				% [str(mc.get("group_name", "")), str(mc.get("mastery_name", mc.get("mastery_id", "")))]
			)
	if active_entries.is_empty() and staged == 0:
		lines.append(_t("ui.dao_do.mastery.tip_none"))
	else:
		if not active_entries.is_empty():
			lines.append(_t("ui.dao_do.mastery.tip_active_hdr", {"count": active_entries.size()}))
			lines.append_array(active_entries.slice(0, 8))
		if staged > 0:
			lines.append(_t("ui.dao_do.mastery.tip_staged_hdr", {"count": staged}))
			for pk in _mastery_plan:
				var pmid: String = str(_mastery_plan[pk])
				var p_label: String = pmid
				if mastery_reader.is_valid() and str(pk).is_valid_int():
					var pdto: Dictionary = mastery_reader.call(str(pk).to_int(), _plan, _mastery_plan)
					var od: Dictionary = _find_mastery_option(pdto, pmid)
					if not od.is_empty():
						p_label = "%s: %s" % [str(pdto.get("group_name", "")), str(od.get("name", pmid))]
				lines.append("  {sym:badge_star_dao} " + p_label)
	return {
		"id": "dao_do_mastery_summary",
		"icon": "badge_star_dao",
		"title": _t("ui.dao_do.mastery.tip_title"),
		"fact": fact_s,
		"summary": _t("ui.dao_do.mastery.tip_summary"),
		"lines": lines
	}


static func _find_mastery_option(dto: Dictionary, opt_id: String) -> Dictionary:
	for ro in Array(dto.get("options", [])):
		if ro is Dictionary and str((ro as Dictionary).get("id", "")) == opt_id:
			return ro as Dictionary
	return {}


func _show_mastery_card(cluster_id: int, at: Vector2) -> void:
	if not mastery_reader.is_valid():
		return
	var dto: Dictionary = mastery_reader.call(cluster_id, _plan, _mastery_plan)
	if dto.is_empty() or not bool(dto.get("valid", false)):
		_hide_card()
		return
	_card_id = -10000 - cluster_id
	_W.clear(_card_box)
	var gname: String = str(dto.get("group_name", ""))
	var chosen: String = str(dto.get("chosen_mastery_id", ""))
	var planned: String = str(dto.get("planned_mastery_id", ""))
	var rem_after: int = int(dto.get("remaining_after_plan", 0))
	_card_icon_label("badge_star_dao", gname, CLASS_COLOURS["notable"], 19, 18.0)
	_card_label(_t("ui.dao_do.mastery.card_subtitle"), AFFINITY_COLOUR, 15)
	_card_box.add_child(HSeparator.new())
	var spoken: Array[String] = [gname]
	var show_opt_id: String = chosen if chosen != "" else planned
	if show_opt_id != "":
		var od: Dictionary = _find_mastery_option(dto, show_opt_id)
		if not od.is_empty():
			var oname: String = str(od.get("name", show_opt_id))
			_card_icon_label(
				"seal_way_mastered" if chosen != "" else "badge_star_dao", oname, STAT_COLOUR, 16, 16.0
			)
			spoken.append(oname)
			var osum: String = str(od.get("summary", ""))
			for line in [osum] if osum != "" else Array(od.get("mod_lines", [])):
				_card_label(format_stat_line(str(line), _loc()), STAT_COLOUR, 15)
		_card_box.add_child(HSeparator.new())
		var hint_s: String = _t(
			"ui.dao_do.mastery.card_active_hint" if chosen != "" else "ui.dao_do.mastery.card_staged_hint"
		)
		_card_label(hint_s, HINT_COLOUR, 15)
		spoken.append(hint_s)
	elif bool(dto.get("unlocked", false)):
		var msg_s: String = (
			_t(
				"ui.dao_do.mastery.card_click_cluster" if _mastery_mode else "ui.dao_do.mastery.card_click_choose",
				{"remaining": rem_after}
			)
			if rem_after > 0
			else _t("ui.dao_do.mastery.card_no_points")
		)
		_card_label(msg_s, HINT_COLOUR if rem_after > 0 else WARN_COLOUR, 15)
		spoken.append(msg_s)
	else:
		var shown_opts: int = 0
		for raw_opt in Array(dto.get("options", [])):
			if raw_opt is Dictionary and str((raw_opt as Dictionary).get("name", "")) != "":
				var oname: String = str((raw_opt as Dictionary)["name"])
				_card_label("  ◇ " + oname, NOTE_COLOUR, 14)
				spoken.append(oname)
				shown_opts += 1
		if shown_opts > 0:
			_card_box.add_child(HSeparator.new())
		var lk_s: String = _t("ui.dao_do.mastery.card_locked", {"group": gname})
		_card_label(lk_s, HINT_COLOUR, 15)
		spoken.append(lk_s)
	_card.accessibility_name = ". ".join(spoken)
	_present_card(at)


func _build_mastery_popover(dto: Dictionary, at: Vector2) -> void:
	_W.clear(_mastery_box)
	var cid: int = int(dto.get("cluster_id", -1))
	var gid: String = str(dto.get("group_id", ""))
	var gname: String = str(dto.get("group_name", gid))
	var budget: int = int(dto.get("budget", 0))
	var rem_after: int = int(dto.get("remaining_after_plan", 0))
	var chosen_id: String = str(dto.get("chosen_mastery_id", ""))
	var planned_id: String = str(dto.get("planned_mastery_id", ""))
	var hdr := _W.hbox(_mastery_box, 8, "", true)
	var bar := ColorRect.new()
	bar.color = _canvas.mastery_accent_colour(gid, str(dto.get("accent", "#E9C46A")))
	_W.ctl(bar, {"min": Vector2(4, 34), "sfv": Control.SIZE_SHRINK_CENTER})
	hdr.add_child(bar)
	var hdr_star_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if hdr_star_tex != null:
		var hdr_star := _W.tex_rect(
			hdr, hdr_star_tex, Vector2(20.0, 20.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "MasteryGroupIcon"
		)
		hdr_star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_col := _W.vbox(hdr, 2, "", true)
	_W.wlbl(title_col, gname, 18, CLASS_COLOURS["notable"], &"", "MasteryGroupTitle")
	_W.lbl(
		title_col,
		_t("ui.dao_do.mastery.popover_points", {"remaining": rem_after, "budget": budget}),
		14,
		AFFINITY_COLOUR if rem_after > 0 else HINT_COLOUR,
		false,
		&"",
		"MasteryPointsSub"
	)
	_W.ctl(
		_W.btn(
			hdr, "✗", close_mastery_popover, "MasteryCloseBtn", &"", Vector2(32, 32), _t("ui.dao_do.mastery.close_tip")
		),
		{"sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.dao_do.mastery.close_tip")}
	)
	if not bool(dto.get("unlocked_committed", false)) and chosen_id == "":
		_W.wlbl(_mastery_box, _t("ui.dao_do.mastery.popover_pending_unlock"), 13, HINT_COLOUR)
	elif chosen_id != "" and not bool(dto.get("allow_reallocate", false)):
		_W.wlbl(_mastery_box, _t("ui.dao_do.mastery.popover_committed_note"), 13, STAT_COLOUR)
	_mastery_box.add_child(HSeparator.new())
	var first_action_btn: Button = null
	for raw_opt in Array(dto.get("options", [])):
		if not (raw_opt is Dictionary):
			continue
		var od: Dictionary = raw_opt as Dictionary
		var opt_id: String = str(od.get("id", ""))
		var opt_sum: String = str(od.get("summary", ""))
		var is_committed: bool = bool(od.get("committed", false))
		var is_planned: bool = bool(od.get("planned", false))
		var is_taken_other: bool = bool(od.get("taken_elsewhere", false))
		var is_selectable: bool = bool(od.get("selectable", false)) and not locked
		var is_dim: bool = is_taken_other or not is_selectable
		var row_panel := _W.panel(
			_mastery_box,
			_W.sb(
				(
					Color("#2C1E12")
					if is_committed
					else (Color("#162534") if is_planned else (Color("#160F0C") if is_dim else Color("#22150E")))
				),
				(
					Color("#F3CE74")
					if is_committed
					else (Color("#9FD3FF") if is_planned else Color(Illustrated.BRASS_DIM, 0.45 if is_dim else 0.78))
				),
				2 if (is_committed or is_planned) else 1,
				3,
				7.0,
				7.0
			),
			"MasteryOpt_" + opt_id,
			true
		)
		row_panel.custom_minimum_size = Vector2(390, 42)
		var row_col := _W.vbox(row_panel, 2, "", true)
		var top_h := _W.hbox(row_col, 8, "", true)
		var opt_ic_id: String = (
			"seal_way_mastered"
			if is_committed
			else ("badge_star_dao" if is_planned else ("badge_lock_brass" if is_dim else "seal_way_glimpsed"))
		)
		var opt_ic_tex: Texture2D = UiSymbols.tex(opt_ic_id, colourblind)
		if opt_ic_tex != null:
			var opt_ic := _W.tex_rect(
				top_h, opt_ic_tex, Vector2(15.0, 15.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			)
			opt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			opt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_W.wlbl(
			top_h,
			str(od.get("name", opt_id)),
			15,
			(
				CLASS_COLOURS["notable"]
				if is_committed
				else (Color("#BFE3FF") if is_planned else (NOTE_COLOUR if is_dim else Illustrated.BONE))
			),
			&"",
			"",
			true
		)
		var btn := _W.btn(top_h, "", Callable(), "MasteryOptBtn_" + opt_id, &"", Vector2(88, 32))
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_committed:
			btn.text = _t("ui.dao_do.mastery.status_active")
			btn.disabled = true
			btn.set_meta(&"active_start", true)
		elif is_planned:
			btn.text = _t("ui.dao_do.mastery.status_staged")
			btn.disabled = locked
			btn.pressed.connect(unstage_mastery.bind(cid))
		elif is_taken_other:
			btn.text = _t("ui.dao_do.mastery.status_taken")
			btn.disabled = true
		elif not is_selectable:
			btn.text = _t("ui.dao_do.mastery.status_unavailable")
			btn.disabled = true
		else:
			btn.text = _t("ui.dao_do.mastery.action_select")
			btn.pressed.connect(stage_mastery.bind(cid, opt_id))
			if first_action_btn == null:
				first_action_btn = btn
		var active_or_ok: bool = is_selectable or is_committed or is_planned
		if opt_sum != "":
			_W.wlbl(row_col, opt_sum, 13, STAT_COLOUR if active_or_ok else NOTE_COLOUR)
		else:
			var detail_parts := PackedStringArray()
			if float(od.get("cluster_amp_pct", 0.0)) > 0.0:
				detail_parts.append(
					_t("ui.dao_do.mastery.cluster_amp_line", {"pct": "%.0f" % float(od["cluster_amp_pct"])})
				)
			for ml in Array(od.get("mod_lines", [])):
				detail_parts.append(str(ml))
			if not detail_parts.is_empty():
				_W.wlbl(
					row_col, " · ".join(detail_parts), 13, STAT_COLOUR if active_or_ok else Color(STAT_COLOUR, 0.72)
				)
		if not is_committed and not is_planned and is_dim:
			var reason_txt: String = str(od.get("disable_reason", ""))
			if reason_txt == "" and is_taken_other:
				reason_txt = _t("ui.dao_do.mastery.taken_elsewhere")
			if reason_txt != "":
				_W.wlbl(row_col, "✗ " + reason_txt, 13, WARN_COLOUR, &"", "MasteryOptReason_" + opt_id)
	_mastery_box.add_child(HSeparator.new())
	var can_unalloc_mastery: bool = (
		chosen_id != ""
		and bool(dto.get("allow_reallocate", view.get("mastery_allow_reallocate", true)))
	)
	if can_unalloc_mastery:
		var m_fee: int = int(dto.get("reallocate_cost_lt", _mastery_reallocate_cost_lt()))
		var m_offer_pill: bool = _can_offer_respec_pill()
		var m_box := _W.vbox(_mastery_box, 4, "MasteryUnallocBox", true)
		if _armed_mastery_unalloc_cid == cid:
			_W.wlbl(
				m_box,
				_tf("ui.dao_do.mastery.unalloc_confirm", "Unallocate this Cluster Mastery (+1 Mastery pt)?"),
				13,
				STAT_COLOUR,
				&"",
				"MasteryUnallocConfirmLabel"
			)
			var m_row := _W.hbox(m_box, 6, "", true)
			_W.btn(
				m_row,
				_tf("ui.dao_do.mastery.unalloc_stones_btn", "Unallocate ({cost} LT)", {"cost": m_fee}),
				_commit_unallocate_mastery.bind(cid, false),
				"MasteryUnallocStonesBtn",
				&"CommitButton",
				Vector2(0, 30),
				null,
				locked
			)
			if m_offer_pill:
				_W.btn(
					m_row,
					_t("ui.dao_do.refund_pill_btn"),
					_commit_unallocate_mastery.bind(cid, true),
					"MasteryUnallocPillBtn",
					&"",
					Vector2(0, 30),
					null,
					locked
				)
			_W.btn(
				m_row,
				_t("ui.dao_do.cancel"),
				func():
					_armed_mastery_unalloc_cid = -1
					_refresh_open_mastery_popover(),
				"MasteryUnallocCancelBtn",
				&"",
				Vector2(0, 30)
			)
		else:
			_W.btn(
				m_box,
				_tf("ui.dao_do.mastery.unalloc_btn", "Unallocate Mastery ({cost} LT)", {"cost": m_fee}),
				func():
					_armed_mastery_unalloc_cid = cid
					_refresh_open_mastery_popover(),
				"MasteryUnallocBtn",
				&"",
				Vector2(0, 30),
				{
					"title": _tf("ui.dao_do.mastery.unalloc_title", "Unallocate Cluster Mastery"),
					"summary": _tf(
						"ui.dao_do.mastery.unalloc_tip",
						"Returns +1 Mastery point for {cost} LT or 1× Tẩy Mạch Đan.",
						{"cost": m_fee}
					),
				},
				locked
			)
	var ftr := _W.hbox(_mastery_box, 8, "", true)
	_W.btn(
		ftr,
		_t("ui.dao_do.mastery.action_clear"),
		unstage_mastery.bind(cid),
		"MasteryClearBtn",
		&"",
		Vector2(0, TOOLBAR_CONTROL_H),
		null,
		planned_id == "" or locked
	)
	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ftr.add_child(fsp)
	var can_apply_now: bool = (
		not _mastery_plan.is_empty()
		and not locked
		and _mastery_plan.size() <= int(view.get("mastery_remaining", 0))
		and _plan.size() <= int(view.get("points", 0))
	)
	_W.btn(
		ftr,
		_t("ui.dao_do.mastery.action_apply"),
		func():
			close_mastery_popover()
			_arm_apply(),
		"MasteryApplyBtn",
		&"CommitButton",
		Vector2(0, TOOLBAR_CONTROL_H),
		_t("ui.dao_do.mastery.apply_needs_route_tip") if not _plan.is_empty() else null,
		not can_apply_now
	)
	var cancel_btn := _W.btn(
		ftr,
		_t("ui.dao_do.mastery.action_cancel"),
		close_mastery_popover,
		"MasteryCancelBtn",
		&"",
		Vector2(0, TOOLBAR_CONTROL_H)
	)
	_style_wood_buttons(_mastery_popover)
	_mastery_popover.accessibility_name = _t("ui.dao_do.mastery.popover_a11y", {"group": gname})
	var area: Vector2 = _canvas.size if _canvas.size.x >= 480.0 else Vector2(1280.0, 640.0)
	var pop_w: float = clampf(448.0, 380.0, area.x - 24.0)
	_mastery_popover.custom_minimum_size = Vector2(pop_w, 0.0)
	_mastery_popover.reset_size()
	var pop_h: float = minf(
		clampf(area.y - 24.0, 320.0, 720.0), maxf(240.0, _mastery_box.get_combined_minimum_size().y + 28.0)
	)
	_mastery_popover.size = Vector2(pop_w, pop_h)
	_mastery_popover.visible = true
	_position_floating_panel(_mastery_popover, at, Vector2(24, -48), Vector2(pop_w, pop_h))
	focus_later(first_action_btn if first_action_btn != null else cancel_btn)


func _style_wood_buttons(root_ctl: Control) -> void:
	var is_header_bar: bool = root_ctl == header
	var is_compact_bar: bool = is_header_bar and _is_compact_vp()
	var pad_x: float = 3.0 if is_compact_bar else 10.0
	for b in root_ctl.find_children("*", "Button", true, false):
		var btn := b as Button
		if bool(btn.get_meta(&"keep_custom_style", false)):
			continue
		if is_header_bar and btn != _mastery_badge:
			for st_name in [&"normal", &"hover", &"pressed"]:
				btn.remove_theme_stylebox_override(st_name)
				if is_compact_bar:
					var base_sb: StyleBox = btn.get_theme_stylebox(st_name)
					if base_sb != null:
						var tight_sb: StyleBox = base_sb.duplicate()
						tight_sb.content_margin_left = pad_x if tight_sb.content_margin_left < 0.0 else minf(tight_sb.content_margin_left, pad_x)
						tight_sb.content_margin_right = pad_x if tight_sb.content_margin_right < 0.0 else minf(tight_sb.content_margin_right, pad_x)
						btn.add_theme_stylebox_override(st_name, tight_sb)
		if bool(btn.get_meta(&"active_start", false)):
			btn.add_theme_stylebox_override(&"disabled", _pad_box(ACTIVE_START_BG, ACTIVE_START_BORDER, 2, 3, pad_x))
			btn.add_theme_color_override(&"font_disabled_color", Illustrated.BONE)
		else:
			btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.72))
			btn.add_theme_stylebox_override(
				&"disabled", Illustrated.box(Color("#241810"), Illustrated.BRASS_DIM, 1, 6.0, 3)
			)


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)


func _maybe_play_allocate_vfx(open: Array, masteries: Dictionary) -> void:
	var cur_open: Dictionary = {}
	for raw_id in open:
		cur_open[int(raw_id)] = true
	var cur_m_count: int = 0
	for mk in masteries:
		if str(masteries[mk]).strip_edges() != "":
			cur_m_count += 1
	var had_baseline: bool = not _prev_open_ids.is_empty() or _prev_mastery_count >= 0
	if had_baseline and _active_tab == TAB_DAO_DO and _holder != null and is_instance_valid(_holder):
		var newly_opened: Array[int] = []
		for nid in cur_open:
			if not _prev_open_ids.has(nid):
				newly_opened.append(int(nid))
		var mastery_added: bool = _prev_mastery_count >= 0 and cur_m_count > _prev_mastery_count
		if not newly_opened.is_empty() or mastery_added:
			var focus_id: int = -1
			var is_major: bool = mastery_added
			for nid in newly_opened:
				var k: String = str(tree.node(nid).get("kind", "")) if tree != null else ""
				if k == "keystone":
					focus_id = nid
					is_major = true
					break
				if k == "notable" and (focus_id < 0 or not is_major):
					focus_id = nid
					is_major = true
				elif focus_id < 0:
					focus_id = nid
			var center_norm := Vector2(0.50, 0.50)
			var hs: Vector2 = _holder.size
			if focus_id >= 0 and _canvas_initialized and hs.x > 40.0 and hs.y > 40.0:
				var sp: Vector2 = _canvas.screen_pos_of(focus_id)
				center_norm = Vector2(clampf(sp.x / hs.x, 0.12, 0.88), clampf(sp.y / hs.y, 0.12, 0.88))
			NonCombatVfxFx.play_dao_do_allocate_vfx(
				_holder, _W.is_reduced_motion(reduced_motion), center_norm, is_major
			)
	_prev_open_ids = cur_open
	_prev_mastery_count = cur_m_count


func _floating_area() -> Vector2:
	if _holder != null and is_instance_valid(_holder) and _holder.size.x > 40.0 and _holder.size.y > 40.0:
		return _holder.size
	if _canvas.size.x > 40.0 and _canvas.size.y > 40.0:
		return _canvas.size
	var vr: Vector2 = get_viewport_rect().size
	if vr.x > 40.0 and vr.y > 40.0:
		return vr
	return Vector2(1280.0, 640.0)


func _card_inner_width() -> float:
	var area: Vector2 = _floating_area()
	var card_w: float = clampf(CARD_WIDTH, 260.0, maxf(260.0, area.x - CARD_MARGIN * 2.0))
	return maxf(200.0, card_w - 24.0)


func _lock_card_wrapped_labels(inner_w: float) -> void:
	for child in _card_box.get_children():
		if child is Label and (child as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
			var lbl := child as Label
			lbl.custom_minimum_size.x = inner_w
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif child is Control and child.name == "CardHeaderRow":
			var hdr_w: float = maxf(120.0, inner_w - 34.0)
			for sub in child.get_children():
				if sub is Label and (sub as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
					(sub as Label).custom_minimum_size.x = hdr_w
					(sub as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif child is Control and child.name == "CardIconRow":
			var row_w: float = maxf(120.0, inner_w - 24.0)
			for sub in child.get_children():
				if sub is Label and (sub as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
					(sub as Label).custom_minimum_size.x = row_w
					(sub as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif child is Control and child.name == "RefundActionBox":
			for sub in child.get_children():
				if sub is Label and (sub as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
					(sub as Label).custom_minimum_size.x = inner_w
					(sub as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _fit_and_place_card(at: Vector2) -> void:
	var area: Vector2 = _floating_area()
	var card_w: float = clampf(CARD_WIDTH, 260.0, maxf(260.0, area.x - CARD_MARGIN * 2.0))
	var max_h: float = maxf(140.0, area.y - CARD_MARGIN * 2.0)
	var inner_w: float = maxf(200.0, card_w - 24.0)
	_lock_card_wrapped_labels(inner_w)
	_card.custom_minimum_size = Vector2(card_w, 0.0)
	_card.size = Vector2(card_w, 0.0)
	_card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.custom_minimum_size = Vector2(inner_w, 0.0)
	_card_scroll.size = Vector2(inner_w, 0.0)
	_card_box.custom_minimum_size = Vector2(inner_w, 0.0)
	_card_box.size = Vector2(inner_w, 0.0)
	_card_box.reset_size()
	_card_box.update_minimum_size()
	var content_h: float = _card_box.get_combined_minimum_size().y
	var needs_scroll: bool = content_h + 24.0 > max_h + 0.5
	var card_h: float = clampf(content_h + 24.0, 48.0, max_h)
	_card_scroll.vertical_scroll_mode = (
		ScrollContainer.SCROLL_MODE_AUTO if needs_scroll else ScrollContainer.SCROLL_MODE_DISABLED
	)
	_card_scroll.custom_minimum_size = Vector2(inner_w, maxf(24.0, card_h - 24.0))
	_card.custom_minimum_size = Vector2(card_w, card_h)
	_card.size = Vector2(card_w, card_h)
	_position_floating_panel(_card, at, Vector2(22, 18), Vector2(card_w, card_h))


func _present_card(at: Vector2) -> void:
	_card_anchor_at = at
	_card.visible = true
	_fit_and_place_card(at)
	_reposition_card.call_deferred(at)


func _reposition_card(at: Vector2) -> void:
	if not _card.visible or not is_inside_tree():
		return
	_fit_and_place_card(at)


func _floating_avoid_rects(area: Vector2) -> Array:
	var avoid: Array = []
	if _minimap.visible and _minimap.size.x > 0.0 and _minimap.size.y > 0.0:
		avoid.append(_minimap.get_rect())
	if _view_overlay != null and is_instance_valid(_view_overlay) and _view_overlay.visible:
		var v_sz: Vector2 = _view_overlay.size
		if v_sz.x <= 1.0 or v_sz.y <= 1.0:
			v_sz = _view_overlay.get_combined_minimum_size()
		if v_sz.x > 0.0 and v_sz.y > 0.0:
			var v_local_pos: Vector2
			if (
				_holder != null
				and is_instance_valid(_holder)
				and _holder.is_inside_tree()
				and _view_overlay.global_position != Vector2.ZERO
			):
				v_local_pos = _view_overlay.global_position - _holder.global_position
			else:
				v_local_pos = Vector2(14.0, maxf(14.0, area.y - v_sz.y - 14.0))
			avoid.append(Rect2(v_local_pos, v_sz))
	return avoid


func _position_floating_panel(
	panel: Control, at: Vector2, offset: Vector2, size_override: Vector2 = Vector2.ZERO
) -> void:
	var area: Vector2 = _floating_area()
	var cs: Vector2 = size_override if size_override != Vector2.ZERO else panel.get_combined_minimum_size()
	cs.x = minf(cs.x, maxf(120.0, area.x - CARD_MARGIN * 2.0))
	cs.y = minf(cs.y, maxf(48.0, area.y - CARD_MARGIN * 2.0))
	var pos: Vector2 = at + offset
	if pos.x + cs.x > area.x - CARD_MARGIN:
		pos.x = at.x - cs.x - absf(offset.x)
	if pos.y + cs.y > area.y - CARD_MARGIN:
		pos.y = area.y - cs.y - CARD_MARGIN
	var avoid: Array = _floating_avoid_rects(area)
	panel.position = TooltipLayer.clamp_rect_avoiding(cs, pos, area, avoid, CARD_MARGIN)


func _hide_card() -> void:
	_card.visible = false
	_card_id = -2
	_card_pinned = false
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_route([])


## The PoE-style D3 Node card for node [param id] beside [param at] (canvas coordinates):
## full-size icon, name in class colour, class & land, scaled stats (>= 4.5:1 contrast), capability/Effect
## & suppression/rival warnings, aggregated route net stat gains, and cost/status line. Avoids overlapping Minimap.
func _show_card(id: int, at: Vector2) -> void:
	if id != _card_id:
		_card_id = id
		_W.clear(_card_box)
		var nd: Dictionary = node_reader.call(id, _plan)
		if nd.is_empty():
			_card.visible = false
			return
		_canvas.set_route(Array(nd.get("route", [])))
		var k: String = str(nd.get("kind", "small"))
		var art: Texture2D = _canvas.icon_texture(id)
		if art != null:
			var side: float = art.get_width()
			var pic := _W.tex_rect(
				_card_box, art, Vector2(side, side), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "CardArt"
			)
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			_W.ctl(pic, {"sfh": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		_card.mouse_filter = Control.MOUSE_FILTER_STOP if _card_pinned else Control.MOUSE_FILTER_IGNORE
		_card_scroll.mouse_filter = Control.MOUSE_FILTER_PASS if _card_pinned else Control.MOUSE_FILTER_IGNORE
		_card_box.mouse_filter = Control.MOUSE_FILTER_PASS if _card_pinned else Control.MOUSE_FILTER_IGNORE
		var title: String = str(nd.get("name", ""))
		if title == "" or title == "Đạo văn":
			title = (
				{
					"small": _t("ui.dao_do.small_mark_ao_van"),
					"road": _t("ui.dao_do.road"),
					"notable": _t("ui.dao_do.notable"),
					"keystone": _t("ui.dao_do.keystone")
				}
				. get(k, _t("ui.dao_do.mark_2"))
			)
		var title_col: Color = CLASS_COLOURS.get(k, Color("#E8D9B5"))
		var title_px: int = 20 if k in ["notable", "keystone", "start"] else 17
		if _card_pinned:
			var hdr_row := _W.hbox(_card_box, 6, "CardHeaderRow", true)
			var tl := _W.wlbl(hdr_row, title, title_px, title_col, &"", "", true)
			_W.ctl(tl, {"mf": Control.MOUSE_FILTER_IGNORE})
			var cls_btn := _W.btn(
				hdr_row,
				"×",
				func():
					if _armed.begins_with("refund:"):
						_armed = ""
					_sel = -1
					_canvas.select(-1)
					_hide_card(),
				"CardCloseBtn",
				&"",
				Vector2(26, 26),
				_t("ui.dao_do.cancel")
			)
			cls_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			_card_label(title, title_col, title_px)
		var area_s: String = "%s · %s" % [_t_dyn(k).capitalize(), _area_words(str(nd.get("area", "")))]
		_card_label(area_s, AFFINITY_COLOUR, 16)
		_card_box.add_child(HSeparator.new())
		var spoken: PackedStringArray = [title, area_s]
		var stats_arr: Array = Array(nd.get("stats", []))
		var is_bt_node: bool = false
		for st in stats_arr:
			var st_clean: String = format_stat_line(str(st), _loc())
			_card_label(st_clean, STAT_COLOUR, 16)
			spoken.append(st_clean)
			var st_low: String = st_clean.to_lower()
			if st_low.contains("breakthrough") or st_low.contains("đột phá") or st_low.contains("dot pha"):
				is_bt_node = true
		if not is_bt_node and tree != null:
			for raw_m in Array(tree.node(id).get("mods", [])):
				if raw_m is Dictionary and str((raw_m as Dictionary).get("stat", "")) == "breakthrough_chance":
					is_bt_node = true
					break
		if is_bt_node or nd.has("breakthrough_extras"):
			var bt_ext_nd: Dictionary = (
				Dictionary(nd.get("breakthrough_extras", {}))
				if nd.get("breakthrough_extras", null) is Dictionary
				else Dictionary(view.get("breakthrough_extras", {}))
			)
			for btl in _Preflight.format_breakthrough_soft_knee_lines(bt_ext_nd, _loc()):
				_card_label(btl, HINT_COLOUR, 13)
				spoken.append(btl)
		if stats_arr.is_empty() and int(nd.get("cap", 0)) == 0 and str(nd.get("effect", "")) == "":
			_card_label(_t("ui.dao_do.no_stats"), NOTE_COLOUR, 16)
		if not is_equal_approx(float(nd.get("scale", 1.0)), 1.0):
			_card_label(
				_t("ui.dao_do.from_your_root_s_purity_in_this_land", {"p0": "%.2f" % float(nd.scale)}),
				AFFINITY_COLOUR,
				16
			)
		if int(nd.get("cap", 0)) > 0:
			var cap_line: String = _t("ui.dao_do.capability", {"p0": str(nd.cap_name)})
			_card_label(cap_line, AFFINITY_COLOUR, 16)
			spoken.append(cap_line)
			if str(nd.get("cap_desc", "")) != "":
				_card_label(str(nd.cap_desc), NOTE_COLOUR, 16)
			if bool(nd.get("cap_suppressed", false)) and str(nd.get("cap_reason", "")) != "":
				_card_label(_t("ui.dao_do.suppressed_2", {"p0": str(nd.get("cap_reason", ""))}), WARN_COLOUR, 16)
				spoken.append(str(nd.get("cap_reason", "")))
		if str(nd.get("effect", "")) != "":
			_card_label(
				"%s: %s" % [_t("ui.dao_do.keystone") if k == "keystone" else _t("ui.dao_do.effect"), str(nd.effect)],
				Color("#E8A878"),
				16
			)
			spoken.append(str(nd.effect))
			if str(nd.get("effect_rule", "")) != "":
				_card_label(str(nd.effect_rule), NOTE_COLOUR, 16)
		if str(nd.get("closes", "")) != "":
			_card_label(_t("ui.dao_do.price", {"p0": str(nd.closes)}), WARN_COLOUR, 16)
		var route_net: Array = Array(nd.get("route_net_stats", []))
		if (
			not bool(nd.get("open", false))
			and not bool(nd.get("planned", false))
			and bool(nd.get("ok", false))
			and not route_net.is_empty()
		):
			_card_box.add_child(HSeparator.new())
			_card_label(
				_t("ui.dao_do.route_gain", {"p0": points_text(int(nd.get("cost", 0)), _loc())}), HINT_COLOUR, 16
			)
			for rn in route_net.slice(0, 5):
				_card_label("  " + format_stat_line(str(rn), _loc()), STAT_COLOUR, 15)
		_card_box.add_child(HSeparator.new())
		var status_s: String = ""
		if bool(nd.get("open", false)):
			status_s = _t("ui.dao_do.allocated")
			_card_label(status_s, STAT_COLOUR, 16)
			var respec: Dictionary = _eval_unallocate_node(id, nd)
			if bool(respec.get("ok", false)):
				var fee_lt: int = int(respec.get("cost_lt", _respec_cost_lt()))
				var offer_pill: bool = _can_offer_respec_pill()
				var hint_s: String = _t(
					"ui.dao_do.unallocate_hint_pill" if offer_pill else "ui.dao_do.unallocate_hint_stones",
					{"p0": fee_lt}
				)
				_card_label(hint_s, HINT_COLOUR, 14)
				spoken.append(hint_s)
				if _card_pinned:
					var respec_box := _W.vbox(_card_box, 5, "RefundActionBox", true)
					if _armed == "refund:%d" % id:
						var conf_s: String = _t("ui.dao_do.unallocate_confirm", {"p0": title})
						_W.wlbl(respec_box, conf_s, 14, STAT_COLOUR, &"", "RefundConfirmLabel")
						var stones_btn := _W.btn(
							respec_box,
							_t("ui.dao_do.refund_stones_btn", {"p0": fee_lt}),
							_commit_unallocate.bind(id, false),
							"RefundStonesBtn",
							&"CommitButton",
							Vector2(0, 30),
							{"title": _t("ui.dao_do.unallocate_node"), "summary": hint_s},
							locked
						)
						stones_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						if offer_pill:
							var pill_btn := _W.btn(
								respec_box,
								_t("ui.dao_do.refund_pill_btn"),
								_commit_unallocate.bind(id, true),
								"RefundPillBtn",
								&"",
								Vector2(0, 30),
								{"title": _t("ui.dao_do.refund_pill_btn"), "summary": hint_s},
								locked
							)
							pill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						var cancel_btn := _W.btn(
							respec_box,
							_t("ui.dao_do.cancel"),
							_cancel_refund.bind(id),
							"CancelRefundBtn",
							&"",
							Vector2(0, 28)
						)
						cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					else:
						var refund_btn := _W.btn(
							respec_box,
							_t("ui.dao_do.unallocate_node"),
							_arm_refund.bind(id),
							"RefundNodeBtn",
							&"",
							Vector2(0, 32),
							{
								"title": _t("ui.dao_do.unallocate_node"),
								"summary": _t("ui.window.locked_event_waits") if locked else hint_s
							},
							locked
						)
						refund_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						refund_btn.set_meta(&"keep_custom_style", true)
						var r_norm: StyleBoxFlat = _pad_box(Color("#3A1B16"), Illustrated.CINNABAR, 1, 3, 10.0, 4.0)
						var r_hov: StyleBoxFlat = _pad_box(Color("#4D231C"), Color("#E68B78"), 1, 3, 10.0, 4.0)
						var r_dis: StyleBoxFlat = _pad_box(Color("#241810"), Illustrated.BRASS_DIM, 1, 3, 10.0, 4.0)
						_W.apply_btn_styles(
							refund_btn,
							r_norm,
							r_hov,
							r_norm,
							r_dis,
							false,
							{"c": Illustrated.BONE, "h": Color("#FFF5E6"), "p": Illustrated.BONE, "d": Color(Illustrated.BONE, 0.55)},
							14,
							r_hov
						)
			else:
				var rc_unalloc: String = str(respec.get("reason_code", ""))
				var not_leaf_s: String = _t("ui.dao_do.unallocate_not_leaf")
				var nl_lbl := _W.wlbl(_card_box, not_leaf_s, 13, NOTE_COLOUR, &"", "RefundNotLeafHint", true)
				_W.ctl(nl_lbl, {"mf": Control.MOUSE_FILTER_IGNORE})
				spoken.append(not_leaf_s)
				var sub_prev: Dictionary = (
					preview_respec_subtree(id, nd)
					if rc_unalloc in ["would_disconnect", "would_orphan_mastery"]
					else {}
				)
				if bool(sub_prev.get("ok", false)):
					var sub_cnt: int = int(sub_prev.get("refunded_points", Array(sub_prev.get("nodes_to_remove", [])).size()))
					var sub_lt: int = int(sub_prev.get("cost_lt", 0))
					var sub_pills: int = maxi(1, int(sub_prev.get("pill_cost", 1)))
					var sub_orph: int = Array(sub_prev.get("orphaned_mastery_clusters", [])).size()
					var sub_hint: String = _tf(
						"ui.dao_do.respec_subtree_hint",
						"Branch respec: {nodes} marks (+{pts} pts) for {cost} LT (capped) or {pills}× Tẩy Mạch Đan.",
						{"nodes": sub_cnt, "pts": sub_cnt, "cost": sub_lt, "pills": sub_pills}
					)
					if sub_orph > 0:
						sub_hint += " " + _tf(
							"ui.dao_do.respec_subtree_orphaned",
							"(Also unallocates {m} orphaned Mastery.)",
							{"m": sub_orph}
						)
					_card_label(sub_hint, HINT_COLOUR, 13)
					spoken.append(sub_hint)
					if _card_pinned:
						var sub_box := _W.vbox(_card_box, 5, "SubtreeRespecBox", true)
						var held_pills: int = int(view.get("respec_pills", 0))
						var can_pill_sub: bool = held_pills >= sub_pills
						if _armed == "respec_subtree:%d" % id:
							_W.wlbl(
								sub_box,
								_tf(
									"ui.dao_do.respec_subtree_confirm",
									"Prune branch from {name} ({nodes} marks)?",
									{"name": title, "nodes": sub_cnt}
								),
								14,
								STAT_COLOUR,
								&"",
								"SubtreeConfirmLabel"
							)
							var sub_stones := _W.btn(
								sub_box,
								_tf("ui.dao_do.respec_subtree_stones_btn", "Respec Branch ({cost} LT)", {"cost": sub_lt}),
								_commit_respec_subtree.bind(id, false),
								"RespecSubtreeStonesBtn",
								&"CommitButton",
								Vector2(0, 30),
								{"title": _tf("ui.dao_do.respec_subtree_btn", "Respec Branch"), "summary": sub_hint},
								locked
							)
							sub_stones.size_flags_horizontal = Control.SIZE_EXPAND_FILL
							if can_pill_sub:
								var sub_pill_btn := _W.btn(
									sub_box,
									_tf("ui.dao_do.respec_subtree_pill_btn", "Use {pills}× Tẩy Mạch Đan", {"pills": sub_pills}),
									_commit_respec_subtree.bind(id, true),
									"RespecSubtreePillBtn",
									&"",
									Vector2(0, 30),
									{"title": _t("ui.dao_do.refund_pill_btn"), "summary": sub_hint},
									locked
								)
								sub_pill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
							var sub_cancel := _W.btn(
								sub_box,
								_t("ui.dao_do.cancel"),
								_cancel_refund.bind(id),
								"CancelSubtreeRespecBtn",
								&"",
								Vector2(0, 28)
							)
							sub_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						else:
							var sub_btn := _W.btn(
								sub_box,
								_tf("ui.dao_do.respec_subtree_btn", "Respec Branch"),
								_arm_respec_subtree.bind(id),
								"RespecSubtreeBtn",
								&"",
								Vector2(0, 32),
								{"title": _tf("ui.dao_do.respec_subtree_btn", "Respec Branch"), "summary": sub_hint},
								locked
							)
							sub_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif bool(nd.get("planned", false)):
			status_s = _t("ui.dao_do.in_the_plan_click_to_take_it_out")
			_card_label(status_s, HINT_COLOUR, 16)
		elif not bool(nd.get("ok", false)):
			status_s = "✗ " + str(nd.get("reason", ""))
			_card_label(status_s, WARN_COLOUR, 16)
		else:
			status_s = (
				_t("ui.dao_do.click_to_plan", {"p0": points_text(int(nd.cost), _loc())})
				+ ((" " + _t("ui.dao_do.after_the_plan")) if not _plan.is_empty() else "")
			)
			_card_label(status_s, HINT_COLOUR, 16)
			var gains: Dictionary = nd.get("gains", {})
			var now_p: Dictionary = nd.get("purity_now", {})
			for e in gains:
				_card_label(
					(
						"  %s %s → %s"
						% [
							str(e),
							LinhCan.fmt(float(now_p.get(e, 0.0))),
							LinhCan.fmt(float(now_p.get(e, 0.0)) + float(gains[e]))
						]
					),
					AFFINITY_COLOUR,
					16
				)
		spoken.append(status_s)
		if mastery_reader.is_valid():
			var mcid: int = _canvas.node_cluster_id(id)
			if mcid >= 0:
				var mdto: Dictionary = mastery_reader.call(mcid, _plan, _mastery_plan)
				if not mdto.is_empty() and bool(mdto.get("valid", false)):
					var m_chosen: String = str(mdto.get("chosen_mastery_id", ""))
					var m_opt_id: String = m_chosen if m_chosen != "" else str(mdto.get("planned_mastery_id", ""))
					if m_opt_id != "":
						_card_box.add_child(HSeparator.new())
						var od: Dictionary = _find_mastery_option(mdto, m_opt_id)
						var m_name: String = str(od.get("name", m_opt_id))
						var m_sum: String = str(od.get("summary", ""))
						if m_sum == "":
							var mls: Array = Array(od.get("mod_lines", []))
							if not mls.is_empty():
								m_sum = str(mls[0])
						var m_hdr: String = (
							_t(
								(
									"ui.dao_do.mastery.node_card_active"
									if m_chosen != ""
									else "ui.dao_do.mastery.node_card_staged"
								),
								{"name": m_name}
							)
							. replace("◆", "")
							. replace("◈", "")
							. strip_edges()
						)
						var m_col: Color = STAT_COLOUR if m_chosen != "" else Color("#9FD3FF")
						_card_icon_label("badge_star_dao", m_hdr, m_col, 15, 16.0)
						spoken.append(m_hdr)
						if m_sum != "":
							_card_label(format_stat_line(m_sum, _loc()), m_col if m_chosen != "" else Color("#BFE3FF"), 14)
							spoken.append(m_sum)
					elif bool(mdto.get("unlocked", false)) and int(mdto.get("remaining_after_plan", 0)) > 0:
						var avail_s: String = (
							_t(
								"ui.dao_do.mastery.node_card_available",
								{"remaining": int(mdto.get("remaining_after_plan", 0))}
							)
							. replace("◆", "")
							. replace("◈", "")
							. strip_edges()
						)
						_card_icon_label("badge_star_dao", avail_s, HINT_COLOUR, 14, 15.0)
						spoken.append(avail_s)
		if _card_pinned:
			_style_wood_buttons(_card)
		_card.accessibility_name = ". ".join(spoken)
		_present_card(at)
	else:
		_card.visible = true
		_position_floating_panel(_card, at, Vector2(22, 18), _card.size)


func _card_label(text: String, col: Color, px: int) -> void:
	var l := _W.wlbl(_card_box, text, px, col, &"", "", true)
	l.custom_minimum_size.x = _card_inner_width()
	_W.ctl(l, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})


func _card_icon_label(sym_id: String, text: String, col: Color, px: int, icon_px: float = 16.0) -> void:
	var tex: Texture2D = UiSymbols.tex(sym_id, colourblind)
	if tex == null:
		_card_label(text, col, px)
		return
	var row := _W.hbox(_card_box, 6, "CardIconRow", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := _W.tex_rect(row, tex, Vector2(icon_px, icon_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _W.wlbl(row, text, px, col, &"", "", true)
	l.custom_minimum_size.x = maxf(120.0, _card_inner_width() - icon_px - 8.0)
	_W.ctl(l, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})


## Resolves raw internal scope bracket tokens (such as `[hoa]`, `[kim,thuy]`, `[physical>fire]`) in stat lines
## into localized player-facing element/tag names via [Loc] (`R-12`).
static func format_stat_line(raw_line: String, loc_override: Loc = null) -> String:
	if raw_line.is_empty() or not raw_line.contains("["):
		return raw_line
	if _re_scope_bracket == null:
		_re_scope_bracket = RegEx.new()
		_re_scope_bracket.compile("\\[([a-z0-9_,>\\-]+)\\]")
	var matches: Array[RegExMatch] = _re_scope_bracket.search_all(raw_line)
	if matches.is_empty():
		return raw_line
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var out: String = ""
	var cursor: int = 0
	for m in matches:
		var start_i: int = m.get_start()
		var end_i: int = m.get_end()
		if start_i > cursor:
			out += raw_line.substr(cursor, start_i - cursor)
		var inner: String = m.get_string(1)
		var resolved_parts := PackedStringArray()
		for raw_tok in inner.split(","):
			var tok: String = raw_tok.strip_edges().to_lower()
			if tok == "":
				continue
			if tok.contains(">"):
				var conv_parts := PackedStringArray()
				for ct in tok.split(">"):
					conv_parts.append(_resolve_scope_token(ct.strip_edges(), l))
				resolved_parts.append(" → ".join(conv_parts))
			else:
				resolved_parts.append(_resolve_scope_token(tok, l))
		if resolved_parts.is_empty():
			out += raw_line.substr(start_i, end_i - start_i)
		else:
			out += "(%s)" % ", ".join(resolved_parts)
		cursor = end_i
	if cursor < raw_line.length():
		out += raw_line.substr(cursor)
	return out


static func _resolve_scope_token(tok: String, l: Loc) -> String:
	var k: String = tok.strip_edges().to_lower()
	if k == "":
		return ""
	var elem_alias: String = {"fire": "hoa", "cold": "bang", "lightning": "loi", "chaos": "hon_don", "light": "quang"}.get(k, k)
	if l != null:
		var ov_el: String = l.resolve_optional_data("elements", elem_alias, "name")
		if ov_el != "":
			return ov_el
		if l.fmt != null:
			var disp: String = l.fmt.element_display(elem_alias, "tight_hud")
			if disp != "" and disp != elem_alias:
				return disp
		var ov_gl: String = l.resolve_optional_data("glossary", k, "name")
		if ov_gl != "":
			return ov_gl
		var dyn_s: String = HudReadouts.t_dyn(k, l)
		if dyn_s != "" and dyn_s != k:
			return dyn_s
	if _SCOPE_FALLBACKS.has(k):
		return str(_SCOPE_FALLBACKS[k])
	return k.replace("_", " ").capitalize()


## Formats a point count with proper singular/plural wording via [method Loc.tn].
static func points_text(n: int, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return "%d pt" % n if n == 1 else "%d pts" % n
	return l.tn("ui.dao_do.point", "ui.dao_do.points", n, {"n": n})


## Turns a raw area key ("el:kim", "var:loi", "border:kim:thuy", "chaos") into player-facing text.
static func area_label(area: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return area
	var a: String = area.strip_edges()
	if a == "chaos":
		return l.t("ui.dao_do.chaos_land")
	if a == "exact" or a == "":
		return l.t("ui.dao_do.neutral")
	if a.begins_with("el:") or a.begins_with("var:"):
		var k: String = a.get_slice(":", 1).to_lower()
		return _land_phrase(k, l)
	if a.begins_with("border:"):
		var k1: String = a.get_slice(":", 1).to_lower()
		var k2: String = a.get_slice(":", 2).to_lower()
		return l.t("ui.dao_do.border_of", {"a": _element_label(k1, l), "b": _element_label(k2, l)})
	return _land_phrase(a.to_lower(), l) if LAND_LABELS.has(a.to_lower()) else a


static func _element_label(key: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null and l.fmt != null:
		var disp: String = l.fmt.element_display(key, "rich_header")
		if disp != key:
			return disp
	return str(LAND_LABELS.get(key, key.replace("_", " ").replace("-", " ").capitalize()))


static func _land_phrase(key: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return str(LAND_LABELS.get(key, key.capitalize()))
	if key == "chaos":
		return l.t("ui.dao_do.chaos_land")
	if key == "hub":
		return l.t("ui.dao_do.central_hub")
	var el_base: String = l.fmt.element_display(key, "tight_hud")
	var el_rich: String = _element_label(key, l)
	if el_base != key and el_rich.begins_with(el_base) and el_rich.length() > el_base.length():
		return l.t("ui.dao_do.element_land", {"element": el_base}) + el_rich.substr(el_base.length())
	return l.t("ui.dao_do.element_land", {"element": el_rich})


func _area_words(area: String) -> String:
	return area_label(area, _loc())


func _ensure_search_names() -> void:
	if tree == null:
		return
	var l: Loc = _loc()
	var cur_loc: String = l.active_locale() if l != null else ""
	if not _names.is_empty() and _names_locale == cur_loc:
		return
	_names.clear()
	_names_locale = cur_loc
	var stat_cache: Dictionary = {}
	var area_cache: Dictionary = {}
	var cap_cache: Dictionary = {}
	var eff_cache: Dictionary = {}
	var mastery_grp_cache: Dictionary = {}
	for raw_id in tree.nodes:
		var id: int = int(raw_id)
		var nd: Dictionary = tree.nodes[raw_id] as Dictionary
		var parts := PackedStringArray()
		var raw_name: String = str(nd.get("name", ""))
		if raw_name != "":
			parts.append(raw_name)
		if l != null:
			var loc_name: String = l.resolve_optional_data("dao_do_map", str(id), "name")
			if loc_name != "" and loc_name != raw_name:
				parts.append(loc_name)
		var kind_s: String = str(nd.get("kind", ""))
		if kind_s != "":
			parts.append(kind_s)
		var area_s: String = str(nd.get("area", ""))
		if area_s != "":
			if not area_cache.has(area_s):
				var a_txt: String = area_label(area_s, l)
				var a_extra: String = area_s.replace(":", " ")
				area_cache[area_s] = "%s %s" % [a_txt, a_extra]
			parts.append(str(area_cache[area_s]))
		for raw_m in Array(nd.get("mods", [])):
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = raw_m as Dictionary
			var stat_id: String = str(m.get("stat", ""))
			if stat_id != "":
				if not stat_cache.has(stat_id):
					var sp := PackedStringArray([stat_id.replace("_", " ")])
					if l != null:
						if l.fmt != null:
							var s_fmt: String = l.fmt.stat_name(stat_id)
							if s_fmt != "" and s_fmt != stat_id:
								sp.append(s_fmt)
						var s_ov: String = l.resolve_optional_data("character_stat_labels", stat_id, "name")
						if s_ov != "":
							sp.append(s_ov)
					var alias_s: String = str(SEARCH_STAT_ALIASES.get(stat_id, ""))
					if alias_s != "":
						sp.append(alias_s)
					stat_cache[stat_id] = " ".join(sp)
				parts.append(str(stat_cache[stat_id]))
			for raw_sc in Array(m.get("scope", [])):
				var sc_s: String = str(raw_sc).strip_edges()
				if sc_s != "":
					parts.append(sc_s.replace("_", " "))
					if l != null and l.fmt != null:
						var sc_el: String = l.fmt.element_display(sc_s, "rich_header")
						if sc_el != "" and sc_el != sc_s:
							parts.append(sc_el)
		var grants: Variant = nd.get("grants", null)
		if grants is Dictionary:
			for gk in grants as Dictionary:
				var gks: String = str(gk)
				parts.append(gks)
				parts.append(_element_label(gks, l))
		var cap_id: int = int(nd.get("cap", 0))
		if cap_id > 0:
			if not cap_cache.has(cap_id):
				var cp := PackedStringArray(["capability nang luc 能力"])
				if l != null:
					var cn: String = l.resolve_optional_data("dao_do_capabilities", str(cap_id), "name")
					var cd: String = l.resolve_optional_data("dao_do_capabilities", str(cap_id), "desc")
					if cn != "":
						cp.append(cn)
					if cd != "":
						cp.append(cd)
				cap_cache[cap_id] = " ".join(cp)
			parts.append(str(cap_cache[cap_id]))
		var eff_s: String = str(nd.get("effect", ""))
		if eff_s != "":
			if not eff_cache.has(eff_s):
				var ep := PackedStringArray([eff_s])
				if l != null:
					for ef_field in ["name", "summary", "rule"]:
						var ev_s: String = l.resolve_optional_data("combat_effects", eff_s, ef_field)
						if ev_s != "":
							ep.append(ev_s)
				var wr: String = str(way_effect_rules.get(eff_s, ""))
				if wr != "":
					ep.append(wr)
				eff_cache[eff_s] = " ".join(ep)
			parts.append(str(eff_cache[eff_s]))
		var closes_s: String = str(nd.get("closes", ""))
		if closes_s != "":
			parts.append(closes_s)
		if kind_s == "notable" and nd.has("cluster") and nd["cluster"] != null:
			var cid: int = int(nd["cluster"])
			var gid: String = DaoDoMastery.cluster_group(tree, cid)
			if gid != "":
				if not mastery_grp_cache.has(gid):
					var mp := PackedStringArray(["mastery tinh thong 精通", gid.replace("_", " ")])
					if l != null:
						var g_ov: String = l.resolve_optional_data("dao_do_masteries", "group:" + gid, "name")
						if g_ov != "":
							mp.append(g_ov)
					if mastery_reader.is_valid():
						var mdto: Variant = mastery_reader.call(cid, [], {})
						if mdto is Dictionary and not (mdto as Dictionary).is_empty():
							var md: Dictionary = mdto as Dictionary
							var gnm: String = str(md.get("group_name", ""))
							if gnm != "":
								mp.append(gnm)
							for raw_opt in Array(md.get("options", [])):
								if raw_opt is Dictionary:
									var od: Dictionary = raw_opt as Dictionary
									var onm: String = str(od.get("name", ""))
									var osum: String = str(od.get("summary", ""))
									if onm != "":
										mp.append(onm)
									if osum != "":
										mp.append(osum)
									for ml in Array(od.get("mod_lines", [])):
										mp.append(str(ml))
					mastery_grp_cache[gid] = " ".join(mp)
				parts.append(str(mastery_grp_cache[gid]))
		_names[id] = TextNorm.fold(" ".join(parts))


func _node_matches_filter(id: int) -> bool:
	if _search_filter == SEARCH_FILTER_ALL or tree == null:
		return true
	var nd: Dictionary = tree.node(id)
	if nd.is_empty():
		return false
	match _search_filter:
		SEARCH_FILTER_NOTABLE:
			return str(nd.get("kind", "")) == "notable"
		SEARCH_FILTER_KEYSTONE:
			return str(nd.get("kind", "")) == "keystone"
		SEARCH_FILTER_CAPABILITY:
			return int(nd.get("cap", 0)) > 0
		SEARCH_FILTER_MASTERY:
			if str(nd.get("kind", "")) != "notable" or not nd.has("cluster") or nd["cluster"] == null:
				return false
			return DaoDoMastery.cluster_group(tree, int(nd["cluster"])) != ""
	return true


func _sync_filter_chip_styles() -> void:
	for fid in _filter_btns:
		var fb: Button = _filter_btns[fid] as Button
		if fb == null or not is_instance_valid(fb):
			continue
		var active: bool = str(fid) == _search_filter
		fb.set_pressed_no_signal(active)
		var norm: StyleBoxFlat = (
			_pad_box(ACTIVE_START_BG, Illustrated.BRASS, 2, 3, 8.0, 2.0)
			if active
			else _pad_box(Color("#241710"), Color(Illustrated.BRASS_DIM, 0.65), 1, 3, 8.0, 2.0)
		)
		var hov: StyleBoxFlat = _pad_box(
			Color("#3D2719") if active else Color("#322016"), Color("#F2CE74") if active else Illustrated.BRASS, 1, 3, 8.0, 2.0
		)
		var fc: Color = Color("#FFE89C") if active else HINT_COLOUR
		_W.apply_btn_styles(fb, norm, hov, hov, null, true, {"c": fc, "h": Illustrated.BONE, "p": Color("#FFE89C"), "hp": Illustrated.BONE}, 12, hov)


func _sync_search_nav() -> void:
	var has_matches: bool = not _matches.is_empty()
	if _active_tab == TAB_THE_WAY:
		has_matches = _count.text != "" and not _count.text.begins_with("0 ")
	if is_instance_valid(_search_prev):
		_search_prev.disabled = not has_matches
	if is_instance_valid(_search_next):
		_search_next.disabled = not has_matches


func _update_match_count_label(has_query: bool) -> void:
	if not has_query and _search_filter == SEARCH_FILTER_ALL:
		_count.text = ""
		_count.visible = false
	elif _match_at >= 0 and _match_at < _matches.size():
		_count.text = "%d/%d" % [_match_at + 1, _matches.size()]
		_count.visible = true
	else:
		_count.text = "%d %s" % [_matches.size(), _t("ui.dao_do.match") if _matches.size() == 1 else _t("ui.dao_do.matches")]
		_count.visible = true
	_sync_search_nav()


static func _query_ready(q: String) -> bool:
	if q.length() >= 2:
		return true
	return q.length() == 1 and q.unicode_at(0) >= 0x4E00


func _on_search(text: String) -> void:
	if _active_tab == TAB_THE_WAY:
		var wq: String = text.strip_edges()
		var wcnt: int = _way_graph_view.apply_search(text)
		_count.text = (
			"" if wq == "" else ("%d %s" % [wcnt, _t("ui.dao_do.match") if wcnt == 1 else _t("ui.dao_do.matches")])
		)
		_count.visible = _count.text != ""
		_sync_search_nav()
		return
	var q: String = TextNorm.fold(text.strip_edges())
	var has_q: bool = _query_ready(q)
	_matches = []
	if has_q or _search_filter != SEARCH_FILTER_ALL:
		_ensure_search_names()
		for raw_id in _names:
			var id: int = int(raw_id)
			if not _node_matches_filter(id):
				continue
			if not has_q or str(_names[raw_id]).contains(q):
				_matches.append(id)
	_matches.sort()
	_match_at = -1
	_canvas.set_matches(_matches)
	_update_match_count_label(q != "")


func _on_search_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or is_ime_active():
		return
	var ke := event as InputEventKey
	if ke.shift_pressed and (ke.physical_keycode == KEY_ENTER or ke.physical_keycode == KEY_KP_ENTER):
		_prev_match()
		_search.accept_event()


func _on_search_enter(_t_val: String) -> void:
	if Input.is_key_pressed(KEY_SHIFT):
		_prev_match()
		return
	_next_match()


func _step_search_match(delta: int) -> int:
	if _active_tab == TAB_THE_WAY:
		if delta < 0 and _way_graph_view.has_method("prev_match"):
			return int(_way_graph_view.call("prev_match"))
		return _way_graph_view.next_match()
	if _matches.is_empty():
		return -1
	var sz: int = _matches.size()
	if _match_at < 0:
		_match_at = sz - 1 if delta < 0 else 0
	else:
		_match_at = (_match_at + delta + sz) % sz
	var id: int = int(_matches[_match_at])
	_canvas.centre_on(id, 24.0)
	_sel = id
	_canvas.select(id)
	_card_id = -2
	_show_card(id, _canvas.screen_pos_of(id))
	_update_match_count_label(_search.text.strip_edges() != "")
	return id


func _next_match() -> void:
	_step_search_match(1)


func _prev_match() -> void:
	_step_search_match(-1)


func _canvas_keys(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.is_pressed() or _search.has_focus() or is_ime_active():
		return
	var k := event as InputEventKey
	var dir: Vector2 = _KEY_DIRS.get(k.physical_keycode, Vector2.ZERO)
	if dir != Vector2.ZERO:
		if k.shift_pressed:
			_step_selection(dir)
		else:
			_canvas.pan(-dir * 60.0)
	else:
		match k.physical_keycode:
			KEY_EQUAL, KEY_KP_ADD:
				_canvas.zoom_by(1.25)
			KEY_MINUS, KEY_KP_SUBTRACT:
				_canvas.zoom_by(0.8)
			KEY_0, KEY_KP_0:
				_canvas.fit()
			KEY_HOME:
				_canvas.centre_on_set(Array(view.get("open", [])), float(cfg.get("open_scale", 18.0)))
			KEY_P, KEY_ENTER, KEY_KP_ENTER:
				if _sel >= 0:
					_on_click(_sel)
			_:
				return
	_canvas.accept_event()


func _step_selection(dir: Vector2) -> void:
	var from: int = _sel if _sel >= 0 else int(view.get("start", -1))
	if tree == null or from < 0:
		return
	var p0 := Vector2(float(tree.node(from).get("x", 0.0)), float(tree.node(from).get("y", 0.0)))
	var best: int = -1
	var best_score: float = -INF
	for nb in tree.neighbors(from):
		var nd: Dictionary = tree.node(int(nb))
		var d := Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0))) - p0
		if d.length() == 0.0:
			continue
		var score: float = d.normalized().dot(dir)
		if score > best_score:
			best_score = score
			best = int(nb)
	if best >= 0 and best_score > 0.2:
		_sel = best
		_canvas.select(best)
		_canvas.centre_on(best, _canvas.scale_px())
		_card_id = -2
		_show_card(best, _canvas.screen_pos_of(best))


## Canonical Partial Gamepad axis handling (`Left stick` pan, `LT`/`RT` zoom) on Đạo Đồ and The Way canvases.
func _process(delta: float) -> void:
	if not is_visible_in_tree() or (_active_tab != TAB_DAO_DO and _active_tab != TAB_THE_WAY):
		return
	var pads: Array = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = int(pads[0])
	var target: Control = _way_graph_view if _active_tab == TAB_THE_WAY else _canvas
	var sx: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
	var sy: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	var stick := Vector2(sx if absf(sx) > 0.22 else 0.0, sy if absf(sy) > 0.22 else 0.0)
	if stick != Vector2.ZERO:
		target.pan(-stick * 420.0 * delta)
	var lt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	var rt: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
	if rt > 0.25:
		target.zoom_by(1.0 + rt * 1.4 * delta)
	elif lt > 0.25:
		target.zoom_by(1.0 / (1.0 + lt * 1.4 * delta))


## Handles Partial Gamepad button events (`D-pad` spatial step, `A` plan/unplan) and `Ctrl+F` search focus.
## Public helper [method handle_gamepad_button] allows unit/integration tests to verify bindings deterministically.
func handle_gamepad_button(button_index: int) -> bool:
	if not is_visible_in_tree():
		return false
	if _DPAD_DIRS.has(button_index):
		var dir: Vector2 = _DPAD_DIRS[button_index]
		if _active_tab == TAB_DAO_DO:
			_step_selection(dir)
		elif _active_tab == TAB_THE_WAY:
			_way_graph_view.step_selection(dir)
		else:
			_side_tree_view.step_selection(dir)
		return true
	if button_index == JOY_BUTTON_A:
		var fo: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		if _active_tab == TAB_DAO_DO and (fo == null or fo == _canvas) and _sel >= 0:
			_on_click(_sel)
			return true
		if (
			_active_tab == TAB_SIDE_TREES
			and (fo == null or fo == _side_tree_view.first_focus())
			and _side_tree_view._selected_node_id != ""
		):
			_side_tree_view.plan_add_rank(_side_tree_view._selected_node_id)
			return true
		if (
			_active_tab == TAB_THE_WAY
			and (fo == null or fo == _way_graph_view.first_focus())
			and _way_graph_view._selected_node_id >= 0
		):
			_way_graph_view.click_node(_way_graph_view._selected_node_id)
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.physical_keycode == KEY_ESCAPE:
			if InputGuards.is_text_input_active(get_viewport()) and InputGuards.cancel_text_input(get_viewport()):
				get_viewport().set_input_as_handled()
			elif is_mastery_popover_open():
				close_mastery_popover()
				get_viewport().set_input_as_handled()
			elif _mastery_mode:
				set_mastery_mode(false)
				get_viewport().set_input_as_handled()
		elif not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed and ke.physical_keycode == KEY_M:
			if _active_tab == TAB_DAO_DO and not _search.has_focus() and not is_ime_active() and _armed == "":
				set_mastery_mode(not _mastery_mode)
				get_viewport().set_input_as_handled()
		elif (
			ke.ctrl_pressed
			and ke.physical_keycode == KEY_F
			and (_active_tab == TAB_DAO_DO or _active_tab == TAB_THE_WAY)
		):
			_search.grab_focus()
			get_viewport().set_input_as_handled()
	elif (
		event is InputEventJoypadButton
		and event.is_pressed()
		and handle_gamepad_button((event as InputEventJoypadButton).button_index)
	):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _set_up:
		_update_minimap_size()
		_search.custom_minimum_size = Vector2(148.0 if _is_compact_vp() else 188.0, TOOLBAR_CONTROL_H)
		_position_view_overlay.call_deferred()
		if _card.visible:
			_reposition_card.call_deferred(_card_anchor_at)
	elif what == NOTIFICATION_VISIBILITY_CHANGED and _set_up:
		_position_view_overlay.call_deferred()
	elif what == NOTIFICATION_PREDELETE:
		for c in [
			_search,
			_search_prev,
			_search_next,
			_count,
			_counters,
			_mastery_badge,
			_apply,
			_reset,
			_side_tree_view,
			_way_graph_view,
			_canvas,
			_minimap,
			_card,
			_card_scroll,
			_card_box,
			_mastery_popover,
			_mastery_scroll,
			_mastery_box,
			_benchmark_panel,
			_benchmark_box,
			_seeds_panel,
			_seeds_box
		]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
