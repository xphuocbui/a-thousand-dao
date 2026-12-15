class_name NonCombatVfxFx
extends RefCounted
## Reusable non-combat Xianxia VFX overlay helper for Realm Breakthroughs, Heavenly Tribulation
## spectacles, Cave Abode spirit-arrays, and Crafting/Alchemy/Refining/Talisman rituals.
##
## Every spawned overlay enforces:
## - [constant Control.MOUSE_FILTER_IGNORE] (never blocks player input or automated UI tests),
## - strict [code]reduced_motion[/code] support (calm static glow / muted fade, zero strobe),
## - zero per-frame node allocations in [method Node._process],
## - deterministic cleanup via [method cleanup_vfx_in] leaving 0 orphan nodes on teardown.

const SHADER_STORM_SKY_PATH := "res://src/ui/fight/shaders/duel_scroll_backdrop.gdshader"
const SHADER_DAO_ARRAY_PATH := "res://src/ui/fight/shaders/vfx_dao_array.gdshader"
const SHADER_FLIPBOOK_ADD_PATH := "res://src/ui/fight/shaders/vfx_flipbook_add.gdshader"
const SHADER_INK_RING_PATH := "res://src/ui/fight/shaders/vfx_ink_ring.gdshader"
const SHADER_IMPACT_BLOOM_PATH := "res://src/ui/fight/shaders/vfx_impact_bloom.gdshader"
const SHADER_AURA_COLUMN_PATH := "res://src/ui/fight/shaders/vfx_aura_column.gdshader"

const TEX_LOTUS_BLOOM := "res://assets/vfx/flipbooks/heal_lotus_bloom.webp"
const TEX_JADE_RAIN := "res://assets/vfx/flipbooks/heal_jade_rain.webp"
const TEX_GOLDEN_FURNACE := "res://assets/vfx/flipbooks/heal_golden_furnace.webp"
const TEX_TALISMAN_DETONATE := "res://assets/vfx/flipbooks/imp_talisman_detonate.webp"
const TEX_CINNABAR_SEAL := "res://assets/vfx/flipbooks/imp_cinnabar_seal.webp"
const TEX_HEAVEN_SHATTER := "res://assets/vfx/flipbooks/imp_ko_heaven_shatter.webp"
const TEX_THUNDER_CLOUD := "res://assets/vfx/flipbooks/imp_thunder_cloud.webp"

const META_VFX_TAG := &"non_combat_vfx"
const META_VFX_KIND := &"vfx_kind"
const META_VFX_TWEEN := &"vfx_tween"
const META_REDUCED_MOTION := &"reduced_motion"
const META_MUTED := &"muted"
const META_TIER_LEVEL := &"tier_level"
const META_ARRAY_TINT := &"array_tint"

const NAME_STORM_SKY := "NonCombatVfxStormSky"
const NAME_LIGHTNING_FLASH := "NonCombatVfxLightningFlash"
const NAME_SPIRIT_ARRAY := "NonCombatVfxSpiritArray"
const NAME_AUCTION_WIN := "NonCombatVfxAuctionWin"
const NAME_WAY_UNLOCK := "NonCombatVfxWayUnlock"
const NAME_SECT_RANK_UP := "NonCombatVfxSectRankUp"
const NAME_DAO_COMPANION_BOND := "NonCombatVfxDaoCompanionBond"
const NAME_SAMSARA_BACKDROP := "NonCombatVfxSamsaraBackdrop"
const NAME_DESTINY_PERK := "NonCombatVfxDestinyPerk"
const NAME_DAO_DO_ALLOCATE := "NonCombatVfxDaoDoAllocate"
const NAME_FIELD_HARVEST := "NonCombatVfxFieldHarvest"
const NAME_BEAST_HATCH := "NonCombatVfxBeastHatch"
const NAME_MINOR_STAGE_UP := "NonCombatVfxMinorStageUp"
const NAME_SECT_HEAD_ACCESSION := "NonCombatVfxSectHeadAccession"
const NAME_FORMAL_ADOPTION := "NonCombatVfxFormalAdoption"
const NAME_SUBTREE_RESPEC := "NonCombatVfxSubtreeRespec"
const NAME_DIVINE_RIPPLE := "NonCombatVfxDivineRipple"

const DIVINE_RIPPLE_MIN_GAP_MS: int = 500
const DIVINE_RIPPLE_WINDOW_MS: int = 1000
const DIVINE_RIPPLE_MAX_PER_SEC: int = 2
const DIVINE_RIPPLE_GOLD := Color("#C9A25A")

static var _shader_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _divine_ripple_timestamps_ms: Array[int] = []


