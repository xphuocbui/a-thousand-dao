extends DaoTestSuite
## Unit tests for ItemCard (PoE2-style structured item cards), ItemFactory.describe()
## named-artifact formatting, the 4 new combat stat labels, and GameQuery card wiring
## (character, inventory, market_items) + strict read-only purity.


func _mini_session() -> Dictionary:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.db = WorldDB.new()
	var loc_id: String = s.db.add("places", {
		"name": "Thanh Vân Phường Thị",
		"kind": "settlement",
		"type": "town",
		"market": true,
		"region_id": "",
		"tile": [10, 10],
		"density": 1.2,
		"danger": 1,
	})
	var p := Character.new()
	p.id = "p_card_hero"
	p.name = "Kiếm Khách"
	p.gender = "male"
	p.origin = "tan_tu"
	p.location_id = loc_id
	p.home_id = loc_id
	p.realm_index = 1
	p.stage = 0
	p.level = 11
	p.level_peak = 11
	p.linh_thach = 5000
	p.linh_can = LinhCan.new()
	p.linh_can.elements = {"hoa": 70.0, "kim": 65.0}
	for def in gd.thien_phu_defs():
		p.thien_phu[str(def.id)] = 60
	s.player = p
	s.db.put("people", p.to_dict())
	s._wire()
	return {"session": s, "loc_id": loc_id}


func _find_prop(card: Dictionary, label: String) -> Dictionary:
	for p in Array(card.get("properties", [])):
		if p is Dictionary and str((p as Dictionary).get("label", "")) == label:
			return p as Dictionary
	return {}


func _has_flag(card: Dictionary, prefix: String) -> bool:
	for f in Array(card.get("flags", [])):
		if f is Dictionary and str((f as Dictionary).get("label", "")).begins_with(prefix):
			return true
	return false


func test_four_new_combat_labels_present_fight_only_and_precision_invariant() -> void:
	var gd := game_data()
	var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
	var overrides: Dictionary = gd.file("character_stat_labels").get("precision_overrides", {})
	for key in ["art_cost_health_pct", "cast_ward_duration_pct", "leech_health_pct", "stack_grant"]:
		assert_true(labels.has(key), "label exists for %s" % key)
		assert_true(bool(labels[key].get("fight_only", false)), "%s is fight_only" % key)
		assert_near(float(overrides.get(key, 0.0)), 0.01, 1e-6, "%s keeps 0.01 precision override" % key)
		assert_near(gd.stat_precision(key), 0.01, 1e-6, "stat_precision(%s) == 0.01" % key)
	assert_eq(ItemCard.format_scoped_mod(gd, "leech_health_pct", 10.0, []), "+10% health leech")
	assert_eq(ItemCard.format_scoped_mod(gd, "stack_grant", 1.0, ["kim", "debuff"]), "+1 bonus stack granted (Metal Debuff)")
	assert_eq(ItemCard.scope_label(gd, ["sword"]), "Sword")
	assert_eq(ItemCard.scope_label(gd, ["hoa", "over_time"]), "Fire Over Time")


