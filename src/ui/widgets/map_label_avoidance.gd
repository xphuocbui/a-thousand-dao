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


## Exact Liang-Barsky segment-vs-AABB intersection check (matches `capture_grand_sim_v2_p4.gd`).
static func segment_intersects_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var d: Vector2 = b - a
	var t0: float = 0.0
	var t1: float = 1.0
	var checks := [
		[-d.x, a.x - r.position.x],
		[d.x, r.end.x - a.x],
		[-d.y, a.y - r.position.y],
		[d.y, r.end.y - a.y],
	]
	for pair in checks:
		var p: float = float(pair[0])
		var q: float = float(pair[1])
		if absf(p) < 1e-6:
			if q < 0.0:
				return false
		else:
			var t: float = q / p
			if p < 0.0:
				if t > t1:
					return false
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return false
				if t < t1:
					t1 = t
	return t0 <= t1


static func _count_seg_hits(a: Vector2, b: Vector2, rects: Array[Rect2], pad: float) -> int:
	var h: int = 0
	for lr in rects:
		if segment_intersects_rect(a, b, lr.grow(pad)):
			h += 1
	return h


static func _detour_segment(a: Vector2, b: Vector2, rects: Array[Rect2], pad: float) -> PackedVector2Array:
	var first_hit_idx: int = -1
	var first_non_endpoint_idx: int = -1
	for i in rects.size():
		var grown: Rect2 = rects[i].grow(pad)
		if segment_intersects_rect(a, b, grown):
			if first_hit_idx < 0:
				first_hit_idx = i
			if not grown.has_point(a) and not grown.has_point(b):
				first_non_endpoint_idx = i
				break
	if first_hit_idx < 0:
		return PackedVector2Array([a, b])
	var target_idx: int = first_non_endpoint_idx if first_non_endpoint_idx >= 0 else first_hit_idx
	var d: Vector2 = b - a
	var len_d: float = d.length()
	if len_d < 8.0:
		return PackedVector2Array([a, b])
	var er: Rect2 = rects[target_idx].grow(pad + 12.0)
	var mid: Vector2 = (a + b) * 0.5
	var nrm := Vector2(-d.y, d.x) / len_d
	var single_cands: Array[Vector2] = [
		Vector2(er.position.x, er.position.y),
		Vector2(er.end.x, er.position.y),
		Vector2(er.end.x, er.end.y),
		Vector2(er.position.x, er.end.y),
	]
	for sign_f in [-1.0, 1.0]:
		for amp in [28.0, 52.0, 80.0, 112.0, 148.0, 190.0]:
			single_cands.append(mid + nrm * (amp * sign_f))
	var best_path: PackedVector2Array = PackedVector2Array([a, b])
	var best_hits: int = _count_seg_hits(a, b, rects, pad)
	var best_len: float = INF
	for c in single_cands:
		var h: int = _count_seg_hits(a, c, rects, pad) + _count_seg_hits(c, b, rects, pad)
		var plen: float = a.distance_to(c) + c.distance_to(b)
		if h < best_hits or (h == best_hits and plen < best_len):
			best_hits = h
			best_len = plen
			best_path = PackedVector2Array([a, c, b])
	if best_hits == 0:
		return best_path
	# Try 2-waypoint rectangular edge detours around the first hit rect.
	var bridges: Array = [
		[Vector2(er.position.x, er.position.y), Vector2(er.end.x, er.position.y)],
		[Vector2(er.position.x, er.end.y), Vector2(er.end.x, er.end.y)],
		[Vector2(er.position.x, er.position.y), Vector2(er.position.x, er.end.y)],
		[Vector2(er.end.x, er.position.y), Vector2(er.end.x, er.end.y)],
	]
	for br in bridges:
		var p1: Vector2 = br[0] as Vector2
		var p2: Vector2 = br[1] as Vector2
		if a.distance_squared_to(p2) < a.distance_squared_to(p1):
			var tmp: Vector2 = p1
			p1 = p2
			p2 = tmp
		var hb: int = _count_seg_hits(a, p1, rects, pad) + _count_seg_hits(p1, p2, rects, pad) + _count_seg_hits(p2, b, rects, pad)
		var blen: float = a.distance_to(p1) + p1.distance_to(p2) + p2.distance_to(b)
		if hb < best_hits or (hb == best_hits and blen < best_len):
			best_hits = hb
			best_len = blen
			best_path = PackedVector2Array([a, p1, p2, b])
	return best_path


