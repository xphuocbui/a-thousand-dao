extends DaoTestSuite
## Deterministic fuzz-derived invariant & save/load regression test for GameSession.
##
## Covers 3 seeds x 30 turns across all 3 origins (tan_tu, gia_toc, tong_mon) and
## both playthrough modes (one_life, continue), mixing randomized valid actions and
## boundary/edge-case calls, plus Continue-mode succession and Save -> Load roundtrips.
##
## Regression coverage for issues surfaced by tools/qa/fuzz_session.gd
## (production/qa/reports/fuzz-session-2026-12-04.md):
## 1) BUG-0004 (FIXED): ProvinceBuildings._proj_sig[db_id] post-load divergence is resolved;
##    this test now asserts both immediate Save -> Load parity and exact post-load state
##    continuity across follow-up turns against the un-reloaded live session.
## 2) BUG-0005 (FIXED): GameSession.search() -> _road_encounter() Array-vs-Vector2i tile
##    coercion is resolved.

const MONEY_GAP_TOL := 1e-3
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")

var _store: SaveStore


func before_test() -> void:
	super.before_test()
	_store = SaveStore.new(make_tmp_dir("fuzz_invariant_saves"))


func after_test() -> void:
	if _store != null:
		for slot in _store.list_slots():
			_store.delete(slot)
		_store = null
	super.after_test()


func _make_session(seed_v: int, origin: String, mode: String, defer_perk: bool) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var res: Dictionary = s.new_game(seed_v, {
		"mode": "roll",
		"name": "Regress_%d" % seed_v,
		"gender": "male" if (seed_v % 2 == 0) else "female",
		"origin": origin,
		"playthrough_mode": mode,
		"playthrough_id": "reg_%d" % seed_v,
		"defer_perk_pick": defer_perk,
	})
	assert_true(bool(res.get("ok", false)), "new_game ok for seed %d" % seed_v)
	return s


func _assert_session_invariants(s: GameSession, ctx: String) -> void:
	var gd: GameData = s.gd
	assert_true(s != null and s.player != null and s.db != null, "%s: core objects non-null" % ctx)
	var p: Character = s.player

	assert_false(is_nan(p.age) or is_inf(p.age), "%s: age finite" % ctx)
	assert_false(is_nan(p.tu_vi) or is_inf(p.tu_vi), "%s: tu_vi finite" % ctx)
	assert_false(is_nan(p.lifespan_bonus) or is_inf(p.lifespan_bonus), "%s: lifespan_bonus finite" % ctx)
	assert_false(is_nan(p.vitality) or is_inf(p.vitality), "%s: vitality finite" % ctx)
	assert_false(is_nan(p.dan_doc) or is_inf(p.dan_doc), "%s: dan_doc finite" % ctx)
	assert_false(is_nan(p.tam_ma) or is_inf(p.tam_ma), "%s: tam_ma finite" % ctx)
	assert_false(is_nan(s.season_time_used) or is_inf(s.season_time_used), "%s: season_time_used finite" % ctx)

	assert_true(p.linh_thach >= 0, "%s: linh_thach >= 0" % ctx)
	assert_true(p.age >= 0.0, "%s: age >= 0" % ctx)
	assert_true(p.tu_vi >= -1e-6, "%s: tu_vi >= 0" % ctx)
	assert_true(p.vitality >= -1e-6 and p.vitality <= 1.0 + 1e-6, "%s: vitality in [0,1]" % ctx)
	assert_true(p.dan_doc >= -1e-6 and p.dan_doc <= 100.0 + 1e-6, "%s: dan_doc in [0,100]" % ctx)
	assert_true(p.tam_ma >= -1e-6 and p.tam_ma <= 100.0 + 1e-6, "%s: tam_ma in [0,100]" % ctx)
	assert_true(p.realm_index >= 0 and p.realm_index < gd.realms().size(), "%s: realm_index in bounds" % ctx)
	assert_true(p.stage >= 0 and p.stage <= 3, "%s: stage in [0,3]" % ctx)
	assert_true(p.level >= 1 and p.level <= p.level_peak, "%s: level <= level_peak" % ctx)
	assert_true(p.tree_points >= 0, "%s: tree_points >= 0" % ctx)
	assert_true(s.karma >= 0, "%s: karma >= 0" % ctx)

	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	assert_true(s.season >= 0 and s.season < spy, "%s: season in bounds" % ctx)

	if s.playthrough_status == KarmicRules.STATUS_ACTIVE:
		assert_false(s.life_over, "%s: ACTIVE implies !life_over" % ctx)
		assert_true(p.alive, "%s: ACTIVE implies player.alive" % ctx)
	elif s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
		assert_true(s.life_over and not p.alive and s.playthrough_mode == KarmicRules.MODE_CONTINUE, "%s: SUCCESSION tuple valid" % ctx)
	elif s.playthrough_status == KarmicRules.STATUS_ENDED:
		assert_true(s.life_over and not p.alive, "%s: ENDED tuple valid" % ctx)

	assert_true(s.db.has_record("people", p.id), "%s: player in db" % ctx)
	assert_true(p.location_id != "" and s.db.has_record("places", p.location_id), "%s: valid location_id" % ctx)
	if p.home_id != "":
		assert_true(s.db.has_record("places", p.home_id), "%s: valid home_id" % ctx)
	if p.sect_id != "":
		assert_true(s.db.has_record("sects", p.sect_id), "%s: valid sect_id" % ctx)

	for eq_id in p.equipped:
		var it: Dictionary = s.db.get_record("items", str(eq_id))
		assert_false(it.is_empty(), "%s: equipped item exists" % ctx)
		assert_eq(str(it.get("owner_id", "")), p.id, "%s: equipped owned by player" % ctx)

	if s.db.count(WorldEconomy.TABLE) > 0 and s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		var chk: Dictionary = MoneyLedger.new(s.db, s.player).season_check()
		var gap: float = absf(float(chk.get("gap", 0.0)))
		assert_false(is_nan(gap) or is_inf(gap), "%s: money gap finite" % ctx)
		assert_true(gap <= MONEY_GAP_TOL, "%s: MoneyLedger conservation gap=%.6f" % [ctx, gap])


