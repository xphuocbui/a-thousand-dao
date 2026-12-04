extends DaoTestSuite
## Unit verification suite for Expansion 2 (Player-Facing Đạo World Content):
## 1. Full shipped dataset validation via `EventDataValidator.validate_all(gd)` (0 errors, 0 warnings)
##    plus strict rejection checks on malformed Expansion 2 conditions & effects.
## 2. Structural & coverage checks for:
##    - `ev_dao_glimpse_natural_pulse` in `assets/data/events_templates.json`,
##    - all 10 `story_dao_lineage_<cat>` + 20 `st_dao_lineage_<cat>_{1,2}` in `assets/data/events_stories.json`,
##    - all 301 `ev_dao_trial_<way_id>` in `assets/data/events_hooks.json` covering every Way in `assets/data/dao.json`.
## 3. Unit tests for `player_has_way` (`way_id`, `category`, `min_count`, `state`, and always `false` in NPC mode)
##    and `player_can_glimpse_way` (open Way, purity-gated Way met vs unmet, spent realm glimpse,
##    R15b `"avatar"` 5th-Dao slot, and always `false` in NPC mode).
## 4. Unit tests for `DaoWay.roll_glimpse_offer` determinism & `0` draws on `session.rng` for both
##    plain (bit-identical legacy) and themed (`preferred_ways` / `preferred_category`) offers.

const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")

const _CANONICAL_CATEGORIES: Array[String] = [
	"arms", "arts", "companion", "craft", "defense",
	"element", "heaven", "life", "rules", "soul",
]


static func _find_node_by_effect(gd: GameData, way_id: String, effect_name: String) -> int:
	for nv in DaoWay.way_nodes(gd, way_id):
		if nv is Dictionary and str((nv as Dictionary).get("effect", "")) == effect_name:
			return int((nv as Dictionary).get("id", -1))
	return -1


static func _first_capstone_id(gd: GameData, way_id: String) -> int:
	for nv in DaoWay.way_nodes(gd, way_id):
		if nv is Dictionary and str((nv as Dictionary).get("kind", "")) == "capstone":
			return int((nv as Dictionary).get("id", -1))
	return -1


static func _all_node_ids(gd: GameData, way_id: String) -> Array:
	var out: Array = []
	for nv in DaoWay.way_nodes(gd, way_id):
		if nv is Dictionary:
			out.append(int((nv as Dictionary).get("id", 0)))
	return out


func _player_env(
	db: WorldDB,
	realm_idx: int = 1,
	ways_unlocked: Array = [],
	way_nodes_open: Dictionary = {},
	way_glimpses_used: Dictionary = {},
	elements: Dictionary = {},
	avatar_way_id: String = "",
	is_player: bool = true,
	is_beast: bool = false,
	npc_mode: bool = false
) -> Dictionary:
	var pid: String = "p_dao_cond_%d" % db.count("people")
	var rec := {
		"id": pid,
		"name": "Lâm Ngộ Đạo",
		"alive": true,
		"is_player": is_player,
		"is_beast": is_beast,
		"realm_index": realm_idx,
		"stage": 0,
		"ways_unlocked": ways_unlocked.duplicate(),
		"way_nodes_open": way_nodes_open.duplicate(true),
		"way_glimpses_used": way_glimpses_used.duplicate(true),
		"avatar_way_id": avatar_way_id,
		"linh_can": {"elements": elements.duplicate(true), "variants": {}, "road": {}},
		"techniques": {},
	}
	db.put("people", rec)
	var env := {
		"root": rec,
		"other": {},
		"place": {},
		"sect": {},
		"story": {},
		"now_season": 8,
		"year": 1202,
		"season": 0,
		"extra": {},
	}
	if npc_mode:
		env["npc_mode"] = true
	return env


# --- 1. Full Dataset Validation & Authored Expansion 2 Inventory ---------------------------------

func test_event_data_validator_passes_with_zero_errors_and_zero_warnings() -> void:
	var gd := game_data()
	var res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(res.ok), "EventDataValidator.validate_all must succeed: %s" % str(res.errors))
	assert_eq(res.errors, [], "EventDataValidator must report 0 errors")
	assert_eq(res.warnings, [], "EventDataValidator must report 0 warnings: %s" % str(res.warnings))


