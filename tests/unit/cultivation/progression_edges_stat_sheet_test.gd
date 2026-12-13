extends DaoTestSuite
## Unit tests for Milestone 2 Progression Edges Story 002 (`m2-pe-002`):
## - AC-1: Persisted `Character.has_edge`, unified `StatSheet.build()` Phase 2 protagonist injection
##   (parity with `GameSession.sheet()`, zero double injection, `r = 4` / `r = -1` / `has_edge = false`
##   guards, pre-Phase-B1 save fallback, and immediate `has_edge = true` after `succeed_heir` / `succeed_rebirth`).
## - AC-2: Itemized `KIND_PERK` Breakdown lines in `CultivationRules.breakthrough_chance()`
##   (Formula F2 Gate 0 `0.4525` & Gate 2 `0.1384`, outside `q_extras_ceiling_pp`, bare attempt skip,
##   3 distinct lines for stacked heir perks + protagonist bonus).
## - AC-3: Retired `Talismans.apply_for_check(..., "breakthrough", ...)` (`[]`, 0 mods), `p_keep`
##   `player.talisman_used = true` lock blocking a second talisman in the same realm, bare/opt-out
##   no-op, and `co_duyen_used` deep-copy isolation in `GameSession.to_dict()`.
## - AC-4: Exact perk curves (`to_truyen_linh_dien` `+1` uncapped `field_plots` & `10*ln(5)=16.094`
##   `herb_growth_pct`, `dan_tam` `1.15` alchemy fail divider & `1.25` consumable pill potency without
##   altering breakthrough pill odds, `tho_nguyen` `1.20x` lifespan, and `bat_diet_dao_tam` externalized
##   `safe_failure_tam_ma_mult` at `0.5` / `0.25` / `0.0` plus Qi Deviation death at `tam_ma >= 90`).
##
## Spec: design/gdd/progression-edges.md (#11 Rules 3, 5, 8; F1-F2; PE-B06; AC-PE-09, AC-PE-11, AC-PE-17).


static var _cached_snap_on: Dictionary = {}
static var _cached_snap_off: Dictionary = {}


func _session(edge: bool = true, perk: String = "", mode: String = "one_life", fresh: bool = false) -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.tribulation_enabled = false
	var cache_on: bool = edge and (perk == "" or perk == "dao_cot")
	var cache_off: bool = not edge and perk == ""
	if not fresh and cache_on and not _cached_snap_on.is_empty():
		s.load_dict(_cached_snap_on)
		s.playthrough_mode = mode
		s.tribulation_enabled = false
		s.pending_event = {}
		s.pending_meta = {}
		return s
	if not fresh and cache_off and not _cached_snap_off.is_empty():
		s.load_dict(_cached_snap_off)
		s.playthrough_mode = mode
		s.tribulation_enabled = false
		s.pending_event = {}
		s.pending_meta = {}
		return s
	var spec := {
		"mode": "custom",
		"name": "Lâm Đạo Hữu",
		"gender": "male",
		"origin": "tan_tu",
		"thien_phu": {"ngo_tinh": 50, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50},
		"purities": {"hoa": 60, "moc": 50, "tho": 40},
		"variants": [],
		"edge": edge,
		"playthrough_mode": KarmicRules.MODE_ONE_LIFE if (cache_on or cache_off) else mode,
		"tribulation_enabled": false,
	}
	if cache_on:
		spec["perk"] = "dao_cot"
	elif perk != "":
		spec["perk"] = perk
	s.new_game(4242, spec)
	s.tribulation_enabled = false
	s.pending_event = {}
	s.pending_meta = {}
	if cache_on:
		_cached_snap_on = s.to_dict()
		s.playthrough_mode = mode
	elif cache_off:
		_cached_snap_off = s.to_dict()
		s.playthrough_mode = mode
	return s


func _to_bottleneck(s: GameSession, realm_idx: int = 0) -> void:
	var c: Character = s.player
	c.realm_index = realm_idx
	c.level = Ladder.band(s.gd, realm_idx)[1]
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = Ladder.bar_cost(s.gd, realm_idx)
	c.tam_ma = 0.0
	c.talisman_used = false
	c.bare_attempts = 0
	c.failed_pills = 0
	c.attempt_log = []


func _talisman_qty(s: GameSession, tpl: String) -> int:
	return Talismans.owned_talisman_qty(s.db, s.player.id, tpl)


func _gd_with_safe_failure_mult(mult: float) -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var edges: Dictionary = base.file("character_edges").duplicate(true)
	edges["player"]["safe_failure_tam_ma_mult"] = mult
	files_copy["character_edges"] = edges
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


