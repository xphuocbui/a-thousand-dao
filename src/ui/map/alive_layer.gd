class_name AliveLayer
extends Control
## The map's alive layer (user 2026-11-23: "animated water, cloud shadows, seasonal snow, chimney smoke"; design/ux/hud.md
## Map zoom, Alive layer) paired with the Flowing Silk-Ribbon Qi Essence pass:
## - Below-label flowing curved silk-ribbon qi wisps rendered STRICTLY BELOW borders, settlement icons, and
##   place nameplates on MapView's `EssenceWeaveLayer` child (1 batched `ArrayMesh` draw call using
##   `map_essence_weave.gdshader` + 100% seamless tileable `map_qi_filament_tile.webp` for dual-speed GPU silk
##   filament scrolling/braiding, wispy eroded edges, and backbuffer ink-line preservation so dark mountain strokes
##   stay crisp on top);
## - Independent 10-element micro-fireflies / embers / frost-glints / static sparks rendered right above `EssenceWeaveLayer`
##   and still STRICTLY BELOW borders, settlement icons, and place nameplates on MapView's `EssenceMoteLayer` child
##   (both driven by this layer's single clock so zero extra `_process()` loops exist), subtly aligned with local qi
##   currents and gated to Rich Spirit Lands (`>=1.15`) and Apex Dragon Veins (`>=1.55`);
## - Ultra-subtle high-altitude drifting continent cloud-mist wisps across the painted scroll (`alpha 0.05–0.07`);
## - Pulsing world-state landmark rings for active Great Projects, Sect Wars, and Calamities/Tribulations;
## - Soft concentric sumi-e ink + golden-jade ripples on player travel arrival and season settle.
## MapView owns this node above its own drawing and below MapBubbles, while `EssenceWeaveLayer` (child 1) and
## `EssenceMoteLayer` (child 2) sit immediately after `TerrainView` (child 0) and strictly behind `BorderMesh` and
## `MapView._draw()`. Under reduced motion the clock stands still (`wave_time = 0.0`, 0 `_process()` ticks), animated
## drift/smoke/ripples stop, and only calm static curved silk wisps, delicate static specks, and crisp non-pulsing
## landmark rings remain. Display only.

## Painted black-backed Xianxia mist ribbon texture used for subtle continent-wide drifting clouds.
const TEX_MIST_RIBBON := "res://assets/vfx/map/map_spirit_mist_ribbon.webp"

## 100% seamless tileable RGB silk-filament texture (R = gossamer veil, G = braided silk threads, B = flow warp).
const TEX_QI_FILAMENT_TILE := "res://assets/vfx/map/map_qi_filament_tile.webp"

## GPU ink-preserving + flowing silk-filament shader driving the below-label curved qi ribbons.
const ESSENCE_WEAVE_SHADER_PATH := "res://src/ui/map/map_essence_weave.gdshader"

## Curved sinuous qi-stream spline tessellation & golden-angle scatter spacing.
const RIBBON_SEGMENTS := 8
const GOLDEN_ANGLE := 2.399963229728653

## Zoom visibility thresholds aligned with MapView's high-detail zoom (`hi_from_px = 14.0`, keeping continent view and
## broad region zoom `12.0` 100% clean): below `ESSENCE_MIN_PX_PER_TILE` both silk ribbons and micro-motes are completely
## disabled (0 vertices, 0 draw_mesh, 0 Vulkan screen_tex backbuffer copies, 0 per-frame redraws); between `13.5` and
## `17.5` they fade smoothly `0.0 -> 1.0`.
const ESSENCE_MIN_PX_PER_TILE := 13.5
const ESSENCE_FADE_FULL_PX_PER_TILE := 17.5

## Stationary stream polyline cache sampling & sentinel cycle keys (rebuilt once per 5.6–10.2 s stream lifecycle).
const STREAM_CACHE_SAMPLES := 17
const STREAM_CACHE_INTERVALS := 16
const CACHE_UNSET_CYCLE := -2147483648
const CACHE_RM_CYCLE := -2147483647

## Calmer flow tempo multipliers for micro-motes paired with the 5.6–10.2 s silk stream rhythm.
const MOTE_PERIOD_SCALE := 1.40
const MOTE_TWINKLE_SCALE := 0.78

## Smooth uphill gradient slope thresholds (density units / tile) for ridge-climbing vs summit-coiling blend.
const QI_GRAD_MIN_SLOPE := 0.004
const QI_GRAD_FULL_SLOPE := 0.022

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
## `map_essence_weave.gdshader` + seamless `map_qi_filament_tile.webp` and reuses a single batched `ArrayMesh` to draw
## all flowing curved silk-ribbon qi wisps in 1 draw call, driven by AliveLayer's single clock (zero extra `_process()`).
class EssenceWeaveLayer extends Control:
	var _owner_alive: AliveLayer = null
	var _weave_mat: ShaderMaterial = null
	var _wave_time: float = 0.0
	var _ribbon_mesh: ArrayMesh = null
	var _last_ribbon_count: int = 0
	var _draw_count: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_preset(Control.PRESET_FULL_RECT)
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_ribbon_mesh = ArrayMesh.new()
		var sh: Shader = AliveLayer._weave_shader()
		if sh != null:
			_weave_mat = ShaderMaterial.new()
			_weave_mat.shader = sh
			_weave_mat.set_shader_parameter("wave_time", 0.0)
			var ftex: Texture2D = AliveLayer.essence_filament_texture()
			if ftex != null:
				_weave_mat.set_shader_parameter("filament_tex", ftex)
			var lut_tex: Texture2D = AliveLayer.essence_element_lut_texture()
			if lut_tex != null:
				_weave_mat.set_shader_parameter("element_lut", lut_tex)
			material = _weave_mat

	## Binds the owning [param alive] layer that drives clock, view transform, and silk-ribbon drawing.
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

	## Returns the current `wave_time` uniform value driving GPU silk filament scrolling and braiding.
	func wave_time() -> float:
		if _weave_mat != null:
			return float(_weave_mat.get_shader_parameter("wave_time"))
		return _wave_time

	## Returns the attached `map_essence_weave.gdshader` ShaderMaterial, or null if shader failed to load.
	func weave_material() -> ShaderMaterial:
		return _weave_mat

	## Returns the reused batched `ArrayMesh` holding all curved silk ribbons for the current frame.
	func ribbon_mesh() -> ArrayMesh:
		return _ribbon_mesh

	## Returns the number of curved silk ribbons emitted during the most recent `_draw()` pass (for tests/inspection).
	func last_ribbon_count() -> int:
		return _last_ribbon_count

	## Returns the total number of `_draw()` passes executed on this layer (for zero-churn tests while zoomed out).
	func draw_count() -> int:
		return _draw_count

	## Uploads the batched curved-ribbon geometry into the single reused `ArrayMesh` and renders it in 1 draw call.
	func draw_batched_ribbons(
		verts: PackedVector2Array,
		uvs: PackedVector2Array,
		cols: PackedColorArray,
		indices: PackedInt32Array,
		ribbon_count: int,
		tex: Texture2D
	) -> void:
		_last_ribbon_count = ribbon_count
		if verts.is_empty() or indices.is_empty() or tex == null:
			return
		if _weave_mat != null:
			if _weave_mat.get_shader_parameter("filament_tex") == null:
				_weave_mat.set_shader_parameter("filament_tex", tex)
			if _weave_mat.get_shader_parameter("element_lut") == null:
				var lut_tex: Texture2D = AliveLayer.essence_element_lut_texture()
				if lut_tex != null:
					_weave_mat.set_shader_parameter("element_lut", lut_tex)
		if _ribbon_mesh == null:
			_ribbon_mesh = ArrayMesh.new()
		_ribbon_mesh.clear_surfaces()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = indices
		_ribbon_mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			arrays,
			[],
			{},
			Mesh.ARRAY_FLAG_USE_2D_VERTICES
		)
		draw_mesh(_ribbon_mesh, tex)

	func _draw() -> void:
		_draw_count += 1
		_last_ribbon_count = 0
		if _owner_alive != null:
			_owner_alive.draw_essence_weaves_on(self)
		if _last_ribbon_count == 0 and _ribbon_mesh != null and _ribbon_mesh.get_surface_count() > 0:
			_ribbon_mesh.clear_surfaces()


## Lightweight below-label canvas child mounted by MapView immediately after EssenceWeaveLayer (child 2) and strictly
## BEFORE BorderMesh and MapView's own drawing (borders, settlement icons, place nameplates). Delegates drawing to
## AliveLayer's independent elemental micro-firefly renderer so zero extra `_process()` loops are created.
class EssenceMoteLayer extends Control:
	var _owner_alive: AliveLayer = null
	var _mote_mesh: ArrayMesh = null
	var _last_mote_count: int = 0
	var _draw_count: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_preset(Control.PRESET_FULL_RECT)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_mote_mesh = ArrayMesh.new()

	## Binds the owning [param alive] layer that drives clock, view transform, and micro-mote drawing.
	func bind_alive(alive: AliveLayer) -> void:
		_owner_alive = alive
		queue_redraw()

	## Returns the owning AliveLayer currently driving this layer, or null when unbound.
	func owner_alive() -> AliveLayer:
		return _owner_alive

	## Returns the number of micro-motes drawn during the most recent `_draw()` pass (for tests/inspection).
	func last_mote_count() -> int:
		return _last_mote_count

	## Returns the total number of `_draw()` passes executed on this layer (for zero-churn tests while zoomed out).
	func draw_count() -> int:
		return _draw_count

	## Uploads all micro-mote glow & core quads into the single reused `ArrayMesh` and renders them in 1 draw call.
	func draw_batched_motes(
		verts: PackedVector2Array,
		uvs: PackedVector2Array,
		cols: PackedColorArray,
		indices: PackedInt32Array,
		mote_count: int,
		tex: Texture2D
	) -> void:
		_last_mote_count = mote_count
		if verts.is_empty() or indices.is_empty() or tex == null:
			return
		if _mote_mesh == null:
			_mote_mesh = ArrayMesh.new()
		_mote_mesh.clear_surfaces()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = indices
		_mote_mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			arrays,
			[],
			{},
			Mesh.ARRAY_FLAG_USE_2D_VERTICES
		)
		draw_mesh(_mote_mesh, tex)

	func _draw() -> void:
		_draw_count += 1
		_last_mote_count = 0
		if _owner_alive != null:
			_owner_alive.draw_essence_motes_on(self)
		if _last_mote_count == 0 and _mote_mesh != null and _mote_mesh.get_surface_count() > 0:
			_mote_mesh.clear_surfaces()

## Essence density tier thresholds (`<1.15` barren/ordinary = 0% weaves/motes — 100% clean parchment).
const ESSENCE_VISIBLE_MIN_DENSITY := 1.15
const TIER_3_MIN_DENSITY := ESSENCE_VISIBLE_MIN_DENSITY
const TIER_4_MIN_DENSITY := 1.55

## Spatial clustering minimum tile distances (540x360 continent grid, restrained natural density) & frame budgets.
const CLUSTER_DIST_T4_TILES := 6.8
const CLUSTER_DIST_T3_TILES := 8.4
const MAX_STORED_ESSENCE_ANCHORS := 260
const MAX_DRAWN_ESSENCE_ANCHORS := 22
const MAX_TOTAL_RIBBONS := 260
const MAX_RIBBON_VERTS := MAX_TOTAL_RIBBONS * (RIBBON_SEGMENTS + 1) * 2
const MAX_RIBBON_INDICES := MAX_TOTAL_RIBBONS * RIBBON_SEGMENTS * 6
const MAX_TOTAL_MOTES := 220
const MAX_MOTE_QUADS := MAX_TOTAL_MOTES * 3
const MAX_MOTE_VERTS := MAX_MOTE_QUADS * 4
const MAX_MOTE_INDICES := MAX_MOTE_QUADS * 6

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
		"accent": Color(0.92, 0.72, 0.32, 1.0),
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

## Canonical 10-element row ordering for the `64x20` 2D dual-gradient LUT texture (`row 2*i = primary, 2*i+1 = harmonic`).
const ELEMENT_ORDER: Array[String] = [
	"quang", "moc", "hoa", "thuy", "kim", "tho", "loi", "bang", "am", "phong"
]

## 10-element 4-stop radiant dual-gradient stops (`t = 0.00, 0.42, 0.80, 1.00`):
## vivid luminous aura -> vibrant saturated glow -> bright glowing harmonic transition -> incandescent near-white core.
const ELEMENT_GRADIENT_STOPS := {
	"hoa": {
		"primary": [Color("#FF3B1A"), Color("#FF7424"), Color("#FFCA48"), Color("#FFF8DC")],
		"harmonic": [Color("#FF681E"), Color("#FFA82E"), Color("#FFE278"), Color("#FFFDF0")],
	},
	"moc": {
		"primary": [Color("#1ED484"), Color("#48F2A6"), Color("#C8FF98"), Color("#F4FFF8")],
		"harmonic": [Color("#9CE83A"), Color("#D8F858"), Color("#F8FF9E"), Color("#FFFFEE")],
	},
	"loi": {
		"primary": [Color("#7E42FF"), Color("#B678FF"), Color("#E4C8FF"), Color("#FAF2FF")],
		"harmonic": [Color("#22B8FF"), Color("#68E6FF"), Color("#C4F8FF"), Color("#F6FEFF")],
	},
	"tho": {
		"primary": [Color("#F09B24"), Color("#FFC43E"), Color("#FFE47C"), Color("#FFFCE8")],
		"harmonic": [Color("#E8AD3A"), Color("#FFD460"), Color("#FFF0A8"), Color("#FFFFF0")],
	},
	"kim": {
		"primary": [Color("#6CA8F2"), Color("#B4D8FF"), Color("#E4F2FF"), Color("#FFFFFF")],
		"harmonic": [Color("#E8B84A"), Color("#FFDC74"), Color("#FFF0B0"), Color("#FFFFF4")],
	},
	"thuy": {
		"primary": [Color("#1CA8F0"), Color("#4CE0FF"), Color("#A8F4FF"), Color("#F2FFFF")],
		"harmonic": [Color("#1CE0BA"), Color("#5CF8D8"), Color("#B4FFF0"), Color("#F4FFFD")],
	},
	"bang": {
		"primary": [Color("#3A96FF"), Color("#7AC8FF"), Color("#CCE8FF"), Color("#F8FCFF")],
		"harmonic": [Color("#54C4FF"), Color("#9CE4FF"), Color("#DCF6FF"), Color("#FFFFFF")],
	},
	"am": {
		"primary": [Color("#8A48E8"), Color("#B878FF"), Color("#E0C4FF"), Color("#FAF2FF")],
		"harmonic": [Color("#5E64F0"), Color("#949CFF"), Color("#CED4FF"), Color("#F4F6FF")],
	},
	"phong": {
		"primary": [Color("#2ED8AE"), Color("#6CF4D2"), Color("#D0FFF0"), Color("#F8FFFD")],
		"harmonic": [Color("#6CE8A4"), Color("#B4FCD0"), Color("#E8FFEA"), Color("#FCFFFA")],
	},
	"quang": {
		"primary": [Color("#FFB828"), Color("#FFD858"), Color("#FFF2A8"), Color("#FFFFF2")],
		"harmonic": [Color("#F2D278"), Color("#FFE8A4"), Color("#FFF8D4"), Color("#FFFFFF")],
	},
}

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

## Traveler overlay visual constants (`design/ux/observer-and-chronicle.md` §7.2, Art Bible §3/§4).
## Smooth quadratic Bezier silk-gold travel arcs (0 idle lines at continental zoom; whisper-faint 1.1 px thread
## when zoomed in; luminous category-tinted arc + animated spirit bead when hovered, focused, or watched).
const TRAVELER_TRAIL_HALO_COLOR := Color(0.890196, 0.831373, 0.682353, 0.28)
const TRAVELER_TRAIL_HALO_WIDTH := 4.5
const TRAVELER_TRAIL_CORE_COLOR := Color(0.88, 0.72, 0.36, 0.88)
const TRAVELER_TRAIL_CORE_WIDTH := 2.2
const TRAVELER_IDLE_THREAD_COLOR := Color(0.68, 0.56, 0.34, 0.14)
const TRAVELER_IDLE_THREAD_WIDTH := 1.1
const TRAVELER_IDLE_MIN_NEAR_WEIGHT := 0.45
const TRAVELER_DASH_ON_PX := 10.0
const TRAVELER_DASH_OFF_PX := 6.0
const TRAVELER_DISC_FILL := Color("#1E2227")
const TRAVELER_DISC_OUTER_INK := Color("#2B2118")
const TRAVELER_DISC_INNER_BRASS := Color("#C9A25A")
const TRAVELER_DISC_BONE := Color("#E8D9B5")
const TRAVELER_DISC_IMPERIAL_GOLD := Color("#F2C96B")
const TRAVELER_DISC_RADIUS_SINGLE := 11.0  # 22 layout px visible diameter
const TRAVELER_DISC_RADIUS_CLUSTER := 12.0  # 24 layout px visible diameter
const TRAVELER_DISC_OUTER_CONTOUR_PX := 1.5
const TRAVELER_REALM_JEWEL_COLORS: Array[Color] = [
	Color("#5CC8A4"),  # 0: Luyện Khí — jade mist
	Color("#4BA8E8"),  # 1: Trúc Cơ — azure spirit
	Color("#F0C24A"),  # 2: Kết Đan — golden core
	Color("#B678F5"),  # 3: Nguyên Anh — nascent amethyst
	Color("#F26648"),  # 4: Hóa Thần — celestial vermilion-gold
]
const MEDALLION_MIN_DIAMETER_PX := 34.0
const MEDALLION_DEFAULT_DIAMETER_PX := 40.0
const MEDALLION_MAX_DIAMETER_PX := 48.0
const CALLOUT_BG_COLOR := Color("#23150E", 0.94)
const CALLOUT_BORDER_BRASS := Color("#C9A25A", 0.96)
const CALLOUT_TEXT_BONE := Color("#F6E9C8", 1.0)
const CALLOUT_SUBTEXT_COLOR := Color("#D6C098", 0.92)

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
## Static cache for the 100% seamless tileable RGB silk-filament texture.
static var _filament_tex_cache: Texture2D = null
static var _filament_tex_tried: bool = false
## Static cached 64x20 RGBA8 10-element dual-gradient LUT texture (2 horizontal 64-px rows per element, zero mipmaps).
static var _element_lut_cache: ImageTexture = null
## Static cached 32x32 antialiased soft-disc texture for 1-draw-call batched micro-motes (circles + diamonds).
static var _mote_disc_tex_cache: ImageTexture = null
## Static cached ink-preserving + flowing silk-ribbon shader.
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

## 10-element below-label silk-ribbon & micro-mote state.
var _essence_enabled: bool = true
var _essence_anchors: Array = []   # pre-indexed, clustered, sorted highest-density first
var _essence_was_visible: bool = false
var _essence_redraw_frame: int = -1
var _stream_cache_rebuilds: int = 0
var _mote_cache_rebuilds: int = 0

## Pre-smoothed continent qi-density field (`width x height`, row-major) pushed by MapView for true uphill flow.
var _qi_field_w: int = 0
var _qi_field_h: int = 0
var _qi_density_field := PackedFloat32Array()

## Pre-sized scratch geometry buffers for single-draw-call batched curved silk ribbons (zero per-frame append churn).
var _rib_verts := PackedVector2Array()
var _rib_uvs := PackedVector2Array()
var _rib_cols := PackedColorArray()
var _rib_indices := PackedInt32Array()
var _seg_frac := PackedFloat32Array()
var _seg_width_env := PackedFloat32Array()
var _seg_alpha_env := PackedFloat32Array()
var _vis_anchors := PackedInt32Array()
var _margin_anchors := PackedInt32Array()
var _mote_verts := PackedVector2Array()
var _mote_uvs := PackedVector2Array()
var _mote_cols := PackedColorArray()
var _mote_indices := PackedInt32Array()

## Flat per-anchor essence lookup arrays (parallel to `_essence_anchors`; eliminates per-frame Dictionary lookups).
var _ea_tile := PackedVector2Array()
var _ea_tier := PackedByteArray()
var _ea_rich := PackedFloat32Array()
var _ea_seed := PackedInt32Array()
var _ea_base_ang := PackedFloat32Array()
var _ea_drift_norm := PackedVector2Array()
var _ea_fast_mult := PackedFloat32Array()
var _ea_stream_offset := PackedInt32Array()
var _ea_stream_max := PackedInt32Array()
var _ea_stream_rm := PackedInt32Array()
var _ea_mote_offset := PackedInt32Array()
var _ea_mote_max := PackedInt32Array()
var _ea_mote_glow := PackedColorArray()
var _ea_mote_core := PackedColorArray()
var _ea_mote_sec_glow := PackedColorArray()
var _ea_mote_sec_core := PackedColorArray()
var _ea_mote_is_diamond := PackedByteArray()
var _ea_mote_is_coil := PackedByteArray()

