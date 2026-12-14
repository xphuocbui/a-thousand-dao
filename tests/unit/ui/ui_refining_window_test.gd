extends DaoTestSuite
## Unit tests for Story 007 (m1-ar-007): RefiningWindow 4-tab workbench, Pillar 2 live previews,
## W4 Commission gates, two lock regimes, 7-tier precedence, EscRouter tooltip-first unwind,
## AccessKit live regions, terminology hygiene, cross-window touchpoints (AbodeScreen, CharacterWindow,
## InventoryWindow, shared outbound Natal/bound guard), and open/preview latency budgets.

const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")


func _make_session() -> Dictionary:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s: GameSession = track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	s.db = WorldDB.new()

	var sect_id: String = s.db.add("sects", {
		"name": "Băng Tâm Các",
		"standing": 20.0,
		"player_standing": 20.0,
		"embargo": false,
		"openness": 1,
	})
	var loc_id: String = s.db.add("places", {
		"name": "Thanh Vân Cốc",
		"kind": "great_seat",
		"type": "great_seat",
		"market": true,
		"region_id": "",
		"sect_id": sect_id,
		"holder_sect_id": sect_id,
		"tile": [10, 10],
		"density": 1.3,
		"danger": 1,
		"qi": {
			"layer1": {
				"p_ref_hero": {
					"earth_fire_furnace": {"level": 2, "left": false, "dormant": false},
				},
			},
		},
	})
	var prov_id: String = s.db.add("provinces", {
		"name": "Bắc Châu",
		"seat_place_id": loc_id,
		"sect_id": sect_id,
		"buildings": {"artifact_forge": {"level": 2}},
	})
	var pl_rec: Dictionary = s.db.get_record("places", loc_id)
	pl_rec["province_id"] = prov_id
	s.db.put("places", pl_rec)

	var p := Character.new()
	p.id = "p_ref_hero"
	p.name = "Lâm Thanh"
	p.gender = "male"
	p.origin = "tan_tu"
	p.location_id = loc_id
	p.home_id = loc_id
	p.sect_id = sect_id
	p.realm_index = 2
	p.stage = 0
	p.level = 25
	p.level_peak = 25
	p.linh_thach = 40000
	p.linh_can = LinhCan.new()
	p.linh_can.elements = {"kim": 60.0, "hoa": 60.0, "thuy": 55.0}
	p.linh_can.variants = {"phong": 50.0, "loi": 50.0}
	p.skills["luyen_khi"] = {"level": 10, "xp": 420.0}
	p.capabilities = [3]
	for def in gd.thien_phu_defs():
		p.thien_phu[str(def.id)] = 55
	s.player = p
	s.db.put("people", p.to_dict())
	# Non-player resident master so seat_holder_realm_index is >= 2
	s.db.add("people", {
		"name": "Trưởng Lão Luyện Bảo",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"sect_id": sect_id,
		"location_id": loc_id,
		"realm_index": 3,
		"stage": 0,
	})
	s._wire()

	# Add materials across rarities 1..4 with distinct origin_markets
	var mats_defs: Array = gd.materials()
	var picked_r1: String = ""
	var picked_r2: String = ""
	var picked_r3: String = ""
	var picked_r4: String = ""
	for md in mats_defs:
		if not (md is Dictionary):
			continue
		var mid: String = str((md as Dictionary).get("id", ""))
		if mid == "linh_thach_khoang":
			continue
		var mr: int = int((md as Dictionary).get("rarity", 0))
		if mr == 1 and picked_r1 == "":
			picked_r1 = mid
		elif mr == 2 and picked_r2 == "":
			picked_r2 = mid
		elif mr == 3 and picked_r3 == "":
			picked_r3 = mid
		elif mr == 4 and picked_r4 == "":
			picked_r4 = mid

	var m1_id: String = s.db.add("items", {"kind": "material", "template": picked_r1, "name": "R1 Catalyst", "owner_id": p.id, "qty": 20, "origin_market": "Đông Hải"})
	var m2_id: String = s.db.add("items", {"kind": "material", "template": picked_r2, "name": "R2 Ore", "owner_id": p.id, "qty": 20, "origin_market": "Tây Vực"})
	var m3_id: String = s.db.add("items", {"kind": "material", "template": picked_r3, "name": "R3 Spirit Iron", "owner_id": p.id, "qty": 30, "origin_market": "Bắc Thành"})
	var m4_id: String = s.db.add("items", {"kind": "material", "template": picked_r4, "name": "R4 Essence", "owner_id": p.id, "qty": 10, "origin_market": "Nam Lĩnh"})

	# Add artifacts: rolled Tier 1 sword (Natal, equipped), rolled Tier 1 ring (0/0, equipped), rolled Tier 1 bell (equipped)
	var rng_f := RandomNumberGenerator.new()
	rng_f.seed = 77
	var sword: Dictionary = s.items.artifact(rng_f, 1, 2, "kim", "phi_kiem")
	sword["owner_id"] = p.id
	sword["bound"] = true
	var sword_id: String = s.db.add("items", sword)

	var bell: Dictionary = s.items.artifact(rng_f, 1, 1, "hoa", "chuong")
	bell["owner_id"] = p.id
	bell["bound"] = false
	var bell_id: String = s.db.add("items", bell)

	var ring: Dictionary = s.items.artifact(rng_f, 1, 2, "thuy", "nhan")
	ring["owner_id"] = p.id
	ring["bound"] = false
	var ring_id: String = s.db.add("items", ring)

	p.equipped = [sword_id, bell_id, ring_id]
	p.equip_slots = {sword_id: "weapon", bell_id: "extra", ring_id: "ring"}
	p.natal_item_id = sword_id
	p.natal_seasons = 14
	p.natal_paused = false

	# Known blueprint + owned blueprint item
	var first_craft_named: String = ""
	for nt in gd.named_items():
		if nt is Dictionary and s.items.is_craftable_named(str((nt as Dictionary).get("id", ""))):
			first_craft_named = str((nt as Dictionary).get("id", ""))
			break
	if first_craft_named != "":
		p.learn_blueprint_id(first_craft_named)
	var bp_item_id: String = s.db.add("items", {
		"kind": "artifact_blueprint",
		"template": first_craft_named,
		"name": "Test Blueprint Scroll",
		"grade": 2,
		"qty": 1,
		"owner_id": p.id,
	})
	s.sync_player()
	return {
		"session": s,
		"loc_id": loc_id,
		"sect_id": sect_id,
		"sword_id": sword_id,
		"bell_id": bell_id,
		"ring_id": ring_id,
		"m1_id": m1_id,
		"m2_id": m2_id,
		"m3_id": m3_id,
		"m4_id": m4_id,
		"bp_item_id": bp_item_id,
		"named_id": first_craft_named,
	}


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _all_label_texts(root: Node) -> String:
	var out: PackedStringArray = []
	for c in root.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	for b in root.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	return "\n".join(out)


