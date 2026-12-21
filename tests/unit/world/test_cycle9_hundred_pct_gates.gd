extends DaoTestSuite
## Cycle 9 — 100% Quality Gate Regression & Property Test Suite.
## Covers all cross-lane invariants landed for Cycle 9:
## 1. 10,000-life marriage/remarriage integrity property test (Ties.pin_dao_lu + end_part + widowhood).
## 2. Multi-decree game-season checkpoint cooldown & warning metadata + destructive forced checkpoints.
## 3. 50/50 EN<->VI template-ID parity, coda-direction gating, opener-scene gating & micro-grammar lints.
## 4. Corpus-level recency memory (`ProseComposer.new_dedupe_ctx`).
## 5. Deuteranopia & protanopia simulated colour-blind adjacency contrast (`ΔE >= 22.0`).
## 6. Fixed canonical `s1..s9` sect-realm colours identical across seeds (`11`, `23`, `71`).
## 7. Scripted God Mode Decree -> Rollback -> Replay hash-identity integration test (`|gap| < 1e-6`, `0` orphans).

const _MapView := preload("res://src/ui/map/map_view.gd")
const _Soak := preload("res://tools/qa/phase4_gate2_soak.gd")
const _Prose := preload("res://src/gameplay/world/prose_composer.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const _CrawlUi := preload("res://tools/qa/crawl_ui.gd")


func _loc_en() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _loc_vi() -> Loc:
	return TestFixtures.test_loc("vi", game_data())


static func _make_person(pid: String, name_s: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": name_s,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"realm_index": 2,
		"stage": 1,
		"age": 32.0,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"location_id": "l1",
		"linh_thach": 1000.0,
		"power": 500.0,
		"npc_traits": {"personality": ["calm"], "gained": []},
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


static func _srgb_to_linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


static func _linear_to_srgb(c: float) -> float:
	var cl: float = clampf(c, 0.0, 1.0)
	return 12.92 * cl if cl <= 0.0031308 else 1.055 * pow(cl, 1.0 / 2.4) - 0.055


## Viénot (1999) linear-sRGB simulation matrices for deuteranopia and protanopia.
static func _simulate_cvd(col: Color, mode: String) -> Color:
	var rl: float = _srgb_to_linear(col.r)
	var gl: float = _srgb_to_linear(col.g)
	var bl: float = _srgb_to_linear(col.b)
	var r2: float
	var g2: float
	var b2: float
	if mode == "deutan":
		r2 = 0.292753 * rl + 0.707247 * gl
		g2 = 0.292753 * rl + 0.707247 * gl
		b2 = -0.022337 * rl + 0.022337 * gl + bl
	else:
		r2 = 0.11204 * rl + 0.88796 * gl
		g2 = 0.11204 * rl + 0.88796 * gl
		b2 = 0.00401 * rl - 0.00401 * gl + bl
	return Color(_linear_to_srgb(r2), _linear_to_srgb(g2), _linear_to_srgb(b2), col.a)


# ---------------------------------------------------------------------------
# 1. 10,000-Life Marriage / Remarriage Integrity Property Test
# ---------------------------------------------------------------------------


func test_c9_gate_1_10k_life_marriage_remarriage_integrity() -> void:
	var gd: GameData = game_data()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261221
	var total_lives: int = 10000
	var dup_active_violations: int = 0
	var bigamy_violations: int = 0
	var remarry_same_ex_violations: int = 0
	var married_total: int = 0
	var remarried_after_widow: int = 0

	var db := WorldDB.new()
	db.put("sects", {"id": "s1", "name": "Tùng Đào Cung", "marriage_policy": "open"})
	db.put("places", {"id": "l1", "name": "Thanh Hà Trấn", "region_id": "r1"})

	for life_i in total_lives:
		if life_i % 250 == 0:
			db = WorldDB.new()
			db.put("sects", {"id": "s1", "name": "Tùng Đào Cung", "marriage_policy": "open"})
			db.put("places", {"id": "l1", "name": "Thanh Hà Trấn", "region_id": "r1"})

		var p_main: String = "p_%d_0" % life_i
		var cand_ids: Array[String] = [
			"p_%d_1" % life_i,
			"p_%d_2" % life_i,
			"p_%d_3" % life_i,
		]
		var season_now: int = 4800 + (life_i % 200)
		db.set_sim_clock(1200 + int(season_now / 4), season_now % 4)
		db.put("people", _make_person(p_main, "Chủ %d" % life_i, {"realm_index": 3, "cast_key": "ck_" + p_main}))
		for ci in cand_ids.size():
			db.put("people", _make_person(cand_ids[ci], "Bạn %d_%d" % [life_i, ci], {"realm_index": 3, "cast_key": "ck_" + cand_ids[ci]}))

		var active_spouse: String = ""
		var past_spouses: Dictionary = {}
		var living_spouses_seen: Dictionary = {}
		var marriage_events_per_partner: Dictionary = {}

		for step_i in 6:
			season_now += 4
			db.set_sim_clock(1200 + int(season_now / 4), season_now % 4)
			var action: int = rng.randi_range(0, 9)
			var target: String = cand_ids[rng.randi_range(0, cand_ids.size() - 1)]

			if action <= 5:
				# Attempt marriage (includes duplicate active, living bigamy, and former spouse re-proposal).
				var res: Dictionary = Ties.pin_dao_lu(gd, db, p_main, target, season_now, false, {})
				if bool(res.get("ok", false)) and not bool(res.get("already_spouses", false)):
					if active_spouse != "" and active_spouse != target:
						bigamy_violations += 1
					if past_spouses.has(target):
						remarry_same_ex_violations += 1
					var prev_cnt: int = int(marriage_events_per_partner.get(target, 0))
					if prev_cnt >= 1:
						dup_active_violations += 1
					marriage_events_per_partner[target] = prev_cnt + 1
					if active_spouse != "":
						remarried_after_widow += 1
					elif not past_spouses.is_empty():
						remarried_after_widow += 1
					active_spouse = target
					living_spouses_seen[target] = true
					married_total += 1
			elif action <= 7 and active_spouse != "":
				# Kill current spouse cleanly via tie end + alive=false.
				var sp_rec: Dictionary = db.get_record("people", active_spouse)
				sp_rec["alive"] = false
				sp_rec["death_year"] = 1200 + int(season_now / 4)
				db.put("people", sp_rec)
				var trec: Dictionary = Ties._record(db, p_main, active_spouse)
				Ties.end_part(db, trec, "dao_lu", "partner_died", season_now, {"kind": "death"})
				past_spouses[active_spouse] = true
				living_spouses_seen.erase(active_spouse)
				active_spouse = ""
			elif action == 8 and active_spouse != "":
				# Divorce / dissolve current marriage cleanly.
				var trec2: Dictionary = Ties._record(db, p_main, active_spouse)
				Ties.end_part(db, trec2, "dao_lu", "dissolved", season_now, {"kind": "divorce"})
				past_spouses[active_spouse] = true
				living_spouses_seen.erase(active_spouse)
				active_spouse = ""
			elif action == 9 and active_spouse != "":
				# Duplicate re-proposal to exact same active spouse must be idempotent/refused without dup.
				var dup_r: Dictionary = Ties.pin_dao_lu(gd, db, p_main, active_spouse, season_now, false, {})
				if bool(dup_r.get("ok", false)) and not bool(dup_r.get("already_spouses", false)):
					dup_active_violations += 1

		# Verify WorldDB never holds > 1 living dao_lu spouse for `p_main`.
		var live_sp_n: int = 0
		for raw_t in db.ties_of_any(p_main):
			var td: Dictionary = raw_t as Dictionary
			var pin_d: Dictionary = td.get("pin", {}) as Dictionary if td.get("pin") is Dictionary else {}
			if bool(pin_d.get("dao_lu", false)):
				var o_id: String = str(td.get("b", "")) if str(td.get("a", "")) == p_main else str(td.get("a", ""))
				var o_rec: Dictionary = db.peek_record("people", o_id)
				if bool(o_rec.get("alive", false)):
					live_sp_n += 1
		if live_sp_n > 1:
			bigamy_violations += 1

	assert_true(married_total >= 1000, "10k property test exercised >= 1000 marriages (got %d)" % married_total)
	assert_true(remarried_after_widow >= 100, "10k property test exercised >= 100 post-widow/divorce remarriages (got %d)" % remarried_after_widow)
	assert_eq(bigamy_violations, 0, "0 concurrent living bigamy violations across 10k lives")
	assert_eq(dup_active_violations, 0, "0 duplicate same-spouse marriages across 10k lives")
	assert_eq(remarry_same_ex_violations, 0, "0 silent remarriages to same former spouse without rekindled beat")


# ---------------------------------------------------------------------------
# 2. Multi-Decree Game-Season Cooldown & Warning Metadata Test
# ---------------------------------------------------------------------------


func test_c9_gate_2_multi_decree_game_season_cooldown_and_warning() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	var boot: Dictionary = s.new_game(11, {}, null, "observer")
	assert_true(bool(boot.get("ok", false)), "observer boot ok")
	s.enable_sandbox_mode()
	for _i in 4:
		s.observer_step("1x", {"preset": "quiet"}, {})

	var cp_dir: String = "user://c9_gate_cooldown_test_%d" % OS.get_process_id()
	var store := SaveStore.new(cp_dir)
	var y1: int = s.year
	var sn1: int = s.season

	var cp1: Dictionary = s.create_divine_checkpoint(cp_dir, "Drop Relic Lure #1", "drop_relic_lure", false)
	assert_true(bool(cp1.get("ok", false)), "cp1 ok")
	assert_true(bool(cp1.get("created", false)), "cp1 created fresh checkpoint")
	assert_eq(int(cp1.get("cooldown_seasons", -1)), 4, "cooldown_seasons == 4")
	assert_eq(int(cp1.get("remaining_seasons", -1)), 0, "remaining_seasons == 0 when created")
	assert_eq(str(cp1.get("will_also_undo_decree", "")), "", "no multi-decree warning on fresh checkpoint")

	# Same game season (even if wall-clock seconds jump far ahead!) MUST skip cooldown for non-destructive decree.
	var cp2: Dictionary = s.create_divine_checkpoint(cp_dir, "Drop Relic Lure #2", "drop_relic_lure", false, int(Time.get_unix_time_from_system()) + 9999)
	assert_true(bool(cp2.get("ok", false)), "cp2 ok")
	assert_false(bool(cp2.get("created", true)), "cp2 skipped within 4-season cooldown")
	assert_true(bool(cp2.get("skipped_cooldown", false)), "cp2 flagged skipped_cooldown")
	assert_eq(int(cp2.get("remaining_seasons", 0)), 4, "remaining_seasons == 4 in same season")
	assert_eq(str(cp2.get("will_also_undo_decree", "")), "Drop Relic Lure #1", "will_also_undo_decree cites prior decree")
	assert_eq(int(cp2.get("earliest_undone_year", -1)), y1, "earliest_undone_year matches cp1 year")
	assert_eq(int(cp2.get("earliest_undone_season", -1)), sn1, "earliest_undone_season matches cp1 season")

	# Destructive decree inside cooldown MUST force fresh checkpoint.
	var cp_dest: Dictionary = s.create_divine_checkpoint(cp_dir, "Shatter Sect", "shatter_sect", false)
	assert_true(bool(cp_dest.get("ok", false)) and bool(cp_dest.get("created", false)), "destructive shatter_sect forces fresh checkpoint")
	assert_true(bool(cp_dest.get("forced_destructive", false)), "forced_destructive == true")

	# Advance 4 game seasons -> non-destructive checkpoint allowed again.
	for _a in 4:
		s.observer_step("1x", {"preset": "quiet"}, {})
	var cp3: Dictionary = s.create_divine_checkpoint(cp_dir, "Bless Bloodline", "bless_bloodline", false)
	assert_true(bool(cp3.get("created", false)), "after 4 game seasons fresh checkpoint created")
	assert_eq(int(cp3.get("remaining_seasons", -1)), 0, "remaining_seasons == 0 after cooldown expiry")

	for raw_cp in s.list_divine_checkpoints():
		if raw_cp is Dictionary:
			var sn: String = str((raw_cp as Dictionary).get("slot_name", (raw_cp as Dictionary).get("slot", ""))).strip_edges()
			if sn != "":
				store.delete(sn)


# ---------------------------------------------------------------------------
# 3. 50/50 EN<->VI Template-ID Parity, Coda Direction & Micro-Grammar Test
# ---------------------------------------------------------------------------


func test_c9_gate_3_50_50_en_vi_template_id_parity_and_coda_direction() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("places", {"id": "l_2", "name": "Ruined Abode"})
	s.db.put("sects", {"id": "s_1", "name": "Thiên Xu Tông", "kind": "great", "seat_place_id": "l_1"})
	s.db.put("sects", {"id": "s_2", "name": "Lạc Hà Tông", "kind": "great", "seat_place_id": "l_2"})
	s.db.put("people", _make_person("p_1", "Hàn Lập", {"realm_index": 3, "sect_id": "s_1"}))
	s.db.put("people", _make_person("p_2", "Lệ Phi Vũ", {"realm_index": 3, "sect_id": "s_2"}))

	for i in 60:
		# 60 unique (year, season) pairs in Y1350..Y1364 so unrelated macro fixtures never merge as same-season pairs.
		@warning_ignore("integer_division")
		var yr: int = 1350 + int(i / 4)
		var sn: int = i % 4
		match i % 6:
			0:
				s.db.log_event(yr, sn, "great_power_shift", "", [], ["l_1"], ["s_1"], {
					"news": true, "kind": "top6_exit", "sect_id": "s_1",
					"prose": {"comp_id": "great_power_shift", "slots": {"kind": "top6_exit", "sect_id": "s_1"}},
				})
			1:
				s.db.log_event(yr, sn, "ruin_formed", "", [], ["l_2"], ["s_2"], {
					"news": true, "sect_id": "s_2", "place_id": "l_2",
					"prose": {"comp_id": "ruin_formed", "slots": {"kind": "fallen_great_sect", "sect_id": "s_2", "place_id": "l_2"}},
				})
			2:
				s.db.log_event(yr, sn, "artifact_looted", "", ["p_1", "p_2"], ["l_1"], ["s_1"], {
					"news": true,
					"prose": {"comp_id": "artifact_chronicle", "slots": {"actor_id": "p_1", "target_id": "p_2", "place_id": "l_1", "item": "Azure Jade Pendant (Lam Ngọc Bội)", "outcome": "looted"}},
				})
			3:
				s.db.log_event(yr, sn, "tick_duel_kill", "", ["p_1", "p_2"], ["l_1"], ["s_1"], {
					"news": true,
					"prose": {"comp_id": "tick_duel_kill", "slots": {"actor_id": "p_1", "target_id": "p_2", "place_id": "l_1", "realm_index": 3}},
				})
			4:
				s.db.log_event(yr, sn, "great_power_shift", "", [], ["l_2"], ["s_2"], {
					"news": true, "kind": "sect_demoted", "sect_id": "s_2",
					"prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_demoted", "sect_id": "s_2"}},
				})
			_:
				s.db.log_event(yr, sn, "coloc_duel", "", ["p_1", "p_2"], ["l_1"], ["s_1"], {
					"news": true, "lethal": true,
					"prose": {"comp_id": "coloc_duel", "slots": {"actor_id": "p_1", "target_id": "p_2", "place_id": "l_1", "outcome": "lethal", "realm_index": 3}},
				})

	var hl_en: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "sort": "importance", "loc": loc_en, "locale": "en"})
	var hl_vi: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "sort": "importance", "loc": loc_vi, "locale": "vi"})
	var en_items: Array = Array(hl_en.get("items", []))
	var vi_items: Array = Array(hl_vi.get("items", []))
	assert_eq(en_items.size(), 50, "expected 50 EN headlines (got %d)" % en_items.size())
	assert_eq(vi_items.size(), 50, "expected 50 VI headlines (got %d)" % vi_items.size())

	var vi_by_id: Dictionary = {}
	for v_it in vi_items:
		var vd: Dictionary = v_it as Dictionary
		vi_by_id[str(vd.get("id", vd.get("event_id", "")))] = vd

	var tid_mismatches: int = 0
	var coda_dir_err: int = 0
	var opener_scene_err: int = 0
	var micro_err: int = 0
	for e_it in en_items:
		var ed: Dictionary = e_it as Dictionary
		var eid: String = str(ed.get("id", ed.get("event_id", "")))
		var vd_pair: Dictionary = vi_by_id.get(eid, {}) as Dictionary
		assert_false(vd_pair.is_empty(), "VI headline matches EN eid %s" % eid)
		var en_tids: Dictionary = _Soak._extract_template_ids_from_item(ed, ed, loc_en, "en", s.db)
		var vi_tids: Dictionary = _Soak._extract_template_ids_from_item(vd_pair, ed, loc_vi, "vi", s.db)
		if not _Soak._template_ids_match(en_tids, vi_tids):
			tid_mismatches += 1
		var pr: Dictionary = (ed.get("data", {}) as Dictionary).get("prose", {}) as Dictionary if ed.get("data") is Dictionary and (ed["data"] as Dictionary).get("prose") is Dictionary else {}
		var cid: String = str(pr.get("comp_id", ""))
		var en_txt: String = str(ed.get("text", ""))
		var vi_txt: String = str(vd_pair.get("text", ""))
		if _Soak._audit_coda_direction(ed, cid, en_txt, vi_txt, en_tids) != "":
			coda_dir_err += 1
		if _Soak._audit_opener_scene(en_txt, vi_txt) != "":
			opener_scene_err += 1
		micro_err += _Soak._audit_en_micro_grammar(en_txt).size()

	assert_eq(tid_mismatches, 0, "50/50 EN<->VI template_ids parity mismatches == 0")
	assert_eq(coda_dir_err, 0, "0 coda direction / personal-mortality mismatches")
	assert_eq(opener_scene_err, 0, "0 harbor-opener vs interior-gate mismatches")
	assert_eq(micro_err, 0, "0 EN micro-grammar leaks across 50 headlines")


