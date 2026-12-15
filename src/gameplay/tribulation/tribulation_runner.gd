class_name TribulationRunner
extends RefCounted
## Atomic, pure-function Heavenly Tribulation (Thiên Kiếp) wave runner.


## Compiles a boss record from tribulation_bosses.json into a [FighterProfile] at [param dest_realm]
static func compile_boss(
	boss_rec: Dictionary, dest_realm: int, m_eff: float, gd: GameData, errors: Array = []
) -> FighterProfile:
	var raw_build: Dictionary = boss_rec.get("build", {}) if boss_rec.get("build") is Dictionary else {}
	var d: Dictionary = raw_build.duplicate(true)
	var resist_map: Dictionary = {}
	if d.has("resist") and d.resist is Dictionary:
		for rk in d.resist:
			resist_map[str(rk)] = float(d.resist[rk])
		d.erase("resist")
	if boss_rec.get("resist") is Dictionary:
		for rk in boss_rec.resist:
			resist_map[str(rk)] = float(boss_rec.resist[rk])
	var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
	d["name"] = str(boss_rec.get("id", d.get("name", "boss")))
	d["realm"] = clampi(dest_realm, 0, max_r)
	d["n_body"] = float(d.get("n_body", 1.0)) * m_eff
	d["n_qi"] = float(d.get("n_qi", 1.0)) * m_eff
	var prof: FighterProfile = FighterCompiler.from_build_file(d, gd, [], errors)
	if prof == null:
		return null
	prof.boss = true
	prof.id = str(boss_rec.get("id", prof.id))
	for rk in resist_map:
		if rk in CombatConstants.DTYPES:
			prof.resist[StringName(rk)] = float(resist_map[rk])
		else:
			errors.append("boss %s: unknown resist dtype '%s'" % [prof.id, rk])
	return prof