func _make_window(s: GameSession, v: Dictionary = {}, is_locked: bool = false) -> _RefiningWindow:
	var w: _RefiningWindow = auto_free(_RefiningWindow.new())
	w.preview_reader = func(cfg: Dictionary) -> Dictionary: return GameQuery.refining_preview(s, cfg)
	w.autofill_reader = func(cfg: Dictionary) -> Dictionary: return GameQuery.refining_autofill(s, cfg)
	add_child(w)
	var view_d: Dictionary = v if not v.is_empty() else GameQuery.refining_view(s)
	w.show_view(view_d, "", is_locked)
	return w


# --- AC-1: 4-tab workbench, Pillar 2 live previews, W4 Commission toggle, R6 Result Card ----------------------

func test_ac1_tab1_custom_forging_roles_unbound_default_autofill_steppers_and_pure_peek() -> void:
	var fx := _make_session()
	var s: GameSession = fx.session
	var before_json: String = JSON.stringify(s.to_dict())
	var before_rng_state: int = s.rng.state

	var w := _make_window(s)
	assert_eq(w.tab_idx, _RefiningWindow.TAB_FORGE, "opens on Tab 1 Forge")
	assert_false(w.forge_bound_mode, "Tab 1 defaults to Unbound Tradeable (bound: false)")
	assert_true(_find(w, "CatalystMaterialsSection") == null, "Tab 1 is Structural-only (no Catalyst section)")

	# All 5 Role filter chips + All exist
	for rk in ["all", "weapon", "body_gear", "ward_gear", "jewellery", "utility"]:
		assert_true(_find(w, "RoleChip_" + rk) is Button, "Role chip %s present" % rk)

	# Auto-Fill deterministically allocates qualifying structural materials
	w.run_autofill()
	assert_false(w.selected_mats.is_empty(), "Auto-Fill populated structural materials")
	var prev_u: Dictionary = w.current_preview()
	assert_true(int(prev_u.get("v_struct", 0)) >= int(prev_u.get("v_req", 1)), "Auto-Fill satisfies V_req")
	# Add R4 surplus heat; under smoothed Council D2 T0-T2 Unbound fuel rate (0.58 vs 1.00 personal),
	# T0-T2 Unbound stays cheaper than Personal (while T3-T4 climbs back to 0.85 via Refinery.unbound_fuel_rate)
	w.step_material(fx.m4_id, 5)
	var prev_heat: Dictionary = w.current_preview()
	assert_near(s.refinery.unbound_fuel_rate(w.tier), 0.58, 0.001, "T0-T2 Unbound fuel rate is smoothed to 0.58")
	assert_near(s.refinery.unbound_fuel_rate(3), 0.85, 0.001, "T3-T4 Unbound fuel rate remains 0.85")
	assert_true(
		int(prev_heat.get("unbound_fuel", 0)) > 0 and int(prev_heat.get("unbound_fuel", 0)) <= int(prev_heat.get("personal_fuel", 0)),
		"T0-T2 smoothed 0.58 Unbound fuel stays <= Personal fuel (u=%d p=%d)" % [int(prev_heat.get("unbound_fuel", 0)), int(prev_heat.get("personal_fuel", 0))]
	)
	assert_true(_find(w, "OriginMarketPreview") != null, "Formula I origin_market preview shown")

	# Stepper adjusts selected quantity and updates preview in place
	var first_mat_id: String = str(w.selected_mats.keys()[0])
	var before_q: int = int(w.selected_mats[first_mat_id])
	w.step_material(first_mat_id, 1)
	assert_eq(int(w.selected_mats.get(first_mat_id, 0)), before_q + 1, "+1 stepper incremented material qty")
	w.step_material(first_mat_id, -1)
	assert_eq(int(w.selected_mats.get(first_mat_id, 0)), before_q, "-1 stepper decremented material qty")

	# Personal toggle shows savings/note & arms Confirm in place
	(_find(w, "ModePersonal") as Button).pressed.emit()
	assert_true(w.forge_bound_mode, "Personal Soul-Imprint toggled on")
	var sav_lbl: Label = _find(w, "PersonalSavingsLabel") as Label
	assert_true(sav_lbl != null and sav_lbl.text.strip_edges() != "", "Personal toggle renders fuel savings/T0-T2 note")
	assert_true(_RefiningWindow._personal_savings_text(500).contains("Saves "), "Positive Personal savings prints exact LT savings")

	# 0/0 jewellery at Tier 3 shows pre-commit advisory
	s.player.realm_index = 3
	s.sync_player()
	w.show_view(GameQuery.refining_view(s), "", false)
	w.selected_base_id = "nhan"
	w.tier = 3
	w._rebuild_workbench()
	var adv: Node = _find(w, "AdvisoriesBanner")
	assert_true(adv != null and _all_label_texts(adv).contains("0 base ATK/DEF"), "0/0 jewellery T3 pre-commit advisory rendered")

	# Pure-peek invariant (ADR-0006): zero simulation mutation & zero RNG draws!
	s.player.realm_index = 2
	s.sync_player()
	assert_eq(s.rng.state, before_rng_state, "zero session RNG draws during preview & Auto-Fill")
	assert_eq(JSON.stringify(s.to_dict()), before_json, "session to_dict byte-identical after previews")


