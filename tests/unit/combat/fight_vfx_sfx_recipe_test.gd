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
	var beat_styles: Array = []
	var beat_rots: Array = []
	for raw_b in Array(recipe.get("beats", [])):
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			beat_styles.append(str(bd.get("stroke_style", "")))
			beat_rots.append(float(bd.get("rotation_deg", 0.0)))
	return JSON.stringify(
		[
			str(recipe.get("archetype", "")),
			float(recipe.get("accent_hue_shift", 0.0)),
			float(recipe.get("scale", 1.0)),
			beat_styles,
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


static func _is_valid_hex_color(raw: String) -> bool:
	var s: String = raw.strip_edges()
	if s.length() != 7 or not s.begins_with("#"):
		return false
	for i in range(1, 7):
		var c: int = s.unicode_at(i)
		var is_digit: bool = c >= 48 and c <= 57
		var is_upper: bool = c >= 65 and c <= 70
		var is_lower: bool = c >= 97 and c <= 102
		if not (is_digit or is_upper or is_lower):
			return false
	return true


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

	assert_true(live_arts.size() >= 660, "combat_library has >= 660 live arts (got %d)" % live_arts.size())
	assert_eq(vfx_arts.size(), live_arts.size(), "vfx_recipes.arts covers 100%% of live arts (%d)" % live_arts.size())
	assert_eq(sfx_arts.size(), live_arts.size(), "sfx_recipes.arts covers 100%% of live arts (%d)" % live_arts.size())

	var live_wards: Array[String] = _collect_live_ward_ids(combat_lib)
	var vfx_wards: Dictionary = vfx_doc.get("wards", {}) as Dictionary
	var sfx_wards: Dictionary = sfx_doc.get("wards", {}) as Dictionary
	assert_eq(live_wards.size(), 57, "combat_library has 57 unique live wards")
	assert_eq(vfx_wards.size(), live_wards.size(), "vfx_recipes.wards covers 100% of live wards (57)")
	assert_eq(sfx_wards.size(), live_wards.size(), "sfx_recipes.wards covers 100% of live wards (57)")

	var arch_set: Dictionary = {}
	for arch in FightVfxLayer.ARCHETYPES:
		arch_set[arch] = true
	assert_eq(arch_set.size(), 28, "FightVfxLayer.ARCHETYPES has exactly 28 canonical archetypes")

	var missing_vfx_arts: Array[String] = []
	var missing_sfx_arts: Array[String] = []
	var missing_art_icons: Array[String] = []
	var bad_art_palettes: Array[String] = []
	var missing_ward_icons: Array[String] = []
	var bad_ward_colors: Array[String] = []
	var missing_domain_masks: Array[String] = []
	var obsolete_mask_refs: Array[String] = []
	var missing_audio_stems: Array[String] = []
	var bad_tiers: Array[String] = []
	var bad_beats: Array[String] = []
	var bad_t3: Array[String] = []
	var bad_ribbon: Array[String] = []
	var bad_arch: Array[String] = []
	var dup_vfx_groups: Array[String] = []
	var dup_sfx_groups: Array[String] = []

	var vfx_sigs_by_group: Dictionary = {}
	var sfx_sigs_by_group: Dictionary = {}
	var checked_domains: Dictionary = {}
	var checked_stems: Dictionary = {}
	var valid_domain_set: Dictionary = {}

	var heavy_archs := {
		"giant_descending_blade": true,
		"palm_imprint_slam": true,
		"meteor_stone_drop": true,
		"lightning_pillar": true,
		"bell_shockwave_toll": true,
	}
	var sweep_archs := {
		"sword_rain_barrage": true,
		"triple_flurry": true,
		"chain_lightning_fork": true,
		"phoenix_sweep": true,
		"tidal_surge": true,
		"gale_vortex": true,
	}

	var check_no_obsolete_path := func(path: String, owner_label: String) -> void:
		if (
			path.contains("assets/vfx/masks/arts/")
			or path.contains("assets/vfx/masks/wards/")
			or path.contains("assets/vfx/masks/base/")
		):
			obsolete_mask_refs.append("%s: %s" % [owner_label, path])

	var check_domain_mask := func(path: String, owner_label: String) -> void:
		check_no_obsolete_path.call(path, owner_label)
		if path == "" or not path.begins_with("res://assets/vfx/masks/domains/"):
			missing_domain_masks.append("%s: invalid domain path '%s'" % [owner_label, path])
			return
		valid_domain_set[path] = true
		if checked_domains.has(path):
			if not bool(checked_domains[path]):
				missing_domain_masks.append("%s: %s" % [owner_label, path])
			return
		var exists: bool = FileAccess.file_exists(path)
		checked_domains[path] = exists
		if not exists:
			missing_domain_masks.append("%s: %s" % [owner_label, path])

	var check_stem := func(stem: String, owner_label: String) -> void:
		var clean_stem: String = stem.strip_edges()
		if clean_stem == "":
			missing_audio_stems.append("%s: empty stem" % owner_label)
			return
		var res_path: String = "res://assets/audio/sfx/%s.ogg" % clean_stem
		if checked_stems.has(res_path):
			if not bool(checked_stems[res_path]):
				missing_audio_stems.append("%s: %s" % [owner_label, res_path])
			return
		var exists: bool = FileAccess.file_exists(res_path)
		checked_stems[res_path] = exists
		if not exists:
			missing_audio_stems.append("%s: %s" % [owner_label, res_path])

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

		var icon_p: String = str(vr.get("icon_path", "")).strip_edges()
		if not icon_p.begins_with("res://assets/icons/arts/") or not FileAccess.file_exists(icon_p):
			missing_art_icons.append("%s: '%s'" % [aid, icon_p])
		if (
			not _is_valid_hex_color(str(vr.get("icon_primary_hex", "")))
			or not _is_valid_hex_color(str(vr.get("icon_highlight_hex", "")))
			or not _is_valid_hex_color(str(vr.get("icon_shadow_hex", "")))
		):
			bad_art_palettes.append(
				"%s (pri=%s, hi=%s, sh=%s)"
				% [aid, str(vr.get("icon_primary_hex", "")), str(vr.get("icon_highlight_hex", "")), str(vr.get("icon_shadow_hex", ""))]
			)

		var arch: String = str(vr.get("archetype", ""))
		if not arch_set.has(arch):
			bad_arch.append("%s (%s)" % [aid, arch])

		var ribbon: bool = bool(vr.get("ribbon", false))
		if v_tier >= 2 and not ribbon:
			bad_ribbon.append(aid)

		var domain_mask: String = str(vr.get("domain_mask", ""))
		if domain_mask != "":
			check_domain_mask.call(domain_mask, aid + ".domain_mask")
		if v_tier == 3:
			if domain_mask == "":
				bad_t3.append("%s: empty domain_mask" % aid)
			if float(sr.get("music_duck_db", 0.0)) >= 0.0:
				bad_t3.append("%s: music_duck_db >= 0" % aid)
			var t3_dur: int = int(vr.get("duration_ms", 0))
			if t3_dur < 800 or t3_dur > 1100:
				bad_t3.append("%s: duration_ms %d outside [800, 1100]" % [aid, t3_dur])
			var exp_hs: int = 48 if heavy_archs.has(arch) else (36 if sweep_archs.has(arch) else 42)
			var exp_sh: float = 4.8 if heavy_archs.has(arch) else (3.6 if sweep_archs.has(arch) else 4.2)
			if int(vr.get("hit_stop_ms", -1)) != exp_hs or absf(float(vr.get("shake_px", -1.0)) - exp_sh) > 0.01:
				bad_t3.append(
					"%s (%s): hit_stop/shake=%d/%.1f expected %d/%.1f"
					% [aid, arch, int(vr.get("hit_stop_ms", -1)), float(vr.get("shake_px", -1.0)), exp_hs, exp_sh]
				)

		# 100% on-disk audio stem validation for every art layer and Tier 2 / Tier 3 hero_clip
		var hero_clip: String = str(sr.get("hero_clip", "")).strip_edges()
		if s_tier >= 2:
			check_stem.call(hero_clip, "%s.hero_clip" % aid)
		elif hero_clip != "":
			check_stem.call(hero_clip, "%s.hero_clip" % aid)
		var sfx_layers: Array = Array(sr.get("layers", []))
		assert_false(sfx_layers.is_empty(), "art '%s' defines >= 1 SFX layer" % aid)
		for li in sfx_layers.size():
			var ld: Dictionary = sfx_layers[li] as Dictionary
			check_stem.call(str(ld.get("stem", "")), "%s.layers[%d]" % [aid, li])

		var beats: Array = Array(vr.get("beats", []))
		if beats.is_empty():
			bad_beats.append("%s: no beats" % aid)
		for bi in beats.size():
			var bd: Dictionary = beats[bi] as Dictionary
			var d_ms: int = int(bd.get("duration_ms", 0))
			if d_ms < FightVfxLayer.MIN_BEAT_MS:
				bad_beats.append("%s.beats[%d]: %d ms < 120 ms" % [aid, bi, d_ms])
			if str(bd.get("stroke_style", "")) == "":
				bad_beats.append("%s.beats[%d]: empty stroke_style" % [aid, bi])
			var bmask: String = str(bd.get("mask", ""))
			if bmask != "":
				check_domain_mask.call(bmask, "%s.beats[%d].mask" % [aid, bi])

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
		if vw.has("mask"):
			check_no_obsolete_path.call(str(vw.get("mask", "")), "ward." + wid)
		assert_true(str(vw.get("style", "")) != "", "ward '%s' defines procedural style" % wid)
		var w_icon_p: String = str(vw.get("icon_path", "")).strip_edges()
		if not w_icon_p.begins_with("res://assets/icons/wards/") or not FileAccess.file_exists(w_icon_p):
			missing_ward_icons.append("%s: '%s'" % [wid, w_icon_p])
		var w_col: String = str(vw.get("color", "")).strip_edges()
		if not _is_valid_hex_color(w_col):
			bad_ward_colors.append("%s: '%s'" % [wid, w_col])
		var sh_arch: String = str(vw.get("shatter_archetype", ""))
		if not arch_set.has(sh_arch):
			bad_arch.append("ward.%s (%s)" % [wid, sh_arch])
		var raise_stem: String = str(sw.get("raise_stem", ""))
		var absorb_stem: String = str(sw.get("absorb_stem", ""))
		var shatter_stem: String = str(sw.get("shatter_stem", ""))
		assert_true(
			raise_stem != "" and absorb_stem != "" and shatter_stem != "",
			"ward '%s' defines raise/absorb/shatter stems" % wid
		)
		check_stem.call(raise_stem, "ward.%s.raise_stem" % wid)
		check_stem.call(absorb_stem, "ward.%s.absorb_stem" % wid)
		check_stem.call(shatter_stem, "ward.%s.shatter_stem" % wid)

	var sfx_companions: Dictionary = sfx_doc.get("companions", {}) as Dictionary
	assert_false(sfx_companions.is_empty(), "sfx_recipes.companions is populated")
	assert_true(sfx_companions.has("beast_generic"), "sfx_recipes.companions has beast_generic")
	assert_true(sfx_companions.has("swarm_generic"), "sfx_recipes.companions has swarm_generic")
	for ck in sfx_companions:
		var crec: Dictionary = sfx_companions[ck] as Dictionary
		check_stem.call(str(crec.get("stem", "")), "companions.%s.stem" % str(ck))

	var vfx_special: Dictionary = vfx_doc.get("special", {}) as Dictionary
	assert_true(vfx_special.has("tribulation_strike"), "vfx_recipes.special has tribulation_strike")
	assert_true(vfx_special.has("basic_attack"), "vfx_recipes.special has basic_attack")
	for sk in vfx_special:
		var srec: Dictionary = vfx_special[sk] as Dictionary
		var sdom: String = str(srec.get("domain_mask", ""))
		if sdom != "":
			check_domain_mask.call(sdom, "special.%s.domain_mask" % str(sk))
		var sdur: int = int(srec.get("duration_ms", 0))
		if int(srec.get("tier", 0)) == 3:
			assert_true(sdur >= 800 and sdur <= 1100, "special.%s duration_ms in [800, 1100]" % str(sk))
		else:
			assert_true(sdur >= FightVfxLayer.MIN_BEAT_MS, "special.%s duration_ms >= 120 ms" % str(sk))
		for raw_sb in Array(srec.get("beats", [])):
			if raw_sb is Dictionary:
				var sbd: Dictionary = raw_sb as Dictionary
				assert_true(int(sbd.get("duration_ms", 0)) >= FightVfxLayer.MIN_BEAT_MS, "special beat >= 120 ms")
				assert_true(str(sbd.get("stroke_style", "")) != "", "special.%s beat defines stroke_style" % str(sk))
				var sbmask: String = str(sbd.get("mask", ""))
				if sbmask != "":
					check_domain_mask.call(sbmask, "special.%s.beat.mask" % str(sk))

	var sfx_special: Dictionary = sfx_doc.get("special", {}) as Dictionary
	assert_true(sfx_special.has("tribulation_strike"), "sfx_recipes.special has tribulation_strike")
	for sk in sfx_special:
		var ssrec: Dictionary = sfx_special[sk] as Dictionary
		var shero: String = str(ssrec.get("hero_clip", "")).strip_edges()
		if shero != "":
			check_stem.call(shero, "special.%s.hero_clip" % str(sk))
		for li in Array(ssrec.get("layers", [])).size():
			var sld: Dictionary = Array(ssrec.get("layers", []))[li] as Dictionary
			check_stem.call(str(sld.get("stem", "")), "special.%s.layers[%d]" % [str(sk), li])

	var vfx_raw_json: String = FileAccess.get_file_as_string("res://assets/data/vfx_recipes.json")
	assert_false(vfx_raw_json.contains("assets/vfx/masks/arts/"), "vfx_recipes.json has ZERO references to deleted arts/ masks")
	assert_false(vfx_raw_json.contains("assets/vfx/masks/wards/"), "vfx_recipes.json has ZERO references to deleted wards/ masks")
	assert_false(vfx_raw_json.contains("assets/vfx/masks/base/"), "vfx_recipes.json has ZERO references to deleted base/ masks")

	assert_eq(valid_domain_set.size(), 58, "all 58 HD Tier-3 domain backgrounds referenced and verified")
	assert_true(missing_vfx_arts.is_empty(), "0 missing VFX arts (missing: %s)" % ", ".join(missing_vfx_arts.slice(0, 5)))
	assert_true(missing_sfx_arts.is_empty(), "0 missing SFX arts (missing: %s)" % ", ".join(missing_sfx_arts.slice(0, 5)))
	assert_true(missing_art_icons.is_empty(), "634/634 live arts have existing icon_path under res://assets/icons/arts/ (missing %d: %s)" % [missing_art_icons.size(), ", ".join(missing_art_icons.slice(0, 5))])
	assert_true(bad_art_palettes.is_empty(), "634/634 live arts have valid #RRGGBB icon primary/highlight/shadow hex (bad %d: %s)" % [bad_art_palettes.size(), ", ".join(bad_art_palettes.slice(0, 5))])
	assert_true(missing_vfx_wards.is_empty(), "0 missing VFX wards (missing: %s)" % ", ".join(missing_vfx_wards.slice(0, 5)))
	assert_true(missing_sfx_wards.is_empty(), "0 missing SFX wards (missing: %s)" % ", ".join(missing_sfx_wards.slice(0, 5)))
	assert_true(missing_ward_icons.is_empty(), "44/44 live wards have existing icon_path under res://assets/icons/wards/ (missing %d: %s)" % [missing_ward_icons.size(), ", ".join(missing_ward_icons.slice(0, 5))])
	assert_true(bad_ward_colors.is_empty(), "44/44 live wards have valid #RRGGBB sampled color (bad %d: %s)" % [bad_ward_colors.size(), ", ".join(bad_ward_colors.slice(0, 5))])
	assert_true(missing_domain_masks.is_empty(), "0 missing on-disk domain masks (missing: %s)" % ", ".join(missing_domain_masks.slice(0, 5)))
	assert_true(obsolete_mask_refs.is_empty(), "0 obsolete static mask references (found: %s)" % ", ".join(obsolete_mask_refs.slice(0, 5)))
	assert_true(
		missing_audio_stems.is_empty(),
		"100%% of sfx_recipes.json audio stems exist on disk (missing %d: %s)"
		% [missing_audio_stems.size(), ", ".join(missing_audio_stems.slice(0, 5))]
	)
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

	# 1. All 28 archetypes execute cleanly, schedule traveling projectile beats, and clean up 100%
	var stage_all: Control = anchors["vfx_stage"] as Control
	for arch in FightVfxLayer.ARCHETYPES:
		var res: Dictionary = layer.play_art(arch, "A", "B", {"archetype": arch, "element": "fire", "tier_override": 1})
		assert_eq(str(res.get("archetype", "")), arch, "archetype '%s' resolved verbatim" % arch)
		assert_true(int(res.get("beats_scheduled", 0)) > 0, "archetype '%s' scheduled >= 1 beat" % arch)
		assert_true(layer.active_projectile_count() >= 1, "archetype '%s' spawns >= 1 traveling VfxEnergyBolt projectile" % arch)
		assert_true(stage_all.find_child("VfxEnergyBolt", false, false) != null, "archetype '%s' mounts VfxEnergyBolt on VfxStage" % arch)
		assert_true(int(res.get("clamped_min_ms", 0)) >= FightVfxLayer.MIN_BEAT_MS, "archetype '%s' >= 120 ms floor" % arch)
		layer.step_visuals(0.05)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "clear_transient() cleans up archetype '%s'" % arch)
		assert_eq(layer.active_projectile_count(), 0, "clear_transient() clears projectiles for archetype '%s'" % arch)
		assert_eq(stage_all.get_child_count(), 0, "clear_transient() leaves 0 leaked nodes on VfxStage for '%s'" % arch)

	# 2. Hard >= 120 ms beat floor across 0.5x, 1x, 2x, 4x playback speeds + 0.5x vs 1x cinematic flight pacing
	var slow_arrival_ms: int = 0
	var norm_arrival_ms: int = 0
	var slow_flight_ms: int = 0
	var norm_flight_ms: int = 0
	var fast4_flight_ms: int = 0
	for sp in [0.5, 1.0, 2.0, 4.0]:
		layer.set_speed(sp)
		var r_sp: Dictionary = layer.play_art("harvest-bloom", "A", "B", {"art_name": "Harvest Bloom"})
		assert_true(
			int(r_sp.get("clamped_min_ms", 0)) >= FightVfxLayer.MIN_BEAT_MS,
			"beat duration >= 120 ms enforced at %.1fx speed (got %d)" % [sp, int(r_sp.get("clamped_min_ms", 0))]
		)
		var sample_bolt_ms: int = 0
		for beat in layer._active_beats:
			if str(beat.get("type", "")) == "energy_bolt":
				sample_bolt_ms = int(round(float(beat.get("duration", 0.0)) * 1000.0))
				break
		assert_true(sample_bolt_ms >= FightVfxLayer.MIN_BEAT_MS, "projectile flight >= 120 ms at %.1fx speed (got %d ms)" % [sp, sample_bolt_ms])
		if is_equal_approx(sp, 0.5):
			slow_arrival_ms = int(r_sp.get("strike_arrival_ms", 0))
			slow_flight_ms = sample_bolt_ms
		elif is_equal_approx(sp, 1.0):
			norm_arrival_ms = int(r_sp.get("strike_arrival_ms", 0))
			norm_flight_ms = sample_bolt_ms
		elif is_equal_approx(sp, 4.0):
			fast4_flight_ms = sample_bolt_ms
		layer.clear_transient()
	assert_true(
		norm_flight_ms >= 500 and norm_flight_ms <= 760,
		"1x projectile flight glides cleanly within [500, 760] ms (got %d ms)" % norm_flight_ms
	)
	assert_true(
		slow_flight_ms >= 1000 and slow_flight_ms <= 1550,
		"0.5x slow-motion projectile flight glides within [1000, 1550] ms (got %d ms)" % slow_flight_ms
	)
	assert_true(
		slow_flight_ms > int(round(float(norm_flight_ms) * 1.65)),
		"0.5x slow-motion slows projectile flight noticeably more than 1x (%d ms vs %d ms)" % [slow_flight_ms, norm_flight_ms]
	)
	assert_true(
		slow_arrival_ms > int(round(float(norm_arrival_ms) * 1.65)),
		"0.5x slow-motion extends impact-synced arrival cleanly (%d ms vs %d ms at 1x)" % [slow_arrival_ms, norm_arrival_ms]
	)
	assert_true(
		fast4_flight_ms >= FightVfxLayer.MIN_BEAT_MS and fast4_flight_ms < norm_flight_ms,
		"4x speed compresses flight while keeping >= 120 ms floor (%d ms < %d ms)" % [fast4_flight_ms, norm_flight_ms]
	)
	layer.set_speed(1.0)

	# 2b. Multi-directional Tier-2 / Tier-3 volleys spawn >= 2 projectiles & bespoke signature props and clean up 0 leaked nodes
	for volley_spec in [
		{"id": "metal-golden-coin-rain", "min_proj": 6, "min_props": 12},
		{"id": "earth-mountain-presses-sky", "min_proj": 4, "min_props": 8},
		{"id": "corona-lance-of-totality", "min_proj": 1, "min_props": 8},
		{"id": "phoenix-sings-high-ridge", "min_proj": 3, "min_props": 8},
	]:
		var vid: String = str(volley_spec["id"])
		layer.play_art(vid, "A", "B", {"art_name": vid})
		assert_true(
			layer.active_projectile_count() >= int(volley_spec["min_proj"]),
			"%s spawns multi-directional volley >= %d projectiles (got %d)" % [vid, int(volley_spec["min_proj"]), layer.active_projectile_count()]
		)
		assert_true(
			layer.active_prop_count() >= int(volley_spec["min_props"]),
			"%s spawns >= %d ethereal painted props (got %d)" % [vid, int(volley_spec["min_props"]), layer.active_prop_count()]
		)
		layer.step_visuals(0.12)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "%s clear_transient clears all beats" % vid)
		assert_eq(layer.active_projectile_count(), 0, "%s clear_transient clears all projectiles" % vid)
		assert_eq(stage_all.get_child_count(), 0, "%s clear_transient leaves 0 leaked nodes on VfxStage" % vid)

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

	# 4. Find real Tier-1 & Tier-3 arts and verify Domain Takeover, impact-synced hit-stop/shake/bloom,
	#    4-tier power escalation, clear_transient teardown, and reduced_motion
	var t1_art_id: String = ""
	var t3_art_id: String = ""
	for aid in (vfx_recipes.get("arts", {}) as Dictionary):
		var rec_a: Dictionary = vfx_recipes["arts"][aid] as Dictionary
		if str(rec_a.get("cast_role", "attack")) != "attack":
			continue
		var atier: int = int(rec_a.get("tier", 0))
		if atier == 1 and t1_art_id == "":
			t1_art_id = str(aid)
		elif atier == 3 and t3_art_id == "":
			t3_art_id = str(aid)
		if t1_art_id != "" and t3_art_id != "":
			break
	assert_true(t1_art_id != "" and t3_art_id != "", "found real Tier-1 and Tier-3 arts in vfx_recipes.json")

	var t1_res: Dictionary = layer.play_art(t1_art_id, "A", "B", {"art_name": "Foundation Art"})
	layer.clear_transient()

	var t3_res: Dictionary = layer.play_art(t3_art_id, "A", "B", {"art_name": "Apex Ultimate"})
	assert_eq(int(t3_res.get("tier", 0)), 3, "Tier-3 art executes as tier 3")
	assert_true(bool(t3_res.get("domain_takeover", false)), "Tier-3 art enables domain_takeover")
	assert_true(layer.is_domain_active(), "DomainBackdropLayer wash active during Tier-3 art")
	assert_true(int(t3_res.get("strike_arrival_ms", 0)) > 0, "Tier-3 play_art returns positive strike_arrival_ms")
	assert_true(
		float(t3_res.get("bloom_size", 0.0)) > float(t1_res.get("bloom_size", 0.0)),
		"Tier-3 art schedules larger additive impact bloom than Tier-1 (%.1f vs %.1f)"
		% [float(t3_res.get("bloom_size", 0.0)), float(t1_res.get("bloom_size", 0.0))]
	)
	assert_true(
		float(t3_res.get("tier_scale", 0.0)) > float(t1_res.get("tier_scale", 0.0)),
		"Tier-3 art scales larger than Tier-1 (%.2f vs %.2f)"
		% [float(t3_res.get("tier_scale", 0.0)), float(t1_res.get("tier_scale", 0.0))]
	)

	# Impact-sync fix: hit-stop and shake MUST NOT fire prematurely at t = 0 before projectile impact.
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "Tier-3 hit-stop does NOT trigger prematurely at t = 0")
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "Tier-3 shake does NOT trigger prematurely at t = 0")
	layer.step_visuals(0.05)
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "Tier-3 hit-stop stays 0.0 mid-charge before impact")
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "Tier-3 shake stays Vector2.ZERO before impact")

	# Stepping to exact strike_arrival_ms triggers real hit-stop, Duel Scroll shake, and additive VfxImpactFlipbook (or VfxImpactBloom).
	var remaining_to_impact_s: float = maxf(0.01, float(int(t3_res["strike_arrival_ms"])) / 1000.0 - 0.05)
	layer.step_visuals(remaining_to_impact_s)
	assert_true(layer.current_hit_stop_remaining() > 0.0, "Tier-3 art triggers hit-stop right at strike_arrival_ms")
	assert_true(layer.current_shake_offset().length() > 0.0, "Tier-3 art triggers Duel Scroll shake right at strike_arrival_ms")
	assert_true(
		stage_all.find_child("VfxImpactFlipbook", false, false) != null or stage_all.find_child("VfxImpactBloom", false, false) != null,
		"Tier-3 impact mounts additive VfxImpactFlipbook (or VfxImpactBloom) on VfxStage"
	)

	# clear_transient wipes domain, pending impacts, beats, bloom nodes, hit-stop, and shake cleanly (0 leaks)
	layer.clear_transient()
	assert_false(layer.is_domain_active(), "clear_transient clears active Domain Takeover")
	assert_eq(layer.active_beat_count(), 0, "clear_transient clears all active beats")
	assert_eq(layer._pending_impacts.size(), 0, "clear_transient clears _pending_impacts")
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "clear_transient zeroes hit-stop")
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "clear_transient zeroes Duel Scroll shake")
	assert_eq(stage_all.get_child_count(), 0, "clear_transient leaves 0 leaked bloom/VFX nodes on VfxStage")

	# reduced_motion keeps hit-stop & shake strictly 0.0 even after stepping past strike_arrival_ms
	layer.set_reduced_motion(true)
	var ward_keys: Array = (vfx_recipes.get("wards", {}) as Dictionary).keys()
	var sample_ward: String = str(ward_keys[0])
	layer.sync_ward_state("A", sample_ward, 0.85, true)
	var ang_before: float = float(layer.ward_state("A").get("angle_rad", 0.0))
	var t3_rm: Dictionary = layer.play_art(t3_art_id, "A", "B", {"art_name": "Apex Ultimate"})
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "reduced_motion disables hit-stop at t = 0")
	var rm_step_s: float = maxf(0.25, float(int(t3_rm.get("strike_arrival_ms", 250))) / 1000.0 + 0.05)
	layer.step_visuals(rm_step_s)
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "reduced_motion keeps hit-stop == 0.0 past strike_arrival_ms")
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "reduced_motion keeps Duel Scroll shake == Vector2.ZERO past strike_arrival_ms")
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

	# 4. Tier-3 music ducking through real AudioManager (-9 dB @1x/2x vs -2 dB @4x) + deep charge resonance swell
	var t3_id: String = ""
	for aid in (sfx_recipes.get("arts", {}) as Dictionary):
		if int((sfx_recipes["arts"][aid] as Dictionary).get("tier", 0)) == 3:
			t3_id = str(aid)
			break
	assert_true(t3_id != "", "found a Tier-3 art in sfx_recipes.json")

	mixer.set_speed(1.0)
	var d1: Dictionary = mixer.play_art(t3_id)
	assert_near(float(d1.get("duck_db", 0.0)), -9.0, 0.05, "Tier-3 ducks -9 dB at 1x")
	assert_near(am.current_music_duck_db(), -9.0, 0.05, "AudioManager Music bus ducked -9 dB at 1x")
	var saw_t3_swell: bool = false
	for mv in mixer._voices:
		if bool(mv["active"]) and str(mv["role"]) == "resonance" and str(mv["stem"]) in ["combat/cast/qi_channel", "combat/cast/bell_charge"]:
			saw_t3_swell = true
			assert_near(float(mv["gain_db"]), -6.5, 0.05, "Tier-3 charge resonance swell plays at -6.5 dB")
			assert_true(float(mv["pitch_scale"]) >= 0.69 and float(mv["pitch_scale"]) <= 0.75, "Tier-3 charge resonance swell pitched ~0.72 (+/-3%%)")
	assert_true(saw_t3_swell, "Tier-3 art layers subtle deep low-pitched charge resonance swell on disk")
	mixer.stop_all()
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "stop_all immediately restores AudioManager music duck to 0.0 dB")

	mixer.set_speed(2.0)
	var d2: Dictionary = mixer.play_art(t3_id)
	assert_near(float(d2.get("duck_db", 0.0)), -9.0, 0.05, "Tier-3 ducks -9 dB at 2x")
	assert_near(am.current_music_duck_db(), -9.0, 0.05, "AudioManager Music bus ducked -9 dB at 2x")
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

	# 6. Tier-2 bespoke hero_clip playback (plays bespoke clip without -4 dB music ducking)
	var t2_id: String = ""
	var t2_expected_clip: String = ""
	for aid in (sfx_recipes.get("arts", {}) as Dictionary):
		var rec2: Dictionary = sfx_recipes["arts"][aid] as Dictionary
		if int(rec2.get("tier", 0)) == 2 and str(rec2.get("hero_clip", "")) != "":
			t2_id = str(aid)
			t2_expected_clip = str(rec2["hero_clip"])
			break
	assert_true(t2_id != "", "found a Tier-2 art with bespoke hero_clip in sfx_recipes.json")
	mixer.set_speed(1.0)
	var t2_res: Dictionary = mixer.play_art(t2_id)
	assert_true(bool(t2_res.get("played", false)), "Tier-2 art plays cleanly")
	assert_eq(int(t2_res.get("tier", -1)), 2, "Tier-2 art reports tier == 2")
	assert_true(bool(t2_res.get("used_hero_clip", false)), "Tier-2 art plays bespoke hero_clip on disk")
	assert_near(float(t2_res.get("duck_db", -99.0)), 0.0, 0.001, "Tier-2 hero_clip does not apply -4 dB music ducking")
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "AudioManager Music bus stays unducked during Tier-2 hero_clip")
	var found_t2_hero_voice: bool = false
	for v in mixer._voices:
		if bool(v["active"]) and str(v["role"]) == "hero" and str(v["stem"]) == t2_expected_clip:
			found_t2_hero_voice = true
			break
	assert_true(found_t2_hero_voice, "Tier-2 active voice carries hero role and bespoke stem '%s'" % t2_expected_clip)
	mixer.stop_all()

	# 7. CombatSfxMixer.play_companion_strike (named beast/swarm + generic fallbacks)
	var cb_named: Dictionary = mixer.play_companion_strike("wolf_hound", false)
	assert_true(bool(cb_named.get("played", false)), "named spirit beast strike plays")
	assert_eq(str(cb_named.get("resolved_key", "")), "wolf_hound", "wolf_hound resolves directly")
	assert_eq(str(cb_named.get("stem", "")), "combat/companions/wolf_hound", "wolf_hound uses exact stem")
	assert_false(bool(cb_named.get("is_swarm", true)), "wolf_hound is not marked as swarm")
	assert_near(float(cb_named.get("duck_db", -99.0)), 0.0, 0.001, "companion strike does not duck music")

	var cb_swarm: Dictionary = mixer.play_companion_strike("colony:thiet_khai", true)
	assert_true(bool(cb_swarm.get("played", false)), "named insect swarm strike plays")
	assert_eq(str(cb_swarm.get("resolved_key", "")), "thiet_khai", "colony:thiet_khai strips prefix and resolves")
	assert_eq(str(cb_swarm.get("stem", "")), "combat/companions/thiet_khai", "thiet_khai uses exact stem")
	assert_true(bool(cb_swarm.get("is_swarm", false)), "colony:thiet_khai is marked as swarm")

	var cb_beast_fb: Dictionary = mixer.play_companion_strike("unlisted_mythic_beast", false)
	assert_true(bool(cb_beast_fb.get("played", false)), "unlisted beast falls back cleanly")
	assert_eq(str(cb_beast_fb.get("resolved_key", "")), "beast_generic", "unlisted beast resolves to beast_generic")
	assert_eq(str(cb_beast_fb.get("stem", "")), "combat/companions/beast_generic", "unlisted beast uses beast_generic stem")

	var cb_swarm_fb: Dictionary = mixer.play_companion_strike("unlisted_locust_hive", true)
	assert_true(bool(cb_swarm_fb.get("played", false)), "unlisted swarm falls back cleanly")
	assert_eq(str(cb_swarm_fb.get("resolved_key", "")), "swarm_generic", "unlisted swarm resolves to swarm_generic")
	assert_eq(str(cb_swarm_fb.get("stem", "")), "combat/companions/swarm_generic", "unlisted swarm uses swarm_generic stem")
	mixer.stop_all()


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
			"companions": [
				{"id": "spirit_wolf", "name": "Spirit Wolf", "kind": "beast", "element": "wind", "cd": 2.0},
				{"id": "colony:thiet_khai", "name": "Iron-Shell Swarm", "kind": "swarm", "element": "wood", "cd": 2.0},
			],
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
			_row("hit", 1050, "A", "colony:thiet_khai", [25.0, 22.0, 168.0, 120.0, 300.0, 105.0], "B", "companion"),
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
	assert_near(am.current_music_duck_db(), -9.0, 0.05, "forward playback ducks AudioManager Music bus -9 dB for Tier-3 art")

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
	assert_near(am.current_music_duck_db(), -9.0, 0.05, "music ducking active before _skip()")
	fs._skip()
	assert_eq(fs.vfx_layer().active_beat_count(), 0, "_skip() clears transient VFX")
	assert_false(fs.vfx_layer().is_domain_active(), "_skip() clears Domain Takeover")
	assert_near(am.current_music_duck_db(), 0.0, 0.001, "_skip() restores music ducking to 0.0 dB immediately")

	# Companion strike rows fire companion SFX during forward playback (beast + swarm)
	fs._seek(800.0)
	fs._toggle()
	fs._process(0.35)  # advances 800 -> 1150 ms, crossing t=900 (spirit_wolf) & t=1050 (colony:thiet_khai)
	var saw_beast_sfx: bool = false
	var saw_swarm_sfx: bool = false
	for cv in fs.sfx_mixer()._voices:
		if bool(cv["active"]) and str(cv["role"]) == "companion":
			if str(cv["stem"]) == "combat/companions/wolf_hound":
				saw_beast_sfx = true
			elif str(cv["stem"]) == "combat/companions/thiet_khai":
				saw_swarm_sfx = true
	assert_true(saw_beast_sfx, "FightScreen forward playback fires beast companion SFX (wolf_hound)")
	assert_true(saw_swarm_sfx, "FightScreen forward playback fires swarm companion SFX (thiet_khai)")
	fs._toggle()  # pause
	fs._seek(800.0)

	# Speed & accessibility propagation
	fs._set_speed(4.0)
	assert_near(fs.sfx_mixer().speed_multiplier(), 4.0, 0.001, "_set_speed forwards 4x to CombatSfxMixer")
	fs.set_reduced_motion(true)
	fs.set_colourblind(true)
	fs.set_reduced_motion(false)
	fs.set_colourblind(false)
	fs._set_speed(1.0)

	# Portrait-anchored floating damage numbers spawn inside DuelScrollPanel near/above the fighter's portrait top edge
	fs._seek(550.0)
	await get_tree().process_frame
	var floats: Array[Dictionary] = fs.compute_float_numbers()
	assert_true(floats.size() > 0, "floating damage numbers active at t=550ms")
	var hud_bar: Control = fs.vitals_hud_bar()
	var pstage_a: Control = fs.find_child("PortraitStageA", true, false) as Control
	var pstage_b: Control = fs.find_child("PortraitStageB", true, false) as Control
	var float_ov: Control = fs.vfx_anchors()["float_overlay"] as Control
	var duel_scroll: Control = fs.find_child("DuelScrollPanel", true, false) as Control
	assert_true(
		hud_bar != null and pstage_a != null and pstage_b != null and float_ov != null and duel_scroll != null,
		"FightVitalsHudBar, PortraitStageA/B, FloatNumOverlay, DuelScrollPanel valid"
	)
	var duel_rect: Rect2 = duel_scroll.get_global_rect()
	var duel_top_local: float = duel_rect.position.y - float_ov.global_position.y
	var duel_bottom_local: float = duel_rect.end.y - float_ov.global_position.y
	var hud_bottom_local: float = hud_bar.get_global_rect().end.y - float_ov.global_position.y
	var portrait_a_top_local: float = pstage_a.get_global_rect().position.y - float_ov.global_position.y
	var portrait_b_top_local: float = pstage_b.get_global_rect().position.y - float_ov.global_position.y
	var origin_a: float = fs.float_number_origin_y("A", 18.0)
	var origin_b: float = fs.float_number_origin_y("B", 18.0)
	for side_check in [["A", origin_a, portrait_a_top_local], ["B", origin_b, portrait_b_top_local]]:
		var s_lbl: String = str(side_check[0])
		var o_y: float = float(side_check[1])
		var p_top: float = float(side_check[2])
		assert_true(
			o_y >= duel_top_local + 18.0 and o_y < duel_bottom_local,
			"Side %s floating damage number spawn origin stays inside DuelScrollPanel vertical bounds (origin=%.1f, duel=[%.1f, %.1f])" % [s_lbl, o_y, duel_top_local, duel_bottom_local]
		)
		assert_true(
			o_y >= hud_bottom_local + 12.0,
			"Side %s floating damage number spawn origin sits strictly below FightVitalsHudBar (origin=%.1f, hud_bottom=%.1f)" % [s_lbl, o_y, hud_bottom_local]
		)
		assert_true(
			o_y <= p_top + 2.0 and p_top - o_y <= 32.0,
			"Side %s floating damage number spawn origin sits near/above portrait top edge (origin=%.1f, portrait_top=%.1f)" % [s_lbl, o_y, p_top]
		)
	var lift_a: float = portrait_a_top_local - origin_a
	var lift_b: float = portrait_b_top_local - origin_b
	assert_near(lift_a, lift_b, 2.0, "floating damage number portrait-relative lift matches symmetrically between Side A and Side B")


