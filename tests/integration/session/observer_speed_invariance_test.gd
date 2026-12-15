extends DaoTestSuite
## Integration suite for Story 1.3 — Speed-Invariant Ratings, Reload-Mid-Stride,
## Autosave-Timing Invariance, X -> X + 2 Lag, Stride & Non-Stride T-2 Auction Mirrors,
## and Strictly Display-Only Pause Refresh (ADR-0017 Decision 3.3, AC-OG-07, AC-OG-25).

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


static func _make_observer_gd() -> GameData:
	var base: GameData = TestFixtures.small_game_data(true, 120, 60)
	return TestFixtures.mutable_game_data(
		{
			"observer_mode": {
				"ratings": {
					"observer_rating_stride": 4,
					"observer_season_fight_budget": 120,
					"budget_min": 60,
					"budget_safe_10x_max": 8000,
					"budget_max": 20000,
				}
			}
		},
		base
	)


func _new_observer_session(gd: GameData, seed_v: int, bg_ratings: bool = false) -> GameSession:
	var pre_db: WorldDB = TestFixtures.cached_world(seed_v, gd)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = bg_ratings
	assert_ok(s.new_game_with_world(seed_v, {}, pre_db, "observer"), "new_game observer succeeds")
	assert_true(s.is_observer_mode(), "session in observer mode")
	assert_true(s.player == null, "observer session has player == null")
	assert_true(s.ratings_on(), "ratings enabled in observer invariance fixture")
	return s


static func _canonical_table_json(db: WorldDB, table: String) -> String:
	var view: Dictionary = db.table_view(table)
	var ids: Array = view.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	var ordered: Array = []
	for rid in ids:
		ordered.append([str(rid), view[rid]])
	return JSON.stringify(ordered, "", false, true)


static func _inject_announced_t2_auction(
	gd: GameData, db: WorldDB, auc_id: String, fire_season: int
) -> Dictionary:
	# Pick a real market-enabled place + holding sect + 2 wealthy realm-2+ sword bidders so
	# MarketAuctionsBidding.plan_batch_mirrors() deterministically schedules mirror tasks.
	var place_id: String = ""
	var region_id: String = ""
	var holder_sect_id: String = ""
	for pl_v in db.all("places"):
		if pl_v is Dictionary:
			var pl: Dictionary = pl_v as Dictionary
			var sid: String = str(pl.get("holder", pl.get("sect_id", "")))
			var rid: String = str(pl.get("region_id", ""))
			if sid != "" and rid != "" and db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id(sid)):
				place_id = str(pl.get("id", ""))
				region_id = rid
				holder_sect_id = sid
				break
	assert(place_id != "", "must find a market-enabled place in small world")

	var items := ItemFactory.new(gd)
	for b_idx in range(2):
		var bid_id: String = "p_auc_bid_%s_%d" % [auc_id, b_idx]
		var c := TestFixtures.character({"kim": 88}, 68, 2, 1)
		c.id = bid_id
		c.name = "Đấu Giá Khách %s_%d" % [auc_id, b_idx]
		c.is_player = false
		c.archetype = "kiem_tu"
		c.location_id = place_id
		c.sect_id = holder_sect_id
		c.sect_rank = "truong_lao"
		c.linh_thach = 35000
		var cp_rng := RandomNumberGenerator.new()
		cp_rng.seed = RngUtils.stable_hash("inv_bid_cp:" + bid_id)
		var main_m: Dictionary = items.cong_phap(cp_rng, 2, ["kim"], "", {"kind": "main"})
		CongPhap.learn(c, main_m)
		c.main_tech = str(main_m.tech_id)
		var prec: Dictionary = c.to_dict()
		prec["linh_thach"] = 35000.0
		prec["npc_traits"] = {"gained": [], "innate": ["collector"]}
		prec["pill_uses"] = {}
		db.put("people", prec)

	var item_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Thái Bạch Phi Kiếm " + auc_id,
		"base": "phi_kiem",
		"tier": 2,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "",
		"attack": 118.0,
		"defense": 26.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 20.0}],
		"qty": 1,
		"owner_id": holder_sect_id,
	})
	db.put(_MarketAuctions.TABLE, {
		"id": auc_id,
		"place_id": place_id,
		"region_id": region_id,
		"holder_sect_id": holder_sect_id,
		"market_sect_id": holder_sect_id,
		"is_great_seat": true,
		"status": "announced",
		"announced_season": fire_season - 4,
		"fire_season": fire_season,
		"lots": [
			{
				"lot_id": "lot_1",
				"item_id": item_id,
				"consignor_id": "",
				"reserve": 5000.0,
				"appraised": 6960.0,
				"status": "pending",
			}
		],
		"eval_cache": {},
	})
	return {"auc_id": auc_id, "item_id": item_id, "place_id": place_id}


