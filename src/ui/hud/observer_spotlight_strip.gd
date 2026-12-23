class_name ObserverSpotlightStrip
extends PanelContainer
## Z3 Bottom-Left collapsible Rosewood Spotlight Strip (`design/ux/observer-and-chronicle.md` Surface 3.3,
## Story 1.4). Displays up to 4 featured watched cultivator medallions with `[Follow]` camera lock,
## `]` / `Shift+]` cycle tracking, and fallen memorial handling (`badge_memorial_tablet` + last known
## place + biography inspection).
##
## Pure presentation widget — zero direct `GameSession` access (`ADR-0006`). All tooltips route through
## `TooltipLayer.set_tip()` (`ADR-0005`), and zero raw Unicode dingbats/emojis appear in UI chrome.

## Emitted when the player toggles Follow Camera on [param pid].
signal follow_toggled(pid: String)
## Emitted when the player clicks a cultivator medallion or Biography button to inspect [param pid].
signal inspect_requested(pid: String)
## Emitted when the player clicks to locate [param pid] (or a fallen cultivator's last known [param place_id]).
signal locate_requested(pid: String, place_id: String)
## Emitted when the player clicks the 1-click Watch/Pin button on a suggested World Spotlight card.
signal watch_requested(pid: String)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const MAX_SPOTLIGHTS: int = 4
const _REALM_L10N_DOMAIN := "character_finder"
const _EN_REALM_NAMES: Array[String] = [
	"Qi Refining",
	"Foundation Establishment",
	"Core Formation",
	"Nascent Soul",
	"Deity Transformation",
]
const _EN_COMPACT_REALM_NAMES: Array[String] = [
	"Qi Refining",
	"Foundation Est.",
	"Core Formation",
	"Nascent Soul",
	"Deity Trans.",
]
const _VI_REALM_NAMES: Array[String] = [
	"Luyện Khí",
	"Trúc Cơ",
	"Kết Đan",
	"Nguyên Anh",
	"Hóa Thần",
]
const _EN_STAGE_NAMES: Array[String] = ["Early", "Mid", "Late", "Peak"]
const _VI_STAGE_NAMES: Array[String] = ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"]
const MAX_COMPACT_PEEK: int = 2
const CARD_WIDTH_WIDE: float = 278.0
const CARD_HEIGHT_WIDE: float = 64.0
const CARD_WIDTH_COMPACT_PEEK: float = 272.0
const CARD_HEIGHT_COMPACT_PEEK: float = 50.0
const CARD_WIDTH_COMPACT_GRID: float = 186.0
const CARD_HEIGHT_COMPACT_GRID: float = 48.0
const _VARIETY_DRESS_POOL: PackedStringArray = [
	"loose", "minor_chinh", "minor_trung", "minor_ma",
	"thien_xu", "tung_dao", "lac_ha", "thinh_vu", "bang_tam", "thuy_vi", "phuong_minh",
]
const STRIP_BG := Color("#2A1A12", 0.96)
const CARD_BG := Color("#352117")
const CARD_FOCUSED_BG := Color("#462C1E")
const CARD_FALLEN_BG := Color("#241712")
const BONE_MUTED := Color("#C2B190")
const GOAL_GOLD := Color("#E6C67A")

var _loc_ref: Loc = null
var _entries: Array[Dictionary] = []
var _suggested_entries: Array[Dictionary] = []
var _followed_pid: String = ""
var _focused_pid: String = ""
var _collapsed: bool = false
var _wide_layout: bool = false
var _compact_show_all: bool = false
var _connected_vp: Viewport = null

var _root_vbox: VBoxContainer = null
var _header_btn: Button = null
var _peek_more_btn: Button = null
var _header_count_lbl: Label = null
var _collapse_mark_lbl: Label = null
var _cards_grid: GridContainer = null
var _empty_lbl: Label = null
var _card_panels: Dictionary = {}  # pid -> PanelContainer


func _init() -> void:
	name = "ObserverSpotlightStrip"
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_END
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size = Vector2(220.0, 34.0)
	add_theme_stylebox_override(
		&"panel",
		_W.sb(STRIP_BG, Illustrated.BRASS, 1, 4, 5.0, 4.0, 5, Color(0.03, 0.01, 0.01, 0.55))
	)
	_build_ui()
	_rebuild_cards()


func _enter_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
		_connected_vp = vp
	var now_wide: bool = _is_wide_viewport()
	if now_wide != _wide_layout:
		_rebuild_cards()
	else:
		_sync_compact_bounds()


func _exit_tree() -> void:
	if _connected_vp != null and is_instance_valid(_connected_vp):
		if _connected_vp.size_changed.is_connected(_on_viewport_size_changed):
			_connected_vp.size_changed.disconnect(_on_viewport_size_changed)
	_connected_vp = null


func _is_wide_viewport() -> bool:
	if is_inside_tree():
		var vw: float = get_viewport_rect().size.x
		if vw > 0.0:
			return vw >= 1600.0
	return false


func _on_viewport_size_changed() -> void:
	var now_wide: bool = _is_wide_viewport()
	if now_wide != _wide_layout:
		_rebuild_cards()
	else:
		_sync_compact_bounds()


## Injects the localization service [param loc] and refreshes all visible medallions and labels.
func setup(loc: Loc) -> void:
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	_update_header_labels()
	_rebuild_cards()


