extends DaoTestSuite
## Phase 1 Lane P1-B (Story S1.2) Unit & Invariant Suite:
## 1. NpcMemories: cap <= 16, legendary retention, dedupe, 60-season trait evolution cooldown,
##    valid traits.json IDs with zero same-set contradictions, prose payload, and bounded memory_bias.
## 2. NpcMilestones: Formula M 12s->28s lull ramp, 2-beat Intent->Outcome lifecycle across all 6 kinds,
##    <= 1 forged cap, <= 128 global dynamic techniques cap, <= +8% cult bonus, MoneyLedger.burn
##    conservation (|gap| < 1e-5), and twin-world watched vs unwatched sim_projection_hash invariance.
## 3. DaoLineages: blood & su_mon lineages, cap <= 128, non-stacking <= +8% / <= +3% bonus clamp,
##    deterministic bootstrap_initial_lineages, build_3gen_tree, and SAVE_VERSION = 3 backward compat.

const _Memories := preload("res://src/gameplay/world/npc_memories.gd")
const _Milestones := preload("res://src/gameplay/world/npc_milestones.gd")
const _Lineages := preload("res://src/gameplay/world/dao_lineages.gd")
const _Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _WorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")


func after_test() -> void:
	WorldSimBackend.force_gdscript = false
	WorldSimBackend.evict_agency_cache(-1)
	_Agency.evict_db_cache(-1)
	_TravelResolver.evict_db_cache(-1)
	_WorldPull.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	super.after_test()


static func _make_person(pid: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Cultivator " + pid,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"realm_index": 2,
		"stage": 1,
		"age": 45.0,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"location_id": "l1",
		"linh_thach": 2000.0,
		"power": 450.0,
		"npc_traits": {"personality": ["trusting", "forgiving", "calm"], "gained": []},
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


# ---------------------------------------------------------------------------
# 1. NpcMemories: Cap 16, Dedupe, Trait Evolution Cooldown & Valid Traits, Memory Bias
# ---------------------------------------------------------------------------


func test_npc_memories_cap_dedupe_and_legendary_retention() -> void:
	var db := WorldDB.new()
	db.put("people", _make_person("p1"))

	# Record all 15 supported kinds + legendary entries + duplicates + overflow past 16.
	assert_true(_Memories.record_memory(db, "p1", "forged_art", "e_leg_1", "mem.forged_art", {"created_name": "Star Sword"}, 1200, 0))
	# Duplicate (yr, s, kind, ref_id) must be rejected.
	assert_false(_Memories.record_memory(db, "p1", "forged_art", "e_leg_1", "mem.forged_art", {"created_name": "Star Sword"}, 1200, 0))
	assert_true(_Memories.record_memory(db, "p1", "founded_clan", "e_leg_2", "mem.founded_clan", {"created_name": "Lin Clan"}, 1200, 1))

	for i in 20:
		var ok: bool = _Memories.record_memory(
			db, "p1", "duel_win", "e_duel_%d" % i, "mem.duel_win", {"other": "Rival %d" % i}, 1201 + i, i % 4
		)
		assert_true(ok, "ordinary memory %d recorded" % i)

	var p: Dictionary = db.peek_record("people", "p1")
	var mems: Array = p.get("memories", []) as Array
	assert_eq(mems.size(), _Memories.MAX_MEMORIES, "memories strictly capped at 16")

	var has_forged: bool = false
	var has_clan: bool = false
	for m_v in mems:
		var m: Dictionary = m_v as Dictionary
		if str(m.get("kind", "")) == "forged_art" and str(m.get("ref_id", "")) == "e_leg_1":
			has_forged = true
		if str(m.get("kind", "")) == "founded_clan" and str(m.get("ref_id", "")) == "e_leg_2":
			has_clan = true
	assert_true(has_forged, "legendary forged_art retained when dropping oldest non-legendary memories")
	assert_true(has_clan, "legendary founded_clan retained when dropping oldest non-legendary memories")

	# Verify all 18 canonical memory kinds (including seclusion_insight, sought_protege, prestige_gain) are accepted.
	db.put("people", _make_person("p_all"))
	var all_kinds: Array[String] = [
		"betrayal", "duel_win", "duel_defeat", "tribulation_scar", "relic_claim",
		"sect_fall", "forged_art", "forged_relic", "founded_clan", "took_protege",
		"usurped_elder", "ruin_pilgrimage", "dao_lu_bond", "arc_climax", "realm_breakthrough",
		"seclusion_insight", "sought_protege", "prestige_gain",
	]
	for idx in all_kinds.size():
		assert_true(
			_Memories.record_memory(db, "p_all", all_kinds[idx], "ref_%d" % idx, "mem." + all_kinds[idx], {}, 1200, idx % 4),
			"canonical memory kind '%s' accepted" % all_kinds[idx]
		)
	assert_eq((db.peek_record("people", "p_all")["memories"] as Array).size(), _Memories.MAX_MEMORIES, "all 18 kinds accepted and capped cleanly at 16")


func test_npc_memories_trait_evolution_cooldown_valid_traits_and_prose() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 20)
	var cat: Dictionary = NpcTraits.catalogue(gd)
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("people", _make_person("p_evo", {
		"npc_traits": {"personality": ["trusting", "forgiving", "calm"], "gained": []},
	}))

	# Seed congruent betrayal memories.
	_Memories.record_memory(db, "p_evo", "betrayal", "e1", "mem.betrayal", {}, 1200, 0)
	_Memories.record_memory(db, "p_evo", "betrayal", "e2", "mem.betrayal", {}, 1201, 1)

	var res1: Dictionary = _Memories.maybe_evolve_trait(db, "p_evo", "betrayal", 4808, gd, 1202, 0, true)
	assert_true(bool(res1.get("shifted", false)), "trait evolution triggers on congruent shock")
	var new_tid: String = str(res1.get("new_trait", ""))
	assert_true(new_tid != "", "new_trait populated")
	assert_eq(str(cat["kind"].get(new_tid, "")), "personality", "evolved trait '%s' is a valid traits.json personality ID" % new_tid)

	# Verify zero same-set contradiction on personality traits.
	var p_after: Dictionary = db.peek_record("people", "p_evo")
	assert_eq(int(p_after.get("last_trait_shift_season", -1)), 4808, "last_trait_shift_season persisted")
	var pers: Array = (p_after["npc_traits"] as Dictionary)["personality"] as Array
	var sets_seen: Dictionary = {}
	for pt_v in pers:
		var pts: String = str(pt_v)
		assert_eq(str(cat["kind"].get(pts, "")), "personality", "all personality traits valid")
		var s_id: int = int((cat["by_id"][pts] as Dictionary).get("set", 0))
		assert_false(sets_seen.has(s_id), "no opposite same-set personality trait conflict (set %d)" % s_id)
		sets_seen[s_id] = pts

	# Verify emitted trait_shift chronicle event carries exact shared ProseComposer payload.
	var ev_id: String = str(res1.get("event_id", ""))
	assert_true(ev_id != "", "trait_shift event emitted")
	var ev: Dictionary = db.peek_record("events", ev_id)
	assert_eq(str(ev.get("type", "")), "trait_shift", "event type is trait_shift")
	var prose: Dictionary = (ev["data"] as Dictionary).get("prose", {}) as Dictionary
	assert_eq(str(prose.get("comp_id", "")), "trait_shift", "prose comp_id matches contract")
	var slots: Dictionary = prose.get("slots", {}) as Dictionary
	assert_eq(str(slots.get("new_trait", "")), new_tid, "prose slot new_trait matches")
	assert_eq(str(slots.get("trigger", "")), "betrayal", "prose slot trigger matches")
	assert_eq(str(slots.get("place_id", "")), "l1", "prose slot place_id matches")

	# Enforce strict 60-season (15-year) cooldown: season 4808 + 59 MUST be refused; + 60 allowed.
	var res_cd: Dictionary = _Memories.maybe_evolve_trait(db, "p_evo", "duel_win", 4808 + 59, gd, 1216, 3, true)
	assert_false(bool(res_cd.get("shifted", false)), "blocked inside 60-season cooldown")
	assert_eq(str(res_cd.get("reason", "")), "cooldown", "explicit cooldown reason")

	var res_ok: Dictionary = _Memories.maybe_evolve_trait(db, "p_evo", "duel_win", 4808 + 60, gd, 1217, 0, true)
	assert_true(bool(res_ok.get("shifted", false)), "allowed once 60-season cooldown elapses")
	assert_eq(int(db.peek_record("people", "p_evo").get("last_trait_shift_season", -1)), 4868, "cooldown timestamp advanced")


