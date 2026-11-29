class_name RosewoodTheme
extends RefCounted
## Builds the Rosewood Campaign Table theme (design/art/art-bible.md 7.10-7.12 and 8.7) from ui_hud.json "theme" and
## the cut kit (assets/ui/kit.json: nine-slice margins in 2x pixels; the theme uses the `_1x` textures, because a
## StyleBoxTexture draws its fixed corners at the texture's own pixel size).
##
## Type variations (set [member Control.theme_type_variation]):
## - Panels: "WindowPanel" (rosewood frame, parchment body), "BoardPanel" (the frame only, over the wood board),
##   "PaperPanel" (a flat parchment inset), "WoodPanel" (a flat rosewood strip), "TooltipPanel" (the parchment card).
## - Labels: default Label is ink (for parchment); "WoodLabel" bone (for wood); "HeadingLabel" / "TitleLabel" the
##   heading face on parchment; "WoodHeading" the heading face in brass on wood; "RowLabel" small gilt caps on
##   parchment; "WoodRowLabel" small brass caps on wood.
## - Buttons: default Button is the wood plaque; "CommitButton" the cinnabar plaque (End turn, an event choice).
## Every state (hover, pressed, disabled, focus) is drawn by the engine from one texture (art bible 7.7, 7.12).
##
## Usage:
## [codeblock]
## var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}))
## fight_screen.theme = built.theme
## for e in built.errors: push_warning(e)
## [/codeblock]

const KIT_DEFAULT := "res://assets/ui/kit.json"
const FOCUS_OUTER := Color("#E8D9B5")
const FOCUS_INNER := Color("#1C120C")
const SEPIA_LINE := Color("#7A5C38")
const PARCHMENT_RECESS := Color("#D9C9A3")
const DISABLED_PAPER_BG := Color("#D6C59E")
const DISABLED_PAPER_INK := Color("#3E2F21")
const POPUP_ICON_UNCHECKED := Color("#9C8356")
const POPUP_ICON_CHECKED_RING := Color("#C9A25A")
const POPUP_ICON_CHECKED_MARK := Color("#E8D9B5")
const CHECK_OFF_TRACK := Color("#1A100A")
const CHECK_OFF_BORDER := Color("#B89352")
const CHECK_OFF_KNOB := Color("#E8D9B5")
const CHECK_ON_TRACK := Color("#9E7735")
const CHECK_ON_BORDER := Color("#E6C882")
const CHECK_ON_KNOB := Color("#F7EDD4")


