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

const META := &"tip"
const WORD_META := &"tip_word"

## The rules; configure it from ui_hud.json's "tooltips" block.
var chain := TooltipChain.new()
## Returns the Control that gets focus when a closing tooltip held focus and where it came from is gone (End turn).
var fallback_focus: Callable = func() -> Control: return null
## Returns true while the game state must not be read (the session's background job runs). While it does, the layer
## calls no tip Callable: hovering and Q open nothing new (ADR-0005).
var busy: Callable = func() -> bool: return false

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

var _width: float = 340.0
var _margin: float = 16.0
var _views: Array = []          # one PanelContainer per open level
var _view_keys: Array = []      # the level identity each view was built for
var _view_links: Array = []     # cached Array[LinkButton] per open level (O(1) words(i), zero find_children)
var _built_version: int = -1
var _root_source: Control = null
var _return_focus: Array = []   # per level: the control focus goes back to when it closes (keyboard)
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
		out.append({"key": inner.substr(0, bar) if bar >= 0 else inner, "text": inner.substr(bar + 1) if bar >= 0 else inner})
		rest = rest.substr(b + 2)
	if rest != "":
		out.append(rest)
	return out


## Builds tooltip content for the authored term [param key] of [param terms] (ui_terms.json "terms"); {} when unknown.
## Resolves localized [code]title[/code], [code]fact[/code], [code]summary[/code], and [code]body[/code]
## via Tier-2 [code]ui_terms[/code] overlay when [param loc_ref] (or default [Loc]) is active.
static func term_content(terms: Dictionary, key: String, loc_ref: Loc = null) -> Dictionary:
	var t: Dictionary = terms.get(key, {})
	if t.is_empty():
		return {}
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	var title_s: String = str(t.get("title", key))
	var fact_s: String = str(t.get("fact", ""))
	var summary_s: String = str(t.get("summary", ""))
	var body_s: String = str(t.get("body", ""))
	if l != null:
		var rt: String = l.resolve_data("ui_terms", key, "title", t, "en")
		if not rt.is_empty() and not rt.begins_with("[MISSING:"):
			title_s = rt
		var rs: String = l.resolve_data("ui_terms", key, "summary", t, "en")
		if not rs.is_empty() and not rs.begins_with("[MISSING:"):
			summary_s = rs
		var rb: String = l.resolve_data("ui_terms", key, "body", t, "en")
		if not rb.is_empty() and not rb.begins_with("[MISSING:"):
			body_s = rb
		if not fact_s.is_empty():
			var rf: String = l.resolve_data("ui_terms", key, "fact", t, "en")
			if not rf.is_empty() and not rf.begins_with("[MISSING:"):
				fact_s = rf
	return {"id": key, "title": title_s, "fact": fact_s, "summary": summary_s,
		"body": parse_body(body_s), "wiki": key}


## Builds tooltip content for a Combat Effect keyed strictly by its immutable canonical English key
## via the Tier-2 [code]combat_effects[/code] overlay (never mutating internal combat keys).
static func effect_content(effect_key: String, base_rec: Dictionary = {}, loc_ref: Loc = null) -> Dictionary:
	if effect_key.is_empty():
		return {}
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	var title_s: String = effect_key
	var summary_s: String = str(base_rec.get("rule", base_rec.get("summary", "")))
	if l != null:
		var rt: String = l.resolve_data("combat_effects", effect_key, "name", base_rec, "en")
		if not rt.is_empty() and not rt.begins_with("[MISSING:"):
			title_s = rt
		var rs: String = l.resolve_data("combat_effects", effect_key, "summary", base_rec, "en")
		if not rs.is_empty() and not rs.begins_with("[MISSING:"):
			summary_s = rs
	return {"id": effect_key, "title": title_s, "summary": summary_s}


