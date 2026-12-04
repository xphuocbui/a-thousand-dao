class_name Illustrated
extends RefCounted
## Building blocks of the illustrated windows (round-3 mock-ups prototypes/ui-mood/out/r3-character-l.png and
## r3-sect-l.png, approved by the user 2026-11-24): a dark rosewood ground with parchment insets under small brass
## headings, framed paintings (portraits, place paintings), round portrait medallions, a name plaque, icon tiles with a
## big number, brass gauges and slot cards. Colours come from the Rosewood theme's palette (ui_hud.json theme) where it
## has them; every piece is a plain Control, so windows keep their own tooltips, focus and accessibility names.

const BRASS := Color("#C9A25A")
const BRASS_DIM := Color("#8A6D3B")
const SEPIA := Color("#7A5C38")
const PAPER := Color("#E3D4AE")
const PAPER_TILE := Color("#D9C9A3")
const INK := Color("#2B2118")
const GILT := Color("#5E4316")
const BONE := Color("#E8D9B5")
const CINNABAR := Color("#84191B")
const GROUND := Color("#D9C9A3")

static var _round: Shader = null


## A flat box: [param bg] fill, [param edge] border of [param w] px, [param pad] content margin.
static func box(bg: Color, edge: Color, w: int = 1, pad: float = 8.0, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0.08, 0.05, 0.03, 0.14)
	sb.shadow_size = 1 if w > 0 and bg.get_luminance() < 0.25 else 0
	return sb


## A recessed flat well with no outer drop shadow and a subtle antique-brass border (for tiles and sub-cards).
static func recess(bg: Color, edge: Color, w: int = 1, pad: float = 6.0, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_size = 0
	return sb


## The recessed parchment ground of an illustrated window, added to [param parent]; returns its column.
static func ground(parent: Control, gap: int = 8) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", recess(GROUND, SEPIA, 1, 6.0, 2))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", gap)
	p.add_child(col)
	return col


## A parchment inset with a small brass-gilt heading (or none when [param title] is ""), added to [param parent];
## returns its content column.
static func inset(parent: Control, title: String, expand: bool = true) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", recess(PAPER, Color(SEPIA, 0.85), 1, 8.0, 2))
	if expand:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	p.add_child(col)
	if title != "":
		var h := Label.new()
		h.text = title.to_upper()
		h.theme_type_variation = &"RowLabel"
		col.add_child(h)
		var rule := ColorRect.new()
		rule.color = Color(SEPIA, 0.55)
		rule.custom_minimum_size = Vector2(0, 1)
		col.add_child(rule)
	return col


## A framed painting [param tex] at [param min_size] (cropped to cover); when [param tex] is null an ink emblem with
## [param fallback] stands in. When [param top_crop] is true (or [param tex] is a tall portrait with explicit frame
## dimensions), crops from the top edge (y = 0) via an AtlasTexture so faces and heads are never sliced off.
static func framed(tex: Texture2D, min_size: Vector2, fallback: String = "", top_crop: bool = false, loc_override: Loc = null) -> PanelContainer:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var f := PanelContainer.new()
	f.add_theme_stylebox_override("panel", box(Color("#1A110B"), BRASS, 2, 2.0, 2))
	f.custom_minimum_size = min_size
	var inner := Vector2(maxf(0.0, min_size.x - 4.0), maxf(0.0, min_size.y - 4.0))
	if tex != null:
		var r := TextureRect.new()
		r.name = "Art"
		var do_top: bool = top_crop or (tex.get_height() > tex.get_width())
		r.texture = _top_crop_texture(tex, inner) if (do_top and inner.x > 0.0 and inner.y > 0.0) else tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		r.custom_minimum_size = inner
		r.clip_contents = true
		f.add_child(r)
	else:   # missing art is shown as missing (.claude/rules/ui-code.md, user 2026-11-24)
		var no_paint: String = loc.t("ui.illus.no_painting_yet") if loc != null else "No painting yet"
		var what: String = fallback if fallback not in ["", "?"] else no_paint
		f.add_child(PlaceholderArt.make(inner, what, loc))
	return f


## A portrait frame: crops from the top (y = 0) so tall character portraits never have their heads or faces cut off.
static func portrait_frame(tex: Texture2D, min_size: Vector2, fallback: String = "", loc_override: Loc = null) -> PanelContainer:
	return framed(tex, min_size, fallback, true, loc_override)


## Returns the upper head-and-shoulders square of a tall portrait (anchored at y = 0) via an AtlasTexture.
static func top_crop_square(tex: Texture2D) -> Texture2D:
	return _top_crop_texture(tex, Vector2(1.0, 1.0)) if tex != null else null


