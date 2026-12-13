class_name EventValidator
extends RefCounted
## Normalizes an event proposed by any source (authored template, hook, story, quest stage, or

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _cached_cfg: Dictionary = {}
var _allowed_effects_set: Dictionary = {}
var _player_only_set: Dictionary = {}
var _item_types_set: Dictionary = {}
var _allowed_tags_set: Dictionary = {}
var _allowed_stats_set: Dictionary = {}
var _co_duyen_set: Dictionary = {}


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator) -> void:
	_gd = gd
	_db = db
	_builds = builds


func _ensure_cfg_sets(cfg: Dictionary) -> void:
	if is_same(_cached_cfg, cfg):
		return
	_cached_cfg = cfg
	_allowed_effects_set = {}
	for t in Array(cfg.get("allowed_effect_types", [])):
		_allowed_effects_set[str(t)] = true
	_player_only_set = {}
	for t in Array(cfg.get("player_only_effects", [])):
		_player_only_set[str(t)] = true
	_item_types_set = {}
	for t in Array(
		cfg.get("item_effect_types", ["herb", "material", "artifact", "cong_phap", "pill", "talisman", "treasure"])
	):
		_item_types_set[str(t)] = true
	_allowed_tags_set = {}
	for t in Array(cfg.get("allowed_choice_tags", [])):
		_allowed_tags_set[str(t)] = true
	_allowed_stats_set = {}
	for t in Array(cfg.get("allowed_check_stats", [])):
		_allowed_stats_set[str(t)] = true
	_co_duyen_set = {}
	for t in Array(cfg.get("co_duyen_effects", [])):
		_co_duyen_set[str(t)] = true


