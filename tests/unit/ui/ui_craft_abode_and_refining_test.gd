extends DaoTestSuite
## Wave 3 Lane W3-D verification for 2026-12-14 Gameplay & Game Feel Polish Campaign:
## - RefiningWindow: Tab 2-3 compact build_delta ribbon (`T1-04`) + Mode-A Masterwork Art
##   Re-Attunement card emitting `reattune_masterwork_art` (`T1-06`).
## - AbodeScreen: Dual-Furnace Alchemy quote (`T1-05`/`T2-06`/`Codex P2-07`), single-preflight
##   Batch Brew `×N` + `cancel_brew_batch()`, 1-click Harvest & Replant (`P2-4`), crisp Global vs
##   Home Only scope pills on all 12 Cave Abode arrays (`P2-3`), solo Tĩnh Tâm Điều Tức meditation
##   card & Scavenge Nearby Ancient Ruin button (`T2-07`).
## - TalismanScreen: explicit `seasons` / `action_id` preflight metadata on `seal_phu_bao` (`T1-05`).
## - ItemCardView: subtle `"Not yet active"` pill next to any `not_run` Named Item effect (`T1-06`).


static func _collect_text(node: Node) -> String:
	var parts: PackedStringArray = []
	if node is Label:
		parts.append((node as Label).text)
	elif node is RichTextLabel:
		parts.append((node as RichTextLabel).get_parsed_text())
	elif node is Button:
		parts.append((node as Button).text)
	for ch in node.get_children():
		var sub: String = _collect_text(ch)
		if sub != "":
			parts.append(sub)
	return "\n".join(parts)


static func _find_all_named(root: Node, target_name: String, out: Array = []) -> Array:
	if root.name == target_name:
		out.append(root)
	for ch in root.get_children():
		_find_all_named(ch, target_name, out)
	return out


func _minimal_refining_view() -> Dictionary:
	return {
		"realm_count": 6,
		"max_realm": 5,
		"context": {
			"place_id": "pl_home",
			"place_name": "Qingyun Cavern",
			"at_home": true,
			"furnace_level_eff": 3,
			"furnace_state": "active",
			"bonuses": {},
		},
		"seat": {
			"place_id": "pl_home",
			"has_master_refiner": false,
			"forge_level": 0,
			"seat_max_tier": 0,
			"commission_allowed": false,
			"embargo_state": "open",
		},
		"crafter": {
			"realm_index": 3,
			"realm_name": "Kết Đan",
			"skill_level": 4,
			"hoa_purity": 0.65,
			"linh_thach": 9500,
			"has_forge_scarred": false,
		},
		"locks": {"event_waiting": false, "pending_mercy": false, "focus_insufficient": false},
		"bases": [
			{"id": "phi_kiem", "name": "Phi Kiếm", "role": "weapon", "attack": 24.0, "defense": 0.0, "base_value": 120},
		],
		"blueprints": [
			{
				"id": "bp_thanh_lien_kiem",
				"name": "Thanh Liên Kiếm",
				"grade": 3,
				"element": "moc",
				"min_tier": 2,
				"min_level": 3,
				"known": true,
				"is_zero_stat": false,
				"source_hint_key": "source.market_or_ruins",
				"card": {
					"compare": {
						"delta_power": 35.0,
						"before_power": 210.0,
						"after_power": 245.0,
						"matched_art_count": 2,
					}
				},
			},
		],
		"materials": [
			{
				"item_id": "mat_1",
				"template_id": "huyen_thiet",
				"name": "Huyền Thiết",
				"kind": "material",
				"rarity": 3,
				"element": "kim",
				"resource_kind": "ore",
				"base_value": 120,
				"qty": 6,
				"origin_market": "pl_home",
				"bound": false,
				"reserved": false,
				"eligible": true,
			},
		],
		"artifacts": [
			{
				"item_id": "art_g3_bound",
				"base_id": "phi_kiem",
				"name": "Thượng Phẩm Thanh Phong Kiếm",
				"kind": "artifact",
				"rarity": 4,
				"element": "phong",
				"tier": 2,
				"grade": 3,
				"attack": 48.0,
				"defense": 0.0,
				"bound": true,
				"unique": false,
				"named": "",
				"arts": ["thanh_phong_kiem_quyet"],
				"affixes": [
					{"id": "liet", "name": "Fierce"},
					{"id": "linh", "name": "Spirit"},
				],
				"equipped": true,
				"active_slot": "weapon",
				"is_natal": false,
				"is_zero_stat": false,
				"can_tier_raise": true,
				"can_temper_a": true,
				"can_temper_b": true,
				"can_attune_natal": true,
				"eligible": true,
			},
			{
				"item_id": "art_g2_unbound",
				"base_id": "phi_kiem",
				"name": "Trung Phẩm Thiết Kiếm",
				"kind": "artifact",
				"rarity": 3,
				"element": "kim",
				"tier": 1,
				"grade": 2,
				"attack": 22.0,
				"defense": 0.0,
				"bound": false,
				"unique": false,
				"named": "",
				"arts": [],
				"affixes": [{"id": "liet", "name": "Fierce"}],
				"equipped": false,
				"active_slot": "",
				"is_natal": false,
				"is_zero_stat": false,
				"can_tier_raise": true,
				"can_temper_a": true,
				"can_temper_b": true,
				"can_attune_natal": false,
				"eligible": true,
			},
		],
		"natal": {"natal_item_id": "", "natal_seasons": 0, "natal_bonus_pct": 0.0, "cap_3_slot_active": false},
	}