## Flat stationary per-stream path cache (rebuilt once per 5.6–10.2 s cycle_idx instead of 60x/s).
var _sc_class := PackedByteArray()
var _sc_period := PackedFloat32Array()
var _sc_u_ph := PackedFloat32Array()
var _sc_el_r := PackedFloat32Array()
var _sc_v_base := PackedFloat32Array()
var _sc_u_tile_freq := PackedFloat32Array()
var _sc_comp_idx := PackedInt32Array()
var _sc_cycle_idx := PackedInt32Array()
var _sc_valid := PackedByteArray()
var _sc_span := PackedFloat32Array()
var _sc_path_len := PackedFloat32Array()
var _sc_wid_tiles := PackedFloat32Array()
var _sc_alpha_mult := PackedFloat32Array()
var _sc_u_seed := PackedFloat32Array()
var _sc_flow_spd := PackedFloat32Array()
var _sc_harm_start := PackedFloat32Array()
var _sc_harm_end := PackedFloat32Array()
var _sc_lum_start := PackedFloat32Array()
var _sc_lum_end := PackedFloat32Array()
var _sc_pts := PackedVector2Array()
var _sc_nrms := PackedVector2Array()
var _sc_pinch := PackedFloat32Array()
var _sc_alpha_s := PackedFloat32Array()

## Flat stationary companion filament cache (Class 0 heavy plumes only).
var _cc_life_off := PackedFloat32Array()
var _cc_span := PackedFloat32Array()
var _cc_width_mult := PackedFloat32Array()
var _cc_harm_start := PackedFloat32Array()
var _cc_harm_end := PackedFloat32Array()
var _cc_lum_start := PackedFloat32Array()
var _cc_lum_end := PackedFloat32Array()
var _cc_pts := PackedVector2Array()
var _cc_nrms := PackedVector2Array()
var _cc_pinch := PackedFloat32Array()
var _cc_alpha_s := PackedFloat32Array()

## Flat stationary per-mote uphill path cache (rebuilt once per 4.9–10.5 s cycle instead of 60x/s).
var _mc_use_sec := PackedByteArray()
var _mc_scat_ang := PackedFloat32Array()
var _mc_scat_r := PackedFloat32Array()
var _mc_u_ang := PackedFloat32Array()
var _mc_u_vx := PackedFloat32Array()
var _mc_u_vy := PackedFloat32Array()
var _mc_u_ph := PackedFloat32Array()
var _mc_u_sz := PackedFloat32Array()
var _mc_u_tw := PackedFloat32Array()
var _mc_u_sw := PackedFloat32Array()
var _mc_period := PackedFloat32Array()
var _mc_tw_rate := PackedFloat32Array()
var _mc_r_base := PackedFloat32Array()
var _mc_sway_freq := PackedFloat32Array()
var _mc_sway_amp := PackedFloat32Array()
var _mc_coil_r := PackedFloat32Array()
var _mc_cycle_idx := PackedInt32Array()
var _mc_valid := PackedByteArray()
var _mc_p0 := PackedVector2Array()
var _mc_p1 := PackedVector2Array()
var _mc_p2 := PackedVector2Array()
var _mc_perp := PackedVector2Array()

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

## Prepared traveler overlay trails (`agency_visible == true` only) and clustered carved discs pushed by MapView.
var _traveler_trails: Array = []
var _traveler_clusters: Array = []
var _traveler_reduced_motion: bool = false
var _traveler_colourblind: bool = false
var _traveler_hover_idx: int = -1
var _traveler_focus_idx: int = -1

## Prepared strategic lens links (animated trade flows, war frontlines, diplomatic arcs), large medallion markers,
## persistent live world happenings beacons, and transient floating season event callouts pushed by MapView.
var _strategic_links: Array = []
var _strategic_markers: Array = []
var _world_happenings: Array = []
var _season_callouts: Array = []
var _strategic_colourblind: bool = false
var _strategic_hover_kind: String = ""
var _strategic_hover_idx: int = -1
var _strategic_active_sect_id: String = ""
var _safe_rect_local: Rect2 = Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_init_ribbon_buffers()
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
		_weave_layer.set_wave_time(_time if (is_running() and _is_essence_visible()) else 0.0)
	queue_redraw()
	_sync_essence_visibility(true)


## Returns the currently attached below-label silk-weave canvas layer, or null when unset.
func weave_layer() -> EssenceWeaveLayer:
	return _weave_layer


## Attaches the below-label [param layer] (`EssenceMoteLayer`) that renders independent elemental micro-fireflies
## strictly behind borders, settlement icons, and place nameplates using this layer's single clock.
func set_mote_layer(layer: CanvasItem) -> void:
	_mote_layer = layer
	queue_redraw()
	_sync_essence_visibility(true)


## Returns the currently attached below-label mote canvas layer, or null when unset.
func mote_layer() -> CanvasItem:
	return _mote_layer


## Reduced motion: the clock stops, drifting animations and smoke stop (0 per-frame work), and only
## delicate static micro-mote specks and crisp non-pulsing landmark rings remain.
func set_reduced_motion(on: bool) -> void:
	_reduced_motion = on
	_apply_motion()


## Pushes prepared traveler overlay trails (strictly `agency_visible == true`) and clustered carved discs
## from [MapView] in zoom-stable map-local coordinates so drawing matches hit-testing 1:1.
func set_traveler_overlay(
	trails: Array,
	clusters: Array,
	reduced_motion: bool = false,
	colourblind: bool = false,
	hover_idx: int = -1,
	focus_idx: int = -1
) -> void:
	_traveler_trails = trails
	_traveler_clusters = clusters
	_traveler_reduced_motion = reduced_motion
	_traveler_colourblind = colourblind
	_traveler_hover_idx = hover_idx
	_traveler_focus_idx = focus_idx
	queue_redraw()


## Updates hovered and focused traveler cluster indices without rebuilding trail/cluster geometry.
func set_traveler_interaction_state(hover_idx: int, focus_idx: int = -1) -> void:
	if _traveler_hover_idx == hover_idx and _traveler_focus_idx == focus_idx:
		return
	_traveler_hover_idx = hover_idx
	_traveler_focus_idx = focus_idx
	queue_redraw()


## Clears all traveler trails and discs from the alive layer.
func clear_traveler_overlay() -> void:
	if _traveler_trails.is_empty() and _traveler_clusters.is_empty() and _traveler_hover_idx < 0 and _traveler_focus_idx < 0:
		return
	_traveler_trails = []
	_traveler_clusters = []
	_traveler_hover_idx = -1
	_traveler_focus_idx = -1
	queue_redraw()


## Returns the number of currently prepared visible traveler trails (`agency_visible == true` only).
func traveler_trail_count() -> int:
	return _traveler_trails.size()


## Returns the number of currently prepared traveler discs / clusters.
func traveler_cluster_count() -> int:
	return _traveler_clusters.size()


## Returns the currently focused traveler cluster index (`-1` when none is focused).
func traveler_focus_idx() -> int:
	return _traveler_focus_idx


## Pushes prepared strategic lens curved links (trade flows, severed routes, war frontlines, diplomatic arcs)
## and large painterly medallion markers from [MapView] in map-local coordinates for smooth animation.
func set_strategic_overlay(links: Array, markers: Array, colourblind: bool = false) -> void:
	_strategic_links = links
	_strategic_markers = markers
	_strategic_colourblind = colourblind
	queue_redraw()


## Clears all strategic lens links and medallion markers from the alive layer.
func clear_strategic_overlay() -> void:
	if _strategic_links.is_empty() and _strategic_markers.is_empty():
		return
	_strategic_links = []
	_strategic_markers = []
	if _strategic_hover_kind in ["lens_marker", "lens_link"]:
		_strategic_hover_kind = ""
		_strategic_hover_idx = -1
	queue_redraw()


## Pushes prepared live world happenings beacons (top non-overlapping painted medallions) in map-local coordinates.
func set_world_happenings_overlay(happenings: Array, colourblind: bool = false) -> void:
	_world_happenings = happenings
	_strategic_colourblind = colourblind
	queue_redraw()


## Pushes prepared transient season event callout pills and shockwave anchors in map-local coordinates.
func set_season_callouts_overlay(callouts: Array) -> void:
	_season_callouts = callouts
	queue_redraw()


## Updates hovered strategic overlay item (`"callout"`, `"happening"`, `"lens_marker"`, `"lens_link"`, or `""`)
## and optional active/hovered [param active_sect_id] for Sect Influence diplomatic arc filtering.
func set_strategic_hover(kind: String, idx: int, active_sect_id: String = "") -> void:
	var clean_sect: String = active_sect_id.strip_edges()
	if _strategic_hover_kind == kind and _strategic_hover_idx == idx and _strategic_active_sect_id == clean_sect:
		return
	_strategic_hover_kind = kind
	_strategic_hover_idx = idx
	_strategic_active_sect_id = clean_sect
	queue_redraw()


## Updates the unobstructed map-local safe rect (above bottom mode/legend chrome) used to clamp long arcs.
func set_safe_rect(safe_rect: Rect2) -> void:
	if _safe_rect_local == safe_rect:
		return
	_safe_rect_local = safe_rect
	queue_redraw()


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
	queue_redraw()
	var ess_vis: bool = _is_essence_visible()
	if ess_vis:
		_essence_was_visible = true
		if _weave_layer != null:
			_weave_layer.set_wave_time(_time if not _reduced_motion else 0.0)
		_queue_essence_redraw_force()
	elif _essence_was_visible:
		_essence_was_visible = false
		_queue_essence_redraw_force()


## Updates the current map-to-screen transform ([param origin], [param px_per_tile], [param near_w], [param grid_size])
## pushed by MapView ahead of drawing so `_draw()` stays strictly read-only.
func set_map_view(origin: Vector2, px_per_tile: float, near_w: float, grid_size: Vector2i) -> void:
	_map_origin = origin
	_px_per_tile = px_per_tile
	_near_weight = clampf(near_w, 0.0, 1.0)
	if grid_size.x > 0 and grid_size.y > 0:
		_grid_size = grid_size
	queue_redraw()
	_sync_essence_visibility(false)


## Enables or disables the below-label 10-element micro-mote atmosphere layer (defaults to true).
func set_essence_atmosphere_enabled(enabled: bool) -> void:
	if _essence_enabled == enabled:
		return
	_essence_enabled = enabled
	queue_redraw()
	_sync_essence_visibility(true)


## Returns true when the below-label 10-element micro-mote atmosphere layer is enabled.
func is_essence_atmosphere_enabled() -> bool:
	return _essence_enabled


## Returns true when qi ribbons and micro-motes are active at the current zoom (`px_per_tile >= ESSENCE_MIN_PX_PER_TILE`).
func is_essence_visible_at_zoom() -> bool:
	return _is_essence_visible()


## Returns cumulative stationary stream path cache rebuilds since creation (for tests and micro-benchmarks).
func stream_cache_rebuilds() -> int:
	return _stream_cache_rebuilds


## Returns cumulative stationary mote path cache rebuilds since creation (for tests and micro-benchmarks).
func mote_cache_rebuilds() -> int:
	return _mote_cache_rebuilds


## Returns a shallow copy of the 10-element independent micro-mote specification dictionary (for tests and inspection).
static func essence_mote_specs() -> Dictionary:
	return ELEMENT_MOTE_SPECS.duplicate(true)


## Returns a shallow copy of the 10-element hand-painted silk-weave specification dictionary (for tests and inspection).
static func essence_weave_specs() -> Dictionary:
	return ELEMENT_WEAVE_SPECS.duplicate(true)


## Returns all 13 raw 512x512 hand-painted weave texture resource paths retained on disk for compatibility.
static func essence_weave_textures() -> Array[String]:
	return ESSENCE_WEAVE_TEXTURES.duplicate()


## Loads and statically caches the 100% seamless tileable RGB silk-filament texture (`map_qi_filament_tile.webp`).
static func essence_filament_texture() -> Texture2D:
	if _filament_tex_tried:
		return _filament_tex_cache
	_filament_tex_tried = true
	if ResourceLoader.exists(TEX_QI_FILAMENT_TILE):
		var loaded: Texture2D = ResourceLoader.load(TEX_QI_FILAMENT_TILE) as Texture2D
		if loaded != null:
			_filament_tex_cache = loaded
			return _filament_tex_cache
	var abs_path: String = ProjectSettings.globalize_path(TEX_QI_FILAMENT_TILE)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK and not img.is_empty():
			img.generate_mipmaps()
			_filament_tex_cache = ImageTexture.create_from_image(img)
	return _filament_tex_cache


## Builds and statically caches the `64x20` RGBA8 10-element dual-gradient LUT texture (`ELEMENT_ORDER` order):
## row `2 * i + 0` holds the primary 4-stop painterly gradient and row `2 * i + 1` holds the paired harmonic gradient.
## Built without mipmaps so linear horizontal sampling never bleeds across neighboring element rows.
static func essence_element_lut_texture() -> ImageTexture:
	if _element_lut_cache != null:
		return _element_lut_cache
	const LUT_W := 64
	const LUT_H := 20
	var data := PackedByteArray()
	data.resize(LUT_W * LUT_H * 4)
	for el_i in ELEMENT_ORDER.size():
		var el: String = ELEMENT_ORDER[el_i]
		var entry: Dictionary = ELEMENT_GRADIENT_STOPS.get(el, ELEMENT_GRADIENT_STOPS["moc"]) as Dictionary
		var prim_stops: Array = entry["primary"] as Array
		var harm_stops: Array = entry["harmonic"] as Array
		var row_p: int = el_i * 2
		var row_h: int = el_i * 2 + 1
		for x in LUT_W:
			var t: float = float(x) / float(LUT_W - 1)
			var cp: Color = _sample_4stop_gradient(prim_stops, t)
			var ch: Color = _sample_4stop_gradient(harm_stops, t)
			var op: int = (row_p * LUT_W + x) * 4
			data[op] = clampi(int(round(cp.r * 255.0)), 0, 255)
			data[op + 1] = clampi(int(round(cp.g * 255.0)), 0, 255)
			data[op + 2] = clampi(int(round(cp.b * 255.0)), 0, 255)
			data[op + 3] = 255
			var oh: int = (row_h * LUT_W + x) * 4
			data[oh] = clampi(int(round(ch.r * 255.0)), 0, 255)
			data[oh + 1] = clampi(int(round(ch.g * 255.0)), 0, 255)
			data[oh + 2] = clampi(int(round(ch.b * 255.0)), 0, 255)
			data[oh + 3] = 255
	var img: Image = Image.create_from_data(LUT_W, LUT_H, false, Image.FORMAT_RGBA8, data)
	_element_lut_cache = ImageTexture.create_from_image(img)
	return _element_lut_cache


