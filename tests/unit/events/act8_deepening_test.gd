extends DaoTestSuite
## Comprehensive Act VIII: Roots, Laws & Ascension Regression Suite covering:
## - EventDataValidator (0 errors, 0 warnings), QuestValidator (0 errors), InteractionValidator (0 errors)
## - Exact Act VIII live inventory: 26 stories (6 origins, 8 Hoa Than, 12 Dao Ways), 119 story events,
##   24 pulses, 36 hooks, 17 quests, 4 CastLife scenarios, 2 probe-safe SWEs, 20 world-flag dialogue lines
## - Track contracts: native `origin` gating on @origins (all 3 origins), `realm_min >= 4` on @hoa-than,
##   12/12 uncovered Dao Ways on @dao-ways
## - Flexible play-depth (3..5, <= 8 DAG nodes) & >= 2 distinct play-depths per author track
## - Zero repeatable `tree_point` on Act VIII pulses/hooks & probe-safe SWE fallback branches
## - 100% VI & EN L10n overlay parity across all 7 localized Act VIII domains

const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _QuestValidator = preload("res://src/gameplay/quests/quest_validator.gd")

const _ACT8_DAO_WAYS: Array[String] = [
	"the_oath",
	"vo_vi",
	"chan_gia",
	"hoang_tuyen",
	"nghi",
	"tuong_niem",
	"pham_tam",
	"co",
	"nhan",
	"phan_than",
	"xa",
	"chiem_omen",
]


func _load_json_dict(path: String) -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(path)
	assert_false(txt.is_empty(), "%s must be readable" % path)
	var parsed: Variant = JSON.parse_string(txt)
	assert_true(parsed is Dictionary, "%s must parse as Dictionary" % path)
	return parsed as Dictionary


func _collect_cond_types(node: Variant, out: Dictionary) -> void:
	if node is Dictionary:
		var d: Dictionary = node as Dictionary
		var t: String = str(d.get("type", ""))
		if not t.is_empty():
			out[t] = true
		for item in Array(d.get("items", [])):
			_collect_cond_types(item, out)
		if d.has("item"):
			_collect_cond_types(d.get("item"), out)
		if d.has("cond"):
			_collect_cond_types(d.get("cond"), out)


func _collect_origin_values(node: Variant, out: Dictionary) -> void:
	if node is Dictionary:
		var d: Dictionary = node as Dictionary
		if str(d.get("type", "")) == "origin":
			var v: Variant = d.get("value", "")
			if v is Array:
				for item in (v as Array):
					out[str(item)] = true
			elif not str(v).is_empty():
				out[str(v)] = true
		for item in Array(d.get("items", [])):
			_collect_origin_values(item, out)
		if d.has("item"):
			_collect_origin_values(d.get("item"), out)
		if d.has("cond"):
			_collect_origin_values(d.get("cond"), out)


func _has_realm_min_4(node: Variant) -> bool:
	if not (node is Dictionary):
		return false
	var d: Dictionary = node as Dictionary
	var t: String = str(d.get("type", ""))
	if t == "realm_min":
		var v: Variant = d.get("value", null)
		if (v is int or v is float) and int(v) >= 4:
			return true
		if v is String and str(v) == "hoa_than":
			return true
		return false
	if t == "all":
		for sub in Array(d.get("items", [])):
			if _has_realm_min_4(sub):
				return true
	return false


func _collect_way_refs(node: Variant, valid_ways: Dictionary, out: Dictionary) -> void:
	if node is Dictionary:
		var d: Dictionary = node as Dictionary
		var t: String = str(d.get("type", ""))
		if t == "player_has_way" or t == "player_can_glimpse_way" or t == "npc_dao_awaken":
			var w: String = str(d.get("way_id", d.get("value", ""))).strip_edges()
			if valid_ways.has(w):
				out[w] = true
		elif t == "dao_glimpse":
			for pw in Array(d.get("preferred_ways", [])):
				var w2: String = str(pw).strip_edges()
				if valid_ways.has(w2):
					out[w2] = true
		elif t == "treasure" and str(d.get("treasure", "")) == "dao_slip":
			var w3: String = str(d.get("way_id", "")).strip_edges()
			if valid_ways.has(w3):
				out[w3] = true
		for v in d.values():
			_collect_way_refs(v, valid_ways, out)
	elif node is Array:
		for item in (node as Array):
			_collect_way_refs(item, valid_ways, out)


