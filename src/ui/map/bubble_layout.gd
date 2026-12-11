class_name BubbleLayout
extends RefCounted
## Pure radial placement and canonical ordering for map bubbles at a place (design/ux/hud.md, Map bubbles).
## Guarantees no bubble sits at (0, 0) over a place marker or silhouette and enforces minimum chord separation
## between adjacent bubbles while keeping the bottom name-label slot open whenever possible.

## Canonical sort rank for bubble [param kind]: player first, abode second, then BubbleModel.KINDS.
static func _kind_rank(kind: String) -> int:
	if kind == "player":
		return 0
	if kind == "abode":
		return 1
	var idx: int = BubbleModel.KINDS.find(kind)
	return (2 + idx) if idx >= 0 else 99


## Extracts the bubble kind from a String, Dictionary ("kind"), or Object (kind property).
static func _item_kind(item: Variant) -> String:
	if item is String:
		return item
	if item is Dictionary:
		return str((item as Dictionary).get("kind", ""))
	if item is Object:
		return str((item as Object).get("kind"))
	return str(item)


## Returns a new array of [param items] sorted in canonical deterministic order at a place:
## "player" first, then "abode", then BubbleModel.KINDS ("market", "sect", "work", "people", "explore").
static func sort_bubbles(items: Array) -> Array:
	var out: Array = items.duplicate()
	out.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ka: String = _item_kind(a)
		var kb: String = _item_kind(b)
		var ra: int = _kind_rank(ka)
		var rb: int = _kind_rank(kb)
		if ra != rb:
			return ra < rb
		return ka < kb)
	return out


## Computes non-covering radial offsets for [param kinds] around a place tile centre.
## Returns an Array of {kind: String, offset: Vector2, anchor_dir: Vector2, clear: bool} in canonical bubble order.
## [param symbol_side_px] is the active symbol's screen side (0 for markers/landmarks); [param zoom_weight] is the
## relief weight (0..1); [param player_px] and [param area_px] are the player and area bubble diameters in px.
## [param obstacles] is an optional Array of Rect2 in place-local coordinates (neighbor silhouettes, nameplates, or
## already-placed bubbles) to steer clear of while preserving silhouette clearance and inter-bubble separation.
static func compute_offsets(kinds: Array, symbol_side_px: float, zoom_weight: float, player_px: float, area_px: float, obstacles: Array = []) -> Array:
	if kinds.is_empty():
		return []
	var ordered: Array = sort_bubbles(kinds)
	var n: int = ordered.size()
	var anchor := Vector2(0.0, -symbol_side_px * 0.44 * zoom_weight) if symbol_side_px > 0.0 and zoom_weight > 0.2 else Vector2.ZERO
	var max_d: float = maxf(player_px, area_px)
	var radius: float = maxf(32.0, symbol_side_px * 0.58 * zoom_weight + player_px * 0.58)
	var angles_deg: Array = _arc_angles_deg(n)
	# Ensure every adjacent pair (and wrap-around endpoints) clears max_d + 6 px center-to-center.
	var min_sep: float = max_d + 6.0
	if n >= 2:
		var min_angle_rad: float = TAU
		for i in range(n - 1):
			min_angle_rad = minf(min_angle_rad, absf(deg_to_rad(float(angles_deg[i + 1]) - float(angles_deg[i]))))
		var span_rad: float = absf(deg_to_rad(float(angles_deg[n - 1]) - float(angles_deg[0])))
		var wrap_rad: float = TAU - span_rad
		if wrap_rad > 1e-4:
			min_angle_rad = minf(min_angle_rad, wrap_rad)
		var chord_factor: float = 2.0 * sin(min_angle_rad * 0.5)
		if chord_factor > 1e-4:
			radius = maxf(radius, min_sep / chord_factor)
	var min_origin_dist: float = maxf(24.0, max_d * 0.5 + 4.0)
	var sym_clear: float = (symbol_side_px * 0.5 * zoom_weight + area_px * 0.5) if (symbol_side_px > 0.0 and zoom_weight > 0.2) else 0.0
	var diameters: Array = []
	for i in n:
		var k: String = _item_kind(ordered[i])
		diameters.append(player_px if k == "player" else area_px)
	var offsets: Array = _offsets_for_angles(angles_deg, anchor, radius, min_origin_dist)
	if not obstacles.is_empty() and _total_overlap(offsets, diameters, obstacles) > 0.0:
		# Stage 1: try rigid rotations of the entire arc around the anchor so relative order & chord separation hold.
		var best_offsets: Array = offsets
		var best_score: float = _layout_penalty(offsets, diameters, obstacles, anchor, 0.0)
		var shifts: Array = [15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 75.0, -75.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]
		for shift in shifts:
			var rot_angles: Array = []
			for a in angles_deg:
				rot_angles.append(float(a) + float(shift))
			var cand: Array = _offsets_for_angles(rot_angles, anchor, radius, min_origin_dist)
			if not _separation_ok(cand, min_sep):
				continue
			var score: float = _layout_penalty(cand, diameters, obstacles, anchor, absf(float(shift)))
			if score < best_score:
				best_score = score
				best_offsets = cand
		offsets = best_offsets
		# Stage 2: if a rigid rotation still hits obstacles or invades the bottom nameplate band, search per-bubble slots.
		var invades_bottom: bool = false
		for off in offsets:
			if _in_bottom_band(off as Vector2):
				invades_bottom = true
				break
		if _total_overlap(offsets, diameters, obstacles) > 0.0 or invades_bottom:
			offsets = _greedy_avoid(angles_deg, diameters, anchor, radius, min_origin_dist, sym_clear, min_sep, obstacles)
	var out: Array = []
	for i in n:
		var offset: Vector2 = offsets[i]
		var to_anchor: Vector2 = anchor - offset
		var anchor_dir: Vector2 = to_anchor.normalized() if to_anchor.length_squared() > 1e-6 else Vector2(0.0, 1.0)
		var is_clear: bool = obstacles.is_empty() or _bubble_overlap(offset, float(diameters[i]), obstacles) <= 0.0
		out.append({
			"kind": _item_kind(ordered[i]),
			"offset": offset,
			"anchor_dir": anchor_dir,
			"clear": is_clear,
		})
	return out


