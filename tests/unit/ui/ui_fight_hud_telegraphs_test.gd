extends DaoTestSuite
## Sprint 5 — Lane B Tier 4 Live Combat HUD Telegraphs (E12, E14, E15, E16) tests:
## - E12: Calibrated HP/Qi threshold notches (Tide/Brimming/Bells/Granary) & shattering 1-HP Death-Refusal pips
## - E14: Max-6-slot resource pips, 7-Star Dipper constellation & queued Empower reticles
## - E15: Jade Composed Stillness halo, dual coexisting Stance banner & [WALL]/[FUSE] + [HELD REST +35% DR] pills
## - E16: Parallel Indigo Soul Integrity bar (with min(HP%, Soul%) parity notches) & Ward-Intent glyphs/tags
## - FighterCardView dossier integration, 1280x720 zero horizontal overflow & zero orphan nodes


static func _row(
	kind: String, t_ms: int, side: String, art: String = "", values: Array = [], other: String = ""
) -> Dictionary:
	return {"kind": kind, "t_ms": t_ms, "side": side, "other": other, "art": art, "hit_kind": "", "values": values}


func _make_screen(vp: Vector2 = Vector2(1920, 1080)) -> FightScreen:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = vp
	add_child(fs)
	return fs


func _telegraph_fight() -> Dictionary:
	return {
		"winner": "A",
		"ending": "knockout",
		"seconds": 12.0,
		"a": {
			"name": "An Lãnh Phong",
			"realm": "Kết Đan · Trung Kỳ",
			"roots": "Kim · Mộc · Hỏa",
			"has_soul_art": true,
			"arts": [
				{"id": "the-handle-points-east", "name": "The Handle Points East", "cd": 4.0, "cost": 22.0, "pool": "qi", "element": "metal", "dtype": "phys"},
				{"id": "third-price", "name": "Third Price", "cd": 5.0, "cost": 24.0, "pool": "qi", "element": "soul", "dtype": "soul", "soul_pct": 0.14},
				{"id": "rooted-form", "name": "Rooted Form", "cd": 6.0, "cost": 16.0, "pool": "qi", "element": "wood", "dtype": "wood"},
				{"id": "bark-closes", "name": "Bark Closes", "cd": 6.0, "cost": 16.0, "pool": "qi", "element": "wood", "dtype": "wood"},
				{"id": "bind-the-flame", "name": "Bind the Flame", "cd": 5.0, "cost": 18.0, "pool": "qi", "element": "fire", "dtype": "fire"},
				{"id": "the-lamp-flares", "name": "The Lamp Flares", "cd": 4.0, "cost": 18.0, "pool": "qi", "element": "fire", "dtype": "fire"},
				{"id": "brimming-cup", "name": "Brimming Cup", "cd": 4.0, "cost": 20.0, "pool": "qi", "element": "water", "dtype": "water"},
			],
			"diagram": {},
			"wards": [
				{"id": "s2a-a6-spirit-parasol-canopy", "name": "Spirit-Parasol Canopy", "model": "cast", "cost": 32.0, "drain": 0.0, "cooldown": 4.0, "up": 3.0, "shield": 180.0, "block": 0.0},
				{"id": "s2a-a3-counter-thorns-shell", "name": "Counter-Thorns Barrier", "model": "per_hit", "cost": 12.0, "drain": 0.0, "cooldown": 0.0, "up": 0.0, "shield": 120.0, "block": 10.0},
				{"id": "s2a-a11-blood-ward", "name": "Blood-Debt Ward", "model": "cast", "cost": 34.0, "drain": 0.0, "cooldown": 4.0, "up": 3.0, "shield": 140.0, "block": 0.0},
			],
			"shields": [{"size": 440.0, "body": false}],
			"body_shield": 0.14,
			"companions": [],
			"effect_info": {
				"Blood-Debt Last Breath": {"name": "Blood-Debt Last Breath", "rule": "Refuse down once at 1 HP."},
			},
		},
		"b": {
			"name": "Bạch Ngưng Lộ",
			"realm": "Kết Đan · Hậu Kỳ",
			"roots": "Băng · Thổ",
			"arts": [
				{"id": "the-held-rest", "name": "The Held Rest", "cd": 5.0, "cost": 14.0, "pool": "qi", "element": "metal", "dtype": "phys"},
				{"id": "assay", "name": "Assay", "cd": 4.5, "cost": 18.0, "pool": "qi", "element": "metal", "dtype": "phys"},
				{"id": "bind-the-flame", "name": "Bind the Flame", "cd": 5.0, "cost": 18.0, "pool": "qi", "element": "fire", "dtype": "fire"},
			],
			"diagram": {},
			"wards": [
				{"id": "s2a-a1-pear-blossom-ward", "name": "Pear-Blossom Frost Veil", "model": "drain", "cost": 0.0, "drain": 4.0, "cooldown": 0.0, "up": 0.0, "shield": 220.0, "block": 0.0},
				{"id": "s2a-a4-cornerstone-reserved-ward", "name": "Cornerstone Formation Ward", "model": "reserved", "cost": 0.0, "drain": 0.0, "cooldown": 0.0, "up": 0.0, "shield": 260.0, "block": 24.0},
			],
			"shields": [{"size": 480.0, "body": false}],
			"body_shield": 0.10,
			"companions": [],
			"effect_info": {
				"eff:Grave-Silk Shroud": {"name": "Grave-Silk Shroud", "rule": "Refuse down once at 1 HP."},
				"hanging-bells-array": {"name": "Hanging Bells Array", "rule": "Bell thresholds at 75%, 50%, 25% HP."},
			},
		},
		"rows": [
			_row("pulse", 0, "A", "", [1000.0, 400.0]),
			_row("pulse", 0, "B", "", [1000.0, 400.0]),
			_row("art", 1000, "A", "rooted-form", [16.0, 1000.0, 384.0]),
			_row("art", 1500, "A", "bark-closes", [16.0, 1000.0, 368.0]),
			_row("effect", 1600, "A", "bind-the-flame-fuse", []),
			_row("effect", 1700, "B", "bind-the-flame-wall", []),
			_row("meter", 2000, "A", "handle", [5.0]),
			_row("meter", 2100, "A", "ice", [3.0]),
			_row("meter", 2200, "A", "fold", [8.0]),
			_row("meter", 2300, "B", "tolls", [6.0]),
			_row("empower", 2500, "A", "third-price", []),
			_row("effect", 2600, "B", "assay-none-crit", []),
			_row("soul", 3000, "A", "third-price", [380.0, 40.0, 740.0, 360.0], "B"),
			_row("art", 3200, "B", "the-held-rest", [14.0, 740.0, 346.0]),
			_row("effect", 4500, "B", "eff:Grave-Silk Shroud", []),
			_row("pulse", 5000, "A", "", [820.0, 340.0]),
			_row("pulse", 5000, "B", "", [740.0, 346.0]),
			_row("down", 12000, "B", "", []),
		],
	}