## Lightweight zero-allocation custom-drawn rising spark mote burst (10–14 pre-allocated sparks).
class _SparkBurstCanvas:
	extends Control

	var accent_color: Color = Color(0.95, 0.78, 0.30, 1.0)
	var center_norm: Vector2 = Vector2(0.5, 0.45)
	var reduced_motion: bool = false
	var burst_progress: float = 0.0:
		set(v):
			burst_progress = clampf(v, 0.0, 1.0)
			queue_redraw()

	var _count: int = 12
	var _angles: PackedFloat32Array = PackedFloat32Array()
	var _radii: PackedFloat32Array = PackedFloat32Array()
	var _rise: PackedFloat32Array = PackedFloat32Array()
	var _sizes: PackedFloat32Array = PackedFloat32Array()
	var _phases: PackedFloat32Array = PackedFloat32Array()

	## Initializes deterministic pre-allocated spark trajectories without touching global RNG.
	func configure(count: int, col: Color, center: Vector2, rm: bool, seed_val: float) -> void:
		_count = clampi(count, 10, 14)
		accent_color = col
		center_norm = center
		reduced_motion = rm
		_angles.resize(_count)
		_radii.resize(_count)
		_rise.resize(_count)
		_sizes.resize(_count)
		_phases.resize(_count)
		for i in _count:
			var fi: float = float(i)
			var h1: float = fposmod(sin((fi + 1.0) * 12.9898 + seed_val * 78.233) * 43758.5453, 1.0)
			var h2: float = fposmod(sin((fi + 3.7) * 39.3468 + seed_val * 11.135) * 24634.6345, 1.0)
			_angles[i] = (TAU * fi / float(_count)) + (h1 - 0.5) * 0.34
			_radii[i] = 0.14 + h1 * 0.24
			_rise[i] = 0.14 + h2 * 0.20
			_sizes[i] = 2.4 + h2 * 3.0
			_phases[i] = h1 * 0.18
		queue_redraw()

	func _draw() -> void:
		var sz: Vector2 = size
		if sz.x <= 2.0 or sz.y <= 2.0 or _count <= 0:
			return
		var min_dim: float = minf(sz.x, sz.y)
		var origin := Vector2(
			clampf(sz.x * center_norm.x, 12.0, sz.x - 12.0),
			clampf(sz.y * center_norm.y, 12.0, sz.y - 12.0)
		)
		var core_col := accent_color.lightened(0.65)
		for i in _count:
			var local_t: float = clampf((burst_progress - _phases[i]) / maxf(0.15, 1.0 - _phases[i]), 0.0, 1.0)
			var env: float
			var p: Vector2
			if reduced_motion:
				env = (1.0 - burst_progress) * 0.48
				var r_static: float = _radii[i] * min_dim * 0.62
				p = origin + Vector2(cos(_angles[i]), sin(_angles[i])) * r_static
			else:
				var fade_in: float = smoothstep(0.0, 0.14, local_t)
				var fade_out: float = 1.0 - smoothstep(0.56, 1.0, local_t)
				env = fade_in * fade_out
				var ease_out: float = 1.0 - pow(1.0 - local_t, 2.2)
				var rad: float = _radii[i] * min_dim * ease_out
				var lift: float = _rise[i] * min_dim * pow(local_t, 1.15)
				p = origin + Vector2(cos(_angles[i]) * rad, sin(_angles[i]) * rad * 0.72 - lift)
			if env <= 0.01:
				continue
			if p.x < 4.0 or p.x > sz.x - 4.0 or p.y < 4.0 or p.y > sz.y - 4.0:
				continue
			var r_px: float = _sizes[i] * (0.85 + 0.35 * (1.0 - local_t))
			draw_circle(p, r_px * 2.1, Color(accent_color.r, accent_color.g, accent_color.b, env * 0.28))
			draw_circle(p, r_px, Color(core_col.r, core_col.g, core_col.b, env * 0.88))


## Lightweight zero-allocation persistent rising spirit-vein mote field (<= 14 motes) for Cave Abode arrays.
class _SpiritMoteField:
	extends Control

	const MAX_MOTES := 14

	var mote_color: Color = Color(0.42, 0.86, 0.66, 1.0)
	var mote_count: int = 10
	var reduced_motion: bool = false

	var _elapsed: float = 0.0
	var _x_norm: PackedFloat32Array = PackedFloat32Array()
	var _y_seed: PackedFloat32Array = PackedFloat32Array()
	var _speed: PackedFloat32Array = PackedFloat32Array()
	var _sway: PackedFloat32Array = PackedFloat32Array()
	var _rad: PackedFloat32Array = PackedFloat32Array()
	var _alpha: PackedFloat32Array = PackedFloat32Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		_x_norm.resize(MAX_MOTES)
		_y_seed.resize(MAX_MOTES)
		_speed.resize(MAX_MOTES)
		_sway.resize(MAX_MOTES)
		_rad.resize(MAX_MOTES)
		_alpha.resize(MAX_MOTES)
		for i in MAX_MOTES:
			var fi: float = float(i)
			var h1: float = fposmod(sin((fi + 1.3) * 19.19 + 4.7) * 43758.5453, 1.0)
			var h2: float = fposmod(sin((fi + 2.9) * 31.73 + 9.2) * 24634.6345, 1.0)
			_x_norm[i] = 0.08 + ((fi + 0.35 + h1 * 0.3) / float(MAX_MOTES)) * 0.84
			_y_seed[i] = h2
			_speed[i] = 0.055 + h1 * 0.065
			_sway[i] = 0.012 + h2 * 0.016
			_rad[i] = 1.6 + h1 * 1.8
			_alpha[i] = 0.30 + h2 * 0.28

	## Updates spirit-vein mote tint, active count (capped at 14), and reduced-motion state.
	func configure(col: Color, count: int, rm: bool) -> void:
		mote_color = col
		mote_count = clampi(count, 4, MAX_MOTES)
		reduced_motion = rm
		set_process(not rm)
		queue_redraw()

	func _process(delta: float) -> void:
		if reduced_motion or not visible:
			return
		_elapsed += delta
		queue_redraw()

	func _draw() -> void:
		var sz: Vector2 = size
		if sz.x <= 2.0 or sz.y <= 2.0:
			return
		var core_col := mote_color.lightened(0.58)
		for i in mote_count:
			var y_frac: float = (
				_y_seed[i]
				if reduced_motion
				else fposmod(_y_seed[i] - _elapsed * _speed[i], 1.0)
			)
			var x_off: float = 0.0 if reduced_motion else sin(_elapsed * 1.15 + float(i) * 1.7) * _sway[i]
			var px: float = clampf((_x_norm[i] + x_off) * sz.x, 6.0, sz.x - 6.0)
			var py: float = clampf((0.12 + y_frac * 0.78) * sz.y, 6.0, sz.y - 6.0)
			var edge_env: float = smoothstep(0.0, 0.16, y_frac) * (1.0 - smoothstep(0.84, 1.0, y_frac))
			var twinkle: float = (
				0.78
				if reduced_motion
				else (0.68 + 0.32 * sin(_elapsed * 2.1 + float(i) * 2.3))
			)
			var a: float = _alpha[i] * edge_env * twinkle * (0.65 if reduced_motion else 1.0)
			if a <= 0.01:
				continue
			var pos := Vector2(px, py)
			var r_px: float = _rad[i]
			draw_circle(pos, r_px * 2.4, Color(mote_color.r, mote_color.g, mote_color.b, a * 0.32))
			draw_circle(pos, r_px, Color(core_col.r, core_col.g, core_col.b, a * 0.92))