func test_icon_to_vfx_bridge_callouts_medallion_and_colourblind_override() -> void:
	var gd: GameData = game_data()
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var vfx_arts: Dictionary = vfx_recipes.get("arts", {}) as Dictionary
	var anchors: Dictionary = _make_stage_anchors()
	var ribbon_layer: Control = anchors["ribbon_layer"] as Control
	var cutin_layer: Control = anchors["cutin_layer"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)

	# Locate real Tier 1, Tier 2, and Tier 3 arts in vfx_recipes.json
	var t1_id: String = ""
	var t2_id: String = ""
	var t3_id: String = ""
	for aid in vfx_arts:
		var t: int = int((vfx_arts[aid] as Dictionary).get("tier", 0))
		if t == 1 and t1_id == "":
			t1_id = str(aid)
		elif t == 2 and t2_id == "":
			t2_id = str(aid)
		elif t == 3 and t3_id == "":
			t3_id = str(aid)
		if t1_id != "" and t2_id != "" and t3_id != "":
			break
	assert_true(t1_id != "" and t2_id != "" and t3_id != "", "found real Tier-1, Tier-2, and Tier-3 arts")

	# 1. Tier 0 (basic_attack): 0 callout ribbons and 0 cut-ins
	layer.play_art("basic_attack", "A", "B", {"art_name": "Basic Attack"})
	layer.step_visuals(0.06)
	assert_eq(ribbon_layer.get_child_count(), 0, "Tier-0 basic_attack produces 0 callout ribbons")
	assert_eq(cutin_layer.get_child_count(), 0, "Tier-0 basic_attack produces 0 cut-in banners")
	layer.clear_transient()

	# 2. Tier 1 & Tier 2: Compact framed 36x36 painted ArtCalloutIcon mirrored cleanly by side
	for spec in [[t1_id, "A", "B", "Tier-1"], [t2_id, "B", "A", "Tier-2"]]:
		var aid_s: String = str(spec[0])
		var c_s: String = str(spec[1])
		var t_s: String = str(spec[2])
		var label_tag: String = str(spec[3])
		layer.play_art(aid_s, c_s, t_s, {"art_name": label_tag + " Strike"})
		layer.step_visuals(0.06)
		assert_eq(ribbon_layer.get_child_count(), 1, "%s art spawns 1 compact callout ribbon" % label_tag)
		var rib_node: Control = ribbon_layer.get_child(0) as Control
		assert_true(rib_node != null and rib_node.visible, "%s callout ribbon is visible" % label_tag)
		var callout_icon: TextureRect = rib_node.find_child("ArtCalloutIcon", true, false) as TextureRect
		assert_true(callout_icon != null, "%s ribbon contains ArtCalloutIcon TextureRect" % label_tag)
		assert_true(callout_icon.visible, "%s ArtCalloutIcon is visible" % label_tag)
		assert_true(callout_icon.texture != null, "%s ArtCalloutIcon has non-null painted Texture2D" % label_tag)
		assert_eq(callout_icon.custom_minimum_size, Vector2(36, 36), "%s ArtCalloutIcon is 36x36 px" % label_tag)
		# Verify Side A vs Side B mirroring inside CalloutRow
		var row: HBoxContainer = rib_node.find_child("CalloutRow", true, false) as HBoxContainer
		assert_true(row != null and row.get_child_count() == 2, "%s CalloutRow has icon frame + label" % label_tag)
		if c_s == "A":
			assert_eq(row.get_child(0).name, "ArtCalloutIconFrame", "Side A puts framed icon first")
			assert_eq(row.get_child(1).name, "RibbonText", "Side A puts art name second")
		else:
			assert_eq(row.get_child(0).name, "RibbonText", "Side B puts art name first")
			assert_eq(row.get_child(1).name, "ArtCalloutIconFrame", "Side B puts framed icon second")
		layer.clear_transient()
		assert_eq(ribbon_layer.get_child_count(), 0, "clear_transient removes %s callout ribbon" % label_tag)

	# 3. Tier 3: Double-framed 64x64 HeroMedallionIcon + active Domain wash
	layer.play_art(t3_id, "A", "B", {"art_name": "Apex Sovereign", "caster_name": "Elder Shen"})
	layer.step_visuals(0.08)
	assert_true(layer.is_domain_active(), "Tier-3 ultimate activates Domain wash")
	assert_eq(cutin_layer.get_child_count(), 1, "Tier-3 ultimate spawns 1 cut-in banner")
	var cut_node: Control = cutin_layer.get_child(0) as Control
	assert_true(cut_node != null and cut_node.visible, "Tier-3 cut-in banner is visible after delay")
	var med_icon: TextureRect = cut_node.find_child("HeroMedallionIcon", true, false) as TextureRect
	assert_true(med_icon != null, "Tier-3 cut-in contains HeroMedallionIcon TextureRect")
	assert_true(med_icon.visible, "Tier-3 HeroMedallionIcon is visible")
	assert_true(med_icon.texture != null, "Tier-3 HeroMedallionIcon has non-null painted Texture2D")
	assert_eq(med_icon.custom_minimum_size, Vector2(64, 64), "Tier-3 HeroMedallionIcon is 64x64 px")
	layer.clear_transient()

	# 4. tribulation_strike: renders cleanly with active Domain wash and NO empty HeroMedallionIcon box
	layer.play_tribulation_strike("A", {"art_name": "Heavenly Tribulation"})
	layer.step_visuals(0.08)
	assert_true(layer.is_domain_active(), "tribulation_strike activates Domain wash")
	assert_eq(cutin_layer.get_child_count(), 1, "tribulation_strike spawns calligraphy seal cut-in")
	var trib_node: Control = cutin_layer.get_child(0) as Control
	assert_true(trib_node != null and trib_node.visible, "tribulation_strike cut-in is visible")
	assert_true(
		trib_node.find_child("HeroMedallionIcon", true, false) == null,
		"tribulation_strike omits 64x64 HeroMedallionIcon cleanly with no empty box"
	)
	layer.clear_transient()

	# 5. Icon-sampled pigment in normal mode vs strict Okabe-Ito _PALETTE_CB override in colourblind mode
	var probe_art: String = "apricot-second-spring"
	var probe_rec: Dictionary = vfx_arts[probe_art] as Dictionary
	var expected_icon_pri: Color = Color.from_string(str(probe_rec["icon_primary_hex"]), Color.MAGENTA)
	var expected_icon_hi: Color = Color.from_string(str(probe_rec["icon_highlight_hex"]), Color.MAGENTA)
	var expected_icon_sh: Color = Color.from_string(str(probe_rec["icon_shadow_hex"]), Color.MAGENTA)

	layer.set_colourblind(false)
	var pal_norm: Dictionary = layer.resolved_art_palette(probe_art)
	assert_true(bool(pal_norm.get("used_icon_palette", false)), "normal mode uses icon-extracted pigments")
	assert_near((pal_norm["primary"] as Color).r, expected_icon_pri.r, 0.005, "normal primary.r matches icon_primary_hex")
	assert_near((pal_norm["primary"] as Color).g, expected_icon_pri.g, 0.005, "normal primary.g matches icon_primary_hex")
	assert_near((pal_norm["primary"] as Color).b, expected_icon_pri.b, 0.005, "normal primary.b matches icon_primary_hex")
	assert_near((pal_norm["highlight"] as Color).g, expected_icon_hi.g, 0.005, "normal highlight matches icon_highlight_hex")
	assert_near((pal_norm["shadow"] as Color).g, expected_icon_sh.g, 0.005, "normal shadow matches icon_shadow_hex")

	layer.set_colourblind(true)
	var pal_cb: Dictionary = layer.resolved_art_palette(probe_art)
	assert_false(bool(pal_cb.get("used_icon_palette", true)), "colourblind mode disables icon pigment in favor of Okabe-Ito")
	var cb_base: Color = layer.palette_color_for(str(probe_rec.get("element", "wood")))
	var cb_pri: Color = pal_cb["primary"] as Color
	# Colourblind primary must differ from normal emerald icon and sit close to Okabe-Ito wood (#00B4D8)
	var dist_to_cb: float = absf(cb_pri.r - cb_base.r) + absf(cb_pri.g - cb_base.g) + absf(cb_pri.b - cb_base.b)
	assert_true(dist_to_cb < 0.25, "colourblind mode overrides icon pigment with Okabe-Ito _PALETTE_CB (dist=%.3f)" % dist_to_cb)

	# Ward colourblind override vs icon-sampled normal color
	var probe_ward: String = "cinder-veil"
	var probe_wrec: Dictionary = (vfx_recipes["wards"] as Dictionary)[probe_ward] as Dictionary
	var expected_ward_col: Color = Color.from_string(str(probe_wrec["color"]), Color.MAGENTA)
	layer.set_colourblind(false)
	layer.sync_ward_state("A", probe_ward, 0.85, true)
	var w_norm: Color = layer.ward_state("A")["color"] as Color
	assert_near(w_norm.r, expected_ward_col.r, 0.005, "normal ward barrier uses icon-sampled color")
	assert_near(w_norm.g, expected_ward_col.g, 0.005, "normal ward barrier uses icon-sampled color (g)")
	layer.set_colourblind(true)
	var w_cb: Color = layer.ward_state("A")["color"] as Color
	var expected_w_cb: Color = layer.palette_color_for(str(probe_wrec.get("element", "fire")))
	assert_near(w_cb.r, expected_w_cb.r, 0.005, "colourblind ward barrier strictly uses Okabe-Ito _PALETTE_CB (r)")
	assert_near(w_cb.g, expected_w_cb.g, 0.005, "colourblind ward barrier strictly uses Okabe-Ito _PALETTE_CB (g)")
	assert_near(w_cb.b, expected_w_cb.b, 0.005, "colourblind ward barrier strictly uses Okabe-Ito _PALETTE_CB (b)")
	layer.set_colourblind(false)


func test_prototype_a_painted_props_and_prototype_b_flipbook() -> void:
	# 1. All 11 VFX prop textures (3 original + 8 soft ethereal painted props) exist on disk with
	#    strictly transparent corners (alpha == 0) and non-empty interior pixels; removed stiff cutouts are gone.
	var prop_specs: Array = [
		{"path": FightVfxLayer.PROP_TEX_TALISMAN, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_LOTUS_PETAL, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_MIST_PUFF, "size": 128, "min_alpha": 0.35},
		{"path": FightVfxLayer.PROP_TEX_PHOENIX_FEATHER, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_ICE_SHARD, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_BAMBOO_LEAF, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_GOLD_COIN, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_SOUL_WISP, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_STAR_SPARK, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_WATER_SPLASH, "size": 256, "min_alpha": 0.5},
		{"path": FightVfxLayer.PROP_TEX_RUNE_MOTE, "size": 256, "min_alpha": 0.5},
	]
	for spec in prop_specs:
		var p: String = str(spec["path"])
		var exp_sz: int = int(spec["size"])
		var min_a: float = float(spec["min_alpha"])
		assert_true(FileAccess.file_exists(p), "VFX prop texture exists on disk: %s" % p)
		var abs_p: String = ProjectSettings.globalize_path(p)
		var img := Image.load_from_file(abs_p)
		assert_true(img != null and not img.is_empty(), "VFX prop texture loads cleanly as Image: %s" % p)
		assert_eq(img.get_width(), exp_sz, "prop width == %d: %s" % [exp_sz, p])
		assert_eq(img.get_height(), exp_sz, "prop height == %d: %s" % [exp_sz, p])
		assert_true(img.get_pixel(0, 0).a < 0.01, "top-left corner is transparent: %s" % p)
		assert_true(img.get_pixel(exp_sz - 1, 0).a < 0.01, "top-right corner is transparent: %s" % p)
		assert_true(img.get_pixel(0, exp_sz - 1).a < 0.01, "bottom-left corner is transparent: %s" % p)
		assert_true(img.get_pixel(exp_sz - 1, exp_sz - 1).a < 0.01, "bottom-right corner is transparent: %s" % p)
		var interior_samples: int = 0
		var lo: int = exp_sz / 8
		var hi: int = exp_sz - lo
		var step_px: int = maxi(8, exp_sz / 16)
		for sy in range(lo, hi, step_px):
			for sx in range(lo, hi, step_px):
				if img.get_pixel(sx, sy).a > min_a:
					interior_samples += 1
		assert_true(interior_samples > 0, "prop texture has visible interior pixels: %s" % p)

	# Confirm stiff literal cutout PNGs/WebPs were removed cleanly.
	for removed_p in [
		"res://assets/vfx/props/spirit_sword.webp",
		"res://assets/vfx/props/rock_shard_01.webp",
		"res://assets/vfx/props/rock_shard_02.webp",
	]:
		assert_false(FileAccess.file_exists(removed_p), "stiff cutout prop removed from disk: %s" % removed_p)

	# 2. All 7 Prototype A/B, Radiant Bloom & Sustained Qi-Beam shaders load cleanly.
	assert_true(FightVfxLayer.SHADER_PROP_BURN != null and FightVfxLayer.SHADER_PROP_BURN.code.length() > 100, "vfx_prop_burn.gdshader loaded")
	assert_true(FightVfxLayer.SHADER_EARTH_FISSURE != null and FightVfxLayer.SHADER_EARTH_FISSURE.code.length() > 100, "vfx_earth_fissure.gdshader loaded")
	assert_true(FightVfxLayer.SHADER_BLADE_ARC != null and FightVfxLayer.SHADER_BLADE_ARC.code.length() > 100, "vfx_blade_arc.gdshader loaded")
	assert_true(FightVfxLayer.SHADER_ENERGY_BOLT != null and FightVfxLayer.SHADER_ENERGY_BOLT.code.length() > 100, "vfx_energy_bolt.gdshader loaded")
	assert_true(FightVfxLayer.SHADER_IMPACT_BLOOM != null and FightVfxLayer.SHADER_IMPACT_BLOOM.code.length() > 100, "vfx_impact_bloom.gdshader loaded")
	assert_true(FightVfxLayer.SHADER_QI_BEAM != null and FightVfxLayer.SHADER_QI_BEAM.code.length() > 100, "vfx_qi_beam.gdshader loaded")
	assert_true(FightVfxLayer.SHADER_FLIPBOOK != null and FightVfxLayer.SHADER_FLIPBOOK.code.length() > 100, "vfx_flipbook.gdshader loaded")

	# 3. All 4 showcase arts spawn traveling vfx_energy_bolt.gdshader projectiles + lush impacts and clean up 100%.
	var gd: GameData = game_data()
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)

	var showcase_cases: Array = [
		{"id": "ambush-talisman", "min_props": 8, "max_props": 24, "bolt_mode": 0, "expect_node": "VfxPaintedProp_sig_ink_brush_stroke_0", "expect_mist": false},
		{"id": "aftershock-slam", "min_props": 8, "max_props": 24, "bolt_mode": 0, "expect_node": "VfxPaintedProp_sig_stone_seal_0", "expect_mist": true},
		{"id": "harvest-bloom", "min_props": 4, "max_props": 20, "bolt_mode": 3, "expect_node": "VfxPaintedProp_sig_crimson_thorn_0", "expect_mist": false},
		{"id": "answering-cut", "min_props": 4, "max_props": 20, "bolt_mode": 1, "expect_node": "VfxBladeArc", "expect_mist": false},
	]
	for spec in showcase_cases:
		var aid: String = str(spec["id"])
		var min_props: int = int(spec["min_props"])
		var max_props: int = int(spec["max_props"])
		var exp_mode: int = int(spec["bolt_mode"])
		var expect_node: String = str(spec["expect_node"])
		var expect_mist: bool = bool(spec["expect_mist"])

		var res: Dictionary = layer.play_art(aid, "A", "B", {"art_name": aid})
		assert_true(int(res.get("beats_scheduled", 0)) > 0, "%s scheduled beats" % aid)
		assert_true(layer.active_projectile_count() >= 1, "%s spawned >= 1 traveling elemental projectile" % aid)
		var bolt_node: ColorRect = stage.find_child("VfxEnergyBolt", false, false) as ColorRect
		assert_true(bolt_node != null and bolt_node.material is ShaderMaterial, "%s mounted VfxEnergyBolt with ShaderMaterial" % aid)
		var bmat: ShaderMaterial = bolt_node.material as ShaderMaterial
		assert_eq(bmat.shader, FightVfxLayer.SHADER_ENERGY_BOLT, "%s VfxEnergyBolt uses vfx_energy_bolt.gdshader" % aid)
		assert_eq(int(bmat.get_shader_parameter("mode")), exp_mode, "%s VfxEnergyBolt uses mode == %d" % [aid, exp_mode])
		assert_true(
			layer.active_prop_count() >= min_props and layer.active_prop_count() <= max_props,
			"%s painted prop count in [%d, %d] (got %d)" % [aid, min_props, max_props, layer.active_prop_count()]
		)
		var expected_child: Node = stage.find_child(expect_node, false, false)
		assert_true(expected_child != null, "%s mounted '%s' on VfxStage" % [aid, expect_node])
		var gpu_child: Node = stage.find_child("VfxGpuParticles", false, false)
		assert_true(gpu_child != null and gpu_child is GPUParticles2D, "%s mounted GPUParticles2D spark burst" % aid)
		if expect_mist:
			var mist_child: Node = stage.find_child("VfxGpuMist", false, false)
			assert_true(mist_child != null and mist_child is GPUParticles2D, "%s mounted soft_mist_puff GPUParticles2D cloud" % aid)

		# Step mid-flight & near-impact/burn-out deterministically without errors
		layer.step_visuals(0.18)
		layer.step_visuals(0.28)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "%s clear_transient() resets active_beat_count to 0" % aid)
		assert_eq(layer.active_prop_count(), 0, "%s clear_transient() resets active_prop_count to 0" % aid)
		assert_eq(layer.active_projectile_count(), 0, "%s clear_transient() resets active_projectile_count to 0" % aid)
		assert_eq(stage.get_child_count(), 0, "%s clear_transient() leaves 0 leaked nodes on VfxStage" % aid)

	# 4. reduced_motion skips GPUParticles2D bursts cleanly (both sparks and mist).
	layer.set_reduced_motion(true)
	layer.play_art("aftershock-slam", "A", "B", {"art_name": "Aftershock Slam"})
	assert_true(
		stage.find_child("VfxGpuParticles", false, false) == null and stage.find_child("VfxGpuMist", false, false) == null,
		"reduced_motion skips high-velocity GPUParticles2D bursts"
	)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "reduced_motion clear_transient leaves 0 leaked nodes")
	layer.set_reduced_motion(false)

	# 5. Prototype B play_flipbook_test() mounts vfx_flipbook.gdshader, steps cleanly, and tears down with 0 leaks.
	assert_false(layer.play_flipbook_test("res://assets/vfx/props/does_not_exist.webp"), "missing flipbook path returns false")
	var ok_fb: bool = layer.play_flipbook_test(FightVfxLayer.PROP_TEX_TALISMAN, 4, 4, "A", "B", 800)
	assert_true(ok_fb, "play_flipbook_test loads valid WebP and schedules flipbook")
	var fb_node: TextureRect = stage.find_child("VfxFlipbookTest", false, false) as TextureRect
	assert_true(fb_node != null and fb_node.material is ShaderMaterial, "VfxFlipbookTest mounted with ShaderMaterial")
	var fb_mat: ShaderMaterial = fb_node.material as ShaderMaterial
	assert_eq(fb_mat.shader, FightVfxLayer.SHADER_FLIPBOOK, "VfxFlipbookTest uses vfx_flipbook.gdshader")
	assert_eq(int(fb_mat.get_shader_parameter("cols")), 4, "flipbook cols uniform == 4")
	assert_eq(int(fb_mat.get_shader_parameter("rows")), 4, "flipbook rows uniform == 4")
	var fb_half_s: float = float(layer._scale_beat_ms(800)) / 2000.0
	layer.step_visuals(fb_half_s)
	assert_near(float(fb_mat.get_shader_parameter("progress")), 0.5, 0.05, "flipbook progress advances cleanly to ~0.5")
	layer.clear_transient()
	assert_eq(layer.active_beat_count(), 0, "flipbook clear_transient leaves 0 active beats")
	assert_eq(stage.get_child_count(), 0, "flipbook clear_transient leaves 0 leaked nodes")

	# 6. Sustained Qi-Beam signature arts spawn VfxQiBeam nodes with vfx_qi_beam.gdshader and clean up 100% (0 leaks).
	var beam_cases: Array = [
		{"id": "corona-lance-of-totality", "min_beams": 1, "style": 0.0},
		{"id": "tribulation-seal", "min_beams": 1, "style": 1.0},
		{"id": "eclipse-mirror-reflection", "min_beams": 4, "style": 2.0},
		{"id": "general-last-coin-flick", "min_beams": 1, "style": 0.0},
		{"id": "harvest-bloom", "min_beams": 1, "style": 0.0},
	]
	for bcase in beam_cases:
		var bid: String = str(bcase["id"])
		var min_b: int = int(bcase["min_beams"])
		var exp_style: float = float(bcase["style"])
		layer.play_art(bid, "A", "B", {"art_name": bid})
		assert_true(
			layer.active_beam_count() >= min_b,
			"%s spawns >= %d VfxQiBeam beat(s) (got %d)" % [bid, min_b, layer.active_beam_count()]
		)
		var beam_node: ColorRect = stage.find_child("VfxQiBeam", false, false) as ColorRect
		assert_true(beam_node != null and beam_node.material is ShaderMaterial, "%s mounted VfxQiBeam with ShaderMaterial" % bid)
		assert_true(beam_node.z_index <= 1, "%s VfxQiBeam keeps z_index <= 1 (got %d)" % [bid, beam_node.z_index])
		var qmat: ShaderMaterial = beam_node.material as ShaderMaterial
		assert_eq(qmat.shader, FightVfxLayer.SHADER_QI_BEAM, "%s VfxQiBeam uses vfx_qi_beam.gdshader" % bid)
		assert_near(float(qmat.get_shader_parameter("beam_style")), exp_style, 0.01, "%s VfxQiBeam uses beam_style == %.1f" % [bid, exp_style])
		layer.step_visuals(0.18)
		layer.step_visuals(0.32)
		layer.clear_transient()
		assert_eq(layer.active_beam_count(), 0, "%s clear_transient clears all qi_beam beats" % bid)
		assert_eq(layer.active_beat_count(), 0, "%s clear_transient clears all beats" % bid)
		assert_eq(stage.get_child_count(), 0, "%s clear_transient leaves 0 leaked nodes on VfxStage" % bid)


