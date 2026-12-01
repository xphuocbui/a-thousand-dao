extends DaoTestSuite
## M2 Guidance Layer Story 004 (`m2-gd-004`) — AC-1 & AC-2:
## Canonical 13-key alert schema, F1 deterministic sort & Z1a folding (`AC-GL-12`, `AC-GL-29`),
## modern cross-system migrations (`#20`, `#19`, `#11`, `#22`, `#7`, `#21`, `#39`, `#47`, `#16`/`#18`, `#26`;
## `AC-GL-17..20`), 20-year `autoplay.gd` smoke, and extended `StateSnapshot.take()/diff(..., mode)` (`AC-GL-21`).

const _Autoplay := preload("res://tools/balance/autoplay.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

const CANONICAL_ALERT_KEYS := [
	"id", "kind", "group", "severity", "title_key", "body_key", "params",
	"icon_key", "target_window", "target_subject", "snoozable", "escalate_seasons", "cli_command",
]
const COMPAT_ALERT_KEYS := ["text", "command", "action"]
const CANONICAL_DIFF_KEYS := ["key", "from", "to", "delta", "label_key", "params", "tone", "text"]

static var _gd_light: GameData
static var _base_saves: Dictionary = {}


static func _light_gd() -> GameData:
	if _gd_light == null:
		_gd_light = GameData.load_from("res://assets/data")
		_gd_light.world_gen().people.world_cultivators = 80
		_gd_light.world_gen().people.world_cultivators_min = 0
		var rk: Dictionary = _gd_light.file("combat_rankings")
		rk["enabled"] = false
	return _gd_light


func _session(seed_v: int = 4401, origin: String = "gia_toc") -> GameSession:
	var gd := _light_gd()
	var key: String = "%d:%s" % [seed_v, origin]
	if not _base_saves.has(key):
		var llm0 := LlmService.new(gd)
		llm0.enabled = false
		var s0 := GameSession.new(gd, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.new_game(seed_v, {"mode": "roll", "name": "Chỉ Dẫn B3", "gender": "male", "origin": origin})
		s0.pending_event = {}
		_base_saves[key] = JSON.stringify(s0.to_dict(), "", false, true)
		s0.shutdown()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(JSON.parse_string(str(_base_saves[key])))
	assert_true(bool(lr.ok), "cached fixture load succeeds")
	s.pending_event = {}
	return s


func _assert_canonical_alert_shape(entries: Array, context: String) -> void:
	for i in entries.size():
		var a: Dictionary = entries[i] as Dictionary
		for k in CANONICAL_ALERT_KEYS:
			assert_true(a.has(k), "%s[%d] (%s) missing canonical key '%s'" % [context, i, str(a.get("id", "?")), k])
		for ck in COMPAT_ALERT_KEYS:
			assert_true(a.has(ck), "%s[%d] (%s) missing compat key '%s'" % [context, i, str(a.get("id", "?")), ck])
		assert_eq(str(a.command), str(a.cli_command), "%s[%d] command == cli_command" % [context, i])
		assert_true(a.params is Dictionary, "%s[%d] params is Dictionary" % [context, i])
		if str(a.group) == "blocking":
			assert_false(bool(a.snoozable), "%s[%d] blocking alert must not be snoozable" % [context, i])


func _find_alert(list: Array, id: String) -> Dictionary:
	for a in list:
		if str((a as Dictionary).get("id", "")) == id:
			return a as Dictionary
	return {}


# --- AC-1: Canonical 13-key alert schema & F1 deterministic sort + Z1a folding ---

func test_ac1_canonical_13_key_alert_schema_and_f1_deterministic_sort() -> void:
	var s := _session(4401, "tan_tu")
	var c: Character = s.player
	c.vitality = 0.25
	c.tree_points = 2
	c.linh_thach = 0
	s.pending_event = {
		"id": "ev_sort_check",
		"title": "Biến cố",
		"text": "",
		"choices": [{"label": "A", "check": {"type": "none"}, "always": [], "success": {"text": "", "effects": []}, "failure": {"text": "", "effects": []}}],
	}

	var before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state
	var list: Array = Advisor.alerts(s)
	var goals_list: Array = Advisor.goals(s)
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before, "alerts() is strictly read-only")
	assert_eq(s.rng.state, rng_before, "alerts() consumes 0 session.rng draws")
	assert_eq(list.size(), goals_list.size(), "goals() matches alerts()")
	assert_true(list.size() >= 4, "emitted blocking + warning + opportunity alerts")
	_assert_canonical_alert_shape(list, "Advisor.alerts")
	_assert_canonical_alert_shape(goals_list, "Advisor.goals")

	# Verify exact F1 monotonic sort: (G(group), S(severity)).
	for i in range(1, list.size()):
		var prev: Dictionary = list[i - 1]
		var cur: Dictionary = list[i]
		var gp: int = int(Advisor.GROUP_ORDER[str(prev.group)])
		var gc: int = int(Advisor.GROUP_ORDER[str(cur.group)])
		var sp: int = int(Advisor.SEVERITY_ORDER[str(prev.severity)])
		var sc: int = int(Advisor.SEVERITY_ORDER[str(cur.severity)])
		assert_true(gp < gc or (gp == gc and sp <= sc),
			"F1 sort order preserved at %d: (%s,%s) before (%s,%s)" % [i, prev.group, prev.severity, cur.group, cur.severity])
	assert_eq(str(list[0].id), "event", "blocking event sorts first")
	s.shutdown()


func test_ac1_f1_z1a_folding_arithmetic_including_slot_cap_zero() -> void:
	var mk := func(n_b: int, n_n: int) -> Array:
		var arr: Array = []
		for i in n_b:
			arr.append({"id": "b_%d" % i, "group": "blocking", "severity": "urgent", "snoozable": false})
		for j in n_n:
			arr.append({"id": "n_%d" % j, "group": "warning", "severity": "warn", "snoozable": true})
		return arr

	# Case (a): slot_cap = 8, |B| = 1, |N| = 9
	var fa: Dictionary = Advisor.fold_z1a_alerts(mk.call(1, 9), 8)
	assert_eq(int(fa.shown_B), 1)
	assert_eq(int(fa.N_b), 0)
	assert_eq(int(fa.rem), 7)
	assert_eq(int(fa.shown_N), 6)
	assert_eq(int(fa.N_nb), 3)
	assert_eq(str(fa.blocking_chip), "")
	assert_eq(str(fa.non_blocking_chip), "+3")

	# Case (b): slot_cap = 4, |B| = 5, |N| = 3
	var fb: Dictionary = Advisor.fold_z1a_alerts(mk.call(5, 3), 4)
	assert_eq(int(fb.shown_B), 3)
	assert_eq(int(fb.N_b), 2)
	assert_eq(int(fb.rem), 0)
	assert_eq(int(fb.shown_N), 0)
	assert_eq(int(fb.N_nb), 3)
	assert_eq(str(fb.blocking_chip), "+2 !")
	assert_eq(str(fb.non_blocking_chip), "+3")

	# Case (c): slot_cap = 0, |B| = 2, |N| = 3 (blocking never dropped!)
	var fc: Dictionary = Advisor.fold_z1a_alerts(mk.call(2, 3), 0)
	assert_eq(int(fc.shown_B), 0)
	assert_eq(int(fc.N_b), 2)
	assert_eq(int(fc.rem), 0)
	assert_eq(int(fc.shown_N), 0)
	assert_eq(int(fc.N_nb), 3)
	assert_eq(str(fc.blocking_chip), "+2 !")
	assert_eq(str(fc.non_blocking_chip), "+3")

	# Empty Z1a boundary
	var fe: Dictionary = Advisor.fold_z1a_alerts([], 8)
	assert_eq(int(fe.shown_B), 0)
	assert_eq(int(fe.shown_N), 0)
	assert_eq(int(fe.N_b), 0)
	assert_eq(int(fe.N_nb), 0)


# --- AC-1: Modern System Migrations (#20, #19, #11, #22, #7, #21, #39, #47, #16/#18, #26) ---

func test_ac1_market_migration_bans_t1_breakthrough_scans_adds_auctions_claim_box_and_regional_price() -> void:
	var s := _session(4402, "tan_tu")
	var c: Character = s.player
	var markets: Array = s.db.find("places", func(pl): return bool(pl.get("market", false)))
	assert_true(markets.size() >= 2, "world has at least 2 market places")
	var m0: Dictionary = markets[0]
	var m1: Dictionary = markets[1]
	c.location_id = str(m0.id)
	c.linh_thach = 50000

	# Put synthetic breakthrough pill + breakthrough main herb on Tier-1 market shelf.
	var bt_tag: String = str(s.gd.realm(1).entry_requirement.item_tag)
	var bt_recipe: Dictionary = Advisor.recipe_for_tag(s.gd, bt_tag)
	var bt_pill: Dictionary = s.items.pill(str(bt_recipe.id), 1, 1)
	bt_pill["owner_id"] = Market.owner_of(str(m0.id))
	s.db.add("items", bt_pill)
	var bt_main_ing: Dictionary = bt_recipe.ingredients[0]
	var bt_herb: Dictionary = s.items.herb(str(bt_main_ing.herb), 50.0)
	bt_herb["owner_id"] = Market.owner_of(str(m0.id))
	s.db.add("items", bt_herb)

	# Verify Advisor NEVER suggests buying breakthrough pills or breakthrough main herbs from Tier-1 shelves.
	var bt_alert: Dictionary = _find_alert(Advisor.alerts(s), "breakthrough")
	assert_false(str(bt_alert.get("text", "")).contains("or buy one here"), "no banned Tier-1 breakthrough pill scan")
	assert_false(str(bt_alert.get("command", "")).begins_with("buy "), "no Tier-1 buy command for breakthrough main herb")
	var st_bt: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), bt_main_ing, bt_recipe, {})
	assert_false(str(st_bt.get("command", "")).begins_with("buy "), "ingredient_status with breakthrough recipe skips Tier-1 buy scan")

	# Announced auction (T-2), Open auction, and Claim Box item.
	var now_s: int = s.season_index()
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_soon_test",
		"place_id": str(m0.id),
		"status": "announced",
		"fire_season": now_s + 2,
		"lots": [],
	})
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_open_test",
		"place_id": str(m1.id),
		"status": "open",
		"fire_season": now_s,
		"lots": [],
	})
	var won_item: Dictionary = s.items.material("huyen_thiet", 1)
	won_item["owner_id"] = _MarketAuctions.claim_owner(str(m0.id), c.id)
	s.db.add("items", won_item)

	var al: Array = Advisor.alerts(s)
	_assert_canonical_alert_shape(al, "market alerts")
	var a_soon: Dictionary = _find_alert(al, "auction_soon:" + str(m0.id))
	var a_open: Dictionary = _find_alert(al, "auction_open:" + str(m1.id))
	var a_claim: Dictionary = _find_alert(al, "claim_box:" + str(m0.id))
	assert_false(a_soon.is_empty(), "emits auction_soon:<place>")
	assert_eq(str(a_soon.target_window), "market")
	assert_false(a_open.is_empty(), "emits auction_open:<place>")
	assert_eq(str(a_open.target_window), "market")
	assert_false(a_claim.is_empty(), "emits claim_box:<place>")
	assert_eq(str(a_claim.target_window), "market")

	# Regional market_price_estimate(s, herb_id, place_id) reflects distinct regional p_loc.
	var r0: String = str(m0.get("region_id", ""))
	var r1: String = str(m1.get("region_id", ""))
	# Pick two markets in distinct regions (or set distinct regional prices on their economy records).
	for pm in markets:
		if str(pm.get("region_id", "")) != "" and str(pm.get("region_id", "")) != r0:
			m1 = pm
			r1 = str(pm.get("region_id", ""))
			break
	if r0 != "" and r1 != "" and r0 != r1:
		var econ0: Dictionary = s.db.get_record(WorldEconomy.TABLE, r0)
		var econ1: Dictionary = s.db.get_record(WorldEconomy.TABLE, r1)
		if not econ0.is_empty() and not econ1.is_empty():
			if econ0.has("price") and econ1.has("price"):
				for gk in (econ0.price as Dictionary).keys():
					(econ0.price as Dictionary)[gk] = 0.65
					(econ1.price as Dictionary)[gk] = 1.85
				s.db.put(WorldEconomy.TABLE, econ0)
				s.db.put(WorldEconomy.TABLE, econ1)
				var p0: int = Advisor.market_price_estimate(s, "ngung_khi_thao", str(m0.id))
				var p1: int = Advisor.market_price_estimate(s, "ngung_khi_thao", str(m1.id))
				assert_true(p0 != p1, "regional market_price_estimate returns distinct prices (%d vs %d)" % [p0, p1])
	s.shutdown()


