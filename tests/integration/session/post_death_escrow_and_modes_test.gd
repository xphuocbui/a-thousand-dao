extends DaoTestSuite
## Integration suite for Story 1.1b — Post-Death Escrow Settlement, Split Possessed-Host Death,
## Canonical 5-State Session Mode Round-Trip, Contradictory Tuple Rejection & death_reloaded Guard
## (ADR-0017 Decisions 1.1–1.4, AC-OG-02, AC-OG-17).

const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


class SpyCodexStore extends CodexStore:
	var promote_calls: int = 0
	var add_cast_fate_calls: int = 0
	var add_life_calls: int = 0
	var record_blueprint_calls: int = 0
	var save_calls: int = 0

	func _init() -> void:
		super._init("")

	func reset_counts() -> void:
		promote_calls = 0
		add_cast_fate_calls = 0
		add_life_calls = 0
		record_blueprint_calls = 0
		save_calls = 0

	func total_writes() -> int:
		return promote_calls + add_cast_fate_calls + add_life_calls + record_blueprint_calls

	func promote(book: String, entry_id: String, target_level: String, info: Dictionary = {}) -> Dictionary:
		promote_calls += 1
		return super.promote(book, entry_id, target_level, info)

	func add_cast_fate(cast_key: String, fate_entry: Dictionary) -> bool:
		add_cast_fate_calls += 1
		return super.add_cast_fate(cast_key, fate_entry)

	func add_life(life_rec: Dictionary) -> bool:
		add_life_calls += 1
		return super.add_life(life_rec)

	func record_blueprint(named_id: String, info: Dictionary = {}) -> Dictionary:
		record_blueprint_calls += 1
		return super.record_blueprint(named_id, info)

	func save() -> bool:
		save_calls += 1
		return super.save()


class SpyAchievementStore extends AchievementStore:
	var earn_calls: int = 0
	var save_calls: int = 0

	func _init() -> void:
		super._init("")

	func reset_counts() -> void:
		earn_calls = 0
		save_calls = 0

	func total_writes() -> int:
		return earn_calls

	func earn(achievement_id: String, info: Dictionary = {}) -> void:
		earn_calls += 1
		super.earn(achievement_id, info)

	func save() -> bool:
		save_calls += 1
		return super.save()


func _ratings_small_gd() -> GameData:
	var base: GameData = TestFixtures.small_game_data(true, 40, 20, 15)
	return TestFixtures.mutable_game_data(
		{
			"observer_mode": {
				"ratings": {
					"observer_rating_stride": 4,
					"observer_season_fight_budget": 40,
					"budget_min": 20,
				}
			}
		},
		base
	)


func _make_session(
	gd: GameData,
	seed_v: int,
	playthrough_mode: String,
	codex_store: CodexStore,
	ach_store: AchievementStore,
	start_mode: String = "mortal"
) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), codex_store, ach_store)
	s.ratings_background = false
	track_session(s)
	var spec: Dictionary = {
		"mode": "roll",
		"name": "Lâm Trường Sinh",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": playthrough_mode,
		"playthrough_id": "pt_%s_%d" % [playthrough_mode, seed_v],
	}
	var res: Dictionary = s.new_game(seed_v, spec, null, start_mode)
	assert_true(bool(res.get("ok", false)), "new_game(%s, %s) succeeds" % [playthrough_mode, start_mode])
	s.pending_event = {}
	return s


func _make_loader_session(gd: GameData, codex_store: CodexStore, ach_store: AchievementStore) -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), codex_store, ach_store)
	s.ratings_background = false
	track_session(s)
	return s