## Runs a complete tribulation atomically and deterministically.
static func run(params: Dictionary, gd: GameData, fight_fn: Callable = Callable()) -> Dictionary:
	var rules: Dictionary = TribulationRules.config(gd).duplicate(true)
	var overrides: Dictionary = params.get("rules_override", {})
	for ok_key in overrides:
		rules[ok_key] = overrides[ok_key]
	var step: Dictionary = params.get("step", {})
	if step.is_empty() and str(params.get("step_id", "")) != "":
		step = TribulationRules.step_by_id(gd, str(params.step_id))
	var step_id: String = str(step.get("id", params.get("step_id", "")))
	var dest_realm: int = gd.realm_index(str(step.get("to_realm", "hoa_than")))
	if dest_realm < 0:
		var def_dest: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
		dest_realm = int(params.get("dest_realm", def_dest))
	var prep: Dictionary = (params.get("prep", {}) as Dictionary).duplicate(true)
	var raw_sanc: Variant = params.get(
		"sanctuary_prep_mult",
		params.get(
			"sanctuary_bonus_mult",
			prep.get("sanctuary_prep_mult", prep.get("sanctuary_bonus_mult", 1.0))
		)
	)
	var eff_rules: Dictionary = TribulationRules.effective_step_rules(
		gd, step, true, float(raw_sanc), overrides, params
	)
	var wave_count: int = int(eff_rules.wave_count)
	var pool_ramp: float = TribulationRules.step_pool_ramp(rules, step, overrides)
	var m_cap: float = float(rules.get("m_cap", 10.0))
	var rest_pulses: int = int(eff_rules.rest_pulses)
	var bonus_rest_pulses: int = int(eff_rules.bonus_rest_pulses)
	var sanctuary_prep_mult: float = float(eff_rules.sanctuary_prep_mult)
	var sanctuary_m_eff_floor: float = float(eff_rules.sanctuary_m_eff_floor)
	var step_buff_w: float = float(eff_rules.tempered_buff_w)
	var pool: Array = Array(params.get("pool", []))
	if pool.is_empty() and step_id != "":
		pool = TribulationRules.bosses_for_step(gd, step_id)
	if pool.size() < wave_count or wave_count < 1:
		return {"ok": false, "error": "boss pool size %d is below wave_count %d" % [pool.size(), wave_count]}
	var k_const: CombatConstants = CombatConstants.from_game_data(gd)
	var regen_base: float = float(params.get("regen_base", k_const.regen_base))
	var regen_k: float = float(params.get("regen_k", k_const.regen_k))
	var player_profile: FighterProfile = params.get("player_profile")
	# Do NOT mutate prep["sanctuary_prep_mult"] before setup_hash() so boss draws stay invariant (WA-P2-03).
	var setup_h: int = TribulationRules.setup_hash(player_profile, prep)
	var tk_id: int = TribulationRules.tribulation_id(
		int(params.get("world_seed", 0)),
		str(params.get("char_id", "")),
		step_id,
		int(params.get("abs_season", 0)),
		setup_h
	)
	var drawn: Array = TribulationRules.draw_waves_for_step(step, pool, wave_count, tk_id)
	if drawn.size() < wave_count:
		return {"ok": false, "error": "failed to draw %d bosses" % wave_count}
	var ground_tags: Array[StringName] = _build_ground_tags(Array(params.get("place_tags", [])))
	var vit_floor: float = float(gd.combat().get("duel", {}).get("injured_power_floor", 0.4))
	var start_v: float = clampf(float(params.get("start_vitality", 1.0)), 0.0, 1.0)
	var h_share: float = clampf(maxf(start_v, vit_floor), 0.0001, 1.0)
	var q_share: float = 1.0
	var log_enabled: bool = bool(params.get("log_enabled", true))
	var stock: Dictionary = {}
	var stock_src: Variant = prep.get("consumable_stock", prep.get("talismans", {}))
	if stock_src is Dictionary:
		for sk in stock_src:
			stock[str(sk)] = maxi(0, int(stock_src[sk]))
	var spent_stock: Dictionary = {}
	var world_seed: int = int(params.get("world_seed", 0))
	var fight_stock_cap: int = maxi(
		1, int(params.get("fight_stock_cap", prep.get("fight_stock_cap", Talismans.fight_stock_cap(null, gd))))
	)
	var run_remaining: Dictionary = {}
	var raw_rr: Variant = params.get("run_remaining", prep.get("run_remaining", {}))
	if raw_rr is Dictionary:
		for rk in raw_rr as Dictionary:
			run_remaining[str(rk)] = maxi(0, int((raw_rr as Dictionary)[rk]))
	var slotted_fired: Dictionary = {}
	if player_profile != null:
		for ai in player_profile.arts.size():
			var art: ArtDef = player_profile.arts[ai]
			if not art.is_talisman:
				continue
			var aid: String = str(art.id)
			var tpl: String = art.talisman_template if art.talisman_template != "" else aid
			if not run_remaining.has(aid):
				if stock.has(aid):
					run_remaining[aid] = maxi(0, int(stock[aid]))
				elif stock.has(tpl):
					run_remaining[aid] = maxi(0, int(stock[tpl]))
				else:
					run_remaining[aid] = maxi(0, art.talisman_stock)
			slotted_fired[aid] = {
				"slot": ai,
				"free_slot": art.talisman_free_slot,
				"art_id": aid,
				"template": tpl,
				"tier": art.talisman_tier,
				"fired": 0
			}
	var pb_uses_per_wave: int = (
		maxi(1, int(gd.file(Talismans.CONFIG_FILE).get("phu_bao", {}).get("uses_per_fight", 1)))
		if (gd != null and gd.registry != null and gd.registry.has_file(Talismans.CONFIG_FILE))
		else 1
	)
	var run_pb_charges: int = 0
	if params.has("run_pb_charges"):
		run_pb_charges = maxi(0, int(params["run_pb_charges"]))
	elif prep.has("run_pb_charges"):
		run_pb_charges = maxi(0, int(prep["run_pb_charges"]))
	elif player_profile != null and not player_profile.phu_bao.is_empty():
		run_pb_charges = maxi(
			0, int(player_profile.phu_bao.get("run_charges", player_profile.phu_bao.get("uses_per_fight", 0)))
		)
	var run_pb_charges_start: int = run_pb_charges
	var pb_armed: bool = false
	if prep.has("phu_bao_armed"):
		pb_armed = bool(prep["phu_bao_armed"])
	elif params.has("phu_bao_armed"):
		pb_armed = bool(params["phu_bao_armed"])
	elif player_profile != null and not player_profile.phu_bao.is_empty():
		pb_armed = bool(player_profile.phu_bao.get("armed", false))
	var total_pb_fired: int = 0
	var offense_prep: Dictionary = (
		(prep.get("offense_prep", {}) as Dictionary).duplicate(true) if prep.get("offense_prep") is Dictionary else {}
	)
	var defense_prep: Dictionary = (
		(prep.get("defense_prep", {}) as Dictionary).duplicate(true) if prep.get("defense_prep") is Dictionary else {}
	)
	var diagram_apply_fn: Callable = (
		params.get("diagram_apply_fn", Callable()) if params.get("diagram_apply_fn") is Callable else Callable()
	)
	var prepared_pill: Dictionary = {}
	if prep.get("pill") is Dictionary and not (prep.pill as Dictionary).is_empty():
		prepared_pill = (prep.pill as Dictionary).duplicate(true)
	elif player_profile != null and not player_profile.pill.is_empty():
		prepared_pill = player_profile.pill.duplicate(true)
	var carried_meters: Dictionary = {}
	if player_profile != null and not player_profile.meters.is_empty():
		for mid in player_profile.meters:
			var mdef: Variant = player_profile.meters[mid]
			if mdef is Dictionary:
				carried_meters[str(mid)] = clampf(float((mdef as Dictionary).get("start", 0.0)), 0.0, 1.0)
	var on_wave_start: Variant = params.get("on_wave_start", Callable())
	var wave_results: Array = []
	var notes: PackedStringArray = []
	if sanctuary_prep_mult > 1.0 + TribulationRules.EPS:
		notes.append(
			"Sanctuary / Array prep active (%.2fx): wave scaling attenuated and +%d rest pulses."
			% [sanctuary_prep_mult, bonus_rest_pulses]
		)
	var survived: bool = true
	var waves_cleared: int = 0
	var fatal_wave: int = 0
	var fatal_boss: Dictionary = {}
	var fail_reason: String = ""
	var service: CombatService = null if fight_fn.is_valid() else CombatService.new(k_const)
	for idx in drawn.size():
		var k_wave: int = idx + 1
		var boss_rec: Dictionary = drawn[idx]
		var boss_id: String = str(boss_rec.get("id", "boss_%d" % k_wave))
		var boss_name: String = str(boss_rec.get("name", boss_id))
		var boss_mult: float = float(boss_rec.get("boss_pool_mult", 1.0))
		var mult_info: Dictionary = TribulationRules.effective_pool_mult(boss_mult, pool_ramp, k_wave, m_cap)
		var m_eff: float = float(mult_info.m_eff)
		if sanctuary_prep_mult > 1.0 + TribulationRules.EPS:
			m_eff = maxf(sanctuary_m_eff_floor, m_eff / sanctuary_prep_mult)
		var m_capped: bool = bool(mult_info.capped)
		var wave_notes: PackedStringArray = []
		if m_capped:
			var cap_msg: String = (
				"Wave %d (%s): m_eff %.4f capped at m_cap %.4f" % [k_wave, boss_id, float(mult_info.raw), m_cap]
			)
			notes.append(cap_msg)
			wave_notes.append(cap_msg)
		var wave_header: String = (
			"Wave %d/%d — %s | Start HP %.1f%% · Qi %.1f%%"
			% [k_wave, wave_count, boss_name, h_share * 100.0, q_share * 100.0]
		)
		if on_wave_start is Callable and (on_wave_start as Callable).is_valid():
			(on_wave_start as Callable).call(k_wave, boss_rec, wave_header)
		var boss_profile: FighterProfile = _boss_profile_for_wave(
			boss_rec, dest_realm, m_eff, gd, fight_fn.is_valid(), wave_notes
		)
		if boss_profile == null:
			return {"ok": false, "error": "failed to compile boss '%s': %s" % [boss_id, "; ".join(wave_notes)]}
		var wave_player: FighterProfile = _wave_player_profile(
			player_profile,
			stock,
			run_remaining,
			fight_stock_cap,
			run_pb_charges,
			pb_armed,
			pb_uses_per_wave,
			prepared_pill,
			carried_meters,
			diagram_apply_fn,
			k_wave
		)
		var empty_nodes: Array[String] = _wave_empty_nodes(wave_player, pb_armed, run_pb_charges)
		var req := FightRequest.new()
		req.a = wave_player
		req.b = boss_profile
		req.situation = FightRequest.Situation.FORESEEN
		req.ground_tags = ground_tags.duplicate()
		req.no_heal = true
		req.start_health_share = h_share
		req.start_qi_share = q_share
		req.fight_seed = TribulationRules.wave_seed(tk_id, k_wave)
		req.log_enabled = log_enabled
		# wave_ctx exposes ONLY the current wave's boss (never later drawn bosses; AC-TK-18)
		var wave_ctx := {
			"wave": k_wave,
			"wave_count": wave_count,
			"boss": boss_rec,
			"m_eff": m_eff,
			"m_capped": m_capped,
			"header": wave_header,
			"stock": stock.duplicate(true),
			"run_remaining": run_remaining.duplicate(true),
			"run_pb_charges": run_pb_charges,
			"pb_armed": pb_armed,
			"fight_stock_cap": fight_stock_cap,
			"offense_prep": offense_prep.duplicate(true),
			"defense_prep": defense_prep.duplicate(true),
			"formation_empty_nodes": empty_nodes.duplicate(),
			"pill": prepared_pill.duplicate(true),
			"prep": prep.duplicate(true),
			"spent_out": {},
			"pb_spent_out": 0,
		}
		var res: FightResult
		if fight_fn.is_valid():
			if fight_fn.get_argument_count() == 1:
				res = fight_fn.call(req)
			else:
				res = fight_fn.call(req, wave_ctx)
		else:
			res = service.resolve(req)
			if res == null:
				return {"ok": false, "error": "combat error on wave %d: %s" % [k_wave, "; ".join(service.errors)]}
		_apply_wave_stock_spend(
			wave_player, res, wave_ctx.spent_out, stock, run_remaining, fight_stock_cap, spent_stock, slotted_fired
		)
		var raw_pb_used: int = maxi(0, int(wave_ctx.get("pb_spent_out", 0)))
		if raw_pb_used <= 0 and res != null:
			raw_pb_used = maxi(0, int(res.phu_bao_charges_used.get("A", 0)))
		var pb_used_k: int = mini(raw_pb_used, mini(run_pb_charges, pb_uses_per_wave)) if pb_armed else 0
		if pb_used_k > 0:
			run_pb_charges = maxi(0, run_pb_charges - pb_used_k)
			total_pb_fired += pb_used_k
		var wave_meters: Dictionary = {}
		if res != null and res.a_end != null and not res.a_end.meters.is_empty():
			for mid in res.a_end.meters:
				var mv: float = clampf(float(res.a_end.meters[mid]), 0.0, 1.0)
				carried_meters[str(mid)] = mv
				wave_meters[str(mid)] = mv
		var cleared: bool = (
			res != null and res.winner == FightResult.Winner.A and res.ending == FightResult.Ending.KNOCKOUT
		)
		var double_ko_win: bool = cleared and res.a_end != null and res.a_end.health <= 0.0
		var hp_max: float = res.a_end.health_max if (res != null and res.a_end != null) else 0.0
		var qi_max: float = res.a_end.linh_luc_base if (res != null and res.a_end != null) else 0.0
		var hp_end: float = 1.0 if double_ko_win else (res.a_end.health if (res != null and res.a_end != null) else 0.0)
		var qi_end: float = res.a_end.linh_luc if (res != null and res.a_end != null) else 0.0
		if res != null and not res.notes.is_empty():
			for n in res.notes:
				wave_notes.append(n)
		var wave_rec := {
			"wave": k_wave,
			"header": wave_header,
			"boss_id": boss_id,
			"boss_name": boss_name,
			"main_kind": str(boss_rec.get("main_kind", "")),
			"wave_domain": str(boss_rec.get("wave_domain", boss_rec.get("main_kind", ""))),
			"m_eff": m_eff,
			"m_capped": m_capped,
			"start_h": h_share,
			"start_q": q_share,
			"fight_seed": req.fight_seed,
			"winner": res.win_code() if res != null else "error",
			"ending": _ending_name(res),
			"seconds": res.seconds if res != null else 0.0,
			"health_end": hp_end,
			"health_max": hp_max,
			"qi_end": qi_end,
			"qi_max": qi_max,
			"deciding_layer": res.deciding_layer if res != null else -1,
			"log_rows": res.log_rows if res != null else [],
			"cleared": cleared,
			"double_ko_win": double_ko_win,
			"a_meters": wave_meters,
			"run_remaining_after": run_remaining.duplicate(true),
			"run_pb_charges_after": run_pb_charges,
			"pb_fired": pb_used_k,
			"formation_empty_nodes": empty_nodes,
			"notes": wave_notes,
		}
		wave_results.append(wave_rec)
		if not cleared:
			survived = false
			fatal_wave = k_wave
			fatal_boss = boss_rec.duplicate(true)
			fail_reason = _ending_name(res)
			break
		waves_cleared += 1
		if k_wave < wave_count:
			var regen_bonus: float = (
				player_profile.regen_bonus if player_profile != null else float(params.get("regen_bonus", 0.0))
			)
			var carry: Dictionary = TribulationRules.carry_over_shares(
				hp_end, hp_max, qi_end, qi_max, rest_pulses, regen_base, regen_k, regen_bonus, double_ko_win
			)
			h_share = clampf(float(carry.h_next), 0.000001, 1.0)
			q_share = float(carry.q_next)
	var reward_choices: Array = []
	var tempered_buff: Dictionary = {}
	if survived:
		reward_choices = _dedup_rewards(drawn)
		if step.get("tempered_buff") is Dictionary:
			tempered_buff = (step.tempered_buff as Dictionary).duplicate(true)
			if not tempered_buff.is_empty() and not tempered_buff.has("budget_w"):
				tempered_buff["budget_w"] = step_buff_w
	var slotted_usages: Array = slotted_fired.values()
	slotted_usages.sort_custom(
		func(u1, u2):
			var f1: bool = bool(u1.get("free_slot", false))
			var f2: bool = bool(u2.get("free_slot", false))
			if f1 != f2:
				return not f1 and f2
			return int(u1.get("slot", 0)) < int(u2.get("slot", 0))
	)
	return {
		"ok": true,
		"world_seed": world_seed,
		"tribulation_id": tk_id,
		"setup_hash": setup_h,
		"step_id": step_id,
		"step_name": str(step.get("name", "")),
		"tempered_buff_w": step_buff_w,
		"survived": survived,
		"final_ending": "survived" if survived else "failed",
		"fail_reason": fail_reason,
		"waves_cleared": waves_cleared,
		"wave_count": wave_count,
		"waves": wave_results,
		"fatal_wave": fatal_wave,
		"fatal_boss": fatal_boss,
		"remaining_stock": stock,
		"spent_stock": spent_stock,
		"run_remaining": run_remaining.duplicate(true),
		"run_pb_charges_start": run_pb_charges_start,
		"run_pb_charges": run_pb_charges,
		"phu_bao_charges_used": total_pb_fired,
		"phu_bao_armed": pb_armed,
		"slotted_talisman_usages": slotted_usages,
		"offense_prep": offense_prep,
		"defense_prep": defense_prep,
		"end_meters": carried_meters.duplicate(),
		"rest_pulses": rest_pulses,
		"bonus_rest_pulses": bonus_rest_pulses,
		"sanctuary_prep_mult": sanctuary_prep_mult,
		"tempered_buff": tempered_buff,
		"reward_choices": reward_choices,
		"notes": notes,
	}