func test_npc_memories_bias_bounds_and_formula_b_integration() -> void:
	var p_empty: Dictionary = _make_person("p_empty")
	assert_eq(_Memories.memory_bias(p_empty, "hunt_rival"), 0.0, "memoryless NPC has exact 0.0 memory_bias")

	var db := WorldDB.new()
	db.put("people", _make_person("p_biased"))
	for i in 10:
		_Memories.record_memory(db, "p_biased", "betrayal", "eb_%d" % i, "mem.betrayal", {}, 1200 + i, 0)
	var p_b: Dictionary = db.peek_record("people", "p_biased")
	var b_pos: float = _Memories.memory_bias(p_b, "hunt_rival")
	var b_neg: float = _Memories.memory_bias(p_b, "seek_master_or_dao_lu")
	assert_true(b_pos > 0.0 and b_pos <= _Memories.MEMORY_BIAS_MAX, "positive memory_bias clamped <= +0.25 (got %.3f)" % b_pos)
	assert_true(b_neg < 0.0 and b_neg >= _Memories.MEMORY_BIAS_MIN, "negative memory_bias clamped >= -0.15 (got %.3f)" % b_neg)
	assert_true(is_equal_approx(b_pos, 0.25), "heavy betrayal memories saturate at +0.25 ceiling")
	assert_true(is_equal_approx(b_neg, -0.15), "heavy betrayal memories saturate at -0.15 floor")

	# Verify Formula B score_ambitions() incorporates memory_bias cleanly.
	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 20)
	var cfg: Dictionary = gd.npc_agency()
	var snap: Dictionary = _WorldPull.build_snapshot(db, gd, 4800)
	var p_ctrl: Dictionary = _make_person("p_ctrl", {"has_feud": true})
	var p_mem: Dictionary = p_ctrl.duplicate(true)
	p_mem["memories"] = p_b["memories"]
	var sc_ctrl: Dictionary = _Agency.score_ambitions(p_ctrl, 0, 4800, snap, cfg, null, {})
	var sc_mem: Dictionary = _Agency.score_ambitions(p_mem, 0, 4800, snap, cfg, null, {})
	assert_true(
		float(sc_mem.get("hunt_rival", 0.0)) > float(sc_ctrl.get("hunt_rival", 0.0)),
		"betrayal memories boost Formula B hunt_rival score"
	)


# ---------------------------------------------------------------------------
# 2. NpcMilestones: Ramp, 6 Kinds, Caps, Conservation & Twin-World Watch Parity
# ---------------------------------------------------------------------------