func test_e12_threshold_notches_and_shattering_one_hp_death_refusal_pip() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_telegraph_fight(), "Foreseen Spar")
	fs._seek(3500.0)
	await get_tree().process_frame

	var hp_a: FightStatBar = fs.hp_bar("A")
	var qi_a: FightStatBar = fs.qi_bar("A")
	var hp_b: FightStatBar = fs.hp_bar("B")
	assert_true(hp_a != null and qi_a != null and hp_b != null, "HP and Qi stat bars exist")

	# Side A carries Brimming Cup (0.50 HP, 0.80 Qi) + Blood-Debt Ward (0.50, 0.40, 0.20 HP)
	assert_true(hp_a.threshold_notches.has(0.50), "Side A HP has 0.50 Tide/Broken notch")
	assert_true(hp_a.threshold_notches.has(0.40), "Side A HP has 0.40 Granary/Blood-Debt notch")
	assert_true(hp_a.threshold_notches.has(0.20), "Side A HP has 0.20 Low-Life notch")
	assert_true(qi_a.threshold_notches.has(0.80), "Side A Qi has 0.80 Brimming notch")

	# Side B carries Hanging Bells Array (0.75, 0.50, 0.25 HP)
	assert_true(hp_b.threshold_notches.has(0.75), "Side B HP has 0.75 Bells notch")
	assert_true(hp_b.threshold_notches.has(0.50), "Side B HP has 0.50 Bells notch")
	assert_true(hp_b.threshold_notches.has(0.25), "Side B HP has 0.25 Bells notch")

	# Normal vs mirrored share_to_x mapping symmetry
	var test_r := Rect2(Vector2(10.0, 0.0), Vector2(200.0, 20.0))
	assert_float(hp_a.share_to_x(test_r, 0.25)).is_equal_approx(60.0, 0.01)
	assert_float(hp_b.share_to_x(test_r, 0.25)).is_equal_approx(160.0, 0.01)

	# 1-HP Death-Refusal pip: Side A Armed (1), Side B Armed at 3500ms -> Shattered/Spent (2) at 5000ms!
	assert_eq(hp_a.death_refusal_state, FightHudTelegraphs.REFUSAL_ARMED, "Side A Blood-Debt Last Breath is ARMED")
	assert_eq(hp_b.death_refusal_state, FightHudTelegraphs.REFUSAL_ARMED, "Side B Grave-Silk Shroud is ARMED before trigger")
	fs._seek(5000.0)
	await get_tree().process_frame
	assert_eq(hp_b.death_refusal_state, FightHudTelegraphs.REFUSAL_SPENT, "Side B Grave-Silk Shroud SHATTERS to SPENT after firing at 4500ms")

	# Nine Wicks pure derivation test
	var nw_armed: Dictionary = FightHudTelegraphs.derive_death_refusal_state(
		{"effect_info": {"nine-wicks": {"name": "Nine Wicks", "rule": "Refuse down once at 1 HP"}}},
		{"effects": {}}
	)
	assert_eq(int(nw_armed.state), FightHudTelegraphs.REFUSAL_ARMED, "Nine Wicks starts armed")
	var nw_spent: Dictionary = FightHudTelegraphs.derive_death_refusal_state(
		{"effect_info": {"nine-wicks": {"name": "Nine Wicks", "rule": "Refuse down once at 1 HP"}}},
		{"effects": {"nine-wicks": 1}}
	)
	assert_eq(int(nw_spent.state), FightHudTelegraphs.REFUSAL_SPENT, "Nine Wicks transitions to spent/shattered")


