extends RefCounted
## Realms (#8) & Guidance Layer (#35) Plant-Plan Solver & Growth-Step Evaluator (ADR-0006).
##
## Extracted collaborator behind [Advisor]. Strictly pure-peek / read-only with zero `static var`
## caches and zero back-references to [Advisor] or [GameSession].


## Full Realms (#8) & Guidance Layer (#35) Plant Plan (guidance-layer.md Rule 4, Formula F2 Steps 1-6,
## AC-GL-13, AC-GL-14, W2). Computes live `B_remaining`, `P_none`, staggered multi-plot schedule,
## `plus_one_plot_b`, exact unrolled refill-chain `next_growth_step_pct` inverted through `#7` `k = 10`,
## per-herb home climate `fit_growth`, `Used(k)` plot isolation, `h <= 0` / `n_plots == 0` with `B_held`
## guards, and W2 `seed_rarity_by_realm` + open-home-market gates before emitting `plant_seed` steps.
## Strictly read-only (0 WorldDB writes, 0 session.rng draws, deep-copied payload).
static func plant_plan(s: Object, recipe_id: String = "", opts: Dictionary = {}, progress_fn: Callable = Callable(), herb_ground_fn: Callable = Callable()) -> Dictionary:
	var empty := empty_plant_plan()
	if s == null or s.player == null or s.gd == null or s.db == null:
		return empty
	var ctx: Dictionary = _build_plant_plan_ctx(s, recipe_id, opts, progress_fn)
	var recipe: Dictionary = ctx.recipe
	if recipe.is_empty():
		return empty
	return _solve_plant_plan(s, ctx, herb_ground_fn)


## Exact Formula F2 Step 6 unrolled refill-chain feasibility and safe inverse of `#7` `k = 10`
## `herb_growth_pct` log curve (guidance-layer.md F2 Step 6, AC-GL-13d).
## Guards `W_avail <= 0.0` (zero divide-by-zero) and `u > 20.0` (zero `exp()` overflow).
static func compute_next_growth_step(
	c_values: Array,
	b_remaining: int,
	w_avail: float,
	y_climb_rem: float,
	step_gap: float,
	h_wood: float,
	sigma_pos: float,
	sigma_neg: float,
	k_hgp: float = 10.0
) -> Dictionary:
	var b_next: int = b_remaining + 1
	if w_avail <= 0.0 or y_climb_rem + float(b_next - 1) * step_gap > w_avail + 1e-9:
		return {
			"ok": false,
			"next_growth_step_pct": INF,
			"raw_delta": INF,
			"h_need": INF,
			"reason": "attempt_time_capped",
			"text": "Attempt-time capped (refill time limits brews)",
		}
	if b_next <= 0 or c_values.size() < b_next or is_inf(float(c_values[b_next - 1])):
		return {
			"ok": false,
			"next_growth_step_pct": INF,
			"raw_delta": INF,
			"h_need": INF,
			"reason": "attempt_time_capped",
			"text": "Attempt-time capped (refill time limits brews)",
		}
	var h_need: float = 0.0
	for j in range(1, b_next + 1):
		var c_j: float = float(c_values[j - 1])
		if is_inf(c_j):
			return {
				"ok": false,
				"next_growth_step_pct": INF,
				"raw_delta": INF,
				"h_need": INF,
				"reason": "attempt_time_capped",
				"text": "Attempt-time capped (refill time limits brews)",
			}
		var w_j: float = w_avail - float(b_next - j) * step_gap
		if c_j > 0.0:
			if w_j <= 0.0:
				return {
					"ok": false,
					"next_growth_step_pct": INF,
					"raw_delta": INF,
					"h_need": INF,
					"reason": "attempt_time_capped",
					"text": "Attempt-time capped (refill time limits brews)",
				}
			h_need = maxf(h_need, c_j / w_j)
	var eff_k: float = maxf(1e-6, k_hgp)
	var hgp_need: float = 100.0 * (h_need / maxf(1e-9, h_wood) - 1.0)
	var u: float = (hgp_need - sigma_neg) / eff_k
	if is_nan(u) or is_inf(u) or u > 20.0:
		return {
			"ok": false,
			"next_growth_step_pct": INF,
			"raw_delta": INF,
			"h_need": h_need,
			"reason": "unreachable_via_growth",
			"text": "Unreachable via herb growth",
		}
	var raw_delta: float = maxf(0.0, eff_k * (exp(u) - 1.0) - sigma_pos)
	var step_pct: float = float(ceili(raw_delta - 1e-9)) if raw_delta > 0.0 else 0.0
	return {
		"ok": true,
		"next_growth_step_pct": step_pct,
		"raw_delta": raw_delta,
		"h_need": h_need,
		"reason": "",
		"text": "Next brew step: +%d%% herb growth" % int(step_pct),
	}


## Single interactive pre-sow downgrade scorer (guidance-layer.md Rule 4.4, Formula F2 Step 5, AC-GL-13b).
## Pins `plot_index` to `herb_or_item_id` (crediting it if it is a plan herb) and runs optimal Step 3 LPT
## on all remaining crops to compute `B_manual`. Emits a downgrade warning whenever `B_manual < B_remaining`.
## Strictly read-only.
static func evaluate_manual_sow(
	s: Object,
	plot_index: int,
	herb_or_item_id: String,
	recipe_id: String = "",
	opts: Dictionary = {},
	progress_fn: Callable = Callable(),
	herb_ground_fn: Callable = Callable()
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "b_manual": 0, "b_plan": 0, "b_remaining": 0, "downgrade": false, "warning": ""}
	var ctx: Dictionary = _build_plant_plan_ctx(s, recipe_id, opts, progress_fn)
	if (ctx.recipe as Dictionary).is_empty():
		return {"ok": false, "b_manual": 0, "b_plan": 0, "b_remaining": 0, "downgrade": false, "warning": ""}
	var base_plan: Dictionary = _solve_plant_plan(s, ctx)
	var b_plan: int = int(base_plan.b_remaining)
	var p_brew: float = float(base_plan.p_brew)
	var p_none_plan: float = float(base_plan.p_none)
	var n_plots: int = int(ctx.n_plots)
	if plot_index < 0 or plot_index >= n_plots:
		return {
			"ok": false,
			"reason": "invalid_plot",
			"b_manual": b_plan,
			"b_plan": b_plan,
			"b_remaining": b_plan,
			"p_none_manual": p_none_plan,
			"p_none_plan": p_none_plan,
			"downgrade": false,
			"warning": "",
			"plot": plot_index,
			"target_id": herb_or_item_id,
		}
	# Build virtual herb state with plot_index pinned to herb_or_item_id.
	var unplanted_v: Array = (ctx.unplanted_herbs as Array).duplicate(true)
	var planted_v: Dictionary = (ctx.planted_by_plot as Dictionary).duplicate(true)
	var tpl: String = herb_or_item_id
	var start_age: float = 0.0
	var vid: String = "__manual_sow_%d__" % plot_index
	if s.db.has_record("items", herb_or_item_id):
		var it_rec: Dictionary = s.db.get_record("items", herb_or_item_id)
		tpl = str(it_rec.get("template", ""))
		start_age = float(it_rec.get("age", 0.0))
		vid = herb_or_item_id
		unplanted_v = unplanted_v.filter(func(h): return str(h.id) != herb_or_item_id)
	var hdef: Dictionary = s.gd.herb(tpl)
	var els: Array = ItemFactory.herb_elements(hdef) if not hdef.is_empty() else []
	var mature_v: float = float(opts.get("sow_mature_years", hdef.get("mature_years", 1.0))) if opts.has("sow_mature_years") else float(hdef.get("mature_years", 1.0))
	planted_v[plot_index] = {
		"id": vid,
		"template": tpl,
		"age": start_age,
		"plot": plot_index,
		"elements": els,
		"el_count": els.size(),
		"mature_years": mature_v,
	}
	var sim_ctx: Dictionary = ctx.duplicate(false)
	sim_ctx["unplanted_herbs"] = unplanted_v
	sim_ctx["planted_by_plot"] = planted_v
	var count_res: Dictionary = _count_b_remaining(s, sim_ctx, n_plots)
	var b_manual: int = int(count_res.b_remaining)
	var p_none_manual: float = pow(1.0 - p_brew, float(b_manual))
	var downgrade: bool = b_manual < b_plan
	var warning: String = ""
	if downgrade:
		warning = "This layout brews %d; the plan brews %d (%.0f%% pill failure risk)" % [b_manual, b_plan, p_none_plan * 100.0]
	return {
		"ok": true,
		"b_manual": b_manual,
		"b_plan": b_plan,
		"b_remaining": b_plan,
		"p_none_manual": p_none_manual,
		"p_none_plan": p_none_plan,
		"downgrade": downgrade,
		"warning": warning,
		"plot": plot_index,
		"target_id": herb_or_item_id,
	}