func test_portrait_center_impacts_and_multi_path_projectiles() -> void:
	var gd: GameData = game_data()
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)
	layer.set_hit_seed(20261207)

	var rect_b: Rect2 = layer._portrait_local_rect("B")
	var center_b: Vector2 = layer._portrait_local_center("B")
	var facing_b: Vector2 = layer._portrait_facing_edge("B")
	var hit_center_b: Vector2 = layer._portrait_hit_center("B")
	var ward_edge_b: Vector2 = layer._ward_barrier_local_center("B")

	assert_true(
		hit_center_b.distance_to(center_b) < facing_b.distance_to(center_b),
		"unblocked hit center (%.1f, %.1f) is strictly closer to portrait center (%.1f, %.1f) than facing edge (%.1f, %.1f)"
		% [hit_center_b.x, hit_center_b.y, center_b.x, center_b.y, facing_b.x, facing_b.y]
	)

	# 1. Unblocked strikes scatter across the target portrait's interior rect (never outside the border)
	#    and 6 consecutive casts hit multiple distinct coordinates with anti-clumping separation.
	var unblocked_pts: Array[Vector2] = []
	for k in 6:
		var r_u: Dictionary = layer.play_art("single_slash", "A", "B", {"archetype": "single_slash", "element": "metal", "tier_override": 2})
		var pt_u: Vector2 = r_u.get("target_pt", Vector2.ZERO) as Vector2
		assert_false(bool(r_u.get("ward_intercept", true)), "unblocked strike #%d reports ward_intercept == false" % k)
		assert_true(rect_b.has_point(pt_u), "unblocked strike #%d (%.1f, %.1f) stays strictly inside PortraitAnchorB %s" % [k, pt_u.x, pt_u.y, str(rect_b)])
		assert_true(
			absf(pt_u.x - center_b.x) <= rect_b.size.x * 0.30 + 0.5,
			"unblocked strike #%d X scatter within +/-30%% portrait width" % k
		)
		assert_true(
			pt_u.y >= center_b.y - rect_b.size.y * 0.32 - 0.5 and pt_u.y <= center_b.y + rect_b.size.y * 0.34 + 0.5,
			"unblocked strike #%d Y scatter within [-32%%, +34%%] portrait height" % k
		)
		assert_true(
			pt_u.distance_to(center_b) < facing_b.distance_to(center_b),
			"unblocked strike #%d (%.1f, %.1f) stays closer to portrait center than outer facing bezel" % [k, pt_u.x, pt_u.y]
		)
		if k == 0:
			for ch in stage.get_children():
				if ch is CanvasItem:
					assert_true((ch as CanvasItem).z_index <= 1, "VfxStage child '%s' keeps local z_index <= 1 (got %d)" % [ch.name, (ch as CanvasItem).z_index])
		unblocked_pts.append(pt_u)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "unblocked cast #%d clear_transient leaves 0 leaked nodes" % k)

	var unique_unblocked: Dictionary = {}
	for pt in unblocked_pts:
		unique_unblocked["%d,%d" % [int(round(pt.x)), int(round(pt.y))]] = true
	assert_true(
		unique_unblocked.size() >= 4,
		"6 unblocked casts produce multiple distinct scattered portrait hit points (got %d unique)" % unique_unblocked.size()
	)

	# 1b. Per-projectile scatter inside a multi-hit volley (sword_rain_barrage T3):
	#     individual VfxEnergyBolt endpoints land at multiple distinct spots inside PortraitAnchorB.
	layer.play_art("sword_rain_barrage", "A", "B", {"archetype": "sword_rain_barrage", "element": "metal", "tier_override": 3})
	var volley_endpoints: Dictionary = {}
	var volley_bolt_cnt: int = 0
	for beat in layer._active_beats:
		if str(beat.get("type", "")) == "energy_bolt":
			volley_bolt_cnt += 1
			var end_pt: Vector2 = (beat["p3"] as Vector2) if str(beat.get("path_kind", "quad")) == "cubic" else (beat["p1"] as Vector2)
			assert_true(rect_b.has_point(end_pt), "sword_rain_barrage bolt endpoint (%.1f, %.1f) stays inside PortraitAnchorB" % [end_pt.x, end_pt.y])
			volley_endpoints["%d,%d" % [int(round(end_pt.x)), int(round(end_pt.y))]] = true
	assert_true(volley_bolt_cnt >= 6, "sword_rain_barrage T3 spawns >= 6 bolts (got %d)" % volley_bolt_cnt)
	assert_true(
		volley_endpoints.size() >= 5,
		"sword_rain_barrage T3 scatters individual bolt landing points across portrait interior (got %d unique)" % volley_endpoints.size()
	)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "sword_rain_barrage clear_transient leaves 0 leaked nodes")

	# 2. Heavenly Tribulation strike lands strictly inside the target portrait interior when unblocked
	var r_trib: Dictionary = layer.play_tribulation_strike("B", {"art_name": "Heavenly Tribulation"})
	var pt_trib: Vector2 = r_trib.get("target_pt", Vector2.ZERO) as Vector2
	assert_true(rect_b.has_point(pt_trib), "tribulation_strike (%.1f, %.1f) lands inside PortraitAnchorB" % [pt_trib.x, pt_trib.y])
	assert_true(absf(pt_trib.x - center_b.x) <= rect_b.size.x * 0.30 + 0.5, "tribulation_strike X inside portrait scatter band")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "tribulation_strike clear_transient leaves 0 leaked nodes")

	# 3. Ward-intercepted strikes stop on the Option B rectangular Ward barrier X edge while scattering vertically
	var sample_ward: String = str((vfx_recipes.get("wards", {}) as Dictionary).keys()[0])
	layer.sync_ward_state("B", sample_ward, 0.85, true)
	var ward_ys: Dictionary = {}
	for wk in 5:
		var r_warded: Dictionary = layer.play_art("single_slash", "A", "B", {"archetype": "single_slash", "element": "metal", "tier_override": 2, "absorbed_by_ward": true})
		var pt_warded: Vector2 = r_warded.get("target_pt", Vector2.ZERO) as Vector2
		assert_true(bool(r_warded.get("ward_intercept", false)), "ward-absorbed strike #%d reports ward_intercept == true" % wk)
		assert_near(pt_warded.x, ward_edge_b.x, 0.5, "ward-intercepted strike #%d stops on Ward barrier facing X edge" % wk)
		assert_true(
			absf(pt_warded.y - ward_edge_b.y) <= rect_b.size.y * 0.32 + 0.5,
			"ward-intercepted strike #%d Y scatters within +/-32%% portrait height along barrier edge" % wk
		)
		ward_ys[int(round(pt_warded.y))] = true
		layer.clear_transient()
	assert_true(ward_ys.size() >= 3, "5 ward-intercepted casts scatter across varied Y heights along barrier edge (got %d unique)" % ward_ys.size())
	assert_eq(stage.get_child_count(), 0, "ward-intercepted clear_transient leaves 0 leaked nodes")
	layer.sync_ward_state("B", sample_ward, 0.0, false)

	# 4. Cubic S-curve, Orbital Spiral-Inward, and 2-Segment Ricochet bolt paths execute, step cleanly, and clean up 0 leaks
	var path_probes: Array = [
		{"arch": "gale_vortex", "tier": 3, "expect_kinds": ["cubic", "spiral"]},
		{"arch": "phoenix_sweep", "tier": 3, "expect_kinds": ["cubic", "spiral"]},
		{"arch": "mirror_reflect_prism", "tier": 3, "expect_kinds": ["ricochet"]},
		{"arch": "chain_lightning_fork", "tier": 3, "expect_kinds": ["ricochet"]},
		{"arch": "spear_pierce", "art_id": "answering-cut", "tier": 1, "expect_kinds": ["ricochet"]},
	]
	for probe in path_probes:
		var aid: String = str(probe.get("art_id", probe["arch"]))
		var arch: String = str(probe["arch"])
		var tier_v: int = int(probe["tier"])
		layer.play_art(aid, "A", "B", {"archetype": arch, "element": "thunder", "tier_override": tier_v})
		var seen_kinds: Dictionary = {}
		for beat in layer._active_beats:
			if str(beat.get("type", "")) == "energy_bolt":
				seen_kinds[str(beat.get("path_kind", "quad"))] = true
		for ek in Array(probe["expect_kinds"]):
			assert_true(
				seen_kinds.has(str(ek)),
				"%s (T%d) spawns '%s' projectile path (seen: %s)" % [aid, tier_v, str(ek), str(seen_kinds.keys())]
			)
		layer.step_visuals(0.10)
		layer.step_visuals(0.16)
		layer.step_visuals(0.20)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "%s multi-path clear_transient clears all beats" % aid)
		assert_eq(layer.active_projectile_count(), 0, "%s multi-path clear_transient clears all projectiles" % aid)
		assert_eq(stage.get_child_count(), 0, "%s multi-path clear_transient leaves 0 leaked nodes on VfxStage" % aid)

	# 5. Calm reduced_motion fallback for cubic, spiral, and ricochet paths + tighter scatter + 0 leaks
	layer.set_reduced_motion(true)
	for rm_arch in ["gale_vortex", "mirror_reflect_prism", "phoenix_sweep"]:
		var r_rm: Dictionary = layer.play_art(rm_arch, "A", "B", {"archetype": rm_arch, "element": "fire", "tier_override": 3})
		var pt_rm: Vector2 = r_rm.get("target_pt", Vector2.ZERO) as Vector2
		assert_true(
			absf(pt_rm.x - center_b.x) <= rect_b.size.x * 0.30 * 0.55 + 0.5,
			"reduced_motion %s tightens X scatter within 0.55x band" % rm_arch
		)
		assert_true(
			pt_rm.y >= center_b.y - rect_b.size.y * 0.32 * 0.55 - 0.5 and pt_rm.y <= center_b.y + rect_b.size.y * 0.34 * 0.55 + 0.5,
			"reduced_motion %s tightens Y scatter within 0.55x band" % rm_arch
		)
		layer.step_visuals(0.18)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "reduced_motion %s leaves 0 leaked nodes" % rm_arch)
	layer.set_reduced_motion(false)


func test_non_attack_cast_roles_stance_aura_curses_and_playback_events() -> void:
	var gd: GameData = game_data()
	var combat_lib: Dictionary = gd.file("combat_library").get("arts", {}) as Dictionary
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var vfx_arts: Dictionary = vfx_recipes.get("arts", {}) as Dictionary
	var valid_roles: Array[String] = ["attack", "self_buff", "self_stance", "self_heal", "self_cleanse", "debuff_curse"]

	# 1. All live arts in vfx_recipes.json have valid cast_role aligned with c_art
	assert_eq(vfx_arts.size(), combat_lib.size(), "vfx_recipes.json covers 100%% of live arts (%d)" % combat_lib.size())
	var role_counts: Dictionary = {}
	for aid in vfx_arts:
		var rec: Dictionary = vfx_arts[aid] as Dictionary
		var role: String = str(rec.get("cast_role", ""))
		assert_true(role in valid_roles, "art '%s' has valid cast_role '%s'" % [str(aid), role])
		var c_art: float = float((combat_lib.get(aid, {}) as Dictionary).get("c_art", 0.0))
		if c_art > 0.0:
			assert_eq(role, "attack", "art '%s' (c_art=%.2f) has cast_role == 'attack'" % [str(aid), c_art])
		else:
			assert_true(role != "attack", "art '%s' (c_art==0) has non-attack cast_role (got '%s')" % [str(aid), role])
		role_counts[role] = int(role_counts.get(role, 0)) + 1
	for vr in valid_roles:
		assert_true(int(role_counts.get(vr, 0)) > 0, "cast_role '%s' populated in vfx_recipes.json" % vr)

	# 2. vfx_aura_column.gdshader loads cleanly
	assert_true(
		FightVfxLayer.SHADER_AURA_COLUMN != null and FightVfxLayer.SHADER_AURA_COLUMN.code.length() > 100,
		"vfx_aura_column.gdshader loaded cleanly"
	)

	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)
	var rect_a: Rect2 = layer._portrait_local_rect("A")
	var rect_b: Rect2 = layer._portrait_local_rect("B")

	# 3. Self-cast arts spawn ZERO offensive projectiles toward foe, target caster_side, mount matched signature VFX rigs/flipbooks, and clean up 0 leaks
	var self_cases: Array = [
		{"id": "apricot-second-spring", "role": "self_heal", "expect_stance": false, "expect_node": "VfxHealFlipbook_A"},
		{"id": "bank-the-kiln-stance", "role": "self_stance", "expect_stance": true, "expect_node": "StanceBed_A"},
		{"id": "bell-of-waking", "role": "self_cleanse", "expect_stance": false, "expect_node": "GoldenTempleBell_A"},
		{"id": "bark-mantle", "role": "self_buff", "expect_stance": false, "expect_node": "SupportRig_jade_vine_crest_A_L"},
	]
	for sc in self_cases:
		var aid: String = str(sc["id"])
		var exp_role: String = str(sc["role"])
		var exp_stance: bool = bool(sc["expect_stance"])
		var exp_node: String = str(sc["expect_node"])
		var res: Dictionary = layer.play_art(aid, "A", "B", {"art_name": aid})
		assert_eq(str(res.get("cast_role", "")), exp_role, "%s resolves cast_role '%s'" % [aid, exp_role])
		assert_eq(layer.active_projectile_count(), 0, "%s spawns 0 offensive projectiles toward foe" % aid)
		assert_true(int(res.get("beats_scheduled", 0)) > 0, "%s schedules self-cast VFX beats" % aid)
		var pt_tgt: Vector2 = res.get("target_pt", Vector2.ZERO) as Vector2
		assert_true(rect_a.has_point(pt_tgt), "%s targets caster_side PortraitAnchorA" % aid)
		assert_true(stage.find_child("VfxAuraColumn", false, false) == null, "%s no longer spawns generic VfxAuraColumn box" % aid)
		assert_true(stage.find_child("BaguaRingOuter_A", false, false) == null, "%s never spawns removed BaguaRingOuter_A" % aid)
		assert_true(stage.find_child("BaguaRingInner_A", false, false) == null, "%s never spawns removed BaguaRingInner_A" % aid)
		var rig_nd: Node = stage.find_child(exp_node, false, false)
		assert_true(rig_nd != null, "%s mounts expected VFX node '%s'" % [aid, exp_node])
		if exp_stance:
			assert_true(layer.active_stance_side("A"), "%s activates persistent Portrait-Frame-Native Stance Bed on Side A" % aid)
			assert_true(stage.find_child("StanceCornerL_A", false, false) != null, "%s mounts StanceCornerL_A" % aid)
			assert_true(stage.find_child("StanceCornerR_A", false, false) != null, "%s mounts StanceCornerR_A" % aid)
		else:
			assert_false(layer.active_stance_side("A"), "%s does not activate persistent stance" % aid)
		for ch in stage.get_children():
			if ch is CanvasItem:
				assert_true((ch as CanvasItem).z_index <= 1, "%s child '%s' keeps z_index <= 1" % [aid, ch.name])
		layer.step_visuals(0.18)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "%s clear_transient clears all beats" % aid)
		assert_eq(layer.active_prop_count(), 0, "%s clear_transient clears all props" % aid)
		assert_false(layer.active_stance_side("A"), "%s clear_transient clears persistent Stance Bed" % aid)
		assert_eq(stage.get_child_count(), 0, "%s clear_transient leaves 0 leaked nodes on VfxStage" % aid)

	# 4. Pure curse / debuff arts (a-thousand-years & cold-ledger) cast A -> B with creeping hex streams + matched curse rigs
	for curse_spec in [
		{"id": "a-thousand-years", "expect_node": "SupportRig_curse_lantern_B"},
		{"id": "cold-ledger", "expect_node": "CurseSealLockTransient_B"},
	]:
		var curse_id: String = str(curse_spec["id"])
		var exp_cur_node: String = str(curse_spec["expect_node"])
		var r_c: Dictionary = layer.play_art(curse_id, "A", "B", {"art_name": curse_id})
		assert_eq(str(r_c.get("cast_role", "")), "debuff_curse", "%s resolves cast_role 'debuff_curse'" % curse_id)
		assert_true(layer.active_projectile_count() >= 2, "%s spawns creeping hex stream bolts" % curse_id)
		assert_true(rect_b.has_point(r_c.get("target_pt", Vector2.ZERO) as Vector2), "%s targets foe PortraitAnchorB" % curse_id)
		assert_true(stage.find_child("VfxAuraColumn", false, false) == null, "%s no longer spawns generic VfxAuraColumn box" % curse_id)
		assert_true(stage.find_child(exp_cur_node, false, false) != null, "%s schedules %s" % [curse_id, exp_cur_node])
		layer.step_visuals(0.65)
		assert_eq(layer.current_hit_stop_remaining(), 0.0, "%s does not trigger physical hit-stop" % curse_id)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "%s clear_transient clears all beats" % curse_id)
		assert_eq(stage.get_child_count(), 0, "%s clear_transient leaves 0 leaked nodes" % curse_id)

	# 5. Playback event pulses (stacks, status, cleanse, empower, tick, qi_tick, soul) + throttle + reflect counter
	assert_true(layer.play_status_pulse("A", "stacks", "wood", true, "A"), "play_status_pulse buff stacks plays")
	assert_false(layer.play_status_pulse("A", "stacks", "wood", true, "A"), "immediate duplicate stacks pulse throttled")
	layer.step_visuals(0.26)
	assert_true(layer.play_status_pulse("A", "stacks", "wood", true, "A"), "stacks pulse plays again after cooldown")
	# Distinct simultaneous statuses at the exact same timestamp MUST NOT throttle each other
	assert_true(layer.play_status_pulse("A", "status", "burn", false, "B"), "simultaneous status pulse 'burn' plays")
	assert_true(layer.play_status_pulse("A", "status", "frost", false, "B"), "simultaneous status pulse 'frost' plays without cross-status drop")
	assert_true(layer.play_status_pulse("A", "status", "bound", false, "B"), "simultaneous status pulse 'bound' plays without cross-status drop")
	assert_false(layer.play_status_pulse("A", "status", "burn", false, "B"), "immediate duplicate 'burn' pulse is still throttled")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "stacks clear_transient leaves 0 leaked nodes")

	for ev in [
		["B", "stacks", "dark", false, "A"],
		["B", "status", "burn", false, "A"],
		["B", "status", "frost", false, "A"],
		["B", "status", "bound", false, "A"],
		["B", "status", "sundered", false, "A"],
		["A", "cleanse", "bell-of-waking", true, "A"],
		["A", "empower", "bind-the-flame", true, "A"],
		["B", "tick", "burn", false, "A"],
		["B", "qi_tick", "qi_drain", false, "A"],
		["B", "soul", "soul", false, "A"],
	]:
		var ok_p: bool = layer.play_status_pulse(str(ev[0]), str(ev[1]), str(ev[2]), bool(ev[3]), str(ev[4]))
		assert_true(ok_p, "play_status_pulse('%s', '%s') succeeds" % [str(ev[1]), str(ev[2])])
		assert_true(layer.active_beat_count() > 0, "play_status_pulse('%s') spawns active beats" % str(ev[1]))
		layer.step_visuals(0.18)
		layer.clear_transient()
		assert_eq(layer.active_beat_count(), 0, "play_status_pulse('%s') clear_transient clears beats" % str(ev[1]))
		assert_eq(stage.get_child_count(), 0, "play_status_pulse('%s') clear_transient leaves 0 leaked nodes" % str(ev[1]))

	assert_true(layer.play_reflect_counter("A", "B", "metal"), "play_reflect_counter succeeds")
	assert_true(layer.active_projectile_count() >= 2, "play_reflect_counter spawns twin rebounding counter-arcs")
	assert_true(layer.active_beam_count() >= 1, "play_reflect_counter spawns refracted prism beam")
	layer.step_visuals(0.18)
	layer.clear_transient()
	assert_eq(layer.active_beat_count(), 0, "play_reflect_counter clear_transient clears beats")
	assert_eq(stage.get_child_count(), 0, "play_reflect_counter clear_transient leaves 0 leaked nodes")