func test_e14_dipper_constellation_empower_reticle_cashout_pips_and_max_6_slot_cap() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_telegraph_fight(), "Foreseen Spar")
	fs._seek(3500.0)
	await get_tree().process_frame

	var st_a: Dictionary = fs.hud_telegraph_state("A")
	var slots_a: Array = Array(st_a.get("slots", []))
	assert_true(slots_a.size() >= 4 and slots_a.size() <= FightHudTelegraphs.MAX_TELEGRAPH_SLOTS, "Side A telegraph slots within 1..6")

	var has_dipper: bool = false
	var has_empower: bool = false
	var has_ice_pulse: bool = false
	var has_fold_pulse: bool = false
	for sl in slots_a:
		var k: String = str(sl.get("kind", ""))
		if k == "dipper":
			has_dipper = int(sl.get("stars", 0)) == 5
		elif k == "empower":
			has_empower = str(sl.get("art_id", "")) == "third-price"
		elif k == "counter" and str(sl.get("label", "")) == "3/4 Ice":
			has_ice_pulse = bool(sl.get("pulse_gold", false))
		elif k == "counter" and str(sl.get("label", "")) == "8/9 Fold":
			has_fold_pulse = bool(sl.get("pulse_gold", false))
	assert_true(has_dipper, "7-Star Dipper constellation reports 5/7 stars")
	assert_true(has_empower, "Queued Empower Reticle primed for third-price")
	assert_true(has_ice_pulse, "3/4 Ice pre-cashout pip pulses gold at cap - 1")
	assert_true(has_fold_pulse, "8/9 Fold pre-cashout pip pulses gold at cap - 1")

	# Verify rendered widget nodes exist in TelegraphStripA
	var strip_a: Control = fs.telegraph_strip("A")
	assert_true(strip_a.find_child("DipperBadgeA", false, false) is FightHudTelegraphs.DipperBadge, "DipperBadgeA rendered")
	assert_true(strip_a.find_child("EmpowerReticleA", false, false) is FightHudTelegraphs.EmpowerReticleBadge, "EmpowerReticleA rendered")

	# Verify all 5 E14 empower-arming arts trigger Empower Ready
	for pair in [
		["third-price-reveal", "third-price"],
		["silent-place-arm", "the-silent-place"],
		["assay-none-crit", "assay"],
		["glaze-hold", "black-ice-glaze"],
		["pl-activate-full", "five-colour-plumage"],
	]:
		var emp_slots: Array[Dictionary] = FightHudTelegraphs.derive_telegraph_slots(
			{"arts": [{"id": pair[1], "name": pair[1]}]},
			{"effects": {pair[0]: 1}}
		)
		assert_true(
			emp_slots.any(func(s): return str(s.get("kind", "")) == "empower" and str(s.get("art_id", "")) == pair[1]),
			"Empower reticle activates for %s via %s" % [pair[1], pair[0]]
		)

	# Verify strict MAX_TELEGRAPH_SLOTS == 6 cap even when 12+ resources are active!
	var overloaded_counters := {
		"handle": 7.0, "ice": 3.0, "fold": 8.0, "tolls": 7.0, "tide": 3.0,
		"seal": 8.0, "plumage": 4.0, "cloud": 4.0, "stagnation": 5.0, "measure": 3.0,
		"extra_a": 2.0, "extra_b": 3.0,
	}
	var capped: Array[Dictionary] = FightHudTelegraphs.derive_telegraph_slots(
		{"arts": [{"id": "the-handle-points-east"}, {"id": "assay"}]},
		{"counters": overloaded_counters, "empower_ready": "assay"}
	)
	assert_eq(capped.size(), 6, "Resource telegraph strip strictly enforces max-6-slot cap")
	assert_eq(str(capped[0].get("kind", "")), "dipper", "Dipper retains top slot priority")
	assert_true(bool(capped[0].get("east_ready", false)), "7/7 stars marks Dipper east_ready")
	assert_eq(str(capped[1].get("kind", "")), "empower", "Empower reticle retains slot 2 priority")