func _assert_session_state_parity(s: GameSession, s2: GameSession, tag: String) -> void:
	assert_eq(s2.seed_value, s.seed_value, "%s: seed_value parity" % tag)
	assert_eq(s2.rng.seed, s.rng.seed, "%s: rng.seed parity" % tag)
	assert_eq(s2.rng.state, s.rng.state, "%s: rng.state parity" % tag)
	assert_eq(s2.year, s.year, "%s: year parity" % tag)
	assert_eq(s2.season, s.season, "%s: season parity" % tag)
	assert_eq(s2.life_over, s.life_over, "%s: life_over parity" % tag)
	assert_eq(s2.playthrough_status, s.playthrough_status, "%s: status parity" % tag)
	assert_eq(s2.karma, s.karma, "%s: karma parity" % tag)
	assert_eq(s2.player.id, s.player.id, "%s: player.id parity" % tag)
	assert_eq(s2.player.realm_index, s.player.realm_index, "%s: realm_index parity" % tag)
	assert_eq(s2.player.stage, s.player.stage, "%s: stage parity" % tag)
	assert_eq(s2.player.linh_thach, s.player.linh_thach, "%s: linh_thach parity" % tag)
	assert_near(s2.player.age, s.player.age, 1e-5, "%s: age parity" % tag)
	assert_near(s2.player.tu_vi, s.player.tu_vi, 1e-3, "%s: tu_vi parity" % tag)
	assert_eq(s2.player.location_id, s.player.location_id, "%s: location_id parity" % tag)
	assert_eq(s2.player.sect_id, s.player.sect_id, "%s: sect_id parity" % tag)
	assert_eq(s2.player.tree_points, s.player.tree_points, "%s: tree_points parity" % tag)
	assert_eq(s2.player.tree_nodes, s.player.tree_nodes, "%s: tree_nodes parity" % tag)
	assert_eq(s2.player.beasts, s.player.beasts, "%s: beasts parity" % tag)
	assert_eq(s2.has_pending_event(), s.has_pending_event(), "%s: pending_event parity" % tag)
	assert_eq(s2.has_pending_mercy(), s.has_pending_mercy(), "%s: pending_mercy parity" % tag)

	for tbl in WorldDB.TABLES.keys():
		assert_eq(s2.db.count(tbl), s.db.count(tbl), "%s: db table %s count parity" % [tag, tbl])

	var ma: float = MoneyLedger.new(s.db, s.player).money_in_world()
	var mb: float = MoneyLedger.new(s2.db, s2.player).money_in_world()
	assert_near(mb, ma, 1e-2, "%s: money_in_world parity" % tag)


func _assert_roundtrip_parity(s: GameSession, use_disk: bool, tag: String) -> GameSession:
	var gd: GameData = s.gd
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false

	var lr: Dictionary
	if use_disk:
		var slot: String = "reg_%s" % tag
		var err: int = s.save_to_store(_store, slot)
		assert_eq(err, OK, "%s: save_to_store OK" % tag)
		lr = s2.load_from_store(_store, slot)
		_store.delete(slot)
	else:
		lr = s2.load_dict(s.to_dict(true), false)

	assert_true(bool(lr.get("ok", false)), "%s: load ok" % tag)
	_assert_session_state_parity(s, s2, tag)
	return s2


func _assert_money_gap_zero(s: GameSession, ctx: String) -> void:
	if s.db.count(WorldEconomy.TABLE) > 0 and s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		var chk: Dictionary = MoneyLedger.new(s.db, s.player).season_check()
		var gap: float = absf(float(chk.get("gap", 0.0)))
		assert_false(is_nan(gap) or is_inf(gap), "%s: money gap finite" % ctx)
		assert_true(gap <= MONEY_GAP_TOL, "%s: MoneyLedger conservation gap=%.6f" % [ctx, gap])


func _sorted_living_npcs_here(s: GameSession) -> Array:
	var out: Array = []
	for p in s.db.living_raw():
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p as Dictionary
		if (
			str(pd.get("id", "")) == s.player.id
			or bool(pd.get("is_player", false))
			or bool(pd.get("is_beast", false))
			or str(pd.get("location_id", "")) != s.player.location_id
		):
			continue
		out.append(pd)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	return out


func _expected_auction_lot_player_delta(st: Dictionary, player_id: String, consignor_map: Dictionary, reserved_map: Dictionary) -> int:
	var delta: int = 0
	var lid: String = str(st.get("lot_id", ""))
	var is_consignor: bool = str(consignor_map.get(lid, "")) == player_id
	var rfee: int = int(reserved_map.get(lid, 0))
	if str(st.get("status", "")) == "sold":
		if is_consignor:
			delta += rfee + int(st.get("seller_net", 0))
		if str(st.get("winner_id", "")) == player_id:
			delta -= int(st.get("hammer", 0))
	elif is_consignor:
		delta += rfee - int(st.get("fee_eff", 0))
	return delta