## Normalizes [param raw] into an engine event. Returns [code]{ok, event, warnings, error}[/code].
func normalize(
	raw: Variant, ctx: Dictionary, rng: RandomNumberGenerator, source: String, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = _gd.budgets()
	_ensure_cfg_sets(cfg)
	var warnings: Array = []
	if typeof(raw) != TYPE_DICTIONARY:
		return {"ok": false, "error": "event is not an object", "warnings": warnings}
	var rd: Dictionary = raw as Dictionary
	var max_title: int = int(cfg.max_title_chars)
	var max_text: int = int(cfg.max_text_chars)
	var title: String = _text(rd.get("title", ""), max_title)
	var text: String = _text(rd.get("text", ""), max_text)
	if title == "" or text == "":
		return {"ok": false, "error": "missing title or text", "warnings": warnings}
	var raw_choices: Variant = rd.get("choices", [])
	var min_choices: int = int(cfg.min_choices)
	if typeof(raw_choices) != TYPE_ARRAY or (raw_choices as Array).size() < min_choices:
		return {"ok": false, "error": "needs at least %d choices" % min_choices, "warnings": warnings}
	var chain_id: String = str(opts.get("chain_id", rd.get("chain_id", "")))
	var chain_rec: Dictionary = _EventStore.get_chain_budget(_db, chain_id) if (_db != null and chain_id != "") else {}
	var env_v: Variant = opts.get("env")
	var env: Dictionary = env_v as Dictionary if env_v is Dictionary else {}
	var max_fx: int = int(
		opts.get("max_effects_override", rd.get("max_effects_override", int(cfg.max_effects_per_outcome)))
	)
	if max_fx <= 0:
		max_fx = int(cfg.max_effects_per_outcome)
	var rarity_bonus: int = maxi(0, int(opts.get("rarity_bonus", rd.get("rarity_bonus", 0))))
	var npc_mode: bool = bool(opts.get("npc_mode", false))
	var filtered_raw: Array = []
	var filtered_meta: Array = []
	var has_env: bool = not env.is_empty()
	# Only a stamp set in-process by EventTemplateSource.fill_template is authoritative; LLM output may not carry one.
	var trust_stamp: bool = not source.begins_with("llm")
	var raw_choices_arr: Array = raw_choices as Array
	for oi in raw_choices_arr.size():
		var rc: Variant = raw_choices_arr[oi]
		if typeof(rc) != TYPE_DICTIONARY:
			warnings.append("dropped a non-object choice")
			continue
		var rcd: Dictionary = rc as Dictionary
		var sc_v: Variant = rcd.get("show_conditions")
		var has_sc: bool = sc_v is Dictionary and not (sc_v as Dictionary).is_empty()
		var vwl: bool = bool(rcd.get("visible_when_locked", false))
		var is_locked: bool = false
		var is_special: bool = false
		if has_sc:
			var stamped: bool = trust_stamp and bool(rcd.get("_lock_stamped", false))
			if vwl and not npc_mode and stamped and rcd.has("locked"):
				# The template source (never raw LLM / authored JSON) already evaluated this with the NPC-bound env.
				is_locked = bool(rcd.get("locked", false))
				is_special = true
			elif not vwl and not npc_mode and stamped:
				# Pre-filtered by EventTemplateSource.fill_template with the NPC-bound env (already met).
				pass
			elif has_env:
				var met: bool = _EventConditions.evaluate(sc_v as Dictionary, env, _gd, _db)
				if not met:
					if vwl and not npc_mode:
						is_locked = true
						is_special = true
					else:
						continue
				elif vwl and not npc_mode:
					is_locked = false
					is_special = true
			elif vwl and not npc_mode:
				# Fail closed: no env and no authoritative stamp means the unlock is unproven.
				is_locked = true
				is_special = true
			else:
				# Fail closed: non-vwl (or npc_mode) conditional choices cannot leak open without env or stamp.
				continue
		filtered_raw.append(rcd)
		filtered_meta.append({"locked": is_locked, "special": is_special, "orig_idx": int(rcd.get("orig_idx", oi))})
	if filtered_raw.size() < min_choices:
		return {"ok": false, "error": "too few valid choices", "warnings": warnings}
	var max_choices: int = int(cfg.max_choices)
	if filtered_raw.size() > max_choices:
		warnings.append("choices truncated to %d" % max_choices)
		filtered_raw = filtered_raw.slice(0, max_choices)
		filtered_meta = filtered_meta.slice(0, max_choices)
	var npc_id: String = _resolve_npc(rd.get("npc"), ctx, rng, warnings, cfg)
	var choices: Array = []
	var fx_opts := {
		"chain_id": chain_id,
		"chain_rec": chain_rec,
		"max_effects": max_fx,
		"rarity_bonus": rarity_bonus,
		"npc_mode": npc_mode,
		"template_id": str(rd.get("template_id", rd.get("id", ""))),
	}
	var free_exists: bool = false
	for fi in filtered_raw.size():
		var rcd: Dictionary = filtered_raw[fi] as Dictionary
		var fmeta: Dictionary = filtered_meta[fi] as Dictionary
		var is_locked: bool = bool(fmeta.get("locked", false))
		var is_special: bool = bool(fmeta.get("special", false))
		var check: Dictionary = _check(rcd.get("check"), npc_id, rd, warnings, cfg)
		var suc_raw: Variant = rcd.get("success")
		var fail_raw: Variant = rcd.get("failure", suc_raw)
		var always_fx: Array = _effects(rcd.get("always"), ctx, warnings, "always", fx_opts, cfg)
		if not is_locked and not free_exists:
			var has_cost: bool = false
			for afx in always_fx:
				if (afx as Dictionary).type == "linh_thach" and float((afx as Dictionary).amount) < 0.0:
					has_cost = true
					break
			if not has_cost:
				free_exists = true
		var ch_out := {
			"orig_idx": int(fmeta.get("orig_idx", fi)),
			"label": _text(rcd.get("label", "?"), max_title),
			"tags": _choice_tags(rcd.get("tags")),
			"trait_badge": str(rcd.get("trait_badge", "")),
			"check": check,
			"always": always_fx,
			"success": _outcome(suc_raw, ctx, warnings, "success", fx_opts, cfg, max_text),
			"failure": _outcome(fail_raw, ctx, warnings, "failure", fx_opts, cfg, max_text),
		}
		var sc_v2: Variant = rcd.get("show_conditions")
		if sc_v2 is Dictionary:
			ch_out["show_conditions"] = (
				{} if (sc_v2 as Dictionary).is_empty() else (sc_v2 as Dictionary).duplicate(true)
			)
		if is_special:
			var sc_dict: Dictionary = sc_v2 as Dictionary if sc_v2 is Dictionary else {}
			var desc: Dictionary = _describe_condition_requirement(sc_dict, rcd, _gd, _db, env, is_locked)
			ch_out["special_branch"] = true
			ch_out["visible_when_locked"] = true
			ch_out["locked"] = is_locked
			ch_out["lock_reason_vi"] = str(desc.get("vi", ""))
			ch_out["lock_reason_en"] = str(desc.get("en", ""))
			# Bare form (label folded into the noun phrase) for the "Unlocked by: ..." line.
			ch_out["unlock_reason_vi"] = str(desc.get("unlock_vi", ""))
			ch_out["unlock_reason_en"] = str(desc.get("unlock_en", ""))
		choices.append(ch_out)
	if choices.size() < min_choices:
		return {"ok": false, "error": "too few valid choices", "warnings": warnings}
	# Every event must be answerable by a player with no linh thạch, or it would block
	# all time-consuming actions forever (softlock).
	if not free_exists:
		var exit: Dictionary = cfg.free_exit_choice
		(
			choices
			. append(
				{
					"orig_idx": -1,
					"label": str(exit.label),
					"tags": ["cautious"],
					"trait_badge": "",
					"check": {"type": "none"},
					"always": [],
					"success":
					{"text": str(exit.text), "empty_text": "", "hidden": false, "deadly": false, "effects": []},
					"failure":
					{"text": str(exit.text), "empty_text": "", "hidden": false, "deadly": false, "effects": []},
				}
			)
		)
		warnings.append("every choice had a cost; added a free exit")
	var place_v: Variant = ctx.get("place")
	var place_id: String = str((place_v as Dictionary).get("id", "")) if place_v is Dictionary else ""
	var sect_id: String = str(rd.get("sect_id", ""))
	if sect_id == "":
		var sect_v: Variant = ctx.get("sect")
		if sect_v is Dictionary:
			sect_id = str((sect_v as Dictionary).get("id", ""))
	var hook_s: String = str(rd.get("hook", ""))
	var gt_v: Variant = rd.get("ground_tags")
	var gtags: Array = (gt_v as Array).duplicate() if (gt_v is Array and not (gt_v as Array).is_empty()) else []
	var pacing_v: Variant = cfg.get("pacing")
	var def_cd: int = int((pacing_v as Dictionary).get("default_cooldown_seasons", 8)) if pacing_v is Dictionary else 8
	var once_b: bool = bool(rd.get("once", false))
	var event := {
		"title": title,
		"text": text,
		"log": _text(rd.get("log", ""), max_text),
		"npc_id": npc_id,
		"place_id": place_id,
		"sect_id": sect_id,
		"source": source,
		"template_id": str(rd.get("template_id", rd.get("id", ""))),
		"source_domain": str(rd.get("source_domain", "")),
		"kind": str(rd.get("kind", "hook" if hook_s != "" else "pulse")),
		"hook": hook_s,
		"story_id": str(rd.get("story_id", "")),
		"story_instance_id": str(rd.get("story_instance_id", "")),
		"story_anchor_id": str(rd.get("story_anchor_id", "")),
		"story_name": str(rd.get("story_name", "")),
		"story_stage": str(rd.get("story_stage", "")),
		"chain_id": chain_id,
		"followup_of": str(rd.get("followup_of", "")),
		"illustration": str(rd.get("illustration", "")),
		"situation": str(rd.get("situation", "")),
		"ground_tags": gtags,
		"no_heal": bool(rd.get("no_heal", false)),
		"mercy_choice": bool(rd.get("mercy_choice", false)),
		"once": once_b,
		"once_per_life": bool(rd.get("once_per_life", once_b)),
		"once_per_world": bool(rd.get("once_per_world", false)),
		"cooldown_seasons": int(rd.get("cooldown_seasons", def_cd)),
		"requires_edge": bool(rd.get("requires_edge", false)),
		"npc_capable": bool(rd.get("npc_capable", false)),
		"newsworthy": bool(rd.get("newsworthy", false)),
		"choices": choices,
	}
	var subs_v: Variant = rd.get("subs", null)
	if subs_v is Dictionary and not (subs_v as Dictionary).is_empty():
		var subs_copy: Dictionary = (subs_v as Dictionary).duplicate(true)
		if npc_id != "" and str(subs_copy.get("npc", "")).strip_edges() == "" and _db != null:
			var nrec: Dictionary = _db.get_record("people", npc_id)
			if not nrec.is_empty():
				var nnm: String = str(nrec.get("name", ""))
				if nnm != "":
					subs_copy["npc"] = nnm
					if str(subs_copy.get("other", "")).strip_edges() == "":
						subs_copy["other"] = nnm
		event["subs"] = subs_copy
	if rd.has("text_variant_idx") and int(rd.get("text_variant_idx", -1)) >= 0:
		event["text_variant_idx"] = int(rd.get("text_variant_idx", -1))
	if rd.has("title_variant_idx") and int(rd.get("title_variant_idx", -1)) >= 0:
		event["title_variant_idx"] = int(rd.get("title_variant_idx", -1))
	return {"ok": true, "event": event, "warnings": warnings, "error": ""}


func _resolve_npc(
	npc: Variant, ctx: Dictionary, rng: RandomNumberGenerator, warnings: Array, cfg: Dictionary = {}
) -> String:
	if typeof(npc) != TYPE_DICTIONARY:
		return ""
	var nd: Dictionary = npc as Dictionary
	if nd.has("existing_id"):
		var pid: String = str(nd.existing_id)
		var rec: Dictionary = _db.get_record("people", pid)
		if rec.is_empty() or not rec.alive or rec.get("is_player", false):
			warnings.append("npc %s does not exist or is dead; dropped" % pid)
			return ""
		return pid
	if nd.has("id_resolved"):
		return str(nd.id_resolved)
	if nd.has("new") and typeof(nd.new) == TYPE_DICTIONARY:
		var eff_cfg: Dictionary = cfg if not cfg.is_empty() else _gd.budgets()
		var spec: Dictionary = nd.new
		var off_cfg: Dictionary = eff_cfg.npc_realm_offset
		var offset: int = clampi(int(spec.get("realm_offset", 0)), int(off_cfg.min), int(off_cfg.max))
		if offset != int(spec.get("realm_offset", 0)):
			warnings.append("npc realm_offset clamped to %d" % offset)
		var arch: String = str(spec.get("archetype", ""))
		if _gd.archetype(arch).is_empty():
			arch = ""
		var opts := {
			"realm_index": clampi(int(ctx.player.realm_index) + offset, 0, _gd.realms().size() - 1),
			"location_id": ctx.place.id,
			"created_by": "llm",
			"is_beast": bool(spec.get("is_beast", false)),
		}
		if arch != "":
			opts["archetype"] = arch
		var nm: String = _text(spec.get("name", ""), int(eff_cfg.max_name_chars))
		if nm != "":
			opts["name"] = nm
		var pid2: String = _builds.create_person(rng, opts)
		warnings.append("registered new person %s (%s)" % [_db.get_record("people", pid2).name, pid2])
		return pid2
	return ""


func _check(raw: Variant, npc_id: String, event_raw: Dictionary, warnings: Array, cfg: Dictionary = {}) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {"type": "none"}
	var cd: Dictionary = raw as Dictionary
	var ctype: String = str(cd.get("type", "none"))
	if ctype == "none":
		return {"type": "none"}
	var eff_cfg: Dictionary = cfg if not cfg.is_empty() else _gd.budgets()
	_ensure_cfg_sets(eff_cfg)
	match ctype:
		"stat":
			var stat: String = str(cd.get("stat", ""))
			if not _allowed_stats_set.has(stat):
				warnings.append("unknown check stat '%s' -> khi_van" % stat)
				stat = "khi_van"
			var d: float = float(cd.get("difficulty", 50))
			var diff_cfg: Dictionary = eff_cfg.difficulty
			var dc: float = clampf(d, float(diff_cfg.min), float(diff_cfg.max))
			if dc != d:
				warnings.append("difficulty %s clamped to %s" % [str(d), str(dc)])
			return {"type": "stat", "stat": stat, "difficulty": dc, "evade": bool(cd.get("evade", false))}
		"combat":
			var enemy_id: String = npc_id
			var raw_enemy: String = str(cd.get("enemy", ""))
			if raw_enemy == "other":
				var anchor_id: String = str(event_raw.get("story_anchor_id", ""))
				if anchor_id != "" and _db != null and _db.has_record("people", anchor_id):
					enemy_id = anchor_id
			elif (
				raw_enemy != ""
				and raw_enemy != "event_npc"
				and _db != null
				and _db.has_record("people", raw_enemy)
			):
				enemy_id = raw_enemy
			if enemy_id == "":
				warnings.append("combat check without an opponent -> Căn cốt check")
				return {"type": "stat", "stat": "can_cot", "difficulty": 50.0}
			var gt_raw: Variant = cd.get("ground_tags", event_raw.get("ground_tags"))
			var out_c := {
				"type": "combat",
				"enemy": enemy_id,
				"situation": str(cd.get("situation", event_raw.get("situation", "foreseen"))),
				"ground_tags":
				(gt_raw as Array).duplicate() if (gt_raw is Array and not (gt_raw as Array).is_empty()) else [],
				"no_heal": bool(cd.get("no_heal", event_raw.get("no_heal", false))),
				"mercy_allowed": bool(cd.get("mercy_allowed", event_raw.get("mercy_choice", false))),
			}
			return out_c
	return {"type": "none"}


func _outcome(
	raw: Variant,
	ctx: Dictionary,
	warnings: Array,
	label: String,
	fx_opts: Dictionary,
	cfg: Dictionary = {},
	max_t: int = -1
) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {"text": "", "empty_text": "", "hidden": false, "deadly": false, "effects": []}
	var rd: Dictionary = raw as Dictionary
	var eff_cfg: Dictionary = cfg if not cfg.is_empty() else _gd.budgets()
	var mt: int = max_t if max_t >= 0 else int(eff_cfg.max_text_chars)
	return {
		"text": _text(rd.get("text", ""), mt),
		"empty_text": _text(rd.get("empty_text", ""), mt),
		"hidden": bool(rd.get("hidden", false)),
		"deadly": bool(rd.get("deadly", false)),
		"effects": _effects(rd.get("effects"), ctx, warnings, label, fx_opts, eff_cfg),
	}


func _effects(
	raw: Variant, ctx: Dictionary, warnings: Array, label: String, fx_opts: Dictionary = {}, cfg_opt: Dictionary = {}
) -> Array:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return []
	var cfg: Dictionary = cfg_opt if not cfg_opt.is_empty() else _gd.budgets()
	_ensure_cfg_sets(cfg)
	var b: Dictionary = ctx.budget
	var out: Array = []
	var max_fx: int = int(fx_opts.get("max_effects", int(cfg.max_effects_per_outcome)))
	var chain_v: Variant = fx_opts.get("chain_rec")
	var chain_rec: Dictionary = chain_v as Dictionary if chain_v is Dictionary else {}
	var has_chain: bool = not chain_rec.is_empty()
	var chain_left: Dictionary = chain_rec.get("left", {}) as Dictionary if has_chain else {}
	var chain_items_used: int = int(chain_rec.get("items_used", 0)) if has_chain else 0
	var chain_items_max: int = int(chain_rec.get("items_max", 999)) if has_chain else 999
	var npc_mode: bool = bool(fx_opts.get("npc_mode", false))
	var rarity_bonus_base: int = int(fx_opts.get("rarity_bonus", 0))
	for fx in raw as Array:
		if out.size() >= max_fx:
			warnings.append("%s: extra effects dropped" % label)
			break
		if typeof(fx) != TYPE_DICTIONARY:
			continue
		var fxd: Dictionary = fx as Dictionary
		var t: String = str(fxd.get("type", ""))
		if not _allowed_effects_set.has(t):
			warnings.append("%s: unknown effect '%s' dropped" % [label, t])
			continue
		if npc_mode:
			var po_key: String = (
				t if t != "talisman" else ("talisman:" + str(fxd.get("talisman", fxd.get("talisman_id", ""))))
			)
			if _player_only_set.has(t) or _player_only_set.has(po_key):
				warnings.append("%s: player-only effect '%s' dropped in NPC mode" % [label, po_key])
				continue
		if has_chain and _item_types_set.has(t) and chain_items_used >= chain_items_max:
			warnings.append("%s: item effect '%s' dropped (chain item cap %d reached)" % [label, t, chain_items_max])
			continue
		var e := {"type": t}
		var rb_bonus: int = maxi(rarity_bonus_base, int(fxd.get("rarity_bonus", 0)))
		match t:
			"linh_thach":
				var lt_hi: float = float(b.linh_thach_max)
				if not chain_rec.is_empty():
					lt_hi = minf(lt_hi, maxf(0.0, float(chain_left.get("linh_thach", lt_hi))))
				e.amount = _clamp_num(
					float(fxd.get("amount", 0)),
					-float(b.linh_thach_loss_max),
					lt_hi,
					"%s linh_thach" % label,
					warnings,
					true
				)
				if fxd.has("source") and str(fxd.source) != "":
					e["source"] = str(fxd.source)
				if fxd.has("npc") and str(fxd.npc) != "":
					e["npc"] = str(fxd.npc)
				if fxd.has("sect") and str(fxd.sect) != "":
					e["sect"] = str(fxd.sect)
			"tu_vi":
				var tv_hi: float = float(b.tu_vi_max)
				if not chain_rec.is_empty():
					tv_hi = minf(tv_hi, maxf(0.0, float(chain_left.get("tu_vi", tv_hi))))
				e.amount = _clamp_num(float(fxd.get("amount", 0)), 0.0, tv_hi, "%s tu_vi" % label, warnings, true)
			"khi_huyet_loss_pct":
				e.amount = _clamp_num(
					float(fxd.get("amount", 0)),
					0.0,
					float(b.khi_huyet_loss_pct_max),
					"%s khi_huyet_loss_pct" % label,
					warnings,
					false
				)
			"tam_ma":
				e.amount = _clamp_num(
					float(fxd.get("amount", 0)),
					-float(b.tam_ma_max),
					float(b.tam_ma_max),
					"%s tam_ma" % label,
					warnings,
					false
				)
			"dan_doc":
				e.amount = _clamp_num(
					float(fxd.get("amount", 0)),
					-float(b.dan_doc_max),
					float(b.dan_doc_max),
					"%s dan_doc" % label,
					warnings,
					false
				)
			"relationship":
				e.amount = _clamp_num(
					float(fxd.get("amount", 0)),
					-float(b.relationship_max),
					float(b.relationship_max),
					"%s relationship" % label,
					warnings,
					true
				)
				e.npc = str(fxd.get("npc", "event_npc"))
			"tree_point":
				e.amount = _clamp_num(
					float(fxd.get("amount", 1)), 0.0, float(b.tree_point_max), "%s tree_point" % label, warnings, true
				)
			"herb":
				e.element = _element(fxd.get("element", ""))
				e.herb = str(fxd.get("herb", "")) if not _gd.herb(str(fxd.get("herb", ""))).is_empty() else ""
				var age_max: float = float(b.herb_age_max)
				if fxd.has("age_range"):
					var ar: Array = fxd.age_range
					e.age_range = [clampf(float(ar[0]), 0.0, age_max), clampf(float(ar[1]), 0.0, age_max)]
				else:
					var a: float = _clamp_num(
						float(fxd.get("age", 5.0)), 0.0, age_max, "%s herb age" % label, warnings, false
					)
					e.age_range = [a, a]
				var h_rar_cap: int = mini(6, int(b.herb_rarity_max) + rb_bonus)
				e.rarity_max = clampi(int(fxd.get("rarity_max", h_rar_cap)), 1, h_rar_cap)
			"material":
				e.element = _element(fxd.get("element", ""))
				e.material = (
					str(fxd.get("material", "")) if not _gd.material(str(fxd.get("material", ""))).is_empty() else ""
				)
				var m_rar_cap: int = mini(6, int(b.material_rarity_max) + rb_bonus)
				e.rarity_max = clampi(int(fxd.get("rarity_max", m_rar_cap)), 1, m_rar_cap)
			"artifact":
				e.element = _element(fxd.get("element", ""))
				e.name = _text(fxd.get("name", ""), int(cfg.max_name_chars))
				var g_cap: int = mini(5, int(b.artifact_grade_max) + rb_bonus)
				var g_default: int = int(b.artifact_grade_max) + int(cfg.default_artifact_grade_offset)
				var g: int = int(fxd.get("grade", g_default + int(fxd.get("grade_offset", 0))))
				e.grade = clampi(g, 0, g_cap)
				if e.grade != g:
					warnings.append("%s artifact grade %d clamped to %d" % [label, g, e.grade])
			"cong_phap":
				e.element = _element(fxd.get("element", ""))
				e.name = _text(fxd.get("name", ""), int(cfg.max_name_chars))
				var t_cap: int = mini(4, int(b.cong_phap_tier_max) + rb_bonus)
				var t_default: int = int(b.cong_phap_tier_max) + int(cfg.default_cong_phap_tier_offset)
				var tr: int = int(fxd.get("tier", t_default + int(fxd.get("tier_offset", 0))))
				e.tier = clampi(tr, 0, t_cap)
				if e.tier != tr:
					warnings.append("%s công pháp tier %d clamped to %d" % [label, tr, e.tier])
			"talisman", "breakthrough_pill", "plan_herb":
				var raw_tid: String = str(fxd.get("talisman", fxd.get("talisman_id", ""))).strip_edges()
				if t == "talisman":
					if raw_tid == "" and fxd.has("rarity_max"):
						var t_rar_max: int = clampi(int(fxd.get("rarity_max", 1)), 1, 6)
						var t_seed: String = (
							"talisman_pick:%s:%s:%d:%d:%d:%d"
							% [
								str(fx_opts.get("template_id", "")),
								label,
								t_rar_max,
								out.size(),
								int(ctx.get("year", 0)),
								int(ctx.get("season", 0)),
							]
						)
						raw_tid = pick_talisman_for_rarity(_gd, t_rar_max, t_seed, _co_duyen_set)
						e["rarity_max"] = t_rar_max
					if Talismans.def_of(_gd, raw_tid).is_empty():
						warnings.append("%s: unknown talisman dropped" % label)
						continue
				var key: String = t if t != "talisman" else "talisman:" + raw_tid
				if _co_duyen_set.has(key) and not _co_duyen_allowed(ctx):
					(
						warnings
						. append(
							(
								"%s: %s is a cơ duyên gift (requires edge, bottleneck, and remaining realm allowance); dropped"
								% [label, key]
							)
						)
					)
					continue
				if t == "talisman":
					e["talisman"] = raw_tid
					var raw_qty: int = int(fxd.get("qty", fxd.get("count", 1)))
					e["qty"] = clampi(raw_qty, 1, 2)
			"beast_egg":
				var be_cap: int = mini(5, int(b.get("beast_egg_rarity_max", 5)) + rb_bonus)
				var raw_rar: int = int(fxd.get("rarity", fxd.get("rarity_max", 1)))
				e["rarity"] = clampi(raw_rar, 1, maxi(1, be_cap))
				if int(e["rarity"]) != raw_rar:
					warnings.append("%s beast_egg rarity %d clamped to %d" % [label, raw_rar, int(e["rarity"])])
				var fam: String = str(fxd.get("family_id", fxd.get("family", ""))).strip_edges()
				if fam != "":
					e["family_id"] = fam
				if fxd.has("opts") and fxd["opts"] is Dictionary:
					e["opts"] = (fxd["opts"] as Dictionary).duplicate(true)
			"treasure":
				var tid: String = str(fxd.get("treasure", ""))
				if not Array(b.get("treasures", [])).has(tid):
					warnings.append("%s: treasure '%s' not allowed at this realm; dropped" % [label, tid])
					continue
				e.treasure = tid
				if tid == "dao_slip":
					var wid_slip: String = str(fxd.get("way_id", "")).strip_edges()
					if wid_slip != "":
						if not DaoWay.way(_gd, wid_slip).is_empty():
							e["way_id"] = wid_slip
						else:
							warnings.append("%s: dao_slip unknown way_id '%s' stripped" % [label, wid_slip])
			"pill":
				var recipe: Dictionary = _gd.recipe(str(fxd.get("recipe", "")))
				if recipe.is_empty() or int(recipe.price) > int(b.pill_price_max):
					warnings.append(
						"%s: pill '%s' unknown or over budget; dropped" % [label, str(fxd.get("recipe", ""))]
					)
					continue
				e.recipe = recipe.id
			"tie_add", "tie_strengthen", "tie_weaken", "tie_end":
				e["kind"] = str(fxd.get("kind", "friend"))
				e["holder"] = str(fxd.get("holder", "npc"))
				e["delta"] = int(fxd.get("delta", 20))
				e["npc"] = str(fxd.get("npc", "event_npc"))
				if fxd.has("reason"):
					e["reason"] = str(fxd.reason)
				if fxd.has("authored"):
					e["authored"] = bool(fxd.authored)
			"set_flag":
				e["scope"] = str(fxd.get("scope", "root"))
				e["flag"] = str(fxd.get("flag", ""))
				e["value"] = fxd.get("value", true)
				e["expires_seasons"] = int(fxd.get("expires_seasons", -1))
			"clear_flag":
				e["scope"] = str(fxd.get("scope", "root"))
				e["flag"] = str(fxd.get("flag", ""))
			"var_add":
				e["scope"] = str(fxd.get("scope", "root"))
				e["var"] = str(fxd.get("var", ""))
				e["amount"] = int(fxd.get("amount", 0))
				if fxd.has("min"):
					e["min"] = int(fxd.min)
				if fxd.has("max"):
					e["max"] = int(fxd.max)
			"var_set":
				e["scope"] = str(fxd.get("scope", "root"))
				e["var"] = str(fxd.get("var", ""))
				e["value"] = int(fxd.get("value", 0))
				if fxd.has("min"):
					e["min"] = int(fxd.min)
				if fxd.has("max"):
					e["max"] = int(fxd.max)
			"schedule_followup":
				e["event_id"] = str(fxd.get("event_id", ""))
				e["target_root"] = str(fxd.get("target_root", "root"))
				e["delay_seasons"] = fxd.get("delay_seasons", [2, 4])
				e["wait_seasons"] = int(fxd.get("wait_seasons", cfg.get("pacing", {}).get("default_wait_seasons", 4)))
				if fxd.has("hook"):
					e["hook"] = str(fxd.hook)
				if fxd.has("hook_place_id"):
					e["hook_place_id"] = str(fxd.hook_place_id)
				if fxd.has("scopes") and fxd.scopes is Dictionary:
					e["scopes"] = (fxd.scopes as Dictionary).duplicate(true)
			"story_start":
				e["story_id"] = str(fxd.get("story_id", ""))
				if fxd.has("scopes") and fxd.scopes is Dictionary:
					e["scopes"] = (fxd.scopes as Dictionary).duplicate(true)
			"story_stage":
				e["story_id"] = str(fxd.get("story_id", ""))
				e["stage"] = str(fxd.get("stage", ""))
			"story_end":
				e["story_id"] = str(fxd.get("story_id", ""))
				e["status"] = str(fxd.get("status", "done"))
			"grant_trait", "remove_trait":
				e["trait"] = str(fxd.get("trait", ""))
				e["scope"] = str(fxd.get("scope", "root"))
				if fxd.has("target"):
					e["target"] = str(fxd.target)
			"trait_trigger":
				e["trigger"] = str(fxd.get("trigger", fxd.get("id", "")))
				e["scope"] = str(fxd.get("scope", "root"))
			"sect_standing":
				e["amount"] = _clamp_num(
					float(fxd.get("amount", 0)), -30.0, 30.0, "%s sect_standing" % label, warnings, false
				)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"sect_loyalty":
				e["amount"] = _clamp_num(
					float(fxd.get("amount", 0)), -30.0, 30.0, "%s sect_loyalty" % label, warnings, false
				)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"sect_attitude":
				e["amount"] = _clamp_num(
					float(fxd.get("amount", 0)), -30.0, 30.0, "%s sect_attitude" % label, warnings, false
				)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
				if fxd.has("other_sect"):
					e["other_sect"] = str(fxd.other_sect)
			"market_shock":
				var gk: String = str(fxd.get("good_kind", fxd.get("class_id", "herb"))).strip_edges()
				if not _is_valid_market_shock_kind(gk):
					warnings.append("%s: market_shock invalid good_kind '%s'; dropped" % [label, gk])
					continue
				e["good_kind"] = gk
				e["delta"] = clampf(float(fxd.get("delta", 0.2)), -0.5, 0.5)
				e["duration_seasons"] = clampi(int(fxd.get("duration_seasons", 2)), 1, 8)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"clue":
				e["kind"] = str(fxd.get("kind", "rumour"))
				if fxd.has("region_id"):
					e["region_id"] = str(fxd.region_id)
				if fxd.has("slot"):
					e["slot"] = str(fxd.slot)
			"reveal_place":
				if fxd.has("place_id"):
					e["place_id"] = str(fxd.place_id)
				if fxd.has("slot"):
					e["slot"] = str(fxd.slot)
			"scar":
				e["d_density"] = clampf(float(fxd.get("d_density", -0.05)), -0.3, 0.3)
				e["push"] = Dictionary(fxd.get("push", {})).duplicate(true)
				e["cause"] = _text(fxd.get("cause", ""), int(cfg.max_title_chars))
				if fxd.has("place_id"):
					e["place_id"] = str(fxd.place_id)
			"uncover_chronicle":
				e["chronicle_id"] = str(fxd.get("chronicle_id", ""))
			"quest_boon":
				e["quest_id"] = str(fxd.get("quest_id", ""))
				e["title"] = _text(fxd.get("title", ""), int(cfg.max_title_chars))
				e["mods"] = Array(fxd.get("mods", [])).duplicate(true)
				e["tree_points"] = maxi(0, int(fxd.get("tree_points", 0)))
			"access":
				e["key"] = str(fxd.get("key", fxd.get("target", fxd.get("place_id", ""))))
				e["expires_seasons"] = int(fxd.get("expires_seasons", -1))
			"dao_glimpse":
				var realm_min: int = DaoWay.glimpse_realm_min(_gd)
				var p_ctx: Dictionary = Dictionary(ctx.get("player", {}))
				var p_realm: int = int(p_ctx.get("realm_index", 0))
				if p_realm < realm_min:
					warnings.append("%s: dao_glimpse refused below realm %d; dropped" % [label, realm_min])
					continue
				var used_map: Dictionary = {}
				var prec_g: Dictionary = {}
				if _db != null and str(p_ctx.get("id", "")) != "":
					prec_g = _db.get_record("people", str(p_ctx.get("id", "")))
				if ctx.has("way_glimpses_used") and ctx["way_glimpses_used"] is Dictionary:
					used_map = ctx["way_glimpses_used"] as Dictionary
				elif p_ctx.has("way_glimpses_used") and p_ctx["way_glimpses_used"] is Dictionary:
					used_map = p_ctx["way_glimpses_used"] as Dictionary
				elif prec_g.get("way_glimpses_used", null) is Dictionary:
					used_map = prec_g["way_glimpses_used"] as Dictionary
				var slot_key_ctx: String = str(ctx.get("dao_glimpse_slot_key", "")).strip_edges()
				var realm_used: bool = bool(used_map.get(str(p_realm), false)) or bool(used_map.get(p_realm, false))
				var avatar_open: bool = false
				if slot_key_ctx == DaoWay.AVATAR_GLIMPSE_KEY:
					avatar_open = true
				elif realm_used:
					var has_av: bool = (
						bool(ctx.get("has_avatar_fifth_dao", false)) or bool(p_ctx.get("has_avatar_fifth_dao", false))
					)
					var av_id: String = str(p_ctx.get("avatar_way_id", prec_g.get("avatar_way_id", ""))).strip_edges()
					if not has_av and not prec_g.is_empty():
						var tmp_c: Character = Character.from_dict(prec_g)
						has_av = DaoWay.has_avatar_fifth_dao(tmp_c, _gd)
					if has_av and av_id == "" and not bool(used_map.get(DaoWay.AVATAR_GLIMPSE_KEY, false)):
						avatar_open = true
				if realm_used and not avatar_open:
					warnings.append("%s: dao_glimpse allowance already used for realm %d; dropped" % [label, p_realm])
					continue
				var ob: int = maxi(0, int(fxd.get("offer_bonus", 0)))
				if ob > 0:
					e["offer_bonus"] = ob
				var req_slot: String = str(fxd.get("slot_key", "")).strip_edges()
				if req_slot == DaoWay.AVATAR_GLIMPSE_KEY or (realm_used and avatar_open):
					e["slot_key"] = DaoWay.AVATAR_GLIMPSE_KEY
				var raw_pw: Variant = fxd.get("preferred_ways", null)
				if raw_pw is Array and not (raw_pw as Array).is_empty():
					var clean_pw: Array = []
					for pw_item in raw_pw as Array:
						var pws: String = str(pw_item).strip_edges()
						if pws != "" and not DaoWay.way(_gd, pws).is_empty() and not clean_pw.has(pws):
							clean_pw.append(pws)
					if not clean_pw.is_empty():
						e["preferred_ways"] = clean_pw
				var raw_pc: String = str(fxd.get("preferred_category", "")).strip_edges()
				if raw_pc != "":
					if DaoWay.is_valid_category(_gd, raw_pc):
						e["preferred_category"] = raw_pc
					else:
						warnings.append("%s: dao_glimpse unknown preferred_category '%s' ignored" % [label, raw_pc])
		out.append(e)
	return out


## Deterministically picks a non-breakthrough, non-cơ-duyên talisman catalog ID within [param rarity_max].
static func pick_talisman_for_rarity(
	gd: GameData, rarity_max: int, seed_key: String, co_duyen_set: Dictionary = {}
) -> String:
	if gd == null or not gd.registry.has_file(Talismans.CONFIG_FILE):
		return ""
	var r_cap: int = clampi(rarity_max, 1, 6)
	var pool: Array[String] = []
	var fallback_pool: Array[String] = []
	for raw_t in Array(gd.file(Talismans.CONFIG_FILE).get("talismans", [])):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("id", "")).strip_edges()
		if tid == "" or tid == "pha_canh" or str(td.get("category", "")) == "breakthrough":
			continue
		if co_duyen_set.has("talisman:" + tid):
			continue
		fallback_pool.append(tid)
		var eff_rar: int = 1
		if td.has("rarity") and td["rarity"] != null:
			eff_rar = int(td["rarity"])
		elif str(td.get("tier_mode", "scaled")) == "fixed" and td.get("fixed_tier", null) != null:
			eff_rar = maxi(1, int(td["fixed_tier"]) + 1)
		if eff_rar <= r_cap:
			pool.append(tid)
	var cands: Array[String] = pool if not pool.is_empty() else fallback_pool
	if cands.is_empty():
		return ""
	var idx: int = RngUtils.keyed_index(seed_key, cands.size()) if seed_key != "" else 0
	return cands[idx]


