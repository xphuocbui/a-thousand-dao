extends RefCounted
## Season Focus Previews, 5-Tier Risk Bands & Contextual Onboarding Hints (ADR-0006, AC-GL-22..24).
##
## Extracted collaborator behind [Advisor]. Strictly pure-peek / read-only with zero `static var`
## caches and zero back-references to [Advisor] or [GameSession].

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")

const RISK_BANDS := ["none", "low", "medium", "high", "can_kill"]

## Canonical 8 Q3b contextual onboarding hints (guidance-layer.md Rule 10, Formula F7, AC-GL-24).
const ONBOARDING_HINTS := [
	{
		"id": "hint_tooltip_pin",
		"title_key": "hint.tooltip_pin.title",
		"body_key": "hint.tooltip_pin.body",
		"text": "Rest 1s or middle-click to pin a tooltip and follow underlined links (Q from keyboard).",
		"wiki_target": "wiki:tooltips",
		"context": "tooltip_open",
	},
	{
		"id": "hint_first_focus_turn",
		"title_key": "hint.first_focus_turn.title",
		"body_key": "hint.first_focus_turn.body",
		"text": "Pick a Season Focus in the bottom-right, do free actions around it, then press End Turn.",
		"wiki_target": "wiki:seasons",
		"context": "season_1_map",
	},
	{
		"id": "hint_first_bottleneck",
		"title_key": "hint.first_bottleneck.title",
		"body_key": "hint.first_bottleneck.body",
		"text": "Bottleneck reached: cultivation pauses until you break through (pill or bare attempt).",
		"wiki_target": "wiki:breakthroughs",
		"context": "at_bottleneck",
	},
	{
		"id": "hint_first_plant_brew",
		"title_key": "hint.first_plant_brew.title",
		"body_key": "hint.first_plant_brew.body",
		"text": "Spirit herbs age only while planted; use the Plant Plan to maximize brews before lifespan runs out.",
		"wiki_target": "wiki:herbs_alchemy",
		"context": "field_or_alchemy",
	},
	{
		"id": "hint_first_dao_do_point",
		"title_key": "hint.first_dao_do_point.title",
		"body_key": "hint.first_dao_do_point.body",
		"text": "Spend Đạo Đồ points on connected Dao marks; hover any node to preview its shortest path and stat gain.",
		"wiki_target": "wiki:dao_do",
		"context": "tree_points",
	},
	{
		"id": "hint_first_fight_formation",
		"title_key": "hint.first_fight_formation.title",
		"body_key": "hint.first_fight_formation.body",
		"text": "Set separate Formation Diagrams for Foreseen fights and sudden Ambushes; wards spend linh lực each hit.",
		"wiki_target": "wiki:combat_formations",
		"context": "fight_or_diagram",
	},
	{
		"id": "hint_first_market_auction",
		"title_key": "hint.first_market_auction.title",
		"body_key": "hint.first_market_auction.body",
		"text": "Stalls trade common goods; rare T2+ treasures move via NPC Barter, Pavilion, or quadrennial Auctions.",
		"wiki_target": "wiki:market_auctions",
		"context": "market_or_auction",
	},
	{
		"id": "hint_first_abode",
		"title_key": "hint.first_abode.title",
		"body_key": "hint.first_abode.body",
		"text": "Abode grade sets work slots and free levels; unpaid upkeep fades works and eventually lowers grade.",
		"wiki_target": "wiki:cave_abode",
		"context": "abode_open",
	},
]


# --- Focus Previews & 5-Tier Risk Bands (Rule 7, Formula F4, AC-GL-22, AC-GL-23) -------

