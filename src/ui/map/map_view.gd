class_name MapView
extends Control
## The continent map of the map screen (design/ux/hud.md, Information Architecture Group 3, Map bubbles, and Map zoom
## and the political map): one continuous zoom measured in screen px per tile, from the fit (the whole continent) to
## zoom_max_px. Below the transition band the paper map (far layer) shows with the political map (each region tinted in
## its great sect's colour, bold ink where the holder changes, the great sects' names large across their territory);
## above it the painted relief (near layer), streamed in tiles at 48 px per tile when zoomed in close (near_hi); inside
## the band the two cross-fade. Place art shows in the place panel, not on the map (user, 2026-11-23: a town painted
## to scale never fits the map). Known places are
## diamonds; the player's bubble (element 30), the abode bubble (31) and, on the region side of the band, the area
## bubbles (32). Drag with the left or middle button, or the arrow keys, to pan; the wheel zooms about the cursor, + and
## - about the centre, 0 back to the fit. Display only: it never changes game state; clicks are reported through
## signals.

## The player clicked the known place [param place_id] (not a bubble).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal place_clicked(place_id: String)
## Open land was clicked (no place under the cursor): [param province_id] is the province there (Provinces rule 1's
## tile index, greybox.province_ids_file), 0 over water or with no index.
signal province_clicked(province_id: int)
## The player pressed a bubble of [param kind] at [param place_id] ("player", "abode" or an area kind).
signal bubble_pressed(kind: String, place_id: String)
## The zoom crossed the middle of the transition band ([param region] true on the region side).
signal zoom_changed(region: bool)
## The player clicked or activated (Enter / Gamepad A) a Great Project far-map landmark symbol.
signal great_project_emblem_clicked(place_id: String, gp: Dictionary)
## Gamepad Y (or keyboard tooltip open) requested on a focused Great Project landmark symbol or map bubble.
signal great_project_tooltip_requested(source: Control)
## The player started dragging to pan or scrolling the wheel to zoom (lets the screen dismiss unlocked hover tooltips).
signal navigation_started
## The player manually panned or dragged the map camera (auto-releases Observer follow-camera lock).
signal manual_pan_started
## The player right-clicked the map at [param screen_pos] (canvas/layout coordinates) without dragging.
## [param info] holds `{tile: Vector2i, in_bounds: bool, place_id: String, place_name: String, province_id: int,
## region_grid_id: int, local_pos: Vector2}`.
signal map_context_requested(screen_pos: Vector2, info: Dictionary)
## The player clicked a single traveler disc or chose a cultivator inside the Cluster Picker Popover.
signal traveler_selected(pid: String)
## The player clicked Follow on a cultivator row inside the Cluster Picker Popover.
signal traveler_follow_requested(pid: String)
## Emitted when keyboard/gamepad traveler disc focus moves to a cluster (`{}` when cleared).
signal traveler_focus_changed(cluster: Dictionary)
## The player clicked a Grand-Sim strategic lens pin (`sect_realms`, `live_dramas`, `titans_relics`, `legacy_ruins`).
## [param pin] holds `{lens_id, place_id, pin_kind, ref_id, label, score, count, tile, status}`.
signal strategic_lens_pin_clicked(lens_id: String, place_id: String, pin_kind: String, ref_id: String, pin: Dictionary)
## The player clicked a live world happening beacon, strategic lens medallion marker, trade/war midpoint badge,
## or floating season event callout pill (`hotspot` carries the clicked DTO including `place_id`/`actor_id`/`arc_id`).
signal happening_clicked(hotspot: Dictionary)

const DRAG_THRESHOLD := 10.0
const PAN_STEP := 40.0
const MODE_TERRAIN := ""
const MODE_DEV := "development"
const MODE_GOODS := "goods"
const MODE_DIPLO_WAR := "diplomatic_war"
const MODE_MARKET_AUCTIONS := "market_auctions"
const MODE_QI_DANGER := "qi_danger"
const MODE_ECONOMY_TRADE := "economy_trade"
const MODE_HAPPENINGS := "world_happenings"
const MODE_SECT_INFLUENCE := "sect_influence"
const MODE_REALM_POWER := "realm_power"
const WORLD_HAPPENINGS_CAP := 10
const WORLD_HAPPENINGS_MIN_SEP_PX := 44.0
const SEASON_CALLOUT_DURATION_S := 3.5
const SEASON_CALLOUT_MAX_1080P := 4
const SEASON_CALLOUT_MAX_720P := 3
const SEASON_CALLOUT_WIDTH := 244.0
const SEASON_CALLOUT_HEIGHT := 42.0
const MODE_SECT_REALMS := "sect_realms"
const MODE_LIVE_DRAMAS := "live_dramas"
const MODE_TITANS_RELICS := "titans_relics"
const MODE_LEGACY_RUINS := "legacy_ruins"
const OBSERVER_DEFAULT_LENS := MODE_SECT_REALMS
const LENS_PIN_MIN_HIT_LAYOUT_PX := 32.0
const _GSL_L10N_DOMAIN := "map_lenses_v2"
const _GSL_STYLE_MEDALLION := 0
const _GSL_STYLE_HOTSPOT := 1
const _GSL_STYLE_TITAN_BEACON := 2
const _GSL_STYLE_RELIC_DIAMOND := 3
const _GSL_STYLE_RUIN_SIGIL := 4
const _GSL_STYLE_SCARRED_SIGIL := 5
const _GSL_STYLE_LINEAGE_CREST := 6
const _GSL_ICON_GREAT_POWER_1 := "res://assets/icons/ui/medal_rank_1_gold.png"
const _GSL_ICON_GREAT_POWER_2 := "res://assets/icons/ui/medal_rank_2_silver.png"
const _GSL_ICON_GREAT_POWER_3 := "res://assets/icons/ui/medal_rank_3_bronze.png"
const _GSL_ICON_GREAT_POWER := "res://assets/icons/ui/badge_war_banner.png"
const _GSL_ICON_SECT_SEAT := "res://assets/icons/ui/win_sect.png"
const _GSL_ICON_ARC := "res://assets/icons/ui/badge_cat_duel.png"
const _GSL_ICON_ARC_CLIMAX := "res://assets/icons/ui/seal_thien_dao.png"
const _GSL_ICON_WAR := "res://assets/icons/ui/badge_war_banner.png"
const _GSL_ICON_MILESTONE := "res://assets/icons/ui/badge_star_dao.png"
const _GSL_ICON_HT_TITAN := "res://assets/icons/ui/medal_observer_elite.png"
const _GSL_ICON_NA_TITAN := "res://assets/icons/ui/badge_cat_realm.png"
const _GSL_ICON_RELIC := "res://assets/icons/ui/badge_cat_relic.png"
const _GSL_ICON_RUIN := "res://assets/icons/ui/badge_memorial_tablet.png"
const _GSL_ICON_SCARRED := "res://assets/icons/ui/badge_cat_era.png"
const _GSL_ICON_LINEAGE := "res://assets/icons/ui/badge_world_legends.png"
## High-contrast maximally hue-separated 9-colour cartographic palette for Great Sects & named realms
## (`sect_realms` lens — every pair guarantees perceptual contrast `ΔE >= 25` even blended over parchment
## and hue spacing `dh >= 0.084` across all up-to-9 named realms in both standard and colour-blind modes).
const _SECT_REALM_CARTO_PALETTE: Array[Color] = [
	Color("#C41E2A"),  # 1. Cinnabar Crimson (Red)
	Color("#223FA8"),  # 2. Deep Cobalt Indigo (Blue)
	Color("#E0D418"),  # 3. Imperial Yellow-Gold (Gold)
	Color("#7E26AD"),  # 4. Royal Amethyst (Purple)
	Color("#0A7A72"),  # 5. Deep Teal Jade (blue-shifted away from olive-lime)
	Color("#DE6810"),  # 6. Burnt Vermilion Amber (Orange)
	Color("#88B016"),  # 7. Warm Olive-Lime (yellow-shifted away from teal-jade)
	Color("#C92496"),  # 8. Vivid Mulberry Rose (Magenta-Rose)
	Color("#12B0CC"),  # 9. Bright Turquoise Cyan (Cyan)
]
const _SECT_REALM_CARTO_PALETTE_CB: Array[Color] = [
	Color("#005EC2"),  # 1. Deep Cobalt Blue (s1)
	Color("#DC8600"),  # 2. Rich Amber-Gold (s2)
	Color("#F8B8D0"),  # 3. Light Rose-Blush Pink (s3)
	Color("#1CAEE8"),  # 4. Crisp Sky Cyan (s4)
	Color("#661400"),  # 5. Deep Mahogany Oxblood (s5 — separated from s2 amber-gold under CVD even blended on parchment)
	Color("#00926E"),  # 6. Jade Teal Green (s6)
	Color("#FFF760"),  # 7. Bright Imperial Yellow (s7)
	Color("#1C1254"),  # 8. Deep Royal Indigo (s8)
	Color("#5C1432"),  # 9. Deep Oxblood Wine (s9)
]
const _SECT_REALM_EXT_PALETTE: Array[Color] = [Color("#B5525C"), Color("#4A6FA5"), Color("#9C6B2D"), Color("#528B2E")]
const _SECT_REALM_EXT_PALETTE_CB: Array[Color] = [Color("#1E1EF0"), Color("#E1F0A5"), Color("#5A5A87"), Color("#B44B1E")]
const _SECT_REALM_MINOR_COLOR := Color("#7C7A72")
const _SECT_REALM_MINOR_COLOR_CB := Color("#888888")
## Canonical unified 4-way Titans & Relics palette (shared 1:1 with QueryGrandSim, bottom key & popover).
const _TITANS_RELICS_PALETTE: Dictionary = {
	"ht_titan": Color("#C4451C"),
	"na_titan": Color("#6E4898"),
	"relic": Color("#D4A017"),
	"relic_lure": Color("#0096A6"),
}
const _TITANS_RELICS_PALETTE_CB: Dictionary = {"ht_titan": Color("#B8142A"), "na_titan": Color("#642CA9"), "relic": Color("#F2D600"), "relic_lure": Color("#56B4E9")}


## Canonical 4-way Titans & Relics palette for normal or colour-blind mode.
static func titans_relics_palette(cb_on: bool = false) -> Dictionary:
	return (_TITANS_RELICS_PALETTE_CB if cb_on else _TITANS_RELICS_PALETTE).duplicate()
const LABEL_EDGE_MARGIN := 8.0
const HUD_TOP_BAR_EXCLUSION_Y := 78.0
const GP_SYMBOL_DIR := "res://assets/map/symbols"
const GP_MIN_HIT_LAYOUT_PX := 32.0  # >= 24x24 screen px at 75% UiScale (AC-HUD-GP-06)
const GP_DEFAULT_RUIN_SEASONS := 4
## Traveler Overlay (`design/ux/observer-and-chronicle.md` §7.2) caps, clustering & Cluster Picker bounds.
const TRAVELER_CAP_WATCHED := 32
const TRAVELER_CAP_ARC_LEADS := 40
const TRAVELER_CAP_ELITES := 40
const TRAVELER_CLUSTER_RADIUS_PX := 24.0
const TRAVELER_MIN_HIT_LAYOUT_PX := 32.0
const TRAVELER_CLUSTER_HIT_LAYOUT_PX := 34.0
const TRAVELER_PICKER_WIDTH := 396.0
const TRAVELER_PICKER_MAX_SCROLL_H := 320.0
const TRAVELER_COLOR_ROSEWOOD := Color("#2A1A12")
const TRAVELER_COLOR_ROSEWOOD_BTN := Color("#382318")
const TRAVELER_COLOR_ROSEWOOD_HOVER := Color("#4C3020")
const TRAVELER_COLOR_ROSEWOOD_PRESS := Color("#20120B")
const TRAVELER_COLOR_PARCHMENT := Color("#E3D4AE")
const TRAVELER_COLOR_PARCHMENT_HOVER := Color("#EFE3C4")
const TRAVELER_COLOR_PARCHMENT_PRESS := Color("#D4C29A")
const TRAVELER_COLOR_INK := Color("#2B2118")
const TRAVELER_COLOR_BONE := Color("#E8D9B5")
const TRAVELER_COLOR_BRASS := Color("#C9A25A")
const TRAVELER_COLOR_SEPIA := Color("#7A5C38")
## All 10 canonical Great Project kinds, each backed by a borderless Style-G woodblock silhouette (`gp_<kind>.png`).
const GP_KINDS: Array[String] = [
	"tu_linh_dai_tran",
	"linh_mach_cu",
	"linh_dien",
	"thien_the",
	"thuong_hoi_quan",
	"hai_de",
	"ho_thanh_dai_tran",
	"tang_kinh_cac",
	"dan_lo",
	"tinh_that",
]
## Near-map Style-G monument silhouette visual grammar (matches great_seat.png / city.png; zero circular stage photos).
const GP_NEAR_COMPLETED_MIN_PX := 64.0
const GP_NEAR_COMPLETED_MAX_PX := 74.0
const GP_NEAR_PARTIAL_SCALE := 0.82
const GP_NEAR_DAMAGED_SCALE := 0.80
const GP_NEAR_COMPLETED_MODULATE := Color(1.0, 0.99, 0.92, 1.0)
const GP_NEAR_PARTIAL_MODULATE := Color(0.93, 0.90, 0.85, 0.95)
const GP_NEAR_UNPAID_MODULATE := Color(0.76, 0.74, 0.70, 0.88)
const GP_NEAR_DAMAGED_MODULATE := Color(0.84, 0.74, 0.68, 0.90)
## Goods map-mode category colours (standard and Okabe-Ito colourblind-safe palettes).
const GOODS_COLOURS := {
	"herb": Color(0.36, 0.60, 0.28),
	"ore": Color(0.42, 0.48, 0.58),
	"beast": Color(0.55, 0.36, 0.20),
	"special": Color(0.50, 0.32, 0.60)
}
const GOODS_COLOURS_CB := {
	"herb": Color("#009E73"), "ore": Color("#0072B2"), "beast": Color("#E69F00"), "special": Color("#CC79A7")
}

var _texture: ImageTexture = null
## The painted layers (art bible Section 1, Principle 2: one map, two distances); null falls back to the biome colours.
var _far: Texture2D = null
var _near: Texture2D = null
## Place art on the near layer (assets/map/places/manifest.json): place id -> {texture (loaded on first draw), tile,
## size_tiles}. Drawn for known places only, so the art never reveals a place the player has not found.
var _sprites: Dictionary = {}
var _sprite_dir: String = ""
var _place_art_on_map: bool = false  # ui_hud.json greybox.place_art_on_map (off: the art is the panel's picture)
## The streamed near tiles (assets/map/near_hi/manifest.json): {dir, chunk_tiles, px_per_tile, pad, cols, rows}, empty
## when absent. Loaded tiles: "cx_cy" -> {tex, used (msec)}; requested and not yet loaded: "cx_cy" -> path.
var _hi: Dictionary = {}
var _hi_tex: Dictionary = {}
var _hi_pending: Dictionary = {}
## Place symbols (ui_hud.json greybox.place_symbols; user 2026-11-23, style G): kind -> Texture2D for built places
## (seats, cities, towns, markets, villages, mines); natural landmarks have none, they are painted into the terrain.
## The data-driven terrain (TerrainView, ui_hud.json greybox.terrain_shader; user 2026-11-23): when it loads, it is
## the near layer (the painted relief and its streamed tiles are not drawn).
var _terrain: TerrainView = null
var _symbols: Dictionary = {}
var _symbol_px: Dictionary = {}  # kind -> screen px of the symbol's longest side at the relief's start
var _places_dir: String = ""  # greybox.place_symbols.places_dir: bespoke silhouettes by continent_id
var _place_symbols: Dictionary = {}  # continent_id (int) -> Texture2D (or null when checked and missing)
var _symbol_grow: float = 1.3  # how much bigger at the deepest zoom
## Region names at continent zoom: [{name, centre: Vector2 (tile)}] (art bible 7.14: engine-drawn, never painted).
var _regions: Array = []
var _region_font: Font = null
## The colour around the map image (the paper at continent zoom, the open sea at region zoom).
var _backdrop_far := Color(0.08, 0.1, 0.14)
var _backdrop_near := Color(0.08, 0.1, 0.14)
var _grid: ContinentGrid = null
var _grid_size := Vector2i.ZERO
var _regn := PackedInt32Array()  # the grid's region id per tile (0 = sea)
## Known places: [{id, name, tile: Vector2i, kind}].
var _places: Array = []
var _place_by_id: Dictionary = {}  # place_id -> place dict, for O(1) lookup in _relayout
var _player_tile := Vector2i(-1, -1)
var _player_place: String = ""
var _destination_id: String = ""
var _place_radius: float = 3.0
var _hover_id: String = ""
var _hover_region: int = -1
var _region_factor: float = 4.0
var _zcfg: Dictionary = {}  # ui_hud.json greybox.map_zoom
var _px: float = 0.0  # screen px per tile now (0 until the first layout: the fit)
var _px_target: float = 0.0
var _anchor_tile := Vector2(-1, -1)  # the tile kept under _anchor_pos while the zoom moves
var _anchor_pos := Vector2.ZERO
var _zvel: float = 0.0  # the zoom's speed, in log px per tile per second (momentum)
var _glide_t: float = -1.0  # a glide's progress 0..1 (-1: none)
var _glide_from_px: float = 0.0
var _glide_to_px: float = 0.0
var _glide_from_c := Vector2.ZERO
var _glide_to_c := Vector2.ZERO
var _pan_vel := Vector2.ZERO  # a released drag's fling, screen px per second
var _key_vel := Vector2.ZERO  # held arrow keys' pan, screen px per second
var _joy_zoom_in: float = 0.0  # active right-trigger value (> 0.6 deadzone) for delta-scaled zoom
var _joy_zoom_out: float = 0.0  # active left-trigger value (> 0.6 deadzone) for delta-scaled zoom
var _drag_samples: Array = []  # recent [time, position] while dragging (the fling's speed)
var _reduced_motion: bool = false
var _colourblind: bool = false
var _was_region: bool = false
var _center := Vector2.ZERO  # the tile point at the middle of the view
var _drag_from := Vector2.ZERO
var _dragging: bool = false
var _press_pos := Vector2.ZERO
var _pressed: bool = false
var _r_pressed: bool = false
var _r_press_pos := Vector2.ZERO
var _layer := Control.new()
var _blocked: Array = []  # global Rect2s where bubbles are not drawn or clickable (the HUD zones)
var _safe_margins := Vector4.ZERO  # (left, top, right, bottom) HUD safe insets in layout px
var _bottom_legend_rect := Rect2()  # MapView-local rect of the visible bottom mode legend bar
## The political map, baked from the region grid and the holders (hud.md: recoloured only when a holder changes).
var _politics_sig: String = ""
var _last_regions: Array = []  # retained for immediate rebake when colourblind mode toggles
var _tint: ImageTexture = null
var _lines_bold: Array = []  # smoothed border polylines in tile coordinates (PackedVector2Array each)
var _lines_thin: Array = []
var _lines_prov: Array = []  # between two provinces of one region: the faintest, fading in as the zoom closes
## The provinces' border lines (assets/map/continent_11_provinces.json): [{a, b, pts}], a and b the provinces they
## separate; with them the region and holder borders come from the same smoothed lines, so nothing doubles up.
var _prov_lines: Array = []
var _prov_region: Dictionary = {}  # province id -> grid region id
var _borders_on: bool = true  # element 13's Borders toggle: region and province lines (never the holder lines)
var _realms: Array = []  # [{name, centre: Vector2 tile, width_tiles}]
var _region_info: Dictionary = {}  # grid region id -> {name, holder_name}
var _region_holder: Dictionary = {}  # grid region id -> holder key (for landmass interior checks)
var _historical_border_override: Dictionary = {}  # grid_id (int) or region_id (String) -> {holder_key, holder_name}
var _historical_border_active: bool = false
const BORDER_LOD := 1.15  # the border geometry is rebuilt per zoom band of this ratio (dashes stay within ~7 % of px)
var _border_cache: Dictionary = {}  # {band, bold: [double polylines in tiles]} (the holder lines; the rest: _border_mesh)
var _border_mesh := BorderMesh.new()  # the province and region lines, one static mesh drawn by a shader
var _places_sorted: Array = []  # _places by label rank (set_state)
var _all_names: bool = false  # the Names toggle: villages' names too (else only on hover; user 2026-11-24)
var _rank_scale: Array = [1.0, 1.0, 1.0, 1.0]  # greybox.map_zoom.marker_rank_scale, by _label_rank
var _rank_alpha: Array = [1.0, 1.0, 1.0, 1.0]  # greybox.map_zoom.marker_rank_alpha
var _label_sizes: Dictionary = {}  # place name -> its label's text size (font size 13), measured once
var _font_width_cache: Dictionary = {}  # "font_id|locale_ver|fs|text" -> float
var _font_measure_calls: int = 0
var _regions_data_ver: int = 0
var _provinces_data_ver: int = 0
var _locale_ver: int = 0
const LABEL_ZOOM_STEP := 1.10  # zoom ratio per quantized label/bubble collision band
var _places_ver: int = 0
var _bubbles_ver: int = 0
var _gp_ver: int = 0
var _bubble_world_cache_key: String = ""
var _active_bubbles_world_sig: String = ""
var _place_label_world_cache_key: String = ""
var _place_label_world_cache: Array = []
var _place_label_world_taken: Dictionary = {}
var _place_label_layout_rebuilds: int = 0
var _place_label_slot_mem: Dictionary = {}  # place_id -> sticky slot index across zoom bands
var _realm_layout_cache_key: String = ""
var _realm_layout_cache: Array = []
var _name_layout_rebuilds: int = 0
var _subregion_layout_cache_key: String = ""
var _subregion_layout_cache: Array = []
var _prov_name_layout_cache_key: String = ""
var _prov_name_layout_cache: Array = []
var _prov_name_layout_rebuilds: int = 0
## The last _draw's cost in microseconds (the pan benchmark, map_screen --pan-bench).
var draw_usec: int = 0
## The last _draw's cost by part in microseconds (borders, province_names, places; the benchmark).
var draw_parts: Dictionary = {}
var _alive: AliveLayer = null  # the alive layer: the shader's clock, atmosphere VFX, and chimney smoke (greybox.alive)
var _under_weaves := AliveLayer.EssenceWeaveLayer.new()  # below-label undulating silk weaves: strictly after _terrain (child 1) and before _under_vfx & _border_mesh
var _under_vfx := AliveLayer.EssenceMoteLayer.new()  # below-label micro-fireflies: strictly after _under_weaves (child 2) and before _border_mesh & _draw()
var _alive_cfg: Dictionary = {}
var _essence_atmosphere_enabled: bool = true
var _qi_essence_enabled: bool = true
var _essence_places_sig: String = ""
var _external_world_markers: Array = []  # sect_war / calamity / extra world-state ring sites from MapScreen
var _prov_names: Array = []  # [{name, at (tile), kind}] from the provinces file (v2)
var _prov_name_by_id: Dictionary = {}  # province id -> name, for the hover
var _prov_kind_by_id: Dictionary = {}  # province id -> "settlement" | "wilderness"
var _prov_at: Dictionary = {}  # province id -> its inner point (tile), for the panel's map picture
var _line_boxes: Dictionary = {}  # "bold" / "thin" / "prov" -> each line's bounding box in tiles (draw culling)
var _prov_tint: ImageTexture = null  # the province map mode's colours (null: off)
var _land_desat_mask: ImageTexture = null  # cached land-only parchment desaturation veil for analytical lenses
var _province_mode: String = MODE_TERRAIN
var _prov_goods: Dictionary = {}  # province_id (int) -> {icon, good_id, class_id, name, kind, is_specialty, output_lt, region_name, class_label}
var _prov_goods_order: Array[int] = []  # pre-sorted province_ids (settlements, specialties & larger provinces first)
var _prov_goods_rev: int = 0  # incremented whenever _prov_goods changes to invalidate _pg_plan_cache
var _lens_markers: Array = []  # strategic lens overlay markers [{tile, kind, label, badge, color, ring_color, medallion, radius, pulse, count_badge, place_id, actor_id, arc_id}]
var _lens_meta_by_prov: Dictionary = {}  # province_id (int) -> {title, fact, lines} for strategic lens hover tooltips
var _lens_trade_links: Array = []  # strategic lens trade/severed/war/diplo links [{from_tile, to_tile, kind, flow_lt, is_array, direction, severed, label, color}]
var _lens_prov_borders: Dictionary = {}  # province_id (int) -> Color (accent/danger border tint under strategic lenses)
## Cached Grand-Sim v2 strategic lens overlay buffers (precomputed in set_strategic_lens_data; 0 per-frame allocs in _draw).
static var _gsl_icon_cache: Dictionary = {}  # res:// path -> Texture2D
var _gsl_dto: Dictionary = {}
var _gsl_tile := PackedVector2Array()
var _gsl_has_tile := PackedByteArray()
var _gsl_fill := PackedColorArray()
var _gsl_ring := PackedColorArray()
var _gsl_accent := PackedColorArray()
var _gsl_radius := PackedFloat32Array()
var _gsl_pulse := PackedByteArray()
var _gsl_style := PackedByteArray()
var _gsl_tex: Array[Texture2D] = []
var _gsl_badge := PackedStringArray()
var _gsl_pins: Array[Dictionary] = []
var _gsl_sect_colours: Dictionary = {}  # sect_id -> Color (graph-coloured distinct territory palette)
static var _gsl_world_sect_slot_cache: Dictionary = {}  # world_seed -> {sect_id: slot 0..8} (survives save reload / MapView remount)
var _gsl_sect_colour_slot_unused_pad: int = 0
var _gsl_sect_color_slot_by_id: Dictionary = {}  # persistent per-world sect_id -> palette slot (0..8), reset ONLY on world change
var _gsl_sect_color_world_seed: String = ""  # active world key / seed owning _gsl_sect_color_slot_by_id
var _gsl_final_legend: Array = []  # post-graph-coloured legend swatches synced 1:1 with rendered territories
var _hover_lens_pin_idx: int = -1
var _gsl_has_pulsing_pins: bool = false
var _gsl_pulse_phase: float = 0.0
var _gsl_pulse_accum: float = 0.0
# Pre-allocated scratch buffers for strategic pin/badge z-order & radial collision avoidance (0 allocs per frame)
var _gsl_occluder_rects: Array[Rect2] = []
var _gsl_sect_label_rects: Array[Rect2] = []
var _gsl_drawn_pin_rects: Array[Rect2] = []
var _gsl_legend_sect_ids: Dictionary = {}
var _gsl_legend_sect_names: Dictionary = {}
var _gsl_placed_badge_rects: Array[Rect2] = []
var _gsl_pin_screen_pos_cache: PackedVector2Array = PackedVector2Array()
var _gsl_last_occluded_badges: int = 0
var _drawn_place_icon_rects: Array[Rect2] = []
var _drawn_sect_label_rects: Array[Rect2] = []
var _drawn_traveler_pin_rects: Array[Rect2] = []
var _drawn_sprite_rects: Array[Rect2] = []
var _sect_labels_drawn_above_icons: bool = true
var _prepared_lens_links: Array = []  # map-local prepared links for drawing & midpoint hit-testing
var _prepared_lens_markers: Array = []  # map-local prepared lens medallion markers for drawing & hit-testing
var _world_happenings_raw: Array = []  # persistent live major happenings hotspots
var _world_happenings_show_on_terrain: bool = true
var _prepared_happenings: Array = []  # top-10 non-overlapping live happening pins in map-local coords
var _season_callouts_raw: Array = []  # transient 3.5s season event callouts [{age, duration, raw}]
var _prepared_callouts: Array = []  # clamped, overlap-repelled floating callout pills in map-local coords
var _modal_occluded: bool = false
var _hover_overlay_kind: String = ""  # "", "callout", "happening", "lens_marker", "lens_link"
var _hover_overlay_idx: int = -1
var _hover_overlay_sig: String = ""
var _travel_preview_dest_id: String = ""
var _travel_fastest_waypoints: Array = []  # Array[Vector2] (tile centers)
var _travel_safest_waypoints: Array = []  # Array[Vector2] (tile centers)
var _travel_hazard_waypoints: Array = []  # Array[{tile: Vector2, danger: int, hazard: float}]
var _travel_safe_roads_active: bool = false
var _pg_pid := PackedInt32Array()
var _pg_tile := PackedVector2Array()
var _pg_span := PackedFloat32Array()
var _pg_settle := PackedByteArray()
var _pg_spec := PackedByteArray()
var _pg_tex: Array[Texture2D] = []
var _pg_good_id := PackedStringArray()
var _pg_icon := PackedStringArray()
var _pg_plan_rev: int = -1
var _pg_plan_sc: float = -1.0
var _pg_plan_org := Vector2(INF, INF)
var _pg_plan_size := Vector2(-1.0, -1.0)
var _pg_plan_cache: Array[Dictionary] = []
var _pg_plan_rebuilds: int = 0
static var _good_icon_cache: Dictionary = {}  # res:// path -> Texture2D or null
var _prov_ids := PackedByteArray()  # u16 per tile: the province id (greybox.province_ids_file)
var _selected_province: int = 0  # currently selected province id (0 when none)
var _prov_bounds: Dictionary = {}  # province_id -> Rect2i tile bounds (precomputed on index load)
var _province_outline_cache: Dictionary = {}  # province_id -> Array[PackedVector2Array] in tile coords
## Great Projects (#49) Elements 36–37 overlay state (pure copies from GameQuery.map_great_projects).
var _gp_layer := Control.new()  # mounted behind _layer so MapBubbles win click priority near transition band
var _great_projects: Array = []  # [{place_id, continent_id, kind, stage, max_stages, ...}]
var _gp_by_place: Dictionary = {}  # place_id -> gp Dictionary
var _gp_emblem_textures: Dictionary = {}  # kind -> Texture2D (or null)
var _gp_emblem_nodes: Dictionary = {}  # place_id -> Control (Element 36 borderless far-map woodblock symbol)
var _gp_monument_tweens: Array = []  # tracked so Reduced Motion enforces strictly 0 active monument tweens
var _gp_last_jump_instant: bool = false  # true when last jump_to_place snapped in 1 frame under Reduced Motion
## Traveler Overlay (`design/ux/observer-and-chronicle.md` §7.2) state (strictly ADR-0006 DTOs).
var _traveler_filter: String = "off"
var _traveler_rows: Array = []
var _traveler_reduced_motion: bool = false
var _traveler_observer_mode: bool = true
var _traveler_trails: Array = []
var _traveler_clusters: Array = []
var _hover_traveler_idx: int = -1
var _hover_traveler_sig: String = ""
var _focus_traveler_idx: int = -1
var _traveler_cluster_popup: PopupPanel = null
var _traveler_cluster_title: Label = null
var _traveler_cluster_close_btn: Button = null
var _traveler_cluster_scroll: ScrollContainer = null
var _traveler_cluster_list: VBoxContainer = null
var _traveler_cluster_open_members: Array = []


func _init() -> void:
	set_process(false)
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_clickable(self, true)
	_under_weaves.name = "EssenceWeaveLayer"
	add_child(_under_weaves)  # strictly behind borders, icons, and place nameplates; sits right after _terrain
	_under_vfx.name = "EssenceMoteLayer"
	add_child(_under_vfx)  # strictly behind borders, icons, and place nameplates; sits right after _under_weaves
	add_child(_border_mesh)  # behind this node's own drawing, above _terrain, _under_weaves, and _under_vfx
	_gp_layer.name = "GreatProjectOverlayLayer"
	_gp_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gp_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gp_layer)
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)


## Builds the map image from [param grid] with [param cfg] (ui_hud.json "greybox", its "map_zoom" block for the zoom
## and the political map) and [param region_factor] (kept for callers; the zoom is in px per tile now).
func setup(grid: ContinentGrid, cfg: Dictionary, region_factor: float) -> void:
	_place_radius = float(cfg.get("place_radius_px", 3.0))
	_region_factor = region_factor
	_zcfg = cfg.get("map_zoom", {})
	for pair in [["marker_rank_scale", "_rank_scale"], ["marker_rank_alpha", "_rank_alpha"]]:
		var arr: Array = _zcfg.get(pair[0], [1.0, 1.0, 1.0, 1.0])
		if arr.size() == 4:
			set(pair[1], arr)
	_grid = grid
	_grid_size = Vector2i(grid.width, grid.height)
	_center = Vector2(_grid_size) * 0.5
	var colours: Dictionary = cfg.get("biome_colours", {})
	var unknown := Color(str(cfg.get("unknown_colour", "#808080")))
	var by_id: Dictionary = {}
	var img := Image.create(grid.width, grid.height, false, Image.FORMAT_RGB8)
	_regn.resize(grid.width * grid.height)
	for y in grid.height:
		for x in grid.width:
			var b: int = grid.main_biome(x, y)
			if not by_id.has(b):
				var name: String = grid.biome_name(b)
				by_id[b] = Color(str(colours[name])) if colours.has(name) else unknown
			img.set_pixel(x, y, by_id[b])
			_regn[y * grid.width + x] = grid.region(x, y)
	_texture = ImageTexture.create_from_image(img)
	_far = _layer_texture(str(cfg.get("far_layer", "")))
	_near = _layer_texture(str(cfg.get("near_layer", "")))
	_load_sprites(str(cfg.get("place_sprites", "")))
	_place_art_on_map = bool(cfg.get("place_art_on_map", false))
	_load_hi(str(cfg.get("near_hi", "")))
	_load_symbols(cfg.get("place_symbols", {}))
	_load_terrain(cfg.get("terrain_shader", {}), grid)
	_load_alive(cfg.get("alive", {}), grid)
	_load_provinces(str(cfg.get("provinces_file", "")))
	_load_province_index(str(cfg.get("province_ids_file", "")))
	_backdrop_far = Color.from_string(str(cfg.get("backdrop_far", "#141A24")), Color(0.08, 0.1, 0.14))
	_backdrop_near = Color.from_string(str(cfg.get("backdrop_near", "#141A24")), Color(0.08, 0.1, 0.14))
	mouse_filter = Control.MOUSE_FILTER_STOP
	_px = 0.0
	_places_ver += 1
	_bubbles_ver += 1
	_gp_ver += 1
	_bubble_world_cache_key = ""
	_active_bubbles_world_sig = ""
	_place_label_world_cache_key = ""
	_place_label_world_cache = []
	_place_label_world_taken = {}
	_place_label_slot_mem.clear()
	_realm_layout_cache_key = ""
	_subregion_layout_cache_key = ""
	_prov_name_layout_cache_key = ""
	_land_desat_mask = null
	_relayout()


## Sets the known places, the player's tile and place, and the destination.
func set_state(places: Array, player_tile: Vector2i, player_place: String, destination_id: String) -> void:
	_places = places
	_place_by_id = {}
	for p in places:
		_place_by_id[str(p.id)] = p
	_player_tile = player_tile
	_player_place = player_place
	_destination_id = destination_id
	_places_sorted = places.duplicate()  # by draw/label priority once, not every frame (the map's framerate, 2026-11-24)
	_places_sorted.sort_custom(func(a, b): return _place_sort_rank(a) < _place_sort_rank(b))
	_places_ver += 1
	_place_label_slot_mem.clear()
	_place_label_world_cache_key = ""
	_bubble_world_cache_key = ""
	_prov_name_layout_cache_key = ""
	_sync_alive_essence()
	_sync_alive_world_markers()
	if is_grand_sim_lens(_province_mode) and not _gsl_dto.is_empty():
		_rebuild_grand_sim_lens_cache()
	_relayout()


## Replaces the bubbles with [param bubbles]: [{kind, place_id, count, tile: Vector2i, tooltip, locked, player_tex}].
## The player and abode bubbles show at every zoom; area bubbles only on the region side of the band (the caller
## passes them always). Offsets are computed dynamically in _relayout via BubbleLayout so bubbles never cover places.
func set_bubbles(bubbles: Array) -> void:
	# keep keyboard focus across the rebuild: the bubble of the same kind at the same place gets it back
	var focused_key: String = ""
	for c in _layer.get_children():
		if (c as Control).has_focus():
			focused_key = "%s|%s" % [c.kind, c.place_id]
		_layer.remove_child(c)
		c.queue_free()
	for b in bubbles:
		var mb := MapBubble.new()
		var ptex: Texture2D = b.get("player_tex", null) as Texture2D
		mb.setup(str(b.kind), str(b.place_id), int(b.get("count", 0)), str(b.get("tooltip", "")), ptex)
		mb.tile = b.tile
		mb.locked = bool(b.get("locked", false))
		mb.pressed.connect(func(): bubble_pressed.emit(mb.kind, mb.place_id))
		_layer.add_child(mb)
		if focused_key == "%s|%s" % [mb.kind, mb.place_id]:
			mb.grab_focus.call_deferred()
	# your own bubbles on top, drawn and clicked first: a nearby place's area bubble must not cover them
	for c in _layer.get_children():
		if c.kind == "player" or c.kind == "abode":
			_layer.move_child(c, -1)
	_bubbles_ver += 1
	_place_label_slot_mem.clear()
	_place_label_world_cache_key = ""
	_bubble_world_cache_key = ""
	_realm_layout_cache_key = ""
	_subregion_layout_cache_key = ""
	_prov_name_layout_cache_key = ""
	_relayout()


## Rectangles (global coordinates) under the HUD zones: bubbles there are hidden and take no click.
func set_blocked_rects(rects: Array) -> void:
	_blocked = rects
	_relayout()


## Sets HUD safe insets ([param left], [param top], [param right], [param bottom] in layout px) respected by fit zoom
## and map centring so the continent clears the top bar, right navigation rail, and bottom toolbar.
func set_safe_margins(left: float, top: float, right: float, bottom: float) -> void:
	var next := Vector4(maxf(0.0, left), maxf(0.0, top), maxf(0.0, right), maxf(0.0, bottom))
	if next.is_equal_approx(_safe_margins):
		return
	var old_fit: float = _fit_px()
	var at_fit: bool = _px <= 0.0 or absf(_px - old_fit) <= maxf(0.02, old_fit * 0.02)
	_safe_margins = next
	if _grid_size != Vector2i.ZERO and size.x > 0.0:
		var new_fit: float = _fit_px()
		if at_fit:
			_px = new_fit
			_px_target = new_fit
			_center = Vector2(_grid_size) * 0.5
		elif _px < new_fit:
			_px = new_fit
			_px_target = new_fit
		_clamp_center()
	_bubble_world_cache_key = ""
	_place_label_world_cache_key = ""
	_prov_name_layout_cache_key = ""
	_relayout()


## Current HUD safe insets as Vector4(left, top, right, bottom).
func safe_margins() -> Vector4:
	return _safe_margins

## Sets the viewport rect occupied by the bottom legend bar for label avoidance.
func set_bottom_legend_rect(r: Rect2) -> void:
	if not r.is_equal_approx(_bottom_legend_rect): _bottom_legend_rect = r; queue_redraw()


## The unobstructed viewport rectangle inside the configured HUD safe margins.
func _safe_rect() -> Rect2:
	var l: float = _safe_margins.x
	var t: float = _safe_margins.y
	var r: float = _safe_margins.z
	var b: float = _safe_margins.w
	var w: float = maxf(64.0, size.x - l - r)
	var h: float = maxf(64.0, size.y - t - b)
	return Rect2(Vector2(l, t), Vector2(w, h))


## Returns the Goods map-mode category colour palette (standard or Okabe-Ito colourblind-safe).
static func goods_palette(colourblind: bool) -> Dictionary:
	return GOODS_COLOURS_CB if colourblind else GOODS_COLOURS


## True when red-green colourblind accessibility mode is active on the map.
func is_colourblind() -> bool:
	return _colourblind


## Active province map mode (`""`, `"development"`, `"goods"`, `"diplomatic_war"`, `"market_auctions"`,
## `"qi_danger"`, `"economy_trade"`, `"world_happenings"`, `"sect_influence"`, `"realm_power"`,
## `"sect_realms"`, `"live_dramas"`, `"titans_relics"`, or `"legacy_ruins"`).
func province_mode() -> String:
	return _province_mode


## Returns true when [param mode] is one of the 4 Grand-Sim v2 strategic map lenses
## (`sect_realms`, `live_dramas`, `titans_relics`, `legacy_ruins`).
static func is_grand_sim_lens(mode: String) -> bool:
	return mode in [MODE_SECT_REALMS, MODE_LIVE_DRAMAS, MODE_TITANS_RELICS, MODE_LEGACY_RUINS]


## Returns true when [param mode] is one of the 11 strategic map lenses (`diplomatic_war`, `market_auctions`,
## `qi_danger`, `economy_trade`, `world_happenings`, `sect_influence`, `realm_power`,
## `sect_realms`, `live_dramas`, `titans_relics`, or `legacy_ruins`).
static func is_strategic_lens(mode: String) -> bool:
	return mode in [
		MODE_DIPLO_WAR,
		MODE_MARKET_AUCTIONS,
		MODE_QI_DANGER,
		MODE_ECONOMY_TRADE,
		MODE_HAPPENINGS,
		MODE_SECT_INFLUENCE,
		MODE_REALM_POWER,
		MODE_SECT_REALMS,
		MODE_LIVE_DRAMAS,
		MODE_TITANS_RELICS,
		MODE_LEGACY_RUINS,
	]


## Returns the active strategic map lens ID (`"terrain"` when default terrain relief map is active).
func get_active_strategic_lens() -> String:
	return "terrain" if _province_mode == MODE_TERRAIN else _province_mode


## Returns the number of active cached strategic lens overlay pins/markers for automated verification.
func get_strategic_lens_pin_count() -> int:
	if is_grand_sim_lens(_province_mode):
		return _gsl_pins.size()
	return _lens_markers.size()


## Returns a deep-copied list of active Grand-Sim strategic lens pin metadata dicts.
func get_strategic_lens_pins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in _gsl_pins:
		out.append(p.duplicate(true))
	return out


## Returns a deep copy of the active Grand-Sim lens legend array with post-graph-coloured swatches
## matching rendered territory fills 1:1.
func get_strategic_lens_legend() -> Array:
	if not _gsl_final_legend.is_empty():
		return _gsl_final_legend.duplicate(true)
	var raw_leg: Variant = _gsl_dto.get("legend", [])
	return (raw_leg as Array).duplicate(true) if raw_leg is Array else []


## Returns a read-only copy of the graph-coloured territory palette (`sect_id -> Color`) resolved
## for the active `sect_realms` lens (empty for other lenses).
func get_sect_realm_colours() -> Dictionary:
	return _gsl_sect_colours.duplicate(true)


## Returns a read-only copy of the persistent per-world sect colour slot map (`sect_id -> slot 0..8`).
func get_sect_realm_colour_slots() -> Dictionary:
	return _gsl_sect_color_slot_by_id.duplicate(true)


## Clears persistent per-world sect colour slot assignments (call ONLY when changing worlds / seeds).
func reset_sect_realm_colour_slots(world_seed: String = "") -> void:
	_gsl_sect_color_slot_by_id.clear()
	var norm: String = world_seed.strip_edges()
	_gsl_sect_color_world_seed = norm
	if norm != "":
		_gsl_world_sect_slot_cache.erase(norm)


## Sets the active world seed/key for immutable sect colour slots; restores cached slots on reload of the
## same seed and switches/clears ONLY when moving to a different non-empty world seed.
func set_world_seed(world_seed: String) -> void:
	var norm: String = world_seed.strip_edges()
	if norm == "":
		return
	if _gsl_sect_color_world_seed != norm:
		if _gsl_world_sect_slot_cache.has(norm):
			_gsl_sect_color_slot_by_id = (_gsl_world_sect_slot_cache[norm] as Dictionary).duplicate()
		else:
			_gsl_sect_color_slot_by_id.clear()
		_gsl_sect_color_world_seed = norm
	elif _gsl_sect_color_slot_by_id.is_empty() and _gsl_world_sect_slot_cache.has(norm):
		_gsl_sect_color_slot_by_id = (_gsl_world_sect_slot_cache[norm] as Dictionary).duplicate()


## True when the active strategic lens is running a non-static pulse animation (strictly false under Reduced Motion).
func is_strategic_lens_pulsing() -> bool:
	return _gsl_has_pulsing_pins and not is_reduced_motion_active()


## True when in-game Reduced Motion OR OS accessibility preference (`== 1`, never GDScript truthiness) is active.
func is_reduced_motion_active() -> bool:
	return _reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1


## Reduced motion (hud.md: a zoom step lands at once) and the red-green colourblind palette (sect_colours_cb).
func set_accessibility(reduced_motion: bool, colourblind: bool) -> void:
	_reduced_motion = reduced_motion
	var eff_rm: bool = is_reduced_motion_active()
	if eff_rm:
		_kill_gp_monument_tweens()
		_gsl_pulse_phase = 0.0
		_gsl_pulse_accum = 0.0
	elif _gsl_has_pulsing_pins:
		set_process(true)
	if _alive != null:
		_alive.set_reduced_motion(eff_rm)
		_sync_alive_smoke(near_weight(), tile_scale())
	if colourblind != _colourblind:
		_colourblind = colourblind
		_politics_sig = ""
		_rebake_effective_politics()
		if is_grand_sim_lens(_province_mode) and not _gsl_dto.is_empty():
			_rebuild_grand_sim_lens_cache()
		queue_redraw()
	elif not _gsl_pins.is_empty():
		queue_redraw()
	_sync_alive_travelers()
	_sync_alive_strategic_overlays()
	if not _traveler_clusters.is_empty() or not _prepared_lens_links.is_empty() or not _prepared_happenings.is_empty():
		queue_redraw()


## True on the region side of the transition band (the relief's weight is at least 0.5).
func is_region_zoom() -> bool:
	return near_weight() >= 0.5


## The relief's weight now: 0 below near_from_px, 1 at or above near_to_px, a smooth step between.
func near_weight() -> float:
	var a: float = float(_zcfg.get("near_from_px", 6.6))
	var b: float = float(_zcfg.get("near_to_px", 9.6))
	return smoothstep(a, b, tile_scale())


## Paper-layer fade weight for Element 36 far-map Great Project emblems: 1 below `gp_emblem_fade_from_px` (6.6),
## fading monotonically to 0 across `6.6..9.6` px/tile (`hud.md` Element 36, `AC-HUD-GP-01`).
func emblem_fade_weight() -> float:
	var a: float = float(_zcfg.get("gp_emblem_fade_from_px", _zcfg.get("near_from_px", 6.6)))
	var b: float = float(_zcfg.get("gp_emblem_fade_to_px", _zcfg.get("near_to_px", 9.6)))
	return 1.0 - smoothstep(a, b, tile_scale())


## Zooms to region zoom (region_zoom_px, or keeps a deeper zoom) centred on [param at_tile], or back to the fit when
## [param on] is false; both glide (an ease-in-out on zoom and pan together).
func set_region_zoom(on: bool, at_tile: Vector2 = Vector2(-1, -1)) -> void:
	if on:
		_glide_to(maxf(tile_scale(), float(_zcfg.get("region_zoom_px", 12.0))), at_tile if at_tile.x >= 0 else _center)
	else:
		zoom_fit()


## Centres the view on [param tile] at region zoom (the Places panel's selected row).
func centre_on(tile: Vector2i) -> void:
	set_region_zoom(true, Vector2(tile) + Vector2(0.5, 0.5))


## Smoothly glides the camera center to [param tile] while preserving the current zoom level (`T1-05`).
func pan_to_tile(tile: Vector2i) -> void:
	if tile.x < 0 or tile.y < 0:
		return
	_glide_to(tile_scale(), Vector2(tile) + Vector2(0.5, 0.5))


## Glides (or snaps in 1 frame under Reduced Motion) camera to [param place_id] at [param target_zoom_px]
## (defaulting to `region_zoom_px` = 12 px/tile). Returns true when the place tile was resolved.
func jump_to_place(place_id: String, target_zoom_px: float = -1.0) -> bool:
	var tile := Vector2i(-1, -1)
	if _place_by_id.has(place_id):
		var p: Dictionary = _place_by_id[place_id]
		if p.get("tile") is Vector2i:
			tile = p.tile
	elif _gp_by_place.has(place_id):
		var gp: Dictionary = _gp_by_place[place_id]
		var gt: Array = Array(gp.get("tile", []))
		if gt.size() >= 2:
			tile = Vector2i(int(gt[0]), int(gt[1]))
	if tile.x < 0 or tile.y < 0:
		return false
	var z_px: float = target_zoom_px if target_zoom_px > 0.0 else float(_zcfg.get("region_zoom_px", 12.0))
	_glide_to(maxf(tile_scale(), z_px), Vector2(tile) + Vector2(0.5, 0.5))
	return true


## One zoom step by [param factor] about [param at] (local; outside the view: the centre). With motion it is an
## impulse on the zoom's speed (hud.md Map zoom: momentum), so quick steps accelerate and friction brings the zoom to
## rest; a single step travels by about [param factor]. With reduced motion it lands at once.
func zoom_by(factor: float, at: Vector2 = Vector2(-1, -1)) -> void:
	var pos: Vector2 = at if at.x >= 0 else _safe_rect().get_center()
	_glide_t = -1.0
	_anchor_tile = local_to_tile(pos)
	_anchor_pos = pos
	if _px <= 0.0:
		_px = _fit_px()
	if is_reduced_motion_active():
		_zvel = 0.0
		_set_px(clampf(tile_scale() * factor, _fit_px(), _max_px()))
		return
	var k: float = float(_zcfg.get("zoom_friction", 8.0))
	var vmax: float = float(_zcfg.get("zoom_speed_max", 6.0))
	_zvel = clampf(_zvel + log(factor) * k, -vmax, vmax)
	set_process(true)


## Back to the fit: the whole continent, centred (a glide).
func zoom_fit() -> void:
	_glide_to(_fit_px(), Vector2(_grid_size) * 0.5)


## The visible bubbles in order (for tests and the demo).
func visible_bubbles() -> Array:
	return _layer.get_children().filter(func(b): return b.visible)


## Screen pixels per tile now.
func tile_scale() -> float:
	if _grid_size == Vector2i.ZERO:
		return 1.0
	if _px <= 0.0:
		return _fit_px()
	return _px


## True while the view is moving (a glide, the zoom's momentum or a pan), for the demo checks.
func is_moving() -> bool:
	return (
		_glide_t >= 0.0
		or absf(_zvel) > 0.0005
		or _pan_vel.length() > 2.0
		or _key_vel.length() > 2.0
		or _joy_zoom_in > 0.6
		or _joy_zoom_out > 0.6
	)


## The fit: the zoom at which the whole continent fills the HUD-safe view area.
func _fit_px() -> float:
	if _grid_size == Vector2i.ZERO or size.x <= 0.0:
		return 1.0
	var sr: Rect2 = _safe_rect()
	return minf(sr.size.x / float(_grid_size.x), sr.size.y / float(_grid_size.y))


func _max_px() -> float:
	return maxf(_fit_px(), float(_zcfg.get("zoom_max_px", 18.0)))


## A glide: zoom (in log space) and centre move together from where they are to [param px] and [param centre] with an
## ease-in-out over glide_seconds, so a jump speeds up and slows down instead of snapping.
func _glide_to(px: float, centre: Vector2) -> void:
	if _px <= 0.0:
		_px = _fit_px()
	_zvel = 0.0
	_pan_vel = Vector2.ZERO
	_anchor_tile = Vector2(-1, -1)
	_glide_from_px = tile_scale()
	_glide_to_px = clampf(px, _fit_px(), _max_px())
	_glide_from_c = _center
	_glide_to_c = centre
	if is_reduced_motion_active() or float(_zcfg.get("glide_seconds", 0.45)) <= 0.0:
		_glide_t = -1.0
		_gp_last_jump_instant = true
		_center = centre
		_set_px(_glide_to_px)
		if _hi_pending.is_empty() and not hi_active():
			set_process(false)
		return
	_gp_last_jump_instant = false
	_glide_t = 0.0
	set_process(true)


func _set_px(v: float) -> void:
	_px = v
	_px_target = v
	if _anchor_tile.x >= 0:
		_center = _anchor_tile - (_anchor_pos - _safe_rect().get_center()) / _px
	_clamp_center()
	_relayout()
	var region: bool = is_region_zoom()
	if region != _was_region:
		_was_region = region
		zoom_changed.emit(region)


## The motion each frame: a glide, the zoom's momentum, the pan's fling and held arrow keys; processing stops when
## everything is at rest.
func _process(delta: float) -> void:
	_stream_hi()
	var busy: bool = false
	var joy_dir: float = (1.0 if _joy_zoom_in > 0.6 else 0.0) - (1.0 if _joy_zoom_out > 0.6 else 0.0)
	if joy_dir != 0.0:
		zoom_by(
			pow(float(_zcfg.get("zoom_step", 1.25)), joy_dir * float(_zcfg.get("joy_trigger_zoom_rate", 4.0)) * delta)
		)
		busy = true
	if _glide_t >= 0.0:
		_glide_t = minf(1.0, _glide_t + delta / maxf(0.01, float(_zcfg.get("glide_seconds", 0.45))))
		var e: float = _glide_t * _glide_t * (3.0 - 2.0 * _glide_t)
		_center = _glide_from_c.lerp(_glide_to_c, e)
		_set_px(exp(lerpf(log(_glide_from_px), log(_glide_to_px), e)))
		busy = _glide_t < 1.0
		if not busy:
			_glide_t = -1.0
	if absf(_zvel) > 0.0005:
		var lp: float = log(tile_scale()) + _zvel * delta
		var lo: float = log(_fit_px())
		var hi: float = log(_max_px())
		if lp <= lo or lp >= hi:
			lp = clampf(lp, lo, hi)
			_zvel = 0.0
		_zvel *= exp(-float(_zcfg.get("zoom_friction", 8.0)) * delta)
		_set_px(exp(lp))
		busy = true
	else:
		_zvel = 0.0
	var dir := (
		Vector2(
			float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))
		)
		if has_focus()
		else Vector2.ZERO
	)
	if dir != Vector2.ZERO:
		_key_vel = _key_vel.lerp(
			dir.normalized() * float(_zcfg.get("pan_speed", 900.0)),
			1.0 - exp(-delta * float(_zcfg.get("pan_accel", 6.0)))
		)
	else:
		_key_vel *= exp(-delta * float(_zcfg.get("pan_friction", 6.0)) * 1.5)
	var vel: Vector2 = _key_vel + (_pan_vel if not _dragging else Vector2.ZERO)
	if vel.length() > 2.0:
		var want: Vector2 = _center + vel * delta / tile_scale()
		_center = want
		_clamp_center()
		for k in 2:
			if absf(_center[k] - want[k]) > 0.0001:
				_pan_vel[k] = 0.0
				_key_vel[k] = 0.0
		_relayout()
		busy = true
	if not _dragging:
		_pan_vel *= exp(-delta * float(_zcfg.get("pan_friction", 6.0)))
		if _pan_vel.length() < 2.0:
			_pan_vel = Vector2.ZERO
	if _key_vel.length() < 2.0 and dir == Vector2.ZERO:
		_key_vel = Vector2.ZERO
	var lens_pulse_on: bool = _gsl_has_pulsing_pins and not is_reduced_motion_active()
	if lens_pulse_on:
		_gsl_pulse_phase = fposmod(_gsl_pulse_phase + delta * 2.2, TAU)
		_gsl_pulse_accum += delta
		if _gsl_pulse_accum >= 0.05:
			_gsl_pulse_accum = 0.0
			if is_visible_in_tree():
				queue_redraw()
	var has_callouts: bool = _tick_season_callouts(delta)
	if (
		not busy
		and not has_callouts
		and not lens_pulse_on
		and joy_dir == 0.0
		and dir == Vector2.ZERO
		and _pan_vel == Vector2.ZERO
		and _key_vel == Vector2.ZERO
		and _hi_pending.is_empty()
	):
		set_process(false)


## Pan stops at the continent's edges inside the HUD-safe view; an axis that fits in the safe view is centred.
func _clamp_center() -> void:
	var sc: float = tile_scale()
	var sr: Rect2 = _safe_rect()
	var half: Vector2 = sr.size * 0.5 / sc
	for k in 2:
		var g: float = float(_grid_size[k])
		if g <= half[k] * 2.0:
			_center[k] = g * 0.5
		else:
			_center[k] = clampf(_center[k], half[k], g - half[k])


## The screen position (local) of the top-left corner of the map image.
func _origin() -> Vector2:
	return _safe_rect().get_center() - _center * tile_scale()


## The local position of the centre of tile [param tile].
func tile_to_local(tile: Vector2i) -> Vector2:
	return _origin() + (Vector2(tile) + Vector2(0.5, 0.5)) * tile_scale()


## The tile point under local position [param pos].
func local_to_tile(pos: Vector2) -> Vector2:
	return (pos - _origin()) / tile_scale()


## Quantized zoom band index for world-locked label & bubble collision layouts (`LABEL_ZOOM_STEP` ratio).
static func _label_zoom_band(sc: float) -> int:
	return int(floor(log(maxf(sc, 0.01)) / log(LABEL_ZOOM_STEP)))


## Representative scale (px/tile, lower bound of [param band]) used by world-locked collision layouts so boxes solved
## in map-local space remain clear throughout the band.
static func _label_zoom_band_scale(band: int) -> float:
	return pow(LABEL_ZOOM_STEP, float(band))


## Evaluates the transition-band near-layer weight at an arbitrary scale [param sc] px/tile.
func _near_weight_at(sc: float) -> float:
	var a: float = float(_zcfg.get("near_from_px", 6.6))
	var b: float = float(_zcfg.get("near_to_px", 9.6))
	return smoothstep(a, b, sc)


## Bitmask of active place LOD tiers and bubble/label transition gates at [param sc] px/tile (constant across pans).
func _place_lod_mask(sc: float) -> int:
	var mask: int = 0
	var fit: float = _fit_px()
	var near_px: float = float(_zcfg.get("near_from_px", 6.6))
	var mid_px: float = fit * float(_zcfg.get("mid_places_from_fit", 1.35))
	var town_px: float = minf(near_px, fit * float(_zcfg.get("towns_from_fit", 1.65)))
	var v2_h_px: float = float(_zcfg.get("v2_holdings_from_px", 8.0))
	var v_px: float = maxf(near_px, float(_zcfg.get("villages_from_px", 10.5)))
	var m_px: float = maxf(near_px, float(_zcfg.get("mines_from_px", 10.5)))
	var lm_px: float = maxf(near_px, float(_zcfg.get("landmarks_from_px", 8.0)))
	var v2_p_px: float = maxf(near_px, float(_zcfg.get("v2_places_from_px", 14.0)))
	var area_px: float = float(_zcfg.get("area_bubbles_from_px", 11.5))
	if sc >= mid_px:
		mask |= 1 << 0
	if sc >= town_px:
		mask |= 1 << 1
	if sc >= maxf(town_px, v2_h_px):
		mask |= 1 << 2
	if sc >= near_px:
		mask |= 1 << 3
	if sc >= m_px:
		mask |= 1 << 4
	if sc >= maxf(m_px, v2_h_px):
		mask |= 1 << 5
	if sc >= lm_px:
		mask |= 1 << 6
	if sc >= v_px:
		mask |= 1 << 7
	if sc >= maxf(v_px, v2_h_px):
		mask |= 1 << 8
	if sc >= v2_p_px:
		mask |= 1 << 9
	if sc >= area_px:
		mask |= 1 << 10
	if sc >= 4.0:
		mask |= 1 << 11
	var nw: float = _near_weight_at(sc)
	if nw >= 0.35:
		mask |= 1 << 12
	if nw >= 0.50:
		mask |= 1 << 13
	return mask


## Map-local (world-px) anchor position of place [param p] at scale [param sc] and near weight [param w]
## (independent of viewport origin and panning).
func _marker_at_world(p: Dictionary, sc: float, w: float) -> Vector2:
	var at: Vector2 = (Vector2(p.tile) + Vector2(0.5, 0.5)) * sc
	if _near == null or not _place_art_on_map:
		return at
	var spr: Dictionary = _sprites.get(str(int(p.get("rec", {}).get("continent_id", -1))), {})
	if spr.is_empty():
		return at
	return at + Vector2(0.0, float(spr.size_tiles) * sc * 0.3 * w)


## Estimated nameplate box size (px) for place [param p] using the cached font metrics.
func _place_label_box_size(p: Dictionary, font: Font = null) -> Vector2:
	var kind: String = str(p.get("kind", ""))
	var pname: String = str(p.get("name", ""))
	var fs: int = (
		14 if kind == "great_seat" else (13 if kind in ["minor_seat", "city", "sect_hall", "town", "market"] else 12)
	)
	var f: Font = font if font != null else get_theme_default_font()
	var fid: int = f.get_instance_id() if f != null else 0
	var lkey: String = "%d|%d|%s" % [fid, fs, pname]
	if not _label_sizes.has(lkey):
		_label_sizes[lkey] = (
			f.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			if f != null
			else Vector2(float(pname.length()) * float(fs) * 0.56, float(fs) * 1.2)
		)
	var sz: Vector2 = _label_sizes[lkey]
	var pad_x: float = 10.0 if kind == "great_seat" else 8.0
	return sz + Vector2(pad_x, 4.0)


## Estimated screen-space footprint (silhouette or marker) for place [param p] at local point [param at].
func _place_footprint_rect(p: Dictionary, at: Vector2, w: float, dot: float, far_seat_px: float) -> Rect2:
	var pid: String = str(p.get("id", ""))
	if w >= 0.35 and _gp_by_place.has(pid):
		var gp_vis: Dictionary = near_gp_visual_for(pid)
		if bool(gp_vis.get("active", false)):
			var gp_side: float = float(gp_vis.get("side", GP_NEAR_COMPLETED_MIN_PX))
			return Rect2(at - Vector2(gp_side * 0.46, gp_side * 0.88), Vector2(gp_side * 0.92, gp_side * 0.90))
	var kind: String = str(p.get("kind", ""))
	var full_side: float = _place_symbol_side(p)
	if kind == "great_seat" and full_side > 0.0:
		var draw_side: float = lerpf(far_seat_px, full_side, w)
		return Rect2(at - Vector2(draw_side * 0.46, draw_side * 0.88), Vector2(draw_side * 0.92, draw_side * 0.90))
	if full_side > 0.0 and w >= 0.35:
		return Rect2(at - Vector2(full_side * 0.44, full_side * 0.88), Vector2(full_side * 0.88, full_side * 0.90))
	var r: float = maxf(6.5, dot * 1.65) + 3.0 if kind == "great_seat" else dot + 4.0
	return Rect2(at - Vector2(r, r), Vector2(r * 2.0, r * 2.0))


## Computes and caches world-locked (map-local) radial offsets for all zoom-active MapBubbles per zoom band,
## completely independent of viewport origin, viewport size, and HUD blocked rects so panning never rotates bubbles.
func _ensure_bubble_world_layout(sc: float, w: float) -> void:
	var band: int = _label_zoom_band(sc)
	var lod_mask: int = _place_lod_mask(sc)
	var bkey: String = (
		"%d|%d|%d|%d|%d|%s|%s|%s|%d|%d"
		% [
			band,
			lod_mask,
			_places_ver,
			_bubbles_ver,
			_gp_ver,
			str(_all_names),
			_player_place,
			_destination_id,
			_locale_ver,
			int(round(_fit_px() * 100.0)),
		]
	)
	if bkey == _bubble_world_cache_key:
		return
	var area_from_px: float = float(_zcfg.get("area_bubbles_from_px", 11.5))
	var groups: Dictionary = {}
	for b in _layer.get_children():
		var mb: MapBubble = b
		if mb.kind != "player" and mb.kind != "abode" and (w < 0.5 or sc < area_from_px):
			continue
		var key: String = mb.place_id if mb.place_id != "" else ("%d,%d" % [mb.tile.x, mb.tile.y])
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mb)
	var sc_band: float = _label_zoom_band_scale(band)
	var w_band: float = _near_weight_at(sc_band)
	var w_hi: float = _near_weight_at(minf(sc_band * LABEL_ZOOM_STEP, _max_px()))
	var w_eff: float = maxf(w_band, 0.5) if w >= 0.5 else w_band
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	var dot: float = _place_radius * lerpf(1.0, 1.5, w_eff)
	var pid_order: Array = groups.keys()
	pid_order.sort_custom(
		func(a: String, b: String) -> bool:
			if (a == _player_place) != (b == _player_place):
				return a == _player_place
			var ra: Dictionary = _place_by_id.get(a, {})
			var rb: Dictionary = _place_by_id.get(b, {})
			var la: int = _place_sort_rank(ra) if not ra.is_empty() else 9
			var lb: int = _place_sort_rank(rb) if not rb.is_empty() else 9
			return la < lb if la != lb else a < b
	)
	var world_places: Array = []
	if sc >= 4.0 and not pid_order.is_empty():
		for p in _places_sorted:
			if _place_hidden_at(p, sc):
				continue
			var vp_id: String = str(p.id)
			var is_priority_lbl: bool = (
				str(p.get("kind", "")) == "great_seat" or vp_id == _player_place or vp_id == _destination_id
			)
			var pat_w: Vector2 = _marker_at_world(p, sc_band, w_eff)
			var has_lbl: bool = w >= 0.5 and _place_has_default_label(p)
			var bsz: Vector2 = _place_label_box_size(p) if (has_lbl or is_priority_lbl) else Vector2.ZERO
			world_places.append(
				{
					"id": vp_id,
					"at": pat_w,
					"fp": _place_footprint_rect(p, pat_w, w_hi if w >= 0.35 else w_band, dot, far_seat_px),
					"has_lbl": has_lbl,
					"priority_lbl": is_priority_lbl,
					"bsz": bsz,
					"lbl": Rect2(pat_w + Vector2(-bsz.x * 0.5, 5.0), bsz) if has_lbl else Rect2(),
				}
			)
	var placed_bubble_world_rects: Array = []
	var sig_parts: PackedStringArray = PackedStringArray()
	for pid in pid_order:
		var ordered: Array = BubbleLayout.sort_bubbles(groups[pid])
		var kinds: Array = ordered.map(func(x): return str((x as MapBubble).kind))
		var place_rec: Dictionary = _place_by_id.get(pid, {})
		var sym_side: float = _place_symbol_side(place_rec) if not place_rec.is_empty() else 0.0
		var eff_w: float = w_eff
		if w >= 0.5 and _gp_by_place.has(pid):
			var gp_vis: Dictionary = near_gp_visual_for(pid, sc_band)
			if bool(gp_vis.get("active", false)):
				sym_side = float(gp_vis.get("side", sym_side))
				eff_w = 1.0
		elif not place_rec.is_empty() and str(place_rec.get("kind", "")) == "great_seat" and sym_side > 0.0:
			sym_side = lerpf(far_seat_px, sym_side, w_hi)
			eff_w = 1.0
		elif sym_side > 0.0 and w >= 0.5:
			eff_w = 1.0
		var origin_w: Vector2 = (Vector2((ordered[0] as MapBubble).tile) + Vector2(0.5, 0.5)) * sc_band
		var obstacles: Array = []
		if sc >= 4.0:
			for vp in world_places:
				if (vp.at as Vector2).distance_squared_to(origin_w) > 57600.0:
					continue
				if bool(vp.priority_lbl):
					var p_bsz: Vector2 = vp.bsz
					var p_box := Rect2((vp.at as Vector2) + Vector2(-p_bsz.x * 0.5, 4.0), p_bsz).grow(6.0)
					obstacles.append(Rect2(p_box.position - origin_w, p_box.size))
				if str(vp.id) != pid:
					obstacles.append(Rect2((vp.fp as Rect2).position - origin_w, (vp.fp as Rect2).size).grow(2.0))
					if bool(vp.has_lbl) and not bool(vp.priority_lbl):
						obstacles.append(Rect2((vp.lbl as Rect2).position - origin_w, (vp.lbl as Rect2).size).grow(3.0))
				elif bool(vp.has_lbl) and not bool(vp.priority_lbl):
					var own_bsz: Vector2 = vp.bsz
					var own_box := Rect2((vp.at as Vector2) + Vector2(-own_bsz.x * 0.5, 4.0), own_bsz).grow(3.0)
					obstacles.append(Rect2(own_box.position - origin_w, own_box.size))
			for br in placed_bubble_world_rects:
				if (br as Rect2).get_center().distance_squared_to(origin_w) <= 57600.0:
					obstacles.append(Rect2((br as Rect2).position - origin_w, (br as Rect2).size).grow(2.0))
		var placed: Array = BubbleLayout.compute_offsets(
			kinds, sym_side, eff_w, MapBubble.PLAYER_PX, MapBubble.AREA_PX, obstacles
		)
		for i in ordered.size():
			var mb: MapBubble = ordered[i]
			if i < placed.size():
				mb.cluster_offset = placed[i].offset
				if not mb.anchor_dir.is_equal_approx(placed[i].anchor_dir):
					mb.anchor_dir = placed[i].anchor_dir
					mb.queue_redraw()
			var mpos_w: Vector2 = (Vector2(mb.tile) + Vector2(0.5, 0.5)) * sc_band + mb.cluster_offset - mb.size * 0.5
			placed_bubble_world_rects.append(Rect2(mpos_w, mb.size))
			sig_parts.append(
				"%s:%d,%d:%d,%d:%d,%d"
				% [
					mb.kind,
					mb.tile.x,
					mb.tile.y,
					int(round(mb.cluster_offset.x)),
					int(round(mb.cluster_offset.y)),
					int(round(mb.size.x)),
					int(round(mb.size.y)),
				]
			)
	_bubble_world_cache_key = bkey
	_active_bubbles_world_sig = "|".join(sig_parts)


func _relayout() -> void:
	if _px <= 0.0 and size.x > 0.0 and _grid_size != Vector2i.ZERO:
		_px = _fit_px()
		_px_target = _px
		_clamp_center()
	_sync_border_mesh()
	if hi_active():
		set_process(true)
	var w: float = near_weight()
	var sc: float = tile_scale()
	var area_from_px: float = float(_zcfg.get("area_bubbles_from_px", 11.5))
	_ensure_bubble_world_layout(sc, w)
	var vp_rect := Rect2(Vector2.ZERO, size)
	for b in _layer.get_children():
		var mb: MapBubble = b
		if mb.kind != "player" and mb.kind != "abode" and (w < 0.5 or sc < area_from_px):
			mb.visible = false
			mb.modulate.a = clampf(w, 0.0, 1.0)
			continue
		var at: Vector2 = tile_to_local(mb.tile) + mb.cluster_offset - mb.size * 0.5
		mb.position = at
		var local_r := Rect2(at, mb.size)
		var global_r := Rect2(global_position + at, mb.size)
		var shown: bool = (
			vp_rect.encloses(local_r)
			and not _blocked.any(func(z): return (z as Rect2).intersects(global_r))
		)
		mb.visible = shown
		mb.modulate.a = 1.0 if (mb.kind == "player" or mb.kind == "abode") else clampf(w, 0.0, 1.0)
	_relayout_great_projects(w, sc)
	_rebuild_traveler_overlay()
	_rebuild_strategic_overlays()
	_sync_pre_draw_layers(w, sc)
	queue_redraw()


## Synchronizes child terrain shader uniforms/painted layers and alive-layer transform/smoke sources ahead of `_draw()`
## so `_draw()` stays strictly read-only on scene nodes with zero 1-frame lag.
func _sync_pre_draw_layers(w: float, sc: float) -> void:
	_sync_terrain_view(sc)
	if _alive != null:
		_alive.set_map_view(_origin(), sc, w, _grid_size)
		_alive.set_safe_rect(_safe_rect())
	_sync_alive_smoke(w, sc)
	_sync_alive_travelers()
	_sync_alive_strategic_overlays()


func _sync_terrain_view(sc: float) -> void:
	if _terrain == null or not _terrain.is_ready():
		return
	var org: Vector2 = _origin()
	_terrain.set_view(org, sc, Vector2(_grid_size))
	if _terrain.is_painted():
		var map_rect := Rect2(org, Vector2(_grid_size) * sc)
		var layers: Array = []
		if _near != null:
			layers.append([_near, map_rect, null])
		layers.append_array(_hi_layers())
		_terrain.set_layers(layers)


func _sync_alive_smoke(w: float, sc: float) -> void:
	if _alive == null:
		return
	var smoky: bool = _alive.is_running() and sc >= _alive.smoke_from_px() and w >= 0.5
	if not smoky:
		if _alive.smoke_count() > 0:
			_alive.set_smoke_sources([])
		return
	var smoke_kinds: Array = _alive.smoke_kinds()
	var smoke: Array = []
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	var view := Rect2(Vector2.ZERO, size)
	for p in _places_sorted:
		var kind: String = str(p.get("kind", ""))
		if not (kind in smoke_kinds):
			continue
		var hover: bool = p.id == _hover_id
		if not hover and _place_hidden_at(p, sc):
			continue
		var at: Vector2 = _marker_at(p)
		if not view.has_point(at):
			continue
		var pid: String = str(p.id)
		var gp: Dictionary = _gp_by_place.get(pid, {})
		var gp_vis: Dictionary = near_gp_visual_for(pid, sc) if not gp.is_empty() else {}
		if bool(gp_vis.get("active", false)) and gp_vis.get("tex", null) != null:
			continue
		var tex: Texture2D = _place_symbol(p)
		var full_side: float = _place_symbol_side(p)
		if tex == null or full_side <= 0.0:
			continue
		var side: float = lerpf(far_seat_px, full_side, w) if kind == "great_seat" else full_side
		smoke.append([at + Vector2(side * 0.16, -side * 0.62), side, fposmod(float(hash(pid) % 1000) / 1000.0, 1.0)])
	_alive.set_smoke_sources(smoke)


func _draw() -> void:
	var t_draw: int = Time.get_ticks_usec()
	_gsl_occluder_rects.clear()
	_gsl_sect_label_rects.clear()
	_gsl_drawn_pin_rects.clear()
	_drawn_place_icon_rects.clear()
	_drawn_sect_label_rects.clear()
	_drawn_sprite_rects = preload("res://src/ui/widgets/map_label_avoidance.gd").collect_sprite_rects(_gp_layer, _layer)
	if is_grand_sim_lens(_province_mode):
		_gsl_occluder_rects.append_array(_drawn_sprite_rects)
	_draw_map()
	draw_usec = Time.get_ticks_usec() - t_draw


func _draw_map() -> void:
	var w: float = near_weight()
	var sc: float = tile_scale()
	var map_rect := Rect2(_origin(), Vector2(_grid_size) * sc)
	var terrain: bool = _terrain != null and _terrain.is_ready()
	var painted: bool = terrain and _terrain.is_painted()
	_draw_outer_paper_sea_backdrop(map_rect, w, terrain, painted)
	var analytical_lens: bool = _province_mode != MODE_TERRAIN
	var far: Texture2D = _far if _far != null else (_near if _near != null else _texture)
	var near: Texture2D = _near if _near != null else far
	var base_mod: Color = Color(0.80, 0.78, 0.74, 1.0) if analytical_lens else Color.WHITE
	if w < 1.0 and far != null and not painted:
		draw_texture_rect(far, map_rect, false, Color(base_mod.r, base_mod.g, base_mod.b, 1.0 - w) if terrain else base_mod)
	if w > 0.0 and near != null and not terrain:
		draw_texture_rect(near, map_rect, false, Color(base_mod.r, base_mod.g, base_mod.b, w))
	var pol: float = 1.0 - w
	var pol_tint: float = lerpf(1.0, float(_zcfg.get("political_near", 0.45)), w)
	if analytical_lens:
		var desat_tex: ImageTexture = _ensure_land_desat_mask()
		if desat_tex != null:
			draw_texture_rect(desat_tex, map_rect, false, Color.WHITE)
		else:
			draw_rect(map_rect, Color(0.24, 0.22, 0.19, 0.40), true)
	if _prov_tint != null:
		var mode_a: float
		if _province_mode == MODE_SECT_REALMS:
			mode_a = float(_zcfg.get("sect_realms_alpha_cb" if _colourblind else "sect_realms_alpha", 0.50 if _colourblind else 0.42)) * lerpf(1.0, 0.72, w)
		elif is_grand_sim_lens(_province_mode):
			mode_a = float(_zcfg.get("strategic_lens_alpha", 0.92)) * 0.62
		elif is_strategic_lens(_province_mode):
			mode_a = float(_zcfg.get("strategic_lens_alpha", 0.92))
		else:
			mode_a = float(_zcfg.get("province_mode_alpha", 0.74))
		draw_texture_rect(_prov_tint, map_rect, false, Color(1, 1, 1, mode_a))
	elif pol_tint > 0.0 and _tint != null:
		var pol_alpha: float = float(
			_zcfg.get("political_alpha_cb" if _colourblind else "political_alpha", 0.50 if _colourblind else 0.35)
		)
		draw_texture_rect(_tint, map_rect, false, Color(1, 1, 1, pol_alpha * pol_tint))
	var t_b: int = Time.get_ticks_usec()
	var border_pol: float = lerpf(1.0, float(_zcfg.get("border_bold_near", 0.8)), w)
	if analytical_lens:
		border_pol = maxf(border_pol, 0.92)
	_draw_borders(border_pol)
	if _hover_region < 0 and -_hover_region != _selected_province:
		_draw_province_outline(-_hover_region, [[2.0, Color(0.95, 0.88, 0.65, 0.55)]])
	if _selected_province > 0:
		_draw_province_outline(
			_selected_province,
			[
				[5.5, Color(0.098, 0.059, 0.031, 0.72)],
				[2.8, Color(1.0, 0.847, 0.4, 0.96)],
				[1.8, Color(1.0, 0.969, 0.82, 0.75)]
			]
		)
	draw_parts["borders"] = Time.get_ticks_usec() - t_b
	if _province_mode == MODE_GOODS and not _prov_goods.is_empty():
		var t_g: int = Time.get_ticks_usec()
		_draw_province_goods()
		draw_parts["goods_icons"] = Time.get_ticks_usec() - t_g
	if (
		is_strategic_lens(_province_mode)
		and (
			not _gsl_pins.is_empty()
			or not _lens_markers.is_empty()
			or not _lens_trade_links.is_empty()
			or not _lens_prov_borders.is_empty()
		)
	):
		var t_l: int = Time.get_ticks_usec()
		_draw_lens_overlays()
		draw_parts["lens_overlays"] = Time.get_ticks_usec() - t_l
	_draw_travel_route()
	if w > 0.0 and not _hi.is_empty() and not terrain:
		_draw_hi(w)
	if w > 0.0 and _near != null and _place_art_on_map:
		var by_rank: Array = _places.duplicate()
		by_rank.sort_custom(func(a, b): return _label_rank(a) > _label_rank(b))
		for p in by_rank:
			var spr: Dictionary = _sprites.get(str(int(p.get("rec", {}).get("continent_id", -1))), {})
			var tex_s: Texture2D = _sprite_texture(spr) if not spr.is_empty() else null
			if tex_s != null:
				var side: float = float(spr.size_tiles) * sc
				draw_texture_rect(
					tex_s,
					Rect2(tile_to_local(p.tile) - Vector2(side, side) * 0.5, Vector2(side, side)),
					false,
					Color(1, 1, 1, w)
				)
	var t_p: int = Time.get_ticks_usec()
	var dot: float = _place_radius * lerpf(1.0, 1.5, w)
	var font: Font = get_theme_default_font()
	var ew: float = emblem_fade_weight()
	var need_far_taken: bool = ew > 0.05 and not _gp_emblem_nodes.is_empty()
	var far_taken: Dictionary = {}
	var view := Rect2(Vector2(-160, -80), size + Vector2(320, 160))
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	var village_unlabeled_a: float = float(_zcfg.get("village_unlabeled_alpha", 0.62))
	for p in _places_sorted:
		var hover: bool = p.id == _hover_id
		if not hover and _place_hidden_at(p, sc):
			continue
		var at: Vector2 = _marker_at(p)
		if not view.has_point(at):
			continue
		var tier_a: float = 1.0 if hover else _place_fade_alpha(p, sc)
		if tier_a <= 0.01:
			continue
		var kind: String = str(p.get("kind", ""))
		var pid: String = str(p.id)
		var gp: Dictionary = _gp_by_place.get(pid, {})
		var gp_vis: Dictionary = near_gp_visual_for(pid, sc) if (not gp.is_empty() and w > 0.0) else {}
		var gp_tex: Texture2D = gp_vis.get("tex", null) as Texture2D if bool(gp_vis.get("active", false)) else null
		var tex: Texture2D = _place_symbol(p)
		var full_side: float = _place_symbol_side(p)
		var draw_side: float = 0.0
		if gp_tex != null and w > 0.0:
			var gp_side: float = float(gp_vis.get("side", GP_NEAR_COMPLETED_MIN_PX))
			var gp_mod: Color = gp_vis.get("modulate", GP_NEAR_COMPLETED_MODULATE) as Color
			var gp_w: float = w * tier_a
			var gp_col := (
				Color(
					minf(gp_mod.r * 1.12, 1.16),
					minf(gp_mod.g * 1.07, 1.12),
					minf(gp_mod.b * 0.94, 1.02),
					minf(gp_mod.a + 0.06, 1.0) * gp_w
				)
				if hover
				else Color(gp_mod.r, gp_mod.g, gp_mod.b, gp_mod.a * gp_w)
			)
			_draw_ellipse(
				at + Vector2(0.0, 1.5), gp_side * 0.38, gp_side * 0.13, Color(0.11, 0.07, 0.04, 0.30 * gp_mod.a * gp_w)
			)
			draw_texture_rect(
				gp_tex, Rect2(at - Vector2(gp_side * 0.5, gp_side * 0.90), Vector2(gp_side, gp_side)), false, gp_col
			)
			var gp_icon_r := Rect2(at - Vector2(gp_side * 0.50, gp_side * 0.90), Vector2(gp_side, gp_side * 0.90))
			_drawn_place_icon_rects.append(gp_icon_r)
			if is_grand_sim_lens(_province_mode):
				_gsl_occluder_rects.append(gp_icon_r)
			draw_side = gp_side
			if need_far_taken and w >= 0.35:
				_take_box(
					far_taken, Rect2(at - Vector2(gp_side * 0.46, gp_side * 0.88), Vector2(gp_side * 0.92, gp_side * 0.90))
				)
			if p.id == _destination_id:
				draw_arc(
					at - Vector2(0.0, gp_side * 0.42),
					gp_side * 0.54,
					0.0,
					TAU,
					32,
					Color(1.0, 0.85, 0.25, 0.95 * gp_w),
					2.2,
					true
				)
		if gp_tex != null and w >= 0.5:
			pass
		elif kind == "great_seat":
			if tex != null and full_side > 0.0:
				var seat_a: float = ((1.0 - w) if gp_tex != null else 1.0) * tier_a
				draw_side = lerpf(far_seat_px, full_side, w)
				var plinth_a: float = lerpf(0.88, 0.36, w) * seat_a
				_draw_ellipse(
					at + Vector2(0.0, 2.0), draw_side * 0.42, draw_side * 0.16, Color(0.11, 0.07, 0.04, 0.48 * seat_a)
				)
				_draw_ellipse(
					at + Vector2(0.0, 1.0), draw_side * 0.34, draw_side * 0.13, Color(0.17, 0.11, 0.06, plinth_a)
				)
				_draw_ellipse(
					at + Vector2(0.0, 0.5),
					draw_side * 0.28,
					draw_side * 0.10,
					Color(0.96, 0.86, 0.54, 0.95 * seat_a) if hover else Color(0.79, 0.64, 0.35, plinth_a)
				)
				draw_texture_rect(
					tex,
					Rect2(at - Vector2(draw_side * 0.5, draw_side * 0.90), Vector2(draw_side, draw_side)),
					false,
					Color(1.15, 1.05, 0.82, seat_a) if hover else Color(1.0, 1.0, 1.0, seat_a)
				)
				var seat_icon_r := Rect2(at - Vector2(draw_side * 0.50, draw_side * 0.90), Vector2(draw_side, draw_side * 0.90))
				_drawn_place_icon_rects.append(seat_icon_r)
				if is_grand_sim_lens(_province_mode):
					_gsl_occluder_rects.append(seat_icon_r)
				if need_far_taken:
					_take_box(
						far_taken,
						Rect2(at - Vector2(draw_side * 0.46, draw_side * 0.88), Vector2(draw_side * 0.92, draw_side * 0.90))
					)
				if p.id == _destination_id:
					draw_arc(
						at - Vector2(0, draw_side * 0.42),
						draw_side * 0.56,
						0.0,
						TAU,
						32,
						Color(1.0, 0.85, 0.25, 0.95 * seat_a),
						2.2,
						true
					)
			else:
				var gr: float = maxf(6.5, dot * 1.65)
				_diamond(at, gr + 2.5, Color(0.17, 0.11, 0.06, 0.95 * tier_a))
				_diamond(at, gr + 1.0, Color(0.96, 0.86, 0.54, tier_a) if hover else Color(0.79, 0.64, 0.35, 0.98 * tier_a))
				_diamond(at, gr - 1.2, Color(0.90, 0.81, 0.63, 0.98 * tier_a))
				_diamond(at, 2.2, Color(0.17, 0.11, 0.06, 0.95 * tier_a))
				if need_far_taken:
					_take_box(far_taken, Rect2(at - Vector2(gr + 3.0, gr + 3.0), Vector2((gr + 3.0) * 2.0, (gr + 3.0) * 2.0)))
				if p.id == _destination_id:
					draw_arc(at, gr + 6.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.25, 0.95 * tier_a), 2.0, true)
		elif tex != null and full_side > 0.0:
			if w > 0.0 and gp_tex == null:
				draw_side = full_side
				var unlabeled_hamlet: bool = (
					kind == "village"
					and not hover
					and not _all_names
					and p.id != _player_place
					and p.id != _destination_id
				)
				var alpha_sym: float = (
					(village_unlabeled_a * w) if unlabeled_hamlet else ((0.86 * w) if kind == "village" else w)
				) * tier_a
				_draw_ellipse(
					at + Vector2(0.0, 1.5),
					full_side * 0.36,
					full_side * 0.13,
					Color(0.11, 0.07, 0.04, 0.28 * alpha_sym)
				)
				var c := (
					Color(1.15, 1.05, 0.80, w * tier_a)
					if hover
					else (Color(0.93, 0.89, 0.80, alpha_sym) if unlabeled_hamlet else Color(1.0, 1.0, 1.0, alpha_sym))
				)
				draw_texture_rect(
					tex, Rect2(at - Vector2(full_side * 0.5, full_side * 0.92), Vector2(full_side, full_side)), false, c
				)
				if kind in ["minor_seat", "sect_hall", "city"]:
					var city_icon_r := Rect2(at - Vector2(full_side * 0.50, full_side * 0.92), Vector2(full_side, full_side * 0.92))
					_drawn_place_icon_rects.append(city_icon_r)
					if is_grand_sim_lens(_province_mode):
						_gsl_occluder_rects.append(city_icon_r)
				if need_far_taken and w >= 0.35:
					_take_box(
						far_taken,
						Rect2(
							at - Vector2(full_side * 0.44, full_side * 0.88),
							Vector2(full_side * 0.88, full_side * 0.90)
						)
					)
				if p.id == _destination_id:
					draw_arc(
						at - Vector2(0, full_side * 0.4),
						full_side * 0.55,
						0.0,
						TAU,
						32,
						Color(1, 0.85, 0.2, w * tier_a),
						2.0,
						true
					)
			if w < 0.5:
				var rk: int = clampi(_label_rank(p), 0, 3)
				var dr: float = dot * (1.2 if hover else lerpf(float(_rank_scale[rk]), 1.0, w))
				var da: float = (1.0 - w * 2.0) * (1.0 if hover else lerpf(float(_rank_alpha[rk]), 1.0, w)) * tier_a
				if kind in ["minor_seat", "sect_hall", "city"]:
					_diamond(at, dr + 2.2, Color(0.17, 0.11, 0.06, da))
					_diamond(at, dr + 1.0, Color(0.96, 0.86, 0.54, da) if hover else Color(0.79, 0.64, 0.35, da))
					_diamond(at, maxf(1.5, dr - 0.6), Color(0.90, 0.81, 0.63, da))
					draw_circle(at, 1.4, Color(0.17, 0.11, 0.06, da))
				else:
					_diamond(at, dr + 1.5, Color(0.17, 0.11, 0.06, da))
					_diamond(at, dr, Color(0.96, 0.86, 0.54, da) if hover else Color(0.88, 0.79, 0.59, da))
				if need_far_taken:
					_take_box(far_taken, Rect2(at - Vector2(dr + 3.0, dr + 3.0), Vector2((dr + 3.0) * 2.0, (dr + 3.0) * 2.0)))
				if p.id == _destination_id:
					draw_arc(at, dr + 6.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.25, da), 2.0, true)
		else:
			var rk: int = clampi(_label_rank(p), 0, 3)
			var unlabeled_mine: bool = kind == "mine" and not hover and not _place_has_default_label(p)
			var dr: float = dot * (
				1.18
				if hover
				else (lerpf(float(_rank_scale[rk]) * 0.78, 0.72, w) if unlabeled_mine else lerpf(float(_rank_scale[rk]), 0.95, w))
			)
			var da: float = (
				(1.0 if hover else (village_unlabeled_a * 0.88 if unlabeled_mine else lerpf(float(_rank_alpha[rk]), 0.92, w)))
				* (maxf(0.0, 1.0 - w * 2.0) if (gp_tex != null and w > 0.0) else 1.0)
				* tier_a
			)
			if da > 0.01:
				var rim: float = 1.1 if unlabeled_mine else 1.4
				var fill_c: Color = (
					Color(0.98, 0.88, 0.56, da)
					if hover
					else (Color(0.76, 0.70, 0.58, da) if unlabeled_mine else Color(0.85, 0.80, 0.66, da))
				)
				_diamond(at, dr + rim, Color(0.17, 0.11, 0.06, da))
				_diamond(at, dr, fill_c)
				if need_far_taken:
					_take_box(far_taken, Rect2(at - Vector2(dr + 3.0, dr + 3.0), Vector2((dr + 3.0) * 2.0, (dr + 3.0) * 2.0)))
			if p.id == _destination_id and gp_tex == null:
				draw_arc(at, dr + 6.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.25, tier_a), 2.0, true)
	if need_far_taken:
		for b in _layer.get_children():
			var mb: MapBubble = b
			if mb.visible:
				_take_box(far_taken, Rect2(mb.position, mb.size).grow(3.0))
		for gc in _gp_layer.get_children():
			if gc is Control and (gc as Control).visible:
				_take_box(far_taken, Rect2((gc as Control).position, (gc as Control).size).grow(2.0))
		var visible_realm_names: Dictionary = {}
		if pol > 0.05 and _region_font != null:
			var orig_r: Vector2 = _origin()
			for rplan in _ensure_realm_world_layout(_region_font):
				var rname_u: String = str(rplan.get("name", "")).to_upper().strip_edges()
				if rname_u != "":
					visible_realm_names[rname_u] = true
				var rwb: Rect2 = rplan.world_box
				_take_box(far_taken, Rect2(rwb.position + orig_r, rwb.size).grow(4.0))
		_draw_far_landmark_names(ew, far_taken, font, visible_realm_names)
	# Draw continental sect-name labels strictly ABOVE place/city/pavilion icons (with crisp halo)
	# so icons never cover sect lettering, while keeping Grand-Sim `+N` lens badges above labels.
	if pol > 0.0 and _region_font != null:
		_sect_labels_drawn_above_icons = true
		_draw_names(pol)
	if w >= 0.5:
		var world_labels: Array = _ensure_place_label_world_layout(font)
		var lbl_w: float = smoothstep(0.48, 0.72, w)
		var has_vp: bool = size.x > LABEL_EDGE_MARGIN * 2.0 and size.y > LABEL_EDGE_MARGIN * 2.0
		var vp_bounds := Rect2(
			Vector2(LABEL_EDGE_MARGIN, LABEL_EDGE_MARGIN),
			Vector2(maxf(0.0, size.x - LABEL_EDGE_MARGIN * 2.0), maxf(0.0, size.y - LABEL_EDGE_MARGIN * 2.0))
		)
		var hud_exclusions: Array[Rect2] = _label_exclusion_rects()
		var snap: bool = not is_moving()
		var hover_drawn: bool = false
		for pl in world_labels:
			var at_l: Vector2 = _marker_at(pl.p)
			var raw_pos: Vector2 = at_l + (pl.off as Vector2)
			if snap:
				raw_pos = Vector2(round(raw_pos.x), round(raw_pos.y))
			var chosen := Rect2(raw_pos, pl.bsz)
			if (has_vp and not vp_bounds.encloses(chosen)) or _intersects_any(hud_exclusions, chosen):
				continue
			var is_hov: bool = str(pl.id) == _hover_id
			if is_hov:
				hover_drawn = true
			var l_tier: float = 1.0 if is_hov else _place_fade_alpha(pl.p, sc)
			var edge_clr: float = _box_edge_clearance(chosen, vp_bounds, has_vp, hud_exclusions)
			var edge_a: float = 1.0 if is_hov else lerpf(0.72, 1.0, smoothstep(0.0, 8.0, edge_clr))
			var alpha: float = lbl_w * l_tier * edge_a
			if alpha <= 0.01:
				continue
			_draw_place_nameplate(pl, chosen, font, alpha, is_hov)
		if _hover_id != "" and not hover_drawn and lbl_w > 0.01:
			var hp: Dictionary = _place_by_id.get(_hover_id, {})
			if not hp.is_empty() and not _place_hidden_at(hp, sc):
				var hov_info: Dictionary = _hover_overlay_label(hp, font, snap)
				var hbox: Rect2 = hov_info.box
				if (not has_vp or vp_bounds.encloses(hbox)) and not _intersects_any(hud_exclusions, hbox):
					_draw_place_nameplate(hov_info, hbox, font, lbl_w, true)
	draw_parts["places"] = Time.get_ticks_usec() - t_p
	if _region_font != null and not _prov_names.is_empty():
		var t_n: int = Time.get_ticks_usec()
		_draw_province_names()
		draw_parts["province_names"] = Time.get_ticks_usec() - t_n
	# Draw Grand-Sim strategic lens pins & `+N` cluster pills strictly ABOVE 3D sprites,
	# sect realm names, place nameplates, and province labels so NO badge is ever occluded.
	if is_grand_sim_lens(_province_mode) and not _gsl_pins.is_empty():
		var t_gp: int = Time.get_ticks_usec()
		_draw_grand_sim_lens_pins(font, sc, _origin(), view)
		draw_parts["lens_pins"] = Time.get_ticks_usec() - t_gp
	if _alive == null:
		var eff_rm: bool = is_reduced_motion_active()
		if not _prepared_lens_links.is_empty():
			var link_hov: int = _hover_overlay_idx if _hover_overlay_kind == "lens_link" else -1
			AliveLayer.draw_strategic_links_on(self, _prepared_lens_links, 0.0, eff_rm, _colourblind, w, link_hov)
		if not _traveler_trails.is_empty() or not _traveler_clusters.is_empty():
			AliveLayer.draw_traveler_overlay_on(
				self,
				_traveler_trails,
				_traveler_clusters,
				0.0,
				_colourblind,
				_hover_traveler_idx,
				_focus_traveler_idx,
				w,
				0.0,
				eff_rm
			)
		if not _prepared_lens_markers.is_empty():
			var mark_hov: int = _hover_overlay_idx if _hover_overlay_kind == "lens_marker" else -1
			AliveLayer.draw_medallion_markers_on(self, _prepared_lens_markers, 0.0, eff_rm, w, mark_hov, _safe_rect())
		if not _prepared_happenings.is_empty():
			var hap_hov: int = _hover_overlay_idx if _hover_overlay_kind == "happening" else -1
			AliveLayer.draw_medallion_markers_on(self, _prepared_happenings, 0.0, eff_rm, w, hap_hov, _safe_rect())
		if not _prepared_callouts.is_empty():
			var call_hov: int = _hover_overlay_idx if _hover_overlay_kind == "callout" else -1
			AliveLayer.draw_season_callouts_on(self, _prepared_callouts, 0.0, eff_rm, call_hov)


## Configures real multi-waypoint `Fastest` vs `Safest Roads` travel preview paths and hazard highlights (`T2-05`).
## Pass empty arrays to revert to the default quadratic-Bezier destination arc.
func set_travel_route_preview(
	dest_id: String,
	fastest_waypoints: Array,
	safest_waypoints: Array = [],
	hazard_waypoints: Array = [],
	safe_roads_active: bool = false
) -> void:
	_travel_preview_dest_id = dest_id
	_travel_fastest_waypoints = _normalize_tile_waypoints(fastest_waypoints)
	_travel_safest_waypoints = _normalize_tile_waypoints(safest_waypoints)
	_travel_hazard_waypoints = []
	for raw_h in hazard_waypoints:
		if raw_h is Dictionary:
			var hd: Dictionary = raw_h as Dictionary
			var tv: Vector2 = _coerce_tile_vec2(hd.get("tile", null))
			if tv.x >= 0.0 and tv.y >= 0.0:
				_travel_hazard_waypoints.append(
					{
						"tile": tv,
						"danger": int(hd.get("danger", 3)),
						"hazard": float(hd.get("hazard", 0.7)),
					}
				)
	_travel_safe_roads_active = safe_roads_active
	queue_redraw()


## Clears any multi-waypoint travel route preview.
func clear_travel_route_preview() -> void:
	_travel_preview_dest_id = ""
	_travel_fastest_waypoints.clear()
	_travel_safest_waypoints.clear()
	_travel_hazard_waypoints.clear()
	_travel_safe_roads_active = false
	queue_redraw()


## Returns the currently configured multi-waypoint travel route preview state for deterministic tests.
func travel_route_preview() -> Dictionary:
	return {
		"dest_id": _travel_preview_dest_id,
		"fastest": _travel_fastest_waypoints.duplicate(),
		"safest": _travel_safest_waypoints.duplicate(),
		"hazards": _travel_hazard_waypoints.duplicate(true),
		"safe_roads_active": _travel_safe_roads_active,
	}


static func _coerce_tile_vec2(raw: Variant) -> Vector2:
	if raw is Vector2i:
		var vi: Vector2i = raw as Vector2i
		return Vector2(float(vi.x) + 0.5, float(vi.y) + 0.5)
	if raw is Vector2:
		return raw as Vector2
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2(float((raw as Array)[0]) + 0.5, float((raw as Array)[1]) + 0.5)
	return Vector2(-1.0, -1.0)


static func _normalize_tile_waypoints(raw_pts: Array) -> Array:
	var out: Array = []
	for raw in raw_pts:
		var tv: Vector2 = _coerce_tile_vec2(raw)
		if tv.x >= 0.0 and tv.y >= 0.0:
			out.append(tv)
	return out


## True when an active travel destination or waypoint preview differs from the player's current position.
func has_active_travel_route() -> bool:
	if _travel_fastest_waypoints.size() >= 2 or _travel_safest_waypoints.size() >= 2:
		return true
	if _destination_id == "" or _destination_id == _player_place or _player_tile.x < 0 or _player_tile.y < 0:
		return false
	if not _place_by_id.has(_destination_id):
		return false
	var dst_rec: Dictionary = _place_by_id[_destination_id]
	if not (dst_rec.get("tile") is Vector2i):
		return false
	var src_tile := Vector2(_player_tile) + Vector2(0.5, 0.5)
	var dst_tile := Vector2(dst_rec.tile as Vector2i) + Vector2(0.5, 0.5)
	return src_tile.distance_to(dst_tile) >= 0.5


func _draw_waypoint_polyline(
	waypoints: Array, stroke_col: Color, under_col: Color, width_px: float, dash_pattern: Array, draw_chevron: bool
) -> void:
	if waypoints.size() < 2:
		return
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	var raw_pts := PackedVector2Array()
	var total_len: float = 0.0
	for i in waypoints.size():
		var pt: Vector2 = org + (waypoints[i] as Vector2) * sc
		if raw_pts.is_empty() or raw_pts[raw_pts.size() - 1].distance_to(pt) >= 1.0 or i == waypoints.size() - 1:
			if not raw_pts.is_empty():
				total_len += raw_pts[raw_pts.size() - 1].distance_to(pt)
			raw_pts.append(pt)
	if raw_pts.size() < 2 or total_len < 6.0:
		return
	var pts: PackedVector2Array = raw_pts
	var tip_pt: Vector2 = raw_pts[raw_pts.size() - 1]
	var tip_dir: Vector2 = (raw_pts[raw_pts.size() - 1] - raw_pts[raw_pts.size() - 2]).normalized()
	if draw_chevron:
		var trim_px: float = minf(14.0, total_len * 0.30)
		var acc: float = 0.0
		var cut_idx: int = raw_pts.size() - 1
		for i in range(raw_pts.size() - 1, 0, -1):
			var seg_len: float = raw_pts[i].distance_to(raw_pts[i - 1])
			if acc + seg_len >= trim_px:
				var frac: float = (trim_px - acc) / maxf(seg_len, 1e-4)
				tip_pt = raw_pts[i].lerp(raw_pts[i - 1], frac)
				var tan_v: Vector2 = raw_pts[i] - raw_pts[i - 1]
				if tan_v.length_squared() > 1e-6:
					tip_dir = tan_v.normalized()
				cut_idx = i - 1
				break
			acc += seg_len
		pts = PackedVector2Array()
		for i in range(cut_idx + 1):
			pts.append(raw_pts[i])
		if pts.is_empty() or pts[pts.size() - 1].distance_to(tip_pt) > 0.5:
			pts.append(tip_pt)
	if pts.size() < 2:
		return
	if under_col.a > 0.01:
		draw_polyline(pts, under_col, width_px + 2.0, true)
	var dashes := PackedVector2Array()
	_pattern_segments(pts, dash_pattern, dashes)
	if dashes.size() >= 2:
		draw_multiline(dashes, stroke_col, width_px, true)
	if draw_chevron:
		var side_v := Vector2(-tip_dir.y, tip_dir.x)
		var chev := PackedVector2Array(
			[
				tip_pt - tip_dir * 9.0 + side_v * 5.5,
				tip_pt,
				tip_pt - tip_dir * 9.0 - side_v * 5.5,
			]
		)
		draw_polyline(chev, Color(0.14, 0.08, 0.04, 0.72), 4.6, true)
		draw_polyline(chev, stroke_col, 2.4, true)


## Draws real multi-waypoint `Fastest` vs `Safest Roads` paths with hazard waypoint highlights when provided,
## or falls back to a cartographic quadratic-Bezier dashed gold voyage arc from the player's current tile.
func _draw_travel_route() -> void:
	if not has_active_travel_route():
		return
	var has_fast: bool = _travel_fastest_waypoints.size() >= 2
	var has_safe: bool = _travel_safest_waypoints.size() >= 2
	if has_fast or has_safe:
		var cb_on: bool = is_colourblind()
		var fast_col: Color = Color("#E69F00", 0.94) if cb_on else Color(0.98, 0.84, 0.42, 0.94)
		var safe_col: Color = Color("#009E73", 0.94) if cb_on else Color(0.42, 0.88, 0.68, 0.94)
		var primary: Array = (
			_travel_safest_waypoints
			if (_travel_safe_roads_active and has_safe)
			else (_travel_fastest_waypoints if has_fast else _travel_safest_waypoints)
		)
		var secondary: Array = (
			_travel_fastest_waypoints
			if (_travel_safe_roads_active and has_safe and has_fast)
			else (_travel_safest_waypoints if (not _travel_safe_roads_active and has_fast and has_safe) else [])
		)
		var pri_col: Color = safe_col if (_travel_safe_roads_active and has_safe) else fast_col
		var sec_col: Color = fast_col if (_travel_safe_roads_active and has_safe) else safe_col
		if secondary.size() >= 2:
			_draw_waypoint_polyline(
				secondary,
				Color(sec_col.r, sec_col.g, sec_col.b, 0.45),
				Color(0.10, 0.06, 0.03, 0.28),
				1.8,
				[6.0, 6.0],
				false
			)
		_draw_waypoint_polyline(
			primary,
			pri_col,
			Color(0.14, 0.08, 0.04, 0.58),
			2.6,
			[10.0, 5.0],
			true
		)
		if not _travel_hazard_waypoints.is_empty():
			var sc: float = tile_scale()
			var org: Vector2 = _origin()
			var hz_col: Color = Color("#D55E00", 0.92) if cb_on else Color(0.86, 0.22, 0.16, 0.92)
			var hz_fill: Color = Color(hz_col.r, hz_col.g, hz_col.b, 0.32)
			for raw_h in _travel_hazard_waypoints:
				if not (raw_h is Dictionary):
					continue
				var hd: Dictionary = raw_h as Dictionary
				var pt: Vector2 = org + (hd.get("tile", Vector2.ZERO) as Vector2) * sc
				var rad: float = 5.5 if int(hd.get("danger", 3)) >= 4 else 4.2
				draw_circle(pt, rad + 1.4, Color(0.12, 0.05, 0.03, 0.65))
				draw_circle(pt, rad, hz_fill)
				draw_arc(pt, rad, 0.0, TAU, 16, hz_col, 1.8, true)
		return
	var dst_rec: Dictionary = _place_by_id[_destination_id]
	var src_tile := Vector2(_player_tile) + Vector2(0.5, 0.5)
	var dst_tile := Vector2(dst_rec.tile as Vector2i) + Vector2(0.5, 0.5)
	var delta: Vector2 = dst_tile - src_tile
	var dist: float = delta.length()
	if dist < 0.5:
		return
	var dir: Vector2 = delta / dist
	var perp := Vector2(-dir.y, dir.x)
	if perp.y > 0.0 or (absf(perp.y) < 0.001 and perp.x < 0.0):
		perp = -perp
	var arch: float = minf(12.0, dist * 0.14)
	var ctrl_tile: Vector2 = (src_tile + dst_tile) * 0.5 + perp * arch
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	var src_px: Vector2 = org + src_tile * sc
	var ctrl_px: Vector2 = org + ctrl_tile * sc
	var dst_px: Vector2 = org + dst_tile * sc
	var steps: int = clampi(int(ceil(dist * 0.4)), 12, 48)
	var raw_pts := PackedVector2Array()
	raw_pts.resize(steps + 1)
	var total_len: float = 0.0
	for i in range(steps + 1):
		var u: float = float(i) / float(steps)
		var inv: float = 1.0 - u
		var pt: Vector2 = src_px * (inv * inv) + ctrl_px * (2.0 * inv * u) + dst_px * (u * u)
		raw_pts[i] = pt
		if i > 0:
			total_len += raw_pts[i - 1].distance_to(pt)
	if total_len < 6.0:
		return
	var trim_px: float = minf(14.0, total_len * 0.35)
	var pts := PackedVector2Array()
	var tip_pt: Vector2 = raw_pts[steps]
	var tip_dir: Vector2 = (raw_pts[steps] - raw_pts[steps - 1]).normalized()
	var acc: float = 0.0
	var cut_idx: int = steps
	for i in range(steps, 0, -1):
		var seg_len: float = raw_pts[i].distance_to(raw_pts[i - 1])
		if acc + seg_len >= trim_px:
			var frac: float = (trim_px - acc) / maxf(seg_len, 1e-4)
			tip_pt = raw_pts[i].lerp(raw_pts[i - 1], frac)
			var tan_v: Vector2 = raw_pts[i] - raw_pts[i - 1]
			if tan_v.length_squared() > 1e-6:
				tip_dir = tan_v.normalized()
			cut_idx = i - 1
			break
		acc += seg_len
	for i in range(cut_idx + 1):
		pts.append(raw_pts[i])
	if pts.is_empty() or pts[pts.size() - 1].distance_to(tip_pt) > 0.5:
		pts.append(tip_pt)
	if pts.size() < 2:
		return
	draw_polyline(pts, Color(0.14, 0.08, 0.04, 0.55), 4.4, true)
	var dashes := PackedVector2Array()
	_pattern_segments(pts, [10.0, 6.0], dashes)
	if dashes.size() >= 2:
		draw_multiline(dashes, Color(0.98, 0.84, 0.42, 0.92), 2.4, true)
	var side_v := Vector2(-tip_dir.y, tip_dir.x)
	var chev := PackedVector2Array(
		[
			tip_pt - tip_dir * 9.0 + side_v * 5.5,
			tip_pt,
			tip_pt - tip_dir * 9.0 - side_v * 5.5,
		]
	)
	draw_polyline(chev, Color(0.14, 0.08, 0.04, 0.72), 4.6, true)
	draw_polyline(chev, Color(0.98, 0.84, 0.42, 0.96), 2.4, true)


## True when [param p] receives a permanent near-zoom nameplate without hovering:
## all non-village/non-mine places by default, plus villages and mines when the Names toggle is active,
## or when [param p] is the player's current place, active destination, or hosts a Great Project.
func _place_has_default_label(p: Dictionary) -> bool:
	if _all_names:
		return true
	var kind: String = str(p.get("kind", ""))
	if kind != "village" and kind != "mine":
		return true
	var pid: String = str(p.get("id", ""))
	return pid != "" and (pid == _player_place or pid == _destination_id or _gp_by_place.has(pid))


## True for built settlements (framed rosewood nameplates); false for natural landmarks (borderless cartographic typography).
static func _is_built_settlement_kind(kind: String) -> bool:
	return kind in ["great_seat", "minor_seat", "sect_hall", "city", "town", "market", "village", "mine"]


## True for major built settlements whose footprints and nameplates take priority over tiny villages and landmarks.
static func _is_major_settlement_kind(kind: String) -> bool:
	return kind in ["great_seat", "minor_seat", "sect_hall", "city", "town", "market"]


## Draws one place nameplate box and label text at [param chosen] with opacity [param alpha] and optional hover highlight.
func _draw_place_nameplate(pl: Dictionary, chosen: Rect2, font: Font, alpha: float, hovered: bool) -> void:
	var kind: String = str(pl.kind)
	var pid: String = str(pl.get("id", ""))
	var fs: int = int(pl.font_size)
	var is_built: bool = _is_built_settlement_kind(kind)
	var is_active_target: bool = pid != "" and (pid == _player_place or pid == _destination_id)
	var text_pos: Vector2 = chosen.position + Vector2(float(pl.pad_x) * 0.5, font.get_ascent(fs) + 1.5)
	if not is_built and not hovered and not is_active_target:
		draw_string(
			font,
			text_pos + Vector2(0.0, 1.5),
			str(pl.name),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			Color(0.03, 0.018, 0.008, 0.88 * alpha)
		)
		draw_string_outline(
			font,
			text_pos,
			str(pl.name),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			5,
			Color(0.06, 0.035, 0.018, 0.96 * alpha)
		)
		draw_string(
			font,
			text_pos,
			str(pl.name),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			Color(1.0, 0.97, 0.88, alpha)
		)
		return
	var is_major: bool = kind in ["minor_seat", "city", "sect_hall", "town", "market"]
	var highlight_pill: bool = hovered or (not is_built and is_active_target)
	draw_rect(
		chosen,
		(
			Color(0.18, 0.12, 0.07, 0.92 * alpha)
			if highlight_pill
			else (
				Color(0.13, 0.08, 0.05, 0.88 * alpha)
				if kind == "great_seat"
				else (Color(0.12, 0.07, 0.04, 0.86 * alpha) if is_major else Color(0.10, 0.06, 0.04, 0.82 * alpha))
			)
		)
	)
	if highlight_pill:
		draw_rect(chosen, Color(0.98, 0.87, 0.50, 0.96 * alpha), false, 2.0)
	elif kind == "great_seat":
		draw_rect(chosen, Color(0.79, 0.64, 0.35, 0.92 * alpha), false, 2.0)
	elif is_major:
		draw_rect(chosen, Color(0.55, 0.43, 0.24, 0.78 * alpha), false, 1.6)
	else:
		draw_rect(chosen, Color(0.48, 0.37, 0.23, 0.72 * alpha), false, 1.0)
	draw_string(
		font,
		text_pos,
		str(pl.name),
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		fs,
		(
			Color(1.0, 0.97, 0.86, alpha)
			if highlight_pill
			else (
				Color(0.98, 0.91, 0.72, alpha)
				if kind == "great_seat"
				else (Color(0.96, 0.91, 0.82, alpha) if is_major else Color(0.92, 0.87, 0.76, alpha))
			)
		)
	)


## Minimum clearance (0..14 px) from a non-intersecting label [param box] to [param vp_bounds] and [param hud_exclusions].
static func _box_edge_clearance(box: Rect2, vp_bounds: Rect2, has_vp: bool, hud_exclusions: Array[Rect2]) -> float:
	var clr: float = 14.0
	if has_vp:
		clr = minf(
			clr,
			minf(
				minf(box.position.x - vp_bounds.position.x, vp_bounds.end.x - box.end.x),
				minf(box.position.y - vp_bounds.position.y, vp_bounds.end.y - box.end.y)
			)
		)
	for ex in hud_exclusions:
		var dx: float = maxf(0.0, maxf(ex.position.x - box.end.x, box.position.x - ex.end.x))
		var dy: float = maxf(0.0, maxf(ex.position.y - box.end.y, box.position.y - ex.end.y))
		var gap: float = maxf(dx, dy)
		if gap < clr:
			clr = gap
	return clampf(clr, 0.0, 14.0)


## Computes local-space HUD exclusion rectangles (Z1 top bar, Z2 right rail/outliner, Z3 portrait, Z4 bottom toolbar,
## Z5 End Turn card, plus any injected blocked HUD panels) that place nameplates must never intersect.
func _label_exclusion_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if size.x <= 0.0 or size.y <= 0.0:
		return out
	var top_h: float = maxf(HUD_TOP_BAR_EXCLUSION_Y, _safe_margins.y)
	out.append(Rect2(0.0, 0.0, size.x, top_h))
	if not _blocked.is_empty():
		for z in _blocked:
			var zr: Rect2 = z
			out.append(Rect2(zr.position - global_position, zr.size).grow(4.0))
		return out
	var z4_h: float = maxf(62.0, _safe_margins.w)
	var rail_w: float = _safe_margins.z if _safe_margins.z > 0.0 else (80.0 if size.x < 1500.0 else 244.0)
	out.append(Rect2(0.0, size.y - 134.0, 124.0, 134.0))
	out.append(Rect2(size.x - 344.0, size.y - 134.0, 344.0, 134.0))
	if size.x > 468.0:
		out.append(Rect2(124.0, size.y - z4_h, size.x - 468.0, z4_h))
	if size.y > top_h + 134.0:
		out.append(Rect2(size.x - rail_w, top_h, rail_w, size.y - top_h - 134.0))
	return out


static func _intersects_any(rects: Array[Rect2], r: Rect2) -> bool:
	for ex in rects:
		if ex.intersects(r):
			return true
	return false


## Plans non-overlapping world-space (map-local px) nameplate offsets for [param label_queue] against [param taken]
## (mutating [param taken] and [param major_taken] as each label is claimed). Uses compact cardinal slots with sticky
## per-place slot memory so labels never pinball off HUD/viewport edges or oscillate across zoom steps. Major built
## settlements (plus the player's current place and active destination) fall back to [param major_taken] when a tiny
## unlabeled village or natural-landmark footprint blocks every clear slot in [param taken].
func _plan_place_labels(
	label_queue: Array, taken: Dictionary, dot: float, font: Font, major_taken: Dictionary = {}
) -> Array:
	var out: Array = []
	var has_major_taken: bool = not major_taken.is_empty()
	for item in label_queue:
		var p: Dictionary = item.p
		var pid: String = str(p.get("id", ""))
		var at_w: Vector2 = item.at_w
		var kind: String = str(item.kind)
		var draw_side: float = float(item.draw_side)
		var name: String = str(p.get("name", ""))
		var fs: int = (
			14
			if kind == "great_seat"
			else (13 if kind in ["minor_seat", "city", "sect_hall", "town", "market"] else 12)
		)
		var pad_x: float = 10.0 if kind == "great_seat" else 8.0
		var bsz: Vector2 = _place_label_box_size(p, font)
		var hs: float = draw_side * 0.48 if draw_side > 0.0 else (dot + 6.0)
		var sh: float = draw_side * 0.90 if draw_side > 0.0 else (dot + 6.0)
		var ty: float = -sh - bsz.y - 4.0
		var offs: Array[Vector2] = [
			Vector2(-bsz.x * 0.5, 5.0),
			Vector2(-bsz.x * 0.5, ty),
			Vector2(hs + 5.0, -bsz.y * 0.5),
			Vector2(-hs - bsz.x - 5.0, -bsz.y * 0.5),
		]
		if kind == "great_seat" or kind == "minor_seat" or pid == _player_place or pid == _destination_id:
			offs.append(Vector2(-bsz.x * 0.18, 6.0))
			offs.append(Vector2(-bsz.x * 0.82, 6.0))
			offs.append(Vector2(-bsz.x * 0.5, 16.0))
			offs.append(Vector2(-hs - bsz.x - 5.0, -bsz.y))
			offs.append(Vector2(hs + 5.0, -bsz.y))
			offs.append(Vector2(-bsz.x * 0.18, ty))
			offs.append(Vector2(-bsz.x * 0.82, ty))
			offs.append(Vector2(hs + 5.0, -sh * 0.5 - bsz.y * 0.5))
			offs.append(Vector2(-hs - bsz.x - 5.0, -sh * 0.5 - bsz.y * 0.5))
		var prev_idx: int = int(_place_label_slot_mem.get(pid, -1))
		var try_order: Array[int] = []
		if prev_idx >= 0 and prev_idx < offs.size():
			try_order.append(prev_idx)
		for si in offs.size():
			if si != prev_idx:
				try_order.append(si)
		var chosen_idx: int = -1
		var chosen_off := Vector2.ZERO
		var chosen_world := Rect2()
		for si in try_order:
			var off: Vector2 = offs[si]
			var cand := Rect2(at_w + off, bsz)
			if not _box_taken(taken, cand):
				chosen_idx = si
				chosen_off = off
				chosen_world = cand
				break
		if chosen_idx < 0 and has_major_taken:
			var is_major_label: bool = (
				_is_major_settlement_kind(kind)
				or (pid != "" and (pid == _player_place or pid == _destination_id))
			)
			if is_major_label:
				for si in try_order:
					var off: Vector2 = offs[si]
					var cand := Rect2(at_w + off, bsz)
					if not _box_taken(major_taken, cand):
						chosen_idx = si
						chosen_off = off
						chosen_world = cand
						break
		if chosen_idx < 0:
			continue
		_place_label_slot_mem[pid] = chosen_idx
		var stamped: Rect2 = chosen_world.grow(5.0)
		_take_box(taken, stamped)
		if has_major_taken:
			_take_box(major_taken, stamped)
		out.append(
			{
				"id": pid,
				"name": name,
				"kind": kind,
				"font_size": fs,
				"pad_x": pad_x,
				"bsz": bsz,
				"off": chosen_off,
				"slot_idx": chosen_idx,
				"p": p,
			}
		)
	return out


## Builds and caches the world-locked (map-local px) place nameplate layout and spatial collision hash for the current
## quantized zoom band. Independent of viewport origin, viewport size, HUD exclusions, and hover so panning and hovering
## perform zero rebuilds and never displace neighboring labels.
func _ensure_place_label_world_layout(font: Font = null) -> Array:
	var use_font: Font = font if font != null else get_theme_default_font()
	var sc: float = tile_scale()
	var w: float = near_weight()
	_ensure_bubble_world_layout(sc, w)
	var band: int = _label_zoom_band(sc)
	var sc_band: float = _label_zoom_band_scale(band)
	var lod_mask: int = _place_lod_mask(sc)
	var fid: int = use_font.get_instance_id() if use_font != null else 0
	var ew_active: int = 1 if (emblem_fade_weight() > 0.01 and not _gp_emblem_nodes.is_empty()) else 0
	var cache_key: String = (
		"%d|%d|%d|%d|%s|%s|%s|%s|%d|%d|%d|%d"
		% [
			fid,
			band,
			lod_mask,
			_places_ver,
			str(_all_names),
			_player_place,
			_destination_id,
			_active_bubbles_world_sig,
			_locale_ver,
			_gp_ver,
			ew_active,
			int(round(_fit_px() * 100.0)),
		]
	)
	if cache_key == _place_label_world_cache_key:
		return _place_label_world_cache
	_place_label_layout_rebuilds += 1
	var w_band: float = _near_weight_at(sc_band)
	var w_hi: float = _near_weight_at(minf(sc_band * LABEL_ZOOM_STEP, _max_px()))
	var w_eff: float = maxf(w_band, 0.5) if w >= 0.5 else w_band
	var dot: float = _place_radius * lerpf(1.0, 1.5, w_eff)
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	var taken: Dictionary = {}
	var major_taken: Dictionary = {}
	var label_queue: Array = []
	for p in _places_sorted:
		if _place_hidden_at(p, sc):
			continue
		var at_w: Vector2 = _marker_at_world(p, sc_band, w_eff)
		var kind: String = str(p.get("kind", ""))
		var pid: String = str(p.get("id", ""))
		var full_side: float = _place_symbol_side(p)
		var draw_side: float = 0.0
		var has_active_gp: bool = false
		if w >= 0.5 and _gp_by_place.has(pid):
			var gp_vis: Dictionary = near_gp_visual_for(pid, sc_band)
			if bool(gp_vis.get("active", false)):
				draw_side = float(gp_vis.get("side", GP_NEAR_COMPLETED_MIN_PX))
				has_active_gp = true
		if draw_side <= 0.0:
			if kind == "great_seat" and full_side > 0.0:
				draw_side = lerpf(far_seat_px, full_side, w_hi)
			elif full_side > 0.0 and w_hi > 0.0:
				draw_side = full_side
		var fp: Rect2 = _place_footprint_rect(p, at_w, w_hi if w >= 0.35 else w_band, dot, far_seat_px)
		_take_box(taken, fp)
		if (
			_is_major_settlement_kind(kind)
			or (pid != "" and (pid == _player_place or pid == _destination_id))
			or has_active_gp
		):
			_take_box(major_taken, fp)
		if w >= 0.5 and _place_has_default_label(p):
			label_queue.append({"p": p, "at_w": at_w, "kind": kind, "draw_side": draw_side})
	var area_from_px: float = float(_zcfg.get("area_bubbles_from_px", 11.5))
	for b in _layer.get_children():
		var mb: MapBubble = b as MapBubble
		if mb == null:
			continue
		if mb.kind != "player" and mb.kind != "abode" and (w < 0.5 or sc < area_from_px):
			continue
		var mpos_w: Vector2 = (Vector2(mb.tile) + Vector2(0.5, 0.5)) * sc_band + mb.cluster_offset - mb.size * 0.5
		var mbox := Rect2(mpos_w, mb.size).grow(4.0)
		_take_box(taken, mbox)
		_take_box(major_taken, mbox)
	if ew_active == 1:
		for pid in _gp_emblem_nodes:
			var ctl: Control = _gp_emblem_nodes[pid] as Control
			if ctl == null:
				continue
			var gp: Dictionary = _gp_by_place.get(pid, {})
			var pr: Dictionary = _place_by_place_or_empty(pid)
			var t: Vector2i = _gp_manifest_tile(gp, pr.tile if pr.get("tile") is Vector2i else Vector2i(-1, -1))
			if t.x < 0:
				continue
			var at_gp: Vector2 = (Vector2(t) + Vector2(0.5, 0.5)) * sc_band
			var is_seat: bool = str(pr.get("kind", "")) == "great_seat"
			var gp_pos: Vector2 = (
				Vector2(at_gp.x + far_seat_px * 0.42 + 2.0, at_gp.y - ctl.size.y * 0.78)
				if is_seat
				else Vector2(at_gp.x - ctl.size.x * 0.5, at_gp.y - ctl.size.y * 0.82)
			)
			var gbox := Rect2(gp_pos, ctl.size).grow(2.0)
			_take_box(taken, gbox)
			_take_box(major_taken, gbox)
	var planned: Array = (
		_plan_place_labels(label_queue, taken, dot, use_font, major_taken) if not label_queue.is_empty() else []
	)
	_place_label_world_cache_key = cache_key
	_place_label_world_cache = planned
	_place_label_world_taken = taken
	return _place_label_world_cache


func _place_by_place_or_empty(pid: String) -> Dictionary:
	return _place_by_id.get(pid, {}) as Dictionary


## Builds the isolated canonical below-marker hover overlay descriptor for [param hp] without touching world `taken`.
func _hover_overlay_label(hp: Dictionary, font: Font, snap: bool) -> Dictionary:
	var pid: String = str(hp.get("id", ""))
	var kind: String = str(hp.get("kind", ""))
	var pname: String = str(hp.get("name", ""))
	var fs: int = (
		14
		if kind == "great_seat"
		else (13 if kind in ["minor_seat", "city", "sect_hall", "town", "market"] else 12)
	)
	var pad_x: float = 10.0 if kind == "great_seat" else 8.0
	var bsz: Vector2 = _place_label_box_size(hp, font)
	var pos: Vector2 = _marker_at(hp) + Vector2(-bsz.x * 0.5, 5.0)
	if snap:
		pos = Vector2(round(pos.x), round(pos.y))
	return {
		"id": pid,
		"name": pname,
		"kind": kind,
		"font_size": fs,
		"pad_x": pad_x,
		"slot_idx": 0,
		"hover": true,
		"box": Rect2(pos, bsz),
	}


## Returns the planned screen-local place nameplate boxes at the current zoom (for tests), translating the world-locked
## layout and cleanly suppressing any nameplate that intersects a HUD exclusion zone or overflows the viewport margin.
func place_label_layout(font: Font = null) -> Array:
	var use_font: Font = font if font != null else get_theme_default_font()
	var w: float = near_weight()
	if w < 0.5:
		return []
	var sc: float = tile_scale()
	var world_labels: Array = _ensure_place_label_world_layout(use_font)
	var has_vp: bool = size.x > LABEL_EDGE_MARGIN * 2.0 and size.y > LABEL_EDGE_MARGIN * 2.0
	var vp_bounds := Rect2(
		Vector2(LABEL_EDGE_MARGIN, LABEL_EDGE_MARGIN),
		Vector2(maxf(0.0, size.x - LABEL_EDGE_MARGIN * 2.0), maxf(0.0, size.y - LABEL_EDGE_MARGIN * 2.0))
	)
	var hud_exclusions: Array[Rect2] = _label_exclusion_rects()
	var snap: bool = not is_moving()
	var out: Array = []
	var hover_seen: bool = false
	for pl in world_labels:
		var at: Vector2 = _marker_at(pl.p)
		var pos: Vector2 = at + (pl.off as Vector2)
		if snap:
			pos = Vector2(round(pos.x), round(pos.y))
		var box := Rect2(pos, pl.bsz)
		if (has_vp and not vp_bounds.encloses(box)) or _intersects_any(hud_exclusions, box):
			continue
		if str(pl.id) == _hover_id:
			hover_seen = true
		out.append(
			{
				"id": pl.id,
				"name": pl.name,
				"kind": pl.kind,
				"font_size": pl.font_size,
				"pad_x": pl.pad_x,
				"slot_idx": pl.slot_idx,
				"box": box,
			}
		)
	if _hover_id != "" and not hover_seen:
		var hp: Dictionary = _place_by_id.get(_hover_id, {})
		if not hp.is_empty() and not _place_hidden_at(hp, sc):
			var hov_info: Dictionary = _hover_overlay_label(hp, use_font, snap)
			var hbox: Rect2 = hov_info.box
			if (not has_vp or vp_bounds.encloses(hbox)) and not _intersects_any(hud_exclusions, hbox):
				out.append(hov_info)
	return out


## Border lines, one width and one ink, told apart by pattern (user 2026-11-23: "double border for country borders,
## dash for regions, dash + dot for provinces, one thickness"): a double line where the holder changes (part of the
## political overlay, so it fades with [param pol]), a dashed line between a great sect's own regions and a dash-dot
## line between provinces of one region (both with the Borders toggle; provinces fade in as the map closes in).
func _draw_borders(pol: float) -> void:
	var sc: float = tile_scale()
	var width: float = maxf(2.0, float(_zcfg.get("border_px", 1.4)) + 0.6)
	var ink := Color(0.15, 0.1, 0.07, float(_zcfg.get("border_alpha", 0.8)))
	# the province and region lines are _border_mesh's (_sync_border_mesh); here only the double holder lines
	var g: Dictionary = _border_geometry(sc)
	var xf := Transform2D(0.0, Vector2(sc, sc), 0.0, _origin())  # tiles -> screen, applied natively to whole sets
	if pol > 0.0:
		var vt := Rect2(-_origin() / sc, size / sc).grow(2.0)  # the view in tiles: bold lines outside it are skipped
		var boxes: Array = _line_boxes.get("bold", [])
		for i in (g.bold as Array).size():
			if i < boxes.size() and not vt.intersects(boxes[i]):
				continue
			for pl in g.bold[i]:
				draw_polyline(xf * (pl as PackedVector2Array), Color(ink, ink.a * pol), width, true)


## The holder lines' double polylines for [param sc] px per tile, in tile units: built once per zoom band (BORDER_LOD)
## at the band's scale (the gap is in px), so a pan or a zoom inside the band only transforms them (the map's
## framerate, 2026-11-24).
func _border_geometry(sc: float) -> Dictionary:
	var band: int = int(round(log(maxf(sc, 0.01)) / log(BORDER_LOD)))
	if int(_border_cache.get("band", -9999)) == band:
		return _border_cache
	var sb: float = pow(BORDER_LOD, band)
	var to := Transform2D(0.0, Vector2(sb, sb), 0.0, Vector2.ZERO)
	var back := to.affine_inverse()
	var gap: float = float(_zcfg.get("border_double_gap", 3.0)) * 0.5
	var bold: Array = []
	for ln in _lines_bold:
		var s: PackedVector2Array = to * (ln as PackedVector2Array)
		bold.append([] if s.size() < 2 else [back * _offset_line(s, gap), back * _offset_line(s, -gap)])
	_border_cache = {"band": band, "bold": bold}
	return _border_cache


## Each line's bounding box (tiles), for culling the lines outside the view before their points are moved.
static func _boxes_of(lines: Array) -> Array:
	var out: Array = []
	for ln in lines:
		var pts: PackedVector2Array = ln
		var r := Rect2(pts[0], Vector2.ZERO) if pts.size() > 0 else Rect2()
		for q in pts:
			r = r.expand(q)
		out.append(r)
	return out


## The dash pattern [param pattern] (on, off, on, off ... lengths in screen px) along the screen polyline [param pts],
## appended to [param out] as segment pairs for draw_multiline.
static func _pattern_segments(pts: PackedVector2Array, pattern: Array, out: PackedVector2Array) -> void:
	if pts.size() < 2 or pattern.is_empty():
		return
	var k: int = 0
	var left: float = float(pattern[0])
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		var t: float = 0.0
		while seg - t > 1e-4:
			var step: float = minf(left, seg - t)
			if k % 2 == 0:
				out.append(a.lerp(b, t / seg))
				out.append(a.lerp(b, (t + step) / seg))
			t += step
			left -= step
			if left <= 1e-4:
				k = (k + 1) % pattern.size()
				left = float(pattern[k])


## [param pts] moved [param d] px to its left (a negative d to its right), each point along the average of its two
## segments' normals, for the double country border.
static func _offset_line(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		var t := Vector2.ZERO
		if i > 0:
			t += (pts[i] - pts[i - 1]).normalized()
		if i < pts.size() - 1:
			t += (pts[i + 1] - pts[i]).normalized()
		var n := Vector2(-t.y, t.x).normalized() if t.length() > 1e-5 else Vector2.ZERO
		out[i] = pts[i] + n * d
	return out


## True when sub-region labels are visible at the current zoom (hidden at far continent zoom, shown from px >= 5.0).
func sub_region_names_visible() -> bool:
	return near_weight() < 1.0 and tile_scale() >= float(_zcfg.get("region_names_from_px", 5.0))


const REALM_NAME_MIN_PX := 11.0


## Inserts single-space tracking between uppercase characters of [param text] for classic cartographic headers.
static func _space_letters(text: String) -> String:
	return " ".join(Array(text.split("")))


## Splits a multi-word uppercase realm name cleanly across two centered lines (keeping 3-word Hán-Việt sect names
## grouped as [2-word proper name] / [title], and balancing 4+ words by character length).
static func _split_realm_lines(upper_name: String) -> PackedStringArray:
	var words: Array = []
	for w in upper_name.split(" ", false):
		if w != "":
			words.append(w)
	if words.size() < 2:
		return PackedStringArray([upper_name])
	if words.size() == 2:
		return PackedStringArray([words[0], words[1]])
	if words.size() == 3:
		return PackedStringArray(["%s %s" % [words[0], words[1]], words[2]])
	var best_idx: int = 1
	var best_max: int = 999999
	var best_diff: int = 999999
	for i in range(1, words.size()):
		var l1: String = " ".join(words.slice(0, i))
		var l2: String = " ".join(words.slice(i))
		var m: int = maxi(l1.length(), l2.length())
		var d: int = absi(l1.length() - l2.length())
		if m < best_max or (m == best_max and d < best_diff):
			best_max = m
			best_diff = d
			best_idx = i
	return PackedStringArray([" ".join(words.slice(0, best_idx)), " ".join(words.slice(best_idx))])


## Measures the widest line of [param lines] in [param font] at [param fs] px.
static func _lines_max_width(font: Font, lines: PackedStringArray, fs: int) -> float:
	var mw: float = 0.0
	for ln in lines:
		var w: float = (
			font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if font != null
			else float(ln.length()) * float(fs) * 0.58
		)
		if w > mw:
			mw = w
	return mw


func _measure_string_width(font: Font, text: String, fs: int) -> float:
	var fid: int = font.get_instance_id() if font != null else 0
	var key: String = "%d|%d|%d|%s" % [fid, _locale_ver, fs, text]
	if _font_width_cache.has(key):
		return float(_font_width_cache[key])
	_font_measure_calls += 1
	var w: float = (
		font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if font != null
		else float(text.length()) * float(fs) * 0.58
	)
	_font_width_cache[key] = w
	return w


func _cached_lines_max_width(font: Font, lines: PackedStringArray, fs: int) -> float:
	var mw: float = 0.0
	for ln in lines:
		var w: float = _measure_string_width(font, ln, fs)
		if w > mw:
			mw = w
	return mw


static func _rect_list_intersects(rects: Array, box: Rect2) -> bool:
	for r in rects:
		if (r as Rect2).intersects(box):
			return true
	return false


func _fit_realm_font_size(font: Font, lines: PackedStringArray, room_w: float, room_h: float, max_fs: float) -> float:
	var w20: float = maxf(1.0, _cached_lines_max_width(font, lines, 20))
	var fw: float = 20.0 * (room_w * 0.96) / w20
	var hf: float = 1.20 if lines.size() == 1 else 2.28
	var fh: float = (room_h * 0.92) / hf
	return minf(minf(fw, fh), max_fs)


func _point_in_realm(pt_px: Vector2, orig: Vector2, sc: float, realm_key: String) -> bool:
	if realm_key == "" or _region_holder.is_empty():
		return true
	var t: Vector2 = (pt_px - orig) / sc
	var gid: int = tile_region_at(int(floor(t.x)), int(floor(t.y)))
	return gid > 0 and str(_region_holder.get(gid, "")) == realm_key


## Diagnostic counters for layout/measurement cache invariance tests.
func name_layout_rebuild_count() -> int:
	return _name_layout_rebuilds


## Number of times the world-space place-label layout has been rebuilt (pan/hover invariance telemetry).
func place_label_layout_rebuild_count() -> int:
	return _place_label_layout_rebuilds


## Number of times the province-name label layout has been rebuilt (perf test telemetry).
func province_name_layout_rebuild_count() -> int:
	return _prov_name_layout_rebuilds


## Number of font string-measurement calls performed during label placement (perf test telemetry).
func font_measure_call_count() -> int:
	return _font_measure_calls


static func _overlap_area(rects: Array, box: Rect2) -> float:
	var ov: float = 0.0
	for mr in rects:
		if (mr as Rect2).intersects(box):
			var inter: Rect2 = (mr as Rect2).intersection(box)
			ov += inter.size.x * inter.size.y + 1.0
	return ov


static func _clamp_span_bounds(
	s_min: float, s_max: float, pad: float, c_tile: float, orig: float, sc: float, safe_lo: float, safe_hi: float
) -> Vector2:
	var lo: float = maxf(safe_lo, orig + (s_min + pad) * sc)
	var hi: float = minf(safe_hi, orig + (s_max - pad) * sc)
	if hi < lo + 12.0:
		var mid: float = clampf(orig + c_tile * sc, safe_lo + 8.0, safe_hi - 8.0)
		return Vector2(mid - 6.0, mid + 6.0)
	return Vector2(lo, hi)


## Computes the world-space (map-local px) footprint rect of a Great Sect citadel icon at scale [param sc] and near
## blend weight [param w_now]. Used by [_ensure_realm_world_layout] (pan-invariant) and [method great_seat_screen_rects].
func _great_seat_world_rect(p: Dictionary, sc: float, w_now: float) -> Rect2:
	var pt_v: Variant = p.get("tile")
	if not (pt_v is Vector2i):
		return Rect2()
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	var full_side: float = _place_symbol_side(p)
	var draw_side: float = lerpf(far_seat_px, full_side, w_now) if full_side > 0.0 else far_seat_px
	var seat_w: Vector2 = (Vector2(pt_v as Vector2i) + Vector2(0.5, 0.5)) * sc
	return Rect2(
		seat_w - Vector2(draw_side * 0.50, draw_side * 0.90),
		Vector2(draw_side, draw_side * 1.08)
	)


## Returns screen-local footprint rectangles for all Great Sect citadels at the current zoom and camera origin.
func great_seat_screen_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _grid_size == Vector2i.ZERO:
		return out
	var sc: float = tile_scale()
	var w_now: float = near_weight()
	var orig: Vector2 = _origin()
	for p in _places_sorted:
		if str(p.get("kind", "")) != "great_seat":
			continue
		var wr: Rect2 = _great_seat_world_rect(p, sc, w_now)
		if wr.size.x > 0.0 and wr.size.y > 0.0:
			out.append(Rect2(wr.position + orig, wr.size))
	return out


## Builds and caches Great Sect realm name placements in map-local (world-px) coordinates clamped solely to each
## realm's landmass interior and the continent rectangle (never the moving viewport `_safe_rect()`).
func _ensure_realm_world_layout(use_font: Font) -> Array:
	if _grid_size == Vector2i.ZERO:
		return []
	var sc: float = tile_scale()
	var w_now: float = near_weight()
	_ensure_bubble_world_layout(sc, w_now)
	var fid: int = use_font.get_instance_id() if use_font != null else 0
	var loc_str: String = _loc().active_locale() if loc != null else TranslationServer.get_locale()
	var obstacle_rects: Array = []
	var obs_world_sig: String = ""
	for b in _layer.get_children():
		var mb: MapBubble = b as MapBubble
		if mb != null and (mb.kind == "player" or mb.kind == "abode"):
			var mpos_w: Vector2 = (Vector2(mb.tile) + Vector2(0.5, 0.5)) * sc + mb.cluster_offset - mb.size * 0.5
			var mr := Rect2(mpos_w, mb.size).grow(4.0)
			obstacle_rects.append(mr)
			obs_world_sig += (
				"|m:%d,%d,%d,%d"
				% [int(round(mr.position.x)), int(round(mr.position.y)), int(round(mr.size.x)), int(round(mr.size.y))]
			)
	# Reserve Great Sect citadel icon footprints in world-px so far-zoom realm titles (e.g. THIÊN XU TÔNG) never
	# collide with their seat citadels, while staying 100% pan-invariant (0 rebuilds / 0 px drift on pan).
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	for p in _places_sorted:
		if str(p.get("kind", "")) != "great_seat":
			continue
		var sr: Rect2 = _great_seat_world_rect(p, sc, w_now)
		if sr.size.x <= 0.0 or sr.size.y <= 0.0:
			continue
		var sr_pad: Rect2 = sr.grow(3.0)
		obstacle_rects.append(sr_pad)
		obs_world_sig += (
			"|s:%d,%d,%d,%d"
			% [int(round(sr_pad.position.x)), int(round(sr_pad.position.y)), int(round(sr_pad.size.x)), int(round(sr_pad.size.y))]
		)
	# Also reserve active far-zoom Great Project emblem footprints in world-px (strictly independent of screen origin).
	if emblem_fade_weight() > 0.05 and not _gp_emblem_nodes.is_empty():
		var gp_ids: Array = _gp_emblem_nodes.keys()
		gp_ids.sort()
		for pid in gp_ids:
			var ctl: Control = _gp_emblem_nodes[pid] as Control
			if ctl == null:
				continue
			var gp: Dictionary = _gp_by_place.get(pid, {})
			var p: Dictionary = _place_by_id.get(pid, {})
			var t: Vector2i = _gp_manifest_tile(gp, p.tile if p.get("tile") is Vector2i else Vector2i(-1, -1))
			if t.x < 0:
				continue
			var at_w: Vector2 = (Vector2(t) + Vector2(0.5, 0.5)) * sc
			var csz: Vector2 = ctl.size if (ctl.size.x > 1.0 and ctl.size.y > 1.0) else ctl.custom_minimum_size
			if csz.x <= 1.0 or csz.y <= 1.0:
				csz = Vector2(36.0, 36.0)
			var is_seat_gp: bool = str(p.get("kind", "")) == "great_seat"
			var gpos_w: Vector2 = (
				Vector2(at_w.x + far_seat_px * 0.42 + 2.0, at_w.y - csz.y * 0.78)
				if is_seat_gp
				else Vector2(at_w.x - csz.x * 0.5, at_w.y - csz.y * 0.82)
			)
			var gr := Rect2(gpos_w, csz).grow(3.0)
			obstacle_rects.append(gr)
			obs_world_sig += (
				"|g:%d,%d,%d,%d"
				% [int(round(gr.position.x)), int(round(gr.position.y)), int(round(gr.size.x)), int(round(gr.size.y))]
			)
	# Reserve active static medallion footprints in world-px (strictly pan-invariant, zero origin dependence)
	# so Great Sect realm titles (`THÍNH VŨ LÂU`, `BĂNG TÂM CÁC`, `PHƯỢNG MINH CUNG`) never get bisected.
	var static_med_sources: Array = []
	if is_strategic_lens(_province_mode):
		for raw_lm in _lens_markers:
			if raw_lm is Dictionary:
				var lm: Dictionary = raw_lm as Dictionary
				if float(lm.get("min_near_weight", 0.0)) > w_now:
					continue
				static_med_sources.append(lm)
	elif _province_mode == MODE_TERRAIN and _world_happenings_show_on_terrain:
		var h_limit: int = mini(WORLD_HAPPENINGS_CAP, _world_happenings_raw.size())
		for hi in h_limit:
			if _world_happenings_raw[hi] is Dictionary:
				static_med_sources.append(_world_happenings_raw[hi])
	for raw_wm in _external_world_markers:
		if raw_wm is Dictionary:
			static_med_sources.append(raw_wm)
	for raw_sm in static_med_sources:
		var sm: Dictionary = raw_sm as Dictionary
		var sm_tile: Vector2 = _resolve_overlay_world_tile(sm)
		if sm_tile.x < 0.0:
			continue
		var sm_pos_w: Vector2 = sm_tile * sc
		var sm_r: float = clampf(float(sm.get("radius", sm.get("radius_px", 20.0))), 16.0, 24.0)
		var sm_rect := Rect2(sm_pos_w - Vector2(sm_r + 6.0, sm_r + 6.0), Vector2((sm_r + 6.0) * 2.0, (sm_r + 6.0) * 2.0 + 16.0))
		obstacle_rects.append(sm_rect)
		obs_world_sig += (
			"|o:%d,%d,%d"
			% [int(round(sm_rect.position.x)), int(round(sm_rect.position.y)), int(round(sm_r))]
		)
	var cache_key: String = (
		"%d|%d|%s|%d|%d|%s"
		% [
			fid,
			int(round(sc * 100.0)),
			loc_str,
			_locale_ver,
			_regions_data_ver,
			obs_world_sig,
		]
	)
	if cache_key == _realm_layout_cache_key:
		return _realm_layout_cache
	_name_layout_rebuilds += 1
	var rp: Array = _zcfg.get("realm_name_px", [18, 40])
	var min_fs: float = minf(float(rp[0]), REALM_NAME_MIN_PX)
	var max_fs: float = float(rp[1])
	var cont_w: float = float(_grid_size.x) * sc
	var cont_h: float = float(_grid_size.y) * sc
	var cont_rect := Rect2(
		Vector2(minf(4.0, cont_w * 0.1), minf(4.0, cont_h * 0.1)),
		Vector2(maxf(16.0, cont_w - minf(8.0, cont_w * 0.2)), maxf(16.0, cont_h - minf(8.0, cont_h * 0.2)))
	)
	var taken: Array = []
	var out: Array = []
	for realm in _realms:
		var raw: String = str(realm.get("raw_upper", str(realm.name).to_upper().strip_edges()))
		if raw == "":
			continue
		var realm_key: String = str(realm.get("key", ""))
		var c_tile: Vector2 = realm.centre
		var span_w_tiles: float = float(realm.get("width_tiles", 40.0))
		var s_min_x: float = float(realm.get("span_min_x", c_tile.x - span_w_tiles * 0.5))
		var s_max_x: float = float(realm.get("span_max_x", c_tile.x + span_w_tiles * 0.5))
		var s_min_y: float = float(realm.get("span_min_y", c_tile.y - 24.0))
		var s_max_y: float = float(realm.get("span_max_y", c_tile.y + 24.0))
		var bx: Vector2 = _clamp_span_bounds(
			s_min_x,
			s_max_x,
			minf(3.5, maxf(8.0, s_max_x - s_min_x) * 0.07),
			c_tile.x,
			0.0,
			sc,
			cont_rect.position.x,
			cont_rect.end.x
		)
		var by: Vector2 = _clamp_span_bounds(
			s_min_y,
			s_max_y,
			minf(2.5, maxf(8.0, s_max_y - s_min_y) * 0.07),
			c_tile.y,
			0.0,
			sc,
			cont_rect.position.y,
			cont_rect.end.y
		)
		var bound_l: float = bx.x
		var bound_r: float = bx.y
		var bound_t: float = by.x
		var bound_b: float = by.y
		var room_w: float = maxf(16.0, bound_r - bound_l - 20.0)
		var room_h: float = maxf(14.0, bound_b - bound_t)
		var single_spaced: PackedStringArray = (
			realm.get("single_spaced", PackedStringArray([_space_letters(raw)])) as PackedStringArray
		)
		var two_raw: PackedStringArray = realm.get("two_raw", _split_realm_lines(raw)) as PackedStringArray
		var has_two: bool = two_raw.size() >= 2
		var two_spaced: PackedStringArray = realm.get("two_spaced", PackedStringArray()) as PackedStringArray
		if has_two and two_spaced.is_empty():
			for ln in two_raw:
				two_spaced.append(_space_letters(ln))
		var single_plain: PackedStringArray = realm.get("single_plain", PackedStringArray([raw])) as PackedStringArray
		var fs_1s: float = _fit_realm_font_size(use_font, single_spaced, room_w, room_h, max_fs)
		var fs_2s: float = _fit_realm_font_size(use_font, two_spaced, room_w, room_h, max_fs) if has_two else 0.0
		var fs_2p: float = _fit_realm_font_size(use_font, two_raw, room_w, room_h, max_fs) if has_two else 0.0
		var fs_1p: float = _fit_realm_font_size(use_font, single_plain, room_w, room_h, max_fs)
		var chosen_lines: PackedStringArray = single_spaced
		var fs: float = fs_1s
		if fs_1s >= 16.0:
			pass
		elif has_two and fs_2s >= maxf(min_fs, fs_1s * 1.12):
			chosen_lines = two_spaced
			fs = fs_2s
		elif fs_1s >= 13.0:
			pass
		elif has_two and fs_2p >= maxf(min_fs, fs_1s * 1.15):
			chosen_lines = two_raw
			fs = minf(fs_2p, 24.0)
		elif fs_1s >= min_fs:
			pass
		elif has_two and fs_2s >= min_fs:
			chosen_lines = two_spaced
			fs = fs_2s
		elif has_two and fs_2p >= min_fs:
			chosen_lines = two_raw
			fs = minf(fs_2p, 24.0)
		elif fs_1p >= min_fs:
			chosen_lines = single_plain
			fs = minf(fs_1p, 20.0)
		else:
			chosen_lines = two_raw if has_two else single_plain
			fs = min_fs
		fs = clampf(fs, min_fs, max_fs)
		var anchor_w: Vector2 = c_tile * sc
		var placed_box := Rect2()
		var placed_center := Vector2.ZERO
		var placed_ok: bool = false
		var best_fb: Dictionary = {"ov": INF}
		var cur_fs: float = fs
		while true:
			var fs_i: int = maxi(int(round(min_fs)), int(round(cur_fs)))
			var bw: float = _cached_lines_max_width(use_font, chosen_lines, fs_i)
			var bh: float = float(fs_i) * 1.12 + round(float(fs_i) * 1.18) * float(chosen_lines.size() - 1)
			var min_cx: float = bound_l + bw * 0.5 + 10.0
			var max_cx: float = bound_r - bw * 0.5 - 10.0
			var cx0: float = clampf(
				clampf(anchor_w.x, min_cx, max_cx) if max_cx >= min_cx else (bound_l + bound_r) * 0.5,
				cont_rect.position.x + bw * 0.5,
				cont_rect.end.x - bw * 0.5
			)
			var min_cy: float = bound_t + bh * 0.5
			var max_cy: float = bound_b - bh * 0.5
			var cy0: float = clampf(
				clampf(anchor_w.y, min_cy, max_cy) if max_cy >= min_cy else (bound_t + bound_b) * 0.5,
				cont_rect.position.y + bh * 0.5,
				cont_rect.end.y - bh * 0.5
			)
			var cand0 := Rect2(Vector2(cx0 - bw * 0.5, cy0 - bh * 0.5), Vector2(bw, bh)).grow_individual(10.0, 6.0, 10.0, 6.0)
			var hits_taken0: bool = _rect_list_intersects(taken, cand0)
			if not hits_taken0 and not _rect_list_intersects(obstacle_rects, cand0):
				placed_box = cand0
				placed_center = Vector2(cx0, cy0)
				placed_ok = true
				fs = float(fs_i)
				break
			var sy: float = maxf(14.0, bh * 0.65)
			var sx: float = maxf(16.0, bw * 0.16)
			var probe_offsets: Array = (
				[Vector2(0, -bh * 0.75), Vector2(0, bh * 0.75), Vector2(0, -bh * 1.35), Vector2(0, bh * 1.35)]
				if obstacle_rects.is_empty()
				else [
					Vector2(0, -sy),
					Vector2(0, sy),
					Vector2(0, -sy * 1.55),
					Vector2(0, sy * 1.55),
					Vector2(0, -sy * 2.15),
					Vector2(0, sy * 2.15),
					Vector2(0, -sy * 2.8),
					Vector2(0, sy * 2.8),
					Vector2(0, -sy * 3.5),
					Vector2(0, sy * 3.5),
					Vector2(sx, -sy),
					Vector2(sx, sy),
					Vector2(sx, -sy * 1.55),
					Vector2(sx, sy * 1.55),
					Vector2(sx * 2, -sy),
					Vector2(sx * 2, sy),
					Vector2(sx * 2, -sy * 1.55),
					Vector2(-sx, -sy),
					Vector2(-sx, sy),
					Vector2(sx, 0),
					Vector2(-sx, 0),
					Vector2(sx * 2, 0),
					Vector2(sx * 3, 0),
				]
			)
			for pass_idx in 1 if obstacle_rects.is_empty() else 2:
				for dv in probe_offsets:
					var cx: float = (
						clampf(
							clampf(cx0 + dv.x, min_cx, max_cx) if max_cx >= min_cx else cx0,
							cont_rect.position.x + bw * 0.5,
							cont_rect.end.x - bw * 0.5
						)
						if dv.x != 0.0
						else cx0
					)
					var cy: float = (
						cy0
						if dv.y == 0.0
						else (
							clampf(cy0 + dv.y, min_cy, max_cy)
							if (pass_idx == 0 and not obstacle_rects.is_empty() and max_cy >= min_cy)
							else clampf(cy0 + dv.y, cont_rect.position.y + bh * 0.5, cont_rect.end.y - bh * 0.5)
						)
					)
					if not obstacle_rects.is_empty() and not _point_in_realm(Vector2(cx, cy), Vector2.ZERO, sc, realm_key):
						continue
					var cand_box := Rect2(Vector2(cx - bw * 0.5, cy - bh * 0.5), Vector2(bw, bh)).grow_individual(10.0, 6.0, 10.0, 6.0)
					if _rect_list_intersects(taken, cand_box):
						continue
					var med_ov: float = _overlap_area(obstacle_rects, cand_box)
					if med_ov <= 0.0:
						placed_box = cand_box
						placed_center = Vector2(cx, cy)
						placed_ok = true
						fs = float(fs_i)
						break
					if med_ov < float(best_fb.ov):
						best_fb = {
							"ov": med_ov,
							"box": cand_box,
							"center": Vector2(cx, cy),
							"fs": float(fs_i),
							"lines": chosen_lines
						}
				if placed_ok:
					break
			if not placed_ok and not hits_taken0 and float(best_fb.ov) > 0.0:
				var ov0: float = _overlap_area(obstacle_rects, cand0)
				if ov0 < float(best_fb.ov):
					best_fb = {
						"ov": ov0, "box": cand0, "center": Vector2(cx0, cy0), "fs": float(fs_i), "lines": chosen_lines
					}
			if placed_ok:
				break
			if cur_fs * 0.88 < min_fs:
				if has_two and chosen_lines != two_raw:
					chosen_lines = two_raw
					cur_fs = maxf(minf(fs_2p, 20.0), min_fs)
					continue
				break
			cur_fs *= 0.88
		if not placed_ok and best_fb.has("box"):
			placed_box = best_fb.box
			placed_center = best_fb.center
			fs = float(best_fb.fs)
			chosen_lines = best_fb.lines
			placed_ok = true
		if not placed_ok:
			var fb_fs: int = maxi(10, int(round(min_fs)))
			var fb_bw: float = _cached_lines_max_width(use_font, chosen_lines, fb_fs)
			var fb_bh: float = float(fb_fs) * 1.12 + round(float(fb_fs) * 1.18) * float(chosen_lines.size() - 1)
			var fb_cx: float = clampf(anchor_w.x, cont_rect.position.x + fb_bw * 0.5, maxf(cont_rect.position.x + fb_bw * 0.5, cont_rect.end.x - fb_bw * 0.5))
			var fb_cy: float = clampf(anchor_w.y, cont_rect.position.y + fb_bh * 0.5, maxf(cont_rect.position.y + fb_bh * 0.5, cont_rect.end.y - fb_bh * 0.5))
			var fb_best_ov: float = INF
			var fb_best_c := Vector2(fb_cx, fb_cy)
			for dy_f in [0.0, -fb_bh * 0.9, fb_bh * 0.9, -fb_bh * 1.8, fb_bh * 1.8]:
				var c_try := Vector2(fb_cx, clampf(fb_cy + dy_f, cont_rect.position.y + fb_bh * 0.5, maxf(cont_rect.position.y + fb_bh * 0.5, cont_rect.end.y - fb_bh * 0.5)))
				var r_try := Rect2(c_try - Vector2(fb_bw * 0.5, fb_bh * 0.5), Vector2(fb_bw, fb_bh)).grow_individual(6.0, 4.0, 6.0, 4.0)
				var ov_t: float = _overlap_area(taken, r_try) * 2.0 + _overlap_area(obstacle_rects, r_try)
				if ov_t < fb_best_ov:
					fb_best_ov = ov_t
					fb_best_c = c_try
			placed_center = fb_best_c
			placed_box = Rect2(fb_best_c - Vector2(fb_bw * 0.5, fb_bh * 0.5), Vector2(fb_bw, fb_bh)).grow_individual(6.0, 4.0, 6.0, 4.0)
			fs = float(fb_fs)
		taken.append(placed_box)
		var final_fs: int = maxi(int(round(min_fs)), int(round(fs)))
		var line_widths := PackedFloat32Array()
		line_widths.resize(chosen_lines.size())
		for li in chosen_lines.size():
			line_widths[li] = _measure_string_width(use_font, chosen_lines[li], final_fs)
		out.append(
			{
				"key": realm_key,
				"name": str(realm.name),
				"lines": chosen_lines,
				"line_widths": line_widths,
				"ascent": use_font.get_ascent(final_fs) if use_font != null else float(final_fs) * 0.8,
				"font_size": final_fs,
				"world_box": placed_box,
				"world_centre": placed_center,
				"world_bounds_x": Vector2(bound_l, bound_r),
			}
		)
	_realm_layout_cache_key = cache_key
	_realm_layout_cache = out
	return _realm_layout_cache


## Counts how many pairs of rendered Great Sect realm label boxes overlap (after inset margin for halos).
func count_overlapping_realm_labels(font: Font = null) -> int:
	var plans: Array = realm_name_layout(font)
	var overlaps: int = 0
	for i in plans.size():
		var bi: Rect2 = (plans[i]["box"] as Rect2).grow(-4.0)
		for j in range(i + 1, plans.size()):
			var bj: Rect2 = (plans[j]["box"] as Rect2).grow(-4.0)
			if bi.intersects(bj):
				overlaps += 1
	return overlaps


## Plans Great Sect realm name placements for the current zoom and viewport (used by [method _draw_names] and tests).
## Lowers the minimum drawn font threshold to 11 px, supports clean 2-line centered wrapping when horizontal interior
## span is narrow, and clamps each label cleanly inside its landmass interior horizontal bounds (world-locked on pan).
func realm_name_layout(font: Font = null) -> Array:
	var use_font: Font = font if font != null else (_region_font if _region_font != null else get_theme_default_font())
	var world_plans: Array = _ensure_realm_world_layout(use_font)
	var orig: Vector2 = _origin()
	var out: Array = []
	out.resize(world_plans.size())
	for i in world_plans.size():
		var item: Dictionary = world_plans[i]
		var wb: Rect2 = item.world_box
		var wc: Vector2 = item.world_centre
		var wbx: Vector2 = item.world_bounds_x
		out[i] = {
			"key": item.key,
			"name": item.name,
			"lines": item.lines,
			"line_widths": item.line_widths,
			"ascent": item.ascent,
			"font_size": item.font_size,
			"box": Rect2(wb.position + orig, wb.size),
			"centre": wc + orig,
			"bounds_x": Vector2(wbx.x + orig.x, wbx.y + orig.x),
		}
	return out


## Returns the fill colour, outline halo colour, and outline thickness for Great Sect realm names; in analytical
## lenses uses warm ivory-bone lettering with a dark espresso ink halo for high contrast over choropleth fills.
## On Terrain mode, dark ink with bright parchment halo + subtle ink shadow keeps pale snow/tundra territories crisp.
func _realm_name_style(alpha: float, fs_i: int, realm_key: String = "") -> Dictionary:
	if _province_mode != MODE_TERRAIN:
		return {
			"fill": Color(0.98, 0.94, 0.84, 0.98 * alpha),
			"halo": Color(0.09, 0.05, 0.02, 0.94 * alpha),
			"outline_px": clampi(int(round(float(fs_i) * 0.34)) + 1, 6, 9),
			"ink_shadow": false,
		}
	if realm_key == "bang_tam":
		return {
			"fill": Color(0.11, 0.06, 0.03, 0.98 * alpha),
			"halo": Color(0.99, 0.96, 0.88, 0.96 * alpha),
			"outline_px": clampi(int(round(float(fs_i) * 0.36)), 5, 7),
			"ink_shadow": true,
		}
	return {
		"fill": Color(0.13, 0.07, 0.04, 0.97 * alpha),
		"halo": Color(0.98, 0.94, 0.84, 0.96 * alpha),
		"outline_px": clampi(int(round(float(fs_i) * 0.34)), 5, 8),
		"ink_shadow": true,
	}


## The great sects' names large across their territory, region names smaller beneath from region_names_from_px up
## (art bible 7.14), ink with a paper halo; supports clean 2-line wrapping and interior clamping so all 7 sects render.
func _draw_names(alpha: float) -> void:
	var sc: float = tile_scale()
	var orig: Vector2 = _origin()
	var view := Rect2(Vector2.ZERO, size).grow(64.0)
	var world_plans: Array = _ensure_realm_world_layout(_region_font)
	var filter_to_legend: bool = (
		_province_mode == MODE_SECT_REALMS and not _gsl_legend_sect_ids.is_empty()
	)
	var _mla_dn := preload("res://src/ui/widgets/map_label_avoidance.gd")
	var _active_rt_segs: Array = []
	for raw_tr_n in _traveler_trails:
		if raw_tr_n is Dictionary and bool((raw_tr_n as Dictionary).get("agency_visible", false)) and bool((raw_tr_n as Dictionary).get("watched", false)):
			var pts_n: Variant = (raw_tr_n as Dictionary).get("pts", null)
			if pts_n is PackedVector2Array and (pts_n as PackedVector2Array).size() >= 2:
				var pna: PackedVector2Array = pts_n as PackedVector2Array
				for si in range(pna.size() - 1): _active_rt_segs.append([pna[si], pna[si + 1]])
	var _has_hud_b: bool = _safe_margins.w > 0.0 and size.y > 200.0
	var _y_min_lbl: float = _safe_margins.y + 4.0 if _has_hud_b else -1e9
	var _y_max_lbl: float = (size.y - maxf(_safe_margins.w + 6.0, 144.0 if is_grand_sim_lens(_province_mode) else 78.0)) if _has_hud_b else 1e9
	var _taken_drawn: Array[Rect2] = []
	var _lbl_avoid_rects: Array[Rect2] = []
	if is_grand_sim_lens(_province_mode):
		_lbl_avoid_rects.append_array(_drawn_place_icon_rects)
		_lbl_avoid_rects.append_array(_drawn_sprite_rects)
	for plan in world_plans:
		if filter_to_legend:
			var pkey_l: String = str(plan.get("key", "")).strip_edges()
			var pname_l: String = str(plan.get("name", "")).to_upper().strip_edges()
			if not _gsl_legend_sect_ids.has(pkey_l) and not _gsl_legend_sect_names.has(pname_l):
				continue
		var wb: Rect2 = plan.world_box
		var sbox_raw := Rect2(wb.position + orig, wb.size)
		if not view.intersects(sbox_raw):
			continue
		var sbox: Rect2 = _mla_dn.nudge_rect_clear_of_segments(sbox_raw, _active_rt_segs, 10.0, _y_min_lbl, _y_max_lbl, _taken_drawn, _lbl_avoid_rects, 8.0) if (_has_hud_b or not _active_rt_segs.is_empty() or not _lbl_avoid_rects.is_empty()) else sbox_raw
		_taken_drawn.append(sbox)
		var _lbl_delta: Vector2 = sbox.position - sbox_raw.position
		if is_grand_sim_lens(_province_mode):
			_gsl_occluder_rects.append(sbox)
			_gsl_sect_label_rects.append(sbox)
		_drawn_sect_label_rects.append(sbox)
		var lines: PackedStringArray = plan.lines
		var line_widths: PackedFloat32Array = plan.line_widths
		var fs_i: int = int(plan.font_size)
		var centre: Vector2 = (plan.world_centre as Vector2) + orig + _lbl_delta
		var line_step: float = round(float(fs_i) * 1.18)
		var bh: float = float(fs_i) * 1.12 + line_step * float(lines.size() - 1)
		var block_top: float = centre.y - bh * 0.5
		var asc: float = float(plan.ascent)
		var st: Dictionary = _realm_name_style(alpha, fs_i, str(plan.get("key", "")))
		var outline_px: int = int(st.outline_px)
		var halo_col: Color = st.halo
		var col: Color = st.fill
		var do_ink_shadow: bool = bool(st.get("ink_shadow", false))
		for i in lines.size():
			var ln: String = lines[i]
			var lw: float = line_widths[i]
			var at := Vector2(centre.x - lw * 0.5, block_top + asc + float(i) * line_step)
			if do_ink_shadow:
				draw_string_outline(
					_region_font,
					at + Vector2(0.0, 1.4),
					ln,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					fs_i,
					outline_px + 2,
					Color(0.07, 0.04, 0.02, 0.42 * alpha)
				)
			draw_string_outline(_region_font, at, ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_i, outline_px, halo_col)
			draw_string(_region_font, at, ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_i, col)
	var sub_from: float = float(_zcfg.get("region_names_from_px", 5.0))
	if sc < sub_from:
		return
	var sub_fade: float = lerpf(0.55, 1.0, clampf((sc - sub_from) / 0.8, 0.0, 1.0))
	var sub_st: Dictionary = _realm_name_style(alpha * sub_fade, 16)
	var sub_halo: Color = sub_st.halo
	var sub_ink: Color = sub_st.fill
	var sub_outline: int = 6 if _province_mode == MODE_DEV else 5
	var rn: Array = _zcfg.get("region_name_px", [13, 20])
	var fs: int = int(clampf(sc * 4.5, float(rn[0]), float(rn[1])))
	var sub_key: String = "%s|%d|%d" % [_realm_layout_cache_key, _regions_data_ver, fs]
	if sub_key != _subregion_layout_cache_key:
		var taken: Array = []
		for plan in world_plans:
			taken.append(plan.world_box)
		var sub_out: Array = []
		for r in _regions:
			var label: String = str(r.get("spaced_upper", _space_letters(str(r.name).to_upper())))
			var tw: float = _measure_string_width(_region_font, label, fs)
			var base_w: Vector2 = (r.centre as Vector2) * sc - Vector2(tw * 0.5, -float(fs) * 0.35)
			for dy in [0.0, float(fs) * 1.5, -float(fs) * 1.5]:  # calm vertical fallback around realm names
				var at_w: Vector2 = base_w + Vector2(0.0, dy)
				var box_w := Rect2(at_w + Vector2(0.0, -float(fs)), Vector2(tw, float(fs) * 1.25)).grow(2.0)
				if _rect_list_intersects(taken, box_w):
					continue
				taken.append(box_w)
				sub_out.append({"world_at": at_w, "world_box": box_w, "label": label, "fs": fs})
				break
		_subregion_layout_cache_key = sub_key
		_subregion_layout_cache = sub_out
	for item in _subregion_layout_cache:
		var wb_s: Rect2 = item.world_box
		if not view.intersects(Rect2(wb_s.position + orig, wb_s.size)):
			continue
		var at_s: Vector2 = (item.world_at as Vector2) + orig
		draw_string_outline(
			_region_font, at_s, item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(item.fs), sub_outline, sub_halo
		)
		draw_string(_region_font, at_s, item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(item.fs), sub_ink)


## Builds and caches the world-locked (map-local px) province-name layout per quantized zoom band, checking collisions
## solely against world-space place footprints, bubbles, and planned nameplates (zero viewport or hover dependence).
func _ensure_province_name_world_layout(use_font: Font) -> Array:
	var sc: float = tile_scale()
	var band: int = _label_zoom_band(sc)
	var sc_band: float = _label_zoom_band_scale(band)
	var lod_mask: int = _place_lod_mask(sc)
	var fr: Array = _zcfg.get("province_name_font", [10, 15])
	var fs: int = int(clampf(sc_band * 1.1, float(fr[0]), float(fr[1])))
	var near_clear_px: float = float(_zcfg.get("province_name_clear_px", 12.0))
	var pad: float = 6.0 if sc_band >= near_clear_px else 3.0
	_ensure_place_label_world_layout(get_theme_default_font())
	var fid: int = use_font.get_instance_id() if use_font != null else 0
	var loc_str: String = _loc().active_locale() if loc != null else TranslationServer.get_locale()
	var cache_key: String = (
		"%d|%d|%d|%s|%d|%d|%d|%s|%s|%s|%s|%d|%d"
		% [
			fid,
			band,
			lod_mask,
			loc_str,
			_locale_ver,
			_provinces_data_ver,
			_places_ver,
			str(_all_names),
			_player_place,
			_destination_id,
			_active_bubbles_world_sig,
			_gp_ver,
			int(round(_fit_px() * 100.0)),
		]
	)
	if cache_key != _prov_name_layout_cache_key:
		_prov_name_layout_rebuilds += 1
		var prov_taken: Dictionary = {}
		var built: Array = []
		for pr in _prov_names:
			var tile_pt: Vector2 = pr.at
			var c_w: Vector2 = tile_pt * sc_band
			var label: String = str(pr.get("upper", str(pr.name).to_upper()))
			var tw: float = _measure_string_width(use_font, label, fs)
			var at_w := c_w - Vector2(tw * 0.5, -float(fs) * 0.35)
			var box_w := Rect2(at_w + Vector2(0.0, -float(fs)), Vector2(tw, float(fs) * 1.25)).grow(pad)
			if not _place_label_world_taken.is_empty() and _box_taken(_place_label_world_taken, box_w):
				continue
			if _box_taken(prov_taken, box_w):
				continue
			_take_box(prov_taken, box_w)
			built.append({"tile": tile_pt, "label": label, "tw": tw, "fs": fs})
		_prov_name_layout_cache_key = cache_key
		_prov_name_layout_cache = built
	return _prov_name_layout_cache


## Returns the screen-local province-name placements visible inside the viewport (for pan-invariance tests).
func province_name_layout(font: Font = null) -> Array:
	var use_font: Font = font if font != null else (_region_font if _region_font != null else get_theme_default_font())
	if use_font == null or _prov_names.is_empty() or not _borders_on:
		return []
	var built: Array = _ensure_province_name_world_layout(use_font)
	var sc: float = tile_scale()
	var orig: Vector2 = _origin()
	var view := Rect2(Vector2.ZERO, size)
	var out: Array = []
	for item in built:
		var c: Vector2 = orig + (item.tile as Vector2) * sc
		if not view.has_point(c):
			continue
		var item_fs: int = int(item.fs)
		var at := c - Vector2(float(item.tw) * 0.5, -float(item_fs) * 0.35)
		out.append({"label": item.label, "at": at, "centre": c, "tile": item.tile, "font_size": item_fs})
	return out


## The provinces' names (Paradox style: each province's name in small ink capitals across it, user 2026-11-23 night),
## by greybox.map_zoom.province_names_px [from, full, to] (fading in from `from`, full at `full`, gone above `to` where
## the place labels lead), sized by the zoom within province_name_font [min, max]; any watermark that would intersect
## a world-space place silhouette, medallion, or nameplate (or another province name) is suppressed.
func _draw_province_names(_place_taken: Dictionary = {}) -> void:
	var zp: Array = _zcfg.get("province_names_px", [5.0, 8.0, 30.0])
	var sc: float = tile_scale()
	var a: float = smoothstep(float(zp[0]), float(zp[1]), sc) * (1.0 - smoothstep(float(zp[2]) * 0.8, float(zp[2]), sc))
	if a <= 0.01 or not _borders_on:
		return
	var near_clear_px: float = float(_zcfg.get("province_name_clear_px", 12.0))
	var wm_alpha: float = a * (0.95 if sc >= near_clear_px else 0.98)
	var ink := Color(0.08, 0.04, 0.02, minf(1.0, wm_alpha * 1.04))
	var halo := Color(0.99, 0.96, 0.87, 0.98 * wm_alpha)
	var wash_outer := Color(0.95, 0.90, 0.78, 0.34 * wm_alpha)
	var wash_inner := Color(0.97, 0.93, 0.83, 0.24 * wm_alpha)
	var built: Array = _ensure_province_name_world_layout(_region_font)
	var orig: Vector2 = _origin()
	var view := Rect2(Vector2(-120.0, -40.0), size + Vector2(240.0, 80.0))
	for item in built:
		var c: Vector2 = orig + (item.tile as Vector2) * sc
		if not view.has_point(c):
			continue
		var item_fs: int = int(item.fs)
		var tw: float = float(item.tw)
		var asc: float = _region_font.get_ascent(item_fs)
		var desc: float = _region_font.get_descent(item_fs)
		var at := c - Vector2(tw * 0.5, -float(item_fs) * 0.35)
		var wash_r := Rect2(at.x - 6.0, at.y - asc - 2.0, tw + 12.0, asc + desc + 4.0)
		draw_rect(wash_r, wash_outer)
		draw_rect(wash_r.grow(-2.0), wash_inner)
		draw_string_outline(_region_font, at, item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, item_fs, 8, halo)
		draw_string(_region_font, at, item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, item_fs, ink)


## Where a place's diamond and name sit: on its tile, or, on the region side when the place has its own art, just below
## the art so the marker never covers the place's signature (the place art is centred on the tile).
func _marker_at(p: Dictionary) -> Vector2:
	var at: Vector2 = tile_to_local(p.tile)
	if _near == null or not _place_art_on_map:
		return at
	var spr: Dictionary = _sprites.get(str(int(p.get("rec", {}).get("continent_id", -1))), {})
	if spr.is_empty():
		return at
	return at + Vector2(0, float(spr.size_tiles) * tile_scale() * 0.3 * near_weight())


## Label priority: sect seats and cities first, then towns and markets, then everything else (lower draws first).
static func _label_rank(p: Dictionary) -> int:
	match str(p.get("kind", "")):
		"great_seat", "city":
			return 0
		"minor_seat", "town", "sect_hall", "market":
			return 1
		"village", "mine":
			return 3
	return 2


## Draw/label sort order: great_seat first, then the player's current place and destination, then cities/seats/towns.
func _place_sort_rank(p: Dictionary) -> int:
	var kind: String = str(p.get("kind", ""))
	if kind == "great_seat":
		return 0
	var pid: String = str(p.get("id", ""))
	if pid != "" and (pid == _player_place or pid == _destination_id):
		return 1
	if kind == "city":
		return 2
	if kind in ["minor_seat", "sect_hall", "town", "market"]:
		return 3
	if kind == "village" or kind == "mine":
		return 5
	return 4


func _diamond(at: Vector2, r: float, c: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), c
	)


## Draws a filled axis-aligned ellipse centred at [param at] with radii [param rx], [param ry].
func _draw_ellipse(at: Vector2, rx: float, ry: float, c: Color, segs: int = 20) -> void:
	var pts := PackedVector2Array()
	pts.resize(segs)
	for i in segs:
		var a: float = TAU * float(i) / float(segs)
		pts[i] = at + Vector2(cos(a) * rx, sin(a) * ry)
	draw_colored_polygon(pts, c)


## Element 13's Borders toggle: shows or hides the region and province lines (the bold holder lines stay with the tint).
func set_borders(on: bool) -> void:
	_borders_on = on
	_prov_name_layout_cache_key = ""
	_sync_border_mesh()
	queue_redraw()


## Moves the border mesh with the view and sets its sets' opacities: provinces invisible at the fit, fading in up to
## the band (Paradox shows provinces as you close in; keyed to the fit, hud.md province_from_fit / province_full_fit),
## both hidden with the Borders toggle off.
func _sync_border_mesh() -> void:
	var sc: float = tile_scale()
	if sc <= 0.0:
		return
	var fit: float = _fit_px()
	var pa: float = smoothstep(
		fit * float(_zcfg.get("province_from_fit", 1.15)), fit * float(_zcfg.get("province_full_fit", 1.7)), sc
	)
	_border_mesh.set_view(_origin(), sc, pa if _borders_on else 0.0, 1.0 if _borders_on else 0.0)


## Province lines' drawn opacity now, 0..1 of province_alpha (for tests and the demo).
func province_line_weight() -> float:
	var fit: float = _fit_px()
	return smoothstep(
		fit * float(_zcfg.get("province_from_fit", 1.15)),
		fit * float(_zcfg.get("province_full_fit", 1.7)),
		tile_scale()
	)


## Reads the provinces file at [param path] (missing: region borders are chained from the grid instead).
func _load_provinces(path: String) -> void:
	_prov_lines = []
	_prov_region = {}
	if path == "" or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return
	_prov_names = []
	_prov_name_by_id = {}
	_prov_kind_by_id = {}
	_prov_at = {}
	_provinces_data_ver += 1
	_prov_name_layout_cache_key = ""
	for p in (parsed as Dictionary).get("provinces", []):
		var pid_i: int = int(p.id)
		_prov_region[pid_i] = int(p.region)
		_prov_kind_by_id[pid_i] = str(p.get("kind", ""))
		if str(p.get("name", "")) != "":
			_prov_name_by_id[pid_i] = str(p.name)
		if p.has("label_at"):
			_prov_at[pid_i] = Vector2(float(p.label_at[0]), float(p.label_at[1])) + Vector2(0.5, 0.5)
		if str(p.get("name", "")) != "" and p.has("label_at"):  # the province names drawn at mid zoom
			var pname_s: String = str(p.name)
			_prov_names.append(
				{
					"name": pname_s,
					"upper": pname_s.to_upper(),
					"at": Vector2(float(p.label_at[0]), float(p.label_at[1])) + Vector2(0.5, 0.5),
					"kind": str(p.get("kind", ""))
				}
			)
	for ln in (parsed as Dictionary).get("lines", []):
		var flat: Array = ln.points
		var pts := PackedVector2Array()
		pts.resize(flat.size() / 2)
		for i in pts.size():
			pts[i] = Vector2(float(flat[2 * i]), float(flat[2 * i + 1]))
		_prov_lines.append({"a": int(ln.a), "b": int(ln.b), "pts": pts})


## Reads the streamed near-tile manifest at [param path] (missing: the overview near layer alone).
func _load_hi(path: String) -> void:
	_hi = {}
	if path == "" or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		_hi = parsed


## Whether the streamed tiles are drawn at the zoom now (from hi_from_px, map_zoom, up; and only with a near layer).
func hi_active() -> bool:
	return (
		not _hi.is_empty()
		and (not terrain_active() or _terrain.is_painted())
		and near_weight() > 0.0
		and tile_scale() >= float(_zcfg.get("hi_from_px", 14.0))
	)


## The streamed tiles that cover [param view] (a rect in game tiles), tiles of [param chunk] game tiles in a
## [param cols] x [param rows] grid, widened by [param margin] tiles, as [Vector2i(cx, cy)].
static func chunks_in_view(view: Rect2, chunk: int, cols: int, rows: int, margin: float = 0.0) -> Array:
	var out: Array = []
	if chunk <= 0:
		return out
	var r := view.grow(margin)
	var cx0: int = clampi(int(floor(r.position.x / chunk)), 0, cols - 1)
	var cy0: int = clampi(int(floor(r.position.y / chunk)), 0, rows - 1)
	var cx1: int = clampi(int(floor(r.end.x / chunk)), 0, cols - 1)
	var cy1: int = clampi(int(floor(r.end.y / chunk)), 0, rows - 1)
	if r.end.x < 0.0 or r.end.y < 0.0 or r.position.x >= float(cols * chunk) or r.position.y >= float(rows * chunk):
		return out
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			out.append(Vector2i(cx, cy))
	return out


func _view_tiles() -> Rect2:
	var a: Vector2 = local_to_tile(Vector2.ZERO)
	return Rect2(a, local_to_tile(size) - a)


## Requests the tiles in view (one ring around them ahead of a pan) on a background thread, collects the loaded ones,
## and drops the least recently drawn above hi_cache (map_zoom). Never blocks the frame.
func _stream_hi() -> void:
	if _hi.is_empty():
		return
	for key in _hi_pending.keys():
		var path: String = _hi_pending[key]
		var st: int = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_hi_tex[key] = {"tex": ResourceLoader.load_threaded_get(path), "used": Time.get_ticks_msec()}
			_hi_pending.erase(key)
			_sync_terrain_view(tile_scale())
			queue_redraw()
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_hi_pending.erase(key)
			_hi_tex[key] = {"tex": null, "used": Time.get_ticks_msec()}
	if not hi_active():
		return
	var chunk: int = int(_hi.get("chunk_tiles", 40))
	for c in chunks_in_view(_view_tiles(), chunk, int(_hi.get("cols", 0)), int(_hi.get("rows", 0)), float(chunk)):
		var key: String = "%d_%d" % [c.x, c.y]
		if _hi_tex.has(key) or _hi_pending.has(key):
			continue
		var path: String = "%s/near_%d_%d.jpg" % [str(_hi.get("dir", "")), c.x, c.y]
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_hi_pending[key] = path
	var cap: int = int(_zcfg.get("hi_cache", 30))
	if _hi_tex.size() > cap:
		var keys: Array = _hi_tex.keys()
		keys.sort_custom(func(a, b): return int(_hi_tex[a].used) < int(_hi_tex[b].used))
		for i in keys.size() - cap:
			_hi_tex.erase(keys[i])


## The loaded streamed tiles in view as [texture, dst, src] for the terrain view (painted-land mode).
func _hi_layers() -> Array:
	var out: Array = []
	if not hi_active():
		return out
	var chunk: int = int(_hi.get("chunk_tiles", 40))
	var px: float = float(_hi.get("px_per_tile", 48))
	var pad: float = float(_hi.get("pad", 0))
	var sc: float = tile_scale()
	var now: int = Time.get_ticks_msec()
	for c in chunks_in_view(_view_tiles(), chunk, int(_hi.get("cols", 0)), int(_hi.get("rows", 0))):
		var e: Variant = _hi_tex.get("%d_%d" % [c.x, c.y])
		if e == null or e.tex == null:
			continue
		e.used = now
		var t0 := Vector2(c.x * chunk, c.y * chunk)
		var tw := Vector2(minf(chunk, _grid_size.x - t0.x), minf(chunk, _grid_size.y - t0.y))
		out.append([e.tex, Rect2(_origin() + t0 * sc, tw * sc), Rect2(Vector2(pad, pad), tw * px)])
	return out


## Draws the loaded streamed tiles in view over the overview layer at [param w] opacity (only their inner region, so
## the padding that hides filter seams never shows).
func _draw_hi(w: float) -> void:
	for layer in _hi_layers():
		draw_texture_rect_region(layer[0], layer[1], layer[2], Color(1, 1, 1, w))


## Streamed tiles loaded and requested now (for tests and the demo).
func hi_probe() -> Dictionary:
	return {"loaded": _hi_tex.size(), "pending": _hi_pending.size(), "active": hi_active()}


## Builds the terrain shader view from [param cfg] (ui_hud.json greybox.terrain_shader: enabled, dir, and any shader
## uniform by name); missing data leaves the painted layers in charge.
func _load_terrain(cfg: Variant, grid: ContinentGrid = null) -> void:
	if _terrain != null:
		_terrain.queue_free()
		_terrain = null
	if not (cfg is Dictionary) or not bool(cfg.get("enabled", false)):
		return
	var tv := TerrainView.new()
	if not tv.load_data(str(cfg.get("dir", "")), cfg):
		tv.free()
		return
	if grid != null and grid.has_qi():
		tv.load_qi_maps(grid)
	tv.set_qi_essence_enabled(_qi_essence_enabled)
	add_child(tv)
	tv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(tv, 0)
	move_child(_under_weaves, 1)
	move_child(_under_vfx, 2)
	_terrain = tv


## Builds the alive layer from [param cfg] (ui_hud.json greybox.alive): the terrain shader's clock and the chimney smoke,
## drawn above the map and below the bubbles, plus binds the below-label EssenceWeaveLayer and EssenceMoteLayer.
func _load_alive(cfg: Variant, grid: ContinentGrid = null) -> void:
	if _alive != null:
		_alive.set_weave_layer(null)
		_alive.set_mote_layer(null)
		_alive.queue_free()
		_alive = null
	_under_weaves.bind_alive(null)
	_under_vfx.bind_alive(null)
	_alive_cfg = cfg if cfg is Dictionary else {}
	if not bool(_alive_cfg.get("enabled", false)):
		return
	_alive = AliveLayer.new()
	add_child(_alive)
	move_child(_alive, _layer.get_index())  # under the bubbles
	_alive.setup(_alive_cfg, _terrain if terrain_active() else null)
	if grid != null and grid.has_qi():
		var qf: Dictionary = TerrainView.build_qi_density_field(grid)
		if not qf.is_empty():
			_alive.set_qi_field(int(qf["width"]), int(qf["height"]), qf["density_field"] as PackedFloat32Array)
	_alive.set_weave_layer(_under_weaves)
	_under_weaves.bind_alive(_alive)
	_alive.set_mote_layer(_under_vfx)
	_under_vfx.bind_alive(_alive)
	_alive.set_reduced_motion(is_reduced_motion_active())
	_alive.set_essence_atmosphere_enabled(_essence_atmosphere_enabled)
	_essence_places_sig = ""
	_sync_alive_essence()
	_sync_alive_world_markers()
	_sync_alive_travelers()
	_sync_alive_strategic_overlays()


## Enables or disables the terrain-integrated GPU Linh Khí flow pass on TerrainView (defaults to true).
func set_qi_essence_enabled(enabled: bool) -> void:
	_qi_essence_enabled = enabled
	_sync_lens_terrain_emphasis()


## Returns true when the terrain-integrated GPU Linh Khí flow pass is enabled.
func is_qi_essence_enabled() -> bool:
	return _qi_essence_enabled


func _sync_lens_terrain_emphasis() -> void:
	var allow_qi_fx: bool = _province_mode == MODE_TERRAIN or _province_mode == MODE_QI_DANGER
	if _terrain != null:
		_terrain.set_qi_essence_enabled(_qi_essence_enabled and allow_qi_fx)
	if _under_weaves != null:
		_under_weaves.visible = allow_qi_fx
	if _under_vfx != null:
		_under_vfx.visible = allow_qi_fx


func _ensure_land_desat_mask() -> ImageTexture:
	if _land_desat_mask != null or _prov_ids.is_empty() or _grid_size.x <= 0 or _grid_size.y <= 0:
		return _land_desat_mask
	var w: int = _grid_size.x
	var h: int = _grid_size.y
	if _prov_ids.size() < w * h * 2:
		return null
	var data := PackedByteArray()
	data.resize(w * h * 4)
	# Warm neutral sepia-slate veil (~54% attenuation) over land provinces only, leaving ocean crisp.
	var r8: int = 58
	var g8: int = 53
	var b8: int = 47
	var a8: int = 140
	for i in w * h:
		if _prov_ids.decode_u16(i * 2) > 0:
			var o: int = i * 4
			data[o] = r8
			data[o + 1] = g8
			data[o + 2] = b8
			data[o + 3] = a8
	_land_desat_mask = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data))
	return _land_desat_mask


## Returns the mounted TerrainView (for tests and inspection); null when terrain shader is inactive.
func terrain_view() -> TerrainView:
	return _terrain


## Returns the below-label EssenceWeaveLayer mounted strictly after TerrainView and behind EssenceMoteLayer,
## BorderMesh, and MapView's own drawing (borders, settlement icons, place nameplates).
func essence_weave_layer() -> Control:
	return _under_weaves


## Returns the below-label EssenceMoteLayer mounted strictly behind BorderMesh and MapView's own drawing.
func essence_mote_layer() -> AliveLayer.EssenceMoteLayer:
	return _under_vfx


## Enables or disables the below-label elemental micro-mote atmosphere layer (defaults to true).
func set_essence_atmosphere_enabled(enabled: bool) -> void:
	_essence_atmosphere_enabled = enabled
	if _alive != null:
		_alive.set_essence_atmosphere_enabled(enabled)


## Returns true when the below-label elemental micro-mote atmosphere layer is enabled.
func is_essence_atmosphere_enabled() -> bool:
	return _alive.is_essence_atmosphere_enabled() if _alive != null else _essence_atmosphere_enabled


## Returns the number of clustered essence-rich anchors indexed on the alive layer (0 when alive layer is disabled).
func essence_anchor_count() -> int:
	return _alive.essence_anchor_count() if _alive != null else 0


## Sets live world-state landmark ring sites (e.g. `"sect_war"` and `"calamity"` entries from MapScreen), automatically
## merged with active/in-progress Great Projects already bound via [method set_great_projects].
func set_world_state_markers(markers: Array) -> void:
	_external_world_markers = markers.duplicate(true)
	_sync_alive_world_markers()


## Returns the count of active world-state landmark ring sites on the alive layer, optionally filtered by [param kind].
func world_state_marker_count(kind: String = "") -> int:
	return _alive.world_state_marker_count(kind) if _alive != null else 0


## Triggers a soft concentric sumi-e ink + golden-jade ripple at [param world_pos] (continent tile coordinates) on player
## travel arrival. No-op when the alive layer is off or reduced motion is active.
func trigger_travel_ripple(world_pos: Vector2, tint: Color = AliveLayer.DEFAULT_TRAVEL_TINT) -> void:
	if _alive != null:
		_alive.trigger_travel_ripple(world_pos, tint)


## Triggers a broader concentric sumi-e ink + imperial gold-jade ripple at [param world_pos] (continent tile coordinates)
## when a season settles. No-op when the alive layer is off or reduced motion is active.
func trigger_season_ripple(world_pos: Vector2) -> void:
	if _alive != null:
		_alive.trigger_season_ripple(world_pos)


func _sync_alive_essence() -> void:
	if _alive == null:
		return
	var n: int = _places.size()
	var dens_sum: float = 0.0
	var first_id: String = str((_places[0] as Dictionary).get("id", "")) if n > 0 else ""
	var last_id: String = str((_places[n - 1] as Dictionary).get("id", "")) if n > 0 else ""
	# ADR-0006 UI DTO boundary: read pre-projected dto["density"] directly without re-multiplying by qi_mult_divine.
	for p in _places:
		if p is Dictionary:
			var pd: Dictionary = p as Dictionary
			if pd.has("density"):
				dens_sum += float(pd.get("density", 0.0))
			else:
				var rec_v: Variant = pd.get("rec", null)
				if rec_v is Dictionary:
					dens_sum += float((rec_v as Dictionary).get("density", 0.0))
	var sig: String = "%d|%s|%s|%d" % [n, first_id, last_id, int(round(dens_sum * 100.0))]
	if sig == _essence_places_sig:
		return
	_essence_places_sig = sig
	_alive.set_essence_places(_places)


func _sync_alive_world_markers() -> void:
	if _alive == null:
		return
	var merged: Array = []
	for gp_v in _great_projects:
		if not (gp_v is Dictionary):
			continue
		var gp: Dictionary = gp_v as Dictionary
		var wp: String = str(gp.get("work_phase", "idle"))
		var sleft: int = int(gp.get("seasons_left", 0))
		if wp != "building" and wp != "funding" and sleft <= 0:
			continue
		var pid: String = str(gp.get("place_id", ""))
		var p: Dictionary = _place_by_id.get(pid, {})
		var fallback_t: Vector2i = p.tile if (p.get("tile") is Vector2i) else Vector2i(-1, -1)
		var t: Vector2i = _gp_manifest_tile(gp, fallback_t)
		if t.x >= 0 and t.y >= 0:
			merged.append({
				"kind": "great_project",
				"tile": Vector2(t) + Vector2(0.5, 0.5),
				"id": "gp:" + pid,
				"intensity": 1.1 if wp == "building" else 0.9,
			})
	for ext in _external_world_markers:
		if ext is Dictionary:
			merged.append(ext)
	_alive.set_world_state_markers(merged)


## The season of the year now ([param season] 0 = Xuân .. 3 = Đông): moves the seasonal snow line by
## greybox.alive.season_temp_shift (C per season).
func set_season(season: int) -> void:
	var shifts: Array = _alive_cfg.get("season_temp_shift", [0.0, 0.0, 0.0, 0.0])
	if terrain_active() and not shifts.is_empty():
		_terrain.set_snow_shift(float(shifts[posmod(season, shifts.size())]))


## The alive layer (for tests and the demo); null when greybox.alive is off.
func alive_layer() -> AliveLayer:
	return _alive


## Whether the data-driven terrain is drawing (for tests and the demo).
func terrain_active() -> bool:
	return _terrain != null and _terrain.is_ready()


## Reads the place symbols from [param cfg] (ui_hud.json greybox.place_symbols: dir, places_dir, px per kind, grow);
## a kind whose file is missing has no symbol and keeps its cartographic marker.
func _load_symbols(cfg: Variant) -> void:
	_symbols = {}
	_symbol_px = {}
	_place_symbols = {}
	_places_dir = ""
	_bubble_world_cache_key = ""
	_place_label_world_cache_key = ""
	_place_label_slot_mem.clear()
	_prov_name_layout_cache_key = ""
	if not (cfg is Dictionary):
		return
	var dir: String = str(cfg.get("dir", ""))
	_places_dir = str(cfg.get("places_dir", ""))
	_symbol_grow = float(cfg.get("grow", 1.3))
	var px: Dictionary = cfg.get("px", {})
	for kind in px:
		_symbol_px[str(kind)] = float(px[kind])
		var path: String = "%s/%s.png" % [dir, kind]
		if dir != "" and ResourceLoader.exists(path):
			_symbols[str(kind)] = load(path)


## Loads a texture via `ResourceLoader`, falling back to `Image.load_from_file` for unimported PNGs.
static func _load_image_texture(path: String, mipmaps: bool = false) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			if mipmaps:
				img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null


## Returns the bespoke silhouette for [param p] from places_dir (keyed by rec.continent_id) if installed, falling back
## cleanly to the generic kind symbol or null for mines and natural landmarks. Lazy-cached in _place_symbols.
func _place_symbol(p: Dictionary) -> Texture2D:
	var kind: String = str(p.get("kind", ""))
	if kind == "mine":
		return null
	var cid: int = int(Dictionary(p.get("rec", {})).get("continent_id", -1))
	if cid >= 0 and _places_dir != "":
		if not _place_symbols.has(cid):
			_place_symbols[cid] = _load_image_texture("%s/%d.png" % [_places_dir, cid])
		var bespoke: Texture2D = _place_symbols[cid]
		if bespoke != null:
			return bespoke
	return _symbols.get(kind, null) as Texture2D


## The configured screen side (px) for [param p]'s resolved symbol, or 0 when [param p] has no symbol.
func _place_symbol_side(p: Dictionary) -> float:
	if _place_symbol(p) == null:
		return 0.0
	var k: String = str(p.get("kind", ""))
	return float(_symbol_px.get(k, 48.0))


## The screen size (px) of the symbol of place [param kind] at the zoom now, or 0 when the kind has none (natural
## landmarks, or no file): px from the config at the relief's start, growing to px x grow at the deepest zoom.
func symbol_side(kind: String) -> float:
	if not _symbols.has(kind):
		return 0.0
	return float(_symbol_px[kind])  # one size at every zoom (user 2026-11-24: the silhouettes need not scale)


## Reads the place-art manifest at [param path] (missing: no place art, the markers still show).
func _load_sprites(path: String) -> void:
	_sprites = {}
	if path == "" or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return
	_sprite_dir = path.get_base_dir()
	for k in (parsed as Dictionary).get("places", {}):
		_sprites[str(k)] = (parsed as Dictionary).places[k].duplicate()


func _sprite_texture(spr: Dictionary) -> Texture2D:
	if not spr.has("texture"):
		var path: String = _sprite_dir + "/" + str(spr.get("file", ""))
		spr["texture"] = load(path) if ResourceLoader.exists(path) else null
	return spr.texture


## A painted map layer at [param path], or null when the path is empty or the file is missing (the map then draws the
## biome colours).
static func _layer_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## Sets the regions ([param regions] from GameQuery.regions: names, centres, grid ids and holders) drawn in
## [param font]. The political map is rebaked only when a holder (or the palette) changed, so this can be called on
## every refresh.
func set_regions(regions: Array, font: Font) -> void:
	_last_regions = regions
	_regions = regions.map(
		func(r):
			var rname: String = str(r.name)
			return {
				"name": rname,
				"spaced_upper": _space_letters(rname.to_upper()),
				"centre": Vector2(float(r.centre[0]), float(r.centre[1])) + Vector2(0.5, 0.5)
			}
	)
	_region_font = font
	_regions_data_ver += 1
	_realm_layout_cache_key = ""
	_subregion_layout_cache_key = ""
	_rebake_effective_politics()
	queue_redraw()


## Previews historical sect territory borders from [param owner_map] (e.g. from `GameQuery.historical_borders`)
## without mutating the live region list. Accepts `{grid_id_or_region_id: holder_key_or_dict}` or a wrapper
## dictionary containing `"owners"` / `"holders"` / `"regions"`.
func set_historical_border_override(owner_map: Dictionary) -> void:
	_historical_border_override = _normalize_historical_owner_map(owner_map)
	_historical_border_active = true
	_politics_sig = ""
	_rebake_effective_politics()
	queue_redraw()


## Clears any active historical border scrubber override and restores live political borders.
func clear_historical_border_override() -> void:
	if not _historical_border_active and _historical_border_override.is_empty():
		return
	_historical_border_active = false
	_historical_border_override.clear()
	_politics_sig = ""
	_rebake_effective_politics()
	queue_redraw()


## True while a read-only historical border scrubber override is currently active on the map.
func has_historical_border_override() -> bool:
	return _historical_border_active


static func _normalize_historical_owner_map(owner_map: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if owner_map.is_empty():
		return out
	# Direct GameQuery.historical_borders() payload: {regions: {region_id -> sect_id}, sects: {sect_id -> {key, name}}}
	if owner_map.get("regions", null) is Dictionary and owner_map.get("sects", null) is Dictionary:
		var reg_map: Dictionary = owner_map["regions"] as Dictionary
		var sects_map: Dictionary = owner_map["sects"] as Dictionary
		for raw_rk in reg_map:
			var sid: String = str(reg_map[raw_rk]).strip_edges()
			var hk: String = ""
			var hn: String = ""
			if sid != "" and sects_map.has(sid) and sects_map[sid] is Dictionary:
				var sd: Dictionary = sects_map[sid] as Dictionary
				hk = str(sd.get("key", sid)).strip_edges()
				hn = str(sd.get("name", "")).strip_edges()
			else:
				hk = sid
			var rec := {"holder_key": hk, "holder_name": hn}
			out[raw_rk] = rec
			var ks: String = str(raw_rk).strip_edges()
			if ks != "":
				out[ks] = rec
				if ks.is_valid_int():
					out[int(ks)] = rec
		return out
	var source: Variant = owner_map
	for wrap_k in ["owners", "holders", "by_grid", "by_region", "regions"]:
		if owner_map.has(wrap_k) and (owner_map[wrap_k] is Dictionary or owner_map[wrap_k] is Array):
			source = owner_map[wrap_k]
			break
	if source is Array:
		for raw_r in source as Array:
			if not (raw_r is Dictionary):
				continue
			var rd: Dictionary = raw_r as Dictionary
			var rec := {
				"holder_key": str(rd.get("holder_key", rd.get("sect_key", rd.get("owner_key", "")))),
				"holder_name": str(rd.get("holder_name", rd.get("sect_name", rd.get("owner_name", "")))),
			}
			var gid: int = int(rd.get("grid_id", 0))
			if gid > 0:
				out[gid] = rec
				out[str(gid)] = rec
			var rid: String = str(rd.get("id", rd.get("region_id", ""))).strip_edges()
			if rid != "":
				out[rid] = rec
		return out
	if source is Dictionary:
		for raw_k in (source as Dictionary):
			var raw_v: Variant = (source as Dictionary)[raw_k]
			var rec: Dictionary = {}
			if raw_v is Dictionary:
				var vd: Dictionary = raw_v as Dictionary
				rec = {
					"holder_key": str(vd.get("holder_key", vd.get("sect_key", vd.get("owner_key", vd.get("key", ""))))),
					"holder_name": str(vd.get("holder_name", vd.get("sect_name", vd.get("owner_name", vd.get("name", ""))))),
				}
			else:
				var hk: String = str(raw_v).strip_edges()
				rec = {"holder_key": hk, "holder_name": ""}
			out[raw_k] = rec
			var ks: String = str(raw_k).strip_edges()
			if ks != "":
				out[ks] = rec
				if ks.is_valid_int():
					out[int(ks)] = rec
	return out


func _effective_regions_for_politics(regions: Array) -> Array:
	if not _historical_border_active:
		return regions
	var out: Array = []
	for raw_r in regions:
		if not (raw_r is Dictionary):
			out.append(raw_r)
			continue
		var r: Dictionary = (raw_r as Dictionary).duplicate(false)
		var gid: int = int(r.get("grid_id", 0))
		var rid: String = str(r.get("id", "")).strip_edges()
		var ov: Variant = null
		if gid > 0 and _historical_border_override.has(gid):
			ov = _historical_border_override[gid]
		elif gid > 0 and _historical_border_override.has(str(gid)):
			ov = _historical_border_override[str(gid)]
		elif rid != "" and _historical_border_override.has(rid):
			ov = _historical_border_override[rid]
		if ov is Dictionary:
			var ovd: Dictionary = ov as Dictionary
			var new_key: String = str(ovd.get("holder_key", ""))
			r["holder_key"] = new_key
			var new_name: String = str(ovd.get("holder_name", ""))
			if new_name != "" or new_key == "":
				r["holder_name"] = new_name
		out.append(r)
	return out


func _rebake_effective_politics() -> void:
	if _last_regions.is_empty() or _grid_size == Vector2i.ZERO:
		return
	var eff: Array = _effective_regions_for_politics(_last_regions)
	var sig: String = (
		("cb|" if _colourblind else "")
		+ ("hist|" if _historical_border_active else "")
		+ "|".join(eff.map(func(r): return "%s=%s" % [r.get("grid_id", 0), r.get("holder_key", "")]))
	)
	if sig != _politics_sig:
		_politics_sig = sig
		_bake_politics(eff)


func _bake_politics(regions: Array) -> void:
	var W: int = _grid_size.x
	var H: int = _grid_size.y
	var palette: Dictionary = _zcfg.get("sect_colours_cb" if _colourblind else "sect_colours", {})
	var holder: Dictionary = {}
	var col: Dictionary = {}
	_region_info = {}
	_region_holder = {}
	for r in regions:
		var gid: int = int(r.get("grid_id", 0))
		var key: String = str(r.get("holder_key", ""))
		holder[gid] = key
		_region_holder[gid] = key
		_region_info[gid] = {"name": str(r.name), "holder_name": str(r.get("holder_name", ""))}
		if key != "" and palette.has(key):
			col[gid] = Color.from_string(str(palette[key]), Color(0, 0, 0, 0))
	var data := PackedByteArray()
	data.resize(W * H * 4)
	var stats: Dictionary = {}
	for y in H:
		for x in W:
			var gid: int = _regn[y * W + x]
			var i: int = (y * W + x) * 4
			if col.has(gid):
				var c: Color = col[gid]
				data[i] = c.r8
				data[i + 1] = c.g8
				data[i + 2] = c.b8
				data[i + 3] = 255
			var key: String = str(holder.get(gid, ""))
			if gid > 0 and key != "":
				if not stats.has(key):
					stats[key] = {"n": 0, "sx": 0.0, "sy": 0.0, "minx": x, "maxx": x, "name": ""}
				var st: Dictionary = stats[key]
				st.n += 1
				st.sx += x
				st.sy += y
				st.minx = mini(st.minx, x)
				st.maxx = maxi(st.maxx, x)
	_tint = ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, data))
	_lines_bold = []
	_lines_thin = []
	_lines_prov = []
	if not _prov_lines.is_empty():
		for ln in _prov_lines:
			var ra: int = int(_prov_region.get(int(ln.a), 0))
			var rb: int = int(_prov_region.get(int(ln.b), 0))
			if ra == rb:
				_lines_prov.append(ln.pts)
			elif str(holder.get(ra, "")) != str(holder.get(rb, "")):
				_lines_bold.append(ln.pts)
			else:
				_lines_thin.append(ln.pts)
	else:
		var ea := PackedVector2Array()
		var eb := PackedVector2Array()
		var ebold := PackedByteArray()
		for y in H:
			for x in W:
				var a: int = _regn[y * W + x]
				if a <= 0:
					continue
				if x + 1 < W:
					var b: int = _regn[y * W + x + 1]
					if b > 0 and b != a:
						ea.append(Vector2(x + 1, y))
						eb.append(Vector2(x + 1, y + 1))
						ebold.append(1 if str(holder.get(a, "")) != str(holder.get(b, "")) else 0)
				if y + 1 < H:
					var b2: int = _regn[(y + 1) * W + x]
					if b2 > 0 and b2 != a:
						ea.append(Vector2(x, y + 1))
						eb.append(Vector2(x + 1, y + 1))
						ebold.append(1 if str(holder.get(a, "")) != str(holder.get(b2, "")) else 0)
		for ln in _chain_edges(ea, eb, ebold):
			var pts: PackedVector2Array = _chaikin(_chaikin(_midpoints(ln.points)))
			(_lines_bold if ln.bold else _lines_thin).append(pts)
	_line_boxes = {"bold": _boxes_of(_lines_bold), "thin": _boxes_of(_lines_thin), "prov": _boxes_of(_lines_prov)}
	_border_cache = {}
	_border_mesh.build(_lines_prov, _lines_thin)
	_border_mesh.set_look(
		float(_zcfg.get("border_px", 1.4)),
		Color(0.15, 0.1, 0.07, float(_zcfg.get("border_alpha", 0.8))),
		_zcfg.get("border_dash_dot", [9.0, 4.0, 1.6, 4.0]),
		_zcfg.get("border_dash", [9.0, 5.0])
	)
	_sync_border_mesh()
	_realms = []
	var names: Dictionary = {}
	for r in regions:
		if str(r.get("holder_key", "")) != "":
			names[str(r.holder_key)] = str(r.get("holder_name", ""))
	var anchors: Dictionary = _compute_realm_anchors(holder, stats, W, H)
	for key in stats:
		var st: Dictionary = stats[key]
		var anc: Dictionary = anchors.get(key, {})
		var c_pos: Vector2 = anc.get("centre", Vector2(st.sx / st.n, st.sy / st.n) + Vector2(0.5, 0.5))
		var rname: String = str(names.get(key, key))
		var raw_up: String = rname.to_upper().strip_edges()
		var two_raw: PackedStringArray = _split_realm_lines(raw_up)
		var two_spaced := PackedStringArray()
		if two_raw.size() >= 2:
			for ln in two_raw:
				two_spaced.append(_space_letters(ln))
		_realms.append(
			{
				"key": key,
				"name": rname,
				"raw_upper": raw_up,
				"single_spaced": PackedStringArray([_space_letters(raw_up)]),
				"two_raw": two_raw,
				"two_spaced": two_spaced,
				"single_plain": PackedStringArray([raw_up]),
				"centre": c_pos,
				"width_tiles": float(anc.get("width_tiles", float(st.maxx - st.minx + 1))),
				"span_min_x": float(anc.get("span_min_x", float(st.minx))),
				"span_max_x": float(anc.get("span_max_x", float(st.maxx + 1))),
				"span_min_y": float(anc.get("span_min_y", c_pos.y - 24.0)),
				"span_max_y": float(anc.get("span_max_y", c_pos.y + 24.0))
			}
		)
	_regions_data_ver += 1
	_realm_layout_cache_key = ""
	_subregion_layout_cache_key = ""


## Computes landmass-interior label anchors for every Great Sect realm using a 2-pass Manhattan distance-to-boundary
## transform + horizontal & vertical interior run spans on a 2x-downsampled grid, so curved/multi-island realms
## (like Lạc Hà Tông and Phượng Minh Cung) anchor squarely inside their continental landmass and clamp cleanly within borders.
func _compute_realm_anchors(holder: Dictionary, stats: Dictionary, W: int, H: int) -> Dictionary:
	var out: Dictionary = {}
	if stats.is_empty() or W < 2 or H < 2:
		return out
	var key_to_id: Dictionary = {}
	var id_to_key: Array = [""]
	for k in stats:
		key_to_id[k] = id_to_key.size()
		id_to_key.append(k)
	var step: int = 2
	var gw: int = W / step
	var gh: int = H / step
	var n_cells: int = gw * gh
	var own := PackedInt32Array()
	own.resize(n_cells)
	for gy in gh:
		var row_off: int = gy * step * W
		var grow_off: int = gy * gw
		for gx in gw:
			var gid: int = _regn[row_off + gx * step]
			if gid > 0:
				var hk: String = str(holder.get(gid, ""))
				if hk != "":
					own[grow_off + gx] = int(key_to_id.get(hk, 0))
	var dist := PackedInt32Array()
	var run_l := PackedInt32Array()
	var run_r := PackedInt32Array()
	var run_u := PackedInt32Array()
	var run_d := PackedInt32Array()
	for arr in [dist, run_l, run_r, run_u, run_d]:
		arr.resize(n_cells)
	for gy in gh:
		var grow_off: int = gy * gw
		for gx in gw:
			var idx: int = grow_off + gx
			var oid: int = own[idx]
			if oid == 0:
				continue
			dist[idx] = (
				1
				if (
					gx == 0
					or gy == 0
					or gx == gw - 1
					or gy == gh - 1
					or own[idx - 1] != oid
					or own[idx + 1] != oid
					or own[idx - gw] != oid
					or own[idx + gw] != oid
				)
				else (mini(dist[idx - 1], dist[idx - gw]) + 1)
			)
			run_l[idx] = (run_l[idx - 1] + 1) if (gx > 0 and own[idx - 1] == oid) else 1
			run_u[idx] = (run_u[idx - gw] + 1) if (gy > 0 and own[idx - gw] == oid) else 1
		for gx in range(gw - 1, -1, -1):
			var idx: int = grow_off + gx
			var oid: int = own[idx]
			if oid != 0:
				run_r[idx] = (run_r[idx + 1] + 1) if (gx + 1 < gw and own[idx + 1] == oid) else 1
	for gy in range(gh - 1, -1, -1):
		var grow_off: int = gy * gw
		for gx in range(gw - 1, -1, -1):
			var idx: int = grow_off + gx
			var oid: int = own[idx]
			if oid == 0:
				continue
			run_d[idx] = (run_d[idx + gw] + 1) if (gy + 1 < gh and own[idx + gw] == oid) else 1
			if gy > 0 and gy < gh - 1 and gx > 0 and gx < gw - 1 and dist[idx] > 1:
				dist[idx] = mini(dist[idx], mini(dist[idx + 1], dist[idx + gw]) + 1)
	var best_score: Dictionary = {}
	var best_idx: Dictionary = {}
	for idx in n_cells:
		var oid: int = own[idx]
		if oid == 0:
			continue
		var k: String = id_to_key[oid]
		var rl: float = float(run_l[idx])
		var rr: float = float(run_r[idx])
		var score: float = float(dist[idx]) * 3.0 + minf(rl, rr) * 1.4 + minf(rl + rr - 1.0, 80.0) * 0.35
		if not best_score.has(k) or score > float(best_score[k]):
			best_score[k] = score
			best_idx[k] = idx
	for k in best_idx:
		var idx: int = int(best_idx[k])
		var gx: int = idx % gw
		var gy: int = idx / gw
		var smin_x: float = float((gx - (run_l[idx] - 1)) * step)
		var smax_x: float = float((gx + run_r[idx]) * step)
		out[k] = {
			"centre": Vector2(float(gx * step) + 0.5, float(gy * step) + 0.5),
			"width_tiles": maxf(8.0, smax_x - smin_x),
			"span_min_x": smin_x,
			"span_max_x": smax_x,
			"span_min_y": float((gy - (run_u[idx] - 1)) * step),
			"span_max_y": float((gy + run_d[idx]) * step)
		}
	return out


## Returns the baked tile anchor for Great Sect [param holder_key], or Vector2(-1, -1) if absent (for tests).
func realm_anchor(holder_key: String) -> Vector2:
	for realm in _realms:
		if str(realm.get("key", "")) == holder_key:
			return realm.centre
	return Vector2(-1.0, -1.0)


## Returns the grid region id at integer tile ([param x], [param y]), or 0 over sea / out of bounds.
func tile_region_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= _grid_size.x or y >= _grid_size.y or _regn.is_empty():
		return 0
	return _regn[y * _grid_size.x + x]


## Chains unit edges ([param ea], [param eb], [param bold] per edge) into lines that break where three regions meet,
## where the border kind changes, or at a loop's start: [{points: PackedVector2Array, bold}].
static func _chain_edges(ea: PackedVector2Array, eb: PackedVector2Array, bold: PackedByteArray) -> Array:
	var at: Dictionary = {}  # point -> edge indices
	for i in ea.size():
		for q in [ea[i], eb[i]]:
			if not at.has(q):
				at[q] = []
			at[q].append(i)
	var used := PackedByteArray()
	used.resize(ea.size())
	var out: Array = []
	var walk := func(start: Vector2, first: int) -> PackedVector2Array:
		var pts := PackedVector2Array([start])
		var e: int = first
		var cur: Vector2 = start
		while e >= 0:
			used[e] = 1
			cur = eb[e] if ea[e] == cur else ea[e]
			pts.append(cur)
			var nxt: int = -1
			var here: Array = at[cur]
			if here.size() == 2:  # continue only through a plain bend of the same kind
				for k in here:
					if used[k] == 0 and bold[k] == bold[e]:
						nxt = k
			e = nxt
		return pts
	# open lines first, from points that are not plain bends (junctions, ends, kind changes)
	for q in at:
		var here: Array = at[q]
		var plain: bool = here.size() == 2 and bold[here[0]] == bold[here[1]]
		if plain:
			continue
		for k in here:
			if used[k] == 0:
				out.append({"points": walk.call(q, k), "bold": bold[k] == 1})
	for k in ea.size():  # closed loops
		if used[k] == 0:
			out.append({"points": walk.call(ea[k], k), "bold": bold[k] == 1})
	return out


## The midpoints of a line's steps, its ends kept: a tile staircase becomes a straight diagonal.
static func _midpoints(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector2Array([pts[0]])
	for i in pts.size() - 1:
		out.append((pts[i] + pts[i + 1]) * 0.5)
	out.append(pts[pts.size() - 1])
	return out


## One pass of Chaikin corner cutting: each corner becomes two points a quarter in, the ends stay put.
static func _chaikin(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector2Array([pts[0]])
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if i > 0:
			out.append(a.lerp(b, 0.25))
		if i < pts.size() - 2:
			out.append(a.lerp(b, 0.75))
	out.append(pts[pts.size() - 1])
	return out


## The political map's tint colour of grid region [param grid_id] in the current palette (transparent when none), and
## the number of bold and thin border segments (for tests and the demo).
func politics_probe(grid_id: int) -> Dictionary:
	var c := Color(0, 0, 0, 0)
	if _tint != null:
		var img: Image = _tint.get_image()
		for i in _regn.size():
			if _regn[i] == grid_id:
				c = img.get_pixel(i % _grid_size.x, i / _grid_size.x)
				break
	return {
		"colour": c,
		"bold": _lines_bold.size(),
		"thin": _lines_thin.size(),
		"provinces": _lines_prov.size(),
		"realms": _realms.size()
	}


## The place art of the authored place [param continent_id] (its patch of the near map), or null.
func place_art(continent_id: int) -> Texture2D:
	var spr: Dictionary = _sprites.get(str(continent_id), {})
	return _sprite_texture(spr) if not spr.is_empty() else null


## Which layer leads now: "near" on the region side of the band, else "far" ("biome" with no painted layers).
func drawn_layer() -> String:
	if _far == null and _near == null:
		return "biome"
	if is_region_zoom():
		return "near" if _near != null else "far"
	return "far" if _far != null else "near"


const LABEL_CELL := 96.0  # px: the label-overlap grid's cell


static func _cells_of(box: Rect2) -> Array:
	var out: Array = []
	for cy in range(int(floor(box.position.y / LABEL_CELL)), int(floor(box.end.y / LABEL_CELL)) + 1):
		for cx in range(int(floor(box.position.x / LABEL_CELL)), int(floor(box.end.x / LABEL_CELL)) + 1):
			out.append(Vector2i(cx, cy))
	return out


## Whether [param box] overlaps a label box already in [param taken] (a grid of LABEL_CELL cells, so the check looks at
## the boxes nearby only, not every label drawn).
static func _box_taken(taken: Dictionary, box: Rect2) -> bool:
	for c in _cells_of(box):
		for r in taken.get(c, []):
			if (r as Rect2).intersects(box):
				return true
	return false


static func _take_box(taken: Dictionary, box: Rect2) -> void:
	for c in _cells_of(box):
		if not taken.has(c):
			taken[c] = []
		taken[c].append(box)


## The Names toggle (Z4): [param on] shows every village's name; off, a village is named only on hover.
func set_all_names(on: bool) -> void:
	if _all_names == on:
		queue_redraw()
		return
	_all_names = on
	_place_label_slot_mem.clear()
	_place_label_world_cache_key = ""
	_bubble_world_cache_key = ""
	_prov_name_layout_cache_key = ""
	_relayout()


## Scale (px/tile) at which place [param p] first reveals under anti-measles progressive LOD (0.0 when always visible).
func _place_reveal_px(p: Dictionary) -> float:
	var pid: String = str(p.get("id", ""))
	if pid == _destination_id or pid == _player_place:
		return 0.0
	var k: String = str(p.get("kind", ""))
	if k == "great_seat":
		return 0.0
	var near_px: float = float(_zcfg.get("near_from_px", 6.6))
	var gp_near: bool = false
	if _gp_by_place.has(pid):
		var gp: Dictionary = _gp_by_place[pid]
		if is_far_emblem_active(gp):
			return 0.0
		if int(gp.get("stage", 0)) >= 1 or str(gp.get("work_phase", "idle")) != "idle":
			gp_near = true
	var fit: float = _fit_px()
	var mid_px: float = fit * float(_zcfg.get("mid_places_from_fit", 1.35))
	var is_v2: bool = Dictionary(p.get("rec", {})).has("v2_slot")
	var thr: float
	if k in ["minor_seat", "sect_hall", "city"]:
		thr = mid_px
	elif k in ["town", "market"]:
		thr = minf(near_px, fit * float(_zcfg.get("towns_from_fit", 1.65)))
		if is_v2:
			thr = maxf(thr, float(_zcfg.get("v2_holdings_from_px", 8.0)))
	elif k == "village":
		thr = maxf(near_px, float(_zcfg.get("villages_from_px", 10.5)))
		if is_v2:
			thr = maxf(thr, float(_zcfg.get("v2_holdings_from_px", 8.0)))
	elif k == "mine":
		thr = maxf(near_px, float(_zcfg.get("mines_from_px", 10.5)))
		if is_v2:
			thr = maxf(thr, float(_zcfg.get("v2_holdings_from_px", 8.0)))
	else:
		thr = maxf(
			near_px, float(_zcfg.get("v2_places_from_px", 14.0)) if is_v2 else float(_zcfg.get("landmarks_from_px", 8.0))
		)
	return minf(thr, near_px) if gp_near else thr


## Smooth 0..1 reveal opacity for place [param p] over 0.45 px/tile above its LOD threshold so newly revealed tiers
## gently fade in instead of snapping on while reaching full crisp legibility quickly.
func _place_fade_alpha(p: Dictionary, sc: float) -> float:
	var thr: float = _place_reveal_px(p)
	if thr <= 0.0:
		return 1.0
	if sc < thr:
		return 0.0
	return smoothstep(thr, thr + 0.45, sc)


## Zoom-progressive visibility for place [param p] at [param sc] px per tile (anti-measles LOD, data-driven from
## greybox.map_zoom). Always visible: player's current place, active destination, and great_seat (the 7 Great Sects).
## Continent fit (sc < fit * mid_places_from_fit): hides all other places. Mid zoom reveals minor_seat, sect_hall,
## city, then town/market. Near zoom reveals mine, landmarks, and villages progressively.
func _place_hidden_at(p: Dictionary, sc: float) -> bool:
	var thr: float = _place_reveal_px(p)
	return thr > 0.0 and sc < thr


## Whether place [param p] is hidden at the current zoom (for callers and tests).
func is_place_hidden(p: Dictionary) -> bool:
	return _place_hidden_at(p, tile_scale())


## Kept as a compatibility alias for _place_hidden_at.
func _v2_hidden_at(p: Dictionary, sc: float) -> bool:
	return _place_hidden_at(p, sc)


func _place_at(pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = maxf(_place_radius * 2.5, 8.0)
	var direct_hit: bool = false
	var sc: float = tile_scale()
	var w: float = near_weight()
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	for p in _places:
		if _place_hidden_at(p, sc):
			continue  # not drawn this far out (_draw), so not hit either
		var d: float = minf(tile_to_local(p.tile).distance_to(pos), _marker_at(p).distance_to(pos))
		var pid: String = str(p.get("id", ""))
		var full_side: float = _place_symbol_side(p)
		var side: float = 0.0
		if w >= 0.5 and _gp_by_place.has(pid):
			var gp_vis: Dictionary = near_gp_visual_for(pid, sc)
			if bool(gp_vis.get("active", false)):
				side = float(gp_vis.get("side", GP_NEAR_COMPLETED_MIN_PX))
		if side <= 0.0:
			if str(p.get("kind", "")) == "great_seat" and full_side > 0.0:
				side = lerpf(far_seat_px, full_side, w)
			elif w >= 0.5:
				side = full_side
		if side > 0.0:  # anywhere on a symbol counts as on the place
			var r := Rect2(_marker_at(p) - Vector2(side * 0.46, side * 0.90), Vector2(side * 0.92, side * 0.92))
			if r.has_point(pos):
				d = 0.0
				direct_hit = true
		if d < best_d:
			best_d = d
			best = p
	if not direct_hit and w >= 0.5 and not _places.is_empty():
		var hit_label: Dictionary = _place_at_nameplate(pos, sc, w)
		if not hit_label.is_empty():
			return hit_label
	return best


func _place_at_nameplate(pos: Vector2, sc: float, w: float) -> Dictionary:
	var lbl_w: float = smoothstep(0.48, 0.72, w)
	if lbl_w <= 0.01:
		return {}
	var use_font: Font = get_theme_default_font()
	var world_labels: Array = _ensure_place_label_world_layout(use_font)
	var has_vp: bool = size.x > LABEL_EDGE_MARGIN * 2.0 and size.y > LABEL_EDGE_MARGIN * 2.0
	var vp_bounds := Rect2(
		Vector2(LABEL_EDGE_MARGIN, LABEL_EDGE_MARGIN),
		Vector2(maxf(0.0, size.x - LABEL_EDGE_MARGIN * 2.0), maxf(0.0, size.y - LABEL_EDGE_MARGIN * 2.0))
	)
	var hud_exclusions: Array[Rect2] = _label_exclusion_rects()
	var snap: bool = not is_moving()
	var hover_seen: bool = false
	for pl in world_labels:
		var at: Vector2 = _marker_at(pl.p)
		var raw_pos: Vector2 = at + (pl.off as Vector2)
		if snap:
			raw_pos = Vector2(round(raw_pos.x), round(raw_pos.y))
		var box := Rect2(raw_pos, pl.bsz)
		if (has_vp and not vp_bounds.encloses(box)) or _intersects_any(hud_exclusions, box):
			continue
		var pid: String = str(pl.id)
		var is_hov: bool = pid == _hover_id
		if is_hov:
			hover_seen = true
		var l_tier: float = 1.0 if is_hov else _place_fade_alpha(pl.p, sc)
		if lbl_w * l_tier <= 0.01:
			continue
		if box.has_point(pos):
			return _place_by_id.get(pid, {}) as Dictionary
	if _hover_id != "" and not hover_seen:
		var hp: Dictionary = _place_by_id.get(_hover_id, {}) as Dictionary
		if not hp.is_empty() and not _place_hidden_at(hp, sc):
			var hov_info: Dictionary = _hover_overlay_label(hp, use_font, snap)
			var hbox: Rect2 = hov_info.box
			if (not has_vp or vp_bounds.encloses(hbox)) and not _intersects_any(hud_exclusions, hbox):
				if hbox.has_point(pos):
					return hp
	return {}


## The grid region under local [param pos] (0 for sea or off the map).
## The province at local position [param pos] (0 over water, off the map, or with no index loaded).
func province_at(pos: Vector2) -> int:
	var t: Vector2 = local_to_tile(pos)
	var x: int = int(floor(t.x))
	var y: int = int(floor(t.y))
	if _prov_ids.is_empty() or x < 0 or y < 0 or x >= _grid_size.x or y >= _grid_size.y:
		return 0
	return _prov_ids.decode_u16((y * _grid_size.x + x) * 2)


## A province map mode (design/ux/province-panel.md, open question 4; EU's development and trade-goods modes): each
## province tinted with [param colours] (province id -> Color); an empty dictionary turns the mode off and brings the
## political tint back. Needs the tile index.
func set_province_colours(colours: Dictionary, mode: String = MODE_TERRAIN) -> void:
	var norm_mode: String = MODE_TERRAIN if mode == "terrain" else mode
	if not is_grand_sim_lens(norm_mode):
		_clear_grand_sim_lens_cache()
	if not is_strategic_lens(norm_mode):
		_lens_markers.clear()
		_lens_meta_by_prov.clear()
		_lens_trade_links.clear()
		_lens_prov_borders.clear()
	if colours.is_empty() or _prov_ids.is_empty():
		_prov_tint = null
		_province_mode = norm_mode if is_strategic_lens(norm_mode) else MODE_TERRAIN
		_clear_province_goods()
		_hover_region = 0
		_sync_lens_terrain_emphasis()
		_rebuild_strategic_overlays()
		_sync_alive_strategic_overlays()
		queue_redraw()
		return
	_province_mode = norm_mode
	if norm_mode != MODE_GOODS:
		_clear_province_goods()
	_hover_region = 0
	var w: int = _grid_size.x
	var h: int = _grid_size.y
	var data := PackedByteArray()
	data.resize(w * h * 4)
	for i in w * h:
		var id: int = _prov_ids.decode_u16(i * 2)
		if id > 0 and colours.has(id):
			var c: Color = colours[id]
			data[i * 4] = c.r8
			data[i * 4 + 1] = c.g8
			data[i * 4 + 2] = c.b8
			data[i * 4 + 3] = c.a8
	_prov_tint = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data))
	_sync_lens_terrain_emphasis()
	_rebuild_strategic_overlays()
	_sync_alive_strategic_overlays()
	queue_redraw()


## Switches the map to a strategic lens ([constant MODE_DIPLO_WAR], [constant MODE_MARKET_AUCTIONS],
## [constant MODE_QI_DANGER], Grand-Sim v2 lenses [constant MODE_SECT_REALMS] / [constant MODE_LIVE_DRAMAS] /
## [constant MODE_TITANS_RELICS] / [constant MODE_LEGACY_RUINS], or [constant MODE_TERRAIN] / `"terrain"` to clear)
## with subtle province tint [param colours], ring/callout [param markers], per-province hover
## [param meta_by_province], optional dashed trade/severed [param trade_links], and optional per-province
## accent/danger [param prov_borders].
func set_strategic_lens(
	mode: String,
	colours: Dictionary = {},
	markers: Array = [],
	meta_by_province: Dictionary = {},
	trade_links: Array = [],
	prov_borders: Dictionary = {}
) -> void:
	var norm_mode: String = MODE_TERRAIN if mode == "terrain" else mode
	if norm_mode == MODE_TERRAIN or not is_strategic_lens(norm_mode):
		_clear_grand_sim_lens_cache()
		_lens_markers.clear()
		_lens_meta_by_prov.clear()
		_lens_trade_links.clear()
		_lens_prov_borders.clear()
		set_province_colours(colours, norm_mode)
		return
	if is_grand_sim_lens(norm_mode) and colours.is_empty() and markers.is_empty() and meta_by_province.is_empty():
		if _province_mode == norm_mode and not _gsl_dto.is_empty():
			queue_redraw()
			return
		set_strategic_lens_data(norm_mode, _gsl_dto if str(_gsl_dto.get("lens_id", "")) == norm_mode else {})
		return
	_clear_grand_sim_lens_cache()
	_lens_markers = markers.duplicate(true)
	_lens_meta_by_prov = meta_by_province.duplicate(true)
	_lens_trade_links = trade_links.duplicate(true)
	_lens_prov_borders = prov_borders.duplicate(true)
	set_province_colours(colours, norm_mode)


## Consumes a read-only `GameQuery.map_lens_data(s, lens_id)` DTO (`ADR-0006`) for the 4 Grand-Sim v2
## strategic lenses (`sect_realms`, `live_dramas`, `titans_relics`, `legacy_ruins`), or clears back to
## default terrain when [param lens_id] is `"terrain"` or `""`.
## Precomputes and caches all province/region tints and flat packed pin draw buffers so `_draw()` makes
## zero per-frame allocations.
func set_strategic_lens_data(lens_id: String, dto: Dictionary = {}) -> void:
	var clean_id: String = lens_id.strip_edges().to_lower()
	if clean_id == "" or clean_id == "terrain":
		_clear_grand_sim_lens_cache()
		_lens_markers.clear()
		_lens_meta_by_prov.clear()
		_lens_trade_links.clear()
		_lens_prov_borders.clear()
		_prov_tint = null
		_province_mode = MODE_TERRAIN
		_clear_province_goods()
		_hover_region = 0
		queue_redraw()
		return
	if not is_grand_sim_lens(clean_id):
		set_strategic_lens(clean_id)
		return
	_lens_markers.clear()
	_lens_trade_links.clear()
	_lens_prov_borders.clear()
	_lens_meta_by_prov.clear()
	_clear_province_goods()
	_province_mode = clean_id
	_gsl_dto = dto.duplicate(true)
	if str(_gsl_dto.get("lens_id", "")) == "":
		_gsl_dto["lens_id"] = clean_id
	var dto_seed: String = str(_gsl_dto.get("world_seed", "")).strip_edges()
	if dto_seed != "":
		set_world_seed(dto_seed)
	_rebuild_grand_sim_lens_cache()
	queue_redraw()


func _clear_grand_sim_lens_cache() -> void:
	_gsl_dto.clear()
	_gsl_tile.clear()
	_gsl_has_tile.clear()
	_gsl_fill.clear()
	_gsl_ring.clear()
	_gsl_accent.clear()
	_gsl_radius.clear()
	_gsl_pulse.clear()
	_gsl_style.clear()
	_gsl_tex.clear()
	_gsl_badge.clear()
	_gsl_pins.clear()
	_gsl_sect_colours.clear()
	_gsl_final_legend.clear()
	_hover_lens_pin_idx = -1
	_gsl_has_pulsing_pins = false
	_gsl_pulse_phase = 0.0
	_gsl_pulse_accum = 0.0


static func _gsl_icon(res_path: String) -> Texture2D:
	if _gsl_icon_cache.has(res_path):
		return _gsl_icon_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if res_path != "" and ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	_gsl_icon_cache[res_path] = tex
	return tex


func _gsl_l10n(record_id: String, fallback: String) -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data(_GSL_L10N_DOMAIN, record_id, "name")
		if hit != "":
			return hit
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			return l.pseudo_transform(fallback)
	return fallback


func _rebuild_grand_sim_lens_cache() -> void:
	var lens_id: String = _province_mode
	_gsl_tile.clear()
	_gsl_has_tile.clear()
	_gsl_fill.clear()
	_gsl_ring.clear()
	_gsl_accent.clear()
	_gsl_radius.clear()
	_gsl_pulse.clear()
	_gsl_style.clear()
	_gsl_tex.clear()
	_gsl_badge.clear()
	_gsl_pins.clear()
	_gsl_sect_colours.clear()
	_gsl_final_legend.clear()
	_hover_lens_pin_idx = -1
	_gsl_has_pulsing_pins = false
	_lens_meta_by_prov.clear()

	var raw_places_v: Variant = _gsl_dto.get("places", {})
	var places_map: Dictionary = raw_places_v as Dictionary if raw_places_v is Dictionary else {}
	if places_map.is_empty():
		var empty_leg_v: Variant = _gsl_dto.get("legend", [])
		_gsl_final_legend = (empty_leg_v as Array).duplicate(true) if empty_leg_v is Array else []
		_prov_tint = null
		return

	var cb_on: bool = is_colourblind()
	var prov_colours: Dictionary = {}  # prov_id -> Color
	var prov_scores: Dictionary = {}  # prov_id -> float
	var prov_sect: Dictionary = {}  # prov_id -> sect_id (sect_realms)
	var region_colours: Dictionary = {}  # region_grid_id -> Color
	var region_scores: Dictionary = {}  # region_grid_id -> float
	var region_sect: Dictionary = {}  # region_grid_id -> sect_id (sect_realms)
	var sect_scores: Dictionary = {}  # sect_id -> max score (sect_realms)
	var sect_tiles: Dictionary = {}  # sect_id -> Vector2 centroid accum (sect_realms)
	var sorted_pids: Array[String] = []
	for raw_pid in places_map.keys():
		sorted_pids.append(str(raw_pid))
	sorted_pids.sort()

	var gw: int = _grid_size.x
	var gh: int = _grid_size.y
	var raw_pins: Array[Dictionary] = []

	for pid in sorted_pids:
		var ev: Variant = places_map[pid]
		if not (ev is Dictionary):
			continue
		var entry: Dictionary = ev as Dictionary
		var tint_v: Variant = entry.get("tint", Color("#C9A25A"))
		var tint_c: Color = tint_v as Color if tint_v is Color else Color.from_string(str(tint_v), Color("#C9A25A"))
		var score: float = clampf(float(entry.get("score", 0.5)), 0.0, 1.0)
		var pin_kind: String = str(entry.get("pin_kind", "")).strip_edges()
		var ref_id: String = str(entry.get("ref_id", "")).strip_edges()
		var lbl: String = str(entry.get("label", "")).strip_edges()
		var cnt: int = maxi(1, int(entry.get("count", 1)))

		var has_tile: bool = false
		var tile_v2 := Vector2(-1.0, -1.0)
		var place_rec: Dictionary = {}
		var place_name: String = pid
		if _place_by_id.has(pid):
			var p_dict: Dictionary = _place_by_id[pid] as Dictionary
			place_name = str(p_dict.get("name", pid))
			var pv_rec: Variant = p_dict.get("rec", null)
			if pv_rec is Dictionary:
				place_rec = pv_rec as Dictionary
			var pt_v: Variant = p_dict.get("tile", null)
			if pt_v is Vector2i:
				tile_v2 = Vector2(pt_v as Vector2i) + Vector2(0.5, 0.5)
				has_tile = true
			elif pt_v is Vector2:
				tile_v2 = pt_v as Vector2
				has_tile = true
		elif entry.has("tile"):
			var ct: Vector2 = _coerce_tile_vec2(entry.get("tile"))
			if ct.x >= 0.0 and ct.y >= 0.0:
				tile_v2 = ct
				has_tile = true

		# Project tint onto province and (for sect_realms) region for contiguous territory shading.
		var prov_id: int = 0
		if has_tile and gw > 0 and gh > 0:
			var tx: int = clampi(int(floor(tile_v2.x)), 0, gw - 1)
			var ty: int = clampi(int(floor(tile_v2.y)), 0, gh - 1)
			prov_id = _prov_id_at(tx, ty)
			if prov_id > 0:
				var prev_sc: float = float(prov_scores.get(prov_id, -1.0))
				if score >= prev_sc:
					prov_scores[prov_id] = score
					prov_colours[prov_id] = Color(tint_c.r, tint_c.g, tint_c.b, 1.0)
					if lens_id == MODE_SECT_REALMS and ref_id != "":
						prov_sect[prov_id] = ref_id
				if not _lens_meta_by_prov.has(prov_id) or score >= prev_sc:
					var kind_label: String = _gsl_pin_kind_label(pin_kind, str(place_rec.get("status", "")), tint_c)
					var lines_arr: Array[String] = []
					if lbl != "":
						lines_arr.append(lbl)
					if kind_label != "":
						lines_arr.append(kind_label)
					_lens_meta_by_prov[prov_id] = {
						"title": str(_prov_name_by_id.get(prov_id, place_name)),
						"fact": kind_label,
						"lines": lines_arr,
					}
			if lens_id == MODE_SECT_REALMS and not _regn.is_empty():
				var reg_id: int = _regn[ty * gw + tx]
				if reg_id > 0:
					var prev_rsc: float = float(region_scores.get(reg_id, -1.0))
					if score >= prev_rsc:
						region_scores[reg_id] = score
						region_colours[reg_id] = Color(tint_c.r, tint_c.g, tint_c.b, 1.0)
						if ref_id != "":
							region_sect[reg_id] = ref_id
			if lens_id == MODE_SECT_REALMS and ref_id != "":
				sect_scores[ref_id] = maxf(float(sect_scores.get(ref_id, 0.0)), score)
				if not sect_tiles.has(ref_id):
					sect_tiles[ref_id] = [tile_v2.x, tile_v2.y, 1.0]
				else:
					var st_arr: Array = sect_tiles[ref_id] as Array
					st_arr[0] = float(st_arr[0]) + tile_v2.x
					st_arr[1] = float(st_arr[1]) + tile_v2.y
					st_arr[2] = float(st_arr[2]) + 1.0

		if pin_kind == "":
			continue

		var status_s: String = str(entry.get("status", place_rec.get("status", ""))).strip_edges().to_lower()
		if lens_id == MODE_LEGACY_RUINS and (pin_kind == "ruin" or pin_kind == "scarred_landmark"):
			if status_s == "":
				status_s = (
					"scarred_landmark"
					if (
						pin_kind == "scarred_landmark"
						or tint_c.is_equal_approx(Color("#8E6B3E"))
						or tint_c.is_equal_approx(Color("#F0E442"))
						or tint_c.is_equal_approx(Color("#6B4C2A"))
					)
					else "ruined"
				)

		raw_pins.append({
			"lens_id": lens_id,
			"place_id": pid,
			"place_name": place_name,
			"pin_kind": pin_kind,
			"ref_id": ref_id,
			"label": lbl,
			"score": score,
			"count": cnt,
			"status": status_s,
			"tint": tint_c,
			"tile_v2": tile_v2,
			"has_tile": has_tile,
			"prov_id": prov_id,
			"priority": _gsl_pin_cluster_priority(lens_id, pin_kind, status_s, score),
		})

	# Graph-colour sect realms with maximally separated cartographic hues, guaranteeing strictly
	# unique colours across ALL up-to-9 Great Sects / named realms, and sync legend swatches 1:1.
	if lens_id == MODE_SECT_REALMS and not sect_scores.is_empty():
		var max_named_unique: int = _SECT_REALM_CARTO_PALETTE.size() + _SECT_REALM_EXT_PALETTE.size()
		var named_order: Array[String] = []
		var named_seen: Dictionary = {}
		var leg_pre_v: Variant = _gsl_dto.get("legend", null)
		# Pass 1: Great Powers (#1..#6) strictly first in legend rank order
		if leg_pre_v is Array:
			for leg_pre_e in leg_pre_v as Array:
				if not (leg_pre_e is Dictionary):
					continue
				var lpd: Dictionary = leg_pre_e as Dictionary
				var lpsid: String = str(lpd.get("id", "")).strip_edges()
				var lpk: String = str(lpd.get("pin_kind", "")).strip_edges()
				if lpsid != "" and lpsid != "sect_realms" and not named_seen.has(lpsid) and lpk == "great_power":
					named_seen[lpsid] = true
					named_order.append(lpsid)
					if not sect_scores.has(lpsid):
						sect_scores[lpsid] = maxf(0.1, float(max_named_unique + 1 - named_order.size()) / float(max_named_unique))
		for rp_gp in raw_pins:
			if str(rp_gp.get("pin_kind", "")) == "great_power":
				var gsid_p: String = str(rp_gp.get("ref_id", "")).strip_edges()
				if gsid_p != "" and not named_seen.has(gsid_p):
					named_seen[gsid_p] = true
					named_order.append(gsid_p)
		# Pass 2: Remaining named realms (#7..#9) from legend & sect_seat pins
		if leg_pre_v is Array:
			for leg_pre_e2 in leg_pre_v as Array:
				if named_order.size() >= max_named_unique:
					break
				if not (leg_pre_e2 is Dictionary):
					continue
				var lpd2: Dictionary = leg_pre_e2 as Dictionary
				var lpsid2: String = str(lpd2.get("id", "")).strip_edges()
				if lpsid2 != "" and lpsid2 != "sect_realms" and not named_seen.has(lpsid2):
					named_seen[lpsid2] = true
					named_order.append(lpsid2)
					if not sect_scores.has(lpsid2):
						sect_scores[lpsid2] = maxf(0.08, float(max_named_unique + 1 - named_order.size()) / float(max_named_unique))
		for rp_seat in raw_pins:
			if named_order.size() >= max_named_unique: break
			if str(rp_seat.get("pin_kind", "")) != "sect_seat": continue
			var seat_sid: String = str(rp_seat.get("ref_id", "")).strip_edges()
			if seat_sid != "" and not named_seen.has(seat_sid): named_seen[seat_sid] = true; named_order.append(seat_sid)
		for rm_e in _realms:
			if named_order.size() >= max_named_unique: break
			var rm_sid: String = str(rm_e.get("key", "")).strip_edges()
			if rm_sid != "" and not named_seen.has(rm_sid): named_seen[rm_sid] = true; named_order.append(rm_sid)
			if rm_sid != "" and not sect_scores.has(rm_sid): sect_scores[rm_sid] = 0.05
		_gsl_sect_colours = _assign_distinct_sect_realm_colours(
			sect_scores, prov_sect, region_sect, sect_tiles, cb_on, named_order
		)
		var minor_tint: Color = _SECT_REALM_MINOR_COLOR_CB if cb_on else _SECT_REALM_MINOR_COLOR
		var has_minor_territory: bool = false
		for pv_id in prov_sect:
			var psid: String = str(prov_sect[pv_id])
			if _gsl_sect_colours.has(psid):
				var pcol: Color = _gsl_sect_colours[psid] as Color
				prov_colours[pv_id] = pcol
				if pcol.is_equal_approx(minor_tint) and not named_seen.has(psid):
					has_minor_territory = true
		for rg_id in region_sect:
			var rsid: String = str(region_sect[rg_id])
			if _gsl_sect_colours.has(rsid):
				var rcol: Color = _gsl_sect_colours[rsid] as Color
				region_colours[rg_id] = rcol
				if rcol.is_equal_approx(minor_tint) and not named_seen.has(rsid):
					has_minor_territory = true
		for rp in raw_pins:
			var rpsid: String = str(rp.get("ref_id", ""))
			if _gsl_sect_colours.has(rpsid):
				rp["tint"] = _gsl_sect_colours[rpsid]
		var leg_v: Variant = _gsl_dto.get("legend", null)
		var has_minor_leg_entry: bool = false
		var present_leg_ids: Dictionary = {}
		var present_leg_names: Dictionary = {}
		if leg_v is Array:
			var leg_arr: Array = leg_v as Array
			for leg_e in leg_arr:
				if leg_e is Dictionary:
					var ld: Dictionary = leg_e as Dictionary
					var lsid: String = str(ld.get("id", "")).strip_edges()
					if lsid == "minor_sects":
						has_minor_leg_entry = true
					elif lsid != "":
						present_leg_ids[lsid] = true
					var lnm: String = str(ld.get("label", "")).strip_edges()
					if lnm.begins_with("#"):
						var sp_i: int = lnm.find(" ")
						if sp_i >= 0:
							lnm = lnm.substr(sp_i + 1).strip_edges()
					if lnm != "":
						present_leg_names[lnm.to_upper()] = true
					if _gsl_sect_colours.has(lsid):
						ld["color"] = _gsl_sect_colours[lsid]
						ld["cb_color"] = _gsl_sect_colours[lsid]
			# Ensure every large realm labelled on the map in Sect Realms lens appears in the legend (up to 13 named + Minor Sects).
			if not _realms.is_empty():
				var extra_realms: Array[Dictionary] = []
				for r_item in _realms:
					var rk: String = str(r_item.get("key", "")).strip_edges()
					var rnm: String = str(r_item.get("name", "")).strip_edges()
					if rk == "" or rnm == "":
						continue
					if present_leg_ids.has(rk) or present_leg_names.has(rnm.to_upper()):
						continue
					extra_realms.append({"id": rk, "name": rnm, "w": float(r_item.get("width_tiles", 0.0))})
				extra_realms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					if not is_equal_approx(float(a["w"]), float(b["w"])):
						return float(a["w"]) > float(b["w"])
					return str(a["id"]) < str(b["id"])
				)
				for er in extra_realms:
					if present_leg_ids.size() >= 13:
						break
					var er_id: String = str(er["id"])
					var er_nm: String = str(er["name"])
					var er_col: Color = (
						_gsl_sect_colours[er_id] as Color
						if _gsl_sect_colours.has(er_id)
						else minor_tint
					)
					present_leg_ids[er_id] = true
					present_leg_names[er_nm.to_upper()] = true
					leg_arr.append({
						"id": er_id,
						"label": er_nm,
						"label_key": "ui.map_lens.legend.sect_territory",
						"color": er_col,
						"cb_color": er_col,
						"pin_kind": "sect_seat",
					})
			if has_minor_territory and not has_minor_leg_entry:
				var is_vi_minor: bool = (
					_loc().active_locale().strip_edges().to_lower().begins_with("vi")
					if loc != null
					else TranslationServer.get_locale().strip_edges().to_lower().begins_with("vi")
				)
				leg_arr.append({
					"id": "minor_sects",
					"label": "Tiểu Tông Môn" if is_vi_minor else "Minor Sects",
					"label_key": "ui.map_lens.legend.minor_sects",
					"color": minor_tint,
					"cb_color": minor_tint,
					"pin_kind": "minor_sects",
				})
		_gsl_legend_sect_ids = present_leg_ids
		_gsl_legend_sect_names = present_leg_names
	else:
		_gsl_legend_sect_ids = {}
		_gsl_legend_sect_names = {}

	# Snapshot the final post-graph-coloured legend so HUD legend swatches match territories 1:1.
	var final_leg_v: Variant = _gsl_dto.get("legend", [])
	_gsl_final_legend = (final_leg_v as Array).duplicate(true) if final_leg_v is Array else []

	var final_pins: Array[Dictionary] = _cluster_grand_sim_pins(lens_id, raw_pins)
	var avoid_realm_labels: bool = lens_id in [MODE_TITANS_RELICS, MODE_LIVE_DRAMAS, MODE_LEGACY_RUINS]
	var realm_label_boxes: Array[Rect2] = []
	if avoid_realm_labels:
		realm_label_boxes = _gsl_realm_label_tile_boxes()
	for fp in final_pins:
		var fp_kind: String = str(fp["pin_kind"])
		var fp_status: String = str(fp["status"])
		var fp_tint: Color = fp["tint"] as Color
		var fp_score: float = float(fp["score"])
		var fp_lbl: String = str(fp["label"])
		var fp_cnt: int = maxi(1, int(fp["count"]))
		var fp_has_tile: bool = bool(fp["has_tile"])
		var fp_tile_v2: Vector2 = fp["tile_v2"] as Vector2
		if fp_has_tile and avoid_realm_labels and not realm_label_boxes.is_empty():
			fp_tile_v2 = _nudge_pin_clear_of_realm_labels(fp_tile_v2, realm_label_boxes)
		var cluster_members: Array = Array(fp.get("cluster_members", []))
		var spec: Dictionary = _gsl_pin_visual_spec(
			lens_id, fp_kind, fp_status, fp_tint, fp_score, fp_lbl, fp_cnt, cb_on
		)
		var badge_str: String = str(spec["badge"])
		if cluster_members.size() > 1 or (lens_id != MODE_SECT_REALMS and fp_cnt > 1):
			badge_str = "+%d" % maxi(1, fp_cnt - 1)
		_gsl_tile.append(fp_tile_v2)
		_gsl_has_tile.append(1 if fp_has_tile else 0)
		_gsl_fill.append(spec["fill"] as Color)
		_gsl_ring.append(spec["ring"] as Color)
		_gsl_accent.append(spec["accent"] as Color)
		_gsl_radius.append(float(spec["radius"]))
		var does_pulse: bool = bool(spec["pulse"])
		_gsl_pulse.append(1 if does_pulse else 0)
		if does_pulse:
			_gsl_has_pulsing_pins = true
		_gsl_style.append(int(spec["style"]))
		_gsl_tex.append(_gsl_icon(str(spec["icon"])))
		_gsl_badge.append(badge_str)
		_gsl_pins.append({
			"lens_id": lens_id,
			"place_id": str(fp["place_id"]),
			"place_name": str(fp["place_name"]),
			"pin_kind": fp_kind,
			"ref_id": str(fp["ref_id"]),
			"label": fp_lbl,
			"score": fp_score,
			"count": fp_cnt,
			"cluster_size": fp_cnt,
			"clustered_places": maxi(1, cluster_members.size()),
			"cluster_members": cluster_members,
			"badge": badge_str,
			"status": fp_status,
			"tile": Vector2i(int(floor(fp_tile_v2.x)), int(floor(fp_tile_v2.y))) if fp_has_tile else Vector2i(-1, -1),
			"has_tile": fp_has_tile,
		})

	# For sect_realms, fill sibling wilderness provinces sharing the same region so political territory shading is contiguous.
	if lens_id == MODE_SECT_REALMS and not region_colours.is_empty() and not _prov_region.is_empty():
		for pid_k in _prov_region:
			var prov_i: int = int(pid_k)
			if prov_i > 0 and not prov_colours.has(prov_i):
				var reg_i: int = int(_prov_region[pid_k])
				if region_colours.has(reg_i):
					prov_colours[prov_i] = region_colours[reg_i]

	_bake_grand_sim_tint(prov_colours, region_colours)

	if _gsl_has_pulsing_pins and not is_reduced_motion_active():
		set_process(true)
	else:
		_gsl_pulse_phase = 0.0
		_gsl_pulse_accum = 0.0


static func _stable_sect_palette_slot(sect_id: String, palette_size: int) -> int:
	if palette_size <= 0:
		return 0
	var h: int = 2166136261
	var raw: PackedByteArray = sect_id.to_utf8_buffer()
	for b in raw:
		h = int((h ^ int(b)) * 16777619) & 0x7FFFFFFF
	return int(h % palette_size)


func _gsl_realm_label_tile_boxes() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	if _realms.is_empty() or _grid_size.x <= 0 or _grid_size.y <= 0:
		return boxes
	var sc: float = maxf(tile_scale(), _fit_px())
	if sc > 0.05 and _region_font != null:
		var plans: Array = _ensure_realm_world_layout(_region_font)
		for plan in plans:
			var wb: Rect2 = plan.world_box
			var tb := Rect2(wb.position / sc, wb.size / sc).grow_individual(4.0, 5.5, 4.0, 5.5)
			boxes.append(tb)
	if boxes.is_empty():
		for realm in _realms:
			var c_t: Vector2 = realm.centre
			var half_w: float = clampf(float(realm.get("width_tiles", 36.0)) * 0.35, 14.0, 28.0)
			boxes.append(Rect2(c_t.x - half_w, c_t.y - 9.0, half_w * 2.0, 18.0))
	return boxes


func _nudge_pin_clear_of_realm_labels(tile_v2: Vector2, label_boxes: Array[Rect2]) -> Vector2:
	var out: Vector2 = tile_v2
	var max_y: float = maxf(8.0, float(_grid_size.y) - 8.0)
	for box in label_boxes:
		if not box.has_point(out):
			continue
		var above_y: float = box.position.y - 3.5
		var below_y: float = box.end.y + 3.5
		var can_above: bool = above_y >= 8.0
		var can_below: bool = below_y <= max_y
		if can_above and can_below:
			out.y = above_y if absf(out.y - above_y) <= absf(below_y - out.y) else below_y
		elif can_below:
			out.y = below_y
		elif can_above:
			out.y = above_y
	return out


## Computes perceptual CIE76 ΔE colour distance between two sRGB colours (via linear RGB → XYZ → CIELAB).
static func perceptual_delta_e(a: Color, b: Color) -> float:
	var la: Vector3 = _rgb_to_lab(a)
	var lb: Vector3 = _rgb_to_lab(b)
	return la.distance_to(lb)


## Simulates dichromatic colour-vision deficiency (`"deuteranopia"` or `"protanopia"`, Vienot 1999
## linear-RGB projection) for automated contrast validation.
static func simulate_cvd(col: Color, mode: String) -> Color:
	var lr: float = _srgb_to_linear(clampf(col.r, 0.0, 1.0))
	var lg: float = _srgb_to_linear(clampf(col.g, 0.0, 1.0))
	var lb: float = _srgb_to_linear(clampf(col.b, 0.0, 1.0))
	var sr: float
	var sg: float
	var sb: float
	if mode.strip_edges().to_lower().begins_with("prot"):
		sr = 0.11238 * lr + 0.88762 * lg
		sg = 0.11238 * lr + 0.88762 * lg
		sb = 0.00401 * lr - 0.00401 * lg + lb
	else:
		sr = 0.29031 * lr + 0.70969 * lg
		sg = 0.29031 * lr + 0.70969 * lg
		sb = -0.02197 * lr + 0.02197 * lg + lb
	return Color(_linear_to_srgb(sr), _linear_to_srgb(sg), _linear_to_srgb(sb), col.a)


static func _linear_to_srgb(c: float) -> float:
	var v: float = clampf(c, 0.0, 1.0)
	return 12.92 * v if v <= 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055


static func _srgb_to_linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


static func _xyz_f(t: float) -> float:
	return pow(t, 1.0 / 3.0) if t > 0.008856 else (7.787 * t + 16.0 / 116.0)


static func _rgb_to_lab(col: Color) -> Vector3:
	var r: float = _srgb_to_linear(clampf(col.r, 0.0, 1.0))
	var g: float = _srgb_to_linear(clampf(col.g, 0.0, 1.0))
	var b: float = _srgb_to_linear(clampf(col.b, 0.0, 1.0))
	var x: float = (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
	var y: float = (0.2126729 * r + 0.7151522 * g + 0.0721750 * b) / 1.00000
	var z: float = (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883
	var fx: float = _xyz_f(x)
	var fy: float = _xyz_f(y)
	var fz: float = _xyz_f(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


static func _sect_id_numeric_less(a: String, b: String) -> bool:
	var pa: int = -1
	var pb: int = -1
	var da: String = ""
	var db: String = ""
	for i in range(a.length() - 1, -1, -1):
		var ch: String = a[i]
		if ch >= "0" and ch <= "9":
			da = ch + da
		else:
			break
	for i in range(b.length() - 1, -1, -1):
		var ch: String = b[i]
		if ch >= "0" and ch <= "9":
			db = ch + db
		else:
			break
	if da != "" and db != "":
		var pre_a: String = a.substr(0, a.length() - da.length())
		var pre_b: String = b.substr(0, b.length() - db.length())
		if pre_a == pre_b:
			pa = int(da)
			pb = int(db)
			if pa != pb:
				return pa < pb
	return a < b


func _build_sect_adjacency(prov_sect: Dictionary, region_sect: Dictionary) -> Dictionary:
	var adj: Dictionary = {}  # sect_id -> Dictionary{neighbor_id: true}
	for pl in _prov_lines:
		if not (pl is Dictionary):
			continue
		var pa: int = int(pl.get("a", 0))
		var pb: int = int(pl.get("b", 0))
		var sa: String = str(prov_sect.get(pa, ""))
		if sa == "" and _prov_region.has(pa):
			sa = str(region_sect.get(int(_prov_region[pa]), ""))
		var sb: String = str(prov_sect.get(pb, ""))
		if sb == "" and _prov_region.has(pb):
			sb = str(region_sect.get(int(_prov_region[pb]), ""))
		if sa == "" or sb == "" or sa == sb:
			continue
		if not adj.has(sa):
			adj[sa] = {}
		if not adj.has(sb):
			adj[sb] = {}
		(adj[sa] as Dictionary)[sb] = true
		(adj[sb] as Dictionary)[sa] = true
	return adj


static func _canonical_base_sect_slot(sect_id: String, _world_seed: String, palette_size: int) -> int:
	if palette_size <= 0 or sect_id.length() < 2 or sect_id[0] != "s":
		return -1
	var suffix: String = sect_id.substr(1)
	if not suffix.is_valid_int():
		return -1
	var idx: int = int(suffix)
	if idx < 1 or idx > palette_size:
		return -1
	# Fixed canonical mapping independent of world_seed and shattered sects so s1..s9 keep the
	# exact same signature colour across reloads, cold-boots, AND different world seeds.
	return (idx - 1) % palette_size


func _assign_distinct_sect_realm_colours(
	sect_scores: Dictionary,
	prov_sect: Dictionary,
	region_sect: Dictionary,
	_sect_tiles: Dictionary,
	cb_on: bool,
	gp_order: Array[String] = []
) -> Dictionary:
	var pal_norm: Array[Color] = []
	pal_norm.append_array(_SECT_REALM_CARTO_PALETTE)
	pal_norm.append_array(_SECT_REALM_EXT_PALETTE)
	var pal_cb: Array[Color] = []
	pal_cb.append_array(_SECT_REALM_CARTO_PALETTE_CB)
	pal_cb.append_array(_SECT_REALM_EXT_PALETTE_CB)
	var palette: Array[Color] = pal_cb if cb_on else pal_norm
	var minor_col: Color = _SECT_REALM_MINOR_COLOR_CB if cb_on else _SECT_REALM_MINOR_COLOR
	var core_n: int = _SECT_REALM_CARTO_PALETTE.size()
	var pal_n: int = palette.size()
	var sect_ids: Array[String] = []
	for raw_sid in sect_scores:
		var s_str: String = str(raw_sid).strip_edges()
		if s_str != "":
			sect_ids.append(s_str)
	if sect_ids.is_empty():
		return {}

	# Identify up to 9 named realms (Great Powers + top remaining sects / named seats).
	var unique_named_set: Dictionary = {}
	for raw_g in gp_order:
		var g_s: String = str(raw_g).strip_edges()
		if g_s != "" and not unique_named_set.has(g_s) and unique_named_set.size() < pal_n:
			unique_named_set[g_s] = true
	if unique_named_set.size() < core_n:
		var fallback_order: Array[String] = sect_ids.duplicate()
		fallback_order.sort_custom(
			func(a: String, b: String) -> bool:
				var sa: float = float(sect_scores.get(a, 0.0))
				var sb: float = float(sect_scores.get(b, 0.0))
				if not is_equal_approx(sa, sb):
					return sa > sb
				return _sect_id_numeric_less(a, b)
		)
		for fsid in fallback_order:
			if unique_named_set.size() >= core_n:
				break
			if not unique_named_set.has(fsid):
				unique_named_set[fsid] = true

	var surviving_named: Array[String] = []
	var unassigned_named: Array[String] = []
	var minor_sids: Array[String] = []
	for sid in sect_ids:
		if unique_named_set.has(sid):
			if _gsl_sect_color_slot_by_id.has(sid):
				surviving_named.append(sid)
			else:
				unassigned_named.append(sid)
		else:
			minor_sids.append(sid)

	# Keep EVERY surviving sect locked to its permanent per-world palette slot — NEVER displace it!
	# First pre-seed canonical base sects (s1..s9) deterministically from (world_seed, id) so cold-boot
	# loading straight into a late-game save where some s1..s9 shattered STILL gives every survivor
	# its 100% identical palette slot!
	var assigned: Dictionary = {}
	var used_slots: Dictionary = {}
	var active_slot_by_sid: Dictionary = {}
	var still_unassigned: Array[String] = []
	surviving_named.sort_custom(_sect_id_numeric_less)
	for ssid in surviving_named:
		var locked_slot: int = int(_gsl_sect_color_slot_by_id[ssid]) % pal_n
		if used_slots.has(locked_slot):
			still_unassigned.append(ssid)
			continue
		used_slots[locked_slot] = true
		active_slot_by_sid[ssid] = locked_slot
		assigned[ssid] = palette[locked_slot]

	unassigned_named.sort_custom(_sect_id_numeric_less)
	for usid in unassigned_named:
		var base_fixed: int = _canonical_base_sect_slot(usid, _gsl_sect_color_world_seed, core_n)
		if base_fixed >= 0 and not used_slots.has(base_fixed):
			used_slots[base_fixed] = true
			active_slot_by_sid[usid] = base_fixed
			_gsl_sect_color_slot_by_id[usid] = base_fixed
			assigned[usid] = palette[base_fixed]
		else:
			still_unassigned.append(usid)
	unassigned_named = still_unassigned

	# Assign any remaining / splinter sects (s10+, s77, s80...) in strict numeric ID order, picking ONLY
	# currently vacated slots maximizing min ΔE (with hue-angle penalty) across bordering realms
	# in BOTH normal AND colour-blind palettes!
	var adj: Dictionary = _build_sect_adjacency(prov_sect, region_sect)
	for sid in unassigned_named:
		var base_slot: int = _stable_sect_palette_slot(sid, pal_n)
		var nb_map: Dictionary = adj.get(sid, {}) as Dictionary if adj.has(sid) else {}
		var best_slot: int = -1
		var best_adj_de: float = -1.0
		var best_global_de: float = -1.0
		var best_step_dist: int = pal_n + 1
		for step in pal_n:
			var cand: int = (base_slot + step) % pal_n
			if used_slots.has(cand):
				continue
			var min_adj_de: float = 999.0
			for nb_id in nb_map:
				if not active_slot_by_sid.has(nb_id):
					continue
				var nb_slot: int = int(active_slot_by_sid[nb_id])
				var de_norm: float = perceptual_delta_e(pal_norm[cand], pal_norm[nb_slot])
				var de_cb: float = perceptual_delta_e(pal_cb[cand], pal_cb[nb_slot])
				var dh_n: float = absf(pal_norm[cand].h - pal_norm[nb_slot].h)
				dh_n = minf(dh_n, 1.0 - dh_n)
				var dh_c: float = absf(pal_cb[cand].h - pal_cb[nb_slot].h)
				dh_c = minf(dh_c, 1.0 - dh_c)
				if dh_n < 0.08:
					de_norm -= (0.08 - dh_n) * 300.0
				if dh_c < 0.08:
					de_cb -= (0.08 - dh_c) * 300.0
				min_adj_de = minf(min_adj_de, minf(de_norm, de_cb))
			var min_global_de: float = 999.0
			for u_slot_k in used_slots:
				var us: int = int(u_slot_k)
				var gde_n: float = perceptual_delta_e(pal_norm[cand], pal_norm[us])
				var gde_c: float = perceptual_delta_e(pal_cb[cand], pal_cb[us])
				min_global_de = minf(min_global_de, minf(gde_n, gde_c))
			if (
				best_slot < 0
				or min_adj_de > best_adj_de + 0.5
				or (absf(min_adj_de - best_adj_de) <= 0.5 and min_global_de > best_global_de + 0.5)
				or (
					absf(min_adj_de - best_adj_de) <= 0.5
					and absf(min_global_de - best_global_de) <= 0.5
					and step < best_step_dist
				)
			):
				best_slot = cand
				best_adj_de = min_adj_de
				best_global_de = min_global_de
				best_step_dist = step
		if best_slot < 0:
			best_slot = base_slot
		used_slots[best_slot] = true
		active_slot_by_sid[sid] = best_slot
		_gsl_sect_color_slot_by_id[sid] = best_slot
		assigned[sid] = palette[best_slot]

	# Any minor non-GP sect beyond the 9 named realms receives the neutral slate-parchment tint
	# paired with the "Minor Sects" legend group (never contradicting a Great Power's hue).
	for msid in minor_sids:
		assigned[msid] = minor_col

	if _gsl_sect_color_world_seed != "":
		_gsl_world_sect_slot_cache[_gsl_sect_color_world_seed] = _gsl_sect_color_slot_by_id.duplicate()

	return assigned


static func _gsl_pin_cluster_priority(
	lens_id: String, pin_kind: String, status_s: String, score: float
) -> int:
	match lens_id:
		MODE_TITANS_RELICS:
			if pin_kind == "ht_titan" or pin_kind == "soul_formation_titan":
				return 400
			if pin_kind == "relic_lure":
				return 320
			if pin_kind == "na_titan" or pin_kind == "nascent_soul":
				return 240
			if pin_kind == "legendary_relic" or pin_kind == "relic":
				return 160
			return 100
		MODE_LIVE_DRAMAS:
			if pin_kind == "war":
				return 400
			if pin_kind == "arc" or pin_kind == "active_arc":
				return 380 if score >= 0.95 else 320
			if pin_kind == "duel_hotspot" or pin_kind == "duel":
				return 260
			return 160
		MODE_LEGACY_RUINS:
			if pin_kind == "ruin" or pin_kind == "permanent_ruin":
				return 250 if status_s == "scarred_landmark" else 350
			if pin_kind == "scarred_landmark":
				return 250
			if pin_kind == "lineage_seat":
				return 180
			return 120
	return 100


func _cluster_grand_sim_pins(lens_id: String, raw_pins: Array[Dictionary]) -> Array[Dictionary]:
	if raw_pins.is_empty():
		return []
	if not (lens_id in [MODE_TITANS_RELICS, MODE_LIVE_DRAMAS, MODE_LEGACY_RUINS]):
		return raw_pins
	var min_side: float = float(mini(_grid_size.x, _grid_size.y)) if (_grid_size.x > 0 and _grid_size.y > 0) else 240.0
	var cluster_radius: float
	var merge_same_prov: bool = false
	if lens_id == MODE_TITANS_RELICS:
		cluster_radius = maxf(16.0, min_side * 0.115)
		merge_same_prov = true
	elif raw_pins.size() > 16:
		cluster_radius = maxf(14.0, min_side * 0.075)
		merge_same_prov = true
	else:
		# Sparse overlays (<= 16 pins in live_dramas / legacy_ruins): only merge overlapping pins at nearly identical tiles
		cluster_radius = 4.0
		merge_same_prov = false
	var rad_sq: float = cluster_radius * cluster_radius

	var sorted_pins: Array[Dictionary] = raw_pins.duplicate()
	sorted_pins.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: int = int(a["priority"])
			var pb: int = int(b["priority"])
			if pa != pb:
				return pa > pb
			var sa: float = float(a["score"])
			var sb: float = float(b["score"])
			if not is_equal_approx(sa, sb):
				return sa > sb
			var ca: int = int(a["count"])
			var cb: int = int(b["count"])
			if ca != cb:
				return ca > cb
			return str(a["place_id"]) < str(b["place_id"])
	)

	var clusters: Array[Dictionary] = []
	for pin in sorted_pins:
		var has_t: bool = bool(pin["has_tile"])
		var pt: Vector2 = pin["tile_v2"] as Vector2
		var p_prov: int = int(pin["prov_id"])
		var member_rec := {
			"place_id": str(pin["place_id"]),
			"place_name": str(pin["place_name"]),
			"pin_kind": str(pin["pin_kind"]),
			"ref_id": str(pin["ref_id"]),
			"label": str(pin["label"]),
			"count": int(pin["count"]),
			"status": str(pin["status"]),
			"priority": int(pin["priority"]),
		}
		var best_ci: int = -1
		if has_t:
			var best_d2: float = INF
			for ci in clusters.size():
				var cl: Dictionary = clusters[ci]
				if not bool(cl["has_tile"]):
					continue
				var same_prov: bool = merge_same_prov and p_prov > 0 and int(cl["prov_id"]) == p_prov
				var d2: float = pt.distance_squared_to(cl["tile_v2"] as Vector2)
				if same_prov or d2 <= rad_sq:
					if d2 < best_d2:
						best_d2 = d2
						best_ci = ci
		if best_ci >= 0:
			var target_cl: Dictionary = clusters[best_ci]
			target_cl["count"] = int(target_cl["count"]) + int(pin["count"])
			(target_cl["cluster_members"] as Array).append(member_rec)
		else:
			var rep: Dictionary = pin.duplicate(false)
			rep["cluster_members"] = [member_rec]
			clusters.append(rep)
	return clusters


func _bake_grand_sim_tint(prov_colours: Dictionary, region_colours: Dictionary) -> void:
	if _grid_size.x <= 0 or _grid_size.y <= 0:
		_prov_tint = null
		return
	var w: int = _grid_size.x
	var h: int = _grid_size.y
	if not _prov_ids.is_empty() and not prov_colours.is_empty():
		var data := PackedByteArray()
		data.resize(w * h * 4)
		for i in w * h:
			var id: int = _prov_ids.decode_u16(i * 2)
			if id > 0 and prov_colours.has(id):
				var c: Color = prov_colours[id] as Color
				data[i * 4] = c.r8
				data[i * 4 + 1] = c.g8
				data[i * 4 + 2] = c.b8
				data[i * 4 + 3] = c.a8
		_prov_tint = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data))
		return
	if not _regn.is_empty() and not region_colours.is_empty():
		var rdata := PackedByteArray()
		rdata.resize(w * h * 4)
		for i in w * h:
			var rid: int = _regn[i]
			if rid > 0 and region_colours.has(rid):
				var rc: Color = region_colours[rid] as Color
				rdata[i * 4] = rc.r8
				rdata[i * 4 + 1] = rc.g8
				rdata[i * 4 + 2] = rc.b8
				rdata[i * 4 + 3] = rc.a8
		_prov_tint = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rdata))
		return
	_prov_tint = null


func _gsl_pin_visual_spec(
	lens_id: String,
	pin_kind: String,
	status_s: String,
	tint_c: Color,
	score: float,
	lbl: String,
	cnt: int,
	cb_on: bool
) -> Dictionary:
	match lens_id:
		MODE_SECT_REALMS:
			if pin_kind == "great_power":
				var rank_tag: String = ""
				var icon_p: String = _GSL_ICON_GREAT_POWER
				if lbl.begins_with("#"):
					var sp_idx: int = lbl.find(" ")
					rank_tag = lbl.substr(0, sp_idx) if sp_idx > 0 else lbl.substr(0, mini(lbl.length(), 3))
					if rank_tag == "#1":
						icon_p = _GSL_ICON_GREAT_POWER_1
					elif rank_tag == "#2":
						icon_p = _GSL_ICON_GREAT_POWER_2
					elif rank_tag == "#3":
						icon_p = _GSL_ICON_GREAT_POWER_3
				return {
					"style": _GSL_STYLE_MEDALLION,
					"fill": Color("#2A1A12", 0.94),
					"ring": Color("#E8C166", 0.98),
					"accent": Color("#C9A25A", 0.92),
					"radius": 17.5,
					"pulse": false,
					"icon": icon_p,
					"badge": rank_tag,
				}
			return {
				"style": _GSL_STYLE_MEDALLION,
				"fill": Color("#24160F", 0.90),
				"ring": Color("#C9A25A", 0.88),
				"accent": Color(tint_c.r, tint_c.g, tint_c.b, 0.88),
				"radius": 13.0,
				"pulse": false,
				"icon": _GSL_ICON_SECT_SEAT,
				"badge": "",
			}
		MODE_LIVE_DRAMAS:
			if pin_kind == "arc" or pin_kind == "active_arc":
				var climax: bool = score >= 0.95
				var ring_c: Color = Color("#CC79A7", 0.98) if cb_on else Color("#7B3FA0", 0.98)
				return {
					"style": _GSL_STYLE_HOTSPOT,
					"fill": Color("#211428", 0.92),
					"ring": ring_c,
					"accent": Color("#F5D78E", 0.92) if climax else Color(ring_c.r, ring_c.g, ring_c.b, 0.78),
					"radius": 17.0 if climax else 15.5,
					"pulse": true,
					"icon": _GSL_ICON_ARC_CLIMAX if climax else _GSL_ICON_ARC,
					"badge": str(cnt) if cnt > 1 else "",
				}
			if pin_kind == "duel_hotspot" or pin_kind == "duel":
				var d_ring: Color = Color("#E69F00", 0.98) if cb_on else Color("#D48A1E", 0.98)
				return {
					"style": _GSL_STYLE_HOTSPOT,
					"fill": Color("#24190E", 0.94),
					"ring": d_ring,
					"accent": Color("#F5D78E", 0.90),
					"radius": 16.0,
					"pulse": true,
					"icon": _GSL_ICON_ARC,
					"badge": str(cnt) if cnt > 1 else "",
				}
			if pin_kind == "war":
				var w_ring: Color = Color("#D55E00", 0.98) if cb_on else Color("#C42B23", 0.98)
				return {
					"style": _GSL_STYLE_HOTSPOT,
					"fill": Color("#261210", 0.94),
					"ring": w_ring,
					"accent": Color("#E8C166", 0.88),
					"radius": 16.5,
					"pulse": true,
					"icon": _GSL_ICON_WAR,
					"badge": str(cnt) if cnt > 1 else "",
				}
			# milestone / active_milestone
			var m_ring: Color = Color("#0072B2", 0.96) if cb_on else Color("#1D6FA5", 0.96)
			return {
				"style": _GSL_STYLE_HOTSPOT,
				"fill": Color("#121D26", 0.90),
				"ring": m_ring,
				"accent": Color("#A8D4EE", 0.82),
				"radius": 14.0,
				"pulse": false,
				"icon": _GSL_ICON_MILESTONE,
				"badge": str(cnt) if cnt > 1 else "",
			}
		MODE_TITANS_RELICS:
			var tr_pal: Dictionary = _TITANS_RELICS_PALETTE_CB if cb_on else _TITANS_RELICS_PALETTE
			if pin_kind == "ht_titan" or pin_kind == "soul_formation_titan":
				var ht_base: Color = tr_pal["ht_titan"] as Color
				return {
					"style": _GSL_STYLE_TITAN_BEACON,
					"fill": Color("#26130E", 0.94),
					"ring": Color(ht_base.r, ht_base.g, ht_base.b, 0.98),
					"accent": Color("#F2CE72", 0.94),
					"radius": 17.5,
					"pulse": true,
					"icon": _GSL_ICON_HT_TITAN,
					"badge": str(cnt) if cnt > 1 else "",
				}
			if pin_kind == "na_titan" or pin_kind == "nascent_soul":
				var na_base: Color = tr_pal["na_titan"] as Color
				return {
					"style": _GSL_STYLE_TITAN_BEACON,
					"fill": Color("#1E1529", 0.92),
					"ring": Color(na_base.r, na_base.g, na_base.b, 0.96),
					"accent": Color("#C9A25A", 0.85),
					"radius": 15.0,
					"pulse": false,
					"icon": _GSL_ICON_NA_TITAN,
					"badge": str(cnt) if cnt > 1 else "",
				}
			if pin_kind == "relic_lure":
				var lure_base: Color = tr_pal["relic_lure"] as Color
				return {
					"style": _GSL_STYLE_RELIC_DIAMOND,
					"fill": Color("#0E2228", 0.94),
					"ring": Color(lure_base.r, lure_base.g, lure_base.b, 0.98),
					"accent": Color("#A8E6F0", 0.96),
					"radius": 16.5,
					"pulse": true,
					"icon": _GSL_ICON_RELIC,
					"badge": str(cnt) if cnt > 1 else "",
				}
			# Forged / Legendary Relic (`relic` / `legendary_relic`)
			var rel_base: Color = tr_pal["relic"] as Color
			return {
				"style": _GSL_STYLE_RELIC_DIAMOND,
				"fill": Color("#241D0E", 0.94),
				"ring": Color(rel_base.r, rel_base.g, rel_base.b, 0.98),
				"accent": Color("#F5DF98", 0.96),
				"radius": 14.5,
				"pulse": false,
				"icon": _GSL_ICON_RELIC,
				"badge": str(cnt) if cnt > 1 else "",
			}
		MODE_LEGACY_RUINS:
			if pin_kind == "lineage_seat":
				var l_ring: Color = Color("#56B4E9", 0.96) if cb_on else Color("#247BA0", 0.96)
				return {
					"style": _GSL_STYLE_LINEAGE_CREST,
					"fill": Color("#11212A", 0.92),
					"ring": l_ring,
					"accent": Color("#E8C166", 0.94),
					"radius": 15.0,
					"pulse": false,
					"icon": _GSL_ICON_LINEAGE,
					"badge": str(cnt) if cnt > 1 else "",
				}
			if status_s == "scarred_landmark" or pin_kind == "scarred_landmark":
				var sc_ring: Color = Color("#F0E442", 0.96) if cb_on else Color("#8E6B3E", 0.96)
				return {
					"style": _GSL_STYLE_SCARRED_SIGIL,
					"fill": Color("#261B12", 0.92),
					"ring": sc_ring,
					"accent": Color("#C9A25A", 0.92),
					"radius": 15.0,
					"pulse": false,
					"icon": _GSL_ICON_SCARRED,
					"badge": str(cnt) if cnt > 1 else "",
				}
			# permanent ruin ("ruined" / "permanent_ruin")
			var ru_ring: Color = Color("#D55E00", 0.96) if cb_on else Color("#84191B", 0.96)
			return {
				"style": _GSL_STYLE_RUIN_SIGIL,
				"fill": Color("#241213", 0.94),
				"ring": ru_ring,
				"accent": Color("#A89178", 0.90),
				"radius": 16.0,
				"pulse": false,
				"icon": _GSL_ICON_RUIN,
				"badge": str(cnt) if cnt > 1 else "",
			}
	return {
		"style": _GSL_STYLE_MEDALLION,
		"fill": Color("#2A1A12", 0.92),
		"ring": Color("#C9A25A", 0.92),
		"accent": tint_c,
		"radius": 14.0,
		"pulse": false,
		"icon": _GSL_ICON_SECT_SEAT,
		"badge": "",
	}


func _gsl_pin_kind_label(pin_kind: String, status_s: String, tint_c: Color) -> String:
	match pin_kind:
		"great_power":
			return _gsl_l10n("pin_great_power", "Great Power Seat")
		"sect_seat":
			return _gsl_l10n("pin_sect_seat", "Sect Seat")
		"arc", "active_arc":
			return _gsl_l10n("ui.map_lens.legend.active_arc", "Active Drama Arc")
		"duel_hotspot", "duel":
			return _gsl_l10n("ui.map_lens.legend.duel_hotspot", "Duel Hotspot")
		"war":
			return _gsl_l10n("pin_war", "Active Sect War Front")
		"milestone", "active_milestone":
			return _gsl_l10n("ui.map_lens.legend.active_milestone", "Active Ambition")
		"ht_titan", "soul_formation_titan":
			return _gsl_l10n("ui.map_lens.legend.soul_formation_titan", "Deity Transformation Titan")
		"na_titan", "nascent_soul":
			return _gsl_l10n("ui.map_lens.legend.nascent_soul", "Nascent Soul")
		"relic", "legendary_relic":
			return _gsl_l10n("ui.map_lens.legend.legendary_relic", "Legendary Relic")
		"relic_lure":
			return _gsl_l10n("ui.map_lens.legend.relic_lure", "Relic Lure")
		"ruin", "permanent_ruin":
			if (
				status_s == "scarred_landmark"
				or tint_c.is_equal_approx(Color("#8E6B3E"))
				or tint_c.is_equal_approx(Color("#F0E442"))
				or tint_c.is_equal_approx(Color("#6B4C2A"))
			):
				return _gsl_l10n("ui.map_lens.legend.scarred_landmark", "Scarred Landmark")
			return _gsl_l10n("ui.map_lens.legend.permanent_ruin", "Permanent Ruin")
		"scarred_landmark":
			return _gsl_l10n("ui.map_lens.legend.scarred_landmark", "Scarred Landmark")
		"lineage_seat":
			return _gsl_l10n("ui.map_lens.legend.lineage_seat", "Dao Lineage Seat")
	return ""


func _strategic_lens_pin_index_at(local_pos: Vector2) -> int:
	if _gsl_pins.is_empty():
		return -1
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	var nw_s: float = lerpf(0.92, 1.16, near_weight())
	var best_idx: int = -1
	var best_dist_sq: float = INF
	var min_hit_r: float = LENS_PIN_MIN_HIT_LAYOUT_PX * 0.5
	var use_cache: bool = _gsl_pin_screen_pos_cache.size() == _gsl_pins.size()
	for i in _gsl_pins.size():
		if _gsl_has_tile[i] == 0:
			continue
		var pos: Vector2 = _gsl_pin_screen_pos_cache[i] if use_cache else (org + _gsl_tile[i] * sc)
		var hit_r: float = maxf(min_hit_r, _gsl_radius[i] * nw_s + 2.0)
		var d2: float = local_pos.distance_squared_to(pos)
		if d2 <= hit_r * hit_r and d2 < best_dist_sq:
			best_dist_sq = d2
			best_idx = i
	return best_idx


func _lens_pin_hover_tooltip(pin: Dictionary) -> Dictionary:
	var lid: String = str(pin.get("lens_id", _province_mode))
	var pid: String = str(pin.get("place_id", ""))
	var pkind: String = str(pin.get("pin_kind", ""))
	var status_s: String = str(pin.get("status", ""))
	var lbl: String = str(pin.get("label", ""))
	var pname: String = str(pin.get("place_name", pid))
	var cnt: int = maxi(1, int(pin.get("count", 1)))
	var members: Array = Array(pin.get("cluster_members", []))
	var kind_lbl: String = _gsl_pin_kind_label(pkind, status_s, Color.WHITE)
	var lines: Array[String] = []
	if pname != "" and pname != lbl:
		lines.append(pname)
	if members.size() > 1:
		lines.append(
			_gsl_l10n("cluster_count_hint", "{count} clustered markers (+{extra} more)")
			.replace("{count}", str(cnt))
			.replace("{extra}", str(maxi(1, cnt - 1)))
		)
		var show_lim: int = mini(members.size(), 6)
		for mi in show_lim:
			var md: Dictionary = members[mi] as Dictionary
			var mlbl: String = str(md.get("label", "")).strip_edges()
			var mplace: String = str(md.get("place_name", "")).strip_edges()
			var mkind: String = _gsl_pin_kind_label(
				str(md.get("pin_kind", "")),
				str(md.get("status", "")),
				Color.WHITE
			)
			var head_s: String = mlbl if mlbl != "" else mplace
			if mkind != "" and mplace != "" and mplace != head_s:
				lines.append("%s — %s (%s)" % [head_s, mkind, mplace])
			elif mkind != "":
				lines.append("%s — %s" % [head_s, mkind])
			else:
				lines.append(head_s)
		if members.size() > show_lim:
			lines.append(
				_gsl_l10n("cluster_more_hint", "+{count} more in this area")
				.replace("{count}", str(members.size() - show_lim))
			)
	elif cnt > 1:
		lines.append(_gsl_l10n("pin_count_hint", "{count} active markers").replace("{count}", str(cnt)))
	lines.append(_gsl_l10n("click_inspect_hint", "Click marker to inspect"))
	return {
		"id": "gsl_pin:%s:%s" % [lid, pid],
		"title": lbl if lbl != "" else pname,
		"fact": kind_lbl,
		"lines": lines,
	}


## Sets optional trade flow / severed / war frontline / diplomatic links for the active strategic lens.
func set_lens_trade_links(links: Array) -> void:
	_lens_trade_links = links.duplicate(true)
	_rebuild_strategic_overlays()
	_sync_alive_strategic_overlays()
	queue_redraw()


## Returns a copy of the active strategic lens trade / war-severed links.
func lens_trade_links() -> Array:
	return _lens_trade_links.duplicate(true)


## Sets optional per-province accent/danger border colors for the active strategic lens (`T2-05`).
func set_lens_province_borders(borders: Dictionary) -> void:
	_lens_prov_borders = borders.duplicate(true)
	queue_redraw()


## Returns a copy of the active strategic lens per-province border overrides.
func lens_province_borders() -> Dictionary:
	return _lens_prov_borders.duplicate(true)


## Returns a copy of the active strategic lens overlay markers (`[{tile, kind, label, badge, color, ring_color}]`).
func lens_markers() -> Array:
	return _lens_markers.duplicate(true)


## Builds the structured [TooltipLayer] content dictionary for hovering province [param prov] under an active
## strategic lens (`diplomatic_war`, `market_auctions`, or `qi_danger`).
func lens_hover_tooltip(prov: int) -> Dictionary:
	if not _lens_meta_by_prov.has(prov):
		return province_hover_tooltip(prov)
	var meta: Dictionary = Dictionary(_lens_meta_by_prov[prov])
	var title: String = str(meta.get("title", _prov_name_by_id.get(prov, "")))
	var tip: Dictionary = {
		"id": "lens:%s:%d" % [_province_mode, prov],
		"title": title,
		"lines": Array(meta.get("lines", [])).duplicate(),
	}
	var fact_s: String = str(meta.get("fact", ""))
	if fact_s != "":
		tip["fact"] = fact_s
	return tip


func _draw_lens_overlays() -> void:
	if not _lens_prov_borders.is_empty() and not _prov_ids.is_empty():
		for pid_k in _lens_prov_borders.keys():
			var pid_i: int = int(pid_k)
			var bcol: Variant = _lens_prov_borders[pid_k]
			if pid_i > 0 and bcol is Color:
				var bc: Color = bcol as Color
				_draw_province_outline(
					pid_i,
					[
						[3.6, Color(0.10, 0.05, 0.03, bc.a * 0.55)],
						[2.0, bc],
					]
				)


## Sets persistent live major world happenings pins (active battles, Stage-3/4 imminent arc climaxes,
## grand auctions, divine decrees) displayed as clickable large painted brass medallions (`34..42 px`).
## When [param show_on_terrain] is true (default), top-10 non-overlapping pins display cleanly even on `Terrain` mode.
func set_world_happenings(hotspots: Array, show_on_terrain: bool = true) -> void:
	_world_happenings_raw = hotspots.duplicate(true)
	_world_happenings_show_on_terrain = show_on_terrain
	_rebuild_strategic_overlays()
	_sync_alive_strategic_overlays()
	queue_redraw()


## Returns a copy of the currently prepared (capped, non-overlapping) live world happenings beacons.
func world_happenings() -> Array:
	var out: Array = []
	for item in _prepared_happenings:
		if item is Dictionary and (item as Dictionary).has("raw"):
			out.append(((item as Dictionary)["raw"] as Dictionary).duplicate(true))
	return out


## Pushes transient 3.5-second animated floating event callout pills + expanding golden/crimson shockwave rings
## over the locations where major things just happened during season advance. Respects concurrency caps
## (max 4 at 1080p, 3 at 720p), `_safe_rect()` clamping with vertical overlap repulsion, Z6 modal occlusion,
## and `reduced_motion`.
func push_season_event_callouts(callouts: Array) -> void:
	if callouts.is_empty():
		return
	var cap: int = SEASON_CALLOUT_MAX_1080P if (size.y >= 900.0 or size.x >= 1600.0) else SEASON_CALLOUT_MAX_720P
	for raw_c in callouts:
		if not (raw_c is Dictionary):
			continue
		var d: Dictionary = (raw_c as Dictionary).duplicate(true)
		var dur: float = clampf(float(d.get("duration", SEASON_CALLOUT_DURATION_S)), 1.0, 8.0)
		_season_callouts_raw.append({
			"age": 0.0,
			"duration": dur,
			"raw": d,
		})
	while _season_callouts_raw.size() > cap:
		_season_callouts_raw.pop_front()
	_rebuild_season_callouts()
	_sync_alive_strategic_overlays()
	if not _season_callouts_raw.is_empty():
		set_process(true)
	queue_redraw()


## Clears all active transient floating season event callouts immediately.
func clear_season_event_callouts() -> void:
	if _season_callouts_raw.is_empty() and _prepared_callouts.is_empty():
		return
	_season_callouts_raw.clear()
	_prepared_callouts.clear()
	if _hover_overlay_kind == "callout":
		_clear_overlay_hover()
	_sync_alive_strategic_overlays()
	queue_redraw()


## Returns a copy of the currently active floating season event callouts (for inspection & tests).
func active_season_event_callouts() -> Array:
	var out: Array = []
	for item in _prepared_callouts:
		if item is Dictionary and (item as Dictionary).has("raw"):
			out.append(((item as Dictionary)["raw"] as Dictionary).duplicate(true))
	return out


## Marks whether a Z6 modal / full panel is occluding the map so floating season callouts auto-hide cleanly.
func set_modal_occluded(occluded: bool) -> void:
	if _modal_occluded == occluded:
		return
	_modal_occluded = occluded
	_rebuild_season_callouts()
	_sync_alive_strategic_overlays()
	queue_redraw()


## Returns true when floating season event callouts are suppressed due to a covering Z6 modal.
func is_modal_occluded() -> bool:
	return _modal_occluded


static func _default_medallion_for_kind(kind: String) -> String:
	var k: String = kind.strip_edges().to_lower()
	if k in ["war", "war_front", "battle", "clash", "duel", "siege", "raid"]:
		return "medallion_battle_clash"
	if k in ["trade", "trade_flow", "caravan", "route"]:
		return "medallion_trade_flow"
	if k in ["prosperity", "boom", "economy", "wealth", "market"]:
		return "medallion_prosperity"
	if k in ["arc", "climax", "drama", "drama_climax", "vendetta", "betrayal", "bond"]:
		return "medallion_drama_climax"
	if k in ["breakthrough", "ascension", "tribulation", "realm_up"]:
		return "medallion_breakthrough"
	if k in ["power", "realm_power", "apex", "elder"]:
		return "medallion_realm_power"
	if k in ["decree", "divine_decree", "thien_dao", "edict", "intervention"]:
		return "medallion_divine_decree"
	if k in ["sect", "politics", "sect_politics", "schism", "alliance", "influence"]:
		return "medallion_sect_politics"
	if k in ["death", "legend_death", "fallen", "memorial"]:
		return "medallion_legend_death"
	if k in ["relic", "relic_spark", "artifact", "inheritance", "secret_realm"]:
		return "medallion_relic_spark"
	if k in ["auction", "grand_auction", "auction_bell"]:
		return "medallion_auction_bell"
	return "medallion_world_happenings"


static func _default_accent_for_kind(kind: String, cb: bool) -> Color:
	var k: String = kind.strip_edges().to_lower()
	if k in ["war", "war_front", "battle", "clash", "siege", "beast_tide", "death", "legend_death"]:
		return Color("#D55E00") if cb else Color("#D83B2D")
	if k in ["auction", "grand_auction", "prosperity", "trade", "trade_flow", "decree", "divine_decree"]:
		return Color("#E8BC4A")
	if k in ["relic", "relic_spark", "secret_realm", "breakthrough"]:
		return Color("#56B4E9") if cb else Color("#36C99B")
	if k in ["arc", "climax", "drama", "drama_climax"]:
		return Color("#E69F00") if cb else Color("#E86A3A")
	return Color("#C9A25A")


static func _coerce_overlay_tile_vec2(raw: Variant) -> Vector2:
	if raw is Vector2i:
		var vi: Vector2i = raw as Vector2i
		if vi == Vector2i.ZERO or vi.x < 0 or vi.y < 0:
			return Vector2(-1.0, -1.0)
		return Vector2(float(vi.x) + 0.5, float(vi.y) + 0.5)
	if raw is Vector2:
		var vf: Vector2 = raw as Vector2
		if vf == Vector2.ZERO or vf.x < 0.0 or vf.y < 0.0:
			return Vector2(-1.0, -1.0)
		return vf
	if raw is Array and (raw as Array).size() >= 2:
		var ax: float = float((raw as Array)[0])
		var ay: float = float((raw as Array)[1])
		if (ax == 0.0 and ay == 0.0) or ax < 0.0 or ay < 0.0:
			return Vector2(-1.0, -1.0)
		return Vector2(ax + 0.5, ay + 0.5)
	return Vector2(-1.0, -1.0)


func _resolve_overlay_world_tile(d: Dictionary) -> Vector2:
	var t_v: Vector2 = _coerce_overlay_tile_vec2(d.get("tile", d.get("pos", null)))
	if t_v.x >= 0.0:
		return t_v
	var pid: String = str(d.get("place_id", "")).strip_edges()
	if pid != "" and _place_by_id.has(pid):
		var pl: Dictionary = _place_by_id[pid] as Dictionary
		var pt: Vector2 = _coerce_overlay_tile_vec2(pl.get("tile", null))
		if pt.x >= 0.0:
			return pt
	var prov_id: int = int(d.get("province_id", 0))
	if prov_id > 0 and _prov_at.has(prov_id):
		return _prov_at[prov_id] as Vector2
	return Vector2(-1.0, -1.0)


func _resolve_overlay_local_pos(d: Dictionary) -> Vector2:
	var wt: Vector2 = _resolve_overlay_world_tile(d)
	if wt.x >= 0.0:
		return _origin() + wt * tile_scale()
	return Vector2(-10000.0, -10000.0)


func _active_lens_sect_id() -> String:
	if _province_mode != MODE_SECT_INFLUENCE:
		return ""
	if _hover_overlay_kind == "lens_marker" and _hover_overlay_idx >= 0 and _hover_overlay_idx < _prepared_lens_markers.size():
		var m_sid: String = str((_prepared_lens_markers[_hover_overlay_idx] as Dictionary).get("sect_id", "")).strip_edges()
		if m_sid != "":
			return m_sid
	if _hover_region < 0 and _lens_meta_by_prov.has(-_hover_region):
		var hp_sid: String = str((_lens_meta_by_prov[-_hover_region] as Dictionary).get("sect_id", "")).strip_edges()
		if hp_sid != "":
			return hp_sid
	if _selected_province > 0 and _lens_meta_by_prov.has(_selected_province):
		var sp_sid: String = str((_lens_meta_by_prov[_selected_province] as Dictionary).get("sect_id", "")).strip_edges()
		if sp_sid != "":
			return sp_sid
	return ""


func _clamp_pill_center_to_safe_and_hud(
	center: Vector2, pw: float, ph: float, safe_r: Rect2
) -> Vector2:
	if safe_r.size.x <= 40.0 or safe_r.size.y <= 40.0:
		return center
	var pad: float = 4.0
	var min_x: float = safe_r.position.x + pad + pw * 0.5
	var max_x: float = maxf(min_x, safe_r.end.x - pad - pw * 0.5)
	var cx: float = clampf(center.x, min_x, max_x)
	var eff_top: float = safe_r.position.y + pad
	var eff_bot: float = safe_r.end.y - pad
	if not _blocked.is_empty():
		var px0: float = cx - pw * 0.5 - 4.0
		var px1: float = cx + pw * 0.5 + 4.0
		var mid_y: float = safe_r.position.y + safe_r.size.y * 0.5
		var max_bar_h: float = safe_r.size.y * 0.45
		for z in _blocked:
			if not (z is Rect2):
				continue
			var gr: Rect2 = z as Rect2
			var lr := Rect2(gr.position - global_position, gr.size)
			if lr.size.x <= 1.0 or lr.size.y <= 1.0 or lr.size.y > max_bar_h:
				continue
			if lr.end.x < px0 or lr.position.x > px1:
				continue
			if lr.position.y >= mid_y:
				eff_bot = minf(eff_bot, lr.position.y - 6.0)
			elif lr.end.y <= mid_y:
				eff_top = maxf(eff_top, lr.end.y + 6.0)
	var min_y: float = eff_top + ph * 0.5
	var max_y: float = maxf(min_y, eff_bot - ph * 0.5)
	return Vector2(cx, clampf(center.y, min_y, max_y))


func _repulse_lens_markers_and_pills(markers: Array, font: Font, near_w: float) -> void:
	var n: int = markers.size()
	if n == 0:
		return
	var safe_r: Rect2 = _safe_rect()
	var has_safe: bool = safe_r.size.x > 40.0 and safe_r.size.y > 40.0
	var safe_inner: Rect2 = safe_r.grow(-4.0) if has_safe else Rect2()
	var orig_pos: Array[Vector2] = []
	var radii: Array[float] = []
	orig_pos.resize(n)
	radii.resize(n)
	for i in n:
		var m: Dictionary = markers[i] as Dictionary
		orig_pos[i] = m["pos"] as Vector2
		var base_r: float = float(m.get("radius", m.get("radius_px", 19.0)))
		var med_r: float = clampf(base_r * 2.0 * lerpf(0.92, 1.14, near_w), AliveLayer.MEDALLION_MIN_DIAMETER_PX, AliveLayer.MEDALLION_MAX_DIAMETER_PX) * 0.5
		radii[i] = med_r

	# Pass 1: Gentle 2D screen-space medallion separation (bounded <= 22 px so markers stay anchored to their locale).
	var max_shift: float = 22.0
	for _iter in 5:
		var any_moved: bool = false
		for i in n:
			var mi: Dictionary = markers[i] as Dictionary
			var pi: Vector2 = mi["pos"] as Vector2
			for j in range(i + 1, n):
				var mj: Dictionary = markers[j] as Dictionary
				var pj: Vector2 = mj["pos"] as Vector2
				var min_d: float = radii[i] + radii[j] + 4.0
				var delta: Vector2 = pj - pi
				var d: float = delta.length()
				if d < min_d:
					var dir: Vector2 = delta / d if d > 0.01 else Vector2(1.0, 0.0)
					var push: float = (min_d - d) * 0.52
					var next_i: Vector2 = pi - dir * push
					var next_j: Vector2 = pj + dir * push
					if next_i.distance_to(orig_pos[i]) > max_shift:
						next_i = orig_pos[i] + (next_i - orig_pos[i]).normalized() * max_shift
					if next_j.distance_to(orig_pos[j]) > max_shift:
						next_j = orig_pos[j] + (next_j - orig_pos[j]).normalized() * max_shift
					pi = next_i
					mi["pos"] = pi
					mj["pos"] = next_j
					any_moved = true
		if not any_moved:
			break
	for i in n:
		var m: Dictionary = markers[i] as Dictionary
		var pos: Vector2 = m["pos"] as Vector2
		var hr: Rect2 = m["hit_rect"] as Rect2
		m["hit_rect"] = Rect2(pos - hr.size * 0.5, hr.size)

	# Pass 2: 2D pill-rect collision rejection & repulsion so adjacent pills (e.g. `3 NA` vs `1 NA · 2 KD`) never overlap
	# and every pill stays strictly inside `_safe_rect()` and clear of bottom HUD legend / toolbar chrome.
	var med_rects: Array[Rect2] = []
	med_rects.resize(n)
	for i in n:
		var pos: Vector2 = (markers[i] as Dictionary)["pos"] as Vector2
		var rr: float = radii[i] + 2.0
		med_rects[i] = Rect2(pos - Vector2(rr, rr), Vector2(rr * 2.0, rr * 2.0))
	var placed_pills: Array[Rect2] = []
	for i in n:
		var m: Dictionary = markers[i] as Dictionary
		var ptxt: String = AliveLayer._clean_count_badge_text(m.get("count_badge", ""))
		if ptxt == "":
			ptxt = AliveLayer._clean_badge_text(m.get("badge", ""))
		if ptxt == "":
			continue
		var pos: Vector2 = m["pos"] as Vector2
		var rr: float = radii[i]
		var est_r: Rect2 = AliveLayer._measure_brass_pill_rect(font, pos, ptxt)
		var pw: float = est_r.size.x
		var ph: float = est_r.size.y
		var candidates: Array[Vector2] = [
			pos + Vector2(0.0, rr + 10.5),
			pos + Vector2(0.0, -rr - 10.5),
			pos + Vector2(rr + pw * 0.5 + 5.0, 0.0),
			pos + Vector2(-rr - pw * 0.5 - 5.0, 0.0),
			pos + Vector2(rr * 0.7 + pw * 0.4, -rr - 12.0),
			pos + Vector2(-rr * 0.7 - pw * 0.4, -rr - 12.0),
			pos + Vector2(rr * 0.7 + pw * 0.4, rr + 12.0),
			pos + Vector2(-rr * 0.7 - pw * 0.4, rr + 12.0),
			pos + Vector2(0.0, -rr - ph - 14.0),
			pos + Vector2(0.0, rr + ph + 14.0),
		]
		var chosen: Vector2 = candidates[0]
		var best_ov: float = INF
		for cand in candidates:
			var raw_cr := Rect2(cand - Vector2(pw * 0.5, ph * 0.5), Vector2(pw, ph))
			var cr: Rect2 = raw_cr.grow(2.0)
			var ov: float = 0.0
			if has_safe:
				if (
					raw_cr.position.x < safe_inner.position.x
					or raw_cr.end.x > safe_inner.end.x
					or raw_cr.position.y < safe_inner.position.y
					or raw_cr.end.y > safe_inner.end.y
				):
					ov += 100000.0
			if _rect_blocked_by_hud(cr):
				ov += 100000.0
			for pr in placed_pills:
				var inter: Rect2 = cr.intersection(pr)
				if inter.size.x > 0.0 and inter.size.y > 0.0:
					ov += inter.size.x * inter.size.y
			for mi2 in n:
				if mi2 == i:
					continue
				var inter_m: Rect2 = cr.intersection(med_rects[mi2])
				if inter_m.size.x > 0.0 and inter_m.size.y > 0.0:
					ov += inter_m.size.x * inter_m.size.y * 0.8
			if ov <= 0.0:
				chosen = cand
				best_ov = 0.0
				break
			if ov < best_ov:
				best_ov = ov
				chosen = cand
		if has_safe:
			chosen = _clamp_pill_center_to_safe_and_hud(chosen, pw, ph, safe_r)
		m["pill_pos"] = chosen
		placed_pills.append(Rect2(chosen - Vector2(pw * 0.5, ph * 0.5), Vector2(pw, ph)).grow(2.0))


func _rect_blocked_by_hud(local_r: Rect2) -> bool:
	if _blocked.is_empty():
		return false
	var global_r := Rect2(global_position + local_r.position, local_r.size)
	for z in _blocked:
		if z is Rect2 and (z as Rect2).intersects(global_r):
			return true
	return false


func _rebuild_strategic_overlays() -> void:
	_prepared_lens_links.clear()
	_prepared_lens_markers.clear()
	_prepared_happenings.clear()
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	var w: float = near_weight()
	var has_vp: bool = size.x > 0.0 and size.y > 0.0
	var vp_rect := Rect2(Vector2(-80.0, -60.0), size + Vector2(160.0, 120.0))
	var safe_r: Rect2 = _safe_rect()
	var clamp_r: Rect2 = AliveLayer._arc_clamp_bounds(self, safe_r)
	var has_clamp: bool = clamp_r.size.x > 0.0 and clamp_r.size.y > 0.0

	# 1. Strategic lens links (trade flows, severed routes, war frontlines, diplomatic arcs) — shallow copies only.
	if is_strategic_lens(_province_mode) and not _lens_trade_links.is_empty():
		var pair_seen: Dictionary = {}
		for raw_lk in _lens_trade_links:
			if not (raw_lk is Dictionary):
				continue
			var lk: Dictionary = raw_lk as Dictionary
			var t_a: Vector2 = _coerce_overlay_tile_vec2(lk.get("from_tile", null))
			var t_b: Vector2 = _coerce_overlay_tile_vec2(lk.get("to_tile", null))
			if t_a.x < 0.0 and str(lk.get("from_place_id", "")) != "":
				var fpos: Vector2 = _resolve_overlay_local_pos({"place_id": str(lk.get("from_place_id", ""))})
				if fpos.x > -9000.0:
					t_a = (fpos - org) / maxf(sc, 0.001)
			if t_b.x < 0.0 and str(lk.get("to_place_id", "")) != "":
				var tpos: Vector2 = _resolve_overlay_local_pos({"place_id": str(lk.get("to_place_id", ""))})
				if tpos.x > -9000.0:
					t_b = (tpos - org) / maxf(sc, 0.001)
			if t_a.x < 0.0 or t_b.x < 0.0:
				continue
			var p_a: Vector2 = org + t_a * sc
			var p_b: Vector2 = org + t_b * sc
			if p_a.distance_to(p_b) < 6.0:
				continue
			var pair_key: String = "%d,%d|%d,%d" % [
				mini(roundi(t_a.x), roundi(t_b.x)),
				mini(roundi(t_a.y), roundi(t_b.y)),
				maxi(roundi(t_a.x), roundi(t_b.x)),
				maxi(roundi(t_a.y), roundi(t_b.y)),
			]
			var seen_n: int = int(pair_seen.get(pair_key, 0))
			pair_seen[pair_key] = seen_n + 1
			var arch_sign: float = float(lk.get("arch_sign", 0.0))
			if arch_sign == 0.0 and seen_n > 0:
				arch_sign = 1.0 if (seen_n % 2 == 1) else -1.0
			var kind: String = str(lk.get("kind", "")).strip_edges().to_lower()
			var arch_ratio: float = 0.18 if kind == "war_front" else (0.14 if kind in ["ally", "rival", "vassal"] else 0.16)
			var ctrl: Vector2 = AliveLayer.bezier_control_point(p_a, p_b, arch_ratio, arch_sign)
			if has_clamp:
				ctrl = AliveLayer._clamp_bezier_control(p_a, ctrl, p_b, clamp_r)
			var mid_pt: Vector2 = AliveLayer.eval_quad_bezier(p_a, ctrl, p_b, 0.5)
			if has_clamp:
				mid_pt.y = clampf(mid_pt.y, clamp_r.position.y, clamp_r.end.y)
			var hit_w: float = 48.0 if kind == "war_front" else 64.0
			var hit_h: float = 48.0 if kind == "war_front" else 28.0
			var entry: Dictionary = lk.duplicate(false)
			entry["p_a"] = p_a
			entry["p_b"] = p_b
			entry["arch_sign"] = arch_sign
			entry["mid_pt"] = mid_pt
			entry["hit_rect"] = Rect2(mid_pt - Vector2(hit_w * 0.5, hit_h * 0.5), Vector2(hit_w, hit_h))
			entry["raw"] = lk
			_prepared_lens_links.append(entry)

	# 2. Strategic lens medallion / ring markers (shallow copies + drama 28px cluster merge + 2D repulsion).
	if is_strategic_lens(_province_mode) and not _lens_markers.is_empty():
		for raw_m in _lens_markers:
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = raw_m as Dictionary
			if float(m.get("min_near_weight", 0.0)) > w:
				continue
			var pos: Vector2 = _resolve_overlay_local_pos(m)
			if pos.x < -9000.0:
				continue
			if has_vp and not vp_rect.has_point(pos):
				continue
			# Merge co-located Live Drama markers within 28 px screen distance into one marker with true cluster count.
			if _province_mode == MODE_HAPPENINGS:
				var merged: bool = false
				var add_cnt: int = maxi(1, int(m.get("_count", int(str(m.get("count_badge", "1"))) if str(m.get("count_badge", "")).is_valid_int() else 1)))
				for existing_v in _prepared_lens_markers:
					var ex: Dictionary = existing_v as Dictionary
					if (ex["pos"] as Vector2).distance_to(pos) <= 28.0:
						var old_cnt: int = maxi(1, int(ex.get("_count", 1)))
						var new_cnt: int = old_cnt + add_cnt
						ex["_count"] = new_cnt
						ex["count_badge"] = str(new_cnt) if new_cnt > 1 else ""
						var sum_p: Vector2 = (ex.get("_sum_pos", ex["pos"]) as Vector2) + pos
						var sites_n: int = int(ex.get("_sites_n", 1)) + 1
						ex["_sum_pos"] = sum_p
						ex["_sites_n"] = sites_n
						var avg_p: Vector2 = sum_p / float(sites_n)
						ex["pos"] = avg_p
						var hr0: Rect2 = ex["hit_rect"] as Rect2
						ex["hit_rect"] = Rect2(avg_p - hr0.size * 0.5, hr0.size)
						var ex_lines: Array = Array(ex.get("lines", []))
						if ex_lines.is_empty():
							var first_lbl: String = str(ex.get("label", "")).strip_edges()
							if first_lbl != "":
								ex_lines.append(first_lbl)
						var next_lbl: String = str(m.get("label", "")).strip_edges()
						if next_lbl != "" and not ex_lines.has(next_lbl) and ex_lines.size() < 6:
							ex_lines.append(next_lbl)
						ex["lines"] = ex_lines
						merged = true
						break
				if merged:
					continue
			var med_id: String = str(m.get("medallion", "")).strip_edges()
			var hit_d: float = 42.0 if med_id != "" else clampf(float(m.get("radius", m.get("radius_px", 16.0))) * 2.0, 28.0, 48.0)
			var hit_r := Rect2(pos - Vector2(hit_d * 0.5, hit_d * 0.5), Vector2(hit_d, hit_d))
			var entry: Dictionary = m.duplicate(false)
			entry["pos"] = pos
			entry["_sum_pos"] = pos
			entry["_sites_n"] = 1
			var init_cnt: int = maxi(1, int(m.get("_count", int(str(m.get("count_badge", "1"))) if str(m.get("count_badge", "")).is_valid_int() else 1)))
			entry["_count"] = init_cnt
			entry["hit_rect"] = hit_r
			entry["raw"] = m
			_prepared_lens_markers.append(entry)
		_repulse_lens_markers_and_pills(_prepared_lens_markers, get_theme_default_font(), w)

	# 3. Persistent live world happenings beacons (top 10 non-overlapping pins on Terrain or World Happenings lens).
	var show_happenings: bool = (
		not _world_happenings_raw.is_empty()
		and (
			_province_mode == MODE_HAPPENINGS
			or (_province_mode == MODE_TERRAIN and _world_happenings_show_on_terrain)
		)
	)
	if show_happenings:
		var indexed_h: Array = []
		indexed_h.resize(_world_happenings_raw.size())
		for hi in _world_happenings_raw.size():
			indexed_h[hi] = [hi, _world_happenings_raw[hi]]
		indexed_h.sort_custom(
			func(a: Array, b: Array) -> bool:
				var da: Dictionary = a[1] as Dictionary if a[1] is Dictionary else {}
				var db: Dictionary = b[1] as Dictionary if b[1] is Dictionary else {}
				var wa: float = float(da.get("weight", da.get("priority", 0.0)))
				var wb: float = float(db.get("weight", db.get("priority", 0.0)))
				if absf(wa - wb) > 1e-6:
					return wa > wb
				return int(a[0]) < int(b[0])
		)
		var placed_pts: Array[Vector2] = []
		for pair_h in indexed_h:
			if _prepared_happenings.size() >= WORLD_HAPPENINGS_CAP:
				break
			var raw_h: Variant = (pair_h as Array)[1]
			if not (raw_h is Dictionary):
				continue
			var h: Dictionary = raw_h as Dictionary
			var pos: Vector2 = _resolve_overlay_local_pos(h)
			if pos.x < -9000.0:
				continue
			if has_vp and not safe_r.grow(16.0).has_point(pos):
				continue
			var overlaps: bool = false
			for prev in placed_pts:
				if prev.distance_to(pos) < WORLD_HAPPENINGS_MIN_SEP_PX:
					overlaps = true
					break
			if overlaps:
				continue
			var kind: String = str(h.get("kind", "")).strip_edges()
			var med_id: String = str(h.get("medallion", "")).strip_edges()
			if med_id == "":
				med_id = _default_medallion_for_kind(kind)
			var base_r: float = clampf(float(h.get("radius", lerpf(18.0, 21.0, w))), 17.0, 22.0)
			var hit_d: float = maxf(36.0, base_r * 2.0)
			var hit_r := Rect2(pos - Vector2(hit_d * 0.5, hit_d * 0.5), Vector2(hit_d, hit_d))
			if _rect_blocked_by_hud(hit_r):
				continue
			var ring_col: Color = (
				h["ring_color"] as Color
				if (h.has("ring_color") and h["ring_color"] is Color)
				else _default_accent_for_kind(kind, _colourblind)
			)
			var entry: Dictionary = h.duplicate(false)
			entry["pos"] = pos
			entry["medallion"] = med_id
			entry["radius"] = base_r
			entry["pulse"] = bool(h.get("pulse", true))
			entry["ring_color"] = ring_col
			entry["hit_rect"] = hit_r
			entry["raw"] = h
			_prepared_happenings.append(entry)
			placed_pts.append(pos)

	_rebuild_season_callouts()
	_validate_overlay_hover()


func _rebuild_season_callouts() -> void:
	_prepared_callouts.clear()
	if _season_callouts_raw.is_empty() or _modal_occluded:
		return
	var cap: int = SEASON_CALLOUT_MAX_1080P if (size.y >= 900.0 or size.x >= 1600.0) else SEASON_CALLOUT_MAX_720P
	var safe_r: Rect2 = _safe_rect()
	var margin: float = 8.0
	var inner_r := Rect2(
		safe_r.position + Vector2(margin, margin),
		Vector2(maxf(SEASON_CALLOUT_WIDTH + 8.0, safe_r.size.x - margin * 2.0), maxf(SEASON_CALLOUT_HEIGHT + 8.0, safe_r.size.y - margin * 2.0))
	)
	var font: Font = get_theme_default_font()

	for raw_item in _season_callouts_raw:
		if _prepared_callouts.size() >= cap:
			break
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item as Dictionary
		var d: Dictionary = item.get("raw", {}) as Dictionary
		var anchor: Vector2 = _resolve_overlay_local_pos(d)
		if anchor.x < -9000.0:
			anchor = safe_r.get_center()
		var kind: String = str(d.get("kind", "")).strip_edges()
		var med_id: String = str(d.get("medallion", "")).strip_edges()
		if med_id == "":
			med_id = _default_medallion_for_kind(kind)
		var accent: Color = (
			d["accent_color"] as Color
			if (d.has("accent_color") and d["accent_color"] is Color)
			else (
				d["ring_color"] as Color
				if (d.has("ring_color") and d["ring_color"] is Color)
				else _default_accent_for_kind(kind, _colourblind)
			)
		)
		var title_s: String = str(d.get("title", d.get("label", d.get("badge", "")))).strip_edges()
		var sub_s: String = str(d.get("subtitle", d.get("summary", ""))).strip_edges()
		var pw: float = SEASON_CALLOUT_WIDTH
		if font != null and title_s != "":
			var tw: float = font.get_string_size(title_s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12).x
			var sw: float = font.get_string_size(sub_s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x if sub_s != "" else 0.0
			pw = clampf(maxf(tw, sw) + 64.0, 176.0, 276.0)
		var ph: float = SEASON_CALLOUT_HEIGHT if sub_s != "" else 36.0
		var px: float = clampf(anchor.x - pw * 0.5, inner_r.position.x, maxf(inner_r.position.x, inner_r.end.x - pw))
		var py: float = clampf(anchor.y - ph - 18.0, inner_r.position.y, maxf(inner_r.position.y, inner_r.end.y - ph))
		_prepared_callouts.append({
			"anchor": anchor,
			"pill_rect": Rect2(Vector2(px, py), Vector2(pw, ph)),
			"title": title_s,
			"subtitle": sub_s,
			"badge": str(d.get("badge", "")).strip_edges(),
			"medallion": med_id,
			"accent_color": accent,
			"age": float(item.get("age", 0.0)),
			"duration": float(item.get("duration", SEASON_CALLOUT_DURATION_S)),
			"raw": d,
		})

	# Screen-space vertical overlap repulsion + strict re-clamping inside _safe_rect().
	var v_gap: float = 6.0
	for _iter in 4:
		var moved: bool = false
		for i in _prepared_callouts.size():
			var ri: Rect2 = (_prepared_callouts[i] as Dictionary)["pill_rect"] as Rect2
			for j in range(i + 1, _prepared_callouts.size()):
				var rj: Rect2 = (_prepared_callouts[j] as Dictionary)["pill_rect"] as Rect2
				if ri.grow(2.0).intersects(rj):
					var push: float = ((ri.size.y + rj.size.y) * 0.5 + v_gap) - absf(rj.get_center().y - ri.get_center().y)
					if push > 0.0:
						var half_p: float = push * 0.5 + 1.0
						if ri.get_center().y <= rj.get_center().y:
							ri.position.y -= half_p
							rj.position.y += half_p
						else:
							ri.position.y += half_p
							rj.position.y -= half_p
						ri.position.y = clampf(ri.position.y, inner_r.position.y, maxf(inner_r.position.y, inner_r.end.y - ri.size.y))
						rj.position.y = clampf(rj.position.y, inner_r.position.y, maxf(inner_r.position.y, inner_r.end.y - rj.size.y))
						(_prepared_callouts[i] as Dictionary)["pill_rect"] = ri
						(_prepared_callouts[j] as Dictionary)["pill_rect"] = rj
						moved = true
		if not moved:
			break

	# Auto-hide any floating callout covered by a Z6 panel or blocked HUD zone.
	if not _blocked.is_empty():
		var visible_callouts: Array = []
		for c in _prepared_callouts:
			var pr: Rect2 = (c as Dictionary)["pill_rect"] as Rect2
			if not _rect_blocked_by_hud(pr):
				visible_callouts.append(c)
		_prepared_callouts = visible_callouts


func _tick_season_callouts(delta: float) -> bool:
	if _season_callouts_raw.is_empty():
		return false
	var hovered_raw: Dictionary = {}
	if _hover_overlay_kind == "callout" and _hover_overlay_idx >= 0 and _hover_overlay_idx < _prepared_callouts.size():
		hovered_raw = (_prepared_callouts[_hover_overlay_idx] as Dictionary).get("raw", {}) as Dictionary
	var kept: Array = []
	for item in _season_callouts_raw:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item as Dictionary
		var is_hov: bool = not hovered_raw.is_empty() and d.get("raw", null) == hovered_raw
		if not is_hov:
			d["age"] = float(d.get("age", 0.0)) + delta
		if float(d.get("age", 0.0)) < float(d.get("duration", SEASON_CALLOUT_DURATION_S)):
			kept.append(d)
	_season_callouts_raw = kept
	_rebuild_season_callouts()
	_validate_overlay_hover()
	_sync_alive_strategic_overlays()
	if _alive == null:
		queue_redraw()
	return not _season_callouts_raw.is_empty()


func _sync_alive_strategic_overlays() -> void:
	if _alive == null:
		return
	if _prepared_lens_links.is_empty() and _prepared_lens_markers.is_empty():
		_alive.clear_strategic_overlay()
	else:
		_alive.set_strategic_overlay(_prepared_lens_links, _prepared_lens_markers, _colourblind)
	_alive.set_world_happenings_overlay(_prepared_happenings, _colourblind)
	_alive.set_season_callouts_overlay(_prepared_callouts)
	_alive.set_strategic_hover(_hover_overlay_kind, _hover_overlay_idx, _active_lens_sect_id())


func _validate_overlay_hover() -> void:
	var n: int = 0
	match _hover_overlay_kind:
		"callout":
			n = _prepared_callouts.size()
		"happening":
			n = _prepared_happenings.size()
		"lens_marker":
			n = _prepared_lens_markers.size()
		"lens_link":
			n = _prepared_lens_links.size()
	if _hover_overlay_kind != "" and (_hover_overlay_idx < 0 or _hover_overlay_idx >= n):
		_hover_overlay_kind = ""
		_hover_overlay_idx = -1
		_hover_overlay_sig = ""


func _clear_overlay_hover() -> void:
	if _hover_overlay_kind == "" and _hover_overlay_idx < 0:
		return
	_hover_overlay_kind = ""
	_hover_overlay_idx = -1
	_hover_overlay_sig = ""
	if _alive != null:
		_alive.set_strategic_hover("", -1, _active_lens_sect_id())


func _season_callout_index_at(local_pos: Vector2) -> int:
	for i in range(_prepared_callouts.size() - 1, -1, -1):
		var c: Dictionary = _prepared_callouts[i] as Dictionary
		var r: Rect2 = c.get("pill_rect", Rect2()) as Rect2
		if r.grow(2.0).has_point(local_pos):
			return i
	return -1


func _lens_marker_index_at(local_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_d2: float = INF
	for i in _prepared_lens_markers.size():
		var m: Dictionary = _prepared_lens_markers[i] as Dictionary
		var r: Rect2 = m.get("hit_rect", Rect2()) as Rect2
		if r.has_point(local_pos):
			var cpos: Vector2 = m.get("pos", r.get_center()) as Vector2
			var d2: float = cpos.distance_squared_to(local_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i
	return best_idx


func _happening_beacon_index_at(local_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_d2: float = INF
	for i in _prepared_happenings.size():
		var h: Dictionary = _prepared_happenings[i] as Dictionary
		var r: Rect2 = h.get("hit_rect", Rect2()) as Rect2
		if r.has_point(local_pos):
			var cpos: Vector2 = h.get("pos", r.get_center()) as Vector2
			var d2: float = cpos.distance_squared_to(local_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i
	return best_idx


func _lens_link_index_at(local_pos: Vector2) -> int:
	var best_idx: int = -1
	var best_d2: float = INF
	var active_sid: String = _active_lens_sect_id()
	for i in _prepared_lens_links.size():
		var lk: Dictionary = _prepared_lens_links[i] as Dictionary
		var lens_tag: String = str(lk.get("lens", "")).strip_edges().to_lower()
		var kind_s: String = str(lk.get("kind", "")).strip_edges().to_lower()
		if lens_tag == "sect_influence" or kind_s in ["ally", "rival", "vassal"]:
			if active_sid != "":
				var fid: String = str(lk.get("from_id", "")).strip_edges()
				var tid: String = str(lk.get("to_id", "")).strip_edges()
				if fid != active_sid and tid != active_sid:
					continue
			elif lk.has("default_visible") and not bool(lk.get("default_visible", false)):
				continue
		var r: Rect2 = lk.get("hit_rect", Rect2()) as Rect2
		if r.has_point(local_pos):
			var cpos: Vector2 = lk.get("mid_pt", r.get_center()) as Vector2
			var d2: float = cpos.distance_squared_to(local_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i
	return best_idx


func _interactive_overlay_at(local_pos: Vector2) -> Array:
	var ci: int = _season_callout_index_at(local_pos)
	if ci >= 0:
		return ["callout", ci]
	var mi: int = _lens_marker_index_at(local_pos)
	if mi >= 0:
		return ["lens_marker", mi]
	var hi: int = _happening_beacon_index_at(local_pos)
	if hi >= 0:
		return ["happening", hi]
	var li: int = _lens_link_index_at(local_pos)
	if li >= 0:
		return ["lens_link", li]
	return ["", -1]


func _overlay_payload_for(kind: String, idx: int) -> Dictionary:
	var arr: Array = []
	match kind:
		"callout":
			arr = _prepared_callouts
		"happening":
			arr = _prepared_happenings
		"lens_marker":
			arr = _prepared_lens_markers
		"lens_link":
			arr = _prepared_lens_links
	if idx < 0 or idx >= arr.size():
		return {}
	var item: Dictionary = arr[idx] as Dictionary
	var raw: Dictionary = (item.get("raw", item) as Dictionary).duplicate(true)
	if item.has("lines") and item["lines"] is Array and not (item["lines"] as Array).is_empty():
		raw["lines"] = (item["lines"] as Array).duplicate()
	if item.has("count_badge"):
		raw["count_badge"] = item["count_badge"]
	raw["_overlay_kind"] = kind
	return raw


func _overlay_tooltip_for(kind: String, idx: int) -> Dictionary:
	var raw: Dictionary = _overlay_payload_for(kind, idx)
	if raw.is_empty():
		return {}
	var custom_tip: Variant = raw.get("tooltip", null)
	if custom_tip is Dictionary and not (custom_tip as Dictionary).is_empty():
		return (custom_tip as Dictionary).duplicate(true)
	var title: String = str(raw.get("title", raw.get("label", raw.get("badge", "")))).strip_edges()
	if title == "":
		var pid: String = str(raw.get("place_id", "")).strip_edges()
		if pid != "" and _place_by_id.has(pid):
			title = str((_place_by_id[pid] as Dictionary).get("name", pid))
	if title == "":
		title = str(raw.get("kind", kind)).replace("_", " ").capitalize()
	var lines: Array = []
	var raw_lines: Variant = raw.get("lines", null)
	if raw_lines is Array:
		for rl in raw_lines:
			var s: String = str(rl).strip_edges()
			if s != "":
				lines.append(s)
	if lines.is_empty():
		var sub: String = str(raw.get("subtitle", raw.get("summary", ""))).strip_edges()
		if sub != "":
			lines.append(sub)
		if custom_tip is String and str(custom_tip).strip_edges() != "":
			lines.append(str(custom_tip).strip_edges())
		var flow_lt: float = float(raw.get("flow_lt", 0.0))
		if flow_lt > 0.0:
			lines.append("%s" % AliveLayer._format_flow_lt(flow_lt))
	var tip: Dictionary = {
		"id": "overlay:%s:%d:%s" % [kind, idx, str(raw.get("id", raw.get("place_id", title)))],
		"title": title,
		"lines": lines,
	}
	var fact_s: String = str(raw.get("fact", raw.get("count_badge", raw.get("badge", "")))).strip_edges()
	if fact_s != "" and fact_s != title:
		tip["fact"] = fact_s
	return tip


# Grand-Sim lens pins & `+N` badges render in a dedicated late pass inside `_draw_map()`
# strictly ABOVE 3D city/pavilion sprites, sect labels, and province labels.


## Returns the number of visible strategic lens `+N` / `#N` cluster badges overlapping any 3D seat
## icon, sect label bounding box, or previously placed badge (target `0` for `capture_grand_sim_v2_p4.gd`).
func count_occluded_cluster_badges() -> int:
	if not is_grand_sim_lens(_province_mode) or _gsl_pins.is_empty():
		return 0
	var font: Font = get_theme_default_font()
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	var view := Rect2(Vector2(-160.0, -80.0), size + Vector2(320.0, 160.0))
	var occluders: Array[Rect2] = _collect_live_gsl_occluders()
	var nw_scale: float = lerpf(0.92, 1.16, near_weight())
	var placed: Array[Rect2] = []
	var occluded: int = 0
	for i in _gsl_pins.size():
		if _gsl_has_tile[i] == 0:
			continue
		var btxt: String = _gsl_badge[i]
		if btxt == "":
			continue
		var base_pos: Vector2 = org + _gsl_tile[i] * sc
		if size.x > 0.0 and not view.has_point(base_pos):
			continue
		var rad: float = _gsl_radius[i] * nw_scale
		var pin_pos: Vector2 = _resolve_gsl_pin_offset(base_pos, occluders, rad)
		var tw_b: float = font.get_string_size(btxt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x if font != null else float(btxt.length()) * 6.0
		var pw_b: float = tw_b + 8.0
		var ph_b: float = 15.0
		var br: Rect2 = _resolve_gsl_badge_rect(pin_pos, rad, pw_b, ph_b, occluders, placed)
		placed.append(br)
		if _rect_overlaps_any(br, occluders):
			occluded += 1
	return occluded


## Returns the number of visible continental sect-name labels covered by a place/city/pavilion icon
## or a strategic lens pin disc.
func count_occluded_sect_labels() -> int:
	var labels: Array[Rect2] = _drawn_sect_label_rects
	if labels.is_empty() and _region_font != null and near_weight() < 1.0:
		var orig: Vector2 = _origin()
		var view := Rect2(Vector2.ZERO, size).grow(64.0)
		for plan in _ensure_realm_world_layout(_region_font):
			var wb: Rect2 = plan.world_box
			var sbox := Rect2(wb.position + orig, wb.size)
			if size.x <= 0.0 or view.intersects(sbox):
				labels.append(sbox)
	if labels.is_empty(): return 0
	var occluded: int = 0
	for lrect in labels:
		if not _sect_labels_drawn_above_icons and not _drawn_place_icon_rects.is_empty() and _rect_overlaps_any(lrect, _drawn_place_icon_rects):
			occluded += 1; continue
		if (not _gsl_drawn_pin_rects.is_empty() and _rect_overlaps_any(lrect, _gsl_drawn_pin_rects)) or (not _drawn_traveler_pin_rects.is_empty() and _rect_overlaps_any(lrect, _drawn_traveler_pin_rects)):
			occluded += 1
	return occluded


func _collect_live_gsl_occluders() -> Array[Rect2]:
	if not _gsl_occluder_rects.is_empty():
		return _gsl_occluder_rects
	var out: Array[Rect2] = []
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	var w: float = near_weight()
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	for p in _places_sorted:
		if str(p.get("kind", "")) == "great_seat":
			var at_s: Vector2 = _marker_at(p)
			var full_s: float = _place_symbol_side(p)
			var d_s: float = lerpf(far_seat_px, full_s, w) if full_s > 0.0 else far_seat_px
			out.append(Rect2(at_s - Vector2(d_s * 0.44, d_s * 0.84), Vector2(d_s * 0.88, d_s * 0.84)))
	if _region_font != null and not _realms.is_empty():
		for plan in _ensure_realm_world_layout(_region_font):
			var wb: Rect2 = plan.world_box
			out.append(Rect2(wb.position + org, wb.size))
	return out


func _resolve_gsl_pin_offset(base_pos: Vector2, occluders: Array[Rect2], pin_rad: float = 0.0) -> Vector2:
	var active_rects: Array[Rect2] = occluders
	if _province_mode in [MODE_SECT_REALMS, MODE_LIVE_DRAMAS]:
		active_rects = _gsl_sect_label_rects.duplicate()
		active_rects.append_array(_drawn_sprite_rects)
	elif not (_province_mode in [MODE_LEGACY_RUINS, MODE_TITANS_RELICS]):
		return base_pos
	else:
		active_rects = occluders.duplicate()
		for sr_o in _drawn_sprite_rects:
			if not active_rects.has(sr_o): active_rects.append(sr_o)
	return preload("res://src/ui/widgets/map_label_avoidance.gd").nudge_point_clear(base_pos, active_rects, maxf(6.0, pin_rad + 6.0), size)


func _clamp_gsl_badge_rect(r: Rect2, pw: float, ph: float) -> Rect2:
	if size.x <= 40.0 or size.y <= 40.0:
		return r
	var max_y: float = size.y - maxf(6.0, _safe_margins.w + 4.0) - ph
	var rx: float = clampf(r.position.x, 6.0, maxf(6.0, size.x - pw - 6.0))
	if _bottom_legend_rect.size.x > 1.0 and _bottom_legend_rect.size.y > 1.0:
		var leg_pad: Rect2 = _bottom_legend_rect.grow(4.0)
		if rx + pw > leg_pad.position.x and rx < leg_pad.end.x:
			max_y = minf(max_y, leg_pad.position.y - ph)
	return Rect2(rx, clampf(r.position.y, 6.0, maxf(6.0, max_y)), pw, ph)


func _resolve_gsl_badge_rect(
	pin_pos: Vector2, pin_rad: float, pw: float, ph: float, occluders: Array[Rect2], placed: Array[Rect2]
) -> Rect2:
	var has_leg: bool = _bottom_legend_rect.size.x > 1.0 and _bottom_legend_rect.size.y > 1.0
	var leg_pad: Rect2 = _bottom_legend_rect.grow(4.0) if has_leg else Rect2()
	var def_r: Rect2 = _clamp_gsl_badge_rect(Rect2(pin_pos.x - pw * 0.5, pin_pos.y - pin_rad - ph - 2.0, pw, ph), pw, ph)
	var def_hits_leg: bool = has_leg and def_r.intersects(leg_pad)
	if not def_hits_leg and not _rect_overlaps_any(def_r, occluders) and not _rect_overlaps_any(def_r, placed):
		return def_r
	const ANGLES := [-PI * 0.5, -PI * 0.25, 0.0, PI * 0.25, PI * 0.5, PI * 0.75, PI, -PI * 0.75]
	var best_r: Rect2 = def_r
	var best_area: float = _overlap_area_sum(def_r, occluders) + _overlap_area_sum(def_r, placed) * 2.0 + (_overlap_area_sum(def_r, [leg_pad]) * 4.0 if has_leg else 0.0)
	for extra_px in [14.0, 22.0, 32.0, 44.0]:
		var orbit: float = pin_rad + ph * 0.5 + extra_px
		for ang in ANGLES:
			var cand: Rect2 = _clamp_gsl_badge_rect(Rect2(pin_pos.x + cos(ang) * orbit - pw * 0.5, pin_pos.y + sin(ang) * (orbit * 0.85) - ph * 0.5, pw, ph), pw, ph)
			var area: float = _overlap_area_sum(cand, occluders) + _overlap_area_sum(cand, placed) * 2.0 + (_overlap_area_sum(cand, [leg_pad]) * 4.0 if has_leg else 0.0)
			if area <= 0.01:
				return cand
			if area < best_area:
				best_area = area
				best_r = cand
	return best_r


static func _rect_overlaps_any(r: Rect2, list: Array[Rect2]) -> bool:
	for o in list:
		if r.intersects(o):
			return true
	return false


static func _overlap_area_sum(r: Rect2, list: Array[Rect2]) -> float:
	var total: float = 0.0
	for o in list:
		var inter: Rect2 = r.intersection(o)
		if inter.size.x > 0.0 and inter.size.y > 0.0:
			total += inter.size.x * inter.size.y
	return total


## Draws pre-cached Grand-Sim v2 strategic lens pins strictly above 3D seat sprites and sect labels,
## with a dedicated second pass for `+N` / `#N` cluster pills and deterministic radial collision offset.
func _draw_grand_sim_lens_pins(font: Font, sc: float, org: Vector2, view: Rect2) -> void:
	var n: int = _gsl_pins.size()
	if n == 0:
		_gsl_last_occluded_badges = 0
		return
	var nw_scale: float = lerpf(0.92, 1.16, near_weight())
	var rm_active: bool = is_reduced_motion_active()
	var pulse_wave: float = 0.0 if rm_active else (0.5 + 0.5 * sin(_gsl_pulse_phase))
	var ink_outer := Color(0.11, 0.07, 0.05, 0.92)
	var bone_hi := Color("#E8D9B5", 0.96)
	var pill_bg := Color(0.14, 0.09, 0.06, 0.94)
	var pill_fg := Color("#FFF4D8", 1.0)
	_gsl_pin_screen_pos_cache.resize(n)
	for i in n:
		if _gsl_has_tile[i] == 0:
			_gsl_pin_screen_pos_cache[i] = Vector2(-9999.0, -9999.0)
			continue
		var base_pos: Vector2 = org + _gsl_tile[i] * sc
		var rad: float = _gsl_radius[i] * nw_scale
		var pos: Vector2 = _resolve_gsl_pin_offset(base_pos, _gsl_occluder_rects, rad)
		_gsl_pin_screen_pos_cache[i] = pos
		if not view.has_point(pos):
			continue
		_gsl_drawn_pin_rects.append(Rect2(pos - Vector2(rad + 2.0, rad + 2.0), Vector2((rad + 2.0) * 2.0, (rad + 2.0) * 2.0)))
		var fill_c: Color = _gsl_fill[i]
		var ring_c: Color = _gsl_ring[i]
		var acc_c: Color = _gsl_accent[i]
		var style_k: int = _gsl_style[i]
		var does_pulse: bool = _gsl_pulse[i] == 1
		var hovered: bool = i == _hover_lens_pin_idx

		# Style-specific outer halo / geometric ornament (zero allocations)
		if style_k == _GSL_STYLE_MEDALLION:
			draw_circle(pos, rad + 3.0, Color(ring_c.r, ring_c.g, ring_c.b, 0.24))
			draw_arc(pos, rad + 3.0, 0.0, TAU, 28, acc_c, 1.4, true)
			if rad >= 15.0:
				var sp_in: float = rad + 1.5
				var sp_out: float = rad + 5.5
				draw_line(pos + Vector2(0.0, -sp_in), pos + Vector2(0.0, -sp_out), ring_c, 1.8, true)
				draw_line(pos + Vector2(0.0, sp_in), pos + Vector2(0.0, sp_out), ring_c, 1.8, true)
				draw_line(pos + Vector2(-sp_in, 0.0), pos + Vector2(-sp_out, 0.0), ring_c, 1.8, true)
				draw_line(pos + Vector2(sp_in, 0.0), pos + Vector2(sp_out, 0.0), ring_c, 1.8, true)
			draw_circle(pos, rad + 1.5, ink_outer)
			draw_circle(pos, rad, fill_c)
			draw_arc(pos, rad, 0.0, TAU, 28, ring_c, 2.2, true)
		elif style_k == _GSL_STYLE_HOTSPOT:
			if does_pulse and not rm_active:
				var p_rad: float = rad + 3.0 + pulse_wave * 8.0
				var p_alpha: float = (1.0 - pulse_wave * 0.65) * 0.78
				draw_arc(pos, p_rad, 0.0, TAU, 28, Color(ring_c.r, ring_c.g, ring_c.b, p_alpha), 2.0, true)
				draw_circle(pos, rad + 2.5, Color(ring_c.r, ring_c.g, ring_c.b, 0.16 + pulse_wave * 0.10))
			else:
				draw_circle(pos, rad + 3.5, Color(ring_c.r, ring_c.g, ring_c.b, 0.20))
				draw_arc(pos, rad + 4.5, 0.0, TAU, 28, Color(ring_c.r, ring_c.g, ring_c.b, 0.62), 1.6, true)
			draw_circle(pos, rad + 1.5, ink_outer)
			draw_circle(pos, rad, fill_c)
			draw_arc(pos, rad, 0.0, TAU, 28, ring_c, 2.2, true)
			draw_arc(pos, rad - 2.6, 0.0, TAU, 24, acc_c, 1.1, true)
		elif style_k == _GSL_STYLE_TITAN_BEACON:
			var ray_ext: float = 5.0 + (pulse_wave * 3.0 if (does_pulse and not rm_active) else 0.0)
			var r_in: float = rad + 1.0
			var r_out: float = rad + ray_ext
			var d_in: float = r_in * 0.7071
			var d_out: float = (rad + ray_ext * 0.75) * 0.7071
			draw_circle(pos, rad + 4.0, Color(ring_c.r, ring_c.g, ring_c.b, 0.22))
			draw_line(pos + Vector2(0.0, -r_in), pos + Vector2(0.0, -r_out), ring_c, 2.0, true)
			draw_line(pos + Vector2(0.0, r_in), pos + Vector2(0.0, r_out), ring_c, 2.0, true)
			draw_line(pos + Vector2(-r_in, 0.0), pos + Vector2(-r_out, 0.0), ring_c, 2.0, true)
			draw_line(pos + Vector2(r_in, 0.0), pos + Vector2(r_out, 0.0), ring_c, 2.0, true)
			draw_line(pos + Vector2(-d_in, -d_in), pos + Vector2(-d_out, -d_out), acc_c, 1.5, true)
			draw_line(pos + Vector2(d_in, -d_in), pos + Vector2(d_out, -d_out), acc_c, 1.5, true)
			draw_line(pos + Vector2(-d_in, d_in), pos + Vector2(-d_out, d_out), acc_c, 1.5, true)
			draw_line(pos + Vector2(d_in, d_in), pos + Vector2(d_out, d_out), acc_c, 1.5, true)
			draw_circle(pos, rad + 1.5, ink_outer)
			draw_circle(pos, rad, fill_c)
			draw_arc(pos, rad, 0.0, TAU, 28, ring_c, 2.2, true)
		elif style_k == _GSL_STYLE_RELIC_DIAMOND:
			var dm: float = rad + 4.5 + (pulse_wave * 3.0 if (does_pulse and not rm_active) else 0.0)
			var p_top := pos + Vector2(0.0, -dm)
			var p_right := pos + Vector2(dm, 0.0)
			var p_bot := pos + Vector2(0.0, dm)
			var p_left := pos + Vector2(-dm, 0.0)
			draw_circle(pos, rad + 3.0, Color(ring_c.r, ring_c.g, ring_c.b, 0.22))
			draw_line(p_top, p_right, ring_c, 2.0, true)
			draw_line(p_right, p_bot, ring_c, 2.0, true)
			draw_line(p_bot, p_left, ring_c, 2.0, true)
			draw_line(p_left, p_top, ring_c, 2.0, true)
			draw_circle(pos, rad + 1.0, ink_outer)
			draw_circle(pos, rad - 0.5, fill_c)
			draw_arc(pos, rad - 0.5, 0.0, TAU, 24, acc_c, 1.8, true)
		elif style_k == _GSL_STYLE_RUIN_SIGIL:
			draw_circle(pos, rad + 2.5, Color(ring_c.r, ring_c.g, ring_c.b, 0.18))
			draw_circle(pos, rad + 1.5, ink_outer)
			draw_circle(pos, rad, fill_c)
			draw_arc(pos, rad, 0.25, 1.85, 10, ring_c, 2.2, true)
			draw_arc(pos, rad, 2.35, 3.95, 10, ring_c, 2.2, true)
			draw_arc(pos, rad, 4.45, 6.05, 10, acc_c, 2.2, true)
			draw_arc(pos, rad + 3.5, 0.5, 2.1, 8, Color(acc_c.r, acc_c.g, acc_c.b, 0.65), 1.2, true)
			draw_arc(pos, rad + 3.5, 3.6, 5.2, 8, Color(acc_c.r, acc_c.g, acc_c.b, 0.65), 1.2, true)
		elif style_k == _GSL_STYLE_SCARRED_SIGIL:
			draw_circle(pos, rad + 2.5, Color(ring_c.r, ring_c.g, ring_c.b, 0.20))
			draw_circle(pos, rad + 1.5, ink_outer)
			draw_circle(pos, rad, fill_c)
			draw_arc(pos, rad, -0.35, 2.45, 14, ring_c, 2.2, true)
			draw_arc(pos, rad, 2.80, 5.60, 14, acc_c, 2.2, true)
		else:
			draw_circle(pos, rad + 3.0, Color(ring_c.r, ring_c.g, ring_c.b, 0.20))
			draw_circle(pos, rad + 1.5, ink_outer)
			draw_circle(pos, rad, fill_c)
			draw_arc(pos, rad, 0.0, TAU, 28, ring_c, 2.2, true)
			draw_arc(pos, rad - 2.6, 0.0, TAU, 24, acc_c, 1.3, true)

		var tex: Texture2D = _gsl_tex[i]
		if tex != null:
			var icon_side: float = rad * 1.26
			draw_texture_rect(
				tex,
				Rect2(pos.x - icon_side * 0.5, pos.y - icon_side * 0.5, icon_side, icon_side),
				false,
				Color.WHITE
			)

		if hovered:
			draw_arc(pos, rad + 4.5, 0.0, TAU, 28, bone_hi, 2.0, true)
			draw_arc(pos, rad + 2.6, 0.0, TAU, 28, ink_outer, 1.4, true)

	# Pass 2: Draw ALL `+N` / `#1..#6` cluster pills strictly ABOVE all pin bodies,
	# seat icons, and sect labels, using deterministic radial collision offset.
	_gsl_placed_badge_rects.clear()
	_gsl_last_occluded_badges = 0
	if font == null:
		return
	var fs_b: int = 10
	for i in n:
		if _gsl_has_tile[i] == 0:
			continue
		var btxt: String = _gsl_badge[i]
		if btxt == "":
			continue
		var pos2: Vector2 = _gsl_pin_screen_pos_cache[i]
		if not view.has_point(pos2):
			continue
		var rad2: float = _gsl_radius[i] * nw_scale
		var ring_c2: Color = _gsl_ring[i]
		var tw_b: float = font.get_string_size(btxt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs_b).x
		var pw_b: float = tw_b + 8.0
		var ph_b: float = 15.0
		var br: Rect2 = _resolve_gsl_badge_rect(pos2, rad2, pw_b, ph_b, _gsl_occluder_rects, _gsl_placed_badge_rects)
		_gsl_placed_badge_rects.append(br)
		if _rect_overlaps_any(br, _gsl_occluder_rects):
			_gsl_last_occluded_badges += 1
		draw_rect(br, pill_bg, true)
		draw_rect(br, ring_c2, false, 1.2)
		draw_string(font, Vector2(br.position.x + 4.0, br.position.y + 11.5), btxt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs_b, pill_fg)


func _clear_province_goods() -> void:
	_prov_goods.clear()
	_prov_goods_order.clear()
	_pg_pid.clear()
	_pg_tile.clear()
	_pg_span.clear()
	_pg_settle.clear()
	_pg_spec.clear()
	_pg_tex.clear()
	_pg_good_id.clear()
	_pg_icon.clear()
	_pg_plan_cache.clear()
	_pg_plan_rev = -1
	_prov_goods_rev += 1


## Sets per-province trade-good icon metadata for EU5/Victoria 3 [constant MODE_GOODS] map mode:
## [param goods_by_province] maps province_id (int) -> {"icon", "good_id", "class_id", "name", "kind",
## "is_specialty", "output_lt", "region_name", "class_label"}. Pre-resolves flat parallel arrays for
## zero-allocation stationary redraws. Passing an empty dictionary clears the goods icon layer.
func set_province_goods(goods_by_province: Dictionary) -> void:
	_clear_province_goods()
	_hover_region = 0
	if goods_by_province.is_empty():
		queue_redraw()
		return
	for raw_k in goods_by_province:
		var pid: int = int(raw_k)
		var entry_v: Variant = goods_by_province[raw_k]
		if pid <= 0 or not (entry_v is Dictionary):
			continue
		var d: Dictionary = entry_v as Dictionary
		var cls_s: String = str(d.get("class_id", ""))
		var icon_p: String = str(d.get("icon", ""))
		if icon_p == "" and cls_s != "":
			icon_p = "res://assets/icons/trade_goods/class_%s.png" % cls_s
		if icon_p == "":
			continue
		_prov_goods[pid] = {
			"icon": icon_p,
			"good_id": str(d.get("good_id", "")),
			"class_id": cls_s,
			"name": str(d.get("name", "")),
			"kind": str(d.get("kind", _prov_kind_by_id.get(pid, ""))),
			"is_specialty": bool(d.get("is_specialty", false)),
			"output_lt": float(d.get("output_lt", 0.0)),
			"region_name": str(d.get("region_name", "")),
			"class_label": str(d.get("class_label", ""))
		}
		_prov_goods_order.append(pid)
	_prov_goods_order.sort_custom(
		func(a: int, b: int) -> bool:
			var da: Dictionary = _prov_goods[a] as Dictionary
			var db: Dictionary = _prov_goods[b] as Dictionary
			var sa: bool = str(da.get("kind", "")) == "settlement"
			var sb: bool = str(db.get("kind", "")) == "settlement"
			if sa != sb:
				return sa
			var spa: bool = bool(da.get("is_specialty", false))
			var spb: bool = bool(db.get("is_specialty", false))
			if spa != spb:
				return spa
			var ba: Rect2i = _prov_bounds.get(a, Rect2i(0, 0, 1, 1))
			var bb: Rect2i = _prov_bounds.get(b, Rect2i(0, 0, 1, 1))
			var aa: int = ba.size.x * ba.size.y
			var ab: int = bb.size.x * bb.size.y
			return aa > ab if aa != ab else a < b
	)
	for pid in _prov_goods_order:
		var entry: Dictionary = _prov_goods[pid] as Dictionary
		var at_tile: Vector2 = (
			(_prov_at[pid] as Vector2)
			if _prov_at.has(pid)
			else (
				Vector2((_prov_bounds[pid] as Rect2i).position) + Vector2((_prov_bounds[pid] as Rect2i).size) * 0.5
				if _prov_bounds.has(pid)
				else Vector2(-1.0, -1.0)
			)
		)
		if at_tile.x < 0.0:
			continue
		var icon_s: String = str(entry.get("icon", ""))
		var tex: Texture2D = good_icon_texture(icon_s)
		if tex == null and str(entry.get("class_id", "")) != "":
			tex = good_icon_texture("res://assets/icons/trade_goods/class_%s.png" % str(entry["class_id"]))
		if tex == null:
			continue
		var pb: Rect2i = _prov_bounds.get(pid, Rect2i())
		_pg_pid.append(pid)
		_pg_tile.append(at_tile)
		_pg_span.append(minf(float(pb.size.x), float(pb.size.y)) if _prov_bounds.has(pid) else 0.0)
		_pg_settle.append(1 if str(entry.get("kind", "")) == "settlement" else 0)
		_pg_spec.append(1 if bool(entry.get("is_specialty", false)) else 0)
		_pg_tex.append(tex)
		_pg_good_id.append(str(entry.get("good_id", "")))
		_pg_icon.append(icon_s)
	queue_redraw()


## Shallow copy of active per-province goods icon entries (for tests and inspection).
func province_goods() -> Dictionary:
	return _prov_goods.duplicate()


## Total number of times the cached goods icon draw plan was rebuilt (diagnostic for cache invariance tests).
func goods_plan_rebuild_count() -> int:
	return _pg_plan_rebuilds


## Resolves a backgroundless trade-good PNG texture via ResourceLoader with an unimported-PNG Image.load_from_file fallback.
static func good_icon_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _good_icon_cache.has(path):
		_good_icon_cache[path] = _load_image_texture(path, true)
	return _good_icon_cache[path] as Texture2D


## Returns the cached decluttered screen-space draw plan for trade-good cutout icons in [constant MODE_GOODS].
## Stationary redraws hit the cache directly with zero spatial-hash allocations and zero per-frame Dictionary copies.
func goods_icon_draw_plan() -> Array[Dictionary]:
	if _province_mode != MODE_GOODS or _pg_pid.is_empty():
		if not _pg_plan_cache.is_empty():
			_pg_plan_cache.clear()
			_pg_plan_rev = -1
		return _pg_plan_cache
	var sc: float = tile_scale()
	var org: Vector2 = _origin()
	if (
		_pg_plan_rev == _prov_goods_rev
		and is_equal_approx(_pg_plan_sc, sc)
		and _pg_plan_org.is_equal_approx(org)
		and _pg_plan_size.is_equal_approx(size)
	):
		return _pg_plan_cache
	var plan: Array[Dictionary] = []
	var has_vp: bool = size.x > 0.0 and size.y > 0.0
	var view_rect := Rect2(Vector2(-48.0, -48.0), size + Vector2(96.0, 96.0))
	var grid_taken: Dictionary = {}  # int bucket key -> Array of Rect2
	var base_px: float = clampf(sc * 3.4, 16.0, 36.0)
	for i in _pg_pid.size():
		var center: Vector2 = org + _pg_tile[i] * sc
		if has_vp and not view_rect.has_point(center):
			continue
		var is_settle: bool = _pg_settle[i] != 0
		var prov_span_px: float = _pg_span[i] * sc
		if prov_span_px > 0.0 and prov_span_px < (10.0 if is_settle else (16.0 if sc < 6.0 else 11.0)):
			continue
		var icon_px: float = clampf(minf(base_px, prov_span_px * 0.78), 16.0, 36.0) if prov_span_px > 0.0 else base_px
		if is_settle:
			icon_px = minf(36.0, icon_px * 1.06)
		var dst := Rect2(center - Vector2(icon_px, icon_px) * 0.5, Vector2(icon_px, icon_px))
		var hit_box := dst.grow(3.0)
		var x0: int = int(floor(hit_box.position.x / 40.0))
		var x1: int = int(floor(hit_box.end.x / 40.0))
		var y0: int = int(floor(hit_box.position.y / 40.0))
		var y1: int = int(floor(hit_box.end.y / 40.0))
		var overlaps: bool = false
		for gx in range(x0, x1 + 1):
			for gy in range(y0, y1 + 1):
				var bk: int = (gx + 32768) * 65536 + (gy + 32768)
				if grid_taken.has(bk):
					for r_prev in grid_taken[bk]:
						if (r_prev as Rect2).intersects(hit_box):
							overlaps = true
							break
				if overlaps:
					break
			if overlaps:
				break
		if overlaps:
			continue
		for gx in range(x0, x1 + 1):
			for gy in range(y0, y1 + 1):
				var bk: int = (gx + 32768) * 65536 + (gy + 32768)
				if grid_taken.has(bk):
					(grid_taken[bk] as Array).append(hit_box)
				else:
					grid_taken[bk] = [hit_box]
		plan.append(
			{
				"province_id": _pg_pid[i],
				"rect": dst,
				"tex": _pg_tex[i],
				"good_id": _pg_good_id[i],
				"icon": _pg_icon[i],
				"is_specialty": _pg_spec[i] != 0
			}
		)
	_pg_plan_cache = plan
	_pg_plan_rev = _prov_goods_rev
	_pg_plan_sc = sc
	_pg_plan_org = org
	_pg_plan_size = size
	_pg_plan_rebuilds += 1
	return _pg_plan_cache


## Builds the structured [TooltipLayer] content dictionary for hovering province [param prov] in [constant MODE_GOODS].
func goods_hover_tooltip(prov: int) -> Dictionary:
	if prov <= 0 or not _prov_goods.has(prov):
		return {}
	var g: Dictionary = _prov_goods[prov] as Dictionary
	var prov_name: String = str(_prov_name_by_id.get(prov, ""))
	if prov_name == "":
		prov_name = _t("ui.economy.dossier.province_fallback", {"id": _loc().fmt.format_int(prov)})
	var cls_id: String = str(g.get("class_id", ""))
	var g_name: String = str(g.get("name", ""))
	if g_name == "":
		g_name = ProvinceWindow.good_name(cls_id, _loc()) if cls_id != "" else str(g.get("good_id", ""))
	var is_spec: bool = bool(g.get("is_specialty", false))
	var fact_str: String = g_name + ((" · " + _t("ui.economy.dossier.specialty_badge")) if is_spec else "")
	var cls_lbl: String = str(g.get("class_label", ""))
	if cls_lbl == "" and cls_id != "":
		cls_lbl = ProvinceWindow.good_name(cls_id, _loc())
	var reg_name: String = str(g.get("region_name", ""))
	if reg_name == "" and _prov_region.has(prov):
		var rg_id: int = int(_prov_region[prov])
		if _region_info.has(rg_id):
			reg_name = str((_region_info[rg_id] as Dictionary).get("name", ""))
	var summary_parts := PackedStringArray()
	if cls_lbl != "":
		summary_parts.append(cls_lbl)
	if reg_name != "":
		summary_parts.append(reg_name)
	var out_lt: float = float(g.get("output_lt", 0.0))
	var fmt: LocaleFormat = _loc().fmt
	var out_fmt: String = (
		fmt.format_int(int(round(out_lt)))
		if (absf(out_lt) >= 100.0 or absf(out_lt - round(out_lt)) < 0.05)
		else fmt.format_decimal(out_lt, 1)
	)
	var lines: Array[String] = [
		_t("ui.map_view.goods_seasonal_output", {"v": out_fmt}),
		_t("ui.map_view.click_open_province"),
	]
	return {
		"id": "prov_goods_%d" % prov,
		"title": prov_name,
		"fact": fact_str,
		"summary": " · ".join(summary_parts),
		"lines": lines,
	}


func _place_kind_label(kind_key: String) -> String:
	match kind_key:
		"great_seat":
			return _t("ui.province.kind.great_seat")
		"minor_seat":
			return _t("ui.province.kind.minor_seat")
		"city":
			return _t("ui.province.kind.city")
		"town":
			return _t("ui.province.kind.town")
		"sect_hall":
			return _t("ui.province.kind.sect_hall")
		"market":
			return _t("ui.province.kind.market")
		"village":
			return _t("ui.province.kind.village")
		"mine":
			return _t("ui.province.kind.mine")
		"ruin":
			return _t("ui.province.kind.ruin")
		"peak":
			return _t("ui.province.kind.peak")
		"spirit_vein":
			return _t("ui.province.kind.spirit_vein")
		"hot_spring":
			return _t("ui.province.kind.hot_spring")
		"lake":
			return _t("ui.province.kind.lake")
		"forest":
			return _t("ui.province.kind.forest")
		"beast_lair":
			return _t("ui.province.kind.beast_lair")
		"gorge":
			return _t("ui.province.kind.gorge")
		"volcano":
			return _t("ui.province.kind.volcano")
		"lava_vent":
			return _t("ui.province.kind.lava_vent")
		"lightning_wood":
			return _t("ui.province.kind.lightning_wood")
		"island":
			return _t("ui.province.kind.island")
	return ""


## Builds the structured [TooltipLayer] content dictionary for hovering place [param p] (or returns plain place name
## when no rich metadata is present on [param p] / [code]p.rec[/code]).
func place_hover_tooltip(p: Dictionary) -> Variant:
	var pname: String = str(p.get("name", ""))
	if pname == "":
		return ""
	var rec: Dictionary = p.get("rec", {}) as Dictionary if p.get("rec") is Dictionary else {}
	var kind_key: String = str(p.get("kind", rec.get("kind", "")))
	var kind_label: String = _place_kind_label(kind_key)
	var region_name: String = str(rec.get("region_name", ""))
	var fact_parts := PackedStringArray()
	if kind_label != "":
		fact_parts.append(kind_label)
	if region_name != "":
		fact_parts.append(region_name)
	var fact_str: String = " · ".join(fact_parts)
	var lines: Array[String] = []
	var holder_name: String = str(rec.get("holder_name", ""))
	if holder_name != "":
		lines.append(_t("ui.map_view.held_by", {"p0": holder_name}))
	var qi_d: Dictionary = rec.get("qi") as Dictionary if rec.get("qi") is Dictionary else {}
	var density: float = float(rec.get("density", p.get("density", qi_d.get("density", 0.0))))
	if density > 0.0:
		lines.append(_t("ui.map.context.tag_tile_qi", {"p0": "%.2f" % density}))
	if fact_str == "" and lines.is_empty():
		return pname
	var tip: Dictionary = {
		"id": "place:%s" % str(p.get("id", pname)),
		"title": pname,
	}
	if fact_str != "":
		tip["fact"] = fact_str
	if not lines.is_empty():
		tip["lines"] = lines
	return tip


## Builds the structured [TooltipLayer] content dictionary for hovering province [param prov] in terrain or development
## mode, showing region and holder sect when [member _region_info] is loaded (falling back to plain province name).
func province_hover_tooltip(prov: int) -> Variant:
	var prov_name: String = str(_prov_name_by_id.get(prov, ""))
	if prov_name == "":
		return ""
	var reg_id: int = int(_prov_region.get(prov, 0))
	var rinfo: Dictionary = _region_info.get(reg_id, {}) as Dictionary
	var reg_name: String = str(rinfo.get("name", ""))
	var holder_name: String = str(rinfo.get("holder_name", ""))
	if reg_name == "" and holder_name == "":
		return prov_name
	var tip: Dictionary = {
		"id": "prov:%d" % prov,
		"title": prov_name,
	}
	if reg_name != "":
		tip["fact"] = reg_name
	if holder_name != "":
		tip["lines"] = [_t("ui.map_view.held_by", {"p0": holder_name})]
	return tip


## Stamps each province's backgroundless trade-good cutout icon with a subtle dark drop-shadow in [constant MODE_GOODS],
## plus a crisp antique-gold/ivory specialty pip at the top-right corner when [code]is_specialty[/code] is true.
func _draw_province_goods() -> void:
	for item in goods_icon_draw_plan():
		var tex: Texture2D = item["tex"] as Texture2D
		var dst: Rect2 = item["rect"] as Rect2
		draw_texture_rect(tex, Rect2(dst.position + Vector2(1.0, 1.5), dst.size), false, Color(0.06, 0.04, 0.02, 0.55))
		draw_texture_rect(tex, dst, false, Color(1.0, 1.0, 1.0, 0.96))
		if bool(item.get("is_specialty", false)):
			var pip_c := Vector2(dst.end.x - 2.0, dst.position.y + 2.0)
			var pip_r: float = clampf(dst.size.x * 0.20, 3.8, 5.8)
			_diamond(pip_c + Vector2(0.6, 0.8), pip_r + 1.4, Color(0.08, 0.05, 0.02, 0.72))
			_diamond(pip_c, pip_r + 1.0, Color(0.18, 0.11, 0.06, 0.96))
			_diamond(pip_c, pip_r, Color("#E8C87A"))
			_diamond(pip_c, pip_r * 0.52, Color("#FFF7DC"))


## The province's own piece of the painted map, for the province panel when none of its places has a painting
## (greybox.map_zoom.province_art_tiles [w, h] around its inner point): a region of the streamed 3x tile holding that
## point, shown through an AtlasTexture (no copy). Null with no tiles or no point.
func province_art(province_id: int) -> Texture2D:
	if _hi.is_empty() or not _prov_at.has(province_id):
		return null
	var at: Vector2 = _prov_at[province_id]
	var chunk: int = int(_hi.get("chunk_tiles", 40))
	var px: float = float(_hi.get("px_per_tile", 48))
	var pad: float = float(_hi.get("pad", 0))
	var cx: int = clampi(int(floor(at.x / chunk)), 0, int(_hi.get("cols", 1)) - 1)
	var cy: int = clampi(int(floor(at.y / chunk)), 0, int(_hi.get("rows", 1)) - 1)
	var path: String = "%s/near_%d_%d.jpg" % [str(_hi.get("dir", "")), cx, cy]
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	var wh: Array = _zcfg.get("province_art_tiles", [20.0, 11.0])
	var size_px := Vector2(float(wh[0]), float(wh[1])) * px
	var centre_px := (at - Vector2(cx * chunk, cy * chunk)) * px + Vector2(pad, pad)
	var tl := (centre_px - size_px * 0.5).clamp(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height()) - size_px)
	var a := AtlasTexture.new()
	a.atlas = tex
	a.region = Rect2(tl, size_px)
	return a


## Whether a province map mode is on (for tests and the demo).
func province_mode_on() -> bool:
	return _prov_tint != null


## The grid region [param region]'s name and holder ({name, holder_name}; empty if unknown).
func region_info(region: int) -> Dictionary:
	return _region_info.get(region, {})


## Highlights province [param province_id] with a closed-perimeter border (0 clears the selection).
func set_selected_province(province_id: int) -> void:
	var next: int = maxi(0, province_id)
	if next == _selected_province:
		return
	_selected_province = next
	if _alive != null and _province_mode == MODE_SECT_INFLUENCE:
		_alive.set_strategic_hover(_hover_overlay_kind, _hover_overlay_idx, _active_lens_sect_id())
	queue_redraw()


## Returns the currently selected province id (0 when none).
func selected_province() -> int:
	return _selected_province


## Returns the province id at grid tile ([param x], [param y]), or 0 over sea / out of bounds / no index.
func _prov_id_at(x: int, y: int) -> int:
	if _prov_ids.is_empty() or x < 0 or y < 0 or x >= _grid_size.x or y >= _grid_size.y:
		return 0
	return _prov_ids.decode_u16((y * _grid_size.x + x) * 2)


## Builds (lazily) and caches the closed-perimeter outline polylines for province [param prov_id] in tile coordinates.
## Checks all 4 cardinal neighbours including sea (0), so both inland borders and coastal/island perimeters close cleanly.
func _province_outline(prov_id: int) -> Array:
	if prov_id <= 0 or _prov_ids.is_empty() or not _prov_bounds.has(prov_id):
		return []
	if _province_outline_cache.has(prov_id):
		return _province_outline_cache[prov_id]
	var box: Rect2i = _prov_bounds[prov_id]
	var ea := PackedVector2Array()
	var eb := PackedVector2Array()
	var ebold := PackedByteArray()
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			if _prov_id_at(x, y) != prov_id:
				continue
			for edge in [[0, -1, 0, 0, 1, 0], [0, 1, 0, 1, 1, 1], [-1, 0, 0, 0, 0, 1], [1, 0, 1, 0, 1, 1]]:
				if _prov_id_at(x + edge[0], y + edge[1]) != prov_id:
					ea.append(Vector2(x + edge[2], y + edge[3]))
					eb.append(Vector2(x + edge[4], y + edge[5]))
					ebold.append(1)
	var out: Array = []
	for ln in _chain_edges(ea, eb, ebold):
		var pts: PackedVector2Array = _chaikin(_chaikin(_midpoints(ln.points)))
		if pts.size() >= 2:
			out.append(pts)
	_province_outline_cache[prov_id] = out
	return out


## Draws the cached outline of [param prov_id] with [param passes] (Array of [width: float, color: Color]).
func _draw_province_outline(prov_id: int, passes: Array) -> void:
	var outlines: Array = _province_outline(prov_id)
	if outlines.is_empty():
		return
	var sc: float = tile_scale()
	var xf := Transform2D(0.0, Vector2(sc, sc), 0.0, _origin())
	for pass_spec in passes:
		var w: float = maxf(1.8, float(pass_spec[0]))
		for pl in outlines:
			draw_polyline(xf * (pl as PackedVector2Array), pass_spec[1], w, true)


## Reads the tile-to-province index at [param path] (u16 per tile, row-major, 0 = water; provinces_v2.py --game)
## and precomputes each province's tile bounding box for fast lazy outline extraction.
func _load_province_index(path: String) -> void:
	_prov_ids = PackedByteArray()
	_prov_bounds = {}
	_province_outline_cache = {}
	if path == "" or not FileAccess.file_exists(path):
		return
	var b: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if b.size() != _grid_size.x * _grid_size.y * 2:
		return
	_prov_ids = b
	var W: int = _grid_size.x
	var acc: Dictionary = {}  # id -> [x0, y0, x1, y1]
	for y in _grid_size.y:
		var row_off: int = y * W
		for x in W:
			var id: int = _prov_ids.decode_u16((row_off + x) * 2)
			if id <= 0:
				continue
			if not acc.has(id):
				acc[id] = [x, y, x, y]
			else:
				var bb: Array = acc[id]
				if x < bb[0]:
					bb[0] = x
				if x > bb[2]:
					bb[2] = x
				if y < bb[1]:
					bb[1] = y
				if y > bb[3]:
					bb[3] = y
	for id in acc:
		var bb: Array = acc[id]
		_prov_bounds[id] = Rect2i(bb[0], bb[1], bb[2] - bb[0] + 1, bb[3] - bb[1] + 1)


## Returns the read-only [ContinentGrid] passed to [method setup], or null before setup.
func continent_grid() -> ContinentGrid:
	return _grid


## Computes right-click context inspection metadata at local position [param local_pos] regardless of zoom level.
func context_info_at(local_pos: Vector2) -> Dictionary:
	var t: Vector2 = local_to_tile(local_pos)
	var tx: int = int(floor(t.x))
	var ty: int = int(floor(t.y))
	var in_bounds: bool = _grid_size.x > 0 and _grid_size.y > 0 and tx >= 0 and ty >= 0 and tx < _grid_size.x and ty < _grid_size.y
	var p: Dictionary = _place_at(local_pos) if in_bounds else {}
	return {
		"tile": Vector2i(tx, ty),
		"in_bounds": in_bounds,
		"place_id": str(p.get("id", "")),
		"place_name": str(p.get("name", "")),
		"province_id": province_at(local_pos) if in_bounds else 0,
		"region_grid_id": _region_under(local_pos) if in_bounds else 0,
		"local_pos": local_pos,
	}


func _region_under(pos: Vector2) -> int:
	var t: Vector2 = local_to_tile(pos)
	var x: int = int(floor(t.x))
	var y: int = int(floor(t.y))
	if x < 0 or y < 0 or x >= _grid_size.x or y >= _grid_size.y:
		return 0
	return _regn[y * _grid_size.x + x]


func _update_cursor_shape() -> void:
	if _dragging:
		mouse_default_cursor_shape = Control.CURSOR_DRAG
	elif _hover_id != "" or _hover_traveler_idx >= 0 or _hover_lens_pin_idx >= 0 or _hover_overlay_idx >= 0:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	var step: float = float(_zcfg.get("zoom_step", 1.25))
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and mb.pressed:
			close_traveler_cluster_picker()
			navigation_started.emit()
			zoom_by(step if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / step, mb.position)
			accept_event()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				var dbl_ov: Array = _interactive_overlay_at(mb.position)
				if (
					mb.button_index == MOUSE_BUTTON_LEFT
					and mb.double_click
					and _traveler_cluster_index_at(mb.position) < 0
					and int(dbl_ov[1]) < 0
				):
					close_traveler_cluster_picker()
					_pressed = false
					_dragging = false
					_pan_vel = Vector2.ZERO
					_update_cursor_shape()
					var t: Vector2 = local_to_tile(mb.position)
					if _grid_size.x > 0 and _grid_size.y > 0:
						t = t.clamp(Vector2.ZERO, Vector2(_grid_size))
					var reg_px: float = float(_zcfg.get("region_zoom_px", 12.0))
					var target_px: float = reg_px if tile_scale() < reg_px * 0.95 else minf(_max_px(), tile_scale() * 1.45)
					navigation_started.emit()
					manual_pan_started.emit()
					_glide_to(target_px, t)
					accept_event()
					return
				_pressed = true
				_dragging = false
				_press_pos = mb.position
				_drag_from = mb.position
				_pan_vel = Vector2.ZERO
				_glide_t = -1.0
				_drag_samples = []
			else:
				if _dragging and not is_reduced_motion_active() and _drag_samples.size() >= 2:
					var a0: Array = _drag_samples[0]
					var a1: Array = _drag_samples[-1]
					if Time.get_ticks_msec() - int(a1[0]) < 80:
						_pan_vel = (
							(
								-((a1[1] as Vector2) - (a0[1] as Vector2))
								/ maxf(0.016, float(int(a1[0]) - int(a0[0])) / 1000.0)
							)
							. limit_length(float(_zcfg.get("fling_max", 2400.0)))
						)
						set_process(true)
				if _pressed and not _dragging and mb.button_index == MOUSE_BUTTON_LEFT:
					var callout_idx: int = _season_callout_index_at(mb.position)
					if callout_idx >= 0:
						close_traveler_cluster_picker()
						happening_clicked.emit(_overlay_payload_for("callout", callout_idx))
					else:
						var trav_idx: int = _traveler_cluster_index_at(mb.position)
						if trav_idx >= 0:
							_activate_traveler_cluster(trav_idx)
						else:
							var lp_idx: int = _strategic_lens_pin_index_at(mb.position)
							if lp_idx >= 0:
								close_traveler_cluster_picker()
								var lp_d: Dictionary = _gsl_pins[lp_idx].duplicate(true)
								strategic_lens_pin_clicked.emit(
									str(lp_d.get("lens_id", _province_mode)),
									str(lp_d.get("place_id", "")),
									str(lp_d.get("pin_kind", "")),
									str(lp_d.get("ref_id", "")),
									lp_d
								)
							else:
								var ov: Array = _interactive_overlay_at(mb.position)
								var ov_kind: String = str(ov[0])
								var ov_idx: int = int(ov[1])
								if ov_idx >= 0:
									close_traveler_cluster_picker()
									happening_clicked.emit(_overlay_payload_for(ov_kind, ov_idx))
								else:
									close_traveler_cluster_picker()
									var p: Dictionary = _place_at(mb.position)
									if not p.is_empty():
										place_clicked.emit(str(p.id))
									elif province_at(mb.position) > 0:
										province_clicked.emit(province_at(mb.position))
				_pressed = false
				_dragging = false
				_update_cursor_shape()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_r_pressed = true
				_r_press_pos = mb.position
			else:
				if _r_pressed and mb.position.distance_to(_r_press_pos) <= DRAG_THRESHOLD:
					var info: Dictionary = context_info_at(mb.position)
					map_context_requested.emit(global_position + mb.position, info)
				_r_pressed = false
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _r_pressed and mm.position.distance_to(_r_press_pos) > DRAG_THRESHOLD:
			_r_pressed = false
		if _pressed and (_dragging or mm.position.distance_to(_press_pos) > DRAG_THRESHOLD):
			if not _dragging:
				close_traveler_cluster_picker()
				navigation_started.emit()
				manual_pan_started.emit()
			_dragging = true
			_update_cursor_shape()
			_center -= (mm.position - _drag_from) / tile_scale()
			_drag_from = mm.position
			_drag_samples.append([Time.get_ticks_msec(), mm.position])
			while _drag_samples.size() > 2 and Time.get_ticks_msec() - int(_drag_samples[0][0]) > 100:
				_drag_samples.pop_front()
			_clamp_center()
			_relayout()
		# Priority 1: Floating season event callout pills.
		var callout_idx: int = _season_callout_index_at(mm.position)
		if callout_idx >= 0:
			var csig: String = "callout:%d" % callout_idx
			if _hover_overlay_kind != "callout" or _hover_overlay_idx != callout_idx or _hover_overlay_sig != csig:
				if _hover_traveler_idx >= 0:
					_hover_traveler_idx = -1
					_hover_traveler_sig = ""
					if _alive != null:
						_alive.set_traveler_interaction_state(-1, _focus_traveler_idx)
				_hover_overlay_kind = "callout"
				_hover_overlay_idx = callout_idx
				_hover_overlay_sig = csig
				_hover_id = ""
				_hover_region = 0
				_update_cursor_shape()
				TooltipLayer.set_tip(self, _overlay_tooltip_for("callout", callout_idx))
				if _alive != null:
					_alive.set_strategic_hover("callout", callout_idx)
				queue_redraw()
			return
		# Priority 2: Traveler discs / clusters.
		var trav_idx: int = _traveler_cluster_index_at(mm.position)
		if trav_idx >= 0:
			var cl: Dictionary = _traveler_clusters[trav_idx] as Dictionary
			var t_sig: String = str(cl.get("sig", ""))
			if (
				trav_idx != _hover_traveler_idx
				or t_sig != _hover_traveler_sig
				or _hover_overlay_idx >= 0
				or _hover_id != ""
				or _hover_region != 0
			):
				_clear_overlay_hover()
				_hover_traveler_idx = trav_idx
				_hover_traveler_sig = t_sig
				_hover_id = ""
				_hover_region = 0
				_update_cursor_shape()
				TooltipLayer.set_tip(self, _traveler_hover_tooltip(cl))
				if _alive != null:
					_alive.set_traveler_interaction_state(_hover_traveler_idx, _focus_traveler_idx)
				queue_redraw()
			return
		var left_traveler: bool = _hover_traveler_idx >= 0
		if left_traveler:
			_hover_traveler_idx = -1
			_hover_traveler_sig = ""
			if _alive != null:
				_alive.set_traveler_interaction_state(-1, _focus_traveler_idx)
		var lp_hover: int = _strategic_lens_pin_index_at(mm.position)
		if lp_hover >= 0:
			if lp_hover != _hover_lens_pin_idx or _hover_overlay_idx >= 0 or _hover_id != "" or _hover_region != 0 or left_traveler:
				_clear_overlay_hover()
				_hover_lens_pin_idx = lp_hover
				_hover_id = ""
				_hover_region = 0
				_update_cursor_shape()
				TooltipLayer.set_tip(self, _lens_pin_hover_tooltip(_gsl_pins[lp_hover]))
				queue_redraw()
			return
		var left_lens_pin: bool = _hover_lens_pin_idx >= 0
		if left_lens_pin:
			_hover_lens_pin_idx = -1
		# Priority 3: Lens medallion markers, live world happening beacons, and trade/war link midpoints.
		var ov: Array = _interactive_overlay_at(mm.position)
		var ov_kind: String = str(ov[0])
		var ov_idx: int = int(ov[1])
		if ov_idx >= 0:
			var osig: String = "%s:%d" % [ov_kind, ov_idx]
			if (
				left_traveler
				or left_lens_pin
				or ov_kind != _hover_overlay_kind
				or ov_idx != _hover_overlay_idx
				or osig != _hover_overlay_sig
				or _hover_id != ""
				or _hover_region != 0
			):
				_hover_overlay_kind = ov_kind
				_hover_overlay_idx = ov_idx
				_hover_overlay_sig = osig
				_hover_id = ""
				_hover_region = 0
				_update_cursor_shape()
				TooltipLayer.set_tip(self, _overlay_tooltip_for(ov_kind, ov_idx))
				if _alive != null:
					_alive.set_strategic_hover(ov_kind, ov_idx, _active_lens_sect_id())
				queue_redraw()
			return
		var left_overlay: bool = _hover_overlay_idx >= 0
		if left_overlay:
			_clear_overlay_hover()
		var p: Dictionary = _place_at(mm.position)
		var id: String = str(p.get("id", ""))
		var prov_mode_on: bool = _province_mode != MODE_TERRAIN
		var prov: int = province_at(mm.position) if id == "" and (near_weight() >= 0.5 or prov_mode_on) else 0
		var reg: int = (
			-prov
			if prov > 0
			else (0 if id != "" or near_weight() >= 0.5 or prov_mode_on else _region_under(mm.position))
		)
		if left_traveler or left_lens_pin or left_overlay or id != _hover_id or reg != _hover_region:
			_hover_id = id
			_hover_region = reg
			if _alive != null and _province_mode == MODE_SECT_INFLUENCE:
				_alive.set_strategic_hover(_hover_overlay_kind, _hover_overlay_idx, _active_lens_sect_id())
			_update_cursor_shape()
			if id != "":
				if _gp_by_place.has(id):
					var gp_tip: Dictionary = _gp_tooltip_content(_gp_by_place[id], p)
					gp_tip["title"] = "%s — %s" % [str(p.get("name", "")), str(gp_tip.get("title", ""))]
					TooltipLayer.set_tip(self, gp_tip)
				else:
					TooltipLayer.set_tip(self, place_hover_tooltip(p))
			elif _province_mode == MODE_GOODS and prov > 0 and _prov_goods.has(prov):
				TooltipLayer.set_tip(self, goods_hover_tooltip(prov))
			elif is_strategic_lens(_province_mode) and prov > 0 and _lens_meta_by_prov.has(prov):
				TooltipLayer.set_tip(self, lens_hover_tooltip(prov))
			elif str(_prov_name_by_id.get(prov, "")) != "":
				TooltipLayer.set_tip(self, province_hover_tooltip(prov))
			elif reg > 0 and _region_info.has(reg):
				var info: Dictionary = _region_info[reg]
				var held: String = str(info.holder_name)
				TooltipLayer.set_tip(
					self, str(info.name) + ((" · " + _t("ui.map_view.held_by", {"p0": held})) if held != "" else "")
				)
			else:
				TooltipLayer.set_tip(self, "")
			queue_redraw()
	elif event is InputEventKey and event.pressed:
		var kev := event as InputEventKey
		var kc: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		var text_active_k: bool = is_inside_tree() and InputGuards.is_text_input_active(get_viewport())
		if kc == KEY_ESCAPE:
			if is_traveler_cluster_picker_open():
				close_traveler_cluster_picker()
				accept_event()
				return
			if _focus_traveler_idx >= 0:
				clear_traveler_focus()
				accept_event()
				return
		var no_mods_k: bool = not kev.ctrl_pressed and not kev.alt_pressed and not kev.meta_pressed
		if not text_active_k and not is_traveler_cluster_picker_open():
			if (
				kc == KEY_BRACKETLEFT
				and no_mods_k
				and _traveler_filter != "off"
				and (not _traveler_clusters.is_empty() or not _traveler_rows.is_empty())
			):
				if cycle_traveler_focus(-1 if kev.shift_pressed else 1):
					accept_event()
					return
			if _focus_traveler_idx >= 0 and no_mods_k and (kc in [KEY_ENTER, KEY_KP_ENTER] or event.is_action_pressed("ui_accept")):
				if activate_focused_traveler():
					accept_event()
					return
		var pan: Vector2 = (
			{KEY_LEFT: Vector2(-1, 0), KEY_RIGHT: Vector2(1, 0), KEY_UP: Vector2(0, -1), KEY_DOWN: Vector2(0, 1)}
			. get(kc, Vector2.ZERO)
		)
		if pan != Vector2.ZERO:
			manual_pan_started.emit()
			if is_reduced_motion_active():
				_center += pan * PAN_STEP / tile_scale()
				_clamp_center()
				_relayout()
			else:
				set_process(true)
			accept_event()
		elif kc in [KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT, KEY_0, KEY_KP_0]:
			if kc in [KEY_0, KEY_KP_0]:
				zoom_fit()
			else:
				zoom_by(step if kc in [KEY_EQUAL, KEY_KP_ADD] else 1.0 / step)
			accept_event()
		elif kc == KEY_HOME:
			if _player_tile.x >= 0 and _player_tile.y >= 0:
				navigation_started.emit()
				centre_on(_player_tile)
				accept_event()
		elif kc == KEY_V:
			if not has_focused_map_entity() and _hover_id == "" and province_at(size * 0.5) > 0:
				province_clicked.emit(province_at(size * 0.5))
			accept_event()
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis == JOY_AXIS_TRIGGER_RIGHT or jm.axis == JOY_AXIS_TRIGGER_LEFT:
			var v: float = jm.axis_value if jm.axis_value > 0.6 else 0.0
			if jm.axis == JOY_AXIS_TRIGGER_RIGHT:
				_joy_zoom_in = v
			else:
				_joy_zoom_out = v
			if v > 0.0:
				set_process(true)
				accept_event()
	elif event is InputEventJoypadButton and event.pressed:
		var jb: JoyButton = (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_A and not is_traveler_cluster_picker_open() and _focus_traveler_idx >= 0:
			if activate_focused_traveler():
				accept_event()
				return
		elif jb == JOY_BUTTON_B and not is_traveler_cluster_picker_open() and _focus_traveler_idx >= 0:
			if clear_traveler_focus():
				accept_event()
				return
		if jb == JOY_BUTTON_RIGHT_STICK:
			zoom_fit()
			accept_event()
		elif jb == JOY_BUTTON_Y:
			var focused_ent: Control = focused_map_entity()
			if focused_ent != null:
				great_project_tooltip_requested.emit(focused_ent)
			elif _hover_id == "" and province_at(size * 0.5) > 0:
				province_clicked.emit(province_at(size * 0.5))
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_px = 0.0  # re-fit on a resize (the fit changes); the next layout clamps
		_bubble_world_cache_key = ""
		_place_label_world_cache_key = ""
		_realm_layout_cache_key = ""
		_subregion_layout_cache_key = ""
		_prov_name_layout_cache_key = ""
		_relayout()
	elif what == NOTIFICATION_FOCUS_EXIT:
		_joy_zoom_in = 0.0
		_joy_zoom_out = 0.0
	elif what == NOTIFICATION_MOUSE_EXIT:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		var need_redraw: bool = false
		if _hover_traveler_idx >= 0:
			_hover_traveler_idx = -1
			_hover_traveler_sig = ""
			if _alive != null:
				_alive.set_traveler_interaction_state(-1, _focus_traveler_idx)
			need_redraw = true
		if _hover_overlay_idx >= 0:
			_clear_overlay_hover()
			need_redraw = true
		if need_redraw:
			queue_redraw()


func _exit_tree() -> void:
	if _traveler_cluster_popup != null and is_instance_valid(_traveler_cluster_popup):
		_traveler_cluster_popup.hide()
		_traveler_cluster_popup.visible = false
		if _traveler_cluster_popup.get_parent() == null:
			_traveler_cluster_popup.free()
			_traveler_cluster_popup = null


# --- Great Projects (#49) Elements 36–37 Overlays ---------------------------------------------------------------------


## Updates Great Project continent overlays from pure-peek [method GameQuery.map_great_projects] rows.
## Called on initial load, season settle, and after Great Project actions (never per `_draw()` frame).
func set_great_projects(items: Array) -> void:
	if not _great_projects.is_empty() and items == _great_projects:
		_relayout()
		return
	_gp_ver += 1
	_place_label_slot_mem.clear()
	_place_label_world_cache_key = ""
	_bubble_world_cache_key = ""
	_prov_name_layout_cache_key = ""
	var focused_pid: String = ""
	for c in _gp_layer.get_children():
		var ctl: Control = c as Control
		if ctl != null and ctl.has_focus():
			focused_pid = str(ctl.get_meta(&"gp_place_id", ""))
		_gp_layer.remove_child(c)
		c.queue_free()
	_gp_emblem_nodes.clear()
	_great_projects = []
	_gp_by_place.clear()
	for raw in items:
		if not (raw is Dictionary):
			continue
		var gp: Dictionary = (raw as Dictionary).duplicate(true)
		var pid: String = str(gp.get("place_id", ""))
		if pid == "":
			continue
		_great_projects.append(gp)
		_gp_by_place[pid] = gp
		var place_rec: Dictionary = _place_by_id.get(pid, {})
		if is_far_emblem_active(gp):
			var emb: Control = _build_gp_emblem_control(pid, gp, place_rec)
			_gp_layer.add_child(emb)
			_gp_emblem_nodes[pid] = emb
			if focused_pid == pid:
				emb.grab_focus.call_deferred()
	_sync_alive_world_markers()
	_relayout()


## Returns deep copies of all loaded Great Project overlay entries.
func great_projects() -> Array:
	return _great_projects.duplicate(true)


## Returns the Great Project overlay entry for [param place_id] (or `{}` when none).
func great_project_for_place(place_id: String) -> Dictionary:
	return (_gp_by_place[place_id] as Dictionary).duplicate(true) if _gp_by_place.has(place_id) else {}


## Returns the enriched `TooltipLayer` card dictionary for [param place_id]'s Great Project (or `{}` when none).
func great_project_tooltip_for(place_id: String) -> Dictionary:
	if not _gp_by_place.has(place_id):
		return {}
	return _gp_tooltip_content(_gp_by_place[place_id], _place_by_id.get(place_id, {}))


## True iff [param gp] qualifies for an Element 36 far-map borderless woodblock landmark symbol:
## strictly `stage == max_stages` AND `standing_state == "intact"` (hidden for Stages `1..N-1`, unpaid, or damaged).
static func is_far_emblem_active(gp: Dictionary) -> bool:
	if gp.is_empty():
		return false
	if not bool(gp.get("far_map_emblem_active", true)) or not bool(gp.get("show_far_emblem", true)):
		return false
	var max_s: int = int(gp.get("max_stages", 0))
	var stg: int = int(gp.get("stage", 0))
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	return max_s > 0 and stg >= max_s and ss == "intact"


func _active_near_gp_kind(place_id: String) -> String:
	var gp: Dictionary = _gp_by_place.get(place_id, {})
	if gp.is_empty() or int(gp.get("stage", 0)) <= 0 or str(gp.get("standing_state", "unbuilt")) == "unbuilt":
		return ""
	return str(gp.get("kind", "")).strip_edges()


## Resolves the unified Style-G woodblock silhouette filename (`gp_<kind>.png`) for a built Great Project
## (`stage >= 1`, `standing_state != "unbuilt"`) on the near map. Returns `""` for Stage 0 / unbuilt sites
## (which draw their normal base settlement symbol only).
func near_gp_symbol_key_for(place_id: String) -> String:
	var kind: String = _active_near_gp_kind(place_id)
	return ("gp_%s.png" % kind) if kind != "" else ""


## Resolves and caches the near-map Style-G woodblock silhouette texture (`res://assets/map/symbols/gp_<kind>.png`)
## for [param place_id]. Returns `null` for Stage 0 / unbuilt sites (so the base settlement symbol draws instead).
func near_gp_symbol_texture_for(place_id: String) -> Texture2D:
	var kind: String = _active_near_gp_kind(place_id)
	return far_emblem_texture_for(kind) if kind != "" else null


## Computes the near-map Style-G silhouette visual parameters for [param place_id] at zoom [param sc]:
## completed & intact (`stage == max_stages`, full grand `64..74 px`, warm ivory), partial/rising (`~82%`, muted ivory),
## unpaid (weathered cool stone), and damaged (`~80%`, weathered sepia). Inactive (`active = false`) for Stage 0 / unbuilt.
func near_gp_visual_for(place_id: String, sc: float = -1.0) -> Dictionary:
	var inactive := {
		"active": false,
		"key": "",
		"tex": null,
		"side": 0.0,
		"scale_factor": 0.0,
		"modulate": Color.WHITE,
		"tier": "unbuilt"
	}
	var kind: String = _active_near_gp_kind(place_id)
	if kind == "":
		return inactive
	var tex: Texture2D = far_emblem_texture_for(kind)
	if tex == null:
		return inactive
	var gp: Dictionary = _gp_by_place[place_id]
	var max_s: int = int(gp.get("max_stages", 0))
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	var use_sc: float = sc if sc > 0.0 else tile_scale()
	var completed_px: float = lerpf(
		GP_NEAR_COMPLETED_MIN_PX,
		GP_NEAR_COMPLETED_MAX_PX,
		clampf((use_sc - float(_zcfg.get("near_from_px", 6.6))) / 11.4, 0.0, 1.0)
	)
	var is_completed: bool = max_s > 0 and int(gp.get("stage", 0)) >= max_s
	var scale_factor: float = 1.0
	var mod: Color = GP_NEAR_COMPLETED_MODULATE
	var tier: String = "completed"
	if ss == "damaged":
		scale_factor = GP_NEAR_DAMAGED_SCALE
		mod = GP_NEAR_DAMAGED_MODULATE
		tier = "damaged"
	elif ss == "unpaid":
		scale_factor = 1.0 if is_completed else GP_NEAR_PARTIAL_SCALE
		mod = GP_NEAR_UNPAID_MODULATE
		tier = "unpaid"
	elif not is_completed:
		scale_factor = GP_NEAR_PARTIAL_SCALE
		mod = GP_NEAR_PARTIAL_MODULATE
		tier = "partial"
	return {
		"active": true,
		"key": "gp_%s.png" % kind,
		"tex": tex,
		"side": completed_px * scale_factor,
		"scale_factor": scale_factor,
		"modulate": mod,
		"tier": tier
	}


## Returns the borderless Style-G woodblock landmark texture (`res://assets/map/symbols/gp_<kind>.png`)
## for [param kind], loaded strictly via `ResourceLoader.exists` + `load()`.
func far_emblem_texture_for(kind: String) -> Texture2D:
	return _gp_emblem_texture_info(kind).get("tex", null) as Texture2D


## Returns the far-map landmark symbol Control for [param place_id], or null when not active.
func far_emblem_control(place_id: String) -> Control:
	return _gp_emblem_nodes.get(place_id, null) as Control


## Returns all currently visible and interactive (paper weight >= 0.5) far-map landmark symbol Controls.
func visible_far_emblems() -> Array:
	var out: Array = []
	if emblem_fade_weight() < 0.5:
		return out
	for pid in _gp_emblem_nodes:
		var c: Control = _gp_emblem_nodes[pid] as Control
		if c != null and c.visible and c.focus_mode == Control.FOCUS_ALL:
			out.append(c)
	return out


## Floating near-map text pills are retired in favour of unified Style-G woodblock silhouettes; always returns null.
func near_pill_control(_place_id: String) -> Control:
	return null


## Returns the currently focused MapBubble or Great Project far-map symbol Control, or null when focus is on open land.
func focused_map_entity() -> Control:
	for c in _gp_layer.get_children():
		var gc: Control = c as Control
		if gc != null and gc.visible and gc.has_focus():
			return gc
	for b in _layer.get_children():
		var mb: Control = b as Control
		if mb != null and mb.visible and mb.has_focus():
			return mb
	return null


## True when keyboard/gamepad focus sits on a map bubble or far-map Great Project landmark symbol.
func has_focused_map_entity() -> bool:
	return focused_map_entity() != null


## Number of active looping monument tweens (always 0 under Reduced Motion; AC-HUD-GP-04).
func active_monument_tween_count() -> int:
	var alive: Array = []
	for tw in _gp_monument_tweens:
		if tw is Tween and (tw as Tween).is_valid() and (tw as Tween).is_running():
			alive.append(tw)
	_gp_monument_tweens = alive
	return _gp_monument_tweens.size()


## True when the most recent [method jump_to_place] landed in 1 frame under Reduced Motion.
func last_jump_was_instant() -> bool:
	return _gp_last_jump_instant


## Refreshes localized Great Project tooltips and accessibility names on live locale switches.
func refresh_locale() -> void:
	_locale_ver += 1
	_label_sizes.clear()
	_font_width_cache.clear()
	_place_label_slot_mem.clear()
	_place_label_world_cache_key = ""
	_bubble_world_cache_key = ""
	_realm_layout_cache_key = ""
	_subregion_layout_cache_key = ""
	_prov_name_layout_cache_key = ""
	for pid in _gp_emblem_nodes:
		var ctl: Control = _gp_emblem_nodes[pid] as Control
		if ctl != null and _gp_by_place.has(pid):
			var gp: Dictionary = _gp_by_place[pid]
			var place_rec: Dictionary = _place_by_id.get(pid, {})
			TooltipLayer.set_tip(ctl, _gp_tooltip_content(gp, place_rec))
			ctl.accessibility_name = _gp_a11y_name(gp)
			ctl.queue_redraw()
	if is_traveler_cluster_picker_open() and not _traveler_cluster_open_members.is_empty():
		_populate_traveler_cluster_popup(_traveler_cluster_open_members)
	if _hover_traveler_idx >= 0 and _hover_traveler_idx < _traveler_clusters.size():
		TooltipLayer.set_tip(self, _traveler_hover_tooltip(_traveler_clusters[_hover_traveler_idx] as Dictionary))
	elif _focus_traveler_idx >= 0 and _focus_traveler_idx < _traveler_clusters.size():
		TooltipLayer.set_tip(self, _traveler_hover_tooltip(_traveler_clusters[_focus_traveler_idx] as Dictionary))
	_relayout()


func _kill_gp_monument_tweens() -> void:
	for tw in _gp_monument_tweens:
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
	_gp_monument_tweens.clear()


func _gp_manifest_tile(gp: Dictionary, fallback: Vector2i) -> Vector2i:
	var gt: Variant = gp.get("tile", null)
	if gt is Array and (gt as Array).size() >= 2:
		return Vector2i(int((gt as Array)[0]), int((gt as Array)[1]))
	if gt is Vector2i:
		return gt as Vector2i
	return fallback


func _gp_emblem_texture_info(kind: String) -> Dictionary:
	var cfg_map: Dictionary = Dictionary(_zcfg.get("gp_emblem_textures", {}))
	if cfg_map.has(kind):
		var configured: String = str(cfg_map[kind]).strip_edges()
		if configured != "":
			var ctex: Texture2D = _load_gp_symbol_texture(configured)
			if ctex != null:
				_gp_emblem_textures[kind] = ctex
				return {"tex": ctex, "missing_configured": false}
			return {"tex": null, "missing_configured": true}
	if not _gp_emblem_textures.has(kind):
		var path: String = "%s/gp_%s.png" % [GP_SYMBOL_DIR, kind]
		_gp_emblem_textures[kind] = _load_gp_symbol_texture(path)
	return {"tex": _gp_emblem_textures[kind], "missing_configured": false}


static func _load_gp_symbol_texture(path: String) -> Texture2D:
	return _load_image_texture(path)


func _gp_display_names(gp: Dictionary) -> Dictionary:
	var kind: String = str(gp.get("kind", ""))
	var nkey: String = str(gp.get("name_key", ("gp.kind.%s.name" % kind) if kind != "" else ""))
	var hkey: String = str(gp.get("name_han_key", ("gp.kind.%s.name_han" % kind) if kind != "" else ""))
	var en_s: String = _t(nkey) if nkey != "" else str(gp.get("name", kind))
	var han_s: String = _t(hkey) if hkey != "" else str(gp.get("name_han", ""))
	var combined: String = en_s
	if han_s != "" and han_s != en_s:
		combined = "%s · %s" % [en_s, han_s]
	return {"en": en_s, "han": han_s, "combined": combined}


func _gp_stage_readout(gp: Dictionary, include_refinement: bool) -> String:
	var stg: int = int(gp.get("stage", 0))
	var max_s: int = maxi(1, int(gp.get("max_stages", 1)))
	var ref_i: int = int(gp.get("refinement", 0))
	if include_refinement and ref_i > 0:
		return _t("ui.hud.gp.stage_refined", {"stage": stg, "max_stages": max_s, "refinement": ref_i})
	return _t("ui.hud.gp.stage_pill", {"stage": stg, "max_stages": max_s})


func _gp_tooltip_content(gp: Dictionary, place_rec: Dictionary = {}) -> Dictionary:
	var names: Dictionary = _gp_display_names(gp)
	var hname: String = str(gp.get("holder_name", "")).strip_edges()
	var fact_bits := PackedStringArray(
		[_gp_stage_readout(gp, true), hname if hname != "" else _t("ui.hud.gp.holder_unheld")]
	)
	if bool(gp.get("is_patron", false)):
		fact_bits.append("[" + _t("ui.province.gp.patron.badge") + "]")
	var pnk: String = str(gp.get("perk_name", ""))
	var pdk: String = str(gp.get("perk_desc", ""))
	var pt: String = _t(pnk) if pnk != "" else ""
	var pd: String = _t(pdk) if pdk != "" else ""
	var summary_txt: String = ("%s — %s" % [pt, pd]) if (pt != "" and pd != "") else (pd if pd != "" else pt)
	var lines: Array = []
	var place_nm: String = str(gp.get("place_name", place_rec.get("name", "")))
	if place_nm != "":
		lines.append(place_nm)
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	if ss == "unpaid":
		lines.append(
			_t(
				"ui.hud.gp.unpaid_tooltip",
				{"unpaid": int(gp.get("unpaid_seasons", 0)), "ruin": GP_DEFAULT_RUIN_SEASONS}
			)
		)
	elif ss == "damaged":
		lines.append(_t("ui.hud.gp.damaged_tooltip"))
	var wp: String = str(gp.get("work_phase", "idle"))
	if wp == "building":
		lines.append(
			(
				"%s · %s"
				% [
					_t("gp.work.building"),
					_t("ui.hud.gp.building_short", {"seasons": maxi(1, int(gp.get("seasons_left", 1)))})
				]
			)
		)
	elif wp == "funding":
		lines.append(_t("gp.work.funding"))
	return {
		"id": "gp_map:" + str(gp.get("place_id", "")),
		"title": str(names.combined),
		"fact": " · ".join(fact_bits),
		"summary": summary_txt,
		"lines": lines,
		"footer_hint":
		_t("ui.hud.gp.jump_abode") if str(gp.get("holder_kind", "unheld")) == "player" else _t("ui.hud.gp.jump_works")
	}


func _gp_a11y_name(gp: Dictionary) -> String:
	var names: Dictionary = _gp_display_names(gp)
	var bits: PackedStringArray = PackedStringArray(
		[
			str(gp.get("place_name", gp.get("place_id", ""))),
			str(names.combined),
			_gp_stage_readout(gp, true),
		]
	)
	var ss: String = str(gp.get("standing_state", "unbuilt"))
	if ss != "":
		bits.append(_t("gp.state." + ss))
	var wp: String = str(gp.get("work_phase", "idle"))
	if wp == "building":
		bits.append(
			(
				_t("gp.work.building")
				+ " "
				+ _t("ui.hud.gp.building_short", {"seasons": maxi(1, int(gp.get("seasons_left", 1)))})
			)
		)
	if bool(gp.get("is_patron", false)):
		bits.append(_t("ui.province.gp.patron.badge"))
	return ", ".join(bits)


func _build_gp_emblem_control(pid: String, gp: Dictionary, place_rec: Dictionary) -> Control:
	var ctl := Control.new()
	ctl.name = "GpFarEmblem_" + pid
	var pkind: String = str(place_rec.get("kind", ""))
	var is_high_rank: bool = pkind == "great_seat" or pkind == "city"
	var hit_px: float = 36.0 if is_high_rank else GP_MIN_HIT_LAYOUT_PX
	ctl.custom_minimum_size = Vector2(hit_px, hit_px)
	ctl.size = Vector2(hit_px, hit_px)
	ctl.focus_mode = Control.FOCUS_ALL
	ctl.mouse_filter = Control.MOUSE_FILTER_STOP
	ctl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ctl.set_meta(&"gp_place_id", pid)
	ctl.set_meta(&"gp_overlay_kind", "emblem")
	ctl.set_meta(&"gp_hovered", false)
	ctl.set_meta(&"gp_high_rank", is_high_rank)
	ctl.accessibility_name = _gp_a11y_name(gp)
	TooltipLayer.set_tip(ctl, _gp_tooltip_content(gp, place_rec))
	TooltipLayer.set_clickable(ctl, true)
	var gp_copy: Dictionary = gp.duplicate(true)
	ctl.mouse_entered.connect(
		func():
			ctl.set_meta(&"gp_hovered", true)
			ctl.queue_redraw()
	)
	ctl.mouse_exited.connect(
		func():
			ctl.set_meta(&"gp_hovered", false)
			ctl.queue_redraw()
	)
	ctl.focus_entered.connect(ctl.queue_redraw)
	ctl.focus_exited.connect(ctl.queue_redraw)
	ctl.draw.connect(_draw_gp_emblem_control.bind(ctl, gp_copy, is_high_rank))
	ctl.gui_input.connect(_on_gp_overlay_input.bind(ctl, pid, gp_copy))
	return ctl


func _draw_gp_emblem_control(ctl: Control, gp: Dictionary, is_high_rank: bool) -> void:
	var kind: String = str(gp.get("kind", ""))
	var side: float = 32.0 if is_high_rank else 28.0
	var r := Rect2((ctl.size - Vector2(side, side)) * 0.5, Vector2(side, side))
	var hovered: bool = bool(ctl.get_meta(&"gp_hovered", false))
	var focused: bool = ctl.has_focus()
	var tex_info: Dictionary = _gp_emblem_texture_info(kind)
	var tex: Texture2D = tex_info.get("tex", null) as Texture2D
	if tex != null:
		# Borderless Style-G woodblock landmark sprite (matching great_seat.png): zero box frame, zero +R text.
		var tint: Color = Color(1.15, 1.05, 0.82, 1.0) if (hovered or focused) else Color.WHITE
		ctl.draw_texture_rect(tex, r, false, tint)
	elif bool(tex_info.get("missing_configured", false)):
		# Explicit dev-mode configured-missing asset indicator (circular, never a kanji box).
		var mc: Vector2 = r.get_center()
		ctl.draw_circle(mc, side * 0.34, Color("#241220", 0.92))
		ctl.draw_arc(mc, side * 0.34, 0.0, TAU, 24, Color("#D62898", 1.0), 2.0, false)
	else:
		# Borderless cartographic brass diamond fallback when an unknown kind has no symbol texture.
		var dc: Vector2 = r.get_center()
		var rad: float = side * 0.28
		ctl.draw_colored_polygon(
			PackedVector2Array(
				[
					dc + Vector2(0, -rad - 2.0),
					dc + Vector2(rad + 2.0, 0),
					dc + Vector2(0, rad + 2.0),
					dc + Vector2(-rad - 2.0, 0)
				]
			),
			Color("#1B1009", 0.95)
		)
		ctl.draw_colored_polygon(
			PackedVector2Array(
				[dc + Vector2(0, -rad), dc + Vector2(rad, 0), dc + Vector2(0, rad), dc + Vector2(-rad, 0)]
			),
			Color("#C9A25A", 0.98)
		)
	if bool(gp.get("is_patron", false)):
		# Tiny tasteful cinnabar wax-seal dot (~6 px circle with thin dark ink rim) at the lower-right foot.
		var dot_pos := Vector2(r.end.x - 4.0, r.end.y - 4.0)
		ctl.draw_circle(dot_pos, 3.8, Color("#1B1009", 0.95))
		ctl.draw_circle(dot_pos, 2.8, Color("#9E211D", 1.0))
	if focused:
		# Circular keyboard/gamepad focus halo (visible only while focused; never a rectangular box).
		var fc: Vector2 = r.get_center()
		var fr: float = side * 0.50
		ctl.draw_arc(fc, fr, 0.0, TAU, 28, Color("#1B1009", 0.85), 3.0, false)
		ctl.draw_arc(fc, fr, 0.0, TAU, 28, Color("#F6DC8A", 0.96), 1.6, false)


func _on_gp_overlay_input(event: InputEvent, ctl: Control, pid: String, gp: Dictionary) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			great_project_emblem_clicked.emit(pid, gp.duplicate(true))
			ctl.accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			great_project_emblem_clicked.emit(pid, gp.duplicate(true))
			ctl.accept_event()
		elif ke.physical_keycode == KEY_V:
			# Open-land guard (UX R8): V on a focused landmark symbol does not hijack to open-land province.
			ctl.accept_event()
	elif event is InputEventJoypadButton and event.pressed:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_A:
			great_project_emblem_clicked.emit(pid, gp.duplicate(true))
			ctl.accept_event()
		elif jb.button_index == JOY_BUTTON_Y:
			great_project_tooltip_requested.emit(ctl)
			ctl.accept_event()


func _relayout_great_projects(_w: float, _sc: float) -> void:
	if _gp_emblem_nodes.is_empty():
		return
	var ew: float = emblem_fade_weight()
	var view_r := Rect2(Vector2.ZERO, size)
	var far_seat_px: float = float(_zcfg.get("far_seat_px", 40.0))
	for pid in _gp_emblem_nodes:
		var ctl: Control = _gp_emblem_nodes[pid] as Control
		if ctl == null:
			continue
		var gp: Dictionary = _gp_by_place.get(pid, {})
		var p: Dictionary = _place_by_id.get(pid, {})
		var t: Vector2i = _gp_manifest_tile(gp, p.tile if p.get("tile") is Vector2i else Vector2i(-1, -1))
		if t.x < 0 or ew <= 0.01:
			ctl.visible = false
			ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ctl.focus_mode = Control.FOCUS_NONE
			continue
		var at: Vector2 = tile_to_local(t)
		var is_seat: bool = str(p.get("kind", "")) == "great_seat"
		var pos: Vector2
		if is_seat:
			var off_x: float = far_seat_px * 0.42 + 2.0
			pos = Vector2(at.x + off_x, at.y - ctl.size.y * 0.78)
		else:
			pos = Vector2(at.x - ctl.size.x * 0.5, at.y - ctl.size.y * 0.82)
		ctl.position = pos
		var local_r := Rect2(pos, ctl.size)
		var global_r := Rect2(global_position + pos, ctl.size)
		var shown: bool = view_r.encloses(local_r)
		if shown:
			for z in _blocked:
				if (z as Rect2).intersects(global_r):
					shown = false
					break
		ctl.visible = shown
		ctl.modulate.a = clampf(ew, 0.0, 1.0)
		var interactive: bool = shown and ew >= 0.5
		ctl.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
		ctl.focus_mode = Control.FOCUS_ALL if interactive else Control.FOCUS_NONE
		if not interactive and ctl.has_focus():
			ctl.release_focus()


## Paints a warm paper-sea backdrop outside [param map_rect] so far-zoom letterboxing never exposes a stark dark void
## (and adds only a gentle outer rosewood vignette when [TerrainView] already extends seamless painted sea across the
## full viewport). Never touches or modifies any painted map tile inside [param map_rect].
func _draw_outer_paper_sea_backdrop(map_rect: Rect2, w: float, terrain: bool, painted: bool) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var paper_sea_far: Color = _backdrop_far.lerp(Color("#9EB7C2"), 0.72)
	var paper_sea_near: Color = _backdrop_near.lerp(Color("#89A8B8"), 0.58)
	var sea_col: Color = paper_sea_far.lerp(paper_sea_near, w)
	if not painted:
		var bg_alpha: float = (1.0 - w) if terrain else 1.0
		if bg_alpha > 0.005:
			draw_rect(Rect2(Vector2.ZERO, size), Color(sea_col, bg_alpha))
			# Subtle horizontal paper-grain wash bands strictly outside map_rect to match nautical parchment feel
			var outer_strips: Array[Rect2] = _outer_margin_rects(map_rect)
			var band_col := Color(0.95, 0.91, 0.80, 0.14 * bg_alpha)
			var seam_col := Color(0.24, 0.18, 0.12, 0.18 * bg_alpha)
			for strip in outer_strips:
				draw_rect(strip, band_col)
			if not outer_strips.is_empty():
				draw_rect(map_rect.grow(1.0), seam_col, false, 2.0)
	# Gentle outer rosewood vignette framing the viewport perimeter at far zoom (never occludes land or sea inside map_rect)
	var vig_w: float = (1.0 - w) * (0.14 if painted else 0.22)
	if vig_w > 0.005:
		var edge: float = 16.0
		var vcol := Color(0.11, 0.07, 0.05, vig_w)
		draw_rect(Rect2(0.0, 0.0, size.x, edge), vcol)
		draw_rect(Rect2(0.0, maxf(0.0, size.y - edge), size.x, edge), vcol)
		draw_rect(Rect2(0.0, edge, edge, maxf(0.0, size.y - edge * 2.0)), vcol)
		draw_rect(Rect2(maxf(0.0, size.x - edge), edge, edge, maxf(0.0, size.y - edge * 2.0)), vcol)


func _outer_margin_rects(map_rect: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var vp := Rect2(Vector2.ZERO, size)
	var clipped: Rect2 = map_rect.intersection(vp)
	if clipped.size.x <= 0.0 or clipped.size.y <= 0.0:
		out.append(vp)
		return out
	if clipped.position.y > 0.5:
		out.append(Rect2(0.0, 0.0, size.x, clipped.position.y))
	if clipped.end.y < size.y - 0.5:
		out.append(Rect2(0.0, clipped.end.y, size.x, size.y - clipped.end.y))
	if clipped.position.x > 0.5:
		out.append(Rect2(0.0, clipped.position.y, clipped.position.x, clipped.size.y))
	if clipped.end.x < size.x - 0.5:
		out.append(Rect2(clipped.end.x, clipped.position.y, size.x - clipped.end.x, clipped.size.y))
	return out


func _draw_far_landmark_names(
	ew: float, taken: Dictionary, fallback_font: Font, visible_realm_names: Dictionary = {}
) -> void:
	var use_font: Font = _region_font if _region_font != null else fallback_font
	if use_font == null:
		return
	var hud_exclusions: Array[Rect2] = _label_exclusion_rects()
	var vp_bounds := Rect2(
		Vector2(LABEL_EDGE_MARGIN, LABEL_EDGE_MARGIN),
		Vector2(maxf(0.0, size.x - LABEL_EDGE_MARGIN * 2.0), maxf(0.0, size.y - LABEL_EDGE_MARGIN * 2.0))
	)
	var fs: int = 12
	var ink := Color("#1B1009", 0.94 * ew)
	var halo := Color("#F3E8CE", 0.92 * ew)
	for pid in _gp_emblem_nodes:
		var ctl: Control = _gp_emblem_nodes[pid] as Control
		if ctl == null or not ctl.visible:
			continue
		var gp: Dictionary = _gp_by_place.get(pid, {})
		# Quiet far-map default: place name only — NEVER print +R on the far paper campaign map (AC-HUD-GP-01).
		var pname: String = str(gp.get("place_name", "")).strip_edges()
		if pname == "":
			continue
		var place_rec: Dictionary = _place_by_id.get(pid, {})
		if (
			str(place_rec.get("kind", "")) == "great_seat"
			and not visible_realm_names.is_empty()
			and visible_realm_names.has(pname.to_upper())
		):
			continue
		var tsz: Vector2 = use_font.get_string_size(pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var pad := Vector2(6.0, 2.0)
		var bsz: Vector2 = tsz + pad
		var cand := Rect2(Vector2(ctl.position.x + (ctl.size.x - bsz.x) * 0.5, ctl.position.y + ctl.size.y + 1.0), bsz)
		if not vp_bounds.encloses(cand) or _intersects_any(hud_exclusions, cand):
			continue
		if _box_taken(taken, cand):
			continue
		_take_box(taken, cand.grow(2.0))
		var baseline := Vector2(cand.position.x + 3.0, cand.position.y + use_font.get_ascent(fs) + 1.0)
		draw_string_outline(use_font, baseline, pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, halo)
		draw_string(use_font, baseline, pname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


# --- Traveler Overlay & Accessible Cluster Picker Popover (`design/ux/observer-and-chronicle.md` §7.2) ----------------


## Updates the active MapView Traveler Overlay from deep-copied `GameQuery.active_travelers()` DTO rows.
## Enforces anti-clutter caps (`off`: 0; `watched`: <= 32; `arc_leads`: <= 40; `elites`: <= 40), strict Mortal
## Redaction (`agency_visible == false` never draws trails/arrowheads or reveals destination/ETA/goal), tight
## clustering (`<= 24 px`), and `>= 32 x 32` layout-px hit areas.
func set_travelers(
	rows: Array, filter_id: String = "off", reduced_motion: bool = false, observer_mode: bool = true
) -> void:
	var filt: String = filter_id.strip_edges().to_lower()
	_traveler_filter = filt
	_traveler_reduced_motion = reduced_motion
	_traveler_observer_mode = observer_mode
	if filt == "off" or rows.is_empty():
		_traveler_rows.clear()
		_traveler_trails.clear()
		_traveler_clusters.clear()
		_hover_traveler_idx = -1
		_hover_traveler_sig = ""
		_focus_traveler_idx = -1
		close_traveler_cluster_picker()
		if _alive != null:
			_alive.clear_traveler_overlay()
		_update_cursor_shape()
		queue_redraw()
		return

	var cap: int = TRAVELER_CAP_ELITES
	match filt:
		"watched":
			cap = TRAVELER_CAP_WATCHED
		"arc_leads":
			cap = TRAVELER_CAP_ARC_LEADS
		"elites":
			cap = TRAVELER_CAP_ELITES

	var kept: Array = []
	for raw in rows:
		if kept.size() >= cap:
			break
		if not (raw is Dictionary):
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var pid: String = str(row.get("pid", "")).strip_edges()
		if pid == "":
			continue
		kept.append(row)
	_traveler_rows = kept
	_rebuild_traveler_overlay()
	_sync_alive_travelers()
	if is_traveler_cluster_picker_open():
		if _traveler_clusters.is_empty():
			close_traveler_cluster_picker()
		elif not _traveler_cluster_open_members.is_empty():
			_populate_traveler_cluster_popup(_traveler_cluster_open_members)
	queue_redraw()


## Returns true when keyboard/gamepad focus currently highlights a visible traveler disc or cluster.
func has_focused_traveler() -> bool:
	return _focus_traveler_idx >= 0 and _focus_traveler_idx < _traveler_clusters.size()


## Clears keyboard/gamepad traveler disc focus cleanly and updates [AliveLayer] and [TooltipLayer].
func clear_traveler_focus() -> bool:
	if _focus_traveler_idx < 0:
		return false
	_focus_traveler_idx = -1
	if _alive != null:
		_alive.set_traveler_interaction_state(_hover_traveler_idx, -1)
	if _hover_traveler_idx < 0:
		TooltipLayer.set_tip(self, "")
	queue_redraw()
	traveler_focus_changed.emit({})
	return true


## Cycles keyboard/gamepad focus across visible traveler discs (`step > 0` forward, `step < 0` backward),
## panning gently if needed, drawing the double focus ring on [AliveLayer], and updating [TooltipLayer].
func cycle_traveler_focus(step: int = 1) -> bool:
	if _traveler_filter == "off":
		return false
	if _traveler_clusters.is_empty():
		if _traveler_rows.is_empty():
			return false
		for raw_r in _traveler_rows:
			if not (raw_r is Dictionary):
				continue
			var r: Dictionary = raw_r as Dictionary
			var st: Vector2 = _resolve_traveler_tile(r.get("step_pos", null), str(r.get("route_step_id", "")))
			if st.x < 0.0 or st.y < 0.0:
				st = _resolve_traveler_tile(r.get("origin_pos", null), str(r.get("origin_id", "")))
			if st.x >= 0.0 and st.y >= 0.0:
				_center = st
				_clamp_center()
				_relayout()
				break
		if _traveler_clusters.is_empty():
			return false

	var n: int = _traveler_clusters.size()
	var dir: int = -1 if step < 0 else 1
	var next_idx: int = (
		(0 if dir > 0 else n - 1)
		if (_focus_traveler_idx < 0 or _focus_traveler_idx >= n)
		else posmod(_focus_traveler_idx + dir, n)
	)
	var target_cl: Dictionary = _traveler_clusters[next_idx] as Dictionary
	var target_sig: String = str(target_cl.get("sig", ""))
	var target_pid: String = str(target_cl.get("pid", ""))
	var target_pos: Vector2 = target_cl.get("pos", Vector2.ZERO) as Vector2
	if size.x > 72.0 and size.y > 72.0:
		var inner_rect := Rect2(Vector2.ZERO, size).grow(-36.0)
		if not inner_rect.has_point(target_pos):
			var target_tile: Vector2 = local_to_tile(target_pos)
			if _grid_size.x > 0 and _grid_size.y > 0:
				target_tile = target_tile.clamp(Vector2.ZERO, Vector2(_grid_size))
			centre_on(target_tile)
			for ci in _traveler_clusters.size():
				var cdict: Dictionary = _traveler_clusters[ci] as Dictionary
				if str(cdict.get("sig", "")) == target_sig or str(cdict.get("pid", "")) == target_pid:
					next_idx = ci
					break

	_focus_traveler_idx = clampi(next_idx, 0, maxi(0, _traveler_clusters.size() - 1))
	if is_inside_tree() and is_visible_in_tree() and not has_focus():
		grab_focus()
	if _alive != null:
		_alive.set_traveler_interaction_state(_hover_traveler_idx, _focus_traveler_idx)
	var cl: Dictionary = _traveler_clusters[_focus_traveler_idx] as Dictionary
	TooltipLayer.set_tip(self, _traveler_hover_tooltip(cl))
	queue_redraw()
	traveler_focus_changed.emit(cl.duplicate(true))
	return true


## Activates the currently focused traveler disc (`traveler_selected` for single disc, or opens
## the accessible Cluster Picker Popover for multi-member clusters).
func activate_focused_traveler() -> bool:
	if _focus_traveler_idx < 0 or _focus_traveler_idx >= _traveler_clusters.size():
		return false
	_activate_traveler_cluster(_focus_traveler_idx)
	return true


## Returns true when the Traveler Cluster Picker Popover is currently open and visible.
func is_traveler_cluster_picker_open() -> bool:
	return (
		_traveler_cluster_popup != null
		and is_instance_valid(_traveler_cluster_popup)
		and _traveler_cluster_popup.visible
	)


## Closes the Traveler Cluster Picker Popover cleanly and resets cluster focus highlight.
func close_traveler_cluster_picker() -> void:
	if _traveler_cluster_popup != null and is_instance_valid(_traveler_cluster_popup):
		_traveler_cluster_popup.hide()
		_traveler_cluster_popup.visible = false
	_traveler_cluster_open_members.clear()
	if _focus_traveler_idx >= 0:
		_focus_traveler_idx = -1
		if _alive != null:
			_alive.set_traveler_interaction_state(_hover_traveler_idx, -1)
		queue_redraw()


## Returns hit-test metadata (`[{"pid", "cluster_pids", "rect", "screen_rect"}]`) for every visible traveler
## disc or cluster, guaranteeing each `rect` and `screen_rect` is at least `32 x 32` layout px.
func get_traveler_hit_rects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw_cl in _traveler_clusters:
		if not (raw_cl is Dictionary):
			continue
		var cl: Dictionary = raw_cl as Dictionary
		var r: Rect2 = cl.get("rect", Rect2()) as Rect2
		var sr: Rect2 = cl.get("screen_rect", Rect2()) as Rect2
		out.append({
			"pid": str(cl.get("pid", "")),
			"cluster_pids": Array(cl.get("pids", [])).duplicate(),
			"rect": r,
			"screen_rect": sr,
		})
	return out


## Deterministically opens the accessible Cluster Picker Popover for visible cluster index [param idx].
## Returns true when the cluster exists and the popover was opened, or false when [param idx] is out of range.
func open_traveler_cluster_picker_for_index(idx: int) -> bool:
	if idx < 0 or idx >= _traveler_clusters.size():
		return false
	var cl: Dictionary = _traveler_clusters[idx] as Dictionary
	var members: Array = Array(cl.get("members", []))
	if members.is_empty():
		return false
	_ensure_traveler_cluster_popup()
	_focus_traveler_idx = idx
	if _alive != null:
		_alive.set_traveler_interaction_state(_hover_traveler_idx, _focus_traveler_idx)
	_populate_traveler_cluster_popup(members)

	var row_h: float = 54.0
	var desired_scroll_h: float = minf(TRAVELER_PICKER_MAX_SCROLL_H, maxf(56.0, float(members.size()) * row_h + 6.0))
	var pop_w: int = int(TRAVELER_PICKER_WIDTH)
	var pop_h: int = int(ceilf(desired_scroll_h + 60.0))
	if _traveler_cluster_scroll != null:
		_traveler_cluster_scroll.custom_minimum_size = Vector2(TRAVELER_PICKER_WIDTH - 24.0, desired_scroll_h)

	var anchor_local: Vector2 = cl.get("pos", Vector2.ZERO) as Vector2
	var anchor_global: Vector2 = global_position + anchor_local
	var vp_sz: Vector2 = Vector2(1280.0, 720.0)
	if is_inside_tree():
		var vr: Rect2 = get_viewport_rect()
		if vr.size.x > 0.0 and vr.size.y > 0.0:
			vp_sz = vr.size
	elif size.x > 0.0 and size.y > 0.0:
		vp_sz = size

	var max_w: int = maxi(280, int(floorf(vp_sz.x - 24.0)))
	var max_h: int = maxi(160, int(floorf(vp_sz.y - 24.0)))
	pop_w = mini(pop_w, max_w)
	pop_h = mini(pop_h, max_h)
	var safe_bottom: int = int(floorf(vp_sz.y)) - 60
	if is_inside_tree() and get_parent() != null:
		var z4_ctl: Control = get_parent().get_node_or_null("Z4BottomToolbar") as Control
		if z4_ctl != null and z4_ctl.visible and z4_ctl.size.y > 0.5:
			safe_bottom = mini(safe_bottom, int(floorf(z4_ctl.get_global_rect().position.y)) - 8)
	var max_y: int = maxi(12, mini(int(vp_sz.y) - pop_h - 12, safe_bottom - pop_h))
	var centered_y: int = int(roundf(anchor_global.y - float(pop_h) * 0.5))
	var desired_y: int = centered_y
	if centered_y + pop_h > safe_bottom:
		var flipped_y: int = int(roundf(anchor_global.y - float(pop_h) - 18.0))
		desired_y = flipped_y if flipped_y >= 12 else max_y
	var px: int = clampi(int(roundf(anchor_global.x + 18.0)), 12, maxi(12, int(vp_sz.x) - pop_w - 12))
	var py: int = clampi(desired_y, 12, max_y)

	_traveler_cluster_popup.min_size = Vector2i(mini(320, pop_w), mini(140, pop_h))
	_traveler_cluster_popup.max_size = Vector2i(max_w, max_h)
	if is_inside_tree():
		_traveler_cluster_popup.popup(Rect2i(px, py, pop_w, pop_h))
	else:
		_traveler_cluster_popup.position = Vector2i(px, py)
		_traveler_cluster_popup.size = Vector2i(pop_w, pop_h)
		_traveler_cluster_popup.visible = true

	var first_btn: Button = _first_cluster_picker_row_button()
	if first_btn != null and is_inside_tree():
		first_btn.grab_focus.call_deferred()
	queue_redraw()
	return true


func _is_traveler_reduced_motion() -> bool:
	return _traveler_reduced_motion or is_reduced_motion_active()


func _sync_alive_travelers() -> void:
	if _alive == null:
		return
	if _traveler_filter == "off" or (_traveler_trails.is_empty() and _traveler_clusters.is_empty()):
		_alive.clear_traveler_overlay()
		return
	_alive.set_traveler_overlay(
		_traveler_trails,
		_traveler_clusters,
		_is_traveler_reduced_motion(),
		_colourblind,
		_hover_traveler_idx,
		_focus_traveler_idx
	)


func _traveler_hit_side(is_cluster: bool) -> float:
	var base: float = TRAVELER_CLUSTER_HIT_LAYOUT_PX if is_cluster else TRAVELER_MIN_HIT_LAYOUT_PX
	var scale_f: float = 1.0
	if is_inside_tree() and get_window() != null:
		scale_f = maxf(0.25, float(get_window().content_scale_factor))
	if scale_f < 0.75:
		return maxf(base, ceilf(24.0 / scale_f))
	return maxf(TRAVELER_MIN_HIT_LAYOUT_PX, base)


func _resolve_traveler_tile(pos_val: Variant, place_id: String = "") -> Vector2:
	if pos_val is Vector2:
		var v2: Vector2 = pos_val as Vector2
		if v2.x > 0.0 or v2.y > 0.0:
			return v2
	elif pos_val is Vector2i:
		var vi: Vector2i = pos_val as Vector2i
		if vi.x > 0 or vi.y > 0:
			return Vector2(float(vi.x), float(vi.y))
	elif pos_val is Array and (pos_val as Array).size() >= 2:
		var ax: float = float((pos_val as Array)[0])
		var ay: float = float((pos_val as Array)[1])
		if ax > 0.0 or ay > 0.0:
			return Vector2(ax, ay)
	if place_id != "" and _place_by_id.has(place_id):
		var pl: Dictionary = _place_by_id[place_id] as Dictionary
		var pt: Variant = pl.get("tile", null)
		if pt is Vector2i:
			return Vector2(pt as Vector2i)
		if pt is Vector2:
			return pt as Vector2
		if pt is Array and (pt as Array).size() >= 2:
			return Vector2(float((pt as Array)[0]), float((pt as Array)[1]))
	return Vector2(-1.0, -1.0)


func _traveler_tile_to_local(tile_v: Vector2) -> Vector2:
	return _origin() + (tile_v + Vector2(0.5, 0.5)) * tile_scale()


static func _traveler_icon_key_for_flags(has_watched: bool, has_arc_lead: bool, has_elite: bool) -> String:
	if has_watched:
		return "badge_watch_star"
	if has_arc_lead:
		return "seal_thien_dao"
	if has_elite:
		return "medal_observer_elite"
	return "badge_cat_travel"


func _build_traveler_trail_points(
	row: Dictionary, orig_tile: Vector2, step_tile: Vector2, dest_tile: Vector2
) -> PackedVector2Array:
	# Strict Mortal Redaction: NEVER build a trail when agency_visible is false.
	if not bool(row.get("agency_visible", false)):
		return PackedVector2Array()
	var tile_chain: Array[Vector2] = []
	var orig_id: String = str(row.get("origin_id", "")).strip_edges()
	var step_id: String = str(row.get("route_step_id", "")).strip_edges()
	var dest_id: String = str(row.get("dest_id", "")).strip_edges()
	var raw_wps: Variant = row.get("waypoints", null)
	if raw_wps is PackedStringArray or raw_wps is Array:
		for raw_wp in raw_wps:
			var wp_tile := Vector2(-1.0, -1.0)
			if raw_wp is String:
				var wid: String = str(raw_wp).strip_edges()
				if wid == orig_id and orig_tile.x >= 0.0:
					wp_tile = orig_tile
				elif wid == step_id and step_tile.x >= 0.0:
					wp_tile = step_tile
				elif wid == dest_id and dest_tile.x >= 0.0:
					wp_tile = dest_tile
				else:
					wp_tile = _resolve_traveler_tile(null, wid)
			else:
				wp_tile = _resolve_traveler_tile(raw_wp, "")
			if wp_tile.x >= 0.0 and wp_tile.y >= 0.0:
				if tile_chain.is_empty() or tile_chain[tile_chain.size() - 1].distance_squared_to(wp_tile) > 0.01:
					tile_chain.append(wp_tile)

	var has_dest: bool = (
		dest_tile.x >= 0.0
		and not tile_chain.is_empty()
		and tile_chain[tile_chain.size() - 1].distance_squared_to(dest_tile) <= 0.25
	)
	if tile_chain.size() < 2 or not has_dest:
		tile_chain.clear()
		for cand in [orig_tile, step_tile, dest_tile]:
			if cand.x >= 0.0 and cand.y >= 0.0:
				if tile_chain.is_empty() or tile_chain[tile_chain.size() - 1].distance_squared_to(cand) > 0.01:
					tile_chain.append(cand)

	var pts := PackedVector2Array()
	if tile_chain.size() < 2:
		return pts
	for tv in tile_chain:
		var lp: Vector2 = _traveler_tile_to_local(tv)
		if pts.is_empty() or pts[pts.size() - 1].distance_to(lp) >= 1.0:
			pts.append(lp)
	return pts


func _rebuild_traveler_overlay() -> void:
	_traveler_trails.clear()
	_traveler_clusters.clear()
	if _traveler_filter == "off" or _traveler_rows.is_empty():
		_hover_traveler_idx = -1
		_hover_traveler_sig = ""
		return

	var has_vp: bool = size.x > 0.0 and size.y > 0.0
	var vp_rect := Rect2(Vector2.ZERO, size).grow(16.0)
	var clusters: Array = []

	for raw in _traveler_rows:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var pid: String = str(row.get("pid", "")).strip_edges()
		if pid == "":
			continue
		var orig_tile: Vector2 = _resolve_traveler_tile(row.get("origin_pos", null), str(row.get("origin_id", "")))
		var step_tile: Vector2 = _resolve_traveler_tile(row.get("step_pos", null), str(row.get("route_step_id", "")))
		if step_tile.x < 0.0 or step_tile.y < 0.0:
			step_tile = orig_tile
		if step_tile.x < 0.0 or step_tile.y < 0.0:
			continue

		var is_w: bool = bool(row.get("watched", false))
		var is_a: bool = bool(row.get("is_arc_lead", false))
		var is_e: bool = bool(row.get("is_elite", false))
		var realm_idx: int = UiSymbols.realm_index_of(row, -1)

		var pos: Vector2 = _traveler_tile_to_local(step_tile)
		var agency_vis: bool = bool(row.get("agency_visible", false))
		if agency_vis:
			var dest_tile: Vector2 = _resolve_traveler_tile(row.get("dest_pos", null), str(row.get("dest_id", "")))
			var trail_pts: PackedVector2Array = _build_traveler_trail_points(row, orig_tile, step_tile, dest_tile)
			if trail_pts.size() >= 2:
				_traveler_trails.append({
					"pid": pid,
					"agency_visible": true,
					"pts": trail_pts,
					"watched": is_w,
					"is_arc_lead": is_a,
					"is_elite": is_e,
				})

		if has_vp and not vp_rect.has_point(pos):
			continue

		var matched_idx: int = -1
		for ci in clusters.size():
			var cpos: Vector2 = (clusters[ci] as Dictionary)["pos"] as Vector2
			if cpos.distance_to(pos) <= TRAVELER_CLUSTER_RADIUS_PX:
				matched_idx = ci
				break

		if matched_idx >= 0:
			var cl: Dictionary = clusters[matched_idx] as Dictionary
			var members: Array = cl["members"] as Array
			var pids: Array = cl["pids"] as Array
			members.append(row)
			pids.append(pid)
			var sp: Vector2 = (cl["sum_pos"] as Vector2) + pos
			cl["sum_pos"] = sp
			cl["pos"] = sp / float(members.size())
			cl["count"] = members.size()
			cl["has_watched"] = bool(cl["has_watched"]) or is_w
			cl["has_arc_lead"] = bool(cl["has_arc_lead"]) or is_a
			cl["has_elite"] = bool(cl["has_elite"]) or is_e
			cl["max_realm_index"] = maxi(int(cl.get("max_realm_index", -1)), realm_idx)
		else:
			clusters.append({
				"pid": pid,
				"pids": [pid],
				"members": [row],
				"pos": pos,
				"sum_pos": pos,
				"count": 1,
				"has_watched": is_w,
				"has_arc_lead": is_a,
				"has_elite": is_e,
				"max_realm_index": realm_idx,
			})

	var _mla_tr := preload("res://src/ui/widgets/map_label_avoidance.gd")
	var _tr_lbl_occ: Array[Rect2] = _drawn_sect_label_rects.duplicate()
	if _tr_lbl_occ.is_empty():
		var _sc_t: float = maxf(tile_scale(), _fit_px())
		for tb in _gsl_realm_label_tile_boxes(): _tr_lbl_occ.append(Rect2(_origin() + tb.position * _sc_t, tb.size * _sc_t))
	var _tr_occ: Array[Rect2] = _tr_lbl_occ.duplicate()
	_tr_occ.append_array(_gsl_placed_badge_rects)
	_tr_occ.append_array(_mla_tr.collect_sprite_rects(_gp_layer, _layer))
	_drawn_traveler_pin_rects = _mla_tr.repulse_traveler_clusters(clusters, _tr_occ, size, global_position, _traveler_hit_side(false), _traveler_hit_side(true))
	for raw_cl in clusters:
		var cl: Dictionary = raw_cl as Dictionary
		var pids_arr: Array = cl["pids"] as Array
		var pids_str := PackedStringArray()
		for p_item in pids_arr: pids_str.append(str(p_item))
		cl["sig"] = ",".join(pids_str)
		cl["icon_key"] = _traveler_icon_key_for_flags(bool(cl["has_watched"]), bool(cl["has_arc_lead"]), bool(cl["has_elite"]))
	for raw_tr_d in _traveler_trails:
		if raw_tr_d is Dictionary and (raw_tr_d as Dictionary).get("pts", null) is PackedVector2Array:
			(raw_tr_d as Dictionary)["pts"] = _mla_tr.deflect_route_pts_clear_of_labels((raw_tr_d as Dictionary)["pts"] as PackedVector2Array, _tr_lbl_occ, 12.0)
	_traveler_clusters = clusters

	if _hover_traveler_idx >= _traveler_clusters.size():
		_hover_traveler_idx = -1
		_hover_traveler_sig = ""
	if _focus_traveler_idx >= _traveler_clusters.size():
		_focus_traveler_idx = -1


func _traveler_cluster_index_at(local_pos: Vector2) -> int:
	if _traveler_clusters.is_empty():
		return -1
	var best_idx: int = -1
	var best_d2: float = INF
	for i in _traveler_clusters.size():
		var cl: Dictionary = _traveler_clusters[i] as Dictionary
		var r: Rect2 = cl.get("rect", Rect2()) as Rect2
		if r.has_point(local_pos):
			var cpos: Vector2 = cl.get("pos", r.get_center()) as Vector2
			var d2: float = cpos.distance_squared_to(local_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i
	return best_idx


func _activate_traveler_cluster(idx: int) -> void:
	if idx < 0 or idx >= _traveler_clusters.size():
		return
	var cl: Dictionary = _traveler_clusters[idx] as Dictionary
	var members: Array = Array(cl.get("members", []))
	if members.is_empty():
		return
	if members.size() == 1:
		close_traveler_cluster_picker()
		var pid: String = str((members[0] as Dictionary).get("pid", "")).strip_edges()
		if pid != "":
			traveler_selected.emit(pid)
	else:
		open_traveler_cluster_picker_for_index(idx)


func _traveler_eta_text(eta_i: int, dest_nm: String) -> String:
	if eta_i <= 1:
		return _t("ui.map.cluster_picker_eta_one", {"dest": dest_nm})
	return _t("ui.map.cluster_picker_eta", {"eta": eta_i, "dest": dest_nm})


func _traveler_hover_tooltip(cluster: Dictionary) -> Dictionary:
	var members: Array = Array(cluster.get("members", []))
	if members.is_empty():
		return {}
	if members.size() == 1:
		var row: Dictionary = members[0] as Dictionary
		var pid: String = str(row.get("pid", ""))
		var nm: String = str(row.get("name", pid))
		var realm_nm: String = Loc.en_realm(str(row.get("realm_name", "")).strip_edges(), _loc())
		var sect_nm: String = str(row.get("sect_name", "")).strip_edges()
		var fact_parts := PackedStringArray()
		if realm_nm != "":
			fact_parts.append(realm_nm)
		if sect_nm != "":
			fact_parts.append(sect_nm)
		var lines: Array[String] = []
		if bool(row.get("agency_visible", false)):
			var goal_lbl: String = str(row.get("goal_label", "")).strip_edges()
			if goal_lbl != "":
				lines.append(goal_lbl)
			var orig_nm: String = str(row.get("origin_name", "")).strip_edges()
			var dest_nm: String = str(row.get("dest_name", "")).strip_edges()
			var eta_i: int = maxi(1, int(row.get("eta_seasons", 1)))
			var eta_txt: String = _traveler_eta_text(eta_i, dest_nm)
			if orig_nm != "":
				lines.append("%s · %s" % [orig_nm, eta_txt])
			else:
				lines.append(eta_txt)
		else:
			# Strict Mortal Redaction: NEVER leak destination, ETA, or goal.
			lines.append(_t("ui.map.cluster_picker_veiled"))
		var tip: Dictionary = {
			"id": "traveler:%s" % pid,
			"title": nm,
			"lines": lines,
		}
		if not fact_parts.is_empty():
			tip["fact"] = " · ".join(fact_parts)
		return tip

	var lines_cl: Array[String] = []
	var shown: int = mini(5, members.size())
	for i in shown:
		var m: Dictionary = members[i] as Dictionary
		var m_nm: String = str(m.get("name", m.get("pid", "")))
		var m_rlm: String = str(m.get("realm_name", "")).strip_edges()
		lines_cl.append("%s (%s)" % [m_nm, m_rlm] if m_rlm != "" else m_nm)
	if members.size() > shown:
		lines_cl.append("+%d" % (members.size() - shown))
	return {
		"id": "traveler_cluster:%s" % str(cluster.get("sig", "")),
		"title": _t("ui.map.cluster_picker_title", {"n": members.size()}),
		"lines": lines_cl,
	}


func _ensure_traveler_cluster_popup() -> void:
	if _traveler_cluster_popup != null and is_instance_valid(_traveler_cluster_popup):
		return
	_traveler_cluster_popup = PopupPanel.new()
	_traveler_cluster_popup.name = "TravelerClusterPickerPopup"
	_traveler_cluster_popup.borderless = true
	_traveler_cluster_popup.transparent_bg = false
	_traveler_cluster_popup.add_theme_stylebox_override(
		&"panel",
		WindowUiHelpers.sb(
			TRAVELER_COLOR_ROSEWOOD,
			TRAVELER_COLOR_BRASS,
			2,
			4,
			10.0,
			8.0,
			8,
			Color(0.03, 0.01, 0.01, 0.60)
		)
	)
	_traveler_cluster_popup.popup_hide.connect(_on_traveler_cluster_popup_hide)
	_traveler_cluster_popup.window_input.connect(_on_traveler_cluster_popup_input)
	add_child(_traveler_cluster_popup)

	var root_col := VBoxContainer.new()
	root_col.name = "ClusterPickerRoot"
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_theme_constant_override(&"separation", 6)
	_traveler_cluster_popup.add_child(root_col)

	var hdr := HBoxContainer.new()
	hdr.name = "ClusterPickerHeader"
	hdr.add_theme_constant_override(&"separation", 8)
	root_col.add_child(hdr)

	_traveler_cluster_title = Label.new()
	_traveler_cluster_title.name = "ClusterPickerTitle"
	_traveler_cluster_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_traveler_cluster_title.add_theme_font_size_override(&"font_size", 15)
	_traveler_cluster_title.add_theme_color_override(&"font_color", TRAVELER_COLOR_BONE)
	hdr.add_child(_traveler_cluster_title)

	_traveler_cluster_close_btn = Button.new()
	_traveler_cluster_close_btn.name = "ClusterPickerCloseButton"
	_traveler_cluster_close_btn.focus_mode = Control.FOCUS_ALL
	_traveler_cluster_close_btn.custom_minimum_size = Vector2(64.0, 32.0)
	_style_traveler_rosewood_button(_traveler_cluster_close_btn, 13)
	_traveler_cluster_close_btn.pressed.connect(close_traveler_cluster_picker)
	hdr.add_child(_traveler_cluster_close_btn)

	_traveler_cluster_scroll = ScrollContainer.new()
	_traveler_cluster_scroll.name = "ClusterPickerScroll"
	_traveler_cluster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_traveler_cluster_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_traveler_cluster_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_traveler_cluster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	WindowUiHelpers.style_scrollbar(_traveler_cluster_scroll.get_v_scroll_bar())
	root_col.add_child(_traveler_cluster_scroll)

	_traveler_cluster_list = VBoxContainer.new()
	_traveler_cluster_list.name = "ClusterPickerList"
	_traveler_cluster_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_traveler_cluster_list.add_theme_constant_override(&"separation", 6)
	_traveler_cluster_scroll.add_child(_traveler_cluster_list)


func _on_traveler_cluster_popup_hide() -> void:
	_traveler_cluster_open_members.clear()
	if _focus_traveler_idx >= 0:
		_focus_traveler_idx = -1
		if _alive != null:
			_alive.set_traveler_interaction_state(_hover_traveler_idx, -1)
		queue_redraw()


func _on_traveler_cluster_popup_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var kev := event as InputEventKey
		var kc: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if kc == KEY_ESCAPE:
			close_traveler_cluster_picker()
			if _traveler_cluster_popup != null:
				_traveler_cluster_popup.set_input_as_handled()


static func _style_traveler_rosewood_button(btn: Button, font_sz: int = 13) -> void:
	var norm: StyleBoxFlat = WindowUiHelpers.sb(TRAVELER_COLOR_ROSEWOOD_BTN, TRAVELER_COLOR_BRASS, 1, 3, 10.0, 4.0)
	var hov: StyleBoxFlat = WindowUiHelpers.sb_dup(norm, TRAVELER_COLOR_ROSEWOOD_HOVER, TRAVELER_COLOR_BONE, 1)
	var prs: StyleBoxFlat = WindowUiHelpers.sb_dup(norm, TRAVELER_COLOR_ROSEWOOD_PRESS, TRAVELER_COLOR_BRASS, 1)
	btn.add_theme_stylebox_override(&"normal", norm)
	btn.add_theme_stylebox_override(&"hover", hov)
	btn.add_theme_stylebox_override(&"pressed", prs)
	btn.add_theme_stylebox_override(&"hover_pressed", prs)
	btn.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(TRAVELER_COLOR_BONE, TRAVELER_COLOR_INK))
	for k in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		btn.add_theme_color_override(k, TRAVELER_COLOR_BONE)
	btn.add_theme_font_size_override(&"font_size", font_sz)


static func _style_traveler_row_button(btn: Button) -> void:
	var norm: StyleBoxFlat = WindowUiHelpers.sb(TRAVELER_COLOR_PARCHMENT, TRAVELER_COLOR_SEPIA, 1, 3, 8.0, 5.0)
	var hov: StyleBoxFlat = WindowUiHelpers.sb_dup(norm, TRAVELER_COLOR_PARCHMENT_HOVER, TRAVELER_COLOR_INK, 1)
	var prs: StyleBoxFlat = WindowUiHelpers.sb_dup(norm, TRAVELER_COLOR_PARCHMENT_PRESS, TRAVELER_COLOR_INK, 1)
	btn.add_theme_stylebox_override(&"normal", norm)
	btn.add_theme_stylebox_override(&"hover", hov)
	btn.add_theme_stylebox_override(&"pressed", prs)
	btn.add_theme_stylebox_override(&"hover_pressed", prs)
	btn.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(TRAVELER_COLOR_BONE, TRAVELER_COLOR_INK))
	for k in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		btn.add_theme_color_override(k, TRAVELER_COLOR_INK)
	btn.add_theme_font_size_override(&"font_size", 13)


func _populate_traveler_cluster_popup(members: Array) -> void:
	_ensure_traveler_cluster_popup()
	_traveler_cluster_open_members = members.duplicate(true)
	_traveler_cluster_title.text = _t("ui.map.cluster_picker_title", {"n": members.size()})
	var close_lbl: String = _t("ui.map.cluster_picker_close")
	_traveler_cluster_close_btn.text = close_lbl
	_traveler_cluster_close_btn.accessibility_name = close_lbl

	for child in _traveler_cluster_list.get_children():
		_traveler_cluster_list.remove_child(child)
		child.queue_free()

	var select_btns: Array[Button] = []
	var follow_btns: Array = []  # Array of Button or null (only rendered in Observer Mode on visible rows)
	var follow_lbl: String = _t("ui.observer.follow")
	if follow_lbl == "ui.observer.follow":
		follow_lbl = "Follow"

	for i in members.size():
		var row: Dictionary = members[i] as Dictionary
		var pid: String = str(row.get("pid", "")).strip_edges()
		var nm: String = str(row.get("name", pid))
		var realm_nm: String = Loc.en_realm(str(row.get("realm_name", "")).strip_edges(), _loc())
		var agency_vis: bool = bool(row.get("agency_visible", false))
		var status_txt: String
		if agency_vis:
			var dest_nm: String = str(row.get("dest_name", "")).strip_edges()
			var eta_i: int = maxi(1, int(row.get("eta_seasons", 1)))
			var eta_txt: String = _traveler_eta_text(eta_i, dest_nm)
			var goal_lbl: String = str(row.get("goal_label", "")).strip_edges()
			status_txt = ("%s · %s" % [eta_txt, goal_lbl]) if goal_lbl != "" else eta_txt
		else:
			# Strict Mortal Redaction: NEVER expose destination, ETA, or goal in Cluster Picker.
			status_txt = _t("ui.map.cluster_picker_veiled")

		var header_line: String = ("%s · %s" % [nm, realm_nm]) if realm_nm != "" else nm
		var row_box := HBoxContainer.new()
		row_box.name = "ClusterMemberRow_%d" % i
		row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_box.add_theme_constant_override(&"separation", 6)
		_traveler_cluster_list.add_child(row_box)

		var sel_btn := Button.new()
		sel_btn.name = "ClusterMemberSelect_%d" % i
		sel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_btn.custom_minimum_size = Vector2(220.0, 46.0)
		sel_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel_btn.focus_mode = Control.FOCUS_ALL
		sel_btn.clip_text = true
		sel_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sel_btn.text = "%s\n%s" % [header_line, status_txt]
		sel_btn.accessibility_name = "%s, %s" % [header_line, status_txt]
		TooltipLayer.set_tip(sel_btn, "%s\n%s" % [header_line, status_txt])
		var icon_key: String = _traveler_icon_key_for_flags(
			bool(row.get("watched", false)),
			bool(row.get("is_arc_lead", false)),
			bool(row.get("is_elite", false))
		)
		var ic_tex: Texture2D = UiSymbols.tex(icon_key, _colourblind, false)
		if ic_tex != null:
			sel_btn.icon = ic_tex
			sel_btn.expand_icon = true
			sel_btn.add_theme_constant_override(&"icon_max_width", 22)
		_style_traveler_row_button(sel_btn)
		sel_btn.pressed.connect(func() -> void:
			close_traveler_cluster_picker()
			if pid != "":
				traveler_selected.emit(pid)
		)
		row_box.add_child(sel_btn)
		select_btns.append(sel_btn)

		var can_follow: bool = _traveler_observer_mode and agency_vis
		if can_follow:
			var fol_btn := Button.new()
			fol_btn.name = "ClusterMemberFollow_%d" % i
			fol_btn.custom_minimum_size = Vector2(72.0, 46.0)
			fol_btn.focus_mode = Control.FOCUS_ALL
			fol_btn.text = follow_lbl
			var fol_tip: String = _t("ui.observer.follow_tip", {"name": nm})
			fol_btn.accessibility_name = fol_tip if fol_tip != "ui.observer.follow_tip" else ("%s %s" % [follow_lbl, nm])
			TooltipLayer.set_tip(fol_btn, fol_btn.accessibility_name)
			_style_traveler_rosewood_button(fol_btn, 13)
			fol_btn.pressed.connect(func() -> void:
				close_traveler_cluster_picker()
				if pid != "":
					traveler_follow_requested.emit(pid)
			)
			row_box.add_child(fol_btn)
			follow_btns.append(fol_btn)
		else:
			follow_btns.append(null)

	# Wire explicit keyboard & gamepad focus neighbors for deterministic Up/Down/Left/Right navigation.
	var n: int = select_btns.size()
	if n > 0 and is_inside_tree():
		_traveler_cluster_close_btn.focus_neighbor_bottom = _traveler_cluster_close_btn.get_path_to(select_btns[0])
		for i in n:
			var sb: Button = select_btns[i]
			var fb: Button = follow_btns[i] as Button
			if i > 0:
				sb.focus_neighbor_top = sb.get_path_to(select_btns[i - 1])
			else:
				sb.focus_neighbor_top = sb.get_path_to(_traveler_cluster_close_btn)
			if i + 1 < n:
				sb.focus_neighbor_bottom = sb.get_path_to(select_btns[i + 1])
			else:
				sb.focus_neighbor_bottom = sb.get_path_to(_traveler_cluster_close_btn)
			if fb != null:
				sb.focus_neighbor_right = sb.get_path_to(fb)
				fb.focus_neighbor_left = fb.get_path_to(sb)
				var top_target: Control = _traveler_cluster_close_btn
				for prev_i in range(i - 1, -1, -1):
					if follow_btns[prev_i] != null:
						top_target = follow_btns[prev_i] as Control
						break
					top_target = select_btns[prev_i]
					break
				fb.focus_neighbor_top = fb.get_path_to(top_target)
				var bot_target: Control = _traveler_cluster_close_btn
				for next_i in range(i + 1, n):
					if follow_btns[next_i] != null:
						bot_target = follow_btns[next_i] as Control
						break
					bot_target = select_btns[next_i]
					break
				fb.focus_neighbor_bottom = fb.get_path_to(bot_target)


func _first_cluster_picker_row_button() -> Button:
	if _traveler_cluster_list == null:
		return null
	for row_c in _traveler_cluster_list.get_children():
		for child in row_c.get_children():
			if child is Button:
				return child as Button
	return null