func _step_by_label(steps: Array, label: String) -> Dictionary:
	for st in steps:
		if str(st.get("label", "")) == label:
			return st
	return {}


func _lc(elems: Dictionary) -> LinhCan:
	return LinhCan.from_dict({"elements": elems, "variants": {}})


# ==============================================================================
# AC-1: Persisted Character.has_edge, Unified StatSheet.build(), & Succession
# ==============================================================================

func test_ac1_has_edge_unified_stat_sheet_guards_and_save_fallback() -> void:
	var s := _session(true, "dao_cot")
	assert_true(s.player.has_edge, "edge-on new_game sets player.has_edge = true")

	var direct: StatSheet = StatSheet.build(s.player, s.gd, s.db, s.tree)
	var via_session: StatSheet = s.sheet()
	assert_near(direct.perk_breakthrough(), 30.0, 1e-6, "direct StatSheet.build emits +12 dao_cot + +18 protagonist")
	assert_near(via_session.perk_breakthrough(), 30.0, 1e-6, "GameSession.sheet matches direct build with zero duplicate injection")

	# Optional edge_override parameter works explicitly in both directions.
	var ov_off: StatSheet = StatSheet.build(s.player, s.gd, s.db, s.tree, false)
	assert_near(ov_off.perk_breakthrough(), 12.0, 1e-6, "edge_override=false suppresses protagonist bonus only")

	# Plain character (has_edge == false) receives 0 protagonist bonus.
	var plain := _session(false)
	assert_false(plain.player.has_edge, "edge-off new_game sets player.has_edge = false")
	assert_near(StatSheet.build(plain.player, plain.gd, plain.db, plain.tree).perk_breakthrough(), 0.0, 1e-6, "has_edge=false adds 0 protagonist bonus")
	var ov_on: StatSheet = StatSheet.build(plain.player, plain.gd, plain.db, plain.tree, true)
	assert_near(ov_on.perk_breakthrough(), 18.0, 1e-6, "edge_override=true injects Gate 0 protagonist bonus")

	# Bounds guards: r == 4 (Deity Transformation) and r == -1 (negative index never wraps to by_gate[-1] == 4).
	var dt := Character.new()
	dt.has_edge = true
	dt.realm_index = 4
	dt.linh_can = _lc({"hoa": 60.0})
	var sh_dt: StatSheet = StatSheet.build(dt, s.gd, null, null)
	assert_near(sh_dt.perk_breakthrough(), 0.0, 1e-6, "r == 4 adds 0 protagonist bonus")

	var neg := Character.new()
	neg.has_edge = true
	neg.realm_index = -1
	neg.linh_can = _lc({"hoa": 60.0})
	var sh_neg: StatSheet = StatSheet.build(neg, s.gd, null, null)
	assert_near(sh_neg.perk_breakthrough(), 0.0, 1e-6, "r == -1 never wraps to by_gate[-1] (+4 pp)")

	# Character.to_dict / from_dict round-trip and validation.
	var rec: Dictionary = s.player.to_dict()
	assert_true(rec.has("has_edge") and bool(rec["has_edge"]), "Character.to_dict persists has_edge=true")
	assert_true(Character.from_dict(rec).has_edge, "Character.from_dict restores has_edge=true")
	var bad_rec: Dictionary = rec.duplicate(true)
	bad_rec["has_edge"] = "yes"
	assert_true(Character.validate_dict(bad_rec) != "", "Character.validate_dict rejects non-bool has_edge")

	# Save/load round-trip preserves has_edge, AND pre-Phase-B1 saves lacking player.has_edge fall back to session.edge.
	var snap: Dictionary = s.to_dict()
	var loaded := GameSession.new(s.gd, LlmService.new(s.gd), TestFixtures.tree())
	loaded.ratings_background = false
	var lr: Dictionary = loaded.load_dict(snap)
	assert_true(bool(lr.ok), "round-trip load succeeds")
	assert_true(loaded.player.has_edge, "round-trip preserves player.has_edge=true")
	assert_near(StatSheet.build(loaded.player, loaded.gd, loaded.db, loaded.tree).perk_breakthrough(), 30.0, 1e-6, "loaded protagonist keeps exact perk_breakthrough")

	var legacy_on: Dictionary = snap
	var pid: String = str(legacy_on["player_id"])
	(legacy_on["db"]["tables"]["people"][pid] as Dictionary).erase("has_edge")
	var loaded_legacy_on := GameSession.new(s.gd, LlmService.new(s.gd), TestFixtures.tree())
	loaded_legacy_on.ratings_background = false
	assert_true(bool(loaded_legacy_on.load_dict(legacy_on).ok), "pre-Phase-B1 edge=true save loads")
	assert_true(loaded_legacy_on.player.has_edge, "pre-Phase-B1 save fallback sets player.has_edge = session.edge (true)")
	assert_near(StatSheet.build(loaded_legacy_on.player, loaded_legacy_on.gd, loaded_legacy_on.db, loaded_legacy_on.tree).perk_breakthrough(), 30.0, 1e-6, "fallback protagonist emits Gate 0 bonus")

	var legacy_off: Dictionary = plain.to_dict()
	var pid_off: String = str(legacy_off["player_id"])
	(legacy_off["db"]["tables"]["people"][pid_off] as Dictionary).erase("has_edge")
	var loaded_legacy_off := GameSession.new(plain.gd, LlmService.new(plain.gd), TestFixtures.tree())
	loaded_legacy_off.ratings_background = false
	assert_true(bool(loaded_legacy_off.load_dict(legacy_off).ok), "pre-Phase-B1 edge=false save loads")
	assert_false(loaded_legacy_off.player.has_edge, "pre-Phase-B1 edge=false fallback keeps player.has_edge = false")


