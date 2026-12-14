extends DaoTestSuite
## Wave B — Lane B1 integration tests covering GameSession, MultiRunner, Persistence, Alchemy,
## and Market/Auctions integration seams.


func _fresh_clean_session(seed_v: int = 4242, spec_extra: Dictionary = {}) -> GameSession:
	var spec := {"mode": "roll", "name": "B1Tester", "gender": "male", "origin": "tan_tu"}
	spec.merge(spec_extra, true)
	var s := cached_small_session(seed_v, spec)
	if not s.pending_perk_offer.is_empty():
		s.choose_perk(0)
	if s.has_pending_event():
		s.choose(0)
	if s.has_pending_mercy():
		s.choose_mercy(false)
	return s


func _make_breakthrough_pill(s: GameSession, rank: int) -> String:
	var rec: Dictionary = s.items.pill("truc_co_dan", rank, 1)
	if rec.is_empty():
		rec = {
			"kind": "pill",
			"template": "truc_co_dan",
			"name": "Trúc Cơ Đan",
			"tag": "truc_co_dan",
			"quality": rank,
			"qty": 1,
			"value": 200 * rank,
		}
	rec["tag"] = "truc_co_dan"
	rec["quality"] = rank
	rec["qty"] = 1
	rec["owner_id"] = s.player.id
	return s.db.add("items", rec)


func _seed_l110_pinnacle(s: GameSession) -> void:
	var top_realm_idx: int = s.gd.realms().size() - 1
	var top_realm: Dictionary = s.gd.realm(top_realm_idx)
	s.player.realm_index = top_realm_idx
	s.player.stage = int(top_realm.get("stages", 3)) - 1
	s.player.level = int(s.gd.ladder().level_cap)
	s.player.tu_vi = CultivationRules.level_requirement(s.player, s.gd)
	s.player.vitality = 1.0
	s.sync_player()


func _pick_great_sect_with_pavilion(s: GameSession) -> Dictionary:
	for raw_sec in s.db.all("sects"):
		if not (raw_sec is Dictionary):
			continue
		var sec: Dictionary = raw_sec as Dictionary
		if str(sec.get("status", "active")) != "active" or str(sec.get("kind", "")) != "great":
			continue
		var manuals: Array = SectMembers.pavilion_manuals_for(s.player, sec, s.gd, s.db)
		if not manuals.is_empty():
			return sec
	return {}


func test_breakthrough_passes_pill_rank_for_overflow_mitigation() -> void:
	var s_hi := _fresh_clean_session(4242)
	var s_lo := _fresh_clean_session(4242)
	for s in [s_hi, s_lo]:
		s.player.realm_index = 0
		s.player.stage = int(s.gd.realm(0).get("stages", 3)) - 1
		s.player.level = int(s.gd.realm(0).get("max_level", 10))
		s.player.tu_vi = CultivationRules.level_requirement(s.player, s.gd)
		s.player.thien_phu["ngo_tinh"] = 100
		s.player.thien_phu["dao_tam"] = 100
		s.player.thien_phu["can_cot"] = 100
		s.player.dan_doc = 0.0
		s.player.tam_ma = 0.0
		s.player.vitality = 1.0
		s.player.failed_pills = 0
		s.sync_player()

	var pid_hi: String = _make_breakthrough_pill(s_hi, 3)
	var pid_lo: String = _make_breakthrough_pill(s_lo, 0)

	# Pick a seed where the first roll exceeds the capped breakthrough chance so both attempts fail cleanly.
	var fail_seed: int = 1
	var cap_c: float = float(s_hi.gd.cultivation_rules().get("breakthrough", {}).get("cap", 0.95))
	for cand in range(1, 5000):
		var probe := RandomNumberGenerator.new()
		probe.seed = cand
		if probe.randf() > cap_c + 0.02:
			fail_seed = cand
			break

	s_hi.rng.seed = fail_seed
	s_lo.rng.seed = fail_seed
	var r_hi: Dictionary = s_hi.breakthrough(false, false, false)
	var r_lo: Dictionary = s_lo.breakthrough(false, false, false)

	assert_true(bool(r_hi.get("ok", false)), "high-rank breakthrough attempt ran")
	assert_true(bool(r_lo.get("ok", false)), "low-rank breakthrough attempt ran")
	assert_false(bool(r_hi.get("success", true)), "seeded roll failed on high-rank pill")
	assert_false(bool(r_lo.get("success", true)), "seeded roll failed on low-rank pill")
	assert_eq(int(r_hi.get("pill_rank", -1)), 3, "pill_rank 3 propagated into attempt_breakthrough")
	assert_eq(int(r_lo.get("pill_rank", -1)), 0, "pill_rank 0 propagated into attempt_breakthrough")
	assert_true(
		float(r_hi.get("overflow_pp", 0.0)) > float(r_lo.get("overflow_pp", 0.0)),
		"rank-3 pill generates more overflow_pp (hi=%.2f, lo=%.2f)"
		% [float(r_hi.get("overflow_pp", 0.0)), float(r_lo.get("overflow_pp", 0.0))]
	)
	assert_true(
		float(r_hi.get("backlash_mitigation_frac", 0.0)) > float(r_lo.get("backlash_mitigation_frac", 0.0)),
		"rank-3 pill grants stronger overflow backlash mitigation"
	)
	assert_true(
		float(r_hi.get("tu_vi_lost", 999999.0)) < float(r_lo.get("tu_vi_lost", 0.0)),
		"rank-3 pill loses strictly less tu vi on failed breakthrough"
	)
	s_hi.shutdown()
	s_lo.shutdown()


func test_side_tree_ownership_loss_refund_unequip_preserved_and_reload_reconcile_idempotent() -> void:
	var s := _fresh_clean_session(4242)
	var art: Dictionary = {
		"kind": "artifact",
		"template": "kiem",
		"slot": "weapon",
		"name": "Thanh Phong Kiếm",
		"tier": 2,
		"grade": 2,
		"value": 500,
		"owner_id": s.player.id,
		"bound": true,
	}
	var aid: String = s.db.add("items", art)
	s.player.equipped.append(aid)
	s.player.equip_slots[aid] = "weapon"
	var tid: String = "item:%s" % aid
	var pts_before: int = s.player.tree_points
	s.player.side_tree_ranks[tid] = {"n0": 2, "n1": 1}
	s.sync_player()

	# 1. Temporary unequip MUST NOT refund the item side tree.
	var uq: Dictionary = s.unequip(aid)
	assert_true(bool(uq.get("ok", false)), "unequip succeeded")
	assert_true(s.player.side_tree_ranks.has(tid), "temporary unequip preserves item side tree")
	assert_eq(s.player.tree_points, pts_before, "temporary unequip refunds 0 tree points")

	# 2. Permanent ownership loss via discard_bound_artifact MUST refund all 3 ranks immediately.
	var disc: Dictionary = s.discard_bound_artifact(aid)
	assert_true(bool(disc.get("ok", false)), "discard_bound_artifact succeeded: %s" % str(disc))
	assert_false(s.player.side_tree_ranks.has(tid), "discard removed item side tree")
	assert_eq(s.player.tree_points, pts_before + 3, "discard refunded all 3 item side tree points")

	# 3. Legacy save with stranded orphaned item tree reconciles ONCE on load and is idempotent on second reload.
	var orphan_tid: String = "item:legacy_orphan_999"
	s.player.side_tree_ranks[orphan_tid] = {"root": 2}
	s.sync_player()
	var saved1: Dictionary = s.to_dict()
	var loaded1 := GameSession.new(s.gd, s.llm, s.tree)
	loaded1.ratings_background = false
	var lr1: Dictionary = loaded1.load_dict(saved1)
	assert_true(bool(lr1.get("ok", false)), "first reload succeeded: %s" % str(lr1))
	assert_false(loaded1.player.side_tree_ranks.has(orphan_tid), "load_dict reconciled orphaned item tree")
	assert_eq(loaded1.player.tree_points, pts_before + 5, "reconcile recovered 2 stranded points once")

	var saved2: Dictionary = loaded1.to_dict()
	var loaded2 := GameSession.new(s.gd, s.llm, s.tree)
	loaded2.ratings_background = false
	var lr2: Dictionary = loaded2.load_dict(saved2)
	assert_true(bool(lr2.get("ok", false)), "second reload succeeded")
	assert_eq(loaded2.player.tree_points, pts_before + 5, "second reload does NOT double-refund")

	loaded2.shutdown()
	loaded1.shutdown()
	s.shutdown()


func test_quest_deliver_is_zero_season() -> void:
	var s := _fresh_clean_session(4242)
	var herb: Dictionary = s.items.herb("thanh_thao", 5.0)
	herb["owner_id"] = s.player.id
	var hid: String = s.db.add("items", herb)
	var tid: String = "item:%s" % hid
	s.player.side_tree_ranks[tid] = {"leaf": 1}
	var pts_before: int = s.player.tree_points

	var qid: String = "q_wave_b1_deliver"
	s.db.put(
		QuestService.TABLE_QUESTS,
		{
			"id": qid,
			"template_id": "qt_deliver_test",
			"title": "Test Delivery",
			"state": "active",
			"player_id": s.player.id,
			"issuer_id": "",
			"issuer_kind": "board",
			"place_id": s.player.location_id,
			"stage_index": 0,
			"accepted_season": s.season_index(),
			"deadline_season": s.season_index() + 8,
			"stages": [
				{
					"kind": "deliver",
					"place_id": s.player.location_id,
					"item_class": "herb",
					"item_id": hid,
					"done": false,
				}
			],
			"rewards": {"linh_thach": 0},
		}
	)
	var season_before: int = s.season_index()
	var res: Dictionary = s.quest_deliver(qid, hid)
	assert_true(bool(res.get("ok", false)), "quest_deliver succeeded: %s" % str(res))
	assert_eq(s.season_index(), season_before, "quest_deliver spends 0 seasons")
	assert_eq(int(res.get("seasons_spent", -1)), 0, "quest_deliver reports seasons_spent == 0")
	assert_false(bool(res.get("action_spent", true)), "quest_deliver reports action_spent == false")
	assert_eq(s.player.tree_points, pts_before + 1, "delivered item side tree points refunded")
	s.shutdown()


func test_watch_auction_and_multi_runner_wake_stops_and_persistence() -> void:
	var s := _fresh_clean_session(4242)
	# Ensure safe seclusion location and non-bottleneck player.
	s.player.home_id = s.player.location_id
	s.player.realm_index = 0
	s.player.stage = 0
	s.player.tu_vi = 0.0
	s.player.tam_ma = 0.0
	s.player.linh_thach = 5000

	# 1. watch_auction persists on auction record and retreat_wake_prefs round-trips across save/load.
	var aid: String = "auc_wave_b1_watch"
	s.db.put(
		MarketAuctions.TABLE,
		{
			"id": aid,
			"place_id": s.player.location_id,
			"status": "announced",
			"fire_season": s.season_index() + 2,
			"lots": [],
		}
	)
	var wr: Dictionary = s.watch_auction(aid, true)
	assert_true(bool(wr.get("ok", false)), "watch_auction succeeded: %s" % str(wr))
	assert_true(wr.get("lines") is Array and not Array(wr.get("lines", [])).is_empty(), "watch_auction returns non-empty lines array")
	assert_true(bool(s.db.peek_record(MarketAuctions.TABLE, aid).get("watched", false)), "auction watched persisted")

	var pr: Dictionary = s.set_retreat_wake_prefs({"open_secret_realm": true, "ripe_herb": true})
	assert_true(bool(pr.get("ok", false)), "set_retreat_wake_prefs succeeded")
	var saved: Dictionary = s.to_dict()
	var reloaded := GameSession.new(s.gd, s.llm, s.tree)
	reloaded.ratings_background = false
	assert_true(bool(reloaded.load_dict(saved).get("ok", false)), "reload with wake prefs succeeded")
	assert_true(bool(reloaded.retreat_wake_prefs.get("open_secret_realm", false)), "open_secret_realm pref persisted")
	assert_true(bool(reloaded.retreat_wake_prefs.get("ripe_herb", false)), "ripe_herb pref persisted")
	assert_true(bool(reloaded.db.peek_record(MarketAuctions.TABLE, aid).get("watched", false)), "watched auction persisted")
	reloaded.shutdown()

	# 2. Watched auction wake stop fires when open_season is within max(1, ceil(travel_eta)).
	var mb: Dictionary = s.multi_begin("closed_door", {"years": 3})
	assert_true(bool(mb.get("ok", false)), "multi_begin closed_door succeeded: %s" % str(mb))
	var st1: Dictionary = s.multi_step()
	assert_true(bool(st1.get("ok", false)), "step 1 ok")
	assert_true(bool(st1.get("paused", false)), "paused for watched_auction")
	assert_eq(str(st1.get("stop_reason", "")), "watched_auction", "stop_reason == watched_auction")
	assert_true(st1.has("retained_tu_vi") and st1.has("discarded_tu_vi"), "stepped closed_door reports retained_tu_vi and discarded_tu_vi")
	s.multi_end()

	# Clear watched auction so next wake stops can be verified cleanly.
	s.watch_auction(aid, false)

	# 3. Quest deadline wake stop fires when seasons_until_deadline <= remaining_seasons_with_travel.
	s.db.put(
		QuestService.TABLE_QUESTS,
		{
			"id": "q_wake_b1",
			"template_id": "qt_wake",
			"title": "Urgent Quest",
			"state": "active",
			"player_id": s.player.id,
			"place_id": s.player.location_id,
			"stage_index": 0,
			"accepted_season": s.season_index(),
			"deadline_season": s.season_index() + 2,
			"stages": [{"kind": "mission", "place_id": s.player.location_id, "seasons": 2, "done": false}],
		}
	)
	assert_true(bool(s.multi_begin("closed_door", {"years": 3}).get("ok", false)), "multi_begin for quest wake")
	var st_q: Dictionary = s.multi_step()
	assert_true(bool(st_q.get("paused", false)), "paused for quest_deadline")
	assert_eq(str(st_q.get("stop_reason", "")), "quest_deadline", "stop_reason == quest_deadline")
	s.multi_end()
	s.db.remove(QuestService.TABLE_QUESTS, "q_wake_b1")

	# 4. Heart demon wake stop fires when tam_ma crosses >= 40.0.
	s.player.tam_ma = 30.0
	assert_true(bool(s.multi_begin("closed_door", {"years": 3}).get("ok", false)), "multi_begin for heart demon")
	s.player.tam_ma = 46.0
	var st_hd: Dictionary = s.multi_step()
	assert_true(bool(st_hd.get("paused", false)), "paused for heart_demon")
	assert_eq(str(st_hd.get("stop_reason", "")), "heart_demon", "stop_reason == heart_demon")
	s.multi_end()
	s.player.tam_ma = 0.0

	# 5. Upkeep shortfall wake stop fires before annual upkeep tick when LT < due.
	s.player.formations["tu_linh"] = 3
	s.player.linh_thach = 0
	# Advance to season 2 so after 1 step we sit on season 3 (right before yearly upkeep tick).
	s.season = 2
	assert_true(bool(s.multi_begin("closed_door", {"years": 3}).get("ok", false)), "multi_begin for upkeep")
	var st_up: Dictionary = s.multi_step()
	assert_true(bool(st_up.get("paused", false)), "paused for upkeep_shortfall")
	assert_eq(str(st_up.get("stop_reason", "")), "upkeep_shortfall", "stop_reason == upkeep_shortfall")
	s.multi_end()

	s.shutdown()