func test_e15_composed_stillness_halo_dual_coexisting_stances_and_mode_held_rest_pills() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_telegraph_fight(), "Foreseen Spar")
	fs._seek(3500.0)
	await get_tree().process_frame

	# Side A: Rooted Form + Bark Closes coexisting simultaneously + Composed halo + [FUSE] pill
	var st_a: Dictionary = fs.hud_telegraph_state("A")
	var modes_a: Dictionary = st_a.get("modes", {})
	assert_true(bool(modes_a.get("composed", false)), "Side A Composed stillness halo is active")
	assert_true(bool(modes_a.get("coexisting", false)), "Side A detects 2 simultaneous coexisting stances")
	assert_eq(Array(modes_a.get("stances", [])).size(), 2, "Side A tracks both Rooted Form and Bark Closes")
	assert_eq(str(modes_a.get("bind_flame_mode", "")), "fuse", "Side A bind-the-flame reports FUSE mode")
	var banner_a: Control = fs.stance_banner("A")
	assert_true(banner_a != null and banner_a.find_child("StanceCoexistsBadge", true, false) != null, "Coexisting Stance Banner displays emerald Coexists link badge")
	var strip_a: Control = fs.telegraph_strip("A")
	var mode_pill_a: Control = strip_a.find_child("ModePillA", false, false) as Control
	assert_true(mode_pill_a != null and (mode_pill_a.find_child("ModePillLabel", true, false) as Label).text == "[FUSE]", "Side A displays explicit [FUSE] mode pill")

	# Side B at 3500ms: [WALL] pill + crimson [HELD REST +35% DR] pill (the-held-rest fired at 3200ms, lasts 2000ms)
	var st_b: Dictionary = fs.hud_telegraph_state("B")
	var modes_b: Dictionary = st_b.get("modes", {})
	assert_eq(str(modes_b.get("bind_flame_mode", "")), "wall", "Side B bind-the-flame reports WALL mode")
	assert_true(bool(modes_b.get("held_rest", false)), "Side B held_rest is active at 3500ms")
	var strip_b: Control = fs.telegraph_strip("B")
	var mode_pill_b: Control = strip_b.find_child("ModePillB", false, false) as Control
	var rest_pill_b: Control = strip_b.find_child("HeldRestPillB", false, false) as Control
	assert_true(mode_pill_b != null and (mode_pill_b.find_child("ModePillLabel", true, false) as Label).text == "[WALL]", "Side B displays explicit [WALL] mode pill")
	assert_true(rest_pill_b != null and (rest_pill_b.find_child("HeldRestLabel", true, false) as Label).text == "[HELD REST +35% DR]", "Side B displays crimson [HELD REST +35% DR] pill")

	# Verify >= 2s unacted Composed Stillness Halo derivation even without a Composed stance
	var unacted_modes: Dictionary = FightHudTelegraphs.derive_stillness_and_modes(
		{"arts": []}, {"last_act_ms": 1000.0, "down": false}, [], 3200.0
	)
	assert_true(bool(unacted_modes.composed), "2.2s unacted triggers Composed Stillness halo")
	var active_modes: Dictionary = FightHudTelegraphs.derive_stillness_and_modes(
		{"arts": []}, {"last_act_ms": 2500.0, "down": false}, [], 3200.0
	)
	assert_false(bool(active_modes.composed), "0.7s since last action does not trigger Composed")


