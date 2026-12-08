class_name AliveLayer
extends Control
## The map's alive layer (user 2026-11-23: "animated water, cloud shadows, seasonal snow, chimney smoke"; design/ux/hud.md
## Map zoom, Alive layer) paired with the Hybrid Map Linh Khí pass:
## - Below-label hand-painted 512x512 undulating silk weaves rendered STRICTLY BELOW borders, settlement icons, and
##   place nameplates on MapView's `EssenceWeaveLayer` child (using `map_essence_weave.gdshader` for GPU UV wind ripple,
##   zero-halo black-void keying, and backbuffer ink-line preservation so dark mountain strokes stay crisp on top);
## - Independent 10-element micro-fireflies / embers / frost-glints / static sparks rendered right above `EssenceWeaveLayer`
##   and still STRICTLY BELOW borders, settlement icons, and place nameplates on MapView's `EssenceMoteLayer` child
##   (both driven by this layer's single clock so zero extra `_process()` loops exist), gated to Rich Spirit Lands
##   (`>=1.15`) and Apex Dragon Veins (`>=1.55`);
## - Ultra-subtle high-altitude drifting continent cloud-mist wisps across the painted scroll (`alpha 0.05–0.07`);
## - Pulsing world-state landmark rings for active Great Projects, Sect Wars, and Calamities/Tribulations;
## - Soft concentric sumi-e ink + golden-jade ripples on player travel arrival and season settle.
## MapView owns this node above its own drawing and below MapBubbles, while `EssenceWeaveLayer` (child 1) and
## `EssenceMoteLayer` (child 2) sit immediately after `TerrainView` (child 0) and strictly behind `BorderMesh` and
## `MapView._draw()`. Under reduced motion the clock stands still (`wave_time = 0.0`, 0 `_process()` ticks), animated
## drift/smoke/ripples stop, and only calm static single-layer silk weaves, delicate static specks, and crisp non-pulsing
## landmark rings remain. Display only.

## Painted black-backed Xianxia mist ribbon texture used for subtle continent-wide drifting clouds.
const TEX_MIST_RIBBON := "res://assets/vfx/map/map_spirit_mist_ribbon.webp"

## GPU ink-preserving + UV-undulating shader driving the below-label hand-painted silk weaves.
const ESSENCE_WEAVE_SHADER_PATH := "res://src/ui/map/map_essence_weave.gdshader"

## All 13 raw 512x512 black-backed hand-painted elemental silk-weave & sparkle textures (sampled directly on GPU).
const TEX_WEAVE_QUANG := "res://assets/vfx/map/map_b_quang_gold.webp"
const TEX_WEAVE_MOC_A := "res://assets/vfx/map/map_b_moc_jade_a.webp"
const TEX_WEAVE_MOC_B := "res://assets/vfx/map/map_b_moc_jade_b.webp"
const TEX_WEAVE_HOA := "res://assets/vfx/map/map_b_hoa_ember.webp"
const TEX_WEAVE_THUY := "res://assets/vfx/map/map_b_thuy_aqua.webp"
const TEX_WEAVE_KIM_A := "res://assets/vfx/map/map_b_kim_sword_a.webp"
const TEX_WEAVE_KIM_B := "res://assets/vfx/map/map_b_kim_sword_b.webp"
const TEX_WEAVE_THO := "res://assets/vfx/map/map_b_tho_amber.webp"
const TEX_WEAVE_LOI := "res://assets/vfx/map/map_b_loi_thunder.webp"
const TEX_WEAVE_BANG := "res://assets/vfx/map/map_b_bang_frost.webp"
const TEX_WEAVE_AM := "res://assets/vfx/map/map_b_am_shadow.webp"
const TEX_WEAVE_PHONG := "res://assets/vfx/map/map_b_phong_wind.webp"
const TEX_WEAVE_SPARKLE := "res://assets/vfx/map/map_spirit_sparkle_cluster.webp"

## Complete list of all 13 raw 512x512 hand-painted weave textures reused by the Hybrid Linh Khí pass.
const ESSENCE_WEAVE_TEXTURES: Array[String] = [
	TEX_WEAVE_QUANG,
	TEX_WEAVE_MOC_A,
	TEX_WEAVE_MOC_B,
	TEX_WEAVE_HOA,
	TEX_WEAVE_THUY,
	TEX_WEAVE_KIM_A,
	TEX_WEAVE_KIM_B,
	TEX_WEAVE_THO,
	TEX_WEAVE_LOI,
	TEX_WEAVE_BANG,
	TEX_WEAVE_AM,
	TEX_WEAVE_PHONG,
	TEX_WEAVE_SPARKLE,
]


## Lightweight below-label canvas child mounted by MapView immediately after TerrainView (child 1) and strictly BEFORE
## EssenceMoteLayer, BorderMesh, and MapView's own drawing (borders, settlement icons, place nameplates). Attaches
## `map_essence_weave.gdshader` to render undulating, ink-line-preserving 512x512 hand-painted silk weaves driven by
## AliveLayer's single clock (zero extra `_process()` loops).
class EssenceWeaveLayer extends Control:
	var _owner_alive: AliveLayer = null
	var _weave_mat: ShaderMaterial = null
	var _wave_time: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_preset(Control.PRESET_FULL_RECT)
		var sh: Shader = AliveLayer._weave_shader()
		if sh != null:
			_weave_mat = ShaderMaterial.new()
			_weave_mat.shader = sh
			_weave_mat.set_shader_parameter("wave_time", 0.0)
			material = _weave_mat

	## Binds the owning [param alive] layer that drives clock, view transform, and silk-weave drawing.
	func bind_alive(alive: AliveLayer) -> void:
		_owner_alive = alive
		queue_redraw()

	## Returns the owning AliveLayer currently driving this layer, or null when unbound.
	func owner_alive() -> AliveLayer:
		return _owner_alive

	## Updates the shader's `wave_time` uniform (`0.0` under reduced motion) from AliveLayer's single clock.
	func set_wave_time(seconds: float) -> void:
		_wave_time = seconds
		if _weave_mat != null:
			_weave_mat.set_shader_parameter("wave_time", _wave_time)

	## Returns the current `wave_time` uniform value driving UV silk undulation.
	func wave_time() -> float:
		if _weave_mat != null:
			return float(_weave_mat.get_shader_parameter("wave_time"))
		return _wave_time

	## Returns the attached `map_essence_weave.gdshader` ShaderMaterial, or null if shader failed to load.
	func weave_material() -> ShaderMaterial:
		return _weave_mat

	func _draw() -> void:
		if _owner_alive != null:
			_owner_alive.draw_essence_weaves_on(self)


## Lightweight below-label canvas child mounted by MapView immediately after EssenceWeaveLayer (child 2) and strictly
## BEFORE BorderMesh and MapView's own drawing (borders, settlement icons, place nameplates). Delegates drawing to
## AliveLayer's independent elemental micro-firefly renderer so zero extra `_process()` loops are created.
class EssenceMoteLayer extends Control:
	var _owner_alive: AliveLayer = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_preset(Control.PRESET_FULL_RECT)

	## Binds the owning [param alive] layer that drives clock, view transform, and micro-mote drawing.
	func bind_alive(alive: AliveLayer) -> void:
		_owner_alive = alive
		queue_redraw()

	## Returns the owning AliveLayer currently driving this layer, or null when unbound.
	func owner_alive() -> AliveLayer:
		return _owner_alive

	func _draw() -> void:
		if _owner_alive != null:
			_owner_alive.draw_essence_motes_on(self)

## Essence density tier thresholds (`<1.15` barren/ordinary = 0% weaves/motes — 100% clean parchment).
const ESSENCE_VISIBLE_MIN_DENSITY := 1.15
const TIER_3_MIN_DENSITY := ESSENCE_VISIBLE_MIN_DENSITY
const TIER_4_MIN_DENSITY := 1.55

## Spatial clustering minimum tile distances (540x360 continent grid, restrained natural density).
const CLUSTER_DIST_T4_TILES := 6.8
const CLUSTER_DIST_T3_TILES := 8.4
const MAX_STORED_ESSENCE_ANCHORS := 260
const MAX_DRAWN_ESSENCE_ANCHORS := 52