## Builds tooltip content for a trait record via the Tier-2 [code]traits[/code] overlay.
static func trait_content(trait_id: String, base_rec: Dictionary = {}, loc_ref: Loc = null) -> Dictionary:
	if trait_id.is_empty():
		return {}
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	var title_s: String = str(base_rec.get("name", trait_id))
	var summary_s: String = str(base_rec.get("summary", base_rec.get("meaning", "")))
	if l != null:
		var rt: String = l.resolve_data("traits", trait_id, "name", base_rec, "en")
		if not rt.is_empty() and not rt.begins_with("[MISSING:"):
			title_s = rt
		var rs: String = l.resolve_data("traits", trait_id, "summary", base_rec, "en")
		if not rs.is_empty() and not rs.begins_with("[MISSING:"):
			summary_s = rs
	return {"id": trait_id, "title": title_s, "summary": summary_s}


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
	_live_region.custom_minimum_size = Vector2(1.0, 1.0)
	_live_region.size = Vector2(1.0, 1.0)
	_live_region.position = Vector2(-10000.0, -10000.0)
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
			var hit: Dictionary = _hit(mb.position)   # the click's own position (layout coordinates at the root)
			var clickable: bool = _root_source is BaseButton
			if chain.click(mb.button_index, hit, clickable):
				get_viewport().set_input_as_handled()
			_sync()
	elif event.is_action_pressed(ACTION, false, true) and not busy.call():
		_invalidate_hover_cache()
		var owner_ctl: Control = get_viewport().gui_get_focus_owner()
		var is_f2: bool = event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_F2
		if not is_f2 and InputGuards.is_text_input_active(get_viewport()):
			return
		if owner_ctl is LinkButton and owns(owner_ctl):
			_press_word(owner_ctl, true)
			get_viewport().set_input_as_handled()
			return
		var src: Control = _source_of(owner_ctl)
		if src != null:
			var content: Dictionary = _content_of(src, Vector2.INF)
			if not content.is_empty():
				chain.open_keyboard(_source_id(src, content), content)
				_root_source = src
				_sync()
				_return_focus = [owner_ctl]
				_focus_into(0)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if chain.is_open() and (_root_source == null or not is_instance_valid(_root_source) or not _root_source.is_visible_in_tree()):
		chain.close_all()
	var mouse_pos: Vector2 = get_global_mouse_position()
	var hovered_ctrl: Control = get_viewport().gui_get_hovered_control() if is_inside_tree() else null
	var busy_now: bool = bool(busy.call())
	var hit: Dictionary
	if mouse_pos == _last_mouse_pos and hovered_ctrl == _last_hovered_ctrl and chain.version == _last_hit_chain_ver and busy_now == _last_hit_busy:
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
		_root_source = hit.control   # a pointer-opened (or replacing) root
		_return_focus = [null]
		_last_place_chain_ver = -1
	_sync()
	_place_all_if_dirty()


## What the pointer is over: the topmost open level and the word in it, or else a source and its content.
func _hit(p: Vector2) -> Dictionary:
	_hit_evals += 1
	for i in range(_views.size() - 1, -1, -1):
		var v: Control = _views[i]
		if v.get_global_rect().has_point(p):
			var word: String = ""
			for w in words(i):
				if (w as Control).get_global_rect().has_point(p):
					word = str(w.get_meta(WORD_META, ""))
			return {"level": i, "word": word}
	if busy.call():
		return {"level": -1}   # never read game state while the session's job runs
	var hovered: Control = get_viewport().gui_get_hovered_control()
	var src: Control = _source_of(hovered)
	if src == null or not src.is_visible_in_tree():
		return {"level": -1}   # Godot updates its hover only on mouse motion: a hidden control can still read as hovered
	var content: Dictionary = _content_of(src, src.get_global_transform().affine_inverse() * p)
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


func _content_of(src: Control, local: Vector2) -> Dictionary:
	var tip: Variant = src.get_meta(META)
	if tip is Callable:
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
	for i in range(keep, n):
		var built: Control = _build_view(i)
		_views.append(built)
		_view_keys.append(_identity(i))
		_view_links.append(Array(built.get_meta(&"_cached_links", [])))
	if not chain.is_open():
		_root_source = null
	_return_focus.resize(n)
	if focus_lost:
		if focus_back == null or not is_instance_valid(focus_back) or not focus_back.is_inside_tree() or not focus_back.is_visible_in_tree():
			focus_back = fallback_focus.call()
		if focus_back != null and is_instance_valid(focus_back) and focus_back.is_inside_tree() and focus_back.is_visible_in_tree():
			focus_back.grab_focus()
	for i in n:
		var mark: Control = _views[i].get_meta(&"lock_mark") as Control
		if mark != null:
			mark.visible = bool(chain.levels[i].locked)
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
	_place_all()


