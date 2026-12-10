class_name DaoDoCanvas
extends Control
## The Đạo Đồ canvas (design/ux/dao-do-view.md; interaction-patterns.md Tree view), drawn like Path of Exile's passive
## tree (user 2026-11-24: "It should be like PoE's skill tree. Please add with icon, and hovering over it gives the
## stat"): a dark navy ground, every node its painted icon in its frame (the v5 viewer artifact's icons, built by
## tools/asset-pipeline/icons/game_icons_dao_do.py into assets/icons/dao_do/game/), unallocated nodes dimmed, allocated
## ones bright with gold lines between them, the reachable ones lit a little, the plan and the hovered route as pale
## lines, search matches pulsing. Far out (below [member icons_from] px per unit) the icons give way to dots in the
## nodes' stat-family colours. Godot draws it as one Control (8,051 nodes would be far too many Controls) and skips what
## is off screen. It reads only the static map (DaoDoTree), the icon sheet and the state the screen gives it.

## The pointer is over a node (-1 when over none); [param at] is the pointer in canvas coordinates.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal hovered(node_id: int, at: Vector2)
## A node was clicked.
signal selected(node_id: int)
## The pointer is over a Cluster Mastery sigil or cluster (-1 when over none); [param at] is canvas coordinates.
signal mastery_hovered(cluster_id: int, at: Vector2)
## An unlocked, planned, or committed Cluster Mastery sigil (or cluster in Mastery Mode) was clicked.
signal mastery_sigil_clicked(cluster_id: int)
## A Cluster Mastery cluster was clicked in Mastery Mode (-1 when clicking outside any Mastery cluster); [param at] is canvas coordinates.
signal mastery_cluster_clicked(cluster_id: int, at: Vector2)

## Colours by role (ui_windows.json dao_do.colours).
var colours: Dictionary = {}
## The stat family table ({family: [stat keys]}) for the far-zoom dots.
var families: Dictionary = {}
## Expands perceived spacing between nodes by 1.30x without mutating frozen v5 dao_do_map.json
## coordinates, dropping cramped node pairs from 1,226 to ~25 while keeping icons the exact same
## comfortable pixel size on screen at the matched zoom level.
const VISUAL_SPREAD := 1.30
## The base icon diameter in map units by frame (scaled by 1.0 / VISUAL_SPREAD in _icon_d()).
var icon_d: Dictionary = {
	"road": 0.53, "small": 0.68, "notable": 1.02, "capability": 1.15, "keystone": 1.62, "start": 1.79
}
## Below this zoom (px per map unit) the icons give way to dots (9.0 * VISUAL_SPREAD).
var icons_from: float = 9.0 * VISUAL_SPREAD
## Reduced motion: matches are ringed without pulsing.
var reduced_motion: bool = false
## Red-green colorblind mode: swaps Wood (green) and Fire (red) land rings & dots to Okabe-Ito high-distinction hues.
var colourblind: bool = false
## Archived floating Cluster Mastery sigil mode (kept intact for reference/tests; disabled by default in favor of Mastery Mode).
var show_mastery_sigils: bool = false

const CB_WOOD_COLOUR := Color("#56B4E9")  # Okabe-Ito sky blue (replaces Wood green)
const CB_FIRE_COLOUR := Color("#E69F00")  # Okabe-Ito warm orange-gold (replaces Fire red)
const CB_FAM_COLOURS := {"offence": "#E69F00", "sustain": "#56B4E9"}
## Default JSON catalog mapping all 60 hand-painted additive PoE halos.
const HALO_CATALOG_PATH := "res://assets/data/dao_do_halos.json"
## Display-only JSON catalog mapping v5 colored motif edges and smooth circular arc centers.
const EDGE_STYLES_PATH := "res://assets/data/dao_do_edge_styles.json"
## GPU sky shader path for Celestial Astrolabe atmospheric rendering on CosmicSkyBg.
const SKY_SHADER_PATH := "res://src/ui/dao_do/dao_do_sky.gdshader"
## Fixed ring-buffer cap for concurrent awakening shockwaves (zero per-frame node allocations).
const MAX_BURSTS := 16
## Fixed ring-buffer cap for concurrent travelling molten-gold edge pulses.
const MAX_EDGE_PULSES := 32
const BASE_LINE_COLOUR := Color("#473C2D")
const FRONTIER_GLOW_COLOUR := Color("#A67D42")
const FRONTIER_LINE_COLOUR := Color("#9A743E", 0.90)
const ROUTE_GLOW_COLOUR := Color("#74D2FF")
const ROUTE_CORE_COLOUR := Color("#B8ECFF")
const PLAN_GLOW_COLOUR := Color("#78C4FF")
const PLAN_CORE_COLOUR := Color("#A8DCFF")
const MOLTEN_GOLD_WIDE := Color("#FFBC3B")
const MOLTEN_GOLD_HOT := Color("#FFE18A")
const MOLTEN_GOLD_MID := Color("#EAB956")
const MOLTEN_GOLD_CORE := Color("#FFF5D6")
const OPEN_RIM_COLOUR := Color("#F5CF74")
const PLAN_RIM_COLOUR := Color("#8DDBFF")
const OPEN_SMALL_RIM_COLOUR := Color("#FFE49E", 0.88)
const CAPABILITY_DOT_COLOUR := Color("#5FD0B4")
const CAPABILITY_RIM_COLOUR := Color("#9BF0D4")
const _LAND_WATERMARKS := [
	{"key": "chaos", "han": "混沌", "en": "Chaos", "vi": "Hỗn Độn", "pos": Vector2(0.0, 0.0), "color": "#C8C4D2"},
	{"key": "hoa", "han": "火", "en": "Fire", "vi": "Hỏa", "pos": Vector2(0.0, 53.5), "color": "#E06A4B"},
	{"key": "tho", "han": "土", "en": "Earth", "vi": "Thổ", "pos": Vector2(57.7, 20.5), "color": "#C89B5A"},
	{"key": "kim", "han": "金", "en": "Metal", "vi": "Kim", "pos": Vector2(36.8, -44.8), "color": "#DFC266"},
	{"key": "thuy", "han": "水", "en": "Water", "vi": "Thủy", "pos": Vector2(-35.6, -51.6), "color": "#5598E2"},
	{"key": "moc", "han": "木", "en": "Wood", "vi": "Mộc", "pos": Vector2(-58.7, 14.0), "color": "#5CC074"},
	{"key": "quang", "han": "光", "en": "Light", "vi": "Quang", "pos": Vector2(0.0, 124.7), "color": "#F0D87A"},
	{"key": "am", "han": "暗", "en": "Darkness", "vi": "Ám", "pos": Vector2(0.0, -105.6), "color": "#8E94C4"},
	{"key": "loi", "han": "雷", "en": "Thunder", "vi": "Lôi", "pos": Vector2(-115.8, -39.1), "color": "#AE80F0"},
]
const _AREA_ATTACK_FAMILY := {
	"el:hoa": "attack_fire",
	"el:kim": "attack_metal",
	"el:moc": "attack_wood",
	"el:thuy": "attack_water",
	"el:tho": "attack_earth",
	"var:loi": "attack_thunder",
	"var:am": "attack_dark",
	"var:quang": "attack_light",
	"var:phong": "speed_tempo",
	"chaos": "chaos",
}
const _ATTACK_STATS := {
	"attack_pct": true,
	"resist_pen_pct": true,
	"pierce_pct": true,
	"artifact_attack_pct": true,
	"element_affinity_pct": true,
}
const _NOTABLE_STAT_FAMILY := {
	"crit_chance_pct": "crit",
	"crit_damage_pct": "crit",
	"accuracy_pct": "crit",
	"linh_luc_on_crit_pct": "crit",
	"art_speed_pct": "speed_tempo",
	"basic_speed_pct": "speed_tempo",
	"travel_speed_pct": "speed_tempo",
	"escape_pct": "speed_tempo",
	"art_cost_pct": "speed_tempo",
	"khi_huyet_pct": "vitality_regen",
	"health_regen_pct": "vitality_regen",
	"health_regen_inc_pct": "vitality_regen",
	"healing_pct": "vitality_regen",
	"healing_taken_pct": "vitality_regen",
	"can_cot": "vitality_regen",
	"lifespan_pct": "vitality_regen",
	"block_rating": "defense_block",
	"defense_pct": "defense_block",
	"artifact_defense_pct": "defense_block",
	"ward_efficiency_pct": "defense_block",
	"ward_bill_pct": "defense_block",
	"body_shield_pct": "defense_block",
	"evade_pct": "attack_dark",
	"stealth": "attack_dark",
	"resist_pct": "resist_ice",
	"status_resist_pct": "resist_ice",
	"timer_resist_pct": "resist_ice",
	"breakthrough_chance": "breakthrough_destiny",
	"cultivation_speed_pct": "breakthrough_destiny",
	"ngo_tinh": "breakthrough_destiny",
	"khi_van": "breakthrough_destiny",
	"co_duyen_pct": "breakthrough_destiny",
	"dao_tam": "breakthrough_destiny",
	"mi_luc": "breakthrough_destiny",
	"density_bonus": "breakthrough_destiny",
	"mission_income_pct": "breakthrough_destiny",
	"refining_success": "craft_alchemy",
	"alchemy_success": "craft_alchemy",
	"pill_effect_pct": "craft_alchemy",
	"herb_growth_pct": "craft_alchemy",
	"formation_power_pct": "craft_alchemy",
	"artifact_power_pct": "craft_alchemy",
	"dan_doc_resist_pct": "craft_alchemy",
	"dan_doc_decay": "craft_alchemy",
	"than_hon": "soul_mind",
	"than_thuc_pct": "soul_mind",
	"soul_res_pct": "soul_mind",
	"tam_ma_resist_pct": "soul_mind",
	"x_soul": "soul_mind",
	"linh_luc_pct": "soul_mind",
	"linh_luc_regen_pct": "soul_mind",
	"linh_luc_regen_inc_pct": "soul_mind",
	"linh_luc_on_hit_pct": "soul_mind",
	"leech_linh_luc_pct": "soul_mind",
	"reserve_eff_pct": "soul_mind",
	"stack_effect_pct": "ailment_poison",
	"status_duration_pct": "ailment_poison",
	"curse_effect_pct": "ailment_poison",
	"stack_duration_pct": "ailment_poison",
	"companion_power_pct": "companion",
	"companion_health_pct": "companion",
	"companion_speed_pct": "companion",
	"convert_pct": "chaos",
	"qi_deviation_pct": "chaos",
}
## Minimum map-unit clearance from every sigil anchor to every tree node (strictly >= 0.72 with safety margin).
const SIGIL_MIN_NODE_CLEARANCE := 0.74
## Minimum map-unit clearance between two Cluster Mastery sigil anchors (strictly >= 0.72).
const SIGIL_MIN_SIGIL_CLEARANCE := 0.78
## Rendered sigil radius in map units (kept compact so tight arcs stay breathing cleanly).
const SIGIL_RADIUS_WORLD := 0.30
## Hit-test radius in map units (node_at always takes strict priority over mastery_sigil_at).
const SIGIL_HIT_RADIUS_WORLD := 0.40
const MASTERY_GROUP_ACCENTS := {
	"fire_offense": "#E86A3A",
	"water_ice": "#3DA6D6",
	"wood_wind": "#49B86B",
	"earth_weight": "#C89B54",
	"metal_blade": "#C7D0DB",
	"variant_chaos": "#A974E8",
	"crit_precision": "#F2B84B",
	"art_tempo": "#5CC8B8",
	"penetration": "#E05353",
	"ailment_curse": "#9D5BD2",
	"vitality_regen": "#D94E67",
	"linh_luc_flow": "#3E7EEB",
	"guard_ward": "#D4A44A",
	"evasion_shadow": "#6B7FA8",
	"soul_mind": "#8E6CE6",
	"companion": "#4CAF87",
	"formation_alchemy": "#D68A45",
	"cult_breakthrough": "#E0C165",
	"cult_talents": "#7AB8E8",
}
const CB_MASTERY_ACCENTS := {
	"fire_offense": "#E69F00",
	"penetration": "#D55E00",
	"vitality_regen": "#CC79A7",
	"wood_wind": "#56B4E9",
	"companion": "#0072B2"
}

const DEFAULTS := {
	"map": "#070a12",
	"map_glow": "#141b2c",
	"line": "#3a3226",
	"line_open": "#e3b860",
	"line_plan": "#9fd3ff",
	"line_route": "#cfe6ff",
	"dot": "#5a5244",
	"notable": "#deb25c",
	"key": "#e15f50",
	"start": "#f0f0f0",
	"chaos": "#9b6bff",
	"match": "#5fd0b4",
	"ring_frontier": "#e8d9a8",
	"fam_offence": "#ff7a59",
	"fam_defence": "#6aa9ff",
	"fam_sustain": "#63d68f",
	"fam_cultivation": "#c792ea",
	"fam_craft": "#e6c55a"
}
## Brightness of a node's icon by state (unallocated nodes stay gently legible against cosmic navy).
const DIM := {"open": 1.0, "planned": 0.95, "frontier": 0.80, "rest": 0.66}
const REST_RIM_COLOUR := Color("#9A7E4D", 0.42)
const REST_GATED_RIM_COLOUR := Color("#C8C2B0", 0.42)

var _ids := PackedInt32Array()
var _pos := PackedVector2Array()
var _kind: Array = []
var _area := PackedStringArray()
var _cluster := PackedInt32Array()
var _gated := PackedByteArray()
var _is_cap := PackedByteArray()
var _index: Dictionary = {}
var _nbrs: Dictionary = {}
var _fam_of_cluster: Dictionary = {}
var _edges := PackedVector2Array()
var _edge_ids := PackedInt32Array()  # pairs of node ids, parallel to _edges
var _edge_motif_col: Array[Color] = []  # per-edge motif color (Color(0,0,0,0) when uncolored)
var _edge_motif_hex := PackedStringArray()  # per-edge normalized #rrggbb hex ("" when uncolored)
var _edge_arc_pts: Array = []  # per-edge PackedVector2Array of world arc points, or null when straight
var _edge_mid_w := PackedVector2Array()  # per-edge world midpoint (on arc if curved)
var _edge_dir_w := PackedVector2Array()  # per-edge unit tangent at midpoint (on arc if curved)
var _gate_crossing_edges := PackedInt32Array()  # edge indices crossing the Chaos Gate boundary (18 on v5)
var _gate_open: bool = false
var _bounds := Rect2()
var _centre := Vector2.ZERO
var _scale: float = 2.0
var _fitted: bool = false
var _pending_centre: Array = []
var _open: Dictionary = {}
var _frontier: Dictionary = {}
var _planned: Dictionary = {}
var _matches: Dictionary = {}
var _route: Dictionary = {}
var _sel: int = -1
var _hover: int = -1
var _drag_from := Vector2.INF
var _dragging: bool = false
var _pulse: float = 0.0
var _icon: Dictionary = {}  # node id -> [sheet index, Rect2 region, frame, tint]
var _sheets: Array = []  # Texture2D per sheet (mipmapped)
var _hole: Dictionary = {}
## Cached precomputed Mastery sigil layout keyed by `tree.get_instance_id()` (invalidated if node count changes).
static var _sigil_layout_cache: Dictionary = {}
## Cached parsed halo JSON catalogs keyed by resource path.
static var _halo_catalog_cache: Dictionary = {}
## Cached parsed display-only edge style JSONs (motif colors + circular arcs) keyed by resource path.
static var _edge_styles_cache: Dictionary = {}
## Lazy viewport-culled cache of loaded PoE halo textures keyed by `res://...webp` path.
static var _halo_tex_cache: Dictionary = {}
## Procedural vertical Gaussian beam texture for smooth anti-aliased luminous meridian edges.
static var _edge_beam_tex: ImageTexture = null
## Procedural 64x64 soft radial glow disc texture for round caps, frontier glows, and node backing shadows.
static var _soft_disc_tex: ImageTexture = null
## Analytic SDF circle/ring CanvasItem shader for crisp 1-draw-call dots & enamel land rings.
static var _sdf_ring_shader: Shader = null

const SPATIAL_CELL := 4.0
const SPATIAL_CELL_INV := 0.25

var _spatial_grid: Dictionary = {}  # Vector2i -> PackedInt32Array of indices into _ids/_pos
var _spatial_cell_icon_counts: Dictionary = {}  # Vector2i -> int count of nodes with valid icon
var _node_has_valid_icon := PackedByteArray()
var _icon_node_count: int = 0
var _sheet_node_buckets: Array = []  # sheet_idx -> PackedInt32Array of indices into _ids/_pos
var _max_icon_half_w: float = 0.70

var _edge_topo_dirty: bool = true
var _edge_topo_ver: int = 0
var _cached_edge_cb: bool = false
var _w_base_segs := PackedVector2Array()
var _w_motif_cols: Array[Color] = []
var _w_motif_segs: Array = []  # Array[PackedVector2Array]
var _w_motif_flat_a := PackedVector2Array()
var _w_motif_flat_b := PackedVector2Array()
var _w_motif_flat_n := PackedVector2Array()
var _w_motif_flat_c := PackedColorArray()
var _w_frontier_segs := PackedVector2Array()
var _w_route_segs := PackedVector2Array()
var _w_plan_segs := PackedVector2Array()
var _w_gold_segs := PackedVector2Array()
var _w_route_caps := PackedVector2Array()
var _w_plan_caps := PackedVector2Array()
var _w_gold_caps := PackedVector2Array()

var _static_halo_rid: RID = RID()
var _static_main_rid: RID = RID()
var _static_ring_rid: RID = RID()
var _ring_material: ShaderMaterial = null
var _static_halo_dirty: bool = true
var _static_main_dirty: bool = true
var _icon_meshes_dirty: bool = true
var _dot_state_ver: int = 0
var _cached_halo_scale: float = -1.0
var _cached_halo_icons_on: bool = false
var _cached_halo_cb: bool = false
var _cached_halo_gate: bool = false
var _cached_halo_mastery: bool = false
var _cached_main_scale: float = -1.0
var _cached_main_icons_on: bool = false
var _cached_main_cb: bool = false
var _cached_main_gate: bool = false
var _cached_main_mastery: bool = false
var _cached_main_show_sigils: bool = false
var _static_halo_meshes: Array[ArrayMesh] = []
var _static_main_meshes: Array[ArrayMesh] = []
var _cached_backing_mesh: ArrayMesh = null
var _cached_sheet_meshes: Array = []  # Array of [Texture2D, ArrayMesh]
var _cached_enamel_ring_mesh: ArrayMesh = null
var _cached_fallback_dot_mesh: ArrayMesh = null
var _cached_motif_beam_mesh: ArrayMesh = null
var _cached_motif_beam_key := Vector3(-1.0, -1.0, -1.0)
var _cached_dot_mesh: ArrayMesh = null
var _cached_dot_mesh_key := Vector2(-1.0, -1.0)
var _last_xform := Transform2D()
var _last_xform_valid: bool = false

var _tree_ref: DaoDoTree = null
var _sigils_built: bool = false
var _mastery_mode: bool = false
var _node_cluster: Dictionary = {}  # node_id -> cluster_id (non-keystone clusters with a valid Mastery group)
var _cluster_edges: Dictionary = {}  # cluster_id -> PackedInt32Array of pairs [idx_a, idx_b, ...]
var _cluster_edge_indices: Dictionary = {}  # cluster_id -> PackedInt32Array of edge indices into _edge_arc_pts
var _sigil_cids := PackedInt32Array()
var _sigil_pos := PackedVector2Array()
var _sigil_index: Dictionary = {}  # cluster_id -> index in _sigil_cids / _sigil_pos
var _sigil_group: Dictionary = {}  # cluster_id -> mastery group_id
var _sigil_members: Dictionary = {}  # cluster_id -> PackedInt32Array of indices into _pos
var _sigil_notables: Dictionary = {}  # cluster_id -> PackedInt32Array of indices into _pos
var _cluster_centroid: Dictionary = {}  # cluster_id -> Vector2 wheel centroid
var _cluster_halo_diam: Dictionary = {}  # cluster_id -> float clamped wheel halo diameter (world units)
var _halo_catalog: Dictionary = {}
var _node_halo_path := PackedStringArray()  # parallel to _ids; "" for small/road
var _open_halo_indices := PackedInt32Array()  # indices into _ids for allocated nodes with a halo
var _lit_clusters: Dictionary = {}  # cluster_id -> true when >= 1 notable allocated or mastery claimed
var _state_seeded: bool = false
var _mastery_seeded: bool = false
var _anim_time: float = 0.0
var _bursts: Array[Dictionary] = []
var _edge_pulses: Array[Dictionary] = []
var _sky_bg: _SkyLayer = null
var _halo_layer: _HaloLayer = null
var _burst_layer: _BurstLayer = null
var _mastery_unlocked: Dictionary = {}  # cluster_id -> true
var _mastery_committed: Dictionary = {}  # cluster_id -> mastery_id
var _mastery_planned: Dictionary = {}  # cluster_id -> mastery_id
var _mastery_remaining: int = 0
var _hover_mastery: int = -1
var _sel_mastery: int = -1
## How many redraws ran (tests: it redraws only on a change).
var draws: int = 0
## Nodes drawn in the last redraw (tests: off-screen nodes are skipped).
var drawn_nodes: int = 0
## Icons drawn in the last redraw.
var drawn_icons: int = 0
## Cluster Mastery sigils drawn in the last redraw.
var drawn_sigils: int = 0
## Additive PoE halos drawn in the last halo-layer redraw.
var drawn_halos: int = 0
## Number of static RenderingServer geometry rebuilds (tests: pan() triggers 0 rebuilds).
var static_rebuilds: int = 0


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	accessibility_name = _t("ui.dao_do.the_ao_o_hover_a_mark_for_its_stats_search_f")
	_mount_vfx_layers()


func _mount_vfx_layers() -> void:
	_sky_bg = _SkyLayer.new(self)
	_sky_bg.name = "CosmicSkyBg"
	_sky_bg.show_behind_parent = true
	_sky_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_bg.focus_mode = Control.FOCUS_NONE
	_sky_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	if ResourceLoader.exists(SKY_SHADER_PATH):
		var sky_shader: Shader = load(SKY_SHADER_PATH) as Shader
		if sky_shader != null:
			var sky_mat := ShaderMaterial.new()
			sky_mat.shader = sky_shader
			_sky_bg.material = sky_mat
	add_child(_sky_bg)
	_sync_sky_shader()

	_halo_layer = _HaloLayer.new(self)
	_halo_layer.name = "PoeHaloLayer"
	_halo_layer.show_behind_parent = true
	_halo_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo_layer.focus_mode = Control.FOCUS_NONE
	_halo_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_halo_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var add_mat_halo := CanvasItemMaterial.new()
	add_mat_halo.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_halo_layer.material = add_mat_halo
	add_child(_halo_layer)

	_burst_layer = _BurstLayer.new(self)
	_burst_layer.name = "AwakeningBurstLayer"
	_burst_layer.show_behind_parent = false
	_burst_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burst_layer.focus_mode = Control.FOCUS_NONE
	_burst_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_burst_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	var add_mat_burst := CanvasItemMaterial.new()
	add_mat_burst.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_burst_layer.material = add_mat_burst
	add_child(_burst_layer)

	_mount_static_canvas_items(add_mat_halo)


