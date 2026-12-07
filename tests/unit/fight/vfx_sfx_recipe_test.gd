extends DaoTestSuite
## Phase 2 CI Validator & Runtime Engine Suite for FightScreen VFX/SFX Rework:
## - 100% live combat_library art (634/634) and ward (44/44) recipe coverage in vfx_recipes.json & sfx_recipes.json
## - On-disk mask existence, tier/duration/ribbon/domain/ducking bounds, and zero intra-group duplicate signatures
## - FightVfxLayer runtime guarantees (all 28 archetypes, >= 120 ms floor @1x/2x/4x, <= 3 flashes/s cap, reduced_motion,
##   scrub-safe Ward Mandalas, clear_transient teardown)
## - CombatSfxMixer runtime guarantees (<= 6 voices, cooldown anti-spam, +/-3% seeded pitch jitter, Tier-3 music ducking
##   -4 dB @1x/2x vs -2 dB @4x through real AudioManager, scrub/stop_all immediate restore)
## - FightScreen end-to-end integration (forward-playback dispatch, _seek/_skip/LogDrawer teardown, Gate 1 float number lift)


static func _row(
	kind: String,
	t_ms: int,
	side: String,
	art: String = "",
	values: Array = [],
	other: String = "",
	hit_kind: String = "",
	extra: Dictionary = {}
) -> Dictionary:
	var d := {
		"kind": kind,
		"t_ms": t_ms,
		"side": side,
		"other": other,
		"art": art,
		"hit_kind": hit_kind,
		"values": values,
	}
	for k in extra:
		d[k] = extra[k]
	return d


static func _vfx_sig(recipe: Dictionary) -> String:
	var beat_masks: Array = []
	var beat_rots: Array = []
	for raw_b in Array(recipe.get("beats", [])):
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			beat_masks.append(str(bd.get("mask", "")))
			beat_rots.append(float(bd.get("rotation_deg", 0.0)))
	return JSON.stringify(
		[
			str(recipe.get("archetype", "")),
			float(recipe.get("accent_hue_shift", 0.0)),
			float(recipe.get("scale", 1.0)),
			beat_masks,
			beat_rots,
		]
	)


static func _sfx_sig(recipe: Dictionary) -> String:
	var stems: Array = []
	var pitches: Array = []
	var delays: Array = []
	for raw_l in Array(recipe.get("layers", [])):
		if raw_l is Dictionary:
			var ld: Dictionary = raw_l as Dictionary
			stems.append(str(ld.get("stem", "")))
			pitches.append(float(ld.get("pitch_scale", 1.0)))
			delays.append(int(ld.get("delay_ms", 0)))
	return JSON.stringify([stems, pitches, delays])


static func _collect_live_ward_ids(combat_lib: Dictionary) -> Array[String]:
	var seen: Dictionary = {}
	var bases: Variant = combat_lib.get("bases", {})
	if bases is Dictionary:
		for bk in (bases as Dictionary):
			var b: Variant = (bases as Dictionary)[bk]
			if b is Dictionary:
				var cw: Variant = (b as Dictionary).get("common_ward", null)
				if cw is Dictionary and str((cw as Dictionary).get("id", "")) != "":
					seen[str((cw as Dictionary)["id"])] = true
	var items: Variant = combat_lib.get("items", {})
	if items is Dictionary:
		for ik in (items as Dictionary):
			var it: Variant = (items as Dictionary)[ik]
			if it is Dictionary:
				for raw_w in Array((it as Dictionary).get("wards", [])):
					if raw_w is Dictionary and str((raw_w as Dictionary).get("id", "")) != "":
						seen[str((raw_w as Dictionary)["id"])] = true
	var out: Array[String] = []
	for wid in seen:
		out.append(str(wid))
	out.sort()
	return out


