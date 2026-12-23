extends RefCounted
## Compact UI presentation helpers kept outside large grandfathered scripts so `check_file_sizes.py`
## stays at 0 violations:
## - Side-by-side Storyteller Preset comparison cards for `GameMenu` New Game (`p4-14`).
## - Legacy VI save-row date localization (`SaveMetaBadges`).
## - Localized Realm & Sect badges for `CharacterWindow` HeaderMeta / Biography v2 (`p4-12`).

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

const _PRESET_METRICS := {
	"peaceful_dao": {
		"en_name": "Peaceful Dao",
		"vi_name": "Đạo An Bình",
		"war": "0.5×",
		"calamities": "0.5×",
		"en_rhythm": "Calm",
		"vi_rhythm": "Êm ả",
	},
	"standard": {
		"en_name": "Standard",
		"vi_name": "Chuẩn Mực",
		"war": "1.0×",
		"calamities": "1.0×",
		"en_rhythm": "Steady",
		"vi_rhythm": "Ổn định",
	},
	"turbulent_jianghu": {
		"en_name": "Turbulent Jianghu",
		"vi_name": "Giang Hồ Biến Động",
		"war": "1.45×",
		"calamities": "1.45×",
		"en_rhythm": "Volatile",
		"vi_rhythm": "Biến động",
	},
	"cataclysmic_chaos": {
		"en_name": "Cataclysmic Chaos",
		"vi_name": "Đại Kiếp Hỗn Loạn",
		"war": "2.0×",
		"calamities": "2.4×",
		"en_rhythm": "Relentless",
		"vi_rhythm": "Dữ dội",
	},
}

const _ORDERED_IDS: Array[String] = [
	"peaceful_dao",
	"standard",
	"turbulent_jianghu",
	"cataclysmic_chaos",
]

const _VI_SEASON_MAP := {
	"Xuân": "Spring",
	"Hạ": "Summer",
	"Thu": "Autumn",
	"Đông": "Winter",
}


static func _is_vi(loc_obj: Object) -> bool:
	if loc_obj != null and loc_obj.has_method(&"active_locale"):
		return str(loc_obj.call(&"active_locale")).strip_edges().to_lower().begins_with("vi")
	return TranslationServer.get_locale().strip_edges().to_lower().begins_with("vi")


## Converts legacy VI save-row date text (e.g. `"Thiên Nguyên lịch năm 1200, Xuân"`) to EN when
## EN locale is active, leaving VI and already-localized strings untouched.
static func format_legacy_save_date(raw: String, loc_obj: Object) -> String:
	var s: String = raw.strip_edges()
	if s == "" or not Loc.is_en_locale(loc_obj):
		return s
	if s.contains("Thiên Nguyên lịch năm "):
		s = s.replace("Thiên Nguyên lịch năm ", "Year ")
	for vi_s in _VI_SEASON_MAP:
		if s.ends_with(", " + vi_s):
			s = s.substr(0, s.length() - vi_s.length()) + str(_VI_SEASON_MAP[vi_s])
		elif s.contains(" " + vi_s):
			s = s.replace(" " + vi_s, " " + str(_VI_SEASON_MAP[vi_s]))
	return s