func test_rolled_grade0_pham_artifact_has_no_affixes_note_and_base_common_art_ward() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	var sword: Dictionary = items.artifact(rng, 0, 0, "none", "phi_kiem")
	var card: Dictionary = ItemCard.build(gd, sword, {
		"icon": GameQuery.item_icon(sword),
		"art_icon_fn": Callable(GameQuery, "art_icon"),
		"value": 1240,
	})
	assert_eq(str(card.kind), "artifact")
	assert_eq(int(card.header.rarity), 1)
	assert_eq(str(card.header.rarity_word), "Phàm")
	assert_eq(str(card.header.grade_name), "Phàm phẩm")
	assert_eq(str(card.header.base_name), "Phi Kiếm")
	assert_true(str(card.header.get("icon", "")).contains("artifact_phi_kiem"), "header carries painted item icon path")
	var sword_hero: Array = Array(card.header.get("hero_stats", []))
	assert_eq(sword_hero.size(), 1, "weapon exposes ATK hero stat")
	assert_eq(str(sword_hero[0].label), "ATK")
	assert_true(int(str(sword_hero[0].value)) > 0, "weapon ATK hero value > 0")
	assert_true(bool(_find_prop(card, "Attack").get("in_hero", false)), "Attack property tagged in_hero")
	assert_true(bool(_find_prop(card, "Fits").get("in_footer", false)), "Fits property tagged in_footer")
	assert_true(bool(_find_prop(card, "Value").get("in_footer", false)), "Value property tagged in_footer")
	assert_true(str(card.footer.get("left", "")).contains("Weapon"), "artifact footer.left shows fitting slots")
	assert_eq(str(card.footer.get("right", "")), "1,240 Linh thạch", "footer.right formats thousands with comma")
	assert_true(Array(card.modifiers).is_empty(), "grade 0 has 0 affixes")
	assert_true(Array(card.notes).any(func(n): return str(n).contains("No affixes") and str(n).contains("Phàm")),
		"grade 0 note states no affixes: %s" % str(card.notes))
	assert_eq(Array(card.granted).size(), 1, "phi_kiem gets its base common art")
	var g0: Dictionary = card.granted[0]
	assert_eq(str(g0.kind), "art")
	assert_eq(str(g0.id), "flying-sword-strike")
	assert_true(bool(g0.common), "base art marked common=true")
	assert_true(g0.has("icon"), "granted art includes icon field")
	assert_true(str(g0.meta).contains("CD") and str(g0.meta).contains("Qi"), "common art has CD/Qi meta: %s" % str(g0.meta))

	var armour: Dictionary = items.artifact(rng, 0, 0, "none", "giap")
	var acard: Dictionary = ItemCard.build(gd, armour)
	assert_eq(Array(acard.granted).size(), 1, "giap gets its base common ward")
	var gw: Dictionary = acard.granted[0]
	assert_eq(str(gw.kind), "ward")
	assert_true(bool(gw.common), "base ward marked common=true")
	assert_true(str(gw.rule) != "" and str(gw.meta) != "", "ward has populated meta and rule")
	var def_p: Dictionary = _find_prop(acard, "Defense")
	assert_true(str(def_p.get("detail", "")).contains("Body Shield & Block"), "body_gear defense detail")
	assert_true(bool(def_p.get("in_hero", false)), "Defense property tagged in_hero")
	var a_hero: Array = Array(acard.header.get("hero_stats", []))
	assert_eq(a_hero.size(), 1, "armour exposes DEF hero stat")
	assert_eq(str(a_hero[0].label), "DEF")
	assert_true(str(a_hero[0].detail).contains("Body Shield & Block"), "armour DEF hero detail")


func test_rolled_grade3_thuong_artifact_ranges_root_match_and_compare() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101

	var weak: Dictionary = items.artifact(rng, 0, 0, "none", "phi_kiem")
	var strong: Dictionary = items.artifact(rng, 1, 3, "hoa", "phi_kiem")
	assert_true(Array(strong.affixes).size() >= 2, "grade 3 rolls multiple affixes")

	var lc := LinhCan.new()
	lc.elements = {"hoa": 65.0}
	var card: Dictionary = ItemCard.build(gd, strong, {
		"linh_can": lc,
		"compare_against": weak,
		"compare_slot": "weapon",
		"value": items.value_of(strong),
	})

	assert_eq(int(card.header.rarity), 4)
	assert_eq(str(card.header.rarity_word), "Thượng")
	assert_eq(Array(card.modifiers).size(), Array(strong.affixes).size())
	for m in Array(card.modifiers):
		assert_eq(str(m.source), "affix")
		assert_true(str(m.range_text).begins_with("[") and str(m.range_text).ends_with("]"),
			"rolled affix carries range_text: %s" % str(m))

	var elem_p: Dictionary = _find_prop(card, "Element")
	assert_false(elem_p.is_empty(), "Element property shown")
	assert_true(str(elem_p.detail).contains("+15% root match"), "root match detail: %s" % str(elem_p))
	assert_eq(str(elem_p.tone), "good")

	var cmp: Dictionary = card.compare
	assert_false(cmp.is_empty(), "compare populated")
	assert_eq(str(cmp.against_name), str(weak.name))
	assert_eq(str(cmp.against_slot), "weapon")
	assert_eq(Array(cmp.rows).size(), 3, "compare has ATK, DEF, Modifiers")
	var by_lbl := {}
	for r in Array(cmp.rows):
		by_lbl[str(r.label)] = r
	assert_true(float(by_lbl["ATK"].delta) > 0.0, "ATK delta positive")
	assert_eq(str(by_lbl["ATK"].unit), "flat")
	assert_true(float(by_lbl["Modifiers"].delta) > 0.0, "Modifiers delta positive")
	assert_eq(str(by_lbl["Modifiers"].unit), "count")