func test_refining_window_tab2_and_tab3_build_delta_ribbon_and_reattune_masterwork_art() -> void:
	var rw := RefiningWindow.new()
	auto_free(rw)
	rw.layout_w = 1440.0
	rw.preview_reader = func(_cfg: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"p_refine": 0.82,
			"v_struct": 240,
			"v_req": 200,
			"min_rarity": 2,
			"rho": 1.2,
			"fuel_total": 320,
			"grade_cap": 4,
			"grade_probs": [0.0, 0.0, 0.2, 0.6, 0.2],
			"diff": {"before": {"attack": 48.0, "defense": 0.0}, "after": {"attack": 56.0, "defense": 0.0}},
		}
	var delta_calls: Array = []
	rw.build_delta_reader = func(req: Dictionary) -> Dictionary:
		delta_calls.append(req)
		return {
			"ok": true,
			"before_power": 180.0,
			"after_power": 228.0,
			"delta_power": 48.0,
			"delta_offense": 36.0,
			"delta_defense": 12.0,
			"matched_art_count": 3,
			"inactive_mod_count": 1,
		}
	rw.reattune_quote_reader = func(iid: String, _opts: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"item_id": iid,
			"current_art": "thanh_phong_kiem_quyet",
			"fuel": 420,
			"gp_fee": 80,
			"chance": 78.0,
		}
	var actions: Array = []
	rw.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))

	var v: Dictionary = _minimal_refining_view()
	rw.show_view(v, "", false)

	# Tab 2 (Blueprints): renders BuildDeltaRibbon with Δ Power & matched arts from build_delta_reader.
	rw.select_tab(RefiningWindow.TAB_BLUEPRINTS)
	var rib_t2: Node = rw.find_child("BuildDeltaRibbon", true, false)
	assert_true(rib_t2 != null, "Tab 2 Blueprints renders BuildDeltaRibbon")
	var rib_t2_txt: String = _collect_text(rib_t2)
	assert_true(rib_t2_txt.contains("+48"), "Tab 2 ribbon shows +48 Δ Power: %s" % rib_t2_txt)
	assert_true(rib_t2_txt.contains("3"), "Tab 2 ribbon shows 3 matched arts: %s" % rib_t2_txt)

	# Verify card fallback works when build_delta_reader is unset.
	rw.build_delta_reader = Callable()
	rw.show_view(v, "", false)
	var rib_card: Node = rw.find_child("BuildDeltaRibbon", true, false)
	assert_true(rib_card != null, "Tab 2 Blueprints falls back to blueprint card compare delta")
	assert_true(_collect_text(rib_card).contains("+35"), "Card fallback shows +35 Δ Power")

	# Tab 3 (Upgrade / Mode A): suppresses exact BuildDeltaRibbon on random temper_a reroll (Codex NEW-P2-05),
	# while rendering ReattuneMasterworkArtCard for G3 bound item; Mode Tier Raise renders BuildDeltaRibbon (+30).
	rw.build_delta_reader = func(_req: Dictionary) -> Dictionary:
		return {"ok": true, "before_power": 200.0, "after_power": 230.0, "delta_power": 30.0, "matched_art_count": 2}
	rw.select_tab(RefiningWindow.TAB_UPGRADE)
	rw.select_sub_mode(RefiningWindow.SUB_TEMPER_A)
	rw.selected_artifact_id = "art_g3_bound"
	rw.show_view(v, "", false)

	var rib_t3_ta: Node = rw.find_child("BuildDeltaRibbon", true, false)
	assert_true(rib_t3_ta == null, "Tab 3 Mode A (random reroll) suppresses exact BuildDeltaRibbon")

	rw.select_sub_mode(RefiningWindow.SUB_TIER_RAISE)
	rw.selected_artifact_id = "art_g3_bound"
	rw.show_view(v, "", false)
	var rib_t3: Node = rw.find_child("BuildDeltaRibbon", true, false)
	assert_true(rib_t3 != null, "Tab 3 Tier Raise renders BuildDeltaRibbon")
	assert_true(_collect_text(rib_t3).contains("+30"), "Tab 3 Tier Raise ribbon shows +30 Δ Power")

	rw.select_sub_mode(RefiningWindow.SUB_TEMPER_A)
	rw.selected_artifact_id = "art_g3_bound"
	rw.show_view(v, "", false)

	var re_card: Node = rw.find_child("ReattuneMasterworkArtCard", true, false)
	assert_true(re_card != null, "Tab 3 shows ReattuneMasterworkArtCard for Grade 3 bound item with masterwork art")
	var re_txt: String = _collect_text(re_card)
	assert_true(re_txt.contains("420") and re_txt.contains("80"), "Re-Attune card shows fuel (420) and GP fee (80): %s" % re_txt)
	var re_btn: Button = rw.find_child("ReattuneMasterworkArtBtn", true, false) as Button
	assert_true(re_btn != null and not re_btn.disabled, "ReattuneMasterworkArtBtn exists and is enabled")
	re_btn.pressed.emit()
	assert_eq(actions.size(), 1, "Clicking ReattuneMasterworkArtBtn emits one action")
	assert_eq(str(actions[0][0]), "reattune_masterwork_art", "Action verb is reattune_masterwork_art")
	assert_eq(Array(actions[0][1]), ["art_g3_bound"], "Action args carry [item_id] when no manual materials selected")

	# Codex NEW-P2-04: when player selects manual materials, ReattuneMasterworkArtBtn forwards {"materials": [...]}.
	rw.set_busy(false)
	var v_mats: Dictionary = v.duplicate(true)
	v_mats["materials"] = [{"item_id": "mat_iron_1", "name": "Hàn Thiết", "rarity": 3, "qty": 10, "element": "kim"}]
	rw.selected_mats = {"mat_iron_1": 3}
	rw.show_view(v_mats, "", false)
	var re_btn2: Button = rw.find_child("ReattuneMasterworkArtBtn", true, false) as Button
	assert_true(re_btn2 != null and not re_btn2.disabled, "ReattuneMasterworkArtBtn enabled with selected materials")
	assert_false(re_btn2.text.contains(" LT"), "ReattuneMasterworkArtBtn scrubbed inline ' LT': %s" % re_btn2.text)
	re_btn2.pressed.emit()
	assert_eq(actions.size(), 2, "Second click emits reattune_masterwork_art with materials")
	assert_eq(Array(actions[1][1]), ["art_g3_bound", {"materials": [{"id": "mat_iron_1", "take": 3}]}], "Forwards selected materials cleanly")

	# Swarm P2-3: all 14 newly added rolled affix names exist in _AFFIX_FALLBACK_NAMES.
	for new_aff in [
		"cuong_cong", "chi_mang", "pha_sat", "tat_phat", "xuyen_giap", "pha_khang",
		"hoi_linh", "hoi_huyet", "ho_the", "kim_than", "tich_the", "truong_ton", "ngu_thu", "an_hon"
	]:
		assert_true(RefiningWindow._AFFIX_FALLBACK_NAMES.has(new_aff), "affix fallback includes '%s'" % new_aff)

	# Ineligible G2 unbound item must NOT display ReattuneMasterworkArtCard.
	rw.set_busy(false)
	rw.selected_artifact_id = "art_g2_unbound"
	rw.show_view(v, "", false)
	assert_true(
		rw.find_child("ReattuneMasterworkArtCard", true, false) == null,
		"Grade 2 unbound item does not show ReattuneMasterworkArtCard"
	)