func _mount_static_canvas_items(add_mat_halo: CanvasItemMaterial) -> void:
	_static_halo_rid = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_static_halo_rid, _halo_layer.get_canvas_item())
	RenderingServer.canvas_item_set_draw_behind_parent(_static_halo_rid, true)
	RenderingServer.canvas_item_set_draw_index(_static_halo_rid, 0)
	RenderingServer.canvas_item_set_material(_static_halo_rid, add_mat_halo.get_rid())
	RenderingServer.canvas_item_set_default_texture_filter(
		_static_halo_rid, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	)

	_static_main_rid = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_static_main_rid, get_canvas_item())
	RenderingServer.canvas_item_set_draw_behind_parent(_static_main_rid, true)
	RenderingServer.canvas_item_set_draw_index(_static_main_rid, 100)
	RenderingServer.canvas_item_set_default_texture_filter(
		_static_main_rid, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	)

	_ring_material = ShaderMaterial.new()
	_ring_material.shader = _get_sdf_ring_shader()
	_static_ring_rid = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_static_ring_rid, get_canvas_item())
	RenderingServer.canvas_item_set_draw_behind_parent(_static_ring_rid, true)
	RenderingServer.canvas_item_set_draw_index(_static_ring_rid, 101)
	RenderingServer.canvas_item_set_material(_static_ring_rid, _ring_material.get_rid())


func _free_static_canvas_items() -> void:
	_static_halo_meshes.clear()
	_static_main_meshes.clear()
	_cached_backing_mesh = null
	_cached_sheet_meshes.clear()
	_cached_enamel_ring_mesh = null
	_cached_fallback_dot_mesh = null
	_cached_motif_beam_mesh = null
	_cached_dot_mesh = null
	if _static_halo_rid.is_valid():
		RenderingServer.free_rid(_static_halo_rid)
		_static_halo_rid = RID()
	if _static_main_rid.is_valid():
		RenderingServer.free_rid(_static_main_rid)
		_static_main_rid = RID()
	if _static_ring_rid.is_valid():
		RenderingServer.free_rid(_static_ring_rid)
		_static_ring_rid = RID()
	_ring_material = null


func _world_xform() -> Transform2D:
	return Transform2D(Vector2(_scale, 0.0), Vector2(0.0, _scale), size * 0.5 - _centre * _scale)


func _update_world_transforms(force: bool = false) -> void:
	var xf: Transform2D = _world_xform()
	if not force and _last_xform_valid and xf == _last_xform:
		return
	_last_xform = xf
	_last_xform_valid = true
	if _static_halo_rid.is_valid():
		RenderingServer.canvas_item_set_transform(_static_halo_rid, xf)
	if _static_main_rid.is_valid():
		RenderingServer.canvas_item_set_transform(_static_main_rid, xf)
	if _static_ring_rid.is_valid():
		RenderingServer.canvas_item_set_transform(_static_ring_rid, xf)


func _invalidate_edge_topology() -> void:
	_edge_topo_dirty = true
	_static_main_dirty = true
	_static_halo_dirty = true
	_icon_meshes_dirty = true
	_dot_state_ver += 1


func _invalidate_static_visuals() -> void:
	_static_main_dirty = true
	_static_halo_dirty = true
	_icon_meshes_dirty = true
	_dot_state_ver += 1


func _invalidate_static_main_only() -> void:
	_static_main_dirty = true


static func _get_sdf_ring_shader() -> Shader:
	if _sdf_ring_shader != null:
		return _sdf_ring_shader
	var sh := Shader.new()
	sh.code = (
		"shader_type canvas_item;\n"
		+ "uniform float u_min_w_px = 1.2;\n"
		+ "uniform float u_rel_w = 0.052;\n"
		+ "void fragment() {\n"
		+ "    bool is_filled = UV.x > 50.0;\n"
		+ "    vec2 p = is_filled ? vec2(UV.x - 100.0, UV.y) : UV;\n"
		+ "    float r_uv = length(p);\n"
		+ "    float uv_per_px = max(length(vec2(dFdx(p.x), dFdy(p.x))), 1e-6);\n"
		+ "    float r_px = 1.0 / uv_per_px;\n"
		+ "    float cov;\n"
		+ "    if (is_filled) {\n"
		+ "        float dist_px = (r_uv - 1.0) * r_px;\n"
		+ "        cov = 1.0 - smoothstep(-0.5, 0.5, dist_px);\n"
		+ "    } else {\n"
		+ "        float dist_px = abs(r_uv - 1.0) * r_px;\n"
		+ "        float half_w = max(u_min_w_px, u_rel_w * r_px) * 0.5;\n"
		+ "        cov = 1.0 - smoothstep(half_w - 0.5, half_w + 0.5, dist_px);\n"
		+ "    }\n"
		+ "    if (cov <= 0.001) {\n"
		+ "        discard;\n"
		+ "    }\n"
		+ "    COLOR = vec4(COLOR.rgb, COLOR.a * cov);\n"
		+ "}\n"
	)
	_sdf_ring_shader = sh
	return _sdf_ring_shader


func _sync_sky_shader() -> void:
	if _sky_bg == null or not (_sky_bg.material is ShaderMaterial):
		return
	var sm := _sky_bg.material as ShaderMaterial
	var vs: Vector2 = _sky_bg.size if _sky_bg.size.x > 1.0 and _sky_bg.size.y > 1.0 else size
	if vs.x <= 1.0 or vs.y <= 1.0:
		vs = Vector2(1920.0, 1080.0)
	sm.set_shader_parameter(&"u_center", _centre)
	sm.set_shader_parameter(&"u_scale", _scale)
	sm.set_shader_parameter(&"u_view_size", vs)
	sm.set_shader_parameter(&"u_reduced_motion", 1.0 if _is_reduced_motion() else 0.0)
	sm.set_shader_parameter(&"u_colourblind", 1.0 if colourblind else 0.0)
	sm.set_shader_parameter(&"u_gate_open", 1.0 if _gate_open else 0.0)


func _redraw_all() -> void:
	_update_world_transforms()
	_sync_sky_shader()
	queue_redraw()
	if _sky_bg != null:
		_sky_bg.queue_redraw()
	if _halo_layer != null:
		_halo_layer.queue_redraw()
	if _burst_layer != null:
		_burst_layer.queue_redraw()


## Returns the static cached procedural VFX textures (`edge_beam`, `soft_disc`), creating them once on demand.
static func procedural_vfx_textures() -> Dictionary:
	return {"edge_beam": _get_edge_beam_tex(), "soft_disc": _get_soft_disc_tex()}


static func _get_edge_beam_tex() -> ImageTexture:
	if _edge_beam_tex != null:
		return _edge_beam_tex
	var img := Image.create(4, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var v: float = (float(y) + 0.5) / 32.0
		var d: float = (v - 0.5) * 2.0
		var edge_taper: float = clampf((1.0 - absf(d)) * 4.0, 0.0, 1.0)
		var g: float = exp(-d * d * 4.2) * edge_taper
		var px_col := Color(1.0, 1.0, 1.0, g)
		for x in 4:
			img.set_pixel(x, y, px_col)
	_edge_beam_tex = ImageTexture.create_from_image(img)
	return _edge_beam_tex


static func _get_soft_disc_tex() -> ImageTexture:
	if _soft_disc_tex != null:
		return _soft_disc_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var dy: float = ((float(y) + 0.5) / 32.0) - 1.0
		for x in 64:
			var dx: float = ((float(x) + 0.5) / 32.0) - 1.0
			var r2: float = dx * dx + dy * dy
			var r: float = sqrt(r2)
			var a: float = 0.0 if r >= 1.0 else exp(-r2 * 4.5) * clampf((1.0 - r) * 5.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_soft_disc_tex = ImageTexture.create_from_image(img)
	return _soft_disc_tex


static func _draw_soft_segments(
	layer: Control, segs: PackedVector2Array, width: float, col: Color, with_caps: bool = true
) -> void:
	if segs.is_empty() or width <= 0.05 or col.a <= 0.002:
		return
	var beam_tex: ImageTexture = _get_edge_beam_tex()
	var disc_tex: ImageTexture = _get_soft_disc_tex() if with_caps else null
	var cull := Rect2(Vector2.ZERO, layer.size).grow(width + 8.0)
	var caps: Dictionary = {}
	var half_w: float = width * 0.5
	for i in range(0, segs.size(), 2):
		var a: Vector2 = segs[i]
		var b: Vector2 = segs[i + 1]
		if (
			(a.x < cull.position.x and b.x < cull.position.x)
			or (a.x > cull.end.x and b.x > cull.end.x)
			or (a.y < cull.position.y and b.y < cull.position.y)
			or (a.y > cull.end.y and b.y > cull.end.y)
		):
			continue
		var delta: Vector2 = b - a
		var seg_len: float = delta.length()
		if seg_len <= 0.25:
			continue
		var mid: Vector2 = (a + b) * 0.5
		layer.draw_set_transform(mid, delta.angle(), Vector2.ONE)
		layer.draw_texture_rect(beam_tex, Rect2(-seg_len * 0.5, -half_w, seg_len, width), false, col)
		if with_caps:
			caps[Vector2i(roundi(a.x * 2.0), roundi(a.y * 2.0))] = a
			caps[Vector2i(roundi(b.x * 2.0), roundi(b.y * 2.0))] = b
	layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if with_caps and disc_tex != null and not caps.is_empty():
		var cap_d: float = width * 1.05
		var cap_half: float = cap_d * 0.5
		var cap_col := Color(col.r, col.g, col.b, col.a * 0.78)
		for pt in caps.values():
			var p: Vector2 = pt as Vector2
			layer.draw_texture_rect(disc_tex, Rect2(p.x - cap_half, p.y - cap_half, cap_d, cap_d), false, cap_col)


static func _draw_round_caps(layer: Control, segs: PackedVector2Array, radius: float, col: Color) -> void:
	if segs.is_empty() or radius <= 0.5 or col.a <= 0.005:
		return
	var seen: Dictionary = {}
	for i in segs.size():
		var p: Vector2 = segs[i]
		var k := Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0))
		if seen.has(k):
			continue
		seen[k] = true
		layer.draw_circle(p, radius, col)


## Loads and caches the 60-halo JSON catalog at [param json_path] without preloading any textures.
func load_halo_catalog(json_path: String = HALO_CATALOG_PATH) -> Dictionary:
	if _halo_catalog_cache.has(json_path):
		_halo_catalog = _halo_catalog_cache[json_path] as Dictionary
		return _halo_catalog
	var parsed: Dictionary = {}
	if FileAccess.file_exists(json_path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if raw is Dictionary:
			parsed = raw as Dictionary
	_halo_catalog_cache[json_path] = parsed
	_halo_catalog = parsed
	return _halo_catalog


## Returns the active 60-halo catalog dictionary, loading [constant HALO_CATALOG_PATH] lazily if needed.
func halo_catalog() -> Dictionary:
	if _halo_catalog.is_empty():
		load_halo_catalog(HALO_CATALOG_PATH)
	return _halo_catalog


## Loads and caches display-only motif edge colors and circular arc centers from [param json_path].
func load_edge_styles(json_path: String = EDGE_STYLES_PATH) -> Dictionary:
	if _edge_styles_cache.has(json_path):
		return _edge_styles_cache[json_path] as Dictionary
	var parsed: Dictionary = {}
	if FileAccess.file_exists(json_path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if raw is Dictionary:
			parsed = raw as Dictionary
	_edge_styles_cache[json_path] = parsed
	return parsed


## Sets whether the Chaos Gate is open (updates ink-void well shader uniform & hides gate seals/lock pips).
func set_gate_open(open: bool) -> void:
	if _gate_open == open:
		return
	_gate_open = open
	_invalidate_static_visuals()
	_redraw_all()


## True when the Chaos Gate is currently open on the canvas.
func is_gate_open() -> bool:
	return _gate_open


## Number of Chaos Gate boundary-crossing edges precomputed for the loaded map (18 on v5).
func gate_crossing_edge_count() -> int:
	return _gate_crossing_edges.size()


## Clears the static lazy halo texture cache (useful for verifying viewport-culled lazy loading in tests).
static func clear_halo_texture_cache() -> void:
	_halo_tex_cache.clear()


## Number of halo textures currently loaded in the lazy texture cache.
static func loaded_halo_texture_count() -> int:
	return _halo_tex_cache.size()


func _get_halo_tex(path: String) -> Texture2D:
	if path == "":
		return null
	if _halo_tex_cache.has(path):
		return _halo_tex_cache[path] as Texture2D
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_halo_tex_cache[path] = tex
	return tex


## Classifies a notable [param node]'s primary mod stat and area into one of the 19 `notable_by_stat_family` keys.
func classify_notable_stat_family(node: Dictionary) -> String:
	var area: String = str(node.get("area", "exact"))
	var mods: Array = Array(node.get("mods", []))
	for raw_m in mods:
		if not (raw_m is Dictionary):
			continue
		var st: String = str((raw_m as Dictionary).get("stat", ""))
		if st == "":
			continue
		if _ATTACK_STATS.has(st):
			return str(_AREA_ATTACK_FAMILY.get(area, "attack_metal"))
		if _NOTABLE_STAT_FAMILY.has(st):
			return str(_NOTABLE_STAT_FAMILY[st])
	return ""


## Resolves the exact hand-painted PoE halo resource path for [param node] (or `""` for small/road nodes).
func resolve_node_halo_path(node: Dictionary) -> String:
	var cat: Dictionary = halo_catalog()
	if cat.is_empty():
		return ""
	var by_id: Dictionary = cat.get("by_node_id", {}) as Dictionary
	var nid_key: String = str(node.get("id", ""))
	if by_id.has(nid_key):
		return str(by_id[nid_key])
	var kind: String = str(node.get("kind", "small"))
	if kind != "notable":
		return ""
	var area: String = str(node.get("area", "exact"))
	if area.begins_with("border:"):
		var by_border: Dictionary = cat.get("by_border_area", {}) as Dictionary
		if by_border.has(area):
			return str(by_border[area])
		var parts: PackedStringArray = area.split(":")
		if parts.size() == 3:
			var rev_area: String = "border:%s:%s" % [parts[2], parts[1]]
			if by_border.has(rev_area):
				return str(by_border[rev_area])
	var fam: String = classify_notable_stat_family(node)
	var by_fam: Dictionary = cat.get("notable_by_stat_family", {}) as Dictionary
	if fam != "" and by_fam.has(fam):
		return str(by_fam[fam])
	var by_area: Dictionary = cat.get("by_area_fallback", {}) as Dictionary
	if by_area.has(area):
		return str(by_area[area])
	return str(by_area.get("exact", ""))


## Resolves the cluster-interior Mastery Group halo resource path for [param cluster_id] (or `""` if none).
func resolve_cluster_halo_path(cluster_id: int) -> String:
	var group_key: String = str(_sigil_group.get(cluster_id, ""))
	if group_key == "":
		return ""
	var by_group: Dictionary = halo_catalog().get("by_mastery_group", {}) as Dictionary
	return str(by_group.get(group_key, ""))


## Clears transient awakening bursts, edge pulses, and initial-state seed flags (call on Load / New Game).
func reset_vfx_state() -> void:
	_state_seeded = false
	_mastery_seeded = false
	_bursts.clear()
	_edge_pulses.clear()
	set_process(_needs_process())
	if _burst_layer != null:
		_burst_layer.queue_redraw()


## Number of currently playing transient awakening shockwaves (for tests).
func active_burst_count() -> int:
	return _bursts.size()


## Number of currently playing travelling molten-gold edge pulses (for tests).
func active_edge_pulse_count() -> int:
	return _edge_pulses.size()


## Triggers a PoE-style radial awakening shockwave and incoming molten-gold edge pulses on [param node_id].
func trigger_node_awakening(node_id: int) -> void:
	if not _index.has(node_id):
		return
	var idx: int = int(_index[node_id])
	_spawn_node_awakening_internal(idx, {})
	set_process(_needs_process())
	if _burst_layer != null:
		_burst_layer.queue_redraw()


## Triggers a grand double-ring Cluster Mastery awakening bloom centered on [param cluster_id].
func trigger_mastery_awakening(cluster_id: int) -> void:
	if not _sigil_group.has(cluster_id):
		return
	var center_w: Vector2 = _cluster_halo_pos(cluster_id)
	if center_w == Vector2.INF:
		return
	var is_rm: bool = _is_reduced_motion()
	var diam_w: float = float(_cluster_halo_diam.get(cluster_id, 5.2))
	_push_burst(
		{
			"world_pos": center_w,
			"elapsed": 0.0,
			"duration": 0.35 if is_rm else 0.95,
			"base_diam_w": diam_w * 0.65,
			"halo_path": resolve_cluster_halo_path(cluster_id),
			"double_ring": not is_rm,
			"reduced": is_rm,
		}
	)
	set_process(_needs_process())
	if _burst_layer != null:
		_burst_layer.queue_redraw()


func _spawn_node_awakening_internal(idx: int, seen_edges: Dictionary) -> void:
	var nid: int = _ids[idx]
	var k: String = str(_kind[idx])
	var is_rm: bool = _is_reduced_motion()
	var is_grand: bool = k in ["keystone", "start"]
	var dur: float = 0.35 if is_rm else (0.95 if is_grand else (0.72 if k == "notable" else 0.55))
	var base_d: float = _icon_d(nid, k)
	_push_burst(
		{
			"world_pos": _pos[idx],
			"elapsed": 0.0,
			"duration": dur,
			"base_diam_w": base_d,
			"halo_path": _node_halo_path[idx] if idx < _node_halo_path.size() else "",
			"double_ring": is_grand and not is_rm,
			"reduced": is_rm,
		}
	)
	if is_rm:
		return
	for raw_nb in _nbrs.get(nid, []):
		var nb: int = int(raw_nb)
		if not _open.has(nb) or not _index.has(nb):
			continue
		var ek: int = mini(nid, nb) * 100000 + maxi(nid, nb)
		if seen_edges.has(ek):
			continue
		seen_edges[ek] = true
		_push_edge_pulse({"from_w": _pos[int(_index[nb])], "to_w": _pos[idx], "elapsed": 0.0, "duration": 0.45})


func _push_burst(entry: Dictionary) -> void:
	if _bursts.size() >= MAX_BURSTS:
		_bursts.remove_at(0)
	_bursts.append(entry)


func _push_edge_pulse(entry: Dictionary) -> void:
	if _edge_pulses.size() >= MAX_EDGE_PULSES:
		_edge_pulses.remove_at(0)
	_edge_pulses.append(entry)


## Refreshes canvas accessibility chrome and redraws for the active [Loc].
func refresh_locale() -> void:
	accessibility_name = _t("ui.dao_do.the_ao_o_hover_a_mark_for_its_stats_search_f")
	queue_redraw()


func _ready() -> void:
	set_process(_needs_process())  # only search/mastery pulses animate


## Sets both reduced-motion and red-green colorblind flags and schedules a single redraw if changed.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	var cb_changed: bool = colourblind != colourblind_on
	var changed: bool = (reduced_motion != reduced_on) or cb_changed
	reduced_motion = reduced_on
	colourblind = colourblind_on
	if _is_reduced_motion():
		_edge_pulses.clear()
		for b in _bursts:
			b["reduced"] = true
			b["double_ring"] = false
			b["duration"] = minf(float(b.get("duration", 0.35)), 0.35)
	set_process(_needs_process())
	_sync_sky_shader()
	if cb_changed:
		_invalidate_edge_topology()
	if changed:
		_redraw_all()


## Sets red-green colorblind mode (Wood/Fire land swap).
func set_colourblind(on: bool) -> void:
	set_accessibility(reduced_motion, on)


func _is_reduced_motion() -> bool:
	return reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)


func _mastery_pulse_a() -> float:
	return 0.85 if _is_reduced_motion() else 0.42 + 0.55 * absf(sin(_pulse * PI))


func _has_pulsing_mastery() -> bool:
	if _mastery_remaining <= 0 or _mastery_unlocked.is_empty():
		return false
	for cid in _mastery_unlocked:
		if not _mastery_committed.has(cid) and not _mastery_planned.has(cid):
			return true
	return false


func _has_animated_halos() -> bool:
	return (not _open_halo_indices.is_empty()) or (not _mastery_committed.is_empty())


func _has_active_vfx() -> bool:
	return (not _bursts.is_empty()) or (not _edge_pulses.is_empty())


func _needs_tree_pulse() -> bool:
	return (
		not _is_reduced_motion()
		and (not _matches.is_empty() or (_has_pulsing_mastery() and (_mastery_mode or show_mastery_sigils)))
	)


func _needs_process() -> bool:
	if _has_active_vfx():
		return true
	if _is_reduced_motion():
		return false
	if _needs_tree_pulse():
		return true
	return is_visible_in_tree() and _has_animated_halos()


## Loads the map from [param tree] (static data).
func setup(tree: DaoDoTree) -> void:
	for a in [
		_ids,
		_pos,
		_kind,
		_area,
		_cluster,
		_gated,
		_is_cap,
		_node_halo_path,
		_open_halo_indices,
		_index,
		_nbrs,
		_fam_of_cluster,
		_lit_clusters,
		_edges,
		_edge_ids,
		_edge_motif_col,
		_edge_motif_hex,
		_edge_arc_pts,
		_edge_mid_w,
		_edge_dir_w,
		_gate_crossing_edges
	]:
		a.clear()
	reset_vfx_state()
	halo_catalog()
	var estyles: Dictionary = load_edge_styles(EDGE_STYLES_PATH)
	var style_colors: Dictionary = estyles.get("colors", {}) as Dictionary
	var style_arcs: Dictionary = estyles.get("arcs", {}) as Dictionary
	var ids: Array = tree.nodes.keys()
	ids.sort()
	var counts: Dictionary = {}  # far-zoom dots' colour: dominant stat family per cluster
	for raw_id in ids:
		var id: int = int(raw_id)
		var nd: Dictionary = tree.nodes[raw_id]
		var k: String = str(nd.get("kind", "small"))
		var cl: int = int(nd.get("cluster", -1))
		_index[id] = _ids.size()
		_ids.append(id)
		_pos.append(Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0))))
		_kind.append(k)
		_area.append(str(nd.get("area", "exact")))
		_cluster.append(cl)
		_gated.append(1 if bool(nd.get("gated", false)) else 0)
		_is_cap.append(1 if (int(nd.get("cap", 0)) > 0 or k == "capability") else 0)
		_node_halo_path.append(resolve_node_halo_path(nd))
		_nbrs[id] = tree.neighbors(id)
		if cl >= 0 and k != "road":
			var bucket: Dictionary = counts.get(cl, {})
			for m in Array(nd.get("mods", [])):
				var f: String = _family_of(str(m.get("stat", "")))
				bucket[f] = int(bucket.get(f, 0)) + 1
			counts[cl] = bucket
	for cl in counts:
		var best: String = ""
		for f in counts[cl]:
			if best == "" or int(counts[cl][f]) > int(counts[cl][best]):
				best = str(f)
		if best != "":
			_fam_of_cluster[cl] = best
	for raw_id in ids:
		var id: int = int(raw_id)
		for nb in _nbrs[id]:
			var nbi: int = int(nb)
			if nbi > id and _index.has(nbi):
				var idx_a: int = int(_index[id])
				var idx_b: int = int(_index[nbi])
				var pa: Vector2 = _pos[idx_a]
				var pb: Vector2 = _pos[idx_b]
				var ei: int = _edge_mid_w.size()
				_edges.append(pa)
				_edges.append(pb)
				_edge_ids.append(id)
				_edge_ids.append(nbi)
				var ek_str: String = "%d:%d" % [id, nbi]
				if style_colors.has(ek_str):
					var hex_s: String = str(style_colors[ek_str])
					_edge_motif_hex.append(hex_s)
					_edge_motif_col.append(Color.from_string(hex_s, Color(0.0, 0.0, 0.0, 0.0)))
				else:
					_edge_motif_hex.append("")
					_edge_motif_col.append(Color(0.0, 0.0, 0.0, 0.0))
				var arc_pts: Variant = null
				var mid_w: Vector2 = (pa + pb) * 0.5
				var delta_ab: Vector2 = pb - pa
				var dir_w: Vector2 = delta_ab.normalized() if delta_ab.length_squared() > 1e-8 else Vector2.RIGHT
				if style_arcs.has(ek_str):
					var av: Variant = style_arcs[ek_str]
					if av is Array and (av as Array).size() >= 2:
						var c := Vector2(float((av as Array)[0]), float((av as Array)[1]))
						var va: Vector2 = pa - c
						var vb: Vector2 = pb - c
						var ra: float = va.length()
						var rb: float = vb.length()
						if ra >= 0.25 and ra <= 500.0 and absf(ra - rb) < 0.08:
							var t1: float = atan2(va.y, va.x)
							var t2: float = atan2(vb.y, vb.x)
							var dt: float = wrapf(t2 - t1, -PI, PI)
							if absf(dt) > 0.015:
								var steps: int = clampi(int(ceil(absf(dt) * ra / 0.35)), 3, 12)
								var pts := PackedVector2Array()
								pts.resize(steps + 1)
								pts[0] = pa
								pts[steps] = pb
								for s in range(1, steps):
									var frac: float = float(s) / float(steps)
									var ang: float = t1 + dt * frac
									var rad: float = lerpf(ra, rb, frac)
									pts[s] = c + Vector2(cos(ang), sin(ang)) * rad
								arc_pts = pts
								var mid_ang: float = t1 + dt * 0.5
								var mid_r: float = (ra + rb) * 0.5
								mid_w = c + Vector2(cos(mid_ang), sin(mid_ang)) * mid_r
								var sign_dt: float = 1.0 if dt >= 0.0 else -1.0
								dir_w = Vector2(-sin(mid_ang), cos(mid_ang)) * sign_dt
				_edge_arc_pts.append(arc_pts)
				_edge_mid_w.append(mid_w)
				_edge_dir_w.append(dir_w)
				if _gated[idx_a] != _gated[idx_b]:
					_gate_crossing_edges.append(ei)
	if not _pos.is_empty():
		var r := Rect2(_pos[0], Vector2.ZERO)
		for p in _pos:
			r = r.expand(p)
		_bounds = r
	_build_spatial_grid()
	_rebuild_icon_buckets()
	_build_cluster_index(tree)
	_invalidate_edge_topology()
	if show_mastery_sigils:
		ensure_mastery_sigils()
	_fitted = false
	fit()


