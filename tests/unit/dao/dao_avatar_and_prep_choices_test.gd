extends DaoTestSuite
## Unit & integration tests for Track C Lane C2:
## - Additive SAVE_VERSION = 3 Character fields (`avatar_way_id`, `prep_choice_presets`,
##   `stored_jade_art`, `si_chosen_tag`) omitted when empty + round-trip & validation;
## - R15b Fifth Dao via Phân Thân capstone *The Avatar Walks* (`max_ways`, `glimpse_slot_key`,
##   `can_glimpse`, EventValidator/EventResolver/GameSession `"avatar"` slot, 0.5× stat scaling
##   across all 3 StatSheet paths, GameQuery.dao_ways, Advisor, WayGraphView & WayGlimpseModal);
## - R8 Pre-Fight Preparation Choices (`DaoWay.available_prep_choices`, `GameSession` actions,
##   `GameQuery.prep_choices`, `Advisor.recommend_prep_choices`, `FightScreen` R8 overlay UI)
##   plus R30 `max_guards_per_art` & R37 `set_si_chosen_tag`.

static var _gd: GameData
static var _tree: DaoDoTree


static func _data() -> GameData:
	if _gd == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 12
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd = gd
		_tree = TestFixtures.tree()
	return _gd


func _make_session(seed_v: int = 315) -> GameSession:
	var g: GameData = _data()
	var s: GameSession = TestFixtures.cached_session(
		315,
		{"mode": "roll", "name": "Lâm Hóa Thân", "gender": "male", "origin": "tan_tu"},
		g
	)
	assert_true(s != null and s.player != null, "cached_session ok")
	s.seed_value = seed_v
	s.pending_event = {}
	s.pending_way_glimpse = {}
	s.player.realm_index = 4
	s.player.stage = 0
	s.player.tree_points = 80
	s.player.linh_can.elements = {"kim": 60.0, "moc": 60.0, "thuy": 60.0, "hoa": 60.0, "tho": 60.0}
	s.player.ways_unlocked = []
	s.player.way_nodes_open = {}
	s.player.way_glimpses_used = {}
	s.player.avatar_way_id = ""
	s.player.prep_choice_presets = {}
	s.player.stored_jade_art = ""
	s.player.si_chosen_tag = ""
	s.sync_player()
	return s


static func _find_node_by_effect(gd: GameData, way_id: String, effect_name: String) -> int:
	for nv in DaoWay.way_nodes(gd, way_id):
		var nd: Dictionary = nv as Dictionary
		if str(nd.get("effect", "")) == effect_name:
			return int(nd.get("id", -1))
	return -1


static func _open_way_with_effects(c: Character, gd: GameData, way_id: String, effect_names: Array) -> void:
	if not c.ways_unlocked.has(way_id):
		c.ways_unlocked.append(way_id)
	var arr: Array = Array(c.way_nodes_open.get(way_id, [0])).duplicate()
	if not arr.has(0):
		arr.push_front(0)
	for eff in effect_names:
		var nid: int = _find_node_by_effect(gd, way_id, str(eff))
		if nid >= 0 and not arr.has(nid):
			arr.append(nid)
	c.way_nodes_open[way_id] = arr


