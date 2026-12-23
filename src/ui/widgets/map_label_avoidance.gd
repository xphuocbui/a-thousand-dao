extends RefCounted
## Pure geometric collision-avoidance helpers for `MapView` (`p4-01`, `p4-11`, `p4-12b`, `p4-15`).
##
## Keeps `map_view.gd` within its line-count baseline while ensuring watched traveler pins,
## Grand-Sim lens pins, and `+N`/`#N` cluster pills cleanly avoid sect name labels and visible
## Great Project (`_gp_layer`) / `MapBubble` (`_layer`) sprites.

const _RADIAL_DIRS := [
	Vector2(0.0, -1.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(-1.0, 0.0),
	Vector2(0.7071, -0.7071), Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(-0.7071, -0.7071),
]


## Collects visible Great Project woodblock emblem rects (`_gp_layer`) and `MapBubble` rects (`_layer`)
## in MapView-local coordinates so pins and cluster pills never tuck beneath child-Control sprites.
static func collect_sprite_rects(gp_layer: Control, bubble_layer: Control) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for layer in [gp_layer, bubble_layer]:
		if layer == null:
			continue
		for child in layer.get_children():
			var ctl: Control = child as Control
			if ctl == null or not ctl.visible:
				continue
			var sz: Vector2 = ctl.size
			if sz.x <= 0.5 or sz.y <= 0.5:
				sz = ctl.custom_minimum_size
			if sz.x > 0.5 and sz.y > 0.5:
				out.append(Rect2(ctl.position, sz).grow(2.0))
	return out


## Minimum-displacement orthogonal exit followed by radial ring search so a point with padding
## [param pad] clears every rect in [param occluders] while remaining inside [param bounds].
static func nudge_point_clear(
	base_pos: Vector2, occluders: Array[Rect2], pad: float, bounds: Vector2
) -> Vector2:
	if occluders.is_empty():
		return base_pos
	var hits: Array[Rect2] = []
	for r in occluders:
		var er: Rect2 = r.grow(pad)
		if er.has_point(base_pos):
			hits.append(er)
	if hits.is_empty():
		return base_pos
	var cands: Array[Vector2] = []
	for er_h in hits:
		cands.append(Vector2(base_pos.x, er_h.position.y - 0.5))
		cands.append(Vector2(base_pos.x, er_h.end.y + 0.5))
		cands.append(Vector2(er_h.position.x - 0.5, base_pos.y))
		cands.append(Vector2(er_h.end.x + 0.5, base_pos.y))
	cands.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(base_pos) < b.distance_squared_to(base_pos)
	)
	var has_b: bool = bounds.x > 40.0 and bounds.y > 40.0
	for cand_raw in cands:
		var cand: Vector2 = cand_raw
		if has_b:
			cand.x = clampf(cand.x, 18.0, bounds.x - 18.0)
			cand.y = clampf(cand.y, 18.0, bounds.y - 18.0)
		var ok: bool = true
		for r2 in occluders:
			if r2.grow(pad).has_point(cand):
				ok = false
				break
		if ok:
			return cand
	for rad_step in [20.0, 30.0, 42.0, 56.0, 72.0, 90.0]:
		for d in _RADIAL_DIRS:
			var cand2: Vector2 = base_pos + (d as Vector2) * rad_step
			if has_b:
				cand2.x = clampf(cand2.x, 18.0, bounds.x - 18.0)
				cand2.y = clampf(cand2.y, 18.0, bounds.y - 18.0)
			var ok2: bool = true
			for r3 in occluders:
				if r3.grow(pad).has_point(cand2):
					ok2 = false
					break
			if ok2:
				return cand2
	return base_pos


## Nudges each traveler cluster disc (especially watched traveler pins) clear of sect name labels,
## `+N`/`#N` cluster pills, Great Project/bubble sprites, and previously placed traveler discs.
## Mutates `pos`, `rect`, and `screen_rect` on each cluster dictionary and returns drawn pin rects.
static func repulse_traveler_clusters(
	clusters: Array,
	occluders: Array[Rect2],
	bounds: Vector2,
	global_off: Vector2,
	hit_side_single: float,
	hit_side_cluster: float
) -> Array[Rect2]:
	var placed: Array[Rect2] = []
	var avoid: Array[Rect2] = occluders.duplicate()
	for raw_cl in clusters:
		if not (raw_cl is Dictionary):
			continue
		var cl: Dictionary = raw_cl as Dictionary
		var is_multi: bool = int(cl.get("count", 1)) > 1
		var disc_r: float = (14.0 if is_multi else 13.0) + (2.0 if bool(cl.get("has_watched", false)) else 0.0)
		var base_pos: Vector2 = cl.get("pos", Vector2.ZERO) as Vector2
		var next_pos: Vector2 = nudge_point_clear(base_pos, avoid, disc_r + 2.0, bounds)
		cl["pos"] = next_pos
		var hit_side: float = hit_side_cluster if is_multi else hit_side_single
		var half := Vector2(hit_side * 0.5, hit_side * 0.5)
		var hit_r := Rect2(next_pos - half, Vector2(hit_side, hit_side))
		cl["rect"] = hit_r
		cl["screen_rect"] = Rect2(global_off + hit_r.position, hit_r.size)
		var pin_r := Rect2(next_pos - Vector2(disc_r, disc_r), Vector2(disc_r * 2.0, disc_r * 2.0))
		placed.append(pin_r)
		avoid.append(pin_r.grow(3.0))
	return placed


## Returns a gentle deflected interior waypoint polyline when a straight 2-point travel route crosses
## any sect name label rect, keeping start and end endpoints anchored cleanly to the map pins.
static func deflect_route_pts_clear_of_labels(
	pts: PackedVector2Array, label_rects: Array[Rect2], pad: float = 8.0
) -> PackedVector2Array:
	if pts.size() < 2 or label_rects.is_empty():
		return pts
	var p0: Vector2 = pts[0]
	var p1: Vector2 = pts[pts.size() - 1]
	var mid: Vector2 = (p0 + p1) * 0.5
	var hits_label: bool = false
	for lr in label_rects:
		var er: Rect2 = lr.grow(pad)
		if er.has_point(mid):
			hits_label = true
			break
		for s in [0.25, 0.5, 0.75]:
			if er.has_point(p0.lerp(p1, s)):
				hits_label = true
				break
		if hits_label:
			break
	if not hits_label:
		return pts
	var d: Vector2 = p1 - p0
	var len_d: float = d.length()
	if len_d < 20.0:
		return pts
	var nrm := Vector2(-d.y, d.x) / len_d
	var best_mid: Vector2 = mid
	var best_hits: int = 99999
	for sign_f in [-1.0, 1.0]:
		for amp in [28.0, 48.0, 68.0]:
			var cand: Vector2 = mid + nrm * (amp * sign_f)
			var h: int = 0
			for lr2 in label_rects:
				if lr2.grow(pad).has_point(cand):
					h += 1
			if h < best_hits:
				best_hits = h
				best_mid = cand
				if h == 0:
					break
		if best_hits == 0:
			break
	if best_mid == mid:
		return pts
	var out := PackedVector2Array()
	out.append(p0)
	out.append(best_mid)
	out.append(p1)
	return out
