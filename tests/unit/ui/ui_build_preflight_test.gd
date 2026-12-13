extends DaoTestSuite
## Sprint 5 Tier 4 In-Game Build Sheet Pre-Flight UI (E7, E8, E9, E10):
## verifies BuildPreflightAnalyzer across synthetic fixtures + live Character instances,
## and verifies CharacterWindow rendering in EN and VI with zero orphans or section-key drift.

const _PreflightAnalyzer = preload("res://src/gameplay/combat/fight/build_preflight_analyzer.gd")

static var _gd_cache: GameData = null


static func _gd() -> GameData:
	if _gd_cache == null:
		_gd_cache = GameData.load_from("res://assets/data")
	return _gd_cache


static func _loc_for(locale_code: String) -> Loc:
	var gd: GameData = _gd()
	var cfg: Dictionary = gd.file("l10n_config") if gd.registry.has_file("l10n_config") else {}
	var l := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _collect_texts(root: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			parts.append((cur as Label).text)
		elif cur is RichTextLabel:
			parts.append((cur as RichTextLabel).text)
		elif cur is Button:
			var bt: String = (cur as Button).text
			if bt != "":
				parts.append(bt)
		for ch in cur.get_children():
			stack.append(ch)
	return "\n".join(parts)


# =============================================================================
# E7 — Keystone Overrides & `only_tag` Card Stripping
# =============================================================================
func test_e7_keystone_overrides_and_only_tag_stripping() -> void:
	var gd: GameData = _gd()
	var fixture := {
		"keystones": [
			"Keen Edge",
			"Iron Covenant",
			"Heaven's Eye",
			"Boundless Sea",
			"One Sword Only",
			"Ten Thousand Swords Return",
		],
		"base_stats": {
			"block_rating": 107,
			"block": 107,
			"crit_chance": 24,
			"ward_strength": "100%",
			"passive_qi_regen": "8/s",
		},
		"arts": [
			{"id": "sword-art-1", "name": "Azure Sword Slash", "tags": ["sword"], "c_art": 1.2, "cooldown": 3.0},
			{"id": "sword-art-2", "name": "Cloud Sword Thrust", "tags": ["sword"], "c_art": 1.0, "cooldown": 2.5},
			{"id": "palm-art-1", "name": "Iron Palm Strike", "tags": ["palm"], "c_art": 1.1, "cooldown": 3.0},
			{"id": "seal-art-1", "name": "Earth Seal", "tags": ["seal"], "c_art": 0.9, "cooldown": 4.0},
		],
	}
	var res: Dictionary = _PreflightAnalyzer.analyze(fixture, gd)
	var ovs: Dictionary = res.stat_overrides
	assert_true(ovs.has("block_rating"), "Keen Edge overrides block_rating")
	assert_eq(int(ovs.block_rating.before), 107)
	assert_eq(int(ovs.block_rating.after), 0)
	assert_eq(str(ovs.block_rating.source_name), "Keen Edge")

	assert_true(ovs.has("crit_chance"), "Iron Covenant overrides crit_chance")
	assert_eq(int(ovs.crit_chance.after), 0)
	assert_eq(str(ovs.crit_chance.source_name), "Iron Covenant")

	assert_true(ovs.has("ward_strength"), "Heaven's Eye taxes ward_strength")
	assert_eq(str(ovs.ward_strength.after), "-30%")

	assert_true(ovs.has("passive_qi_regen"), "Boundless Sea zeroes passive_qi_regen")
	assert_eq(str(ovs.passive_qi_regen.after), "0/s")

	assert_true(ovs.has("block"), "One Sword Only overrides block")
	assert_eq(int(ovs.block.after), 0)
	assert_eq(str(ovs.block.source_name), "One Sword Only")

	var stripped: PackedStringArray = res.stripped_art_ids
	assert_eq(stripped.size(), 2, "only_tag='sword' strips the 2 non-sword arts")
	assert_true(stripped.has("palm-art-1"))
	assert_true(stripped.has("seal-art-1"))
	assert_false(stripped.has("sword-art-1"))
	assert_eq(str(res.active_art_ratio), "2 / 4")


# =============================================================================
# E8 — Variant-Root Padlocks & 0-Damage Bar Check
# =============================================================================
func test_e8_variant_root_padlock_and_zero_offense() -> void:
	var gd: GameData = _gd()
	# Missing/zero Thunder root (loi=0 <= 0.0) -> padlocked; leaving only a non-damaging stance -> 0 offense!
	var locked_fixture := {
		"roots": {"loi": 0.0, "kim": 60.0},
		"arts": [
			"the-chain-carries-it-down",
			{"id": "pure-guard-stance", "name": "Still Guard", "tags": ["stance", "guard"], "c_art": 0.0, "cooldown": 5.0},
		],
	}
	var res_locked: Dictionary = _PreflightAnalyzer.analyze(locked_fixture, gd)
	var locks: Array = res_locked.root_locked_arts
	assert_eq(locks.size(), 1, "the-chain-carries-it-down locked when loi=0 <= 0.0")
	assert_eq(str(locks[0].art_id), "the-chain-carries-it-down")
	assert_eq(str(locks[0].elem_key), "loi")
	assert_eq(int(locks[0].required), 1)
	assert_float(float(locks[0].current)).is_equal_approx(0.0, 0.01)
	assert_true(bool(res_locked.has_zero_offense), "only non-damaging stance remains -> zero offense")

	# Any positive Thunder purity (> 0.0, e.g. 26.0) unlocks cleanly to match BuildFileCompiler._root_gate!
	var unlocked_fixture := {
		"roots": {"loi": 26.0, "kim": 60.0},
		"arts": [
			"the-chain-carries-it-down",
			{"id": "pure-guard-stance", "name": "Still Guard", "tags": ["stance", "guard"], "c_art": 0.0, "cooldown": 5.0},
		],
	}
	var res_unlocked: Dictionary = _PreflightAnalyzer.analyze(unlocked_fixture, gd)
	assert_eq((res_unlocked.root_locked_arts as Array).size(), 0, "positive Thunder purity (> 0.0) unlocks art")
	assert_false(bool(res_unlocked.has_zero_offense), "unlocked thunder art clears zero-offense banner")

	# With adapted_copy: true at loi=0 -> bypasses padlock & offensive art stays active!
	var adapted_fixture := {
		"roots": {"loi": 0.0, "kim": 60.0},
		"arts": [
			{"id": "the-chain-carries-it-down", "adapted_copy": true},
		],
	}
	var res_adapted: Dictionary = _PreflightAnalyzer.analyze(adapted_fixture, gd)
	assert_eq((res_adapted.root_locked_arts as Array).size(), 0, "adapted_copy bypasses root padlock")
	assert_true((res_adapted.adapted_art_ids as PackedStringArray).has("the-chain-carries-it-down"))
	assert_false(bool(res_adapted.has_zero_offense), "active damaging thunder art clears zero-offense banner")


# =============================================================================
# E9 — Live "Matches X Arts", Phantom Companion Tree & Unscoped Dead Healing
# =============================================================================
func test_e9_scoped_matches_phantom_companions_and_dead_healing() -> void:
	var gd: GameData = _gd()
	var fixture := {
		"arts": [
			{"id": "flame-sword", "name": "Flame Sword", "element": "fire", "tags": ["sword", "fire"], "c_art": 1.1, "cooldown": 3.0},
			{"id": "ember-slash", "name": "Ember Slash", "element": "fire", "tags": ["sword", "fire"], "c_art": 1.0, "cooldown": 2.5},
		],
		"scoped_mods": [
			{"source_kind": "notable", "source_id": "n_fire", "source_name": "Blazing Edge", "stat": "attack_pct", "value": 15.0, "scope": ["hoa"]},
			{"source_kind": "notable", "source_id": "n_ice", "source_name": "Frost Heart", "stat": "attack_pct", "value": 15.0, "scope": ["bang"]},
			{"source_kind": "notable", "source_id": "n_def", "source_name": "Frost Ward", "stat": "resist_pct", "value": 12.0, "scope": ["bang"]},
			{"source_kind": "notable", "source_id": "n_comp", "source_name": "Beast Bond", "stat": "companion_power_pct", "value": 18.0, "scope": []},
		],
		"items": [
			{
				"id": "it_sword_ring",
				"name": "Crimson Sword Ring",
				"modifiers": [{"key": "attack_pct", "value": 10.0, "scope": ["sword"]}],
			},
			{
				"id": "it_fan_charm",
				"name": "Wind Fan Charm",
				"modifiers": [{"key": "attack_pct", "value": 10.0, "scope": ["fan"]}],
			},
		],
		"unscoped_stats": {"healing_pct": 18.0},
		"beasts": [],
	}
	var res: Dictionary = _PreflightAnalyzer.analyze(fixture, gd)
	var nm: Dictionary = res.notable_matches
	assert_eq(int(nm["n_fire"].matched_art_count), 2, "Blazing Edge matches both fire arts")
	assert_false(bool(nm["n_fire"].inactive))
	assert_eq(int(nm["n_ice"].matched_art_count), 0, "Frost Heart matches 0 arts -> INACTIVE")
	assert_true(bool(nm["n_ice"].inactive))
	assert_false(nm.has("n_def"), "defensive resist_pct is not flagged as an offensive scoped mod")

	var im: Dictionary = res.item_matches
	assert_eq(int(im["it_sword_ring"].matched_art_count), 2)
	assert_eq(int(im["it_fan_charm"].matched_art_count), 0)
	assert_true(bool(im["it_fan_charm"].inactive))

	assert_true(bool(res.phantom_companions.detected), "companion notable with 0 beasts is flagged")
	assert_true(bool(res.dead_healing.detected), "unscoped healing_pct >= 10% with 0 heal arts is flagged")

	# Adding a bonded beast clears phantom_companions!
	fixture["beasts"] = ["spirit_crane_1"]
	var res_with_beast: Dictionary = _PreflightAnalyzer.analyze(fixture, gd)
	assert_false(bool(res_with_beast.phantom_companions.detected), "owning a beast clears phantom companion flag")


# =============================================================================
# E10 — Coexisting Dual-Stance Badges, Same-Group Clashes & Clock Conflicts
# =============================================================================
func test_e10_coexisting_stances_clashes_and_clock_conflicts() -> void:
	var gd: GameData = _gd()
	# 1. Legal dual-stance coexistence (`deep-winter-form` breath + `heart-in-the-jade-vessel` guard)
	var coex_fixture := {
		"arts": [
			"deep-winter-form",
			"heart-in-the-jade-vessel",
			{"id": "ice-lance", "name": "Ice Lance", "element": "ice", "tags": ["ice"], "c_art": 1.2, "cooldown": 3.0},
		],
	}
	var res_coex: Dictionary = _PreflightAnalyzer.analyze(coex_fixture, gd)
	assert_eq((res_coex.coexisting_stance_pairs as Array).size(), 1, "deep-winter-form + heart-in-the-jade-vessel coexist")
	assert_eq((res_coex.stance_clashes as Array).size(), 0)

	# 2. Same-group stance clash (`bank-the-kiln-stance` + `crucible-guard`, both `guard`) + sequence breaker + clock window
	var clash_fixture := {
		"arts": [
			"bank-the-kiln-stance",
			"crucible-guard",
			"the-handle-points-east",
			{"id": "a-branch-in-spring", "cooldown": 6.5},
		],
	}
	var res_clash: Dictionary = _PreflightAnalyzer.analyze(clash_fixture, gd)
	assert_eq((res_clash.stance_clashes as Array).size(), 1, "two guard-group stances emit amber Stance Clash")
	assert_eq(str(res_clash.stance_clashes[0].reason), "same_group")
	var clock_kinds: Array = Array(res_clash.clock_conflicts).map(func(x): return str((x as Dictionary).kind))
	assert_true(clock_kinds.has("sequence_breaker"), "non-Metal art breaks the-handle-points-east sequence")
	assert_true(clock_kinds.has("clock_window"), "solo a-branch-in-spring 6.5s CD > 5.5s window emits clock conflict")


# =============================================================================
# Live Character Instance Smoke Check (Zero Side Effects)
# =============================================================================
func test_live_character_analysis_has_zero_side_effects() -> void:
	var gd: GameData = _gd()
	var c := Character.new()
	c.id = "test_preflight_c1"
	c.name = "Thẩm Thanh"
	c.linh_can.elements["kim"] = 65.0
	c.linh_can.variants["loi"] = 0.0
	# Open Keen Edge (9000) and Bubble Shield companion notable (5167) on real Đạo Đồ map
	c.tree_nodes = [9000, 5167]
	c.techniques["t_thunder"] = {
		"def": {
			"tech_id": "t_thunder",
			"name": "Lôi Khuyết Kiếm Quyết",
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 9,
			"abilities": [
				{"ability_id": "the-chain-carries-it-down", "unlock_layer": 1},
			],
		},
		"layer": 3,
		"mastery": 0.0,
	}
	c.main_tech = "t_thunder"
	var res: Dictionary = _PreflightAnalyzer.analyze(c, gd)
	assert_true((res.stat_overrides as Dictionary).has("block_rating"), "live Character Keen Edge node detected")
	assert_eq((res.root_locked_arts as Array).size(), 1, "live Character thunder art padlocked at loi=0")
	assert_true(bool(res.phantom_companions.detected), "live Character Bubble Shield notable with 0 beasts detected")
	assert_eq(c.tree_nodes.size(), 2, "analyzer never mutates Character state")


# =============================================================================
# CharacterWindow UI Render Test (EN & VI, Zero Orphans, Section-Key Safe)
# =============================================================================
func _showcase_view_and_preflight(gd: GameData) -> Dictionary:
	var fixture := {
		"keystones": ["Keen Edge", "Ten Thousand Swords Return"],
		"base_stats": {"block_rating": 107, "block": 107},
		"roots": {"loi": 0.0, "kim": 68.0},
		"arts": [
			{"id": "blade-thousand-cut-return", "name": "Thousand-Cut Return", "element": "metal", "tags": ["sword", "metal"], "c_art": 1.2, "cooldown": 4.0},
			{"id": "the-chain-carries-it-down", "name": "The Chain Carries It Down", "element": "thunder", "tags": ["sword", "thunder"], "c_art": 1.4, "cooldown": 5.0, "requires": {"root_has": ["thunder"]}},
			{"id": "body-flesh-seal-slam", "name": "Flesh-Seal Slam", "element": "physical", "tags": ["palm"], "c_art": 1.0, "cooldown": 3.5},
			{"id": "deep-winter-form", "name": "Deep Winter Form", "tags": ["sword", "stance", "ice"], "c_art": 0.0, "cooldown": 6.0, "states": [{"id": "deep-winter", "stance_group": "breath", "coexists_with": ["jade-vessel"]}]},
			{"id": "heart-in-the-jade-vessel", "name": "Heart in the Jade Vessel", "tags": ["sword", "stance", "water"], "c_art": 0.0, "cooldown": 6.0, "states": [{"id": "jade-vessel", "stance_group": "guard", "coexists_with": ["deep-winter"]}]},
			{"id": "crucible-guard", "name": "Crucible Guard", "tags": ["sword", "stance", "fire"], "c_art": 0.0, "cooldown": 6.0, "states": [{"id": "crucible-guard", "stance_group": "guard"}]},
		],
		"scoped_mods": [
			{"source_kind": "notable", "source_id": "n_sword", "source_name": "Sword Heart", "stat": "attack_pct", "value": 16.0, "scope": ["sword"]},
			{"source_kind": "notable", "source_id": "n_needle", "source_name": "Silver Needle", "stat": "attack_pct", "value": 14.0, "scope": ["needle"]},
			{"source_kind": "notable", "source_id": "n_beast", "source_name": "Beast Bond", "stat": "companion_power_pct", "value": 15.0, "scope": []},
		],
		"items": [
			{"id": "it_blade_ring", "name": "Azure Sword Ring", "modifiers": [{"key": "attack_pct", "value": 12.0, "scope": ["sword"]}]},
			{"id": "it_fan_seal", "name": "Cloud Fan Seal", "modifiers": [{"key": "attack_pct", "value": 12.0, "scope": ["fan"]}]},
		],
		"beasts": [],
	}
	var v := {
		"id": "p_preflight",
		"name": "Lâm Thanh Kiếm",
		"alive": true,
		"is_player": true,
		"realm_label": "Trúc Cơ Trung kỳ",
		"level": 14,
		"layer": 4,
		"sect": "",
		"rank": "",
		"age": 34.0,
		"lifespan": 240.0,
		"power": 1820,
		"provisional": false,
		"cultivation": {"tu_vi": 120.0, "requirement": 400.0, "rate": 24.0, "seasons_to_next": 12, "held": false, "top": false, "bottleneck": {}},
		"roots": {
			"tier": "Dị linh căn",
			"speed": 1.35,
			"elements": [{"id": "kim", "name": "Kim", "purity": 68.0, "grade": "Thượng phẩm", "role": "attack"}],
			"variants": [{"id": "loi", "name": "Lôi", "purity": 0.0, "origin": "mutant", "lines": []}],
		},
		"talents": [{"id": "can_cot", "name": "Căn cốt", "value": 64.0, "grade": "Thượng", "bonus": 4}],
		"vitals": [{"key": "health", "label": "Health (khí huyết)", "value": 320.0, "max": 320.0}],
		"combat": [
			{"key": "ward_pts", "label": "Ward points", "value": 420.0},
			{"key": "block", "label": "Block", "value": 107.0},
			{"key": "crit", "label": "Critical chance", "value": 0.24},
			{"key": "evade", "label": "Evade", "value": 0.14},
		],
		"formations": {
			"set": "",
			"lay": true,
			"stones": 240,
			"fuel": 0,
			"reserved": 0.0,
			"cap": 0.6,
			"current": {},
			"known": [],
			"raise": {},
			"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
			"pool": [
				{"id": "blade-thousand-cut-return", "name": "Thousand-Cut Return", "icon": "", "node": 0},
				{"id": "the-chain-carries-it-down", "name": "The Chain Carries It Down", "icon": "", "node": 0},
				{"id": "body-flesh-seal-slam", "name": "Flesh-Seal Slam", "icon": "", "node": 0},
				{"id": "deep-winter-form", "name": "Deep Winter Form", "icon": "", "node": 0},
				{"id": "heart-in-the-jade-vessel", "name": "Heart in the Jade Vessel", "icon": "", "node": 0},
				{"id": "crucible-guard", "name": "Crucible Guard", "icon": "", "node": 0},
			],
		},
		"slots": [{"slot": "main", "index": 0, "tech": {}}],
		"known": [],
		"speed_label": "metal = x1.20",
		"gear": [
			{"id": "it_blade_ring", "slot": "ring", "name": "Azure Sword Ring", "rarity": 3, "text": "+12% Sword Attack"},
			{"id": "it_fan_seal", "slot": "extra", "name": "Cloud Fan Seal", "rarity": 2, "text": "+12% Fan Attack"},
		],
		"crafts": [],
		"dao_do": {"open": 24, "unspent": 2},
		"fate": {"origin": "Tán tu", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"breakdowns": {},
	}
	return CharacterWindow.enrich_from_preflight(v, fixture, gd)


func test_character_window_renders_all_preflight_widgets_en_and_vi() -> void:
	var gd: GameData = _gd()
	var v: Dictionary = _showcase_view_and_preflight(gd)

	# English 1080p full layout
	var w_en: CharacterWindow = auto_free(CharacterWindow.new())
	w_en.loc = _loc_for("en")
	add_child(w_en)
	w_en.show_view(v, "combat", false)

	assert_eq(w_en.tab(), "combat")
	assert_eq(w_en.section_keys(), ["formation", "combat"], "Pre-Flight strip must not alter Combat tab section_keys")
	assert_true(_find(w_en, "BuildPreflightStrip") != null)
	assert_true(_find(w_en, "PreflightActiveArtsBadge") != null)
	assert_true(_find(w_en, "PreflightOverride_block_rating") != null)
	assert_true(_find(w_en, "PreflightNotablePill_n_sword") != null)
	assert_true(_find(w_en, "PreflightNotablePill_n_needle") != null)
	assert_true(_find(w_en, "PreflightPhantomCompanionPill") != null)
	assert_true(_find(w_en, "PreflightCoexistsChip_0") != null)
	assert_true(_find(w_en, "PreflightStanceClashChip_0") != null)

	var stripped_btn: Control = _find(w_en, "Art_body-flesh-seal-slam") as Control
	assert_true(stripped_btn != null)
	assert_float(stripped_btn.modulate.a).is_equal_approx(0.88, 0.01)
	assert_true(_find(w_en, "ArtStrippedBadge_body-flesh-seal-slam") != null)
	assert_true(_find(w_en, "ArtRootLockBadge_the-chain-carries-it-down") != null)
	assert_true(_find(w_en, "ArtCoexistsBadge_deep-winter-form") != null)
	assert_true(_find(w_en, "ArtClashBadge_crucible-guard") != null)

	var block_tile: Node = _find(w_en, "Stat_block")
	assert_true(block_tile != null)
	var block_val: Label = block_tile.find_child("TileValue", true, false) as Label
	assert_true(block_val != null and block_val.text.contains("→ 0"), "Keen Edge override shown on Block tile")

	var en_dump: String = _collect_texts(w_en)
	assert_false(en_dump.contains("[MISSING:"), "zero missing l10n markers in EN")
	assert_true(en_dump.contains("Build Pre-Flight"))
	assert_true(en_dump.contains("Active Arts: 4 / 6"))
	assert_true(en_dump.contains("STRIPPED"))
	assert_true(en_dump.contains("Thunder 0/1"))
	assert_true(en_dump.contains("No Bonded Beast"))
	assert_true(en_dump.contains("✓ Coexists"))

	# Equipment tab E9 pills on Gear & Đạo Đồ
	w_en.open_tab("equipment")
	assert_true(_find(w_en, "GearMatchPill_it_blade_ring") != null)
	assert_true(_find(w_en, "GearMatchPill_it_fan_seal") != null)
	assert_true(_find(w_en, "DaoDoPreflightPills") != null)

	# Vietnamese 720p compact layout + zero-offense banner check
	var v_zero: Dictionary = v.duplicate(true)
	(v_zero["preflight"] as Dictionary)["has_zero_offense"] = true
	var w_vi: CharacterWindow = auto_free(CharacterWindow.new())
	w_vi.compact = true
	w_vi.loc = _loc_for("vi")
	add_child(w_vi)
	w_vi.show_view(v_zero, "combat", false)

	assert_true(_find(w_vi, "PreflightZeroOffenseBanner") != null)
	var vi_dump: String = _collect_texts(w_vi)
	assert_false(vi_dump.contains("[MISSING:"), "zero missing l10n markers in VI")
	assert_true(vi_dump.contains("Kiểm tra lối tu"))
	assert_true(vi_dump.contains("KHÔNG CÓ CHIÊU KẾT LIỄU"))
	assert_true(vi_dump.contains("BỊ LƯỢC"))
	assert_true(vi_dump.contains("Lôi 0/1"))
	assert_true(vi_dump.contains("Chưa có linh thú"))
	assert_true(vi_dump.contains("✓ Song hành"))