func test_ac1_spirit_beasts_and_insects_v2_migration() -> void:
	# Static scan: zero retired v1 feed_cost references in advisor.gd.
	var adv_src: String = FileAccess.get_file_as_string("res://src/gameplay/session/advisor.gd")
	for line in adv_src.split("\n"):
		var code: String = line.split("#")[0]
		assert_false(code.contains("feed_cost("), "advisor.gd must never call retired v1 feed_cost()")

	var s := _session(4403, "tan_tu")
	var c: Character = s.player
	var cfg_b: Dictionary = s.beasts.config()
	var max_st: int = int(cfg_b.get("max_stage", 3))
	# Beast 1: injured, cross-realm (+1 above owner's realm 1 -> realm 2) with loyalty 50 (< 60 threshold!).
	c.realm_index = 1
	var b1_id: String = s.db.add("people", {
		"name": "Hắc Phong Lang",
		"is_beast": true,
		"alive": true,
		"owner_id": c.id,
		"realm_index": c.realm_index + 1,
		"stage": max_st,
		"loyalty": 50,
		"injured_seasons": 2,
		"is_natal": true,
		"active_in_combat": true,
		"tags": ["wolf"],
	})
	# Beast 2: peak-stage same-realm ready to advance when owner is realm 1.
	var b2_id: String = s.db.add("people", {
		"name": "Băng Lân Ưng",
		"is_beast": true,
		"alive": true,
		"owner_id": c.id,
		"realm_index": 0,
		"stage": max_st,
		"loyalty": 80,
		"injured_seasons": 0,
		"is_natal": false,
		"active_in_combat": true,
		"tags": ["bird"],
	})
	c.beasts = [b1_id, b2_id]

	# Colony: overloaded + ready to evolve (count >= evolve_min_count[0]).
	var ccfg: Dictionary = s.colonies.config()
	var sp_raw: Variant = ccfg.get("species", {})
	var sp_id: String = "kim_giap_trung"
	if sp_raw is Dictionary and not (sp_raw as Dictionary).is_empty():
		sp_id = str((sp_raw as Dictionary).keys()[0])
	elif sp_raw is Array and not (sp_raw as Array).is_empty():
		var first_sp: Variant = (sp_raw as Array)[0]
		sp_id = str((first_sp as Dictionary).get("id", "kim_giap_trung")) if first_sp is Dictionary else str(first_sp)
	var min_ev: int = int(Array(ccfg.get("evolve_min_count", [100]))[0])
	c.insect_colonies = [{
		"id": "col_test_1",
		"species_id": sp_id,
		"tier": 0,
		"count": maxi(min_ev + 50, 5000),
		"deploy_count": 5000,
		"mode": "maintain",
		"prepaid_feed_lt": 9999,
	}]

	var al: Array = Advisor.alerts(s)
	_assert_canonical_alert_shape(al, "companion alerts")
	var a_ov: Dictionary = _find_alert(al, "swarm_overload")
	var a_inj: Dictionary = _find_alert(al, "beast_injured:" + b1_id)
	var a_unf: Dictionary = _find_alert(al, "beast_unfed:" + b1_id)
	var a_adv: Dictionary = _find_alert(al, "beast_advance:" + b2_id)
	var a_evo: Dictionary = _find_alert(al, "colony_evolve:col_test_1")
	assert_false(a_ov.is_empty(), "emits swarm_overload")
	assert_eq(str(a_ov.target_window), "beasts")
	assert_false(a_inj.is_empty(), "emits beast_injured:<id>")
	assert_false(a_unf.is_empty(), "emits beast_unfed:<id> for +1 beast loyalty 50 < 60")
	assert_false(a_adv.is_empty(), "emits beast_advance:<id> for peak-stage beast")
	assert_false(a_evo.is_empty(), "emits colony_evolve:<id>")
	s.shutdown()


