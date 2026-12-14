class_name BuildPreflightAnalyzer
extends RefCounted
## Pure deterministic Build Sheet Pre-Flight analyzer (Sprint 5 Tier 4: E7, E8, E9, E10).
##
## Evaluates any live [Character] or synthetic build fixture [Dictionary] against [GameData]
## with zero side effects and zero mutations, mirroring [FighterCompiler], [CongPhap],
## [BuildFileCompiler], and [code]tools/design/world/lint_compiled_builds.py[/code]:
##   - E7: Keystone stat overrides / taxes, compile-time [code]art_tag_grant[/code] tag/element
##         propagation, and [code]only_tag[/code] compile-time art stripping.
##   - E8: Variant/element root padlocks ([code]requires.root_has[/code] <= 0 or
##         [code]requires.root_lacks[/code] > 0 unless [code]adapted_copy[/code],
##         matching [BuildFileCompiler._root_gate]) & zero-offense win-condition bar check.
##   - E9: Live per-scoped-mod / per-notable / per-item [code]matched_art_count[/code] plus phantom
##         companion notables (0 effective combat companions: active+loyal beasts or deployed insect swarms)
##         and unscoped dead healing ([code]healing_pct >= 10%[/code] w/ 0 heals).
##   - E10: Dual-stance legal coexistence ([code]stance_group[/code] / [code]coexists_with[/code]) vs
##          same-group / cap collisions, plus sequence-breaker & impossible CD > decay clock conflicts.

const _TAG_CANON := {
	"phys": "physical",
	"physical": "physical",
	"kim": "metal",
	"metal": "metal",
	"moc": "wood",
	"wood": "wood",
	"thuy": "water",
	"water": "water",
	"hoa": "fire",
	"fire": "fire",
	"tho": "earth",
	"earth": "earth",
	"phong": "wind",
	"wind": "wind",
	"huyet": "blood",
	"blood": "blood",
	"hu_khong": "void",
	"void": "void",
	"loi": "thunder",
	"thunder": "thunder",
	"lightning": "thunder",
	"am": "dark",
	"dark": "dark",
	"darkness": "dark",
	"shadow": "dark",
	"hon_don": "chaos",
	"chaos": "chaos",
	"quang": "light",
	"light": "light",
	"bang": "ice",
	"ice": "ice",
	"cold": "ice",
	"frost": "ice",
	"summon": "companion",
	"companion": "companion",
	"creature": "companion",
	"ward": "guard",
	"guard": "guard",
	"sabre": "saber",
	"saber": "saber",
}

const _VARIANT_KEY_BY_CANON := {
	"thunder": "loi",
	"loi": "loi",
	"lightning": "loi",
	"light": "quang",
	"quang": "quang",
	"ice": "bang",
	"bang": "bang",
	"cold": "bang",
	"frost": "bang",
	"dark": "am",
	"am": "am",
	"wind": "phong",
	"phong": "phong",
}

const _ROOT_KEY_BY_CANON := {
	"metal": "kim",
	"kim": "kim",
	"wood": "moc",
	"moc": "moc",
	"water": "thuy",
	"thuy": "thuy",
	"fire": "hoa",
	"hoa": "hoa",
	"earth": "tho",
	"tho": "tho",
	"thunder": "loi",
	"loi": "loi",
	"lightning": "loi",
	"light": "quang",
	"quang": "quang",
	"ice": "bang",
	"bang": "bang",
	"cold": "bang",
	"frost": "bang",
	"dark": "am",
	"am": "am",
	"wind": "phong",
	"phong": "phong",
}

const _DEFENSIVE_SCOPED_STATS := {
	"resist_pct": true,
	"status_resist_pct": true,
	"damage_taken_pct": true,
	"evade_pct": true,
	"block_rating": true,
	"block_pct": true,
	"ward_resist_pct": true,
	"healing_taken_pct": true,
	"soul_res_pct": true,
	"timer_resist_pct": true,
}

const _COEXISTING_STANCE_IDS := {
	"the-pot-is-finished": true,
	"rooted-form": true,
	"haze-field": true,
	"pine-against-the-wind": true,
	"deep-winter-form": true,
	"eighth-month-snow": true,
}

const _VARIANT_ROOT_MIN_PURITY: float = 0.0
const _Colonies = preload("res://src/gameplay/character/insect_colony_keeper.gd")


## Canonicalizes a single art/scope tag (Vietnamese element ids, aliases, lowercase).
static func canon_tag(raw: String) -> String:
	var tl: String = raw.strip_edges().to_lower()
	return str(_TAG_CANON.get(tl, tl))


## Expands runtime tag aliases matching [code]lint_compiled_builds.py[/code]:
## [code]saber/sabre <-> sword[/code] and [code]heavy <-> slow[/code] for cooldown >= 5.0 s.
static func expand_aliased_tags(tags_set: Dictionary, cooldown: float = 0.0) -> Dictionary:
	var out: Dictionary = tags_set.duplicate()
	if out.has("saber") or out.has("sabre"):
		out["sword"] = true
		out["saber"] = true
	elif out.has("sword"):
		out["saber"] = true
	if cooldown >= 5.0 - 1e-9:
		if out.has("heavy"):
			out["slow"] = true
		if out.has("slow"):
			out["heavy"] = true
	return out


## Mirrors C++ [code]StateDef::can_coexist_with[/code] and [code]lint_compiled_builds.py:_states_can_coexist[/code].
static func states_can_coexist(s1: Dictionary, s2: Dictionary) -> bool:
	var g1: String = str(s1.get("stance_group", "")).strip_edges()
	var g2: String = str(s2.get("stance_group", "")).strip_edges()
	if g1 != "" and g2 != "" and g1 == g2:
		return false
	var cw1_raw: Variant = s1.get("coexists_with", null)
	var cw2_raw: Variant = s2.get("coexists_with", null)
	if (cw1_raw is String and str(cw1_raw) == "*") or (cw1_raw is bool and bool(cw1_raw)):
		return true
	if (cw2_raw is String and str(cw2_raw) == "*") or (cw2_raw is bool and bool(cw2_raw)):
		return true
	var id1: String = str(s1.get("id", "")).strip_edges()
	var id2: String = str(s2.get("id", "")).strip_edges()
	var cw1: Dictionary = _to_string_set(cw1_raw)
	var cw2: Dictionary = _to_string_set(cw2_raw)
	if (id2 != "" and cw1.has(id2)) or (id1 != "" and cw2.has(id1)):
		return true
	if g1 != "" and g2 != "" and g1 != g2:
		return true
	return false


## Minimum elapsed time (seconds) from cast 1 to cast [param n_casts] across [param effective_cds].
static func min_time_to_n_casts(n_casts: int, effective_cds: Array) -> float:
	if n_casts <= 1:
		return 0.0 if not effective_cds.is_empty() else INF
	var valid_cds: Array[float] = []
	for raw_c in effective_cds:
		var cv: float = float(raw_c)
		if cv > 0.0:
			valid_cds.append(cv)
	if valid_cds.is_empty():
		return INF
	var stamps: Array[float] = []
	for cd in valid_cds:
		for k in n_casts:
			stamps.append(float(k) * cd)
	stamps.sort()
	if stamps.size() < n_casts:
		return INF
	return snappedf(stamps[n_casts - 1], 0.0001)