func _co_duyen_allowed(ctx: Dictionary) -> bool:
	return (
		bool(ctx.get("edge", false))
		and int(ctx.get("co_duyen_left", 0)) > 0
		and bool(ctx.player.get("at_bottleneck", false))
	)


func _choice_tags(raw: Variant) -> Array:
	if not (raw is Array) or (raw as Array).is_empty():
		return []
	var out: Array = []
	var check_allowed: bool = not _allowed_tags_set.is_empty()
	for tag in raw as Array:
		var ts: String = tag if tag is String else str(tag)
		if not check_allowed or _allowed_tags_set.has(ts):
			out.append(ts)
	return out


func _clamp_num(v: float, lo: float, hi: float, what: String, warnings: Array, round_int: bool) -> float:
	var c: float = clampf(v, lo, hi)
	if round_int:
		c = roundf(c)
	if not is_equal_approx(c, v) and not (round_int and is_equal_approx(c, roundf(v))):
		warnings.append("%s %s clamped to %s" % [what, str(v), str(c)])
	return c


func _element(v: Variant) -> String:
	var s: String = v if v is String else str(v)
	return s if (s != "" and not _gd.element(s).is_empty()) else ""


## Trims [param v] and truncates it to at most [param max_chars] characters.
static func clamp_text(v: Variant, max_chars: int) -> String:
	return _text(v, max_chars)