## Full multi-wave manual layout scorer (guidance-layer.md Rule 4.4, Formula F2 Step 5, canh-gioi.md:776, AC-GL-13b).
## Simulates fixed sequential `per_plot_queues` without re-packing to compute exact completion timestamps `T_k`
## and `B_manual`. Emits a downgrade warning whenever `B_manual < B_remaining`. Strictly read-only.
static func evaluate_manual_layout(
	s: Object,
	per_plot_queues: Array,
	recipe_id: String = "",
	opts: Dictionary = {},
	progress_fn: Callable = Callable(),
	herb_ground_fn: Callable = Callable()
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "b_manual": 0, "b_plan": 0, "b_remaining": 0, "downgrade": false, "warning": ""}
	var ctx: Dictionary = _build_plant_plan_ctx(s, recipe_id, opts, progress_fn)
	var recipe: Dictionary = ctx.recipe
	if recipe.is_empty():
		return {"ok": false, "b_manual": 0, "b_plan": 0, "b_remaining": 0, "downgrade": false, "warning": ""}
	var base_plan: Dictionary = _solve_plant_plan(s, ctx)
	var b_plan: int = int(base_plan.b_remaining)
	var p_brew: float = float(base_plan.p_brew)
	var p_none_plan: float = float(base_plan.p_none)
	var gd: GameData = s.gd
	var h: float = float(ctx.h)
	var n_plots: int = int(ctx.n_plots)
	var home_place: Dictionary = ctx.home_place
	var comp_map: Dictionary = _recipe_companion_targets(gd, recipe)
	var main_ages: Dictionary = _recipe_main_ages(recipe)

	# Build timed harvest events: held unplanted herbs are ready at t = 0.0; live planted herbs finish first.
	var harvests: Array = []
	var next_hid: int = 0
	for uh in ctx.unplanted_herbs:
		harvests.append({
			"id": str(uh.id),
			"template": str(uh.template),
			"age": float(uh.age),
			"elements": Array(uh.elements).duplicate(),
			"el_count": int(uh.el_count),
			"value": Alchemy.value_at(gd, str(uh.template), float(uh.age)),
			"time": 0.0,
		})
	var plot_t: Array = []
	plot_t.resize(n_plots)
	plot_t.fill(0.0)
	for p in n_plots:
		if (ctx.planted_by_plot as Dictionary).has(p):
			var ph: Dictionary = (ctx.planted_by_plot as Dictionary)[p]
			var ptpl: String = str(ph.template)
			var t_age: float = _default_target_age_for(gd, recipe, ptpl, main_ages, comp_map)
			var hf: Dictionary = _plan_herb_fit(gd, ptpl, home_place, opts)
			var fg: float = float(hf.growth)
			var rem_age: float = maxf(0.0, t_age - float(ph.age))
			if rem_age <= 0.0:
				plot_t[p] = 0.0
				harvests.append({
					"id": str(ph.id),
					"template": ptpl,
					"age": float(ph.age),
					"elements": Array(ph.elements).duplicate(),
					"el_count": int(ph.el_count),
					"value": Alchemy.value_at(gd, ptpl, float(ph.age)),
					"time": 0.0,
				})
			elif h <= 0.0 or fg <= 0.0:
				plot_t[p] = INF
			else:
				var dt: float = rem_age / (fg * h)
				plot_t[p] = dt
				harvests.append({
					"id": str(ph.id),
					"template": ptpl,
					"age": t_age,
					"elements": Array(ph.elements).duplicate(),
					"el_count": int(ph.el_count),
					"value": Alchemy.value_at(gd, ptpl, t_age),
					"time": dt,
				})

	var q_limit: int = mini(n_plots, per_plot_queues.size())
	for p in q_limit:
		if is_inf(float(plot_t[p])):
			continue
		var q_arr: Variant = per_plot_queues[p]
		if not (q_arr is Array):
			continue
		for raw_entry in q_arr as Array:
			var etpl: String = ""
			var target_age: float = -1.0
			if raw_entry is Dictionary:
				var ed: Dictionary = raw_entry as Dictionary
				etpl = str(ed.get("herb", ed.get("herb_id", ed.get("template", ""))))
				if ed.has("target_age"):
					target_age = float(ed["target_age"])
			else:
				etpl = str(raw_entry)
			if etpl == "":
				continue
			if target_age < 0.0:
				target_age = _default_target_age_for(gd, recipe, etpl, main_ages, comp_map)
			var hf_q: Dictionary = _plan_herb_fit(gd, etpl, home_place, opts)
			var fg_q: float = float(hf_q.growth)
			if h <= 0.0 or fg_q <= 0.0 or not bool(hf_q.plantable):
				plot_t[p] = INF
				break
			plot_t[p] = float(plot_t[p]) + target_age / (fg_q * h)
			var hdef_q: Dictionary = gd.herb(etpl)
			var els_q: Array = ItemFactory.herb_elements(hdef_q) if not hdef_q.is_empty() else []
			next_hid += 1
			harvests.append({
				"id": "__layout_%d_%d__" % [p, next_hid],
				"template": etpl,
				"age": target_age,
				"elements": els_q,
				"el_count": els_q.size(),
				"value": Alchemy.value_at(gd, etpl, target_age),
				"time": float(plot_t[p]),
			})

	# Collect sorted distinct completion timestamps and compute exact T_1, T_2, ...
	var times: Array = [0.0]
	for hv in harvests:
		var tv: float = float(hv.time)
		if not is_inf(tv):
			times.append(tv)
	times.sort()
	var uniq_times: Array = []
	for tv in times:
		if uniq_times.is_empty() or absf(float(tv) - float(uniq_times[-1])) > 1e-9:
			uniq_times.append(float(tv))

	var t_by_k: Array = []
	for tv in uniq_times:
		var avail: Array = harvests.filter(func(x): return float(x.time) <= float(tv) + 1e-9)
		var max_k: int = _count_craftable_from_pool(gd, recipe, avail)
		while t_by_k.size() < max_k:
			t_by_k.append(float(tv))

	# Apply Step 3 attempt counting rule to compute B_manual.
	var age: float = float(ctx.age)
	var l_cap: float = float(ctx.l_cap)
	var season_len: float = float(ctx.season_len)
	var y_climb: float = float(ctx.y_climb_rem)
	var step_gap: float = float(ctx.step_gap)
	var b_manual: int = 0
	var prev_attempt: float = 0.0
	for idx in t_by_k.size():
		var t_wait: float = float(t_by_k[idx])
		var attempt_age: float = (age + maxf(t_wait, y_climb)) if idx == 0 else maxf(age + t_wait, prev_attempt + step_gap)
		if attempt_age <= l_cap - season_len + 1e-9:
			b_manual = idx + 1
			prev_attempt = attempt_age
		else:
			break

	var p_none_manual: float = pow(1.0 - p_brew, float(b_manual))
	var downgrade: bool = b_manual < b_plan
	var warning: String = ""
	if downgrade:
		warning = "This layout brews %d; the plan brews %d (%.0f%% pill failure risk)" % [b_manual, b_plan, p_none_plan * 100.0]
	return {
		"ok": true,
		"b_manual": b_manual,
		"b_plan": b_plan,
		"b_remaining": b_plan,
		"p_none_manual": p_none_manual,
		"p_none_plan": p_none_plan,
		"downgrade": downgrade,
		"warning": warning,
		"completion_times": t_by_k.duplicate(),
	}