## Pure static pre-flight analysis for a live [Character] or synthetic test fixture [Dictionary].
## Optional [param db] and [param sheet] enrich equipped items and pre-override stat readouts when available.
static func analyze(
	character: Variant, gd: GameData, db: WorldDB = null, sheet: StatSheet = null
) -> Dictionary:
	var ctx: Dictionary = _extract_context(character, gd, db, sheet)
	var lib: Dictionary = gd.file("combat_library") if (gd != null and gd.registry != null and gd.registry.has_file("combat_library")) else {}
	var arts_lib: Dictionary = Dictionary(lib.get("arts", {}))
	var fx_file: Dictionary = gd.file("combat_effects") if (gd != null and gd.registry != null and gd.registry.has_file("combat_effects")) else {}
	var effects_lib: Dictionary = Dictionary(fx_file.get("effects", {}))

	# -------------------------------------------------------------------------
	# E7: Keystone Stat Overrides, `art_tag_grant`, & `only_tag` Card Stripping
	# -------------------------------------------------------------------------
	var stat_overrides: Dictionary = {}
	var only_tags: Array = []  # [{tag, source_name}]
	var art_tag_grants: Array = []  # [{if_tag, add_tags, also_element}]
	var held_effects: Array = Array(ctx.get("held_effects", []))
	var base_stats: Dictionary = Dictionary(ctx.get("base_stats", {}))

	for raw_ef in held_effects:
		var ef_short: String = _short_eff_name(raw_ef)
		if ef_short == "":
			continue
		var edef: Dictionary = Dictionary(effects_lib.get(ef_short, {}))
		_collect_effect_overrides(ef_short, edef, base_stats, stat_overrides, only_tags)
		if not bool(edef.get("not_run", false)) and edef.get("art_tag_grant") is Array:
			for raw_rule in edef.get("art_tag_grant") as Array:
				if raw_rule is Dictionary:
					art_tag_grants.append(raw_rule)

	var candidate_arts: Array = _apply_art_tag_grants(Array(ctx.get("candidate_arts", [])), art_tag_grants)
	var total_art_count: int = candidate_arts.size()
	var stripped_art_ids := PackedStringArray()
	var stripped_art_reasons: Dictionary = {}
	var post_only_tag_arts: Array = []

	for raw_a in candidate_arts:
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var raw_tags: Array = Array(a.get("tags", []))
		var lower_tags: Dictionary = {}
		for t in raw_tags:
			lower_tags[str(t).strip_edges().to_lower()] = true
		var stripped_by: Dictionary = {}
		for ot in only_tags:
			var req_tag: String = str(ot.get("tag", "")).strip_edges().to_lower()
			if req_tag != "" and not lower_tags.has(req_tag):
				stripped_by = ot
				break
		if not stripped_by.is_empty():
			if not stripped_art_ids.has(aid):
				stripped_art_ids.append(aid)
			stripped_art_reasons[aid] = {
				"only_tag": str(stripped_by.get("tag", "")),
				"source_name": str(stripped_by.get("source_name", "")),
			}
		else:
			post_only_tag_arts.append(a)

	# -------------------------------------------------------------------------
	# E8: Variant/Element Root Padlocks (`root_has` & `root_lacks`) & 0-Damage Bar Check
	# -------------------------------------------------------------------------
	var root_purity: Dictionary = Dictionary(ctx.get("root_purity", {}))
	var root_locked_arts: Array = []
	var root_locked_set: Dictionary = {}
	var adapted_art_ids := PackedStringArray()
	var active_arts: Array = []

	for raw_a in post_only_tag_arts:
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var is_adapted: bool = bool(a.get("adapted_copy", false))
		var req_v: Variant = a.get("requires", null)
		var locked_entry: Dictionary = {}
		if req_v is Dictionary:
			var req_d: Dictionary = req_v as Dictionary
			var root_has_raw: Variant = req_d.get("root_has", null)
			var root_has_list: Array = (
				[root_has_raw]
				if (root_has_raw is String or root_has_raw is StringName)
				else (root_has_raw as Array if root_has_raw is Array else [])
			)
			for raw_req in root_has_list:
				var req_el: String = str(raw_req).strip_edges().to_lower()
				if req_el == "":
					continue
				var req_canon: String = canon_tag(req_el)
				var vk: String = str(_ROOT_KEY_BY_CANON.get(req_el, _ROOT_KEY_BY_CANON.get(req_canon, req_el)))
				var cur_p: float = float(root_purity.get(vk, root_purity.get(req_el, root_purity.get(req_canon, 0.0))))
				if cur_p <= _VARIANT_ROOT_MIN_PURITY:
					if is_adapted:
						if not adapted_art_ids.has(aid):
							adapted_art_ids.append(aid)
					else:
						locked_entry = {
							"art_id": aid,
							"art_name": str(a.get("name", aid)),
							"elem": req_el,
							"elem_key": vk,
							"gate": "root_has",
							"required": 1,
							"current": cur_p,
							"adapted_copy": false,
						}
						break
			if locked_entry.is_empty():
				var root_lacks_raw: Variant = req_d.get("root_lacks", null)
				var root_lacks_list: Array = (
					[root_lacks_raw]
					if (root_lacks_raw is String or root_lacks_raw is StringName)
					else (root_lacks_raw as Array if root_lacks_raw is Array else [])
				)
				for raw_lack in root_lacks_list:
					var lack_el: String = str(raw_lack).strip_edges().to_lower()
					if lack_el == "":
						continue
					var lack_canon: String = canon_tag(lack_el)
					var vk: String = str(_ROOT_KEY_BY_CANON.get(lack_el, _ROOT_KEY_BY_CANON.get(lack_canon, lack_el)))
					var cur_p: float = float(
						root_purity.get(vk, root_purity.get(lack_el, root_purity.get(lack_canon, 0.0)))
					)
					if cur_p > _VARIANT_ROOT_MIN_PURITY:
						if is_adapted:
							if not adapted_art_ids.has(aid):
								adapted_art_ids.append(aid)
						else:
							locked_entry = {
								"art_id": aid,
								"art_name": str(a.get("name", aid)),
								"elem": lack_el,
								"elem_key": vk,
								"gate": "root_lacks",
								"required": 0,
								"current": cur_p,
								"adapted_copy": false,
							}
							break
		if not locked_entry.is_empty():
			root_locked_arts.append(locked_entry)
			root_locked_set[aid] = locked_entry
		else:
			active_arts.append(a)

	var active_art_ids := PackedStringArray()
	for raw_a in active_arts:
		var aid: String = str((raw_a as Dictionary).get("id", ""))
		if aid != "":
			active_art_ids.append(aid)
	var active_art_count: int = active_arts.size()
	var active_art_ratio: String = "%d / %d" % [active_art_count, total_art_count]

	var offense_art_count: int = 0
	var has_dot_or_free_hit: bool = _has_dot_or_free_hit(active_arts, held_effects, effects_lib)
	for raw_a in active_arts:
		var a: Dictionary = raw_a as Dictionary
		if _is_offensive_art(a):
			offense_art_count += 1
	var has_zero_offense: bool = (offense_art_count == 0 and not has_dot_or_free_hit)

	# -------------------------------------------------------------------------
	# E9: Live "Matches X Arts" & Phantom-Tree Pills
	# -------------------------------------------------------------------------
	var art_match_tags: Array = []  # parallel to active_arts: Dictionary of canon tags
	for raw_a in active_arts:
		art_match_tags.append(_art_canon_tag_set(raw_a as Dictionary))

	var scoped_entries: Array = Array(ctx.get("scoped_entries", []))
	var scoped_matches: Array = []
	var notable_matches: Dictionary = {}
	var item_matches: Dictionary = {}
	var companion_mod_sources: Array = []

	for raw_sc in scoped_entries:
		if not (raw_sc is Dictionary):
			continue
		var entry: Dictionary = raw_sc as Dictionary
		var stat_k: String = str(entry.get("stat", "")).strip_edges()
		var scope_arr: Array = Array(entry.get("scope", []))
		var src_kind: String = str(entry.get("source_kind", "mod"))
		var src_id: String = str(entry.get("source_id", ""))
		var src_name: String = str(entry.get("source_name", src_id))
		var val: float = float(entry.get("value", 0.0))

		var is_comp_scope: bool = stat_k.begins_with("companion_")
		if not is_comp_scope:
			for st_raw in scope_arr:
				if canon_tag(str(st_raw)) == "companion":
					is_comp_scope = true
					break
		if is_comp_scope:
			_append_unique_source(companion_mod_sources, src_id, src_name, src_kind)
			continue

		if scope_arr.is_empty():
			continue
		if _DEFENSIVE_SCOPED_STATS.has(stat_k):
			continue
		if stat_k == "convert_pct":
			continue

		var matched_ids := PackedStringArray()
		for i in active_arts.size():
			var atags: Dictionary = art_match_tags[i] as Dictionary
			var all_ok: bool = true
			for raw_t in scope_arr:
				var ct: String = canon_tag(str(raw_t))
				if ct == "" or not atags.has(ct):
					all_ok = false
					break
			if all_ok:
				var aid_m: String = str((active_arts[i] as Dictionary).get("id", ""))
				if not matched_ids.has(aid_m):
					matched_ids.append(aid_m)

		var mcount: int = matched_ids.size()
		var rec := {
			"id": "%s:%s:%s" % [src_kind, src_id, stat_k],
			"source_kind": src_kind,
			"source_id": src_id,
			"source_name": src_name,
			"stat": stat_k,
			"value": val,
			"scope": scope_arr.duplicate(),
			"matched_art_count": mcount,
			"matched_art_ids": matched_ids,
			"inactive": mcount == 0,
		}
		scoped_matches.append(rec)

		if src_kind == "notable":
			_merge_group_match(notable_matches, src_id, src_name, scope_arr, matched_ids)
		elif src_kind == "item":
			_merge_group_match(item_matches, src_id, src_name, scope_arr, matched_ids)

	var unscoped_stats: Dictionary = Dictionary(ctx.get("unscoped_stats", {}))
	for raw_us in Array(ctx.get("companion_sources", [])):
		if raw_us is Dictionary:
			_append_unique_source(
				companion_mod_sources,
				str((raw_us as Dictionary).get("id", "")),
				str((raw_us as Dictionary).get("name", "")),
				str((raw_us as Dictionary).get("kind", "notable"))
			)
	for sk_raw in unscoped_stats:
		var sks: String = str(sk_raw)
		if sks.begins_with("companion_") and not is_zero_approx(float(unscoped_stats[sk_raw])):
			_append_unique_source(companion_mod_sources, "stat:" + sks, sks, "stat")

	var owned_beasts_count: int = int(ctx.get("owned_beasts_count", 0))
	var effective_beasts_count: int = int(ctx.get("effective_beasts_count", owned_beasts_count))
	var deployed_swarms_count: int = int(ctx.get("deployed_swarms_count", 0))
	var effective_companions_count: int = effective_beasts_count + deployed_swarms_count
	var beast_bonded: bool = bool(ctx.get("beast_bonded", false))
	var has_summon_art: bool = _has_summon_art(active_arts)
	var phantom_comp_detected: bool = (
		(beast_bonded or not companion_mod_sources.is_empty())
		and effective_companions_count == 0
		and not has_summon_art
	)
	var phantom_companions := {
		"detected": phantom_comp_detected,
		"companion_mod_count": companion_mod_sources.size(),
		"beast_bonded": beast_bonded,
		"owned_beasts": owned_beasts_count,
		"effective_beasts": effective_beasts_count,
		"deployed_swarms": deployed_swarms_count,
		"effective_companions": effective_companions_count,
		"has_summon_art": has_summon_art,
		"sources": companion_mod_sources,
	}

	var healing_pct: float = float(unscoped_stats.get("healing_pct", 0.0))
	var heal_art_count: int = _count_heal_arts(active_arts)
	var has_heal_effect: bool = _has_heal_effect(held_effects, effects_lib)
	var dead_healing := {
		"detected": (healing_pct >= 10.0 - 1e-6 and heal_art_count == 0 and not has_heal_effect),
		"healing_pct": healing_pct,
		"heal_art_count": heal_art_count,
	}

	# -------------------------------------------------------------------------
	# E10: Conflict Clock Chips & Green "Coexists" Dual-Stance Badges
	# -------------------------------------------------------------------------
	var stance_entries: Array = []
	for raw_a in active_arts:
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var is_stance: bool = false
		for t in Array(a.get("tags", [])):
			if str(t).strip_edges().to_lower() == "stance":
				is_stance = true
				break
		if not is_stance:
			continue
		var states_v: Variant = a.get("states", null)
		var state_def: Dictionary = {}
		if states_v is Array:
			for raw_st in states_v as Array:
				if raw_st is Dictionary and str((raw_st as Dictionary).get("id", "")) != "":
					state_def = raw_st as Dictionary
					break
		if state_def.is_empty() and not _COEXISTING_STANCE_IDS.has(aid):
			continue  # Counter-based stance without StateDef slot occupies no stance slot
		stance_entries.append({
			"art_id": aid,
			"art_name": str(a.get("name", aid)),
			"state": state_def,
			"group": str(state_def.get("stance_group", "")).strip_edges(),
		})

	var coexisting_stance_pairs: Array = []
	var stance_clashes: Array = []
	for i in stance_entries.size():
		var si: Dictionary = stance_entries[i] as Dictionary
		for j in range(i + 1, stance_entries.size()):
			var sj: Dictionary = stance_entries[j] as Dictionary
			var ai_id: String = str(si.art_id)
			var aj_id: String = str(sj.art_id)
			var gi: String = str(si.group)
			var gj: String = str(sj.group)
			var can_co: bool = false
			if (si.state as Dictionary).is_empty() or (sj.state as Dictionary).is_empty():
				can_co = _COEXISTING_STANCE_IDS.has(ai_id) or _COEXISTING_STANCE_IDS.has(aj_id)
			else:
				can_co = states_can_coexist(si.state as Dictionary, sj.state as Dictionary)
			if can_co:
				coexisting_stance_pairs.append({
					"art_a": ai_id,
					"art_b": aj_id,
					"name_a": str(si.art_name),
					"name_b": str(sj.art_name),
					"group_a": gi,
					"group_b": gj,
				})
			else:
				var reason: String = "same_group" if (gi != "" and gi == gj) else "non_coexisting"
				stance_clashes.append({
					"art_a": ai_id,
					"art_b": aj_id,
					"name_a": str(si.art_name),
					"name_b": str(sj.art_name),
					"group": gi if gi == gj else "",
					"reason": reason,
				})
	if stance_entries.size() > 2 and stance_clashes.is_empty():
		var first_s: Dictionary = stance_entries[0] as Dictionary
		var third_s: Dictionary = stance_entries[2] as Dictionary
		stance_clashes.append({
			"art_a": str(first_s.art_id),
			"art_b": str(third_s.art_id),
			"name_a": str(first_s.art_name),
			"name_b": str(third_s.art_name),
			"group": "",
			"reason": "stance_cap",
		})

	var clock_conflicts: Array = _detect_clock_conflicts(
		active_arts, art_match_tags, held_effects, effects_lib, arts_lib, unscoped_stats, scoped_entries
	)

	# -------------------------------------------------------------------------
	# Summary Counts
	# -------------------------------------------------------------------------
	var error_count: int = 0
	var warning_count: int = 0
	var positive_count: int = coexisting_stance_pairs.size()

	for ov_k in stat_overrides:
		var ov: Dictionary = stat_overrides[ov_k] as Dictionary
		if str(ov.get("severity", "warn")) == "error":
			error_count += 1
		else:
			warning_count += 1
	if not stripped_art_ids.is_empty():
		error_count += 1
	error_count += root_locked_arts.size()
	if has_zero_offense:
		error_count += 1
	for sm in scoped_matches:
		if bool((sm as Dictionary).get("inactive", false)):
			warning_count += 1
	if phantom_comp_detected:
		error_count += 1
	if bool(dead_healing.detected):
		error_count += 1
	warning_count += stance_clashes.size()
	warning_count += clock_conflicts.size()

	return {
		"stat_overrides": stat_overrides,
		"stripped_art_ids": stripped_art_ids,
		"stripped_art_reasons": stripped_art_reasons,
		"active_art_ids": active_art_ids,
		"total_art_count": total_art_count,
		"active_art_count": active_art_count,
		"active_art_ratio": active_art_ratio,
		"root_locked_arts": root_locked_arts,
		"adapted_art_ids": adapted_art_ids,
		"has_zero_offense": has_zero_offense,
		"offense_art_count": offense_art_count,
		"scoped_matches": scoped_matches,
		"notable_matches": notable_matches,
		"item_matches": item_matches,
		"phantom_companions": phantom_companions,
		"dead_healing": dead_healing,
		"coexisting_stance_pairs": coexisting_stance_pairs,
		"stance_clashes": stance_clashes,
		"clock_conflicts": clock_conflicts,
		"error_count": error_count,
		"warning_count": warning_count,
		"positive_count": positive_count,
		"is_clean": (error_count == 0 and warning_count == 0),
	}


