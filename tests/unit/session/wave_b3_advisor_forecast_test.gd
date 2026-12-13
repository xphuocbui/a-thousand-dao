extends DaoTestSuite
## Wave B — Lane B3 (`Advisor` & `AdvisorFocus` Forecast Parity) unit tests.
## Verifies:
## 1. ClosedDoor eligibility, multi-year upkeep, 4.6R warm-up + steady rate, & threatened quests.
## 2. `auction_announce_seasons` config key & watched auctions with travel-ETA awareness.
## 3. Breakthrough C1 soft-knee 6.0pp + >10pp Tu Vi/Heart Demon backlash preview (`dao_node_preview` & `tinh_that`).
## 4. Unified route-based travel risk `1 - Prod(1 - p_i)` via `Travel.estimate_journey_risk`.
## 5. Travel-aware quest slack (`QuestRules.estimate_remaining_seasons`) & seclusion conflict flag.
## 6. Scaled Mission work pay (Core Formation 480 LT, Kim affinity, client payment confidence)
##    & pattern-free Talisman ink pricing (15 LT Fireball with empty `known_talisman_patterns`).
## 7. `HerbFit < 0.45` warning, `respec` pill (`tay_mach_dan`) refusal, & grouped `AlertRow` alerts.

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

static var _gd_light: GameData
static var _gd_fe: GameData


static func _light_gd() -> GameData:
	if _gd_light == null:
		var base := game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.world_gen().duplicate(true)
		wg["people"]["world_cultivators"] = 80
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		_gd_light = GameData.new()
		_gd_light.setup(DataRegistry.from_files(files_copy))
	return _gd_light


func _session(seed_v: int = 5301, origin: String = "tan_tu", gd_override: GameData = null) -> GameSession:
	var gd_use: GameData = gd_override if gd_override != null else _light_gd()
	var s := cached_session(seed_v, {"mode": "roll", "name": "B3 Forecast", "gender": "male", "origin": origin}, gd_use)
	s.pending_event = {}
	return s


func _find_alert(list: Array, id: String) -> Dictionary:
	for a in list:
		if a is Dictionary and str((a as Dictionary).get("id", "")) == id:
			return a as Dictionary
	return {}


# --- 1. ClosedDoor Preview Truth: Eligibility, Upkeep, 4.6R Warm-Up & Threatened Quests ---

func test_closed_door_eligibility_warmup_4_6r_upkeep_and_quest_deadlines() -> void:
	var s := _session(5301, "tan_tu")
	var c: Character = s.player
	c.location_id = c.home_id
	c.tu_vi = 0.0
	c.level = 1
	c.realm_index = 0
	c.linh_thach = 5000
	s.season_time_used = 0.0
	s._bump_state_revision()

	var here: Dictionary = s.db.get_record("places", c.location_id)
	var sh: StatSheet = s.sheet()
	var rate_r: float = CultivationRules.rate_per_season(
		c, s.gd, s.db, sh, float(here.get("density", 1.0)), false, Dictionary(here.get("qi", {}))
	).total
	var rate_cd: float = CultivationRules.rate_per_season(
		c, s.gd, s.db, sh, float(here.get("density", 1.0)), true, Dictionary(here.get("qi", {}))
	).total
	assert_true(rate_r > 0.0, "positive base cultivation rate R")
	assert_near(rate_cd / rate_r, 1.2, 1e-6, "steady closed-door bonus is 1.2x R")

	# 1 year (4 full seasons) -> 1.0*R + 3*1.2*R = 4.6*R (NOT 4.8*R!)
	var cd1: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 1})
	assert_true(bool(cd1.can_do.ok), "legal at safe home with full focus share")
	assert_eq(int(cd1.seasons), 4)
	assert_near(float(cd1.expected_gain.min), 4.6 * rate_r, 1e-4, "4 full seasons projects 4.6R (not 4.8R)")
	assert_true(absf(float(cd1.expected_gain.min) - 4.8 * rate_r) > 0.1 * rate_r, "strictly below naive 4.8R")

	# Partial focus share (0.75) -> 0.75*R + 3*1.2*R = 4.35*R
	s.season_time_used = 0.25
	s._bump_state_revision()
	var cd_part: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 1})
	assert_true(bool(cd_part.can_do.ok), "legal at fshare == 0.75 >= 0.50")
	assert_near(float(cd_part.expected_gain.min), 4.35 * rate_r, 1e-4, "fshare=0.75 projects 4.35R")

	# Low focus share (< 0.50) -> illegal!
	s.season_time_used = 0.60
	s._bump_state_revision()
	var cd_low_f: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 1})
	assert_false(bool(cd_low_f.can_do.ok), "illegal when fshare < 0.50")
	assert_eq(str(cd_low_f.can_do.reason_key), "focus.reason.insufficient_focus_time")

	# Unsafe location (wilderness / secret realm) -> illegal!
	s.season_time_used = 0.0
	s.db.put("places", {
		"id": "wild_test_b3",
		"name": "Hoang Dã B3",
		"kind": "wild",
		"type": "wild",
		"danger": 2,
		"density": 1.0,
		"links": [],
	})
	c.location_id = "wild_test_b3"
	s._bump_state_revision()
	var cd_unsafe: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 1})
	assert_false(bool(cd_unsafe.can_do.ok), "illegal in unsafe wilderness")
	assert_eq(str(cd_unsafe.can_do.reason_key), "focus.reason.unsafe_location")

	# Return home and add real upkeep sources: rented residence, Grade-2 Cave Abode, upkept work, formation, beast!
	c.location_id = c.home_id
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	if not home_p.has("qi"):
		home_p["qi"] = {}
	home_p.qi["abode"] = {"owner": c.id, "grade": 2, "unpaid": 0, "pending": 0, "order": [], "dormant": []}
	if not home_p.qi.has("residences"):
		home_p.qi["residences"] = {}
	home_p.qi["residences"][c.id] = {"grade": 2, "own": false, "rent": 15, "rent_paid_season": -1}
	s.db.put("places", home_p)
	c.formations["tu_linh"] = 2
	var bid: String = s.db.add("people", {
		"name": "Linh Khuyển B3",
		"is_beast": true,
		"alive": true,
		"owner_id": c.id,
		"realm_index": 1,
		"stage": 1,
		"loyalty": 80,
		"injured_seasons": 0,
	})
	c.beasts = [bid]

	# Add two active quests: one expiring inside 2-year (8-season) seclusion, one far later (40 seasons).
	var now_s: int = s.season_index()
	s.quests.put_quest({
		"id": "q_b3_threat",
		"player_id": c.id,
		"name": "Urgent Delivery",
		"state": "active",
		"stage": 1,
		"deadline_season": now_s + 6,
		"plan": {"stages": [{"kind": "visit", "place_id": c.home_id, "description": "Report"}]},
	})
	s.quests.put_quest({
		"id": "q_b3_safe",
		"player_id": c.id,
		"name": "Long Patrol",
		"state": "active",
		"stage": 1,
		"deadline_season": now_s + 40,
		"plan": {"stages": [{"kind": "visit", "place_id": c.home_id, "description": "Report"}]},
	})
	s._bump_state_revision()
	var before_snap: String = JSON.stringify(s.to_dict(), "", false, true)
	var cd2: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 2})
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_snap, "ClosedDoor preview is pure read-only")
	assert_true(int(cd2.cost.linh_thach) > 0, "multi-year upkeep projected in cost.linh_thach > 0")
	var ub: Dictionary = Dictionary(cd2.cost.get("upkeep_breakdown", {}))
	assert_eq(int(ub.get("residence", 0)), 15 * 8, "residence rent = 15 LT/s * 8 seasons")
	assert_true(int(ub.get("abode", 0)) > 0, "Grade-2 Cave Abode upkeep included")
	assert_true(int(ub.get("formations", 0)) > 0, "yearly formation upkeep included")
	assert_true(int(ub.get("beasts", 0)) > 0, "beast feed upkeep included")
	assert_eq(
		int(cd2.cost.linh_thach),
		int(ub.residence) + int(ub.abode) + int(ub.works) + int(ub.formations) + int(ub.beasts),
		"cost.linh_thach equals sum of upkeep components"
	)
	var tq: Array = Array(cd2.expected_gain.get("threatened_quests", []))
	assert_eq(tq.size(), 1, "only quest inside 2-year seclusion flagged")
	assert_eq(str((tq[0] as Dictionary).id), "q_b3_threat")
	assert_true(bool((tq[0] as Dictionary).expires_during_run))
	s.shutdown()