func _compute_play_depth(story: Dictionary, ev_by_id: Dictionary) -> int:
	var stages: Array = Array(story.get("stages", []))
	if stages.is_empty():
		return 0
	var edges: Dictionary = {}
	var stage_set: Dictionary = {}
	for st_raw in stages:
		if st_raw is Dictionary:
			var sid: String = str((st_raw as Dictionary).get("id", ""))
			stage_set[sid] = true
			edges[sid] = {}
	for st_raw in stages:
		if not (st_raw is Dictionary):
			continue
		var st: Dictionary = st_raw as Dictionary
		var sid: String = str(st.get("id", ""))
		var ev: Dictionary = Dictionary(ev_by_id.get(str(st.get("event_id", "")), {}))
		for ch_raw in Array(ev.get("choices", [])):
			if not (ch_raw is Dictionary):
				continue
			var ch: Dictionary = ch_raw as Dictionary
			var buckets: Array = [Array(ch.get("always", []))]
			for bk in ["success", "failure"]:
				var oc: Variant = ch.get(bk, null)
				if oc is Dictionary:
					buckets.append(Array((oc as Dictionary).get("effects", [])))
			for b in buckets:
				for fx_raw in b:
					if not (fx_raw is Dictionary):
						continue
					var fx: Dictionary = fx_raw as Dictionary
					var ft: String = str(fx.get("type", ""))
					if ft == "story_stage":
						var tgt: String = str(fx.get("stage", ""))
						if stage_set.has(tgt):
							edges[sid][tgt] = true
					elif ft == "story_end":
						edges[sid]["__END__"] = true

	var start_id: String = str((stages[0] as Dictionary).get("id", ""))
	var best: Array[int] = [0]
	var visited: Dictionary = {start_id: true}
	_dfs_play_depth(start_id, edges, visited, 1, best)
	return best[0]


func _dfs_play_depth(node: String, edges: Dictionary, visited: Dictionary, depth: int, best: Array[int]) -> void:
	for nxt in Dictionary(edges.get(node, {})).keys():
		var ns: String = str(nxt)
		if ns == "__END__":
			if depth > best[0]:
				best[0] = depth
		elif not visited.has(ns):
			visited[ns] = true
			_dfs_play_depth(ns, edges, visited, depth + 1, best)
			visited.erase(ns)


func _template_grants_tree_point(tpl: Dictionary) -> bool:
	for ch_raw in Array(tpl.get("choices", [])):
		if not (ch_raw is Dictionary):
			continue
		var ch: Dictionary = ch_raw as Dictionary
		var buckets: Array = [Array(ch.get("always", []))]
		for bk in ["success", "failure"]:
			var oc: Variant = ch.get(bk, null)
			if oc is Dictionary:
				buckets.append(Array((oc as Dictionary).get("effects", [])))
		for b in buckets:
			for fx_raw in b:
				if fx_raw is Dictionary and str((fx_raw as Dictionary).get("type", "")) == "tree_point":
					return true
	return false


# --- 1. Engine Validators Clean + Act VIII Live Floors -------------------------------------------