# ---------------------------------------------------------------------------
# 4. Corpus Recency Memory Test (`ProseComposer.new_dedupe_ctx`)
# ---------------------------------------------------------------------------


func test_c9_gate_4_corpus_recency_memory() -> void:
	var loc_en := _loc_en()
	var ctx_bio: Dictionary = _Prose.new_dedupe_ctx("biography")
	var seen_leads: Dictionary = {}
	var seen_cores: Dictionary = {}
	var seen_causes: Dictionary = {}
	var seen_codas: Dictionary = {}
	var seen_bodies: Dictionary = {}
	var prev_lead: String = ""
	var consecutive_same_lead: int = 0

	for i in 24:
		var sl := {
			"actor": "Hàn Lập",
			"target": "Lệ Phi Vũ",
			"sect": "Thiên Xu Tông",
			"place": "Thanh Hà Trấn",
			"realm_index": i % 5,
			"outcome": "lethal",
		}
		var res: Dictionary = _Prose.compose_debug_indices(loc_en, "coloc_duel", sl, "c9_recency_%02d" % i, "en", ctx_bio)
		var tids: Dictionary = res.get("template_ids", res) as Dictionary
		var op_idx: int = int(tids.get("opener_idx", -1))
		var fr_idx: int = int(tids.get("frame_bank_idx", -1))
		var core_idx: int = int(tids.get("core_idx", -1))
		var cause_idx: int = int(tids.get("cause_idx", -1))
		var coda_idx: int = int(tids.get("coda_idx", -1))
		var lead_k: String = ("op:%d" % op_idx) if op_idx >= 0 else (("fr:%d" % fr_idx) if fr_idx >= 0 else "")
		if lead_k != "":
			seen_leads[lead_k] = true
			if lead_k == prev_lead:
				consecutive_same_lead += 1
			prev_lead = lead_k
		if core_idx >= 0:
			seen_cores[core_idx] = true
		if cause_idx >= 0:
			seen_causes[cause_idx] = true
		if coda_idx >= 0:
			seen_codas[coda_idx] = true
		var b_cl: String = _Soak._extract_body_clause(str(res.get("text", "")))
		if b_cl.length() >= 24:
			seen_bodies[b_cl] = int(seen_bodies.get(b_cl, 0)) + 1

	# Cycle 10 (`Opus #3.2`): `with_place_caused`/`with_sect_caused` intentionally omit `{coda}` to cap
	# trailing clauses at <= 2. Exercise `{coda}` recency rotation directly on `base_caused` (no place/sect).
	var ctx_coda: Dictionary = _Prose.new_dedupe_ctx("biography")
	for j in 24:
		var sl_base := {
			"actor": "Hàn Lập",
			"target": "Lệ Phi Vũ",
			"realm_index": j % 5,
			"outcome": "lethal",
		}
		var res_b: Dictionary = _Prose.compose_debug_indices(loc_en, "coloc_duel", sl_base, "c10_coda_%02d" % j, "en", ctx_coda)
		var tids_b: Dictionary = res_b.get("template_ids", res_b) as Dictionary
		var cb_idx: int = int(tids_b.get("coda_idx", -1))
		if cb_idx >= 0:
			seen_codas[cb_idx] = true

	assert_eq(consecutive_same_lead, 0, "corpus recency prevents consecutive identical openers/frames")
	assert_true(seen_cores.size() >= 6, "corpus recency rotates across >= 6 distinct cores in 24 lines (got %d)" % seen_cores.size())
	assert_true(seen_causes.size() >= 6 or seen_codas.size() >= 6, "corpus recency rotates across >= 6 distinct causes/codas (causes=%d, codas=%d)" % [seen_causes.size(), seen_codas.size()])
	assert_true(seen_codas.size() >= 5, "corpus recency rotates across >= 5 distinct codas on base_caused (got %d)" % seen_codas.size())
	assert_true(seen_leads.size() >= 3 or seen_cores.size() >= 10, "corpus recency rotates lead openers/frames (%d leads, %d cores)" % [seen_leads.size(), seen_cores.size()])
	var max_body_rep: int = 0
	for bk in seen_bodies:
		max_body_rep = maxi(max_body_rep, int(seen_bodies[bk]))
	assert_true(max_body_rep <= 2, "corpus recency keeps body clause repeats <= 2 across 24 lines (got %d)" % max_body_rep)


