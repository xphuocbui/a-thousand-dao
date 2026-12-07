class_name FightVfxLayer
extends Node
## Multi-beat combat VFX orchestration layer for [FightScreen] (design/ux/fight-screen.md §2f).
##
## Drives the 4-Tier Xianxia Spectacle Ladder (Tier 0 Foundation through Tier 3 Apex Domain
## Takeover + Heavenly Tribulation), all 28 motion archetypes across VfxStage, persistent
## scrub-safe Ward Mandala rings, Calligraphy Art Name Ribbons, gilded Tier-3 Cut-In Banners,
## portrait lunge/recoil/hero-glow juice, brief hit-stop, and Duel-Scroll-only micro-shake.
##
## Strictly respects Palette v2 & colourblind tints, 1x/2x/4x speed compression with a hard
## >= 120 ms beat duration floor, <= 3 flashes/s screen-wide photosensitivity cap, reduced_motion
## calm fallbacks, LogDrawer suppression, and deterministic scrub-safe teardown.

const SHADER_UV_SWEEP: Shader = preload("res://src/ui/fight/shaders/vfx_uv_sweep.gdshader")
const SHADER_WARD_MANDALA: Shader = preload("res://src/ui/fight/shaders/vfx_ward_mandala.gdshader")
const SHADER_WARD_SHATTER: Shader = preload("res://src/ui/fight/shaders/vfx_ward_shatter.gdshader")
const SHADER_INK_DISSOLVE: Shader = preload("res://src/ui/fight/shaders/vfx_ink_dissolve.gdshader")
const SHADER_DOMAIN_WASH: Shader = preload("res://src/ui/fight/shaders/vfx_domain_wash.gdshader")
const SHADER_PORTRAIT_JUICE: Shader = preload("res://src/ui/fight/shaders/vfx_portrait_juice.gdshader")

## Hard minimum duration (milliseconds) for any combat VFX beat at every playback speed.
const MIN_BEAT_MS: int = 120
## Shared screen-wide photosensitivity flash cap (maximum flashes per 1000 ms sliding window).
const MAX_FLASHES_PER_SEC: int = 3
## Sliding window width (milliseconds) for the screen-wide flash budget.
const FLASH_WINDOW_MS: int = 1000
## Ward shield ratio threshold at or below which fracture notches and amber stress rim appear.
const WARD_LOW_RATIO: float = 0.30
## Default Ward Mandala rotation speed (degrees per second) when a recipe omits it.
const DEFAULT_WARD_ROT_DEG_PER_SEC: float = 12.0

## All 28 canonical combat VFX motion archetypes (production/plans/fight-screen-vfx-sfx-rework.md).
const ARCHETYPES: PackedStringArray = [
	"single_slash",
	"cross_x_cleave",
	"crescent_wave",
	"triple_flurry",
	"spear_pierce",
	"sword_rain_barrage",
	"giant_descending_blade",
	"palm_imprint_slam",
	"chain_bind_pull",
	"lightning_pillar",
	"chain_lightning_fork",
	"phoenix_sweep",
	"tidal_surge",
	"ice_lance_shatter",
	"vine_snare_bloom",
	"meteor_stone_drop",
	"gale_vortex",
	"eclipse_shadow_tear",
	"starlight_constellation_drop",
	"bagua_array_lock",
	"calligraphy_talisman_stamp",
	"guqin_acoustic_ripples",
	"bell_shockwave_toll",
	"soul_lantern_drain",
	"blood_lotus_burst",
	"spirit_beast_swoop",
	"insect_swarm_cloud",
	"mirror_reflect_prism",
]

const _COLOR_INK_BG := Color("#140D08")
const _COLOR_BRASS := Color("#C9A25A")
const _COLOR_IVORY := Color("#F4E5C0")
const _COLOR_BONE := Color("#E8D9B5")
const _COLOR_WARD_DEFAULT := Color("#7AB8D8")
const _COLOR_WARD_CB := Color("#56B4E9")
const _COLOR_KIM_CUONG := Color("#BFB39A")

const _PALETTE_NORMAL := {
	"kim": Color("#F4F1E8"),
	"metal": Color("#F4F1E8"),
	"moc": Color("#22B07A"),
	"wood": Color("#22B07A"),
	"thuy": Color("#2A50E0"),
	"water": Color("#2A50E0"),
	"hoa": Color("#FF7A1A"),
	"fire": Color("#FF7A1A"),
	"tho": Color("#B47A40"),
	"earth": Color("#B47A40"),
	"bang": Color("#C8F8FF"),
	"ice": Color("#C8F8FF"),
	"cold": Color("#C8F8FF"),
	"loi": Color("#B060FF"),
	"lightning": Color("#B060FF"),
	"thunder": Color("#B060FF"),
	"phong": Color("#B5F5E0"),
	"wind": Color("#B5F5E0"),
	"quang": Color("#FFFBE0"),
	"light": Color("#FFFBE0"),
	"am": Color("#8A3AB8"),
	"dark": Color("#8A3AB8"),
	"darkness": Color("#8A3AB8"),
	"hon_don": Color("#C02CA8"),
	"chaos": Color("#C02CA8"),
	"phys": Color("#BFB39A"),
	"physical": Color("#BFB39A"),
	"force": Color("#E58FB5"),
	"soul": Color("#CFC4FF"),
	"blood": Color("#D9423E"),
	"heal": Color("#5BD66B"),
	"ward": Color("#7AB8D8"),
}

const _PALETTE_CB := {
	"kim": Color("#FFFFFF"),
	"metal": Color("#FFFFFF"),
	"moc": Color("#00B4D8"),
	"wood": Color("#00B4D8"),
	"thuy": Color("#3B6EF5"),
	"water": Color("#3B6EF5"),
	"hoa": Color("#FF8C00"),
	"fire": Color("#FF8C00"),
	"tho": Color("#D4A359"),
	"earth": Color("#D4A359"),
	"bang": Color("#D6F8FF"),
	"ice": Color("#D6F8FF"),
	"cold": Color("#D6F8FF"),
	"loi": Color("#F0E442"),
	"lightning": Color("#F0E442"),
	"thunder": Color("#F0E442"),
	"phong": Color("#9AD0EC"),
	"wind": Color("#9AD0EC"),
	"quang": Color("#FFFBE0"),
	"light": Color("#FFFBE0"),
	"am": Color("#9B59D0"),
	"dark": Color("#9B59D0"),
	"darkness": Color("#9B59D0"),
	"hon_don": Color("#E056B8"),
	"chaos": Color("#E056B8"),
	"phys": Color("#F2E6D0"),
	"physical": Color("#F2E6D0"),
	"force": Color("#9AD0EC"),
	"soul": Color("#DDD0FF"),
	"blood": Color("#D55E00"),
	"heal": Color("#2B7BBA"),
	"ward": Color("#56B4E9"),
}

var _anchors: Dictionary = {}
var _recipes: Dictionary = {}
var _mask_cache: Dictionary = {}
var _procedural_cache: Dictionary = {}
var _archetype_set: Dictionary = {}

var _speed: float = 1.0
var _reduced_motion: bool = false
var _colourblind: bool = false
var _suppressed: bool = false

var _active_beats: Array[Dictionary] = []
var _active_domains: Array[Dictionary] = []
var _active_ribbons: Array[Dictionary] = []
var _active_cutins: Array[Dictionary] = []
var _active_sparks: Array[Dictionary] = []
var _portrait_motions: Dictionary = {}
var _portrait_base_pos: Dictionary = {}
var _portrait_juice: Dictionary = {}
var _ward_nodes: Dictionary = {}
var _ward_states: Dictionary = {}

var _hit_stop_remaining: float = 0.0
var _shake_remaining: float = 0.0
var _shake_duration: float = 0.0
var _shake_amplitude: float = 0.0
var _shake_phase: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _stage_base_pos: Vector2 = Vector2.ZERO
var _stage_base_captured: bool = false

var _flash_clock_ms: int = 0
var _flash_timestamps_ms: Array[int] = []
var _last_flash_downgraded: bool = false


func _init() -> void:
	for arch in ARCHETYPES:
		_archetype_set[arch] = true
	for side in ["A", "B"]:
		_ward_states[side] = {
			"ward_id": "",
			"ratio": 0.0,
			"active": false,
			"angle_rad": 0.0,
			"rot_deg_per_sec": DEFAULT_WARD_ROT_DEG_PER_SEC,
			"absorb_pulse": 0.0,
			"shatter_active": false,
			"shatter_elapsed": 0.0,
			"shatter_duration": 0.42,
			"color": _COLOR_WARD_DEFAULT,
			"mask": "",
		}


func _process(delta: float) -> void:
	step_visuals(delta)


func _exit_tree() -> void:
	clear_transient()
	_free_persistent_helpers()


## Binds this VFX layer to the named anchor dictionary returned by [method FightScreen.vfx_anchors]
## and caches the parsed [param recipes] table (matching the vfx_recipes.json schema).
func configure(anchors: Dictionary, recipes: Dictionary) -> void:
	clear_transient()
	_free_persistent_helpers()
	_anchors = anchors.duplicate()
	_recipes = recipes.duplicate(true) if recipes != null else {}
	_stage_base_captured = false
	_portrait_base_pos.clear()
	_setup_persistent_ward_rings()
	_setup_portrait_juice_overlays()
	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		sync_ward_state(side, str(st.get("ward_id", "")), float(st.get("ratio", 0.0)), bool(st.get("active", false)))


## Sets playback speed multiplier (1.0, 2.0, or 4.0) used to compress beat timing while
## keeping every beat strictly >= [constant MIN_BEAT_MS].
func set_speed(speed_mult: float) -> void:
	_speed = maxf(0.25, speed_mult)


## Enables or disables reduced-motion mode (zero hit-stop, zero scroll shake, static Ward
## Mandalas, calm rim highlights instead of flashes, static fades for ribbons & cut-ins).
func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	var eff: bool = _effective_reduced_motion()
	if eff:
		_hit_stop_remaining = 0.0
		_reset_shake()
		_reset_portrait_positions()
	for dom in _active_domains:
		var mat: ShaderMaterial = dom.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			mat.set_shader_parameter("reduced_motion", 1.0 if eff else 0.0)
	for side in ["A", "B"]:
		if _portrait_juice.has(side):
			var pmat: ShaderMaterial = _portrait_juice[side].get("mat") as ShaderMaterial
			if is_instance_valid(pmat):
				pmat.set_shader_parameter("reduced_motion", 1.0 if eff else 0.0)
		_refresh_ward_visual(side)


## Enables or disables Okabe-Ito colourblind-safe Palette v2 remapping and dashed-double-ring
## geometric redundancy on persistent Ward Mandalas.
func set_colourblind(enabled: bool) -> void:
	_colourblind = enabled
	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		_apply_ward_recipe_color(side, str(st.get("ward_id", "")))
		_refresh_ward_visual(side)


## Suppresses transient VFX playback (e.g. while LogDrawer is open). Enabling suppression
## clears active transient overlays while preserving deterministic Ward Mandala state.
func set_suppressed(suppressed: bool) -> void:
	if _suppressed == suppressed:
		return
	_suppressed = suppressed
	if _suppressed:
		clear_transient()


## Schedules and plays the multi-beat combat choreography for [param art_id] cast by
## [param caster_side] ("A" or "B") against [param target_side] ("A" or "B").
## Optional [param meta] keys: art_name (String), caster_name (String), element (String),
## slot_global_center (Vector2), is_crit (bool), tier_override (int).
## Returns a deterministic summary dictionary:
## {"tier": int, "archetype": String, "beats_scheduled": int, "clamped_min_ms": int, "domain_takeover": bool}.
func play_art(art_id: String, caster_side: String, target_side: String, meta: Dictionary = {}) -> Dictionary:
	var c_side: String = _norm_side(caster_side)
	var t_side: String = _norm_side(target_side, "B" if c_side == "A" else "A")
	var recipe: Dictionary = _lookup_art_recipe(art_id, meta)
	return _execute_recipe(art_id, recipe, c_side, t_side, meta)


## Triggers the Tier-3 Heavenly Tribulation (Thiên Kiếp) lightning choreography against
## [param target_side] ("A" or "B"), reading special.tribulation_strike or a built-in fallback.
func play_tribulation_strike(target_side: String, meta: Dictionary = {}) -> Dictionary:
	var t_side: String = _norm_side(target_side)
	var c_side: String = "B" if t_side == "A" else "A"
	var special: Dictionary = _recipes.get("special", {})
	var recipe: Dictionary = {}
	if special is Dictionary and special.has("tribulation_strike") and special["tribulation_strike"] is Dictionary:
		recipe = (special["tribulation_strike"] as Dictionary).duplicate(true)
	else:
		recipe = {
			"tier": 3,
			"group": "tribulation",
			"element": "thunder",
			"archetype": "lightning_pillar",
			"duration_ms": 960,
			"accent_hue_shift": 0.0,
			"scale": 1.25,
			"ribbon": false,
			"domain_mask": "domain_tribulation_storm",
			"hit_stop_ms": 45,
			"shake_px": 4.5,
			"beats": [
				{
					"delay_ms": 0,
					"duration_ms": 920,
					"kind": "domain_wash",
					"shader": "domain_wash",
					"mask": "domain_tribulation_storm",
					"scale": 1.0,
					"rotation_deg": 0.0,
					"intensity": 1.4,
				},
				{
					"delay_ms": 40,
					"duration_ms": 300,
					"kind": "cast_sigil",
					"shader": "ink_dissolve",
					"mask": "sigil_thunder_seal",
					"scale": 1.2,
					"rotation_deg": 0.0,
					"intensity": 1.35,
				},
				{
					"delay_ms": 180,
					"duration_ms": 380,
					"kind": "strike",
					"shader": "uv_sweep",
					"mask": "strike_lightning_pillar",
					"scale": 1.3,
					"rotation_deg": 0.0,
					"intensity": 1.65,
				},
				{
					"delay_ms": 420,
					"duration_ms": 460,
					"kind": "afterglow",
					"shader": "ink_dissolve",
					"mask": "impact_thunder_burst",
					"scale": 1.15,
					"rotation_deg": 0.0,
					"intensity": 1.25,
				},
			],
		}
	var trib_meta: Dictionary = meta.duplicate()
	if not trib_meta.has("art_name"):
		trib_meta["art_name"] = "Heavenly Tribulation"
	if not trib_meta.has("element"):
		trib_meta["element"] = "thunder"
	return _execute_recipe("tribulation_strike", recipe, c_side, t_side, trib_meta)


