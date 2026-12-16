class_name Illustrated
extends RefCounted
## Building blocks of the illustrated windows (round-3 mock-ups prototypes/ui-mood/out/r3-character-l.png and
## r3-sect-l.png, approved by the user 2026-11-24): a dark rosewood ground with parchment insets under small brass
## headings, framed paintings (portraits, place paintings), round portrait medallions, a name plaque, icon tiles with a
## big number, brass gauges and slot cards. Colours come from the Rosewood theme's palette (ui_hud.json theme) where it
## has them; every piece is a plain Control, so windows keep their own tooltips, focus and accessibility names.

const _UiThemeAssets := preload("res://src/ui/theme/ui_theme_assets.gd")
const _DAO_WAY_ICONS_PATH := "res://src/ui/dao_do/dao_way_icons.gd"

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

const REALM_RING_COLORS: Array[Color] = [
	Color("#C8B598"),  # 0: Luyện Khí — Warm Parchment-Bronze (>2.3:1 luminance separation vs Tier 1 under deuteranopia)
	Color("#2E8B6E"),  # 1: Trúc Cơ — Deep Emerald-Jade (distinct luminance vs Tier 2 under deuteranopia)
	Color("#E8B848"),  # 2: Kết Đan — Luminous Imperial Gold
	Color("#5588F5"),  # 3: Nguyên Anh — Celestial Gold & Royal Lapis-Sapphire
	Color("#C9A4FF"),  # 4: Hóa Thần — Luminous Royal Amethyst-Violet
]

const REALM_FRAME_APERTURES: Array[Vector4] = [
	Vector4(0.05, 0.04, 0.95, 0.96),  # 0: Luyện Khí
	Vector4(0.07, 0.05, 0.93, 0.94),  # 1: Trúc Cơ
	Vector4(0.09, 0.09, 0.91, 0.93),  # 2: Kết Đan
	Vector4(0.09, 0.105, 0.91, 0.93),  # 3: Nguyên Anh
	Vector4(0.08, 0.15, 0.92, 0.92),  # 4: Hóa Thần
]

const _SQUARE_MAX_DIM: int = 192
const _SQUARES_CACHE_CAP: int = 128

static var _round: Shader = null
static var _round_mats: Dictionary = {}  # "<norm_realm>:<0|1>" -> shared ShaderMaterial
static var _squares: Dictionary = {}  # texture resource path (or id) -> its bounded square crop
static var _squares_order: Array[String] = []  # FIFO eviction queue for _squares
static var _scrim_tex: GradientTexture2D = null
static var _dao_way_icons_script: GDScript = null


static func _flat(bg: Color, edge: Color, w: int, pad: float, radius: int, shadow: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_size = shadow
	if shadow > 0:
		sb.shadow_color = Color(0.08, 0.05, 0.03, 0.14)
	return sb


static func _icon_rect(
	t: Texture2D,
	stretch: TextureRect.StretchMode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
	min_sz: Vector2 = Vector2.ZERO
) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = stretch
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if min_sz != Vector2.ZERO:
		r.custom_minimum_size = min_sz
	return r


## A flat box: [param bg] fill, [param edge] border of [param w] px, [param pad] content margin.
static func box(bg: Color, edge: Color, w: int = 1, pad: float = 8.0, radius: int = 2) -> StyleBoxFlat:
	return _flat(bg, edge, w, pad, radius, 1 if w > 0 and bg.get_luminance() < 0.25 else 0)


## A recessed flat well with no outer drop shadow and a subtle antique-brass border (for tiles and sub-cards).
static func recess(bg: Color, edge: Color, w: int = 1, pad: float = 6.0, radius: int = 2) -> StyleBoxFlat:
	return _flat(bg, edge, w, pad, radius, 0)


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


static func _filigree_rule(parent: Control, h: float = 10.0, ctl_name: String = "FiligreeRule") -> Control:
	var t: Texture2D = UiSymbols.ornament_tex("divider_brass_filigree", true)
	if t == null:
		var r := ColorRect.new()
		r.name = ctl_name
		r.color = Color(SEPIA, 0.55)
		r.custom_minimum_size = Vector2(0, 1)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(r)
		return r
	var tr := _icon_rect(t, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(0.0, maxf(h, 4.0)))
	tr.name = ctl_name
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)
	return tr


static func _bottom_scrim_tex() -> GradientTexture2D:
	if _scrim_tex == null:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.08, 0.05, 0.03, 0.0), Color(0.08, 0.05, 0.03, 0.72)])
		grad.offsets = PackedFloat32Array([0.0, 1.0])
		_scrim_tex = GradientTexture2D.new()
		_scrim_tex.gradient = grad
		_scrim_tex.width = 4
		_scrim_tex.height = 64
		_scrim_tex.fill_from = Vector2(0.5, 0.0)
		_scrim_tex.fill_to = Vector2(0.5, 1.0)
	return _scrim_tex


## A parchment inset with a small brass-gilt heading (or none when [param title] is ""), optional 18×18 painted icon,
## and brass filigree divider rule, added to [param parent]; returns its content column.
static func inset(parent: Control, title: String, expand: bool = true, icon_id: String = "") -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", recess(PAPER, Color(SEPIA, 0.85), 1, 8.0, 2))
	if expand:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	p.add_child(col)
	if title != "":
		var h := Label.new()
		h.text = title.to_upper()
		h.theme_type_variation = &"RowLabel"
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
		if ic_tex != null:
			var hrow := HBoxContainer.new()
			hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hrow.add_theme_constant_override(&"separation", 6)
			var ic := _icon_rect(ic_tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(18, 18))
			ic.name = "InsetIcon"
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hrow.add_child(ic)
			h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hrow.add_child(h)
			col.add_child(hrow)
		else:
			col.add_child(h)
		_filigree_rule(col, 10.0)
	return col


