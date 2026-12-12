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

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const _UiThemeAssets := preload("res://src/ui/theme/ui_theme_assets.gd")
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

## Canonical Art Bible §7.5 element chip backing & emblem core (strictly #0B0D10 — forbids #2A1A12 / #1B120C
## standalone backing for Water #2A50E0 [2.65:1] and Darkness #8A3AB8 [2.69:1]; >= 3.08:1 across all 11 hues).
const ELEMENT_CHIP_BG := Color("#0B0D10")
const ELEMENT_CHIP_BORDER := Color("#1E2227")
const ELEMENT_CORE_WHITE := Color("#F4F1E8")
const ELEMENT_ORDER := ["kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am", "hon_don"]
const ELEMENT_HUES := {
	"kim": {"label": "Kim", "en": "Metal", "shape": "ingot", "glyph": "金", "color": Color("#FFFFFF")},
	"moc": {"label": "Mộc", "en": "Wood", "shape": "leaf", "glyph": "木", "color": Color("#22B07A")},
	"thuy": {"label": "Thủy", "en": "Water", "shape": "drop", "glyph": "水", "color": Color("#2A50E0")},
	"hoa": {"label": "Hỏa", "en": "Fire", "shape": "flame", "glyph": "火", "color": Color("#FF7A1A")},
	"tho": {"label": "Thổ", "en": "Earth", "shape": "mountain", "glyph": "土", "color": Color("#B47A40")},
	"bang": {"label": "Băng", "en": "Ice", "shape": "crystal", "glyph": "冰", "color": Color("#C8F8FF")},
	"loi": {"label": "Lôi", "en": "Lightning", "shape": "bolt", "glyph": "雷", "color": Color("#B060FF")},
	"phong": {"label": "Phong", "en": "Wind", "shape": "curls", "glyph": "風", "color": Color("#B5F5E0")},
	"quang": {"label": "Quang", "en": "Light", "shape": "sun", "glyph": "光", "color": Color("#FFFBE0")},
	"am": {"label": "Ám", "en": "Darkness", "shape": "crescent", "glyph": "暗", "color": Color("#8A3AB8")},
	"hon_don": {"label": "Hỗn Độn", "en": "Chaos", "shape": "spiral", "glyph": "混", "color": Color("#C02CA8")},
}
## Red-green colourblind (Protanopia + Deuteranopia) swap palette for all 11 §7.5 element hues on #0B0D10.
## Separates Hỏa/Mộc/Thổ & variants cleanly while maintaining >= 4.0:1 WCAG SC 1.4.11 non-text contrast on #0B0D10.
const ELEMENT_HUES_CB_RED_GREEN := {
	"kim": Color("#FFFFFF"),
	"moc": Color("#00B4D8"),
	"thuy": Color("#3B6EF5"),
	"hoa": Color("#FF8C00"),
	"tho": Color("#D4A359"),
	"bang": Color("#D6F8FF"),
	"loi": Color("#F0E442"),
	"phong": Color("#9AD0EC"),
	"quang": Color("#FFFBE0"),
	"am": Color("#9B59D0"),
	"hon_don": Color("#E056B8"),
}

## Canonical Art Bible §4 rarity ladder (Phàm..Thánh): regular-weight ink on #E3D4AE parchment (>= 5.5:1) + bar fills.
const RARITY_WORDS := ["Phàm", "Hạ", "Trung", "Thượng", "Cực", "Thánh"]
const RARITY_COLORS_PAPER := [
	Color("#2B2118"), Color("#14523B"), Color("#1F4580"), Color("#5E2A84"), Color("#5E4316"), Color("#7A1030")
]
const RARITY_COLORS_PAPER_CB := [
	Color("#2B2118"), Color("#1B5A8C"), Color("#2E3A87"), Color("#6C2B8A"), Color("#6E4600"), Color("#8F2600")
]
const RARITY_BAR_COLORS := [
	Color("#6B5B4A"), Color("#1F7A54"), Color("#2A5DA8"), Color("#7A3CA6"), Color("#A67724"), Color("#9B1B3B")
]
const RARITY_BAR_COLORS_CB := [
	Color("#63594E"), Color("#2B7BBA"), Color("#1F4580"), Color("#8E44AD"), Color("#D99B26"), Color("#B34700")
]

## Semantic on-parchment & on-wood polarity colours (normal jade/cinnabar vs Okabe-Ito red-green swap blue/vermilion).
const SEMANTIC_GOOD_PAPER := Color("#14523B")
const SEMANTIC_GOOD_PAPER_CB := Color("#1B5A8C")
const SEMANTIC_BAD_PAPER := Color("#84191B")
const SEMANTIC_BAD_PAPER_CB := Color("#8F3500")  # >= 5.2:1 on #E3D4AE parchment & #E8D2AA warn banner
const SEMANTIC_WARN_PAPER := Color("#6E4600")
const SEMANTIC_WARN_PAPER_CB := Color("#6E4600")
const SEMANTIC_GOOD_BG := Color("#D1E0D4")
const SEMANTIC_GOOD_BG_CB := Color("#D2E2EF")
const SEMANTIC_GOOD_WOOD := Color("#6BE87D")
const SEMANTIC_GOOD_WOOD_CB := Color("#5EC2F5")
const SEMANTIC_BAD_WOOD := Color("#F07278")
const SEMANTIC_BAD_WOOD_CB := Color("#FF9E44")
const SEMANTIC_WARN_WOOD := Color("#E8C268")
const SEMANTIC_WARN_WOOD_CB := Color("#E8C268")
const SEMANTIC_GOOD_BAR := Color("#36A864")
const SEMANTIC_GOOD_BAR_CB := Color("#2B7BBA")
const SEMANTIC_BAD_BAR := Color("#D94A4E")
const SEMANTIC_BAD_BAR_CB := Color("#D55E00")

