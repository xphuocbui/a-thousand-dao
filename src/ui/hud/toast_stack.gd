class_name ToastStack
extends VBoxContainer
## Bottom-centre HUD Toast stack anchored above Z4 (design/ux/hud.md:263, 731, 747;
## design/gdd/achievements.md Rule 10, AC-AC-20; design/ux/codex-achievements-book.md).
##
## Features:
## - Stacks at most [constant MAX_TOASTS] (3) visible toasts, newest on top; a 4th evicts the oldest.
## - Auto-dismisses after [constant TOAST_SECONDS] (3.0 s) via deterministic [method tick] (called
##   from `_process` and directly in unit tests without wall-clock sleeps).
## - Honors Reduced Motion (`DisplayServer.accessibility_should_reduce_animation() == 1` or player
##   setting) with instant appear/cut instead of alpha fade ramps.
## - Announces new toasts via `AccessibilityServer.LIVE_POLITE` (Godot 4.7.1 AccessKit enum).
## - Supports [method set_deferred_mode] to hold structured `{key, params, badge}` records in FIFO
##   order while FightScreen, TribulationScreen, or GameMenu is active, flushing on close.
## - Uses dark-tile badge icon (`assets/icons/ui/achievement_earned.png` or `PlaceholderArt` stripes)
##   with strictly zero literal `★` glyphs or built-in Godot tooltips (`ADR-0005`).

const MAX_TOASTS: int = 3
const TOAST_SECONDS: float = 3.0
const FADE_IN_SECONDS: float = 0.18
const FADE_OUT_SECONDS: float = 0.25
const EARNED_ICON_PATH: String = "res://assets/icons/ui/achievement_earned.png"
const DEFAULT_WIDTH: float = 400.0
const COMPACT_WIDTH: float = 340.0

## Semantic M3-ready string table (swapped mechanically to Loc.t() in m3-localization).
const UI_STRINGS := {
	"toast.achievement.eyebrow": "Achievement Earned (Thành Tựu)",
	"toast.achievement.unlocked": "{name}",
	"toast.generic.eyebrow": "Notice",
	"toast.generic": "{text}",
}

## Maximum simultaneously visible toasts (hud.md:731).
var max_visible: int = MAX_TOASTS
## Lifetime of each toast in seconds before auto-dismissal (hud.md:731).
var toast_seconds: float = TOAST_SECONDS
## Player reduced-motion setting override (combined with OS accessibility_should_reduce_animation() == 1).
var reduced_motion_override: bool = false
## Compact width mode (< 1600x900 layout).
var compact: bool = false
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _active: Array[Dictionary] = []   # [{record, node, elapsed, duration}], index 0 = newest on top
var _deferred_queue: Array[Dictionary] = []   # FIFO queue held during fight/tribulation/menu
var _deferred_mode: bool = false
var _seq: int = 0


func _init() -> void:
	name = "ToastStack"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override(&"separation", 6)
	visible = false


func _process(delta: float) -> void:
	if not _active.is_empty():
		tick(delta)


## Returns true when OS reduced-animation preference (`== 1`, never truthiness) or player setting is active.
func is_reduced_motion() -> bool:
	return reduced_motion_override or InputGuards.should_reduce_animation()


## Re-renders all currently visible toast cards in place from their stored structured `{key, params, badge}`
## records on [signal Loc.locale_changed] without dropping deferred toasts or resetting timers.
func refresh_locale() -> void:
	if _active.is_empty():
		return
	var reduce_anim: bool = is_reduced_motion()
	for i in _active.size():
		var item: Dictionary = _active[i]
		var rec: Dictionary = Dictionary(item.get("record", {}))
		var old_node: PanelContainer = item.get("node") as PanelContainer
		_seq += 1
		var new_card: PanelContainer = _build_card(rec, _seq)
		new_card.modulate.a = _alpha_for(float(item.get("elapsed", 0.0)), maxf(0.01, float(item.get("duration", toast_seconds))), reduce_anim)
		add_child(new_card)
		move_child(new_card, i)
		_free_card(old_node)
		item["node"] = new_card
		_active[i] = item
	visible = not _active.is_empty()


## Pushes a structured toast [param record] (`{key, params, badge}` or `{text}`).
## Queues in FIFO order when [method is_deferred_mode] is true; otherwise renders immediately.
func push_toast(record: Dictionary) -> void:
	var normalized: Dictionary = _normalize_record(record)
	if _deferred_mode:
		_deferred_queue.append(normalized)
		return
	_show_record(normalized)


## Convenience wrapper building the canonical structured `{key, params, badge}` achievement toast record.
func push_achievement(badge: Dictionary) -> void:
	var bid: String = str(badge.get("id", ""))
	var bname: String = str(badge.get("name", bid))
	var bdesc: String = str(badge.get("desc", ""))
	push_toast({
		"key": "toast.achievement.unlocked",
		"params": {
			"id": bid,
			"name": bname,
			"desc": bdesc,
			"name_domain": "meta_achievements",
		},
		"badge": badge.duplicate(true),
	})