func _auction_min_bid(s: GameSession, auc: Dictionary, ls: Dictionary) -> int:
	var lots: Array = Array(auc.get("lots", []))
	var idx: int = int(ls.get("lot_idx", -1))
	if idx < 0 or idx >= lots.size() or not (lots[idx] is Dictionary):
		return 0
	var lot: Dictionary = lots[idx] as Dictionary
	if str(lot.get("consignor_id", "")) == s.player.id:
		return 0
	var leader_id: String = str(ls.get("leader_id", ""))
	if leader_id == "":
		return maxi(1, int(lot.get("reserve", 1)))
	if leader_id == s.player.id:
		return 0
	var cur: int = int(ls.get("current_bid", 0))
	return cur + _MarketAuctions.bid_step(s.gd, cur)


func _step_auction_flow(s: GameSession, frng: RandomNumberGenerator, ctx: String) -> void:
	assert_false(bool(s.auction_enter("nonexistent_auc_xyz").get("ok", false)), "%s: bad auction_enter rejected" % ctx)
	var aucs: Array = s.db.all(_MarketAuctions.TABLE).duplicate()
	aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	for raw_a in aucs:
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		if str(auc.get("place_id", "")) != s.player.location_id:
			continue
		var aid: String = str(auc.get("id", ""))
		var st: String = str(auc.get("status", ""))
		if st == "open":
			var cons_map: Dictionary = {}
			var rfee_map: Dictionary = {}
			for raw_l in Array(auc.get("lots", [])):
				if raw_l is Dictionary:
					var ld: Dictionary = raw_l as Dictionary
					var l_id: String = str(ld.get("lot_id", ""))
					cons_map[l_id] = str(ld.get("consignor_id", ""))
					rfee_map[l_id] = int(ld.get("reserved_listing_fee", 0))
			var lt_ent: int = s.player.linh_thach
			var r_ent: Dictionary = s.auction_enter(aid)
			assert_eq(s.player.linh_thach, lt_ent, "%s: auction_enter moves 0 LT" % ctx)
			if bool(r_ent.get("ok", false)):
				var lt_act: int = s.player.linh_thach
				var min_bid: int = _auction_min_bid(s, auc, Dictionary(r_ent.get("live_state", {})))
				var r_act: Dictionary
				if min_bid > 0 and s.player.linh_thach >= min_bid and frng.randf() < 0.5:
					r_act = s.auction_bid(aid, min_bid)
				else:
					r_act = s.auction_pass(aid)
				if bool(r_act.get("ok", false)) and bool(r_act.get("lot_settled", false)):
					var s_lot: Dictionary = Dictionary(r_act.get("settlement", {}))
					assert_eq(
						s.player.linh_thach,
						lt_act + _expected_auction_lot_player_delta(s_lot, s.player.id, cons_map, rfee_map),
						"%s: auction bid/pass purse delta matches settlement" % ctx
					)
				elif not bool(r_act.get("ok", false)):
					assert_eq(s.player.linh_thach, lt_act, "%s: failed auction bid/pass moves 0 LT" % ctx)
				var lt_lv: int = s.player.linh_thach
				var r_lv: Dictionary = s.auction_leave(aid)
				if bool(r_lv.get("ok", false)):
					var lv_delta: int = 0
					for raw_st in Array(r_lv.get("settled_lots", [])):
						if raw_st is Dictionary:
							lv_delta += _expected_auction_lot_player_delta(raw_st as Dictionary, s.player.id, cons_map, rfee_map)
					assert_eq(s.player.linh_thach, lt_lv + lv_delta, "%s: auction_leave purse delta matches settled_lots" % ctx)
				else:
					assert_eq(s.player.linh_thach, lt_lv, "%s: failed auction_leave moves 0 LT" % ctx)
			_assert_money_gap_zero(s, ctx + ":auction_open")
			return
		elif st == "announced":
			var owned: Array = s.db.items_of(s.player.id).duplicate()
			owned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
			for raw_it in owned:
				if not (raw_it is Dictionary):
					continue
				var it: Dictionary = raw_it as Dictionary
				var iid: String = str(it.get("id", ""))
				if bool(it.get("bound", false)) or s.player.equipped.has(iid):
					continue
				if str(it.get("kind", "")) in ["artifact", "storage", "cong_phap", "phu_bao"]:
					var v_app: int = _MarketAppraisal.v_appraised(s.gd, it)
					var res_amt: int = maxi(_MarketAuctions.listing_fee_of(s.gd, v_app), v_app)
					var lt_c: int = s.player.linh_thach
					var r_con: Dictionary = s.consign_auction_item(aid, iid, res_amt)
					if bool(r_con.get("ok", false)):
						assert_eq(s.player.linh_thach, lt_c - int(r_con.get("listing_fee", 0)), "%s: consign deducts exact listing_fee" % ctx)
					else:
						assert_eq(s.player.linh_thach, lt_c, "%s: failed consign moves 0 LT" % ctx)
					_assert_money_gap_zero(s, ctx + ":auction_consign")
					return


func _step_barter(s: GameSession, ctx: String) -> void:
	var npcs: Array = _sorted_living_npcs_here(s)
	if npcs.is_empty():
		return
	var npc: Dictionary = npcs[0] as Dictionary
	var nid: String = str(npc.get("id", ""))
	var offers: Dictionary = s.interactions.npc_trade_and_barter_offers(npc)
	var shown: Array = Array(Dictionary(offers.get("barter", {})).get("shown", [])).duplicate()
	shown.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var p_items: Array = s.db.items_of(s.player.id).duplicate()
	p_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var p_pick: String = ""
	for raw_it in p_items:
		if raw_it is Dictionary:
			var it: Dictionary = raw_it as Dictionary
			var iid: String = str(it.get("id", ""))
			if iid != "" and not bool(it.get("bound", false)) and not s.player.equipped.has(iid) and int(it.get("plot", -1)) < 0:
				p_pick = iid
				break
	if shown.is_empty() or p_pick == "":
		return
	var n_pick: String = str((shown[0] as Dictionary).get("id", ""))
	if n_pick == "":
		return
	var boot: int = mini(25, s.player.linh_thach)
	var lt0: int = s.player.linh_thach
	var r_bar: Dictionary = s.commit_barter(nid, [p_pick], [n_pick], "player_to_npc" if boot > 0 else "", boot)
	if bool(r_bar.get("ok", false)):
		var exp_lt: int = lt0 - int(r_bar.get("player_boot", 0)) + int(r_bar.get("npc_boot", 0))
		assert_eq(s.player.linh_thach, exp_lt, "%s: barter purse delta matches boot" % ctx)
	else:
		assert_eq(s.player.linh_thach, lt0, "%s: rejected barter moves 0 LT" % ctx)
	_assert_money_gap_zero(s, ctx + ":barter")