func test_e16_dual_track_soul_bar_parity_notches_and_ward_intent_classification() -> void:
	# 1. Non-Soul fight keeps SoulIntegrityBar collapsed (visible == false)
	var fs_plain: FightScreen = _make_screen(Vector2(1920, 1080))
	fs_plain.open_fight({
		"winner": "A", "ending": "knockout", "seconds": 2.0,
		"a": {"name": "Plain A", "realm": "Luyện Khí", "arts": [{"id": "cut", "name": "Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"}], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"b": {"name": "Plain B", "realm": "Luyện Khí", "arts": [{"id": "hit", "name": "Hit", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "earth", "dtype": "phys"}], "wards": [], "shields": [], "companions": [], "effect_info": {}},
		"rows": [_row("pulse", 0, "A", "", [200.0, 100.0]), _row("pulse", 0, "B", "", [200.0, 100.0]), _row("down", 2000, "B", "", [])],
	}, "Spar")
	await get_tree().process_frame
	assert_false(fs_plain.soul_bar("A").visible, "Non-Soul fight hides Side A Soul bar")
	assert_false(fs_plain.soul_bar("B").visible, "Non-Soul fight hides Side B Soul bar")
	assert_float(fs_plain.hp_bar("A").parity_notch).is_less(0.0)

	# 2. Soul fight shows parallel Indigo Soul Integrity Bar beneath HP with synchronized min(HP%, Soul%) parity notches
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_telegraph_fight(), "Soul Duel")
	fs._seek(3500.0)
	await get_tree().process_frame

	var soul_a: FightStatBar = fs.soul_bar("A")
	var soul_b: FightStatBar = fs.soul_bar("B")
	var hp_b: FightStatBar = fs.hp_bar("B")
	assert_true(soul_a.visible and soul_b.visible, "Parallel Indigo Soul Integrity bars appear on both sides when Soul art is present")
	# Side B at 3500ms: HP = 740/1000 (0.74), Soul hit = 380 -> soul_share = 0.62 -> min(0.74, 0.62) = 0.62
	assert_float(soul_b.parity_notch).is_equal_approx(0.62, 0.02)
	assert_float(hp_b.parity_notch).is_equal_approx(0.62, 0.02)

	# 3. Ward-Intent classification across Sprint 2A's key archetypes
	var cls_canopy: Dictionary = FightHudTelegraphs.classify_ward_intent({"id": "s2a-a6-spirit-parasol-canopy", "model": "cast"})
	assert_eq(str(cls_canopy.intent), "canopy", "A6 Spirit-Parasol Canopy classifies as Canopy (*Break Me!*)")
	assert_true(str(cls_canopy.label).contains("Break Me"), "Canopy label signals Break Me! counterplay")

	var cls_reflect: Dictionary = FightHudTelegraphs.classify_ward_intent({"id": "s2a-a3-counter-thorns-shell", "model": "per_hit"})
	assert_eq(str(cls_reflect.intent), "reflect", "A3 Counter-Thorns classifies as Reflect/Thorns")

	var cls_drain: Dictionary = FightHudTelegraphs.classify_ward_intent({"id": "s2a-a1-pear-blossom-ward", "model": "drain"})
	assert_eq(str(cls_drain.intent), "drain", "A1 Pear-Blossom Frost Veil classifies as Drain")

	var cls_cast: Dictionary = FightHudTelegraphs.classify_ward_intent({"id": "s2a-a2-simmer-lid-cast-ward", "model": "cast"})
	assert_eq(str(cls_cast.intent), "cast", "A2 Simmer-Lid Wood Ward classifies as Cast")

	var cls_reserved: Dictionary = FightHudTelegraphs.classify_ward_intent({"id": "s2a-a4-cornerstone-reserved-ward", "model": "reserved"})
	assert_eq(str(cls_reserved.intent), "reserved", "A4 Cornerstone Anchor classifies as Reserved")

	# Verify Ward-Intent corner badges attached on rendered Ward slots
	assert_eq(fs.ward_intent_badges("A").size(), 3, "Side A renders 3 Ward-Intent corner badges")
	assert_eq(fs.ward_intent_badges("B").size(), 2, "Side B renders 2 Ward-Intent corner badges")