func _setup_escrow_assets(s: GameSession) -> Dictionary:
	var pid: String = s.player.id
	var loc_id: String = s.player.location_id
	var home_id: String = s.player.home_id if s.player.home_id != "" else loc_id
	s.player.home_id = home_id
	s.player.realm_index = 2
	s.player.stage = 1
	s.player.linh_thach = 500
	s.sync_player()

	# 1. Living child heir candidate so Continue-mode death snapshots abode escrow instead of ruining immediately.
	var heir_id: String = "p_test_heir_%s" % pid
	s.db.put(
		"people",
		{
			"id": heir_id,
			"name": "Lâm Hậu Nhân",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"gender": "male",
			"age": 22.0,
			"born_year": s.year - 22,
			"realm_index": 1,
			"stage": 0,
			"parent_id": pid,
			"location_id": loc_id,
			"home_id": home_id,
			"sect_id": s.player.sect_id,
			"linh_thach": 10.0,
		}
	)

	# 2. Owned Cave Abode on home_id.
	var home_d: Dictionary = s.db.get_record("places", home_id)
	if not home_d.is_empty():
		var qi_v: Variant = home_d.get("qi", null)
		var qi: Dictionary = qi_v as Dictionary if qi_v is Dictionary else {}
		qi["abode"] = {
			"owner": pid,
			"grade": 2,
			"unpaid": 0,
			"pending": 0,
			"state": "open",
			"order": [],
			"dormant": [],
		}
		home_d["qi"] = qi
		home_d["owner_id"] = pid
		s.db.put("places", home_d)

	# 3. Owned living natal companion beast.
	var beast_id: String = "b_test_comp_%s" % pid
	s.db.put(
		"people",
		{
			"id": beast_id,
			"name": "Huyền Hổ",
			"alive": true,
			"is_player": false,
			"is_beast": true,
			"owner_id": pid,
			"is_natal": true,
			"species": "tiger",
			"realm_index": 1,
			"stage": 0,
			"age": 12.0,
			"location_id": loc_id,
			"home_id": home_id,
			"linh_thach": 0.0,
		}
	)
	if not s.player.beasts.has(beast_id):
		s.player.beasts.append(beast_id)

	# 4. Owned inventory item + consigned pending auction lot owned by player.
	var held_item_id: String = s.db.add(
		"items",
		{
			"name": "Thanh Phong Kiếm",
			"kind": "artifact",
			"owner_id": pid,
			"tier": 2,
			"qty": 1,
		}
	)
	var lot_item_id: String = s.db.add(
		"items",
		{
			"name": "Linh Đan Đấu Giá",
			"kind": "pill",
			"owner_id": pid,
			"tier": 1,
			"qty": 1,
		}
	)
	var auc_id: String = s.db.add(
		_MarketAuctions.TABLE,
		{
			"place_id": loc_id,
			"status": "announced",
			"fire_season": s.season_index() + 4,
			"lots": [
				{
					"lot_id": "lot_player_1",
					"item_id": lot_item_id,
					"seller_id": pid,
					"consignor_id": pid,
					"reserve": 50,
					"reserved_listing_fee": 0,
					"status": "pending",
				}
			],
		}
	)
	s.sync_player()
	# Open clean season money books AFTER fixture NPCs/assets exist so baseline gap == 0.0.
	if s.db.count(WorldEconomy.TABLE) > 0:
		MoneyLedger.new(s.db, s.player).open_season()
	return {
		"dead_id": pid,
		"heir_id": heir_id,
		"home_id": home_id,
		"beast_id": beast_id,
		"held_item_id": held_item_id,
		"lot_item_id": lot_item_id,
		"auction_id": auc_id,
	}


func _money_gap(s: GameSession) -> float:
	if s.db == null or s.db.count(WorldEconomy.TABLE) <= 0:
		return 0.0
	return float(MoneyLedger.new(s.db, s.player).season_check().get("gap", 0.0))


func _has_active_player_auction_lot(db: WorldDB, pid: String) -> bool:
	for raw_auc in db.all(_MarketAuctions.TABLE):
		if not (raw_auc is Dictionary):
			continue
		for raw_lot in Array((raw_auc as Dictionary).get("lots", [])):
			if not (raw_lot is Dictionary):
				continue
			var lot: Dictionary = raw_lot as Dictionary
			var seller: String = str(lot.get("seller_id", lot.get("consignor_id", "")))
			var st: String = str(lot.get("status", "pending"))
			if seller == pid and st in ["pending", "active", "open"]:
				return true
	return false