## Rebuilds the strip from up to 4 watched cultivator DTOs in [param entries] and highlights [param followed_pid].
func refresh(entries: Array, followed_pid: String = "") -> void:
	_entries.clear()
	for raw in entries:
		if _entries.size() >= MAX_SPOTLIGHTS:
			break
		if raw is Dictionary:
			var d: Dictionary = (raw as Dictionary).duplicate(true)
			var pid: String = str(d.get("pid", d.get("id", ""))).strip_edges()
			if pid != "":
				d["pid"] = pid
				_entries.append(d)
	_followed_pid = followed_pid.strip_edges()
	if _focused_pid != "":
		var still_present: bool = false
		for e in _entries:
			if str(e.get("pid", "")) == _focused_pid:
				still_present = true
				break
		if not still_present:
			_focused_pid = ""
	if _focused_pid == "" and not _entries.is_empty():
		if _followed_pid != "":
			for e in _entries:
				if str(e.get("pid", "")) == _followed_pid:
					_focused_pid = _followed_pid
					break
		if _focused_pid == "":
			_focused_pid = str(_entries[0].get("pid", ""))
	_update_header_labels()
	_rebuild_cards()


## Supplies up to 4 curated World Spotlight DTOs in [param rows] displayed automatically whenever
## the player has 0 manually watched cultivators, preserving exact `0/4` manual count semantics.
func set_suggested_spotlights(rows: Array) -> void:
	_suggested_entries.clear()
	for raw in rows:
		if _suggested_entries.size() >= MAX_SPOTLIGHTS:
			break
		if raw is Dictionary:
			var d: Dictionary = (raw as Dictionary).duplicate(true)
			var pid: String = str(d.get("pid", d.get("id", ""))).strip_edges()
			if pid != "":
				d["pid"] = pid
				_suggested_entries.append(d)
	_update_header_labels()
	_rebuild_cards()


## Cycles selection through spotlight entries (preferring living cultivators; reverse when [param reverse] is true)
## and returns the newly focused cultivator `pid`, or `""` when the strip is empty.
func cycle_next(reverse: bool = false) -> String:
	if _entries.is_empty():
		_focused_pid = ""
		return ""
	var living_pids: Array[String] = []
	var all_pids: Array[String] = []
	for e in _entries:
		var pid: String = str(e.get("pid", ""))
		if pid == "":
			continue
		all_pids.append(pid)
		if bool(e.get("alive", true)):
			living_pids.append(pid)
	var pool: Array[String] = living_pids if not living_pids.is_empty() else all_pids
	if pool.is_empty():
		_focused_pid = ""
		return ""
	var idx: int = pool.find(_focused_pid)
	if idx < 0:
		_focused_pid = pool[pool.size() - 1] if reverse else pool[0]
	else:
		var step: int = -1 if reverse else 1
		_focused_pid = pool[posmod(idx + step, pool.size())]
	if not _wide_layout and not _compact_show_all and not _card_panels.has(_focused_pid):
		_rebuild_cards()
	else:
		_refresh_card_highlights()
	return _focused_pid


## Returns the currently focused spotlight cultivator `pid`, or `""` when none is selected.
func current_focused_pid() -> String:
	return _focused_pid


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var tpl: String = fallback if fallback != "" else key
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


func _cf_realm_text(record_id: String, fallback: String) -> String:
	var l: Loc = _loc()
	var tpl: String = ""
	if l != null:
		var doc: Dictionary = l.load_overlay_document(_REALM_L10N_DOMAIN)
		var recs_v: Variant = doc.get("records", null)
		if recs_v is Dictionary:
			var rec_v: Variant = (recs_v as Dictionary).get(record_id, null)
			if rec_v is Dictionary:
				tpl = str((rec_v as Dictionary).get("text", "")).strip_edges()
			elif rec_v is String:
				tpl = str(rec_v).strip_edges()
	if tpl == "":
		tpl = fallback
	if l != null and l.active_locale() == Loc.PSEUDO_LOCALE and tpl != "":
		return l.pseudo_transform(tpl)
	return tpl


static func _infer_realm_index_from_label(raw_label: String) -> int:
	var folded: String = TextNorm.fold(raw_label)
	if folded == "":
		return -1
	if folded.contains("hoa than") or folded.contains("deity"):
		return 4
	if folded.contains("nguyen anh") or folded.contains("nascent"):
		return 3
	if folded.contains("ket dan") or folded.contains("kim dan") or folded.contains("core formation") or folded.contains("golden core"):
		return 2
	if folded.contains("truc co") or folded.contains("foundation"):
		return 1
	if folded.contains("luyen khi") or folded.contains("qi refining"):
		return 0
	return -1


static func _infer_stage_index(entry: Dictionary, raw_label: String) -> int:
	if entry.has("stage") and entry["stage"] != null:
		return clampi(int(entry["stage"]), 0, 3)
	var folded: String = TextNorm.fold(raw_label)
	if folded == "":
		return -1
	if folded.contains("dai vien man") or folded.contains("vien man") or folded.contains("peak"):
		return 3
	if folded.contains("hau ky") or folded.contains("late"):
		return 2
	if folded.contains("trung ky") or folded.contains("mid"):
		return 1
	if folded.contains("so ky") or folded.contains("early"):
		return 0
	return -1


static func _extract_layer_number(raw_label: String) -> int:
	var folded: String = TextNorm.fold(raw_label)
	for prefix in ["tang ", "layer "]:
		var pos: int = folded.find(prefix)
		if pos >= 0:
			var tail: String = folded.substr(pos + prefix.length()).strip_edges()
			var digits: String = ""
			for i in tail.length():
				var ch: String = tail.substr(i, 1)
				if ch >= "0" and ch <= "9":
					digits += ch
				else:
					break
			if digits != "" and digits.is_valid_int():
				return maxi(1, int(digits))
	return -1


