class_name EventValidator
extends RefCounted
## Normalizes an event proposed by any source (authored template, hook, story, quest stage, or
## LLM JSON) into the engine's canonical event shape, clamping every number to the per-event and
## chain/story budgets, registering any new person in WorldDB before the event can appear,
## enforcing trait-gated [code]show_conditions[/code], and guaranteeing a free exit when every
## choice costs spirit stones (design/gdd/event-engine.md Rules 1, 13, 14, 21, 23; Formulas C).
## Data: events_budgets.json.
##
## Normalized event:
##   {title, text, log, npc_id, place_id, sect_id, source, template_id, kind, hook,
##    story_id, story_instance_id, story_name, story_stage, chain_id, followup_of,
##    illustration, situation, ground_tags, no_heal, mercy_choice, once, once_per_life,
##    once_per_world, cooldown_seasons, npc_capable, newsworthy, choices: [...]}
##
## Usage:
## [codeblock]
## var v := EventValidator.new(gd, db, builds)
## var res: Dictionary = v.normalize(raw_json, ctx, rng, "template:ev_01")
## if res.ok: session.pending_event = res.event
## for w in res.warnings: print("clamped: ", w)
## [/codeblock]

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
	for t in Array(cfg.get("item_effect_types", ["herb", "material", "artifact", "cong_phap", "pill", "talisman", "treasure"])):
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
## Optional [param opts]: [code]{chain_id, max_effects_override, rarity_bonus, env, npc_mode}[/code].
func normalize(raw: Variant, ctx: Dictionary, rng: RandomNumberGenerator, source: String, opts: Dictionary = {}) -> Dictionary:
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
	var max_fx: int = int(opts.get("max_effects_override", rd.get("max_effects_override", int(cfg.max_effects_per_outcome))))
	if max_fx <= 0:
		max_fx = int(cfg.max_effects_per_outcome)
	var rarity_bonus: int = maxi(0, int(opts.get("rarity_bonus", rd.get("rarity_bonus", 0))))
	var npc_mode: bool = bool(opts.get("npc_mode", false))

	var filtered_raw: Array = []
	var has_env: bool = not env.is_empty()
	for rc in (raw_choices as Array):
		if typeof(rc) != TYPE_DICTIONARY:
			warnings.append("dropped a non-object choice")
			continue
		var rcd: Dictionary = rc as Dictionary
		if has_env:
			var sc_v: Variant = rcd.get("show_conditions")
			if sc_v is Dictionary and not (sc_v as Dictionary).is_empty():
				if not _EventConditions.evaluate(sc_v as Dictionary, env, _gd, _db):
					continue
		filtered_raw.append(rcd)

	if filtered_raw.size() < min_choices:
		return {"ok": false, "error": "too few valid choices", "warnings": warnings}
	var max_choices: int = int(cfg.max_choices)
	if filtered_raw.size() > max_choices:
		warnings.append("choices truncated to %d" % max_choices)
		filtered_raw = filtered_raw.slice(0, max_choices)

	var npc_id: String = _resolve_npc(rd.get("npc"), ctx, rng, warnings, cfg)
	var choices: Array = []
	var fx_opts := {
		"chain_id": chain_id,
		"chain_rec": chain_rec,
		"max_effects": max_fx,
		"rarity_bonus": rarity_bonus,
		"npc_mode": npc_mode,
	}
	var free_exists: bool = false
	for rcd in filtered_raw:
		var check: Dictionary = _check(rcd.get("check"), npc_id, rd, warnings, cfg)
		var suc_raw: Variant = rcd.get("success")
		var fail_raw: Variant = rcd.get("failure", suc_raw)
		var always_fx: Array = _effects(rcd.get("always"), ctx, warnings, "always", fx_opts, cfg)
		if not free_exists:
			var has_cost: bool = false
			for afx in always_fx:
				if (afx as Dictionary).type == "linh_thach" and float((afx as Dictionary).amount) < 0.0:
					has_cost = true
					break
			if not has_cost:
				free_exists = true
		var ch_out := {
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
			ch_out["show_conditions"] = {} if (sc_v2 as Dictionary).is_empty() else (sc_v2 as Dictionary).duplicate(true)
		choices.append(ch_out)
	if choices.size() < min_choices:
		return {"ok": false, "error": "too few valid choices", "warnings": warnings}

	# Every event must be answerable by a player with no linh thạch, or it would block
	# all time-consuming actions forever (softlock).
	if not free_exists:
		var exit: Dictionary = cfg.free_exit_choice
		choices.append({
			"label": str(exit.label),
			"tags": ["cautious"],
			"trait_badge": "",
			"check": {"type": "none"},
			"always": [],
			"success": {"text": str(exit.text), "empty_text": "", "hidden": false, "deadly": false, "effects": []},
			"failure": {"text": str(exit.text), "empty_text": "", "hidden": false, "deadly": false, "effects": []},
		})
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
		"kind": str(rd.get("kind", "hook" if hook_s != "" else "pulse")),
		"hook": hook_s,
		"story_id": str(rd.get("story_id", "")),
		"story_instance_id": str(rd.get("story_instance_id", "")),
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
	return {"ok": true, "event": event, "warnings": warnings, "error": ""}


func _resolve_npc(npc: Variant, ctx: Dictionary, rng: RandomNumberGenerator, warnings: Array, cfg: Dictionary = {}) -> String:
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
			if raw_enemy != "" and raw_enemy != "event_npc" and raw_enemy != "other" and _db != null and _db.has_record("people", raw_enemy):
				enemy_id = raw_enemy
			if enemy_id == "":
				warnings.append("combat check without an opponent -> Căn cốt check")
				return {"type": "stat", "stat": "can_cot", "difficulty": 50.0}
			var gt_raw: Variant = cd.get("ground_tags", event_raw.get("ground_tags"))
			var out_c := {
				"type": "combat",
				"enemy": enemy_id,
				"situation": str(cd.get("situation", event_raw.get("situation", "foreseen"))),
				"ground_tags": (gt_raw as Array).duplicate() if (gt_raw is Array and not (gt_raw as Array).is_empty()) else [],
				"no_heal": bool(cd.get("no_heal", event_raw.get("no_heal", false))),
				"mercy_allowed": bool(cd.get("mercy_allowed", event_raw.get("mercy_choice", false))),
			}
			return out_c
	return {"type": "none"}


func _outcome(raw: Variant, ctx: Dictionary, warnings: Array, label: String, fx_opts: Dictionary, cfg: Dictionary = {}, max_t: int = -1) -> Dictionary:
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


func _effects(raw: Variant, ctx: Dictionary, warnings: Array, label: String, fx_opts: Dictionary = {}, cfg_opt: Dictionary = {}) -> Array:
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
			var po_key: String = t if t != "talisman" else ("talisman:" + str(fxd.get("talisman", "")))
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
				e.amount = _clamp_num(float(fxd.get("amount", 0)), -float(b.linh_thach_loss_max), lt_hi, "%s linh_thach" % label, warnings, true)
				if fxd.has("source") and str(fxd.source) != "":
					e["source"] = str(fxd.source)
				if fxd.has("npc") and str(fxd.npc) != "":
					e["npc"] = str(fxd.npc)
			"tu_vi":
				var tv_hi: float = float(b.tu_vi_max)
				if not chain_rec.is_empty():
					tv_hi = minf(tv_hi, maxf(0.0, float(chain_left.get("tu_vi", tv_hi))))
				e.amount = _clamp_num(float(fxd.get("amount", 0)), 0.0, tv_hi, "%s tu_vi" % label, warnings, true)
			"khi_huyet_loss_pct":
				e.amount = _clamp_num(float(fxd.get("amount", 0)), 0.0, float(b.khi_huyet_loss_pct_max), "%s khi_huyet_loss_pct" % label, warnings, false)
			"tam_ma":
				e.amount = _clamp_num(float(fxd.get("amount", 0)), -float(b.tam_ma_max), float(b.tam_ma_max), "%s tam_ma" % label, warnings, false)
			"dan_doc":
				e.amount = _clamp_num(float(fxd.get("amount", 0)), -float(b.dan_doc_max), float(b.dan_doc_max), "%s dan_doc" % label, warnings, false)
			"relationship":
				e.amount = _clamp_num(float(fxd.get("amount", 0)), -float(b.relationship_max), float(b.relationship_max), "%s relationship" % label, warnings, true)
				e.npc = str(fxd.get("npc", "event_npc"))
			"tree_point":
				e.amount = _clamp_num(float(fxd.get("amount", 1)), 0.0, float(b.tree_point_max), "%s tree_point" % label, warnings, true)
			"herb":
				e.element = _element(fxd.get("element", ""))
				e.herb = str(fxd.get("herb", "")) if not _gd.herb(str(fxd.get("herb", ""))).is_empty() else ""
				var age_max: float = float(b.herb_age_max)
				if fxd.has("age_range"):
					var ar: Array = fxd.age_range
					e.age_range = [clampf(float(ar[0]), 0.0, age_max), clampf(float(ar[1]), 0.0, age_max)]
				else:
					var a: float = _clamp_num(float(fxd.get("age", 5.0)), 0.0, age_max, "%s herb age" % label, warnings, false)
					e.age_range = [a, a]
				var h_rar_cap: int = mini(6, int(b.herb_rarity_max) + rb_bonus)
				e.rarity_max = clampi(int(fxd.get("rarity_max", h_rar_cap)), 1, h_rar_cap)
			"material":
				e.element = _element(fxd.get("element", ""))
				e.material = str(fxd.get("material", "")) if not _gd.material(str(fxd.get("material", ""))).is_empty() else ""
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
				var key: String = t if t != "talisman" else "talisman:" + str(fxd.get("talisman", ""))
				if t == "talisman" and Talismans.def_of(_gd, str(fxd.get("talisman", ""))).is_empty():
					warnings.append("%s: unknown talisman dropped" % label)
					continue
				if _co_duyen_set.has(key) and not _co_duyen_allowed(ctx):
					warnings.append("%s: %s is a cơ duyên gift (requires edge, bottleneck, and remaining realm allowance); dropped" % [label, key])
					continue
				if t == "talisman":
					e.talisman = str(fxd.talisman)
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
					warnings.append("%s: pill '%s' unknown or over budget; dropped" % [label, str(fxd.get("recipe", ""))])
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
				e["amount"] = _clamp_num(float(fxd.get("amount", 0)), -30.0, 30.0, "%s sect_standing" % label, warnings, false)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"sect_loyalty":
				e["amount"] = _clamp_num(float(fxd.get("amount", 0)), -30.0, 30.0, "%s sect_loyalty" % label, warnings, false)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"sect_attitude":
				e["amount"] = _clamp_num(float(fxd.get("amount", 0)), -30.0, 30.0, "%s sect_attitude" % label, warnings, false)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
				if fxd.has("other_sect"):
					e["other_sect"] = str(fxd.other_sect)
			"market_shock":
				e["good_kind"] = str(fxd.get("good_kind", fxd.get("class_id", "herb")))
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
					var has_av: bool = bool(ctx.get("has_avatar_fifth_dao", false)) or bool(p_ctx.get("has_avatar_fifth_dao", false))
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


func _co_duyen_allowed(ctx: Dictionary) -> bool:
	return bool(ctx.get("edge", false)) and int(ctx.get("co_duyen_left", 0)) > 0 and bool(ctx.player.get("at_bottleneck", false))


func _choice_tags(raw: Variant) -> Array:
	if not (raw is Array) or (raw as Array).is_empty():
		return []
	var out: Array = []
	var check_allowed: bool = not _allowed_tags_set.is_empty()
	for tag in (raw as Array):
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