# --- 2. Auction Key `auction_announce_seasons` & Watched Auctions with Travel ETA ---

func test_auction_announce_seasons_key_and_watched_travel_eta() -> void:
	var base := _light_gd()
	var files: Dictionary = base.registry.files().duplicate()
	var econ: Dictionary = base.file("economy").duplicate(true)
	econ["auction"]["auction_announce_seasons"] = 6
	econ["auction"].erase("announce_seasons")
	files["economy"] = econ
	var gd_auc := GameData.new()
	gd_auc.setup(DataRegistry.from_files(files))

	var s := _session(5302, "tan_tu", gd_auc)
	var c: Character = s.player
	var markets: Array = s.db.find("places", func(pl): return bool(pl.get("market", false)) and pl.has("tile"))
	assert_true(markets.size() >= 2, "at least 2 markets with tiles")
	var m_here: Dictionary = markets[0]
	var m_far: Dictionary = markets[markets.size() - 1]
	c.location_id = str(m_here.id)
	s.knowledge.places[str(m_here.id)] = true
	s.knowledge.places[str(m_far.id)] = true

	var now_s: int = s.season_index()
	# 5 seasons away: only surfaces if `auction_announce_seasons` (=6) is read instead of fallback 4!
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_b3_win6",
		"place_id": str(m_here.id),
		"status": "announced",
		"fire_season": now_s + 5,
		"watched": false,
		"lots": [],
	})
	# Watched remote auction 1 season away -> travel ETA awareness + escalation!
	s.db.put(_MarketAuctions.TABLE, {
		"id": "auc_b3_watch",
		"place_id": str(m_far.id),
		"status": "announced",
		"fire_season": now_s + 1,
		"watched": true,
		"lots": [],
	})
	var al: Array = Advisor.alerts(s)
	var a_win6: Dictionary = _find_alert(al, "auction_soon:" + str(m_here.id))
	assert_false(a_win6.is_empty(), "reads economy.auction.auction_announce_seasons (=6) and surfaces T-5 auction")
	var a_watch: Dictionary = _find_alert(al, "auction_soon:" + str(m_far.id))
	assert_false(a_watch.is_empty(), "surfaces watched remote auction")
	assert_true(bool(a_watch.params.get("watched", false)), "watched flag surfaced in params")
	assert_true(int(a_watch.params.get("travel_seasons", 0)) >= 1, "remote auction includes travel_seasons ETA")
	assert_true(str(a_watch.text).contains("[Watched]"), "watched auction text marked [Watched]")
	assert_true(str(a_watch.text).contains("travel"), "remote auction text mentions travel ETA")
	assert_true(int(a_watch.escalate_seasons) > 0, "watched auction near departure escalates")
	s.shutdown()


# --- 3. Breakthrough C1 Soft-Knee 6.0pp + >10pp Backlash Preview ---

func test_breakthrough_soft_knee_dao_node_preview_and_tinh_that_wording() -> void:
	var s := _session(5303, "tan_tu")
	var c: Character = s.player
	c.realm_index = 0
	c.thien_phu["ngo_tinh"] = 0
	c.thien_phu["dao_tam"] = 0

	var sh := StatSheet.new()
	sh.add_mod("existing_bt", "breakthrough_chance", 9.0, StatSheet.KIND_QUEST_BOON)
	var node_bt := {
		"id": "way_bt_soft_knee",
		"mods": [{"stat": "breakthrough_chance", "value": 4.0}],
		"effects": [],
	}
	var prev: Dictionary = Advisor.dao_node_preview(s, node_bt, sh)
	assert_true(bool(prev.ok))
	assert_true(bool(prev.cap_warning), "overflow past 10pp flags cap_warning")
	var g0: Dictionary = prev.marginal_gains[0]
	var eb: Dictionary = prev.extras_breakdown
	var raw_before: float = float(eb.raw_extras_pp)
	var ceil_pp: float = float(eb.ceiling_pp)
	var expected_marg: float = (
		CultivationRules.soft_knee_extras_pp(raw_before + 4.0, ceil_pp)
		- CultivationRules.soft_knee_extras_pp(raw_before, ceil_pp)
	)
	assert_near(float(g0.marginal), expected_marg, 1e-5, "exact C1 soft-knee marginal gain (not hard-clamped!)")
	assert_true(float(g0.marginal) > 0.0 and float(g0.marginal) < 4.0, "smooth diminishing marginal gain > 0")
	assert_true(float(g0.get("backlash_mitigation_pct", 0.0)) > 0.0, ">10pp overflow adds backlash mitigation")
	assert_false(str(prev.text).contains("will be clamped"), "no stale hard-clamp wording")
	assert_true(str(prev.text).contains("backlash"), "preview mentions Tu Vi & Heart Demon backlash mitigation")

	# Verify GreatProjects `tinh_that` perk_breakdown_for no longer claims "10 pp cap" / "ceiling (10 pp)".
	var pbd: Dictionary = GreatProjects.perk_breakdown_for(
		s.gd, "tinh_that", {"kind": "tinh_that", "stage": 3, "refinement": 0}, true
	)
	var steps_str: String = JSON.stringify(pbd)
	assert_false(steps_str.contains("10 pp cap"), "tinh_that breakdown dropped stale '10 pp cap'")
	assert_false(steps_str.contains("q_extras ceiling (10 pp)"), "tinh_that breakdown dropped stale clamp line")
	assert_true(steps_str.contains("soft-knee"), "tinh_that breakdown describes C1 soft-knee curve")
	s.shutdown()