func test_event_data_validator_rejects_malformed_expansion2_conditions_and_effects() -> void:
	var gd := game_data()
	var bad_rec := {
		"id": "ev_bad_dao_world",
		"kind": "pulse",
		"weight": 5,
		"place_kinds": ["any"],
		"conditions": {
			"type": "all",
			"items": [
				{"type": "player_has_way", "way_id": "no_such_way_xyz", "min_count": 0, "state": "bogus_state"},
				{"type": "player_can_glimpse_way", "category": "no_such_cat"},
			],
		},
		"title": "Thử nghiệm Đạo sai",
		"text": "Nội dung thử.",
		"log": "{root} thử.",
		"choices": [
			{
				"label": "A",
				"check": {"type": "none"},
				"success": {
					"text": "Xong A.",
					"effects": [
						{"type": "dao_glimpse", "preferred_ways": ["no_such_way_xyz"], "preferred_category": "no_such_cat", "offer_bonus": -1},
					],
				},
			},
			{
				"label": "B",
				"check": {"type": "none"},
				"success": {
					"text": "Xong B.",
					"effects": [
						{"type": "treasure", "treasure": "dao_slip", "way_id": "no_such_way_xyz"},
					],
				},
			},
		],
	}
	var errs: Array[String] = []
	var warns: Array[String] = []
	_EventDataValidator.validate_event_record(bad_rec, "events_templates", gd, errs, warns)
	assert_true(errs.any(func(s): return s.contains("player_has_way") and s.contains("no_such_way_xyz")),
		"rejects unknown player_has_way way_id: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("player_has_way") and s.contains("min_count")),
		"rejects invalid player_has_way min_count: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("player_has_way") and s.contains("bogus_state")),
		"rejects invalid player_has_way state: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("player_can_glimpse_way") and s.contains("no_such_cat")),
		"rejects unknown player_can_glimpse_way category: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("preferred_ways") and s.contains("no_such_way_xyz")),
		"rejects unknown dao_glimpse.preferred_ways way_id: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("preferred_category") and s.contains("no_such_cat")),
		"rejects unknown dao_glimpse.preferred_category: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("offer_bonus")),
		"rejects negative dao_glimpse.offer_bonus: %s" % str(errs))
	assert_true(errs.any(func(s): return s.contains("dao_slip") and s.contains("no_such_way_xyz")),
		"rejects unknown dao_slip way_id: %s" % str(errs))