## Returns the canonical empty Plant Plan payload when no active life or recipe is available.
static func empty_plant_plan() -> Dictionary:
	return {
		"recipe_id": "",
		"recipe_name": "",
		"b_remaining": 0,
		"b": 0,
		"b_held": 0,
		"t_1": INF,
		"years_first": INF,
		"p_brew": 0.0,
		"p_none": 1.0,
		"plus_one_plot_b": 0,
		"plus_one_plot_delta": 0,
		"next_growth_step_pct": INF,
		"next_growth_step_raw": INF,
		"next_growth_h_need": INF,
		"next_growth_step_reason": "",
		"next_growth_step_text": "",
		"zero_growth": false,
		"n_plots": 0,
		"h": 0.0,
		"can_apply_now": false,
		"can_tend_field_now": false,
		"home_market_open": false,
		"home_market_reason": "",
		"w2_blocked": false,
		"w2_block_reason": "",
		"blocked_seed_steps": [],
		"seed_cost_lt": 0,
		"recommended_steps": [],
		"plot_queues": [],
		"schedule": [],
		"unplantable_herbs": [],
		"warnings": [],
		"c_values": [],
	}


static func _build_plant_plan_ctx(s: Object, recipe_id: String, opts: Dictionary, progress_fn: Callable = Callable()) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var recipe: Dictionary = {}
	if opts.has("recipe") and opts["recipe"] is Dictionary:
		recipe = (opts["recipe"] as Dictionary).duplicate(true)
	elif recipe_id != "":
		recipe = gd.recipe(recipe_id)
	elif c.realm_index < gd.realms().size() - 1:
		recipe = recipe_for_tag(gd, str(gd.realm(c.realm_index + 1).entry_requirement.item_tag))
	var home_place: Dictionary = s.db.get_record("places", c.home_id) if c.home_id != "" else {}
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var season_len: float = 1.0 / float(spy)
	var n_plots: int = maxi(0, int(opts["n_plots"])) if opts.has("n_plots") else (0 if home_place.is_empty() else maxi(0, s.field.plot_count(c, sh)))
	var h: float = maxf(0.0, float(opts["h"])) if opts.has("h") else maxf(0.0, CharacterRules.herb_growth(c, gd, sh).total)
	var h_wood: float = maxf(1.0, float(opts["h_wood"])) if opts.has("h_wood") else (1.0 + c.linh_can.purity("moc") * float(gd.element_effects().herb_growth_pct_per_purity))
	var sigma_pos: float = maxf(0.0, float(opts["sigma_pos"])) if opts.has("sigma_pos") else maxf(0.0, sh.positive("herb_growth_pct"))
	var sigma_neg: float = minf(0.0, float(opts["sigma_neg"])) if opts.has("sigma_neg") else minf(0.0, sh.negative("herb_growth_pct"))
	var k_hgp: float = float(opts.get("k_hgp", gd.attributes().get("bonus_curves", {}).get("herb_growth_pct", 10.0)))
	var l_cap: float = maxf(0.0, float(opts["l_cap"])) if opts.has("l_cap") else maxf(0.0, CultivationRules.lifespan(c, gd, sh).total)
	var age: float = float(opts["age"]) if opts.has("age") else float(c.age)
	var prog: Dictionary = progress_fn.call(s) if progress_fn.is_valid() else {"rate": 0.0}
	var rate_now: float = maxf(float(prog.get("rate", 0.0)), 1.0)
	var y_climb_rem: float = maxf(0.0, float(opts["y_climb_rem"])) if opts.has("y_climb_rem") else (0.0 if CultivationRules.at_bottleneck(c, gd) else _seasons_to_full_bar(c, gd, rate_now) * season_len)
	var y_refill: float = maxf(0.0, float(opts["y_refill"])) if opts.has("y_refill") else (float(gd.breakthrough_rules().failure_tu_vi_loss_pct) * Ladder.bar_cost(gd, c.realm_index) / maxf(_rate_at_stage(c, gd, rate_now, Ladder.GREAT_PERFECTION), 1e-9) * season_len)
	var step_gap: float = y_refill + season_len
	var p_brew: float = clampf(float(opts["p_brew"]), 0.0, 1.0) if opts.has("p_brew") else (0.0 if recipe.is_empty() else clampf(s.alchemy.success_chance(c, sh, recipe).total / 100.0, 0.0, 1.0))

	var unplanted: Array = []
	var planted_map: Dictionary = {}
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) != "herb":
			continue
		var tpl: String = str(it.get("template", ""))
		var hdef: Dictionary = gd.herb(tpl)
		var els: Array = ItemFactory.herb_elements(hdef) if not hdef.is_empty() else []
		var p_idx: int = int(it.get("plot", -1))
		var snap := {
			"id": str(it.get("id", "")),
			"template": tpl,
			"age": float(it.get("age", 0.0)),
			"plot": p_idx,
			"elements": els,
			"el_count": els.size(),
			"mature_years": float(hdef.get("mature_years", 1.0)),
			"spirit_garden_applied": bool(it.get("spirit_garden_applied", false)),
		}
		if p_idx < 0:
			unplanted.append(snap)
		elif p_idx < n_plots:
			planted_map[p_idx] = snap
	return {
		"c": c,
		"gd": gd,
		"sh": sh,
		"recipe": recipe,
		"home_place": home_place,
		"n_plots": n_plots,
		"h": h,
		"h_wood": h_wood,
		"sigma_pos": sigma_pos,
		"sigma_neg": sigma_neg,
		"k_hgp": k_hgp,
		"l_cap": l_cap,
		"age": age,
		"season_len": season_len,
		"w_avail": maxf(0.0, l_cap - season_len - age),
		"y_climb_rem": y_climb_rem,
		"y_refill": y_refill,
		"step_gap": step_gap,
		"p_brew": p_brew,
		"spirit_garden": BeastKeeper.has_spirit_garden(c, gd, sh),
		"unplanted_herbs": unplanted,
		"planted_by_plot": planted_map,
		"opts": opts,
	}


static func _plan_herb_fit(gd: GameData, herb_id: String, home_place: Dictionary, opts: Dictionary) -> Dictionary:
	if opts.has("fit_growth_map") and opts["fit_growth_map"] is Dictionary:
		var fgm: Dictionary = opts["fit_growth_map"] as Dictionary
		if fgm.has(herb_id):
			var v: Variant = fgm[herb_id]
			if v is Dictionary:
				var vd: Dictionary = v as Dictionary
				var g_v: float = float(vd.get("growth", 1.0))
				var pl_v: bool = bool(vd.get("plantable", g_v > 0.0))
				return {"fit": float(vd.get("fit", g_v)), "growth": g_v, "plantable": pl_v and g_v > 0.0}
			var fg_num: float = float(v)
			return {"fit": fg_num, "growth": fg_num, "plantable": fg_num > 0.0}
	if opts.has("fit_growth"):
		var fg_all: float = float(opts["fit_growth"])
		return {"fit": fg_all, "growth": fg_all, "plantable": fg_all > 0.0}
	var hdef: Dictionary = gd.herb(herb_id)
	if hdef.is_empty():
		return {"fit": -1.0, "growth": 1.0, "plantable": true}
	var hf: Dictionary = HerbFit.fit(gd, hdef, home_place)
	var g_out: float = maxf(0.0, float(hf.get("growth", 1.0)))
	var pl_out: bool = bool(hf.get("plantable", true)) and g_out > 0.0
	return {"fit": float(hf.get("fit", -1.0)), "growth": g_out, "plantable": pl_out}