func test_engine_validators_and_act8_volume_floors() -> void:
	var gd: GameData = game_data()

	var ev_res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(ev_res.ok), "EventDataValidator.validate_all must succeed: %s" % str(ev_res.errors))
	assert_eq(ev_res.errors, [], "EventDataValidator must report 0 errors")
	assert_eq(ev_res.warnings, [], "EventDataValidator must report 0 warnings: %s" % str(ev_res.warnings))

	assert_eq(_QuestValidator.validate_rules(gd), [], "QuestValidator.validate_rules must report 0 errors")
	assert_eq(_QuestValidator.validate_templates(gd), [], "QuestValidator.validate_templates must report 0 errors")
	assert_eq(InteractionValidator.validate(gd), [], "InteractionValidator must report 0 errors")

	assert_true(Array(gd.file("events_stories").get("stories", [])).size() >= 330, "stories >= 330")
	assert_true(Array(gd.file("events_stories").get("events", [])).size() >= 1076, "story events >= 1076")
	assert_true(Array(gd.file("events_templates").get("templates", [])).size() >= 194, "pulses >= 194")
	assert_true(Array(gd.file("events_hooks").get("templates", [])).size() >= 845, "hooks >= 845")
	assert_true(Array(gd.file("quest_templates").get("templates", [])).size() >= 217, "quests >= 217")
	assert_true(Array(gd.file("world_scripted_events").get("events", [])).size() >= 242, "SWEs >= 242")
	assert_true(Array(gd.file("cast_life_events").get("scenarios", [])).size() >= 154, "CastLife >= 154")
	assert_true(Array(gd.file("npc_dialogue_lines").get("world_flag_lines", [])).size() >= 310, "WFLs >= 310")


# --- 2. All 26 Stories, Track Contracts, 12 Dao Ways & Play-Depth Variety ------------------------

func test_act8_stories_tracks_dao_ways_and_play_depth_variety() -> void:
	var gd: GameData = game_data()
	var stories_doc: Dictionary = gd.file("events_stories")
	var stories: Array = Array(stories_doc.get("stories", []))
	var events: Array = Array(stories_doc.get("events", []))

	var ev_by_id: Dictionary = {}
	var a8_ev_count: int = 0
	for ev_raw in events:
		if ev_raw is Dictionary:
			var ev: Dictionary = ev_raw as Dictionary
			var eid: String = str(ev.get("id", ""))
			ev_by_id[eid] = ev
			if eid.begins_with("st_a8"):
				a8_ev_count += 1
	assert_eq(a8_ev_count, 119, "Expected 119 Act VIII story events (st_a8*), got %d" % a8_ev_count)

	var valid_ways: Dictionary = {}
	for w_raw in Array(gd.file("dao").get("ways", [])):
		if w_raw is Dictionary:
			valid_ways[str((w_raw as Dictionary).get("id", ""))] = true

	var origin_stories: int = 0
	var origin_story_values: Dictionary = {}
	var hoa_than_stories: int = 0
	var dao_way_stories: int = 0
	var covered_ways: Dictionary = {}
	var track_depths: Dictionary = {"o": {}, "h": {}, "w": {}}

	for st_raw in stories:
		if not (st_raw is Dictionary):
			continue
		var st: Dictionary = st_raw as Dictionary
		var sid: String = str(st.get("id", ""))
		if not sid.begins_with("story_a8"):
			continue

		var stages: Array = Array(st.get("stages", []))
		assert_true(stages.size() <= 8, "%s must have <= 8 DAG nodes, got %d" % [sid, stages.size()])
		var pdepth: int = _compute_play_depth(st, ev_by_id)
		assert_true(pdepth >= 3 and pdepth <= 5, "%s play-depth must be in 3..5, got %d" % [sid, pdepth])

		var start_cond: Variant = Dictionary(st.get("start", {})).get("conditions", {})
		if sid.begins_with("story_a8o_"):
			origin_stories += 1
			track_depths["o"][pdepth] = true
			var ctypes: Dictionary = {}
			_collect_cond_types(start_cond, ctypes)
			assert_true(ctypes.has("origin"), "%s must gate on native 'origin' condition" % sid)
			_collect_origin_values(start_cond, origin_story_values)
		elif sid.begins_with("story_a8h_"):
			hoa_than_stories += 1
			track_depths["h"][pdepth] = true
			assert_true(_has_realm_min_4(start_cond), "%s must require realm_min >= 4 ('hoa_than')" % sid)
		elif sid.begins_with("story_a8w_"):
			dao_way_stories += 1
			track_depths["w"][pdepth] = true
			var st_ways: Dictionary = {}
			_collect_way_refs(st, valid_ways, st_ways)
			for sg_raw in stages:
				if sg_raw is Dictionary:
					var ev: Dictionary = Dictionary(ev_by_id.get(str((sg_raw as Dictionary).get("event_id", "")), {}))
					_collect_way_refs(ev, valid_ways, st_ways)
			assert_false(st_ways.is_empty(), "%s must reference at least 1 valid Dao Way" % sid)
			for w in st_ways.keys():
				covered_ways[w] = true

	assert_eq(origin_stories, 6, "Expected 6 @origins sagas (story_a8o_01..06)")
	assert_eq(hoa_than_stories, 8, "Expected 8 @hoa-than sagas (story_a8h_01..08)")
	assert_eq(dao_way_stories, 12, "Expected 12 @dao-ways sagas (story_a8w_01..12)")
	for orig in ["tan_tu", "gia_toc", "tong_mon"]:
		assert_true(origin_story_values.has(orig), "Act VIII origin sagas must cover origin '%s'" % orig)
	for track_key in ["o", "h", "w"]:
		assert_true(
			Dictionary(track_depths[track_key]).size() >= 2,
			"Act VIII track '%s' must use >= 2 distinct play-depths from {3,4,5}" % track_key
		)
	var missing_ways: Array = []
	for wid in _ACT8_DAO_WAYS:
		if not covered_ways.has(wid):
			missing_ways.append(wid)
	assert_eq(missing_ways, [], "All 12 contract uncovered Dao Ways must be covered; missing: %s" % str(missing_ways))