# ---------------------------------------------------------------------------
# 5. Deuteranopia / Protanopia CB Contrast Test
# ---------------------------------------------------------------------------


func test_c9_gate_5_deuteranopia_protanopia_cb_contrast() -> void:
	var pal: Array[Color] = _MapView._SECT_REALM_CARTO_PALETTE_CB
	assert_true(pal.size() >= 9, "CB palette has >= 9 entries")
	var mv: MapView = auto_free(_MapView.new())
	mv._grid_size = Vector2i(64, 64)
	mv.set_accessibility(false, true)
	add_child(mv)
	mv.reset_sect_realm_colour_slots("cb_test")
	var places := {}
	var legend: Array = []
	for i in range(1, 10):
		var sid: String = "s%d" % i
		var pk: String = "great_power" if i <= 6 else "sect_seat"
		places["pl_%d" % i] = {
			"ref_id": sid, "pin_kind": pk, "score": float(100 - i),
			"tint": Color("#777777"), "label": sid,
			"tile": Vector2(8.0 + float((i - 1) % 3) * 20.0, 8.0 + float(int((i - 1) / 3)) * 18.0),
		}
		legend.append({"id": sid, "label": sid, "color": Color("#777777"), "cb_color": Color("#777777"), "pin_kind": pk})
	mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "cb_test", "places": places, "legend": legend})
	var cols: Dictionary = mv.get_sect_realm_colours()

	for mode in ["deutan", "protan"]:
		for row in 3:
			for col in 3:
				var sid_a: String = "s%d" % (row * 3 + col + 1)
				var ca: Color = _simulate_cvd(cols[sid_a] as Color, mode)
				if col + 1 < 3:
					var sid_r: String = "s%d" % (row * 3 + col + 2)
					var cr: Color = _simulate_cvd(cols[sid_r] as Color, mode)
					var de_r: float = _MapView.perceptual_delta_e(ca, cr)
					assert_true(de_r >= 22.0, "%s adjacent %s<->%s ΔE=%.1f >= 22.0" % [mode, sid_a, sid_r, de_r])
				if row + 1 < 3:
					var sid_d: String = "s%d" % ((row + 1) * 3 + col + 1)
					var cd: Color = _simulate_cvd(cols[sid_d] as Color, mode)
					var de_d: float = _MapView.perceptual_delta_e(ca, cd)
					assert_true(de_d >= 22.0, "%s adjacent %s<->%s ΔE=%.1f >= 22.0" % [mode, sid_a, sid_d, de_d])


