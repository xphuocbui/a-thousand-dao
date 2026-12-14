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

const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventValidator = preload("res://src/gameplay/events/event_validator.gd")
const _EventResolver = preload("res://src/gameplay/events/event_resolver.gd")

const _VALID_NPC_MODES: Array[String] = [
	"",
	"none",
	"bound",
	"new",
	"beast",
	"existing_sect",
	"sect_mate",
	"existing_any",
	"known",
	"past_tie",
	"cast_key",
	"flag",
]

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


# === Act VIII Deepening & Validation ===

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
	var story_checked: int = 0
	for s_raw in Array(gd.file("events_stories").get("stories", [])):
		var sid: String = str((s_raw as Dictionary).get("id", ""))
		if sid.begins_with("story_a8"):
			story_checked += 1
			assert_true(es_vi.has(sid), "l10n/vi/events_stories missing %s" % sid)
			assert_true(es_en.has(sid), "l10n/en/events_stories missing %s" % sid)
	assert_true(story_checked > 0, "checked > 0 story_a8 stories")
	var ev_checked: int = 0
	for e_raw in Array(gd.file("events_stories").get("events", [])):
		var eid: String = str((e_raw as Dictionary).get("id", ""))
		if eid.begins_with("st_a8"):
			ev_checked += 1
			assert_true(es_vi.has(eid), "l10n/vi/events_stories missing %s" % eid)
			assert_true(es_en.has(eid), "l10n/en/events_stories missing %s" % eid)
	assert_true(ev_checked > 0, "checked > 0 st_a8 story events")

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
		var dom_checked: int = 0
		for rec_raw in Array(gd.file(dom).get(list_k, [])):
			var rid: String = str((rec_raw as Dictionary).get("id", ""))
			if rid.begins_with(pref):
				dom_checked += 1
				assert_true(vi_recs.has(rid), "l10n/vi/%s missing %s" % [dom, rid])
				assert_true(en_recs.has(rid), "l10n/en/%s missing %s" % [dom, rid])
		assert_true(dom_checked > 0, "checked > 0 %s records matching %s" % [dom, pref])

	# SWE chronicles
	var swe_vi: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/world_scripted_events.json").get("records", {}))
	var swe_en: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/world_scripted_events.json").get("records", {}))
	var swe_checked: int = 0
	for swe_raw in Array(gd.file("world_scripted_events").get("events", [])):
		var swe: Dictionary = swe_raw as Dictionary
		if str(swe.get("id", "")).begins_with("swe_a8_"):
			for br_raw in Array(swe.get("branches", [])):
				swe_checked += 1
				var cid: String = str(Dictionary((br_raw as Dictionary).get("chronicle", {})).get("id", ""))
				assert_true(swe_vi.has(cid), "l10n/vi/world_scripted_events missing %s" % cid)
				assert_true(swe_en.has(cid), "l10n/en/world_scripted_events missing %s" % cid)
	assert_true(swe_checked > 0, "checked > 0 swe_a8_ branches")

	# CastLife outcomes
	var cl_vi: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/cast_life_events.json").get("records", {}))
	var cl_en: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/cast_life_events.json").get("records", {}))
	var cl_checked: int = 0
	for sc_raw in Array(gd.file("cast_life_events").get("scenarios", [])):
		var sc: Dictionary = sc_raw as Dictionary
		var scid: String = str(sc.get("id", ""))
		if scid.begins_with("cl_a8_"):
			for oc_raw in Array(sc.get("outcomes", [])):
				cl_checked += 1
				var oid: String = str((oc_raw as Dictionary).get("id", "default"))
				var key: String = "scenario.%s.%s" % [scid, oid]
				assert_true(cl_vi.has(key), "l10n/vi/cast_life_events missing %s" % key)
				assert_true(cl_en.has(key), "l10n/en/cast_life_events missing %s" % key)
	assert_true(cl_checked > 0, "checked > 0 cl_a8_ outcomes")

	# WFL dialogue lines
	var ndl_vi_ids: Dictionary = {}
	for x in Array(_load_json_dict("res://assets/data/l10n/vi/npc_dialogue_lines.json").get("world_flag_lines", [])):
		if x is Dictionary:
			ndl_vi_ids[str((x as Dictionary).get("id", ""))] = true
	var ndl_en_ids: Dictionary = {}
	for x in Array(_load_json_dict("res://assets/data/l10n/en/npc_dialogue_lines.json").get("world_flag_lines", [])):
		if x is Dictionary:
			ndl_en_ids[str((x as Dictionary).get("id", ""))] = true
	var wfl_checked: int = 0
	for w_raw in Array(gd.file("npc_dialogue_lines").get("world_flag_lines", [])):
		var wid: String = str((w_raw as Dictionary).get("id", ""))
		if "_a8_" in wid:
			wfl_checked += 1
			assert_true(ndl_vi_ids.has(wid), "l10n/vi/npc_dialogue_lines missing %s" % wid)
			assert_true(ndl_en_ids.has(wid), "l10n/en/npc_dialogue_lines missing %s" % wid)
	assert_true(wfl_checked > 0, "checked > 0 _a8_ world_flag_lines")