# --- 4. Unified Route-Based Travel Risk 1 - Prod(1 - p_i) ---

func test_travel_focus_preview_uses_unified_route_risk_with_dangerous_middle_stretch() -> void:
	var s := _session(5304, "tan_tu")
	var c: Character = s.player
	# Two safe endpoints (danger 0), connected by a 3-step route passing through a danger-3 middle stretch!
	s.db.put("places", {"id": "p_b3_a", "name": "Safe A", "danger": 0, "links": [{"to": "p_b3_b", "seasons": 1}]})
	s.db.put("places", {"id": "p_b3_b", "name": "Safe B", "danger": 0, "links": [{"to": "p_b3_a", "seasons": 1}]})
	c.location_id = "p_b3_a"
	s.knowledge.places["p_b3_a"] = true
	s.knowledge.places["p_b3_b"] = true
	s.season_time_used = 0.25
	s._bump_state_revision()

	var tr_rules: Dictionary = s.gd.file(Travel.RULES_FILE)
	var hz: Array = Array(tr_rules.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2]))
	var steps := [
		{"seasons": 1.0, "hazard": float(hz[0]), "danger": 1},
		{"seasons": 1.0, "hazard": float(hz[2]), "danger": 3},
		{"seasons": 1.0, "hazard": float(hz[0]), "danger": 1},
	]
	var est_direct: Dictionary = Travel.estimate_journey_risk(
		s.db, c, "p_b3_a", "p_b3_b", "ground", {"steps": steps, "current_abs_season": s.season_index()},
		s.gd, s.sheet(), s.knowledge, s.season_time_used
	)
	var prev: Dictionary = Advisor.focus_preview(s, "Travel", {"dest_id": "p_b3_b", "how": "ground", "steps": steps})
	assert_true(bool(prev.can_do.ok), "travel preview succeeds")
	assert_near(
		float(prev.risk_detail.encounter_chance),
		float(est_direct.encounter_chance),
		1e-6,
		"matches Travel.estimate_journey_risk exact 1 - Prod(1 - p_i)"
	)
	var p1: float = 1.0 - exp(-float(hz[0]))
	var p3: float = 1.0 - exp(-float(hz[2]))
	var expected_compound: float = 1.0 - (1.0 - p1) * (1.0 - p3) * (1.0 - p1)
	assert_near(float(prev.risk_detail.encounter_chance), expected_compound, 1e-5, "exact compound risk over 3 stretches")
	assert_eq(int(prev.risk_detail.danger), 3, "captures dangerous middle stretch (danger 3) despite danger-0 endpoints")
	assert_eq(int(prev.seasons), int(est_direct.arrival_seasons), "respects season_time_used arrival seasons (3 + 0.25 -> 4)")
	assert_eq(int(prev.seasons), 4, "3.0 route seasons + 0.25 used -> 4 arrival seasons")
	s.shutdown()


# --- 5. Travel-Aware Quest Slack & Seclusion Conflict Flag ---

func test_travel_aware_quest_slack_and_seclusion_warning() -> void:
	var s := _session(5305, "tan_tu")
	var c: Character = s.player
	# Build a 3-hop chain so ground travel from q_origin -> q_far takes 3 seasons (with 0 stage work for `visit`).
	s.db.put("places", {"id": "q_origin", "name": "Start Town", "links": [{"to": "q_mid1", "seasons": 1}]})
	s.db.put("places", {"id": "q_mid1", "name": "Mid 1", "links": [{"to": "q_origin", "seasons": 1}, {"to": "q_mid2", "seasons": 1}]})
	s.db.put("places", {"id": "q_mid2", "name": "Mid 2", "links": [{"to": "q_mid1", "seasons": 1}, {"to": "q_far", "seasons": 1}]})
	s.db.put("places", {"id": "q_far", "name": "Far Shrine", "links": [{"to": "q_mid2", "seasons": 1}]})
	for pid in ["q_origin", "q_mid1", "q_mid2", "q_far"]:
		s.knowledge.places[pid] = true
	c.location_id = "q_origin"

	var now_s: int = s.season_index()
	# Quest A: `deliver` (1 stage season) at q_far (3 travel seasons) => 4 total seasons; deadline in 2 seasons => TIGHT!
	s.quests.put_quest({
		"id": "q_b3_travel_tight",
		"player_id": c.id,
		"name": "Far Delivery",
		"state": "active",
		"stage": 1,
		"deadline_season": now_s + 2,
		"plan": {"stages": [{"kind": "deliver", "place_id": "q_far", "description": "Deliver letter"}]},
	})
	# Quest B: plenty of time right now (10 seasons left, 4 needed), but threatened by default 5y (20-season) seclusion!
	s.quests.put_quest({
		"id": "q_b3_secl_warn",
		"player_id": c.id,
		"name": "Seasonal Errand",
		"state": "active",
		"stage": 1,
		"deadline_season": now_s + 10,
		"plan": {"stages": [{"kind": "deliver", "place_id": "q_far", "description": "Deliver scroll"}]},
	})
	var al: Array = Advisor.alerts(s)
	var a_tight: Dictionary = _find_alert(al, "quest_q_b3_travel_tight")
	assert_false(a_tight.is_empty())
	assert_true(bool(a_tight.params.get("tight", false)), "travel seasons make deadline tight")
	assert_eq(str(a_tight.severity), "warn")
	assert_true(str(a_tight.text).begins_with("Tight deadline!"))
	assert_true(float(a_tight.params.get("travel_seasons", 0.0)) >= 2.5, "counts real travel time (~3 seasons)")

	var a_secl: Dictionary = _find_alert(al, "quest_q_b3_secl_warn")
	assert_false(a_secl.is_empty())
	assert_false(bool(a_secl.params.get("tight", false)), "not tight yet (10 seasons left vs 4 needed)")
	assert_true(bool(a_secl.params.get("seclusion_threatened", false)), "flags conflict with planned 5y seclusion")
	assert_true(str(a_secl.text).contains("seclusion"), "text warns that multi-year seclusion would miss deadline")
	s.shutdown()


# --- 6. Scaled Mission Pay (480 LT Core Formation) & Pattern-Free Talisman Ink (15 LT Fireball) ---