func test_one_life_post_death_observer_and_reload_keeps_death_reloaded_false() -> void:
	var gd: GameData = _ratings_small_gd()
	var codex_store := SpyCodexStore.new()
	var ach_store := SpyAchievementStore.new()
	var s: GameSession = _make_session(gd, 9101, KarmicRules.MODE_ONE_LIFE, codex_store, ach_store)
	var dead_id: String = s.player.id
	var pt_id: String = s.playthrough_id

	# Mortal One-Life death writes 1 Lives entry and ends the playthrough.
	s._end_life("Tử chiến tại bí cảnh", "", "duel")
	assert_true(s.life_over, "One-Life death sets life_over = true")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_ENDED, "One-Life death sets status = ended")
	assert_eq(codex_store.lives.size(), 1, "mortal One-Life death writes 1 Lives entry")
	assert_true(codex_store.has_life_for_playthrough(pt_id), "Lives entry tagged with playthrough_id")

	# Reset spies strictly before entering post-death observer mode.
	var lives_before: int = codex_store.lives.size()
	var entries_before: int = codex_store.total_entries()
	var ach_before: int = ach_store.earned.size()
	var karma_before: int = s.karma
	codex_store.reset_counts()
	ach_store.reset_counts()

	var enter_season: int = s.season_index()
	var res: Dictionary = s.enter_observer_mode("post_death")
	assert_true(bool(res.get("ok", false)), "One-Life -> enter_observer_mode('post_death') succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_POST_DEATH_OBSERVER, "session_mode == POST_DEATH_OBSERVER")
	assert_eq(s.playthrough_status, GameSession.STATUS_OBSERVER, "playthrough_status == observer")
	assert_true(s.is_observer_mode(), "is_observer_mode() == true")
	assert_false(s.is_sandbox_mode(), "is_sandbox_mode() == false (sandbox_latched remains false)")

	# AC-OG-02(a): NO new Codex / karma / achievement writes across transition.
	assert_eq(codex_store.total_writes(), 0, "enter_observer_mode writes 0 Codex records")
	assert_eq(codex_store.lives.size(), lives_before, "Codex.lives.size() unchanged across transition")
	assert_eq(codex_store.total_entries(), entries_before, "Codex discoveries unchanged across transition")
	assert_eq(ach_store.total_writes(), 0, "enter_observer_mode writes 0 achievements")
	assert_eq(ach_store.earned.size(), ach_before, "AchievementStore count unchanged")
	assert_eq(s.karma, karma_before, "karma unchanged across post_death transition")

	# Detachment & rating anchor initialization.
	assert_false(s.life_over, "life_over cleared to false")
	assert_true(s.player == null, "player nulled")
	assert_true(s.ticker.player == null, "ticker.player nulled")
	assert_true(s.knowledge == null, "knowledge nulled")
	assert_eq(str(s.pending_blocker().get("kind", "")), "none", "no pending blocker after transition")

	var dead_rec: Dictionary = s.db.peek_record("people", dead_id)
	assert_false(bool(dead_rec.get("is_player", true)), "deceased player flag cleared")
	assert_true(bool(dead_rec.get("prior_player", false)), "deceased marked prior_player")

	var obs_st: Dictionary = s.observer_state()
	var rc: Dictionary = obs_st.get("rating_cursor", {}) as Dictionary
	assert_eq(int(rc.get("observer_rating_anchor", -1)), enter_season, "observer_rating_anchor set to season_index()")
	assert_eq(int(rc.get("planned_season", -1)), enter_season, "_start_ratings() invoked once for anchor season X")
	assert_true(s._rating_batch != null, "anchor season rating batch planned")

	# Reject later heir / rebirth claims and duplicate post_death entry.
	assert_false(bool(s.succeed_heir("p1").get("ok", true)), "heir claim rejected in POST_DEATH_OBSERVER")
	assert_false(bool(s.succeed_rebirth({"name": "Nope"}).get("ok", true)), "rebirth rejected in POST_DEATH_OBSERVER")
	assert_false(bool(s.enter_observer_mode("post_death").get("ok", true)), "duplicate post_death entry rejected")

	# Anchor season X applies cleanly at X + 2 via observer_step().
	var step1: Dictionary = s.observer_step("1x")
	assert_true(bool(step1.get("ok", false)), "observer_step 1 succeeds")
	var step2: Dictionary = s.observer_step("1x")
	assert_true(bool(step2.get("ok", false)), "observer_step 2 succeeds")
	var rc_after: Dictionary = s.observer_state().get("rating_cursor", {}) as Dictionary
	assert_eq(int(rc_after.get("applied_season", -1)), enter_season, "anchor season X applied cleanly at X + 2")

	# One-Life death -> POST_DEATH_OBSERVER -> save -> reload asserts death_reloaded == false
	# (session_persistence.gd `not s.is_observer_mode()` guard).
	var saved_json: String = JSON.stringify(s.to_dict())
	var loaded: GameSession = _make_loader_session(gd, codex_store, ach_store)
	var load_res: Dictionary = loaded.load_dict(JSON.parse_string(saved_json))
	assert_true(bool(load_res.get("ok", false)), "POST_DEATH_OBSERVER save reloads cleanly")
	assert_false(loaded.death_reloaded, "One-Life POST_DEATH_OBSERVER reload keeps death_reloaded == false")
	assert_eq(loaded.session_mode(), GameSession.MODE_POST_DEATH_OBSERVER, "reloaded mode == POST_DEATH_OBSERVER")
	assert_eq(loaded.playthrough_status, GameSession.STATUS_OBSERVER, "reloaded status == observer")
	assert_true(loaded.player == null, "reloaded detached player == null")


func test_continue_mode_succession_post_death_settles_escrow_once_with_zero_extra_writes() -> void:
	var gd: GameData = _ratings_small_gd()
	var codex_store := SpyCodexStore.new()
	var ach_store := SpyAchievementStore.new()
	var s: GameSession = _make_session(gd, 9102, KarmicRules.MODE_CONTINUE, codex_store, ach_store)
	var fx: Dictionary = _setup_escrow_assets(s)
	var dead_id: String = str(fx["dead_id"])
	var heir_id: String = str(fx["heir_id"])
	var home_id: String = str(fx["home_id"])
	var beast_id: String = str(fx["beast_id"])

	# Die peacefully (killer_id == "") in Continue mode -> enters STATUS_SUCCESSION with held estate/escrow.
	s._end_life("Thọ nguyên đã tận", "", "lifespan")
	assert_true(s.life_over, "Continue-mode death sets life_over = true")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "Continue-mode death enters STATUS_SUCCESSION")
	assert_true(s.karma > 0, "Continue-mode Fated Kết Đan life banks karma at death")
	assert_eq(codex_store.lives.size(), 1, "mortal death records 1 Lives entry")
	assert_true(s._last_death_estate_held, "Continue-mode holds estate on natural death")
	assert_false(_SessionSuccession.get_abode_escrow(s).is_empty(), "abode escrow populated during STATUS_SUCCESSION")
	var esc_before: Dictionary = s.db.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID)
	assert_false(Dictionary(esc_before.get("pre_death_map", {})).is_empty(), "pre_death_map snapshot populated")

	# Seed an ascension heirloom entry in escrow as well to verify _clear_ascension_heirlooms() runs cleanly.
	var esc_mut: Dictionary = s.db.get_record("world", _SessionSuccession.ESCROW_RECORD_ID)
	esc_mut["ascension_heirlooms"] = [{"item_id": str(fx["held_item_id"]), "name": "Thanh Phong Kiếm"}]
	s.db.put("world", esc_mut)
	assert_eq(_SessionSuccession.get_ascension_heirlooms(s).size(), 1, "ascension heirloom seeded in escrow")

	var beast_before: Dictionary = s.db.peek_record("people", beast_id)
	assert_eq(str(beast_before.get("owner_id", "")), dead_id, "companion still owned before observer transition")

	# Reset spies & capture money conservation baseline right before enter_observer_mode("post_death").
	var gap_before: float = _money_gap(s)
	var karma_before: int = s.karma
	var lives_before: int = codex_store.lives.size()
	var entries_before: int = codex_store.total_entries()
	var ach_before: int = ach_store.earned.size()
	codex_store.reset_counts()
	ach_store.reset_counts()

	var enter_season: int = s.season_index()
	var res: Dictionary = s.enter_observer_mode("post_death")
	assert_true(bool(res.get("ok", false)), "Continue STATUS_SUCCESSION -> enter_observer_mode('post_death') succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_POST_DEATH_OBSERVER, "entered POST_DEATH_OBSERVER")
	assert_eq(s.playthrough_status, GameSession.STATUS_OBSERVER, "playthrough_status == observer")
	assert_false(s.is_sandbox_mode(), "sandbox_latched remains false")

	# AC-OG-02(b): ZERO new Codex, karma, or achievement writes; banked Continue karma retained.
	assert_eq(codex_store.total_writes(), 0, "post_death transition performs 0 Codex writes")
	assert_eq(codex_store.lives.size(), lives_before, "Codex.lives.size() unchanged")
	assert_eq(codex_store.total_entries(), entries_before, "Codex entries unchanged")
	assert_eq(ach_store.total_writes(), 0, "post_death transition performs 0 achievement writes")
	assert_eq(ach_store.earned.size(), ach_before, "earned achievements unchanged")
	assert_eq(s.karma, karma_before, "already-banked Continue karma retained with no second payout")

	# All 5 shipped end_playthrough() cleanup helpers settled cleanly:
	# 1) _ruin_escrowed_abode
	assert_true(_SessionSuccession.get_abode_escrow(s).is_empty(), "abode escrow cleared")
	var home_after: Dictionary = s.db.peek_record("places", home_id)
	assert_eq(
		str(Dictionary(Dictionary(home_after.get("qi", {})).get("abode", {})).get("state", "")),
		"ruin",
		"escrowed abode ruined by _ruin_escrowed_abode()"
	)
	# 2) _clear_ascension_heirlooms
	assert_true(_SessionSuccession.get_ascension_heirlooms(s).is_empty(), "ascension heirlooms cleared")
	# 3) _clear_pre_death_map
	var esc_after: Dictionary = s.db.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID)
	assert_true(Dictionary(esc_after.get("pre_death_map", {})).is_empty(), "pre_death_map cleared")
	# 4) _settle_held_estate_standard + auction lots + money conservation
	assert_false(s._last_death_estate_held, "_last_death_estate_held cleared")
	var dead_rec: Dictionary = s.db.peek_record("people", dead_id)
	assert_eq(int(dead_rec.get("linh_thach", 0)), 0, "deceased purse settled to 0")
	assert_false(bool(dead_rec.get("is_player", true)), "is_player cleared")
	assert_true(bool(dead_rec.get("prior_player", false)), "prior_player set")
	var remaining_items: Array = s.db.items_of(dead_id)
	assert_eq(remaining_items.size(), 0, "no held items remain owned by deceased player")
	assert_false(_has_active_player_auction_lot(s.db, dead_id), "no pending auction lots remain for deceased player")
	var gap_after: float = _money_gap(s)
	assert_true(absf(gap_after - gap_before) < 1e-5, "money conservation |gap_w| < 1e-5 after escrow settlement")
	# 5) _release_dead_player_companions
	var beast_after: Dictionary = s.db.peek_record("people", beast_id)
	assert_eq(str(beast_after.get("owner_id", "")), "", "companion released (owner_id cleared)")
	assert_false(bool(beast_after.get("is_natal", true)), "companion natal bond cleared")

	# Detachment, rating anchor & heir claim rejection.
	assert_false(s.life_over, "life_over cleared")
	assert_true(s.player == null, "player nulled")
	assert_true(s.ticker.player == null, "ticker.player nulled")
	assert_true(s.knowledge == null, "knowledge nulled")
	var rc: Dictionary = s.observer_state().get("rating_cursor", {}) as Dictionary
	assert_eq(int(rc.get("observer_rating_anchor", -1)), enter_season, "observer_rating_anchor == season_index()")
	assert_eq(int(rc.get("planned_season", -1)), enter_season, "_start_ratings() ran once for anchor season")
	assert_false(bool(s.succeed_heir(heir_id).get("ok", true)), "later heir claim rejected after post_death observer")
	assert_false(bool(s.enter_observer_mode("post_death").get("ok", true)), "second post_death transition rejected")


