extends DaoTestSuite
## BubbleModel (design/ux/hud.md, Map bubbles): kinds per place, reach within a season over known roads, the cap with
## nearest-first order and the current place always kept, and free versus season actions.

const EXPLORE := ["ruin", "beast_lair"]


func _links() -> Dictionary:
	# here -a 0.4- b -0.4- c (c is 0.8 away); here -0.5- d; here -1.5- far; b -0.1- hidden (unknown)
	return {
		"here": [{"to": "a", "seasons": 0.4}, {"to": "d", "seasons": 0.5}, {"to": "far", "seasons": 1.5}],
		"a": [{"to": "here", "seasons": 0.4}, {"to": "c", "seasons": 0.4}, {"to": "hidden", "seasons": 0.1}],
		"c": [{"to": "a", "seasons": 0.4}],
		"d": [{"to": "here", "seasons": 0.5}],
		"hidden": [{"to": "a", "seasons": 0.1}],
	}


func _known() -> Dictionary:
	return {"here": true, "a": true, "c": true, "d": true, "far": true}


func test_kinds_for_reads_market_sect_work_and_explore() -> void:
	var k: Dictionary = BubbleModel.kinds_for({"market": true, "sect_id": "s1", "kind": "ruin"}, false, 0, true, EXPLORE)
	assert_eq(k, {"market": 1, "sect": 1, "work": 1, "explore": 1}, "every kind the place has")


func test_people_bubble_only_at_the_players_place() -> void:
	assert_eq(BubbleModel.kinds_for({}, true, 3, false, EXPLORE), {"people": 3}, "people met who are here now")
	assert_eq(BubbleModel.kinds_for({}, false, 3, false, EXPLORE), {}, "elsewhere: no last-seen data, no bubble")
	assert_eq(BubbleModel.kinds_for({}, true, 0, false, EXPLORE), {}, "nobody known here")


func test_distances_stay_within_the_reach_and_on_known_places() -> void:
	var d: Dictionary = BubbleModel.distances("here", _links(), _known(), 1.0)
	assert_near(float(d["a"]), 0.4, 1e-9, "a by road")
	assert_near(float(d["c"]), 0.8, 1e-9, "c through a")
	assert_near(float(d["d"]), 0.5, 1e-9, "d by road")
	assert_false(d.has("far"), "1.5 seasons is beyond the 1-season reach")
	assert_false(d.has("hidden"), "an unknown place is never reached")


func test_build_orders_nearest_first_and_keeps_kind_order() -> void:
	var kinds := {"here": {"explore": 1, "market": 1}, "a": {"sect": 1}, "c": {"market": 1}, "d": {"work": 1}}
	var d: Dictionary = BubbleModel.distances("here", _links(), _known(), 1.0)
	var b: Array = BubbleModel.build(kinds, d, "here", 12)
	var seq: Array = b.map(func(x): return "%s:%s" % [x.place_id, x.kind])
	assert_eq(seq, ["here:market", "here:explore", "a:sect", "d:work", "c:market"], "here first, then by seasons, kinds in order")


func test_cap_drops_the_farthest_but_never_the_current_place() -> void:
	var kinds := {"here": {"market": 1, "sect": 1, "work": 1}, "a": {"sect": 1}, "c": {"market": 1}, "d": {"work": 1}}
	var d: Dictionary = BubbleModel.distances("here", _links(), _known(), 1.0)
	var b: Array = BubbleModel.build(kinds, d, "here", 2)
	var seq: Array = b.map(func(x): return "%s:%s" % [x.place_id, x.kind])
	assert_eq(seq, ["here:market", "here:sect", "here:work"], "the current place's bubbles stay even past the cap")
	var b2: Array = BubbleModel.build(kinds, d, "here", 4)
	assert_eq(b2.map(func(x): return x.place_id), ["here", "here", "here", "a"], "the cap fills nearest first")