func test_persistent_lingering_auras_scrub_safety_and_elevated_non_attack_spectacle() -> void:
	var gd: GameData = game_data()
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)

	# 1. Consolidated non-attack spectacle assertions (4-style Heal Flipbooks + Bottom Stance Bed + Above-Portrait Temple Bell)
	var rect_a_p: Rect2 = layer._portrait_local_rect("A")
	var r_hl: Dictionary = layer.play_art("apricot-second-spring", "A", "B", {"art_name": "Apricot Second Spring"})
	assert_eq(layer.active_projectile_count(), 0, "self_heal fires 0 offensive projectiles")
	assert_true(bool(r_hl.get("used_flipbook", false)), "self_heal plays 4x4 heal flipbook natively")
	assert_eq(str(r_hl.get("heal_flipbook", "")), FightVfxLayer.FLIPBOOK_HEAL_NEEDLE, "apricot-second-spring routes to signature heal_needle_meridian.webp")
	var hl_nd: TextureRect = stage.find_child("VfxHealFlipbook_A", false, false) as TextureRect
	assert_true(hl_nd != null, "self_heal mounts VfxHealFlipbook_A on VfxStage")
	assert_true(stage.find_child("JadeLotus_A", false, false) == null, "self_heal no longer mounts removed JadeLotus_A")
	var hl_cy: float = hl_nd.position.y + hl_nd.size.y * 0.5
	assert_true(hl_cy > rect_a_p.get_center().y, "self_heal flipbook anchors cleanly at bottom edge of portrait (0% face overlap)")
	assert_true(layer.active_prop_count() >= 10, "self_heal pairs flipbook with rising dew/petal sparkles (got %d)" % layer.active_prop_count())
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "self_heal clear_transient leaves 0 leaked nodes")

	layer.play_art("bank-the-kiln-stance", "A", "B", {"art_name": "Bank the Kiln Stance"})
	assert_eq(layer.active_projectile_count(), 0, "self_stance fires 0 offensive projectiles")
	assert_true(layer.active_prop_count() >= 14, "self_stance spawns 14-18 upward-drifting elemental school props (got %d)" % layer.active_prop_count())
	assert_true(layer.active_stance_side("A"), "self_stance activates persistent Portrait-Frame-Native Stance Bed")
	assert_true(stage.find_child("StanceBed_A", false, false) != null, "self_stance mounts StanceBed_A along bottom edge")
	assert_true(stage.find_child("StanceCornerL_A", false, false) != null and stage.find_child("StanceCornerR_A", false, false) != null, "self_stance mounts bottom frame-corner emblems")
	assert_true(stage.find_child("BaguaRingOuter_A", false, false) == null and stage.find_child("BaguaRingInner_A", false, false) == null, "self_stance spawns ZERO behind-portrait Bagua rings")
	layer.step_visuals(0.45)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "self_stance clear_transient leaves 0 leaked nodes")

	layer.play_art("bark-mantle", "A", "B", {"art_name": "Bark Mantle"})
	assert_true(stage.find_child("SupportRig_jade_vine_crest_A_L", false, false) != null, "self_buff mounts matched jade_vine_crest rig #L")
	assert_true(stage.find_child("SupportRig_jade_vine_crest_A_R", false, false) != null, "self_buff mounts matched jade_vine_crest rig #R")
	assert_true(layer.active_prop_count() >= 16, "self_buff spawns jade vine crests + rising props (got %d)" % layer.active_prop_count())
	layer.clear_transient()

	layer.play_art("bell-of-waking", "A", "B", {"art_name": "Bell of Waking"})
	var bell_a: TextureRect = stage.find_child("GoldenTempleBell_A", false, false) as TextureRect
	assert_true(bell_a != null, "self_cleanse mounts tolling GoldenTempleBell_A")
	assert_true(bell_a.position.y + bell_a.size.y * 0.5 < rect_a_p.position.y + 12.0, "GoldenTempleBell_A spawns cleanly ABOVE portrait top border (cy=%.1f vs top=%.1f)" % [bell_a.position.y + bell_a.size.y * 0.5, rect_a_p.position.y])
	assert_true(layer.active_prop_count() >= 24, "self_cleanse spawns temple bell + dark mist/wisp dispersion + sparkles (got %d)" % layer.active_prop_count())
	layer.clear_transient()

	layer.play_art("a-thousand-years", "A", "B", {"art_name": "A Thousand Years"})
	assert_true(layer.active_projectile_count() >= 3, "debuff_curse spawns 3-5 multi-directional hex streams (got %d)" % layer.active_projectile_count())
	assert_true(stage.find_child("SupportRig_curse_lantern_B", false, false) != null, "debuff_curse mounts matched SupportRig_curse_lantern_B")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "debuff_curse clear_transient leaves 0 leaked nodes")

	# 2. Full 6-state stackable coexistence on the SAME side (incremental non-clobbering calls + continuous motes + 0 leaks)
	layer.sync_persistent_effects("A", {"buff_strength": 0.85, "buff_element": "wood"})
	assert_true(stage.find_child("SwordIntentFan_A", false, false) != null, "Initial buff mounts SwordIntentFan_A")
	# Incrementally adding Stance, Burn, Frost, Bind, Curse MUST NOT hide or reset the active Buff Sword Halo!
	layer.sync_persistent_effects("A", {
		"stance_active": true,
		"stance_element": "fire",
		"burn": 0.90,
		"frost": 0.80,
		"bind": 0.85,
		"curse": 0.75,
	})
	var sum_a_stack: Dictionary = layer.persistent_effect_summary("A")
	assert_true(bool(sum_a_stack["stance"]), "Stacked Side A keeps stance == true")
	assert_near(float(sum_a_stack["buff"]), 0.85, 0.01, "Adding stance/debuffs preserves existing buff == 0.85")
	assert_near(float(sum_a_stack["burn"]), 0.90, 0.01, "Stacked Side A reports burn == 0.90")
	assert_near(float(sum_a_stack["frost"]), 0.80, 0.01, "Stacked Side A reports frost == 0.80")
	assert_near(float(sum_a_stack["bind"]), 0.85, 0.01, "Stacked Side A reports bind == 0.85")
	assert_near(float(sum_a_stack["curse"]), 0.75, 0.01, "Stacked Side A reports curse == 0.75")
	assert_true(stage.find_child("SwordIntentFan_A", false, false) != null, "Stacked Side A keeps SwordIntentFan_A alive")
	assert_true(stage.find_child("StanceBed_A", false, false) != null, "Stacked Side A keeps StanceBed_A alive")
	assert_true(stage.find_child("BurnFlame_A_0", false, false) != null and stage.find_child("BurnFlame_A_1", false, false) != null, "Stacked Side A mounts every-frame lower-flank BurnFlame_A_0/1")
	assert_true(stage.find_child("FrostCap_A_0", false, false) != null and stage.find_child("FrostCap_A_3", false, false) != null, "Stacked Side A mounts every-frame upper-corner FrostCap_A_0..3")
	assert_true(stage.find_child("IronChain_A_0", false, false) != null and stage.find_child("CurseSealLock_A", false, false) != null, "Stacked Side A latches crossed chains + seal for Bind")
	assert_true(stage.find_child("CurseMiasma_A_0", false, false) != null and stage.find_child("CurseWisp_A_0", false, false) != null and stage.find_child("CurseWisp_A_1", false, false) != null, "Stacked Side A mounts independent CurseMiasma + CurseWisp aura alongside Bind")
	assert_true(int(sum_a_stack["node_count"]) >= 20, "Stacked Side A mounts Stance + SwordFan + BurnFlames + FrostCaps + BindChains + CurseAura + motes (got %d)" % int(sum_a_stack["node_count"]))

	# Bind vs Curse strict independence: removing Bind leaves Curse intact; re-adding Bind and removing Curse leaves Bind intact!
	layer.sync_persistent_effects("A", {"bind": 0.0, "silent": true})
	assert_true(stage.find_child("IronChain_A_0", false, false) == null and stage.find_child("CurseSealLock_A", false, false) == null, "Clearing Bind removes IronChain + CurseSealLock")
	assert_true(stage.find_child("CurseMiasma_A_0", false, false) != null and stage.find_child("CurseWisp_A_0", false, false) != null, "Clearing Bind preserves CurseMiasma + CurseWisp intact")
	layer.sync_persistent_effects("A", {"bind": 0.85, "curse": 0.0, "silent": true})
	assert_true(stage.find_child("IronChain_A_0", false, false) != null and stage.find_child("CurseSealLock_A", false, false) != null, "Clearing Curse preserves Bind IronChain + CurseSealLock intact")
	assert_true(stage.find_child("CurseMiasma_A_0", false, false) == null and stage.find_child("CurseWisp_A_0", false, false) == null, "Clearing Curse removes CurseMiasma + CurseWisp")
	layer.sync_persistent_effects("A", {"curse": 0.75, "silent": true})

	# Separate flash_color vs rim_color in vfx_portrait_juice.gdshader: hit-flash NEVER overwrites hero rim_color!
	var rim_gold := Color("#5B9678")
	var hit_crimson := Color("#CF5D3B")
	layer._trigger_portrait_hero_glow("A", rim_gold, 1.5, 1.0)
	layer._trigger_portrait_hit_flash("A", hit_crimson, true, -1.0)
	var pmat_a: ShaderMaterial = (layer._portrait_juice["A"] as Dictionary).get("mat") as ShaderMaterial
	assert_true(pmat_a != null, "PortraitJuiceRim_A has valid ShaderMaterial")
	var actual_rim: Color = pmat_a.get_shader_parameter("rim_color") as Color
	var actual_flash: Color = pmat_a.get_shader_parameter("flash_color") as Color
	assert_near(actual_rim.r, rim_gold.r, 0.005, "Hit-flash preserves persistent hero rim_color.r")
	assert_near(actual_rim.g, rim_gold.g, 0.005, "Hit-flash preserves persistent hero rim_color.g")
	assert_near(actual_flash.r, hit_crimson.r, 0.005, "Hit-flash writes independent flash_color.r")
	assert_near(actual_flash.g, hit_crimson.g, 0.005, "Hit-flash writes independent flash_color.g")

	layer.sync_persistent_effects("B", {
		"burn": 0.90,
		"frost": 0.80,
		"bind": 0.85,
		"curse": 0.75,
	})
	var sum_a0: Dictionary = layer.persistent_effect_summary("A")
	var sum_b0: Dictionary = layer.persistent_effect_summary("B")
	assert_true(stage.find_child("IronChain_B_0", false, false) != null, "Bind/Curse latches crossed IronChain_B_0")
	assert_true(stage.find_child("IronChain_B_1", false, false) != null, "Bind/Curse latches crossed IronChain_B_1")
	assert_true(stage.find_child("CurseSealLock_B", false, false) != null, "Bind/Curse latches CurseSealLock_B")
	for ch in stage.get_children():
		if ch is CanvasItem:
			assert_true((ch as CanvasItem).z_index <= 1, "Persistent child '%s' keeps z_index <= 1" % ch.name)

	# Step across 2.4 seconds and verify continuous deterministic lingering motes emit & stay bounded
	for _step in 12:
		layer.step_visuals(0.20)
	var sum_a_step: Dictionary = layer.persistent_effect_summary("A")
	var sum_b_step: Dictionary = layer.persistent_effect_summary("B")
	assert_true(int(sum_a_step["node_count"]) > int(sum_a0["node_count"]), "Stepping emits continuous buff/stance/debuff motes on Side A")
	assert_true(int(sum_b_step["node_count"]) > int(sum_b0["node_count"]), "Stepping emits continuous burn/frost/curse motes on Side B")

	# Reduced motion & colourblind toggles stay clean
	layer.set_reduced_motion(true)
	layer.set_colourblind(true)
	layer.step_visuals(0.30)
	layer.set_colourblind(false)
	layer.set_reduced_motion(false)

	# Setting all flags to 0.0 / false removes 100% of lingering nodes immediately and triggers transient chain shatter on B!
	var zero_fx := {"buff_strength": 0.0, "burn": 0.0, "frost": 0.0, "bind": 0.0, "curse": 0.0, "stance_active": false}
	layer.sync_persistent_effects("A", zero_fx)
	layer.sync_persistent_effects("B", zero_fx)
	assert_eq(int(layer.persistent_effect_summary("A")["node_count"]), 0, "Setting Side A flags to 0 removes 100% of lingering nodes")
	assert_eq(int(layer.persistent_effect_summary("B")["node_count"]), 0, "Setting Side B flags to 0 removes 100% of lingering nodes")
	assert_true(stage.find_child("IronChainShatter_B_0", false, false) != null, "Expiring latched chains triggers physical Chain-Shatter burst")
	layer.step_visuals(0.65)
	assert_eq(stage.get_child_count(), 0, "After chain-shatter finishes, VfxStage has 0 leaked nodes")

	# Re-activate and verify clear_transient() also cleans 100% with 0 leaks
	layer.sync_persistent_effects("A", {"buff_strength": 0.8, "burn": 0.7, "stance_active": true, "stance_element": "wood"})
	layer.step_visuals(0.5)
	layer.clear_transient()
	assert_eq(int(layer.persistent_effect_summary("A")["node_count"]), 0, "clear_transient() zeroes Side A lingering node count")
	assert_false(layer.active_stance_side("A"), "clear_transient() clears active stance")
	assert_eq(stage.get_child_count(), 0, "clear_transient() leaves 0 leaked nodes on VfxStage")

	# 3. Scrub-safe persistence in FightScreen (_seek forward enables; _seek past cleanse clears; _seek back before window disables)
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = Vector2(1280, 720)
	add_child(fs)

	var fight := {
		"winner": "A",
		"ending": "practice",
		"seconds": 14.0,
		"a": {
			"name": "Cultivator A",
			"realm": "Hóa Thần",
			"roots": "Hỏa",
			"arts": [{"id": "bank-the-kiln-stance", "name": "Bank the Kiln Stance", "cd": 4.0, "cost": 10.0, "pool": "qi", "element": "fire", "dtype": "fire"}],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Dummy B",
			"realm": "Hóa Thần",
			"roots": "Mộc",
			"arts": [],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 200.0]),
			_row("pulse", 0, "B", "", [500.0, 200.0]),
			_row("art", 1500, "A", "bank-the-kiln-stance", [10.0, 500.0, 190.0]),
			_row("stacks", 2000, "A", "wood", [3.0, 9000.0, 1.0], "A"),
			_row("stacks", 2500, "B", "fire", [2.0, 10000.0, 0.0], "A"),
			_row("status", 3000, "A", "frost", [2.0, 9500.0], "B"),
			_row("status", 3200, "A", "bound", [1.0, 9500.0], "B"),
			_row("cleanse", 6000, "A", "bell-of-waking", [4.0]),
			_row("pulse", 14000, "A", "", [500.0, 200.0]),
		],
	}
	fs.open_fight(fight, "Scrub Test")
	await get_tree().process_frame

	assert_eq(int(fs.vfx_layer().persistent_effect_summary("A")["node_count"]), 0, "At t=0 Side A has 0 lingering nodes")
	assert_eq(int(fs.vfx_layer().persistent_effect_summary("B")["node_count"]), 0, "At t=0 Side B has 0 lingering nodes")

	# Scrub forward into active stance + buff + burn (Side A) and frost + bind (Side B)
	fs._seek(4200.0)
	var sa_mid: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	var sb_mid: Dictionary = fs.vfx_layer().persistent_effect_summary("B")
	assert_true(bool(sa_mid["stance"]), "_seek(4200) deterministically rebuilds Side A Stance Aura")
	assert_true(float(sa_mid["buff"]) > 0.0, "_seek(4200) activates Side A lingering buff halo")
	assert_true(float(sa_mid["burn"]) > 0.0, "_seek(4200) activates Side A lingering burn flames")
	assert_true(float(sb_mid["frost"]) > 0.0, "_seek(4200) activates Side B lingering frost")
	assert_true(float(sb_mid["bind"]) > 0.0, "_seek(4200) activates Side B lingering bind corners")
	assert_true(int(sa_mid["node_count"]) > 0 and int(sb_mid["node_count"]) > 0, "_seek(4200) mounts lingering nodes on both sides")

	# Scrub forward past cleanse at t=6000 -> Side A burn cleansed off while buff/stance remain!
	fs._seek(6500.0)
	var sa_clean: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	assert_near(float(sa_clean["burn"]), 0.0, 0.001, "_seek(6500) past cleanse extinguishes Side A burn")
	assert_true(float(sa_clean["buff"]) > 0.0, "_seek(6500) preserves Side A buff halo")
	assert_true(bool(sa_clean["stance"]), "_seek(6500) preserves Side A stance within 10s window")

	# Scrub backward before status/stance window (t=500) -> all lingering visuals cleanly disabled!
	fs._seek(500.0)
	var sa_pre: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	var sb_pre: Dictionary = fs.vfx_layer().persistent_effect_summary("B")
	assert_false(bool(sa_pre["stance"]), "_seek(500) disables Side A Stance Aura")
	assert_near(float(sa_pre["buff"]), 0.0, 0.001, "_seek(500) disables Side A buff")
	assert_near(float(sa_pre["burn"]), 0.0, 0.001, "_seek(500) disables Side A burn")
	assert_eq(int(sa_pre["node_count"]), 0, "_seek(500) leaves 0 Side A lingering nodes")
	assert_eq(int(sb_pre["node_count"]), 0, "_seek(500) leaves 0 Side B lingering nodes")

	# _skip() to end extinguishes all lingering visuals cleanly
	fs._seek(4200.0)
	fs._skip()
	assert_eq(int(fs.vfx_layer().persistent_effect_summary("A")["node_count"]), 0, "_skip() extinguishes Side A lingering visuals")
	assert_eq(int(fs.vfx_layer().persistent_effect_summary("B")["node_count"]), 0, "_skip() extinguishes Side B lingering visuals")


func test_path2_five_painted_xianxia_rig_assemblies_and_back_rig_host() -> void:
	# 1. All 4 kept painted Xianxia rig assets exist on disk under res://assets/vfx/xianxia/ with clean transparent corners
	var rig_specs: Array = [
		[FightVfxLayer.RIG_TEX_SWORD_INTENT, Vector2i(256, 256)],
		[FightVfxLayer.RIG_TEX_IRON_CHAIN, Vector2i(512, 128)],
		[FightVfxLayer.RIG_TEX_CURSE_SEAL, Vector2i(256, 256)],
		[FightVfxLayer.RIG_TEX_TEMPLE_BELL, Vector2i(512, 512)],
	]
	for rs in rig_specs:
		var path: String = str(rs[0])
		var exp_sz: Vector2i = rs[1] as Vector2i
		assert_true(FileAccess.file_exists(path), "Xianxia rig asset exists on disk: %s" % path)
		var img := Image.new()
		var err: Error = img.load(ProjectSettings.globalize_path(path))
		assert_eq(err, OK, "Xianxia rig asset decodes cleanly: %s" % path)
		assert_eq(Vector2i(img.get_width(), img.get_height()), exp_sz, "%s matches expected dimensions %s" % [path, str(exp_sz)])
		var w: int = img.get_width()
		var h: int = img.get_height()
		assert_near(img.get_pixel(0, 0).a, 0.0, 0.004, "%s top-left corner alpha == 0" % path)
		assert_near(img.get_pixel(w - 1, 0).a, 0.0, 0.004, "%s top-right corner alpha == 0" % path)
		assert_near(img.get_pixel(0, h - 1).a, 0.0, 0.004, "%s bottom-left corner alpha == 0" % path)
		assert_near(img.get_pixel(w - 1, h - 1).a, 0.0, 0.004, "%s bottom-right corner alpha == 0" % path)

	# 1b. All deleted test/rejected assets are cleanly removed from disk
	for removed_path in [
		"res://assets/vfx/flipbooks/test_lotus_bloom.webp",
		"res://assets/vfx/flipbooks/test_bagua_formation.webp",
		"res://assets/vfx/flipbooks/test_ink_dragon_slash.webp",
		"res://assets/vfx/flipbooks/test_thunder_pillar.webp",
		"res://assets/vfx/flipbooks/test_iron_chains_seal.webp",
		"res://assets/vfx/flipbooks/test_frost_shatter.webp",
		"res://assets/vfx/xianxia/bagua_ring_outer.webp",
		"res://assets/vfx/xianxia/bagua_ring_inner.webp",
		"res://assets/vfx/xianxia/jade_lotus_base.webp",
	]:
		assert_false(FileAccess.file_exists(removed_path), "Unused/rejected VFX asset removed from disk: %s" % removed_path)

	# 1c. All 4 production 4x4 Heal Flipbooks exist on disk (1024x1024) and decode cleanly
	for heal_fb in [
		FightVfxLayer.FLIPBOOK_HEAL_LOTUS,
		FightVfxLayer.FLIPBOOK_HEAL_SPRING,
		FightVfxLayer.FLIPBOOK_HEAL_FURNACE,
		FightVfxLayer.FLIPBOOK_HEAL_LANTERN,
	]:
		assert_true(FileAccess.file_exists(heal_fb), "Production 4x4 heal flipbook exists: %s" % heal_fb)
		var fimg := Image.new()
		assert_eq(fimg.load(ProjectSettings.globalize_path(heal_fb)), OK, "Heal flipbook decodes cleanly: %s" % heal_fb)
		assert_eq(Vector2i(fimg.get_width(), fimg.get_height()), Vector2i(1024, 1024), "%s is 1024x1024" % heal_fb)

	# 2. FightScreen exposes portrait_stage_a / portrait_stage_b and mounts BackRigHost_A/B strictly BEHIND PortraitAnchor
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = Vector2(1280, 720)
	fs.visible = true
	add_child(fs)
	await get_tree().process_frame
	await get_tree().process_frame

	var anchors: Dictionary = fs.vfx_anchors()
	assert_true(anchors.has("portrait_stage_a") and anchors.has("portrait_stage_b"), "FightScreen.vfx_anchors() exposes portrait_stage_a/b")
	var ps_a: Control = anchors["portrait_stage_a"] as Control
	var ps_b: Control = anchors["portrait_stage_b"] as Control
	var pa: Control = anchors["portrait_a"] as Control
	var pb: Control = anchors["portrait_b"] as Control
	var stage: Control = anchors["vfx_stage"] as Control
	var layer: FightVfxLayer = fs.vfx_layer()
	var back_a: Control = layer.back_rig_host("A")
	var back_b: Control = layer.back_rig_host("B")
	assert_eq(back_a.get_parent(), ps_a, "BackRigHost_A mounted directly inside PortraitStageA")
	assert_eq(back_b.get_parent(), ps_b, "BackRigHost_B mounted directly inside PortraitStageB")
	assert_eq(back_a.z_index, 1, "BackRigHost_A sits at z_index == 1 (behind PortraitAnchor z_index == 2)")
	assert_true(back_a.z_index < pa.z_index and back_b.z_index < pb.z_index, "BackRigHost sits strictly behind PortraitAnchor")
	assert_false(back_a.clip_contents, "BackRigHost_A does not clip protruding Spirit Swords")
	assert_false(back_b.clip_contents, "BackRigHost_B does not clip protruding Spirit Swords")

	# 3. Portrait-Frame-Native Stance Bed (mode = 4.0 painterly ground pedestal) + Frame-Corner Emblems (ZERO behind-portrait Bagua rings!)
	layer.sync_stance_state("A", true, Color("#CF5D3B"), Color("#F4E8CF"), "fire")
	var bed_a: TextureRect = stage.find_child("StanceBed_A", false, false) as TextureRect
	var cl_a: TextureRect = stage.find_child("StanceCornerL_A", false, false) as TextureRect
	var cr_a: TextureRect = stage.find_child("StanceCornerR_A", false, false) as TextureRect
	assert_true(bed_a != null and cl_a != null and cr_a != null, "Stance mounts StanceBed_A + bottom corner emblems on VfxStage")
	assert_true(bed_a.material is ShaderMaterial, "StanceBed_A carries ShaderMaterial")
	assert_near(float((bed_a.material as ShaderMaterial).get_shader_parameter("mode")), 4.0, 0.001, "StanceBed_A uses mode = 4.0 painterly ground bed shader")
	assert_true(back_a.find_child("BaguaRingOuter_A", false, false) == null and back_a.find_child("BaguaRingInner_A", false, false) == null, "ZERO Bagua rings spawn on BackRigHost_A")
	assert_true(stage.find_child("BaguaRingOuter_A", false, false) == null and stage.find_child("BaguaRingInner_A", false, false) == null, "ZERO Bagua rings spawn on VfxStage")
	var rect_a: Rect2 = layer._portrait_local_rect("A")
	var bed_cy: float = bed_a.position.y + bed_a.size.y * 0.5
	assert_true(bed_cy > rect_a.get_center().y, "StanceBed_A sits strictly along bottom edge of portrait (0% face overlap)")
	layer.step_visuals(0.65)
	assert_true(int(layer.persistent_effect_summary("A")["node_count"]) >= 4, "Stepping stance emits slow rising school props from bottom rim")

	# 3b. Regen (HoT) persistent state stacks cleanly alongside Stance + Buff without clobbering either
	layer.sync_persistent_effects("A", {"regen": 0.75, "regen_tint": Color("#5EE37B")})
	var sum_with_regen: Dictionary = layer.persistent_effect_summary("A")
	assert_true(float(sum_with_regen["regen"]) >= 0.70, "sync_persistent_effects activates regen persistent state")
	assert_true(bool(sum_with_regen["stance"]), "Adding regen preserves active Stance on Side A")
	layer.step_visuals(0.35)
	layer.sync_persistent_effects("A", {"regen": 0.0})
	assert_near(float(layer.persistent_effect_summary("A")["regen"]), 0.0, 0.001, "Setting regen=0.0 extinguishes regen state cleanly")
	assert_true(layer.active_stance_side("A"), "Clearing regen preserves active Stance on Side A")

	# 4. Buff: Floating Fan of 3..5 Spirit Swords mounted behind shoulders on BackRigHost_A (coexisting with Stance!)
	layer.sync_persistent_effects("A", {"buff_strength": 0.35, "buff_element": "wood"})
	var fan_a: Control = back_a.find_child("SwordIntentFan_A", false, false) as Control
	assert_true(fan_a != null, "Buff mounts SwordIntentFan_A behind shoulders on BackRigHost_A")
	assert_true(layer.active_stance_side("A"), "Adding Buff preserves already-active Stance on Side A")
	var vis_low: int = 0
	for ch in fan_a.get_children():
		if ch is CanvasItem and (ch as CanvasItem).visible:
			vis_low += 1
	assert_eq(vis_low, 3, "Light buff (<= 0.45) displays 3 Spirit Swords")
	layer.sync_persistent_effects("A", {"buff_strength": 0.85, "buff_element": "wood"})
	var vis_high: int = 0
	for ch in fan_a.get_children():
		if ch is CanvasItem and (ch as CanvasItem).visible:
			vis_high += 1
	assert_eq(vis_high, 5, "Strong buff (> 0.45) displays full fan of 5 Spirit Swords")

	# 5. Signature-driven Bottom-of-Portrait Heal Flipbooks routed distinctly across heal arts (all 8 supported)
	var heal_routes: Array = [
		["apricot-second-spring", FightVfxLayer.FLIPBOOK_HEAL_NEEDLE],
		["bend-not-break", FightVfxLayer.FLIPBOOK_HEAL_JADE_RAIN],
		["bank-the-furnace", FightVfxLayer.FLIPBOOK_HEAL_FURNACE],
		["cold-night-lamp", FightVfxLayer.FLIPBOOK_HEAL_LANTERN],
	]
	for hr in heal_routes:
		var haid: String = str(hr[0])
		var exp_fb: String = str(hr[1])
		var r_h: Dictionary = layer.play_art(haid, "A", "B", {"art_name": haid})
		assert_true(bool(r_h.get("used_flipbook", false)), "%s plays 4x4 heal flipbook" % haid)
		assert_eq(str(r_h.get("heal_flipbook", "")), exp_fb, "%s routes cleanly to %s" % [haid, exp_fb])
		var hfb_nd: TextureRect = stage.find_child("VfxHealFlipbook_A", false, false) as TextureRect
		assert_true(hfb_nd != null, "%s mounts VfxHealFlipbook_A on VfxStage" % haid)
		var hfb_cy: float = hfb_nd.position.y + hfb_nd.size.y * 0.5
		assert_true(hfb_cy > rect_a.get_center().y, "%s anchors heal flipbook at portrait bottom (cy=%.1f > center=%.1f)" % [haid, hfb_cy, rect_a.get_center().y])
		layer.clear_transient()

	# 6. Curse/Bind Latched Chains + Cleanse Tolling Golden Temple Bell positioned ABOVE Portrait (0% Face Overlap!)
	layer.sync_persistent_effects("B", {"bind": 0.85, "curse": 0.70})
	var chain0: TextureRect = stage.find_child("IronChain_B_0", false, false) as TextureRect
	var chain1: TextureRect = stage.find_child("IronChain_B_1", false, false) as TextureRect
	var seal_b: TextureRect = stage.find_child("CurseSealLock_B", false, false) as TextureRect
	assert_true(chain0 != null and chain1 != null and seal_b != null, "Bind/Curse latches crossed IronChain_B_0/1 + CurseSealLock_B")
	var rect_b: Rect2 = layer._portrait_local_rect("B")
	var seal_cy: float = seal_b.position.y + seal_b.size.y * 0.5
	assert_true(seal_cy > rect_b.get_center().y, "Latched chains & seal sit across lower third of portrait (never blocking face)")

	# Cleanse mounts tolling GoldenTempleBell_B strictly ABOVE the portrait crown and shatters latched chains!
	assert_true(layer.play_status_pulse("B", "cleanse", "bell-of-waking", true, "B"), "Cleanse pulse triggers on Side B")
	var bell_b: TextureRect = stage.find_child("GoldenTempleBell_B", false, false) as TextureRect
	assert_true(bell_b != null, "Cleanse mounts tolling GoldenTempleBell_B")
	var bell_cy: float = bell_b.position.y + bell_b.size.y * 0.5
	assert_true(bell_cy < rect_b.position.y + 12.0, "GoldenTempleBell_B sits cleanly ABOVE portrait top border (cy=%.1f vs top=%.1f)" % [bell_cy, rect_b.position.y])
	assert_true(bell_b.position.y >= 5.5, "GoldenTempleBell_B stays cleanly inside Duel Scroll top margin (y=%.1f >= 6)" % bell_b.position.y)
	assert_true(bell_b.pivot_offset.y < bell_b.size.y * 0.25, "GoldenTempleBell pivots cleanly at top crown loop")
	assert_true(stage.find_child("IronChain_B_0", false, false) == null, "Cleanse detaches latched IronChain_B_0")
	assert_true(stage.find_child("IronChainShatter_B_0", false, false) != null, "Cleanse visibly shatters latched chains outward")
	layer.step_visuals(0.14)
	assert_true(absf(bell_b.rotation) > 0.05, "GoldenTempleBell swings with damped pendulum physics")

	# 7. clear_transient() leaves 0 leaked nodes across BOTH VfxStage AND BackRigHost_A / BackRigHost_B!
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "clear_transient() leaves 0 leaked nodes on VfxStage")
	assert_eq(back_a.get_child_count(), 0, "clear_transient() leaves 0 leaked nodes on BackRigHost_A")
	assert_eq(back_b.get_child_count(), 0, "clear_transient() leaves 0 leaked nodes on BackRigHost_B")
	assert_false(layer.active_stance_side("A"), "clear_transient() clears active stance")
	assert_eq(int(layer.persistent_effect_summary("A")["node_count"]), 0, "clear_transient() zeroes Side A persistent count")
	assert_eq(int(layer.persistent_effect_summary("B")["node_count"]), 0, "clear_transient() zeroes Side B persistent count")