# ---------------------------------------------------------------------------
# 6. Fixed Cross-Seed `s1..s9` Canonical Colours Test
# ---------------------------------------------------------------------------


func test_c9_gate_6_fixed_cross_seed_s1_s9_colours() -> void:
	var by_seed: Dictionary = {}
	for sd in ["11", "23", "71"]:
		var mv: MapView = auto_free(_MapView.new())
		mv._grid_size = Vector2i(64, 64)
		mv.set_accessibility(false, false)
		add_child(mv)
		mv.reset_sect_realm_colour_slots(sd)
		var places := {}
		var legend: Array = []
		for i in range(1, 10):
			var sid: String = "s%d" % i
			var pk: String = "great_power" if i <= 6 else "sect_seat"
			places["pl_%d" % i] = {
				"ref_id": sid, "pin_kind": pk, "score": float(100 - i),
				"tint": Color("#777777"), "label": sid,
				"tile": Vector2(8.0 + float((i - 1) % 3) * 20.0, 8.0 + float(int((i - 1) / 3)) * 18.0),
			}
			legend.append({"id": sid, "label": sid, "color": Color("#777777"), "cb_color": Color("#777777"), "pin_kind": pk})
		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": sd, "places": places, "legend": legend})
		var hex_map: Dictionary = {}
		var cols: Dictionary = mv.get_sect_realm_colours()
		for i in range(1, 10):
			var sid_k: String = "s%d" % i
			hex_map[sid_k] = (cols[sid_k] as Color).to_html(false).to_upper()
		by_seed[sd] = hex_map

	var ref_11: Dictionary = by_seed["11"] as Dictionary
	for sd_cmp in ["23", "71"]:
		var cmp_m: Dictionary = by_seed[sd_cmp] as Dictionary
		for i in range(1, 10):
			var sid_c: String = "s%d" % i
			assert_eq(str(cmp_m[sid_c]), str(ref_11[sid_c]), "sect %s RGB identical across seed 11 (%s) vs seed %s (%s)" % [sid_c, str(ref_11[sid_c]), sd_cmp, str(cmp_m[sid_c])])