func test_ac1_succeed_heir_and_succeed_rebirth_set_has_edge_immediately() -> void:
	var s := _session(true, "dao_cot", KarmicRules.MODE_CONTINUE)
	s.karma = 10

	# Create an eligible Qi Refining disciple heir (starts as an NPC with has_edge == false).
	var heir_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"stage": 0,
		"age": 20.0,
		"location_id": s.player.location_id,
	})
	var hrec: Dictionary = s.db.get_record("people", heir_id)
	hrec["master_id"] = s.player.id
	hrec["perks"] = []
	hrec["has_edge"] = false
	s.db.put("people", hrec)
	assert_false(Character.from_dict(s.db.get_record("people", heir_id)).has_edge, "NPC heir starts with has_edge == false")

	# End first life and continue as heir.
	s._end_life("Old age")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "Continue mode enters succession")
	var hr: Dictionary = s.succeed_heir(heir_id, {"mode": "custom", "perk": "tho_nguyen"})
	assert_true(bool(hr.ok), "succeed_heir succeeds: %s" % str(hr))
	assert_true(s.player.has_edge, "succeed_heir sets player.has_edge = true immediately")
	var heir_sh: StatSheet = StatSheet.build(s.player, s.gd, s.db, s.tree)
	var by_gate: Array = ProgressionEdges.config(s.gd).player.breakthrough_bonus_by_gate
	var expected_gate_pp: float = float(by_gate[s.player.realm_index])
	var heir_protag_src: Array = heir_sh.sources("breakthrough_chance").filter(func(m): return str(m.source) == "Thiên mệnh: nhân vật chính")
	assert_eq(heir_protag_src.size(), 1, "direct StatSheet.build emits exactly one protagonist line for heir")
	assert_near(float(heir_protag_src[0].value), expected_gate_pp, 1e-6, "heir active gate bonus matches by_gate[r]")
	assert_near(heir_sh.perk_breakthrough(), s.sheet().perk_breakthrough(), 1e-6, "heir direct StatSheet.build matches GameSession.sheet()")
	assert_true(bool(s.db.get_record("people", s.player.id).get("has_edge", false)), "WorldDB player record persists has_edge = true")

	# End heir's life and continue via rebirth.
	s.karma = 10
	s._end_life("Old age")
	var rr: Dictionary = s.succeed_rebirth({"name": "Tái Sinh Nhân", "origin": "tan_tu", "mode": "custom", "perk": "tho_nguyen"})
	assert_true(bool(rr.ok), "succeed_rebirth succeeds: %s" % str(rr))
	assert_true(s.player.has_edge, "succeed_rebirth sets player.has_edge = true immediately")
	var rb_sh: StatSheet = StatSheet.build(s.player, s.gd, s.db, s.tree)
	var rb_protag_src: Array = rb_sh.sources("breakthrough_chance").filter(func(m): return str(m.source) == "Thiên mệnh: nhân vật chính")
	assert_eq(rb_protag_src.size(), 1, "direct StatSheet.build emits exactly one protagonist line for reborn")
	assert_near(float(rb_protag_src[0].value), float(by_gate[0]), 1e-6, "reborn active Gate 0 bonus matches by_gate[0]")
	assert_near(rb_sh.perk_breakthrough(), s.sheet().perk_breakthrough(), 1e-6, "reborn direct StatSheet.build matches GameSession.sheet()")


# ==============================================================================
# AC-2: Itemized KIND_PERK Breakdown Lines in CultivationRules.breakthrough_chance
# ==============================================================================