static func _load_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		return _shader_cache[path] as Shader
	if not ResourceLoader.exists(path):
		return null
	var sh: Shader = load(path) as Shader
	_shader_cache[path] = sh
	return sh


static func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	_tex_cache[path] = tex
	return tex


static func _resolve_overlay_parent(host: Control) -> Control:
	if host == null or not is_instance_valid(host):
		return null
	if host is GameWindow:
		var wb: Node = host.get_node_or_null("WorkbenchRoot")
		if wb is Control and is_instance_valid(wb) and (wb as Control).visible:
			return wb as Control
		var twb: Node = host.get_node_or_null("TalismanWorkbenchRoot")
		if twb is Control and is_instance_valid(twb) and (twb as Control).visible:
			return twb as Control
		var gw := host as GameWindow
		if gw.scroll != null and is_instance_valid(gw.scroll):
			var wrap: Node = gw.scroll.get_parent()
			if wrap is MarginContainer and is_instance_valid(wrap) and gw.body_area().visible:
				return wrap as Control
	return host


static func _fit_square_child(overlay: Control, child: Control, center_norm: Vector2, size_ratio: float) -> void:
	if not is_instance_valid(overlay) or not is_instance_valid(child):
		return
	var sz: Vector2 = overlay.size
	if sz.x < 48.0 or sz.y < 48.0:
		child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	var min_side: float = minf(sz.x, sz.y)
	var side: float = clampf(min_side * size_ratio, 48.0, min_side)
	var half: float = side * 0.5
	var cx: float = clampf(sz.x * clampf(center_norm.x, 0.1, 0.9), half, sz.x - half)
	var cy: float = clampf(sz.y * clampf(center_norm.y, 0.1, 0.9), half, sz.y - half)
	child.anchor_left = (cx - half) / sz.x
	child.anchor_right = (cx + half) / sz.x
	child.anchor_top = (cy - half) / sz.y
	child.anchor_bottom = (cy + half) / sz.y
	child.offset_left = 0.0
	child.offset_right = 0.0
	child.offset_top = 0.0
	child.offset_bottom = 0.0


static func _fit_square_by_id(overlay_id: int, child_id: int, center_norm: Vector2, size_ratio: float) -> void:
	var overlay_obj: Object = instance_from_id(overlay_id)
	var child_obj: Object = instance_from_id(child_id)
	if overlay_obj is Control and child_obj is Control:
		_fit_square_child(overlay_obj as Control, child_obj as Control, center_norm, size_ratio)


static func _fit_square_pairs_by_id(overlay_id: int, pairs: Array, center_norm: Vector2) -> void:
	var overlay_obj: Object = instance_from_id(overlay_id)
	if not (overlay_obj is Control):
		return
	var overlay := overlay_obj as Control
	for pair in pairs:
		var child_obj: Object = instance_from_id(int(pair[0]))
		if child_obj is Control:
			_fit_square_child(overlay, child_obj as Control, center_norm, float(pair[1]))


static func _seed_from_tag(tag: String, accent: Color) -> float:
	var h: int = tag.hash()
	return fposmod(absf(float(h % 97)) + accent.r * 13.0 + accent.g * 7.0 + accent.b * 5.0, 95.0) + 1.0