## Formula F4 5-tier Focus Risk Band classification (`none / low / medium / high / can_kill`),
## combining `band_danger`, `band_encounter`, `O(1)` qualitative `#44` `band_fight_odds(E_qual)`,
## and `band_lethal`. Pass `e_qual < 0.0` when the focus has no known combat opponent. Pure read-only.
static func classify_focus_risk(
	danger: int,
	encounter_chance: float,
	e_qual: float = -1.0,
	lethal_chance: float = 0.0,
	cfg: Dictionary = {}
) -> Dictionary:
	var rb_cfg: Dictionary = Dictionary(cfg.get("risk_bands", {}))
	var cp_cfg: Dictionary = Dictionary(cfg.get("combat_preview", {}))
	var enc_low: float = float(rb_cfg.get("enc_low", 0.10))
	var enc_med: float = float(rb_cfg.get("enc_med", 0.30))
	var enc_high: float = float(rb_cfg.get("enc_high", 0.55))
	var kill_min: float = float(rb_cfg.get("can_kill_min_chance", 0.01))
	var cbands: Array = Array(cp_cfg.get("combat_bands", [0.15, 0.38, 0.62, 0.85]))
	var b0: float = float(cbands[0]) if cbands.size() > 0 else 0.15
	var b1: float = float(cbands[1]) if cbands.size() > 1 else 0.38
	var b2: float = float(cbands[2]) if cbands.size() > 2 else 0.62

	var b_danger: int = 0 if danger <= 0 else (1 if danger == 1 else (2 if danger == 2 else 3))
	var b_enc: int = 0 if encounter_chance < enc_low else (1 if encounter_chance < enc_med else (2 if encounter_chance < enc_high else 3))
	var b_fight: int = 0
	var fight_band_key: String = "none"
	if e_qual >= 0.0:
		if e_qual < b0:
			b_fight = 3
			fight_band_key = "deadly"
		elif e_qual < b1:
			b_fight = 2
			fight_band_key = "risky"
		elif e_qual < b2:
			b_fight = 1
			fight_band_key = "even"
		else:
			b_fight = 0
			fight_band_key = "overwhelming" if e_qual >= (float(cbands[3]) if cbands.size() > 3 else 0.85) else "favored"
	var b_lethal: int = 4 if lethal_chance >= kill_min - 1e-12 else 0
	var rank: int = maxi(maxi(b_danger, b_enc), maxi(b_fight, b_lethal))
	var reason_key: String = "risk.reason.none"
	if b_lethal == 4:
		reason_key = "risk.reason.lethal"
	elif rank > 0:
		if b_fight == rank:
			reason_key = "risk.reason.fight_odds"
		elif b_danger == rank:
			reason_key = "risk.reason.danger"
		else:
			reason_key = "risk.reason.encounter"
	return {
		"risk_band": RISK_BANDS[clampi(rank, 0, RISK_BANDS.size() - 1)],
		"risk_band_rank": rank,
		"danger": danger,
		"encounter_chance": encounter_chance,
		"fight_odds_band": fight_band_key,
		"fight_odds_e_qual": e_qual,
		"lethal_chance": lethal_chance,
		"band_danger": b_danger,
		"band_encounter": b_enc,
		"band_fight_odds": b_fight,
		"band_lethal": b_lethal,
		"band_reason_key": reason_key,
	}


## Deterministic, `_read_cache`-memoized, O(1) preview for one legal Season Focus
## Builds a shared read-only snapshot of session state for batch [method focus_preview] evaluation
## so `GameQuery.focus_previews()` builds [StatSheet] only once (< 1 ms uncached, 0 RNG draws).
## Builds a shared read-only snapshot of session state for batch focus preview evaluation.
static func build_focus_shared_ctx(s: Object, deps: Dictionary = {}) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file("session_advisor")
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var season_len: float = 1.0 / float(spy)
	var fshare: float = InteractionRules.focus_yield_share(s.season_time_used)
	var l_cap: float = maxf(0.0, CultivationRules.lifespan(c, gd, sh).total)
	var here: Dictionary = db.get_record("places", c.location_id)
	var here_danger: int = maxi(0, int(here.get("danger", 0)))
	var blk: Dictionary = s.pending_blocker()
	var blocked: bool = str(blk.get("kind", "none")) != "none"
	var at_bn: bool = CultivationRules.at_bottleneck(c, gd)
	var req_tv: float = CultivationRules.level_requirement(c, gd)
	var base_pulse: float = _focus_pulse_chance(s, here, sh, 0.0)
	var has_refine_mat: bool = false
	for it in db.items_of(c.id):
		if str(it.get("kind", "")) == "material":
			has_refine_mat = true
			break
	return {
		"c": c, "gd": gd, "db": db, "sh": sh, "cfg": cfg, "spy": spy,
		"season_len": season_len, "fshare": fshare, "l_cap": l_cap,
		"here": here, "here_danger": here_danger, "blk": blk, "blocked": blocked,
		"at_bn": at_bn, "req_tv": req_tv, "base_pulse": base_pulse,
		"has_refine_mat": has_refine_mat,
	}


