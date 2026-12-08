extends DaoTestSuite
## Unit tests for Non-Combat VFX Polish #7 & #10 (NonCombatVfxFx helper, TribulationScreen storm &
## wave/outcome spectacle, CharacterWindow breakthrough celebration, AbodeScreen spirit-array glow
## & formation/alchemy rituals, RefiningWindow furnace bursts, TalismanScreen seal bursts) and
## strict zero-orphan teardown guarantees.


static func _find(root: Node, target_name: String) -> Node:
	return root.find_child(target_name, true, false)


func test_helper_radial_celebration_normal_reduced_motion_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var host := Control.new()
	host.size = Vector2(900, 600)
	add_child(host)

	var burst: Control = NonCombatVfxFx.play_radial_celebration(
		host,
		Vector2(0.5, 0.4),
		Color(0.95, 0.78, 0.30, 1.0),
		NonCombatVfxFx.TEX_LOTUS_BLOOM,
		false,
		"NonCombatVfxTestBurst",
		true
	)
	assert_true(burst != null and is_instance_valid(burst), "radial burst created")
	assert_eq(burst.mouse_filter, Control.MOUSE_FILTER_IGNORE, "burst ignores mouse input")
	assert_true(_find(burst, "RadialBloom") != null, "radial bloom layer mounted")
	assert_true(_find(burst, "InkRing") != null, "Dao-lotus ink ring mounted")
	assert_true(_find(burst, "FlipbookBurst") != null, "4x4 additive flipbook mounted under normal motion")
	assert_true(_find(burst, "SparkMotes") != null, "spark mote canvas mounted")
	assert_true(_find(burst, "AuraGlow") != null, "optional calligraphy aura column mounted")

	var rm_burst: Control = NonCombatVfxFx.play_radial_celebration(
		host,
		Vector2(0.5, 0.4),
		Color(0.95, 0.78, 0.30, 1.0),
		NonCombatVfxFx.TEX_LOTUS_BLOOM,
		true,
		"NonCombatVfxTestBurstRM"
	)
	assert_true(rm_burst != null and is_instance_valid(rm_burst), "reduced-motion burst created")
	assert_true(_find(rm_burst, "FlipbookBurst") == null, "reduced_motion skips flickering flipbook")
	assert_true(bool(rm_burst.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, false)), "reduced_motion metadata set")

	NonCombatVfxFx.cleanup_vfx_in(host)
	assert_true(_find(host, "NonCombatVfxTestBurst") == null, "normal burst cleaned up")
	assert_true(_find(host, "NonCombatVfxTestBurstRM") == null, "reduced-motion burst cleaned up")

	remove_child(host)
	host.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "radial celebration cleanup leaves 0 orphan nodes")