static func _text(v: Variant, max_chars: int) -> String:
	if v == null:
		return ""
	if v is String:
		var sv: String = v as String
		if sv.is_empty():
			return ""
		var trimmed: String = sv.strip_edges()
		return trimmed.substr(0, max_chars) if trimmed.length() > max_chars else trimmed
	var s: String = str(v).strip_edges()
	return s.substr(0, max_chars) if s.length() > max_chars else s


## Longest allowed [code]lock_hint_*[/code] / derived requirement phrase, in characters.
const MAX_HINT_CHARS: int = 120


## Derives localized VI & EN trigger requirement descriptions for a Special-Branch choice
## from explicit [code]lock_hint_vi[/code]/[code]lock_hint_en[/code] overrides or [param sc_dict].
## Optional [param env] names the event's sect for [code]sect_at_war[/code]; with [param mark] also set,
## each clause of a compound hint is prefixed with a met (✓) / unmet (✗) mark.
static func describe_condition_requirement(
	sc_dict: Dictionary, rcd: Dictionary, gd: GameData, db: WorldDB, env: Dictionary = {}, mark: bool = false
) -> Dictionary:
	return _describe_condition_requirement(sc_dict, rcd, gd, db, env, mark)


static func _describe_condition_requirement(
	sc_dict: Dictionary, rcd: Dictionary, gd: GameData, db: WorldDB, env: Dictionary = {}, mark: bool = false
) -> Dictionary:
	var hint_vi: String = str(rcd.get("lock_hint_vi", "")).strip_edges()
	var hint_en: String = str(rcd.get("lock_hint_en", "")).strip_edges()
	if hint_vi != "" and hint_en != "":
		# Explicit hints are authored as "Requires ..."; the UI strips that clause safely for the unlocked card.
		return {"vi": hint_vi, "en": hint_en, "unlock_vi": hint_vi, "unlock_en": hint_en}
	var derived: Dictionary = _describe_cond_parts(sc_dict, gd, db, env, mark)
	var out_vi: String = hint_vi if hint_vi != "" else str(derived.get("vi", ""))
	var out_en: String = hint_en if hint_en != "" else str(derived.get("en", ""))
	var unl_vi: String = hint_vi if hint_vi != "" else str(derived.get("unlock_vi", ""))
	var unl_en: String = hint_en if hint_en != "" else str(derived.get("unlock_en", ""))
	if out_vi == "":
		out_vi = "Cần điều kiện đặc biệt"
	if out_en == "":
		out_en = "Requires special condition"
	if unl_vi == "":
		unl_vi = "điều kiện đặc biệt"
	if unl_en == "":
		unl_en = "a special condition"
	return {"vi": out_vi, "en": out_en, "unlock_vi": unl_vi, "unlock_en": unl_en}