func test_recipe_ci_coverage_masks_tiers_and_intra_group_uniqueness() -> void:
	var gd := GameData.load_from("res://assets/data")
	assert_true(
		gd.registry.errors.is_empty(),
		"GameData.load_from('res://assets/data') loads with 0 errors: %s" % "; ".join(gd.registry.errors)
	)
	assert_true(gd.registry.has_file("vfx_recipes"), "DataRegistry loaded vfx_recipes.json")
	assert_true(gd.registry.has_file("sfx_recipes"), "DataRegistry loaded sfx_recipes.json")

	var combat_lib: Dictionary = gd.file("combat_library")
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var sfx_doc: Dictionary = gd.file("sfx_recipes")

	assert_eq(int(vfx_doc.get("schema_version", 0)), 1, "vfx_recipes schema_version == 1")
	assert_eq(int(sfx_doc.get("schema_version", 0)), 1, "sfx_recipes schema_version == 1")

	var live_arts: Dictionary = combat_lib.get("arts", {}) as Dictionary
	var vfx_arts: Dictionary = vfx_doc.get("arts", {}) as Dictionary
	var sfx_arts: Dictionary = sfx_doc.get("arts", {}) as Dictionary

	assert_eq(live_arts.size(), 634, "combat_library has 634 live arts")
	assert_eq(vfx_arts.size(), live_arts.size(), "vfx_recipes.arts covers 100%% of live arts (%d)" % live_arts.size())
	assert_eq(sfx_arts.size(), live_arts.size(), "sfx_recipes.arts covers 100%% of live arts (%d)" % live_arts.size())

	var live_wards: Array[String] = _collect_live_ward_ids(combat_lib)
	var vfx_wards: Dictionary = vfx_doc.get("wards", {}) as Dictionary
	var sfx_wards: Dictionary = sfx_doc.get("wards", {}) as Dictionary
	assert_eq(live_wards.size(), 44, "combat_library has 44 unique live wards")
	assert_eq(vfx_wards.size(), live_wards.size(), "vfx_recipes.wards covers 100% of live wards (44)")
	assert_eq(sfx_wards.size(), live_wards.size(), "sfx_recipes.wards covers 100% of live wards (44)")

	var arch_set: Dictionary = {}
	for arch in FightVfxLayer.ARCHETYPES:
		arch_set[arch] = true
	assert_eq(arch_set.size(), 28, "FightVfxLayer.ARCHETYPES has exactly 28 canonical archetypes")

	var missing_vfx_arts: Array[String] = []
	var missing_sfx_arts: Array[String] = []
	var missing_masks: Array[String] = []
	var bad_tiers: Array[String] = []
	var bad_beats: Array[String] = []
	var bad_t3: Array[String] = []
	var bad_ribbon: Array[String] = []
	var bad_arch: Array[String] = []
	var dup_vfx_groups: Array[String] = []
	var dup_sfx_groups: Array[String] = []

	var vfx_sigs_by_group: Dictionary = {}
	var sfx_sigs_by_group: Dictionary = {}
	var checked_masks: Dictionary = {}

	var check_mask := func(path: String, owner_label: String) -> void:
		if path == "":
			missing_masks.append("%s: empty mask" % owner_label)
			return
		if checked_masks.has(path):
			if not bool(checked_masks[path]):
				missing_masks.append("%s: %s" % [owner_label, path])
			return
		var exists: bool = FileAccess.file_exists(path)
		checked_masks[path] = exists
		if not exists:
			missing_masks.append("%s: %s" % [owner_label, path])

	for raw_aid in live_arts:
		var aid: String = str(raw_aid)
		if not vfx_arts.has(aid):
			missing_vfx_arts.append(aid)
			continue
		if not sfx_arts.has(aid):
			missing_sfx_arts.append(aid)
			continue

		var vr: Dictionary = vfx_arts[aid] as Dictionary
		var sr: Dictionary = sfx_arts[aid] as Dictionary

		var v_tier: int = int(vr.get("tier", -1))
		var s_tier: int = int(sr.get("tier", -1))
		if v_tier < 0 or v_tier > 3 or v_tier != s_tier:
			bad_tiers.append("%s (vfx=%d, sfx=%d)" % [aid, v_tier, s_tier])

		var arch: String = str(vr.get("archetype", ""))
		if not arch_set.has(arch):
			bad_arch.append("%s (%s)" % [aid, arch])

		var ribbon: bool = bool(vr.get("ribbon", false))
		if v_tier >= 2 and not ribbon:
			bad_ribbon.append(aid)

		var domain_mask: String = str(vr.get("domain_mask", ""))
		if domain_mask != "":
			check_mask.call(domain_mask, aid + ".domain_mask")
		if v_tier == 3:
			if domain_mask == "":
				bad_t3.append("%s: empty domain_mask" % aid)
			if float(sr.get("music_duck_db", 0.0)) >= 0.0:
				bad_t3.append("%s: music_duck_db >= 0" % aid)

		var beats: Array = Array(vr.get("beats", []))
		if beats.is_empty():
			bad_beats.append("%s: no beats" % aid)
		for bi in beats.size():
			var bd: Dictionary = beats[bi] as Dictionary
			var d_ms: int = int(bd.get("duration_ms", 0))
			if d_ms < FightVfxLayer.MIN_BEAT_MS:
				bad_beats.append("%s.beats[%d]: %d ms < 120 ms" % [aid, bi, d_ms])
			check_mask.call(str(bd.get("mask", "")), "%s.beats[%d]" % [aid, bi])

		var grp: String = str(vr.get("group", ""))
		if not vfx_sigs_by_group.has(grp):
			vfx_sigs_by_group[grp] = {}
		var vsig: String = _vfx_sig(vr)
		if (vfx_sigs_by_group[grp] as Dictionary).has(vsig):
			dup_vfx_groups.append("%s in group '%s' duplicates %s" % [aid, grp, str((vfx_sigs_by_group[grp] as Dictionary)[vsig])])
		else:
			(vfx_sigs_by_group[grp] as Dictionary)[vsig] = aid

		if not sfx_sigs_by_group.has(grp):
			sfx_sigs_by_group[grp] = {}
		var ssig: String = _sfx_sig(sr)
		if (sfx_sigs_by_group[grp] as Dictionary).has(ssig):
			dup_sfx_groups.append("%s in group '%s' duplicates %s" % [aid, grp, str((sfx_sigs_by_group[grp] as Dictionary)[ssig])])
		else:
			(sfx_sigs_by_group[grp] as Dictionary)[ssig] = aid

	var missing_vfx_wards: Array[String] = []
	var missing_sfx_wards: Array[String] = []
	for wid in live_wards:
		if not vfx_wards.has(wid):
			missing_vfx_wards.append(wid)
			continue
		if not sfx_wards.has(wid):
			missing_sfx_wards.append(wid)
			continue
		var vw: Dictionary = vfx_wards[wid] as Dictionary
		var sw: Dictionary = sfx_wards[wid] as Dictionary
		check_mask.call(str(vw.get("mask", "")), "ward." + wid)
		var sh_arch: String = str(vw.get("shatter_archetype", ""))
		if not arch_set.has(sh_arch):
			bad_arch.append("ward.%s (%s)" % [wid, sh_arch])
		assert_true(
			str(sw.get("raise_stem", "")) != ""
			and str(sw.get("absorb_stem", "")) != ""
			and str(sw.get("shatter_stem", "")) != "",
			"ward '%s' defines raise/absorb/shatter stems" % wid
		)

	var vfx_special: Dictionary = vfx_doc.get("special", {}) as Dictionary
	assert_true(vfx_special.has("tribulation_strike"), "vfx_recipes.special has tribulation_strike")
	for sk in vfx_special:
		var srec: Dictionary = vfx_special[sk] as Dictionary
		var sdom: String = str(srec.get("domain_mask", ""))
		if sdom != "":
			check_mask.call(sdom, "special.%s.domain_mask" % str(sk))
		for raw_sb in Array(srec.get("beats", [])):
			if raw_sb is Dictionary:
				var sbd: Dictionary = raw_sb as Dictionary
				assert_true(int(sbd.get("duration_ms", 0)) >= FightVfxLayer.MIN_BEAT_MS, "special beat >= 120 ms")
				check_mask.call(str(sbd.get("mask", "")), "special.%s.beat" % str(sk))

	assert_true(missing_vfx_arts.is_empty(), "0 missing VFX arts (missing: %s)" % ", ".join(missing_vfx_arts.slice(0, 5)))
	assert_true(missing_sfx_arts.is_empty(), "0 missing SFX arts (missing: %s)" % ", ".join(missing_sfx_arts.slice(0, 5)))
	assert_true(missing_vfx_wards.is_empty(), "0 missing VFX wards (missing: %s)" % ", ".join(missing_vfx_wards.slice(0, 5)))
	assert_true(missing_sfx_wards.is_empty(), "0 missing SFX wards (missing: %s)" % ", ".join(missing_sfx_wards.slice(0, 5)))
	assert_true(missing_masks.is_empty(), "0 missing on-disk masks (missing: %s)" % ", ".join(missing_masks.slice(0, 5)))
	assert_true(bad_tiers.is_empty(), "0 invalid tiers: %s" % ", ".join(bad_tiers.slice(0, 5)))
	assert_true(bad_beats.is_empty(), "0 beat durations < 120 ms: %s" % ", ".join(bad_beats.slice(0, 5)))
	assert_true(bad_t3.is_empty(), "0 invalid Tier-3 domain/duck recipes: %s" % ", ".join(bad_t3.slice(0, 5)))
	assert_true(bad_ribbon.is_empty(), "0 Tier>=2 arts missing ribbon==true: %s" % ", ".join(bad_ribbon.slice(0, 5)))
	assert_true(bad_arch.is_empty(), "0 unknown archetypes: %s" % ", ".join(bad_arch.slice(0, 5)))
	assert_true(dup_vfx_groups.is_empty(), "0 duplicate VFX recipes within any group: %s" % ", ".join(dup_vfx_groups.slice(0, 5)))
	assert_true(dup_sfx_groups.is_empty(), "0 duplicate SFX recipes within any group: %s" % ", ".join(dup_sfx_groups.slice(0, 5)))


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