## Formats the localized realm + substage subtitle for a Spotlight cultivator DTO [param entry]
## according to the active [Loc] locale (e.g. `"Nascent Soul · Peak"` or `"Deity Trans. · Peak"` in EN
## compact cards when [param compact_en] is true, and `"Nguyên Anh Đại viên mãn"` in VI).
func format_realm_for_entry(entry: Dictionary, compact_en: bool = true) -> String:
	var raw_lbl: String = str(entry.get("realm_label", entry.get("realm", ""))).strip_edges()
	var r_idx: int = UiSymbols.realm_index_of(entry, -1)
	if r_idx < 0:
		r_idx = _infer_realm_index_from_label(raw_lbl)
	if r_idx < 0:
		return Loc.en_realm(raw_lbl, _loc())
	var clamped_r: int = clampi(r_idx, 0, _EN_REALM_NAMES.size() - 1)
	var l: Loc = _loc()
	var is_vi: bool = l != null and l.active_locale().begins_with("vi")
	var is_pseudo: bool = l != null and l.active_locale() == Loc.PSEUDO_LOCALE
	var fb_realm: String = (
		_VI_REALM_NAMES[clamped_r]
		if is_vi
		else (_EN_COMPACT_REALM_NAMES[clamped_r] if compact_en else _EN_REALM_NAMES[clamped_r])
	)
	var realm_name: String = (
		(l.pseudo_transform(_EN_COMPACT_REALM_NAMES[clamped_r]) if is_pseudo else _EN_COMPACT_REALM_NAMES[clamped_r])
		if (compact_en and not is_vi and (clamped_r == 1 or clamped_r == 4))
		else _cf_realm_text("realm_%d" % clamped_r, fb_realm)
	)
	var stage_idx: int = _infer_stage_index(entry, raw_lbl)
	if stage_idx >= 0:
		var clamped_s: int = clampi(stage_idx, 0, _EN_STAGE_NAMES.size() - 1)
		var fb_stage: String = _VI_STAGE_NAMES[clamped_s] if is_vi else _EN_STAGE_NAMES[clamped_s]
		var stage_name: String = _cf_realm_text("stage_%d" % clamped_s, fb_stage)
		return ("%s %s" % [realm_name, stage_name]) if is_vi else ("%s · %s" % [realm_name, stage_name])
	var layer_n: int = _extract_layer_number(raw_lbl)
	if clamped_r == 0 and layer_n > 0:
		return ("%s tầng %d" % [realm_name, layer_n]) if is_vi else ("%s · Layer %d" % [realm_name, layer_n])
	return realm_name


static func _resolve_icon(sym_id: String) -> Texture2D:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		return t
	var direct_path: String = "res://assets/icons/ui/%s.png" % sym_id
	if ResourceLoader.exists(direct_path):
		var loaded: Texture2D = load(direct_path) as Texture2D
		if loaded != null:
			return loaded
	return PlaceholderArt.texture()


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


static func _fallback_medallion_icon() -> Texture2D:
	var t: Texture2D = UiSymbols.tex("badge_observer_eye")
	if t != null:
		return t
	var direct_path: String = "res://assets/icons/ui/badge_observer_eye.png"
	if ResourceLoader.exists(direct_path):
		var loaded: Texture2D = load(direct_path) as Texture2D
		if loaded != null:
			return loaded
	return null


static func _normalize_sex(raw_sex: String) -> String:
	var low: String = raw_sex.strip_edges().to_lower()
	if low in ["f", "female", "nu", "nữ", "woman", "girl"]:
		return "f"
	return "m"


static func _pick_varied_portrait_info(query_dict: Dictionary, pid_str: String, used_keys: Dictionary) -> Dictionary:
	var base_key: String = PortraitPicker.key_for(query_dict)
	if base_key != "" and (str(query_dict.get("cast", "")) != "" or not used_keys.has(base_key)):
		var base_tex: Texture2D = PortraitPicker.texture_for(query_dict)
		if base_tex != null:
			return {"texture": base_tex, "key": base_key}
	var sex_s: String = str(query_dict.get("sex", "m"))
	var tier_s: String = str(query_dict.get("tier", "low"))
	var base_look: String = str(query_dict.get("look", "prime"))
	var base_dress: String = str(query_dict.get("dress", "loose"))
	var seed_h: int = absi(RngUtils.stable_hash("%s:%s:spotlight_var" % [pid_str, base_dress]))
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
	var pool_n: int = _VARIETY_DRESS_POOL.size()
	var start_d: int = seed_h % pool_n
	var dress_order: Array[String] = [base_dress]
	for step in pool_n:
		var cand_d: String = _VARIETY_DRESS_POOL[(start_d + step) % pool_n]
		if not dress_order.has(cand_d):
			dress_order.append(cand_d)
	for cand_look in look_order:
		for cand_dress in dress_order:
			for variant_salt in 3:
				var cand: Dictionary = query_dict.duplicate(false)
				cand["cast"] = ""
				cand["sex"] = sex_s
				cand["tier"] = tier_s
				cand["look"] = cand_look
				cand["dress"] = cand_dress
				cand["id"] = "%s#s%d" % [pid_str, (seed_h + variant_salt) % 7] if variant_salt > 0 else pid_str
				var ckey: String = PortraitPicker.key_for(cand)
				if ckey != "" and not used_keys.has(ckey):
					var ctex: Texture2D = PortraitPicker.texture_for(cand)
					if ctex != null:
						return {"texture": ctex, "key": ckey}
	return {"texture": PortraitPicker.texture_for(query_dict), "key": base_key}