func test_helper_storm_sky_lightning_flash_and_spirit_array_layer() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var host := PanelContainer.new()
	host.size = Vector2(800, 480)
	add_child(host)

	var sky1: ColorRect = NonCombatVfxFx.attach_storm_sky_backdrop(host, false)
	var sky2: ColorRect = NonCombatVfxFx.attach_storm_sky_backdrop(host, true)
	assert_true(sky1 != null and sky1 == sky2, "storm sky backdrop reuses existing node without duplicating")
	assert_eq(sky1.z_index, -1, "storm sky sits behind content at z_index = -1")
	assert_eq(sky1.mouse_filter, Control.MOUSE_FILTER_IGNORE, "storm sky ignores mouse")
	assert_true(sky1.material is ShaderMaterial, "storm sky attaches duel_scroll_backdrop shader")
	assert_true(bool((sky1.material as ShaderMaterial).get_shader_parameter("is_tribulation")), "storm sky enables is_tribulation")
	assert_true(bool((sky1.material as ShaderMaterial).get_shader_parameter("reduced_motion")), "storm sky syncs reduced_motion")

	var flash_norm: Control = NonCombatVfxFx.trigger_lightning_flash(host, Color(0.7, 0.5, 0.95, 1.0), false)
	assert_true(flash_norm != null and _find(flash_norm, "ThunderStreak") != null, "normal lightning flash includes thunder streak")
	assert_false(bool(flash_norm.get_meta(NonCombatVfxFx.META_MUTED, true)), "normal flash not muted")

	var flash_rm: Control = NonCombatVfxFx.trigger_lightning_flash(host, Color(0.7, 0.5, 0.95, 1.0), true)
	assert_true(flash_rm != null and _find(flash_rm, "ThunderStreak") == null, "reduced_motion flash omits thunder streak")
	assert_true(bool(flash_rm.get_meta(NonCombatVfxFx.META_MUTED, false)), "reduced_motion flash marked muted")
	assert_true((flash_rm as ColorRect).color.a <= 0.10, "reduced_motion flash peak alpha is muted <= 0.10")

	var arr_lo: Control = NonCombatVfxFx.attach_spirit_array_layer(host, Color(0.36, 0.84, 0.64, 1.0), 1, false)
	var ring_lo: ColorRect = arr_lo.get_node("DaoArrayRing") as ColorRect
	var op_lo: float = float((ring_lo.material as ShaderMaterial).get_shader_parameter("opacity"))
	assert_true(op_lo >= 0.179 and op_lo <= 0.341, "tier 1 array opacity in [0.18, 0.34]")

	var arr_hi: Control = NonCombatVfxFx.attach_spirit_array_layer(host, Color(0.92, 0.72, 0.34, 1.0), 5, true)
	assert_eq(arr_lo, arr_hi, "spirit array layer updates in place")
	var ring_hi: ColorRect = arr_hi.get_node("DaoArrayRing") as ColorRect
	var op_hi: float = float((ring_hi.material as ShaderMaterial).get_shader_parameter("opacity"))
	assert_true(op_hi > op_lo and op_hi <= 0.341, "tier 5 opacity scales above tier 1 within <= 0.34 cap")
	assert_eq(float((ring_hi.material as ShaderMaterial).get_shader_parameter("reduced_motion")), 1.0, "array ring freezes under reduced_motion")
	var motes: Control = arr_hi.get_node("SpiritMotes") as Control
	assert_false(motes.is_processing(), "spirit motes stop _process under reduced_motion")
	assert_true(int(motes.get("mote_count")) <= 14, "spirit motes stay <= 14")

	NonCombatVfxFx.cleanup_vfx_in(host)
	remove_child(host)
	host.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "storm sky + flash + spirit array teardown leaves 0 orphans")


func test_tribulation_screen_storm_backdrop_wave_flashes_and_outcome_celebration() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ts := TribulationScreen.new()
	ts.size = Vector2(1280, 720)
	add_child(ts)

	# 1. Confirm mode mounts storm sky backdrop
	ts.show_view({
		"mode": "confirm",
		"step_id": "step_1",
		"wave_count": 2,
		"pool": [{"id": "thunder_envoy", "name": "Lôi Sứ", "main_kind": "qi", "weight": 1.0}],
		"setup": {"realm_label": "Trúc Cơ Viên Mãn", "vitality": 1.0, "arts": []},
	}, "", false)
	assert_true(ts.storm_sky_backdrop() != null, "TribulationScreen mounts storm sky in confirm mode")

	# 2. Step-mode result fires wave lightning flashes and then victory Golden Dao-Lotus celebration
	var res_win := {
		"mode": "result",
		"tribulation_id": 42,
		"step_mode": true,
		"wave_count": 2,
		"waves_cleared": 2,
		"survived": true,
		"waves": [
			{"wave": 1, "boss_id": "thunder_envoy", "boss_name": "Lôi Sứ", "main_kind": "qi", "cleared": true, "ending": "knockout", "seconds": 12.0, "health_end": 80.0, "health_max": 100.0, "qi_end": 70.0, "qi_max": 100.0},
			{"wave": 2, "boss_id": "glacial_demon", "boss_name": "Hàn Ma", "main_kind": "qi", "cleared": true, "ending": "knockout", "seconds": 15.0, "health_end": 55.0, "health_max": 100.0, "qi_end": 45.0, "qi_max": 100.0},
		],
	}
	ts.show_view(res_win, "", false)
	assert_true(_find(ts, NonCombatVfxFx.NAME_LIGHTNING_FLASH) != null, "initial wave reveal fires lightning flash")
	ts.reveal_next_wave()
	assert_true(_find(ts, NonCombatVfxFx.NAME_LIGHTNING_FLASH) != null, "wave 2 advance fires lightning flash")
	ts.reveal_next_wave()
	assert_true(_find(ts, "NonCombatVfxTribulationVictory") != null, "victory outcome triggers Golden Dao-Lotus celebration")

	# 3. Failure outcome fires crimson shatter celebration
	var res_fail := {
		"mode": "result",
		"tribulation_id": 43,
		"step_mode": false,
		"wave_count": 2,
		"waves_cleared": 0,
		"survived": false,
		"fatal_wave": 1,
		"fatal_boss": {"id": "crimson_fiend", "name": "Huyết Kiếp"},
		"waves": [
			{"wave": 1, "boss_id": "crimson_fiend", "boss_name": "Huyết Kiếp", "main_kind": "body", "cleared": false, "ending": "knockout", "seconds": 9.0, "health_end": 0.0, "health_max": 100.0, "qi_end": 20.0, "qi_max": 100.0},
		],
	}
	ts.show_view(res_fail, "", false)
	assert_true(_find(ts, "NonCombatVfxTribulationFailure") != null, "failure outcome triggers crimson shatter celebration")

	ts.reset_session()
	assert_true(ts.storm_sky_backdrop() == null, "reset_session clears storm sky backdrop")
	remove_child(ts)
	ts.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "TribulationScreen VFX leaves 0 orphans after teardown")