## 10-element hand-painted silk-weave specifications reusing all 13 raw 512x512 sprites directly on GPU.
const ELEMENT_WEAVE_SPECS := {
	"quang": {
		"primary": [TEX_WEAVE_QUANG],
		"secondary": [TEX_WEAVE_KIM_B, TEX_WEAVE_SPARKLE],
		"tint": Color(1.0, 0.92, 0.48, 1.0),
		"accent": Color(0.78, 0.92, 1.0, 1.0),
		"drift_tiles": Vector2(0.55, -0.80),
		"rot_speed": 0.18,
	},
	"moc": {
		"primary": [TEX_WEAVE_MOC_A, TEX_WEAVE_MOC_B],
		"secondary": [TEX_WEAVE_SPARKLE, TEX_WEAVE_PHONG],
		"tint": Color(0.28, 0.96, 0.58, 1.0),
		"accent": Color(0.95, 0.92, 0.44, 1.0),
		"drift_tiles": Vector2(0.70, -0.62),
		"rot_speed": 0.22,
	},
	"hoa": {
		"primary": [TEX_WEAVE_HOA],
		"secondary": [TEX_WEAVE_THO, TEX_WEAVE_QUANG],
		"tint": Color(1.0, 0.44, 0.16, 1.0),
		"accent": Color(1.0, 0.84, 0.30, 1.0),
		"drift_tiles": Vector2(0.45, -1.05),
		"rot_speed": 0.28,
	},
	"thuy": {
		"primary": [TEX_WEAVE_THUY],
		"secondary": [TEX_WEAVE_BANG, TEX_WEAVE_MOC_A],
		"tint": Color(0.18, 0.88, 1.0, 1.0),
		"accent": Color(0.48, 0.98, 0.84, 1.0),
		"drift_tiles": Vector2(1.05, 0.28),
		"rot_speed": 0.20,
	},
	"kim": {
		"primary": [TEX_WEAVE_KIM_A, TEX_WEAVE_KIM_B],
		"secondary": [TEX_WEAVE_QUANG, TEX_WEAVE_SPARKLE],
		"tint": Color(0.68, 0.84, 1.0, 1.0),
		"accent": Color(1.0, 0.82, 0.34, 1.0),
		"drift_tiles": Vector2(0.62, -0.70),
		"rot_speed": 0.16,
	},
	"tho": {
		"primary": [TEX_WEAVE_THO],
		"secondary": [TEX_WEAVE_KIM_B, TEX_WEAVE_MOC_B],
		"tint": Color(1.0, 0.84, 0.42, 1.0),
		"accent": Color(0.86, 0.95, 0.62, 1.0),
		"drift_tiles": Vector2(0.58, -0.42),
		"rot_speed": 0.14,
	},
	"loi": {
		"primary": [TEX_WEAVE_LOI],
		"secondary": [TEX_WEAVE_KIM_A, TEX_WEAVE_THUY],
		"tint": Color(0.76, 0.50, 1.0, 1.0),
		"accent": Color(0.32, 0.88, 1.0, 1.0),
		"drift_tiles": Vector2(0.85, -0.90),
		"rot_speed": 0.32,
	},
	"bang": {
		"primary": [TEX_WEAVE_BANG],
		"secondary": [TEX_WEAVE_THUY, TEX_WEAVE_KIM_B],
		"tint": Color(0.32, 0.78, 1.0, 1.0),
		"accent": Color(0.84, 0.94, 1.0, 1.0),
		"drift_tiles": Vector2(0.92, 0.52),
		"rot_speed": 0.18,
	},
	"am": {
		"primary": [TEX_WEAVE_AM],
		"secondary": [TEX_WEAVE_LOI, TEX_WEAVE_THUY],
		"tint": Color(0.74, 0.46, 1.0, 1.0),
		"accent": Color(0.46, 0.74, 1.0, 1.0),
		"drift_tiles": Vector2(0.42, -0.52),
		"rot_speed": 0.24,
	},
	"phong": {
		"primary": [TEX_WEAVE_PHONG],
		"secondary": [TEX_WEAVE_MOC_B, TEX_WEAVE_SPARKLE],
		"tint": Color(0.36, 0.98, 0.82, 1.0),
		"accent": Color(0.88, 1.0, 0.68, 1.0),
		"drift_tiles": Vector2(1.25, -0.45),
		"rot_speed": 0.26,
	},
}

## Ordered rare variant and core Five-Element essence keys, plus minimum variant share fraction (`8%`).
const VARIANT_ESSENCES := ["quang", "loi", "bang", "am", "phong"]
const CORE_ESSENCES := ["moc", "hoa", "thuy", "kim", "tho"]
const VARIANT_MIN_FRACTION := 0.08

## Fixed-size ring buffer capacity and duration for travel/season ink-ripples (zero per-frame allocations).
const RIPPLE_CAPACITY := 8
const RIPPLE_DURATION_TRAVEL := 0.85
const RIPPLE_DURATION_SEASON := 0.92
const RIPPLE_KIND_TRAVEL := 0
const RIPPLE_KIND_SEASON := 1

## Default tint for travel arrival golden-jade spirit ripple.
const DEFAULT_TRAVEL_TINT := Color(0.26, 0.56, 0.45, 1.0)
## Default tint for season settle warm imperial gold-jade ripple.
const DEFAULT_SEASON_TINT := Color(0.84, 0.68, 0.28, 1.0)

## 10-element independent micro-mote specs: luminous jewel palette, drift character, curl sway, twinkle rate,
## lifecycle period (`3.5-7.5 s`), and facet style (`diamond` for sharp crystal/metal/light/thunder, `orb` for organic).
const ELEMENT_MOTE_SPECS := {
	"moc": {
		"glow": Color("#38DB8C"),
		"core": Color("#ECFFF4"),
		"vel": Vector2(0.45, -1.35),
		"vel_spread": Vector2(0.70, 0.45),
		"sway_tiles": 0.68,
		"period_min": 4.4,
		"period_max": 7.2,
		"twinkle_hz": 2.4,
		"radius_min": 1.10,
		"radius_max": 2.15,
		"shape": "orb",
		"motion": "drift",
	},
	"hoa": {
		"glow": Color("#FF7028"),
		"core": Color("#FFF2BE"),
		"vel": Vector2(0.25, -2.55),
		"vel_spread": Vector2(0.85, 0.65),
		"sway_tiles": 0.62,
		"period_min": 3.5,
		"period_max": 5.6,
		"twinkle_hz": 4.6,
		"radius_min": 1.10,
		"radius_max": 2.25,
		"shape": "orb",
		"motion": "drift",
	},
	"thuy": {
		"glow": Color("#34CBE8"),
		"core": Color("#ECFDFF"),
		"vel": Vector2(1.75, 0.25),
		"vel_spread": Vector2(0.65, 0.55),
		"sway_tiles": 0.52,
		"period_min": 4.8,
		"period_max": 7.5,
		"twinkle_hz": 2.0,
		"radius_min": 1.05,
		"radius_max": 2.05,
		"shape": "orb",
		"motion": "drift",
	},
	"kim": {
		"glow": Color("#C8D4F2"),
		"core": Color("#FFFDF4"),
		"vel": Vector2(0.42, -1.55),
		"vel_spread": Vector2(0.60, 0.45),
		"sway_tiles": 0.25,
		"period_min": 4.0,
		"period_max": 6.4,
		"twinkle_hz": 3.4,
		"radius_min": 1.15,
		"radius_max": 2.20,
		"shape": "diamond",
		"motion": "drift",
	},
	"quang": {
		"glow": Color("#F6CF52"),
		"core": Color("#FFFCE4"),
		"vel": Vector2(0.18, -2.10),
		"vel_spread": Vector2(0.35, 0.45),
		"sway_tiles": 0.30,
		"period_min": 4.2,
		"period_max": 6.8,
		"twinkle_hz": 2.8,
		"radius_min": 1.15,
		"radius_max": 2.35,
		"shape": "diamond",
		"motion": "drift",
	},
	"loi": {
		"glow": Color("#9476FF"),
		"core": Color("#DFF6FF"),
		"vel": Vector2(0.50, -1.80),
		"vel_spread": Vector2(1.35, 0.85),
		"sway_tiles": 0.48,
		"period_min": 3.5,
		"period_max": 5.2,
		"twinkle_hz": 6.8,
		"radius_min": 1.10,
		"radius_max": 2.25,
		"shape": "diamond",
		"motion": "drift",
	},
	"bang": {
		"glow": Color("#7AD2F8"),
		"core": Color("#F5FDFF"),
		"vel": Vector2(1.45, 0.95),
		"vel_spread": Vector2(0.55, 0.45),
		"sway_tiles": 0.45,
		"period_min": 4.8,
		"period_max": 7.5,
		"twinkle_hz": 2.6,
		"radius_min": 1.10,
		"radius_max": 2.15,
		"shape": "diamond",
		"motion": "drift",
	},
	"tho": {
		"glow": Color("#E0A23C"),
		"core": Color("#FFF3CC"),
		"vel": Vector2(0.22, -0.82),
		"vel_spread": Vector2(0.55, 0.35),
		"sway_tiles": 0.38,
		"period_min": 5.0,
		"period_max": 7.5,
		"twinkle_hz": 1.8,
		"radius_min": 1.05,
		"radius_max": 2.05,
		"shape": "orb",
		"motion": "drift",
	},
	"am": {
		"glow": Color("#9A72E4"),
		"core": Color("#F2E6FF"),
		"vel": Vector2(0.15, -0.70),
		"vel_spread": Vector2(0.35, 0.30),
		"sway_tiles": 1.05,
		"period_min": 4.8,
		"period_max": 7.5,
		"twinkle_hz": 2.2,
		"radius_min": 1.15,
		"radius_max": 2.25,
		"shape": "orb",
		"motion": "coil",
	},
	"phong": {
		"glow": Color("#6CE6CC"),
		"core": Color("#F4FFFC"),
		"vel": Vector2(3.10, -0.75),
		"vel_spread": Vector2(0.95, 0.55),
		"sway_tiles": 0.72,
		"period_min": 3.5,
		"period_max": 5.6,
		"twinkle_hz": 3.0,
		"radius_min": 1.05,
		"radius_max": 2.10,
		"shape": "orb",
		"motion": "drift",
	},
}