## Builds the theme. [param cfg] is ui_hud.json "theme"; [param kit] is assets/ui/kit.json's content (read from
## cfg.kit when empty). Returns {theme: Theme, errors: PackedStringArray, fonts: {body, strong, heading}}: errors
## names every texture or font that could not be loaded (its style falls back to a flat colour), so a missing asset
## is reported, never silent.
static func build(cfg: Dictionary, kit: Dictionary = {}, surface: String = "paper") -> Dictionary:
	var errors: PackedStringArray = []
	if kit.is_empty():
		kit = load_kit(str(cfg.get("kit", KIT_DEFAULT)), errors)
	var pieces: Dictionary = kit.get("pieces", {})
	var pal: Dictionary = cfg.get("palette", {})
	var c := func(key: String, fallback: String) -> Color: return Color.from_string(str(pal.get(key, fallback)), Color(fallback))
	var ink: Color = c.call("ink", "#2B2118")
	var bone: Color = c.call("bone", "#E8D9B5")
	var brass: Color = c.call("brass", "#C9A25A")
	var gilt: Color = c.call("gilt", "#5E4316")
	var wood: Color = c.call("rosewood", "#2A1A12")
	var paper: Color = c.call("parchment", "#E3D4AE")
	var sizes: Dictionary = cfg.get("sizes", {})
	var size_of := func(key: String, fallback: int) -> int: return int(sizes.get(key, fallback))
	var fonts_cfg: Dictionary = cfg.get("fonts", {})
	var body_base: Font = _load_font(str(fonts_cfg.get("body", "")), errors)
	var head_base: Font = _load_font(str(fonts_cfg.get("heading", "")), errors)
	var body: Font = variation(body_base, int(fonts_cfg.get("body_weight", 400)), true)
	var strong: Font = variation(body_base, int(fonts_cfg.get("strong_weight", 600)), true)
	var heading: Font = variation(head_base, int(fonts_cfg.get("heading_weight", 600)), false)
	var t := Theme.new()
	t.default_font = body
	t.default_font_size = size_of.call("body", 16)
	# labels: ink on parchment by default; a "wood" theme (the HUD) is bone on wood
	var text_col: Color = bone if surface == "wood" else ink
	t.set_color(&"font_color", &"Label", text_col)
	_variation(t, &"WoodLabel", &"Label")
	t.set_color(&"font_color", &"WoodLabel", bone)
	_variation(t, &"HeadingLabel", &"Label")
	t.set_font(&"font", &"HeadingLabel", heading)
	t.set_font_size(&"font_size", &"HeadingLabel", size_of.call("heading", 22))
	_variation(t, &"TitleLabel", &"Label")
	t.set_font(&"font", &"TitleLabel", heading)
	t.set_font_size(&"font_size", &"TitleLabel", size_of.call("title", 28))
	_variation(t, &"WoodHeading", &"Label")
	t.set_font(&"font", &"WoodHeading", heading)
	t.set_font_size(&"font_size", &"WoodHeading", size_of.call("heading", 22))
	t.set_color(&"font_color", &"WoodHeading", brass)
	_variation(t, &"RowLabel", &"Label")
	t.set_font(&"font", &"RowLabel", strong)
	t.set_font_size(&"font_size", &"RowLabel", size_of.call("small", 14))
	t.set_color(&"font_color", &"RowLabel", gilt)
	_variation(t, &"WoodRowLabel", &"Label")
	t.set_font(&"font", &"WoodRowLabel", strong)
	t.set_font_size(&"font_size", &"WoodRowLabel", size_of.call("small", 14))
	t.set_color(&"font_color", &"WoodRowLabel", brass)
	t.set_color(&"default_color", &"RichTextLabel", text_col)
	t.set_font(&"normal_font", &"RichTextLabel", body)
	t.set_font(&"bold_font", &"RichTextLabel", strong)
	# links: dark cinnabar on parchment (art bible Section 4), light cinnabar on wood, never pale white on paper
	var link_col: Color = c.call("cinnabar_light", "#E88A78") if surface == "wood" else c.call("cinnabar", "#84191B")
	var link_hover: Color = bone if surface == "wood" else ink
	t.set_color(&"font_color", &"LinkButton", link_col)
	t.set_color(&"font_hover_color", &"LinkButton", link_hover)
	t.set_color(&"font_focus_color", &"LinkButton", link_hover)
	t.set_color(&"font_pressed_color", &"LinkButton", link_col)
	t.set_color(&"font_hover_pressed_color", &"LinkButton", link_hover)
	t.set_color(&"font_disabled_color", &"LinkButton", Color(bone, 0.62) if surface == "wood" else Color("#4A3929"))
	var ring: StyleBox = focus_ring(bone, FOCUS_INNER)
	t.set_stylebox(&"focus", &"LinkButton", ring)
	# panels
	var window: StyleBox = _frame(pieces.get("frame_window", {}), paper, errors, true)
	t.set_stylebox(&"panel", &"WindowPanel", window)
	_variation(t, &"WindowPanel", &"PanelContainer")
	var board: StyleBox = _frame(pieces.get("frame_board", pieces.get("frame_window", {})), paper, errors, false)
	t.set_stylebox(&"panel", &"BoardPanel", board)
	_variation(t, &"BoardPanel", &"PanelContainer")
	t.set_stylebox(&"panel", &"PaperPanel", _tiled(str(cfg.get("paper_texture", "")), paper, 8.0, errors))
	_variation(t, &"PaperPanel", &"PanelContainer")
	t.set_stylebox(&"panel", &"WoodPanel", _tiled(str(cfg.get("wood_texture", "")), wood, 6.0, errors))
	_variation(t, &"WoodPanel", &"PanelContainer")
	var section_sb := StyleBoxFlat.new()
	section_sb.bg_color = PARCHMENT_RECESS if surface != "wood" else Color("#241710")
	section_sb.border_color = SEPIA_LINE if surface != "wood" else Color("#8A6D3B")
	section_sb.set_border_width_all(1)
	section_sb.set_corner_radius_all(2)
	section_sb.set_content_margin_all(8.0)
	t.set_stylebox(&"panel", &"SectionPanel", section_sb)
	_variation(t, &"SectionPanel", &"PanelContainer")
	var card: StyleBox = _nine(pieces.get("card_tooltip", {}), paper, errors, 12.0)
	t.set_stylebox(&"panel", &"TooltipPanel", card)
	_variation(t, &"TooltipPanel", &"PanelContainer")
	# buttons: one plaque, every state drawn by modulation; the toggled-on state reads as pressed with brass text
	var st: Dictionary = cfg.get("states", {})
	var mod := func(key: String, fallback: Array) -> Color:
		var v: Array = st.get(key, fallback)
		return Color(float(v[0]), float(v[1]), float(v[2]))
	for spec in [[&"Button", pieces.get("plaque_wood", {}), wood], [&"CommitButton", pieces.get("plaque_cinnabar", {}), c.call("cinnabar", "#84191B")]]:
		var type: StringName = spec[0]
		if type != &"Button":
			_variation(t, type, &"Button")
		var normal: StyleBox = _nine(spec[1], spec[2], errors, 6.0)
		t.set_stylebox(&"normal", type, normal)
		t.set_stylebox(&"hover", type, _modulated(normal, mod.call("hover", [1.18, 1.14, 1.05]), 0))
		t.set_stylebox(&"pressed", type, _modulated(normal, mod.call("pressed", [0.78, 0.74, 0.7]), 1))
		t.set_stylebox(&"hover_pressed", type, _modulated(normal, mod.call("pressed", [0.78, 0.74, 0.7]), 1))
		# disabled on parchment: a flat recessed parchment box with muted sepia hairline and readable dark sepia ink
		# (>= 3.5:1 contrast, never washed-out tan-on-tan) so disabled actions stay clearly off yet legible; on wood
		# (the HUD, over the map) the opaque dimmed plaque stays so the map never shows through
		if surface != "wood":
			var off := StyleBoxFlat.new()
			off.bg_color = DISABLED_PAPER_BG
			off.border_color = Color(SEPIA_LINE, 0.55)
			off.set_border_width_all(1)
			off.set_corner_radius_all(3)
			off.set_content_margin_all(6.0)
			t.set_stylebox(&"disabled", type, off)
		else:
			t.set_stylebox(&"disabled", type, _modulated(normal, mod.call("disabled", [0.55, 0.52, 0.5]), 0))
		t.set_stylebox(&"focus", type, ring)
		t.set_color(&"font_color", type, bone)
		t.set_color(&"font_hover_color", type, bone.lightened(0.1))
		t.set_color(&"font_focus_color", type, bone)
		t.set_color(&"font_pressed_color", type, brass.lightened(0.15))
		t.set_color(&"font_hover_pressed_color", type, brass.lightened(0.15))
		# readable but plainly off: dark sepia ink on recessed parchment (~7.5:1), muted bone on dark wood
		t.set_color(&"font_disabled_color", type, DISABLED_PAPER_INK if surface != "wood" else Color(bone, 0.62))
	# the third button tier: a link to another window, drawn as text (no plaque), underlined in brass on hover
	_variation(t, &"TextButton", &"Button")
	var flat := StyleBoxEmpty.new()
	flat.set_content_margin_all(4.0)
	var under := StyleBoxFlat.new()
	under.bg_color = Color(0, 0, 0, 0)
	under.border_color = brass
	under.border_width_bottom = 2
	under.set_content_margin_all(4.0)
	for state in [&"normal", &"pressed", &"disabled"]:
		t.set_stylebox(state, &"TextButton", flat)
	t.set_stylebox(&"hover", &"TextButton", under)
	t.set_stylebox(&"hover_pressed", &"TextButton", under)
	t.set_stylebox(&"focus", &"TextButton", ring)
	t.set_color(&"font_color", &"TextButton", gilt if surface != "wood" else brass)
	t.set_color(&"font_hover_color", &"TextButton", ink if surface != "wood" else bone)
	t.set_color(&"font_focus_color", &"TextButton", ink if surface != "wood" else bone)
	t.set_color(&"font_disabled_color", &"TextButton", Color("#5A4428") if surface != "wood" else Color(bone, 0.62))
	for focus_type in [&"CheckButton", &"CheckBox", &"OptionButton", &"MenuButton", &"TextEdit", &"RichTextLabel"]:
		t.set_stylebox(&"focus", focus_type, ring)
	# CheckButton: crisp Rosewood & Brass toggle button with high-contrast unchecked pill track & distinct left bone knob
	var cb_norm := StyleBoxFlat.new()
	cb_norm.bg_color = Color("#24160E")
	cb_norm.border_color = CHECK_OFF_BORDER
	cb_norm.set_border_width_all(1)
	cb_norm.set_corner_radius_all(4)
	cb_norm.content_margin_left = 10.0
	cb_norm.content_margin_right = 8.0
	cb_norm.content_margin_top = 4.0
	cb_norm.content_margin_bottom = 4.0
	var cb_hover := cb_norm.duplicate() as StyleBoxFlat
	cb_hover.bg_color = Color("#342015")
	cb_hover.border_color = CHECK_ON_BORDER
	var cb_pressed := cb_norm.duplicate() as StyleBoxFlat
	cb_pressed.bg_color = Color("#3A2416")
	cb_pressed.border_color = brass
	cb_pressed.set_border_width_all(2)
	var cb_dis := cb_norm.duplicate() as StyleBoxFlat
	cb_dis.bg_color = DISABLED_PAPER_BG if surface != "wood" else Color("#1D120C")
	cb_dis.border_color = Color(SEPIA_LINE, 0.55) if surface != "wood" else Color(CHECK_OFF_BORDER, 0.45)
	t.set_stylebox(&"normal", &"CheckButton", cb_norm)
	t.set_stylebox(&"hover", &"CheckButton", cb_hover)
	t.set_stylebox(&"pressed", &"CheckButton", cb_pressed)
	t.set_stylebox(&"hover_pressed", &"CheckButton", cb_hover)
	t.set_stylebox(&"disabled", &"CheckButton", cb_dis)
	t.set_color(&"font_color", &"CheckButton", bone)
	t.set_color(&"font_hover_color", &"CheckButton", bone.lightened(0.1))
	t.set_color(&"font_focus_color", &"CheckButton", bone)
	t.set_color(&"font_pressed_color", &"CheckButton", brass.lightened(0.18))
	t.set_color(&"font_hover_pressed_color", &"CheckButton", brass.lightened(0.18))
	t.set_color(&"font_disabled_color", &"CheckButton", DISABLED_PAPER_INK if surface != "wood" else Color(bone, 0.58))
	t.set_constant(&"h_separation", &"CheckButton", 8)
	t.set_icon(&"unchecked", &"CheckButton", _check_button_icon(false, false))
	t.set_icon(&"checked", &"CheckButton", _check_button_icon(true, false))
	t.set_icon(&"unchecked_disabled", &"CheckButton", _check_button_icon(false, true))
	t.set_icon(&"checked_disabled", &"CheckButton", _check_button_icon(true, true))
	t.set_stylebox(&"tab_focus", &"TabBar", ring)
	t.set_stylebox(&"tab_focus", &"TabContainer", ring)
	# default panels: on wood the HUD plates are the wood plaque with its rivets; on parchment a nested panel is plain
	if surface == "wood":
		var plate: StyleBox = _nine(pieces.get("plaque_wood", {}), wood, errors, 8.0)
		plate.content_margin_left = 12.0
		plate.content_margin_right = 12.0
		plate.content_margin_top = 8.0
		plate.content_margin_bottom = 8.0
		t.set_stylebox(&"panel", &"PanelContainer", plate)
	else:
		var plain := StyleBoxEmpty.new()
		t.set_stylebox(&"panel", &"PanelContainer", plain)
	# bars, the timeline, separators, scroll bars
	var trough: StyleBox = _nine(pieces.get("bar_trough", {}), wood, errors, 3.0)
	t.set_stylebox(&"background", &"ProgressBar", trough)
	var fill := StyleBoxFlat.new()   # progress (cultivation): brass, inside the trough's rim
	fill.bg_color = brass.darkened(0.1)
	fill.set_expand_margin_all(-3.0)
	t.set_stylebox(&"fill", &"ProgressBar", fill)
	t.set_color(&"font_color", &"ProgressBar", bone)
	t.set_color(&"font_outline_color", &"ProgressBar", Color(0, 0, 0, 0.8))
	t.set_constant(&"outline_size", &"ProgressBar", 3)
	t.set_stylebox(&"trough", &"FightStatBar", trough)
	t.set_stylebox(&"slider", &"HSlider", trough)
	var grab := StyleBoxFlat.new()
	grab.bg_color = brass
	grab.set_content_margin_all(2)
	t.set_stylebox(&"grabber_area", &"HSlider", grab)
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", grab)
	var line := StyleBoxLine.new()
	line.color = Color(brass, 0.6)
	line.thickness = 1
	t.set_stylebox(&"separator", &"HSeparator", line)
	# scrollbars: explicit content margins give Godot a crisp ~9-10 px brass thumb over a recessed wood/parchment track
	var thumb_col := Color("#9E7C40")
	var v_track := StyleBoxFlat.new()
	v_track.bg_color = Color(0.08, 0.05, 0.03, 0.55) if surface == "wood" else Color(wood, 0.22)
	v_track.border_color = Color(brass if surface == "wood" else gilt, 0.35)
	v_track.set_border_width_all(1)
	v_track.set_corner_radius_all(4)
	v_track.content_margin_left = 4.0
	v_track.content_margin_right = 4.0
	v_track.content_margin_top = 2.0
	v_track.content_margin_bottom = 2.0
	var v_grab := StyleBoxFlat.new()
	v_grab.bg_color = thumb_col
	v_grab.border_color = brass
	v_grab.set_border_width_all(1)
	v_grab.set_corner_radius_all(3)
	v_grab.set_content_margin_all(4.0)
	var v_grab_hi := v_grab.duplicate() as StyleBoxFlat
	v_grab_hi.bg_color = brass
	v_grab_hi.border_color = Color("#E6C882")
	var v_grab_down := v_grab.duplicate() as StyleBoxFlat
	v_grab_down.bg_color = Color("#7D602E")
	v_grab_down.border_color = brass
	t.set_stylebox(&"scroll", &"VScrollBar", v_track)
	t.set_stylebox(&"scroll_focus", &"VScrollBar", v_track)
	t.set_stylebox(&"grabber", &"VScrollBar", v_grab)
	t.set_stylebox(&"grabber_highlight", &"VScrollBar", v_grab_hi)
	t.set_stylebox(&"grabber_pressed", &"VScrollBar", v_grab_down)
	var h_track := v_track.duplicate() as StyleBoxFlat
	h_track.content_margin_left = 2.0
	h_track.content_margin_right = 2.0
	h_track.content_margin_top = 4.0
	h_track.content_margin_bottom = 4.0
	t.set_stylebox(&"scroll", &"HScrollBar", h_track)
	t.set_stylebox(&"scroll_focus", &"HScrollBar", h_track)
	t.set_stylebox(&"grabber", &"HScrollBar", v_grab)
	t.set_stylebox(&"grabber_highlight", &"HScrollBar", v_grab_hi)
	t.set_stylebox(&"grabber_pressed", &"HScrollBar", v_grab_down)
	# lists and text fields: subtly recessed parchment with a thin sepia hairline (parchment) or a dark recess (wood),
	# ink or bone text, a cinnabar or brass selection band, the double focus ring (art bible 7.12)
	var inset := StyleBoxFlat.new()
	inset.bg_color = c.call("parchment_dark", "#D9C9A3") if surface != "wood" else c.call("recess", "#150D09")
	inset.border_color = Color(SEPIA_LINE, 0.80) if surface != "wood" else Color(brass, 0.55)
	inset.set_border_width_all(1)
	inset.set_corner_radius_all(2)
	inset.set_content_margin_all(6)
	var picked := StyleBoxFlat.new()
	picked.bg_color = Color(c.call("cinnabar", "#84191B"), 0.16) if surface != "wood" else Color(brass, 0.22)
	picked.border_color = c.call("cinnabar", "#84191B") if surface != "wood" else brass
	picked.border_width_left = 3
	for type in [&"ItemList", &"Tree"]:
		t.set_stylebox(&"panel", type, inset)
		t.set_stylebox(&"focus", type, ring)
		t.set_stylebox(&"selected", type, picked)
		t.set_stylebox(&"selected_focus", type, picked)
		t.set_stylebox(&"cursor", type, StyleBoxEmpty.new())
		t.set_stylebox(&"cursor_unfocused", type, StyleBoxEmpty.new())
		t.set_color(&"font_color", type, text_col)
		t.set_color(&"font_selected_color", type, text_col)
		t.set_color(&"font_hovered_color", type, text_col)
		t.set_color(&"guide_color", type, Color(text_col, 0.12))
	var hovered := StyleBoxFlat.new()
	hovered.bg_color = Color(text_col, 0.06)
	t.set_stylebox(&"hovered", &"ItemList", hovered)
	t.set_stylebox(&"normal", &"LineEdit", inset)
	t.set_stylebox(&"focus", &"LineEdit", ring)
	t.set_stylebox(&"read_only", &"LineEdit", inset)
	t.set_color(&"font_color", &"LineEdit", text_col)
	t.set_color(&"font_placeholder_color", &"LineEdit", Color(gilt if surface != "wood" else brass, 0.85))
	t.set_color(&"caret_color", &"LineEdit", text_col)
	t.set_color(&"selection_color", &"LineEdit", Color(brass, 0.35))
	# custom-drawn fight controls read these colours (art bible 7.1, 7.12)
	t.set_color(&"edge", &"FightSlot", c.call("tile_edge", "#1A100B"))
	# an empty slot is a recess in its surface: pressed-in parchment with a gilt dash on paper, a dark hole on wood
	t.set_color(&"dash", &"FightSlot", Color(gilt, 0.7) if surface != "wood" else Color(brass, 0.75))
	t.set_color(&"recess", &"FightSlot", c.call("parchment_recess", "#CDBA8E") if surface != "wood" else c.call("recess", "#150D09"))
	t.set_color(&"ring_outer", &"FightSlot", bone)
	t.set_color(&"ring_inner", &"FightSlot", FOCUS_INNER)
	t.set_color(&"text", &"FightStatBar", bone)
	# dropdown lists (OptionButton, MenuButton and context menus): a rosewood panel with a brass rim, bone text, a brass
	# wash on the hovered item (weak-point review 2026-11-24 #13: they opened in the engine's grey)
	var pop := StyleBoxFlat.new()
	pop.bg_color = Color(wood, 0.97)
	pop.border_color = brass
	pop.set_border_width_all(2)
	pop.set_corner_radius_all(3)
	pop.set_content_margin_all(6.0)
	t.set_stylebox(&"panel", &"PopupMenu", pop)
	var pop_hover := StyleBoxFlat.new()
	pop_hover.bg_color = Color(brass, 0.28)
	pop_hover.set_corner_radius_all(2)
	t.set_stylebox(&"hover", &"PopupMenu", pop_hover)
	var pop_sep := StyleBoxLine.new()
	pop_sep.color = Color(brass, 0.5)
	pop_sep.thickness = 1
	t.set_stylebox(&"separator", &"PopupMenu", pop_sep)
	t.set_color(&"font_color", &"PopupMenu", bone)
	t.set_color(&"font_hover_color", &"PopupMenu", Color.WHITE)
	t.set_color(&"font_disabled_color", &"PopupMenu", Color(bone, 0.45))
	t.set_color(&"font_accelerator_color", &"PopupMenu", Color(brass, 0.85))
	t.set_color(&"font_separator_color", &"PopupMenu", brass)
	t.set_constant(&"v_separation", &"PopupMenu", 8)
	t.set_constant(&"h_separation", &"PopupMenu", 8)
	t.set_font_size(&"font_size", &"PopupMenu", size_of.call("body", 16))
	# radio and check indicators: light antique-brass outline (>= 4.5:1 against rosewood) when unchecked, bright brass
	# ring + warm bone center/checkmark when checked (never Godot's near-black default icons on dark wood)
	var pop_unchecked: Color = POPUP_ICON_UNCHECKED
	t.set_icon(&"radio_unchecked", &"PopupMenu", _popup_radio_icon(false, pop_unchecked, bone))
	t.set_icon(&"radio_checked", &"PopupMenu", _popup_radio_icon(true, brass, bone))
	t.set_icon(&"radio_unchecked_disabled", &"PopupMenu", _popup_radio_icon(false, Color(pop_unchecked, 0.55), Color(bone, 0.55)))
	t.set_icon(&"radio_checked_disabled", &"PopupMenu", _popup_radio_icon(true, Color(brass, 0.55), Color(bone, 0.55)))
	t.set_icon(&"unchecked", &"PopupMenu", _popup_check_icon(false, pop_unchecked, bone))
	t.set_icon(&"checked", &"PopupMenu", _popup_check_icon(true, brass, bone))
	t.set_icon(&"unchecked_disabled", &"PopupMenu", _popup_check_icon(false, Color(pop_unchecked, 0.55), Color(bone, 0.55)))
	t.set_icon(&"checked_disabled", &"PopupMenu", _popup_check_icon(true, Color(brass, 0.55), Color(bone, 0.55)))
	return {"theme": t, "errors": errors, "fonts": {"body": body, "strong": strong, "heading": heading}}