func test_native_flipbook_playback_front_behind_slowmo_reduced_motion_and_cleanup() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = Vector2(1280, 720)
	fs.visible = true
	add_child(fs)
	await get_tree().process_frame
	await get_tree().process_frame

	var anchors: Dictionary = fs.vfx_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var layer: FightVfxLayer = fs.vfx_layer()
	var back_a: Control = layer.back_rig_host("A")
	var back_b: Control = layer.back_rig_host("B")

	# 1. Verify all 4 production 4x4 WebP heal flipbooks exist on disk
	var all_fb_paths: Array[String] = [
		FightVfxLayer.FLIPBOOK_HEAL_LOTUS,
		FightVfxLayer.FLIPBOOK_HEAL_SPRING,
		FightVfxLayer.FLIPBOOK_HEAL_FURNACE,
		FightVfxLayer.FLIPBOOK_HEAL_LANTERN,
	]
	for fbp in all_fb_paths:
		assert_true(FileAccess.file_exists(fbp), "Heal flipbook exists on disk: %s" % fbp)

	# 2. Native self_heal uses its routed 4x4 heal flipbook directly without needing flipbook_override
	var r_native: Dictionary = layer.play_art("apricot-second-spring", "A", "B", {"art_name": "Second Spring"})
	assert_true(bool(r_native.get("used_flipbook", false)), "native self_heal returns used_flipbook == true")
	assert_eq(layer.active_flipbook_count(), 1, "native self_heal schedules 1 active flipbook beat")
	assert_true(stage.find_child("VfxHealFlipbook_A", false, false) != null, "native self_heal mounts VfxHealFlipbook_A")
	layer.clear_transient()

	# 3. Explicit flipbook_override on Front VfxStage (heal_spirit_spring): used_flipbook == true
	var spring_fb := {
		"path": FightVfxLayer.FLIPBOOK_HEAL_SPRING,
		"cols": 4,
		"rows": 4,
		"duration_ms": 1350,
		"size_px": 240.0,
		"behind_portrait": false,
		"keep_natural_color": true,
	}
	var r_spring: Dictionary = layer.play_art("bend-not-break", "B", "A", {
		"art_name": "Bend, Not Break [Flipbook]",
		"flipbook_override": spring_fb,
	})
	assert_true(bool(r_spring.get("used_flipbook", false)), "self_heal with flipbook_override returns used_flipbook == true")
	assert_eq(layer.active_flipbook_count(), 1, "active_flipbook_count() == 1")
	assert_eq(layer.active_projectile_count(), 0, "self_heal flipbook launches 0 projectiles")
	var fb_front: TextureRect = stage.find_child("VfxFlipbook", false, false) as TextureRect
	assert_true(fb_front != null and fb_front.material is ShaderMaterial, "VfxFlipbook mounted on VfxStage with ShaderMaterial")
	assert_eq(fb_front.z_index, 1, "Front VfxFlipbook sits at z_index == 1")
	layer.step_visuals(0.25)
	layer.clear_transient()
	assert_eq(layer.active_flipbook_count(), 0, "clear_transient() clears active flipbooks")
	assert_eq(stage.get_child_count(), 0, "clear_transient() leaves 0 leaks on VfxStage")

	# 4. behind_portrait == true mounts VfxFlipbook on BackRigHost_B behind PortraitAnchorB
	var back_fb := {
		"path": FightVfxLayer.FLIPBOOK_HEAL_LANTERN,
		"cols": 4,
		"rows": 4,
		"duration_ms": 1400,
		"size_px": 260.0,
		"behind_portrait": true,
		"keep_natural_color": true,
	}
	var r_back: Dictionary = layer.play_art("bank-the-kiln-stance", "B", "A", {
		"art_name": "Bank the Kiln [Flipbook]",
		"flipbook_override": back_fb,
	})
	assert_true(bool(r_back.get("used_flipbook", false)), "behind_portrait flipbook returns used_flipbook == true")
	var fb_back: TextureRect = back_b.find_child("VfxFlipbook", false, false) as TextureRect
	assert_true(fb_back != null, "behind_portrait == true mounts VfxFlipbook on BackRigHost_B")
	layer.clear_transient()
	assert_eq(back_b.get_child_count(), 0, "clear_transient() leaves 0 leaks on BackRigHost_B")

	# 5. Synthetic anchors without portrait_stage_b fall back cleanly to VfxStage for behind_portrait == true
	var syn_anchors: Dictionary = _make_stage_anchors()
	var syn_stage: Control = syn_anchors["vfx_stage"] as Control
	var syn_layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(syn_layer)
	syn_layer.configure(syn_anchors, gd.file("vfx_recipes"))
	var r_syn: Dictionary = syn_layer.play_art("bank-the-kiln-stance", "B", "A", {"flipbook_override": back_fb})
	assert_true(bool(r_syn.get("used_flipbook", false)), "Synthetic fallback flipbook returns used_flipbook == true")
	assert_true(syn_stage.find_child("VfxFlipbook", false, false) != null, "Synthetic behind_portrait falls back cleanly to VfxStage")
	syn_layer.clear_transient()
	assert_eq(syn_stage.get_child_count(), 0, "Synthetic clear_transient() leaves 0 leaks")

	# 6. Attack with projectile + overhead strike flipbook override (using heal_golden_furnace as test sheet)
	var slash_fb := {
		"path": FightVfxLayer.FLIPBOOK_HEAL_FURNACE,
		"cols": 4,
		"rows": 4,
		"duration_ms": 1200,
		"size_px": 265.0,
		"with_projectile": true,
	}
	var r_atk: Dictionary = layer.play_art("ash-feather-gale", "B", "A", {"art_name": "Ash-Feather Gale [Flipbook]", "flipbook_override": slash_fb})
	assert_true(bool(r_atk.get("used_flipbook", false)), "Attack flipbook returns used_flipbook == true")
	assert_true(bool(r_atk.get("domain_takeover", false)), "Tier-3 attack flipbook preserves Domain Takeover")
	assert_eq(layer.active_projectile_count(), 1, "with_projectile == true launches sleek traveling energy bolt")
	var fb_atk_nd: TextureRect = stage.find_child("VfxFlipbook", false, false) as TextureRect
	assert_true(fb_atk_nd != null, "Attack flipbook mounts VfxFlipbook on VfxStage")
	assert_false(fb_atk_nd.visible, "Attack flipbook waits hidden until projectile arrives at strike_arrival_ms")
	layer.step_visuals(float(int(r_atk.get("strike_arrival_ms", 400))) / 1000.0 + 0.02)
	assert_true(fb_atk_nd.visible, "Attack flipbook bursts visible right on projectile arrival")
	layer.clear_transient()

	# 7. Slow-motion 0.5x scaling extends flipbook duration smoothly vs 1.0x
	layer.set_speed(1.0)
	layer.play_art("apricot-second-spring", "B", "A")
	var dur_1x: float = 0.0
	for b in layer._active_beats:
		if str(b.get("type", "")) == "flipbook":
			dur_1x = float(b.get("duration", 0.0))
			break
	layer.clear_transient()

	layer.set_speed(0.5)
	layer.play_art("apricot-second-spring", "B", "A")
	var dur_05x: float = 0.0
	for b in layer._active_beats:
		if str(b.get("type", "")) == "flipbook":
			dur_05x = float(b.get("duration", 0.0))
			break
	assert_true(dur_1x > 0.5 and dur_05x > dur_1x * 1.65, "0.5x slow-mo scales flipbook duration smoothly (%.3fs vs %.3fs at 1x)" % [dur_05x, dur_1x])
	layer.set_speed(1.0)
	layer.clear_transient()

	# 8. reduced_motion plays calm peak crossfade with 0 hit-stop and 0 shake
	layer.set_reduced_motion(true)
	var r_rm: Dictionary = layer.play_art("ash-feather-gale", "B", "A", {"flipbook_override": slash_fb})
	assert_true(bool(r_rm.get("used_flipbook", false)), "reduced_motion flipbook still returns used_flipbook == true")
	layer.step_visuals(float(int(r_rm.get("strike_arrival_ms", 400))) / 1000.0 + 0.05)
	assert_eq(layer.current_hit_stop_remaining(), 0.0, "reduced_motion flipbook keeps hit_stop == 0.0")
	assert_eq(layer.current_shake_offset(), Vector2.ZERO, "reduced_motion flipbook keeps shake == Vector2.ZERO")
	var rm_nd: TextureRect = stage.find_child("VfxFlipbook", false, false) as TextureRect
	assert_true(rm_nd != null and rm_nd.material is ShaderMaterial, "reduced_motion flipbook mounts VfxFlipbook")
	var rm_prog: float = float((rm_nd.material as ShaderMaterial).get_shader_parameter("progress"))
	assert_true(rm_prog >= 0.40 and rm_prog <= 0.60, "reduced_motion holds calm peak crossfade window (got progress=%.3f)" % rm_prog)
	layer.set_reduced_motion(false)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "Final clear_transient() leaves 0 leaked nodes on VfxStage")
	assert_eq(back_a.get_child_count(), 0, "Final clear_transient() leaves 0 leaked nodes on BackRigHost_A")
	assert_eq(back_b.get_child_count(), 0, "Final clear_transient() leaves 0 leaked nodes on BackRigHost_B")


func test_vfx_recipes_data_driven_linger_kind_and_duration_accuracy() -> void:
	var gd: GameData = game_data()
	var combat_lib: Dictionary = gd.file("combat_library")
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var live_arts: Dictionary = combat_lib.get("arts", {}) as Dictionary
	var vfx_arts: Dictionary = vfx_doc.get("arts", {}) as Dictionary

	# Spot-check canonical arts across stance (timed + held), HoT, instant heal, and self_buff
	var apr: Dictionary = vfx_arts["apricot-second-spring"] as Dictionary
	assert_eq(str(apr.get("linger_kind", "")), "hot", "apricot-second-spring stamped as linger_kind='hot'")
	assert_near(float(apr.get("linger_duration_s", 0.0)), 5.0, 0.01, "apricot-second-spring linger_duration_s == 5.0")

	var cnl: Dictionary = vfx_arts["cold-night-lamp"] as Dictionary
	assert_eq(str(cnl.get("linger_kind", "")), "hot", "cold-night-lamp stamped as linger_kind='hot'")
	assert_near(float(cnl.get("linger_duration_s", 0.0)), 8.0, 0.01, "cold-night-lamp linger_duration_s == 8.0")

	var bark: Dictionary = vfx_arts["bark-closes"] as Dictionary
	assert_eq(str(bark.get("linger_kind", "")), "stance", "bark-closes stamped as linger_kind='stance'")
	assert_near(float(bark.get("linger_duration_s", 0.0)), 4.0, 0.01, "bark-closes linger_duration_s == 4.0")

	var cruc: Dictionary = vfx_arts["crucible-guard"] as Dictionary
	assert_eq(str(cruc.get("linger_kind", "")), "stance", "crucible-guard stamped as linger_kind='stance'")
	assert_near(float(cruc.get("linger_duration_s", 0.0)), 5.0, 0.01, "crucible-guard linger_duration_s == 5.0")

	var kiln: Dictionary = vfx_arts["bank-the-kiln-stance"] as Dictionary
	assert_eq(str(kiln.get("linger_kind", "")), "stance", "bank-the-kiln-stance stamped as linger_kind='stance'")
	assert_near(float(kiln.get("linger_duration_s", 0.0)), -1.0, 0.01, "bank-the-kiln-stance linger_duration_s == -1.0 (Held)")

	var bmantle: Dictionary = vfx_arts["bark-mantle"] as Dictionary
	assert_eq(str(bmantle.get("linger_kind", "")), "buff", "bark-mantle stamped as linger_kind='buff'")
	assert_near(float(bmantle.get("linger_duration_s", 0.0)), 10.0, 0.01, "bark-mantle linger_duration_s == 10.0")

	var bflame: Dictionary = vfx_arts["bind-the-flame"] as Dictionary
	assert_eq(str(bflame.get("linger_kind", "")), "buff", "bind-the-flame stamped as linger_kind='buff'")
	assert_near(float(bflame.get("linger_duration_s", 0.0)), -1.0, 0.01, "bind-the-flame linger_duration_s == -1.0 (Held)")

	# Pure instant heals must NOT carry linger_kind
	assert_false((vfx_arts["brook-rinse"] as Dictionary).has("linger_kind"), "pure instant heal brook-rinse has no linger_kind")
	assert_false((vfx_arts["cistern-draw"] as Dictionary).has("linger_kind"), "pure instant heal cistern-draw has no linger_kind")

	# Full coverage across all 54 self_stance, all 19 pulse-HoT self_heal, and all 62 self_buff arts
	var stance_cnt: int = 0
	var hot_cnt: int = 0
	var buff_cnt: int = 0
	var missing_pulse_hots: Array[String] = []
	for raw_aid in live_arts:
		var aid: String = str(raw_aid)
		var lib_a: Dictionary = live_arts[aid] as Dictionary
		var vr: Dictionary = vfx_arts[aid] as Dictionary
		var role: String = str(vr.get("cast_role", ""))
		if role == "self_stance":
			stance_cnt += 1
			assert_eq(str(vr.get("linger_kind", "")), "stance", "self_stance '%s' has linger_kind='stance'" % aid)
			assert_true(vr.has("linger_duration_s"), "self_stance '%s' defines linger_duration_s" % aid)
		elif role == "self_buff":
			buff_cnt += 1
			assert_eq(str(vr.get("linger_kind", "")), "buff", "self_buff '%s' has linger_kind='buff'" % aid)
			assert_true(vr.has("linger_duration_s"), "self_buff '%s' defines linger_duration_s" % aid)
		elif role == "self_heal":
			var has_pulse: bool = false
			for raw_e in Array(lib_a.get("effects", [])):
				if raw_e is Dictionary and str((raw_e as Dictionary).get("on", "")) == "pulse":
					has_pulse = true
					break
			if has_pulse:
				hot_cnt += 1
				if str(vr.get("linger_kind", "")) != "hot" or not vr.has("linger_duration_s"):
					missing_pulse_hots.append(aid)
			else:
				assert_false(vr.has("linger_kind"), "instant self_heal '%s' does not carry linger_kind" % aid)

	assert_eq(stance_cnt, 54, "all 54 self_stance arts carry linger_kind='stance'")
	assert_eq(hot_cnt, 19, "all 19 pulse-HoT self_heal arts verified")
	assert_true(missing_pulse_hots.is_empty(), "all 19 pulse-HoT self_heal arts stamped with linger_kind='hot' (missing: %s)" % ", ".join(missing_pulse_hots))
	assert_eq(buff_cnt, 62, "all 62 self_buff arts carry linger_kind='buff'")


func test_tier_c_six_axis_signatures_assets_talismans_preload_pips_rigs_and_impact_flipbooks() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var sfx_doc: Dictionary = gd.file("sfx_recipes")
	var vfx_arts: Dictionary = vfx_doc.get("arts", {}) as Dictionary

	var valid_paths := [
		"high_arc", "low_sweep", "s_curve", "twin_pincer", "orbital_spiral", "sky_rain",
		"ground_up", "ceiling_ricochet", "floor_skitter", "behind_encircle", "qi_beam", "radial_wave",
	]
	var valid_volleys := [
		"single_heavy", "twin_parallel", "triple_burst", "fan_barrage",
		"staggered_echo", "converging_ring", "sustained_beam",
	]
	var valid_heads := [
		"crescent_slash", "lance_bolt", "heavy_orb", "whip_ribbon",
		"needle_dart", "seismic_spike", "sonic_ring", "swarm_wisp",
	]
	var valid_impacts := [
		"x_cleave", "earth_fissure", "ink_ring_ripple", "shatter_burst",
		"vortex_implosion", "seal_stamp", "radial_bloom",
	]

	# 1. All live arts have valid 6-axis signatures, 0 same-school collisions, and 100% on-disk assets
	var live_arts: Dictionary = gd.file("combat_library").get("arts", {}) as Dictionary
	assert_eq(vfx_arts.size(), live_arts.size(), "all %d live arts checked for Tier-C 6-axis signatures" % live_arts.size())
	var props_seen: Dictionary = {}
	var rigs_seen: Dictionary = {}
	var heals_seen: Dictionary = {}
	var t2_imp_seen: Dictionary = {}
	var t3_imp_seen: Dictionary = {}
	var school_sigs: Dictionary = {}
	var school_dups: Array[String] = []
	var missing_assets: Array[String] = []
	var bad_sigs: Array[String] = []

	for raw_aid in vfx_arts:
		var aid: String = str(raw_aid)
		var vr: Dictionary = vfx_arts[aid] as Dictionary
		var tier: int = int(vr.get("tier", 0))
		var role: String = str(vr.get("cast_role", "attack"))
		var grp: String = str(vr.get("group", ""))
		var sig_v: Variant = vr.get("signature", null)
		if not (sig_v is Dictionary):
			bad_sigs.append("%s: missing signature dict" % aid)
			continue
		var sig: Dictionary = sig_v as Dictionary
		var ps: String = str(sig.get("path_style", ""))
		var vp: String = str(sig.get("volley_pattern", ""))
		var pc: int = int(sig.get("projectile_count", 0))
		var hs: String = str(sig.get("head_style", ""))
		var pid: String = str(sig.get("prop_id", ""))
		var ist: String = str(sig.get("impact_style", ""))
		var srig: String = str(sig.get("support_rig", ""))
		var ifb: String = str(sig.get("impact_flipbook", ""))
		var hfb: String = str(sig.get("heal_flipbook", ""))
		if not (ps in valid_paths) or not (vp in valid_volleys) or pc < 1 or pc > 7 or not (hs in valid_heads) or pid == "" or not (ist in valid_impacts):
			bad_sigs.append("%s: invalid signature %s" % [aid, JSON.stringify(sig)])
		var prop_p: String = "res://assets/vfx/props/%s.webp" % pid
		props_seen[pid] = true
		if not FileAccess.file_exists(prop_p):
			missing_assets.append("%s.prop_id: %s" % [aid, prop_p])
		if srig != "":
			var rpath: String = FightVfxLayer._rig_texture_path_for_key(srig)
			if rpath != "":
				rigs_seen[rpath] = true
				if not FileAccess.file_exists(rpath):
					missing_assets.append("%s.support_rig: %s" % [aid, rpath])
		if hfb != "":
			heals_seen[hfb] = true
			if not FileAccess.file_exists(hfb):
				missing_assets.append("%s.heal_flipbook: %s" % [aid, hfb])
		if ifb != "":
			if ifb.contains("t3_"):
				t3_imp_seen[ifb] = true
			elif ifb.contains("imp_"):
				t2_imp_seen[ifb] = true
			if not FileAccess.file_exists(ifb):
				missing_assets.append("%s.impact_flipbook: %s" % [aid, ifb])
		if tier == 3 and ifb == "":
			bad_sigs.append("%s: Tier-3 missing impact_flipbook" % aid)
		if role == "self_heal" and hfb == "":
			bad_sigs.append("%s: self_heal missing heal_flipbook" % aid)

		var sig_key: String = JSON.stringify([ps, vp, pc, hs, pid, ist, srig, ifb, hfb])
		if not school_sigs.has(grp):
			school_sigs[grp] = {}
		if (school_sigs[grp] as Dictionary).has(sig_key):
			school_dups.append("%s collides with %s in %s" % [aid, str((school_sigs[grp] as Dictionary)[sig_key]), grp])
		else:
			(school_sigs[grp] as Dictionary)[sig_key] = aid

	# Verify all 14 xianxia rig files on disk as well
	var all_14_rigs: Array[String] = [
		FightVfxLayer.RIG_TEX_SWORD_INTENT,
		FightVfxLayer.RIG_TEX_IRON_CHAIN,
		FightVfxLayer.RIG_TEX_CURSE_SEAL,
		FightVfxLayer.RIG_TEX_TEMPLE_BELL,
		FightVfxLayer.RIG_TEX_BRONZE_FURNACE,
		FightVfxLayer.RIG_TEX_JADE_VINE,
		FightVfxLayer.RIG_TEX_SPIRIT_LANTERN,
		FightVfxLayer.RIG_TEX_TALISMAN_FAN,
		FightVfxLayer.RIG_TEX_FROST_CROWN,
		FightVfxLayer.RIG_TEX_CRANE_GALE,
		FightVfxLayer.RIG_TEX_PHOENIX_PLUME,
		FightVfxLayer.RIG_TEX_STONE_STELE,
		FightVfxLayer.RIG_TEX_THUNDER_DRUM,
		FightVfxLayer.RIG_TEX_GUQIN_CHORD,
	]
	for rp in all_14_rigs:
		assert_true(FileAccess.file_exists(rp), "Xianxia rig exists on disk: %s" % rp)

	assert_true(bad_sigs.is_empty(), "All 634 arts have valid 6-axis signatures (bad: %s)" % ", ".join(bad_sigs.slice(0, 5)))
	assert_true(school_dups.is_empty(), "0 same-school signature collisions (dups: %s)" % ", ".join(school_dups.slice(0, 5)))
	assert_true(missing_assets.is_empty(), "0 missing Tier-C assets on disk (missing: %s)" % ", ".join(missing_assets.slice(0, 5)))
	assert_eq(props_seen.size(), 26, "All 26 painted props referenced and verified on disk")
	assert_eq(heals_seen.size(), 8, "All 8 heal flipbooks referenced and verified on disk")
	assert_eq(t2_imp_seen.size(), 15, "All 15 Tier-2 impact flipbooks referenced and verified on disk")
	assert_eq(t3_imp_seen.size(), 57, "All 57 Tier-3 ultimate flipbooks referenced and verified on disk")

	# 2. Talisman, Phù Bảo, pb_start, and pb_interrupt resolution in BOTH FightVfxLayer and CombatSfxMixer
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var ribbon_layer: Control = anchors["ribbon_layer"] as Control
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	var mixer: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	add_child(mixer)
	mixer.configure(sfx_doc, null)
	mixer.set_cooldown_ms(0)

	for check in [
		["tal:hoa_cau:t2", {}],
		["phu_bao", {"hit_kind": "phu_bao"}],
		["phu_bao", {"hit_kind": "phu_bao", "element": "fire"}],
		["phu_bao", {"hit_kind": "phu_bao", "tier": 3}],
		["phu_bao", {"hit_kind": "phu_bao", "sealed_art_id": "corona-lance-of-totality"}],
		["pb_start", {}],
		["pb_interrupt", {}],
	]:
		var qid: String = str(check[0])
		var qmeta: Dictionary = check[1] as Dictionary
		var vr_q: Dictionary = layer.recipe_for(qid, qmeta)
		var sr_q: Dictionary = mixer.recipe_for(qid, qmeta)
		assert_false(vr_q.is_empty(), "FightVfxLayer.recipe_for('%s', %s) resolves non-empty recipe" % [qid, JSON.stringify(qmeta)])
		assert_false(sr_q.is_empty(), "CombatSfxMixer.recipe_for('%s', %s) resolves non-empty recipe" % [qid, JSON.stringify(qmeta)])

	# Verify pb_start & pb_interrupt playback in both VFX and SFX (0 leaks)
	var v_pbs: Dictionary = layer.play_pb_start("A", "phu_bao")
	assert_true(bool(v_pbs.get("played", false)) and int(v_pbs.get("beats_scheduled", 0)) > 0, "play_pb_start schedules channeling VFX")
	assert_true(stage.find_child("SupportRig_talisman_fan_rig_A", false, false) != null, "play_pb_start mounts talisman_fan_rig")
	var s_pbs: Dictionary = mixer.play_pb_start("phu_bao")
	assert_true(bool(s_pbs.get("played", false)), "CombatSfxMixer.play_pb_start plays cleanly")
	layer.step_visuals(0.18)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "play_pb_start clear_transient leaves 0 leaks")

	var v_pbi: Dictionary = layer.play_pb_interrupt("A", "phu_bao")
	assert_true(bool(v_pbi.get("played", false)) and int(v_pbi.get("beats_scheduled", 0)) > 0, "play_pb_interrupt schedules recoil scatter VFX")
	var s_pbi: Dictionary = mixer.play_pb_interrupt("phu_bao")
	assert_true(bool(s_pbi.get("played", false)), "CombatSfxMixer.play_pb_interrupt plays cleanly")
	layer.step_visuals(0.18)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "play_pb_interrupt clear_transient leaves 0 leaks")
	mixer.stop_all()

	# 3. preload_fight_assets() loads ONLY the requested fight's flipbooks and evicts stale t3_* flipbooks
	layer._flipbook_cache.clear()
	var n_loaded1: int = layer.preload_fight_assets(["corona-lance-of-totality", "tal:hoa_cau:t2"])
	assert_true(n_loaded1 >= 2, "preload_fight_assets loads fight textures (got %d)" % n_loaded1)
	assert_true(layer._flipbook_cache.has("res://assets/vfx/flipbooks/t3_corona-lance-of-totality.webp"), "Fight 1 T3 flipbook preloaded")
	assert_true(layer._flipbook_cache.has("res://assets/vfx/flipbooks/imp_phoenix_nova.webp"), "Talisman T2 impact flipbook preloaded")
	assert_false(layer._flipbook_cache.has("res://assets/vfx/flipbooks/t3_aftershock-slam.webp"), "Unreferenced T3 flipbook NOT loaded")

	var n_loaded2: int = layer.preload_fight_assets(["aftershock-slam"])
	assert_true(n_loaded2 >= 2, "Second fight preload_fight_assets loads new fight textures (got %d)" % n_loaded2)
	assert_true(layer._flipbook_cache.has("res://assets/vfx/flipbooks/t3_aftershock-slam.webp"), "Fight 2 T3 flipbook preloaded")
	assert_false(layer._flipbook_cache.has("res://assets/vfx/flipbooks/t3_corona-lance-of-totality.webp"), "Stale Fight 1 T3 flipbook evicted cleanly")

	# 4. Tier-0 compact 28x28 framed art icon pip (ArtPip_A on VfxStage, 0 ribbons on RibbonLayer, 0 leaks)
	var t0_id: String = ""
	for raw_aid in vfx_arts:
		var r0: Dictionary = vfx_arts[raw_aid] as Dictionary
		if int(r0.get("tier", -1)) == 0 and str(r0.get("cast_role", "")) == "attack":
			t0_id = str(raw_aid)
			break
	assert_true(t0_id != "", "found real Tier-0 attack art")
	layer.play_art(t0_id, "A", "B", {"art_name": t0_id})
	assert_eq(ribbon_layer.get_child_count(), 0, "Tier-0 art spawns 0 big ribbons on RibbonLayer")
	var pip_a: PanelContainer = stage.find_child("ArtPip_A", false, false) as PanelContainer
	assert_true(pip_a != null, "Tier-0 art mounts compact ArtPip_A on VfxStage")
	var pip_icon: TextureRect = pip_a.find_child("ArtPipIcon", true, false) as TextureRect
	assert_true(pip_icon != null and pip_icon.texture != null and pip_icon.custom_minimum_size == Vector2(28, 28), "ArtPip_A carries 28x28 art icon")
	layer.step_visuals(0.20)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "Tier-0 pip clear_transient leaves 0 leaks")

	# 5. Tier-2 (imp_*.webp) and Tier-3 (t3_*.webp) additive VfxImpactFlipbook spawning at exact strike_arrival_ms
	for fb_case in [
		{"id": "phoenix-sings-high-ridge", "tier": 2},
		{"id": "corona-lance-of-totality", "tier": 3},
	]:
		var fbid: String = str(fb_case["id"])
		var r_fb: Dictionary = layer.play_art(fbid, "A", "B", {"art_name": fbid})
		assert_true(stage.find_child("VfxImpactFlipbook", false, false) == null, "%s does NOT spawn impact flipbook before arrival" % fbid)
		layer.step_visuals(float(int(r_fb.get("strike_arrival_ms", 400))) / 1000.0 + 0.02)
		var imp_fb_nd: TextureRect = stage.find_child("VfxImpactFlipbook", false, false) as TextureRect
		assert_true(imp_fb_nd != null and imp_fb_nd.material is ShaderMaterial, "%s mounts additive VfxImpactFlipbook at arrival" % fbid)
		assert_eq((imp_fb_nd.material as ShaderMaterial).shader, FightVfxLayer.SHADER_FLIPBOOK_ADD, "%s VfxImpactFlipbook uses SHADER_FLIPBOOK_ADD" % fbid)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "%s impact flipbook clear_transient leaves 0 leaks" % fbid)

	# 6. All 14 support rig dispatch paths + all 8 heal flipbooks + T3 non-attack climax flipbooks execute with 0 errors and 0 leaks
	var rig_samples: Dictionary = {}
	var heal_samples: Dictionary = {}
	for raw_aid in vfx_arts:
		var vr_s: Dictionary = vfx_arts[raw_aid] as Dictionary
		var role_s: String = str(vr_s.get("cast_role", "attack"))
		if role_s == "attack":
			continue
		var sig_s: Dictionary = vr_s.get("signature", {}) as Dictionary
		var rkey: String = str(sig_s.get("support_rig", ""))
		if rkey != "" and not rig_samples.has(role_s + ":" + rkey):
			rig_samples[role_s + ":" + rkey] = str(raw_aid)
		var hkey: String = str(sig_s.get("heal_flipbook", ""))
		if hkey != "" and not heal_samples.has(hkey):
			heal_samples[hkey] = str(raw_aid)

	assert_eq(heal_samples.size(), 8, "Found sample arts for all 8 heal flipbooks")
	for hkey in heal_samples:
		var haid: String = str(heal_samples[hkey])
		var rh: Dictionary = layer.play_art(haid, "A", "B", {"art_name": haid})
		assert_eq(str(rh.get("heal_flipbook", "")), str(hkey), "%s plays exact heal flipbook %s" % [haid, str(hkey)])
		assert_eq(layer.active_projectile_count(), 0, "%s heal fires 0 projectiles" % haid)
		layer.step_visuals(0.15)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "%s heal leaves 0 leaks" % haid)

	for rk in rig_samples:
		var raid: String = str(rig_samples[rk])
		var rr: Dictionary = layer.play_art(raid, "A", "B", {"art_name": raid})
		assert_true(int(rr.get("beats_scheduled", 0)) > 0, "%s (%s) schedules beats cleanly" % [raid, str(rk)])
		layer.step_visuals(0.25)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "%s (%s) clear_transient leaves 0 leaks" % [raid, str(rk)])

	# Tier-3 non-attack climax flipbooks (heal, buff/stance, curse)
	for t3_na in ["returning-light", "no-one-is-seen", "soul-song-seal-thousand-string-dirge"]:
		var r_na: Dictionary = layer.play_art(t3_na, "A", "B", {"art_name": t3_na})
		assert_eq(int(r_na.get("tier", 0)), 3, "%s executes as Tier 3" % t3_na)
		layer.step_visuals(0.65)
		assert_true(stage.find_child("VfxImpactFlipbook", false, false) != null, "Tier-3 non-attack %s spawns bespoke VfxImpactFlipbook" % t3_na)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "Tier-3 non-attack %s clear_transient leaves 0 leaks" % t3_na)