func test_sandbox_end_life_preserves_inflight_rating_prev_batch_directly() -> void:
	var gd: GameData = _ratings_small_gd()
	var codex_store := SpyCodexStore.new()
	var ach_store := SpyAchievementStore.new()
	var s: GameSession = _make_session(gd, 9104, KarmicRules.MODE_CONTINUE, codex_store, ach_store)
	assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "sandbox enabled")

	# Put an explicit non-player sentinel SeasonBatch into _rating_prev before end_life().
	var sentinel_batch := SeasonBatch.new(s.ratings)
	sentinel_batch.game_seed = s.seed_value
	sentinel_batch.season = s.season_index()
	sentinel_batch.budget = 0
	s._rating_prev = sentinel_batch

	_SessionSuccession.end_life(s, "Thọ nguyên đã tận", "", "lifespan")
	assert_true(s._rating_prev == sentinel_batch, "sandbox end_life() preserves in-flight _rating_prev batch")
	assert_true(s._pending_sandbox_death, "_pending_sandbox_death set")
	assert_true(bool(s.finalize_sandbox_death().get("ok", false)), "finalize_sandbox_death succeeds")
	assert_true(s._rating_prev == sentinel_batch, "finalize_sandbox_death preserves in-flight _rating_prev batch")


func test_round_trip_all_five_canonical_session_modes_and_legacy_v3() -> void:
	var gd: GameData = _ratings_small_gd()
	var codex_store := SpyCodexStore.new()
	var ach_store := SpyAchievementStore.new()

	# 1. MORTAL_PLAY
	var s_mortal: GameSession = _make_session(gd, 9110, KarmicRules.MODE_ONE_LIFE, codex_store, ach_store, "mortal")
	_assert_mode_round_trip(
		gd, s_mortal, GameSession.MODE_MORTAL_PLAY, KarmicRules.STATUS_ACTIVE, false, false, true
	)

	# Legacy SAVE_VERSION=3 without w_observer_state loads cleanly as MORTAL_PLAY.
	var legacy_d: Dictionary = JSON.parse_string(JSON.stringify(s_mortal.to_dict()))
	(Dictionary(Dictionary(legacy_d["db"])["tables"])["world"] as Dictionary).erase(GameSession.OBSERVER_STATE_RECORD_ID)
	var s_legacy: GameSession = _make_loader_session(gd, codex_store, ach_store)
	assert_true(bool(s_legacy.load_dict(legacy_d).get("ok", false)), "legacy v3 save without w_observer_state loads")
	assert_eq(s_legacy.session_mode(), GameSession.MODE_MORTAL_PLAY, "legacy save defaults to MORTAL_PLAY")
	assert_false(s_legacy.is_sandbox_mode(), "legacy save sandbox_latched == false")

	# 2. OBSERVER_READONLY
	var s_obs_ro: GameSession = _make_session(gd, 9111, KarmicRules.MODE_ONE_LIFE, codex_store, ach_store, "observer")
	_assert_mode_round_trip(
		gd, s_obs_ro, GameSession.MODE_OBSERVER_READONLY, GameSession.STATUS_OBSERVER, true, false, false
	)

	# 3. POST_DEATH_OBSERVER
	var s_post: GameSession = _make_session(gd, 9112, KarmicRules.MODE_ONE_LIFE, codex_store, ach_store, "mortal")
	s_post._end_life("Tử trận", "", "duel")
	assert_true(bool(s_post.enter_observer_mode("post_death").get("ok", false)), "enter post_death observer")
	_assert_mode_round_trip(
		gd, s_post, GameSession.MODE_POST_DEATH_OBSERVER, GameSession.STATUS_OBSERVER, true, false, false
	)

	# 4. OBSERVER_GOD
	var s_god: GameSession = _make_session(gd, 9113, KarmicRules.MODE_ONE_LIFE, codex_store, ach_store, "observer")
	assert_true(bool(s_god.enable_sandbox_mode().get("ok", false)), "enable sandbox from OBSERVER_READONLY")
	_assert_mode_round_trip(
		gd, s_god, GameSession.MODE_OBSERVER_GOD, GameSession.STATUS_OBSERVER, true, true, false
	)

	# 5. POSSESSED_SANDBOX
	var s_poss: GameSession = _make_session(gd, 9114, KarmicRules.MODE_CONTINUE, codex_store, ach_store, "mortal")
	assert_true(bool(s_poss.enable_sandbox_mode().get("ok", false)), "enable sandbox from MORTAL_PLAY")
	_assert_mode_round_trip(
		gd, s_poss, GameSession.MODE_POSSESSED_SANDBOX, KarmicRules.STATUS_ACTIVE, false, true, true
	)