func test_ties_in_distance_break_by_place_id() -> void:
	var links := {"here": [{"to": "zz", "seasons": 0.5}, {"to": "aa", "seasons": 0.5}]}
	var known := {"here": true, "zz": true, "aa": true}
	var d: Dictionary = BubbleModel.distances("here", links, known, 1.0)
	var b: Array = BubbleModel.build({"zz": {"market": 1}, "aa": {"market": 1}}, d, "here", 12)
	assert_eq(b.map(func(x): return x.place_id), ["aa", "zz"], "equal seasons: lower id first")


func test_free_and_season_actions() -> void:
	for k in ["market", "sect", "people"]:
		assert_true(BubbleModel.is_free_here(k), "%s opens its window at once" % k)
	for k in ["work", "explore"]:
		assert_false(BubbleModel.is_free_here(k), "%s goes through the focus comparison" % k)


func test_bubble_layout_sorts_canonically() -> void:
	var unsorted: Array = ["explore", "people", "abode", "work", "sect", "player", "market"]
	assert_eq(BubbleLayout.sort_bubbles(unsorted), ["player", "abode", "market", "sect", "work", "people", "explore"],
		"player first, abode second, then BubbleModel.KINDS")
	var dicts: Array = [{"kind": "work"}, {"kind": "player"}, {"kind": "market"}, {"kind": "abode"}]
	var sorted_dicts: Array = BubbleLayout.sort_bubbles(dicts)
	assert_eq(sorted_dicts.map(func(d): return d.kind), ["player", "abode", "market", "work"],
		"sort_bubbles works on dictionaries without mutating the caller array")
	assert_eq(dicts[0].kind, "work", "caller array is not mutated")


func test_bubble_layout_never_covers_place_origin_or_silhouette() -> void:
	var all_kinds: Array = ["player", "abode", "market", "sect", "work", "people", "explore"]
	for sym_cfg in [[0.0, 0.0], [64.0, 1.0], [46.0, 0.7]]:
		var sym_px: float = float(sym_cfg[0])
		var zw: float = float(sym_cfg[1])
		var anchor := Vector2(0.0, -sym_px * 0.44 * zw) if sym_px > 0.0 and zw > 0.2 else Vector2.ZERO
		for n in range(1, all_kinds.size() + 1):
			var placed: Array = BubbleLayout.compute_offsets(all_kinds.slice(0, n), sym_px, zw, MapBubble.PLAYER_PX, MapBubble.AREA_PX)
			assert_eq(placed.size(), n, "one offset per bubble (n=%d)" % n)
			for entry in placed:
				var off: Vector2 = entry.offset
				assert_true(off.length() >= 24.0, "bubble %s never sits on place origin (0,0) (n=%d, sym=%.0f, len=%.1f)" % [entry.kind, n, sym_px, off.length()])
				if sym_px > 0.0 and zw > 0.2:
					var dist_anchor: float = off.distance_to(anchor)
					assert_true(dist_anchor >= sym_px * 0.5 * zw + MapBubble.AREA_PX * 0.5,
						"bubble %s orbits clear of silhouette footprint (n=%d, d=%.1f)" % [entry.kind, n, dist_anchor])
				assert_near((entry.anchor_dir as Vector2).length(), 1.0, 0.01, "anchor_dir is normalized")