func test_authored_pulse_10_lineage_stories_20_events_and_93_way_trials_exist() -> void:
	var gd := game_data()

	# 1. ev_dao_glimpse_natural_pulse in events_templates.json
	var tpl_doc: Dictionary = gd.file("events_templates")
	var pulse_rec: Dictionary = {}
	for raw_t in Array(tpl_doc.get("templates", [])):
		if raw_t is Dictionary and str((raw_t as Dictionary).get("id", "")) == "ev_dao_glimpse_natural_pulse":
			pulse_rec = raw_t as Dictionary
			break
	assert_false(pulse_rec.is_empty(), "ev_dao_glimpse_natural_pulse must exist in events_templates.json")
	assert_eq(str(pulse_rec.get("kind", "")), "pulse", "ev_dao_glimpse_natural_pulse must have kind='pulse'")
	assert_false(bool(pulse_rec.get("npc_capable", true)), "ev_dao_glimpse_natural_pulse must be player-only (npc_capable=false)")
	assert_eq(str(Dictionary(pulse_rec.get("conditions", {})).get("type", "")), "player_can_glimpse_way",
		"ev_dao_glimpse_natural_pulse gated by player_can_glimpse_way")
	var pulse_has_glimpse: bool = false
	for ch_v in Array(pulse_rec.get("choices", [])):
		var ch: Dictionary = ch_v as Dictionary
		for fx_v in Array(Dictionary(ch.get("success", {})).get("effects", [])):
			if fx_v is Dictionary and str((fx_v as Dictionary).get("type", "")) == "dao_glimpse":
				pulse_has_glimpse = true
	assert_true(pulse_has_glimpse, "ev_dao_glimpse_natural_pulse must include a dao_glimpse effect")

	# 2. All 10 story_dao_lineage_<cat> + 20 st_dao_lineage_<cat>_{1,2} in events_stories.json
	var stories_doc: Dictionary = gd.file("events_stories")
	var story_by_id: Dictionary = {}
	var lineage_story_count: int = 0
	for raw_st in Array(stories_doc.get("stories", [])):
		if raw_st is Dictionary:
			var sid: String = str((raw_st as Dictionary).get("id", ""))
			story_by_id[sid] = raw_st as Dictionary
			if sid.begins_with("story_dao_lineage_"):
				lineage_story_count += 1
	var story_ev_by_id: Dictionary = {}
	var lineage_event_count: int = 0
	for raw_ev in Array(stories_doc.get("events", [])):
		if raw_ev is Dictionary:
			var eid: String = str((raw_ev as Dictionary).get("id", ""))
			story_ev_by_id[eid] = raw_ev as Dictionary
			if eid.begins_with("st_dao_lineage_"):
				lineage_event_count += 1
	assert_eq(lineage_story_count, 10, "events_stories.json must have exactly 10 story_dao_lineage_<cat> stories")
	assert_eq(lineage_event_count, 20, "events_stories.json must have exactly 20 st_dao_lineage_<cat>_{1,2} events")

	for cat in _CANONICAL_CATEGORIES:
		var sid: String = "story_dao_lineage_" + cat
		var eid1: String = "st_dao_lineage_%s_1" % cat
		var eid2: String = "st_dao_lineage_%s_2" % cat
		assert_true(story_by_id.has(sid), "missing lineage story '%s'" % sid)
		assert_true(story_ev_by_id.has(eid1), "missing lineage stage-1 event '%s'" % eid1)
		assert_true(story_ev_by_id.has(eid2), "missing lineage stage-2 event '%s'" % eid2)

		var st: Dictionary = story_by_id[sid]
		assert_false(bool(st.get("npc_capable", true)), "%s must be npc_capable=false" % sid)
		var stages: Array = Array(st.get("stages", []))
		assert_eq(stages.size(), 2, "%s must have 2 stages" % sid)
		assert_eq(str(Dictionary(stages[0]).get("event_id", "")), eid1, "%s stage 1 event_id" % sid)
		assert_eq(str(Dictionary(stages[1]).get("event_id", "")), eid2, "%s stage 2 event_id" % sid)
		assert_eq(str(Dictionary(stages[1]).get("end", "")), "done", "%s stage 2 end='done'" % sid)

		var ev2: Dictionary = story_ev_by_id[eid2]
		var found_cat_glimpse: bool = false
		for ch_v in Array(ev2.get("choices", [])):
			for fx_v in Array(Dictionary((ch_v as Dictionary).get("success", {})).get("effects", [])):
				if fx_v is Dictionary and str((fx_v as Dictionary).get("type", "")) == "dao_glimpse" \
						and str((fx_v as Dictionary).get("preferred_category", "")) == cat:
					found_cat_glimpse = true
		assert_true(found_cat_glimpse, "%s must offer dao_glimpse with preferred_category='%s'" % [eid2, cat])

	# 3. All 301 ev_dao_trial_<way_id> in events_hooks.json covering every Way ID in assets/data/dao.json
	var all_way_ids: PackedStringArray = DaoWay.way_ids(gd)
	assert_eq(all_way_ids.size(), 301, "assets/data/dao.json must contain 301 Ways")

	var hooks_doc: Dictionary = gd.file("events_hooks")
	var trial_by_id: Dictionary = {}
	for raw_h in Array(hooks_doc.get("templates", [])):
		if raw_h is Dictionary:
			var hid: String = str((raw_h as Dictionary).get("id", ""))
			if hid.begins_with("ev_dao_trial_"):
				trial_by_id[hid] = raw_h as Dictionary
	assert_eq(trial_by_id.size(), 301, "events_hooks.json must contain exactly 301 ev_dao_trial_<way_id> events")

	for wid in all_way_ids:
		var tid: String = "ev_dao_trial_" + wid
		assert_true(trial_by_id.has(tid), "missing Way trial '%s' for dao.json Way '%s'" % [tid, wid])
		var tr: Dictionary = trial_by_id[tid]
		assert_false(bool(tr.get("npc_capable", true)), "%s must have npc_capable=false" % tid)
		assert_true(bool(tr.get("once_per_life", false)), "%s must have once_per_life=true" % tid)

		var has_glimpse_choice: bool = false
		var has_resonance_choice: bool = false
		var has_slip_choice: bool = false
		var uncond_count: int = 0
		for ch_v in Array(tr.get("choices", [])):
			var ch: Dictionary = ch_v as Dictionary
			var sc: Dictionary = Dictionary(ch.get("show_conditions", {}))
			if sc.is_empty():
				uncond_count += 1
			var suc_fx: Array = Array(Dictionary(ch.get("success", {})).get("effects", []))
			for fx_v in suc_fx:
				if not (fx_v is Dictionary):
					continue
				var fx: Dictionary = fx_v as Dictionary
				var ft: String = str(fx.get("type", ""))
				if ft == "dao_glimpse" and Array(fx.get("preferred_ways", [])).has(wid) \
						and str(sc.get("type", "")) == "player_can_glimpse_way" \
						and str(sc.get("way_id", "")) == wid:
					has_glimpse_choice = true
				elif ft == "tree_point" and int(fx.get("amount", 0)) >= 1 \
						and str(sc.get("type", "")) == "player_has_way" \
						and str(sc.get("way_id", "")) == wid:
					has_resonance_choice = true
				elif ft == "treasure" and str(fx.get("treasure", "")) == "dao_slip" \
						and str(fx.get("way_id", "")) == wid:
					has_slip_choice = true
		assert_true(has_glimpse_choice, "%s must have glimpse choice pinning '%s'" % [tid, wid])
		assert_true(has_resonance_choice, "%s must have resonance choice gated by player_has_way('%s')" % [tid, wid])
		assert_true(has_slip_choice, "%s must have dao_slip choice attuned to '%s'" % [tid, wid])
		assert_true(uncond_count >= 2, "%s must keep >= 2 unconditional choices (got %d)" % [tid, uncond_count])