static func _offsets_for_angles(angles_deg: Array, anchor: Vector2, radius: float, min_origin_dist: float) -> Array:
	var out: Array = []
	for a in angles_deg:
		var rad: float = deg_to_rad(float(a))
		var radial := Vector2(cos(rad), sin(rad))
		var offset: Vector2 = anchor + radial * radius
		if offset.length() < min_origin_dist:
			offset = (radial if radial.length_squared() > 1e-4 else Vector2(0.0, -1.0)) * min_origin_dist
		out.append(offset)
	return out


static func _separation_ok(offsets: Array, min_sep: float) -> bool:
	for i in offsets.size():
		for j in range(i + 1, offsets.size()):
			if (offsets[i] as Vector2).distance_to(offsets[j] as Vector2) < min_sep - 0.1:
				return false
	return true


static func _bubble_rect(offset: Vector2, diameter: float) -> Rect2:
	var half: float = diameter * 0.5 + 2.0
	return Rect2(offset - Vector2(half, half), Vector2(half * 2.0, half * 2.0))


static func _bubble_overlap(offset: Vector2, diameter: float, obstacles: Array) -> float:
	var br: Rect2 = _bubble_rect(offset, diameter)
	var area: float = 0.0
	for ob in obstacles:
		var r: Rect2 = ob
		if br.intersects(r):
			var inter: Rect2 = br.intersection(r)
			area += inter.size.x * inter.size.y + 1.0
	return area


static func _total_overlap(offsets: Array, diameters: Array, obstacles: Array) -> float:
	var total: float = 0.0
	for i in offsets.size():
		total += _bubble_overlap(offsets[i], float(diameters[i]), obstacles)
	return total


static func _in_bottom_band(off: Vector2) -> bool:
	return off.y > -6.0 and absf(off.x) < 68.0