static func _flushed_state_hash(s: GameSession) -> String:
	# Flush deferred SoA/econ/province caches identically across runs without mutating simulation RNG or ratings.
	s.db.to_dict(false)
	return WorldTicker.sim_projection_hash(s.db)


func _loaded_state_hash(gd: GameData, s: GameSession) -> String:
	# Normalizes one-time load_dict() schema defaults (e.g. BeastKeeper bond.since int coercion
	# and SessionPersistence.migrate_and_sanitize_natal_record default natal_seasons=0) symmetrically
	# before computing WorldTicker.sim_projection_hash().
	var snap: Dictionary = s.to_dict(true)
	var llm_n := LlmService.new(gd)
	llm_n.enabled = false
	var tmp := GameSession.new(gd, llm_n, TestFixtures.tree())
	tmp.ratings_background = false
	assert_ok(tmp.load_dict(snap), "symmetric load_dict normalization succeeds")
	tmp.db.to_dict(false)
	var h: String = WorldTicker.sim_projection_hash(tmp.db)
	tmp.shutdown()
	return h


static func _first_db_diff(db_a: WorldDB, db_b: WorldDB) -> String:
	var tables: Array = WorldDB.TABLES.keys()
	tables.sort()
	for tbl_v in tables:
		var tbl: String = str(tbl_v)
		var va: Dictionary = db_a.table_view(tbl)
		var vb: Dictionary = db_b.table_view(tbl)
		var keys_map: Dictionary = {}
		for k in va.keys():
			keys_map[str(k)] = true
		for k in vb.keys():
			keys_map[str(k)] = true
		var keys: Array = keys_map.keys()
		keys.sort()
		for rid in keys:
			if tbl == "world" and str(rid) == "w_observer_state":
				continue
			var ra: Variant = va.get(rid, null)
			var rb: Variant = vb.get(rid, null)
			if ra is Dictionary and rb is Dictionary:
				var da: Dictionary = ra as Dictionary
				var dbd: Dictionary = rb as Dictionary
				var fk_map: Dictionary = {}
				for fk in da.keys():
					fk_map[str(fk)] = true
				for fk in dbd.keys():
					fk_map[str(fk)] = true
				var fks: Array = fk_map.keys()
				fks.sort()
				for fk in fks:
					var va_f: Variant = da.get(fk, null)
					var vb_f: Variant = dbd.get(fk, null)
					if not same(va_f, vb_f):
						var jfa: String = JSON.stringify(va_f, "", false, true)
						var jfb: String = JSON.stringify(vb_f, "", false, true)
						return "%s:%s.%s A=%s B=%s" % [tbl, str(rid), str(fk), jfa.left(140), jfb.left(140)]
			else:
				var ja: String = JSON.stringify(ra, "", false, true)
				var jb: String = JSON.stringify(rb, "", false, true)
				if ja != jb:
					return "%s:%s A=%s B=%s" % [tbl, str(rid), ja.left(120), jb.left(120)]
	return ""