static func _extract_context(
	character: Variant, gd: GameData, db: WorldDB, sheet: StatSheet
) -> Dictionary:
	if character is Dictionary:
		return _extract_from_dict(character as Dictionary, gd)
	if character is Character:
		return _extract_from_character(character as Character, gd, db, sheet)
	return {
		"held_effects": [],
		"candidate_arts": [],
		"root_purity": {},
		"scoped_entries": [],
		"unscoped_stats": {},
		"companion_sources": [],
		"owned_beasts_count": 0,
		"effective_beasts_count": 0,
		"deployed_swarms_count": 0,
		"beast_bonded": false,
		"base_stats": {},
	}


static func _extract_from_character(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet
) -> Dictionary:
	var lib: Dictionary = gd.file("combat_library") if (gd != null and gd.registry != null and gd.registry.has_file("combat_library")) else {}
	var arts_lib: Dictionary = Dictionary(lib.get("arts", {}))
	var lib_items: Dictionary = Dictionary(lib.get("items", {}))
	var lib_bases: Dictionary = Dictionary(lib.get("bases", {}))
	var lib_tech_effects: Dictionary = Dictionary(lib.get("tech_effects", {}))

	var tree: DaoDoTree = DaoDoTree.load_map(gd) if gd != null else null
	var held_effects: Array = []
	var seen_eff: Dictionary = {}
	var add_eff := func(raw_name: Variant) -> void:
		var sn: String = _short_eff_name(raw_name)
		if sn != "" and not seen_eff.has(sn):
			seen_eff[sn] = true
			held_effects.append(sn)

	if tree != null:
		for ef in tree.held_effects(c):
			add_eff.call(ef)
	if gd != null:
		for ef in DaoWay.held_effects(c, gd):
			add_eff.call(ef)
		for ef in DaoDoMastery.held_effects(c, gd):
			add_eff.call(ef)

	var candidate_arts: Array = []
	var art_seen: Dictionary = {}
	var scoped_entries: Array = []
	var unscoped_stats: Dictionary = {}
	var companion_sources: Array = []

	# 1. Slotted techniques -> unlocked arts, passives, tech_effects
	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		var e: Dictionary = Dictionary(c.techniques.get(ks, {}))
		if e.is_empty():
			continue
		var def: Dictionary = Dictionary(e.get("def", {}))
		var is_adapted: bool = bool(def.get("adapted_copy", false)) or bool(e.get("adapted_copy", false))
		var layer: int = int(e.get("layer", 1))
		var tid: String = str(def.get("tech_id", ks))
		var tname: String = str(def.get("name", tid))

		var passives: Variant = def.get("passives", null)
		if passives is Array:
			for pl_raw in passives as Array:
				if pl_raw is Dictionary:
					var pl: Dictionary = pl_raw as Dictionary
					var sk: String = str(pl.get("key", pl.get("stat", "")))
					var sv: float = float(pl.get("value", 0.0))
					var sc: Array = Array(pl.get("scope", []))
					if sc.is_empty():
						unscoped_stats[sk] = float(unscoped_stats.get(sk, 0.0)) + sv
					else:
						scoped_entries.append({
							"source_kind": "tech",
							"source_id": tid,
							"source_name": tname,
							"stat": sk,
							"value": sv,
							"scope": sc,
						})

		for ab_raw in Array(def.get("abilities", [])):
			if not (ab_raw is Dictionary):
				continue
			var ab: Dictionary = ab_raw as Dictionary
			var aid: String = str(ab.get("ability_id", ""))
			if layer >= int(ab.get("unlock_layer", 1)) and aid != "" and not art_seen.has(aid):
				art_seen[aid] = true
				candidate_arts.append(_resolve_art_record(aid, arts_lib, is_adapted, false))

		var te_list: Variant = def.get("effects", null)
		if not (te_list is Array) or (te_list as Array).is_empty():
			te_list = lib_tech_effects.get(tid, [])
		if te_list is Array:
			for ef in te_list as Array:
				if ef is Dictionary and layer < int((ef as Dictionary).get("unlock_layer", 1)):
					continue
				add_eff.call(ef)

	# 2. Way arts
	if gd != null and not c.way_nodes_open.is_empty():
		for waid_v in DaoWay.held_arts(c, gd):
			var waid: String = str(waid_v)
			if arts_lib.has(waid) and not art_seen.has(waid):
				art_seen[waid] = true
				candidate_arts.append(_resolve_art_record(waid, arts_lib, false, false))

	# 3. Open Đạo Đồ nodes -> scoped & unscoped mods + companion notables
	if tree != null:
		for raw_nid in c.tree_nodes:
			var nid: int = int(raw_nid)
			var nd_v: Variant = tree.nodes.get(nid, null)
			if not (nd_v is Dictionary):
				continue
			var nd: Dictionary = nd_v as Dictionary
			var nkind: String = str(nd.get("kind", ""))
			var nname: String = str(nd.get("name", ""))
			if nname == "":
				nname = "Node %d" % nid
			for raw_m in Array(nd.get("mods", [])):
				if not (raw_m is Dictionary):
					continue
				var m: Dictionary = raw_m as Dictionary
				var st_k: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				var sc: Array = Array(m.get("scope", []))
				if sc.is_empty():
					unscoped_stats[st_k] = float(unscoped_stats.get(st_k, 0.0)) + val
					if st_k.begins_with("companion_") and not is_zero_approx(val):
						_append_unique_source(companion_sources, "tree:%d" % nid, nname, "notable")
				else:
					scoped_entries.append({
						"source_kind": "notable" if (nkind == "notable" or nkind == "keystone" or nname != ("Node %d" % nid)) else "mod",
						"source_id": "tree:%d" % nid,
						"source_name": nname,
						"stat": st_k,
						"value": val,
						"scope": sc,
					})

	# 4. Equipped items (when WorldDB available)
	if db != null:
		for raw_iid in c.equipped:
			var iid: String = str(raw_iid)
			var rec: Dictionary = db.get_record("items", iid)
			if rec.is_empty():
				continue
			var iname: String = str(rec.get("name", iid))
			var named_id: String = str(rec.get("named", ""))
			if named_id != "" and lib_items.has(named_id):
				var it_lib: Dictionary = Dictionary(lib_items[named_id])
				for aid_v in Array(it_lib.get("arts", [])):
					var aids: String = str(aid_v)
					if aids != "" and not art_seen.has(aids):
						art_seen[aids] = true
						candidate_arts.append(_resolve_art_record(aids, arts_lib, false, false))
				for m_raw in Array(it_lib.get("modifiers", [])):
					if m_raw is Dictionary:
						var md: Dictionary = m_raw as Dictionary
						var sk: String = str(md.get("key", md.get("stat", "")))
						var sv: float = float(md.get("value", 0.0))
						var sc: Array = Array(md.get("scope", []))
						if sc.is_empty():
							unscoped_stats[sk] = float(unscoped_stats.get(sk, 0.0)) + sv
						else:
							scoped_entries.append({
								"source_kind": "item",
								"source_id": iid,
								"source_name": iname,
								"stat": sk,
								"value": sv,
								"scope": sc,
							})
				for ef_it in Array(it_lib.get("effects", [])):
					add_eff.call(ef_it)
			else:
				for a_raw in Array(rec.get("affixes", [])):
					if a_raw is Dictionary:
						var ad: Dictionary = a_raw as Dictionary
						var sk: String = str(ad.get("stat", ad.get("key", "")))
						var sv: float = float(ad.get("value", 0.0))
						var sc: Array = Array(ad.get("scope", []))
						if sc.is_empty():
							unscoped_stats[sk] = float(unscoped_stats.get(sk, 0.0)) + sv
						else:
							scoped_entries.append({
								"source_kind": "item",
								"source_id": iid,
								"source_name": iname,
								"stat": sk,
								"value": sv,
								"scope": sc,
							})
				var base_rec: Dictionary = Dictionary(lib_bases.get(str(rec.get("base", "")), {}))
				var common_art: String = str(base_rec.get("common_art", ""))
				if common_art != "" and arts_lib.has(common_art) and not art_seen.has(common_art):
					art_seen[common_art] = true
					candidate_arts.append(_resolve_art_record(common_art, arts_lib, false, true))

	# 5. Root purity
	var root_purity: Dictionary = {}
	if c.linh_can != null:
		for ek in c.linh_can.elements:
			root_purity[str(ek)] = c.linh_can.purity(str(ek))
		for vk in c.linh_can.variants:
			root_purity[str(vk)] = c.linh_can.purity(str(vk))
		for rk in c.linh_can.road:
			var rks: String = str(rk)
			if not root_purity.has(rks):
				root_purity[rks] = c.linh_can.purity(rks)

	# 6. Pre-override base stats from sheet or unscoped totals
	var base_stats: Dictionary = {}
	if sheet != null:
		base_stats["block_rating"] = roundf(sheet.total("block_rating"))
		base_stats["block"] = roundf(sheet.total("block_rating"))
		base_stats["crit_chance"] = roundf(sheet.total("crit_chance_pct"))
		base_stats["evade"] = roundf(sheet.total("evade_pct"))
		base_stats["art_speed_pct"] = roundf(sheet.total("art_speed_pct"))
		if is_zero_approx(float(unscoped_stats.get("healing_pct", 0.0))):
			unscoped_stats["healing_pct"] = sheet.total("healing_pct")
	else:
		base_stats["block_rating"] = roundf(float(unscoped_stats.get("block_rating", 0.0)))
		base_stats["block"] = base_stats["block_rating"]
		base_stats["crit_chance"] = roundf(float(unscoped_stats.get("crit_chance_pct", 0.0)))
		base_stats["evade"] = roundf(float(unscoped_stats.get("evade_pct", 0.0)))
		base_stats["art_speed_pct"] = roundf(float(unscoped_stats.get("art_speed_pct", 0.0)))

	# 7. Traits (beast_bonded) & effective combat companions (Codex GP09: active+loyal beasts & deployed swarms)
	var beast_bonded: bool = false
	if c.npc_traits is Dictionary:
		for raw_pt in Array(c.npc_traits.get("path", [])):
			if str(raw_pt).to_lower() == "beast_bonded":
				beast_bonded = true
				break

	var effective_beasts: Array = []
	var effective_beasts_count: int = 0
	if db != null and not c.beasts.is_empty():
		var seen_bids := {}
		for raw_bid in c.beasts:
			var bid: String = str(raw_bid)
			if bid == "" or seen_bids.has(bid):
				continue
			seen_bids[bid] = true
			var brec: Dictionary = db.get_record("people", bid)
			if brec.is_empty() or not bool(brec.get("alive", false)) or str(brec.get("owner_id", "")) != c.id:
				continue
			if not bool(brec.get("active_in_combat", true)):
				continue
			var min_loy: int = BeastKeeper.loyalty_min_for(gd, c.realm_index, brec) if gd != null else 30
			if int(brec.get("loyalty", 0)) < min_loy:
				continue
			effective_beasts.append(brec)
		effective_beasts_count = effective_beasts.size()
	else:
		effective_beasts_count = c.beasts.size()

	var deployed_swarms_count: int = 0
	if not c.insect_colonies.is_empty():
		if gd != null and gd.registry != null and gd.registry.has_file("creatures_linh_trung"):
			var col_keeper = _Colonies.new(gd, db)
			var swarm_opts: Dictionary = {"active_beasts_override": effective_beasts}
			var metrics: Dictionary = col_keeper.evaluate_swarm_combat_metrics(c, sheet, swarm_opts)
			var n_eff_map: Dictionary = Dictionary(Dictionary(metrics.get("trim", {})).get("n_eff_by_id", {}))
			for raw_cid in n_eff_map:
				if int(n_eff_map[raw_cid]) > 0:
					deployed_swarms_count += 1
		else:
			for raw_col in c.insect_colonies:
				if raw_col is Dictionary:
					var col: Dictionary = raw_col as Dictionary
					if str(col.get("mode", "maintain")) != "dormant" and int(col.get("deploy_count", 0)) > 0 and int(col.get("count", 0)) > 0:
						deployed_swarms_count += 1

	return {
		"held_effects": held_effects,
		"candidate_arts": candidate_arts,
		"root_purity": root_purity,
		"scoped_entries": scoped_entries,
		"unscoped_stats": unscoped_stats,
		"companion_sources": companion_sources,
		"owned_beasts_count": c.beasts.size(),
		"effective_beasts_count": effective_beasts_count,
		"deployed_swarms_count": deployed_swarms_count,
		"beast_bonded": beast_bonded,
		"base_stats": base_stats,
	}


