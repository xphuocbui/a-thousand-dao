extends DaoTestSuite
## Wave A Lane A4 verification suite:
## 1. JSON-scaled sect diplomacy costs & war-quest warscore helper (Council P0-8, Opus GP-11).
## 2. Enforcement Hall warnings, formal expulsion, and atonement redemption (Council P0-8, Q3).
## 3. Rule 28 opt-in `tong_chu` head succession opportunity, trial promotion, and 3 Elder/Head levers.
## 4. Scripture Pavilion (`pavilion_manuals_for`) and Sect Treasury (`treasury_stock_for`) catalogs.


func _make_world() -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "pl_hq", "name": "Thiên Xu Phong", "region_id": "r1", "sect_id": "s_tx"})
	db.put("places", {"id": "pl_foe", "name": "Thính Vũ Cốc", "region_id": "r2", "sect_id": "s_tv"})
	db.put("places", {"id": "pl_vas", "name": "Phụ Thuộc Sơn", "region_id": "r1", "sect_id": "s_vas"})
	var s_tx := {
		"id": "s_tx",
		"key": "thien_xu",
		"name": "Thiên Xu Tông",
		"kind": "great",
		"doctrine": "compact_keeper",
		"hq_place_id": "pl_hq",
		"region_id": "r1",
		"leader_id": "npc_head",
		"members": ["npc_head", "npc_elder", "p1"],
		"status": "active",
		"state": "thriving",
		"treasury": 50000.0,
		"levels": {"holdings": 4, "institutions": 5, "military": 4, "trade": 4},
		"dials": {"tax": 2, "expansion": 1, "openness": 3, "war_readiness": 3, "recruitment": 3},
		"relation": {"s_tv": "peace"},
		"attitude": {"s_tv": 0.0},
		"grudge": {"s_tv": 0.0},
		"truce": {},
		"wars": [],
		"lineage_elements": ["tho", "kim"],
	}
	var s_tv := {
		"id": "s_tv",
		"key": "thinh_vu",
		"name": "Thính Vũ Lâu",
		"kind": "great",
		"hq_place_id": "pl_foe",
		"region_id": "r2",
		"leader_id": "npc_foe_head",
		"members": ["npc_foe_head"],
		"status": "active",
		"state": "steady",
		"treasury": 40000.0,
		"levels": {"holdings": 3, "institutions": 3, "military": 4, "trade": 3},
		"dials": {"tax": 2, "expansion": 3, "openness": 1, "war_readiness": 4, "recruitment": 2},
		"relation": {"s_tx": "peace"},
		"attitude": {"s_tx": -10.0},
		"grudge": {"s_tx": 0.0},
		"truce": {},
		"wars": [],
		"compact_breach": 1.6,
		"lineage_elements": ["thuy", "kim"],
	}
	var s_vas := {
		"id": "s_vas",
		"key": "chan_kim",
		"name": "Chân Kim Các",
		"kind": "minor",
		"lord_id": "s_tx",
		"hq_place_id": "pl_vas",
		"region_id": "r1",
		"leader_id": "npc_vas_head",
		"members": ["npc_vas_head"],
		"status": "active",
		"state": "steady",
		"treasury": 8000.0,
		"loyalty": 50.0,
		"loyalty_state": "restless",
		"levels": {"holdings": 2, "institutions": 1, "military": 2, "trade": 2},
		"dials": {"tax": 2, "expansion": 1, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"relation": {},
		"attitude": {},
		"grudge": {},
		"truce": {},
		"wars": [],
		"lineage_elements": ["kim"],
	}
	db.put("sects", s_tx)
	db.put("sects", s_tv)
	db.put("sects", s_vas)
	db.put("people", {
		"id": "npc_head", "name": "Chưởng Môn Cũ", "alive": true, "is_player": false,
		"sect_id": "s_tx", "sect_rank": "tong_chu", "realm_index": 3, "stage": 2,
	})
	db.put("people", {
		"id": "npc_elder", "name": "Trưởng Lão Giáp", "alive": true, "is_player": false,
		"sect_id": "s_tx", "sect_rank": "truong_lao", "realm_index": 3, "stage": 0,
	})
	db.put("people", {
		"id": "npc_foe_head", "name": "Lâu Chủ Địch", "alive": true, "is_player": false,
		"sect_id": "s_tv", "sect_rank": "tong_chu", "realm_index": 3, "stage": 1,
	})
	db.put("people", {
		"id": "npc_vas_head", "name": "Các Chủ Phụ Thuộc", "alive": true, "is_player": false,
		"sect_id": "s_vas", "sect_rank": "tong_chu", "realm_index": 2, "stage": 1,
	})
	var c: Character = TestFixtures.character({"tho": 65, "kim": 60}, 60, 3, 1)
	c.id = "p1"
	c.name = "Lý Trường Thanh"
	c.sect_id = "s_tx"
	c.sect_rank = "truong_lao"
	c.location_id = "pl_hq"
	c.linh_thach = 20000
	db.put("people", {
		"id": "p1", "name": c.name, "alive": true, "is_player": true,
		"sect_id": "s_tx", "sect_rank": "truong_lao", "realm_index": 3, "stage": 1,
		"linh_can": c.linh_can.to_dict(), "linh_thach": float(c.linh_thach),
	})
	# Seed WorldEconomy markets so MoneyLedger transfers and gap == 0 reconciliation run for real.
	db.put(WorldEconomy.TABLE, {"id": "mk_s_tx", "sect_id": "s_tx", "pool": 10000.0})
	db.put(WorldEconomy.TABLE, {"id": "mk_s_tv", "sect_id": "s_tv", "pool": 10000.0})
	var sm := SectMembers.new(gd, db)
	var mrec: Dictionary = sm.record("s_tx", "p1")
	mrec["standing"] = 70.0
	mrec["contribution"] = 5000
	db.put(SectMembers.TABLE, mrec)
	return {"gd": gd, "db": db, "sm": sm, "player": c, "s_tx": s_tx, "s_tv": s_tv, "s_vas": s_vas}


func test_json_scaled_diplomacy_costs_and_war_quest_warscore_helper() -> void:
	var w: Dictionary = _make_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var sm: SectMembers = w.sm
	var p: Character = w.player

	# 1) Realm/rank scaling prevents flat 120 LT rally at Nguyên Anh and enforces 4-season CD
	var p_low: Character = TestFixtures.character({"tho": 50}, 50, 0, 0)
	p_low.sect_rank = "noi_mon"
	var c_low: Dictionary = SectPolitics.diplomacy_costs(gd, SectPolitics.DIPLOMACY_ACTION_RALLY, p_low)
	var c_high: Dictionary = SectPolitics.diplomacy_costs(gd, SectPolitics.DIPLOMACY_ACTION_RALLY, p)
	assert_eq(int(c_low.stone_cost), 120, "realm 0 noi_mon base rally cost == 120 LT")
	assert_eq(int(c_low.cooldown_seasons), 4, "rally cooldown raised from 2 -> 4 seasons in JSON")
	assert_true(int(c_high.stone_cost) >= 600, "Nguyên Anh Elder rally cost scales well above flat 120 LT: %d" % int(c_high.stone_cost))

	# 2) Open war and test apply_war_quest_warscore by both sect key and sect id, clamping cleanly
	db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{
			"id": "w_test_1",
			"a": "s_tx",
			"d": "s_tv",
			"ws": 10,
			"w_a": 5.0,
			"w_d": 20.0,
			"goal": {"kind": "site", "name": "Border Site", "threshold": 30},
		}],
	})
	var r1: Dictionary = SectPolitics.apply_war_quest_warscore(db, "thien_xu", 12, null)
	assert_true(bool(r1.ok), "apply_war_quest_warscore resolves sect key 'thien_xu'")
	assert_eq(str(r1.war_id), "w_test_1")
	assert_eq(int(r1.delta_applied), 12)
	assert_eq(int(r1.new_ws), 22)

	# Clamp at +threshold (30)
	var r2: Dictionary = SectPolitics.apply_war_quest_warscore(db, "s_tx", 25, {"war_id": "w_test_1"})
	assert_true(bool(r2.ok))
	assert_eq(int(r2.delta_applied), 8, "clamped delta == 8 (22 -> 30)")
	assert_eq(int(r2.new_ws), 30, "clamped at +threshold")

	# Defender perspective ('thinh_vu') shifts warscore in defender's favor
	var r3: Dictionary = SectPolitics.apply_war_quest_warscore(db, "thinh_vu", 10, {"opponent_id": "thien_xu"})
	assert_true(bool(r3.ok))
	assert_eq(int(r3.old_ws), -30)
	assert_eq(int(r3.new_ws), -20, "defender relative warscore improves from -30 to -20")

	# rally_war_banner deducts JSON-scaled stone cost and applies 4-season cooldown
	var s_tx: Dictionary = db.get_record("sects", "s_tx")
	s_tx["wars"] = ["s_tv"]
	s_tx["relation"]["s_tv"] = "war"
	db.put("sects", s_tx)
	var s_tv: Dictionary = db.get_record("sects", "s_tv")
	s_tv["wars"] = ["s_tx"]
	s_tv["relation"]["s_tx"] = "war"
	db.put("sects", s_tv)
	var lt_before: int = p.linh_thach
	var r_rally: Dictionary = SectPolitics.rally_war_banner(gd, db, sm, p, "s_tv", 1200, 0)
	assert_true(bool(r_rally.ok), "rally_war_banner succeeds: %s" % str(r_rally))
	assert_eq(lt_before - p.linh_thach, int(c_high.stone_cost), "rally deducted JSON-scaled stones")
	assert_eq(int(r_rally.cooldown_seasons), 4, "rally reports 4-season cooldown")
	var r_cd: Dictionary = SectPolitics.rally_war_banner(gd, db, sm, p, "s_tv", 1200, 3)
	assert_false(bool(r_cd.ok), "rally still on cooldown 3 seasons later")
	assert_eq(int(r_cd.cooldown_left), 1, "1 season left on 4-season cooldown")