## Static immutable texture cache for continent cloud-mist ribbon (baked once per process; zero per-frame work).
static var _vfx_tex_cache: Dictionary = {}
## Static direct ResourceLoader cache for all 13 raw 512x512 hand-painted weave sprites (zero CPU pixel baking).
static var _raw_weave_tex_cache: Dictionary = {}
## Static cached ink-preserving + UV-undulating weave shader.
static var _weave_shader_cache: Shader = null
static var _weave_shader_tried: bool = false

## ui_hud.json greybox.alive: {enabled, smoke: {kinds, puffs, period_s, rise, size, drift, alpha, colour, from_px}}.
var _cfg: Dictionary = {}
var _terrain: TerrainView = null
var _weave_layer: EssenceWeaveLayer = null
var _mote_layer: CanvasItem = null
var _time: float = 0.0
var _reduced_motion: bool = false
var _sources: Array = []   # [[Vector2 chimney point in local px, float symbol side px, float phase 0..1]]

## Map-to-screen transform mirrored from MapView on relayout (never queries MapView during _draw).
var _map_origin := Vector2.ZERO
var _px_per_tile: float = 0.0
var _near_weight: float = 0.0
var _grid_size := Vector2i(540, 360)

## 10-element below-label micro-mote state.
var _essence_enabled: bool = true
var _essence_anchors: Array = []   # pre-indexed, clustered, sorted highest-density first

## Subtle continent-wide drifting cloud-mist wisps (8 pre-seeded deterministic wisps, alpha 0.05–0.07).
var _cloud_wisps: Array = []

## Active world-state landmark ring sites: [{kind: "great_project"|"sect_war"|"calamity", tile: Vector2, id: String, intensity: float}].
var _world_markers: Array = []

## Pre-allocated fixed-size ring buffer for soft ink-ripples (zero allocations on trigger or tick).
var _ripple_active := PackedByteArray()
var _ripple_pos := PackedVector2Array()
var _ripple_age := PackedFloat32Array()
var _ripple_dur := PackedFloat32Array()
var _ripple_kind := PackedByteArray()
var _ripple_tint := PackedColorArray()
var _ripple_cursor: int = 0
var _active_ripple_count: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_init_ripple_buffer()
	_init_cloud_wisps()


## Sets the config ([param cfg], ui_hud.json greybox.alive) and the terrain view whose clock this layer runs.
func setup(cfg: Dictionary, terrain: TerrainView) -> void:
	_cfg = cfg
	_terrain = terrain
	_apply_motion()


## Attaches the below-label [param layer] (`EssenceWeaveLayer`) that renders undulating, ink-preserving 512x512
## hand-painted silk weaves strictly behind EssenceMoteLayer, borders, settlement icons, and place nameplates.
func set_weave_layer(layer: EssenceWeaveLayer) -> void:
	_weave_layer = layer
	if _weave_layer != null:
		_weave_layer.set_wave_time(_time if is_running() else 0.0)
	_queue_redraw_all()


## Returns the currently attached below-label silk-weave canvas layer, or null when unset.
func weave_layer() -> EssenceWeaveLayer:
	return _weave_layer


## Attaches the below-label [param layer] (`EssenceMoteLayer`) that renders independent elemental micro-fireflies
## strictly behind borders, settlement icons, and place nameplates using this layer's single clock.
func set_mote_layer(layer: CanvasItem) -> void:
	_mote_layer = layer
	_queue_redraw_all()


## Returns the currently attached below-label mote canvas layer, or null when unset.
func mote_layer() -> CanvasItem:
	return _mote_layer


## Reduced motion: the clock stops, drifting animations and smoke stop (0 per-frame work), and only
## delicate static micro-mote specks and crisp non-pulsing landmark rings remain.
func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on
	_apply_motion()


## Whether the layer is moving now (enabled, and reduced motion off).
func is_running() -> bool:
	return bool(_cfg.get("enabled", false)) and not _reduced_motion


## The clock now, in seconds (for tests).
func clock() -> float:
	return _time


## Sets the clock to [param seconds] (screenshots at a chosen moment; tests).
func set_clock(seconds: float) -> void:
	_time = seconds
	if _terrain != null:
		_terrain.set_alive_time(_time)
	if _weave_layer != null:
		_weave_layer.set_wave_time(_time if not _reduced_motion else 0.0)
	_queue_redraw_all()


## Updates the current map-to-screen transform ([param origin], [param px_per_tile], [param near_w], [param grid_size])
## pushed by MapView ahead of drawing so `_draw()` stays strictly read-only.
func set_map_view(origin: Vector2, px_per_tile: float, near_w: float, grid_size: Vector2i) -> void:
	_map_origin = origin
	_px_per_tile = px_per_tile
	_near_weight = clampf(near_w, 0.0, 1.0)
	if grid_size.x > 0 and grid_size.y > 0:
		_grid_size = grid_size
	_queue_redraw_all()


## Enables or disables the below-label 10-element micro-mote atmosphere layer (defaults to true).
func set_essence_atmosphere_enabled(enabled: bool) -> void:
	if _essence_enabled == enabled:
		return
	_essence_enabled = enabled
	_queue_redraw_all()


## Returns true when the below-label 10-element micro-mote atmosphere layer is enabled.
func is_essence_atmosphere_enabled() -> bool:
	return _essence_enabled


## Returns a shallow copy of the 10-element independent micro-mote specification dictionary (for tests and inspection).
static func essence_mote_specs() -> Dictionary:
	return ELEMENT_MOTE_SPECS.duplicate(true)


## Returns a shallow copy of the 10-element hand-painted silk-weave specification dictionary (for tests and inspection).
static func essence_weave_specs() -> Dictionary:
	return ELEMENT_WEAVE_SPECS.duplicate(true)


## Returns all 13 raw 512x512 hand-painted weave texture resource paths reused by the Hybrid Linh Khí pass.
static func essence_weave_textures() -> Array[String]:
	return ESSENCE_WEAVE_TEXTURES.duplicate()


## Classifies land essence [param density] into the Path A hierarchy:
## 1 = Barren/Ordinary (`<1.15`, 0% motes — 100% clean parchment),
## 3 = Rich Spirit Land (`1.15–1.55`), 4 = Apex Dragon Vein (`>=1.55`).
static func essence_tier_for(density: float) -> int:
	if density >= TIER_4_MIN_DENSITY:
		return 4
	if density >= ESSENCE_VISIBLE_MIN_DENSITY:
		return 3
	return 1


## Resolves the dominant land essence key for [param place] (`"quang"`, `"loi"`, `"bang"`, `"am"`, `"phong"`,
## `"moc"`, `"hoa"`, `"thuy"`, `"kim"`, or `"tho"`). Checks rare `qi.variants` first (selecting the highest
## variant at `>= 8%`, handling both `0..100` percentage and `0..1` fraction scales), then falls back to the
## highest core element in `qi.shares`, defaulting to `"moc"` when absent.
static func resolve_essence_kind(place: Dictionary) -> String:
	var qi: Dictionary = _extract_qi_dict(place)
	if qi.is_empty():
		return "moc"
	var variants_v: Variant = qi.get("variants", null)
	var shares_v: Variant = qi.get("shares", null)
	var variants: Dictionary = (variants_v as Dictionary) if variants_v is Dictionary else {}
	var shares: Dictionary = (shares_v as Dictionary) if shares_v is Dictionary else {}

	var shares_sum: float = 0.0
	for k in CORE_ESSENCES:
		if shares.has(k):
			shares_sum += maxf(0.0, float(shares.get(k, 0.0)))

	var best_var_key: String = ""
	var best_var_val: float = -1.0
	for vk in VARIANT_ESSENCES:
		if variants.has(vk):
			var v: float = float(variants.get(vk, 0.0))
			if v > best_var_val:
				best_var_val = v
				best_var_key = vk

	# Detect 0..100 percentage scale (world_continent.json) vs 0..1 normalized fraction scale cleanly.
	var is_percent_scale: bool = shares_sum > 1.5 or best_var_val > 1.0
	var var_threshold: float = (VARIANT_MIN_FRACTION * 100.0) if is_percent_scale else VARIANT_MIN_FRACTION
	if best_var_key != "" and best_var_val >= var_threshold:
		return best_var_key

	var best_core_key: String = ""
	var best_core_val: float = 0.0
	for ck in CORE_ESSENCES:
		if shares.has(ck):
			var sv: float = float(shares.get(ck, 0.0))
			if sv > best_core_val:
				best_core_val = sv
				best_core_key = ck
	if best_core_key != "":
		return best_core_key
	return "moc"


