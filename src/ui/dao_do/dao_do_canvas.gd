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
## The icon diameter in map units by frame (the viewer's ICON_D, drawn at 85 %).
var icon_d: Dictionary = {"road": 0.53, "small": 0.68, "notable": 1.02, "capability": 1.15, "keystone": 1.62, "start": 1.79}
## Below this zoom (px per map unit) the icons give way to dots.
var icons_from: float = 9.0
## Reduced motion: matches are ringed without pulsing.
var reduced_motion: bool = false
## Red-green colorblind mode: swaps Wood (green) and Fire (red) land rings & dots to Okabe-Ito high-distinction hues.
var colourblind: bool = false
## Archived floating Cluster Mastery sigil mode (kept intact for reference/tests; disabled by default in favor of Mastery Mode).
var show_mastery_sigils: bool = false

const CB_WOOD_COLOUR := Color("#56B4E9")   # Okabe-Ito sky blue (replaces Wood green)
const CB_FIRE_COLOUR := Color("#E69F00")   # Okabe-Ito warm orange-gold (replaces Fire red)
const CB_FAM_COLOURS := {"offence": "#E69F00", "sustain": "#56B4E9"}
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
	"companion": "#0072B2",
}

const DEFAULTS := {"map": "#070a12", "map_glow": "#141b2c", "line": "#3a3226", "line_open": "#e3b860", "line_plan": "#9fd3ff",
	"line_route": "#cfe6ff", "dot": "#5a5244", "notable": "#deb25c", "key": "#e15f50", "start": "#f0f0f0", "chaos": "#9b6bff",
	"match": "#5fd0b4", "ring_frontier": "#e8d9a8", "fam_offence": "#ff7a59", "fam_defence": "#6aa9ff", "fam_sustain": "#63d68f",
	"fam_cultivation": "#c792ea", "fam_craft": "#e6c55a"}
## Brightness of a node's icon by state (unallocated nodes stay gently legible against cosmic navy).
const DIM := {"open": 1.0, "planned": 0.95, "frontier": 0.80, "rest": 0.66}
const REST_RIM_COLOUR := Color("#9A7E4D", 0.42)
const REST_GATED_RIM_COLOUR := Color("#9274B8", 0.42)

var _ids := PackedInt32Array()
var _pos := PackedVector2Array()
var _kind: Array = []
var _area := PackedStringArray()
var _cluster := PackedInt32Array()
var _gated := PackedByteArray()
var _index: Dictionary = {}
var _nbrs: Dictionary = {}
var _fam_of_cluster: Dictionary = {}
var _edges := PackedVector2Array()
var _edge_ids := PackedInt32Array()    # pairs of node ids, parallel to _edges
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
var _icon: Dictionary = {}             # node id -> [sheet index, Rect2 region, frame, tint]
var _sheets: Array = []                # Texture2D per sheet (mipmapped)
var _hole: Dictionary = {}
## Cached precomputed Mastery sigil layout keyed by `tree.get_instance_id()` (invalidated if node count changes).
static var _sigil_layout_cache: Dictionary = {}

var _tree_ref: DaoDoTree = null
var _sigils_built: bool = false
var _mastery_mode: bool = false
var _node_cluster: Dictionary = {}     # node_id -> cluster_id (non-keystone clusters with a valid Mastery group)
var _cluster_edges: Dictionary = {}    # cluster_id -> PackedInt32Array of pairs [idx_a, idx_b, ...]
var _sigil_cids := PackedInt32Array()
var _sigil_pos := PackedVector2Array()
var _sigil_index: Dictionary = {}      # cluster_id -> index in _sigil_cids / _sigil_pos
var _sigil_group: Dictionary = {}      # cluster_id -> mastery group_id
var _sigil_members: Dictionary = {}    # cluster_id -> PackedInt32Array of indices into _pos
var _sigil_notables: Dictionary = {}   # cluster_id -> PackedInt32Array of indices into _pos
var _mastery_unlocked: Dictionary = {} # cluster_id -> true
var _mastery_committed: Dictionary = {}# cluster_id -> mastery_id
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


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	accessibility_name = _t("ui.dao_do.the_ao_o_hover_a_mark_for_its_stats_search_f")


## Refreshes canvas accessibility chrome and redraws for the active [Loc].
func refresh_locale() -> void:
	accessibility_name = _t("ui.dao_do.the_ao_o_hover_a_mark_for_its_stats_search_f")
	queue_redraw()


func _ready() -> void:
	set_process(_needs_process())   # only search/mastery pulses animate (Godot enables _process at ready)


## Sets both reduced-motion and red-green colorblind flags and schedules a single redraw if changed.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	var changed: bool = (reduced_motion != reduced_on) or (colourblind != colourblind_on)
	reduced_motion = reduced_on
	colourblind = colourblind_on
	set_process(_needs_process())
	if changed:
		queue_redraw()


## Sets red-green colorblind mode (Wood/Fire land swap).
func set_colourblind(on: bool) -> void:
	set_accessibility(reduced_motion, on)


func _is_reduced_motion() -> bool:
	return reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)


func _has_pulsing_mastery() -> bool:
	if _mastery_remaining <= 0 or _mastery_unlocked.is_empty():
		return false
	for cid in _mastery_unlocked:
		if not _mastery_committed.has(cid) and not _mastery_planned.has(cid):
			return true
	return false


func _needs_process() -> bool:
	if _is_reduced_motion():
		return false
	return not _matches.is_empty() or (_has_pulsing_mastery() and (_mastery_mode or show_mastery_sigils))


## Loads the map from [param tree] (static data).
func setup(tree: DaoDoTree) -> void:
	_ids.clear()
	_pos.clear()
	_kind.clear()
	_area.clear()
	_cluster.clear()
	_gated.clear()
	_index.clear()
	_nbrs.clear()
	_fam_of_cluster.clear()
	_edges.clear()
	_edge_ids.clear()
	var ids: Array = tree.nodes.keys()
	ids.sort()
	for id in ids:
		var nd: Dictionary = tree.nodes[id]
		_index[int(id)] = _ids.size()
		_ids.append(int(id))
		_pos.append(Vector2(float(nd.get("x", 0.0)), float(nd.get("y", 0.0))))
		_kind.append(str(nd.get("kind", "small")))
		_area.append(str(nd.get("area", "exact")))
		_cluster.append(int(nd.get("cluster", -1)))
		_gated.append(1 if bool(nd.get("gated", false)) else 0)
		_nbrs[int(id)] = tree.neighbors(int(id))
	var counts: Dictionary = {}   # the far-zoom dots' colour: the stat family most of a cluster's stats belong to
	for id in ids:
		var nd2: Dictionary = tree.nodes[id]
		var cl: int = int(nd2.get("cluster", -1))
		if cl < 0 or str(nd2.get("kind", "")) == "road":
			continue
		if not counts.has(cl):
			counts[cl] = {}
		for m in Array(nd2.get("mods", [])):
			var f: String = _family_of(str(m.get("stat", "")))
			counts[cl][f] = int(counts[cl].get(f, 0)) + 1
	for cl in counts:
		var best: String = ""
		for f in counts[cl]:
			if best == "" or int(counts[cl][f]) > int(counts[cl][best]):
				best = str(f)
		if best != "":
			_fam_of_cluster[cl] = best
	for id in ids:
		for nb in _nbrs[int(id)]:
			if int(nb) > int(id) and _index.has(int(nb)):
				_edges.append(_pos[_index[int(id)]])
				_edges.append(_pos[_index[int(nb)]])
				_edge_ids.append(int(id))
				_edge_ids.append(int(nb))
	if not _pos.is_empty():
		var r := Rect2(_pos[0], Vector2.ZERO)
		for p in _pos:
			r = r.expand(p)
		_bounds = r
	_build_cluster_index(tree)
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
		if tex == null:
			_sheets.append(null)
			continue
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
		_icon[int(nid)] = [int(a[0]), Rect2(float(a[1]), float(a[2]), float(a[3]), float(a[3])), str(e[1]), Color.from_string(str(e[2]), Color.WHITE)]
		n += 1
	queue_redraw()
	return n