func test_enforcement_hall_warning_expulsion_and_atonement() -> void:
	var w: Dictionary = _make_world()
	var db: WorldDB = w.db
	var sm: SectMembers = w.sm
	var p: Character = w.player

	# 1) Standing < -25 triggers formal enforcement_warning
	sm.record("s_tx", p.id)["standing"] = -30.0
	var warn_res: Dictionary = sm.evaluate_enforcement(p, {"season_idx": 100})
	assert_eq(str(warn_res.status), "warning")
	assert_true(bool(warn_res.warning))
	assert_false(bool(warn_res.expelled))
	assert_true(sm.has_enforcement_warning("s_tx", p.id), "enforcement_warning flag recorded")
	assert_eq(p.sect_id, "s_tx", "warning does not expel member")

	# 2) Standing < -50 triggers formal expulsion
	sm.record("s_tx", p.id)["standing"] = -55.0
	var exp_res: Dictionary = sm.evaluate_enforcement(p, {"season_idx": 100, "year": 1200, "season": 0})
	assert_eq(str(exp_res.status), "expelled")
	assert_true(bool(exp_res.expelled))
	assert_true(sm.is_expelled("s_tx", p.id), "expelled_from_sect recorded")
	assert_eq(p.sect_id, "", "sect_id stripped")
	assert_eq(p.sect_rank, "", "sect_rank stripped")
	assert_eq(sm.contribution("s_tx", p.id), 0, "contribution stripped on expulsion")
	assert_false(Array(db.get_record("sects", "s_tx").members).has(p.id), "removed from sect.members")
	var rejoin_blocked: Dictionary = sm.can_join(p, db.get_record("sects", "s_tx"))
	assert_false(bool(rejoin_blocked.ok), "expelled cultivator cannot rejoin before atonement")

	# 3) Atonement blocked during cooldown, succeeds after cooldown
	var atone_early: Dictionary = sm.atone_expulsion(p, "s_tx", 104, 1201, 0)
	assert_false(bool(atone_early.ok))
	assert_eq(str(atone_early.reason), "cooldown")
	var info: Dictionary = sm.atonement_info(p, "s_tx", 108)
	assert_true(bool(info.can_atone), "atonement opens after 8-season cooldown")
	var ledger := MoneyLedger.new(db, p)
	ledger.open_season()
	var lt_before: int = p.linh_thach
	var tr_before: float = float(db.get_record("sects", "s_tx").treasury)
	var atone_ok: Dictionary = sm.atone_expulsion(p, "s_tx", 108, 1202, 0)
	assert_true(bool(atone_ok.ok), "atonement succeeds: %s" % str(atone_ok))
	assert_false(sm.is_expelled("s_tx", p.id), "expelled_from_sect cleared")
	assert_eq(lt_before - p.linh_thach, int(info.stone_cost), "atonement stone cost paid")
	assert_near(float(db.get_record("sects", "s_tx").treasury) - tr_before, float(info.stone_cost), 1e-6, "sect treasury credited")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.01, "MoneyLedger conserved on atonement (gap == 0)")
	var expect_st: float = maxf(sm.recruit_line(db.get_record("sects", "s_tx")), 0.0)
	assert_near(sm.standing("s_tx", p.id), expect_st, 1e-6, "standing reset to max(recruit_line, 0) after atonement")
	var rejoin_ok: Dictionary = sm.can_join(p, db.get_record("sects", "s_tx"))
	assert_true(bool(rejoin_ok.ok), "atoned cultivator can rejoin sect: %s" % str(rejoin_ok))

	# 4) Witnessed same-sect murder triggers immediate expulsion even at positive standing
	p.sect_id = "s_tx"
	p.sect_rank = "noi_mon"
	sm.record("s_tx", p.id)["standing"] = 50.0
	var murder_res: Dictionary = sm.evaluate_enforcement(
		p, {"witnessed_sect_murder": true, "season_idx": 120, "year": 1205, "season": 0}
	)
	assert_eq(str(murder_res.status), "expelled")
	assert_true(sm.is_expelled("s_tx", p.id), "witnessed murder triggers immediate expulsion")
	assert_eq(str(murder_res.reason), "witnessed_sect_murder")
	assert_eq(p.sect_id, "", "sect stripped on witnessed murder")