static func _kill_node_tween(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n.has_meta(META_VFX_TWEEN):
		var tw_v: Variant = n.get_meta(META_VFX_TWEEN)
		if tw_v is Tween and (tw_v as Tween).is_valid():
			(tw_v as Tween).kill()
		n.remove_meta(META_VFX_TWEEN)


static func _free_vfx_node(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	_kill_node_tween(n)
	n.set_process(false)
	for ch in n.get_children():
		ch.set_process(false)
	if n.is_queued_for_deletion():
		return
	var p: Node = n.get_parent()
	if p != null:
		p.remove_child(n)
	if is_instance_valid(n):
		n.free()


## Spawns a fire-and-forget additive radial celebration burst over [param host] at normalized position
## [param center_norm] tinted with [param accent] and optional 4x4 additive flipbook [param flipbook_path].
## Automatically fades and frees itself (~1.05 s normal; 0.35 s calm static glow under [param reduced_motion]).
static func play_radial_celebration(
	host: Control,
	center_norm: Vector2,
	accent: Color,
	flipbook_path: String = "",
	reduced_motion: bool = false,
	tag: String = "NonCombatVfxBurst",
	include_aura_column: bool = false
) -> Control:
	var parent: Control = _resolve_overlay_parent(host)
	if parent == null:
		return null
	var node_name: String = tag if tag.begins_with("NonCombatVfx") else ("NonCombatVfx" + tag)
	var existing: Node = parent.get_node_or_null(node_name)
	if existing != null:
		_free_vfx_node(existing)

	var overlay := Control.new()
	overlay.name = node_name
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.clip_contents = true
	overlay.z_index = 25
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_meta(META_VFX_TAG, true)
	overlay.set_meta(META_VFX_KIND, "radial_celebration")
	overlay.set_meta(META_REDUCED_MOTION, reduced_motion)
	parent.add_child(overlay)

	var seed_val: float = _seed_from_tag(node_name, accent)
	var core_gold := Color(0.99, 0.94, 0.80, 1.0)
	var square_targets: Array[Array] = []

	# Optional warm rising calligraphy aura wash (used for Major Realm Breakthroughs)
	var aura_mat: ShaderMaterial = null
	if include_aura_column:
		var aura_sh: Shader = _load_shader(SHADER_AURA_COLUMN_PATH)
		if aura_sh != null:
			var aura := ColorRect.new()
			aura.name = "AuraGlow"
			aura.mouse_filter = Control.MOUSE_FILTER_IGNORE
			aura.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			aura_mat = ShaderMaterial.new()
			aura_mat.shader = aura_sh
			aura_mat.set_shader_parameter("progress", 0.45 if reduced_motion else 0.0)
			aura_mat.set_shader_parameter("opacity", 0.22 if reduced_motion else 0.44)
			aura_mat.set_shader_parameter("mode", 0.0)
			aura_mat.set_shader_parameter("seed", seed_val)
			aura_mat.set_shader_parameter("reduced_motion", 1.0 if reduced_motion else 0.0)
			aura_mat.set_shader_parameter("intensity", 0.85)
			aura_mat.set_shader_parameter("ink_color", accent.darkened(0.65))
			aura_mat.set_shader_parameter("mid_color", accent)
			aura_mat.set_shader_parameter("core_color", core_gold)
			aura.material = aura_mat
			overlay.add_child(aura)

	# 1. Soft calligraphy radial glow bloom (vfx_impact_bloom.gdshader)
	var bloom_mat: ShaderMaterial = null
	var bloom_sh: Shader = _load_shader(SHADER_IMPACT_BLOOM_PATH)
	if bloom_sh != null:
		var bloom := ColorRect.new()
		bloom.name = "RadialBloom"
		bloom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bloom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bloom_mat = ShaderMaterial.new()
		bloom_mat.shader = bloom_sh
		bloom_mat.set_shader_parameter("progress", 0.42 if reduced_motion else 0.0)
		bloom_mat.set_shader_parameter("opacity", 0.30 if reduced_motion else 0.68)
		bloom_mat.set_shader_parameter("mode", 0.0)
		bloom_mat.set_shader_parameter("seed", seed_val)
		bloom_mat.set_shader_parameter("reduced_motion", 1.0 if reduced_motion else 0.0)
		bloom_mat.set_shader_parameter("mid_color", accent)
		bloom_mat.set_shader_parameter("core_color", accent.lightened(0.55))
		bloom.material = bloom_mat
		overlay.add_child(bloom)
		square_targets.append([bloom, 0.78])

	# 2. Golden / tinted Dao-lotus shockwave ring (vfx_ink_ring.gdshader)
	var ring_mat: ShaderMaterial = null
	var ring_sh: Shader = _load_shader(SHADER_INK_RING_PATH)
	if ring_sh != null:
		var ring := ColorRect.new()
		ring.name = "InkRing"
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ring_mat = ShaderMaterial.new()
		ring_mat.shader = ring_sh
		ring_mat.set_shader_parameter("progress", 0.42 if reduced_motion else 0.0)
		ring_mat.set_shader_parameter("opacity", 0.34 if reduced_motion else 0.84)
		ring_mat.set_shader_parameter("reduced_motion", 1.0 if reduced_motion else 0.0)
		ring_mat.set_shader_parameter("ring_color", accent)
		ring_mat.set_shader_parameter("core_color", core_gold)
		ring_mat.set_shader_parameter("ring_count", 1.0 if reduced_motion else 2.0)
		ring_mat.set_shader_parameter("ring_thickness", 0.068)
		ring_mat.set_shader_parameter("seed", seed_val)
		ring.material = ring_mat
		overlay.add_child(ring)
		square_targets.append([ring, 0.72])

	# 3. Optional 4x4 additive flipbook (skipped under reduced_motion to avoid frame-strobe)
	var flip_mat: ShaderMaterial = null
	if not reduced_motion and flipbook_path != "":
		var flip_tex: Texture2D = _load_texture(flipbook_path)
		var flip_sh: Shader = _load_shader(SHADER_FLIPBOOK_ADD_PATH)
		if flip_tex != null and flip_sh != null:
			var flip := TextureRect.new()
			flip.name = "FlipbookBurst"
			flip.texture = flip_tex
			flip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			flip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			flip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			flip_mat = ShaderMaterial.new()
			flip_mat.shader = flip_sh
			flip_mat.set_shader_parameter("cols", 4)
			flip_mat.set_shader_parameter("rows", 4)
			flip_mat.set_shader_parameter("progress", 0.0)
			flip_mat.set_shader_parameter("black_key", 1.0)
			flip_mat.set_shader_parameter("edge_vignette", 1.0)
			flip_mat.set_shader_parameter("tint_color", accent.lightened(0.22))
			flip_mat.set_shader_parameter("opacity", 0.78)
			flip.material = flip_mat
			overlay.add_child(flip)
			square_targets.append([flip, 0.68])

	# 4. 12 pre-allocated rising spark motes on a lightweight custom _draw() canvas
	var sparks := _SparkBurstCanvas.new()
	sparks.name = "SparkMotes"
	sparks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sparks.clip_contents = true
	sparks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sparks.configure(12, accent, center_norm, reduced_motion, seed_val)
	overlay.add_child(sparks)

	var pair_ids: Array = []
	for pair in square_targets:
		pair_ids.append([(pair[0] as Control).get_instance_id(), float(pair[1])])
	var fit_all: Callable = NonCombatVfxFx._fit_square_pairs_by_id.bind(
		overlay.get_instance_id(), pair_ids, center_norm
	)
	fit_all.call()
	overlay.resized.connect(fit_all)

	if overlay.is_inside_tree():
		var tw: Tween = overlay.create_tween()
		overlay.set_meta(META_VFX_TWEEN, tw)
		if reduced_motion:
			overlay.modulate.a = 0.62
			tw.set_parallel(true)
			tw.tween_property(overlay, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(sparks, "burst_progress", 1.0, 0.35)
			tw.chain().tween_callback(overlay.queue_free)
		else:
			tw.set_parallel(true)
			if aura_mat != null:
				tw.tween_property(aura_mat, "shader_parameter/progress", 1.0, 1.15).set_trans(Tween.TRANS_SINE).set_ease(
					Tween.EASE_OUT
				)
			if bloom_mat != null:
				tw.tween_property(bloom_mat, "shader_parameter/progress", 1.0, 0.88).set_trans(
					Tween.TRANS_QUAD
				).set_ease(Tween.EASE_OUT)
			if ring_mat != null:
				tw.tween_property(ring_mat, "shader_parameter/progress", 1.0, 1.02).set_trans(
					Tween.TRANS_CUBIC
				).set_ease(Tween.EASE_OUT)
			if flip_mat != null:
				tw.tween_property(flip_mat, "shader_parameter/progress", 1.0, 0.96).set_trans(Tween.TRANS_LINEAR)
			tw.tween_property(sparks, "burst_progress", 1.0, 1.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.chain().tween_callback(overlay.queue_free)
	return overlay


## Mounts or updates an animated Heavenly Tribulation storm-cloud [ColorRect] behind [param host] content
## (reusing [code]duel_scroll_backdrop.gdshader[/code] with [code]z_index = -1[/code] and [constant Control.MOUSE_FILTER_IGNORE]).
static func attach_storm_sky_backdrop(host: Control, reduced_motion: bool = false) -> ColorRect:
	var parent: Control = _resolve_overlay_parent(host)
	if parent == null:
		return null
	var existing: Node = parent.get_node_or_null(NAME_STORM_SKY)
	var sky: ColorRect
	if existing is ColorRect and is_instance_valid(existing):
		sky = existing as ColorRect
	else:
		sky = ColorRect.new()
		sky.name = NAME_STORM_SKY
		sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sky.z_index = -1
		sky.color = Color(0.06, 0.07, 0.12, 1.0)
		sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sky.set_meta(META_VFX_TAG, true)
		sky.set_meta(META_VFX_KIND, "storm_sky")
		var sh: Shader = _load_shader(SHADER_STORM_SKY_PATH)
		if sh != null:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			mat.set_shader_parameter("use_texture", false)
			mat.set_shader_parameter("is_tribulation", true)
			mat.set_shader_parameter("vignette_strength", 0.82)
			mat.set_shader_parameter("trib_primary_color", Color(0.62, 0.44, 0.94, 1.0))
			mat.set_shader_parameter("trib_shadow_color", Color(0.07, 0.05, 0.14, 1.0))
			sky.material = mat
		parent.add_child(sky)
		parent.move_child(sky, 0)
	sky.set_meta(META_REDUCED_MOTION, reduced_motion)
	if sky.material is ShaderMaterial:
		(sky.material as ShaderMaterial).set_shader_parameter("reduced_motion", reduced_motion)
	return sky


## Updates the storm-cloud sky accent colors on [param sky] created by [method attach_storm_sky_backdrop].
static func set_storm_sky_palette(
	sky: ColorRect, primary: Color, shadow: Color, reduced_motion: bool = false
) -> void:
	if sky == null or not is_instance_valid(sky):
		return
	sky.set_meta(META_REDUCED_MOTION, reduced_motion)
	if sky.material is ShaderMaterial:
		var mat := sky.material as ShaderMaterial
		mat.set_shader_parameter("trib_primary_color", primary)
		mat.set_shader_parameter("trib_shadow_color", shadow)
		mat.set_shader_parameter("reduced_motion", reduced_motion)


## Fires a dramatic single-pulse Heavenly Tribulation lightning flash tinted to [param tint] over [param host].
## Under [param reduced_motion], collapses to a muted low-contrast subtle wash with zero strobe.
static func trigger_lightning_flash(host: Control, tint: Color, reduced_motion: bool = false) -> Control:
	var parent: Control = _resolve_overlay_parent(host)
	if parent == null:
		return null
	var existing: Node = parent.get_node_or_null(NAME_LIGHTNING_FLASH)
	if existing != null:
		_free_vfx_node(existing)

	var flash := ColorRect.new()
	flash.name = NAME_LIGHTNING_FLASH
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.clip_contents = true
	flash.z_index = 22
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.set_meta(META_VFX_TAG, true)
	flash.set_meta(META_VFX_KIND, "lightning_flash")
	flash.set_meta(META_REDUCED_MOTION, reduced_motion)
	flash.set_meta(META_MUTED, reduced_motion)

	var peak_alpha: float = 0.08 if reduced_motion else 0.32
	flash.color = Color(tint.r, tint.g, tint.b, peak_alpha)
	if not reduced_motion:
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		flash.material = add_mat

	var thunder_mat: ShaderMaterial = null
	if not reduced_motion:
		var t_tex: Texture2D = _load_texture(TEX_THUNDER_CLOUD)
		var t_sh: Shader = _load_shader(SHADER_FLIPBOOK_ADD_PATH)
		if t_tex != null and t_sh != null:
			var t_rect := TextureRect.new()
			t_rect.name = "ThunderStreak"
			t_rect.texture = t_tex
			t_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			t_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			thunder_mat = ShaderMaterial.new()
			thunder_mat.shader = t_sh
			thunder_mat.set_shader_parameter("cols", 4)
			thunder_mat.set_shader_parameter("rows", 4)
			thunder_mat.set_shader_parameter("progress", 0.0)
			thunder_mat.set_shader_parameter("black_key", 1.0)
			thunder_mat.set_shader_parameter("edge_vignette", 1.0)
			thunder_mat.set_shader_parameter("tint_color", tint.lightened(0.35))
			thunder_mat.set_shader_parameter("opacity", 0.42)
			t_rect.material = thunder_mat
			flash.add_child(t_rect)

	parent.add_child(flash)

	if flash.is_inside_tree():
		var tw: Tween = flash.create_tween()
		flash.set_meta(META_VFX_TWEEN, tw)
		var dur: float = 0.24 if reduced_motion else 0.44
		tw.set_parallel(true)
		tw.tween_property(flash, "color:a", 0.0, dur).set_trans(
			Tween.TRANS_SINE if reduced_motion else Tween.TRANS_EXPO
		).set_ease(Tween.EASE_OUT)
		if thunder_mat != null:
			tw.tween_property(thunder_mat, "shader_parameter/progress", 1.0, dur)
		tw.chain().tween_callback(flash.queue_free)
	return flash


## Mounts or updates a persistent gentle rotating Daoist qi-array ring ([code]vfx_dao_array.gdshader[/code],
## low-glare additive opacity 0.18..0.34 scaled by [param tier_level]) plus a zero-allocation rising
## spirit-vein mote field (<= 14 motes) over [param host]. Static and frozen under [param reduced_motion].
static func attach_spirit_array_layer(
	host: Control, array_tint: Color, tier_level: int, reduced_motion: bool = false
) -> Control:
	var parent: Control = _resolve_overlay_parent(host)
	if parent == null:
		return null
	var clamped_tier: int = clampi(tier_level, 1, 5)
	var opacity: float = clampf(0.18 + 0.038 * float(clamped_tier - 1), 0.18, 0.34)
	var mote_n: int = clampi(6 + clamped_tier * 2, 6, 14)

	var existing: Node = parent.get_node_or_null(NAME_SPIRIT_ARRAY)
	var layer: Control
	var ring: ColorRect
	var motes: _SpiritMoteField
	if existing is Control and is_instance_valid(existing):
		layer = existing as Control
		ring = layer.get_node_or_null("DaoArrayRing") as ColorRect
		motes = layer.get_node_or_null("SpiritMotes") as _SpiritMoteField
	else:
		layer = Control.new()
		layer.name = NAME_SPIRIT_ARRAY
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.clip_contents = true
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.set_meta(META_VFX_TAG, true)
		layer.set_meta(META_VFX_KIND, "spirit_array")
		parent.add_child(layer)

		ring = ColorRect.new()
		ring.name = "DaoArrayRing"
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var sh: Shader = _load_shader(SHADER_DAO_ARRAY_PATH)
		if sh != null:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			mat.set_shader_parameter("progress", 0.45)
			mat.set_shader_parameter("spin_speed", 0.22)
			mat.set_shader_parameter("counter_spin", 0.85)
			mat.set_shader_parameter("inner_motif", 2.0)
			mat.set_shader_parameter("outer_band_style", 0.0)
			mat.set_shader_parameter("complexity", 0.78)
			mat.set_shader_parameter("sub_circles", 0.65)
			mat.set_shader_parameter("seed", 7.3)
			ring.material = mat
		layer.add_child(ring)

		motes = _SpiritMoteField.new()
		motes.name = "SpiritMotes"
		motes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(motes)

		var fit_ring: Callable = NonCombatVfxFx._fit_square_by_id.bind(
			layer.get_instance_id(), ring.get_instance_id(), Vector2(0.76, 0.50), 0.92
		)
		fit_ring.call()
		layer.resized.connect(fit_ring)

	layer.visible = true
	layer.set_meta(META_TIER_LEVEL, clamped_tier)
	layer.set_meta(META_ARRAY_TINT, array_tint)
	layer.set_meta(META_REDUCED_MOTION, reduced_motion)
	if ring != null and is_instance_valid(ring) and ring.material is ShaderMaterial:
		var rmat := ring.material as ShaderMaterial
		rmat.set_shader_parameter("opacity", opacity)
		rmat.set_shader_parameter("symmetry_n", clampf(5.0 + float(clamped_tier), 6.0, 10.0))
		rmat.set_shader_parameter("ring_count", clampf(2.0 + floorf(float(clamped_tier - 1) * 0.5), 2.0, 4.0))
		rmat.set_shader_parameter("primary_color", array_tint)
		rmat.set_shader_parameter("accent_color", array_tint.lightened(0.28))
		rmat.set_shader_parameter("core_color", Color(0.98, 0.95, 0.82, 1.0))
		rmat.set_shader_parameter("reduced_motion", 1.0 if reduced_motion else 0.0)
	if motes != null and is_instance_valid(motes):
		motes.configure(array_tint, mote_n, reduced_motion)
	return layer


## Cleanly kills active tweens and frees every tagged [code]NonCombatVfx*[/code] node inside [param host],
## guaranteeing 0 orphan nodes on [code]reset_session()[/code] / [code]_exit_tree()[/code].
static func cleanup_vfx_in(host: Node) -> void:
	if host == null or not is_instance_valid(host):
		return
	var roots: Array[Node] = []
	var stack: Array[Node] = []
	for ch in host.get_children():
		stack.append(ch)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or not is_instance_valid(cur):
			continue
		if bool(cur.get_meta(META_VFX_TAG, false)) or String(cur.name).begins_with("NonCombatVfx"):
			roots.append(cur)
			continue
		for ch in cur.get_children():
			stack.append(ch)
	for node in roots:
		_free_vfx_node(node)


# --- Major Life-Peak Milestone Celebrations (MP-27a / SJ-09) -----------------------------------


## Gold-brass radial burst + cinnabar seal stamp over the auction hammer card on player lot win.
static func play_auction_win_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.36)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.95, 0.78, 0.30, 1.0),
		TEX_CINNABAR_SEAL,
		reduced_motion,
		NAME_AUCTION_WIN,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_auction_win")
	return burst


## Celestial cyan-gold radial bloom + lotus flipbook + rising aura column when unlocking a Dao Way.
static func play_way_unlock_burst(
	host: Control,
	reduced_motion: bool = false,
	accent: Color = Color(0.44, 0.86, 0.94, 1.0),
	center_norm: Vector2 = Vector2(0.50, 0.44)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		accent,
		TEX_LOTUS_BLOOM,
		reduced_motion,
		NAME_WAY_UNLOCK,
		true
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_way_unlock")
	return burst


## Cinnabar-and-gold ceremonial seal burst over the Sect rank ladder on successful promotion.
static func play_sect_rank_up_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.28)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.92, 0.42, 0.24, 1.0),
		TEX_CINNABAR_SEAL,
		reduced_motion,
		NAME_SECT_RANK_UP,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_sect_rank_up")
	return burst


## Soft peach-gold lotus bloom on Dao Companion (Đạo Lữ) or Sworn Bond formation.
static func play_dao_companion_bond_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.36)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.96, 0.72, 0.62, 1.0),
		TEX_LOTUS_BLOOM,
		reduced_motion,
		NAME_DAO_COMPANION_BOND,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_dao_companion_bond")
	return burst