func _abode_view_base() -> Dictionary:
	return {
		"has_home": true,
		"here": true,
		"kind": "abode",
		"grade": 2,
		"used": 1,
		"slots": 4,
		"upkeep": 20,
		"pending": 0,
		"unpaid": 0,
		"at": "Qingyun Cavern",
		"home_place": {"id": "pl_home", "name": "Qingyun Cavern", "art": 0},
		"density": {"total": 1.6, "works": 0.4, "lines": []},
		"next": {},
		"works": [],
		"clamps": [],
		"catalogue": [],
	}


func test_abode_screen_dual_furnace_quote_and_single_preflight_batch_brew() -> void:
	var ab := AbodeScreen.new()
	auto_free(ab)
	var v: Dictionary = _abode_view_base()
	v["alchemy"] = {
		"skill_level": 4,
		"ready_count": 2,
		"total_count": 2,
		"dual_furnace_unlocked": true,
		"linh_thach": 4000,
		"total_brews": 10,
		"recipes": [
			{
				"id": "rec_tu_khi",
				"name": "Tụ Khí Đan",
				"category": "cultivation",
				"can_craft": true,
				"is_breakthrough": false,
				"success_pct": 85.0,
				"fuel": 40,
				"min_level": 1,
				"yield": 2,
				"max_craftable": 6,
				"ingredients_summary": ["Ngưng Khí Thảo ×1"],
			},
			{
				"id": "rec_thanh_tam",
				"name": "Thanh Tâm Đan",
				"category": "recovery",
				"can_craft": true,
				"is_breakthrough": false,
				"success_pct": 72.5,
				"fuel": 55,
				"min_level": 2,
				"yield": 1,
				"max_craftable": 5,
				"ingredients_summary": ["Thanh Tâm Liên ×1"],
			},
		],
	}
	ab.dual_furnace_quote_reader = func(r1: String, r2: String, batch_n: int) -> Dictionary:
		return {
			"ok": batch_n <= 3,
			"reason": "" if batch_n <= 3 else "ingredient_competition",
			"is_dual": true,
			"has_dual_furnace_cap": true,
			"requested_batches": batch_n,
			"max_joint_batches": 3,
			"max_solo_1": 6,
			"max_solo_2": 5,
			"ingredient_competition": true,
			"total_fuel_lt": 95 * batch_n,
			"total_gp_fee_lt": 30 * batch_n,
			"total_lt": 125 * batch_n,
			"use_gp_kiln": true,
			"furnace_1": {"id": r1, "name": "Tụ Khí Đan", "chance_pct": 85.0},
			"furnace_2": {"id": r2, "name": "Thanh Tâm Đan", "chance_pct": 72.5},
		}
	var actions: Array = []
	ab.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))

	ab.show_view(v, "", false)
	# Select second recipe in DualFurnaceSelect
	var dsel: OptionButton = ab.find_child("DualFurnaceSelect", true, false) as OptionButton
	assert_true(dsel != null, "DualFurnaceSelect OptionButton exists")
	dsel.select(2)
	dsel.item_selected.emit(2)

	# Dual-furnace quote panel must display BOTH recipes, odds, competition, fuel + GP kiln fee, and max_joint_batches.
	var dq_panel: Node = ab.find_child("DualFurnaceQuote_rec_tu_khi", true, false)
	assert_true(dq_panel != null, "DualFurnaceQuote panel rendered before confirmation")
	var dq_txt: String = _collect_text(dq_panel)
	assert_true(dq_txt.contains("Tụ Khí Đan") and dq_txt.contains("Thanh Tâm Đan"), "Shows both recipes: %s" % dq_txt)
	assert_true(dq_txt.contains("85.0%") and dq_txt.contains("72.5%"), "Shows individual success odds: %s" % dq_txt)
	assert_true(dq_txt.contains("95") and dq_txt.contains("30") and dq_txt.contains("125"), "Shows fuel, GP fee, and total: %s" % dq_txt)
	assert_true(dq_txt.contains("×3"), "Shows max_joint_batches (×3): %s" % dq_txt)
	assert_true(dq_txt.to_lower().contains("competition"), "Shows joint herb competition warning: %s" % dq_txt)

	# ×5 button should be disabled because max_joint_batches == 3, while ×3 is enabled.
	var qty5: Button = ab.find_child("BrewQty_rec_tu_khi_5", true, false) as Button
	var qty3: Button = ab.find_child("BrewQty_rec_tu_khi_3", true, false) as Button
	assert_true(qty5 != null and qty5.disabled, "×5 disabled when max_joint_batches is 3")
	assert_true(qty3 != null and not qty3.disabled, "×3 enabled when max_joint_batches is 3")
	qty3.pressed.emit()

	# Click Brew -> arms confirmation carrying dual-furnace quote summary.
	var brew_btn: Button = ab.find_child("BrewBtn_rec_tu_khi", true, false) as Button
	assert_true(brew_btn != null and not brew_btn.disabled, "Brew button enabled for ×3 dual batch")
	brew_btn.pressed.emit()
	var confirm_txt_all: String = _collect_text(ab.body)
	assert_true(
		confirm_txt_all.contains("Tụ Khí Đan") and confirm_txt_all.contains("Thanh Tâm Đan") and confirm_txt_all.contains("375"),
		"Confirmation text includes both recipes and ×3 combined cost (375 LT)"
	)

	# Click Confirm -> emits step 1 with single-preflight metadata (seasons=3, preflight_bypass=false).
	var conf_btn: Button = ab.find_child("Confirm", true, false) as Button
	assert_true(conf_btn != null, "Inline Confirm button present")
	conf_btn.pressed.emit()
	assert_eq(actions.size(), 1, "Confirm emits step 1 immediately")
	assert_eq(str(actions[0][0]), "craft", "Batch brew emits craft action")
	var step1_args: Array = Array(actions[0][1])
	assert_eq(str(step1_args[0]), "rec_tu_khi", "Step 1 primary recipe")
	assert_eq(str(step1_args[1]), "rec_thanh_tam", "Step 1 secondary recipe")
	assert_true(step1_args.size() >= 3 and step1_args[2] is Dictionary, "Step 1 includes batch preflight metadata")
	var meta1: Dictionary = step1_args[2] as Dictionary
	assert_true(bool(meta1.get("preflight_batch", false)), "Step 1 marked preflight_batch=true")
	assert_false(bool(meta1.get("preflight_bypass", true)), "Step 1 prompts preflight once (preflight_bypass=false)")
	assert_eq(int(meta1.get("seasons", 0)), 3, "Step 1 carries full 3-season batch horizon for single preflight")
	assert_eq(int(meta1.get("batch_total", 0)), 3, "Step 1 carries batch_total=3")
	assert_true(ab.is_brew_batch_active(), "Batch brew queue remains active for remaining steps")

	# Simulate step 1 completion -> step 2 carries preflight_bypass=true (no repeat preflight prompt).
	v["alchemy"]["total_brews"] = 11
	ab.show_view(v, "", false)
	await get_tree().process_frame
	assert_eq(actions.size(), 2, "Step 2 emitted after view refresh")
	var meta2: Dictionary = Array(actions[1][1])[2] as Dictionary
	assert_true(bool(meta2.get("preflight_bypass", false)), "Step 2 sets preflight_bypass=true so preflight is not repeated")
	assert_eq(int(meta2.get("batch_index", 0)), 2, "Step 2 carries batch_index=2")

	# Calling cancel_brew_batch() clears the remaining queue cleanly (no step 3 emitted).
	ab.cancel_brew_batch()
	assert_false(ab.is_brew_batch_active(), "cancel_brew_batch() clears active batch state")
	v["alchemy"]["total_brews"] = 12
	ab.show_view(v, "", false)
	await get_tree().process_frame
	assert_eq(actions.size(), 2, "No step 3 emitted after cancel_brew_batch()")