func _assert_mode_round_trip(
	gd: GameData,
	src: GameSession,
	expected_mode: String,
	expected_status: String,
	expected_observer: bool,
	expected_sandbox: bool,
	expected_has_player: bool
) -> void:
	assert_eq(src.session_mode(), expected_mode, "source mode == %s" % expected_mode)
	var payload: Dictionary = JSON.parse_string(JSON.stringify(src.to_dict()))
	var dst: GameSession = _make_loader_session(gd, SpyCodexStore.new(), SpyAchievementStore.new())
	var lr: Dictionary = dst.load_dict(payload)
	assert_true(bool(lr.get("ok", false)), "load_dict succeeds for %s: %s" % [expected_mode, str(lr)])
	assert_eq(dst.session_mode(), expected_mode, "round-trip mode == %s" % expected_mode)
	assert_eq(dst.playthrough_status, expected_status, "round-trip status == %s" % expected_status)
	assert_eq(dst.is_observer_mode(), expected_observer, "round-trip is_observer_mode == %s" % str(expected_observer))
	assert_eq(dst.is_sandbox_mode(), expected_sandbox, "round-trip is_sandbox_mode == %s" % str(expected_sandbox))
	if expected_has_player:
		assert_true(dst.player != null, "%s preserves non-null player" % expected_mode)
		assert_true(dst.knowledge != null, "%s preserves non-null knowledge" % expected_mode)
	else:
		assert_true(dst.player == null, "%s preserves null player" % expected_mode)
		assert_true(dst.ticker.player == null, "%s preserves null ticker.player" % expected_mode)
		assert_true(dst.knowledge == null, "%s preserves null knowledge" % expected_mode)