## Returns [code]{vi, en}[/code]: one human sentence for [param cond] with the "Requires ..." prefix applied
## exactly once at the top level ("Requires Way: Ice Dao or Fire Dao"). Compounds use "or"/"and".
static func _describe_cond_parts(
	cond: Dictionary, gd: GameData, db: WorldDB, env: Dictionary = {}, mark: bool = false
) -> Dictionary:
	if cond.is_empty():
		return {"vi": "", "en": ""}
	var d: Dictionary = _cp(cond, gd, db, env, mark)
	return {
		"vi": str(d.get("full_vi", "")),
		"en": str(d.get("full_en", "")),
		"unlock_vi": str(d.get("alt_vi", "")),
		"unlock_en": str(d.get("alt_en", "")),
	}


## Recursive describer. Returns [code]{full_vi, full_en, alt_vi, alt_en, way, op}[/code]: [code]full_*[/code] is the
## prefixed sentence, [code]alt_*[/code] the bare self-describing noun phrase, [code]way[/code] true when every leaf
## is a positive Way requirement, [code]op[/code] "all"/"any" for a compound or "" for a leaf.
static func _cp(cond: Dictionary, gd: GameData, db: WorldDB, env: Dictionary, mark: bool) -> Dictionary:
	var ctype: String = str(cond.get("type", "")).strip_edges()
	if ctype == "all" or ctype == "any":
		var kids: Array = []
		for sub in Array(cond.get("items", [])):
			if sub is Dictionary:
				var kd: Dictionary = _cp(sub as Dictionary, gd, db, env, mark)
				if str(kd.get("alt_en", "")) != "":
					kd["cond"] = sub
					kids.append(kd)
		if kids.is_empty():
			return _empty_cp()
		if kids.size() == 1:
			return kids[0] as Dictionary
		var sep_en: String = " and " if ctype == "all" else " or "
		var sep_vi: String = " và " if ctype == "all" else " hoặc "
		var vi_parts: PackedStringArray = PackedStringArray()
		var en_parts: PackedStringArray = PackedStringArray()
		var all_way: bool = true
		for kd2 in kids:
			var k: Dictionary = kd2 as Dictionary
			var av: String = str(k.alt_vi)
			var ae: String = str(k.alt_en)
			var kop: String = str(k.get("op", ""))
			if kop != "" and kop != ctype:
				av = "(%s)" % av
				ae = "(%s)" % ae
			elif kop == "" and mark and not env.is_empty():
				var met: bool = _EventConditions.evaluate(k.get("cond", {}) as Dictionary, env, gd, db)
				var mk: String = "✓ " if met else "✗ "
				av = mk + av
				ae = mk + ae
			vi_parts.append(av)
			en_parts.append(ae)
			if not bool(k.get("way", false)):
				all_way = false
		var joined_vi: String = sep_vi.join(vi_parts)
		var joined_en: String = sep_en.join(en_parts)
		return {
			"full_vi": ("Cần Đạo: " if all_way else "Cần: ") + joined_vi,
			"full_en": ("Requires Way: " if all_way else "Requires: ") + joined_en,
			"alt_vi": joined_vi,
			"alt_en": joined_en,
			"way": all_way,
			"op": ctype,
			"kids_vi": vi_parts,
			"kids_en": en_parts,
		}
	return _cp_leaf(cond, ctype, gd, db, env)