func test_abode_screen_harvest_and_replant_button_and_global_vs_home_array_pills() -> void:
	var gd: GameData = game_data()
	var formations: Array = Array(gd.file("crafting_formations").get("formations", []))
	assert_eq(formations.size(), 12, "Catalog contains all 12 Cave Abode formations")

	var ab := AbodeScreen.new()
	auto_free(ab)
	var v: Dictionary = _abode_view_base()
	var works: Array = []
	var catalogue: Array = []
	var array_scopes: Array = []
	for i in formations.size():
		var f: Dictionary = formations[i] as Dictionary
		var fid: String = str(f.get("id", ""))
		var applies: String = str(f.get("applies", "home"))
		var is_glob: bool = applies == "always"
		array_scopes.append({
			"id": fid,
			"name": str(f.get("name", fid)),
			"applies": applies,
			"scope_tag": "Global" if is_glob else "Home",
			"is_global": is_glob,
			"level": 1 if i < 4 else 0,
			"built": i < 4,
			"dormant": false,
			"active_now": i < 4,
		})
		if i < 4:
			works.append({
				"id": fid,
				"key": "f:" + fid,
				"kind": "array",
				"name": str(f.get("name", fid)),
				"level": 1,
				"max": int(f.get("max_level", 3)),
				"gain": "+5%",
				"dormant": false,
				"upkeep": 10,
				"applies": applies,
			})
		else:
			catalogue.append({
				"id": fid,
				"kind": "array",
				"name": str(f.get("name", fid)),
				"gain": "+5%",
				"max": int(f.get("max_level", 3)),
				"upkeep": 10,
				"applies": applies,
				"ok": true,
				"next_cost": {"lt": 100, "materials": 1, "seasons": 1},
			})
	v["works"] = works
	v["catalogue"] = catalogue
	v["cave_abode_extras_view"] = {
		"ok": true,
		"at_home": true,
		"array_scopes": array_scopes,
		"tinh_tam_meditation": {},
		"scavengeable_ruins": [],
	}
	v["field_plots"] = {
		"plot_count": 2,
		"occupied_count": 2,
		"free_plots": 0,
		"ripe_count": 2,
		"growth_mult": 1.0,
		"can_work_here": true,
		"linh_thach": 500,
		"owned_seeds": {"ngung_khi_thao": 2},
		"plots": [
			{
				"index": 0,
				"occupied": true,
				"frozen": false,
				"template": "ngung_khi_thao",
				"name": "Ngưng Khí Thảo",
				"age": 4.0,
				"mature_years": 3.0,
				"ripe": true,
				"fit_label": "Rich",
				"growth_per_year": 1.0,
			},
			{
				"index": 1,
				"occupied": true,
				"frozen": false,
				"template": "hoa_linh_chi",
				"name": "Hỏa Linh Chi",
				"age": 5.0,
				"mature_years": 4.0,
				"ripe": true,
				"fit_label": "Normal",
				"growth_per_year": 1.0,
			},
		],
		"seed_catalog": [],
		"bag_herbs": [],
	}

	var actions: Array = []
	ab.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ab.show_view(v, "", false)

	# 1. All 12 arrays must carry crisp Global vs Home Only scope pills.
	var global_pills: int = 0
	var home_pills: int = 0
	for raw_sc in array_scopes:
		var sc: Dictionary = raw_sc as Dictionary
		var fid: String = str(sc.get("id", ""))
		var pill: Node = ab.find_child("ArrayScopePill_" + fid, true, false)
		assert_true(pill != null, "Array '%s' renders ArrayScopePill_%s" % [fid, fid])
		var ptxt: String = _collect_text(pill).strip_edges()
		if bool(sc.get("is_global", false)):
			assert_eq(ptxt, "Global", "Global array '%s' pill text is Global" % fid)
			global_pills += 1
		else:
			assert_eq(ptxt, "Home Only", "Home-only array '%s' pill text is Home Only" % fid)
			home_pills += 1
	assert_eq(global_pills + home_pills, 12, "All 12 Cave Abode arrays have scope pills")
	assert_true(global_pills > 0 and home_pills > 0, "Both Global (%d) and Home Only (%d) pills verified" % [global_pills, home_pills])

	# 2. Ripe plot 0 (matching seed owned) shows 1-click Harvest & Replant; plot 1 (no seed owned) does not.
	var hrb0: Button = ab.find_child("HarvestReplantPlotBtn_0", true, false) as Button
	var hrb1: Node = ab.find_child("HarvestReplantPlotBtn_1", true, false)
	assert_true(hrb0 != null and not hrb0.disabled, "Plot 0 with owned seed shows Harvest & Replant button")
	assert_true(hrb1 == null, "Plot 1 without owned seed hides Harvest & Replant button")
	hrb0.pressed.emit()
	assert_eq(actions.size(), 1, "Clicking Harvest & Replant emits one action")
	assert_eq(str(actions[0][0]), "harvest_and_replant", "Action verb is harvest_and_replant")
	assert_eq(Array(actions[0][1]), [0], "Action args carry [plot_idx]")