## Deterministic, `_read_cache`-memoized, O(1) Focus Preview for any of the 10 legal Season Focuses
## (`Cultivate`, `Explore`, `Mission`, `Travel`, `ClosedDoor`, `Brew`, `Refine`, `Talisman`,
## `Breakthrough`, `RetreatUntilRipe`) scaled by `focus_yield_share` with 5-tier Risk Bands
## (guidance-layer.md Rule 7, Formula F4, AC-GL-22, AC-GL-23).
## Strictly read-only: 0 WorldDB writes, 0 session.rng draws, 0 trial fights, 0 secret-tile leaks.
static func focus_preview(s: Object, focus: String, params: Dictionary = {}, deps: Dictionary = {}) -> Dictionary:
	return focus_preview_impl(s, focus, params, {}, deps)


## Evaluates one Season Focus preview using optional pre-built [param shared] context and [param deps] callables.
static func focus_preview_impl(s: Object, focus: String, params: Dictionary, shared: Dictionary, deps: Dictionary = {}) -> Dictionary:
	var canonical: String = _canonical_focus_name(focus)
	if s == null or s.player == null or s.gd == null or s.db == null:
		return _empty_focus_preview(canonical, params, "focus.reason.no_game")
	var p_hash: String = focus_params_hash(params)
	var cache_key: String = "%d|focus:%s|%s" % [s.state_revision, canonical, p_hash]
	if s._read_cache.has(cache_key):
		return (s._read_cache[cache_key] as Dictionary).duplicate(true)

	var ctx: Dictionary = shared if not shared.is_empty() else build_focus_shared_ctx(s, deps)
	var c: Character = ctx.c
	var gd: GameData = ctx.gd
	var db: WorldDB = ctx.db
	var sh: StatSheet = ctx.sh
	var cfg: Dictionary = ctx.cfg
	var spy: int = int(ctx.spy)
	var season_len: float = float(ctx.season_len)
	var fshare: float = float(ctx.fshare)
	var l_cap: float = float(ctx.l_cap)
	var here: Dictionary = ctx.here
	var here_danger: int = int(ctx.here_danger)
	var blk: Dictionary = ctx.blk
	var blocked: bool = bool(ctx.blocked)
	var at_bn: bool = bool(ctx.at_bn)
	var req_tv: float = float(ctx.req_tv)

	# Optional O(1) qualitative #44 E_qual against known threat/mission/province opponent (0 trial fights).
	var e_qual_eff: float = _focus_known_enemy_e_qual(s, params, deps)
	var base_pulse: float = float(ctx.base_pulse)
	var can_ok: bool = not blocked
	var reason_key: String = ("focus.reason.blocked_" + str(blk.get("kind", "event"))) if blocked else ""
	var reason_params: Dictionary = {}
	var exp_gain: Dictionary = {}
	var seasons_n: int = 1
	var life_years: float = season_len
	var danger_eff: int = here_danger
	var enc_eff: float = base_pulse
	var p_death: float = 0.0
	var bn_after: bool = at_bn
	var cost := {"linh_thach": 0, "fuel": 0, "materials": []}

	match canonical:
		"Cultivate":
			var rate_raw: float = CultivationRules.rate_per_season(c, gd, db, sh, float(here.get("density", 1.0)), false, here.get("qi", {})).total
			var gain_v: float = 0.0 if at_bn else (rate_raw * fshare)
			exp_gain = {"kind": "range", "stat": "tu_vi", "min": gain_v, "max": gain_v, "scaled_by_share": true}
			bn_after = at_bn or (c.tu_vi + gain_v >= req_tv - 1e-9 and Ladder.stage_of_level(gd, c.level) == Ladder.GREAT_PERFECTION)
			if c.location_id == c.home_id:
				danger_eff = 0
		"Explore":
			if here.has("cycle"):
				var st_c: Dictionary = MapChange.realm_state(here, s.season_index(), str(db.get_record("world", "w_meta").get("seed", "")))
				if not bool(st_c.get("open", false)):
					can_ok = false
					reason_key = "focus.reason.realm_sealed"
					reason_params = {"next_open_in": int(st_c.get("next_open_in", 0))}
			var ec: Dictionary = gd.session().explore
			var bud: Dictionary = EventContext.budget(c, gd, sh)
			var loot_r: Array = Array(ec.get("loot_linh_thach_frac", [0.0, 0.1]))
			var l_min: int = int(roundf(float(loot_r[0]) * float(bud.linh_thach_max) * fshare))
			var l_max: int = int(roundf(float(loot_r[1]) * float(bud.linh_thach_max) * fshare))
			enc_eff = _focus_pulse_chance(s, here, sh, float(gd.event_templates().random_event_chance.get("explore_bonus", 0.0)))
			exp_gain = {"kind": "outcomes", "linh_thach_min": l_min, "linh_thach_max": l_max, "possible_outcomes": ["loot", "herb", "encounter"]}
		"Mission":
			if deps.has("can_work_here") and not bool((deps["can_work_here"] as Callable).call(s)):
				can_ok = false
				reason_key = "focus.reason.no_work_here"
			var mc: Dictionary = gd.session().mission
			var sect: Dictionary = db.get_record("sects", c.sect_id)
			var is_sect_hq: bool = not sect.is_empty() and str(sect.get("hq_place_id", "")) == c.location_id
			var base_inc: float = float(mc.sect_base_income) if is_sect_hq else float(mc.bounty_base_income)
			var mult_m: float = maxf(0.0, 1.0 + sh.total("mission_income_pct") / 100.0)
			var pay_est: int = int(roundf(base_inc * mult_m * fshare))
			exp_gain = {"kind": "outcomes", "linh_thach_min": pay_est, "linh_thach_max": pay_est, "sect_mission": is_sect_hq, "possible_outcomes": ["spirit_stones", "contribution" if is_sect_hq else "renown"]}
		"Travel":
			var dest_id: String = str(params.get("dest_id", params.get("place_id", "")))
			var how: String = str(params.get("how", "ground"))
			var dest_p: Dictionary = db.get_record("places", dest_id) if dest_id != "" else {}
			if dest_id == "" or dest_id == c.location_id:
				can_ok = false
				reason_key = "focus.reason.no_destination"
			elif deps.has("place_known_and_open") and not bool((deps["place_known_and_open"] as Callable).call(s, dest_p)):
				can_ok = false
				reason_key = "focus.reason.destination_unavailable"
			else:
				var route_s: float = _known_route_seasons(s, here, dest_p, sh, how, deps)
				if route_s < 0.0 or is_inf(route_s):
					can_ok = false
					reason_key = "focus.reason.unreachable"
				else:
					# hud.md:601-603: first season covers focus_yield_share of a season's distance; never refused.
					var eff_s: int = maxi(1, ceili(route_s - 1e-9)) if fshare >= 1.0 - 1e-9 else (1 + maxi(0, ceili(maxf(0.0, route_s - fshare) - 1e-9)))
					seasons_n = eff_s
					life_years = float(eff_s) * season_len
					danger_eff = maxi(here_danger, maxi(0, int(dest_p.get("danger", 0))))
					var hz_arr: Array = Array(gd.file(Travel.RULES_FILE).get("hazard_by_danger", [0.05, 0.12, 0.25, 0.45]))
					var hz_idx: int = clampi(danger_eff - 1, 0, maxi(0, hz_arr.size() - 1))
					var mode_f: float = float(gd.file(Travel.RULES_FILE).get("mode_factor", {}).get(how, 1.0))
					enc_eff = 0.0 if danger_eff <= 0 else clampf(1.0 - exp(-float(hz_arr[hz_idx]) * mode_f), 0.0, 1.0)
					if c.age + life_years >= l_cap - 1e-9 or l_cap <= 0.0:
						p_death = 1.0
					exp_gain = {
						"kind": "outcomes",
						"dest_id": dest_id,
						"dest_name": str(dest_p.get("name", dest_id)),
						"base_seasons": route_s,
						"first_season_distance_share": fshare,
						"possible_outcomes": ["arrive", "road_encounter"],
					}
		"ClosedDoor":
			var years_req: int = clampi(int(params.get("years", gd.file("session_advisor").menu.get("closed_door_years", 5))), 1, int(gd.session().closed_door.max_years))
			seasons_n = years_req * spy
			life_years = float(years_req)
			var cd_rate: float = CultivationRules.rate_per_season(c, gd, db, sh, float(here.get("density", 1.0)), true, here.get("qi", {})).total
			var total_gain: float = 0.0 if at_bn else (cd_rate * (fshare + float(maxi(0, seasons_n - 1))))
			exp_gain = {"kind": "range", "stat": "tu_vi", "min": total_gain, "max": total_gain, "years": years_req}
			bn_after = at_bn or (c.tu_vi + total_gain >= req_tv - 1e-9 and Ladder.stage_of_level(gd, c.level) == Ladder.GREAT_PERFECTION)
			danger_eff = 0 if c.location_id == c.home_id else here_danger
			enc_eff = 0.0 if c.location_id == c.home_id else base_pulse
			if c.age + life_years >= l_cap - 1e-9 or l_cap <= 0.0:
				p_death = 1.0
		"Brew":
			var rid: String = str(params.get("recipe_id", ""))
			var recipe: Dictionary = gd.recipe(rid) if rid != "" else {}
			if recipe.is_empty() and c.realm_index < gd.realms().size() - 1:
				recipe = _PlantPlan.recipe_for_tag(gd, str(gd.realm(c.realm_index + 1).entry_requirement.item_tag))
			if recipe.is_empty():
				can_ok = false
				reason_key = "focus.reason.no_recipe"
			else:
				var fuel_b: int = s.alchemy.fuel(recipe)
				cost["fuel"] = fuel_b
				var has_ing: bool = bool(s.alchemy.find_ingredients(c, recipe).ok)
				var lv_ok: bool = c.skill_level(Alchemy.SKILL) + 1 >= int(recipe.min_level)
				if not lv_ok:
					can_ok = false
					reason_key = "focus.reason.skill_too_low"
				elif not has_ing:
					can_ok = false
					reason_key = "focus.reason.missing_ingredients"
				elif c.linh_thach < fuel_b:
					can_ok = false
					reason_key = "focus.reason.insufficient_fuel"
				var succ_b: float = s.alchemy.success_chance(c, sh, recipe).total
				exp_gain = {"kind": "range", "recipe_id": str(recipe.id), "recipe_name": str(recipe.name), "success_pct": succ_b}
			danger_eff = 0
			enc_eff = 0.0
		"Refine":
			var base_id: String = str(params.get("base_id", ""))
			var r_tier: int = int(params.get("tier", c.realm_index))
			var chk_r: Dictionary = {"ok": false, "fuel": 0}
			if base_id != "":
				chk_r = s.refinery.check(c, base_id, r_tier)
			elif bool(ctx.get("has_refine_mat", true)):
				for bd in gd.artifacts_file().bases:
					var cand_r: Dictionary = s.refinery.check(c, str(bd.id), r_tier)
					if bool(cand_r.ok):
						base_id = str(bd.id)
						chk_r = cand_r
						break
			cost["fuel"] = int(chk_r.get("fuel", 0))
			if not bool(chk_r.get("ok", false)):
				can_ok = false
				reason_key = "focus.reason.cannot_refine"
			exp_gain = {"kind": "range", "base_id": base_id, "tier": r_tier, "success_pct": s.refinery.success_chance(c, sh, r_tier).total}
			danger_eff = 0
			enc_eff = 0.0
		"Talisman":
			if s.talismans == null or c.known_talisman_patterns.is_empty():
				can_ok = false
				reason_key = "focus.reason.no_talisman_pattern"
			else:
				var max_r_t: int = maxi(0, s.gd.realms().size() - 1)
				var t_tier: int = clampi(int(params.get("tier", c.realm_index)), 0, max_r_t)
				var ink_arr: Array = Array(s.talismans.config().get("base_ink_by_tier", [10, 30, 100, 300, 1000]))
				var ink_need: int = int(ink_arr[clampi(t_tier, 0, ink_arr.size() - 1)])
				cost["fuel"] = ink_need
				if c.linh_thach < ink_need:
					can_ok = false
					reason_key = "focus.reason.insufficient_ink"
				exp_gain = {"kind": "range", "tier": t_tier, "patterns": c.known_talisman_patterns.size()}
			danger_eff = 0
			enc_eff = 0.0
		"Breakthrough":
			var bt_odds: Dictionary = (deps["breakthrough_odds"] as Callable).call(s, params) if deps.has("breakthrough_odds") else {}
			var p_bt: float = float(bt_odds.get("chance", 0.0))
			var cond_met: bool = bool(Dictionary(bt_odds.get("condition", {})).get("met", false))
			var has_pill_bt: bool = not Dictionary(bt_odds.get("pill", {})).is_empty() and cond_met
			if not at_bn:
				can_ok = false
				reason_key = "focus.reason.not_at_bottleneck"
			elif not has_pill_bt and not CultivationRules.bare_attempt_left(c, gd):
				can_ok = false
				reason_key = "focus.reason.no_bare_attempts"
			# Formula F4 Breakthrough lethality: failure adds tam_ma FIRST; lethal iff tam_ma_after_fail >= 90.0.
			var btr: Dictionary = gd.breakthrough_rules()
			var safe_f: bool = sh.has_flag("safe_failure")
			var safe_m: float = maxf(0.0, float(ProgressionEdges.config(gd).get("player", {}).get("safe_failure_tam_ma_mult", 0.5))) if safe_f else 1.0
			var res_m: float = CharacterRules.resist_factor(gd, sh.total("tam_ma_resist_pct"))
			var tm_max: float = float(gd.attributes().derived.get("tam_ma_max", 100.0))
			var tm_after_fail: float = minf(tm_max, c.tam_ma + float(btr.failure_tam_ma_gain) * safe_m * res_m)
			var death_th: float = float(btr.backlash_death_tam_ma_threshold)
			if tm_after_fail >= death_th - 1e-9:
				var bl_base: float = clampf(tm_after_fail - sh.effective("dao_tam", c) / float(btr.tam_ma_backlash_divisor), 0.0, 100.0)
				var p_backlash: float = clampf(bl_base * maxf(0.0, 1.0 + sh.total("qi_deviation_pct") / 100.0), 0.0, 100.0) / 100.0
				p_death = (1.0 - p_bt) * p_backlash
			else:
				p_death = 0.0
			if TribulationRules.should_trigger(gd, c.realm_index, s.tribulation_enabled) and p_bt > 0.0:
				p_death = maxf(p_death, p_bt * 0.10)
			danger_eff = 0
			enc_eff = 0.0
			exp_gain = {
				"kind": "range",
				"chance": p_bt,
				"tam_ma_after_fail": tm_after_fail,
				"age_cost_years": float(bt_odds.get("age_cost_years", 0.0)),
			}
		"RetreatUntilRipe":
			var r_prev: Dictionary = s.preview_retreat_until_ripe(str(params.get("recipe_id", "")))
			can_ok = can_ok and bool(r_prev.get("ok", false))
			if not can_ok and reason_key == "":
				reason_key = "focus.reason." + str(r_prev.get("code", r_prev.get("reason", "unavailable")))
			seasons_n = maxi(1, int(r_prev.get("seasons", 1)))
			life_years = float(r_prev.get("lifespan_years", float(seasons_n) * season_len))
			danger_eff = 0
			enc_eff = 0.0
			if bool(r_prev.get("can_kill", false)) or c.age + life_years >= l_cap - 1e-9:
				p_death = 1.0
			exp_gain = {
				"kind": "outcomes",
				"recipe_id": str(r_prev.get("recipe_id", "")),
				"projected_seasons_total": int(r_prev.get("projected_seasons_total", seasons_n)),
				"possible_outcomes": ["herbs_ripe"],
			}
		_:
			can_ok = false
			reason_key = "focus.reason.unsupported"

	if c.age + life_years >= l_cap - 1e-9 or l_cap <= 0.0:
		p_death = maxf(p_death, 1.0)

	var risk: Dictionary = classify_focus_risk(danger_eff, enc_eff, e_qual_eff, p_death, cfg)
	var out := {
		"focus": canonical,
		"params": params.duplicate(true),
		"can_do": {"ok": can_ok, "reason_key": reason_key, "params": reason_params},
		"expected_gain": exp_gain,
		"seasons": seasons_n,
		"lifespan_years": life_years,
		"focus_yield_share": fshare,
		"risk_band": str(risk.risk_band),
		"risk_band_rank": int(risk.risk_band_rank),
		"risk_detail": {
			"danger": int(risk.danger),
			"encounter_chance": float(risk.encounter_chance),
			"fight_odds_band": str(risk.fight_odds_band),
			"fight_odds_e_qual": float(risk.fight_odds_e_qual),
			"lethal_chance": float(risk.lethal_chance),
			"band_reason_key": str(risk.band_reason_key),
		},
		"bottleneck_after": bn_after,
		"cost": cost,
	}
	s.cache_put(cache_key, out.duplicate(true))
	return out