# --- 2. EventConditions: player_has_way & player_can_glimpse_way ---------------------------------

func test_player_has_way_condition_way_id_category_min_count_state_and_npc_mode() -> void:
	var gd := game_data()
	var db := WorldDB.new()

	var kiem_cap: int = _first_capstone_id(gd, "kiem")
	assert_true(kiem_cap > 0, "kiem has a capstone node")
	var all_hoa_nodes: Array = _all_node_ids(gd, "hoa")
	assert_true(all_hoa_nodes.size() > 1, "hoa has nodes")

	# Empty ways_unlocked
	var env_empty: Dictionary = _player_env(db, 2, [], {}, {}, {"hoa": 60.0})
	assert_false(_EventConditions.evaluate({"type": "player_has_way"}, env_empty, gd, db),
		"empty ways_unlocked fails bare player_has_way")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "value": false}, env_empty, gd, db),
		"empty ways_unlocked passes player_has_way value=false")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem"}, env_empty, gd, db),
		"empty ways_unlocked fails way_id='kiem'")

	# 2 arms Ways (kiem=keystoned, dao_arm=glimpsed) + 1 element Way (hoa=mastered); duplicate 'kiem' must not double-count
	var env_rich: Dictionary = _player_env(
		db,
		3,
		["kiem", "kiem", "dao_arm", "hoa"],
		{"kiem": [0, kiem_cap], "dao_arm": [0], "hoa": all_hoa_nodes},
		{"1": true, "2": true, "3": true},
		{"hoa": 60.0}
	)

	# Specific way_id (both way_id field and string value shorthand + negation)
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem"}, env_rich, gd, db),
		"matches specific way_id='kiem'")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "value": "dao_arm"}, env_rich, gd, db),
		"matches shorthand string value='dao_arm'")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "thuy"}, env_rich, gd, db),
		"fails unheld way_id='thuy'")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "way_id": "thuy", "value": false}, env_rich, gd, db),
		"negation value=false passes for unheld way_id='thuy'")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem", "value": false}, env_rich, gd, db),
		"negation value=false fails for held way_id='kiem'")

	# Category & min_count (including distinct-Way deduplication)
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "category": "arms", "min_count": 2}, env_rich, gd, db),
		"2 distinct arms Ways (kiem, dao_arm) satisfy min_count=2")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "category": "arms", "min_count": 3}, env_rich, gd, db),
		"duplicate 'kiem' does not inflate distinct arms count to 3")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "category": "element", "min_count": 1}, env_rich, gd, db),
		"1 element Way (hoa) satisfies category='element' min_count=1")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "category": "soul", "min_count": 1}, env_rich, gd, db),
		"0 soul Ways fails category='soul'")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "min_count": 3}, env_rich, gd, db),
		"3 distinct Ways total satisfy min_count=3")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "min_count": 4}, env_rich, gd, db),
		"3 distinct Ways fail min_count=4")

	# Way state: glimpsed vs keystoned vs mastered (per-Way and by category)
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "way_id": "dao_arm", "state": "glimpsed"}, env_rich, gd, db),
		"dao_arm with [0] matches state='glimpsed'")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "dao_arm", "state": "keystoned"}, env_rich, gd, db),
		"dao_arm with [0] fails state='keystoned'")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem", "state": "keystoned"}, env_rich, gd, db),
		"kiem with capstone matches state='keystoned'")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem", "state": "mastered"}, env_rich, gd, db),
		"kiem with only 1 capstone fails state='mastered'")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "way_id": "hoa", "state": "mastered"}, env_rich, gd, db),
		"hoa with all nodes open matches state='mastered'")
	assert_true(_EventConditions.evaluate({"type": "player_has_way", "category": "arms", "state": "keystoned", "min_count": 1}, env_rich, gd, db),
		"category='arms' state='keystoned' min_count=1 passes via kiem")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "category": "arms", "state": "keystoned", "min_count": 2}, env_rich, gd, db),
		"category='arms' state='keystoned' min_count=2 fails (dao_arm is only glimpsed)")

	# Always false in NPC mode (env.npc_mode=true, non-player root, or beast root — even when value=false!)
	var env_npc_flag: Dictionary = env_rich.duplicate()
	env_npc_flag["npc_mode"] = true
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem"}, env_npc_flag, gd, db),
		"player_has_way always false when env.npc_mode=true")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "thuy", "value": false}, env_npc_flag, gd, db),
		"player_has_way with value=false still false when env.npc_mode=true")

	var env_npc_rec: Dictionary = _player_env(db, 3, ["kiem"], {"kiem": [0]}, {}, {}, "", false, false, false)
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem"}, env_npc_rec, gd, db),
		"player_has_way always false for is_player=false NPC record")
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "value": false}, env_npc_rec, gd, db),
		"player_has_way value=false still false for is_player=false NPC record")

	var env_beast: Dictionary = _player_env(db, 3, ["kiem"], {"kiem": [0]}, {}, {}, "", true, true, false)
	assert_false(_EventConditions.evaluate({"type": "player_has_way", "way_id": "kiem"}, env_beast, gd, db),
		"player_has_way always false for beast record")