## Reads the kit manifest at [param path]; appends to [param errors] and returns {} when it cannot.
static func load_kit(path: String, errors: PackedStringArray) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("kit manifest missing: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		errors.append("kit manifest unreadable: " + path)
		return {}
	return parsed


## A FontVariation of [param base] at [param weight] (the variable font's wght axis), with tabular figures when
## [param tnum] (art bible 7.11: numbers use tabular digits). A null base gives the engine's fallback font.
static func variation(base: Font, weight: int, tnum: bool) -> FontVariation:
	var ts := TextServerManager.get_primary_interface()
	var fv := FontVariation.new()
	if base != null:
		fv.base_font = base
	fv.variation_opentype = {ts.name_to_tag("wght"): weight}
	if tnum:
		fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	return fv


## The double focus ring (art bible 7.12): warm bone (#E8D9B5) 2 px outer ring + crisp dark ink (#1C120C) 2 px inner
## ring rendered via a 9-slice StyleBoxTexture so both concentric strokes stay sharp at every control size on wood and
## parchment.
static func focus_ring(outer: Color = FOCUS_OUTER, inner: Color = FOCUS_INNER) -> StyleBoxTexture:
	const SZ := 16
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in SZ:
		for x in SZ:
			var dx: int = mini(x, SZ - 1 - x)
			var dy: int = mini(y, SZ - 1 - y)
			var d: int = mini(dx, dy)
			if d == 0:
				if dx + dy > 0:   # soften extreme 1 px outer corners
					img.set_pixel(x, y, outer)
			elif d == 1:
				img.set_pixel(x, y, outer)
			elif d == 2 or d == 3:
				img.set_pixel(x, y, inner)
	var ring := StyleBoxTexture.new()
	ring.texture = ImageTexture.create_from_image(img)
	ring.draw_center = false
	ring.texture_margin_left = 6.0
	ring.texture_margin_top = 6.0
	ring.texture_margin_right = 6.0
	ring.texture_margin_bottom = 6.0
	ring.expand_margin_left = 3.0
	ring.expand_margin_top = 3.0
	ring.expand_margin_right = 3.0
	ring.expand_margin_bottom = 3.0
	ring.set_meta(&"ring_outer", outer)
	ring.set_meta(&"ring_inner", inner)
	return ring


## A 16×16 radio indicator for dark rosewood PopupMenu surfaces: warm antique-brass/bone (#9C8356) ring when unchecked
## (>= 4.5:1 against #2A1A12) and bright brass (#C9A25A) ring with warm bone (#E8D9B5) centre dot when checked.
static func _popup_radio_icon(checked: bool, ring_col: Color, dot_col: Color) -> ImageTexture:
	const SZ := 16
	const CTR := 7.5
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var well := Color(0.08, 0.05, 0.03, 0.45 * ring_col.a)
	for y in SZ:
		for x in SZ:
			var d: float = Vector2(float(x) - CTR, float(y) - CTR).length()
			if d <= 6.5:
				var col := Color(0, 0, 0, 0)
				if d >= 4.4 and d <= 6.0:
					col = ring_col
				elif d > 6.0 and d < 6.5:
					col = Color(ring_col.r, ring_col.g, ring_col.b, ring_col.a * clampf((6.5 - d) / 0.5, 0.0, 1.0))
				elif d < 4.4:
					col = well
					if d > 3.9:
						col = col.lerp(ring_col, clampf((d - 3.9) / 0.5, 0.0, 1.0))
					if checked and d <= 3.1:
						var a_dot: float = 1.0 if d <= 2.5 else clampf((3.1 - d) / 0.6, 0.0, 1.0)
						col = col.lerp(dot_col, a_dot)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## A 16×16 checkbox indicator for dark rosewood PopupMenu surfaces: warm antique-brass/bone (#9C8356) outline when
## unchecked (>= 4.5:1 against #2A1A12) and bright brass (#C9A25A) frame with warm bone (#E8D9B5) checkmark when checked.
static func _popup_check_icon(checked: bool, border_col: Color, mark_col: Color) -> ImageTexture:
	const SZ := 16
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var well := Color(0.08, 0.05, 0.03, 0.45 * border_col.a)
	var fill := Color(border_col.r, border_col.g, border_col.b, 0.22 * border_col.a) if checked else well
	for y in range(2, 14):
		for x in range(2, 14):
			var on_x: bool = x == 2 or x == 13
			var on_y: bool = y == 2 or y == 13
			if on_x and on_y:
				continue   # 1px softened corners
			elif on_x or on_y:
				img.set_pixel(x, y, border_col)
			else:
				img.set_pixel(x, y, fill)
	if checked:
		var pts: Array[Vector2i] = [
			Vector2i(4, 8), Vector2i(4, 9),
			Vector2i(5, 9), Vector2i(5, 10),
			Vector2i(6, 10), Vector2i(6, 11),
			Vector2i(7, 9), Vector2i(7, 10),
			Vector2i(8, 8), Vector2i(8, 9),
			Vector2i(9, 7), Vector2i(9, 8),
			Vector2i(10, 6), Vector2i(10, 7),
			Vector2i(11, 5), Vector2i(11, 6),
		]
		for pt in pts:
			img.set_pixel(pt.x, pt.y, mark_col)
	return ImageTexture.create_from_image(img)


## A 38×20 pill switch icon for CheckButton: high-contrast dark recessed track + crisp antique-brass border + distinct
## left warm-bone knob when off, lit antique-brass track + bright ivory right knob when on.
static func _check_button_icon(checked: bool, disabled: bool = false) -> ImageTexture:
	const W := 38
	const H := 20
	const R := 9.0
	const LEFT_CX := 10.0
	const RIGHT_CX := 28.0
	const CY := 9.5
	var alpha: float = 0.55 if disabled else 1.0
	var track_col := Color(CHECK_ON_TRACK if checked else CHECK_OFF_TRACK, alpha)
	var border_col := Color(CHECK_ON_BORDER if checked else CHECK_OFF_BORDER, alpha)
	var knob_col := Color(CHECK_ON_KNOB if checked else CHECK_OFF_KNOB, alpha)
	var rim_col := Color(FOCUS_INNER, 0.85 * alpha)
	var knob_cx: float = RIGHT_CX if checked else LEFT_CX
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in H:
		var fy: float = float(y)
		for x in W:
			var fx: float = float(x)
			# Signed distance to capsule spanning x = [LEFT_CX..RIGHT_CX], y = CY, radius R.
			var clamped_x: float = clampf(fx, LEFT_CX, RIGHT_CX)
			var cap_d: float = Vector2(fx - clamped_x, fy - CY).length()
			if cap_d > R + 0.5:
				continue
			var col := Color(0, 0, 0, 0)
			if cap_d >= R - 1.7:
				var aa: float = clampf((R + 0.5 - cap_d) / 0.8, 0.0, 1.0)
				col = Color(border_col.r, border_col.g, border_col.b, border_col.a * aa)
			else:
				col = track_col
			var kd: float = Vector2(fx - knob_cx, fy - CY).length()
			if kd <= 6.6:
				if kd <= 5.4:
					col = knob_col
				elif kd <= 6.2:
					col = rim_col
				else:
					col = col.lerp(rim_col, clampf((6.6 - kd) / 0.4, 0.0, 1.0))
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _variation(t: Theme, type: StringName, base: StringName) -> void:
	t.set_type_variation(type, base)


static func _load_font(path: String, errors: PackedStringArray) -> Font:
	if path == "" or not ResourceLoader.exists(path):
		errors.append("font missing: " + path)
		return null
	return load(path) as Font


static func _texture(rel: String, errors: PackedStringArray) -> Texture2D:
	var path: String = "res://assets/ui/" + rel
	if rel == "" or not ResourceLoader.exists(path):
		errors.append("texture missing: " + path)
		return null
	return load(path) as Texture2D


## The 1x file of a kit piece ("frames/frame_window.png" -> "frames/frame_window_1x.png").
static func _one_x(piece: Dictionary) -> String:
	var f: String = str(piece.get("file", ""))
	return f.get_basename() + "_1x." + f.get_extension() if f != "" else ""


## A nine-slice StyleBoxTexture of a kit piece at 1x, or a flat fallback in [param fallback] (reported in errors).
static func _nine(piece: Dictionary, fallback: Color, errors: PackedStringArray, pad: float) -> StyleBox:
	var tex: Texture2D = _texture(_one_x(piece), errors)
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = fallback
		flat.set_content_margin_all(pad)
		return flat
	var m: Array = piece.get("margins", [0, 0, 0, 0])
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = float(m[0]) / 2.0
	sb.texture_margin_top = float(m[1]) / 2.0
	sb.texture_margin_right = float(m[2]) / 2.0
	sb.texture_margin_bottom = float(m[3]) / 2.0
	sb.content_margin_left = maxf(pad, float(m[0]) / 4.0)
	sb.content_margin_right = maxf(pad, float(m[2]) / 4.0)
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


## The window frame: the lattice ends stay fixed, the body stretches; content sits inside the 8 px border, below
## the decorative title bar (titles go in the body, art bible 7.10). [param body] false draws the frame only.
static func _frame(piece: Dictionary, fallback: Color, errors: PackedStringArray, body: bool) -> StyleBox:
	var sb: StyleBox = _nine(piece, fallback, errors, 10.0)
	if sb is StyleBoxTexture:
		var m: Array = piece.get("margins", [0, 0, 0, 0])
		var border: float = float(piece.get("border_1x", 8.0))
		sb.content_margin_left = border + 10.0
		sb.content_margin_right = border + 10.0
		sb.content_margin_top = float(m[1]) / 2.0 + 6.0
		sb.content_margin_bottom = float(m[3]) / 2.0 + 8.0
		(sb as StyleBoxTexture).draw_center = body
	return sb


## A flat inset tiled with [param tex_path] (parchment or rosewood), or a flat colour when it is missing.
static func _tiled(tex_path: String, fallback: Color, pad: float, errors: PackedStringArray) -> StyleBox:
	var tex: Texture2D = null
	if tex_path != "":
		if ResourceLoader.exists(tex_path):
			tex = load(tex_path)
		else:
			errors.append("texture missing: " + tex_path)
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = fallback
		flat.set_content_margin_all(pad)
		return flat
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.set_content_margin_all(pad)
	return sb


## A copy of [param sb] tinted by [param tint] (and pushed down [param down] px), for the hover, pressed and
## disabled states of one plaque texture.
static func _modulated(sb: StyleBox, tint: Color, down: int) -> StyleBox:
	var copy: StyleBox = sb.duplicate()
	if copy is StyleBoxTexture:
		(copy as StyleBoxTexture).modulate_color = tint
	elif copy is StyleBoxFlat:
		(copy as StyleBoxFlat).bg_color = (copy as StyleBoxFlat).bg_color * tint
	copy.content_margin_top += down
	copy.content_margin_bottom -= down
	return copy
