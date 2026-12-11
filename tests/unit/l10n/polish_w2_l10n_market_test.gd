extends DaoTestSuite
## Wave 2 Lane A3 Regression Suite (`W2-07`, `W2-09`, `W2-10`, `W2-14` + shared Wave 2 `ui.*` keys):
## 1. `query_market.gd` exposes accurate `owned_qty` and `already_learned` across market stalls & auction lots.
## 2. `l10n_config.json` honestly labels deferred `zh_CN` as `"简体中文 (Beta)"`.
## 3. `WikiData` exposes localized Controls & Shortcuts and Stage 1–4 Guides + Glossary Terms in EN & VI.
## 4. Tier-2 overlays (`crafting_talismans`, `combat_effects`, `dao_do_capabilities`, `dao`) carry zero raw engine
##    tokens and 100% Vietnamese capability descriptions.

const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

static var _small_gd: GameData = null
var _orig_ts_locale: String = ""


func before_test() -> void:
	_orig_ts_locale = TranslationServer.get_locale()
	WikiData.clear_cache()


func after_test() -> void:
	WikiData.clear_cache()
	HudReadouts.set_active_loc(null)
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)


static func _gd_small() -> GameData:
	if _small_gd != null:
		return _small_gd
	var base: GameData = TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 12
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_small_gd = gd
	return _small_gd


func _make_loc(locale_code: String) -> Loc:
	var gd := _gd_small()
	var l := Loc.new(
		gd.file("l10n_config"),
		TranslationDomain.new(),
		"res://assets/l10n/ui",
		"res://assets/data/l10n",
		gd
	)
	l.set_locale(locale_code)
	return l


func test_w2_09_zh_cn_labeled_beta_and_shared_po_keys_present() -> void:
	var gd := _gd_small()
	var cfg: Dictionary = gd.file("l10n_config")
	var profiles: Dictionary = Dictionary(cfg.get("locale_profiles", {}))
	var zh_prof: Dictionary = Dictionary(profiles.get("zh_CN", {}))
	assert_eq(str(zh_prof.get("native_name", "")), "简体中文 (Beta)", "zh_CN native_name labeled Beta")

	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")
	var shared_keys := [
		"ui.dao_do.unallocate_node",
		"ui.dao_do.unallocate_hint_pill",
		"ui.dao_do.unallocate_hint_stones",
		"ui.dao_do.unallocate_not_leaf",
		"ui.dao_do.unallocate_confirm",
		"ui.dao_do.refund_pill_btn",
		"ui.dao_do.refund_stones_btn",
		"ui.dao_do.respec_footer_note",
		"ui.succession.spiritual_root",
		"ui.succession.talents",
		"ui.succession.traits_perks",
		"ui.abode.plant_all",
		"ui.fight.decisive_clash_log",
		"ui.fight.belt_pill_triggered",
		"ui.fight.belt_pill_outcome",
		"ui.fight.blood_essence",
		"ui.settings.fight_speed",
		"ui.map.quicksave_ok",
		"ui.map.quickload_blocked_ironman",
		"ui.map.quickload_none",
		"ui.market.already_learned",
		"ui.market.owned_n",
		"ui.wiki.controls_shortcuts",
	]
	for k in shared_keys:
		assert_true(loc_en.has_key(k), "en.po has key %s" % k)
		assert_true(loc_vi.has_key(k), "vi.po has key %s" % k)
	assert_eq(loc_en.t("ui.market.already_learned"), "Already Learned", "EN already_learned")
	assert_eq(loc_vi.t("ui.market.already_learned"), "Đã học", "VI already_learned")
	assert_eq(loc_en.t("ui.market.owned_n", {"p0": 3}), "Owned: 3", "EN owned_n")
	assert_eq(loc_vi.t("ui.market.owned_n", {"p0": 3}), "Đang có: 3", "VI owned_n")