static func _empty_cp() -> Dictionary:
	return {"full_vi": "", "full_en": "", "alt_vi": "", "alt_en": "", "way": false, "op": ""}


## Builds a leaf result: [param label_*] is the optional "Requires <label>:" word, [param val_*] the value and
## [param alt_*] the bare phrase used when this leaf sits inside a compound.
static func _leaf_cp(
	label_vi: String, label_en: String, val_vi: String, val_en: String, alt_vi: String = "", alt_en: String = ""
) -> Dictionary:
	var lab_vi: String = ("Cần %s: " % label_vi) if label_vi != "" else "Cần: "
	var lab_en: String = ("Requires %s: " % label_en) if label_en != "" else "Requires: "
	return {
		"full_vi": lab_vi + val_vi,
		"full_en": lab_en + val_en,
		"alt_vi": alt_vi if alt_vi != "" else val_vi,
		"alt_en": alt_en if alt_en != "" else val_en,
		"way": false,
		"op": "",
	}


static func _cp_leaf(cond: Dictionary, ctype: String, gd: GameData, db: WorldDB, env: Dictionary) -> Dictionary:
	match ctype:
		"not":
			var sub_v: Variant = cond.get("item", cond.get("cond", null))
			if sub_v is Dictionary:
				var sd: Dictionary = sub_v as Dictionary
				if str(sd.get("type", "")) == "sect_at_war":
					var flipped: Dictionary = sd.duplicate()
					flipped["value"] = not bool(sd.get("value", true))
					return _cp_leaf(flipped, "sect_at_war", gd, db, env)
				var inner: Dictionary = _cp(sd, gd, db, env, false)
				if str(inner.get("alt_en", "")) != "":
					return _negated_cp(inner)
			return _leaf_cp("", "", "điều kiện đặc biệt", "a special condition")
		"player_has_way":
			return _cp_has_way(cond, gd)
		"player_can_glimpse_way":
			var want_cg: bool = true
			var wid_cg: String = str(cond.get("way_id", "")).strip_edges()
			if cond.has("value"):
				if typeof(cond["value"]) == TYPE_BOOL:
					want_cg = bool(cond["value"])
				elif wid_cg == "" and cond["value"] is String:
					wid_cg = (cond["value"] as String).strip_edges()
			var tgt_vi: String = "một Đạo"
			var tgt_en: String = "a Way"
			if wid_cg != "":
				var gn: Dictionary = _way_names(gd, wid_cg)
				tgt_vi = str(gn.vi)
				tgt_en = str(gn.en)
			elif str(cond.get("category", "")).strip_edges() != "":
				var gc: Dictionary = _way_category_names(str(cond.get("category", "")).strip_edges())
				tgt_vi = "một Đạo (%s)" % str(gc.vi)
				tgt_en = "a Way (%s)" % str(gc.en)
			if want_cg:
				return _leaf_cp("", "", "có thể kiến ngộ %s" % tgt_vi, "able to glimpse %s" % tgt_en)
			return _leaf_cp("", "", "không thể kiến ngộ %s" % tgt_vi, "unable to glimpse %s" % tgt_en)
		"tie_kind":
			return _cp_tie_kind(cond, gd, db)
		"person_alive":
			var pn: String = _person_name_by_cast_key(gd, db, str(cond.get("cast_key", "")).strip_edges())
			var alive: bool = bool(cond.get("value", true))
			var who_vi: String = pn if pn != "" else "người ấy"
			var who_en: String = pn if pn != "" else "that person"
			if alive:
				return _leaf_cp("", "", "%s còn sống" % who_vi, "%s alive" % who_en)
			return _leaf_cp("", "", "%s đã khuất" % who_vi, "%s dead" % who_en)
		"sect_at_war":
			var sect_nm: Dictionary = {"vi": "", "en": ""}
			if not env.is_empty() and db != null:
				var srec: Dictionary = _EventConditions._sect(cond, env, db)
				if not srec.is_empty():
					sect_nm = _sect_names(gd, db, str(srec.get("id", srec.get("key", ""))))
			var war: bool = bool(cond.get("value", true))
			var sv: String = str(sect_nm.vi) if str(sect_nm.vi) != "" else "Tông môn"
			var se: String = str(sect_nm.en) if str(sect_nm.en) != "" else "Sect"
			if war:
				return _leaf_cp("", "", "%s đang chiến tranh" % sv, "%s at war" % se)
			return _leaf_cp("", "", "%s không chiến tranh" % sv, "%s at peace" % se)
		"sect_id":
			var sn: Dictionary = _sect_names(gd, db, str(cond.get("value", "")).strip_edges())
			return _leaf_cp("tông môn", "sect", str(sn.vi), str(sn.en), "là thành viên %s" % str(sn.vi), "membership in %s" % str(sn.en))
		"sect_rank_min", "sect_rank":
			var rn: Dictionary = _rank_names(str(cond.get("value", "")).strip_edges())
			var plus: String = "+" if ctype == "sect_rank_min" else ""
			return _leaf_cp(
				"chức vị", "rank", "%s%s" % [str(rn.vi), plus], "%s%s" % [str(rn.en), plus],
				"chức vị %s%s" % [str(rn.vi), plus], "%s%s rank" % [str(rn.en), plus]
			)
		"realm_min", "realm_max":
			var r_idx: int = _EventConditions._realm_idx(gd, cond.get("value", 0))
			var rl: Dictionary = _realm_names(gd, r_idx, str(cond.get("value", "")))
			var sym: String = "+" if ctype == "realm_min" else " trở xuống"
			var sym_en: String = "+" if ctype == "realm_min" else " or lower"
			return _leaf_cp(
				"cảnh giới", "realm", "%s%s" % [str(rl.vi), sym], "%s%s" % [str(rl.en), sym_en],
				"cảnh giới %s%s" % [str(rl.vi), sym], "%s%s realm" % [str(rl.en), sym_en]
			)
		"attitude_min", "attitude_max":
			var att: int = int(cond.get("value", 0))
			var cmp: String = "≥" if ctype == "attitude_min" else "≤"
			var att_cp: Dictionary = _leaf_cp("", "", "hảo cảm %s %d" % [cmp, att], "attitude %s %d" % [cmp, att])
			att_cp["full_vi"] = "Cần hảo cảm %s %d" % [cmp, att]
			att_cp["full_en"] = "Requires attitude %s %d" % [cmp, att]
			return att_cp
		"has_trait":
			var tn: Dictionary = _trait_names(gd, str(cond.get("trait", cond.get("value", ""))).strip_edges())
			return _leaf_cp("đặc tính", "trait", str(tn.vi), str(tn.en), "đặc tính %s" % str(tn.vi), "%s trait" % str(tn.en))
		"has_flag":
			var fl_cp: Dictionary = _leaf_cp("", "", "biến cố thế giới tương ứng", "active world event")
			fl_cp["full_vi"] = "Cần biến cố thế giới tương ứng"
			fl_cp["full_en"] = "Requires active world event"
			return fl_cp
		"var_cmp":
			return _leaf_cp("", "", "tiến triển câu chuyện phù hợp", "matching story progress")
		"has_item":
			var itn: String = _item_name(gd, str(cond.get("value", cond.get("item", ""))).strip_edges())
			return _leaf_cp("", "", "có %s" % itn, "holding %s" % itn)
		"linh_thach_min":
			var lt: int = int(float(cond.get("value", 0.0)))
			return _leaf_cp("", "", "%d linh thạch trở lên" % lt, "%d spirit stones or more" % lt)
		"tam_ma_min":
			var tm: int = int(float(cond.get("value", 0.0)))
			return _leaf_cp("", "", "tâm ma ≥ %d" % tm, "inner demons ≥ %d" % tm)
		"has_sect":
			if bool(cond.get("value", true)):
				return _leaf_cp("", "", "thuộc một tông môn", "belonging to a sect")
			return _leaf_cp("", "", "không thuộc tông môn nào", "no sect")
		"origin":
			var raw_vals: Array = []
			if cond.has("values") and cond["values"] is Array:
				raw_vals = cond["values"] as Array
			elif cond.get("value") is Array:
				raw_vals = cond["value"] as Array
			else:
				var single_ov: String = str(cond.get("value", "")).strip_edges()
				if single_ov != "":
					raw_vals = [single_ov]
			var vi_parts: PackedStringArray = PackedStringArray()
			var en_parts: PackedStringArray = PackedStringArray()
			for rv in raw_vals:
				var ov: String = str(rv).strip_edges()
				if ov == "":
					continue
				match ov:
					"tong_mon":
						vi_parts.append("Tông Môn")
						en_parts.append("Sect Disciple")
					"tan_tu":
						vi_parts.append("Tán Tu")
						en_parts.append("Rogue Cultivator")
					"gia_toc":
						vi_parts.append("Gia Tộc")
						en_parts.append("Cultivation Clan")
					_:
						vi_parts.append(ov)
						en_parts.append(ov)
			return _leaf_cp("xuất thân", "origin", " / ".join(vi_parts), " / ".join(en_parts))
		"sect_alignment":
			var al: String = str(cond.get("value", "")).strip_edges()
			var al_vi: String = al
			var al_en: String = al
			match al:
				"righteous", "chinh":
					al_vi = "chính đạo"
					al_en = "righteous"
				"demonic", "ma":
					al_vi = "ma đạo"
					al_en = "demonic"
				"neutral", "trung":
					al_vi = "trung lập"
					al_en = "neutral"
			return _leaf_cp("", "", "tông môn %s" % al_vi, "%s sect" % al_en)
		"has_event_hook":
			var hk: String = str(cond.get("hook", cond.get("value", ""))).strip_edges().trim_prefix("event:")
			return _leaf_cp("", "", "cơ duyên «%s»" % hk, "event hook “%s”" % hk)
	return _empty_leaf_fallback()