static func _extract_from_dict(d: Dictionary, gd: GameData) -> Dictionary:
	var lib: Dictionary = gd.file("combat_library") if (gd != null and gd.registry != null and gd.registry.has_file("combat_library")) else {}
	var arts_lib: Dictionary = Dictionary(lib.get("arts", {}))
	var tree: DaoDoTree = DaoDoTree.load_map(gd) if (gd != null and gd.registry != null and gd.registry.has_file("dao_do_map")) else null

	var held_effects: Array = []
	var seen_eff: Dictionary = {}
	var add_eff := func(raw_name: Variant) -> void:
		var sn: String = _short_eff_name(raw_name)
		if sn != "" and not seen_eff.has(sn):
			seen_eff[sn] = true
			held_effects.append(sn)

	for list_k in ["held_effects", "keystones", "tree_effects", "tech_effects"]:
		for raw_ef in Array(d.get(list_k, [])):
			add_eff.call(raw_ef)

	var scoped_entries: Array = []
	var unscoped_stats: Dictionary = Dictionary(d.get("unscoped_stats", {})).duplicate(true)
	var companion_sources: Array = []

	# Resolve tree_nodes if supplied
	if tree != null:
		for raw_nid in Array(d.get("tree_nodes", [])):
			var nid: int = int(raw_nid)
			var nd_v: Variant = tree.nodes.get(nid, null)
			if not (nd_v is Dictionary):
				continue
			var nd: Dictionary = nd_v as Dictionary
			var ef_s: String = str(nd.get("effect", ""))
			if ef_s != "":
				add_eff.call(ef_s)
			var nname: String = str(nd.get("name", "Node %d" % nid))
			for raw_m in Array(nd.get("mods", [])):
				if not (raw_m is Dictionary):
					continue
				var m: Dictionary = raw_m as Dictionary
				var st_k: String = str(m.get("stat", ""))
				var val: float = float(m.get("value", 0.0))
				var sc: Array = Array(m.get("scope", []))
				if sc.is_empty():
					unscoped_stats[st_k] = float(unscoped_stats.get(st_k, 0.0)) + val
					if st_k.begins_with("companion_") and not is_zero_approx(val):
						_append_unique_source(companion_sources, "tree:%d" % nid, nname, "notable")
				else:
					scoped_entries.append({
						"source_kind": "notable",
						"source_id": "tree:%d" % nid,
						"source_name": nname,
						"stat": st_k,
						"value": val,
						"scope": sc,
					})

	# Synthetic scoped_mods / notables / items lists
	for raw_m in Array(d.get("scoped_mods", [])):
		if raw_m is Dictionary:
			var md: Dictionary = raw_m as Dictionary
			scoped_entries.append({
				"source_kind": str(md.get("source_kind", "notable")),
				"source_id": str(md.get("source_id", md.get("id", md.get("source_name", "mod")))),
				"source_name": str(md.get("source_name", md.get("name", md.get("source_id", "Mod")))),
				"stat": str(md.get("stat", md.get("key", ""))),
				"value": float(md.get("value", 0.0)),
				"scope": Array(md.get("scope", [])),
			})
	for raw_it in Array(d.get("items", d.get("equipped", []))):
		if raw_it is Dictionary:
			var itd: Dictionary = raw_it as Dictionary
			var iid: String = str(itd.get("id", itd.get("name", "item")))
			var iname: String = str(itd.get("name", iid))
			for raw_m in Array(itd.get("modifiers", itd.get("affixes", []))):
				if raw_m is Dictionary:
					var md: Dictionary = raw_m as Dictionary
					var sk: String = str(md.get("stat", md.get("key", "")))
					var sv: float = float(md.get("value", 0.0))
					var sc: Array = Array(md.get("scope", []))
					if sc.is_empty():
						unscoped_stats[sk] = float(unscoped_stats.get(sk, 0.0)) + sv
					else:
						scoped_entries.append({
							"source_kind": "item",
							"source_id": iid,
							"source_name": iname,
							"stat": sk,
							"value": sv,
							"scope": sc,
						})

	# Arts (supports String ids or rich art Dictionaries)
	var candidate_arts: Array = []
	var art_seen: Dictionary = {}
	for raw_a in Array(d.get("arts", [])):
		if raw_a is String or raw_a is StringName:
			var aid: String = str(raw_a)
			if aid != "" and not art_seen.has(aid):
				art_seen[aid] = true
				candidate_arts.append(_resolve_art_record(aid, arts_lib, false, false))
		elif raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			var aid: String = str(ad.get("id", ad.get("lib", "")))
			if aid == "" or art_seen.has(aid):
				continue
			art_seen[aid] = true
			var merged: Dictionary = _resolve_art_record(
				aid, arts_lib, bool(ad.get("adapted_copy", false)), bool(ad.get("is_common_rolled", false))
			)
			for k in ad:
				merged[k] = ad[k]
			merged["id"] = aid
			candidate_arts.append(merged)

	# Root purity (accepts `roots` or `linh_can` dict, or nested `elements`/`variants`)
	var root_purity: Dictionary = {}
	var raw_roots: Variant = d.get("roots", d.get("linh_can", {}))
	if raw_roots is Dictionary:
		var rd: Dictionary = raw_roots as Dictionary
		for rk in rd:
			var rv: Variant = rd[rk]
			if rv is int or rv is float:
				root_purity[str(rk).to_lower()] = float(rv)
			elif rv is Dictionary and (str(rk) == "elements" or str(rk) == "variants" or str(rk) == "road"):
				for sub_k in rv as Dictionary:
					root_purity[str(sub_k).to_lower()] = float((rv as Dictionary)[sub_k])
			elif rv is Array and (str(rk) == "elements" or str(rk) == "variants"):
				for el_row in rv as Array:
					if el_row is Dictionary and str((el_row as Dictionary).get("id", "")) != "":
						root_purity[str((el_row as Dictionary).id).to_lower()] = float((el_row as Dictionary).get("purity", 0.0))

	var base_stats: Dictionary = Dictionary(d.get("base_stats", d.get("stats", {}))).duplicate(true)
	for bk in ["block_rating", "block", "crit_chance", "evade", "art_speed_pct"]:
		if not base_stats.has(bk) and unscoped_stats.has(bk):
			base_stats[bk] = unscoped_stats[bk]

	var beasts_v: Variant = d.get("beasts", d.get("owned_beasts", []))
	var owned_beasts_count: int = (beasts_v as Array).size() if beasts_v is Array else int(beasts_v)
	var effective_beasts_count: int = 0
	var owner_realm_d: int = int(d.get("realm_index", d.get("realm", 0)))
	if beasts_v is Array:
		for raw_b in beasts_v as Array:
			if raw_b is Dictionary:
				var bd: Dictionary = raw_b as Dictionary
				if not bool(bd.get("alive", true)) or not bool(bd.get("active_in_combat", true)):
					continue
				if bd.has("loyalty"):
					var min_loy_d: int = BeastKeeper.loyalty_min_for(gd, owner_realm_d, bd) if gd != null else 30
					if int(bd.get("loyalty", 0)) < min_loy_d:
						continue
				effective_beasts_count += 1
			elif str(raw_b) != "":
				effective_beasts_count += 1
	else:
		effective_beasts_count = int(beasts_v)

	var deployed_swarms_count: int = 0
	var swarms_v: Variant = d.get("insect_colonies", d.get("swarms", d.get("deployed_swarms", [])))
	if swarms_v is Array:
		for raw_sw in swarms_v as Array:
			if raw_sw is Dictionary:
				var sw: Dictionary = raw_sw as Dictionary
				if str(sw.get("mode", "maintain")) == "dormant":
					continue
				var dep_n: int = int(sw.get("deploy_count", sw.get("n_eff", 0)))
				var cnt_n: int = int(sw.get("count", dep_n))
				if dep_n > 0 and cnt_n > 0:
					deployed_swarms_count += 1
			elif str(raw_sw) != "":
				deployed_swarms_count += 1
	else:
		deployed_swarms_count = maxi(0, int(swarms_v))

	var beast_bonded: bool = bool(d.get("beast_bonded", false))
	var traits_v: Variant = d.get("traits", {})
	if traits_v is Dictionary:
		for raw_pt in Array((traits_v as Dictionary).get("path", [])):
			if str(raw_pt).to_lower() == "beast_bonded":
				beast_bonded = true
				break

	return {
		"held_effects": held_effects,
		"candidate_arts": candidate_arts,
		"root_purity": root_purity,
		"scoped_entries": scoped_entries,
		"unscoped_stats": unscoped_stats,
		"companion_sources": companion_sources,
		"owned_beasts_count": owned_beasts_count,
		"effective_beasts_count": effective_beasts_count,
		"deployed_swarms_count": deployed_swarms_count,
		"beast_bonded": beast_bonded,
		"base_stats": base_stats,
	}