func test_named_artifacts_modifiers_effects_arts_wards_and_reserve_arts() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# 1. blade-rain-calling-sword: scoped Sword modifiers + authored art
	var rain: Dictionary = items.named_artifact("blade-rain-calling-sword", 1)
	var rcard: Dictionary = ItemCard.build(gd, rain)
	assert_eq(str(rcard.header.named), "blade-rain-calling-sword")
	assert_eq(Array(rcard.modifiers).size(), 6, "all 6 authored modifiers (scoped + unscoped)")
	assert_true(Array(rcard.modifiers).any(func(m): return str(m.scope_label) == "Sword" and str(m.text).contains("(Sword)")),
		"scoped Sword modifier formatted: %s" % str(rcard.modifiers))
	assert_eq(Array(rcard.granted).size(), 1)
	assert_eq(str(rcard.granted[0].kind), "art")
	assert_eq(str(rcard.granted[0].id), "blade-sword-rain")
	assert_false(bool(rcard.granted[0].common))
	assert_true(str(rcard.granted[0].meta).contains("CD 3.0s") and str(rcard.granted[0].meta).contains("Cost 4% Qi"),
		"art meta enriched from combat_library: %s" % str(rcard.granted[0].meta))
	assert_true(str(rcard.granted[0].rule).contains("Afterimage"))

	# 2. blade-sword-nest-flag: Effect with rule + closes
	var flag: Dictionary = items.named_artifact("blade-sword-nest-flag", 1)
	var fcard: Dictionary = ItemCard.build(gd, flag)
	assert_eq(Array(fcard.effects).size(), 1)
	assert_true(str(fcard.effects[0].name).contains("Sword Chorus"))
	assert_true(str(fcard.effects[0].rule).contains("6 % more"))
	assert_true(str(fcard.effects[0].closes).contains("15 % less"))

	# 3. blade-unbroken-edge-ring: Unique + Effect + reserve_art
	var ring: Dictionary = items.named_artifact("blade-unbroken-edge-ring", 2)
	var ucard: Dictionary = ItemCard.build(gd, ring)
	assert_true(bool(ucard.header.unique), "grade 4 named ring is Unique")
	assert_true(_has_flag(ucard, "Unique"), "Unique badge present")
	assert_eq(Array(ucard.effects).size(), 1)
	assert_true(str(ucard.effects[0].name).contains("Lingering Afterimage"))
	assert_true(str(ucard.effects[0].closes).contains("30 % less"))
	assert_eq(Array(ucard.granted).size(), 1)
	assert_eq(str(ucard.granted[0].kind), "reserve_art")
	assert_eq(str(ucard.granted[0].meta), "Reserves 15% Qi")
	assert_true(str(ucard.granted[0].rule).contains("sword arts crit"))

	# 4. body-first-stand-pendant: unscoped modifiers + Effect
	var pend: Dictionary = items.named_artifact("body-first-stand-pendant", 1)
	var pcard: Dictionary = ItemCard.build(gd, pend)
	assert_eq(Array(pcard.modifiers).size(), 3)
	assert_eq(Array(pcard.effects).size(), 1)
	assert_true(str(pcard.effects[0].name).contains("First Stand"))
	assert_true(str(pcard.effects[0].rule) != "", "First Stand effect rule resolved")

	# 5. blade-edge-hiding-robe: authored ward enriched from combat_library
	var robe: Dictionary = items.named_artifact("blade-edge-hiding-robe", 1)
	var wcard: Dictionary = ItemCard.build(gd, robe)
	assert_eq(Array(wcard.granted).size(), 1)
	assert_eq(str(wcard.granted[0].kind), "ward")
	assert_false(bool(wcard.granted[0].common))
	assert_true(str(wcard.granted[0].meta).contains("Drain"), "ward meta from combat_library: %s" % str(wcard.granted[0]))
	assert_true(str(wcard.granted[0].rule).contains("411"), "ward payload enriched when template rule is empty: %s" % str(wcard.granted[0]))