## Builds and statically caches a `32x32` RGBA8 antialiased white disc texture used to render all micro-motes
## (soft aura, luminous body, orb core, and solid-center rotated diamond facets) in 1 batched `ArrayMesh` draw call.
static func essence_mote_disc_texture() -> ImageTexture:
	if _mote_disc_tex_cache != null:
		return _mote_disc_tex_cache
	const S := 32
	var data := PackedByteArray()
	data.resize(S * S * 4)
	var half: float = float(S) * 0.5
	for y in S:
		var v: float = (float(y) + 0.5 - half) / half
		for x in S:
			var u: float = (float(x) + 0.5 - half) / half
			var d: float = sqrt(u * u + v * v)
			var a: float = clampf((1.0 - d) / 0.14, 0.0, 1.0)
			var o: int = (y * S + x) * 4
			data[o] = 255
			data[o + 1] = 255
			data[o + 2] = 255
			data[o + 3] = clampi(int(round(a * 255.0)), 0, 255)
	var img: Image = Image.create_from_data(S, S, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	_mote_disc_tex_cache = ImageTexture.create_from_image(img)
	return _mote_disc_tex_cache


static func _element_lut_index(el: String) -> int:
	var idx: int = ELEMENT_ORDER.find(el)
	return idx if idx >= 0 else 1


static func _sample_4stop_gradient(stops: Array, t: float) -> Color:
	var u: float = clampf(t, 0.0, 1.0)
	var c0: Color = stops[0] as Color
	var c1: Color = stops[1] as Color
	var c2: Color = stops[2] as Color
	var c3: Color = stops[3] as Color
	if u <= 0.42:
		return c0.lerp(c1, u / 0.42)
	if u <= 0.80:
		return c1.lerp(c2, (u - 0.42) / 0.38)
	return c2.lerp(c3, (u - 0.80) / 0.20)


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
	_rebuild_essence_slot_tables()
	queue_redraw()
	_sync_essence_visibility(true)


## Returns the number of clustered essence-rich anchors currently indexed for below-label micro-mote rendering.
func essence_anchor_count() -> int:
	return _essence_anchors.size()


## Returns shallow copies of all indexed essence-rich anchors (for tests and inspection).
func essence_anchors() -> Array:
	var out: Array = []
	for a in _essence_anchors:
		out.append((a as Dictionary).duplicate())
	return out


## Binds a pre-smoothed continent qi-density field ([param w] x [param h], row-major `PackedFloat32Array`)
## so silk streams and micro-motes flow strictly uphill from lower-qi valleys/foothills into higher-qi Spirit Lands
## and Apex Dragon Veins. Pass an empty array to fall back to the smooth anchor-density Gaussian potential.
func set_qi_field(w: int, h: int, density_field: PackedFloat32Array) -> void:
	if w > 1 and h > 1 and density_field.size() == w * h:
		_qi_field_w = w
		_qi_field_h = h
		_qi_density_field = density_field
	else:
		_qi_field_w = 0
		_qi_field_h = 0
		_qi_density_field = PackedFloat32Array()
	_invalidate_essence_caches()
	queue_redraw()
	_sync_essence_visibility(true)


## Returns true when a smoothed continent qi-density grid field is bound to this layer.
func has_qi_field() -> bool:
	return _qi_field_w > 1 and _qi_field_h > 1 and _qi_density_field.size() == _qi_field_w * _qi_field_h


## Samples the smooth continuous qi density scalar at continent [param tile_pos] (tile-center coordinates).
## Uses bilinear interpolation over the bound `ContinentGrid` density field when present, or falls back smoothly
## to a multi-scale Gaussian anchor-density potential over indexed essence anchors.
func sample_qi_density(tile_pos: Vector2) -> float:
	if has_qi_field():
		var fx: float = clampf(tile_pos.x - 0.5, 0.0, float(_qi_field_w - 1))
		var fy: float = clampf(tile_pos.y - 0.5, 0.0, float(_qi_field_h - 1))
		var x0: int = int(floor(fx))
		var y0: int = int(floor(fy))
		var x1: int = mini(x0 + 1, _qi_field_w - 1)
		var y1: int = mini(y0 + 1, _qi_field_h - 1)
		var tx: float = fx - float(x0)
		var ty: float = fy - float(y0)
		var r0: int = y0 * _qi_field_w
		var r1: int = y1 * _qi_field_w
		var d00: float = _qi_density_field[r0 + x0]
		var d10: float = _qi_density_field[r0 + x1]
		var d01: float = _qi_density_field[r1 + x0]
		var d11: float = _qi_density_field[r1 + x1]
		var top: float = d00 + (d10 - d00) * tx
		var bot: float = d01 + (d11 - d01) * tx
		return top + (bot - top) * ty

	var acc: float = 0.0
	for raw in _essence_anchors:
		var a: Dictionary = raw as Dictionary
		var d2: float = tile_pos.distance_squared_to(a.tile as Vector2)
		if d2 > 2800.0:
			continue
		var w_den: float = float(a.density)
		acc += w_den * (0.65 * exp(-d2 / 84.5) + 0.35 * exp(-d2 / 512.0))
	return acc


## Computes the smooth local uphill qi gradient `∇density` (density units / tile) at [param tile_pos] via central
## differences (`step_tiles` default `1.6`). Points strictly from lower-qi terrain toward higher-qi Spirit Lands
## and Apex Dragon Veins; magnitude approaches zero at flat summits/plateaus.
func sample_qi_gradient(tile_pos: Vector2, step_tiles: float = 1.6) -> Vector2:
	var h: float = clampf(step_tiles, 0.5, 3.0)
	var inv_2h: float = 0.5 / h
	var dx: float = (sample_qi_density(tile_pos + Vector2(h, 0.0)) - sample_qi_density(tile_pos - Vector2(h, 0.0))) * inv_2h
	var dy: float = (sample_qi_density(tile_pos + Vector2(0.0, h)) - sample_qi_density(tile_pos - Vector2(0.0, h))) * inv_2h
	return Vector2(dx, dy)


## Traces a stationary sinuous uphill cubic-Bezier streamline `[p0, p1, p2, p3]` (tile coordinates) starting at
## [param p0_tile] and climbing along the local qi gradient `∇density` (lower qi -> higher qi). Near a flat local
## summit (`|∇density| -> 0`) or narrow ridge crest, smoothly transitions into a gentle coiling/rising swirl around
## the peak instead of dead-ending or sliding downhill.
func trace_uphill_qi_path(
	p0_tile: Vector2,
	anchor_tile: Vector2,
	drift_norm: Vector2,
	path_len: float,
	bend_sign: float,
	u_hd: float,
	u_crv: float,
	u_shape: float,
	u_sw: float
) -> Array[Vector2]:
	var cur: Vector2 = p0_tile
	var step_len: float = maxf(0.6, path_len / 3.0)
	var heading_bias: float = (u_hd - 0.5) * 0.40
	var pts: Array[Vector2] = [p0_tile]
	var dirs: Array[Vector2] = []

	for _st in 3:
		var d_cur: float = sample_qi_density(cur)
		var g0: Vector2 = sample_qi_gradient(cur, 1.6)
		var g_mag: float = g0.length()
		var slope_w: float = smoothstep(QI_GRAD_MIN_SLOPE, QI_GRAD_FULL_SLOPE, g_mag)

		var from_anchor: Vector2 = cur - anchor_tile
		var dist_a: float = from_anchor.length()
		var rad_out: Vector2 = (from_anchor / dist_a) if dist_a > 0.08 else drift_norm
		var swirl_tang := Vector2(-rad_out.y, rad_out.x) * bend_sign
		var inward_pull: float = clampf((dist_a - 1.2) / 5.0, 0.10, 0.45)
		var summit_dir: Vector2 = (swirl_tang * 0.78 - rad_out * inward_pull + drift_norm * 0.20).normalized()

		var step_dir: Vector2
		if g_mag > 1e-5:
			var grad_dir: Vector2 = (g0 / g_mag).rotated(heading_bias * slope_w)
			step_dir = summit_dir.lerp(grad_dir, slope_w).normalized()
		else:
			step_dir = summit_dir

		if slope_w > 0.15:
			var mid_pt: Vector2 = cur + step_dir * (step_len * 0.5)
			var gm: Vector2 = sample_qi_gradient(mid_pt, 1.6)
			var gm_mag: float = gm.length()
			if gm_mag > QI_GRAD_MIN_SLOPE:
				var gm_w: float = smoothstep(QI_GRAD_MIN_SLOPE, QI_GRAD_FULL_SLOPE, gm_mag)
				var mid_dir: Vector2 = (gm / gm_mag).rotated(heading_bias * gm_w)
				step_dir = step_dir.lerp(mid_dir, 0.55 * gm_w).normalized()

		var next_pt: Vector2 = cur + step_dir * step_len
		var d_next: float = sample_qi_density(next_pt)
		if d_next < d_cur - 0.0015:
			# Reached or crossed a narrow peak/ridge crest: transition into a gentle peak-coiling contour swirl.
			var half_pt: Vector2 = cur + step_dir * (step_len * 0.48)
			var coil_dir: Vector2 = (swirl_tang * 0.85 + drift_norm * 0.15).normalized()
			if g_mag > 1e-5:
				coil_dir = (coil_dir * 0.72 + (g0 / g_mag) * 0.28).normalized()
			var coil_pt: Vector2 = cur + coil_dir * (step_len * 0.76)
			var d_half: float = sample_qi_density(half_pt)
			var d_coil: float = sample_qi_density(coil_pt)
			if d_coil >= d_half and d_coil >= d_cur - 0.008:
				next_pt = coil_pt
				step_dir = coil_dir
			elif d_half >= d_cur - 0.004:
				next_pt = half_pt
			else:
				next_pt = cur + coil_dir * (step_len * 0.52)
				step_dir = coil_dir

		pts.append(next_pt)
		dirs.append(step_dir)
		cur = next_pt

	var traced_len: float = (
		pts[0].distance_to(pts[1])
		+ pts[1].distance_to(pts[2])
		+ pts[2].distance_to(pts[3])
	)
	var amp: float = maxf(traced_len, 1.8) * lerpf(0.20, 0.36, u_crv)
	var perp1 := Vector2(-dirs[0].y, dirs[0].x)
	var perp2 := Vector2(-dirs[1].y, dirs[1].x)
	var p1: Vector2
	var p2: Vector2
	if u_shape < 0.64:
		# Lush sinuous S-wave winding uphill through valleys and foothills toward higher qi.
		p1 = pts[1] + perp1 * (amp * bend_sign)
		p2 = pts[2] + perp2 * (-amp * lerpf(0.62, 0.98, u_sw) * bend_sign)
	else:
		# Sweeping curling J-hook arcing gracefully up the ridge and coiling into the peak.
		p1 = pts[1] + perp1 * (amp * 0.54 * bend_sign)
		p2 = pts[2] + perp2 * (amp * 1.10 * bend_sign)
	return [pts[0], p1, p2, pts[3]]


## Draws flowing, unstable multi-strand donghua qi streams onto [param canvas] (normally MapView's below-label
## `EssenceWeaveLayer` mounted strictly behind EssenceMoteLayer, borders, icons, and place nameplates) in a single
## batched `ArrayMesh` draw call. Each stream follows a cached STATIONARY sinuous cubic-Bezier flow path `B(s)`
## (`s in 0..1`, rebuilt once per 5.6–10.2 s lifecycle instead of every frame) anchored from lower-qi valleys/foothills
## uphill into Dragon Veins while an active slice `[tail_s..head_s]` spawns, streams along `B(s)`, frays, and dissolves.
## Completely disabled below `ESSENCE_MIN_PX_PER_TILE` (0 vertices, 0 `draw_mesh`, 0 backbuffer copy); renders calm
## staggered static wisps under reduced motion.
func draw_essence_weaves_on(canvas: Control) -> void:
	if canvas == null:
		return
	var sc: float = _px_per_tile
	if sc < ESSENCE_MIN_PX_PER_TILE:
		return
	var enabled: bool = bool(_cfg.get("enabled", false))
	var view_size: Vector2 = canvas.size
	if not enabled or not _essence_enabled or view_size.x <= 0.0 or view_size.y <= 0.0 or _essence_anchors.is_empty():
		return

	var zoom_alpha: float = smoothstep(ESSENCE_MIN_PX_PER_TILE, ESSENCE_FADE_FULL_PX_PER_TILE, sc)
	if zoom_alpha <= 0.004:
		return

	var filament_tex: Texture2D = essence_filament_texture()
	if filament_tex == null:
		return

	var running: bool = is_running()
	var zoom_density: float = clampf((sc - ESSENCE_MIN_PX_PER_TILE) / 6.0, 0.35, 1.0)
	var vis_n: int = _gather_visible_anchors(view_size, sc, clampf(sc * 10.5, 64.0, 210.0))
	if vis_n == 0:
		return

	var origin: Vector2 = _map_origin
	var vi: int = 0
	var ribbon_count: int = 0
	for va_i in vis_n:
		if ribbon_count >= MAX_TOTAL_RIBBONS:
			break
		var ai: int = _vis_anchors[va_i]
		var tier: int = _ea_tier[ai]
		var rich: float = _ea_rich[ai]
		var s_off: int = _ea_stream_offset[ai]
		var smax: int = _ea_stream_max[ai]
		var raw_count: int = smax if running else _ea_stream_rm[ai]
		var stream_count: int = clampi(int(round(float(raw_count) * zoom_density)), 1, smax)
		var base_alpha: float = (lerpf(0.84, 0.96, rich) if tier >= 4 else lerpf(0.62, 0.76, rich)) * zoom_alpha

		for k in stream_count:
			if ribbon_count >= MAX_TOTAL_RIBBONS:
				break
			var slot: int = s_off + k
			var u_ph: float = _sc_u_ph[slot]
			var life_t: float = lerpf(0.16, 0.86, u_ph)
			var cycle_idx: int = 0
			if running:
				var phase_tot: float = _time / _sc_period[slot] + u_ph
				cycle_idx = int(floor(phase_tot))
				life_t = phase_tot - float(cycle_idx)

			if _sc_cycle_idx[slot] != cycle_idx:
				_rebuild_stream_slot_cache(ai, k, slot, cycle_idx)
			if _sc_valid[slot] == 0:
				continue

			var span: float = _sc_span[slot]
			var progress: float = life_t * (1.0 + span)
			var head_s: float = clampf(progress, 0.0, 1.0)
			var tail_s: float = clampf(progress - span, 0.0, 1.0)
			if head_s - tail_s <= 0.02:
				continue

			var strand_class: int = _sc_class[slot]
			var wid_tiles: float = _sc_wid_tiles[slot]
			var width_px: float
			if strand_class == 0:
				width_px = clampf(wid_tiles * sc, 13.0 if tier >= 4 else 9.5, 30.0 if tier >= 4 else 22.0)
			elif strand_class == 1:
				width_px = clampf(wid_tiles * sc, 6.8 if tier >= 4 else 5.2, 16.0 if tier >= 4 else 12.0)
			else:
				width_px = clampf(wid_tiles * sc, 3.2 if tier >= 4 else 2.6, 7.2 if tier >= 4 else 5.8)

			var path_len: float = _sc_path_len[slot]
			var u_seed: float = _sc_u_seed[slot]
			var u_flow_shift: float = (_time * _sc_flow_spd[slot]) if running else 0.0
			var el_r: float = _sc_el_r[slot]
			var stream_alpha: float = clampf(base_alpha * _sc_alpha_mult[slot], 0.0, 0.96)

			vi = _append_cached_stream_slice(
				_sc_pts, _sc_nrms, _sc_pinch, _sc_alpha_s, slot * STREAM_CACHE_SAMPLES,
				tail_s, head_s, path_len, width_px,
				u_seed, u_flow_shift, _sc_u_tile_freq[slot], _sc_v_base[slot],
				el_r, _sc_harm_start[slot], _sc_harm_end[slot],
				_sc_lum_start[slot], _sc_lum_end[slot], stream_alpha,
				origin, sc, vi
			)
			ribbon_count += 1

			# Pair each heavy billowing smoke plume (Class 0) with a peeling hair-fine glowing companion filament
			# (Class 2, UV.y 4..5) carrying the element's bright harmonic glow.
			if strand_class == 0 and ribbon_count < MAX_TOTAL_RIBBONS:
				var comp_idx: int = _sc_comp_idx[slot]
				if comp_idx >= 0:
					var comp_life: float = life_t + _cc_life_off[comp_idx]
					if comp_life > 0.0 and comp_life < 1.0:
						var comp_span: float = _cc_span[comp_idx]
						var comp_prog: float = comp_life * (1.0 + comp_span)
						var comp_head: float = clampf(comp_prog, 0.0, 1.0)
						var comp_tail: float = clampf(comp_prog - comp_span, 0.0, 1.0)
						if comp_head - comp_tail > 0.025:
							var c_width: float = clampf(width_px * _cc_width_mult[comp_idx], 2.6, 5.8)
							vi = _append_cached_stream_slice(
								_cc_pts, _cc_nrms, _cc_pinch, _cc_alpha_s, comp_idx * STREAM_CACHE_SAMPLES,
								comp_tail, comp_head, path_len, c_width,
								u_seed + 3.7, u_flow_shift * 1.25, 0.48, 4.0,
								el_r, _cc_harm_start[comp_idx], _cc_harm_end[comp_idx],
								_cc_lum_start[comp_idx], _cc_lum_end[comp_idx], clampf(stream_alpha * 0.94, 0.0, 0.95),
								origin, sc, vi
							)
							ribbon_count += 1

	if ribbon_count == 0 or vi == 0:
		return

	var ii: int = ribbon_count * RIBBON_SEGMENTS * 6
	var verts_slice: PackedVector2Array = _rib_verts.slice(0, vi)
	var uvs_slice: PackedVector2Array = _rib_uvs.slice(0, vi)
	var cols_slice: PackedColorArray = _rib_cols.slice(0, vi)
	var idx_slice: PackedInt32Array = _rib_indices.slice(0, ii)
	if canvas is EssenceWeaveLayer:
		(canvas as EssenceWeaveLayer).draw_batched_ribbons(
			verts_slice, uvs_slice, cols_slice, idx_slice, ribbon_count, filament_tex
		)
	else:
		var tmp_mesh := ArrayMesh.new()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts_slice
		arrays[Mesh.ARRAY_TEX_UV] = uvs_slice
		arrays[Mesh.ARRAY_COLOR] = cols_slice
		arrays[Mesh.ARRAY_INDEX] = idx_slice
		tmp_mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			arrays,
			[],
			{},
			Mesh.ARRAY_FLAG_USE_2D_VERTICES
		)
		canvas.draw_mesh(tmp_mesh, filament_tex)


## Evaluates a stationary sinuous flow point on cubic Bezier [param p0]..[param p3] at path coordinate [param s]
## (`0..1`) with stationary multi-harmonic lateral sinuosity baked into [param s].
static func _eval_sinuous_path(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	s: float,
	sinu_amp_px: float,
	sinu_freq: float,
	sinu_ph: float,
	fallback_tan: Vector2
) -> Vector2:
	var omt: float = 1.0 - s
	var omt2: float = omt * omt
	var s2: float = s * s
	var base_pt: Vector2 = (
		p0 * (omt2 * omt)
		+ p1 * (3.0 * omt2 * s)
		+ p2 * (3.0 * omt * s2)
		+ p3 * (s2 * s)
	)
	var dpt: Vector2 = (
		(p1 - p0) * (3.0 * omt2)
		+ (p2 - p1) * (6.0 * omt * s)
		+ (p3 - p2) * (3.0 * s2)
	)
	var tan_v: Vector2 = dpt.normalized() if dpt.length_squared() > 0.0001 else fallback_tan
	var perp := Vector2(-tan_v.y, tan_v.x)
	var wave: float = (
		0.68 * sin(s * TAU * sinu_freq + sinu_ph)
		+ 0.32 * sin(s * TAU * (sinu_freq * 1.85) + sinu_ph * 2.1)
	) * sin(s * PI)
	return base_pt + perp * (sinu_amp_px * wave)


## Writes the active travelling slice `[tail_s..head_s]` of a cached stationary qi-stream polyline directly into the
## pre-sized ribbon buffers at vertex cursor [param vi] (zero allocations, zero Bezier/trig per frame). Anchors UV.x
## to stationary path arc-length `s * path_len_tiles * u_tile_freq + u_seed` so mist flows organically along the curve.
func _append_cached_stream_slice(
	pts_arr: PackedVector2Array,
	nrms_arr: PackedVector2Array,
	pinch_arr: PackedFloat32Array,
	alpha_s_arr: PackedFloat32Array,
	poly_base: int,
	tail_s: float,
	head_s: float,
	path_len_tiles: float,
	width_px: float,
	u_seed: float,
	u_flow_shift: float,
	u_tile_freq: float,
	v_base: float,
	el_r: float,
	harm_start: float,
	harm_end: float,
	lum_start: float,
	lum_end: float,
	stream_alpha: float,
	origin: Vector2,
	sc: float,
	vi: int
) -> int:
	var span_s: float = head_s - tail_s
	var u_base: float = u_seed - u_flow_shift
	var u_scale: float = path_len_tiles * u_tile_freq
	var harm_delta: float = harm_end - harm_start
	var lum_delta: float = lum_end - lum_start
	var v_top: float = v_base + 1.0
	var ox: float = origin.x
	var oy: float = origin.y
	var max_idx: int = STREAM_CACHE_INTERVALS - 1
	var f_intervals: float = float(STREAM_CACHE_INTERVALS)

	for i in (RIBBON_SEGMENTS + 1):
		var frac: float = _seg_frac[i]
		var s: float = tail_s + span_s * frac
		var f_idx: float = s * f_intervals
		var idx0: int = int(f_idx)
		if idx0 > max_idx:
			idx0 = max_idx
		var ft: float = f_idx - float(idx0)
		var b0: int = poly_base + idx0
		var b1: int = b0 + 1
		var p0: Vector2 = pts_arr[b0]
		var p1: Vector2 = pts_arr[b1]
		var px: float = ox + (p0.x + (p1.x - p0.x) * ft) * sc
		var py: float = oy + (p0.y + (p1.y - p0.y) * ft) * sc

		var n0: Vector2 = nrms_arr[b0]
		var n1: Vector2 = nrms_arr[b1]
		var pin0: float = pinch_arr[b0]
		var half_w: float = width_px * _seg_width_env[i] * (pin0 + (pinch_arr[b1] - pin0) * ft)
		var dx: float = (n0.x + (n1.x - n0.x) * ft) * half_w
		var dy: float = (n0.y + (n1.y - n0.y) * ft) * half_w

		# CRITICAL UV RULE: Anchor UV.x to stationary path coordinate `s * path_len_tiles`, NOT `frac`.
		var u_coord: float = u_base + s * u_scale
		var al0: float = alpha_s_arr[b0]
		var a_s: float = clampf(stream_alpha * (al0 + (alpha_s_arr[b1] - al0) * ft) * _seg_alpha_env[i], 0.0, 0.98)
		var ct: float = clampf(((s * 0.65 + frac * 0.35) - 0.08) * 1.1904762, 0.0, 1.0)
		var col_mix: float = ct * ct * (3.0 - 2.0 * ct)
		var harm_s: float = clampf(harm_start + harm_delta * col_mix, 0.0, 1.0)
		var lum_s: float = clampf(lum_start + lum_delta * col_mix, 0.0, 1.0)
		var v_col := Color(el_r, harm_s, lum_s, a_s)

		_rib_verts[vi] = Vector2(px - dx, py - dy)
		_rib_verts[vi + 1] = Vector2(px + dx, py + dy)
		_rib_uvs[vi] = Vector2(u_coord, v_base)
		_rib_uvs[vi + 1] = Vector2(u_coord, v_top)
		_rib_cols[vi] = v_col
		_rib_cols[vi + 1] = v_col
		vi += 2
	return vi