func test_player_can_glimpse_way_open_purity_spent_avatar_and_npc_mode() -> void:
	var gd := game_data()
	var db := WorldDB.new()

	# 1. Qi Refining (realm 0): cannot glimpse any Way
	var env_qr: Dictionary = _player_env(db, 0, [], {}, {}, {"hoa": 60.0})
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way"}, env_qr, gd, db),
		"Qi Refining cannot glimpse any Way")
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_qr, gd, db),
		"Qi Refining cannot glimpse open Way 'kiem'")

	# 2. Foundation Establishment (realm 1), Fire purity 29: open Way 'kiem' true, Fire 'hoa' false
	var env_p29: Dictionary = _player_env(db, 1, [], {}, {}, {"hoa": 29.0})
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way"}, env_p29, gd, db),
		"FE with fresh allowance can glimpse generally")
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_p29, gd, db),
		"FE can glimpse open Way 'kiem'")
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way", "category": "arms"}, env_p29, gd, db),
		"FE can glimpse category='arms'")
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_p29, gd, db),
		"Fire Way 'hoa' blocked at Fire purity 29")

	# 3. Fire purity 30: purity-gated 'hoa' flips to true; unlocking 'hoa' flips it back to false
	var env_p30: Dictionary = _player_env(db, 1, [], {}, {}, {"hoa": 30.0})
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_p30, gd, db),
		"Fire Way 'hoa' eligible at exact Fire purity 30")
	var env_has_hoa: Dictionary = _player_env(db, 2, ["hoa"], {"hoa": [0]}, {"1": true}, {"hoa": 40.0})
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_has_hoa, gd, db),
		"already-unlocked 'hoa' cannot be glimpsed again")
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_has_hoa, gd, db),
		"fresh realm 2 allowance can still glimpse un-unlocked 'kiem'")

	# 4. Spent realm glimpse blocks all Ways
	var env_spent: Dictionary = _player_env(db, 1, [], {}, {"1": true}, {"hoa": 50.0})
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way"}, env_spent, gd, db),
		"spent realm 1 glimpse blocks bare player_can_glimpse_way")
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_spent, gd, db),
		"spent realm 1 glimpse blocks open Way 'kiem'")
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_spent, gd, db),
		"spent realm 1 glimpse blocks Fire Way 'hoa'")

	# 5. R15b "avatar" 5th-Dao slot (Phân Thân capstone *The Avatar Walks*)
	var av_nid: int = _find_node_by_effect(gd, "phan_than", DaoWay.AVATAR_CAPSTONE_EFFECT)
	assert_true(av_nid > 0, "The Avatar Walks capstone exists in phan_than")
	var env_4_no_cap: Dictionary = _player_env(
		db,
		4,
		["phan_than", "moc", "tho", "thuy"],
		{"phan_than": [0], "moc": [0], "tho": [0], "thuy": [0]},
		{"1": true, "2": true, "3": true, "4": true},
		{"hoa": 50.0}
	)
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_4_no_cap, gd, db),
		"4/4 Ways spent without The Avatar Walks blocks 5th glimpse")

	var env_4_avatar_open: Dictionary = _player_env(
		db,
		4,
		["phan_than", "moc", "tho", "thuy"],
		{"phan_than": [0, av_nid], "moc": [0], "tho": [0], "thuy": [0]},
		{"1": true, "2": true, "3": true, "4": true},
		{"hoa": 50.0}
	)
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way"}, env_4_avatar_open, gd, db),
		"R15b The Avatar Walks opens 5th-Dao avatar glimpse slot")
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_4_avatar_open, gd, db),
		"R15b avatar slot allows glimpsing open Way 'kiem'")
	assert_true(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_4_avatar_open, gd, db),
		"R15b avatar slot allows glimpsing purity-met Way 'hoa'")
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "phan_than"}, env_4_avatar_open, gd, db),
		"R15b avatar slot still rejects already-unlocked 'phan_than'")

	var env_4_avatar_low_hoa: Dictionary = _player_env(
		db,
		4,
		["phan_than", "moc", "tho", "thuy"],
		{"phan_than": [0, av_nid], "moc": [0], "tho": [0], "thuy": [0]},
		{"1": true, "2": true, "3": true, "4": true},
		{"hoa": 10.0}
	)
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_4_avatar_low_hoa, gd, db),
		"R15b avatar slot still enforces Fire purity >= 30 for 'hoa'")

	var env_4_avatar_spent: Dictionary = _player_env(
		db,
		4,
		["phan_than", "moc", "tho", "thuy", "kiem"],
		{"phan_than": [0, av_nid], "moc": [0], "tho": [0], "thuy": [0], "kiem": [0]},
		{"1": true, "2": true, "3": true, "4": true, "avatar": true},
		{"hoa": 50.0},
		"kiem"
	)
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "hoa"}, env_4_avatar_spent, gd, db),
		"R15b avatar slot spent closes 6th glimpse")

	# 6. Always false in NPC mode (env.npc_mode=true or is_player=false — even with value=false)
	var env_npc_flag: Dictionary = env_p30.duplicate()
	env_npc_flag["npc_mode"] = true
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_npc_flag, gd, db),
		"player_can_glimpse_way always false when env.npc_mode=true")
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem", "value": false}, env_npc_flag, gd, db),
		"player_can_glimpse_way value=false still false when env.npc_mode=true")

	var env_npc_rec: Dictionary = _player_env(db, 2, [], {}, {}, {"hoa": 60.0}, "", false, false, false)
	assert_false(_EventConditions.evaluate({"type": "player_can_glimpse_way", "way_id": "kiem"}, env_npc_rec, gd, db),
		"player_can_glimpse_way always false for is_player=false NPC record")