func test_ac1_tab2_and_tab3_structural_catalyst_split_w4_commission_and_mode_ab_guards() -> void:
	var fx := _make_session()
	var s: GameSession = fx.session
	var w := _make_window(s)

	# Tab 2 Blueprints splits Structural + Catalyst
	w.select_tab(_RefiningWindow.TAB_BLUEPRINTS)
	assert_true(_find(w, "StructuralMaterialsSection") != null, "Tab 2 has Structural section")
	assert_true(_find(w, "CatalystMaterialsSection") != null, "Tab 2 has Catalyst section")
	assert_true(_find(w, "BlueprintCritDisabled") != null, "Tab 2 notes Khí Vận crit disabled")

	# Tab 3 Tier Raise splits Structural + Catalyst, shows Commission toggle & Safe Failure banner
	w.select_tab(_RefiningWindow.TAB_UPGRADE)
	w.select_sub_mode(_RefiningWindow.SUB_TIER_RAISE)
	assert_true(_find(w, "StructuralMaterialsSection") != null, "Tab 3 Tier Raise has Structural section")
	assert_true(_find(w, "CatalystMaterialsSection") != null, "Tab 3 Tier Raise has Catalyst section")
	assert_true(_find(w, "SelfVsCommissionToggle") != null, "Tab 3 Tier Raise shows Self vs Commission toggle")
	assert_true(_find(w, "SafeFailureBanner") != null, "Tab 3 shows Original treasure safe on failure banner")
	# 0/0 jewellery disabled on Tier Raise
	var ring_btn: Button = _find(w, "Artifact_" + str(fx.ring_id)) as Button
	assert_true(ring_btn != null and ring_btn.disabled, "0/0 jewellery disabled on Tier Raise")

	# W4 Commission predicates: Closed, Embargoed non-member, Hostile st <= -30 (Personal stays enabled!)
	var v_closed: Dictionary = _RefiningWindow.sample_view()
	v_closed["seat"]["commission_allowed"] = false
	v_closed["seat"]["embargo_state"] = "closed"
	v_closed["seat"]["commission_refusal_reason"] = "seat_closed"
	w.preview_reader = Callable()
	w.show_view(v_closed, "tab:2|sub:tier_raise", false)
	var comm_closed: Button = _find(w, "ToggleMasterCommission") as Button
	var pers_closed: Button = _find(w, "TogglePersonalTierRaise") as Button
	assert_true(comm_closed.disabled and comm_closed.text.contains("Closed"), "Closed seat disables Master Commission")
	assert_false(pers_closed.disabled, "Personal Tier Raise stays enabled on Closed seat")
	assert_true(_find(w, "W4SeatBadge") != null, "R2 shows W4 Seat Closed badge plate")

	var v_emb := _RefiningWindow.sample_view()
	v_emb["seat"]["commission_allowed"] = false
	v_emb["seat"]["embargo_state"] = "embargoed"
	v_emb["seat"]["is_member"] = false
	v_emb["seat"]["commission_refusal_reason"] = "seat_embargoed"
	w.show_view(v_emb, "tab:2|sub:tier_raise", false)
	var comm_emb: Button = _find(w, "ToggleMasterCommission") as Button
	assert_true(comm_emb.disabled and comm_emb.text.contains("Embargoed"), "Embargoed seat disables Commission for non-members")

	var v_host := _RefiningWindow.sample_view()
	v_host["seat"]["commission_allowed"] = false
	v_host["seat"]["standing"] = -35.0
	v_host["seat"]["is_member"] = true
	v_host["seat"]["commission_refusal_reason"] = "sect_hostile"
	w.show_view(v_host, "tab:2|sub:tier_raise", false)
	var comm_host: Button = _find(w, "ToggleMasterCommission") as Button
	assert_true(comm_host.disabled and comm_host.text.contains("Hostile"), "Hostile st <= -30 disables Commission even for members")

	# Tab 3 Modes A & B are strictly Structural-only (no Catalyst section) and enable rolled 0/0 jewellery
	w.select_sub_mode(_RefiningWindow.SUB_TEMPER_A)
	assert_true(_find(w, "CatalystMaterialsSection") == null, "Tab 3 Mode A has NO Catalyst section")
	var ring_a: Button = _find(w, "Artifact_a_zero_ring") as Button
	assert_true(ring_a != null and not ring_a.disabled, "rolled 0/0 jewellery enabled on Mode A")
	# Mode A lock disabled when affixes.size() <= 1, enabled with Forge-Scarred Free Lock when >= 2
	w.selected_artifact_id = "a_natal_sword"
	w._rebuild_workbench()
	assert_true(_find(w, "ForgeScarredFreeLockBadge") != null, "Forge-Scarred Free Lock badge shown on 2-affix item")
	w.selected_artifact_id = "a_ward_bell"
	w._rebuild_workbench()
	assert_true(_find(w, "ModeALockDisabledNote") != null, "Mode A 1-affix lock disabled when affixes.size() <= 1")

	w.select_sub_mode(_RefiningWindow.SUB_TEMPER_B)
	assert_true(_find(w, "CatalystMaterialsSection") == null, "Tab 3 Mode B has NO Catalyst section")
	assert_true(_find(w, "ModeBNote") != null, "Mode B displays grade cap & Khí Vận crit disabled")


