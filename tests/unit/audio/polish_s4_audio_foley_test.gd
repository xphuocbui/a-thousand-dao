extends DaoTestSuite
## Unit tests for Stage 4 Wave 1 Bespoke Xianxia Foley & Contextual Ambience (`MP-37` / `SJ-07` + `SJ-11`):
## 1. All 10 new ElevenLabs Xianxia foley SFX cues exist on disk as valid OGGs, are registered in
##    `audio_config.json`, load in `AudioCatalog`, and play cleanly via `AudioCueRouter`.
## 2. All 4 new contextual ambience pools (`abode_sanctum`, `market_auction`, `tribulation_storm`,
##    `winter_peaks`) exist on disk as valid OGGs, load in `AudioCatalog`, and crossfade cleanly via
##    `AudioCueRouter`'s A/B ambience crossfader with zero orphans.
## 3. All 10 bespoke SFX cues route deterministically in `AudioCueRouter.resolve_action_cues` /
##    `resolve_event_cues`, and `AudioCueRouter.resolve_ambience_pool` handles all screen/season/region
##    priorities cleanly under `ADR-0006`.

const NEW_SFX_CUES: Array[String] = [
	"sfx_daodo_mark_allocate",
	"sfx_daodo_notable_unlock",
	"sfx_daodo_keystone_awaken",
	"sfx_way_unlock_guqin",
	"sfx_trade_spirit_stones",
	"sfx_sect_rank_bell",
	"sfx_dao_companion_guzheng",
	"sfx_refine_crack_fail",
	"sfx_talisman_brush_seal",
	"sfx_respec_meridian_clear",
]

const NEW_AMBIENCE_POOLS: Dictionary = {
	"abode_sanctum": "res://assets/audio/ambience/abode_sanctum/abode_sanctum_01.ogg",
	"market_auction": "res://assets/audio/ambience/market_auction/market_auction_01.ogg",
	"tribulation_storm": "res://assets/audio/ambience/tribulation_storm/tribulation_storm_01.ogg",
	"winter_peaks": "res://assets/audio/ambience/winter_peaks/winter_peaks_01.ogg",
}


static func _assert_valid_ogg_file(suite: DaoTestSuite, res_path: String) -> void:
	suite.assert_true(FileAccess.file_exists(res_path), "OGG file exists on disk: %s" % res_path)
	var fh: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	suite.assert_true(fh != null, "OGG file opens cleanly: %s" % res_path)
	if fh != null:
		var sz: int = fh.get_length()
		suite.assert_true(sz >= 2048, "OGG file is non-trivial (>= 2 KB): %s (%d B)" % [res_path, sz])
		var magic: PackedByteArray = fh.get_buffer(4)
		suite.assert_eq(magic.get_string_from_ascii(), "OggS", "OGG file has valid OggS header: %s" % res_path)
		fh.close()


func test_mp37_all_10_sfx_and_4_ambience_assets_exist_configure_and_discover() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config") as Dictionary
	var sfx_cues_cfg: Dictionary = (cfg.get("sfx", {}) as Dictionary).get("cues", {}) as Dictionary
	var amb_pools_cfg: Dictionary = (cfg.get("ambience", {}) as Dictionary).get("pools", {}) as Dictionary
	var cat := AudioCatalog.new(cfg)

	for cue_id in NEW_SFX_CUES:
		assert_true(sfx_cues_cfg.has(cue_id), "audio_config.json defines SFX cue '%s'" % cue_id)
		var expected_path: String = "res://assets/audio/sfx/%s.ogg" % cue_id
		_assert_valid_ogg_file(self, expected_path)
		var discovered: PackedStringArray = cat.sfx_cue_files(cue_id)
		assert_true(discovered.has(expected_path), "AudioCatalog discovers '%s' at %s" % [cue_id, expected_path])
		var stream: AudioStream = cat.load_stream(expected_path)
		assert_true(stream != null, "AudioCatalog loads AudioStream for '%s'" % cue_id)

	for pool_id in NEW_AMBIENCE_POOLS.keys():
		var pid: String = str(pool_id)
		var expected_amb_path: String = str(NEW_AMBIENCE_POOLS[pid])
		assert_true(amb_pools_cfg.has(pid), "audio_config.json defines ambience pool '%s'" % pid)
		_assert_valid_ogg_file(self, expected_amb_path)
		var amb_files: PackedStringArray = cat.ambience_files(pid)
		assert_true(amb_files.has(expected_amb_path), "AudioCatalog discovers ambience pool '%s'" % pid)
		var amb_stream: AudioStream = cat.load_stream(expected_amb_path)
		assert_true(amb_stream != null, "AudioCatalog loads AudioStream for ambience pool '%s'" % pid)