static var _element_icon_cache: Dictionary = {}  # "elem_id|cb" -> Texture2D (cached once, 0 per-frame alloc)
static var _kit_cache: Dictionary = {}  # KIT_DEFAULT -> parsed pieces Dictionary (for ornament helpers)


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
	var c := func(key: String, fallback: String) -> Color:
		return Color.from_string(str(pal.get(key, fallback)), Color(fallback))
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
	var italic_path: String = str(fonts_cfg.get("body_italic", fonts_cfg.get("italic", "")))
	var italic_base: Font = _load_font(italic_path, errors) if italic_path != "" else body_base
	var head_base: Font = _load_font(str(fonts_cfg.get("heading", "")), errors)
	var cjk_path: String = str(fonts_cfg.get("cjk_fallback", ""))
	var cjk_fallback: Font = _load_font(cjk_path, errors) if cjk_path != "" else null
	var sym_path: String = str(fonts_cfg.get("symbol_fallback", ""))
	var symbol_fallback: Font = _load_font(sym_path, errors) if sym_path != "" else null
	var fallbacks: Array[Font] = []
	if cjk_fallback != null:
		fallbacks.append(cjk_fallback)
	if symbol_fallback != null:
		fallbacks.append(symbol_fallback)
	var body_w: int = int(fonts_cfg.get("body_weight", 400))
	var strong_w: int = int(fonts_cfg.get("strong_weight", 600))
	var head_w: int = int(fonts_cfg.get("heading_weight", 600))
	var head_sp_top: int = int(fonts_cfg.get("heading_spacing_top", 3))
	var head_line_sp: int = int(fonts_cfg.get("heading_line_spacing", 2))
	var title_line_sp: int = int(fonts_cfg.get("title_line_spacing", 3))
	var body: Font = variation(body_base, body_w, true, fallbacks)
	var strong: Font = variation(body_base, strong_w, true, fallbacks)
	var italics: Font = variation(italic_base if italic_base != null else body_base, body_w, true, fallbacks)
	var bold_italics: Font = variation(italic_base if italic_base != null else body_base, strong_w, true, fallbacks)
	var heading: Font = variation(head_base, head_w, false, fallbacks, head_sp_top)
	var t := Theme.new()
	t.default_font = body
	t.default_font_size = size_of.call("body", 16)
	# labels
	var text_col: Color = bone if surface == "wood" else ink
	t.set_color(&"font_color", &"Label", text_col)
	t.set_constant(&"line_spacing", &"Label", 0)
	for lspec in [
		[&"WoodLabel", null, 0, bone, 0],
		[&"HeadingLabel", heading, size_of.call("heading", 22), null, head_line_sp],
		[&"TitleLabel", heading, size_of.call("title", 28), null, title_line_sp],
		[&"WoodHeading", heading, size_of.call("heading", 22), brass, head_line_sp],
		[&"RowLabel", strong, size_of.call("small", 14), gilt, -1],
		[&"WoodRowLabel", strong, size_of.call("small", 14), brass, -1],
	]:
		var lt: StringName = lspec[0]
		_variation(t, lt, &"Label")
		if lspec[1] != null:
			t.set_font(&"font", lt, lspec[1])
		if int(lspec[2]) > 0:
			t.set_font_size(&"font_size", lt, int(lspec[2]))
		if lspec[3] != null:
			t.set_color(&"font_color", lt, lspec[3])
		t.set_constant(&"line_spacing", lt, int(lspec[4]))
	t.set_color(&"default_color", &"RichTextLabel", text_col)
	t.set_font(&"normal_font", &"RichTextLabel", body)
	t.set_font(&"bold_font", &"RichTextLabel", strong)
	t.set_font(&"italics_font", &"RichTextLabel", italics)
	t.set_font(&"bold_italics_font", &"RichTextLabel", bold_italics)
	t.set_constant(&"line_separation", &"RichTextLabel", 2)
	for rspec in [[&"PaperRichText", ink], [&"WoodRichText", bone]]:
		var rt: StringName = rspec[0]
		_variation(t, rt, &"RichTextLabel")
		t.set_color(&"default_color", rt, rspec[1])
		t.set_font(&"normal_font", rt, body)
		t.set_font(&"bold_font", rt, strong)
		t.set_font(&"italics_font", rt, italics)
		t.set_font(&"bold_italics_font", rt, bold_italics)
		t.set_constant(&"line_separation", rt, 2)

	var link_col: Color = c.call("cinnabar_light", "#E88A78") if surface == "wood" else c.call("cinnabar", "#84191B")
	var link_hover: Color = bone if surface == "wood" else ink
	var ring: StyleBox = focus_ring(bone, FOCUS_INNER)
	for lc in [
		[&"font_color", link_col],
		[&"font_hover_color", link_hover],
		[&"font_focus_color", link_hover],
		[&"font_pressed_color", link_col],
		[&"font_hover_pressed_color", link_hover],
		[&"font_disabled_color", Color(bone, 0.62) if surface == "wood" else Color("#4A3929")]
	]:
		t.set_color(lc[0], &"LinkButton", lc[1])
	t.set_stylebox(&"focus", &"LinkButton", ring)

	# panels
	for pspec in [
		[&"WindowPanel", _frame(pieces.get("frame_window", {}), paper, errors, true)],
		[&"BoardPanel", _frame(pieces.get("frame_board", pieces.get("frame_window", {})), paper, errors, false)],
		[&"PaperPanel", _tiled(str(cfg.get("paper_texture", "")), paper, 8.0, errors)],
		[&"WoodPanel", _tiled(str(cfg.get("wood_texture", "")), wood, 6.0, errors)],
		[
			&"SectionPanel",
			_W.sb(
				PARCHMENT_RECESS if surface != "wood" else Color("#241710"),
				SEPIA_LINE if surface != "wood" else Color("#8A6D3B"),
				1,
				2,
				8.0,
				8.0
			)
		],
		[&"TooltipPanel", _nine(pieces.get("card_tooltip", {}), paper, errors, 12.0)],
	]:
		t.set_stylebox(&"panel", pspec[0], pspec[1])
		_variation(t, pspec[0], &"PanelContainer")

	# buttons
	var st: Dictionary = cfg.get("states", {})
	var mod := func(key: String, fallback: Array) -> Color:
		var v: Array = st.get(key, fallback)
		return Color(float(v[0]), float(v[1]), float(v[2]))
	var off_paper := _W.sb(DISABLED_PAPER_BG, Color(SEPIA_LINE, 0.55), 1, 3, 6.0, 6.0)
	for spec in [
		[&"Button", pieces.get("plaque_wood", {}), wood],
		[&"CommitButton", pieces.get("plaque_cinnabar", {}), c.call("cinnabar", "#84191B")]
	]:
		var type: StringName = spec[0]
		if type != &"Button":
			_variation(t, type, &"Button")
		var normal: StyleBox = _nine(spec[1], spec[2], errors, 6.0)
		var prs: StyleBox = _modulated(normal, mod.call("pressed", [0.78, 0.74, 0.7]), 1)
		t.set_stylebox(&"normal", type, normal)
		t.set_stylebox(&"hover", type, _modulated(normal, mod.call("hover", [1.18, 1.14, 1.05]), 0))
		t.set_stylebox(&"pressed", type, prs)
		t.set_stylebox(&"hover_pressed", type, prs)
		t.set_stylebox(
			&"disabled",
			type,
			off_paper if surface != "wood" else _modulated(normal, mod.call("disabled", [0.55, 0.52, 0.5]), 0)
		)
		t.set_stylebox(&"focus", type, ring)
		t.set_color(&"font_color", type, bone)
		t.set_color(&"font_hover_color", type, bone.lightened(0.1))
		t.set_color(&"font_focus_color", type, bone)
		t.set_color(&"font_pressed_color", type, brass.lightened(0.15))
		t.set_color(&"font_hover_pressed_color", type, brass.lightened(0.15))
		t.set_color(&"font_disabled_color", type, DISABLED_PAPER_INK if surface != "wood" else Color(bone, 0.62))

	_variation(t, &"TextButton", &"Button")
	var flat := StyleBoxEmpty.new()
	flat.set_content_margin_all(4.0)
	var under := _W.sb(Color(0, 0, 0, 0), brass, 0, 0, 4.0, 4.0)
	under.border_width_bottom = 2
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

	var cb_norm := _W.sb(Color("#24160E"), CHECK_OFF_BORDER, 1, 4, 10.0, 4.0)
	cb_norm.content_margin_right = 8.0
	var cb_hover := _W.sb_dup(cb_norm, Color("#342015"), CHECK_ON_BORDER)
	var cb_pressed := _W.sb_dup(cb_norm, Color("#3A2416"), brass, 2)
	var cb_dis := _W.sb_dup(
		cb_norm,
		DISABLED_PAPER_BG if surface != "wood" else Color("#1D120C"),
		Color(SEPIA_LINE, 0.55) if surface != "wood" else Color(CHECK_OFF_BORDER, 0.45)
	)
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

	if surface == "wood":
		var plate: StyleBox = _nine(pieces.get("plaque_wood", {}), wood, errors, 8.0)
		plate.content_margin_left = 12.0
		plate.content_margin_right = 12.0
		plate.content_margin_top = 8.0
		plate.content_margin_bottom = 8.0
		t.set_stylebox(&"panel", &"PanelContainer", plate)
	else:
		t.set_stylebox(&"panel", &"PanelContainer", StyleBoxEmpty.new())

	# bars, separators, scroll bars
	var trough: StyleBox = _nine(pieces.get("bar_trough", {}), wood, errors, 3.0)
	t.set_stylebox(&"background", &"ProgressBar", trough)
	var fill := _W.sb(brass.darkened(0.1))
	fill.set_expand_margin_all(-3.0)
	t.set_stylebox(&"fill", &"ProgressBar", fill)
	t.set_color(&"font_color", &"ProgressBar", bone)
	t.set_color(&"font_outline_color", &"ProgressBar", Color(0, 0, 0, 0.8))
	t.set_constant(&"outline_size", &"ProgressBar", 3)
	t.set_stylebox(&"trough", &"FightStatBar", trough)
	t.set_stylebox(&"slider", &"HSlider", trough)
	var grab := _W.sb(brass, Color.TRANSPARENT, 0, 0, 2.0, 2.0)
	t.set_stylebox(&"grabber_area", &"HSlider", grab)
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", grab)
	var line := StyleBoxLine.new()
	line.color = Color(brass, 0.6)
	line.thickness = 2
	t.set_stylebox(&"separator", &"HSeparator", line)

	var v_track := _W.sb(
		Color(0.08, 0.05, 0.03, 0.55) if surface == "wood" else Color(wood, 0.22),
		Color(brass if surface == "wood" else gilt, 0.35),
		1,
		4,
		4.0,
		2.0
	)
	var h_track := _W.sb(v_track.bg_color, v_track.border_color, 1, 4, 2.0, 4.0)
	var v_grab := _W.sb(Color("#9E7C40"), brass, 1, 3, 4.0, 4.0)
	var v_grab_hi := _W.sb_dup(v_grab, brass, Color("#E6C882"))
	var v_grab_down := _W.sb_dup(v_grab, Color("#7D602E"), brass)
	for sb_pair in [[&"VScrollBar", v_track], [&"HScrollBar", h_track]]:
		var stype: StringName = sb_pair[0]
		t.set_stylebox(&"scroll", stype, sb_pair[1])
		t.set_stylebox(&"scroll_focus", stype, sb_pair[1])
		t.set_stylebox(&"grabber", stype, v_grab)
		t.set_stylebox(&"grabber_highlight", stype, v_grab_hi)
		t.set_stylebox(&"grabber_pressed", stype, v_grab_down)

	var inset := _W.sb(
		c.call("parchment_dark", "#D9C9A3") if surface != "wood" else c.call("recess", "#150D09"),
		Color(SEPIA_LINE, 0.80) if surface != "wood" else Color(brass, 0.55),
		1,
		2,
		6.0,
		6.0
	)
	var picked := _W.sb(
		Color(c.call("cinnabar", "#84191B"), 0.16) if surface != "wood" else Color(brass, 0.22),
		c.call("cinnabar", "#84191B") if surface != "wood" else brass
	)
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
	t.set_stylebox(&"hovered", &"ItemList", _W.sb(Color(text_col, 0.06)))
	t.set_stylebox(&"normal", &"LineEdit", inset)
	t.set_stylebox(&"focus", &"LineEdit", ring)
	t.set_stylebox(&"read_only", &"LineEdit", inset)
	t.set_color(&"font_color", &"LineEdit", text_col)
	t.set_color(&"font_placeholder_color", &"LineEdit", Color(gilt if surface != "wood" else brass, 0.85))
	t.set_color(&"caret_color", &"LineEdit", text_col)
	t.set_color(&"selection_color", &"LineEdit", Color(brass, 0.35))

	t.set_color(&"edge", &"FightSlot", c.call("tile_edge", "#1A100B"))
	t.set_color(&"dash", &"FightSlot", Color(gilt, 0.7) if surface != "wood" else Color(brass, 0.75))
	t.set_color(
		&"recess",
		&"FightSlot",
		c.call("parchment_recess", "#CDBA8E") if surface != "wood" else c.call("recess", "#150D09")
	)
	t.set_color(&"ring_outer", &"FightSlot", bone)
	t.set_color(&"ring_inner", &"FightSlot", FOCUS_INNER)
	t.set_color(&"text", &"FightStatBar", bone)

	t.set_stylebox(&"panel", &"PopupMenu", _W.sb(Color(wood, 0.97), brass, 2, 3, 6.0, 6.0))
	t.set_stylebox(&"hover", &"PopupMenu", _W.sb(Color(brass, 0.28), Color.TRANSPARENT, 0, 2))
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
	var pop_u: Color = POPUP_ICON_UNCHECKED
	for ispec in [
		[&"radio_unchecked", false, pop_u, bone, true],
		[&"radio_checked", true, brass, bone, true],
		[&"radio_unchecked_disabled", false, Color(pop_u, 0.55), Color(bone, 0.55), true],
		[&"radio_checked_disabled", true, Color(brass, 0.55), Color(bone, 0.55), true],
		[&"unchecked", false, pop_u, bone, false],
		[&"checked", true, brass, bone, false],
		[&"unchecked_disabled", false, Color(pop_u, 0.55), Color(bone, 0.55), false],
		[&"checked_disabled", true, Color(brass, 0.55), Color(bone, 0.55), false],
	]:
		t.set_icon(
			ispec[0],
			&"PopupMenu",
			(
				_popup_radio_icon(ispec[1], ispec[2], ispec[3])
				if ispec[4]
				else _popup_check_icon(ispec[1], ispec[2], ispec[3])
			)
		)
	return {
		"theme": t,
		"errors": errors,
		"fonts":
		{
			"body": body,
			"strong": strong,
			"italics": italics,
			"bold_italics": bold_italics,
			"heading": heading,
			"cjk_fallback": cjk_fallback,
			"symbol_fallback": symbol_fallback,
		},
	}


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