static func _canonical_focus_name(focus: String) -> String:
	match focus.strip_edges().to_lower():
		"cultivate", "cul": return "Cultivate"
		"explore": return "Explore"
		"mission": return "Mission"
		"travel", "go": return "Travel"
		"closeddoor", "closed_door", "bequan": return "ClosedDoor"
		"brew", "craft": return "Brew"
		"refine": return "Refine"
		"talisman": return "Talisman"
		"breakthrough": return "Breakthrough"
		"retreatuntilripe", "retreat_until_ripe": return "RetreatUntilRipe"
	return focus


static func _empty_focus_preview(focus: String, params: Dictionary, reason_key: String) -> Dictionary:
	return {
		"focus": focus,
		"params": params.duplicate(true),
		"can_do": {"ok": false, "reason_key": reason_key, "params": {}},
		"expected_gain": {},
		"seasons": 0,
		"lifespan_years": 0.0,
		"focus_yield_share": 0.0,
		"risk_band": "none",
		"risk_band_rank": 0,
		"risk_detail": {
			"danger": 0, "encounter_chance": 0.0, "fight_odds_band": "none",
			"fight_odds_e_qual": -1.0, "lethal_chance": 0.0, "band_reason_key": "risk.reason.none",
		},
		"bottleneck_after": false,
		"cost": {"linh_thach": 0, "fuel": 0, "materials": []},
	}