func test_abode_screen_tinh_tam_meditation_and_scavenge_ruin_actions() -> void:
	var ab := AbodeScreen.new()
	auto_free(ab)
	var v: Dictionary = _abode_view_base()
	ab.abode_extras_reader = func() -> Dictionary:
		return {
			"ok": true,
			"at_home": true,
			"array_scopes": [],
			"tinh_tam_meditation": {
				"action_id": "meditate_heart_demon",
				"name": "Tĩnh Tâm Điều Tức",
				"season_cost": 1.0,
				"tu_vi_gain": 0.0,
				"tam_ma_before": 26.0,
				"estimated_reduction": 8.0,
				"tam_ma_reduction_min": 6.0,
				"tam_ma_reduction_max": 10.0,
				"tam_ma_after_estimated": 18.0,
				"recommended": true,
				"can_meditate": true,
				"unavailable_reason": "",
			},
			"scavengeable_ruins": [
				{
					"id": "ruin_here",
					"name": "Fallen Elder Cavern",
					"grade": 3,
					"is_here": true,
					"can_scavenge_here": true,
					"route_seasons": 0.0,
				},
				{
					"id": "ruin_far",
					"name": "Distant Jade Grotto",
					"grade": 2,
					"is_here": false,
					"can_scavenge_here": false,
					"route_seasons": 2.5,
				},
			],
		}
	var actions: Array = []
	ab.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ab.show_view(v, "", false)

	# Tĩnh Tâm Điều Tức card
	var tt_card: Node = ab.find_child("TinhTamMeditationCard", true, false)
	assert_true(tt_card != null, "TinhTamMeditationCard rendered")
	var tt_txt: String = _collect_text(tt_card)
	assert_true(tt_txt.contains("1 season") and tt_txt.to_lower().contains("0 tu vi"), "Shows 1 season and 0 Tu Vi: %s" % tt_txt)
	assert_true(tt_txt.contains("−6..−10") or tt_txt.contains("-6..-10"), "Shows -6..-10 tam_ma range: %s" % tt_txt)
	assert_true(ab.find_child("TinhTamRecommendedPill", true, false) != null, "Shows Recommended pill when recommended=true")
	var med_btn: Button = ab.find_child("MeditateHeartDemonBtn", true, false) as Button
	assert_true(med_btn != null and not med_btn.disabled, "MeditateHeartDemonBtn enabled")
	med_btn.pressed.emit()
	assert_eq(actions.size(), 1, "Meditation click emits one action")
	assert_eq(str(actions[0][0]), "meditate_heart_demon", "Emits meditate_heart_demon")
	assert_eq(Array(actions[0][1]), [], "Emits empty args for meditate_heart_demon")

	# Scavenge Nearby Ancient Ruin card
	var sc_card: Node = ab.find_child("ScavengeRuinsCard", true, false)
	assert_true(sc_card != null, "ScavengeRuinsCard rendered when scavengeable_ruins is non-empty")
	var btn_here: Button = ab.find_child("ScavengeRuinBtn_ruin_here", true, false) as Button
	var btn_far: Button = ab.find_child("ScavengeRuinBtn_ruin_far", true, false) as Button
	assert_true(btn_here != null and not btn_here.disabled, "Local ruin scavenge button enabled")
	assert_true(btn_far != null and btn_far.disabled, "Distant ruin scavenge button disabled")
	btn_here.pressed.emit()
	assert_eq(actions.size(), 2, "Scavenge click emits second action")
	assert_eq(str(actions[1][0]), "scavenge_ruin", "Emits scavenge_ruin")
	assert_eq(Array(actions[1][1]), ["ruin_here"], "Emits [place_id] for scavenge_ruin")