func _step_gp_pledge(s: GameSession, ctx: String) -> void:
	var target_pid: String = s.player.location_id
	var gps: Array = s.db.all(GreatProjects.TABLE).duplicate()
	gps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	for raw_g in gps:
		if raw_g is Dictionary and str((raw_g as Dictionary).get("work_phase", "")) == GreatProjects.PHASE_FUNDING:
			target_pid = str((raw_g as Dictionary).get("place_id", target_pid))
			break
	var lt0: int = s.player.linh_thach
	var r_gp: Dictionary = s.pledge_great_project(target_pid, 100)
	if bool(r_gp.get("ok", false)):
		assert_eq(s.player.linh_thach, lt0 - int(r_gp.get("amount", 0)), "%s: GP pledge deducts exact reported amount" % ctx)
	else:
		assert_eq(s.player.linh_thach, lt0, "%s: rejected GP pledge moves 0 LT" % ctx)
	_assert_money_gap_zero(s, ctx + ":gp_pledge")


func _step_loan(s: GameSession, ctx: String) -> void:
	var npcs: Array = _sorted_living_npcs_here(s)
	if npcs.is_empty():
		return
	var nid: String = str((npcs[0] as Dictionary).get("id", ""))
	var active_loans: Array = InteractionService.loans_of(s.db, s.player.id, nid).filter(
		func(l): return str((l as Dictionary).get("status", "")) in ["open", "overdue"]
	)
	var lt0: int = s.player.linh_thach
	if not active_loans.is_empty():
		var r_rep: Dictionary = s.interact(nid, "repay")
		if bool(r_rep.get("ok", false)) and bool(r_rep.get("accepted", false)):
			var picked: Dictionary = Dictionary(r_rep.get("repaid", {}))
			if str(picked.get("kind", "")) in ["loan", "favour"]:
				assert_eq(s.player.linh_thach, lt0 - int(picked.get("amount", 0)), "%s: repay deducts exact amount" % ctx)
		else:
			assert_eq(s.player.linh_thach, lt0, "%s: failed repay moves 0 LT" % ctx)
	else:
		var r_ln: Dictionary = s.interact(nid, "help", {"sub": "loan", "amount": 50})
		if bool(r_ln.get("ok", false)) and bool(r_ln.get("accepted", false)):
			var amt: int = int(Dictionary(r_ln.get("loan", {})).get("amount", 0))
			assert_eq(s.player.linh_thach, lt0 + amt, "%s: loan credits exact amount" % ctx)
		else:
			assert_eq(s.player.linh_thach, lt0, "%s: refused loan moves 0 LT" % ctx)
	_assert_money_gap_zero(s, ctx + ":loan")