func _in_views_from(c: Control, from: int) -> bool:
	for i in range(from, _views.size()):
		if _views[i] == c or (_views[i] as Node).is_ancestor_of(c):
			return true
	return false


func _identity(i: int) -> String:
	return "%s|%s" % [str(chain.levels[i].source), str(chain.levels[i].key)]


func _build_view(i: int) -> Control:
	var c: Dictionary = chain.levels[i].content
	var item_card: Dictionary = c.get("item_card", {}) if c.get("item_card") is Dictionary else {}
	if not item_card.is_empty():
		return _build_item_card_view(c, item_card)
	var fighter_card: Dictionary = c.get("fighter_card", {}) if c.get("fighter_card") is Dictionary else {}
	if not fighter_card.is_empty():
		return _build_fighter_card_view(c, fighter_card)
	var content_w: float = maxf(120.0, _width - 24.0)
	var inner_w: float = maxf(120.0, _width - 36.0)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"   # the parchment card (art bible 7.10); plain when no theme is set
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.focus_mode = Control.FOCUS_ALL
	panel.custom_minimum_size = Vector2(_width, 0)
	panel.size.x = _width
	panel.accessibility_name = str(c.get("title", ""))
	panel.accessibility_description = str(c.get("summary", ""))
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 5)
	box.size.x = content_w
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 8)
	head.size.x = content_w
	box.add_child(head)
	var title := Label.new()
	title.name = "TooltipTitle"
	title.text = str(c.get("title", ""))
	title.theme_type_variation = &"RowLabel"
	title.add_theme_font_size_override(&"font_size", 16)
	title.add_theme_color_override(&"font_color", Illustrated.INK)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size.x = content_w
	head.add_child(title)
	var lock_pill: PanelContainer = _make_lock_pill()
	head.add_child(lock_pill)
	panel.set_meta(&"lock_mark", lock_pill)
	var fact_text: String = str(c.get("fact", ""))
	var summary_text: String = str(c.get("summary", ""))
	var body: Array = Array(c.get("body", []))
	var lines: Array = Array(c.get("lines", []))
	var bd_raw: Variant = c.get("breakdown", null)
	if bd_raw is Dictionary and not (bd_raw as Dictionary).is_empty():
		var bd_tip: Dictionary = GameWindow.structured_breakdown_tip(str(c.get("title", "")), bd_raw, summary_text, _loc())
		var bd_lines: Array = Array(bd_tip.get("lines", []))
		if not bd_lines.is_empty():
			lines = bd_lines
		if fact_text == "" and str(bd_tip.get("fact", "")) != "":
			fact_text = str(bd_tip.get("fact", ""))
	if fact_text != "":
		var fact_lbl := Label.new()
		fact_lbl.name = "TooltipFact"
		fact_lbl.text = fact_text
		fact_lbl.theme_type_variation = &"RowLabel"
		fact_lbl.add_theme_font_size_override(&"font_size", 14)
		fact_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)   # warm dark sepia on parchment (>= 6.2:1)
		fact_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fact_lbl.custom_minimum_size = Vector2(content_w, 0)
		fact_lbl.size.x = content_w
		box.add_child(fact_lbl)
	var wiki_key: String = str(c.get("wiki", ""))
	var has_scroll_body: bool = summary_text != "" or not body.is_empty() or not lines.is_empty()
	var has_body_content: bool = has_scroll_body or wiki_key != ""
	if has_body_content:
		var divider := ColorRect.new()
		divider.name = "HeaderDivider"
		divider.color = Illustrated.BRASS_DIM   # #8A6D3B crisp 1px antique-brass hairline
		divider.custom_minimum_size = Vector2(0, 1)
		divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(divider)
	var focusables: Array = []
	var link_buttons: Array = []
	if has_scroll_body:
		var body_scroll := ScrollContainer.new()
		body_scroll.name = "BodyScroll"
		body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		body_scroll.follow_focus = true
		body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_scroll.custom_minimum_size = Vector2(content_w, 0)
		body_scroll.size.x = content_w
		body_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
		box.add_child(body_scroll)
		var body_box := VBoxContainer.new()
		body_box.name = "BodyContent"
		body_box.add_theme_constant_override(&"separation", 5)
		body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_box.size.x = inner_w
		body_scroll.add_child(body_box)
		panel.set_meta(&"body_scroll", body_scroll)
		panel.set_meta(&"body_box", body_box)
		if summary_text != "":
			var summary_lbl := Label.new()
			summary_lbl.name = "TooltipSummary"
			summary_lbl.text = summary_text
			summary_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
			summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			summary_lbl.custom_minimum_size = Vector2(inner_w, 0)
			summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			summary_lbl.size.x = inner_w
			body_box.add_child(summary_lbl)
		if not body.is_empty():
			var flow := HFlowContainer.new()
			flow.custom_minimum_size = Vector2(inner_w, 0)
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			flow.size.x = inner_w
			# No gap of its own: the spaces of the text are kept in the word labels, so punctuation hugs a highlighted word.
			flow.add_theme_constant_override(&"h_separation", 0)
			body_box.add_child(flow)
			var wiki_level: bool = chain.is_wiki_level(i)
			for seg in body:
				if seg is Dictionary:
					var w := LinkButton.new()
					w.text = str(seg.get("text", "")) + (" ↗" if wiki_level else "")
					LinkStyle.apply(w, str(seg.get("kind", LinkStyle.kind_of_key(str(seg.get("key", ""))))), str(seg.get("variant", "")), "paper")
					w.focus_mode = Control.FOCUS_ALL
					w.set_meta(WORD_META, str(seg.get("key", "")))
					w.accessibility_description = _t("ui.tooltip.opens_in_the_wiki") if wiki_level else _t("ui.tooltip.has_details_q")
					w.pressed.connect(_press_word.bind(w, false))
					flow.add_child(w)
					focusables.append(w)
					link_buttons.append(w)
				else:
					for word in _words_with_spaces(str(seg)):
						var l := Label.new()
						l.text = word
						l.add_theme_color_override(&"font_color", Illustrated.INK)
						flow.add_child(l)
		if not lines.is_empty():
			if summary_text != "" or not body.is_empty():
				var sub_div := ColorRect.new()
				sub_div.name = "LinesDivider"
				sub_div.color = Color(Illustrated.BRASS_DIM, 0.55)
				sub_div.custom_minimum_size = Vector2(0, 1)
				sub_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sub_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
				body_box.add_child(sub_div)
			for line in lines:
				var l := Label.new()
				l.text = str(line)
				l.add_theme_font_size_override(&"font_size", 14)
				l.add_theme_color_override(&"font_color", Illustrated.INK)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size = Vector2(inner_w, 0)
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.size.x = inner_w
				body_box.add_child(l)
	if wiki_key != "":
		var wiki := Button.new()
		wiki.name = "WikiButton"
		wiki.text = _t("ui.tooltip.open_in_wiki")
		wiki.size_flags_horizontal = Control.SIZE_SHRINK_CENTER   # a wood plaque on the card (art bible 7.12)
		wiki.pressed.connect(func(): wiki_requested.emit(wiki_key))
		box.add_child(wiki)
		focusables.append(wiki)
	var footer_hint: String = str(c.get("footer_hint", ""))
	if footer_hint != "":
		var hint_row := HBoxContainer.new()
		hint_row.name = "TooltipFooterHint"
		hint_row.add_theme_constant_override(&"separation", 4)
		var hint_lbl := Label.new()
		hint_lbl.text = footer_hint
		hint_lbl.add_theme_font_size_override(&"font_size", 14)
		hint_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint_row.add_child(hint_lbl)
		box.add_child(hint_row)
	# Tab and Shift+Tab move between the highlighted words and wrap around inside the tooltip.
	panel.set_meta(&"_cached_links", link_buttons)
	if not focusables.is_empty():
		add_child(panel)
		var first: Control = focusables[0]
		var last: Control = focusables[-1]
		last.focus_next = last.get_path_to(first)
		first.focus_previous = first.get_path_to(last)
		panel.focus_next = panel.get_path_to(first)
		return panel
	add_child(panel)
	return panel