## Natural-language negation of [param inner] (a [code]_cp[/code] result): "not A", "neither A nor B".
static func _negated_cp(inner: Dictionary) -> Dictionary:
	var op: String = str(inner.get("op", ""))
	var kv: PackedStringArray = inner.get("kids_vi", PackedStringArray()) as PackedStringArray
	var ke: PackedStringArray = inner.get("kids_en", PackedStringArray()) as PackedStringArray
	var vi: String
	var en: String
	if op == "any" and ke.size() >= 2:
		var vi_bits: PackedStringArray = PackedStringArray()
		for k in kv:
			vi_bits.append("không phải %s" % k)
		vi = ", cũng ".join(vi_bits)
		if ke.size() == 2:
			en = "neither %s nor %s" % [ke[0], ke[1]]
		else:
			en = "none of: %s" % ", ".join(ke)
	elif op == "all" and ke.size() >= 2:
		vi = "không đồng thời: %s" % ", ".join(kv)
		en = "not all of: %s" % ", ".join(ke)
	else:
		vi = "không %s" % str(inner.alt_vi)
		en = "not %s" % str(inner.alt_en)
	return _leaf_cp("", "", vi, en)


static func _empty_leaf_fallback() -> Dictionary:
	return {
		"full_vi": "Cần điều kiện đặc biệt",
		"full_en": "Requires special condition",
		"alt_vi": "điều kiện đặc biệt",
		"alt_en": "a special condition",
		"way": false,
		"op": "",
	}


static func _cp_has_way(cond: Dictionary, gd: GameData) -> Dictionary:
	var want: bool = true
	var wid: String = str(cond.get("way_id", "")).strip_edges()
	if cond.has("value"):
		if typeof(cond["value"]) == TYPE_BOOL:
			want = bool(cond["value"])
		elif wid == "" and cond["value"] is String:
			wid = (cond["value"] as String).strip_edges()
	var cat: String = str(cond.get("category", "")).strip_edges()
	var min_cnt: int = maxi(1, int(cond.get("min_count", 1)))
	var state: String = str(cond.get("state", "")).strip_edges()
	var st_vi: String = ""
	var st_en: String = ""
	match state:
		"glimpsed":
			st_vi = "Đã Kiến"
			st_en = "Glimpsed"
		"keystoned":
			st_vi = "Thành Trụ"
			st_en = "Keystoned"
		"mastered":
			st_vi = "Viên Mãn"
			st_en = "Mastered"
	var name_vi: String = ""
	var name_en: String = ""
	if wid != "":
		var wn: Dictionary = _way_names(gd, wid)
		name_vi = str(wn.vi)
		name_en = str(wn.en)
	elif cat != "":
		var cn: Dictionary = _way_category_names(cat)
		var cnt_vi: String = "%d Đạo" % min_cnt if min_cnt > 1 else "một Đạo"
		var cnt_en: String = "%d Ways" % min_cnt if min_cnt > 1 else "a Way"
		name_vi = "%s (%s)" % [cnt_vi, str(cn.vi)]
		name_en = "%s (%s)" % [cnt_en, str(cn.en)]
	elif min_cnt > 1:
		name_vi = "%d Đạo" % min_cnt
		name_en = "%d Ways" % min_cnt
	else:
		name_vi = "một Đạo đã kiến ngộ"
		name_en = "an awakened Way"
	if st_en != "":
		name_vi += " (%s)" % st_vi
		name_en += " (%s)" % st_en
	if not want:
		return {
			"full_vi": "Cần: chưa kiến ngộ %s" % name_vi,
			"full_en": "Requires: not having %s" % name_en,
			"alt_vi": "chưa kiến ngộ %s" % name_vi,
			"alt_en": "not having %s" % name_en,
			"way": false,
			"op": "",
		}
	var is_way: bool = wid != ""
	var plain: bool = min_cnt <= 1 and st_en == ""
	var out: Dictionary = {
		"full_vi": ("Cần Đạo: " if is_way else "Cần: ") + name_vi,
		"full_en": ("Requires Way: " if is_way else "Requires: ") + name_en,
		"alt_vi": name_vi,
		"alt_en": name_en,
		"way": is_way,
		"op": "",
	}
	if cat != "" and not is_way and plain:
		out["full_vi"] = "Cần Đạo (%s)" % str(_way_category_names(cat).vi)
		out["full_en"] = "Requires Way (%s)" % str(_way_category_names(cat).en)
	elif wid == "" and cat == "" and plain:
		out["full_vi"] = "Cần lĩnh ngộ Đạo"
		out["full_en"] = "Requires an awakened Way"
	return out


static func _cp_tie_kind(cond: Dictionary, gd: GameData, db: WorldDB) -> Dictionary:
	var tk: String = str(cond.get("value", "")).strip_edges()
	var kv: String = ""
	var ke: String = ""
	match tk:
		"dao_lu":
			kv = "Đạo Lữ"
			ke = "Dao Companion"
		"ket_nghia":
			kv = "Kết Nghĩa"
			ke = "Sworn Sibling"
		"friend":
			kv = "Bằng Hữu"
			ke = "Friend"
		"rival":
			kv = "Đối Thủ"
			ke = "Rival"
		"master":
			kv = "Sư Phụ"
			ke = "Master"
		"disciple":
			kv = "Đệ Tử"
			ke = "Disciple"
		"enmity", "enemy":
			kv = "Cừu Địch"
			ke = "Enemy"
		_:
			kv = "quan hệ %s" % tk
			ke = "bond %s" % tk
	var pn: String = _person_name_by_cast_key(gd, db, str(cond.get("cast_key", "")).strip_edges())
	var vi: String = kv
	var en: String = ke
	if pn != "":
		vi = "%s với %s" % [kv, pn]
		en = "%s with %s" % [ke, pn]
	return _leaf_cp("", "", vi, en)


