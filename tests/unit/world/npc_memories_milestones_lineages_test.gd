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
const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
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
		"avenge_fallen_kin", "alchemy_grand_concoction", "pilgrimage_holy_peak",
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


static var _full_gd_ratings_off_cache: GameData = null


func _full_world_game_data_ratings_off() -> GameData:
	if _full_gd_ratings_off_cache == null:
		var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
		assert_true(gd.registry.errors.is_empty(), "full GameData loads without errors")
		if gd.registry.has_file("combat_rankings"):
			gd.file("combat_rankings")["enabled"] = false
		gd.setup(gd.registry)
		gd.freeze()
		_full_gd_ratings_off_cache = gd
	return _full_gd_ratings_off_cache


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


# ---------------------------------------------------------------------------
# 4. Cycle 2 Lane C2-B Tests: Mentor Betrayal Roles, Relic Claim Dedup + Name,
#    Forged Creation & Branch Clan Consistency, Trait/Memory Milestones, Life Ledger v3
# ---------------------------------------------------------------------------


func test_c2b_mentor_betrayal_roles_disciple_is_always_actor_and_master_target() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Jade Hall"})
	db.put("sects", {"id": "s1", "name": "Azure Sect"})
	db.put("people", _make_person("p_master", {
		"name": "Elder Shen",
		"realm_index": 3,
		"age": 120.0,
		"cast_key": "ck_master",
		"location_id": "l1",
		"sect_id": "s1",
	}))
	db.put("people", _make_person("p_disc", {
		"name": "Disciple Han",
		"realm_index": 1,
		"age": 24.0,
		"master_id": "p_master",
		"cast_key": "ck_disc",
		"location_id": "l1",
		"sect_id": "s1",
	}))
	db.add("ties", {
		"a": "p_master",
		"b": "p_disc",
		"pin": {"su_do": "p_master"},
		"feud": {},
		"debt": {},
		"soft": {},
	})

	# Test both Native and Forced-GDScript paths.
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db_run: WorldDB = WorldDB.from_dict(db.to_dict(true), true, false)
		var seeded: Dictionary = _ArcEngine.seed_arc_for(db_run, gd, 4800, 9101, {
			"family": "mentor_betrayal",
			"target_id": "p_disc",
		})
		assert_ok(seeded, "mentor_betrayal seeded cleanly (force_gd=%s)" % str(force_gd))
		assert_eq(str(seeded["roles"]["lead_a"]), "p_master", "roles.lead_a is master")
		assert_eq(str(seeded["roles"]["lead_b"]), "p_disc", "roles.lead_b is disciple")

		# Stage 1 event: disciple MUST be actor and master MUST be target!
		var ev1: Dictionary = db_run.peek_record("events", str(seeded["event_id"]))
		assert_eq(str((ev1["people"] as Array)[0]), "p_disc", "Stage 1 chronicle people[0] is disciple")
		assert_eq(str((ev1["people"] as Array)[1]), "p_master", "Stage 1 chronicle people[1] is master")
		var d1: Dictionary = ev1["data"] as Dictionary
		assert_eq(str(d1.get("actor_id", "")), "p_disc", "Stage 1 data.actor_id is disciple")
		assert_eq(str(d1.get("target_id", "")), "p_master", "Stage 1 data.target_id is master")
		var sl1: Dictionary = (d1["prose"] as Dictionary)["slots"] as Dictionary
		assert_eq(str(sl1.get("actor", "")), "Disciple Han", "Stage 1 prose actor is Disciple Han (never Elder Shen)")
		assert_eq(str(sl1.get("target", "")), "Elder Shen", "Stage 1 prose target is Elder Shen")

		# Force-advance to Stage 3 (open renunciation) & Stage 4 (climax) and verify disciple stays actor.
		var arcs_rec: Dictionary = db_run.ensure_npc_arcs()
		var arc_d: Dictionary = (arcs_rec["active"] as Array)[0] as Dictionary
		arc_d["stage"] = 2
		arc_d["next_eligible_season"] = 4804
		db_run.put("world", arcs_rec)
		var tick3: Dictionary = _ArcEngine.tick_season(db_run, gd, 4812, 9101, {"year": 1203, "season": 0, "player_id": ""})
		assert_true(int(tick3["advanced"]) >= 1, "advanced mentor_betrayal to stage 3 (force_gd=%s)" % str(force_gd))
		var found_s3: bool = false
		for raw_eid in Array(tick3["event_ids"]):
			var ev3: Dictionary = db_run.peek_record("events", str(raw_eid))
			var d3: Dictionary = ev3.get("data", {}) as Dictionary
			if str(d3.get("family", "")) == "mentor_betrayal" and int(d3.get("stage", 0)) == 3:
				found_s3 = true
				assert_eq(str((ev3["people"] as Array)[0]), "p_disc", "Stage 3 chronicle people[0] is disciple")
				assert_eq(str((ev3["people"] as Array)[1]), "p_master", "Stage 3 chronicle people[1] is master")
				var sl3: Dictionary = (d3["prose"] as Dictionary)["slots"] as Dictionary
				assert_eq(str(sl3.get("actor", "")), "Disciple Han", "Stage 3 prose actor is Disciple Han")
				assert_eq(str(sl3.get("target", "")), "Elder Shen", "Stage 3 prose target is Elder Shen")
		assert_true(found_s3, "verified Stage 3 mentor_betrayal event (force_gd=%s)" % str(force_gd))

		# Verify betrayal memory payloads on master and disciple carry accurate roles and targets.
		var m_mems: Array = Array(db_run.peek_record("people", "p_master").get("memories", []))
		var d_mems: Array = Array(db_run.peek_record("people", "p_disc").get("memories", []))
		var master_has_bet: bool = false
		var disc_has_bet: bool = false
		for mm in m_mems:
			if mm is Dictionary and str((mm as Dictionary).get("kind", "")) == "betrayal":
				var mp: Dictionary = (mm as Dictionary).get("params", {}) as Dictionary
				assert_eq(str(mp.get("target", "")), "Disciple Han", "master betrayal memory names disciple")
				assert_eq(str(mp.get("actor_role", "")), "master_betrayed", "master role == master_betrayed")
				master_has_bet = true
		for dm in d_mems:
			if dm is Dictionary and str((dm as Dictionary).get("kind", "")) == "betrayal":
				var dp: Dictionary = (dm as Dictionary).get("params", {}) as Dictionary
				assert_eq(str(dp.get("target", "")), "Elder Shen", "disciple betrayal memory names master")
				assert_eq(str(dp.get("actor_role", "")), "disciple_renounced", "disciple role == disciple_renounced")
				disc_has_bet = true
		assert_true(master_has_bet and disc_has_bet, "both master and disciple recorded accurate betrayal memories")
	WorldSimBackend.force_gdscript = false