## Draws independent 10-element micro-fireflies, embers, dew glints, and frost specks onto [param canvas]
## (normally MapView's below-label `EssenceMoteLayer`) in 1 batched `ArrayMesh` draw call, riding cached per-cycle
## uphill qi trajectories (zero per-frame gradient sampling, zero per-mote antialiased draw_circle churn).
## Completely disabled below `ESSENCE_MIN_PX_PER_TILE`; freezes into delicate static specks under reduced motion.
func draw_essence_motes_on(canvas: CanvasItem) -> void:
	if canvas == null:
		return
	var sc: float = _px_per_tile
	if sc < ESSENCE_MIN_PX_PER_TILE:
		return
	var enabled: bool = bool(_cfg.get("enabled", false))
	var view_size: Vector2 = (canvas as Control).size if canvas is Control else size
	if not enabled or not _essence_enabled or view_size.x <= 0.0 or view_size.y <= 0.0 or _essence_anchors.is_empty():
		return

	var zoom_alpha: float = smoothstep(ESSENCE_MIN_PX_PER_TILE, ESSENCE_FADE_FULL_PX_PER_TILE, sc)
	if zoom_alpha <= 0.004:
		return

	var disc_tex: Texture2D = essence_mote_disc_texture()
	if disc_tex == null:
		return

	var running: bool = is_running()
	var radius_zoom: float = clampf(sc / 12.0, 0.56, 1.42)
	var zoom_density: float = clampf((sc - ESSENCE_MIN_PX_PER_TILE) / 6.0, 0.35, 1.0)
	var vis_n: int = _gather_visible_anchors(view_size, sc, clampf(sc * 10.5, 64.0, 200.0))
	if vis_n == 0:
		return

	var ox: float = _map_origin.x
	var oy: float = _map_origin.y
	var vw: float = view_size.x + 12.0
	var vh: float = view_size.y + 12.0
	var mvi: int = 0
	var mote_drawn: int = 0
	const UV_TL := Vector2(0.0, 0.0)
	const UV_TR := Vector2(1.0, 0.0)
	const UV_BR := Vector2(1.0, 1.0)
	const UV_BL := Vector2(0.0, 1.0)
	const UV_SOLID := Vector2(0.5, 0.5)

	for va_i in vis_n:
		if mote_drawn >= MAX_TOTAL_MOTES:
			break
		var ai: int = _vis_anchors[va_i]
		var tier: int = _ea_tier[ai]
		var m_off: int = _ea_mote_offset[ai]
		var mmax: int = _ea_mote_max[ai]
		var mote_count: int = clampi(int(round(float(mmax) * zoom_density)), 1, mmax)
		var glow_col: Color = _ea_mote_glow[ai]
		var core_col: Color = _ea_mote_core[ai]
		var sec_glow_col: Color = _ea_mote_sec_glow[ai]
		var sec_core_col: Color = _ea_mote_sec_core[ai]
		var is_diamond: bool = _ea_mote_is_diamond[ai] != 0
		var is_coil: bool = _ea_mote_is_coil[ai] != 0
		var tier_run_a: float = (0.88 if tier >= 4 else 0.70) * zoom_alpha
		var tier_rm_a: float = (0.70 if tier >= 4 else 0.52) * zoom_alpha

		for m in mote_count:
			if mote_drawn >= MAX_TOTAL_MOTES:
				break
			var mslot: int = m_off + m
			var u_ang: float = _mc_u_ang[mslot]
			var u_ph: float = _mc_u_ph[mslot]
			var u_tw: float = _mc_u_tw[mslot]
			var u_sw: float = _mc_u_sw[mslot]
			var alpha: float
			var rot_ang: float = u_ang * PI
			var mote_tile: Vector2

			if running:
				var phase_tot: float = _time / _mc_period[mslot] + u_ph
				var cyc: int = int(floor(phase_tot))
				var f: float = phase_tot - float(cyc)
				var life: float = pow(maxf(0.0, sin(f * PI)), 0.72)
				var twinkle: float = 0.68 + 0.32 * sin(_time * _mc_tw_rate[mslot] + u_ph * TAU)
				alpha = life * twinkle * tier_run_a
				if alpha <= 0.03:
					continue
				if _mc_cycle_idx[mslot] != cyc:
					_rebuild_mote_slot_cache(ai, mslot, cyc, false)
				if _mc_valid[mslot] == 0:
					continue

				var omt: float = 1.0 - f
				var w0: float = omt * omt
				var w1: float = 2.0 * omt * f
				var w2: float = f * f
				var p0: Vector2 = _mc_p0[mslot]
				var p1: Vector2 = _mc_p1[mslot]
				var p2: Vector2 = _mc_p2[mslot]
				var perp: Vector2 = _mc_perp[mslot]
				var sway: float = sin(f * _mc_sway_freq[mslot] + u_tw * TAU) * _mc_sway_amp[mslot]
				mote_tile = Vector2(
					p0.x * w0 + p1.x * w1 + p2.x * w2 + perp.x * sway,
					p0.y * w0 + p1.y * w1 + p2.y * w2 + perp.y * sway
				)
				var curl_sign: float = 1.0 if u_sw >= 0.5 else -1.0
				if is_coil:
					var coil_ang: float = u_ang * TAU + f * TAU * curl_sign
					var coil_r: float = _mc_coil_r[mslot]
					mote_tile.x += cos(coil_ang) * coil_r
					mote_tile.y += sin(coil_ang) * coil_r
				rot_ang += f * 0.85 * curl_sign
			else:
				if _mc_cycle_idx[mslot] != CACHE_RM_CYCLE:
					_rebuild_mote_slot_cache(ai, mslot, CACHE_RM_CYCLE, true)
				mote_tile = _mc_p0[mslot]
				alpha = tier_rm_a * lerpf(0.75, 1.0, u_tw)

			var px: float = ox + mote_tile.x * sc
			var py: float = oy + mote_tile.y * sc
			if px < -12.0 or py < -12.0 or px > vw or py > vh:
				continue

			var use_sec: bool = _mc_use_sec[mslot] != 0
			var m_glow: Color = sec_glow_col if use_sec else glow_col
			var m_core: Color = sec_core_col if use_sec else core_col
			var r: float = clampf(_mc_r_base[mslot] * radius_zoom, 0.95, 3.3)

			# Quad 0: Soft jewel outer aura (r * 2.65).
			var r0: float = r * 2.65
			var c0 := Color(m_glow.r, m_glow.g, m_glow.b, alpha * 0.36)
			_mote_verts[mvi] = Vector2(px - r0, py - r0)
			_mote_verts[mvi + 1] = Vector2(px + r0, py - r0)
			_mote_verts[mvi + 2] = Vector2(px + r0, py + r0)
			_mote_verts[mvi + 3] = Vector2(px - r0, py + r0)
			_mote_uvs[mvi] = UV_TL
			_mote_uvs[mvi + 1] = UV_TR
			_mote_uvs[mvi + 2] = UV_BR
			_mote_uvs[mvi + 3] = UV_BL
			_mote_cols[mvi] = c0
			_mote_cols[mvi + 1] = c0
			_mote_cols[mvi + 2] = c0
			_mote_cols[mvi + 3] = c0
			mvi += 4

			# Quad 1: Luminous elemental body (r * 1.46).
			var r1: float = r * 1.46
			var c1 := Color(
				m_glow.r + (m_core.r - m_glow.r) * 0.34,
				m_glow.g + (m_core.g - m_glow.g) * 0.34,
				m_glow.b + (m_core.b - m_glow.b) * 0.34,
				alpha * 0.74
			)
			_mote_verts[mvi] = Vector2(px - r1, py - r1)
			_mote_verts[mvi + 1] = Vector2(px + r1, py - r1)
			_mote_verts[mvi + 2] = Vector2(px + r1, py + r1)
			_mote_verts[mvi + 3] = Vector2(px - r1, py + r1)
			_mote_uvs[mvi] = UV_TL
			_mote_uvs[mvi + 1] = UV_TR
			_mote_uvs[mvi + 2] = UV_BR
			_mote_uvs[mvi + 3] = UV_BL
			_mote_cols[mvi] = c1
			_mote_cols[mvi + 1] = c1
			_mote_cols[mvi + 2] = c1
			_mote_cols[mvi + 3] = c1
			mvi += 4

			# Quad 2: Crisp pinpoint orb core or rotated faceted diamond core.
			var c2 := Color(m_core.r, m_core.g, m_core.b, alpha * 0.96)
			if is_diamond:
				var dr: float = r * 1.26
				var dw: float = r * 0.60
				var ca: float = cos(rot_ang)
				var sa: float = sin(rot_ang)
				var axx: float = ca * dr
				var axy: float = sa * dr
				var ayx: float = -sa * dw
				var ayy: float = ca * dw
				_mote_verts[mvi] = Vector2(px + axx, py + axy)
				_mote_verts[mvi + 1] = Vector2(px + ayx, py + ayy)
				_mote_verts[mvi + 2] = Vector2(px - axx, py - axy)
				_mote_verts[mvi + 3] = Vector2(px - ayx, py - ayy)
				_mote_uvs[mvi] = UV_SOLID
				_mote_uvs[mvi + 1] = UV_SOLID
				_mote_uvs[mvi + 2] = UV_SOLID
				_mote_uvs[mvi + 3] = UV_SOLID
			else:
				var r2: float = maxf(0.78, r * 0.80)
				_mote_verts[mvi] = Vector2(px - r2, py - r2)
				_mote_verts[mvi + 1] = Vector2(px + r2, py - r2)
				_mote_verts[mvi + 2] = Vector2(px + r2, py + r2)
				_mote_verts[mvi + 3] = Vector2(px - r2, py + r2)
				_mote_uvs[mvi] = UV_TL
				_mote_uvs[mvi + 1] = UV_TR
				_mote_uvs[mvi + 2] = UV_BR
				_mote_uvs[mvi + 3] = UV_BL
			_mote_cols[mvi] = c2
			_mote_cols[mvi + 1] = c2
			_mote_cols[mvi + 2] = c2
			_mote_cols[mvi + 3] = c2
			mvi += 4
			mote_drawn += 1

	if mote_drawn == 0 or mvi == 0:
		return

	var mii: int = mote_drawn * 18
	var mv_slice: PackedVector2Array = _mote_verts.slice(0, mvi)
	var muv_slice: PackedVector2Array = _mote_uvs.slice(0, mvi)
	var mcol_slice: PackedColorArray = _mote_cols.slice(0, mvi)
	var midx_slice: PackedInt32Array = _mote_indices.slice(0, mii)
	if canvas is EssenceMoteLayer:
		(canvas as EssenceMoteLayer).draw_batched_motes(
			mv_slice, muv_slice, mcol_slice, midx_slice, mote_drawn, disc_tex
		)
	else:
		var tmp_mesh := ArrayMesh.new()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = mv_slice
		arrays[Mesh.ARRAY_TEX_UV] = muv_slice
		arrays[Mesh.ARRAY_COLOR] = mcol_slice
		arrays[Mesh.ARRAY_INDEX] = midx_slice
		tmp_mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			arrays,
			[],
			{},
			Mesh.ARRAY_FLAG_USE_2D_VERTICES
		)
		canvas.draw_mesh(tmp_mesh, disc_tex)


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


## Accepted world-state and Evergreen World Cycle landmark marker kinds (`T2-05`).
const WORLD_MARKER_KINDS := [
	"great_project",
	"sect_war",
	"calamity",
	"grand_auction",
	"beast_tide",
	"secret_realm",
	"sect_tournament",
]


## Sets live world-state landmark ring sites: each entry `{kind: "great_project"|"sect_war"|"calamity"|
## "grand_auction"|"beast_tide"|"secret_realm"|"sect_tournament", tile: Vector2, id: String, intensity: float}`.
## Pure display state pushed by MapView / MapScreen (zero WorldDB access).
func set_world_state_markers(markers: Array) -> void:
	var clean: Array = []
	var seen: Dictionary = {}
	for raw in markers:
		if not (raw is Dictionary):
			continue
		var m: Dictionary = raw as Dictionary
		var kind: String = str(m.get("kind", "")).strip_edges().to_lower()
		if not (kind in WORLD_MARKER_KINDS):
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
## (`""` for all, or any entry in [constant WORLD_MARKER_KINDS]).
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


func _is_essence_visible() -> bool:
	return (
		bool(_cfg.get("enabled", false))
		and _essence_enabled
		and not _essence_anchors.is_empty()
		and _px_per_tile >= ESSENCE_MIN_PX_PER_TILE
	)


func _queue_essence_redraw_once() -> void:
	var frame_id: int = Engine.get_process_frames()
	if _essence_redraw_frame == frame_id:
		return
	_essence_redraw_frame = frame_id
	if _weave_layer != null:
		_weave_layer.queue_redraw()
	if _mote_layer != null:
		_mote_layer.queue_redraw()


func _queue_essence_redraw_force() -> void:
	_essence_redraw_frame = Engine.get_process_frames()
	if _weave_layer != null:
		_weave_layer.queue_redraw()
	if _mote_layer != null:
		_mote_layer.queue_redraw()


func _sync_essence_visibility(force_if_visible: bool = false) -> void:
	var ess_vis: bool = _is_essence_visible()
	if ess_vis:
		var became_visible: bool = not _essence_was_visible
		_essence_was_visible = true
		if became_visible and _weave_layer != null:
			_weave_layer.set_wave_time(_time if is_running() else 0.0)
		if force_if_visible or became_visible:
			_queue_essence_redraw_force()
		else:
			_queue_essence_redraw_once()
	elif _essence_was_visible:
		_essence_was_visible = false
		_queue_essence_redraw_force()


func _init_ribbon_buffers() -> void:
	_rib_verts.resize(MAX_RIBBON_VERTS)
	_rib_uvs.resize(MAX_RIBBON_VERTS)
	_rib_cols.resize(MAX_RIBBON_VERTS)
	_rib_indices.resize(MAX_RIBBON_INDICES)
	var verts_per_ribbon: int = (RIBBON_SEGMENTS + 1) * 2
	var ii: int = 0
	for r in MAX_TOTAL_RIBBONS:
		var base_v: int = r * verts_per_ribbon
		for s in RIBBON_SEGMENTS:
			var prev_row: int = base_v + s * 2
			var curr_row: int = prev_row + 2
			_rib_indices[ii] = prev_row
			_rib_indices[ii + 1] = prev_row + 1
			_rib_indices[ii + 2] = curr_row
			_rib_indices[ii + 3] = prev_row + 1
			_rib_indices[ii + 4] = curr_row + 1
			_rib_indices[ii + 5] = curr_row
			ii += 6
	_seg_frac.resize(RIBBON_SEGMENTS + 1)
	_seg_width_env.resize(RIBBON_SEGMENTS + 1)
	_seg_alpha_env.resize(RIBBON_SEGMENTS + 1)
	for i in (RIBBON_SEGMENTS + 1):
		var frac: float = float(i) / float(RIBBON_SEGMENTS)
		_seg_frac[i] = frac
		var w_tail: float = lerpf(0.42, 1.0, smoothstep(0.0, 0.60, frac))
		var w_head: float = lerpf(1.0, 0.32, smoothstep(0.62, 1.0, frac))
		_seg_width_env[i] = 0.5 * w_tail * w_head
		var tail_fade: float = pow(smoothstep(0.0, 0.44, frac), 1.10)
		var head_fade: float = smoothstep(1.0, 0.82, frac)
		_seg_alpha_env[i] = tail_fade * head_fade
	_vis_anchors.resize(MAX_DRAWN_ESSENCE_ANCHORS)
	_margin_anchors.resize(MAX_DRAWN_ESSENCE_ANCHORS)
	_mote_verts.resize(MAX_MOTE_VERTS)
	_mote_uvs.resize(MAX_MOTE_VERTS)
	_mote_cols.resize(MAX_MOTE_VERTS)
	_mote_indices.resize(MAX_MOTE_INDICES)
	var mii: int = 0
	for q in MAX_MOTE_QUADS:
		var qb: int = q * 4
		_mote_indices[mii] = qb
		_mote_indices[mii + 1] = qb + 1
		_mote_indices[mii + 2] = qb + 2
		_mote_indices[mii + 3] = qb
		_mote_indices[mii + 4] = qb + 2
		_mote_indices[mii + 5] = qb + 3
		mii += 6


func _invalidate_essence_caches() -> void:
	if not _sc_cycle_idx.is_empty():
		_sc_cycle_idx.fill(CACHE_UNSET_CYCLE)
	if not _mc_cycle_idx.is_empty():
		_mc_cycle_idx.fill(CACHE_UNSET_CYCLE)


func _rebuild_essence_slot_tables() -> void:
	var n: int = _essence_anchors.size()
	_ea_tile.resize(n)
	_ea_tier.resize(n)
	_ea_rich.resize(n)
	_ea_seed.resize(n)
	_ea_base_ang.resize(n)
	_ea_drift_norm.resize(n)
	_ea_fast_mult.resize(n)
	_ea_stream_offset.resize(n)
	_ea_stream_max.resize(n)
	_ea_stream_rm.resize(n)
	_ea_mote_offset.resize(n)
	_ea_mote_max.resize(n)
	_ea_mote_glow.resize(n)
	_ea_mote_core.resize(n)
	_ea_mote_sec_glow.resize(n)
	_ea_mote_sec_core.resize(n)
	_ea_mote_is_diamond.resize(n)
	_ea_mote_is_coil.resize(n)

	var total_streams: int = 0
	var total_motes: int = 0
	for ai in n:
		var a: Dictionary = _essence_anchors[ai] as Dictionary
		var tier: int = int(a.tier)
		var rich: float = float(a.richness)
		var essence: String = str(a.essence)
		var sec_el: String = str(a.get("secondary_essence", ""))
		var wspec: Dictionary = ELEMENT_WEAVE_SPECS.get(essence, ELEMENT_WEAVE_SPECS.moc) as Dictionary
		var mspec: Dictionary = ELEMENT_MOTE_SPECS.get(essence, ELEMENT_MOTE_SPECS.moc) as Dictionary
		var base_drift: Vector2 = wspec.drift_tiles as Vector2
		var drift_norm: Vector2 = base_drift.normalized() if base_drift.length_squared() > 0.0001 else Vector2(0.5, -0.86)
		var has_sec_m: bool = sec_el != "" and ELEMENT_MOTE_SPECS.has(sec_el)
		var glow_col: Color = mspec.glow as Color
		var core_col: Color = mspec.core as Color

		_ea_tile[ai] = a.tile as Vector2
		_ea_tier[ai] = tier
		_ea_rich[ai] = rich
		_ea_seed[ai] = int(a.seed)
		_ea_base_ang[ai] = float(a.seed_angle)
		_ea_drift_norm[ai] = drift_norm
		_ea_fast_mult[ai] = 0.90 if (essence == "phong" or essence == "loi" or essence == "hoa") else 1.0
		_ea_stream_offset[ai] = total_streams
		var smax: int = (26 + int(round(rich * 10.0))) if tier >= 4 else (11 + int(round(rich * 5.0)))
		var srm: int = (16 + int(round(rich * 6.0))) if tier >= 4 else (7 + int(round(rich * 2.0)))
		_ea_stream_max[ai] = smax
		_ea_stream_rm[ai] = srm
		total_streams += smax

		_ea_mote_offset[ai] = total_motes
		var mmax: int = (10 + int(round(rich * 4.0))) if tier >= 4 else (5 + int(round(rich * 3.0)))
		_ea_mote_max[ai] = mmax
		total_motes += mmax

		_ea_mote_glow[ai] = glow_col
		_ea_mote_core[ai] = core_col
		_ea_mote_sec_glow[ai] = (ELEMENT_MOTE_SPECS[sec_el] as Dictionary).glow as Color if has_sec_m else glow_col
		_ea_mote_sec_core[ai] = (ELEMENT_MOTE_SPECS[sec_el] as Dictionary).core as Color if has_sec_m else core_col
		_ea_mote_is_diamond[ai] = 1 if str(mspec.shape) == "diamond" else 0
		_ea_mote_is_coil[ai] = 1 if str(mspec.motion) == "coil" else 0

	_sc_class.resize(total_streams)
	_sc_period.resize(total_streams)
	_sc_u_ph.resize(total_streams)
	_sc_el_r.resize(total_streams)
	_sc_v_base.resize(total_streams)
	_sc_u_tile_freq.resize(total_streams)
	_sc_comp_idx.resize(total_streams)
	_sc_cycle_idx.resize(total_streams)
	_sc_cycle_idx.fill(CACHE_UNSET_CYCLE)
	_sc_valid.resize(total_streams)
	_sc_valid.fill(0)
	_sc_span.resize(total_streams)
	_sc_path_len.resize(total_streams)
	_sc_wid_tiles.resize(total_streams)
	_sc_alpha_mult.resize(total_streams)
	_sc_u_seed.resize(total_streams)
	_sc_flow_spd.resize(total_streams)
	_sc_harm_start.resize(total_streams)
	_sc_harm_end.resize(total_streams)
	_sc_lum_start.resize(total_streams)
	_sc_lum_end.resize(total_streams)
	_sc_pts.resize(total_streams * STREAM_CACHE_SAMPLES)
	_sc_nrms.resize(total_streams * STREAM_CACHE_SAMPLES)
	_sc_pinch.resize(total_streams * STREAM_CACHE_SAMPLES)
	_sc_alpha_s.resize(total_streams * STREAM_CACHE_SAMPLES)

	_mc_use_sec.resize(total_motes)
	_mc_scat_ang.resize(total_motes)
	_mc_scat_r.resize(total_motes)
	_mc_u_ang.resize(total_motes)
	_mc_u_vx.resize(total_motes)
	_mc_u_vy.resize(total_motes)
	_mc_u_ph.resize(total_motes)
	_mc_u_sz.resize(total_motes)
	_mc_u_tw.resize(total_motes)
	_mc_u_sw.resize(total_motes)
	_mc_period.resize(total_motes)
	_mc_tw_rate.resize(total_motes)
	_mc_r_base.resize(total_motes)
	_mc_sway_freq.resize(total_motes)
	_mc_sway_amp.resize(total_motes)
	_mc_coil_r.resize(total_motes)
	_mc_cycle_idx.resize(total_motes)
	_mc_cycle_idx.fill(CACHE_UNSET_CYCLE)
	_mc_valid.resize(total_motes)
	_mc_valid.fill(0)
	_mc_p0.resize(total_motes)
	_mc_p1.resize(total_motes)
	_mc_p2.resize(total_motes)
	_mc_perp.resize(total_motes)

	var inv_el_count: float = 1.0 / float(ELEMENT_ORDER.size())
	var total_comps: int = 0
	for ai in n:
		var a: Dictionary = _essence_anchors[ai] as Dictionary
		var tier: int = _ea_tier[ai]
		var rich: float = _ea_rich[ai]
		var seed_val: int = _ea_seed[ai]
		var base_ang: float = _ea_base_ang[ai]
		var fast_mult: float = _ea_fast_mult[ai]
		var essence: String = str(a.essence)
		var sec_el: String = str(a.get("secondary_essence", ""))
		var has_sec_w: bool = sec_el != "" and ELEMENT_GRADIENT_STOPS.has(sec_el)
		var has_sec_m: bool = sec_el != "" and ELEMENT_MOTE_SPECS.has(sec_el)
		var prim_el_idx: int = _element_lut_index(essence)
		var sec_el_idx: int = _element_lut_index(sec_el) if has_sec_w else prim_el_idx
		var sec_share: float = 0.34 if tier >= 4 else 0.28

		var s_off: int = _ea_stream_offset[ai]
		var smax: int = _ea_stream_max[ai]
		for k in smax:
			var slot: int = s_off + k
			var life_salt: int = k * 97 + 31
			var u_per: float = _hash_unit(seed_val, life_salt + 1)
			var u_ph: float = _hash_unit(seed_val, life_salt + 2)
			var u_col_pick: float = _hash_unit(seed_val, life_salt + 3)
			var u_class: float = _hash_unit(seed_val, life_salt + 4)
			var strand_class: int = 0 if u_class < 0.32 else (1 if u_class < 0.70 else 2)
			var period: float
			var v_base: float
			var u_tile_freq: float
			if strand_class == 0:
				period = lerpf(7.2, 10.2, u_per) * fast_mult
				v_base = 0.0
				u_tile_freq = 0.28
				_sc_comp_idx[slot] = total_comps
				total_comps += 1
			elif strand_class == 1:
				period = lerpf(6.2, 9.2, u_per) * fast_mult
				v_base = 2.0
				u_tile_freq = 0.36
				_sc_comp_idx[slot] = -1
			else:
				period = lerpf(5.6, 8.4, u_per) * fast_mult
				v_base = 4.0
				u_tile_freq = 0.46
				_sc_comp_idx[slot] = -1
			var stream_el_idx: int = sec_el_idx if (has_sec_w and u_col_pick < sec_share) else prim_el_idx
			_sc_class[slot] = strand_class
			_sc_period[slot] = period
			_sc_u_ph[slot] = u_ph
			_sc_el_r[slot] = (float(clampi(stream_el_idx, 0, ELEMENT_ORDER.size() - 1)) + 0.5) * inv_el_count
			_sc_v_base[slot] = v_base
			_sc_u_tile_freq[slot] = u_tile_freq

		var mspec: Dictionary = ELEMENT_MOTE_SPECS.get(essence, ELEMENT_MOTE_SPECS.moc) as Dictionary
		var sway_tiles: float = float(mspec.sway_tiles)
		var p_min: float = float(mspec.period_min)
		var p_max: float = float(mspec.period_max)
		var tw_hz: float = float(mspec.twinkle_hz)
		var r_min: float = float(mspec.radius_min)
		var r_max: float = float(mspec.radius_max)
		var scatter_max: float = lerpf(9.0, 11.8, rich) if tier >= 4 else lerpf(5.8, 8.0, rich)
		var tier_r_mult: float = 1.18 if tier >= 4 else 1.04
		var m_off: int = _ea_mote_offset[ai]
		var mmax: int = _ea_mote_max[ai]
		for m in mmax:
			var mslot: int = m_off + m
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
			_mc_use_sec[mslot] = 1 if (has_sec_m and (m % 3 == 1)) else 0
			_mc_scat_ang[mslot] = base_ang + float(m) * GOLDEN_ANGLE + (u_ang - 0.5) * 0.88
			_mc_scat_r[mslot] = 1.4 + sqrt(u_rad) * (scatter_max - 1.4)
			_mc_u_ang[mslot] = u_ang
			_mc_u_vx[mslot] = u_vx
			_mc_u_vy[mslot] = u_vy
			_mc_u_ph[mslot] = u_ph
			_mc_u_sz[mslot] = u_sz
			_mc_u_tw[mslot] = u_tw
			_mc_u_sw[mslot] = u_sw
			_mc_period[mslot] = lerpf(p_min, p_max, u_per) * MOTE_PERIOD_SCALE
			_mc_tw_rate[mslot] = tw_hz * MOTE_TWINKLE_SCALE * lerpf(0.78, 1.26, u_tw)
			_mc_r_base[mslot] = lerpf(r_min, r_max, u_sz) * tier_r_mult
			_mc_sway_freq[mslot] = TAU * lerpf(0.85, 1.45, u_sw)
			_mc_sway_amp[mslot] = sway_tiles * (0.42 + 0.36 * u_sw)
			_mc_coil_r[mslot] = sway_tiles * lerpf(0.32, 0.68, u_sz)

	_cc_life_off.resize(total_comps)
	_cc_span.resize(total_comps)
	_cc_width_mult.resize(total_comps)
	_cc_harm_start.resize(total_comps)
	_cc_harm_end.resize(total_comps)
	_cc_lum_start.resize(total_comps)
	_cc_lum_end.resize(total_comps)
	_cc_pts.resize(total_comps * STREAM_CACHE_SAMPLES)
	_cc_nrms.resize(total_comps * STREAM_CACHE_SAMPLES)
	_cc_pinch.resize(total_comps * STREAM_CACHE_SAMPLES)
	_cc_alpha_s.resize(total_comps * STREAM_CACHE_SAMPLES)