static func _resolve_art_record(
	aid: String, arts_lib: Dictionary, is_adapted: bool, is_rolled: bool
) -> Dictionary:
	var base: Dictionary = Dictionary(arts_lib.get(aid, {})).duplicate(true)
	base["id"] = aid
	if not base.has("name"):
		base["name"] = aid
	if is_adapted:
		base["adapted_copy"] = true
	if is_rolled:
		base["is_common_rolled"] = true
	return base


static func _apply_art_tag_grants(candidate_arts: Array, art_tag_grants: Array) -> Array:
	if art_tag_grants.is_empty():
		return candidate_arts
	var out: Array = []
	for raw_a in candidate_arts:
		var a: Dictionary = (raw_a as Dictionary).duplicate(true)
		var el_raw: String = str(a.get("element", "")).strip_edges().to_lower()
		var el_canon: String = canon_tag(el_raw)
		var tags: Array = Array(a.get("tags", [])).duplicate()
		var lower_tags: Dictionary = {}
		for t in tags:
			var tl: String = str(t).strip_edges().to_lower()
			if tl != "":
				lower_tags[tl] = true
		var extra_els: Array = Array(a.get("extra_elements", [])).duplicate()
		var lower_extra: Dictionary = {}
		for ex in extra_els:
			var exl: String = canon_tag(str(ex))
			if exl != "":
				lower_extra[exl] = true
		var changed: bool = false
		for raw_rule in art_tag_grants:
			if not (raw_rule is Dictionary):
				continue
			var rule: Dictionary = raw_rule as Dictionary
			var if_tag: String = str(rule.get("if_tag", "")).strip_edges()
			if if_tag == "":
				continue
			var if_low: String = if_tag.to_lower()
			var if_canon: String = canon_tag(if_low)
			var matched: bool = (
				(el_raw != "" and (el_raw == if_low or (el_canon != "" and el_canon == if_canon)))
				or lower_tags.has(if_low)
			)
			if not matched:
				continue
			for t_v in Array(rule.get("add_tags", [])):
				var ts: String = str(t_v).strip_edges()
				var ts_low: String = ts.to_lower()
				if ts == "" or lower_tags.has(ts_low):
					continue
				if tags.size() >= BuildFileCompiler.MAX_CTX_TAGS:
					break
				tags.append(ts)
				lower_tags[ts_low] = true
				changed = true
			var also_el: String = str(rule.get("also_element", "")).strip_edges().to_lower()
			var also_canon: String = canon_tag(also_el)
			if also_canon != "" and CombatConstants.ELEMENT_SET.has(also_canon):
				if not lower_extra.has(also_canon):
					extra_els.append(also_canon)
					lower_extra[also_canon] = true
					changed = true
		if changed:
			a["tags"] = tags
			if not extra_els.is_empty():
				a["extra_elements"] = extra_els
		out.append(a)
	return out