func test_set_artifact_tracks_worn_counts_bonus_activation_and_effect_rule() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var vessel: Dictionary = items.named_artifact("bt-jade-vessel", 2)

	# 1/3 worn
	var c1: Dictionary = ItemCard.build(gd, vessel, {"equipped_named_ids": ["bt-jade-vessel"]})
	assert_true(_has_flag(c1, "Set Item"), "Set Item badge present")
	assert_eq(str(c1.set.id), "bt-regalia")
	assert_eq(int(c1.set.worn), 1)
	assert_eq(int(c1.set.total), 3)
	assert_eq(Array(c1.set.pieces).size(), 3)
	assert_true(bool(c1.set.bonuses[0].active), "1pc active at 1/3")
	assert_false(bool(c1.set.bonuses[1].active), "2pc inactive at 1/3")
	assert_false(bool(c1.set.bonuses[2].active), "3pc inactive at 1/3")
	assert_true(str(c1.set.bonuses[2].effect_name).contains("The Keeper's Stillness"))
	assert_true(str(c1.set.bonuses[2].effect_rule).contains("quarter of your health"),
		"full-set effect_rule resolved from combat_effects.json: %s" % str(c1.set.bonuses[2]))
	# World-depth signature without authored arts/wards on ho_lo base falls back to common art
	assert_eq(Array(c1.granted).size(), 1, "bt-jade-vessel gets ho_lo common art")
	assert_eq(str(c1.granted[0].id), "gourd-spout")
	assert_true(bool(c1.granted[0].common))

	# 2/3 worn
	var c2: Dictionary = ItemCard.build(gd, vessel, {"equipped_named_ids": ["bt-jade-vessel", "bt-pavilion-frost-seal"]})
	assert_eq(int(c2.set.worn), 2)
	assert_true(bool(c2.set.bonuses[0].active), "1pc active at 2/3")
	assert_true(bool(c2.set.bonuses[1].active), "2pc active at 2/3")
	assert_false(bool(c2.set.bonuses[2].active), "3pc inactive at 2/3")

	# 3/3 worn
	var c3: Dictionary = ItemCard.build(gd, vessel, {"equipped_named_ids": ["bt-jade-vessel", "bt-pavilion-frost-seal", "bt-clear-heart-mirror"]})
	assert_eq(int(c3.set.worn), 3)
	assert_true(bool(c3.set.bonuses[0].active), "1pc active at 3/3")
	assert_true(bool(c3.set.bonuses[1].active), "2pc active at 3/3")
	assert_true(bool(c3.set.bonuses[2].active), "3pc active at 3/3")
	assert_true(Array(c3.set.pieces).all(func(p): return bool(p.worn)), "all 3 pieces marked worn")


func test_item_factory_describe_surfaces_named_modifiers_effects_and_grants() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	var rain: Dictionary = items.named_artifact("blade-rain-calling-sword", 1)
	var d_rain: String = items.describe(rain)
	assert_true(d_rain.begins_with("Rain-Calling Flying Sword (Hoán Vũ Phi Kiếm) [Thượng phẩm Pháp bảo] ATK "),
		"preserves exact prefix: %s" % d_rain)
	assert_true(d_rain.contains("+18% attack (Sword)"), "includes scoped modifier: %s" % d_rain)
	assert_true(d_rain.contains("Art: Sword Rain Descends"), "includes granted art name: %s" % d_rain)

	var ring: Dictionary = items.named_artifact("blade-unbroken-edge-ring", 2)
	var d_ring: String = items.describe(ring)
	assert_true(d_ring.contains("Effect: Lingering Afterimage"), "includes effect name: %s" % d_ring)
	assert_true(d_ring.contains("Reserve: Unbroken Edge Aura"), "includes reserve art name: %s" % d_ring)
	assert_false(d_ring.contains(" — "), "artifact describe avoids em-dash so market parser keeps bracket format")


