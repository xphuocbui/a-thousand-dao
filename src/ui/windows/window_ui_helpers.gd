class_name WindowUiHelpers
extends RefCounted
## Shared widget, StyleBox, chrome, focus, Great Project, and accessibility builders for `src/ui/windows/**`.
## Pure presentation utilities — zero gameplay state, zero session/WorldDB access (ADR-0006),
## and all tooltips route exclusively through [TooltipLayer] (ADR-0005).

const ROSEWOOD_DARK := Color("#1A0F0A")
const ROSEWOOD_BG := Color("#2A1A12")
const META_ENTRANCE_TWEEN := &"_entrance_fade_tween"
const ENTRANCE_FADE_MIN_SEC := 0.12
const ENTRANCE_FADE_DEFAULT_SEC := 0.14
const ENTRANCE_FADE_MAX_SEC := 0.16
## Forces all entrance/resume UI fades to settle instantaneously (used by screenshot/capture harnesses).
static var force_instant_motion: bool = false


## Creates a [StyleBoxFlat] with fill [param bg], optional [param border]/[param bw], corner radius [param rad],
## content margins ([param pad_x] horizontal, [param pad_y] vertical; pad_y < 0 uses pad_x on all sides), and shadow.
static func sb(
	bg: Color,
	border: Color = Color.TRANSPARENT,
	bw: int = 0,
	rad: int = 0,
	pad_x: float = -1.0,
	pad_y: float = -1.0,
	shadow: int = 0,
	shadow_col: Color = Color(0.08, 0.05, 0.03, 0.14)
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	elif border != Color.TRANSPARENT:
		s.border_color = border
	if rad > 0:
		s.set_corner_radius_all(rad)
	if pad_x >= 0.0 and pad_y < 0.0:
		s.set_content_margin_all(pad_x)
	elif pad_x >= 0.0 and pad_y >= 0.0:
		s.content_margin_left = pad_x
		s.content_margin_right = pad_x
		s.content_margin_top = pad_y
		s.content_margin_bottom = pad_y
	if shadow > 0:
		s.shadow_size = shadow
		s.shadow_color = shadow_col
	return s


## Duplicates [param base] with updated [param bg], optional [param border], and optional border width [param bw].
static func sb_dup(base: StyleBoxFlat, bg: Color, border: Variant = null, bw: int = -1) -> StyleBoxFlat:
	var s := base.duplicate() as StyleBoxFlat
	s.bg_color = bg
	if border is Color:
		s.border_color = border
	if bw >= 0:
		s.set_border_width_all(bw)
	return s


## Applies normal/hover/pressed/disabled/focus styleboxes and font color/size overrides to [param b].
## [param cols] keys: "all", "c", "h", "f", "p", "hp", "d".
static func apply_btn_styles(
	b: Button,
	norm: StyleBox,
	hov: StyleBox,
	prs: StyleBox,
	dis: StyleBox = null,
	ring: bool = true,
	cols: Dictionary = {},
	font_sz: int = 0,
	hov_prs: StyleBox = null
) -> void:
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", hov_prs if hov_prs != null else prs)
	if dis != null:
		b.add_theme_stylebox_override(&"disabled", dis)
	if ring:
		b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	if cols.has("all"):
		var c: Color = cols["all"]
		for k in [
			&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"
		]:
			b.add_theme_color_override(k, c)
	const COL_MAP := {
		"c": &"font_color",
		"h": &"font_hover_color",
		"f": &"font_focus_color",
		"p": &"font_pressed_color",
		"hp": &"font_hover_pressed_color",
		"d": &"font_disabled_color"
	}
	for k in COL_MAP:
		if cols.has(k):
			b.add_theme_color_override(COL_MAP[k], cols[k])
	if font_sz > 0:
		b.add_theme_font_size_override(&"font_size", font_sz)


## Styles a [VScrollBar] with an antique-brass thumb over a recessed track.
static func style_scrollbar(
	bar: VScrollBar,
	track_bg: Color = Color(0.16, 0.10, 0.07, 0.22),
	track_border: Color = Color(Illustrated.GILT, 0.38),
	thumb: Color = Color("#9E7C40"),
	thumb_hi: Color = Illustrated.BRASS,
	thumb_down: Color = Color("#7D602E"),
	thumb_border: Color = Illustrated.BRASS,
	hi_border: Color = Color("#E6C882")
) -> void:
	if bar == null:
		return
	var track := sb(track_bg, track_border, 1, 4, 4.0, 2.0)
	var grab := sb(thumb, thumb_border, 1, 3, 4.0)
	bar.add_theme_stylebox_override(&"scroll", track)
	bar.add_theme_stylebox_override(&"scroll_focus", track)
	bar.add_theme_stylebox_override(&"grabber", grab)
	bar.add_theme_stylebox_override(&"grabber_highlight", sb_dup(grab, thumb_hi, hi_border))
	bar.add_theme_stylebox_override(&"grabber_pressed", sb_dup(grab, thumb_down, thumb_border))


## Styles header chrome icon buttons (<, >, ×) as uniform carved rosewood and antique-brass controls.
static func style_chrome_btn(b: Button, min_sz: Vector2 = Vector2(30, 30), with_disabled: bool = true) -> void:
	b.custom_minimum_size = min_sz
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var norm := sb(ROSEWOOD_BG, Illustrated.BRASS, 1, 3, 4.0, 2.0, 1, Color(0.06, 0.03, 0.02, 0.35))
	var hov := sb_dup(norm, Color("#3B251A"), Color("#E6C882"))
	var prs := sb_dup(norm, Color("#1C110B"), Illustrated.BRASS)
	prs.content_margin_top = 3.0
	prs.content_margin_bottom = 1.0
	var dis: StyleBoxFlat = null
	var cols: Dictionary = {
		"c": Illustrated.BONE,
		"h": Color("#F6ECD4"),
		"f": Illustrated.BONE,
		"p": Illustrated.BRASS,
		"hp": Illustrated.BRASS
	}
	if with_disabled:
		dis = sb_dup(norm, Color("#241710"), Illustrated.SEPIA)
		dis.shadow_size = 0
		cols["d"] = Color("#9E8E72")
	apply_btn_styles(b, norm, hov, prs, dis, true, cols)


## Styles a carved rosewood toggle tab button (used in CharacterWindow and ProvinceWindow).
static func style_tab_toggle(b: Button, is_compact: bool = false) -> void:
	if b != null and not b.has_meta(&"ui_audio_cue"):
		b.set_meta(&"ui_audio_cue", "tab_switch")
	var norm := sb(
		Color("#24160F"), Illustrated.BRASS_DIM, 1, 3, 8.0 if is_compact else 11.0, 3.0 if is_compact else 5.0
	)
	var prs := sb_dup(norm, Color("#422819"), Illustrated.BRASS, 2)
	apply_btn_styles(
		b,
		norm,
		sb_dup(norm, Color("#362116"), Color("#DFB967")),
		prs,
		null,
		true,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF3D0"),
			"f": Color("#FFF3D0"),
			"p": Color("#FFF5D6"),
			"hp": Color("#FFF5D6")
		},
		0,
		sb_dup(prs, Color("#4C2F1E"))
	)


## Styles a rosewood active/inactive tab or filter chip button (RankingsWindow / InventoryWindow).
static func style_tab_active(
	b: Button, active: bool, pad_x: float = 10.0, pad_y: float = 4.0, ring: bool = false
) -> void:
	if b != null and not b.has_meta(&"ui_audio_cue"):
		b.set_meta(&"ui_audio_cue", "tab_switch")
	var norm := sb(
		Color("#3A2416") if active else Color("#24160F"),
		Illustrated.BRASS if active else Color(Illustrated.BRASS_DIM, 0.65),
		2 if active else 1,
		3,
		pad_x,
		pad_y
	)
	var hov := sb_dup(norm, Color("#472C1B") if active else Color("#332015"), Illustrated.BRASS)
	var prs := sb_dup(
		norm,
		Color("#3A2416") if active else ROSEWOOD_BG,
		Illustrated.BRASS if active else Color(Illustrated.BRASS_DIM, 0.85)
	)
	var fg: Color = Color("#F6E2B3") if active else Illustrated.BONE
	apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		null,
		ring,
		{"c": fg, "h": Color("#FFF0CC"), "f": fg, "p": fg, "hp": Color("#FFF0CC")},
		0,
		hov
	)