func test_ac1_edges_tribulation_stats_ac_cs_50_and_combat_zero_qi_ehp() -> void:
	var s := _session(4404, "gia_toc")
	var c: Character = s.player
	c.realm_index = 0
	c.level = Ladder.band(s.gd, 0)[1]
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = CultivationRules.level_requirement(c, s.gd)
	s.edge = true
	s.co_duyen_used = {}
	c.grant_capability(23)
	var tag: String = str(s.gd.realm(1).entry_requirement.item_tag)
	var bt_rec: Dictionary = Advisor.recipe_for_tag(s.gd, tag)
	s.alchemy.add_pills(c, str(bt_rec.id), 1, 1)
	var tal_pc: Dictionary = s.items.talisman("pha_canh", 1)
	tal_pc["owner_id"] = c.id
	s.db.add("items", tal_pc)

	# #11: breakthrough_odds({use_talisman: false, burn_life: true}) + co_duyen_nudge
	var bo_with: Dictionary = Advisor.breakthrough_odds(s, {"use_talisman": true, "burn_life": false})
	var bo_opt: Dictionary = Advisor.breakthrough_odds(s, {"use_talisman": false, "burn_life": true})
	assert_true(bool(bo_with.talisman_applied), "default uses Pha Canh Phu")
	assert_false(bool(bo_opt.talisman_applied), "use_talisman: false opts out of Pha Canh Phu")
	assert_true(float(bo_opt.age_cost_years) > 0.0, "burn_life previews Cap #23 age_cost_years")
	assert_true(bool(bo_opt.burn_life_available), "Cap #23 burn_life retry available")
	assert_true(float(bo_opt.combined_chance) >= float(bo_opt.chance), "burn_life combined chance >= single roll")
	assert_false(_find_alert(Advisor.alerts(s), "co_duyen_nudge").is_empty(), "bottleneck protagonist emits co_duyen_nudge")

	# #7 AC-CS-50: pill_preview toxicity cut + dan_doc_no_penalty + talent refusal + strict > 20.0 pre_ns_tam_ma
	var tu_khi: Dictionary = s.items.pill("tu_khi_dan", 1, 1)
	tu_khi["owner_id"] = c.id
	var tu_khi_id: String = s.db.add("items", tu_khi)
	c.dan_doc = 40.0
	var pp_tox: Dictionary = Advisor.pill_preview(s, tu_khi_id)
	assert_true(bool(pp_tox.toxicity_warn), "dan_doc=40 warns pill_toxicity_cut")
	assert_eq(str(pp_tox.warning_id), "pill_toxicity_cut")
	assert_true(float(pp_tox.toxicity_cut_pct) > 0.0)
	# Grant dan_doc_no_penalty via a temporary stat-sheet flag test using equipped artifact mod.
	var no_pen_art: Dictionary = s.items.artifact(s.rng, 0, 1)
	no_pen_art["owner_id"] = c.id
	no_pen_art["affixes"] = [{"stat": "dan_doc_no_penalty", "value": 1.0}]
	var np_id: String = s.db.add("items", no_pen_art)
	c.equipped.append(np_id)
	var pp_no_pen: Dictionary = Advisor.pill_preview(s, tu_khi_id)
	assert_false(bool(pp_no_pen.toxicity_warn), "dan_doc_no_penalty suppresses pill_toxicity_cut")
	assert_near(float(pp_no_pen.toxicity_cut_pct), 0.0, 1e-6)
	assert_true(_find_alert(Advisor.alerts(s), "dan_doc").is_empty(), "dan_doc_no_penalty suppresses dan_doc alert")
	c.equipped.erase(np_id)
	s.db.remove("items", np_id)

	# Talent pill refusal: base 100 vs max_uses spent
	var stat_recipe_id: String = ""
	var stat_key: String = ""
	var stat_max_uses: int = 1
	for r in s.gd.recipes():
		if str(r.effect.get("type", "")) == "stat":
			stat_recipe_id = str(r.id)
			stat_key = str(r.effect.get("stat", ""))
			stat_max_uses = maxi(1, int(r.effect.get("max_uses", 1)))
			break
	if stat_recipe_id != "":
		var tp: Dictionary = s.items.pill(stat_recipe_id, 1, 1)
		tp["owner_id"] = c.id
		var tp_id: String = s.db.add("items", tp)
		c.thien_phu[stat_key] = 100
		c.pill_uses[stat_recipe_id] = 0
		var ref_cap: Dictionary = Advisor.pill_preview(s, tp_id)
		assert_true(bool(ref_cap.refused), "refuses talent pill at base 100")
		assert_eq(str(ref_cap.refuse_reason), "base_talent_at_cap")
		assert_true(str(ref_cap.text).contains("100"))
		c.thien_phu[stat_key] = 50
		c.pill_uses[stat_recipe_id] = stat_max_uses
		var ref_uses: Dictionary = Advisor.pill_preview(s, tp_id)
		assert_true(bool(ref_uses.refused), "refuses talent pill when max_uses spent")
		assert_eq(str(ref_uses.refuse_reason), "max_uses_spent")
		assert_true(str(ref_uses.text).contains("Max uses"))

	# Core Formation (r == 2) pre_ns_tam_ma strict > 20.0 check (AC-CS-50: 9 + 12 = 21 warns; 8 + 12 = 20 silent)
	c.realm_index = 2
	var res_art: Dictionary = s.items.artifact(s.rng, 0, 1)
	res_art["owner_id"] = c.id
	res_art["affixes"] = [{"stat": "tam_ma_resist_pct", "value": 20.0}]
	var res_id: String = s.db.add("items", res_art)
	c.equipped.append(res_id)
	c.tam_ma = 8.0
	assert_true(_find_alert(Advisor.alerts(s), "pre_ns_tam_ma").is_empty(), "tam_ma=8 + 12 == 20.0 does NOT warn (strict >)")
	c.tam_ma = 9.0
	assert_false(_find_alert(Advisor.alerts(s), "pre_ns_tam_ma").is_empty(), "tam_ma=9 + 12 == 21.0 > 20.0 warns pre_ns_tam_ma")
	c.equipped.erase(res_id)
	s.db.remove("items", res_id)

	# #22 Heavenly Tribulation: realm 3 triggers tribulation_ready (no wave draw leak) + tribulation_escape_art
	c.realm_index = 3
	s.tribulation_enabled = true
	var tk_al: Array = Advisor.alerts(s)
	var tk_ready: Dictionary = _find_alert(tk_al, "tribulation_ready")
	assert_false(tk_ready.is_empty(), "emits tribulation_ready at Nascent Soul gate")
	assert_true(int(tk_ready.params.get("wave_count", 0)) >= 1)
	assert_true(bool(tk_ready.params.get("no_heal", false)))
	assert_false(tk_ready.params.has("waves"), "never discloses drawn wave bosses (AC-TK-80)")

	# Find an escape art in combat_library and slot a technique containing it (or test via TribulationRules.has_escape_art)
	var esc_tech_id: String = ""
	var tech_file: Dictionary = s.gd.file("techniques") if s.gd.registry.has_file("techniques") else {}
	for td in Array(tech_file.get("techniques", [])):
		if td is Dictionary:
			for a_ref in Array((td as Dictionary).get("arts", [])):
				var aid: String = str(a_ref.get("id", a_ref.get("lib", ""))) if a_ref is Dictionary else str(a_ref)
				var lib_a: Dictionary = Dictionary(s.gd.file("combat_library").get("arts", {})).get(aid, {})
				if float(lib_a.get("escape", 0.0)) > 0.0:
					esc_tech_id = str((td as Dictionary).get("id", ""))
					break
			if esc_tech_id != "":
				break
	if esc_tech_id != "":
		c.cong_phap_known.append({"id": esc_tech_id, "layer": 1, "mastery": 100.0})
		c.cong_phap_slots["aux"] = [esc_tech_id]
		assert_false(_find_alert(Advisor.alerts(s), "tribulation_escape_art").is_empty(), "slotted escape art emits tribulation_escape_art")

	# #21 AC-CB-71: combat_rules.json:advisor_min_ehp_ratio == 1.25; ward-only 1.03x warns vs body cultivator ~3.3x silent
	assert_near(float(s.gd.combat().get("advisor_min_ehp_ratio", 0.0)), 1.25, 1e-6, "combat_rules.json defines advisor_min_ehp_ratio = 1.25")
	var prof_ward := FighterProfile.new()
	prof_ward.realm = 0
	prof_ward.n_body = 1.088
	prof_ward.n_qi = 1.0
	prof_ward.stage_mult = 1.0
	prof_ward.block = 15.0
	prof_ward.body_shield = 0.0
	var ehp_ward: Dictionary = Advisor.zero_qi_phys_ehp_for_profile(prof_ward, s.gd)
	assert_true(bool(ehp_ward.ok) and bool(ehp_ward.warn), "ward-only profile (~1.03x) warns")
	assert_near(float(ehp_ward.ratio), 1.0266, 0.02, "FX-T zero-qi eHP ratio ~1.03x")

	var prof_body := FighterProfile.new()
	prof_body.realm = 0
	prof_body.n_body = 1.2
	prof_body.n_qi = 1.0
	prof_body.stage_mult = 1.0
	prof_body.block = 88.3
	prof_body.body_shield = 0.90
	prof_body.resist = {"phys": 36.1}
	var ehp_body: Dictionary = Advisor.zero_qi_phys_ehp_for_profile(prof_body, s.gd)
	assert_true(bool(ehp_body.ok) and not bool(ehp_body.warn), "body-cultivator profile (>= 3.2x) does NOT warn")
	assert_true(float(ehp_body.ratio) >= 3.0, "body-cultivator ratio well above 1.25x (got %.2f)" % float(ehp_body.ratio))
	s.shutdown()