func test_scaled_mission_pay_480_lt_and_pattern_free_talisman_15_lt() -> void:
	var s := _session(5306, "tan_tu")
	var c: Character = s.player
	# Find a bounty town where player is NOT at their sect HQ.
	var bounty_places: Array = s.db.find("places", func(pl): return bool(pl.get("bounties", false)))
	assert_false(bounty_places.is_empty(), "world has a bounty town")
	var bp: Dictionary = bounty_places[0]
	c.location_id = str(bp.id)
	c.sect_id = ""
	c.realm_index = 2  # Core Formation (ket_dan): realm scale 60x, bounty_base 8 -> 480 LT!
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 60.0}  # 0 Kim purity
	c.equipped.clear()
	c.tree_nodes.clear()
	c.ways_unlocked.clear()
	c.way_nodes_open.clear()
	s.season_time_used = 0.0

	# Ensure client pool can cover 480 LT -> full payment confidence.
	var mkt_sect: String = MoneyLedger.market_sect_of(s.db, c.location_id)
	if mkt_sect != "":
		s.db.put(MoneyLedger.TABLE, {"id": "pool:%s" % mkt_sect, "balance": 2000.0})
	s._bump_state_revision()

	var before_snap: String = JSON.stringify(s.to_dict(), "", false, true)
	var m_cf: Dictionary = Advisor.focus_preview(s, "Mission")
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_snap, "Mission preview mutates 0 WorldDB records")
	assert_true(bool(m_cf.can_do.ok))
	assert_eq(int(m_cf.expected_gain.linh_thach_max), 480, "Core Formation bounty quotes 480 LT (8 * 60), not 8 LT")
	assert_eq(int(m_cf.expected_gain.linh_thach_min), 480)
	assert_eq(str(m_cf.expected_gain.get("payment_confidence", "")), "full")

	# With Kim purity -> strictly higher pay!
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"kim": 100.0}
	s._bump_state_revision()
	var m_kim: Dictionary = Advisor.focus_preview(s, "Mission")
	assert_true(int(m_kim.expected_gain.linh_thach_max) > 480, "Metal (Kim) affinity scales Mission pay above 480 LT")

	# Partial client pool balance -> payment_confidence == "partial", min capped at pool balance!
	if mkt_sect != "":
		c.linh_can = LinhCan.new()
		c.linh_can.elements = {"hoa": 60.0}
		s.db.put(MoneyLedger.TABLE, {"id": "pool:%s" % mkt_sect, "balance": 120.0})
		s._bump_state_revision()
		var m_part: Dictionary = Advisor.focus_preview(s, "Mission")
		assert_eq(str(m_part.expected_gain.get("payment_confidence", "")), "partial")
		assert_eq(int(m_part.expected_gain.linh_thach_min), 120)
		assert_eq(int(m_part.expected_gain.linh_thach_max), 480)

	# Pattern-free Talisman preview: empty known_talisman_patterns, 0 Water purity, 0 Altar -> Fireball (hoa_cau) = 15 LT!
	c.realm_index = 0
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 50.0}
	c.known_talisman_patterns = []
	c.linh_thach = 50
	c.skills[s.talismans.skill()] = {"level": 0, "xp": 0.0}
	# Give a fire-aligned R1 structural material so Fireball T0 is drawable!
	var mat_id: String = ""
	for mdef in s.gd.materials():
		if int(mdef.get("rarity", 0)) == 1 and str(mdef.get("id", "")) != Talismans.FORBIDDEN_MATERIAL_ID:
			mat_id = str(mdef.get("id", ""))
			break
	if mat_id != "":
		var mat_item: Dictionary = s.items.material(mat_id, 5)
		mat_item["owner_id"] = c.id
		s.db.add("items", mat_item)
	s._bump_state_revision()
	var t_prev: Dictionary = Advisor.focus_preview(s, "Talisman", {"template_id": "hoa_cau", "tier": 0})
	assert_eq(int(t_prev.cost.fuel), 15, "Fireball T0 ink cost is 15 LT via Talismans pricing (not 10 LT)")
	var t_auto: Dictionary = Advisor.focus_preview(s, "Talisman")
	assert_true(int(t_auto.expected_gain.get("unlocked_templates", 0)) >= 11, "11+ pattern-free templates available")
	assert_eq(int(t_auto.cost.fuel), 15, "auto-selected pattern-free T0 talisman quotes 15 LT ink")
	assert_true(str(t_auto.can_do.reason_key) != "focus.reason.no_talisman_pattern", "never blocked for empty known_talisman_patterns")
	s.shutdown()


# --- 7. HerbFit < 0.45 Warning, Respec Pill Refusal & AlertRow Grouping ---

