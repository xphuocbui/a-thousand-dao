extends DaoTestSuite
## Comprehensive Final Act VII Regression Suite (Waves 1–10) covering:
## - EventDataValidator (0 errors, 0 warnings) across all live stories/events/pulses/hooks
## - 50/50 explicit sect representation directly inside `events_stories.json`
## - 128+ Act VII stories: 100% `var_cmp` Contract #4 VWL capstone uniformity, 48+ Dao Way trials,
##   12+ Sect-War & Great-Project sagas, 6 Fallen-Sect sagas (11/11 Fallen Sects), 4 Realm Tournaments,
##   259+ combat-check story events, 390+ VWL choices
## - Zero repeatable `tree_point` grants in Act VII pulses & all hook templates; 7 starved hooks >= 8 each
## - QuestValidator clean (`>= 200` quests) + 100% 2-offer uniformity on all `qt_a7_*` quests (`>= 134`)
## - `>= 240` scripted world events (`>= 720` branches) & `>= 150` CastLife scenarios (`>= 244` featured)
## - InteractionValidator clean: `36/36` verbs, `>= 924` generic verb lines with `0` single-line buckets,
##   `>= 551` `person_lines`, `>= 290` `world_flag_lines`, `>= 200` `bond_lines`, `>= 240` `regional_rumours` (12+/region)
## - `world_names.json` unique `>= 120/150/150`
## - `1,494 / 1,494` (`100.0%`) bilingual VI/EN `world_place_lore.json` across ALL THREE fields (`look`, `lore`, `history`)

const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _QuestValidator = preload("res://src/gameplay/quests/quest_validator.gd")

const _L10N_VI_PLACE_LORE_PATH := "res://assets/data/l10n/vi/world_place_lore.json"
const _L10N_EN_PLACE_LORE_PATH := "res://assets/data/l10n/en/world_place_lore.json"


func _load_json_dict(path: String) -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(path)
	assert_false(txt.is_empty(), "%s must be readable" % path)
	var parsed: Variant = JSON.parse_string(txt)
	assert_true(parsed is Dictionary, "%s must parse as Dictionary" % path)
	return parsed as Dictionary


func _collect_sect_refs(node: Variant, valid_sects: Dictionary, found: Dictionary) -> void:
	if node is Dictionary:
		var d: Dictionary = node as Dictionary
		if str(d.get("mode", "")) == "named_key":
			var mk: String = str(d.get("key", ""))
			if valid_sects.has(mk):
				found[mk] = true
		for sk in ["sect", "sect_key"]:
			var sv: Variant = d.get(sk, "")
			if sv is String and valid_sects.has(str(sv)):
				found[str(sv)] = true
		var dt: String = str(d.get("type", ""))
		if dt == "sect_id" or dt == "place_owner" or dt == "sect_standing":
			var val: Variant = d.get("value", "")
			if val is String and valid_sects.has(str(val)):
				found[str(val)] = true
		for v in d.values():
			_collect_sect_refs(v, valid_sects, found)
	elif node is Array:
		for item in (node as Array):
			_collect_sect_refs(item, valid_sects, found)


func _template_grants_tree_point(tpl: Dictionary) -> bool:
	for ch_raw in Array(tpl.get("choices", [])):
		if not (ch_raw is Dictionary):
			continue
		var ch: Dictionary = ch_raw as Dictionary
		for fx_raw in Array(ch.get("always", [])):
			if fx_raw is Dictionary and str((fx_raw as Dictionary).get("type", "")) == "tree_point":
				return true
		for bk in ["success", "failure"]:
			var outcome: Variant = ch.get(bk, null)
			if outcome is Dictionary:
				for fx_raw in Array((outcome as Dictionary).get("effects", [])):
					if fx_raw is Dictionary and str((fx_raw as Dictionary).get("type", "")) == "tree_point":
						return true
	return false


# --- 1. Full Event Validation & Final Wave 10 Volume Floors --------------------------------------