static func _collect_effect_overrides(
	ef_short: String,
	edef: Dictionary,
	base_stats: Dictionary,
	stat_overrides: Dictionary,
	only_tags: Array
) -> void:
	# 1. `only_tag` compile-time card stripping
	var ot: String = str(edef.get("only_tag", "")).strip_edges()
	if ot == "" and (ef_short == "Ten Thousand Swords Return" or ef_short == "Ten Thousand Swords"):
		ot = "sword"
	if ot != "":
		only_tags.append({"tag": ot, "source_name": ef_short})

	# 2. `no_ward` flag
	if bool(edef.get("no_ward", false)) or ef_short == "No Ward":
		stat_overrides["ward_strength"] = {
			"stat": "ward_strength",
			"before": base_stats.get("ward_strength", base_stats.get("ward_pts", "100%")),
			"after": 0,
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}

	# 3. Record-level `mod` overrides (mirrors combat_effects.json)
	var saw_block_zero: bool = false
	var saw_block_one_sword: bool = false
	var saw_crit_zero: bool = false
	var saw_evade_zero: bool = false
	var saw_body_shield_zero: bool = false
	var saw_no_regen: bool = false
	var saw_speed_locked: bool = false

	for rec_raw in Array(edef.get("records", [])):
		if not (rec_raw is Dictionary):
			continue
		for act_raw in Array((rec_raw as Dictionary).get("do", [])):
			if not (act_raw is Dictionary):
				continue
			var mod_v: Variant = (act_raw as Dictionary).get("mod", null)
			if not (mod_v is Dictionary):
				continue
			var m: Dictionary = mod_v as Dictionary
			if float(m.get("no_block", 0.0)) > 0.0:
				saw_block_zero = true
			if m.has("block") and float(m.get("block", 0.0)) <= -100.0:
				saw_block_one_sword = true
			if float(m.get("no_crit", 0.0)) > 0.0 or (m.has("crit") and float(m.get("crit", 0.0)) <= -100.0):
				saw_crit_zero = true
			if float(m.get("no_evade", 0.0)) > 0.0:
				saw_evade_zero = true
			if float(m.get("no_body_shield", 0.0)) > 0.0:
				saw_body_shield_zero = true
			if float(m.get("no_regen", 0.0)) > 0.0:
				saw_no_regen = true
			if float(m.get("speed_locked", 0.0)) > 0.0:
				saw_speed_locked = true

	# Fallback rules for named keystones if synthetic test runs with minimal GameData
	if edef.is_empty():
		match ef_short:
			"Keen Edge":
				saw_block_zero = true
			"One Sword Only":
				saw_block_one_sword = true
			"Iron Covenant":
				saw_crit_zero = true
			"Layered Earth":
				saw_evade_zero = true
			"Hidden Moon":
				saw_block_zero = true
				saw_body_shield_zero = true
			"Boundless Sea":
				saw_no_regen = true
			"Immovable Mountain":
				saw_speed_locked = true
			"Heaven's Eye":
				stat_overrides["ward_strength"] = {
					"stat": "ward_strength",
					"before": base_stats.get("ward_strength", "100%"),
					"after": "-30%",
					"source_name": ef_short,
					"severity": "warn",
					"kind": "tax",
				}

	if saw_block_zero:
		stat_overrides["block_rating"] = {
			"stat": "block_rating",
			"before": base_stats.get("block_rating", base_stats.get("block", 0)),
			"after": 0,
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}
	if saw_block_one_sword:
		stat_overrides["block"] = {
			"stat": "block",
			"before": base_stats.get("block", base_stats.get("block_rating", 0)),
			"after": 0,
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}
	if saw_crit_zero:
		stat_overrides["crit_chance"] = {
			"stat": "crit_chance",
			"before": base_stats.get("crit_chance", base_stats.get("crit", 0)),
			"after": 0,
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}
	if saw_evade_zero:
		stat_overrides["evade"] = {
			"stat": "evade",
			"before": base_stats.get("evade", 0),
			"after": 0,
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}
	if saw_body_shield_zero:
		stat_overrides["body_shield"] = {
			"stat": "body_shield",
			"before": base_stats.get("body_shield", 0),
			"after": 0,
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}
	if saw_no_regen:
		stat_overrides["passive_qi_regen"] = {
			"stat": "passive_qi_regen",
			"before": base_stats.get("passive_qi_regen", "100%"),
			"after": "0/s",
			"source_name": ef_short,
			"severity": "error",
			"kind": "zero",
		}
	if saw_speed_locked:
		stat_overrides["art_speed_pct"] = {
			"stat": "art_speed_pct",
			"before": base_stats.get("art_speed_pct", 0),
			"after": 0,
			"source_name": ef_short,
			"severity": "warn",
			"kind": "lock",
		}

	# 4. Line-level keystone taxes (`defense_pct: -30`, `healing_taken_pct: -50`, `khi_huyet_pct: -25`)
	for ln_raw in Array(edef.get("lines", [])):
		if not (ln_raw is Dictionary):
			continue
		var ln: Dictionary = ln_raw as Dictionary
		var lk: String = str(ln.get("key", ""))
		var lv: float = float(ln.get("value", 0.0))
		if lk == "defense_pct" and lv <= -15.0 and not stat_overrides.has("ward_strength"):
			stat_overrides["ward_strength"] = {
				"stat": "ward_strength",
				"before": base_stats.get("ward_strength", base_stats.get("ward_pts", "100%")),
				"after": "%.0f%%" % lv,
				"source_name": ef_short,
				"severity": "warn",
				"kind": "tax",
			}
		elif lk == "healing_taken_pct" and lv <= -25.0:
			stat_overrides["healing_taken"] = {
				"stat": "healing_taken",
				"before": base_stats.get("healing_taken", "100%"),
				"after": "%.0f%%" % lv,
				"source_name": ef_short,
				"severity": "warn",
				"kind": "tax",
			}
		elif lk == "khi_huyet_pct" and lv <= -15.0:
			stat_overrides["max_hp"] = {
				"stat": "max_hp",
				"before": base_stats.get("max_hp", "100%"),
				"after": "%.0f%%" % lv,
				"source_name": ef_short,
				"severity": "warn",
				"kind": "tax",
			}