# --- Helpers for Live Engine Hardening Checks ----------------------------------------------------

func _build_act8_mini_world(gd: GameData, realm_idx: int = 4, sect_id: String = "") -> Dictionary:
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Trung Nguyên", "continent_id": 1, "places": []})
	var pl_id: String = db.add(
		"places",
		{
			"name": "Bến Sương",
			"type": "tran",
			"kind": "town",
			"region_id": reg_id,
			"danger": 2,
			"density": 1.0,
			"holder": "",
			"sect_id": "",
			"links": [],
			"qi": {"density": 1.0, "shares": {}},
		}
	)
	db.put(
		"sects",
		{
			"id": "thien_xu",
			"key": "thien_xu",
			"name": "Thiên Xu Tông",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": pl_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
		}
	)
	db.put(
		"sects",
		{
			"id": "s_lang_dao_rec",
			"key": "lang_dao",
			"name": "Lăng Đạo Tông",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": pl_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
		}
	)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var items := ItemFactory.new(gd)
	var c := Character.new()
	c.id = db.add(
		"people",
		{
			"name": "Lâm Thanh",
			"alive": true,
			"is_player": true,
			"realm_index": realm_idx,
			"stage": 0,
			"location_id": pl_id,
			"sect_id": sect_id,
			"sect_rank": "noi_mon" if sect_id != "" else "",
			"age": 80.0,
			"linh_thach": 500,
			"thien_phu": {
				"ngo_tinh": 60,
				"can_cot": 60,
				"than_hon": 60,
				"khi_van": 60,
				"dao_tam": 60,
				"mi_luc": 60,
			},
		}
	)
	c.name = "Lâm Thanh"
	c.realm_index = realm_idx
	c.stage = 0
	c.level = int(Ladder.band(gd, realm_idx)[0])
	c.location_id = pl_id
	c.sect_id = sect_id
	c.sect_rank = "noi_mon" if sect_id != "" else ""
	c.linh_thach = 500
	c.vitality = 1.0
	c.thien_phu = {
		"ngo_tinh": 60,
		"can_cot": 60,
		"than_hon": 60,
		"khi_van": 60,
		"dao_tam": 60,
		"mi_luc": 60,
	}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"kim": 60.0, "moc": 50.0}
	db.put("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true
	var npc_id: String = db.add(
		"people",
		{
			"name": "Hàn Khách",
			"alive": true,
			"is_player": false,
			"realm_index": realm_idx,
			"stage": 0,
			"location_id": pl_id,
			"sect_id": "",
			"linh_thach": 300,
			"thien_phu": {
				"ngo_tinh": 50,
				"can_cot": 50,
				"than_hon": 50,
				"khi_van": 50,
				"dao_tam": 50,
				"mi_luc": 50,
			},
		}
	)
	var sheet := StatSheet.build(c, gd, db, null)
	return {
		"db": db,
		"builds": builds,
		"items": items,
		"c": c,
		"sheet": sheet,
		"pl_id": pl_id,
		"npc_id": npc_id,
	}


func _assert_no_has_flag_value_false(node: Variant, label: String) -> void:
	if node is Dictionary:
		var d: Dictionary = node as Dictionary
		if str(d.get("type", "")) == "has_flag" and d.has("value") and typeof(d["value"]) == TYPE_BOOL:
			assert_true(
				bool(d["value"]),
				"%s must not use has_flag with value: false (use {'type': 'not', 'item': ...})" % label
			)
		for item in Array(d.get("items", [])):
			_assert_no_has_flag_value_false(item, label)
		if d.has("item"):
			_assert_no_has_flag_value_false(d.get("item"), label)
		if d.has("cond"):
			_assert_no_has_flag_value_false(d.get("cond"), label)


func _cond_mentions_flag(node: Variant, flag_name: String) -> bool:
	if node is Dictionary:
		var d: Dictionary = node as Dictionary
		if str(d.get("type", "")) == "has_flag":
			var fn: String = str(d.get("flag", d.get("value", ""))).strip_edges()
			if fn == flag_name:
				return true
		for item in Array(d.get("items", [])):
			if _cond_mentions_flag(item, flag_name):
				return true
		if d.has("item") and _cond_mentions_flag(d.get("item"), flag_name):
			return true
		if d.has("cond") and _cond_mentions_flag(d.get("cond"), flag_name):
			return true
	return false


func _find_choice_cond_mentioning_flag(ev: Dictionary, flag_name: String) -> Dictionary:
	for ch_raw in Array(ev.get("choices", [])):
		if not (ch_raw is Dictionary):
			continue
		var sc: Variant = (ch_raw as Dictionary).get("show_conditions", {})
		if sc is Dictionary and _cond_mentions_flag(sc, flag_name):
			return sc as Dictionary
	return {}


# --- 5. Live EventValidator.normalize Across All Act VIII Events ---------------------------------

func test_act8_event_validator_normalize_and_live_effect_invariants() -> void:
	var gd: GameData = game_data()
	var w: Dictionary = _build_act8_mini_world(gd, 4, "")
	var db: WorldDB = w.db
	var builds: BuildGenerator = w.builds
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var npc_id: String = str(w.npc_id)
	var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1260, 0, "vi")
	var validator := _EventValidator.new(gd, db, builds)

	var valid_tie_kinds: Dictionary = {"debt": true}
	for sk in Ties.SOFT:
		valid_tie_kinds[str(sk)] = true
	for pk in Ties.PINNED:
		valid_tie_kinds[str(pk)] = true

	# Check all Act VIII story start/stage conditions for zero has_flag value:false leaves
	# and record story scopes.other mode per stage event for purse-target resolution.
	var story_other_mode_by_ev: Dictionary = {}
	for st_raw in Array(gd.file("events_stories").get("stories", [])):
		if not (st_raw is Dictionary):
			continue
		var st: Dictionary = st_raw as Dictionary
		var sid: String = str(st.get("id", ""))
		if not sid.begins_with("story_a8"):
			continue
		_assert_no_has_flag_value_false(Dictionary(st.get("start", {})).get("conditions", {}), "%s.start.conditions" % sid)
		var st_scopes: Dictionary = Dictionary(st.get("scopes", {})) if st.get("scopes") is Dictionary else {}
		var st_other_def: Dictionary = (
			Dictionary(st_scopes.get("other", {})) if st_scopes.get("other") is Dictionary else {}
		)
		var st_other_mode: String = str(st_other_def.get("mode", "")).strip_edges()
		for sg_raw in Array(st.get("stages", [])):
			if sg_raw is Dictionary:
				var sgd: Dictionary = sg_raw as Dictionary
				var sgev: String = str(sgd.get("event_id", "")).strip_edges()
				if sgev != "":
					story_other_mode_by_ev[sgev] = st_other_mode
				if sgd.has("conditions"):
					_assert_no_has_flag_value_false(
						sgd.get("conditions", {}),
						"%s.stage.%s" % [sid, str(sgd.get("id", ""))]
					)

	var event_sources: Array = [
		["events_stories", "events", "st_a8"],
		["events_templates", "templates", "ev_a8p_"],
		["events_hooks", "templates", "ev_a8h_"],
	]
	var checked_events: int = 0
	var checked_ties: int = 0

	for spec in event_sources:
		var dom: String = str(spec[0])
		var list_k: String = str(spec[1])
		var pref: String = str(spec[2])
		for rec_raw in Array(gd.file(dom).get(list_k, [])):
			if not (rec_raw is Dictionary):
				continue
			var rec: Dictionary = rec_raw as Dictionary
			var eid: String = str(rec.get("id", ""))
			if not eid.begins_with(pref):
				continue
			checked_events += 1

			# Condition AST: zero has_flag value:false leaves
			if rec.has("conditions"):
				_assert_no_has_flag_value_false(rec.get("conditions"), "%s.conditions" % eid)
			for wm_raw in Array(rec.get("weight_mods", [])):
				if wm_raw is Dictionary and (wm_raw as Dictionary).has("conditions"):
					_assert_no_has_flag_value_false((wm_raw as Dictionary).get("conditions"), "%s.weight_mods" % eid)

			# npc.mode must match EventTemplateSource._bind_npc set
			var npc_raw: Variant = rec.get("npc", null)
			var ev_npc_mode: String = ""
			if npc_raw is Dictionary:
				ev_npc_mode = str((npc_raw as Dictionary).get("mode", "")).strip_edges()
				assert_true(
					_VALID_NPC_MODES.has(ev_npc_mode),
					"%s has invalid npc.mode '%s'" % [eid, ev_npc_mode]
				)
			var ev_story_other_mode: String = str(story_other_mode_by_ev.get(eid, ""))

			# Stamp choices so EventValidator.normalize processes every choice (including conditional ones)
			var raw_copy: Dictionary = rec.duplicate(true)
			var raw_choices: Array = Array(raw_copy.get("choices", []))
			for ci in raw_choices.size():
				if raw_choices[ci] is Dictionary:
					var chd: Dictionary = raw_choices[ci] as Dictionary
					if chd.has("show_conditions"):
						_assert_no_has_flag_value_false(chd.get("show_conditions"), "%s.choices[%d].show_conditions" % [eid, ci])
					chd["_lock_stamped"] = true
					if bool(chd.get("visible_when_locked", false)):
						chd["locked"] = false
			raw_copy["npc"] = {"id_resolved": npc_id}
			raw_copy["story_anchor_id"] = npc_id

			var norm_res: Dictionary = validator.normalize(raw_copy, ctx, rng(8800 + checked_events), "template:" + eid)
			assert_true(
				bool(norm_res.get("ok", false)),
				"EventValidator.normalize must succeed on %s: %s" % [eid, str(norm_res.get("error", ""))]
			)
			var bad_warnings: Array = []
			for w_raw in Array(norm_res.get("warnings", [])):
				var ws: String = str(w_raw).to_lower()
				if ("dropped" in ws) or ("unknown effect" in ws) or ("unknown " in ws) or ("stripped" in ws):
					bad_warnings.append(str(w_raw))
			assert_eq(
				bad_warnings,
				[],
				"EventValidator.normalize reported dropped/unknown-effect warnings on %s: %s"
				% [eid, str(bad_warnings)]
			)
			var norm_ev: Dictionary = Dictionary(norm_res.get("event", {}))
			var norm_choices: Array = Array(norm_ev.get("choices", []))
			assert_true(
				norm_choices.size() >= raw_choices.size(),
				"%s normalized choice count %d < authored %d" % [eid, norm_choices.size(), raw_choices.size()]
			)

			for ci in raw_choices.size():
				var rch: Dictionary = raw_choices[ci] as Dictionary
				var nch: Dictionary = norm_choices[ci] as Dictionary
				var rchk: Dictionary = Dictionary(rch.get("check", {})) if rch.get("check") is Dictionary else {}
				var rchk_type: String = str(rchk.get("type", "none"))
				if rchk_type == "combat" or rchk_type == "stat":
					for afx_raw in Array(rch.get("always", [])):
						if not (afx_raw is Dictionary):
							continue
						var afx: Dictionary = afx_raw as Dictionary
						var aft: String = str(afx.get("type", ""))
						var bad_always: bool = false
						if aft in ["dao_glimpse", "tu_vi", "tree_point", "grant_trait", "talisman", "set_flag"]:
							bad_always = true
						elif aft == "linh_thach":
							var lt_amt: Variant = afx.get("amount", 0)
							if (
								((typeof(lt_amt) == TYPE_INT or typeof(lt_amt) == TYPE_FLOAT) and float(lt_amt) > 0.0)
								or afx.has("budget_frac")
							):
								bad_always = true
						elif aft == "tie_add":
							var tk_a: String = str(afx.get("kind", "friend")).strip_edges()
							if tk_a == "friend" or tk_a == "debt":
								bad_always = true
						elif aft == "sect_standing":
							var ss_amt: Variant = afx.get("amount", 0)
							if (typeof(ss_amt) == TYPE_INT or typeof(ss_amt) == TYPE_FLOAT) and float(ss_amt) > 0.0:
								bad_always = true
						assert_false(
							bad_always,
							"%s.choices[%d].always: %s check choice must not place positive reward '%s' in always"
							% [eid, ci, rchk_type, aft]
						)
				var bucket_pairs: Array = [
					[Array(rch.get("always", [])), Array(nch.get("always", [])), "always"],
					[
						Array(Dictionary(rch.get("success", {})).get("effects", [])),
						Array(Dictionary(nch.get("success", {})).get("effects", [])),
						"success",
					],
				]
				if rch.has("failure") and rch.get("failure") is Dictionary:
					bucket_pairs.append(
						[
							Array(Dictionary(rch.get("failure", {})).get("effects", [])),
							Array(Dictionary(nch.get("failure", {})).get("effects", [])),
							"failure",
						]
					)
				for pair in bucket_pairs:
					var raw_b: Array = pair[0]
					var norm_b: Array = pair[1]
					var bname: String = str(pair[2])
					for rfx_raw in raw_b:
						if not (rfx_raw is Dictionary):
							continue
						var rfx: Dictionary = rfx_raw as Dictionary
						var rft: String = str(rfx.get("type", ""))
						if rft == "tie_add" and rfx.has("holder"):
							var rhl: String = str(rfx.get("holder", "")).strip_edges()
							assert_true(
								rhl == "player" or rhl == "npc",
								"%s.choices[%d].%s: invalid tie_add holder '%s' (must be 'player' or 'npc')"
								% [eid, ci, bname, rhl]
							)
						if rft == "linh_thach":
							var rsrc: String = str(rfx.get("source", "")).strip_edges()
							var ramt: Variant = rfx.get("amount", 0)
							var is_pos_lt: bool = (
								((typeof(ramt) == TYPE_INT or typeof(ramt) == TYPE_FLOAT) and float(ramt) > 0.0)
								or rfx.has("budget_frac")
							)
							if is_pos_lt and (rsrc == "other_purse" or rsrc == "victim"):
								var t_npc: String = str(rfx.get("npc", "event_npc")).strip_edges()
								if t_npc == "":
									t_npc = "event_npc"
								var res_mode: String = ""
								if t_npc == "other":
									res_mode = ev_story_other_mode if ev_story_other_mode != "" else ev_npc_mode
								elif t_npc == "event_npc" or t_npc == "npc":
									res_mode = (
										ev_npc_mode
										if (ev_npc_mode != "" and ev_npc_mode != "none")
										else ev_story_other_mode
									)
								else:
									res_mode = "cast_key"
								assert_false(
									res_mode == "new",
									"%s.choices[%d].%s: positive linh_thach source='%s' targets npc='%s' resolving to mode='new' (0 purse)"
									% [eid, ci, bname, rsrc, t_npc]
								)
							var want_sect: String = str(rfx.get("sect", "")).strip_edges()
							if want_sect != "":
								var preserved: bool = false
								for nfx_raw in norm_b:
									if (
										nfx_raw is Dictionary
										and str((nfx_raw as Dictionary).get("type", "")) == "linh_thach"
										and str((nfx_raw as Dictionary).get("sect", "")) == want_sect
									):
										preserved = true
										break
								assert_true(
									preserved,
									"%s.choices[%d].%s: EventValidator.normalize dropped explicit linh_thach.sect '%s'"
									% [eid, ci, bname, want_sect]
								)
					for nfx_raw in norm_b:
						if not (nfx_raw is Dictionary):
							continue
						var nfx: Dictionary = nfx_raw as Dictionary
						var ft: String = str(nfx.get("type", ""))
						if ft == "tie_add" or ft == "tie_strengthen" or ft == "tie_weaken":
							checked_ties += 1
							var tk: String = str(nfx.get("kind", ""))
							assert_true(
								valid_tie_kinds.has(tk),
								"%s.choices[%d].%s: invalid %s kind '%s' (must be in Ties.SOFT/Ties.PINNED/debt)"
								% [eid, ci, bname, ft, tk]
							)
							if ft == "tie_add":
								var nhl: String = str(nfx.get("holder", "")).strip_edges()
								assert_true(
									nhl == "player" or nhl == "npc",
									"%s.choices[%d].%s: normalized tie_add holder '%s' must be 'player' or 'npc'"
									% [eid, ci, bname, nhl]
								)

	assert_eq(checked_events, 179, "Expected 179 live Act VIII events (119 story + 24 pulse + 36 hook), got %d" % checked_events)
	assert_true(checked_ties > 0, "Expected Act VIII events to exercise live tie_add validation")