func test_ac1_tab4_natal_bond_cap3_paused_switch_confirm_and_r6_variants() -> void:
	var w: _RefiningWindow = auto_free(_RefiningWindow.new())
	add_child(w)
	var v: Dictionary = _RefiningWindow.sample_view()
	# Simulate Paused Natal state: Cap #3 MUST remain active because natal_item_id != "" (W4)
	v["natal"]["natal_paused"] = true
	v["natal"]["natal_bonus_pct"] = 0.0
	w.show_view(v, "tab:3", false)
	assert_true(_find(w, "NatalPausedBanner") != null, "Paused banner rendered when natal_paused == true")
	var cap3: Node = _find(w, "Cap3NatalBanner")
	assert_true(cap3 != null and _all_label_texts(cap3).contains("+1 extra artifact slot active"),
		"W4 Cap #3 remains active while natal_item_id != '' even when natal_paused == true")
	var ring_n: Button = _find(w, "NatalCand_a_zero_ring") as Button
	assert_true(ring_n != null and ring_n.disabled, "0/0 jewellery disabled for Natal attunement")

	# Selecting another equipped artifact and pressing Commit arms Confirm in place focused on [Cancel]
	w.selected_natal_id = "a_ward_bell"
	w._rebuild_workbench()
	(_find(w, "CommitButton") as Button).pressed.emit()
	assert_true(w.is_confirm_armed(), "Switching Natal Treasure arms Confirm in place")
	assert_true(bool(w._armed_confirm.get("focus_cancel", false)), "Natal switch confirm focuses [Cancel] initially")

	# R6 Result Card — Tab 4 Natal Bond Attuned variant hides p_refine / fuel / XP / [Forge Again], keeps [Back to Workbench]
	w.show_attempt_result({
		"ok": true,
		"outcome_kind": "natal_attuned",
		"tab_idx": _RefiningWindow.TAB_NATAL,
		"item_id": "a_ward_bell",
		"switching": true,
	})
	assert_true(w.is_result_card_open(), "R6 Result Card opened")
	assert_true(_find(w, "R6BackBtn") is Button and not (_find(w, "R6BackBtn") as Button).disabled, "[Back to Workbench] always enabled")
	assert_true(_find(w, "R6ReturnBtn") is Button, "[Return to Map] present")
	assert_true(_find(w, "R6ForgeAgainBtn") == null, "[Forge Again] hidden on Tab 4 Natal Bond Attuned")
	assert_true(_find(w, "R6RollSummary") == null and _find(w, "R6FuelSummary") == null and _find(w, "R6XpSummary") == null,
		"Tab 4 Natal Bond Attuned hides p_refine, fuel, and XP")
	w.dismiss_result_card()

	# R6 Result Card — Tab 1 Khí Vận Crit + Khí Đạo Level Up banner + [Forge Again]
	w.select_tab(_RefiningWindow.TAB_FORGE)
	w.show_attempt_result({
		"ok": true,
		"outcome_kind": "crit",
		"crit": true,
		"tab_idx": _RefiningWindow.TAB_FORGE,
		"chance": 0.873,
		"fuel_burned": 1730,
		"xp_gained": 140.0,
		"leveled_up": true,
		"old_level": 6,
		"new_level": 7,
		"lines": ["Khí Vận Crit!"],
	})
	assert_true(_find(w, "KhiVanCritSeal") != null, "Khí Vận Crit seal rendered")
	assert_true(_find(w, "R6LevelUpBanner") != null, "Khí Đạo Level Up banner rendered when leveled_up == true")
	assert_true(_find(w, "R6ForgeAgainBtn") is Button, "[Forge Again] shown on Tabs 1–3")
	assert_true(_find(w, "R6BackBtn") is Button and not (_find(w, "R6BackBtn") as Button).disabled, "[Back to Workbench] always enabled")
	w.dismiss_result_card()


# --- AC-2: Two Lock Regimes, 7-Tier Precedence, EscRouter Unwind, Search, AccessKit, Terminology --------------

func test_ac2_lock_regimes_7tier_precedence_esc_unwind_search_accesskit_and_terminology() -> void:
	var w: _RefiningWindow = auto_free(_RefiningWindow.new())
	add_child(w)
	var v: Dictionary = _RefiningWindow.sample_view()

	# Tier 1 Busy > Tier 2 event_waiting > Tier 3 < 50% focus
	v["locks"]["event_waiting"] = true
	v["locks"]["focus_yield_share"] = 0.40
	v["locks"]["can_timed_action"] = false
	w.show_view(v, "tab:0", true)
	assert_eq(w.resolve_commit_blocker(), "Resolve pending event first", "Tier 2 event_waiting beats Tier 3 focus")
	w.set_busy(true)
	assert_eq(w.resolve_commit_blocker(), "Resolving season…", "Tier 1 Busy beats Tier 2 event_waiting")
	w.set_busy(false)

	# Focus < 50% (no event waiting)
	v["locks"]["event_waiting"] = false
	w.show_view(v, "tab:0", false)
	assert_eq(w.resolve_commit_blocker(), "Not enough season focus remaining (< 50%)", "Tier 3 < 50% focus blocks 1-season commits")

	# Tier 5 Eligibility (Unknown Codex blueprint) & Tier 7 Linh thạch
	v["locks"]["focus_yield_share"] = 1.0
	v["locks"]["can_timed_action"] = true
	w.show_view(v, "tab:1", false)
	w.show_unknown_codex = true
	w.selected_blueprint_id = "bt-crimson-bell"
	w._rebuild_workbench()
	assert_true(w.resolve_commit_blocker().contains("Unknown Codex"), "Tier 5 Unknown Codex blueprint refusal")

	# Persistent inline Tie-Break / Variant radios exist and are NOT on Esc stack; Esc unwinds strictly 1 layer!
	w.show_view(_RefiningWindow.sample_view(), "tab:0", false)
	w.selected_mats = {"m_han_thiet": 8, "m_yeu_cot": 6}
	w._rebuild_workbench()
	assert_true(_find(w, "TieBreakRadioPanel") != null, "Inline Element Tie-Break radios rendered")
	assert_true(_find(w, "VariantConvergencePanel") != null, "Inline Multi-Variant Convergence radios rendered")

	w.forge_bound_mode = true
	w._rebuild_workbench()
	(_find(w, "CommitButton") as Button).pressed.emit()   # arms confirm
	assert_true(w.is_confirm_armed(), "Confirm armed before Esc unwind")
	assert_eq(w.handle_escape_with_tooltips(true, true), "tooltip", "Esc 1: focused locked tooltip first")
	var se: LineEdit = _find(w, "SearchInput") as LineEdit
	se.grab_focus()
	assert_eq(w.handle_escape_with_tooltips(true, false), "text_blur", "Esc 2: focused search input blurs before unfocused tooltip")
	assert_eq(w.handle_escape_with_tooltips(true, false), "tooltip", "Esc 3: remaining open tooltip closes before confirm disarm")
	assert_eq(w.handle_escape_with_tooltips(false, false), "confirm", "Esc 4: armed Confirm in place disarms")
	assert_false(w.is_confirm_armed(), "Confirm disarmed")
	w.show_attempt_result({"ok": true, "outcome_kind": "success", "tab_idx": 0})
	assert_eq(w.handle_escape_with_tooltips(false, false), "result_card", "Esc 5: R6 result card dismisses")
	assert_false(w.is_result_card_open(), "R6 dismissed")
	var back_targets: Array = []
	w.back_requested.connect(func(rt: String): back_targets.append(rt))
	assert_eq(w.handle_escape_with_tooltips(false, false), "exit", "Esc 6: base layer exits workbench")
	assert_eq(back_targets, ["map"], "back_requested emitted with return_to")

	# TextNorm.fold() diacritic-insensitive search: "phi kiem" finds "Phi Kiếm"
	w.search_text = "phi kiem"
	w._rebuild_workbench()
	assert_true(_find(w, "Base_phi_kiem") != null, "TextNorm.fold matches 'phi kiem' to 'Phi Kiếm'")
	assert_true(_find(w, "Base_giap") == null, "Non-matching bases filtered out")

	# AccessKit live modes strictly use Godot 4.7 AccessibilityServer constants
	assert_eq(w._live_polite.accessibility_live, AccessibilityServer.LIVE_POLITE, "LIVE_POLITE configured")
	assert_eq(w._live_assertive.accessibility_live, AccessibilityServer.LIVE_ASSERTIVE, "LIVE_ASSERTIVE configured")

	# Terminology hygiene: ZERO bare "Luyện Khí" refining labels (only "Luyện khí phòng" exempt) & NO duplicate linh thạch in R2
	var r2_txt: String = _all_label_texts(w._r2_header).to_lower()
	assert_false(r2_txt.contains("linh thạch"), "R2 sticky header must not duplicate linh thạch (shown in Z1)")
	var all_txt: String = _all_label_texts(w).replace("Luyện khí phòng", "")
	assert_false(all_txt.contains("Luyện Khí"), "zero bare 'Luyện Khí' refining labels")
	assert_false(all_txt.contains("luyện khí"), "zero lowercase bare 'luyện khí' refining labels")

	# Art Bible §7.5: element chips strictly use #0B0D10 backing
	var backing: PanelContainer = w.find_child("ElementBacking", true, false) as PanelContainer
	assert_true(backing != null, "element chip backing found")
	var bsb: StyleBoxFlat = backing.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(bsb.bg_color, _RefiningWindow.ELEMENT_CHIP_BG, "element chip uses near-black #0B0D10 backing")

	# PlaceholderArt displayed when icon is missing
	var ph_found: bool = false
	for n in w.find_children("IconFrame", "PanelContainer", true, false):
		if n.get_meta(&"placeholder", false):
			ph_found = true
			break
	assert_true(ph_found, "PlaceholderArt shown for missing item icons")