# --- 3. Pulses, Hooks, Quests, CastLife, Probe-Safe SWEs & WFLs ----------------------------------

func test_act8_pulses_hooks_quests_cast_life_swes_and_wfls() -> void:
	var gd: GameData = game_data()

	# 24 pulses (18 origin-gated + 6 Hoa Than), zero repeatable tree_point
	var a8_pulses: int = 0
	var a8_origin_pulses: int = 0
	for p_raw in Array(gd.file("events_templates").get("templates", [])):
		if not (p_raw is Dictionary):
			continue
		var p: Dictionary = p_raw as Dictionary
		var pid: String = str(p.get("id", ""))
		if not pid.begins_with("ev_a8p_"):
			continue
		a8_pulses += 1
		var one_shot: bool = bool(p.get("once_per_life", false)) or bool(p.get("once_per_world", false))
		assert_false(_template_grants_tree_point(p) and not one_shot, "%s must not grant repeatable tree_point" % pid)
		var ctypes: Dictionary = {}
		_collect_cond_types(p.get("conditions", {}), ctypes)
		if ctypes.has("origin"):
			a8_origin_pulses += 1
	assert_eq(a8_pulses, 24, "Expected 24 Act VIII pulses (ev_a8p_*)")
	assert_true(a8_origin_pulses >= 18, "Expected >= 18 origin-gated Act VIII pulses, got %d" % a8_origin_pulses)

	# 36 hooks (18 origin-gated + 6 Hoa Than + 12 Dao Ways), zero repeatable tree_point
	var a8_hooks: int = 0
	var a8_origin_hooks: int = 0
	for h_raw in Array(gd.file("events_hooks").get("templates", [])):
		if not (h_raw is Dictionary):
			continue
		var h: Dictionary = h_raw as Dictionary
		var hid: String = str(h.get("id", ""))
		if not hid.begins_with("ev_a8h_"):
			continue
		a8_hooks += 1
		var one_shot: bool = bool(h.get("once_per_life", false)) or bool(h.get("once_per_world", false))
		assert_false(_template_grants_tree_point(h) and not one_shot, "%s must not grant repeatable tree_point" % hid)
		var ctypes: Dictionary = {}
		_collect_cond_types(h.get("conditions", {}), ctypes)
		if ctypes.has("origin"):
			a8_origin_hooks += 1
	assert_eq(a8_hooks, 36, "Expected 36 Act VIII hooks (ev_a8h_*)")
	assert_true(a8_origin_hooks >= 18, "Expected >= 18 origin-gated Act VIII hooks, got %d" % a8_origin_hooks)

	# 17 quests
	var a8_quests: int = 0
	for q_raw in Array(gd.file("quest_templates").get("templates", [])):
		if q_raw is Dictionary and str((q_raw as Dictionary).get("id", "")).begins_with("qt_a8_"):
			a8_quests += 1
	assert_eq(a8_quests, 17, "Expected 17 Act VIII quests (qt_a8_01..17)")

	# 4 CastLife scenarios
	var a8_cl: int = 0
	for sc_raw in Array(gd.file("cast_life_events").get("scenarios", [])):
		if sc_raw is Dictionary and str((sc_raw as Dictionary).get("id", "")).begins_with("cl_a8_"):
			a8_cl += 1
	assert_eq(a8_cl, 4, "Expected 4 Act VIII CastLife scenarios (cl_a8_01..04)")

	# 2 probe-safe SWEs (year 1200..1349, requires_alive == [], unconditional fallback branch)
	var a8_swes: int = 0
	for swe_raw in Array(gd.file("world_scripted_events").get("events", [])):
		if not (swe_raw is Dictionary):
			continue
		var swe: Dictionary = swe_raw as Dictionary
		var swid: String = str(swe.get("id", ""))
		if not swid.begins_with("swe_a8_"):
			continue
		a8_swes += 1
		var yr: int = int(swe.get("year", 0))
		assert_true(yr >= 1200 and yr <= 1349, "%s year %d must be in 1200..1349" % [swid, yr])
		assert_eq(Array(swe.get("requires_alive", [])), [], "%s must have empty requires_alive for 150y probe safety" % swid)
		var has_fallback: bool = false
		for br_raw in Array(swe.get("branches", [])):
			if br_raw is Dictionary:
				var br: Dictionary = br_raw as Dictionary
				if Array(br.get("requires_flags", [])).is_empty() and Array(br.get("forbidden_flags", [])).is_empty():
					has_fallback = true
		assert_true(has_fallback, "%s must include an unconditional fallback branch" % swid)
	assert_eq(a8_swes, 2, "Expected 2 Act VIII scripted world events (swe_a8_01..02)")

	# 20 WFLs (wfl_291_a8_*..wfl_310_a8_*)
	var a8_wfls: int = 0
	for w_raw in Array(gd.file("npc_dialogue_lines").get("world_flag_lines", [])):
		if w_raw is Dictionary and "_a8_" in str((w_raw as Dictionary).get("id", "")):
			a8_wfls += 1
	assert_eq(a8_wfls, 20, "Expected 20 Act VIII world_flag_lines (wfl_291..310)")