func test_rejects_contradictory_mode_status_player_tuples_without_mutating_live_session() -> void:
	var gd: GameData = _ratings_small_gd()
	var live: GameSession = _make_session(gd, 9120, KarmicRules.MODE_ONE_LIFE, SpyCodexStore.new(), SpyAchievementStore.new())
	var live_pid: String = live.player.id
	var live_rev: int = live.state_revision

	var mortal_base: Dictionary = JSON.parse_string(JSON.stringify(live.to_dict()))
	var obs_src: GameSession = _make_session(
		gd, 9121, KarmicRules.MODE_ONE_LIFE, SpyCodexStore.new(), SpyAchievementStore.new(), "observer"
	)
	var obs_base: Dictionary = JSON.parse_string(JSON.stringify(obs_src.to_dict()))

	var bad_cases: Array = []

	# Case 1: Detached mode with non-empty player_id.
	var c1: Dictionary = obs_base.duplicate(true)
	c1["player_id"] = live_pid
	bad_cases.append({"name": "detached_with_player_id", "data": c1})

	# Case 2: Embodied mode with empty player_id.
	var c2: Dictionary = mortal_base.duplicate(true)
	c2["player_id"] = ""
	bad_cases.append({"name": "embodied_without_player_id", "data": c2})

	# Case 3: Detached mode with playthrough_status == "active".
	var c3: Dictionary = obs_base.duplicate(true)
	c3["playthrough_status"] = KarmicRules.STATUS_ACTIVE
	bad_cases.append({"name": "detached_with_active_status", "data": c3})

	# Case 4: Embodied mode with playthrough_status == "observer".
	var c4: Dictionary = mortal_base.duplicate(true)
	c4["playthrough_status"] = GameSession.STATUS_OBSERVER
	bad_cases.append({"name": "embodied_with_observer_status", "data": c4})

	# Case 5: Detached mode with life_over == true.
	var c5: Dictionary = obs_base.duplicate(true)
	c5["life_over"] = true
	bad_cases.append({"name": "detached_with_life_over_true", "data": c5})

	# Case 6: Sandbox mode (OBSERVER_GOD) with sandbox_latched == false.
	var c6: Dictionary = obs_base.duplicate(true)
	var obs6: Dictionary = Dictionary(Dictionary(c6["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	obs6["session_mode"] = GameSession.MODE_OBSERVER_GOD
	obs6["sandbox_latched"] = false
	bad_cases.append({"name": "observer_god_without_sandbox_latch", "data": c6})

	# Case 7: Non-sandbox mode (OBSERVER_READONLY) with sandbox_latched == true.
	var c7: Dictionary = obs_base.duplicate(true)
	var obs7: Dictionary = Dictionary(Dictionary(c7["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	obs7["session_mode"] = GameSession.MODE_OBSERVER_READONLY
	obs7["sandbox_latched"] = true
	bad_cases.append({"name": "observer_readonly_with_sandbox_latch", "data": c7})

	# Case 8: Embodied POSSESSED_SANDBOX with sandbox_latched == false.
	var c8: Dictionary = mortal_base.duplicate(true)
	var w8: Dictionary = Dictionary(Dictionary(c8["db"])["tables"])["world"]
	w8[GameSession.OBSERVER_STATE_RECORD_ID] = {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_POSSESSED_SANDBOX,
		"detached_origin": "",
		"sandbox_latched": false,
	}
	bad_cases.append({"name": "possessed_sandbox_without_sandbox_latch", "data": c8})

	# Case 9: Unrecognized session_mode.
	var c9: Dictionary = obs_base.duplicate(true)
	var obs9: Dictionary = Dictionary(Dictionary(c9["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	obs9["session_mode"] = "UNKNOWN_MODE"
	bad_cases.append({"name": "unknown_session_mode", "data": c9})

	# Case 10: Unrecognized detached_origin.
	var c10: Dictionary = obs_base.duplicate(true)
	var obs10: Dictionary = Dictionary(Dictionary(c10["db"])["tables"])["world"][GameSession.OBSERVER_STATE_RECORD_ID]
	obs10["detached_origin"] = "bogus_origin"
	bad_cases.append({"name": "unknown_detached_origin", "data": c10})

	for entry_v in bad_cases:
		var entry: Dictionary = entry_v as Dictionary
		var res: Dictionary = live.load_dict(entry["data"])
		assert_false(bool(res.get("ok", true)), "contradictory tuple '%s' rejected" % str(entry["name"]))
		assert_eq(live.session_mode(), GameSession.MODE_MORTAL_PLAY, "live mode intact after '%s'" % str(entry["name"]))
		assert_true(live.player != null and live.player.id == live_pid, "live player intact after '%s'" % str(entry["name"]))
		assert_eq(live.state_revision, live_rev, "live state_revision untouched after '%s'" % str(entry["name"]))


func test_possessed_sandbox_death_in_cultivate_and_finalize_sandbox_death() -> void:
	var gd: GameData = _ratings_small_gd()
	var codex_store := SpyCodexStore.new()
	var ach_store := SpyAchievementStore.new()
	# Started in Continue mode to prove `is_continue = (playthrough_mode == MODE_CONTINUE) and not is_sandbox_mode()`
	# routes POSSESSED_SANDBOX deaths through the One-Life settlement branch (killer_id == "").
	var s: GameSession = _make_session(gd, 9103, KarmicRules.MODE_CONTINUE, codex_store, ach_store)
	var enable_res: Dictionary = s.enable_sandbox_mode()
	assert_true(bool(enable_res.get("ok", false)), "enable_sandbox_mode succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_POSSESSED_SANDBOX, "session_mode == POSSESSED_SANDBOX")
	assert_true(s.is_sandbox_mode(), "is_sandbox_mode == true")

	# Pre-anchor observer_rating_anchor so we can assert finalize_sandbox_death() preserves it unchanged.
	var expected_anchor: int = s.season_index() - 2
	var st_init: Dictionary = s.db.get_record("world", GameSession.OBSERVER_STATE_RECORD_ID)
	var rc_init: Dictionary = Dictionary(st_init.get("rating_cursor", {})).duplicate(true)
	rc_init["observer_rating_anchor"] = expected_anchor
	st_init["rating_cursor"] = rc_init
	s.db.put("world", st_init)

	var fx: Dictionary = _setup_escrow_assets(s)
	var host_id: String = str(fx["dead_id"])
	var home_id: String = str(fx["home_id"])
	var beast_id: String = str(fx["beast_id"])

	# Seed unclaimed pending_tribulation_reward & dao_stele_karma_boons to assert both are cleared/skipped.
	s.pending_tribulation_reward = {"realm_index": 3, "choices": [{"id": "boon_a"}]}
	s.player.player_milestones["dao_stele_karma_boons"] = 1
	s.sync_player()

	# Push host to the brink of lifespan expiration so dying occurs naturally (killer_id == "") inside cultivate(10).
	var max_life: float = CultivationRules.lifespan(s.player, s.gd, s.sheet()).total
	s.player.age = max_life - 0.1
	s.sync_player()

	codex_store.reset_counts()
	ach_store.reset_counts()

	# Part 1: Die inside cultivate(10) — end_life() runs split phase 1 without nulling player yet.
	var cult_res: Dictionary = s.cultivate(10)
	assert_true(bool(cult_res.get("ok", false)), "cultivate(10) returns ok: true when possessed host dies")
	assert_true(
		bool(cult_res.get("died", false)),
		"cultivate(10) returns died: true when possessed host dies (AC-OG-02(c))"
	)

	# Verify split phase-1 state immediately after end_life() returns from cultivate(10):
	assert_true(s._pending_sandbox_death, "end_life() sets _pending_sandbox_death = true")
	assert_true(s.life_over, "end_life() keeps life_over = true until finalize_sandbox_death()")
	assert_true(s.player != null, "end_life() keeps dead s.player non-null until calling action returns")
	assert_false(s.player.alive, "dead host player.alive == false")
	assert_true(
		s.playthrough_status != KarmicRules.STATUS_SUCCESSION,
		"sandbox host death skips STATUS_SUCCESSION (routes via is_continue == false)"
	)
	assert_eq(s.playthrough_status, KarmicRules.STATUS_ENDED, "split phase 1 routes through One-Life branch")

	# Verify in-flight rating batches were preserved (NOT cancelled/wiped by _finish_ratings(false)).
	assert_true(
		s._rating_prev != null or s._rating_batch != null,
		"in-flight rating batches preserved across sandbox end_life()"
	)

	# Verify One-Life settlement ran unconditionally despite Continue mode + killer_id == "":
	assert_eq(int(s.player.linh_thach), 0, "One-Life settlement cleared player.linh_thach to 0")
	assert_false(s._last_death_estate_held, "sandbox death does not hold Continue estate")
	assert_true(_SessionSuccession.get_abode_escrow(s).is_empty(), "sandbox death does not create abode escrow")
	var esc_mid: Dictionary = s.db.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID)
	assert_true(Dictionary(esc_mid.get("pre_death_map", {})).is_empty(), "sandbox death does not snapshot pre_death_map")
	var home_mid: Dictionary = s.db.peek_record("places", home_id)
	assert_eq(
		str(Dictionary(Dictionary(home_mid.get("qi", {})).get("abode", {})).get("state", "")),
		"ruin",
		"sandbox host abode ruined immediately"
	)
	var beast_mid: Dictionary = s.db.peek_record("people", beast_id)
	assert_eq(str(beast_mid.get("owner_id", "")), "", "sandbox host companion released immediately")
	assert_eq(s.db.items_of(host_id).size(), 0, "sandbox host held items settled immediately")

	# Verify Codex, karma, stele, and achievements skipped.
	assert_eq(codex_store.total_writes(), 0, "sandbox death writes 0 Codex records")
	assert_eq(codex_store.lives.size(), 0, "sandbox death writes 0 Lives entries")
	assert_eq(ach_store.total_writes(), 0, "sandbox death writes 0 achievements")
	assert_eq(s.karma, 0, "sandbox death awards 0 karma")
	assert_eq(s._last_death_karma_earned, 0, "sandbox death _last_death_karma_earned == 0 (stele skipped)")

	var gap_after_cult: float = _money_gap(s)
	assert_true(absf(gap_after_cult) < 1e-5, "money conservation |gap| < 1e-5 after cultivate death settlement")

	# Part 2: Post-action finalize_sandbox_death() transitions cleanly into OBSERVER_GOD.
	var fin_res: Dictionary = s.finalize_sandbox_death()
	assert_true(bool(fin_res.get("ok", false)), "finalize_sandbox_death() succeeds")
	assert_eq(s.session_mode(), GameSession.MODE_OBSERVER_GOD, "session_mode == OBSERVER_GOD")
	assert_eq(s.playthrough_status, GameSession.STATUS_OBSERVER, "playthrough_status == observer")
	assert_true(s.is_observer_mode(), "is_observer_mode() == true")
	assert_true(s.is_sandbox_mode(), "sandbox_latched remains true")
	assert_true(s.player == null, "finalize_sandbox_death nulls s.player")
	assert_true(s.ticker.player == null, "finalize_sandbox_death nulls s.ticker.player")
	assert_true(s.knowledge == null, "finalize_sandbox_death nulls s.knowledge")
	assert_true(s.pending_tribulation_reward.is_empty(), "pending_tribulation_reward unconditionally cleared")
	assert_false(s.life_over, "life_over cleared to false")
	assert_false(s._pending_sandbox_death, "_pending_sandbox_death cleared to false")

	# Preserve observer_rating_anchor unchanged.
	var rc_after: Dictionary = s.observer_state().get("rating_cursor", {}) as Dictionary
	assert_eq(
		int(rc_after.get("observer_rating_anchor", -1)),
		expected_anchor,
		"finalize_sandbox_death preserves existing observer_rating_anchor unchanged"
	)

	# Verify _mark_prior_player(..., false, true) effects & zero residue & |gap_w| < 1e-5.
	var host_rec: Dictionary = s.db.peek_record("people", host_id)
	assert_false(bool(host_rec.get("is_player", true)), "former possessed host is_player == false")
	assert_true(bool(host_rec.get("prior_player", false)), "former possessed host prior_player == true")
	assert_eq(float(host_rec.get("linh_thach", -1.0)), 0.0, "former possessed host purse == 0.0")
	var w_meta: Dictionary = s.db.peek_record("world", "w_meta")
	assert_true(Array(w_meta.get("prior_player_ids", [])).has(host_id), "host recorded in w_meta.prior_player_ids")
	assert_true(s.ticker.protected_person_ids.has(host_id), "host recorded in ticker.protected_person_ids")
	assert_true(_SessionSuccession.get_abode_escrow(s).is_empty(), "zero abode escrow residue")
	assert_eq(s.db.items_of(host_id).size(), 0, "zero held-item residue")
	assert_false(_has_active_player_auction_lot(s.db, host_id), "zero auction lot residue")
	assert_eq(codex_store.lives.size(), 0, "zero CodexStore Lives residue")
	var gap_after_fin: float = _money_gap(s)
	assert_true(
		absf(gap_after_fin - gap_after_cult) < 1e-5,
		"money conservation |gap_w| < 1e-5 across finalize_sandbox_death()"
	)