func test_herbfit_under_045_warning_respec_pill_refusal_and_alertrow_grouping() -> void:
	var s := _session(5307, "tan_tu")
	var c: Character = s.player
	c.location_id = c.home_id
	c.linh_thach = 10000

	# (a) HerbFit < 0.45 (but still >= 0.20 plantable!) triggers poor_home_fit warning!
	var herb_id: String = "ngung_khi_thao"
	var herb: Dictionary = s.gd.herb(herb_id)
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	# Tune home climate/qi so HerbFit lands strictly in [0.22, 0.44].
	home_p["density"] = 1.0
	home_p["qi"] = {"shares": {"kim": 20.0, "moc": 20.0, "thuy": 20.0, "hoa": 20.0, "tho": 20.0}, "variants": {}}
	# Find temp_c that produces fit in [0.22, 0.44]
	var found_fit: float = -1.0
	for tc in range(-18, 30):
		home_p["temp_c"] = float(tc)
		home_p["rain_mm"] = 1800.0
		var hf_try: Dictionary = HerbFit.fit(s.gd, herb, home_p, s.db)
		if bool(hf_try.plantable) and float(hf_try.fit) >= 0.22 and float(hf_try.fit) < 0.45:
			found_fit = float(hf_try.fit)
			break
	assert_true(found_fit >= 0.22 and found_fit < 0.45, "constructed home with plantable fit < 0.45 (got %.3f)" % found_fit)
	s.db.put("places", home_p)
	# Remove held copies of ngung_khi_thao so ingredient_status checks home_fit.
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) == "herb" and str(it.get("template", "")) == herb_id:
			s.db.remove("items", str(it.id))
	var st_fit: Dictionary = Advisor.ingredient_status(
		s, c, s.sheet(), {"herb": herb_id, "min_age": float(herb.get("mature_years", 10.0)), "qty": 1}, {}, {}
	)
	assert_true(bool(st_fit.get("poor_home_fit", false)), "flags poor_home_fit when 0.20 <= fit < 0.45")
	assert_true(str(st_fit.text).to_lower().contains("poor home herb fit"), "warns about poor home herb fit: %s" % str(st_fit.text))

	# (b) Respec pill (`tay_mach_dan`) refusal in Advisor.pill_preview!
	var respec_pill: Dictionary = s.items.pill("tay_mach_dan", 1, 1)
	respec_pill["owner_id"] = c.id
	var rp_id: String = s.db.add("items", respec_pill)
	var rp_prev: Dictionary = Advisor.pill_preview(s, rp_id)
	assert_false(bool(rp_prev.ok), "respec pill is not directly consumable")
	assert_true(bool(rp_prev.refused), "respec pill preview returns refused=true")
	assert_eq(str(rp_prev.refuse_reason), "respec_pill")
	assert_eq(str(rp_prev.refuse_reason_key), "pill.refuse.respec")

	# (c) AlertRow grouping: >= 2 craftable non-breakthrough recipes collapse into ONE `craft_group` alert,
	#     and >= 2 unequipped artifacts collapse into ONE `equip_group` alert!
	c.skills[Alchemy.SKILL] = {"level": 5, "xp": 0.0}
	var added_recipes: int = 0
	for r in s.gd.recipes():
		if str(r.effect.type) == "breakthrough":
			continue
		for ing in r.ingredients:
			if Alchemy.is_herb_entry(ing):
				for _q in int(ing.qty):
					var mh: Dictionary = s.items.herb(str(ing.herb), float(ing.min_age) + 5.0)
					mh["owner_id"] = c.id
					s.db.add("items", mh)
			else:
				var bh_id: String = Alchemy.basic_herb(s.gd, str(ing.element))
				var bdef: Dictionary = s.gd.herb(bh_id)
				var cnt: int = int(ceil(float(ing.value) / maxf(float(bdef.get("base_value", 1.0)), 1.0))) + 1
				for _q in cnt:
					var ch_h: Dictionary = s.items.herb(bh_id, float(bdef.get("mature_years", 10.0)) + 5.0)
					ch_h["owner_id"] = c.id
					s.db.add("items", ch_h)
		added_recipes += 1
		if added_recipes >= 3:
			break
	var cg: Array = Advisor._craft_goals(s, c, s.gd, s.sheet())
	assert_eq(cg.size(), 1, "multiple craftable recipes group into 1 compact alert (not flooding 8 AlertRow slots)")
	assert_eq(str((cg[0] as Dictionary).id), "craft_group")
	assert_eq(str((cg[0] as Dictionary).kind), "alchemy")
	assert_true(int((cg[0] as Dictionary).params.get("count", 0)) >= 2)

	# Unequipped artifacts fitting open slots -> 1 compact `equip_group` alert!
	c.equipped.clear()
	c.equip_slots.clear()
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) == "artifact":
			s.db.remove("items", str(it.id))
	for bi in [["kiem", "Thanh Kiếm"], ["giap", "Linh Giáp"], ["nhan", "Ngọc Nhẫn"]]:
		s.db.add("items", {
			"kind": "artifact",
			"base": bi[0],
			"template": bi[0],
			"name": bi[1],
			"owner_id": c.id,
			"tier": 0,
			"attack": 10.0,
			"defense": 5.0,
		})
	var gg: Array = Advisor._gear_goals(s, c, s.gd, s.sheet())
	var eq_alerts: Array = gg.filter(func(a): return str((a as Dictionary).id).begins_with("equip_"))
	assert_eq(eq_alerts.size(), 1, "multiple unused artifacts group into 1 compact alert")
	assert_eq(str((eq_alerts[0] as Dictionary).id), "equip_group")
	assert_eq(str((eq_alerts[0] as Dictionary).kind), "gear")
	assert_true(int((eq_alerts[0] as Dictionary).params.get("count", 0)) >= 2)
	s.shutdown()


# --- 8. Wave B.5: Gross vs Retained Bottleneck Projection, 6-Stream Upkeep, Shared Leg Planner & peek_record ---

func test_wave_b5_gross_vs_retained_bottleneck_6_stream_upkeep_shared_leg_planner_and_pure_peek() -> void:
	var s := _session(5308, "tan_tu")
	var c: Character = s.player
	c.location_id = c.home_id
	c.realm_index = 0
	var hi_lv: int = int(Ladder.band(s.gd, 0)[1])
	c.level = hi_lv
	c.stage = Ladder.stage_of_level(s.gd, hi_lv)
	var bar: float = Ladder.bar_cost(s.gd, 0)
	var here: Dictionary = s.db.peek_record("places", c.location_id)
	var sh: StatSheet = s.sheet()
	var rate_r: float = CultivationRules.rate_per_season(
		c, s.gd, s.db, sh, float(here.get("density", 1.0)), false, Dictionary(here.get("qi", {}))
	).total
	# Place character 0.4 * R away from bottleneck so a 2-year (8-season) seclusion stops on season 1!
	c.tu_vi = maxf(0.0, bar - 0.4 * rate_r)
	s.season_time_used = 0.0
	c.linh_thach = 50000

	# Add upkept own-ground Great Project (`tu_linh_dai_tran`) + active Insect Colony to verify 6-stream upkeep accounting.
	var gp_home: Dictionary = GreatProjects.make_record(c.home_id, 0, "", "tu_linh_dai_tran", 1)
	gp_home["owner_player_id"] = c.id
	gp_home["standing_state"] = GreatProjects.STANDING_INTACT
	s.db.put(GreatProjects.TABLE, gp_home)
	var sp_ids: Array = Dictionary(s.gd.file("creatures_linh_trung").get("species", {})).keys()
	if not sp_ids.is_empty():
		c.insect_colonies = [
			{
				"id": "col_b5",
				"species_id": str(sp_ids[0]),
				"tier": 1,
				"count": 30,
				"mode": "maintain",
				"deploy_count": 10,
				"prepaid_feed_lt": 0,
			}
		]
	s._bump_state_revision()

	var snap_cd: String = JSON.stringify(s.to_dict(), "", false, true)
	var cd_bn: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 2})
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), snap_cd, "ClosedDoor bottleneck preview is pure-peek")
	var eg: Dictionary = cd_bn.expected_gain
	assert_true(bool(eg.get("stops_at_bottleneck", false)), "flags stops_at_bottleneck when near Great Perfection cap")
	assert_eq(int(eg.get("expected_stop_seasons", -1)), 1, "stops after season 1")
	assert_eq(str(eg.get("projection_basis", "")), "retained_through_expected_stop")
	assert_true(float(eg.get("retained_tu_vi", 0.0)) < float(eg.get("gross_tu_vi", 0.0)), "retained < gross across full duration")
	assert_near(float(eg.get("retained_tu_vi", 0.0)), 0.4 * rate_r, 1e-4, "retained matches exact remaining bar capacity")
	assert_near(float(eg.get("min", 0.0)), float(eg.get("retained_tu_vi", 0.0)), 1e-4, "min reports retained amount through stop")
	assert_true(float(eg.get("discarded_tu_vi", 0.0)) > 0.0, "tracks discarded overflow on stopping season")

	var ub: Dictionary = Dictionary(cd_bn.cost.get("upkeep_breakdown", {}))
	assert_true(int(ub.get("gp", 0)) > 0, "own-ground Great Project upkeep included")
	assert_eq(
		int(cd_bn.cost.linh_thach),
		int(ub.residence) + int(ub.abode) + int(ub.works) + int(ub.formations) + int(ub.beasts),
		"6-stream upkeep total equals sum of components"
	)

	# Shared quest leg planner parity: unknown destination is unreachable in BOTH GameQuery and Advisor!
	s.db.put("places", {"id": "p_b5_hidden", "name": "Hidden Isle", "hidden": true, "links": [{"to": c.location_id, "seasons": 1}]})
	var now_s: int = s.season_index()
	s.quests.put_quest({
		"id": "q_b5_hidden",
		"player_id": c.id,
		"name": "Uncharted Shrine",
		"state": "active",
		"stage": 1,
		"deadline_season": now_s + 20,
		"plan": {"stages": [{"kind": "visit", "place_id": "p_b5_hidden", "description": "Find shrine"}]},
	})
	var qj: Dictionary = GameQuery.quests_journal(s)
	var qj_hit: Dictionary = {}
	for qv in Array(qj.get("active", [])):
		if str(qv.get("id", "")) == "q_b5_hidden":
			qj_hit = qv
			break
	assert_true(bool(qj_hit.get("has_inaccessible", false)), "GameQuery marks hidden quest destination inaccessible")
	var al_h: Array = Advisor.alerts(s)
	var a_hid: Dictionary = _find_alert(al_h, "quest_q_b5_hidden")
	assert_true(bool(a_hid.params.get("tight", false)), "Advisor agrees hidden destination cannot be reached")

	# ingredient_status strict pure-peek (Opus P3-4: uses peek_record, never dirties WorldDB).
	var snap_ing: String = JSON.stringify(s.to_dict(), "", false, true)
	var _ing_st: Dictionary = Advisor.ingredient_status(
		s, c, s.sheet(), {"herb": "ngung_khi_thao", "min_age": 10.0, "qty": 1}, {}, {}
	)
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), snap_ing, "ingredient_status leaves session.to_dict() bit-identical")
	s.shutdown()