func test_non_artifact_item_kinds_build_clean_json_safe_cards() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77

	var samples: Array = [
		items.cong_phap(rng, 2, ["kim"]),
		items.diagram_manual("luong_nghi"),
		items.pill("tu_khi_dan", 2, 3),
		items.herb("ngung_khi_thao", 12.5),
		items.treasure("linh_can_qua"),
		items.talisman("hoa_cau", 4),
		items.material("huyen_thiet", 5),
	]
	for it in samples:
		var card: Dictionary = ItemCard.build(gd, it, {
			"known": true,
			"value": items.value_of(it),
			"icon": GameQuery.item_icon(it),
			"art_icon_fn": Callable(GameQuery, "art_icon"),
		})
		assert_eq(str(card.kind), str(it.kind))
		assert_true(str(card.header.name) != "", "%s header name" % str(it.kind))
		assert_true(card.header.has("icon"), "%s header carries icon key" % str(it.kind))
		assert_true(card.header.has("hero_stats") and Array(card.header.hero_stats).size() >= 1, "%s carries hero_stats" % str(it.kind))
		assert_true(card.has("footer") and str(card.footer.get("left", "")) != "" and str(card.footer.get("right", "")).contains("Linh thạch"),
			"%s carries BG3 footer left/right: %s" % [str(it.kind), str(card.get("footer"))])
		assert_true(int(card.header.rarity) >= 1, "%s rarity >= 1" % str(it.kind))
		assert_true(Array(card.properties).size() >= 2, "%s has properties" % str(it.kind))
		var roundtrip: Variant = JSON.parse_string(JSON.stringify(card))
		assert_true(roundtrip is Dictionary, "%s card is strictly JSON-safe" % str(it.kind))
		if str(it.kind) == "diagram_manual":
			assert_true(_has_flag(card, "Known"), "diagram_manual shows Known flag when ctx.known=true")
			assert_true(Array(card.notes).size() > 0, "diagram_manual carries idea in notes")
			assert_true(str(card.footer.left).contains("Formation Diagram"), "diagram_manual footer.left")
		if str(it.kind) == "cong_phap":
			assert_true(_has_flag(card, "Known"), "cong_phap shows Known flag when ctx.known=true")
			assert_true(Array(card.modifiers).size() > 0, "tier-2 cong_phap has bonus modifiers")
			assert_eq(str(card.header.hero_stats[0].label), "Layers")
			assert_eq(str(card.footer.left), "Technique Manual · Known")
		if str(it.kind) == "pill":
			assert_eq(str(card.header.hero_stats[0].label), "Quality")
			assert_eq(str(card.footer.left), "Qty ×3")
		if str(it.kind) == "herb":
			assert_true(str(_find_prop(card, "Equivalents").get("value", "")).begins_with("E "), "herb equivalents formatted")
			assert_eq(str(card.header.hero_stats[0].label), "Equiv.")
		if str(it.kind) == "talisman":
			assert_true(str(_find_prop(card, "Usage").get("value", "")).contains("Auto-triggers"), "talisman usage property")