func test_npc_milestones_lull_ramp_all_6_kinds_caps_and_conservation() -> void:
	var gd: GameData = TestFixtures.game_data()
	# 1. Verify exact GDD #51 Formula M 12s -> 28s ramp bounds from npc_agency.json (NO 0.15 floor, <= 0.95 cap).
	assert_eq(_Milestones.milestone_trigger_prob(0, 1.0, gd), 0.0, "0s quiet -> 0.0")
	assert_eq(_Milestones.milestone_trigger_prob(11, 1.0, gd), 0.0, "11s quiet -> 0.0")
	assert_near(_Milestones.milestone_trigger_prob(12, 1.0, gd), (1.0 / 17.0) * 0.95, 1e-6, "12s quiet -> (1/17)*0.95")
	assert_near(_Milestones.milestone_trigger_prob(20, 1.0, gd), (9.0 / 17.0) * 0.95, 1e-6, "20s quiet -> (9/17)*0.95")
	assert_near(_Milestones.milestone_trigger_prob(28, 1.0, gd), 0.95, 1e-6, "28s quiet -> 0.95 ceiling")
	assert_near(_Milestones.milestone_trigger_prob(40, 1.0, gd), 0.95, 1e-6, "40s quiet clamped at 0.95 ceiling (no 1.0 force-fire)")
	assert_near(_Milestones.milestone_trigger_prob(12, 2.0, gd), (2.0 / 17.0) * 0.95, 1e-6, "arc_tempo_mult 2.0 scales Formula M")
	assert_near(_Milestones.milestone_trigger_prob(28, 2.0, gd), 0.95, 1e-6, "arc_tempo_mult 2.0 still capped at 0.95")
	assert_near(_Milestones.milestone_trigger_prob(28, 0.5, gd), 0.475, 1e-6, "arc_tempo_mult 0.5 halves Formula M")

	# 2. Build marketed DB with MoneyLedger to test all 6 kinds + exact conservation.
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Azure Peak"})
	db.put("places", {"id": "l2", "name": "Shattered Vault", "status": "ruined"})
	db.put("sects", {"id": "s1", "name": "Azure Sect", "treasury": 50000.0})
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s1"), "sect_id": "s1", "place_id": "l1"})
	db.put("people", _make_person("p_forge", {"name": "Lin Mo", "linh_thach": 3000.0, "realm_index": 3, "agent": {"tier": 0, "sticky_tier": 2, "seasons_since_life_beat": 14}}))
	db.put("people", _make_person("p_master", {"name": "Han Qing", "realm_index": 3, "sect_rank": "truong_lao", "agent": {"tier": 0, "sticky_tier": 2, "seasons_since_life_beat": 15}}))
	db.put("people", _make_person("p_young", {"name": "Su Yan", "realm_index": 0, "age": 19.0, "sect_rank": "ngoai_mon", "master_id": ""}))
	db.put("people", _make_person("p_usurp", {"name": "Zhao Feng", "realm_index": 2, "sect_rank": "chap_su", "power": 900.0, "agent": {"tier": 1, "sticky_tier": 2, "seasons_since_life_beat": 16}}))
	db.put("people", _make_person("p_rival_elder", {"name": "Wu Shan", "realm_index": 2, "sect_rank": "truong_lao", "power": 200.0}))
	db.put("people", _make_person("p_clan", {"name": "Chen Yu", "linh_thach": 3000.0, "realm_index": 2, "agent": {"tier": 1, "sticky_tier": 2, "seasons_since_life_beat": 17}}))
	db.put("people", _make_person("p_secl", {"name": "Bai Xue", "realm_index": 2, "agent": {"tier": 1, "sticky_tier": 2, "seasons_since_life_beat": 18}}))
	db.put("people", _make_person("p_ruin", {"name": "Gu Zhen", "realm_index": 2, "agent": {"tier": 1, "sticky_tier": 2, "seasons_since_life_beat": 19}}))

	var money := MoneyLedger.new(db)
	money.open_season()

	var kind_actors := {
		_Milestones.KIND_FORGE_ART_OR_RELIC: "p_forge",
		_Milestones.KIND_TAKE_PROTEGE: "p_master",
		_Milestones.KIND_USURP_ELDER: "p_usurp",
		_Milestones.KIND_FOUND_BRANCH_CLAN: "p_clan",
		_Milestones.KIND_SECLUSION_TRIAL: "p_secl",
		_Milestones.KIND_RUIN_PILGRIMAGE: "p_ruin",
	}

	# Beat 1 (Intent): starts cleanly, does NOT reset seasons_since_life_beat, decides creation_kind & name_parts.
	for k in kind_actors:
		var actor_id: String = str(kind_actors[k])
		var prev_lull: int = int((db.peek_record("people", actor_id)["agent"] as Dictionary)["seasons_since_life_beat"])
		var st: Dictionary = _Milestones.start_milestone(db, actor_id, k, 4800, 1200, 0, -1, {}, gd)
		assert_true(bool(st.get("started", false)), "Intent started for %s" % k)
		var dur: int = int(st.get("duration", 0))
		assert_true(dur >= _Milestones.DUR_MIN and dur <= _Milestones.DUR_MAX, "duration in 3..6 seasons for %s (got %d)" % [k, dur])
		var ag_i: Dictionary = db.peek_record("people", actor_id)["agent"] as Dictionary
		assert_eq(int(ag_i.get("seasons_since_life_beat", -1)), prev_lull, "Intent MUST NOT reset seasons_since_life_beat for %s" % k)
		assert_true(ag_i.has("milestone"), "active milestone persisted in agent for %s" % k)
		var ev_i: Dictionary = db.peek_record("events", str(st["event_id"]))
		var i_prose: Dictionary = (ev_i["data"] as Dictionary)["prose"] as Dictionary
		assert_eq(str(i_prose["comp_id"]), "milestone_intent", "Intent prose comp_id set")
		if k == _Milestones.KIND_FORGE_ART_OR_RELIC:
			var ck: String = str(st.get("creation_kind", ""))
			assert_true(ck == "art" or ck == "relic", "creation_kind decided at Intent ('art'|'relic')")
			var np: Dictionary = st.get("name_parts", {}) as Dictionary
			assert_eq(str(np.get("k", "")), ck, "name_parts.k matches creation_kind")
			assert_eq(str(np.get("surname", "")), "Lin", "name_parts.surname stores bare surname")
			assert_false((i_prose["slots"] as Dictionary).has("created_name"), "no hardcoded English created_name on Intent")

	# Beat 2 (Outcome): resolves cleanly, resets seasons_since_life_beat to 0, emits outcome + name_parts/lineage_parts.
	var valid_outcomes: Array[String] = [
		"forged_art", "forged_relic", "took_protege", "sought_protege", "usurped_elder",
		"prestige_gain", "repelled", "founded_clan", "seclusion_insight", "scarred", "ruin_pilgrimage",
	]
	for k in kind_actors:
		var actor_id: String = str(kind_actors[k])
		var res_s: int = int(((db.peek_record("people", actor_id)["agent"] as Dictionary)["milestone"] as Dictionary)["resolve_season"])
		var out: Dictionary = _Milestones.resolve_milestone(db, actor_id, res_s, 1201, 1, money, gd)
		assert_true(bool(out.get("resolved", false)), "Outcome resolved for %s" % k)
		var p_o: Dictionary = db.peek_record("people", actor_id)
		var ag_o: Dictionary = p_o["agent"] as Dictionary
		assert_false(ag_o.has("milestone"), "milestone cleared after Outcome for %s" % k)
		assert_eq(int(ag_o.get("seasons_since_life_beat", -1)), 0, "seasons_since_life_beat reset to 0 on Outcome for %s" % k)
		assert_true(bool(p_o.get("has_ledger_or_biography_milestone", false)), "milestone flag marked on Outcome for %s" % k)
		assert_true(float(p_o.get("milestone_cult_bonus", 0.0)) <= _Milestones.CULT_BONUS_CAP + 1e-9, "cult bonus <= +8%% for %s" % k)
		var mems_o: Array = p_o.get("memories", []) as Array
		assert_false(mems_o.is_empty(), "memory recorded on Outcome for %s" % k)
		var ev_o: Dictionary = db.peek_record("events", str(out["event_id"]))
		var o_prose: Dictionary = (ev_o["data"] as Dictionary)["prose"] as Dictionary
		assert_eq(str(o_prose["comp_id"]), "milestone_outcome", "Outcome prose comp_id set")
		var o_slots: Dictionary = o_prose["slots"] as Dictionary
		assert_true(valid_outcomes.has(str(o_slots.get("outcome", ""))), "Outcome slot '%s' is canonical for %s" % [str(o_slots.get("outcome", "")), k])
		assert_false(o_slots.has("created_name"), "no hardcoded English created_name persisted on Outcome for %s" % k)
		if k == _Milestones.KIND_SECLUSION_TRIAL:
			var sm_k: String = str(out.get("memory_kind", ""))
			assert_true(sm_k == "seclusion_insight" or sm_k == "tribulation_scar", "seclusion trial NEVER records realm_breakthrough (got %s)" % sm_k)

	# Verify exact MoneyLedger conservation (|gap| < 1e-5) and milestone_forge burn cause.
	var chk: Dictionary = money.season_check()
	assert_true(absf(float(chk["gap"])) < 1e-5, "MoneyLedger conservation |gap| < 1e-5 (got %s)" % str(chk["gap"]))
	assert_true(float(chk["minted"]) == 0.0, "zero cash minted across all 6 milestone kinds")
	var burned_map: Dictionary = money.books().get("burned", {}) as Dictionary
	assert_true(float(burned_map.get("milestone_forge", 0.0)) > 0.0, "forging & clan founding burned under milestone_forge")

	# Verify take_protege created su_mon lineage + master_id, and found_branch_clan created blood lineage with lineage_parts (zero English suffix).
	assert_eq(str(db.peek_record("people", "p_young").get("master_id", "")), "p_master", "take_protege bound protege master_id")
	var lins: Dictionary = _Lineages.ensure_store(db)
	assert_true(lins.has("lin_su_mon_p_master"), "take_protege founded su_mon lineage")
	assert_true(lins.has("lin_blood_p_clan"), "found_branch_clan founded blood lineage")
	var lin_sm: Dictionary = lins["lin_su_mon_p_master"] as Dictionary
	var lin_bl: Dictionary = lins["lin_blood_p_clan"] as Dictionary
	assert_false(str(lin_sm.get("name", "")).contains("Lineage"), "su_mon lineage has no hardcoded English 'Lineage' suffix")
	assert_false(str(lin_bl.get("name", "")).contains("Clan"), "blood lineage has no hardcoded English 'Clan' suffix")
	assert_eq(str((lin_bl.get("lineage_parts", {}) as Dictionary).get("kind", "")), "blood", "blood lineage persists lineage_parts")
	assert_eq(str((lin_sm.get("lineage_parts", {}) as Dictionary).get("kind", "")), "su_mon", "su_mon lineage persists lineage_parts")

	# Verify P1-3 real memory kinds on failed protege search (`sought_protege`) & no-rank usurp (`prestige_gain`).
	db.put("people", _make_person("p_lone_master", {"realm_index": 0, "sect_id": "s_empty", "location_id": "l_empty", "sect_rank": "tong_chu", "agent": {"tier": 0, "sticky_tier": 2}}))
	_Milestones.start_milestone(db, "p_lone_master", _Milestones.KIND_TAKE_PROTEGE, 4810, 1202, 2, 3, {}, gd)
	var out_sought: Dictionary = _Milestones.resolve_milestone(db, "p_lone_master", 4813, 1203, 1, money, gd)
	assert_eq(str(out_sought["memory_kind"]), "sought_protege", "failed protege search records sought_protege (not took_protege)")
	assert_eq(str(out_sought["outcome"]), "sought_protege", "failed protege search outcome == sought_protege")

	_Milestones.start_milestone(db, "p_lone_master", _Milestones.KIND_USURP_ELDER, 4814, 1203, 2, 3, {}, gd)
	var out_pres: Dictionary = _Milestones.resolve_milestone(db, "p_lone_master", 4817, 1204, 1, money, gd)
	assert_eq(str(out_pres["memory_kind"]), "prestige_gain", "non-promotable usurp records prestige_gain (not usurped_elder)")
	assert_eq(str(out_pres["outcome"]), "prestige_gain", "non-promotable usurp outcome == prestige_gain")

	# Verify per-NPC <= 1 forged cap: second forge attempt on p_forge must NOT burn or exceed cap and records seclusion_insight.
	var purse_before_2nd: float = db.peek_purse("p_forge")
	_Milestones.start_milestone(db, "p_forge", _Milestones.KIND_FORGE_ART_OR_RELIC, 4820, 1205, 0, 3, {}, gd)
	var out2: Dictionary = _Milestones.resolve_milestone(db, "p_forge", 4823, 1205, 3, money, gd)
	assert_eq(str(out2["kind"]), _Milestones.KIND_SECLUSION_TRIAL, "per-NPC <= 1 forged cap falls back cleanly")
	assert_eq(str(out2["memory_kind"]), "seclusion_insight", "capped forge fallback records seclusion_insight")
	assert_true(is_equal_approx(db.peek_purse("p_forge"), purse_before_2nd), "no extra burn on capped 2nd forge")

	# Verify global <= 128 dynamic techniques cap forces relic creation_kind & name_parts.k == 'relic'.
	var w_led: Dictionary = WorldLedgers.ensure(db)
	w_led["dynamic_techniques_count"] = _Milestones.MAX_DYNAMIC_TECHNIQUES_GLOBAL
	db.put("world", w_led)
	db.put("people", _make_person("p_forge_129", {"name": "Song He", "linh_thach": 2000.0, "realm_index": 2, "agent": {"tier": 1, "sticky_tier": 2}}))
	money.open_season()
	var st129: Dictionary = _Milestones.start_milestone(db, "p_forge_129", _Milestones.KIND_FORGE_ART_OR_RELIC, 4830, 1207, 2, 3, {}, gd)
	assert_eq(str(st129.get("creation_kind", "")), "relic", "at global 128 cap, Intent decides creation_kind == 'relic'")
	var out129: Dictionary = _Milestones.resolve_milestone(db, "p_forge_129", 4833, 1208, 1, money, gd)
	assert_eq(str(out129["memory_kind"]), "forged_relic", "at global 128 cap, forge resolves as forged_relic")
	assert_eq(str((out129["name_parts"] as Dictionary).get("k", "")), "relic", "forged_relic name_parts.k == 'relic'")
	assert_eq(int(WorldLedgers.ensure(db)["dynamic_techniques_count"]), 128, "dynamic_techniques_count strictly <= 128")
	assert_true(absf(float(money.season_check()["gap"])) < 1e-5, "conservation holds after cap-fallback forge")