func test_bubble_layout_enforces_minimum_separation_for_n_1_to_7() -> void:
	var all_kinds: Array = ["player", "abode", "market", "sect", "work", "people", "explore"]
	var min_sep: float = maxf(MapBubble.PLAYER_PX, MapBubble.AREA_PX) + 6.0
	for sym_cfg in [[0.0, 0.0], [64.0, 1.0]]:
		var sym_px: float = float(sym_cfg[0])
		var zw: float = float(sym_cfg[1])
		var anchor := Vector2(0.0, -sym_px * 0.44 * zw) if sym_px > 0.0 and zw > 0.2 else Vector2.ZERO
		for n in range(1, all_kinds.size() + 1):
			var placed: Array = BubbleLayout.compute_offsets(all_kinds.slice(0, n), sym_px, zw, MapBubble.PLAYER_PX, MapBubble.AREA_PX)
			for i in placed.size():
				if n <= 4:
					assert_true((placed[i].offset as Vector2).y <= anchor.y + 1.0,
						"n=%d keeps bottom name-label slot clear (y=%.1f vs anchor %.1f)" % [n, (placed[i].offset as Vector2).y, anchor.y])
				for j in range(i + 1, placed.size()):
					var dist: float = (placed[i].offset as Vector2).distance_to(placed[j].offset as Vector2)
					assert_true(dist >= min_sep - 0.05,
						"n=%d bubbles %d & %d separated by %.1f >= %.1f" % [n, i, j, dist, min_sep])


func test_bubble_layout_avoids_neighbor_nameplate_obstacles() -> void:
	# Place a neighbor nameplate directly over the default -135 deg slot of a 2-bubble city cluster.
	var base: Array = BubbleLayout.compute_offsets(["market", "work"], 58.0, 1.0, MapBubble.PLAYER_PX, MapBubble.AREA_PX)
	var first_off: Vector2 = base[0].offset
	var neighbor_plate := Rect2(first_off - Vector2(46.0, 11.0), Vector2(92.0, 22.0))
	var placed: Array = BubbleLayout.compute_offsets(["market", "work"], 58.0, 1.0, MapBubble.PLAYER_PX, MapBubble.AREA_PX, [neighbor_plate])
	assert_eq(placed.size(), 2, "all bubbles still placed")
	var min_sep: float = maxf(MapBubble.PLAYER_PX, MapBubble.AREA_PX) + 6.0
	for entry in placed:
		assert_true(bool(entry.clear), "bubble %s clears neighbor nameplate obstacle" % entry.kind)
		var br := Rect2((entry.offset as Vector2) - Vector2(MapBubble.AREA_PX * 0.5, MapBubble.AREA_PX * 0.5), Vector2(MapBubble.AREA_PX, MapBubble.AREA_PX))
		assert_false(br.intersects(neighbor_plate), "bubble %s rect does not intersect neighbor nameplate" % entry.kind)
	assert_true((placed[0].offset as Vector2).distance_to(placed[1].offset as Vector2) >= min_sep - 0.1,
		"avoided bubbles maintain minimum chord separation")


func test_bubble_layout_greedy_avoidance_clears_multiple_surrounding_obstacles() -> void:
	var base: Array = BubbleLayout.compute_offsets(["market", "sect", "work"], 46.0, 1.0, MapBubble.PLAYER_PX, MapBubble.AREA_PX)
	var obs: Array = [
		Rect2((base[0].offset as Vector2) - Vector2(36.0, 14.0), Vector2(72.0, 28.0)),
		Rect2((base[2].offset as Vector2) - Vector2(36.0, 14.0), Vector2(72.0, 28.0)),
		Rect2(Vector2(-48.0, 5.0), Vector2(96.0, 22.0)),   # own bottom nameplate
	]
	var placed: Array = BubbleLayout.compute_offsets(["market", "sect", "work"], 46.0, 1.0, MapBubble.PLAYER_PX, MapBubble.AREA_PX, obs)
	var min_sep: float = maxf(MapBubble.PLAYER_PX, MapBubble.AREA_PX) + 6.0
	for i in placed.size():
		assert_true(bool(placed[i].clear), "bubble %s finds obstacle-free slot in crowded cluster" % placed[i].kind)
		for j in range(i + 1, placed.size()):
			assert_true((placed[i].offset as Vector2).distance_to(placed[j].offset as Vector2) >= min_sep - 0.1,
				"crowded avoidance keeps bubbles %d & %d separated" % [i, j])