func test_rule28_opt_in_head_succession_and_three_strategic_levers() -> void:
	var w: Dictionary = _make_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var sm: SectMembers = w.sm
	var p: Character = w.player

	# Authored chan_truyen rank maps cleanly to noi_mon on player ladder
	assert_eq(SectMembers.canonical_ladder_rank("chan_truyen"), "noi_mon")
	assert_eq(sm.next_rank("chan_truyen"), "truong_lao")

	# 1) Living head cannot be silently deposed via promote_to_head without open succession or allow_challenge_incumbent
	var s_tx_pre: Dictionary = db.get_record("sects", "s_tx")
	var blocked_depose: Dictionary = SectMembers.promote_to_head(p, s_tx_pre, db, gd, {"year": 1200, "season": 0})
	assert_false(bool(blocked_depose.ok), "cannot silently depose living head without open succession or allow_challenge_incumbent")

	# 2) When sitting head dies, Inheritance.settle_sect_leader picks NPC caretaker (never forces player)
	#    AND records pending_head_succession opt-in opportunity for eligible player Elder
	var now_s: int = MapChange.abs_season(1200, 0, gd)
	var dead_head: Dictionary = db.get_record("people", "npc_head")
	dead_head["alive"] = false
	db.put("people", dead_head)
	var npc_heir: String = Inheritance.settle_sect_leader(gd, db, dead_head, null, null, now_s)
	assert_eq(npc_heir, "npc_elder", "NPC Elder becomes interim caretaker; player not forced")
	var s_tx: Dictionary = db.get_record("sects", "s_tx")
	assert_true(s_tx.has("pending_head_succession"), "pending_head_succession opportunity recorded")
	var opp: Dictionary = Dictionary(s_tx.get("pending_head_succession", {}))
	assert_eq(str(opp.player_id), "p1")
	assert_eq(str(opp.contender_id), "npc_elder")
	assert_eq(str(opp.status), "open")
	assert_eq(int(opp.expires_season), now_s + 4, "expires_season set from real season_idx")

	# Expired succession window is rejected
	var chk_expired: Dictionary = SectMembers.can_challenge_for_head(p, s_tx, gd, db, now_s + 5)
	assert_false(bool(chk_expired.ok), "expired head succession window rejected")

	# 3) Failed head trial deducts 50% contribution, -10 standing, and sets 6-season cooldown
	var cp_before_loss: int = sm.contribution("s_tx", p.id)
	var st_before_loss: float = sm.standing("s_tx", p.id)
	var fail_trial: Dictionary = SectMembers.resolve_head_trial(p, s_tx, db, gd, false, {"season_idx": now_s})
	assert_true(bool(fail_trial.ok) and not bool(fail_trial.won))
	assert_eq(cp_before_loss - sm.contribution("s_tx", p.id), 750, "failed trial deducts 50% trial contribution (750)")
	assert_near(st_before_loss - sm.standing("s_tx", p.id), 10.0, 1e-6, "failed trial deducts 10 standing")
	var chk_cd: Dictionary = SectMembers.can_challenge_for_head(p, db.get_record("sects", "s_tx"), gd, db, now_s + 2, {"allow_challenge_incumbent": true})
	assert_false(bool(chk_cd.ok), "challenge cooldown blocks spam for 6 seasons")

	# Re-open opportunity after cooldown and restore standing to test winning promotion cleanly
	sm.record("s_tx", p.id)["standing"] = 70.0
	var promo_s: int = now_s + 6
	s_tx = db.get_record("sects", "s_tx")
	Inheritance.record_head_succession_opportunity(gd, db, s_tx, "npc_head", "npc_elder", "head_died", promo_s)
	db.put("sects", s_tx)
	var chk: Dictionary = SectMembers.can_challenge_for_head(p, s_tx, gd, db, promo_s)
	assert_true(bool(chk.ok), "eligible Elder passes can_challenge_for_head: %s" % str(chk))
	assert_true(bool(chk.open_succession))
	assert_eq(str(chk.contender_id), "npc_elder")

	var promo: Dictionary = SectMembers.promote_to_head(p, s_tx, db, gd, {"year": 1201, "season": 2, "season_idx": promo_s})
	assert_true(bool(promo.ok), "promote_to_head succeeds: %s" % str(promo))
	assert_eq(p.sect_rank, "tong_chu", "player promoted to tong_chu")
	assert_eq(str(db.get_record("sects", "s_tx").leader_id), "p1", "sect leader_id updated to player")
	assert_false(db.get_record("sects", "s_tx").has("pending_head_succession"), "pending opportunity cleared")
	assert_eq(str(db.get_record("people", "npc_elder").authored_rank), "retired_head", "former interim head stepped down cleanly")

	# 4) Lever 1: lever_vassal_decree (soothe + press + cooldown + treasury conservation + chronicle text_key)
	var press_res: Dictionary = SectPolitics.lever_vassal_decree(db, p, "chan_kim", "press", gd, 1200, 0)
	assert_true(bool(press_res.ok), "lever_vassal_decree press succeeds: %s" % str(press_res))
	var press_ev: Dictionary = db.get_record("events", str(press_res.event_id))
	assert_eq(str(Dictionary(press_ev.get("data", {})).get("text_key", "")), "history.sect_lever_vassal_press")
	var trib: float = float(press_res.tribute_collected)
	assert_true(trib > 0.0, "press extracted positive tribute")
	assert_near(float(db.get_record("sects", "s_vas").treasury), 8000.0 - trib, 1e-6, "vassal treasury debited")
	assert_near(float(db.get_record("sects", "s_tx").treasury), 50000.0 + trib, 1e-6, "lord treasury credited symmetrically")
	assert_near(float(db.get_record("sects", "s_vas").loyalty), 35.0, 1e-6, "vassal loyalty decreased by 15")
	# Cooldown blocks immediate second decree
	var cd_decree: Dictionary = SectPolitics.lever_vassal_decree(db, p, "chan_kim", "soothe", gd, 1200, 1)
	assert_false(bool(cd_decree.ok))
	assert_eq(str(cd_decree.reason), "cooldown")
	# After cooldown, soothe raises loyalty
	var soothe_res: Dictionary = SectPolitics.lever_vassal_decree(db, p, "chan_kim", "soothe", gd, 1201, 0)
	assert_true(bool(soothe_res.ok), "lever_vassal_decree soothe succeeds after cooldown: %s" % str(soothe_res))
	var soothe_ev: Dictionary = db.get_record("events", str(soothe_res.event_id))
	assert_eq(str(Dictionary(soothe_ev.get("data", {})).get("text_key", "")), "history.sect_lever_vassal_soothe")
	assert_near(float(db.get_record("sects", "s_vas").loyalty), 50.0, 1e-6, "vassal loyalty raised by 15")

	# 5) Lever 2: lever_nudge_dial (respects Compact Keeper expansion_max == 1 bound and persists dial_bias across _set_dials)
	var blocked_exp: Dictionary = SectPolitics.lever_nudge_dial(db, p, "expansion", 1, gd, 1200, 0)
	assert_false(bool(blocked_exp.ok), "Compact Keeper expansion capped at expansion_max (1)")
	assert_eq(str(blocked_exp.reason), "dial_at_bound")
	var nudge_ok: Dictionary = SectPolitics.lever_nudge_dial(db, p, "openness", 1, gd, 1200, 0)
	assert_true(bool(nudge_ok.ok), "lever_nudge_dial openness +1 succeeds: %s" % str(nudge_ok))
	assert_eq(int(db.get_record("sects", "s_tx").dials.openness), 4)
	assert_true(Dictionary(db.get_record("sects", "s_tx").get("dial_bias", {})).has("openness"), "dial_bias persisted on sect")
	var nudge_ev: Dictionary = db.get_record("events", str(nudge_ok.event_id))
	assert_eq(str(Dictionary(nudge_ev.get("data", {})).get("text_key", "")), "history.sect_lever_nudge_dial")
	SectPolitics._season_key = MapChange.abs_season(1200, 1, gd)
	SectPolitics._set_dials(gd, db, {"s_tx": 1000.0, "s_tv": 1000.0, "s_vas": 200.0}, [db.get_record("sects", "s_tx")], [db.get_record("sects", "s_tx")])
	assert_true(int(db.get_record("sects", "s_tx").dials.openness) >= 3, "dial_bias holds nudged openness across season tick")

	# 6) Lever 3: lever_petition_thien_xu (guards minor sects, war/truce, breach >= 1.5, logs text_key)
	var pet_minor: Dictionary = SectPolitics.lever_petition_thien_xu(db, p, "chan_kim", gd, 1200, 0)
	assert_false(bool(pet_minor.ok), "petition rejects minor sect target")
	assert_eq(str(pet_minor.reason), "not_great_sect")
	var tv_rec: Dictionary = db.get_record("sects", "s_tv")
	tv_rec["compact_breach"] = 1.0
	db.put("sects", tv_rec)
	var pet_low: Dictionary = SectPolitics.lever_petition_thien_xu(db, p, "thinh_vu", gd, 1200, 0)
	assert_false(bool(pet_low.ok), "petition rejects target with compact_breach < 1.5")
	assert_eq(str(pet_low.reason), "insufficient_breach")
	tv_rec["compact_breach"] = 1.6
	tv_rec["relation"]["s_tx"] = "truce"
	db.put("sects", tv_rec)
	var pet_truce: Dictionary = SectPolitics.lever_petition_thien_xu(db, p, "thinh_vu", gd, 1200, 0)
	assert_false(bool(pet_truce.ok), "petition rejects target under truce with Thiên Xu")
	assert_eq(str(pet_truce.reason), "under_truce")
	tv_rec["relation"]["s_tx"] = "peace"
	db.put("sects", tv_rec)
	var pet_ok: Dictionary = SectPolitics.lever_petition_thien_xu(db, p, "thinh_vu", gd, 1200, 0)
	assert_true(bool(pet_ok.ok), "petition succeeds at compact_breach == 1.6: %s" % str(pet_ok))
	assert_true(bool(pet_ok.enforcement_primed), "boosted compact_breach >= 2.0 primes enforcement")
	assert_true(float(db.get_record("sects", "s_tv").compact_breach) >= 2.0)
	var pet_ev: Dictionary = db.get_record("events", str(pet_ok.event_id))
	assert_eq(str(Dictionary(pet_ev.get("data", {})).get("text_key", "")), "history.sect_lever_petition_thien_xu")

	# 7) Sitting tong_chu leaving vacates leader_id and appoints eligible NPC successor
	var leave_res: Dictionary = sm.leave(p, false, promo_s + 1)
	assert_true(bool(leave_res.ok), "sitting tong_chu leaves sect")
	assert_eq(str(db.get_record("sects", "s_tx").leader_id), "npc_elder", "vacated tong_chu seat settled to living NPC successor")