## Deterministically synchronizes the persistent Ward Mandala ring on [param side] ("A" or "B").
## Scrub-safe: hiding when [param active] is false or [param ratio] <= 0.0, showing amber
## fracture notches when [param ratio] <= 0.30, applying dashed double-ring geometry under
## colourblind mode, and freezing rotation under reduced_motion.
func sync_ward_state(side: String, ward_id: String, ratio: float, active: bool) -> void:
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	var clamped_ratio: float = clampf(ratio, 0.0, 1.0)
	var is_on: bool = active and clamped_ratio > 0.0
	st["ward_id"] = ward_id
	st["ratio"] = clamped_ratio
	st["active"] = is_on

	var wards: Dictionary = _recipes.get("wards", {})
	var wrec: Dictionary = wards.get(ward_id, {}) if wards is Dictionary and wards.get(ward_id) is Dictionary else {}
	st["rot_deg_per_sec"] = float(wrec.get("rotation_deg_per_sec", DEFAULT_WARD_ROT_DEG_PER_SEC))
	st["mask"] = str(wrec.get("mask", ""))
	_apply_ward_recipe_color(s, ward_id)
	if is_on:
		st["shatter_active"] = false
		st["shatter_elapsed"] = 0.0
	_refresh_ward_visual(s)


## Triggers a forward-playback-only reactive Ward Mandala activation seal beside [param side]'s
## portrait inner edge when a ward raises, paired with a luminous pulse on the rectangular barrier frame.
func trigger_ward_raise(side: String, ward_id: String = "") -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	var eff_id: String = ward_id if ward_id != "" else str(st.get("ward_id", ""))
	if eff_id != "":
		_apply_ward_recipe_color(s, eff_id)
	var reduced: bool = _effective_reduced_motion()
	if bool(st.get("active", false)):
		st["absorb_pulse"] = maxf(float(st.get("absorb_pulse", 0.0)), 0.28 if reduced else 0.72)
		_refresh_ward_visual(s)
	var tint: Color = st.get("color", _COLOR_WARD_DEFAULT) as Color
	var mask_name: String = _ward_mask_for(s, eff_id)
	_spawn_reactive_ward_seal(s, mask_name, tint, _scale_beat_ms(380), 0.48 if reduced else 0.72)


## Triggers a forward-playback-only luminous absorb ripple on [param side]'s rectangular barrier
## frame plus a momentary reactive Ward Mandala deflection seal at the portrait's inner edge.
func trigger_ward_absorb(side: String) -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	if not bool(st.get("active", false)):
		return
	var reduced: bool = _effective_reduced_motion()
	st["absorb_pulse"] = 0.35 if reduced else 1.0
	_refresh_ward_visual(s)
	var tint: Color = st.get("color", _COLOR_WARD_DEFAULT) as Color
	var mask_name: String = _ward_mask_for(s, str(st.get("ward_id", "")))
	_spawn_reactive_ward_seal(s, mask_name, tint, _scale_beat_ms(380), 0.48 if reduced else 0.72)
	if not reduced:
		var impact_pt: Vector2 = _ward_barrier_local_center(s)
		_spawn_simple_vfx_beat(
			"impact",
			"ink_dissolve",
			"ward_absorb_spark",
			tint,
			impact_pt,
			impact_pt,
			0.0,
			_scale_beat_ms(220),
			0.62,
			1.02,
			0.0,
			0.0,
			"expand",
			Vector2(1.0 if s == "B" else -1.0, 0.0),
			1.45,
			Vector2.ONE,
			0.88
		)


## Triggers a forward-playback-only outward shatter on [param side]'s rectangular barrier frame
## and erupts a dramatic radial Ward Mandala Shatter burst at the portrait's inner edge.
func trigger_ward_shatter(side: String, ward_id: String = "") -> void:
	if _suppressed:
		return
	var s: String = _norm_side(side)
	var st: Dictionary = _ward_states[s]
	var eff_id: String = ward_id if ward_id != "" else str(st.get("ward_id", ""))
	if eff_id != "":
		st["ward_id"] = eff_id
		st["mask"] = _ward_mask_for(s, eff_id)
		_apply_ward_recipe_color(s, eff_id)
	st["active"] = false
	st["ratio"] = 0.0
	st["shatter_active"] = true
	st["shatter_elapsed"] = 0.0
	var dur_ms: int = _scale_beat_ms(440)
	st["shatter_duration"] = float(dur_ms) / 1000.0
	_refresh_ward_visual(s)

	var reduced: bool = _effective_reduced_motion()
	var tint: Color = st.get("color", _COLOR_WARD_DEFAULT) as Color
	var mask_name: String = _ward_mask_for(s, eff_id)
	var deflect_pt: Vector2 = _ward_deflect_local_center(s)
	_spawn_simple_vfx_beat(
		"ward_shatter",
		"ward_shatter",
		mask_name,
		tint,
		deflect_pt,
		deflect_pt,
		0.0,
		dur_ms,
		0.92,
		1.06 if reduced else 1.48,
		0.0,
		0.0 if reduced else (18.0 if s == "A" else -18.0),
		"burst_out",
		Vector2(1.0 if s == "B" else -1.0, 0.0),
		1.35 if reduced else 1.62,
		Vector2.ONE,
		0.68 if reduced else 0.94
	)
	if not reduced:
		var spark_pt: Vector2 = _ward_barrier_local_center(s)
		_spawn_simple_vfx_beat(
			"impact",
			"ink_dissolve",
			"ward_shatter_shards",
			tint,
			spark_pt,
			spark_pt,
			0.0,
			_scale_beat_ms(340),
			0.75,
			1.35,
			0.0,
			24.0,
			"burst_out",
			Vector2(1.0, 0.0),
			1.45,
			Vector2.ONE,
			0.82
		)


## Immediately cancels and frees all active transient VFX nodes, Calligraphy Ribbons, Tier-3
## Domain washes, Cut-In Banners, qi sparks, portrait lunge/recoil offsets, hit-stop timers,
## and Duel Scroll shake offsets. Persistent Ward Mandala state remains intact for scrub safety.
func clear_transient() -> void:
	_free_entry_nodes(_active_beats)
	_active_beats.clear()
	_free_entry_nodes(_active_domains)
	_active_domains.clear()
	_free_entry_nodes(_active_ribbons)
	_active_ribbons.clear()
	_free_entry_nodes(_active_cutins)
	_active_cutins.clear()
	_free_entry_nodes(_active_sparks)
	_active_sparks.clear()

	_portrait_motions.clear()
	_reset_portrait_positions()
	_reset_portrait_juice()

	_hit_stop_remaining = 0.0
	_reset_shake()

	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		st["absorb_pulse"] = 0.0
		st["shatter_active"] = false
		st["shatter_elapsed"] = 0.0
		_refresh_ward_visual(side)


## Advances all active VFX timelines, Domain washes, ribbons, cut-ins, portrait juice, hit-stop,
## micro-shake decay, and persistent Ward Mandala rotation by [param delta] seconds.
## Directly callable in headless unit tests for deterministic stepping.
func step_visuals(delta: float) -> void:
	if delta <= 0.0:
		return
	var dt_ms: int = maxi(1, int(round(delta * 1000.0)))
	_flash_clock_ms += dt_ms
	_prune_flash_window(_flash_clock_ms)

	# Decay hit-stop first; only the hit-stop slice slows strike motion so large test steps stay accurate.
	var motion_dt: float = delta
	if _hit_stop_remaining > 0.0:
		var hs_used: float = minf(_hit_stop_remaining, delta)
		_hit_stop_remaining = maxf(0.0, _hit_stop_remaining - hs_used)
		motion_dt = hs_used * 0.08 + (delta - hs_used)

	_step_shake(delta)
	_step_wards(delta)
	_step_portrait_motions(motion_dt)
	_step_portrait_juice(delta)
	_step_domains(delta)
	_step_ribbons(delta)
	_step_cutins(delta)
	_step_sparks(motion_dt)
	_step_beats(motion_dt)


## Returns the total number of currently active transient visual beats (strikes, sigils,
## domain washes, calligraphy ribbons, cut-in banners, and qi sparks).
func active_beat_count() -> int:
	return (
		_active_beats.size()
		+ _active_domains.size()
		+ _active_ribbons.size()
		+ _active_cutins.size()
		+ _active_sparks.size()
	)


## Returns true while a Tier-3 Domain Takeover backdrop wash is active on DomainBackdropLayer.
func is_domain_active() -> bool:
	return not _active_domains.is_empty()


## Returns the remaining Tier-3 hit-stop time in seconds (always 0.0 under reduced_motion or 4x).
func current_hit_stop_remaining() -> float:
	return _hit_stop_remaining


## Returns the current Duel-Scroll-only micro-shake offset in pixels (always Vector2.ZERO under
## reduced_motion, 4x, or after clear_transient()).
func current_shake_offset() -> Vector2:
	return _shake_offset


## Returns true when the most recent flash request was downgraded to a steady rim highlight
## due to reduced_motion or exceeding the <= 3 flashes/s photosensitivity budget.
func last_flash_downgraded() -> bool:
	return _last_flash_downgraded


## Resolves the Art Bible §7.5 Palette v2 color for [param element] (accepts both Vietnamese/Hán-Việt
## keys like "hoa"/"loi"/"bang" and English keys like "fire"/"thunder"/"ice"/"phys"), respecting
## the active colourblind remap when enabled.
func palette_color_for(element: String) -> Color:
	var key: String = element.strip_edges().to_lower()
	var table: Dictionary = _PALETTE_CB if _colourblind else _PALETTE_NORMAL
	if table.has(key):
		return table[key] as Color
	return Color("#F2E6D0") if _colourblind else Color("#E8D9B5")


## Returns a read-only snapshot of the current persistent Ward Mandala state for [param side].
func ward_state(side: String) -> Dictionary:
	var s: String = _norm_side(side)
	return (_ward_states.get(s, {}) as Dictionary).duplicate()


# ---------------------------------------------------------------------------
# Internal: Recipe Resolution & Tier Execution
# ---------------------------------------------------------------------------

