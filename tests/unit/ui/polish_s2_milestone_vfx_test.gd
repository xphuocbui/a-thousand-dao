extends DaoTestSuite
## Unit tests for Stage 2 MP-27 (SJ-09 & SJ-10):
## - 6 major life-peak milestone celebrations in NonCombatVfxFx & wired screens
##   (AuctionHouse, WayGlimpseModal, SectWindow, RelationshipsWindow, SuccessionScreen, PerkPickerOverlay),
## - WindowUiHelpers.play_entrance_fade() instant/zero-tween guards in headless & reduced_motion modes,
## - FullScreenHost opened/closed lifecycle signals & zero-orphan teardown guarantees.


class _StubWindow:
	extends GameWindow

	var stub_kind: String = "stub"

	func kind() -> String:
		return stub_kind

	func window_title(_v: Dictionary) -> String:
		return "Stub Window"

	func _build() -> void:
		line("Stub body")


static func _find(root: Node, target_name: String) -> Node:
	return root.find_child(target_name, true, false)


static func _sect_member_view(rank_idx: int) -> Dictionary:
	var names: Array[String] = ["Outer Disciple", "Inner Disciple", "Core Disciple"]
	var ladder: Array = []
	for i in names.size():
		ladder.append({"name": names[i], "current": i == rank_idx})
	return {
		"mode": "member",
		"sect": {
			"id": "sect_sword",
			"name": "Thanh Kiếm Tông",
			"kind": "great",
			"status": "active",
			"seat": {"id": "p_seat", "name": "Thanh Kiếm Sơn"},
			"head": {},
			"notables": [],
			"regions": ["Đông Châu"],
		},
		"you": {
			"rank_name": names[clampi(rank_idx, 0, names.size() - 1)],
			"rank_index": rank_idx,
			"contribution": 240.0,
			"standing": 35,
			"hostile": false,
		},
		"ladder": ladder,
		"next": {
			"top": rank_idx >= names.size() - 1,
			"rank_name": names[mini(rank_idx + 1, names.size() - 1)],
			"reachable": true,
			"cost": 120,
			"gate": [],
			"missing": [],
		},
		"leave_preview": {
			"hostile_threshold": -30,
			"standing_now": 35,
			"desert_standing": -20,
			"desert_hostile": false,
		},
		"others": [],
		"teaching": [],
	}


static func _relationships_view(include_dao_lu: bool) -> Dictionary:
	var ties: Array = [
		{
			"partner_id": "npc_friend",
			"partner": "Trần Minh",
			"group": "soft",
			"attitude": 40,
			"band_word": "Friendly",
			"alive": true,
			"realm": "Trúc Cơ",
			"sect": "",
			"place": "Thanh Thành",
			"kinds": [{"kind": "friend", "band": "firm", "direction": "", "strength": 45}],
		}
	]
	if include_dao_lu:
		ties.append(
			{
				"partner_id": "npc_lin",
				"partner": "Tô Thanh Tuyết",
				"group": "pinned",
				"attitude": 92,
				"band_word": "Devoted",
				"alive": true,
				"realm": "Kết Đan",
				"sect": "Băng Tâm Các",
				"place": "Băng Nguyên",
				"kinds": [{"kind": "dao_lu", "band": "deep", "direction": "", "strength": 95}],
			}
		)
	return {
		"held": ties.size(),
		"cap": 12,
		"soft_used": 1,
		"soft_limit": 6,
		"room": 5,
		"ties": ties,
		"met": [],
	}


static func _succession_view() -> Dictionary:
	return {
		"karma": 6,
		"karma_earned": 4,
		"epitaph": "Walked the Sword Path across three great realms.",
		"dead_name": "Lâm Phong",
		"realm_label": "Kết Đan Viên Mãn",
		"realm_index": 2,
		"age": 312.0,
		"lifespan": 420.0,
		"birth_mode": "thien_dinh",
		"heirs": [],
		"lineage": {"cost": 3, "affordable": true, "sect_id": "", "sect_alive": false, "clan_available": false},
	}