## Public entrypoint for Wave B [code]GameSession.attempt_ascension()[/code]: executes the 4-wave Lv 110
## Ascension Tribulation ([i]Cửu Thiên Phi Thăng Kiếp[/i], [constant TribulationRules.ASCENSION_STEP_ID]).
## Honors [code]params.tribulation_enabled[/code] (falling back to [method TribulationRules.is_enabled]):
## when disabled, completes the Ascension Ritual cleanly without combat. Supports an optional Great Project
## Sanctuary / Array protective multiplier via [code]params.sanctuary_prep_mult[/code] (alias
## [code]sanctuary_bonus_mult[/code], >= 1.0).
static func run_ascension(params: Dictionary, gd: GameData, fight_fn: Callable = Callable()) -> Dictionary:
	var overrides: Dictionary = params.get("rules_override", {})
	var step: Dictionary = params.get("step", {})
	if step.is_empty():
		step = TribulationRules.ascension_step(gd)
	var enabled: bool = bool(params.get("tribulation_enabled", TribulationRules.is_enabled(gd)))
	var prep_raw: Dictionary = params.get("prep", {}) if params.get("prep") is Dictionary else {}
	var raw_sanc: Variant = params.get(
		"sanctuary_prep_mult",
		params.get(
			"sanctuary_bonus_mult",
			prep_raw.get("sanctuary_prep_mult", prep_raw.get("sanctuary_bonus_mult", 1.0))
		)
	)
	var eff: Dictionary = TribulationRules.effective_step_rules(gd, step, enabled, float(raw_sanc), overrides, params)
	if not enabled:
		return {
			"ok": true,
			"ascension": true,
			"tribulation_enabled": false,
			"ritual_bypassed": true,
			"world_seed": int(params.get("world_seed", 0)),
			"tribulation_id": 0,
			"setup_hash": 0,
			"step_id": str(step.get("id", TribulationRules.ASCENSION_STEP_ID)),
			"step_name": str(step.get("name", "Cửu Thiên Phi Thăng Kiếp")),
			"tempered_buff_w": float(eff.tempered_buff_w),
			"survived": true,
			"ascended": true,
			"final_ending": "ascended_ritual",
			"fail_reason": "",
			"waves_cleared": 0,
			"wave_count": int(eff.wave_count),
			"rest_pulses": int(eff.rest_pulses),
			"bonus_rest_pulses": int(eff.bonus_rest_pulses),
			"waves": [],
			"fatal_wave": 0,
			"fatal_boss": {},
			"remaining_stock": {},
			"spent_stock": {},
			"run_remaining": {},
			"run_pb_charges_start": 0,
			"run_pb_charges": 0,
			"phu_bao_charges_used": 0,
			"phu_bao_armed": false,
			"slotted_talisman_usages": [],
			"offense_prep": {},
			"defense_prep": {},
			"end_meters": {},
			"sanctuary_prep_mult": float(eff.sanctuary_prep_mult),
			"tempered_buff": Dictionary(eff.tempered_buff),
			"reward_choices": [],
			"notes": PackedStringArray([str(eff.disabled_note)]),
		}
	var run_params: Dictionary = params.duplicate(true)
	run_params["step"] = step
	run_params["step_id"] = str(step.get("id", TribulationRules.ASCENSION_STEP_ID))
	var res: Dictionary = run(run_params, gd, fight_fn)
	res["ascension"] = true
	res["tribulation_enabled"] = true
	res["ritual_bypassed"] = false
	res["ascended"] = bool(res.get("ok", false)) and bool(res.get("survived", false))
	if bool(res.get("ok", false)):
		res["final_ending"] = "ascended" if bool(res.ascended) else "failed"
	return res