# ---------------------------------------------------------------------------
# 7. God Mode Decree -> Rollback -> Replay Hash-Identity Integration Test
# ---------------------------------------------------------------------------


func test_c9_gate_7_god_rollback_replay_hash_identity() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	var boot: Dictionary = s.new_game(11, {}, null, "observer")
	assert_true(bool(boot.get("ok", false)), "observer boot ok")
	s.enable_sandbox_mode()
	for _w in 4:
		s.observer_step("1x", {"preset": "quiet"}, {})

	var cp_dir: String = "user://c9_gate_god_rb_test_%d" % OS.get_process_id()
	var store := SaveStore.new(cp_dir)
	var money := MoneyLedger.new(s.db, null)
	var places: Array = GameQuery.known_places(s)
	var place_id: String = str((places[0] as Dictionary).get("id", "")) if not places.is_empty() else ""
	var titans: Array = Array(GameQuery.find_characters(s, {"preset": "top_titans", "page": 0, "page_size": 3}).get("rows", []))
	var pid: String = str((titans[0] as Dictionary).get("id", "")) if not titans.is_empty() else ""
	var sect_cands: Array = GameQuery.god_mode_picker_candidates(s, "sect", "", 64)
	var shatter_sid: String = ""
	for i in range(sect_cands.size() - 1, -1, -1):
		var sc: Dictionary = sect_cands[i] as Dictionary
		var cand_id: String = str(sc.get("id", sc.get("sect_id", ""))).strip_edges()
		if cand_id != "" and bool(GodModeOps.preview(s, "shatter_sect", {"sect_id": cand_id, "confirmed": true}).get("ok", false)):
			shatter_sid = cand_id
			break

	var ops: Array[Dictionary] = [
		{"op": "set_storyteller_rules", "params": {"preset": "turbulent_jianghu"}},
		{"op": "grant_stones", "params": {"target_id": pid, "amount": 50000}},
		{"op": "drain_stones", "params": {"target_id": pid, "amount": 10000}},
		{"op": "drop_relic_lure", "params": {"place_id": place_id, "tier": 2, "element": "kim"}},
		{"op": "create_cultivator", "params": {"place_id": place_id, "realm_index": 2, "element": "hoa"}},
		{"op": "bless_bloodline", "params": {"person_id": pid, "kind": "blood"}},
	]
	if shatter_sid != "":
		ops.append({"op": "shatter_sect", "params": {"sect_id": shatter_sid, "confirmed": true}})

	var h_before: String = s.compute_state_hash()
	var cp_r: Dictionary = s.create_divine_checkpoint(cp_dir, "c9_batch", "batch", true)
	assert_true(bool(cp_r.get("ok", false)) and bool(cp_r.get("created", false)), "checkpoint created")

	for item in ops:
		var r: Dictionary = s.god_mode_op(str(item["op"]), item["params"] as Dictionary)
		assert_true(bool(r.get("ok", false)), "apply %s ok" % str(item["op"]))
	var h_after: String = _Soak._hash_without_checkpoint_meta(s)
	assert_true(h_after != h_before, "decrees changed state hash")
	assert_true(absf(float(money.season_check().get("gap", 0.0))) < 1e-6, "money_gap < 1e-6 after decrees")
	assert_eq(_Soak._check_orphaned_ripples(s), 0, "0 orphaned ripples after decrees")

	var rb_r: Dictionary = s.rollback_last_divine_checkpoint(cp_dir)
	assert_true(bool(rb_r.get("ok", false)), "rollback ok")
	var h_rollback: String = s.compute_state_hash()
	assert_eq(h_rollback, h_before, "hash_after_rollback == hash_before_decree")
	assert_eq(_Soak._check_orphaned_ripples(s), 0, "0 orphaned ripples after rollback")

	for item2 in ops:
		var r2: Dictionary = s.god_mode_op(str(item2["op"]), item2["params"] as Dictionary)
		assert_true(bool(r2.get("ok", false)), "replay %s ok" % str(item2["op"]))
	var h_replay: String = _Soak._hash_without_checkpoint_meta(s)
	assert_eq(h_replay, h_after, "hash_after_replay == hash_after_decree (excluding checkpoint wall-clock meta)")
	assert_true(absf(float(money.season_check().get("gap", 0.0))) < 1e-6, "money_gap < 1e-6 after replay")
	assert_eq(_Soak._check_orphaned_ripples(s), 0, "0 orphaned ripples after replay")

	for raw_cp in s.list_divine_checkpoints():
		if raw_cp is Dictionary:
			var sn: String = str((raw_cp as Dictionary).get("slot_name", (raw_cp as Dictionary).get("slot", ""))).strip_edges()
			if sn != "":
				store.delete(sn)