## Pre-indexes and spatially clusters essence-rich map places (`density >= 1.15`) once on world bind / state update
## (zero per-frame JSON or place scanning). Accepts MapView place dicts (`{id, tile, kind, rec}`) or direct
## `{id, tile, density, qi}` dicts.
func set_essence_places(places: Array) -> void:
	var candidates: Array = []
	for raw in places:
		if not (raw is Dictionary):
			continue
		var p: Dictionary = raw as Dictionary
		var dens: float = _extract_place_density(p)
		var tier: int = essence_tier_for(dens)
		if tier < 3:
			continue
		var tile_v: Vector2 = _extract_tile_vec2(p)
		if tile_v.x < 0.0 or tile_v.y < 0.0:
			continue
		var pid: String = str(p.get("id", ""))
		var kind: String = str(p.get("kind", Dictionary(p.get("rec", {})).get("kind", "")))
		var primary_el: String = resolve_essence_kind(p)
		candidates.append({
			"id": pid,
			"tile": tile_v,
			"density": dens,
			"tier": tier,
			"kind": kind,
			"essence": primary_el,
			"secondary_essence": _resolve_secondary_essence(p, primary_el),
		})
	# Sort highest density first (tie-break: great_seat, then deterministic id) so Apex heartlands lead their region.
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da: float = float(a.density)
		var db: float = float(b.density)
		if not is_equal_approx(da, db):
			return da > db
		var ga: bool = str(a.kind) == "great_seat"
		var gb: bool = str(b.kind) == "great_seat"
		if ga != gb:
			return ga
		return str(a.id) < str(b.id)
	)
	var kept: Array = []
	for cand in candidates:
		if kept.size() >= MAX_STORED_ESSENCE_ANCHORS:
			break
		var tier: int = int(cand.tier)
		var min_d: float = CLUSTER_DIST_T4_TILES if tier >= 4 else CLUSTER_DIST_T3_TILES
		var min_d2: float = min_d * min_d
		var pos: Vector2 = cand.tile as Vector2
		var too_close: bool = false
		for prev in kept:
			var ppos: Vector2 = (prev as Dictionary).tile as Vector2
			if pos.distance_squared_to(ppos) < min_d2:
				too_close = true
				break
		if too_close:
			continue
		var dens: float = float(cand.density)
		var richness: float = _tier_richness(tier, dens)
		var h: int = absi(hash("%s|%d|%d" % [str(cand.id), int(pos.x), int(pos.y)]))
		kept.append({
			"id": str(cand.id),
			"tile": pos,
			"density": dens,
			"tier": tier,
			"essence": str(cand.essence),
			"secondary_essence": str(cand.get("secondary_essence", "")),
			"richness": richness,
			"seed": h,
			"phase": fposmod(float(h % 10000) / 10000.0, 1.0),
			"seed_angle": fposmod(float((h / 7) % 6283) / 1000.0, TAU),
		})
	_essence_anchors = kept
	_queue_redraw_all()


## Returns the number of clustered essence-rich anchors currently indexed for below-label micro-mote rendering.
func essence_anchor_count() -> int:
	return _essence_anchors.size()


## Returns shallow copies of all indexed essence-rich anchors (for tests and inspection).
func essence_anchors() -> Array:
	var out: Array = []
	for a in _essence_anchors:
		out.append((a as Dictionary).duplicate())
	return out