func _execute_recipe(
	art_id: String,
	recipe: Dictionary,
	caster_side: String,
	target_side: String,
	meta: Dictionary
) -> Dictionary:
	var tier: int = clampi(int(meta.get("tier_override", recipe.get("tier", 0))), 0, 3)
	var archetype: String = _resolve_archetype(str(recipe.get("archetype", "single_slash")))
	if _suppressed:
		return {
			"tier": tier,
			"archetype": archetype,
			"beats_scheduled": 0,
			"clamped_min_ms": 0,
			"domain_takeover": false,
			"suppressed": true,
		}

	var element: String = str(recipe.get("element", meta.get("element", "phys")))
	var hue_shift: float = float(recipe.get("accent_hue_shift", 0.0))
	var tint: Color = _apply_hue_shift(palette_color_for(element), hue_shift)
	var recipe_scale: float = clampf(float(recipe.get("scale", 1.0)), 0.45, 2.5)
	var reduced: bool = _effective_reduced_motion()
	var dir_sign: float = 1.0 if caster_side == "A" else -1.0

	var origin_pt: Vector2 = _origin_point_for_archetype(archetype, caster_side)
	var target_ws: Dictionary = _ward_states.get(target_side, {}) as Dictionary
	var ward_intercept: bool = (
		(bool(meta.get("absorbed_by_ward", false)) or bool(meta.get("target_ward_barrier", false)))
		and (bool(target_ws.get("active", false)) or bool(target_ws.get("shatter_active", false)))
	)
	var target_pt: Vector2 = (
		_ward_barrier_local_center(target_side) if ward_intercept else _portrait_local_center(target_side)
	)
	var stage_sz: Vector2 = _stage_size()

	var raw_beats: Array = _extract_or_synthesize_beats(recipe, tier, archetype, element)
	var beats_scheduled: int = 0
	var min_scheduled_ms: int = 999999
	var domain_takeover: bool = false
	var saw_domain_beat: bool = false
	var saw_cutin_beat: bool = false
	var saw_qi_spark: bool = false

	# Tier 2+: optional qi_spark rising from FormationBoard slot to caster portrait.
	if tier >= 2 and meta.has("slot_global_center") and meta["slot_global_center"] is Vector2:
		var spark_ms: int = _scale_beat_ms(220)
		_spawn_qi_spark(meta["slot_global_center"] as Vector2, caster_side, tint, spark_ms)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, spark_ms)
		saw_qi_spark = true

	# Tier 2: Calligraphy Art Name Ribbon across upper Clash Stage.
	var want_ribbon: bool = bool(recipe.get("ribbon", tier == 2))
	if tier >= 2 and want_ribbon and tier < 3:
		var rib_ms: int = _scale_beat_ms(maxi(480, int(recipe.get("duration_ms", 620))))
		var label_text: String = str(meta.get("art_name", art_id))
		_spawn_calligraphy_ribbon(label_text, tint, caster_side, rib_ms)
		beats_scheduled += 1
		min_scheduled_ms = mini(min_scheduled_ms, rib_ms)

	# Process authored / synthesized beats.
	for raw_item in raw_beats:
		if not (raw_item is Dictionary):
			continue
		var beat: Dictionary = raw_item as Dictionary
		var kind: String = str(beat.get("kind", "strike")).to_lower()
		var shader_name: String = str(beat.get("shader", "uv_sweep")).to_lower()
		var mask_name: String = str(beat.get("mask", ""))
		var delay_ms: int = _scale_delay_ms(int(beat.get("delay_ms", 0)))
		var dur_ms: int = _scale_beat_ms(int(beat.get("duration_ms", 260)))
		var b_scale: float = clampf(float(beat.get("scale", 1.0)) * recipe_scale, 0.35, 2.8)
		var rot_deg: float = float(beat.get("rotation_deg", 0.0))
		var intensity: float = clampf(float(beat.get("intensity", 1.3)), 0.3, 2.8)

		if kind == "domain_wash":
			var dmask: String = mask_name if mask_name != "" else str(recipe.get("domain_mask", "domain_default"))
			_spawn_domain_wash(dmask, tint, delay_ms, dur_ms)
			domain_takeover = true
			saw_domain_beat = true
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
		elif kind == "cutin":
			var cutin_name: String = str(meta.get("art_name", art_id))
			var caster_name: String = str(meta.get("caster_name", ""))
			_spawn_cutin_banner(cutin_name, caster_name, tint, caster_side, delay_ms, dur_ms)
			saw_cutin_beat = true
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
		elif kind == "qi_spark":
			if not saw_qi_spark:
				var slot_pt: Vector2 = (
					meta["slot_global_center"] as Vector2
					if meta.has("slot_global_center") and meta["slot_global_center"] is Vector2
					else _portrait_global_center(caster_side) + Vector2(0.0, 120.0)
				)
				_spawn_qi_spark(slot_pt, caster_side, tint, dur_ms, delay_ms)
				beats_scheduled += 1
				min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
				saw_qi_spark = true
		elif kind == "cast_sigil":
			var sigil_shader: String = shader_name if shader_name != "" else "ink_dissolve"
			_spawn_simple_vfx_beat(
				"cast_sigil",
				sigil_shader,
				mask_name if mask_name != "" else "sigil_cast",
				tint,
				origin_pt,
				origin_pt,
				float(delay_ms) / 1000.0,
				dur_ms,
				0.55 * b_scale,
				1.05 * b_scale,
				rot_deg,
				0.0 if reduced else 28.0 * dir_sign,
				"expand",
				Vector2(dir_sign, 0.0),
				intensity
			)
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
		elif kind == "afterglow":
			var ag_ms: int = _scale_beat_ms(maxi(int(beat.get("duration_ms", 500)), 360))
			_spawn_simple_vfx_beat(
				"afterglow",
				"ink_dissolve",
				mask_name if mask_name != "" else "afterglow_bloom",
				tint,
				target_pt,
				target_pt,
				float(delay_ms) / 1000.0,
				ag_ms,
				0.85 * b_scale,
				1.25 * b_scale,
				rot_deg,
				0.0,
				"expand",
				Vector2(dir_sign, 0.0),
				intensity * 0.85
			)
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, ag_ms)
		elif kind == "impact":
			_spawn_simple_vfx_beat(
				"impact",
				shader_name if shader_name != "" else "ink_dissolve",
				mask_name if mask_name != "" else "impact_burst",
				tint,
				target_pt,
				target_pt,
				float(delay_ms) / 1000.0,
				dur_ms,
				0.48 * b_scale,
				1.22 * b_scale,
				rot_deg,
				0.0,
				"burst_out",
				Vector2(dir_sign, 0.0),
				intensity
			)
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, dur_ms)
		else:
			# "travel" or "strike" -> expand using the exact 28-archetype choreography table.
			var spawned_info: Dictionary = _spawn_archetype_beats(
				archetype,
				kind,
				shader_name,
				mask_name,
				tint,
				origin_pt,
				target_pt,
				stage_sz,
				dir_sign,
				delay_ms,
				dur_ms,
				b_scale,
				rot_deg,
				intensity
			)
			beats_scheduled += int(spawned_info.get("count", 0))
			min_scheduled_ms = mini(min_scheduled_ms, int(spawned_info.get("min_ms", dur_ms)))

	# Ensure Tier-3 guarantees Domain Takeover + Cut-In Banner even if recipe beats omitted them.
	if tier >= 3:
		var total_ms: int = _scale_beat_ms(maxi(int(recipe.get("duration_ms", 900)), 750))
		if not saw_domain_beat:
			var dmask_fb: String = str(recipe.get("domain_mask", "domain_default"))
			_spawn_domain_wash(dmask_fb, tint, 0, total_ms)
			domain_takeover = true
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, total_ms)
		if not saw_cutin_beat:
			var cut_ms: int = _scale_beat_ms(maxi(int(round(float(recipe.get("duration_ms", 900)) * 0.72)), 520))
			_spawn_cutin_banner(
				str(meta.get("art_name", art_id)),
				str(meta.get("caster_name", "")),
				tint,
				caster_side,
				_scale_delay_ms(40),
				cut_ms
			)
			beats_scheduled += 1
			min_scheduled_ms = mini(min_scheduled_ms, cut_ms)

		# Caster portrait hero-glow rim.
		_trigger_portrait_hero_glow(caster_side, tint.lerp(_COLOR_BRASS, 0.35), float(total_ms) / 1000.0)

		# Brief hit-stop & Duel-Scroll micro-shake (zero under reduced_motion or 4x).
		if not reduced and _speed < 3.5:
			var raw_hs: int = int(recipe.get("hit_stop_ms", 40))
			var hs_ms: int = mini(raw_hs, 20) if _speed >= 1.75 else clampi(raw_hs, 0, 50)
			_hit_stop_remaining = maxf(_hit_stop_remaining, float(hs_ms) / 1000.0)
			var raw_shake: float = clampf(float(recipe.get("shake_px", 4.0)), 0.0, 5.0)
			if raw_shake > 0.0:
				_trigger_shake(raw_shake, 0.26)

	# Tier 1+: portrait lunge, target recoil, and flash-budgeted rim flash.
	if tier >= 1:
		var flash_allowed: bool = _try_consume_flash_slot()
		_trigger_portrait_hit_flash(target_side, tint, flash_allowed)
		if not reduced:
			var lunge_scale: float = 1.0 if _speed < 1.75 else (0.75 if _speed < 3.5 else 0.45)
			_trigger_portrait_lunge(caster_side, dir_sign * 16.0 * lunge_scale, _scale_beat_ms(220))
			_trigger_portrait_recoil(target_side, dir_sign * 10.0 * lunge_scale, _scale_delay_ms(110), _scale_beat_ms(200))
	elif tier == 0 and bool(meta.get("is_crit", false)):
		var crit_flash: bool = _try_consume_flash_slot()
		_trigger_portrait_hit_flash(target_side, tint, crit_flash)

	# Tier 2+: optional Duel Scroll rim flash (budget-checked).
	if tier == 2:
		var t2_flash: bool = _try_consume_flash_slot()
		_trigger_portrait_hero_glow(caster_side, tint, float(_scale_beat_ms(340)) / 1000.0, 0.85 if t2_flash else 0.45)

	if beats_scheduled == 0:
		min_scheduled_ms = 0

	return {
		"tier": tier,
		"archetype": archetype,
		"beats_scheduled": beats_scheduled,
		"clamped_min_ms": min_scheduled_ms,
		"domain_takeover": domain_takeover,
	}


func _lookup_art_recipe(art_id: String, meta: Dictionary) -> Dictionary:
	var arts: Variant = _recipes.get("arts", {})
	if arts is Dictionary and (arts as Dictionary).has(art_id):
		var entry: Variant = (arts as Dictionary)[art_id]
		if entry is Dictionary:
			return entry as Dictionary
	var elem: String = str(meta.get("element", "phys"))
	var arch: String = _resolve_archetype(str(meta.get("archetype", art_id)))
	var mask_path: String = "res://assets/vfx/masks/base/%s.webp" % arch
	return {
		"tier": int(meta.get("tier_override", 0)),
		"group": "fallback",
		"element": elem,
		"archetype": arch,
		"duration_ms": 280,
		"accent_hue_shift": 0.0,
		"scale": 1.0,
		"ribbon": false,
		"domain_mask": "",
		"hit_stop_ms": 0,
		"shake_px": 0.0,
		"beats": [
			{
				"delay_ms": 0,
				"duration_ms": 260,
				"kind": "strike",
				"shader": _default_shader_for_archetype(arch),
				"mask": mask_path,
				"scale": 1.0,
				"rotation_deg": 0.0,
				"intensity": 1.25,
			},
		],
	}


func _extract_or_synthesize_beats(recipe: Dictionary, tier: int, archetype: String, element: String) -> Array:
	var beats_val: Variant = recipe.get("beats", [])
	if beats_val is Array and not (beats_val as Array).is_empty():
		return beats_val as Array
	var total_ms: int = maxi(240, int(recipe.get("duration_ms", 280 + tier * 200)))
	var primary_shader: String = _default_shader_for_archetype(archetype)
	var out: Array = []
	if tier >= 3:
		out.append({
			"delay_ms": 0,
			"duration_ms": total_ms,
			"kind": "domain_wash",
			"shader": "domain_wash",
			"mask": str(recipe.get("domain_mask", "domain_" + element)),
			"scale": 1.0,
			"rotation_deg": 0.0,
			"intensity": 1.35,
		})
	if tier >= 1:
		out.append({
			"delay_ms": 0,
			"duration_ms": mini(260, int(round(float(total_ms) * 0.40))),
			"kind": "cast_sigil",
			"shader": "ink_dissolve",
			"mask": "sigil_" + element,
			"scale": 0.95 + 0.1 * float(tier),
			"rotation_deg": 0.0,
			"intensity": 1.25,
		})
	out.append({
		"delay_ms": 0 if tier == 0 else int(round(float(total_ms) * 0.22)),
		"duration_ms": int(round(float(total_ms) * (1.0 if tier == 0 else 0.56))),
		"kind": "strike",
		"shader": primary_shader,
		"mask": "mask_" + archetype,
		"scale": 1.0 + 0.12 * float(tier),
		"rotation_deg": 0.0,
		"intensity": 1.25 + 0.12 * float(tier),
	})
	if tier >= 2:
		out.append({
			"delay_ms": int(round(float(total_ms) * 0.48)),
			"duration_ms": 500,
			"kind": "afterglow",
			"shader": "ink_dissolve",
			"mask": "afterglow_" + element,
			"scale": 1.05,
			"rotation_deg": 0.0,
			"intensity": 1.1,
		})
	return out


func _default_shader_for_archetype(archetype: String) -> String:
	match archetype:
		"vine_snare_bloom", "bagua_array_lock", "calligraphy_talisman_stamp", \
				"guqin_acoustic_ripples", "bell_shockwave_toll", "blood_lotus_burst":
			return "ink_dissolve"
		_:
			return "uv_sweep"


func _resolve_archetype(raw: String) -> String:
	var key: String = raw.strip_edges().to_lower()
	return key if _archetype_set.has(key) else "single_slash"


# ---------------------------------------------------------------------------
# Internal: All 28 Motion Archetypes Spatial Choreography
# ---------------------------------------------------------------------------