## Subtle slow-rotating indigo-gold Samsara karma spirit-array backdrop (`opacity = 0.18`, frozen under
## [param reduced_motion]) mounted behind the epitaph scroll on [SuccessionScreen].
static func attach_samsara_backdrop(
	host: Control, reduced_motion: bool = false, place_behind_siblings: bool = true
) -> Control:
	var parent: Control = _resolve_overlay_parent(host)
	if parent == null:
		return null
	var indigo := Color(0.46, 0.44, 0.86, 1.0)
	var gold := Color(0.92, 0.76, 0.36, 1.0)
	var existing: Node = parent.get_node_or_null(NAME_SAMSARA_BACKDROP)
	var layer: Control
	var ring: ColorRect
	var motes: _SpiritMoteField
	if existing is Control and is_instance_valid(existing):
		layer = existing as Control
		ring = layer.get_node_or_null("DaoArrayRing") as ColorRect
		motes = layer.get_node_or_null("SpiritMotes") as _SpiritMoteField
	else:
		layer = Control.new()
		layer.name = NAME_SAMSARA_BACKDROP
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.clip_contents = true
		layer.custom_minimum_size = Vector2.ZERO
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.set_meta(META_VFX_TAG, true)
		layer.set_meta(META_VFX_KIND, "milestone_samsara_backdrop")
		parent.add_child(layer)

		ring = ColorRect.new()
		ring.name = "DaoArrayRing"
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var sh: Shader = _load_shader(SHADER_DAO_ARRAY_PATH)
		if sh != null:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			mat.set_shader_parameter("progress", 0.45)
			mat.set_shader_parameter("spin_speed", 0.14)
			mat.set_shader_parameter("counter_spin", 0.75)
			mat.set_shader_parameter("inner_motif", 2.0)
			mat.set_shader_parameter("outer_band_style", 0.0)
			mat.set_shader_parameter("complexity", 0.72)
			mat.set_shader_parameter("sub_circles", 0.60)
			mat.set_shader_parameter("seed", 11.7)
			ring.material = mat
		layer.add_child(ring)

		motes = _SpiritMoteField.new()
		motes.name = "SpiritMotes"
		motes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(motes)

		var fit_ring: Callable = NonCombatVfxFx._fit_square_by_id.bind(
			layer.get_instance_id(), ring.get_instance_id(), Vector2(0.50, 0.50), 0.96
		)
		fit_ring.call()
		layer.resized.connect(fit_ring)

	if place_behind_siblings and layer.get_parent() == parent and parent.get_child_count() > 1:
		parent.move_child(layer, 0)
	layer.visible = true
	layer.set_meta(META_TIER_LEVEL, 1)
	layer.set_meta(META_ARRAY_TINT, indigo)
	layer.set_meta(META_REDUCED_MOTION, reduced_motion)
	if ring != null and is_instance_valid(ring) and ring.material is ShaderMaterial:
		var rmat := ring.material as ShaderMaterial
		rmat.set_shader_parameter("opacity", 0.18)
		rmat.set_shader_parameter("symmetry_n", 8.0)
		rmat.set_shader_parameter("ring_count", 3.0)
		rmat.set_shader_parameter("primary_color", indigo)
		rmat.set_shader_parameter("accent_color", gold)
		rmat.set_shader_parameter("core_color", Color(0.98, 0.95, 0.82, 1.0))
		rmat.set_shader_parameter("reduced_motion", 1.0 if reduced_motion else 0.0)
	if motes != null and is_instance_valid(motes):
		motes.configure(gold.lerp(indigo, 0.45), 6, reduced_motion)
	return layer


