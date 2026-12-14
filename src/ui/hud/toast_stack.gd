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

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const MAX_TOASTS: int = 3
const TOAST_SECONDS: float = 3.0
const WARNING_TOAST_SECONDS: float = 4.5
const TRICKLE_INTERVAL_SECONDS: float = 0.25
const FADE_IN_SECONDS: float = 0.18
const FADE_OUT_SECONDS: float = 0.25
const EARNED_ICON_PATH: String = "res://assets/icons/ui/achievement_earned.png"
const DEFAULT_WIDTH: float = 400.0
const COMPACT_WIDTH: float = 340.0
const COLOR_ACHIEVEMENT_BORDER := Color("#E8C46A")
const COLOR_GENERIC_BORDER := Color("#D4AE5E")
const COLOR_WARNING_BORDER := Color("#D96B43")
const COLOR_WARNING_EYEBROW := Color("#F29268")
const COLOR_MILESTONE_BORDER := Color("#6CC496")
const COLOR_MILESTONE_EYEBROW := Color("#8CE0B4")

## Semantic M3-ready string table (swapped mechanically to Loc.t() in m3-localization).
const UI_STRINGS := {
	"toast.achievement.eyebrow": "Achievement Earned (Thành Tựu)",
	"toast.achievement.unlocked": "{name}",
	"toast.generic.eyebrow": "Notice",
	"toast.generic": "{text}",
	"toast.warning.eyebrow": "Warning",
	"toast.milestone.eyebrow": "Milestone",
}

## Maximum simultaneously visible toasts (hud.md:731).
var max_visible: int = MAX_TOASTS
## Lifetime of each standard toast in seconds before auto-dismissal (hud.md:731).
var toast_seconds: float = TOAST_SECONDS
## Lifetime of each `"warning"` toast in seconds before auto-dismissal (`4.5s` vs `3.0s`).
var warning_toast_seconds: float = WARNING_TOAST_SECONDS
## Stagger interval in seconds between trickled deferred overflow toasts (`0.25s`).
var trickle_interval_seconds: float = TRICKLE_INTERVAL_SECONDS
## Player reduced-motion setting override (combined with OS accessibility_should_reduce_animation() == 1).
var reduced_motion_override: bool = false
## Compact width mode (< 1600x900 layout).
var compact: bool = false
## Player colourblind palette override (swaps UiSymbols CB icon & delta variants).
var colourblind: bool = false
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _active: Array[Dictionary] = []  # [{record, node, elapsed, duration}], index 0 = newest on top
var _deferred_queue: Array[Dictionary] = []  # FIFO queue held during fight/tribulation/menu or overflow trickle
var _deferred_mode: bool = false
var _trickle_timer: float = 0.0
var _seq: int = 0


func _init() -> void:
	name = "ToastStack"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override(&"separation", 6)
	visible = false


func _process(delta: float) -> void:
	if not _active.is_empty() or (not _deferred_mode and not _deferred_queue.is_empty()):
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
		new_card.modulate.a = _alpha_for(
			float(item.get("elapsed", 0.0)), maxf(0.01, float(item.get("duration", toast_seconds))), reduce_anim
		)
		add_child(new_card)
		move_child(new_card, i)
		_free_card(old_node)
		item["node"] = new_card
		_active[i] = item
	visible = not _active.is_empty()


## Pushes a structured toast [param record] (`{key, params, badge}`, `{text, desc}`, or `{lines}`).
## Suppresses consecutive identical records so duplicate toasts never stack 2-deep.
## Queues in FIFO order when [method is_deferred_mode] is true (or while deferred overflow is trickling);
## otherwise renders immediately.
func push_toast(record: Dictionary) -> void:
	var normalized: Dictionary = _normalize_record(record)
	if _deferred_mode or not _deferred_queue.is_empty():
		if not _deferred_queue.is_empty() and _record_signature(_deferred_queue[-1]) == _record_signature(normalized):
			return
		_deferred_queue.append(normalized)
		return
	_show_record(normalized)