## Post-run Heavenly Tribulation talisman & Phù Bảo settlement (talismans.md Rules 5a/5b/5d, AC-TL-15,
static func settle_talismans(
	db: WorldDB, c: Character, gd: GameData, sheet: StatSheet, tk_result: Dictionary, world_seed: int = -1
) -> Dictionary:
	var out := {
		"ok": true,
		"keep_seed": 0,
		"kept_count": 0,
		"consumed_count": 0,
		"deductions": [],
		"draw_order": [],
		"phu_bao_charges_used": 0,
		"phu_bao_charges_left": -1,
		"phu_bao_burned": false,
		"sync_events": [],
	}
	if db == null or c == null or gd == null or tk_result.is_empty():
		return out
	var eff_seed: int = world_seed if world_seed >= 0 else int(tk_result.get("world_seed", 0))
	var tk_id: int = int(tk_result.get("tribulation_id", 0))
	var keep_rng: RandomNumberGenerator = TribulationRules.talisman_keep_rng(eff_seed, tk_id)
	out["keep_seed"] = keep_rng.seed
	# W1: Commit spent Phù Bảo charges unconditionally (NEVER rolls p_keep); burns to ash at 0 before estate inheritance.
	var pb_used: int = maxi(0, int(tk_result.get("phu_bao_charges_used", 0)))
	out["phu_bao_charges_used"] = pb_used
	if pb_used > 0 and not c.slotted_phu_bao.is_empty():
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var pb_it: Dictionary = db.get_record("items", pb_id)
		if not pb_it.is_empty() and bool(pb_it.get("is_phu_bao", false)):
			var left: int = maxi(0, int(pb_it.get("charges", 0)) - pb_used)
			pb_it["charges"] = left
			out["phu_bao_charges_left"] = left
			if left <= 0:
				db.remove("items", pb_id)
				c.slotted_phu_bao = {}
				out["phu_bao_burned"] = true
	# Post-run p_keep rolls in strict order: (1) Offense Prep -> (2) Defense Prep -> (3) Slotted Combat ascending slot/firing index
	for pk in ["offense_prep", "defense_prep"]:
		var raw_p: Variant = tk_result.get(pk, null)
		if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
			var pd: Dictionary = raw_p as Dictionary
			var tpl_p: String = str(pd.get("template", pd.get("id", "")))
			var tier_p: int = int(pd.get("tier", 0))
			if tpl_p == "":
				continue
			var kept_p: bool = Talismans.roll_keep(sheet, gd, keep_rng)
			(out["draw_order"] as Array).append(
				{"source": pk, "template": tpl_p, "tier": tier_p, "index": 1, "kept": kept_p}
			)
			if kept_p:
				out["kept_count"] = int(out["kept_count"]) + 1
			else:
				var ded_p: int = Talismans.deduct_stacks(db, c.id, tpl_p, tier_p, 1)
				out["consumed_count"] = int(out["consumed_count"]) + ded_p
				(out["deductions"] as Array).append(
					{"source": pk, "template": tpl_p, "tier": tier_p, "deducted": ded_p}
				)
	var settled_keys: Dictionary = {}
	var usages: Array = Array(tk_result.get("slotted_talisman_usages", [])).duplicate()
	usages.sort_custom(
		func(u1, u2):
			var f1: bool = bool(u1.get("free_slot", false))
			var f2: bool = bool(u2.get("free_slot", false))
			if f1 != f2:
				return not f1 and f2
			return int(u1.get("slot", 0)) < int(u2.get("slot", 0))
	)
	for raw_u in usages:
		if not (raw_u is Dictionary):
			continue
		var u: Dictionary = raw_u as Dictionary
		var aid_u: String = str(u.get("art_id", ""))
		var tpl_u: String = str(u.get("template", ""))
		var tier_u: int = int(u.get("tier", -1))
		if aid_u != "":
			settled_keys[aid_u] = true
		if tpl_u != "":
			settled_keys[tpl_u] = true
		var fired_n: int = maxi(0, int(u.get("fired", 0)))
		if fired_n <= 0 or tpl_u == "":
			continue
		var unkept: int = 0
		for fi in fired_n:
			var kept_u: bool = Talismans.roll_keep(sheet, gd, keep_rng)
			(
				(out["draw_order"] as Array)
				. append(
					{
						"source": "slotted_combat",
						"slot": int(u.get("slot", 0)),
						"free_slot": bool(u.get("free_slot", false)),
						"template": tpl_u,
						"tier": tier_u,
						"index": fi + 1,
						"kept": kept_u,
					}
				)
			)
			if kept_u:
				out["kept_count"] = int(out["kept_count"]) + 1
			else:
				unkept += 1
		if unkept > 0:
			var ded_u: int = Talismans.deduct_stacks(db, c.id, tpl_u, tier_u, unkept)
			out["consumed_count"] = int(out["consumed_count"]) + ded_u
			(out["deductions"] as Array).append(
				{"source": "slotted_combat", "template": tpl_u, "tier": tier_u, "deducted": ded_u}
			)
	# Legacy unslotted spent_stock entries (e.g., stub tests reporting spent_out["hoa_cau"] without slotting)
	var legacy_spent: Dictionary = (
		tk_result.get("spent_stock", {}) if tk_result.get("spent_stock") is Dictionary else {}
	)
	var legacy_keys: Array = legacy_spent.keys()
	legacy_keys.sort()
	for raw_k in legacy_keys:
		var ks: String = str(raw_k)
		if settled_keys.has(ks):
			continue
		var cnt: int = maxi(0, int(legacy_spent[raw_k]))
		if cnt <= 0:
			continue
		var unkept_l: int = 0
		for fi in cnt:
			var kept_l: bool = Talismans.roll_keep(sheet, gd, keep_rng)
			(out["draw_order"] as Array).append(
				{"source": "legacy_stock", "template": ks, "tier": -1, "index": fi + 1, "kept": kept_l}
			)
			if kept_l:
				out["kept_count"] = int(out["kept_count"]) + 1
			else:
				unkept_l += 1
		if unkept_l > 0:
			var ded_l: int = Talismans.deduct_stacks(db, c.id, ks, -1, unkept_l)
			out["consumed_count"] = int(out["consumed_count"]) + ded_l
			(out["deductions"] as Array).append(
				{"source": "legacy_stock", "template": ks, "tier": -1, "deducted": ded_l}
			)
	var sync_r: Dictionary = Talismans.sync_slotted_loadout(db, c, [])
	out["sync_events"] = sync_r.get("events", [])
	return out