func test_c2b_relic_claim_records_exact_relic_name_once_no_stage3_4_duplicate() -> void:
	var gd: GameData = TestFixtures.game_data()
	var base_db := WorldDB.new()
	base_db.put("places", {"id": "l1", "name": "Starfall Vault"})
	base_db.put("items", {
		"id": "i_relic_99",
		"name": "Nine-Heavens Dragon Mirror",
		"kind": "artifact",
		"rarity": "legendary",
		"unique": true,
		"owner_id": "",
		"location_id": "l1",
	})
	base_db.put("people", _make_person("p_a", {
		"name": "Lin Zhen",
		"realm_index": 3,
		"cast_key": "ck_ra",
		"power": 900.0,
		"location_id": "l1",
	}))
	base_db.put("people", _make_person("p_b", {
		"name": "Su Qing",
		"realm_index": 3,
		"cast_key": "ck_rb",
		"power": 850.0,
		"location_id": "l1",
	}))

	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db: WorldDB = WorldDB.from_dict(base_db.to_dict(true), true, false)
		var seeded: Dictionary = _ArcEngine.seed_arc_for(db, gd, 4800, 9102, {
			"family": "relic_scramble",
			"target_id": "p_a",
			"secondary_id": "p_b",
			"place_id": "l1",
		})
		assert_ok(seeded, "relic_scramble seeded (force_gd=%s)" % str(force_gd))
		# Advance through stage 2 -> stage 3 -> stage 4 climax deterministically.
		var arcs_rec: Dictionary = db.ensure_npc_arcs()
		var arc_d: Dictionary = (arcs_rec["active"] as Array)[0] as Dictionary
		assert_eq(str(arc_d.get("item_id", "")), "i_relic_99", "arc resolved real relic item_id")
		assert_eq(str(arc_d.get("item_name", "")), "Nine-Heavens Dragon Mirror", "arc resolved real relic item_name")
		arc_d["stage"] = 2
		arc_d["stage_entered_season"] = 4800
		arc_d["next_eligible_season"] = 4804
		db.put("world", arcs_rec)

		# Tick at 4812 -> advances Stage 2 -> Stage 3 (must NOT double-record relic_claim!).
		var t3: Dictionary = _ArcEngine.tick_season(db, gd, 4812, 9102, {"year": 1203, "season": 0, "player_id": ""})
		assert_true(int(t3["advanced"]) >= 1, "advanced relic_scramble to stage 3")
		# If non-lethal at stage 3, advance to stage 4 climax!
		var arcs_after3: Dictionary = db.ensure_npc_arcs()
		if not (arcs_after3["active"] as Array).is_empty():
			var arc3: Dictionary = (arcs_after3["active"] as Array)[0] as Dictionary
			arc3["stage_entered_season"] = 4812
			arc3["next_eligible_season"] = 4815
			db.put("world", arcs_after3)
			var t4: Dictionary = _ArcEngine.tick_season(db, gd, 4824, 9102, {"year": 1206, "season": 0, "player_id": ""})
			assert_true(int(t4["resolved"]) >= 1, "resolved relic_scramble at stage 4 climax")

		var total_rc: int = 0
		var found_relic_name: String = ""
		var found_relic_id: String = ""
		for pid in ["p_a", "p_b"]:
			for raw_m in Array(db.peek_record("people", pid).get("memories", [])):
				if raw_m is Dictionary and str((raw_m as Dictionary).get("kind", "")) == "relic_claim":
					total_rc += 1
					var mp: Dictionary = (raw_m as Dictionary).get("params", {}) as Dictionary
					found_relic_name = str(mp.get("item_name", ""))
					found_relic_id = str(mp.get("item_id", ""))
		assert_eq(total_rc, 1, "relic_claim recorded EXACTLY ONCE across stage 3 + 4 (force_gd=%s)" % str(force_gd))
		assert_eq(found_relic_name, "Nine-Heavens Dragon Mirror", "relic_claim memory records exact relic item_name")
		assert_eq(found_relic_id, "i_relic_99", "relic_claim memory records exact relic item_id")
	WorldSimBackend.force_gdscript = false


func test_c2b_forged_relic_sets_signature_creation_and_life_ledger_and_branch_clan_guard() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Furnace Peak"})
	db.put("sects", {"id": "s1", "name": "Forge Sect", "treasury": 20000.0})
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s1"), "sect_id": "s1", "place_id": "l1"})
	# Fill dynamic_techniques_count to 128 so forge deterministically creates a forged_relic.
	var w_led: Dictionary = WorldLedgers.ensure(db)
	w_led["dynamic_techniques_count"] = _Milestones.MAX_DYNAMIC_TECHNIQUES_GLOBAL
	db.put("world", w_led)

	db.put("people", _make_person("p_smith", {
		"name": "Zhou Yan",
		"realm_index": 3,
		"cast_key": "ck_smith",
		"linh_thach": 4000.0,
		"agent": {"tier": 0, "sticky_tier": 0},
	}))
	var money := MoneyLedger.new(db)
	money.open_season()

	var st: Dictionary = _Milestones.start_milestone(db, "p_smith", _Milestones.KIND_FORGE_ART_OR_RELIC, 4800, 1200, 0, 3, {}, gd)
	assert_true(bool(st.get("started", false)), "forge milestone started")
	var res: Dictionary = _Milestones.resolve_milestone(db, "p_smith", 4803, 1200, 3, money, gd)
	assert_true(bool(res.get("resolved", false)), "forge milestone resolved")
	assert_eq(str(res.get("memory_kind", "")), "forged_relic", "resolved as forged_relic")

	var p_smith: Dictionary = db.peek_record("people", "p_smith")
	var sig_id: String = str(p_smith.get("signature_forged_item_id", ""))
	var sig_name: String = str(p_smith.get("signature_forged_item_name", ""))
	assert_true(sig_id != "", "signature_forged_item_id populated on person record")
	assert_true(sig_name != "", "signature_forged_item_name populated on person record (never none)")
	assert_true(sig_name.contains("Zhou"), "signature_forged_item_name incorporates founder surname")

	# Verify forged_relic memory payload carries exact item_id & item_name.
	var mem_has_name: bool = false
	for raw_m in Array(p_smith.get("memories", [])):
		if raw_m is Dictionary and str((raw_m as Dictionary).get("kind", "")) == "forged_relic":
			var mp: Dictionary = (raw_m as Dictionary).get("params", {}) as Dictionary
			assert_eq(str(mp.get("item_name", "")), sig_name, "forged_relic memory carries exact item_name")
			assert_eq(str(mp.get("item_id", "")), sig_id, "forged_relic memory carries exact item_id")
			mem_has_name = true
	assert_true(mem_has_name, "forged_relic memory verified")

	# Verify life_ledger recorded relic_forged with exact item_name.
	var ll: Array = Array(p_smith.get("life_ledger", []))
	var ll_has_forge: bool = false
	for raw_e in ll:
		if raw_e is Dictionary and str((raw_e as Dictionary).get("kind", "")) == "relic_forged":
			assert_eq(str((raw_e as Dictionary).get("item_name", "")), sig_name, "life_ledger relic_forged carries exact item_name")
			ll_has_forge = true
	assert_true(ll_has_forge, "life_ledger contains relic_forged entry")

	# Verify branch clan guard: if all 128 lineages are protected by living player, found_branch_clan MUST NOT set milestone_founded_clan = true!
	var db_cap := WorldDB.new()
	db_cap.put("places", {"id": "l1", "name": "Cloud Peak"})
	db_cap.put("people", _make_person("p_player", {"is_player": true, "alive": true, "realm_index": 3}))
	var lins_cap: Dictionary = _Lineages.ensure_store(db_cap)
	for i in _Lineages.MAX_LINEAGES:
		lins_cap["lin_blood_lock_%03d" % i] = {
			"id": "lin_blood_lock_%03d" % i,
			"name": "Locked %03d" % i,
			"kind": "blood",
			"founder_id": "p_player",
			"founded_year": 1200,
			"renown": 3,
			"renown_points": 300.0,
			"member_ids": ["p_player"],
		}
	db_cap.put("people", _make_person("p_no_clan", {"realm_index": 3, "cast_key": "ck_nc", "agent": {"tier": 0, "sticky_tier": 0}}))
	_Milestones.start_milestone(db_cap, "p_no_clan", _Milestones.KIND_FOUND_BRANCH_CLAN, 4800, 1200, 0, 3, {}, gd)
	var res_nc: Dictionary = _Milestones.resolve_milestone(db_cap, "p_no_clan", 4803, 1200, 3, null, gd)
	assert_true(bool(res_nc.get("resolved", false)), "capped branch clan resolves gracefully")
	assert_false(bool(db_cap.peek_record("people", "p_no_clan").get("milestone_founded_clan", false)), "milestone_founded_clan stays false when no Dao Lineage was created")
	assert_eq(str(db_cap.peek_record("people", "p_no_clan").get("dao_lineage_id", "")), "", "no fake dao_lineage_id attached")