func test_event_data_validator_passes_cleanly_with_act7_volume_floors() -> void:
	var gd: GameData = game_data()
	var res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(res.ok), "EventDataValidator.validate_all must succeed: %s" % str(res.errors))
	assert_eq(res.errors, [], "EventDataValidator must report 0 errors")
	assert_eq(res.warnings, [], "EventDataValidator must report 0 warnings: %s" % str(res.warnings))

	var stories_doc: Dictionary = gd.file("events_stories")
	var pulses_doc: Dictionary = gd.file("events_templates")
	var hooks_doc: Dictionary = gd.file("events_hooks")
	assert_true(Array(stories_doc.get("stories", [])).size() >= 304, "stories >= 304")
	assert_true(Array(stories_doc.get("events", [])).size() >= 957, "story events >= 957")
	assert_true(Array(pulses_doc.get("templates", [])).size() >= 170, "pulse templates >= 170")
	assert_true(Array(hooks_doc.get("templates", [])).size() >= 809, "hook templates >= 809")


# --- 2. 50/50 Explicit Sect Story Coverage Directly Inside events_stories.json -------------------

func test_all_50_sects_are_explicitly_represented_in_events_stories() -> void:
	var gd: GameData = game_data()
	var wh_doc: Dictionary = gd.file("world_history")
	var valid_sects: Dictionary = {}
	for s_raw in Array(wh_doc.get("sects", [])):
		if s_raw is Dictionary:
			var sk: String = str((s_raw as Dictionary).get("key", ""))
			if not sk.is_empty():
				valid_sects[sk] = true
	assert_eq(valid_sects.size(), 50, "world_history.json must define 50 active sects")

	var found: Dictionary = {}
	_collect_sect_refs(gd.file("events_stories"), valid_sects, found)

	var missing: Array = []
	for sk in valid_sects.keys():
		if not found.has(sk):
			missing.append(sk)
	assert_eq(missing, [], "All 50/50 sects must appear directly in events_stories.json; missing: %s" % str(missing))


# --- 3. 100% var_cmp Capstones, 48 Way Trials, 12 Sect-War/GP, Fallen Sects & Tournaments --------