func test_ac2_itemized_kind_perk_breakdown_formula_f2_and_bare_skip() -> void:
	var gd := game_data()

	# Gate 0 (QR -> FE): pill_chance=0.04, extras=0.0625 (ngo=80 -> 0.04, dao=90 -> 0.0225),
	# dao_cot=+0.12, protag(0)=+0.18, talisman=+0.05, gate_factor=1.0 => 0.4525.
	var c0 := Character.new()
	c0.realm_index = 0
	c0.has_edge = true
	c0.linh_can = _lc({"hoa": 60.0})
	c0.thien_phu = {"ngo_tinh": 80, "dao_tam": 90, "can_cot": 50, "than_hon": 50, "khi_van": 50, "mi_luc": 50}
	ProgressionEdges.apply_birth(c0, gd, "dao_cot")
	var sh0: StatSheet = StatSheet.build(c0, gd, null, null)

	var b0: Breakdown = CultivationRules.breakthrough_chance(c0, gd, sh0, 0, true)
	var eff0_pp: float = CultivationRules.soft_knee_extras_pp(6.25, 10.0)
	assert_near(b0.total, 0.04 + eff0_pp / 100.0 + 0.12 + 0.18 + 0.05, 1e-6, "Formula F2 Gate 0 total with soft-knee extras")
	var steps0: Array = b0.to_dict().steps
	var st_perk0: Dictionary = _step_by_label(steps0, "Thiên mệnh: Đạo Cốt Thiên Sinh")
	var st_protag0: Dictionary = _step_by_label(steps0, "Thiên mệnh: nhân vật chính")
	var st_collapsed0: Dictionary = _step_by_label(steps0, "Thiên mệnh")
	assert_false(st_perk0.is_empty(), "Gate 0 emits separate dao_cot KIND_PERK line")
	assert_near(float(st_perk0.value), 0.12, 1e-6, "dao_cot step value == +0.12")
	assert_false(st_protag0.is_empty(), "Gate 0 emits separate protagonist KIND_PERK line")
	assert_near(float(st_protag0.value), 0.18, 1e-6, "protagonist Gate 0 step value == +0.18")
	assert_true(st_collapsed0.is_empty(), "no collapsed generic 'Thiên mệnh' line")

	# Verify both KIND_PERK lines sit outside q_extras soft-knee curve (push extras well past 10pp).
	var sh0_cap: StatSheet = StatSheet.build(c0, gd, null, null)
	sh0_cap.add_mod("test: event bonus", "breakthrough_chance", 25.0)   # pushes extras well above 0.10 ceiling
	var b0_cap: Breakdown = CultivationRules.breakthrough_chance(c0, gd, sh0_cap, 0, true)
	var eff0_cap_pp: float = CultivationRules.soft_knee_extras_pp(31.25, 10.0)
	# 0.04 pill + soft_knee(31.25pp) + 0.12 dao_cot + 0.18 protag + 0.05 talisman
	assert_near(b0_cap.total, 0.04 + eff0_cap_pp / 100.0 + 0.12 + 0.18 + 0.05, 1e-6, "both KIND_PERK lines remain outside q_extras soft-knee curve")

	# Gate 2 (CF -> NS): pill_chance=0.02, extras=0.0625 => base+extras=0.0825,
	# dao_cot=+0.12, protag(2)=+0.18, talisman=+0.05, gate_factor=0.32 => 0.4325 * 0.32 = 0.1384.
	var c2 := Character.new()
	c2.realm_index = 2
	c2.has_edge = true
	c2.linh_can = _lc({"hoa": 60.0})
	c2.thien_phu = {"ngo_tinh": 80, "dao_tam": 90, "can_cot": 50, "than_hon": 50, "khi_van": 50, "mi_luc": 50}
	ProgressionEdges.apply_birth(c2, gd, "dao_cot")
	var sh2: StatSheet = StatSheet.build(c2, gd, null, null)

	var b2: Breakdown = CultivationRules.breakthrough_chance(c2, gd, sh2, 0, true)
	assert_near(b2.total, (0.02 + eff0_pp / 100.0 + 0.12 + 0.18 + 0.05) * 0.32, 1e-6, "Formula F2 Gate 2 total with soft-knee extras")
	var steps2: Array = b2.to_dict().steps
	assert_near(float(_step_by_label(steps2, "Thiên mệnh: Đạo Cốt Thiên Sinh").get("value", 0.0)), 0.12, 1e-6, "Gate 2 dao_cot == +0.12")
	assert_near(float(_step_by_label(steps2, "Thiên mệnh: nhân vật chính").get("value", 0.0)), 0.18, 1e-6, "Gate 2 protagonist == +0.18")

	# Bare attempt (pill_rank < 0): skips all KIND_PERK lines and Phá Cảnh Phù cleanly.
	var bare: Breakdown = CultivationRules.breakthrough_chance(c0, gd, sh0, -1, true)
	var bare_steps: Array = bare.to_dict().steps
	assert_true(_step_by_label(bare_steps, "Thiên mệnh: Đạo Cốt Thiên Sinh").is_empty(), "bare attempt skips dao_cot line")
	assert_true(_step_by_label(bare_steps, "Thiên mệnh: nhân vật chính").is_empty(), "bare attempt skips protagonist line")
	assert_true(_step_by_label(bare_steps, "Phá Cảnh Phù").is_empty(), "bare attempt skips Phá Cảnh Phù line")