func _make_lock_pill() -> PanelContainer:
	var lock_pill := PanelContainer.new()
	lock_pill.name = "LockBadge"
	lock_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lock_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock_sb := StyleBoxFlat.new()
	lock_sb.bg_color = Color("#2A1A12")
	lock_sb.border_color = Illustrated.BRASS
	lock_sb.set_border_width_all(1)
	lock_sb.set_corner_radius_all(3)
	lock_sb.content_margin_left = 6.0
	lock_sb.content_margin_right = 6.0
	lock_sb.content_margin_top = 1.0
	lock_sb.content_margin_bottom = 1.0
	lock_pill.add_theme_stylebox_override(&"panel", lock_sb)
	var mark := Label.new()
	mark.name = "LockLabel"
	mark.text = _t("ui.common.locked")
	mark.add_theme_font_size_override(&"font_size", 14)
	mark.add_theme_color_override(&"font_color", Illustrated.BONE)
	lock_pill.add_child(mark)
	lock_pill.visible = false
	return lock_pill


func _build_item_card_view(c: Dictionary, item_card: Dictionary) -> Control:
	var card_w: float = maxf(_width, 416.0)
	var content_w: float = maxf(120.0, card_w - 24.0)
	var inner_w: float = maxf(120.0, card_w - 36.0)
	var hdr: Dictionary = item_card.get("header", {}) if item_card.get("header") is Dictionary else {}
	var icon_path: String = str(c.get("icon", hdr.get("icon", "")))
	var icon_tex: Texture2D = Illustrated.tex(icon_path) if icon_path != "" else null
	var show_placeholder: bool = hdr.has("icon") or c.has("icon")
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.focus_mode = Control.FOCUS_ALL
	panel.custom_minimum_size = Vector2(card_w, 0)
	panel.size.x = card_w
	panel.accessibility_name = str(hdr.get("name", c.get("title", "")))
	panel.accessibility_description = str(hdr.get("subtitle", c.get("summary", "")))
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	box.size.x = content_w
	panel.add_child(box)
	var lock_pill: PanelContainer = _make_lock_pill()
	panel.set_meta(&"lock_mark", lock_pill)
	box.add_child(ItemCardView.build_header(item_card, content_w, false, icon_tex, lock_pill, show_placeholder))
	var body_scroll := ScrollContainer.new()
	body_scroll.name = "BodyScroll"
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.follow_focus = true
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.custom_minimum_size = Vector2(content_w, 0)
	body_scroll.size.x = content_w
	body_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(body_scroll)
	var body_box := VBoxContainer.new()
	body_box.name = "BodyContent"
	body_box.add_theme_constant_override(&"separation", 5)
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.custom_minimum_size = Vector2(inner_w, 0)
	body_box.size.x = inner_w
	body_scroll.add_child(body_box)
	panel.set_meta(&"body_scroll", body_scroll)
	panel.set_meta(&"body_box", body_box)
	ItemCardView.populate_body(body_box, item_card, inner_w, false)
	var footer: Control = ItemCardView.build_footer(item_card, content_w, false)
	if footer != null:
		box.add_child(footer)
	add_child(panel)
	return panel