func test_fight_vfx_layer_all_28_archetypes_speed_floor_flash_cap_reduced_motion_and_wards() -> void:
	var gd: GameData = game_data()
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var anchors: Dictionary = _make_stage_anchors()
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)

	# 1. All 28 archetypes execute cleanly and schedule valid beats
	for arch in FightVfxLayer.ARCHETYPES:
		var res: Dictionary = layer.play_art(arch, "A", "B", {"archetype": arch, "element": "fire", "tier_override": 1})
		assert_eq(str(res.get("archetype", "")), arch, "archetype '%s' resolved verbatim" % arch)
		assert_true(int(res.get("beats_scheduled", 0)) > 0, "archetype '%s' scheduled >= 1 beat" % arch)
		assert_true(int(res.get("clamped_min_ms", 0)) >= FightVfxLayer.MIN_BEAT_MS, "archetype '%s' >= 120 ms floor" % arch)
		layer.step_visuals(0.05)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "clear_transient() cleans up archetype '%s'" % arch)

	# 2. Hard >= 120 ms beat floor across 1x, 2x, 4x playback speeds
	for sp in [1.0, 2.0, 4.0]:
		layer.set_speed(sp)
		var r_sp: Dictionary = layer.play_art("a-breath-of-road-mist", "A", "B", {"art_name": "Road Mist"})
		assert_true(
			int(r_sp.get("clamped_min_ms", 0)) >= FightVfxLayer.MIN_BEAT_MS,
			"beat duration >= 120 ms enforced at %.0fx speed (got %d)" % [sp, int(r_sp.get("clamped_min_ms", 0))]
		)
		layer.clear_transient()
	layer.set_speed(1.0)

	# 3. Screen-wide <= 3 flashes/s photosensitivity cap downgrades 4th flash
	layer.step_visuals(1.2)
	for i in 3:
		layer.play_art("single_slash", "A", "B", {"tier_override": 1, "element": "metal"})
		assert_false(layer.last_flash_downgraded(), "flash #%d within 3/s budget allowed" % (i + 1))
	layer.play_art("single_slash", "A", "B", {"tier_override": 1, "element": "metal"})
	assert_true(layer.last_flash_downgraded(), "4th flash within 1000 ms window downgraded")
	layer.step_visuals(1.05)
	layer.play_art("single_slash", "A", "B", {"tier_override": 1, "element": "metal"})
	assert_false(layer.last_flash_downgraded(), "flash allowed again after 1000 ms sliding window")
	layer.clear_transient()

	# 4. Find a real Tier-3 art and verify Domain Takeover, hit-stop, shake, and reduced_motion
	var t3_art_id: String = ""
	for aid in (vfx_recipes.get("arts", {}) as Dictionary):
		if int((vfx_recipes["arts"][aid] as Dictionary).get("tier", 0)) == 3:
			t3_art_id = str(aid)
			break
	assert_true(t3_art_id != "", "found a real Tier-3 art in vfx_recipes.json")

	var t3_res: Dictionary = layer.play_art(t3_art_id, "A", "B", {"art_name": "Apex Ultimate"})
	assert_eq(int(t3_res.get("tier", 0)), 3, "Tier-3 art executes as tier 3")
	assert_true(bool(t3_res.get("domain_takeover", false)), "Tier-3 art enables domain_takeover")
	assert_true(layer.is_domain_active(), "DomainBackdropLayer wash active during Tier-3 art")
	assert_true(layer.current_hit_stop_remaining() > 0.0, "Tier-3 art schedules hit-stop at 1x")
	layer.step_visuals(0.02)
	assert_true(layer.current_shake_offset().length() > 0.0, "Tier-3 art applies Duel Scroll micro-shake at 1x")

	# clear_transient wipes domain, beats, hit-stop, and shake cleanly
	layer.clear_transient()
	assert_false(layer.is_domain_active(), "clear_transient clears active Domain Takeover")
	assert_eq(layer.active_beat_count(), 0, "clear_transient clears all active beats")
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "clear_transient zeroes hit-stop")
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "clear_transient zeroes Duel Scroll shake")

	# reduced_motion disables hit-stop, shake, and Ward Mandala rotation
	layer.set_reduced_motion(true)
	var ward_keys: Array = (vfx_recipes.get("wards", {}) as Dictionary).keys()
	var sample_ward: String = str(ward_keys[0])
	layer.sync_ward_state("A", sample_ward, 0.85, true)
	var ang_before: float = float(layer.ward_state("A").get("angle_rad", 0.0))
	layer.play_art(t3_art_id, "A", "B", {"art_name": "Apex Ultimate"})
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "reduced_motion disables hit-stop")
	layer.step_visuals(0.25)
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "reduced_motion disables Duel Scroll shake")
	assert_near(float(layer.ward_state("A").get("angle_rad", 0.0)), ang_before, 0.0001, "reduced_motion freezes Ward Mandala rotation")
	layer.set_reduced_motion(false)
	layer.clear_transient()

	# 5. Deterministic scrub-safe sync_ward_state across active / low-crack / absent
	var ring_a: TextureRect = (anchors["ward_ring_a"] as Control).find_child("WardMandalaRing_A", false, false) as TextureRect
	assert_true(ring_a != null and ring_a.material is ShaderMaterial, "WardMandalaRing_A mounted with ShaderMaterial")
	var wmat: ShaderMaterial = ring_a.material as ShaderMaterial

	layer.sync_ward_state("A", sample_ward, 0.90, true)
	assert_true(ring_a.visible, "active ward ring visible at 90% ratio")
	assert_near(float(wmat.get_shader_parameter("crack_amount")), 0.0, 0.001, "no fracture crack at 90% ratio")
	var ang_rot0: float = float(layer.ward_state("A").get("angle_rad", 0.0))
	layer.step_visuals(0.5)
	assert_true(absf(float(layer.ward_state("A").get("angle_rad", 0.0)) - ang_rot0) > 0.01, "ward rotates when reduced_motion is false")

	layer.sync_ward_state("A", sample_ward, 0.20, true)
	assert_true(ring_a.visible, "low ward ring stays visible at 20% ratio")
	assert_true(float(wmat.get_shader_parameter("crack_amount")) > 0.2, "low ward (<= 30%) activates amber fracture cracks")

	# Reactive Ward Mandala flash-on-raise / absorb / shatter (never lingers after completion or clear_transient)
	layer.trigger_ward_raise("A", sample_ward)
	assert_true(layer.active_beat_count() >= 1, "trigger_ward_raise spawns transient reactive Ward Mandala seal")
	layer.clear_transient()
	assert_eq(layer.active_beat_count(), 0, "clear_transient clears reactive ward raise seal")

	layer.trigger_ward_absorb("A")
	assert_true(layer.active_beat_count() >= 1, "trigger_ward_absorb spawns transient reactive deflection seal")
	layer.clear_transient()

	layer.trigger_ward_shatter("A", sample_ward)
	assert_true(layer.active_beat_count() >= 1, "trigger_ward_shatter spawns transient radial Ward Mandala shatter burst")
	assert_true(bool(layer.ward_state("A").get("shatter_active", false)), "trigger_ward_shatter animates rectangular frame breakup")
	layer.clear_transient()
	assert_eq(layer.active_beat_count(), 0, "clear_transient clears reactive ward shatter burst")

	layer.sync_ward_state("A", sample_ward, 0.0, false)
	assert_false(ring_a.visible, "absent/broken ward ring hides cleanly")