func test_w2_10_query_market_exposes_owned_qty_and_already_learned() -> void:
	var gd := _gd_small()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var player := Character.new()
	player.id = "p_player"
	player.name = "Test Cultivator"
	player.is_player = true
	player.location_id = "pl_city"
	player.linh_thach = 5000
	player.techniques["tech_known"] = {"layer": 1, "mastery": 0.0}
	player.known_diagrams.append({"id": "diag_known", "level": 1})
	player.learn_blueprint_id("bp_known")
	player.learn_talisman_pattern_id("pat_known")

	db.put("places", {
		"id": "pl_city",
		"name": "Test City",
		"kind": "city",
		"market": true,
		"region_id": "r1",
		"on_continent": true,
	})
	db.put("people", player.to_dict())

	# Bag items: 3 pills of tpl_pill_a + 1 known cong_phap in bag
	db.put("items", {
		"id": "bag_pill_1",
		"owner_id": player.id,
		"kind": "pill",
		"template": "truc_co_dan",
		"name": "Trúc Cơ Đan",
		"qty": 2,
		"quality": 5,
	})
	db.put("items", {
		"id": "bag_pill_2",
		"owner_id": player.id,
		"kind": "pill",
		"template": "truc_co_dan",
		"name": "Trúc Cơ Đan",
		"qty": 1,
		"quality": 7,
	})
	db.put("items", {
		"id": "bag_herb_destroyed",
		"owner_id": player.id,
		"kind": "herb",
		"template": "linh_chi",
		"name": "Linh Chi",
		"qty": 5,
		"destroyed_year": 1200,
	})

	var owned_counts: Dictionary = _QueryMarket._owned_counts(db, player)
	assert_eq(
		_QueryMarket._owned_qty_for(owned_counts, {"kind": "pill", "template": "truc_co_dan"}),
		3,
		"Aggregates multi-stack pill owned_qty across qualities"
	)
	assert_eq(
		_QueryMarket._owned_qty_for(owned_counts, {"kind": "herb", "template": "linh_chi"}),
		0,
		"Ignores destroyed bag items"
	)

	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "cong_phap", "tech_id": "tech_known"}),
		"Detects already-learned cong_phap manual"
	)
	assert_false(
		_QueryMarket._is_item_already_learned(player, {"kind": "cong_phap", "tech_id": "tech_new"}),
		"Unlearned cong_phap returns false"
	)
	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "diagram_manual", "diagram_id": "diag_known"}),
		"Detects already-learned formation diagram manual"
	)
	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "artifact_blueprint", "template": "bp_known"}),
		"Detects already-learned artifact blueprint"
	)
	assert_true(
		_QueryMarket._is_item_already_learned(player, {"kind": "talisman_pattern", "template_id": "pat_known"}),
		"Detects already-learned talisman pattern"
	)
	assert_false(
		_QueryMarket._is_item_already_learned(player, {"kind": "talisman_pattern", "template_id": "pat_other"}),
		"Unlearned talisman pattern returns false"
	)

	# Verify auction_view DTOs expose owned_qty & already_learned on lots
	db.put("items", {
		"id": "auc_it_manual",
		"owner_id": "auction:a1",
		"kind": "cong_phap",
		"tech_id": "tech_known",
		"name": "Known Manual",
		"tier": 2,
		"tier_name": "Huyền",
		"tech_kind": "qi",
		"layers": 3,
		"bonuses": {},
	})
	db.put("items", {
		"id": "auc_it_pill",
		"owner_id": "auction:a1",
		"kind": "pill",
		"template": "truc_co_dan",
		"name": "Trúc Cơ Đan",
		"qty": 1,
		"quality": 6,
	})
	db.put(_MarketAuctions.TABLE, {
		"id": "a1",
		"place_id": "pl_city",
		"place_name": "Test City",
		"place_kind": "city",
		"status": "open",
		"announce_season": 0,
		"fire_season": 1,
		"lots": [
			{"lot_id": "lot_1", "item_id": "auc_it_manual", "consignor_id": "house", "source": "house", "reserve": 100, "status": "pending"},
			{"lot_id": "lot_2", "item_id": "auc_it_pill", "consignor_id": "house", "source": "house", "reserve": 150, "status": "pending"},
		],
	})
	var stub := _AuctionStub.new(gd, db, player, items)
	var aview: Dictionary = _QueryMarket.auction_view(stub, "a1")
	var lots: Array = Array(aview.get("lots", []))
	assert_eq(lots.size(), 2, "auction_view returns 2 lots")
	var l0: Dictionary = lots[0] as Dictionary
	var l1: Dictionary = lots[1] as Dictionary
	assert_true(bool(l0.get("already_learned", false)), "auction lot 0 exposes already_learned=true")
	assert_eq(int(l0.get("owned_qty", -1)), 0, "auction lot 0 exposes owned_qty=0")
	assert_false(bool(l1.get("already_learned", true)), "auction lot 1 exposes already_learned=false")
	assert_eq(int(l1.get("owned_qty", 0)), 3, "auction lot 1 exposes owned_qty=3")