func _gather_visible_anchors(view_size: Vector2, sc: float, pad_px: float) -> int:
	var n: int = _ea_tile.size()
	if n == 0:
		return 0
	var ox: float = _map_origin.x
	var oy: float = _map_origin.y
	var vw: float = view_size.x
	var vh: float = view_size.y
	var min_x: float = -pad_px
	var min_y: float = -pad_px
	var max_x: float = vw + pad_px
	var max_y: float = vh + pad_px
	var vis_n: int = 0
	var mar_n: int = 0
	for ai in n:
		var t: Vector2 = _ea_tile[ai]
		var px: float = ox + t.x * sc
		var py: float = oy + t.y * sc
		if px >= 0.0 and px <= vw and py >= 0.0 and py <= vh:
			_vis_anchors[vis_n] = ai
			vis_n += 1
			if vis_n >= MAX_DRAWN_ESSENCE_ANCHORS:
				return vis_n
		elif mar_n < MAX_DRAWN_ESSENCE_ANCHORS and px >= min_x and px <= max_x and py >= min_y and py <= max_y:
			_margin_anchors[mar_n] = ai
			mar_n += 1
	var take: int = mini(mar_n, MAX_DRAWN_ESSENCE_ANCHORS - vis_n)
	for mi in take:
		_vis_anchors[vis_n] = _margin_anchors[mi]
		vis_n += 1
	return vis_n


static func _bake_stationary_polyline(
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	p3: Vector2,
	sinu_amp_tiles: float,
	sinu_freq: float,
	sinu_ph: float,
	pinch_freq: float,
	pinch_ph: float,
	strand_class: int,
	pts_out: PackedVector2Array,
	nrms_out: PackedVector2Array,
	pinch_out: PackedFloat32Array,
	alpha_s_out: PackedFloat32Array,
	poly_base: int
) -> void:
	var fallback_tan: Vector2 = (p3 - p0).normalized() if p0.distance_squared_to(p3) > 0.001 else Vector2(1.0, 0.0)
	var inv_int: float = 1.0 / float(STREAM_CACHE_INTERVALS)
	for j in STREAM_CACHE_SAMPLES:
		var s: float = float(j) * inv_int
		pts_out[poly_base + j] = _eval_sinuous_path(p0, p1, p2, p3, s, sinu_amp_tiles, sinu_freq, sinu_ph, fallback_tan)
		var billow_wave: float = (
			0.66 * sin(s * TAU * pinch_freq + pinch_ph)
			+ 0.34 * cos(s * TAU * (pinch_freq * 1.71) + pinch_ph * 1.9)
		)
		if strand_class == 0:
			pinch_out[poly_base + j] = clampf(1.00 + 0.48 * billow_wave, 0.52, 1.48)
		elif strand_class == 1:
			pinch_out[poly_base + j] = clampf(0.94 + 0.34 * billow_wave, 0.60, 1.28)
		else:
			pinch_out[poly_base + j] = clampf(0.94 + 0.24 * billow_wave, 0.70, 1.18)
		var path_end_fade: float = smoothstep(0.0, 0.15, s) * smoothstep(1.0, 0.85, s)
		var uphill_alpha_lift: float = 0.80 + 0.28 * smoothstep(0.0, 0.82, s)
		alpha_s_out[poly_base + j] = path_end_fade * uphill_alpha_lift
	for j in STREAM_CACHE_SAMPLES:
		var dpt: Vector2
		if j == 0:
			dpt = pts_out[poly_base + 1] - pts_out[poly_base]
		elif j == STREAM_CACHE_INTERVALS:
			dpt = pts_out[poly_base + STREAM_CACHE_INTERVALS] - pts_out[poly_base + STREAM_CACHE_INTERVALS - 1]
		else:
			dpt = pts_out[poly_base + j + 1] - pts_out[poly_base + j - 1]
		var tan_v: Vector2 = dpt.normalized() if dpt.length_squared() > 1e-6 else fallback_tan
		nrms_out[poly_base + j] = Vector2(-tan_v.y, tan_v.x)


func _rebuild_stream_slot_cache(anchor_idx: int, k: int, slot: int, cycle_idx: int) -> void:
	_stream_cache_rebuilds += 1
	_sc_cycle_idx[slot] = cycle_idx
	var tier: int = _ea_tier[anchor_idx]
	var seed_val: int = _ea_seed[anchor_idx]
	var base_ang: float = _ea_base_ang[anchor_idx]
	var anchor_tile: Vector2 = _ea_tile[anchor_idx]
	var drift_norm: Vector2 = _ea_drift_norm[anchor_idx]
	var fast_mult: float = _ea_fast_mult[anchor_idx]
	var strand_class: int = _sc_class[slot]

	var wisp_seed: int = (seed_val ^ ((cycle_idx * 1664525 + k * 1013904223) & 0x7fffffff)) & 0x7fffffff
	var u_ang: float = _hash_unit(wisp_seed, 11)
	var u_rad: float = _hash_unit(wisp_seed, 13)
	var u_hd: float = _hash_unit(wisp_seed, 17)
	var u_len: float = _hash_unit(wisp_seed, 19)
	var u_wid: float = _hash_unit(wisp_seed, 23)
	var u_crv: float = _hash_unit(wisp_seed, 29)
	var u_shape: float = _hash_unit(wisp_seed, 31)
	var u_span: float = _hash_unit(wisp_seed, 37)
	var u_sw: float = _hash_unit(wisp_seed, 41)
	var u_uv: float = _hash_unit(wisp_seed, 43)
	var u_spd: float = _hash_unit(wisp_seed, 47)
	var u_pinch: float = _hash_unit(wisp_seed, 53)
	var u_harm: float = _hash_unit(wisp_seed, 59)

	var start_ang: float = base_ang + float(k) * GOLDEN_ANGLE + (u_ang - 0.5) * 0.95 + float(cycle_idx % 17) * 0.67
	var r_t: float = pow(u_rad, 0.50)
	var r_start: float = lerpf(1.5, 13.5, r_t) if tier >= 4 else lerpf(1.2, 9.0, r_t)
	var p0_tile: Vector2 = anchor_tile + Vector2(cos(start_ang), sin(start_ang)) * r_start
	if has_qi_field():
		if sample_qi_density(p0_tile) <= 0.04:
			p0_tile = anchor_tile.lerp(p0_tile, 0.48)
			if sample_qi_density(p0_tile) <= 0.04:
				_sc_valid[slot] = 0
				return

	var span: float
	var harm_start: float
	var harm_end: float
	var lum_start: float
	var lum_end: float
	var wid_tiles: float
	var alpha_mult: float
	if strand_class == 0:
		span = lerpf(0.46, 0.64, u_span)
		harm_start = lerpf(0.05, 0.22, u_harm)
		harm_end = lerpf(0.50, 0.78, u_harm)
		lum_start = 0.28 if tier >= 4 else 0.22
		lum_end = 0.90 if tier >= 4 else 0.78
		wid_tiles = lerpf(0.76, 1.32, u_wid) if tier >= 4 else lerpf(0.56, 0.96, u_wid)
		alpha_mult = lerpf(0.96, 1.08, u_wid)
	elif strand_class == 1:
		span = lerpf(0.45, 0.62, u_span)
		var harm_mid: bool = ((wisp_seed >> 3) & 1) == 1
		harm_start = lerpf(0.32, 0.54, u_harm) if harm_mid else lerpf(0.06, 0.24, u_harm)
		harm_end = lerpf(0.76, 0.96, u_harm) if harm_mid else lerpf(0.54, 0.82, u_harm)
		lum_start = 0.34 if tier >= 4 else 0.26
		lum_end = 0.94 if tier >= 4 else 0.82
		wid_tiles = lerpf(0.38, 0.64, u_wid) if tier >= 4 else lerpf(0.28, 0.48, u_wid)
		alpha_mult = lerpf(0.94, 1.06, u_wid)
	else:
		span = lerpf(0.48, 0.66, u_span)
		var harm_lean: bool = ((wisp_seed >> 3) & 1) == 1
		harm_start = lerpf(0.48, 0.70, u_harm) if harm_lean else lerpf(0.10, 0.28, u_harm)
		harm_end = lerpf(0.88, 1.00, u_harm) if harm_lean else lerpf(0.58, 0.86, u_harm)
		lum_start = 0.42 if tier >= 4 else 0.34
		lum_end = 0.98 if tier >= 4 else 0.88
		wid_tiles = lerpf(0.18, 0.30, u_wid) if tier >= 4 else lerpf(0.14, 0.24, u_wid)
		alpha_mult = lerpf(0.98, 1.10, u_wid)

	var bend_sign: float = 1.0 if ((wisp_seed + k) & 1) == 0 else -1.0
	var want_len: float = lerpf(4.8, 8.8, u_len) if tier >= 4 else lerpf(3.2, 6.0, u_len)
	var ctrl_pts: Array[Vector2] = trace_uphill_qi_path(
		p0_tile, anchor_tile, drift_norm, want_len, bend_sign, u_hd, u_crv, u_shape, u_sw
	)
	var p0_tr: Vector2 = ctrl_pts[0]
	var p1_tr: Vector2 = ctrl_pts[1]
	var p2_tr: Vector2 = ctrl_pts[2]
	var p3_tr: Vector2 = ctrl_pts[3]
	var path_len: float = maxf(2.0, p0_tr.distance_to(p3_tr) * 0.55 + want_len * 0.45)

	var sinu_amp_tiles: float = clampf(path_len * lerpf(0.035, 0.085, u_sw), 0.14, 0.72) * bend_sign
	var sinu_freq: float = lerpf(1.15, 2.35, u_crv)
	var sinu_ph: float = u_uv * TAU
	var pinch_freq: float = lerpf(1.3, 2.6, u_pinch)
	var pinch_ph: float = u_sw * TAU

	_sc_valid[slot] = 1
	_sc_span[slot] = span
	_sc_path_len[slot] = path_len
	_sc_wid_tiles[slot] = wid_tiles
	_sc_alpha_mult[slot] = alpha_mult
	_sc_u_seed[slot] = u_uv * 13.0 + float(k) * 0.41
	_sc_flow_spd[slot] = lerpf(0.05, 0.15, u_spd) / fast_mult
	_sc_harm_start[slot] = harm_start
	_sc_harm_end[slot] = harm_end
	_sc_lum_start[slot] = lum_start
	_sc_lum_end[slot] = lum_end

	_bake_stationary_polyline(
		p0_tr, p1_tr, p2_tr, p3_tr,
		sinu_amp_tiles, sinu_freq, sinu_ph,
		pinch_freq, pinch_ph, strand_class,
		_sc_pts, _sc_nrms, _sc_pinch, _sc_alpha_s, slot * STREAM_CACHE_SAMPLES
	)

	var comp_idx: int = _sc_comp_idx[slot]
	if comp_idx >= 0:
		var peel_dir: Vector2 = (p3_tr - p0_tr).normalized() if p0_tr.distance_squared_to(p3_tr) > 0.001 else drift_norm
		var peel_perp := Vector2(-peel_dir.y, peel_dir.x) * (-bend_sign)
		var peel_tiles: float = lerpf(0.32, 0.78, u_crv)
		var c_p0: Vector2 = p0_tr + peel_perp * (peel_tiles * 0.28)
		var c_p1: Vector2 = p1_tr + peel_perp * (peel_tiles * 0.95)
		var c_p2: Vector2 = p2_tr - peel_perp * (peel_tiles * 0.65)
		var c_p3: Vector2 = p3_tr + peel_perp * (peel_tiles * 0.88)
		_cc_life_off[comp_idx] = lerpf(0.05, 0.13, u_spd) * (1.0 if ((wisp_seed >> 2) & 1) == 0 else -1.0)
		_cc_span[comp_idx] = clampf(span * lerpf(0.86, 1.14, u_pinch), 0.30, 0.58)
		_cc_width_mult[comp_idx] = lerpf(0.26, 0.38, u_pinch)
		_cc_harm_start[comp_idx] = lerpf(0.54, 0.70, u_harm)
		_cc_harm_end[comp_idx] = lerpf(0.86, 0.99, u_harm)
		_cc_lum_start[comp_idx] = minf(1.0, lum_start + 0.16)
		_cc_lum_end[comp_idx] = minf(1.0, lum_end + 0.10)
		_bake_stationary_polyline(
			c_p0, c_p1, c_p2, c_p3,
			-sinu_amp_tiles * 0.85, sinu_freq * 1.25, sinu_ph + 1.9,
			pinch_freq * 1.18, pinch_ph + 2.4, 2,
			_cc_pts, _cc_nrms, _cc_pinch, _cc_alpha_s, comp_idx * STREAM_CACHE_SAMPLES
		)


func _rebuild_mote_slot_cache(anchor_idx: int, slot: int, cyc: int, is_rm: bool) -> void:
	_mote_cache_rebuilds += 1
	var anchor_tile: Vector2 = _ea_tile[anchor_idx]
	var scat_ang: float = _mc_scat_ang[slot]
	var scat_r: float = _mc_scat_r[slot]
	if is_rm:
		_mc_cycle_idx[slot] = CACHE_RM_CYCLE
		var home_tile: Vector2 = anchor_tile + Vector2(cos(scat_ang), sin(scat_ang)) * scat_r
		if has_qi_field() and sample_qi_density(home_tile) <= 0.04:
			home_tile = anchor_tile.lerp(home_tile, 0.48)
		_mc_p0[slot] = home_tile
		_mc_valid[slot] = 1
		return

	_mc_cycle_idx[slot] = cyc
	var cyc_ang: float = scat_ang + float(cyc % 13) * 0.71
	var cyc_home: Vector2 = anchor_tile + Vector2(cos(cyc_ang), sin(cyc_ang)) * scat_r
	if has_qi_field() and sample_qi_density(cyc_home) <= 0.04:
		cyc_home = anchor_tile.lerp(cyc_home, 0.48)
		if sample_qi_density(cyc_home) <= 0.04:
			_mc_valid[slot] = 0
			return

	var drift_norm: Vector2 = _ea_drift_norm[anchor_idx]
	var u_vx: float = _mc_u_vx[slot]
	var u_vy: float = _mc_u_vy[slot]
	var u_sz: float = _mc_u_sz[slot]
	var u_sw: float = _mc_u_sw[slot]
	var curl_sign: float = 1.0 if u_sw >= 0.5 else -1.0

	var g0: Vector2 = sample_qi_gradient(cyc_home, 1.8)
	var g_mag: float = g0.length()
	var slope_w: float = smoothstep(QI_GRAD_MIN_SLOPE, QI_GRAD_FULL_SLOPE, g_mag)
	var from_a: Vector2 = cyc_home - anchor_tile
	var dist_a: float = from_a.length()
	var rad_out: Vector2 = (from_a / dist_a) if dist_a > 0.08 else drift_norm
	var swirl_tang := Vector2(-rad_out.y, rad_out.x) * curl_sign
	var summit_dir: Vector2 = (swirl_tang * 0.78 - rad_out * 0.25 + drift_norm * 0.22).normalized()
	var dir0: Vector2 = (
		summit_dir.lerp((g0 / g_mag).rotated((u_vx - 0.5) * 0.46), slope_w).normalized()
		if g_mag > 1e-5
		else summit_dir
	)
	var travel_tiles: float = lerpf(2.2, 4.5, u_sz)
	var mid_tile: Vector2 = cyc_home + dir0 * (travel_tiles * 0.5)
	var gm: Vector2 = sample_qi_gradient(mid_tile, 1.8)
	var gm_mag: float = gm.length()
	var dir1: Vector2 = dir0
	if gm_mag > QI_GRAD_MIN_SLOPE:
		dir1 = dir0.lerp((gm / gm_mag).rotated((u_vy - 0.5) * 0.40), 0.55).normalized()
	var end_tile: Vector2 = mid_tile + dir1 * (travel_tiles * 0.5)
	if sample_qi_density(end_tile) < sample_qi_density(mid_tile) - 0.002:
		end_tile = mid_tile + summit_dir * (travel_tiles * 0.42)

	var fwd: Vector2 = (end_tile - cyc_home).normalized() if cyc_home.distance_squared_to(end_tile) > 0.001 else dir0
	_mc_p0[slot] = cyc_home
	_mc_p1[slot] = mid_tile
	_mc_p2[slot] = end_tile
	_mc_perp[slot] = Vector2(-fwd.y, fwd.x)
	_mc_valid[slot] = 1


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


## Reads pre-projected effective place density from GameQuery place DTOs directly (ADR-0006 UI DTO boundary; never
## re-multiplies by `qi_mult_divine`).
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
	elif _weave_layer != null and _is_essence_visible():
		_weave_layer.set_wave_time(_time)
	queue_redraw()
	_sync_essence_visibility(true)


func _process(delta: float) -> void:
	_time += delta
	if _terrain != null:
		_terrain.set_alive_time(_time)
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
	var has_active_traveler_anim: bool = false
	if not _traveler_trails.is_empty() and not _traveler_reduced_motion:
		if _traveler_hover_idx >= 0 or _traveler_focus_idx >= 0:
			has_active_traveler_anim = true
		else:
			for raw_tr in _traveler_trails:
				if raw_tr is Dictionary and bool((raw_tr as Dictionary).get("watched", false)):
					has_active_traveler_anim = true
					break
	var has_strategic_anim: bool = (
		not _strategic_links.is_empty()
		or not _strategic_markers.is_empty()
		or not _world_happenings.is_empty()
		or not _season_callouts.is_empty()
	)
	if (
		not _sources.is_empty()
		or not _cloud_wisps.is_empty()
		or not _world_markers.is_empty()
		or had_ripples
		or has_active_traveler_anim
		or has_strategic_anim
	):
		queue_redraw()
	var ess_vis: bool = _is_essence_visible()
	if ess_vis:
		_essence_was_visible = true
		if _weave_layer != null:
			_weave_layer.set_wave_time(_time)
		_queue_essence_redraw_once()
	elif _essence_was_visible:
		_essence_was_visible = false
		_queue_essence_redraw_force()


