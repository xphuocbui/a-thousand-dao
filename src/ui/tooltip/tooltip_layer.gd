class_name TooltipLayer
extends Control
## The game's own tooltip layer (design/ux/hud.md, Tooltips): nested, lockable, hoverable tooltips above everything.
## Godot's built-in tooltip cannot lock, nest or be hovered into, so sources leave [member Control.tooltip_text] empty
## and carry their tip as metadata instead ([method set_tip]). The rules live in [TooltipChain]; this node feeds it what
## the pointer is over each frame and draws the levels.
##
## A tip is a String (a title only), a content Dictionary, or a Callable(local_pos: Vector2) -> String or Dictionary
## for controls whose tip depends on where the pointer is (an ItemList row, a map place). local_pos is
## [constant Vector2.INF] for a keyboard open (Q): the callable then describes the focused or selected item.
## Content: {id (optional; tells items of one control apart), title, fact, summary, body: Array of String or
## {text, key} (a highlighted word), lines: Array (a Breakdown), wiki: String (the term key, optional)}.
##
## Greybox slice: no title strips at a high UI scale, no gamepad Y / d-pad, no screen-reader announcements yet
## (production/qa/evidence/hud-greybox/README.md lists them).

## A highlighted word at the last level, or an "Open in wiki" button, was pressed.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal wiki_requested(key: String)
## A root tooltip opened (for Q3b `hint_tooltip_pin` first-hover tracking, AC-GL-24).
signal tooltip_opened(source_id: String, content: Dictionary)
## A tooltip chain became locked (timer, middle-click, click, or Q/F2; retires `hint_tooltip_pin`).
signal tooltip_locked(level_count: int)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const META := &"tip"
const WORD_META := &"tip_word"
const CLICKABLE_META := &"tip_clickable"

## The rules; configure it from ui_hud.json's "tooltips" block.
var chain := TooltipChain.new()
## Red-green colourblind mode for inline symbols and semantic polarity colours (set by host or per-tooltip metadata).
var colourblind: bool = false
## Reduced motion flag propagated from PlayerSettings (replaces animated lock-progress ring sweep with static stepped cue).
var reduced_motion: bool = false
## Returns the Control that gets focus when a closing tooltip held focus and where it came from is gone (End turn).
var fallback_focus: Callable = func() -> Control: return null
## Returns true while the game state must not be read (the session's background job runs). While it does, the layer
## strictly refuses all [Callable] tips (so GameSession/WorldDB are never touched off-contract), while still allowing
## pure static [String] / [Dictionary] tips (such as disabled-button "Finishing current season..." hints; ADR-0005, ADR-0017).
var busy: Callable = func() -> bool: return false
## Optional viewport-space [Rect2] list (e.g. bottom-left zoom bars, minimaps) that placed tooltip cards avoid overlapping (`R-9`).
var avoid_rects: Array = []

## The input action that opens the focused element's tooltip (Q and F2 by default; rebindable through the InputMap).
const ACTION := &"tooltip_open"
## High CanvasLayer index placing TooltipLayer strictly above Godot OptionButton / PopupMenu embedded popups (ADR-0005).
const CANVAS_LAYER := 1050
## Minimum top Y coordinate so tooltips anchored near the Z1 top bar never overlap Z1 (BAR_TOP 16 + bar height 56 + 2 px clearance).
const TOP_BAR_SAFE_Y := 74.0
## Narrow-viewport threshold below which clamped deep child tooltips cascade so ancestor headers stay clickable.
const NARROW_CASCADE_WIDTH := 1450.0
const CASCADE_STEP_X := 24.0
const CASCADE_STEP_Y := 28.0

const HEADER_PLAQUE_BG := Color("#24150E")
const HEADER_ICON_BG := Color("#120B07")
const LOCKED_BORDER_COLOR := Color("#D4AD5A")
const STANDARD_MIN_WIDTH := 368.0
const STANDARD_MAX_WIDTH := 396.0
static var _re_body_sym: RegEx = null

var _width: float = STANDARD_MIN_WIDTH
var _margin: float = 16.0
var _views: Array = []  # one PanelContainer per open level
var _view_keys: Array = []  # the level identity each view was built for
var _view_links: Array = []  # cached Array[LinkButton] per open level (O(1) words(i), zero find_children)
var _built_version: int = -1
var _root_source: Control = null
var _return_focus: Array = []  # per level: the control focus goes back to when it closes (keyboard)
var _last_input_mouse: bool = true
var _was_open: bool = false
var _was_locked: bool = false
var _live_region := Label.new()
var _last_mouse_pos: Vector2 = Vector2(-99999.0, -99999.0)
var _last_hovered_ctrl: Control = null
var _last_hit_chain_ver: int = -1
var _last_hit_busy: bool = false
var _last_hit_result: Dictionary = {"level": -1}
var _last_place_chain_ver: int = -1
var _last_place_vp_size: Vector2 = Vector2.ZERO
var _last_place_anchor_rect: Rect2 = Rect2()
var _last_place_view_mins: Array = []  # Array[Vector2] settled combined min size per view
var _last_place_avoid_rects: Array = []
var _hit_evals: int = 0
var _place_evals: int = 0


## Hosts [param tips] inside a high [CanvasLayer] attached to [param parent] so custom tooltips render above
## embedded Godot popups ([OptionButton], [PopupMenu]) without using built-in Godot tooltip APIs (ADR-0005).
static func host_in_canvas_layer(parent: Node, tips: TooltipLayer, layer_idx: int = CANVAS_LAYER) -> CanvasLayer:
	var cl := CanvasLayer.new()
	cl.name = "TooltipCanvasLayer"
	cl.layer = layer_idx
	cl.follow_viewport_enabled = false
	if tips.get_parent() != null:
		tips.get_parent().remove_child(tips)
	cl.add_child(tips)
	parent.add_child(cl)
	return cl


## The hosting [CanvasLayer] when elevated via [method host_in_canvas_layer], or null when mounted directly.
func canvas_layer() -> CanvasLayer:
	return get_parent() as CanvasLayer if get_parent() is CanvasLayer else null


## Puts [param tip] on [param c] and clears its built-in tooltip (see the class doc for the forms of a tip). A control
## whose mouse filter is IGNORE is set to PASS, so the engine can report it as hovered; PASS still lets the click
## through to its parent.
static func set_tip(c: Control, tip: Variant) -> void:
	c.tooltip_text = ""
	c.set_meta(META, tip)
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		c.mouse_filter = Control.MOUSE_FILTER_PASS


## Marks [param c] as having its own left-click action so left-clicking it while its hover tooltip is open closes the
## unlocked tooltip and passes the click through instead of locking the tooltip (for clickable non-[BaseButton]
## controls like [MapView]).
static func set_clickable(c: Control, clickable: bool = true) -> void:
	if clickable:
		c.set_meta(CLICKABLE_META, true)
	elif c.has_meta(CLICKABLE_META):
		c.remove_meta(CLICKABLE_META)


## Splits authored text where [[key|shown words]] marks a highlighted word into body segments.
static func parse_body(text: String) -> Array:
	var out: Array = []
	var rest: String = text
	while true:
		var a: int = rest.find("[[")
		if a < 0:
			break
		var b: int = rest.find("]]", a)
		if b < 0:
			break
		if a > 0:
			out.append(rest.substr(0, a))
		var inner: String = rest.substr(a + 2, b - a - 2)
		var bar: int = inner.find("|")
		out.append(
			{"key": inner.substr(0, bar) if bar >= 0 else inner, "text": inner.substr(bar + 1) if bar >= 0 else inner}
		)
		rest = rest.substr(b + 2)
	if rest != "":
		out.append(rest)
	return out


static func _l10n_field(l: Loc, table: String, key: String, field: String, rec: Dictionary, fallback: String) -> String:
	if l == null:
		return fallback
	var v: String = l.resolve_data(table, key, field, rec, "en")
	return v if (not v.is_empty() and not v.begins_with("[MISSING:")) else fallback


