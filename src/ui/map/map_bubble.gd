class_name MapBubble
extends Button
## One map bubble (design/ux/hud.md, elements 30-32; art bible Section 4): a carved Rosewood-and-Brass circular
## medallion button, so a click, Tab and Enter, or a gamepad press all work and it can carry a tooltip. The player
## bubble renders the circular-cropped player portrait inside a crimson-and-brass double bezel; abode and area bubbles
## draw their painted medallions from assets/icons/ui/bubble_<kind>.png with a brass pointer toward their place anchor.

const PLAYER_PX := 38.0
const AREA_PX := 32.0
const ICON_DIR := "res://assets/icons/ui"

const COL_INK := Color("#160D08")
const COL_ROSEWOOD := Color("#2A1A12")
const COL_BRASS := Color("#C9A25A")
const COL_BRASS_LIT := Color("#F6DC8A")
const COL_CINNABAR := Color("#84191B")
const COL_BONE := Color("#E8D9B5")

const MAX_CIRCLE_CACHE := 256

static var _icon_cache: Dictionary = {}
static var _circle_cache: Dictionary = {}
static var _circle_order: Array = []

## "player", "abode", or an area kind from BubbleModel.KINDS.
var kind: String = ""
## The place the bubble belongs to.
var place_id: String = ""
## The count shown on an area bubble (0 hides it).
var count: int = 0
## True while a blocking event locks this bubble's changing actions.
var locked: bool = false
## The place tile the bubble sits by (the map positions it).
var tile := Vector2i.ZERO
## Offset from the tile's screen position, for a place's radial orbit.
var cluster_offset := Vector2.ZERO
## Unit direction pointing from this bubble toward its place anchor (for the brass pointer triangle).
var anchor_dir := Vector2(0.0, 1.0)
## Optional portrait texture for the "player" bubble (circular-cropped on draw).
var player_tex: Texture2D = null


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(AREA_PX, AREA_PX)
	size = Vector2(AREA_PX, AREA_PX)


## Sets the bubble's content, tooltip (which doubles as its spoken name), and optional [param portrait] texture.
func setup(kind_v: String, place_id_v: String, count_v: int, tooltip: String, portrait: Texture2D = null) -> void:
	kind = kind_v
	place_id = place_id_v
	count = count_v
	player_tex = portrait
	TooltipLayer.set_tip(self, tooltip)
	var side: float = PLAYER_PX if kind == "player" else AREA_PX
	custom_minimum_size = Vector2(side, side)
	size = Vector2(side, side)
	queue_redraw()


## Loads and caches the painted medallion icon for [param kind_v], or null if missing.
static func _bubble_icon(kind_v: String) -> Texture2D:
	if _icon_cache.has(kind_v):
		return _icon_cache[kind_v]
	var path: String = "%s/bubble_%s.png" % [ICON_DIR, kind_v]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_icon_cache[kind_v] = tex
	return tex


## Clears cached circular portrait and bubble medallion textures.
static func clear_cache() -> void:
	_circle_cache.clear()
	_circle_order.clear()
	_icon_cache.clear()


static func _evict_stale_circle_entries() -> void:
	var kept: Array = []
	for k in _circle_order:
		var dead_src: bool = typeof(k) == TYPE_INT and not is_instance_id_valid(int(k))
		var v: Variant = _circle_cache.get(k, null)
		var dead_val: bool = v != null and not is_instance_valid(v)
		if dead_src or dead_val:
			_circle_cache.erase(k)
		elif _circle_cache.has(k):
			kept.append(k)
	_circle_order = kept