## Locks [param lbl] typography to its host [param surface] (`&"paper"` or `&"wood"`, R-1) so parchment labels always
## render in dark ink (`Illustrated.INK` / `Illustrated.GILT` / `RosewoodTheme.semantic_*_paper()`) and rosewood labels
## render in warm bone/brass (`Illustrated.BONE` / `Illustrated.BRASS` / `RosewoodTheme.semantic_*_wood()`).
## Optional [param tone] accepts `&"good"`, `&"bad"`, or `&"warn"`.
static func apply_surface_ink(
	lbl: Label, surface: StringName = &"paper", muted: bool = false, tone: StringName = &""
) -> void:
	if lbl == null:
		return
	var is_wood: bool = surface == &"wood"
	lbl.theme_type_variation = (
		(&"WoodRowLabel" if muted else &"WoodLabel") if is_wood else (&"RowLabel" if muted else &"")
	)
	var col: Color
	match tone:
		&"good":
			col = RosewoodTheme.semantic_good_wood() if is_wood else RosewoodTheme.semantic_good_paper()
		&"bad":
			col = RosewoodTheme.semantic_bad_wood() if is_wood else RosewoodTheme.semantic_bad_paper()
		&"warn":
			col = RosewoodTheme.semantic_warn_wood() if is_wood else RosewoodTheme.semantic_warn_paper()
		_:
			if is_wood:
				col = Illustrated.BRASS if muted else Illustrated.BONE
			else:
				col = Illustrated.GILT if muted else Illustrated.INK
	lbl.add_theme_color_override(&"font_color", col)
	lbl.set_meta(&"ui_surface", &"wood" if is_wood else &"paper")


## Creates a surface-locked header metadata [HBoxContainer] (`R-1`: zero ghost bone-on-parchment text).
## Plain [Label] and [RichTextLabel] children entering the bar automatically inherit `&"paper"` dark-ink or `&"wood"`
## bone-ink tokens, while explicit semantic colors (such as `RosewoodTheme.semantic_bad_paper()`) are preserved.
static func header_meta_bar(parent: Control, surface: StringName = &"paper") -> HBoxContainer:
	var surf: StringName = &"wood" if surface == &"wood" else &"paper"
	var bar := HBoxContainer.new()
	bar.name = "HeaderMetaBar"
	bar.add_theme_constant_override(&"separation", 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.set_meta(&"ui_surface", surf)
	bar.child_entered_tree.connect(WindowUiHelpers._on_header_meta_child.bind(surf))
	if parent != null:
		parent.add_child(bar)
	return bar


static func _on_header_meta_child(node: Node, surf: StringName) -> void:
	var is_wood: bool = surf == &"wood"
	if node is Label:
		var l := node as Label
		var has_col: bool = l.has_theme_color_override(&"font_color")
		var cur_col: Color = l.get_theme_color(&"font_color") if has_col else Color.TRANSPARENT
		var is_ghost_on_paper: bool = (
			not is_wood
			and (
				l.theme_type_variation in [&"WoodLabel", &"WoodRowLabel", &"WoodHeading"]
				or (has_col and cur_col.get_luminance() > 0.55)
			)
		)
		var is_dark_on_wood: bool = is_wood and has_col and cur_col.get_luminance() < 0.12
		if not has_col or is_ghost_on_paper or is_dark_on_wood:
			var is_muted: bool = l.theme_type_variation in [&"RowLabel", &"WoodRowLabel"]
			apply_surface_ink(l, surf, is_muted)
	elif node is RichTextLabel:
		var rt := node as RichTextLabel
		var has_rcol: bool = rt.has_theme_color_override(&"default_color")
		var rcol: Color = rt.get_theme_color(&"default_color") if has_rcol else Color.TRANSPARENT
		var ghost_rt: bool = not is_wood and (
			rt.theme_type_variation == &"WoodRichText" or (has_rcol and rcol.get_luminance() > 0.55)
		)
		if not has_rcol or ghost_rt:
			rt.theme_type_variation = &"WoodRichText" if is_wood else &"PaperRichText"
			rt.add_theme_color_override(&"default_color", Illustrated.BONE if is_wood else Illustrated.INK)


## Styles a window tab [Button] per the R-3 Single Tab-Bar SSOT: visibly lifted burnished rosewood (`#4D301C`) with
## 2 px bright gilt-brass (`#E8C166`) top and bottom accent borders and crisp ivory text (`#FFF4D8`) when [param active],
## or deep recessed rosewood (`#24160F`) with `#7A5E36` 1 px rim and `#C9B896` bone text when inactive.
## Zero cinnabar (`#84191B`) and zero frameless parchment `TextButton` tabs.
static func style_active_tab(btn: Button, active: bool, compact: bool = false) -> void:
	if btn == null:
		return
	if not btn.has_meta(&"ui_audio_cue"):
		btn.set_meta(&"ui_audio_cue", "tab_switch")
	btn.theme_type_variation = &""
	var pad_x: float = 8.0 if compact else 11.0
	var pad_y: float = 3.0 if compact else 5.0
	var norm: StyleBoxFlat
	var hov: StyleBoxFlat
	var prs: StyleBoxFlat
	var dis := sb(Color("#1D130D"), Color("#5A452A"), 1, 3, pad_x, pad_y)
	var cols: Dictionary
	if active:
		norm = sb(Color("#4D301C"), Color("#E8C166"), 1, 3, pad_x, pad_y, 1, Color(0.06, 0.03, 0.01, 0.35))
		norm.border_width_top = 2
		norm.border_width_bottom = 2
		hov = sb_dup(norm, Color("#5C3A22"), Color("#F5D684"))
		hov.border_width_top = 2
		hov.border_width_bottom = 2
		prs = sb_dup(norm, Color("#422817"), Color("#E8C166"))
		prs.border_width_top = 2
		prs.border_width_bottom = 2
		cols = {
			"c": Color("#FFF4D8"),
			"h": Color("#FFF9E8"),
			"f": Color("#FFF4D8"),
			"p": Color("#FFF9E8"),
			"hp": Color("#FFF9E8"),
			"d": Color("#9E8E72"),
		}
		btn.add_theme_color_override(&"font_outline_color", ROSEWOOD_DARK)
		btn.add_theme_constant_override(&"outline_size", 1)
	else:
		norm = sb(Color("#24160F"), Color("#7A5E36"), 1, 3, pad_x, pad_y)
		hov = sb_dup(norm, Color("#352116"), Illustrated.BRASS)
		prs = sb_dup(norm, ROSEWOOD_BG, Illustrated.BRASS)
		cols = {
			"c": Color("#C9B896"),
			"h": Color("#F0E2C4"),
			"f": Color("#DFCFAF"),
			"p": Color("#FFF4D8"),
			"hp": Color("#FFF4D8"),
			"d": Color("#8E7E64"),
		}
		btn.add_theme_constant_override(&"outline_size", 0)
	btn.set_meta(&"tab_active", active)
	apply_btn_styles(btn, norm, hov, prs, dis, true, cols, 0, hov)


## Builds the canonical R-3 Single Tab-Bar SSOT strip inside [param parent]. Each entry in [param tabs] is a
## [Dictionary] supporting `id` (String), `label` (String), optional `icon` (Texture2D or res:// / UiSymbols id),
## `icon_id` (UiSymbols id), `tip` (TooltipLayer spec), `name` (node name), `disabled` (bool), and `a11y` (String).
## Stores `tab_buttons` (`id -> Button`) and `active_tab` in metadata; invokes [param on_select] with the chosen tab id.
static func tab_strip(
	parent: Control, tabs: Array, active_id: String, on_select: Callable, compact: bool = false
) -> Control:
	var strip := HFlowContainer.new()
	strip.name = "TabStrip"
	strip.add_theme_constant_override(&"h_separation", 4 if compact else 6)
	strip.add_theme_constant_override(&"v_separation", 4)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var btn_map: Dictionary = {}
	strip.set_meta(&"tab_buttons", btn_map)
	strip.set_meta(&"active_tab", active_id)
	strip.set_meta(&"tab_compact", compact)
	var strip_id: int = strip.get_instance_id()
	var font_sz: int = 13 if compact else 14
	var icon_px: int = 16 if compact else 18
	for idx in tabs.size():
		var raw_tab: Variant = tabs[idx]
		if not (raw_tab is Dictionary):
			continue
		var td: Dictionary = raw_tab as Dictionary
		var tid: String = str(td.get("id", td.get("key", str(idx))))
		var tlabel: String = str(td.get("label", td.get("text", td.get("title", tid))))
		var b := Button.new()
		b.name = str(td.get("name", "Tab_" + tid))
		b.text = tlabel
		b.toggle_mode = true
		b.button_pressed = (tid == active_id)
		b.disabled = bool(td.get("disabled", false))
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0.0, 28.0 if compact else 32.0)
		b.add_theme_font_size_override(&"font_size", font_sz)
		var ic_tex: Texture2D = null
		var raw_ic: Variant = td.get("icon", null)
		if raw_ic is Texture2D:
			ic_tex = raw_ic as Texture2D
		elif raw_ic is String and str(raw_ic) != "":
			var s_ic: String = str(raw_ic)
			ic_tex = Illustrated.tex(s_ic) if s_ic.begins_with("res://") else UiSymbols.tex(s_ic)
		elif str(td.get("icon_id", "")) != "":
			ic_tex = UiSymbols.tex(str(td.get("icon_id", "")))
		if ic_tex != null:
			b.icon = ic_tex
			b.add_theme_constant_override(&"icon_max_width", icon_px)
			b.add_theme_constant_override(&"h_separation", 5)
		if td.has("tip") and td["tip"] != null:
			TooltipLayer.set_tip(b, td["tip"])
		b.accessibility_name = str(td.get("a11y", tlabel))
		style_active_tab(b, tid == active_id, compact)
		b.pressed.connect(WindowUiHelpers._on_tab_strip_pressed.bind(strip_id, tid, on_select))
		strip.add_child(b)
		btn_map[tid] = b
	if parent != null:
		parent.add_child(strip)
	return strip