func test_character_additive_fields_compact_roundtrip_and_validation() -> void:
	# 1. Default empty fields are omitted from to_dict() on BOTH player and NPC
	for is_p in [true, false]:
		var c := Character.new()
		c.id = "p_c2_%s" % str(is_p)
		c.name = "Thử Nghiệm"
		c.is_player = is_p
		var d: Dictionary = c.to_dict()
		assert_eq(Character.validate_dict(d), "", "default valid")
		for k in ["avatar_way_id", "prep_choice_presets", "stored_jade_art", "si_chosen_tag"]:
			assert_false(d.has(k), "empty '%s' omitted when is_player=%s" % [k, str(is_p)])

	# 2. Populated fields round-trip cleanly through JSON + from_dict() including "avatar" glimpse key
	var p := Character.new()
	p.id = "p_c2_full"
	p.name = "Hóa Thân Chủ"
	p.is_player = true
	p.way_glimpses_used = {"1": true, "2": true, "3": true, "4": true, "avatar": true}
	p.avatar_way_id = "kiem"
	p.prep_choice_presets = {
		"ti_webs": 3,
		"vuc_rules": ["bright_ground", "heavy_air"],
		"luan_hoi_path": "2",
	}
	p.stored_jade_art = "art_azure_slash"
	p.si_chosen_tag = "sword"
	var raw: Dictionary = p.to_dict()
	assert_eq(Character.validate_dict(raw), "", "populated passes validate_dict")
	assert_eq(raw.get("avatar_way_id", ""), "kiem")
	assert_eq(raw.get("stored_jade_art", ""), "art_azure_slash")
	assert_eq(raw.get("si_chosen_tag", ""), "sword")
	assert_true(Dictionary(raw.get("way_glimpses_used", {})).get("avatar", false), "avatar glimpse key serialized")

	var parsed: Dictionary = JSON.parse_string(JSON.stringify(raw, "", false, true))
	assert_eq(Character.validate_dict(parsed), "", "JSON parsed passes validate_dict")
	var restored: Character = Character.from_dict(parsed)
	assert_eq(restored.avatar_way_id, "kiem")
	assert_eq(restored.stored_jade_art, "art_azure_slash")
	assert_eq(restored.si_chosen_tag, "sword")
	assert_true(bool(restored.way_glimpses_used.get("avatar", false)), "avatar glimpse key restored")
	assert_eq(typeof(restored.prep_choice_presets["ti_webs"]), TYPE_INT, "JSON float coerced back to int")
	assert_eq(restored.prep_choice_presets["ti_webs"], 3)
	assert_eq(restored.prep_choice_presets["vuc_rules"], ["bright_ground", "heavy_air"])
	assert_eq(restored.prep_choice_presets["luan_hoi_path"], "2")

	# 3. Malformed field types are rejected by validate_dict()
	var bad_av: Dictionary = raw.duplicate(true)
	bad_av["avatar_way_id"] = 42
	assert_true(Character.validate_dict(bad_av) != "", "non-String avatar_way_id rejected")

	var bad_jade: Dictionary = raw.duplicate(true)
	bad_jade["stored_jade_art"] = ["x"]
	assert_true(Character.validate_dict(bad_jade) != "", "non-String stored_jade_art rejected")

	var bad_si: Dictionary = raw.duplicate(true)
	bad_si["si_chosen_tag"] = {}
	assert_true(Character.validate_dict(bad_si) != "", "non-String si_chosen_tag rejected")

	var bad_pcp: Dictionary = raw.duplicate(true)
	bad_pcp["prep_choice_presets"] = "not_a_dict"
	assert_true(Character.validate_dict(bad_pcp) != "", "non-Dictionary prep_choice_presets rejected")

	var bad_pcp_val: Dictionary = raw.duplicate(true)
	(bad_pcp_val["prep_choice_presets"] as Dictionary)["ti_webs"] = {"nested": 1}
	assert_true(Character.validate_dict(bad_pcp_val) != "", "nested dict in prep_choice_presets rejected")