## Brief golden spark & lotus-ring celebration burst when confirming a Destiny Perk pick.
static func play_destiny_perk_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.50)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.96, 0.80, 0.32, 1.0),
		TEX_LOTUS_BLOOM,
		reduced_motion,
		NAME_DESTINY_PERK,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_destiny_perk")
	return burst


## Local celestial gold ink-ring & spark celebration burst over [param host] when committing Đạo Đồ node allocations
## (elevated with a lotus bloom and aura column when [param is_major] is true for Keystones, Notables, or Masteries).
## Strictly honors [param reduced_motion] (calm 0.35 s static glow, zero flipbook strobe).
static func play_dao_do_allocate_vfx(
	host: Control,
	reduced_motion: bool = false,
	center_norm: Vector2 = Vector2(0.50, 0.50),
	is_major: bool = false
) -> Control:
	var accent := Color(0.98, 0.82, 0.34, 1.0) if is_major else Color(0.90, 0.76, 0.42, 1.0)
	var flipbook: String = TEX_LOTUS_BLOOM if is_major else ""
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		accent,
		flipbook,
		reduced_motion,
		NAME_DAO_DO_ALLOCATE,
		is_major
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_dao_do_allocate")
	return burst


## Local emerald-jade spirit dew burst over [param host] when harvesting Spirit Fields in the Cave Abode.
## Strictly honors [param reduced_motion] (calm 0.35 s static glow, zero flipbook strobe).
static func play_field_harvest_vfx(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.44)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.36, 0.86, 0.58, 1.0),
		TEX_JADE_RAIN,
		reduced_motion,
		NAME_FIELD_HARVEST,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_field_harvest")
	return burst