func test_all_six_milestone_helpers_reduced_motion_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var host := PanelContainer.new()
	host.size = Vector2(960, 640)
	add_child(host)

	# 1-5: Radial milestone bursts (normal mode)
	var b_auc: Control = NonCombatVfxFx.play_auction_win_burst(host, false)
	var b_way: Control = NonCombatVfxFx.play_way_unlock_burst(host, false)
	var b_sect: Control = NonCombatVfxFx.play_sect_rank_up_burst(host, false)
	var b_bond: Control = NonCombatVfxFx.play_dao_companion_bond_burst(host, false)
	var b_perk: Control = NonCombatVfxFx.play_destiny_perk_burst(host, false)

	for pair in [
		[b_auc, NonCombatVfxFx.NAME_AUCTION_WIN, "milestone_auction_win"],
		[b_way, NonCombatVfxFx.NAME_WAY_UNLOCK, "milestone_way_unlock"],
		[b_sect, NonCombatVfxFx.NAME_SECT_RANK_UP, "milestone_sect_rank_up"],
		[b_bond, NonCombatVfxFx.NAME_DAO_COMPANION_BOND, "milestone_dao_companion_bond"],
		[b_perk, NonCombatVfxFx.NAME_DESTINY_PERK, "milestone_destiny_perk"],
	]:
		var ctrl: Control = pair[0] as Control
		var expected_name: String = str(pair[1])
		var expected_kind: String = str(pair[2])
		assert_true(ctrl != null and is_instance_valid(ctrl), "%s created" % expected_name)
		assert_eq(ctrl.name, expected_name, "node name matches %s" % expected_name)
		assert_eq(ctrl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s ignores mouse" % expected_name)
		assert_eq(str(ctrl.get_meta(NonCombatVfxFx.META_VFX_KIND, "")), expected_kind, "%s kind meta set" % expected_name)
		assert_true(_find(ctrl, "RadialBloom") != null, "%s mounts RadialBloom" % expected_name)
		assert_true(_find(ctrl, "InkRing") != null, "%s mounts InkRing" % expected_name)
		assert_true(_find(ctrl, "SparkMotes") != null, "%s mounts SparkMotes" % expected_name)
		assert_true(_find(ctrl, "FlipbookBurst") != null, "%s mounts FlipbookBurst in normal motion" % expected_name)
	assert_true(_find(b_way, "AuraGlow") != null, "Way unlock burst includes rising aura column")

	# 6: Samsara backdrop (normal mode)
	var samsara: Control = NonCombatVfxFx.attach_samsara_backdrop(host, false, true)
	assert_true(samsara != null and is_instance_valid(samsara), "Samsara backdrop mounted")
	assert_eq(samsara.name, NonCombatVfxFx.NAME_SAMSARA_BACKDROP, "Samsara node name set")
	assert_eq(samsara.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Samsara backdrop ignores mouse")
	var s_ring: ColorRect = samsara.get_node("DaoArrayRing") as ColorRect
	assert_true(s_ring != null and s_ring.material is ShaderMaterial, "Samsara attaches vfx_dao_array shader")
	var s_op: float = float((s_ring.material as ShaderMaterial).get_shader_parameter("opacity"))
	assert_true(absf(s_op - 0.18) < 0.005, "Samsara backdrop opacity is subtle 0.18")
	var s_motes: Control = samsara.get_node("SpiritMotes") as Control
	assert_true(s_motes.is_processing(), "Samsara motes animate under normal motion")

	# Reduced-motion pass on all 6 helpers
	NonCombatVfxFx.cleanup_vfx_in(host)
	var rm_auc: Control = NonCombatVfxFx.play_auction_win_burst(host, true)
	var rm_way: Control = NonCombatVfxFx.play_way_unlock_burst(host, true)
	var rm_sect: Control = NonCombatVfxFx.play_sect_rank_up_burst(host, true)
	var rm_bond: Control = NonCombatVfxFx.play_dao_companion_bond_burst(host, true)
	var rm_perk: Control = NonCombatVfxFx.play_destiny_perk_burst(host, true)
	for rm_ctrl in [rm_auc, rm_way, rm_sect, rm_bond, rm_perk]:
		assert_true(rm_ctrl != null and is_instance_valid(rm_ctrl), "reduced-motion burst created")
		assert_true(bool(rm_ctrl.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, false)), "reduced_motion meta true")
		assert_true(_find(rm_ctrl, "FlipbookBurst") == null, "reduced_motion skips 4x4 flipbook")

	var rm_samsara: Control = NonCombatVfxFx.attach_samsara_backdrop(host, true, true)
	var rm_ring: ColorRect = rm_samsara.get_node("DaoArrayRing") as ColorRect
	assert_eq(
		float((rm_ring.material as ShaderMaterial).get_shader_parameter("reduced_motion")),
		1.0,
		"Samsara ring freezes under reduced_motion"
	)
	assert_false((rm_samsara.get_node("SpiritMotes") as Control).is_processing(), "Samsara motes freeze under reduced_motion")

	NonCombatVfxFx.cleanup_vfx_in(host)
	assert_true(_find(host, NonCombatVfxFx.NAME_AUCTION_WIN) == null, "Auction burst cleaned up")
	assert_true(_find(host, NonCombatVfxFx.NAME_SAMSARA_BACKDROP) == null, "Samsara backdrop cleaned up")
	remove_child(host)
	host.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "all 6 milestone helpers leave 0 orphans after cleanup")


