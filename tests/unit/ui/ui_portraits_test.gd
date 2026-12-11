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
	var young_edge := GameQuery.portrait_fields(gd, {"id": "a2", "gender": "female", "age": 23.0, "realm_index": 0}, {})
	assert_eq(str(young_edge.look), "youth", "age 23 (< 24) stays youth")
	assert_false(bool(young_edge.aged_old))
	var prime_start := GameQuery.portrait_fields(gd, {"id": "a3", "gender": "female", "age": 24.0, "realm_index": 0}, {})
	assert_eq(str(prime_start.look), "prime", "age 24 (20% of 120) enters prime")
	assert_false(bool(prime_start.aged_old))
	var prime_90 := GameQuery.portrait_fields(gd, {"id": "b0", "age": 450.0, "realm_index": 2}, {"kind": "great", "key": "thuy_vi"})
	assert_eq([prime_90.sex, prime_90.look, prime_90.dress, prime_90.tier], ["m", "prime", "thuy_vi", "high"], "450 of Kết Đan's 500 years (90%) stays prime")
	assert_false(bool(prime_90.aged_old))
	var old := GameQuery.portrait_fields(gd, {"id": "b", "age": 465.0, "realm_index": 2}, {"kind": "great", "key": "thuy_vi"})
	assert_eq([old.sex, old.look, old.dress, old.tier], ["m", "elder", "thuy_vi", "high"], "465 of Kết Đan's 500 years (93%) looks old")
	assert_true(bool(old.aged_old))
	var sticky_old := GameQuery.portrait_fields(gd, {"id": "b2", "age": 112.0, "realm_index": 1, "aged_old": true}, {})
	assert_eq(str(sticky_old.look), "elder", "aged_old=true stays elder even after breakthrough lowers lifespan_frac")
	assert_true(bool(sticky_old.aged_old))
	var minor := GameQuery.portrait_fields(gd, {"id": "c", "age": 90.0, "realm_index": 1}, {"kind": "minor", "alignment": "ma"})
	assert_eq([minor.look, minor.dress, minor.tier], ["prime", "minor_ma", "low"])