## Returns an upper-aligned AtlasTexture subrect anchored at y = 0 when [param tex] is taller than [param target]
## requires; otherwise returns [param tex] unchanged.
static func _top_crop_texture(tex: Texture2D, target: Vector2) -> Texture2D:
	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	if tw <= 0.0 or th <= 0.0 or target.x <= 0.0 or target.y <= 0.0:
		return tex
	var target_aspect: float = target.x / target.y
	var tex_aspect: float = tw / th
	if tex_aspect >= target_aspect - 0.001:
		return tex
	var crop_h: float = clampf(tw / target_aspect, 1.0, th)
	var at := AtlasTexture.new()
	if tex is AtlasTexture:
		var src := tex as AtlasTexture
		at.atlas = src.atlas
		at.region = Rect2(src.region.position.x, src.region.position.y, src.region.size.x, crop_h)
	else:
		at.atlas = tex
		at.region = Rect2(0.0, 0.0, tw, crop_h)
	return at


## A round portrait medallion of [param tex] [param d] px across with a brass ring; a faded one for the dead.
static func medallion(tex: Texture2D, d: float, faded: bool = false, loc_override: Loc = null) -> Control:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var r := TextureRect.new()
	r.custom_minimum_size = Vector2(d, d)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE   # the mask works in the texture's UV, so the texture itself is square
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.texture = _square(tex)
	if tex == null:   # missing portrait: the placeholder's stripes inside the ring (.claude/rules/ui-code.md)
		r.texture = PlaceholderArt.texture()
		r.stretch_mode = TextureRect.STRETCH_TILE
		var ph: String = loc.t("ui.map.placeholder") if loc != null else "PLACEHOLDER"
		var nop: String = loc.t("ui.map.no_portrait_yet") if loc != null else "No portrait yet"
		TooltipLayer.set_tip(r, ph + " · " + nop)
		r.set_meta("placeholder", true)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _round == null:
		_round = Shader.new()
		_round.code = """shader_type canvas_item;
uniform vec4 ring : source_color = vec4(0.79, 0.64, 0.35, 1.0);
uniform float fade = 0.0;
void fragment() {
	float d = length(vec2(UV.x - 0.5, UV.y - 0.5));
	vec4 c = texture(TEXTURE, UV);
	c.rgb = mix(c.rgb, vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), fade);
	float edge = smoothstep(0.5, 0.48, d);
	float band = smoothstep(0.43, 0.45, d) * edge;
	COLOR = vec4(mix(c.rgb, ring.rgb, band), edge);
}"""
	var m := ShaderMaterial.new()
	m.shader = _round
	m.set_shader_parameter("fade", 0.6 if faded else 0.0)
	r.material = m
	return r


static var _squares: Dictionary = {}   # texture resource path (or id) -> its square crop


# The head-and-shoulders square of a tall portrait (the upper part, where the face sits), as a texture of its own so the
# round mask (which works in the texture's UV) fits it; cached per portrait.
static func _square(t: Texture2D) -> Texture2D:
	if t == null or t.get_height() <= t.get_width():
		return t
	var key: String = t.resource_path if t.resource_path != "" else str(t.get_instance_id())
	if not _squares.has(key):
		var img: Image = t.get_image()
		if img == null:
			return t
		if img.is_compressed():
			img.decompress()
		var w: int = img.get_width()
		var sq: Image = img.get_region(Rect2i(0, int(img.get_height() * 0.06), w, w))
		sq.generate_mipmaps()
		_squares[key] = ImageTexture.create_from_image(sq)
	return _squares[key]


## A name plaque: [param text] in the heading face on carved rosewood with a brass edge (art bible Section 4 reserves
## cinnabar for commit buttons).
static func plaque(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Color("#2A1A12"), BRASS, 2, 5.0, 2))
	var l := Label.new()
	l.name = "PlaqueLabel"
	l.text = text
	l.theme_type_variation = &"HeadingLabel"
	l.add_theme_color_override("font_color", BONE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)   # no wrapping: a plaque is a short name or a rank and takes the width it needs
	return p