func test_r15b_fifth_dao_glimpse_event_pipeline_and_save_load() -> void:
	var s: GameSession = _make_session(401)
	var gd: GameData = s.gd

	# 1. With 4 normal Ways unlocked and realms 1..4 spent (NO The Avatar Walks), 5th glimpse is blocked
	s.player.ways_unlocked = ["phan_than", "hoa", "moc", "tho"]
	s.player.way_nodes_open = {"phan_than": [0], "hoa": [0], "moc": [0], "tho": [0]}
	s.player.way_glimpses_used = {"1": true, "2": true, "3": true, "4": true}
	s.sync_player()
	assert_false(DaoWay.has_avatar_fifth_dao(s.player, gd), "no Avatar Walks yet")
	assert_eq(DaoWay.max_ways(s.player, gd), 4, "base cap is 4 Ways")
	assert_eq(DaoWay.glimpse_slot_key(s.player, gd), "", "no glimpse slot open")
	assert_false(DaoWay.can_glimpse(s.player, gd), "cannot glimpse 5th Way without capstone")

	# 2. Open Phân Thân capstone *The Avatar Walks* -> 5th Dao "avatar" slot opens!
	var av_nid: int = _find_node_by_effect(gd, "phan_than", "The Avatar Walks")
	assert_true(av_nid >= 0, "The Avatar Walks capstone exists in dao.json")
	_open_way_with_effects(s.player, gd, "phan_than", ["The Avatar Walks"])
	s.sync_player()
	assert_true(DaoWay.has_avatar_fifth_dao(s.player, gd), "has_avatar_fifth_dao true")
	assert_eq(DaoWay.max_ways(s.player, gd), 5, "cap raised to 5 Ways")
	assert_eq(DaoWay.glimpse_slot_key(s.player, gd), "avatar", "avatar slot key active")
	assert_true(DaoWay.can_glimpse(s.player, gd), "can_glimpse true via avatar slot")

	# Advisor emits Avatar 5th Dao glimpse heads-up
	var goals: Array = Advisor.goals(s)
	var found_av_goal: Dictionary = {}
	for g_item in goals:
		if g_item is Dictionary and str((g_item as Dictionary).get("id", "")) == "dao_glimpse_unused":
			found_av_goal = g_item as Dictionary
			break
	assert_false(found_av_goal.is_empty(), "Advisor emits dao_glimpse_unused for Avatar 5th Dao")
	assert_true(bool(Dictionary(found_av_goal.get("params", {})).get("is_avatar", false)), "Advisor goal flags is_avatar=true")

	# 3. EventValidator accepts dao_glimpse via "avatar" slot even though realm 4 glimpse is spent
	var ev_tpl: Dictionary = {}
	for t in Array(gd.file("events_cultivation").get("templates", [])):
		if str((t as Dictionary).get("id", "")) == "ev_dao_glimpse_insight":
			ev_tpl = (t as Dictionary).duplicate(true)
			break
	assert_false(ev_tpl.is_empty(), "ev_dao_glimpse_insight template present")
	var val_res: Dictionary = s.validator.normalize(ev_tpl, s.event_context(), s.rng, "template", {})
	assert_true(bool(val_res.get("ok", false)), "EventValidator ok for Avatar glimpse")
	var val_ev: Dictionary = Dictionary(val_res.get("event", {}))
	var ch0_fx: Array = Array(Dictionary(Array(val_ev.get("choices", []))[0].get("success", {})).get("effects", []))
	assert_eq(ch0_fx.size(), 1, "EventValidator preserved dao_glimpse for avatar slot")
	assert_eq(str((ch0_fx[0] as Dictionary).get("slot_key", "")), "avatar")

	# 4. EventResolver emits pending_way_glimpse with slot_key="avatar"
	var res_d: Dictionary = s.resolver.resolve(s.player, s.sheet(), s.rng, val_ev, 0, {"game_seed": str(s.seed_value)})
	var g_payload: Dictionary = Dictionary(res_d.get("dao_glimpse", {}))
	assert_false(g_payload.is_empty(), "EventResolver emitted dao_glimpse")
	assert_eq(str(g_payload.get("slot_key", "")), "avatar")
	var offer: Array = Array(g_payload.get("offer", []))
	assert_true(offer.size() >= 1, "Avatar offer non-empty")

	# 5. Save/load round-trip preserves pending_way_glimpse.slot_key == "avatar" and rejects invalid slot_key
	s.pending_way_glimpse = g_payload.duplicate(true)
	var saved: Dictionary = s.to_dict()
	var s2 := GameSession.new(gd, LlmService.new(gd), _tree)
	s2.ratings_background = false
	var ld_ok: Dictionary = s2.load_dict(saved)
	assert_true(bool(ld_ok.get("ok", false)), "save with avatar pending_way_glimpse loads cleanly")
	assert_eq(str(s2.pending_way_glimpse.get("slot_key", "")), "avatar", "slot_key='avatar' preserved across save/load")

	var bad_sk: Dictionary = saved.duplicate(true)
	(bad_sk["pending_way_glimpse"] as Dictionary)["slot_key"] = "bogus_slot"
	assert_false(bool(s2.load_dict(bad_sk).get("ok", false)), "invalid pending_way_glimpse.slot_key rejected")

	# 6. Picking the 5th Way sets avatar_way_id & way_glimpses_used["avatar"] = true and closes cap at 5/5
	var pick_wid: String = str(offer[0])
	var pick_res: Dictionary = s2.way_pick_glimpse(pick_wid)
	assert_true(bool(pick_res.get("ok", false)), "way_pick_glimpse succeeded for 5th Way")
	assert_true(bool(pick_res.get("is_avatar", false)), "pick result flags is_avatar")
	assert_eq(s2.player.ways_unlocked.size(), 5, "5 Ways now unlocked")
	assert_eq(s2.player.avatar_way_id, pick_wid, "avatar_way_id set to 5th Way")
	assert_true(bool(s2.player.way_glimpses_used.get("avatar", false)), "avatar glimpse marked used")
	assert_false(DaoWay.can_glimpse(s2.player, gd), "6th glimpse blocked at 5/5 cap")

	# 7. GameQuery.dao_ways exposes R15b metadata cleanly
	var q: Dictionary = GameQuery.dao_ways(s2)
	assert_eq(int(q.get("max_ways", 0)), 5)
	assert_eq(str(q.get("avatar_way_id", "")), pick_wid)
	assert_true(bool(q.get("has_fifth_dao_slot", false)))
	var found_av_way: Dictionary = {}
	for raw_w in Array(q.get("ways", [])):
		if str((raw_w as Dictionary).get("id", "")) == pick_wid:
			found_av_way = raw_w as Dictionary
			break
	assert_true(bool(found_av_way.get("is_avatar_dao", false)), "GameQuery marks 5th Way is_avatar_dao=true")
	assert_near(float(found_av_way.get("stat_scale", 1.0)), 0.5, 1e-6, "stat_scale == 0.5")

	# 8. reconcile_character clears avatar_way_id if Avatar Way is removed
	s2.player.ways_unlocked.erase(pick_wid)
	s2.player.way_nodes_open.erase(pick_wid)
	DaoWay.reconcile_character(s2.player, gd)
	assert_eq(s2.player.avatar_way_id, "", "reconcile_character cleared removed avatar_way_id")
	s.shutdown()
	s2.shutdown()