## The number of nodes loaded.
func node_count() -> int:
	return _ids.size()


## The family of cluster [param cl] ("" when none), for tests.
func family_of_cluster(cl: int) -> String:
	return str(_fam_of_cluster.get(cl, ""))


## Sets the player's state: [param open], [param frontier] and [param planned] node ids.
func set_state(open: Array, frontier: Array, planned: Array) -> void:
	_open = _set_of(open)
	_frontier = _set_of(frontier)
	_planned = _set_of(planned)
	queue_redraw()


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
	_mastery_unlocked = _set_of(unlocked)
	_mastery_committed.clear()
	for ck in committed:
		var ks: String = str(ck)
		var mv: String = str(committed[ck]).strip_edges()
		if ks.is_valid_int() and mv != "":
			_mastery_committed[ks.to_int()] = mv
	_mastery_planned.clear()
	for pk in planned:
		var ps: String = str(pk)
		var pv: String = str(planned[pk]).strip_edges()
		if ps.is_valid_int() and pv != "":
			_mastery_planned[ps.to_int()] = pv
	_mastery_remaining = maxi(0, remaining_points)
	set_process(_needs_process())
	queue_redraw()


## Highlights [param cluster_id]'s Mastery sigil or cluster (-1 for none).
func select_mastery(cluster_id: int) -> void:
	if _sel_mastery == cluster_id:
		return
	_sel_mastery = cluster_id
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
	set_process(_needs_process())
	queue_redraw()


## True while interactive Cluster Mastery Mode is active on the canvas.
func is_mastery_mode() -> bool:
	return _mastery_mode


## Cluster ID for [param node_id] if it belongs to a valid non-keystone Mastery cluster, or -1.
func node_cluster_id(node_id: int) -> int:
	return int(_node_cluster.get(node_id, -1))


## Screen-space anchor for [param cluster_id]: first notable if present, else centroid of member nodes.
func cluster_screen_anchor(cluster_id: int) -> Vector2:
	var nots: PackedInt32Array = _sigil_notables.get(cluster_id, PackedInt32Array()) as PackedInt32Array
	for idx in nots:
		if idx >= 0 and idx < _pos.size():
			return to_screen(_pos[idx])
	var members: PackedInt32Array = _sigil_members.get(cluster_id, PackedInt32Array()) as PackedInt32Array
	if not members.is_empty():
		var sum := Vector2.ZERO
		var n: int = 0
		for idx in members:
			if idx >= 0 and idx < _pos.size():
				sum += _pos[idx]
				n += 1
		if n > 0:
			return to_screen(sum / float(n))
	return size * 0.5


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
	if not _sigil_index.has(cluster_id):
		return Vector2.INF
	return _sigil_pos[int(_sigil_index[cluster_id])]


## Screen-space position of [param cluster_id]'s Mastery sigil anchor, or [constant Vector2.ZERO] if none.
func mastery_sigil_screen_pos(cluster_id: int) -> Vector2:
	ensure_mastery_sigils()
	if not _sigil_index.has(cluster_id):
		return Vector2.ZERO
	return to_screen(_sigil_pos[int(_sigil_index[cluster_id])])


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
	var hex: String = str(MASTERY_GROUP_ACCENTS.get(group_id, fallback_hex))
	return Color.from_string(hex, Color("#E9C46A"))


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
		var is_active: bool = _mastery_committed.has(cid) or _mastery_planned.has(cid)
		var is_unlk: bool = _mastery_unlocked.has(cid)
		if not is_active and not (is_unlk and show_unlocked) and not show_locked:
			continue
		var d: float = _sigil_pos[i].distance_squared_to(w)
		if d <= r_sq and d < best_d:
			best_d = d
			best = cid
	return best


## Draws [param ids] as the hovered route preview.
func set_route(ids: Array) -> void:
	_route = _set_of(ids)
	queue_redraw()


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
	queue_redraw()


## Centres on node [param id] at at least [param min_scale] px per unit.
func centre_on(id: int, min_scale: float = 18.0) -> void:
	if not _index.has(id):
		return
	_centre = _pos[_index[id]]
	_scale = maxf(_scale, min_scale)
	_fitted = true
	queue_redraw()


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
		queue_redraw()


## Zooms by [param f] about [param at] (a screen point; the centre when INF).
func zoom_by(f: float, at: Vector2 = Vector2.INF) -> void:
	var p: Vector2 = size * 0.5 if at == Vector2.INF else at
	var before: Vector2 = to_world(p)
	_scale = clampf(_scale * f, 0.5, 140.0)
	_centre += before - to_world(p)
	queue_redraw()


## Pans by [param d] screen pixels.
func pan(d: Vector2) -> void:
	_centre -= d / _scale
	queue_redraw()


## The px per map unit.
func scale_px() -> float:
	return _scale


## For the minimap (DaoDoMinimap): every mark's map position, the tree's bounds, the map rect the view shows, the
## opened and planned marks' positions, and a key that changes when the view moves.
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
	queue_redraw()


## Converts a world-space point [param w] to canvas screen coordinates.
func to_screen(w: Vector2) -> Vector2:
	return (w - _centre) * _scale + size * 0.5


## Converts a canvas screen point [param s] to world-space coordinates.
func to_world(s: Vector2) -> Vector2:
	return (s - size * 0.5) / _scale + _centre


## Node [param id]'s framed icon at its full sheet size, for the hover card (user 2026-11-24: on the tree the icons
## are 30-60 px, too small for the painting to read; the card shows it at its own size). null without an icon.
func icon_texture(id: int) -> Texture2D:
	if not _icon.has(id) or int(_icon[id][0]) >= _sheets.size() or _sheets[int(_icon[id][0])] == null:
		return null
	var t := AtlasTexture.new()
	t.atlas = _sheets[int(_icon[id][0])]
	t.region = _icon[id][1]
	return t


## The screen position of node [param id] (for the hover card).
func screen_pos_of(id: int) -> Vector2:
	return to_screen(_pos[_index[id]]) if _index.has(id) else Vector2.ZERO


## The node under screen point [param p] (within its icon, or [param slop] px of its dot), or -1.
func node_at(p: Vector2, slop: float = 7.0) -> int:
	var w: Vector2 = to_world(p)
	var best: int = -1
	var best_d: float = INF
	var icons_on: bool = _scale >= icons_from and not _sheets.is_empty()
	for i in _ids.size():
		var r: float = maxf(slop / _scale, _icon_d(_ids[i], _kind[i]) * 0.5 if icons_on else 0.0)
		var d: float = _pos[i].distance_squared_to(w)
		if d <= r * r and d < best_d:
			best_d = d
			best = _ids[i]
	return best