func test_roll_ratings_lag_t2_auctions_and_display_only_refresh() -> void:
	var gd: GameData = _make_observer_gd()
	var s: GameSession = _new_observer_session(gd, 61209, false)
	var anchor: int = s.season_index()

	# Clear any pre-existing announced auctions so we control T-2 auction timing precisely.
	for raw_a in s.db.all(_MarketAuctions.TABLE).duplicate():
		if raw_a is Dictionary:
			s.db.remove(_MarketAuctions.TABLE, str((raw_a as Dictionary).get("id", "")))

	# At anchor (stride tick 0): batch planned for anchor, pending == null, applied == -1.
	assert_true(s._rating_batch != null, "anchor stride tick plans full batch")
	assert_eq(s._rating_batch.season, anchor)
	assert_true(s._rating_prev == null, "no pending batch at entry")
	assert_eq(int(Dictionary(s.observer_state().get("rating_cursor", {})).get("applied_season", -99)), -1)

	# Step 1 -> anchor + 1 (non-stride, no T-2 auction):
	# _roll_ratings shifts anchor batch into _rating_prev (NOT applied yet!), _rating_batch == null.
	assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "step to anchor + 1")
	assert_eq(s.season_index(), anchor + 1)
	assert_true(s._rating_prev != null and s._rating_prev.season == anchor, "anchor batch in _rating_prev at anchor + 1")
	assert_true(s._rating_batch == null, "non-stride season without T-2 auction leaves _rating_batch == null")
	assert_eq(
		int(Dictionary(s.observer_state().get("rating_cursor", {})).get("applied_season", -99)),
		-1,
		"X -> X + 2 lag: anchor batch NOT applied at anchor + 1"
	)

	# Step 2 -> anchor + 2 (non-stride, no T-2 auction):
	# _roll_ratings applies anchor batch (exact X -> X + 2 lag!).
	assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "step to anchor + 2")
	assert_eq(s.season_index(), anchor + 2)
	assert_eq(
		int(Dictionary(s.observer_state().get("rating_cursor", {})).get("applied_season", -99)),
		anchor,
		"X -> X + 2 lag: anchor batch applied at anchor + 2"
	)
	assert_true(s._rating_batch == null, "non-stride anchor + 2 has _rating_batch == null")

	# Inject TWO announced auctions:
	# - auc_non_stride: fire_season == anchor + 5 (so T-2 is anchor + 3, non-stride -> plan_mirror_only_batch!)
	# - auc_stride:     fire_season == anchor + 6 (so T-2 is anchor + 4, stride-aligned -> full plan_season!)
	var a_non: Dictionary = _inject_announced_t2_auction(gd, s.db, "auc_non_stride", anchor + 5)
	var a_str: Dictionary = _inject_announced_t2_auction(gd, s.db, "auc_stride", anchor + 6)
	var auc_non_id: String = str(a_non["auc_id"])
	var auc_str_id: String = str(a_str["auc_id"])

	# Mark a known prev / prev_realm sentinel on a rated NPC to prove mirror-only batch does NOT wipe it.
	var probe_rated_id: String = ""
	for r_v in s.db.all(RatingService.TABLE):
		if r_v is Dictionary and str((r_v as Dictionary).get("state", "")) != RatingService.GONE:
			probe_rated_id = str((r_v as Dictionary).get("id", ""))
			if probe_rated_id != "":
				break
	assert_true(probe_rated_id != "", "found rated NPC for prev/prev_realm sentinel check")
	var sentinel_rec: Dictionary = s.db.get_record(RatingService.TABLE, probe_rated_id)
	sentinel_rec["prev"] = 777.25
	sentinel_rec["prev_realm"] = 3
	s.db.put(RatingService.TABLE, sentinel_rec)

	# Step 3 -> anchor + 3 (non-stride T-2 for auc_non_stride):
	# Must use mirror-only batch (budget=0, panels=[], pairs=[], mirrors non-empty).
	assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "step to anchor + 3 (non-stride T-2)")
	assert_eq(s.season_index(), anchor + 3)
	assert_true(s._rating_batch != null, "non-stride T-2 auction schedules mirror-only _rating_batch")
	assert_eq(s._rating_batch.budget, 0, "non-stride T-2 batch budget == 0")
	assert_true(s._rating_batch.panels.is_empty(), "non-stride T-2 batch panels empty")
	assert_true(s._rating_batch.pairs.is_empty(), "non-stride T-2 batch pairs empty")
	assert_false(s._rating_batch.mirrors.is_empty(), "non-stride T-2 batch plans auction mirrors")

	# Verify observer_refresh_ratings() is strictly display-only while mirror batch is queued!
	var tv_before_ref: int = s.ratings.table_version
	var rng_before_ref: int = s.rng.state
	var ref_dto: Dictionary = s.observer_refresh_ratings()
	assert_ok(ref_dto, "observer_refresh_ratings returns ok")
	assert_true(bool(ref_dto.get("display_only", false)), "display_only == true")
	assert_eq(int(ref_dto.get("observer_rating_anchor", -1)), anchor, "anchor unchanged")
	assert_eq(int(ref_dto.get("applied_season", -1)), anchor, "applied_season unchanged by display-only refresh")
	assert_eq(s.ratings.table_version, tv_before_ref, "ratings.table_version unchanged by display-only refresh")
	assert_eq(s.rng.state, rng_before_ref, "session.rng unchanged by display-only refresh")
	assert_true(s._rating_batch != null, "display-only refresh never drains or flushes _rating_batch")

	# Step 4 -> anchor + 4 (stride-aligned T-2 for auc_stride):
	# Mirror-only batch moves to _rating_prev; stride batch plans panels/pairs + auc_stride mirrors.
	assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "step to anchor + 4 (stride T-2)")
	assert_eq(s.season_index(), anchor + 4)
	assert_true(s._rating_prev != null and not s._rating_prev.mirrors.is_empty(), "non-stride mirror batch in _rating_prev")
	assert_true(s._rating_batch != null and s._rating_batch.budget > 0, "stride T-2 plans full observer batch")
	assert_false(s._rating_batch.mirrors.is_empty(), "stride T-2 batch also plans auc_stride mirrors")

	# Step 5 -> anchor + 5 (fire_season of auc_non_stride):
	# _roll_ratings() applies auc_non_stride's mirror-only batch BEFORE ticker.tick(), populating eval_cache
	# WITHOUT wiping prev/prev_realm!
	assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "step to anchor + 5 (auc_non_stride fire_season)")
	assert_eq(s.season_index(), anchor + 5)
	var non_auc_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, auc_non_id)
	var non_eval: Dictionary = non_auc_after.get("eval_cache", {}) as Dictionary
	assert_false(
		non_eval.is_empty(),
		"non-stride mirror-only T-2 auction eval_cache populated before fire_season"
	)
	var sentinel_after_mirror: Dictionary = s.db.get_record(RatingService.TABLE, probe_rated_id)
	assert_near(
		float(sentinel_after_mirror.get("prev", 0.0)),
		777.25,
		0.001,
		"non-stride mirror-only apply_batch preserves prev delta (snapshot_prev guard)"
	)
	assert_eq(
		int(sentinel_after_mirror.get("prev_realm", -1)),
		3,
		"non-stride mirror-only apply_batch preserves prev_realm delta"
	)

	# Step 6 -> anchor + 6 (fire_season of auc_stride):
	# _roll_ratings() applies anchor + 4 stride batch BEFORE ticker.tick(), populating auc_stride eval_cache
	# and advancing applied_season == anchor + 4.
	assert_ok(s.observer_step("step", {"preset": "quiet"}, {}), "step to anchor + 6 (auc_stride fire_season)")
	assert_eq(s.season_index(), anchor + 6)
	var str_auc_after: Dictionary = s.db.get_record(_MarketAuctions.TABLE, auc_str_id)
	var str_eval: Dictionary = str_auc_after.get("eval_cache", {}) as Dictionary
	assert_false(
		str_eval.is_empty(),
		"stride-aligned T-2 auction eval_cache populated before fire_season"
	)
	assert_eq(
		int(Dictionary(s.observer_state().get("rating_cursor", {})).get("applied_season", -99)),
		anchor + 4,
		"stride batch applied cleanly at anchor + 6 (X -> X + 2 lag)"
	)