func test_ac1_the_way_cave_abode_refining_and_sects_migrations() -> void:
	var s := _session(4405, "tan_tu")
	var c: Character = s.player

	# #39 The Way: safe no-op when absent; curved marginal gain & dead-end preview when given a node_def.
	var empty_dao: Dictionary = Advisor.dao_node_preview(s, {})
	assert_false(bool(empty_dao.ok), "empty #39 node_def is a clean no-op")
	var curved_dao: Dictionary = Advisor.dao_node_preview(s, {
		"id": "dao_test_curve",
		"mods": [{"stat": "herb_growth_pct", "value": 10.0}],
		"effects": [],
	})
	assert_true(bool(curved_dao.ok))
	assert_true(float((curved_dao.marginal_gains[0] as Dictionary).marginal) < 10.0, "curved marginal gain < raw value")
	var dead_dao: Dictionary = Advisor.dao_node_preview(s, {
		"id": "dao_test_dead",
		"tier": "minor",
		"mods": [],
		"effects": ["Duplicate Spark"],
		"held_effects": ["Duplicate Spark"],
	})
	assert_true(bool(dead_dao.dead_end), "duplicate shared minor Effect with no stat line flagged dead_end")
	assert_eq(str(dead_dao.warning_id), "dao_node_dead_end")

	# #47 Cave Abode: Grade-2 unpaid escalates (2) with drop wording; Grade-1 unpaid with 0 works does NOT drop or escalate.
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	if not home_p.has("qi"):
		home_p["qi"] = {}
	home_p.qi["abode"] = {"owner": c.id, "grade": 2, "unpaid": 2, "pending": 0, "order": [], "dormant": []}
	s.db.put("places", home_p)
	var a_g2: Dictionary = _find_alert(Advisor.alerts(s), "abode_upkeep_unpaid")
	assert_false(a_g2.is_empty(), "Grade-2 unpaid emits abode_upkeep_unpaid")
	assert_eq(int(a_g2.escalate_seasons), 2, "Grade-2 unpaid escalates at reminder_escalate_seasons = 2")
	assert_true(str(a_g2.text).contains("before grade drop"), "Grade-2 shows grade-drop countdown")

	home_p.qi["abode"] = {"owner": c.id, "grade": 1, "unpaid": 2, "pending": 0, "order": [], "dormant": []}
	home_p.qi["layer1"] = {}
	s.db.put("places", home_p)
	var a_g1: Dictionary = _find_alert(Advisor.alerts(s), "abode_upkeep_unpaid")
	assert_false(a_g1.is_empty(), "Grade-1 unpaid emits non-escalating notice")
	assert_eq(int(a_g1.escalate_seasons), 0, "Grade-1 unpaid with 0 works MUST NOT escalate")
	assert_false(str(a_g1.text).contains("before grade drop"), "Grade-1 suppresses grade-drop wording")

	# top_grade clamp: Foundation Establishment (r == 1, top_grade == 3) at grade 3 must NOT suggest grade 4.
	c.realm_index = 1
	c.linh_thach = 999999
	var top_g: int = CaveAbode.top_grade(s.gd, 1)
	home_p.qi["abode"] = {"owner": c.id, "grade": top_g, "unpaid": 0, "pending": 0, "order": ["f:a", "f:b", "f:c", "f:d"], "dormant": []}
	s.db.put("places", home_p)
	assert_true(_find_alert(Advisor.alerts(s), "abode_raise").is_empty(), "top_grade clamp blocks grade raise past realm cap")

	# #16 Refining: Core Formation+ natal_unattuned excludes 0/0 jewellery (nhan/ngoc_boi)
	c.realm_index = 2
	c.natal_item_id = ""
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) == "artifact":
			s.db.remove("items", str(it.id))
	var ring := {"kind": "artifact", "base": "nhan", "name": "Ngọc Nhẫn", "owner_id": c.id, "attack": 0.0, "defense": 0.0}
	s.db.add("items", ring)
	assert_true(_find_alert(Advisor.alerts(s), "natal_unattuned").is_empty(), "0/0 jewellery does not trigger natal_unattuned")
	var sword := {"kind": "artifact", "base": "kiem", "name": "Thanh Phong Kiếm", "owner_id": c.id, "attack": 25.0, "defense": 0.0}
	s.db.add("items", sword)
	assert_false(_find_alert(Advisor.alerts(s), "natal_unattuned").is_empty(), "eligible weapon triggers natal_unattuned")

	# #26 Sects: hostile standing (<= -30) emits sect_threat:<id>
	var sects: Array = s.db.all("sects")
	assert_false(sects.is_empty(), "world has sects")
	var sec_id: String = str((sects[0] as Dictionary).id)
	var st_rec: Dictionary = s.sect_members.record(sec_id, c.id)
	st_rec["standing"] = -35.0
	s.db.put(SectMembers.TABLE, st_rec)
	var a_thr: Dictionary = _find_alert(Advisor.alerts(s), "sect_threat:" + sec_id)
	assert_false(a_thr.is_empty(), "hostile sect standing <= -30 emits sect_threat:<id>")
	assert_eq(str(a_thr.target_window), "sect")
	s.shutdown()