func test_pavilion_manuals_and_treasury_catalog_helpers() -> void:
	var w: Dictionary = _make_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var p: Character = w.player
	var s_tx: Dictionary = db.get_record("sects", "s_tx")

	# 1) Scripture Pavilion (`pavilion_manuals_for`)
	var pav: Array = SectMembers.pavilion_manuals_for(p, s_tx, gd, db)
	assert_true(pav.size() > 0, "Thiên Xu Scripture Pavilion lists authored Công Pháp manuals")
	for raw_e in pav:
		var e: Dictionary = raw_e as Dictionary
		assert_true(str(e.tech_id) != "", "entry has tech_id")
		assert_true(int(e.contribution_cost) > 0, "entry has positive contribution cost")
		assert_true(e.manual is Dictionary and str((e.manual as Dictionary).get("kind", "")) == "cong_phap")
		if str(e.required_rank) in ["ngoai_mon", "noi_mon", "truong_lao"]:
			assert_true(bool(e.eligible), "Elder with 70 standing eligible for %s" % str(e.tech_id))
			assert_true(bool(e.can_acquire), "Elder with 5000 contrib can acquire %s" % str(e.tech_id))

	# Outer disciple with 0 standing sees higher-rank manuals locked
	var p_out: Character = TestFixtures.character({"tho": 40}, 50, 0, 0)
	p_out.id = "p_out"
	p_out.sect_id = "s_tx"
	p_out.sect_rank = "ngoai_mon"
	var pav_out: Array = SectMembers.pavilion_manuals_for(p_out, s_tx, gd, db)
	var found_locked: bool = false
	for raw_e in pav_out:
		var e: Dictionary = raw_e as Dictionary
		if str(e.required_rank) == "truong_lao":
			assert_false(bool(e.rank_ok), "outer disciple cannot access truong_lao manual")
			found_locked = true
	assert_true(found_locked, "at least one truong_lao manual locked for outer disciple")

	# 2) Sect Treasury (`treasury_stock_for`): deterministic, 3-6 slots, all 4 categories, contrib + LT costs
	var st_a1: Array = SectEconomy.treasury_stock_for(s_tx, 100, gd)
	var st_a2: Array = SectEconomy.treasury_stock_for(s_tx, 100, gd)
	assert_true(st_a1.size() >= 3 and st_a1.size() <= 6, "great sect stock size in 3..6: %d" % st_a1.size())
	assert_eq(st_a1.size(), st_a2.size(), "deterministic stock count for same season")
	for i in st_a1.size():
		assert_eq(str((st_a1[i] as Dictionary).template), str((st_a2[i] as Dictionary).template), "deterministic slot %d" % i)
		assert_true(int((st_a1[i] as Dictionary).contribution_cost) > 0, "treasury slot requires contribution")
		assert_true(int((st_a1[i] as Dictionary).stone_cost) > 0, "treasury slot requires linh thach")
	var cats := {}
	for raw_s in st_a1:
		cats[str((raw_s as Dictionary).category)] = true
	assert_true(cats.has("specialty_herb"), "includes sect-specialty herb")
	assert_true(cats.has("cleansing_pill"), "includes cleansing/respec pill")
	assert_true(cats.has("refining_material"), "includes refining material")
	assert_true(cats.has("breakthrough_ingredient"), "includes breakthrough sub-ingredient")

	# Minor sect also stays within 3..6 slots, and NO breakthrough main herb EVER leaks across seasons
	var barred_main: Array = Market.breakthrough_main_herbs(gd)
	var saw_tay_mach: bool = false
	for s_i in range(100, 148):
		for sect_rec in [s_tx, db.get_record("sects", "s_vas")]:
			for raw_slot in SectEconomy.treasury_stock_for(sect_rec, s_i, gd):
				var sl: Dictionary = raw_slot as Dictionary
				var tpl_id: String = str(sl.get("template", ""))
				assert_false(barred_main.has(tpl_id), "treasury never leaks breakthrough main herb: %s" % tpl_id)
				if tpl_id == "tay_mach_dan":
					saw_tay_mach = true
	assert_true(saw_tay_mach, "tay_mach_dan appears in sect treasury cleansing_pills rotation")
	var s_vas: Dictionary = db.get_record("sects", "s_vas")
	var st_minor: Array = SectEconomy.treasury_stock_for(s_vas, 100, gd)
	assert_true(st_minor.size() >= 3 and st_minor.size() <= 6, "minor sect stock size in 3..6: %d" % st_minor.size())