func test_act7_stories_uniform_var_cmp_capstones_way_trials_fallen_sects_and_tournaments() -> void:
	var gd: GameData = game_data()
	var stories_doc: Dictionary = gd.file("events_stories")
	var stories: Array = Array(stories_doc.get("stories", []))
	var events: Array = Array(stories_doc.get("events", []))

	var ev_by_id: Dictionary = {}
	for ev_raw in events:
		if ev_raw is Dictionary:
			var ev: Dictionary = ev_raw as Dictionary
			ev_by_id[str(ev.get("id", ""))] = ev

	var act7_stories: int = 0
	var way_trial_stories: int = 0
	var sect_war_gp_stories: int = 0
	var fallen_sect_stories: int = 0
	var tournament_stories: int = 0
	var stories_missing_var_cmp: Array = []

	for st_raw in stories:
		if not (st_raw is Dictionary):
			continue
		var st: Dictionary = st_raw as Dictionary
		var sid: String = str(st.get("id", ""))
		if not sid.begins_with("story_a7"):
			continue
		act7_stories += 1
		if sid.begins_with("story_a7w_"):
			way_trial_stories += 1
		elif sid.begins_with("story_a7c_"):
			sect_war_gp_stories += 1
		elif sid.begins_with("story_a7f_"):
			fallen_sect_stories += 1
		elif sid.begins_with("story_a7t_"):
			tournament_stories += 1

		var has_var_cmp: bool = false
		for stg_raw in Array(st.get("stages", [])):
			if not (stg_raw is Dictionary):
				continue
			var eid: String = str((stg_raw as Dictionary).get("event_id", ""))
			var ev: Dictionary = Dictionary(ev_by_id.get(eid, {}))
			for ch_raw in Array(ev.get("choices", [])):
				if not (ch_raw is Dictionary):
					continue
				var ch: Dictionary = ch_raw as Dictionary
				var sc: Variant = ch.get("show_conditions", {})
				if bool(ch.get("visible_when_locked", false)) and sc is Dictionary and str((sc as Dictionary).get("type", "")) == "var_cmp":
					has_var_cmp = true
		if not has_var_cmp:
			stories_missing_var_cmp.append(sid)

	assert_true(act7_stories >= 128, "Act VII stories >= 128, got %d" % act7_stories)
	assert_true(way_trial_stories >= 48, "Dao Way trial stories (story_a7w_*) >= 48, got %d" % way_trial_stories)
	assert_true(sect_war_gp_stories >= 12, "Sect-War & Great-Project sagas (story_a7c_*) >= 12, got %d" % sect_war_gp_stories)
	assert_true(fallen_sect_stories >= 6, "Fallen-Sect ruin sagas (story_a7f_*) >= 6 (11/11 Fallen Sects), got %d" % fallen_sect_stories)
	assert_true(tournament_stories >= 4, "Grand Continental Tournaments (story_a7t_*) >= 4, got %d" % tournament_stories)
	assert_eq(
		stories_missing_var_cmp,
		[],
		"100%% of Act VII stories must carry a var_cmp Contract #4 VWL capstone; missing: %s" % str(stories_missing_var_cmp)
	)

	var act7_combat_events: int = 0
	var act7_vwl_choices: int = 0
	var act7_var_cmp_capstones: int = 0

	for ev_raw in events:
		if not (ev_raw is Dictionary):
			continue
		var ev: Dictionary = ev_raw as Dictionary
		var eid: String = str(ev.get("id", ""))
		if not eid.begins_with("st_a7"):
			continue
		var has_combat: bool = false
		for ch_raw in Array(ev.get("choices", [])):
			if not (ch_raw is Dictionary):
				continue
			var ch: Dictionary = ch_raw as Dictionary
			var chk: Variant = ch.get("check", {})
			if chk is Dictionary and str((chk as Dictionary).get("type", "")) == "combat":
				has_combat = true
				assert_false(
					str((chk as Dictionary).get("enemy", "")).is_empty(),
					"%s combat check must specify enemy" % eid
				)
			if bool(ch.get("visible_when_locked", false)):
				act7_vwl_choices += 1
				var sc: Variant = ch.get("show_conditions", {})
				if sc is Dictionary and str((sc as Dictionary).get("type", "")) == "var_cmp":
					act7_var_cmp_capstones += 1
					var h_vi: String = str(ch.get("lock_hint_vi", ""))
					var h_en: String = str(ch.get("lock_hint_en", ""))
					assert_true(
						h_vi.length() > 0 and h_vi.length() <= 120 and h_vi.count(":") == 1,
						"%s var_cmp capstone must have valid lock_hint_vi: '%s'" % [eid, h_vi]
					)
					assert_true(
						h_en.length() > 0 and h_en.length() <= 120 and h_en.count(":") == 1,
						"%s var_cmp capstone must have valid lock_hint_en: '%s'" % [eid, h_en]
					)
		if has_combat:
			act7_combat_events += 1

	assert_true(act7_combat_events >= 259, "Act VII combat-check story events >= 259, got %d" % act7_combat_events)
	assert_true(act7_vwl_choices >= 390, "Act VII VWL choices >= 390, got %d" % act7_vwl_choices)
	assert_true(act7_var_cmp_capstones >= 128, "Act VII var_cmp Contract #4 VWL capstones >= 128, got %d" % act7_var_cmp_capstones)