func test_talisman_screen_seal_phu_bao_emits_explicit_preflight_seasons_and_action_id() -> void:
	var ts := TalismanScreen.new()
	auto_free(ts)
	ts.layout_w = 1440.0
	ts.seal_preview_reader = func(_req: Dictionary) -> Dictionary:
		return {
			"ok": true,
			"unlocked": true,
			"tier": 3,
			"seasons": 3,
			"ends_year": 1205,
			"sealed_art_name": "Thanh Liên Kiếm Quyết",
			"sealed_element_name": "Mộc",
			"success_pct": 76.0,
			"ink": 350,
			"stones_before": 2000,
			"stones_after": 1650,
			"charges": 3,
			"uses_per_fight": 1,
			"c_pb": 3.0,
			"m_pb": 45.0,
			"xp_success": 60,
			"xp_fail": 25,
			"age_before": 40.0,
			"age_after": 40.75,
			"lifespan_after": 220.0,
			"materials": [{"id": "mat_1"}],
			"v_struct": 200,
			"v_req": 180,
			"stop_triggers": ["Life ends", "Event arrives"],
			"whitelisted_arts": [{"id": "art_sword_1", "name": "Thanh Liên Kiếm Quyết", "element": "moc"}],
			"excluded_arts": [],
		}
	var actions: Array = []
	ts.action_requested.connect(func(act: String, args: Array): actions.append([act, args]))
	ts.show_view(
		{
			"year": 1204,
			"stones": 2000,
			"realm_index": 3,
			"skill_level": 4,
			"patterns": {"entries": [], "known_count": 0, "total_count": 0},
			"materials": [],
			"sealing": {"unlocked": true, "whitelisted_arts": [{"id": "art_sword_1", "name": "Thanh Liên Kiếm Quyết"}]},
		},
		"",
		false
	)
	ts.select_tab(TalismanScreen.TAB_SEAL)
	ts.selected_seal_tier = 3
	ts.selected_art_id = "art_sword_1"
	ts.open_confirm_seal_modal()

	var sp: Dictionary = ts.current_seal_params()
	assert_eq(str(sp.get("action_id", "")), "seal_phu_bao", "current_seal_params carries explicit action_id")
	assert_eq(int(sp.get("seasons", 0)), 3, "current_seal_params carries explicit seasons from _seal_preview")

	var commit_btn: Button = ts.find_child("ConfirmSealCommitBtn", true, false) as Button
	assert_true(commit_btn != null, "ConfirmSealCommitBtn exists in Confirm Seal modal")
	commit_btn.pressed.emit()
	assert_eq(actions.size(), 1, "ConfirmSealCommitBtn emits one multi_begin action")
	assert_eq(str(actions[0][0]), "multi_begin", "Action verb is multi_begin")
	var args: Array = Array(actions[0][1])
	assert_eq(str(args[0]), "seal_phu_bao", "First arg is seal_phu_bao")
	var emitted_params: Dictionary = args[1] as Dictionary
	assert_eq(str(emitted_params.get("action_id", "")), "seal_phu_bao", "Emitted params carries action_id")
	assert_eq(int(emitted_params.get("seasons", 0)), 3, "Emitted params carries seasons=3")
	assert_true(args.size() >= 3 and args[2] is Dictionary, "Emits explicit preflight context dict alongside multi_begin")
	var pf_ctx: Dictionary = args[2] as Dictionary
	assert_eq(str(pf_ctx.get("action_id", "")), "seal_phu_bao", "Preflight context carries action_id=seal_phu_bao")
	assert_eq(int(pf_ctx.get("seasons", 0)), 3, "Preflight context carries seasons=3")