## Enables or disables deferred mode (fight / tribulation / game menu per hud.md:747).
## Clearing deferred mode flushes all queued toasts in FIFO order.
func set_deferred_mode(paused: bool) -> void:
	if _deferred_mode == paused:
		return
	_deferred_mode = paused
	if not _deferred_mode and not _deferred_queue.is_empty():
		var pending: Array[Dictionary] = _deferred_queue.duplicate(true)
		_deferred_queue.clear()
		for rec in pending:
			_show_record(rec)


## True while incoming toasts are held in the deferred FIFO queue.
func is_deferred_mode() -> bool:
	return _deferred_mode


## Number of toasts currently held in the deferred queue.
func deferred_count() -> int:
	return _deferred_queue.size()


## Number of toasts currently visible on screen (0..max_visible).
func visible_count() -> int:
	return _active.size()


## Deep-copied structured records of currently visible toasts in top-to-bottom order (newest first).
func visible_records() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _active:
		out.append(Dictionary(item.get("record", {})).duplicate(true))
	return out


## Deep-copied structured records currently waiting in the deferred queue (FIFO order).
func deferred_records() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rec in _deferred_queue:
		out.append(rec.duplicate(true))
	return out


## Advances all active toast timers deterministically by [param dt] seconds, updating fade alpha
## and removing expired toasts cleanly with zero orphan leaks.
func tick(dt: float) -> void:
	var step: float = maxf(0.0, dt)
	var reduce_anim: bool = is_reduced_motion()
	var kept: Array[Dictionary] = []
	for item in _active:
		var elapsed: float = float(item.get("elapsed", 0.0)) + step
		var duration: float = maxf(0.01, float(item.get("duration", toast_seconds)))
		var node: PanelContainer = item.get("node") as PanelContainer
		if elapsed >= duration:
			_free_card(node)
			continue
		item["elapsed"] = elapsed
		if node != null and is_instance_valid(node):
			node.modulate.a = _alpha_for(elapsed, duration, reduce_anim)
		kept.append(item)
	_active = kept
	visible = not _active.is_empty()


## Removes and frees all visible and deferred toasts immediately.
func clear_all() -> void:
	for item in _active:
		_free_card(item.get("node") as PanelContainer)
	_active.clear()
	_deferred_queue.clear()
	visible = false


## Preferred width of toast cards for the current compact/desktop layout.
func card_width() -> float:
	return COMPACT_WIDTH if compact else DEFAULT_WIDTH


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


static var _token_re: RegEx = null