func test_game_query_character_inventory_and_market_items_include_cards_and_stay_pure() -> void:
	var ctx: Dictionary = _mini_session()
	var s: GameSession = ctx.session
	var loc_id: String = str(ctx.loc_id)

	# Give player two set pieces (equip both) + an unequipped rolled weapon to compare + stock market
	var p1: Dictionary = s.items.named_artifact("bt-jade-vessel", 1)
	p1["owner_id"] = s.player.id
	var id1: String = s.db.add("items", p1)

	var p2: Dictionary = s.items.named_artifact("bt-pavilion-frost-seal", 1)
	p2["owner_id"] = s.player.id
	var id2: String = s.db.add("items", p2)

	var spare: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa", "phi_kiem")
	spare["owner_id"] = s.player.id
	var id_spare: String = s.db.add("items", spare)

	s.player.equipped = [id1, id2]
	s.player.nurtured_id = id1
	s.player.nurture_years = 10

	# Stock market once BEFORE purity checks
	s.market.ensure_stock(s.rng, loc_id, s.year, s.player.realm_index, s.player.linh_can)
	assert_true(s.market.stock(loc_id).size() > 0, "precondition: market has stock")

	var state_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	var ch: Dictionary = GameQuery.character(s)
	var inv: Dictionary = GameQuery.inventory(s)
	var mkt: Array = GameQuery.market_items(s, loc_id)

	assert_eq(s.rng.state, rng_before, "GameQuery.character/inventory/market_items draw zero RNG")
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), state_before, "reads leave session state byte-identical")

	# Character.gear has rarity + card with set worn == 2 and nurtured flag
	assert_eq(Array(ch.gear).size(), 2)
	var g_vessel: Dictionary = Array(ch.gear).filter(func(g): return str(g.id) == id1)[0]
	assert_true(g_vessel.has("rarity") and int(g_vessel.rarity) >= 1)
	assert_true(g_vessel.has("card") and g_vessel.card is Dictionary)
	assert_eq(int(g_vessel.card.set.worn), 2, "character gear card reflects 2/3 set worn")
	assert_true(_has_flag(g_vessel.card, "Nurtured (10 years)"), "character gear card reflects nurture")

	# Inventory.items has card with icon (and spare weapon compares against equipped weapon)
	var row_spare: Dictionary = Array(inv.items).filter(func(r): return str(r.id) == id_spare)[0]
	assert_true(row_spare.has("card") and row_spare.card is Dictionary)
	assert_eq(str(row_spare.card.header.get("icon", "")), str(row_spare.icon), "inventory item card carries icon path")
	assert_false(Dictionary(row_spare.card.compare).is_empty(), "unequipped weapon card compares against equipped weapon")

	# Inventory.slots items carry card + icon + text
	var found_slot_card: bool = false
	for sl in Array(inv.slots):
		for sit in Array(sl.items):
			assert_true(sit.has("card") and sit.card is Dictionary, "slot item has card")
			assert_eq(str(sit.card.header.get("icon", "")), str(sit.icon), "slot item card carries icon path")
			assert_true(sit.has("text") and str(sit.text) != "", "slot item has text")
			if str(sit.id) == id1:
				found_slot_card = true
				assert_eq(int(sit.card.set.worn), 2)
	assert_true(found_slot_card, "equipped vessel found in inventory.slots with card")

	# Market items carry price, grade, detail, text, icon, card
	assert_eq(mkt.size(), s.market.stock(loc_id).size())
	for mit in mkt:
		for k in ["id", "name", "kind", "rarity", "qty", "price", "grade", "detail", "text", "icon", "card"]:
			assert_true(mit.has(k), "market item has key %s" % k)
		assert_true(int(mit.price) >= 1, "market item buy price >= 1")
		assert_true(mit.card is Dictionary and not (mit.card as Dictionary).is_empty(), "market item has built card")
		assert_eq(str(mit.card.header.get("icon", "")), str(mit.icon), "market item card carries icon path")

	s.shutdown()


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


# --- ItemCard._root_matches() & 5 new item kinds + is_phu_bao ------------------

