extends DaoTestSuite
## Portraits (user decision 2026-11-24 "Set + special characters"; tools/asset-pipeline/portraits/gen_portraits.py):
## every bucket the game can ask for has its own painting (no fallback), every person of the fixed cast has theirs, the
## same person always gets the same face, and GameQuery.portrait_fields maps age, realm and sect to look, tier and dress.

const LOOKS := ["youth", "prime", "elder"]
const TIERS := ["low", "high"]
const _LOAD_BATCH := 64


func before() -> void:
	PortraitPicker.reset()


func after() -> void:
	PortraitPicker.reset()


func _dresses() -> Array:
	var out: Array = ["loose", "minor_chinh", "minor_trung", "minor_ma"]
	for s in Array(game_data().file("world_continent").great_sects):
		out.append(str(s.key))
	return out


func test_every_bucket_has_its_own_painting() -> void:
	var dresses: Array = _dresses()
	for sex in ["m", "f"]:
		for look in LOOKS:
			for dress in dresses:
				for tier in TIERS:
					var key: String = PortraitPicker.key_for({"id": "p1", "sex": sex, "look": look, "dress": dress, "tier": tier})
					assert_true(key.begins_with("type/%s_%s_%s_%s_" % [sex, look, dress, tier]), "%s %s %s %s -> %s" % [sex, look, dress, tier, key])


func test_every_person_of_the_fixed_cast_has_a_portrait() -> void:
	var people: Array = Array(game_data().file("world_history").people)
	var bad_keys: Array[String] = []
	var missing_textures: Array[String] = []
	var n: int = people.size()
	var use_threaded_preload: bool = false
	var start_i: int = 0
	if n > 0:
		# Probe the first cast portrait so we only fan out threaded preloads when imported .ctex assets exist.
		var first_key: String = str(people[0].key)
		var first_got: String = PortraitPicker.key_for({"cast": first_key, "sex": "m"})
		if first_got != "cast/" + first_key:
			bad_keys.append("%s -> %s" % [first_key, first_got])
		if PortraitPicker.texture_for({"cast": first_key}) != null:
			use_threaded_preload = true
		else:
			missing_textures.append(first_key)
		start_i = 1
	var i: int = start_i
	while i < n:
		var end_i: int = mini(i + _LOAD_BATCH, n)
		var batch_keys: Array[String] = []
		var batch_paths: Array[String] = []
		for j in range(i, end_i):
			var key: String = str(people[j].key)
			batch_keys.append(key)
			var got_key: String = PortraitPicker.key_for({"cast": key, "sex": "m"})
			if got_key != "cast/" + key:
				bad_keys.append("%s -> %s" % [key, got_key])
			if use_threaded_preload and got_key == "cast/" + key:
				var path: String = PortraitPicker.DIR + "cast/" + key + ".webp"
				if ResourceLoader.exists(path):
					batch_paths.append(path)
					ResourceLoader.load_threaded_request(path, "Texture2D")
		var preloaded: Array = []
		for path in batch_paths:
			preloaded.append(ResourceLoader.load_threaded_get(path))
		for key in batch_keys:
			if PortraitPicker.texture_for({"cast": key}) == null:
				missing_textures.append(key)
		preloaded.clear()
		i = end_i
	assert_eq(bad_keys, [], "every fixed-cast person maps to cast/<key> (%d mismatches)" % bad_keys.size())
	assert_eq(missing_textures, [], "every fixed-cast person has a loadable portrait texture (%d missing)" % missing_textures.size())


func test_a_named_character_without_a_painting_gets_the_placeholder_not_a_type_face() -> void:
	assert_eq(PortraitPicker.key_for({"cast": "no_such_person", "sex": "m", "look": "prime", "dress": "loose", "tier": "low", "id": "p1"}), "")
	assert_true(PortraitPicker.texture_for({"cast": "no_such_person", "sex": "m"}) == null, "null: the window shows PlaceholderArt")


func test_the_same_person_always_gets_the_same_face_and_others_spread() -> void:
	var f := {"sex": "m", "look": "youth", "dress": "loose", "tier": "low"}
	var seen: Dictionary = {}
	for i in 40:
		f["id"] = "p%d" % i
		var k: String = PortraitPicker.key_for(f)
		assert_eq(PortraitPicker.key_for(f), k, "stable")
		seen[k] = true
	assert_eq(seen.size(), 3, "the three faces of the commonest bucket are all used")


func test_portrait_fields_map_age_realm_and_sect() -> void:
	var gd := game_data()
	var young := GameQuery.portrait_fields(gd, {"id": "a", "gender": "female", "age": 16.0, "realm_index": 0}, {})
	assert_eq([young.sex, young.look, young.dress, young.tier], ["f", "youth", "loose", "low"])
	var old := GameQuery.portrait_fields(gd, {"id": "b", "age": 450.0, "realm_index": 2}, {"kind": "great", "key": "thuy_vi"})
	assert_eq([old.sex, old.look, old.dress, old.tier], ["m", "elder", "thuy_vi", "high"], "450 of Kết Đan's 500 years looks old")
	var minor := GameQuery.portrait_fields(gd, {"id": "c", "age": 90.0, "realm_index": 1}, {"kind": "minor", "alignment": "ma"})
	assert_eq([minor.look, minor.dress, minor.tier], ["prime", "minor_ma", "low"])