static func _layout_penalty(offsets: Array, diameters: Array, obstacles: Array, anchor: Vector2, shift_deg: float) -> float:
	var ov: float = _total_overlap(offsets, diameters, obstacles)
	var bottom_pen: float = 0.0
	for i in offsets.size():
		var off: Vector2 = offsets[i]
		if _in_bottom_band(off):
			bottom_pen += 5000.0
		elif off.y > anchor.y + 6.0 and absf(off.x) < 52.0:
			bottom_pen += 80.0
	return ov * 100.0 + bottom_pen + shift_deg * 0.15


static func _greedy_avoid(angles_deg: Array, diameters: Array, anchor: Vector2, radius: float, min_origin_dist: float, sym_clear: float, min_sep: float, obstacles: Array) -> Array:
	var placed: Array = []
	var delta_steps: Array = [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0, 60.0, -60.0, 75.0, -75.0, 90.0, -90.0, 105.0, -105.0, 120.0, -120.0, 135.0, -135.0, 150.0, -150.0, 165.0, -165.0, 180.0]
	var radii: Array = [radius, radius * 1.18, radius * 1.38, radius * 1.56]
	for i in angles_deg.size():
		var base_deg: float = float(angles_deg[i])
		var diam: float = float(diameters[i])
		var best_off := Vector2.ZERO
		var best_score: float = INF
		var found_clear: bool = false
		for rad_mult_idx in radii.size():
			var r: float = float(radii[rad_mult_idx])
			var rad_pen: float = float(rad_mult_idx) * 35.0
			for d in delta_steps:
				var rad: float = deg_to_rad(base_deg + float(d))
				var radial := Vector2(cos(rad), sin(rad))
				var off: Vector2 = anchor + radial * r
				if off.length() < min_origin_dist:
					off = radial * min_origin_dist
				if sym_clear > 0.0 and off.distance_to(anchor) < sym_clear:
					continue
				var collides_peer: bool = false
				for prev in placed:
					if off.distance_to(prev as Vector2) < min_sep - 0.1:
						collides_peer = true
						break
				if collides_peer:
					continue
				var ov: float = _bubble_overlap(off, diam, obstacles)
				var in_base_band: bool = _in_bottom_band(off)
				var bottom_pen: float = (
					5000.0 if in_base_band else (25.0 if (off.y > anchor.y + 6.0 and absf(off.x) < 52.0) else 0.0)
				)
				if ov <= 0.0 and bottom_pen == 0.0:
					best_off = off
					best_score = rad_pen + absf(float(d)) * 0.12
					found_clear = true
					break
				var score: float = ov * 100.0 + bottom_pen + rad_pen + absf(float(d)) * 0.12
				if score < best_score:
					best_score = score
					best_off = off
			if found_clear:
				break
		if best_score == INF:
			var rad0: float = deg_to_rad(base_deg)
			best_off = anchor + Vector2(cos(rad0), sin(rad0)) * radius
			if best_off.length() < min_origin_dist:
				best_off = best_off.normalized() * min_origin_dist
		placed.append(best_off)
	return placed


## Deterministic upper-and-flanking arc angles (degrees, screen coords where -90 is straight up) that keep the bottom
## name-label slot clear for N <= 6 and leave a bottom opening even at N = 7.
static func _arc_angles_deg(n: int) -> Array:
	match n:
		1:
			return [-90.0]
		2:
			return [-135.0, -45.0]
		3:
			return [-145.0, -90.0, -35.0]
		4:
			return [-165.0, -115.0, -65.0, -15.0]
		5:
			return [-175.0, -132.5, -90.0, -47.5, -5.0]
		6:
			return [-185.0, -147.0, -109.0, -71.0, -33.0, 5.0]
	var out: Array = []
	if n <= 8:
		var start_deg: float = -230.0
		var end_deg: float = 50.0
		var step: float = (end_deg - start_deg) / float(n - 1)
		for i in n:
			out.append(start_deg + step * float(i))
	else:
		var step: float = 360.0 / float(n)
		for i in n:
			out.append(-90.0 + step * float(i))
	return out