func test_item_card_root_matches_rejects_road_only_and_renders_new_kinds() -> void:
	var gd: GameData = game_data()
	var factory := ItemFactory.new(gd)

	# Road-only Metal purity (0 owned Metal root) must NOT match
	var lc_road := LinhCan.new()
	lc_road.elements = {"hoa": 60.0}
	lc_road.road = {"kim": 40.0}
	assert_false(ItemCard._root_matches(lc_road, "kim"), "LinhCan road-only Metal must not match")
	assert_true(ItemCard._root_matches(lc_road, "hoa"), "LinhCan owned Fire matches")

	var dict_road := {"elements": {"hoa": 60.0}, "variants": {}, "road": {"kim": 40.0}}
	assert_false(ItemCard._root_matches(dict_road, "kim"), "Dictionary road-only Metal must not match")
	assert_true(ItemCard._root_matches(dict_road, "hoa"), "Dictionary owned Fire matches")

	# 5 new kinds + is_phu_bao render dedicated properties
	var bp_item := {"kind": "artifact_blueprint", "name": "Test Blueprint", "template": "bt-jade-vessel", "grade": 2, "value": 500}
	var bp_card: Dictionary = ItemCard.build(gd, bp_item, {"known": true})
	assert_true((bp_card["properties"] as Array).any(func(p): return str(p.label) == "Blueprint Grade"), "artifact_blueprint renders Blueprint Grade")
	assert_true((bp_card["flags"] as Array).any(func(f): return str(f.label) == "Known"), "known artifact_blueprint gets Known flag")

	var pat_item := {"kind": "talisman_pattern", "name": "Test Pattern", "template_id": "kim_cuong", "tier_hint": 2, "is_phu_bao_pattern": false, "value": 300}
	var pat_card: Dictionary = ItemCard.build(gd, pat_item, {"known": true})
	assert_true((pat_card["properties"] as Array).any(func(p): return str(p.label) == "Pattern Tier"), "talisman_pattern renders Pattern Tier")
	assert_true((pat_card["flags"] as Array).any(func(f): return str(f.label) == "Known"), "known talisman_pattern gets Known flag")

	var st_item: Dictionary = factory.storage(2)
	var st_card: Dictionary = ItemCard.build(gd, st_item)
	assert_true((st_card["properties"] as Array).any(func(p): return str(p.label) == "Capacity"), "storage renders Capacity")

	var egg_item: Dictionary = factory.beast_egg("crane_raptor", 1)
	var egg_card: Dictionary = ItemCard.build(gd, egg_item)
	assert_true((egg_card["properties"] as Array).any(func(p): return str(p.label) == "Hatch Realm"), "beast_egg renders Hatch Realm")

	var brood_item: Dictionary = factory.insect_brood("thiet_khai", 0)
	var brood_card: Dictionary = ItemCard.build(gd, brood_item)
	assert_true((brood_card["properties"] as Array).any(func(p): return str(p.label) == "Starting Swarm"), "insect_brood renders Starting Swarm")

	var pb_item: Dictionary = factory.phu_bao(2, "hoa_cau", "hoa", 10)
	var pb_card: Dictionary = ItemCard.build(gd, pb_item)
	assert_true((pb_card["properties"] as Array).any(func(p): return str(p.label) == "Charges"), "is_phu_bao renders Charges")
	assert_true((pb_card["properties"] as Array).any(func(p): return str(p.label) == "Sealed Art"), "is_phu_bao renders Sealed Art")


# --- ItemFactory div-by-zero & null pick guards + multi-file cache invalidation ---