# --- 3. DaoWay.roll_glimpse_offer Determinism & Zero session.rng Draws ---------------------------

func test_roll_glimpse_offer_determinism_and_zero_rng_draws_plain_and_themed() -> void:
	var gd := game_data()
	var session_rng := rng(77701)
	var rng_state_start: int = session_rng.state

	var c := Character.new()
	c.id = "p_offer_unit"
	c.name = "Lâm Thử Đạo"
	c.is_player = true
	c.realm_index = 2
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 45.0, "kim": 45.0}

	# 1. Plain offer: bit-identical across calls and legacy 5-arg signature, 0 session_rng draws
	var plain_1: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2")
	var plain_2: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, [], "", "")
	var plain_legacy_5: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, "2")
	assert_eq(plain_1.size(), 3, "plain offer draws 3 Ways")
	assert_eq(plain_1, plain_2, "plain offer deterministic across repeated calls")
	assert_eq(plain_1, plain_legacy_5, "plain offer bit-identical with legacy 5-arg slot_key_override")
	assert_eq(session_rng.state, rng_state_start, "plain offer draws 0 from session.rng")

	# Verify exact bit-identity against legacy keyed Fisher-Yates formula
	var expected_pool: Array = DaoWay.eligible_ways(c, gd)
	var legacy_rng := RandomNumberGenerator.new()
	legacy_rng.seed = RngUtils.stable_hash("dao_offer:%s:%s:%d" % ["seed_exp2", c.id, c.realm_index])
	for i in 3:
		var j: int = i + legacy_rng.randi_range(0, expected_pool.size() - 1 - i)
		var tmp: Variant = expected_pool[i]
		expected_pool[i] = expected_pool[j]
		expected_pool[j] = tmp
	assert_eq(plain_1, expected_pool.slice(0, 3), "plain offer is bit-identical to legacy keyed Fisher-Yates")

	# 2. Themed preferred_ways: pins target Way as Card #1, respects authored order & purity gate
	var themed_kiem_1: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, ["kiem"])
	var themed_kiem_2: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, ["kiem"])
	assert_eq(themed_kiem_1.size(), 3, "preferred_ways=['kiem'] returns 3 distinct Ways")
	assert_eq(str(themed_kiem_1[0]), "kiem", "Card #1 pinned to 'kiem'")
	assert_eq(themed_kiem_1, themed_kiem_2, "preferred_ways offer is strictly deterministic")
	var distinct_k: Dictionary = {}
	for wid in themed_kiem_1:
		distinct_k[str(wid)] = true
	assert_eq(distinct_k.size(), 3, "preferred_ways offer has 3 distinct Ways")

	var themed_pair: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, ["kiem", "hoa"])
	assert_eq(str(themed_pair[0]), "kiem", "multi preferred_ways preserves authored order #1")
	assert_eq(str(themed_pair[1]), "hoa", "multi preferred_ways preserves authored order #2")

	# Unmet purity gate: preferred_ways=['hoa'] at Fire purity 20 must NOT pin 'hoa'
	c.linh_can.elements["hoa"] = 20.0
	var themed_blocked: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, ["hoa"])
	assert_false(themed_blocked.has("hoa"), "preferred_ways strictly obeys meets_requirement (Fire purity 20 excludes 'hoa')")
	c.linh_can.elements["hoa"] = 45.0

	# 3. Themed preferred_category (including offer_bonus=1 -> 4 cards, all from 'arms')
	var themed_arms_1: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 1, [], "arms")
	var themed_arms_2: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 1, [], "arms")
	assert_eq(themed_arms_1.size(), 4, "preferred_category='arms' with offer_bonus=1 returns 4 cards")
	assert_eq(themed_arms_1, themed_arms_2, "preferred_category offer is strictly deterministic")
	var distinct_arms: Dictionary = {}
	for wid in themed_arms_1:
		var ws: String = str(wid)
		distinct_arms[ws] = true
		assert_eq(str(DaoWay.way(gd, ws).get("category", "")), "arms",
			"preferred_category='arms' card '%s' belongs to category 'arms'" % ws)
	assert_eq(distinct_arms.size(), 4, "all 4 category cards are distinct")

	# Avatar slot_key_override determinism
	var av_offer_1: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, ["kiem"], "", DaoWay.AVATAR_GLIMPSE_KEY)
	var av_offer_2: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_exp2", 0, ["kiem"], "", DaoWay.AVATAR_GLIMPSE_KEY)
	assert_eq(av_offer_1, av_offer_2, "avatar-slot themed offer is deterministic")
	assert_eq(str(av_offer_1[0]), "kiem", "avatar-slot themed offer pins 'kiem' as Card #1")

	assert_eq(session_rng.state, rng_state_start, "all plain and themed roll_glimpse_offer calls draw 0 from session.rng")