## Loads the icon sheet index [param json_path] (assets/icons/dao_do/game/icons.json) and its sheets, mipmapped so the
## icons stay smooth at every zoom. Returns the number of nodes with an icon.
func load_icons(json_path: String) -> int:
	_icon.clear()
	_sheets.clear()
	if not FileAccess.file_exists(json_path):
		return 0
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (d is Dictionary):
		return 0
	var dir: String = json_path.get_base_dir()
	for sh in Array(d.get("sheets", [])):
		var sheet_path: String = dir.path_join(str(sh[0]))
		var tex: Texture2D = load(sheet_path) if ResourceLoader.exists(sheet_path) else null
		if tex != null:
			var img: Image = tex.get_image()
			if img != null and not img.has_mipmaps():
				if img.is_compressed():
					img.decompress()
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
		_sheets.append(tex)
	_hole = d.get("hole", {})
	var atlas: Dictionary = d.get("atlas", {})
	var n: int = 0
	for nid in d.get("n", {}):
		var e: Array = d.n[nid]
		var a: Array = atlas.get(str(e[0]), [])
		if a.size() < 4:
			continue
		var frame_k: String = str(e[1])
		var nid_i: int = int(nid)
		_icon[nid_i] = [
			int(a[0]),
			Rect2(float(a[1]), float(a[2]), float(a[3]), float(a[3])),
			frame_k,
			Color.from_string(str(e[2]), Color.WHITE)
		]
		if frame_k == "capability" and _index.has(nid_i):
			var cap_idx: int = int(_index[nid_i])
			if cap_idx >= 0 and cap_idx < _is_cap.size():
				_is_cap[cap_idx] = 1
		n += 1
	_rebuild_icon_buckets()
	_invalidate_static_visuals()
	_redraw_all()
	return n


func _build_spatial_grid() -> void:
	_spatial_grid.clear()
	_spatial_cell_icon_counts.clear()
	var tmp: Dictionary = {}
	for i in _ids.size():
		var p: Vector2 = _pos[i]
		var cell := Vector2i(int(floor(p.x * SPATIAL_CELL_INV)), int(floor(p.y * SPATIAL_CELL_INV)))
		if not tmp.has(cell):
			tmp[cell] = []
		(tmp[cell] as Array).append(i)
	for cell in tmp:
		_spatial_grid[cell] = PackedInt32Array(tmp[cell] as Array)
	var max_d: float = 0.68
	for v in icon_d.values():
		max_d = maxf(max_d, float(v))
	_max_icon_half_w = (max_d / VISUAL_SPREAD) * 0.5


func _rebuild_icon_buckets() -> void:
	_sheet_node_buckets.clear()
	_spatial_cell_icon_counts.clear()
	_node_has_valid_icon.resize(_ids.size())
	_node_has_valid_icon.fill(0)
	_icon_node_count = 0
	if _sheets.is_empty() or _icon.is_empty() or _ids.is_empty():
		return
	var tmp_sheets: Array = []
	tmp_sheets.resize(_sheets.size())
	for s in _sheets.size():
		tmp_sheets[s] = []
	for i in _ids.size():
		var id: int = _ids[i]
		if not _icon.has(id):
			continue
		var sidx: int = int(_icon[id][0])
		if sidx >= 0 and sidx < _sheets.size() and _sheets[sidx] != null:
			(tmp_sheets[sidx] as Array).append(i)
			_node_has_valid_icon[i] = 1
			_icon_node_count += 1
	for s in _sheets.size():
		_sheet_node_buckets.append(PackedInt32Array(tmp_sheets[s] as Array))
	for cell in _spatial_grid:
		var arr: PackedInt32Array = _spatial_grid[cell] as PackedInt32Array
		var ic_cnt: int = 0
		for idx in arr:
			if _node_has_valid_icon[idx] == 1:
				ic_cnt += 1
		_spatial_cell_icon_counts[cell] = ic_cnt


## The number of nodes loaded.
func node_count() -> int:
	return _ids.size()


## The family of cluster [param cl] ("" when none), for tests.
func family_of_cluster(cl: int) -> String:
	return str(_fam_of_cluster.get(cl, ""))


## Sets the player's state: [param open], [param frontier] and [param planned] node ids.
func set_state(open: Array, frontier: Array, planned: Array) -> void:
	var prev_open: Dictionary = _open
	var was_seeded: bool = _state_seeded
	_open = _set_of(open)
	_frontier = _set_of(frontier)
	_planned = _set_of(planned)
	_rebuild_lit_halo_caches()
	if was_seeded and not prev_open.is_empty():
		var newly_opened: Array[int] = []
		for raw_id in open:
			var nid: int = int(raw_id)
			if not prev_open.has(nid) and _index.has(nid):
				newly_opened.append(nid)
		if not newly_opened.is_empty():
			var seen_edges: Dictionary = {}
			var to_fire: Array[int] = newly_opened
			if to_fire.size() > 12:
				var major: Array[int] = []
				var minor: Array[int] = []
				for nid in to_fire:
					var k: String = str(_kind[int(_index[nid])])
					if k in ["keystone", "start", "notable"]:
						major.append(nid)
					else:
						minor.append(nid)
				to_fire = major + minor.slice(0, maxi(0, 12 - major.size()))
			for nid in to_fire:
				_spawn_node_awakening_internal(int(_index[nid]), seen_edges)
	_state_seeded = true
	_invalidate_edge_topology()
	set_process(_needs_process())
	_redraw_all()


func _rebuild_lit_halo_caches() -> void:
	_open_halo_indices.clear()
	_lit_clusters.clear()
	for raw_id in _open:
		var nid: int = int(raw_id)
		if not _index.has(nid):
			continue
		var idx: int = int(_index[nid])
		if idx < _node_halo_path.size() and _node_halo_path[idx] != "":
			_open_halo_indices.append(idx)
		if str(_kind[idx]) == "notable":
			var cid: int = int(_node_cluster.get(nid, -1))
			if cid >= 0:
				_lit_clusters[cid] = true
	for raw_cid in _mastery_committed:
		var cid2: int = int(raw_cid)
		if _sigil_group.has(cid2):
			_lit_clusters[cid2] = true


## Marks the search matches (pulsing rings; still rings under reduced motion).
func set_matches(ids: Array) -> void:
	_matches = _set_of(ids)
	set_process(_needs_process())
	queue_redraw()


## Sets Cluster Mastery state on the canvas:
## [param unlocked] cluster IDs with an allocated (or pending) notable,
## [param committed] `{cluster_id -> mastery_id}`, [param planned] `{cluster_id -> mastery_id}`,
## and [param remaining_points] unspent Mastery points after staged picks.
func set_mastery_state(unlocked: Array, committed: Dictionary, planned: Dictionary, remaining_points: int = 0) -> void:
	var prev_committed: Dictionary = _mastery_committed
	var was_seeded: bool = _mastery_seeded
	_mastery_unlocked = _set_of(unlocked)
	_mastery_committed = _parse_mastery_map(committed)
	_mastery_planned = _parse_mastery_map(planned)
	_mastery_remaining = maxi(0, remaining_points)
	_rebuild_lit_halo_caches()
	if was_seeded:
		for raw_cid in _mastery_committed:
			var cid: int = int(raw_cid)
			if not prev_committed.has(cid):
				trigger_mastery_awakening(cid)
	_mastery_seeded = true
	if _mastery_mode:
		_invalidate_static_visuals()
	else:
		_invalidate_static_main_only()
	set_process(_needs_process())
	_redraw_all()


static func _parse_mastery_map(src: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in src:
		var ks: String = str(k)
		var v: String = str(src[k]).strip_edges()
		if ks.is_valid_int() and v != "":
			out[ks.to_int()] = v
	return out


## Highlights [param cluster_id]'s Mastery sigil or cluster (-1 for none).
func select_mastery(cluster_id: int) -> void:
	if _sel_mastery == cluster_id:
		return
	_sel_mastery = cluster_id
	if _mastery_mode or show_mastery_sigils:
		_invalidate_static_visuals()
	queue_redraw()


## Enables or disables interactive Cluster Mastery Mode on the canvas.
func set_mastery_mode(on: bool) -> void:
	if _mastery_mode == on:
		return
	_mastery_mode = on
	_route.clear()
	_hover = -1
	_hover_mastery = -1
	if not _mastery_mode:
		_sel_mastery = -1
	_invalidate_edge_topology()
	set_process(_needs_process())
	_redraw_all()


## True while interactive Cluster Mastery Mode is active on the canvas.
func is_mastery_mode() -> bool:
	return _mastery_mode


## Cluster ID for [param node_id] if it belongs to a valid non-keystone Mastery cluster, or -1.
func node_cluster_id(node_id: int) -> int:
	return int(_node_cluster.get(node_id, -1))


## Screen-space anchor for [param cluster_id]: first notable if present, else centroid of member nodes.
func cluster_screen_anchor(cluster_id: int) -> Vector2:
	for idx in _sigil_notables.get(cluster_id, PackedInt32Array()) as PackedInt32Array:
		if idx >= 0 and idx < _pos.size():
			return to_screen(_pos[idx])
	var sum := Vector2.ZERO
	var n: int = 0
	for idx in _sigil_members.get(cluster_id, PackedInt32Array()) as PackedInt32Array:
		if idx >= 0 and idx < _pos.size():
			sum += _pos[idx]
			n += 1
	return to_screen(sum / float(n)) if n > 0 else size * 0.5


## Lazily computes archived floating Cluster Mastery sigil anchors when requested.
func ensure_mastery_sigils() -> void:
	if _sigils_built or _tree_ref == null or _pos.is_empty():
		return
	_build_mastery_sigils(_tree_ref)
	_sigils_built = true


## Total number of precomputed non-keystone Cluster Mastery sigil anchors (863 on v5 map).
func mastery_sigil_count() -> int:
	ensure_mastery_sigils()
	return _sigil_cids.size()


## All non-keystone cluster IDs that have a Mastery sigil anchor, sorted ascending.
func mastery_sigil_clusters() -> PackedInt32Array:
	ensure_mastery_sigils()
	return _sigil_cids


## World-space position of [param cluster_id]'s Mastery sigil anchor, or [constant Vector2.INF] if none.
func mastery_sigil_world_pos(cluster_id: int) -> Vector2:
	ensure_mastery_sigils()
	return _sigil_pos[int(_sigil_index[cluster_id])] if _sigil_index.has(cluster_id) else Vector2.INF


## Screen-space position of [param cluster_id]'s Mastery sigil anchor, or [constant Vector2.ZERO] if none.
func mastery_sigil_screen_pos(cluster_id: int) -> Vector2:
	ensure_mastery_sigils()
	return to_screen(_sigil_pos[int(_sigil_index[cluster_id])]) if _sigil_index.has(cluster_id) else Vector2.ZERO


## Mastery group ID for [param cluster_id], or `""` if none.
func mastery_sigil_group(cluster_id: int) -> String:
	return str(_sigil_group.get(cluster_id, ""))


## Cached `_pos` indices of all member nodes in [param cluster_id], or an empty array if none.
func mastery_sigil_member_indices(cluster_id: int) -> PackedInt32Array:
	return _sigil_members.get(cluster_id, PackedInt32Array()) as PackedInt32Array


## Cached `_pos` indices of notable nodes in [param cluster_id], or an empty array if none.
func mastery_sigil_notable_indices(cluster_id: int) -> PackedInt32Array:
	return _sigil_notables.get(cluster_id, PackedInt32Array()) as PackedInt32Array


## Clears the static precomputed sigil layout cache (useful for cold-solve tests).
static func clear_sigil_layout_cache() -> void:
	_sigil_layout_cache.clear()


## Accent colour for Mastery [param group_id], respecting red-green colorblind mode.
func mastery_accent_colour(group_id: String, fallback_hex: String = "#E9C46A") -> Color:
	if colourblind and CB_MASTERY_ACCENTS.has(group_id):
		return Color.from_string(str(CB_MASTERY_ACCENTS[group_id]), Color("#E69F00"))
	return Color.from_string(str(MASTERY_GROUP_ACCENTS.get(group_id, fallback_hex)), Color("#E9C46A"))


## The Cluster Mastery sigil under screen point [param p], or -1 (returns -1 when archived floating sigils are disabled).
func mastery_sigil_at(p: Vector2, slop: float = 10.0) -> int:
	if not show_mastery_sigils:
		return -1
	ensure_mastery_sigils()
	if _sigil_cids.is_empty():
		return -1
	var w: Vector2 = to_world(p)
	var r: float = maxf(slop / maxf(_scale, 1e-6), SIGIL_HIT_RADIUS_WORLD)
	var r_sq: float = r * r
	var best: int = -1
	var best_d: float = INF
	var show_locked: bool = _scale >= icons_from * 0.75
	var show_unlocked: bool = _scale >= icons_from * 0.45
	for i in _sigil_cids.size():
		var cid: int = _sigil_cids[i]
		if (
			not (_mastery_committed.has(cid) or _mastery_planned.has(cid))
			and not (_mastery_unlocked.has(cid) and show_unlocked)
			and not show_locked
		):
			continue
		var d: float = _sigil_pos[i].distance_squared_to(w)
		if d <= r_sq and d < best_d:
			best_d = d
			best = cid
	return best


## Draws [param ids] as the hovered route preview.
func set_route(ids: Array) -> void:
	var next_route: Dictionary = _set_of(ids)
	if next_route == _route:
		return
	_route = next_route
	_invalidate_edge_topology()
	queue_redraw()
	if _halo_layer != null:
		_halo_layer.queue_redraw()


## Selects [param id] (-1 for none).
func select(id: int) -> void:
	_sel = id
	queue_redraw()


## The whole tree in view.
func fit() -> void:
	_centre = _bounds.get_center()
	if _bounds.size == Vector2.ZERO or size == Vector2.ZERO:
		return
	_scale = minf(size.x / _bounds.size.x, size.y / _bounds.size.y) * 0.95
	_fitted = true
	_redraw_all()


## Centres on node [param id] at at least [param min_scale] px per unit.
func centre_on(id: int, min_scale: float = 18.0) -> void:
	if not _index.has(id):
		return
	_centre = _pos[_index[id]]
	_scale = maxf(_scale, min_scale)
	_fitted = true
	_redraw_all()


## Centres on the middle of [param ids] at [param at_scale] px per unit (at the first layout when not laid out yet).
func centre_on_set(ids: Array, at_scale: float = 18.0) -> void:
	if size == Vector2.ZERO:
		_pending_centre = [ids.duplicate(), at_scale]
		return
	var sum := Vector2.ZERO
	var n: int = 0
	for id in ids:
		if _index.has(int(id)):
			sum += _pos[_index[int(id)]]
			n += 1
	if n > 0:
		_centre = sum / float(n)
		_scale = at_scale
		_fitted = true
		_redraw_all()


## Zooms by [param f] about [param at] (a screen point; the centre when INF).
func zoom_by(f: float, at: Vector2 = Vector2.INF) -> void:
	var p: Vector2 = size * 0.5 if at == Vector2.INF else at
	var before: Vector2 = to_world(p)
	_scale = clampf(_scale * f, 0.5, 180.0)
	_centre += before - to_world(p)
	_redraw_all()


## Pans by [param d] screen pixels.
func pan(d: Vector2) -> void:
	_centre -= d / _scale
	_redraw_all()


## The px per map unit.
func scale_px() -> float:
	return _scale


## For the minimap (DaoDoMinimap): every mark's map position.
func node_positions() -> PackedVector2Array:
	return _pos


## World-space bounding rectangle covering all nodes in the Đạo Đồ graph.
func world_bounds() -> Rect2:
	return _bounds


## Currently visible world-space viewport rectangle based on canvas size, centre, and zoom scale.
func view_world_rect() -> Rect2:
	return Rect2(to_world(Vector2.ZERO), size / maxf(_scale, 1e-6))


## Compact camera-state key (`centre.x, centre.y, scale, 0`) used for draw-cache invalidation.
func view_key() -> Vector4:
	return Vector4(_centre.x, _centre.y, _scale, 0.0)


## Number of opened marks currently displayed on the canvas.
func open_count() -> int:
	return _open.size()


## Number of planned marks currently staged on the canvas.
func planned_count() -> int:
	return _planned.size()


## World-space positions of all opened marks (for minimap and test assertions).
func open_positions() -> Array:
	return _open.keys().filter(func(id): return _index.has(int(id))).map(func(id): return _pos[_index[int(id)]])


## World-space positions of all planned marks (for minimap and test assertions).
func planned_positions() -> Array:
	return _planned.keys().filter(func(id): return _index.has(int(id))).map(func(id): return _pos[_index[int(id)]])


## Moves the view's centre to map point [param w] (the minimap's click or drag), keeping the zoom.
func centre_at(w: Vector2) -> void:
	_centre = w
	_fitted = true
	_redraw_all()


## Converts a world-space point [param w] to canvas screen coordinates.
func to_screen(w: Vector2) -> Vector2:
	return (w - _centre) * _scale + size * 0.5


## Converts a canvas screen point [param s] to world-space coordinates.
func to_world(s: Vector2) -> Vector2:
	return (s - size * 0.5) / _scale + _centre


## The screen position of node [param id] (for the hover card).
func screen_pos_of(id: int) -> Vector2:
	return to_screen(_pos[_index[id]]) if _index.has(id) else Vector2.ZERO


## Node [param id]'s framed icon at its full sheet size, for the hover card. null without an icon.
func icon_texture(id: int) -> Texture2D:
	if not _icon.has(id) or int(_icon[id][0]) >= _sheets.size() or _sheets[int(_icon[id][0])] == null:
		return null
	var t := AtlasTexture.new()
	t.atlas = _sheets[int(_icon[id][0])]
	t.region = _icon[id][1]
	return t


## The node under screen point [param p] (within its icon, or [param slop] px of its dot), or -1.
func node_at(p: Vector2, slop: float = 7.0) -> int:
	if _ids.is_empty():
		return -1
	var w: Vector2 = to_world(p)
	var icons_on: bool = _scale >= icons_from and not _sheets.is_empty()
	var slop_w: float = slop / maxf(_scale, 1e-6)
	var max_r: float = maxf(slop_w, _max_icon_half_w if icons_on else 0.0)
	var gx0: int = int(floor((w.x - max_r) * SPATIAL_CELL_INV))
	var gx1: int = int(floor((w.x + max_r) * SPATIAL_CELL_INV))
	var gy0: int = int(floor((w.y - max_r) * SPATIAL_CELL_INV))
	var gy1: int = int(floor((w.y + max_r) * SPATIAL_CELL_INV))
	var best: int = -1
	var best_idx: int = _ids.size()
	var best_d: float = INF
	if (gx1 - gx0 + 1) * (gy1 - gy0 + 1) > 400:
		for i in _ids.size():
			var r: float = maxf(slop_w, _icon_d(_ids[i], _kind[i]) * 0.5 if icons_on else 0.0)
			var d: float = _pos[i].distance_squared_to(w)
			if d <= r * r and d < best_d:
				best_d = d
				best = _ids[i]
		return best
	for gx in range(gx0, gx1 + 1):
		for gy in range(gy0, gy1 + 1):
			var cell := Vector2i(gx, gy)
			if not _spatial_grid.has(cell):
				continue
			var bucket: PackedInt32Array = _spatial_grid[cell] as PackedInt32Array
			for i in bucket:
				var nid: int = _ids[i]
				var r: float = maxf(slop_w, _icon_d(nid, _kind[i]) * 0.5 if icons_on else 0.0)
				var d: float = _pos[i].distance_squared_to(w)
				if d <= r * r and (d < best_d or (d == best_d and i < best_idx)):
					best_d = d
					best_idx = i
					best = nid
	return best


func _count_visible_nodes(view: Rect2, icons_on: bool) -> Vector2i:
	if _ids.is_empty():
		return Vector2i.ZERO
	if (
		view.position.x <= _bounds.position.x
		and view.end.x > _bounds.end.x
		and view.position.y <= _bounds.position.y
		and view.end.y > _bounds.end.y
	):
		return Vector2i(_ids.size(), _icon_node_count if icons_on else 0)
	var gx0: int = int(floor(view.position.x * SPATIAL_CELL_INV))
	var gx1: int = int(floor(view.end.x * SPATIAL_CELL_INV))
	var gy0: int = int(floor(view.position.y * SPATIAL_CELL_INV))
	var gy1: int = int(floor(view.end.y * SPATIAL_CELL_INV))
	var n_cnt: int = 0
	var ic_cnt: int = 0
	if (gx1 - gx0 + 1) * (gy1 - gy0 + 1) > _spatial_grid.size() * 2:
		for cell in _spatial_grid:
			var c := cell as Vector2i
			if c.x < gx0 or c.x > gx1 or c.y < gy0 or c.y > gy1:
				continue
			var arr: PackedInt32Array = _spatial_grid[cell] as PackedInt32Array
			if c.x > gx0 and c.x < gx1 and c.y > gy0 and c.y < gy1:
				n_cnt += arr.size()
				if icons_on:
					ic_cnt += int(_spatial_cell_icon_counts.get(cell, 0))
			else:
				for idx in arr:
					if view.has_point(_pos[idx]):
						n_cnt += 1
						if icons_on and _node_has_valid_icon[idx] == 1:
							ic_cnt += 1
		return Vector2i(n_cnt, ic_cnt)
	for gx in range(gx0, gx1 + 1):
		var interior_x: bool = gx > gx0 and gx < gx1
		for gy in range(gy0, gy1 + 1):
			var cell := Vector2i(gx, gy)
			if not _spatial_grid.has(cell):
				continue
			var arr: PackedInt32Array = _spatial_grid[cell] as PackedInt32Array
			if interior_x and gy > gy0 and gy < gy1:
				n_cnt += arr.size()
				if icons_on:
					ic_cnt += int(_spatial_cell_icon_counts.get(cell, 0))
			else:
				for idx in arr:
					if view.has_point(_pos[idx]):
						n_cnt += 1
						if icons_on and _node_has_valid_icon[idx] == 1:
							ic_cnt += 1
	return Vector2i(n_cnt, ic_cnt)


func _process(delta: float) -> void:
	var is_rm: bool = _is_reduced_motion()
	var vis: bool = is_visible_in_tree()
	var had_vfx: bool = _has_active_vfx()
	if had_vfx:
		var bi: int = _bursts.size() - 1
		while bi >= 0:
			var b: Dictionary = _bursts[bi]
			var el: float = float(b["elapsed"]) + delta
			if el >= float(b["duration"]):
				_bursts.remove_at(bi)
			else:
				b["elapsed"] = el
			bi -= 1
		var pi: int = _edge_pulses.size() - 1
		while pi >= 0:
			var ep: Dictionary = _edge_pulses[pi]
			var el2: float = float(ep["elapsed"]) + delta
			if el2 >= float(ep["duration"]):
				_edge_pulses.remove_at(pi)
			else:
				ep["elapsed"] = el2
			pi -= 1
		if vis and _burst_layer != null:
			_burst_layer.queue_redraw()
	if not is_rm:
		_anim_time += delta
		if vis:
			if _needs_tree_pulse():
				_pulse = fmod(_pulse + delta, 1.0)
				queue_redraw()
			if _has_animated_halos() and _halo_layer != null:
				_halo_layer.queue_redraw()
	if not _needs_process():
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_static_canvas_items()
		return
	if what == NOTIFICATION_RESIZED:
		_update_world_transforms(true)
		if not _pending_centre.is_empty() and size != Vector2.ZERO:
			var pc: Array = _pending_centre
			_pending_centre = []
			centre_on_set(pc[0], pc[1])
		elif not _fitted:
			fit()
		else:
			_redraw_all()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		set_process(_needs_process())
		if is_visible_in_tree():
			_redraw_all()
	elif what == NOTIFICATION_MOUSE_EXIT:
		var need_redraw: bool = _hover != -1 or _hover_mastery != -1
		var prev_hm: int = _hover_mastery
		_hover = -1
		if _hover_mastery != -1:
			_hover_mastery = -1
			if _mastery_mode or show_mastery_sigils:
				_invalidate_static_visuals()
			mastery_hovered.emit(-1, Vector2.ZERO)
		if need_redraw or prev_hm != -1:
			_redraw_all()
		hovered.emit(-1, Vector2.ZERO)


func _append_edge_world_segs(edge_idx: int, dst: Array) -> void:
	var arc_pts: Variant = _edge_arc_pts[edge_idx] if edge_idx < _edge_arc_pts.size() else null
	if arc_pts != null:
		var pts := arc_pts as PackedVector2Array
		var count: int = pts.size()
		if count >= 2:
			var prev: Vector2 = pts[0]
			for k in range(1, count):
				var cur: Vector2 = pts[k]
				dst.append(prev)
				dst.append(cur)
				prev = cur
			return
	var i2: int = edge_idx * 2
	dst.append(_edges[i2])
	dst.append(_edges[i2 + 1])


static func _dedupe_world_caps(segs: PackedVector2Array) -> PackedVector2Array:
	if segs.is_empty():
		return PackedVector2Array()
	var seen: Dictionary = {}
	var out: Array = []
	for i in segs.size():
		var p: Vector2 = segs[i]
		var k := Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))
		if seen.has(k):
			continue
		seen[k] = true
		out.append(p)
	return PackedVector2Array(out)