# --- 9. Wave C.5 — Companion Prep Overrides (beast_active & deploy_overrides) in Recomputed Odds ---

func test_wave_c5_advisor_companion_prep_overrides_in_recomputed_odds() -> void:
	var s := _session(5309, "tan_tu")
	var c: Character = s.player
	var gd: GameData = s.gd

	# Create a live opponent and a loyal Spirit Beast + active Insect Colony
	var foe_id: String = s.db.add(
		"people",
		{
			"name": "B3 Rival",
			"alive": true,
			"is_player": false,
			"location_id": c.location_id,
			"home_id": c.location_id,
			"realm_index": c.realm_index,
			"stage": c.stage,
			"level": c.level,
		}
	)
	var beast_id: String = s.db.add(
		"people",
		{
			"name": "Lôi Ưng",
			"alive": true,
			"is_beast": true,
			"owner_id": c.id,
			"realm_index": c.realm_index,
			"stage": 1,
			"loyalty": 90,
			"active_in_combat": true,
			"species": "eagle",
			"element": "loi",
			"location_id": c.location_id,
		}
	)
	c.beasts = [beast_id]
	var sp_ids: Array = Dictionary(gd.file("creatures_linh_trung").get("species", {})).keys()
	var col_id: String = "col_b3_swarm"
	if not sp_ids.is_empty():
		c.insect_colonies = [
			{"id": col_id, "species_id": str(sp_ids[0]), "tier": 1, "count": 40, "mode": "maintain", "deploy_count": 25}
		]
	s.pending_event = {
		"id": "ev_c5_comp_odds",
		"title": "Đấu pháp",
		"npc_id": foe_id,
		"choices": [
			{"label": "Giao chiến", "check": {"type": "combat", "enemy": foe_id, "situation": "foreseen"}}
		],
	}
	s._fight_prep_talismans["beast_active"] = {}
	s._fight_prep_talismans["deploy_overrides"] = {}

	var snap_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	var opts_base: Dictionary = Advisor._build_combat_preview_opts(s, {})
	var hash_base: String = Advisor._event_preview_preset_hash(opts_base, {})
	var prev_base: Dictionary = Advisor.choice_odds(s, 0)

	# Bench the beast via session fight prep override -> must enter fight_prep opts AND change cache key!
	s._fight_prep_talismans["beast_active"] = {beast_id: false}
	var opts_bench: Dictionary = Advisor._build_combat_preview_opts(s, {})
	assert_true(opts_bench.has("fight_prep"), "beast_active copied into fight_prep trial opts")
	assert_false(bool(Dictionary(opts_bench.fight_prep.beast_active).get(beast_id, true)), "benched beast=false forwarded")
	# Mutating returned opts must not mutate session._fight_prep_talismans
	opts_bench.fight_prep.beast_active["__probe"] = true
	assert_false(Dictionary(s._fight_prep_talismans["beast_active"]).has("__probe"), "beast_active in opts is a detached copy")
	var hash_bench: String = Advisor._event_preview_preset_hash(Advisor._build_combat_preview_opts(s, {}), {})
	assert_true(hash_bench != hash_base, "benching beast invalidates event_choice_preview preset_hash / cache key")
	var prev_bench: Dictionary = Advisor.choice_odds(s, 0)
	assert_true(str(prev_bench.get("preset_hash", "")) != str(prev_base.get("preset_hash", "")), "choice_odds recomputes with new preset_hash")

	# Change colony deploy override -> must enter fight_prep opts AND change cache key!
	s._fight_prep_talismans["deploy_overrides"] = {col_id: 0}
	var opts_dep: Dictionary = Advisor._build_combat_preview_opts(s, {})
	assert_eq(int(Dictionary(opts_dep.fight_prep.deploy_overrides).get(col_id, -1)), 0, "deploy_overrides copied into fight_prep trial opts")
	var hash_dep: String = Advisor._event_preview_preset_hash(opts_dep, {})
	assert_true(hash_dep != hash_bench, "changing deploy_overrides invalidates preset_hash / cache key")
	var prev_dep: Dictionary = Advisor.choice_odds(s, 0)
	assert_true(str(prev_dep.get("preset_hash", "")) != str(prev_bench.get("preset_hash", "")), "choice_odds recomputes on deploy_overrides change")

	# Reset transient toggles and assert strict ADR-0006 bit-identical to_dict() & rng.state!
	s._fight_prep_talismans["beast_active"] = {}
	s._fight_prep_talismans["deploy_overrides"] = {}
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), snap_before, "recomputed odds leave session.to_dict() bit-identical")
	assert_eq(s.rng.state, rng_before, "recomputed odds leave session.rng.state bit-identical")
	s.shutdown()


# --- 10. Round 2 Final Fixes — Codex R08 (Combat-Belt Pills), R09 (no_heal), R10 (Laid vs Carried) ---

class _SpyEventResolver extends EventResolver:
	var last_fight_odds_opts: Dictionary = {}

	func fight_odds(
		c: Character,
		sheet: StatSheet,
		enemy: Character,
		raw_sit: int = FightRequest.Situation.FORESEEN,
		ground_tags: Array = [],
		opts: Dictionary = {}
	) -> Dictionary:
		last_fight_odds_opts = opts.duplicate(true)
		return super.fight_odds(c, sheet, enemy, raw_sit, ground_tags, opts)