func test_auction_house_and_sect_window_milestone_triggers_and_cleanup() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 1. AuctionHouse win trigger & immediate cleanup
	var ah := AuctionHouse.new()
	ah.size = Vector2(1200, 760)
	add_child(ah)
	ah.show_view(AuctionHouse.sample_view("live"), "", false)
	assert_true(_find(ah, NonCombatVfxFx.NAME_AUCTION_WIN) == null, "initial auction view does not fire win burst")

	# Rival win -> no player win burst
	ah.on_step_result(
		"auction_pass",
		{
			"ok": true,
			"lot_settled": true,
			"settlement": {
				"lot_id": "lot_1",
				"item_id": "it_sword_1",
				"status": "sold",
				"winner_id": "npc_ly",
				"hammer": 6800,
				"fee_eff": 0,
				"seller_net": 0,
				"delivery": "npc_inventory",
			},
		}
	)
	assert_true(_find(ah, NonCombatVfxFx.NAME_AUCTION_WIN) == null, "rival lot win does not fire player celebration")

	# Player win -> fires Auction Win burst
	ah.on_step_result(
		"auction_bid",
		{
			"ok": true,
			"lot_settled": true,
			"settlement": {
				"lot_id": "lot_1",
				"item_id": "it_sword_1",
				"status": "sold",
				"winner_id": "player",
				"hammer": 7200,
				"fee_eff": 0,
				"seller_net": 0,
				"delivery": "inventory",
			},
		}
	)
	assert_true(_find(ah, NonCombatVfxFx.NAME_AUCTION_WIN) != null, "player lot win fires gold-brass cinnabar burst")
	ah.advance_after_lot_settled()
	assert_true(_find(ah, NonCombatVfxFx.NAME_AUCTION_WIN) == null, "advancing past settled lot cleans up win burst")

	ah.reduced_motion = true
	var ah_rm: Control = ah.play_auction_win_vfx()
	assert_true(ah_rm != null and _find(ah_rm, "FlipbookBurst") == null, "AuctionHouse obeys reduced_motion")
	ah.visible = false
	assert_true(_find(ah, NonCombatVfxFx.NAME_AUCTION_WIN) == null, "hiding AuctionHouse immediately cleans up VFX")
	ah.reset_session()
	remove_child(ah)
	ah.free()

	# 2. SectWindow rank-up trigger & cleanup
	var sw := SectWindow.new()
	sw.size = Vector2(720, 720)
	add_child(sw)
	sw.show_view(_sect_member_view(0), "", false)
	assert_true(_find(sw, NonCombatVfxFx.NAME_SECT_RANK_UP) == null, "initial sect view does not fire rank-up burst")
	sw.show_view(_sect_member_view(1), "", false)
	assert_true(_find(sw, NonCombatVfxFx.NAME_SECT_RANK_UP) != null, "sect rank increase fires cinnabar seal burst")
	sw.visible = false
	assert_true(_find(sw, NonCombatVfxFx.NAME_SECT_RANK_UP) == null, "hiding SectWindow cleans up rank-up burst")
	sw.visible = true
	sw.show_view(_sect_member_view(1), "", false)
	assert_true(_find(sw, NonCombatVfxFx.NAME_SECT_RANK_UP) == null, "same rank refresh does not re-fire burst")
	sw.reset_session()
	remove_child(sw)
	sw.free()

	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "AuctionHouse & SectWindow milestone VFX leave 0 orphans")


