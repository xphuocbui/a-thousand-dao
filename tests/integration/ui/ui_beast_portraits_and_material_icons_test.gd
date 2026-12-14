extends DaoTestSuite
## Integration tests for Phase D art assets:
## - 21 authored Spirit Beast portraits (assets/portraits/cast/<key>.webp, 1024x1536)
##   wired through portraits.json["cast"], PortraitPicker, GameQuery.beast_portrait_path,
##   GameQuery.beasts snapshot, and BeastsWindow top-cropped aspect-fill frames (preserving
##   PlaceholderArt for wild/unpainted beasts).
## - 25 refining/crafting material icons (assets/icons/items/material_<id>.png, 128x128),
##   including all 12 newer refining materials, wired through GameQuery.item_icon.

const _BeastsWindow := preload("res://src/ui/windows/beasts_window.gd")
const _BeastsWindowScene := preload("res://src/ui/windows/beasts_window.tscn")


func _add_to_tree(n: Control) -> Control:
	add_child(n)
	return auto_free(n) as Control


func _find_texture_rect(root: Node) -> TextureRect:
	if root == null:
		return null
	for n in root.find_children("*", "TextureRect", true, false):
		var tr := n as TextureRect
		if tr != null:
			return tr
	return null


func test_all_21_authored_spirit_beasts_portraits_and_lookup() -> void:
	var gd := game_data()
	var beasts: Array = Array(gd.file("world_history").get("beasts", []))
	assert_int(beasts.size()).is_equal(44)

	var pj_raw: String = FileAccess.get_file_as_string("res://assets/portraits/portraits.json")
	var pj: Variant = JSON.parse_string(pj_raw)
	assert_bool(pj is Dictionary).is_true()
	var cast_list: Array = Array((pj as Dictionary).get("cast", []))
	var cast_set: Dictionary = {}
	for k in cast_list:
		cast_set[str(k)] = true

	var icon_cache: Dictionary = {}
	var painted_count: int = 0
	for raw_b in beasts:
		assert_bool(raw_b is Dictionary).is_true()
		var b: Dictionary = raw_b as Dictionary
		var key: String = str(b.get("key", ""))
		assert_str(key).is_not_empty()

		if not cast_set.has(key):
			var explicit_pp: String = str(b.get("portrait_path", ""))
			if explicit_pp != "":
				assert_bool(ResourceLoader.exists(explicit_pp)).is_true()
				assert_str(GameQuery.beast_portrait_path({"cast_key": key, "portrait_path": explicit_pp}, icon_cache)).is_equal(explicit_pp)
			else:
				# Unpainted Sprint 2A D3 beasts cleanly fall back to PlaceholderArt ("") until painted.
				assert_str(GameQuery.beast_portrait_path({"cast_key": key}, icon_cache)).is_equal("")
			continue

		painted_count += 1
		# (b) ResourceLoader.exists & loads as valid 1024x1536 Texture2D
		var expected_path: String = "res://assets/portraits/cast/%s.webp" % key
		assert_bool(ResourceLoader.exists(expected_path)).is_true()
		var tex: Texture2D = load(expected_path) as Texture2D
		assert_object(tex).is_not_null()
		assert_int(tex.get_width()).is_equal(1024)
		assert_int(tex.get_height()).is_equal(1536)

		# (c) PortraitPicker resolves {"cast": key}
		var picked: Texture2D = PortraitPicker.texture_for({"cast": key})
		assert_object(picked).is_not_null()
		assert_int(picked.get_width()).is_equal(1024)
		assert_int(picked.get_height()).is_equal(1536)

		# (d) GameQuery.beast_portrait_path resolves via cast_key or key
		assert_str(GameQuery.beast_portrait_path({"cast_key": key}, icon_cache)).is_equal(expected_path)
		assert_str(GameQuery.beast_portrait_path({"key": key}, icon_cache)).is_equal(expected_path)
		assert_str(GameQuery.beast_portrait_path({"cast_key": "", "key": key}, icon_cache)).is_equal(expected_path)

	assert_int(painted_count).is_equal(36)

	# (e) PlaceholderArt invariant: unpainted/wild beast returns ""
	assert_str(GameQuery.beast_portrait_path({"id": "wild_1"}, icon_cache)).is_equal("")
	assert_str(GameQuery.beast_portrait_path({"id": "wild_2", "portrait_path": "res://assets/portraits/cast/nonexistent_beast.webp"}, icon_cache)).is_equal("")
	# Explicit existing portrait_path takes precedence
	var explicit_p: String = "res://assets/portraits/cast/tieu_loan.webp"
	assert_str(GameQuery.beast_portrait_path({"portrait_path": explicit_p, "cast_key": "thanh_dien"}, icon_cache)).is_equal(explicit_p)