# === War-Front Quests, Elder Diplomacy & High-Realm Prelude Hooks ===

const _WAR_QUEST_IDS := [
	"qt_p3_war_vanguard_skirmish",
	"qt_p3_war_supply_interception",
	"qt_p3_war_formation_sabotage",
	"qt_p3_war_banner_scouting",
	"qt_p3_war_wounded_rescue",
	"qt_p3_war_stone_requisition",
	"qt_p3_war_champion_duel",
	"qt_p3_war_fortress_array",
]


func test_fp72_war_quests_and_elder_diplomacy_actions() -> void:
	var gd: GameData = game_data()
	var tpls: Array = Array(gd.file("quest_templates").get("templates", []))
	var by_id: Dictionary = {}
	for raw in tpls:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("id", ""))] = raw
	for qid in _WAR_QUEST_IDS:
		assert_true(by_id.has(qid), "quest_templates.json contains %s" % qid)
		assert_true(bool(Dictionary(by_id[qid]).get("requires_sect_war", false)), "%s requires_sect_war == true" % qid)

	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := track_session(TestFixtures.cached_small_session(7272, {"name": "Chiến Tướng", "origin": "tan_tu", "mode": "roll"}, false, llm, null, Achievements.new(gd, AchievementStore.new(""))))

	var great_sects: Array = []
	for srec in s.db.all("sects"):
		if str((srec as Dictionary).get("status", "active")) == "active" and str((srec as Dictionary).get("kind", "")) == "great":
			great_sects.append(srec)
	assert_true(great_sects.size() >= 2, "at least 2 active great sects in seeded world")
	var my_sect: Dictionary = great_sects[0] as Dictionary
	var foe_sect: Dictionary = great_sects[1] as Dictionary
	var my_sid: String = str(my_sect.id)
	var foe_sid: String = str(foe_sect.id)

	s.player.sect_id = my_sid
	s.player.sect_rank = "truong_lao"
	s.player.linh_thach = 5000
	s.player.realm_index = 2
	s.sync_player()
	var sm := SectMembers.new(gd, s.db)
	var mrec: Dictionary = sm.record(my_sid, s.player.id)
	mrec["contribution"] = 2000
	s.db.put(SectMembers.TABLE, mrec)

	# Peacetime: ensure no active wars for my_sect
	s.db.put("world", {"id": SectPolitics.WARS, "wars": []})
	var rel_my: Dictionary = Dictionary(my_sect.get("relation", {})).duplicate(true)
	var rel_foe: Dictionary = Dictionary(foe_sect.get("relation", {})).duplicate(true)
	rel_my[foe_sid] = "peace"
	rel_foe[my_sid] = "peace"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)
	assert_false(s.is_player_sect_at_war(), "peacetime: player sect is not at war")
	assert_true(s.eligible_war_quest_templates().is_empty(), "peacetime: no war-front templates eligible")

	var pact_res: Dictionary = s.sect_diplomacy_action({"action": "send_pact_envoy", "target_sect_id": foe_sid})
	assert_true(bool(pact_res.get("ok", false)), "Elder can send_pact_envoy at peace: %s" % str(pact_res))

	# Wartime: open a canonical SectPolitics war between my_sect and foe_sect
	rel_my[foe_sid] = "war"
	rel_foe[my_sid] = "war"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)
	s.db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{
			"id": "w_fp72_test",
			"a": my_sid,
			"d": foe_sid,
			"ws": 12,
			"w_a": 10.0,
			"w_d": 35.0,
			"goal": {"kind": "border", "name": "Border Clash", "threshold": 30},
		}],
	})
	assert_true(s.is_player_sect_at_war(), "wartime: player sect is at war")
	assert_true(s.eligible_war_quest_templates().size() > 0, "wartime: war-front templates become eligible")

	var sect_view: Dictionary = GameQuery.sect(s)
	var diplo: Dictionary = Dictionary(sect_view.get("diplomacy", {}))
	assert_true(Array(diplo.get("actions", [])).size() > 0, "GameQuery.sect().diplomacy.actions populated")

	var rally_res: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_true(bool(rally_res.get("ok", false)), "Elder can rally_war_banner during war: %s" % str(rally_res))
	assert_eq(int(rally_res.get("contribution_gain", 0)), 40, "rally_war_banner awards 40 contribution (4:1 stone economy)")

	# Cooldown prevents immediate second rally in same season
	var rally_dup: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_false(bool(rally_dup.get("ok", false)), "rally_war_banner enforces seasonal cooldown")

	var truce_res: Dictionary = s.sect_diplomacy_action({"action": "propose_truce", "target_sect_id": foe_sid})
	assert_true(bool(truce_res.get("ok", false)), "Elder can propose_truce during war: %s" % str(truce_res))
	s.shutdown()