func _collect_act7_effect_schema_issues(
	ev: Dictionary, valid_talismans: Dictionary, valid_goods: Array, bad_talismans: Array, bad_shocks: Array
) -> void:
	var eid: String = str(ev.get("id", ""))
	for ch_raw in Array(ev.get("choices", [])):
		if not (ch_raw is Dictionary):
			continue
		var ch: Dictionary = ch_raw as Dictionary
		var buckets: Array = [Array(ch.get("always", []))]
		for bk in ["success", "failure"]:
			var outcome: Variant = ch.get(bk, null)
			if outcome is Dictionary:
				buckets.append(Array((outcome as Dictionary).get("effects", [])))
		for bucket in buckets:
			for fx_raw in bucket:
				if not (fx_raw is Dictionary):
					continue
				var fx: Dictionary = fx_raw as Dictionary
				var ft: String = str(fx.get("type", ""))
				if ft == "talisman":
					var tid: String = str(fx.get("talisman", "")).strip_edges()
					if fx.has("talisman_id") or tid.is_empty() or not valid_talismans.has(tid):
						bad_talismans.append("%s: %s" % [eid, str(fx)])
				elif ft == "market_shock":
					var gk: String = str(fx.get("good_kind", fx.get("class_id", ""))).strip_edges()
					if gk == "weapon" or not valid_goods.has(gk):
						bad_shocks.append("%s: good_kind=%s" % [eid, gk])


func test_act7_talisman_effects_and_market_shock_good_kinds_are_valid() -> void:
	var gd: GameData = game_data()
	var valid_talismans: Dictionary = {}
	for t_raw in Array(gd.file("crafting_talismans").get("talismans", [])):
		if t_raw is Dictionary:
			var tid: String = str((t_raw as Dictionary).get("id", "")).strip_edges()
			if not tid.is_empty():
				valid_talismans[tid] = true
	var valid_goods: Array = ["herb", "ore", "beast", "special", "pill", "talisman", "artifact"]

	var bad_talismans: Array = []
	var bad_shocks: Array = []

	for pair in [
		[Array(gd.file("events_stories").get("events", [])), "st_a7"],
		[Array(gd.file("events_templates").get("templates", [])), "ev_a7"],
		[Array(gd.file("events_hooks").get("templates", [])), "ev_a7"],
	]:
		var arr: Array = pair[0]
		var pref: String = str(pair[1])
		for ev_raw in arr:
			if not (ev_raw is Dictionary):
				continue
			var ev: Dictionary = ev_raw as Dictionary
			if str(ev.get("id", "")).begins_with(pref):
				_collect_act7_effect_schema_issues(ev, valid_talismans, valid_goods, bad_talismans, bad_shocks)

	for swe_raw in Array(gd.file("world_scripted_events").get("events", [])):
		if not (swe_raw is Dictionary):
			continue
		var swe: Dictionary = swe_raw as Dictionary
		var swid: String = str(swe.get("id", ""))
		if not swid.begins_with("swe_a7"):
			continue
		for br_raw in Array(swe.get("branches", [])):
			if not (br_raw is Dictionary):
				continue
			var mut: Variant = (br_raw as Dictionary).get("mutations", {})
			if not (mut is Dictionary):
				continue
			var ms_raw: Variant = (mut as Dictionary).get("market_shock", null)
			var ms_list: Array = ms_raw as Array if ms_raw is Array else ([ms_raw] if ms_raw is Dictionary else [])
			for ms_item in ms_list:
				if ms_item is Dictionary:
					var gk: String = str((ms_item as Dictionary).get("good_kind", (ms_item as Dictionary).get("class_id", ""))).strip_edges()
					if gk == "weapon" or not valid_goods.has(gk):
						bad_shocks.append("%s: good_kind=%s" % [swid, gk])

	for sc_raw in Array(gd.file("cast_life_events").get("scenarios", [])):
		if not (sc_raw is Dictionary):
			continue
		var sc: Dictionary = sc_raw as Dictionary
		var scid: String = str(sc.get("id", ""))
		if not scid.begins_with("cl_a7"):
			continue
		for oc_raw in Array(sc.get("outcomes", [])):
			if not (oc_raw is Dictionary):
				continue
			var ms_raw2: Variant = (oc_raw as Dictionary).get("market_shock", null)
			var ms_list2: Array = ms_raw2 as Array if ms_raw2 is Array else ([ms_raw2] if ms_raw2 is Dictionary else [])
			for ms_item2 in ms_list2:
				if ms_item2 is Dictionary:
					var gk2: String = str((ms_item2 as Dictionary).get("good_kind", (ms_item2 as Dictionary).get("class_id", ""))).strip_edges()
					if gk2 == "weapon" or not valid_goods.has(gk2):
						bad_shocks.append("%s: good_kind=%s" % [scid, gk2])

	assert_eq(bad_talismans, [], "0 Act VII talisman effects may omit 'talisman' or use 'talisman_id': %s" % str(bad_talismans))
	assert_eq(bad_shocks, [], "0 Act VII market_shock entries may use invalid good_kind ('weapon', etc.): %s" % str(bad_shocks))