func test_mp37_audio_cue_router_wires_all_10_bespoke_sfx_cues() -> void:
	# 1. Đạo Đồ mark / notable / keystone tiers (single & batched tree_step + mastery + start)
	assert_eq(AudioCueRouter.resolve_action_cues("tree_step", {"ok": true}), ["sfx_daodo_mark_allocate"])
	assert_eq(
		AudioCueRouter.resolve_action_cues("tree_step", {"ok": true, "node_kind": "mark"}),
		["sfx_daodo_mark_allocate"]
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("tree_step", {"ok": true, "node_kind": "notable"}),
		["sfx_daodo_notable_unlock"]
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("tree_step", {"ok": true, "node_kinds": ["mark", "notable"]}),
		["sfx_daodo_notable_unlock"],
		"multi-node Đạo Đồ batch elevates cue to notable tier"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("tree_step", {"ok": true, "node_kind": "keystone"}),
		["sfx_daodo_keystone_awaken"]
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("tree_step", {"ok": true, "node_kinds": ["mark", "notable", "keystone"]}),
		["sfx_daodo_keystone_awaken"],
		"multi-node Đạo Đồ batch elevates cue to keystone tier"
	)
	assert_eq(AudioCueRouter.resolve_action_cues("tree_mastery_apply", {"ok": true}), ["sfx_daodo_notable_unlock"])
	assert_eq(
		AudioCueRouter.resolve_action_cues("tree_mastery_apply", {"ok": true, "node_kinds": ["mark", "keystone"]}),
		["sfx_daodo_keystone_awaken"],
		"Keystone + Mastery same-commit preserves sfx_daodo_keystone_awaken priority"
	)
	assert_eq(AudioCueRouter.resolve_action_cues("tree_choose_start", {"ok": true}), ["sfx_daodo_keystone_awaken"])

	# 2. Way unlock
	assert_eq(AudioCueRouter.resolve_action_cues("way_apply", {"ok": true}), ["sfx_way_unlock_guqin"])

	# 3. Spirit Stone trade
	for trade_act in [
		"buy_bulk",
		"sell_bulk",
		"buy_showcase",
		"commit_barter",
		"barter_tier1",
		"pawn_item",
		"collect_claim_box",
	]:
		assert_eq(
			AudioCueRouter.resolve_action_cues(trade_act, {"ok": true}),
			["sfx_trade_spirit_stones"],
			"trade action '%s' routes to sfx_trade_spirit_stones" % trade_act
		)

	# 4. Sect rank-up
	assert_eq(AudioCueRouter.resolve_action_cues("promote", {"ok": true}), ["sfx_sect_rank_bell"])

	# 5. Dao Companion bond
	assert_eq(
		AudioCueRouter.resolve_action_cues("interact", {"ok": true, "accepted": true, "bond": "dao_lu"}),
		["sfx_dao_companion_guzheng"],
		"accepted Dao Companion interaction plays sfx_dao_companion_guzheng"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("interact", {"ok": true, "accepted": false, "bond": "dao_lu"}),
		[],
		"refused Dao Companion interaction does not play bond guzheng"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues(
			"interact", {"ok": true, "accepted": true, "offer": {}, "price": 120, "item_id": "it_1"}
		),
		["sfx_trade_spirit_stones"],
		"person-to-person interact trade buy/sell plays sfx_trade_spirit_stones"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues(
			"interact", {"ok": true, "accepted": true, "offer": {}, "trade_action": "browse"}
		),
		[],
		"person-to-person trade browse does not play coin clink"
	)
	assert_eq(
		AudioCueRouter.resolve_event_cues([{"kind": "interaction_bond_dao_lu"}]),
		["sfx_dao_companion_guzheng"]
	)

	# 6. Refining crack failure (replaces generic setback)
	assert_eq(
		AudioCueRouter.resolve_action_cues("custom_forge", {"ok": true, "outcome_kind": "cracked_billet"}),
		["sfx_refine_crack_fail"]
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("tier_raise", {"ok": true, "outcome_kind": "safe_fail"}),
		["sfx_refine_crack_fail"]
	)

	# 7. Talisman brush & seal
	for tal_act in ["seal_phu_bao", "inscribe_talisman", "multi_begin", "multi_step", "slot_talisman"]:
		assert_eq(
			AudioCueRouter.resolve_action_cues(tal_act, {"ok": true}),
			["sfx_talisman_brush_seal"],
			"talisman sealing action '%s' routes to sfx_talisman_brush_seal" % tal_act
		)

	# 8. Meridian respec
	for respec_act in ["tree_unallocate", "side_tree_unallocate", "respec"]:
		assert_eq(
			AudioCueRouter.resolve_action_cues(respec_act, {"ok": true}),
			["sfx_respec_meridian_clear"],
			"respec action '%s' routes to sfx_respec_meridian_clear" % respec_act
		)

	# 9. Playback verification via live AudioCueRouter (all 10 cues emit sfx_cue_played with zero orphans)
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config") as Dictionary
	var cat := AudioCatalog.new(cfg)
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(router)
	router.set_rng_seed(404)
	router.setup(cat, cfg)

	var played: Array[String] = []
	router.sfx_cue_played.connect(func(cid: String): played.append(cid))
	for cue_id in NEW_SFX_CUES:
		assert_true(router.play_sfx(cue_id), "AudioCueRouter plays '%s' from disk cleanly" % cue_id)
	assert_eq(played, NEW_SFX_CUES, "all 10 new SFX cues emitted sfx_cue_played")
	remove_child(router)