func test_r15b_avatar_way_half_stat_scaling_across_all_three_stat_sheet_paths() -> void:
	var s: GameSession = _make_session(402)
	var gd: GameData = s.gd

	# Collect nodes from kiem carrying unscoped plain mods (and any scoped mods too)
	var kiem_nodes: Array = [0]
	var plain_nids: Array = []
	var scoped_nids: Array = []
	for raw_nv in DaoWay.way_nodes(gd, "kiem"):
		var nd: Dictionary = raw_nv as Dictionary
		var nid: int = int(nd.get("id", -1))
		if nid <= 0:
			continue
		var has_plain: bool = false
		var has_scoped: bool = false
		for raw_m in Array(nd.get("mods", [])):
			var m: Dictionary = raw_m as Dictionary
			if Array(m.get("scope", [])).is_empty():
				has_plain = true
			else:
				has_scoped = true
		if has_plain and plain_nids.size() < 8:
			plain_nids.append(nid)
		if has_scoped and scoped_nids.size() < 4:
			scoped_nids.append(nid)
		if plain_nids.size() >= 8 and scoped_nids.size() >= 4:
			break
	for nid in plain_nids:
		if not kiem_nodes.has(nid):
			kiem_nodes.append(nid)
	for nid in scoped_nids:
		if not kiem_nodes.has(nid):
			kiem_nodes.append(nid)
	assert_true(plain_nids.size() >= 1, "collected kiem plain stat nodes")

	# Baseline: empty Ways
	s.player.ways_unlocked = []
	s.player.way_nodes_open = {}
	s.player.avatar_way_id = ""
	var base_full: StatSheet = StatSheet.build(s.player, gd, s.db, _tree)
	var base_num: StatSheet = StatSheet.build_numeric(s.player, gd, s.db, _tree)
	var base_cmb: StatSheet = StatSheet.build_combat(s.player, gd, s.db, _tree)

	# Full (1.0x) kiem Way
	s.player.ways_unlocked = ["kiem"]
	s.player.way_nodes_open = {"kiem": kiem_nodes.duplicate()}
	s.player.avatar_way_id = ""
	var full_full: StatSheet = StatSheet.build(s.player, gd, s.db, _tree)
	var full_num: StatSheet = StatSheet.build_numeric(s.player, gd, s.db, _tree)
	var full_cmb: StatSheet = StatSheet.build_combat(s.player, gd, s.db, _tree)

	# Avatar (0.5x) kiem Way
	s.player.avatar_way_id = "kiem"
	var half_full: StatSheet = StatSheet.build(s.player, gd, s.db, _tree)
	var half_num: StatSheet = StatSheet.build_numeric(s.player, gd, s.db, _tree)
	var half_cmb: StatSheet = StatSheet.build_combat(s.player, gd, s.db, _tree)

	# Verify exact quantized 0.5x sum across all 3 paths (build, build_numeric, build_combat)
	var expected_half_by_stat: Dictionary = {}
	for nid in kiem_nodes:
		var nd: Dictionary = DaoWay.node(gd, "kiem", int(nid))
		for raw_m in Array(nd.get("mods", [])):
			var m: Dictionary = raw_m as Dictionary
			if not Array(m.get("scope", [])).is_empty():
				continue
			var st: String = str(m.get("stat", ""))
			var val: float = float(m.get("value", 0.0))
			if st == "" or val == 0.0:
				continue
			var u: float = 1.0 / gd.stat_precision(st)
			var q_half: float = float(int(floorf((val * 0.5) * u + 1e-6))) / u
			expected_half_by_stat[st] = float(expected_half_by_stat.get(st, 0.0)) + q_half
	var checked_stats: int = 0
	for st in expected_half_by_stat.keys():
		var d_full: float = full_full.total(st) - base_full.total(st)
		if absf(d_full) <= 1e-6:
			continue
		var exp_half: float = float(expected_half_by_stat[st])
		var d_half_full: float = half_full.total(st) - base_full.total(st)
		var d_half_num: float = half_num.total(st) - base_num.total(st)
		var d_half_cmb: float = half_cmb.total(st) - base_cmb.total(st)
		assert_near(d_half_full, exp_half, 1e-5, "build() exact 0.5x on %s (full=%.3f, half=%.3f, exp=%.3f)" % [st, d_full, d_half_full, exp_half])
		assert_near(d_half_num, d_half_full, 1e-5, "build_numeric() parity with build() on %s" % st)
		assert_near(d_half_cmb, d_half_full, 1e-5, "build_combat() parity with build() on %s" % st)
		checked_stats += 1
	assert_true(checked_stats >= 1, "verified >= 1 plain stat scaled 0.5x across all 3 paths")

	# Verify GameQuery.dao_ways() mod_lines & Advisor.dao_node_preview() also scale by 0.5x
	var test_nid: int = int(kiem_nodes[1])
	var raw_nd: Dictionary = DaoWay.node(gd, "kiem", test_nid)
	var raw_m0: Dictionary = Array(raw_nd.get("mods", []))[0] as Dictionary
	var prev_in: Dictionary = raw_nd.duplicate(true)
	prev_in["way_id"] = "kiem"
	var adv_prev: Dictionary = Advisor.dao_node_preview(s, prev_in)
	var gains: Array = Array(adv_prev.get("marginal_gains", []))
	assert_true(not gains.is_empty(), "Advisor.dao_node_preview returned gains")
	assert_near(float((gains[0] as Dictionary).get("raw", 0.0)), float(raw_m0.get("value", 0.0)) * 0.5, 1e-5, "Advisor preview raw value halved for avatar_way_id")
	s.shutdown()