func test_twin_world_watched_vs_unwatched_sim_projection_hash_invariance() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	const SEED_V := 74921

	var llm_a := LlmService.new(gd)
	llm_a.enabled = false
	var s_watch := GameSession.new(gd, llm_a, TestFixtures.tree())
	s_watch.ratings_background = false
	track_session(s_watch)
	assert_ok(s_watch.new_game_with_world(SEED_V, {}, TestFixtures.cached_world(SEED_V, gd), "observer"))

	var llm_b := LlmService.new(gd)
	llm_b.enabled = false
	var s_unwatch := GameSession.new(gd, llm_b, TestFixtures.tree())
	s_unwatch.ratings_background = false
	track_session(s_unwatch)
	assert_ok(s_unwatch.new_game_with_world(SEED_V, {}, TestFixtures.cached_world(SEED_V, gd), "observer"))

	# Watch both a Tier-0/1 cast NPC and a Tier-2 ordinary NPC on s_watch ONLY.
	var watched_pids: Array[String] = []
	var pids: Array = s_watch.db.table_view("people").keys()
	pids.sort()
	var picked_high: bool = false
	var picked_t2: bool = false
	for raw_pid in pids:
		var p: Dictionary = s_watch.db.table_view("people")[raw_pid] as Dictionary
		if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
			continue
		var pid: String = str(raw_pid)
		if not picked_high and (int(p.get("realm_index", 0)) >= 2 or str(p.get("cast_key", "")) != ""):
			picked_high = true
			watched_pids.append(pid)
		elif not picked_t2 and int(p.get("realm_index", 0)) == 0 and str(p.get("cast_key", "")) == "":
			picked_t2 = true
			watched_pids.append(pid)
		if picked_high and picked_t2:
			break
	assert_eq(watched_pids.size(), 2, "selected both Tier-0/1 and Tier-2 watch targets")
	for wpid in watched_pids:
		assert_true(s_watch.db.set_person_flag_raw(wpid, "observer_watched", true), "marked observer_watched on twin A")
	var obs_st: Dictionary = s_watch.db.get_record("world", "w_observer_state")
	if not obs_st.is_empty():
		var wl: Array = []
		for wpid in watched_pids:
			wl.append({"pid": wpid, "star_level": 2})
		obs_st["watchlist_npcs"] = wl
		s_watch.db.put("world", obs_st)

	# Tick 20 seasons (enough to cross the 12s lull threshold and trigger & resolve 2-beat milestones!).
	for step_i in 20:
		@warning_ignore("integer_division")
		var yr: int = 1200 + int(step_i / 4)
		var sea: int = step_i % 4
		s_watch.ticker.tick(s_watch.rng, yr, sea)
		s_unwatch.ticker.tick(s_unwatch.rng, yr, sea)

	assert_eq(
		WorldTicker.sim_projection_hash(s_watch.db),
		WorldTicker.sim_projection_hash(s_unwatch.db),
		"Non-perturbing Observer parity: watched vs unwatched twin worlds produce bit-identical sim_projection_hash across 20 seasons"
	)