static func _default_kit_pieces(errors: PackedStringArray) -> Dictionary:
	if _kit_cache.is_empty():
		var kit: Dictionary = load_kit(KIT_DEFAULT, errors)
		if not kit.is_empty():
			_kit_cache = Dictionary(kit.get("pieces", {}))
	return _kit_cache


## Builds a carved dark-rosewood header ribbon nine-slice [StyleBox] from `assets/ui/kit.json` (`header_ribbon_wood`).
static func header_ribbon_stylebox(errors: PackedStringArray = PackedStringArray()) -> StyleBox:
	var pieces: Dictionary = _default_kit_pieces(errors)
	return _nine(Dictionary(pieces.get("header_ribbon_wood", {})), Color("#24150E"), errors, 6.0)


## Builds a rarity-tinted ribbon nine-slice [StyleBox] from `assets/ui/kit.json` (`rarity_ribbon_mask`).
static func rarity_ribbon_stylebox(
	rarity_idx: int, cb: bool = false, errors: PackedStringArray = PackedStringArray()
) -> StyleBox:
	var pieces: Dictionary = _default_kit_pieces(errors)
	var col: Color = rarity_bar_color(rarity_idx, cb)
	var sb: StyleBox = _nine(Dictionary(pieces.get("rarity_ribbon_mask", {})), col, errors, 4.0)
	if sb is StyleBoxTexture:
		(sb as StyleBoxTexture).modulate_color = col
	elif sb is _UiThemeAssets.HiDpiNineSliceStyleBox:
		(sb as _UiThemeAssets.HiDpiNineSliceStyleBox).modulate_color = col
	return sb