static func _gd_with_fight_engine() -> GameData:
	if _gd_fe == null:
		var base := _light_gd()
		var files: Dictionary = base.registry.files().duplicate()
		var cb: Dictionary = base.combat().duplicate(true)
		var fe: Dictionary = Dictionary(cb.get("fight_engine", {})).duplicate(true)
		fe["enabled"] = true
		fe["odds_samples"] = 6
		cb["fight_engine"] = fe
		files["combat_rules"] = cb
		_gd_fe = GameData.new()
		_gd_fe.setup(DataRegistry.from_files(files))
	return _gd_fe


func test_round2_codex_r08_combat_belt_pills_in_trial_opts_and_hash() -> void:
	var s := _session(5310, "tan_tu", _gd_with_fight_engine())
	var c: Character = s.player
	var foe_id: String = s.db.add(
		"people",
		{
			"name": "Belt Pill Rival",
			"alive": true,
			"is_player": false,
			"location_id": c.location_id,
			"home_id": c.location_id,
			"realm_index": c.realm_index,
			"stage": c.stage,
			"level": c.level,
		}
	)
	var p1_id: String = s.db.add(
		"items",
		{
			"kind": "pill",
			"template": "hoi_xuan_dan",
			"name": "Hồi Xuân Đan",
			"owner_id": c.id,
			"qty": 3,
			"quality": 2,
		}
	)
	var p2_id: String = s.db.add(
		"items",
		{
			"kind": "pill",
			"template": "tu_khi_dan",
			"name": "Tụ Khí Đan",
			"owner_id": c.id,
			"qty": 2,
			"quality": 1,
		}
	)
	s.pending_event = {
		"id": "ev_r08_belt_pills",
		"title": "Đấu pháp",
		"npc_id": foe_id,
		"choices": [
			{"label": "Giao chiến", "check": {"type": "combat", "enemy": foe_id, "situation": "foreseen"}}
		],
	}
	s._fight_prep_talismans["combat_belt_pill"] = {}
	s._fight_prep_talismans["combat_belt_pills"] = []

	var snap_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	var h_empty: String = Advisor._event_preview_preset_hash(Advisor._build_combat_preview_opts(s, {}), {})
	var prev_empty: Dictionary = Advisor.choice_odds(s, 0)

	# 1 copy of recipe A
	var e_a := {"item_id": p1_id, "recipe_id": "hoi_xuan_dan", "quality": 2}
	var e_b := {"item_id": p2_id, "recipe_id": "tu_khi_dan", "quality": 1}
	s._fight_prep_talismans["combat_belt_pill"] = e_a.duplicate(true)
	s._fight_prep_talismans["combat_belt_pills"] = [e_a.duplicate(true)]
	var opts_one: Dictionary = Advisor._build_combat_preview_opts(s, {})
	assert_true(opts_one.has("fight_prep"), "Codex R08: fight_prep populated when combat belt pill armed")
	assert_eq(Array(opts_one.fight_prep.get("combat_belt_pills", [])).size(), 1)
	assert_eq(str(Dictionary(opts_one.fight_prep.get("combat_belt_pill", {})).get("recipe_id", "")), "hoi_xuan_dan")
	# Detached copy check
	(opts_one.fight_prep.combat_belt_pills as Array).append({"recipe_id": "__probe"})
	assert_eq(Array(s._fight_prep_talismans["combat_belt_pills"]).size(), 1, "combat_belt_pills in opts is detached copy")
	var h_one: String = Advisor._event_preview_preset_hash(Advisor._build_combat_preview_opts(s, {}), {})
	assert_true(h_one != h_empty, "arming 1 belt pill changes preview hash")

	# 2 copies of the SAME recipe [A, A] must produce a distinct hash & ordered list vs 1 copy!
	s._fight_prep_talismans["combat_belt_pills"] = [e_a.duplicate(true), e_a.duplicate(true)]
	var opts_two_same: Dictionary = Advisor._build_combat_preview_opts(s, {})
	assert_eq(Array(opts_two_same.fight_prep.get("combat_belt_pills", [])).size(), 2, "two copies of one recipe preserved")
	var h_two_same: String = Advisor._event_preview_preset_hash(opts_two_same, {})
	assert_true(h_two_same != h_one, "Codex R08: two copies of one recipe hash differently from one copy")

	# Order sensitivity: [A, B] vs [B, A]
	s._fight_prep_talismans["combat_belt_pills"] = [e_a.duplicate(true), e_b.duplicate(true)]
	var h_ab: String = Advisor._event_preview_preset_hash(Advisor._build_combat_preview_opts(s, {}), {})
	var prev_ab: Dictionary = Advisor.choice_odds(s, 0)
	s._fight_prep_talismans["combat_belt_pill"] = e_b.duplicate(true)
	s._fight_prep_talismans["combat_belt_pills"] = [e_b.duplicate(true), e_a.duplicate(true)]
	var h_ba: String = Advisor._event_preview_preset_hash(Advisor._build_combat_preview_opts(s, {}), {})
	var prev_ba: Dictionary = Advisor.choice_odds(s, 0)
	assert_true(h_ab != h_ba, "Codex R08: pill order [A,B] vs [B,A] changes preview hash")
	assert_true(str(prev_ab.get("preset_hash", "")) != str(prev_empty.get("preset_hash", "")))
	assert_true(str(prev_ab.get("preset_hash", "")) != str(prev_ba.get("preset_hash", "")))

	# Clean transient fight_prep & verify ADR-0006 bit-identical state
	s._fight_prep_talismans["combat_belt_pill"] = {}
	s._fight_prep_talismans["combat_belt_pills"] = []
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), snap_before, "Codex R08 leaves session.to_dict() bit-identical")
	assert_eq(s.rng.state, rng_before, "Codex R08 leaves session.rng.state bit-identical")
	s.shutdown()