func test_c2b_trait_and_memory_weighted_milestones_differentiate_archetypes_and_native_parity() -> void:
	var gd: GameData = TestFixtures.game_data()
	var kinds_cfg: Array = gd.npc_agency().get("milestone_kinds", []) as Array
	assert_eq(kinds_cfg.size(), 10, "npc_agency.json defines all 10 data-driven milestone kinds")
	assert_eq(_Milestones.ALL_KINDS.size(), 10, "NpcMilestones.ALL_KINDS exposes all 10 milestone kinds")

	var db := WorldDB.new()
	db.put("people", _make_person("p_nemesis", {
		"name": "Ác Đồ",
		"realm_index": 2,
		"sect_id": "s2",
	}))
	db.put("people", _make_person("p_veng", {
		"realm_index": 2,
		"sect_id": "s1",
		"sect_rank": "chap_su",
		"npc_traits": {"personality": ["vengeful", "wrathful", "warlike"], "gained": ["grudge"]},
		"memories": [
			{"yr": 1201, "s": 0, "kind": "betrayal", "ref_id": "e1", "params": {"betrayer_id": "p_nemesis"}},
			{"yr": 1202, "s": 1, "kind": "betrayal", "ref_id": "e2", "params": {"betrayer_id": "p_nemesis"}},
			{"yr": 1203, "s": 2, "kind": "sect_fall", "ref_id": "e3"},
		],
	}))
	db.put("people", _make_person("p_recl", {
		"realm_index": 2,
		"sect_id": "s1",
		"sect_rank": "chap_su",
		"npc_traits": {"personality": ["reclusive", "calm", "devout"], "gained": ["enlightened"]},
		"memories": [
			{"yr": 1201, "s": 0, "kind": "tribulation_scar", "ref_id": "e4"},
			{"yr": 1202, "s": 1, "kind": "seclusion_insight", "ref_id": "e5"},
		],
	}))
	db.put("people", _make_person("p_craft", {
		"realm_index": 2,
		"sect_id": "s1",
		"sect_rank": "chap_su",
		"npc_traits": {"personality": ["diligent", "patient"], "talent": ["alchemist", "refiner"]},
		"memories": [
			{"yr": 1201, "s": 0, "kind": "forged_relic", "ref_id": "e6"},
			{"yr": 1202, "s": 1, "kind": "relic_claim", "ref_id": "e7"},
		],
	}))

	var people_tbl: Dictionary = db.table_view("people")
	var pids := PackedStringArray(["p_veng", "p_recl", "p_craft"])
	var veng_counts: Dictionary = {}
	var recl_counts: Dictionary = {}
	var craft_counts: Dictionary = {}

	# Sample 200 deterministic seasons and verify BOTH archetype differentiation AND 100% C++ <-> GDScript bit-identity!
	for s_i in 200:
		var season_abs: int = 4800 + s_i
		WorldSimBackend.force_gdscript = false
		var nat_res: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(people_tbl, pids, season_abs, 1, 1.0, kinds_cfg)
		assert_false(nat_res.is_empty(), "native milestone_pick_kinds_batch returned results")
		var nat_chosen: Dictionary = nat_res["chosen_kinds"] as Dictionary

		for pid in pids:
			var gd_pick: String = _Milestones._pick_milestone_kind(db, people_tbl[pid] as Dictionary, pid, season_abs, 1, gd, 1.0)
			assert_eq(str(nat_chosen[pid]), gd_pick, "100%% C++ <-> GDScript parity for %s at s=%d" % [pid, season_abs])

		var vk: String = str(nat_chosen["p_veng"])
		var rk: String = str(nat_chosen["p_recl"])
		var ck: String = str(nat_chosen["p_craft"])
		veng_counts[vk] = int(veng_counts.get(vk, 0)) + 1
		recl_counts[rk] = int(recl_counts.get(rk, 0)) + 1
		craft_counts[ck] = int(craft_counts.get(ck, 0)) + 1

	var veng_avenge: int = int(veng_counts.get(_Milestones.KIND_AVENGE_FALLEN_KIN, 0))
	var recl_avenge: int = int(recl_counts.get(_Milestones.KIND_AVENGE_FALLEN_KIN, 0))
	var recl_contemplative: int = int(recl_counts.get(_Milestones.KIND_SECLUSION_TRIAL, 0)) + int(recl_counts.get(_Milestones.KIND_PILGRIMAGE_HOLY_PEAK, 0))
	var veng_contemplative: int = int(veng_counts.get(_Milestones.KIND_SECLUSION_TRIAL, 0)) + int(veng_counts.get(_Milestones.KIND_PILGRIMAGE_HOLY_PEAK, 0))
	var craft_making: int = int(craft_counts.get(_Milestones.KIND_FORGE_ART_OR_RELIC, 0)) + int(craft_counts.get(_Milestones.KIND_ALCHEMY_GRAND_CONCOCTION, 0))
	var veng_making: int = int(veng_counts.get(_Milestones.KIND_FORGE_ART_OR_RELIC, 0)) + int(veng_counts.get(_Milestones.KIND_ALCHEMY_GRAND_CONCOCTION, 0))

	assert_true(veng_avenge >= 70 and veng_avenge > recl_avenge * 4, "vengeful character strongly favors avenge_fallen_kin (%d vs %d)" % [veng_avenge, recl_avenge])
	assert_true(recl_contemplative >= 100 and recl_contemplative > veng_contemplative * 2, "reclusive character strongly favors seclusion_trial/pilgrimage_holy_peak (%d vs %d)" % [recl_contemplative, veng_contemplative])
	assert_true(craft_making >= 90 and craft_making > veng_making * 2, "craftsman character strongly favors forge/alchemy (%d vs %d)" % [craft_making, veng_making])