## A FontVariation of [param base] at [param weight] (the variable font's wght axis), with tabular figures when
## [param tnum] (art bible 7.11: numbers use tabular digits), optional ordered [param fallbacks] (CJK serif +
## geometric symbols), and optional [param spacing_top] headroom for stacked Vietnamese diacritics.
static func variation(
	base: Font, weight: int, tnum: bool, fallbacks: Array[Font] = [], spacing_top: int = 0
) -> FontVariation:
	var ts := TextServerManager.get_primary_interface()
	var fv := FontVariation.new()
	if base != null:
		fv.base_font = base
	fv.variation_opentype = {ts.name_to_tag("wght"): weight}
	if tnum:
		fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	if not fallbacks.is_empty():
		fv.fallbacks = fallbacks.duplicate()
	if spacing_top != 0:
		fv.spacing_top = spacing_top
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
				if dx + dy > 0:  # soften extreme 1 px outer corners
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
				continue  # 1px softened corners
			elif on_x or on_y:
				img.set_pixel(x, y, border_col)
			else:
				img.set_pixel(x, y, fill)
	if checked:
		var pts: Array[Vector2i] = [
			Vector2i(4, 8),
			Vector2i(4, 9),
			Vector2i(5, 9),
			Vector2i(5, 10),
			Vector2i(6, 10),
			Vector2i(6, 11),
			Vector2i(7, 9),
			Vector2i(7, 10),
			Vector2i(8, 8),
			Vector2i(8, 9),
			Vector2i(9, 7),
			Vector2i(9, 8),
			Vector2i(10, 6),
			Vector2i(10, 7),
			Vector2i(11, 5),
			Vector2i(11, 6),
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


## A nine-slice StyleBox of a kit piece (2x HiDPI when UiScale >= 1.5, else 1x), or a flat fallback in [param fallback].
static func _nine(piece: Dictionary, fallback: Color, errors: PackedStringArray, pad: float) -> StyleBox:
	if piece.is_empty():
		errors.append("texture missing: res://assets/ui/")
		var flat := StyleBoxFlat.new()
		flat.bg_color = fallback
		flat.set_content_margin_all(pad)
		return flat
	return _UiThemeAssets.build_nine_slice(piece, fallback, pad, -1.0, errors, true)


## The window frame: the lattice ends stay fixed, the body stretches; content sits inside the 8 px border, below
## the decorative title bar (titles go in the body, art bible 7.10). [param body] false draws the frame only.
static func _frame(piece: Dictionary, fallback: Color, errors: PackedStringArray, body: bool) -> StyleBox:
	var sb: StyleBox = _nine(piece, fallback, errors, 10.0)
	if sb is StyleBoxTexture or sb is _UiThemeAssets.HiDpiNineSliceStyleBox:
		var m: Array = piece.get("margins", [0, 0, 0, 0])
		var border: float = float(piece.get("border_1x", 8.0))
		sb.content_margin_left = border + 10.0
		sb.content_margin_right = border + 10.0
		sb.content_margin_top = float(m[1]) / 2.0 + 6.0
		sb.content_margin_bottom = float(m[3]) / 2.0 + 8.0
		if sb is StyleBoxTexture:
			(sb as StyleBoxTexture).draw_center = body
		else:
			(sb as _UiThemeAssets.HiDpiNineSliceStyleBox).draw_center = body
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
	elif copy is _UiThemeAssets.HiDpiNineSliceStyleBox:
		(copy as _UiThemeAssets.HiDpiNineSliceStyleBox).modulate_color = tint
	elif copy is StyleBoxFlat:
		(copy as StyleBoxFlat).bg_color = (copy as StyleBoxFlat).bg_color * tint
	copy.content_margin_top += down
	copy.content_margin_bottom -= down
	return copy


# --- Centralized Art Bible §4 & §7.5 Element Chips, Rarity Helpers, & WCAG Contrast ---------------------------


## WCAG 2.1 relative luminance contrast ratio between two sRGB colours (1.0 .. 21.0).
static func contrast_ratio(fg: Color, bg: Color) -> float:
	var lum := func(c: Color) -> float:
		var lin := func(ch: float) -> float: return ch / 12.92 if ch <= 0.03928 else pow((ch + 0.055) / 1.055, 2.4)
		return 0.2126 * lin.call(c.r) + 0.7152 * lin.call(c.g) + 0.0722 * lin.call(c.b)
	var la: float = lum.call(fg)
	var lb: float = lum.call(bg)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## Returns Art Bible §4 regular-weight rarity text colour on #E3D4AE parchment (or colourblind-safe ramp).
static func rarity_color_paper(idx: int, colourblind: bool = false) -> Color:
	var ci: int = clampi(idx, 0, RARITY_COLORS_PAPER.size() - 1)
	return RARITY_COLORS_PAPER_CB[ci] if colourblind else RARITY_COLORS_PAPER[ci]


## Returns Art Bible §4 / Okabe-Ito grade bar segment colour for grade/rarity index [param idx] (0..5).
static func rarity_bar_color(idx: int, colourblind: bool = false) -> Color:
	var ci: int = clampi(idx, 0, RARITY_BAR_COLORS.size() - 1)
	return RARITY_BAR_COLORS_CB[ci] if colourblind else RARITY_BAR_COLORS[ci]


static func _resolve_cb(cb: Variant = null) -> bool:
	return (cb as bool) if cb is bool else UiSymbols.is_colourblind()


## Returns WCAG-compliant positive ink colour on parchment (jade or Okabe-Ito cobalt when colourblind).
static func semantic_good_paper(cb: Variant = null) -> Color:
	return SEMANTIC_GOOD_PAPER_CB if _resolve_cb(cb) else SEMANTIC_GOOD_PAPER


## Returns WCAG-compliant negative ink colour on parchment (cinnabar or Okabe-Ito vermilion when colourblind).
static func semantic_bad_paper(cb: Variant = null) -> Color:
	return SEMANTIC_BAD_PAPER_CB if _resolve_cb(cb) else SEMANTIC_BAD_PAPER


## Returns WCAG-compliant warning amber ink colour on parchment.
static func semantic_warn_paper(cb: Variant = null) -> Color:
	return SEMANTIC_WARN_PAPER_CB if _resolve_cb(cb) else SEMANTIC_WARN_PAPER


## Returns subtle positive parchment card/pill fill tint (sage or pale sky-blue when colourblind).
static func semantic_good_bg(cb: Variant = null) -> Color:
	return SEMANTIC_GOOD_BG_CB if _resolve_cb(cb) else SEMANTIC_GOOD_BG


## Returns WCAG-compliant positive text colour on dark rosewood surfaces (light jade or sky-blue).
static func semantic_good_wood(cb: Variant = null) -> Color:
	return SEMANTIC_GOOD_WOOD_CB if _resolve_cb(cb) else SEMANTIC_GOOD_WOOD


## Returns WCAG-compliant negative text colour on dark rosewood surfaces (coral red or warm orange).
static func semantic_bad_wood(cb: Variant = null) -> Color:
	return SEMANTIC_BAD_WOOD_CB if _resolve_cb(cb) else SEMANTIC_BAD_WOOD


## Returns WCAG-compliant warning gold colour on dark rosewood surfaces.
static func semantic_warn_wood(cb: Variant = null) -> Color:
	return SEMANTIC_WARN_WOOD_CB if _resolve_cb(cb) else SEMANTIC_WARN_WOOD


## Returns vivid gauge/bar fill colour for positive polarity (emerald or Okabe-Ito blue when colourblind).
static func semantic_good_bar(cb: Variant = null) -> Color:
	return SEMANTIC_GOOD_BAR_CB if _resolve_cb(cb) else SEMANTIC_GOOD_BAR


## Returns vivid gauge/bar fill colour for negative polarity (crimson or Okabe-Ito vermilion when colourblind).
static func semantic_bad_bar(cb: Variant = null) -> Color:
	return SEMANTIC_BAD_BAR_CB if _resolve_cb(cb) else SEMANTIC_BAD_BAR


## Returns a polarity colour ([param positive] good vs bad) for `"paper"`, `"wood"`, or `"bar"` surfaces.
static func polarity_color(positive: bool, surface: String = "paper", cb: Variant = null) -> Color:
	if surface == "wood":
		return semantic_good_wood(cb) if positive else semantic_bad_wood(cb)
	if surface == "bar":
		return semantic_good_bar(cb) if positive else semantic_bad_bar(cb)
	return semantic_good_paper(cb) if positive else semantic_bad_paper(cb)


## Returns canonical Art Bible §7.5 metadata + resolved colour for element [param elem_id] (all 11 hues).
static func element_meta(elem_id: String, colourblind: bool = false, loc_override: Loc = null) -> Dictionary:
	var key: String = elem_id.strip_edges().to_lower()
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var neutral_lbl: String = (
		l.t("ui.element.neutral") if (l != null and l.has_key("ui.element.neutral")) else "Neutral"
	)
	var base: Dictionary = (
		ELEMENT_HUES
		. get(
			key,
			{
				"label": elem_id.capitalize() if elem_id != "" else neutral_lbl,
				"en": neutral_lbl,
				"shape": "diamond",
				"glyph": "◇",
				"color": Color("#E8D9B5"),
			}
		)
	)
	var label_str: String = str(base.label)
	var a11y_str: String = "%s (%s)" % [str(base.label), str(base.en)]
	if l != null and l.fmt != null and ELEMENT_HUES.has(key):
		label_str = l.fmt.element_display(key, "tight_hud")
		a11y_str = l.fmt.element_display(key, "rich_header")
	elif l != null and elem_id == "":
		label_str = neutral_lbl
		a11y_str = neutral_lbl
	var col: Color = base.color as Color
	if colourblind and ELEMENT_HUES_CB_RED_GREEN.has(key):
		col = ELEMENT_HUES_CB_RED_GREEN[key] as Color
	return {
		"id": key,
		"label": label_str,
		"en": str(base.en),
		"a11y_label": a11y_str,
		"shape": str(base.shape),
		"glyph": str(base.glyph),
		"color": col,
		"bg": ELEMENT_CHIP_BG,
		"core": ELEMENT_CORE_WHITE,
	}


## Builds an Art Bible §7.5 element chip strictly backed by near-black #0B0D10 with near-white emblem core,
## distinct geometric icon shape (ingot/leaf/drop/flame/mountain/crystal/bolt/curls/sun/crescent/spiral),
## and #2B2118 iron-gall ink label. Honours [param colourblind] ("red_green") swap palette and [param loc_override].
static func make_element_chip(
	elem_id: String,
	show_word: bool = true,
	extra_text: String = "",
	colourblind: bool = false,
	loc_override: Loc = null
) -> HBoxContainer:
	var meta: Dictionary = element_meta(elem_id, colourblind, loc_override)
	var row_box := _W.hbox(null, 5, "ElementChip_" + (elem_id if elem_id != "" else "none"))
	row_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row_box.set_meta(&"element_id", str(meta.id))
	row_box.set_meta(&"element_shape", str(meta.shape))
	row_box.set_meta(&"colourblind", colourblind)
	var badge := _W.panel(row_box, _W.sb(ELEMENT_CHIP_BG, meta.color as Color, 2, 3, 2.0, 2.0), "ElementBacking")
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := _W.tex_rect(
		badge,
		element_icon_texture(str(meta.id), colourblind),
		Vector2(18, 18),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"ElementIcon"
	)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var word_txt: String = str(meta.label) + ((" " + extra_text) if extra_text != "" else "")
	row_box.accessibility_name = (
		str(meta.get("a11y_label", str(meta.label))) + ((" " + extra_text) if extra_text != "" else "")
	)
	if show_word:
		_W.lbl(row_box, word_txt, 14, Color("#2B2118"), false, &"", "ElementWord").mouse_filter = (
			Control.MOUSE_FILTER_IGNORE
		)
	return row_box


## Cached Art Bible §7.5 element emblem: loads the crisp 64×64 painted PNG (`assets/icons/symbols/elem_<id>[_cb].png`)
## when present on disk, falling back to a 20×20 procedural silhouette on #0B0D10 if a texture is absent.
static func element_icon_texture(elem_id: String, colourblind: bool = false) -> Texture2D:
	var meta: Dictionary = element_meta(elem_id, colourblind)
	var base_id: String = str(meta.id)
	var key: String = "%s|%s" % [base_id, "cb" if colourblind else "std"]
	if _element_icon_cache.has(key):
		return _element_icon_cache[key] as Texture2D
	if base_id != "":
		var disk_candidates: Array[String] = []
		if colourblind:
			disk_candidates.append("res://assets/icons/symbols/elem_%s_cb.png" % base_id)
		disk_candidates.append("res://assets/icons/symbols/elem_%s.png" % base_id)
		for p in disk_candidates:
			if ResourceLoader.exists(p):
				var loaded: Texture2D = load(p) as Texture2D
				if loaded != null:
					_element_icon_cache[key] = loaded
					return loaded
	const SZ := 20
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	img.fill(ELEMENT_CHIP_BG)
	var hue: Color = meta.color as Color
	var shape: String = str(meta.shape)
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(SZ * SZ)
	for y in SZ:
		for x in SZ:
			var fx: float = (float(x) + 0.5 - float(SZ) * 0.5) / (float(SZ) * 0.5)  # -1..1
			var fy: float = (float(y) + 0.5 - float(SZ) * 0.5) / (float(SZ) * 0.5)  # -1..1
			if _point_in_element_shape(shape, fx, fy):
				mask[y * SZ + x] = 1
	# Pass 1: hue rim/halo (1–2 px around core) strictly inside #0B0D10 backing (Art Bible §7.5: hue for glow/rim, near-white core)
	for y in SZ:
		for x in SZ:
			if mask[y * SZ + x] == 1:
				continue
			var near1: bool = false
			var near2: bool = false
			for dy in range(-2, 3):
				var ny: int = y + dy
				if ny < 0 or ny >= SZ:
					continue
				for dx in range(-2, 3):
					var nx: int = x + dx
					if nx < 0 or nx >= SZ:
						continue
					if mask[ny * SZ + nx] == 1:
						var d2: int = dx * dx + dy * dy
						if d2 <= 2:
							near1 = true
						elif d2 <= 5:
							near2 = true
			if near1:
				img.set_pixel(x, y, hue)
			elif near2:
				img.set_pixel(x, y, ELEMENT_CHIP_BG.lerp(hue, 0.42))
	# Pass 2: near-white #F4F1E8 emblem core
	for y in SZ:
		for x in SZ:
			if mask[y * SZ + x] == 1:
				img.set_pixel(x, y, ELEMENT_CORE_WHITE)
	var tex := ImageTexture.create_from_image(img)
	_element_icon_cache[key] = tex
	return tex


static func _point_in_element_shape(shape: String, x: float, y: float) -> bool:
	match shape:
		"ingot":  # Kim (Metal): trapezoidal ingot / forged bar
			return y >= -0.35 and y <= 0.45 and absf(x) <= 0.42 + (y + 0.35) * 0.30
		"leaf":  # Mộc (Wood): pointed upright leaf with stem
			var leaf_w: float = 0.56 * sin(clampf((y + 0.72) / 1.18, 0.0, 1.0) * PI)
			var in_blade: bool = y >= -0.72 and y <= 0.46 and absf(x) <= leaf_w
			var in_stem: bool = y > 0.40 and y <= 0.74 and absf(x) <= 0.11
			return in_blade or in_stem
		"drop":  # Thủy (Water): teardrop
			var r_bot: float = Vector2(x, y - 0.22).length()
			var in_base: bool = r_bot <= 0.46
			var in_tip: bool = y >= -0.72 and y <= 0.22 and absf(x) <= ((y + 0.72) / 0.94) * 0.44
			return in_base or in_tip
		"flame":  # Hỏa (Fire): leaping twin-lick flame
			var in_body: bool = (
				y >= -0.74
				and y <= 0.62
				and absf(x + 0.10 * sin(y * 4.2)) <= (0.52 * sin(clampf((y + 0.74) / 1.36, 0.0, 1.0) * PI))
			)
			var inner_hollow: bool = y >= 0.15 and y <= 0.50 and absf(x) <= 0.12
			return in_body and not inner_hollow
		"mountain":  # Thổ (Earth): 3-peak stepped mountain ridge
			var p_mid: bool = y >= -0.62 and y <= 0.58 and absf(x) <= (y + 0.62) * 0.58
			var p_left: bool = y >= -0.18 and y <= 0.58 and absf(x + 0.46) <= (y + 0.18) * 0.52
			var p_right: bool = y >= -0.10 and y <= 0.58 and absf(x - 0.46) <= (y + 0.10) * 0.52
			return p_mid or p_left or p_right
		"crystal":  # Băng (Ice): 6-point frost star / crystal
			var r: float = Vector2(x, y).length()
			if r > 0.76:
				return false
			var a: float = absf(x) <= 0.13 and absf(y) <= 0.74
			var b: float = absf(0.5 * x + 0.866 * y) <= 0.13 and r <= 0.72
			var c: float = absf(0.5 * x - 0.866 * y) <= 0.13 and r <= 0.72
			return a or b or c
		"bolt":  # Lôi (Lightning): sharp zig-zag lightning bolt
			var top_seg: bool = y >= -0.74 and y <= 0.04 and absf(x - (-0.12 - (y + 0.74) * 0.42)) <= 0.22
			var mid_bar: bool = y >= -0.10 and y <= 0.12 and x >= -0.44 and x <= 0.40
			var bot_seg: bool = y >= 0.02 and y <= 0.76 and absf(x - (0.30 - (y - 0.02) * 0.62)) <= 0.20
			return top_seg or mid_bar or bot_seg
		"curls":  # Phong (Wind): 3 flowing wind streams
			var s1: bool = absf(y + 0.42 - 0.12 * sin(x * 4.5)) <= 0.11 and x >= -0.68 and x <= 0.58
			var s2: bool = absf(y - 0.0 - 0.12 * sin(x * 4.5 + 0.8)) <= 0.11 and x >= -0.56 and x <= 0.70
			var s3: bool = absf(y - 0.42 - 0.12 * sin(x * 4.5 + 1.6)) <= 0.11 and x >= -0.68 and x <= 0.48
			return s1 or s2 or s3
		"sun":  # Quang (Light): radiant sun disc + 4 cardinal rays
			var r: float = Vector2(x, y).length()
			var disc: bool = r <= 0.36
			var rays: bool = (
				(absf(x) <= 0.11 and absf(y) <= 0.76 and r >= 0.46)
				or (absf(y) <= 0.11 and absf(x) <= 0.76 and r >= 0.46)
			)
			return disc or rays
		"crescent":  # Ám (Darkness): crescent moon
			var outer_d: float = Vector2(x + 0.08, y).length()
			var cut_d: float = Vector2(x - 0.24, y + 0.06).length()
			return outer_d <= 0.66 and cut_d >= 0.50
		"spiral":  # Hỗn Độn (Chaos): vortex / yin-yang spiral ring
			var r: float = Vector2(x, y).length()
			var ang: float = atan2(y, x)
			var spiral_r: float = fposmod(r * 2.8 - ang / (2.0 * PI), 1.0)
			return r <= 0.72 and (r <= 0.20 or spiral_r <= 0.36)
	# Fallback diamond
	return absf(x) + absf(y) <= 0.64