## Builds a 2×2 side-by-side Storyteller Preset comparison card grid under `parent`.
## Clicking a card invokes `on_pick.call(preset_id)`. Returns `{preset_id: Button}` for syncing.
static func build_storyteller_preset_cards(
	parent: Control,
	selected_id: String,
	busy: bool,
	compact: bool,
	loc_obj: Object,
	on_pick: Callable
) -> Dictionary:
	var grid := GridContainer.new()
	grid.name = "ObserverStorytellerCards"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 6)
	parent.add_child(grid)

	var is_vi: bool = _is_vi(loc_obj)
	var lbl_war: String = "Chiến sự" if is_vi else "War"
	var lbl_cal: String = "Tai kiếp" if is_vi else "Calamities"
	var lbl_era: String = "Nhịp kỷ" if is_vi else "Era"
	var btns: Dictionary = {}

	for pid in _ORDERED_IDS:
		var m: Dictionary = _PRESET_METRICS[pid] as Dictionary
		var active: bool = pid == selected_id
		var card := Button.new()
		card.name = "PresetCard_" + pid
		card.toggle_mode = true
		card.button_pressed = active
		card.disabled = busy
		card.focus_mode = Control.FOCUS_ALL
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0.0, 52.0 if compact else 60.0)
		card.text = ""
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 8.0
		col.offset_right = -8.0
		col.offset_top = 4.0
		col.offset_bottom = -4.0
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override(&"separation", 2)
		card.add_child(col)

		var title_l := Label.new()
		title_l.text = str(m["vi_name"] if is_vi else m["en_name"])
		title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_l.clip_text = true
		title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_l.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		title_l.add_theme_color_override(&"font_color", Illustrated.INK if not active else Color("#2B170A"))
		col.add_child(title_l)

		var stats_row := HBoxContainer.new()
		stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stats_row.add_theme_constant_override(&"separation", 6)
		col.add_child(stats_row)
		for pair in [
			["%s %s" % [lbl_war, str(m["war"])], Color("#7A281A")],
			["%s %s" % [lbl_cal, str(m["calamities"])], Color("#5E4014")],
			["%s: %s" % [lbl_era, str(m["vi_rhythm"] if is_vi else m["en_rhythm"])], Color("#1E4E5F")],
		]:
			var sl := Label.new()
			sl.text = str(pair[0])
			sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sl.add_theme_font_size_override(&"font_size", 9 if compact else 10)
			sl.add_theme_color_override(&"font_color", pair[1] as Color)
			stats_row.add_child(sl)

		card.accessibility_name = "%s — %s %s, %s %s, %s: %s" % [
			title_l.text,
			lbl_war, str(m["war"]),
			lbl_cal, str(m["calamities"]),
			lbl_era, str(m["vi_rhythm"] if is_vi else m["en_rhythm"]),
		]
		apply_preset_card_style(card, active)
		var cap_pid: String = pid
		card.pressed.connect(func() -> void: on_pick.call(cap_pid))
		grid.add_child(card)
		btns[pid] = card
	return btns


## Updates active brass/parchment styling on a Storyteller Preset comparison card button.
static func apply_preset_card_style(card: Button, active: bool) -> void:
	if card == null or not is_instance_valid(card):
		return
	card.set_pressed_no_signal(active)
	var bg: Color = Color("#EFE2BE") if active else Color("#E3D4AE")
	var rim: Color = Illustrated.BRASS if active else Color(Illustrated.SEPIA, 0.72)
	var bw: int = 2 if active else 1
	var norm: StyleBoxFlat = _UI.sb(bg, rim, bw, 3, 6.0, 4.0)
	var hov: StyleBoxFlat = _UI.sb_dup(norm, Color("#F5EBD0"), Illustrated.BRASS, 2)
	var prs: StyleBoxFlat = _UI.sb_dup(norm, Color("#D9C79B"), Illustrated.BRASS, 2)
	card.add_theme_stylebox_override(&"normal", norm)
	card.add_theme_stylebox_override(&"hover", hov)
	card.add_theme_stylebox_override(&"pressed", prs)
	card.add_theme_stylebox_override(&"hover_pressed", hov)