## Draws undulating, ink-line-preserving 512x512 hand-painted elemental silk weaves onto [param canvas]
## (normally MapView's below-label `EssenceWeaveLayer` mounted strictly behind EssenceMoteLayer, borders, icons,
## and place nameplates). Strictly read-only; renders calm static single-layer silk weaves under reduced motion.
func draw_essence_weaves_on(canvas: Control) -> void:
	if canvas == null:
		return
	var enabled: bool = bool(_cfg.get("enabled", false))
	var view_size: Vector2 = canvas.size
	if not enabled or not _essence_enabled or _px_per_tile <= 0.0 or view_size.x <= 0.0 or view_size.y <= 0.0 or _essence_anchors.is_empty():
		return

	var sc: float = _px_per_tile
	var running: bool = is_running()
	var is_far: bool = sc < 7.0
	var far_t: float = clampf((sc - 3.0) / 4.8, 0.0, 1.0)
	var zoom_alpha: float = lerpf(0.58, 1.0, far_t)
	var zoom_scale_boost: float = lerpf(1.16, 1.0, far_t)
	var view := Rect2(Vector2.ZERO, view_size).grow(clampf(sc * 16.0, 96.0, 280.0))

	var drawn_anchors: int = 0
	var transformed: bool = false
	for raw in _essence_anchors:
		if drawn_anchors >= MAX_DRAWN_ESSENCE_ANCHORS:
			break
		var a: Dictionary = raw as Dictionary
		var anchor_pos: Vector2 = _map_origin + (a.tile as Vector2) * sc
		if not view.has_point(anchor_pos):
			continue
		drawn_anchors += 1

		var tier: int = int(a.tier)
		var rich: float = float(a.richness)
		var essence: String = str(a.essence)
		var sec_el: String = str(a.get("secondary_essence", ""))
		var spec: Dictionary = ELEMENT_WEAVE_SPECS.get(essence, ELEMENT_WEAVE_SPECS.moc) as Dictionary
		var prim_paths: Array = spec.primary as Array
		var sec_paths: Array = spec.secondary as Array
		var prim_tint: Color = spec.tint as Color
		var acc_tint: Color = spec.accent as Color
		var base_drift: Vector2 = spec.drift_tiles as Vector2
		var rot_speed: float = float(spec.rot_speed)
		var seed_val: int = int(a.seed)
		var base_ang: float = float(a.seed_angle)

		# Calm static single-layer weave under reduced_motion; 2 weaves on T3, 2-3 dual-color weaves on T4.
		var layer_count: int = 1
		if running:
			if tier >= 4:
				layer_count = 2 if is_far else (3 if rich >= 0.25 else 2)
			else:
				layer_count = 1 if sc < 5.2 else 2

		var base_width_tiles: float = (
			lerpf(10.5, 14.0, rich) if tier >= 4 else lerpf(8.5, 11.5, rich)
		) * zoom_scale_boost

		for k in layer_count:
			var salt: int = k * 97 + 31
			var u_tex: float = _hash_unit(seed_val, salt + 1)
			var u_ang: float = _hash_unit(seed_val, salt + 2)
			var u_off_a: float = _hash_unit(seed_val, salt + 3)
			var u_off_r: float = _hash_unit(seed_val, salt + 4)
			var u_sz: float = _hash_unit(seed_val, salt + 5)
			var u_ph: float = _hash_unit(seed_val, salt + 6)
			var u_dr: float = _hash_unit(seed_val, salt + 7)

			var tex_path: String = ""
			var tint: Color = prim_tint
			if k == 0:
				tex_path = str(prim_paths[int(floor(u_tex * float(prim_paths.size()))) % prim_paths.size()])
			elif k == 1:
				if tier >= 4 and sec_el != "" and ELEMENT_WEAVE_SPECS.has(sec_el):
					var s_spec: Dictionary = ELEMENT_WEAVE_SPECS[sec_el] as Dictionary
					var s_prim: Array = s_spec.primary as Array
					tex_path = str(s_prim[int(floor(u_tex * float(s_prim.size()))) % s_prim.size()])
					tint = s_spec.tint as Color
				elif prim_paths.size() > 1:
					tex_path = str(prim_paths[(int(floor(u_tex * float(prim_paths.size()))) + 1) % prim_paths.size()])
					tint = prim_tint.lerp(acc_tint, 0.35)
				else:
					tex_path = str(sec_paths[int(floor(u_tex * float(sec_paths.size()))) % sec_paths.size()])
					tint = prim_tint.lerp(acc_tint, 0.55)
			else:
				# Apex T4 third complementary weave adds interlaced dual-color silk + sparkle cluster.
				if sec_el != "" and ELEMENT_WEAVE_SPECS.has(sec_el) and u_tex < 0.48:
					tex_path = TEX_WEAVE_SPARKLE
					tint = (ELEMENT_WEAVE_SPECS[sec_el] as Dictionary).tint as Color
				else:
					tex_path = str(sec_paths[int(floor(u_tex * float(sec_paths.size()))) % sec_paths.size()])
					tint = acc_tint

			var tex: Texture2D = _weave_texture(tex_path)
			if tex == null:
				continue

			var w_tiles: float = base_width_tiles * lerpf(0.86, 1.08, u_sz)
			if k == 1:
				w_tiles *= 0.90
			elif k == 2:
				w_tiles *= 0.80
			var side_px: float = clampf(w_tiles * sc, 40.0, 340.0)

			# Spread multi-layer weaves organically around the Dragon Vein rather than stacking on one pixel.
			var off_ang: float = u_off_a * TAU + float(k) * 2.15
			var off_dist: float = (
				lerpf(0.35, 1.25, u_off_r) if k == 0 else lerpf(1.45, 3.15, u_off_r)
			)
			var layer_tile: Vector2 = (a.tile as Vector2) + Vector2(cos(off_ang), sin(off_ang)) * off_dist

			var angle: float = fposmod(base_ang + float(k) * (1.25 + u_ang * 1.45), TAU)
			var flip_h: bool = ((seed_val + k) & 1) == 1
			var breath_scale: float = 1.0
			var layer_alpha: float = (0.90 if tier >= 4 else 0.76) * zoom_alpha
			if k == 1:
				layer_alpha *= 0.90
			elif k == 2:
				layer_alpha *= 0.82

			if running:
				var freq: float = lerpf(0.42, 0.76, u_dr)
				var ph: float = float(a.phase) + u_ph + float(k) * 0.37
				var wave_s: float = sin(_time * freq + ph * TAU)
				var wave_c: float = cos(_time * (freq * 0.73) + (ph + 0.25) * TAU)
				# Gentle multidirectional organic drift + slow counter-rotation + staggered breathing.
				var drift_dir: Vector2 = base_drift.rotated((u_dr - 0.5) * 1.35 + float(k) * 1.10)
				var perp_dir := Vector2(-drift_dir.y, drift_dir.x)
				layer_tile += drift_dir * (wave_s * 0.62) + perp_dir * (wave_c * 0.38)
				var rot_sign: float = 1.0 if ((seed_val + k * 7) & 1) == 0 else -1.0
				angle += wave_c * rot_speed * 0.65 * rot_sign + sin(_time * 0.24 + ph * TAU) * 0.08
				breath_scale = 0.95 + 0.10 * (0.5 + 0.5 * wave_s)
				var breath_a: float = 0.82 + 0.18 * (0.5 + 0.5 * sin(_time * (freq * 1.15) + ph * TAU))
				layer_alpha *= breath_a
			else:
				# Reduced motion: calm deterministic single-layer silk weave.
				layer_alpha *= 0.92

			if layer_alpha <= 0.03:
				continue

			var pos: Vector2 = _map_origin + layer_tile * sc
			var draw_side: float = side_px * breath_scale
			var half_sz := Vector2(draw_side * 0.5, draw_side * 0.5)
			var dst := Rect2(-half_sz, Vector2(draw_side, draw_side))
			canvas.draw_set_transform(pos, angle, Vector2(-1.0 if flip_h else 1.0, 1.0))
			canvas.draw_texture_rect(tex, dst, false, Color(tint.r, tint.g, tint.b, clampf(layer_alpha, 0.0, 0.92)))
			transformed = true

	if transformed:
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws independent 10-element micro-fireflies, embers, dew glints, and frost specks onto [param canvas]
## (normally MapView's below-label `EssenceMoteLayer`). Strictly read-only; freezes into delicate static specks under
## reduced motion.
func draw_essence_motes_on(canvas: CanvasItem) -> void:
	if canvas == null:
		return
	var enabled: bool = bool(_cfg.get("enabled", false))
	var view_size: Vector2 = (canvas as Control).size if canvas is Control else size
	if not enabled or not _essence_enabled or _px_per_tile <= 0.0 or view_size.x <= 0.0 or view_size.y <= 0.0 or _essence_anchors.is_empty():
		return

	var sc: float = _px_per_tile
	var running: bool = is_running()
	var is_far: bool = sc < 7.0
	var radius_zoom: float = clampf(sc / 12.0, 0.56, 1.45)
	var zoom_alpha: float = lerpf(0.68, 1.0, clampf((sc - 4.0) / 5.5, 0.0, 1.0))
	var view := Rect2(Vector2.ZERO, view_size).grow(clampf(sc * 8.5, 48.0, 140.0))

	var drawn_anchors: int = 0
	for raw in _essence_anchors:
		if drawn_anchors >= MAX_DRAWN_ESSENCE_ANCHORS:
			break
		var a: Dictionary = raw as Dictionary
		var anchor_pos: Vector2 = _map_origin + (a.tile as Vector2) * sc
		if not view.has_point(anchor_pos):
			continue
		drawn_anchors += 1

		var tier: int = int(a.tier)
		var rich: float = float(a.richness)
		var essence: String = str(a.essence)
		var spec: Dictionary = ELEMENT_MOTE_SPECS.get(essence, ELEMENT_MOTE_SPECS.moc) as Dictionary
		var glow_col: Color = spec.glow as Color
		var core_col: Color = spec.core as Color
		var base_vel: Vector2 = spec.vel as Vector2
		var vel_spread: Vector2 = spec.vel_spread as Vector2
		var sway_tiles: float = float(spec.sway_tiles)
		var p_min: float = float(spec.period_min)
		var p_max: float = float(spec.period_max)
		var tw_hz: float = float(spec.twinkle_hz)
		var r_min: float = float(spec.radius_min)
		var r_max: float = float(spec.radius_max)
		var is_diamond: bool = str(spec.shape) == "diamond"
		var is_coil: bool = str(spec.motion) == "coil"
		var seed_val: int = int(a.seed)

		# 3-6 sparse independent drifting micro-fireflies per anchor (2-3 delicate specks at far overview).
		var mote_count: int = (
			(5 + int(round(rich))) if tier >= 4 else (3 + int(round(rich)))
		)
		if is_far:
			mote_count = maxi(2, mote_count / 2)

		var scatter_max: float = 6.0 if tier >= 4 else 5.2

		for m in mote_count:
			var salt: int = m * 131 + 17
			var u_ang: float = _hash_unit(seed_val, salt + 1)
			var u_rad: float = _hash_unit(seed_val, salt + 2)
			var u_vx: float = _hash_unit(seed_val, salt + 3)
			var u_vy: float = _hash_unit(seed_val, salt + 4)
			var u_per: float = _hash_unit(seed_val, salt + 5)
			var u_ph: float = _hash_unit(seed_val, salt + 6)
			var u_sz: float = _hash_unit(seed_val, salt + 7)
			var u_tw: float = _hash_unit(seed_val, salt + 8)
			var u_sw: float = _hash_unit(seed_val, salt + 9)

			# Polar scatter across ±6 tiles (square-root radius avoids clumping on the settlement marker).
			var scat_ang: float = u_ang * TAU
			var scat_r: float = (0.7 + sqrt(u_rad) * (scatter_max - 0.7))
			var home_tile: Vector2 = (a.tile as Vector2) + Vector2(cos(scat_ang), sin(scat_ang)) * scat_r

			var mote_tile: Vector2 = home_tile
			var alpha: float = (0.70 if tier >= 4 else 0.56) * zoom_alpha
			var rot_ang: float = u_ang * PI

			if running:
				var period: float = lerpf(p_min, p_max, u_per)
				var f: float = fposmod(_time / period + u_ph, 1.0)
				var life: float = pow(maxf(0.0, sin(f * PI)), 0.72)
				var twinkle: float = 0.70 + 0.30 * sin(_time * (tw_hz * lerpf(0.78, 1.26, u_tw)) + u_ph * TAU)
				alpha = life * twinkle * (0.94 if tier >= 4 else 0.80) * zoom_alpha
				if alpha <= 0.03:
					continue

				var vel := Vector2(
					base_vel.x + (u_vx - 0.5) * 2.0 * vel_spread.x,
					base_vel.y + (u_vy - 0.5) * 2.0 * vel_spread.y
				)
				if is_coil:
					# Coiling ghostly lunar-lavender wisps orbit slowly while gently rising.
					var coil_dir: float = 1.0 if u_sw >= 0.5 else -1.0
					var coil_ang: float = u_ang * TAU + f * TAU * coil_dir
					var coil_r: float = sway_tiles * lerpf(0.55, 1.15, u_sz)
					mote_tile = home_tile + Vector2(cos(coil_ang), sin(coil_ang)) * coil_r + vel * (f - 0.5)
				else:
					var fwd: Vector2 = vel.normalized() if vel.length_squared() > 0.0001 else Vector2(0.0, -1.0)
					var perp := Vector2(-fwd.y, fwd.x)
					var sway: float = sin(f * TAU * lerpf(0.85, 1.55, u_sw) + u_tw * TAU) * sway_tiles * (0.55 + 0.45 * u_sw)
					mote_tile = home_tile + vel * (f - 0.5) + perp * sway
				rot_ang += f * 1.1 * (1.0 if u_sw >= 0.5 else -1.0)
			else:
				# Reduced motion: calm deterministic static specks (no drifting, no pulsing, 0 _process ticks).
				alpha *= lerpf(0.75, 1.0, u_tw)

			var pos: Vector2 = _map_origin + mote_tile * sc
			if pos.x < -12.0 or pos.y < -12.0 or pos.x > view_size.x + 12.0 or pos.y > view_size.y + 12.0:
				continue

			var r: float = lerpf(r_min, r_max, u_sz) * radius_zoom * (1.22 if tier >= 4 else 1.08)
			r = clampf(r, 0.95, 3.6)

			# Soft jewel aura + luminous elemental body + crisp pinpoint core (zero dark smudges, zero '+' crosses).
			canvas.draw_circle(pos, r * 2.65, Color(glow_col.r, glow_col.g, glow_col.b, alpha * 0.30), true, -1.0, true)
			canvas.draw_circle(pos, r * 1.48, Color(
				lerpf(glow_col.r, core_col.r, 0.34),
				lerpf(glow_col.g, core_col.g, 0.34),
				lerpf(glow_col.b, core_col.b, 0.34),
				alpha * 0.66
			), true, -1.0, true)

			if is_diamond:
				var dr: float = r * 1.25
				var dw: float = r * 0.60
				var ca: float = cos(rot_ang)
				var sa: float = sin(rot_ang)
				var ax := Vector2(ca, sa) * dr
				var ay := Vector2(-sa, ca) * dw
				var pts := PackedVector2Array([pos + ax, pos + ay, pos - ax, pos - ay])
				canvas.draw_colored_polygon(pts, Color(core_col.r, core_col.g, core_col.b, alpha * 0.96))
			else:
				canvas.draw_circle(pos, maxf(0.75, r * 0.78), Color(core_col.r, core_col.g, core_col.b, alpha * 0.96), true, -1.0, true)