func test_40_season_speed_pause_autosave_reload_bit_identical() -> void:
	var gd: GameData = _make_observer_gd()
	const SEED_V := 61201
	const SEASONS := 40

	# Run 1: Baseline Step (sync ratings, zero pauses, zero autosaves).
	var s_step: GameSession = _new_observer_session(gd, SEED_V, false)
	var anchor: int = int(Dictionary(s_step.observer_state().get("rating_cursor", {})).get("observer_rating_anchor", -1))
	assert_eq(anchor, s_step.season_index(), "initial observer_rating_anchor == entry season_index()")
	for _i in range(SEASONS):
		assert_ok(s_step.observer_step("step", {"preset": "quiet"}, {}), "step run tick")

	var base_hash: String = _flushed_state_hash(s_step)
	var base_ratings: String = _canonical_table_json(s_step.db, RatingService.TABLE)
	var base_auctions: String = _canonical_table_json(s_step.db, _MarketAuctions.TABLE)
	var base_cursor: Dictionary = Dictionary(s_step.observer_state().get("rating_cursor", {})).duplicate(true)
	var base_rng: int = s_step.rng.state
	var base_year: int = s_step.year
	var base_season: int = s_step.season

	# Run 2: 1x speed + background ratings + manual pauses + display-only observer_refresh_ratings() calls.
	var s_1x: GameSession = _new_observer_session(gd, SEED_V, true)
	for i in range(SEASONS):
		assert_ok(s_1x.observer_step("1x", {"preset": "story"}, {}), "1x run tick %d" % i)
		if i in [2, 5, 11, 17, 23, 31, 37]:
			var fresh: Dictionary = s_1x.observer_refresh_ratings()
			assert_ok(fresh, "observer_refresh_ratings succeeds during manual pause")
			assert_true(bool(fresh.get("display_only", false)), "observer_refresh_ratings is display_only")

	var h_1x: String = _flushed_state_hash(s_1x)
	assert_eq(h_1x, base_hash, "1x + manual pauses matches Step state_hash (%s)" % _first_db_diff(s_step.db, s_1x.db))
	assert_eq(_canonical_table_json(s_1x.db, RatingService.TABLE), base_ratings, "1x + manual pauses matches Step ratings")
	assert_eq(_canonical_table_json(s_1x.db, _MarketAuctions.TABLE), base_auctions, "1x + manual pauses matches Step auctions")
	assert_eq(s_1x.rng.state, base_rng, "1x + manual pauses matches Step rng.state")
	assert_eq(Dictionary(s_1x.observer_state().get("rating_cursor", {})), base_cursor, "1x matches rating_cursor")

	# Run 3: 4x speed + aggressive auto-pauses ("everything" preset).
	var s_4x: GameSession = _new_observer_session(gd, SEED_V, false)
	for i in range(SEASONS):
		assert_ok(s_4x.observer_step("4x", {"preset": "everything"}, {}), "4x auto-pause tick %d" % i)

	var h_4x: String = _flushed_state_hash(s_4x)
	assert_eq(h_4x, base_hash, "4x + auto-pauses matches Step state_hash (%s)" % _first_db_diff(s_step.db, s_4x.db))
	assert_eq(_canonical_table_json(s_4x.db, RatingService.TABLE), base_ratings, "4x + auto-pauses matches Step ratings")
	assert_eq(_canonical_table_json(s_4x.db, _MarketAuctions.TABLE), base_auctions, "4x + auto-pauses matches Step auctions")
	assert_eq(s_4x.rng.state, base_rng, "4x + auto-pauses matches Step rng.state")

	# Run 4: 10x speed + autosave forced at different non-stride/stride seasons across 40 seasons.
	var s_10x: GameSession = _new_observer_session(gd, SEED_V, false)
	for i in range(SEASONS):
		assert_ok(s_10x.observer_step("10x", {"preset": "quiet"}, {}), "10x autosave tick %d" % i)
		if i in [2, 8, 13, 21, 29, 35]:
			var snap_dict: Dictionary = s_10x.to_dict(true)
			assert_false(snap_dict.is_empty(), "forced autosave serialization at step %d succeeds" % i)

	var h_10x: String = _flushed_state_hash(s_10x)
	assert_eq(h_10x, base_hash, "10x + forced autosaves matches Step state_hash (%s)" % _first_db_diff(s_step.db, s_10x.db))
	assert_eq(_canonical_table_json(s_10x.db, RatingService.TABLE), base_ratings, "10x + forced autosaves matches Step ratings")
	assert_eq(_canonical_table_json(s_10x.db, _MarketAuctions.TABLE), base_auctions, "10x + forced autosaves matches Step auctions")
	assert_eq(s_10x.rng.state, base_rng, "10x + forced autosaves matches Step rng.state")

	# Run 5: Reload-mid-stride — save on a non-stride season (anchor + 14 == anchor + 2 mod 4), reload into
	# a brand-new GameSession, verify anchor preserved and _rating_batch == null on empty rating_current, then finish.
	var s_pre: GameSession = _new_observer_session(gd, SEED_V, false)
	const SPLIT_AT := 14  # anchor + 14 -> (14 % 4 == 2), strictly non-stride!
	for i in range(SPLIT_AT):
		assert_ok(s_pre.observer_step("4x", {"preset": "story"}, {}), "pre-reload tick %d" % i)
	assert_eq(posmod(s_pre.season_index() - anchor, 4), 2, "saving on non-stride season anchor + 2 (mod 4)")

	var saved_dict: Dictionary = s_pre.to_dict(true)
	assert_true(saved_dict.has("rating_current"), "save dict carries rating_current key")
	var saved_cur: Dictionary = Dictionary(saved_dict.get("rating_current", {}))

	var llm_r := LlmService.new(gd)
	llm_r.enabled = false
	var s_reload := GameSession.new(gd, llm_r, TestFixtures.tree())
	track_session(s_reload)
	s_reload.ratings_background = false
	var lr: Dictionary = s_reload.load_dict(saved_dict)
	assert_ok(lr, "reload-mid-stride load_dict succeeds")

	# Verify observer_rating_anchor preserved across load/resume.
	var rc_after_load: Dictionary = Dictionary(s_reload.observer_state().get("rating_cursor", {}))
	assert_eq(
		int(rc_after_load.get("observer_rating_anchor", -1)),
		anchor,
		"w_observer_state.rating_cursor.observer_rating_anchor preserved across load/resume"
	)
	if saved_cur.is_empty():
		assert_true(
			s_reload._rating_batch == null,
			"load_dict leaves _rating_batch == null when observer rating_current is empty"
		)

	for i in range(SPLIT_AT, SEASONS):
		assert_ok(s_reload.observer_step("10x", {"preset": "story"}, {}), "post-reload tick %d" % i)

	assert_eq(s_reload.year, base_year, "reload-mid-stride ends on exact same year")
	assert_eq(s_reload.season, base_season, "reload-mid-stride ends on exact same season")
	var h_rel_norm: String = _loaded_state_hash(gd, s_reload)
	var h_base_norm: String = _loaded_state_hash(gd, s_step)
	assert_eq(
		h_rel_norm,
		h_base_norm,
		"reload-mid-stride matches Step state_hash bit-identically (%s)" % _first_db_diff(s_step.db, s_reload.db)
	)
	assert_eq(_canonical_table_json(s_reload.db, RatingService.TABLE), base_ratings, "reload-mid-stride matches Step ratings bit-identically")
	assert_eq(_canonical_table_json(s_reload.db, _MarketAuctions.TABLE), base_auctions, "reload-mid-stride matches Step auctions bit-identically")
	assert_eq(s_reload.rng.state, base_rng, "reload-mid-stride matches Step rng.state bit-identically")
	assert_eq(Dictionary(s_reload.observer_state().get("rating_cursor", {})), base_cursor, "reload-mid-stride matches rating_cursor")


