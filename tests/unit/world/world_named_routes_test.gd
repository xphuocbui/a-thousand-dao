extends DaoTestSuite
## Phase D, Lane D3: Named Top 28 Trunk Highways, Mountain Passes & Sea Lanes + UI Surfacing.
## Verifies:
## 1. Exactly 28 named routes exist in `world_continent.json["routes"]` with unique IDs/names/pairs,
##    valid endpoints, untouched topology/weights, all 3 route archetypes, and 100% EN/VI `route.<id>` parity.
## 2. `GameQuery.known_places()` and `GameQuery.named_route_between()` surface `direct_route` and
##    `named_routes` (capped at 2) in both EN and VI with live locale cache invalidation.
## 3. `PlacesPanel` displays localized named route readouts and tooltips cleanly without raw `.po` keys
##    and updates live on `refresh_locale()` when toggling EN <-> VI.


var _saved_session: GameSession = null
var _saved_loc_id: String = ""
var _saved_known: Dictionary = {}


func after_test() -> void:
	if _saved_session != null:
		if _saved_session.player != null and _saved_loc_id != "":
			_saved_session.player.location_id = _saved_loc_id
		if _saved_session.knowledge != null and not _saved_known.is_empty():
			_saved_session.knowledge.places = _saved_known.duplicate(true)
		_saved_session.state_revision += 1
		_saved_session = null
		_saved_loc_id = ""
		_saved_known = {}
	GameQuery.register_l10n_provider(null)


