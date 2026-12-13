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