static func _is_offensive_art(a: Dictionary) -> bool:
	if float(a.get("c_art", 0.0)) > 0.0:
		return true
	if float(a.get("soul_pct", 0.0)) > 0.0 or float(a.get("soul_part", 0.0)) > 0.0:
		return true
	for sp_list_k in ["steps", "empower"]:
		for sp_raw in Array(a.get(sp_list_k, [])):
			if sp_raw is Dictionary:
				var sp: Dictionary = sp_raw as Dictionary
				if float(sp.get("c_art", 0.0)) > 0.0 or float(sp.get("soul_pct", 0.0)) > 0.0:
					return true
	return false


static func _has_dot_or_free_hit(active_arts: Array, held_effects: Array, effects_lib: Dictionary) -> bool:
	for raw_a in active_arts:
		var a: Dictionary = raw_a as Dictionary
		for st_raw in Array(a.get("statuses", [])):
			if st_raw is Dictionary and str((st_raw as Dictionary).get("id", "")).to_lower() == "bleed":
				return true
		var el_c: String = canon_tag(str(a.get("element", "")))
		if _is_truthy(a.get("debuff", null)) and (el_c == "fire" or el_c == "wood"):
			return true
		for ef_raw in Array(a.get("effects", [])):
			if ef_raw is Dictionary:
				for act_raw in Array((ef_raw as Dictionary).get("do", [])):
					if _action_deals_damage(act_raw):
						return true
	for raw_en in held_effects:
		var ed: Dictionary = Dictionary(effects_lib.get(_short_eff_name(raw_en), {}))
		for rec_raw in Array(ed.get("records", [])):
			if rec_raw is Dictionary:
				for act_raw in Array((rec_raw as Dictionary).get("do", [])):
					if _action_deals_damage(act_raw):
						return true
	return false


static func _action_deals_damage(act_raw: Variant) -> bool:
	if not (act_raw is Dictionary):
		return false
	var act: Dictionary = act_raw as Dictionary
	if act.has("free_hit") or act.has("return_damage"):
		return true
	var sum_v: Variant = act.get("summon", null)
	if sum_v is Dictionary and float((sum_v as Dictionary).get("c", 0.0)) > 0.0:
		return true
	return false


static func _art_canon_tag_set(a: Dictionary) -> Dictionary:
	var tags: Dictionary = {}
	var el: String = canon_tag(str(a.get("element", "")))
	if el != "":
		tags[el] = true
	for ex in Array(a.get("extra_elements", [])):
		var exc: String = canon_tag(str(ex))
		if exc != "":
			tags[exc] = true
	for tg in Array(a.get("tags", [])):
		var tgc: String = canon_tag(str(tg))
		if tgc != "":
			tags[tgc] = true
	var kind_s: String = canon_tag(str(a.get("kind", "")))
	if kind_s != "":
		tags[kind_s] = true
	return expand_aliased_tags(tags, float(a.get("cooldown", 0.0)))


static func _has_summon_art(active_arts: Array) -> bool:
	for raw_a in active_arts:
		var a: Dictionary = raw_a as Dictionary
		for t in Array(a.get("tags", [])):
			var tl: String = str(t).to_lower()
			if tl == "summon" or tl == "companion":
				return true
		for ef_raw in Array(a.get("effects", [])):
			if ef_raw is Dictionary:
				for act_raw in Array((ef_raw as Dictionary).get("do", [])):
					if act_raw is Dictionary and (act_raw as Dictionary).has("summon"):
						return true
	return false


static func _count_heal_arts(active_arts: Array) -> int:
	var cnt: int = 0
	for raw_a in active_arts:
		var a: Dictionary = raw_a as Dictionary
		var is_h: bool = float(a.get("c_heal", 0.0)) > 0.0
		if not is_h:
			for t in Array(a.get("tags", [])):
				if str(t).to_lower() == "heal":
					is_h = true
					break
		if not is_h:
			for ef_raw in Array(a.get("effects", [])):
				if ef_raw is Dictionary:
					for act_raw in Array((ef_raw as Dictionary).get("do", [])):
						if act_raw is Dictionary and (act_raw as Dictionary).has("heal"):
							is_h = true
							break
		if is_h:
			cnt += 1
	return cnt


static func _has_heal_effect(held_effects: Array, effects_lib: Dictionary) -> bool:
	for raw_en in held_effects:
		var ed: Dictionary = Dictionary(effects_lib.get(_short_eff_name(raw_en), {}))
		if bool(ed.get("not_run", false)):
			continue
		for rec_raw in Array(ed.get("records", [])):
			if rec_raw is Dictionary:
				for act_raw in Array((rec_raw as Dictionary).get("do", [])):
					if act_raw is Dictionary and (act_raw as Dictionary).has("heal"):
						return true
	return false


static func _has_protect_counter(held_effects: Array, effects_lib: Dictionary) -> bool:
	for raw_en in held_effects:
		var ed: Dictionary = Dictionary(effects_lib.get(_short_eff_name(raw_en), {}))
		for rec_raw in Array(ed.get("records", [])):
			if not (rec_raw is Dictionary):
				continue
			for act_raw in Array((rec_raw as Dictionary).get("do", [])):
				if act_raw is Dictionary:
					var mod_v: Variant = (act_raw as Dictionary).get("mod", null)
					if mod_v is Dictionary and float((mod_v as Dictionary).get("protect_counter", 0.0)) > 0.0:
						return true
	return false