func _spawn_archetype_beats(
	archetype: String,
	kind: String,
	shader_name: String,
	mask_name: String,
	tint: Color,
	origin_pt: Vector2,
	target_pt: Vector2,
	stage_sz: Vector2,
	dir_sign: float,
	base_delay_ms: int,
	base_dur_ms: int,
	b_scale: float,
	rot_deg: float,
	intensity: float
) -> Dictionary:
	var reduced: bool = _effective_reduced_motion()
	var mid_pt: Vector2 = origin_pt.lerp(target_pt, 0.5)
	var sky_target: Vector2 = Vector2(target_pt.x, maxf(16.0, stage_sz.y * 0.06))
	var sky_mid: Vector2 = Vector2(mid_pt.x, maxf(16.0, stage_sz.y * 0.05))
	var ground_target: Vector2 = Vector2(target_pt.x, minf(stage_sz.y - 16.0, target_pt.y + stage_sz.y * 0.34))
	var sweep_fwd := Vector2(dir_sign, 0.0)
	var sweep_down := Vector2(0.0, 1.0)

	# Build list of spatial instances for this archetype (each entry yields one beat node).
	var specs: Array[Dictionary] = []

	match archetype:
		"single_slash":
			specs.append({
				"from": target_pt - Vector2(dir_sign * 42.0, 28.0),
				"to": target_pt + Vector2(dir_sign * 24.0, 20.0),
				"delay_off": 0,
				"s0": 0.78, "s1": 1.18,
				"ang": -32.0 * dir_sign, "spin": 0.0,
				"curve": "linear",
				"sweep": Vector2(dir_sign * 0.82, 0.57),
			})
		"cross_x_cleave":
			specs.append({
				"from": target_pt - Vector2(dir_sign * 34.0, 32.0),
				"to": target_pt + Vector2(dir_sign * 34.0, 32.0),
				"delay_off": 0,
				"s0": 0.85, "s1": 1.24,
				"ang": 38.0 * dir_sign, "spin": 0.0,
				"curve": "linear",
				"sweep": Vector2(dir_sign * 0.75, 0.66),
			})
			specs.append({
				"from": target_pt - Vector2(dir_sign * 34.0, -32.0),
				"to": target_pt + Vector2(dir_sign * 34.0, -32.0),
				"delay_off": 60,
				"s0": 0.85, "s1": 1.28,
				"ang": -38.0 * dir_sign, "spin": 0.0,
				"curve": "linear",
				"sweep": Vector2(dir_sign * 0.75, -0.66),
			})
		"crescent_wave":
			specs.append({
				"from": origin_pt + Vector2(dir_sign * 70.0, 0.0),
				"to": target_pt - Vector2(dir_sign * 40.0, 0.0),
				"delay_off": 0,
				"s0": 0.95, "s1": 1.62,
				"ang": 0.0 if dir_sign > 0.0 else 180.0, "spin": 0.0,
				"curve": "arc_high",
				"sweep": sweep_fwd,
			})
		"triple_flurry":
			var flurry_angles: Array[float] = [-26.0, 14.0, -38.0]
			var flurry_dy: Array[float] = [-26.0, 18.0, -8.0]
			for i in 3:
				specs.append({
					"from": target_pt + Vector2(-dir_sign * 48.0, flurry_dy[i]),
					"to": target_pt + Vector2(dir_sign * 16.0, flurry_dy[i] * 0.5),
					"delay_off": i * 55,
					"s0": 0.68, "s1": 1.08 + 0.06 * float(i),
					"ang": flurry_angles[i] * dir_sign, "spin": 0.0,
					"curve": "linear",
					"sweep": sweep_fwd,
				})
		"spear_pierce":
			specs.append({
				"from": origin_pt + Vector2(dir_sign * 20.0, 0.0),
				"to": target_pt + Vector2(dir_sign * 28.0, 0.0),
				"delay_off": 0,
				"s0": 0.90, "s1": 1.25,
				"aspect": Vector2(1.65, 0.48),
				"ang": 0.0 if dir_sign > 0.0 else 180.0, "spin": 0.0,
				"curve": "linear",
				"sweep": sweep_fwd,
			})
		"sword_rain_barrage":
			for i in 5:
				var lane_t: float = 0.34 + float(i) * 0.13
				var start_p := Vector2(lerpf(origin_pt.x, target_pt.x, lane_t) - dir_sign * 95.0, sky_target.y + 18.0)
				var end_p := Vector2(lerpf(origin_pt.x, target_pt.x, minf(0.96, lane_t + 0.14)), target_pt.y + 28.0)
				specs.append({
					"from": start_p,
					"to": end_p,
					"delay_off": i * 42,
					"s0": 0.82, "s1": 1.18,
					"aspect": Vector2(1.15, 0.90),
					"ang": 18.0 * dir_sign, "spin": 0.0,
					"curve": "drop_slam",
					"sweep": Vector2(dir_sign * 0.55, 0.84),
				})
		"giant_descending_blade":
			specs.append({
				"from": Vector2(target_pt.x, sky_target.y - 36.0),
				"to": target_pt + Vector2(0.0, 14.0),
				"delay_off": 0,
				"s0": 1.45, "s1": 2.05,
				"aspect": Vector2(0.85, 1.45),
				"ang": 90.0, "spin": 0.0,
				"curve": "drop_slam",
				"sweep": sweep_down,
			})
		"palm_imprint_slam":
			specs.append({
				"from": origin_pt.lerp(target_pt, 0.35),
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.52, "s1": 1.55,
				"ang": 0.0, "spin": 0.0,
				"curve": "stamp",
				"sweep": sweep_fwd,
			})
		"chain_bind_pull":
			specs.append({
				"from": origin_pt,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.85, "s1": 1.18,
				"aspect": Vector2(1.55, 0.60),
				"ang": 0.0 if dir_sign > 0.0 else 180.0, "spin": 0.0,
				"curve": "snap_pull",
				"sweep": sweep_fwd,
			})
		"lightning_pillar":
			specs.append({
				"from": Vector2(target_pt.x, stage_sz.y * 0.46),
				"to": Vector2(target_pt.x, stage_sz.y * 0.50),
				"delay_off": 0,
				"s0": 1.02, "s1": 1.32,
				"aspect": Vector2(0.95, 2.20),
				"ang": 0.0, "spin": 0.0,
				"curve": "drop_slam",
				"sweep": sweep_down,
			})
		"chain_lightning_fork":
			for i in 3:
				var t0: float = float(i) / 3.0
				var t1: float = float(i + 1) / 3.0
				var zig_y: float = -36.0 if (i % 2 == 0) else 36.0
				specs.append({
					"from": origin_pt.lerp(target_pt, t0) + Vector2(0.0, zig_y * 0.5),
					"to": origin_pt.lerp(target_pt, t1) + Vector2(0.0, -zig_y * 0.4),
					"delay_off": i * 40,
					"s0": 0.80, "s1": 1.15,
					"aspect": Vector2(1.35, 0.62),
					"ang": (-18.0 if i % 2 == 0 else 18.0) * dir_sign, "spin": 0.0,
					"curve": "zigzag",
					"sweep": sweep_fwd,
				})
		"phoenix_sweep":
			specs.append({
				"from": origin_pt + Vector2(dir_sign * 20.0, 26.0),
				"to": target_pt + Vector2(dir_sign * 10.0, -14.0),
				"delay_off": 0,
				"s0": 0.88, "s1": 1.52,
				"aspect": Vector2(1.42, 0.95),
				"ang": -12.0 * dir_sign, "spin": 10.0 * dir_sign,
				"curve": "arc_high",
				"sweep": sweep_fwd,
			})
		"tidal_surge":
			specs.append({
				"from": Vector2(origin_pt.x + dir_sign * 35.0, stage_sz.y * 0.68),
				"to": Vector2(target_pt.x, stage_sz.y * 0.52),
				"delay_off": 0,
				"s0": 0.72, "s1": 1.55,
				"aspect": Vector2(1.45, 1.05),
				"ang": 0.0, "spin": 0.0,
				"curve": "linear",
				"sweep": sweep_fwd,
			})
		"ice_lance_shatter":
			var offsets_y: Array[float] = [-46.0, 0.0, 46.0]
			for i in 3:
				specs.append({
					"from": origin_pt + Vector2(dir_sign * 24.0, offsets_y[i]),
					"to": target_pt + Vector2(0.0, offsets_y[i] * 0.25),
					"delay_off": i * 45,
					"s0": 0.72, "s1": 1.05,
					"aspect": Vector2(1.45, 0.50),
					"ang": (-12.0 + 12.0 * float(i)) * dir_sign, "spin": 0.0,
					"curve": "linear",
					"sweep": sweep_fwd,
				})
		"vine_snare_bloom":
			specs.append({
				"from": ground_target,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.52, "s1": 1.38,
				"ang": 0.0, "spin": 18.0 * dir_sign,
				"curve": "expand",
				"shader_override": "ink_dissolve",
				"sweep": Vector2(0.0, -1.0),
			})
		"meteor_stone_drop":
			specs.append({
				"from": Vector2(sky_mid.x - dir_sign * 90.0, sky_mid.y - 24.0),
				"to": target_pt + Vector2(0.0, 12.0),
				"delay_off": 0,
				"s0": 0.90, "s1": 1.65,
				"ang": 52.0 * dir_sign, "spin": 45.0 * dir_sign,
				"curve": "drop_slam",
				"sweep": Vector2(dir_sign * 0.62, 0.78),
			})
		"gale_vortex":
			specs.append({
				"from": origin_pt + Vector2(dir_sign * 30.0, 0.0),
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.65, "s1": 1.48,
				"ang": 0.0, "spin": 320.0 * dir_sign,
				"curve": "spin_travel",
				"sweep": sweep_fwd,
			})
		"eclipse_shadow_tear":
			specs.append({
				"from": target_pt,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.62, "s1": 1.56,
				"ang": -28.0 * dir_sign, "spin": 0.0,
				"curve": "burst_out",
				"sweep": Vector2(dir_sign * 0.85, -0.52),
			})
		"starlight_constellation_drop":
			for i in 4:
				var star_x: float = target_pt.x + (float(i) - 1.5) * 58.0
				var star_y: float = sky_target.y + (18.0 if i % 2 == 0 else 44.0)
				specs.append({
					"from": Vector2(star_x, star_y),
					"to": target_pt + Vector2((float(i) - 1.5) * 14.0, 0.0),
					"delay_off": i * 50,
					"s0": 0.55, "s1": 1.05,
					"ang": 75.0 * dir_sign, "spin": 20.0,
					"curve": "drop_slam",
					"sweep": sweep_down,
				})
		"bagua_array_lock":
			specs.append({
				"from": target_pt,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.60, "s1": 1.52,
				"ang": 0.0, "spin": 48.0 * dir_sign,
				"curve": "expand",
				"shader_override": "ink_dissolve",
				"sweep": sweep_fwd,
			})
		"calligraphy_talisman_stamp":
			specs.append({
				"from": target_pt + Vector2(0.0, -24.0),
				"to": target_pt,
				"delay_off": 0,
				"s0": 1.72, "s1": 1.02,
				"ang": -8.0 * dir_sign, "spin": 0.0,
				"curve": "stamp",
				"shader_override": "ink_dissolve",
				"sweep": sweep_down,
			})
		"guqin_acoustic_ripples":
			for i in 3:
				specs.append({
					"from": origin_pt.lerp(target_pt, 0.18),
					"to": target_pt,
					"delay_off": i * 75,
					"s0": 0.55, "s1": 1.28 + 0.14 * float(i),
					"ang": 0.0, "spin": 0.0,
					"curve": "s_curve",
					"shader_override": "ink_dissolve",
					"sweep": sweep_fwd,
				})
		"bell_shockwave_toll":
			for i in 2:
				specs.append({
					"from": mid_pt.lerp(target_pt, 0.45),
					"to": target_pt,
					"delay_off": i * 80,
					"s0": 0.50, "s1": 1.75 + 0.25 * float(i),
					"ang": 0.0, "spin": 0.0,
					"curve": "burst_out",
					"shader_override": "ink_dissolve",
					"sweep": sweep_fwd,
				})
		"soul_lantern_drain":
			# Siphons ghostly wisps from target BACK to caster along an S-curve.
			for i in 2:
				specs.append({
					"from": target_pt + Vector2(0.0, -20.0 + 40.0 * float(i)),
					"to": origin_pt,
					"delay_off": i * 70,
					"s0": 0.88, "s1": 0.62,
					"ang": 0.0, "spin": -30.0 * dir_sign,
					"curve": "s_curve",
					"sweep": Vector2(-dir_sign, 0.0),
				})
		"blood_lotus_burst":
			specs.append({
				"from": target_pt,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.48, "s1": 1.42,
				"ang": 0.0, "spin": 20.0,
				"curve": "expand",
				"shader_override": "ink_dissolve",
				"sweep": sweep_fwd,
			})
			for i in 3:
				var p_ang: float = float(i) * 120.0 + 30.0
				var rad_v := Vector2(cos(deg_to_rad(p_ang)), sin(deg_to_rad(p_ang))) * 92.0
				specs.append({
					"from": target_pt + rad_v * 0.35,
					"to": target_pt + rad_v,
					"delay_off": 60,
					"s0": 0.28, "s1": 0.56,
					"ang": p_ang, "spin": 36.0,
					"curve": "burst_out",
					"shader_override": "ink_dissolve",
					"intensity_mult": 0.68,
					"sweep": sweep_fwd,
				})
		"spirit_beast_swoop":
			specs.append({
				"from": origin_pt,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.78, "s1": 1.32,
				"aspect": Vector2(1.30, 0.88),
				"ang": -15.0 * dir_sign, "spin": 18.0 * dir_sign,
				"curve": "arc_swoop",
				"sweep": sweep_fwd,
			})
		"insect_swarm_cloud":
			for i in 5:
				var dy: float = (float(i) - 2.0) * 24.0
				specs.append({
					"from": origin_pt + Vector2(0.0, dy * 0.6),
					"to": target_pt + Vector2(0.0, dy),
					"delay_off": i * 38,
					"s0": 0.46, "s1": 0.78,
					"ang": 0.0, "spin": 0.0,
					"curve": "swarm_wave",
					"sweep": sweep_fwd,
				})
		"mirror_reflect_prism":
			specs.append({
				"from": origin_pt + Vector2(dir_sign * 46.0, 0.0),
				"to": origin_pt + Vector2(dir_sign * 56.0, 0.0),
				"delay_off": 0,
				"s0": 0.72, "s1": 1.15,
				"ang": 0.0, "spin": 15.0,
				"curve": "expand",
				"shader_override": "ink_dissolve",
				"sweep": sweep_fwd,
			})
			specs.append({
				"from": origin_pt + Vector2(dir_sign * 56.0, 0.0),
				"to": target_pt,
				"delay_off": 55,
				"s0": 0.85, "s1": 1.24,
				"aspect": Vector2(1.50, 0.55),
				"ang": 0.0 if dir_sign > 0.0 else 180.0, "spin": 0.0,
				"curve": "linear",
				"sweep": sweep_fwd,
			})
		_:
			specs.append({
				"from": origin_pt,
				"to": target_pt,
				"delay_off": 0,
				"s0": 0.80, "s1": 1.20,
				"ang": 0.0, "spin": 0.0,
				"curve": "linear",
				"sweep": sweep_fwd,
			})

	var count: int = 0
	var min_ms: int = 999999
	for spec in specs:
		var delay_ms: int = base_delay_ms + _scale_delay_ms(int(spec.get("delay_off", 0)))
		var dur_ms: int = maxi(MIN_BEAT_MS, base_dur_ms)
		var eff_shader: String = str(spec.get("shader_override", shader_name))
		var aspect: Vector2 = spec.get("aspect", Vector2.ONE) as Vector2
		var spin_deg: float = 0.0 if reduced else float(spec.get("spin", 0.0))
		_spawn_simple_vfx_beat(
			kind,
			eff_shader,
			mask_name if mask_name != "" else archetype,
			tint,
			spec["from"] as Vector2,
			spec["to"] as Vector2,
			float(delay_ms) / 1000.0,
			dur_ms,
			float(spec.get("s0", 0.8)) * b_scale,
			float(spec.get("s1", 1.2)) * b_scale,
			rot_deg + float(spec.get("ang", 0.0)),
			spin_deg,
			str(spec.get("curve", "linear")),
			spec.get("sweep", sweep_fwd) as Vector2,
			intensity * float(spec.get("intensity_mult", 1.0)),
			aspect
		)
		count += 1
		min_ms = mini(min_ms, dur_ms)

	return {"count": count, "min_ms": min_ms if count > 0 else base_dur_ms}