## Builds tooltip content for the authored term [param key] of [param terms] (ui_terms.json "terms"); {} when unknown.
## Resolves localized [code]title[/code], [code]fact[/code], [code]summary[/code], and [code]body[/code]
## via Tier-2 [code]ui_terms[/code] overlay when [param loc_ref] (or default [Loc]) is active.
static func term_content(terms: Dictionary, key: String, loc_ref: Loc = null) -> Dictionary:
	var t: Dictionary = terms.get(key, {})
	if t.is_empty():
		return {}
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	var fact_s: String = str(t.get("fact", ""))
	return {
		"id": key,
		"title": _l10n_field(l, "ui_terms", key, "title", t, str(t.get("title", key))),
		"fact": _l10n_field(l, "ui_terms", key, "fact", t, fact_s) if not fact_s.is_empty() else "",
		"summary": _l10n_field(l, "ui_terms", key, "summary", t, str(t.get("summary", ""))),
		"body": parse_body(_l10n_field(l, "ui_terms", key, "body", t, str(t.get("body", "")))),
		"wiki": key,
	}


## Builds tooltip content for a Combat Effect keyed strictly by its immutable canonical English key
## via the Tier-2 [code]combat_effects[/code] overlay (never mutating internal combat keys).
static func effect_content(effect_key: String, base_rec: Dictionary = {}, loc_ref: Loc = null) -> Dictionary:
	if effect_key.is_empty():
		return {}
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	return {
		"id": effect_key,
		"title": _l10n_field(l, "combat_effects", effect_key, "name", base_rec, effect_key),
		"summary":
		_l10n_field(
			l, "combat_effects", effect_key, "summary", base_rec, str(base_rec.get("rule", base_rec.get("summary", "")))
		),
	}


## Builds tooltip content for a trait record via the Tier-2 [code]traits[/code] overlay.
static func trait_content(trait_id: String, base_rec: Dictionary = {}, loc_ref: Loc = null) -> Dictionary:
	if trait_id.is_empty():
		return {}
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	return {
		"id": trait_id,
		"title": _l10n_field(l, "traits", trait_id, "name", base_rec, str(base_rec.get("name", trait_id))),
		"summary":
		_l10n_field(
			l, "traits", trait_id, "summary", base_rec, str(base_rec.get("summary", base_rec.get("meaning", "")))
		),
	}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ensure_action()
	# Godot 4.7.1 AccessKit polite live region for tooltip open/lock announcements (ADR-0005).
	_live_region.name = "TooltipLiveRegion"
	_live_region.visible = true
	_live_region.modulate.a = 0.0
	_live_region.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_region.focus_mode = Control.FOCUS_NONE
	_live_region.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_live_region.custom_minimum_size = Vector2(1.0, 1.0)
	_live_region.offset_left = -10000.0
	_live_region.offset_top = -10000.0
	_live_region.offset_right = -9999.0
	_live_region.offset_bottom = -9999.0
	_live_region.accessibility_live = AccessibilityServer.LIVE_POLITE
	add_child(_live_region)


## Adds the tooltip action with its default keys (Q, F2) unless the project or a rebinding already defined it.
static func ensure_action() -> void:
	if InputMap.has_action(ACTION):
		return
	InputMap.add_action(ACTION)
	for k in [KEY_Q, KEY_F2]:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(ACTION, ev)


## Applies the "tooltips" knobs (player settings and designer knobs); takes effect at once.
func configure(cfg: Dictionary) -> void:
	chain.configure(cfg)
	_width = float(cfg.get("width", _width))
	_margin = float(cfg.get("edge_margin", _margin))


## True when [param c] is inside an open tooltip.
func owns(c: Control) -> bool:
	if c == null:
		return false
	for v in _views:
		if v == c or (v as Node).is_ancestor_of(c):
			return true
	return false


## True while a tooltip is open.
func is_open() -> bool:
	return chain.is_open()


## Closes every level (a season change, a window opening over the chain).
func close_all() -> void:
	chain.close_all()
	_sync()


## Esc on a tooltip: closes the top level and returns focus to where it came from (the parent's word, the source, or
## the fallback when the source is gone).
func close_top() -> void:
	if chain.is_open():
		chain.close_top()
		_sync()


## Live locale switch handler (ADR-0010, AC-L10N-12): closes transient hover tooltips while rebuilding
## locked tooltip chains in place without dismissing them or losing lock state.
func refresh_locale() -> void:
	if not chain.is_open():
		return
	if not chain.is_locked():
		close_all()
		return
	# Re-evaluate root content from its live source if still valid and not busy.
	if _root_source != null and is_instance_valid(_root_source) and not bool(busy.call()):
		var fresh: Dictionary = _content_of(_root_source, Vector2.INF)
		if not fresh.is_empty():
			chain.levels[0]["content"] = fresh
	# Re-resolve nested term levels from chain.resolve when present.
	for i in range(1, chain.levels.size()):
		var lv: Dictionary = chain.levels[i]
		var lkey: String = str(lv.get("key", ""))
		if lkey != "" and chain.resolve.is_valid():
			var refreshed: Variant = chain.resolve.call(lkey)
			if refreshed is Dictionary and not (refreshed as Dictionary).is_empty():
				lv["content"] = refreshed as Dictionary
	# Force full rebuild of all mounted tooltip cards in place (keep _view_keys aligned with _views).
	for i in _view_keys.size():
		_view_keys[i] = ""
	_built_version = -1
	_invalidate_hover_cache()
	_sync()


## The view of level [param i] (tests and the demo), or null.
func view(i: int) -> Control:
	return _views[i] if i >= 0 and i < _views.size() else null


## The highlighted word buttons of level [param i], in order (cached at build time, zero find_children).
func words(i: int) -> Array:
	if i < 0 or i >= _view_links.size():
		return []
	var arr: Array = _view_links[i]
	return arr


func _invalidate_hover_cache() -> void:
	_last_hit_chain_ver = -1
	_last_place_chain_ver = -1


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_last_input_mouse = true
	elif event is InputEventKey:
		_last_input_mouse = false
		_invalidate_hover_cache()
	if event is InputEventMouseButton and event.pressed:
		_invalidate_hover_cache()
		var mb: InputEventMouseButton = event
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			var hit: Dictionary = _hit(mb.position)  # the click's own position (layout coordinates at the root)
			var clickable: bool = (
				_root_source is BaseButton
				or (
					_root_source != null
					and is_instance_valid(_root_source)
					and bool(_root_source.get_meta(CLICKABLE_META, false))
				)
			)
			if chain.click(mb.button_index, hit, clickable):
				get_viewport().set_input_as_handled()
			_sync()
	elif event.is_action_pressed(ACTION, false, true):
		var busy_now: bool = bool(busy.call())
		_invalidate_hover_cache()
		var owner_ctl: Control = get_viewport().gui_get_focus_owner()
		var is_f2: bool = event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_F2
		if not is_f2 and InputGuards.is_text_input_active(get_viewport()):
			return
		if owner_ctl is LinkButton and owns(owner_ctl):
			if not busy_now:
				_press_word(owner_ctl, true)
				get_viewport().set_input_as_handled()
			return
		var src: Control = _source_of(owner_ctl)
		if src != null:
			var content: Dictionary = _content_of(src, Vector2.INF, not busy_now)
			if not content.is_empty():
				chain.open_keyboard(_source_id(src, content), content)
				_root_source = src
				_sync()
				_return_focus = [owner_ctl]
				_focus_into(0)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if (
		chain.is_open()
		and (_root_source == null or not is_instance_valid(_root_source) or not _root_source.is_visible_in_tree())
	):
		chain.close_all()
	var mouse_pos: Vector2 = get_global_mouse_position()
	var hovered_ctrl: Control = get_viewport().gui_get_hovered_control() if is_inside_tree() else null
	var busy_now: bool = bool(busy.call())
	var hit: Dictionary
	if (
		mouse_pos == _last_mouse_pos
		and hovered_ctrl == _last_hovered_ctrl
		and chain.version == _last_hit_chain_ver
		and busy_now == _last_hit_busy
	):
		hit = _last_hit_result
	else:
		hit = _hit(mouse_pos)
		_last_mouse_pos = mouse_pos
		_last_hovered_ctrl = hovered_ctrl
		_last_hit_chain_ver = chain.version
		_last_hit_busy = busy_now
		_last_hit_result = hit
	var root_before: String = str(chain.levels[0].source) if chain.is_open() else ""
	chain.advance(delta, hit)
	var root_now: String = str(chain.levels[0].source) if chain.is_open() else ""
	if root_now != "" and root_now != root_before and hit.has("control") and str(hit.get("source", "")) == root_now:
		_root_source = hit.control  # a pointer-opened (or replacing) root
		_return_focus = [null]
		_last_place_chain_ver = -1
	_sync()
	update_lock_progress()
	_place_all_if_dirty()