## Updates the active tab styling across all buttons in a strip created by [method tab_strip].
static func set_tab_strip_active(strip: Control, active_id: String) -> void:
	if strip == null or not is_instance_valid(strip) or not strip.has_meta(&"tab_buttons"):
		return
	var compact: bool = bool(strip.get_meta(&"tab_compact", false))
	var btn_map: Dictionary = Dictionary(strip.get_meta(&"tab_buttons", {}))
	strip.set_meta(&"active_tab", active_id)
	for k in btn_map:
		var v: Variant = btn_map[k]
		if v is Button and is_instance_valid(v):
			var b := v as Button
			var is_act: bool = str(k) == active_id
			b.button_pressed = is_act
			style_active_tab(b, is_act, compact)


static func _on_tab_strip_pressed(strip_id: int, tab_id: String, on_select: Callable) -> void:
	var obj: Object = instance_from_id(strip_id)
	if obj is Control:
		set_tab_strip_active(obj as Control, tab_id)
	if on_select.is_valid():
		on_select.call(tab_id)


## Attaches a lightweight 18 px `MOUSE_FILTER_IGNORE` bottom parchment gradient fade to [param sc] that hides
## automatically when content fits without scrolling or once scrolled to the bottom (internal child: zero orphan leaks).
static func add_scroll_fade(sc: ScrollContainer, tint: Color = Color("#E8D9B5")) -> void:
	if sc == null or not is_instance_valid(sc):
		return
	const FADE_H: float = 18.0
	var grad := Gradient.new()
	grad.set_color(0, Color(tint.r, tint.g, tint.b, 0.0))
	grad.set_color(1, Color(tint.r, tint.g, tint.b, 0.90))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 4
	tex.height = int(FADE_H)
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)

	if sc.has_meta(&"_scroll_fade_overlay"):
		var existing: Variant = sc.get_meta(&"_scroll_fade_overlay")
		if existing is TextureRect and is_instance_valid(existing):
			(existing as TextureRect).texture = tex
			sync_scroll_fade(sc)
			return

	var fade := TextureRect.new()
	fade.name = "ScrollFadeOverlay"
	fade.texture = tex
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.visible = false
	sc.add_child(fade, false, Node.INTERNAL_MODE_BACK)
	sc.set_meta(&"_scroll_fade_overlay", fade)

	var sc_id: int = sc.get_instance_id()
	var fade_id: int = fade.get_instance_id()
	var sync_cb: Callable = WindowUiHelpers._sync_scroll_fade_by_id.bind(sc_id, fade_id)
	sc.set_meta(&"_scroll_fade_sync", sync_cb)
	sc.resized.connect(sync_cb)
	sc.sort_children.connect(sync_cb)
	var vbar_init: VScrollBar = sc.get_v_scroll_bar()
	if vbar_init != null:
		vbar_init.value_changed.connect(WindowUiHelpers._on_scroll_fade_vbar_changed.bind(sc_id, fade_id))
		vbar_init.changed.connect(sync_cb)
	sync_cb.call_deferred()


static func _on_scroll_fade_vbar_changed(_v: float, sc_id: int, fade_id: int) -> void:
	_sync_scroll_fade_by_id(sc_id, fade_id)


static func _sync_scroll_fade_by_id(sc_id: int, fade_id: int) -> void:
	const FADE_H: float = 18.0
	var sc_obj: Object = instance_from_id(sc_id)
	var fade_obj: Object = instance_from_id(fade_id)
	if not (sc_obj is ScrollContainer) or not (fade_obj is TextureRect):
		return
	var sc := sc_obj as ScrollContainer
	var fade := fade_obj as TextureRect
	var sz: Vector2 = sc.size
	if sz.x <= 2.0 or sz.y <= FADE_H + 4.0:
		fade.visible = false
		return
	var vbar: VScrollBar = sc.get_v_scroll_bar()
	if vbar == null:
		fade.visible = false
		return
	var scrollable: float = vbar.max_value - vbar.page
	var has_more: bool = vbar.visible and scrollable > 2.0 and vbar.value < scrollable - 2.0
	if not has_more:
		fade.visible = false
		return
	var vbar_w: float = vbar.size.x if vbar.visible else 0.0
	var w: float = maxf(0.0, sz.x - vbar_w)
	if w <= 2.0:
		fade.visible = false
		return
	fade.position = Vector2(0.0, sz.y - FADE_H)
	fade.size = Vector2(w, FADE_H)
	fade.visible = true


## Refreshes the visibility and geometry of the bottom scroll-fade overlay attached by [method add_scroll_fade].
## Accepts [Variant] (a [ScrollContainer] or [int] instance ID) so deferred calls whose target was freed
## before flush never fail typed parameter conversion.
static func sync_scroll_fade(sc_v: Variant) -> void:
	var obj: Variant = instance_from_id(sc_v as int) if sc_v is int else sc_v
	if obj == null or not is_instance_valid(obj) or not (obj is ScrollContainer):
		return
	var sc := obj as ScrollContainer
	if not sc.has_meta(&"_scroll_fade_sync"):
		return
	var cb: Variant = sc.get_meta(&"_scroll_fade_sync")
	if cb is Callable and (cb as Callable).is_valid():
		(cb as Callable).call_deferred()