func _full_world_game_data_ratings_off() -> GameData:
	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	assert_true(gd.registry.errors.is_empty(), "full GameData loads without errors")
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = false
	gd.setup(gd.registry)
	gd.freeze()
	return gd


func test_p0_full_world_60_season_watched_8_cast_vs_unwatched_twin_world_invariance() -> void:
	# P0: 60-season full-world twin-world test (8 watched cast members vs 0 watched, Seed 11, ratings off)
	# asserting 100% bit-identical sim_projection_hash AND identical people/money/wars/ties across all 60 seasons.
	var gd: GameData = _full_world_game_data_ratings_off()
	const SEED_V := 11

	var wg_rng := RandomNumberGenerator.new()
	wg_rng.seed = SEED_V
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var base_db: WorldDB = wb.generate(wg_rng, str(SEED_V))
	assert_true(wb.errors.is_empty(), "WorldBuilder full world Seed 11 generates with 0 errors")
	assert_true(base_db.living_count() >= 5000, "full world Seed 11 has >= 5,000 living cultivators")
	var base_snap: Dictionary = base_db.to_dict(false)

	var llm_a := LlmService.new(gd)
	llm_a.enabled = false
	var s_watch := GameSession.new(gd, llm_a, TestFixtures.tree())
	s_watch.ratings_background = false
	track_session(s_watch)
	assert_ok(s_watch.new_game_with_world(SEED_V, {}, WorldDB.from_dict(base_snap, true, false), "observer"))

	var llm_b := LlmService.new(gd)
	llm_b.enabled = false
	var s_unwatch := GameSession.new(gd, llm_b, TestFixtures.tree())
	s_unwatch.ratings_background = false
	track_session(s_unwatch)
	assert_ok(s_unwatch.new_game_with_world(SEED_V, {}, WorldDB.from_dict(base_snap, true, false), "observer"))

	# Watch 8 living cast members on twin A ONLY (0 watched on twin B).
	var cast_pids: Array[String] = []
	var all_pids: Array = s_watch.db.table_view("people").keys()
	all_pids.sort()
	for raw_pid in all_pids:
		var p: Dictionary = s_watch.db.table_view("people")[raw_pid] as Dictionary
		if (
			p.get("alive") == true
			and p.get("is_beast") != true
			and p.get("is_player") != true
			and str(p.get("cast_key", "")).strip_edges() != ""
		):
			cast_pids.append(str(raw_pid))
			if cast_pids.size() >= 8:
				break
	assert_eq(cast_pids.size(), 8, "selected 8 living cast members to watch on Seed 11 full world")

	var wl: Array = []
	for wpid in cast_pids:
		assert_true(s_watch.db.set_person_flag_raw(wpid, "observer_watched", true), "marked observer_watched on %s" % wpid)
		wl.append({"pid": wpid, "star_level": 2})
	var obs_st: Dictionary = s_watch.db.get_record("world", "w_observer_state")
	if obs_st.is_empty():
		obs_st = {"id": "w_observer_state"}
	obs_st["watchlist_npcs"] = wl
	s_watch.db.put("world", obs_st)

	# Tick 60 full seasons (15 years, crossing multiple S11 agency event prune & compaction cycles).
	for step_i in 60:
		@warning_ignore("integer_division")
		var yr: int = 1200 + int(step_i / 4)
		var sea: int = step_i % 4
		s_watch.ticker.tick(s_watch.rng, yr, sea)
		s_unwatch.ticker.tick(s_unwatch.rng, yr, sea)
		if sea == 3 or step_i == 59:
			assert_eq(
				WorldTicker.sim_projection_hash(s_watch.db),
				WorldTicker.sim_projection_hash(s_unwatch.db),
				"100%% bit-identical sim_projection_hash at season %d (Y%d S%d)" % [step_i, yr, sea]
			)

	# Verify exact table-level identity: people (ignoring observer_watched), money/markets, wars, ties, AND live events!
	assert_eq(s_watch.db.count("events"), s_unwatch.db.count("events"), "live events table count identical (zero watch retention leak)")
	assert_eq(s_watch.db.count("people"), s_unwatch.db.count("people"), "people count identical after 60 seasons")
	assert_eq(s_watch.db.count("ties"), s_unwatch.db.count("ties"), "ties count identical after 60 seasons")
	assert_eq(s_watch.db.count("wars"), s_unwatch.db.count("wars"), "wars count identical after 60 seasons")
	assert_eq(
		JSON.stringify(s_watch.db.table_view("wars"), "", true, true),
		JSON.stringify(s_unwatch.db.table_view("wars"), "", true, true),
		"wars table bit-identical after 60 seasons"
	)
	assert_eq(
		JSON.stringify(s_watch.db.table_view("ties"), "", true, true),
		JSON.stringify(s_unwatch.db.table_view("ties"), "", true, true),
		"ties table bit-identical after 60 seasons"
	)
	assert_eq(
		JSON.stringify(s_watch.db.table_view(WorldEconomy.TABLE), "", true, true),
		JSON.stringify(s_unwatch.db.table_view(WorldEconomy.TABLE), "", true, true),
		"money/economy markets table bit-identical after 60 seasons"
	)
	assert_eq(
		JSON.stringify(s_watch.db.peek_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "", true, true),
		JSON.stringify(s_unwatch.db.peek_record(MoneyLedger.TABLE, MoneyLedger.BOOKS), "", true, true),
		"MoneyLedger books bit-identical after 60 seasons"
	)
	var arch_evs: Array = Array(s_watch.db.peek_record("world", "w_observer_state").get("archived_events", []))
	assert_true(arch_evs.size() <= 256, "w_observer_state.archived_events respects 256 FIFO cap")