## What the pointer is over: the topmost open level and the word in it, or else a source and its content.
func _hit(p: Vector2) -> Dictionary:
	_hit_evals += 1
	var busy_now: bool = bool(busy.call())
	for i in range(_views.size() - 1, -1, -1):
		var v: Control = _views[i]
		if v.get_global_rect().has_point(p):
			var word: String = ""
			if not busy_now:
				for w in words(i):
					if (w as Control).get_global_rect().has_point(p):
						word = str(w.get_meta(WORD_META, ""))
			return {"level": i, "word": word}
	var hovered: Control = get_viewport().gui_get_hovered_control()
	var src: Control = _source_of(hovered)
	if src == null or not src.is_visible_in_tree():
		return {"level": -1}  # Godot updates its hover only on mouse motion: a hidden control can still read as hovered
	# ADR-0006 / ADR-0017: while busy.call() == true, allow pure static String/Dictionary tips
	# (e.g. disabled-button "Finishing current season..." hints) but STRICTLY refuse Callable tips.
	var content: Dictionary = _content_of(src, src.get_global_transform().affine_inverse() * p, not busy_now)
	if content.is_empty():
		return {"level": -1}
	return {"level": -1, "source": _source_id(src, content), "content": content, "control": src}


func _source_of(c: Control) -> Control:
	var n: Node = c
	while n != null and n != self:
		if n is Control and n.has_meta(META):
			return n
		n = n.get_parent()
	return null


func _content_of(src: Control, local: Vector2, allow_callable: bool = true) -> Dictionary:
	var tip: Variant = src.get_meta(META)
	if tip is Callable:
		if not allow_callable:
			return {}  # Never invoke a tip Callable while a BackgroundCall job is running
		tip = (tip as Callable).call(local)
	if tip is String:
		return {} if tip == "" else {"title": tip}
	if tip is Dictionary:
		return tip
	return {}


## A source is the control plus what it describes: the content's id, or its title when it has none (a map place or a
## row named by its text), so moving between two things of one control is a new source.
func _source_id(src: Control, content: Dictionary) -> String:
	return "%d|%s" % [src.get_instance_id(), str(content.get("id", content.get("title", "")))]


## Rebuilds the views when the chain changed (keeping the views of levels that did not change).
func _sync() -> void:
	if chain.version == _built_version:
		return
	_built_version = chain.version
	var n: int = chain.levels.size()
	var keep: int = 0
	while keep < mini(n, _views.size()) and _view_keys[keep] == _identity(keep):
		keep += 1
	# If keyboard focus is inside a level about to close, it goes back to where the lowest closing level came from (its
	# parent's word or its source), else to the fallback: on every close, not only Esc (4.6 dual focus: a freed control
	# would leave keyboard focus nowhere).
	var focus_back: Control = null
	var focus_lost: bool = false
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for i in range(keep, _views.size()):
		if owner_ctl != null and (_views[i] == owner_ctl or (_views[i] as Node).is_ancestor_of(owner_ctl)):
			focus_lost = true
			for j in range(keep, _views.size()):
				if j < _return_focus.size() and _return_focus[j] != null and is_instance_valid(_return_focus[j]):
					var rf: Control = _return_focus[j] as Control
					if rf.is_inside_tree() and rf.is_visible_in_tree() and not _in_views_from(rf, keep):
						focus_back = rf
						break
			break
	for i in range(_views.size() - 1, keep - 1, -1):
		var v: Control = _views[i]
		remove_child(v)
		v.queue_free()
	_views.resize(keep)
	_view_keys.resize(keep)
	_view_links.resize(keep)
	var rebuilt: bool = keep < n
	for i in range(keep, n):
		var built: Control = _build_view(i)
		_views.append(built)
		_view_keys.append(_identity(i))
		_view_links.append(Array(built.get_meta(&"_cached_links", [])))
	if not chain.is_open():
		_root_source = null
	_return_focus.resize(n)
	if focus_lost:
		if (
			focus_back == null
			or not is_instance_valid(focus_back)
			or not focus_back.is_inside_tree()
			or not focus_back.is_visible_in_tree()
		):
			focus_back = fallback_focus.call()
		if (
			focus_back != null
			and is_instance_valid(focus_back)
			and focus_back.is_inside_tree()
			and focus_back.is_visible_in_tree()
		):
			focus_back.grab_focus()
	for i in n:
		var is_lv_locked: bool = bool(chain.levels[i].locked)
		var mark: Control = (_views[i].get_meta(&"lock_mark") as Control) if _views[i].has_meta(&"lock_mark") else null
		if mark != null:
			mark.visible = is_lv_locked
		if _views[i] is PanelContainer:
			_apply_card_depth_style(_views[i] as PanelContainer, i, is_lv_locked)
	var now_open: bool = chain.is_open()
	var now_locked: bool = chain.is_locked()
	if now_open and not _was_open:
		var root_lvl: Dictionary = chain.levels[0]
		var root_content: Dictionary = Dictionary(root_lvl.get("content", {})).duplicate(true)
		_live_region.text = str(root_content.get("title", ""))
		tooltip_opened.emit(str(root_lvl.get("source", "")), root_content)
	if now_locked and not _was_locked:
		var top_content: Dictionary = Dictionary(chain.levels[n - 1].get("content", {})) if n > 0 else {}
		_live_region.text = "%s (%s)" % [str(top_content.get("title", "")), _t("ui.common.locked")]
		tooltip_locked.emit(n)
	_was_open = now_open
	_was_locked = now_locked
	update_lock_progress()
	_place_all()
	if rebuilt and not _views.is_empty() and is_inside_tree():
		call_deferred(&"_place_all_if_dirty")


func _in_views_from(c: Control, from: int) -> bool:
	for i in range(from, _views.size()):
		if _views[i] == c or (_views[i] as Node).is_ancestor_of(c):
			return true
	return false


func _identity(i: int) -> String:
	return "%s|%s" % [str(chain.levels[i].source), str(chain.levels[i].key)]