func test_relationships_window_and_succession_screen_milestone_triggers_and_cleanup() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 3. RelationshipsWindow Dao Companion bond trigger & cleanup
	var rw := RelationshipsWindow.new()
	rw.size = Vector2(720, 720)
	add_child(rw)
	rw.show_view(_relationships_view(false), "", false)
	assert_true(_find(rw, NonCombatVfxFx.NAME_DAO_COMPANION_BOND) == null, "initial relationships view does not fire bond burst")
	rw.show_view(_relationships_view(true), "", false)
	assert_true(_find(rw, NonCombatVfxFx.NAME_DAO_COMPANION_BOND) != null, "new dao_lu tie fires peach-gold lotus bloom")
	rw.visible = false
	assert_true(_find(rw, NonCombatVfxFx.NAME_DAO_COMPANION_BOND) == null, "hiding RelationshipsWindow cleans up bond burst")
	rw.reset_session()
	remove_child(rw)
	rw.free()

	# 4. SuccessionScreen Samsara backdrop & reduced_motion freeze
	var ss := SuccessionScreen.new()
	ss.size = Vector2(1280, 760)
	add_child(ss)
	ss.show_view(_succession_view(), "", false)
	var bd: Control = ss.samsara_backdrop()
	assert_true(bd != null and is_instance_valid(bd), "SuccessionScreen mounts Samsara backdrop behind epitaph")
	assert_eq(bd.get_index(), 0, "Samsara backdrop sits at child index 0 behind epitaph plaque content")
	assert_eq(bd.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Samsara backdrop ignores mouse")

	ss.reduced_motion = true
	ss.show_view(_succession_view(), "", false)
	var bd_rm: Control = ss.samsara_backdrop()
	assert_true(bd_rm != null and bool(bd_rm.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, false)), "SuccessionScreen forwards reduced_motion")
	assert_false((bd_rm.get_node("SpiritMotes") as Control).is_processing(), "Samsara motes frozen under reduced_motion")

	ss.reset_session()
	assert_true(ss.samsara_backdrop() == null, "reset_session clears Samsara backdrop")
	remove_child(ss)
	ss.free()

	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "RelationshipsWindow & SuccessionScreen VFX leave 0 orphans")


func test_way_glimpse_modal_and_perk_picker_overlay_milestone_triggers_and_cleanup() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# 5. WayGlimpseModal: confirm_armed does NOT flash before commit succeeds; helper VFX cleans up on close
	var wm := WayGlimpseModal.new()
	wm.size = Vector2(1080, 620)
	add_child(wm)
	var chosen_ways: Array[String] = []
	wm.way_chosen.connect(func(wid: String): chosen_ways.append(wid))
	wm.open_modal(WayGlimpseModal.sample_view())
	assert_eq(wm.modulate.a, 1.0, "WayGlimpseModal opens instantly at full opacity in headless mode")
	var first_way: String = wm.offered_way_ids()[0]
	assert_true(wm.select_way(first_way), "select offered way")
	assert_true(wm.arm_choose(), "arm choose confirm")
	assert_true(wm.confirm_armed(), "confirm chosen way")
	assert_eq(chosen_ways, [first_way], "way_chosen emitted")
	assert_true(
		_find(wm, NonCombatVfxFx.NAME_WAY_UNLOCK) == null,
		"confirm_armed waits for post-commit celebration instead of flashing before commit ok"
	)
	var way_fx: Control = wm.play_way_unlock_vfx(first_way)
	assert_true(way_fx != null and _find(way_fx, "AuraGlow") != null, "Way Unlock helper mounts burst with aura column")
	wm.close_modal()
	assert_true(_find(wm, NonCombatVfxFx.NAME_WAY_UNLOCK) == null, "close_modal immediately cleans up Way Unlock VFX")

	wm.reduced_motion = true
	wm.open_modal(WayGlimpseModal.sample_view())
	var way_fx_rm: Control = wm.play_way_unlock_vfx(first_way)
	assert_true(way_fx_rm != null and _find(way_fx_rm, "FlipbookBurst") == null, "WayGlimpseModal obeys reduced_motion")
	wm.close_modal()
	remove_child(wm)
	wm.free()

	# 6. PerkPickerOverlay: confirm_selection does NOT flash before commit succeeds; helper VFX cleans up on close
	var pp := PerkPickerOverlay.new()
	pp.size = Vector2(1080, 620)
	add_child(pp)
	var chosen_perks: Array[String] = []
	pp.perk_confirmed.connect(func(pid: String): chosen_perks.append(pid))
	pp.open_picker(PerkPickerOverlay.sample_view("birth_fated"))
	assert_eq(pp.modulate.a, 1.0, "PerkPickerOverlay opens instantly at full opacity in headless mode")
	var first_perk: String = pp.offered_perk_ids()[0]
	assert_true(pp.select_perk(first_perk), "select offered perk")
	assert_true(pp.confirm_selection(), "confirm perk")
	assert_eq(chosen_perks, [first_perk], "perk_confirmed emitted")
	assert_true(
		_find(pp, NonCombatVfxFx.NAME_DESTINY_PERK) == null,
		"confirm_selection waits for post-commit celebration instead of flashing before commit ok"
	)
	var perk_fx: Control = pp.play_destiny_perk_vfx(first_perk)
	assert_true(perk_fx != null and _find(pp, NonCombatVfxFx.NAME_DESTINY_PERK) != null, "Destiny Perk helper fires cleanly")
	pp.close_picker()
	assert_true(_find(pp, NonCombatVfxFx.NAME_DESTINY_PERK) == null, "close_picker immediately cleans up Perk VFX")

	pp.reduced_motion = true
	pp.open_picker(PerkPickerOverlay.sample_view("birth_fated"))
	var perk_fx_rm: Control = pp.play_destiny_perk_vfx(first_perk)
	assert_true(perk_fx_rm != null and _find(perk_fx_rm, "FlipbookBurst") == null, "PerkPickerOverlay obeys reduced_motion")
	pp.close_picker()
	remove_child(pp)
	pp.free()

	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "WayGlimpseModal & PerkPickerOverlay VFX leave 0 orphans")