func test_ac1_autoplay_20_year_smoke_check() -> void:
	var gd := _light_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(4499, {"mode": "roll", "name": "Autoplay Smoke", "gender": "male", "origin": "tan_tu"})
	var bot = _Autoplay.Runner.new(gd, TestFixtures.tree(), {"max_turns": 80})
	var st: Dictionary = _Autoplay.Runner.make_state(4499, "tan_tu")
	for _step in 80:
		if s.life_over or not s.player.alive:
			break
		var al: Array = Advisor.alerts(s)
		_assert_canonical_alert_shape(al, "autoplay step")
		bot.step(s, st)
	assert_true(s.season_index() >= 1, "autoplay advanced seasons cleanly")
	s.shutdown()


# --- AC-2: Extended StateSnapshot & Structured Flicker-Free diff(..., mode) ---

func test_ac2_extended_snapshot_and_structured_flicker_free_diff() -> void:
	var s := _session(4406, "tan_tu")
	var c: Character = s.player
	c.age = 80.0
	c.tu_vi = 14.1
	c.skills["dan_dao"] = {"level": 0, "xp": 0.0}
	var sects: Array = s.db.all("sects")
	var sid: String = str((sects[0] as Dictionary).id)
	c.sect_id = sid
	var srec: Dictionary = s.sect_members.record(sid, c.id)
	srec["contribution"] = 10
	s.db.put(SectMembers.TABLE, srec)
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	if not home_p.has("qi"):
		home_p["qi"] = {}
	home_p.qi["abode"] = {"owner": c.id, "grade": 2, "unpaid": 0, "pending": 0, "order": [], "dormant": []}
	s.db.put("places", home_p)
	var bid: String = s.db.add("people", {"name": "Linh Hổ", "is_beast": true, "alive": true, "owner_id": c.id, "realm_index": 0, "stage": 0, "loyalty": 80, "injured_seasons": 0})
	c.beasts = [bid]

	var before: Dictionary = StateSnapshot.take(s)
	assert_eq(typeof(before.skills["dan_dao"]), TYPE_INT, "snap.skills['dan_dao'] strictly int")
	assert_eq(int(before.skills["dan_dao"]), 0)
	assert_true(str(before.skill_labels.get("dan_dao", "")) != "" and str(before.skill_labels.get("dan_dao", "")) != "dan_dao", "skill_labels provides human-readable label")

	# Case 1: Routine 1-season turn (+0.25y age, sub-integer tu_vi 14.1 -> 14.4) -> NO age_burn, NO tu_vi flicker!
	var routine: Dictionary = before.duplicate(true)
	routine["season"] = int(before.season) + 1
	routine["age"] = 80.25
	routine["tu_vi"] = 14.4
	var d_routine: Array = StateSnapshot.diff(before, routine, s.gd)
	assert_false(d_routine.any(func(x): return str(x.key) == "age_burn"), "routine +0.25y emits NO age_burn")
	assert_false(d_routine.any(func(x): return str(x.key) == "tu_vi"), "sub-integer tu_vi emits NO flicker")
	assert_true(d_routine.any(func(x): return str(x.key) == "time"), "3-arg default mode='turn' emits time")

	# Case 2: Cap #23 age burn (+12.0y extra: 80.0 -> 92.25 in 1 season), +15 sect contrib, -1 abode grade, +1 injured beast, dan_dao 0 -> 1
	var after: Dictionary = before.duplicate(true)
	after["season"] = int(before.season) + 1
	after["age"] = 92.25
	after["sect_contribution"] = 25
	after["abode_grade"] = 1
	after["beasts_injured"] = 1
	after["skills"] = {"dan_dao": 1}
	after["skill_labels"] = {"dan_dao": StateSnapshot.skill_label(s.gd, "dan_dao")}

	var d_turn: Array = StateSnapshot.diff(before, after, s.gd)
	for entry in d_turn:
		for k in CANONICAL_DIFF_KEYS:
			assert_true((entry as Dictionary).has(k), "diff entry '%s' has canonical key '%s'" % [str(entry.get("key", "?")), k])
	var burn_e: Array = d_turn.filter(func(x): return str(x.key) == "age_burn")
	assert_eq(burn_e.size(), 1, "emits age_burn on +12.0y burn")
	assert_near(float(burn_e[0].delta), 12.0, 1e-6)
	assert_eq(str(burn_e[0].tone), "warn")
	assert_true(d_turn.any(func(x): return str(x.key) == "sect_contribution" and int(x.delta) == 15), "emits sect_contribution +15")
	assert_true(d_turn.any(func(x): return str(x.key) == "abode_grade" and int(x.delta) == -1), "emits abode_grade -1")
	assert_true(d_turn.any(func(x): return str(x.key) == "beasts_injured" and int(x.delta) == 1), "emits beasts_injured +1")
	var sk_e: Array = d_turn.filter(func(x): return str(x.key) == "skill_dan_dao")
	assert_eq(sk_e.size(), 1, "emits skill_dan_dao")
	assert_false(str(sk_e[0].text).contains("dan_dao"), "skill diff never renders raw 'dan_dao': %s" % str(sk_e[0].text))

	# Case 3: mode == "action" suppresses "time" and silent housekeeping while keeping toast-worthy deltas
	var d_action: Array = StateSnapshot.diff(before, after, s.gd, "action")
	assert_false(d_action.any(func(x): return str(x.key) == "time"), "mode='action' suppresses time")
	assert_true(d_action.any(func(x): return str(x.key) == "sect_contribution"), "mode='action' preserves toast-worthy deltas")
	assert_true(d_action.any(func(x): return str(x.key) == "skill_dan_dao"), "mode='action' preserves skill deltas")
	s.shutdown()