## cast_key -> name index of world_history.people and cast_life_events.timed_arrivals,
## valid for the GameData instance [member _wh_names_gd_id].
static var _wh_names: Dictionary = {}
static var _wh_names_gd_id: int = 0


## Display name of the person with [param ck] (live DB first, then shipped world history / timed arrivals), or "".
static func _person_name_by_cast_key(gd: GameData, db: WorldDB, ck: String) -> String:
	if ck == "":
		return ""
	if db != null:
		var rec: Dictionary = _EventConditions._person_by_cast_key(db, ck)
		var nm: String = str(rec.get("name", "")).strip_edges()
		if nm != "":
			return nm
	if gd != null and gd.registry != null:
		# world_history & cast_life_events are static shipped data: index them once per GameData instance.
		var gid: int = gd.get_instance_id()
		if gid != _wh_names_gd_id:
			_wh_names = {}
			if gd.registry.has_file("world_history"):
				for p in Array(gd.file("world_history").get("people", [])):
					if p is Dictionary:
						var pk: String = str((p as Dictionary).get("key", (p as Dictionary).get("cast_key", "")))
						if pk != "" and not _wh_names.has(pk):
							_wh_names[pk] = str((p as Dictionary).get("name", "")).strip_edges()
			if gd.registry.has_file("cast_life_events"):
				for ta in Array(gd.cast_life_events().get("timed_arrivals", [])):
					if ta is Dictionary:
						var tk: String = str((ta as Dictionary).get("cast_key", (ta as Dictionary).get("key", "")))
						if tk != "" and not _wh_names.has(tk):
							_wh_names[tk] = str((ta as Dictionary).get("name", "")).strip_edges()
			_wh_names_gd_id = gid
		return str(_wh_names.get(ck, ""))
	return ""


static func _item_name(gd: GameData, item_id: String) -> String:
	if item_id == "":
		return "vật phẩm"
	if gd != null:
		for rec in [gd.herb(item_id), gd.material(item_id), gd.recipe(item_id)]:
			if rec is Dictionary and not (rec as Dictionary).is_empty():
				var nm: String = str((rec as Dictionary).get("name", "")).strip_edges()
				if nm != "":
					return nm
	return item_id


## Bare Way display names. dao.json has no [code]name_en[/code]; the EN name is the gloss head with any
## leading "Way of the"/"Way of"/"Dao of" removed, then " Dao" appended unless it already ends in Dao/Way.
static func _way_names(gd: GameData, way_id: String) -> Dictionary:
	var w: Dictionary = DaoWay.way(gd, way_id) if gd != null else {}
	var vi_name: String = str(w.get("name", way_id)).strip_edges()
	if vi_name == "":
		vi_name = way_id
	var en_name: String = str(w.get("name_en", "")).strip_edges()
	if en_name == "":
		var gloss: String = str(w.get("gloss", "")).strip_edges()
		if gloss != "":
			var head: String = gloss
			if head.contains(" — "):
				head = head.get_slice(" — ", 0).strip_edges()
			elif head.contains(" - "):
				head = head.get_slice(" - ", 0).strip_edges()
			for lead in ["Way of the ", "Way of ", "Dao of the ", "Dao of ", "The "]:
				if head.begins_with(lead) and head.length() > lead.length():
					head = head.substr(lead.length()).strip_edges()
					break
			if head != "":
				var low_head: String = head.to_lower()
				if low_head.ends_with(" dao") or low_head.ends_with(" way") or low_head == "dao":
					en_name = head
				else:
					en_name = "%s Dao" % head
	if en_name == "":
		en_name = vi_name
	return {"vi": vi_name, "en": en_name}


static func _way_category_names(cat: String) -> Dictionary:
	match cat:
		"arms":
			return {"vi": "Binh Khí", "en": "Arms"}
		"arts":
			return {"vi": "Nghệ Đạo", "en": "Arts"}
		"companion":
			return {"vi": "Đồng Hành", "en": "Companion"}
		"craft":
			return {"vi": "Công Nghệ", "en": "Craft"}
		"defense":
			return {"vi": "Hộ Thân", "en": "Defense"}
		"element":
			return {"vi": "Nguyên Tố", "en": "Element"}
		"heaven":
			return {"vi": "Thiên Đạo", "en": "Heaven"}
		"life":
			return {"vi": "Sinh Mệnh", "en": "Life"}
		"rules":
			return {"vi": "Quy Tắc", "en": "Rules"}
		"soul":
			return {"vi": "Thần Hồn", "en": "Soul"}
	return {"vi": cat, "en": cat}


static func _sect_names(gd: GameData, db: WorldDB, sect_key_or_id: String) -> Dictionary:
	if sect_key_or_id == "":
		return {"vi": "", "en": ""}
	var srec: Dictionary = {}
	if db != null:
		srec = db.get_record("sects", sect_key_or_id)
		if srec.is_empty():
			for s in db.all("sects"):
				if s is Dictionary and str((s as Dictionary).get("key", "")) == sect_key_or_id:
					srec = s as Dictionary
					break
	if srec.is_empty() and gd != null:
		for s in Array(gd.file("world_history").get("sects", [])):
			if s is Dictionary:
				var sd: Dictionary = s as Dictionary
				if str(sd.get("key", "")) == sect_key_or_id or str(sd.get("id", "")) == sect_key_or_id:
					srec = sd
					break
	var vi_name: String = str(srec.get("name", sect_key_or_id)).strip_edges()
	if vi_name == "":
		vi_name = sect_key_or_id
	var en_name: String = str(srec.get("name_en", vi_name)).strip_edges()
	if en_name == "":
		en_name = vi_name
	return {"vi": vi_name, "en": en_name}


static func _rank_names(rank_id: String) -> Dictionary:
	match rank_id:
		"ngoai_mon":
			return {"vi": "Ngoại Môn", "en": "Outer Disciple"}
		"noi_mon":
			return {"vi": "Nội Môn", "en": "Inner Disciple"}
		"truong_lao":
			return {"vi": "Trưởng Lão", "en": "Elder"}
		"tong_chu":
			return {"vi": "Tông Chủ", "en": "Sect Master"}
	return {"vi": rank_id, "en": rank_id}


static func _realm_names(gd: GameData, realm_idx: int, raw_fallback: String) -> Dictionary:
	var r: Dictionary = gd.realm(realm_idx) if gd != null else {}
	var rid: String = str(r.get("id", raw_fallback)).strip_edges()
	var vi_name: String = str(r.get("name", raw_fallback)).strip_edges()
	if vi_name == "":
		vi_name = raw_fallback
	var en_name: String = str(r.get("name_en", "")).strip_edges()
	if en_name == "":
		match rid:
			"luyen_khi":
				en_name = "Qi Refining"
			"truc_co":
				en_name = "Foundation Establishment"
			"ket_dan":
				en_name = "Core Formation"
			"nguyen_anh":
				en_name = "Nascent Soul"
			"hoa_than":
				en_name = "Deity Transformation"
			_:
				en_name = vi_name
	return {"vi": vi_name, "en": en_name}


static func _trait_names(gd: GameData, trait_id: String) -> Dictionary:
	if trait_id == "":
		return {"vi": "", "en": ""}
	if gd != null and gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		var f: Dictionary = NpcTraits.catalogue(gd).file
		for kind in NpcTraits.ALL_KINDS:
			for entry in Array(f.get(kind, [])):
				if not (entry is Dictionary):
					continue
				var ed: Dictionary = entry as Dictionary
				if str(ed.get("id", "")) == trait_id:
					var vi_n: String = str(ed.get("name_vi", ed.get("name", trait_id))).strip_edges()
					var en_n: String = str(ed.get("name", vi_n)).strip_edges()
					return {"vi": vi_n if vi_n != "" else trait_id, "en": en_n if en_n != "" else trait_id}
	return {"vi": trait_id, "en": trait_id}


func _is_valid_market_shock_kind(gk: String) -> bool:
	if gk == "":
		return false
	if gk in ["herb", "ore", "beast", "special"] or gk in CraftEconomy.KINDS:
		return true
	if _gd != null:
		var cids: Array = WorldEconomy.class_ids(_gd)
		if cids.has(gk):
			return true
		for cid in cids:
			if WorldEconomy.kind_of_class(str(cid)) == gk:
				return true
		var crafted_specs: Dictionary = CraftEconomy.specs(_gd)
		if crafted_specs.has(gk):
			return true
		for cid in crafted_specs:
			if CraftEconomy.kind_of_class(str(cid)) == gk:
				return true
	return false