func _draw() -> void:
	var enabled: bool = bool(_cfg.get("enabled", false))
	var running: bool = is_running()
	var eff_rm: bool = _reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1
	var anim_t: float = 0.0 if (eff_rm or not running) else _time
	var has_view: bool = _px_per_tile > 0.0 and size.x > 0.0 and size.y > 0.0
	if running and has_view and not _cloud_wisps.is_empty():
		_draw_continent_clouds()
	if enabled and has_view and not _world_markers.is_empty():
		_draw_world_state_rings(running)
	if not _strategic_links.is_empty():
		var link_hov: int = _strategic_hover_idx if _strategic_hover_kind == "lens_link" else -1
		var mark_hov_for_links: int = _strategic_hover_idx if _strategic_hover_kind == "lens_marker" else -1
		draw_strategic_links_on(
			self,
			_strategic_links,
			anim_t,
			eff_rm,
			_strategic_colourblind,
			_near_weight,
			link_hov,
			_strategic_markers,
			mark_hov_for_links,
			_strategic_active_sect_id,
			_safe_rect_local
		)
	if running and not _sources.is_empty():
		_draw_chimney_smoke()
	if running and _active_ripple_count > 0:
		_draw_ripples()
	if not _traveler_trails.is_empty() or not _traveler_clusters.is_empty():
		var trav_rm: bool = eff_rm or _traveler_reduced_motion
		var dash_phase: float = (
			0.0
			if (trav_rm or not running)
			else fposmod(_time * 12.0, TRAVELER_DASH_ON_PX + TRAVELER_DASH_OFF_PX)
		)
		draw_traveler_overlay_on(
			self,
			_traveler_trails,
			_traveler_clusters,
			dash_phase,
			_traveler_colourblind,
			_traveler_hover_idx,
			_traveler_focus_idx,
			_near_weight,
			0.0 if (trav_rm or not running) else _time,
			trav_rm,
			_safe_rect_local
		)
	if not _strategic_markers.is_empty():
		var mark_hov: int = _strategic_hover_idx if _strategic_hover_kind == "lens_marker" else -1
		draw_medallion_markers_on(self, _strategic_markers, anim_t, eff_rm, _near_weight, mark_hov, _safe_rect_local)
	if not _world_happenings.is_empty():
		var hap_hov: int = _strategic_hover_idx if _strategic_hover_kind == "happening" else -1
		draw_medallion_markers_on(self, _world_happenings, anim_t, eff_rm, _near_weight, hap_hov, _safe_rect_local)
	if not _season_callouts.is_empty():
		var call_hov: int = _strategic_hover_idx if _strategic_hover_kind == "callout" else -1
		draw_season_callouts_on(self, _season_callouts, anim_t, eff_rm, call_hov)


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
		elif kind == "grand_auction":
			# Evergreen Grand Auction: imperial gilt-amber double lantern pulse.
			var gilt := Color(0.95, 0.76, 0.24)
			var warm := Color(1.0, 0.92, 0.62)
			var rim := Color(0.28, 0.18, 0.05)
			if not running:
				draw_arc(at, base_r * 0.94, 0.0, TAU, 32, Color(rim, 0.56), 3.0, true)
				draw_arc(at, base_r * 0.94, 0.0, TAU, 32, Color(gilt, 0.86), 1.8, true)
				draw_arc(at, base_r * 0.62, 0.0, TAU, 24, Color(warm, 0.65), 1.2, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 2.4 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.1)
					var r: float = base_r * lerpf(0.50, 1.50, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.28) * 0.78
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.55), 3.0, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(gilt, a), 1.9, true)
				var coin_r: float = base_r * 0.34
				draw_arc(at, coin_r, 0.0, TAU, 20, Color(warm, 0.74), 1.4, true)
		elif kind == "beast_tide":
			# Evergreen Beast Tide: fiery vermilion-crimson danger pulse with cardinal spikes.
			var verm := Color(0.88, 0.22, 0.14)
			var ember := Color(0.98, 0.52, 0.24)
			var rim := Color(0.26, 0.06, 0.04)
			if not running:
				draw_arc(at, base_r * 1.02, 0.0, TAU, 32, Color(rim, 0.60), 3.4, true)
				draw_arc(at, base_r * 1.02, 0.0, TAU, 32, Color(verm, 0.84), 2.0, true)
				draw_arc(at, base_r * 0.72, 0.0, TAU, 24, Color(ember, 0.56), 1.2, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 1.8 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.5)
					var r: float = base_r * lerpf(0.46, 1.62, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.25) * 0.78
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.62), 3.4, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(verm, a), 2.0, true)
				for ti in 6:
					var ang: float = _time * 0.65 + ph * TAU + float(ti) * (TAU / 6.0)
					var dir := Vector2(cos(ang), sin(ang))
					draw_line(at + dir * (base_r * 0.56), at + dir * (base_r * 0.88), Color(ember, 0.58), 1.5, true)
		elif kind == "secret_realm":
			# Evergreen Secret Realm Opening: mystical jade-cyan portal pulse.
			var jade := Color(0.20, 0.80, 0.74)
			var mist := Color(0.62, 0.96, 0.90)
			var rim := Color(0.06, 0.22, 0.22)
			if not running:
				draw_arc(at, base_r * 0.98, 0.0, TAU, 32, Color(rim, 0.56), 3.2, true)
				draw_arc(at, base_r * 0.98, 0.0, TAU, 32, Color(jade, 0.84), 1.8, true)
				draw_arc(at, base_r * 0.68, 0.0, TAU, 28, Color(mist, 0.58), 1.2, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 2.6 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.0)
					var r: float = base_r * lerpf(0.50, 1.54, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.30) * 0.76
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.56), 3.2, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(jade, a), 1.8, true)
						draw_arc(at, r * 0.86, 0.0, TAU, 28, Color(mist, a * 0.55), 1.0, true)
		elif kind == "sect_tournament":
			# Evergreen Sect Tournament: cinnabar-gold martial arena banner pulse.
			var amber := Color(0.94, 0.58, 0.18)
			var crest := Color(0.98, 0.84, 0.44)
			var rim := Color(0.28, 0.14, 0.04)
			if not running:
				draw_arc(at, base_r * 0.96, 0.0, TAU, 32, Color(rim, 0.56), 3.0, true)
				draw_arc(at, base_r * 0.96, 0.0, TAU, 32, Color(amber, 0.84), 1.8, true)
				draw_arc(at, base_r * 0.68, 0.0, TAU, 24, Color(crest, 0.62), 1.3, true)
			else:
				for w in 2:
					var f: float = fposmod(_time / 2.2 + ph + float(w) * 0.5, 1.0)
					var e: float = 1.0 - pow(1.0 - f, 2.3)
					var r: float = base_r * lerpf(0.48, 1.50, e) * inten
					var a: float = sin(f * PI) * (1.0 - f * 0.28) * 0.76
					if a > 0.02:
						draw_arc(at, r, 0.0, TAU, 32, Color(rim, a * 0.56), 3.0, true)
						draw_arc(at, r, 0.0, TAU, 32, Color(amber, a), 1.9, true)
				var beat_t: float = 0.50 + 0.50 * sin(_time * 3.4 + ph * TAU)
				draw_arc(at, base_r * 0.44, 0.0, TAU, 24, Color(crest, 0.42 + 0.30 * beat_t), 1.5, true)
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


## Shared static renderer for the Traveler Overlay (`design/ux/observer-and-chronicle.md` §7.2):
## - Idle trails (not hovered, not focused, not watched): 0 lines at continental zoom (`near_weight < 0.45`),
##   and only a whisper-faint `1.1 px` smooth curved quadratic Bezier gold-sepia thread (`alpha <= 0.14`) when zoomed in.
## - Hovered / Focused / Watched trails: sleek smooth curved quadratic Bezier arc (`2.2 px` luminous core + soft
##   `4.5 px` warm glow at `alpha = 0.28`, category-tinted: imperial gold for watched, cinnabar-gold for arc lead,
##   emerald-jade for elite) with an animated traveling golden-jade spirit bead along the curve (respecting `reduced_motion`).
## - Carved traveler / cluster discs (`#1E2227`, `1.5 px` `#2B2118` contour, inset `#C9A25A` ring), gently enlarged
##   when watched/hovered/focused with crisp imperial gold ring & realm-tinted jewel accent.
static func draw_traveler_overlay_on(
	canvas: Control,
	trails: Array,
	clusters: Array,
	dash_phase: float = 0.0,
	colourblind: bool = false,
	hover_idx: int = -1,
	focus_idx: int = -1,
	near_weight: float = 0.0,
	anim_time: float = 0.0,
	reduced_motion: bool = false,
	safe_rect: Rect2 = Rect2()
) -> void:
	if canvas == null:
		return
	var hovered_pids: Dictionary = {}
	if hover_idx >= 0 and hover_idx < clusters.size():
		var hcl: Variant = clusters[hover_idx]
		if hcl is Dictionary:
			for hpid in Array((hcl as Dictionary).get("pids", [])):
				hovered_pids[str(hpid)] = true
	if focus_idx >= 0 and focus_idx < clusters.size():
		var fcl: Variant = clusters[focus_idx]
		if fcl is Dictionary:
			for fpid in Array((fcl as Dictionary).get("pids", [])):
				hovered_pids[str(fpid)] = true

	# Pass 1: Smooth curved Bezier travel threads (`agency_visible == true` ONLY).
	# Draw idle zoomed-in whisper threads first, then active (watched/hovered/focused) luminous arcs on top.
	var active_trails: Array = []
	for raw_tr in trails:
		if not (raw_tr is Dictionary):
			continue
		var tr: Dictionary = raw_tr as Dictionary
		if not bool(tr.get("agency_visible", false)):
			continue
		var pts_v: Variant = tr.get("pts", null)
		if not (pts_v is PackedVector2Array):
			continue
		var raw_pts: PackedVector2Array = pts_v as PackedVector2Array
		if raw_pts.size() < 2:
			continue
		var pid: String = str(tr.get("pid", ""))
		var is_hi: bool = hovered_pids.has(pid)
		var is_watched: bool = bool(tr.get("watched", false))
		if is_hi or is_watched:
			active_trails.append([tr, raw_pts, is_hi])
		elif near_weight >= TRAVELER_IDLE_MIN_NEAR_WEIGHT:
			_draw_traveler_trail(
				canvas, raw_pts, dash_phase, false, tr, colourblind, near_weight, anim_time, reduced_motion, safe_rect
			)
	for entry in active_trails:
		_draw_traveler_trail(
			canvas,
			entry[1] as PackedVector2Array,
			dash_phase,
			bool(entry[2]),
			entry[0] as Dictionary,
			colourblind,
			near_weight,
			anim_time,
			reduced_motion,
			safe_rect
		)

	# Pass 2: Carved traveler / cluster discs & painted UiSymbols category pips.
	var font: Font = canvas.get_theme_default_font()
	for ci in clusters.size():
		var raw_cl: Variant = clusters[ci]
		if not (raw_cl is Dictionary):
			continue
		var cl: Dictionary = raw_cl as Dictionary
		var pos: Vector2 = cl.get("pos", Vector2.ZERO) as Vector2
		var count: int = maxi(1, int(cl.get("count", 1)))
		var is_cluster: bool = count > 1
		var is_hov: bool = ci == hover_idx
		var is_foc: bool = ci == focus_idx
		var is_watched: bool = bool(cl.get("has_watched", false))
		var base_r: float = TRAVELER_DISC_RADIUS_CLUSTER if is_cluster else TRAVELER_DISC_RADIUS_SINGLE
		var r: float = base_r + (3.0 if (is_hov or is_foc) else (2.0 if is_watched else 0.0))
		var icon_key: String = str(cl.get("icon_key", "badge_cat_travel"))
		var realm_idx: int = int(cl.get("max_realm_index", -1))

		# Ground drop shadow for legibility on both parchment and painted relief.
		canvas.draw_circle(pos + Vector2(0.0, 1.8), r + 1.8, Color(0.11, 0.07, 0.04, 0.42), true, -1.0, true)

		# Subtle luminous imperial-gold aura halo when watched, hovered, or focused.
		if is_hov or is_foc or is_watched:
			var halo_a: float = 0.34 if (is_hov or is_foc) else 0.22
			canvas.draw_arc(pos, r + 3.4, 0.0, TAU, 36, Color(TRAVELER_DISC_IMPERIAL_GOLD, halo_a), 2.8, true)

		# Art Bible §7.12 double focus ring (bone outside, iron-gall ink inside) when keyboard/gamepad focused.
		if is_foc:
			canvas.draw_arc(pos, r + 5.0, 0.0, TAU, 36, TRAVELER_DISC_BONE, 2.4, true)
			canvas.draw_arc(pos, r + 2.8, 0.0, TAU, 36, TRAVELER_DISC_OUTER_INK, 2.0, true)

		# 1.5 px iron-gall ink outer contour wrapping dark carved #1E2227 disc (NEVER brass directly on parchment).
		canvas.draw_circle(pos, r + TRAVELER_DISC_OUTER_CONTOUR_PX, TRAVELER_DISC_OUTER_INK, true, -1.0, true)
		canvas.draw_circle(pos, r, TRAVELER_DISC_FILL, true, -1.0, true)

		# Subtle realm-tinted jewel core glow behind the category crest when watched, hovered, or realm >= Trúc Cơ.
		if realm_idx >= 0 and (is_hov or is_foc or is_watched or realm_idx >= 1):
			var jcol: Color = TRAVELER_REALM_JEWEL_COLORS[clampi(realm_idx, 0, TRAVELER_REALM_JEWEL_COLORS.size() - 1)]
			var ja: float = 0.42 if (is_hov or is_foc or is_watched) else 0.24
			canvas.draw_circle(pos, r - 3.0, Color(jcol.r, jcol.g, jcol.b, ja), true, -1.0, true)

		# Crisp gold / antique brass ring strictly inset inside #1E2227 disc.
		var ring_col: Color = (
			TRAVELER_DISC_BONE
			if (is_hov or is_foc)
			else (TRAVELER_DISC_IMPERIAL_GOLD if is_watched else TRAVELER_DISC_INNER_BRASS)
		)
		var ring_w: float = 2.0 if (is_hov or is_foc or is_watched) else 1.4
		canvas.draw_arc(pos, r - 2.1, 0.0, TAU, 32, ring_col, ring_w, true)

		# Painted 128x128 RGBA category pip from UiSymbols (zero raw Unicode dingbats/emojis).
		var tex: Texture2D = UiSymbols.tex(icon_key, colourblind, false)
		if tex != null:
			var icon_side: float = (r - 2.8) * 1.62
			var icon_rect := Rect2(pos - Vector2(icon_side * 0.5, icon_side * 0.5), Vector2(icon_side, icon_side))
			canvas.draw_texture_rect(tex, icon_rect, false, Color.WHITE)
		else:
			var dr: float = 4.4
			var dpts := PackedVector2Array([
				pos + Vector2(0.0, -dr),
				pos + Vector2(dr, 0.0),
				pos + Vector2(0.0, dr),
				pos + Vector2(-dr, 0.0),
			])
			canvas.draw_colored_polygon(dpts, TRAVELER_DISC_BONE)

		# Tabular cluster count badge ("×N") when multiple travelers share this cluster disc.
		if is_cluster and font != null:
			var badge_txt: String = "×%d" % count
			var fs: int = 11
			var tsz: Vector2 = font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var bw: float = maxf(20.0, tsz.x + 8.0)
			var bh: float = 16.0
			var bc: Vector2 = pos + Vector2(r * 0.78, -r * 0.74)
			var brect := Rect2(bc - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
			canvas.draw_rect(brect.grow(1.5), TRAVELER_DISC_OUTER_INK, true)
			canvas.draw_rect(brect, TRAVELER_DISC_FILL, true)
			canvas.draw_rect(brect.grow(-1.0), TRAVELER_DISC_INNER_BRASS, false, 1.0)
			var tx: float = brect.position.x + (bw - tsz.x) * 0.5
			var ty: float = brect.position.y + (bh + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
			canvas.draw_string(font, Vector2(tx, ty), badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TRAVELER_DISC_BONE)


## Computes the quadratic Bezier control point arching gracefully between [param p_a] and [param p_b].
static func bezier_control_point(
	p_a: Vector2, p_b: Vector2, arch_ratio: float = 0.16, arch_sign: float = 0.0
) -> Vector2:
	var chord: Vector2 = p_b - p_a
	var chord_len: float = chord.length()
	if chord_len < 1e-3:
		return (p_a + p_b) * 0.5
	var perp := Vector2(-chord.y, chord.x) / chord_len
	if arch_sign > 0.0:
		pass
	elif arch_sign < 0.0:
		perp = -perp
	elif perp.y > 0.0:
		# Default gentle upward arch across the continent scroll so links read cleanly like cartographic arcs.
		perp = -perp
	var arch_px: float = clampf(chord_len * arch_ratio, 10.0, 64.0)
	return (p_a + p_b) * 0.5 + perp * arch_px


## Evaluates a quadratic Bezier curve at parameter [param t] in `0..1`.
static func eval_quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	return p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)


## Samples an arched quadratic Bezier curve from [param p_a] to [param p_b] into [param steps]+1 points.
static func sample_arched_bezier(
	p_a: Vector2, p_b: Vector2, arch_ratio: float = 0.16, arch_sign: float = 0.0, steps: int = 20
) -> PackedVector2Array:
	var ctrl: Vector2 = bezier_control_point(p_a, p_b, arch_ratio, arch_sign)
	var n: int = maxi(4, steps)
	var out := PackedVector2Array()
	out.resize(n + 1)
	for i in range(n + 1):
		out[i] = eval_quad_bezier(p_a, ctrl, p_b, float(i) / float(n))
	return out


static func _arc_clamp_bounds(canvas: Control, safe_rect: Rect2) -> Rect2:
	if safe_rect.size.x > 40.0 and safe_rect.size.y > 40.0:
		return Rect2(
			Vector2(safe_rect.position.x + 8.0, safe_rect.position.y + 8.0),
			Vector2(maxf(32.0, safe_rect.size.x - 16.0), maxf(32.0, safe_rect.size.y - 16.0))
		)
	if canvas != null and canvas.size.x > 40.0 and canvas.size.y > 120.0:
		return Rect2(Vector2(12.0, 56.0), Vector2(canvas.size.x - 24.0, maxf(48.0, canvas.size.y - 140.0)))
	return Rect2()


static func _clamp_bezier_control(p0: Vector2, ctrl: Vector2, p2: Vector2, bounds: Rect2) -> Vector2:
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return ctrl
	var out: Vector2 = ctrl
	var max_ctrl_y: float = bounds.end.y
	var min_ctrl_y: float = bounds.position.y
	# For quadratic Bezier, peak y at t=0.5 is 0.25*p0.y + 0.5*ctrl.y + 0.25*p2.y; keep both ctrl and midpoint inside bounds.
	var mid_y: float = 0.25 * p0.y + 0.5 * out.y + 0.25 * p2.y
	if mid_y > max_ctrl_y:
		out.y -= (mid_y - max_ctrl_y) * 2.0
	if out.y > max_ctrl_y:
		out.y = max_ctrl_y
	if out.y < min_ctrl_y:
		out.y = min_ctrl_y
	out.x = clampf(out.x, bounds.position.x, bounds.end.x)
	return out


static func _traveler_bezier_params(raw_pts: PackedVector2Array, bounds: Rect2 = Rect2()) -> Array:
	var p0: Vector2 = raw_pts[0]
	var p2: Vector2 = raw_pts[raw_pts.size() - 1]
	var chord_len: float = p0.distance_to(p2)
	if chord_len < 6.0:
		return []
	# Trim endpoint slightly so the arc meets the destination cleanly without colliding with the destination disc.
	var dir_end: Vector2 = (p2 - p0) / chord_len
	var trim_end: float = minf(10.0, chord_len * 0.20)
	var p2_trimmed: Vector2 = p2 - dir_end * trim_end
	var ctrl: Vector2 = bezier_control_point(p0, p2_trimmed, 0.15, 0.0)
	if raw_pts.size() >= 3:
		# Gently pull control point toward the middle waypoint so multi-leg paths respect geography while staying smooth.
		var mid_wp: Vector2 = raw_pts[raw_pts.size() / 2]
		ctrl = ctrl.lerp(mid_wp, 0.45)
	if bounds.size.x > 0.0 and bounds.size.y > 0.0:
		p0.y = minf(p0.y, bounds.end.y)
		p2_trimmed.y = minf(p2_trimmed.y, bounds.end.y)
		ctrl = _clamp_bezier_control(p0, ctrl, p2_trimmed, bounds)
	return [p0, ctrl, p2_trimmed]


## Draws a single sleek quadratic Bezier traveler arc:
## - Idle (`not highlighted` and `not watched`): whisper-faint `1.1 px` gold-sepia thread (`alpha <= 0.14`) at near zoom only.
## - Active (`highlighted` or `watched`): `4.5 px` warm glow (`alpha = 0.28`) + `2.2 px` category-tinted luminous core
##   + animated traveling golden-jade spirit bead along the curve (respecting `reduced_motion`).
static func _draw_traveler_trail(
	canvas: Control,
	raw_pts: PackedVector2Array,
	_dash_phase: float,
	highlighted: bool,
	trail_meta: Dictionary = {},
	colourblind: bool = false,
	near_weight: float = 1.0,
	anim_time: float = 0.0,
	reduced_motion: bool = false,
	safe_rect: Rect2 = Rect2()
) -> void:
	var is_watched: bool = bool(trail_meta.get("watched", false))
	var is_active: bool = highlighted or is_watched
	if not is_active and near_weight < TRAVELER_IDLE_MIN_NEAR_WEIGHT:
		return
	var clamp_r: Rect2 = _arc_clamp_bounds(canvas, safe_rect)
	var bparams: Array = _traveler_bezier_params(raw_pts, clamp_r)
	if bparams.size() != 3:
		return
	var p0: Vector2 = bparams[0] as Vector2
	var ctrl: Vector2 = bparams[1] as Vector2
	var p2: Vector2 = bparams[2] as Vector2

	var steps: int = 18 if is_active else 12
	var curve_pts := PackedVector2Array()
	curve_pts.resize(steps + 1)
	var has_clamp: bool = clamp_r.size.x > 0.0 and clamp_r.size.y > 0.0
	for i in range(steps + 1):
		var pt: Vector2 = eval_quad_bezier(p0, ctrl, p2, float(i) / float(steps))
		if has_clamp:
			pt.y = clampf(pt.y, clamp_r.position.y, clamp_r.end.y)
		curve_pts[i] = pt

	if not is_active:
		var fade: float = smoothstep(TRAVELER_IDLE_MIN_NEAR_WEIGHT, 0.85, near_weight)
		var idle_col := Color(
			TRAVELER_IDLE_THREAD_COLOR.r,
			TRAVELER_IDLE_THREAD_COLOR.g,
			TRAVELER_IDLE_THREAD_COLOR.b,
			TRAVELER_IDLE_THREAD_COLOR.a * maxf(0.35, fade)
		)
		canvas.draw_polyline(curve_pts, idle_col, TRAVELER_IDLE_THREAD_WIDTH, true)
		return

	# Category tint: imperial gold for watched, cinnabar-gold for arc lead, emerald-jade for elite.
	var is_arc_lead: bool = bool(trail_meta.get("is_arc_lead", false))
	var is_elite: bool = bool(trail_meta.get("is_elite", false))
	var core_rgb: Color = Color("#F2C96B")  # imperial gold (watched / default)
	var glow_rgb: Color = Color("#D49B2A")
	if not is_watched:
		if is_arc_lead:
			core_rgb = Color("#F5A623") if colourblind else Color("#F27C4A")
			glow_rgb = Color("#CC6600") if colourblind else Color("#C83B28")
		elif is_elite:
			core_rgb = Color("#56B4E9") if colourblind else Color("#5CE0A8")
			glow_rgb = Color("#0072B2") if colourblind else Color("#1D9B6C")

	var glow_a: float = 0.36 if highlighted else 0.28
	var core_a: float = 0.94 if highlighted else 0.84
	canvas.draw_polyline(curve_pts, Color(glow_rgb.r, glow_rgb.g, glow_rgb.b, glow_a), TRAVELER_TRAIL_HALO_WIDTH, true)
	canvas.draw_polyline(curve_pts, Color(core_rgb.r, core_rgb.g, core_rgb.b, core_a), TRAVELER_TRAIL_CORE_WIDTH, true)

	# Delicate destination jewel ring (replaces the old harsh 10 px black arrowhead).
	canvas.draw_circle(p2, 4.2, Color(glow_rgb.r, glow_rgb.g, glow_rgb.b, 0.30), true, -1.0, true)
	canvas.draw_arc(p2, 3.4, 0.0, TAU, 18, Color(core_rgb.r, core_rgb.g, core_rgb.b, 0.90), 1.4, true)
	canvas.draw_circle(p2, 1.5, Color("#FFF6DC", 0.92), true, -1.0, true)

	# Gentle animated traveling golden-jade spirit bead along the curve (respects reduced_motion).
	var pid_seed: float = fposmod(float(absi(hash(str(trail_meta.get("pid", ""))))) * 0.00137, 1.0)
	var bead_t: float = 0.65 if reduced_motion else fposmod(anim_time * 0.34 + pid_seed, 1.0)
	var bead_pos: Vector2 = eval_quad_bezier(p0, ctrl, p2, bead_t)
	if has_clamp:
		bead_pos.y = clampf(bead_pos.y, clamp_r.position.y, clamp_r.end.y)
	var bead_col: Color = core_rgb.lerp(Color("#76F2C8"), 0.28)
	canvas.draw_circle(bead_pos, 5.6, Color(bead_col.r, bead_col.g, bead_col.b, 0.30), true, -1.0, true)
	canvas.draw_circle(bead_pos, 3.1, Color(bead_col.r, bead_col.g, bead_col.b, 0.94), true, -1.0, true)
	canvas.draw_circle(bead_pos, 1.5, Color("#FFFBE8", 0.98), true, -1.0, true)


## Generates explicit dash segment pairs (`[a0, b0, a1, b1, ...]`) along polyline [param pts] using
## [param dash_on] / [param dash_off] lengths in px and optional phase offset [param phase_px] (`0.0` static).
static func _traveler_dash_segments(
	pts: PackedVector2Array, dash_on: float, dash_off: float, phase_px: float = 0.0
) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2 or dash_on <= 0.0:
		return out
	var period: float = dash_on + maxf(0.0, dash_off)
	var ph: float = fposmod(phase_px, period) if period > 0.0 else 0.0
	var is_on: bool = ph < dash_on
	var left: float = (dash_on - ph) if is_on else (period - ph)
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		if seg <= 1e-4:
			continue
		var t: float = 0.0
		while seg - t > 1e-4:
			var step: float = minf(left, seg - t)
			if is_on and step > 0.25:
				out.append(a.lerp(b, t / seg))
				out.append(a.lerp(b, (t + step) / seg))
			t += step
			left -= step
			if left <= 1e-4:
				is_on = not is_on
				left = dash_on if is_on else maxf(0.1, dash_off)
	return out


static func _format_flow_lt(flow_lt: float) -> String:
	if flow_lt >= 10000.0:
		return "%.0fk LT" % (flow_lt / 1000.0)
	if flow_lt >= 1000.0:
		return "%.1fk LT" % (flow_lt / 1000.0)
	return "%d LT" % roundi(flow_lt)


static func _measure_brass_pill_rect(font: Font, center: Vector2, text: String) -> Rect2:
	var fs: int = 11
	var tsz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs) if font != null else Vector2(float(text.length()) * 6.5, 12.0)
	var pw: float = tsz.x + 12.0
	var ph: float = 18.0
	return Rect2(center - Vector2(pw * 0.5, ph * 0.5), Vector2(pw, ph))