func test_ac2_stacked_heir_perks_emit_three_distinct_kind_perk_lines() -> void:
	var gd := game_data()
	var c := Character.new()
	c.realm_index = 0
	c.has_edge = true
	c.linh_can = _lc({"hoa": 60.0})
	c.thien_phu = {"ngo_tinh": 50, "dao_tam": 50, "can_cot": 50, "than_hon": 50, "khi_van": 50, "mi_luc": 50}
	ProgressionEdges.apply_birth(c, gd, "dao_cot")
	ProgressionEdges.apply_birth(c, gd, "co_ngoc_tan_hon")
	var sh: StatSheet = StatSheet.build(c, gd, null, null)
	assert_near(sh.perk_breakthrough(), 36.0, 1e-6, "dao_cot (+12) + co_ngoc_tan_hon (+6) + protagonist (+18) == 36.0")

	var b: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, 0, false)
	var steps: Array = b.to_dict().steps
	assert_near(float(_step_by_label(steps, "Thiên mệnh: Đạo Cốt Thiên Sinh").get("value", 0.0)), 0.12, 1e-6, "line 1: Đạo Cốt Thiên Sinh (+0.12)")
	assert_near(float(_step_by_label(steps, "Thiên mệnh: Cổ Ngọc Tàn Hồn").get("value", 0.0)), 0.06, 1e-6, "line 2: Cổ Ngọc Tàn Hồn (+0.06)")
	assert_near(float(_step_by_label(steps, "Thiên mệnh: nhân vật chính").get("value", 0.0)), 0.18, 1e-6, "line 3: nhân vật chính (+0.18)")


# ==============================================================================
# AC-3: Retired apply_for_check("breakthrough"), p_keep Lock, & co_duyen_used Copy
# ==============================================================================

func test_ac3_apply_for_check_breakthrough_retired_and_zero_mods() -> void:
	var s := _session(true)
	var qty_before: int = _talisman_qty(s, "pha_canh")
	assert_true(qty_before > 0, "protagonist starts with pha_canh")
	var sh: StatSheet = s.sheet()
	var bt_sources_before: int = sh.sources("breakthrough_chance").size()
	var rng_state_before: int = s.rng.state

	var applied: Array = Talismans.apply_for_check(s.player, s.gd, s.db, sh, "breakthrough", false, true, s.rng)
	assert_eq(applied, [], "apply_for_check('breakthrough') returns []")
	assert_near(sh.other_breakthrough(), 0.0, 1e-6, "0 modifiers injected into other_breakthrough()")
	assert_eq(sh.sources("breakthrough_chance").size(), bt_sources_before, "0 modifiers added to StatSheet")
	assert_eq(_talisman_qty(s, "pha_canh"), qty_before, "pha_canh inventory untouched")
	assert_eq(s.rng.state, rng_state_before, "0 RNG draws")