func test_character_window_realm_and_stage_breakthrough_celebration() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var cw := CharacterWindow.new()
	cw.size = Vector2(960, 720)
	add_child(cw)

	var base_v := {
		"id": "p_hero",
		"name": "Lâm Phong",
		"is_player": true,
		"alive": true,
		"realm_index": 0,
		"realm_label": "Luyện Khí Sơ kỳ",
		"level": 3,
		"layer": 3,
		"age": 18.0,
		"lifespan": 120.0,
		"power": 500,
		"cultivation": {"tu_vi": 50.0, "requirement": 100.0, "rate": 12.0, "seasons_to_next": 5, "held": false, "top": false, "bottleneck": {}},
		"roots": {"tier": "Song linh căn", "speed": 1.2, "elements": [], "variants": []},
		"talents": [],
		"vitals": [],
		"combat": [],
		"slots": [],
		"known": [],
		"gear": [],
		"crafts": [],
		"dao_do": {"open": 1, "unspent": 0},
		"fate": {"origin": "Tán tu", "perks": []},
		"breakdowns": {},
	}
	cw.show_view(base_v, "", false)
	assert_true(_find(cw, "NonCombatVfxBreakthroughMinor") == null, "initial view does not fire breakthrough burst")
	assert_true(_find(cw, "NonCombatVfxBreakthroughMajor") == null, "initial view does not fire major burst")

	# Minor stage increase
	var v_minor: Dictionary = base_v.duplicate(true)
	v_minor["level"] = 4
	v_minor["layer"] = 4
	cw.show_view(v_minor, "", false)
	assert_true(_find(cw, "NonCombatVfxBreakthroughMinor") != null, "level/layer increase triggers minor qi-bloom celebration")

	# Major realm increase
	var v_major: Dictionary = v_minor.duplicate(true)
	v_major["realm_index"] = 1
	v_major["realm_label"] = "Trúc Cơ Sơ kỳ"
	v_major["level"] = 10
	v_major["layer"] = 1
	cw.show_view(v_major, "", false)
	var maj: Control = _find(cw, "NonCombatVfxBreakthroughMajor") as Control
	assert_true(maj != null, "realm_index increase triggers grand Golden Dao-Lotus breakthrough celebration")
	assert_true(_find(maj, "AuraGlow") != null, "major realm breakthrough includes warm calligraphy gold aura glow")

	cw.reset_session()
	assert_true(_find(cw, "NonCombatVfxBreakthroughMajor") == null, "reset_session cleans up breakthrough VFX")
	remove_child(cw)
	cw.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "CharacterWindow breakthrough VFX leaves 0 orphans after teardown")