static func _recipe_main_ages(recipe: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for ing in recipe.get("ingredients", []):
		if Alchemy.is_herb_entry(ing):
			var hid: String = str(ing.herb)
			out[hid] = maxf(float(out.get(hid, 0.0)), float(ing.min_age))
	return out


static func _recipe_companion_targets(gd: GameData, recipe: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for ing in recipe.get("ingredients", []):
		if not Alchemy.is_herb_entry(ing):
			var el: String = str(ing.element)
			var val: float = float(ing.value)
			var basic: String = Alchemy.basic_herb(gd, el)
			var ages: Array = Alchemy.companion_ages(gd, el, val)
			out[el] = {"element": el, "value": val, "basic": basic, "ages": ages}
	return out


static func _default_target_age_for(gd: GameData, recipe: Dictionary, tpl: String, main_ages: Dictionary, comp_map: Dictionary) -> float:
	if main_ages.has(tpl):
		return float(main_ages[tpl])
	var hdef: Dictionary = gd.herb(tpl)
	if hdef.is_empty():
		return 1.0
	for el in comp_map.keys():
		var cinfo: Dictionary = comp_map[el]
		if str(cinfo.basic) == tpl and not (cinfo.ages as Array).is_empty():
			return float((cinfo.ages as Array)[0])
	return float(hdef.get("mature_years", 1.0))


## Counts how many complete recipes can be crafted from [param pool] (array of herb snapshots with age/elements/value).
## Reserves main herbs strictly first (never counted toward companions); reserves companion herbs single-element
## first, highest value first, each physical herb ID used at most once.
static func _count_craftable_from_pool(gd: GameData, recipe: Dictionary, pool: Array) -> int:
	var used: Dictionary = {}
	var ings: Array = Array(recipe.get("ingredients", []))
	var count: int = 0
	while count < 64:
		var step_used: Array = []
		var ok: bool = true
		for ing in ings:
			if not Alchemy.is_herb_entry(ing):
				continue
			var want_tpl: String = str(ing.herb)
			var min_a: float = float(ing.min_age)
			var qty: int = int(ing.qty)
			var cands: Array = []
			for h in pool:
				if used.has(h.id) or step_used.has(h.id):
					continue
				if str(h.template) == want_tpl and float(h.age) >= min_a - 1e-9:
					cands.append(h)
			cands.sort_custom(func(a, b):
				if not is_equal_approx(float(a.age), float(b.age)):
					return float(a.age) < float(b.age)
				return str(a.id) < str(b.id))
			if cands.size() < qty:
				ok = false
				break
			for i in qty:
				step_used.append(cands[i].id)
		if not ok:
			break
		for ing in ings:
			if Alchemy.is_herb_entry(ing):
				continue
			var el: String = str(ing.element)
			var need: float = float(ing.value)
			var cands: Array = []
			for h in pool:
				if used.has(h.id) or step_used.has(h.id):
					continue
				if is_main_herb_of(recipe, str(h.template)):
					continue
				if not (h.elements as Array).has(el):
					continue
				var v: float = float(h.get("value", Alchemy.value_at(gd, str(h.template), float(h.age))))
				if v <= 0.0:
					continue
				cands.append({"id": h.id, "el_count": int(h.el_count), "value": v})
			cands.sort_custom(func(a, b):
				if int(a.el_count) != int(b.el_count):
					return int(a.el_count) < int(b.el_count)
				if not is_equal_approx(float(a.value), float(b.value)):
					return float(a.value) > float(b.value)
				return str(a.id) < str(b.id))
			var acc: float = 0.0
			for cand in cands:
				step_used.append(cand.id)
				acc += float(cand.value)
				if acc >= need - 1e-9:
					break
			if acc < need - 1e-9:
				ok = false
				break
		if not ok:
			break
		for uid in step_used:
			used[uid] = true
		count += 1
	return count


## Computes live climate-adjusted plot work `C_{k,live}` strictly over `Used(k)` (F2 Steps 2-3).
## Returns `{c_k: float, unplantable: Array, warnings: Array}`.
static func _live_capacity_k(s: Object, ctx: Dictionary, k: int, p_count: int) -> Dictionary:
	var gd: GameData = ctx.gd
	var recipe: Dictionary = ctx.recipe
	var home_place: Dictionary = ctx.home_place
	var opts: Dictionary = ctx.opts
	var main_ages: Dictionary = _recipe_main_ages(recipe)
	var ings: Array = Array(recipe.get("ingredients", []))
	var unplantable: Array = []
	var warnings: Array = []

	# Snapshot initial loads L_0[p] and classify planted herbs on active plots 0..p_count-1.
	var plot_load: Array = []
	var plot_used: Array = []
	plot_load.resize(p_count)
	plot_used.resize(p_count)
	plot_load.fill(0.0)
	plot_used.fill(false)

	var planted_info: Dictionary = {}
	var planted_map: Dictionary = ctx.planted_by_plot
	var sg_credit: float = float(ctx.season_len) * float(ctx.h) if bool(ctx.get("spirit_garden", false)) and float(ctx.h) > 0.0 else 0.0
	for p in p_count:
		if not planted_map.has(p):
			continue
		var ph: Dictionary = planted_map[p]
		var tpl: String = str(ph.template)
		var hf: Dictionary = _plan_herb_fit(gd, tpl, home_place, opts)
		var fg: float = float(hf.growth)
		var is_main: bool = main_ages.has(tpl)
		var t_age: float = float(main_ages[tpl]) if is_main else float(ph.mature_years)
		var rem_age: float = maxf(0.0, t_age - float(ph.age))
		var rem_w: float = 0.0
		var stalled: bool = false
		if rem_age > 1e-9:
			if fg <= 0.0:
				rem_w = INF
				stalled = true
			else:
				rem_w = rem_age / fg
				if sg_credit > 0.0 and not bool(ph.get("spirit_garden_applied", false)):
					rem_w = maxf(0.0, rem_w - sg_credit)
		plot_load[p] = rem_w
		var ripe_age: float = maxf(float(ph.age), t_age)
		planted_info[p] = {
			"plot": p,
			"id": str(ph.id),
			"template": tpl,
			"age": float(ph.age),
			"target_age": t_age,
			"rem_work": rem_w,
			"stalled": stalled,
			"is_main": is_main,
			"elements": Array(ph.elements),
			"el_count": int(ph.el_count),
			"ripe_value": Alchemy.value_at(gd, tpl, ripe_age),
		}
		if stalled and is_main:
			warnings.append("Herb cannot grow here (plot %d: %s)" % [p, tpl])

	var reserved_unplanted: Dictionary = {}
	var credited_plots: Dictionary = {}
	var new_tasks: Array = []

	# 1. Satisfy all main-herb entries across k recipes.
	for ing in ings:
		if not Alchemy.is_herb_entry(ing):
			continue
		var want_tpl: String = str(ing.herb)
		var min_a: float = float(ing.min_age)
		var total_need: int = int(ing.qty) * k
		var got: int = 0
		# Priority 1: Held ripe unplanted herbs (0 work).
		var ripe_u: Array = []
		for uh in ctx.unplanted_herbs:
			if reserved_unplanted.has(uh.id) or str(uh.template) != want_tpl:
				continue
			if float(uh.age) >= min_a - 1e-9:
				ripe_u.append(uh)
		ripe_u.sort_custom(func(a, b): return float(a.age) < float(b.age) or (is_equal_approx(float(a.age), float(b.age)) and str(a.id) < str(b.id)))
		for uh in ripe_u:
			if got >= total_need:
				break
			reserved_unplanted[uh.id] = true
			got += 1
		# Priority 2: Currently planted non-stalled specimens on active plots.
		if got < total_need:
			var pl_cands: Array = []
			for p in planted_info.keys():
				var pi: Dictionary = planted_info[p]
				if credited_plots.has(p) or bool(pi.stalled) or str(pi.template) != want_tpl:
					continue
				pl_cands.append(pi)
			pl_cands.sort_custom(func(a, b): return float(a.rem_work) < float(b.rem_work) or (is_equal_approx(float(a.rem_work), float(b.rem_work)) and int(a.plot) < int(b.plot)))
			for pi in pl_cands:
				if got >= total_need:
					break
				var pidx: int = int(pi.plot)
				credited_plots[pidx] = true
				plot_used[pidx] = true
				got += 1
		# Priority 3: Held young unplanted herbs (priority transplants, oldest first).
		if got < total_need:
			var hf_m: Dictionary = _plan_herb_fit(gd, want_tpl, home_place, opts)
			var fg_m: float = float(hf_m.growth)
			var can_plant_m: bool = bool(hf_m.plantable) and fg_m > 0.0
			if not can_plant_m:
				if not unplantable.has(want_tpl):
					unplantable.append(want_tpl)
				return {"c_k": INF, "unplantable": unplantable, "warnings": warnings}
			var young_u: Array = []
			for uh in ctx.unplanted_herbs:
				if reserved_unplanted.has(uh.id) or str(uh.template) != want_tpl:
					continue
				if float(uh.age) < min_a - 1e-9:
					young_u.append(uh)
			young_u.sort_custom(func(a, b): return float(a.age) > float(b.age) or (is_equal_approx(float(a.age), float(b.age)) and str(a.id) < str(b.id)))
			for uh in young_u:
				if got >= total_need:
					break
				reserved_unplanted[uh.id] = true
				var w_y: float = maxf(0.0, min_a - float(uh.age)) / fg_m
				if sg_credit > 0.0 and not bool(uh.get("spirit_garden_applied", false)):
					w_y = maxf(0.0, w_y - sg_credit)
				new_tasks.append({"herb_id": want_tpl, "rem_work": w_y})
				got += 1
			# Priority 4: Fresh seeds for remaining shortfall.
			while got < total_need:
				var w_s: float = min_a / fg_m
				if sg_credit > 0.0:
					w_s = maxf(0.0, w_s - sg_credit)
				new_tasks.append({"herb_id": want_tpl, "rem_work": w_s})
				got += 1

	# 2. Satisfy companion element entries across k recipes without double-counting physical herbs.
	for _r_idx in k:
		for ing in ings:
			if Alchemy.is_herb_entry(ing):
				continue
			var el: String = str(ing.element)
			var need_val: float = float(ing.value)
			var acc: float = 0.0
			# Priority 1: Held unplanted non-main herbs (single-element first, highest value first).
			var u_cands: Array = []
			for uh in ctx.unplanted_herbs:
				if reserved_unplanted.has(uh.id) or is_main_herb_of(recipe, str(uh.template)):
					continue
				if not (uh.elements as Array).has(el):
					continue
				var val_u: float = Alchemy.value_at(gd, str(uh.template), float(uh.age))
				if val_u <= 0.0:
					continue
				u_cands.append({"id": uh.id, "el_count": int(uh.el_count), "value": val_u})
			u_cands.sort_custom(func(a, b):
				if int(a.el_count) != int(b.el_count):
					return int(a.el_count) < int(b.el_count)
				if not is_equal_approx(float(a.value), float(b.value)):
					return float(a.value) > float(b.value)
				return str(a.id) < str(b.id))
			for uc in u_cands:
				if acc >= need_val - 1e-9:
					break
				reserved_unplanted[uc.id] = true
				acc += float(uc.value)
			# Priority 2: Currently planted non-main non-stalled herbs on active plots.
			if acc < need_val - 1e-9:
				var p_cands: Array = []
				for p in planted_info.keys():
					var pi: Dictionary = planted_info[p]
					if credited_plots.has(p) or bool(pi.stalled) or bool(pi.is_main):
						continue
					if not (pi.elements as Array).has(el) or float(pi.ripe_value) <= 0.0:
						continue
					p_cands.append(pi)
				p_cands.sort_custom(func(a, b):
					if int(a.el_count) != int(b.el_count):
						return int(a.el_count) < int(b.el_count)
					if not is_equal_approx(float(a.rem_work), float(b.rem_work)):
						return float(a.rem_work) < float(b.rem_work)
					return float(a.ripe_value) > float(b.ripe_value))
				for pi in p_cands:
					if acc >= need_val - 1e-9:
						break
					var pidx: int = int(pi.plot)
					credited_plots[pidx] = true
					plot_used[pidx] = true
					acc += float(pi.ripe_value)
			# Priority 3: New companion tasks via Alchemy.companion_ages divided by fit_growth.
			if acc < need_val - 1e-9:
				var short_el: float = need_val - acc
				var basic_id: String = Alchemy.basic_herb(gd, el)
				if basic_id == "":
					return {"c_k": INF, "unplantable": unplantable, "warnings": warnings}
				var hf_c: Dictionary = _plan_herb_fit(gd, basic_id, home_place, opts)
				var fg_c: float = float(hf_c.growth)
				if not bool(hf_c.plantable) or fg_c <= 0.0:
					if not unplantable.has(basic_id):
						unplantable.append(basic_id)
					return {"c_k": INF, "unplantable": unplantable, "warnings": warnings}
				for ca in Alchemy.companion_ages(gd, el, short_el):
					var w_c: float = float(ca) / fg_c
					if sg_credit > 0.0:
						w_c = maxf(0.0, w_c - sg_credit)
					new_tasks.append({"herb_id": basic_id, "rem_work": w_c})

	# 3. LPT packing of new_tasks onto finite-load plots.
	if not new_tasks.is_empty():
		if p_count <= 0:
			return {"c_k": INF, "unplantable": unplantable, "warnings": warnings}
		new_tasks.sort_custom(func(a, b):
			if not is_equal_approx(float(a.rem_work), float(b.rem_work)):
				return float(a.rem_work) > float(b.rem_work)
			return str(a.herb_id) < str(b.herb_id))
		for tk in new_tasks:
			var best_p: int = -1
			var best_load: float = INF
			for p in p_count:
				var lp: float = float(plot_load[p])
				if lp < best_load:
					best_load = lp
					best_p = p
			if best_p < 0 or is_inf(best_load):
				return {"c_k": INF, "unplantable": unplantable, "warnings": warnings}
			plot_load[best_p] = float(plot_load[best_p]) + float(tk.rem_work)
			plot_used[best_p] = true

	# 4. C_{k,live} strictly over Used(k): untouched non-plan plots never inflate C_{k,live}!
	var c_k: float = 0.0
	for p in p_count:
		if bool(plot_used[p]):
			c_k = maxf(c_k, float(plot_load[p]))
	return {"c_k": c_k, "unplantable": unplantable, "warnings": warnings}


## Counts `B_remaining` and records `c_values` `[C_1, ..., C_{B_remaining + 1}]` for a given `p_count`.
static func _count_b_remaining(s: Object, ctx: Dictionary, p_count: int) -> Dictionary:
	var gd: GameData = ctx.gd
	var recipe: Dictionary = ctx.recipe
	var h: float = float(ctx.h)
	var age: float = float(ctx.age)
	var l_cap: float = float(ctx.l_cap)
	var season_len: float = float(ctx.season_len)
	var y_climb: float = float(ctx.y_climb_rem)
	var step_gap: float = float(ctx.step_gap)

	# Step 1: Count B_held recipes already craftable from held unplanted herbs (T_k = 0.0).
	var b_held_raw: int = _count_craftable_from_pool(gd, recipe, ctx.unplanted_herbs)
	var b_held_valid: int = 0
	var prev_held_attempt: float = 0.0
	for k in range(1, b_held_raw + 1):
		var a_k: float = (age + y_climb) if k == 1 else maxf(age, prev_held_attempt + step_gap)
		if a_k <= l_cap - season_len + 1e-9:
			b_held_valid = k
			prev_held_attempt = a_k
		else:
			break

	if h <= 0.0 or p_count <= 0:
		var c_held: Array = []
		for _i in b_held_valid:
			c_held.append(0.0)
		c_held.append(INF)
		return {
			"b_remaining": b_held_valid,
			"b_held": b_held_valid,
			"c_values": c_held,
			"unplantable": [],
			"warnings": ["No herb can ripen at current growth (h = 0)"] if h <= 0.0 else [],
		}

	var b_rem: int = 0
	var prev_attempt: float = 0.0
	var c_values: Array = []
	var unplantable: Array = []
	var warnings: Array = []
	for k in range(1, 65):
		var lk: Dictionary = _live_capacity_k(s, ctx, k, p_count)
		for u in lk.unplantable:
			if not unplantable.has(u):
				unplantable.append(u)
		for w in lk.warnings:
			if not warnings.has(w):
				warnings.append(w)
		var c_k: float = float(lk.c_k)
		c_values.append(c_k)
		if is_inf(c_k):
			break
		var t_k: float = c_k / h
		var attempt_age: float = (age + maxf(t_k, y_climb)) if k == 1 else maxf(age + t_k, prev_attempt + step_gap)
		if attempt_age <= l_cap - season_len + 1e-9:
			b_rem = k
			prev_attempt = attempt_age
		else:
			break
	return {
		"b_remaining": b_rem,
		"b_held": b_held_valid,
		"c_values": c_values,
		"unplantable": unplantable,
		"warnings": warnings,
	}


static func _solve_plant_plan(s: Object, ctx: Dictionary, herb_ground_fn: Callable = Callable()) -> Dictionary:
	var c: Character = ctx.c
	var gd: GameData = ctx.gd
	var recipe: Dictionary = ctx.recipe
	var n_plots: int = int(ctx.n_plots)
	var h: float = float(ctx.h)
	var p_brew: float = float(ctx.p_brew)
	var home_place: Dictionary = ctx.home_place
	var opts: Dictionary = ctx.opts

	var count_res: Dictionary = _count_b_remaining(s, ctx, n_plots)
	var b_rem: int = int(count_res.b_remaining)
	var b_held: int = int(count_res.b_held)
	var c_values: Array = count_res.c_values
	var warnings: Array = Array(count_res.warnings).duplicate()
	var unplantable: Array = Array(count_res.unplantable).duplicate()

	var t_1: float = INF
	if b_rem >= 1 and b_held >= 1:
		t_1 = 0.0
	elif not c_values.is_empty() and not is_inf(float(c_values[0])) and h > 0.0:
		t_1 = float(c_values[0]) / h
	var p_none: float = pow(1.0 - p_brew, float(b_rem))

	# Step 5: +1 plot delta preview (at h <= 0 -> B_held; at n_plots == 0 and h > 0 -> evaluated at 1 plot).
	var plus_one_b: int = b_rem
	if h > 0.0:
		plus_one_b = int(_count_b_remaining(s, ctx, n_plots + 1).b_remaining)
	var plus_one_delta: int = maxi(0, plus_one_b - b_rem)

	# Step 6: Exact unrolled refill-chain next herb_growth_pct step.
	var step6: Dictionary
	if h <= 0.0 or n_plots <= 0:
		step6 = {
			"ok": false,
			"next_growth_step_pct": INF,
			"raw_delta": INF,
			"h_need": INF,
			"reason": "zero_growth" if h <= 0.0 else "no_plots",
			"text": "No herb can ripen at current growth (h = 0)" if h <= 0.0 else "No active plots",
		}
	else:
		step6 = compute_next_growth_step(
			c_values,
			b_rem,
			float(ctx.w_avail),
			float(ctx.y_climb_rem),
			float(ctx.step_gap),
			float(ctx.h_wood),
			float(ctx.sigma_pos),
			float(ctx.sigma_neg),
			float(ctx.k_hgp)
		)

	# Step 4: Staggered multi-plot schedule & read-only recommended_steps with W2 gates.
	var sched: Dictionary = _build_staggered_schedule_and_steps(s, ctx, b_rem, c_values)
	for sw in Array(sched.warnings):
		if not warnings.has(sw):
			warnings.append(sw)
	for uh_id in unplantable:
		var ground: Dictionary = herb_ground_fn.call(s, str(uh_id)) if herb_ground_fn.is_valid() else {}
		var hname: String = str(gd.herb(str(uh_id)).get("name", uh_id))
		var msg: String = "%s cannot grow at home%s" % [hname, ("; gather at %s" % str(ground.get("name", ""))) if not ground.is_empty() else ""]
		if not warnings.has(msg):
			warnings.append(msg)

	var can_tend: bool = (c.location_id == c.home_id) or c.has_capability(14)
	var w2_blocked: bool = bool(sched.w2_blocked)
	var can_apply: bool = can_tend and (not w2_blocked)

	return {
		"recipe_id": str(recipe.get("id", "")),
		"recipe_name": str(recipe.get("name", "")),
		"b_remaining": b_rem,
		"b": b_rem,
		"b_held": b_held,
		"t_1": t_1,
		"years_first": t_1,
		"p_brew": p_brew,
		"p_none": p_none,
		"plus_one_plot_b": plus_one_b,
		"plus_one_plot_delta": plus_one_delta,
		"next_growth_step_pct": float(step6.next_growth_step_pct),
		"next_growth_step_raw": float(step6.raw_delta),
		"next_growth_h_need": float(step6.h_need),
		"next_growth_step_reason": str(step6.reason),
		"next_growth_step_text": str(step6.text),
		"zero_growth": h <= 0.0,
		"n_plots": n_plots,
		"h": h,
		"can_apply_now": can_apply,
		"can_tend_field_now": can_tend,
		"home_market_open": bool(sched.home_market_open),
		"home_market_reason": str(sched.home_market_reason),
		"w2_blocked": w2_blocked,
		"w2_block_reason": str(sched.w2_block_reason),
		"blocked_seed_steps": (sched.blocked_seed_steps as Array).duplicate(true),
		"seed_cost_lt": int(sched.seed_cost_lt),
		"recommended_steps": (sched.recommended_steps as Array).duplicate(true),
		"plot_queues": (sched.plot_queues as Array).duplicate(true),
		"schedule": (sched.schedule as Array).duplicate(true),
		"unplantable_herbs": unplantable.duplicate(),
		"warnings": warnings.duplicate(),
		"c_values": c_values.duplicate(),
	}


## Builds the staggered multi-plot rotation (`K-K-C / K-C-K / C-K-K`) and read-only `recommended_steps`
## enforcing W2 (`seed_rarity_by_realm` + open-home-market gates) before emitting any `plant_seed` step.
static func _build_staggered_schedule_and_steps(s: Object, ctx: Dictionary, b_rem: int, c_values: Array) -> Dictionary:
	var c: Character = ctx.c
	var gd: GameData = ctx.gd
	var recipe: Dictionary = ctx.recipe
	var n_plots: int = int(ctx.n_plots)
	var h: float = float(ctx.h)
	var home_place: Dictionary = ctx.home_place
	var opts: Dictionary = ctx.opts
	var main_ages: Dictionary = _recipe_main_ages(recipe)
	var ings: Array = Array(recipe.get("ingredients", []))

	var mkt_access: Dictionary = s.field.home_market_access(c, s.market)
	var home_market_open: bool = bool(mkt_access.get("ok", false))
	var home_market_reason: String = str(mkt_access.get("reason", ""))

	var plot_queues: Array = []
	var schedule: Array = []
	var plot_loads: Array = []
	for p in n_plots:
		plot_queues.append([])
		schedule.append([])
		plot_loads.append(0.0)

	var recommended_steps: Array = []
	var blocked_seed_steps: Array = []
	var warnings: Array = []
	var w2_blocked: bool = false
	var w2_block_reason: String = ""
	var seed_cost_lt: int = 0

	# Track live planted herbs on active plots 0..n_plots-1.
	var planted_map: Dictionary = ctx.planted_by_plot
	var plot_free_now: Array = []
	plot_free_now.resize(n_plots)
	plot_free_now.fill(true)
	var planted_info: Dictionary = {}
	for p in n_plots:
		if not planted_map.has(p):
			continue
		plot_free_now[p] = false
		var ph: Dictionary = planted_map[p]
		var tpl: String = str(ph.template)
		var hf: Dictionary = _plan_herb_fit(gd, tpl, home_place, opts)
		var fg: float = float(hf.growth)
		var is_main: bool = main_ages.has(tpl)
		var is_comp: bool = false
		if not is_main:
			for ing in ings:
				if not Alchemy.is_herb_entry(ing) and (ph.elements as Array).has(str(ing.element)):
					is_comp = true
					break
		var is_plan_herb: bool = is_main or is_comp
		var t_age: float = float(main_ages[tpl]) if is_main else float(ph.mature_years)
		var rem_age: float = maxf(0.0, t_age - float(ph.age))
		var is_ripe: bool = rem_age <= 1e-9
		var rem_w: float = 0.0 if is_ripe else (rem_age / fg if fg > 0.0 else INF)
		if not is_ripe and not is_inf(rem_w) and bool(ctx.get("spirit_garden", false)) and h > 0.0 and not bool(ph.get("spirit_garden_applied", false)):
			rem_w = maxf(0.0, rem_w - float(ctx.season_len) * h)
		plot_loads[p] = rem_w
		planted_info[p] = {
			"plot": p,
			"id": str(ph.id),
			"template": tpl,
			"age": float(ph.age),
			"target_age": t_age,
			"rem_work": rem_w,
			"is_ripe": is_ripe,
			"is_main": is_main,
			"is_plan": is_plan_herb,
			"elements": Array(ph.elements),
			"el_count": int(ph.el_count),
			"ripe_value": Alchemy.value_at(gd, tpl, maxf(float(ph.age), t_age)),
		}
		# Ripe plan herbs are harvested first so the plot opens for the next wave.
		if is_plan_herb and is_ripe:
			recommended_steps.append({
				"op": "harvest",
				"plot": p,
				"target_id": str(ph.id),
				"cost_lt": 0,
			})
			plot_free_now[p] = true
			plot_loads[p] = 0.0

	if h <= 0.0 or n_plots <= 0:
		return {
			"plot_queues": plot_queues,
			"schedule": schedule,
			"recommended_steps": recommended_steps,
			"blocked_seed_steps": blocked_seed_steps,
			"w2_blocked": false,
			"w2_block_reason": "",
			"home_market_open": home_market_open,
			"home_market_reason": home_market_reason,
			"seed_cost_lt": 0,
			"warnings": warnings,
		}

	# Pack recipe-by-recipe in staggered LPT order across waves 1..b_sched
	# (including wave B_remaining + 1 when finite so the full cycle e.g. K-K-C / K-C-K / C-K-K is shown,
	# while recommended_steps only acts on tasks within_lifespan == true).
	var b_sched: int = b_rem
	if b_rem >= 1 and c_values.size() > b_rem and not is_inf(float(c_values[b_rem])):
		b_sched = b_rem + 1

	var reserved_unplanted: Dictionary = {}
	var credited_plots: Dictionary = {}

	for r_idx in range(1, b_sched + 1):
		var within_life: bool = r_idx <= b_rem
		var wave_tasks: Array = []
		# Main herbs for recipe r_idx
		for ing in ings:
			if not Alchemy.is_herb_entry(ing):
				continue
			var want_tpl: String = str(ing.herb)
			var min_a: float = float(ing.min_age)
			var qty: int = int(ing.qty)
			var got: int = 0
			# Held ripe
			var ripe_u: Array = []
			for uh in ctx.unplanted_herbs:
				if reserved_unplanted.has(uh.id) or str(uh.template) != want_tpl:
					continue
				if float(uh.age) >= min_a - 1e-9:
					ripe_u.append(uh)
			ripe_u.sort_custom(func(a, b): return float(a.age) < float(b.age) or (is_equal_approx(float(a.age), float(b.age)) and str(a.id) < str(b.id)))
			for uh in ripe_u:
				if got >= qty:
					break
				reserved_unplanted[uh.id] = true
				got += 1
			# Planted
			if got < qty:
				var pl_c: Array = []
				for p in planted_info.keys():
					var pi: Dictionary = planted_info[p]
					if credited_plots.has(p) or is_inf(float(pi.rem_work)) or str(pi.template) != want_tpl:
						continue
					pl_c.append(pi)
				pl_c.sort_custom(func(a, b): return float(a.rem_work) < float(b.rem_work) or (is_equal_approx(float(a.rem_work), float(b.rem_work)) and int(a.plot) < int(b.plot)))
				for pi in pl_c:
					if got >= qty:
						break
					credited_plots[int(pi.plot)] = true
					got += 1
			# Young held transplants & fresh seeds
			if got < qty:
				var hf_m: Dictionary = _plan_herb_fit(gd, want_tpl, home_place, opts)
				var fg_m: float = float(hf_m.growth)
				if bool(hf_m.plantable) and fg_m > 0.0:
					var young_u: Array = []
					for uh in ctx.unplanted_herbs:
						if reserved_unplanted.has(uh.id) or str(uh.template) != want_tpl:
							continue
						if float(uh.age) < min_a - 1e-9:
							young_u.append(uh)
					young_u.sort_custom(func(a, b): return float(a.age) > float(b.age) or (is_equal_approx(float(a.age), float(b.age)) and str(a.id) < str(b.id)))
					for uh in young_u:
						if got >= qty:
							break
						reserved_unplanted[uh.id] = true
						wave_tasks.append({
							"op": "plant_item",
							"herb_id": want_tpl,
							"item_id": str(uh.id),
							"target_age": min_a,
							"rem_work": maxf(0.0, min_a - float(uh.age)) / fg_m,
							"recipe_index": r_idx,
							"within_lifespan": within_life,
						})
						got += 1
					while got < qty:
						wave_tasks.append({
							"op": "plant_seed",
							"herb_id": want_tpl,
							"item_id": "",
							"target_age": min_a,
							"rem_work": min_a / fg_m,
							"recipe_index": r_idx,
							"within_lifespan": within_life,
						})
						got += 1
		# Companion elements for recipe r_idx
		for ing in ings:
			if Alchemy.is_herb_entry(ing):
				continue
			var el: String = str(ing.element)
			var need_val: float = float(ing.value)
			var acc: float = 0.0
			var u_c: Array = []
			for uh in ctx.unplanted_herbs:
				if reserved_unplanted.has(uh.id) or is_main_herb_of(recipe, str(uh.template)):
					continue
				if not (uh.elements as Array).has(el):
					continue
				var v_u: float = Alchemy.value_at(gd, str(uh.template), float(uh.age))
				if v_u <= 0.0:
					continue
				u_c.append({"id": uh.id, "el_count": int(uh.el_count), "value": v_u})
			u_c.sort_custom(func(a, b):
				if int(a.el_count) != int(b.el_count):
					return int(a.el_count) < int(b.el_count)
				if not is_equal_approx(float(a.value), float(b.value)):
					return float(a.value) > float(b.value)
				return str(a.id) < str(b.id))
			for uc in u_c:
				if acc >= need_val - 1e-9:
					break
				reserved_unplanted[uc.id] = true
				acc += float(uc.value)
			if acc < need_val - 1e-9:
				var p_c: Array = []
				for p in planted_info.keys():
					var pi: Dictionary = planted_info[p]
					if credited_plots.has(p) or is_inf(float(pi.rem_work)) or bool(pi.is_main):
						continue
					if not (pi.elements as Array).has(el) or float(pi.ripe_value) <= 0.0:
						continue
					p_c.append(pi)
				p_c.sort_custom(func(a, b):
					if int(a.el_count) != int(b.el_count):
						return int(a.el_count) < int(b.el_count)
					return float(a.rem_work) < float(b.rem_work))
				for pi in p_c:
					if acc >= need_val - 1e-9:
						break
					credited_plots[int(pi.plot)] = true
					acc += float(pi.ripe_value)
			if acc < need_val - 1e-9:
				var basic_id: String = Alchemy.basic_herb(gd, el)
				if basic_id != "":
					var hf_c: Dictionary = _plan_herb_fit(gd, basic_id, home_place, opts)
					var fg_c: float = float(hf_c.growth)
					if bool(hf_c.plantable) and fg_c > 0.0:
						for ca in Alchemy.companion_ages(gd, el, need_val - acc):
							wave_tasks.append({
								"op": "plant_seed",
								"herb_id": basic_id,
								"item_id": "",
								"target_age": float(ca),
								"rem_work": float(ca) / fg_c,
								"recipe_index": r_idx,
								"within_lifespan": within_life,
							})

		# Assign wave_tasks (longest rem_work first) to lowest-load finite plots -> staggered rotation!
		wave_tasks.sort_custom(func(a, b):
			if not is_equal_approx(float(a.rem_work), float(b.rem_work)):
				return float(a.rem_work) > float(b.rem_work)
			return str(a.herb_id) < str(b.herb_id))
		for tk in wave_tasks:
			var best_p: int = -1
			var best_l: float = INF
			for p in n_plots:
				if float(plot_loads[p]) < best_l:
					best_l = float(plot_loads[p])
					best_p = p
			if best_p < 0 or is_inf(best_l):
				break
			plot_loads[best_p] = float(plot_loads[best_p]) + float(tk.rem_work)
			(plot_queues[best_p] as Array).append(str(tk.herb_id))
			(schedule[best_p] as Array).append({
				"herb": str(tk.herb_id),
				"op": str(tk.op),
				"item_id": str(tk.item_id),
				"target_age": float(tk.target_age),
				"rem_work": float(tk.rem_work),
				"finish_years": float(plot_loads[best_p]) / h,
				"recipe_index": int(tk.recipe_index),
				"within_lifespan": bool(tk.within_lifespan),
			})

	# Convert each free plot's first within_lifespan queued task into recommended_steps (with W2 checks!).
	for p in n_plots:
		if not bool(plot_free_now[p]):
			continue
		var p_sched: Array = schedule[p]
		if p_sched.is_empty():
			continue
		var first_t: Dictionary = p_sched[0]
		if not bool(first_t.get("within_lifespan", false)):
			continue
		var op: String = str(first_t.op)
		if op == "plant_item":
			recommended_steps.append({
				"op": "plant_item",
				"plot": p,
				"target_id": str(first_t.item_id),
				"herb_id": str(first_t.herb),
				"cost_lt": 0,
			})
		elif op == "plant_seed":
			var hid: String = str(first_t.herb)
			var hdef: Dictionary = gd.herb(hid)
			var price: int = int(hdef.get("seed_price", 0))
			var rarity_ok: bool = s.field.is_seed_allowed_at_realm(hid, c.realm_index)
			if not rarity_ok:
				w2_blocked = true
				if w2_block_reason == "":
					w2_block_reason = "seed_rarity_blocked"
				blocked_seed_steps.append({"plot": p, "herb_id": hid, "cost_lt": price, "reason": "seed_rarity_blocked"})
				var w_r: String = "%s seeds exceed this realm's rarity limit; transplant a found plant instead." % str(hdef.get("name", hid))
				if not warnings.has(w_r):
					warnings.append(w_r)
				continue
			if not home_market_open:
				w2_blocked = true
				if w2_block_reason == "":
					w2_block_reason = home_market_reason if home_market_reason != "" else "market_closed"
				blocked_seed_steps.append({"plot": p, "herb_id": hid, "cost_lt": price, "reason": w2_block_reason})
				var w_m: String = str(mkt_access.get("message", "Home market is closed for seed purchases."))
				if not warnings.has(w_m):
					warnings.append(w_m)
				continue
			recommended_steps.append({
				"op": "plant_seed",
				"plot": p,
				"target_id": hid,
				"cost_lt": price,
			})
			seed_cost_lt += price

	return {
		"plot_queues": plot_queues,
		"schedule": schedule,
		"recommended_steps": recommended_steps,
		"blocked_seed_steps": blocked_seed_steps,
		"w2_blocked": w2_blocked,
		"w2_block_reason": w2_block_reason,
		"home_market_open": home_market_open,
		"home_market_reason": home_market_reason,
		"seed_cost_lt": seed_cost_lt,
		"warnings": warnings,
	}


## [param rate], the rate now, moved to another stage of the realm by the root curve.
static func _rate_at_stage(c: Character, gd: GameData, rate: float, stage: int) -> float:
	var groups: Array = gd.realm(c.realm_index).stage_curve_groups
	var row: Dictionary = gd.attributes().element_count_curve.get(str(c.linh_can.n_eff(gd)), {})
	return rate * float(row.get(groups[clampi(stage, 0, groups.size() - 1)], 1.0)) / maxf(CultivationRules.curve_factor(c, gd), 0.01)


## Seasons until the bottleneck bar is full, stage by stage from the rate now.
static func _seasons_to_full_bar(c: Character, gd: GameData, rate: float) -> float:
	var held: float = c.tu_vi
	var seasons: float = 0.0
	for level in range(c.level, Ladder.band(gd, c.realm_index)[1]):
		seasons += maxf(Ladder.level_cost(gd, level) - held, 0.0) / _rate_at_stage(c, gd, rate, Ladder.stage_of_level(gd, level))
		held = 0.0
	return seasons + maxf(Ladder.bar_cost(gd, c.realm_index) - held, 0.0) / _rate_at_stage(c, gd, rate, Ladder.GREAT_PERFECTION)


## Whether [param herb_id] is a main herb of [param recipe] (Alchemy rule 11).
static func is_main_herb_of(recipe: Dictionary, herb_id: String) -> bool:
	for ing in recipe.get("ingredients", []):
		if Alchemy.is_herb_entry(ing) and str(ing.herb) == herb_id:
			return true
	return false


## The plant plan (Formulas D, GL-B04a): the herb the next free plot should grow. Recipes are filled in
## order, counting herbs held and growing with per-instance greedy reservation (main herbs reserved exclusively
## for main-herb entries; single-element companion herbs before multi-element herbs; each physical herb used
## at most once across all distinct element requirements), so plots rotate into the staggered layout.
## Returns a herb id, or "" when [param recipes] brews are covered.
static func next_plant(s: Object, recipe: Dictionary, recipes: int) -> String:
	if s == null or s.player == null or recipe.is_empty() or recipes <= 0:
		return ""
	var c: Character = s.player
	var gd: GameData = s.gd
	# Snapshot all player herbs (held + planted) with effective age and element list.
	var herbs: Array = []
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) != "herb":
			continue
		var tpl: String = str(it.get("template", ""))
		var t: Dictionary = gd.herb(tpl)
		var eff_age: float = float(it.get("age", 0.0))
		var is_planted: bool = int(it.get("plot", -1)) >= 0
		if is_planted:
			eff_age = maxf(eff_age, float(t.get("mature_years", 1.0)))
		var els: Array = ItemFactory.herb_elements(t)
		herbs.append({
			"id": str(it.get("id", "")),
			"template": tpl,
			"planted": is_planted,
			"eff_age": eff_age,
			"elements": els,
			"el_count": els.size(),
			"value": Alchemy.value_at(gd, tpl, eff_age),
		})
	var used_ids: Dictionary = {}
	var ings: Array = Array(recipe.get("ingredients", []))
	# Process recipes 0..recipes-1 in order; within each recipe reserve main herbs before companions.
	for k in recipes:
		for ing in ings:
			if not Alchemy.is_herb_entry(ing):
				continue
			var want_tpl: String = str(ing.herb)
			var qty: int = int(ing.qty)
			var cands: Array = []
			for h in herbs:
				if used_ids.has(h.id) or str(h.template) != want_tpl:
					continue
				cands.append(h)
			cands.sort_custom(func(a, b):
				if bool(a.planted) != bool(b.planted):
					return not bool(a.planted)
				if not is_equal_approx(float(a.eff_age), float(b.eff_age)):
					return float(a.eff_age) > float(b.eff_age)
				return str(a.id) < str(b.id))
			if cands.size() < qty:
				return want_tpl
			for i in qty:
				used_ids[cands[i].id] = true
		for ing in ings:
			if Alchemy.is_herb_entry(ing):
				continue
			var el: String = str(ing.element)
			var need: float = float(ing.value)
			var cands: Array = []
			for h in herbs:
				if used_ids.has(h.id):
					continue
				if is_main_herb_of(recipe, str(h.template)):
					continue
				if not (h.elements as Array).has(el):
					continue
				if float(h.value) <= 0.0:
					continue
				cands.append(h)
			# Greedy per-instance assignment: single-element (most-constrained) first, then highest value, then id.
			cands.sort_custom(func(a, b):
				if int(a.el_count) != int(b.el_count):
					return int(a.el_count) < int(b.el_count)
				if not is_equal_approx(float(a.value), float(b.value)):
					return float(a.value) > float(b.value)
				return str(a.id) < str(b.id))
			var acc: float = 0.0
			for h in cands:
				used_ids[h.id] = true
				acc += float(h.value)
				if acc >= need - 1e-9:
					break
			if acc < need - 1e-9:
				return Alchemy.basic_herb(gd, el)
	return ""


## The value of [param element] in the player's herbs that are not a main herb of [param recipe]: held herbs at their
## value now, planted herbs at their value when ripe (at least mature_years), by Item Database Formula B.
static func _element_value_owned(s: Object, recipe: Dictionary, element: String, exclude_ids: Dictionary = {}) -> float:
	var total: float = 0.0
	for it in s.db.items_of(s.player.id):
		if it.kind != "herb" or exclude_ids.has(str(it.id)) or is_main_herb_of(recipe, str(it.template)):
			continue
		var t: Dictionary = s.gd.herb(str(it.template))
		if not ItemFactory.herb_elements(t).has(element):
			continue
		var age: float = float(it.age)
		if int(it.get("plot", -1)) >= 0:
			age = maxf(age, float(t.get("mature_years", 1.0)))
		total += Alchemy.value_at(s.gd, str(it.template), age)
	return total


## C_k: the smallest herb-years per plot that fit [param k] recipes' herbs in [param plots] plots.
static func _pack_capacity(recipe: Dictionary, k: int, plots: int, gd: GameData = null) -> float:
	var ages: Array = []
	for ing in recipe.ingredients:
		if not Alchemy.is_herb_entry(ing):
			# an element value: the basic herb's cheaper plan (cycling mature herbs or one old herb), Alchemy rule 5
			if gd != null:
				for i in k:
					ages.append_array(Alchemy.companion_ages(gd, str(ing.element), float(ing.value)))
			continue
		for i in int(ing.qty) * k:
			ages.append(float(ing.min_age))
	ages.sort()
	ages.reverse()
	var loads: Array = []
	loads.resize(maxi(plots, 1))
	loads.fill(0.0)
	for a in ages:
		var best: int = 0
		for i in loads.size():
			if float(loads[i]) < float(loads[best]):
				best = i
		loads[best] = float(loads[best]) + float(a)
	return float(loads.max())



## The recipe whose effect carries [param tag], or {}.
static func recipe_for_tag(gd: GameData, tag: String) -> Dictionary:
	for r in gd.recipes():
		if str(r.effect.get("tag", "")) == tag:
			return (r as Dictionary).duplicate(true)
	return {}