## Local spirit-bond celebration burst over [param host] when hatching or evolving a Spirit Beast or Insect Colony.
## Uses a radiant amber-gold lotus burst when [param is_evolution] is true, and jade-teal dew on initial hatch.
## Strictly honors [param reduced_motion] (calm 0.35 s static glow, zero flipbook strobe).
static func play_beast_hatch_vfx(
	host: Control,
	reduced_motion: bool = false,
	is_evolution: bool = false,
	center_norm: Vector2 = Vector2(0.50, 0.42)
) -> Control:
	var accent := Color(0.96, 0.78, 0.36, 1.0) if is_evolution else Color(0.42, 0.84, 0.76, 1.0)
	var flipbook: String = TEX_LOTUS_BLOOM if is_evolution else TEX_JADE_RAIN
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		accent,
		flipbook,
		reduced_motion,
		NAME_BEAST_HATCH,
		is_evolution
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_beast_hatch")
	return burst


## Jade-and-gold radial pulse over [param host] when advancing a cultivation minor stage
## (e.g. Sơ Kỳ -> Trung Kỳ -> Hậu Kỳ -> Đại Viên Mãn). Honors [param reduced_motion].
static func play_minor_stage_up_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.36)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.54, 0.88, 0.62, 1.0),
		TEX_JADE_RAIN,
		reduced_motion,
		NAME_MINOR_STAGE_UP,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_minor_stage_up")
	return burst