# ---------------------------------------------------------------------------
# 3. DaoLineages: Cap 128, Non-Stacking Bonus Clamp, 3-Gen Tree & SAVE_VERSION = 3
# ---------------------------------------------------------------------------


func test_dao_lineages_cap_128_non_stacking_bonus_and_v3_compat() -> void:
	assert_eq(WorldDB.TABLES.size(), 22, "zero new WorldDB tables (strictly 22)")

	# Legacy SAVE_VERSION = 3 w_world_ledgers record lacking dao_lineages & dynamic_techniques_count.
	var db := WorldDB.new()
	db.put("world", {
		"id": WorldLedgers.WORLD_ID,
		"eras": [],
		"wars": [],
		"dynasties": {},
		"artifacts": {},
		"next_seq": 1,
		"seeded_history_ids": {},
	})
	var ensured: Dictionary = WorldLedgers.ensure(db)
	assert_true(ensured.get("dao_lineages") is Dictionary, "legacy v3 w_world_ledgers backfills dao_lineages")
	assert_eq(int(ensured.get("dynamic_techniques_count", -1)), 0, "legacy v3 w_world_ledgers backfills dynamic_techniques_count")

	# Register 135 lineages (with dead founders on early ones) -> must stay strictly <= 128.
	for i in 135:
		var pid: String = "p_f_%03d" % i
		db.put("people", _make_person(pid, {"alive": i >= 20, "realm_index": 2}))
		var kind: String = _Lineages.KIND_BLOOD if (i % 2 == 0) else _Lineages.KIND_SU_MON
		var reg: Dictionary = _Lineages.register_lineage(db, pid, kind, "House %03d" % i, 1200 + i, "s1", float(i % 40), false)
		assert_false(reg.is_empty(), "lineage %d registered cleanly" % i)
	assert_eq(_Lineages.ensure_store(db).size(), _Lineages.MAX_LINEAGES, "dao_lineages strictly capped at 128")

	# Non-stacking bonus clamp: person belonging to BOTH Tier-3 blessed blood AND Tier-3 blessed su_mon.
	db.put("people", _make_person("p_dual_founder", {"realm_index": 4}))
	var lin_b: Dictionary = _Lineages.register_lineage(db, "p_dual_founder", _Lineages.KIND_BLOOD, "Celestial Blood", 1340, "s1", 300.0, true, 0)
	var lin_s: Dictionary = _Lineages.register_lineage(db, "p_dual_founder", _Lineages.KIND_SU_MON, "Celestial Dao", 1340, "s1", 300.0, true, 0)
	_Lineages.set_blessed(db, str(lin_b["id"]), true)
	_Lineages.set_blessed(db, str(lin_s["id"]), true)
	assert_eq(int(_Lineages.ensure_store(db)[str(lin_b["id"])]["renown"]), 3, "renown 300 -> tier 3")

	var bonus: Dictionary = _Lineages.get_lineage_bonus(db, db.peek_record("people", "p_dual_founder"))
	assert_true(float(bonus["cult_bonus"]) <= _Lineages.CULT_BONUS_CAP + 1e-9, "non-stacking cult_bonus strictly <= 0.08")
	assert_true(float(bonus["bt_bonus"]) <= _Lineages.BT_BONUS_CAP + 1e-9, "non-stacking bt_bonus strictly <= 0.03")
	assert_true(is_equal_approx(float(bonus["cult_bonus"]), 0.08), "Tier-3 cult_bonus hits exact 0.08 ceiling")
	assert_true(is_equal_approx(float(bonus["bt_bonus"]), 0.03), "Tier-3 bt_bonus hits exact 0.03 ceiling")

	# Verify lineage_founded chronicle event carries shared ProseComposer payload.
	var found_lin_ev: bool = false
	for raw_ev in db.all("events"):
		if raw_ev is Dictionary and str((raw_ev as Dictionary).get("type", "")) == "lineage_founded":
			var prose: Dictionary = ((raw_ev as Dictionary)["data"] as Dictionary).get("prose", {}) as Dictionary
			assert_eq(str(prose.get("comp_id", "")), "lineage_founded", "lineage_founded prose comp_id")
			assert_true((prose["slots"] as Dictionary).has("lineage_name"), "lineage_founded prose slots populated")
			found_lin_ev = true
			break
	assert_true(found_lin_ev, "lineage_founded chronicle event emitted")