func _ensure_edge_topology() -> void:
	if not _edge_topo_dirty and _cached_edge_cb == colourblind:
		return
	_edge_topo_dirty = false
	_cached_edge_cb = colourblind
	_edge_topo_ver += 1
	var base_arr: Array = []
	var motif_arrs: Dictionary = {}  # hk -> Array[Vector2]
	var motif_cols: Dictionary = {}  # hk -> Color
	var frontier_arr: Array = []
	var route_arr: Array = []
	var plan_arr: Array = []
	var gold_arr: Array = []
	for i in range(0, _edges.size(), 2):
		var ei: int = i >> 1
		var ia: int = _edge_ids[i]
		var ib: int = _edge_ids[i + 1]
		var oa: bool = _open.has(ia)
		var ob: bool = _open.has(ib)
		if oa and ob:
			_append_edge_world_segs(ei, gold_arr)
		elif (_planned.has(ia) or oa) and (_planned.has(ib) or ob):
			_append_edge_world_segs(ei, plan_arr)
		elif (
			(_route.has(ia) or _route.has(ib))
			and (_route.has(ia) or oa or _planned.has(ia))
			and (_route.has(ib) or ob or _planned.has(ib))
		):
			_append_edge_world_segs(ei, route_arr)
		elif (oa and _frontier.has(ib)) or (ob and _frontier.has(ia)):
			_append_edge_world_segs(ei, frontier_arr)
		elif ei < _edge_motif_hex.size() and _edge_motif_hex[ei] != "":
			var hk: String = _edge_motif_hex[ei]
			var bucket: Array
			if motif_arrs.has(hk):
				bucket = motif_arrs[hk] as Array
			else:
				bucket = []
				motif_arrs[hk] = bucket
				motif_cols[hk] = _edge_motif_col[ei]
			_append_edge_world_segs(ei, bucket)
		else:
			_append_edge_world_segs(ei, base_arr)
	_w_base_segs = PackedVector2Array(base_arr)
	_w_frontier_segs = PackedVector2Array(frontier_arr)
	_w_route_segs = PackedVector2Array(route_arr)
	_w_plan_segs = PackedVector2Array(plan_arr)
	_w_gold_segs = PackedVector2Array(gold_arr)
	_w_route_caps = _dedupe_world_caps(_w_route_segs)
	_w_plan_caps = _dedupe_world_caps(_w_plan_segs)
	_w_gold_caps = _dedupe_world_caps(_w_gold_segs)

	_w_motif_cols.clear()
	_w_motif_segs.clear()
	var total_m_segs: int = 0
	for hk in motif_arrs:
		var m_segs := PackedVector2Array(motif_arrs[hk] as Array)
		if m_segs.is_empty():
			continue
		var mc: Color = _motif_colour_for(motif_cols[hk] as Color)
		_w_motif_cols.append(mc)
		_w_motif_segs.append(m_segs)
		total_m_segs += m_segs.size() >> 1

	_w_motif_flat_a.resize(total_m_segs)
	_w_motif_flat_b.resize(total_m_segs)
	_w_motif_flat_n.resize(total_m_segs)
	_w_motif_flat_c.resize(total_m_segs)
	var out_s: int = 0
	for bi in _w_motif_segs.size():
		var m_segs: PackedVector2Array = _w_motif_segs[bi] as PackedVector2Array
		var mc: Color = _w_motif_cols[bi]
		for si in range(0, m_segs.size(), 2):
			var a: Vector2 = m_segs[si]
			var b: Vector2 = m_segs[si + 1]
			var delta: Vector2 = b - a
			var slen: float = delta.length()
			if slen <= 1e-5:
				continue
			var inv_l: float = 1.0 / slen
			_w_motif_flat_a[out_s] = a
			_w_motif_flat_b[out_s] = b
			_w_motif_flat_n[out_s] = Vector2(-delta.y * inv_l, delta.x * inv_l)
			_w_motif_flat_c[out_s] = mc
			out_s += 1
	if out_s < total_m_segs:
		_w_motif_flat_a.resize(out_s)
		_w_motif_flat_b.resize(out_s)
		_w_motif_flat_n.resize(out_s)
		_w_motif_flat_c.resize(out_s)
	_cached_motif_beam_mesh = null
	_cached_motif_beam_key = Vector3(-1.0, -1.0, -1.0)


func _append_edge_screen_segs(edge_idx: int, dst: PackedVector2Array) -> void:
	var arc_pts: Variant = _edge_arc_pts[edge_idx] if edge_idx < _edge_arc_pts.size() else null
	if arc_pts != null:
		var pts := arc_pts as PackedVector2Array
		var count: int = pts.size()
		if count >= 2:
			var prev: Vector2 = to_screen(pts[0])
			for k in range(1, count):
				var cur: Vector2 = to_screen(pts[k])
				dst.append(prev)
				dst.append(cur)
				prev = cur
			return
	var i2: int = edge_idx * 2
	dst.append(to_screen(_edges[i2]))
	dst.append(to_screen(_edges[i2 + 1]))


func _motif_colour_for(col: Color) -> Color:
	if not colourblind:
		return col
	var s: float = col.s
	if s < 0.22:
		return col
	var h: float = col.h
	if h < 0.05 or h > 0.92:
		return Color.from_hsv(0.105, clampf(s, 0.55, 0.95), maxf(col.v, 0.72), col.a)
	if h >= 0.20 and h <= 0.45:
		return Color.from_hsv(0.56, clampf(s, 0.50, 0.92), maxf(col.v, 0.72), col.a)
	return col


func _draw_gate_crossing_seals(view: Rect2, icons_on: bool) -> void:
	if _gate_open or _mastery_mode or _gate_crossing_edges.is_empty():
		return
	if not icons_on and _scale < 4.0:
		return
	var eff_scale: float = _scale / VISUAL_SPREAD
	for ei in _gate_crossing_edges:
		if ei < 0 or ei >= _edge_mid_w.size():
			continue
		var mid_w: Vector2 = _edge_mid_w[ei]
		if not view.has_point(mid_w):
			continue
		var sp_mid: Vector2 = to_screen(mid_w)
		if icons_on:
			var r: float = clampf(eff_scale * 0.24, 5.0, 11.0)
			var dir_v: Vector2 = _edge_dir_w[ei]
			if dir_v.length_squared() < 1e-4:
				dir_v = Vector2.RIGHT
			var perp := Vector2(-dir_v.y, dir_v.x)
			var bar_half: float = r * 1.48
			var bar_off: float = clampf(r * 0.36, 1.8, 3.8)
			var bar_w: float = clampf(r * 0.19, 1.2, 2.2)
			var bar_col := Color("#DFD6BC", 0.92)
			var bar_shadow := Color("#080B12", 0.85)
			for side in [-1.0, 1.0]:
				var c_bar: Vector2 = sp_mid + dir_v * (bar_off * side)
				var b0: Vector2 = c_bar - perp * bar_half
				var b1: Vector2 = c_bar + perp * bar_half
				draw_line(b0, b1, bar_shadow, bar_w + 1.8)
				draw_line(b0, b1, bar_col, bar_w)
			draw_colored_polygon(_regular_polygon(sp_mid, r, 8, PI / 8.0), Color("#0C1018", 0.96))
			draw_polyline(_closed_polygon(sp_mid, r, 8, PI / 8.0), Color("#DFD6BC", 0.96), clampf(r * 0.20, 1.35, 2.2))
			draw_colored_polygon(_regular_polygon(sp_mid, r * 0.44, 4, 0.0), Color("#FAF6EA", 0.98))
		else:
			var dr: float = clampf(eff_scale * 0.26, 2.5, 4.5)
			draw_colored_polygon(_regular_polygon(sp_mid, dr * 1.28, 4, 0.0), Color("#0A0D15", 0.85))
			draw_colored_polygon(_regular_polygon(sp_mid, dr, 4, 0.0), Color("#E6DFC8", 0.94))
			draw_colored_polygon(_regular_polygon(sp_mid, dr * 0.42, 4, 0.0), Color("#FAF6EA", 0.98))


func _node_screen_r(idx: int, icons_on: bool) -> float:
	var id: int = _ids[idx]
	var k: String = str(_kind[idx])
	if icons_on and _icon.has(id):
		return _icon_d(id, k) * _scale * 0.5
	return maxf(_dot_min_px(idx, k), _dot_r_for(idx, k) * _scale)


func _node_visual_state_and_dim(idx: int) -> Array:
	var id: int = _ids[idx]
	var state: String = (
		"open"
		if _open.has(id)
		else ("planned" if _planned.has(id) or _route.has(id) else ("frontier" if _frontier.has(id) else "rest"))
	)
	var bright: float = float(DIM[state])
	var mode_dim: float = 1.0
	if _mastery_mode:
		var ncid: int = int(_node_cluster.get(id, -1))
		if ncid < 0:
			bright *= 0.38
			mode_dim = 0.38
		elif (
			ncid == _hover_mastery
			or ncid == _sel_mastery
			or _mastery_unlocked.has(ncid)
			or _mastery_committed.has(ncid)
			or _mastery_planned.has(ncid)
		):
			bright = 1.0
			mode_dim = 1.0
		else:
			mode_dim = 0.55 if state == "rest" else 0.62
			bright *= mode_dim
	return [state, bright, mode_dim]


static func _make_mesh_from_quads(
	verts: PackedVector2Array, uvs: PackedVector2Array, cols: PackedColorArray, indices: PackedInt32Array
) -> ArrayMesh:
	if verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _ensure_icon_meshes() -> void:
	if not _icon_meshes_dirty:
		return
	_icon_meshes_dirty = false
	_cached_backing_mesh = null
	_cached_sheet_meshes.clear()
	_cached_enamel_ring_mesh = null
	_cached_fallback_dot_mesh = null
	if _ids.is_empty() or _sheets.is_empty():
		return

	# 1. Backing dark discs (1 ArrayMesh with _soft_disc_tex) + Enamel land rings (1 ArrayMesh for SDF ring shader)
	var back_count: int = _icon_node_count
	if back_count > 0:
		var b_verts := PackedVector2Array()
		var b_uvs := PackedVector2Array()
		var b_cols := PackedColorArray()
		var b_idx := PackedInt32Array()
		b_verts.resize(back_count * 4)
		b_uvs.resize(back_count * 4)
		b_cols.resize(back_count * 4)
		b_idx.resize(back_count * 6)

		var r_verts := PackedVector2Array()
		var r_uvs := PackedVector2Array()
		var r_cols := PackedColorArray()
		var r_idx := PackedInt32Array()
		r_verts.resize(back_count * 4)
		r_uvs.resize(back_count * 4)
		r_cols.resize(back_count * 4)
		r_idx.resize(back_count * 6)

		var back_col := Color(0.02, 0.03, 0.06, 0.72)
		var uv00 := Vector2(0.0, 0.0)
		var uv10 := Vector2(1.0, 0.0)
		var uv11 := Vector2(1.0, 1.0)
		var uv01 := Vector2(0.0, 1.0)
		var rm: float = 2.0
		var ruv00 := Vector2(-rm, -rm)
		var ruv10 := Vector2(rm, -rm)
		var ruv11 := Vector2(rm, rm)
		var ruv01 := Vector2(-rm, rm)

		var q: int = 0
		for i in _ids.size():
			if _node_has_valid_icon[i] == 0:
				continue
			var id: int = _ids[i]
			var k: String = str(_kind[i])
			var p: Vector2 = _pos[i]
			var d_w: float = _icon_d(id, k)
			var bh: float = d_w * 0.59  # d_w * 1.18 * 0.5
			var v0: int = q * 4
			var ii0: int = q * 6
			b_verts[v0] = Vector2(p.x - bh, p.y - bh)
			b_verts[v0 + 1] = Vector2(p.x + bh, p.y - bh)
			b_verts[v0 + 2] = Vector2(p.x + bh, p.y + bh)
			b_verts[v0 + 3] = Vector2(p.x - bh, p.y + bh)
			b_uvs[v0] = uv00
			b_uvs[v0 + 1] = uv10
			b_uvs[v0 + 2] = uv11
			b_uvs[v0 + 3] = uv01
			b_cols[v0] = back_col
			b_cols[v0 + 1] = back_col
			b_cols[v0 + 2] = back_col
			b_cols[v0 + 3] = back_col
			b_idx[ii0] = v0
			b_idx[ii0 + 1] = v0 + 1
			b_idx[ii0 + 2] = v0 + 2
			b_idx[ii0 + 3] = v0
			b_idx[ii0 + 4] = v0 + 2
			b_idx[ii0 + 5] = v0 + 3

			var ic: Array = _icon[id]
			var st_dim: Array = _node_visual_state_and_dim(i)
			var state: String = str(st_dim[0])
			var bright: float = float(st_dim[1])
			var hole_r: float = float(_hole.get(str(ic[2]), 0.3)) + 0.007
			var ring_a: float = minf(1.0, 0.88 * bright + (0.12 if state == "rest" and not _mastery_mode else 0.0))
			var rcol := Color(_land_ring_colour(i, ic[3] as Color), ring_a)
			var rq: float = hole_r * d_w * rm
			r_verts[v0] = Vector2(p.x - rq, p.y - rq)
			r_verts[v0 + 1] = Vector2(p.x + rq, p.y - rq)
			r_verts[v0 + 2] = Vector2(p.x + rq, p.y + rq)
			r_verts[v0 + 3] = Vector2(p.x - rq, p.y + rq)
			r_uvs[v0] = ruv00
			r_uvs[v0 + 1] = ruv10
			r_uvs[v0 + 2] = ruv11
			r_uvs[v0 + 3] = ruv01
			r_cols[v0] = rcol
			r_cols[v0 + 1] = rcol
			r_cols[v0 + 2] = rcol
			r_cols[v0 + 3] = rcol
			r_idx[ii0] = v0
			r_idx[ii0 + 1] = v0 + 1
			r_idx[ii0 + 2] = v0 + 2
			r_idx[ii0 + 3] = v0
			r_idx[ii0 + 4] = v0 + 2
			r_idx[ii0 + 5] = v0 + 3
			q += 1

		_cached_backing_mesh = _make_mesh_from_quads(b_verts, b_uvs, b_cols, b_idx)
		_cached_enamel_ring_mesh = _make_mesh_from_quads(r_verts, r_uvs, r_cols, r_idx)

	# 2. Framed node icons batched by sprite sheet (4 GPU draw calls total instead of 8,066!)
	for s in _sheet_node_buckets.size():
		if s >= _sheets.size() or _sheets[s] == null:
			continue
		var tex: Texture2D = _sheets[s] as Texture2D
		var bucket: PackedInt32Array = _sheet_node_buckets[s] as PackedInt32Array
		if bucket.is_empty():
			continue
		var tsize: Vector2 = tex.get_size()
		if tsize.x <= 0.0 or tsize.y <= 0.0:
			continue
		var inv_tw: float = 1.0 / tsize.x
		var inv_th: float = 1.0 / tsize.y
		var cnt: int = bucket.size()
		var verts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		var indices := PackedInt32Array()
		verts.resize(cnt * 4)
		uvs.resize(cnt * 4)
		cols.resize(cnt * 4)
		indices.resize(cnt * 6)
		for bi in cnt:
			var i: int = bucket[bi]
			var id: int = _ids[i]
			var k: String = str(_kind[i])
			var p: Vector2 = _pos[i]
			var hw: float = _icon_d(id, k) * 0.5
			var ic: Array = _icon[id]
			var reg: Rect2 = ic[1] as Rect2
			var st_dim: Array = _node_visual_state_and_dim(i)
			var state: String = str(st_dim[0])
			var bright: float = float(st_dim[1])
			var is_locked_chaos: bool = _gated[i] == 1 and state != "open" and not _gate_open
			var mod: Color = (
				Color(bright * 0.94, bright * 0.95, bright * 0.98, 1.0)
				if is_locked_chaos
				else Color(bright, bright, bright, 1.0)
			)
			var v0: int = bi * 4
			var ii0: int = bi * 6
			verts[v0] = Vector2(p.x - hw, p.y - hw)
			verts[v0 + 1] = Vector2(p.x + hw, p.y - hw)
			verts[v0 + 2] = Vector2(p.x + hw, p.y + hw)
			verts[v0 + 3] = Vector2(p.x - hw, p.y + hw)
			var u0: float = reg.position.x * inv_tw
			var v_top: float = reg.position.y * inv_th
			var u1: float = reg.end.x * inv_tw
			var v_bot: float = reg.end.y * inv_th
			uvs[v0] = Vector2(u0, v_top)
			uvs[v0 + 1] = Vector2(u1, v_top)
			uvs[v0 + 2] = Vector2(u1, v_bot)
			uvs[v0 + 3] = Vector2(u0, v_bot)
			cols[v0] = mod
			cols[v0 + 1] = mod
			cols[v0 + 2] = mod
			cols[v0 + 3] = mod
			indices[ii0] = v0
			indices[ii0 + 1] = v0 + 1
			indices[ii0 + 2] = v0 + 2
			indices[ii0 + 3] = v0
			indices[ii0 + 4] = v0 + 2
			indices[ii0 + 5] = v0 + 3
		var smesh: ArrayMesh = _make_mesh_from_quads(verts, uvs, cols, indices)
		if smesh != null:
			_cached_sheet_meshes.append([tex, smesh])


func _build_lock_pips_mesh() -> ArrayMesh:
	if _gate_open or _mastery_mode or _ids.is_empty():
		return null
	var gated_idxs: Array = []
	for i in _ids.size():
		if _gated[i] == 1 and _node_has_valid_icon[i] == 1 and not _open.has(_ids[i]):
			gated_idxs.append(i)
	var cnt: int = gated_idxs.size()
	if cnt == 0:
		return null
	# 3 concentric diamonds per pip (outer border, dark body, bright inner core) = 12 verts, 18 indices per pip
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(cnt * 12)
	cols.resize(cnt * 12)
	indices.resize(cnt * 18)
	var inv_s: float = 1.0 / maxf(_scale, 1e-4)
	var bw_w: float = 0.65 * inv_s
	var col_border := Color("#DDD4B8", 0.96)
	var col_body := Color("#0D1017", 0.98)
	var col_core := Color("#F7F3E6", 0.98)
	for gi in cnt:
		var idx: int = int(gated_idxs[gi])
		var id: int = _ids[idx]
		var rr_w: float = _icon_d(id, str(_kind[idx])) * 0.5
		var rr_px: float = rr_w * _scale
		var cr_w: float = clampf(rr_px * 0.21, 2.6, 5.8) * inv_s
		var cp: Vector2 = _pos[idx] + Vector2(0.0, rr_w)
		var r_out: float = cr_w + bw_w
		var r_body: float = maxf(cr_w - bw_w, cr_w * 0.55)
		var r_core: float = cr_w * 0.42
		var v0: int = gi * 12
		var i0: int = gi * 18
		# Outer border diamond
		verts[v0] = Vector2(cp.x + r_out, cp.y)
		verts[v0 + 1] = Vector2(cp.x, cp.y + r_out)
		verts[v0 + 2] = Vector2(cp.x - r_out, cp.y)
		verts[v0 + 3] = Vector2(cp.x, cp.y - r_out)
		cols[v0] = col_border
		cols[v0 + 1] = col_border
		cols[v0 + 2] = col_border
		cols[v0 + 3] = col_border
		indices[i0] = v0
		indices[i0 + 1] = v0 + 1
		indices[i0 + 2] = v0 + 2
		indices[i0 + 3] = v0
		indices[i0 + 4] = v0 + 2
		indices[i0 + 5] = v0 + 3
		# Dark body diamond
		var vb: int = v0 + 4
		verts[vb] = Vector2(cp.x + r_body, cp.y)
		verts[vb + 1] = Vector2(cp.x, cp.y + r_body)
		verts[vb + 2] = Vector2(cp.x - r_body, cp.y)
		verts[vb + 3] = Vector2(cp.x, cp.y - r_body)
		cols[vb] = col_body
		cols[vb + 1] = col_body
		cols[vb + 2] = col_body
		cols[vb + 3] = col_body
		indices[i0 + 6] = vb
		indices[i0 + 7] = vb + 1
		indices[i0 + 8] = vb + 2
		indices[i0 + 9] = vb
		indices[i0 + 10] = vb + 2
		indices[i0 + 11] = vb + 3
		# Bright core diamond
		var vc: int = v0 + 8
		verts[vc] = Vector2(cp.x + r_core, cp.y)
		verts[vc + 1] = Vector2(cp.x, cp.y + r_core)
		verts[vc + 2] = Vector2(cp.x - r_core, cp.y)
		verts[vc + 3] = Vector2(cp.x, cp.y - r_core)
		cols[vc] = col_core
		cols[vc + 1] = col_core
		cols[vc + 2] = col_core
		cols[vc + 3] = col_core
		indices[i0 + 12] = vc
		indices[i0 + 13] = vc + 1
		indices[i0 + 14] = vc + 2
		indices[i0 + 15] = vc
		indices[i0 + 16] = vc + 2
		indices[i0 + 17] = vc + 3
	return _make_mesh_from_quads(verts, PackedVector2Array(), cols, indices)