static func _clean_count_badge_text(val: Variant) -> String:
	if val == null:
		return ""
	if val is int:
		return str(int(val)) if int(val) > 1 else ""
	if val is float:
		var iv: int = int(val)
		return str(iv) if iv > 1 else ""
	var s: String = str(val).strip_edges()
	if s == "" or s == "0" or s == "1":
		return ""
	if s.is_valid_int() and int(s) <= 1:
		return ""
	return s


static func _clean_badge_text(val: Variant) -> String:
	if val == null:
		return ""
	if val is int:
		return str(int(val)) if int(val) > 1 else ""
	if val is float:
		var iv: int = int(val)
		return str(iv) if iv > 1 else ""
	var s: String = str(val).strip_edges()
	if s == "" or s == "0":
		return ""
	return s


## Draws animated curved strategic links:
## - Trade flows (`kind == "trade"` or `flow_lt > 0`): arched quadratic Bezier curves scaled in thickness and opacity
##   by `flow_lt` with warm antique gold glow (caravans) or luminous cyan-jade glow (`is_array == true`), animated
##   streaming pearl beads in net trade direction, and hover/non-overlapping primary corridor pills (max 3 idle).
## - Severed routes (`severed == true`): dashed crimson warning arc + brass-rimmed crimson break badge at midpoint.
## - War frontlines (`kind == "war_front"`): pulsing blazing crimson-gold clash arc + large `medallion_battle_clash`
##   emblem (`36..44 px`) at the midpoint (muted on Sect Influence when unhovered).
## - Diplomatic arcs (`kind == "ally" | "rival" | "vassal"`): filtered to hovered/selected sect (or max 6-8 muted
##   war fronts + Great-Seat alliances when idle), with edge label pills revealed strictly on hover.
static func draw_strategic_links_on(
	canvas: Control,
	links: Array,
	anim_time: float,
	reduced_motion: bool,
	colourblind: bool,
	near_weight: float,
	hover_idx: int = -1,
	markers: Array = [],
	hover_marker_idx: int = -1,
	active_sect_id: String = "",
	safe_rect: Rect2 = Rect2()
) -> void:
	if canvas == null or links.is_empty():
		return
	var font: Font = canvas.get_theme_default_font()
	var view := Rect2(Vector2(-140.0, -80.0), canvas.size + Vector2(280.0, 160.0))
	var has_vp: bool = canvas.size.x > 0.0 and canvas.size.y > 0.0
	var clamp_r: Rect2 = _arc_clamp_bounds(canvas, safe_rect)
	var has_clamp: bool = clamp_r.size.x > 0.0 and clamp_r.size.y > 0.0

	# Pre-scan max trade flow for clean relative thickness/opacity scaling, and gather marker/hub collision rects.
	var max_trade_flow: float = 1.0
	for raw_f in links:
		if raw_f is Dictionary:
			var lf: Dictionary = raw_f as Dictionary
			var fl: float = float(lf.get("flow_lt", 0.0))
			if fl > max_trade_flow:
				max_trade_flow = fl
	var occupied_rects: Array[Rect2] = []
	var hov_hub_pos := Vector2(-10000.0, -10000.0)
	var hov_hub_pid: String = ""
	for mi in markers.size():
		var raw_mk: Variant = markers[mi]
		if not (raw_mk is Dictionary):
			continue
		var mk: Dictionary = raw_mk as Dictionary
		var mpos: Vector2 = mk.get("pos", Vector2(-10000.0, -10000.0)) as Vector2
		if mpos.x < -9000.0:
			continue
		if mi == hover_marker_idx:
			hov_hub_pos = mpos
			hov_hub_pid = str(mk.get("place_id", "")).strip_edges()
		var mr: float = clampf(float(mk.get("radius", mk.get("radius_px", 19.0))) * 1.15, 18.0, 26.0)
		occupied_rects.append(Rect2(mpos - Vector2(mr, mr), Vector2(mr * 2.0, mr * 2.0)).grow(4.0))
		var mbadge: String = _clean_badge_text(mk.get("badge", ""))
		if mbadge == "":
			mbadge = _clean_count_badge_text(mk.get("count_badge", ""))
		if mbadge != "" and font != null:
			var pcenter: Vector2 = mk.get("pill_pos", mpos + Vector2(0.0, mr + 10.5)) as Vector2
			occupied_rects.append(_measure_brass_pill_rect(font, pcenter, mbadge).grow(4.0))

	var idle_trade_pills_drawn: int = 0
	var deferred_pills: Array = []  # [{center, text, accent, highlighted}] drawn on top of curves

	for li in links.size():
		var raw_lk: Variant = links[li]
		if not (raw_lk is Dictionary):
			continue
		var lk: Dictionary = raw_lk as Dictionary
		var p_a: Vector2 = lk.get("p_a", Vector2.ZERO) as Vector2
		var p_b: Vector2 = lk.get("p_b", Vector2.ZERO) as Vector2
		var dist: float = p_a.distance_to(p_b)
		if dist < 6.0:
			continue
		if has_vp and not view.has_point(p_a) and not view.has_point(p_b):
			var mid_approx: Vector2 = (p_a + p_b) * 0.5
			if not view.has_point(mid_approx):
				continue

		var is_hov: bool = li == hover_idx
		var kind: String = str(lk.get("kind", "")).strip_edges().to_lower()
		var lens_tag: String = str(lk.get("lens", "")).strip_edges().to_lower()
		var is_sect_lens_link: bool = lens_tag == "sect_influence" or kind in ["ally", "rival", "vassal"]
		var from_id: String = str(lk.get("from_id", "")).strip_edges()
		var to_id: String = str(lk.get("to_id", "")).strip_edges()
		var is_sect_focused: bool = active_sect_id != "" and (from_id == active_sect_id or to_id == active_sect_id)

		# Sects & Influence: prevent 40+ arc spiderweb — only draw curves incident to hovered/selected sect,
		# or when idle only the pre-capped max 6-8 default_visible curves (active War Fronts + Great-Seat Alliances).
		if is_sect_lens_link:
			if active_sect_id != "":
				if not is_sect_focused and not is_hov:
					continue
			elif not is_hov and lk.has("default_visible") and not bool(lk.get("default_visible", false)):
				continue

		var flow_lt: float = maxf(0.0, float(lk.get("flow_lt", 0.0)))
		var is_severed: bool = bool(lk.get("severed", kind == "" and flow_lt <= 0.0))
		var arch_sign: float = float(lk.get("arch_sign", 0.0))
		var arch_ratio: float = 0.18 if kind == "war_front" else (0.14 if kind in ["ally", "rival", "vassal"] else 0.16)
		var ctrl: Vector2 = bezier_control_point(p_a, p_b, arch_ratio, arch_sign)
		if has_clamp:
			ctrl = _clamp_bezier_control(p_a, ctrl, p_b, clamp_r)
		var steps: int = clampi(int(dist / 14.0), 14, 32)
		var curve_pts := PackedVector2Array()
		curve_pts.resize(steps + 1)
		for si in range(steps + 1):
			var cp: Vector2 = eval_quad_bezier(p_a, ctrl, p_b, float(si) / float(steps))
			if has_clamp:
				cp.y = clampf(cp.y, clamp_r.position.y, clamp_r.end.y)
			curve_pts[si] = cp
		var mid_pt: Vector2 = curve_pts[steps / 2]

		if is_severed:
			var sev_col: Color = Color("#D55E00", 0.94) if colourblind else Color("#C93A2B", 0.94)
			if lk.has("color") and lk["color"] is Color:
				sev_col = lk["color"] as Color
			canvas.draw_polyline(curve_pts, Color(0.14, 0.05, 0.04, 0.42), 4.2, true)
			var dash_ph: float = 0.0 if reduced_motion else fposmod(anim_time * 14.0, 13.0)
			var dashes: PackedVector2Array = _traveler_dash_segments(curve_pts, 8.0, 5.0, dash_ph)
			if dashes.size() >= 2:
				canvas.draw_multiline(dashes, sev_col, 2.4 if is_hov else 2.0, true)
			# Brass-rimmed crimson break badge at curve midpoint.
			var br: float = 11.0 if is_hov else 9.5
			canvas.draw_circle(mid_pt + Vector2(0.0, 1.5), br + 1.5, Color(0.10, 0.05, 0.03, 0.45), true, -1.0, true)
			canvas.draw_circle(mid_pt, br + 1.6, Color("#2B1810", 0.96), true, -1.0, true)
			canvas.draw_circle(mid_pt, br, Color("#6E1714", 0.96), true, -1.0, true)
			canvas.draw_arc(mid_pt, br, 0.0, TAU, 24, Color("#E5BD68" if is_hov else "#C9A25A", 0.96), 1.8, true)
			var cr: float = 4.2
			canvas.draw_line(mid_pt + Vector2(-cr, -cr), mid_pt + Vector2(cr, cr), Color("#FFF0D4"), 2.0, true)
			canvas.draw_line(mid_pt + Vector2(-cr, cr), mid_pt + Vector2(cr, -cr), Color("#FFF0D4"), 2.0, true)
			if is_hov and font != null:
				var sev_lbl: String = str(lk.get("label", "")).strip_edges()
				if sev_lbl != "":
					deferred_pills.append({"center": mid_pt + Vector2(0.0, br + 11.0), "text": sev_lbl, "accent": sev_col, "highlighted": true})
		elif kind == "war_front":
			var pulse: float = 0.72 if reduced_motion else (0.5 + 0.5 * sin(anim_time * 3.8 + float(li) * 0.9))
			var crim: Color = Color("#D55E00") if colourblind else Color("#D63024")
			var gold: Color = Color("#F5B942")
			var core_c: Color = crim.lerp(gold, 0.25 + 0.25 * pulse)
			if lens_tag == "sect_influence":
				var muted_wf: bool = not is_hov and not is_sect_focused
				var wf_a: float = 0.56 if muted_wf else 0.94
				canvas.draw_polyline(curve_pts, Color(crim.r, crim.g, crim.b, 0.14 if muted_wf else 0.30), 4.6 if muted_wf else 6.4, true)
				canvas.draw_polyline(curve_pts, Color(core_c.r, core_c.g, core_c.b, wf_a), 2.0 if muted_wf else 2.8, true)
				if is_hov and font != null:
					var wf_lbl: String = str(lk.get("label", "")).strip_edges()
					if wf_lbl != "":
						deferred_pills.append({"center": mid_pt, "text": wf_lbl, "accent": crim, "highlighted": true})
			else:
				canvas.draw_polyline(curve_pts, Color(crim.r, crim.g, crim.b, 0.22 + 0.14 * pulse), 8.0 if is_hov else 6.8, true)
				canvas.draw_polyline(curve_pts, Color(0.16, 0.05, 0.04, 0.62), 4.6, true)
				canvas.draw_polyline(curve_pts, Color(core_c.r, core_c.g, core_c.b, 0.94), 3.0 if is_hov else 2.5, true)
				# Large circular carved-brass medallion_battle_clash (36..44 px) at midpoint.
				var med_d: float = clampf(lerpf(36.0, 44.0, near_weight) + (4.0 if is_hov else 0.0), 36.0, 48.0)
				var med_r: float = med_d * 0.5
				canvas.draw_circle(mid_pt + Vector2(0.0, 2.0), med_r + 2.0, Color(0.08, 0.03, 0.02, 0.45), true, -1.0, true)
				var ring_r: float = med_r + lerpf(2.0, 6.5, pulse)
				canvas.draw_arc(mid_pt, ring_r, 0.0, TAU, 32, Color(crim.r, crim.g, crim.b, 0.52 * (1.0 - 0.35 * pulse)), 2.2, true)
				if is_hov:
					canvas.draw_arc(mid_pt, med_r + 3.0, 0.0, TAU, 32, Color("#F6E9C8", 0.95), 2.2, true)
				var med_tex: Texture2D = UiSymbols.tex("medallion_battle_clash", colourblind, false)
				if med_tex != null:
					canvas.draw_texture_rect(
						med_tex, Rect2(mid_pt - Vector2(med_r, med_r), Vector2(med_d, med_d)), false, Color.WHITE
					)
				else:
					canvas.draw_circle(mid_pt, med_r, Color("#3A1512", 0.95), true, -1.0, true)
					canvas.draw_arc(mid_pt, med_r, 0.0, TAU, 28, Color("#C9A25A", 0.96), 2.0, true)
				var war_lbl: String = str(lk.get("label", "")).strip_edges()
				if war_lbl != "" and font != null:
					deferred_pills.append({"center": mid_pt + Vector2(0.0, med_r + 11.0), "text": war_lbl, "accent": Color("#E06448"), "highlighted": is_hov})
		elif kind in ["ally", "rival", "vassal"]:
			var arc_col: Color
			if kind == "ally":
				arc_col = Color("#2B7BBA") if colourblind else Color("#2FB878")
			elif kind == "rival":
				arc_col = Color("#D55E00") if colourblind else Color("#D95638")
			else:
				arc_col = Color("#E5BC54")
			if lk.has("color") and lk["color"] is Color:
				arc_col = lk["color"] as Color
			var muted_dip: bool = not is_hov and not is_sect_focused
			var glow_w: float = 5.4 if is_hov else (4.4 if is_sect_focused else 3.2)
			var core_w: float = 2.6 if is_hov else (2.2 if is_sect_focused else 1.5)
			var glow_a: float = 0.28 if is_hov else (0.20 if is_sect_focused else 0.11)
			var core_a: float = 0.94 if is_hov else (0.86 if is_sect_focused else 0.46)
			canvas.draw_polyline(curve_pts, Color(arc_col.r, arc_col.g, arc_col.b, glow_a), glow_w, true)
			if kind == "rival":
				var r_dashes: PackedVector2Array = _traveler_dash_segments(curve_pts, 11.0, 5.0, 0.0)
				if r_dashes.size() >= 2:
					canvas.draw_multiline(r_dashes, Color(arc_col.r, arc_col.g, arc_col.b, core_a), core_w, true)
			else:
				canvas.draw_polyline(curve_pts, Color(arc_col.r, arc_col.g, arc_col.b, core_a), core_w, true)
			if kind == "vassal" and not muted_dip:
				canvas.draw_circle(mid_pt, 4.2, Color("#241710", 0.92), true, -1.0, true)
				canvas.draw_circle(mid_pt, 2.8, Color(arc_col.r, arc_col.g, arc_col.b, 0.96), true, -1.0, true)
			# Strictly reveal diplomatic edge label pills on hover only (never stamp 40+ always-on pills).
			var dip_lbl: String = str(lk.get("label", "")).strip_edges()
			if dip_lbl != "" and font != null and is_hov:
				deferred_pills.append({"center": mid_pt, "text": dip_lbl, "accent": arc_col, "highlighted": true})
		else:
			# Trade Flow (`kind == "trade"` or `flow_lt > 0`): thickness & opacity cleanly scaled by `flow_lt`.
			var rel_flow: float = (
				clampf(float(lk["flow_weight"]), 0.0, 1.0)
				if lk.has("flow_weight")
				else clampf(sqrt(flow_lt / max_trade_flow), 0.0, 1.0)
			)
			var hub_hov_match: bool = false
			if hover_marker_idx >= 0:
				var fpid: String = str(lk.get("from_place_id", "")).strip_edges()
				var tpid: String = str(lk.get("to_place_id", "")).strip_edges()
				if hov_hub_pid != "" and (fpid == hov_hub_pid or tpid == hov_hub_pid):
					hub_hov_match = true
				elif hov_hub_pos.x > -9000.0 and (p_a.distance_to(hov_hub_pos) <= 30.0 or p_b.distance_to(hov_hub_pos) <= 30.0):
					hub_hov_match = true
			var route_hi: bool = is_hov or hub_hov_match
			var w: float = lerpf(1.4, 5.2, rel_flow)
			if route_hi:
				w = minf(6.2, w + 1.0)
			var is_array: bool = bool(lk.get("is_array", false))
			var glow_col: Color = Color("#34D4C6") if is_array else Color("#D69E36")
			var core_col: Color = Color("#B8FFF4") if is_array else Color("#F8DE94")
			if not is_array and lk.has("color") and lk["color"] is Color:
				var c_in: Color = lk["color"] as Color
				glow_col = c_in
				core_col = c_in.lerp(Color("#FFF2CC"), 0.45)
			var glow_a: float = 0.40 if route_hi else lerpf(0.09, 0.32, rel_flow)
			var ink_a: float = 0.42 if route_hi else lerpf(0.12, 0.36, rel_flow)
			var core_a: float = 0.96 if route_hi else lerpf(0.36, 0.92, rel_flow)
			canvas.draw_polyline(curve_pts, Color(glow_col.r, glow_col.g, glow_col.b, glow_a), w + 3.4, true)
			canvas.draw_polyline(curve_pts, Color(0.14, 0.09, 0.04, ink_a), w + 1.2, true)
			canvas.draw_polyline(curve_pts, Color(core_col.r, core_col.g, core_col.b, core_a), w, true)

			# Streaming glowing spirit-caravan pearl beads in net trade direction (`direction >= 0` -> a->b, `< 0` -> b->a).
			var dir_sign: int = -1 if int(lk.get("direction", 1)) < 0 else 1
			var max_beads: int = 5 if (route_hi or rel_flow >= 0.55) else 2
			var bead_n: int = clampi(int(dist / 72.0), 1, max_beads)
			var speed: float = 0.28 if is_array else 0.19
			var phase_seed: float = fposmod(float(li) * 0.237, 1.0)
			var base_t: float = 0.0 if reduced_motion else fposmod(anim_time * speed + phase_seed, 1.0)
			var bead_scale: float = 1.0 if route_hi else lerpf(0.62, 1.0, rel_flow)
			var bead_aura_r: float = maxf(3.2, w * 1.32) * bead_scale
			var bead_body_r: float = maxf(2.0, w * 0.80) * bead_scale
			var bead_core_r: float = maxf(1.1, w * 0.40) * bead_scale
			var bead_op: float = 1.0 if route_hi else lerpf(0.45, 1.0, rel_flow)
			for bi in bead_n:
				var u: float = fposmod(base_t + float(bi) / float(bead_n), 1.0)
				if dir_sign < 0:
					u = 1.0 - u
				var bp: Vector2 = eval_quad_bezier(p_a, ctrl, p_b, u)
				if has_clamp:
					bp.y = clampf(bp.y, clamp_r.position.y, clamp_r.end.y)
				var edge_a: float = sin(u * PI)
				var ba: float = clampf(0.35 + 0.65 * edge_a, 0.0, 1.0) * bead_op
				canvas.draw_circle(bp, bead_aura_r, Color(glow_col.r, glow_col.g, glow_col.b, 0.32 * ba), true, -1.0, true)
				canvas.draw_circle(bp, bead_body_r, Color(core_col.r, core_col.g, core_col.b, 0.94 * ba), true, -1.0, true)
				canvas.draw_circle(bp, bead_core_r, Color(1.0, 0.99, 0.92, 0.98 * ba), true, -1.0, true)

			# Route text pills: reveal on route/hub hover, or cap idle labels to <= 3 non-overlapping primary corridors.
			var flow_lbl: String = str(lk.get("label", "")).strip_edges()
			if flow_lbl == "" and flow_lt > 0.0:
				flow_lbl = _format_flow_lt(flow_lt)
			if flow_lbl != "" and font != null:
				if route_hi:
					deferred_pills.append({"center": mid_pt, "text": flow_lbl, "accent": glow_col, "highlighted": true})
				elif idle_trade_pills_drawn < 3 and rel_flow >= 0.55 and dist >= 110.0:
					var cand_r: Rect2 = _measure_brass_pill_rect(font, mid_pt, flow_lbl).grow(4.0)
					var collides: bool = false
					for occ in occupied_rects:
						if occ.intersects(cand_r):
							collides = true
							break
					if not collides:
						occupied_rects.append(cand_r)
						idle_trade_pills_drawn += 1
						deferred_pills.append({"center": mid_pt, "text": flow_lbl, "accent": glow_col, "highlighted": false})

	if font != null and not deferred_pills.is_empty():
		for dp in deferred_pills:
			if not bool((dp as Dictionary).get("highlighted", false)):
				var dpd: Dictionary = dp as Dictionary
				_draw_brass_pill(canvas, font, dpd["center"] as Vector2, str(dpd["text"]), dpd["accent"] as Color, false)
		for dp in deferred_pills:
			if bool((dp as Dictionary).get("highlighted", false)):
				var dpd: Dictionary = dp as Dictionary
				_draw_brass_pill(canvas, font, dpd["center"] as Vector2, str(dpd["text"]), dpd["accent"] as Color, true)