## A framed painting [param tex] at [param min_size] (cropped to cover); when [param tex] is null an ink emblem with
## [param fallback] stands in. When [param top_crop] is true (or [param tex] is a tall portrait with explicit frame
## dimensions), crops from the top edge (y = 0) via an AtlasTexture so faces and heads are never sliced off.
## Optional [param corner_flourishes] overlays 4 mirrored brass corner ornaments and [param bottom_scrim] adds a
## subtle dark gradient scrim across the lower 40% so overlaid title plaques read cleanly.
static func framed(
	tex: Texture2D,
	min_size: Vector2,
	fallback: String = "",
	top_crop: bool = false,
	loc_override: Loc = null,
	corner_flourishes: bool = false,
	bottom_scrim: bool = false
) -> PanelContainer:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var f := PanelContainer.new()
	f.add_theme_stylebox_override("panel", box(Color("#1A110B"), BRASS, 2, 2.0, 2))
	f.custom_minimum_size = min_size
	var inner := Vector2(maxf(0.0, min_size.x - 4.0), maxf(0.0, min_size.y - 4.0))
	if tex != null:
		var do_top: bool = top_crop or (tex.get_height() > tex.get_width())
		var r := _icon_rect(
			_top_crop_texture(tex, inner) if (do_top and inner.x > 0.0 and inner.y > 0.0) else tex,
			TextureRect.STRETCH_KEEP_ASPECT_COVERED,
			inner
		)
		r.name = "Art"
		r.clip_contents = true
		f.add_child(r)
	else:
		var no_paint: String = loc.t("ui.illus.no_painting_yet") if loc != null else "No painting yet"
		f.add_child(PlaceholderArt.make(inner, fallback if fallback not in ["", "?"] else no_paint, loc))
	if bottom_scrim:
		var scrim_host := Control.new()
		scrim_host.name = "BottomScrimOverlay"
		scrim_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scrim_host.clip_contents = true
		var scrim := TextureRect.new()
		scrim.name = "BottomScrim"
		scrim.texture = _bottom_scrim_tex()
		scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scrim.stretch_mode = TextureRect.STRETCH_SCALE
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scrim.anchor_left = 0.0
		scrim.anchor_right = 1.0
		scrim.anchor_top = 0.6
		scrim.anchor_bottom = 1.0
		scrim.offset_left = 0.0
		scrim.offset_right = 0.0
		scrim.offset_top = 0.0
		scrim.offset_bottom = 0.0
		scrim_host.add_child(scrim)
		f.add_child(scrim_host)
	if corner_flourishes:
		var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
		if c_tex != null:
			var corners := Control.new()
			corners.name = "CornerFlourishes"
			corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for spec in [
				["CornerTL", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 22.0, 22.0, false, false],
				["CornerTR", 1.0, 0.0, 1.0, 0.0, -22.0, 0.0, 0.0, 22.0, true, false],
				["CornerBL", 0.0, 1.0, 0.0, 1.0, 0.0, -22.0, 22.0, 0.0, false, true],
				["CornerBR", 1.0, 1.0, 1.0, 1.0, -22.0, -22.0, 0.0, 0.0, true, true],
			]:
				var c := _icon_rect(c_tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
				c.name = str(spec[0])
				c.anchor_left = float(spec[1])
				c.anchor_top = float(spec[2])
				c.anchor_right = float(spec[3])
				c.anchor_bottom = float(spec[4])
				c.offset_left = float(spec[5])
				c.offset_top = float(spec[6])
				c.offset_right = float(spec[7])
				c.offset_bottom = float(spec[8])
				c.flip_h = bool(spec[9])
				c.flip_v = bool(spec[10])
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
				corners.add_child(c)
			f.add_child(corners)
	return f


## Renders the painted realm emblem for [param realm_index] (`0..4`) nested cleanly inside `crest_socket_realm_1x.png`
## (when [param with_socket] is true) at exact [param px]×[param px], `MOUSE_FILTER_IGNORE`, and zero `zero_size`.
static func realm_crest(realm_index: int, px: float = 48.0, with_socket: bool = true) -> Control:
	var sz: float = maxf(px, 16.0)
	var root := Control.new()
	root.name = "RealmCrest"
	root.custom_minimum_size = Vector2(sz, sz)
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var emblem_inset: float = 0.0
	if with_socket:
		var sock_tex: Texture2D = UiSymbols.ornament_tex("crest_socket_realm", true)
		if sock_tex != null:
			var sock := _icon_rect(sock_tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			sock.name = "CrestSocket"
			sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(sock)
			emblem_inset = roundf(sz * 0.17)
	var r_tex: Texture2D = UiSymbols.realm_tex(realm_index)
	if r_tex != null:
		var emb := _icon_rect(r_tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		emb.name = "RealmEmblem"
		emb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		emb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		emb.offset_left = emblem_inset
		emb.offset_top = emblem_inset
		emb.offset_right = -emblem_inset
		emb.offset_bottom = -emblem_inset
		root.add_child(emb)
	return root


## Renders a rarity-tinted Vic3/CK3 ribbon banner using [method RosewoodTheme.rarity_ribbon_stylebox] with high-contrast
## warm bone text (`#F5ECD6`) and crisp dark outline for item and perk headers.
static func rarity_ribbon(rarity_idx: int, text: String, cb: bool = false, fs: int = 13) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "RarityRibbon"
	var ribbon_sb: StyleBox = RosewoodTheme.rarity_ribbon_stylebox(rarity_idx, cb)
	if ribbon_sb is StyleBoxTexture or ribbon_sb is _UiThemeAssets.HiDpiNineSliceStyleBox:
		ribbon_sb.content_margin_left = 12.0
		ribbon_sb.content_margin_right = 12.0
		ribbon_sb.content_margin_top = 3.0
		ribbon_sb.content_margin_bottom = 3.0
	elif ribbon_sb is StyleBoxFlat:
		var flat_sb := ribbon_sb as StyleBoxFlat
		flat_sb.border_color = BRASS
		flat_sb.set_border_width_all(1)
		flat_sb.set_corner_radius_all(3)
		flat_sb.content_margin_left = 10.0
		flat_sb.content_margin_right = 10.0
		flat_sb.content_margin_top = 3.0
		flat_sb.content_margin_bottom = 3.0
	p.add_theme_stylebox_override(&"panel", ribbon_sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.name = "RarityRibbonLabel"
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", fs)
	l.add_theme_color_override(&"font_color", Color("#F5ECD6"))
	l.add_theme_color_override(&"font_outline_color", Color("#1A0F0A"))
	l.add_theme_constant_override(&"outline_size", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	p.accessibility_name = text
	return p


## A portrait frame: crops from the top (y = 0) so tall character portraits never have their heads or faces cut off.
static func portrait_frame(
	tex: Texture2D, min_size: Vector2, fallback: String = "", loc_override: Loc = null
) -> PanelContainer:
	return framed(tex, min_size, fallback, true, loc_override)


## Returns the upper head-and-shoulders square of a tall portrait (anchored at y = 0) via an AtlasTexture.
static func top_crop_square(tex: Texture2D) -> Texture2D:
	return _top_crop_texture(tex, Vector2(1.0, 1.0)) if tex != null else null


static func _top_crop_texture(tex: Texture2D, target: Vector2) -> Texture2D:
	var tw: float = float(tex.get_width())
	var th: float = float(tex.get_height())
	if tw <= 0.0 or th <= 0.0 or target.x <= 0.0 or target.y <= 0.0:
		return tex
	var target_aspect: float = target.x / target.y
	if tw / th >= target_aspect - 0.001:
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


## Returns the Dota-2-medal-inspired rim colour for [param realm_index] (`0..4`), or default antique brass when `< 0`.
static func realm_ring_color(realm_index: int) -> Color:
	if realm_index >= 0:
		return REALM_RING_COLORS[clampi(realm_index, 0, REALM_RING_COLORS.size() - 1)]
	return Color(0.79, 0.64, 0.35, 1.0)


## Returns the normalized inner transparent aperture `(left, top, right, bottom)` for the realm portrait frame
## matching [param realm_index] (`0..4`), tucked slightly under the inner metallic bezel so portraits never bleed
## outside ornate crowns, wings, or tassels.
static func realm_frame_aperture(realm_index: int) -> Vector4:
	if realm_index >= 0:
		return REALM_FRAME_APERTURES[clampi(realm_index, 0, REALM_FRAME_APERTURES.size() - 1)]
	return REALM_FRAME_APERTURES[0]


static func _is_portrait_overlay_child(node: Node, overlay_name: String) -> bool:
	var n: String = node.name
	if n == overlay_name or n == "PortraitApertureHost" or n == "CornerFlourishes" or n == "BottomScrimOverlay":
		return true
	var low: String = n.to_lower()
	return low.contains("badge") or low.contains("crest")


## Attaches or updates a realm-tiered portrait frame overlay (`frame_portrait_realm_0..4`, falling back to
## `frame_portrait_hero`) on [param host] with [constant Control.MOUSE_FILTER_IGNORE] and full-rect anchors.
## Resolves the frame texture and inner aperture as a pair: when [param realm_index] < 0 or the texture resolves to
## `frame_portrait_hero`, applies the generic hero aperture (`REALM_FRAME_APERTURES[0]`), updates any existing
## `PortraitApertureClip` anchors in place, and clears stale `realm_frame_index` metadata.
## For non-[Button] hosts, clips portrait content strictly inside the measured inner transparent aperture and clears
## the outer rectangular panel background so irregular crowns, wings, and tassels float cleanly without square bleed.
## When [param faded] is true, applies a uniform deceased desaturation/fade tint to both `PortraitApertureClip` and
## the frame overlay (resetting to [constant Color.WHITE] when false).
static func attach_realm_portrait_frame(
	host: Control,
	realm_index: int = -1,
	overlay_name: String = "PortraitHeroFrameOverlay",
	faded: bool = false
) -> TextureRect:
	if host == null:
		return null
	var hero_tex: Texture2D = UiSymbols.ornament_tex("frame_portrait_hero")
	var tex: Texture2D = UiSymbols.portrait_frame_for_realm(realm_index)
	var is_generic_hero: bool = (realm_index < 0) or (tex == null) or (hero_tex != null and tex == hero_tex)
	var ap: Vector4 = REALM_FRAME_APERTURES[0] if is_generic_hero else realm_frame_aperture(realm_index)
	var ov: TextureRect = host.get_node_or_null(overlay_name) as TextureRect
	if ov == null:
		ov = TextureRect.new()
		ov.name = overlay_name
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ov.stretch_mode = TextureRect.STRETCH_SCALE
		ov.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ov.custom_minimum_size = Vector2.ZERO
		ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.add_child(ov)
	ov.texture = tex
	ov.visible = (tex != null)
	var ap_clip: Control = null
	if tex != null and not (host is Button):
		if host is PanelContainer:
			if host.custom_minimum_size == Vector2.ZERO:
				host.custom_minimum_size = host.get_combined_minimum_size()
			host.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
		var ap_host: Control = host.get_node_or_null("PortraitApertureHost") as Control
		if ap_host == null:
			ap_host = Control.new()
			ap_host.name = "PortraitApertureHost"
			ap_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ap_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ap_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
			ap_host.custom_minimum_size = Vector2.ZERO
			ap_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ap_host.offset_left = 0.0
			ap_host.offset_top = 0.0
			ap_host.offset_right = 0.0
			ap_host.offset_bottom = 0.0
			host.add_child(ap_host)
			host.move_child(ap_host, 0)
		ap_clip = ap_host.get_node_or_null("PortraitApertureClip") as Control
		if ap_clip == null:
			ap_clip = Control.new()
			ap_clip.name = "PortraitApertureClip"
			ap_clip.clip_contents = true
			ap_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ap_clip.custom_minimum_size = Vector2.ZERO
			ap_host.add_child(ap_clip)
		ap_clip.anchor_left = ap.x
		ap_clip.anchor_top = ap.y
		ap_clip.anchor_right = ap.z
		ap_clip.anchor_bottom = ap.w
		ap_clip.offset_left = 0.0
		ap_clip.offset_top = 0.0
		ap_clip.offset_right = 0.0
		ap_clip.offset_bottom = 0.0
		var bg: ColorRect = ap_clip.get_node_or_null("PortraitApertureBg") as ColorRect
		if bg == null:
			bg = ColorRect.new()
			bg.name = "PortraitApertureBg"
			bg.color = Color("#1A110B")
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bg.custom_minimum_size = Vector2.ZERO
			ap_clip.add_child(bg)
			bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bg.offset_left = 0.0
			bg.offset_top = 0.0
			bg.offset_right = 0.0
			bg.offset_bottom = 0.0
		ap_clip.move_child(bg, 0)
		var to_move: Array[Control] = []
		for ch in host.get_children():
			if ch is Control and not _is_portrait_overlay_child(ch, overlay_name):
				if host is PanelContainer or ch is TextureRect:
					to_move.append(ch as Control)
		for ch in to_move:
			host.remove_child(ch)
			ch.custom_minimum_size = Vector2.ZERO
			ap_clip.add_child(ch)
			ch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ch.offset_left = 0.0
			ch.offset_top = 0.0
			ch.offset_right = 0.0
			ch.offset_bottom = 0.0
	else:
		var existing_host: Control = host.get_node_or_null("PortraitApertureHost") as Control
		if existing_host != null:
			ap_clip = existing_host.get_node_or_null("PortraitApertureClip") as Control
			if ap_clip != null:
				ap_clip.anchor_left = ap.x
				ap_clip.anchor_top = ap.y
				ap_clip.anchor_right = ap.z
				ap_clip.anchor_bottom = ap.w
				ap_clip.offset_left = 0.0
				ap_clip.offset_top = 0.0
				ap_clip.offset_right = 0.0
				ap_clip.offset_bottom = 0.0
	var fade_col: Color = Color(0.72, 0.68, 0.65, 0.72) if faded else Color.WHITE
	ov.modulate = fade_col
	if ap_clip != null:
		ap_clip.modulate = fade_col
	host.move_child(ov, host.get_child_count() - 1)
	if tex != null:
		var old_corners: Node = host.find_child("CornerFlourishes", false, false)
		if old_corners is Control:
			(old_corners as Control).visible = false
	if not is_generic_hero:
		host.set_meta("realm_frame_index", clampi(realm_index, 0, 4))
	elif host.has_meta("realm_frame_index"):
		host.remove_meta("realm_frame_index")
	return ov


## A round portrait medallion of [param tex] [param d] px across with a brass or realm-coded ring; faded for the dead.
static func medallion(
	tex: Texture2D, d: float, faded: bool = false, loc_override: Loc = null, realm_index: int = -1
) -> Control:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var sq_tex: Texture2D = _square(tex)
	var r := _icon_rect(sq_tex, TextureRect.STRETCH_SCALE, Vector2(d, d))
	if tex == null:
		r.texture = PlaceholderArt.texture()
		r.stretch_mode = TextureRect.STRETCH_TILE
		TooltipLayer.set_tip(
			r,
			(
				(loc.t("ui.map.placeholder") if loc != null else "PLACEHOLDER")
				+ " · "
				+ (loc.t("ui.map.no_portrait_yet") if loc != null else "No portrait yet")
			)
		)
		r.set_meta("placeholder", true)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _round == null:
		_round = Shader.new()
		_round.code = """shader_type canvas_item;
uniform vec4 ring : source_color = vec4(0.79, 0.64, 0.35, 1.0);
uniform float fade = 0.0;
uniform vec4 uv_rect = vec4(0.0, 0.0, 1.0, 1.0);
void fragment() {
	vec2 luv = (UV - uv_rect.xy) / max(uv_rect.zw, vec2(0.0001));
	float d = length(luv - vec2(0.5));
	vec4 c = texture(TEXTURE, UV);
	c.rgb = mix(c.rgb, vec3(dot(c.rgb, vec3(0.3, 0.59, 0.11))), fade);
	float edge = smoothstep(0.5, 0.48, d);
	float band = smoothstep(0.43, 0.45, d) * edge;
	COLOR = vec4(mix(c.rgb, ring.rgb, band), edge);
}"""
	var uv_rect := Vector4(0.0, 0.0, 1.0, 1.0)
	if sq_tex is AtlasTexture:
		var at := sq_tex as AtlasTexture
		if at.atlas != null:
			var aw: float = float(at.atlas.get_width())
			var ah: float = float(at.atlas.get_height())
			if aw > 0.0 and ah > 0.0:
				uv_rect = Vector4(
					at.region.position.x / aw,
					at.region.position.y / ah,
					at.region.size.x / aw,
					at.region.size.y / ah
				)
	var norm_realm: int = clampi(realm_index, 0, REALM_RING_COLORS.size() - 1) if realm_index >= 0 else -1
	var mat_key: String = "%d:%d:%.3f:%.3f:%.3f:%.3f" % [
		norm_realm, 1 if faded else 0, uv_rect.x, uv_rect.y, uv_rect.z, uv_rect.w
	]
	var m: ShaderMaterial = _round_mats.get(mat_key, null) as ShaderMaterial
	if m == null:
		m = ShaderMaterial.new()
		m.shader = _round
		m.set_shader_parameter("fade", 0.6 if faded else 0.0)
		m.set_shader_parameter("ring", realm_ring_color(norm_realm))
		m.set_shader_parameter("uv_rect", uv_rect)
		_round_mats[mat_key] = m
	if norm_realm >= 0:
		r.set_meta("realm_ring_index", norm_realm)
	r.material = m
	return r


static func _square(t: Texture2D) -> Texture2D:
	if t == null:
		return t
	var w: float = float(t.get_width())
	var h: float = float(t.get_height())
	if w <= 0.0 or h <= 0.0 or is_equal_approx(w, h):
		return t
	var key: String = t.resource_path if t.resource_path != "" else str(t.get_instance_id())
	if not _squares.has(key):
		var side: float = minf(w, h)
		var top: float = clampf(h * 0.06, 0.0, maxf(0.0, h - side))
		var left: float = maxf(0.0, (w - side) * 0.5)
		var at := AtlasTexture.new()
		if t is AtlasTexture:
			var src := t as AtlasTexture
			at.atlas = src.atlas
			at.region = Rect2(src.region.position.x + left, src.region.position.y + top, side, side)
		else:
			at.atlas = t
			at.region = Rect2(left, top, side, side)
		while _squares.size() >= _SQUARES_CACHE_CAP:
			var oldest: Variant = _squares_order.pop_front() if not _squares_order.is_empty() else _squares.keys()[0]
			_squares.erase(oldest)
		_squares[key] = at
		_squares_order.append(key)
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
	p.add_child(l)
	return p


## A stat tile: an [param icon] (or [param sym_id] resolved via [UiSymbols]), a small [param label] and a big
## [param value]. Returns the tile (focusable, for its tooltip); [param note] is a third small line under the value.
static func tile(
	icon: Texture2D,
	label: String,
	value: String,
	note: String = "",
	min_w: float = 140.0,
	sym_id: String = ""
) -> PanelContainer:
	var t := PanelContainer.new()
	var tile_sb := recess(PAPER_TILE, Color(SEPIA, 0.78), 1, 6.0, 3)
	tile_sb.border_width_bottom = 2
	tile_sb.shadow_size = 1
	tile_sb.shadow_color = Color(0.10, 0.06, 0.03, 0.14)
	t.add_theme_stylebox_override("panel", tile_sb)
	t.custom_minimum_size = Vector2(min_w, 0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.focus_mode = Control.FOCUS_ALL
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 2)
	t.add_child(outer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	outer.add_child(row)
	var resolved_icon: Texture2D = icon if icon != null else (UiSymbols.tex(sym_id) if sym_id != "" else null)
	if resolved_icon != null:
		var ic_frame := PanelContainer.new()
		ic_frame.name = "TileIconFrame"
		ic_frame.add_theme_stylebox_override(&"panel", recess(Color("#24150E"), BRASS_DIM, 1, 2.0, 3))
		ic_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := _icon_rect(resolved_icon, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(30, 30))
		ic.name = "TileIcon"
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic_frame.add_child(ic)
		row.add_child(ic_frame)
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
	pb.add_theme_stylebox_override("fill", recess(fill, Color(fill.lightened(0.25), 0.9), 1, 0.0, 2))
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
	frame.add_theme_stylebox_override(
		"panel", box(Color("#1B120C") if icon != null else Color("#C4B38B"), BRASS_DIM, 1, 2.0, 2)
	)
	frame.custom_minimum_size = Vector2(64, 64)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(frame)
	if icon != null:
		frame.add_child(_icon_rect(icon))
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
static func trait_chip(t: Dictionary, d: float = 40.0) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	c.focus_mode = Control.FOCUS_ALL
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var ic := _icon_rect(tex(str(t.get("icon", ""))), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(d, d))
	if ic.texture == null:
		ic.texture = PlaceholderArt.texture()
		ic.stretch_mode = TextureRect.STRETCH_TILE
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(ic)
	var title: String = (
		str(t.get("name", "")) + ((" (" + str(t.name_vi) + ")") if str(t.get("name_vi", "")) != "" else "")
	)
	c.accessibility_name = "%s, %s" % [title, str(t.get("group", ""))]
	TooltipLayer.set_tip(
		c,
		{
			"id": "trait:" + str(t.get("id", "")),
			"title": title,
			"fact": str(t.get("group", "")).capitalize(),
			"lines": Array(t.get("lines", [])),
			"summary": str(t.get("leans", "")),
			"wiki": "trait:" + str(t.get("id", ""))
		}
	)
	return c


## Builds an R-5 proportion-locked portrait banner block: a left socketed portrait column (`#22150E` dark rosewood
## socket + 2 px `#C9A25A` antique-brass rim + brass corner flourishes + optional docked 28 px dark-wood nameplate),
## a right expanding [VBoxContainer] (`info_col`) for identity and compact stats, and a full-width `footer_col` beneath
## for multi-line lore, holdings, or trait medallions so portraits never float above dead vertical parchment void.
## Returns `{"root", "row", "portrait_col", "portrait_frame", "info_col", "footer_col"}`.
static func portrait_banner_row(
	parent: Control,
	tex: Texture2D,
	portrait_sz: Vector2,
	nameplate_text: String = "",
	nameplate_sub: String = "",
	nameplate_icon: Texture2D = null
) -> Dictionary:
	var root := VBoxContainer.new()
	root.name = "PortraitBannerRow"
	root.add_theme_constant_override(&"separation", 6)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(root)

	var row := HBoxContainer.new()
	row.name = "PortraitBannerTop"
	row.add_theme_constant_override(&"separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(row)

	var portrait_col := VBoxContainer.new()
	portrait_col.name = "PortraitColumn"
	portrait_col.add_theme_constant_override(&"separation", 0)
	portrait_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	portrait_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(portrait_col)

	var safe_sz := Vector2(maxf(portrait_sz.x, 48.0), maxf(portrait_sz.y, 48.0))
	var frame: PanelContainer = framed(tex, safe_sz, "", true, null, true, false)
	frame.name = "PortraitFrame"
	var frame_sb := box(Color("#22150E"), BRASS, 2, 2.0, 2)
	if nameplate_text != "":
		frame_sb.corner_radius_bottom_left = 0
		frame_sb.corner_radius_bottom_right = 0
	frame.add_theme_stylebox_override(&"panel", frame_sb)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	portrait_col.add_child(frame)

	if nameplate_text != "":
		var plate := PanelContainer.new()
		plate.name = "PortraitNameplate"
		var plate_sb := box(Color("#22150E"), BRASS, 1, 4.0, 2)
		plate_sb.border_width_top = 0
		plate_sb.corner_radius_top_left = 0
		plate_sb.corner_radius_top_right = 0
		plate_sb.content_margin_left = 5.0
		plate_sb.content_margin_right = 5.0
		plate_sb.content_margin_top = 3.0
		plate_sb.content_margin_bottom = 3.0
		plate.add_theme_stylebox_override(&"panel", plate_sb)
		plate.custom_minimum_size = Vector2(safe_sz.x, 28.0)
		plate.size_flags_horizontal = Control.SIZE_FILL
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var prow := HBoxContainer.new()
		prow.name = "NameplateRow"
		prow.alignment = BoxContainer.ALIGNMENT_CENTER
		prow.add_theme_constant_override(&"separation", 4)
		prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(prow)

		if nameplate_icon != null:
			var pic := _icon_rect(nameplate_icon, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(18.0, 18.0))
			pic.name = "NameplateIcon"
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			prow.add_child(pic)

		var pcol := VBoxContainer.new()
		pcol.name = "NameplateTextCol"
		pcol.add_theme_constant_override(&"separation", 0)
		pcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prow.add_child(pcol)

		var align_h: HorizontalAlignment = (
			HORIZONTAL_ALIGNMENT_CENTER if nameplate_icon == null else HORIZONTAL_ALIGNMENT_LEFT
		)
		var name_lbl := Label.new()
		name_lbl.name = "NameplateTitle"
		name_lbl.text = nameplate_text
		name_lbl.add_theme_font_size_override(&"font_size", 12)
		name_lbl.add_theme_color_override(&"font_color", BONE)
		name_lbl.horizontal_alignment = align_h
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pcol.add_child(name_lbl)

		if nameplate_sub != "":
			var sub_lbl := Label.new()
			sub_lbl.name = "NameplateSub"
			sub_lbl.text = nameplate_sub
			sub_lbl.add_theme_font_size_override(&"font_size", 11)
			sub_lbl.add_theme_color_override(&"font_color", BRASS)
			sub_lbl.horizontal_alignment = align_h
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pcol.add_child(sub_lbl)

		plate.accessibility_name = nameplate_text + ((" · " + nameplate_sub) if nameplate_sub != "" else "")
		portrait_col.add_child(plate)

	var info_col := VBoxContainer.new()
	info_col.name = "InfoColumn"
	info_col.add_theme_constant_override(&"separation", 4)
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(info_col)

	var footer_col := VBoxContainer.new()
	footer_col.name = "FooterColumn"
	footer_col.add_theme_constant_override(&"separation", 4)
	footer_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(footer_col)

	return {
		"root": root,
		"row": row,
		"portrait_col": portrait_col,
		"portrait_frame": frame,
		"info_col": info_col,
		"footer_col": footer_col,
	}


## Builds an R-4 illustrated entity card with a left dark-wood brass icon socket (`#22150E` + `#C9A25A` rim,
## `icon_px × icon_px`), right title + optional right-aligned semantic `StatePill`, wrapping dark-ink body, and
## gilt-ink metadata/provenance line. Returns `{"card", "icon_rect", "body_col", "title_label", "badge"}`.
static func icon_entry_card(
	parent: Control,
	icon_tex: Texture2D,
	title: String,
	badge_text: String = "",
	badge_color: Color = Color(0, 0, 0, 0),
	body_text: String = "",
	meta_text: String = "",
	icon_px: float = 40.0
) -> Dictionary:
	var card := PanelContainer.new()
	card.name = "IconEntryCard"
	var card_sb := recess(PAPER_TILE, Color(SEPIA, 0.82), 1, 6.0, 3)
	card_sb.content_margin_left = 8.0
	card_sb.content_margin_right = 8.0
	card_sb.content_margin_top = 6.0
	card_sb.content_margin_bottom = 6.0
	card_sb.border_width_bottom = 2
	card.add_theme_stylebox_override(&"panel", card_sb)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(card)

	var row := HBoxContainer.new()
	row.name = "EntryRow"
	row.add_theme_constant_override(&"separation", 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(row)

	var px: float = maxf(icon_px, 24.0)
	var sock := PanelContainer.new()
	sock.name = "IconSocket"
	sock.add_theme_stylebox_override(&"panel", box(Color("#22150E"), BRASS, 1, 2.0, 3))
	sock.custom_minimum_size = Vector2(px + 4.0, px + 4.0)
	sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_rect: TextureRect = _icon_rect(
		icon_tex if icon_tex != null else PlaceholderArt.texture(),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED if icon_tex != null else TextureRect.STRETCH_TILE,
		Vector2(px, px)
	)
	icon_rect.name = "EntryIcon"
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sock.add_child(icon_rect)
	row.add_child(sock)

	var body_col := VBoxContainer.new()
	body_col.name = "BodyColumn"
	body_col.add_theme_constant_override(&"separation", 3)
	body_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(body_col)

	var title_row := HBoxContainer.new()
	title_row.name = "TitleRow"
	title_row.add_theme_constant_override(&"separation", 6)
	title_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_col.add_child(title_row)

	var title_lbl := Label.new()
	title_lbl.name = "TitleLabel"
	title_lbl.text = title
	title_lbl.theme_type_variation = &"HeadingLabel"
	title_lbl.add_theme_font_size_override(&"font_size", 15)
	title_lbl.add_theme_color_override(&"font_color", INK)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title_lbl)

	var badge_ctrl: PanelContainer = null
	if badge_text != "":
		var pill_bg: Color
		var pill_border: Color
		var pill_fg: Color
		if badge_color.a <= 0.01:
			pill_bg = Color("#2A1A12")
			pill_border = BRASS
			pill_fg = BONE
		elif badge_color.get_luminance() < 0.28:
			pill_bg = badge_color
			pill_border = badge_color.lightened(0.32).lerp(BRASS, 0.35)
			pill_fg = Color("#FFF4D8")
		else:
			pill_bg = badge_color
			pill_border = badge_color.darkened(0.45)
			pill_fg = INK
		var pill_sb := recess(pill_bg, pill_border, 1, 0.0, 3)
		pill_sb.content_margin_left = 7.0
		pill_sb.content_margin_right = 7.0
		pill_sb.content_margin_top = 2.0
		pill_sb.content_margin_bottom = 2.0
		badge_ctrl = PanelContainer.new()
		badge_ctrl.name = "StatePill"
		badge_ctrl.add_theme_stylebox_override(&"panel", pill_sb)
		badge_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_END
		badge_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bl := Label.new()
		bl.name = "StatePillLabel"
		bl.text = badge_text
		bl.add_theme_font_size_override(&"font_size", 12)
		bl.add_theme_color_override(&"font_color", pill_fg)
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_ctrl.add_child(bl)
		badge_ctrl.accessibility_name = badge_text
		title_row.add_child(badge_ctrl)

	if body_text != "":
		var body_lbl := Label.new()
		body_lbl.name = "BodyLabel"
		body_lbl.text = body_text
		body_lbl.add_theme_font_size_override(&"font_size", 13)
		body_lbl.add_theme_color_override(&"font_color", INK)
		body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body_col.add_child(body_lbl)

	if meta_text != "":
		var meta_lbl := Label.new()
		meta_lbl.name = "MetaLabel"
		meta_lbl.text = meta_text
		meta_lbl.theme_type_variation = &"RowLabel"
		meta_lbl.add_theme_font_size_override(&"font_size", 12)
		meta_lbl.add_theme_color_override(&"font_color", GILT)
		meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body_col.add_child(meta_lbl)

	card.accessibility_name = title + ((" · " + badge_text) if badge_text != "" else "")
	return {
		"card": card,
		"icon_rect": icon_rect,
		"body_col": body_col,
		"title_label": title_lbl,
		"badge": badge_ctrl,
	}


## Builds a compact 34 px brass-filigree section header (`32–36 px` budget) with an optional painted icon, gilt-ink
## uppercase title, expanding brass filigree divider bridge, and optional right-aligned count/status pill.
static func brass_section_header(
	parent: Control, title: String, icon_tex: Texture2D = null, trailing_ctrl: Control = null
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "BrassSectionHeader"
	row.custom_minimum_size = Vector2(0.0, 34.0)
	row.add_theme_constant_override(&"separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	if icon_tex != null:
		var ic := _icon_rect(icon_tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(20.0, 20.0))
		ic.name = "HeaderIcon"
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

	var lbl := Label.new()
	lbl.name = "HeaderTitle"
	lbl.text = title.to_upper()
	lbl.theme_type_variation = &"RowLabel"
	lbl.add_theme_font_size_override(&"font_size", 14)
	lbl.add_theme_color_override(&"font_color", GILT)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)

	var rule_ctl: Control = _filigree_rule(row, 10.0, "HeaderFiligree")
	rule_ctl.custom_minimum_size.x = 12.0

	if trailing_ctrl != null:
		if trailing_ctrl.get_parent() != null:
			trailing_ctrl.get_parent().remove_child(trailing_ctrl)
		trailing_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_END
		trailing_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(trailing_ctrl)

	row.accessibility_name = title
	if parent != null:
		parent.add_child(row)
	return row


## Builds an R-6 responsive stat/KPI [GridContainer] whose column count obeys `min_tile_w` (`>= 96 px` floor, default
## `115 px`) plus inter-column separation (`6 px`), auto-folding 4-item strips cleanly to `2×2` when [param available_w]
## falls below `480 px` or would resolve to 3 columns.
## Each entry in [param items] is a [Dictionary] with `label`, `value`, optional `icon` (Texture2D or res:// / UiSymbols
## id), `sym_id`/`icon_id`, `note`, `value_color`, `tip`, `name`, and `a11y`. Tiles stay compact (`46 px`) with zero
## mid-word ellipsis clipping.
static func responsive_stat_grid(
	parent: Control, items: Array, available_w: float = 460.0, min_tile_w: float = 115.0, max_cols: int = 4
) -> GridContainer:
	var safe_min_w: float = maxf(min_tile_w, 96.0)
	var h_gap: float = 6.0
	var cols: int = clampi(int(floor((available_w + h_gap) / (safe_min_w + h_gap))), 1, maxi(1, max_cols))
	if not items.is_empty():
		cols = mini(cols, items.size())
		if items.size() == 4 and (cols == 3 or available_w < 480.0):
			cols = mini(cols, 2)
	var g := GridContainer.new()
	g.name = "ResponsiveStatGrid"
	g.columns = cols
	g.add_theme_constant_override(&"h_separation", int(h_gap))
	g.add_theme_constant_override(&"v_separation", int(h_gap))
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent != null:
		parent.add_child(g)

	for idx in items.size():
		var raw_it: Variant = items[idx]
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var label_str: String = str(it.get("label", it.get("title", "")))
		var value_str: String = str(it.get("value", ""))
		var note_str: String = str(it.get("note", it.get("sub", "")))
		var val_col: Color = (
			(it["value_color"] as Color)
			if it.get("value_color") is Color
			else ((it["color"] as Color) if it.get("color") is Color else INK)
		)
		var ic_tex: Texture2D = null
		var raw_ic: Variant = it.get("icon", null)
		if raw_ic is Texture2D:
			ic_tex = raw_ic as Texture2D
		elif raw_ic is String and str(raw_ic) != "":
			var s_ic: String = str(raw_ic)
			ic_tex = tex(s_ic) if s_ic.begins_with("res://") else UiSymbols.tex(s_ic)
		else:
			var sid: String = str(it.get("sym_id", it.get("icon_id", "")))
			if sid != "":
				ic_tex = UiSymbols.tex(sid)

		var t := PanelContainer.new()
		t.name = str(it.get("name", "StatTile_%d" % idx))
		var tile_sb := recess(PAPER_TILE, Color(SEPIA, 0.82), 1, 5.0, 3)
		tile_sb.content_margin_left = 7.0
		tile_sb.content_margin_right = 7.0
		tile_sb.content_margin_top = 4.0
		tile_sb.content_margin_bottom = 4.0
		tile_sb.border_width_bottom = 2
		t.add_theme_stylebox_override(&"panel", tile_sb)
		t.custom_minimum_size = Vector2(safe_min_w, 46.0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.focus_mode = Control.FOCUS_ALL

		var hrow := HBoxContainer.new()
		hrow.add_theme_constant_override(&"separation", 6)
		hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.add_child(hrow)

		if ic_tex != null:
			var ic_frame := PanelContainer.new()
			ic_frame.name = "StatIconSocket"
			ic_frame.add_theme_stylebox_override(&"panel", recess(Color("#22150E"), BRASS_DIM, 1, 2.0, 3))
			ic_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := _icon_rect(ic_tex, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, Vector2(22.0, 22.0))
			ic.name = "StatIcon"
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ic_frame.add_child(ic)
			hrow.add_child(ic_frame)

		var tcol := VBoxContainer.new()
		tcol.add_theme_constant_override(&"separation", 1)
		tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(tcol)

		var l := Label.new()
		l.name = "StatLabel"
		l.text = label_str
		l.theme_type_variation = &"RowLabel"
		l.add_theme_font_size_override(&"font_size", 12)
		l.add_theme_color_override(&"font_color", GILT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tcol.add_child(l)

		var v := Label.new()
		v.name = "StatValue"
		v.text = value_str
		v.theme_type_variation = &"HeadingLabel"
		v.add_theme_font_size_override(&"font_size", 15 if value_str.length() <= 10 else 13)
		v.add_theme_color_override(&"font_color", val_col)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tcol.add_child(v)

		if note_str != "":
			var n := Label.new()
			n.name = "StatNote"
			n.text = note_str
			n.theme_type_variation = &"RowLabel"
			n.add_theme_font_size_override(&"font_size", 11)
			n.add_theme_color_override(&"font_color", Color(INK, 0.78))
			n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tcol.add_child(n)

		if it.has("tip") and it["tip"] != null:
			TooltipLayer.set_tip(t, it["tip"])
		t.accessibility_name = str(
			it.get("a11y", "%s %s%s" % [label_str, value_str, (" " + note_str) if note_str != "" else ""])
		)
		g.add_child(t)

	return g


static func _dao_way_icons() -> GDScript:
	if _dao_way_icons_script == null and ResourceLoader.exists(_DAO_WAY_ICONS_PATH):
		_dao_way_icons_script = load(_DAO_WAY_ICONS_PATH) as GDScript
	return _dao_way_icons_script


static func _script_has_func(scr: GDScript, fn_name: String) -> bool:
	if scr == null:
		return false
	for m in scr.get_script_method_list():
		if str(Dictionary(m).get("name", "")) == fn_name:
			return true
	return false


## Builds an R-8 Dao Way iconic medallion [PanelContainer] (`px × px`): resolves the Way's painted art from
## [param icon_tex_override] or `DaoWayIcons.icon_texture(way_dict, gd)` and mounts it inside a circular dark-wood
## socket (`#18110C`) with a 2 px border blending `way.accent` with antique brass (`#C9A25A`).
static func dao_way_badge(
	way_dict: Dictionary, px: float = 40.0, gd: GameData = null, icon_tex_override: Texture2D = null
) -> PanelContainer:
	var dwi: GDScript = _dao_way_icons()
	var resolved_tex: Texture2D = icon_tex_override
	if resolved_tex == null and _script_has_func(dwi, "icon_texture"):
		var raw_tex: Variant = dwi.call(&"icon_texture", way_dict, gd)
		if raw_tex is Texture2D:
			resolved_tex = raw_tex as Texture2D

	var accent_col: Color = BRASS
	if _script_has_func(dwi, "accent_color"):
		var raw_col: Variant = dwi.call(&"accent_color", way_dict)
		if raw_col is Color:
			accent_col = raw_col as Color
	elif str(way_dict.get("accent", "")) != "":
		accent_col = Color.from_string(str(way_dict.get("accent", "")), BRASS)

	var sz: float = maxf(px, 20.0)
	var rad: int = int(sz * 0.5)
	var inset_pad: float = maxf(2.0, roundf(sz * 0.10))
	var rim_col: Color = BRASS.lerp(accent_col, 0.55)
	var badge_sb := _flat(Color("#18110C"), rim_col, 2, inset_pad, rad, 1)
	badge_sb.shadow_color = Color(0.05, 0.03, 0.02, 0.36)

	var badge := PanelContainer.new()
	badge.name = "DaoWayBadge"
	badge.add_theme_stylebox_override(&"panel", badge_sb)
	badge.custom_minimum_size = Vector2(sz, sz)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var inner_px: float = maxf(12.0, sz - (inset_pad + 2.0) * 2.0)
	var ic: TextureRect = _icon_rect(
		resolved_tex if resolved_tex != null else PlaceholderArt.texture(),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED if resolved_tex != null else TextureRect.STRETCH_TILE,
		Vector2(inner_px, inner_px)
	)
	ic.name = "DaoWayIcon"
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(ic)

	var way_label: String = str(way_dict.get("name", way_dict.get("title", way_dict.get("id", ""))))
	if way_label != "":
		badge.accessibility_name = way_label
	badge.set_meta(&"way_id", str(way_dict.get("id", "")))
	badge.set_meta(&"way_accent", rim_col)
	return badge


## A texture from res:// [param path], or null when it is not there.
static func tex(path: String) -> Texture2D:
	return load(path) if path != "" and ResourceLoader.exists(path) else null