# ---------------------------------------------------------------------------
# 8. Widened EN Semicolon-Fragment Check (Cycle 10)
# ---------------------------------------------------------------------------


func test_c10_gate_8_widened_semicolon_fragment_check() -> void:
	var bad_cases: Array[String] = [
		"Hàn Lập departed the valley; guided by hard-earned instincts.",
		"She mourned his passing; tending the wounded through winter.",
		"He closed the gate; quietly turning away from old vows.",
		"A sect rose in exile; born of desperation.",
		"The elder stepped down; scarred by old vendettas.",
		"The duel ended at dusk; with no clear victor.",
		"Two rivals crossed blades; bound by bitter oaths.",
	]
	for bad_s in bad_cases:
		assert_true(_Soak._has_en_semicolon_participle(bad_s), "must flag semicolon fragment: %s" % bad_s)
		assert_false(_Soak._has_en_semicolon_fragment(bad_s).is_empty(), "fragment reason non-empty: %s" % bad_s)

	var good_cases: Array[String] = [
		"The war ended at dusk; the elders agreed to a truce.",
		"He laid down his sword; peace held for three winters.",
		"The hall fell silent; no one spoke.",
		"Their master passed in winter; his disciples scattered.",
		"A plain sentence without any semicolon.",
	]
	for good_s in good_cases:
		assert_false(_Soak._has_en_semicolon_participle(good_s), "must allow independent clause after semicolon: %s" % good_s)
		assert_eq(_Soak._has_en_semicolon_fragment(good_s), "", "no fragment reason for valid clause: %s" % good_s)