func test_ac3_p_keep_sets_talisman_used_lock_and_bare_or_opt_off_noop() -> void:
	# Edge cases first: bare attempt and use_talisman = false leave pha_canh qty and talisman_used untouched.
	var s_edge := _session(false)
	_to_bottleneck(s_edge, 0)
	var pc_item: Dictionary = s_edge.items.talisman("pha_canh", 2)
	pc_item["owner_id"] = s_edge.player.id
	s_edge.db.add("items", pc_item)
	# Bare attempt (no pill held) with use_talisman = true: leaves pha_canh and talisman_used untouched.
	s_edge.rng.seed = 9001
	var bare_r: Dictionary = s_edge.breakthrough(true, true)
	assert_true(bool(bare_r.ok), "bare attempt runs")
	assert_eq(_talisman_qty(s_edge, "pha_canh"), 2, "bare attempt never consumes pha_canh")
	assert_false(s_edge.player.talisman_used, "bare attempt leaves talisman_used == false")

	# Pill attempt with use_talisman = false: leaves pha_canh and talisman_used untouched.
	s_edge.pending_event = {}
	s_edge.pending_meta = {}
	s_edge.pending_mercy = {}
	_to_bottleneck(s_edge, 0)
	s_edge.alchemy.add_pills(s_edge.player, "truc_co_dan", 0, 1)
	s_edge.rng.seed = 9002
	var opt_off_r: Dictionary = s_edge.breakthrough(false, false)
	assert_true(bool(opt_off_r.ok), "opt-off pill attempt runs: %s" % str(opt_off_r))
	assert_eq(_talisman_qty(s_edge, "pha_canh"), 2, "use_talisman=false never consumes pha_canh")
	assert_false(s_edge.player.talisman_used, "use_talisman=false leaves talisman_used == false")

	# Kept-talisman pill attempt: high talisman_keep_pct + fixed seed where roll_keep==true AND attempt fails.
	var s := _session(false)
	_to_bottleneck(s, 0)
	var pc2: Dictionary = s.items.talisman("pha_canh", 2)
	pc2["owner_id"] = s.player.id
	s.db.add("items", pc2)
	s.alchemy.add_pills(s.player, "truc_co_dan", 0, 2)
	# Buff talisman_keep_pct to 9900 (p_keep = 9900/10000 = 0.99) and push breakthrough_chance to floor (0.01).
	s.player.interaction_buffs = [
		{"source": "test_keep", "stat": "talisman_keep_pct", "value": 9900.0, "expires_season": s.season_index() + 10},
		{"source": "test_fail", "stat": "breakthrough_chance", "value": -500.0, "expires_season": s.season_index() + 10},
	]
	# Find a deterministic seed where 1st draw < 0.99 (keep) and 2nd draw >= 0.01 (fail breakthrough).
	var chosen_seed: int = -1
	for cand in range(1, 200):
		var probe := RandomNumberGenerator.new()
		probe.seed = cand
		if probe.randf() < 0.99 and probe.randf() >= 0.01:
			chosen_seed = cand
			break
	assert_true(chosen_seed > 0, "deterministic keep+fail seed found")
	s.rng.seed = chosen_seed

	var r1: Dictionary = s.breakthrough(false, true)
	assert_true(bool(r1.ok), "kept-talisman pill attempt executes: %s" % str(r1))
	assert_eq(s.player.realm_index, 0, "attempt failed so player stays in realm 0")
	assert_eq(_talisman_qty(s, "pha_canh"), 2, "p_keep preserves pha_canh inventory quantity")
	assert_true(s.player.talisman_used, "p_keep STILL sets player.talisman_used = true")
	assert_false(s.talisman_available(), "talisman_available() is false for remainder of realm 0")

	# Second pill attempt in the same realm 0 must NOT apply Phá Cảnh Phù.
	s.pending_event = {}
	s.pending_meta = {}
	s.pending_mercy = {}
	_to_bottleneck(s, 0)
	s.player.talisman_used = true   # preserve lock after _to_bottleneck helper reset
	var pv2: Dictionary = s.breakthrough_preview()
	assert_false(bool(pv2.use_pha_canh), "second attempt preview blocks Phá Cảnh Phù")
	assert_near(float(pv2.talisman_tau), 0.0, 1e-6, "second attempt talisman_tau == 0.0")
	var r2: Dictionary = s.breakthrough(false, true)
	assert_true(bool(r2.ok), "second pill attempt executes without talisman: %s" % str(r2))
	assert_eq(_talisman_qty(s, "pha_canh"), 2, "second attempt consumes 0 pha_canh")
	var joined_lines: String = "\n".join(PackedStringArray(r2.lines))
	assert_false(joined_lines.contains("Phá Cảnh Phù"), "second attempt Breakdown omits Phá Cảnh Phù")


func test_ac3_co_duyen_used_deep_copy_isolation() -> void:
	var s := _session(true)
	s.co_duyen_used = {0: 1}
	var snap: Dictionary = s.to_dict()
	s.co_duyen_used[0] = 99
	s.co_duyen_used[1] = 2
	assert_eq(int(snap.co_duyen_used[0]), 1, "mutating session.co_duyen_used[0] leaves snap.co_duyen_used[0] untouched")
	assert_false(snap.co_duyen_used.has(1), "mutating session.co_duyen_used leaves snap keys untouched")


# ==============================================================================
# AC-4: Exact Perk Curves & Externalized safe_failure_tam_ma_mult
# ==============================================================================