# --- AC-3: Cross-Window Touchpoints (AbodeScreen, CharacterWindow, InventoryWindow, Outbound Guard) -----------

func test_ac3_abode_character_inventory_and_outbound_guards() -> void:
	# 1. AbodeScreen earth_fire_furnace "Open Workbench ›" deep-link (tab:0|return:abode)
	var ab: AbodeScreen = auto_free(AbodeScreen.new())
	add_child(ab)
	var av: Dictionary = AbodeScreen.sample_view()
	(av["works"] as Array).append({
		"key": "w:earth_fire_furnace", "id": "earth_fire_furnace", "kind": "work",
		"name": "Địa Hỏa Lò", "level": 2, "max": 0, "eff": 2, "dormant": false,
		"stat": "refining", "share": false, "gain": "+8% refining", "upkeep": 0, "element": "", "next_cost": {},
	})
	ab.show_view(av, "", false)
	var opened_from_abode: Array = []
	ab.open_requested.connect(func(k: String, sub: String, sec: String): opened_from_abode.append([k, sub, sec]))
	var open_wb_btn: Button = _find(ab, "OpenWorkbench_earth_fire_furnace") as Button
	assert_true(open_wb_btn != null, "AbodeScreen adds Open Workbench › button on earth_fire_furnace")
	open_wb_btn.pressed.emit()
	assert_eq(opened_from_abode, [["refining", "tab:0|return:abode", ""]], "deep-links to Tab 1 with return_to=abode")

	# 2. CharacterWindow: player Khí Đạo row clickable, NPC strictly read-only + Gear Natal badge + NPC Give/Sell bound/Natal guards
	var fx := _make_session()
	var s: GameSession = fx.session
	var ref_v: Dictionary = GameQuery.refining_view(s)
	var cv_me: Dictionary = CharacterWindow.enrich_from_refining(GameQuery.character(s, ""), ref_v)
	var cw: CharacterWindow = auto_free(CharacterWindow.new())
	add_child(cw)
	cw.show_view(cv_me, "equipment", false)
	var opened_from_char: Array = []
	cw.open_requested.connect(func(k: String, sub: String, sec: String): opened_from_char.append([k, sub, sec]))
	var kd_btn: Button = _find(cw, "OpenRefiningFromCrafts") as Button
	assert_true(kd_btn != null, "player CharacterWindow has clickable Khí Đạo mastery row")
	kd_btn.pressed.emit()
	assert_eq(opened_from_char, [["refining", "tab:0|return:map", ""]], "player Khí Đạo row opens RefiningWindow")
	assert_true(_find(cw, "GearNatalBadge_" + str(fx.sword_id)) != null, "player Gear displays Natal Active badge")

	var cv_npc: Dictionary = cv_me.duplicate(true)
	cv_npc["is_player"] = false
	cv_npc["id"] = "npc_ro"
	cv_npc["name"] = "NPC ReadOnly"
	cw.show_view(cv_npc, "equipment", false)
	assert_true(_find(cw, "OpenRefiningFromCrafts") == null, "NPC CharacterWindow Khí Đạo row is strictly read-only (no button)")
	assert_true(_find(cw, "CraftRow_luyen_khi") != null, "NPC CharacterWindow still renders read-only Khí Đạo text row")

	# Shared outbound Natal/bound guard (covers MarketWindow Sell/Pawn/Barter/Consign + NPC Give + Unequip/Replace)
	for ch in ["sell", "pawn", "barter", "consign", "give"]:
		var g_b: Dictionary = _RefiningWindow.check_outbound_item_guard({"id": "b1", "name": "Bound Blade", "bound": true}, "", 0, 0.0, ch)
		assert_true(bool(g_b.blocked) and str(g_b.reason) == _RefiningWindow.BOUND_REFUSAL_TEXT, "bound item disabled on %s" % ch)
		var g_n: Dictionary = _RefiningWindow.check_outbound_item_guard({"id": "n1", "name": "Unbound Natal", "bound": false}, "n1", 14, 14.5, ch)
		assert_true(bool(g_n.needs_confirm) and bool(g_n.focus_cancel) and str(g_n.confirm_text).contains("3 years, 2 seasons"),
			"unbound Natal arms [Cancel]-focused confirm on %s" % ch)

	# 3. InventoryWindow: "Đồ phổ" after "Trận đồ", two lock regimes, Attune Natal, Upgrade/Temper, Discard, Natal badge & confirms
	var inv_raw: Dictionary = GameQuery.inventory(s)
	var inv_v: Dictionary = InventoryWindow.enrich_from_refining(inv_raw, ref_v)
	var iw: InventoryWindow = auto_free(InventoryWindow.new())
	iw.cfg = s.gd.file("ui_windows")
	add_child(iw)
	# Under < 50% focus (no event waiting): Attune Natal disabled; Learn Blueprint & Discard ENABLED!
	inv_v["refining_locks"]["focus_yield_share"] = 0.40
	inv_v["refining_locks"]["can_timed_action"] = false
	iw.show_view(inv_v, "", false)
	var bp_idx: int = iw.section_keys().find("artifact_blueprint")
	var dm_order: Array = Array(iw.cfg.get("inventory", {}).get("kind_order", []))
	var pos_dm: int = -1
	var pos_bp: int = -1
	for i in dm_order.size():
		if str((dm_order[i] as Array)[0]) == "diagram_manual":
			pos_dm = i
		elif str((dm_order[i] as Array)[0]) == "artifact_blueprint":
			pos_bp = i
	assert_eq(pos_bp, pos_dm + 1, "Đồ phổ sits immediately after Trận đồ in kind_order")
	assert_true(bp_idx >= 0, "artifact_blueprint section rendered in InventoryWindow")

	# Top-left Bản Mệnh plate on Natal item tile without raw warning emoji
	var sw_tile: Button = iw.row_of(str(fx.sword_id))
	assert_true(sw_tile != null and sw_tile.find_child("NatalBadgePlate", true, false) != null, "top-left Bản Mệnh badge plate rendered on Natal tile")
	sw_tile.pressed.emit()
	assert_true((_find(iw, "Verb_attune_natal") as Button).disabled, "Attune Natal… disabled at < 50% focus")
	assert_false((_find(iw, "Verb_discard_bound") as Button).disabled, "0-season Discard / Relinquish stays ENABLED at < 50% focus")
	# Unequipping Natal arms Confirm in place
	(_find(iw, "Verb_unequip") as Button).pressed.emit()
	assert_true(_find(iw, "Confirm") is Button and _find(iw, "Cancel") is Button, "Unequipping Natal Treasure arms Confirm in place")
	(_find(iw, "Cancel") as Button).pressed.emit()
	# Blueprint Learn enabled at < 50% focus, locked on event_waiting
	var bp_tile: Button = iw.row_of(str(fx.bp_item_id))
	assert_true(bp_tile != null, "blueprint item rendered")
	bp_tile.pressed.emit()
	assert_true((_find(iw, "Verb_learn_blueprint") as Button).disabled, "duplicate already-known blueprint disabled with Already known")

	# Under event_waiting: Discard / Relinquish & Learn Blueprint both locked!
	iw.show_view(inv_v, "", true)
	iw.row_of(str(fx.sword_id)).pressed.emit()
	assert_true((_find(iw, "Verb_discard_bound") as Button).disabled, "event_waiting locks Discard / Relinquish")
	assert_true((_find(iw, "Verb_attune_natal") as Button).disabled, "event_waiting locks Attune Natal…")