func test_combat_sfx_mixer_polyphony_cooldown_jitter_ducking_and_scrub_restore() -> void:
	var gd: GameData = game_data()
	var sfx_recipes: Dictionary = gd.file("sfx_recipes")
	var audio_cfg: Dictionary = gd.file("audio_config")
	var defs: Dictionary = gd.file("ui_windows").get("settings", {})
	var st := PlayerSettings.new(defs, "")
	st.set_value("audio_music", 80)

	var am: AudioManager = auto_free(AudioManager.new())
	add_child(am)
	am.configure(audio_cfg, st)

	var mixer: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	add_child(mixer)
	mixer.configure(sfx_recipes, am)
	mixer.set_jitter_seed(1337)

	# 1. Hard <= 6 simultaneous voice cap
	var art_ids: Array = (sfx_recipes.get("arts", {}) as Dictionary).keys()
	for i in mini(12, art_ids.size()):
		mixer.play_art(str(art_ids[i]))
		assert_true(
			mixer.active_voice_count() <= CombatSfxMixer.MAX_VOICES,
			"active_voice_count() stays <= %d after %d triggers (got %d)" % [CombatSfxMixer.MAX_VOICES, i + 1, mixer.active_voice_count()]
		)
	mixer.stop_all()
	assert_eq(mixer.active_voice_count(), 0, "stop_all clears all active voices")
	assert_eq(mixer.pending_layer_count(), 0, "stop_all clears all pending delayed layers")

	# 2. Anti-spam cooldown (50 ms default)
	var first_id: String = str(art_ids[0])
	var t1: Dictionary = mixer.play_art(first_id)
	assert_true(bool(t1.get("played", false)), "first play_art succeeds")
	var t2: Dictionary = mixer.play_art(first_id)
	assert_false(bool(t2.get("played", false)), "immediate repeat blocked by anti-spam cooldown")
	assert_eq(str(t2.get("reason", "")), "cooldown", "repeat rejection reason is 'cooldown'")
	mixer.step_audio(0.06)
	var t3: Dictionary = mixer.play_art(first_id)
	assert_true(bool(t3.get("played", false)), "play_art succeeds again after cooldown elapses")
	mixer.stop_all()

	# 3. +/-3% deterministic seeded pitch jitter
	var sample_recipe := {
		"arts": {
			"jitter_probe": {
				"tier": 0,
				"music_duck_db": 0.0,
				"music_duck_ms": 0,
				"layers": [{"role": "cast", "stem": "combat/cast/probe", "delay_ms": 0, "pitch_scale": 1.0, "gain_db": 0.0}],
			}
		}
	}
	var m_a: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	var m_b: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	add_child(m_a)
	add_child(m_b)
	m_a.configure(sample_recipe, null)
	m_b.configure(sample_recipe, null)
	m_a.set_cooldown_ms(0)
	m_b.set_cooldown_ms(0)
	m_a.set_jitter_seed(424242)
	m_b.set_jitter_seed(424242)
	var pitches_a: Array[float] = []
	var pitches_b: Array[float] = []
	for _k in 6:
		m_a.play_art("jitter_probe")
		m_b.play_art("jitter_probe")
		var pa: float = float((m_a._voices[m_a.active_voice_count() - 1] as Dictionary)["pitch_scale"])
		var pb: float = float((m_b._voices[m_b.active_voice_count() - 1] as Dictionary)["pitch_scale"])
		pitches_a.append(pa)
		pitches_b.append(pb)
		assert_true(pa >= 0.97 and pa <= 1.03, "jittered pitch %.4f within +/-3%% [0.97, 1.03]" % pa)
		assert_near(pa, pb, 0.00001, "identical jitter seed yields identical pitch")
	m_a.stop_all()
	m_b.stop_all()

	# 4. Tier-3 music ducking through real AudioManager (-4 dB @1x/2x vs -2 dB @4x)
	var t3_id: String = ""
	for aid in (sfx_recipes.get("arts", {}) as Dictionary):
		if int((sfx_recipes["arts"][aid] as Dictionary).get("tier", 0)) == 3:
			t3_id = str(aid)
			break
	assert_true(t3_id != "", "found a Tier-3 art in sfx_recipes.json")

	mixer.set_speed(1.0)
	var d1: Dictionary = mixer.play_art(t3_id)
	assert_near(float(d1.get("duck_db", 0.0)), -4.0, 0.05, "Tier-3 ducks -4 dB at 1x")
	assert_near(am.current_music_duck_db(), -4.0, 0.05, "AudioManager Music bus ducked -4 dB at 1x")
	mixer.stop_all()
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "stop_all immediately restores AudioManager music duck to 0.0 dB")

	mixer.set_speed(2.0)
	var d2: Dictionary = mixer.play_art(t3_id)
	assert_near(float(d2.get("duck_db", 0.0)), -4.0, 0.05, "Tier-3 ducks -4 dB at 2x")
	assert_near(am.current_music_duck_db(), -4.0, 0.05, "AudioManager Music bus ducked -4 dB at 2x")
	mixer.stop_all()

	mixer.set_speed(4.0)
	var d4: Dictionary = mixer.play_art(t3_id)
	assert_near(float(d4.get("duck_db", 0.0)), -2.0, 0.05, "Tier-3 ducks lighter -2 dB at 4x")
	assert_near(am.current_music_duck_db(), -2.0, 0.05, "AudioManager Music bus ducked -2 dB at 4x")

	# 5. set_scrubbing(true) mutes immediately and restores music ducking to 0.0 dB
	mixer.set_scrubbing(true)
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "set_scrubbing(true) restores music duck to 0.0 dB immediately")
	assert_eq(mixer.active_voice_count(), 0, "set_scrubbing(true) clears active voices")
	var sc_res: Dictionary = mixer.play_art(t3_id)
	assert_false(bool(sc_res.get("played", false)), "play_art muted while scrubbing")
	assert_eq(str(sc_res.get("reason", "")), "scrubbing", "scrubbing rejection reason recorded")
	mixer.set_scrubbing(false)