func test_c2b_life_ledger_v3_save_load_roundtrip_and_24_entry_cap() -> void:
	assert_eq(WorldDB.TABLES.size(), 22, "zero new WorldDB tables added for life_ledger")
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Azure Peak"})
	db.put("people", _make_person("p_led", {
		"name": "Han Li",
		"cast_key": "ck_han",
		"realm_index": 3,
		"location_id": "l1",
		"sect_id": "s1",
	}))

	# Append 30 entries (mix of high-importance relic_forged/death/arc_climax and lower-importance sect_join/milestone_climax).
	assert_true(_Memories.append_life_ledger(db, "p_led", {
		"y": 1205, "sn": 0, "kind": "relic_forged",
		"other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1",
		"item_name": "Han Crimson Jade Mirror", "detail": "forged_relic", "ev_id": "e_forge_1",
	}), "high-priority relic_forged appended")
	assert_true(_Memories.append_life_ledger(db, "p_led", {
		"y": 1210, "sn": 2, "kind": "lineage_founded",
		"other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1",
		"item_name": "", "detail": "Han Bloodline", "ev_id": "e_lin_1",
	}), "high-priority lineage_founded appended")
	for i in 28:
		assert_true(_Memories.append_life_ledger(db, "p_led", {
			"y": 1220 + i, "sn": i % 4, "kind": "sect_join" if (i % 2 == 0) else "milestone_climax",
			"other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1",
			"item_name": "", "detail": "beat_%d" % i, "ev_id": "e_ll_%d" % i,
		}), "entry %d appended" % i)

	var before_ll: Array = (db.peek_record("people", "p_led")["life_ledger"] as Array).duplicate(true)
	assert_eq(before_ll.size(), _Memories.MAX_LIFE_LEDGER, "life_ledger strictly capped at 24 entries")

	# High-importance entries (relic_forged, lineage_founded) MUST survive trimming!
	var kept_forge: bool = false
	var kept_lin: bool = false
	for e in before_ll:
		var ed: Dictionary = e as Dictionary
		if str(ed.get("kind", "")) == "relic_forged" and str(ed.get("item_name", "")) == "Han Crimson Jade Mirror":
			kept_forge = true
		if str(ed.get("kind", "")) == "lineage_founded" and str(ed.get("detail", "")) == "Han Bloodline":
			kept_lin = true
	assert_true(kept_forge and kept_lin, "cap trimming keeps highest-importance defining entries ahead of lower-importance entries")

	# Verify SAVE_VERSION = 3 compact positional array packing & lossless roundtrip on BOTH Native & Forced-GDScript!
	var packed: Dictionary = db.to_dict(true)
	var packed_ll: Array = (packed["tables"]["people"]["p_led"] as Dictionary)["life_ledger"] as Array
	assert_eq(packed_ll.size(), 24, "packed life_ledger has 24 rows")
	assert_true(packed_ll[0] is Array, "life_ledger packs as compact positional arrays in SAVE_VERSION = 3")

	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var restored: WorldDB = WorldDB.from_dict(packed.duplicate(true), true, false)
		var after_ll: Array = restored.peek_record("people", "p_led").get("life_ledger", []) as Array
		assert_eq(after_ll.size(), before_ll.size(), "restored life_ledger size matches (force_gd=%s)" % str(force_gd))
		assert_eq(
			JSON.stringify(after_ll, "", true, true),
			JSON.stringify(before_ll, "", true, true),
			"life_ledger v3 save/reload roundtrip is 100%% lossless (force_gd=%s)" % str(force_gd)
		)
	WorldSimBackend.force_gdscript = false


## Regression (P1 Claude): `avenge_fallen_kin` requires a real bereavement/slain-kin/betrayal
## memory with a living culprit `target_id` (both GDScript & Native C++), and cadence floor
## allows `< 0.10` (`0.02..2.0`).
func test_avenge_fallen_kin_gate_and_cadence_floor() -> void:
	var cfg: Dictionary = NpcMilestones._milestone_cfg(null)
	var cad: float = float(cfg.get("cadence_scale", 1.0))
	assert_true(cad >= 0.02 and cad < 0.10, "milestone_cadence_scale from npc_agency.json must honor <0.10 floor (got %.4f)" % cad)

	var db := WorldDB.new()
	db.put("places", {"id": "l_av", "name": "Thanh Khê", "region_id": "r1"})
	db.put("people", {
		"id": "p_peaceful", "name": "Peaceful", "alive": true, "realm_index": 2,
		"location_id": "l_av", "traits": ["vengeful", "wrathful", "grudge"],
		"memories": [],
	})
	db.put("people", {
		"id": "p_culprit", "name": "Ác Bá", "alive": true, "realm_index": 2,
		"location_id": "l_av", "power": 200.0,
	})
	db.put("people", {
		"id": "p_bereaved", "name": "Trương Hiếu", "alive": true, "realm_index": 2,
		"location_id": "l_av", "power": 400.0, "traits": ["vengeful", "wrathful", "grudge"],
		"memories": [{"yr": 1205, "s": 0, "kind": "kin_slain", "ref_id": "ev_slain", "params": {"killer_id": "p_culprit"}}],
	})

	# Neither GDScript nor Native may pick `avenge_fallen_kin` for `p_peaceful` (no real bereavement/culprit).
	var kinds_cfg: Array = cfg.get("milestone_kinds", []) as Array
	for sa in range(4800, 4830):
		var k_gd: String = NpcMilestones._pick_milestone_kind(db, db.peek_record("people", "p_peaceful"), "p_peaceful", sa, 1, null, 1.0)
		assert_true(k_gd != "avenge_fallen_kin", "GDScript must NEVER pick avenge_fallen_kin without real bereavement/culprit")
	var nat_pick: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(
		db.table_view("people"), PackedStringArray(["p_peaceful", "p_bereaved"]), 4810, 1, 1.0, kinds_cfg
	)
	if not nat_pick.is_empty():
		var ck: Dictionary = nat_pick.get("chosen_kinds", {}) as Dictionary
		assert_true(str(ck.get("p_peaceful", "")) != "avenge_fallen_kin", "Native C++ must NEVER pick avenge_fallen_kin without real culprit")
		var gd_b: String = NpcMilestones._pick_milestone_kind(db, db.peek_record("people", "p_bereaved"), "p_bereaved", 4810, 1, null, 1.0)
		assert_eq(str(ck.get("p_bereaved", "")), gd_b, "Native C++ and GDScript must pick identical milestone kind for bereaved NPC")

	# Culprit lookup resolves real killer_id, and intent target binds it cleanly.
	assert_eq(NpcMilestones._find_avenge_culprit(db, db.peek_record("people", "p_peaceful"), "p_peaceful"), "", "peaceful NPC has no avenge culprit")
	assert_eq(NpcMilestones._find_avenge_culprit(db, db.peek_record("people", "p_bereaved"), "p_bereaved"), "p_culprit", "bereaved NPC resolves real living killer_id")

	# Duplicate same-season `lineage_founded` entries deduplicate cleanly and preserve the real clan name.
	var p_lin: Dictionary = db.get_record("people", "p_bereaved")
	assert_true(NpcMemories.append_life_ledger_on_record(p_lin, {"y": 1210, "sn": 1, "kind": "lineage_founded", "detail": "founded_clan", "ev_id": "e1"}))
	assert_false(NpcMemories.append_life_ledger_on_record(p_lin, {"y": 1210, "sn": 1, "kind": "lineage_founded", "detail": "Trương Gia Chi Mạch", "ev_id": "e2"}))
	var ll_lin: Array = p_lin.get("life_ledger", []) as Array
	assert_eq(ll_lin.size(), 1, "same-season lineage_founded entries deduplicate to 1 row")
	assert_eq(str((ll_lin[0] as Dictionary).get("detail", "")), "Trương Gia Chi Mạch", "dedup upgrades generic detail to real lineage name")