func test_item_factory_guards_and_multi_file_cache_invalidation() -> void:
	# b.max == b.min & null pick guards on stripped GameData
	var gd_m: GameData = _unfrozen_clone()
	var cp_f: Dictionary = (gd_m.cong_phap_file() as Dictionary).duplicate(true)
	cp_f["bonus_pool"] = [{"stat": "attack_pct", "min": 5.0, "max": 5.0, "authored_only": false}]
	gd_m.registry.set_file("items_cong_phap", cp_f)
	gd_m.setup(gd_m.registry)
	var fac := ItemFactory.new(gd_m)
	var cp_item: Dictionary = fac.cong_phap(rng(42), 0, ["kim"])
	assert_false(cp_item.is_empty(), "cong_phap handles b.max == b.min")
	assert_false(is_nan(float(cp_item.get("value", 0))), "cong_phap value is not NaN when b.max == b.min")

	# Empty pools return {} / fallback cleanly without crashing
	var gd_empty: GameData = _unfrozen_clone()
	gd_empty.registry.set_file("items_herbs", {"herbs": [], "equivalent": {"s": 0.1, "x_k": 3, "d": 0.45}})
	gd_empty.registry.set_file("items_materials", {"materials": []})
	var art_empty: Dictionary = (gd_empty.artifacts_file() as Dictionary).duplicate(true)
	art_empty["bases"] = []
	art_empty["grades"] = []
	gd_empty.registry.set_file("items_artifacts", art_empty)
	gd_empty.setup(gd_empty.registry)
	var fac_e := ItemFactory.new(gd_empty)
	assert_eq(fac_e.random_herb(rng(1), 1, [1.0, 2.0]), {}, "random_herb returns {} on empty pool")
	assert_eq(fac_e.random_material(rng(1), 1), {}, "random_material returns {} on empty pool")
	assert_eq(fac_e.artifact(rng(1), 0, 0), {}, "artifact returns {} on empty bases")
	assert_eq(fac_e.roll_grade(rng(1), 3), 3, "roll_grade returns clamped fallback on empty grades")

	# Multi-file is_same invalidation for ItemFactory, ItemSets, EquipSlots
	var gd_c: GameData = _unfrozen_clone()
	var fac_c := ItemFactory.new(gd_c)
	var _c0: Dictionary = fac_c._caches()
	var cl_copy: Dictionary = (gd_c.file("combat_library") as Dictionary).duplicate(true)
	cl_copy["arts"] = {}
	gd_c.registry.set_file("combat_library", cl_copy)
	gd_c.setup(gd_c.registry)
	assert_true((fac_c._caches()["common_by_elem"] as Dictionary).is_empty(), "ItemFactory cache invalidates on combat_library replacement")

	var sets_copy: Dictionary = (gd_c.file("items_sets") as Dictionary).duplicate(true)
	sets_copy["sets"] = [{"id": "__remed_set", "name": "Remed Set", "pieces": ["__remed_piece"], "bonuses": []}]
	gd_c.registry.set_file("items_sets", sets_copy)
	gd_c.setup(gd_c.registry)
	assert_eq(ItemSets.set_of(gd_c, "__remed_piece"), "__remed_set", "ItemSets cache invalidates on items_sets replacement")

	var cap_copy: Dictionary = (gd_c.file("dao_do_capabilities") as Dictionary).duplicate(true)
	var caps_arr: Array = (cap_copy["capabilities"] as Array).duplicate(true)
	for i in caps_arr.size():
		if int(caps_arr[i].get("id", -1)) == 2:
			var cd: Dictionary = (caps_arr[i] as Dictionary).duplicate(true)
			var p2: Dictionary = (cd["params"] as Dictionary).duplicate(true)
			p2["slots"] = 99
			cd["params"] = p2
			caps_arr[i] = cd
	cap_copy["capabilities"] = caps_arr
	gd_c.registry.set_file("dao_do_capabilities", cap_copy)
	gd_c.setup(gd_c.registry)
	assert_eq(int(EquipSlots._cfg(gd_c)["cap2_slots"]), 99, "EquipSlots cache invalidates on secondary dao_do_capabilities replacement")


func test_exclude_roles_blocks_nguyen_to_on_rings_and_necklaces() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var fac := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, fac)

	for jewel_base in ["nhan", "ngoc_boi"]:
		var wmap: Dictionary = ref.compute_affix_weights(jewel_base, "hoa", [], 1)
		assert_near(float(wmap.get("nguyen_to", -1.0)), 0.0, 1e-9, "Refinery sets nguyen_to weight to 0.0 on %s" % jewel_base)
		var r_w := rng(701)
		for _i in 20:
			var rolled: Array = fac.roll_weighted_affixes(r_w, jewel_base, "hoa", 4, {"nguyen_to": 999.0})
			for raw_af in rolled:
				assert_true(str((raw_af as Dictionary).get("id", "")) != "nguyen_to", "weighted roll never yields nguyen_to on %s" % jewel_base)
		var r_u := rng(702)
		for _j in 40:
			var art: Dictionary = fac.artifact(r_u, 2, 4, "hoa", jewel_base)
			for raw_af in Array(art.get("affixes", [])):
				assert_true(str((raw_af as Dictionary).get("id", "")) != "nguyen_to", "unweighted roll never yields nguyen_to on %s" % jewel_base)

	var weapon_w: Dictionary = ref.compute_affix_weights("phi_kiem", "hoa", [], 1)
	assert_true(float(weapon_w.get("nguyen_to", 0.0)) > 0.0, "Refinery allows nguyen_to on elemental weapon phi_kiem")