func _get_or_build_dot_mesh() -> ArrayMesh:
	if _ids.is_empty():
		return null
	# Above scale 5.2, every dot's world radius is strictly _dot_r_for(i, k) (min_px never clamps),
	# so the entire 8,066-node dot+halo+outline SDF mesh is scale-invariant and reused across zoom ticks!
	var scale_key: float = 0.0 if _scale >= 5.2 else snappedf(_scale, 0.001)
	var key := Vector2(float(_dot_state_ver), scale_key)
	if _cached_dot_mesh != null and _cached_dot_mesh_key == key:
		return _cached_dot_mesh

	var inv_s: float = 1.0 / maxf(_scale, 1e-4)
	var n: int = _ids.size()
	# Upper bound: 1 filled dot + optional halo + optional outline = at most 3 quads per node (actual ~10,000 total)
	var max_quads: int = n + 3200
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(max_quads * 4)
	uvs.resize(max_quads * 4)
	cols.resize(max_quads * 4)
	indices.resize(max_quads * 6)

	var fm: float = 1.8
	var fuv00 := Vector2(100.0 - fm, -fm)
	var fuv10 := Vector2(100.0 + fm, -fm)
	var fuv11 := Vector2(100.0 + fm, fm)
	var fuv01 := Vector2(100.0 - fm, fm)
	var rm: float = 2.2
	var ruv00 := Vector2(-rm, -rm)
	var ruv10 := Vector2(rm, -rm)
	var ruv11 := Vector2(rm, rm)
	var ruv01 := Vector2(-rm, rm)

	var q: int = 0
	for i in n:
		var k: String = str(_kind[i])
		var is_cap: bool = i < _is_cap.size() and _is_cap[i] == 1
		var p: Vector2 = _pos[i]
		var st_dim: Array = _node_visual_state_and_dim(i)
		var state: String = str(st_dim[0])
		var mode_dim: float = float(st_dim[2])
		var r_w: float = maxf(_dot_min_px(i, k) * inv_s, _dot_r_for(i, k))

		# Ensure capacity if extra quads push past initial guess
		if q + 3 >= max_quads:
			max_quads += 2048
			verts.resize(max_quads * 4)
			uvs.resize(max_quads * 4)
			cols.resize(max_quads * 4)
			indices.resize(max_quads * 6)

		# 1. Start / Keystone outer halo ring
		if k == "start" or k == "keystone":
			var hr: float = r_w * (1.45 if k == "start" else 1.35)
			var hq: float = hr * rm
			var hcol: Color = Color("#E0B966", 0.58 * mode_dim) if k == "start" else Color("#EBAF5C", 0.48 * mode_dim)
			var vh: int = q * 4
			var ih: int = q * 6
			verts[vh] = Vector2(p.x - hq, p.y - hq)
			verts[vh + 1] = Vector2(p.x + hq, p.y - hq)
			verts[vh + 2] = Vector2(p.x + hq, p.y + hq)
			verts[vh + 3] = Vector2(p.x - hq, p.y + hq)
			uvs[vh] = ruv00
			uvs[vh + 1] = ruv10
			uvs[vh + 2] = ruv11
			uvs[vh + 3] = ruv01
			cols[vh] = hcol
			cols[vh + 1] = hcol
			cols[vh + 2] = hcol
			cols[vh + 3] = hcol
			indices[ih] = vh
			indices[ih + 1] = vh + 1
			indices[ih + 2] = vh + 2
			indices[ih + 3] = vh
			indices[ih + 4] = vh + 2
			indices[ih + 5] = vh + 3
			q += 1

		# 2. Filled dot
		var col: Color = _dot_colour(i, k)
		var draw_col: Color
		if state == "open":
			draw_col = Color("#F5CB6C")
		elif state == "planned":
			draw_col = PLAN_RIM_COLOUR
		else:
			var is_important: bool = is_cap or k == "start" or k == "keystone" or k == "notable"
			if state == "rest":
				if is_important:
					draw_col = col.darkened(0.14)
				else:
					draw_col = col.darkened(0.38)
					draw_col.a = 0.82
			else:
				draw_col = col
		if _mastery_mode and mode_dim < 0.99:
			draw_col = draw_col.darkened(clampf(1.0 - mode_dim, 0.0, 0.72))
		var fq: float = r_w * fm
		var vf: int = q * 4
		var if0: int = q * 6
		verts[vf] = Vector2(p.x - fq, p.y - fq)
		verts[vf + 1] = Vector2(p.x + fq, p.y - fq)
		verts[vf + 2] = Vector2(p.x + fq, p.y + fq)
		verts[vf + 3] = Vector2(p.x - fq, p.y + fq)
		uvs[vf] = fuv00
		uvs[vf + 1] = fuv10
		uvs[vf + 2] = fuv11
		uvs[vf + 3] = fuv01
		cols[vf] = draw_col
		cols[vf + 1] = draw_col
		cols[vf + 2] = draw_col
		cols[vf + 3] = draw_col
		indices[if0] = vf
		indices[if0 + 1] = vf + 1
		indices[if0 + 2] = vf + 2
		indices[if0 + 3] = vf
		indices[if0 + 4] = vf + 2
		indices[if0 + 5] = vf + 3
		q += 1

		# 3. Outline ring
		var has_out: bool = true
		var ocol: Color
		if state == "open":
			ocol = Color("#FFF2C6", mode_dim)
		elif state == "planned":
			ocol = Color("#D8F2FF", mode_dim)
		elif is_cap:
			ocol = Color(CAPABILITY_RIM_COLOUR, 0.90 * mode_dim)
		elif k == "keystone":
			ocol = Color("#F0C878", 0.86 * mode_dim)
		elif k == "start":
			ocol = Color("#F5DF98", 0.88 * mode_dim)
		elif k == "notable":
			ocol = Color("#1A130C", 0.88 * mode_dim)
		else:
			has_out = false
		if has_out:
			var oq: float = r_w * rm
			var vo: int = q * 4
			var io0: int = q * 6
			verts[vo] = Vector2(p.x - oq, p.y - oq)
			verts[vo + 1] = Vector2(p.x + oq, p.y - oq)
			verts[vo + 2] = Vector2(p.x + oq, p.y + oq)
			verts[vo + 3] = Vector2(p.x - oq, p.y + oq)
			uvs[vo] = ruv00
			uvs[vo + 1] = ruv10
			uvs[vo + 2] = ruv11
			uvs[vo + 3] = ruv01
			cols[vo] = ocol
			cols[vo + 1] = ocol
			cols[vo + 2] = ocol
			cols[vo + 3] = ocol
			indices[io0] = vo
			indices[io0 + 1] = vo + 1
			indices[io0 + 2] = vo + 2
			indices[io0 + 3] = vo
			indices[io0 + 4] = vo + 2
			indices[io0 + 5] = vo + 3
			q += 1

	verts.resize(q * 4)
	uvs.resize(q * 4)
	cols.resize(q * 4)
	indices.resize(q * 6)
	_cached_dot_mesh = _make_mesh_from_quads(verts, uvs, cols, indices)
	_cached_dot_mesh_key = key
	return _cached_dot_mesh


func _build_far_frontier_ring_mesh(eff_scale: float) -> ArrayMesh:
	if _mastery_mode or _frontier.is_empty():
		return null
	var inv_s: float = 1.0 / maxf(_scale, 1e-4)
	var fids: Array = []
	for raw_fid in _frontier:
		var fid: int = int(raw_fid)
		if _index.has(fid) and not _open.has(fid) and not _planned.has(fid) and not _route.has(fid):
			fids.append(int(_index[fid]))
	var cnt: int = fids.size()
	if cnt == 0:
		return null
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(cnt * 4)
	uvs.resize(cnt * 4)
	cols.resize(cnt * 4)
	indices.resize(cnt * 6)
	var fcol := Color(_c("ring_frontier"), 0.75)
	var off_w: float = maxf(1.2, eff_scale * 0.05) * inv_s
	var rm: float = 2.2
	var ruv00 := Vector2(-rm, -rm)
	var ruv10 := Vector2(rm, -rm)
	var ruv11 := Vector2(rm, rm)
	var ruv01 := Vector2(-rm, rm)
	for fi in cnt:
		var idx: int = int(fids[fi])
		var k: String = str(_kind[idx])
		var p: Vector2 = _pos[idx]
		var r_w: float = maxf(_dot_min_px(idx, k) * inv_s, _dot_r_for(idx, k)) + off_w
		var oq: float = r_w * rm
		var v0: int = fi * 4
		var i0: int = fi * 6
		verts[v0] = Vector2(p.x - oq, p.y - oq)
		verts[v0 + 1] = Vector2(p.x + oq, p.y - oq)
		verts[v0 + 2] = Vector2(p.x + oq, p.y + oq)
		verts[v0 + 3] = Vector2(p.x - oq, p.y + oq)
		uvs[v0] = ruv00
		uvs[v0 + 1] = ruv10
		uvs[v0 + 2] = ruv11
		uvs[v0 + 3] = ruv01
		cols[v0] = fcol
		cols[v0 + 1] = fcol
		cols[v0 + 2] = fcol
		cols[v0 + 3] = fcol
		indices[i0] = v0
		indices[i0 + 1] = v0 + 1
		indices[i0 + 2] = v0 + 2
		indices[i0 + 3] = v0
		indices[i0 + 4] = v0 + 2
		indices[i0 + 5] = v0 + 3
	return _make_mesh_from_quads(verts, uvs, cols, indices)


func _emit_static_normal_mastery_auras(inv_s: float, eff_scale: float) -> void:
	if _mastery_committed.is_empty() and _mastery_planned.is_empty():
		return
	var aura_comm: Array = []
	var aura_plan: Array = []
	for raw_cid in _active_mastery_cids():
		var cid: int = int(raw_cid)
		var is_committed: bool = _mastery_committed.has(cid)
		var e_indices: PackedInt32Array = _cluster_edge_indices.get(cid, PackedInt32Array()) as PackedInt32Array
		for edge_i in e_indices:
			var i2: int = edge_i * 2
			var id_a: int = _edge_ids[i2]
			var id_b: int = _edge_ids[i2 + 1]
			if not ((_open.has(id_a) or _planned.has(id_a)) and (_open.has(id_b) or _planned.has(id_b))):
				continue
			_append_edge_world_segs(edge_i, aura_comm if is_committed else aura_plan)
	if not aura_plan.is_empty():
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid,
			PackedVector2Array(aura_plan),
			PackedColorArray([Color("#9FD3FF", 0.45)]),
			maxf(3.8, eff_scale * 0.40) * inv_s
		)
	if not aura_comm.is_empty():
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid,
			PackedVector2Array(aura_comm),
			PackedColorArray([Color("#FFE08A", 0.42)]),
			maxf(4.2, eff_scale * 0.44) * inv_s
		)


func _emit_static_mastery_tethers(inv_s: float) -> void:
	if not show_mastery_sigils:
		return
	ensure_mastery_sigils()
	if _sigil_cids.is_empty():
		return
	var show_unlocked: bool = _scale >= icons_from * 0.45
	for i in _sigil_cids.size():
		var cid: int = _sigil_cids[i]
		var is_committed: bool = _mastery_committed.has(cid)
		var is_planned: bool = _mastery_planned.has(cid)
		var is_unlocked: bool = _mastery_unlocked.has(cid)
		var is_hot: bool = cid == _hover_mastery or cid == _sel_mastery
		if not (is_committed or is_planned or is_hot or (is_unlocked and show_unlocked)):
			continue
		var not_indices: PackedInt32Array = _sigil_notables.get(cid, PackedInt32Array()) as PackedInt32Array
		if not_indices.is_empty():
			continue
		var w: Vector2 = _sigil_pos[i]
		var line_col: Color = (
			Color("#E9C46A", 0.90 if is_hot else 0.52)
			if is_committed
			else (
				Color("#9FD3FF", 0.90 if is_hot else 0.54)
				if is_planned
				else (
					Color("#D8B464", 0.88 if is_hot else 0.38)
					if is_unlocked
					else Color(mastery_accent_colour(str(_sigil_group.get(cid, ""))).lightened(0.18), 0.72)
				)
			)
		)
		var line_w: float = (
			(2.2 if is_hot else 1.6)
			if (is_committed or is_planned)
			else ((2.1 if is_hot else 1.4) if is_unlocked else 1.6)
		)
		var draw_mid_dot: bool = is_hot or is_committed or is_planned
		for ni in mini(not_indices.size(), 4):
			var idx: int = not_indices[ni]
			if idx < 0 or idx >= _pos.size():
				continue
			var np_w: Vector2 = _pos[idx]
			RenderingServer.canvas_item_add_line(_static_main_rid, w, np_w, line_col, line_w * inv_s)
			if draw_mid_dot:
				RenderingServer.canvas_item_add_circle(_static_main_rid, (w + np_w) * 0.5, 2.0 * inv_s, line_col)


func _emit_static_mastery_mode_edges(inv_s: float, eff_scale: float) -> void:
	if _sigil_group.is_empty():
		return
	var locked_buckets: Dictionary = {}  # group_id -> Array[Vector2]
	var comm_arr: Array = []
	var plan_arr: Array = []
	var unlk_arr: Array = []
	for raw_cid in _sigil_group:
		var cid: int = int(raw_cid)
		if cid == _hover_mastery or cid == _sel_mastery:
			continue
		var e_indices: PackedInt32Array = _cluster_edge_indices.get(cid, PackedInt32Array()) as PackedInt32Array
		if e_indices.is_empty():
			continue
		if _mastery_committed.has(cid):
			for edge_i in e_indices:
				_append_edge_world_segs(edge_i, comm_arr)
		elif _mastery_planned.has(cid):
			for edge_i in e_indices:
				_append_edge_world_segs(edge_i, plan_arr)
		elif _mastery_unlocked.has(cid):
			for edge_i in e_indices:
				_append_edge_world_segs(edge_i, unlk_arr)
		else:
			var gid: String = str(_sigil_group.get(cid, ""))
			if not locked_buckets.has(gid):
				locked_buckets[gid] = []
			var lb: Array = locked_buckets[gid] as Array
			for edge_i in e_indices:
				_append_edge_world_segs(edge_i, lb)
	var locked_w: float = maxf(1.6, eff_scale * 0.14) * inv_s
	for gid in locked_buckets:
		var lsegs := PackedVector2Array(locked_buckets[gid] as Array)
		if lsegs.is_empty():
			continue
		var accent: Color = mastery_accent_colour(str(gid))
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, lsegs, PackedColorArray([Color(accent, 0.24)]), locked_w
		)
	if not comm_arr.is_empty():
		var csegs := PackedVector2Array(comm_arr)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, csegs, PackedColorArray([Color("#F3CE74", 0.32)]), maxf(5.5, eff_scale * 0.44) * inv_s
		)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, csegs, PackedColorArray([Color("#F3CE74", 0.85)]), maxf(2.4, eff_scale * 0.22) * inv_s
		)
	if not plan_arr.is_empty():
		var psegs := PackedVector2Array(plan_arr)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, psegs, PackedColorArray([Color("#9FD3FF", 0.34)]), maxf(5.5, eff_scale * 0.44) * inv_s
		)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, psegs, PackedColorArray([Color("#9FD3FF", 0.88)]), maxf(2.4, eff_scale * 0.22) * inv_s
		)
	if not unlk_arr.is_empty():
		var usegs := PackedVector2Array(unlk_arr)
		var ucol: Color = Color("#E9C46A") if _mastery_remaining > 0 else Color("#C4A56B")
		var ua: float = (0.48 + 0.42 * 0.85) if (_mastery_remaining > 0 and _is_reduced_motion()) else (0.56 if _mastery_remaining > 0 else 0.55)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, usegs, PackedColorArray([Color(ucol, ua * 0.38)]), maxf(5.2, eff_scale * 0.40) * inv_s
		)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, usegs, PackedColorArray([Color(ucol, ua)]), maxf(2.2, eff_scale * 0.20) * inv_s
		)
	var hot_cids: Array[int] = []
	if _sel_mastery >= 0 and _sigil_group.has(_sel_mastery):
		hot_cids.append(_sel_mastery)
	if _hover_mastery >= 0 and _hover_mastery != _sel_mastery and _sigil_group.has(_hover_mastery):
		hot_cids.append(_hover_mastery)
	for hot_cid in hot_cids:
		var e_indices: PackedInt32Array = _cluster_edge_indices.get(hot_cid, PackedInt32Array()) as PackedInt32Array
		if e_indices.is_empty():
			continue
		var harr: Array = []
		for edge_i in e_indices:
			_append_edge_world_segs(edge_i, harr)
		var hsegs := PackedVector2Array(harr)
		var accent: Color = mastery_accent_colour(str(_sigil_group.get(hot_cid, "")))
		var hot_col: Color = _mastery_hot_col(hot_cid, accent)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, hsegs, PackedColorArray([Color(hot_col, 0.42)]), maxf(7.5, eff_scale * 0.56) * inv_s
		)
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid, hsegs, PackedColorArray([Color(hot_col, 0.98)]), maxf(2.8, eff_scale * 0.24) * inv_s
		)


func _ensure_static_main(icons_on: bool) -> void:
	if not _static_main_rid.is_valid() or not _static_ring_rid.is_valid():
		return
	if _pos.is_empty() or size.x <= 1.0 or size.y <= 1.0:
		RenderingServer.canvas_item_clear(_static_main_rid)
		RenderingServer.canvas_item_clear(_static_ring_rid)
		_static_main_meshes.clear()
		return
	var cb_changed: bool = _cached_main_cb != colourblind
	if cb_changed:
		_invalidate_edge_topology()
	var needs_rebuild: bool = (
		_static_main_dirty
		or _edge_topo_dirty
		or absf(_scale - _cached_main_scale) > 1e-6
		or icons_on != _cached_main_icons_on
		or cb_changed
		or _gate_open != _cached_main_gate
		or _mastery_mode != _cached_main_mastery
		or show_mastery_sigils != _cached_main_show_sigils
	)
	if not needs_rebuild:
		return

	_ensure_edge_topology()
	_static_main_dirty = false
	_cached_main_scale = _scale
	_cached_main_icons_on = icons_on
	_cached_main_cb = colourblind
	_cached_main_gate = _gate_open
	_cached_main_mastery = _mastery_mode
	_cached_main_show_sigils = show_mastery_sigils
	static_rebuilds += 1

	RenderingServer.canvas_item_clear(_static_main_rid)
	RenderingServer.canvas_item_clear(_static_ring_rid)
	_static_main_meshes.clear()

	var inv_s: float = 1.0 / maxf(_scale, 1e-4)
	var eff_scale: float = _scale / VISUAL_SPREAD

	# 1. Static & active edges in world space (exact pixel widths scaled by 1/_scale)
	if not _w_base_segs.is_empty():
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid,
			_w_base_segs,
			PackedColorArray([Color(BASE_LINE_COLOUR, 0.30 if _mastery_mode else 0.88)]),
			clampf(eff_scale * 0.085, 1.15, 4.6) * inv_s
		)
	if not _w_motif_segs.is_empty():
		var motif_a: float = 0.28 if _mastery_mode else (0.86 if icons_on else 0.90)
		var motif_w: float = clampf(eff_scale * 0.105, 1.35, 4.6) * inv_s
		for mi in _w_motif_segs.size():
			var m_segs: PackedVector2Array = _w_motif_segs[mi] as PackedVector2Array
			if m_segs.is_empty():
				continue
			var mc: Color = _w_motif_cols[mi]
			RenderingServer.canvas_item_add_multiline(
				_static_main_rid, m_segs, PackedColorArray([Color(mc.r, mc.g, mc.b, motif_a)]), motif_w
			)
	if not _w_frontier_segs.is_empty():
		RenderingServer.canvas_item_add_multiline(
			_static_main_rid,
			_w_frontier_segs,
			PackedColorArray(
				[Color(FRONTIER_LINE_COLOUR.r, FRONTIER_LINE_COLOUR.g, FRONTIER_LINE_COLOUR.b, 0.36 if _mastery_mode else 0.90)]
			),
			clampf(eff_scale * 0.11, 1.5, 5.2) * inv_s
		)
	if not _w_route_segs.is_empty():
		var route_w: float = maxf(2.0, eff_scale * 0.15)
		var route_col := Color(ROUTE_CORE_COLOUR, 0.50 if _mastery_mode else 0.96)
		RenderingServer.canvas_item_add_multiline(_static_main_rid, _w_route_segs, PackedColorArray([route_col]), route_w * inv_s)
		var rcap_r: float = route_w * 0.52 * inv_s
		if route_w * 0.52 > 0.5:
			for pt in _w_route_caps:
				RenderingServer.canvas_item_add_circle(_static_main_rid, pt, rcap_r, route_col)
	if not _w_plan_segs.is_empty():
		var plan_w: float = maxf(2.0, eff_scale * 0.16)
		var plan_col := Color(PLAN_CORE_COLOUR, 0.50 if _mastery_mode else 0.96)
		RenderingServer.canvas_item_add_multiline(_static_main_rid, _w_plan_segs, PackedColorArray([plan_col]), plan_w * inv_s)
		var pcap_r: float = plan_w * 0.52 * inv_s
		if plan_w * 0.52 > 0.5:
			for pt in _w_plan_caps:
				RenderingServer.canvas_item_add_circle(_static_main_rid, pt, pcap_r, plan_col)
	if not _w_gold_segs.is_empty():
		var gold_mid_w: float = clampf(eff_scale * 0.16, 2.0, 6.2)
		var gold_core_w: float = clampf(eff_scale * 0.07, 1.0, 2.6)
		var gold_mid_col := Color(MOLTEN_GOLD_MID, 0.52 if _mastery_mode else 0.98)
		var gold_core_col := Color(MOLTEN_GOLD_CORE, 0.45 if _mastery_mode else 0.94)
		RenderingServer.canvas_item_add_multiline(_static_main_rid, _w_gold_segs, PackedColorArray([gold_mid_col]), gold_mid_w * inv_s)
		var gmid_r: float = gold_mid_w * 0.52 * inv_s
		if gold_mid_w * 0.52 > 0.5:
			for pt in _w_gold_caps:
				RenderingServer.canvas_item_add_circle(_static_main_rid, pt, gmid_r, gold_mid_col)
		RenderingServer.canvas_item_add_multiline(_static_main_rid, _w_gold_segs, PackedColorArray([gold_core_col]), gold_core_w * inv_s)
		var gcore_r: float = gold_core_w * 0.52 * inv_s
		if gold_core_w * 0.52 > 0.5:
			for pt in _w_gold_caps:
				RenderingServer.canvas_item_add_circle(_static_main_rid, pt, gcore_r, gold_core_col)

	if _mastery_mode:
		_emit_static_mastery_mode_edges(inv_s, eff_scale)
	else:
		_emit_static_normal_mastery_auras(inv_s, eff_scale)
		_emit_static_mastery_tethers(inv_s)

	# 2. Nodes: either 5-draw-call batched icons + 1-draw-call SDF enamel rings, or 1-draw-call SDF far-zoom dots
	if icons_on:
		_ensure_icon_meshes()
		var disc_tex: ImageTexture = _get_soft_disc_tex()
		if _cached_backing_mesh != null and disc_tex != null:
			RenderingServer.canvas_item_add_mesh(
				_static_main_rid, _cached_backing_mesh.get_rid(), Transform2D.IDENTITY, Color.WHITE, disc_tex.get_rid()
			)
		for entry in _cached_sheet_meshes:
			var stex: Texture2D = entry[0] as Texture2D
			var smesh: ArrayMesh = entry[1] as ArrayMesh
			RenderingServer.canvas_item_add_mesh(
				_static_main_rid, smesh.get_rid(), Transform2D.IDENTITY, Color.WHITE, stex.get_rid()
			)
		if not _mastery_mode:
			# State rims (only ~10-60 open/planned/frontier nodes)
			var rim_sets: Array = [
				[_open, maxf(0.9, eff_scale * 0.028) * inv_s, Color(OPEN_RIM_COLOUR, 0.92), maxf(1.5, eff_scale * 0.048) * inv_s, "open"],
				[_planned, maxf(1.0, eff_scale * 0.035) * inv_s, Color(PLAN_RIM_COLOUR, 0.92), maxf(1.5, eff_scale * 0.045) * inv_s, "planned"],
				[_route, maxf(1.0, eff_scale * 0.035) * inv_s, Color(PLAN_RIM_COLOUR, 0.92), maxf(1.5, eff_scale * 0.045) * inv_s, "route"],
				[_frontier, maxf(1.1, eff_scale * 0.045) * inv_s, Color(_c("ring_frontier"), 0.78), maxf(1.2, eff_scale * 0.036) * inv_s, "frontier"],
			]
			var drawn_rims: Dictionary = {}
			for rs in rim_sets:
				var dset: Dictionary = rs[0] as Dictionary
				var off_w: float = float(rs[1])
				var rcol: Color = rs[2] as Color
				var rw_w: float = float(rs[3])
				for raw_id in dset:
					var nid: int = int(raw_id)
					if drawn_rims.has(nid) or not _index.has(nid):
						continue
					var idx: int = int(_index[nid])
					if _node_has_valid_icon[idx] == 0:
						continue
					drawn_rims[nid] = true
					var rr_w: float = _icon_d(nid, str(_kind[idx])) * 0.5
					RenderingServer.canvas_item_add_polyline(
						_static_main_rid, _closed_polygon(_pos[idx], rr_w + off_w, 44, 0.0), PackedColorArray([rcol]), rw_w
					)
			# Batched 6-o'clock silver-gold lock pips on Chaos-gated unopen nodes (1 draw call)
			var pip_mesh: ArrayMesh = _build_lock_pips_mesh()
			if pip_mesh != null:
				_static_main_meshes.append(pip_mesh)
				RenderingServer.canvas_item_add_mesh(_static_main_rid, pip_mesh.get_rid())
		if _ring_material != null:
			_ring_material.set_shader_parameter(&"u_min_w_px", 1.2)
			_ring_material.set_shader_parameter(&"u_rel_w", 0.052)
		if _cached_enamel_ring_mesh != null:
			RenderingServer.canvas_item_add_mesh(_static_ring_rid, _cached_enamel_ring_mesh.get_rid())
	else:
		if _ring_material != null:
			_ring_material.set_shader_parameter(&"u_min_w_px", 1.1)
			_ring_material.set_shader_parameter(&"u_rel_w", 0.0)
		var dot_mesh: ArrayMesh = _get_or_build_dot_mesh()
		if dot_mesh != null:
			RenderingServer.canvas_item_add_mesh(_static_ring_rid, dot_mesh.get_rid())
		var f_mesh: ArrayMesh = _build_far_frontier_ring_mesh(eff_scale)
		if f_mesh != null:
			_static_main_meshes.append(f_mesh)
			RenderingServer.canvas_item_add_mesh(_static_ring_rid, f_mesh.get_rid())