# ---------------------------------------------------------------------------
# C3-B: Named Spouses/Betrayers via NpcColocationResolver, Lineage Kind in
# life_ledger.detail, Milestone Repeat Cap & Elder Rank Sync, Rising Prodigy
# Eligibility, and Dead-Cast Header Preservation (GDScript & Native C++).
# ---------------------------------------------------------------------------


func test_c3b_colocation_resolver_persists_named_spouse_and_betrayer_in_life_ledger() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 20)
	var coloc_script: GDScript = preload("res://src/gameplay/world/npc_colocation_resolver.gd")

	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var mode_lbl: String = "GDScript" if force_gd else "Native C++"

		# 1. End-to-end through NpcColocationResolver.resolve_season for marriage (dao_lu).
		var cfg_marry: Dictionary = gd.npc_agency().duplicate(true)
		cfg_marry["coloc_prob_min"] = 1.0
		cfg_marry["coloc_prob_max"] = 1.0
		cfg_marry["coloc_outcome_weights_by_hook"] = {
			"courtship": {"lethal": 0.0, "spar": 0.0, "bond": 1.0, "trade": 0.0},
		}
		var married_found: bool = false
		for attempt in 40:
			var db_m := WorldDB.new()
			db_m.put("places", {"id": "l1", "name": "Azure Peak"})
			db_m.put("sects", {"id": "s1", "name": "Azure Sect"})
			db_m.ensure_npc_arcs()
			db_m.put("people", _make_person("p_bride", {
				"name": "Lâm Tuyết Nhi",
				"gender": "female",
				"age": 24.0,
				"cast_key": "ck_bride",
				"realm_index": 2,
				"sect_id": "s1",
				"location_id": "l1",
				"agent": {"tier": 0, "sticky_tier": 0},
			}))
			db_m.put("people", _make_person("p_groom", {
				"name": "Hàn Lập",
				"gender": "male",
				"age": 26.0,
				"cast_key": "ck_groom",
				"realm_index": 2,
				"sect_id": "s1",
				"location_id": "l1",
				"agent": {"tier": 0, "sticky_tier": 0},
			}))
			var arrs_m: Array = [
				{"pid": "p_bride", "origin_id": "l0", "dest_id": "l1", "goal_id": "seek_master_or_dao_lu", "hook_kind": "courtship", "dest_ref_id": "p_groom"},
				{"pid": "p_groom", "origin_id": "l0", "dest_id": "l1", "goal_id": "seek_master_or_dao_lu", "hook_kind": "courtship", "dest_ref_id": "p_bride"},
			]
			coloc_script.resolve_season(db_m, gd, 4800 + attempt, 7700 + attempt, arrs_m, null, null, cfg_marry)
			var ll_b: Array = db_m.peek_record("people", "p_bride").get("life_ledger", []) as Array
			var ll_g: Array = db_m.peek_record("people", "p_groom").get("life_ledger", []) as Array
			for raw_e in ll_b:
				var e: Dictionary = raw_e as Dictionary
				if str(e.get("kind", "")) == "marriage":
					assert_eq(str(e.get("other_id", "")), "p_groom", "%s: bride marriage ledger stores real other_id" % mode_lbl)
					assert_eq(str(e.get("other_name", "")), "Hàn Lập", "%s: bride marriage ledger stores real other_name" % mode_lbl)
					married_found = true
					break
			if married_found:
				var groom_ok: bool = false
				for raw_eg in ll_g:
					var eg: Dictionary = raw_eg as Dictionary
					if str(eg.get("kind", "")) == "marriage":
						assert_eq(str(eg.get("other_id", "")), "p_bride", "%s: groom marriage ledger stores real other_id" % mode_lbl)
						assert_eq(str(eg.get("other_name", "")), "Lâm Tuyết Nhi", "%s: groom marriage ledger stores real other_name" % mode_lbl)
						groom_ok = true
						break
				assert_true(groom_ok, "%s: groom also received named marriage ledger entry" % mode_lbl)
				break
		assert_true(married_found, "%s: NpcColocationResolver produced named dao_lu marriage in life_ledger" % mode_lbl)

		# 2. End-to-end through NpcColocationResolver.resolve_season for betrayal (coloc_rivalry_spark -> coloc_betrayal).
		var cfg_bet: Dictionary = gd.npc_agency().duplicate(true)
		cfg_bet["coloc_prob_min"] = 1.0
		cfg_bet["coloc_prob_max"] = 1.0
		cfg_bet["coloc_outcome_weights_by_hook"] = {
			"sect_duty": {"lethal": 0.0, "spar": 0.0, "bond": 0.0, "trade": 1.0},
		}
		var betrayal_found: bool = false
		for attempt in 60:
			var db_b := WorldDB.new()
			db_b.put("places", {"id": "l1", "name": "Azure Peak"})
			db_b.put("sects", {"id": "s1", "name": "Azure Sect"})
			db_b.ensure_npc_arcs()
			db_b.put("people", _make_person("p_bet_a", {
				"name": "Trần Minh",
				"cast_key": "ck_bet_a",
				"realm_index": 2,
				"sect_id": "s1",
				"location_id": "l1",
				"agent": {"tier": 0, "sticky_tier": 0},
			}))
			db_b.put("people", _make_person("p_bet_b", {
				"name": "Lục Vô Song",
				"cast_key": "ck_bet_b",
				"realm_index": 2,
				"sect_id": "s1",
				"location_id": "l1",
				"agent": {"tier": 0, "sticky_tier": 0},
			}))
			Ties.write_soft(gd, db_b, "p_bet_a", "p_bet_b", "friend", 50, 4899 + attempt)
			var arrs_b: Array = [
				{"pid": "p_bet_a", "origin_id": "l0", "dest_id": "l1", "goal_id": "serve_sect", "hook_kind": "sect_duty", "dest_ref_id": "p_bet_b"},
				{"pid": "p_bet_b", "origin_id": "l0", "dest_id": "l1", "goal_id": "serve_sect", "hook_kind": "sect_duty", "dest_ref_id": "p_bet_a"},
			]
			coloc_script.resolve_season(db_b, gd, 4900 + attempt, 8800 + attempt, arrs_b, null, null, cfg_bet)
			var ll_a: Array = db_b.peek_record("people", "p_bet_a").get("life_ledger", []) as Array
			var ll_b2: Array = db_b.peek_record("people", "p_bet_b").get("life_ledger", []) as Array
			for raw_e in ll_a:
				var e: Dictionary = raw_e as Dictionary
				if str(e.get("kind", "")) == "betrayal":
					assert_eq(str(e.get("other_id", "")), "p_bet_b", "%s: actor A betrayal ledger stores real other_id" % mode_lbl)
					assert_eq(str(e.get("other_name", "")), "Lục Vô Song", "%s: actor A betrayal ledger stores real other_name" % mode_lbl)
					betrayal_found = true
					break
			if betrayal_found:
				var b_ok: bool = false
				for raw_eb in ll_b2:
					var eb: Dictionary = raw_eb as Dictionary
					if str(eb.get("kind", "")) == "betrayal":
						assert_eq(str(eb.get("other_id", "")), "p_bet_a", "%s: actor B betrayal ledger stores real other_id" % mode_lbl)
						assert_eq(str(eb.get("other_name", "")), "Trần Minh", "%s: actor B betrayal ledger stores real other_name" % mode_lbl)
						b_ok = true
						break
				assert_true(b_ok, "%s: actor B also received named betrayal ledger entry" % mode_lbl)
				break
		assert_true(betrayal_found, "%s: NpcColocationResolver produced named betrayal in life_ledger" % mode_lbl)

	WorldSimBackend.force_gdscript = false