static func _resolve_portrait_info(entry: Dictionary, used_keys: Dictionary = {}) -> Dictionary:
	var raw_p: Variant = entry.get("portrait", null)
	if raw_p is Texture2D:
		return {"texture": raw_p as Texture2D, "key": ""}
	var pid_str: String = str(entry.get("id", entry.get("pid", ""))).strip_edges()
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		var pd: Dictionary = (raw_p as Dictionary).duplicate(false)
		if str(pd.get("id", "")).strip_edges() == "" and pid_str != "":
			pd["id"] = pid_str
		var picked_d: Dictionary = _pick_varied_portrait_info(pd, pid_str, used_keys)
		if picked_d.get("texture", null) != null:
			var pk_d: String = str(picked_d.get("key", ""))
			if pk_d != "":
				used_keys[pk_d] = true
			return picked_d
	var portrait_path: String = str(entry.get("portrait_path", "")).strip_edges()
	if portrait_path != "":
		var tex_from_path: Texture2D = PortraitPicker.texture_for({"path": portrait_path})
		if tex_from_path != null:
			used_keys[portrait_path] = true
			return {"texture": tex_from_path, "key": portrait_path}
	var portrait_id: String = str(entry.get("portrait_id", "")).strip_edges()
	if portrait_id != "":
		var tex_from_pid: Texture2D = PortraitPicker.texture_for({"cast": portrait_id})
		if tex_from_pid != null:
			var pk_c: String = "cast/" + portrait_id
			used_keys[pk_c] = true
			return {"texture": tex_from_pid, "key": pk_c}
	var has_identity: bool = (
		pid_str != ""
		or entry.has("gender")
		or entry.has("sex")
		or entry.has("realm_index")
		or entry.has("sect_id")
		or portrait_id != ""
	)
	if has_identity:
		var r_idx: int = UiSymbols.realm_index_of(entry, 0)
		var age_v: float = float(entry.get("age", 28.0))
		var look_s: String = str(entry.get("look", "")).strip_edges()
		if look_s == "":
			look_s = "youth" if age_v < 24.0 else "prime"
		var query_dict := {
			"id": pid_str,
			"cast": str(entry.get("cast", entry.get("cast_key", ""))).strip_edges(),
			"sex": _normalize_sex(str(entry.get("sex", entry.get("gender", "m")))),
			"look": look_s,
			"dress": str(entry.get("dress", "loose")).strip_edges(),
			"tier": str(entry.get("tier", "high" if r_idx >= 2 else "low")).strip_edges(),
			"realm": r_idx,
			"age": int(age_v),
		}
		var picked_q: Dictionary = _pick_varied_portrait_info(query_dict, pid_str, used_keys)
		if picked_q.get("texture", null) != null:
			var pk_q: String = str(picked_q.get("key", ""))
			if pk_q != "":
				used_keys[pk_q] = true
			return picked_q
		if str(query_dict["cast"]) == "":
			var picked_r: Dictionary = _pick_varied_portrait_info(entry, pid_str, used_keys)
			if picked_r.get("texture", null) != null:
				var pk_r: String = str(picked_r.get("key", ""))
				if pk_r != "":
					used_keys[pk_r] = true
				return picked_r
	return {"texture": _fallback_medallion_icon(), "key": ""}


static func _resolve_portrait_texture(entry: Dictionary) -> Texture2D:
	return _resolve_portrait_info(entry, {}).get("texture", null) as Texture2D


static func _style_small_btn(btn: Button, active: bool = false, pad_x: float = 4.0) -> void:
	var bg: Color = Color("#4B2F1D") if active else Color("#2A1A12")
	var bd: Color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	var bw: int = 2 if active else 1
	var norm: StyleBoxFlat = _W.sb(bg, bd, bw, 3, pad_x, 2.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#4D311E"), Illustrated.BRASS, bw)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1E120C"), Illustrated.BRASS, bw)
	var fg: Color = Color("#FFF4D4") if active else Illustrated.BONE
	_W.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		null,
		false,
		{"c": fg, "h": Color("#FFF8E1"), "f": fg, "p": Illustrated.BRASS, "hp": Illustrated.BRASS},
		11
	)
	btn.add_theme_stylebox_override(&"focus", _focus_ring())
	btn.add_theme_constant_override(&"icon_max_width", 13)
	btn.add_theme_constant_override(&"h_separation", 4)


func _build_ui() -> void:
	_root_vbox = VBoxContainer.new()
	_root_vbox.name = "SpotlightLayout"
	_root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_vbox.add_theme_constant_override(&"separation", 4)
	add_child(_root_vbox)

	# Collapsible header bar
	var hdr_row := HBoxContainer.new()
	hdr_row.name = "SpotlightHeader"
	hdr_row.add_theme_constant_override(&"separation", 5)
	_root_vbox.add_child(hdr_row)

	_header_btn = Button.new()
	_header_btn.name = "BtnToggleSpotlight"
	_header_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_btn.custom_minimum_size = Vector2(0.0, 24.0)
	_header_btn.focus_mode = Control.FOCUS_ALL
	_header_btn.icon = _resolve_icon("badge_watch_star_double")
	_header_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_small_btn(_header_btn, false, 5.0)
	_header_btn.pressed.connect(_on_toggle_collapsed)
	hdr_row.add_child(_header_btn)

	_peek_more_btn = Button.new()
	_peek_more_btn.name = "BtnSpotlightPeekToggle"
	_peek_more_btn.focus_mode = Control.FOCUS_ALL
	_peek_more_btn.custom_minimum_size = Vector2(28.0, 24.0)
	_peek_more_btn.visible = false
	_style_small_btn(_peek_more_btn, false, 5.0)
	_peek_more_btn.pressed.connect(_on_toggle_compact_show_all)
	hdr_row.add_child(_peek_more_btn)

	_header_count_lbl = Label.new()
	_header_count_lbl.name = "SpotlightCount"
	_header_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_count_lbl.add_theme_font_size_override(&"font_size", 11)
	_header_count_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	hdr_row.add_child(_header_count_lbl)

	_collapse_mark_lbl = Label.new()
	_collapse_mark_lbl.name = "CollapseMark"
	_collapse_mark_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_collapse_mark_lbl.custom_minimum_size = Vector2(16.0, 0.0)
	_collapse_mark_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_collapse_mark_lbl.add_theme_font_size_override(&"font_size", 12)
	_collapse_mark_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	hdr_row.add_child(_collapse_mark_lbl)

	# Compact 2x2 medallion grid (<= 4 featured watched NPCs)
	_cards_grid = GridContainer.new()
	_cards_grid.name = "SpotlightGrid"
	_cards_grid.columns = 2
	_cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_grid.add_theme_constant_override(&"h_separation", 4)
	_cards_grid.add_theme_constant_override(&"v_separation", 4)
	_root_vbox.add_child(_cards_grid)

	_empty_lbl = Label.new()
	_empty_lbl.name = "SpotlightEmpty"
	_empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_lbl.add_theme_font_size_override(&"font_size", 11)
	_empty_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
	_root_vbox.add_child(_empty_lbl)

	_update_header_labels()