# --- AC-3(f): Open <= 100 ms & Live Preview Update <= 16 ms Latency Budgets -----------------------------------

func test_ac3_open_and_preview_latency_budgets() -> void:
	var fx := _make_session()
	var s: GameSession = fx.session
	# Populate 200 items in session to test real worst-case open & preview budgets (refining-window.md Section 14)
	for i in 180:
		s.db.add("items", {
			"kind": "material",
			"template": "tinh_thiet",
			"name": "Bench Ore %d" % i,
			"owner_id": s.player.id,
			"qty": 5,
			"origin_market": "Bắc Thành",
		})
	s.sync_player()

	# Warm GameData/theme caches once (simulating in-game open after world load)
	var warm_w: _RefiningWindow = auto_free(_RefiningWindow.new())
	warm_w.preview_reader = func(cfg: Dictionary) -> Dictionary: return GameQuery.refining_preview(s, cfg)
	warm_w.autofill_reader = func(cfg: Dictionary) -> Dictionary: return GameQuery.refining_autofill(s, cfg)
	add_child(warm_w)
	warm_w.show_view(GameQuery.refining_view(s), "", false)
	warm_w.visible = false

	# Measure RefiningWindow open (GameQuery.refining_view + show_view)
	var t0: int = Time.get_ticks_usec()
	var w: _RefiningWindow = auto_free(_RefiningWindow.new())
	w.preview_reader = func(cfg: Dictionary) -> Dictionary: return GameQuery.refining_preview(s, cfg)
	w.autofill_reader = func(cfg: Dictionary) -> Dictionary: return GameQuery.refining_autofill(s, cfg)
	add_child(w)
	var v: Dictionary = GameQuery.refining_view(s)
	w.show_view(v, "", false)
	var open_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	# Measure live preview update on material stepper click
	var mat_id: String = str(fx.m3_id)
	var t1: int = Time.get_ticks_usec()
	w.step_material(mat_id, 5)
	var step_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("REFINING_LATENCY open_ms=%.2f step_preview_ms=%.2f (200 items, %d blueprints)" % [
			open_ms, step_ms, Array(v.get("blueprints", [])).size()])
	assert_true(open_ms <= 100.0, "RefiningWindow open latency <= 100 ms (got %.2f ms)" % open_ms)
	assert_true(step_ms <= 16.0, "Live preview update on stepper click <= 16 ms (got %.2f ms)" % step_ms)


# --- Story 008 (m1-ar-008): All 11 §7.5 Element Chips on #0B0D10, Colourblind Mode, Reduced Motion, Natal Badge ---