func test_fp72_peacetime_blocks_war_templates_quota_and_rally_guards() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := track_session(TestFixtures.cached_small_session(7273, {"name": "Kiểm Chiến", "origin": "tan_tu", "mode": "roll"}, false, llm, null, Achievements.new(gd, AchievementStore.new(""))))

	var great_sects: Array = []
	for srec in s.db.all("sects"):
		if str((srec as Dictionary).get("status", "active")) == "active" and str((srec as Dictionary).get("kind", "")) == "great":
			great_sects.append(srec)
	assert_true(great_sects.size() >= 2, "at least 2 active great sects")
	var my_sect: Dictionary = great_sects[0] as Dictionary
	var foe_sect: Dictionary = great_sects[1] as Dictionary
	var my_sid: String = str(my_sect.id)
	var foe_sid: String = str(foe_sect.id)
	var hq_place_id: String = str(my_sect.get("hq_place_id", ""))
	assert_true(hq_place_id != "" and s.db.has_record("places", hq_place_id), "my_sect has valid hq_place_id")

	s.player.sect_id = my_sid
	s.player.sect_rank = "truong_lao"
	s.player.linh_thach = 5000
	s.player.realm_index = 2
	# Move player away from HQ to verify offer_sect_war_quest defaults to HQ place
	for pl in s.db.all("places"):
		var pid: String = str((pl as Dictionary).get("id", ""))
		if pid != "" and pid != hq_place_id:
			s.player.location_id = pid
			break
	s.sync_player()

	# 1. Peacetime truce/pact fact (classified as fact_kind == "war") must NEVER match requires_sect_war templates
	s.db.put("world", {"id": SectPolitics.WARS, "wars": []})
	var rel_my: Dictionary = Dictionary(my_sect.get("relation", {})).duplicate(true)
	var rel_foe: Dictionary = Dictionary(foe_sect.get("relation", {})).duplicate(true)
	rel_my[foe_sid] = "peace"
	rel_foe[my_sid] = "peace"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)

	var war_only_tpls: Array = []
	for raw_t in Array(gd.file("quest_templates").get("templates", [])):
		if raw_t is Dictionary and bool((raw_t as Dictionary).get("requires_sect_war", false)):
			war_only_tpls.append(raw_t)
	assert_eq(war_only_tpls.size(), 8, "8 war-front templates loaded")
	var truce_fact := {
		"id": "ev_peacetime_truce_fact",
		"type": "truce",
		"year": s.year,
		"season": s.season,
		"people": [],
		"sects": [my_sid, foe_sid],
		"places": [hq_place_id],
		"data": {"sect_id": my_sid, "adversary_id": foe_sid},
	}
	var peace_offer: Dictionary = s.quests.offer_from_sect(
		s.player, s.sheet(), my_sid, hq_place_id, s.seed_value, s.season_index(),
		{"templates": war_only_tpls, "source_fact": truce_fact}
	)
	assert_false(bool(peace_offer.get("ok", false)), "peacetime truce/pact fact must never generate qt_p3_war_*")
	assert_eq(str(peace_offer.get("reason", "")), "no_matching_template", "war templates skipped in peacetime")

	# 2. Wartime auto-offer: does NOT consume offers_per_season quota, uses HQ place & stable per-war fact_id
	rel_my[foe_sid] = "war"
	rel_foe[my_sid] = "war"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)
	s.db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{
			"id": "w_fp72_quota_test",
			"a": my_sid,
			"d": foe_sid,
			"ws": 26,
			"w_a": 10.0,
			"w_d": 35.0,
			"goal": {"kind": "border", "name": "Border Clash", "threshold": 30},
		}],
	})

	var s_idx: int = s.season_index()
	var skey: String = "%s|%d" % [s.player.id, s_idx]
	var used_before: int = int(Dictionary(s.quests._meta().get("season_offers", {})).get(skey, 0))
	var war_offer: Dictionary = s.offer_sect_war_quest()
	assert_true(bool(war_offer.get("ok", false)), "wartime offer_sect_war_quest succeeds: %s" % str(war_offer))
	var q: Dictionary = Dictionary(war_offer.get("quest", {}))
	assert_eq(str(q.get("place_id", "")), hq_place_id, "war quest defaults to sect HQ place_id")
	assert_eq(
		str(q.get("source_fact_id", "")),
		"war_front_w_fp72_quota_test_s%d" % s_idx,
		"war quest uses season-suffixed per-war source_fact.id"
	)
	var used_after: int = int(Dictionary(s.quests._meta().get("season_offers", {})).get(skey, 0))
	assert_eq(used_after, used_before, "war quest auto-offer does not burn offers_per_season quota")

	# Duplicate simultaneous war-front offer for the same war is suppressed while one is offered
	var dup_active: Dictionary = s.offer_sect_war_quest()
	assert_false(bool(dup_active.get("ok", false)), "duplicate simultaneous war quest offer is blocked")
	assert_eq(str(dup_active.get("reason", "")), "war_quest_already_active", "duplicate offer reports war_quest_already_active")

	# Declining enforces the 2-season re-offer cooldown for the war key
	var dec_res: Dictionary = s.quests.decline(str(q.get("id", "")), s_idx, s.year)
	assert_true(bool(dec_res.get("ok", false)), "declining offered war quest succeeds")
	var reoffer_res: Dictionary = s.offer_sect_war_quest()
	assert_false(bool(reoffer_res.get("ok", false)), "declined war quest respects 2-season re-offer cooldown")
	assert_eq(str(reoffer_res.get("reason", "")), "war_quest_cooldown", "declined re-offer reports war_quest_cooldown")

	# After 2 seasons, a new war-front quest can be offered, completed, and another offered 2 seasons later in the same war
	s.season += 2
	if s.season >= 4:
		s.year += int(s.season / 4)
		s.season = s.season % 4
	var war_offer_2: Dictionary = s.offer_sect_war_quest()
	assert_true(bool(war_offer_2.get("ok", false)), "second war quest offered after cooldown: %s" % str(war_offer_2))
	var q2: Dictionary = Dictionary(war_offer_2.get("quest", {}))
	var end_res: Dictionary = s.quests._end_quest(s.player, q2, "completed", s.year, s.season_index(), {})
	assert_true(bool(end_res.get("ok", false)), "completing second war quest succeeds")
	var immediate_after_complete: Dictionary = s.offer_sect_war_quest()
	assert_false(bool(immediate_after_complete.get("ok", false)), "completed war quest enforces 2-season cooldown")
	s.season += 2
	if s.season >= 4:
		s.year += int(s.season / 4)
		s.season = s.season % 4
	var war_offer_3: Dictionary = s.offer_sect_war_quest()
	assert_true(
		bool(war_offer_3.get("ok", false)),
		"a subsequent war-front quest can still be offered during the same war after completing one: %s" % str(war_offer_3)
	)

	# 3. rally_war_banner clamps warscore to [-threshold, threshold] and rejects inactive opponent
	var rally_clamp: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_true(bool(rally_clamp.get("ok", false)), "rally_war_banner succeeds near threshold")
	assert_eq(int(rally_clamp.get("warscore", 0)), 30, "rally_war_banner clamps warscore at +threshold (30)")

	# Mark opponent collapsed and clear cooldown to verify inactive opponent guard
	my_sect = s.db.get_record("sects", my_sid)
	my_sect["diplo_cd"] = {}
	s.db.put("sects", my_sect)
	foe_sect = s.db.get_record("sects", foe_sid)
	foe_sect["status"] = "collapsed"
	s.db.put("sects", foe_sect)
	var rally_dead: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_false(bool(rally_dead.get("ok", false)), "rally_war_banner rejects collapsed opponent sect")
	s.shutdown()