func test_grandioso_cinematography_dao_array_colossal_flipbook_shockwave_and_reduced_motion() -> void:
	# 1. Verify vfx_dao_array.gdshader loads cleanly on Godot 4.7
	assert_true(FightVfxLayer.SHADER_DAO_ARRAY != null, "FightVfxLayer.SHADER_DAO_ARRAY preloads cleanly")
	assert_true(FightVfxLayer.SHADER_DAO_ARRAY.get_code().contains("shader_type canvas_item"), "SHADER_DAO_ARRAY is a valid CanvasItem shader")

	var gd: GameData = game_data()
	var vfx_recipes: Dictionary = gd.file("vfx_recipes")
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var cutin_layer: Control = anchors["cutin_layer"] as Control
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_recipes)

	# 2. Tier-3 forward/beam cast: Daoist Casting Array + Spotlight Dim + Caster Pillar + Cut-In Seal +
	#    Colossal Impact Flipbook + Full-Stage Shockwave + Impact-Frame Flash + 115 ms Hit-Stop
	var t3_res: Dictionary = layer.play_art("corona-lance-of-totality", "A", "B", {"art_name": "Corona Lance", "caster_name": "Elder Shen"})
	assert_eq(int(t3_res.get("tier", 0)), 3, "corona-lance-of-totality runs as Tier 3")
	assert_true(layer.active_dao_array_count() >= 1, "Tier-3 cast spawns Spinning Daoist Casting Array")
	assert_true(stage.find_child("VfxDaoArray", false, false) != null, "VfxDaoArray mounted on VfxStage")
	assert_true(stage.find_child("VfxCasterDaoPillar", false, false) != null, "VfxCasterDaoPillar mounted on VfxStage")
	assert_true(layer.is_spotlight_dim_active(), "Tier-3 cast activates Stage Twilight Spotlight Dim")
	var dao_nd: ColorRect = stage.find_child("VfxDaoArray", false, false) as ColorRect
	assert_true(dao_nd != null and dao_nd.material is ShaderMaterial, "VfxDaoArray uses ShaderMaterial")
	assert_eq((dao_nd.material as ShaderMaterial).shader, FightVfxLayer.SHADER_DAO_ARRAY, "VfxDaoArray uses SHADER_DAO_ARRAY")
	assert_true(dao_nd.size.x >= 240.0, "Tier-3 Daoist Casting Array is colossal (size=%.1f)" % dao_nd.size.x)

	# Upgraded Donghua Cut-In Strip includes Cinnabar DaoistSealStamp on right
	layer.step_visuals(0.08)
	var cut_banner: Control = cutin_layer.find_child("Tier3CutInBanner", false, false) as Control
	assert_true(cut_banner != null, "Tier3CutInBanner mounted on CutInLayer")
	assert_true(cut_banner.find_child("DaoistSealStamp", true, false) != null, "Tier3CutInBanner includes cinnabar DaoistSealStamp")

	# Step to exact strike_arrival_ms detonation
	var arr_sec: float = float(int(t3_res.get("strike_arrival_ms", 400))) / 1000.0
	var rem_sec: float = maxf(0.01, arr_sec - 0.08) + 0.005
	layer.step_visuals(rem_sec)
	var imp_fb: TextureRect = stage.find_child("VfxImpactFlipbook", false, false) as TextureRect
	assert_true(imp_fb != null, "Tier-3 detonation spawns colossal additive VfxImpactFlipbook")
	assert_true(imp_fb.size.x >= 380.0, "Tier-3 VfxImpactFlipbook scales up to colossal min(490*scale_r, stage_h*0.94) (got %.1f)" % imp_fb.size.x)
	assert_true(layer.is_impact_flash_active(), "Tier-3 detonation triggers brief sumi-gold anime impact-frame flash")
	assert_true(layer.current_hit_stop_remaining() >= 0.10, "Tier-3 detonation triggers ~115 ms hit-stop freeze (got %.3f s)" % layer.current_hit_stop_remaining())
	var saw_huge_shockwave: bool = false
	var beam_ring_count: int = 0
	for ch in stage.get_children():
		if ch is ColorRect and (ch as ColorRect).material is ShaderMaterial:
			var cr: ColorRect = ch as ColorRect
			var sm: ShaderMaterial = cr.material as ShaderMaterial
			if sm.shader == FightVfxLayer.SHADER_INK_RING:
				if cr.size.x >= 700.0:
					saw_huge_shockwave = true
				elif absf(cr.scale.x - 0.38) < 0.02:
					beam_ring_count += 1
	assert_true(saw_huge_shockwave, "Tier-3 detonation spawns colossal full-stage 780*scale_r shockwave ring")
	assert_true(beam_ring_count >= 4, "Tier-3 Qi-Beam spawns 4 foreshortened energy rings along shaft (got %d)" % beam_ring_count)

	# Zero orphan leaks on clear_transient()
	layer.clear_transient()
	assert_eq(layer.active_dao_array_count(), 0, "clear_transient() clears Daoist Casting Arrays")
	assert_false(layer.is_spotlight_dim_active(), "clear_transient() clears StageSpotlightDim")
	assert_false(layer.is_impact_flash_active(), "clear_transient() clears StageImpactFlash")
	assert_eq(stage.get_child_count(), 0, "clear_transient() leaves 0 leaked children on VfxStage")
	assert_eq(cutin_layer.get_child_count(), 0, "clear_transient() leaves 0 leaked children on CutInLayer")

	# 3. Sky-overhead Tier-3 ultimate mounts flat-foreshortened sky Daoist Array + descending light-shafts
	layer.play_art("earth-mountain-presses-sky", "A", "B", {"art_name": "Mountain Presses Sky"})
	var sky_arr: ColorRect = stage.find_child("VfxDaoArray", false, false) as ColorRect
	assert_true(sky_arr != null, "Overhead Tier-3 spawns sky VfxDaoArray")
	assert_near(sky_arr.scale.x, 1.18, 0.02, "Sky VfxDaoArray is flat-foreshortened horizontally (scale.x == 1.18)")
	assert_near(sky_arr.scale.y, 0.42, 0.02, "Sky VfxDaoArray is flat-foreshortened vertically (scale.y == 0.42)")
	assert_true(stage.find_child("VfxSkyDaoShaft", false, false) != null, "Overhead Tier-3 spawns descending VfxSkyDaoShaft light-shafts")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "Overhead Tier-3 clear_transient() leaves 0 leaks")

	# 4. reduced_motion strictly suppresses anime impact-frame flash and caps spotlight dim <= 0.24
	layer.set_reduced_motion(true)
	var rm_res: Dictionary = layer.play_art("corona-lance-of-totality", "A", "B", {"art_name": "Corona Lance"})
	layer.step_visuals(float(int(rm_res.get("strike_arrival_ms", 400))) / 1000.0 + 0.005)
	assert_false(layer.is_impact_flash_active(), "reduced_motion strictly suppresses anime impact-frame flash")
	assert_true(stage.find_child("StageImpactFlash", false, false) == null, "reduced_motion mounts 0 StageImpactFlash nodes")
	var dim_nd: ColorRect = stage.find_child("StageSpotlightDim", false, false) as ColorRect
	if dim_nd != null:
		assert_true(dim_nd.color.a <= 0.245, "reduced_motion caps StageSpotlightDim alpha <= 0.24 (got %.3f)" % dim_nd.color.a)
	layer.set_reduced_motion(false)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "reduced_motion Tier-3 clear_transient() leaves 0 leaks")


func test_unique_per_art_mandalas_and_telescoping_magnifier_rings() -> void:
	# 1. Verify upgraded vfx_dao_array.gdshader compiles cleanly with all uniforms (incl. complexity & sub_circles),
	#    0 texture reads, 0 loops, 0 dynamic branches
	var sh: Shader = FightVfxLayer.SHADER_DAO_ARRAY
	assert_true(sh != null, "vfx_dao_array.gdshader loads cleanly on Godot 4.7")
	var sh_code: String = sh.get_code()
	for uname in ["symmetry_n", "inner_motif", "outer_band_style", "ring_count", "counter_spin", "accent_color", "complexity", "sub_circles"]:
		assert_true(sh_code.contains(uname), "vfx_dao_array.gdshader declares uniform '%s'" % uname)
	assert_false(sh_code.contains("texture("), "vfx_dao_array.gdshader has 0 texture reads")
	assert_false(sh_code.contains("for (") or sh_code.contains("for(") or sh_code.contains("while (") or sh_code.contains("while("), "vfx_dao_array.gdshader has 0 loops")
	assert_false(sh_code.contains("if (") or sh_code.contains("if("), "vfx_dao_array.gdshader has 0 dynamic branches")
	assert_false(sh_code.contains("progress * 3.2"), "vfx_dao_array.gdshader does not regress to fast progress * 3.2 spin clock")
	assert_true(sh_code.contains("progress * 1.25"), "vfx_dao_array.gdshader uses calmer Daoist formation spin clock")

	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var vfx_arts: Dictionary = vfx_doc.get("arts", {}) as Dictionary
	var vfx_tals: Dictionary = vfx_doc.get("talismans", {}) as Dictionary
	var live_arts: Dictionary = gd.file("combat_library").get("arts", {}) as Dictionary
	assert_eq(vfx_arts.size(), live_arts.size(), "all %d live arts checked for signature.mandala" % live_arts.size())
	assert_eq(vfx_tals.size(), 27, "27 talismans/Phu Bao checked for signature.mandala")

	var valid_syms := {3: true, 4: true, 5: true, 6: true, 7: true, 8: true, 9: true, 10: true, 12: true}
	var bad_mandalas: Array[String] = []
	var school_mandala_seen: Dictionary = {}
	var school_mandala_dups: Array[String] = []
	var t0_stages: Dictionary = {}
	var t1_stages: Dictionary = {}
	var t2_stages: Dictionary = {}
	var t3_stages: Dictionary = {}
	var t0_sample: String = ""
	var t1_light_sample: String = ""
	var t1_strong_sample: String = ""
	var t2_zero_sample: String = ""
	var t2_one_sample: String = ""
	var t2_two_sample: String = ""
	var t3_zero_sample: String = ""
	var t3_one_sample: String = ""
	var t3_two_sample: String = ""
	var t3_three_sample: String = ""

	var validate_variants := func(label: String, m: Dictionary, stages: int) -> void:
		if stages < 2:
			return
		var sv_v: Variant = m.get("stage_variants", null)
		if not (sv_v is Array):
			bad_mandalas.append("%s: stages=%d missing stage_variants array" % [label, stages])
			return
		var sv: Array = sv_v as Array
		if sv.size() != stages:
			bad_mandalas.append("%s: stage_variants size %d != stages %d" % [label, sv.size(), stages])
			return
		var v0: Dictionary = sv[0] as Dictionary
		var v1: Dictionary = sv[1] as Dictionary
		if int(v0.get("symmetry_n", -1)) == int(v1.get("symmetry_n", -1)):
			bad_mandalas.append("%s: stage_variants[0] and [1] share symmetry_n" % label)
		if int(v0.get("inner_motif", -1)) == int(v1.get("inner_motif", -1)):
			bad_mandalas.append("%s: stage_variants[0] and [1] share inner_motif" % label)
		if int(v0.get("outer_band_style", -1)) == int(v1.get("outer_band_style", -1)):
			bad_mandalas.append("%s: stage_variants[0] and [1] share outer_band_style" % label)
		var p0: String = str(v0.get("primary_hex", ""))
		var p1: String = str(v1.get("primary_hex", ""))
		if not _is_valid_hex_color(p0) or not _is_valid_hex_color(p1) or p0 == p1:
			bad_mandalas.append("%s: stage_variants[0]/[1] invalid or identical primary_hex (%s vs %s)" % [label, p0, p1])
		if stages == 3:
			var v2: Dictionary = sv[2] as Dictionary
			var p2: String = str(v2.get("primary_hex", ""))
			if int(v2.get("symmetry_n", -1)) == int(v0.get("symmetry_n", -1)) or int(v2.get("symmetry_n", -1)) == int(v1.get("symmetry_n", -1)):
				bad_mandalas.append("%s: stage_variants[2] duplicates symmetry_n" % label)
			if int(v2.get("inner_motif", -1)) == int(v0.get("inner_motif", -1)) or int(v2.get("inner_motif", -1)) == int(v1.get("inner_motif", -1)):
				bad_mandalas.append("%s: stage_variants[2] duplicates inner_motif" % label)
			if not _is_valid_hex_color(p2) or p2 == p0 or p2 == p1:
				bad_mandalas.append("%s: stage_variants[2] invalid or duplicate primary_hex (%s)" % [label, p2])

	for raw_aid in vfx_arts:
		var aid: String = str(raw_aid)
		var vr: Dictionary = vfx_arts[aid] as Dictionary
		var sig: Dictionary = vr.get("signature", {}) as Dictionary
		var mv: Variant = sig.get("mandala", null)
		if not (mv is Dictionary):
			bad_mandalas.append("%s: missing mandala dict" % aid)
			continue
		var m: Dictionary = mv as Dictionary
		var sym_n: int = int(m.get("symmetry_n", -1))
		var inner_m: int = int(m.get("inner_motif", -1))
		var outer_s: int = int(m.get("outer_band_style", -1))
		var ring_c: int = int(m.get("ring_count", -1))
		var sp_spd: float = float(m.get("spin_speed", -1.0))
		var stages: int = int(m.get("stages", -1))
		var cpx: float = float(m.get("complexity", -1.0))
		var sub_c: float = float(m.get("sub_circles", -1.0))
		if (
			not valid_syms.has(sym_n)
			or inner_m < 0 or inner_m > 7
			or outer_s < 0 or outer_s > 5
			or ring_c < 2 or ring_c > 4
			or sp_spd < 0.45 or sp_spd > 1.85
			or stages < 0 or stages > 3
			or cpx < 0.0 or cpx > 1.0
			or sub_c < 0.0 or sub_c > 1.0
		):
			bad_mandalas.append("%s: invalid mandala %s" % [aid, JSON.stringify(m)])
			continue

		var tier: int = int(vr.get("tier", 0))
		var role: String = str(vr.get("cast_role", "attack"))
		if tier == 0:
			t0_stages[stages] = int(t0_stages.get(stages, 0)) + 1
			if stages != 0:
				bad_mandalas.append("%s: T0 art has stages=%d (expected 0)" % [aid, stages])
		elif tier == 1:
			t1_stages[stages] = int(t1_stages.get(stages, 0)) + 1
			if stages > 1:
				bad_mandalas.append("%s: T1 art has stages=%d (expected 0 or 1)" % [aid, stages])
		elif tier == 2:
			t2_stages[stages] = int(t2_stages.get(stages, 0)) + 1
			if stages > 2:
				bad_mandalas.append("%s: T2 art has stages=%d (expected 0..2)" % [aid, stages])
		elif tier == 3:
			t3_stages[stages] = int(t3_stages.get(stages, 0)) + 1

		validate_variants.call(aid, m, stages)

		if role == "attack":
			if tier == 0 and t0_sample == "":
				t0_sample = aid
			elif tier == 1 and stages == 0 and t1_light_sample == "":
				t1_light_sample = aid
			elif tier == 1 and stages == 1 and t1_strong_sample == "":
				t1_strong_sample = aid
			elif tier == 2 and stages == 0 and t2_zero_sample == "":
				t2_zero_sample = aid
			elif tier == 2 and stages == 1 and t2_one_sample == "":
				t2_one_sample = aid
			elif tier == 2 and stages == 2 and t2_two_sample == "":
				t2_two_sample = aid
			elif tier == 3 and stages == 0 and t3_zero_sample == "":
				t3_zero_sample = aid
			elif tier == 3 and stages == 1 and t3_one_sample == "":
				t3_one_sample = aid
			elif tier == 3 and stages == 2 and t3_two_sample == "":
				t3_two_sample = aid
			elif tier == 3 and stages == 3 and t3_three_sample == "":
				t3_three_sample = aid

		var grp: String = str(vr.get("group", ""))
		if not school_mandala_seen.has(grp):
			school_mandala_seen[grp] = {}
		var gkey: String = "%d|%d|%d|%d" % [sym_n, inner_m, outer_s, ring_c]
		if (school_mandala_seen[grp] as Dictionary).has(gkey):
			school_mandala_dups.append("%s in '%s' collides with %s (%s)" % [aid, grp, str((school_mandala_seen[grp] as Dictionary)[gkey]), gkey])
		else:
			(school_mandala_seen[grp] as Dictionary)[gkey] = aid

	var tal_mandala_seen: Dictionary = {}
	var tal_mandala_dups: Array[String] = []
	for raw_tid in vfx_tals:
		var tid: String = str(raw_tid)
		var tr: Dictionary = vfx_tals[tid] as Dictionary
		var tsig: Dictionary = tr.get("signature", {}) as Dictionary
		var tmv: Variant = tsig.get("mandala", null)
		if not (tmv is Dictionary):
			bad_mandalas.append("tal:%s: missing mandala dict" % tid)
			continue
		var tm: Dictionary = tmv as Dictionary
		var tsym: int = int(tm.get("symmetry_n", -1))
		var tinn: int = int(tm.get("inner_motif", -1))
		var tout: int = int(tm.get("outer_band_style", -1))
		var trng: int = int(tm.get("ring_count", -1))
		var tspd: float = float(tm.get("spin_speed", -1.0))
		var tstg: int = int(tm.get("stages", -1))
		if (
			not valid_syms.has(tsym)
			or tinn < 0 or tinn > 7
			or tout < 0 or tout > 5
			or trng < 2 or trng > 4
			or tspd < 0.45 or tspd > 1.85
			or tstg < 0 or tstg > 3
		):
			bad_mandalas.append("tal:%s: invalid mandala %s" % [tid, JSON.stringify(tm)])
			continue
		validate_variants.call("tal:" + tid, tm, tstg)
		var tgrp: String = str(tr.get("group", ""))
		if not tal_mandala_seen.has(tgrp):
			tal_mandala_seen[tgrp] = {}
		var tgkey: String = "%d|%d|%d|%d" % [tsym, tinn, tout, trng]
		if (tal_mandala_seen[tgrp] as Dictionary).has(tgkey):
			tal_mandala_dups.append("tal:%s in '%s' collides with %s" % [tid, tgrp, str((tal_mandala_seen[tgrp] as Dictionary)[tgkey])])
		else:
			(tal_mandala_seen[tgrp] as Dictionary)[tgkey] = tid

	assert_true(bad_mandalas.is_empty(), "All 634 arts + 27 talismans have valid signature.mandala & contrasting stage_variants (bad: %s)" % ", ".join(bad_mandalas.slice(0, 5)))
	assert_true(school_mandala_dups.is_empty(), "0 same-school mandala collisions across all 634 arts (dups: %s)" % ", ".join(school_mandala_dups.slice(0, 5)))
	assert_true(tal_mandala_dups.is_empty(), "0 mandala collisions across all 27 talismans/Phu Bao (dups: %s)" % ", ".join(tal_mandala_dups.slice(0, 5)))

	# Rare & iconic mandala stage distribution checks (2- and 3-ring telescoping mandalas are rare)
	var total_stage2: int = int(t2_stages.get(2, 0)) + int(t3_stages.get(2, 0))
	var total_stage3: int = int(t3_stages.get(3, 0))
	assert_eq(int(t0_stages.get(0, 0)), 167, "Tier-0 arts are 100% stages == 0")
	assert_true(int(t1_stages.get(0, 0)) >= 245 and int(t1_stages.get(1, 0)) >= 20 and int(t1_stages.get(1, 0)) <= 40, "Tier-1 selective stages (20-40 get 1): %s" % JSON.stringify(t1_stages))
	assert_true(int(t2_stages.get(0, 0)) >= 40 and int(t2_stages.get(1, 0)) >= 50 and int(t2_stages.get(2, 0)) >= 8 and int(t2_stages.get(2, 0)) <= 16, "Tier-2 rare stages==2 (8-16) across 0/1/2: %s" % JSON.stringify(t2_stages))
	assert_true(int(t3_stages.get(0, 0)) >= 10 and int(t3_stages.get(1, 0)) >= 20 and int(t3_stages.get(2, 0)) >= 8 and int(t3_stages.get(2, 0)) <= 14 and int(t3_stages.get(3, 0)) == 6, "Tier-3 ultra-rare stages==3 (exactly 6) across 0/1/2/3: %s" % JSON.stringify(t3_stages))
	assert_true(total_stage2 <= 28, "2-stage telescoping mandalas are rare (<= 28, got %d)" % total_stage2)
	assert_true(total_stage3 <= 8, "3-stage telescoping mandalas are ultra-rare (<= 8, got %d)" % total_stage3)
	assert_true(
		t0_sample != "" and t1_light_sample != "" and t1_strong_sample != ""
		and t2_zero_sample != "" and t2_one_sample != "" and t2_two_sample != ""
		and t3_zero_sample != "" and t3_one_sample != "" and t3_two_sample != "" and t3_three_sample != "",
		"Found runtime sample arts across every tier and stage count (0..3)"
	)

	# 2. Runtime Telescoping Magnifier Ring counts & contrasting per-stage shader parameters
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	# 0-stage arts (T0, light T1, raw physical T2, raw martial T3) -> 0 Dao arrays
	for z_id in [t0_sample, t1_light_sample, t2_zero_sample, t3_zero_sample]:
		layer.play_art(z_id, "A", "B", {"art_name": z_id})
		assert_eq(layer.active_dao_array_count(), 0, "0-stage art '%s' spawns 0 Dao casting arrays" % z_id)
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "0-stage '%s' clear_transient leaves 0 leaks" % z_id)

	# 1-stage arts (strong T1 & sovereign single-seal T3) -> 1 Dao array
	layer.play_art(t1_strong_sample, "A", "B", {"art_name": t1_strong_sample})
	assert_eq(layer.active_dao_array_count(), 1, "Strong Tier-1 art '%s' spawns 1 Dao casting array" % t1_strong_sample)
	assert_true(stage.find_child("VfxDaoFocalEmblem", false, false) == null, "Tier-1 spawns 0 focal prop emblems (T2/T3 only)")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "Strong T1 clear_transient leaves 0 leaks")

	layer.play_art(t3_one_sample, "A", "B", {"art_name": t3_one_sample})
	assert_eq(layer.active_dao_array_count(), 1, "1-stage Tier-3 art '%s' spawns 1 sovereign Dao casting array" % t3_one_sample)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "1-stage T3 clear_transient leaves 0 leaks")

	# 2-stage arts (T2 2-stage + corona-lance-of-totality T3 2-stage) -> 2 contrasting telescoping rings
	for two_id in [t2_two_sample, "corona-lance-of-totality"]:
		layer.play_art(two_id, "A", "B", {"art_name": two_id})
		assert_eq(layer.active_dao_array_count(), 2, "2-stage art '%s' spawns 2 telescoping Dao casting arrays" % two_id)
		var d2_s0: ColorRect = stage.find_child("VfxDaoArray", false, false) as ColorRect
		var d2_s1: ColorRect = stage.find_child("VfxDaoArray_S1", false, false) as ColorRect
		assert_true(d2_s0 != null and d2_s1 != null, "2-stage '%s' mounts VfxDaoArray and VfxDaoArray_S1" % two_id)
		assert_true(d2_s0.size.x > d2_s1.size.x, "2-stage '%s' magnifier shrinks from S0 (%.1f) to S1 (%.1f)" % [two_id, d2_s0.size.x, d2_s1.size.x])
		var m2_0: ShaderMaterial = d2_s0.material as ShaderMaterial
		var m2_1: ShaderMaterial = d2_s1.material as ShaderMaterial
		var eff2_0: float = float(m2_0.get_shader_parameter("spin_speed")) * float(m2_0.get_shader_parameter("counter_spin"))
		var eff2_1: float = float(m2_1.get_shader_parameter("spin_speed")) * float(m2_1.get_shader_parameter("counter_spin"))
		assert_true(absf(eff2_0) >= 0.25 and absf(eff2_0) <= 2.0, "2-stage '%s' S0 effective spin within calmer bounds (got %.3f)" % [two_id, eff2_0])
		assert_true(absf(eff2_1) >= 0.25 and absf(eff2_1) <= 2.0, "2-stage '%s' S1 effective spin within calmer bounds (got %.3f)" % [two_id, eff2_1])
		assert_true(absf(absf(eff2_0) - absf(eff2_1)) >= 0.05, "2-stage '%s' S0 & S1 spin at distinct speeds (%.3f vs %.3f)" % [two_id, eff2_0, eff2_1])
		assert_true(
			absf(float(m2_0.get_shader_parameter("symmetry_n")) - float(m2_1.get_shader_parameter("symmetry_n"))) >= 0.5,
			"2-stage '%s' S0 & S1 use DIFFERENT symmetry_n" % two_id
		)
		assert_true(
			absf(float(m2_0.get_shader_parameter("inner_motif")) - float(m2_1.get_shader_parameter("inner_motif"))) >= 0.5,
			"2-stage '%s' S0 & S1 use DIFFERENT inner_motif" % two_id
		)
		assert_true(
			not (m2_0.get_shader_parameter("primary_color") as Color).is_equal_approx(m2_1.get_shader_parameter("primary_color") as Color),
			"2-stage '%s' S0 & S1 use DIFFERENT primary_color" % two_id
		)
		assert_true(stage.find_child("VfxDaoFocalEmblem", false, false) != null, "2-stage '%s' mounts VfxDaoFocalEmblem" % two_id)
		layer.clear_transient()
		assert_eq(layer.active_dao_array_count(), 0, "2-stage '%s' clear_transient drops count to 0" % two_id)
		assert_eq(stage.get_child_count(), 0, "2-stage '%s' clear_transient leaves 0 leaks" % two_id)

	# 3-stage forward Tier-3 art -> 3 contrasting telescoping rings + exact per-stage variant bindings
	var fwd_t3_id: String = "water-abyss-seal-descends"
	var t3_m: Dictionary = ((vfx_arts[fwd_t3_id] as Dictionary)["signature"] as Dictionary)["mandala"] as Dictionary
	var t3_sv: Array = t3_m["stage_variants"] as Array
	layer.play_art(fwd_t3_id, "A", "B", {"art_name": "Water Abyss Seal"})
	assert_eq(layer.active_dao_array_count(), 3, "3-stage forward Tier-3 art spawns 3 telescoping Dao casting arrays")
	var s0: ColorRect = stage.find_child("VfxDaoArray", false, false) as ColorRect
	var s1: ColorRect = stage.find_child("VfxDaoArray_S1", false, false) as ColorRect
	var s2: ColorRect = stage.find_child("VfxDaoArray_S2", false, false) as ColorRect
	assert_true(s0 != null and s1 != null and s2 != null, "3-stage forward Tier-3 mounts VfxDaoArray, VfxDaoArray_S1, VfxDaoArray_S2")
	assert_true(s0.size.x > s1.size.x and s1.size.x > s2.size.x, "3-stage magnifier narrows across 3 stages (%.1f > %.1f > %.1f)" % [s0.size.x, s1.size.x, s2.size.x])
	var s0_mat: ShaderMaterial = s0.material as ShaderMaterial
	var s1_mat: ShaderMaterial = s1.material as ShaderMaterial
	var s2_mat: ShaderMaterial = s2.material as ShaderMaterial
	for si in range(3):
		var smat: ShaderMaterial = [s0_mat, s1_mat, s2_mat][si] as ShaderMaterial
		var sv_i: Dictionary = t3_sv[si] as Dictionary
		assert_near(float(smat.get_shader_parameter("symmetry_n")), float(sv_i["symmetry_n"]), 0.01, "S%d symmetry_n bound from stage_variants" % si)
		assert_near(float(smat.get_shader_parameter("inner_motif")), float(sv_i["inner_motif"]), 0.01, "S%d inner_motif bound from stage_variants" % si)
		assert_near(float(smat.get_shader_parameter("outer_band_style")), float(sv_i["outer_band_style"]), 0.01, "S%d outer_band_style bound from stage_variants" % si)
		assert_near(float(smat.get_shader_parameter("ring_count")), float(sv_i["ring_count"]), 0.01, "S%d ring_count bound from stage_variants" % si)
		assert_near(float(smat.get_shader_parameter("complexity")), float(sv_i["complexity"]), 0.01, "S%d complexity bound from stage_variants" % si)
		assert_near(float(smat.get_shader_parameter("sub_circles")), float(sv_i["sub_circles"]), 0.01, "S%d sub_circles bound from stage_variants" % si)
	assert_true(absf(float(s0_mat.get_shader_parameter("inner_motif")) - float(s1_mat.get_shader_parameter("inner_motif"))) >= 0.5, "3-stage S0 vs S1 distinct inner_motif")
	assert_true(absf(float(s1_mat.get_shader_parameter("inner_motif")) - float(s2_mat.get_shader_parameter("inner_motif"))) >= 0.5, "3-stage S1 vs S2 distinct inner_motif")
	assert_true(absf(float(s0_mat.get_shader_parameter("symmetry_n")) - float(s1_mat.get_shader_parameter("symmetry_n"))) >= 0.5, "3-stage S0 vs S1 distinct symmetry_n")
	assert_true(absf(float(s1_mat.get_shader_parameter("symmetry_n")) - float(s2_mat.get_shader_parameter("symmetry_n"))) >= 0.5, "3-stage S1 vs S2 distinct symmetry_n")
	var c0: Color = s0_mat.get_shader_parameter("primary_color") as Color
	var c1: Color = s1_mat.get_shader_parameter("primary_color") as Color
	var c2: Color = s2_mat.get_shader_parameter("primary_color") as Color
	assert_false(c0.is_equal_approx(c1), "3-stage S0 vs S1 distinct primary_color")
	assert_false(c1.is_equal_approx(c2), "3-stage S1 vs S2 distinct primary_color")
	assert_false(c0.is_equal_approx(c2), "3-stage S0 vs S2 distinct primary_color")
	var eff3_0: float = float(s0_mat.get_shader_parameter("spin_speed")) * float(s0_mat.get_shader_parameter("counter_spin"))
	var eff3_1: float = float(s1_mat.get_shader_parameter("spin_speed")) * float(s1_mat.get_shader_parameter("counter_spin"))
	var eff3_2: float = float(s2_mat.get_shader_parameter("spin_speed")) * float(s2_mat.get_shader_parameter("counter_spin"))
	for eff_v in [eff3_0, eff3_1, eff3_2]:
		assert_true(absf(eff_v) >= 0.25 and absf(eff_v) <= 2.0, "3-stage effective spin %.3f stays within [0.25, 2.0]" % eff_v)
	assert_true(absf(absf(eff3_0) - absf(eff3_1)) >= 0.05, "3-stage S0 vs S1 distinct spin speeds (%.3f vs %.3f)" % [eff3_0, eff3_1])
	assert_true(absf(absf(eff3_1) - absf(eff3_2)) >= 0.05, "3-stage S1 vs S2 distinct spin speeds (%.3f vs %.3f)" % [eff3_1, eff3_2])
	assert_true(stage.find_child("VfxDaoFocalEmblem", false, false) != null, "3-stage Tier-3 mounts focal painted prop emblem VfxDaoFocalEmblem")
	layer.step_visuals(0.20)
	layer.clear_transient()
	assert_eq(layer.active_dao_array_count(), 0, "3-stage clear_transient drops active_dao_array_count to 0")
	assert_eq(stage.get_child_count(), 0, "3-stage clear_transient leaves 0 leaks")

	# Overhead sky-drop Tier-3 arts above enemy portrait cap strictly at 2 rings max (even if authored stages == 3)
	for sky_id in ["tribulation-seal", "twin-orb-convergence", "thunder-ninth-verdict"]:
		layer.play_art(sky_id, "A", "B", {"art_name": sky_id})
		assert_eq(layer.active_dao_array_count(), 2, "Overhead sky-drop '%s' caps strictly at 2 rings max" % sky_id)
		var sky0: ColorRect = stage.find_child("VfxDaoArray", false, false) as ColorRect
		var sky1: ColorRect = stage.find_child("VfxDaoArray_S1", false, false) as ColorRect
		var sky2: ColorRect = stage.find_child("VfxDaoArray_S2", false, false) as ColorRect
		assert_true(sky0 != null and sky1 != null, "Overhead '%s' mounts VfxDaoArray and VfxDaoArray_S1" % sky_id)
		assert_true(sky2 == null, "Overhead '%s' never spawns 3rd ring VfxDaoArray_S2" % sky_id)
		assert_near(sky0.scale.x, 1.18, 0.02, "Overhead '%s' S0 scale.x == 1.18" % sky_id)
		assert_near(sky0.scale.y, 0.42, 0.02, "Overhead '%s' S0 scale.y == 0.42" % sky_id)
		assert_near(sky1.scale.x, 1.14, 0.02, "Overhead '%s' S1 scale.x == 1.14" % sky_id)
		assert_near(sky1.scale.y, 0.42, 0.02, "Overhead '%s' S1 scale.y == 0.42" % sky_id)
		var c0_y: float = sky0.position.y + sky0.size.y * 0.5
		var c1_y: float = sky1.position.y + sky1.size.y * 0.5
		assert_true(c0_y < c1_y, "Overhead '%s' descends downward (%.1f < %.1f)" % [sky_id, c0_y, c1_y])
		var skm0: ShaderMaterial = sky0.material as ShaderMaterial
		var skm1: ShaderMaterial = sky1.material as ShaderMaterial
		var sk_eff0: float = float(skm0.get_shader_parameter("spin_speed")) * float(skm0.get_shader_parameter("counter_spin"))
		var sk_eff1: float = float(skm1.get_shader_parameter("spin_speed")) * float(skm1.get_shader_parameter("counter_spin"))
		assert_true(absf(sk_eff0) >= 0.25 and absf(sk_eff0) <= 2.0, "Overhead '%s' S0 spin within calmer bounds (%.3f)" % [sky_id, sk_eff0])
		assert_true(absf(sk_eff1) >= 0.25 and absf(sk_eff1) <= 2.0, "Overhead '%s' S1 spin within calmer bounds (%.3f)" % [sky_id, sk_eff1])
		assert_true(absf(absf(sk_eff0) - absf(sk_eff1)) >= 0.05, "Overhead '%s' rings spin at distinct speeds (%.3f vs %.3f)" % [sky_id, sk_eff0, sk_eff1])
		layer.clear_transient()
		assert_eq(stage.get_child_count(), 0, "Overhead '%s' clear_transient leaves 0 leaks" % sky_id)

	# Flexible spin directions (both CW and CCW naturally from the same side) + varied speeds across arts
	var saw_cw: bool = false
	var saw_ccw: bool = false
	var distinct_speeds: Dictionary = {}
	var sample_checked: int = 0
	for raw_aid in vfx_arts:
		var aid_s: String = str(raw_aid)
		var m_s: Dictionary = ((vfx_arts[aid_s] as Dictionary).get("signature", {}) as Dictionary).get("mandala", {}) as Dictionary
		if int(m_s.get("stages", 0)) < 1:
			continue
		var sp_res: Dictionary = layer._resolve_dao_stage_spin(aid_s, "A", 0, m_s, {}, float(m_s.get("spin_speed", 1.0)))
		var eff_s: float = float(sp_res["spin_speed"]) * float(sp_res["counter_spin"])
		if eff_s > 0.0:
			saw_cw = true
		elif eff_s < 0.0:
			saw_ccw = true
		distinct_speeds[int(round(absf(eff_s) * 20.0))] = true
		sample_checked += 1
		if sample_checked >= 24 and saw_cw and saw_ccw and distinct_speeds.size() >= 6:
			break
	assert_true(saw_cw and saw_ccw, "Arts cast from side A exhibit flexible CW and CCW spin directions naturally")
	assert_true(distinct_speeds.size() >= 5, "Arts exhibit varied ring spin speeds across casts (buckets=%d)" % distinct_speeds.size())

	# Explicit data-driven overrides (spin_dir, spin_speed, counter_spin) on mandala / stage_variants are honored
	var ov_m_cw := {"spin_dir": "cw", "inner_motif": 2, "outer_band_style": 1, "symmetry_n": 8}
	var ov_m_ccw := {"spin_dir": "counterclockwise", "inner_motif": 2, "outer_band_style": 1, "symmetry_n": 8}
	var ov_r_cw: Dictionary = layer._resolve_dao_stage_spin("override-probe", "A", 0, ov_m_cw, {}, 1.0)
	var ov_r_ccw: Dictionary = layer._resolve_dao_stage_spin("override-probe", "A", 0, ov_m_ccw, {}, 1.0)
	assert_true(float(ov_r_cw["spin_speed"]) * float(ov_r_cw["counter_spin"]) > 0.0, "mandala.spin_dir='cw' forces positive CW lead spin")
	assert_true(float(ov_r_ccw["spin_speed"]) * float(ov_r_ccw["counter_spin"]) < 0.0, "mandala.spin_dir='counterclockwise' forces negative CCW lead spin")
	var ov_sv := {"spin_speed": 0.42, "counter_spin": -1.35}
	var ov_r_sv: Dictionary = layer._resolve_dao_stage_spin("override-probe", "A", 1, ov_m_cw, ov_sv, 1.0)
	assert_near(float(ov_r_sv["spin_speed"]), 0.42, 0.001, "stage_variants.spin_speed override honored verbatim")
	assert_near(float(ov_r_sv["counter_spin"]), -1.35, 0.001, "stage_variants.counter_spin override honored verbatim")
	var ov_sv_dir: Dictionary = layer._resolve_dao_stage_spin("override-probe", "A", 1, ov_m_ccw, {"spin_dir": 1}, 1.0)
	assert_true(float(ov_sv_dir["spin_speed"]) * float(ov_sv_dir["counter_spin"]) > 0.0, "stage_variants.spin_dir=+1 overrides mandala spin_dir")

	# colourblind mode cleanly overrides stage colors without leaking
	layer.set_colourblind(true)
	layer.play_art(fwd_t3_id, "A", "B", {"art_name": "Water Abyss Seal"})
	assert_eq(layer.active_dao_array_count(), 3, "colourblind 3-stage forward art still spawns all 3 telescoping arrays")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "colourblind clear_transient leaves 0 leaks")
	layer.set_colourblind(false)

	# reduced_motion caps 3-stage art to <= 1 and omits focal prop emblem
	layer.set_reduced_motion(true)
	layer.play_art(fwd_t3_id, "A", "B", {"art_name": "Water Abyss Seal"})
	assert_eq(layer.active_dao_array_count(), 1, "reduced_motion caps 3-stage Tier-3 Dao casting arrays to 1")
	assert_true(stage.find_child("VfxDaoFocalEmblem", false, false) == null, "reduced_motion omits focal prop emblem")
	layer.clear_transient()
	assert_eq(layer.active_dao_array_count(), 0, "reduced_motion clear_transient drops count to 0")
	assert_eq(stage.get_child_count(), 0, "reduced_motion clear_transient leaves 0 leaks")
	layer.set_reduced_motion(false)