func test_dao_lineages_bootstrap_and_build_3gen_tree() -> void:
	var db := WorldDB.new()
	db.put("people", _make_person("p_gp", {"name": "Ancestor Lin", "realm_index": 4, "cast_key": "ck_gp"}))
	db.put("people", _make_person("p_par", {"name": "Elder Lin", "realm_index": 3, "parent_id": "p_gp", "master_id": "p_gm"}))
	db.put("people", _make_person("p_subj", {"name": "Lin Qing", "realm_index": 2, "parent_id": "p_par", "master_id": "p_par"}))
	db.put("people", _make_person("p_sib", {"name": "Lin Yun", "realm_index": 1, "parent_id": "p_par"}))
	db.put("people", _make_person("p_kid", {"name": "Lin Chen", "realm_index": 1, "parent_id": "p_subj", "master_id": "p_subj"}))
	db.put("people", _make_person("p_gkid", {"name": "Lin Xiao", "realm_index": 0, "parent_id": "p_kid", "master_id": "p_kid"}))
	db.put("people", _make_person("p_gm", {"name": "Grandmaster Zhou", "realm_index": 4, "sect_rank": "tong_chu"}))

	var b1: Dictionary = _Lineages.bootstrap_initial_lineages(db, 1200)
	assert_true(int(b1["blood_added"]) >= 1, "bootstrap seeded bloodline")
	assert_true(int(b1["su_mon_added"]) >= 1, "bootstrap seeded su_mon lineage")
	var b2: Dictionary = _Lineages.bootstrap_initial_lineages(db, 1200)
	assert_eq(int(b2["blood_added"]), 0, "bootstrap is idempotent for bloodlines")
	assert_eq(int(b2["su_mon_added"]), 0, "bootstrap is idempotent for su_mon lineages")

	var tree: Dictionary = _Lineages.build_3gen_tree(db, "p_subj")
	assert_eq(str((tree["subject"] as Dictionary)["id"]), "p_subj", "3-gen tree subject")
	var blood: Dictionary = tree["blood"] as Dictionary
	assert_eq((blood["grandparents"] as Array).size(), 1, "1 grandparent resolved")
	assert_eq(str((blood["grandparents"][0] as Dictionary)["id"]), "p_gp")
	assert_eq((blood["parents"] as Array).size(), 1, "1 parent resolved")
	assert_eq((blood["siblings"] as Array).size(), 1, "1 sibling resolved")
	assert_eq((blood["children"] as Array).size(), 1, "1 child resolved")
	assert_eq((blood["grandchildren"] as Array).size(), 1, "1 grandchild resolved")
	assert_eq(str((blood["grandchildren"][0] as Dictionary)["id"]), "p_gkid")

	var sumon: Dictionary = tree["su_mon"] as Dictionary
	assert_eq((sumon["grandmasters"] as Array).size(), 1, "1 grandmaster resolved")
	assert_eq(str((sumon["grandmasters"][0] as Dictionary)["id"]), "p_gm")
	assert_eq((sumon["masters"] as Array).size(), 1, "1 master resolved")
	assert_eq((sumon["disciples"] as Array).size(), 1, "1 disciple resolved")
	assert_eq((sumon["granddisciples"] as Array).size(), 1, "1 granddisciple resolved")