## Pushes a compact 1-to-2 line quiet-season summary toast (first non-empty line as headline,
## second non-empty line as secondary detail) without swallowing secondary turn outcomes.
func push_quiet_season_summary(lines: Array, kind: String = "", icon: String = "") -> void:
	var clean: Array[String] = []
	for raw_ln in lines:
		var s: String = str(raw_ln).strip_edges()
		if s != "":
			clean.append(s)
			if clean.size() >= 2:
				break
	if clean.is_empty():
		return
	var rec: Dictionary = {"lines": clean}
	if kind != "":
		rec["kind"] = kind
	if icon != "":
		rec["icon"] = icon
	push_toast(rec)


## Convenience wrapper building the canonical structured `{key, params, badge}` achievement toast record.
func push_achievement(badge: Dictionary) -> void:
	var bid: String = str(badge.get("id", ""))
	var bname: String = str(badge.get("name", bid))
	var bdesc: String = str(badge.get("desc", ""))
	push_toast(
		{
			"key": "toast.achievement.unlocked",
			"params":
			{
				"id": bid,
				"name": bname,
				"desc": bdesc,
				"name_domain": "meta_achievements",
			},
			"badge": badge.duplicate(true),
		}
	)


## Enables or disables deferred mode (fight / tribulation / game menu per hud.md:747).
## Clearing deferred mode flushes cleanly: if all queued toasts fit within open visible slots they
## appear immediately; if 4+ toasts overflow [member max_visible], they trickle in staggered at
## [member trickle_interval_seconds] (`0.25s`) as slots open so no post-fight toast vanishes in `0.0s`.
func set_deferred_mode(paused: bool) -> void:
	if _deferred_mode == paused:
		return
	_deferred_mode = paused
	if not _deferred_mode and not _deferred_queue.is_empty():
		var cap: int = maxi(1, max_visible)
		var available: int = maxi(0, cap - _active.size())
		if _deferred_queue.size() <= available:
			while not _deferred_queue.is_empty():
				var rec: Dictionary = _deferred_queue.pop_front()
				_show_record(rec)
			_trickle_timer = 0.0
		else:
			_trickle_timer = 0.0
			_drain_trickle(0.0)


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


## Advances all active toast timers deterministically by [param dt] seconds, updating fade alpha,
## removing expired toasts cleanly with zero orphan leaks, and draining any staggered deferred overflow.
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
	_drain_trickle(step)
	visible = not _active.is_empty()


func _drain_trickle(step: float) -> void:
	if _deferred_mode or _deferred_queue.is_empty():
		return
	var cap: int = maxi(1, max_visible)
	var interval: float = maxf(0.01, trickle_interval_seconds)
	var rem: float = maxf(0.0, step)
	if _active.size() >= cap:
		_trickle_timer = maxf(0.0, _trickle_timer - rem)
		return
	while not _deferred_queue.is_empty() and _active.size() < cap:
		if _trickle_timer > 0.0:
			if rem + 0.00001 < _trickle_timer:
				_trickle_timer -= rem
				return
			rem = maxf(0.0, rem - _trickle_timer)
			_trickle_timer = 0.0
		var rec: Dictionary = _deferred_queue.pop_front()
		_show_record(rec)
		_trickle_timer = interval
		if rem <= 0.0:
			return


## Removes and frees all visible and deferred toasts immediately.
func clear_all() -> void:
	for item in _active:
		_free_card(item.get("node") as PanelContainer)
	_active.clear()
	_deferred_queue.clear()
	_trickle_timer = 0.0
	visible = false


## Alias for [method clear_all]; removes and frees all visible and deferred toasts immediately.
func clear_toasts() -> void:
	clear_all()


## Preferred width of toast cards for the current compact/desktop layout.
func card_width() -> float:
	return COMPACT_WIDTH if compact else DEFAULT_WIDTH


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


static var _token_re: RegEx = null