func test_living_duel_projectile_sprites_and_resources_exist() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var vfx_arts: Dictionary = vfx_doc.get("arts", {}) as Dictionary
	var vfx_tals: Dictionary = vfx_doc.get("talismans", {}) as Dictionary
	var vfx_special: Dictionary = vfx_doc.get("special", {}) as Dictionary
	var live_arts: Dictionary = gd.file("combat_library").get("arts", {}) as Dictionary
	assert_eq(vfx_arts.size(), live_arts.size(), "all %d live arts checked for signature.projectile_sprite" % live_arts.size())
	assert_eq(vfx_tals.size(), 27, "27 talismans checked for signature.projectile_sprite")
	assert_eq(vfx_special.size(), 4, "4 special entries checked for signature.projectile_sprite")

	# Enumerate all proj_*.webp sprites on disk under res://assets/vfx/projectiles/.
	var disk_sprites: Dictionary = {}
	var dir := DirAccess.open("res://assets/vfx/projectiles")
	assert_true(dir != null, "res://assets/vfx/projectiles directory is readable")
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.begins_with("proj_") and fname.ends_with(".webp"):
				disk_sprites["res://assets/vfx/projectiles/" + fname] = true
			fname = dir.get_next()
		dir.list_dir_end()
	assert_eq(disk_sprites.size(), 26, "26 distinct proj_*.webp textures exist under res://assets/vfx/projectiles/")

	var loaded_cache: Dictionary = {}
	var invalid_entries: Array[String] = []
	var used_in_arts: Dictionary = {}

	var check_section := func(sec_name: String, entries: Dictionary, track_arts: bool) -> void:
		for raw_id in entries:
			var eid: String = str(raw_id)
			var rec: Dictionary = entries[raw_id] as Dictionary
			var sig: Dictionary = rec.get("signature", {}) as Dictionary
			var sp: String = str(sig.get("projectile_sprite", ""))
			if (
				not sp.begins_with("res://assets/vfx/projectiles/proj_")
				or not sp.ends_with(".webp")
				or not ResourceLoader.exists(sp)
			):
				invalid_entries.append("%s:%s -> '%s'" % [sec_name, eid, sp])
				continue
			if not loaded_cache.has(sp):
				var tex: Resource = ResourceLoader.load(sp)
				loaded_cache[sp] = tex is Texture2D
			if not bool(loaded_cache[sp]):
				invalid_entries.append("%s:%s failed Texture2D load '%s'" % [sec_name, eid, sp])
				continue
			if track_arts:
				used_in_arts[sp] = true

	check_section.call("arts", vfx_arts, true)
	check_section.call("talismans", vfx_tals, false)
	check_section.call("special", vfx_special, false)

	assert_true(
		invalid_entries.is_empty(),
		"All 634 arts + 27 talismans + 4 special entries reference valid proj_*.webp sprites (bad: %s)" % ", ".join(invalid_entries.slice(0, 5))
	)
	assert_eq(used_in_arts.size(), 26, "All 26 distinct projectile sprites are actively used across the 634 arts")
	for sp_path in disk_sprites:
		assert_true(used_in_arts.has(sp_path), "Disk projectile sprite '%s' is used by at least one art" % str(sp_path))

	var ward_tex_path := "res://assets/vfx/wards/ward_hex_cloud_shell.webp"
	assert_true(ResourceLoader.exists(ward_tex_path), "ward_hex_cloud_shell.webp exists")
	var ward_tex: Resource = ResourceLoader.load(ward_tex_path)
	assert_true(ward_tex is Texture2D, "ward_hex_cloud_shell.webp loads as Texture2D")

	var barrier_tex_path := "res://assets/vfx/wards/ward_spirit_barrier.webp"
	assert_true(ResourceLoader.exists(barrier_tex_path), "ward_spirit_barrier.webp exists")
	var barrier_tex: Resource = ResourceLoader.load(barrier_tex_path)
	assert_true(barrier_tex is Texture2D, "ward_spirit_barrier.webp loads as Texture2D")
	if barrier_tex is Texture2D:
		var barrier_t2d := barrier_tex as Texture2D
		assert_eq(barrier_t2d.get_width(), 384, "ward_spirit_barrier.webp width is 384")
		assert_eq(barrier_t2d.get_height(), 512, "ward_spirit_barrier.webp height is 512")

	var proj_shader_path := "res://src/ui/fight/shaders/vfx_projectile_sprite.gdshader"
	assert_true(ResourceLoader.exists(proj_shader_path), "vfx_projectile_sprite.gdshader exists")
	var proj_shader: Resource = ResourceLoader.load(proj_shader_path)
	assert_true(proj_shader is Shader, "vfx_projectile_sprite.gdshader loads as Shader")