func _spawn_simple_vfx_beat(
	kind: String,
	shader_name: String,
	mask_name: String,
	tint: Color,
	from_pt: Vector2,
	to_pt: Vector2,
	delay_sec: float,
	dur_ms: int,
	scale_start: float,
	scale_end: float,
	angle_deg: float,
	spin_deg: float,
	curve: String,
	sweep_dir: Vector2,
	intensity: float,
	aspect: Vector2 = Vector2.ONE,
	beat_opacity: float = 1.0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var stage: Control = _anchor_control("vfx_stage")
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	var stage_side: float = clampf(_stage_size().y * 0.52, 160.0, 224.0)
	var base_size: Vector2 = Vector2(stage_side, stage_side) * aspect

	if stage != null:
		rect = TextureRect.new()
		rect.name = "VfxBeat_%s" % kind
		rect.texture = _resolve_mask_texture(mask_name, kind)
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = base_size
		rect.pivot_offset = base_size * 0.5
		rect.visible = delay_sec <= 0.0
		mat = ShaderMaterial.new()
		if shader_name == "ward_shatter":
			mat.shader = SHADER_WARD_SHATTER
			mat.set_shader_parameter("progress", 0.0)
			mat.set_shader_parameter("tint_color", tint)
			mat.set_shader_parameter("intensity", intensity)
			mat.set_shader_parameter("opacity", clampf(beat_opacity, 0.0, 1.0))
			mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		elif shader_name == "ink_dissolve":
			mat.shader = SHADER_INK_DISSOLVE
			mat.set_shader_parameter("progress", 0.0)
			mat.set_shader_parameter("tint_color", tint)
			mat.set_shader_parameter("ink_rim_color", _COLOR_INK_BG)
			mat.set_shader_parameter("intensity", intensity)
			mat.set_shader_parameter("opacity", clampf(beat_opacity, 0.0, 1.0))
			mat.set_shader_parameter("noise_scale", 6.5)
		else:
			mat.shader = SHADER_UV_SWEEP
			mat.set_shader_parameter("progress", 0.0)
			mat.set_shader_parameter("sweep_dir", sweep_dir)
			mat.set_shader_parameter("trail_softness", 0.24)
			mat.set_shader_parameter("tint_color", tint)
			mat.set_shader_parameter("core_color", _COLOR_IVORY)
			mat.set_shader_parameter("intensity", intensity)
			mat.set_shader_parameter("opacity", clampf(beat_opacity, 0.0, 1.0))
		rect.material = mat
		stage.add_child(rect)

	var entry: Dictionary = {
		"node": rect,
		"mat": mat,
		"kind": kind,
		"shader": shader_name,
		"from": from_pt,
		"to": to_pt,
		"delay": maxf(0.0, delay_sec),
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
		"scale_start": scale_start,
		"scale_end": scale_end,
		"angle_deg": angle_deg,
		"spin_deg": spin_deg,
		"curve": curve,
		"base_size": base_size,
	}
	_apply_beat_visual(entry, 0.0)
	_active_beats.append(entry)


# ---------------------------------------------------------------------------
# Internal: Domain Wash, Calligraphy Ribbon, Cut-In Banner, Qi Spark
# ---------------------------------------------------------------------------

func _spawn_domain_wash(mask_name: String, tint: Color, delay_ms: int, dur_ms: int) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("domain_backdrop")
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	if host != null:
		rect = TextureRect.new()
		rect.name = "DomainTakeoverWash"
		var dom_tex: Texture2D = _resolve_mask_texture(mask_name, "domain_wash")
		rect.texture = dom_tex
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.visible = delay_ms <= 0
		var tex_sz: Vector2 = dom_tex.get_size() if dom_tex != null else Vector2(1376.0, 512.0)
		var tex_aspect: float = tex_sz.x / maxf(1.0, tex_sz.y)
		var hsz: Vector2 = host.size if (host.size.x > 1.0 and host.size.y > 1.0) else _stage_size()
		var rect_aspect: float = hsz.x / maxf(1.0, hsz.y)
		mat = ShaderMaterial.new()
		mat.shader = SHADER_DOMAIN_WASH
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("dim_strength", 0.70)
		mat.set_shader_parameter("tint_color", tint)
		mat.set_shader_parameter("secondary_color", _COLOR_BRASS)
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		mat.set_shader_parameter("rect_aspect", rect_aspect)
		mat.set_shader_parameter("tex_aspect", tex_aspect)
		rect.material = mat
		host.add_child(rect)
	_active_domains.append({
		"node": rect,
		"mat": mat,
		"host": host,
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


func _spawn_calligraphy_ribbon(art_name: String, tint: Color, caster_side: String, dur_ms: int) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("ribbon_layer")
	var panel: PanelContainer = null
	if host != null:
		panel = PanelContainer.new()
		panel.name = "CalligraphyArtRibbon"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(_COLOR_INK_BG.r, _COLOR_INK_BG.g, _COLOR_INK_BG.b, 0.90)
		sb.border_color = _COLOR_BRASS
		sb.border_width_top = 2
		sb.border_width_bottom = 2
		sb.border_width_left = 4
		sb.border_width_right = 4
		sb.corner_radius_top_left = 3
		sb.corner_radius_top_right = 3
		sb.corner_radius_bottom_left = 3
		sb.corner_radius_bottom_right = 3
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		panel.add_theme_stylebox_override(&"panel", sb)

		var lbl := Label.new()
		lbl.name = "RibbonText"
		lbl.text = "❖  %s  ❖" % (art_name if art_name != "" else "Art")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override(&"font_size", 18)
		lbl.add_theme_color_override(&"font_color", _COLOR_IVORY)
		lbl.add_theme_color_override(&"font_outline_color", _COLOR_INK_BG)
		lbl.add_theme_constant_override(&"outline_size", 3)
		panel.add_child(lbl)

		var accent_bar := ColorRect.new()
		accent_bar.color = Color(tint.r, tint.g, tint.b, 0.72)
		accent_bar.custom_minimum_size = Vector2(0, 2)
		accent_bar.size_flags_vertical = Control.SIZE_SHRINK_END
		accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(accent_bar)

		panel.custom_minimum_size = Vector2(240, 42)
		host.add_child(panel)
		panel.reset_size()

	_active_ribbons.append({
		"node": panel,
		"side": caster_side,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


func _spawn_cutin_banner(
	art_name: String,
	caster_name: String,
	tint: Color,
	caster_side: String,
	delay_ms: int,
	dur_ms: int
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("cutin_layer")
	var panel: PanelContainer = null
	if host != null:
		panel = PanelContainer.new()
		panel.name = "Tier3CutInBanner"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = delay_ms <= 0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(_COLOR_INK_BG.r, _COLOR_INK_BG.g, _COLOR_INK_BG.b, 0.94)
		sb.border_color = _COLOR_BRASS
		sb.border_width_top = 2
		sb.border_width_bottom = 2
		sb.border_width_left = 3
		sb.border_width_right = 3
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		sb.content_margin_left = 28
		sb.content_margin_right = 28
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		sb.shadow_color = Color(tint.r, tint.g, tint.b, 0.42)
		sb.shadow_size = 8
		panel.add_theme_stylebox_override(&"panel", sb)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override(&"separation", 2)
		panel.add_child(vbox)

		var title := Label.new()
		title.name = "CutInTitle"
		title.text = "✦  %s  ✦" % (art_name if art_name != "" else "Ultimate")
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_font_size_override(&"font_size", 24)
		title.add_theme_color_override(&"font_color", _COLOR_IVORY)
		title.add_theme_color_override(&"font_outline_color", _COLOR_INK_BG)
		title.add_theme_constant_override(&"outline_size", 4)
		vbox.add_child(title)

		if caster_name != "":
			var sub := Label.new()
			sub.name = "CutInSubtitle"
			sub.text = caster_name
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sub.add_theme_font_size_override(&"font_size", 13)
			sub.add_theme_color_override(&"font_color", _COLOR_BONE)
			vbox.add_child(sub)

		panel.custom_minimum_size = Vector2(320, 62)
		host.add_child(panel)
		panel.reset_size()

	_active_cutins.append({
		"node": panel,
		"side": caster_side,
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


func _spawn_qi_spark(
	slot_global_center: Vector2,
	caster_side: String,
	tint: Color,
	dur_ms: int,
	delay_ms: int = 0
) -> void:
	var clamped_ms: int = maxi(MIN_BEAT_MS, dur_ms)
	var host: Control = _anchor_control("link_overlay")
	var rect: TextureRect = null
	var mat: ShaderMaterial = null
	var start_local: Vector2 = slot_global_center
	var end_local: Vector2 = _portrait_global_center(caster_side)
	if host != null:
		if host.is_inside_tree():
			var inv := host.get_global_transform().affine_inverse()
			start_local = inv * slot_global_center
			end_local = inv * _portrait_global_center(caster_side)
		rect = TextureRect.new()
		rect.name = "QiChargeSpark"
		rect.texture = _resolve_mask_texture("qi_spark", "qi_spark")
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.size = Vector2(58, 58)
		rect.pivot_offset = Vector2(29, 29)
		rect.visible = delay_ms <= 0
		mat = ShaderMaterial.new()
		mat.shader = SHADER_INK_DISSOLVE
		mat.set_shader_parameter("progress", 0.25)
		mat.set_shader_parameter("tint_color", tint)
		mat.set_shader_parameter("ink_rim_color", _COLOR_BRASS)
		mat.set_shader_parameter("intensity", 1.5)
		mat.set_shader_parameter("opacity", 1.0)
		rect.material = mat
		host.add_child(rect)

	_active_sparks.append({
		"node": rect,
		"mat": mat,
		"from": start_local,
		"to": end_local,
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(clamped_ms) / 1000.0,
	})


# ---------------------------------------------------------------------------
# Internal: Persistent Ward Mandalas & Portrait Juice Overlays
# ---------------------------------------------------------------------------

func _setup_persistent_ward_rings() -> void:
	for side in ["A", "B"]:
		var key: String = "ward_ring_a" if side == "A" else "ward_ring_b"
		var host: Control = _anchor_control(key)
		if host == null:
			continue
		var rect := TextureRect.new()
		rect.name = "WardMandalaRing_" + side
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Host WardRingAnchorA/B wraps PortraitAnchorA/B at global z=4 inside WardBarrierLayer.
		rect.z_index = 0
		rect.visible = false
		rect.texture = _resolve_mask_texture("ward_default", "ward")
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_WARD_MANDALA
		mat.set_shader_parameter("angle_rad", 0.0)
		mat.set_shader_parameter("tint_color", _COLOR_WARD_CB if _colourblind else _COLOR_WARD_DEFAULT)
		mat.set_shader_parameter("opacity", 0.94)
		mat.set_shader_parameter("absorb_pulse", 0.0)
		mat.set_shader_parameter("crack_amount", 0.0)
		mat.set_shader_parameter("shatter_progress", 0.0)
		mat.set_shader_parameter("colourblind_dashed", 1.0 if _colourblind else 0.0)
		mat.set_shader_parameter("frame_size", Vector2(228.0, 278.0))
		mat.set_shader_parameter("border_grow_px", 14.0)
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		rect.material = mat
		host.add_child(rect)
		host.visible = false
		_ward_nodes[side] = {"node": rect, "mat": mat, "host": host}
		_layout_ward_ring(side)
		if not host.resized.is_connected(_layout_ward_ring.bind(side)):
			host.resized.connect(_layout_ward_ring.bind(side))


func _setup_portrait_juice_overlays() -> void:
	for side in ["A", "B"]:
		var key: String = "portrait_a" if side == "A" else "portrait_b"
		var host: Control = _anchor_control(key)
		if host == null:
			continue
		var rect := ColorRect.new()
		rect.name = "PortraitJuiceRim_" + side
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.color = Color.WHITE
		rect.z_index = 4
		rect.visible = false
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_PORTRAIT_JUICE
		mat.set_shader_parameter("rim_color", _COLOR_BRASS)
		mat.set_shader_parameter("rim_strength", 0.0)
		mat.set_shader_parameter("flash_amount", 0.0)
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
		rect.material = mat
		host.add_child(rect)
		_portrait_juice[side] = {
			"node": rect,
			"mat": mat,
			"rim_strength": 0.0,
			"rim_remaining": 0.0,
			"rim_duration": 0.0,
			"flash_amount": 0.0,
			"flash_remaining": 0.0,
			"flash_duration": 0.0,
		}


func _free_persistent_helpers() -> void:
	for side in _ward_nodes.keys():
		_detach_and_free(_ward_nodes[side].get("node"))
	_ward_nodes.clear()
	for side in _portrait_juice.keys():
		_detach_and_free(_portrait_juice[side].get("node"))
	_portrait_juice.clear()


func _apply_ward_recipe_color(side: String, ward_id: String) -> void:
	var st: Dictionary = _ward_states[side]
	var wards: Variant = _recipes.get("wards", {})
	var wrec: Dictionary = wards.get(ward_id, {}) if wards is Dictionary and wards.get(ward_id) is Dictionary else {}
	var col: Color = _COLOR_WARD_CB if _colourblind else _COLOR_WARD_DEFAULT
	if not wrec.is_empty():
		var elem: String = str(wrec.get("element", ""))
		var hex: String = str(wrec.get("color_hex", ""))
		if _colourblind and elem != "":
			col = palette_color_for(elem)
		elif hex != "":
			col = Color.from_string(hex, palette_color_for(elem) if elem != "" else col)
		elif elem != "":
			col = palette_color_for(elem)
		col = _apply_hue_shift(col, float(wrec.get("accent_hue_shift", 0.0)))
	elif ward_id.to_lower().contains("kim_cuong"):
		col = Color("#F2E6D0") if _colourblind else _COLOR_KIM_CUONG
	st["color"] = col


func _refresh_ward_visual(side: String) -> void:
	if not _ward_nodes.has(side):
		return
	var st: Dictionary = _ward_states[side]
	var rec: Dictionary = _ward_nodes[side]
	var raw_node: Variant = rec.get("node")
	var raw_mat: Variant = rec.get("mat")
	if not is_instance_valid(raw_node) or not is_instance_valid(raw_mat):
		return
	var rect: TextureRect = raw_node as TextureRect
	var mat: ShaderMaterial = raw_mat as ShaderMaterial
	if rect == null or mat == null:
		return

	var active: bool = bool(st.get("active", false))
	var shatter_active: bool = bool(st.get("shatter_active", false))
	var show_ward: bool = active or shatter_active
	rect.visible = show_ward
	var host: Control = rec.get("host") as Control
	if is_instance_valid(host):
		host.visible = show_ward
	if not show_ward:
		return
	_layout_ward_ring(side)

	var mask_name: String = str(st.get("mask", ""))
	rect.texture = _resolve_mask_texture(mask_name if mask_name != "" else "ward_default", "ward")

	var ratio: float = float(st.get("ratio", 1.0))
	var crack: float = 0.0
	if active and ratio <= WARD_LOW_RATIO:
		crack = lerpf(0.48, 1.0, clampf((WARD_LOW_RATIO - ratio) / WARD_LOW_RATIO, 0.0, 1.0))
	var shatter_p: float = 0.0
	if shatter_active:
		var sdur: float = maxf(0.05, float(st.get("shatter_duration", 0.44)))
		shatter_p = clampf(float(st.get("shatter_elapsed", 0.0)) / sdur, 0.0, 1.0)

	var eff_reduced: bool = _effective_reduced_motion()
	mat.set_shader_parameter("angle_rad", 0.0 if eff_reduced else float(st.get("angle_rad", 0.0)))
	mat.set_shader_parameter("tint_color", st.get("color", _COLOR_WARD_DEFAULT) as Color)
	mat.set_shader_parameter("opacity", 0.94)
	mat.set_shader_parameter("absorb_pulse", clampf(float(st.get("absorb_pulse", 0.0)), 0.0, 1.0))
	mat.set_shader_parameter("crack_amount", crack)
	mat.set_shader_parameter("shatter_progress", shatter_p)
	mat.set_shader_parameter("colourblind_dashed", 1.0 if _colourblind else 0.0)
	mat.set_shader_parameter("reduced_motion", 1.0 if eff_reduced else 0.0)


func _layout_ward_ring(side: String) -> void:
	if not _ward_nodes.has(side):
		return
	var rec: Dictionary = _ward_nodes[side]
	var rect: TextureRect = rec.get("node") as TextureRect
	var host: Control = rec.get("host") as Control
	var mat: ShaderMaterial = rec.get("mat") as ShaderMaterial
	if not is_instance_valid(rect) or not is_instance_valid(host):
		return
	var hsz: Vector2 = host.size
	if hsz.x <= 1.0 or hsz.y <= 1.0:
		hsz = Vector2(228.0, 278.0)
	# Option B full rectangular portrait barrier frame matching WardRingAnchorA/B exact aspect.
	rect.position = Vector2.ZERO
	rect.size = hsz
	rect.pivot_offset = hsz * 0.5
	if is_instance_valid(mat):
		var grow_px: float = 10.0 if hsz.x < 190.0 else 14.0
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		if pnode != null and pnode.size.x > 1.0 and pnode.size.y > 1.0:
			var gx: float = (hsz.x - pnode.size.x) * 0.5
			var gy: float = (hsz.y - pnode.size.y) * 0.5
			if gx >= 4.0 and gy >= 4.0:
				grow_px = minf(gx, gy)
		mat.set_shader_parameter("frame_size", hsz)
		mat.set_shader_parameter("border_grow_px", grow_px)


func _ward_mask_for(side: String, ward_id: String = "") -> String:
	var st: Dictionary = _ward_states.get(side, {}) as Dictionary
	var eff_id: String = ward_id if ward_id != "" else str(st.get("ward_id", ""))
	var wards: Variant = _recipes.get("wards", {})
	if eff_id != "" and wards is Dictionary and (wards as Dictionary).get(eff_id) is Dictionary:
		var m: String = str(((wards as Dictionary)[eff_id] as Dictionary).get("mask", ""))
		if m != "":
			return m
	var cached: String = str(st.get("mask", ""))
	return cached if cached != "" else "ward_default"


func _spawn_reactive_ward_seal(
	side: String,
	mask_name: String,
	tint: Color,
	dur_ms: int,
	seal_opacity: float = 0.72
) -> void:
	var reduced: bool = _effective_reduced_motion()
	var deflect_pt: Vector2 = _ward_deflect_local_center(side)
	var spin_dir: float = 1.0 if side == "A" else -1.0
	_spawn_simple_vfx_beat(
		"ward_seal",
		"ink_dissolve",
		mask_name,
		tint,
		deflect_pt,
		deflect_pt,
		0.0,
		dur_ms,
		0.76,
		0.92 if reduced else 1.12,
		0.0,
		0.0 if reduced else 22.0 * spin_dir,
		"expand",
		Vector2(spin_dir, 0.0),
		1.32,
		Vector2.ONE,
		seal_opacity
	)


# ---------------------------------------------------------------------------
# Internal: Frame Stepping
# ---------------------------------------------------------------------------

func _step_wards(delta: float) -> void:
	var reduced: bool = _effective_reduced_motion()
	for side in ["A", "B"]:
		var st: Dictionary = _ward_states[side]
		var dirty: bool = false
		if bool(st.get("active", false)):
			if not reduced:
				var rot_rad: float = deg_to_rad(float(st.get("rot_deg_per_sec", DEFAULT_WARD_ROT_DEG_PER_SEC)))
				st["angle_rad"] = fmod(float(st.get("angle_rad", 0.0)) + rot_rad * delta, TAU)
				dirty = true
			var pulse: float = float(st.get("absorb_pulse", 0.0))
			if pulse > 0.0:
				st["absorb_pulse"] = maxf(0.0, pulse - delta * 3.6)
				dirty = true
		if bool(st.get("shatter_active", false)):
			var el: float = float(st.get("shatter_elapsed", 0.0)) + delta
			var sdur: float = maxf(0.05, float(st.get("shatter_duration", 0.42)))
			st["shatter_elapsed"] = el
			if el >= sdur:
				st["shatter_active"] = false
				st["shatter_elapsed"] = 0.0
			dirty = true
		if dirty:
			_refresh_ward_visual(side)


func _step_beats(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for beat in _active_beats:
		var step_dt: float = delta
		var delay_rem: float = float(beat.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				beat["delay"] = delay_rem - step_dt
				kept.append(beat)
				continue
			step_dt -= delay_rem
			beat["delay"] = 0.0
			var node_d: Control = beat.get("node") as Control
			if is_instance_valid(node_d):
				node_d.visible = true
		var el: float = float(beat.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(beat.get("duration", 0.25)))
		beat["elapsed"] = el
		if el >= dur:
			_detach_and_free(beat.get("node") as Node)
			continue
		_apply_beat_visual(beat, clampf(el / dur, 0.0, 1.0))
		kept.append(beat)
	_active_beats = kept


func _apply_beat_visual(beat: Dictionary, p: float) -> void:
	var rect: Control = beat.get("node") as Control
	var mat: ShaderMaterial = beat.get("mat") as ShaderMaterial
	if is_instance_valid(mat):
		mat.set_shader_parameter("progress", p)
	if not is_instance_valid(rect):
		return

	var from_pt: Vector2 = beat["from"] as Vector2
	var to_pt: Vector2 = beat["to"] as Vector2
	var curve: String = str(beat.get("curve", "linear"))
	var pos: Vector2 = _eval_curve(curve, from_pt, to_pt, p)

	var s0: float = float(beat.get("scale_start", 1.0))
	var s1: float = float(beat.get("scale_end", 1.0))
	var sc: float = lerpf(s0, s1, _ease_out_cubic(p) if curve != "stamp" else _ease_in_out_quad(p))
	var base_sz: Vector2 = beat.get("base_size", Vector2(180.0, 180.0)) as Vector2

	rect.size = base_sz
	rect.pivot_offset = base_sz * 0.5
	rect.position = pos - base_sz * 0.5
	rect.scale = Vector2(sc, sc)
	rect.rotation_degrees = float(beat.get("angle_deg", 0.0)) + float(beat.get("spin_deg", 0.0)) * p


func _eval_curve(curve: String, from_pt: Vector2, to_pt: Vector2, p: float) -> Vector2:
	match curve:
		"arc_high":
			var base: Vector2 = from_pt.lerp(to_pt, _ease_in_out_quad(p))
			return base + Vector2(0.0, -sin(p * PI) * 84.0)
		"arc_swoop":
			var base_s: Vector2 = from_pt.lerp(to_pt, _ease_in_out_quad(p))
			return base_s + Vector2(0.0, sin(p * PI) * 52.0 - sin(p * PI * 2.0) * 18.0)
		"drop_slam":
			return from_pt.lerp(to_pt, minf(1.0, p * p * 2.2))
		"snap_pull":
			var t_pull: float = minf(1.0, p * 1.8) if p < 0.55 else 1.0 - (p - 0.55) * 0.45
			return from_pt.lerp(to_pt, clampf(t_pull, 0.0, 1.0))
		"stamp":
			return from_pt.lerp(to_pt, minf(1.0, p * 3.2))
		"zigzag":
			var z_base: Vector2 = from_pt.lerp(to_pt, p)
			return z_base + Vector2(0.0, sin(p * PI * 3.0) * 18.0)
		"s_curve":
			var sc_base: Vector2 = from_pt.lerp(to_pt, _ease_in_out_quad(p))
			return sc_base + Vector2(0.0, sin(p * TAU) * 28.0)
		"swarm_wave":
			var sw_base: Vector2 = from_pt.lerp(to_pt, p)
			return sw_base + Vector2(sin(p * PI * 4.0) * 12.0, cos(p * PI * 3.0) * 18.0)
		"spin_travel":
			return from_pt.lerp(to_pt, _ease_out_cubic(p))
		"burst_out", "expand":
			return from_pt.lerp(to_pt, _ease_out_cubic(p))
		_:
			return from_pt.lerp(to_pt, _ease_out_cubic(p))


func _step_domains(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for dom in _active_domains:
		var step_dt: float = delta
		var delay_rem: float = float(dom.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				dom["delay"] = delay_rem - step_dt
				kept.append(dom)
				continue
			step_dt -= delay_rem
			dom["delay"] = 0.0
			var dn: Control = dom.get("node") as Control
			if is_instance_valid(dn):
				dn.visible = true
		var el: float = float(dom.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(dom.get("duration", 0.8)))
		dom["elapsed"] = el
		if el >= dur:
			_detach_and_free(dom.get("node") as Node)
			continue
		var mat: ShaderMaterial = dom.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", clampf(el / dur, 0.0, 1.0))
			var dhost: Control = dom.get("host") as Control
			if is_instance_valid(dhost) and dhost.size.x > 1.0 and dhost.size.y > 1.0:
				mat.set_shader_parameter("rect_aspect", dhost.size.x / dhost.size.y)
		kept.append(dom)
	_active_domains = kept


func _step_ribbons(delta: float) -> void:
	var host: Control = _anchor_control("ribbon_layer")
	var host_w: float = host.size.x if (host != null and host.size.x > 1.0) else 1200.0
	var host_h: float = host.size.y if (host != null and host.size.y > 1.0) else 72.0
	var reduced: bool = _effective_reduced_motion()

	var kept: Array[Dictionary] = []
	for rib in _active_ribbons:
		var el: float = float(rib.get("elapsed", 0.0)) + delta
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(rib.get("duration", 0.55)))
		rib["elapsed"] = el
		if el >= dur:
			_detach_and_free(rib.get("node") as Node)
			continue
		var panel: Control = rib.get("node") as Control
		if is_instance_valid(panel):
			var p: float = clampf(el / dur, 0.0, 1.0)
			var alpha: float = _fade_envelope(p, 0.16, 0.78)
			var pw: float = maxf(panel.size.x, 240.0)
			var ph: float = maxf(panel.size.y, 42.0)
			var center_x: float = (host_w - pw) * 0.5
			var slide: float = 0.0
			if not reduced:
				var sign_x: float = 1.0 if str(rib.get("side", "A")) == "A" else -1.0
				slide = (1.0 - _ease_out_cubic(minf(1.0, p * 3.5))) * (-72.0 * sign_x)
			panel.position = Vector2(center_x + slide, maxf(6.0, (host_h - ph) * 0.5))
			panel.modulate = Color(1.0, 1.0, 1.0, alpha)
		kept.append(rib)
	_active_ribbons = kept


func _step_cutins(delta: float) -> void:
	var host: Control = _anchor_control("cutin_layer")
	var host_w: float = host.size.x if (host != null and host.size.x > 1.0) else 1200.0
	var host_h: float = host.size.y if (host != null and host.size.y > 1.0) else 360.0
	var reduced: bool = _effective_reduced_motion()

	var kept: Array[Dictionary] = []
	for cut in _active_cutins:
		var step_dt: float = delta
		var delay_rem: float = float(cut.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				cut["delay"] = delay_rem - step_dt
				kept.append(cut)
				continue
			step_dt -= delay_rem
			cut["delay"] = 0.0
			var cn: Control = cut.get("node") as Control
			if is_instance_valid(cn):
				cn.visible = true
		var el: float = float(cut.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(cut.get("duration", 0.65)))
		cut["elapsed"] = el
		if el >= dur:
			_detach_and_free(cut.get("node") as Node)
			continue
		var panel: Control = cut.get("node") as Control
		if is_instance_valid(panel):
			var p: float = clampf(el / dur, 0.0, 1.0)
			var alpha: float = _fade_envelope(p, 0.14, 0.80)
			var pw: float = maxf(panel.size.x, 320.0)
			var ph: float = maxf(panel.size.y, 64.0)
			var center_x: float = (host_w - pw) * 0.5
			var center_y: float = maxf(18.0, host_h * 0.20)
			var slide: float = 0.0
			if not reduced:
				var sign_x: float = 1.0 if str(cut.get("side", "A")) == "A" else -1.0
				slide = (1.0 - _ease_out_cubic(minf(1.0, p * 4.0))) * (-96.0 * sign_x)
			panel.position = Vector2(center_x + slide, center_y)
			panel.modulate = Color(1.0, 1.0, 1.0, alpha)
		kept.append(cut)
	_active_cutins = kept


func _step_sparks(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for sp in _active_sparks:
		var step_dt: float = delta
		var delay_rem: float = float(sp.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				sp["delay"] = delay_rem - step_dt
				kept.append(sp)
				continue
			step_dt -= delay_rem
			sp["delay"] = 0.0
			var sn: Control = sp.get("node") as Control
			if is_instance_valid(sn):
				sn.visible = true
		var el: float = float(sp.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(float(MIN_BEAT_MS) / 1000.0, float(sp.get("duration", 0.22)))
		sp["elapsed"] = el
		if el >= dur:
			_detach_and_free(sp.get("node") as Node)
			continue
		var p: float = clampf(el / dur, 0.0, 1.0)
		var rect: Control = sp.get("node") as Control
		var mat: ShaderMaterial = sp.get("mat") as ShaderMaterial
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", p)
		if is_instance_valid(rect):
			var from_pt: Vector2 = sp["from"] as Vector2
			var to_pt: Vector2 = sp["to"] as Vector2
			var pos: Vector2 = from_pt.lerp(to_pt, _ease_in_out_quad(p))
			rect.position = pos - rect.size * 0.5
		kept.append(sp)
	_active_sparks = kept


# ---------------------------------------------------------------------------
# Internal: Portrait Lunge, Recoil, Rim Juice & Micro-Shake
# ---------------------------------------------------------------------------

func _trigger_portrait_lunge(side: String, offset_x: float, dur_ms: int) -> void:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode == null:
		return
	if not _portrait_motions.has(side):
		_portrait_base_pos[side] = pnode.position
	_portrait_motions[side] = {
		"delay": 0.0,
		"elapsed": 0.0,
		"duration": float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0,
		"offset": Vector2(offset_x, 0.0),
	}


func _trigger_portrait_recoil(side: String, offset_x: float, delay_ms: int, dur_ms: int) -> void:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode == null:
		return
	if not _portrait_motions.has(side):
		_portrait_base_pos[side] = pnode.position
	_portrait_motions[side] = {
		"delay": float(maxi(0, delay_ms)) / 1000.0,
		"elapsed": 0.0,
		"duration": float(maxi(MIN_BEAT_MS, dur_ms)) / 1000.0,
		"offset": Vector2(offset_x, 0.0),
	}


func _step_portrait_motions(delta: float) -> void:
	var done_sides: Array[String] = []
	for side_key in _portrait_motions.keys():
		var side: String = str(side_key)
		var m: Dictionary = _portrait_motions[side]
		var step_dt: float = delta
		var delay_rem: float = float(m.get("delay", 0.0))
		if delay_rem > 0.0:
			if step_dt <= delay_rem:
				m["delay"] = delay_rem - step_dt
				continue
			step_dt -= delay_rem
			m["delay"] = 0.0
		var el: float = float(m.get("elapsed", 0.0)) + step_dt
		var dur: float = maxf(0.05, float(m.get("duration", 0.2)))
		m["elapsed"] = el
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		var base_pos: Vector2 = _portrait_base_pos.get(side, pnode.position if pnode != null else Vector2.ZERO) as Vector2
		if el >= dur:
			if pnode != null:
				pnode.position = base_pos
			done_sides.append(side)
		elif pnode != null:
			var p: float = clampf(el / dur, 0.0, 1.0)
			var factor: float = sin(p * PI)
			pnode.position = base_pos + (m["offset"] as Vector2) * factor
	for side in done_sides:
		_portrait_motions.erase(side)
		_portrait_base_pos.erase(side)


func _reset_portrait_positions() -> void:
	for side_key in _portrait_base_pos.keys():
		var side: String = str(side_key)
		var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
		if pnode != null:
			pnode.position = _portrait_base_pos[side] as Vector2
	_portrait_base_pos.clear()


func _trigger_portrait_hero_glow(side: String, col: Color, dur_sec: float, strength: float = 1.35) -> void:
	if not _portrait_juice.has(side):
		return
	var pj: Dictionary = _portrait_juice[side]
	pj["rim_strength"] = maxf(float(pj.get("rim_strength", 0.0)), strength)
	pj["rim_duration"] = maxf(0.12, dur_sec)
	pj["rim_remaining"] = maxf(float(pj.get("rim_remaining", 0.0)), pj["rim_duration"])
	var mat: ShaderMaterial = pj.get("mat") as ShaderMaterial
	var node: Control = pj.get("node") as Control
	if is_instance_valid(mat):
		mat.set_shader_parameter("rim_color", col)
		mat.set_shader_parameter("rim_strength", pj["rim_strength"])
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	if is_instance_valid(node):
		node.visible = true


func _trigger_portrait_hit_flash(side: String, col: Color, flash_allowed: bool) -> void:
	if not _portrait_juice.has(side):
		return
	var pj: Dictionary = _portrait_juice[side]
	if flash_allowed:
		pj["flash_amount"] = 1.0
		pj["flash_duration"] = 0.24
		pj["flash_remaining"] = 0.24
	else:
		# Downgraded to calm steady rim highlight (reduced_motion or >3 flashes/s cap).
		pj["rim_strength"] = maxf(float(pj.get("rim_strength", 0.0)), 0.65)
		pj["rim_duration"] = 0.50
		pj["rim_remaining"] = maxf(float(pj.get("rim_remaining", 0.0)), 0.50)
	var mat: ShaderMaterial = pj.get("mat") as ShaderMaterial
	var node: Control = pj.get("node") as Control
	if is_instance_valid(mat):
		mat.set_shader_parameter("rim_color", col)
		mat.set_shader_parameter("rim_strength", float(pj.get("rim_strength", 0.0)))
		mat.set_shader_parameter("flash_amount", float(pj.get("flash_amount", 0.0)))
		mat.set_shader_parameter("reduced_motion", 1.0 if _effective_reduced_motion() else 0.0)
	if is_instance_valid(node):
		node.visible = true


func _step_portrait_juice(delta: float) -> void:
	for side_key in _portrait_juice.keys():
		var pj: Dictionary = _portrait_juice[side_key]
		var mat: ShaderMaterial = pj.get("mat") as ShaderMaterial
		var node: Control = pj.get("node") as Control
		var rim_rem: float = float(pj.get("rim_remaining", 0.0))
		var flash_rem: float = float(pj.get("flash_remaining", 0.0))
		if rim_rem <= 0.0 and flash_rem <= 0.0:
			continue
		if rim_rem > 0.0:
			rim_rem = maxf(0.0, rim_rem - delta)
			pj["rim_remaining"] = rim_rem
		if flash_rem > 0.0:
			flash_rem = maxf(0.0, flash_rem - delta)
			pj["flash_remaining"] = flash_rem
		var rim_cur: float = (
			float(pj.get("rim_strength", 0.0)) * clampf(rim_rem / maxf(0.05, float(pj.get("rim_duration", 0.3))), 0.0, 1.0)
			if rim_rem > 0.0
			else 0.0
		)
		var flash_cur: float = (
			float(pj.get("flash_amount", 0.0)) * clampf(flash_rem / maxf(0.05, float(pj.get("flash_duration", 0.24))), 0.0, 1.0)
			if flash_rem > 0.0
			else 0.0
		)
		if rim_rem <= 0.0:
			pj["rim_strength"] = 0.0
		if flash_rem <= 0.0:
			pj["flash_amount"] = 0.0
		if is_instance_valid(mat):
			mat.set_shader_parameter("rim_strength", rim_cur)
			mat.set_shader_parameter("flash_amount", flash_cur)
		if is_instance_valid(node):
			node.visible = rim_cur > 0.001 or flash_cur > 0.001


func _reset_portrait_juice() -> void:
	for side_key in _portrait_juice.keys():
		var pj: Dictionary = _portrait_juice[side_key]
		pj["rim_strength"] = 0.0
		pj["rim_remaining"] = 0.0
		pj["flash_amount"] = 0.0
		pj["flash_remaining"] = 0.0
		var raw_mat: Variant = pj.get("mat")
		var raw_node: Variant = pj.get("node")
		if is_instance_valid(raw_mat) and raw_mat is ShaderMaterial:
			var mat: ShaderMaterial = raw_mat as ShaderMaterial
			mat.set_shader_parameter("rim_strength", 0.0)
			mat.set_shader_parameter("flash_amount", 0.0)
		if is_instance_valid(raw_node) and raw_node is Control:
			(raw_node as Control).visible = false


func _trigger_shake(amplitude_px: float, duration_sec: float) -> void:
	var stage: Control = _anchor_control("vfx_stage")
	if stage != null and not _stage_base_captured:
		_stage_base_pos = stage.position
		_stage_base_captured = true
	_shake_amplitude = maxf(_shake_amplitude, clampf(amplitude_px, 0.0, 5.0))
	_shake_duration = maxf(0.10, duration_sec)
	_shake_remaining = maxf(_shake_remaining, _shake_duration)
	_shake_phase = 0.0
	_apply_shake_sample()


func _step_shake(delta: float) -> void:
	if _shake_remaining <= 0.0:
		return
	_shake_remaining = maxf(0.0, _shake_remaining - delta)
	_shake_phase += delta * 58.0
	if _shake_remaining <= 0.0:
		_reset_shake()
		return
	_apply_shake_sample()


func _apply_shake_sample() -> void:
	var decay: float = clampf(_shake_remaining / maxf(0.05, _shake_duration), 0.0, 1.0)
	var amp: float = _shake_amplitude * decay
	_shake_offset = Vector2(cos(_shake_phase) * amp, sin(_shake_phase * 1.37) * amp * 0.72)
	var stage: Control = _anchor_control("vfx_stage")
	if stage != null and _stage_base_captured:
		stage.position = _stage_base_pos + _shake_offset


func _reset_shake() -> void:
	_shake_remaining = 0.0
	_shake_duration = 0.0
	_shake_amplitude = 0.0
	_shake_phase = 0.0
	_shake_offset = Vector2.ZERO
	var stage: Control = _anchor_control("vfx_stage")
	if stage != null and _stage_base_captured:
		stage.position = _stage_base_pos
	_stage_base_captured = false


# ---------------------------------------------------------------------------
# Internal: Flash Budget, Speed Scaling, Coordinates & Procedural Fallback Masks
# ---------------------------------------------------------------------------

func _effective_reduced_motion() -> bool:
	return _reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1


func _speed_scale() -> float:
	if _speed > 2.75:
		return 0.35
	if _speed > 1.25:
		return 0.55
	return 1.0


func _scale_beat_ms(raw_ms: int) -> int:
	return maxi(MIN_BEAT_MS, int(round(float(maxi(0, raw_ms)) * _speed_scale())))


func _scale_delay_ms(raw_delay_ms: int) -> int:
	return maxi(0, int(round(float(maxi(0, raw_delay_ms)) * _speed_scale())))


func _prune_flash_window(now_ms: int) -> void:
	var kept: Array[int] = []
	for ts in _flash_timestamps_ms:
		if now_ms >= ts and (now_ms - ts) < FLASH_WINDOW_MS:
			kept.append(ts)
	_flash_timestamps_ms = kept


func _try_consume_flash_slot() -> bool:
	if _effective_reduced_motion():
		_last_flash_downgraded = true
		return false
	_prune_flash_window(_flash_clock_ms)
	if _flash_timestamps_ms.size() >= MAX_FLASHES_PER_SEC:
		_last_flash_downgraded = true
		return false
	_flash_timestamps_ms.append(_flash_clock_ms)
	_last_flash_downgraded = false
	return true


func _anchor_control(key: String) -> Control:
	if not _anchors.has(key):
		return null
	var v: Variant = _anchors[key]
	if is_instance_valid(v) and v is Control:
		return v as Control
	return null


func _stage_size() -> Vector2:
	var stage: Control = _anchor_control("vfx_stage")
	if stage != null and stage.size.x > 1.0 and stage.size.y > 1.0:
		return stage.size
	return Vector2(1200.0, 360.0)


func _portrait_local_center(side: String) -> Vector2:
	var stage: Control = _anchor_control("vfx_stage")
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	var sz: Vector2 = _stage_size()
	if stage != null and pnode != null and stage.is_inside_tree() and pnode.is_inside_tree():
		var gr: Rect2 = pnode.get_global_rect()
		if gr.size.x > 1.0 and gr.size.y > 1.0:
			return stage.get_global_transform().affine_inverse() * gr.get_center()
	return Vector2(sz.x * 0.14, sz.y * 0.5) if side == "A" else Vector2(sz.x * 0.86, sz.y * 0.5)


func _portrait_scale_ratio(side: String) -> float:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode != null and pnode.size.x > 1.0:
		return clampf(pnode.size.x / 200.0, 0.65, 1.25)
	return 1.0


## Inner-edge impact target for ward-absorbed hits (+/-55 px facing Clash Stage @1080p) so strikes
## meet the reactive deflection mandala cleanly without obscuring the portrait face.
func _ward_barrier_local_center(side: String) -> Vector2:
	var p_pt: Vector2 = _portrait_local_center(side)
	var inward: float = 1.0 if side == "A" else -1.0
	return p_pt + Vector2(inward * 55.0 * _portrait_scale_ratio(side), 0.0)


## Reactive Ward Mandala seal & shatter center (+/-75 px facing Clash Stage @1080p) right beside
## the portrait's Clash-Stage border.
func _ward_deflect_local_center(side: String) -> Vector2:
	var p_pt: Vector2 = _portrait_local_center(side)
	var inward: float = 1.0 if side == "A" else -1.0
	return p_pt + Vector2(inward * 75.0 * _portrait_scale_ratio(side), 0.0)


func _portrait_global_center(side: String) -> Vector2:
	var pnode: Control = _anchor_control("portrait_a" if side == "A" else "portrait_b")
	if pnode != null and pnode.is_inside_tree():
		var gr: Rect2 = pnode.get_global_rect()
		if gr.size.x > 1.0 and gr.size.y > 1.0:
			return gr.get_center()
	return _portrait_local_center(side)


func _origin_point_for_archetype(archetype: String, caster_side: String) -> Vector2:
	if archetype == "spirit_beast_swoop" or archetype == "insect_swarm_cloud":
		var stage: Control = _anchor_control("vfx_stage")
		var sk: Control = _anchor_control("sidekick_a" if caster_side == "A" else "sidekick_b")
		if stage != null and sk != null and sk.visible and stage.is_inside_tree() and sk.is_inside_tree():
			var gr: Rect2 = sk.get_global_rect()
			if gr.size.x > 1.0 and gr.size.y > 1.0:
				return stage.get_global_transform().affine_inverse() * gr.get_center()
		var fallback_pt: Vector2 = _portrait_local_center(caster_side)
		return fallback_pt + Vector2(54.0 if caster_side == "A" else -54.0, 48.0)
	return _portrait_local_center(caster_side)


func _resolve_mask_texture(mask_key: String, kind: String) -> Texture2D:
	var clean: String = mask_key.strip_edges()
	var cache_key: String = clean if clean != "" else ("__proc_" + kind)
	if _mask_cache.has(cache_key):
		return _mask_cache[cache_key] as Texture2D

	var candidates: Array[String] = []
	if clean.begins_with("res://"):
		candidates.append(clean)
	elif clean != "":
		if clean.ends_with(".webp") or clean.ends_with(".png"):
			candidates.append("res://assets/vfx/masks/base/" + clean)
			candidates.append("res://assets/vfx/masks/" + clean)
		else:
			candidates.append("res://assets/vfx/masks/base/" + clean + ".webp")
			candidates.append("res://assets/vfx/masks/" + clean + ".webp")
			candidates.append("res://assets/vfx/masks/base/" + clean + ".png")
			candidates.append("res://assets/vfx/masks/" + clean + ".png")

	for path in candidates:
		if ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path)
			if loaded is Texture2D:
				_mask_cache[cache_key] = loaded
				return loaded as Texture2D
		elif FileAccess.file_exists(path):
			var abs_p: String = ProjectSettings.globalize_path(path)
			if abs_p != "":
				var img := Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					if not img.has_mipmaps():
						img.generate_mipmaps()
					var disk_tex := ImageTexture.create_from_image(img)
					_mask_cache[cache_key] = disk_tex
					return disk_tex

	var proc_kind: String = _classify_procedural_kind(clean, kind)
	if not _procedural_cache.has(proc_kind):
		_procedural_cache[proc_kind] = _build_procedural_mask(proc_kind)
	var tex: Texture2D = _procedural_cache[proc_kind] as Texture2D
	_mask_cache[cache_key] = tex
	return tex


func _classify_procedural_kind(mask_key: String, kind: String) -> String:
	var k: String = (mask_key + " " + kind).to_lower()
	if kind == "domain_wash" or k.contains("domain"):
		return "domain"
	if kind == "ward" or k.contains("ward") or k.contains("mandala"):
		return "ward"
	if kind == "cast_sigil" or k.contains("sigil") or k.contains("bagua") or k.contains("talisman") or k.contains("array"):
		return "sigil"
	if k.contains("lightning") or k.contains("thunder") or k.contains("bolt") or k.contains("spear") or k.contains("lance"):
		return "bolt"
	if k.contains("lotus") or k.contains("vine") or k.contains("ripple") or k.contains("bell") or k.contains("afterglow"):
		return "bloom"
	if kind == "qi_spark" or k.contains("spark") or k.contains("swarm") or k.contains("star"):
		return "spark"
	return "slash"


func _build_procedural_mask(proc_kind: String) -> ImageTexture:
	var w: int = 128 if proc_kind == "domain" else 64
	var h: int = 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fw: float = float(w)
	var fh: float = float(h)

	for y in h:
		var v: float = (float(y) + 0.5) / fh
		for x in w:
			var u: float = (float(x) + 0.5) / fw
			var dx: float = u - 0.5
			var dy: float = v - 0.5
			var r: float = sqrt(dx * dx + dy * dy)
			var lum: float = 0.0

			match proc_kind:
				"domain":
					var wave1: float = 0.5 + 0.5 * sin(u * TAU * 2.0 + sin(v * PI * 3.0) * 1.1)
					var wave2: float = 0.5 + 0.5 * cos(u * TAU * 3.5 - v * PI * 2.0)
					var edge_fade: float = sin(u * PI) * sin(v * PI)
					lum = clampf((wave1 * 0.6 + wave2 * 0.4) * pow(edge_fade, 0.55), 0.0, 1.0)
				"ward":
					var ring_o: float = exp(-pow((r - 0.43) / 0.032, 2.0))
					var ring_i: float = exp(-pow((r - 0.36) / 0.022, 2.0))
					var ang: float = atan2(dy, dx)
					var spokes: float = pow(maxf(0.0, cos(ang * 8.0)), 10.0) * (1.0 if r > 0.34 and r < 0.45 else 0.0)
					lum = clampf(ring_o + ring_i * 0.8 + spokes * 0.65, 0.0, 1.0)
				"sigil":
					var outer: float = exp(-pow((r - 0.38) / 0.030, 2.0))
					var inner: float = exp(-pow((r - 0.22) / 0.026, 2.0))
					var ang_s: float = atan2(dy, dx)
					var star: float = pow(maxf(0.0, cos(ang_s * 6.0)), 6.0) * exp(-pow(r / 0.36, 2.0))
					lum = clampf(outer + inner * 0.85 + star * 0.8, 0.0, 1.0)
				"bolt":
					var zig: float = sin(v * PI * 5.0) * 0.06
					var core_b: float = exp(-pow((dx - zig) / 0.065, 2.0))
					var tip_fade: float = sin(v * PI)
					lum = clampf(core_b * pow(maxf(0.0, tip_fade), 0.4), 0.0, 1.0)
				"bloom":
					var ang_b: float = atan2(dy, dx)
					var petals: float = 0.65 + 0.35 * cos(ang_b * 6.0)
					var body: float = clampf(1.0 - r / (0.44 * petals), 0.0, 1.0)
					var ring_b: float = exp(-pow((r - 0.34) / 0.045, 2.0)) * 0.65
					lum = clampf(body * body + ring_b, 0.0, 1.0)
				"spark":
					var orb: float = exp(-pow(r / 0.16, 2.0))
					var cross: float = exp(-pow(absf(dx) / 0.035, 2.0)) * exp(-pow(absf(dy) / 0.38, 2.0)) \
							+ exp(-pow(absf(dy) / 0.035, 2.0)) * exp(-pow(absf(dx) / 0.38, 2.0))
					lum = clampf(orb + cross * 0.75, 0.0, 1.0)
				_:
					# Curved calligraphy crescent slash mask.
					var arc_y: float = -0.18 * (1.0 - 4.0 * dx * dx)
					var dist_arc: float = absf(dy - arc_y)
					var taper: float = clampf(1.0 - absf(dx) * 2.15, 0.0, 1.0)
					lum = clampf(exp(-pow(dist_arc / maxf(0.025, 0.095 * taper), 2.0)) * taper, 0.0, 1.0)

			img.set_pixel(x, y, Color(lum, lum, lum, 1.0))

	return ImageTexture.create_from_image(img)


func _apply_hue_shift(col: Color, shift_deg: float) -> Color:
	if is_zero_approx(shift_deg):
		return col
	var scale: float = 0.35 if _colourblind else 1.0
	var h: float = fposmod(col.h + (shift_deg * scale) / 360.0, 1.0)
	return Color.from_hsv(h, col.s, col.v, col.a)


static func _norm_side(side: String, fallback: String = "A") -> String:
	var s: String = side.strip_edges().to_upper()
	if s == "A" or s == "B":
		return s
	return fallback


static func _ease_out_cubic(t: float) -> float:
	var inv: float = 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - inv * inv * inv


static func _ease_in_out_quad(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return 2.0 * c * c if c < 0.5 else 1.0 - pow(-2.0 * c + 2.0, 2.0) * 0.5


static func _fade_envelope(p: float, fade_in_end: float, fade_out_start: float) -> float:
	if p < fade_in_end:
		return clampf(p / maxf(0.001, fade_in_end), 0.0, 1.0)
	if p > fade_out_start:
		return clampf(1.0 - (p - fade_out_start) / maxf(0.001, 1.0 - fade_out_start), 0.0, 1.0)
	return 1.0


static func _free_entry_nodes(entries: Array[Dictionary]) -> void:
	for item in entries:
		_detach_and_free(item.get("node"))


static func _detach_and_free(node_v: Variant) -> void:
	if not is_instance_valid(node_v) or not (node_v is Node):
		return
	var node: Node = node_v as Node
	var parent: Node = node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()