func _sync_compact_bounds() -> void:
	var wide: bool = _is_wide_viewport()
	var ms: Vector2 = get_combined_minimum_size()
	var showing_count: int = _entries.size() if not _entries.is_empty() else _suggested_entries.size()
	var compact_two_col: bool = (not wide) and _compact_show_all and showing_count >= 2
	var pref_max_w: float = 576.0 if wide else (400.0 if compact_two_col else 286.0)
	var max_w: float = pref_max_w
	if is_inside_tree():
		var vw: float = get_viewport_rect().size.x
		if vw > 0.0:
			var z4_pref_w: float = 480.0 if vw < 1600.0 else 560.0
			var z4_left: float = floorf((vw - z4_pref_w) * 0.5)
			var left_x: float = maxf(12.0, offset_left)
			max_w = clampf(z4_left - 8.0 - left_x, 220.0, pref_max_w)
	var min_w: float = (
		(562.0 if showing_count >= 2 else 284.0)
		if wide
		else (388.0 if compact_two_col else 276.0)
	)
	var target_w: float = clampf(maxf(ms.x, min_w), 220.0, max_w)
	var target_h: float = maxf(34.0, ms.y)
	if is_equal_approx(anchor_top, 1.0) and is_equal_approx(anchor_bottom, 1.0):
		var keep_bottom: float = offset_bottom
		offset_top = keep_bottom - target_h
		offset_right = offset_left + target_w
	else:
		size = Vector2(target_w, target_h)


func _on_toggle_compact_show_all() -> void:
	_compact_show_all = not _compact_show_all
	_update_header_labels()
	_rebuild_cards()


func _on_toggle_collapsed() -> void:
	_collapsed = not _collapsed
	var has_any: bool = (not _entries.is_empty()) or (not _suggested_entries.is_empty())
	_cards_grid.visible = not _collapsed and has_any
	_empty_lbl.visible = not _collapsed and not has_any
	_update_header_labels()
	_sync_compact_bounds()


func _on_locale_changed(_new_locale: String) -> void:
	_update_header_labels()
	_rebuild_cards()


func _update_header_labels() -> void:
	var title_txt: String = _t("ui.observer.spotlight_title", {}, "Spotlight")
	_header_btn.text = title_txt
	_header_count_lbl.text = "%d/%d" % [_entries.size(), MAX_SPOTLIGHTS]
	_collapse_mark_lbl.text = "▸" if _collapsed else "▾"
	var state_txt: String = (
		_t("ui.observer.collapsed", {}, "collapsed") if _collapsed else _t("ui.observer.expanded", {}, "expanded")
	)
	_header_btn.accessibility_name = "%s (%d/%d, %s)" % [title_txt, _entries.size(), MAX_SPOTLIGHTS, state_txt]
	TooltipLayer.set_tip(
		_header_btn,
		{
			"id": "observer_spotlight_header",
			"title": title_txt,
			"summary": _t(
				"ui.observer.spotlight_tip",
				{},
				"Featured watched cultivators (press ] or Shift+] to cycle). Click header to collapse."
			),
		}
	)
	_empty_lbl.text = _t(
		"ui.observer.spotlight_empty",
		{},
		"Watch cultivators to pin up to 4 spotlights here."
	)
	_sync_peek_toggle_button()


func _sync_peek_toggle_button() -> void:
	if _peek_more_btn == null:
		return
	var total_n: int = _entries.size() if not _entries.is_empty() else _suggested_entries.size()
	var show_toggle: bool = (not _wide_layout) and (not _collapsed) and (total_n > MAX_COMPACT_PEEK)
	_peek_more_btn.visible = show_toggle
	if not show_toggle:
		return
	var hidden_n: int = maxi(1, total_n - MAX_COMPACT_PEEK)
	if _compact_show_all:
		_peek_more_btn.text = "%d" % MAX_COMPACT_PEEK
		var less_tip: String = _t(
			"ui.observer.spotlight_less_tip", {}, "Show compact 2-card spotlight peek"
		)
		_peek_more_btn.accessibility_name = less_tip
		TooltipLayer.set_tip(_peek_more_btn, less_tip)
	else:
		_peek_more_btn.text = "+%d" % hidden_n
		var more_tip: String = _t(
			"ui.observer.spotlight_more_tip", {"n": hidden_n}, "Show {n} more spotlights"
		)
		_peek_more_btn.accessibility_name = more_tip
		TooltipLayer.set_tip(_peek_more_btn, more_tip)