func _build_fighter_card_view(c: Dictionary, fighter_card: Dictionary) -> Control:
	var card_w: float = maxf(_width, FighterCardView.MIN_WIDTH)
	var content_w: float = maxf(120.0, card_w - 24.0)
	var portrait_tex: Texture2D = null
	var pval: Variant = fighter_card.get("portrait", null)
	if pval is Texture2D:
		portrait_tex = pval as Texture2D
	elif pval is Dictionary and not (pval as Dictionary).is_empty():
		portrait_tex = PortraitPicker.texture_for(pval as Dictionary)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.focus_mode = Control.FOCUS_ALL
	panel.custom_minimum_size = Vector2(card_w, 0)
	panel.size.x = card_w
	panel.accessibility_name = str(fighter_card.get("name", c.get("title", "")))
	panel.accessibility_description = str(c.get("fact", fighter_card.get("realm", "")))
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	box.size.x = content_w
	panel.add_child(box)
	var lock_pill: PanelContainer = _make_lock_pill()
	panel.set_meta(&"lock_mark", lock_pill)
	box.add_child(FighterCardView.build_header(fighter_card, content_w, portrait_tex, lock_pill, _loc()))
	var body_scroll := ScrollContainer.new()
	body_scroll.name = "BodyScroll"
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.follow_focus = true
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.custom_minimum_size = Vector2(content_w, 0)
	body_scroll.size.x = content_w
	body_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(body_scroll)
	var body_box := VBoxContainer.new()
	body_box.name = "BodyContent"
	body_box.add_theme_constant_override(&"separation", 6)
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.custom_minimum_size = Vector2(content_w, 0)
	body_box.size.x = content_w
	body_scroll.add_child(body_box)
	panel.set_meta(&"body_scroll", body_scroll)
	panel.set_meta(&"body_box", body_box)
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
## "Open in wiki" visible on screen at 720p); compact tooltips that already fit stay unscrollable with exact height.
func _fit_view_height(panel: Control, max_total_h: float) -> void:
	if not panel.has_meta(&"body_scroll") or not panel.has_meta(&"body_box"):
		return
	var scroll: ScrollContainer = panel.get_meta(&"body_scroll") as ScrollContainer
	var body_box: Control = panel.get_meta(&"body_box") as Control
	if scroll == null or body_box == null:
		return
	if max_total_h <= 0.0:
		if scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED or not is_equal_approx(scroll.custom_minimum_size.y, 0.0):
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.custom_minimum_size.y = 0.0
			scroll.update_minimum_size()
			panel.update_minimum_size()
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
	var max_body_h: float = maxf(48.0, max_total_h - chrome_h)
	var target_mode: ScrollContainer.ScrollMode = ScrollContainer.SCROLL_MODE_AUTO if content_h > max_body_h + 0.5 else ScrollContainer.SCROLL_MODE_DISABLED
	var target_min_y: float = max_body_h if target_mode == ScrollContainer.SCROLL_MODE_AUTO else 0.0
	if scroll.vertical_scroll_mode != target_mode or not is_equal_approx(scroll.custom_minimum_size.y, target_min_y):
		scroll.vertical_scroll_mode = target_mode
		scroll.custom_minimum_size.y = target_min_y
		scroll.update_minimum_size()
		panel.update_minimum_size()