func test_mp37_contextual_ambience_resolution_and_ab_crossfade_switching() -> void:
	# 1. Contextual priority & trigger matrix
	assert_eq(AudioCueRouter.resolve_ambience_pool({}), "map_default", "default context resolves map_default")
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"in_abode": true, "season": 3}),
		"abode_sanctum",
		"AbodeScreen resolves abode_sanctum over winter"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"in_market_auction": true, "season": 3}),
		"market_auction",
		"MarketWindow / AuctionHouse resolves market_auction over winter"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"in_tribulation": true, "in_abode": true, "in_market_auction": true}),
		"tribulation_storm",
		"TribulationScreen / tribulation fight overrides all other contexts"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 3}),
		"winter_peaks",
		"Winter season (season == 3) resolves winter_peaks"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "climate_band": "cold"}),
		"winter_peaks",
		"Cold northern climate_band resolves winter_peaks in summer"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "art_context": {"climate_band": "cold", "biome": "alpine_ridge"}}),
		"winter_peaks",
		"tile_land_details art_context cold climate_band resolves winter_peaks"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "temp_c": -4.0}),
		"winter_peaks",
		"Sub-freezing temp_c resolves winter_peaks"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "place_name": "Hàn Băng Cốc", "climate_band": "mild", "temp_c": 12.0}),
		"winter_peaks",
		"Exact cold Vietnamese word tokens ('Hàn', 'Băng') resolve winter_peaks"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "region_name": "Bắc Cực Sơn", "climate_band": "mild", "temp_c": 12.0}),
		"winter_peaks",
		"Bounded phrase 'Bắc Cực' resolves winter_peaks"
	)
	# Negative regression tests (P1-2 / P1-3): NO substring false positives on 'Thành' ('hàn') / 'ice', and NO sect_key bleed!
	for warm_place in ["Đào Thanh Thành", "Hồi Lan Thành", "Cổ Độ Thành", "Yên Ba Thành", "Nhàn Vân Quán", "Justice Peak", "Spice Bazaar"]:
		assert_eq(
			AudioCueRouter.resolve_ambience_pool({"season": 1, "place_name": warm_place, "climate_band": "mild", "temp_c": 18.0}),
			"map_default",
			"Warm place '%s' must NOT false-trigger winter_peaks" % warm_place
		)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "sect_key": "bang_tam", "place_name": "Yên Ba Thành", "climate_band": "mild", "temp_c": 19.0}),
		"map_default",
		"Băng Tâm disciple standing in a warm southern city in summer must hear map_default, NOT winter_peaks"
	)
	assert_eq(
		AudioCueRouter.resolve_ambience_pool({"season": 1, "climate_band": "mild", "temp_c": 18.0, "biome": "bamboo_forest"}),
		"map_default",
		"Temperate non-winter overworld resolves map_default"
	)

	# 2. Live A/B crossfade switching across all 5 pools with seamless loop=true & zero orphans
	var gd: GameData = game_data()
	var cfg: Dictionary = (gd.file("audio_config") as Dictionary).duplicate(true)
	var amb_cfg: Dictionary = (cfg.get("ambience", {}) as Dictionary).duplicate(true)
	amb_cfg["fade_sec"] = 0.2
	cfg["ambience"] = amb_cfg

	var cat := AudioCatalog.new(cfg)
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(router)
	router.set_rng_seed(77)
	router.setup(cat, cfg)

	var sequence: Array[String] = [
		"map_default",
		"abode_sanctum",
		"market_auction",
		"tribulation_storm",
		"winter_peaks",
		"map_default",
	]
	var prev_slot: int = router._ambience_active_slot
	for pool_id in sequence:
		assert_true(router.set_ambience(pool_id), "set_ambience('%s') loads real OGG bed cleanly" % pool_id)
		assert_eq(router.active_ambience_pool(), pool_id, "active_ambience_pool reports '%s'" % pool_id)
		assert_eq(router._ambience_active_slot, 1 - prev_slot, "A/B crossfade alternates slot for '%s'" % pool_id)
		prev_slot = router._ambience_active_slot
		var active_p: AudioStreamPlayer = router._ambience_players[prev_slot]
		assert_true(active_p.stream is AudioStreamOggVorbis, "loaded bed for '%s' is AudioStreamOggVorbis" % pool_id)
		if active_p.stream is AudioStreamOggVorbis:
			assert_true((active_p.stream as AudioStreamOggVorbis).loop, "ambience bed '%s' has loop=true" % pool_id)

	# Calling set_ambience with the already-active pool is a no-op (no unnecessary crossfade)
	var slot_steady: int = router._ambience_active_slot
	assert_true(router.set_ambience("map_default"), "redundant set_ambience returns true")
	assert_eq(router._ambience_active_slot, slot_steady, "redundant set_ambience keeps active slot unchanged")

	# Clean exit kills active crossfade tween and stops all players (zero orphans)
	remove_child(router)
	assert_true(router._ambience_tween == null, "_exit_tree cleans up ambience tween with zero orphans")