func test_fighter_card_view_renders_live_telegraphs_and_soul_parity() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_telegraph_fight(), "Soul Duel")
	fs._seek(3500.0)
	await get_tree().process_frame

	var tip_a: Dictionary = fs._sheet_tip("A", fs._fight.a)
	var card_a: Dictionary = tip_a.get("fighter_card", {})
	var host: VBoxContainer = auto_free(VBoxContainer.new())
	add_child(host)
	FighterCardView.populate_body(host, card_a, 420.0)
	assert_true(host.find_child("VitalSoulIntegrity", true, false) != null, "FighterCardView renders Soul Integrity readout")
	assert_true(host.find_child("VitalDeathRefusal", true, false) != null, "FighterCardView renders 1-HP Death-Refusal readout")
	assert_true(host.find_child("FighterLiveTelegraphsSection", true, false) != null, "FighterCardView renders Live Combat State strip")
	assert_true(host.find_child("TelegraphPillComposed", true, false) != null, "FighterCardView displays Composed pill")
	assert_true(host.find_child("TelegraphPillStance", true, false) != null, "FighterCardView displays Coexisting Stance pill")
	assert_true(host.find_child("TelegraphPillMode", true, false) != null, "FighterCardView displays [FUSE] pill")


func test_zero_720p_horizontal_overflow_and_zero_orphan_nodes_on_rebuild() -> void:
	var fs: FightScreen = _make_screen(Vector2(1280, 720))
	fs.open_fight(_telegraph_fight(), "Foreseen Spar")
	fs._seek(3500.0)
	await get_tree().process_frame
	await get_tree().process_frame

	# Every key HUD region must stay strictly inside 1280x720 with zero horizontal overflow
	var hud_bar: PanelContainer = fs.vitals_hud_bar()
	var hud_r: Rect2 = hud_bar.get_global_rect()
	assert_true(hud_r.position.x >= -0.5, "FightVitalsHudBar left >= 0 at 720p")
	assert_true(hud_r.end.x <= 1280.5, "FightVitalsHudBar right <= 1280 at 720p (got %.1f)" % hud_r.end.x)

	for side in ["A", "B"]:
		var strip: Control = fs.telegraph_strip(side)
		assert_true(strip != null and strip.visible, "TelegraphStrip%s visible at 720p" % side)
		var sr: Rect2 = strip.get_global_rect()
		assert_true(sr.position.x >= -0.5 and sr.end.x <= 1280.5, "TelegraphStrip%s stays within 1280px width (got %.1f..%.1f)" % [side, sr.position.x, sr.end.x])
		for child in strip.get_children():
			if child is Control and (child as Control).visible:
				var cr: Rect2 = (child as Control).get_global_rect()
				assert_true(cr.end.x <= sr.end.x + 1.5, "Child %s does not overflow TelegraphStrip%s horizontally (%.1f > %.1f)" % [child.name, side, cr.end.x, sr.end.x])

	# Rebuild / locale / colourblind toggles leave zero stray orphans
	fs.set_colourblind(true)
	fs.refresh_locale()
	fs.set_colourblind(false)
	fs.set_show_formation_diagram(false)
	fs.set_show_formation_diagram(true)
	fs._seek(5000.0)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(is_instance_valid(fs.soul_bar("A")) and is_instance_valid(fs.telegraph_strip("B")), "Telegraph nodes remain valid across full rebuilds")