# --- 4. Zero Repeatable tree_point Pulses/Hooks & 7 Starved Lifecycle Hooks ----------------------

func test_zero_repeatable_tree_point_and_all_7_starved_hooks_populated() -> void:
	var gd: GameData = game_data()
	var pulses: Array = Array(gd.file("events_templates").get("templates", []))
	var hooks: Array = Array(gd.file("events_hooks").get("templates", []))

	var bad_pulses: Array = []
	for p_raw in pulses:
		if not (p_raw is Dictionary):
			continue
		var p: Dictionary = p_raw as Dictionary
		var pid: String = str(p.get("id", ""))
		if not pid.begins_with("ev_a7"):
			continue
		var one_shot: bool = bool(p.get("once_per_life", false)) or bool(p.get("once_per_world", false))
		if _template_grants_tree_point(p) and not one_shot:
			bad_pulses.append(pid)
	assert_eq(bad_pulses, [], "Act VII pulses must have 0 repeatable tree_point grants: %s" % str(bad_pulses))

	var bad_hooks: Array = []
	var hook_counts: Dictionary = {}
	for h_raw in hooks:
		if not (h_raw is Dictionary):
			continue
		var h: Dictionary = h_raw as Dictionary
		var hid: String = str(h.get("id", ""))
		var one_shot: bool = bool(h.get("once_per_life", false)) or bool(h.get("once_per_world", false))
		if _template_grants_tree_point(h) and not one_shot:
			bad_hooks.append(hid)
		var hk: Variant = h.get("hook", null)
		if hk is String and not str(hk).is_empty():
			hook_counts[str(hk)] = int(hook_counts.get(str(hk), 0)) + 1
		elif hk is Array:
			for name_v in (hk as Array):
				var ns: String = str(name_v)
				hook_counts[ns] = int(hook_counts.get(ns, 0)) + 1
		for name_v in Array(h.get("hooks", [])):
			var ns2: String = str(name_v)
			hook_counts[ns2] = int(hook_counts.get(ns2, 0)) + 1

	assert_eq(bad_hooks, [], "Hook templates must have 0 repeatable tree_point grants: %s" % str(bad_hooks))

	for hook_name in [
		"on_join_sect",
		"on_leave_sect",
		"on_rank_change",
		"on_known_death",
		"on_year_start",
		"on_realm_enter",
		"on_talk",
	]:
		var cnt: int = int(hook_counts.get(hook_name, 0))
		assert_true(cnt >= 8, "Hook '%s' must have >= 8 templates, got %d" % [hook_name, cnt])


# --- 5. Quests (100% 2-Offer Uniformity), Scripted World Events & CastLife Scenarios -------------