# ---------------------------------------------------------------------------
# 9. Prose Jargon, Double-Preposition, Bare-VI & Crawl EN Leak Checks (Cycle 10)
# ---------------------------------------------------------------------------


func test_c10_gate_9_prose_jargon_double_prep_and_bare_vi_leaks() -> void:
	var en_raw: String = FileAccess.get_file_as_string("res://assets/data/l10n/en/prose_composer.json")
	var vi_raw: String = FileAccess.get_file_as_string("res://assets/data/l10n/vi/prose_composer.json")
	assert_false(en_raw.is_empty(), "en prose_composer.json loaded")
	assert_false(vi_raw.is_empty(), "vi prose_composer.json loaded")

	for banned_en in [
		"Stage 4/4",
		"Signature Landmark Perk",
		"scorched scorings",
		"under open skies under the banner",
		"(đạo lữ)",
	]:
		assert_false(en_raw.contains(banned_en), "EN prose_composer.json must not contain '%s'" % banned_en)

	for banned_vi in [
		"Giai đoạn 4/4",
		"Đặc Hiệu Địa Tiêu",
		"dưới trời rộng dưới cờ hiệu",
		"Tinh ý đan sư",
	]:
		assert_false(vi_raw.contains(banned_vi), "VI prose_composer.json must not contain '%s'" % banned_vi)

	# Verify CrawlUi EN-locale Vietnamese realm/lineage detector catches all 7 forbidden tokens.
	for bad_vi_tok in ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần", "Nhất Mạch", "đạo lữ"]:
		assert_false(
			_CrawlUi.find_vi_token_in_en("Cultivator realm: %s" % bad_vi_tok).is_empty(),
			"find_vi_token_in_en must flag '%s'" % bad_vi_tok
		)
	for clean_en in [
		"Qi Refining",
		"Foundation Establishment",
		"Core Formation",
		"Nascent Soul",
		"Deity Transformation · Mid",
		"Đàm Tùng Lại Inheritance",
	]:
		assert_eq(_CrawlUi.find_vi_token_in_en(clean_en), "", "find_vi_token_in_en must allow '%s'" % clean_en)