## Imperial cinnabar-gold seal burst + rising aura column over [param host] on Sect Head (Tông Chủ)
## succession or ascension. Honors [param reduced_motion].
static func play_sect_head_accession_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.32)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.95, 0.66, 0.24, 1.0),
		TEX_CINNABAR_SEAL,
		reduced_motion,
		NAME_SECT_HEAD_ACCESSION,
		true
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_sect_head_accession")
	return burst


## Warm peach-gold lotus bloom over [param host] on formally adopting a disciple as lineage heir/child.
## Honors [param reduced_motion].
static func play_formal_adoption_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.36)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.94, 0.74, 0.56, 1.0),
		TEX_LOTUS_BLOOM,
		reduced_motion,
		NAME_FORMAL_ADOPTION,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_formal_adoption")
	return burst


## Cool meridian-cyan clearing pulse over [param host] on Đạo Đồ subtree or node respec.
## Honors [param reduced_motion].
static func play_subtree_respec_burst(
	host: Control, reduced_motion: bool = false, center_norm: Vector2 = Vector2(0.50, 0.50)
) -> Control:
	var burst: Control = play_radial_celebration(
		host,
		center_norm,
		Color(0.42, 0.84, 0.92, 1.0),
		TEX_JADE_RAIN,
		reduced_motion,
		NAME_SUBTREE_RESPEC,
		false
	)
	if burst != null:
		burst.set_meta(META_VFX_KIND, "milestone_subtree_respec")
	return burst


## Resets the global divine-ripple rolling rate limiter (for clean scene switches or deterministic unit tests).
static func reset_divine_ripple_limiter() -> void:
	_divine_ripple_timestamps_ms.clear()


## Plays a brief Thiên Đạo gold-seal rim ripple over [param target] on God-Mode commits.
## Enforces a global rolling flash limiter (`<= 2 flashes/s` and `>= 500 ms` min gap across rapid commits);
## returns `false` without spawning an overlay when rate-limited or [param target] is invalid.
## Under [param reduced_motion] (or OS `DisplayServer.accessibility_should_reduce_animation()`), renders a
## static `2 px` `#C9A25A` gold rim outline for `800 ms` with zero animated flash/pulse; otherwise fades a
## single brief `350 ms` gold-seal rim and cleanly `queue_free()`s the transient overlay node.
static func play_divine_ripple(
	target: Control, reduced_motion: bool = false, now_ms_override: int = -1
) -> bool:
	var parent: Control = _resolve_overlay_parent(target)
	if parent == null:
		return false
	var now_ms: int = now_ms_override if now_ms_override >= 0 else Time.get_ticks_msec()
	var kept: Array[int] = []
	for ts in _divine_ripple_timestamps_ms:
		if now_ms >= ts and (now_ms - ts) < DIVINE_RIPPLE_WINDOW_MS:
			kept.append(ts)
	_divine_ripple_timestamps_ms = kept
	if not _divine_ripple_timestamps_ms.is_empty():
		var last_ts: int = _divine_ripple_timestamps_ms[_divine_ripple_timestamps_ms.size() - 1]
		if now_ms - last_ts < DIVINE_RIPPLE_MIN_GAP_MS:
			return false
	if _divine_ripple_timestamps_ms.size() >= DIVINE_RIPPLE_MAX_PER_SEC:
		return false
	_divine_ripple_timestamps_ms.append(now_ms)

	var use_reduced: bool = reduced_motion or DisplayServer.accessibility_should_reduce_animation()
	var existing: Node = parent.get_node_or_null(NAME_DIVINE_RIPPLE)
	if existing != null:
		_free_vfx_node(existing)

	var overlay := Panel.new()
	overlay.name = NAME_DIVINE_RIPPLE
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.z_index = 26
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.set_meta(META_VFX_TAG, true)
	overlay.set_meta(META_VFX_KIND, "divine_ripple")
	overlay.set_meta(META_REDUCED_MOTION, use_reduced)

	var sb := StyleBoxFlat.new()
	sb.border_color = DIVINE_RIPPLE_GOLD
	sb.set_corner_radius_all(3)
	if use_reduced:
		sb.draw_center = false
		sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		sb.set_border_width_all(2)
	else:
		sb.draw_center = true
		sb.bg_color = Color(DIVINE_RIPPLE_GOLD.r, DIVINE_RIPPLE_GOLD.g, DIVINE_RIPPLE_GOLD.b, 0.12)
		sb.set_border_width_all(3)
	overlay.add_theme_stylebox_override(&"panel", sb)
	parent.add_child(overlay)

	if overlay.is_inside_tree():
		var tw: Tween = overlay.create_tween()
		overlay.set_meta(META_VFX_TWEEN, tw)
		if use_reduced:
			overlay.modulate.a = 1.0
			tw.tween_interval(0.80)
			tw.tween_callback(overlay.queue_free)
		else:
			overlay.modulate.a = 1.0
			tw.tween_property(overlay, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_callback(overlay.queue_free)
	return true