func test_c3b_lineage_founded_stores_lineage_kind_in_life_ledger_detail() -> void:
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak"})
	db.put("sects", {"id": "s1", "name": "Azure Sect"})
	db.put("people", _make_person("p_blood_f", {"name": "Mộ Dung Thanh", "cast_key": "ck_bf", "realm_index": 3}))
	db.put("people", _make_person("p_sumon_f", {"name": "Bạch Vân Tử", "cast_key": "ck_sf", "realm_index": 3}))

	_Lineages.register_lineage(db, "p_blood_f", _Lineages.KIND_BLOOD, "Mộ Dung Thế Gia", 1215, "s1", 25.0, true, 1)
	_Lineages.register_lineage(db, "p_sumon_f", _Lineages.KIND_SU_MON, "Bạch Vân Nhất Mạch", 1216, "s1", 25.0, true, 2)

	var ll_blood: Array = db.peek_record("people", "p_blood_f").get("life_ledger", []) as Array
	var ll_sumon: Array = db.peek_record("people", "p_sumon_f").get("life_ledger", []) as Array
	assert_eq(ll_blood.size(), 1, "blood lineage founder has 1 life_ledger entry")
	assert_eq(ll_sumon.size(), 1, "su_mon lineage founder has 1 life_ledger entry")
	assert_true(str((ll_blood[0] as Dictionary).get("detail", "")).begins_with("blood:"), "blood lineage_founded stores 'blood:' in life_ledger.detail (got '%s')" % str((ll_blood[0] as Dictionary).get("detail", "")))
	assert_true(str((ll_sumon[0] as Dictionary).get("detail", "")).begins_with("su_mon:"), "su_mon lineage_founded stores 'su_mon:' in life_ledger.detail (got '%s')" % str((ll_sumon[0] as Dictionary).get("detail", "")))

	# Also verify NpcMemories.record_memory fallback stores lineage_kind ("blood" vs "su_mon") in detail.
	db.put("people", _make_person("p_mem_bl", {"name": "Tiêu Viêm", "cast_key": "ck_mbl", "realm_index": 2}))
	db.put("people", _make_person("p_mem_sm", {"name": "Dược Lão", "cast_key": "ck_msm", "realm_index": 3}))
	_Memories.record_memory(db, "p_mem_bl", "founded_clan", "e_mbl", "mem.founded_clan", {"lineage_parts": {"kind": "blood", "founder": "Tiêu"}}, 1220, 0)
	_Memories.record_memory(db, "p_mem_sm", "founded_clan", "e_msm", "mem.founded_clan", {"lineage_kind": "su_mon", "lineage_name": "Dược Trần Sư Môn"}, 1221, 1)
	var det_mbl: String = str((db.peek_record("people", "p_mem_bl")["life_ledger"] as Array)[0].get("detail", ""))
	var det_msm: String = str((db.peek_record("people", "p_mem_sm")["life_ledger"] as Array)[0].get("detail", ""))
	assert_eq(det_mbl, "blood", "record_memory founded_clan stores 'blood' in life_ledger.detail")
	assert_eq(det_msm, "su_mon:Dược Trần Sư Môn", "record_memory su_mon stores 'su_mon:<name>' in life_ledger.detail")