func test_beasts_window_renders_authored_portraits_and_wild_placeholder() -> void:
	var w: _BeastsWindow = _BeastsWindowScene.instantiate() as _BeastsWindow
	assert_object(w).is_not_null()
	_add_to_tree(w)

	var v: Dictionary = _BeastsWindow.sample_view()
	var beasts_arr: Array = Array(v.get("beasts", []))
	assert_int(beasts_arr.size()).is_greater_equal(4)

	# Wire authored beasts thanh_dien and tieu_loan; keep wild wolf mapped to wolf_hound
	# and leave b_hatch (turtle_drake) as an unmapped wild family fallback.
	var b0: Dictionary = beasts_arr[0] as Dictionary
	b0["id"] = "b_tieu_loan"
	b0["key"] = "tieu_loan"
	b0["is_authored"] = true
	b0["name"] = "Tiểu Loan"
	b0["display_name"] = "Tiểu Loan"
	b0["portrait_path"] = GameQuery.beast_portrait_path({"cast_key": "tieu_loan"})

	var b1: Dictionary = beasts_arr[1] as Dictionary
	b1["id"] = "b_thanh_dien"
	b1["key"] = "thanh_dien"
	b1["is_authored"] = true
	b1["name"] = "Thanh Điện"
	b1["display_name"] = "Thanh Điện"
	b1["portrait_path"] = GameQuery.beast_portrait_path({"cast_key": "thanh_dien"})

	var b2: Dictionary = beasts_arr[2] as Dictionary
	b2["id"] = "b_wild_wolf"
	b2["key"] = ""
	b2["family_id"] = "wolf_hound"
	b2["is_authored"] = false
	b2["portrait_path"] = GameQuery.beast_portrait_path({"id": "wild_1"})

	var b3: Dictionary = beasts_arr[3] as Dictionary
	assert_str(str(b3.get("id", ""))).is_equal("b_hatch")
	assert_str(str(b3.get("family_id", ""))).is_equal("turtle_drake")

	w.compact = false
	w.layout_w = 1920.0
	w.show_view(v, "beasts", false)

	# 1. Authored beasts render authored cast portraits (top-cropped AtlasTexture, NOT PlaceholderArt)
	assert_str(w.resolve_beast_portrait_path(b0)).is_equal("res://assets/portraits/cast/tieu_loan.webp")
	assert_str(w.resolve_beast_portrait_path(b1)).is_equal("res://assets/portraits/cast/thanh_dien.webp")
	for bid in ["b_tieu_loan", "b_thanh_dien"]:
		var thumb_frame: Control = w.find_child("BeastThumb_" + bid, true, false) as Control
		assert_object(thumb_frame).is_not_null()
		var thumb_tr: TextureRect = _find_texture_rect(thumb_frame)
		assert_object(thumb_tr).is_not_null()
		assert_object(thumb_tr.texture).is_not_null()
		assert_bool(PlaceholderArt.is_placeholder(thumb_tr.texture)).is_false()
		assert_int(thumb_tr.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
		assert_bool(thumb_tr.texture is AtlasTexture).is_true()
		var at := thumb_tr.texture as AtlasTexture
		assert_float(at.region.position.y).is_equal(0.0)
		assert_float(at.region.size.x).is_equal(1024.0)
		assert_float(at.region.size.y).is_equal_approx(1024.0, 2.0)

	# Detail portrait for tieu_loan (112x140 -> inner 106x134): real top-cropped AtlasTexture
	w.select_companion("beast", "b_tieu_loan")
	var detail_frame: Control = w.find_child("BeastDetailPortrait", true, false) as Control
	assert_object(detail_frame).is_not_null()
	var detail_tr: TextureRect = _find_texture_rect(detail_frame)
	assert_object(detail_tr).is_not_null()
	assert_bool(PlaceholderArt.is_placeholder(detail_tr.texture)).is_false()
	assert_int(detail_tr.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	assert_bool(detail_tr.texture is AtlasTexture).is_true()
	var detail_at := detail_tr.texture as AtlasTexture
	assert_float(detail_at.region.position.y).is_equal(0.0)
	assert_float(detail_at.region.size.y).is_less(1536.0)

	# Detail portrait for thanh_dien: real non-placeholder texture
	w.select_companion("beast", "b_thanh_dien")
	var detail_td: TextureRect = _find_texture_rect(w.find_child("BeastDetailPortrait", true, false))
	assert_object(detail_td).is_not_null()
	assert_bool(PlaceholderArt.is_placeholder(detail_td.texture)).is_false()

	# 2. Wild beast with a mapped family (b_wild_wolf -> wolf_hound) renders its Tier A2 family portrait
	assert_str(w.resolve_beast_portrait_path(b2)).is_equal("res://assets/portraits/beasts/family_wolf_hound.webp")
	var wild_thumb_tr: TextureRect = _find_texture_rect(w.find_child("BeastThumb_b_wild_wolf", true, false))
	assert_object(wild_thumb_tr).is_not_null()
	assert_bool(PlaceholderArt.is_placeholder(wild_thumb_tr.texture)).is_false()
	assert_int(wild_thumb_tr.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_COVERED)

	w.select_companion("beast", "b_wild_wolf")
	var wild_detail_tr: TextureRect = _find_texture_rect(w.find_child("BeastDetailPortrait", true, false))
	assert_object(wild_detail_tr).is_not_null()
	assert_bool(PlaceholderArt.is_placeholder(wild_detail_tr.texture)).is_false()
	assert_int(wild_detail_tr.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_COVERED)

	# 3. Unmapped wild beast family (b_hatch / turtle_drake) still safely falls back to PlaceholderArt
	assert_str(w.resolve_beast_portrait_path(b3)).is_equal("")
	var unmapped_thumb_tr: TextureRect = _find_texture_rect(w.find_child("BeastThumb_b_hatch", true, false))
	assert_object(unmapped_thumb_tr).is_not_null()
	assert_bool(PlaceholderArt.is_placeholder(unmapped_thumb_tr.texture)).is_true()
	assert_int(unmapped_thumb_tr.stretch_mode).is_equal(TextureRect.STRETCH_TILE)

	w.select_companion("beast", "b_hatch")
	var unmapped_detail_tr: TextureRect = _find_texture_rect(w.find_child("BeastDetailPortrait", true, false))
	assert_object(unmapped_detail_tr).is_not_null()
	assert_bool(PlaceholderArt.is_placeholder(unmapped_detail_tr.texture)).is_true()
	assert_int(unmapped_detail_tr.stretch_mode).is_equal(TextureRect.STRETCH_TILE)

	# 4. Spirit Insect colonies: all 8 canonical species resolve and render real icons (zero PlaceholderArt)
	var all_insect_species: PackedStringArray = [
		"thiet_khai",
		"han_tam",
		"huyet_sat",
		"xich_diem",
		"loi_cham",
		"thon_linh",
		"bich_doc",
		"u_anh",
	]
	for sid in all_insect_species:
		var expected_icon: String = "res://assets/icons/insects/%s.png" % sid
		assert_str(w.resolve_insect_icon_path({"species_id": sid})).is_equal(expected_icon)
		assert_str(w.resolve_insect_icon_path({"species": sid})).is_equal(expected_icon)
		assert_bool(ResourceLoader.exists(expected_icon)).is_true()
		var icon_tex: Texture2D = load(expected_icon) as Texture2D
		assert_object(icon_tex).is_not_null()
		assert_int(icon_tex.get_width()).is_equal(128)
		assert_int(icon_tex.get_height()).is_equal(128)
	assert_str(w.resolve_insect_icon_path({"species_id": "unknown_insect"})).is_equal("")

	w.show_view(v, "insects", false)
	for cid in ["col_1", "col_2", "col_3", "col_4"]:
		var col_thumb_tr: TextureRect = _find_texture_rect(w.find_child("ColonyThumb_" + cid, true, false))
		assert_object(col_thumb_tr).is_not_null()
		assert_object(col_thumb_tr.texture).is_not_null()
		assert_bool(PlaceholderArt.is_placeholder(col_thumb_tr.texture)).is_false()
		assert_int(col_thumb_tr.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)

	for cid in ["col_1", "col_2"]:
		w.select_companion("colony", cid)
		var col_detail_tr: TextureRect = _find_texture_rect(w.find_child("ColonyDetailIcon", true, false))
		assert_object(col_detail_tr).is_not_null()
		assert_object(col_detail_tr.texture).is_not_null()
		assert_bool(PlaceholderArt.is_placeholder(col_detail_tr.texture)).is_false()
		assert_int(col_detail_tr.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_CENTERED)


func test_game_query_beasts_snapshot_resolves_authored_and_wild_portraits() -> void:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	s.db = WorldDB.new()
	var loc_id: String = s.db.add("places", {
		"name": "Thanh Vân Cốc",
		"kind": "wild",
		"density": 1.0,
		"danger": 1,
		"tile": [5, 5],
	})
	var p := Character.new()
	p.id = "p_beast_hero"
	p.name = "Lâm Thanh"
	p.gender = "male"
	p.origin = "tan_tu"
	p.realm_index = 2
	p.stage = 0
	p.location_id = loc_id
	p.home_id = loc_id
	s.player = p

	var authored_id: String = s.db.add("people", {
		"name": "Tiểu Loan",
		"cast_key": "tieu_loan",
		"key": "tieu_loan",
		"is_beast": true,
		"is_authored": true,
		"alive": true,
		"owner_id": p.id,
		"location_id": loc_id,
		"realm_index": 1,
		"stage": 1,
		"family_id": "wind_falcon",
		"element": "moc",
		"loyalty": 85,
		"active_in_combat": true,
	})
	var wild_id: String = s.db.add("people", {
		"name": "Dã Linh Lang",
		"is_beast": true,
		"is_authored": false,
		"alive": true,
		"owner_id": p.id,
		"location_id": loc_id,
		"realm_index": 0,
		"stage": 0,
		"family_id": "shadow_wolf",
		"element": "thuy",
		"loyalty": 70,
		"active_in_combat": true,
	})
	p.beasts = [authored_id, wild_id]
	s.db.put("people", p.to_dict())
	s._wire()
	s.sync_player()

	var bv: Dictionary = GameQuery.beasts(s)
	var by_id: Dictionary = {}
	for raw_b in Array(bv.get("beasts", [])):
		if raw_b is Dictionary:
			by_id[str((raw_b as Dictionary).get("id", ""))] = raw_b

	assert_bool(by_id.has(authored_id)).is_true()
	assert_str(str((by_id[authored_id] as Dictionary).get("portrait_path", ""))).is_equal("res://assets/portraits/cast/tieu_loan.webp")
	assert_bool(by_id.has(wild_id)).is_true()
	assert_str(str((by_id[wild_id] as Dictionary).get("portrait_path", ""))).is_equal("")
	s.shutdown()


func test_all_25_materials_icons_resolve_and_load_128x128() -> void:
	var gd := game_data()
	var mats: Array = Array(gd.file("items_materials").get("materials", []))
	assert_int(mats.size()).is_equal(25)

	var newer_12: PackedStringArray = [
		"huyen_thiet",
		"han_thiet",
		"huyen_bang_thach",
		"yeu_vuong_cot",
		"thien_hoa_tinh",
		"thien_thuy_ngoc",
		"cuu_u_hoang_thach",
		"hoa_hinh_yeu_dan",
		"yeu_dan_kim",
		"yeu_hon_tinh",
		"huyen_bang_tinh",
		"hau_tho_tinh",
	]
	var seen_ids: Dictionary = {}
	var icon_cache: Dictionary = {}

	for raw_m in mats:
		assert_bool(raw_m is Dictionary).is_true()
		var m: Dictionary = raw_m as Dictionary
		var mid: String = str(m.get("id", ""))
		assert_str(mid).is_not_empty()
		seen_ids[mid] = true

		var expected_path: String = "res://assets/icons/items/material_%s.png" % mid
		var resolved: String = GameQuery.item_icon({"kind": "material", "template": mid}, icon_cache)
		assert_str(resolved).is_equal(expected_path)
		assert_bool(ResourceLoader.exists(resolved)).is_true()

		var tex: Texture2D = load(resolved) as Texture2D
		assert_object(tex).is_not_null()
		assert_int(tex.get_width()).is_equal(128)
		assert_int(tex.get_height()).is_equal(128)

	for nid in newer_12:
		assert_bool(seen_ids.has(nid)).is_true()