func _step_session(s: GameSession, frng: RandomNumberGenerator, turn: int) -> void:
	if s.life_over:
		return
	if not s.pending_perk_offer.is_empty():
		assert_false(bool(s.commit_perk("nonexistent_perk").get("ok", false)), "invalid perk rejected")
		var pid: String = str(s.pending_perk_offer[0])
		assert_true(bool(s.commit_perk(pid).get("ok", false)), "valid perk committed")
		return
	if s.has_pending_way_glimpse():
		var offer: Array = Array(s.pending_way_glimpse.get("offer", []))
		var pick: String = str(offer[0]) if not offer.is_empty() else ""
		s.way_pick_glimpse(pick)
		return
	if s.has_pending_event():
		assert_false(bool(s.choose(-1).get("ok", false)), "oob negative choice rejected")
		assert_false(bool(s.choose(999).get("ok", false)), "oob high choice rejected")
		assert_false(bool(s.cultivate(1).get("ok", false)), "cultivate blocked during pending event")
		var choices: Array = Array(s.pending_event.get("choices", []))
		var pick_idx: int = 0
		for ci in choices.size():
			if bool(s.resolver.can_choose(s.player, s.pending_event, ci).get("ok", false)):
				pick_idx = ci
				break
		assert_true(bool(s.choose(pick_idx).get("ok", false)), "valid event choice resolves")
		return
	if s.has_pending_mercy():
		assert_false(bool(s.cultivate(1).get("ok", false)), "cultivate blocked during pending mercy")
		s.choose_mercy(frng.randf() < 0.5)
		return
	if not s.pending_tribulation_reward.is_empty():
		s.claim_tribulation_reward(0)
		return

	if CultivationRules.at_bottleneck(s.player, s.gd) and frng.randf() < 0.5:
		s.breakthrough(false, null, false)
		return

	var ctx: String = "T%d" % turn
	match turn % 13:
		0:
			assert_false(bool(s.cultivate(-2).get("ok", true)) and s.season_index() < 0, "cultivate clamps safely")
			s.cultivate(1)
		1:
			s.explore()
		2:
			assert_false(bool(s.travel("nonexistent_place_xyz", "ground").get("ok", false)), "bad travel rejected")
			var kp: Array = GameQuery.known_places(s)
			for p in kp:
				if p is Dictionary and str((p as Dictionary).get("id", "")) != s.player.location_id:
					s.travel(str((p as Dictionary).get("id", "")), "ground")
					break
		3:
			s.sect_status()
			if s.player.sect_id == "":
				s.join_sect("")
			else:
				s.mission()
		4:
			var mv: Dictionary = GameQuery.market_view(s)
			var buy_rows: Array = mv.get("buy", []) if mv.get("buy", []) is Array else []
			if not buy_rows.is_empty() and buy_rows[0] is Dictionary:
				var lt_buy0: int = s.player.linh_thach
				var r_buy: Dictionary = s.buy(str((buy_rows[0] as Dictionary).get("id", "")))
				if bool(r_buy.get("ok", false)):
					assert_eq(s.player.linh_thach, lt_buy0 - int(r_buy.get("total_price", 0)), "%s: buy deducts exact total_price" % ctx)
				else:
					assert_eq(s.player.linh_thach, lt_buy0, "%s: failed buy moves 0 LT" % ctx)
				_assert_money_gap_zero(s, ctx + ":buy")
			assert_false(bool(s.sell("nonexistent_item").get("ok", false)), "bad sell rejected")
		5:
			s.closed_door(1)
		6:
			if s.player.tree_points > 0:
				var open_set: Dictionary = {}
				for nid in s.player.tree_nodes:
					open_set[int(nid)] = true
				for nid in s.player.tree_nodes:
					var allocated: bool = false
					for nb in TestFixtures.tree().neighbors(int(nid)):
						if not open_set.has(int(nb)) and bool(TestFixtures.tree().can_allocate(s.player, int(nb), s.gd).get("ok", false)):
							s.tree_allocate(int(nb), false)
							allocated = true
							break
					if allocated:
						break
			else:
				s.formation_build("tu_linh")
		7:
			var lt_ref0: int = s.player.linh_thach
			var r_ref: Dictionary = s.refine("phi_kiem", s.player.realm_index)
			if not bool(r_ref.get("ok", false)):
				assert_eq(s.player.linh_thach, lt_ref0, "%s: rejected refine moves 0 LT" % ctx)
			else:
				assert_true(int(r_ref.get("fuel", 0)) >= 0, "%s: refine reports non-negative fuel" % ctx)
			_assert_money_gap_zero(s, ctx + ":refine")
		8:
			_step_auction_flow(s, frng, ctx)
		9:
			_step_barter(s, ctx)
		10:
			_step_gp_pledge(s, ctx)
		11:
			_step_loan(s, ctx)
		_:
			s.cultivate(2)


func test_three_seeds_thirty_turns_invariants_and_roundtrips() -> void:
	var configs := [
		{"seed": 2001, "origin": "tan_tu", "mode": "one_life", "defer": false},
		{"seed": 2038, "origin": "gia_toc", "mode": "continue", "defer": true},
		{"seed": 2075, "origin": "tong_mon", "mode": "one_life", "defer": false},
	]
	for cfg in configs:
		var seed_v: int = int(cfg.seed)
		var origin: String = str(cfg.origin)
		var mode: String = str(cfg.mode)
		var s: GameSession = _make_session(seed_v, origin, mode, bool(cfg.defer))
		var frng: RandomNumberGenerator = rng(seed_v * 17)
		_assert_session_invariants(s, "seed=%d T0" % seed_v)

		for t in range(1, 31):
			_step_session(s, frng, t)
			_assert_session_invariants(s, "seed=%d T%d" % [seed_v, t])
			if t == 15 and not s.life_over:
				var s_mem: GameSession = _assert_roundtrip_parity(s, false, "s%d_t15_mem" % seed_v)
				_assert_session_invariants(s_mem, "seed=%d T15 mem_loaded" % seed_v)
				s_mem.shutdown()
			elif t == 30 and not s.life_over:
				var s_disk: GameSession = _assert_roundtrip_parity(s, true, "s%d_t30_disk" % seed_v)
				_assert_session_invariants(s_disk, "seed=%d T30 disk_loaded" % seed_v)
				# Verify loaded session executes follow-up turns with exact state continuity vs live session.
				var frng_live := RandomNumberGenerator.new()
				frng_live.seed = frng.seed
				frng_live.state = frng.state
				var frng_disk := RandomNumberGenerator.new()
				frng_disk.seed = frng.seed
				frng_disk.state = frng.state
				for ft in [31, 32]:
					_step_session(s, frng_live, ft)
					_step_session(s_disk, frng_disk, ft)
					_assert_session_invariants(s, "seed=%d T%d live" % [seed_v, ft])
					_assert_session_invariants(s_disk, "seed=%d T%d post_load" % [seed_v, ft])
					_assert_session_state_parity(s, s_disk, "s%d_t%d_post_load" % [seed_v, ft])
					if s.life_over:
						break
				s_disk.shutdown()
			if s.life_over:
				break
		s.shutdown()