## Deterministic parameter hash key for caching focus previews in [member GameSession._read_cache].
static func focus_params_hash(params: Dictionary) -> String:
	if params.is_empty():
		return "0"
	var keys: Array = params.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k in keys:
		parts.append("%s=%s" % [str(k), str(params[k])])
	return str(RngUtils.stable_hash("fp:" + "|".join(parts)))


static func _focus_pulse_chance(s: Object, place: Dictionary, sh: StatSheet, bonus: float) -> float:
	var cfg: Dictionary = s.gd.event_templates().random_event_chance
	var chance: float = float(cfg.base) + float(cfg.per_danger) * float(place.get("danger", 1)) + bonus
	var cd_left: int = maxi(0, ProgressionEdges.co_duyen_limit(s.gd, s.player.realm_index) - int(s.co_duyen_used.get(s.player.realm_index, 0))) if s.edge else 0
	if s.edge and CultivationRules.at_bottleneck(s.player, s.gd) and cd_left > 0:
		chance += float(ProgressionEdges.config(s.gd).player.co_duyen_bottleneck_event_bonus) * maxf(0.0, 1.0 + float(sh.total("co_duyen_pct")) / 100.0)
	return clampf(chance, 0.0, 1.0)


static func _focus_known_enemy_e_qual(s: Object, params: Dictionary, deps: Dictionary = {}) -> float:
	if params.has("e_qual"):
		return clampf(float(params["e_qual"]), 0.0, 1.0)
	if params.has("enemy_rating"):
		var rp: float = float((deps["peek_rating"] as Callable).call(s, s.player.to_dict())) if deps.has("peek_rating") else 0.0
		var dr: float = rp - float(params["enemy_rating"])
		return 1.0 / (1.0 + pow(10.0, clampf(-dr / 400.0, -30.0, 30.0)))
	var eid: String = str(params.get("enemy_id", ""))
	if eid != "" and s.db != null:
		var erec: Dictionary = s.db.peek_record("people", eid)
		if not erec.is_empty() and bool(erec.get("alive", true)):
			var qual: Dictionary = (deps["qualitative_combat_band"] as Callable).call(s, erec, FightRequest.Situation.FORESEEN) if deps.has("qualitative_combat_band") else {"e_qual": -1.0}
			return float(qual.e_qual)
	return -1.0