## Returns the number of drifting continent cloud-mist wisps configured on this layer.
func cloud_wisp_count() -> int:
	return _cloud_wisps.size()


## Returns the current continent tile-space position of drifting cloud-mist wisp [param index] at the current clock.
func cloud_wisp_tile_pos(index: int) -> Vector2:
	if index < 0 or index >= _cloud_wisps.size():
		return Vector2.ZERO
	var w: Dictionary = _cloud_wisps[index] as Dictionary
	var u: float = fposmod(float(w.base_u) + float(w.vel_u) * _time + 0.12, 1.24) - 0.12
	var v: float = fposmod(float(w.base_v) + float(w.vel_v) * _time + 0.12, 1.24) - 0.12
	return Vector2(u * float(_grid_size.x), v * float(_grid_size.y))


## Sets live world-state landmark ring sites: each entry `{kind: "great_project"|"sect_war"|"calamity", tile: Vector2,
## id: String, intensity: float}`. Pure display state pushed by MapView / MapScreen (zero WorldDB access).
func set_world_state_markers(markers: Array) -> void:
	var clean: Array = []
	var seen: Dictionary = {}
	for raw in markers:
		if not (raw is Dictionary):
			continue
		var m: Dictionary = raw as Dictionary
		var kind: String = str(m.get("kind", "")).strip_edges().to_lower()
		if kind != "great_project" and kind != "sect_war" and kind != "calamity":
			continue
		var tile_v: Vector2 = _extract_tile_vec2(m)
		if tile_v.x < 0.0 or tile_v.y < 0.0:
			continue
		var mid: String = str(m.get("id", "%s:%d,%d" % [kind, int(tile_v.x), int(tile_v.y)]))
		var dedup_key: String = "%s|%d,%d" % [kind, int(round(tile_v.x)), int(round(tile_v.y))]
		if seen.has(dedup_key):
			continue
		seen[dedup_key] = true
		var h: int = hash(mid)
		clean.append({
			"kind": kind,
			"tile": tile_v,
			"id": mid,
			"intensity": clampf(float(m.get("intensity", 1.0)), 0.35, 1.5),
			"phase": fposmod(float(absi(h) % 1000) / 1000.0, 1.0),
		})
	_world_markers = clean
	queue_redraw()


## Returns the count of active world-state landmark ring sites, optionally filtered by [param kind]
## (`""` for all, or `"great_project"`, `"sect_war"`, `"calamity"`).
func world_state_marker_count(kind: String = "") -> int:
	if kind == "":
		return _world_markers.size()
	var n: int = 0
	for m in _world_markers:
		if str((m as Dictionary).kind) == kind:
			n += 1
	return n


## Triggers a soft concentric sumi-e ink + golden-jade brush ripple at [param world_pos] (continent tile coordinates)
## when the player arrives at a new place. Uses a fixed-size ring buffer (zero allocations); skipped under reduced motion.
func trigger_travel_ripple(world_pos: Vector2, tint: Color = DEFAULT_TRAVEL_TINT) -> void:
	if _reduced_motion or not bool(_cfg.get("enabled", false)):
		return
	_spawn_ripple(world_pos, RIPPLE_DURATION_TRAVEL, RIPPLE_KIND_TRAVEL, tint)


## Triggers a broader concentric sumi-e ink + warm imperial gold-jade brush ripple at [param world_pos] (continent tile
## coordinates) when a season settles. Uses a fixed-size ring buffer (zero allocations); skipped under reduced motion.
func trigger_season_ripple(world_pos: Vector2) -> void:
	if _reduced_motion or not bool(_cfg.get("enabled", false)):
		return
	_spawn_ripple(world_pos, RIPPLE_DURATION_SEASON, RIPPLE_KIND_SEASON, DEFAULT_SEASON_TINT)


## Returns the number of currently active (non-expired) travel/season ink-ripples in the fixed ring buffer.
func active_ripple_count() -> int:
	return _active_ripple_count


## Where the smoke rises: [param sources] = [[local px of the chimney, symbol side px, phase 0..1]], from MapView's draw.
func set_smoke_sources(sources: Array) -> void:
	_sources = sources
	queue_redraw()


## How many chimneys smoke in view now (for tests and the shots).
func smoke_count() -> int:
	return _sources.size()


## The settlement kinds that smoke (ui_hud.json greybox.alive.smoke.kinds).
func smoke_kinds() -> Array:
	return (_cfg.get("smoke", {}) as Dictionary).get("kinds", ["city", "town", "great_seat", "minor_seat", "village"])


## The zoom (px per tile) from which the smoke shows.
func smoke_from_px() -> float:
	return float((_cfg.get("smoke", {}) as Dictionary).get("from_px", 12.0))


func _queue_redraw_all() -> void:
	queue_redraw()
	if _weave_layer != null:
		_weave_layer.queue_redraw()
	if _mote_layer != null:
		_mote_layer.queue_redraw()


func _init_ripple_buffer() -> void:
	_ripple_active.resize(RIPPLE_CAPACITY)
	_ripple_active.fill(0)
	_ripple_pos.resize(RIPPLE_CAPACITY)
	_ripple_age.resize(RIPPLE_CAPACITY)
	_ripple_dur.resize(RIPPLE_CAPACITY)
	_ripple_kind.resize(RIPPLE_CAPACITY)
	_ripple_tint.resize(RIPPLE_CAPACITY)
	_ripple_cursor = 0
	_active_ripple_count = 0


func _clear_ripples() -> void:
	_ripple_active.fill(0)
	_active_ripple_count = 0


func _spawn_ripple(world_pos: Vector2, duration: float, kind: int, tint: Color) -> void:
	var idx: int = _ripple_cursor
	var was_active: bool = _ripple_active[idx] != 0
	_ripple_active[idx] = 1
	_ripple_pos[idx] = world_pos
	_ripple_age[idx] = 0.0
	_ripple_dur[idx] = maxf(0.15, duration)
	_ripple_kind[idx] = kind
	_ripple_tint[idx] = tint
	_ripple_cursor = (idx + 1) % RIPPLE_CAPACITY
	if not was_active:
		_active_ripple_count += 1
	queue_redraw()


func _init_cloud_wisps() -> void:
	# 8 ultra-restrained drifting scroll cloud wisps (alpha 0.05–0.07) so painted brushwork stays crisp.
	_cloud_wisps = [
		{"base_u": 0.12, "base_v": 0.18, "vel_u": 0.0046, "vel_v": 0.0011, "w_tiles": 76.0, "aspect": 0.44, "alpha": 0.054, "phase": 0.2, "flip": false},
		{"base_u": 0.46, "base_v": 0.14, "vel_u": 0.0054, "vel_v": 0.0014, "w_tiles": 88.0, "aspect": 0.42, "alpha": 0.062, "phase": 1.4, "flip": true},
		{"base_u": 0.80, "base_v": 0.26, "vel_u": 0.0042, "vel_v": 0.0009, "w_tiles": 72.0, "aspect": 0.48, "alpha": 0.052, "phase": 2.7, "flip": false},
		{"base_u": 0.24, "base_v": 0.46, "vel_u": 0.0062, "vel_v": 0.0016, "w_tiles": 94.0, "aspect": 0.45, "alpha": 0.068, "phase": 3.5, "flip": true},
		{"base_u": 0.62, "base_v": 0.50, "vel_u": 0.0050, "vel_v": 0.0012, "w_tiles": 84.0, "aspect": 0.46, "alpha": 0.064, "phase": 4.3, "flip": false},
		{"base_u": 0.08, "base_v": 0.74, "vel_u": 0.0048, "vel_v": 0.0013, "w_tiles": 78.0, "aspect": 0.43, "alpha": 0.056, "phase": 5.1, "flip": true},
		{"base_u": 0.42, "base_v": 0.80, "vel_u": 0.0058, "vel_v": 0.0015, "w_tiles": 90.0, "aspect": 0.47, "alpha": 0.060, "phase": 0.9, "flip": false},
		{"base_u": 0.78, "base_v": 0.76, "vel_u": 0.0044, "vel_v": 0.0010, "w_tiles": 74.0, "aspect": 0.44, "alpha": 0.052, "phase": 2.1, "flip": true},
	]