func test_c3b_milestone_repeat_cap_and_claim_sect_elder_seat_rank_sync() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = _Milestones._milestone_cfg(gd)
	var kinds_cfg: Array = cfg["milestone_kinds"] as Array

	# 1. Per-kind repeat cap (<= 2 per lifetime) enforced identically in BOTH GDScript and Native C++!
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Azure Peak"})
	db.put("sects", {"id": "s1", "name": "Azure Sect"})
	db.put("people", _make_person("p_cap", {
		"name": "Hàn Thanh",
		"realm_index": 2,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"npc_traits": {"personality": ["reclusive", "calm", "patient"], "gained": []},
		"agent": {
			"tier": 0,
			"sticky_tier": 2,
			"milestone_counts": {
				_Milestones.KIND_SECLUSION_TRIAL: 2,
				_Milestones.KIND_RUIN_PILGRIMAGE: 2,
			},
		},
	}))
	var people_tbl: Dictionary = db.table_view("people")
	var pids := PackedStringArray(["p_cap"])
	for s_i in 60:
		var sa: int = 5000 + s_i
		var k_gd: String = _Milestones._pick_milestone_kind(db, people_tbl["p_cap"] as Dictionary, "p_cap", sa, 1, gd, 1.0)
		assert_true(k_gd != _Milestones.KIND_SECLUSION_TRIAL, "GDScript never picks capped seclusion_trial (count=2)")
		assert_true(k_gd != _Milestones.KIND_RUIN_PILGRIMAGE, "GDScript never picks capped ruin_pilgrimage (count=2)")
		var nat_pk: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(people_tbl, pids, sa, 1, 1.0, kinds_cfg)
		assert_false(nat_pk.is_empty(), "native milestone_pick_kinds_batch succeeded")
		assert_eq(str((nat_pk["chosen_kinds"] as Dictionary)["p_cap"]), k_gd, "Native C++ <-> GDScript repeat-cap parity at s=%d" % sa)

	# 2. When ALL eligible kinds reach 2 completions, picker returns "" (strict <= 2 per kind per lifetime).
	var all_capped := {}
	for k in _Milestones.ALL_KINDS:
		all_capped[k] = 2
	(db.peek_record("people", "p_cap")["agent"] as Dictionary)["milestone_counts"] = all_capped
	var k_none_gd: String = _Milestones._pick_milestone_kind(db, people_tbl["p_cap"] as Dictionary, "p_cap", 5100, 1, gd, 1.0)
	assert_eq(k_none_gd, "", "GDScript returns '' when all milestone kinds reached lifetime cap of 2")
	var nat_none: Dictionary = WorldSimBackend.milestone_pick_kinds_batch(people_tbl, pids, 5100, 1, 1.0, kinds_cfg)
	assert_eq(str((nat_none["chosen_kinds"] as Dictionary)["p_cap"]), "", "Native C++ returns '' when all milestone kinds reached lifetime cap of 2")

	# 3. claim_sect_elder_seat promotes a noi_mon active sect member cleanly to truong_lao (and increments milestone_counts)!
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var db_e := WorldDB.new()
		db_e.put("places", {"id": "l1", "name": "Azure Peak"})
		db_e.put("sects", {"id": "s1", "name": "Azure Sect"})
		db_e.put("people", _make_person("p_claim", {
			"name": "Lý Thanh Phong",
			"realm_index": 3,
			"sect_id": "s1",
			"sect_rank": "noi_mon",
			"power": 5000.0,
			"agent": {"tier": 0, "sticky_tier": 2},
		}))
		db_e.put("people", _make_person("p_old_elder", {
			"name": "Tôn Trưởng Lão",
			"realm_index": 1,
			"sect_id": "s1",
			"sect_rank": "truong_lao",
			"power": 100.0,
		}))
		var promoted: bool = false
		for sa_off in 20:
			var sa0: int = 5200 + sa_off * 10
			db_e.peek_record("people", "p_claim")["sect_rank"] = "noi_mon"
			_Milestones.start_milestone(db_e, "p_claim", _Milestones.KIND_CLAIM_SECT_ELDER_SEAT, sa0, 1300 + sa_off, 0, 3, {}, gd)
			var r_out: Dictionary = _Milestones.resolve_milestone(db_e, "p_claim", sa0 + 3, 1300 + sa_off, 3, null, gd)
			if str(r_out.get("outcome", "")) == "usurped_elder":
				assert_eq(str(db_e.peek_record("people", "p_claim").get("sect_rank", "")), "truong_lao", "claim_sect_elder_seat promotes noi_mon directly to truong_lao (force_gd=%s)" % str(force_gd))
				var mc_e: Dictionary = (db_e.peek_record("people", "p_claim")["agent"] as Dictionary).get("milestone_counts", {}) as Dictionary
				assert_true(int(mc_e.get(_Milestones.KIND_CLAIM_SECT_ELDER_SEAT, 0)) >= 1, "milestone_counts incremented on completion")
				promoted = true
				break
		assert_true(promoted, "claim_sect_elder_seat succeeded and promoted sect_rank to truong_lao (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c3b_rising_foundation_prodigy_ledger_eligibility_and_dead_cast_header_preservation() -> void:
	# 1. Rising Foundation prodigy (realm == 1, potential >= 0.72 / is_prodigy / active arc / active milestone) is eligible,
	#    while generic Luyện Khí (realm == 0) and stagnant Trúc Cơ (realm == 1, potential < 0.72) farmers stay excluded!
	var p_prodigy := {"id": "p_prod", "alive": true, "realm_index": 1, "potential": 0.78}
	var p_is_prod := {"id": "p_ispr", "alive": true, "realm_index": 1, "is_prodigy": true}
	var p_arc_fnd := {"id": "p_arcf", "alive": true, "realm_index": 1, "agent": {"tier": 2, "arc_id": "arc_1"}}
	var p_ms_fnd := {"id": "p_msf", "alive": true, "realm_index": 1, "agent": {"tier": 2, "milestone": {"kind": "seclusion_trial"}}}
	var p_farmer_lk := {"id": "p_flk", "alive": true, "realm_index": 0, "potential": 0.90}
	var p_farmer_tc := {"id": "p_ftc", "alive": true, "realm_index": 1, "potential": 0.45}

	assert_true(_Memories.is_life_ledger_eligible(p_prodigy), "realm==1 with potential>=0.72 is life_ledger eligible")
	assert_true(_Memories.is_life_ledger_eligible(p_is_prod), "realm==1 with is_prodigy==true is life_ledger eligible")
	assert_true(_Memories.is_life_ledger_eligible(p_arc_fnd), "realm==1 active arc participant is life_ledger eligible")
	assert_true(_Memories.is_life_ledger_eligible(p_ms_fnd), "realm==1 active milestone participant is life_ledger eligible")
	assert_false(_Memories.is_life_ledger_eligible(p_farmer_lk), "generic Luyện Khí (realm==0) stays excluded from life_ledger")
	assert_false(_Memories.is_life_ledger_eligible(p_farmer_tc), "stagnant ordinary Trúc Cơ (realm==1, potential<0.72) stays excluded")

	# 2. Dead cast record carrying life_ledger preserves npc_traits.personality, milestone_founded_clan,
	#    and signature_forged_item_name across cast_compacted AND SAVE_VERSION = 3 save/load roundtrip!
	var pruning_script: GDScript = preload("res://src/gameplay/world/world_ticker_pruning.gd")
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Azure Peak"})
	db.put("people", {
		"id": "p_dead_legend",
		"name": "Cố Trường Thanh",
		"alive": false,
		"is_player": false,
		"is_beast": false,
		"cast_key": "ck_co",
		"fixed": true,
		"created_by": "cast",
		"realm_index": 3,
		"death_year": 1220,
		"npc_traits": {"personality": ["ambitious", "loyal", "calm"], "gained": [], "fate": []},
		"milestone_founded_clan": true,
		"signature_forged_item_name": "Co Azure Lotus Blade",
		"agent": {"state": "IDLE", "tier": 0},
		"techniques": {"t1": {}},
		"tree_nodes": [1, 2, 3],
		"life_ledger": [
			{"y": 1208, "sn": 1, "kind": "lineage_founded", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "blood:Cố Gia Chi Mạch", "ev_id": "e_lin"},
			{"y": 1212, "sn": 2, "kind": "relic_forged", "other_id": "", "other_name": "", "place_id": "l1", "sect_id": "s1", "item_name": "Co Azure Lotus Blade", "detail": "forged_relic", "ev_id": "e_rel"},
		],
	})
	var slimmed: int = pruning_script.compact_dead_cast_records(db, 1260, 30, {})
	assert_eq(slimmed, 1, "dead legend cast record was cast-compacted")
	var rec: Dictionary = db.peek_record("people", "p_dead_legend")
	assert_true(bool(rec.get("cast_compacted", false)), "dead legend marked cast_compacted=true")
	assert_false(rec.has("tree_nodes"), "heavy tree_nodes stripped on dead legend")
	assert_true(rec.get("npc_traits") is Dictionary, "dead legend preserved npc_traits")
	assert_eq(Array((rec["npc_traits"] as Dictionary).get("personality", [])), ["ambitious", "loyal", "calm"], "dead legend preserved personality traits")
	assert_true(bool(rec.get("milestone_founded_clan", false)), "dead legend preserved milestone_founded_clan == true")
	assert_eq(str(rec.get("signature_forged_item_name", "")), "Co Azure Lotus Blade", "dead legend preserved signature_forged_item_name")

	# Verify SAVE_VERSION = 3 save/load roundtrip preserves all three on BOTH Native C++ and GDScript!
	var snap: Dictionary = db.to_dict(true)
	for force_gd in [false, true]:
		WorldSimBackend.force_gdscript = force_gd
		var rel: WorldDB = WorldDB.from_dict(snap.duplicate(true), true, false)
		var r2: Dictionary = rel.peek_record("people", "p_dead_legend")
		assert_eq(Array((r2.get("npc_traits", {}) as Dictionary).get("personality", [])), ["ambitious", "loyal", "calm"], "roundtrip preserved personality traits (force_gd=%s)" % str(force_gd))
		assert_true(bool(r2.get("milestone_founded_clan", false)), "roundtrip preserved milestone_founded_clan (force_gd=%s)" % str(force_gd))
		assert_eq(str(r2.get("signature_forged_item_name", "")), "Co Azure Lotus Blade", "roundtrip preserved signature_forged_item_name (force_gd=%s)" % str(force_gd))
	WorldSimBackend.force_gdscript = false


func test_c9b_forged_art_ledger_separation_seclusion_tu_vi_and_divorced_cap_immutability() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Thiên Bảo Trai"})
	db.put("sects", {"id": "s1", "name": "Tùng Đào Cung"})
	db.put("people", _make_person("p_art", {
		"name": "Giáp Tân Mai", "is_special_cast": true, "cast_key": "giap_tan_mai",
		"realm_index": 1, "stage": 0, "tu_vi": 0.0, "sect_id": "s1",
	}))

	# 1. Technique (`forged_art`) mirrors to `life_ledger` kind `"forged_art"`, NEVER `"relic_forged"` (#3b(c)).
	_Memories.record_memory(
		db, "p_art", "forged_art", "e_art1", "mem.forged_art",
		{"item_name": "Giáp Radiant Lotus Sabre Form", "creation_kind": "art"}, 1211, 2
	)
	var ll_art: Array = Array(db.peek_record("people", "p_art").get("life_ledger", []))
	assert_eq(ll_art.size(), 1, "forged_art recorded into life_ledger")
	assert_eq(str((ll_art[0] as Dictionary).get("kind", "")), "forged_art", "technique uses forged_art ledger kind (not relic_forged)")

	# 2. Marriage + widowed + divorced entries are NEVER evicted past MAX_LIFE_LEDGER = 24 (#3a).
	_Memories.append_life_ledger(db, "p_art", {
		"y": 1200, "sn": 0, "kind": "marriage", "other_id": "p_sp1", "other_name": "Spouse One", "ev_id": "e_m1",
	})
	_Memories.append_life_ledger(db, "p_art", {
		"y": 1220, "sn": 1, "kind": "widowed", "other_id": "p_sp1", "other_name": "Spouse One", "ev_id": "e_w1",
	})
	_Memories.append_life_ledger(db, "p_art", {
		"y": 1225, "sn": 0, "kind": "marriage", "other_id": "p_sp2", "other_name": "Spouse Two", "ev_id": "e_m2",
	})
	_Memories.append_life_ledger(db, "p_art", {
		"y": 1230, "sn": 2, "kind": "divorced", "other_id": "p_sp2", "other_name": "Spouse Two", "detail": "betrayed", "ev_id": "e_d2",
	})
	for idx in 30:
		_Memories.append_life_ledger(db, "p_art", {
			"y": 1235 + idx, "sn": idx % 4, "kind": "arc_climax", "other_id": "p_x%d" % idx, "ev_id": "e_a%d" % idx,
		})
	var ll_after: Array = Array(db.peek_record("people", "p_art").get("life_ledger", []))
	assert_eq(ll_after.size(), _Memories.MAX_LIFE_LEDGER, "life_ledger stays capped at 24")
	var kept_kinds: Dictionary = {}
	for e_v in ll_after:
		kept_kinds[str((e_v as Dictionary).get("kind", ""))] = int(kept_kinds.get(str((e_v as Dictionary).get("kind", "")), 0)) + 1
	assert_eq(int(kept_kinds.get("marriage", 0)), 2, "both marriages preserved under cap")
	assert_eq(int(kept_kinds.get("widowed", 0)), 1, "widowed beat NEVER evicted under 24-entry cap")
	assert_eq(int(kept_kinds.get("divorced", 0)), 1, "divorced beat NEVER evicted under 24-entry cap")

	# 3. KIND_SECLUSION_TRIAL grants real tu_vi progress and tags barrier_progress (#3b(e)).
	var db_s := WorldDB.new()
	db_s.put("places", {"id": "l1", "name": "Dạ Quang Môn"})
	db_s.put("sects", {"id": "s1", "name": "Dạ Quang Môn"})
	var got_insight: bool = false
	for seed_off in 20:
		var pid_s: String = "p_sec_%d" % seed_off
		db_s.put("people", _make_person(pid_s, {
			"name": "Hùng %d" % seed_off, "realm_index": 1, "stage": 0, "tu_vi": 0.0,
			"agent": {"tier": 0, "sticky_tier": 2, "milestone": {"kind": _Milestones.KIND_SECLUSION_TRIAL, "place_id": "l1", "resolve_season": 4840}},
		}))
		var res_s: Dictionary = _Milestones.resolve_milestone(db_s, pid_s, 4840, 1210, 0, null, gd)
		if str(res_s.get("outcome", "")) == "seclusion_insight":
			got_insight = true
			assert_true(float(db_s.peek_record("people", pid_s).get("tu_vi", 0.0)) > 0.0, "seclusion_insight grants real tu_vi progress")
			var ev_s: Dictionary = db_s.peek_record("events", str(res_s.get("event_id", "")))
			var sl_s: Dictionary = ((ev_s.get("data", {}) as Dictionary).get("prose", {}) as Dictionary).get("slots", {}) as Dictionary
			assert_true(str(sl_s.get("barrier_progress", "")) in ["partial_insight", "stage_advance"], "seclusion_insight tags barrier_progress")
			break
	assert_true(got_insight, "at least one seclusion_trial resolved with seclusion_insight")