func test_fight_screen_e2e_vfx_sfx_wiring_scrub_teardown_log_suppression_and_float_origin() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var defs: Dictionary = gd.file("ui_windows").get("settings", {})
	var st := PlayerSettings.new(defs, "")
	st.set_value("audio_music", 80)

	var am: AudioManager = auto_free(AudioManager.new())
	add_child(am)
	am.configure(gd.file("audio_config"), st)

	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.set_audio_manager(am)
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = Vector2(1920, 1080)
	add_child(fs)

	assert_true(fs.vfx_layer() != null and is_instance_valid(fs.vfx_layer()), "FightScreen exposes mounted FightVfxLayer")
	assert_true(fs.sfx_mixer() != null and is_instance_valid(fs.sfx_mixer()), "FightScreen exposes mounted CombatSfxMixer")

	# Pick a real Tier-3 art and a real ward from recipes
	var t3_art: String = ""
	for aid in (vfx_recipes.get("arts", {}) as Dictionary):
		if int((vfx_recipes["arts"][aid] as Dictionary).get("tier", 0)) == 3:
			t3_art = str(aid)
			break
	var sample_ward: String = str((vfx_recipes.get("wards", {}) as Dictionary).keys()[0])
	assert_true(t3_art != "" and sample_ward != "", "found real Tier-3 art and real ward for E2E test")

	var fight: Dictionary = {
		"winner": "A",
		"ending": "knockout",
		"seconds": 3.0,
		"a": {
			"name": "Vô Danh",
			"realm": "Hóa Thần",
			"roots": "Lôi",
			"arts": [
				{"id": t3_art, "name": "Heavenly Cleave", "cd": 3.0, "cost": 15.0, "pool": "qi", "element": "thunder", "dtype": "lightning"},
			],
			"diagram": {
				"name": "Long Serpent Line",
				"name_vi": "Trường Xà Trận",
				"idea": "Line",
				"share": 1.0,
				"nodes": [{"n": 1, "polarity": "+", "words": "a", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""}],
				"links": [],
				"figure": [],
			},
			"wards": [{"id": sample_ward, "model": "shield", "shield": 100.0, "cost": 5.0, "drain": 0.0, "cooldown": 0.0, "up": 0.0, "block": 0.0, "evade": 0.0}],
			"shields": [{"size": 100.0, "body": false}],
			"body_shield": 0.0,
			"companions": [{"id": "spirit_wolf", "name": "Spirit Wolf", "kind": "beast", "element": "wind", "cd": 2.0}],
			"effect_info": {},
		},
		"b": {
			"name": "Thiên Kiếp",
			"realm": "Hóa Thần",
			"roots": "Thổ",
			"arts": [],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [300.0, 120.0]),
			_row("pulse", 0, "B", "", [300.0, 120.0]),
			_row("art", 500, "A", t3_art, [15.0, 300.0, 105.0]),
			_row("hit", 500, "A", t3_art, [90.0, 80.0, 220.0, 120.0, 300.0, 105.0]),
			_row("hit", 900, "A", "spirit_wolf", [35.0, 30.0, 190.0, 120.0, 300.0, 105.0], "B", "companion"),
			_row("defend", 1200, "A", "", [], "", "", {"ward_sh": 40.0, "hp": 10.0, "body": 0.0}),
			_row("tribulation_strike", 1800, "B", "tribulation_strike", [120.0, 120.0, 180.0, 105.0, 190.0, 120.0], "A"),
			_row("down", 3000, "B", "", []),
		],
	}

	fs.open_fight(fight, "Foreseen")
	await get_tree().process_frame
	await get_tree().process_frame

	# Initial persistent Ward Mandala synced at t = 0
	var wst0: Dictionary = fs.vfx_layer().ward_state("A")
	assert_true(bool(wst0.get("active", false)), "Ward Mandala A synced active on open_fight")
	assert_eq(str(wst0.get("ward_id", "")), sample_ward, "Ward Mandala A carries active ward_id")

	# Forward playback crossing Tier-3 art at t=500ms triggers VFX + Domain + Tier-3 music ducking
	fs._toggle()  # start playing
	assert_true(fs._playing, "playback started")
	fs._process(0.6)  # advances 0 -> 600 ms
	assert_true(fs.vfx_layer().active_beat_count() > 0, "forward playback dispatches Tier-3 VFX beats")
	assert_true(fs.vfx_layer().is_domain_active(), "forward playback activates Tier-3 Domain Takeover")
	assert_near(am.current_music_duck_db(), -4.0, 0.05, "forward playback ducks AudioManager Music bus -4 dB for Tier-3 art")

	# _seek() tears down transient VFX and restores music ducking immediately
	fs._seek(200.0)
	assert_eq(fs.vfx_layer().active_beat_count(), 0, "_seek() clears transient VFX beats")
	assert_false(fs.vfx_layer().is_domain_active(), "_seek() clears Domain Takeover")
	assert_eq(fs.sfx_mixer().active_voice_count(), 0, "_seek() stops combat SFX voices")
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "_seek() restores AudioManager music duck to 0.0 dB immediately")

	# LogDrawer open suppresses and clears transient VFX
	fs._toggle()
	fs._process(0.4)  # advances 200 -> 600 ms, crosses t=500 Tier-3 art again
	assert_true(fs.vfx_layer().active_beat_count() > 0, "re-playing across t=500ms spawns Tier-3 VFX")
	fs.set_log_open(true)
	assert_eq(fs.vfx_layer().active_beat_count(), 0, "set_log_open(true) suppresses and clears transient VFX")
	assert_false(fs.vfx_layer().is_domain_active(), "set_log_open(true) clears Domain Takeover")
	fs.set_log_open(false)

	# _skip() tears down transient VFX and restores music ducking
	fs._seek(200.0)
	fs._toggle()
	fs._process(0.4)
	assert_near(am.current_music_duck_db(), -4.0, 0.05, "music ducking active before _skip()")
	fs._skip()
	assert_eq(fs.vfx_layer().active_beat_count(), 0, "_skip() clears transient VFX")
	assert_false(fs.vfx_layer().is_domain_active(), "_skip() clears Domain Takeover")
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "_skip() restores music ducking to 0.0 dB immediately")

	# Speed & accessibility propagation
	fs._set_speed(4.0)
	assert_near(fs.sfx_mixer().speed_multiplier(), 4.0, 0.001, "_set_speed forwards 4x to CombatSfxMixer")
	fs.set_reduced_motion(true)
	fs.set_colourblind(true)
	fs.set_reduced_motion(false)
	fs.set_colourblind(false)
	fs._set_speed(1.0)

	# Gate 1 Polish Fix: Floating damage numbers spawn ~28-34 px above UnitInfoScrim's top edge
	fs._seek(550.0)
	await get_tree().process_frame
	var floats: Array[Dictionary] = fs.compute_float_numbers()
	assert_true(floats.size() > 0, "floating damage numbers active at t=550ms")
	var scrim_b: Control = fs._cols["B"].get("unit_scrim", null) as Control
	var float_ov: Control = fs.vfx_anchors()["float_overlay"] as Control
	var duel_scroll: Control = fs.find_child("DuelScrollPanel", true, false) as Control
	assert_true(scrim_b != null and float_ov != null and duel_scroll != null, "UnitInfoScrim, FloatNumOverlay, DuelScrollPanel valid")
	var scrim_top_local: float = scrim_b.get_global_rect().position.y - float_ov.global_position.y
	var duel_top_local: float = duel_scroll.get_global_rect().position.y - float_ov.global_position.y
	var origin_y: float = fs.float_number_origin_y("B", 18.0)
	var lift_above_scrim: float = scrim_top_local - origin_y
	assert_true(
		lift_above_scrim >= 28.0 and lift_above_scrim <= 34.0,
		"floating damage number spawn origin lifted 28-34 px above UnitInfoScrim at 1080p (got %.1f px)" % lift_above_scrim
	)
	assert_true(
		origin_y >= duel_top_local + 18.0,
		"floating damage number spawn origin remains cleanly inside DuelScrollPanel (origin=%.1f, duel_top=%.1f)" % [origin_y, duel_top_local]
	)