func test_quests_scripted_world_events_and_cast_life_coverage() -> void:
	var gd: GameData = game_data()

	assert_eq(_QuestValidator.validate_rules(gd), [], "QuestValidator.validate_rules must report 0 errors")
	assert_eq(_QuestValidator.validate_templates(gd), [], "QuestValidator.validate_templates must report 0 errors")
	var q_tpls: Array = Array(gd.file("quest_templates").get("templates", []))
	assert_true(q_tpls.size() >= 200, "quest_templates >= 200, got %d" % q_tpls.size())

	var single_offer_a7: Array = []
	var a7_quest_count: int = 0
	for q_raw in q_tpls:
		if not (q_raw is Dictionary):
			continue
		var q: Dictionary = q_raw as Dictionary
		var qid: String = str(q.get("id", ""))
		if not qid.begins_with("qt_a7_"):
			continue
		a7_quest_count += 1
		var offers: Variant = q.get("offer_text", [])
		if not (offers is Array) or (offers as Array).size() < 2:
			single_offer_a7.append(qid)
	assert_true(a7_quest_count >= 134, "Act VII quest templates >= 134, got %d" % a7_quest_count)
	assert_eq(
		single_offer_a7,
		[],
		"100%% of Act VII quests (qt_a7_*) must have >= 2 offer_text variants; failing: %s" % str(single_offer_a7)
	)

	var swe_events: Array = Array(gd.file("world_scripted_events").get("events", []))
	assert_true(swe_events.size() >= 240, "world_scripted_events >= 240, got %d" % swe_events.size())
	var total_branches: int = 0
	for swe_raw in swe_events:
		if swe_raw is Dictionary:
			total_branches += Array((swe_raw as Dictionary).get("branches", [])).size()
	assert_true(total_branches >= 720, "world_scripted_events total branches >= 720, got %d" % total_branches)

	var cl_doc: Dictionary = gd.file("cast_life_events")
	assert_true(Array(cl_doc.get("scenarios", [])).size() >= 150, "cast_life scenarios >= 150")
	assert_true(Array(cl_doc.get("featured_cast", [])).size() >= 244, "cast_life featured_cast >= 244")


# --- 6. Dialogue Voices (0 Single-Line Buckets), 240 Rumours (12+/Region) & World Names ----------

func test_dialogue_voices_rumours_and_world_names_coverage() -> void:
	var gd: GameData = game_data()
	assert_eq(InteractionValidator.validate(gd), [], "InteractionValidator must report 0 errors")

	var dl: Dictionary = gd.file("npc_dialogue_lines")
	var verb_map: Dictionary = Dictionary(dl.get("lines", {}))
	assert_eq(verb_map.size(), 36, "npc_dialogue_lines must cover all 36/36 verbs")
	var total_verb_lines: int = 0
	var single_line_buckets: Array = []
	for verb_k in verb_map.keys():
		var outcomes_raw: Variant = verb_map[verb_k]
		if not (outcomes_raw is Dictionary):
			continue
		var outcomes: Dictionary = outcomes_raw as Dictionary
		for out_k in outcomes.keys():
			var buckets_raw: Variant = outcomes[out_k]
			if not (buckets_raw is Dictionary):
				continue
			var buckets: Dictionary = buckets_raw as Dictionary
			for b_k in buckets.keys():
				var arr_raw: Variant = buckets[b_k]
				if arr_raw is Array:
					var sz: int = (arr_raw as Array).size()
					total_verb_lines += sz
					if sz <= 1:
						single_line_buckets.append("%s.%s.%s" % [str(verb_k), str(out_k), str(b_k)])

	assert_true(total_verb_lines >= 924, "generic dialogue verb lines >= 924, got %d" % total_verb_lines)
	assert_eq(
		single_line_buckets,
		[],
		"All generic dialogue verb buckets must have >= 2 lines (0 single-line buckets); thin: %s" % str(single_line_buckets.slice(0, 10))
	)
	assert_true(Dictionary(dl.get("person_lines", {})).size() >= 551, "person_lines >= 551")
	assert_true(Array(dl.get("world_flag_lines", [])).size() >= 290, "world_flag_lines >= 290")
	assert_true(Array(dl.get("bond_lines", [])).size() >= 200, "bond_lines >= 200")

	var rumours: Array = Array(dl.get("regional_rumours", []))
	assert_true(rumours.size() >= 240, "regional_rumours >= 240, got %d" % rumours.size())
	var reg_counts: Dictionary = {}
	for r_raw in rumours:
		if not (r_raw is Dictionary):
			continue
		var r: Dictionary = r_raw as Dictionary
		var rids: Variant = r.get("region_ids", null)
		if rids is Array:
			for rid in (rids as Array):
				var rk: int = int(rid)
				reg_counts[rk] = int(reg_counts.get(rk, 0)) + 1
		elif r.has("region_id"):
			var rk2: int = int(r.get("region_id", 0))
			reg_counts[rk2] = int(reg_counts.get(rk2, 0)) + 1
	for rid in range(1, 21):
		var rc: int = int(reg_counts.get(rid, 0))
		assert_true(rc >= 12, "Region %d must have >= 12 regional rumours, got %d" % [rid, rc])

	var wn: Dictionary = gd.file("world_names")
	for spec in [
		["surnames", 120],
		["given_male", 150],
		["given_female", 150],
	]:
		var field: String = str(spec[0])
		var floor_n: int = int(spec[1])
		var arr: Array = Array(wn.get(field, []))
		var seen: Dictionary = {}
		for entry in arr:
			seen[str(entry)] = true
		assert_eq(seen.size(), arr.size(), "world_names.%s must contain only unique entries" % field)
		assert_true(seen.size() >= floor_n, "world_names.%s >= %d, got %d" % [field, floor_n, seen.size()])