## Builds and caches a circular-cropped RGBA ImageTexture from [param src] for the player medallion.
static func _circular_portrait(src: Texture2D) -> Texture2D:
	if src == null or not is_instance_valid(src):
		return null
	var key: Variant = src.resource_path if src.resource_path != "" else src.get_instance_id()
	if _circle_cache.has(key):
		var cached: Variant = _circle_cache[key]
		if cached == null or is_instance_valid(cached):
			return cached as Texture2D
		_circle_cache.erase(key)
		_circle_order.erase(key)
	var raw: Image = src.get_image()
	if raw == null or raw.is_empty():
		_evict_stale_circle_entries()
		while _circle_cache.size() >= MAX_CIRCLE_CACHE and not _circle_order.is_empty():
			var old_k: Variant = _circle_order.pop_front()
			_circle_cache.erase(old_k)
		_circle_cache[key] = null
		_circle_order.append(key)
		return null
	var w: int = raw.get_width()
	var h: int = raw.get_height()
	var side: int = mini(w, h)
	var ox: int = (w - side) / 2
	var oy: int = int(float(h - side) * 0.22)
	var crop := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var rgba: Image = raw.duplicate()
	if rgba.is_compressed():
		rgba.decompress()
	rgba.convert(Image.FORMAT_RGBA8)
	crop.blit_rect(rgba, Rect2i(ox, oy, side, side), Vector2i.ZERO)
	var out_side: int = 64
	crop.resize(out_side, out_side, Image.INTERPOLATE_LANCZOS)
	var center: float = (float(out_side) - 1.0) * 0.5
	var rad: float = float(out_side) * 0.5 - 0.5
	for y in out_side:
		for x in out_side:
			var d: float = Vector2(float(x) - center, float(y) - center).length()
			if d >= rad + 0.75:
				crop.set_pixel(x, y, Color(0, 0, 0, 0))
			elif d > rad - 0.75:
				var c: Color = crop.get_pixel(x, y)
				c.a *= clampf((rad + 0.75 - d) / 1.5, 0.0, 1.0)
				crop.set_pixel(x, y, c)
	var out_tex: ImageTexture = ImageTexture.create_from_image(crop)
	_evict_stale_circle_entries()
	while _circle_cache.size() >= MAX_CIRCLE_CACHE and not _circle_order.is_empty():
		var oldest: Variant = _circle_order.pop_front()
		_circle_cache.erase(oldest)
	_circle_cache[key] = out_tex
	_circle_order.append(key)
	return out_tex