## Styles a carved rosewood action/tab button (MarketWindow / BarterWindow / AuctionHouse).
static func style_wood_btn(b: Button, active: bool) -> void:
	var norm := sb(
		Color("#3A2416") if active else ROSEWOOD_BG,
		Illustrated.BRASS if active else Illustrated.BRASS_DIM,
		2 if active else 1,
		3,
		10.0,
		4.0
	)
	apply_btn_styles(
		b,
		norm,
		sb_dup(norm, Color("#472C1B") if active else Color("#382318"), Illustrated.BRASS),
		sb_dup(norm, Color("#24160E")),
		sb_dup(norm, Color("#2B1F18"), Illustrated.SEPIA),
		true,
		{
			"c": Illustrated.BONE,
			"h": Color("#F6ECD4"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"d": Color("#9E8E72")
		}
	)


## Styles a gold primary commit button (AuctionHouse / BarterWindow / MarketWindow).
static func style_gold_btn(b: Button) -> void:
	var norm := sb(Color("#C99E44"), Color("#6E4E14"), 2, 3, 12.0, 4.0)
	apply_btn_styles(
		b,
		norm,
		sb_dup(norm, Color("#DCB25A"), Color("#8C651D")),
		sb_dup(norm, Color("#B58932")),
		sb_dup(norm, Color("#3D2E1E"), Illustrated.SEPIA),
		true,
		{"all": ROSEWOOD_DARK, "d": Color("#B5A58A")}
	)


## Styles a parchment/rosewood filter chip button (RefiningWindow / TalismanScreen).
static func style_chip_btn(b: Button, active: bool, font_sz: int = 14) -> void:
	if b != null and not b.has_meta(&"ui_audio_cue"):
		b.set_meta(&"ui_audio_cue", "tab_switch")
	var norm := sb(
		ROSEWOOD_BG if active else Illustrated.PAPER_TILE,
		Illustrated.BRASS if active else Illustrated.BRASS_DIM,
		2 if active else 1,
		3,
		8.0,
		4.0
	)
	var hov := sb_dup(
		norm,
		norm.bg_color.lightened(0.06) if active else Color("#E9DBB8"),
		Illustrated.BRASS if active else Illustrated.GILT
	)
	apply_btn_styles(
		b, norm, hov, norm, null, true, {"all": Illustrated.BONE if active else Illustrated.INK}, font_sz, hov
	)


## Sets the UI audio cue metadata (`&"ui_audio_cue"`) read by [AudioCueRouter] when [param ctrl] is activated.
static func set_ui_audio_cue(ctrl: Control, cue_id: String) -> void:
	if ctrl == null:
		return
	var clean: String = cue_id.strip_edges()
	if clean == "":
		if ctrl.has_meta(&"ui_audio_cue"):
			ctrl.remove_meta(&"ui_audio_cue")
	else:
		ctrl.set_meta(&"ui_audio_cue", clean)


## Marks [param ctrl] with `&"ui_audio_silent"` so [AudioCueRouter] skips generic button_click playback
## (for example on top-level window openers/closers that play `window_open` or `window_close`).
static func set_ui_audio_silent(ctrl: Control, silent: bool = true) -> void:
	if ctrl == null:
		return
	if silent:
		ctrl.set_meta(&"ui_audio_silent", true)
	elif ctrl.has_meta(&"ui_audio_silent"):
		ctrl.remove_meta(&"ui_audio_silent")


## Applies a compact dictionary of common [Control] properties (`min`, `sfh`, `sfv`, `mf`, `fm`, `a11y`, `tip`,
## `align`, `halign`, `valign`, `clip`, `overrun`, `toggle`, `pressed`, `vis`, `fs`, `fc`, `sb`) and returns [param c].
static func ctl(c: Control, opts: Dictionary) -> Control:
	if opts.has("min"):
		c.custom_minimum_size = opts["min"]
	if opts.has("sfh"):
		c.size_flags_horizontal = opts["sfh"]
	if opts.has("sfv"):
		c.size_flags_vertical = opts["sfv"]
	if opts.has("mf"):
		c.mouse_filter = opts["mf"]
	if opts.has("fm"):
		c.focus_mode = opts["fm"]
	if opts.has("a11y"):
		c.accessibility_name = opts["a11y"]
	if opts.has("tip"):
		TooltipLayer.set_tip(c, opts["tip"])
	if opts.has("align") and c is Button:
		(c as Button).alignment = opts["align"]
	if opts.has("halign") and c is Label:
		(c as Label).horizontal_alignment = opts["halign"]
	if opts.has("valign") and c is Label:
		(c as Label).vertical_alignment = opts["valign"]
	if opts.has("clip"):
		c.set(&"clip_text", opts["clip"])
	if opts.has("overrun"):
		c.set(&"text_overrun_behavior", opts["overrun"])
	if opts.has("toggle") and c is BaseButton:
		(c as BaseButton).toggle_mode = opts["toggle"]
	if opts.has("pressed") and c is BaseButton:
		(c as BaseButton).button_pressed = opts["pressed"]
	if opts.has("vis"):
		c.visible = opts["vis"]
	if opts.has("fs"):
		c.add_theme_font_size_override(&"font_size", opts["fs"])
	if opts.has("fc"):
		c.add_theme_color_override(&"font_color", opts["fc"])
	if opts.has("sb"):
		c.add_theme_stylebox_override(&"panel", opts["sb"])
	return c


## Creates a [VBoxContainer] with optional separation, node name, expand flags, and parent attachment.
static func vbox(
	parent: Control = null, sep: int = -1, node_name: String = "", expand_h: bool = false, expand_v: bool = false
) -> VBoxContainer:
	var c := VBoxContainer.new()
	if node_name != "":
		c.name = node_name
	if sep >= 0:
		c.add_theme_constant_override(&"separation", sep)
	if expand_h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(c)
	return c


## Creates an [HBoxContainer] with optional separation, node name, expand flag, and parent attachment.
static func hbox(
	parent: Control = null, sep: int = -1, node_name: String = "", expand_h: bool = false
) -> HBoxContainer:
	var c := HBoxContainer.new()
	if node_name != "":
		c.name = node_name
	if sep >= 0:
		c.add_theme_constant_override(&"separation", sep)
	if expand_h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(c)
	return c


## Creates an [HFlowContainer] with optional h/v separations, node name, and parent attachment.
static func hflow(parent: Control = null, hsep: int = -1, vsep: int = -1, node_name: String = "") -> HFlowContainer:
	var c := HFlowContainer.new()
	if node_name != "":
		c.name = node_name
	if hsep >= 0:
		c.add_theme_constant_override(&"h_separation", hsep)
	if vsep >= 0:
		c.add_theme_constant_override(&"v_separation", vsep)
	if parent != null:
		parent.add_child(c)
	return c


## Creates a [GridContainer] with [param cols] columns, separations, and optional parent attachment.
static func grid(
	parent: Control = null,
	cols: int = 2,
	hsep: int = -1,
	vsep: int = -1,
	node_name: String = "",
	expand_h: bool = false
) -> GridContainer:
	var g := GridContainer.new()
	if node_name != "":
		g.name = node_name
	g.columns = cols
	if hsep >= 0:
		g.add_theme_constant_override(&"h_separation", hsep)
	if vsep >= 0:
		g.add_theme_constant_override(&"v_separation", vsep)
	if expand_h:
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(g)
	return g


## Creates a [PanelContainer] with optional [param style], node name, expand flags, and parent attachment.
static func panel(
	parent: Control = null,
	style: StyleBox = null,
	node_name: String = "",
	expand_h: bool = false,
	expand_v: bool = false
) -> PanelContainer:
	var p := PanelContainer.new()
	if node_name != "":
		p.name = node_name
	if style != null:
		p.add_theme_stylebox_override(&"panel", style)
	if expand_h:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(p)
	return p


## Creates a styled [PanelContainer] with an inner [VBoxContainer] and returns the inner [VBoxContainer].
static func panel_vbox(
	parent: Control, style: StyleBox, sep: int = -1, node_name: String = "", expand_h: bool = false
) -> VBoxContainer:
	return vbox(panel(parent, style, node_name, expand_h), sep)


## Creates a styled [PanelContainer] with an inner [HBoxContainer] and returns the inner [HBoxContainer].
static func panel_hbox(
	parent: Control, style: StyleBox, sep: int = -1, node_name: String = "", expand_h: bool = false
) -> HBoxContainer:
	return hbox(panel(parent, style, node_name, expand_h), sep)


## Creates a [ScrollContainer] with scroll modes, expand flags, and optional parent attachment.
static func scroll(
	parent: Control = null,
	node_name: String = "",
	h_mode: ScrollContainer.ScrollMode = ScrollContainer.SCROLL_MODE_SHOW_NEVER,
	v_mode: ScrollContainer.ScrollMode = ScrollContainer.SCROLL_MODE_AUTO,
	expand_h: bool = true,
	expand_v: bool = true
) -> ScrollContainer:
	var sc := ScrollContainer.new()
	if node_name != "":
		sc.name = node_name
	sc.horizontal_scroll_mode = h_mode
	sc.vertical_scroll_mode = v_mode
	if expand_h:
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if expand_v:
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(sc)
	return sc


## Creates a thin horizontal [ColorRect] divider rule attached to [param parent].
static func rule(
	parent: Control, col: Color = Color(Illustrated.BRASS_DIM, 0.6), h: float = 1.0, node_name: String = ""
) -> ColorRect:
	var r := ColorRect.new()
	if node_name != "":
		r.name = node_name
	r.color = col
	r.custom_minimum_size = Vector2(0, h)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(r)
	return r


## Creates a [Label] with optional text, font size, color, word-smart autowrap, variation, name, and expand flag.
static func lbl(
	parent: Control,
	text: String,
	font_sz: int = 0,
	col: Variant = null,
	wrap: bool = false,
	variation: StringName = &"",
	node_name: String = "",
	expand_h: bool = false
) -> Label:
	var l := Label.new()
	if node_name != "":
		l.name = node_name
	l.text = text
	if variation != &"":
		l.theme_type_variation = variation
	if font_sz > 0:
		l.add_theme_font_size_override(&"font_size", font_sz)
	if col is Color:
		l.add_theme_color_override(&"font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if expand_h:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(l)
	return l


## Creates a word-wrapped [Label] (`AUTOWRAP_WORD_SMART`) with optional size, color, variation, name, and expand flag.
static func wlbl(
	parent: Control,
	text: String,
	font_sz: int = 0,
	col: Variant = null,
	variation: StringName = &"",
	node_name: String = "",
	expand_h: bool = false
) -> Label:
	return lbl(parent, text, font_sz, col, true, variation, node_name, expand_h)


## Creates a [Button] with optional callback, name, variation, minimum size, tooltip, disabled state, and font size.
static func btn(
	parent: Control,
	text: String,
	on_pressed: Callable = Callable(),
	node_name: String = "",
	variation: StringName = &"",
	min_sz: Vector2 = Vector2.ZERO,
	tip: Variant = null,
	disabled: bool = false,
	font_sz: int = 0
) -> Button:
	var b := Button.new()
	if node_name != "":
		b.name = node_name
	b.text = text
	if variation != &"":
		b.theme_type_variation = variation
	if min_sz != Vector2.ZERO:
		b.custom_minimum_size = min_sz
	b.disabled = disabled
	if font_sz > 0:
		b.add_theme_font_size_override(&"font_size", font_sz)
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	if parent != null:
		parent.add_child(b)
	return b


## Creates a fit-content non-scrolling [RichTextLabel] attached to [param parent].
static func rtl(
	parent: Control,
	bbcode: String = "",
	col: Variant = null,
	font_sz: int = 0,
	node_name: String = "",
	expand_h: bool = false
) -> RichTextLabel:
	var r := RichTextLabel.new()
	if node_name != "":
		r.name = node_name
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	if expand_h:
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if col is Color:
		r.add_theme_color_override(&"default_color", col)
	if font_sz > 0:
		r.add_theme_font_size_override(&"normal_font_size", font_sz)
	if bbcode != "":
		r.text = bbcode
	if parent != null:
		parent.add_child(r)
	return r


## Creates a crawl-safe [RichTextLabel] (`bbcode_enabled`, `fit_content`, no scroll, no selection, `MOUSE_FILTER_IGNORE`,
## never sets `tooltip_text`). Wrapped paragraphs expand horizontally; single-line chips disable autowrap so intrinsic
## width never collapses to zero in containers.
static func rtxt(
	parent: Control,
	bbcode: String,
	fs: int = 0,
	col: Variant = null,
	wrapped: bool = true,
	ctl_name: String = "",
	expand: bool = false,
	a11y: String = ""
) -> RichTextLabel:
	var r := RichTextLabel.new()
	if ctl_name != "":
		r.name = ctl_name
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.selection_enabled = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrapped:
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		r.autowrap_mode = TextServer.AUTOWRAP_OFF
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand else Control.SIZE_SHRINK_BEGIN
	if fs > 0:
		r.add_theme_font_size_override(&"normal_font_size", fs)
		r.add_theme_font_size_override(&"bold_font_size", fs)
		r.add_theme_font_size_override(&"italics_font_size", fs)
		r.add_theme_font_size_override(&"bold_italics_font_size", fs)
	if col is Color:
		r.add_theme_color_override(&"default_color", col)
	if a11y != "":
		r.accessibility_name = a11y
	r.text = bbcode
	if parent != null:
		parent.add_child(r)
	return r


## Creates a crawl-safe [RichTextLabel] from a [UiSymbols] token spec (`{sym:id}`, `{sym_id}`, `{good:...}`, `{bad:...}`).
static func sym_rtxt(
	parent: Control,
	spec: String,
	fs: int = 15,
	on_paper: bool = true,
	wrapped: bool = true,
	ctl_name: String = "",
	expand: bool = false,
	cb: Variant = null,
	a11y: String = ""
) -> RichTextLabel:
	var bbcode: String = UiSymbols.expand(spec, fs, on_paper, cb)
	var col: Color = Illustrated.INK if on_paper else Illustrated.BONE
	var r: RichTextLabel = rtxt(parent, bbcode, fs, col, wrapped, ctl_name, expand, a11y)
	r.theme_type_variation = &"PaperRichText" if on_paper else &"WoodRichText"
	return r


## Creates a rounded pill badge [PanelContainer] containing an optional [UiSymbols] icon and a [Label].
static func icon_pill(
	parent: Control,
	sym_id: String,
	text: String,
	bg: Color,
	border: Color,
	text_col: Color,
	fs: int = 14,
	icon_px: int = 16,
	ctl_name: String = "",
	cb: Variant = null
) -> PanelContainer:
	var p := panel(parent, sb(bg, border, 1, 3, 6.0, 2.0), ctl_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sym_id != "":
		var t: Texture2D = UiSymbols.tex(sym_id, cb)
		if t != null:
			var ic := tex_rect(row, t, Vector2(icon_px, icon_px))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := lbl(row, text, fs, text_col)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


## Creates an Art Bible warning or info banner with a painted `status_warn`/`status_star` icon and [method sym_rtxt] prose.
static func warn_banner(
	parent: Control,
	text: String,
	fs: int = 14,
	ctl_name: String = "WarnBanner",
	is_info: bool = false,
	cb: Variant = null
) -> PanelContainer:
	var use_cb: bool = (cb as bool) if cb is bool else UiSymbols.is_colourblind()
	var bg: Color = Color("#DDD1B5") if is_info else Color("#E8D2AA")
	var accent: Color = (
		Illustrated.GILT
		if is_info
		else (RosewoodTheme.SEMANTIC_BAD_PAPER_CB if use_cb else Illustrated.CINNABAR)
	)
	var text_col: Color = Illustrated.INK if is_info else accent
	var p := panel(parent, sb(bg, accent, 1, 3, 8.0, 5.0), ctl_name, true)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := hbox(p, 6, "", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_tex: Texture2D = UiSymbols.tex("status_star" if is_info else "status_warn", use_cb)
	if icon_tex != null:
		var ic := tex_rect(row, icon_tex, Vector2(18, 18))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r: RichTextLabel = sym_rtxt(row, text, fs, true, true, "", true, use_cb)
	r.add_theme_color_override(&"default_color", text_col)
	return p


## Creates a brass cloud-knot filigree divider rule (`divider_brass_filigree_1x.png`) with safe non-zero minimum height.
static func filigree_rule(parent: Control, h: float = 10.0, ctl_name: String = "FiligreeRule") -> Control:
	var t: Texture2D = UiSymbols.ornament_tex("divider_brass_filigree", true)
	if t == null:
		return rule(parent, Color(Illustrated.BRASS_DIM, 0.6), 1.0, ctl_name)
	var tr := TextureRect.new()
	if ctl_name != "":
		tr.name = ctl_name
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.custom_minimum_size = Vector2(0.0, maxf(h, 4.0))
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(tr)
	return tr


## Creates a [TextureRect] configured with ignore-size expand, mipmapped linear filtering, and [param min_sz].
static func tex_rect(
	parent: Control,
	tex: Texture2D,
	min_sz: Vector2,
	stretch: TextureRect.StretchMode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
	node_name: String = ""
) -> TextureRect:
	var tr := TextureRect.new()
	if node_name != "":
		tr.name = node_name
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = stretch
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.custom_minimum_size = min_sz
	if parent != null:
		parent.add_child(tr)
	return tr


## Creates a rounded pill badge [PanelContainer] containing a styled [Label].
static func pill(
	text: String,
	bg: Color,
	border: Color,
	fg: Color,
	font_sz: int = 0,
	pad_x: float = 6.0,
	pad_y: float = 1.0,
	variation: StringName = &"",
	node_name: String = "",
	tip: Variant = null,
	parent: Control = null
) -> PanelContainer:
	var p := panel(parent, sb(bg, border, 1, 3, pad_x, pad_y), node_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := lbl(p, text, font_sz, fg, false, variation)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tip != null:
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(p, tip)
	else:
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Creates a dark rosewood status pill (16 px bone on rosewood with brass edge; trade windows).
static func status_pill(text: String, parent: Control = null) -> PanelContainer:
	return pill(text, ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 16, 6.0, 1.0, &"", "", null, parent)


## Creates a framed item icon [PanelContainer] bordered in the rarity colour (or PlaceholderArt fallback).
static func item_icon(
	icon_path: String, rarity: int, px: int, colourblind: Variant = null, parent: Control = null
) -> PanelContainer:
	var use_cb: bool = (colourblind as bool) if colourblind is bool else UiSymbols.is_colourblind()
	var p := panel(parent, sb(Color("#1A120C"), RosewoodTheme.rarity_bar_color(rarity, use_cb), 1, 2, 1.0))
	p.custom_minimum_size = Vector2(px + 2, px + 2)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = Illustrated.tex(icon_path)
	var tr := tex_rect(
		p,
		tex if tex != null else PlaceholderArt.texture(),
		Vector2(px, px),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE
	)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Removes and queue-frees every child of [param box] except nodes listed in [param keep].
static func clear(box: Node, keep: Array = []) -> void:
	if box == null or not is_instance_valid(box):
		return
	for c in box.get_children():
		if keep.is_empty() or not (c in keep):
			box.remove_child(c)
			c.queue_free()


## Detaches each valid node in [param nodes] from its current parent so container clears preserve it.
static func detach(nodes: Array) -> void:
	for n in nodes:
		if n is Node and is_instance_valid(n) and (n as Node).get_parent() != null:
			(n as Node).get_parent().remove_child(n)


## Grabs focus on [param c] only if it is valid, inside the tree, visible in tree, and permitted to take focus
## (skips Godot 4.7 FOCUS_ACCESSIBILITY controls when no screen reader is active, and skips FOCUS_NONE).
static func focus_now(c: Control) -> void:
	if not is_instance_valid(c) or not c.is_inside_tree() or not c.is_visible_in_tree():
		return
	if c.focus_mode == Control.FOCUS_NONE:
		return
	if c.focus_mode == Control.FOCUS_ACCESSIBILITY:
		var tree: SceneTree = c.get_tree()
		var a11y_on: bool = false
		if tree != null and tree.has_method(&"is_accessibility_enabled"):
			var tv: Variant = tree.call(&"is_accessibility_enabled")
			a11y_on = tv is bool and (tv as bool)
		elif DisplayServer.has_method(&"is_accessibility_enabled"):
			var dv: Variant = DisplayServer.call(&"is_accessibility_enabled")
			a11y_on = dv is bool and (dv as bool)
		if not a11y_on:
			return
	c.grab_focus()


## Traps Tab / Shift+Tab keyboard focus circularly inside [param root].
static func trap_focus(root: Control) -> void:
	var focusables: Array[Control] = []
	collect_focusables(root, focusables)
	if focusables.is_empty():
		return
	var first: Control = focusables[0]
	var last: Control = focusables[-1]
	first.focus_previous = first.get_path_to(last)
	last.focus_next = last.get_path_to(first)
	root.focus_next = root.get_path_to(first)
	root.focus_previous = root.get_path_to(last)


## Recursively collects all visible, enabled FOCUS_ALL controls under [param node] and clears stale focus links.
static func collect_focusables(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control:
			var ctl_n := child as Control
			ctl_n.focus_next = NodePath()
			ctl_n.focus_previous = NodePath()
			if not ctl_n.visible:
				continue
			if ctl_n.focus_mode == Control.FOCUS_ALL:
				if ctl_n is BaseButton and (ctl_n as BaseButton).disabled:
					# A disabled button cannot take focus; linking it would let Tab escape the modal.
					collect_focusables(child, out)
					continue
				out.append(ctl_n)
		collect_focusables(child, out)


## Creates a 0x0 off-layout AccessKit live-region [Label] inside [param parent].
static func make_live_label(
	parent: Control, node_name: String, mode: AccessibilityServer.AccessibilityLiveMode
) -> Label:
	var l := Label.new()
	l.name = node_name
	l.accessibility_live = mode
	l.set_anchors_preset(Control.PRESET_TOP_LEFT)
	l.custom_minimum_size = Vector2.ZERO
	l.offset_left = 0.0
	l.offset_top = 0.0
	l.offset_right = 0.0
	l.offset_bottom = 0.0
	l.modulate.a = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(l)
	return l


## Styles a compact brass-rimmed Rosewood [OptionButton] for Sort selectors across Inventory, Market, and Places.
static func style_sort_option(opt: OptionButton, compact: bool = false, font_px: int = 0) -> void:
	if opt == null:
		return
	var hpad: float = 6.0 if compact else 8.0
	var vpad: float = 2.0 if compact else 3.0
	var norm := sb(Color("#2A1A12"), Illustrated.BRASS_DIM, 1, 3, hpad, vpad)
	var hov := sb(Color("#3B251A"), Illustrated.BRASS, 1, 3, hpad, vpad)
	var prs := sb(Color("#22140D"), Color("#E8C166"), 1, 3, hpad, vpad)
	apply_btn_styles(opt, norm, hov, prs, null, true)
	opt.add_theme_color_override(&"font_color", Illustrated.BONE)
	opt.add_theme_color_override(&"font_hover_color", Color("#FFF3D4"))
	opt.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	opt.add_theme_color_override(&"font_pressed_color", Color("#E8C166"))
	opt.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	if font_px > 0:
		opt.add_theme_font_size_override(&"font_size", font_px)
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## Creates a [Timer] attached to [param parent] and connected to [param on_timeout].
static func make_timer(parent: Node, wait: float, on_timeout: Callable, one_shot: bool = true) -> Timer:
	var t := Timer.new()
	t.one_shot = one_shot
	t.wait_time = wait
	if on_timeout.is_valid():
		t.timeout.connect(on_timeout)
	if parent != null:
		parent.add_child(t)
	return t


## Returns true when reduced motion is active via [param flag], optional [param probe], or OS accessibility setting.
static func is_reduced_motion(flag: bool, probe: Callable = Callable()) -> bool:
	if flag:
		return true
	if probe.is_valid():
		return int(probe.call()) == 1
	return DisplayServer.accessibility_should_reduce_animation() == 1


## Kills [param tw] if non-null and valid, returning null for convenient reassignment.
static func kill_tween(tw: Tween) -> Tween:
	if tw != null and is_instance_valid(tw):
		tw.kill()
	return null


## Returns true when running in a headless DisplayServer / feature build (crawl_ui.gd, headless GdUnit4).
static func is_headless_runtime() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless")


## Returns true when automated screenshot flags (`--shot` / `--shot=...`) or [member force_instant_motion] are active.
static func _is_screenshot_run() -> bool:
	if force_instant_motion:
		return true
	for raw_arg in OS.get_cmdline_user_args():
		var a: String = str(raw_arg)
		if a == "--shot" or a.begins_with("--shot="):
			return true
	return false


## Kills any active entrance-fade [Tween] on [param ctrl] and restores `modulate.a = 1.0` and zero offset transform.
static func stop_entrance_fade(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	if ctrl.has_meta(META_ENTRANCE_TWEEN):
		var prev_v: Variant = ctrl.get_meta(META_ENTRANCE_TWEEN)
		if prev_v is Tween and is_instance_valid(prev_v):
			(prev_v as Tween).kill()
		ctrl.remove_meta(META_ENTRANCE_TWEEN)
	ctrl.modulate.a = 1.0
	ctrl.offset_transform_position = Vector2.ZERO
	ctrl.offset_transform_enabled = false


## Plays a crisp `0.12–0.16 s` `modulate.a` fade-in with the shared [method UiMotion.ease_out] curve (with optional container-safe `offset_transform_position`
## settle that never alters layout rects). Strictly `0 ms` instant (`modulate.a = 1.0`, zero [Tween] created)
## whenever [param reduced_motion] is true, OS reduce-animation is enabled, or running headless / screenshot /
## outside the scene tree. Set [param force_animate] only in unit tests exercising the live tween path under
## headless runners (never bypasses [param reduced_motion]).
static func play_entrance_fade(
	ctrl: Control,
	reduced_motion: bool = false,
	duration_sec: float = ENTRANCE_FADE_DEFAULT_SEC,
	settle_offset: Vector2 = Vector2.ZERO,
	force_animate: bool = false
) -> Tween:
	if ctrl == null or not is_instance_valid(ctrl):
		return null
	stop_entrance_fade(ctrl)
	if is_reduced_motion(reduced_motion):
		return null
	if not force_animate and (force_instant_motion or is_headless_runtime() or _is_screenshot_run()):
		return null
	if not ctrl.is_inside_tree() or duration_sec <= 0.0:
		return null
	var dur: float = clampf(duration_sec, ENTRANCE_FADE_MIN_SEC, ENTRANCE_FADE_MAX_SEC)
	var use_settle: bool = settle_offset != Vector2.ZERO
	ctrl.modulate.a = 0.0
	if use_settle:
		ctrl.offset_transform_enabled = true
		ctrl.offset_transform_position = settle_offset
	var tw: Tween = ctrl.create_tween()
	ctrl.set_meta(META_ENTRANCE_TWEEN, tw)
	tw.set_parallel(true)
	tw.tween_property(ctrl, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)
	if use_settle:
		tw.tween_property(ctrl, "offset_transform_position", Vector2.ZERO, dur).set_custom_interpolator(UiMotion.ease_out)
	tw.chain().tween_callback(WindowUiHelpers._finish_entrance_fade_by_id.bind(ctrl.get_instance_id(), tw.get_instance_id()))
	return tw


## Re-opens [param ctrl] while its exit fade was running: fades from [param from_alpha] (its alpha when the exit was
## stopped) back to 1 with the shared ease-out instead of restarting the entrance from 0, so a quick close-reopen or a
## window switch never blinks (ui-motion-review-2026-12-19 finding 3). Same instant rules as [method play_entrance_fade]
## ([param force_animate] only for unit tests under headless runners; never bypasses [param reduced_motion]).
static func resume_entrance_fade(
	ctrl: Control, from_alpha: float, reduced_motion: bool = false, force_animate: bool = false
) -> Tween:
	if ctrl == null or not is_instance_valid(ctrl):
		return null
	stop_entrance_fade(ctrl)
	if is_reduced_motion(reduced_motion):
		return null
	if not force_animate and (force_instant_motion or is_headless_runtime() or _is_screenshot_run()):
		return null
	if not ctrl.is_inside_tree() or from_alpha >= 0.999:
		return null
	ctrl.modulate.a = clampf(from_alpha, 0.0, 1.0)
	var tw: Tween = ctrl.create_tween()
	ctrl.set_meta(META_ENTRANCE_TWEEN, tw)
	tw.tween_property(ctrl, "modulate:a", 1.0, UiMotion.ENTER_SEC).set_custom_interpolator(UiMotion.ease_out)
	tw.tween_callback(WindowUiHelpers._finish_entrance_fade_by_id.bind(ctrl.get_instance_id(), tw.get_instance_id()))
	return tw


static func _finish_entrance_fade_by_id(ctrl_id: int, tw_id: int) -> void:
	var obj: Object = instance_from_id(ctrl_id)
	if not (obj is Control):
		return
	var ctrl := obj as Control
	ctrl.modulate.a = 1.0
	ctrl.offset_transform_position = Vector2.ZERO
	ctrl.offset_transform_enabled = false
	if ctrl.has_meta(META_ENTRANCE_TWEEN):
		var cur: Variant = ctrl.get_meta(META_ENTRANCE_TWEEN)
		if cur is Object and (cur as Object).get_instance_id() == tw_id:
			ctrl.remove_meta(META_ENTRANCE_TWEEN)


## Renders a bulk quantity stepper cluster (−10, −1, +1, +10, Max) inside [param box].
static func bulk_stepper(
	box: Control,
	max_qty: int,
	cur_qty: int,
	on_change: Callable,
	loc: Loc,
	compact_max: bool = false,
	btn_sz: Vector2 = Vector2(40, 32)
) -> void:
	wlbl(
		box,
		(
			loc.t("ui.barter.quantity_max", {"p0": cur_qty, "p1": max_qty})
			if loc != null
			else ("%d / %d" % [cur_qty, max_qty])
		),
		16,
		Illustrated.INK,
		&"",
		"BulkQtyLabel"
	)
	var flow := hflow(box, 4, 4, "BulkSteppers")
	var max_txt: String = (
		(loc.t("ui.market.max") if compact_max else loc.t("ui.barter.max_2", {"p0": max_qty}))
		if loc != null
		else str(max_qty)
	)
	for sp in [
		["StepM10", "−10", maxi(1, cur_qty - 10)],
		["StepM1", "−1", maxi(1, cur_qty - 1)],
		["StepP1", "+1", mini(max_qty, cur_qty + 1)],
		["StepP10", "+10", mini(max_qty, cur_qty + 10)],
		["StepMax", max_txt, max_qty]
	]:
		var target_q: int = int(sp[2])
		var b := btn(flow, str(sp[1]), on_change.bind(target_q), str(sp[0]), &"", btn_sz, null, target_q == cur_qty, 16)
		style_wood_btn(b, false)
		b.accessibility_name = loc.t("ui.barter.set_quantity_to", {"p0": target_q}) if loc != null else str(target_q)


## Renders an amber Confirm-in-place panel inside [param box] and returns its initially focusable Cancel [Button].
static func render_confirm_panel(
	box: Control,
	armed: Dictionary,
	loc: Loc,
	on_cancel: Callable,
	on_confirm: Callable,
	amber: Color,
	gold_ok: bool = false,
	sep: int = 4,
	cancel_w: float = 92.0,
	ok_w: float = 124.0
) -> Button:
	var col := panel_vbox(box, Illustrated.box(Color("#EFE2BE"), amber, 2, 6.0, 3), sep, "ConfirmInPlace")
	wlbl(col, loc.t("ui.barter.confirm_in_place") if loc != null else "Confirm", 16, amber, &"RowLabel")
	for ln in Array(armed.get("lines", [])):
		wlbl(col, str(ln), 16, amber)
	var brow := hflow(col, 8, 4)
	var cancel_b := btn(
		brow,
		loc.t("ui.dao_do.cancel") if loc != null else "Cancel",
		on_cancel,
		"ConfirmCancelBtn",
		&"",
		Vector2(cancel_w, 34),
		null,
		false,
		16
	)
	style_wood_btn(cancel_b, false)
	var ok_b := btn(
		brow,
		str(armed.get("confirm_label", loc.t("ui.dao_do.confirm") if loc != null else "Confirm")),
		on_confirm,
		"ConfirmCommitBtn",
		&"CommitButton",
		Vector2(ok_w, 34),
		null,
		false,
		16
	)
	if gold_ok:
		style_gold_btn(ok_b)
	return cancel_b


## Resolves a Great Project l10n key via [param loc], falling back to [param fallback] or [param key_or_fallback].
static func gp_resolve(loc: Loc, key_or_fallback: String, fallback: String = "") -> String:
	if key_or_fallback != "" and loc != null and loc.has_key(key_or_fallback):
		return loc.t(key_or_fallback)
	return fallback if fallback != "" else key_or_fallback


## Formats a Great Project display title ("Name (Hán)" when distinct) using [param loc].
static func gp_display_title(loc: Loc, rec: Dictionary) -> String:
	var k: String = str(rec.get("kind", ""))
	if k == "":
		return loc.t("ui.province.gp.unbuilt_title") if loc != null else ""
	var en_s: String = gp_resolve(loc, str(rec.get("name_key", "gp.kind.%s.name" % k)), str(rec.get("name", k)))
	var han_s: String = gp_resolve(
		loc, str(rec.get("name_han_key", "gp.kind.%s.name_han" % k)), str(rec.get("name_han", ""))
	)
	return ("%s (%s)" % [en_s, han_s]) if (han_s != "" and han_s != en_s) else en_s


## Formats Great Project stage pips (`●`/`○`/`◈`/`◇`).
static func gp_stage_pips(
	stage: int, max_stages: int, eff_stage: int, standing_state: String, damaged_stage: int
) -> String:
	var out: String = ""
	for i in range(1, max_stages + 1):
		if standing_state == "damaged" and i == damaged_stage:
			out += "◈"
		elif standing_state == "unpaid" and i <= stage:
			out += "◇"
		elif i <= eff_stage:
			out += "●"
		else:
			out += "○"
	return out


## Builds the circular EU4 Great Project / Monument stage medallions row (1..max_stages + optional +{R} refinement seal).
static func gp_stage_medallions(
	rec: Dictionary,
	parent: Control,
	is_compact: bool,
	loc: Loc,
	row_name: String,
	med_prefix: String,
	seal_name: String,
	work_label_fn: Callable = Callable()
) -> HBoxContainer:
	var kind_s: String = str(rec.get("kind", ""))
	var stage: int = int(rec.get("stage", 0))
	var max_stages: int = int(rec.get("max_stages", 0))
	var eff_stage: int = int(rec.get("effective_stage", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var ss: String = str(rec.get("standing_state", "unbuilt"))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", "idle"))
	var wm: String = str(rec.get("work_mode", ""))
	var perk_nm: String = (
		gp_resolve(loc, str(rec.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s) if kind_s != "" else ""
	)
	var perk_desc: String = (
		gp_resolve(loc, str(rec.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "") if kind_s != "" else ""
	)
	var lever_lines: Array[String] = []
	for raw_lv in Array(rec.get("lever_breakdowns", [])):
		if raw_lv is Dictionary:
			var lvd: Dictionary = raw_lv as Dictionary
			var lnm: String = gp_resolve(loc, str(lvd.get("label_key", "")), str(lvd.get("label", "")))
			var lval: String = str(lvd.get("value_text", ""))
			if lnm != "":
				lever_lines.append(("%s: %s" % [lnm, lval]) if lval != "" else lnm)
	var row := hbox(parent, 4 if is_compact else 5, row_name)
	var diam: int = 24 if is_compact else 28
	var fs: int = 11 if is_compact else 12
	for si in range(1, max_stages + 1):
		var bg_c := Color("#1A120D")
		var bd_c := Color("#5E4930")
		var bw: int = 1
		var fg_c := Color("#9B8667")
		var status_s: String = loc.t("gp.state.unbuilt") if loc != null else "unbuilt"
		if ss == "damaged" and si == damaged_s:
			bg_c = Color("#4D1515")
			bd_c = Color("#E05347")
			bw = 2
			fg_c = Illustrated.BONE
			status_s = loc.t("gp.state.damaged") if loc != null else "damaged"
		elif wp in ["funding", "building"] and wm == "stage" and si == stage + 1:
			bg_c = Color("#16325C")
			bd_c = Color("#74B8F5")
			bw = 2
			fg_c = Color("#EBF5FF")
			status_s = (
				str(work_label_fn.call(wp))
				if work_label_fn.is_valid()
				else (loc.t("gp.work." + wp) if loc != null else wp)
			)
		elif si <= eff_stage:
			bg_c = Color("#5E4316")
			bd_c = Color("#F0CF78")
			bw = 2
			fg_c = Color("#FFF4D2")
			status_s = loc.t("gp.state.intact") if loc != null else "intact"
		elif ss == "unpaid" and si <= stage:
			bg_c = Color("#312418")
			bd_c = Illustrated.BRASS_DIM
			bw = 2
			fg_c = Color("#C9B48C")
			status_s = loc.t("gp.state.unpaid") if loc != null else "unpaid"
		var sk: String = "gp.kind.%s.stage.%d" % [kind_s, si]
		var st_title: String = gp_resolve(
			loc,
			sk,
			(
				loc.t("ui.province.gp.stage_label", {"stage": si, "max_stages": max_stages})
				if loc != null
				else ("Stage %d/%d" % [si, max_stages])
			)
		)
		var tip_lines: Array[String] = lever_lines.duplicate()
		if si == max_stages and perk_nm != "":
			tip_lines.append("✦ %s — %s" % [perk_nm, perk_desc])
		var med := panel(row, sb(bg_c, bd_c, bw, diam / 2, 0.0), "%s%d" % [med_prefix, si])
		ctl(
			med,
			{
				"min": Vector2(diam, diam),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"a11y": "%s (%s)" % [st_title, status_s],
				"tip":
				{
					"title": "%d. %s" % [si, st_title],
					"fact": status_s,
					"summary": perk_desc if si == max_stages else "",
					"lines": tip_lines
				}
			}
		)
		ctl(
			lbl(med, str(si), fs, fg_c),
			{
				"halign": HORIZONTAL_ALIGNMENT_CENTER,
				"valign": VERTICAL_ALIGNMENT_CENTER,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
	if refinement >= 1:
		var rsb := sb(Color("#6E4B12"), Color("#F5D67B"), 2, diam / 2, 5.0, 0.0)
		var seal := panel(row, rsb, seal_name)
		var ref_t: String = loc.t("gp.work.refinement") if loc != null else "Refinement"
		ctl(
			seal,
			{
				"min": Vector2(diam + 4, diam),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"tip": {"title": "%s +%d" % [ref_t, refinement], "fact": "+%d" % refinement, "lines": lever_lines}
			}
		)
		ctl(
			lbl(seal, "+%d" % refinement, fs, Color("#FFF8DF")),
			{
				"halign": HORIZONTAL_ALIGNMENT_CENTER,
				"valign": VERTICAL_ALIGNMENT_CENTER,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
	return row


## Creates a [LinkButton] with optional callback, name, tooltip, and parent attachment.
static func link(
	parent: Control, text: String, on_pressed: Callable = Callable(), node_name: String = "", tip: Variant = null
) -> LinkButton:
	var b := LinkButton.new()
	if node_name != "":
		b.name = node_name
	b.text = text
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	if parent != null:
		parent.add_child(b)
	return b


## Creates a [MarginContainer] with pixel margins (left/right/top/bottom) and optional mouse-ignore filter.
static func margin(
	parent: Control, l: int, r: int, t: int, b: int, ignore_mouse: bool = false, node_name: String = ""
) -> MarginContainer:
	var m := MarginContainer.new()
	if node_name != "":
		m.name = node_name
	if ignore_mouse:
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override(&"margin_left", l)
	m.add_theme_constant_override(&"margin_right", r)
	m.add_theme_constant_override(&"margin_top", t)
	m.add_theme_constant_override(&"margin_bottom", b)
	if parent != null:
		parent.add_child(m)
	return m


## Formats an integer using [param loc]'s [LocaleFormat] (or fallback [method HudReadouts.default_loc]).
static func fmt_int(v: int, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	return l.fmt.format_int(v) if (l != null and l.fmt != null) else str(v)