func test_fp74_prelude_hooks_high_realm_pulses_and_pinnacle_ascension_hook() -> void:
	var gd: GameData = game_data()
	var eh_file: Dictionary = gd.file("events_hooks")
	var hooks: Array = Array(eh_file.get("templates", []))
	var prelude_n: int = 0
	var pinnacle_ev: Dictionary = {}
	for raw in hooks:
		if not (raw is Dictionary):
			continue
		var h: Dictionary = raw as Dictionary
		var hid: String = str(h.get("id", ""))
		if hid.begins_with("ev_hook_p3_prelude_"):
			prelude_n += 1
		if hid == "ev_hook_pinnacle_hoa_than_110":
			pinnacle_ev = h
	assert_eq(prelude_n, 14, "14 FP-74a world-flag prelude hooks authored")
	assert_false(pinnacle_ev.is_empty(), "ev_hook_pinnacle_hoa_than_110 exists")
	var p_choices: Array = Array(pinnacle_ev.get("choices", []))
	var asc_idx: int = -1
	for ci in p_choices.size():
		for fx in Array(Dictionary((p_choices[ci] as Dictionary).get("success", {})).get("effects", [])):
			if str((fx as Dictionary).get("type", "")) == "ascend_upper_realm":
				asc_idx = ci
	assert_eq(asc_idx, p_choices.size() - 1, "ev_hook_pinnacle_hoa_than_110 places ascend_upper_realm at the last choice index")

	var tpls: Array = Array(gd.file("events_templates").get("templates", []))
	var hr_counts := {2: 0, 3: 0, 4: 0}
	for raw_t in tpls:
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		if str(td.get("id", "")).begins_with("ev_p3_high_realm_"):
			var rmin: int = int(td.get("requires_realm_min", -1))
			if hr_counts.has(rmin):
				hr_counts[rmin] = int(hr_counts[rmin]) + 1
	assert_eq(int(hr_counts[2]), 8, "8 Kết Đan high-realm pulse events")
	assert_eq(int(hr_counts[3]), 8, "8 Nguyên Anh high-realm pulse events")
	assert_eq(int(hr_counts[4]), 8, "8 Hóa Thần high-realm pulse events")