func _draw() -> void:
	draws += 1
	drawn_nodes = 0
	drawn_icons = 0
	drawn_sigils = 0
	var safe_scale: float = maxf(_scale, 1e-6)
	var view := Rect2(to_world(Vector2.ZERO), size / safe_scale).grow(2.0)
	var icons_on: bool = _scale >= icons_from and not _sheets.is_empty()
	_update_world_transforms()
	_ensure_static_main(icons_on)

	var counts: Vector2i = _count_visible_nodes(view, icons_on)
	drawn_nodes = counts.x
	drawn_icons = counts.y

	var eff_scale: float = _scale / VISUAL_SPREAD
	if not _matches.is_empty():
		var match_col := Color(_c("match"), 1.0 if _is_reduced_motion() else 0.35 + 0.65 * absf(sin(_pulse * PI)))
		var match_w: float = maxf(1.6, eff_scale * 0.08)
		var match_pad: float = maxf(3.0, eff_scale * 0.15)
		for raw_id in _matches:
			var nid: int = int(raw_id)
			if not _index.has(nid):
				continue
			var idx: int = int(_index[nid])
			var p: Vector2 = _pos[idx]
			if not view.has_point(p):
				continue
			draw_arc(to_screen(p), _node_screen_r(idx, icons_on) + match_pad, 0.0, TAU, 44, match_col, match_w)

	if not _mastery_mode:
		var reticle_pad: float = maxf(2.0, eff_scale * 0.08)
		if _hover >= 0 and _hover != _sel and _index.has(_hover):
			var idx_h: int = int(_index[_hover])
			var ph: Vector2 = _pos[idx_h]
			if view.has_point(ph):
				draw_arc(to_screen(ph), _node_screen_r(idx_h, icons_on) + reticle_pad, 0.0, TAU, 48, Color(1, 1, 1, 0.65), 2.0)
		if _sel >= 0 and _index.has(_sel):
			var idx_s: int = int(_index[_sel])
			var ps: Vector2 = _pos[idx_s]
			if view.has_point(ps):
				draw_arc(to_screen(ps), _node_screen_r(idx_s, icons_on) + reticle_pad, 0.0, TAU, 48, Color(1, 1, 1, 0.92), 2.0)

	if _mastery_mode:
		_draw_mastery_mode_nodes(view, icons_on)
	else:
		_draw_gate_crossing_seals(view, icons_on)
		_draw_normal_mastery_marks(view, icons_on)
		_draw_mastery_cluster_halo(view, icons_on)
		_draw_mastery_sigils(view)
	if _scale < 14.0:
		_draw_land_watermarks()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			zoom_by(1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_from = mb.position
				_dragging = false
			else:
				if not _dragging:
					_on_left_click(mb.position)
				_drag_from = Vector2.INF
			grab_focus()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_from != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if _dragging or mm.position.distance_to(_drag_from) > 4.0:
				_dragging = true
				if _hover_mastery != -1:
					_hover_mastery = -1
					if _mastery_mode or show_mastery_sigils:
						_invalidate_static_visuals()
					mastery_hovered.emit(-1, mm.position)
				pan(mm.relative)
				if not _mastery_mode:
					hovered.emit(-1, mm.position)
		elif _mastery_mode:
			var h_m: int = node_at(mm.position)
			var cid_h: int = int(_node_cluster.get(h_m, -1)) if h_m >= 0 else -1
			var hm_changed: bool = cid_h != _hover_mastery
			var rd: bool = h_m != _hover or hm_changed
			_hover = h_m
			_hover_mastery = cid_h
			if hm_changed:
				_invalidate_static_visuals()
			if rd:
				_redraw_all()
			mastery_hovered.emit(cid_h, mm.position)
		else:
			var h: int = node_at(mm.position)
			if h >= 0:
				var rd: bool = h != _hover or _hover_mastery != -1
				_hover = h
				if _hover_mastery != -1:
					_hover_mastery = -1
					if show_mastery_sigils:
						_invalidate_static_main_only()
					mastery_hovered.emit(-1, mm.position)
				if rd:
					_redraw_all()
				hovered.emit(h, mm.position)
			else:
				var rd2: bool = _hover != -1
				_hover = -1
				hovered.emit(-1, mm.position)
				var mh: int = mastery_sigil_at(mm.position)
				if mh != _hover_mastery:
					_hover_mastery = mh
					if show_mastery_sigils:
						_invalidate_static_main_only()
					rd2 = true
				if rd2:
					_redraw_all()
				mastery_hovered.emit(mh, mm.position)


func _on_left_click(pos: Vector2) -> void:
	var id: int = node_at(pos)
	if _mastery_mode:
		var cid_m: int = int(_node_cluster.get(id, -1)) if id >= 0 else -1
		if _sel_mastery != cid_m:
			_sel_mastery = cid_m
			_invalidate_static_visuals()
		queue_redraw()
		mastery_cluster_clicked.emit(cid_m, pos)
		if cid_m >= 0:
			mastery_sigil_clicked.emit(cid_m)
		return
	if id >= 0:
		if _sel_mastery != -1:
			_sel_mastery = -1
			if show_mastery_sigils:
				_invalidate_static_main_only()
		select(id)
		selected.emit(id)
		return
	var cid: int = mastery_sigil_at(pos)
	if cid >= 0:
		select(-1)
		if _mastery_unlocked.has(cid) or _mastery_committed.has(cid) or _mastery_planned.has(cid):
			if _sel_mastery != cid:
				_sel_mastery = cid
				if show_mastery_sigils:
					_invalidate_static_main_only()
			queue_redraw()
			mastery_sigil_clicked.emit(cid)
		else:
			mastery_hovered.emit(cid, pos)
	else:
		if _sel_mastery != -1:
			_sel_mastery = -1
			if show_mastery_sigils:
				_invalidate_static_main_only()
		select(-1)
		selected.emit(-1)


func _build_cluster_index(tree: DaoDoTree) -> void:
	_tree_ref = tree
	_sigils_built = false
	for d in [
		_node_cluster,
		_cluster_edges,
		_cluster_edge_indices,
		_sigil_cids,
		_sigil_pos,
		_sigil_index,
		_sigil_group,
		_sigil_members,
		_sigil_notables,
		_cluster_centroid,
		_cluster_halo_diam
	]:
		d.clear()
	if tree == null or _pos.is_empty():
		return
	var edge_buckets: Dictionary = {}
	var edge_idx_buckets: Dictionary = {}
	for cid in DaoDoMastery.non_keystone_clusters(tree):
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		var c_nodes: Array[int] = DaoDoMastery.cluster_nodes(tree, cid) if gid != "" else ([] as Array[int])
		if c_nodes.is_empty():
			continue
		var member_idx := PackedInt32Array()
		var sum_p := Vector2.ZERO
		for nid in c_nodes:
			if _index.has(nid):
				var idx: int = int(_index[nid])
				member_idx.append(idx)
				sum_p += _pos[idx]
				_node_cluster[nid] = cid
		if member_idx.is_empty():
			continue
		var centroid: Vector2 = sum_p / float(member_idx.size())
		var max_r: float = 0.0
		for idx in member_idx:
			max_r = maxf(max_r, _pos[idx].distance_to(centroid))
		var notable_idx := PackedInt32Array()
		for nid in DaoDoMastery.cluster_notables(tree, cid):
			if _index.has(nid):
				notable_idx.append(int(_index[nid]))
		_sigil_group[cid] = gid
		_sigil_members[cid] = member_idx
		_sigil_notables[cid] = notable_idx
		_cluster_centroid[cid] = centroid
		_cluster_halo_diam[cid] = clampf(max_r * 2.5, 4.2, 11.5)
		edge_buckets[cid] = []
		edge_idx_buckets[cid] = []
	for ei in range(0, _edge_ids.size(), 2):
		var ia: int = _edge_ids[ei]
		var ib: int = _edge_ids[ei + 1]
		var ca: int = int(_node_cluster.get(ia, -1))
		if ca >= 0 and ca == int(_node_cluster.get(ib, -1)):
			var bucket: Array = edge_buckets[ca] as Array
			bucket.append(int(_index[ia]))
			bucket.append(int(_index[ib]))
			(edge_idx_buckets[ca] as Array).append(ei >> 1)
	for cid in edge_buckets:
		_cluster_edges[cid] = PackedInt32Array(edge_buckets[cid] as Array)
		_cluster_edge_indices[cid] = PackedInt32Array(edge_idx_buckets[cid] as Array)


func _build_mastery_sigils(tree: DaoDoTree) -> void:
	for d in [_sigil_cids, _sigil_pos, _sigil_index, _sigil_group, _sigil_members, _sigil_notables]:
		d.clear()
	if tree == null or _pos.is_empty():
		return
	var cache_key: int = tree.get_instance_id()
	var cached: Variant = _sigil_layout_cache.get(cache_key, null)
	if cached is Dictionary:
		var cd: Dictionary = cached as Dictionary
		if (
			int(cd.get("node_count", -1)) == _pos.size()
			and is_instance_id_valid(cache_key)
			and is_same(instance_from_id(cache_key), tree)
		):
			_sigil_cids = (cd["cids"] as PackedInt32Array).duplicate()
			_sigil_pos = (cd["pos"] as PackedVector2Array).duplicate()
			_sigil_index = (cd["index"] as Dictionary).duplicate()
			_sigil_group = (cd["group"] as Dictionary).duplicate()
			_sigil_members = (cd["members"] as Dictionary).duplicate()
			_sigil_notables = (cd["notables"] as Dictionary).duplicate()
			return
	var cell_inv: float = 0.5  # 2.0 map-unit spatial hash cell
	var node_grid: Dictionary = {}
	var edge_grid: Dictionary = {}
	var sigil_grid: Dictionary = {}
	for i in _ids.size():
		var p: Vector2 = _pos[i]
		var cell := Vector2i(int(floor(p.x * cell_inv)), int(floor(p.y * cell_inv)))
		if not node_grid.has(cell):
			node_grid[cell] = []
		(node_grid[cell] as Array).append([_ids[i], p])
	for ei in range(0, _edges.size(), 2):
		var ea: Vector2 = _edges[ei]
		var eb: Vector2 = _edges[ei + 1]
		var seg: Array = [ea, eb]
		for gx in range(int(floor(minf(ea.x, eb.x) * cell_inv)), int(floor(maxf(ea.x, eb.x) * cell_inv)) + 1):
			for gy in range(int(floor(minf(ea.y, eb.y) * cell_inv)), int(floor(maxf(ea.y, eb.y) * cell_inv)) + 1):
				var ecell := Vector2i(gx, gy)
				if not edge_grid.has(ecell):
					edge_grid[ecell] = []
				(edge_grid[ecell] as Array).append(seg)
	var min_node_sq: float = SIGIL_MIN_NODE_CLEARANCE * SIGIL_MIN_NODE_CLEARANCE
	var min_sig_sq: float = SIGIL_MIN_SIGIL_CLEARANCE * SIGIL_MIN_SIGIL_CLEARANCE
	var dirs := PackedVector2Array()
	dirs.resize(12)
	for ai in 12:
		var ang: float = float(ai) * (TAU / 12.0)
		dirs[ai] = Vector2(cos(ang), sin(ang))
	var center_radii: Array[float] = [0.55, 0.90, 1.30, 1.80]
	var notable_radii: Array[float] = [0.92, 1.25]
	var fallback_radii: Array[float] = [2.35, 2.95, 3.60]
	for cid in DaoDoMastery.non_keystone_clusters(tree):
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		var c_nodes: Array[int] = DaoDoMastery.cluster_nodes(tree, cid) if gid != "" else ([] as Array[int])
		if c_nodes.is_empty():
			continue
		var own_id_set: Dictionary = {}
		var own_pts := PackedVector2Array()
		var member_idx := PackedInt32Array()
		var sum_all := Vector2.ZERO
		for nid in c_nodes:
			if _index.has(nid):
				var idx: int = int(_index[nid])
				var np: Vector2 = _pos[idx]
				own_id_set[nid] = true
				own_pts.append(np)
				member_idx.append(idx)
				sum_all += np
		if own_pts.is_empty():
			continue
		var centroid: Vector2 = sum_all / float(own_pts.size())
		var not_pts := PackedVector2Array()
		var notable_idx := PackedInt32Array()
		var sum_not := Vector2.ZERO
		for nid in DaoDoMastery.cluster_notables(tree, cid):
			if _index.has(nid):
				var idx2: int = int(_index[nid])
				var np2: Vector2 = _pos[idx2]
				not_pts.append(np2)
				notable_idx.append(idx2)
				sum_not += np2
		var notable_c: Vector2 = (sum_not / float(not_pts.size())) if not not_pts.is_empty() else centroid
		var anchor: Vector2 = centroid
		var pr0: Vector4 = _probe_sigil_candidate(
			centroid, own_id_set, own_pts, node_grid, edge_grid, sigil_grid, cell_inv, min_node_sq, min_sig_sq
		)
		if not (pr0.x >= 0.78 and pr0.w >= 0.48 and pr0.z >= pr0.y and pr0.z >= 0.95 and pr0.y <= 1.65):
			var best: Dictionary = {
				"has": pr0.x >= 0.0,
				"sc": _score_sigil_candidate(centroid, pr0, not_pts, centroid, notable_c) if pr0.x >= 0.0 else -INF,
				"pos": centroid
			}
			var cands := PackedVector2Array([notable_c, (centroid + notable_c) * 0.5])
			for r in center_radii:
				for dvec in dirs:
					cands.append(centroid + dvec * r)
			for ni in mini(not_pts.size(), 2):
				for r in notable_radii:
					for dvec in dirs:
						cands.append(not_pts[ni] + dvec * r)
			var pick_best := func(pts: PackedVector2Array) -> void:
				for cand in pts:
					var pr: Vector4 = _probe_sigil_candidate(
						cand, own_id_set, own_pts, node_grid, edge_grid, sigil_grid, cell_inv, min_node_sq, min_sig_sq
					)
					if pr.x < 0.0:
						continue
					var sc: float = _score_sigil_candidate(cand, pr, not_pts, centroid, notable_c)
					if not bool(best["has"]) or sc > float(best["sc"]) + 1e-6:
						best["sc"] = sc
						best["pos"] = cand
						best["has"] = true
			pick_best.call(cands)
			if not bool(best["has"]):
				for r in fallback_radii:
					var fpts := PackedVector2Array()
					for dvec in dirs:
						fpts.append(centroid + dvec * r)
					pick_best.call(fpts)
					if bool(best["has"]):
						break
			anchor = best["pos"] as Vector2
		_sigil_index[cid] = _sigil_cids.size()
		_sigil_cids.append(cid)
		_sigil_pos.append(anchor)
		_sigil_group[cid] = gid
		_sigil_members[cid] = member_idx
		_sigil_notables[cid] = notable_idx
		var scell := Vector2i(int(floor(anchor.x * cell_inv)), int(floor(anchor.y * cell_inv)))
		if not sigil_grid.has(scell):
			sigil_grid[scell] = []
		(sigil_grid[scell] as Array).append(anchor)
	if _sigil_layout_cache.size() >= 16:
		_sigil_layout_cache.clear()
	_sigil_layout_cache[cache_key] = {
		"node_count": _pos.size(),
		"cids": _sigil_cids.duplicate(),
		"pos": _sigil_pos.duplicate(),
		"index": _sigil_index.duplicate(),
		"group": _sigil_group.duplicate(),
		"members": _sigil_members.duplicate(),
		"notables": _sigil_notables.duplicate()
	}


static func _dist_sq_point_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	return (
		p.distance_squared_to(a)
		if len_sq <= 1e-12
		else p.distance_squared_to(a + ab * clampf((p - a).dot(ab) / len_sq, 0.0, 1.0))
	)


static func _probe_sigil_candidate(
	p: Vector2,
	own_id_set: Dictionary,
	own_pts: PackedVector2Array,
	node_grid: Dictionary,
	edge_grid: Dictionary,
	sigil_grid: Dictionary,
	cell_inv: float,
	min_node_sq: float,
	min_sig_sq: float
) -> Vector4:
	var gx: int = int(floor(p.x * cell_inv))
	var gy: int = int(floor(p.y * cell_inv))
	var d_nd_sq: float = 1e18
	var d_for_sq: float = 1e18
	var d_ed_sq: float = 1e18
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var cell := Vector2i(gx + dx, gy + dy)
			if node_grid.has(cell):
				for item in node_grid[cell] as Array:
					var d2: float = p.distance_squared_to(item[1] as Vector2)
					if d2 < min_node_sq:
						return Vector4(-1.0, 0.0, 0.0, 0.0)
					if d2 < d_nd_sq:
						d_nd_sq = d2
					if not own_id_set.has(int(item[0])) and d2 < d_for_sq:
						d_for_sq = d2
			if sigil_grid.has(cell):
				for sp in sigil_grid[cell] as Array:
					if p.distance_squared_to(sp as Vector2) < min_sig_sq:
						return Vector4(-1.0, 0.0, 0.0, 0.0)
			if edge_grid.has(cell):
				for seg in edge_grid[cell] as Array:
					var de2: float = _dist_sq_point_segment(p, seg[0] as Vector2, seg[1] as Vector2)
					if de2 < d_ed_sq:
						d_ed_sq = de2
	var d_own_sq: float = 1e18
	for op in own_pts:
		var do2: float = p.distance_squared_to(op)
		if do2 < d_own_sq:
			d_own_sq = do2
	if d_own_sq < d_nd_sq:
		d_nd_sq = d_own_sq
	return Vector4(
		sqrt(d_nd_sq) if d_nd_sq < 1e17 else 3.0,
		sqrt(d_own_sq) if d_own_sq < 1e17 else 3.0,
		sqrt(d_for_sq) if d_for_sq < 1e17 else 3.0,
		sqrt(d_ed_sq) if d_ed_sq < 1e17 else 3.0
	)


static func _score_sigil_candidate(
	p: Vector2, pr: Vector4, not_pts: PackedVector2Array, centroid: Vector2, notable_c: Vector2
) -> float:
	var d_notc: float = p.distance_to(notable_c)
	var d_not_avg: float = d_notc
	if not not_pts.is_empty():
		var sum_n: float = 0.0
		for np in not_pts:
			sum_n += p.distance_to(np)
		d_not_avg = sum_n / float(not_pts.size())
	return (
		minf(pr.w, 0.70) * 6.0
		- maxf(0.0, 0.48 - pr.w) * 32.0
		+ minf(pr.z - pr.y, 1.0) * 5.0
		- maxf(0.0, pr.y - pr.z) * 20.0
		+ minf(pr.z, 1.50) * 2.2
		+ minf(pr.x, 1.10) * 1.8
		- absf(pr.y - 1.00) * 2.2
		- d_not_avg * 1.35
		- minf(p.distance_to(centroid), 2.5) * 0.90
		- minf(d_notc, 2.5) * 0.70
	)


func _active_mastery_cids() -> Array:
	var out: Array = _mastery_committed.keys()
	for pk in _mastery_planned:
		if not _mastery_committed.has(pk):
			out.append(pk)
	return out


func _target_notables(cid: int) -> PackedInt32Array:
	var nots: PackedInt32Array = _sigil_notables.get(cid, PackedInt32Array()) as PackedInt32Array
	var out := PackedInt32Array()
	for idx in nots:
		if idx >= 0 and idx < _ids.size() and (_open.has(_ids[idx]) or _planned.has(_ids[idx])):
			out.append(idx)
	return nots if out.is_empty() else out


func _mastery_hot_col(cid: int, accent: Color) -> Color:
	if _mastery_committed.has(cid) or _mastery_unlocked.has(cid):
		return Color("#FFE89C") if (_mastery_committed.has(cid) or not _mastery_planned.has(cid)) else Color("#B5E2FF")
	return Color("#B5E2FF") if _mastery_planned.has(cid) else accent.lightened(0.32)


func _draw_normal_mastery_edge_auras(view: Rect2) -> void:
	if _mastery_committed.is_empty() and _mastery_planned.is_empty():
		return
	var aura_comm := PackedVector2Array()
	var aura_plan := PackedVector2Array()
	for raw_cid in _active_mastery_cids():
		var cid: int = int(raw_cid)
		var is_committed: bool = _mastery_committed.has(cid)
		var e_indices: PackedInt32Array = _cluster_edge_indices.get(cid, PackedInt32Array()) as PackedInt32Array
		for edge_i in e_indices:
			var i2: int = edge_i * 2
			var id_a: int = _edge_ids[i2]
			var id_b: int = _edge_ids[i2 + 1]
			if not ((_open.has(id_a) or _planned.has(id_a)) and (_open.has(id_b) or _planned.has(id_b))):
				continue
			if not (view.has_point(_edges[i2]) or view.has_point(_edges[i2 + 1]) or view.has_point(_edge_mid_w[edge_i])):
				continue
			var dst: PackedVector2Array = aura_comm if is_committed else aura_plan
			_append_edge_screen_segs(edge_i, dst)
	var eff_scale: float = _scale / VISUAL_SPREAD
	if not aura_plan.is_empty():
		draw_multiline(aura_plan, Color("#9FD3FF", 0.45), maxf(3.8, eff_scale * 0.40))
	if not aura_comm.is_empty():
		draw_multiline(aura_comm, Color("#FFE08A", 0.42), maxf(4.2, eff_scale * 0.44))


func _draw_normal_mastery_marks(view: Rect2, icons_on: bool) -> void:
	if _mastery_committed.is_empty() and _mastery_planned.is_empty():
		return
	for raw_cid in _active_mastery_cids():
		var cid: int = int(raw_cid)
		var accent: Color = mastery_accent_colour(str(_sigil_group.get(cid, "")))
		for idx in _target_notables(cid):
			_draw_notable_mastery_crest(idx, _mastery_committed.has(cid), accent, view, icons_on, true)


func _draw_notable_mastery_crest(
	idx: int, is_committed: bool, accent: Color, view: Rect2, icons_on: bool, draw_shimmer: bool
) -> void:
	if idx < 0 or idx >= _pos.size() or not view.has_point(_pos[idx]):
		return
	var sp: Vector2 = to_screen(_pos[idx])
	var rr: float = (_icon_d(_ids[idx], "notable") * 0.5 if icons_on else _dot_r("notable")) * _scale
	if draw_shimmer:
		var eff_scale: float = _scale / VISUAL_SPREAD
		draw_arc(
			sp,
			rr + maxf(2.0, eff_scale * 0.06),
			0.0,
			TAU,
			40,
			Color("#F6D478", 0.82) if is_committed else Color("#9FD3FF", 0.85),
			maxf(1.8, eff_scale * 0.045)
		)
	var cp: Vector2 = sp + Vector2(0.0, -rr)
	var cr: float = clampf(rr * 0.30, 4.5, 11.5)
	draw_circle(cp, cr * 1.45, Color("#E9C46A", 0.38) if is_committed else Color("#7FC8FF", 0.34))
	draw_colored_polygon(
		_regular_polygon(cp, cr, 4, 0.0), Color(accent.darkened(0.32), 0.98) if is_committed else Color("#142A3E", 0.98)
	)
	draw_polyline(_closed_polygon(cp, cr, 4, 0.0), Color("#FFE89C") if is_committed else Color("#9FD3FF"), 1.8)
	draw_colored_polygon(_regular_polygon(cp, cr * 0.46, 4, 0.0), Color("#FFF7DF" if is_committed else "#E4F5FF", 0.98))


func _draw_mastery_mode_edges(view: Rect2) -> void:
	if _sigil_group.is_empty():
		return
	var pulse_a: float = _mastery_pulse_a()
	for raw_cid in _sigil_group:
		var cid: int = int(raw_cid)
		if cid != _hover_mastery and cid != _sel_mastery:
			_draw_mastery_cluster_edge_set(cid, view, pulse_a, false)
	for hot_cid in [_sel_mastery, _hover_mastery]:
		if hot_cid >= 0 and _sigil_group.has(hot_cid) and not (hot_cid == _hover_mastery and hot_cid == _sel_mastery):
			_draw_mastery_cluster_edge_set(hot_cid, view, pulse_a, true)


func _draw_mastery_cluster_edge_set(cid: int, view: Rect2, pulse_a: float, is_hot: bool) -> void:
	var e_indices: PackedInt32Array = _cluster_edge_indices.get(cid, PackedInt32Array()) as PackedInt32Array
	if e_indices.is_empty():
		return
	var segs := PackedVector2Array()
	for edge_i in e_indices:
		var i2: int = edge_i * 2
		if view.has_point(_edges[i2]) or view.has_point(_edges[i2 + 1]) or view.has_point(_edge_mid_w[edge_i]):
			_append_edge_screen_segs(edge_i, segs)
	if segs.is_empty():
		return
	var eff_scale: float = _scale / VISUAL_SPREAD
	var accent: Color = mastery_accent_colour(str(_sigil_group.get(cid, "")))
	if is_hot:
		var hot_col: Color = _mastery_hot_col(cid, accent)
		draw_multiline(segs, Color(hot_col, 0.42), maxf(7.5, eff_scale * 0.56))
		draw_multiline(segs, Color(hot_col, 0.98), maxf(2.8, eff_scale * 0.24))
	elif _mastery_committed.has(cid):
		draw_multiline(segs, Color("#F3CE74", 0.32), maxf(5.5, eff_scale * 0.44))
		draw_multiline(segs, Color("#F3CE74", 0.85), maxf(2.4, eff_scale * 0.22))
	elif _mastery_planned.has(cid):
		draw_multiline(segs, Color("#9FD3FF", 0.34), maxf(5.5, eff_scale * 0.44))
		draw_multiline(segs, Color("#9FD3FF", 0.88), maxf(2.4, eff_scale * 0.22))
	elif _mastery_unlocked.has(cid):
		var ucol: Color = Color("#E9C46A") if _mastery_remaining > 0 else Color("#C4A56B")
		var ua: float = (0.48 + 0.42 * pulse_a) if _mastery_remaining > 0 else 0.55
		draw_multiline(segs, Color(ucol, ua * 0.38), maxf(5.2, eff_scale * 0.40))
		draw_multiline(segs, Color(ucol, ua), maxf(2.2, eff_scale * 0.20))
	else:
		draw_multiline(segs, Color(accent, 0.24), maxf(1.6, eff_scale * 0.14))


func _draw_mastery_mode_nodes(view: Rect2, icons_on: bool) -> void:
	if _sigil_group.is_empty():
		return
	var pulse_a: float = _mastery_pulse_a()
	for raw_cid in _sigil_group:
		var cid: int = int(raw_cid)
		if (
			cid != _hover_mastery
			and cid != _sel_mastery
			and (_mastery_committed.has(cid) or _mastery_planned.has(cid) or _mastery_unlocked.has(cid))
		):
			_draw_mastery_mode_cluster_nodes(cid, view, icons_on, pulse_a, false)
	for hot_cid in [_sel_mastery, _hover_mastery]:
		if hot_cid >= 0 and _sigil_group.has(hot_cid) and not (hot_cid == _hover_mastery and hot_cid == _sel_mastery):
			_draw_mastery_mode_cluster_nodes(hot_cid, view, icons_on, pulse_a, true)


func _draw_mastery_mode_cluster_nodes(cid: int, view: Rect2, icons_on: bool, pulse_a: float, is_hot: bool) -> void:
	var members: PackedInt32Array = _sigil_members.get(cid, PackedInt32Array()) as PackedInt32Array
	if members.is_empty():
		return
	var is_committed: bool = _mastery_committed.has(cid)
	var is_planned: bool = _mastery_planned.has(cid)
	var is_unlocked: bool = _mastery_unlocked.has(cid)
	var accent: Color = mastery_accent_colour(str(_sigil_group.get(cid, "")))
	var hot_col: Color = _mastery_hot_col(cid, accent)
	var unlk_a: float = (0.38 + 0.46 * pulse_a) if _mastery_remaining > 0 else 0.45
	for idx in members:
		if idx < 0 or idx >= _pos.size() or not view.has_point(_pos[idx]):
			continue
		var sp: Vector2 = to_screen(_pos[idx])
		var rr: float = (_icon_d(_ids[idx], _kind[idx]) * 0.5 if icons_on else _dot_r(_kind[idx])) * _scale
		if is_hot:
			draw_arc(sp, rr + 3.5, 0.0, TAU, 40, Color(hot_col, 0.38), 5.0)
			draw_arc(sp, rr + 2.5, 0.0, TAU, 40, Color(hot_col, 0.96), 2.4)
		elif is_committed:
			draw_arc(sp, rr + 2.0, 0.0, TAU, 36, Color("#F3CE74", 0.70), 1.8)
		elif is_planned:
			draw_arc(sp, rr + 2.0, 0.0, TAU, 36, Color("#9FD3FF", 0.78), 1.8)
		elif is_unlocked:
			draw_arc(sp, rr + 2.2, 0.0, TAU, 36, Color("#E9C46A", unlk_a), 2.0)
	if is_committed or is_planned:
		for idx in _target_notables(cid):
			_draw_notable_mastery_crest(idx, is_committed, accent, view, icons_on, false)


func _draw_mastery_tethers(view: Rect2) -> void:
	if not show_mastery_sigils:
		return
	ensure_mastery_sigils()
	if _sigil_cids.is_empty():
		return
	var show_unlocked: bool = _scale >= icons_from * 0.45
	for i in _sigil_cids.size():
		var cid: int = _sigil_cids[i]
		var is_committed: bool = _mastery_committed.has(cid)
		var is_planned: bool = _mastery_planned.has(cid)
		var is_unlocked: bool = _mastery_unlocked.has(cid)
		var is_hot: bool = cid == _hover_mastery or cid == _sel_mastery
		if not (is_committed or is_planned or is_hot or (is_unlocked and show_unlocked)):
			continue
		var not_indices: PackedInt32Array = _sigil_notables.get(cid, PackedInt32Array()) as PackedInt32Array
		if not_indices.is_empty():
			continue
		var w: Vector2 = _sigil_pos[i]
		var sp: Vector2 = to_screen(w)
		var line_col: Color = (
			Color("#E9C46A", 0.90 if is_hot else 0.52)
			if is_committed
			else (
				Color("#9FD3FF", 0.90 if is_hot else 0.54)
				if is_planned
				else (
					Color("#D8B464", 0.88 if is_hot else 0.38)
					if is_unlocked
					else Color(mastery_accent_colour(str(_sigil_group.get(cid, ""))).lightened(0.18), 0.72)
				)
			)
		)
		var line_w: float = (
			(2.2 if is_hot else 1.6)
			if (is_committed or is_planned)
			else ((2.1 if is_hot else 1.4) if is_unlocked else 1.6)
		)
		var draw_mid_dot: bool = is_hot or is_committed or is_planned
		for ni in mini(not_indices.size(), 4):
			var idx: int = not_indices[ni]
			if idx < 0 or idx >= _pos.size() or not (view.has_point(w) or view.has_point(_pos[idx])):
				continue
			var np_s: Vector2 = to_screen(_pos[idx])
			draw_line(sp, np_s, line_col, line_w)
			if draw_mid_dot:
				draw_circle((sp + np_s) * 0.5, 2.0, line_col)


func _draw_mastery_cluster_halo(view: Rect2, icons_on: bool) -> void:
	var hot_cid: int = _sel_mastery if _sel_mastery >= 0 else _hover_mastery
	if hot_cid < 0 or not _sigil_members.has(hot_cid):
		return
	var members: PackedInt32Array = _sigil_members[hot_cid] as PackedInt32Array
	if members.is_empty():
		return
	var ring_col: Color = (
		Color("#F6D782", 0.80)
		if (_mastery_committed.has(hot_cid) or _mastery_unlocked.has(hot_cid))
		else (
			Color("#9FD3FF", 0.80)
			if _mastery_planned.has(hot_cid)
			else Color(mastery_accent_colour(str(_sigil_group.get(hot_cid, ""))).lightened(0.25), 0.80)
		)
	)
	var eff_scale: float = _scale / VISUAL_SPREAD
	for idx in members:
		if idx < 0 or idx >= _pos.size() or not view.has_point(_pos[idx]):
			continue
		var rr: float = (_icon_d(_ids[idx], _kind[idx]) * 0.5 if icons_on else _dot_r(_kind[idx])) * _scale
		draw_arc(to_screen(_pos[idx]), rr + maxf(2.0, eff_scale * 0.08), 0.0, TAU, 36, ring_col, 2.2)


func _draw_mastery_sigils(view: Rect2) -> void:
	if not show_mastery_sigils:
		return
	ensure_mastery_sigils()
	if _sigil_cids.is_empty():
		return
	var show_locked: bool = _scale >= icons_from * 0.75
	var show_unlocked: bool = _scale >= icons_from * 0.45
	var pulse_a: float = _mastery_pulse_a()
	var rad: float = clampf(SIGIL_RADIUS_WORLD * _scale / VISUAL_SPREAD, 4.5, 20.0)
	for i in _sigil_cids.size():
		var w: Vector2 = _sigil_pos[i]
		if not view.has_point(w):
			continue
		var cid: int = _sigil_cids[i]
		var is_committed: bool = _mastery_committed.has(cid)
		var is_planned: bool = _mastery_planned.has(cid)
		var is_unlocked: bool = _mastery_unlocked.has(cid)
		if not (is_committed or is_planned or (is_unlocked and show_unlocked) or show_locked):
			continue
		drawn_sigils += 1
		var sp: Vector2 = to_screen(w)
		var accent: Color = mastery_accent_colour(str(_sigil_group.get(cid, "")))
		var is_hot: bool = cid == _hover_mastery or cid == _sel_mastery
		if is_committed:
			var sr: float = maxf(rad * 1.35, 7.0)
			draw_circle(sp, sr * 1.58, Color("#E3B860", 0.38))
			draw_colored_polygon(_regular_polygon(sp, sr, 8, PI / 8.0), Color(accent.darkened(0.22), 0.97))
			draw_polyline(_closed_polygon(sp, sr, 8, PI / 8.0), Color("#FFE08A"), maxf(2.6, sr * 0.25))
			draw_polyline(_closed_polygon(sp, sr * 0.76, 8, PI / 8.0), Color("#F3CE74", 0.85), 1.2)
			draw_colored_polygon(_regular_polygon(sp, sr * 0.50, 4, 0.0), Color("#FFF7DF", 0.98))
		elif is_planned:
			var pr: float = maxf(rad * 1.28, 6.5)
			draw_circle(sp, pr * 1.50, Color("#7FC8FF", 0.28))
			draw_colored_polygon(_regular_polygon(sp, pr, 8, PI / 8.0), Color("#122638", 0.96))
			draw_polyline(_closed_polygon(sp, pr, 8, PI / 8.0), Color("#9FD3FF"), maxf(2.4, pr * 0.24))
			draw_colored_polygon(_regular_polygon(sp, pr * 0.52, 4, 0.0), Color(accent, 0.96))
			draw_polyline(_closed_polygon(sp, pr * 1.36, 8, PI / 8.0), Color("#9FD3FF", 0.78), 1.6)
		elif is_unlocked:
			var ur: float = maxf(rad * 1.22, 6.0)
			if _mastery_remaining > 0:
				draw_circle(sp, ur * 1.48, Color("#E9C46A", 0.14 + 0.16 * pulse_a))
			draw_colored_polygon(_regular_polygon(sp, ur, 8, PI / 8.0), Color("#23170F", 0.95))
			draw_polyline(
				_closed_polygon(sp, ur, 8, PI / 8.0),
				Color("#F2CE74") if _mastery_remaining > 0 else Color("#C8AA70", 0.88),
				maxf(2.2, ur * 0.22) if _mastery_remaining > 0 else maxf(1.8, ur * 0.19)
			)
			draw_colored_polygon(_regular_polygon(sp, ur * 0.48, 4, 0.0), Color(accent, 0.95))
			if _mastery_remaining > 0:
				draw_polyline(
					_closed_polygon(sp, ur * 1.38, 8, PI / 8.0), Color("#F2CE74", pulse_a), maxf(1.6, ur * 0.18)
				)
		else:
			var lr: float = maxf(rad * 0.86, 4.0)
			draw_colored_polygon(_regular_polygon(sp, lr, 8, PI / 8.0), Color("#120D0A", 0.48 if is_hot else 0.24))
			draw_polyline(_closed_polygon(sp, lr, 8, PI / 8.0), Color("#9A845C", 0.72 if is_hot else 0.36), 1.2)
			draw_polyline(_closed_polygon(sp, lr * 0.42, 4, 0.0), Color(accent, 0.68 if is_hot else 0.34), 1.1)
		if is_hot:
			draw_polyline(
				_closed_polygon(sp, maxf(rad * 1.62, 8.5), 8, PI / 8.0),
				Color(1.0, 1.0, 1.0, 0.92 if cid == _sel_mastery else 0.68),
				1.8
			)


static func _regular_polygon(center: Vector2, radius: float, sides: int, rot: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(sides)
	var step: float = TAU / float(sides)
	for k in sides:
		var a: float = rot + float(k) * step
		pts[k] = center + Vector2(cos(a) * radius, sin(a) * radius)
	return pts


static func _closed_polygon(center: Vector2, radius: float, sides: int, rot: float = 0.0) -> PackedVector2Array:
	var pts: PackedVector2Array = _regular_polygon(center, radius, sides, rot)
	pts.append(pts[0])
	return pts


func _icon_d(id: int, k: String) -> float:
	return float(icon_d.get(str(_icon[id][2]) if _icon.has(id) else k, 0.68)) / VISUAL_SPREAD


func _dot_r(k: String) -> float:
	return float({"start": 0.74, "keystone": 0.66, "capability": 0.48, "notable": 0.44, "small": 0.25, "road": 0.21}.get(k, 0.25))


func _dot_r_for(i: int, k: String) -> float:
	if i >= 0 and i < _is_cap.size() and _is_cap[i] == 1:
		return 0.48
	return _dot_r(k)


func _dot_min_px(i: int, k: String) -> float:
	if i >= 0 and i < _is_cap.size() and _is_cap[i] == 1:
		return 2.3
	match k:
		"start":
			return 3.8
		"keystone":
			return 3.2
		"capability":
			return 2.3
		"notable":
			return 2.1
		"road":
			return 0.85
		_:
			return 1.05


## Resolves far-zoom dot styling (`is_capability`, `color`, `min_px`, `world_r`) for [param node_id] (for tests).
func dot_style_for_node(node_id: int) -> Dictionary:
	if not _index.has(node_id):
		return {}
	var idx: int = int(_index[node_id])
	var k: String = str(_kind[idx])
	var is_cap: bool = idx < _is_cap.size() and _is_cap[idx] == 1
	return {
		"is_capability": is_cap,
		"color": _dot_colour(idx, k),
		"min_px": _dot_min_px(idx, k),
		"world_r": _dot_r_for(idx, k),
	}


func _land_ring_colour(i: int, default_col: Color) -> Color:
	if not colourblind or i < 0 or i >= _area.size():
		return default_col
	var a: String = _area[i]
	if a in ["el:moc", "border:moc:thuy", "border:thuy:moc"]:
		return CB_WOOD_COLOUR
	if a in ["el:hoa", "border:hoa:tho", "border:tho:hoa"]:
		return CB_FIRE_COLOUR
	return CB_WOOD_COLOUR.lerp(CB_FIRE_COLOUR, 0.5) if a in ["border:moc:hoa", "border:hoa:moc"] else default_col


## Public helper returning the rendered land ring colour for [param area] under current colorblind state (for tests).
func land_ring_colour_for_area(area: String, default_col: Color = Color.WHITE) -> Color:
	if not colourblind:
		return default_col
	if area == "el:moc":
		return CB_WOOD_COLOUR
	if area == "el:hoa":
		return CB_FIRE_COLOUR
	return CB_WOOD_COLOUR.lerp(CB_FIRE_COLOUR, 0.5) if area in ["border:moc:hoa", "border:hoa:moc"] else default_col


func _dot_colour(i: int, k: String) -> Color:
	if i >= 0 and i < _is_cap.size() and _is_cap[i] == 1:
		return CAPABILITY_DOT_COLOUR
	if colourblind and k == "small" and i >= 0 and i < _area.size():
		if _area[i] == "el:moc":
			return CB_WOOD_COLOUR
		if _area[i] == "el:hoa":
			return CB_FIRE_COLOUR
	match k:
		"notable":
			return _c("notable")
		"capability":
			return CAPABILITY_DOT_COLOUR
		"keystone":
			return _c("key")
		"start":
			return _c("start")
		"small":
			if _fam_of_cluster.has(_cluster[i]):
				var fam: String = str(_fam_of_cluster[_cluster[i]])
				return (
					Color.from_string(str(CB_FAM_COLOURS[fam]), _c("dot"))
					if (colourblind and CB_FAM_COLOURS.has(fam))
					else _c("fam_" + fam)
				)
	return _c("dot")


func _draw_land_watermarks() -> void:
	var wm_a: float = clampf((14.0 - _scale) / 8.0, 0.0, 0.72)
	if wm_a <= 0.01:
		return
	var font: Font = get_theme_font(&"font", &"HeadingLabel")
	if font == null:
		font = get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	if font == null:
		return
	var l: Loc = _loc()
	var use_vi: bool = l != null and l.active_locale().begins_with("vi")
	var fsize: int = clampi(int(roundf(maxf(15.0, _scale * 3.4 / VISUAL_SPREAD))), 15, 30)
	var ascent: float = font.get_ascent(fsize)
	var descent: float = font.get_descent(fsize)
	var y_off: float = (ascent - descent) * 0.5
	var bounds_pad := Rect2(Vector2(-160.0, -40.0), size + Vector2(320.0, 80.0))
	var outline_col := Color(0.015, 0.024, 0.048, minf(0.95, wm_a * 1.18))
	var outline_px: int = 5 if fsize >= 20 else 4
	for entry in _LAND_WATERMARKS:
		var d: Dictionary = entry as Dictionary
		var sp: Vector2 = to_screen(d["pos"] as Vector2)
		if not bounds_pad.has_point(sp):
			continue
		var key: String = str(d["key"])
		var label: String = "%s %s" % [str(d["han"]), str(d["vi"] if use_vi else d["en"])]
		var col: Color = Color.from_string(str(d["color"]), Color.WHITE)
		if colourblind:
			if key == "moc":
				col = CB_WOOD_COLOUR
			elif key == "hoa":
				col = CB_FIRE_COLOUR
		col = col.lightened(0.16)
		var tsize: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var baseline := Vector2(sp.x - tsize.x * 0.5, sp.y + y_off)
		draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, outline_px, outline_col)
		draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(col, wm_a))


