extends DaoTestSuite
## Stage 2 Swarm 3 (MP-14 Companion Half + MP-26 Combat Half) regression suite:
## - FighterCompiler.compile_companions() emits `family` and `species` on `side_info_companions`
## - CombatSfxMixer resolves all canonical beast families, insect species, and Sprint 2-3 / wild
##   authored Spirit Beasts without falling back to `beast_generic`
## - FightVfxLayer._resolve_companion_sprite_key() maps Sprint 2-3 beasts (`swallow`, `petrel`,
##   `jay`, `carp`, `moth`, `mare`) to thematic phantom strike sprites
## - FightVfxLayer.play_ko_climax() skips the 4x4 flipbook under `reduced_motion` and spawns a
##   zero-orphan static flash/fade instead
## - vfx_recipes.json["wards"] activates all 10/10 painted ward silhouette styles
## - CombatSfxMixer.play_mechanic_cue() & FightHudTelegraphs.detect_telegraph_transitions() wire
##   audible stings using shipped combat stems with mute/scrub/cooldown safety


func _make_stage_anchors() -> Dictionary:
	var root: Control = auto_free(Control.new())
	root.size = Vector2(1280, 420)
	add_child(root)
	var make_ctl := func(n: String, pos: Vector2, sz: Vector2) -> Control:
		var c := Control.new()
		c.name = n
		c.position = pos
		c.size = sz
		root.add_child(c)
		return c
	return {
		"vfx_stage": make_ctl.call("VfxStage", Vector2.ZERO, Vector2(1280, 420)),
		"domain_backdrop": make_ctl.call("DomainBackdropLayer", Vector2.ZERO, Vector2(1280, 420)),
		"portrait_a": make_ctl.call("PortraitAnchorA", Vector2(40, 80), Vector2(200, 250)),
		"portrait_b": make_ctl.call("PortraitAnchorB", Vector2(1040, 80), Vector2(200, 250)),
		"ward_ring_a": make_ctl.call("WardRingAnchorA", Vector2(16, 56), Vector2(248, 298)),
		"ward_ring_b": make_ctl.call("WardRingAnchorB", Vector2(1016, 56), Vector2(248, 298)),
		"sidekick_a": make_ctl.call("SidekickAnchorA", Vector2(240, 260), Vector2(64, 64)),
		"sidekick_b": make_ctl.call("SidekickAnchorB", Vector2(976, 260), Vector2(64, 64)),
		"ribbon_layer": make_ctl.call("CalligraphyRibbonLayer", Vector2.ZERO, Vector2(1280, 72)),
		"cutin_layer": make_ctl.call("Tier3CutInLayer", Vector2.ZERO, Vector2(1280, 420)),
		"link_overlay": make_ctl.call("LinkOverlay", Vector2.ZERO, Vector2(1280, 420)),
		"float_overlay": make_ctl.call("FloatNumOverlay", Vector2.ZERO, Vector2(1280, 420)),
	}