## Detours every colliding segment in a travel route polyline cleanly around all sect label rects,
## using exact segment-rect intersection and keeping start and end endpoints anchored to the map pins.
static func deflect_route_pts_clear_of_labels(
	pts: PackedVector2Array, label_rects: Array[Rect2], pad: float = 8.0
) -> PackedVector2Array:
	if pts.size() < 2 or label_rects.is_empty():
		return pts
	var out := PackedVector2Array()
	out.append(pts[0])
	for i in range(pts.size() - 1):
		var sub: PackedVector2Array = _detour_segment(pts[i], pts[i + 1], label_rects, pad)
		for j in range(1, sub.size()):
			out.append(sub[j])
	return out


## Nudges a sect label rect vertically (then horizontally) so it stays inside [y_min, y_max]
## and clears active watched-traveler route segments and building/pin rects without colliding
## with already-placed label rects.
static func nudge_rect_clear_of_segments(
	r: Rect2,
	segs: Array,
	pad: float,
	y_min: float,
	y_max: float,
	taken: Array[Rect2] = [],
	avoid_rects: Array[Rect2] = [],
	avoid_pad: float = 8.0
) -> Rect2:
	var base: Rect2 = r
	if y_max > y_min + base.size.y:
		base.position.y = clampf(base.position.y, y_min, y_max - base.size.y)
	if segs.is_empty() and avoid_rects.is_empty():
		return base
	var count_hits := func(cand: Rect2) -> int:
		var ec: Rect2 = cand.grow(pad)
		var hits: int = 0
		for seg in segs:
			var sa: Vector2 = (seg as Array)[0] as Vector2
			var sb: Vector2 = (seg as Array)[1] as Vector2
			if segment_intersects_rect(sa, sb, ec):
				hits += 1
		var ea: Rect2 = cand.grow(avoid_pad)
		for ar in avoid_rects:
			if ea.intersects(ar):
				hits += 1
		return hits
	var base_hits: int = count_hits.call(base)
	if base_hits == 0:
		return base
	var best_r: Rect2 = base
	var best_hits: int = base_hits
	var best_d2: float = INF
	var shifts: Array[Vector2] = []
	for dy in [0.0, -24.0, 24.0, -44.0, 44.0, -68.0, 68.0, -96.0, 96.0, -128.0, 128.0]:
		for dx in [0.0, -36.0, 36.0, -72.0, 72.0, -112.0, 112.0]:
			if dy == 0.0 and dx == 0.0:
				continue
			shifts.append(Vector2(dx, dy))
	for dv in shifts:
		var cand := Rect2(base.position + dv, base.size)
		if y_max > y_min + cand.size.y:
			cand.position.y = clampf(cand.position.y, y_min, y_max - cand.size.y)
		var overlaps_lbl: bool = false
		for t in taken:
			if cand.grow(-3.0).intersects(t.grow(-3.0)):
				overlaps_lbl = true
				break
		if overlaps_lbl:
			continue
		var h: int = count_hits.call(cand)
		var d2: float = cand.position.distance_squared_to(base.position)
		if h < best_hits or (h == best_hits and d2 < best_d2):
			best_hits = h
			best_d2 = d2
			best_r = cand
			if h == 0 and absf(dv.x) <= 0.1 and d2 <= 24.0 * 24.0:
				return best_r
	return best_r