func _place_all_if_dirty() -> void:
	if _views.is_empty():
		_last_place_chain_ver = chain.version
		return
	var vp_sz: Vector2 = size
	if (vp_sz.x <= 0.0 or vp_sz.y <= 0.0) and is_inside_tree():
		vp_sz = get_viewport_rect().size
	var anchor_rect: Rect2 = _root_source.get_global_rect() if (_root_source != null and is_instance_valid(_root_source)) else Rect2()
	if chain.version == _last_place_chain_ver and vp_sz == _last_place_vp_size and anchor_rect == _last_place_anchor_rect:
		return
	_place_all()


## Places every level beside what it describes, inside the edge margin and below the Z1 top bar, never over it:
## the root beside its source, each child beside its parent (right first, then left, cascading on narrow viewports).
func _place_all() -> void:
	_place_evals += 1
	var top_y: float = maxf(_margin, TOP_BAR_SAFE_Y)
	var vp_sz: Vector2 = size
	if (vp_sz.x <= 0.0 or vp_sz.y <= 0.0) and is_inside_tree():
		vp_sz = get_viewport_rect().size
	_last_place_chain_ver = chain.version
	_last_place_vp_size = vp_sz
	_last_place_anchor_rect = _root_source.get_global_rect() if (_root_source != null and is_instance_valid(_root_source)) else Rect2()
	var area := Rect2(Vector2(_margin, top_y), Vector2(maxf(0.0, vp_sz.x - _margin * 2.0), maxf(0.0, vp_sz.y - top_y - _margin)))
	var placed: Array = []
	for i in _views.size():
		var v: Control = _views[i]
		_fit_view_height(v, area.size.y)
		v.size = v.get_combined_minimum_size()
		var anchor: Rect2
		if i == 0:
			anchor = _root_source.get_global_rect() if _root_source != null and is_instance_valid(_root_source) else Rect2(get_global_mouse_position(), Vector2.ONE)
		else:
			anchor = placed[i - 1]
			var src_word: String = str(chain.levels[i].source)
			for w in words(i - 1):
				if str(w.get_meta(WORD_META, "")) == src_word:
					anchor = Rect2(Vector2(anchor.position.x, (w as Control).get_global_rect().position.y), Vector2(anchor.size.x, (w as Control).size.y))
		v.global_position = _beside(anchor, v.size, area, i == 0, placed)
		placed.append(Rect2(v.global_position, v.size))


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