static func _known_route_seasons(s: Object, from_p: Dictionary, to_p: Dictionary, sh: StatSheet, how: String = "ground", deps: Dictionary = {}) -> float:
	var tg: TravelGrid = TravelGrid.of(s.gd)
	if tg != null and tg.errors.is_empty() and from_p.has("tile") and to_p.has("tile"):
		var a_tile := Vector2i(int(from_p.tile[0]), int(from_p.tile[1]))
		var b_tile := Vector2i(int(to_p.tile[0]), int(to_p.tile[1]))
		if a_tile == b_tile:
			return 1.0
		var f: float = Travel.speed_factor(s.gd, sh.total("travel_speed_pct"))
		var tr: Dictionary = tg.trip(a_tile, b_tile, how, f)
		if tr.is_empty():
			return -1.0
		return maxf(0.01, float(tr.seasons))
	# Off-continent fallback: knowledge-filtered road BFS hop count.
	var from_id: String = str(from_p.get("id", ""))
	var to_id: String = str(to_p.get("id", ""))
	var dist: Dictionary = {from_id: 0}
	var q: Array = [from_id]
	while not q.is_empty():
		var cur: String = str(q.pop_front())
		if cur == to_id:
			return float(maxi(1, int(dist[cur])))
		for l in s.db.get_record("places", cur).get("links", []):
			var nxt: String = str(l.to)
			if dist.has(nxt):
				continue
			if deps.has("place_known_and_open") and not bool((deps["place_known_and_open"] as Callable).call(s, s.db.get_record("places", nxt))):
				continue
			dist[nxt] = int(dist[cur]) + 1
			q.append(nxt)
	return -1.0