func test_item_card_view_not_run_effect_badge_distinguishes_inactive_from_live_effects() -> void:
	var card: Dictionary = {
		"kind": "artifact",
		"header": {"name": "Cửu U Ma Ấn", "rarity": 5, "unique": true, "subtitle": "Cực phẩm Pháp bảo"},
		"effects": [
			{"name": "Huyết Sát", "rule": "+15% life steal on hit.", "closes": ""},
			{"name": "Hồn Tỏa (3)", "rule": "Seals enemy soul arts for 3s.", "closes": ""},
		],
		"not_run_effects": ["Hồn Tỏa (3)"],
		"has_not_run_effects": true,
	}
	var host := VBoxContainer.new()
	auto_free(host)
	ItemCardView.populate_body(host, card, 340.0, false)

	var effects_sec: Node = host.find_child("EffectsSection", true, false)
	assert_true(effects_sec != null, "EffectsSection exists")
	var effect_cards: Array = []
	for ch in effects_sec.get_children():
		if ch is PanelContainer:
			effect_cards.append(ch)
	assert_eq(effect_cards.size(), 2, "Renders both effect cards")
	var live_badges: Array = _find_all_named(effect_cards[0] as Node, "NotRunEffectBadge")
	var inactive_badges: Array = _find_all_named(effect_cards[1] as Node, "NotRunEffectBadge")
	assert_eq(live_badges.size(), 0, "Live effect card does NOT show NotRunEffectBadge")
	assert_eq(inactive_badges.size(), 1, "not_run Named Item effect card shows NotRunEffectBadge")
	assert_eq(
		_collect_text(inactive_badges[0] as Node).strip_edges(),
		"Not yet active",
		"Badge text clearly states 'Not yet active'"
	)

	# Verify has_not_run_effects=false produces zero badges.
	var card_live := card.duplicate(true)
	card_live["not_run_effects"] = []
	card_live["has_not_run_effects"] = false
	var host_live := VBoxContainer.new()
	auto_free(host_live)
	ItemCardView.populate_body(host_live, card_live, 340.0, false)
	assert_eq(_find_all_named(host_live, "NotRunEffectBadge").size(), 0, "All-live card renders zero NotRunEffectBadge pills")