func test_continue_succession_roundtrip_and_invariants() -> void:
	var s: GameSession = _make_session(9101, "tan_tu", "continue", false)
	var frng: RandomNumberGenerator = rng(9101)
	var dead_id: String = s.player.id
	var pred_home: String = s.player.home_id

	# Give predecessor a living disciple heir, an owned beast companion, and Great Project patronage!
	var heir_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"stage": 0,
		"age": 20.0,
		"location_id": s.player.location_id,
		"sect_id": s.player.sect_id,
	})
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())

	var beast_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"stage": 0,
		"location_id": s.player.location_id,
		"is_beast": true,
	})
	var b_rec: Dictionary = s.db.get_record("people", beast_id)
	b_rec["owner_id"] = dead_id
	b_rec["loyalty"] = 85.0
	s.db.put("people", b_rec)
	s.player.beasts.append(beast_id)

	var gp_rec: Dictionary = GreatProjects.make_record(
		pred_home, 9101, "", "tu_linh_dai_tran", 2,
		{"standing_state": GreatProjects.STANDING_INTACT, "patron_ids": {dead_id: true}}
	)
	s.db.put(GreatProjects.TABLE, gp_rec)
	var gp_id: String = str(gp_rec.id)
	s.player.linh_thach = maxi(s.player.linh_thach, 2000)
	s.sync_player()

	for t in range(1, 6):
		_step_session(s, frng, t)
	# Clear any pending modal before aging out
	for _i in 4:
		if not s.pending_perk_offer.is_empty():
			s.commit_perk(str(s.pending_perk_offer[0]))
		elif s.has_pending_event():
			s.choose(0)
		elif s.has_pending_mercy():
			s.choose_mercy(false)
		else:
			break
	if not s.life_over:
		var life_cap: float = CultivationRules.lifespan(s.player, s.gd, s.sheet()).total
		s.player.age = maxf(s.player.age, life_cap - 1.25)
		s.sync_player()
		for _step in 8:
			if s.life_over:
				break
			s.closed_door(1)

	assert_true(s.life_over, "continue test character died at lifespan")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "entered STATUS_SUCCESSION")
	_assert_session_invariants(s, "succ_pending")

	# Disk save/load during STATUS_SUCCESSION produces an identical second branch for succeed_heir!
	var s_heir: GameSession = _assert_roundtrip_parity(s, true, "succ_9101")
	_assert_session_invariants(s_heir, "succ_loaded")

	# Branch A: succeed_rebirth
	var reb: Dictionary = s.succeed_rebirth({"origin": "gia_toc", "defer_perk_pick": true})
	assert_true(bool(reb.get("ok", false)), "succeed_rebirth succeeded")
	_assert_session_invariants(s, "post_rebirth")
	_step_session(s, frng, 1)
	_assert_session_invariants(s, "post_rebirth_step1")
	s.shutdown()

	# Branch B: succeed_heir (with inherited companion + GP patronage + post-heir save/load parity & continuity)
	var h_res: Dictionary = s_heir.succeed_heir(heir_id, {})
	assert_true(bool(h_res.get("ok", false)), "succeed_heir succeeded: %s" % str(h_res.get("lines", [])))
	assert_eq(s_heir.player.id, heir_id, "heir became active player")
	assert_eq(s_heir.playthrough_status, KarmicRules.STATUS_ACTIVE, "heir succession returned to STATUS_ACTIVE")
	assert_true(s_heir.player.beasts.has(beast_id), "heir inherited predecessor's beast companion")
	assert_eq(str(s_heir.db.peek_record("people", beast_id).get("owner_id", "")), heir_id, "inherited beast DB owner_id == heir_id")
	var gp_after: Dictionary = s_heir.db.peek_record(GreatProjects.TABLE, gp_id)
	assert_true(bool(Dictionary(gp_after.get("patron_ids", {})).get(heir_id, false)), "heir inherited GP patronage")
	assert_eq(str(Dictionary(gp_after.get("lineage_patron_ids", {})).get(heir_id, "")), dead_id, "inherited GP patronage tagged to predecessor")
	_assert_session_invariants(s_heir, "post_heir")

	var s_heir_disk: GameSession = _assert_roundtrip_parity(s_heir, true, "post_heir_9101")
	_assert_session_invariants(s_heir_disk, "post_heir_disk")
	var gp_disk: Dictionary = s_heir_disk.db.peek_record(GreatProjects.TABLE, gp_id)
	assert_true(bool(Dictionary(gp_disk.get("patron_ids", {})).get(heir_id, false)), "reloaded heir preserves GP patronage")
	var frng_h1: RandomNumberGenerator = rng(9102)
	var frng_h2: RandomNumberGenerator = rng(9102)
	for ft in [1, 2]:
		_step_session(s_heir, frng_h1, ft)
		_step_session(s_heir_disk, frng_h2, ft)
		_assert_session_invariants(s_heir, "post_heir_T%d_live" % ft)
		_assert_session_invariants(s_heir_disk, "post_heir_T%d_disk" % ft)
		_assert_session_state_parity(s_heir, s_heir_disk, "post_heir_T%d" % ft)
		if s_heir.life_over:
			break
	s_heir_disk.shutdown()
	s_heir.shutdown()