# --- Q3b Contextual Onboarding Hints (Rule 10, Formula F7, AC-GL-24) -------------------

## Returns deep-copied metadata for all 8 canonical Q3b contextual onboarding hints.
static func onboarding_hint_defs() -> Array:
	return ONBOARDING_HINTS.duplicate(true)


## Evaluates whether the first-use trigger for contextual hint [param hint_id] is active right now
## (guidance-layer.md Rule 10, AC-GL-24). Pure read-only (0 DB writes, 0 RNG draws, 0 UI imports).
static func onboarding_trigger_active(s: Object, hint_id: String, ui_context: Dictionary = {}, deps: Dictionary = {}) -> bool:
	var open_screen: String = str(ui_context.get("open_screen", ""))
	match hint_id:
		"hint_tooltip_pin":
			return bool(ui_context.get("tooltip_open", false))
		"hint_first_focus_turn":
			return s != null and s.player != null and bool(ui_context.get("on_map_screen", true)) and not bool(ui_context.get("focus_taken", false))
		"hint_first_bottleneck":
			return s != null and s.player != null and s.gd != null and CultivationRules.at_bottleneck(s.player, s.gd)
		"hint_first_plant_brew":
			return open_screen in ["field", "alchemy", "abode_field"] or bool(ui_context.get("field_or_alchemy_open", false))
		"hint_first_dao_do_point":
			return s != null and s.player != null and s.player.tree_points > 0
		"hint_first_fight_formation":
			if open_screen in ["formations", "diagram_editor", "fight_prep"] or bool(ui_context.get("foreseen_fight_open", false)):
				return true
			return _has_foreseen_pending_combat(s, deps)
		"hint_first_market_auction":
			if open_screen == "market" or bool(ui_context.get("market_open", false)):
				return true
			return _has_announced_or_open_auction(s)
		"hint_first_abode":
			return open_screen == "abode" or bool(ui_context.get("abode_open", false))
	return false