## Appends concise localized Realm and Sect badges into `CharacterWindow`'s `HeaderMeta` bar (`p4-12`).
static func append_bio_header_realm_sect(
	nums: HBoxContainer, v: Dictionary, compact: bool, loc_obj: Object
) -> void:
	if nums == null or v.is_empty():
		return
	var is_vi: bool = _is_vi(loc_obj)
	var realm_raw: String = str(v.get("realm_label", "")).strip_edges()
	var realm_txt: String = Loc.en_realm(realm_raw, loc_obj).strip_edges()
	var sect_txt: String = str(v.get("sect", v.get("sect_name", ""))).strip_edges()
	if sect_txt == "" and v.get("person") is Dictionary:
		sect_txt = str((v["person"] as Dictionary).get("sect_name", (v["person"] as Dictionary).get("sect", ""))).strip_edges()
	if sect_txt == "":
		sect_txt = "Tán tu" if is_vi else "Loose Cultivator"
	var fs: int = 12 if compact else 13
	if realm_txt != "":
		var r_grp := _UI.hbox(nums, 4, "HeaderRealmGroup", true)
		r_grp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var r_tex: Texture2D = UiSymbols.realm_tex(int(v.get("realm_index", -1)))
		if r_tex != null:
			var ric: TextureRect = _UI.tex_rect(
				r_grp, r_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderRealmIcon"
			)
			ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rl := Label.new()
		rl.name = "HeaderRealmLabel"
		rl.text = realm_txt
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rl.add_theme_font_size_override(&"font_size", fs)
		rl.add_theme_color_override(&"font_color", Illustrated.GILT)
		r_grp.add_child(rl)
	var s_grp := _UI.hbox(nums, 4, "HeaderSectGroup", true)
	s_grp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var s_tex: Texture2D = UiSymbols.tex("win_sect")
	if s_tex != null:
		var sic: TextureRect = _UI.tex_rect(
			s_grp, s_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderSectIcon"
		)
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sl := Label.new()
	sl.name = "HeaderSectLabel"
	sl.text = sect_txt
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.add_theme_font_size_override(&"font_size", fs)
	sl.add_theme_color_override(&"font_color", Illustrated.INK)
	s_grp.add_child(sl)


## Wires `ObserverStorytellerPreset` OptionButton and the 2×2 comparison cards together bidirectionally.
static func wire_storyteller_preset_ui(
	wrap: Control, st_opt: OptionButton, st_desc_lbl: Label, selected_id: String, busy: bool, compact: bool, loc_obj: Object, desc_fn: Callable, on_change: Callable
) -> void:
	var btns: Dictionary = {}
	var built: Dictionary = build_storyteller_preset_cards(wrap, selected_id, busy, compact, loc_obj, func(picked: String) -> void:
		on_change.call(picked)
		st_desc_lbl.text = str(desc_fn.call(picked))
		for ii in st_opt.item_count:
			if str(st_opt.get_item_metadata(ii)) == picked: st_opt.select(ii)
		for pk in btns: apply_preset_card_style(btns[pk] as Button, str(pk) == picked)
	)
	btns.merge(built)
	st_opt.item_selected.connect(func(idx: int) -> void:
		var chosen: String = str(st_opt.get_item_metadata(idx)).strip_edges().to_lower()
		on_change.call(chosen)
		st_desc_lbl.text = str(desc_fn.call(chosen))
		for pk2 in btns: apply_preset_card_style(btns[pk2] as Button, str(pk2) == chosen)
	)


## Formats a narrow-spread chart band (`hi - lo < 150.0`) with exact comma-grouped integers
## (or 2-decimal precision for fractional series) so `4,950–5,050` never collapses to `"5.0k–5.0k"`.
static func fmt_precise_val(val: float, loc_obj_or_code: Variant = "en") -> String:
	var code: String = str(loc_obj_or_code).strip_edges().to_lower()
	var is_vi: bool = code.begins_with("vi")
	var sep: String = "." if is_vi else ","
	var dec_sep: String = "," if is_vi else "."
	if is_equal_approx(val, roundf(val)):
		var neg: bool = int(roundf(val)) < 0
		var digits: String = str(absi(int(roundf(val))))
		var out: String = ""
		for i in digits.length():
			if i > 0 and (digits.length() - i) % 3 == 0:
				out += sep
			out += digits[i]
		return ("-" + out) if neg else out
	var parts: PackedStringArray = ("%.2f" % val).split(".")
	var iv: int = int(parts[0])
	var neg_f: bool = val < 0.0
	var dig_f: String = str(absi(iv))
	var out_f: String = ""
	for i in dig_f.length():
		if i > 0 and (dig_f.length() - i) % 3 == 0:
			out_f += sep
		out_f += dig_f[i]
	return ("-" if neg_f else "") + out_f + dec_sep + parts[1]