static func _apply_card_depth_style(panel: PanelContainer, depth: int, locked_state: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Illustrated.PAPER
	sb.border_color = LOCKED_BORDER_COLOR if locked_state else Illustrated.BRASS
	sb.set_border_width_all(2 if locked_state else 1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(12.0)
	sb.shadow_size = 8 + depth * 4
	sb.shadow_color = Color(0.0, 0.0, 0.0, clampf(0.32 + float(depth) * 0.08, 0.32, 0.62))
	sb.shadow_offset = Vector2(float(2 + depth), float(3 + depth * 2))
	panel.add_theme_stylebox_override(&"panel", sb)


func _make_card_shell(
	card_w: float,
	content_w: float,
	sep: int,
	a11y_name: String,
	a11y_desc: String,
	depth: int = 0,
	locked_state: bool = false
) -> Array:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	_apply_card_depth_style(panel, depth, locked_state)
	_W.ctl(
		panel, {"mf": Control.MOUSE_FILTER_STOP, "fm": Control.FOCUS_ALL, "min": Vector2(card_w, 0), "a11y": a11y_name}
	)
	panel.size = Vector2(card_w, 0.0)
	panel.accessibility_description = a11y_desc
	var box := _W.vbox(panel, sep)
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.size = Vector2(content_w, 0.0)
	return [panel, box]


func _make_body_scroll(
	panel: PanelContainer, box: VBoxContainer, content_w: float, inner_w: float, sep: int, set_inner_min: bool = false
) -> VBoxContainer:
	var body_scroll := _W.scroll(
		box, "BodyScroll", ScrollContainer.SCROLL_MODE_DISABLED, ScrollContainer.SCROLL_MODE_DISABLED, true, false
	)
	body_scroll.follow_focus = true
	body_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body_scroll.custom_minimum_size = Vector2(content_w, 0.0)
	body_scroll.size = Vector2(content_w, 0.0)
	body_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	var body_box := _W.vbox(body_scroll, sep, "BodyContent", true)
	body_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if set_inner_min:
		body_box.custom_minimum_size = Vector2(inner_w, 0.0)
	body_box.size = Vector2(inner_w, 0.0)
	panel.set_meta(&"body_scroll", body_scroll)
	panel.set_meta(&"body_box", body_box)
	return body_box


func _is_colourblind(c: Dictionary = {}) -> bool:
	if c.has("colourblind"):
		var cv: Variant = c.get("colourblind", null)
		if cv is bool:
			return cv as bool
	if colourblind:
		return true
	if has_meta(&"colourblind"):
		var mv: Variant = get_meta(&"colourblind", false)
		if mv is bool and (mv as bool):
			return true
	return UiSymbols.is_colourblind()


static func _resolve_icon_value(raw: Variant, cb: bool) -> Texture2D:
	if raw is Texture2D:
		return raw as Texture2D
	var s: String = str(raw).strip_edges()
	if s == "":
		return null
	if s.begins_with("res://"):
		return Illustrated.tex(s)
	return UiSymbols.tex(s, cb)


static func _resolve_header_icon(c: Dictionary, cb: bool) -> Texture2D:
	if c.has("icon"):
		var t_ic: Texture2D = _resolve_icon_value(c.get("icon"), cb)
		if t_ic != null:
			return t_ic
	if c.has("symbol"):
		var t_sym: Texture2D = _resolve_icon_value(c.get("symbol"), cb)
		if t_sym != null:
			return t_sym
	var id_s: String = str(c.get("id", "")).strip_edges()
	if id_s != "":
		var tid: String = UiSymbols.term_icon_id(id_s)
		if tid != "":
			var t_id: Texture2D = UiSymbols.tex(tid, cb)
			if t_id != null:
				return t_id
		var t_direct_id: Texture2D = UiSymbols.tex(id_s, cb)
		if t_direct_id != null:
			return t_direct_id
	var wiki_s: String = str(c.get("wiki", "")).strip_edges()
	if wiki_s != "":
		var wid: String = UiSymbols.term_icon_id(wiki_s)
		if wid != "":
			var t_wk: Texture2D = UiSymbols.tex(wid, cb)
			if t_wk != null:
				return t_wk
		var t_direct_wk: Texture2D = UiSymbols.tex(wiki_s, cb)
		if t_direct_wk != null:
			return t_direct_wk
	return null


static func _resolve_segment_icon(seg: Dictionary, term_key: String, term_kind: String, cb: bool) -> Texture2D:
	if seg.has("icon"):
		var t_ic: Texture2D = _resolve_icon_value(seg.get("icon"), cb)
		if t_ic != null:
			return t_ic
	var sym_id: String = UiSymbols.term_icon_id(term_key, term_kind)
	if sym_id != "":
		var t_term: Texture2D = UiSymbols.tex(sym_id, cb)
		if t_term != null:
			return t_term
	if term_key != "":
		return UiSymbols.tex(term_key, cb)
	return null


static func _split_body_sym_tokens(text: String) -> Array:
	if not text.contains("{sym"):
		return [text]
	if _re_body_sym == null:
		_re_body_sym = RegEx.new()
		_re_body_sym.compile("\\{sym:([A-Za-z0-9_:\\-]+)\\}|\\{sym_([A-Za-z0-9_]+)\\}")
	var out: Array = []
	var cursor: int = 0
	for m in _re_body_sym.search_all(text):
		var start_i: int = m.get_start()
		var end_i: int = m.get_end()
		if start_i > cursor:
			out.append(text.substr(cursor, start_i - cursor))
		var col_id: String = m.get_string(1)
		var und_id: String = m.get_string(2)
		var sym_id: String = col_id if col_id != "" else ("sym_" + und_id)
		out.append({"sym": sym_id, "alt": und_id})
		cursor = end_i
	if cursor < text.length():
		out.append(text.substr(cursor))
	return out


static func _make_inline_icon(tex: Texture2D, px: float = 16.0, node_name: String = "") -> TextureRect:
	var tr := _W.tex_rect(null, tex, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name)
	tr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _is_self_term_link(c: Dictionary, term_key: String, seg_text: String = "") -> bool:
	var key_norm: String = TextNorm.fold(term_key).strip_edges()
	var key_sp: String = key_norm.replace("_", " ").strip_edges()
	var seg_norm: String = TextNorm.fold(seg_text).strip_edges()
	if key_norm == "" and seg_norm == "":
		return false
	for field_name in ["id", "wiki"]:
		var f_norm: String = TextNorm.fold(str(c.get(field_name, ""))).strip_edges()
		if f_norm != "":
			var f_sp: String = f_norm.replace("_", " ").strip_edges()
			if key_norm != "" and (key_norm == f_norm or key_sp == f_sp):
				return true
	var title_raw: String = str(c.get("title", "")).strip_edges()
	if title_raw != "":
		var title_norm: String = TextNorm.fold(title_raw).strip_edges()
		var paren_open: int = title_raw.find("(")
		var paren_close: int = title_raw.find(")", paren_open + 1) if paren_open >= 0 else -1
		var title_base: String = TextNorm.fold(title_raw.substr(0, paren_open)).strip_edges() if paren_open > 0 else title_norm
		var title_paren: String = (
			TextNorm.fold(title_raw.substr(paren_open + 1, paren_close - paren_open - 1)).strip_edges()
			if (paren_open >= 0 and paren_close > paren_open + 1)
			else ""
		)
		for cand in [title_norm, title_base, title_paren]:
			if cand == "":
				continue
			if key_sp != "" and (key_sp == cand or key_norm == cand):
				return true
			if seg_norm != "" and seg_norm == cand:
				return true
	return false


static func _make_rtxt_line(
	parent: Control, raw_text: String, font_size: int, col: Color, width: float, ctl_name: String, cb: bool
) -> RichTextLabel:
	var clean_text: String = raw_text
	var has_warn_sym: bool = (
		clean_text.contains("{sym:status_warn}")
		or clean_text.contains("{sym:sym_warning}")
		or clean_text.contains("{sym_warning}")
	)
	var prepend_warn_icon: bool = false
	if has_warn_sym:
		clean_text = clean_text.replace("[!] ", "").replace("[!]", "")
	elif clean_text.strip_edges().begins_with("[!]"):
		clean_text = clean_text.strip_edges().trim_prefix("[!]").strip_edges()
		prepend_warn_icon = true
	var bb: String = UiSymbols.auto_decorate_line(clean_text, font_size, true, cb)
	if prepend_warn_icon and not bb.begins_with("[img "):
		var warn_bb: String = UiSymbols.bb("status_warn", UiSymbols.icon_px(font_size), cb)
		if warn_bb != "":
			bb = "%s %s" % [warn_bb, bb]
	var r: RichTextLabel = _W.rtxt(parent, bb, font_size, col, true, ctl_name, true, clean_text)
	r.theme_type_variation = &"PaperRichText"
	r.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	r.custom_minimum_size = Vector2(width, 0.0)
	r.size = Vector2(width, 0.0)
	var vsb: VScrollBar = r.get_v_scroll_bar()
	if vsb != null:
		vsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build_view(i: int) -> Control:
	var c: Dictionary = chain.levels[i].content
	var is_lv_locked: bool = bool(chain.levels[i].locked)
	var item_card: Dictionary = c.get("item_card", {}) if c.get("item_card") is Dictionary else {}
	if not item_card.is_empty():
		return _build_item_card_view(c, item_card, i, is_lv_locked)
	var fighter_card: Dictionary = c.get("fighter_card", {}) if c.get("fighter_card") is Dictionary else {}
	if not fighter_card.is_empty():
		return _build_fighter_card_view(c, fighter_card, i, is_lv_locked)
	var cb: bool = _is_colourblind(c)
	var card_w: float = clampf(maxf(_width, STANDARD_MIN_WIDTH), STANDARD_MIN_WIDTH, STANDARD_MAX_WIDTH)
	var content_w: float = maxf(120.0, card_w - 24.0)
	var inner_w: float = maxf(120.0, card_w - 36.0)
	var shell: Array = _make_card_shell(
		card_w, content_w, 5, str(c.get("title", "")), str(c.get("summary", "")), i, is_lv_locked
	)
	var panel: PanelContainer = shell[0]
	var box: VBoxContainer = shell[1]

	# Carved dark-rosewood header plaque with antique-brass bottom trim, optional 24x24 icon badge, bone title, and pushpin lock pill.
	var hdr_sb := _W.sb(HEADER_PLAQUE_BG, Illustrated.BRASS, 1, 3, 7.0, 5.0)
	hdr_sb.border_width_bottom = 2
	var header_plaque := _W.panel(box, hdr_sb, "TooltipHeaderPlaque", true)
	header_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_plaque.custom_minimum_size = Vector2(content_w, 0.0)
	header_plaque.size.x = content_w
	var head := _W.hbox(header_plaque, 6, "TooltipHeaderRow", true)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hdr_tex: Texture2D = _resolve_header_icon(c, cb)
	if hdr_tex != null:
		var icon_badge := _W.panel(
			head, _W.sb(HEADER_ICON_BG, Illustrated.BRASS, 1, 3, 2.0, 2.0), "TooltipHeaderIconBadge"
		)
		_W.ctl(
			icon_badge,
			{
				"sfh": Control.SIZE_SHRINK_BEGIN,
				"sfv": Control.SIZE_SHRINK_CENTER,
				"mf": Control.MOUSE_FILTER_IGNORE,
			}
		)
		var hdr_ic := _W.tex_rect(
			icon_badge, hdr_tex, Vector2(24.0, 24.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TooltipHeaderIcon"
		)
		hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _W.wlbl(head, str(c.get("title", "")), 16, Illustrated.BONE, &"RowLabel", "TooltipTitle", true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.custom_minimum_size = Vector2(40.0, 0.0)
	var lock_ring: Control = _make_lock_progress_ring()
	head.add_child(lock_ring)
	panel.set_meta(&"lock_progress_ring", lock_ring)
	var lock_pill: PanelContainer = _make_lock_pill()
	head.add_child(lock_pill)
	panel.set_meta(&"lock_mark", lock_pill)

	var fact_text: String = str(c.get("fact", ""))
	var summary_text: String = str(c.get("summary", ""))
	var body: Array = Array(c.get("body", []))
	var lines: Array = Array(c.get("lines", []))
	var bd_raw: Variant = c.get("breakdown", null)
	if bd_raw is Dictionary and not (bd_raw as Dictionary).is_empty():
		var bd_tip: Dictionary = GameWindow.structured_breakdown_tip(
			str(c.get("title", "")), bd_raw, summary_text, _loc()
		)
		var bd_lines: Array = Array(bd_tip.get("lines", []))
		if not bd_lines.is_empty():
			lines = bd_lines
		if fact_text == "" and str(bd_tip.get("fact", "")) != "":
			fact_text = str(bd_tip.get("fact", ""))
	if fact_text != "":
		_make_rtxt_line(box, fact_text, 14, Illustrated.GILT, content_w, "TooltipFact", cb)

	var wiki_key: String = str(c.get("wiki", ""))
	var epigraph_text: String = str(c.get("epigraph", "")).strip_edges()
	var lore_text: String = str(c.get("lore", "")).strip_edges()
	var has_scroll_body: bool = (
		epigraph_text != "" or summary_text != "" or not body.is_empty() or not lines.is_empty() or lore_text != ""
	)
	if has_scroll_body or wiki_key != "":
		_W.filigree_rule(box, 8.0, "HeaderDivider")
	var focusables: Array = []
	var link_buttons: Array = []
	if has_scroll_body:
		var body_box := _make_body_scroll(panel, box, content_w, inner_w, 5)
		if epigraph_text != "":
			var epi_bb: String = "[i][color=#5B432A]%s[/color][/i]" % epigraph_text.replace("[", "[lb]")
			var epi_rtl := _W.rtl(body_box, epi_bb, Color("#5B432A"), 13, "TooltipEpigraph", true)
			epi_rtl.selection_enabled = false
			epi_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			epi_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			epi_rtl.add_theme_font_size_override(&"italics_font_size", 13)
			epi_rtl.add_theme_font_size_override(&"bold_italics_font_size", 13)
			var evsb: VScrollBar = epi_rtl.get_v_scroll_bar()
			if evsb != null:
				evsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			epi_rtl.custom_minimum_size = Vector2(inner_w, 0)
			epi_rtl.size.x = inner_w
		if summary_text != "":
			_make_rtxt_line(body_box, summary_text, 15, Illustrated.INK, inner_w, "TooltipSummary", cb)
		if not body.is_empty():
			var flow := _W.hflow(body_box, 0)
			flow.custom_minimum_size = Vector2(inner_w, 0)
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size.x = inner_w
			var wiki_level: bool = chain.is_wiki_level(i)
			for seg in body:
				if seg is Dictionary:
					var seg_d: Dictionary = seg as Dictionary
					var term_key: String = str(seg_d.get("key", ""))
					var term_kind: String = str(seg_d.get("kind", LinkStyle.kind_of_key(term_key)))
					var seg_text: String = str(seg_d.get("text", ""))
					var link_tex: Texture2D = _resolve_segment_icon(seg_d, term_key, term_kind, cb)
					if _is_self_term_link(c, term_key, seg_text):
						var emp := _W.lbl(null, seg_text, 0, Illustrated.GILT, false, &"RowLabel")
						emp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
						emp.mouse_filter = Control.MOUSE_FILTER_IGNORE
						if link_tex != null:
							var emp_group := _W.hbox(flow, 3)
							emp_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
							emp_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
							emp_group.add_child(_make_inline_icon(link_tex, 16.0))
							emp_group.add_child(emp)
						else:
							flow.add_child(emp)
						continue
					var w := LinkButton.new()
					w.text = seg_text + (" ↗" if wiki_level else "")
					LinkStyle.apply(w, term_kind, str(seg_d.get("variant", "")), "paper")
					w.focus_mode = Control.FOCUS_ALL
					w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					w.set_meta(WORD_META, term_key)
					w.accessibility_description = _t(
						"ui.tooltip.opens_in_the_wiki" if wiki_level else "ui.tooltip.has_details_q"
					)
					w.pressed.connect(_press_word.bind(w, false))
					if link_tex != null:
						var link_group := _W.hbox(flow, 3)
						link_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
						link_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
						link_group.add_child(_make_inline_icon(link_tex, 16.0))
						link_group.add_child(w)
					else:
						flow.add_child(w)
					focusables.append(w)
					link_buttons.append(w)
				else:
					for tok in _split_body_sym_tokens(str(seg)):
						if tok is Dictionary:
							var tok_d: Dictionary = tok as Dictionary
							var tok_tex: Texture2D = UiSymbols.tex(str(tok_d.get("sym", "")), cb)
							if tok_tex == null and str(tok_d.get("alt", "")) != "":
								tok_tex = UiSymbols.tex(str(tok_d.get("alt", "")), cb)
							if tok_tex != null:
								var im := _W.margin(flow, 0, 2, 0, 0, true)
								im.size_flags_vertical = Control.SIZE_SHRINK_CENTER
								im.add_child(_make_inline_icon(tok_tex, 16.0))
						else:
							for word in _words_with_spaces(str(tok)):
								var wl := _W.lbl(flow, word, 0, Illustrated.INK)
								wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not lines.is_empty():
			if summary_text != "" or not body.is_empty():
				var sub_div := _W.rule(body_box, Color(Illustrated.BRASS_DIM, 0.55), 1.0, "LinesDivider")
				sub_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sub_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for line in lines:
				_make_rtxt_line(body_box, str(line), 14, Illustrated.INK, inner_w, "", cb)
		if lore_text != "":
			if summary_text != "" or not body.is_empty() or not lines.is_empty():
				var lore_div := _W.rule(body_box, Color(Illustrated.BRASS_DIM, 0.55), 1.0, "LoreDivider")
				lore_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lore_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var lore_bb: String = "[i][color=#5B432A]%s[/color][/i]" % lore_text.replace("[", "[lb]")
			var lore_rtl := _W.rtl(body_box, lore_bb, Color("#5B432A"), 13, "TooltipLore", true)
			lore_rtl.selection_enabled = false
			lore_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lore_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lore_rtl.add_theme_font_size_override(&"italics_font_size", 13)
			lore_rtl.add_theme_font_size_override(&"bold_italics_font_size", 13)
			var lvsb: VScrollBar = lore_rtl.get_v_scroll_bar()
			if lvsb != null:
				lvsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lore_rtl.custom_minimum_size = Vector2(inner_w, 0)
			lore_rtl.size.x = inner_w
	if wiki_key != "":
		var wiki := _W.btn(box, _t("ui.tooltip.open_in_wiki"), func(): wiki_requested.emit(wiki_key), "WikiButton")
		wiki.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		focusables.append(wiki)
	var footer_hint: String = str(c.get("footer_hint", ""))
	if footer_hint != "":
		var hint_row := _W.hbox(box, 4, "TooltipFooterHint")
		hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_make_rtxt_line(hint_row, footer_hint, 14, Illustrated.GILT, content_w, "", cb)
	panel.set_meta(&"_cached_links", link_buttons)
	add_child(panel)
	if not focusables.is_empty():
		var first: Control = focusables[0]
		var last: Control = focusables[-1]
		last.focus_next = last.get_path_to(first)
		first.focus_previous = first.get_path_to(last)
		panel.focus_next = panel.get_path_to(first)
	return panel


func _make_lock_pill() -> PanelContainer:
	var lock_pill := _W.panel(null, _W.sb(Color("#2A1A12"), Illustrated.BRASS, 1, 3, 4.0, 1.0), "LockBadge")
	_W.ctl(
		lock_pill,
		{
			"sfh": Control.SIZE_SHRINK_END,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_IGNORE,
			"vis": false,
		}
	)
	var row := _W.hbox(lock_pill, 2, "LockRow")
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pin_tex: Texture2D = UiSymbols.ornament_tex("tooltip_pin_brass", true)
	if pin_tex != null:
		var pin := _W.tex_rect(
			row, pin_tex, Vector2(12.0, 12.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LockPinIcon"
		)
		pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock_lbl := _W.lbl(row, _t("ui.common.locked"), 11, Illustrated.BONE, false, &"", "LockLabel")
	lock_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lock_pill


## True when Reduced Motion is active via settings or OS accessibility preference.
func is_reduced_motion() -> bool:
	return _W.is_reduced_motion(reduced_motion)


## Returns normalized CK3-style hover lock progress (`0.0..1.0`) for tooltip level [param i].
## Returns `0.0` when locked, timer lock is disabled, or `lock_delay <= 0`.
func lock_progress_for(i: int) -> float:
	if i < 0 or i >= chain.levels.size():
		return 0.0
	if not chain.lock_timer or chain.lock_delay <= 0.0:
		return 0.0
	var lv: Dictionary = chain.levels[i]
	if bool(lv.get("locked", false)):
		return 0.0
	var rest_t: float = float(lv.get("rest", 0.0))
	if rest_t <= 0.0:
		return 0.0
	return clampf(rest_t / chain.lock_delay, 0.0, 1.0)


## Refreshes every open tooltip view's CK3-style Lock-Progress Ring (`P2-4`), honoring `reduced_motion`.
func update_lock_progress() -> void:
	var rm: bool = is_reduced_motion()
	var n: int = mini(_views.size(), chain.levels.size())
	for i in n:
		var v: Control = _views[i]
		if v == null or not is_instance_valid(v) or not v.has_meta(&"lock_progress_ring"):
			continue
		var ring: Control = v.get_meta(&"lock_progress_ring") as Control
		if ring == null or not is_instance_valid(ring):
			continue
		var raw_p: float = lock_progress_for(i)
		var show_ring: bool = raw_p > 0.0 and not bool(chain.levels[i].get("locked", false))
		var disp_p: float = raw_p
		if rm and show_ring:
			# Honor reduced_motion: no continuous per-frame sweep — snap to discrete static state (0.5 while hovering).
			disp_p = 1.0 if raw_p >= 0.999 else 0.5
		var prev_vis: bool = ring.visible
		var prev_p: float = float(ring.get_meta(&"progress", -1.0))
		var prev_rm: bool = bool(ring.get_meta(&"reduced_motion", false))
		ring.visible = show_ring
		if show_ring and (not prev_vis or prev_rm != rm or absf(disp_p - prev_p) > 0.005):
			ring.set_meta(&"progress", disp_p)
			ring.set_meta(&"raw_progress", raw_p)
			ring.set_meta(&"reduced_motion", rm)
			ring.queue_redraw()
		elif not show_ring and prev_vis:
			ring.set_meta(&"progress", 0.0)
			ring.set_meta(&"raw_progress", 0.0)
			ring.set_meta(&"reduced_motion", rm)


func _make_lock_progress_ring() -> Control:
	var ring := Control.new()
	ring.name = "LockProgressRing"
	ring.custom_minimum_size = Vector2(16.0, 16.0)
	ring.size_flags_horizontal = Control.SIZE_SHRINK_END
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	ring.set_meta(&"progress", 0.0)
	ring.set_meta(&"raw_progress", 0.0)
	ring.set_meta(&"reduced_motion", false)
	ring.draw.connect(
		func():
			var p: float = clampf(float(ring.get_meta(&"progress", 0.0)), 0.0, 1.0)
			if p <= 0.0:
				return
			var rm: bool = bool(ring.get_meta(&"reduced_motion", false))
			var sz: Vector2 = ring.size
			var ctr: Vector2 = sz * 0.5
			var rad: float = maxf(3.0, minf(sz.x, sz.y) * 0.5 - 2.0)
			# Subtle recessed dark-wood track behind the brass progress ring
			ring.draw_arc(ctr, rad, 0.0, TAU, 24, Color("#4D3A24", 0.72), 2.0, true)
			if rm:
				# Static non-sweeping stepped lock-ready indicator under reduced_motion
				ring.draw_arc(ctr, rad, -PI * 0.5, -PI * 0.5 + TAU * p, 16, LOCKED_BORDER_COLOR, 2.2, true)
				ring.draw_circle(ctr, 2.2, LOCKED_BORDER_COLOR)
			else:
				var end_ang: float = -PI * 0.5 + TAU * p
				ring.draw_arc(ctr, rad, -PI * 0.5, end_ang, 28, LOCKED_BORDER_COLOR, 2.4, true)
				ring.draw_circle(ctr, 1.6, Color(LOCKED_BORDER_COLOR, 0.85))
	)
	return ring


func _attach_lock_ring_beside(panel: PanelContainer, lock_pill: PanelContainer) -> void:
	var ring: Control = _make_lock_progress_ring()
	panel.set_meta(&"lock_progress_ring", ring)
	var parent_n: Node = lock_pill.get_parent()
	if parent_n != null:
		parent_n.add_child(ring)
		parent_n.move_child(ring, lock_pill.get_index())
	else:
		panel.add_child(ring)


func _build_item_card_view(
	c: Dictionary, item_card: Dictionary, depth: int = 0, locked_state: bool = false
) -> Control:
	var cb: bool = _is_colourblind(c)
	var card_w: float = maxf(_width, 416.0)
	var content_w: float = maxf(120.0, card_w - 24.0)
	var inner_w: float = maxf(120.0, card_w - 36.0)
	var hdr: Dictionary = item_card.get("header", {}) if item_card.get("header") is Dictionary else {}
	var icon_path: String = str(c.get("icon", hdr.get("icon", "")))
	var icon_tex: Texture2D = Illustrated.tex(icon_path) if icon_path != "" else null
	var shell: Array = _make_card_shell(
		card_w,
		content_w,
		6,
		str(hdr.get("name", c.get("title", ""))),
		str(hdr.get("subtitle", c.get("summary", ""))),
		depth,
		locked_state
	)
	var panel: PanelContainer = shell[0]
	var box: VBoxContainer = shell[1]
	var lock_pill: PanelContainer = _make_lock_pill()
	panel.set_meta(&"lock_mark", lock_pill)
	box.add_child(
		ItemCardView.build_header(
			item_card, content_w, false, icon_tex, lock_pill, hdr.has("icon") or c.has("icon"), cb
		)
	)
	_attach_lock_ring_beside(panel, lock_pill)
	var body_box := _make_body_scroll(panel, box, content_w, inner_w, 5, true)
	ItemCardView.populate_body(body_box, item_card, inner_w, false, true, cb, _loc())
	if body_box.get_child_count() == 0 and panel.has_meta(&"body_scroll"):
		(panel.get_meta(&"body_scroll") as Control).visible = false
	var footer: Control = ItemCardView.build_footer(item_card, content_w, false, cb)
	if footer != null:
		box.add_child(footer)
	add_child(panel)
	return panel


func _build_fighter_card_view(
	c: Dictionary, fighter_card: Dictionary, depth: int = 0, locked_state: bool = false
) -> Control:
	var card_w: float = maxf(_width, FighterCardView.MIN_WIDTH)
	var content_w: float = maxf(120.0, card_w - 24.0)
	var pval: Variant = fighter_card.get("portrait", null)
	var portrait_tex: Texture2D = (
		(pval as Texture2D)
		if pval is Texture2D
		else (
			PortraitPicker.texture_for(pval as Dictionary)
			if (pval is Dictionary and not (pval as Dictionary).is_empty())
			else null
		)
	)
	var shell: Array = _make_card_shell(
		card_w,
		content_w,
		6,
		str(fighter_card.get("name", c.get("title", ""))),
		str(c.get("fact", fighter_card.get("realm", ""))),
		depth,
		locked_state
	)
	var panel: PanelContainer = shell[0]
	var box: VBoxContainer = shell[1]
	var lock_pill: PanelContainer = _make_lock_pill()
	panel.set_meta(&"lock_mark", lock_pill)
	box.add_child(FighterCardView.build_header(fighter_card, content_w, portrait_tex, lock_pill, _loc()))
	_attach_lock_ring_beside(panel, lock_pill)
	var body_box := _make_body_scroll(panel, box, content_w, content_w, 6, true)
	FighterCardView.populate_body(body_box, fighter_card, content_w, _loc())
	var footer: Control = FighterCardView.build_footer(fighter_card, content_w, _loc())
	if footer != null:
		box.add_child(footer)
	add_child(panel)
	return panel


## Splits plain text into words that keep their spaces ("in them; they" -> "in ", "them; ", "they"; a leading space
## stays on the first word), so the flow row needs no gap and punctuation after a highlighted word sits against it.
static func _words_with_spaces(text: String) -> Array:
	var out: Array = []
	var pieces: PackedStringArray = text.split(" ")
	var lead: String = ""
	for i in pieces.size():
		var w: String = pieces[i]
		if w == "":
			lead = " "
			continue
		out.append(lead + w + (" " if i < pieces.size() - 1 else ""))
		lead = ""
	return out


func _press_word(w: LinkButton, from_q: bool) -> void:
	var level: int = -1
	for i in _views.size():
		if (_views[i] as Node).is_ancestor_of(w):
			level = i
	var key: String = str(w.get_meta(WORD_META, ""))
	var keyboard: bool = from_q or not _last_input_mouse
	var res: String = chain.press_word(level, key, keyboard)
	if res == "wiki":
		wiki_requested.emit(key)
		return
	if res == "opened":
		_sync()
		_return_focus[level + 1] = w
		if keyboard:
			_focus_into(level + 1)


func _focus_into(i: int) -> void:
	var ws: Array = words(i)
	if not ws.is_empty():
		(ws[0] as Control).grab_focus()
	elif view(i) != null:
		var buttons: Array = view(i).find_children("*", "Button", true, false)
		(buttons[0] if not buttons.is_empty() else view(i)).grab_focus()


## Caps a tooltip card's scrollable body height so tall breakdowns fit inside [param max_total_h] (keeping header and
## "Open in wiki" visible on screen at 720p); compact tooltips that already fit stay unscrollable and shrink-wrap tightly (`R-9`).
func _fit_view_height(panel: Control, max_total_h: float) -> void:
	if not panel.has_meta(&"body_scroll") or not panel.has_meta(&"body_box"):
		return
	var scroll: ScrollContainer = panel.get_meta(&"body_scroll") as ScrollContainer
	var body_box: Control = panel.get_meta(&"body_box") as Control
	if scroll == null or body_box == null:
		return
	if not scroll.visible:
		panel.set_meta(&"_last_body_min_y", 0.0)
		return
	if max_total_h <= 0.0:
		if (
			scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED
			or not is_equal_approx(scroll.custom_minimum_size.y, 0.0)
		):
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.custom_minimum_size.y = 0.0
			scroll.size.y = 0.0
			scroll.update_minimum_size()
			panel.update_minimum_size()
		panel.set_meta(&"_last_body_min_y", body_box.get_combined_minimum_size().y)
		return
	# Compute chrome height directly without toggling scroll.visible (hiding BodyScroll destroys keyboard focus on child LinkButtons).
	var chrome_h: float = 0.0
	var sb: StyleBox = panel.get_theme_stylebox(&"panel")
	if sb != null:
		chrome_h += sb.get_margin(SIDE_TOP) + sb.get_margin(SIDE_BOTTOM)
	var box: Control = scroll.get_parent() as Control
	if box != null:
		var sep: float = float(box.get_theme_constant(&"separation"))
		var visible_cnt: int = 0
		for child in box.get_children():
			if child is Control and (child as Control).visible:
				visible_cnt += 1
				if child != scroll:
					chrome_h += (child as Control).get_combined_minimum_size().y
		chrome_h += sep * float(maxi(0, visible_cnt - 1))
	if not panel.has_meta(&"body_measured") or body_box.get_combined_minimum_size().y <= 0.0:
		body_box.update_minimum_size()
		panel.set_meta(&"body_measured", true)
	var content_h: float = body_box.get_combined_minimum_size().y
	panel.set_meta(&"_last_body_min_y", content_h)
	var max_body_h: float = maxf(48.0, max_total_h - chrome_h)
	var target_mode: ScrollContainer.ScrollMode = (
		ScrollContainer.SCROLL_MODE_AUTO if content_h > max_body_h + 0.5 else ScrollContainer.SCROLL_MODE_DISABLED
	)
	var target_min_y: float = max_body_h if target_mode == ScrollContainer.SCROLL_MODE_AUTO else 0.0
	var oversized_scroll: bool = (
		target_mode == ScrollContainer.SCROLL_MODE_DISABLED and scroll.size.y > content_h + 1.0
	)
	if (
		scroll.vertical_scroll_mode != target_mode
		or not is_equal_approx(scroll.custom_minimum_size.y, target_min_y)
		or oversized_scroll
	):
		scroll.vertical_scroll_mode = target_mode
		scroll.custom_minimum_size.y = target_min_y
		if target_mode == ScrollContainer.SCROLL_MODE_DISABLED:
			scroll.size.y = 0.0
		scroll.update_minimum_size()
		if box != null:
			box.size.y = 0.0
			box.update_minimum_size()
		panel.update_minimum_size()


func _views_need_shrink_or_refit() -> bool:
	if _last_place_view_mins.size() != _views.size():
		return true
	for i in _views.size():
		var v: Control = _views[i]
		if v == null or not is_instance_valid(v):
			continue
		var cur_min: Vector2 = v.get_combined_minimum_size()
		var prev_min: Vector2 = _last_place_view_mins[i] as Vector2
		if absf(cur_min.x - prev_min.x) > 0.5 or absf(cur_min.y - prev_min.y) > 0.5:
			return true
		if absf(v.size.y - cur_min.y) > 1.0 or absf(v.size.x - cur_min.x) > 1.0:
			return true
		if v.has_meta(&"body_box") and v.has_meta(&"_last_body_min_y"):
			var bbox: Control = v.get_meta(&"body_box") as Control
			if bbox != null and is_instance_valid(bbox):
				var last_bh: float = float(v.get_meta(&"_last_body_min_y", -1.0))
				if absf(bbox.get_combined_minimum_size().y - last_bh) > 0.5:
					return true
	return false


func _place_all_if_dirty() -> void:
	if _views.is_empty():
		_last_place_chain_ver = chain.version
		_last_place_view_mins.clear()
		return
	var vp_sz: Vector2 = size
	if (vp_sz.x <= 0.0 or vp_sz.y <= 0.0) and is_inside_tree():
		vp_sz = get_viewport_rect().size
	var anchor_rect: Rect2 = (
		_root_source.get_global_rect() if (_root_source != null and is_instance_valid(_root_source)) else Rect2()
	)
	if (
		chain.version == _last_place_chain_ver
		and vp_sz == _last_place_vp_size
		and anchor_rect == _last_place_anchor_rect
		and avoid_rects == _last_place_avoid_rects
		and not _views_need_shrink_or_refit()
	):
		return
	_place_all()


## Places every level beside what it describes, inside the edge margin and below the Z1 top bar, never over it:
## the root beside its source, each child beside its parent (right first, then left, cascading on narrow viewports).
## Strictly shrink-wraps each panel to its intrinsic minimum height (`R-9`) and avoids [member avoid_rects] when set.
func _place_all() -> void:
	_place_evals += 1
	var top_y: float = maxf(_margin, TOP_BAR_SAFE_Y)
	var vp_sz: Vector2 = size
	if (vp_sz.x <= 0.0 or vp_sz.y <= 0.0) and is_inside_tree():
		vp_sz = get_viewport_rect().size
	_last_place_chain_ver = chain.version
	_last_place_vp_size = vp_sz
	_last_place_anchor_rect = (
		_root_source.get_global_rect() if (_root_source != null and is_instance_valid(_root_source)) else Rect2()
	)
	_last_place_avoid_rects = avoid_rects.duplicate()
	_last_place_view_mins.clear()
	var area := Rect2(
		Vector2(_margin, top_y), Vector2(maxf(0.0, vp_sz.x - _margin * 2.0), maxf(0.0, vp_sz.y - top_y - _margin))
	)
	var placed: Array = []
	for i in _views.size():
		var v: Control = _views[i]
		_fit_view_height(v, area.size.y)
		v.update_minimum_size()
		var settled_min: Vector2 = v.get_combined_minimum_size()
		v.size = settled_min
		_last_place_view_mins.append(settled_min)
		var anchor: Rect2
		if i == 0:
			anchor = (
				_root_source.get_global_rect()
				if _root_source != null and is_instance_valid(_root_source)
				else Rect2(get_global_mouse_position(), Vector2.ONE)
			)
		else:
			anchor = placed[i - 1]
			var src_word: String = str(chain.levels[i].source)
			for w in words(i - 1):
				if str(w.get_meta(WORD_META, "")) == src_word:
					anchor = Rect2(
						Vector2(anchor.position.x, (w as Control).get_global_rect().position.y),
						Vector2(anchor.size.x, (w as Control).size.y)
					)
		var target_pos: Vector2 = _beside(anchor, v.size, area, i == 0, placed)
		if not avoid_rects.is_empty():
			var all_avoid: Array = avoid_rects.duplicate()
			if top_y > _margin:
				all_avoid.append(Rect2(0.0, 0.0, vp_sz.x, top_y))
			target_pos = clamp_rect_avoiding(v.size, target_pos, vp_sz, all_avoid, _margin)
			target_pos.y = maxf(target_pos.y, top_y)
		v.global_position = target_pos
		placed.append(Rect2(v.global_position, v.size))


## Clamps a floating card of size [param card_size] anchored near [param anchor_pos] inside viewport
## [param vp_size] (keeping [param margin] px clearance from every viewport edge) while shifting
## cleanly outside every [Rect2] in [param avoid_rects] (such as bottom-left zoom bars or bottom-right
## minimaps on `DaoDoScreen` and `WayGraphView`, `R-9`).
static func clamp_rect_avoiding(
	card_size: Vector2,
	anchor_pos: Vector2,
	vp_size: Vector2,
	avoid_rects: Array = [],
	margin: float = 12.0
) -> Vector2:
	var min_x: float = margin
	var min_y: float = margin
	var max_x: float = maxf(margin, vp_size.x - card_size.x - margin)
	var max_y: float = maxf(margin, vp_size.y - card_size.y - margin)
	var base := Vector2(clampf(anchor_pos.x, min_x, max_x), clampf(anchor_pos.y, min_y, max_y))
	var obstacles: Array[Rect2] = []
	for raw_r in avoid_rects:
		if raw_r is Rect2:
			var r: Rect2 = raw_r as Rect2
			if r.size.x > 0.0 and r.size.y > 0.0:
				obstacles.append(r)
	if obstacles.is_empty() or not _overlaps_any(Rect2(base, card_size), obstacles):
		return base

	var cands: Array[Vector2] = [base]
	for gap in [8.0, 2.0]:
		for obs in obstacles:
			# Above, right, left, below the obstacle
			cands.append(Vector2(clampf(base.x, min_x, max_x), clampf(obs.position.y - gap - card_size.y, min_y, max_y)))
			cands.append(Vector2(clampf(obs.end.x + gap, min_x, max_x), clampf(base.y, min_y, max_y)))
			cands.append(Vector2(clampf(obs.position.x - gap - card_size.x, min_x, max_x), clampf(base.y, min_y, max_y)))
			cands.append(Vector2(clampf(base.x, min_x, max_x), clampf(obs.end.y + gap, min_y, max_y)))
			# Corner combos for multi-obstacle layouts (e.g. bottom-left zoom bar + bottom-right minimap)
			for obs2 in obstacles:
				if obs2 == obs:
					continue
				cands.append(
					Vector2(
						clampf(obs2.end.x + gap, min_x, max_x),
						clampf(obs.position.y - gap - card_size.y, min_y, max_y)
					)
				)
				cands.append(
					Vector2(
						clampf(obs2.position.x - gap - card_size.x, min_x, max_x),
						clampf(obs.position.y - gap - card_size.y, min_y, max_y)
					)
				)

	var best_clear: Vector2 = base
	var best_clear_score: float = INF
	var found_clear: bool = false
	var best_fallback: Vector2 = base
	var best_fallback_area: float = INF
	var best_fallback_dist: float = INF
	for cand in cands:
		var r := Rect2(cand, card_size)
		var area_hit: float = 0.0
		var pad_hit: bool = false
		for obs in obstacles:
			var inter: Rect2 = r.intersection(obs)
			if inter.has_area():
				area_hit += inter.size.x * inter.size.y
			if r.intersects(obs.grow(6.0)):
				pad_hit = true
		var dist2: float = cand.distance_squared_to(base)
		if area_hit <= 0.0:
			var score: float = dist2 + (10000.0 if pad_hit else 0.0)
			if not found_clear or score < best_clear_score:
				found_clear = true
				best_clear_score = score
				best_clear = cand
		elif not found_clear:
			if area_hit < best_fallback_area - 1.0 or (absf(area_hit - best_fallback_area) <= 1.0 and dist2 < best_fallback_dist):
				best_fallback_area = area_hit
				best_fallback_dist = dist2
				best_fallback = cand
	return best_clear if found_clear else best_fallback


static func _overlaps_any(r: Rect2, rects: Array) -> bool:
	for e in rects:
		if (e as Rect2).intersects(r):
			return true
	return false


static func _overlaps_any_header(r: Rect2, rects: Array) -> bool:
	for e in rects:
		var er: Rect2 = e
		var hdr := Rect2(er.position, Vector2(er.size.x, minf(er.size.y, CASCADE_STEP_Y)))
		if hdr.intersects(r):
			return true
	return false


static func _beside(anchor: Rect2, sz: Vector2, area: Rect2, allow_vertical: bool, existing: Array = []) -> Vector2:
	var gap: float = 6.0
	var max_x: float = maxf(area.position.x, area.end.x - sz.x)
	var max_y: float = maxf(area.position.y, area.end.y - sz.y)
	var y: float = clampf(anchor.position.y, area.position.y, max_y)
	var right_fits: bool = anchor.end.x + gap + sz.x <= area.end.x
	var left_fits: bool = anchor.position.x - gap - sz.x >= area.position.x
	var right_pos := Vector2(anchor.end.x + gap, y)
	var left_pos := Vector2(anchor.position.x - gap - sz.x, y)
	if right_fits and not _overlaps_any(Rect2(right_pos, sz), existing):
		return right_pos
	if left_fits and not _overlaps_any(Rect2(left_pos, sz), existing):
		return left_pos
	if allow_vertical:
		var x: float = clampf(anchor.position.x, area.position.x, max_x)
		if anchor.position.y - gap - sz.y >= area.position.y:
			return Vector2(x, anchor.position.y - gap - sz.y)
		return Vector2(x, clampf(anchor.end.y + gap, area.position.y, max_y))
	var narrow: bool = area.size.x < NARROW_CASCADE_WIDTH
	if not narrow:
		if right_fits:
			return right_pos
		if left_fits:
			return left_pos
		return Vector2(clampf(anchor.end.x + gap, area.position.x, max_x), y)
	var pos: Vector2
	if right_fits:
		pos = right_pos
	elif left_fits:
		pos = left_pos
	else:
		pos = Vector2(clampf(anchor.position.x, area.position.x, max_x), y)
	var check_rects: Array = existing if not existing.is_empty() else [anchor]
	var steps: int = 0
	while steps <= check_rects.size() and _overlaps_any_header(Rect2(pos, sz), check_rects):
		steps += 1
		pos = Vector2(
			clampf(pos.x + CASCADE_STEP_X, area.position.x, max_x),
			clampf(pos.y + CASCADE_STEP_Y, area.position.y, max_y)
		)
	return pos