func test_round2_codex_r09_story_no_heal_propagates_to_advisor_trials_and_cache() -> void:
	var gd_fe := _gd_with_fight_engine()
	var s := _session(5311, "tan_tu", gd_fe)
	var c: Character = s.player
	var foe_id: String = s.db.add(
		"people",
		{
			"name": "Thu Phần Các Chủ",
			"alive": true,
			"is_player": false,
			"location_id": c.location_id,
			"home_id": c.location_id,
			"realm_index": c.realm_index,
			"stage": c.stage,
			"level": c.level,
		}
	)
	var spy := _SpyEventResolver.new(s.gd, s.db, s.builds, s.items)
	spy.ratings = s.ratings
	s.resolver = spy

	var ev_heal := {
		"id": "st_a7w_10_2",
		"title": "Tơ Mộ Thu Phần Các",
		"npc_id": foe_id,
		"choices": [
			{
				"label": "Phá lưới tơ hồn",
				"check": {"type": "combat", "enemy": foe_id, "situation": "foreseen", "no_heal": false},
			}
		],
	}
	var ev_no_heal := {
		"id": "st_a7w_10_2",
		"title": "Tơ Mộ Thu Phần Các",
		"npc_id": foe_id,
		"choices": [
			{
				"label": "Phá lưới tơ hồn",
				"check": {"type": "combat", "enemy": foe_id, "situation": "foreseen", "no_heal": true},
			}
		],
	}
	var ev_choice_no_heal := {
		"id": "st_a7w_10_2_ch",
		"title": "Choice-level no_heal",
		"npc_id": foe_id,
		"choices": [
			{
				"label": "Giao chiến",
				"no_heal": true,
				"check": {"type": "combat", "enemy": foe_id, "situation": "foreseen"},
			}
		],
	}

	var snap_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	var p_heal: Dictionary = Advisor.event_choice_preview(s, ev_heal, 0)
	assert_false(bool(spy.last_fight_odds_opts.get("no_heal", true)), "normal fight passes no_heal=false to fight_odds")
	assert_false(bool(p_heal.get("no_heal", true)))

	var p_no_heal: Dictionary = Advisor.event_choice_preview(s, ev_no_heal, 0)
	assert_true(bool(spy.last_fight_odds_opts.get("no_heal", false)), "Codex R09: check.no_heal=true passed to fight_odds")
	assert_true(bool(p_no_heal.get("no_heal", false)), "preview surfaces no_heal=true")
	assert_true(bool(Dictionary(p_no_heal.get("fight_odds", {})).get("no_heal", false)), "fight_odds surfaces no_heal=true")
	assert_true(
		str(p_no_heal.get("preset_hash", "")) != str(p_heal.get("preset_hash", "")),
		"Codex R09: no_heal=true uses distinct cache key & preset_hash (never reuses no_heal=false cache)"
	)

	var p_ch_nh: Dictionary = Advisor.event_choice_preview(s, ev_choice_no_heal, 0)
	assert_true(bool(spy.last_fight_odds_opts.get("no_heal", false)), "Codex R09: choice-level no_heal=true passed to fight_odds")
	assert_true(bool(p_ch_nh.get("no_heal", false)))

	assert_eq(JSON.stringify(s.to_dict(), "", false, true), snap_before, "Codex R09 leaves session.to_dict() bit-identical")
	assert_eq(s.rng.state, rng_before, "Codex R09 leaves session.rng.state bit-identical")
	s.shutdown()


func test_round2_codex_r10_laid_vs_carried_merges_lay_into_active_foreseen_preset() -> void:
	var gd_fe := _gd_with_fight_engine()
	var s := _session(5312, "tan_tu", gd_fe)
	var c: Character = s.player
	c.realm_index = 2
	c.stage = 1
	c.level = 30
	c.linh_thach = 50000
	var diags: Array = Array(Diagrams.cfg(s.gd).get("diagrams", []))
	assert_false(diags.is_empty(), "diagrams catalog available")
	var diag_rec: Dictionary = (diags[0] as Dictionary).duplicate(true)
	var diag_id: String = str(diag_rec.get("id", ""))
	var custom_placement: Array = ["iron-spark"]
	c.known_diagrams = [{"id": diag_id, "level": 2}]
	c.diagram_preset_foreseen = {
		"id": diag_id,
		"level": 2,
		"placement": custom_placement.duplicate(),
		"lay": true,
		"record": diag_rec.duplicate(true),
	}
	var foe_id: String = s.db.add(
		"people",
		{
			"name": "Formation Test Foe",
			"alive": true,
			"is_player": false,
			"location_id": c.location_id,
			"home_id": c.location_id,
			"realm_index": 2,
			"stage": 0,
			"level": 25,
		}
	)
	s.pending_event = {
		"id": "ev_r10_lay_cmp",
		"title": "Laid vs Carried",
		"npc_id": foe_id,
		"choices": [
			{"label": "Giao chiến", "check": {"type": "combat", "enemy": foe_id, "situation": "foreseen"}}
		],
	}
	s._bump_state_revision()

	var snap_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	# Direct `{lay: false}` override MUST merge onto active Foreseen preset (preserving id, record, placement)!
	var opts_carried: Dictionary = Advisor._build_combat_preview_opts(s, {"lay": false})
	var pov_c: Dictionary = Dictionary(opts_carried.get("preset_override", {}))
	assert_eq(str(pov_c.get("id", "")), diag_id, "Codex R10: {lay: false} preserves active Foreseen diagram id")
	assert_eq(int(pov_c.get("level", 0)), 2, "Codex R10: preserves active Foreseen level")
	assert_eq(Array(pov_c.get("placement", [])), custom_placement, "Codex R10: preserves custom placement")
	assert_true(pov_c.get("record", null) is Dictionary and not (pov_c.get("record") as Dictionary).is_empty(), "Codex R10: preserves record")
	assert_false(bool(pov_c.get("lay", true)), "Codex R10: overrides lay to false")

	# Wrapped `{preset_override: {lay: false}}` also merges onto active Foreseen preset!
	var opts_wrapped: Dictionary = Advisor._build_combat_preview_opts(s, {"preset_override": {"lay": false}, "samples": 4})
	var pov_w: Dictionary = Dictionary(opts_wrapped.get("preset_override", {}))
	assert_eq(str(pov_w.get("id", "")), diag_id, "wrapped {lay: false} also preserves active Foreseen diagram id")
	assert_eq(Array(pov_w.get("placement", [])), custom_placement, "wrapped {lay: false} preserves custom placement")

	# End-to-end trial preview: both Laid and Carried compile the active Foreseen diagram (NEVER Plain Row)!
	var prev_laid: Dictionary = Advisor.choice_odds(s, 0, {"lay": true})
	var prev_carried: Dictionary = Advisor.choice_odds(s, 0, {"lay": false})
	assert_eq(str(prev_laid.get("preset_used", "")), diag_id, "Laid preview compiles active Foreseen diagram")
	assert_eq(str(prev_carried.get("preset_used", "")), diag_id, "Codex R10: Carried preview compiles active Foreseen diagram (not Plain Row)")
	var pa_laid: Dictionary = Dictionary(prev_laid.get("preset_a", {}))
	var pa_carried: Dictionary = Dictionary(prev_carried.get("preset_a", {}))
	assert_eq(str(pa_laid.get("id", "")), diag_id)
	assert_eq(str(pa_carried.get("id", "")), diag_id)
	assert_true(bool(pa_laid.get("laid", false)), "Laid preview compiles with laid == true")
	assert_false(bool(pa_carried.get("laid", true)), "Carried preview compiles with laid == false")
	assert_true(
		float(pa_carried.get("share", 1.0)) < float(pa_laid.get("share", 1.0)),
		"Carried share is strictly lower than Laid share"
	)

	assert_eq(JSON.stringify(s.to_dict(), "", false, true), snap_before, "Codex R10 leaves session.to_dict() bit-identical")
	assert_eq(s.rng.state, rng_before, "Codex R10 leaves session.rng.state bit-identical")
	s.shutdown()