func test_codex_p2_05_and_r5_p3_02_refining_ribbon_suppression_and_unbound_reattune_parity() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var s: GameSession = TestFixtures.minimal_session(8415, db, gd)
	var c: Character = s.player
	c.realm_index = 2
	c.skills["khi_dao"] = 5
	var items := ItemFactory.new(gd)
	var sw: Dictionary = items.artifact(rng(9), 1, 3, "kiem")
	var sw_pool: Array = items.masterwork_art_pool(str(sw.get("base", "kiem")), str(sw.get("element", "")), 3)
	assert_false(sw_pool.is_empty(), "Grade 3 sword has masterwork art pool")
	sw["owner_id"] = c.id
	sw["bound"] = false  # Unbound!
	sw["grade"] = 3
	sw["arts"] = [str(sw_pool[0])]
	var sw_id: String = db.add("items", sw)

	# R5-P3-02: Unified reattune_art eligibility predicate accepts unbound qualifying Grade 3+ combat artifact
	# consistently across Refinery, QueryRefining, and RefiningWindow!
	assert_true(Refinery.is_reattune_art_eligible(gd, sw, c.realm_index), "Refinery.is_reattune_art_eligible allows unbound Grade 3 combat artifact with MW art")
	var ref_v: Dictionary = GameQuery.refining_view(s)
	var sw_row: Dictionary = {}
	for raw_ar in Array(ref_v.get("artifacts", [])):
		if str((raw_ar as Dictionary).get("item_id", "")) == sw_id:
			sw_row = raw_ar as Dictionary
			break
	assert_false(sw_row.is_empty(), "refining_view lists unbound Grade 3 artifact")
	assert_true(bool(sw_row.get("can_reattune_art", false)), "QueryRefining marks unbound Grade 3 combat artifact can_reattune_art == true")

	var rw: RefiningWindow = auto_free(RefiningWindow.new())
	add_child(rw)
	assert_true(rw._can_show_reattune_art_card(sw_row), "RefiningWindow shows reattune card for unbound Grade 3 combat artifact")

	# Codex NEW-P2-05: build_delta suppresses exact Δ Power on temper_a random rerolls,
	# and flags base_stat_projection_only on temper_b Grade Elevation.
	var bd_ta: Dictionary = GameQuery.build_delta(s, {"item_id": sw_id, "sub_mode": "temper_a"})
	assert_true(bool(bd_ta.get("suppressed", false)), "build_delta suppresses exact delta for temper_a")
	assert_eq(str(bd_ta.get("reason", "")), "random_reroll", "temper_a suppression reason is random_reroll")
	assert_false(bool(bd_ta.get("ok", true)), "temper_a build_delta returns ok == false")

	var bd_tb: Dictionary = GameQuery.build_delta(s, {"item_id": sw_id, "sub_mode": "temper_b"})
	assert_true(bool(bd_tb.get("ok", false)), "build_delta succeeds for temper_b Grade Elevation")
	assert_true(bool(bd_tb.get("base_stat_projection_only", false)), "temper_b flags base_stat_projection_only")
	var host_r := VBoxContainer.new()
	auto_free(host_r)
	rw.build_delta_reader = func(req: Dictionary) -> Dictionary: return GameQuery.build_delta(s, req)
	var ribbon_ta: PanelContainer = rw._build_build_delta_ribbon(host_r, {"sub_mode": "temper_a", "item_id": sw_id}, sw_row, sw_id)
	assert_true(ribbon_ta == null, "RefiningWindow suppresses Δ Power ribbon for temper_a")
	var ribbon_tb: PanelContainer = rw._build_build_delta_ribbon(host_r, {"sub_mode": "temper_b", "item_id": sw_id}, sw_row, sw_id)
	assert_true(ribbon_tb != null, "RefiningWindow renders ribbon for temper_b Grade Elevation")
	var tb_txt: String = _collect_text(ribbon_tb)
	assert_true(tb_txt.to_lower().contains("base-stat") or tb_txt.to_lower().contains("chỉ số gốc"), "Grade Elevation ribbon notes base-stat projection: %s" % tb_txt)
	s.shutdown()