func test_r8_prep_choices_session_query_advisor_and_fight_screen_ui() -> void:
	var s: GameSession = _make_session(403)
	var gd: GameData = s.gd

	# 1. With no R8 Ways unlocked: available_prep_choices is empty, FightScreen shows 0 visual noise
	assert_true(DaoWay.available_prep_choices(s.player, gd, "foreseen").is_empty())
	assert_eq(DaoWay.max_guards_per_art(s.player, gd), 1, "default 1 guard per art")
	var fs: FightScreen = auto_free(FightScreen.new())
	add_child(fs)
	fs.open_fight_prep({
		"situation": "foreseen",
		"fight_prep": {},
		"held_prep": [],
		"dao_prep_choices": GameQuery.prep_choices(s, "foreseen"),
	})
	assert_false(fs.has_dao_prep_section(), "no DaoPrepSection rendered when no R8 choices unlocked")
	fs.close_fight_prep()

	# 2. Unlock R8 Ways: ti (Webs + Quick Web + Every Thread Leads to You), vuc (Domain Rules + Third Rule),
	#    luan_hoi (The Wheel Turns), ky_go (Every Move Was Planned), si (Forget the Self)
	_open_way_with_effects(s.player, gd, "ti", ["Webs", "Quick Web", "Every Thread Leads to You"])
	_open_way_with_effects(s.player, gd, "vuc", ["Domain Rules", "Third Rule"])
	_open_way_with_effects(s.player, gd, "luan_hoi", ["The Wheel Turns"])
	_open_way_with_effects(s.player, gd, "ky_go", ["Every Move Was Planned"])
	_open_way_with_effects(s.player, gd, "si", ["Forget the Self"])
	s.sync_player()

	assert_eq(DaoWay.max_guards_per_art(s.player, gd), 2, "Every Move Was Planned grants 2 guards per art")

	# Foreseen vs Blind situation filtering & caps
	var foreseen_specs: Array = DaoWay.available_prep_choices(s.player, gd, "foreseen")
	assert_eq(foreseen_specs.size(), 3, "3 unlocked R8 sources in foreseen (ti_webs, vuc_rules, luan_hoi_path)")
	var blind_specs: Array = DaoWay.available_prep_choices(s.player, gd, "blind")
	assert_eq(blind_specs.size(), 2, "2 blind-allowed R8 sources (ti_webs via Quick Web + vuc_rules)")
	var ti_blind: Dictionary = DaoWay.prep_choice_spec(s.player, gd, "ti_webs", "blind")
	assert_eq(int(ti_blind.get("max", -1)), 1, "Quick Web clamps ti_webs max to 1 in blind")
	var ti_foreseen: Dictionary = DaoWay.prep_choice_spec(s.player, gd, "ti_webs", "foreseen")
	assert_eq(int(ti_foreseen.get("max", -1)), 6, "Every Thread Leads to You raises ti_webs max to 6 in foreseen")
	var vuc_foreseen: Dictionary = DaoWay.prep_choice_spec(s.player, gd, "vuc_rules", "foreseen")
	assert_eq(int(vuc_foreseen.get("max_picks", -1)), 3, "Third Rule raises vuc_rules max_picks to 3")

	# 3. GameSession actions: validation, persistence, Advisor preset, Si chosen tag
	assert_false(bool(s.set_prep_choice_preset("hoang_tuyen_depth", 3).get("ok", true)), "locked source refused")
	assert_false(bool(s.set_prep_choice_preset("ti_webs", 9).get("ok", true)), "out-of-range int refused")
	assert_false(bool(s.set_prep_choice_preset("vuc_rules", ["no_evade", "heavy_air", "lords_stacks", "silent_ground"]).get("ok", true)), "over max_picks refused")

	var set_webs: Dictionary = s.set_prep_choice_preset("ti_webs", 5)
	assert_true(bool(set_webs.get("ok", false)), "set ti_webs=5 ok")
	var set_path: Dictionary = s.set_prep_choice_preset("luan_hoi_path", 4)
	assert_true(bool(set_path.get("ok", false)), "set luan_hoi_path=4 ok")
	var set_vuc: Dictionary = s.set_prep_choice_preset("vuc_rules", ["no_evade", "heavy_air", "bright_ground"])
	assert_true(bool(set_vuc.get("ok", false)), "set 3 vuc_rules ok")
	var set_tag: Dictionary = s.set_si_chosen_tag("sword")
	assert_true(bool(set_tag.get("ok", false)), "set_si_chosen_tag('sword') ok")
	assert_eq(s.player.si_chosen_tag, "sword")

	# Pure-peek GameQuery.prep_choices
	var before_json: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state
	var q_pc: Dictionary = GameQuery.prep_choices(s, "foreseen")
	assert_eq(s.rng.state, before_rng, "GameQuery.prep_choices draws 0 RNG")
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_json, "GameQuery.prep_choices leaves session bitwise identical")
	assert_eq(int(Dictionary(q_pc.get("active", {})).get("ti_webs", -1)), 5)
	assert_eq(int(Dictionary(q_pc.get("active", {})).get("luan_hoi_path", -1)), 4)
	assert_eq(str(q_pc.get("si_chosen_tag", "")), "sword")
	assert_eq(int(q_pc.get("max_guards_per_art", 0)), 2)

	# Effective fight_prep in Blind clamps ti_webs=5 -> 1 automatically
	var blind_eff: Dictionary = s.effective_prep_choices("blind")
	assert_eq(int(blind_eff.get("ti_webs", -1)), 1, "Blind auto-clamps ti_webs preset 5 -> 1")
	assert_eq(Array(blind_eff.get("vuc_rules", [])).size(), 3, "Blind keeps vuc_rules preset")

	# Advisor preset action
	var adv_res: Dictionary = s.apply_advisor_prep_preset("foreseen")
	assert_true(bool(adv_res.get("ok", false)), "apply_advisor_prep_preset ok")
	assert_eq(int(s.player.prep_choice_presets.get("ti_webs", -1)), 6, "Advisor sets max Webs (6)")
	assert_eq(int(s.player.prep_choice_presets.get("luan_hoi_path", -1)), 0, "Advisor sets Path 0")

	# 4. FightScreen R8 UI renders choices, emits fight_prep_changed, zero built-in tooltip_text
	var emitted: Array = []
	fs.fight_prep_changed.connect(func(act: String, params: Variant): emitted.append([act, params]))
	fs.open_fight_prep({
		"situation": "foreseen",
		"fight_prep": {},
		"held_prep": [],
		"dao_prep_choices": GameQuery.prep_choices(s, "foreseen"),
	})
	assert_true(fs.has_dao_prep_section(), "DaoPrepSection rendered when R8 choices unlocked")
	var dec_btn: Button = fs._prep_overlay.find_child("DaoPrepDec_ti_webs", true, false) as Button
	assert_true(dec_btn != null, "ti_webs decrement button exists")
	dec_btn.pressed.emit()
	assert_eq(int(fs.dao_prep_choices_state().get("ti_webs", -1)), 5, "decremented ti_webs 6 -> 5")
	assert_true(not emitted.is_empty() and str(emitted[0][0]) == "set_fight_prep_choice", "emitted set_fight_prep_choice")

	var adv_btn: Button = fs._prep_overlay.find_child("AdvisorPrepPresetBtn", true, false) as Button
	assert_true(adv_btn != null, "AdvisorPrepPresetBtn exists")
	adv_btn.pressed.emit()
	assert_eq(str(emitted[emitted.size() - 1][0]), "apply_advisor_prep_preset", "emitted apply_advisor_prep_preset")

	for ctl in fs._prep_overlay.find_children("*", "Control", true, false):
		assert_eq((ctl as Control).tooltip_text, "", "zero built-in tooltip_text on FightScreen prep control %s" % ctl.name)
	fs.close_fight_prep()
	s.shutdown()