func test_p1_7_lineage_growth_newborn_master_and_heir_succession_on_death() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 20)
	var db := WorldDB.new()
	var rid: String = db.add("regions", {"name": "Trung Vuc", "places": []})
	var pl_id: String = db.add("places", {
		"name": "Azure Valley", "type": "thanh", "kind": "thanh", "region_id": rid,
		"density": 1.2, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	db.get_record("regions", rid).places.append(pl_id)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)

	# 1. Bloodline newborn enrollment via WorldTickerDemographics.new_cultivator(rng, parent).
	db.put("people", _make_person("p_blood_par", {"name": "Lam Phong", "age": 42.0, "realm_index": 3, "location_id": pl_id, "sect_id": ""}))
	var lin_b: Dictionary = _Lineages.register_lineage(db, "p_blood_par", _Lineages.KIND_BLOOD, "", 1200, "", 30.0, false)
	var lin_b_id: String = str(lin_b["id"])
	assert_eq(str((lin_b["lineage_parts"] as Dictionary)["kind"]), "blood", "blood lineage has lineage_parts")
	assert_false(str(lin_b["name"]).contains("Clan"), "blood lineage omits hardcoded English 'Clan'")

	var prev_people: Dictionary = {}
	for k in db.table_view("people"):
		prev_people[str(k)] = true
	ticker.new_cultivator(rng(9011), db.peek_record("people", "p_blood_par"), {})
	var newborn_id: String = ""
	for k in db.table_view("people"):
		if not prev_people.has(str(k)):
			newborn_id = str(k)
			break
	assert_true(newborn_id != "", "newborn cultivator created from bloodline parent")
	var newborn_rec: Dictionary = db.peek_record("people", newborn_id)
	assert_eq(str(newborn_rec.get("dao_lineage_id", "")), lin_b_id, "newborn automatically enrolled in parent's blood DaoLineage")
	var lin_b_after: Dictionary = _Lineages.ensure_store(db)[lin_b_id] as Dictionary
	assert_true(Array(lin_b_after["member_ids"]).has(newborn_id), "blood lineage member_ids grew with newborn")

	# 2. Su Mon enrollment via Ties.set_master().
	db.put("people", _make_person("p_sm_master", {"name": "To Thanh", "age": 65.0, "realm_index": 3, "location_id": pl_id, "sect_id": ""}))
	db.put("people", _make_person("p_sm_disc", {"name": "Dinh Van", "age": 20.0, "realm_index": 1, "location_id": pl_id, "sect_id": ""}))
	var lin_s: Dictionary = _Lineages.register_lineage(db, "p_sm_master", _Lineages.KIND_SU_MON, "", 1200, "", 30.0, false)
	var lin_s_id: String = str(lin_s["id"])
	assert_false(str(lin_s["name"]).contains("Lineage"), "su_mon lineage omits hardcoded English 'Lineage'")
	var sm_res: Dictionary = Ties.set_master(gd, db, "p_sm_disc", "p_sm_master", 4804)
	assert_ok(sm_res, "Ties.set_master succeeded")
	assert_eq(str(db.peek_record("people", "p_sm_disc").get("su_mon_lineage_id", "")), lin_s_id, "disciple automatically enrolled in master's su_mon DaoLineage")
	assert_true(Array((_Lineages.ensure_store(db)[lin_s_id] as Dictionary)["member_ids"]).has("p_sm_disc"), "su_mon member_ids grew via Ties.set_master")

	# 3. Heir succession on death: highest realm, then oldest living member elected deterministically.
	db.put("people", _make_person("p_heir_cur", {"name": "Lam Dai", "age": 35.0, "realm_index": 2, "location_id": pl_id, "sect_id": ""}))
	db.put("people", _make_person("p_cand_low", {"name": "Lam Tam", "age": 50.0, "realm_index": 1, "location_id": pl_id, "sect_id": ""}))
	db.put("people", _make_person("p_cand_young_r2", {"name": "Lam Nhi", "age": 25.0, "realm_index": 2, "location_id": pl_id, "sect_id": ""}))
	db.put("people", _make_person("p_cand_old_r2", {"name": "Lam Nhat", "age": 40.0, "realm_index": 2, "location_id": pl_id, "sect_id": ""}))
	_Lineages.enroll_member(db, lin_b_id, "p_heir_cur")
	_Lineages.enroll_member(db, lin_b_id, "p_cand_low")
	_Lineages.enroll_member(db, lin_b_id, "p_cand_young_r2")
	_Lineages.enroll_member(db, lin_b_id, "p_cand_old_r2")
	# Force p_heir_cur as current heir, then kill p_heir_cur via ticker.npc_death -> oldest highest-realm non-founder (p_cand_old_r2, realm 2, age 40) wins!
	var w_led_mut: Dictionary = WorldLedgers.ensure(db)
	(w_led_mut["dao_lineages"][lin_b_id] as Dictionary)["heir_id"] = "p_heir_cur"
	db.put("world", w_led_mut)
	ticker.npc_death(db.get_record("people", "p_heir_cur"), 1205, 0, "Old age", "old_age", "", "tick_death", {"a": "p_heir_cur", "realm": "Ket Dan", "realm_index": 2})
	assert_eq(str((_Lineages.ensure_store(db)[lin_b_id] as Dictionary)["heir_id"]), "p_cand_old_r2", "oldest highest-realm living non-founder (realm 2, age 40) elected on heir death")
	# Also verify founder death with no living heir elects next highest-realm living member (p_cand_young_r2, realm 2, age 25 > p_cand_low realm 1).
	var w_led_mut2: Dictionary = WorldLedgers.ensure(db)
	(w_led_mut2["dao_lineages"][lin_b_id] as Dictionary)["heir_id"] = ""
	db.put("world", w_led_mut2)
	db.get_record("people", "p_cand_old_r2")["alive"] = false
	ticker.npc_death(db.get_record("people", "p_blood_par"), 1206, 0, "Old age", "old_age", "", "tick_death", {"a": "p_blood_par", "realm": "Nguyen Anh", "realm_index": 3})
	assert_eq(str((_Lineages.ensure_store(db)[lin_b_id] as Dictionary)["heir_id"]), "p_cand_young_r2", "founder death with no living heir elects highest-realm living member (p_cand_young_r2)")