func test_window_ui_helpers_play_entrance_fade_headless_reduced_motion_and_hosts() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var panel := PanelContainer.new()
	add_child(panel)

	# 1. Headless runtime strictly bypasses tween creation and snaps modulate.a = 1.0
	assert_true(WindowUiHelpers.is_headless_runtime(), "GdUnit4 test runs under headless runtime")
	panel.modulate.a = 0.25
	var tw_headless: Tween = WindowUiHelpers.play_entrance_fade(panel, false)
	assert_true(tw_headless == null, "headless play_entrance_fade creates zero Tweens")
	assert_eq(panel.modulate.a, 1.0, "headless play_entrance_fade snaps modulate.a = 1.0")
	assert_false(panel.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "headless stores no tween meta")

	# 2. reduced_motion strictly bypasses tween creation even when force_animate is true
	panel.modulate.a = 0.35
	var tw_rm: Tween = WindowUiHelpers.play_entrance_fade(panel, true, 0.14, Vector2(0.0, 8.0), true)
	assert_true(tw_rm == null, "reduced_motion never creates a Tween even with force_animate")
	assert_eq(panel.modulate.a, 1.0, "reduced_motion snaps modulate.a = 1.0")
	assert_false(panel.offset_transform_enabled, "reduced_motion leaves offset_transform_enabled false")

	# 3. Live animation path (force_animate=true, reduced_motion=false) & deterministic stop_entrance_fade cleanup
	var tw_live: Tween = WindowUiHelpers.play_entrance_fade(panel, false, 0.14, Vector2(-8.0, 0.0), true)
	assert_true(tw_live != null and tw_live.is_valid(), "live entrance fade creates valid Tween")
	assert_true(panel.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "live entrance fade tracks tween meta")
	assert_true(panel.offset_transform_enabled, "live entrance fade enables container-safe offset_transform")
	WindowUiHelpers.stop_entrance_fade(panel)
	assert_false(tw_live.is_valid(), "stop_entrance_fade kills active Tween")
	assert_eq(panel.modulate.a, 1.0, "stop_entrance_fade restores modulate.a = 1.0")
	assert_false(panel.offset_transform_enabled, "stop_entrance_fade disables offset_transform")
	assert_eq(panel.offset_transform_position, Vector2.ZERO, "stop_entrance_fade zeroes offset_transform_position")
	assert_false(panel.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "stop_entrance_fade clears tween meta")

	remove_child(panel)
	panel.free()

	# 4. WindowHost, CentreWindow, GameMenu open instantaneously at modulate.a == 1.0 in headless mode
	var wh := WindowHost.new()
	var stub := _StubWindow.new()
	wh.register(stub)
	wh.reader = func(_k: String, _s: String) -> Dictionary: return {"ok": true}
	add_child(wh)
	assert_true(wh.open("stub"), "WindowHost opens registered stub")
	assert_eq(wh.modulate.a, 1.0, "WindowHost instant modulate.a == 1.0 in headless")
	assert_false(wh.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "WindowHost creates no tween in headless")
	# Direct visible = false mid-tween cleanly cancels fade & restores modulate.a == 1.0 (P2 #9)
	var wh_tw: Tween = WindowUiHelpers.play_entrance_fade(wh, false, 0.14, Vector2(-8.0, 0.0), true)
	assert_true(wh_tw != null and wh_tw.is_valid(), "simulated mid-fade tween active on WindowHost")
	wh.visible = false
	assert_false(wh_tw.is_valid(), "direct visible = false stops WindowHost entrance tween")
	assert_eq(wh.modulate.a, 1.0, "direct visible = false restores WindowHost modulate.a = 1.0")
	wh.close_panel()
	remove_child(wh)
	wh.free()

	var cw := CentreWindow.new()
	add_child(cw)
	cw.show_summary("Season Summary", ["All is calm."])
	assert_eq(cw.modulate.a, 1.0, "CentreWindow instant modulate.a == 1.0 in headless")
	assert_false(cw.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "CentreWindow creates no tween in headless")
	var cw_tw: Tween = WindowUiHelpers.play_entrance_fade(cw, false, 0.14, Vector2(0.0, 8.0), true)
	NonCombatVfxFx.play_way_unlock_burst(cw, false)
	cw.visible = false
	assert_false(cw_tw.is_valid(), "direct visible = false stops CentreWindow entrance tween")
	assert_eq(cw.modulate.a, 1.0, "direct visible = false restores CentreWindow modulate.a = 1.0")
	assert_true(_find(cw, NonCombatVfxFx.NAME_WAY_UNLOCK) == null, "direct visible = false cleans up CentreWindow VFX")
	cw.hide_window()
	remove_child(cw)
	cw.free()

	var gm := GameMenu.new()
	add_child(gm)
	gm.open_menu("menu")
	assert_eq(gm.modulate.a, 1.0, "GameMenu instant modulate.a == 1.0 in headless")
	assert_false(gm.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "GameMenu creates no tween in headless")
	var gm_tw: Tween = WindowUiHelpers.play_entrance_fade(gm, false, 0.14, Vector2(0.0, 8.0), true)
	gm.visible = false
	assert_false(gm_tw.is_valid(), "direct visible = false stops GameMenu entrance tween")
	assert_eq(gm.modulate.a, 1.0, "direct visible = false restores GameMenu modulate.a = 1.0")
	gm.close_menu()
	remove_child(gm)
	gm.free()

	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "entrance fade helper and host lifecycles leave 0 orphans")