static func _top_n_living_rated_ids(s: GameSession, n: int) -> Array[String]:
	var scored: Array = []
	var ratings_tbl: Dictionary = s.db.table_view(RatingService.TABLE)
	for p_v in s.db.living():
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var rrec_v: Variant = ratings_tbl.get(pid, null)
		var is_prov: bool = true
		var r_val: float = 0.0
		if rrec_v is Dictionary:
			var rrec: Dictionary = rrec_v as Dictionary
			if str(rrec.get("state", "")) == RatingService.GONE:
				continue
			is_prov = str(rrec.get("state", "")) == RatingService.PROVISIONAL
			r_val = float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
		else:
			r_val = s.ratings.ladder.provisional(int(p.get("realm_index", 0)), int(p.get("stage", 0)), s.gd)
		scored.append({"pid": pid, "prov": is_prov, "rating": r_val})
	scored.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: bool = bool(a["prov"])
			var pb: bool = bool(b["prov"])
			if pa != pb:
				return not pa
			var ra: float = float(a["rating"])
			var rb: float = float(b["rating"])
			if not is_equal_approx(ra, rb):
				return ra > rb
			return str(a["pid"]) < str(b["pid"])
	)
	var out: Array[String] = []
	for i in range(mini(n, scored.size())):
		out.append(str((scored[i] as Dictionary)["pid"]))
	return out