func test_query_market_auction_and_barter_portraits_and_sample_views_have_zero_placeholders() -> void:
	var s: GameSession = cached_session(4242, {"ratings_enabled": false})
	var cast_npc_id: String = ""
	var proc_npc_id: String = ""
	for raw_p in s.db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == s.player.id:
			continue
		if str(p.get("cast_key", "")) != "":
			if cast_npc_id == "":
				cast_npc_id = pid
		elif proc_npc_id == "":
			proc_npc_id = pid
		if cast_npc_id != "" and proc_npc_id != "":
			break
	assert_true(cast_npc_id != "" and proc_npc_id != "", "found both a cast NPC and a procedural NPC in live WorldDB")

	# 1. Live GameQuery.barter_view populates portrait cleanly & read-only for both cast and procedural NPCs
	var before_dict: String = JSON.stringify(s.to_dict())
	var before_rng: int = s.rng.state
	for nid in [cast_npc_id, proc_npc_id]:
		var bv: Dictionary = GameQuery.barter_view(s, nid)
		assert_true(bool(bv.get("ok", false)), "barter_view ok for %s" % nid)
		var bport: Dictionary = Dictionary(bv.get("portrait", {}))
		assert_false(bport.is_empty(), "barter_view populates non-empty portrait for %s" % nid)
		assert_true(PortraitPicker.texture_for(bport) != null, "barter_view portrait resolves a real texture for %s" % nid)
	assert_eq(s.rng.state, before_rng, "barter_view draws 0 RNG")
	assert_eq(JSON.stringify(s.to_dict()), before_dict, "barter_view leaves WorldDB/session bit-identical")

	# 2. Live GameQuery.auction_view populates portrait on every bidder (cast + procedural) cleanly & read-only
	var auc_id: String = "auc_portrait_regression_test"
	s.db.put(MarketAuctions.TABLE, {
		"id": auc_id,
		"place_id": s.player.location_id,
		"place_name": "Test Venue",
		"place_kind": "great_seat",
		"is_great_seat": true,
		"status": "open",
		"announce_season": s.season_index(),
		"fire_season": s.season_index(),
		"lots": [],
		"live_state": {
			"active": true,
			"lot_idx": 0,
			"leader_id": cast_npc_id,
			"current_bid": 500,
			"bidders": [
				{"npc_id": cast_npc_id, "name": "Cast Bidder", "sect_id": "", "sect_rank": "", "passed": false},
				{"npc_id": proc_npc_id, "name": "Proc Bidder", "sect_id": "", "sect_rank": "", "passed": false},
			],
			"log": [],
		},
		"resolved_lots": [],
	})
	var auc_before_dict: String = JSON.stringify(s.to_dict())
	var auc_before_rng: int = s.rng.state
	var av: Dictionary = GameQuery.auction_view(s, auc_id)
	var live_bidders: Array = Array(Dictionary(av.get("live_state", {})).get("bidders", []))
	assert_eq(live_bidders.size(), 2, "auction_view preserves both bidders")
	for raw_b in live_bidders:
		var b: Dictionary = raw_b as Dictionary
		var port: Dictionary = Dictionary(b.get("portrait", {}))
		assert_false(port.is_empty(), "auction_view bidder %s has non-empty portrait" % str(b.get("npc_id", "")))
		assert_true(PortraitPicker.texture_for(port) != null, "auction_view bidder %s portrait resolves texture" % str(b.get("npc_id", "")))
	assert_true(str(Dictionary(live_bidders[0].get("portrait", {})).get("cast", "")) != "", "cast bidder gets cast portrait key")
	assert_eq(str(Dictionary(live_bidders[1].get("portrait", {})).get("cast", "")), "", "procedural bidder uses type bucket")
	assert_eq(s.rng.state, auc_before_rng, "auction_view draws 0 RNG")
	assert_eq(JSON.stringify(s.to_dict()), auc_before_dict, "auction_view leaves WorldDB/session bit-identical")

	# 3. AuctionHouse.sample_view() and BarterWindow.sample_view() render 0 placeholder portrait medallions
	var ah: AuctionHouse = auto_free(AuctionHouse.new())
	ah.cfg = game_data().file("ui_windows")
	add_child(ah)
	ah.show_view(AuctionHouse.sample_view("live", "plain"), "", false)
	for bnid in ["npc_ly", "npc_tran", "npc_mac", "npc_to"]:
		var rival_row: Control = ah.find_child("RivalBidder_" + bnid, true, false) as Control
		assert_true(rival_row != null, "AuctionHouse renders RivalBidder_%s" % bnid)
		var rival_medals: Array = rival_row.find_children("*", "TextureRect", true, false).filter(
			func(n: Node) -> bool:
				var tr_n := n as TextureRect
				return tr_n != null and (tr_n.material is ShaderMaterial or tr_n.custom_minimum_size.x >= 28.0)
		)
		assert_eq(rival_medals.size(), 1, "RivalBidder_%s renders 1 portrait medallion" % bnid)
		var tr := rival_medals[0] as TextureRect
		assert_false(bool(tr.get_meta("placeholder", false)), "AuctionHouse bidder %s medallion is not PlaceholderArt" % bnid)
		assert_false(str(tr.get_meta(TooltipLayer.META, "")).contains("PLACEHOLDER"), "AuctionHouse bidder %s medallion has no PLACEHOLDER tooltip" % bnid)
		assert_true(tr.texture != null and tr.texture != PlaceholderArt.texture(), "AuctionHouse bidder %s medallion has real Texture2D" % bnid)

	var bw: BarterWindow = auto_free(BarterWindow.new())
	bw.cfg = game_data().file("ui_windows")
	add_child(bw)
	bw.show_view(BarterWindow.sample_view("plain", false, 18), "tier2", false)
	var npc_med: TextureRect = bw.find_child("NpcMedallion", true, false) as TextureRect
	assert_true(npc_med != null, "BarterWindow renders NpcMedallion")
	assert_false(bool(npc_med.get_meta("placeholder", false)), "BarterWindow sample_view NpcMedallion is not PlaceholderArt")
	assert_false(str(npc_med.get_meta(TooltipLayer.META, "")).contains("PLACEHOLDER"), "BarterWindow NpcMedallion has no PLACEHOLDER tooltip")
	assert_true(npc_med.texture != null and npc_med.texture != PlaceholderArt.texture(), "BarterWindow NpcMedallion has real Texture2D")
	s.shutdown()