# --- 6. Live EventConditions.evaluate Negation ("not" + "has_flag") ------------------------------

func test_act8_event_conditions_not_has_flag_negation() -> void:
	var gd: GameData = game_data()
	var ev_by_id: Dictionary = {}
	for ev_raw in Array(gd.file("events_stories").get("events", [])):
		if ev_raw is Dictionary:
			var ev: Dictionary = ev_raw as Dictionary
			ev_by_id[str(ev.get("id", ""))] = ev

	var db := WorldDB.new()
	var story_inst: String = "st_inst_act8_neg"
	var env: Dictionary = {
		"story": {"id": story_inst, "variables": {}},
		"now_season": 100,
	}

	# st_a8h_02_3a: negated story flag st_a8h02_page_burned
	assert_true(ev_by_id.has("st_a8h_02_3a"), "st_a8h_02_3a must exist in live events_stories")
	var sc_02: Dictionary = _find_choice_cond_mentioning_flag(ev_by_id["st_a8h_02_3a"], "st_a8h02_page_burned")
	assert_false(sc_02.is_empty(), "st_a8h_02_3a must gate a choice on st_a8h02_page_burned")
	_assert_no_has_flag_value_false(sc_02, "st_a8h_02_3a")
	assert_true(
		_EventConditions.evaluate(sc_02, env, gd, db),
		"st_a8h_02_3a must evaluate TRUE when st_a8h02_page_burned is unset"
	)
	_EventStore.set_flag(db, story_inst, "st_a8h02_page_burned", -1, true)
	assert_false(
		_EventConditions.evaluate(sc_02, env, gd, db),
		"st_a8h_02_3a must evaluate FALSE when st_a8h02_page_burned is set"
	)

	# st_a8h_05_4a: leverage >= 1 AND st_a8h05_key_copy_known AND NOT st_a8h05_trap_sprung
	assert_true(ev_by_id.has("st_a8h_05_4a"), "st_a8h_05_4a must exist in live events_stories")
	var sc_05: Dictionary = _find_choice_cond_mentioning_flag(ev_by_id["st_a8h_05_4a"], "st_a8h05_trap_sprung")
	assert_false(sc_05.is_empty(), "st_a8h_05_4a must gate a choice on st_a8h05_trap_sprung")
	_assert_no_has_flag_value_false(sc_05, "st_a8h_05_4a")
	_EventStore.set_var(db, story_inst, "leverage", 2)
	_EventStore.set_flag(db, story_inst, "st_a8h05_key_copy_known", -1, true)
	assert_true(
		_EventConditions.evaluate(sc_05, env, gd, db),
		"st_a8h_05_4a must evaluate TRUE when leverage>=1, key_copy_known set, and trap_sprung unset"
	)
	_EventStore.set_flag(db, story_inst, "st_a8h05_trap_sprung", -1, true)
	assert_false(
		_EventConditions.evaluate(sc_05, env, gd, db),
		"st_a8h_05_4a must evaluate FALSE when st_a8h05_trap_sprung is set"
	)

	# st_a8h_06_3: NOT st_a8h06_hall_shut AND ash_temper >= 2
	assert_true(ev_by_id.has("st_a8h_06_3"), "st_a8h_06_3 must exist in live events_stories")
	var sc_06: Dictionary = _find_choice_cond_mentioning_flag(ev_by_id["st_a8h_06_3"], "st_a8h06_hall_shut")
	assert_false(sc_06.is_empty(), "st_a8h_06_3 must gate a choice on st_a8h06_hall_shut")
	_assert_no_has_flag_value_false(sc_06, "st_a8h_06_3")
	_EventStore.set_var(db, story_inst, "ash_temper", 2)
	assert_true(
		_EventConditions.evaluate(sc_06, env, gd, db),
		"st_a8h_06_3 must evaluate TRUE when ash_temper>=2 and st_a8h06_hall_shut is unset"
	)
	_EventStore.set_flag(db, story_inst, "st_a8h06_hall_shut", -1, true)
	assert_false(
		_EventConditions.evaluate(sc_06, env, gd, db),
		"st_a8h_06_3 must evaluate FALSE when st_a8h06_hall_shut is set"
	)