func test_ac_og_25_ranking_quality_benchmark_top50_overlap_contender_and_throughput() -> void:
	const BENCH_SEED := 61225
	const BENCH_SEASONS := 40
	const TOP_N := 50

	# Same detached Observer world & seed with >= 140 living cultivators so top-50 is a meaningful subset.
	var base_gd: GameData = TestFixtures.small_game_data(true, 60000, 60000, 80)
	var gd_obs: GameData = TestFixtures.mutable_game_data(
		{
			"observer_mode": {
				"ratings": {
					"observer_rating_stride": 4,
					"observer_season_fight_budget": 6000,
					"budget_min": 2000,
					"budget_safe_10x_max": 8000,
					"budget_max": 20000,
				}
			}
		},
		base_gd
	)
	var gd_ref: GameData = TestFixtures.mutable_game_data(
		{
			"observer_mode": {
				"ratings": {
					"observer_rating_stride": 1,
					"observer_season_fight_budget": 60000,
					"budget_min": 2000,
					"budget_safe_10x_max": 60000,
					"budget_max": 60000,
				}
			}
		},
		base_gd
	)

	var pre_db_obs: WorldDB = TestFixtures.cached_world(BENCH_SEED, base_gd)
	var pre_db_ref: WorldDB = TestFixtures.cached_world(BENCH_SEED, base_gd)
	var pre_db_contender: WorldDB = TestFixtures.cached_world(BENCH_SEED, base_gd)
	assert_true(pre_db_obs != pre_db_ref and pre_db_obs != pre_db_contender and pre_db_ref != pre_db_contender, "benchmark runs use strictly independent WorldDB clones")
	assert_true(pre_db_obs.living().size() >= 100, "precondition: world has >= 100 living cultivators (got %d)" % pre_db_obs.living().size())

	# 1. Default Observer cadence: stride = 4, observer_season_fight_budget = 6,000, ratings ON (multi-worker).
	var llm_o := LlmService.new(gd_obs)
	llm_o.enabled = false
	var s_obs := GameSession.new(gd_obs, llm_o, TestFixtures.tree())
	track_session(s_obs)
	s_obs.ratings_background = true
	assert_ok(s_obs.new_game_with_world(BENCH_SEED, {}, pre_db_obs, "observer"), "observer bench start ok")

	var t0_usec: int = Time.get_ticks_usec()
	for i in range(BENCH_SEASONS):
		assert_ok(s_obs.observer_step("10x", {"preset": "quiet"}, {}), "observer bench tick %d" % i)
	var elapsed_sec: float = maxf(0.0001, float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0)
	var seasons_per_sec: float = float(BENCH_SEASONS) / elapsed_sec

	var top50_obs: Array[String] = _top_n_living_rated_ids(s_obs, TOP_N)
	assert_eq(top50_obs.size(), TOP_N, "observer run produced full top-50 living rated list")

	# 2. Reference run: exact same world & seed, independent clone, stride = 1, budget = 60,000.
	var llm_r := LlmService.new(gd_ref)
	llm_r.enabled = false
	var s_ref := GameSession.new(gd_ref, llm_r, TestFixtures.tree())
	track_session(s_ref)
	s_ref.ratings_background = true
	assert_ok(s_ref.new_game_with_world(BENCH_SEED, {}, pre_db_ref, "observer"), "reference bench start ok")
	assert_true(s_obs.db != s_ref.db, "observer and reference sessions must never alias WorldDB")
	for i in range(BENCH_SEASONS):
		assert_ok(s_ref.observer_step("10x", {"preset": "quiet"}, {}), "reference bench tick %d" % i)

	var top50_ref: Array[String] = _top_n_living_rated_ids(s_ref, TOP_N)
	assert_eq(top50_ref.size(), TOP_N, "reference run produced full top-50 living rated list")

	var ref_set: Dictionary = {}
	for pid in top50_ref:
		ref_set[pid] = true
	var overlap: int = 0
	for pid in top50_obs:
		if ref_set.has(pid):
			overlap += 1

	# 3. Rising contender responsiveness: independent fresh clone under default stride-4 cadence;
	# boost a living low-realm NPC outside top-50 to apex Hóa Thần and verify entry within <= 2 strides (8 seasons).
	var llm_c := LlmService.new(gd_obs)
	llm_c.enabled = false
	var s_contender := GameSession.new(gd_obs, llm_c, TestFixtures.tree())
	track_session(s_contender)
	s_contender.ratings_background = true
	assert_ok(s_contender.new_game_with_world(BENCH_SEED, {}, pre_db_contender, "observer"), "contender bench start ok")
	assert_true(s_contender.db != s_obs.db and s_contender.db != s_ref.db, "contender session uses isolated WorldDB")

	var top50_pre_c: Array[String] = _top_n_living_rated_ids(s_contender, TOP_N)
	var pre_c_set: Dictionary = {}
	for pid in top50_pre_c:
		pre_c_set[pid] = true
	var contender_pid: String = ""
	for p_v in s_contender.db.living():
		if not (p_v is Dictionary):
			continue
		var pd: Dictionary = p_v as Dictionary
		var pid_c: String = str(pd.get("id", ""))
		if (
			pid_c != ""
			and not pre_c_set.has(pid_c)
			and not bool(pd.get("is_beast", false))
			and int(pd.get("realm_index", 0)) <= 1
		):
			contender_pid = pid_c
			break
	assert_true(contender_pid != "", "found living low-realm contender outside top-50")

	var cur_r: int = int(s_contender.db.peek_record("people", contender_pid).get("realm_index", 0))
	var max_r: int = s_contender.gd.realms().size() - 1
	for next_r in range(cur_r + 1, max_r + 1):
		var crec: Dictionary = s_contender.db.get_record("people", contender_pid)
		crec["realm_index"] = next_r
		crec["stage"] = 0
		var band: Array = Ladder.band(s_contender.gd, next_r)
		crec["level"] = int(band[0]) if not band.is_empty() else next_r * 10 + 1
		crec["age"] = 45.0
		s_contender.db.put("people", crec)
		assert_ok(
			s_contender.builds.on_breakthrough(contender_pid, str(s_contender.seed_value), s_contender.season_index()),
			"boost contender breakthrough to realm %d" % next_r
		)
	var final_crec: Dictionary = s_contender.db.get_record("people", contender_pid)
	var top_band: Array = Ladder.band(s_contender.gd, max_r)
	final_crec["level"] = int(top_band[1]) if top_band.size() >= 2 else int(final_crec.get("level", 50))
	final_crec["stage"] = Ladder.stage_of_level(s_contender.gd, int(final_crec["level"]))
	final_crec["age"] = 45.0
	s_contender.db.put("people", final_crec)

	var contender_entered_season: int = -1
	var contender_entered_strides: int = -1
	const STRIDE_LEN := 4
	const MAX_CONTENDER_STRIDES := 2
	for step_s in range(1, MAX_CONTENDER_STRIDES * STRIDE_LEN + 1):
		assert_ok(s_contender.observer_step("10x", {"preset": "quiet"}, {}), "contender stride check tick %d" % step_s)
		var top_now: Array[String] = _top_n_living_rated_ids(s_contender, TOP_N)
		var rrec_c: Dictionary = s_contender.db.peek_record(RatingService.TABLE, contender_pid)
		if top_now.has(contender_pid) and str(rrec_c.get("state", "")) == RatingService.RATED:
			contender_entered_season = step_s
			contender_entered_strides = int(ceilf(float(step_s) / float(STRIDE_LEN)))
			break

	print(
		"[AC-OG-25] top50_overlap=%d/%d | contender_entered_season=%d (strides=%d/2) | observer_40s_wall=%.3fs (%.2f seasons/s)"
		% [overlap, TOP_N, contender_entered_season, contender_entered_strides, elapsed_sec, seasons_per_sec]
	)
	assert_true(
		overlap >= 42,
		"AC-OG-25: default stride-4 budget=6000 top-50 overlap vs stride-1 budget=60000 reference must be >= 42/50 (got %d/50)"
		% overlap
	)
	assert_true(
		contender_entered_season > 0 and contender_entered_strides <= MAX_CONTENDER_STRIDES,
		"AC-OG-25: boosted rising contender (%s) must enter rated top-50 within <= 2 strides / 8 seasons (got season=%d, strides=%d)"
		% [contender_pid, contender_entered_season, contender_entered_strides]
	)