func _process(delta: float) -> void:
	_pulse = fmod(_pulse + delta, 1.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if not _pending_centre.is_empty() and size != Vector2.ZERO:
			var pc: Array = _pending_centre
			_pending_centre = []
			centre_on_set(pc[0], pc[1])
		elif not _fitted:
			fit()
	elif what == NOTIFICATION_MOUSE_EXIT:
		var need_redraw: bool = false
		if _hover != -1:
			_hover = -1
			need_redraw = true
		if _hover_mastery != -1:
			_hover_mastery = -1
			need_redraw = true
			mastery_hovered.emit(-1, Vector2.ZERO)
		if need_redraw:
			queue_redraw()
		hovered.emit(-1, Vector2.ZERO)


func _draw() -> void:
	draws += 1
	drawn_nodes = 0
	drawn_icons = 0
	drawn_sigils = 0
	# the ground: PoE's dark navy, a soft glow towards the middle
	draw_rect(Rect2(Vector2.ZERO, size), _c("map"))
	var glow_c: Vector2 = to_screen(_bounds.get_center())
	var glow_r: float = _bounds.size.length() * 0.5 * _scale
	for k in 6:
		draw_circle(glow_c, glow_r * (1.0 - k * 0.15), Color(_c("map_glow"), 0.10))
	var view := Rect2(to_world(Vector2.ZERO), size / _scale).grow(2.0)
	var icons_on: bool = _scale >= icons_from and not _sheets.is_empty()
	# lines: unallocated dark bronze; allocated gold with a glow; the plan and the hovered route pale blue
	var base := PackedVector2Array()
	var gold := PackedVector2Array()
	var plan := PackedVector2Array()
	var route := PackedVector2Array()
	for i in range(0, _edges.size(), 2):
		var a: Vector2 = _edges[i]
		var b: Vector2 = _edges[i + 1]
		if not (view.has_point(a) or view.has_point(b)):
			continue
		var ia: int = _edge_ids[i]
		var ib: int = _edge_ids[i + 1]
		var sa: Vector2 = to_screen(a)
		var sb: Vector2 = to_screen(b)
		var oa: bool = _open.has(ia)
		var ob: bool = _open.has(ib)
		if oa and ob:
			gold.append(sa)
			gold.append(sb)
		elif (_planned.has(ia) or oa) and (_planned.has(ib) or ob):
			plan.append(sa)
			plan.append(sb)
		elif (_route.has(ia) or _route.has(ib)) and (_route.has(ia) or oa or _planned.has(ia)) and (_route.has(ib) or ob or _planned.has(ib)):
			route.append(sa)
			route.append(sb)
		else:
			base.append(sa)
			base.append(sb)
	if not base.is_empty():
		var base_col: Color = Color(_c("line"), 0.32) if _mastery_mode else _c("line")
		draw_multiline(base, base_col, maxf(1.5, _scale * 0.14))
	if not route.is_empty():
		var route_col: Color = Color(_c("line_route"), 0.50) if _mastery_mode else _c("line_route")
		draw_multiline(route, route_col, maxf(2.0, _scale * 0.20))
	if not plan.is_empty():
		var plan_col: Color = Color(_c("line_plan"), 0.50) if _mastery_mode else _c("line_plan")
		draw_multiline(plan, plan_col, maxf(2.0, _scale * 0.22))
	if not gold.is_empty():
		if _mastery_mode:
			draw_multiline(gold, Color(_c("line_open"), 0.18), maxf(3.6, _scale * 0.46))
			draw_multiline(gold, Color(_c("line_open"), 0.50), maxf(2.0, _scale * 0.22))
		else:
			draw_multiline(gold, Color(_c("line_open"), 0.35), maxf(3.6, _scale * 0.46))
			draw_multiline(gold, _c("line_open"), maxf(2.0, _scale * 0.22))
	if _mastery_mode:
		_draw_mastery_mode_edges(view)
	else:
		_draw_normal_mastery_edge_auras(view)
		_draw_mastery_tethers(view)
	for i in _ids.size():
		var p: Vector2 = _pos[i]
		if not view.has_point(p):
			continue
		drawn_nodes += 1
		var id: int = _ids[i]
		var k: String = _kind[i]
		var sp: Vector2 = to_screen(p)
		var state: String = "open" if _open.has(id) else ("planned" if _planned.has(id) or _route.has(id) else ("frontier" if _frontier.has(id) else "rest"))
		var bright: float = float(DIM[state])
		if _mastery_mode:
			var ncid: int = int(_node_cluster.get(id, -1))
			if ncid < 0:
				bright *= 0.38
			elif ncid == _hover_mastery or ncid == _sel_mastery or _mastery_unlocked.has(ncid) or _mastery_committed.has(ncid) or _mastery_planned.has(ncid):
				bright = 1.0
			else:
				bright *= 0.55 if state == "rest" else 0.62
		if icons_on and _icon.has(id):
			var ic: Array = _icon[id]
			var dpx: float = _icon_d(id, k) * _scale
			var tex: Texture2D = _sheets[int(ic[0])]
			if tex != null:
				var mod := Color(bright, bright, bright)
				if _gated[i] == 1 and state != "open":
					mod = Color(0.62, 0.5, 0.85) * bright   # the Chaos land, locked: violet
				draw_texture_rect_region(tex, Rect2(sp - Vector2(dpx, dpx) * 0.5, Vector2(dpx, dpx)), ic[1], mod)
				drawn_icons += 1
				# the enamel ring in the land's colour, inside the frame (the viewer's ring); swaps Wood/Fire in colourblind mode
				var hole: float = float(_hole.get(str(ic[2]), 0.3))
				var ring_a: float = minf(1.0, 0.85 * bright + (0.14 if state == "rest" and not _mastery_mode else 0.0))
				var ring_col: Color = _land_ring_colour(i, ic[3] as Color)
				draw_arc(sp, (hole + 0.007) * dpx, 0.0, TAU, 28, Color(ring_col, ring_a), maxf(1.2, 0.016 * dpx))
		else:
			var r: float = maxf(1.2, _dot_r(k) * _scale)
			var col: Color = _dot_colour(i, k)
			var draw_col: Color = col if state != "rest" else col.darkened(0.32)
			if _mastery_mode and bright < 0.99:
				draw_col = draw_col.darkened(clampf(1.0 - bright, 0.0, 0.72))
			draw_circle(sp, r, draw_col)
			if _gated[i] == 1 and state != "open":
				draw_circle(sp, r, Color(_c("chaos"), 0.5 * (bright if _mastery_mode else 1.0)))
		var rr: float = (_icon_d(id, k) * 0.5 if icons_on else _dot_r(k)) * _scale
		if state == "rest" and icons_on and not _mastery_mode:
			var rim_c: Color = REST_GATED_RIM_COLOUR if _gated[i] == 1 else REST_RIM_COLOUR
			draw_arc(sp, rr, 0.0, TAU, 28, rim_c, maxf(1.0, _scale * 0.028))
		if state == "frontier" and not _mastery_mode:
			draw_arc(sp, rr + maxf(1.0, _scale * 0.05), 0.0, TAU, 28, Color(_c("ring_frontier"), 0.7), maxf(1.0, _scale * 0.04))
		if _matches.has(id):
			var a2: float = 1.0 if _is_reduced_motion() else 0.35 + 0.65 * absf(sin(_pulse * PI))
			draw_arc(sp, rr + maxf(3.0, _scale * 0.15), 0.0, TAU, 28, Color(_c("match"), a2), maxf(1.5, _scale * 0.08))
		if not _mastery_mode and (id == _sel or id == _hover):
			draw_arc(sp, rr + maxf(2.0, _scale * 0.08), 0.0, TAU, 28, Color(1, 1, 1, 0.9 if id == _sel else 0.6), 2.0)
	if _mastery_mode:
		_draw_mastery_mode_nodes(view, icons_on)
	else:
		_draw_normal_mastery_marks(view, icons_on)
		_draw_mastery_cluster_halo(view, icons_on)
		_draw_mastery_sigils(view)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(1.2, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.0 / 1.2, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_from = mb.position
				_dragging = false
			else:
				if not _dragging:
					if _mastery_mode:
						var id_m: int = node_at(mb.position)
						var cid_m: int = int(_node_cluster.get(id_m, -1)) if id_m >= 0 else -1
						if cid_m >= 0:
							_sel_mastery = cid_m
							queue_redraw()
							mastery_cluster_clicked.emit(cid_m, mb.position)
							mastery_sigil_clicked.emit(cid_m)
						else:
							_sel_mastery = -1
							queue_redraw()
							mastery_cluster_clicked.emit(-1, mb.position)
					else:
						var id: int = node_at(mb.position)
						if id >= 0:
							_sel_mastery = -1
							select(id)
							selected.emit(id)
						else:
							var cid: int = mastery_sigil_at(mb.position)
							if cid >= 0:
								select(-1)
								if _mastery_unlocked.has(cid) or _mastery_committed.has(cid) or _mastery_planned.has(cid):
									_sel_mastery = cid
									queue_redraw()
									mastery_sigil_clicked.emit(cid)
								else:
									mastery_hovered.emit(cid, mb.position)
							else:
								_sel_mastery = -1
								select(-1)
								selected.emit(-1)
				_drag_from = Vector2.INF
			grab_focus()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_from != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			if _dragging or mm.position.distance_to(_drag_from) > 4.0:
				_dragging = true
				pan(mm.relative)
				if not _mastery_mode:
					hovered.emit(-1, mm.position)
				if _hover_mastery != -1:
					_hover_mastery = -1
					mastery_hovered.emit(-1, mm.position)
		elif _mastery_mode:
			var h_m: int = node_at(mm.position)
			var cid_h: int = int(_node_cluster.get(h_m, -1)) if h_m >= 0 else -1
			var need_rd_m: bool = (h_m != _hover) or (cid_h != _hover_mastery)
			_hover = h_m
			_hover_mastery = cid_h
			if need_rd_m:
				queue_redraw()
			mastery_hovered.emit(cid_h, mm.position)
		else:
			var h: int = node_at(mm.position)
			if h >= 0:
				var need_rd: bool = (h != _hover) or (_hover_mastery != -1)
				_hover = h
				if _hover_mastery != -1:
					_hover_mastery = -1
					mastery_hovered.emit(-1, mm.position)
				if need_rd:
					queue_redraw()
				hovered.emit(h, mm.position)
			else:
				var need_rd2: bool = (_hover != -1)
				if _hover != -1:
					_hover = -1
				hovered.emit(-1, mm.position)
				var mh: int = mastery_sigil_at(mm.position)
				if mh != _hover_mastery:
					_hover_mastery = mh
					need_rd2 = true
				if need_rd2:
					queue_redraw()
				mastery_hovered.emit(mh, mm.position)


func _build_cluster_index(tree: DaoDoTree) -> void:
	_tree_ref = tree
	_sigils_built = false
	_node_cluster.clear()
	_cluster_edges.clear()
	_sigil_cids.clear()
	_sigil_pos.clear()
	_sigil_index.clear()
	_sigil_group.clear()
	_sigil_members.clear()
	_sigil_notables.clear()
	if tree == null or _pos.is_empty():
		return
	var edge_buckets: Dictionary = {}
	var cids: Array[int] = DaoDoMastery.non_keystone_clusters(tree)
	for cid in cids:
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		if gid == "":
			continue
		var c_nodes: Array[int] = DaoDoMastery.cluster_nodes(tree, cid)
		if c_nodes.is_empty():
			continue
		var member_idx := PackedInt32Array()
		for nid in c_nodes:
			if _index.has(nid):
				member_idx.append(int(_index[nid]))
				_node_cluster[nid] = cid
		if member_idx.is_empty():
			continue
		var notable_idx := PackedInt32Array()
		for nid in DaoDoMastery.cluster_notables(tree, cid):
			if _index.has(nid):
				notable_idx.append(int(_index[nid]))
		_sigil_group[cid] = gid
		_sigil_members[cid] = member_idx
		_sigil_notables[cid] = notable_idx
		edge_buckets[cid] = []
	for ei in range(0, _edge_ids.size(), 2):
		var ia: int = _edge_ids[ei]
		var ib: int = _edge_ids[ei + 1]
		var ca: int = int(_node_cluster.get(ia, -1))
		if ca >= 0 and ca == int(_node_cluster.get(ib, -1)):
			var bucket: Array = edge_buckets[ca] as Array
			bucket.append(int(_index[ia]))
			bucket.append(int(_index[ib]))
	for cid in edge_buckets:
		var arr: Array = edge_buckets[cid] as Array
		var packed := PackedInt32Array()
		packed.resize(arr.size())
		for k in arr.size():
			packed[k] = int(arr[k])
		_cluster_edges[cid] = packed


func _build_mastery_sigils(tree: DaoDoTree) -> void:
	_sigil_cids.clear()
	_sigil_pos.clear()
	_sigil_index.clear()
	_sigil_group.clear()
	_sigil_members.clear()
	_sigil_notables.clear()
	if tree == null or _pos.is_empty():
		return
	var cache_key: int = tree.get_instance_id()
	var cached: Variant = _sigil_layout_cache.get(cache_key, null)
	if cached is Dictionary:
		var cd: Dictionary = cached as Dictionary
		if int(cd.get("node_count", -1)) == _pos.size() \
				and is_instance_id_valid(cache_key) \
				and is_same(instance_from_id(cache_key), tree):
			_sigil_cids = (cd["cids"] as PackedInt32Array).duplicate()
			_sigil_pos = (cd["pos"] as PackedVector2Array).duplicate()
			_sigil_index = (cd["index"] as Dictionary).duplicate()
			_sigil_group = (cd["group"] as Dictionary).duplicate()
			_sigil_members = (cd["members"] as Dictionary).duplicate()
			_sigil_notables = (cd["notables"] as Dictionary).duplicate()
			return

	var cell_inv: float = 0.5   # 2.0 map-unit spatial hash cell
	var node_grid: Dictionary = {}
	for i in _ids.size():
		var p: Vector2 = _pos[i]
		var cell := Vector2i(int(floor(p.x * cell_inv)), int(floor(p.y * cell_inv)))
		if not node_grid.has(cell):
			node_grid[cell] = []
		(node_grid[cell] as Array).append([_ids[i], p])

	var edge_grid: Dictionary = {}
	for ei in range(0, _edges.size(), 2):
		var ea: Vector2 = _edges[ei]
		var eb: Vector2 = _edges[ei + 1]
		var min_gx: int = int(floor(minf(ea.x, eb.x) * cell_inv))
		var max_gx: int = int(floor(maxf(ea.x, eb.x) * cell_inv))
		var min_gy: int = int(floor(minf(ea.y, eb.y) * cell_inv))
		var max_gy: int = int(floor(maxf(ea.y, eb.y) * cell_inv))
		var seg: Array = [ea, eb]
		for gx in range(min_gx, max_gx + 1):
			for gy in range(min_gy, max_gy + 1):
				var ecell := Vector2i(gx, gy)
				if not edge_grid.has(ecell):
					edge_grid[ecell] = []
				(edge_grid[ecell] as Array).append(seg)

	var sigil_grid: Dictionary = {}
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

	var cids: Array[int] = DaoDoMastery.non_keystone_clusters(tree)
	for cid in cids:
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		if gid == "":
			continue
		var c_nodes: Array[int] = DaoDoMastery.cluster_nodes(tree, cid)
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

		var not_ids: Array[int] = DaoDoMastery.cluster_notables(tree, cid)
		var not_pts := PackedVector2Array()
		var notable_idx := PackedInt32Array()
		var sum_not := Vector2.ZERO
		for nid in not_ids:
			if _index.has(nid):
				var idx2: int = int(_index[nid])
				var np2: Vector2 = _pos[idx2]
				not_pts.append(np2)
				notable_idx.append(idx2)
				sum_not += np2
		var notable_c: Vector2 = (sum_not / float(not_pts.size())) if not not_pts.is_empty() else centroid

		var anchor: Vector2 = centroid
		# Phase 1 (Dead-center symmetry fast-path)
		var pr0: Vector4 = _probe_sigil_candidate(
			centroid, own_id_set, own_pts, node_grid, edge_grid, sigil_grid, cell_inv, min_node_sq, min_sig_sq
		)
		var locked_center: bool = (
			pr0.x >= 0.0
			and pr0.x >= 0.78
			and pr0.w >= 0.48
			and pr0.z >= pr0.y
			and pr0.z >= 0.95
			and pr0.y <= 1.65
		)
		if not locked_center:
			# Phase 2 (Pocket scorer)
			var best_sc: float = -INF
			var has_best: bool = false
			if pr0.x >= 0.0:
				best_sc = _score_sigil_candidate(centroid, pr0, not_pts, centroid, notable_c)
				anchor = centroid
				has_best = true
			var cands := PackedVector2Array()
			cands.append(notable_c)
			cands.append((centroid + notable_c) * 0.5)
			for r in center_radii:
				for dvec in dirs:
					cands.append(centroid + dvec * r)
			var max_n: int = mini(not_pts.size(), 2)
			for ni in max_n:
				var npos: Vector2 = not_pts[ni]
				for r in notable_radii:
					for dvec in dirs:
						cands.append(npos + dvec * r)
			for cand in cands:
				var pr: Vector4 = _probe_sigil_candidate(
					cand, own_id_set, own_pts, node_grid, edge_grid, sigil_grid, cell_inv, min_node_sq, min_sig_sq
				)
				if pr.x < 0.0:
					continue
				var sc: float = _score_sigil_candidate(cand, pr, not_pts, centroid, notable_c)
				if not has_best or sc > best_sc + 1e-6:
					best_sc = sc
					anchor = cand
					has_best = true
			if not has_best:
				for r in fallback_radii:
					for dvec in dirs:
						var fcand: Vector2 = centroid + dvec * r
						var fpr: Vector4 = _probe_sigil_candidate(
							fcand, own_id_set, own_pts, node_grid, edge_grid, sigil_grid, cell_inv, min_node_sq, min_sig_sq
						)
						if fpr.x < 0.0:
							continue
						var fsc: float = _score_sigil_candidate(fcand, fpr, not_pts, centroid, notable_c)
						if not has_best or fsc > best_sc + 1e-6:
							best_sc = fsc
							anchor = fcand
							has_best = true
					if has_best:
						break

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
		"notables": _sigil_notables.duplicate(),
	}


static func _dist_sq_point_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 1e-12:
		return p.distance_squared_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	var proj: Vector2 = a + ab * t
	return p.distance_squared_to(proj)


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
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var cell := Vector2i(gx + dx, gy + dy)
			if node_grid.has(cell):
				for item in node_grid[cell] as Array:
					var np: Vector2 = item[1] as Vector2
					var d2: float = p.distance_squared_to(np)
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
	var d_own_sq: float = 1e18
	for op in own_pts:
		var do2: float = p.distance_squared_to(op)
		if do2 < d_own_sq:
			d_own_sq = do2
	if d_own_sq < d_nd_sq:
		d_nd_sq = d_own_sq
	var d_ed_sq: float = 1e18
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var ecell := Vector2i(gx + dx, gy + dy)
			if edge_grid.has(ecell):
				for seg in edge_grid[ecell] as Array:
					var de2: float = _dist_sq_point_segment(p, seg[0] as Vector2, seg[1] as Vector2)
					if de2 < d_ed_sq:
						d_ed_sq = de2
	return Vector4(
		sqrt(d_nd_sq) if d_nd_sq < 1e17 else 3.0,
		sqrt(d_own_sq) if d_own_sq < 1e17 else 3.0,
		sqrt(d_for_sq) if d_for_sq < 1e17 else 3.0,
		sqrt(d_ed_sq) if d_ed_sq < 1e17 else 3.0
	)


static func _score_sigil_candidate(
	p: Vector2,
	pr: Vector4,
	not_pts: PackedVector2Array,
	centroid: Vector2,
	notable_c: Vector2
) -> float:
	var d_nd: float = pr.x
	var d_own: float = pr.y
	var d_for: float = pr.z
	var d_ed: float = pr.w
	var d_ctr: float = p.distance_to(centroid)
	var d_notc: float = p.distance_to(notable_c)
	var d_not_avg: float = d_notc
	if not not_pts.is_empty():
		var sum_n: float = 0.0
		for np in not_pts:
			sum_n += p.distance_to(np)
		d_not_avg = sum_n / float(not_pts.size())
	var edge_score: float = minf(d_ed, 0.70) * 6.0 - maxf(0.0, 0.48 - d_ed) * 32.0
	var own_margin: float = minf(d_for - d_own, 1.0) * 5.0 - maxf(0.0, d_own - d_for) * 20.0
	var foreign_breath: float = minf(d_for, 1.50) * 2.2
	var node_breath: float = minf(d_nd, 1.10) * 1.8
	var sym_pull: float = -absf(d_own - 1.00) * 2.2 - d_not_avg * 1.35 - minf(d_ctr, 2.5) * 0.90 - minf(d_notc, 2.5) * 0.70
	return edge_score + own_margin + foreign_breath + node_breath + sym_pull


func _draw_normal_mastery_edge_auras(view: Rect2) -> void:
	if _mastery_committed.is_empty() and _mastery_planned.is_empty():
		return
	var aura_comm := PackedVector2Array()
	var aura_plan := PackedVector2Array()
	var active_cids: Array = _mastery_committed.keys()
	for pk in _mastery_planned:
		if not _mastery_committed.has(pk):
			active_cids.append(pk)
	for raw_cid in active_cids:
		var cid: int = int(raw_cid)
		var is_committed: bool = _mastery_committed.has(cid)
		var cedges: PackedInt32Array = _cluster_edges.get(cid, PackedInt32Array()) as PackedInt32Array
		for ei in range(0, cedges.size(), 2):
			var idx_a: int = cedges[ei]
			var idx_b: int = cedges[ei + 1]
			var id_a: int = _ids[idx_a]
			var id_b: int = _ids[idx_b]
			if not ((_open.has(id_a) or _planned.has(id_a)) and (_open.has(id_b) or _planned.has(id_b))):
				continue
			var pa: Vector2 = _pos[idx_a]
			var pb: Vector2 = _pos[idx_b]
			if not (view.has_point(pa) or view.has_point(pb)):
				continue
			var sa: Vector2 = to_screen(pa)
			var sb: Vector2 = to_screen(pb)
			if is_committed:
				aura_comm.append(sa)
				aura_comm.append(sb)
			else:
				aura_plan.append(sa)
				aura_plan.append(sb)
	if not aura_plan.is_empty():
		draw_multiline(aura_plan, Color("#9FD3FF", 0.45), maxf(3.8, _scale * 0.40))
	if not aura_comm.is_empty():
		draw_multiline(aura_comm, Color("#FFE08A", 0.42), maxf(4.2, _scale * 0.44))


func _draw_normal_mastery_marks(view: Rect2, icons_on: bool) -> void:
	if _mastery_committed.is_empty() and _mastery_planned.is_empty():
		return
	var active_cids: Array = _mastery_committed.keys()
	for pk in _mastery_planned:
		if not _mastery_committed.has(pk):
			active_cids.append(pk)
	for raw_cid in active_cids:
		var cid: int = int(raw_cid)
		var is_committed: bool = _mastery_committed.has(cid)
		var nots: PackedInt32Array = _sigil_notables.get(cid, PackedInt32Array()) as PackedInt32Array
		if nots.is_empty():
			continue
		var target_nots := PackedInt32Array()
		for idx in nots:
			if idx >= 0 and idx < _ids.size():
				var nid: int = _ids[idx]
				if _open.has(nid) or _planned.has(nid):
					target_nots.append(idx)
		if target_nots.is_empty():
			target_nots = nots
		var gid: String = str(_sigil_group.get(cid, ""))
		var accent: Color = mastery_accent_colour(gid)
		for idx in target_nots:
			_draw_notable_mastery_crest(idx, is_committed, accent, view, icons_on, true)


func _draw_notable_mastery_crest(idx: int, is_committed: bool, accent: Color, view: Rect2, icons_on: bool, draw_shimmer: bool) -> void:
	if idx < 0 or idx >= _pos.size():
		return
	var w: Vector2 = _pos[idx]
	if not view.has_point(w):
		return
	var nid: int = _ids[idx]
	var sp: Vector2 = to_screen(w)
	var rr: float = (_icon_d(nid, "notable") * 0.5 if icons_on else _dot_r("notable")) * _scale
	if draw_shimmer:
		draw_arc(
			sp,
			rr + maxf(2.0, _scale * 0.06),
			0.0,
			TAU,
			32,
			Color("#F6D478", 0.82) if is_committed else Color("#9FD3FF", 0.85),
			maxf(1.8, _scale * 0.045),
			true
		)
	var crest_pos: Vector2 = sp + Vector2(0.0, -rr)
	var cr: float = clampf(rr * 0.30, 4.5, 11.5)
	if is_committed:
		draw_circle(crest_pos, cr * 1.45, Color("#E9C46A", 0.38))
		draw_colored_polygon(_regular_polygon(crest_pos, cr, 4, 0.0), Color(accent.darkened(0.32), 0.98))
		draw_polyline(_closed_polygon(crest_pos, cr, 4, 0.0), Color("#FFE89C"), 1.8, true)
		draw_colored_polygon(_regular_polygon(crest_pos, cr * 0.46, 4, 0.0), Color("#FFF7DF", 0.98))
	else:
		draw_circle(crest_pos, cr * 1.45, Color("#7FC8FF", 0.34))
		draw_colored_polygon(_regular_polygon(crest_pos, cr, 4, 0.0), Color("#142A3E", 0.98))
		draw_polyline(_closed_polygon(crest_pos, cr, 4, 0.0), Color("#9FD3FF"), 1.8, true)
		draw_colored_polygon(_regular_polygon(crest_pos, cr * 0.46, 4, 0.0), Color("#E4F5FF", 0.98))


func _draw_mastery_mode_edges(view: Rect2) -> void:
	if _sigil_group.is_empty():
		return
	var reduced: bool = _is_reduced_motion()
	var pulse_a: float = 0.85 if reduced else 0.42 + 0.55 * absf(sin(_pulse * PI))
	for raw_cid in _sigil_group:
		var cid: int = int(raw_cid)
		if cid == _hover_mastery or cid == _sel_mastery:
			continue
		_draw_mastery_cluster_edge_set(cid, view, pulse_a, false)
	if _sel_mastery >= 0 and _sigil_group.has(_sel_mastery):
		_draw_mastery_cluster_edge_set(_sel_mastery, view, pulse_a, true)
	if _hover_mastery >= 0 and _hover_mastery != _sel_mastery and _sigil_group.has(_hover_mastery):
		_draw_mastery_cluster_edge_set(_hover_mastery, view, pulse_a, true)


func _draw_mastery_cluster_edge_set(cid: int, view: Rect2, pulse_a: float, is_hot: bool) -> void:
	var cedges: PackedInt32Array = _cluster_edges.get(cid, PackedInt32Array()) as PackedInt32Array
	if cedges.is_empty():
		return
	var segs := PackedVector2Array()
	for ei in range(0, cedges.size(), 2):
		var pa: Vector2 = _pos[cedges[ei]]
		var pb: Vector2 = _pos[cedges[ei + 1]]
		if view.has_point(pa) or view.has_point(pb):
			segs.append(to_screen(pa))
			segs.append(to_screen(pb))
	if segs.is_empty():
		return
	var is_committed: bool = _mastery_committed.has(cid)
	var is_planned: bool = _mastery_planned.has(cid)
	var is_unlocked: bool = _mastery_unlocked.has(cid)
	var gid: String = str(_sigil_group.get(cid, ""))
	var accent: Color = mastery_accent_colour(gid)
	if is_hot:
		var hot_col: Color = Color("#FFE89C") if is_committed else (Color("#B5E2FF") if is_planned else (Color("#FFE89C") if is_unlocked else accent.lightened(0.32)))
		draw_multiline(segs, Color(hot_col, 0.42), maxf(7.5, _scale * 0.56))
		draw_multiline(segs, Color(hot_col, 0.98), maxf(2.8, _scale * 0.24))
	elif is_committed:
		draw_multiline(segs, Color("#F3CE74", 0.32), maxf(5.5, _scale * 0.44))
		draw_multiline(segs, Color("#F3CE74", 0.85), maxf(2.4, _scale * 0.22))
	elif is_planned:
		draw_multiline(segs, Color("#9FD3FF", 0.34), maxf(5.5, _scale * 0.44))
		draw_multiline(segs, Color("#9FD3FF", 0.88), maxf(2.4, _scale * 0.22))
	elif is_unlocked:
		var ucol: Color = Color("#E9C46A") if _mastery_remaining > 0 else Color("#C4A56B")
		var ua: float = (0.48 + 0.42 * pulse_a) if _mastery_remaining > 0 else 0.55
		draw_multiline(segs, Color(ucol, ua * 0.38), maxf(5.2, _scale * 0.40))
		draw_multiline(segs, Color(ucol, ua), maxf(2.2, _scale * 0.20))
	else:
		draw_multiline(segs, Color(accent, 0.24), maxf(1.6, _scale * 0.14))


func _draw_mastery_mode_nodes(view: Rect2, icons_on: bool) -> void:
	if _sigil_group.is_empty():
		return
	var reduced: bool = _is_reduced_motion()
	var pulse_a: float = 0.85 if reduced else 0.42 + 0.55 * absf(sin(_pulse * PI))
	for raw_cid in _sigil_group:
		var cid: int = int(raw_cid)
		if cid == _hover_mastery or cid == _sel_mastery:
			continue
		if not _mastery_committed.has(cid) and not _mastery_planned.has(cid) and not _mastery_unlocked.has(cid):
			continue
		_draw_mastery_mode_cluster_nodes(cid, view, icons_on, pulse_a, false)
	if _sel_mastery >= 0 and _sigil_group.has(_sel_mastery):
		_draw_mastery_mode_cluster_nodes(_sel_mastery, view, icons_on, pulse_a, true)
	if _hover_mastery >= 0 and _hover_mastery != _sel_mastery and _sigil_group.has(_hover_mastery):
		_draw_mastery_mode_cluster_nodes(_hover_mastery, view, icons_on, pulse_a, true)


func _draw_mastery_mode_cluster_nodes(cid: int, view: Rect2, icons_on: bool, pulse_a: float, is_hot: bool) -> void:
	var members: PackedInt32Array = _sigil_members.get(cid, PackedInt32Array()) as PackedInt32Array
	if members.is_empty():
		return
	var is_committed: bool = _mastery_committed.has(cid)
	var is_planned: bool = _mastery_planned.has(cid)
	var is_unlocked: bool = _mastery_unlocked.has(cid)
	var gid: String = str(_sigil_group.get(cid, ""))
	var accent: Color = mastery_accent_colour(gid)
	var hot_col: Color = Color("#FFE89C") if is_committed else (Color("#B5E2FF") if is_planned else (Color("#FFE89C") if is_unlocked else accent.lightened(0.32)))
	var unlk_a: float = (0.38 + 0.46 * pulse_a) if _mastery_remaining > 0 else 0.45
	for idx in members:
		if idx < 0 or idx >= _pos.size():
			continue
		var p: Vector2 = _pos[idx]
		if not view.has_point(p):
			continue
		var nid: int = _ids[idx]
		var nk: String = _kind[idx]
		var sp: Vector2 = to_screen(p)
		var rr: float = (_icon_d(nid, nk) * 0.5 if icons_on else _dot_r(nk)) * _scale
		if is_hot:
			draw_arc(sp, rr + 3.5, 0.0, TAU, 28, Color(hot_col, 0.38), 5.0, true)
			draw_arc(sp, rr + 2.5, 0.0, TAU, 28, Color(hot_col, 0.96), 2.4, true)
		elif is_committed:
			draw_arc(sp, rr + 2.0, 0.0, TAU, 24, Color("#F3CE74", 0.70), 1.8, true)
		elif is_planned:
			draw_arc(sp, rr + 2.0, 0.0, TAU, 24, Color("#9FD3FF", 0.78), 1.8, true)
		elif is_unlocked:
			draw_arc(sp, rr + 2.2, 0.0, TAU, 24, Color("#E9C46A", unlk_a), 2.0, true)
	if is_committed or is_planned:
		var nots: PackedInt32Array = _sigil_notables.get(cid, PackedInt32Array()) as PackedInt32Array
		var target_nots := PackedInt32Array()
		for idx in nots:
			if idx >= 0 and idx < _ids.size():
				var nid2: int = _ids[idx]
				if _open.has(nid2) or _planned.has(nid2):
					target_nots.append(idx)
		if target_nots.is_empty():
			target_nots = nots
		for idx in target_nots:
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
		var is_hot: bool = (cid == _hover_mastery or cid == _sel_mastery)
		if not is_committed and not is_planned and not is_unlocked and not is_hot:
			continue
		if not is_committed and not is_planned and not is_hot and not (is_unlocked and show_unlocked):
			continue
		var not_indices: PackedInt32Array = _sigil_notables.get(cid, PackedInt32Array()) as PackedInt32Array
		if not_indices.is_empty():
			continue
		var w: Vector2 = _sigil_pos[i]
		var sp: Vector2 = to_screen(w)
		var line_col: Color
		var line_w: float
		if is_committed:
			line_col = Color("#E9C46A", 0.90 if is_hot else 0.52)
			line_w = 2.2 if is_hot else 1.6
		elif is_planned:
			line_col = Color("#9FD3FF", 0.90 if is_hot else 0.54)
			line_w = 2.2 if is_hot else 1.6
		elif is_unlocked:
			line_col = Color("#D8B464", 0.88 if is_hot else 0.38)
			line_w = 2.1 if is_hot else 1.4
		else:
			var gid: String = str(_sigil_group.get(cid, ""))
			var accent: Color = mastery_accent_colour(gid)
			line_col = Color(accent.lightened(0.18), 0.72)
			line_w = 1.6
		var max_nots: int = mini(not_indices.size(), 4)
		var draw_mid_dot: bool = is_hot or is_committed or is_planned
		for ni in max_nots:
			var idx: int = not_indices[ni]
			if idx < 0 or idx >= _pos.size():
				continue
			var nw: Vector2 = _pos[idx]
			if not (view.has_point(w) or view.has_point(nw)):
				continue
			var np_s: Vector2 = to_screen(nw)
			draw_line(sp, np_s, line_col, line_w, true)
			if draw_mid_dot:
				draw_circle((sp + np_s) * 0.5, 2.0, line_col)


func _draw_mastery_cluster_halo(view: Rect2, icons_on: bool) -> void:
	var hot_cid: int = _sel_mastery if _sel_mastery >= 0 else _hover_mastery
	if hot_cid < 0 or not _sigil_members.has(hot_cid):
		return
	var members: PackedInt32Array = _sigil_members[hot_cid] as PackedInt32Array
	if members.is_empty():
		return
	var ring_col: Color
	if _mastery_committed.has(hot_cid):
		ring_col = Color("#F6D782", 0.80)
	elif _mastery_planned.has(hot_cid):
		ring_col = Color("#9FD3FF", 0.80)
	elif _mastery_unlocked.has(hot_cid):
		ring_col = Color("#F6D782", 0.80)
	else:
		var gid: String = str(_sigil_group.get(hot_cid, ""))
		var accent: Color = mastery_accent_colour(gid)
		ring_col = Color(accent.lightened(0.25), 0.80)
	for idx in members:
		if idx < 0 or idx >= _pos.size():
			continue
		var p: Vector2 = _pos[idx]
		if not view.has_point(p):
			continue
		var id: int = _ids[idx]
		var k: String = _kind[idx]
		var np_screen: Vector2 = to_screen(p)
		var rr: float = (_icon_d(id, k) * 0.5 if icons_on else _dot_r(k)) * _scale
		var ring_r: float = rr + maxf(2.0, _scale * 0.08)
		draw_arc(np_screen, ring_r, 0.0, TAU, 24, ring_col, 2.2, true)


func _draw_mastery_sigils(view: Rect2) -> void:
	if not show_mastery_sigils:
		return
	ensure_mastery_sigils()
	if _sigil_cids.is_empty():
		return
	var show_locked: bool = _scale >= icons_from * 0.75
	var show_unlocked: bool = _scale >= icons_from * 0.45
	var reduced: bool = _is_reduced_motion()
	var pulse_a: float = 0.85 if reduced else 0.42 + 0.55 * absf(sin(_pulse * PI))
	var rad: float = clampf(SIGIL_RADIUS_WORLD * _scale, 4.5, 20.0)

	for i in _sigil_cids.size():
		var w: Vector2 = _sigil_pos[i]
		if not view.has_point(w):
			continue
		var cid: int = _sigil_cids[i]
		var is_committed: bool = _mastery_committed.has(cid)
		var is_planned: bool = _mastery_planned.has(cid)
		var is_unlocked: bool = _mastery_unlocked.has(cid)
		if not is_committed and not is_planned and not (is_unlocked and show_unlocked) and not show_locked:
			continue
		drawn_sigils += 1
		var sp: Vector2 = to_screen(w)
		var gid: String = str(_sigil_group.get(cid, ""))
		var accent: Color = mastery_accent_colour(gid)
		var is_hot: bool = (cid == _hover_mastery or cid == _sel_mastery)

		if is_committed:
			# Gold-sealed active Cluster Mastery (visible at every zoom level)
			var sr: float = maxf(rad * 1.35, 7.0)
			draw_circle(sp, sr * 1.58, Color("#E3B860", 0.38))
			draw_colored_polygon(_regular_polygon(sp, sr, 8, PI / 8.0), Color(accent.darkened(0.22), 0.97))
			draw_polyline(_closed_polygon(sp, sr, 8, PI / 8.0), Color("#FFE08A"), maxf(2.6, sr * 0.25), true)
			draw_polyline(_closed_polygon(sp, sr * 0.76, 8, PI / 8.0), Color("#F3CE74", 0.85), 1.2, true)
			draw_colored_polygon(_regular_polygon(sp, sr * 0.50, 4, 0.0), Color("#FFF7DF", 0.98))
		elif is_planned:
			# Planned Cluster Mastery: cyan-ringed octagon with soft halo and filled accent diamond
			var pr: float = maxf(rad * 1.28, 6.5)
			draw_circle(sp, pr * 1.50, Color("#7FC8FF", 0.28))
			draw_colored_polygon(_regular_polygon(sp, pr, 8, PI / 8.0), Color("#122638", 0.96))
			draw_polyline(_closed_polygon(sp, pr, 8, PI / 8.0), Color("#9FD3FF"), maxf(2.4, pr * 0.24), true)
			draw_colored_polygon(_regular_polygon(sp, pr * 0.52, 4, 0.0), Color(accent, 0.96))
			draw_polyline(_closed_polygon(sp, pr * 1.36, 8, PI / 8.0), Color("#9FD3FF", 0.78), 1.6, true)
		elif is_unlocked:
			# Unlocked & unallocated: antique gold octagonal frame + accent diamond; pulses when points remain
			var ur: float = maxf(rad * 1.22, 6.0)
			if _mastery_remaining > 0:
				draw_circle(sp, ur * 1.48, Color("#E9C46A", 0.14 + 0.16 * pulse_a))
			draw_colored_polygon(_regular_polygon(sp, ur, 8, PI / 8.0), Color("#23170F", 0.95))
			var rim_col: Color = Color("#F2CE74") if _mastery_remaining > 0 else Color("#C8AA70", 0.88)
			var rim_w: float = maxf(2.2, ur * 0.22) if _mastery_remaining > 0 else maxf(1.8, ur * 0.19)
			draw_polyline(_closed_polygon(sp, ur, 8, PI / 8.0), rim_col, rim_w, true)
			draw_colored_polygon(_regular_polygon(sp, ur * 0.48, 4, 0.0), Color(accent, 0.95))
			if _mastery_remaining > 0:
				draw_polyline(_closed_polygon(sp, ur * 1.38, 8, PI / 8.0), Color("#F2CE74", pulse_a), maxf(1.6, ur * 0.18), true)
		else:
			# Locked cluster: subtle etched brass octagon (brightens gently on hover)
			var lr: float = maxf(rad * 0.86, 4.0)
			var rim_a: float = 0.72 if is_hot else 0.36
			var dia_a: float = 0.68 if is_hot else 0.34
			draw_colored_polygon(_regular_polygon(sp, lr, 8, PI / 8.0), Color("#120D0A", 0.48 if is_hot else 0.24))
			draw_polyline(_closed_polygon(sp, lr, 8, PI / 8.0), Color("#9A845C", rim_a), 1.2, true)
			draw_polyline(_closed_polygon(sp, lr * 0.42, 4, 0.0), Color(accent, dia_a), 1.1, true)

		if is_hot:
			var hr: float = maxf(rad * 1.62, 8.5)
			draw_polyline(_closed_polygon(sp, hr, 8, PI / 8.0), Color(1.0, 1.0, 1.0, 0.92 if cid == _sel_mastery else 0.68), 1.8, true)


static func _regular_polygon(center: Vector2, radius: float, sides: int, rot: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(sides)
	var step: float = TAU / float(sides)
	for k in sides:
		var a: float = rot + float(k) * step
		pts[k] = center + Vector2(cos(a) * radius, sin(a) * radius)
	return pts


static func _closed_polygon(center: Vector2, radius: float, sides: int, rot: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(sides + 1)
	var step: float = TAU / float(sides)
	for k in sides:
		var a: float = rot + float(k) * step
		pts[k] = center + Vector2(cos(a) * radius, sin(a) * radius)
	pts[sides] = pts[0]
	return pts


func _icon_d(id: int, k: String) -> float:
	var fk: String = str(_icon[id][2]) if _icon.has(id) else k
	return float(icon_d.get(fk, 0.68))


func _dot_r(k: String) -> float:
	return float({"start": 0.9, "road": 0.28, "small": 0.34, "notable": 0.55, "keystone": 0.8}.get(k, 0.34))


## Enamel ring colour for node index [param i]: swaps Wood (moc) and Fire (hoa) lands in red-green colorblind mode.
func _land_ring_colour(i: int, default_col: Color) -> Color:
	if not colourblind or i < 0 or i >= _area.size():
		return default_col
	var a: String = _area[i]
	if a == "el:moc" or a == "border:moc:thuy" or a == "border:thuy:moc":
		return CB_WOOD_COLOUR
	if a == "el:hoa" or a == "border:hoa:tho" or a == "border:tho:hoa":
		return CB_FIRE_COLOUR
	if a == "border:moc:hoa" or a == "border:hoa:moc":
		return CB_WOOD_COLOUR.lerp(CB_FIRE_COLOUR, 0.5)
	return default_col


## Public helper returning the rendered land ring colour for [param area] under current colorblind state (for tests).
func land_ring_colour_for_area(area: String, default_col: Color = Color.WHITE) -> Color:
	if not colourblind:
		return default_col
	if area == "el:moc":
		return CB_WOOD_COLOUR
	if area == "el:hoa":
		return CB_FIRE_COLOUR
	if area == "border:moc:hoa" or area == "border:hoa:moc":
		return CB_WOOD_COLOUR.lerp(CB_FIRE_COLOUR, 0.5)
	return default_col


func _dot_colour(i: int, k: String) -> Color:
	if colourblind and i >= 0 and i < _area.size():
		var a: String = _area[i]
		if k == "small":
			if a == "el:moc":
				return CB_WOOD_COLOUR
			if a == "el:hoa":
				return CB_FIRE_COLOUR
	match k:
		"notable":
			return _c("notable")
		"keystone":
			return _c("key")
		"start":
			return _c("start")
		"small":
			if _fam_of_cluster.has(_cluster[i]):
				var fam: String = str(_fam_of_cluster[_cluster[i]])
				if colourblind and CB_FAM_COLOURS.has(fam):
					return Color.from_string(str(CB_FAM_COLOURS[fam]), _c("dot"))
				return _c("fam_" + fam)
			return _c("dot")
	return _c("dot")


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