func test_compile_companions_emits_family_and_species() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var owner := Character.new()
	owner.id = "npc_s2_comp_owner"
	owner.name = "Ngự Thú Tôn Giả"
	owner.realm_index = 2
	owner.stage = 0

	var bid: String = db.add("people", {
		"name": "Bạch Nha",
		"alive": true,
		"is_beast": true,
		"owner_id": owner.id,
		"active_in_combat": true,
		"realm_index": 2,
		"stage": 0,
		"loyalty": 100,
		"is_natal": true,
		"natal_seasons": 4,
		"injured_seasons": 0,
		"family_id": "wolf_hound",
		"species": "northern white frost-wolf (tuyết lang)",
		"tags": ["wolf", "mount"],
	})
	owner.beasts = [bid]
	owner.insect_colonies.append({
		"id": "col_s2_01",
		"species_id": "thiet_khai",
		"tier": 1,
		"count": 120,
		"mode": "maintain",
		"deploy_count": 120,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": false,
		"evolve_insight_pp": 0.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
	})

	var sheet := StatSheet.build(owner, gd, db, TestFixtures.tree())
	var cc: Dictionary = FighterCompiler.compile_companions(owner, gd, db, sheet)
	var side_comps: Array = Array(cc.get("side_info_companions", []))
	assert_eq(side_comps.size(), 2, "Both Spirit Beast and Insect Colony compiled into side_info_companions")

	var found_beast: Dictionary = {}
	var found_swarm: Dictionary = {}
	for raw_sc in side_comps:
		if raw_sc is Dictionary:
			var sc: Dictionary = raw_sc as Dictionary
			if str(sc.get("kind", "")) == "beast":
				found_beast = sc
			elif str(sc.get("kind", "")) == "swarm":
				found_swarm = sc

	assert_false(found_beast.is_empty(), "Beast side_info_companions entry present")
	assert_eq(str(found_beast.get("family", "")), "wolf_hound", "Beast emits canonical family_id")
	assert_eq(
		str(found_beast.get("species", "")),
		"northern white frost-wolf (tuyết lang)",
		"Beast emits authored species string"
	)

	assert_false(found_swarm.is_empty(), "Swarm side_info_companions entry present")
	assert_eq(str(found_swarm.get("species", "")), "thiet_khai", "Colony emits species_id")
	assert_eq(str(found_swarm.get("family", "")), "insect_swarm", "Colony emits family marker")