# ---------------------------------------------------------------------------
# 10. p4-11b Stale Post-Rollback Warning Banner Cleared (Cycle 10)
# ---------------------------------------------------------------------------


func test_c10_gate_10_p4_11b_stale_warning_cleared_after_rollback() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	var boot: Dictionary = s.new_game(11, {}, null, "observer")
	assert_true(bool(boot.get("ok", false)), "observer boot ok")
	s.enable_sandbox_mode()

	var drawer: _GodModeDrawer = auto_free(_GodModeDrawer.new())
	add_child(drawer)
	drawer.setup(s, _loc_en())
	var fake_cp := {
		"slot": "divine_checkpoint_test_1",
		"year": 1201,
		"season": 0,
		"unix": int(Time.get_unix_time_from_system()),
		"reason": "drop_relic_lure",
		"decree_label": "Drop Relic Lure",
	}
	drawer.set_checkpoints([fake_cp])
	drawer.set_checkpoint_cooldown_warning(
		"Rollback will also undo the previous decree.",
		fake_cp,
		120,
		{"will_also_undo_decree": "Drop Relic Lure", "earliest_undone_year": 1201, "earliest_undone_season": 0}
	)
	var warn_banner: Control = drawer.find_child("CheckpointCooldownWarnBanner", true, false) as Control
	assert_true(warn_banner != null, "CheckpointCooldownWarnBanner exists")
	assert_true(warn_banner.visible, "warning banner visible when checkpoint & cooldown warning are active")

	# Clearing checkpoints (post-rollback with 0 remaining checkpoints) must hide stale warning banner.
	drawer.set_checkpoints([])
	assert_false(warn_banner.visible, "stale warning banner hidden after checkpoints cleared post-rollback")
	drawer.clear_checkpoint_cooldown_warning()
	assert_false(warn_banner.visible, "warning banner remains hidden after explicit clear")
	var rb_btn: Button = drawer.get_rollback_button()
	assert_true(rb_btn != null and rb_btn.disabled, "rollback button disabled with 0 checkpoints")


# ---------------------------------------------------------------------------
# 11. EN God Mode Zero VI Realm/Lineage Tokens (Cycle 10)
# ---------------------------------------------------------------------------


func test_c10_gate_11_en_god_mode_zero_vi_realm_lineage_tokens() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	var boot: Dictionary = s.new_game(23, {}, null, "observer")
	assert_true(bool(boot.get("ok", false)), "observer boot ok")
	s.enable_sandbox_mode()

	var titans: Array = Array(GameQuery.find_characters(s, {"preset": "top_titans", "living_only": true, "page": 0, "page_size": 3}).get("rows", []))
	var inc_pid: String = str((titans[0] as Dictionary).get("id", "")) if not titans.is_empty() else ""
	if inc_pid != "":
		s.god_mode_op("bless_bloodline", {"person_id": inc_pid, "kind": "su_mon"})

	var drawer: _GodModeDrawer = auto_free(_GodModeDrawer.new())
	add_child(drawer)
	drawer.setup(s, _loc_en())
	if inc_pid != "" and drawer.has_method(&"set_target"):
		drawer.call(&"set_target", "npc", inc_pid)

	var hits: Array[String] = []
	for tab_id in ["rules_forge", "incarnate"]:
		drawer.select_tab(tab_id)
		if tab_id == "rules_forge":
			for fk in ["rf_storyteller", "rf_create_cultivator", "rf_drop_relic", "rf_found_sect", "rf_bless_bloodline", "rf_shatter_sect"]:
				drawer._fold_states[fk] = false
			drawer.refresh_from_session(s)
			drawer._rebuild_active_tab()
		for nd in drawer.find_children("*", "Control", true, false):
			var c: Control = nd as Control
			if c == null or not c.visible:
				continue
			if c is Label:
				var h1: String = _CrawlUi.find_vi_token_in_en((c as Label).text)
				if h1 != "":
					hits.append("%s/%s=%s (%s)" % [tab_id, c.name, h1, (c as Label).text])
			elif c is Button:
				var h2: String = _CrawlUi.find_vi_token_in_en((c as Button).text)
				if h2 != "":
					hits.append("%s/%s=%s (%s)" % [tab_id, c.name, h2, (c as Button).text])
			elif c is OptionButton:
				var ob: OptionButton = c as OptionButton
				for oi in ob.item_count:
					var ot: String = ob.get_item_text(oi)
					var h3: String = _CrawlUi.find_vi_token_in_en(ot)
					if h3 != "":
						hits.append("%s/%s[%d]=%s (%s)" % [tab_id, ob.name, oi, h3, ot])
			elif c is RichTextLabel:
				var rt: String = (c as RichTextLabel).get_parsed_text()
				var h4: String = _CrawlUi.find_vi_token_in_en(rt)
				if h4 != "":
					hits.append("%s/%s=%s (%s)" % [tab_id, c.name, h4, rt.left(80)])
	assert_eq(hits.size(), 0, "EN God Mode tabs must have 0 VI realm/lineage tokens: %s" % str(hits))