func _family_of(stat: String) -> String:
	for f in families:
		if Array(families[f]).has(stat):
			return str(f)
	return "craft"


func _c(role: String) -> Color:
	return Color.from_string(str(colours.get(role, DEFAULTS.get(role, "#ff00ff"))), Color.MAGENTA)


static func _set_of(ids: Array) -> Dictionary:
	var d: Dictionary = {}
	for i in ids:
		d[int(i)] = true
	return d


func _cluster_halo_pos(cid: int) -> Vector2:
	if _sigil_index.has(cid):
		var si: int = int(_sigil_index[cid])
		if si >= 0 and si < _sigil_pos.size():
			return _sigil_pos[si]
	if _cluster_centroid.has(cid):
		return _cluster_centroid[cid] as Vector2
	return Vector2.INF


func _draw_sky_layer(layer: Control) -> void:
	_sync_sky_shader()
	if layer.material is ShaderMaterial:
		layer.draw_rect(Rect2(Vector2.ZERO, layer.size), Color.WHITE)
		return
	layer.draw_rect(Rect2(Vector2.ZERO, layer.size), _c("map"))
	if _bounds.size == Vector2.ZERO:
		return
	var glow_c: Vector2 = to_screen(_bounds.get_center())
	var glow_r: float = _bounds.size.length() * 0.5 * _scale
	for k in 6:
		layer.draw_circle(glow_c, glow_r * (1.0 - k * 0.15), Color(_c("map_glow"), 0.10))