func _card_style(is_focused: bool, is_followed: bool, alive: bool) -> StyleBoxFlat:
	var bg: Color = CARD_FALLEN_BG if not alive else (CARD_FOCUSED_BG if is_focused else CARD_BG)
	var border: Color = (
		Illustrated.BRASS if (is_followed or is_focused) else Color(Illustrated.BRASS_DIM, 0.72)
	)
	var bw: int = 2 if (is_followed or is_focused) else 1
	return _W.sb(bg, border, bw, 3, 4.0, 3.0)


func _refresh_card_highlights() -> void:
	for e in _entries:
		var pid: String = str(e.get("pid", ""))
		if not _card_panels.has(pid):
			continue
		var panel: PanelContainer = _card_panels[pid] as PanelContainer
		if panel != null and is_instance_valid(panel):
			panel.add_theme_stylebox_override(
				&"panel",
				_card_style(pid == _focused_pid, pid == _followed_pid, bool(e.get("alive", true)))
			)


static func _is_duplicate_line(cand: String, sub_txt: String) -> bool:
	var cf: String = TextNorm.fold(cand).strip_edges()
	var sf: String = TextNorm.fold(sub_txt).strip_edges()
	if cf == "" or sf == "":
		return false
	if cf == sf:
		return true
	return sf.length() >= 8 and cf.begins_with(sf)


static func _extract_drama_or_goal(entry: Dictionary, sub_txt: String = "") -> String:
	for gk in [
		"drama_status",
		"active_drama",
		"arc_title",
		"arc_status",
		"goal_label",
		"goal",
		"transit_label",
		"activity",
		"status",
		"reason",
	]:
		var cand: String = str(entry.get(gk, "")).strip_edges()
		if cand != "" and not _is_duplicate_line(cand, sub_txt):
			return cand
	return ""


func _visible_entries_for_layout(display_entries: Array[Dictionary]) -> Array[Dictionary]:
	if _wide_layout or _compact_show_all or display_entries.size() <= MAX_COMPACT_PEEK:
		return display_entries
	var picked: Array[Dictionary] = display_entries.slice(0, MAX_COMPACT_PEEK)
	if _focused_pid != "":
		var focus_in_picked: bool = false
		for pe in picked:
			if str(pe.get("pid", "")) == _focused_pid:
				focus_in_picked = true
				break
		if not focus_in_picked:
			for i in range(MAX_COMPACT_PEEK, display_entries.size()):
				if str(display_entries[i].get("pid", "")) == _focused_pid:
					picked[MAX_COMPACT_PEEK - 1] = display_entries[i]
					break
	return picked