func test_ac4_to_truyen_linh_dien_field_plots_and_herb_growth_curve() -> void:
	var gd := game_data()
	var plain := Character.new()
	plain.linh_can = _lc({"tho": 50.0, "moc": 50.0})
	var sh_plain: StatSheet = StatSheet.build(plain, gd, null, null)

	var farmer := Character.new()
	farmer.linh_can = _lc({"tho": 50.0, "moc": 50.0})
	ProgressionEdges.apply_birth(farmer, gd, "to_truyen_linh_dien")
	var sh_farmer: StatSheet = StatSheet.build(farmer, gd, null, null)

	# +1 uncapped integer field_plots stacking with base 3 + Earth purity + extra Cave Abode field works.
	var base_plots: float = CharacterRules.field_plots(plain, gd, sh_plain).total
	var perk_plots: float = CharacterRules.field_plots(farmer, gd, sh_farmer).total
	assert_near(perk_plots - base_plots, 1.0, 1e-6, "to_truyen_linh_dien grants +1 integer field_plots")

	sh_plain.add_mod("Cave Abode: field works", "field_plots", 10.0)
	sh_farmer.add_mod("Cave Abode: field works", "field_plots", 10.0)
	assert_near(
		CharacterRules.field_plots(farmer, gd, sh_farmer).total - CharacterRules.field_plots(plain, gd, sh_plain).total,
		1.0,
		1e-6,
		"field_plots +1 stacks uncapped on top of Cave Abode works"
	)

	# +40 raw herb_growth_pct curves via k=10 to 10 * ln(1 + 40/10) = 10 * ln(5) = 16.094379...
	assert_near(sh_farmer.total("herb_growth_pct"), 10.0 * log(5.0), 0.01, "herb_growth_pct +40 curves to 10*ln(5) ~= 16.094")


func test_ac4_dan_tam_alchemy_divider_pill_potency_and_breakthrough_pill_untouched() -> void:
	var s_plain := _session(false)
	var s_dan := _session(false)
	ProgressionEdges.apply_birth(s_dan.player, s_dan.gd, "dan_tam")
	s_dan.sync_player()

	var sh_plain: StatSheet = StatSheet.build(s_plain.player, s_plain.gd, s_plain.db, s_plain.tree)
	var sh_dan: StatSheet = StatSheet.build(s_dan.player, s_dan.gd, s_dan.db, s_dan.tree)

	# 1. Alchemy failure divider D = 1 + 15/100 = 1.15.
	var recipe: Dictionary = s_plain.gd.recipe("truc_co_dan")
	var fail_plain: float = 100.0 - s_plain.alchemy.success_chance(s_plain.player, sh_plain, recipe).total
	var fail_dan: float = 100.0 - s_dan.alchemy.success_chance(s_dan.player, sh_dan, recipe).total
	assert_true(fail_plain > 10.0 and fail_plain < 90.0, "recipe failure sits inside unclamped range")
	assert_near(fail_dan, fail_plain / 1.15, 1e-4, "dan_tam divides raw alchemy failure by 1.15")

	# 2. PillEffects.consume() potency multiplied by 1.25 on consumable pill.
	var pid_plain: String = s_plain.alchemy.add_pills(s_plain.player, "tu_khi_dan", 0, 1)
	var pid_dan: String = s_dan.alchemy.add_pills(s_dan.player, "tu_khi_dan", 0, 1)
	var c_plain: Dictionary = PillEffects.consume(s_plain.player, s_plain.gd, s_plain.db, sh_plain, pid_plain)
	var c_dan: Dictionary = PillEffects.consume(s_dan.player, s_dan.gd, s_dan.db, sh_dan, pid_dan)
	assert_true(bool(c_plain.ok) and bool(c_dan.ok), "both consume tu_khi_dan")
	assert_near(float(c_dan.potency.total), float(c_plain.potency.total) * 1.25, 1e-6, "dan_tam scales consumable pill potency by 1.25")
	assert_near(float(c_dan.tu_vi), float(c_plain.tu_vi) * 1.25, 1e-4, "dan_tam scales consumable tu_vi yield by 1.25")

	# 3. Breakthrough pill odds are completely untouched by dan_tam's pill_effect_pct.
	var bt_plain: Breakdown = CultivationRules.breakthrough_chance(s_plain.player, s_plain.gd, sh_plain, 0, false)
	var bt_dan: Breakdown = CultivationRules.breakthrough_chance(s_dan.player, s_dan.gd, sh_dan, 0, false)
	assert_near(bt_dan.total, bt_plain.total, 1e-9, "dan_tam leaves breakthrough pill odds completely untouched")


func test_ac4_tho_nguyen_multiplies_lifespan_by_1_20() -> void:
	var gd := game_data()
	var plain := Character.new()
	plain.realm_index = 0
	plain.linh_can = _lc({"hoa": 50.0})
	var aged := Character.new()
	aged.realm_index = 0
	aged.linh_can = _lc({"hoa": 50.0})
	ProgressionEdges.apply_birth(aged, gd, "tho_nguyen")

	var life_plain: float = CultivationRules.lifespan(plain, gd, StatSheet.build(plain, gd, null, null)).total
	var life_perk: float = CultivationRules.lifespan(aged, gd, StatSheet.build(aged, gd, null, null)).total
	assert_near(life_perk, life_plain * 1.20, 1e-6, "tho_nguyen multiplies lifespan by 1.20 (120 -> 144)")