# --- 7. 100.0% Continent Bilingual Place-Lore Across ALL THREE Fields (1,494 / 1,494) ------------

func test_all_1494_places_have_distinct_bilingual_vi_en_lore() -> void:
	var gd: GameData = game_data()
	var base_places: Dictionary = Dictionary(gd.file("world_place_lore").get("places", {}))
	var vi_records: Dictionary = Dictionary(_load_json_dict(_L10N_VI_PLACE_LORE_PATH).get("records", {}))
	var en_records: Dictionary = Dictionary(_load_json_dict(_L10N_EN_PLACE_LORE_PATH).get("records", {}))

	assert_eq(base_places.size(), 1494, "world_place_lore.json must define all 1,494 places")
	assert_eq(vi_records.size(), 1494, "l10n/vi/world_place_lore.json must cover all 1,494 places")
	assert_eq(en_records.size(), 1494, "l10n/en/world_place_lore.json must cover all 1,494 places")

	var untranslated_look: Array = []
	var untranslated_lore: Array = []
	var untranslated_history: Array = []

	for pid_raw in base_places.keys():
		var pid: String = str(pid_raw)
		var vi_rec: Dictionary = Dictionary(vi_records.get(pid, {}))
		var en_rec: Dictionary = Dictionary(en_records.get(pid, {}))

		var vi_look: String = str(vi_rec.get("look", "")).strip_edges()
		var en_look: String = str(en_rec.get("look", "")).strip_edges()
		if vi_look.is_empty() or en_look.is_empty() or vi_look == en_look:
			untranslated_look.append(pid)

		var vi_lore: String = str(vi_rec.get("lore", "")).strip_edges()
		var en_lore: String = str(en_rec.get("lore", "")).strip_edges()
		if vi_lore.is_empty() or en_lore.is_empty() or vi_lore == en_lore:
			untranslated_lore.append(pid)

		var vi_hist: String = str(vi_rec.get("history", "")).strip_edges()
		var en_hist: String = str(en_rec.get("history", "")).strip_edges()
		if vi_hist.is_empty() or en_hist.is_empty() or vi_hist == en_hist:
			untranslated_history.append(pid)

	assert_eq(
		untranslated_look,
		[],
		"All 1,494/1,494 places must have distinct non-empty VI/EN look (%d failing, sample: %s)" % [
			untranslated_look.size(),
			str(untranslated_look.slice(0, 10)),
		]
	)
	assert_eq(
		untranslated_lore,
		[],
		"All 1,494/1,494 places must have distinct non-empty VI/EN lore (%d failing, sample: %s)" % [
			untranslated_lore.size(),
			str(untranslated_lore.slice(0, 10)),
		]
	)
	assert_eq(
		untranslated_history,
		[],
		"All 1,494/1,494 places must have distinct non-empty VI/EN history (%d failing, sample: %s)" % [
			untranslated_history.size(),
			str(untranslated_history.slice(0, 10)),
		]
	)