func test_sect_members_expel_head_transfer_sect_and_retire_head_succession() -> void:
	# 1. Expelling sitting tong_chu vacates headship, appoints living NPC successor, and opens player Rule 28 opportunity.
	var w1: Dictionary = _make_world()
	var db1: WorldDB = w1.db
	var sm1: SectMembers = w1.sm
	var head_c := TestFixtures.character({"tho": 60}, 60, 3, 2)
	head_c.id = "npc_head"
	head_c.name = "Chưởng Môn Cũ"
	head_c.sect_id = "s_tx"
	head_c.sect_rank = "tong_chu"
	var exp_res: Dictionary = sm1.expel_member(head_c, "standing_breach", {"season_idx": 200, "year": 1200, "season": 0})
	assert_true(bool(exp_res.get("ok", false)), "expel_member on sitting head succeeds")
	assert_eq(head_c.sect_id, "", "expelled head sect_id cleared")
	assert_eq(head_c.sect_rank, "", "expelled head sect_rank cleared")
	var s_tx_1: Dictionary = db1.get_record("sects", "s_tx")
	assert_false(Array(s_tx_1.get("members", [])).has("npc_head"), "expelled head removed from sect.members")
	assert_eq(str(s_tx_1.get("leader_id", "")), "npc_elder", "expelling head promotes living NPC Elder cleanly")
	assert_true(s_tx_1.has("pending_head_succession"), "expelling head records Rule 28 opportunity for eligible player Elder")

	# 2. transfer_sect clears old headship/authored_rank, succeeds old sect, and never duplicates membership.
	var w2: Dictionary = _make_world()
	var db2: WorldDB = w2.db
	var sm2: SectMembers = w2.sm
	db2.put("people", {
		"id": "npc_elder_2", "name": "Trưởng Lão Ất", "alive": true, "is_player": false,
		"sect_id": "s_tx", "sect_rank": "truong_lao", "realm_index": 2, "stage": 2,
	})
	var s_tx_2: Dictionary = db2.get_record("sects", "s_tx")
	(s_tx_2.members as Array).append("npc_elder_2")
	s_tx_2["leader_id"] = "npc_elder"
	db2.put("sects", s_tx_2)
	var elder_rec: Dictionary = db2.get_record("people", "npc_elder")
	elder_rec["sect_rank"] = "tong_chu"
	elder_rec["authored_rank"] = "thai_thuong"
	db2.put("people", elder_rec)
	var elder_c := TestFixtures.character({"kim": 60}, 60, 3, 0)
	elder_c.id = "npc_elder"
	elder_c.name = "Trưởng Lão Giáp"
	elder_c.sect_id = "s_tx"
	elder_c.sect_rank = "tong_chu"
	sm2.transfer_sect(elder_c, db2.get_record("sects", "s_tv"), "noi_mon", "", 210)
	assert_eq(elder_c.sect_id, "s_tv", "transfer_sect updated Character.sect_id")
	assert_eq(elder_c.sect_rank, "noi_mon", "transfer_sect updated Character.sect_rank")
	assert_eq(str(db2.peek_record("people", "npc_elder").get("authored_rank", "")), "", "transfer_sect cleared stale authored_rank")
	var old_s_after: Dictionary = db2.get_record("sects", "s_tx")
	assert_false(Array(old_s_after.get("members", [])).has("npc_elder"), "transferred head removed from old sect.members")
	assert_true(str(old_s_after.get("leader_id", "")) != "npc_elder", "old sect leader_id no longer points to departed head")
	assert_eq(str(old_s_after.get("leader_id", "")), "npc_elder_2", "old sect leader_id settled onto remaining living NPC")
	# Repeated transfer to same sect does not duplicate member entry.
	sm2.transfer_sect(elder_c, db2.get_record("sects", "s_tv"), "noi_mon", "", 210)
	var tv_members: Array = Array(db2.get_record("sects", "s_tv").get("members", []))
	assert_eq(tv_members.count("npc_elder"), 1, "transfer_sect prevents duplicate membership in destination sect")

	# 3. retire_head & head_contender_for: picks strongest living NPC elder, or vacates cleanly with zero orphan pointers.
	var w3: Dictionary = _make_world()
	var gd3: GameData = w3.gd
	var db3: WorldDB = w3.db
	var sm3: SectMembers = w3.sm
	db3.put("people", {
		"id": "npc_elder_strong", "name": "Trưởng Lão Mạnh", "alive": true, "is_player": false,
		"sect_id": "s_tx", "sect_rank": "truong_lao", "realm_index": 3, "stage": 2,
	})
	var s_tx_3: Dictionary = db3.get_record("sects", "s_tx")
	(s_tx_3.members as Array).append("npc_elder_strong")
	db3.put("sects", s_tx_3)
	var top_cand: Dictionary = SectMembers.head_contender_for(db3, gd3, s_tx_3, "npc_head")
	assert_eq(str(top_cand.get("id", "")), "npc_elder_strong", "head_contender_for selects strongest living NPC elder over weaker elder and player")
	sm3.retire_head(db3.get_record("people", "npc_head"), s_tx_3, 220)
	var ret_rec: Dictionary = db3.peek_record("people", "npc_head")
	assert_eq(str(ret_rec.get("sect_rank", "")), "truong_lao", "retire_head transitions sect_rank to truong_lao")
	assert_eq(str(ret_rec.get("authored_rank", "")), "retired_head", "retire_head sets authored_rank to retired_head")
	var s_tx_ret: Dictionary = db3.peek_record("sects", "s_tx")
	assert_eq(str(s_tx_ret.get("leader_id", "")), "", "retire_head clears leader_id without leaving orphan pointer")
	var opp3: Dictionary = Dictionary(s_tx_ret.get("pending_head_succession", {}))
	assert_eq(str(opp3.get("contender_id", "")), "npc_elder_strong", "retire_head records top contender in pending_head_succession")
	assert_eq(str(opp3.get("reason", "")), "head_retired", "retire_head tags opportunity reason as head_retired")

	# Uncontested single-member sect retires cleanly into vacancy with empty contender.
	var s_vas_3: Dictionary = db3.get_record("sects", "s_vas")
	assert_true(SectMembers.head_contender_for(db3, gd3, s_vas_3, "npc_vas_head").is_empty(), "head_contender_for returns {} when uncontested")
	sm3.retire_head(db3.get_record("people", "npc_vas_head"), s_vas_3, 220)
	assert_eq(str(db3.peek_record("sects", "s_vas").get("leader_id", "")), "", "sole-member sect vacates cleanly on retire_head")
	assert_eq(str(db3.peek_record("people", "npc_vas_head").get("authored_rank", "")), "retired_head", "sole-member head marked retired_head")