static func _resolve_secondary_essence(place: Dictionary, primary: String) -> String:
	var qi: Dictionary = _extract_qi_dict(place)
	if qi.is_empty():
		return ""
	var variants_v: Variant = qi.get("variants", null)
	var shares_v: Variant = qi.get("shares", null)
	var variants: Dictionary = (variants_v as Dictionary) if variants_v is Dictionary else {}
	var shares: Dictionary = (shares_v as Dictionary) if shares_v is Dictionary else {}

	var shares_sum: float = 0.0
	for k in CORE_ESSENCES:
		if shares.has(k):
			shares_sum += maxf(0.0, float(shares.get(k, 0.0)))

	var best_var_key: String = ""
	var best_var_val: float = -1.0
	for vk in VARIANT_ESSENCES:
		if vk == primary:
			continue
		if variants.has(vk):
			var v: float = float(variants.get(vk, 0.0))
			if v > best_var_val:
				best_var_val = v
				best_var_key = vk

	var is_percent_scale: bool = shares_sum > 1.5 or best_var_val > 1.0
	var var_threshold: float = (VARIANT_MIN_FRACTION * 100.0) if is_percent_scale else VARIANT_MIN_FRACTION
	if best_var_key != "" and best_var_val >= var_threshold:
		return best_var_key

	var best_core_key: String = ""
	var best_core_val: float = 0.0
	var core_threshold: float = 20.0 if is_percent_scale else 0.20
	for ck in CORE_ESSENCES:
		if ck == primary:
			continue
		if shares.has(ck):
			var sv: float = float(shares.get(ck, 0.0))
			if sv > best_core_val:
				best_core_val = sv
				best_core_key = ck
	if best_core_key != "" and best_core_val >= core_threshold:
		return best_core_key
	return ""


static func _extract_qi_dict(p: Dictionary) -> Dictionary:
	var rec_v: Variant = p.get("rec", null)
	if rec_v is Dictionary:
		var q_rec: Variant = (rec_v as Dictionary).get("qi", null)
		if q_rec is Dictionary:
			return q_rec as Dictionary
	var q_top: Variant = p.get("qi", null)
	if q_top is Dictionary:
		return q_top as Dictionary
	return {}


static func _extract_place_density(p: Dictionary) -> float:
	if p.has("density"):
		return float(p.get("density", 0.0))
	var rec_v: Variant = p.get("rec", null)
	if rec_v is Dictionary:
		var rec: Dictionary = rec_v as Dictionary
		if rec.has("density"):
			return float(rec.get("density", 0.0))
		var qi_v: Variant = rec.get("qi", null)
		if qi_v is Dictionary and (qi_v as Dictionary).has("land_density"):
			return float((qi_v as Dictionary).get("land_density", 0.0))
	var qi_top: Variant = p.get("qi", null)
	if qi_top is Dictionary and (qi_top as Dictionary).has("land_density"):
		return float((qi_top as Dictionary).get("land_density", 0.0))
	return 0.0


static func _extract_tile_vec2(d: Dictionary) -> Vector2:
	var tv: Variant = d.get("tile", null)
	if tv is Vector2:
		return tv as Vector2
	if tv is Vector2i:
		return Vector2(tv as Vector2i) + Vector2(0.5, 0.5)
	if tv is Array and (tv as Array).size() >= 2:
		return Vector2(float((tv as Array)[0]) + 0.5, float((tv as Array)[1]) + 0.5)
	return Vector2(-1.0, -1.0)


static func _tier_richness(tier: int, density: float) -> float:
	match tier:
		3:
			return clampf((density - ESSENCE_VISIBLE_MIN_DENSITY) / (TIER_4_MIN_DENSITY - ESSENCE_VISIBLE_MIN_DENSITY), 0.0, 1.0)
		4:
			return clampf((density - TIER_4_MIN_DENSITY) / 0.72, 0.0, 1.0)
	return 0.0


static func _hash_unit(seed_val: int, salt: int) -> float:
	var x: int = (seed_val * 1103515245 + salt * 12345 + 97531) & 0x7fffffff
	x = ((x >> 13) ^ x) * 1274126177
	x = (x ^ (x >> 16)) & 0x7fffffff
	return float(x % 100000) / 100000.0


func _world_to_local(world_pos: Vector2) -> Vector2:
	if _px_per_tile > 0.0:
		return _map_origin + world_pos * _px_per_tile
	return world_pos


## Loads and caches the ink-preserving + UV-undulating silk-weave shader once per process.
static func _weave_shader() -> Shader:
	if not _weave_shader_tried:
		_weave_shader_tried = true
		if ResourceLoader.exists(ESSENCE_WEAVE_SHADER_PATH):
			_weave_shader_cache = ResourceLoader.load(ESSENCE_WEAVE_SHADER_PATH) as Shader
	return _weave_shader_cache


## Loads and caches a raw 512x512 black-backed hand-painted weave texture directly via ResourceLoader
## (zero CPU pixel-loop baking; GPU `map_essence_weave.gdshader` keys black void and preserves ink lines).
static func _weave_texture(path: String) -> Texture2D:
	if _raw_weave_tex_cache.has(path):
		return _raw_weave_tex_cache[path] as Texture2D
	if path == "" or not ResourceLoader.exists(path):
		_raw_weave_tex_cache[path] = null
		return null
	var tex: Texture2D = ResourceLoader.load(path) as Texture2D
	_raw_weave_tex_cache[path] = tex
	return tex


## Lazily converts black-backed RGB mist sprite into a parchment-safe luma-keyed RGBA ImageTexture (cached once).
static func _vfx_texture(path: String, floor_cut: float = 0.04, alpha_gamma: float = 0.88, max_dim: int = 256) -> Texture2D:
	if _vfx_tex_cache.has(path):
		return _vfx_tex_cache[path] as Texture2D
	if path == "" or not ResourceLoader.exists(path):
		_vfx_tex_cache[path] = null
		return null
	var raw_tex: Texture2D = load(path) as Texture2D
	if raw_tex == null:
		_vfx_tex_cache[path] = null
		return null
	var img: Image = raw_tex.get_image()
	if img == null or img.is_empty():
		_vfx_tex_cache[path] = raw_tex
		return raw_tex
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if max_dim > 0 and (img.get_width() > max_dim or img.get_height() > max_dim):
		img.resize(mini(img.get_width(), max_dim), mini(img.get_height(), max_dim), Image.INTERPOLATE_BILINEAR)
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	var data: PackedByteArray = img.get_data()
	var inv_span: float = 1.0 / maxf(0.01, 1.0 - floor_cut)
	var n: int = w * h
	for i in n:
		var o: int = i * 4
		var r: float = float(data[o]) / 255.0
		var g: float = float(data[o + 1]) / 255.0
		var b: float = float(data[o + 2]) / 255.0
		var m: float = maxf(r, maxf(g, b))
		if m <= floor_cut:
			data[o] = 0
			data[o + 1] = 0
			data[o + 2] = 0
			data[o + 3] = 0
			continue
		var a: float = pow(clampf((m - floor_cut) * inv_span, 0.0, 1.0), alpha_gamma)
		var lift: float = 1.0 / maxf(m, 0.10)
		data[o] = clampi(int(round(minf(1.0, r * lift) * 255.0)), 0, 255)
		data[o + 1] = clampi(int(round(minf(1.0, g * lift) * 255.0)), 0, 255)
		data[o + 2] = clampi(int(round(minf(1.0, b * lift) * 255.0)), 0, 255)
		data[o + 3] = clampi(int(round(a * 255.0)), 0, 255)
	var rgba_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	rgba_img.generate_mipmaps()
	var out_tex: ImageTexture = ImageTexture.create_from_image(rgba_img)
	_vfx_tex_cache[path] = out_tex
	return out_tex


func _apply_motion() -> void:
	set_process(is_running())
	if not is_running():
		_time = 0.0
		_clear_ripples()
		if _terrain != null:
			_terrain.set_alive_time(0.0)
		if _weave_layer != null:
			_weave_layer.set_wave_time(0.0)
	elif _weave_layer != null:
		_weave_layer.set_wave_time(_time)
	_queue_redraw_all()


func _process(delta: float) -> void:
	_time += delta
	if _terrain != null:
		_terrain.set_alive_time(_time)
	if _weave_layer != null:
		_weave_layer.set_wave_time(_time)
	var had_ripples: bool = _active_ripple_count > 0
	if had_ripples:
		var alive_n: int = 0
		for i in RIPPLE_CAPACITY:
			if _ripple_active[i] != 0:
				var next_age: float = _ripple_age[i] + delta
				if next_age >= _ripple_dur[i]:
					_ripple_active[i] = 0
				else:
					_ripple_age[i] = next_age
					alive_n += 1
		_active_ripple_count = alive_n
	if not _sources.is_empty() or not _cloud_wisps.is_empty() or not _world_markers.is_empty() or had_ripples:
		queue_redraw()
	if _essence_enabled and not _essence_anchors.is_empty():
		if _weave_layer != null:
			_weave_layer.queue_redraw()
		if _mote_layer != null:
			_mote_layer.queue_redraw()


func _draw() -> void:
	var enabled: bool = bool(_cfg.get("enabled", false))
	var running: bool = is_running()
	var has_view: bool = _px_per_tile > 0.0 and size.x > 0.0 and size.y > 0.0
	if running and has_view and not _cloud_wisps.is_empty():
		_draw_continent_clouds()
	if enabled and has_view and not _world_markers.is_empty():
		_draw_world_state_rings(running)
	if running and not _sources.is_empty():
		_draw_chimney_smoke()
	if running and _active_ripple_count > 0:
		_draw_ripples()