static func _build_ground_tags(place_tags: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for t in place_tags:
		var sn := StringName(str(t))
		if str(sn) != "" and not out.has(sn):
			out.append(sn)
	if not out.has(&"tribulation"):
		out.append(&"tribulation")
	return out


static func _boss_profile_for_wave(
	boss_rec: Dictionary, dest_realm: int, m_eff: float, gd: GameData, allow_stub: bool, notes: PackedStringArray
) -> FighterProfile:
	if boss_rec.get("build") is Dictionary and not (boss_rec.build as Dictionary).is_empty():
		var errs: Array = []
		var p: FighterProfile = compile_boss(boss_rec, dest_realm, m_eff, gd, errs)
		for e in errs:
			notes.append(str(e))
		return p
	if allow_stub:
		var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
		var p := FighterProfile.new()
		p.id = str(boss_rec.get("id", "boss"))
		p.realm = clampi(dest_realm, 0, max_r)
		p.boss = true
		p.n_body = m_eff
		p.n_qi = m_eff
		return p
	notes.append("boss %s has no build definition" % str(boss_rec.get("id", "")))
	return null


static func _wave_empty_nodes(profile: FighterProfile, pb_armed: bool, run_pb_charges: int) -> Array[String]:
	var out: Array[String] = []
	if profile == null:
		return out
	for a in profile.arts:
		if a.is_talisman and a.talisman_stock <= 0:
			out.append(str(a.id))
	if not profile.phu_bao.is_empty() and (not pb_armed or run_pb_charges <= 0):
		out.append("phu_bao")
	return out


static func _wave_player_profile(
	base: FighterProfile,
	stock: Dictionary,
	run_remaining: Dictionary,
	fight_stock_cap: int,
	run_pb_charges: int,
	pb_armed: bool,
	pb_uses_per_wave: int,
	prepared_pill: Dictionary,
	carried_meters: Dictionary = {},
	diagram_apply_fn: Callable = Callable(),
	wave_k: int = 1
) -> FighterProfile:
	if base == null:
		return null
	var needs_filter: bool = false
	var has_v2_tal: bool = false
	for a in base.arts:
		if a.is_talisman:
			has_v2_tal = true
		elif a.tags.has(&"talisman"):
			var aid: String = str(a.id)
			if stock.has(aid) and int(stock[aid]) <= 0:
				needs_filter = true
	var has_pb: bool = not base.phu_bao.is_empty()
	var needs_pill: bool = not prepared_pill.is_empty() and base.pill != prepared_pill
	var needs_meters: bool = false
	if not carried_meters.is_empty() and not base.meters.is_empty():
		for mid in carried_meters:
			if base.meters.has(mid) and base.meters[mid] is Dictionary:
				var base_start: float = float((base.meters[mid] as Dictionary).get("start", 0.0))
				if not is_equal_approx(base_start, float(carried_meters[mid])):
					needs_meters = true
					break
	if (
		not needs_filter
		and not has_v2_tal
		and not has_pb
		and not needs_pill
		and not needs_meters
		and not diagram_apply_fn.is_valid()
	):
		return base
	var clone := FighterProfile.new()
	for prop in base.get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			clone.set(prop.name, base.get(prop.name))
	var kept: Array[ArtDef] = []
	var index_map: Dictionary = {}
	for i in base.arts.size():
		var a: ArtDef = base.arts[i]
		var aid: String = str(a.id)
		if a.is_talisman:
			var a_copy: ArtDef = a.copy()
			var tpl: String = a_copy.talisman_template if a_copy.talisman_template != "" else aid
			var rem: int = (
				int(run_remaining[aid])
				if run_remaining.has(aid)
				else (int(stock[tpl]) if stock.has(tpl) else a_copy.talisman_stock)
			)
			a_copy.talisman_stock = mini(maxi(0, rem), fight_stock_cap)
			index_map[i] = kept.size()
			kept.append(a_copy)
		elif a.tags.has(&"talisman") and stock.has(aid) and int(stock[aid]) <= 0:
			continue
		else:
			index_map[i] = kept.size()
			kept.append(a.copy() if diagram_apply_fn.is_valid() else a)
	clone.arts = kept
	if has_pb:
		clone.phu_bao = base.phu_bao.duplicate(true)
		clone.phu_bao["armed"] = pb_armed
		var wave_pb_uses: int = mini(maxi(0, run_pb_charges), pb_uses_per_wave) if pb_armed else 0
		clone.phu_bao["uses_per_fight"] = wave_pb_uses
		clone.phu_bao["in_formation"] = false
		if run_pb_charges <= 0:
			clone.phu_bao["unarmed_reason"] = "Out of charges"
		elif not pb_armed:
			clone.phu_bao["unarmed_reason"] = "Safety Latch SAFE"
	if needs_pill:
		clone.pill = prepared_pill.duplicate(true)
	if needs_meters:
		var cloned_meters: Dictionary = base.meters.duplicate(true)
		for mid in carried_meters:
			if cloned_meters.has(mid) and cloned_meters[mid] is Dictionary:
				(cloned_meters[mid] as Dictionary)["start"] = clampf(float(carried_meters[mid]), 0.0, 1.0)
		clone.meters = cloned_meters
	if diagram_apply_fn.is_valid():
		clone.phu_bao_gate_conds = []
		if not clone.phu_bao.is_empty():
			clone.phu_bao["gate_conds"] = []
		if diagram_apply_fn.get_argument_count() >= 2:
			diagram_apply_fn.call(clone, wave_k)
		else:
			diagram_apply_fn.call(clone)
	elif not clone.feeds.is_empty():
		var pruned_feeds: Array = []
		for fd in clone.feeds:
			if fd is Array and (fd as Array).size() >= 2:
				var old_fi: int = int((fd as Array)[0])
				var old_ti: int = int((fd as Array)[1])
				if not index_map.has(old_fi) or not index_map.has(old_ti):
					continue
				var fi: int = int(index_map[old_fi])
				var ti: int = int(index_map[old_ti])
				var fi_empty: bool = (
					fi >= 0
					and fi < clone.arts.size()
					and clone.arts[fi].is_talisman
					and clone.arts[fi].talisman_stock <= 0
				)
				var ti_empty: bool = (
					ti >= 0
					and ti < clone.arts.size()
					and clone.arts[ti].is_talisman
					and clone.arts[ti].talisman_stock <= 0
				)
				if fi_empty or ti_empty:
					continue
				pruned_feeds.append([fi, ti])
			else:
				pruned_feeds.append(fd)
		clone.feeds = pruned_feeds
	return clone


static func _apply_wave_stock_spend(
	profile: FighterProfile,
	res: FightResult,
	spent_out: Dictionary,
	stock: Dictionary,
	run_remaining: Dictionary,
	fight_stock_cap: int,
	spent_total: Dictionary,
	slotted_fired: Dictionary
) -> void:
	var handled_aids: Dictionary = {}
	var handled_tpls: Dictionary = {}
	# Build art_id / template lookup for slotted v2 talismans
	var tpl_to_aid: Dictionary = {}
	for aid in slotted_fired:
		var rec: Dictionary = slotted_fired[aid]
		var tpl_s: String = str(rec.get("template", ""))
		if tpl_s != "":
			tpl_to_aid[tpl_s] = str(aid)
	# 1. Real Combat v2 talisman usages reported on FightResult.talisman_usages["A"]
	if res != null and res.talisman_usages.has("A"):
		for raw_u in Array(res.talisman_usages["A"]):
			if not (raw_u is Dictionary):
				continue
			var u: Dictionary = raw_u as Dictionary
			var aid: String = str(u.get("art_id", ""))
			var tpl: String = str(u.get("template", aid))
			var fired_n: int = maxi(0, int(u.get("fired", 0)))
			if fired_n <= 0:
				continue
			if aid != "":
				handled_aids[aid] = true
			if tpl != "":
				handled_tpls[tpl] = true
			var rem: int = int(run_remaining.get(aid, stock.get(tpl, fired_n)))
			var take: int = mini(fired_n, mini(maxi(0, rem), fight_stock_cap))
			if take <= 0:
				continue
			if run_remaining.has(aid):
				run_remaining[aid] = maxi(0, int(run_remaining[aid]) - take)
			if stock.has(tpl):
				stock[tpl] = maxi(0, int(stock[tpl]) - take)
			elif stock.has(aid):
				stock[aid] = maxi(0, int(stock[aid]) - take)
			if slotted_fired.has(aid):
				slotted_fired[aid]["fired"] = int(slotted_fired[aid]["fired"]) + take
			else:
				slotted_fired[aid] = {
					"slot": int(u.get("slot", 0)),
					"free_slot": bool(u.get("free_slot", false)),
					"art_id": aid,
					"template": tpl,
					"tier": int(u.get("tier", -1)),
					"fired": take
				}
			spent_total[tpl] = int(spent_total.get(tpl, 0)) + take
	# 2. Explicit spend reported by a stub/caller via wave_ctx.spent_out
	for tid in spent_out:
		var key: String = str(tid)
		var used: int = maxi(0, int(spent_out[tid]))
		if used <= 0:
			continue
		var mapped_aid: String = key if slotted_fired.has(key) else str(tpl_to_aid.get(key, ""))
		if mapped_aid != "" and not handled_aids.has(mapped_aid):
			var rem_m: int = int(run_remaining.get(mapped_aid, 0))
			var take_m: int = mini(used, mini(maxi(0, rem_m), fight_stock_cap))
			if take_m > 0:
				run_remaining[mapped_aid] = maxi(0, rem_m - take_m)
				slotted_fired[mapped_aid]["fired"] = int(slotted_fired[mapped_aid]["fired"]) + take_m
				var tpl_m: String = str(slotted_fired[mapped_aid].get("template", key))
				if stock.has(tpl_m):
					stock[tpl_m] = maxi(0, int(stock[tpl_m]) - take_m)
				elif stock.has(key):
					stock[key] = maxi(0, int(stock[key]) - take_m)
				spent_total[key] = int(spent_total.get(key, 0)) + take_m
				handled_aids[mapped_aid] = true
				handled_tpls[tpl_m] = true
			continue
		if handled_aids.has(key) or handled_tpls.has(key):
			continue
		if stock.has(key):
			used = mini(used, int(stock[key]))
			stock[key] = maxi(0, int(stock[key]) - used)
		if used > 0:
			spent_total[key] = int(spent_total.get(key, 0)) + used
	# 3. Legacy non-v2 talisman art firings via res.a_end.fired
	if profile == null or res == null or res.a_end == null:
		return
	for i in mini(profile.arts.size(), res.a_end.fired.size()):
		var art: ArtDef = profile.arts[i]
		if art.is_talisman:
			continue
		var aid: String = str(art.id)
		if art.tags.has(&"talisman") and stock.has(aid) and not spent_out.has(aid) and not handled_aids.has(aid):
			var fired_n: int = maxi(0, int(res.a_end.fired[i]))
			var take: int = mini(fired_n, int(stock[aid]))
			if take > 0:
				stock[aid] = maxi(0, int(stock[aid]) - take)
				spent_total[aid] = int(spent_total.get(aid, 0)) + take


static func _dedup_rewards(beaten_bosses: Array) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for b in beaten_bosses:
		if not (b is Dictionary) or not (b.get("reward") is Dictionary):
			continue
		var rew: Dictionary = b.reward
		if rew.is_empty():
			continue
		var key: String = str(rew.get("id", ""))
		if key == "":
			key = (
				"%s:%s:%d:%d"
				% [
					str(rew.get("kind", "")),
					str(rew.get("template", "")),
					int(rew.get("qty", 1)),
					int(rew.get("rarity", 1))
				]
			)
		if not seen.has(key):
			seen[key] = true
			var rew_copy: Dictionary = rew.duplicate(true)
			var bid: String = str(b.get("id", ""))
			if bid != "" and not rew_copy.has("boss_id"):
				rew_copy["boss_id"] = bid
			out.append(rew_copy)
	return out


static func _npc_tribulation_step(gd: GameData, current_realm: int, step_id_override: String = "") -> Dictionary:
	if gd == null:
		return {}
	if step_id_override != "":
		return TribulationRules.step_by_id(gd, step_id_override)
	var step: Dictionary = TribulationRules.step_for(gd, current_realm)
	if not step.is_empty():
		return step
	var max_r: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	if current_realm >= max_r:
		return TribulationRules.ascension_step(gd)
	return {}


## Pure read-only Heavenly Tribulation survival odds estimator for living NPC [param pid]
## (`ADR-0017` §2.3, `AC-OG-20`). Reads strictly via [method WorldDB.table_view] without mutating
## [param db] or consuming any RNG draws. When native combat and the step's boss pool are available,
## runs a deterministic read-only 7-trial micro-probe through [method FighterCompiler.compile] +
## [method run] / [method run_ascension] so predicted survival probability stays tightly calibrated
## to actual [method npc_run] outcomes; falls back to the factor heuristic otherwise.
## Returns `{ok, survival_chance, target_realm, current_realm, factors}`.
static func estimate_npc_odds(
	db: WorldDB, gd: GameData, pid: String, step_id_override: String = "", tree: DaoDoTree = null
) -> Dictionary:
	var clean_pid: String = pid.strip_edges()
	if db == null or gd == null or clean_pid == "":
		return {"ok": false, "reason": "invalid_args"}
	var ppl_view: Dictionary = db.table_view("people")
	var rec_v: Variant = ppl_view.get(clean_pid, null)
	if not (rec_v is Dictionary):
		return {"ok": false, "reason": "unknown_person", "person_id": clean_pid}
	var rec: Dictionary = rec_v as Dictionary
	if rec.is_empty():
		return {"ok": false, "reason": "unknown_person", "person_id": clean_pid}
	if not bool(rec.get("alive", false)):
		return {"ok": false, "reason": "dead_target", "person_id": clean_pid}
	if bool(rec.get("is_beast", false)):
		return {"ok": false, "reason": "beast_target", "person_id": clean_pid}
	if bool(rec.get("is_player", false)):
		return {"ok": false, "reason": "player_target", "person_id": clean_pid}

	var max_r: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	var current_realm: int = clampi(int(rec.get("realm_index", 0)), 0, max_r)
	var step: Dictionary = _npc_tribulation_step(gd, current_realm, step_id_override.strip_edges())
	if step.is_empty():
		return {
			"ok": false,
			"reason": "no_tribulation_step",
			"person_id": clean_pid,
			"current_realm": current_realm,
		}

	var is_ascension: bool = bool(step.get("is_ascension", false))
	var step_id: String = str(step.get("id", ""))
	var wave_count: int = maxi(1, int(step.get("wave_count", 3)))
	var to_realm_str: String = str(step.get("to_realm", ""))
	var target_realm: int = current_realm if is_ascension else gd.realm_index(to_realm_str)
	if target_realm < 0:
		target_realm = mini(max_r, current_realm + 1)

	var targets_d: Dictionary = step.get("targets", {}) if step.get("targets") is Dictionary else {}
	var base_chance: float = (
		0.35 if is_ascension else float(targets_d.get("p_t_base", 0.5))
	)

	var max_stage: int = maxi(0, gd.stage_count(current_realm) - 1)
	var cur_stage: int = clampi(int(rec.get("stage", 0)), 0, max_stage)
	var stage_frac: float = float(cur_stage) / float(maxi(1, max_stage)) if max_stage > 0 else 1.0
	var stage_factor: float = lerpf(-0.12, 0.08, stage_frac)

	var vit: float = clampf(float(rec.get("vitality", 1.0)), 0.0, 1.0)
	var vitality_factor: float = (vit - 1.0) * 0.45

	var tp: Dictionary = rec.get("thien_phu", {}) if rec.get("thien_phu") is Dictionary else {}
	var dao_tam: float = float(tp.get("dao_tam", 50.0))
	var thresholds: Dictionary = TribulationRules.step_dao_tam_thresholds(step)
	var dao_tam_factor: float = 0.0
	if dao_tam >= float(thresholds.safe):
		dao_tam_factor = 0.08
	elif dao_tam < float(thresholds.tam_ma_warn):
		dao_tam_factor = -0.22
	elif dao_tam < float(thresholds.danger):
		dao_tam_factor = -0.12

	var khi_van: float = clampf(float(tp.get("khi_van", 50.0)), 0.0, 100.0)
	var khi_van_factor: float = (khi_van - 50.0) * 0.002

	var ref_power: float = maxf(100.0, pow(4.0, float(current_realm)) * 60.0)
	var npc_power: float = float(rec.get("power", ref_power))
	var power_ratio: float = clampf((npc_power - ref_power) / maxf(ref_power, 1.0), -1.0, 2.0)
	var power_factor: float = clampf(power_ratio * 0.12, -0.18, 0.20)

	var survival_chance: float = clampf(
		base_chance + stage_factor + vitality_factor + dao_tam_factor + khi_van_factor + power_factor,
		0.05,
		0.98
	)

	var probe_used: bool = false
	var probe_trials: int = 0
	var probe_survived: int = 0
	if FightBackend.is_native_available():
		var pool: Array = TribulationRules.bosses_for_step(gd, step_id)
		if pool.size() >= wave_count:
			var c_copy := Character.from_dict(rec.duplicate(true))
			var sheet: StatSheet = StatSheet.build_combat(c_copy, gd, db, tree)
			var compile_errs: Array = []
			var npc_profile: FighterProfile = FighterCompiler.compile(c_copy, gd, db, sheet, [], compile_errs)
			if npc_profile != null:
				const PROBE_COUNT: int = 7
				for ti in range(PROBE_COUNT):
					var p_seed: int = int(
						RngUtils.stable_hash("trib_odds_probe:%s:%s:%d" % [clean_pid, step_id, ti])
					)
					var run_params := {
						"world_seed": p_seed,
						"char_id": clean_pid,
						"step": step,
						"step_id": step_id,
						"abs_season": ti * 13,
						"player_profile": npc_profile,
						"start_vitality": vit,
						"log_enabled": false,
					}
					var p_res: Dictionary = (
						run_ascension(run_params, gd) if is_ascension else run(run_params, gd)
					)
					if bool(p_res.get("ok", false)):
						probe_trials += 1
						if bool(p_res.get("survived", false)):
							probe_survived += 1
				if probe_trials > 0:
					probe_used = true
					survival_chance = clampf(float(probe_survived) / float(probe_trials), 0.01, 0.98)

	return {
		"ok": true,
		"person_id": clean_pid,
		"current_realm": current_realm,
		"target_realm": target_realm,
		"is_ascension": is_ascension,
		"step_id": step_id,
		"step_name": str(step.get("name", "")),
		"wave_count": wave_count,
		"survival_chance": survival_chance,
		"probe_used": probe_used,
		"probe_trials": probe_trials,
		"probe_survived": probe_survived,
		"factors": {
			"base_chance": base_chance,
			"stage_factor": stage_factor,
			"vitality_factor": vitality_factor,
			"dao_tam_factor": dao_tam_factor,
			"power_factor": power_factor,
			"khi_van_factor": khi_van_factor,
			"probe_used": probe_used,
			"probe_trials": probe_trials,
			"probe_survived": probe_survived,
		},
	}


## Headless Heavenly Tribulation runner for a living non-beast, non-player NPC (`ADR-0017` §2.3, `AC-OG-20`).
## Draws exclusively from the caller-supplied [param rng] (never `session.rng`), advances realm/stage via
## [method BuildGenerator.on_breakthrough] (when supplied in `opts.builds`) and emits `tribulation_breakthrough`
## on survival, or emits `tribulation_death` and returns `{ok: true, survived: false, fatal: true, ...}` on
## lethal failure so the caller (`GodModeOps`) settles death strictly once via `WorldTicker.npc_death()` + `TieTick.run()`.
static func npc_run(
	db: WorldDB,
	gd: GameData,
	pid: String,
	rng: RandomNumberGenerator,
	opts: Dictionary = {}
) -> Dictionary:
	var clean_pid: String = pid.strip_edges()
	if db == null or gd == null or clean_pid == "" or rng == null:
		return {"ok": false, "reason": "invalid_args"}
	var step_override: String = str(opts.get("step_id", "")).strip_edges()
	var tree_opt: DaoDoTree = opts.get("tree", null) as DaoDoTree if opts.get("tree") is DaoDoTree else null
	var odds: Dictionary = estimate_npc_odds(db, gd, clean_pid, step_override, tree_opt)
	if not bool(odds.get("ok", false)):
		return odds

	var rec: Dictionary = db.peek_record("people", clean_pid)
	var current_realm: int = int(odds.current_realm)
	var target_realm: int = int(odds.target_realm)
	var is_ascension: bool = bool(odds.is_ascension)
	var step_id: String = str(odds.step_id)
	var step_name: String = str(odds.step_name)
	var step: Dictionary = TribulationRules.step_by_id(gd, step_id)
	var wave_count: int = maxi(1, int(step.get("wave_count", odds.get("wave_count", 3))))
	var survival_chance: float = float(odds.survival_chance)

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var abs_season: int = int(opts.get("abs_season", Ties.now(db)))
	@warning_ignore("integer_division")
	var year: int = int(opts.get("year", int(abs_season / spy) if abs_season >= 0 else 1200))
	var season_i: int = int(opts.get("season", posmod(abs_season, spy) if abs_season >= 0 else 0))
	var cause_ref: String = str(opts.get("cause_ref", "")).strip_edges()
	var fight_fn: Callable = opts.get("fight_fn", Callable()) if opts.get("fight_fn") is Callable else Callable()
	var use_odds_roll: bool = bool(opts.get("use_odds_roll", false))

	var tk_seed: int = rng.randi()
	var survived: bool = false
	var waves_cleared: int = 0
	var fatal_wave: int = 0
	var fatal_boss: Dictionary = {}
	var fail_reason: String = ""
	var tk_id: int = tk_seed
	var resolution_mode: String = "odds_roll"

	var can_try_combat: bool = not use_odds_roll and (fight_fn.is_valid() or FightBackend.is_native_available())
	if can_try_combat:
		var pool: Array = TribulationRules.bosses_for_step(gd, step_id)
		if pool.size() >= wave_count:
			var c_copy := Character.from_dict(rec.duplicate(true))
			var tree: DaoDoTree = opts.get("tree", null) as DaoDoTree if opts.get("tree") is DaoDoTree else null
			var sheet: StatSheet = StatSheet.build_combat(c_copy, gd, db, tree)
			var compile_errs: Array = []
			var npc_profile: FighterProfile = FighterCompiler.compile(c_copy, gd, db, sheet, [], compile_errs)
			if npc_profile != null:
				var run_params := {
					"world_seed": tk_seed,
					"char_id": clean_pid,
					"step": step,
					"step_id": step_id,
					"abs_season": abs_season,
					"player_profile": npc_profile,
					"start_vitality": clampf(float(rec.get("vitality", 1.0)), 0.0, 1.0),
					"log_enabled": bool(opts.get("log_enabled", false)),
				}
				var run_res: Dictionary = (
					run_ascension(run_params, gd, fight_fn) if is_ascension else run(run_params, gd, fight_fn)
				)
				if bool(run_res.get("ok", false)):
					resolution_mode = "combat"
					survived = bool(run_res.get("survived", false))
					waves_cleared = int(run_res.get("waves_cleared", 0))
					fatal_wave = int(run_res.get("fatal_wave", 0))
					fatal_boss = (
						(run_res.get("fatal_boss") as Dictionary).duplicate(true)
						if run_res.get("fatal_boss") is Dictionary
						else {}
					)
					fail_reason = str(run_res.get("fail_reason", ""))
					tk_id = int(run_res.get("tribulation_id", tk_seed))

	if resolution_mode == "odds_roll":
		survived = rng.randf() < survival_chance
		if survived:
			waves_cleared = wave_count
		else:
			waves_cleared = rng.randi_range(0, maxi(0, wave_count - 1))
			fatal_wave = mini(wave_count, waves_cleared + 1)
			fail_reason = "knockout"

	var pname: String = str(rec.get("name", clean_pid))
	var loc_id: String = str(rec.get("location_id", ""))
	var cur_realm_name: String = gd.realm_label(current_realm, int(rec.get("stage", 0)))
	var target_realm_name: String = gd.realm_label(target_realm, 0)

	if survived:
		db.sync_purse(clean_pid)
		db.sync_age(clean_pid)
		var live_rec: Dictionary = db.get_record("people", clean_pid)
		var new_realm: int = current_realm
		if not is_ascension and target_realm > current_realm:
			new_realm = target_realm
			var new_lvl: int = Ladder.stage_first_level(gd, new_realm, 0)
			live_rec["realm_index"] = new_realm
			live_rec["stage"] = 0
			live_rec["level"] = new_lvl
			live_rec["level_peak"] = maxi(int(live_rec.get("level_peak", new_lvl)), new_lvl)
			db.put("people", live_rec)
			db.mark_hook_dirty(clean_pid)
			db.mark_s2_dirty(clean_pid)
			if opts.get("builds") is BuildGenerator:
				var seed_str: String = str(opts.get("seed_str", ""))
				if seed_str == "" and db.has_record("world", "w_meta"):
					seed_str = str(db.peek_record("world", "w_meta").get("seed", ""))
				(opts["builds"] as BuildGenerator).on_breakthrough(clean_pid, seed_str, abs_season, true)
		if new_realm >= 4 or is_ascension:
			db.set_person_flag_raw(clean_pid, "has_ledger_or_biography_milestone", true)
		var bt_ev_data := {
			"news": true,
			"newsworthy": true,
			"category": "cultivation",
			"person_id": clean_pid,
			"realm_index": new_realm,
			"from_realm_index": current_realm,
			"step_id": step_id,
			"tribulation_id": tk_id,
			"waves_cleared": waves_cleared,
			"wave_count": wave_count,
			"ascended": is_ascension,
			"text_key": "history.tribulation_ascension" if is_ascension else "history.tribulation_breakthrough",
			"text_params": {
				"person": pname,
				"realm": target_realm_name,
				"realm_index": new_realm,
				"step": step_name,
			},
		}
		if cause_ref != "":
			bt_ev_data["cause_ref"] = cause_ref
		var bt_txt: String = (
			"%s vượt qua %s, phi thăng đại đạo." % [pname, step_name]
			if is_ascension
			else "%s độ qua %s, đột phá cảnh giới %s." % [pname, step_name, target_realm_name]
		)
		var bt_eid: String = db.log_event(
			year,
			season_i,
			"tribulation_breakthrough",
			bt_txt,
			[clean_pid],
			[loc_id] if loc_id != "" else [],
			[],
			bt_ev_data
		)
		return {
			"ok": true,
			"person_id": clean_pid,
			"survived": true,
			"fatal": false,
			"ascended": is_ascension,
			"current_realm": current_realm,
			"target_realm": target_realm,
			"new_realm": new_realm,
			"step_id": step_id,
			"step_name": step_name,
			"tribulation_id": tk_id,
			"waves_cleared": waves_cleared,
			"wave_count": wave_count,
			"survival_chance": survival_chance,
			"resolution": resolution_mode,
			"event_id": bt_eid,
		}

	var defer_death_event: bool = bool(opts.get("defer_death_event", false))
	var death_event_params := {
		"a": clean_pid,
		"person": pname,
		"realm": cur_realm_name,
		"target_realm": target_realm_name,
		"step": step_name,
		"fatal_wave": fatal_wave,
		"realm_index": current_realm,
		"target_realm_index": target_realm,
		"step_id": step_id,
		"tribulation_id": tk_id,
		"waves_cleared": waves_cleared,
		"wave_count": wave_count,
		"fail_reason": fail_reason,
	}
	var death_eid: String = ""
	if not defer_death_event:
		var death_ev_data := {
			"news": true,
			"newsworthy": true,
			"category": "cultivation",
			"person_id": clean_pid,
			"realm_index": current_realm,
			"target_realm_index": target_realm,
			"step_id": step_id,
			"tribulation_id": tk_id,
			"waves_cleared": waves_cleared,
			"wave_count": wave_count,
			"fatal_wave": fatal_wave,
			"fail_reason": fail_reason,
			"text_id": "history.tribulation_death",
			"text_key": "history.tribulation_death",
			"text_params": {
				"person": pname,
				"realm": cur_realm_name,
				"target_realm": target_realm_name,
				"step": step_name,
				"fatal_wave": fatal_wave,
			},
		}
		if cause_ref != "":
			death_ev_data["cause_ref"] = cause_ref
		death_eid = db.log_event(
			year,
			season_i,
			"tribulation_death",
			"%s vẫn lạc dưới %s (kiếp thứ %d)." % [pname, step_name, fatal_wave],
			[clean_pid],
			[loc_id] if loc_id != "" else [],
			[],
			death_ev_data
		)
	return {
		"ok": true,
		"person_id": clean_pid,
		"survived": false,
		"fatal": true,
		"ascended": false,
		"current_realm": current_realm,
		"target_realm": target_realm,
		"new_realm": current_realm,
		"step_id": step_id,
		"step_name": step_name,
		"tribulation_id": tk_id,
		"waves_cleared": waves_cleared,
		"wave_count": wave_count,
		"fatal_wave": fatal_wave,
		"fatal_boss": fatal_boss,
		"fail_reason": fail_reason,
		"survival_chance": survival_chance,
		"resolution": resolution_mode,
		"event_id": death_eid,
		"death_event_params": death_event_params,
	}


static func _ending_name(res: FightResult) -> String:
	if res == null:
		return "error"
	if res.timed_out:
		return "time"
	match res.ending:
		FightResult.Ending.KNOCKOUT:
			return "knockout"
		FightResult.Ending.DRAW:
			return "draw"
		FightResult.Ending.FLIGHT:
			return "flight"
	return "draw"