func test_widened_action_pool_purse_deltas_and_money_conservation() -> void:
	# Deterministic fast smoke exercising success paths of all 5 widened action families
	# (refining, auction consign/enter/bid/pass/leave, barter, GP pledge, and loans)
	# with exact purse-delta assertions and MoneyLedger conservation gap == 0 after every step.
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = track_session(
		TestFixtures.cached_session(
			9201,
			{"mode": "roll", "name": "Đa Hành", "gender": "male", "origin": "tan_tu", "playthrough_mode": KarmicRules.MODE_ONE_LIFE},
			gd
		)
	)
	s.pending_event = {}
	s.pending_mercy = {}

	# Find an active market place and relocate player there with ample funds.
	var mkt_place: Dictionary = {}
	for p in s.db.all("places"):
		if bool(p.get("market", false)) and MoneyLedger.market_sect_of(s.db, str(p.id)) != "":
			mkt_place = p
			break
	assert_false(mkt_place.is_empty(), "precondition: active market place exists")
	var pid: String = str(mkt_place.id)
	var msect: String = MoneyLedger.market_sect_of(s.db, pid)
	s.player.location_id = pid
	s.player.realm_index = 1
	s.player.level = Ladder.stage_first_level(gd, 1, 0)
	s.player.level_peak = maxi(s.player.level_peak, s.player.level)
	s.player.linh_thach = 15000
	s.sync_player()

	# Spawn a friendly wealthy NPC at pid with a barterable item.
	var npc_id: String = s.builds.create_person(s.rng, {
		"realm_index": 1, "stage": 0, "location_id": pid, "sect_id": "",
	})
	var npc: Dictionary = s.db.get_record("people", npc_id)
	npc["attitude"] = 85
	npc["met_player"] = true
	npc["linh_thach"] = 5000
	s.db.put("people", npc)
	var n_item: Dictionary = s.items.storage(3)
	n_item["owner_id"] = npc_id
	var n_item_id: String = s.db.add("items", n_item)
	var p_barter_it: Dictionary = s.items.storage(3)
	p_barter_it["owner_id"] = s.player.id
	var p_barter_id: String = s.db.add("items", p_barter_it)

	# Seed a funding Great Project at pid for GP pledge.
	var gp_f: Dictionary = GreatProjects.make_record(
		pid, 9201, "", "tu_linh_dai_tran", 0,
		{
			"standing_state": GreatProjects.STANDING_UNBUILT,
			"work_phase": GreatProjects.PHASE_FUNDING,
			"work_mode": GreatProjects.MODE_STAGE,
			"target_cost": 15000,
			"pool_lt": 0,
		}
	)
	s.db.put(GreatProjects.TABLE, gp_f)

	# Open MoneyLedger season AFTER fixture setup so every subsequent step must conserve strictly.
	var ledger := MoneyLedger.new(s.db, s.player)
	ledger.open_season()

	# 1) Loan borrow + repay (exact purse deltas + gap == 0).
	var lt0: int = s.player.linh_thach
	var r_loan: Dictionary = s.interact(npc_id, "help", {"sub": "loan", "amount": 200})
	assert_true(bool(r_loan.get("ok", false)) and bool(r_loan.get("accepted", false)), "loan accepted")
	var loan_amt: int = int(Dictionary(r_loan.get("loan", {})).get("amount", 0))
	assert_eq(s.player.linh_thach, lt0 + loan_amt, "loan credited exact reported amount")
	_assert_money_gap_zero(s, "pool:loan_borrow")

	var lt_rep: int = s.player.linh_thach
	var r_rep: Dictionary = s.interact(npc_id, "repay")
	assert_true(bool(r_rep.get("ok", false)) and bool(r_rep.get("accepted", false)), "loan repaid")
	assert_eq(s.player.linh_thach, lt_rep - loan_amt, "repay deducted exact loan amount")
	_assert_money_gap_zero(s, "pool:loan_repay")

	# 2) GP pledge (exact purse delta + gap == 0).
	var lt_gp: int = s.player.linh_thach
	var r_gp: Dictionary = s.pledge_great_project(pid, 250)
	assert_true(bool(r_gp.get("ok", false)), "GP pledge succeeded")
	assert_eq(s.player.linh_thach, lt_gp - int(r_gp.get("amount", 0)), "GP pledge deducted exact reported amount")
	_assert_money_gap_zero(s, "pool:gp_pledge")

	# 3) Barter with player_to_npc boot (exact purse delta + gap == 0).
	var ap_bar: Dictionary = _MarketBarter.appraise_barter(
		gd, s.db, s.player, npc_id, [p_barter_id], [n_item_id], s.season_index(), s.seed_value, s.builds
	)
	assert_true(bool(ap_bar.get("valid", false)), "barter appraisal valid: %s" % str(ap_bar.get("message", "")))
	var need_boot: int = maxi(50, int(ap_bar.get("v_npc_ask_total", 0)) - int(ap_bar.get("v_npc_received", 0)) + 25)
	var lt_bar: int = s.player.linh_thach
	var r_bar: Dictionary = s.commit_barter(npc_id, [p_barter_id], [n_item_id], "player_to_npc", need_boot)
	assert_true(bool(r_bar.get("ok", false)), "barter succeeded: %s" % str(r_bar.get("lines", [])))
	assert_eq(
		s.player.linh_thach,
		lt_bar - int(r_bar.get("player_boot", 0)) + int(r_bar.get("npc_boot", 0)),
		"barter purse delta matches exact boot"
	)
	_assert_money_gap_zero(s, "pool:barter")

	# 4) Auction flow: consign -> open -> enter -> bid (lot 1) -> pass (lot 2) -> leave.
	var auc_id: String = s.db.add(_MarketAuctions.TABLE, {
		"place_id": pid,
		"place_name": str(mkt_place.get("name", pid)),
		"place_kind": str(mkt_place.get("kind", "city")),
		"is_great_seat": str(mkt_place.get("kind", "")) == "great_seat",
		"region_id": str(mkt_place.get("region_id", "")),
		"market_sect_id": msect,
		"holder_sect_id": str(mkt_place.get("holder", msect)),
		"status": "announced",
		"announce_season": s.season_index() - 2,
		"fire_season": s.season_index() + 2,
		"lots": [],
		"eval_cache": {},
		"resolved_lots": [],
		"live_state": {},
	})
	var cons_it: Dictionary = s.items.storage(3)
	cons_it["owner_id"] = s.player.id
	var cons_id: String = s.db.add("items", cons_it)
	var v_cons: int = _MarketAppraisal.v_appraised(gd, s.db.get_record("items", cons_id))
	var res_cons: int = maxi(_MarketAuctions.listing_fee_of(gd, v_cons), v_cons)
	var lt_con: int = s.player.linh_thach
	var r_con: Dictionary = s.consign_auction_item(auc_id, cons_id, res_cons)
	assert_true(bool(r_con.get("ok", false)), "consign_auction_item succeeded")
	assert_eq(s.player.linh_thach, lt_con - int(r_con.get("listing_fee", 0)), "consign deducted exact listing_fee")
	_assert_money_gap_zero(s, "pool:auction_consign")

	# Add a house lot ahead of the consigned lot and mark auction open to exercise enter -> bid -> pass -> leave.
	var house_it: Dictionary = s.items.storage(2)
	house_it["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var house_id: String = s.db.add("items", house_it)
	var v_house: int = _MarketAppraisal.v_appraised(gd, s.db.get_record("items", house_id))
	var auc_rec: Dictionary = s.db.get_record(_MarketAuctions.TABLE, auc_id)
	var lots_arr: Array = Array(auc_rec.get("lots", []))
	lots_arr.push_front({
		"lot_id": "lot_house_0",
		"item_id": house_id,
		"consignor_id": "",
		"consignor_sect_id": "",
		"source": "house",
		"v_appraised": v_house,
		"reserve": maxi(10, int(floor(float(v_house) * 0.5))),
		"listing_fee": 0,
		"reserved_listing_fee": 0,
		"status": "pending",
	})
	var house_it2: Dictionary = s.items.storage(2)
	house_it2["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var house_id2: String = s.db.add("items", house_it2)
	var v_house2: int = _MarketAppraisal.v_appraised(gd, s.db.get_record("items", house_id2))
	lots_arr.append({
		"lot_id": "lot_house_2",
		"item_id": house_id2,
		"consignor_id": "",
		"consignor_sect_id": "",
		"source": "house",
		"v_appraised": v_house2,
		"reserve": maxi(10, int(floor(float(v_house2) * 0.5))),
		"listing_fee": 0,
		"reserved_listing_fee": 0,
		"status": "pending",
	})
	auc_rec["lots"] = lots_arr
	auc_rec["status"] = "open"
	auc_rec["fire_season"] = s.season_index()
	var cons_map: Dictionary = {}
	var rfee_map: Dictionary = {}
	for raw_l in lots_arr:
		var ld: Dictionary = raw_l as Dictionary
		cons_map[str(ld.get("lot_id", ""))] = str(ld.get("consignor_id", ""))
		rfee_map[str(ld.get("lot_id", ""))] = int(ld.get("reserved_listing_fee", 0))

	var lt_ent: int = s.player.linh_thach
	var r_ent: Dictionary = s.auction_enter(auc_id)
	assert_true(bool(r_ent.get("ok", false)), "auction_enter succeeded")
	assert_eq(s.player.linh_thach, lt_ent, "auction_enter costs 0 LT")

	var bid_amt: int = _auction_min_bid(s, auc_rec, Dictionary(r_ent.get("live_state", {})))
	assert_true(bid_amt > 0, "valid opening min bid computed")
	var lt_bid: int = s.player.linh_thach
	var r_bid: Dictionary = s.auction_bid(auc_id, bid_amt)
	assert_true(bool(r_bid.get("ok", false)), "auction_bid succeeded")
	if bool(r_bid.get("lot_settled", false)):
		assert_eq(
			s.player.linh_thach,
			lt_bid + _expected_auction_lot_player_delta(Dictionary(r_bid.get("settlement", {})), s.player.id, cons_map, rfee_map),
			"auction_bid settled purse delta exact"
		)
	else:
		assert_eq(s.player.linh_thach, lt_bid, "unsettled auction_bid moves 0 LT")
	_assert_money_gap_zero(s, "pool:auction_bid")

	if str(auc_rec.get("status", "")) == "open":
		var lt_pass: int = s.player.linh_thach
		var r_pass: Dictionary = s.auction_pass(auc_id)
		assert_true(bool(r_pass.get("ok", false)), "auction_pass succeeded")
		if bool(r_pass.get("lot_settled", false)):
			assert_eq(
				s.player.linh_thach,
				lt_pass + _expected_auction_lot_player_delta(Dictionary(r_pass.get("settlement", {})), s.player.id, cons_map, rfee_map),
				"auction_pass settled purse delta exact"
			)
		_assert_money_gap_zero(s, "pool:auction_pass")

	if str(auc_rec.get("status", "")) == "open":
		var lt_lv: int = s.player.linh_thach
		var r_lv: Dictionary = s.auction_leave(auc_id)
		assert_true(bool(r_lv.get("ok", false)), "auction_leave succeeded")
		var lv_delta: int = 0
		for raw_st in Array(r_lv.get("settled_lots", [])):
			if raw_st is Dictionary:
				lv_delta += _expected_auction_lot_player_delta(raw_st as Dictionary, s.player.id, cons_map, rfee_map)
		assert_eq(s.player.linh_thach, lt_lv + lv_delta, "auction_leave purse delta matches settled_lots")
		_assert_money_gap_zero(s, "pool:auction_leave")

	# 5) Refining: add structural material and forge tier-0 phi_kiem -> exact fuel deduction (0 upkeep tan_tu) + gap == 0.
	var mat: Dictionary = s.items.material("tinh_thiet", 10)
	mat["owner_id"] = s.player.id
	s.db.add("items", mat)
	s.season_time_used = 0.0
	var lt_ref: int = s.player.linh_thach
	var r_ref: Dictionary = s.refine("phi_kiem", 0)
	assert_true(bool(r_ref.get("ok", false)), "refine succeeded: %s" % str(r_ref.get("lines", [])))
	assert_eq(s.player.linh_thach, lt_ref - int(r_ref.get("fuel", 0)), "refine deducted exact reported fuel on 0-upkeep tan_tu")
	_assert_money_gap_zero(s, "pool:refine")
	_assert_session_invariants(s, "pool:final")