func _rebuild_cards() -> void:
	_W.clear(_cards_grid)
	_card_panels.clear()
	_wide_layout = _is_wide_viewport()
	var showing_suggested: bool = _entries.is_empty() and not _suggested_entries.is_empty()
	var all_entries: Array[Dictionary] = _suggested_entries if showing_suggested else _entries
	var display_entries: Array[Dictionary] = _visible_entries_for_layout(all_entries)
	var compact_two_col: bool = (not _wide_layout) and _compact_show_all and display_entries.size() >= 2
	_cards_grid.columns = (2 if display_entries.size() >= 2 else 1) if (_wide_layout or compact_two_col) else 1
	_cards_grid.add_theme_constant_override(&"h_separation", 5 if _wide_layout else 4)
	_cards_grid.add_theme_constant_override(&"v_separation", 4 if _wide_layout else 3)
	_cards_grid.visible = (not _collapsed) and (not display_entries.is_empty())
	_empty_lbl.visible = (not _collapsed) and display_entries.is_empty()
	_sync_peek_toggle_button()

	var card_min_sz: Vector2 = (
		Vector2(CARD_WIDTH_WIDE, CARD_HEIGHT_WIDE)
		if _wide_layout
		else (
			Vector2(CARD_WIDTH_COMPACT_GRID, CARD_HEIGHT_COMPACT_GRID)
			if compact_two_col
			else Vector2(CARD_WIDTH_COMPACT_PEEK, CARD_HEIGHT_COMPACT_PEEK)
		)
	)
	var med_px: float = 44.0 if _wide_layout else (32.0 if compact_two_col else 36.0)
	var btn_px: float = 26.0 if _wide_layout else 22.0

	var used_portrait_keys: Dictionary = {}
	for e in display_entries:
		var pid: String = str(e.get("pid", ""))
		var nm: String = str(e.get("name", pid))
		var alive: bool = bool(e.get("alive", true))
		var is_followed: bool = (pid == _followed_pid)
		var is_focused: bool = (not showing_suggested) and (pid == _focused_pid)
		var realm_idx: int = UiSymbols.realm_index_of(e, -1)
		var realm_txt: String = format_realm_for_entry(e, true)
		var realm_full: String = format_realm_for_entry(e, false)
		var sect_name: String = str(e.get("sect_name", e.get("sect", ""))).strip_edges()
		var place_id: String = str(e.get("place_id", e.get("location_id", ""))).strip_edges()
		var place_name: String = str(e.get("place_name", e.get("location_name", ""))).strip_edges()
		var sub_txt_preview: String = ""
		if alive:
			var loc_parts_p: PackedStringArray = PackedStringArray()
			if realm_txt != "":
				loc_parts_p.append(realm_txt)
			if sect_name != "":
				loc_parts_p.append(sect_name)
			elif place_name != "":
				loc_parts_p.append(place_name)
			sub_txt_preview = " · ".join(loc_parts_p)
		var drama_or_goal: String = Loc.en_inline_realms(_extract_drama_or_goal(e, sub_txt_preview), _loc())
		if alive and _is_duplicate_line(drama_or_goal, sub_txt_preview):
			drama_or_goal = ""
		if drama_or_goal == "" and alive:
			if sect_name != "" and place_name != "" and TextNorm.fold(place_name) != TextNorm.fold(sect_name):
				drama_or_goal = _t("ui.arcs.place_fmt", {"place": place_name}, "At {place}")
			elif str(e.get("sect_rank", "")) == "tong_chu" and sect_name != "":
				drama_or_goal = _t("ui.spotlight.hook_sect_leader", {"sect": sect_name}, "Leading {sect}")
			elif sect_name != "" or realm_idx >= 3:
				drama_or_goal = _t("ui.spotlight.hook_apex_cultivation", {}, "Secluded Cultivation")
			else:
				drama_or_goal = _t("ui.spotlight.hook_wandering_dao", {}, "Seeking the Dao")

		var card := PanelContainer.new()
		card.name = ("SuggestedSpotlightCard_" if showing_suggested else "SpotlightCard_") + pid
		card.custom_minimum_size = card_min_sz
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override(&"panel", _card_style(is_focused, is_followed, alive))
		_cards_grid.add_child(card)
		if not showing_suggested:
			_card_panels[pid] = card

		var hbox := _W.hbox(card, 6, "MedallionRow")

		# 44x44 realm-framed portrait medallion (unique across adjacent spotlight cards when generic)
		var p_info: Dictionary = _resolve_portrait_info(e, used_portrait_keys)
		var p_tex: Texture2D = p_info.get("texture", null) as Texture2D
		var med: Control = Illustrated.medallion(p_tex, med_px, not alive, _loc(), realm_idx)
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		med.set_meta(&"portrait_key", str(p_info.get("key", "")))
		hbox.add_child(med)

		var mid := VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid.add_theme_constant_override(&"separation", 1)
		hbox.add_child(mid)

		# Row 1: Clickable name + optional "Auto" pill on suggested spotlights
		var name_row := HBoxContainer.new()
		name_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_theme_constant_override(&"separation", 4)
		mid.add_child(name_row)

		var name_btn := Button.new()
		name_btn.name = "BtnSelect_" + pid
		name_btn.text = nm
		name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_btn.clip_text = true
		name_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_btn.focus_mode = Control.FOCUS_ALL
		name_btn.custom_minimum_size = Vector2(72.0, 18.0)
		name_btn.flat = true
		name_btn.add_theme_font_size_override(&"font_size", 12)
		name_btn.add_theme_color_override(&"font_color", Illustrated.BONE if alive else BONE_MUTED)
		name_btn.add_theme_color_override(&"font_hover_color", Color("#FFF6DA"))
		name_btn.add_theme_color_override(&"font_focus_color", Color("#FFF6DA"))
		name_btn.add_theme_stylebox_override(&"focus", _focus_ring())
		name_btn.pressed.connect(
			func() -> void:
				if not showing_suggested:
					_focused_pid = pid
					_refresh_card_highlights()
				inspect_requested.emit(pid)
		)
		TooltipLayer.set_tip(
			name_btn,
			{
				"id": "spotlight_select_" + pid,
				"title": nm,
				"fact": realm_full if realm_full != "" else (_t("ui.observer.fallen", {}, "Fallen") if not alive else ""),
				"summary": drama_or_goal if drama_or_goal != "" else place_name,
			}
		)
		name_row.add_child(name_btn)

		if showing_suggested:
			var auto_pill := PanelContainer.new()
			auto_pill.name = "AutoTag_" + pid
			auto_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			auto_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			auto_pill.add_theme_stylebox_override(
				&"panel", _W.sb(Color("#3F2919"), Illustrated.BRASS_DIM, 1, 3, 4.0, 1.0)
			)
			var auto_lbl := Label.new()
			auto_lbl.text = _t("ui.observer_pulse.spotlight_auto", {}, "Auto")
			auto_lbl.add_theme_font_size_override(&"font_size", 9)
			auto_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
			auto_pill.add_child(auto_lbl)
			name_row.add_child(auto_pill)

		# Row 2: Realm + Sect / Location
		var sub_row := HBoxContainer.new()
		sub_row.add_theme_constant_override(&"separation", 3)
		mid.add_child(sub_row)

		if not alive:
			var mem_ic := _W.tex_rect(
				sub_row,
				_resolve_icon("badge_memorial_tablet"),
				Vector2(11, 11),
				TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
				"FallenBadge"
			)
			mem_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mem_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var sub_lbl := Label.new()
		sub_lbl.name = "SpotlightSubtitle_" + pid
		sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_lbl.clip_text = true
		sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		sub_lbl.add_theme_font_size_override(&"font_size", 10)
		var sub_tip_summary: String = drama_or_goal if drama_or_goal != "" else place_name
		if alive:
			var loc_parts: PackedStringArray = PackedStringArray()
			if realm_txt != "":
				loc_parts.append(realm_txt)
			if sect_name != "":
				loc_parts.append(sect_name)
			elif place_name != "":
				loc_parts.append(place_name)
			sub_lbl.text = " · ".join(loc_parts)
			sub_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
			TooltipLayer.set_tip(
				sub_lbl,
				{
					"id": "spotlight_sub_" + pid,
					"title": nm,
					"fact": realm_full,
					"summary": sub_tip_summary,
				}
			)
		else:
			var fallen_txt: String = _t("ui.observer.fallen", {}, "Fallen")
			sub_lbl.text = ("%s · %s" % [fallen_txt, place_name]) if place_name != "" else fallen_txt
			sub_lbl.add_theme_color_override(&"font_color", Color("#F07278"))
			TooltipLayer.set_tip(
				sub_lbl,
				{
					"id": "spotlight_sub_" + pid,
					"title": nm,
					"fact": realm_full if realm_full != "" else fallen_txt,
					"summary": sub_lbl.text,
				}
			)
		sub_row.add_child(sub_lbl)

		# Row 3: 1-line live Goal / Active Drama micro-line (always on 1080p & 720p peek when non-empty)
		if alive and drama_or_goal != "" and not compact_two_col:
			var goal_lbl := Label.new()
			goal_lbl.name = "SpotlightGoal_" + pid
			goal_lbl.text = drama_or_goal
			goal_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			goal_lbl.clip_text = true
			goal_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			goal_lbl.add_theme_font_size_override(&"font_size", 10)
			goal_lbl.add_theme_color_override(&"font_color", GOAL_GOLD)
			mid.add_child(goal_lbl)

		# Compact action buttons column
		var act_box: BoxContainer = VBoxContainer.new() if showing_suggested else HBoxContainer.new()
		act_box.add_theme_constant_override(&"separation", 2)
		act_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(act_box)

		if showing_suggested:
			var pin_btn := Button.new()
			pin_btn.name = "BtnPinSuggested_" + pid
			pin_btn.text = ""
			pin_btn.focus_mode = Control.FOCUS_ALL
			pin_btn.custom_minimum_size = Vector2(btn_px, btn_px)
			pin_btn.icon = _resolve_icon("badge_watch_star")
			pin_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			_style_small_btn(pin_btn, true, 3.0)
			pin_btn.accessibility_name = _t(
				"ui.observer_pulse.spotlight_pin_tip", {"name": nm}, "Pin {name} to Watchlist"
			)
			TooltipLayer.set_tip(
				pin_btn,
				_t("ui.observer_pulse.spotlight_pin_tip", {"name": nm}, "Pin {name} to Watchlist")
			)
			pin_btn.pressed.connect(func() -> void: watch_requested.emit(pid))
			act_box.add_child(pin_btn)

		if alive:
			var follow_btn := Button.new()
			follow_btn.name = "BtnFollow_" + pid
			follow_btn.text = ""
			follow_btn.focus_mode = Control.FOCUS_ALL
			follow_btn.custom_minimum_size = Vector2(btn_px, btn_px)
			follow_btn.icon = _resolve_icon("badge_observer_eye")
			follow_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			_style_small_btn(follow_btn, is_followed, 3.0)
			follow_btn.accessibility_name = (
				_t("ui.observer.stop_follow_a11y", {"name": nm}, "Stop following {name}")
				if is_followed
				else _t("ui.observer.follow_a11y", {"name": nm}, "Follow {name}")
			)
			TooltipLayer.set_tip(
				follow_btn,
				_t("ui.observer.stop_follow_tip", {"name": nm}, "Stop following {name}")
				if is_followed
				else _t("ui.observer.follow_tip", {"name": nm}, "Follow {name} on the map")
			)
			follow_btn.pressed.connect(
				func() -> void:
					if not showing_suggested:
						_focused_pid = pid
					follow_toggled.emit(pid)
			)
			act_box.add_child(follow_btn)
		else:
			# Fallen NPC: Locate last known place + Inspect Biography
			if place_id != "":
				var loc_btn := Button.new()
				loc_btn.name = "BtnLastPlace_" + pid
				loc_btn.text = ""
				loc_btn.focus_mode = Control.FOCUS_ALL
				loc_btn.custom_minimum_size = Vector2(btn_px, btn_px)
				loc_btn.icon = _resolve_icon("badge_observer_eye")
				loc_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				_style_small_btn(loc_btn, false, 3.0)
				loc_btn.accessibility_name = _t(
					"ui.observer.locate_last_place_a11y", {"name": nm}, "Locate {name}'s last known place"
				)
				TooltipLayer.set_tip(
					loc_btn,
					_t(
						"ui.observer.locate_last_place_tip",
						{"place": place_name if place_name != "" else place_id},
						"View last known place: {place}"
					)
				)
				loc_btn.pressed.connect(func() -> void: locate_requested.emit(pid, place_id))
				act_box.add_child(loc_btn)

			var bio_btn := Button.new()
			bio_btn.name = "BtnInspectBio_" + pid
			bio_btn.text = ""
			bio_btn.focus_mode = Control.FOCUS_ALL
			bio_btn.custom_minimum_size = Vector2(btn_px, btn_px)
			bio_btn.icon = _resolve_icon("badge_biography_scroll")
			bio_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			_style_small_btn(bio_btn, false, 3.0)
			bio_btn.accessibility_name = _t("ui.observer.inspect_bio_a11y", {"name": nm}, "Inspect {name}'s biography")
			TooltipLayer.set_tip(
				bio_btn, _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography")
			)
			bio_btn.pressed.connect(func() -> void: inspect_requested.emit(pid))
			act_box.add_child(bio_btn)

			var linked_pid: String = str(e.get("linked_pid", "")).strip_edges()
			if linked_pid != "":
				var linked_nm: String = str(e.get("linked_name", linked_pid))
				var link_btn := Button.new()
				link_btn.name = "BtnFollowLinked_" + pid
				link_btn.text = ""
				link_btn.focus_mode = Control.FOCUS_ALL
				link_btn.custom_minimum_size = Vector2(btn_px, btn_px)
				link_btn.icon = _resolve_icon("badge_watch_star")
				link_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				_style_small_btn(link_btn, false, 3.0)
				TooltipLayer.set_tip(
					link_btn,
					_t("ui.observer.follow_linked_tip", {"name": linked_nm}, "Follow linked life: {name}")
				)
				link_btn.pressed.connect(func() -> void: follow_toggled.emit(linked_pid))
				act_box.add_child(link_btn)

	_sync_compact_bounds()
