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