## Returns deep copies of all contextual onboarding hints whose first-use trigger is currently active.
static func active_onboarding_hints(s: Object, ui_context: Dictionary = {}, deps: Dictionary = {}) -> Array:
	var out: Array = []
	for h in ONBOARDING_HINTS:
		var hid: String = str(h.id)
		if onboarding_trigger_active(s, hid, ui_context, deps):
			out.append((h as Dictionary).duplicate(true))
	return out


static func _has_foreseen_pending_combat(s: Object, deps: Dictionary = {}) -> bool:
	if s == null or not s.has_pending_event():
		return false
	for raw_ch in Array(s.pending_event.get("choices", [])):
		if not (raw_ch is Dictionary):
			continue
		var chk: Dictionary = Dictionary((raw_ch as Dictionary).get("check", {}))
		if str(chk.get("type", "")) == "combat":
			var sit_str: String = str(chk.get("situation", s.pending_event.get("situation", "foreseen")))
			var parsed_sit: int = int((deps["parse_fight_situation"] as Callable).call(sit_str)) if deps.has("parse_fight_situation") else FightRequest.Situation.FORESEEN
			if parsed_sit == FightRequest.Situation.FORESEEN:
				return true
	return false


static func _has_announced_or_open_auction(s: Object) -> bool:
	if s == null or s.db == null or s.gd == null or s.db.count(_MarketAuctions.TABLE) == 0:
		return false
	var now_s: int = s.season_index()
	var ann_w: int = int(_MarketAuctions.config(s.gd).get("announce_seasons", 4))
	for raw_a in s.db.all(_MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var st: String = str((raw_a as Dictionary).get("status", ""))
		if st == "open":
			return true
		if st == "announced" and int((raw_a as Dictionary).get("fire_season", now_s)) - now_s <= ann_w:
			return true
	return false