func test_r15b_ui_badges_in_way_graph_view_and_glimpse_modal() -> void:
	var s: GameSession = _make_session(404)
	var gd: GameData = s.gd
	s.player.ways_unlocked = ["phan_than", "hoa", "moc", "tho", "kiem"]
	_open_way_with_effects(s.player, gd, "phan_than", ["The Avatar Walks"])
	s.player.way_nodes_open["hoa"] = [0]
	s.player.way_nodes_open["moc"] = [0]
	s.player.way_nodes_open["tho"] = [0]
	s.player.way_nodes_open["kiem"] = [0]
	s.player.avatar_way_id = "kiem"
	s.player.way_glimpses_used = {"1": true, "2": true, "3": true, "4": true, "avatar": true}
	s.sync_player()

	var wgv: WayGraphView = auto_free(WayGraphView.new())
	add_child(wgv)
	var wdata: Dictionary = GameQuery.dao_ways(s)
	wgv.set_view(wdata, false)
	assert_eq(wgv._switcher_count.text, "(5/5)", "WayGraphView switcher shows (5/5)")
	wgv.select_way("kiem")
	assert_true(wgv._header_state.text.contains("50%"), "WayGraphView header shows Avatar 50% badge: %s" % wgv._header_state.text)

	# WayGlimpseModal renders Avatar 5th Dao title & 50% notice cleanly
	var modal: WayGlimpseModal = auto_free(WayGlimpseModal.new())
	add_child(modal)
	wdata["pending_way_glimpse"] = {
		"realm": 4,
		"slot_key": "avatar",
		"is_avatar": true,
		"offer": ["kiem", "hoa"],
		"source_event": "test_avatar_ui",
		"offer_cards": Array(WayGlimpseModal.sample_view(gd, ["kiem", "hoa"]).get("offer_cards", [])),
	}
	var mv: Dictionary = WayGlimpseModal.build_view(wdata, {}, {"name": s.player.name})
	assert_true(bool(mv.get("is_avatar", false)), "WayGlimpseModal.build_view flags is_avatar=true")
	modal.open_modal(mv)
	assert_true(modal._title_lbl.text.contains("Fifth Dao"), "Avatar modal title shown: %s" % modal._title_lbl.text)
	assert_true(modal._context_lbl.text.contains("50%"), "Avatar 50% stat-line notice shown: %s" % modal._context_lbl.text)
	for ctl in modal.find_children("*", "Control", true, false):
		assert_eq((ctl as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % ctl.name)
	s.shutdown()