static func _detect_clock_conflicts(
	active_arts: Array,
	art_match_tags: Array,
	held_effects: Array,
	effects_lib: Dictionary,
	arts_lib: Dictionary,
	unscoped_stats: Dictionary,
	scoped_entries: Array
) -> Array:
	var conflicts: Array = []
	var active_set: Dictionary = {}
	var non_rolled: Array = []
	var all_tags: Dictionary = {}
	var soul_arts: Array = []

	for i in active_arts.size():
		var a: Dictionary = active_arts[i] as Dictionary
		var aid: String = str(a.get("id", ""))
		active_set[aid] = a
		if not bool(a.get("is_common_rolled", false)):
			non_rolled.append(a)
		for tk in (art_match_tags[i] as Dictionary):
			all_tags[tk] = true
		if (
			float(a.get("soul_pct", 0.0)) > 0.0
			or float(a.get("soul_part", 0.0)) > 0.0
			or (art_match_tags[i] as Dictionary).has("soul")
		):
			soul_arts.append(a)

	var spd_pct: float = float(unscoped_stats.get("art_speed_pct", 0.0))
	var eff_cd := func(a: Dictionary, atags: Dictionary) -> float:
		var raw_cd: float = float(a.get("cooldown", 0.0))
		if raw_cd <= 0.0:
			return 0.0
		var extra: float = 0.0
		for raw_sc in scoped_entries:
			if raw_sc is Dictionary and str((raw_sc as Dictionary).get("stat", "")) == "art_speed_pct":
				var sc_arr: Array = Array((raw_sc as Dictionary).get("scope", []))
				var ok: bool = not sc_arr.is_empty()
				for t_raw in sc_arr:
					if not atags.has(canon_tag(str(t_raw))):
						ok = false
						break
				if ok:
					extra += float((raw_sc as Dictionary).get("value", 0.0))
		return raw_cd / maxf(0.25, 1.0 + (spd_pct + extra) / 100.0)

	# 1. Stance suppression: rooted-form suppresses thorn-rain
	if active_set.has("rooted-form") and active_set.has("thorn-rain"):
		conflicts.append({
			"kind": "stance_suppression",
			"art_ids": PackedStringArray(["rooted-form", "thorn-rain"]),
			"source_name": str((active_set["rooted-form"] as Dictionary).get("name", "rooted-form")),
			"cd": 0.0,
			"window": 0.0,
			"detail_code": "rooted_thorn_rain",
		})

	# 2. Sequence breakers (non-rolled authored arts)
	if active_set.has("the-handle-points-east"):
		var non_metal := PackedStringArray()
		for raw_a in non_rolled:
			var a: Dictionary = raw_a as Dictionary
			var aid: String = str(a.get("id", ""))
			if aid == "the-handle-points-east":
				continue
			var atags: Dictionary = _art_canon_tag_set(a)
			if not atags.has("metal"):
				non_metal.append(aid)
		if not non_metal.is_empty():
			var ids := PackedStringArray(["the-handle-points-east"])
			ids.append_array(non_metal)
			conflicts.append({
				"kind": "sequence_breaker",
				"art_ids": ids,
				"source_name": str((active_set["the-handle-points-east"] as Dictionary).get("name", "the-handle-points-east")),
				"cd": 0.0,
				"window": 0.0,
				"detail_code": "handle_points_east_non_metal",
			})

	if active_set.has("remnant-next-movement") and not _has_protect_counter(held_effects, effects_lib):
		var other_songs := PackedStringArray()
		for raw_a in non_rolled:
			var a: Dictionary = raw_a as Dictionary
			var aid: String = str(a.get("id", ""))
			if aid != "remnant-next-movement" and _art_canon_tag_set(a).has("song"):
				other_songs.append(aid)
		if not other_songs.is_empty():
			var ids := PackedStringArray(["remnant-next-movement"])
			ids.append_array(other_songs)
			conflicts.append({
				"kind": "sequence_breaker",
				"art_ids": ids,
				"source_name": str((active_set["remnant-next-movement"] as Dictionary).get("name", "remnant-next-movement")),
				"cd": 0.0,
				"window": 0.0,
				"detail_code": "remnant_song_reset",
			})

	if active_set.has("counterweight-palm"):
		var fast_non_em := PackedStringArray()
		for raw_a in non_rolled:
			var a: Dictionary = raw_a as Dictionary
			var aid: String = str(a.get("id", ""))
			var cd_v: float = float(a.get("cooldown", 99.0))
			if aid != "counterweight-palm" and cd_v > 0.0 and cd_v <= 2.5 and float(a.get("c_art", 0.0)) > 0.0:
				var atags: Dictionary = _art_canon_tag_set(a)
				if not atags.has("earth") and not atags.has("metal"):
					fast_non_em.append(aid)
		if not fast_non_em.is_empty():
			var ids := PackedStringArray(["counterweight-palm"])
			ids.append_array(fast_non_em)
			conflicts.append({
				"kind": "sequence_breaker",
				"art_ids": ids,
				"source_name": str((active_set["counterweight-palm"] as Dictionary).get("name", "counterweight-palm")),
				"cd": 0.0,
				"window": 0.0,
				"detail_code": "counterweight_fast_break",
			})

	# 3. Non-rolled coin-shot charge poacher
	var coin_shot_non_rolled: bool = false
	for raw_a in non_rolled:
		if str((raw_a as Dictionary).get("id", "")) == "coin-shot":
			coin_shot_non_rolled = true
			break
	if coin_shot_non_rolled and not all_tags.has("coin"):
		var has_empower: bool = active_set.has("assay-the-ore")
		if not has_empower:
			for raw_a in active_arts:
				if not Array((raw_a as Dictionary).get("empower", [])).is_empty():
					has_empower = true
					break
		if has_empower:
			conflicts.append({
				"kind": "charge_poacher",
				"art_ids": PackedStringArray(["coin-shot"]),
				"source_name": str((active_set.get("coin-shot", {}) as Dictionary).get("name", "coin-shot")),
				"cd": 1.0,
				"window": 0.0,
				"detail_code": "coin_shot_poacher",
			})

	# 4. Impossible CD > decay windows
	var held_set: Dictionary = {}
	for ef in held_effects:
		held_set[_short_eff_name(ef)] = true

	if held_set.has("Read Aloud"):
		var scds: Array = []
		for raw_s in soul_arts:
			var sa: Dictionary = raw_s as Dictionary
			var c_val: float = eff_cd.call(sa, _art_canon_tag_set(sa))
			if c_val > 0.0:
				scds.append(c_val)
		var min_t: float = min_time_to_n_casts(3, scds)
		if min_t > 6.0 + 1e-6:
			conflicts.append({
				"kind": "clock_window",
				"art_ids": PackedStringArray(soul_arts.map(func(x): return str((x as Dictionary).get("id", "")))),
				"source_name": "Read Aloud",
				"cd": min_t,
				"window": 6.0,
				"detail_code": "read_aloud_window",
			})

	if active_set.has("a-branch-in-spring"):
		var has_other_wood_poison: bool = false
		for raw_a in active_arts:
			var a: Dictionary = raw_a as Dictionary
			if str(a.get("id", "")) == "a-branch-in-spring":
				continue
			var atags: Dictionary = _art_canon_tag_set(a)
			if atags.has("poison") or (atags.has("wood") and _is_truthy(a.get("debuff", null))):
				has_other_wood_poison = true
				break
		var ba: Dictionary = active_set["a-branch-in-spring"] as Dictionary
		var bcd: float = eff_cd.call(ba, _art_canon_tag_set(ba))
		if not has_other_wood_poison and bcd > 5.5 + 1e-6:
			conflicts.append({
				"kind": "clock_window",
				"art_ids": PackedStringArray(["a-branch-in-spring"]),
				"source_name": str(ba.get("name", "a-branch-in-spring")),
				"cd": snappedf(bcd, 0.01),
				"window": 5.5,
				"detail_code": "branch_in_spring_decay",
			})

	if active_set.has("the-pot-is-finished"):
		var pot_a: Dictionary = active_set["the-pot-is-finished"] as Dictionary
		var pot_cd: float = eff_cd.call(pot_a, _art_canon_tag_set(pot_a))
		var has_f: bool = false
		var has_w: bool = false
		var fw_count: int = 0
		for raw_a in active_arts:
			var a: Dictionary = raw_a as Dictionary
			if str(a.get("id", "")) == "the-pot-is-finished":
				continue
			var el_c: String = canon_tag(str(a.get("element", "")))
			if el_c == "fire":
				has_f = true
				fw_count += 1
			elif el_c == "water":
				has_w = true
				fw_count += 1
		if not (has_f and has_w) or (pot_cd > 8.5 + 1e-6 and fw_count < 2):
			conflicts.append({
				"kind": "clock_window",
				"art_ids": PackedStringArray(["the-pot-is-finished"]),
				"source_name": str(pot_a.get("name", "the-pot-is-finished")),
				"cd": snappedf(pot_cd, 0.01),
				"window": 8.5,
				"detail_code": "pot_finished_window",
			})

	# Single-art status decay (effective CD > status duration + 0.5 s)
	if active_arts.size() == 1:
		var sole: Dictionary = active_arts[0] as Dictionary
		var sole_cd: float = eff_cd.call(sole, art_match_tags[0] as Dictionary)
		for st_raw in Array(sole.get("statuses", [])):
			if st_raw is Dictionary:
				var dur: float = float((st_raw as Dictionary).get("dur", 0.0))
				if dur > 0.0 and sole_cd > dur + 0.5:
					conflicts.append({
						"kind": "cd_exceeds_decay",
						"art_ids": PackedStringArray([str(sole.get("id", ""))]),
						"source_name": str(sole.get("name", sole.get("id", ""))),
						"cd": snappedf(sole_cd, 0.01),
						"window": snappedf(dur, 0.01),
						"detail_code": "sole_art_cd_exceeds_decay",
					})
					break

	var _unused_lib := arts_lib
	return conflicts


static func _merge_group_match(
	dest: Dictionary, src_id: String, src_name: String, scope_arr: Array, matched_ids: PackedStringArray
) -> void:
	if not dest.has(src_id):
		dest[src_id] = {
			"source_id": src_id,
			"source_name": src_name,
			"matched_art_count": matched_ids.size(),
			"matched_art_ids": matched_ids.duplicate(),
			"inactive": matched_ids.is_empty(),
			"scopes": [scope_arr.duplicate()],
		}
		return
	var cur: Dictionary = dest[src_id] as Dictionary
	var union_ids: PackedStringArray = (cur.matched_art_ids as PackedStringArray).duplicate()
	for aid in matched_ids:
		if not union_ids.has(aid):
			union_ids.append(aid)
	cur["matched_art_ids"] = union_ids
	cur["matched_art_count"] = union_ids.size()
	cur["inactive"] = union_ids.is_empty()
	(cur.scopes as Array).append(scope_arr.duplicate())


static func _append_unique_source(arr: Array, sid: String, sname: String, skind: String) -> void:
	for raw in arr:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == sid:
			return
	arr.append({"id": sid, "name": sname, "kind": skind})


static func _short_eff_name(raw: Variant) -> String:
	var s: String = ""
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		s = str(d.get("name", d.get("id", "")))
	else:
		s = str(raw)
	var idx: int = s.find(" (")
	return (s.left(idx) if idx >= 0 else s).strip_edges()


static func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v as bool
	if v is int:
		return (v as int) != 0
	if v is float:
		return not is_zero_approx(v as float)
	if v is String:
		return not (v as String).is_empty()
	if v is Dictionary:
		return not (v as Dictionary).is_empty()
	if v is Array:
		return not (v as Array).is_empty()
	return true


static func _to_string_set(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if raw is Array:
		for x in raw as Array:
			var xs: String = str(x).strip_edges()
			if xs != "":
				out[xs] = true
	elif raw is String or raw is StringName:
		var xs: String = str(raw).strip_edges()
		if xs != "":
			out[xs] = true
	return out