func test_sect_pavilion_learn_and_treasury_buy_zero_gap() -> void:
	var s := _fresh_clean_session(4242)
	var sec: Dictionary = _pick_great_sect_with_pavilion(s)
	assert_false(sec.is_empty(), "found great sect with pavilion manuals")
	var sid: String = str(sec.id)
	var hq_id: String = str(sec.get("hq_place_id", ""))
	assert_true(hq_id != "", "great sect has hq_place_id")
	s.player.sect_id = sid
	s.player.sect_rank = "truong_lao"
	s.player.linh_thach = 50000
	var mrec: Dictionary = s.sect_members.record(sid, s.player.id)
	mrec["standing"] = 80.0
	mrec["contribution"] = 50000
	s.db.put(SectMembers.TABLE, mrec)
	s.sync_player()

	# 0. Location gate (WB-P2-09): remote Pavilion learn & Treasury buy are refused when away from sect HQ/hall.
	if s.player.location_id == hq_id:
		for raw_p in s.db.all("places"):
			if raw_p is Dictionary:
				var pid: String = str((raw_p as Dictionary).get("id", ""))
				if pid != "" and pid != hq_id and str((raw_p as Dictionary).get("sect_id", "")) != sid:
					s.player.location_id = pid
					break
		s.sync_player()
	var catalog: Array = SectMembers.pavilion_manuals_for(s.player, sec, s.gd, s.db)
	var target_entry: Dictionary = {}
	for raw_e in catalog:
		if raw_e is Dictionary and bool((raw_e as Dictionary).get("can_acquire", false)):
			target_entry = raw_e as Dictionary
			break
	assert_false(target_entry.is_empty(), "found eligible pavilion manual")
	var tech_id: String = str(target_entry.tech_id)
	var lr_far: Dictionary = s.learn_sect_cong_phap(tech_id)
	assert_false(bool(lr_far.get("ok", true)), "remote learn_sect_cong_phap refused")
	assert_eq(str(lr_far.get("reason", "")), "not_at_sect", "remote learn refused with not_at_sect")
	var br_far: Dictionary = s.buy_sect_treasury_item(0)
	assert_false(bool(br_far.get("ok", true)), "remote buy_sect_treasury_item refused")
	assert_eq(str(br_far.get("reason", "")), "not_at_sect", "remote treasury buy refused with not_at_sect")

	# Move player to sect HQ for local Pavilion & Treasury actions.
	s.player.location_id = hq_id
	s.sync_player()

	# 1. Scripture Pavilion learn
	var cp_before: int = int(s.sect_members.record(sid, s.player.id).get("contribution", 0))
	var lr: Dictionary = s.learn_sect_cong_phap(tech_id)
	assert_true(bool(lr.get("ok", false)), "learn_sect_cong_phap succeeded: %s" % str(lr))
	assert_true(s.player.techniques.has(tech_id), "technique added to player.techniques")
	assert_eq(
		int(s.sect_members.record(sid, s.player.id).get("contribution", 0)),
		cp_before - int(lr.get("contribution_spent", 0)),
		"contribution deducted cleanly"
	)
	var lr_dup: Dictionary = s.learn_sect_cong_phap(tech_id)
	assert_false(bool(lr_dup.get("ok", true)), "re-learning same pavilion manual rejected")

	# 2. Sect Treasury anti-flip pricing check (Opus P2-3): stone_cost >= max NPC city market sell price.
	var stock_now: Array = SectEconomy.treasury_stock_for(sec, s.season_index(), s.gd)
	assert_false(stock_now.is_empty(), "sect treasury has seasonal stock")
	var eco_cfg: Dictionary = s.gd.file(WorldEconomy.FILE)
	for raw_st in stock_now:
		if not (raw_st is Dictionary):
			continue
		var st_e: Dictionary = raw_st as Dictionary
		var e_kind: String = str(st_e.get("kind", ""))
		var e_val: int = int(st_e.get("unit_value", 0))
		var e_qty: int = maxi(1, int(st_e.get("qty", 1)))
		var max_sell: int = (
			EconomyRules.sell_price(eco_cfg, float(e_val), 1.0, true, "city") * e_qty
			if e_kind in ["herb", "material"]
			else EconomyRules.sell_price_ceil_universal(eco_cfg, float(e_val), 1.0, "city") * e_qty
		)
		assert_true(
			int(st_e.get("stone_cost", 0)) >= max_sell,
			"treasury entry %s stone_cost (%d) >= max city sell (%d) to prevent LT flipping"
			% [str(st_e.get("template", "")), int(st_e.get("stone_cost", 0)), max_sell]
		)

	# 3. Cargo cap gate (WB-P1-09): full cargo refuses treasury buy before charging LT/CP.
	var cap_n: int = Market.cargo_capacity(s.gd, s.db, s.player.id)
	var cur_wt: int = Market.cargo_weight(s.gd, s.db, s.player.id)
	var filler_id: String = s.db.add("items", {
		"kind": "artifact",
		"template": "kiem",
		"slot": "weapon",
		"name": "Heavy Cargo Filler",
		"tier": 0,
		"grade": 0,
		"weight": maxi(1, cap_n - cur_wt),
		"value": 10,
		"owner_id": s.player.id,
	})
	var lt_cap_before: int = s.player.linh_thach
	var cp_cap_before: int = int(s.sect_members.record(sid, s.player.id).get("contribution", 0))
	var br_full: Dictionary = s.buy_sect_treasury_item(0)
	assert_false(bool(br_full.get("ok", true)), "treasury buy refused when cargo full")
	assert_eq(str(br_full.get("reason", "")), "over_cargo_capacity", "over_cargo_capacity reason returned")
	assert_eq(s.player.linh_thach, lt_cap_before, "no LT charged when over_cargo_capacity")
	assert_eq(int(s.sect_members.record(sid, s.player.id).get("contribution", 0)), cp_cap_before, "no CP charged when over_cargo_capacity")
	s.db.remove("items", filler_id)

	# 4. Sect Treasury buy with MoneyLedger zero-gap conservation
	var ledger := MoneyLedger.new(s.db, s.player)
	ledger.open_season()
	var treas_before: float = float(s.db.peek_record("sects", sid).get("treasury", 0.0))
	var lt_before: int = s.player.linh_thach
	var br: Dictionary = s.buy_sect_treasury_item(0)
	assert_true(bool(br.get("ok", false)), "buy_sect_treasury_item(0) succeeded: %s" % str(br))
	var spent_lt: int = int(br.get("stone_spent", 0))
	assert_true(spent_lt > 0, "treasury purchase spent positive LT")
	assert_eq(s.player.linh_thach, lt_before - spent_lt, "player LT reduced by exact stone_spent")
	assert_true(
		absf(float(s.db.peek_record("sects", sid).get("treasury", 0.0)) - (treas_before + float(spent_lt))) < 0.01,
		"sect treasury credited by exact stone_spent"
	)
	var books_close: Dictionary = ledger.season_check()
	assert_true(
		absf(float(books_close.get("gap", 999.0))) < 0.01,
		"MoneyLedger conservation gap == 0 (zero leak), got %s" % str(books_close)
	)
	var new_item: Dictionary = s.db.peek_record("items", str(br.get("item_id", "")))
	assert_eq(str(new_item.get("owner_id", "")), s.player.id, "treasury item delivered to player")
	var br_dup: Dictionary = s.buy_sect_treasury_item(0)
	assert_false(bool(br_dup.get("ok", true)), "same treasury slot cannot be bought twice in same season")
	s.shutdown()


func test_sect_headship_levers_enforcement_and_yearly_stipend() -> void:
	var s := _fresh_clean_session(4242)
	var sec: Dictionary = _pick_great_sect_with_pavilion(s)
	assert_false(sec.is_empty(), "found great sect")
	var sid: String = str(sec.id)
	s.player.sect_id = sid
	s.player.sect_rank = "ngoai_mon"
	s.player.realm_index = 2
	s.player.linh_thach = 10000
	var srec: Dictionary = s.db.get_record("sects", sid)
	srec["treasury"] = 500000.0
	s.db.put("sects", srec)

	# 1. Yearly stipend scales by stipend_rank_mult and credits stipend_contribution_per_year_by_rank.
	var mrec: Dictionary = s.sect_members.record(sid, s.player.id)
	mrec["contribution"] = 0
	s.db.put(SectMembers.TABLE, mrec)
	var lt0: int = s.player.linh_thach
	s._yearly()
	var got_outer: int = s.player.linh_thach - lt0
	var cp_outer: int = int(s.sect_members.record(sid, s.player.id).get("contribution", 0))

	s.player.sect_rank = "truong_lao"
	var lt1: int = s.player.linh_thach
	s._yearly()
	var got_elder: int = s.player.linh_thach - lt1
	var cp_elder: int = int(s.sect_members.record(sid, s.player.id).get("contribution", 0)) - cp_outer
	assert_true(got_outer > 0, "outer disciple received positive stipend")
	assert_true(got_elder > got_outer, "elder stipend scales strictly above outer stipend via stipend_rank_mult")
	assert_true(cp_elder > cp_outer, "elder yearly contribution scales strictly above outer disciple")

	# 2. Claim open head succession -> tong_chu, then dial lever passes live year/season.
	s.player.realm_index = 4
	mrec = s.sect_members.record(sid, s.player.id)
	mrec["standing"] = 90.0
	mrec["contribution"] = 50000
	s.db.put(SectMembers.TABLE, mrec)
	srec = s.db.get_record("sects", sid)
	srec["pending_head_succession"] = {
		"status": "open",
		"player_id": s.player.id,
		"expires_season": s.season_index() + 8,
	}
	# Ensure root satisfies admission for test determinism.
	if s.player.linh_can != null:
		for el in SectAdmission.base_elements_of(s.gd, srec):
			s.player.linh_can.elements[str(el)] = 90.0
	s.db.put("sects", srec)
	s.sync_player()

	# WB-P1-12: While a living incumbent leader holds the seat, claim_sect_head_succession MUST refuse.
	var prev_leader_id: String = str(srec.get("leader_id", ""))
	if prev_leader_id != "" and prev_leader_id != s.player.id and bool(s.db.peek_record("people", prev_leader_id).get("alive", false)):
		var cl_contested: Dictionary = s.claim_sect_head_succession()
		assert_false(bool(cl_contested.get("ok", true)), "claim_sect_head_succession refuses contested seat with living incumbent")
		assert_eq(str(cl_contested.get("reason", "")), "contested_seat", "refusal reason is contested_seat")
	# Vacate seat -> uncontested claim succeeds cleanly.
	srec = s.db.get_record("sects", sid)
	srec["leader_id"] = ""
	s.db.put("sects", srec)
	var cl: Dictionary = s.claim_sect_head_succession()
	assert_true(bool(cl.get("ok", false)), "claim_sect_head_succession succeeded on vacant seat: %s" % str(cl))
	assert_eq(s.player.sect_rank, "tong_chu", "player promoted to tong_chu")
	while s.has_pending_event():
		s.choose(0)
	if s.has_pending_mercy():
		s.choose_mercy(false)

	var dl: Dictionary = s.use_sect_lever_dial("tax", 1)
	assert_true(bool(dl.get("ok", false)), "use_sect_lever_dial succeeded: %s" % str(dl))

	# 3. Challenge for headship runs real pure-arena FightCore duel against rival Elder/incumbent.
	s.player.sect_rank = "truong_lao"
	# Hold combat pill + laid diagram to verify pure-arena duel leaves both untouched (WB-P1-10, Codex #10).
	var belt_pill: Dictionary = s.items.pill("hoi_linh_dan", 1, 2)
	if belt_pill.is_empty():
		belt_pill = {"kind": "pill", "template": "hoi_linh_dan", "name": "Hồi Linh Đan", "quality": 1, "qty": 2, "value": 50}
	belt_pill["owner_id"] = s.player.id
	var belt_pid: String = s.db.add("items", belt_pill)
	s.player.diagram = {"id": "bat_quai_tran", "level": 1, "lay": true, "placement": []}
	var lt_before_duel: int = s.player.linh_thach
	srec = s.db.get_record("sects", sid)
	var rival: Dictionary = {
		"id": "npc_head_rival_b1",
		"name": "Rival Elder",
		"alive": true,
		"is_player": false,
		"sect_id": sid,
		"sect_rank": "truong_lao",
		"realm_index": 1,
		"stage": 0,
		"level": 12,
		"location_id": s.player.location_id,
		"linh_can": {"elements": {"kim": 40.0}, "variants": {}},
		"thien_phu": {"can_cot": 30, "ngo_tinh": 30, "than_thuc": 30, "khi_van": 30, "dao_tam": 30},
	}
	s.db.put("people", rival)
	srec["leader_id"] = "npc_head_rival_b1"
	s.db.put("sects", srec)
	s.sync_player()
	var ch: Dictionary = s.challenge_for_sect_head()
	assert_true(bool(ch.get("ok", false)), "challenge_for_sect_head ran real FightCore duel: %s" % str(ch))
	assert_false(Dictionary(ch.get("fight_summary", {})).is_empty(), "challenge_for_sect_head returned FightCore summary")
	assert_true(bool(Dictionary(ch.get("fight_view", {})).get("ok", false)), "challenge_for_sect_head returned serialized fight_view")
	assert_true(bool(s.db.peek_record("people", "npc_head_rival_b1").get("alive", false)), "head trial duel is nonlethal")
	assert_eq(int(s.db.peek_record("items", belt_pid).get("qty", 0)), 2, "pure-arena head duel does not spend combat pills")
	assert_eq(s.player.linh_thach, lt_before_duel, "pure-arena head duel spends 0 diagram fuel LT")
	s.player.diagram = {}
	while s.has_pending_event():
		s.choose(0)
	if s.has_pending_mercy():
		s.choose_mercy(false)

	# 4. Enforcement Hall expulsion + atonement_expulsion.
	s.player.sect_id = sid
	s.player.sect_rank = "noi_mon"
	s.sect_members.change_standing(sid, s.player.id, -200.0)
	var enf_lines: Array = s._evaluate_sect_enforcement()
	assert_false(enf_lines.is_empty(), "enforcement fired on severe standing breach")
	assert_eq(s.player.sect_id, "", "player expelled from sect on severe standing breach")
	# Advance past atonement cooldown so atone_sect_expulsion succeeds cleanly.
	var mrec_exp: Dictionary = s.sect_members.record(sid, s.player.id)
	mrec_exp["atonement_unlock_season"] = s.season_index()
	s.db.put(SectMembers.TABLE, mrec_exp)
	s.player.linh_thach = 50000
	var atone: Dictionary = s.atone_sect_expulsion(sid)
	assert_true(bool(atone.get("ok", false)), "atone_sect_expulsion succeeded: %s" % str(atone))
	assert_false(bool(s.sect_members.record(sid, s.player.id).get("expelled_from_sect", true)), "expulsion cleared")
	s.shutdown()