# --- 4. 100% VI/EN L10n Overlay Parity for All Act VIII Records ----------------------------------

func test_act8_l10n_vi_and_en_overlay_parity() -> void:
	var gd: GameData = game_data()

	# Stories & story events
	var es_vi: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/events_stories.json").get("records", {}))
	var es_en: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/events_stories.json").get("records", {}))
	for s_raw in Array(gd.file("events_stories").get("stories", [])):
		var sid: String = str((s_raw as Dictionary).get("id", ""))
		if sid.begins_with("story_a8"):
			assert_true(es_vi.has(sid), "l10n/vi/events_stories missing %s" % sid)
			assert_true(es_en.has(sid), "l10n/en/events_stories missing %s" % sid)
	for e_raw in Array(gd.file("events_stories").get("events", [])):
		var eid: String = str((e_raw as Dictionary).get("id", ""))
		if eid.begins_with("st_a8"):
			assert_true(es_vi.has(eid), "l10n/vi/events_stories missing %s" % eid)
			assert_true(es_en.has(eid), "l10n/en/events_stories missing %s" % eid)

	# Pulses, hooks, quests
	for spec in [
		["events_templates", "templates", "ev_a8p_"],
		["events_hooks", "templates", "ev_a8h_"],
		["quest_templates", "templates", "qt_a8_"],
	]:
		var dom: String = str(spec[0])
		var list_k: String = str(spec[1])
		var pref: String = str(spec[2])
		var vi_recs: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/%s.json" % dom).get("records", {}))
		var en_recs: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/%s.json" % dom).get("records", {}))
		for rec_raw in Array(gd.file(dom).get(list_k, [])):
			var rid: String = str((rec_raw as Dictionary).get("id", ""))
			if rid.begins_with(pref):
				assert_true(vi_recs.has(rid), "l10n/vi/%s missing %s" % [dom, rid])
				assert_true(en_recs.has(rid), "l10n/en/%s missing %s" % [dom, rid])

	# SWE chronicles
	var swe_vi: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/world_scripted_events.json").get("records", {}))
	var swe_en: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/world_scripted_events.json").get("records", {}))
	for swe_raw in Array(gd.file("world_scripted_events").get("events", [])):
		var swe: Dictionary = swe_raw as Dictionary
		if str(swe.get("id", "")).begins_with("swe_a8_"):
			for br_raw in Array(swe.get("branches", [])):
				var cid: String = str(Dictionary((br_raw as Dictionary).get("chronicle", {})).get("id", ""))
				assert_true(swe_vi.has(cid), "l10n/vi/world_scripted_events missing %s" % cid)
				assert_true(swe_en.has(cid), "l10n/en/world_scripted_events missing %s" % cid)

	# CastLife outcomes
	var cl_vi: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/cast_life_events.json").get("records", {}))
	var cl_en: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/cast_life_events.json").get("records", {}))
	for sc_raw in Array(gd.file("cast_life_events").get("scenarios", [])):
		var sc: Dictionary = sc_raw as Dictionary
		var scid: String = str(sc.get("id", ""))
		if scid.begins_with("cl_a8_"):
			for oc_raw in Array(sc.get("outcomes", [])):
				var oid: String = str((oc_raw as Dictionary).get("id", "default"))
				var key: String = "scenario.%s.%s" % [scid, oid]
				assert_true(cl_vi.has(key), "l10n/vi/cast_life_events missing %s" % key)
				assert_true(cl_en.has(key), "l10n/en/cast_life_events missing %s" % key)

	# WFL dialogue lines
	var ndl_vi_ids: Dictionary = {}
	for x in Array(_load_json_dict("res://assets/data/l10n/vi/npc_dialogue_lines.json").get("world_flag_lines", [])):
		if x is Dictionary:
			ndl_vi_ids[str((x as Dictionary).get("id", ""))] = true
	var ndl_en_ids: Dictionary = {}
	for x in Array(_load_json_dict("res://assets/data/l10n/en/npc_dialogue_lines.json").get("world_flag_lines", [])):
		if x is Dictionary:
			ndl_en_ids[str((x as Dictionary).get("id", ""))] = true
	for w_raw in Array(gd.file("npc_dialogue_lines").get("world_flag_lines", [])):
		var wid: String = str((w_raw as Dictionary).get("id", ""))
		if "_a8_" in wid:
			assert_true(ndl_vi_ids.has(wid), "l10n/vi/npc_dialogue_lines missing %s" % wid)
			assert_true(ndl_en_ids.has(wid), "l10n/en/npc_dialogue_lines missing %s" % wid)