## A stat tile: an [param icon] (or none), a small [param label] and a big [param value]. Returns the tile (focusable,
## for its tooltip); [param note] is a third small line under the value.
static func tile(icon: Texture2D, label: String, value: String, note: String = "", min_w: float = 140.0) -> PanelContainer:
	var t := PanelContainer.new()
	t.add_theme_stylebox_override("panel", recess(PAPER_TILE, Color(SEPIA, 0.72), 1, 6.0, 2))
	t.custom_minimum_size = Vector2(min_w, 0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.focus_mode = Control.FOCUS_ALL
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 2)
	t.add_child(outer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	outer.add_child(row)
	if icon != null:
		var ic := TextureRect.new()
		ic.name = "TileIcon"
		ic.texture = icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(34, 34)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var l := Label.new()
	l.name = "TileLabel"
	l.text = label
	l.theme_type_variation = &"RowLabel"
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(l)
	var v := Label.new()
	v.name = "TileValue"
	v.text = value
	v.theme_type_variation = &"HeadingLabel"
	if value.length() >= 12:
		v.add_theme_font_size_override("font_size", 16)
	elif value.length() >= 9:
		v.add_theme_font_size_override("font_size", 18)
	v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(v)
	if note != "":
		var n := Label.new()
		n.name = "TileNote"
		n.text = note
		n.theme_type_variation = &"RowLabel"
		n.add_theme_color_override("font_color", Color(INK, 0.72))
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer.add_child(n)
	t.accessibility_name = "%s %s%s" % [label, value, (" " + note) if note != "" else ""]
	return t


## A grid of [param cols] columns added to [param parent] (for tiles and cards).
static func grid(parent: Control, cols: int, gap: int = 8) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(g)
	return g


## A brass gauge [param share] (0..1) full of [param fill].
static func gauge(share: float, fill: Color, h: float = 14.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 1.0
	pb.value = clampf(share, 0.0, 1.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, h)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override("background", recess(Color("#3A2A1C"), BRASS_DIM, 1, 0.0, 2))
	var f := recess(fill, Color(fill.lightened(0.25), 0.9), 1, 0.0, 2)
	pb.add_theme_stylebox_override("fill", f)
	return pb


## A slot card: [param icon] (or an empty recessed frame), the slot's [param kind] and the [param title] under it.
static func card(icon: Texture2D, kind: String, title: String, sub: String = "") -> PanelContainer:
	var t := PanelContainer.new()
	t.add_theme_stylebox_override("panel", recess(PAPER_TILE, SEPIA, 1, 6.0, 2))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.focus_mode = Control.FOCUS_ALL
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(col)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", box(Color("#1B120C") if icon != null else Color("#C4B38B"), BRASS_DIM, 1, 2.0, 2))
	frame.custom_minimum_size = Vector2(64, 64)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(frame)
	if icon != null:
		var ic := TextureRect.new()
		ic.texture = icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		frame.add_child(ic)
	var k := Label.new()
	k.text = kind
	k.theme_type_variation = &"RowLabel"
	col.add_child(k)
	var n := Label.new()
	n.text = title
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size = Vector2(96, 0)
	col.add_child(n)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.theme_type_variation = &"RowLabel"
		s.add_theme_color_override("font_color", Color(INK, 0.72))
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(s)
	t.accessibility_name = "%s: %s%s" % [kind, title, (", " + sub) if sub != "" else ""]
	return t


## A trait chip: the trait's painted medallion (assets/icons/traits) and its name with the Vietnamese under it; the
## tooltip carries its stat lines. [param t] is a GameQuery.traits_view row.
## The icon alone, the way a strategy game's trait row reads (user 2026-11-24: "use the hover to display info for
## traits, much like in ck ... you just need the icon"): hovering (or Q on focus) shows the name with the Vietnamese,
## the group, the stat lines and what the trait leans a person to, and the tooltip's wiki key opens its wiki entry.
static func trait_chip(t: Dictionary, d: float = 40.0) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	c.focus_mode = Control.FOCUS_ALL
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var ic := TextureRect.new()
	ic.texture = tex(str(t.get("icon", "")))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if ic.texture == null:   # a trait whose medallion is missing: the obvious placeholder (ui-code.md)
		ic.texture = PlaceholderArt.texture()
		ic.stretch_mode = TextureRect.STRETCH_TILE
	ic.custom_minimum_size = Vector2(d, d)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(ic)
	var title: String = str(t.get("name", "")) + ((" (" + str(t.name_vi) + ")") if str(t.get("name_vi", "")) != "" else "")
	c.accessibility_name = "%s, %s" % [title, str(t.get("group", ""))]
	TooltipLayer.set_tip(c, {"id": "trait:" + str(t.get("id", "")), "title": title, "fact": str(t.get("group", "")).capitalize(),
		"lines": Array(t.get("lines", [])), "summary": str(t.get("leans", "")), "wiki": "trait:" + str(t.get("id", ""))})
	return c


## A texture from res:// [param path], or null when it is not there.
static func tex(path: String) -> Texture2D:
	return load(path) if path != "" and ResourceLoader.exists(path) else null