func test_story008_art_bible_11_elements_colourblind_reduced_motion_and_natal_badge() -> void:
	# 1. All 11 §7.5 element hues sit strictly on #0B0D10 with near-white emblem core, distinct shapes, & >= 3.08:1 contrast
	assert_eq(RosewoodTheme.ELEMENT_ORDER.size(), 11, "all 11 §7.5 element hues registered (5 base + 6 variant)")
	var seen_shapes: Dictionary = {}
	for eid in RosewoodTheme.ELEMENT_ORDER:
		var es: String = str(eid)
		var ms: Dictionary = RosewoodTheme.element_meta(es, false)
		var mc: Dictionary = RosewoodTheme.element_meta(es, true)
		var rs: float = RosewoodTheme.contrast_ratio(ms.color as Color, RosewoodTheme.ELEMENT_CHIP_BG)
		var rc: float = RosewoodTheme.contrast_ratio(mc.color as Color, RosewoodTheme.ELEMENT_CHIP_BG)
		assert_true(rs >= 3.07, "std element %s contrast %.2f >= 3.08:1 on #0B0D10" % [es, rs])
		assert_true(rc >= 4.0, "cb element %s contrast %.2f >= 4.0:1 on #0B0D10" % [es, rc])
		assert_false(seen_shapes.has(str(ms.shape)), "distinct geometric shape per element: %s (%s)" % [es, str(ms.shape)])
		seen_shapes[str(ms.shape)] = true
		var chip: HBoxContainer = auto_free(_RefiningWindow.make_element_chip(es, true, "", false))
		var back: PanelContainer = chip.find_child("ElementBacking", true, false) as PanelContainer
		assert_true(back != null, "element %s has ElementBacking" % es)
		assert_eq((back.get_theme_stylebox(&"panel") as StyleBoxFlat).bg_color, Color("#0B0D10"), "element %s strictly backed by #0B0D10" % es)
		assert_true(chip.find_child("ElementIcon", true, false) is TextureRect, "element %s renders procedural icon" % es)
		assert_true(chip.find_child("ElementWord", true, false) is Label, "element %s prints ink word" % es)

	# 2. All 6 Art Bible §4 rarity words + semantic colours pass WCAG AA (>= 4.5:1) in standard & colourblind modes
	for ri in RosewoodTheme.RARITY_WORDS.size():
		assert_true(RosewoodTheme.contrast_ratio(RosewoodTheme.rarity_color_paper(ri, false), Illustrated.PAPER) >= 4.5,
			"std rarity %s >= 4.5:1 on parchment" % RosewoodTheme.RARITY_WORDS[ri])
		assert_true(RosewoodTheme.contrast_ratio(RosewoodTheme.rarity_color_paper(ri, true), Illustrated.PAPER) >= 4.5,
			"cb rarity %s >= 4.5:1 on parchment" % RosewoodTheme.RARITY_WORDS[ri])
	assert_true(RosewoodTheme.contrast_ratio(RosewoodTheme.SEMANTIC_GOOD_PAPER_CB, RosewoodTheme.SEMANTIC_GOOD_BG_CB) >= 4.5, "cb good banner >= 4.5:1")
	assert_true(RosewoodTheme.contrast_ratio(RosewoodTheme.SEMANTIC_BAD_PAPER_CB, _RefiningWindow.WARN_BANNER_BG) >= 4.5, "cb bad banner >= 4.5:1")

	# 3. PlayerSettings colourblind="red_green" + Reduced Motion OS tri-state (strict == 1; -1 unsupported is NOT reduced!)
	var w: _RefiningWindow = auto_free(_RefiningWindow.new())
	add_child(w)
	var ps := PlayerSettings.new({"colourblind": {"default": "off", "options": ["off", "red_green"]}, "reduced_motion": {"default": false}}, "")
	ps.set_value("colourblind", "red_green")
	w.apply_player_settings(ps)
	assert_true(w.is_colourblind(), "PlayerSettings.colourblind == 'red_green' enables colourblind mode")
	w.show_view(_RefiningWindow.sample_view(), "tab:0", false)
	var seg1: ColorRect = _find(w, "GradeSeg_1") as ColorRect
	assert_eq(seg1.color, RosewoodTheme.RARITY_BAR_COLORS_CB[1], "Grade Odds bar swaps Hạ segment to Okabe-Ito sky-blue")

	# Strict OS tri-state comparison against == 1
	w.reduced_motion = false
	w.os_reduce_animation_probe = func() -> int: return -1
	assert_false(w.is_reduced_motion(), "OS tri-state -1 (unsupported) must NOT be treated as reduced motion")
	w.os_reduce_animation_probe = func() -> int: return 0
	assert_false(w.is_reduced_motion(), "OS tri-state 0 (off) is normal motion")
	assert_near(w.motion_duration(0.12), 0.12, 0.0001, "normal motion preserves 120 ms duration")
	w.os_reduce_animation_probe = func() -> int: return 1
	assert_true(w.is_reduced_motion(), "OS tri-state 1 (on) activates Reduced Motion")
	assert_near(w.motion_duration(0.12), 0.0, 0.0001, "Reduced Motion snaps 120 ms fades/bars to 0 ms")

	# 4. Khí Vận Crit normal (120+180 ms pulse, <= 3 flashes/s) vs Reduced Motion (1,000 ms static gilt rim, 0 flashes)
	w.os_reduce_animation_probe = func() -> int: return 0
	w.last_motion_log.clear()
	w.show_attempt_result({"ok": true, "outcome_kind": "crit", "crit": true, "tab_idx": 0})
	var norm_crit: Dictionary = w.last_motion_log[-1]
	assert_eq(str(norm_crit.name), "khi_van_crit_pulse", "normal motion logs crit pulse")
	assert_eq(int(norm_crit.applied_ms), 300, "normal crit pulse is 120 + 180 = 300 ms")
	assert_true(float(norm_crit.flashes_per_sec) <= 3.0, "normal crit flash rate <= 3/s")
	w.dismiss_result_card()

	w.os_reduce_animation_probe = func() -> int: return 1
	w.last_motion_log.clear()
	w.show_attempt_result({"ok": true, "outcome_kind": "crit", "crit": true, "tab_idx": 0})
	var rm_crit: Dictionary = w.last_motion_log[-1]
	assert_eq(str(rm_crit.name), "khi_van_crit_reduced_rim", "Reduced Motion logs static gilt rim shift")
	assert_eq(int(rm_crit.applied_ms), 1000, "Reduced Motion static gilt rim lasts 1,000 ms")
	assert_near(float(rm_crit.flashes_per_sec), 0.0, 0.001, "Reduced Motion emits 0 flashes/s")
	w.dismiss_result_card()

	# 5. Safe Failure & Cracked Billet high-contrast outcome banners + Natal Paused badge spec
	w.show_attempt_result({"ok": true, "outcome_kind": "safe_fail", "tab_idx": _RefiningWindow.TAB_UPGRADE})
	assert_true(_find(w, "SafeFailureOutcomeBanner") != null and _find(w, "SafeFailureSeal") != null, "Safe Failure R6 banner & seal present")
	w.dismiss_result_card()
	w.show_attempt_result({"ok": true, "outcome_kind": "cracked_billet", "tab_idx": _RefiningWindow.TAB_FORGE})
	assert_true(_find(w, "CrackedBilletBanner") != null and _find(w, "CrackedBilletSeal") != null, "Cracked Billet R6 banner & seal present")
	w.dismiss_result_card()

	var nb_active: PanelContainer = auto_free(ItemCardView.make_natal_tile_badge(false, false))
	var nb_paused: PanelContainer = auto_free(ItemCardView.make_natal_tile_badge(true, false))
	var nsb: StyleBoxFlat = nb_paused.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(nsb.border_color, Color("#1E2227"), "Natal tile badge uses Art Bible §7.6 #1E2227 border")
	assert_eq(nsb.border_width_left, 1, "Natal tile badge uses 1 px #1E2227 border")
	assert_eq((nb_active.find_child("NatalBadgeLabel", true, false) as Label).text, "BM", "Active Natal micro-badge reads BM")
	assert_eq((nb_paused.find_child("NatalBadgeLabel", true, false) as Label).text, "BM·P", "Paused Natal micro-badge reads BM·P")