func test_combat_sfx_mixer_resolves_all_companion_families_species_and_sprint23_beasts() -> void:
	var gd: GameData = game_data()
	var sfx_doc: Dictionary = gd.file("sfx_recipes")
	var lt_cfg: Dictionary = gd.file("creatures_linh_thu")
	var tr_cfg: Dictionary = gd.file("creatures_linh_trung")
	var wh_cfg: Dictionary = gd.file("world_history")

	var mixer: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	add_child(mixer)
	mixer.configure(sfx_doc, null)
	mixer.set_cooldown_ms(0)

	# 1. All 8 canonical Spirit Beast families resolve with zero generic fallback even with opaque DB IDs.
	var families: Dictionary = lt_cfg.get("beast_families", {}) as Dictionary
	assert_true(families.size() >= 8, "creatures_linh_thu defines >= 8 beast families")
	for raw_fid in families:
		var fid: String = str(raw_fid)
		var res: Dictionary = mixer.play_companion_strike(
			"beast:p999", false, {"family": fid, "species": "", "name": "Renamed Beast", "tags": ["companion", "beast"]}
		)
		assert_true(bool(res.get("played", false)), "Family '%s' companion strike plays" % fid)
		var rkey: String = str(res.get("resolved_key", ""))
		assert_eq(rkey, fid, "Opaque beast ID with family '%s' resolves to '%s' (got '%s')" % [fid, fid, rkey])
		var stem_path: String = "res://assets/audio/sfx/%s.ogg" % str(res.get("stem", ""))
		assert_true(FileAccess.file_exists(stem_path), "Resolved family stem exists on disk: %s" % stem_path)

	# 2. All 8 canonical Spirit Insect species resolve with zero generic fallback even with opaque colony IDs.
	var species_map: Dictionary = tr_cfg.get("species", {}) as Dictionary
	assert_eq(species_map.size(), 8, "creatures_linh_trung defines 8 insect species")
	for raw_sid in species_map:
		var sid: String = str(raw_sid)
		var res_i: Dictionary = mixer.play_companion_strike(
			"colony:c42", true, {"kind": "swarm", "family": "insect_swarm", "species": sid, "tags": ["companion", "insect", "swarm", sid]}
		)
		assert_true(bool(res_i.get("played", false)), "Insect species '%s' plays" % sid)
		assert_eq(str(res_i.get("resolved_key", "")), sid, "Opaque colony ID with species '%s' resolves to '%s'" % [sid, sid])
		var stem_p_i: String = "res://assets/audio/sfx/%s.ogg" % str(res_i.get("stem", ""))
		assert_true(FileAccess.file_exists(stem_p_i), "Resolved insect stem exists on disk: %s" % stem_p_i)

	# 3. Every authored Spirit Beast in world_history.json (including Sprint 2-3 + wild beasts)
	#    resolves to a curated stem (never beast_generic).
	var authored_beasts: Array = Array(wh_cfg.get("beasts", []))
	assert_true(authored_beasts.size() >= 36, "world_history has >= 36 authored Spirit Beasts")
	var generic_beasts: Array[String] = []
	for raw_b in authored_beasts:
		if not (raw_b is Dictionary):
			continue
		var bd: Dictionary = raw_b as Dictionary
		var sp_str: String = str(bd.get("species", ""))
		var b_tags: Array = Array(bd.get("tags", []))
		var fid_inferred: String = BeastKeeper.infer_family(lt_cfg, b_tags)
		var rkey_b: String = mixer.resolve_companion_key(
			"beast:b_live", false, {"family": fid_inferred, "species": sp_str, "tags": b_tags}
		)
		if rkey_b == "beast_generic":
			generic_beasts.append(sp_str)
	assert_true(
		generic_beasts.is_empty(),
		"Zero authored world_history beasts fall back to beast_generic (fell back: %s)" % ", ".join(generic_beasts)
	)

	# 4. Spot-check Sprint 2-3 & wild beast SFX aliases + phantom sprite keys.
	assert_eq(
		mixer.resolve_companion_key("beast:b1", false, {"species": "silver-scaled moon-pool spirit carp (nguyệt trì linh lý)", "family": "seal_aquatic"}),
		"water_dragon_seal"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b2", false, {"species": "cliff-stooping wind hawk (nhai ưng)", "family": "crane_raptor"}),
		"eagle_raptor"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b3", false, {"species": "cloud-post spirit swallow flock (vân tín yến đàn)", "family": "spirit_bird"}),
		"spirit_bird"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b4", false, {"species": "salt-wing sea petrel (hải âu linh điểu)", "family": "spirit_bird"}),
		"spirit_bird"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b5", false, {"species": "russet-crowned canopy spirit jay (thúy vũ linh tước)", "family": "spirit_bird"}),
		"spirit_bird"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b6", false, {"species": "steppe ledger-post spirit mare (mục vân linh mã)", "family": "spirit_steed"}),
		"spirit_steed"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b7", false, {"species": "pale terraced frost-moth flock (bạch sương linh nga đàn)", "family": "spirit_bird"}),
		"swarm_generic"
	)
	assert_eq(
		mixer.resolve_companion_key("beast:b8", false, {"species": "northern white frost-wolf (tuyết lang)", "family": "wolf_hound"}),
		"frost_wolf"
	)

	assert_eq(
		FightVfxLayer._resolve_companion_sprite_key("beast:b1", {"species": "moon-pool pearl carp (châu lân linh ngư)"}),
		"dragon",
		"Carp Spirit Beast resolves to dragon water-surge phantom sprite"
	)
	assert_eq(
		FightVfxLayer._resolve_companion_sprite_key("beast:b3", {"species": "cloud-post spirit swallow flock"}),
		"crane",
		"Swallow Spirit Beast resolves to crane phantom sprite"
	)
	assert_eq(
		FightVfxLayer._resolve_companion_sprite_key("beast:b4", {"species": "salt-wing sea petrel"}),
		"crane",
		"Petrel Spirit Beast resolves to crane phantom sprite"
	)
	assert_eq(
		FightVfxLayer._resolve_companion_sprite_key("beast:b5", {"species": "russet-crowned canopy spirit jay"}),
		"crane",
		"Jay Spirit Beast resolves to crane phantom sprite"
	)
	assert_eq(
		FightVfxLayer._resolve_companion_sprite_key("beast:b7", {"species": "pale terraced frost-moth flock"}),
		"insect",
		"Moth Spirit Beast resolves to insect phantom sprite"
	)