func test_ac4_bat_diet_dao_tam_externalized_safe_failure_mult_and_deviation_death() -> void:
	# Default frozen character_edges.json: safe_failure_tam_ma_mult == 0.5 -> +7.5 heart demon, 0 tu_vi lost.
	var gd_default := game_data()
	var c1 := Character.new()
	c1.realm_index = 0
	c1.tu_vi = 230.0
	c1.linh_can = _lc({"hoa": 50.0})
	c1.thien_phu = {"ngo_tinh": 50, "dao_tam": 50}
	ProgressionEdges.apply_birth(c1, gd_default, "bat_diet_dao_tam")
	var sh1: StatSheet = StatSheet.build(c1, gd_default, null, null)
	var r1: Dictionary = CultivationRules.resolve_attempt(c1, gd_default, sh1, ScriptedRng.new(["U", 0.99, "U", 0.99]), 0.1, true)
	assert_false(bool(r1.success), "forced failure at default mult=0.5")
	assert_near(float(r1.tu_vi_lost), 0.0, 1e-6, "safe_failure loses 0 tu_vi")
	assert_near(float(r1.tam_ma_gained), 7.5, 1e-6, "default safe_failure_tam_ma_mult=0.5 gives +7.5 tam_ma")

	# Override safe_failure_tam_ma_mult = 0.25 -> +3.75 heart demon, 0 tu_vi lost.
	var gd_quarter: GameData = _gd_with_safe_failure_mult(0.25)
	var c2 := Character.new()
	c2.realm_index = 0
	c2.tu_vi = 230.0
	c2.linh_can = _lc({"hoa": 50.0})
	c2.thien_phu = {"ngo_tinh": 50, "dao_tam": 50}
	ProgressionEdges.apply_birth(c2, gd_quarter, "bat_diet_dao_tam")
	var sh2: StatSheet = StatSheet.build(c2, gd_quarter, null, null)
	var r2: Dictionary = CultivationRules.resolve_attempt(c2, gd_quarter, sh2, ScriptedRng.new(["U", 0.99, "U", 0.99]), 0.1, true)
	assert_near(float(r2.tu_vi_lost), 0.0, 1e-6, "override 0.25 loses 0 tu_vi")
	assert_near(float(r2.tam_ma_gained), 3.75, 1e-6, "override safe_failure_tam_ma_mult=0.25 gives +3.75 tam_ma")

	# Edge case: safe_failure_tam_ma_mult = 0.0 -> 0.0 heart demon gain.
	var gd_zero: GameData = _gd_with_safe_failure_mult(0.0)
	var c3 := Character.new()
	c3.realm_index = 0
	c3.tu_vi = 230.0
	c3.linh_can = _lc({"hoa": 50.0})
	c3.thien_phu = {"ngo_tinh": 50, "dao_tam": 50}
	ProgressionEdges.apply_birth(c3, gd_zero, "bat_diet_dao_tam")
	var sh3: StatSheet = StatSheet.build(c3, gd_zero, null, null)
	var r3: Dictionary = CultivationRules.resolve_attempt(c3, gd_zero, sh3, ScriptedRng.new(["U", 0.99, "U", 0.99]), 0.1, true)
	assert_near(float(r3.tam_ma_gained), 0.0, 1e-6, "override safe_failure_tam_ma_mult=0.0 gives 0.0 tam_ma")

	# Edge case: pre-existing high tam_ma (85.0 + 7.5 = 92.5 >= 90) still triggers Qi Deviation death.
	var c4 := Character.new()
	c4.realm_index = 0
	c4.tu_vi = 230.0
	c4.tam_ma = 85.0
	c4.linh_can = _lc({"hoa": 50.0})
	c4.thien_phu = {"ngo_tinh": 50, "dao_tam": 10}
	ProgressionEdges.apply_birth(c4, gd_default, "bat_diet_dao_tam")
	var sh4: StatSheet = StatSheet.build(c4, gd_default, null, null)
	var r4: Dictionary = CultivationRules.resolve_attempt(c4, gd_default, sh4, ScriptedRng.new(["U", 0.99, "U", 0.0]), 0.1, true)
	assert_near(float(r4.tu_vi_lost), 0.0, 1e-6, "safe_failure still preserves tu_vi even on backlash")
	assert_true(bool(r4.backlash), "qi deviation backlash triggers")
	assert_true(bool(r4.died) and not c4.alive, "tam_ma >= 90 still causes Qi Deviation death under safe_failure")