func _draw() -> void:
	var c := size * 0.5
	var r: float = minf(size.x, size.y) * 0.5 - 2.0
	var lit: bool = has_focus() or is_hovered()
	var brass: Color = COL_BRASS_LIT if lit else COL_BRASS

	# Soft dark drop shadow under the medallion.
	draw_circle(c + Vector2(0.0, 1.6), r + 0.8, Color(0.05, 0.03, 0.02, 0.55), true, -1.0, true)

	# Crisp brass pointer triangle facing toward the place anchor.
	if anchor_dir.length_squared() > 0.01:
		var dir: Vector2 = anchor_dir.normalized()
		var perp := Vector2(-dir.y, dir.x)
		var tip_out: Vector2 = c + dir * (r + 3.2)
		var base_l_out: Vector2 = c + dir * (r - 1.4) + perp * 4.2
		var base_r_out: Vector2 = c + dir * (r - 1.4) - perp * 4.2
		draw_colored_polygon(PackedVector2Array([tip_out, base_l_out, base_r_out]), COL_INK)
		var tip_in: Vector2 = c + dir * (r + 2.0)
		var base_l_in: Vector2 = c + dir * (r - 1.8) + perp * 3.0
		var base_r_in: Vector2 = c + dir * (r - 1.8) - perp * 3.0
		draw_colored_polygon(PackedVector2Array([tip_in, base_l_in, base_r_in]), brass)

	# Outer ink rim and carved brass bezel.
	draw_circle(c, r, COL_INK, true, -1.0, true)
	draw_circle(c, r - 1.0, brass, true, -1.0, true)

	if kind == "player":
		# Crimson-and-gilded-brass double bezel with circular-cropped player portrait.
		draw_circle(c, r - 2.5, COL_CINNABAR, true, -1.0, true)
		draw_circle(c, r - 4.0, COL_BRASS_LIT if lit else Color("#E2C275"), true, -1.0, true)
		var inner_r: float = r - 4.9
		draw_circle(c, inner_r, COL_ROSEWOOD, true, -1.0, true)
		var circ: Texture2D = _circular_portrait(player_tex)
		if circ != null:
			draw_texture_rect(circ, Rect2(c - Vector2(inner_r, inner_r), Vector2(inner_r * 2.0, inner_r * 2.0)), false)
		else:
			draw_circle(c + Vector2(0, -3.5), 4.5, COL_BONE, true, -1.0, true)
			draw_rect(Rect2(c + Vector2(-6.5, 2.0), Vector2(13.0, 6.5)), COL_BONE)
		if lit:
			draw_arc(c, r - 0.6, 0.0, TAU, 32, COL_BRASS_LIT, 1.4, true)
		return

	# Inner dark rosewood backing (never navy blue, Art Bible Section 4).
	draw_circle(c, r - 2.4, COL_ROSEWOOD, true, -1.0, true)
	var icon_tex: Texture2D = _bubble_icon(kind)
	if icon_tex != null:
		var icon_r: float = r - 1.2
		draw_texture_rect(icon_tex, Rect2(c - Vector2(icon_r, icon_r), Vector2(icon_r * 2.0, icon_r * 2.0)), false)
		if lit:
			draw_arc(c, r - 0.8, 0.0, TAU, 32, COL_BRASS_LIT, 1.6, true)
	else:
		_draw_fallback_glyph(c)

	if count > 1:
		var f: Font = get_theme_default_font()
		var bc: Vector2 = c + Vector2(r * 0.65, -r * 0.65)
		var label: String = str(count)
		var br: float = 7.5 if label.length() <= 2 else 9.0
		draw_circle(bc, br + 1.2, COL_INK, true, -1.0, true)
		draw_circle(bc, br + 0.4, brass, true, -1.0, true)
		draw_circle(bc, br - 0.8, COL_CINNABAR, true, -1.0, true)
		var ts: Vector2 = f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		draw_string(f, bc + Vector2(-ts.x * 0.5, f.get_ascent(11) * 0.42), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#F4F1E8"))

	if locked:
		var lc: Vector2 = c + Vector2(r * 0.55, r * 0.55)
		draw_rect(Rect2(lc - Vector2(5.0, 3.0), Vector2(10.0, 8.0)), COL_INK)
		draw_rect(Rect2(lc - Vector2(4.0, 2.0), Vector2(8.0, 6.0)), COL_BRASS_LIT)
		draw_arc(lc + Vector2(0.0, -2.0), 3.0, PI, TAU, 10, COL_BRASS_LIT, 1.5, true)


## Fallback vector glyph on dark rosewood if a painted medallion icon file is missing.
func _draw_fallback_glyph(c: Vector2) -> void:
	match kind:
		"abode":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -1), c + Vector2(0, -8), c + Vector2(8, -1)]), COL_CINNABAR)
			draw_rect(Rect2(c + Vector2(-6, -1), Vector2(12, 8)), COL_BONE)
			draw_rect(Rect2(c + Vector2(-1.5, 2), Vector2(3, 5)), COL_ROSEWOOD)
		"market":
			draw_circle(c, 6.5, COL_BONE, true, -1.0, true)
			draw_rect(Rect2(c - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), COL_ROSEWOOD)
		"sect":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -1), c + Vector2(0, -6.5), c + Vector2(7, -1)]), COL_BONE)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-5.5, 3.5), c + Vector2(0, -1), c + Vector2(5.5, 3.5)]), COL_BONE)
			draw_rect(Rect2(c + Vector2(-1.5, 3.5), Vector2(3, 4.5)), COL_BONE)
		"work":
			draw_rect(Rect2(c + Vector2(-5.5, -4.5), Vector2(11, 9)), COL_BONE)
			draw_line(c + Vector2(-7, -4.5), c + Vector2(7, -4.5), COL_BRASS_LIT, 1.8)
			draw_line(c + Vector2(-7, 4.5), c + Vector2(7, 4.5), COL_BRASS_LIT, 1.8)
		"people":
			draw_circle(c + Vector2(-3.5, -2), 3.0, COL_BONE, true, -1.0, true)
			draw_circle(c + Vector2(3.5, -2), 3.0, COL_BONE, true, -1.0, true)
			draw_rect(Rect2(c + Vector2(-7, 1.8), Vector2(14, 4.5)), COL_BONE)
		"explore":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 6), c + Vector2(-2, -5.5), c + Vector2(2, 0), c + Vector2(4.5, -2.5), c + Vector2(8, 6)]), COL_BONE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT or what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		queue_redraw()