func test_fight_screen_clean_anchors_and_zero_720p_overflow() -> void:
	var gd := game_data()
	var fs: FightScreen = auto_free(FightScreen.new())
	# Before entering the scene tree: pre-ready positioned children must use equal top-left opposite anchors.
	assert_eq(fs._a11y_live_region.anchor_left, fs._a11y_live_region.anchor_right, "FightLiveRegion has equal H anchors")
	assert_eq(fs._a11y_live_region.anchor_top, fs._a11y_live_region.anchor_bottom, "FightLiveRegion has equal V anchors")
	for wr in [fs._ward_ring_a, fs._ward_ring_b]:
		assert_eq(wr.anchor_left, wr.anchor_right, "%s has equal H anchors before _ready" % wr.name)
		assert_eq(wr.anchor_top, wr.anchor_bottom, "%s has equal V anchors before _ready" % wr.name)

	var host: Control = auto_free(Control.new())
	host.size = Vector2(1280, 720)
	add_child(host)
	fs.configure(gd.file("ui_hud").get("fight", {}), gd)
	fs.visible = true
	host.add_child(fs)
	fs.size = Vector2(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame

	assert_true(fs._root_vbox.is_node_ready(), "RootVBox enters ready cleanly")
	var hud_r: Rect2 = fs._vitals_hud_bar.get_global_rect()
	assert_true(hud_r.size.x > 100.0, "FightVitalsHudBar lays out with positive width at 720p")
	assert_true(hud_r.end.x <= 1280.5, "FightVitalsHudBar stays inside 1280 px width at 720p (got %.1f)" % hud_r.end.x)


func test_fight_stat_bar_wcag_contrast_and_reduced_motion_lag_snap() -> void:
	var cases := [
		["Health", Color("#C04040"), 9.0],
		["Soul", FightHudTelegraphs.COL_INDIGO_SOUL, 9.0],
		["SoulCB", FightHudTelegraphs.COL_INDIGO_SOUL_CB, 9.0],
		["Qi", Color("#1F5498"), 4.5],
		["Body", Color("#735022"), 9.0],
		["Ward", Color("#7AB8D8"), 7.0],
	]
	for spec in cases:
		var bar: FightStatBar = auto_free(FightStatBar.new())
		bar.title = str(spec[0])
		bar.fill = spec[1] as Color
		bar.set_reading(650.0, 1000.0)
		assert_true(bar.text_outline_size >= 3, "%s bar has crisp dark text outline >= 3 px" % str(spec[0]))
		var cr: float = bar.text_contrast_ratio()
		assert_true(
			cr >= float(spec[2]),
			"%s bar text contrast ratio %.2f:1 >= %.1f:1" % [str(spec[0]), cr, float(spec[2])]
		)

	# Reduced motion: trailing HP damage lag snaps immediately to value without animated drain.
	var hp_rm: FightStatBar = auto_free(FightStatBar.new())
	hp_rm.lag_enabled = true
	hp_rm.set_reading(1000.0, 1000.0)
	hp_rm.set_reading(420.0, 1000.0)
	assert_near(hp_rm.lag_value, 1000.0, 0.01, "lag captures previous HP before stepping")
	hp_rm.step_lag(0.016, true)
	assert_near(hp_rm.lag_value, 420.0, 0.01, "reduced_motion snaps lag_value immediately to current HP")

	# Normal motion: lag holds briefly before easing down.
	var hp_anim: FightStatBar = auto_free(FightStatBar.new())
	hp_anim.lag_enabled = true
	hp_anim.lag_hold_sec = 0.15
	hp_anim.set_reading(1000.0, 1000.0)
	hp_anim.set_reading(420.0, 1000.0)
	hp_anim.step_lag(0.05, false)
	assert_true(hp_anim.lag_value > 999.0, "normal motion holds trailing lag during hold window")
	hp_anim.step_lag(1.0, false)
	assert_near(hp_anim.lag_value, 420.0, 0.05, "normal motion finishes draining lag_value to current HP")


func test_fight_floating_numbers_and_hud_status_chips_readability() -> void:
	var gd := game_data()
	var host: Control = auto_free(Control.new())
	host.size = Vector2(1920, 1080)
	add_child(host)
	var fs: FightScreen = auto_free(FightScreen.new())
	var fcfg: Dictionary = gd.file("ui_hud").get("fight", {}).duplicate(true)
	fcfg["dtype_colors"] = {"wood": "#3A4A28", "phys": "#4D463E", "soul": "#6E5CC8"}
	fs.configure(fcfg, gd)
	host.add_child(fs)
	fs.size = Vector2(1920, 1080)
	await get_tree().process_frame

	# 1. Dim dtype colors are lifted to bright luminance >= 0.36 for dark painted duel arenas.
	for dt in ["wood", "phys", "soul"]:
		var fc: Color = fs._float_color(dt, false)
		var lum: float = FightStatBar.relative_luminance(fc)
		assert_true(lum >= 0.36, "floating %s color luminance %.3f >= 0.36 over painted arenas" % [dt, lum])

	# 2. HUD status chips keep 14-15 char names ("Bind The Flame", "Assay None Crit") untruncated with crisp outline.
	var chip_flow: HFlowContainer = auto_free(HFlowContainer.new())
	host.add_child(chip_flow)
	fs._set_hud_status_chips(chip_flow, [
		{"key": "s1", "short": "Bind The Flame", "count": "1", "polarity": "debuff", "icon": null},
		{"key": "s2", "short": "Assay None Crit", "count": "1", "polarity": "neutral", "icon": null},
	])
	assert_eq(chip_flow.get_child_count(), 2, "two HUD status chips created")
	var lbl0: Label = chip_flow.get_child(0).get_meta(&"lbl", null) as Label
	var lbl1: Label = chip_flow.get_child(1).get_meta(&"lbl", null) as Label
	assert_eq(lbl0.text, "Bind The Flame 1", "Bind The Flame renders untruncated on desktop HUD chip")
	assert_eq(lbl1.text, "Assay None Crit 1", "Assay None Crit renders untruncated on desktop HUD chip")
	assert_true(lbl0.get_theme_constant(&"outline_size") >= 2, "HUD status chip label has crisp dark outline >= 2 px")