func test_ascension_disabled_survival_failure_and_peaceful_retirement() -> void:
	# 1. Guard below Lv 110 pinnacle
	var s_low := _fresh_clean_session(4242)
	assert_false(bool(s_low.attempt_ascension().get("ok", true)), "attempt_ascension blocked below Lv 110")
	assert_false(bool(s_low.retire_peacefully().get("ok", true)), "retire_peacefully blocked below Lv 110")
	s_low.shutdown()

	# 2. Ascension with tribulation_enabled == false -> clean ascended ending
	var s_off := _fresh_clean_session(4242, {"tribulation_enabled": false})
	_seed_l110_pinnacle(s_off)
	var a_off: Dictionary = s_off.attempt_ascension()
	assert_true(bool(a_off.get("ok", false)), "ascension (disabled) succeeded: %s" % str(a_off))
	assert_true(bool(a_off.get("ascended", false)), "ascended == true when tribulation disabled")
	assert_true(bool(a_off.get("ritual_bypassed", false)), "ritual_bypassed == true")
	assert_true(s_off.life_over, "life_over set after ascension")
	assert_true(bool(s_off.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm marked true")
	s_off.shutdown()

	# 3. Ascension 4-wave survival in Continue mode with isolated _test_sanctuary_mult -> ascended ending + escrowed rewards.
	# Also verify arbitrary caller sanctuary_prep_mult is ignored (Codex #08).
	var s_win := _fresh_clean_session(4242, {"tribulation_enabled": true, "playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s_win)
	var heir_id: String = s_win.builds.create_person(s_win.rng, {
		"realm_index": 1,
		"stage": 0,
		"age": 24.0,
		"location_id": s_win.player.location_id,
	})
	Ties.set_master(s_win.gd, s_win.db, heir_id, s_win.player.id, s_win.season_index())
	var q_spoof: Dictionary = GameSession.quote_ascension_sanctuary(s_win, {"sanctuary_prep_mult": 1.99})
	assert_true(absf(float(q_spoof.get("mult", 0.0)) - 1.0) < 0.001, "arbitrary caller sanctuary_prep_mult is ignored")
	s_win.tribulation_fight_fn = func(_req: FightRequest) -> FightResult:
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		fr.seconds = 8.0
		fr.a_end = FighterEnd.new()
		fr.a_end.health = 1000.0
		fr.a_end.health_max = 1000.0
		fr.a_end.linh_luc = 1000.0
		fr.a_end.linh_luc_base = 1000.0
		return fr
	var a_win: Dictionary = s_win.attempt_ascension({"_test_sanctuary_mult": 1.25})
	assert_true(bool(a_win.get("ok", false)), "ascension 4-wave survival succeeded: %s" % str(a_win))
	assert_true(bool(a_win.get("ascended", false)), "ascended == true after 4 waves")
	assert_eq(int(a_win.get("waves_cleared", 0)), 4, "cleared all 4 ascension waves")
	assert_true(absf(float(a_win.get("sanctuary_prep_mult", 1.0)) - 1.25) < 0.001, "_test_sanctuary_mult forwarded")
	assert_true(bool(s_win.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm marked true on 4-wave clear")
	# WB-P1-08 / Codex #04: Continue-mode 4-wave victory escrows earned Ascension reward(s) across save/load into heir estate!
	var esc_ids: Array = Array(a_win.get("ascension_heirlooms_escrowed", []))
	assert_false(esc_ids.is_empty(), "4-wave Continue-mode Ascension escrowed victory reward(s): %s" % str(a_win))
	var saved_asc: Dictionary = JSON.parse_string(JSON.stringify(s_win.to_dict()))
	var s_asc_reload := GameSession.new(s_win.gd, s_win.llm, s_win.tree)
	s_asc_reload.ratings_background = false
	assert_true(bool(s_asc_reload.load_dict(saved_asc).get("ok", false)), "Ascension succession save reloaded cleanly")
	var _Succ := preload("res://src/gameplay/session/session_succession.gd")
	var prev_asc: Dictionary = _Succ.preview_heir_estate(s_asc_reload, heir_id, [])
	assert_true(bool(prev_asc.get("ok", false)), "preview_heir_estate succeeded after Ascension reload")
	var prev_asc_ids: Array = Array(prev_asc.get("ascension_heirloom_ids", []))
	for eid in esc_ids:
		assert_true(prev_asc_ids.has(str(eid)), "escrowed Ascension reward %s visible in heir estate preview" % str(eid))
	var succ_asc: Dictionary = s_asc_reload.succeed_heir(heir_id, {"priority_item_ids": esc_ids})
	assert_true(bool(succ_asc.get("ok", false)), "heir succeeded after Ascension: %s" % str(succ_asc))
	var heir_items_after: Array = s_asc_reload.db.items_of(heir_id).map(func(it): return str(it.id))
	for eid in esc_ids:
		assert_true(heir_items_after.has(str(eid)), "heir received escrowed Ascension reward %s" % str(eid))
	s_asc_reload.shutdown()
	s_win.shutdown()

	# Also verify NO Ascension reward escrow on disabled tribulation, fatal wave defeat, or peaceful retirement!
	var s_off_c := _fresh_clean_session(4242, {"tribulation_enabled": false, "playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s_off_c)
	var a_off_c: Dictionary = s_off_c.attempt_ascension()
	assert_true(Array(a_off_c.get("ascension_heirlooms_escrowed", [])).is_empty(), "disabled tribulation escrows NO Ascension rewards")
	assert_true(_Succ.get_ascension_heirlooms(s_off_c).is_empty(), "world escrow empty when tribulation disabled")
	s_off_c.shutdown()

	# 4. Ascension fatal wave -> normal death/succession (NOT ascended, NO escrowed rewards)
	var s_fail := _fresh_clean_session(4242, {"tribulation_enabled": true, "playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s_fail)
	s_fail.tribulation_fight_fn = func(_req: FightRequest) -> FightResult:
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.B
		fr.ending = FightResult.Ending.KNOCKOUT
		fr.seconds = 5.0
		fr.a_end = FighterEnd.new()
		fr.a_end.health = 0.0
		fr.a_end.health_max = 1000.0
		fr.a_end.linh_luc = 200.0
		fr.a_end.linh_luc_base = 1000.0
		return fr
	var a_fail: Dictionary = s_fail.attempt_ascension()
	assert_true(bool(a_fail.get("ok", false)), "ascension failure resolved cleanly")
	assert_false(bool(a_fail.get("ascended", true)), "ascended == false on fatal wave")
	assert_true(s_fail.life_over, "life_over set on fatal wave")
	assert_false(bool(s_fail.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm stays false on fatal wave")
	assert_true(_Succ.get_ascension_heirlooms(s_fail).is_empty(), "fatal Ascension defeat escrows NO rewards")
	s_fail.shutdown()

	# 5. Peaceful pinnacle retirement (*An nhiên tọa hóa*) -> distinct non-ascension ending, NO escrowed rewards
	var s_ret := _fresh_clean_session(4242, {"playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s_ret)
	var r_ret: Dictionary = s_ret.retire_peacefully()
	assert_true(bool(r_ret.get("ok", false)), "retire_peacefully succeeded: %s" % str(r_ret))
	assert_false(bool(r_ret.get("ascended", true)), "retire_peacefully is non-ascension")
	assert_eq(str(r_ret.get("final_ending", "")), "peaceful_retirement", "final_ending == peaceful_retirement")
	assert_true(s_ret.life_over, "life_over set on peaceful retirement")
	assert_false(bool(s_ret.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm stays false on peaceful retirement")
	assert_true(_Succ.get_ascension_heirlooms(s_ret).is_empty(), "peaceful retirement escrows NO Ascension rewards")
	s_ret.shutdown()


func test_evergreen_tournament_real_fight_core_duel() -> void:
	var s := _fresh_clean_session(4242)
	var sec: Dictionary = _pick_great_sect_with_pavilion(s)
	var sid: String = str(sec.get("id", ""))
	var inc_id: String = "npc_tourney_champ_b1"
	s.db.put(
		"people",
		{
			"id": inc_id,
			"name": "Tournament Champion",
			"alive": true,
			"is_player": false,
			"sect_id": sid,
			"sect_rank": "noi_mon",
			"realm_index": 0,
			"stage": 0,
			"level": 3,
			"location_id": s.player.location_id,
			"linh_can": {"elements": {"hoa": 35.0}, "variants": {}},
			"thien_phu": {"can_cot": 25, "ngo_tinh": 25, "than_thuc": 25, "khi_van": 25, "dao_tam": 25},
		}
	)
	var ws: Dictionary = (
		s.db.get_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
		if s.db.has_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
		else {"id": EvergreenWorldCycles.WORLD_STATE_ID, "cycles": {}, "active": []}
	)
	var cycles: Dictionary = Dictionary(ws.get("cycles", {}))
	var gg: Dictionary = Dictionary(cycles.get(EvergreenWorldCycles.CYCLE_GRAND_GATHERING, {}))
	gg["open_tournament"] = {
		"cycle_index": 1,
		"status": "announced",
		"player_challenged": false,
		"place_id": s.player.location_id,
		"place_name": str(s.db.peek_record("places", s.player.location_id).get("name", "Arena")),
		"host_sect_id": sid,
		"host_sect_name": str(sec.get("name", "Host Sect")),
		"incumbent_id": inc_id,
		"incumbent_name": "Tournament Champion",
		"challenge_deadline_season": s.season_index() + 4,
	}
	cycles[EvergreenWorldCycles.CYCLE_GRAND_GATHERING] = gg
	ws["cycles"] = cycles
	s.db.put("world", ws)

	var tr: Dictionary = s.enter_evergreen_tournament()
	assert_true(bool(tr.get("ok", false)), "enter_evergreen_tournament succeeded: %s" % str(tr))
	assert_true(bool(tr.get("nonlethal", false)), "tournament duel is strictly nonlethal")
	assert_true(s.player.alive, "player stays alive after tournament duel")
	assert_true(bool(s.db.peek_record("people", inc_id).get("alive", false)), "incumbent stays alive after tournament duel")
	assert_false(Dictionary(tr.get("fight_summary", {})).is_empty(), "real FightCore summary returned")
	assert_true(bool(Dictionary(tr.get("fight_view", {})).get("ok", false)), "tournament duel returned serialized fight_view")
	s.shutdown()


func test_discovery_guard_clues_closed_door_bottleneck_and_dual_furnace_quote() -> void:
	var s := _fresh_clean_session(4242)
	# 1. search() returns early BEFORE advancing a season when no searchable clues exist in region.
	if s.knowledge != null:
		s.knowledge.clues.clear()
		var s_before: int = s.season_index()
		var sr_empty: Dictionary = s.search()
		assert_false(bool(sr_empty.get("ok", true)), "search() refuses to burn season without searchable clues")
		assert_eq(str(sr_empty.get("code", "")), "no_searchable_clues", "search() returns no_searchable_clues")
		assert_eq(s.season_index(), s_before, "search() did not advance season")

		# Add a clue, corroborate with a local friendly NPC, then discard it.
		var reg_id: String = str(s.db.peek_record("places", s.player.location_id).get("region_id", ""))
		var cid: String = "clue_b1_test"
		s.knowledge.clues.append(
			{"id": cid, "slot": "slot_b1_test", "kind": "ruin", "region": reg_id, "quality": 0.6, "false": true}
		)
		var npc_id: String = "npc_corrob_b1"
		s.db.put(
			"people",
			{
				"id": npc_id,
				"name": "Friendly Witness",
				"alive": true,
				"is_player": false,
				"is_beast": false,
				"attitude": 50,
				"realm_index": 0,
				"linh_thach": 0,
				"location_id": s.player.location_id,
			}
		)
		Ties.add_pinned(s.gd, s.db, s.player.id, npc_id, "ket_nghia", Ties.now(s.db))
		var cr: Dictionary = s.corroborate_discovery_clue(cid, npc_id)
		assert_true(bool(cr.get("ok", false)), "corroborate_discovery_clue succeeded: %s" % str(cr))
		assert_true(bool(cr.get("debunked", false)), "false clue debunked on corroboration")
		var dr: Dictionary = s.discard_discovery_clue(cid)
		assert_true(bool(dr.get("ok", false)), "discard_discovery_clue succeeded: %s" % str(dr))
		assert_true(s.knowledge.clues.is_empty(), "clue discarded cleanly")

	# 2. Sync closed_door(5) stops cleanly on realm bottleneck & reports retained/discarded tu vi separately.
	s.player.realm_index = 0
	s.player.stage = int(s.gd.realm(0).get("stages", 3)) - 1
	s.player.level = int(s.gd.realm(0).get("max_level", 10))
	var req_tv: float = CultivationRules.level_requirement(s.player, s.gd)
	s.player.tu_vi = maxf(0.0, req_tv - 1.0)
	s.sync_player()
	var cd: Dictionary = s.closed_door(5)
	assert_true(bool(cd.get("ok", false)), "closed_door(5) succeeded")
	assert_eq(int(cd.get("seasons_done", 99)), 1, "closed_door stopped cleanly after hitting bottleneck on season 1")
	assert_eq(str(cd.get("stop_reason", "")), "bottleneck", "stop_reason == bottleneck")
	assert_true(cd.has("retained_tu_vi") and cd.has("discarded_tu_vi"), "reports retained and discarded tu vi separately")
	assert_true(float(cd.get("discarded_tu_vi", 0.0)) > 0.0, "overflow tu vi recorded as discarded_tu_vi")

	# 3. Dual-furnace alchemy sequential budget quote refuses atomically before consuming ingredients or stones.
	var rec_id: String = ""
	for rec in s.gd.recipes():
		if rec is Dictionary and int((rec as Dictionary).get("min_level", 99)) <= 1:
			rec_id = str((rec as Dictionary).get("id", ""))
			break
	assert_true(rec_id != "", "found level-1 alchemy recipe")
	var rdef: Dictionary = s.gd.recipe(rec_id)
	# Grant capability 10 (dual furnace) + enough ingredients for TWO brews.
	s.player.cap_used.erase("10_brew")
	if not s.player.capabilities.has(10):
		s.player.capabilities.append(10)
	for _copy in range(2):
		for ing in Array(rdef.get("ingredients", [])):
			if Alchemy.is_herb_entry(ing):
				for _q in range(int(ing.qty)):
					var hi: Dictionary = s.items.herb(str(ing.herb), float(ing.min_age) + 5.0)
					hi["owner_id"] = s.player.id
					s.db.add("items", hi)
			else:
				var want_el: String = str(ing.element)
				for hd in s.gd.herbs():
					if ItemFactory.herb_elements(hd).has(want_el):
						var hi2: Dictionary = s.items.herb(str(hd.id), 100.0)
						hi2["owner_id"] = s.player.id
						s.db.add("items", hi2)
						break
	var q_full: Dictionary = s.alchemy.quote_batch(s.player, [rdef, rdef], 999999)
	assert_true(bool(q_full.get("ok", false)), "quote_batch succeeds with ample LT")
	var need_lt: int = int(q_full.get("total_lt", 0))
	assert_true(need_lt > 0, "dual-furnace batch requires positive LT")
	s.player.linh_thach = need_lt - 1
	var items_before: int = s.db.items_of(s.player.id).size()
	var br_fail: Dictionary = s.craft(rec_id, rec_id)
	assert_false(bool(br_fail.get("ok", true)), "dual-furnace craft fails atomically when LT is 1 short of sequential quote")
	assert_eq(s.player.linh_thach, need_lt - 1, "no LT deducted on failed dual-furnace quote")
	assert_eq(s.db.items_of(s.player.id).size(), items_before, "no ingredients consumed on failed dual-furnace quote")
	s.shutdown()


func test_buildcraft_respec_and_travel_safe_roads() -> void:
	var s := _fresh_clean_session(4242)
	s.player.linh_thach = 50000
	s.player.tree_points = 5

	# 1. Allocate a leaf on main DaoDo tree, then respec_subtree(leaf) cleanly.
	var start_id: int = s.tree.start_of_character(s.player)
	var adj: Array = Array(s.tree.node(start_id).get("edges", []))
	var leaf_id: int = -1
	for nid_v in adj:
		var nid: int = int(nid_v)
		if not s.player.tree_open.has(nid):
			var ar: Dictionary = s.tree_open(nid)
			if bool(ar.get("ok", false)):
				leaf_id = nid
				break
	if leaf_id >= 0:
		var pts_after_open: int = s.player.tree_points
		var rr: Dictionary = s.respec_subtree(leaf_id, false)
		assert_true(bool(rr.get("ok", false)), "respec_subtree succeeded: %s" % str(rr))
		assert_eq(s.player.tree_points, pts_after_open + 1, "respec_subtree refunded tree point")
		assert_false(s.player.tree_open.has(leaf_id), "respec_subtree closed node")

	# 2. unallocate_mastery & unallocate_way_node delegate cleanly and fail closed when target not allocated.
	var um_bad: Dictionary = s.unallocate_mastery("nonexistent_cluster", false)
	assert_false(bool(um_bad.get("ok", true)), "unallocate_mastery fails closed on unallocated cluster")
	var uw_bad: Dictionary = s.unallocate_way_node("kiem_dao", 999999, false)
	assert_false(bool(uw_bad.get("ok", true)), "unallocate_way_node fails closed on unallocated way node")

	# 3. preview_travel with safe_roads passes live current_abs_season and safe_roads cleanly.
	var dest_id: String = ""
	for raw_p in s.db.all("places"):
		if raw_p is Dictionary:
			var pid: String = str((raw_p as Dictionary).get("id", ""))
			if pid != "" and pid != s.player.location_id and (s.knowledge == null or s.knowledge.knows_place(pid)):
				dest_id = pid
				break
	if dest_id != "":
		var pv_norm: Dictionary = s.preview_travel(dest_id, "ground", null, false)
		var pv_safe: Dictionary = s.preview_travel(dest_id, "ground", null, true)
		assert_true(bool(pv_norm.get("ok", false)), "preview_travel normal succeeded")
		assert_true(bool(pv_safe.get("ok", false)), "preview_travel safe_roads succeeded")
	s.shutdown()


func _activate_catalog_hook_event(s: GameSession, event_id: String) -> bool:
	if event_id == "ev_hook_pinnacle_ascend_revisit":
		EventStore.set_flag(s.db, "world", "ov_pinnacle_hoa_than_110", -1, true)
	s._raise_event_hook("on_season_start", {"template_id": event_id, "chance_override": 1.0})
	if s.has_pending_event() and str(s.pending_event.get("id", "")) == event_id:
		return true
	var raw_ev: Dictionary = {}
	for t in s.templates.hook_templates("on_season_start", true):
		if t is Dictionary and str((t as Dictionary).get("id", "")) == event_id:
			raw_ev = (t as Dictionary).duplicate(true)
			break
	if raw_ev.is_empty():
		return false
	var ctx: Dictionary = s.event_context()
	var env: Dictionary = s.templates.env_from_ctx(ctx)
	var norm: Dictionary = s.validator.normalize(raw_ev, ctx, s.rng, "catalog", {"env": env})
	if not bool(norm.get("ok", false)):
		return false
	var ev: Dictionary = Dictionary(norm.event)
	ev["id"] = event_id
	ev["_template"] = raw_ev
	s._activate_engine_event(ev)
	return s.has_pending_event()


func test_lv110_ascension_hook_live_wiring_via_choose() -> void:
	# 1. ev_hook_pinnacle_hoa_than_110 with tribulation_enabled == true (4-wave win) via REAL GameSession.choose(3).
	var s_win := _fresh_clean_session(4242, {"tribulation_enabled": true, "playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s_win)
	s_win.tribulation_fight_fn = func(_req: FightRequest) -> FightResult:
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		fr.seconds = 6.0
		fr.a_end = FighterEnd.new()
		fr.a_end.health = 1000.0
		fr.a_end.health_max = 1000.0
		fr.a_end.linh_luc = 1000.0
		fr.a_end.linh_luc_base = 1000.0
		return fr
	assert_true(_activate_catalog_hook_event(s_win, "ev_hook_pinnacle_hoa_than_110"), "activated ev_hook_pinnacle_hoa_than_110")
	var r_win: Dictionary = s_win.choose(3)
	assert_true(bool(r_win.get("ok", false)), "choose(3) on Lv 110 hook succeeded: %s" % str(r_win))
	assert_true(bool(r_win.get("ascended", false)), "choose(3) invoked attempt_ascension and ascended")
	assert_eq(str(r_win.get("final_ending", "")), "ascended", "final_ending == ascended")
	assert_eq(int(r_win.get("waves_cleared", 0)), 4, "4 Ascension waves cleared via live choose()")
	assert_false(s_win.has_pending_event(), "pending_event cleared cleanly")
	assert_true(s_win.life_over, "life_over set after Ascension via choose()")
	assert_true(bool(s_win.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm marked true")
	assert_false(Array(r_win.get("ascension_heirlooms_escrowed", [])).is_empty(), "Ascension rewards escrowed via choose()")
	s_win.shutdown()

	# 2. ev_hook_pinnacle_ascend_revisit with tribulation_enabled == true (fatal loss) via REAL GameSession.choose(1).
	var s_loss := _fresh_clean_session(4242, {"tribulation_enabled": true, "playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s_loss)
	s_loss.tribulation_fight_fn = func(_req: FightRequest) -> FightResult:
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.B
		fr.ending = FightResult.Ending.KNOCKOUT
		fr.seconds = 4.0
		fr.a_end = FighterEnd.new()
		fr.a_end.health = 0.0
		fr.a_end.health_max = 1000.0
		fr.a_end.linh_luc = 100.0
		fr.a_end.linh_luc_base = 1000.0
		return fr
	assert_true(_activate_catalog_hook_event(s_loss, "ev_hook_pinnacle_ascend_revisit"), "activated ev_hook_pinnacle_ascend_revisit")
	var r_loss: Dictionary = s_loss.choose(1)
	assert_true(bool(r_loss.get("ok", false)), "choose(1) on revisit hook resolved fatal tribulation cleanly")
	assert_false(bool(r_loss.get("ascended", true)), "fatal wave loss does NOT ascend")
	assert_true(s_loss.life_over, "life_over set on fatal Ascension loss")
	assert_false(bool(s_loss.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm remains false on loss")
	s_loss.shutdown()

	# 3. ev_hook_pinnacle_hoa_than_110 with tribulation_enabled == false via REAL GameSession.choose(3).
	var s_off := _fresh_clean_session(4242, {"tribulation_enabled": false})
	_seed_l110_pinnacle(s_off)
	assert_true(_activate_catalog_hook_event(s_off, "ev_hook_pinnacle_hoa_than_110"), "activated Lv 110 hook with tribulation_enabled == false")
	var r_off: Dictionary = s_off.choose(3)
	assert_true(bool(r_off.get("ok", false)), "choose(3) succeeded with tribulation_enabled == false")
	assert_true(bool(r_off.get("ascended", false)), "ascended == true when tribulation_enabled == false")
	assert_true(s_off.life_over, "life_over set with tribulation_enabled == false")
	assert_true(bool(s_off.player.player_milestones.get("ascended_upper_realm", false)), "ascended_upper_realm marked true")
	s_off.shutdown()


func test_post_seclusion_emergence_and_passive_save_teardown() -> void:
	# 1. 11-season seclusion fires ZERO post-seclusion emergence events.
	var s11 := _fresh_clean_session(4242)
	s11.player.home_id = s11.player.location_id
	s11.player.realm_index = 2
	s11.player.stage = 0
	s11.player.level = 1
	s11.player.tu_vi = 0.0
	s11.player.tam_ma = 0.0
	s11.player.linh_thach = 50000
	s11.sync_player()
	var mb11: Dictionary = s11.multi_begin("closed_door", {"years": 4})
	assert_true(bool(mb11.get("ok", false)), "multi_begin 4y succeeded")
	var guard11: int = 0
	while int(s11._multi_run.get("elapsed_seasons", 0)) < 11 and guard11 < 30:
		guard11 += 1
		var st: Dictionary = s11.multi_step()
		if bool(st.get("done", false)):
			break
		if bool(st.get("paused", false)):
			while s11.has_pending_event():
				s11.choose(0)
			if s11.has_pending_mercy():
				s11.choose_mercy(false)
			if not s11._multi_run.is_empty():
				s11.multi_continue()
	var done11: int = int(s11._multi_run.get("elapsed_seasons", 0))
	assert_eq(done11, 11, "ran exactly 11 seasons")
	assert_false(s11.has_pending_event(), "no pending event before 11-season exit")
	var end11: Dictionary = s11.multi_end()
	assert_false(bool(end11.get("emergence_fired", false)), "11-season seclusion fires NO emergence")
	assert_false(s11.has_pending_event(), "11-season exit leaves no emergence pending event")
	s11.shutdown()

	# 2. 12-season closed_door(3) fires ONE emergence event via direct typed 3-arg call.
	var s12 := _fresh_clean_session(4242)
	s12.player.home_id = s12.player.location_id
	s12.player.realm_index = 2
	s12.player.stage = 0
	s12.player.level = 1
	s12.player.tu_vi = 0.0
	s12.player.tam_ma = 0.0
	s12.player.linh_thach = 50000
	s12.sync_player()
	var cd12: Dictionary = s12.closed_door(3)
	assert_true(bool(cd12.get("ok", false)), "closed_door(3) succeeded: %s" % str(cd12))
	assert_eq(int(cd12.get("seasons_done", 0)), 12, "closed_door(3) completed 12 seasons")
	assert_true(bool(cd12.get("emergence_fired", false)), "12-season closed_door(3) fired post-seclusion emergence")
	assert_true(s12.has_pending_event(), "emergence delivered a pending event")
	assert_true(bool(s12.pending_event.get("post_seclusion_emergence", false)), "pending event tagged post_seclusion_emergence")
	s12.shutdown()

	# 3. Passive save teardown (Codex #07): saving a paused 12-season stepped run MUST NOT fire emergence or mutate RNG/world!
	var s_save := _fresh_clean_session(4242)
	s_save.player.home_id = s_save.player.location_id
	s_save.player.realm_index = 2
	s_save.player.stage = 0
	s_save.player.level = 1
	s_save.player.tu_vi = 0.0
	s_save.player.tam_ma = 0.0
	s_save.player.linh_thach = 50000
	s_save.sync_player()
	assert_true(bool(s_save.multi_begin("closed_door", {"years": 5}).get("ok", false)), "multi_begin 5y succeeded")
	var guard12: int = 0
	while int(s_save._multi_run.get("elapsed_seasons", 0)) < 12 and guard12 < 30:
		guard12 += 1
		var step_r: Dictionary = s_save.multi_step()
		if bool(step_r.get("done", false)):
			break
		if bool(step_r.get("paused", false)):
			while s_save.has_pending_event():
				s_save.choose(0)
			if s_save.has_pending_mercy():
				s_save.choose_mercy(false)
			if not s_save._multi_run.is_empty():
				s_save.multi_continue()
	assert_eq(int(s_save._multi_run.get("elapsed_seasons", 0)), 12, "paused after 12 stepped seasons")
	assert_false(s_save.has_pending_event(), "no pending event before to_dict()")
	var rng_state_before: int = s_save.rng.state
	var world_keys_before: int = s_save.db.all("world").size()
	var last_em_before: int = EventStore.get_var(s_save.db, s_save.player.id, "last_post_seclusion_emergence_season", -999999)
	var saved_d: Dictionary = s_save.to_dict()
	assert_eq(s_save.rng.state, rng_state_before, "to_dict() passive teardown MUST NOT draw from s.rng")
	assert_false(s_save.has_pending_event(), "to_dict() passive teardown MUST NOT trigger post-seclusion emergence")
	assert_eq(s_save.db.all("world").size(), world_keys_before, "to_dict() passive teardown MUST NOT mutate world table")
	assert_eq(
		EventStore.get_var(s_save.db, s_save.player.id, "last_post_seclusion_emergence_season", -999999),
		last_em_before,
		"to_dict() MUST NOT stamp post_seclusion_emergence cooldown"
	)
	assert_false(saved_d.is_empty(), "to_dict() returned valid save dictionary")
	s_save.shutdown()


func test_consign_cancel_unsold_and_sale_side_tree_escrow() -> void:
	var s := _fresh_clean_session(4242)
	s.player.linh_thach = 50000
	# Create an auction at the player's location in announced state.
	var aid: String = "auc_sidetree_b5"
	var s_now: int = s.season_index()
	s.db.put(
		MarketAuctions.TABLE,
		{
			"id": aid,
			"place_id": s.player.location_id,
			"status": "announced",
			"announced_season": s_now,
			"fire_season": s_now + 2,
			"lots": [],
		}
	)
	var art: Dictionary = {
		"kind": "artifact",
		"template": "kiem",
		"slot": "weapon",
		"name": "Tử Tiêu Kiếm",
		"tier": 2,
		"grade": 3,
		"value": 2000,
		"owner_id": s.player.id,
		"bound": false,
	}
	var iid: String = s.db.add("items", art)
	var tid: String = "item:%s" % iid
	var pts_before: int = s.player.tree_points
	s.player.side_tree_ranks[tid] = {"n0": 2, "n1": 1}
	s.sync_player()

	# 1. Consigning MUST NOT refund SideTree points (blocks consign->cancel free respec exploit).
	var money := MoneyLedger.new(s.db, s.player)
	money.open_season()
	var cr: Dictionary = MarketAuctions.consign_item(s.gd, s.db, s.player, s.player.location_id, aid, iid, 1000, s_now, s.seed_value)
	assert_true(bool(cr.get("ok", false)), "consign_item succeeded: %s" % str(cr))
	assert_true(s.player.side_tree_ranks.has(tid), "consign preserves item side_tree_ranks")
	assert_eq(s.player.tree_points, pts_before, "consign refunds 0 tree_points")

	# 2. Save/load while consigned MUST NOT orphan-reconcile the escrowed lot!
	var saved_cons: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var s_cons_rl := GameSession.new(s.gd, s.llm, s.tree)
	s_cons_rl.ratings_background = false
	assert_true(bool(s_cons_rl.load_dict(saved_cons).get("ok", false)), "reload while consigned succeeded")
	assert_true(s_cons_rl.player.side_tree_ranks.has(tid), "reconcile preserves side_tree_ranks while consigned")
	assert_eq(s_cons_rl.player.tree_points, pts_before, "reload while consigned refunds 0 points")
	s_cons_rl.shutdown()

	# 3. Cancel consignment preserves ranks & points.
	var can_r: Dictionary = MarketAuctions.cancel_consignment(s.db, s.player, aid, iid)
	assert_true(bool(can_r.get("ok", false)), "cancel_consignment succeeded: %s" % str(can_r))
	assert_true(s.player.side_tree_ranks.has(tid), "cancel_consignment preserves side_tree_ranks")
	assert_eq(s.player.tree_points, pts_before, "cancel_consignment refunds 0 tree_points")

	# 4. Unsold claim-box return (`claim:<place>:<player>`) treated as valid player escrow on reload.
	var item_rec: Dictionary = s.db.get_record("items", iid)
	item_rec["owner_id"] = MarketAuctions.claim_owner(s.player.location_id, s.player.id)
	s.db.put("items", item_rec)
	var rec_claim: Dictionary = SideTree.reconcile_orphaned_item_trees(s.player, s.db)
	assert_eq(int(rec_claim.get("refunded_points", -1)), 0, "claim-box return is valid escrow, not orphaned")
	assert_true(s.player.side_tree_ranks.has(tid), "claim-box return preserves side_tree_ranks")

	# 5. Re-consign and settle as sold to an NPC buyer -> refunds EXACTLY ONCE (+3 points).
	item_rec["owner_id"] = s.player.id
	s.db.put("items", item_rec)
	var cr2: Dictionary = MarketAuctions.consign_item(s.gd, s.db, s.player, s.player.location_id, aid, iid, 1000, s_now, s.seed_value)
	assert_true(bool(cr2.get("ok", false)), "second consign succeeded")
	var buyer_id: String = s.builds.create_person(s.rng, {
		"realm_index": 2,
		"age": 40.0,
		"location_id": s.player.location_id,
	})
	var buyer_rec: Dictionary = s.db.get_record("people", buyer_id)
	buyer_rec["linh_thach"] = 50000
	s.db.sync_purse(buyer_id)
	s.db.put("people", buyer_rec)
	var auc_rec: Dictionary = s.db.get_record(MarketAuctions.TABLE, aid)
	var target_lot: Dictionary = {}
	for raw_l in Array(auc_rec.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("item_id", "")) == iid:
			target_lot = raw_l as Dictionary
			break
	assert_false(target_lot.is_empty(), "found consigned lot in auction")
	var settle_r: Dictionary = MarketAuctions.settle_lot_direct(
		s.gd, s.db, money, s.player, auc_rec, target_lot,
		{"npc_id": buyer_id, "personal_cap": 50000, "sect_support_est": 0}, 1500, s_now + 2, {}, false
	)
	assert_eq(str(settle_r.get("status", "")), "sold", "lot settled as sold to NPC: %s" % str(settle_r))
	assert_false(s.player.side_tree_ranks.has(tid), "NPC sale removed item side_tree_ranks")
	assert_eq(s.player.tree_points, pts_before + 3, "NPC sale refunded all 3 tree_points exactly once")
	# Subsequent reconcile does NOT double-refund.
	var rec_after: Dictionary = SideTree.reconcile_orphaned_item_trees(s.player, s.db)
	assert_eq(int(rec_after.get("refunded_points", -1)), 0, "post-sale reconcile does NOT double-refund")
	assert_eq(s.player.tree_points, pts_before + 3, "tree_points stays at pts_before + 3")
	s.shutdown()


func test_foreseen_war_room_companion_toggles() -> void:
	var s := _fresh_clean_session(4242)
	s.player.realm_index = 2
	# Seed 1 owned Spirit Beast and 1 owned Spirit Insect Colony.
	var bid: String = "beast_wr_b5"
	s.db.put(
		"people",
		{
			"id": bid,
			"name": "Thanh Lang",
			"nickname": "Thanh Lang",
			"is_beast": true,
			"alive": true,
			"owner_id": s.player.id,
			"realm_index": 1,
			"stage": 0,
			"active_in_combat": true,
			"location_id": s.player.location_id,
		}
	)
	s.player.beasts.append(bid)
	var cid: String = "col_wr_b5"
	s.player.insect_colonies.append({
		"id": cid,
		"species_id": "kim_tam",
		"name": "Kim Tàm",
		"tier": 1,
		"count": 5,
		"deploy_count": 5,
		"mode": "maintain",
		"heirloom_locked": false,
	})
	s.sync_player()

	# 1. Pending AMBUSH event MUST reject companion fight-prep toggles.
	s.pending_event = {
		"id": "ev_test_ambush_b5",
		"title": "Ambush Test",
		"text": "Ambush",
		"choices": [
			{"label": "Fight", "check": {"type": "combat", "situation": "ambush", "enemy": {"realm_index": 1}}}
		],
	}
	var bad_b: Dictionary = s.set_fight_prep_beast_active(bid, false)
	assert_false(bool(bad_b.get("ok", true)), "ambush event rejects beast toggle")
	assert_eq(str(bad_b.get("reason", "")), "not_foreseen_prep", "ambush beast toggle reason == not_foreseen_prep")
	var bad_c: Dictionary = s.set_fight_prep_colony_deploy(cid, 2)
	assert_false(bool(bad_c.get("ok", true)), "ambush event rejects colony deploy toggle")
	assert_eq(str(bad_c.get("reason", "")), "not_foreseen_prep", "ambush colony toggle reason == not_foreseen_prep")

	# 2. Pending FORESEEN event accepts valid beast/colony overrides and rejects unowned IDs.
	var enemy_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"stage": 0,
		"age": 20.0,
		"location_id": s.player.location_id,
	})
	s.pending_event = {
		"id": "ev_test_foreseen_b5",
		"title": "Foreseen War Room Test",
		"text": "Foreseen duel",
		"choices": [
			{
				"label": "Engage",
				"check": {"type": "combat", "situation": "foreseen", "enemy": enemy_id},
				"always": [],
				"success": {"text": "Won.", "effects": []},
				"failure": {"text": "Retreated.", "effects": []},
			}
		],
	}
	var ok_b: Dictionary = s.set_fight_prep_beast_active(bid, false)
	assert_true(bool(ok_b.get("ok", false)), "foreseen event accepts beast toggle: %s" % str(ok_b))
	var ok_c: Dictionary = s.set_fight_prep_colony_deploy(cid, 2)
	assert_true(bool(ok_c.get("ok", false)), "foreseen event accepts colony deploy toggle: %s" % str(ok_c))
	assert_eq(int(ok_c.get("deploy_count", -1)), 2, "colony deploy override set to 2")
	var bad_owned: Dictionary = s.set_fight_prep_beast_active("beast_not_owned_999", false)
	assert_false(bool(bad_owned.get("ok", true)), "unowned beast rejected")
	var bad_col: Dictionary = s.set_fight_prep_colony_deploy("col_missing_999", 1)
	assert_false(bool(bad_col.get("ok", true)), "missing colony rejected")

	# 3. _effective_fight_prep("foreseen") carries overrides; non-foreseen strips them.
	var eff_f: Dictionary = s._effective_fight_prep("foreseen")
	assert_false(bool(Dictionary(eff_f.get("beast_active", {})).get(bid, true)), "foreseen prep passes beast_active[bid]=false")
	assert_eq(int(Dictionary(eff_f.get("deploy_overrides", {})).get(cid, -1)), 2, "foreseen prep passes deploy_overrides[cid]=2")
	var eff_a: Dictionary = s._effective_fight_prep("ambush")
	assert_false(eff_a.has("beast_active"), "ambush prep excludes beast_active overrides")
	assert_false(eff_a.has("deploy_overrides"), "ambush prep excludes deploy_overrides")

	# 4. Settling the fight via real choose(0) clears per-fight companion overrides cleanly.
	var settle_ch: Dictionary = s.choose(0)
	assert_true(bool(settle_ch.get("ok", false)), "foreseen combat choice resolved cleanly: %s" % str(settle_ch))
	assert_true(Dictionary(s._fight_prep_talismans.get("beast_active", {})).is_empty(), "beast_active cleared on fight settlement")
	assert_true(Dictionary(s._fight_prep_talismans.get("deploy_overrides", {})).is_empty(), "deploy_overrides cleared on fight settlement")
	s.pending_event = {}
	s.shutdown()


func test_unified_retreat_entry_six_stream_upkeep_and_quest_planner() -> void:
	var _MR := preload("res://src/gameplay/session/session_multi_runner.gd")
	var s := _fresh_clean_session(4242)
	s.player.home_id = s.player.location_id
	s.player.realm_index = 1
	s.player.stage = 0
	s.player.level = 1
	s.player.tu_vi = 0.0
	s.player.linh_thach = 5000

	# 1. Unified retreat entry validation: <50% focus & existing bottleneck refuse identically in sync & stepped paths.
	s.season_time_used = 0.6
	var sync_low: Dictionary = s.closed_door(1)
	var step_low: Dictionary = s.multi_begin("closed_door", {"years": 1})
	assert_false(bool(sync_low.get("ok", true)), "sync closed_door refuses <50% focus")
	assert_false(bool(step_low.get("ok", true)), "stepped closed_door refuses <50% focus")
	s.season_time_used = 0.0

	s.player.realm_index = 0
	s.player.stage = int(s.gd.realm(0).get("stages", 3)) - 1
	s.player.level = int(s.gd.realm(0).get("max_level", 10))
	s.player.tu_vi = CultivationRules.level_requirement(s.player, s.gd)
	var sync_bn: Dictionary = s.closed_door(1)
	var step_bn: Dictionary = s.multi_begin("closed_door", {"years": 1})
	assert_false(bool(sync_bn.get("ok", true)), "sync closed_door refuses existing bottleneck")
	assert_false(bool(step_bn.get("ok", true)), "stepped closed_door refuses existing bottleneck")

	# Reset to non-bottleneck for upkeep & planner tests.
	s.player.realm_index = 1
	s.player.stage = 0
	s.player.level = 1
	s.player.tu_vi = 0.0

	# 2. 6-stream upkeep estimator: residence rent shortfall pauses BEFORE eviction (seasons_done == 0)!
	var home_p: Dictionary = s.db.get_record("places", s.player.location_id)
	if not (home_p.get("qi", null) is Dictionary):
		home_p["qi"] = {}
	var h_qi: Dictionary = home_p["qi"] as Dictionary
	if not (h_qi.get("residences", null) is Dictionary):
		h_qi["residences"] = {}
	(h_qi["residences"] as Dictionary)[s.player.id] = {
		"tier": "inn",
		"own": false,
		"rent": 50,
		"rent_paid_season": -1,
	}
	s.db.put("places", home_p)
	s.player.linh_thach = 10
	var est_rent: Dictionary = _MR.estimate_next_season_upkeep(s)
	assert_true(int(est_rent.get("residence_lt", 0)) >= 50, "estimate_next_season_upkeep captures residence rent")
	assert_true(int(est_rent.get("total_lt", 0)) >= 50, "total_lt reflects residence rent")
	assert_true(bool(s.multi_begin("closed_door", {"years": 2}).get("ok", false)), "multi_begin for pre-bill rent shortfall")
	var st_rent: Dictionary = s.multi_step()
	assert_true(bool(st_rent.get("paused", false)), "paused BEFORE rent bill eviction")
	assert_eq(str(st_rent.get("stop_reason", "")), "upkeep_shortfall", "stop_reason == upkeep_shortfall")
	assert_eq(int(st_rent.get("elapsed_seasons", -1)), 0, "pre-bill shortfall paused before spending season 0")
	assert_eq(int(st_rent.get("seasons_spent", -1)), 0, "pre-bill shortfall spent 0 seasons")
	s.multi_end()

	# Prepaid insect colony MUST NOT trigger false upkeep shortfall.
	(h_qi["residences"] as Dictionary).erase(s.player.id)
	s.db.put("places", home_p)
	s.player.linh_thach = 0
	s.player.insect_colonies = [{
		"id": "col_prepaid_b5",
		"species_id": "kim_tam",
		"tier": 1,
		"count": 3,
		"mode": "maintain",
		"prepaid_feed_lt": 9999,
		"hatched_this_season": false,
	}]
	var est_prepaid: Dictionary = _MR.estimate_next_season_upkeep(s)
	assert_eq(int(est_prepaid.get("colonies_lt", -1)), 0, "prepaid colony owes 0 LT next season")
	s.player.insect_colonies = []

	# 3. Shared QuestRules.estimate_travel_seasons_to & deliver rem_work == 0 (Codex #15, WB-P2-08).
	var leg_same: Dictionary = QuestRules.estimate_travel_seasons_to(
		s.player.location_id, s.player.location_id, s.gd, s.db, s.knowledge, 0.0, s.season_index()
	)
	assert_true(bool(leg_same.get("reachable", false)), "same-place leg is reachable")
	assert_eq(int(leg_same.get("seasons", -1)), 0, "same-place leg requires 0 seasons")

	var hidden_pid: String = s.db.add("places", {
		"name": "Hidden Cave B5",
		"type": "son",
		"kind": "ruin",
		"hidden": true,
		"links": [],
	})
	var leg_hid: Dictionary = QuestRules.estimate_travel_seasons_to(
		s.player.location_id, hidden_pid, s.gd, s.db, s.knowledge, 0.0, s.season_index()
	)
	assert_false(bool(leg_hid.get("reachable", true)), "unknown hidden place reports reachable == false")

	var q_deliver := {
		"id": "q_del_est_b5",
		"state": "active",
		"stage_index": 0,
		"stages": [{"kind": "deliver", "place_id": s.player.location_id, "done": false}],
	}
	var est_del: Dictionary = QuestRules.estimate_remaining_seasons(s.db, s.player, q_deliver, Callable(), s.gd)
	assert_eq(int(est_del.get("stage_seasons", -1)), 0, "unannotated deliver stage reports stage_seasons == 0")
	assert_eq(int(est_del.get("total_seasons", -1)), 0, "same-place deliver quest reports total_seasons == 0")
	s.shutdown()


func test_sanctuary_quote_parity_and_atomic_ascension_refusal() -> void:
	var s := _fresh_clean_session(4242, {"tribulation_enabled": true, "playthrough_mode": KarmicRules.MODE_CONTINUE})
	_seed_l110_pinnacle(s)

	# Place an intact tinh_that Great Project at player's location with player patronage.
	var gp: Dictionary = GreatProjects.make_record(
		s.player.location_id, 901, "", "tinh_that", 3,
		{"standing_state": GreatProjects.STANDING_INTACT, "patron_ids": {s.player.id: true}}
	)
	s.db.put(GreatProjects.TABLE, gp)
	s.player.linh_thach = 500000
	s.sync_player()

	var q_aff: Dictionary = GameSession.quote_ascension_sanctuary(s)
	assert_true(bool(q_aff.get("eligible", false)), "tinh_that patron at place is sanctuary-eligible")
	assert_true(bool(q_aff.get("affordable", false)), "sanctuary fee is affordable with 500k LT")
	assert_true(float(q_aff.get("mult", 1.0)) > 1.0, "affordable tinh_that quotes mult > 1.0")
	assert_eq(str(q_aff.get("source", "")), "tinh_that", "source == tinh_that")

	# Unaffordable quote drops effective mult to 1.0.
	s.player.linh_thach = 0
	var q_poor: Dictionary = GameSession.quote_ascension_sanctuary(s)
	if float(q_poor.get("fee_lt", 0.0)) > 0.0:
		assert_false(bool(q_poor.get("affordable", true)), "0 LT cannot afford non-zero sanctuary fee")
		assert_true(absf(float(q_poor.get("mult", 0.0)) - 1.0) < 0.001, "unaffordable sanctuary quotes mult == 1.0")

	# ADR-0006 Atomic Refusal: forcing TribulationRunner refusal (pool size 1 < wave_count 4) leaves ALL state unchanged!
	s.player.diagram = {}
	s.player.linh_thach = 500000
	s.tribulation_prep = {"phu_bao_armed": true}
	s.last_tribulation = {"marker": "prior_run"}
	var lt_before: int = s.player.linh_thach
	var prep_before: Dictionary = s.tribulation_prep.duplicate(true)
	var last_tk_before: Dictionary = s.last_tribulation.duplicate(true)
	var rng_before: int = s.rng.state
	var ref_r: Dictionary = s.attempt_ascension({"_test_pool": [{"id": "stub_single"}]})
	assert_false(bool(ref_r.get("ok", true)), "undersized _test_pool causes TribulationRunner refusal")
	assert_eq(s.player.linh_thach, lt_before, "ADR-0006: LT untouched on Ascension refusal")
	assert_eq(s.tribulation_prep, prep_before, "ADR-0006: tribulation_prep untouched on Ascension refusal")
	assert_eq(s.last_tribulation, last_tk_before, "ADR-0006: last_tribulation untouched on Ascension refusal")
	assert_eq(s.rng.state, rng_before, "ADR-0006: rng.state untouched on Ascension refusal")
	assert_false(s.life_over, "ADR-0006: life_over remains false on refusal")

	# Now run live Ascension with winning mock -> exact quoted mult & fee applied!
	s.tribulation_fight_fn = func(_req: FightRequest) -> FightResult:
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		fr.seconds = 5.0
		fr.a_end = FighterEnd.new()
		fr.a_end.health = 1000.0
		fr.a_end.health_max = 1000.0
		fr.a_end.linh_luc = 1000.0
		fr.a_end.linh_luc_base = 1000.0
		return fr
	var fee_expected: int = int(round(float(q_aff.get("fee_lt", 0.0))))
	var a_live: Dictionary = s.attempt_ascension()
	assert_true(bool(a_live.get("ok", false)), "live Ascension with real tinh_that succeeded")
	assert_true(
		absf(float(a_live.get("sanctuary_prep_mult", 1.0)) - float(q_aff.get("mult", 1.0))) < 0.001,
		"live Ascension applied exact quoted sanctuary mult"
	)
	assert_eq(s.player.linh_thach, lt_before - fee_expected, "live Ascension charged exact quoted sanctuary fee_lt")
	s.shutdown()


func test_sect_witnessed_murder_self_defense_and_standing_drop_gate() -> void:
	var s := _fresh_clean_session(4242)
	var sec: Dictionary = _pick_great_sect_with_pavilion(s)
	assert_false(sec.is_empty(), "found great sect")
	var sid: String = str(sec.id)
	var hq_id: String = str(sec.get("hq_place_id", ""))
	# Put player at a neutral non-sect place.
	var neutral_pid: String = ""
	for raw_p in s.db.all("places"):
		if raw_p is Dictionary:
			var pid: String = str((raw_p as Dictionary).get("id", ""))
			if pid != "" and pid != hq_id and str((raw_p as Dictionary).get("sect_id", "")) != sid:
				neutral_pid = pid
				break
	assert_true(neutral_pid != "", "found neutral non-sect place")
	s.player.sect_id = sid
	s.player.sect_rank = "noi_mon"
	s.player.location_id = neutral_pid
	s.sync_player()

	# Clear any existing people of sid at neutral_pid so bystander check is deterministic.
	for raw_pe in s.db.all("people"):
		if raw_pe is Dictionary:
			var pr: Dictionary = raw_pe as Dictionary
			if str(pr.get("id", "")) != s.player.id and str(pr.get("location_id", "")) == neutral_pid and str(pr.get("sect_id", "")) == sid:
				pr["location_id"] = hq_id
				s.db.put("people", pr)

	var victim_id: String = "npc_sect_victim_b5"
	s.db.put("people", {
		"id": victim_id, "name": "Sect Brother", "alive": true, "is_player": false, "is_beast": false,
		"sect_id": sid, "sect_rank": "ngoai_mon", "realm_index": 0, "location_id": neutral_pid,
	})
	var outsider_id: String = "npc_outsider_witness_b5"
	s.db.put("people", {
		"id": outsider_id, "name": "Town Merchant", "alive": true, "is_player": false, "is_beast": false,
		"sect_id": "", "realm_index": 0, "location_id": neutral_pid,
	})

	# 1. Neutral place + ONLY outsider bystander -> NOT witnessed by victim's sect!
	assert_false(s._is_sect_murder_witnessed(victim_id, sid), "outsider bystander alone does NOT witness sect murder")

	# 2. Same-sect living bystander at neutral place -> WITNESSED!
	var sect_wit_id: String = "npc_sect_witness_b5"
	s.db.put("people", {
		"id": sect_wit_id, "name": "Sect Patrol", "alive": true, "is_player": false, "is_beast": false,
		"sect_id": sid, "sect_rank": "noi_mon", "realm_index": 1, "location_id": neutral_pid,
	})
	assert_true(s._is_sect_murder_witnessed(victim_id, sid), "same-sect living member witnesses sect murder")
	s.db.remove("people", sect_wit_id)

	# 3. Victim's sect ground with zero other bystanders -> WITNESSED!
	s.player.location_id = hq_id
	var v_rec: Dictionary = s.db.get_record("people", victim_id)
	v_rec["location_id"] = hq_id
	s.db.put("people", v_rec)
	assert_true(s._is_sect_murder_witnessed(victim_id, sid), "killing on victim's sect ground is always witnessed")

	# 4. Victim-initiated duel (self-defense) downgrades from instant expulsion to standing penalty (Opus P2-6).
	var mrec: Dictionary = s.sect_members.record(sid, s.player.id)
	mrec["standing"] = 50.0
	s.db.put(SectMembers.TABLE, mrec)
	s.pending_mercy = {
		"target_id": victim_id,
		"npc_name": "Sect Brother",
		"place_id": hq_id,
		"choice_index": 0,
		"event": {
			"id": "ev_ambush_sect_self_defense_b5",
			"npc_id": victim_id,
			"situation": "ambush",
			"choices": [{"check": {"type": "combat", "situation": "ambush", "enemy": victim_id}}],
		},
	}
	var mercy_res: Dictionary = s.choose_mercy(true)
	assert_true(bool(mercy_res.get("ok", false)), "choose_mercy(true) resolved cleanly: %s" % str(mercy_res))
	assert_eq(s.player.sect_id, sid, "self-defense kill of victim-initiated aggressor does NOT instantly expel")
	assert_true(
		float(s.sect_members.record(sid, s.player.id).get("standing", 50.0)) < 50.0,
		"self-defense kill still applies standing penalty"
	)

	# 5. Standing-drop gate in choose() (Opus P3-2): neutral event with no standing drop does NOT fire enforcement.
	mrec = s.sect_members.record(sid, s.player.id)
	mrec["standing"] = -15.0
	s.db.put(SectMembers.TABLE, mrec)
	s.pending_event = {
		"id": "ev_neutral_no_drop_b5",
		"title": "Quiet Tea",
		"text": "Nothing happens.",
		"choices": [
			{"label": "Sip tea", "check": {"type": "none"}, "always": [], "success": {"text": "Calm.", "effects": []}}
		],
	}
	var ch_neu: Dictionary = s.choose(0)
	assert_true(bool(ch_neu.get("ok", false)), "neutral event choice succeeded")
	var joined_lines: String = "\n".join(Array(ch_neu.get("lines", [])).map(func(x): return str(x)))
	assert_false(joined_lines.contains("Enforcement Hall"), "no enforcement evaluation when standing did not drop")
	s.shutdown()


func test_wave_c5_guards_plain_order_preset_preserve_and_fight_prep_scoping() -> void:
	var s := _fresh_clean_session(4242)
	s.player.realm_index = 2
	s.player.linh_thach = 50000

	# Ensure player has at least 2 unguarded regular arts in Plain Row.
	var lib_arts: Dictionary = Dictionary(s.gd.file("combat_library").get("arts", {}))
	var picked: Array[String] = []
	for raw_aid in lib_arts.keys():
		var aid: String = str(raw_aid)
		var ad: Dictionary = lib_arts[aid] as Dictionary
		if (
			float(ad.get("c_art", 0.0)) > 0.5
			and Array(ad.get("guards", [])).is_empty()
			and Dictionary(ad.get("requires", {})).is_empty()
			and Array(ad.get("movements", [])).is_empty()
			and float(ad.get("escape", 0.0)) <= 0.0
		):
			picked.append(aid)
			if picked.size() >= 2:
				break
	assert_eq(picked.size(), 2, "found 2 unguarded damage arts")
	s.player.techniques["c5_test_tech"] = {
		"def": {
			"tech_id": "c5_test_tech",
			"name": "C5 Test Tech",
			"tier": 1,
			"tech_kind": "main",
			"names": ["hoa"],
			"layers": 6,
			"bonuses": [],
			"abilities": [
				{"ability_id": picked[0], "unlock_layer": 1},
				{"ability_id": picked[1], "unlock_layer": 1},
			],
			"origin": "authored",
		},
		"layer": 3,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	s.player.main_tech = "c5_test_tech"
	s.set_diagram_preset("foreseen", "")
	s.sync_player()

	# 1. set_art_guard validation, text_key/params, and reorder_plain_art deterministic live cast change
	var bad_g: Dictionary = s.set_art_guard(picked[0], [{"read": "invalid.xyz", "op": ">=", "value": 1.0}])
	assert_false(bool(bad_g.get("ok", true)), "set_art_guard rejects invalid readable")
	var ok_g: Dictionary = s.set_art_guard(picked[0], [{"read": "foe.hp_share", "op": "<=", "value": 0.35}])
	assert_true(bool(ok_g.get("ok", false)), "set_art_guard accepts valid finisher guard: %s" % str(ok_g))
	assert_eq(str(ok_g.get("text_key", "")), "ui.formation.guard_updated", "set_art_guard returns localized text_key")
	assert_eq(str(Dictionary(ok_g.get("params", {})).get("art_id", "")), picked[0], "set_art_guard returns params.art_id")
	var prof_after_g: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, s.sheet())
	assert_true(prof_after_g.arts[0].has_user_guard, "session set_art_guard compiles has_user_guard == true")
	assert_true(bool(s.set_art_guard(picked[0], []).get("ok", false)), "clearing art guard succeeds")

	var reord: Dictionary = s.reorder_plain_art(picked[1], -1)
	assert_true(bool(reord.get("ok", false)), "reorder_plain_art succeeds: %s" % str(reord))
	assert_eq(str(reord.get("text_key", "")), "ui.formation.plain_order_updated", "reorder_plain_art returns text_key")
	var prof_reord: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, s.sheet())
	assert_eq(str(prof_reord.arts[0].id), picked[1], "reorder_plain_art moves picked[1] to Plain-Row slot 0")

	# 2. Codex #01: set_diagram_preset preserves custom placement when reselecting same named preset!
	var diag_id: String = "truong_xa"
	s.learn_diagram(diag_id)
	assert_true(bool(s.set_diagram_preset("foreseen", diag_id, true).get("ok", false)), "set foreseen diagram")
	assert_true(bool(s.place_diagram_art(1, picked[1], "foreseen").get("ok", false)), "custom node 1 placement")
	assert_true(bool(s.place_diagram_art(2, picked[0], "foreseen").get("ok", false)), "custom node 2 placement")
	var custom_pl: Array = Array(s.player.diagram_preset_foreseen.get("placement", [])).duplicate(true)
	var resel: Dictionary = s.set_diagram_preset("foreseen", diag_id, false)
	assert_true(bool(resel.get("ok", false)), "reselecting same foreseen preset succeeds")
	assert_eq(
		Array(s.player.diagram_preset_foreseen.get("placement", [])),
		custom_pl,
		"reselecting active foreseen preset preserves custom placement verbatim"
	)
	assert_false(bool(s.player.diagram_preset_foreseen.get("lay", true)), "reselection still applies explicit lay_opt=false")
	assert_true(bool(s.set_diagram_preset("foreseen", "").get("ok", false)), "explicit empty id clears to Plain Row")
	assert_true(s.player.diagram_preset_foreseen.is_empty(), "foreseen preset cleared to Plain Row")

	# 3. Seed beast + colony + alarm array at home abode for Codex #04 / #10 fight prep scoping tests
	var bid: String = "beast_c5_prep"
	s.db.put("people", {
		"id": bid, "name": "Bạch Hổ", "nickname": "Bạch Hổ", "is_beast": true, "alive": true,
		"owner_id": s.player.id, "realm_index": 1, "stage": 0, "loyalty": 90,
		"active_in_combat": true, "location_id": s.player.location_id,
	})
	s.player.beasts.append(bid)
	var cid: String = "col_c5_prep"
	s.player.insect_colonies.append({
		"id": cid, "species_id": "kim_tam", "name": "Kim Tàm", "tier": 1,
		"count": 6, "deploy_count": 6, "mode": "maintain", "heirloom_locked": false,
	})
	s.player.home_id = s.player.location_id
	var home_rec: Dictionary = s.db.get_record("places", s.player.home_id)
	if not (home_rec.get("qi", null) is Dictionary):
		home_rec["qi"] = {}
	if not ((home_rec["qi"] as Dictionary).get("abode", null) is Dictionary):
		(home_rec["qi"] as Dictionary)["abode"] = {}
	((home_rec["qi"] as Dictionary)["abode"] as Dictionary)["alarm_array"] = true
	s.db.put("places", home_rec)
	s.sync_player()

	# 3a. Codex #10: Alarm-upgraded home Ambush upgrades to Foreseen across toggles AND choose() settlement!
	var foe_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0, "stage": 0, "age": 22.0, "location_id": s.player.location_id,
	})
	s.pending_event = {
		"id": "ev_c5_home_ambush_alarm",
		"title": "Home Ambush With Alarm",
		"text": "Raiders approach your abode.",
		"place_id": s.player.home_id,
		"choices": [{
			"label": "Meet them",
			"check": {"type": "combat", "situation": "ambush", "enemy": foe_id},
			"always": [],
			"success": {"text": "Repelled.", "effects": []},
			"failure": {"text": "Wounded.", "effects": []},
		}],
	}
	var tog_b_alarm: Dictionary = s.set_fight_prep_beast_active(bid, false)
	assert_true(bool(tog_b_alarm.get("ok", false)), "alarm-upgraded home Ambush permits beast toggle: %s" % str(tog_b_alarm))
	var tog_c_alarm: Dictionary = s.set_fight_prep_colony_deploy(cid, 2)
	assert_true(bool(tog_c_alarm.get("ok", false)), "alarm-upgraded home Ambush permits colony deploy toggle: %s" % str(tog_c_alarm))
	var ch_alarm: Dictionary = s.choose(0)
	assert_true(bool(ch_alarm.get("ok", false)), "alarm-upgraded home Ambush resolves cleanly")
	var snap_alarm: Dictionary = s.resolver.last_fight_snapshot()
	assert_eq(str(snap_alarm.get("situation", "")), "foreseen", "alarm upgraded fight situation to foreseen")
	assert_false(
		bool(Dictionary(Dictionary(snap_alarm.get("fight_prep_a", {})).get("beast_active", {})).get(bid, true)),
		"choose() delivered beast_active override to alarm-upgraded home Ambush"
	)
	assert_true(Dictionary(s._fight_prep_talismans.get("beast_active", {})).is_empty(), "settlement cleared beast_active")
	assert_true(Dictionary(s._fight_prep_talismans.get("deploy_overrides", {})).is_empty(), "settlement cleared deploy_overrides")
	if s.has_pending_mercy():
		s.choose_mercy(false)
	s.pending_event = {}

	# 3b. Explicit clear_fight_prep() wipes all one-fight overrides (cancel path)
	assert_true(bool(s.set_fight_prep_beast_active(bid, false).get("ok", false)))
	assert_true(bool(s.set_fight_prep_colony_deploy(cid, 1).get("ok", false)))
	var clr: Dictionary = s.clear_fight_prep()
	assert_true(bool(clr.get("ok", false)), "clear_fight_prep succeeded")
	assert_true(Dictionary(s._fight_prep_talismans.get("beast_active", {})).is_empty(), "clear_fight_prep cleared beast_active")
	assert_true(Dictionary(s._fight_prep_talismans.get("deploy_overrides", {})).is_empty(), "clear_fight_prep cleared deploy_overrides")

	# 3c. Codex #04: Social spar receives fight_prep, serializes fight_view for replay, and clears prep after!
	var spar_npc_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0, "stage": 0, "age": 22.0, "location_id": s.player.location_id,
	})
	var spar_npc: Dictionary = s.db.get_record("people", spar_npc_id)
	spar_npc["attitude"] = 80
	spar_npc["met_player"] = true
	s.db.put("people", spar_npc)
	assert_true(bool(s.set_fight_prep_beast_active(bid, false).get("ok", false)), "armed beast_active before spar")
	var spar_res: Dictionary = s.interact(spar_npc_id, "spar")
	assert_true(bool(spar_res.get("ok", false)), "spar succeeded: %s" % str(spar_res))
	if bool(spar_res.get("accepted", false)):
		assert_true(
			spar_res.has("fight_view") and bool(Dictionary(spar_res.get("fight_view", {})).get("ok", false)),
			"accepted spar returns valid serialized fight_view for MapScreen replay"
		)
	assert_true(Dictionary(s._fight_prep_talismans.get("beast_active", {})).is_empty(), "spar settlement cleared beast_active")

	# 3d. Codex #04: Quest defeat stage receives fight_prep and clears prep after settlement!
	var q_foe_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0, "stage": 0, "age": 22.0, "location_id": s.player.location_id,
	})
	var qid_c5: String = "q_c5_defeat_prep"
	s.db.put(QuestService.TABLE_QUESTS, {
		"id": qid_c5, "template_id": "qt_c5_defeat", "title": "C5 Prep Quest", "state": "active",
		"player_id": s.player.id, "issuer_id": "", "issuer_kind": "board", "place_id": s.player.location_id,
		"stage_index": 0, "accepted_season": s.season_index(), "deadline_season": s.season_index() + 8,
		"stages": [{
			"kind": "defeat", "place_id": s.player.location_id, "target_id": q_foe_id,
			"situation": "foreseen", "done": false,
		}],
		"rewards": {"linh_thach": 0},
	})
	assert_true(bool(s.set_fight_prep_beast_active(bid, false).get("ok", false)), "armed beast_active before quest combat")
	var q_res: Dictionary = s.quest_start_stage(qid_c5)
	assert_true(bool(q_res.get("ok", false)), "quest defeat stage resolved cleanly: %s" % str(q_res))
	var snap_q: Dictionary = s.resolver.last_fight_snapshot()
	assert_false(
		bool(Dictionary(Dictionary(snap_q.get("fight_prep_a", {})).get("beast_active", {})).get(bid, true)),
		"quest defeat combat received fight_prep.beast_active override"
	)
	assert_true(Dictionary(s._fight_prep_talismans.get("beast_active", {})).is_empty(), "quest combat settlement cleared beast_active")

	# 4. Opus P3-4: data-driven safe_roads_hazard_weight
	assert_near(Travel.safe_roads_hazard_weight(s.gd), 6.0, 1e-6, "safe_roads_hazard_weight reads 6.0 from travel_rules.json")
	assert_near(Travel.safe_roads_hazard_weight(s.gd, {"safe_roads_hazard_weight": 11.5}), 11.5, 1e-6, "safe_roads_hazard_weight respects override")
	s.shutdown()


func test_r2_real_fight_talisman_phu_bao_and_companion_settlement_plus_exemptions() -> void:
	var s := _fresh_clean_session(4242)
	s.player.realm_index = 2
	s.player.stage = 0
	s.player.linh_thach = 5000

	# 1. Codex R01 + R13: Slotted normal talisman (hoa_cau) + 1-charge Phù Bảo settle ONCE on real event fight,
	#    never on replay or spar/preview, and talisman/phu_bao IDs are rejected by set_art_guard / reorder_plain_art.
	var tal_id: String = s.db.add("items", {
		"kind": "talisman",
		"template": "hoa_cau",
		"name": "Hỏa Cầu Phù",
		"tier": 2,
		"qty": 3,
		"value": 30,
		"owner_id": s.player.id,
		"bound": false,
		"reserved": false,
		"is_phu_bao": false,
	})
	var pb_id: String = s.db.add("items", {
		"kind": "talisman",
		"template": "phu_bao",
		"name": "Kiếm Quang Phù Bảo",
		"tier": 2,
		"qty": 1,
		"value": 500,
		"owner_id": s.player.id,
		"bound": true,
		"reserved": false,
		"is_phu_bao": true,
		"charges": 1,
		"max_charges": 3,
		"power_tier": 2,
		"element": "hoa",
		"source_art_id": "fire-sword",
		"default_guard": "own_health_pct <= 100",
		"blind_auto_arm": true,
	})
	assert_true(bool(Talismans.slot_combat_talisman(s.db, s.player, s.gd, "hoa_cau", 2).get("ok", false)), "slotted hoa_cau talisman")
	assert_true(bool(Talismans.slot_phu_bao(s.db, s.player, pb_id).get("ok", false)), "slotted 1-charge Phù Bảo")
	s.sync_player()

	# Codex R13: talisman & phu_bao IDs rejected cleanly by set_art_guard & reorder_plain_art
	var tal_art_id: String = "tal:hoa_cau:t2"
	var ag_tal: Dictionary = s.set_art_guard(tal_art_id, [{"read": "foe.hp_share", "op": "<=", "value": 0.5}])
	assert_false(bool(ag_tal.get("ok", true)), "set_art_guard rejects talisman art ID")
	assert_eq(str(ag_tal.get("reason_code", ag_tal.get("reason", ""))), "art_not_regular", "talisman guard refusal code is art_not_regular")
	var ag_pb: Dictionary = s.set_art_guard("phu_bao", [{"read": "foe.hp_share", "op": "<=", "value": 0.5}])
	assert_false(bool(ag_pb.get("ok", true)), "set_art_guard rejects phu_bao")
	var po_tal: Dictionary = s.reorder_plain_art(tal_art_id, -1)
	assert_false(bool(po_tal.get("ok", true)), "reorder_plain_art rejects talisman art ID")
	assert_eq(str(po_tal.get("reason_code", po_tal.get("reason", ""))), "art_not_regular", "talisman reorder refusal code is art_not_regular")

	# Codex R11: Regular art guard & plain_order invalidate RatingService build_sig and mark RATED player STALE!
	var reg_arts: Array = []
	var prof_check: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, s.sheet())
	for a_d in prof_check.arts:
		if not a_d.is_talisman and not a_d.talisman_free_slot and a_d.free_slot_kind == "" and str(a_d.id) != "phu_bao":
			reg_arts.append(str(a_d.id))
	assert_true(reg_arts.size() >= 1, "player has at least 1 regular art")
	var p_rec_base: Dictionary = s.db.get_record("people", s.player.id)
	var sig_base: String = s.ratings.build_sig(p_rec_base)
	var r_rec: Dictionary = s.ratings.ensure(s.player)
	r_rec["state"] = RatingService.RATED
	r_rec["sig"] = sig_base
	r_rec["version"] = str(s.ratings._knobs.get("data_version", ""))
	var ag_ok: Dictionary = s.set_art_guard(reg_arts[0], [{"read": "foe.hp_share", "op": "<=", "value": 0.6}])
	assert_true(bool(ag_ok.get("ok", false)), "regular art guard accepted: %s" % str(ag_ok))
	assert_eq(str(ag_ok.get("text_key", "")), "ui.formation.guard_updated", "guard_updated text_key emitted")
	assert_eq(str(Dictionary(ag_ok.get("params", {})).get("art_id", "")), reg_arts[0], "guard_updated params carries art_id")
	var sig_guarded: String = s.ratings.build_sig(s.db.get_record("people", s.player.id))
	assert_true(sig_guarded != sig_base, "setting art_guards changes RatingService build_sig")
	# Verify RatingService marks a RATED record with old sig STALE when art_guards differ
	var stale_rec: Dictionary = s.ratings.ensure(s.player)
	stale_rec["state"] = RatingService.RATED
	stale_rec["sig"] = sig_base
	stale_rec["version"] = str(s.ratings._knobs.get("data_version", ""))
	var refreshed_stale: Dictionary = s.ratings.refresh_person(s.db.get_record("people", s.player.id))
	assert_eq(str(refreshed_stale.get("state", "")), RatingService.STALE, "refresh_person transitions RATED player with old sig to STALE when art_guards change")
	# Also verify plain_order changes build_sig when >= 2 regular arts exist
	if reg_arts.size() >= 2:
		var po_ok: Dictionary = s.reorder_plain_art(reg_arts[1], -1)
		assert_true(bool(po_ok.get("ok", false)), "reorder_plain_art succeeded")
		assert_eq(str(po_ok.get("text_key", "")), "ui.formation.plain_order_updated", "plain_order_updated text_key emitted")
		assert_eq(str(Dictionary(po_ok.get("params", {})).get("art_id", "")), reg_arts[1], "plain_order_updated params carries art_id")
		var sig_reordered: String = s.ratings.build_sig(s.db.get_record("people", s.player.id))
		assert_true(sig_reordered != sig_guarded, "reordering plain_order changes RatingService build_sig")
		s.player.interaction_flags.erase("plain_order")
		s.sync_player()
	# Clearing guard restores baseline signature!
	var ag_clr: Dictionary = s.set_art_guard(reg_arts[0], [])
	assert_true(bool(ag_clr.get("ok", false)), "clearing regular art guard accepted")
	assert_eq(str(ag_clr.get("text_key", "")), "ui.formation.guard_cleared", "guard_cleared text_key emitted")
	assert_eq(str(Dictionary(ag_clr.get("params", {})).get("art_id", "")), reg_arts[0], "guard_cleared params carries art_id")
	assert_eq(s.ratings.build_sig(s.db.get_record("people", s.player.id)), sig_base, "clearing art_guards restores exact baseline build_sig")

	# Trial preview (fight_odds) MUST NOT deduct talismans or Phù Bảo charges!
	var sturdy_foe_id: String = s.builds.create_person(s.rng, {
		"realm_index": 2, "stage": 2, "age": 45.0, "location_id": s.player.location_id,
	})
	var sturdy_foe := Character.from_dict(s.db.get_record("people", sturdy_foe_id))
	var odds_pre: Dictionary = s.resolver.fight_odds(s.player, s.sheet(), sturdy_foe, FightRequest.Situation.FORESEEN, [], {"samples": 4, "fight_prep": {"phu_bao_armed": true}})
	assert_true(bool(odds_pre.get("ran", false)), "trial odds ran")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "hoa_cau", 2), 3, "trial preview deducts 0 normal talismans")
	assert_eq(int(s.db.get_record("items", pb_id).get("charges", 0)), 1, "trial preview deducts 0 Phù Bảo charges")

	# Friendly spar MUST NOT deduct talismans, Phù Bảo charges, or colony counts!
	var spar_foe_id: String = s.builds.create_person(s.rng, {
		"realm_index": 4, "stage": 2, "age": 90.0, "location_id": s.player.location_id,
	})
	var spar_foe_rec: Dictionary = s.db.get_record("people", spar_foe_id)
	spar_foe_rec["attitude"] = 80
	spar_foe_rec["met_player"] = true
	s.db.put("people", spar_foe_rec)
	s.player.insect_colonies = [
		{"id": "col_deployed_r2", "species_id": "kim_tam", "name": "Kim Tàm", "tier": 2, "count": 20, "deploy_count": 20, "mode": "maintain", "heirloom_locked": false},
		{"id": "col_benched_r2", "species_id": "bang_tam", "name": "Băng Tàm", "tier": 2, "count": 20, "deploy_count": 0, "mode": "maintain", "heirloom_locked": false},
	]
	s.sync_player()
	var spar_r: Dictionary = s.interact(spar_foe_id, "spar", {"fight_prep": {"phu_bao_armed": true}})
	assert_true(bool(spar_r.get("ok", false)), "friendly spar ran cleanly")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "hoa_cau", 2), 3, "friendly spar deducts 0 normal talismans")
	assert_eq(int(s.db.get_record("items", pb_id).get("charges", 0)), 1, "friendly spar deducts 0 Phù Bảo charges")
	assert_eq(int((s.player.insect_colonies[0] as Dictionary).get("count", 0)), 20, "friendly spar defeat causes 0 deployed colony loss")
	assert_eq(int((s.player.insect_colonies[1] as Dictionary).get("count", 0)), 20, "friendly spar defeat causes 0 benched colony loss")

	# Real event fight (defeat vs realm-4 foe) MUST settle fired talismans, burn 1-charge Phù Bảo, and apply F6 swarm attrition!
	s.pending_event = {
		"id": "ev_r2_real_settlement",
		"title": "Real Combat Settlement Test",
		"text": "A formidable adversary attacks.",
		"place_id": s.player.location_id,
		"choices": [{
			"label": "Stand and fight",
			"check": {"type": "combat", "situation": "foreseen", "enemy": spar_foe_id},
			"always": [],
			"success": {"text": "Victory.", "effects": []},
			"failure": {"text": "Defeated.", "effects": []},
		}],
	}
	s._fight_prep_talismans["phu_bao_armed"] = true
	var real_ch: Dictionary = s.choose(0)
	assert_true(bool(real_ch.get("ok", false)), "real event fight resolved: %s" % str(real_ch))
	var real_snap: Dictionary = s.resolver.last_fight_snapshot()
	var real_res: FightResult = real_snap.get("result") as FightResult
	assert_true(real_res != null, "real fight produced FightResult")
	# Check Phù Bảo burned if it fired, and normal talisman deducted if it fired
	var pb_fired: int = int(real_res.phu_bao_charges_used.get("A", 0))
	if pb_fired > 0:
		assert_true(s.db.get_record("items", pb_id).is_empty(), "1-charge Phù Bảo burned to ash and removed from DB after real fight")
		assert_true(s.player.slotted_phu_bao.is_empty(), "0-charge Phù Bảo unslotted from player")
	var tal_fired_total: int = 0
	for u_d in Array(real_res.talisman_usages.get("A", [])):
		tal_fired_total += int((u_d as Dictionary).get("fired", 0))
	var tal_after: int = Talismans.owned_talisman_qty(s.db, s.player.id, "hoa_cau", 2)
	if tal_fired_total > 0:
		assert_true(tal_after < 3, "real fight settled fired normal talismans (fired=%d, left=%d)" % [tal_fired_total, tal_after])
	# Replay via GameQuery.fight_view_from_snapshot MUST NOT double-deduct!
	var fv_replay: Dictionary = GameQuery.fight_view_from_snapshot(s, real_snap)
	assert_true(bool(fv_replay.get("ok", false)), "replay snapshot serialized")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "hoa_cau", 2), tal_after, "replay does NOT double-deduct talismans")
	# Codex R02: Deployed colony took >= 1 loss on defeat; benched colony took 0 loss!
	var dep_after: int = int((s.player.insect_colonies[0] as Dictionary).get("count", 0))
	var ben_after: int = int((s.player.insect_colonies[1] as Dictionary).get("count", 0))
	assert_true(dep_after < 20 and dep_after >= 1, "real fight defeat caused deployed colony attrition (%d < 20, >= 1)" % dep_after)
	assert_eq(ben_after, 20, "real fight defeat caused 0 loss on benched colony")
	assert_false(Dictionary(real_snap.get("companion_outcomes_a", {})).is_empty(), "last_fight_meta records companion_outcomes_a")
	if s.has_pending_mercy():
		s.choose_mercy(false)
	s.pending_event = {}

	# Codex R06: Quest defeat stage refusal (e.g. stage_held against vastly stronger foe) MUST clear_fight_prep()!
	s.player.realm_index = 0
	s.player.stage = 0
	s.sync_player()
	var qid_refused: String = "q_r2_defeat_refused"
	s.db.put(QuestService.TABLE_QUESTS, {
		"id": qid_refused, "template_id": "qt_r2_refused", "title": "Refused Defeat Quest", "state": "active",
		"player_id": s.player.id, "issuer_id": "", "issuer_kind": "board", "place_id": s.player.location_id,
		"stage": 1, "stage_index": 0, "accepted_season": s.season_index(), "deadline_season": s.season_index() + 8,
		"stages": [{
			"kind": "defeat", "place_id": s.player.location_id, "target_id": spar_foe_id,
			"situation": "foreseen", "done": false,
		}],
		"rewards": {"linh_thach": 0},
	})
	s._fight_prep_talismans["beast_active"] = {"b_leak_test": false}
	s._fight_prep_talismans["deploy_overrides"] = {"col_deployed_r2": 3}
	var q_ref: Dictionary = s.quest_start_stage(qid_refused)
	assert_false(bool(q_ref.get("ok", true)), "quest defeat stage refused when held/blocked: %s" % str(q_ref))
	assert_true(Dictionary(s._fight_prep_talismans.get("beast_active", {})).is_empty(), "quest defeat refusal cleared beast_active")
	assert_true(Dictionary(s._fight_prep_talismans.get("deploy_overrides", {})).is_empty(), "quest defeat refusal cleared deploy_overrides")
	s.shutdown()


func test_r2_discovery_clue_localized_toasts_and_no_raw_ids() -> void:
	var s := _fresh_clean_session(4242)
	var led: Dictionary = Discovery.ledger(s.db)
	var slot_keys: Array = []
	for sl in led.keys():
		var rl: Dictionary = led[sl] as Dictionary
		if str(rl.get("family", "")) == "slot":
			slot_keys.append(str(sl))
	slot_keys.sort()
	assert_true(slot_keys.size() >= 2, "world ledger has at least 2 hidden slots")
	var true_slot: String = slot_keys[0]
	var reg_true: String = Discovery._slot_region(s.db, true_slot, led[true_slot] as Dictionary)
	var false_slot: String = slot_keys[1]
	var reg_false_actual: String = Discovery._slot_region(s.db, false_slot, led[false_slot] as Dictionary)
	var reg_false: String = reg_true
	if reg_false == reg_false_actual:
		for rrec in s.db.all("regions"):
			var rid_cand: String = str((rrec as Dictionary).get("id", ""))
			if rid_cand != "" and rid_cand != reg_false_actual:
				reg_false = rid_cand
				break
	assert_true(true_slot != false_slot and reg_true != "" and reg_false != "" and reg_false != reg_false_actual, "distinct true and false clue slots/regions")

	var cid_true: String = "%s|%s" % [true_slot, reg_true]
	var cid_false: String = "%s|%s" % [false_slot, reg_false]
	s.knowledge.clues.append({
		"id": cid_true, "slot": true_slot, "kind": "rumour", "region": reg_true,
		"quality": 0.65, "false": false, "searches_done": 0, "cumulative_coverage": 0.0,
		"shown_conditional": true, "debunked": false, "corroborated": "", "corroborated_by_ids": [],
	})
	s.knowledge.clues.append({
		"id": cid_false, "slot": false_slot, "kind": "rumour", "region": reg_false,
		"quality": 0.65, "false": true, "searches_done": 0, "cumulative_coverage": 0.0,
		"shown_conditional": true, "debunked": false, "corroborated": "", "corroborated_by_ids": [],
	})

	var place_true: String = s.player.location_id
	var place_false: String = s.player.location_id
	for prec in s.db.all("places"):
		var pr_reg: String = str((prec as Dictionary).get("region_id", ""))
		var pr_id: String = str((prec as Dictionary).get("id", ""))
		if pr_reg == reg_true and place_true == s.player.location_id:
			place_true = pr_id
		if pr_reg == reg_false and place_false == s.player.location_id:
			place_false = pr_id

	var hostile_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 25.0, "location_id": place_true})
	var hrec: Dictionary = s.db.get_record("people", hostile_id)
	hrec["attitude"] = -50
	s.db.put("people", hrec)

	var neutral_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 25.0, "location_id": place_true})
	var nrec: Dictionary = s.db.get_record("people", neutral_id)
	nrec["attitude"] = 0
	s.db.put("people", nrec)

	var friendly_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 25.0, "location_id": place_true})
	var frec: Dictionary = s.db.get_record("people", friendly_id)
	frec["attitude"] = 50
	s.db.put("people", frec)
	Ties.add_pinned(s.gd, s.db, s.player.id, friendly_id, "ket_nghia", Ties.now(s.db))

	var assert_no_raw := func(res: Dictionary, raw_id: String, raw_rsn: String, label: String) -> void:
		assert_true(str(res.get("text_key", "")).begins_with("ui.discovery."), "%s has ui.discovery.* text_key" % label)
		assert_true(res.get("params", null) is Dictionary, "%s has params dict" % label)
		for ln in Array(res.get("lines", [])):
			var ls: String = str(ln)
			assert_false(raw_id != "" and ls.contains(raw_id), "%s line never leaks raw clue_id '%s': %s" % [label, raw_id, ls])
			assert_false(raw_rsn != "" and ls.contains(raw_rsn), "%s line never leaks raw snake_case reason '%s': %s" % [label, raw_rsn, ls])

	# Hostile refusal
	var r_host: Dictionary = s.corroborate_discovery_clue(cid_true, hostile_id)
	assert_false(bool(r_host.get("ok", true)))
	assert_eq(str(r_host.get("text_key", "")), "ui.discovery.err_contact_hostile")
	assert_no_raw.call(r_host, cid_true, "contact_hostile", "hostile")

	# Insufficient LT refusal
	s.player.linh_thach = 0
	var r_poor: Dictionary = s.corroborate_discovery_clue(cid_true, neutral_id)
	assert_false(bool(r_poor.get("ok", true)))
	assert_eq(str(r_poor.get("text_key", "")), "ui.discovery.err_insufficient_linh_thach")
	assert_eq(int(Dictionary(r_poor.get("params", {})).get("required_lt", 0)), 5)
	assert_no_raw.call(r_poor, cid_true, "insufficient_linh_thach", "insufficient_lt")

	# True corroboration (friendly local pinned witness -> certain)
	var r_true: Dictionary = s.corroborate_discovery_clue(cid_true, friendly_id)
	assert_true(bool(r_true.get("ok", false)))
	assert_eq(str(r_true.get("text_key", "")), "ui.discovery.corroborated_true")
	assert_no_raw.call(r_true, cid_true, "", "corroborated_true")

	# Already verified refusal
	var r_ver: Dictionary = s.corroborate_discovery_clue(cid_true, neutral_id)
	assert_false(bool(r_ver.get("ok", true)))
	assert_eq(str(r_ver.get("text_key", "")), "ui.discovery.err_already_verified")
	assert_no_raw.call(r_ver, cid_true, "already_verified", "already_verified")

	# False corroboration (move local pinned witness to reg_false)
	frec = s.db.get_record("people", friendly_id)
	frec["location_id"] = place_false
	s.db.put("people", frec)
	var r_false: Dictionary = s.corroborate_discovery_clue(cid_false, friendly_id)
	assert_true(bool(r_false.get("ok", false)))
	assert_eq(str(r_false.get("text_key", "")), "ui.discovery.corroborated_false")
	assert_no_raw.call(r_false, cid_false, "", "corroborated_false")

	# Discard ok & not found
	var r_disc: Dictionary = s.discard_discovery_clue(cid_false)
	assert_true(bool(r_disc.get("ok", false)))
	assert_eq(str(r_disc.get("text_key", "")), "ui.discovery.discarded_ok")
	assert_no_raw.call(r_disc, cid_false, "", "discarded_ok")

	var r_miss: Dictionary = s.discard_discovery_clue(cid_false)
	assert_false(bool(r_miss.get("ok", true)))
	assert_eq(str(r_miss.get("text_key", "")), "ui.discovery.err_clue_not_found")
	assert_no_raw.call(r_miss, cid_false, "clue_not_found", "discard_missing")
	s.shutdown()