func _draw_continent_clouds() -> void:
	var mist_tex: Texture2D = _vfx_texture(TEX_MIST_RIBBON, 0.04, 0.88, 256)
	if mist_tex == null:
		return
	var sc: float = _px_per_tile
	var zoom_a: float = lerpf(1.0, 0.65, _near_weight)
	var view := Rect2(Vector2.ZERO, size)
	for raw in _cloud_wisps:
		var w: Dictionary = raw as Dictionary
		var u: float = fposmod(float(w.base_u) + float(w.vel_u) * _time + 0.12, 1.24) - 0.12
		var v: float = fposmod(float(w.base_v) + float(w.vel_v) * _time + 0.12, 1.24) - 0.12
		var pos: Vector2 = _map_origin + Vector2(u * float(_grid_size.x), v * float(_grid_size.y)) * sc
		var rw: float = clampf(float(w.w_tiles) * sc, 160.0, 480.0)
		var rh: float = rw * float(w.aspect)
		var dst := Rect2(pos - Vector2(rw * 0.5, rh * 0.5), Vector2(rw, rh))
		if not view.intersects(dst):
			continue
		var edge_u: float = clampf(minf((u + 0.12) / 0.16, (1.12 - u) / 0.16), 0.0, 1.0)
		var edge_v: float = clampf(minf((v + 0.12) / 0.16, (1.12 - v) / 0.16), 0.0, 1.0)
		var breath: float = 0.88 + 0.12 * sin(_time * 0.25 + float(w.phase))
		var a: float = clampf(float(w.alpha) * edge_u * edge_v * breath * zoom_a, 0.0, 0.075)
		if a <= 0.004:
			continue
		var col := Color(0.95, 0.96, 0.91, a)
		if bool(w.flip):
			draw_set_transform(pos, 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(mist_tex, Rect2(Vector2(-rw * 0.5, -rh * 0.5), Vector2(rw, rh)), false, col)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(mist_tex, dst, false, col)


func _draw_world_state_rings(running: bool) -> void:
	var sc: float = _px_per_tile
	var base_r: float = clampf(sc * 2.2, 14.0, 34.0)
	var view := Rect2(Vector2.ZERO, size).grow(72.0)
	for raw in _world_markers:
		var m: Dictionary = raw as Dictionary
		var at: Vector2 = _map_origin + (m.tile as Vector2) * sc
		if not view.has_point(at):
			continue
		var kind: String = str(m.kind)
		var ph: float = float(m.phase)
		var inten: float = float(m.intensity)
		if kind == "great_project":
			var gold := Color(0.88, 0.69, 0.24)
			var rim := Color(0.30, 0.20, 0.06)
			if not running:
				draw_arc(at, base_r * 0.96, 0.0, TAU, 32, Color(rim, 0.48), 3.0, true)
				draw_arc(at, base_r * 0.96, 0.0, TAU, 32, Color(gold, 0.72), 1.6, true)
				draw_arc(at, base_r * 0.72, 0.0, TAU, 28, Color(gold, 0.42), 1.1, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 2.8 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.2)
					var r: float = base_r * lerpf(0.54, 1.46, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.35) * 0.62
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.55), 3.0, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(gold, a), 1.7, true)
		elif kind == "sect_war":
			var crimson := Color(0.78, 0.16, 0.14)
			var rim := Color(0.24, 0.05, 0.05)
			if not running:
				draw_arc(at, base_r * 0.98, 0.0, TAU, 32, Color(rim, 0.58), 3.2, true)
				draw_arc(at, base_r * 0.98, 0.0, TAU, 32, Color(crimson, 0.78), 1.8, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 2.0 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.6)
					var r: float = base_r * lerpf(0.48, 1.56, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.30) * 0.70
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.62), 3.2, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(crimson, a), 1.9, true)
				var beat: float = 0.50 + 0.50 * sin(_time * 4.2 + ph * TAU)
				draw_arc(at, base_r * 0.48, 0.0, TAU, 24, Color(crimson, 0.34 + 0.24 * beat), 1.5, true)
		else:
			# Calamity / Heavenly Tribulation site: eerie violet-indigo pulses with arcane ticks.
			var indigo := Color(0.42, 0.24, 0.68)
			var glow := Color(0.70, 0.54, 0.94)
			var rim := Color(0.18, 0.09, 0.30)
			if not running:
				draw_arc(at, base_r * 0.98, 0.0, TAU, 32, Color(rim, 0.54), 3.2, true)
				draw_arc(at, base_r * 0.98, 0.0, TAU, 32, Color(indigo, 0.76), 1.8, true)
				draw_arc(at, base_r * 0.74, 0.0, TAU, 28, Color(glow, 0.45), 1.1, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 2.5 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.2)
					var r: float = base_r * lerpf(0.52, 1.52, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.32) * 0.68
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.60), 3.2, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(indigo, a), 1.8, true)
						draw_arc(at, r * 0.92, 0.0, TAU, 28, Color(glow, a * 0.55), 1.0, true)
				var rot: float = _time * 0.45 + ph * TAU
				var tick_r0: float = base_r * 0.68
				var tick_r1: float = base_r * 0.90
				for ti in 8:
					var ang: float = rot + float(ti) * (TAU / 8.0)
					var dir := Vector2(cos(ang), sin(ang))
					draw_line(at + dir * tick_r0, at + dir * tick_r1, Color(glow, 0.42), 1.2, true)


func _draw_chimney_smoke() -> void:
	var sm: Dictionary = _cfg.get("smoke", {})
	var puffs: int = int(sm.get("puffs", 3))
	var period: float = maxf(0.5, float(sm.get("period_s", 4.0)))
	var rise: float = float(sm.get("rise", 0.9))       # symbol sides a puff rises before it is gone
	var grow: float = float(sm.get("size", 0.16))      # a puff's largest radius, in symbol sides
	var drift: float = float(sm.get("drift", 0.35))    # sideways drift over the rise, in symbol sides (the wind)
	var alpha: float = float(sm.get("alpha", 0.45))
	var col: Color = Color.from_string(str(sm.get("colour", "#d8d2c4")), Color(0.85, 0.82, 0.77))
	var ink: Color = Color.from_string(str(sm.get("outline", "#5a4c3c")), Color(0.35, 0.3, 0.24))
	for s in _sources:
		var at: Vector2 = s[0]
		var side: float = s[1]
		for k in puffs:
			var f: float = fposmod(_time / period + float(k) / float(puffs) + float(s[2]), 1.0)   # 0 born .. 1 gone
			var p: Vector2 = at + Vector2(drift * side * f * f + sin(f * 6.0 + float(s[2]) * 10.0) * side * 0.03, -rise * side * f)
			var r: float = side * grow * (0.35 + 0.65 * f)
			var a: float = alpha * sin(f * PI) * (1.0 - f * 0.4)
			draw_circle(p, r + 0.7, Color(ink, a * 0.18), true, -1.0, true)   # a faint ink edge so it reads on pale land
			draw_circle(p, r, Color(col, a), true, -1.0, true)


func _draw_ripples() -> void:
	var view := Rect2(Vector2.ZERO, size).grow(96.0)
	var has_vp: bool = size.x > 0.0 and size.y > 0.0
	var ink_col := Color(0.14, 0.10, 0.07)
	for i in RIPPLE_CAPACITY:
		if _ripple_active[i] == 0:
			continue
		var at: Vector2 = _world_to_local(_ripple_pos[i])
		if has_vp and not view.has_point(at):
			continue
		var t: float = clampf(_ripple_age[i] / maxf(0.01, _ripple_dur[i]), 0.0, 1.0)
		var is_season: bool = _ripple_kind[i] == RIPPLE_KIND_SEASON
		var r_start: float = 13.0 if is_season else 9.0
		var r_end: float = 74.0 if is_season else 54.0
		# Concentric ripple 1: sumi-e ink brush expansion (ease-out cubic).
		var e1: float = 1.0 - pow(1.0 - t, 3.0)
		var r1: float = lerpf(r_start, r_end, e1)
		var a1: float = (1.0 - t) * (1.0 - t) * (0.54 if is_season else 0.60)
		var w1: float = lerpf(3.2, 0.9, e1)
		if a1 > 0.01:
			draw_arc(at, r1, 0.0, TAU, 40, Color(ink_col, a1), w1, true)
		# Concentric ripple 2: slightly lagging golden-jade spirit brush ring.
		var t2: float = clampf((t - 0.12) / 0.88, 0.0, 1.0)
		if t2 > 0.0:
			var e2: float = 1.0 - pow(1.0 - t2, 2.8)
			var r2: float = lerpf(r_start * 0.72, r_end * 0.84, e2)
			var a2: float = sin(t2 * PI) * (1.0 - t2 * 0.45) * (0.72 if is_season else 0.78)
			var w2: float = lerpf(2.4, 0.8, e2)
			var tint: Color = _ripple_tint[i]
			if a2 > 0.01:
				draw_arc(at, r2, 0.0, TAU, 36, Color(tint.r, tint.g, tint.b, a2), w2, true)