func test_full_screen_host_opened_and_closed_lifecycle_signals() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var fhost := FullScreenHost.new()
	var stub := _StubWindow.new()
	stub.stub_kind = "abode"
	fhost.register(stub)
	fhost.reader = func(_k: String, _s: String) -> Dictionary: return {"ok": true}
	add_child(fhost)

	var opens: Array = []
	var closes: Array[String] = []
	fhost.opened.connect(func(k: String, s: String): opens.append([k, s]))
	fhost.closed.connect(func(k: String): closes.append(k))

	# open() emits opened(kind, subject) and is instant in headless
	assert_true(fhost.open("abode", "main"), "FullScreenHost.open succeeds")
	assert_eq(opens, [["abode", "main"]], "opened signal emitted with kind and subject")
	assert_eq(fhost.modulate.a, 1.0, "FullScreenHost instant modulate.a == 1.0 in headless")
	assert_false(fhost.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "FullScreenHost creates no tween in headless")
	# Direct visible = false mid-tween cleanly cancels fade & restores modulate.a == 1.0 (P2 #9)
	var fh_tw: Tween = WindowUiHelpers.play_entrance_fade(fhost, false, 0.14, Vector2.ZERO, true)
	fhost.visible = false
	assert_false(fh_tw.is_valid(), "direct visible = false stops FullScreenHost entrance tween")
	assert_eq(fhost.modulate.a, 1.0, "direct visible = false restores FullScreenHost modulate.a = 1.0")
	fhost.visible = true

	# close_screen() emits closed(kind) once; repeated close_screen() while hidden does not re-emit
	fhost.close_screen()
	assert_eq(closes, ["abode"], "closed signal emitted once with closed kind")
	fhost.close_screen()
	assert_eq(closes.size(), 1, "repeated close_screen while hidden does not re-emit closed")

	# open_view() emits opened(kind, "") and reset_session() emits closed(kind) when open
	fhost.open_view("abode", {"ok": true})
	assert_eq(opens.size(), 2, "open_view emits opened")
	assert_eq(opens[1], ["abode", ""], "open_view emits empty subject")
	fhost.reset_session()
	assert_eq(closes, ["abode", "abode"], "reset_session emits closed when host was visible")
	fhost.reset_session()
	assert_eq(closes.size(), 2, "reset_session while already closed does not re-emit closed")

	remove_child(fhost)
	fhost.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "FullScreenHost lifecycle test leaves 0 orphans")