func _make_loc(gd: GameData, locale_code: String) -> Loc:
	var l := Loc.new({}, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


func _find_node(root: Node, target_name: String) -> Node:
	if root == null:
		return null
	if root.name == target_name:
		return root
	for child in root.get_children():
		var hit: Node = _find_node(child, target_name)
		if hit != null:
			return hit
	return null


func test_world_continent_has_28_valid_named_routes_with_en_vi_parity() -> void:
	var gd := game_data()
	var cd := ContinentData.from_game_data(gd)
	assert_eq(cd.errors.size(), 0, "continent loads with zero errors: %s" % "; ".join(cd.errors))

	var routes: Array = Array(gd.file("world_continent").get("routes", []))
	assert_eq(routes.size(), 670, "total route count preserved at 670")

	var loc_en := _make_loc(gd, "en")
	var loc_vi := _make_loc(gd, "vi")

	var named_count: int = 0
	var seen_ids := {}
	var seen_names := {}
	var seen_pairs := {}
	var kind_counts := {"trunk": 0, "road": 0, "lane": 0}
	var forbidden := ["Bắc Thần Minh Ước", "Cửu Châu"]

	for raw_rt in routes:
		var rt: Dictionary = raw_rt as Dictionary
		assert_true(float(rt.get("tiles", 0.0)) > 0.0, "every route retains positive tiles")
		assert_true(float(rt.get("km", 0.0)) > 0.0, "every route retains positive km")
		assert_true(float(rt.get("cost", 0.0)) >= float(rt.get("tiles", 0.0)) - 1e-6, "Formula D cost >= tiles")
		var rid: String = str(rt.get("id", "")).strip_edges()
		if rid == "":
			continue
		named_count += 1
		assert_false(seen_ids.has(rid), "unique route id: " + rid)
		seen_ids[rid] = true

		var rname: String = str(rt.get("name", "")).strip_edges()
		assert_true(rname != "", "non-empty route name for " + rid)
		assert_false(seen_names.has(rname), "unique route name: " + rname)
		seen_names[rname] = true

		var a_id: int = int(rt.get("a", -1))
		var b_id: int = int(rt.get("b", -1))
		assert_true(cd.places.has(a_id) and cd.places.has(b_id), "valid endpoints for " + rid)
		assert_true(a_id != b_id, "distinct endpoints for " + rid)
		var pair_key: String = "%d:%d" % [mini(a_id, b_id), maxi(a_id, b_id)]
		assert_false(seen_pairs.has(pair_key), "unique undirected pair for " + rid)
		seen_pairs[pair_key] = true

		var kind_s: String = str(rt.get("kind", ""))
		assert_true(kind_counts.has(kind_s), "named route kind in trunk/road/lane: " + kind_s)
		kind_counts[kind_s] = int(kind_counts[kind_s]) + 1

		assert_true(str(rt.get("name_han", "")).strip_edges() != "", "non-empty name_han for " + rid)
		assert_true(str(rt.get("lore", "")).strip_edges() != "", "non-empty base lore for " + rid)

		var rec_key: String = "route." + rid
		for field in ["name", "gloss", "lore"]:
			var en_v: String = loc_en.resolve_optional_data("world_continent", rec_key, field)
			var vi_v: String = loc_vi.resolve_optional_data("world_continent", rec_key, field)
			assert_true(en_v != "", "EN %s.%s present" % [rec_key, field])
			assert_true(vi_v != "", "VI %s.%s present" % [rec_key, field])
			assert_false(en_v.begins_with("[MISSING:"), "EN %s.%s resolved" % [rec_key, field])
			assert_false(vi_v.begins_with("[MISSING:"), "VI %s.%s resolved" % [rec_key, field])
			assert_false(en_v.contains("[") or en_v.contains("]"), "no bracket gloss in EN %s.%s" % [rec_key, field])
			assert_false(vi_v.contains("[") or vi_v.contains("]"), "no bracket gloss in VI %s.%s" % [rec_key, field])
			for bad in forbidden:
				assert_false(en_v.contains(bad), "no forbidden alias %s in EN %s.%s" % [bad, rec_key, field])
				assert_false(vi_v.contains(bad), "no forbidden alias %s in VI %s.%s" % [bad, rec_key, field])

	assert_eq(named_count, 28, "exactly 28 named routes in world_continent.json")
	assert_eq(int(kind_counts["trunk"]), 14, "14 named trunk highways")
	assert_eq(int(kind_counts["road"]), 8, "8 named mountain passes / frontier roads")
	assert_eq(int(kind_counts["lane"]), 6, "6 named sea lanes")

	# Phase D tri-review copy polishes verified in lockstep across base, EN, and VI.
	var kt_en_lore: String = loc_en.resolve_optional_data("world_continent", "route.rt_kinh_trap_thien_ai", "lore")
	assert_true(
		kt_en_lore.to_lower().contains("one of the continent's most daunting climbs"),
		"rt_kinh_trap_thien_ai EN lore uses revised climb wording"
	)
	assert_false(kt_en_lore.to_lower().contains("the steepest ascent"), "rt_kinh_trap_thien_ai drops 'the steepest ascent'")

	var hv_en_lore: String = loc_en.resolve_optional_data("world_continent", "route.rt_hoang_van_bien_lo", "lore")
	var hv_vi_lore: String = loc_vi.resolve_optional_data("world_continent", "route.rt_hoang_van_bien_lo", "lore")
	assert_true(hv_en_lore.contains("marched east"), "rt_hoang_van_bien_lo EN lore corrected to marched east")
	assert_false(hv_en_lore.contains("marched north"), "rt_hoang_van_bien_lo EN lore drops marched north")
	assert_true(hv_vi_lore.contains("sang đông"), "rt_hoang_van_bien_lo VI lore corrected to sang đông")

	var lh_en_lore: String = loc_en.resolve_optional_data("world_continent", "route.rt_lac_ha_thuong_dao", "lore")
	assert_false(lh_en_lore.to_lower().contains("public steelyards"), "Vật Hoa Thị route varies cloned steelyards phrase")

	for reversed_gloss in ["Cổ Đạo Thúy Vi", "Đại Đạo Nam Bắc", "Hải Đạo Băng Ngọc Hồ"]:
		for rid_k in seen_ids.keys():
			var vi_g: String = loc_vi.resolve_optional_data("world_continent", "route." + str(rid_k), "gloss")
			assert_true(
				vi_g != reversed_gloss,
				"VI gloss adds meaning rather than reversing name: " + str(rid_k)
			)


func test_game_query_and_places_panel_surface_named_routes_in_en_and_vi() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"})
	var loc := _make_loc(gd, "en")
	GameQuery.register_l10n_provider(loc)

	var pid_by_cid := {}
	for p in s.db.all("places"):
		var cid: int = int(p.get("continent_id", -1))
		if cid in [5, 52, 565, 35, 45]:
			pid_by_cid[cid] = str(p.id)
	assert_true(
		pid_by_cid.has(5) and pid_by_cid.has(52) and pid_by_cid.has(565) and pid_by_cid.has(35) and pid_by_cid.has(45),
		"places #5, #52, #565, #35, and #45 exist in world"
	)

	_saved_session = s
	_saved_loc_id = str(s.player.location_id)
	_saved_known = s.knowledge.places.duplicate(true)

	# Place player at #5 (Thiên Xu Tông) so #52 (Thiên Quyền Thị) and #565 (Hoa Cái Đường) are direct named edges,
	# #35 (Trường Vân Thành) has 2 touching named routes, and #45 (Lam Yên Thị) has 3 touching named routes.
	s.player.location_id = str(pid_by_cid[5])
	for cid in [5, 52, 565, 35, 45]:
		s.knowledge.places[str(pid_by_cid[cid])] = true
	s.state_revision += 1

	assert_eq(GameQuery.named_routes(s, loc).size(), 28, "GameQuery.named_routes returns all 28 routes")
	var sym_rt: Dictionary = GameQuery.named_route_between(s, 52, 5, loc)
	assert_eq(str(sym_rt.get("id", "")), "rt_thien_xu_thach_dao", "undirected lookup (52, 5) finds rt_thien_xu_thach_dao")

	var known_en: Array = GameQuery.known_places(s)
	var by_pid_en := {}
	for raw_p in known_en:
		var pd: Dictionary = raw_p as Dictionary
		by_pid_en[str(pd.id)] = pd

	var p52_en: Dictionary = by_pid_en[str(pid_by_cid[52])] as Dictionary
	var dr52_en: Dictionary = p52_en.get("direct_route", {}) as Dictionary
	assert_eq(str(dr52_en.get("id", "")), "rt_thien_xu_thach_dao")
	assert_eq(str(dr52_en.get("name", "")), "Thiên Xu Thạch Đạo")
	assert_eq(str(dr52_en.get("gloss", "")), "Heavenly Pivot Stone Way")
	assert_true(str(dr52_en.get("lore", "")).contains("Thiên Quyền Thị"), "EN direct_route carries localized lore")
	var nr52_en: Array = Array(p52_en.get("named_routes", []))
	assert_true(nr52_en.size() >= 1 and nr52_en.size() <= 2, "place #52 exposes 1..2 named_routes")

	var p565_en: Dictionary = by_pid_en[str(pid_by_cid[565])] as Dictionary
	assert_eq(str(Dictionary(p565_en.get("direct_route", {})).get("id", "")), "rt_hoa_cai_son_dao")

	var p35_en: Dictionary = by_pid_en[str(pid_by_cid[35])] as Dictionary
	assert_true(Dictionary(p35_en.get("direct_route", {})).is_empty(), "non-adjacent #35 has empty direct_route")
	var nr35_en: Array = Array(p35_en.get("named_routes", []))
	assert_eq(nr35_en.size(), 2, "hub #35 exposes up to 2 touching named_routes")

	var p45_en: Dictionary = by_pid_en[str(pid_by_cid[45])] as Dictionary
	assert_eq(Array(p45_en.get("named_routes", [])).size(), 2, "hub #45 tooltip list stays capped at 2")
	var all45_en: Array = Array(p45_en.get("all_named_routes", []))
	assert_eq(all45_en.size(), 3, "hub #45 exposes all 3 touching named routes for search indexing")

	# Build PlacesPanel rows via the same passthrough structure as MapScreen._toggle_places.
	var rows: Array = []
	for cid in [5, 52, 35, 45]:
		var pid: String = str(pid_by_cid[cid])
		var p: Dictionary = by_pid_en[pid] as Dictionary
		var is_here: bool = cid == 5
		var row_d := {
			"id": pid,
			"continent_id": cid,
			"name": str(p.name),
			"region": str(p.region_name),
			"kind": str(p.get("kind", "")),
			"danger": int(p.get("danger", 0)),
			"development": int(p.get("development", 0)),
			"match": float(p.land_match),
			"holder": str(p.holder_name),
			"people": -1,
			"actions": [],
			"here": is_here,
			"seasons": 0.0 if is_here else (0.5 if cid == 52 else 2.0),
			"seasons_known": true,
			"fee": -1,
			"can_blink": false,
		}
		if p.get("direct_route") is Dictionary and not (p.get("direct_route") as Dictionary).is_empty():
			row_d["direct_route"] = (p.get("direct_route") as Dictionary).duplicate(true)
		if p.get("named_routes") is Array and not (p.get("named_routes") as Array).is_empty():
			row_d["named_routes"] = (p.get("named_routes") as Array).duplicate(true)
		if p.get("all_named_routes") is Array and not (p.get("all_named_routes") as Array).is_empty():
			row_d["all_named_routes"] = (p.get("all_named_routes") as Array).duplicate(true)
		rows.append(row_d)

	var panel: PlacesPanel = auto_free(PlacesPanel.new())
	panel.loc = loc
	add_child(panel)
	panel.open_panel("Thiên Xu Tông", [], false, rows, [], null)

	var pid52: String = str(pid_by_cid[52])
	var pid35: String = str(pid_by_cid[35])
	var pid45: String = str(pid_by_cid[45])
	panel.select_place(pid52)
	var route_lbl: Label = _find_node(panel, "RouteLabel") as Label
	assert_true(route_lbl != null, "PlacesPanel has RouteLabel")
	assert_true(
		route_lbl.text.contains("Route: 0.5 seasons · Thiên Xu Thạch Đạo"),
		"EN RouteLabel shows clarified named direct route: " + route_lbl.text
	)
	assert_false(route_lbl.text.contains("ui.places."), "no raw .po key in EN RouteLabel")

	var card52_en: Control = panel.row_of(pid52)
	var tip52_en_txt: String = "\n".join(
		PackedStringArray(Array(Dictionary(card52_en.get_meta(TooltipLayer.META, {})).get("lines", [])))
	)
	assert_true(tip52_en_txt.contains("Route: 0.5 seasons · Thiên Xu Thạch Đạo"), "EN tooltip route line includes route name")
	assert_true(tip52_en_txt.contains("Major Routes:"), "EN tooltip includes Major Routes heading")
	assert_true(
		tip52_en_txt.contains("Thiên Xu Thạch Đạo (Heavenly Pivot Stone Way)"),
		"EN tooltip includes route name and gloss"
	)
	assert_false(
		tip52_en_txt.contains("Every season, bulk caravans"),
		"EN direct-route tooltip keeps only concise first sentence"
	)
	assert_false(tip52_en_txt.contains("ui.places."), "no raw .po key in EN tooltip")

	var card35_en: Control = panel.row_of(pid35)
	var tip35_en_txt: String = "\n".join(
		PackedStringArray(Array(Dictionary(card35_en.get_meta(TooltipLayer.META, {})).get("lines", [])))
	)
	assert_true(tip35_en_txt.contains("Trường Vân Sa Đạo"), "hub #35 tooltip lists Trường Vân Sa Đạo")
	assert_true(tip35_en_txt.contains("Hàn Sương Hải Lộ"), "hub #35 tooltip lists Hàn Sương Hải Lộ")

	# Searching the 3rd incident named route ("Lam Yên Sơn Lộ" / "Mist-Smoke Sect Road") from unrelated origin #5
	# MUST find #45 Lam Yên Thị!
	var search_input: LineEdit = _find_node(panel, "SearchInput") as LineEdit
	assert_true(search_input != null, "PlacesPanel has SearchInput")
	search_input.text = "Lam Yên Sơn Lộ"
	search_input.text_changed.emit("Lam Yên Sơn Lộ")
	assert_true(
		panel.visible_place_ids().has(pid45),
		"searching 'Lam Yên Sơn Lộ' from unrelated origin #5 finds #45 Lam Yên Thị"
	)
	search_input.text = "Mist-Smoke Sect Road"
	search_input.text_changed.emit("Mist-Smoke Sect Road")
	assert_true(
		panel.visible_place_ids().has(pid45),
		"searching EN gloss 'Mist-Smoke Sect Road' finds #45 Lam Yên Thị"
	)
	search_input.text = ""
	search_input.text_changed.emit("")
	panel.select_place(pid52)

	# Switch EN -> VI live: verify BOTH GameQuery.known_places() AND PlacesPanel.refresh_locale()!
	loc.set_locale("vi")
	var known_vi: Array = GameQuery.known_places(s)
	var p52_vi: Dictionary = {}
	for raw_p in known_vi:
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.id) == pid52:
			p52_vi = pd
			break
	var dr52_vi: Dictionary = p52_vi.get("direct_route", {}) as Dictionary
	assert_eq(str(dr52_vi.get("gloss", "")), "Đường Đá Thiên Xu", "GameQuery switches direct_route gloss to VI")
	assert_true(str(dr52_vi.get("lore", "")).contains("cân công"), "GameQuery switches direct_route lore to VI")

	panel.refresh_locale()
	assert_true(
		route_lbl.text.contains("Tuyến đường: 0.5 mùa · Thiên Xu Thạch Đạo"),
		"VI RouteLabel updates live on refresh_locale(): " + route_lbl.text
	)
	assert_false(route_lbl.text.contains("ui.places."), "no raw .po key in VI RouteLabel")

	var card52_vi: Control = panel.row_of(pid52)
	var tip52_vi_txt: String = "\n".join(
		PackedStringArray(Array(Dictionary(card52_vi.get_meta(TooltipLayer.META, {})).get("lines", [])))
	)
	assert_true(tip52_vi_txt.contains("Tuyến chính:"), "VI tooltip updates heading to Tuyến chính:")
	assert_true(
		tip52_vi_txt.contains("Thiên Xu Thạch Đạo (Đường Đá Thiên Xu)"),
		"VI tooltip updates gloss live to Đường Đá Thiên Xu"
	)
	assert_true(tip52_vi_txt.contains("cân công"), "VI tooltip updates lore live to Vietnamese")
	assert_false(tip52_vi_txt.contains("Heavenly Pivot Stone Way"), "VI tooltip drops EN gloss after live toggle")


func test_diagram_view_carries_base_origin_and_plain_row_blank() -> void:
	var s := TestFixtures.cached_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"})
	var fm: Dictionary = GameQuery.formations(s)
	var known: Array = Array(fm.get("known", []))
	assert_true(not known.is_empty(), "formations known list includes Plain Row")
	var plain_row: Dictionary = known[0] as Dictionary
	assert_eq(str(plain_row.get("id", "x")), "", "first entry is Plain Row")
	assert_eq(str(Dictionary(plain_row.get("view", {})).get("origin", "x")), "", "Plain Row keeps blank origin")

	var cat: Array = GameQuery.formation_catalogue(s)
	assert_true(not cat.is_empty(), "formation_catalogue is non-empty")
	var first_diag: Dictionary = cat[0] as Dictionary
	assert_true(
		str(first_diag.get("origin", "")).strip_edges() != "",
		"GameQuery.diagram_view copies base origin onto diagram views: " + str(first_diag.get("id", ""))
	)