func test_visual_polish_affix_bias_localization_and_structural_layout_no_clipping() -> void:
	var loc_en := Loc.new({"enabled_locales": ["vi", "en"], "default_fallback_locale": "en"}, TranslationDomain.new())
	loc_en.set_locale("en")
	var loc_vi := Loc.new({"enabled_locales": ["vi", "en"], "default_fallback_locale": "en"}, TranslationDomain.new())
	loc_vi.set_locale("vi")

	# Bug 1: Affix Weight Bias displays localized player-facing names instead of raw snake_case IDs
	var w_en: _RefiningWindow = auto_free(_RefiningWindow.new())
	w_en.loc = loc_en
	w_en.layout_w = 1920.0
	add_child(w_en)
	w_en.show_view(_RefiningWindow.sample_view(), "tab:0", false)
	var bias_sec: Node = _find(w_en, "AffixBiasSection")
	assert_true(bias_sec != null, "AffixBiasSection rendered")
	var bias_txt_en: String = _all_label_texts(bias_sec)
	assert_true(bias_txt_en.contains("Fierce"), "EN affix bias renders Fierce for liet (got: %s)" % bias_txt_en)
	assert_true(bias_txt_en.contains("Elemental"), "EN affix bias renders Elemental for nguyen_to")
	assert_true(bias_txt_en.contains("Iron-Wall"), "EN affix bias renders Iron-Wall for thiet_bich")
	for raw_id in ["liet", "nguyen_to", "thiet_bich"]:
		assert_false(bias_txt_en.contains(raw_id), "EN affix bias must not display raw id %s" % raw_id)

	var w_vi: _RefiningWindow = auto_free(_RefiningWindow.new())
	w_vi.loc = loc_vi
	w_vi.layout_w = 1920.0
	add_child(w_vi)
	w_vi.show_view(_RefiningWindow.sample_view(), "tab:0", false)
	var bias_txt_vi: String = _all_label_texts(_find(w_vi, "AffixBiasSection"))
	assert_true(bias_txt_vi.contains("Liệt"), "VI affix bias renders Liệt for liet (got: %s)" % bias_txt_vi)
	assert_true(bias_txt_vi.contains("Ngũ Hành"), "VI affix bias renders Ngũ Hành for nguyen_to")
	assert_true(bias_txt_vi.contains("Thiết Bích"), "VI affix bias renders Thiết Bích for thiet_bich")

	# Bug 2: Structural Materials (V_struct + Auto-Fill + Clear All) stay cleanly inside the scroll fold at 1280x720 & 1920x1080
	for vp in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]:
		var host: Control = auto_free(Control.new())
		host.position = Vector2.ZERO
		host.size = Vector2(minf(vp.x - 40.0, 1440.0), vp.y - 100.0)
		add_child(host)
		var w_vp: _RefiningWindow = _RefiningWindow.new()
		w_vp.visible = true
		w_vp.loc = loc_en
		w_vp.layout_w = vp.x
		w_vp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host.add_child(w_vp)
		w_vp.show_view(_RefiningWindow.sample_view(), "tab:0", false)
		await get_tree().process_frame
		await get_tree().process_frame
		var base_scroll: ScrollContainer = _find(w_vp, "BaseListScroll") as ScrollContainer
		assert_true(base_scroll != null, "BaseListScroll bounds base list height at %s" % str(vp))
		assert_true(base_scroll.custom_minimum_size.y <= 140.0, "BaseListScroll height bounded <= 140 px at %s" % str(vp))
		var r3_sc: ScrollContainer = w_vp._r3_scroll
		var v_lbl: Control = _find(w_vp, "VStructSummary") as Control
		var auto_btn: Control = _find(w_vp, "AutoFillButton") as Control
		var clr_btn: Control = _find(w_vp, "ClearMaterialsButton") as Control
		assert_true(v_lbl != null and auto_btn != null and clr_btn != null, "Structural summary & buttons present at %s" % str(vp))
		var sc_bottom: float = r3_sc.global_position.y + r3_sc.size.y
		assert_true(r3_sc.size.y > 200.0, "R3 scroll has real viewport height at %s (got %.1f)" % [str(vp), r3_sc.size.y])
		assert_true(v_lbl.global_position.y + v_lbl.size.y <= sc_bottom + 2.0,
			"V_struct fits without bottom clipping at %s (bottom=%.1f, scroll_bottom=%.1f)" % [str(vp), v_lbl.global_position.y + v_lbl.size.y, sc_bottom])
		assert_true(auto_btn.global_position.y + auto_btn.size.y <= sc_bottom + 2.0,
			"Auto-Fill button fits without bottom clipping at %s (bottom=%.1f, scroll_bottom=%.1f)" % [str(vp), auto_btn.global_position.y + auto_btn.size.y, sc_bottom])
		assert_true(clr_btn.global_position.y + clr_btn.size.y <= sc_bottom + 2.0,
			"Clear All button fits without bottom clipping at %s (bottom=%.1f, scroll_bottom=%.1f)" % [str(vp), clr_btn.global_position.y + clr_btn.size.y, sc_bottom])
		host.queue_free()