func _get_or_build_motif_beam_mesh(width_w: float, alpha: float) -> ArrayMesh:
	var cnt: int = _w_motif_flat_a.size()
	if cnt == 0 or width_w <= 1e-5 or alpha <= 0.002:
		return null
	var key := Vector3(float(_edge_topo_ver), snappedf(width_w, 0.0001), snappedf(alpha, 0.001))
	if _cached_motif_beam_mesh != null and _cached_motif_beam_key == key:
		return _cached_motif_beam_mesh
	var half_w: float = width_w * 0.5
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(cnt * 4)
	uvs.resize(cnt * 4)
	cols.resize(cnt * 4)
	indices.resize(cnt * 6)
	var uv00 := Vector2(0.0, 0.0)
	var uv10 := Vector2(1.0, 0.0)
	var uv11 := Vector2(1.0, 1.0)
	var uv01 := Vector2(0.0, 1.0)
	for s in cnt:
		var a: Vector2 = _w_motif_flat_a[s]
		var b: Vector2 = _w_motif_flat_b[s]
		var n_off: Vector2 = _w_motif_flat_n[s] * half_w
		var mc: Color = _w_motif_flat_c[s]
		var col := Color(mc.r, mc.g, mc.b, alpha)
		var v0: int = s * 4
		var i0: int = s * 6
		verts[v0] = a - n_off
		verts[v0 + 1] = b - n_off
		verts[v0 + 2] = b + n_off
		verts[v0 + 3] = a + n_off
		uvs[v0] = uv00
		uvs[v0 + 1] = uv10
		uvs[v0 + 2] = uv11
		uvs[v0 + 3] = uv01
		cols[v0] = col
		cols[v0 + 1] = col
		cols[v0 + 2] = col
		cols[v0 + 3] = col
		indices[i0] = v0
		indices[i0 + 1] = v0 + 1
		indices[i0 + 2] = v0 + 2
		indices[i0 + 3] = v0
		indices[i0 + 4] = v0 + 2
		indices[i0 + 5] = v0 + 3
	_cached_motif_beam_mesh = _make_mesh_from_quads(verts, uvs, cols, indices)
	_cached_motif_beam_key = key
	return _cached_motif_beam_mesh


static func _append_beam_quads_world(
	segs: PackedVector2Array,
	width_w: float,
	col: Color,
	min_len_w: float,
	verts: Array,
	uvs: Array,
	cols: Array,
	indices: Array
) -> void:
	if segs.is_empty() or width_w <= 1e-5 or col.a <= 0.002:
		return
	var half_w: float = width_w * 0.5
	for i in range(0, segs.size(), 2):
		var a: Vector2 = segs[i]
		var b: Vector2 = segs[i + 1]
		var delta: Vector2 = b - a
		var slen: float = delta.length()
		if slen <= min_len_w:
			continue
		var inv_l: float = half_w / slen
		var n_off := Vector2(-delta.y * inv_l, delta.x * inv_l)
		var v0: int = verts.size()
		verts.append(a - n_off)
		verts.append(b - n_off)
		verts.append(b + n_off)
		verts.append(a + n_off)
		uvs.append(Vector2(0.0, 0.0))
		uvs.append(Vector2(1.0, 0.0))
		uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 1.0))
		cols.append(col)
		cols.append(col)
		cols.append(col)
		cols.append(col)
		indices.append(v0)
		indices.append(v0 + 1)
		indices.append(v0 + 2)
		indices.append(v0)
		indices.append(v0 + 2)
		indices.append(v0 + 3)


static func _append_disc_quad_world(
	center: Vector2, half_d: float, col: Color, verts: Array, uvs: Array, cols: Array, indices: Array
) -> void:
	var v0: int = verts.size()
	verts.append(Vector2(center.x - half_d, center.y - half_d))
	verts.append(Vector2(center.x + half_d, center.y - half_d))
	verts.append(Vector2(center.x + half_d, center.y + half_d))
	verts.append(Vector2(center.x - half_d, center.y + half_d))
	uvs.append(Vector2(0.0, 0.0))
	uvs.append(Vector2(1.0, 0.0))
	uvs.append(Vector2(1.0, 1.0))
	uvs.append(Vector2(0.0, 1.0))
	cols.append(col)
	cols.append(col)
	cols.append(col)
	cols.append(col)
	indices.append(v0)
	indices.append(v0 + 1)
	indices.append(v0 + 2)
	indices.append(v0)
	indices.append(v0 + 2)
	indices.append(v0 + 3)


func _ensure_static_halo(icons_on: bool, lod_alpha: float) -> void:
	if not _static_halo_rid.is_valid():
		return
	if _pos.is_empty() or size.x <= 1.0 or size.y <= 1.0:
		RenderingServer.canvas_item_clear(_static_halo_rid)
		_static_halo_meshes.clear()
		return
	var cb_changed: bool = _cached_halo_cb != colourblind
	if cb_changed:
		_invalidate_edge_topology()
	var needs_rebuild: bool = (
		_static_halo_dirty
		or _edge_topo_dirty
		or absf(_scale - _cached_halo_scale) > 1e-6
		or icons_on != _cached_halo_icons_on
		or cb_changed
		or _gate_open != _cached_halo_gate
		or _mastery_mode != _cached_halo_mastery
	)
	if not needs_rebuild:
		return

	_ensure_edge_topology()
	_static_halo_dirty = false
	_cached_halo_scale = _scale
	_cached_halo_icons_on = icons_on
	_cached_halo_cb = colourblind
	_cached_halo_gate = _gate_open
	_cached_halo_mastery = _mastery_mode
	static_rebuilds += 1

	RenderingServer.canvas_item_clear(_static_halo_rid)
	_static_halo_meshes.clear()

	var inv_s: float = 1.0 / maxf(_scale, 1e-4)
	var eff_scale: float = _scale / VISUAL_SPREAD
	var min_len_w: float = 0.25 * inv_s
	var beam_tex: ImageTexture = _get_edge_beam_tex()
	var disc_tex: ImageTexture = _get_soft_disc_tex()

	# 1. Colored motif additive glows (1 ArrayMesh when icons_on, else batched multiline)
	if not _w_motif_segs.is_empty():
		var use_soft_motif: bool = _scale >= icons_from
		var motif_glow_w: float = clampf(eff_scale * (0.30 if use_soft_motif else 0.28), 2.8, 10.5) * inv_s
		var motif_glow_a: float = (0.08 if _mastery_mode else (0.24 if use_soft_motif else 0.22)) * lod_alpha
		if use_soft_motif:
			var m_mesh: ArrayMesh = _get_or_build_motif_beam_mesh(motif_glow_w, motif_glow_a)
			if m_mesh != null and beam_tex != null:
				RenderingServer.canvas_item_add_mesh(
					_static_halo_rid, m_mesh.get_rid(), Transform2D.IDENTITY, Color.WHITE, beam_tex.get_rid()
				)
		else:
			for mi in _w_motif_segs.size():
				var msegs: PackedVector2Array = _w_motif_segs[mi] as PackedVector2Array
				if msegs.is_empty():
					continue
				var mc: Color = _w_motif_cols[mi]
				RenderingServer.canvas_item_add_multiline(
					_static_halo_rid, msegs, PackedColorArray([Color(mc.r, mc.g, mc.b, motif_glow_a)]), motif_glow_w
				)

	# 2. Combined active Gaussian beams (frontier + route + plan + gold wide + gold hot -> 1 ArrayMesh!)
	var b_verts: Array = []
	var b_uvs: Array = []
	var b_cols: Array = []
	var b_idx: Array = []
	var d_verts: Array = []
	var d_uvs: Array = []
	var d_cols: Array = []
	var d_idx: Array = []

	if not _w_frontier_segs.is_empty():
		var fw_w: float = clampf(eff_scale * 0.34, 4.0, 12.0) * inv_s
		var fcol := Color(FRONTIER_GLOW_COLOUR, (0.10 if _mastery_mode else 0.25) * lod_alpha)
		_append_beam_quads_world(_w_frontier_segs, fw_w, fcol, min_len_w, b_verts, b_uvs, b_cols, b_idx)
	if not _w_route_segs.is_empty():
		var rw_w: float = maxf(5.5, eff_scale * 0.48) * inv_s
		var rcol := Color(ROUTE_GLOW_COLOUR, (0.18 if _mastery_mode else 0.45) * lod_alpha)
		_append_beam_quads_world(_w_route_segs, rw_w, rcol, min_len_w, b_verts, b_uvs, b_cols, b_idx)
		var rcap_col := Color(rcol.r, rcol.g, rcol.b, rcol.a * 0.78)
		var rcap_half: float = rw_w * 0.525
		for pt in _w_route_caps:
			_append_disc_quad_world(pt, rcap_half, rcap_col, d_verts, d_uvs, d_cols, d_idx)
	if not _w_plan_segs.is_empty():
		var pw_w: float = maxf(6.0, eff_scale * 0.52) * inv_s
		var pcol := Color(PLAN_GLOW_COLOUR, (0.20 if _mastery_mode else 0.50) * lod_alpha)
		_append_beam_quads_world(_w_plan_segs, pw_w, pcol, min_len_w, b_verts, b_uvs, b_cols, b_idx)
		var pcap_col := Color(pcol.r, pcol.g, pcol.b, pcol.a * 0.78)
		var pcap_half: float = pw_w * 0.525
		for pt in _w_plan_caps:
			_append_disc_quad_world(pt, pcap_half, pcap_col, d_verts, d_uvs, d_cols, d_idx)
	if not _w_gold_segs.is_empty():
		var gw_w: float = maxf(8.0, eff_scale * 0.68) * inv_s
		var gw_col := Color(MOLTEN_GOLD_WIDE, (0.20 if _mastery_mode else 0.52) * lod_alpha)
		_append_beam_quads_world(_w_gold_segs, gw_w, gw_col, min_len_w, b_verts, b_uvs, b_cols, b_idx)
		var gw_cap_col := Color(gw_col.r, gw_col.g, gw_col.b, gw_col.a * 0.78)
		var gw_cap_half: float = gw_w * 0.525
		for pt in _w_gold_caps:
			_append_disc_quad_world(pt, gw_cap_half, gw_cap_col, d_verts, d_uvs, d_cols, d_idx)

		var gh_w: float = maxf(4.2, eff_scale * 0.34) * inv_s
		var gh_col := Color(MOLTEN_GOLD_HOT, (0.18 if _mastery_mode else 0.48) * lod_alpha)
		_append_beam_quads_world(_w_gold_segs, gh_w, gh_col, min_len_w, b_verts, b_uvs, b_cols, b_idx)
		var gh_cap_col := Color(gh_col.r, gh_col.g, gh_col.b, gh_col.a * 0.78)
		var gh_cap_half: float = gh_w * 0.525
		for pt in _w_gold_caps:
			_append_disc_quad_world(pt, gh_cap_half, gh_cap_col, d_verts, d_uvs, d_cols, d_idx)

	# 2a. Subtle pale-silver-gold soft radial glow behind the 18 Chaos Gate seal medallions
	if icons_on and not _gate_open and not _mastery_mode and not _gate_crossing_edges.is_empty():
		var seal_glow_half: float = clampf(eff_scale * 0.95, 18.0, 42.0) * 0.5 * inv_s
		var seal_glow_col := Color("#E6DEC6", 0.26 * lod_alpha)
		for ei in _gate_crossing_edges:
			if ei >= 0 and ei < _edge_mid_w.size():
				_append_disc_quad_world(_edge_mid_w[ei], seal_glow_half, seal_glow_col, d_verts, d_uvs, d_cols, d_idx)

	# 2b. Soft inviting warm-ivory additive glow behind immediately allocatable frontier nodes
	if icons_on and not _mastery_mode and not _frontier.is_empty():
		var frontier_col := Color("#F4E2B0", 0.22 * lod_alpha)
		for raw_fid in _frontier:
			var fid: int = int(raw_fid)
			if not _index.has(fid) or _open.has(fid):
				continue
			var fidx: int = int(_index[fid])
			var fhalf: float = _icon_d(fid, str(_kind[fidx])) * 0.975  # * 1.95 * 0.5
			_append_disc_quad_world(_pos[fidx], fhalf, frontier_col, d_verts, d_uvs, d_cols, d_idx)

	if not b_verts.is_empty() and beam_tex != null:
		var beam_mesh: ArrayMesh = _make_mesh_from_quads(
			PackedVector2Array(b_verts), PackedVector2Array(b_uvs), PackedColorArray(b_cols), PackedInt32Array(b_idx)
		)
		if beam_mesh != null:
			_static_halo_meshes.append(beam_mesh)
			RenderingServer.canvas_item_add_mesh(
				_static_halo_rid, beam_mesh.get_rid(), Transform2D.IDENTITY, Color.WHITE, beam_tex.get_rid()
			)
	if not d_verts.is_empty() and disc_tex != null:
		var disc_mesh: ArrayMesh = _make_mesh_from_quads(
			PackedVector2Array(d_verts), PackedVector2Array(d_uvs), PackedColorArray(d_cols), PackedInt32Array(d_idx)
		)
		if disc_mesh != null:
			_static_halo_meshes.append(disc_mesh)
			RenderingServer.canvas_item_add_mesh(
				_static_halo_rid, disc_mesh.get_rid(), Transform2D.IDENTITY, Color.WHITE, disc_tex.get_rid()
			)


func _draw_halo_layer(layer: Control) -> void:
	drawn_halos = 0
	if _pos.is_empty() or layer.size.x <= 1.0 or layer.size.y <= 1.0:
		if _static_halo_rid.is_valid():
			RenderingServer.canvas_item_clear(_static_halo_rid)
		_static_halo_meshes.clear()
		return
	var safe_scale: float = maxf(_scale, 1e-4)
	var view := Rect2(to_world(Vector2.ZERO), layer.size / safe_scale)
	var lod_alpha: float = clampf(remap(_scale, 1.4, 7.5, 0.42, 1.0), 0.35, 1.0)
	var mastery_dim: float = 0.42 if _mastery_mode else 1.0
	var is_rm: bool = _is_reduced_motion()
	var t: float = 0.0 if is_rm else _anim_time
	var icons_on: bool = _scale >= icons_from and not _sheets.is_empty()

	_update_world_transforms()
	_ensure_static_halo(icons_on, lod_alpha)

	# 1. Cluster Interior Auras (rendered only on clusters with a committed Mastery point,
	#    plus an ultra-subtle preview when hovering a claimable mastery sigil in Mastery mode)
	for raw_cid in _mastery_committed:
		var cid: int = int(raw_cid)
		if _sigil_group.has(cid):
			_draw_single_cluster_halo(layer, cid, view, lod_alpha, mastery_dim, is_rm, t, false)
	if (
		_mastery_mode
		and _hover_mastery >= 0
		and _sigil_group.has(_hover_mastery)
		and not _mastery_committed.has(_hover_mastery)
		and _mastery_unlocked.has(_hover_mastery)
		and _mastery_remaining > 0
	):
		_draw_single_cluster_halo(layer, _hover_mastery, view, lod_alpha, mastery_dim, is_rm, t, true)

	# 2. Allocated Start (11), Keystone (58), and Notable (1,759) Painted Halos (viewport-culled, lazy-loaded)
	var node_view: Rect2 = view.grow(5.5)
	var zoom_scale_f: float = lerpf(0.68, 1.0, clampf(_scale / maxf(icons_from, 1.0), 0.0, 1.0))
	for idx in _open_halo_indices:
		var wp: Vector2 = _pos[idx]
		if not node_view.has_point(wp):
			continue
		var hpath: String = _node_halo_path[idx]
		var tex: Texture2D = _get_halo_tex(hpath)
		if tex == null:
			continue
		var nid: int = _ids[idx]
		var k: String = str(_kind[idx])
		var sp: Vector2 = to_screen(wp)
		var base_d: float = maxf(_icon_d(nid, k), _dot_r(k) * 2.0) * _scale
		var is_major: bool = k == "start" or k == "keystone"
		var dpx: float = base_d * (3.0 if is_major else 2.05) * zoom_scale_f
		if dpx < 4.0:
			continue
		var breath: float = 0.0 if is_rm else (0.05 * sin(t * (1.45 if is_major else 1.65) + float(idx) * 1.13))
		var alpha: float = clampf((0.86 if is_major else 0.82) + breath, 0.25, 0.96) * lod_alpha * mastery_dim
		var rot: float = 0.0
		if not is_rm:
			if is_major:
				rot = t * 0.14 * (1.0 if (idx % 2 == 0) else -1.0)
			elif _area[idx].begins_with("border:"):
				rot = t * 0.07 * (1.0 if (idx % 2 == 0) else -1.0)
		_draw_centered_halo(layer, tex, sp, dpx, rot, Color(1.0, 1.0, 1.0, alpha))
		drawn_halos += 1


func _draw_single_cluster_halo(
	layer: Control,
	cid: int,
	view: Rect2,
	lod_alpha: float,
	mastery_dim: float,
	is_rm: bool,
	t: float,
	hover_only: bool
) -> void:
	var center_w: Vector2 = _cluster_halo_pos(cid)
	if center_w == Vector2.INF:
		return
	var diam_w: float = float(_cluster_halo_diam.get(cid, 5.2))
	if not view.grow(diam_w * 0.65).has_point(center_w):
		return
	var hpath: String = resolve_cluster_halo_path(cid)
	var tex: Texture2D = _get_halo_tex(hpath)
	if tex == null:
		return
	var sp: Vector2 = to_screen(center_w)
	var dpx: float = diam_w * _scale
	if dpx < 8.0:
		return
	var alpha: float
	var rot: float = 0.0
	if hover_only:
		alpha = 0.08 * lod_alpha
	elif _mastery_committed.has(cid):
		var breath_m: float = 0.0 if is_rm else (0.07 * sin(t * 1.35 + float(cid) * 0.7))
		alpha = (0.69 + breath_m) * lod_alpha * (1.0 if (_mastery_mode and cid == _hover_mastery) else mastery_dim)
		rot = 0.0 if is_rm else (t * 0.09 * (1.0 if (cid % 2 == 0) else -1.0))
	else:
		return
	_draw_centered_halo(layer, tex, sp, dpx, rot, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 0.95)))
	drawn_halos += 1


func _draw_burst_layer(layer: Control) -> void:
	if (_bursts.is_empty() and _edge_pulses.is_empty()) or layer.size.x <= 1.0 or layer.size.y <= 1.0:
		return
	var pulse_path: String = str(halo_catalog().get("awakening_pulse", ""))
	var pulse_tex: Texture2D = _get_halo_tex(pulse_path)

	# 1. Travelling molten-gold comet pulses along newly lit edges
	var eff_scale: float = _scale / VISUAL_SPREAD
	for ep in _edge_pulses:
		var dur: float = maxf(0.01, float(ep["duration"]))
		var p: float = clampf(float(ep["elapsed"]) / dur, 0.0, 1.0)
		var ease_p: float = 1.0 - pow(1.0 - p, 2.2)
		var from_s: Vector2 = to_screen(ep["from_w"] as Vector2)
		var to_s: Vector2 = to_screen(ep["to_w"] as Vector2)
		var head_s: Vector2 = from_s.lerp(to_s, ease_p)
		var tail_s: Vector2 = from_s.lerp(to_s, maxf(0.0, ease_p - 0.36))
		var fade: float = sin(p * PI)
		if fade <= 0.01:
			continue
		layer.draw_line(tail_s, head_s, Color("#FFBE44", 0.58 * fade), maxf(4.5, eff_scale * 0.42))
		layer.draw_line(tail_s, head_s, Color("#FFF4CC", 0.92 * fade), maxf(2.0, eff_scale * 0.16))
		var head_r: float = maxf(3.2, eff_scale * 0.24)
		layer.draw_circle(head_s, head_r * 1.95, Color("#FFCA55", 0.46 * fade))
		layer.draw_circle(head_s, head_r, Color("#FFF9E0", 0.96 * fade))

	# 2. Radial awakening starburst shockwaves & semantic halo flares
	for b in _bursts:
		var dur: float = maxf(0.01, float(b["duration"]))
		var p: float = clampf(float(b["elapsed"]) / dur, 0.0, 1.0)
		var sp: Vector2 = to_screen(b["world_pos"] as Vector2)
		var base_d: float = maxf(10.0, float(b["base_diam_w"]) * _scale)
		if bool(b.get("reduced", false)):
			var rm_a: float = 0.38 * (1.0 - p)
			if pulse_tex != null:
				_draw_centered_halo(layer, pulse_tex, sp, base_d * 2.2, 0.0, Color(1.0, 0.94, 0.78, rm_a))
			else:
				layer.draw_arc(sp, base_d * 0.85, 0.0, TAU, 40, Color("#FFE89C", rm_a), 2.5)
			continue
		var ease_out: float = 1.0 - pow(1.0 - p, 2.4)
		var fade_b: float = pow(1.0 - p, 1.65)
		var is_double: bool = bool(b.get("double_ring", false))
		var max_mult: float = 5.0 if is_double else (4.2 if str(b.get("halo_path", "")) != "" else 3.6)
		var dpx: float = base_d * lerpf(0.85, max_mult, ease_out)
		if pulse_tex != null:
			_draw_centered_halo(layer, pulse_tex, sp, dpx, ease_out * 0.35, Color(1.0, 1.0, 1.0, 0.95 * fade_b))
		var sem_path: String = str(b.get("halo_path", ""))
		if sem_path != "":
			var sem_tex: Texture2D = _get_halo_tex(sem_path)
			if sem_tex != null:
				var sem_dpx: float = base_d * lerpf(1.4, max_mult * 0.88, ease_out)
				_draw_centered_halo(layer, sem_tex, sp, sem_dpx, -ease_out * 0.22, Color(1.0, 1.0, 1.0, 0.72 * fade_b))
		if is_double and p > 0.14:
			var p2: float = clampf((p - 0.14) / 0.86, 0.0, 1.0)
			var ease2: float = 1.0 - pow(1.0 - p2, 2.2)
			var fade2: float = pow(1.0 - p2, 1.55)
			var dpx2: float = base_d * lerpf(1.0, 5.4, ease2)
			if pulse_tex != null:
				_draw_centered_halo(layer, pulse_tex, sp, dpx2, -ease2 * 0.28, Color(1.0, 0.95, 0.82, 0.78 * fade2))


static func _draw_centered_halo(
	layer: Control, tex: Texture2D, center: Vector2, dpx: float, rot: float, tint: Color
) -> void:
	var half: float = dpx * 0.5
	if absf(rot) > 1e-4:
		layer.draw_set_transform(center, rot, Vector2.ONE)
		layer.draw_texture_rect(tex, Rect2(-half, -half, dpx, dpx), false, tint)
		layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		layer.draw_texture_rect(tex, Rect2(center.x - half, center.y - half, dpx, dpx), false, tint)


class _SkyLayer:
	extends Control
	var _owner_canvas: DaoDoCanvas = null

	func _init(owner_canvas: DaoDoCanvas) -> void:
		_owner_canvas = owner_canvas

	func _draw() -> void:
		if _owner_canvas != null:
			_owner_canvas._draw_sky_layer(self)


class _HaloLayer:
	extends Control
	var _owner_canvas: DaoDoCanvas = null

	func _init(owner_canvas: DaoDoCanvas) -> void:
		_owner_canvas = owner_canvas

	func _draw() -> void:
		if _owner_canvas != null:
			_owner_canvas._draw_halo_layer(self)


class _BurstLayer:
	extends Control
	var _owner_canvas: DaoDoCanvas = null

	func _init(owner_canvas: DaoDoCanvas) -> void:
		_owner_canvas = owner_canvas

	func _draw() -> void:
		if _owner_canvas != null:
			_owner_canvas._draw_burst_layer(self)