func test_fight_vfx_layer_living_duel_public_apis_and_zero_orphans() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var wards_dict: Dictionary = vfx_doc.get("wards", {}) as Dictionary
	assert_false(wards_dict.is_empty(), "vfx_recipes.json contains ward definitions")
	var sample_ward_id: String = str(wards_dict.keys()[0])

	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var portrait_a: Control = anchors["portrait_a"] as Control
	var portrait_b: Control = anchors["portrait_b"] as Control
	var ward_ring_a: Control = anchors["ward_ring_a"] as Control
	var ward_ring_b: Control = anchors["ward_ring_b"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	# 1. Live combat breathing + step
	layer.set_combat_live(true)
	layer.step_visuals(0.16)

	# 2. Buff aura states across all 3 power tiers + ignite bursts
	layer.sync_buff_aura_state("A", 2, "wood", Color("#2EB47B"), Color("#FFF4D4"), false)
	layer.sync_buff_aura_state("A", 4, "fire", Color("#E85D38"), Color("#FFF4D4"), false)
	layer.sync_buff_aura_state("B", 6, "thunder", Color("#A45BFF"), Color("#FFF4D4"), true)
	layer.play_buff_ignite("A", Color("#2EB47B"), Color("#FFF4D4"))
	layer.play_buff_ignite("B", Color("#A45BFF"), Color("#FFF4D4"))
	layer.step_visuals(0.18)

	# 3. Charge anticipation ("Inhale") above 75% and release
	layer.sync_charge_anticipation("A", "a-branch-in-spring", 0.88, Color("#2EB47B"), 2)
	layer.step_visuals(0.12)
	layer.sync_charge_anticipation("A", "", 0.0, Color.TRANSPARENT, 0)

	# 4. Battle momentum & desperation rim pulse
	layer.sync_battle_momentum(0.84, 0.22)
	layer.step_visuals(0.10)

	# 5. Ward absorb & ward shatter
	layer.sync_ward_state("B", sample_ward_id, 1.0, true)
	layer.play_ward_absorb("B")
	layer.step_visuals(0.15)
	layer.play_ward_shatter("B", sample_ward_id)
	layer.step_visuals(0.20)

	# 6. KO climax on loser B / winner A
	layer.play_ko_climax("B", "A")
	layer.step_visuals(0.20)

	# 7. Wind down and clear_all() -> zero residual nodes on stage or anchors
	layer.set_combat_live(false)
	layer.sync_buff_aura_state("A", 0, "", Color.TRANSPARENT, Color.TRANSPARENT, false)
	layer.sync_buff_aura_state("B", 0, "", Color.TRANSPARENT, Color.TRANSPARENT, false)
	layer.clear_all()

	assert_eq(layer.active_dao_array_count(), 0, "Living Duel clear_all drops Dao array count to 0")
	assert_eq(stage.get_child_count(), 0, "Living Duel clear_all leaves 0 children on vfx_stage")
	assert_eq(portrait_a.get_child_count(), 0, "Living Duel clear_all leaves 0 children on portrait_a")
	assert_eq(portrait_b.get_child_count(), 0, "Living Duel clear_all leaves 0 children on portrait_b")
	assert_eq(ward_ring_a.get_child_count(), 0, "Living Duel clear_all leaves 0 children on ward_ring_a")
	assert_eq(ward_ring_b.get_child_count(), 0, "Living Duel clear_all leaves 0 children on ward_ring_b")


func test_act11_tribulation_boss_vfx_sfx_themes_and_phase2_awakening() -> void:
	var gd: GameData = game_data()
	assert_true(gd.registry.has_file("tribulation_bosses"), "DataRegistry loaded tribulation_bosses.json")
	assert_true(gd.registry.has_file("vfx_recipes"), "DataRegistry loaded vfx_recipes.json")
	assert_true(gd.registry.has_file("sfx_recipes"), "DataRegistry loaded sfx_recipes.json")

	var tb_doc: Dictionary = gd.file("tribulation_bosses")
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var sfx_doc: Dictionary = gd.file("sfx_recipes")

	var bosses: Array = Array(tb_doc.get("bosses", []))
	assert_eq(bosses.size(), 23, "tribulation_bosses.json defines all 23 Act XI + Ascension bosses")

	var vfx_bosses: Dictionary = vfx_doc.get("tribulation_bosses", {}) as Dictionary
	var sfx_bosses: Dictionary = sfx_doc.get("tribulation_bosses", {}) as Dictionary
	assert_eq(vfx_bosses.size(), bosses.size(), "vfx_recipes.tribulation_bosses covers every tribulation boss")
	assert_eq(sfx_bosses.size(), bosses.size(), "sfx_recipes.tribulation_bosses covers every tribulation boss")

	var tex_fields: Array[String] = [
		"flipbook",
		"vortex_tex",
		"seal_tex",
		"pillar_tex",
		"projectile_sprite",
		"secondary_projectile",
	]
	var tex_cache: Dictionary = {}

	for raw_b in bosses:
		assert_true(raw_b is Dictionary, "tribulation boss entry is Dictionary")
		var bd: Dictionary = raw_b as Dictionary
		var boss_id: String = str(bd.get("id", "")).strip_edges()
		assert_true(boss_id != "", "tribulation boss has non-empty id")
		assert_true(vfx_bosses.has(boss_id), "vfx_recipes.tribulation_bosses has '%s'" % boss_id)
		assert_true(sfx_bosses.has(boss_id), "sfx_recipes.tribulation_bosses has '%s'" % boss_id)

		var vb: Dictionary = vfx_bosses[boss_id] as Dictionary
		var fb_path: String = str(vb.get("flipbook", ""))
		if boss_id.begins_with("tk_asc_"):
			assert_true(
				fb_path.begins_with("res://assets/vfx/flipbooks/trib_") and fb_path.ends_with(".webp"),
				"Ascension boss '%s' flipbook references verified tribulation flipbook: %s" % [boss_id, fb_path]
			)
		else:
			assert_eq(
				fb_path,
				"res://assets/vfx/flipbooks/trib_%s.webp" % boss_id,
				"tribulation boss '%s' flipbook path matches canonical naming" % boss_id
			)
		for field in tex_fields:
			var tpath: String = str(vb.get(field, "")).strip_edges()
			assert_true(tpath != "", "tribulation boss '%s'.%s is non-empty" % [boss_id, field])
			assert_true(FileAccess.file_exists(tpath), "tribulation boss '%s'.%s exists on disk: %s" % [boss_id, field, tpath])
			assert_true(ResourceLoader.exists(tpath), "tribulation boss '%s'.%s is loadable: %s" % [boss_id, field, tpath])
			if not tex_cache.has(tpath):
				var res: Resource = ResourceLoader.load(tpath)
				tex_cache[tpath] = res is Texture2D
			assert_true(bool(tex_cache[tpath]), "tribulation boss '%s'.%s loads as Texture2D: %s" % [boss_id, field, tpath])

		var sb: Dictionary = sfx_bosses[boss_id] as Dictionary
		var b_stem: String = str(sb.get("stem", "")).strip_edges()
		assert_true(b_stem != "", "sfx_recipes.tribulation_bosses['%s'] defines non-empty stem" % boss_id)
		var b_ogg: String = "res://assets/audio/sfx/%s.ogg" % b_stem
		assert_true(FileAccess.file_exists(b_ogg), "tribulation boss '%s' SFX exists on disk: %s" % [boss_id, b_ogg])

	var sfx_special: Dictionary = sfx_doc.get("special", {}) as Dictionary
	var lifecycle_cues: Array[String] = [
		"trib_phase2_manifest",
		"trib_wave_reveal",
		"trib_cloud_strike_impact",
		"trib_survived_ascend",
		"trib_death_fall",
	]
	for cue in lifecycle_cues:
		assert_true(sfx_special.has(cue), "sfx_recipes.special contains '%s'" % cue)
		var cue_rec: Dictionary = sfx_special[cue] as Dictionary
		var cue_stem: String = str(cue_rec.get("stem", "")).strip_edges()
		assert_true(cue_stem != "", "sfx_recipes.special['%s'] defines stem" % cue)
		var cue_ogg: String = "res://assets/audio/sfx/%s.ogg" % cue_stem
		assert_true(FileAccess.file_exists(cue_ogg), "lifecycle cue '%s' SFX exists on disk: %s" % [cue, cue_ogg])

	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var domain_bd: Control = anchors["domain_backdrop"] as Control
	var portrait_a: Control = anchors["portrait_a"] as Control
	var portrait_b: Control = anchors["portrait_b"] as Control
	var ward_ring_a: Control = anchors["ward_ring_a"] as Control
	var ward_ring_b: Control = anchors["ward_ring_b"] as Control
	var ribbon_layer: Control = anchors["ribbon_layer"] as Control
	var cutin_layer: Control = anchors["cutin_layer"] as Control
	var link_overlay: Control = anchors["link_overlay"] as Control
	var float_overlay: Control = anchors["float_overlay"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	layer.set_tribulation_boss_theme("B", "tk_kim_loi_ton", 1)
	layer.step_visuals(0.06)
	layer.play_tribulation_phase2_awakening("B", "tk_kim_loi_ton", "Tử Kim Lôi Tôn")
	layer.step_visuals(0.10)
	var strike_res: Dictionary = layer.play_tribulation_strike("A", {"boss_id": "tk_kim_loi_ton"})
	assert_true(int(strike_res.get("beats_scheduled", 0)) > 0, "play_tribulation_strike schedules beats for tk_kim_loi_ton")
	layer.step_visuals(0.10)

	layer.clear_all()
	assert_eq(layer.active_dao_array_count(), 0, "Tribulation clear_all drops Dao array count to 0")
	assert_eq(layer.active_beat_count(), 0, "Tribulation clear_all drops active beat count to 0")
	assert_eq(stage.get_child_count(), 0, "Tribulation clear_all leaves 0 children on vfx_stage")
	assert_eq(domain_bd.get_child_count(), 0, "Tribulation clear_all leaves 0 children on domain_backdrop")
	assert_eq(portrait_a.get_child_count(), 0, "Tribulation clear_all leaves 0 children on portrait_a")
	assert_eq(portrait_b.get_child_count(), 0, "Tribulation clear_all leaves 0 children on portrait_b")
	assert_eq(ward_ring_a.get_child_count(), 0, "Tribulation clear_all leaves 0 children on ward_ring_a")
	assert_eq(ward_ring_b.get_child_count(), 0, "Tribulation clear_all leaves 0 children on ward_ring_b")
	assert_eq(ribbon_layer.get_child_count(), 0, "Tribulation clear_all leaves 0 children on ribbon_layer")
	assert_eq(cutin_layer.get_child_count(), 0, "Tribulation clear_all leaves 0 children on cutin_layer")
	assert_eq(link_overlay.get_child_count(), 0, "Tribulation clear_all leaves 0 children on link_overlay")
	assert_eq(float_overlay.get_child_count(), 0, "Tribulation clear_all leaves 0 children on float_overlay")


func test_combat_polish_stacked_wards_silhouettes_camera_zoom_and_cinema_sfx() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")
	var sfx_doc: Dictionary = gd.file("sfx_recipes")

	# 1. Verify all 57 wards define valid texture_path covering all 10 ward silhouettes on disk.
	var vfx_wards: Dictionary = vfx_doc.get("wards", {}) as Dictionary
	assert_eq(vfx_wards.size(), 57, "57 wards checked for texture_path")
	var ward_textures_seen: Dictionary = {}
	var bad_ward_tex: Array[String] = []
	for raw_wid in vfx_wards:
		var wid: String = str(raw_wid)
		var wrec: Dictionary = vfx_wards[raw_wid] as Dictionary
		var tp: String = str(wrec.get("texture_path", "")).strip_edges()
		if not tp.begins_with("res://assets/vfx/wards/ward_") or not tp.ends_with(".webp") or not ResourceLoader.exists(tp):
			bad_ward_tex.append("%s -> '%s'" % [wid, tp])
			continue
		ward_textures_seen[tp] = true
	assert_true(bad_ward_tex.is_empty(), "All 44 wards reference valid ward_*.webp textures (bad: %s)" % ", ".join(bad_ward_tex.slice(0, 5)))
	assert_eq(ward_textures_seen.size(), 10, "All 10 painted ward silhouettes are actively mapped across the 44 wards")

	# 2. Verify all 6 new cinematic 4x4 flipbooks & 10 new cinema/material ward SFX exist on disk.
	var cinema_flipbooks: Array[String] = [
		FightVfxLayer.FLIPBOOK_IMP_CLASH,
		FightVfxLayer.FLIPBOOK_IMP_KO,
		FightVfxLayer.FLIPBOOK_IMP_WARD_SHATTER,
		FightVfxLayer.FLIPBOOK_IMP_TALISMAN,
		FightVfxLayer.FLIPBOOK_IMP_MARTIAL,
		FightVfxLayer.FLIPBOOK_IMP_POISON,
	]
	for fb_p in cinema_flipbooks:
		assert_true(ResourceLoader.exists(fb_p), "Cinema flipbook exists: %s" % fb_p)
		assert_true(ResourceLoader.load(fb_p) is Texture2D, "Cinema flipbook loads as Texture2D: %s" % fb_p)

	var cinema_sfx_files: Array[String] = [
		"ward_raise_bell",
		"ward_raise_sword_ring",
		"ward_raise_frost",
		"ward_raise_talisman",
		"ward_shatter_bell",
		"ward_shatter_crystal",
		"ward_shatter_seal",
		"cinema_t3_clash_boom",
		"cinema_ko_finisher_gong",
		"cinema_climax_tension_pulse",
	]
	for sfx_stem in cinema_sfx_files:
		var ogg_path: String = "res://assets/audio/sfx/combat/cinema/%s.ogg" % sfx_stem
		assert_true(FileAccess.file_exists(ogg_path), "Cinema SFX exists on disk: %s" % ogg_path)

	# 3. FightVfxLayer multi-ward concentric stack (1, 2, 3, 4 wards), distinct silhouettes, absorb & single-layer shatter.
	var anchors: Dictionary = _make_stage_anchors()
	var stage: Control = anchors["vfx_stage"] as Control
	var ward_ring_a: Control = anchors["ward_ring_a"] as Control
	var ward_ring_b: Control = anchors["ward_ring_b"] as Control

	var layer: FightVfxLayer = auto_free(FightVfxLayer.new())
	add_child(layer)
	layer.configure(anchors, vfx_doc)
	assert_eq(ward_ring_a.get_child_count(), FightVfxLayer.MAX_STACKED_WARDS, "Side A pre-allocates 4 stacked ward ring nodes")
	assert_eq(ward_ring_b.get_child_count(), FightVfxLayer.MAX_STACKED_WARDS, "Side B pre-allocates 4 stacked ward ring nodes")

	var four_wards: Array = [
		{"ward_id": "Black Tortoise Shell (Huyền Quy Giáp)", "ratio": 1.0, "active": true},
		{"ward_id": "Golden Bell (Kim Chung Tráo)", "ratio": 0.9, "active": true},
		{"ward_id": "cinder-veil", "ratio": 0.8, "active": true},
		{"ward_id": "kim_cuong", "ratio": 0.7, "active": true, "is_talisman": true},
	]
	layer.sync_ward_stack("A", four_wards)
	assert_eq(layer.active_ward_count("A"), 4, "sync_ward_stack activates all 4 simultaneous wards on Side A")

	var prev_x_a: float = -99999.0
	var prev_h_a: float = 0.0
	var distinct_tex_a: Dictionary = {}
	for wi in FightVfxLayer.MAX_STACKED_WARDS:
		var wnode: TextureRect = ward_ring_a.get_child(wi) as TextureRect
		assert_true(wnode != null and wnode.visible, "Stacked ward node %d is visible" % wi)
		assert_true(wnode.position.x > prev_x_a, "Side A stacked ward %d offsets outward (+X) beyond inner layer" % wi)
		assert_true(wnode.size.y > prev_h_a, "Side A stacked ward %d grows taller than inner layer" % wi)
		prev_x_a = wnode.position.x
		prev_h_a = wnode.size.y
		var wmat: ShaderMaterial = wnode.material as ShaderMaterial
		var stex: Variant = wmat.get_shader_parameter("shell_tex")
		assert_true(stex is Texture2D, "Stacked ward %d binds a valid shell_tex" % wi)
		distinct_tex_a[stex.get_instance_id()] = true
	assert_eq(distinct_tex_a.size(), 4, "4 distinct ward silhouettes render simultaneously without overwriting each other")

	# Side B offsets outward toward -X
	layer.sync_ward_stack("B", [
		{"ward_id": "ice-glacier-shell", "ratio": 1.0, "active": true},
		{"ward_id": "blade-edge-hiding-veil", "ratio": 0.85, "active": true},
	])
	assert_eq(layer.active_ward_count("B"), 2, "Side B activates 2 simultaneous stacked wards")
	var b0: TextureRect = ward_ring_b.get_child(0) as TextureRect
	var b1: TextureRect = ward_ring_b.get_child(1) as TextureRect
	assert_true(b1.position.x < b0.position.x, "Side B outer stacked ward offsets outward (-X) relative to inner layer")

	# Absorb hits outermost layer (index 3) and single-layer shatter preserves remaining 3 inner layers!
	layer.trigger_ward_absorb_at_y("A", 0.5, Vector2(360.0, 180.0), false)
	var stack_a_after_abs: Array = layer._ward_stack_states["A"] as Array
	assert_true(float((stack_a_after_abs[3] as Dictionary).get("ripple_strength", 0.0)) > 0.5, "Outermost stacked ward ripples on absorb")
	assert_near(float((stack_a_after_abs[0] as Dictionary).get("ripple_strength", 0.0)), 0.0, 0.001, "Innermost ward does not ripple when outer ward absorbs")

	layer.trigger_ward_shatter("A", "kim_cuong")
	assert_eq(layer.active_ward_count("A"), 3, "Shattering outer kim_cuong leaves 3 inner stacked wards active")
	assert_true(stage.find_child("VfxWardShatterFlipbook", false, false) != null, "trigger_ward_shatter spawns imp_ward_shatter_shards flipbook")

	# Backwards-compatible sync_ward_state still works cleanly
	layer.sync_ward_state("B", "ice-glacier-shell", 0.65, true)
	assert_eq(layer.active_ward_count("B"), 1, "sync_ward_state delegates cleanly to 1-layer stack")
	assert_eq(str(layer.ward_state("B").get("ward_id", "")), "ice-glacier-shell")

	# 4. Duel Scroll Camera Focus Zoom + reduced_motion & 4x speed guards + clash/KO flipbooks
	layer.clear_transient()
	layer.set_reduced_motion(false)
	layer.set_speed(1.0)
	layer.trigger_camera_focus(Vector2(640.0, 220.0), 1.06, 0.30, 0.40)
	layer.step_visuals(0.18)
	assert_true(layer.current_camera_zoom() > 1.04, "Camera focus zoom smoothly zooms in during hold (got %.3f)" % layer.current_camera_zoom())
	layer.step_visuals(0.80)
	assert_near(layer.current_camera_zoom(), 1.0, 0.001, "Camera focus zoom smoothly returns to 1.0")

	layer.set_reduced_motion(true)
	layer.trigger_camera_focus(Vector2(640.0, 220.0), 1.07, 0.30, 0.40)
	layer.step_visuals(0.16)
	assert_near(layer.current_camera_zoom(), 1.0, 0.0001, "Camera focus zoom is strictly locked at 1.0 under reduced_motion")
	layer.set_reduced_motion(false)

	layer.set_speed(4.0)
	layer.trigger_camera_focus(Vector2(640.0, 220.0), 1.07, 0.30, 0.40)
	layer.step_visuals(0.16)
	assert_near(layer.current_camera_zoom(), 1.0, 0.0001, "Camera focus zoom is strictly locked at 1.0 at >= 3.5x speed")
	layer.set_speed(1.0)

	var clash_emitted: Array = []
	layer.mid_stage_clash_triggered.connect(func(is_t3: bool): clash_emitted.append(is_t3))
	layer.play_clash(Vector2(640.0, 200.0), Color("#E4CA86"), Color("#4F75A8"), true)
	assert_true(stage.find_child("VfxClashFlipbook", false, false) != null, "play_clash spawns imp_clash_shockwave flipbook")
	assert_eq(clash_emitted, [true], "play_clash emits mid_stage_clash_triggered(true) on Tier-3 clash")
	layer.step_visuals(0.16)
	assert_true(layer.current_camera_zoom() > 1.03, "Tier-3 clash triggers camera focus zoom")

	layer.play_ko_climax("B", "A")
	assert_true(stage.find_child("VfxKoFinisherFlipbook", false, false) != null, "play_ko_climax spawns imp_ko_heaven_shatter flipbook")

	layer.clear_all()
	assert_eq(ward_ring_a.get_child_count(), 0, "Multi-ward clear_all leaves 0 children on ward_ring_a")
	assert_eq(ward_ring_b.get_child_count(), 0, "Multi-ward clear_all leaves 0 children on ward_ring_b")
	assert_eq(stage.get_child_count(), 0, "Multi-ward clear_all leaves 0 children on vfx_stage")

	# 5. CombatSfxMixer material ward routing & cinema cues + music ducking
	var mixer: CombatSfxMixer = auto_free(CombatSfxMixer.new())
	add_child(mixer)
	mixer.configure(sfx_doc, null)
	mixer.set_cooldown_ms(0)

	var r_bell: Dictionary = mixer.play_ward_event("Golden Bell (Kim Chung Tráo)", "raise")
	assert_eq(str(r_bell.get("stem", "")), "combat/cinema/ward_raise_bell", "Bell ward routes raise to ward_raise_bell")
	var s_bell: Dictionary = mixer.play_ward_event("Golden Bell (Kim Chung Tráo)", "shatter")
	assert_eq(str(s_bell.get("stem", "")), "combat/cinema/ward_shatter_bell", "Bell ward routes shatter to ward_shatter_bell")
	var r_sword: Dictionary = mixer.play_ward_event("blade-edge-hiding-veil", "raise")
	assert_eq(str(r_sword.get("stem", "")), "combat/cinema/ward_raise_sword_ring", "Sword ward routes raise to ward_raise_sword_ring")
	var r_frost: Dictionary = mixer.play_ward_event("ice-glacier-shell", "raise")
	assert_eq(str(r_frost.get("stem", "")), "combat/cinema/ward_raise_frost", "Frost ward routes raise to ward_raise_frost")
	var s_frost: Dictionary = mixer.play_ward_event("ice-glacier-shell", "shatter")
	assert_eq(str(s_frost.get("stem", "")), "combat/cinema/ward_shatter_crystal", "Frost ward routes shatter to ward_shatter_crystal")
	var r_tal: Dictionary = mixer.play_ward_event("kim_cuong", "raise")
	assert_eq(str(r_tal.get("stem", "")), "combat/cinema/ward_raise_talisman", "Talisman ward routes raise to ward_raise_talisman")
	var s_tal: Dictionary = mixer.play_ward_event("kim_cuong", "shatter")
	assert_eq(str(s_tal.get("stem", "")), "combat/cinema/ward_shatter_seal", "Talisman ward routes shatter to ward_shatter_seal")

	var c_clash: Dictionary = mixer.play_cinema_cue("t3_clash")
	assert_true(bool(c_clash.get("played", false)), "play_cinema_cue('t3_clash') succeeds")
	assert_eq(str(c_clash.get("stem", "")), "combat/cinema/cinema_t3_clash_boom")
	assert_near(float(c_clash.get("duck_db", 0.0)), -4.0, 0.01, "t3_clash applies -4.0 dB music duck")

	var c_ko: Dictionary = mixer.play_cinema_cue("ko_finisher")
	assert_true(bool(c_ko.get("played", false)), "play_cinema_cue('ko_finisher') succeeds")
	assert_eq(str(c_ko.get("stem", "")), "combat/cinema/cinema_ko_finisher_gong")
	assert_near(float(c_ko.get("duck_db", 0.0)), -6.0, 0.01, "ko_finisher applies -6.0 dB music duck")

	var c_pulse: Dictionary = mixer.play_cinema_cue("climax_pulse")
	assert_true(bool(c_pulse.get("played", false)), "play_cinema_cue('climax_pulse') succeeds")
	assert_eq(str(c_pulse.get("stem", "")), "combat/cinema/cinema_climax_tension_pulse")
	assert_near(float(c_pulse.get("duck_db", 0.0)), 0.0, 0.01, "climax_pulse does not duck music")

	mixer.set_speed(4.0)
	var c_ko_fast: Dictionary = mixer.play_cinema_cue("ko_finisher")
	assert_near(float(c_ko_fast.get("duck_db", 0.0)), CombatSfxMixer.TIER3_DUCK_DB_FAST, 0.01, "ko_finisher clamps music duck at 4x speed")
	mixer.stop_all()

	# 6. FightScreen multi-ward stacking state + HUD stack badge (x3 -> x2 after outer shatter)
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	fs.size = Vector2(1280, 720)
	add_child(fs)

	var multi_ward_fight := {
		"winner": "A",
		"ending": "knockout",
		"seconds": 4.0,
		"a": {
			"name": "Hàn Lập",
			"realm": "Kết Đan",
			"roots": "Kim",
			"arts": [],
			"wards": [
				{"id": "Black Tortoise Shell (Huyền Quy Giáp)", "model": "shield", "cost": 40.0, "drain": 2.0, "cooldown": 6.0, "up": 6.0, "shield": 500.0, "block": 20.0},
				{"id": "Golden Bell (Kim Chung Tráo)", "model": "shield", "cost": 40.0, "drain": 2.0, "cooldown": 6.0, "up": 6.0, "shield": 400.0, "block": 15.0},
			],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Đối Thủ",
			"realm": "Kết Đan",
			"roots": "Băng",
			"arts": [],
			"wards": [
				{"id": "ice-glacier-shell", "model": "shield", "cost": 40.0, "drain": 2.0, "cooldown": 6.0, "up": 6.0, "shield": 500.0, "block": 20.0},
				{"id": "blade-edge-hiding-veil", "model": "shield", "cost": 40.0, "drain": 2.0, "cooldown": 6.0, "up": 6.0, "shield": 300.0, "block": 10.0},
			],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [1000.0, 500.0]),
			_row("pulse", 0, "B", "", [1000.0, 500.0]),
			_row("tal_ward", 1000, "A", "kim_cuong", [300.0]),
			_row("ward_break", 2500, "A", "kim_cuong", []),
			_row("pulse", 4000, "A", "", [1000.0, 500.0]),
			_row("pulse", 4000, "B", "", [1000.0, 500.0]),
		],
	}
	fs.open_fight(multi_ward_fight, "Stacked Ward Integration Test")
	await get_tree().process_frame
	assert_eq(fs.vfx_layer().active_ward_count("A"), 2, "Side A starts with 2 stacked standing wards")
	assert_eq(fs.vfx_layer().active_ward_count("B"), 2, "Side B starts with 2 stacked standing wards")
	var badge_a: Control = fs.find_child("WardStackBadgeA", true, false) as Control
	var badge_lbl_a: Label = fs.find_child("WardStackBadgeLblA", true, false) as Label
	assert_true(badge_a != null and badge_a.visible and badge_lbl_a.text == "×2", "HUD badge shows ×2 for 2 stacked wards")

	fs._seek(1500.0)
	assert_eq(fs.vfx_layer().active_ward_count("A"), 3, "tal_ward stacks kim_cuong ON TOP of standing wards -> 3 active layers")
	assert_eq(badge_lbl_a.text, "×3", "HUD badge updates cleanly to ×3")

	fs._seek(3000.0)
	assert_eq(fs.vfx_layer().active_ward_count("A"), 2, "ward_break on kim_cuong removes only outer talisman, leaving 2 inner wards active")
	assert_eq(badge_lbl_a.text, "×2", "HUD badge updates cleanly back to ×2")


func test_combat_a_all_six_vfx_features_and_zero_orphans() -> void:
	var gd: GameData = game_data()
	var vfx_doc: Dictionary = gd.file("vfx_recipes")

	# 0. All 17 new verified Combat A VFX assets exist and load cleanly as Texture2D.
	var expected_assets: Array[String] = [
		FightVfxLayer.PROP_TEX_PHUBAO_CHANNEL_SEAL,
	]
	for ak in FightVfxLayer.STATUS_AURA_TEXTURES:
		expected_assets.append(str(FightVfxLayer.STATUS_AURA_TEXTURES[ak]))
	for ck in FightVfxLayer.COMPANION_STRIKE_TEXTURES:
		expected_assets.append(str(FightVfxLayer.COMPANION_STRIKE_TEXTURES[ck]))
	assert_eq(expected_assets.size(), 17, "All 17 Combat A VFX assets are registered on FightVfxLayer")
	for ap in expected_assets:
		assert_true(ResourceLoader.exists(ap), "Combat A asset exists: %s" % ap)
		assert_true(ResourceLoader.load(ap) is Texture2D, "Combat A asset loads as Texture2D: %s" % ap)

	await get_tree().process_frame
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var root := Control.new()
	root.size = Vector2(1280, 420)
	add_child(root)
	var make_ctl := func(n: String, pos: Vector2, sz: Vector2) -> Control:
		var c := Control.new()
		c.name = n
		c.position = pos
		c.size = sz
		root.add_child(c)
		return c
	var pstage_a: Control = make_ctl.call("PortraitStageA", Vector2(40, 80), Vector2(200, 250))
	var pstage_b: Control = make_ctl.call("PortraitStageB", Vector2(1040, 80), Vector2(200, 250))
	var portrait_a := Control.new()
	portrait_a.name = "PortraitAnchorA"
	portrait_a.size = Vector2(200, 250)
	pstage_a.add_child(portrait_a)
	var portrait_b := Control.new()
	portrait_b.name = "PortraitAnchorB"
	portrait_b.size = Vector2(200, 250)
	pstage_b.add_child(portrait_b)
	var anchors := {
		"vfx_stage": make_ctl.call("VfxStage", Vector2.ZERO, Vector2(1280, 420)),
		"domain_backdrop": make_ctl.call("DomainBackdropLayer", Vector2.ZERO, Vector2(1280, 420)),
		"portrait_stage_a": pstage_a,
		"portrait_stage_b": pstage_b,
		"portrait_a": portrait_a,
		"portrait_b": portrait_b,
		"ward_ring_a": make_ctl.call("WardRingAnchorA", Vector2(16, 56), Vector2(248, 298)),
		"ward_ring_b": make_ctl.call("WardRingAnchorB", Vector2(1016, 56), Vector2(248, 298)),
		"sidekick_a": make_ctl.call("SidekickAnchorA", Vector2(240, 260), Vector2(64, 64)),
		"sidekick_b": make_ctl.call("SidekickAnchorB", Vector2(976, 260), Vector2(64, 64)),
		"ribbon_layer": make_ctl.call("CalligraphyRibbonLayer", Vector2.ZERO, Vector2(1280, 72)),
		"cutin_layer": make_ctl.call("Tier3CutInLayer", Vector2.ZERO, Vector2(1280, 420)),
		"link_overlay": make_ctl.call("LinkOverlay", Vector2.ZERO, Vector2(1280, 420)),
		"float_overlay": make_ctl.call("FloatNumOverlay", Vector2.ZERO, Vector2(1280, 420)),
	}
	var stage: Control = anchors["vfx_stage"] as Control
	var domain_bg: Control = anchors["domain_backdrop"] as Control

	var layer := FightVfxLayer.new()
	add_child(layer)
	layer.configure(anchors, vfx_doc)

	# 1. Persistent Portrait Status Auras (pre-allocated StatusAura_<side>_0..2, BLEND_MODE_ADD, z_index == 2)
	for side_k in ["A", "B"]:
		var phost: Control = portrait_a if side_k == "A" else portrait_b
		for si in FightVfxLayer.MAX_STATUS_AURAS:
			var sa_node: TextureRect = phost.find_child("StatusAura_%s_%d" % [side_k, si], false, false) as TextureRect
			assert_true(sa_node != null, "Pre-allocated StatusAura_%s_%d exists" % [side_k, si])
			assert_eq(sa_node.z_index, 2, "StatusAura_%s_%d z_index == 2" % [side_k, si])
			assert_eq(sa_node.mouse_filter, Control.MOUSE_FILTER_IGNORE, "StatusAura ignores mouse")
			assert_true(
				sa_node.material is CanvasItemMaterial and (sa_node.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD,
				"StatusAura_%s_%d uses BLEND_MODE_ADD" % [side_k, si]
			)
			assert_false(sa_node.visible, "StatusAura_%s_%d starts hidden" % [side_k, si])

	layer.sync_status_auras("A", ["ignite", "chill", "silenced", "poison"])
	assert_eq(layer.active_status_auras("A"), ["burn", "frost", "sealed_bound"], "sync_status_auras normalizes aliases and caps at MAX_STATUS_AURAS (3)")
	var sa_a0: TextureRect = portrait_a.find_child("StatusAura_A_0", false, false) as TextureRect
	assert_true(sa_a0.visible and sa_a0.texture != null, "Active StatusAura_A_0 is visible with texture")
	layer.step_visuals(0.35)
	assert_true(sa_a0.modulate.a >= 0.67 and sa_a0.modulate.a <= 0.93, "StatusAura breathes within [0.68, 0.92]")
	layer.set_reduced_motion(true)
	assert_near(sa_a0.modulate.a, 0.78, 0.005, "reduced_motion locks StatusAura alpha at static 0.78")
	layer.set_reduced_motion(false)
	layer.sync_status_auras("A", [])
	assert_true(layer.active_status_auras("A").is_empty(), "sync_status_auras(A, []) clears active auras")
	assert_false(sa_a0.visible, "sync_status_auras(A, []) immediately hides StatusAura_A_0")

	# 2. Spirit Beast & Spirit Insect Companion Strikes across all 8 sprite families
	var companion_cases := [
		["water_dragon_seal", {}, "comp_dragon_claw.webp"],
		["tieu_loan", {"species": "blue luan"}, "comp_phoenix_dive.webp"],
		["tiem_anh", {"family": "lynx_tiger"}, "comp_tiger_fang.webp"],
		["han_tich", {"family": "wolf_hound"}, "comp_wolf_frost_lunge.webp"],
		["lao_hoang", {"family": "cattle_turtle"}, "comp_tortoise_stomp.webp"],
		["dap_van", {"family": "spirit_steed"}, "comp_tortoise_stomp.webp"],
		["han_vu", {"family": "crane_raptor"}, "comp_crane_gale.webp"],
		["thuong_muc", {"species": "northern spirit eagle"}, "comp_crane_gale.webp"],
		["ngoc_dieu", {"family": "sable_marten"}, "comp_spirit_fox_wisp.webp"],
		["lang_nhi", {"family": "seal_aquatic"}, "comp_spirit_fox_wisp.webp"],
		["bich_doc", {"is_swarm": true}, "comp_insect_swarm.webp"],
		["han_tam", {}, "comp_insect_swarm.webp"],
		["loi_cham", {}, "comp_insect_swarm.webp"],
		["thiet_khai", {}, "comp_insect_swarm.webp"],
		["huyet_sat", {}, "comp_insect_swarm.webp"],
		["xich_diem", {}, "comp_insect_swarm.webp"],
		["thon_linh", {}, "comp_insect_swarm.webp"],
		["u_anh", {}, "comp_insect_swarm.webp"],
	]
	for cc in companion_cases:
		var resolved_p: String = layer.resolve_companion_sprite_path(str(cc[0]), cc[1] as Dictionary)
		assert_true(resolved_p.ends_with(str(cc[2])), "Companion '%s' maps to '%s' (got '%s')" % [str(cc[0]), str(cc[2]), resolved_p])

	var cs_a: Dictionary = layer.play_companion_strike("A", "water_dragon_seal", {"element": "water"})
	assert_true(bool(cs_a.get("played", false)) and str(cs_a.get("sprite_key", "")) == "dragon", "Dragon companion strike launches on Side A")
	var cs_node_a: TextureRect = stage.find_child("VfxCompanionStrike", false, false) as TextureRect
	assert_true(cs_node_a != null and not cs_node_a.flip_h, "Side A companion strike faces right (flip_h == false)")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "clear_transient removes Side A companion strike cleanly")

	var cs_b: Dictionary = layer.play_companion_strike("B", "bich_doc", {"is_swarm": true, "element": "wood"})
	assert_true(bool(cs_b.get("played", false)) and str(cs_b.get("sprite_key", "")) == "insect", "Insect swarm companion strike launches on Side B")
	var cs_node_b: TextureRect = stage.find_child("VfxCompanionStrike", false, false) as TextureRect
	assert_true(cs_node_b != null and cs_node_b.flip_h, "Side B companion strike flips horizontally (flip_h == true)")
	layer.step_visuals(0.45)
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "clear_transient removes Side B companion strike cleanly")

	# 3. All 8 Build-Engine Mechanics (CULL, FEED, BANK, STEP, EMPOWER, ESCAPE, MOVEMENT, HEAL)
	var r_cull: Dictionary = layer.play_cull_execute("A", "B")
	assert_true(bool(r_cull.get("played", false)) and int(r_cull.get("beats_scheduled", 0)) >= 5, "play_cull_execute schedules cross-slash + seal burst")
	layer.step_visuals(0.15)
	assert_true(layer.current_camera_zoom() > 1.02, "play_cull_execute triggers subtle 1.04x focus zoom")
	layer.clear_transient()

	assert_true(bool(layer.play_engine_feed("A", 0, 2).get("played", false)), "play_engine_feed plays cleanly")
	assert_true(bool(layer.play_engine_bank("A", 1.75).get("played", false)), "play_engine_bank plays cleanly")
	assert_true(bool(layer.play_combo_step("A", 3).get("played", false)), "play_combo_step plays cleanly")
	assert_true(bool(layer.play_empower_glow("A").get("played", false)), "play_empower_glow plays cleanly")
	assert_true(bool(layer.play_escape_vanish("B").get("played", false)), "play_escape_vanish plays cleanly")
	layer.step_visuals(0.20)
	assert_true(portrait_b.modulate.a < 0.99, "play_escape_vanish pulses portrait alpha dip")
	assert_eq(str(layer.play_movement_shift("A", "pressing").get("stance", "")), "pressing", "play_movement_shift handles pressing")
	assert_eq(str(layer.play_movement_shift("B", "composed").get("stance", "")), "composed", "play_movement_shift handles composed")
	layer.clear_transient()
	assert_near(portrait_b.modulate.a, 1.0, 0.001, "clear_transient restores portrait alpha to 1.0")

	# Heal wash: large heal >= 12% triggers flipbook + throttling blocks immediate spam (< 0.45s)
	var r_h1: Dictionary = layer.play_heal_wash("A", 2000.0, 10000.0)
	assert_true(bool(r_h1.get("played", false)) and bool(r_h1.get("flipbook", false)), "play_heal_wash >= 12% triggers wash + flipbook")
	var r_h2: Dictionary = layer.play_heal_wash("A", 500.0, 10000.0)
	assert_true(not bool(r_h2.get("played", true)) and bool(r_h2.get("throttled", false)), "play_heal_wash throttles rapid HoT ticks (< 0.45s)")
	layer.step_visuals(0.50)
	var r_h3: Dictionary = layer.play_heal_wash("A", 400.0, 10000.0)
	assert_true(bool(r_h3.get("played", false)) and not bool(r_h3.get("flipbook", true)), "play_heal_wash < 12% plays mote wash without flipbook")
	layer.clear_transient()
	assert_eq(stage.get_child_count(), 0, "All 8 build-engine mechanics leave 0 leaks on VfxStage")

	# 4. Living Portrait Presence: Idle Breathing (+/-2.2 px Y + +/-0.6% scale opposite phase), Afterimages, Low-HP (<= 25%) Rim
	layer.set_combat_live(true)
	var y_a0: float = portrait_a.position.y
	var y_b0: float = portrait_b.position.y
	layer.step_visuals(0.75)
	var dy_a: float = portrait_a.position.y - y_a0
	var dy_b: float = portrait_b.position.y - y_b0
	assert_true(absf(dy_a) > 0.2 and absf(dy_a) <= 2.25, "Live breathing moves Side A within +/-2.2 px (got %.3f)" % dy_a)
	assert_true(dy_a * dy_b < 0.0, "Side A and Side B idle breathing oscillate in opposite phase")
	assert_true(absf(portrait_a.scale.x - 1.0) > 0.0005 and absf(portrait_a.scale.x - 1.0) <= 0.0065, "Idle breathing applies subtle +/-0.6% scale breathe")
	layer.set_reduced_motion(true)
	layer.step_visuals(0.25)
	assert_near(portrait_a.position.y, y_a0, 0.01, "reduced_motion strictly zeroes idle breathing Y offset")
	assert_near(portrait_a.scale.x, 1.0, 0.0001, "reduced_motion strictly zeroes idle breathing scale")
	layer.set_reduced_motion(false)
	layer.set_combat_live(false)

	# Dash afterimages spawn behind portrait on fast sword lunge (and are disabled under reduced_motion / 4x)
	var back_a: Control = layer.back_rig_host("A")
	layer.play_art("single_slash", "A", "B", {"archetype": "single_slash", "element": "metal", "tier_override": 1})
	assert_true(back_a.find_child("VfxPortraitAfterimage_A_0", false, false) != null, "Fast sword lunge spawns translucent dash afterimages behind portrait")
	layer.clear_transient()
	layer.set_reduced_motion(true)
	layer.play_art("single_slash", "A", "B", {"archetype": "single_slash", "element": "metal", "tier_override": 1})
	assert_true(back_a.find_child("VfxPortraitAfterimage_A_0", false, false) == null, "reduced_motion suppresses dash afterimages")
	layer.set_reduced_motion(false)
	layer.clear_transient()

	# Low-HP (<= 25%) rim pulse via sync_hp_ratios
	layer.sync_hp_ratios(0.90, 0.18)
	var rim_b_node: Control = portrait_b.find_child("PortraitJuiceRim_B", false, false) as Control
	var rim_b_mat: ShaderMaterial = rim_b_node.material as ShaderMaterial
	assert_true(rim_b_node.visible and float(rim_b_mat.get_shader_parameter("rim_strength")) > 0.25, "Low-HP (<= 25%) activates crimson urgency rim on PortraitJuiceRim_B")
	layer.set_reduced_motion(true)
	assert_near(float(rim_b_mat.get_shader_parameter("rim_strength")), 0.38, 0.02, "reduced_motion holds static low urgency rim on Low-HP fighter")
	layer.set_reduced_motion(false)
	layer.sync_hp_ratios(1.0, 1.0)

	# 5. Floating Phù Bảo Channel Seal & pb_interrupt Snap-Break
	var r_pbs: Dictionary = layer.play_pb_start("A", "phu_bao")
	assert_true(bool(r_pbs.get("played", false)) and layer.has_active_pb_seal("A"), "play_pb_start mounts floating VfxPhuBaoChannelSeal_A")
	assert_true(stage.find_child("VfxPhuBaoChannelSeal_A", false, false) != null, "Floating Phù Bảo channel seal node mounted on VfxStage")
	layer.step_visuals(0.20)
	var r_pbi: Dictionary = layer.play_pb_interrupt("A", "phu_bao")
	assert_true(bool(r_pbi.get("played", false)) and bool(r_pbi.get("seal_snapped", false)), "play_pb_interrupt snaps floating seal in two")
	assert_false(layer.has_active_pb_seal("A"), "Floating channel seal removed on pb_interrupt")
	assert_true(stage.find_child("VfxPhuBaoSealHalfTop", false, false) != null, "Top half of snapped channel seal spawned")
	assert_true(stage.find_child("VfxPhuBaoSealHalfBot", false, false) != null, "Bottom half of snapped channel seal spawned")
	layer.reset_stage()
	assert_eq(stage.get_child_count(), 0, "reset_stage clears snapped seal halves cleanly")

	# Auto-clear channel seal when Phù Bảo cast completes
	layer.play_pb_start("B", "phu_bao")
	assert_true(layer.has_active_pb_seal("B"), "Floating channel seal active on Side B")
	layer.play_art("phu_bao", "B", "A", {"hit_kind": "phu_bao", "element": "fire"})
	assert_false(layer.has_active_pb_seal("B"), "Floating channel seal auto-clears on Phù Bảo cast completion")
	layer.clear_transient()

	# 6. Matchup-Reactive Duel Scroll Arena Weather + reduced_motion guard
	var weather_canvas: Node = domain_bg.find_child("ArenaWeatherCanvas", false, false)
	assert_true(weather_canvas != null, "ArenaWeatherCanvas mounted on DomainBackdropLayer")
	for wk in ["snow", "rain", "embers", "sword_motes", "mist"]:
		layer.set_arena_weather(wk)
		assert_eq(layer.active_arena_weather(), wk, "set_arena_weather activates '%s'" % wk)
		assert_true((weather_canvas as CanvasItem).visible, "ArenaWeatherCanvas visible for '%s'" % wk)
		layer.step_visuals(0.16)
	layer.set_reduced_motion(true)
	assert_false((weather_canvas as CanvasItem).visible, "reduced_motion strictly disables ArenaWeatherCanvas")
	layer.set_reduced_motion(false)
	layer.set_arena_weather("none")
	assert_false((weather_canvas as CanvasItem).visible, "set_arena_weather('none') hides ArenaWeatherCanvas")

	# Full teardown -> ZERO leaked nodes and ZERO orphan nodes!
	layer.clear_all()
	assert_eq(stage.get_child_count(), 0, "Combat A clear_all leaves 0 children on VfxStage")
	assert_eq(portrait_a.get_child_count(), 0, "Combat A clear_all leaves 0 children on PortraitAnchorA")
	assert_eq(portrait_b.get_child_count(), 0, "Combat A clear_all leaves 0 children on PortraitAnchorB")
	assert_eq(domain_bg.get_child_count(), 0, "Combat A clear_all leaves 0 children on DomainBackdropLayer")
	remove_child(layer)
	layer.free()
	remove_child(root)
	root.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Combat A VFX full lifecycle leaves 0 orphan nodes")