static func _draw_brass_pill(
	canvas: Control, font: Font, center: Vector2, text: String, accent: Color, highlighted: bool
) -> void:
	var fs: int = 11
	var tsz: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
	var pw: float = tsz.x + 12.0
	var ph: float = 18.0
	var r := Rect2(center - Vector2(pw * 0.5, ph * 0.5), Vector2(pw, ph))
	canvas.draw_rect(r.grow(1.5), Color(0.08, 0.04, 0.02, 0.56), true)
	canvas.draw_rect(r, Color("#2A1B12", 0.95) if highlighted else Color("#21140E", 0.90), true)
	var bcol: Color = Color("#F5D88A", 0.98) if highlighted else accent.lerp(Color("#C9A25A"), 0.55)
	canvas.draw_rect(r, bcol, false, 1.4 if highlighted else 1.1)
	var tx: float = r.position.x + (pw - tsz.x) * 0.5
	var ty: float = r.position.y + (ph + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	canvas.draw_string(font, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, CALLOUT_TEXT_BONE)


static func _clamp_pill_to_safe_rect(
	center: Vector2, font: Font, text: String, safe_rect: Rect2
) -> Vector2:
	if safe_rect.size.x <= 40.0 or safe_rect.size.y <= 40.0:
		return center
	var pr: Rect2 = _measure_brass_pill_rect(font, center, text)
	var half_w: float = pr.size.x * 0.5
	var half_h: float = pr.size.y * 0.5
	var pad: float = 4.0
	var min_x: float = safe_rect.position.x + pad + half_w
	var max_x: float = maxf(min_x, safe_rect.end.x - pad - half_w)
	var min_y: float = safe_rect.position.y + pad + half_h
	var max_y: float = maxf(min_y, safe_rect.end.y - pad - half_h)
	return Vector2(clampf(center.x, min_x, max_x), clampf(center.y, min_y, max_y))


## Draws large crisp circular carved-brass painterly medallion markers (`34..48 px`, scaled gracefully by zoom)
## with optional pulsing outer halo rings and brass-rimmed count/label pills underneath. Falls back cleanly to
## legacy styled ring + badge markers when `"medallion"` is empty.
static func draw_medallion_markers_on(
	canvas: Control,
	markers: Array,
	anim_time: float,
	reduced_motion: bool,
	near_weight: float,
	hover_idx: int = -1,
	safe_rect: Rect2 = Rect2()
) -> void:
	if canvas == null or markers.is_empty():
		return
	var font: Font = canvas.get_theme_default_font()
	var view := Rect2(Vector2(-120.0, -80.0), canvas.size + Vector2(240.0, 160.0))
	var has_vp: bool = canvas.size.x > 0.0 and canvas.size.y > 0.0
	for mi in markers.size():
		var raw_m: Variant = markers[mi]
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var pos: Vector2 = m.get("pos", Vector2(-1000.0, -1000.0)) as Vector2
		if has_vp and not view.has_point(pos):
			continue
		var is_hov: bool = mi == hover_idx
		var ring_col: Color = m.get("ring_color", Color("#C9A25A", 0.90)) as Color
		var med_id: String = str(m.get("medallion", "")).strip_edges()
		var do_pulse: bool = bool(m.get("pulse", false))

		if med_id != "":
			var base_d: float = MEDALLION_DEFAULT_DIAMETER_PX
			if m.has("radius"):
				base_d = float(m["radius"]) * 2.0
			elif m.has("radius_px"):
				base_d = float(m["radius_px"]) * 2.0
			var med_d: float = clampf(
				base_d * lerpf(0.92, 1.14, near_weight) + (4.0 if is_hov else 0.0),
				MEDALLION_MIN_DIAMETER_PX,
				MEDALLION_MAX_DIAMETER_PX
			)
			var med_r: float = med_d * 0.5
			# Ground shadow so the circular brass medallion pops cleanly over painted hills & parchment.
			canvas.draw_circle(pos + Vector2(0.0, 2.2), med_r + 2.0, Color(0.08, 0.05, 0.02, 0.44), true, -1.0, true)

			# Subtle pulsing outer halo ring (static ring under reduced_motion).
			if do_pulse:
				if reduced_motion:
					canvas.draw_arc(pos, med_r + 3.2, 0.0, TAU, 32, Color(ring_col.r, ring_col.g, ring_col.b, 0.58), 2.0, true)
				else:
					var ph: float = fposmod(anim_time * 0.55 + float(mi) * 0.19, 1.0)
					var ease_p: float = 1.0 - pow(1.0 - ph, 2.2)
					var pr: float = med_r + lerpf(1.5, 11.0, ease_p)
					var pa: float = sin(ph * PI) * (1.0 - ph * 0.35) * 0.68
					if pa > 0.02:
						canvas.draw_arc(pos, pr, 0.0, TAU, 36, Color(ring_col.r, ring_col.g, ring_col.b, pa), 2.2, true)
					var beat: float = 0.5 + 0.5 * sin(anim_time * 3.0 + float(mi) * 1.1)
					canvas.draw_arc(
						pos, med_r + 2.2, 0.0, TAU, 32, Color(ring_col.r, ring_col.g, ring_col.b, 0.32 + 0.24 * beat), 1.8, true
					)

			if is_hov:
				canvas.draw_arc(pos, med_r + 3.4, 0.0, TAU, 36, Color("#F6E9C8", 0.96), 2.4, true)
				canvas.draw_arc(pos, med_r + 1.4, 0.0, TAU, 36, Color("#2B2118", 0.88), 1.6, true)

			var med_tex: Texture2D = UiSymbols.tex(med_id, null, false)
			if med_tex != null:
				canvas.draw_texture_rect(
					med_tex, Rect2(pos - Vector2(med_r, med_r), Vector2(med_d, med_d)), false, Color.WHITE
				)
			else:
				canvas.draw_circle(pos, med_r + 1.5, TRAVELER_DISC_OUTER_INK, true, -1.0, true)
				canvas.draw_circle(pos, med_r, TRAVELER_DISC_FILL, true, -1.0, true)
				canvas.draw_arc(pos, med_r - 2.0, 0.0, TAU, 32, ring_col, 2.0, true)

			# Guard count_badge / badge so "", "0", 0, or count <= 1 NEVER renders a bogus badge pill.
			var pill_txt: String = _clean_count_badge_text(m.get("count_badge", ""))
			if pill_txt == "":
				pill_txt = _clean_badge_text(m.get("badge", ""))
			if pill_txt == "" and (is_hov or (not m.has("count_badge") and not m.has("badge") and not bool(m.get("hover_label", false)))):
				pill_txt = _clean_badge_text(m.get("label", ""))
			if pill_txt != "" and font != null:
				var pill_center: Vector2 = (
					m["pill_pos"] as Vector2
					if (m.has("pill_pos") and m["pill_pos"] is Vector2)
					else (pos + Vector2(0.0, med_r + 10.5))
				)
				pill_center = _clamp_pill_to_safe_rect(pill_center, font, pill_txt, safe_rect)
				if pill_center.distance_to(pos) > med_r + 16.0:
					canvas.draw_line(
						pos + (pill_center - pos).normalized() * med_r,
						pill_center,
						Color(ring_col.r, ring_col.g, ring_col.b, 0.55),
						1.2,
						true
					)
				_draw_brass_pill(canvas, font, pill_center, pill_txt, ring_col, is_hov)
		else:
			# Legacy ring + badge marker (preserved for full backwards compatibility).
			var fill_col: Color = m.get("color", Color(ring_col.r, ring_col.g, ring_col.b, 0.20)) as Color
			var raw_r: float = float(m.get("radius", m.get("radius_px", 16.0)))
			var radius: float = clampf(raw_r * lerpf(0.85, 1.25, near_weight) + (2.0 if is_hov else 0.0), 10.0, 36.0)
			canvas.draw_circle(pos, radius, fill_col)
			canvas.draw_arc(pos, radius, 0.0, TAU, 28, ring_col, 2.2 if is_hov else 2.0, true)
			canvas.draw_arc(
				pos, radius + 3.0, 0.0, TAU, 28, Color(ring_col.r, ring_col.g, ring_col.b, ring_col.a * 0.45), 1.0, true
			)
			var badge: String = _clean_badge_text(m.get("badge", ""))
			if badge == "":
				badge = _clean_count_badge_text(m.get("count_badge", ""))
			if badge != "" and font != null:
				var leg_pill_pos: Vector2 = (
					m["pill_pos"] as Vector2
					if (m.has("pill_pos") and m["pill_pos"] is Vector2)
					else (pos + Vector2(0.0, -radius - 11.5))
				)
				leg_pill_pos = _clamp_pill_to_safe_rect(leg_pill_pos, font, badge, safe_rect)
				_draw_brass_pill(canvas, font, leg_pill_pos, badge, ring_col, is_hov)


## Draws transient 3.5-second animated floating season event callout pills + expanding golden/crimson shockwave rings
## clamped inside MapView's safe rect (respecting `reduced_motion` and hover highlights).
static func draw_season_callouts_on(
	canvas: Control,
	callouts: Array,
	_anim_time: float,
	reduced_motion: bool,
	hover_idx: int = -1
) -> void:
	if canvas == null or callouts.is_empty():
		return
	var font: Font = canvas.get_theme_default_font()
	for ci in callouts.size():
		var raw_c: Variant = callouts[ci]
		if not (raw_c is Dictionary):
			continue
		var c: Dictionary = raw_c as Dictionary
		var anchor: Vector2 = c.get("anchor", Vector2.ZERO) as Vector2
		var pill_rect: Rect2 = c.get("pill_rect", Rect2()) as Rect2
		if pill_rect.size.x <= 4.0 or pill_rect.size.y <= 4.0:
			continue
		var is_hov: bool = ci == hover_idx
		var age: float = maxf(0.0, float(c.get("age", 0.0)))
		var dur: float = maxf(0.5, float(c.get("duration", 3.5)))
		var frac: float = clampf(age / dur, 0.0, 1.0)
		var accent: Color = c.get("accent_color", Color("#E6B84C")) as Color

		# Smooth pop-in (0..0.22s) and gentle fade-out over the final 0.55s (paused at alpha 1.0 while hovered).
		var alpha: float = 1.0
		if not is_hov:
			if not reduced_motion and age < 0.22:
				alpha = smoothstep(0.0, 0.22, age)
			elif dur - age < 0.55:
				alpha = clampf((dur - age) / 0.55, 0.0, 1.0)
		if alpha <= 0.01:
			continue

		# Expanding golden/crimson shockwave rings at the geographic event anchor (first 1.8 s, non-reduced-motion).
		if not reduced_motion and age < 1.8:
			for wi in 2:
				var wt: float = clampf((age - float(wi) * 0.26) / 1.35, 0.0, 1.0)
				if wt > 0.0 and wt < 1.0:
					var ease_w: float = 1.0 - pow(1.0 - wt, 2.6)
					var wr: float = lerpf(10.0, 58.0, ease_w)
					var wa: float = sin(wt * PI) * (1.0 - wt * 0.45) * 0.78 * alpha
					canvas.draw_arc(anchor, wr, 0.0, TAU, 36, Color(0.14, 0.07, 0.04, wa * 0.55), 3.4, true)
					canvas.draw_arc(anchor, wr, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, wa), 2.2, true)
		else:
			canvas.draw_arc(anchor, 14.0, 0.0, TAU, 24, Color(accent.r, accent.g, accent.b, 0.60 * alpha), 1.8, true)

		# Subtle upward float drift on the pill when motion is enabled.
		var float_y: float = 0.0 if (reduced_motion or is_hov) else (-lerpf(0.0, 10.0, frac))
		var draw_rect := Rect2(pill_rect.position + Vector2(0.0, float_y), pill_rect.size)

		# Thin brass leader thread connecting pill edge to event anchor when separated.
		var pill_mid: Vector2 = draw_rect.get_center()
		if pill_mid.distance_to(anchor) > draw_rect.size.y * 0.65:
			var edge_pt := Vector2(
				clampf(anchor.x, draw_rect.position.x + 12.0, draw_rect.end.x - 12.0),
				draw_rect.end.y if anchor.y >= pill_mid.y else draw_rect.position.y
			)
			canvas.draw_line(edge_pt, anchor, Color(accent.r, accent.g, accent.b, 0.62 * alpha), 1.4, true)
			canvas.draw_circle(anchor, 3.6, Color(accent.r, accent.g, accent.b, 0.90 * alpha), true, -1.0, true)

		# Rosewood + antique brass floating callout card.
		var shadow_r := Rect2(draw_rect.position + Vector2(0.0, 2.5), draw_rect.size).grow(1.5)
		canvas.draw_rect(shadow_r, Color(0.06, 0.03, 0.01, 0.48 * alpha), true)
		var bg_c: Color = Color("#342015", 0.96 * alpha) if is_hov else Color(CALLOUT_BG_COLOR.r, CALLOUT_BG_COLOR.g, CALLOUT_BG_COLOR.b, CALLOUT_BG_COLOR.a * alpha)
		var brd_c: Color = Color("#F5D88A", alpha) if is_hov else Color(accent.r, accent.g, accent.b, 0.92 * alpha)
		canvas.draw_rect(draw_rect, bg_c, true)
		canvas.draw_rect(draw_rect, brd_c, false, 1.8 if is_hov else 1.3)
		# Left accent stripe
		canvas.draw_rect(Rect2(draw_rect.position, Vector2(3.5, draw_rect.size.y)), Color(accent.r, accent.g, accent.b, alpha), true)

		# Painted circular medallion icon on the left side of the pill (`32x32 px`).
		var med_id: String = str(c.get("medallion", "medallion_world_happenings")).strip_edges()
		var med_side: float = 32.0
		var med_pos := Vector2(draw_rect.position.x + 8.0, draw_rect.position.y + (draw_rect.size.y - med_side) * 0.5)
		var med_tex: Texture2D = UiSymbols.tex(med_id, null, false)
		if med_tex != null:
			canvas.draw_texture_rect(
				med_tex, Rect2(med_pos, Vector2(med_side, med_side)), false, Color(1.0, 1.0, 1.0, alpha)
			)
		else:
			var mc: Vector2 = med_pos + Vector2(med_side * 0.5, med_side * 0.5)
			canvas.draw_circle(mc, 13.0, Color(accent.r, accent.g, accent.b, 0.85 * alpha), true, -1.0, true)

		if font != null:
			var text_x: float = draw_rect.position.x + 46.0
			var max_w: float = maxf(40.0, draw_rect.size.x - 54.0)
			var title_s: String = str(c.get("title", "")).strip_edges()
			var sub_s: String = str(c.get("subtitle", "")).strip_edges()
			var title_fs: int = 12
			var sub_fs: int = 10
			if sub_s != "":
				canvas.draw_string(
					font,
					Vector2(text_x, draw_rect.position.y + 16.0),
					title_s,
					HORIZONTAL_ALIGNMENT_LEFT,
					max_w,
					title_fs,
					Color(CALLOUT_TEXT_BONE.r, CALLOUT_TEXT_BONE.g, CALLOUT_TEXT_BONE.b, alpha)
				)
				canvas.draw_string(
					font,
					Vector2(text_x, draw_rect.position.y + 31.0),
					sub_s,
					HORIZONTAL_ALIGNMENT_LEFT,
					max_w,
					sub_fs,
					Color(CALLOUT_SUBTEXT_COLOR.r, CALLOUT_SUBTEXT_COLOR.g, CALLOUT_SUBTEXT_COLOR.b, CALLOUT_SUBTEXT_COLOR.a * alpha)
				)
			else:
				var ty: float = draw_rect.position.y + (draw_rect.size.y + font.get_ascent(title_fs) - font.get_descent(title_fs)) * 0.5
				canvas.draw_string(
					font,
					Vector2(text_x, ty),
					title_s,
					HORIZONTAL_ALIGNMENT_LEFT,
					max_w,
					title_fs,
					Color(CALLOUT_TEXT_BONE.r, CALLOUT_TEXT_BONE.g, CALLOUT_TEXT_BONE.b, alpha)
				)