func test_abode_screen_spirit_array_glow_and_ritual_vfx() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ab := AbodeScreen.new()
	ab.size = Vector2(1440, 900)
	add_child(ab)

	# Active Tụ Linh Trận mounts spirit-array glow inside Hero
	var v_active: Dictionary = AbodeScreen.sample_view()
	ab.show_view(v_active, "", false)
	var arr: Control = ab.active_spirit_array_layer()
	assert_true(arr != null and is_instance_valid(arr), "active formation mounts persistent spirit-array layer")
	assert_eq(arr.mouse_filter, Control.MOUSE_FILTER_IGNORE, "spirit-array layer ignores mouse")

	# Upgrading a formation triggers formation upgrade burst
	var v_up: Dictionary = v_active.duplicate(true)
	(v_up["works"][1] as Dictionary)["level"] = 6
	(v_up["works"][1] as Dictionary)["eff"] = 6
	ab.show_view(v_up, "", false)
	assert_true(_find(ab, "NonCombatVfxFormationUpgrade") != null, "formation level increase fires upgrade celebration")

	# Alchemy brew completion hook
	var brew_fx: Control = ab.play_alchemy_brew_vfx(true)
	assert_true(brew_fx != null and _find(ab, "NonCombatVfxAlchemyBrew") != null, "alchemy brew VFX fires cleanly")

	# Removing all active formations hides/clears spirit-array glow
	var v_none: Dictionary = v_active.duplicate(true)
	(v_none["works"][1] as Dictionary)["dormant"] = true
	ab.show_view(v_none, "", false)
	assert_true(ab.active_spirit_array_layer() == null, "dormant/no formations removes spirit-array glow")

	ab.reset_session()
	remove_child(ab)
	ab.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "AbodeScreen spirit-array & ritual VFX leaves 0 orphans")


func test_refining_window_and_talisman_screen_ritual_vfx_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# RefiningWindow: normal forge & crit bursts without touching last_motion_log
	var rw := RefiningWindow.new()
	rw.size = Vector2(1440, 900)
	add_child(rw)
	rw.show_view(RefiningWindow.sample_view(), "", false)
	rw.show_attempt_result({"ok": true, "outcome_kind": "success", "tab_idx": RefiningWindow.TAB_FORGE})
	assert_true(_find(rw, "NonCombatVfxRefiningForge") != null, "RefiningWindow fires cinnabar forge burst on success")
	rw.dismiss_result_card()
	assert_true(_find(rw, "NonCombatVfxRefiningForge") == null, "dismiss_result_card cleans up forge burst")

	rw.last_motion_log.clear()
	rw.show_attempt_result({"ok": true, "outcome_kind": "crit", "crit": true, "tab_idx": RefiningWindow.TAB_FORGE})
	assert_true(_find(rw, "NonCombatVfxRefiningCrit") != null, "RefiningWindow fires molten-gold crit starburst")
	assert_eq(str(rw.last_motion_log[-1].name), "khi_van_crit_pulse", "crit VFX leaves motion telemetry log intact")
	rw.reset_session()
	remove_child(rw)
	rw.free()

	# TalismanScreen: draw & sealing ritual bursts + sealing completion transition
	var ts := TalismanScreen.new()
	ts.size = Vector2(1440, 900)
	add_child(ts)
	var tv_job: Dictionary = TalismanScreen.sample_view()
	tv_job["sealing_job"] = {"tier": 2, "art_id": "hoa_cau", "seasons_left": 1, "seasons_total": 2}
	ts.show_view(tv_job, "", false)
	var tv_done: Dictionary = TalismanScreen.sample_view()
	tv_done["sealing_job"] = null
	ts.show_view(tv_done, "", false)
	assert_true(_find(ts, "NonCombatVfxTalismanSeal") != null, "sealing job completion auto-triggers Phù Bảo seal burst")

	var draw_fx: Control = ts.play_talisman_ritual_vfx(false)
	assert_true(draw_fx != null and _find(ts, "NonCombatVfxTalismanDraw") != null, "draw ritual burst fires cleanly")
	ts.reset_session()
	remove_child(ts)
	ts.free()

	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "RefiningWindow & TalismanScreen VFX leaves 0 orphans")