func test_w2_14_wiki_controls_and_stage1_4_entries_en_and_vi() -> void:
	var gd := _gd_small()
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	var expected_guides := [
		"controls_shortcuts",
		"combat_belt_pills",
		"dao_do_respec",
		"alchemy_spirit_fields",
		"closed_door_stepper",
		"cultivator_aging",
	]
	var expected_terms := [
		"combat_belt_pills",
		"tay_mach",
		"linh_dien",
		"closed_door_stepper",
		"cultivator_aging",
	]

	for gid in expected_guides:
		var en_v: Dictionary = WikiData.view(gd, "wiki:" + gid, loc_en)
		var vi_v: Dictionary = WikiData.view(gd, "wiki:" + gid, loc_vi)
		assert_false(bool(en_v.get("unknown", false)), "EN wiki:%s exists" % gid)
		assert_false(bool(vi_v.get("unknown", false)), "VI wiki:%s exists" % gid)
		assert_false(str(en_v.get("title", "")).is_empty(), "EN wiki:%s has title" % gid)
		assert_false(str(vi_v.get("title", "")).is_empty(), "VI wiki:%s has title" % gid)
		assert_true(str(en_v.get("title", "")) != str(vi_v.get("title", "")), "wiki:%s localized between EN & VI" % gid)
		assert_false(Array(en_v.get("body", [])).is_empty(), "EN wiki:%s has body" % gid)
		assert_false(Array(vi_v.get("body", [])).is_empty(), "VI wiki:%s has body" % gid)

	for tid in expected_terms:
		var en_t: Dictionary = WikiData.view(gd, "term:" + tid, loc_en)
		var vi_t: Dictionary = WikiData.view(gd, "term:" + tid, loc_vi)
		assert_false(bool(en_t.get("unknown", false)), "EN term:%s exists" % tid)
		assert_false(bool(vi_t.get("unknown", false)), "VI term:%s exists" % tid)
		assert_true(str(en_t.get("title", "")) != str(vi_t.get("title", "")), "term:%s localized between EN & VI" % tid)

	var en_cats: Array = WikiData.categories(gd, loc_en)
	var guides_entries: Array = []
	for cat in en_cats:
		if cat is Dictionary and str((cat as Dictionary).get("id", "")) == "guides":
			guides_entries = Array((cat as Dictionary).get("entries", []))
			break
	assert_false(guides_entries.is_empty(), "Guides category present")
	assert_eq(str((guides_entries[0] as Dictionary).get("key", "")), "wiki:controls_shortcuts", "Controls guide listed first")


func test_w2_07_overlays_scrubbed_of_raw_tokens_and_english_vi_leaks() -> void:
	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	var banned_tokens := [
		"c_trig",
		"cooldown_min",
		"x_soul",
		"damage_more",
		"ward_more",
		"flee_score",
		"travel_speed_pct",
		"W4_shield",
		"W4_tal",
		"foe_pressed",
		"dampen_taken",
		"flood_sec",
	]

	for dom in ["crafting_talismans", "combat_effects", "dao"]:
		for l_obj in [loc_en, loc_vi]:
			var doc: Dictionary = l_obj.load_overlay_document(dom)
			var recs: Dictionary = Dictionary(doc.get("records", {}))
			assert_false(recs.is_empty(), "%s overlay loaded" % dom)
			var serialized: String = JSON.stringify(recs)
			for tok in banned_tokens:
				assert_false(
					serialized.contains(tok),
					"%s (%s) must not contain raw token '%s'" % [dom, l_obj.active_locale(), tok]
				)

	# All 25 vi/dao_do_capabilities descriptions must be Vietnamese (non-identical to EN)
	var en_caps: Dictionary = Dictionary(loc_en.load_overlay_document("dao_do_capabilities").get("records", {}))
	var vi_caps: Dictionary = Dictionary(loc_vi.load_overlay_document("dao_do_capabilities").get("records", {}))
	assert_eq(vi_caps.size(), 25, "vi/dao_do_capabilities has 25 records")
	for cid in vi_caps.keys():
		var vi_desc: String = str(Dictionary(vi_caps[cid]).get("desc", ""))
		var en_desc: String = str(Dictionary(en_caps.get(cid, {})).get("desc", ""))
		assert_false(vi_desc.is_empty(), "vi capability %s desc non-empty" % str(cid))
		assert_true(vi_desc != en_desc, "vi capability %s translated from EN" % str(cid))


class _AuctionStub extends RefCounted:
	var gd: GameData
	var db: WorldDB
	var player: Character
	var items: ItemFactory
	var market: Object = null
	var _read_cache: Dictionary = {}

	func _init(p_gd: GameData, p_db: WorldDB, p_player: Character, p_items: ItemFactory) -> void:
		gd = p_gd
		db = p_db
		player = p_player
		items = p_items

	func season_index() -> int:
		return 1

	func has_pending_event() -> bool:
		return false

	func has_pending_mercy() -> bool:
		return false

	func cache_get(key: String, default_value: Variant = null) -> Variant:
		return _read_cache.get(key, default_value)

	func cache_put(key: String, value: Variant) -> void:
		_read_cache[key] = value

	func state_revision() -> int:
		return 0