func test_play_ko_climax_obeys_reduced_motion_and_leaves_zero_orphans() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	# Normal motion: spawns the 4x4 Heaven-Shatter KO flipbook.
	layer.set_reduced_motion(false)
	layer.play_ko_climax("B", "A")
	assert_true(
		stage.find_child("VfxKoFinisherFlipbook", false, false) != null,
		"Standard motion spawns VfxKoFinisherFlipbook"
	)
	assert_true(
		stage.find_child("VfxKoReducedMotionFlash", false, false) == null,
		"Standard motion does not spawn reduced-motion static flash"
	)

	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "clear_transient frees all normal KO nodes")

	# Reduced motion: strictly guards out the 4x4 flipbook and uses a static flash/fade instead.
	layer.set_reduced_motion(true)
	layer.play_ko_climax("B", "A")
	assert_true(
		stage.find_child("VfxKoFinisherFlipbook", false, false) == null,
		"Reduced motion MUST NOT spawn 4x4 VfxKoFinisherFlipbook"
	)
	assert_true(
		stage.find_child("VfxKoReducedMotionFlash", false, false) != null,
		"Reduced motion spawns calm static VfxKoReducedMotionFlash"
	)

	layer.step_visuals(0.20)
	layer.clear_all()
	assert_eq(stage.get_child_count(), 0, "clear_all frees all reduced-motion KO nodes (0 orphans)")


func test_vfx_recipes_activates_all_ten_painted_ward_silhouettes() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var wards: Dictionary = vfx_doc.get("wards", {}) as Dictionary
	assert_eq(wards.size(), 57, "vfx_recipes.json defines all 57 wards")

	var expected_styles: Array[String] = [
		"brass_bell",
		"sword",
		"frost_aegis",
		"jade_lotus",
		"obsidian",
		"flame",
		"earth",
		"talisman",
		"hex_cloud",
		"porcelain",
	]
	var style_counts: Dictionary = {}
	var tex_seen: Dictionary = {}
	for raw_wid in wards:
		var wrec: Dictionary = wards[raw_wid] as Dictionary
		var st: String = str(wrec.get("style", "")).strip_edges()
		var tp: String = str(wrec.get("texture_path", "")).strip_edges()
		style_counts[st] = int(style_counts.get(st, 0)) + 1
		if tp != "":
			tex_seen[tp] = true

	for est in expected_styles:
		assert_true(
			int(style_counts.get(est, 0)) >= 1,
			"Ward style '%s' is actively used in vfx_recipes.json (count=%d)" % [est, int(style_counts.get(est, 0))]
		)
	assert_eq(tex_seen.size(), 10, "All 10 painted ward texture silhouettes are mapped")

	# Verify thematic reassignments from porcelain.
	assert_eq(str((wards["phoenix-shell"] as Dictionary).get("style", "")), "flame")
	assert_eq(str((wards["s2a-a10-furnace-ash-veil"] as Dictionary).get("style", "")), "flame")
	assert_eq(str((wards["boulder-shell"] as Dictionary).get("style", "")), "earth")
	assert_eq(str((wards["s2a-a4-cornerstone-reserved-ward"] as Dictionary).get("style", "")), "earth")
	assert_eq(str((wards["blade-edge-hiding-veil"] as Dictionary).get("style", "")), "sword")
	assert_eq(str((wards["body-vajra-shell"] as Dictionary).get("style", "")), "talisman")
	assert_eq(str((wards["Qi-Scattering Robe (Tán Khí Bào)"] as Dictionary).get("style", "")), "hex_cloud")