# --- 7. Live EventResolver._money_holder Explicit Sect Resolution --------------------------------

func test_act8_event_resolver_money_holder_explicit_sect() -> void:
	var gd: GameData = game_data()
	var w: Dictionary = _build_act8_mini_world(gd, 4, "")
	var db: WorldDB = w.db
	var builds: BuildGenerator = w.builds
	var items: ItemFactory = w.items
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var pl_id: String = str(w.pl_id)

	assert_eq(c.sect_id, "", "precondition: character has no sect_id")
	assert_eq(str(db.get_record("places", pl_id).get("holder", "")), "", "precondition: place has empty holder")

	var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1260, 0, "vi")
	var validator := _EventValidator.new(gd, db, builds)
	var resolver := _EventResolver.new(gd, db, builds, items)

	# 1. EventValidator.normalize preserves explicit "sect" on linh_thach
	var raw_ev := {
		"title": "Thù Lao Thiên Xu",
		"text": "Tông môn thanh toán phần thù lao theo khế ước.",
		"choices": [
			{
				"label": "Nhận thù lao",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Ngươi thu túi linh thạch.",
					"effects": [{"type": "linh_thach", "amount": 50, "source": "sect", "sect": "thien_xu"}],
				},
			},
			{
				"label": "Từ chối",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi khước từ.", "effects": []},
			},
		],
	}
	var norm_res: Dictionary = validator.normalize(raw_ev, ctx, rng(8901), "test:explicit_sect")
	assert_true(bool(norm_res.get("ok", false)), "explicit sect test event must normalize")
	var norm_ev_s: Dictionary = Dictionary(norm_res.get("event", {}))
	var norm_ch0: Dictionary = Array(norm_ev_s.get("choices", []))[0] as Dictionary
	var norm_fx: Dictionary = Array(Dictionary(norm_ch0.get("success", {})).get("effects", []))[0] as Dictionary
	assert_eq(str(norm_fx.get("source", "")), "sect", "EventValidator must preserve linh_thach source='sect'")
	assert_eq(str(norm_fx.get("sect", "")), "thien_xu", "EventValidator must preserve explicit linh_thach sect='thien_xu'")

	# 2. EventResolver._money_holder resolves "sect:thien_xu" even when c.sect_id == "" and pl.holder == ""
	var ev_stub: Dictionary = {"place_id": pl_id, "sect_id": ""}
	var resolved_direct: String = resolver._money_holder("sect", c, ev_stub, norm_fx, 50)
	assert_eq(
		resolved_direct,
		"sect:thien_xu",
		"EventResolver._money_holder must resolve 'sect:thien_xu' from explicit fx.sect when c.sect_id and pl.holder are empty"
	)

	# 3. Explicit sect key also resolves to its sect record id when id != key
	var resolved_by_key: String = resolver._money_holder(
		"sect", c, ev_stub, {"type": "linh_thach", "amount": 50, "source": "sect", "sect": "lang_dao"}, 50
	)
	assert_eq(
		resolved_by_key,
		"sect:s_lang_dao_rec",
		"EventResolver._money_holder must resolve explicit sect key to matching sect record id"
	)

	# 4. Omitted/empty fx.sect preserves fallback order: event.sect_id -> c.sect_id -> pl.sect_id / pl.holder
	var fx_no_sect: Dictionary = {"type": "linh_thach", "amount": 50, "source": "sect"}
	assert_eq(
		resolver._money_holder("sect", c, {"place_id": pl_id, "sect_id": "thien_xu"}, fx_no_sect, 50),
		"sect:thien_xu",
		"Fallback 1: event.sect_id"
	)
	c.sect_id = "thien_xu"
	assert_eq(
		resolver._money_holder("sect", c, ev_stub, fx_no_sect, 50),
		"sect:thien_xu",
		"Fallback 2: c.sect_id"
	)
	c.sect_id = ""
	var pl_rec: Dictionary = db.get_record("places", pl_id)
	pl_rec["sect_id"] = "thien_xu"
	assert_eq(
		resolver._money_holder("sect", c, ev_stub, fx_no_sect, 50),
		"sect:thien_xu",
		"Fallback 3: pl.sect_id"
	)
	pl_rec.erase("sect_id")
	pl_rec["holder"] = "thien_xu"
	assert_eq(
		resolver._money_holder("sect", c, ev_stub, fx_no_sect, 50),
		"sect:thien_xu",
		"Fallback 4: pl.holder (when pl.sect_id key absent)"
	)