func _ui_text(key: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		return l.t(key, params)
	if not UI_STRINGS.has(key):
		return "[MISSING:%s]" % key
	var tpl: String = str(UI_STRINGS[key])
	if params.is_empty() or not tpl.contains("{"):
		return tpl
	if _token_re == null:
		_token_re = RegEx.new()
		_token_re.compile("\\{([A-Za-z0-9_]+)\\}")
	var matches: Array[RegExMatch] = _token_re.search_all(tpl)
	if matches.is_empty():
		return tpl
	var parts := PackedStringArray()
	var cursor: int = 0
	for m in matches:
		var start_idx: int = m.get_start()
		var end_idx: int = m.get_end()
		if start_idx > cursor:
			parts.append(tpl.substr(cursor, start_idx - cursor))
		var tok_name: String = m.get_string(1)
		parts.append(str(params[tok_name]) if params.has(tok_name) else m.get_string(0))
		cursor = end_idx
	if cursor < tpl.length():
		parts.append(tpl.substr(cursor))
	return "".join(parts)


static func _normalize_record(record: Dictionary) -> Dictionary:
	var key: String = str(record.get("key", ""))
	var badge: Dictionary = Dictionary(record.get("badge", {})).duplicate(true)
	var params: Dictionary = Dictionary(record.get("params", {})).duplicate(true)
	if key == "":
		if not badge.is_empty():
			key = "toast.achievement.unlocked"
		else:
			key = "toast.generic"
	if key == "toast.achievement.unlocked":
		if not params.has("id") and badge.has("id"):
			params["id"] = str(badge.get("id", ""))
		if not params.has("name"):
			params["name"] = str(badge.get("name", params.get("id", "")))
		if not params.has("desc") and badge.has("desc"):
			params["desc"] = str(badge.get("desc", ""))
	elif not params.has("text"):
		params["text"] = str(record.get("text", ""))
	return {
		"key": key,
		"params": params,
		"badge": badge,
	}


func _show_record(rec: Dictionary) -> void:
	_seq += 1
	var card: PanelContainer = _build_card(rec, _seq)
	add_child(card)
	move_child(card, 0)   # newest always on top (hud.md:731)
	var reduce_anim: bool = is_reduced_motion()
	card.modulate.a = 1.0 if reduce_anim else 0.0
	_active.insert(0, {
		"record": rec.duplicate(true),
		"node": card,
		"elapsed": 0.0,
		"duration": maxf(0.1, toast_seconds),
	})
	var cap: int = maxi(1, max_visible)
	while _active.size() > cap:
		var evicted: Dictionary = _active.pop_back()
		_free_card(evicted.get("node") as PanelContainer)
	visible = not _active.is_empty()


func _build_card(rec: Dictionary, seq: int) -> PanelContainer:
	var key: String = str(rec.get("key", "toast.generic"))
	var params: Dictionary = Dictionary(rec.get("params", {}))
	var badge: Dictionary = Dictionary(rec.get("badge", {}))
	var is_ach: bool = key == "toast.achievement.unlocked" or not badge.is_empty()
	var bid: String = str(params.get("id", badge.get("id", "")))

	var card := PanelContainer.new()
	card.name = ("ToastCard_%s_%d" % [bid, seq]) if bid != "" else ("ToastCard_%d" % seq)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.custom_minimum_size = Vector2(card_width(), 0)
	card.set_meta(&"toast_key", key)
	if bid != "":
		card.set_meta(&"achievement_id", bid)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#22150E", 0.96)
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	sb.shadow_color = Color(0.05, 0.03, 0.02, 0.55)
	sb.shadow_size = 6
	card.add_theme_stylebox_override(&"panel", sb)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	card.add_child(row)

	if is_ach:
		row.add_child(_make_badge_icon(24.0))

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 2)
	row.add_child(col)

	var eyebrow := Label.new()
	eyebrow.name = "ToastEyebrow"
	eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eyebrow.text = _ui_text("toast.achievement.eyebrow") if is_ach else _ui_text("toast.generic.eyebrow")
	eyebrow.add_theme_font_size_override(&"font_size", 12)
	eyebrow.add_theme_color_override(&"font_color", Color("#E8C268"))
	col.add_child(eyebrow)

	var resolved_params: Dictionary = params.duplicate(true)
	var desc_text: String = str(resolved_params.get("desc", badge.get("desc", ""))).strip_edges()
	var desc_id: String = str(resolved_params.get("name_id", resolved_params.get("id", badge.get("id", "")))).strip_edges()
	var desc_dom: String = str(resolved_params.get("name_domain", "meta_achievements" if is_ach else "")).strip_edges()
	if desc_id != "" and desc_dom != "" and _loc() != null:
		var resolved_name: String = _loc().resolve_data(desc_dom, desc_id, "name", {"name": str(resolved_params.get("name", badge.get("name", "")))}, "en")
		if not resolved_name.is_empty() and not resolved_name.begins_with("[MISSING:"):
			resolved_params["name"] = resolved_name
		var resolved_desc: String = _loc().resolve_data(desc_dom, desc_id, "desc", {"desc": desc_text}, "en")
		if not resolved_desc.is_empty() and not resolved_desc.begins_with("[MISSING:"):
			desc_text = resolved_desc
			resolved_params["desc"] = resolved_desc
	var msg_text: String = _ui_text(key, resolved_params)
	var title_l := Label.new()
	title_l.name = "ToastMessage"
	title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_l.text = msg_text
	title_l.add_theme_font_size_override(&"font_size", 16)
	title_l.add_theme_color_override(&"font_color", Color("#F4EAD0"))
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.accessibility_live = AccessibilityServer.LIVE_POLITE
	col.add_child(title_l)

	if desc_text != "":
		var desc_l := Label.new()
		desc_l.name = "ToastDesc"
		desc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_l.text = desc_text
		desc_l.add_theme_font_size_override(&"font_size", 13)
		desc_l.add_theme_color_override(&"font_color", Color("#D8C6A0"))
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.max_lines_visible = 2
		desc_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(desc_l)

	card.accessibility_name = "%s: %s%s" % [eyebrow.text, msg_text, (" — " + desc_text) if desc_text != "" else ""]
	return card


static func _make_badge_icon(size_px: float) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "ToastBadgeIcon"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.custom_minimum_size = Vector2(size_px + 4.0, size_px + 4.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = RosewoodTheme.ELEMENT_CHIP_BG   # #0B0D10 canonical dark tile backing
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(2.0)
	frame.add_theme_stylebox_override(&"panel", sb)

	var tr_rect := TextureRect.new()
	tr_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_rect.custom_minimum_size = Vector2(size_px, size_px)
	tr_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tex: Texture2D = Illustrated.tex(EARNED_ICON_PATH)
	if tex != null:
		tr_rect.name = "BadgeTexture"
		tr_rect.texture = tex
		tr_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:
		tr_rect.name = "BadgePlaceholder"
		tr_rect.texture = PlaceholderArt.texture()
		tr_rect.stretch_mode = TextureRect.STRETCH_TILE
		frame.set_meta(&"placeholder", true)
	frame.add_child(tr_rect)
	return frame


static func _alpha_for(elapsed: float, duration: float, reduce_anim: bool) -> float:
	if reduce_anim:
		return 1.0
	if elapsed < FADE_IN_SECONDS:
		return clampf(elapsed / FADE_IN_SECONDS, 0.0, 1.0)
	var rem: float = duration - elapsed
	if rem < FADE_OUT_SECONDS:
		return clampf(rem / FADE_OUT_SECONDS, 0.0, 1.0)
	return 1.0


func _free_card(node: PanelContainer) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for item in _active:
			var node: Variant = item.get("node")
			if node is Node and is_instance_valid(node) and (node as Node).get_parent() == null:
				(node as Node).free()
		_active.clear()
		_deferred_queue.clear()