func test_combat_mechanic_stings_and_sprint5_telegraph_transitions() -> void:
	var gd: GameData = game_data()
	var sfx_doc: Dictionary = gd.file("sfx_recipes")

	var mixer: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	add_child(mixer)
	mixer.configure(sfx_doc, null)
	mixer.set_cooldown_ms(0)
	mixer.set_jitter_seed(42)

	var cues: Array[String] = [
		"cull",
		"empower",
		"dipper_7",
		"cleanse",
		"reflect",
		"heal",
		"combo_step",
		"death_refusal_trigger",
		"escape",
	]
	for ck in cues:
		var res: Dictionary = mixer.play_mechanic_cue(ck)
		assert_true(bool(res.get("played", false)), "Mechanic cue '%s' plays cleanly" % ck)
		assert_eq(str(res.get("reason", "")), "ok", "Mechanic cue '%s' reason == ok" % ck)
		var stem: String = str(res.get("stem", ""))
		assert_true(stem != "", "Mechanic cue '%s' resolves non-empty stem" % ck)
		var ogg_p: String = "res://assets/audio/sfx/%s.ogg" % stem
		assert_true(FileAccess.file_exists(ogg_p), "Mechanic cue '%s' stem exists on disk: %s" % [ck, ogg_p])

	# Dramatic cues apply music ducking and honor 4x speed duck clamping.
	mixer.stop_all()
	mixer.set_speed(1.0)
	var cull_1x: Dictionary = mixer.play_mechanic_cue("cull")
	assert_near(float(cull_1x.get("duck_db", 0.0)), -3.0, 0.01, "cull applies -3.0 dB micro-duck at 1x")
	mixer.set_speed(4.0)
	var ref_4x: Dictionary = mixer.play_mechanic_cue("death_refusal_trigger")
	assert_near(float(ref_4x.get("duck_db", 0.0)), CombatSfxMixer.TIER3_DUCK_DB_FAST, 0.01, "4x speed clamps duck depth")
	mixer.set_speed(1.0)

	# Mute, scrubbing, and unknown cues fail safely without spawning voices.
	mixer.set_muted(true)
	var res_m: Dictionary = mixer.play_mechanic_cue("cull")
	assert_false(bool(res_m.get("played", false)), "Muted mixer suppresses mechanic cues")
	assert_eq(str(res_m.get("reason", "")), "muted")
	mixer.set_muted(false)

	mixer.set_scrubbing(true)
	var res_s: Dictionary = mixer.play_mechanic_cue("empower")
	assert_false(bool(res_s.get("played", false)), "Scrubbing mixer suppresses mechanic cues")
	assert_eq(str(res_s.get("reason", "")), "scrubbing")
	mixer.set_scrubbing(false)

	var res_u: Dictionary = mixer.play_mechanic_cue("nonexistent_mechanic_cue")
	assert_false(bool(res_u.get("played", false)), "Unknown mechanic cue fails safely")
	assert_eq(str(res_u.get("reason", "")), "unknown_cue")

	# Sprint 5 telegraph transitions: Death-Refusal ARMED -> SPENT & 7-Star Dipper <7 -> 7.
	var prev_st: Dictionary = {
		"death_refusal": {"state": FightHudTelegraphs.REFUSAL_ARMED, "armed": true, "spent": false},
		"slots": [{"kind": "dipper", "stars": 6, "east_ready": false, "lost": false}],
	}
	var cur_st: Dictionary = {
		"death_refusal": {"state": FightHudTelegraphs.REFUSAL_SPENT, "armed": false, "spent": true},
		"slots": [{"kind": "dipper", "stars": 7, "east_ready": true, "lost": false}],
	}
	var trans: Array[String] = FightHudTelegraphs.detect_telegraph_transitions(prev_st, cur_st)
	assert_eq(trans, ["death_refusal_trigger", "dipper_7"], "Detects both Death-Refusal shatter and 7-Star Dipper completion")
	assert_eq(
		FightHudTelegraphs.detect_telegraph_transitions(cur_st, cur_st),
		[],
		"Steady state emits zero duplicate transition cues"
	)
	assert_eq(
		FightHudTelegraphs.detect_telegraph_transitions({}, cur_st),
		[],
		"Empty initial state emits zero spurious cues on first frame"
	)