func _ui_text(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		if fallback != "":
			return l.substitute_tokens(fallback, params)
		if UI_STRINGS.has(key):
			return l.substitute_tokens(str(UI_STRINGS[key]), params)
		return l.t(key, params)
	var tpl: String = ""
	if UI_STRINGS.has(key):
		tpl = str(UI_STRINGS[key])
	elif fallback != "":
		tpl = fallback
	else:
		return "[MISSING:%s]" % key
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
	else:
		var lines_raw: Variant = record.get("lines", null)
		if lines_raw is Array and not (lines_raw as Array).is_empty():
			var clean_lines: Array[String] = []
			for raw_ln in lines_raw as Array:
				var s: String = str(raw_ln).strip_edges()
				if s != "":
					clean_lines.append(s)
					if clean_lines.size() >= 2:
						break
			if not clean_lines.is_empty() and not params.has("text"):
				params["text"] = clean_lines[0]
			if clean_lines.size() >= 2 and not params.has("desc"):
				params["desc"] = clean_lines[1]
		if not params.has("text"):
			params["text"] = str(record.get("text", ""))
		if not params.has("desc") and record.has("desc"):
			var d_s: String = str(record.get("desc", "")).strip_edges()
			if d_s != "":
				params["desc"] = d_s
	var out: Dictionary = {
		"key": key,
		"params": params,
		"badge": badge,
	}
	var icon_s: String = str(record.get("icon", "")).strip_edges()
	if icon_s != "":
		out["icon"] = icon_s
	var kind_s: String = str(record.get("kind", "")).strip_edges()
	if kind_s != "":
		out["kind"] = kind_s
	if record.has("duration"):
		out["duration"] = maxf(0.1, float(record.get("duration", TOAST_SECONDS)))
	return out


static func _record_signature(rec: Dictionary) -> String:
	var key: String = str(rec.get("key", ""))
	var params: Dictionary = Dictionary(rec.get("params", {})) if rec.get("params") is Dictionary else {}
	var badge: Dictionary = Dictionary(rec.get("badge", {})) if rec.get("badge") is Dictionary else {}
	var kind_s: String = str(rec.get("kind", params.get("kind", ""))).strip_edges().to_lower()
	if key == "toast.achievement.unlocked" or not badge.is_empty():
		var bid: String = str(params.get("id", badge.get("id", ""))).strip_edges()
		var bname: String = str(params.get("name", badge.get("name", ""))).strip_edges()
		return "ach|%s|%s" % [bid, bname]
	if key == "toast.generic":
		return "txt|%s|%s|%s" % [
			kind_s,
			str(params.get("text", "")).strip_edges(),
			str(params.get("desc", "")).strip_edges(),
		]
	var keys: Array = params.keys()
	keys.sort()
	var parts := PackedStringArray([key, kind_s])
	for k in keys:
		parts.append("%s=%s" % [str(k), str(params[k]).strip_edges()])
	return "|".join(parts)


func _duration_for(rec: Dictionary) -> float:
	if rec.has("duration"):
		return maxf(0.1, float(rec.get("duration", toast_seconds)))
	var params: Dictionary = Dictionary(rec.get("params", {})) if rec.get("params") is Dictionary else {}
	var kind_s: String = str(rec.get("kind", params.get("kind", ""))).strip_edges().to_lower()
	if kind_s == "warning":
		return maxf(toast_seconds, warning_toast_seconds)
	return maxf(0.1, toast_seconds)


func _show_record(rec: Dictionary) -> void:
	var sig: String = _record_signature(rec)
	var dur: float = _duration_for(rec)
	if not _active.is_empty() and _record_signature(Dictionary(_active[0].get("record", {}))) == sig:
		var top_item: Dictionary = _active[0]
		var reduce_anim_dup: bool = is_reduced_motion()
		var prev_elapsed: float = float(top_item.get("elapsed", 0.0))
		if not reduce_anim_dup and prev_elapsed >= FADE_IN_SECONDS:
			top_item["elapsed"] = FADE_IN_SECONDS
			top_item["duration"] = dur + FADE_IN_SECONDS
		else:
			top_item["elapsed"] = 0.0
			top_item["duration"] = dur
		var top_node: PanelContainer = top_item.get("node") as PanelContainer
		if top_node != null and is_instance_valid(top_node):
			top_node.modulate.a = _alpha_for(
				float(top_item["elapsed"]), float(top_item["duration"]), reduce_anim_dup
			)
		_active[0] = top_item
		visible = true
		return
	_seq += 1
	var card: PanelContainer = _build_card(rec, _seq)
	add_child(card)
	move_child(card, 0)  # newest always on top (hud.md:731)
	var reduce_anim: bool = is_reduced_motion()
	card.modulate.a = 1.0 if reduce_anim else 0.0
	(
		_active
		. insert(
			0,
			{
				"record": rec.duplicate(true),
				"node": card,
				"elapsed": 0.0,
				"duration": dur,
			}
		)
	)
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
	var kind_s: String = str(rec.get("kind", params.get("kind", ""))).strip_edges().to_lower()
	var is_warn: bool = not is_ach and kind_s == "warning"
	var is_milestone: bool = not is_ach and kind_s in ["milestone", "minor_stage_up", "stage_up"]
	var bid: String = str(params.get("id", badge.get("id", "")))

	var accent_col: Color = COLOR_GENERIC_BORDER
	var eyebrow_text: String = _ui_text("toast.generic.eyebrow", {}, "Notice")
	var eyebrow_col: Color = Color("#E8C268")
	if is_ach:
		accent_col = COLOR_ACHIEVEMENT_BORDER
		eyebrow_text = _ui_text("toast.achievement.eyebrow", {}, "Achievement Earned (Thành Tựu)")
	elif is_warn:
		accent_col = COLOR_WARNING_BORDER
		eyebrow_text = _ui_text("toast.warning.eyebrow", {}, "Warning")
		eyebrow_col = COLOR_WARNING_EYEBROW
	elif is_milestone:
		accent_col = COLOR_MILESTONE_BORDER
		eyebrow_text = _ui_text("toast.milestone.eyebrow", {}, "Milestone")
		eyebrow_col = COLOR_MILESTONE_EYEBROW
	var sb := _W.sb(Color("#22150E", 0.96), Color("#8C6A36"), 1, 4, 12.0, 8.0, 6, Color(0.05, 0.03, 0.02, 0.55))
	sb.border_width_top = 2
	sb.border_width_left = 2
	sb.border_color = accent_col
	var card := _W.panel(null, sb, ("ToastCard_%s_%d" % [bid, seq]) if bid != "" else ("ToastCard_%d" % seq))
	_W.ctl(
		card, {"mf": Control.MOUSE_FILTER_IGNORE, "sfh": Control.SIZE_SHRINK_CENTER, "min": Vector2(card_width(), 0)}
	)
	card.set_meta(&"toast_key", key)
	card.set_meta(&"toast_kind", "achievement" if is_ach else (kind_s if kind_s != "" else "generic"))
	if bid != "":
		card.set_meta(&"achievement_id", bid)

	var resolved_params: Dictionary = params.duplicate(true)
	var desc_text: String = str(resolved_params.get("desc", badge.get("desc", ""))).strip_edges()
	var desc_id: String = (
		str(resolved_params.get("name_id", resolved_params.get("id", badge.get("id", "")))).strip_edges()
	)
	var desc_dom: String = str(resolved_params.get("name_domain", "meta_achievements" if is_ach else "")).strip_edges()
	var l: Loc = _loc()
	if desc_id != "" and desc_dom != "" and l != null:
		var rn: String = l.resolve_data(
			desc_dom, desc_id, "name", {"name": str(resolved_params.get("name", badge.get("name", "")))}, "en"
		)
		if not rn.is_empty() and not rn.begins_with("[MISSING:"):
			resolved_params["name"] = rn
		var rd: String = l.resolve_data(desc_dom, desc_id, "desc", {"desc": desc_text}, "en")
		if not rd.is_empty() and not rd.begins_with("[MISSING:"):
			desc_text = rd
			resolved_params["desc"] = rd
	var msg_text: String = _ui_text(key, resolved_params)

	var row := _W.hbox(card, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_ach:
		row.add_child(_make_badge_icon(24.0))
	else:
		var notice_sym: String = _infer_notice_symbol(rec, msg_text)
		row.add_child(_make_notice_icon(notice_sym, 22.0, colourblind))
	var col := _W.vbox(row, 2, "", true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var eyebrow := _W.lbl(
		col,
		eyebrow_text,
		12,
		eyebrow_col,
		false,
		&"",
		"ToastEyebrow"
	)
	eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if is_ach:
		var title_l := _W.wlbl(col, msg_text, 16, Color("#F4EAD0"), &"", "ToastMessage", true)
		title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_l.accessibility_live = AccessibilityServer.LIVE_POLITE
		if desc_text != "":
			var desc_l := _W.wlbl(col, desc_text, 13, Color("#D8C6A0"), &"", "ToastDesc", true)
			desc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			desc_l.max_lines_visible = 2
	else:
		var text_col_w: float = maxf(180.0, card_width() - 66.0)
		var body_bb: String = UiSymbols.auto_decorate_line(msg_text, 15, false, colourblind)
		var title_r: RichTextLabel = _make_bounded_rtxt(
			col, msg_text, body_bb, 15, Color("#F4EAD0"), "ToastMessage", text_col_w, 3, 22.0, 74.0
		)
		title_r.accessibility_live = AccessibilityServer.LIVE_POLITE
		if desc_text != "":
			var desc_bb: String = UiSymbols.auto_decorate_line(desc_text, 13, false, colourblind)
			_make_bounded_rtxt(col, desc_text, desc_bb, 13, Color("#D8C6A0"), "ToastDesc", text_col_w, 2, 18.0, 46.0)
	card.accessibility_name = "%s: %s%s" % [eyebrow.text, msg_text, (" — " + desc_text) if desc_text != "" else ""]
	return card


static func _estimate_rtxt_height(
	r: RichTextLabel,
	plain_text: String,
	bbcode: String,
	font_size: int,
	avail_w: float,
	max_lines: int,
	min_h: float,
	max_h: float
) -> float:
	var font: Font = r.get_theme_font(&"normal_font")
	var line_h: float = float(font_size) + 6.0
	if font != null:
		line_h = maxf(float(font_size) + 5.0, ceilf(font.get_height(font_size)) + 2.0)
	var img_count: int = bbcode.count("[img")
	var wrap_w: float = maxf(140.0, avail_w - 14.0)
	var total_lines: int = 0
	var raw_segments: PackedStringArray = plain_text.split("\n")
	for i in raw_segments.size():
		var seg: String = raw_segments[i]
		var seg_w: float = float(seg.length()) * (float(font_size) * 0.56)
		if font != null:
			seg_w = font.get_string_size(seg, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if i == 0 and img_count > 0:
			seg_w += float(img_count) * float(UiSymbols.icon_px(font_size) + 5)
		total_lines += maxi(1, int(ceil(seg_w / wrap_w)))
	var lines: int = clampi(total_lines, 1, max_lines)
	return clampf(float(lines) * line_h + 2.0, min_h, max_h)


static func _make_bounded_rtxt(
	parent: Control,
	plain_text: String,
	bbcode: String,
	font_size: int,
	col: Color,
	ctl_name: String,
	est_w: float,
	max_lines: int,
	min_h: float,
	max_h: float
) -> RichTextLabel:
	var r: RichTextLabel = _W.rtxt(parent, bbcode, font_size, col, true, ctl_name, true)
	r.fit_content = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var est_h: float = _estimate_rtxt_height(r, plain_text, bbcode, font_size, est_w, max_lines, min_h, max_h)
	r.custom_minimum_size = Vector2(0.0, est_h)
	r.resized.connect(
		func() -> void:
			if not is_instance_valid(r) or not r.is_inside_tree() or r.size.x < 140.0:
				return
			var ch: float = float(r.get_content_height())
			if ch <= 0.0:
				return
			var target_h: float = clampf(ceilf(ch) + 2.0, min_h, max_h)
			if absf(r.custom_minimum_size.y - target_h) > 0.5:
				r.custom_minimum_size.y = target_h
	)
	return r


static func _infer_notice_symbol(rec: Dictionary, msg_text: String) -> String:
	var params: Dictionary = Dictionary(rec.get("params", {})) if rec.get("params") is Dictionary else {}
	var explicit_icon: String = str(rec.get("icon", params.get("icon", ""))).strip_edges()
	if explicit_icon != "" and UiSymbols.path(explicit_icon) != "":
		return explicit_icon
	var explicit_kind: String = str(rec.get("kind", params.get("kind", ""))).strip_edges().to_lower()
	if explicit_kind == "warning":
		return "status_warn"
	if explicit_kind in ["milestone", "minor_stage_up", "stage_up"]:
		return "sym_breakthrough"
	if explicit_kind != "":
		var mapped_win: String = UiSymbols.window_icon_id(explicit_kind)
		if mapped_win != "" and UiSymbols.path(mapped_win) != "":
			return mapped_win
		if UiSymbols.path(explicit_kind) != "":
			return explicit_kind
	var low: String = msg_text.to_lower()
	if low.contains("spirit stone") or low.contains("linh thạch") or low.contains("linh thach") or low.contains(" lt"):
		return "linh_thach"
	if low.contains("breakthrough") or low.contains("đột phá") or low.contains("dot pha"):
		return "sym_breakthrough"
	if low.contains("cultivat") or low.contains("tu vi"):
		return "cultivation"
	if low.contains("quest") or low.contains("ủy thác") or low.contains("uy thac") or low.contains("nhiệm vụ"):
		return "win_quests"
	if low.contains("lifespan") or low.contains("thọ nguyên") or low.contains("tho nguyen"):
		return "lifespan"
	if low.contains("talisman") or low.contains("phù"):
		return "sym_talisman"
	if low.contains("alchemy") or low.contains("pill") or low.contains("đan"):
		return "sym_alchemy"
	if low.contains("refin") or low.contains("forge") or low.contains("artifact") or low.contains("pháp khí"):
		return "sym_forge"
	if low.contains("beast") or low.contains("colony") or low.contains("companion") or low.contains("linh thú"):
		return "win_beasts"
	if low.contains("sect") or low.contains("tông") or low.contains("cống hiến"):
		return "win_sect"
	if low.contains("abode") or low.contains("động phủ") or low.contains("herb") or low.contains("linh thảo"):
		return "win_abode"
	if low.contains("cannot") or low.contains("fail") or low.contains("warn") or low.contains("không đủ"):
		return "status_warn"
	return "status_star"


static func _make_notice_icon(sym_id: String, size_px: float, cb: bool = false) -> PanelContainer:
	var frame := _W.panel(
		null, _W.sb(RosewoodTheme.ELEMENT_CHIP_BG, Illustrated.BRASS_DIM, 1, 3, 2.0, 2.0), "ToastNoticeIcon"
	)
	_W.ctl(
		frame,
		{
			"mf": Control.MOUSE_FILTER_IGNORE,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"min": Vector2(size_px + 4.0, size_px + 4.0)
		}
	)
	var tex: Texture2D = UiSymbols.tex(sym_id, cb)
	if tex == null:
		tex = UiSymbols.tex("status_star", cb)
	var tr_rect := _W.tex_rect(
		frame,
		tex if tex != null else PlaceholderArt.texture(),
		Vector2(size_px, size_px),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE,
		"NoticeIconTexture" if tex != null else "NoticeIconPlaceholder"
	)
	tr_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


static func _make_badge_icon(size_px: float) -> PanelContainer:
	var frame := _W.panel(
		null, _W.sb(RosewoodTheme.ELEMENT_CHIP_BG, Illustrated.BRASS, 1, 3, 2.0, 2.0), "ToastBadgeIcon"
	)
	_W.ctl(
		frame,
		{
			"mf": Control.MOUSE_FILTER_IGNORE,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"min": Vector2(size_px + 4.0, size_px + 4.0)
		}
	)
	var tex: Texture2D = UiSymbols.tex("achievement_earned")
	if tex == null:
		tex = Illustrated.tex(EARNED_ICON_PATH)
	if tex == null:
		tex = UiSymbols.tex("status_star")
	var tr_rect := _W.tex_rect(
		frame,
		tex if tex != null else PlaceholderArt.texture(),
		Vector2(size_px, size_px),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE,
		"BadgeTexture" if tex != null else "BadgePlaceholder"
	)
	tr_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		tr_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:
		frame.set_meta(&"placeholder", true)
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
