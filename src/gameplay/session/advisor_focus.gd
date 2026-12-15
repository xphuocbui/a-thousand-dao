extends RefCounted
## Season Focus Previews, 5-Tier Risk Bands & Contextual Onboarding Hints (ADR-0006, AC-GL-22..24).
##
## Extracted collaborator behind [Advisor]. Strictly pure-peek / read-only with zero `static var`
## caches and zero back-references to [Advisor] or [GameSession].

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _MultiRunner := preload("res://src/gameplay/session/session_multi_runner.gd")

const RISK_BANDS := ["none", "low", "medium", "high", "can_kill"]

## Canonical 8 Q3b contextual onboarding hints (guidance-layer.md Rule 10, Formula F7, AC-GL-24).
const ONBOARDING_HINTS := [
	{
		"id": "hint_tooltip_pin",
		"title_key": "hint.tooltip_pin.title",
		"body_key": "hint.tooltip_pin.body",
		"text": "Rest 1s or middle-click to pin a tooltip and follow underlined links (Q from keyboard).",
		"wiki_target": "wiki:tooltips",
		"context": "tooltip_open"
	},
	{
		"id": "hint_first_focus_turn",
		"title_key": "hint.first_focus_turn.title",
		"body_key": "hint.first_focus_turn.body",
		"text": "Pick a Season Focus in the bottom-right, do free actions around it, then press End Turn.",
		"wiki_target": "wiki:seasons",
		"context": "season_1_map"
	},
	{
		"id": "hint_first_bottleneck",
		"title_key": "hint.first_bottleneck.title",
		"body_key": "hint.first_bottleneck.body",
		"text": "Bottleneck reached: cultivation pauses until you break through (pill or bare attempt).",
		"wiki_target": "wiki:breakthroughs",
		"context": "at_bottleneck"
	},
	{
		"id": "hint_first_plant_brew",
		"title_key": "hint.first_plant_brew.title",
		"body_key": "hint.first_plant_brew.body",
		"text": "Spirit herbs age only while planted; use the Plant Plan to maximize brews before lifespan runs out.",
		"wiki_target": "wiki:herbs_alchemy",
		"context": "field_or_alchemy"
	},
	{
		"id": "hint_first_dao_do_point",
		"title_key": "hint.first_dao_do_point.title",
		"body_key": "hint.first_dao_do_point.body",
		"text":
		"Spend Đạo Đồ points on connected Dao marks; hover any node to preview its shortest path and stat gain.",
		"wiki_target": "wiki:dao_do",
		"context": "tree_points"
	},
	{
		"id": "hint_first_fight_formation",
		"title_key": "hint.first_fight_formation.title",
		"body_key": "hint.first_fight_formation.body",
		"text":
		"Set separate Formation Diagrams for Foreseen fights and sudden Ambushes; wards spend linh lực each hit.",
		"wiki_target": "wiki:combat_formations",
		"context": "fight_or_diagram"
	},
	{
		"id": "hint_first_market_auction",
		"title_key": "hint.first_market_auction.title",
		"body_key": "hint.first_market_auction.body",
		"text": "Stalls trade common goods; rare T2+ treasures move via NPC Barter, Pavilion, or quadrennial Auctions.",
		"wiki_target": "wiki:market_auctions",
		"context": "market_or_auction"
	},
	{
		"id": "hint_first_abode",
		"title_key": "hint.first_abode.title",
		"body_key": "hint.first_abode.body",
		"text": "Abode grade sets work slots and free levels; unpaid upkeep fades works and eventually lowers grade.",
		"wiki_target": "wiki:cave_abode",
		"context": "abode_open"
	},
]

## Extended 6 Wave A-C contextual onboarding hints (Gameplay Polish R2 `T2-07`, `P2-3`).
const WAVE_AC_ONBOARDING_HINTS := [
	{
		"id": "hint_war_room_scouting_guards",
		"title_key": "hint.war_room_scouting_guards.title",
		"body_key": "hint.war_room_scouting_guards.body",
		"text": "Use War Room scouting to inspect your foe's arts and configure Art Guards so finishers and heals fire only when needed.",
		"wiki_target": "wiki:combat_formations",
		"context": "war_room_open"
	},
	{
		"id": "hint_post_fight_autopsy",
		"title_key": "hint.post_fight_autopsy.title",
		"body_key": "hint.post_fight_autopsy.body",
		"text": "After any fight, open the Post-Fight Autopsy tab to inspect Qi dry-out timing, ward drain, fatigue, and missed arts.",
		"wiki_target": "wiki:combat_stances_wards",
		"context": "post_fight_autopsy"
	},
	{
		"id": "hint_strategic_map_lenses",
		"title_key": "hint.strategic_map_lenses.title",
		"body_key": "hint.strategic_map_lenses.body",
		"text": "Toggle Strategic Map Lenses to view sect diplomacy and active wars, regional Qi density vs danger, and trade links at a glance.",
		"wiki_target": "wiki:seasons",
		"context": "map_lenses"
	},
	{
		"id": "hint_seclusion_wake_toggles",
		"title_key": "hint.seclusion_wake_toggles.title",
		"body_key": "hint.seclusion_wake_toggles.body",
		"text": "Configure Seclusion Wake Toggles before long retreats so multi-season seclusion pauses automatically on auctions, heart demons, or low stones.",
		"wiki_target": "wiki:closed_door_stepper",
		"context": "seclusion_setup"
	},
	{
		"id": "hint_partial_season_time",
		"title_key": "hint.partial_season_time.title",
		"body_key": "hint.partial_season_time.body",
		"text": "Timed free actions spend part of the current season and scale your Season Focus yield proportionally—check remaining season time before ending your turn.",
		"wiki_target": "wiki:seasons",
		"context": "partial_season_used"
	},
	{
		"id": "hint_abode_herb_fit",
		"title_key": "hint.abode_herb_fit.title",
		"body_key": "hint.abode_herb_fit.body",
		"text": "Check soil element fit when planting in your Cave Abode: matching each herb's element to your land Qi dramatically speeds maturation for breakthrough brews.",
		"wiki_target": "wiki:herbs_alchemy",
		"context": "abode_herb_fit"
	},
]

# --- Focus Previews & 5-Tier Risk Bands (Rule 7, Formula F4, AC-GL-22, AC-GL-23) -------


## Formula F4 5-tier Focus Risk Band classification (`none / low / medium / high / can_kill`),
## combining `band_danger`, `band_encounter`, `O(1)` qualitative `#44` `band_fight_odds(E_qual)`,
## and `band_lethal`. Pass `e_qual < 0.0` when the focus has no known combat opponent. Pure read-only.
static func classify_focus_risk(
	danger: int, encounter_chance: float, e_qual: float = -1.0, lethal_chance: float = 0.0, cfg: Dictionary = {}
) -> Dictionary:
	var rb_cfg: Dictionary = Dictionary(cfg.get("risk_bands", {}))
	var cbands: Array = Array(Dictionary(cfg.get("combat_preview", {})).get("combat_bands", [0.15, 0.38, 0.62, 0.85]))
	var b0: float = float(cbands[0]) if cbands.size() > 0 else 0.15
	var b1: float = float(cbands[1]) if cbands.size() > 1 else 0.38
	var b2: float = float(cbands[2]) if cbands.size() > 2 else 0.62

	var b_danger: int = clampi(danger, 0, 3)
	var b_enc: int = (
		0
		if encounter_chance < float(rb_cfg.get("enc_low", 0.10))
		else (
			1
			if encounter_chance < float(rb_cfg.get("enc_med", 0.30))
			else (2 if encounter_chance < float(rb_cfg.get("enc_high", 0.55)) else 3)
		)
	)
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
			fight_band_key = (
				"overwhelming" if e_qual >= (float(cbands[3]) if cbands.size() > 3 else 0.85) else "favored"
			)
	var b_lethal: int = 4 if lethal_chance >= float(rb_cfg.get("can_kill_min_chance", 0.01)) - 1e-12 else 0
	var rank: int = maxi(maxi(b_danger, b_enc), maxi(b_fight, b_lethal))
	var reason_key: String = (
		"risk.reason.lethal"
		if b_lethal == 4
		else (
			"risk.reason.none"
			if rank == 0
			else (
				"risk.reason.fight_odds"
				if b_fight == rank
				else ("risk.reason.danger" if b_danger == rank else "risk.reason.encounter")
			)
		)
	)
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


## Builds a shared read-only snapshot of session state for batch [method focus_preview] evaluation
## so `GameQuery.focus_previews()` builds [StatSheet] only once (< 1 ms uncached, 0 RNG draws).
static func build_focus_shared_ctx(s: Object, _deps: Dictionary = {}) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	var here: Dictionary = db.get_record("places", c.location_id)
	var blk: Dictionary = s.pending_blocker()
	var has_refine_mat: bool = false
	for it in db.items_of(c.id):
		if str(it.get("kind", "")) == "material":
			has_refine_mat = true
			break
	return {
		"c": c,
		"gd": gd,
		"db": db,
		"sh": sh,
		"cfg": gd.file("session_advisor"),
		"spy": spy,
		"season_len": 1.0 / float(spy),
		"fshare": InteractionRules.focus_yield_share(s.season_time_used),
		"l_cap": maxf(0.0, CultivationRules.lifespan(c, gd, sh).total),
		"here": here,
		"here_danger": maxi(0, int(here.get("danger", 0))),
		"blk": blk,
		"blocked": str(blk.get("kind", "none")) != "none",
		"at_bn": CultivationRules.at_bottleneck(c, gd),
		"req_tv": CultivationRules.level_requirement(c, gd),
		"base_pulse": _focus_pulse_chance(s, here, sh, 0.0),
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
static func focus_preview_impl(
	s: Object, focus: String, params: Dictionary, shared: Dictionary, deps: Dictionary = {}
) -> Dictionary:
	var canonical: String = _canonical_focus_name(focus)
	if s == null or s.player == null or s.gd == null or s.db == null:
		return _empty_focus_preview(canonical, params, "focus.reason.no_game")
	var cache_key: String = "%d|focus:%s|%s" % [s.state_revision, canonical, focus_params_hash(params)]
	if s._read_cache.has(cache_key):
		return (s._read_cache[cache_key] as Dictionary).duplicate(true)

	var ctx: Dictionary = shared if not shared.is_empty() else build_focus_shared_ctx(s, deps)
	var c: Character = ctx.c
	var gd: GameData = ctx.gd
	var db: WorldDB = ctx.db
	var sh: StatSheet = ctx.sh
	var spy: int = int(ctx.spy)
	var season_len: float = float(ctx.season_len)
	var fshare: float = float(ctx.fshare)
	var l_cap: float = float(ctx.l_cap)
	var here: Dictionary = ctx.here
	var here_danger: int = int(ctx.here_danger)
	var at_bn: bool = bool(ctx.at_bn)
	var req_tv: float = float(ctx.req_tv)

	# Optional O(1) qualitative #44 E_qual against known threat/mission/province opponent (0 trial fights).
	var e_qual_eff: float = _focus_known_enemy_e_qual(s, params, deps)
	var base_pulse: float = float(ctx.base_pulse)
	var can_ok: bool = not bool(ctx.blocked)
	var reason_key: String = ("focus.reason.blocked_" + str(ctx.blk.get("kind", "event"))) if bool(ctx.blocked) else ""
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
			var gain_v: float = (
				0.0
				if at_bn
				else (
					(
						CultivationRules
						. rate_per_season(
							c,
							gd,
							db,
							sh,
							LandQi.effective_base_density(here),
							false,
							here.get("qi", {}),
							c.location_id,
							LandQi.divine_mult(here)
						)
						. total
					)
					* fshare
				)
			)
			exp_gain = {"kind": "range", "stat": "tu_vi", "min": gain_v, "max": gain_v, "scaled_by_share": true}
			bn_after = (
				at_bn
				or (c.tu_vi + gain_v >= req_tv - 1e-9 and Ladder.stage_of_level(gd, c.level) == Ladder.GREAT_PERFECTION)
			)
			if c.location_id == c.home_id:
				danger_eff = 0
		"Explore":
			if here.has("cycle"):
				var st_c: Dictionary = MapChange.realm_state(
					here, s.season_index(), str(db.get_record("world", "w_meta").get("seed", ""))
				)
				if not bool(st_c.get("open", false)):
					can_ok = false
					reason_key = "focus.reason.realm_sealed"
					reason_params = {"next_open_in": int(st_c.get("next_open_in", 0))}
			var bud_lt: float = float(EventContext.budget(c, gd, sh).linh_thach_max) * fshare
			var loot_r: Array = Array(gd.session().explore.get("loot_linh_thach_frac", [0.0, 0.1]))
			enc_eff = _focus_pulse_chance(
				s, here, sh, float(gd.event_templates().random_event_chance.get("explore_bonus", 0.0))
			)
			exp_gain = {
				"kind": "outcomes",
				"linh_thach_min": int(roundf(float(loot_r[0]) * bud_lt)),
				"linh_thach_max": int(roundf(float(loot_r[1]) * bud_lt)),
				"possible_outcomes": ["loot", "herb", "encounter"]
			}
		"Mission":
			if deps.has("can_work_here") and not bool((deps["can_work_here"] as Callable).call(s)):
				can_ok = false
				reason_key = "focus.reason.no_work_here"
			var mc: Dictionary = gd.session().mission
			var sect: Dictionary = db.get_record("sects", c.sect_id)
			var is_sect_hq: bool = not sect.is_empty() and str(sect.get("hq_place_id", "")) == c.location_id
			var base_inc: float = float(mc.sect_base_income) if is_sect_hq else float(mc.bounty_base_income)
			var realm_id: String = str(gd.realm(c.realm_index).get("id", ""))
			var realm_scale: float = float(Dictionary(mc.get("income_realm_scale", {})).get(realm_id, 1.0))
			var income_mult: float = maxf(0.0, CharacterRules.mission_income(c, gd, sh).total)
			var pay_est: int = int(roundf(base_inc * realm_scale * income_mult * fshare))
			var pay_info: Dictionary = _mission_payment_confidence(db, c, sect, is_sect_hq, pay_est)
			exp_gain = {
				"kind": "outcomes",
				"linh_thach_min": int(pay_info.min_pay),
				"linh_thach_max": pay_est,
				"quoted_pay": pay_est,
				"realm_scale": realm_scale,
				"mission_income_mult": income_mult,
				"payment_confidence": str(pay_info.confidence),
				"client_balance": float(pay_info.client_balance),
				"sect_mission": is_sect_hq,
				"possible_outcomes": ["spirit_stones", "contribution" if is_sect_hq else "renown"]
			}
		"Travel":
			var dest_id: String = str(params.get("dest_id", params.get("place_id", "")))
			var how: String = str(params.get("how", "ground"))
			var dest_p: Dictionary = db.get_record("places", dest_id) if dest_id != "" else {}
			if dest_id == "" or dest_id == c.location_id:
				can_ok = false
				reason_key = "focus.reason.no_destination"
			elif (
				deps.has("place_known_and_open")
				and not bool((deps["place_known_and_open"] as Callable).call(s, dest_p))
			):
				can_ok = false
				reason_key = "focus.reason.destination_unavailable"
			else:
				var tr_opts: Dictionary = {"current_abs_season": s.season_index()}
				for tk in ["safe_roads", "use_suc_dia", "use_an_than", "what_if", "steps"]:
					if params.has(tk):
						tr_opts[tk] = params[tk]
				var est: Dictionary = Travel.estimate_journey_risk(
					db, c, c.location_id, dest_id, how, tr_opts, gd, sh, s.knowledge, s.season_time_used
				)
				if not bool(est.get("ok", false)):
					can_ok = false
					reason_key = "focus.reason.unreachable"
				else:
					var route_s: float = float(est.get("seasons", 0.0))
					var is_tp: bool = bool(est.get("is_teleport", false))
					seasons_n = int(est.get("arrival_seasons", 0)) if is_tp else maxi(1, int(est.get("arrival_seasons", 1)))
					life_years = float(seasons_n) * season_len
					var known_end_danger: int = maxi(here_danger, maxi(0, int(dest_p.get("danger", 0))))
					danger_eff = 0 if is_tp else maxi(known_end_danger, maxi(0, int(est.get("max_known_danger", 0))))
					enc_eff = float(est.get("encounter_chance", 0.0))
					cost["linh_thach"] = int(est.get("fee", 0))
					exp_gain = {
						"kind": "outcomes",
						"dest_id": dest_id,
						"dest_name": str(dest_p.get("name", dest_id)),
						"base_seasons": route_s,
						"first_season_distance_share": fshare,
						"journey_risk": enc_eff,
						"stretches": Array(est.get("stretches", [])),
						"has_unknown_tiles": bool(est.get("has_unknown_tiles", false)),
						"risk_is_estimate": bool(est.get("risk_is_estimate", false)),
						"is_teleport": is_tp,
						"possible_outcomes": ["arrive"] if is_tp else ["arrive", "road_encounter"]
					}
		"ClosedDoor":
			var max_y: int = maxi(1, int(gd.session().closed_door.max_years))
			var years_req: int = clampi(
				int(params.get("years", gd.file("session_advisor").menu.get("closed_door_years", 5))),
				1,
				max_y
			)
			seasons_n = clampi(int(params.get("seasons", years_req * spy)), 1, max_y * spy)
			life_years = float(seasons_n) * season_len
			if can_ok:
				if not s._multi_run.is_empty() or c.sealing_job != null:
					can_ok = false
					reason_key = "focus.reason.multi_already_active"
				elif s.has_method("is_safe_seclusion_location") and not bool(s.is_safe_seclusion_location()):
					can_ok = false
					reason_key = "focus.reason.unsafe_location"
				elif fshare < 0.50 - 1e-9:
					can_ok = false
					reason_key = "focus.reason.insufficient_focus_time"
			var here_density: float = LandQi.effective_base_density(here)
			var here_divine: float = LandQi.divine_mult(here)
			var here_qi: Dictionary = Dictionary(here.get("qi", {}))
			var warmup_rate: float = (
				CultivationRules.rate_per_season(c, gd, db, sh, here_density, false, here_qi, c.location_id, here_divine).total
			)
			var steady_rate: float = (
				CultivationRules.rate_per_season(c, gd, db, sh, here_density, true, here_qi, c.location_id, here_divine).total
			)
			var is_pinnacle_capped: bool = CultivationRules.is_capped(c, gd)
			var gross_gain: float = (
				0.0
				if (at_bn or is_pinnacle_capped)
				else (warmup_rate * fshare + steady_rate * float(maxi(0, seasons_n - 1)))
			)
			var tu_vi_to_bn: float = 0.0
			if not at_bn and not is_pinnacle_capped:
				var hi_lv: int = int(Ladder.band(gd, c.realm_index)[1])
				var rem_need: float = 0.0
				for lv_i in range(c.level, hi_lv):
					rem_need += Ladder.level_cost(gd, lv_i)
				if c.realm_index < gd.realms().size() - 1:
					rem_need += Ladder.bar_cost(gd, c.realm_index)
				tu_vi_to_bn = maxf(0.0, rem_need - c.tu_vi)
			var expected_stop_seasons: int = seasons_n
			var gross_until_stop: float = gross_gain
			var retained_gain: float = gross_gain
			var discarded_gain: float = 0.0
			var stops_at_bn: bool = false
			if at_bn or is_pinnacle_capped:
				expected_stop_seasons = 0
				gross_until_stop = 0.0
				retained_gain = 0.0
				discarded_gain = 0.0
			elif gross_gain >= tu_vi_to_bn - 1e-6:
				stops_at_bn = true
				var acc_g: float = 0.0
				expected_stop_seasons = seasons_n
				for si in seasons_n:
					var s_rate: float = (warmup_rate * fshare) if si == 0 else steady_rate
					acc_g += s_rate
					if acc_g >= tu_vi_to_bn - 1e-6:
						expected_stop_seasons = si + 1
						break
				gross_until_stop = acc_g
				retained_gain = minf(gross_until_stop, tu_vi_to_bn)
				discarded_gain = maxf(0.0, gross_until_stop - retained_gain)
			var upkeep_info: Dictionary = _projected_seclusion_upkeep(s, c, gd, db, seasons_n, spy, deps)
			var total_upkeep: int = int(upkeep_info.total)
			cost["linh_thach"] = total_upkeep
			cost["upkeep_breakdown"] = upkeep_info
			var threatened_q: Array = _seclusion_threatened_quests(s, c, gd, db, sh, seasons_n, deps)
			exp_gain = {
				"kind": "range",
				"stat": "tu_vi",
				"min": retained_gain,
				"max": retained_gain,
				"gross_tu_vi": gross_gain,
				"gross_tu_vi_until_stop": gross_until_stop,
				"retained_tu_vi": retained_gain,
				"discarded_tu_vi": discarded_gain,
				"expected_stop_seasons": expected_stop_seasons,
				"planned_seasons": seasons_n,
				"stops_at_bottleneck": stops_at_bn,
				"projection_basis": "retained_through_expected_stop",
				"years": years_req,
				"seasons": seasons_n,
				"first_season_rate": warmup_rate * fshare,
				"steady_season_rate": steady_rate,
				"warm_up_first_season": true,
				"upkeep_shortfall": maxi(0, total_upkeep - c.linh_thach),
				"threatened_quests": threatened_q,
			}
			bn_after = at_bn or stops_at_bn
			if c.location_id == c.home_id:
				danger_eff = 0
				enc_eff = 0.0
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
				if c.skill_level(Alchemy.SKILL) + 1 < int(recipe.min_level):
					can_ok = false
					reason_key = "focus.reason.skill_too_low"
				elif not bool(s.alchemy.find_ingredients(c, recipe).ok):
					can_ok = false
					reason_key = "focus.reason.missing_ingredients"
				elif c.linh_thach < fuel_b:
					can_ok = false
					reason_key = "focus.reason.insufficient_fuel"
				exp_gain = {
					"kind": "range",
					"recipe_id": str(recipe.id),
					"recipe_name": str(recipe.name),
					"success_pct": s.alchemy.success_chance(c, sh, recipe).total
				}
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
			exp_gain = {
				"kind": "range",
				"base_id": base_id,
				"tier": r_tier,
				"success_pct": s.refinery.success_chance(c, sh, r_tier).total
			}
			danger_eff = 0
			enc_eff = 0.0
		"Talisman":
			var tal_prev: Dictionary = _talisman_focus_preview(s, c, gd, sh, params)
			cost["fuel"] = int(tal_prev.get("ink", 0))
			if can_ok and not bool(tal_prev.get("ok", false)):
				can_ok = false
				reason_key = str(tal_prev.get("reason_key", "focus.reason.cannot_draw"))
			exp_gain = Dictionary(tal_prev.get("exp_gain", {}))
			danger_eff = 0
			enc_eff = 0.0
		"Breakthrough":
			var bt_odds: Dictionary = (
				(deps["breakthrough_odds"] as Callable).call(s, params) if deps.has("breakthrough_odds") else {}
			)
			var p_bt: float = float(bt_odds.get("chance", 0.0))
			var has_pill_bt: bool = (
				not Dictionary(bt_odds.get("pill", {})).is_empty()
				and bool(Dictionary(bt_odds.get("condition", {})).get("met", false))
			)
			if not at_bn:
				can_ok = false
				reason_key = "focus.reason.not_at_bottleneck"
			elif not has_pill_bt and not CultivationRules.bare_attempt_left(c, gd):
				can_ok = false
				reason_key = "focus.reason.no_bare_attempts"
			# Formula F4 Breakthrough lethality: failure adds tam_ma FIRST; lethal iff tam_ma_after_fail >= 90.0.
			var tm_after_fail: float = 0.0
			if bt_odds.has("projected_fail_tam_ma"):
				tm_after_fail = float(bt_odds.get("projected_fail_tam_ma", c.tam_ma))
				p_death = float(bt_odds.get("lethal_chance", 0.0))
			else:
				var btr: Dictionary = gd.breakthrough_rules()
				var safe_m: float = (
					maxf(0.0, float(ProgressionEdges.config(gd).get("player", {}).get("safe_failure_tam_ma_mult", 0.5)))
					if sh.has_flag("safe_failure")
					else 1.0
				)
				tm_after_fail = minf(
					float(gd.attributes().derived.get("tam_ma_max", 100.0)),
					(
						c.tam_ma
						+ (
							float(btr.failure_tam_ma_gain)
							* safe_m
							* CharacterRules.resist_factor(gd, sh.total("tam_ma_resist_pct"))
						)
					)
				)
				if tm_after_fail >= float(btr.backlash_death_tam_ma_threshold) - 1e-9:
					var bl_base: float = clampf(
						tm_after_fail - sh.effective("dao_tam", c) / float(btr.tam_ma_backlash_divisor), 0.0, 100.0
					)
					p_death = (
						(1.0 - p_bt)
						* clampf(bl_base * maxf(0.0, 1.0 + sh.total("qi_deviation_pct") / 100.0), 0.0, 100.0)
						/ 100.0
					)
			if TribulationRules.should_trigger(gd, c.realm_index, s.tribulation_enabled) and p_bt > 0.0:
				p_death = maxf(p_death, p_bt * 0.10)
			danger_eff = 0
			enc_eff = 0.0
			exp_gain = {
				"kind": "range",
				"chance": p_bt,
				"tam_ma_after_fail": tm_after_fail,
				"age_cost_years": float(bt_odds.get("age_cost_years", 0.0))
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
			if bool(r_prev.get("can_kill", false)):
				p_death = 1.0
			exp_gain = {
				"kind": "outcomes",
				"recipe_id": str(r_prev.get("recipe_id", "")),
				"projected_seasons_total": int(r_prev.get("projected_seasons_total", seasons_n)),
				"possible_outcomes": ["herbs_ripe"]
			}
		_:
			can_ok = false
			reason_key = "focus.reason.unsupported"

	if c.age + life_years >= l_cap - 1e-9 or l_cap <= 0.0:
		p_death = maxf(p_death, 1.0)

	var risk: Dictionary = classify_focus_risk(danger_eff, enc_eff, e_qual_eff, p_death, ctx.cfg)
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
		"risk_detail":
		{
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
		"cultivate", "cul":
			return "Cultivate"
		"explore":
			return "Explore"
		"mission":
			return "Mission"
		"travel", "go":
			return "Travel"
		"closeddoor", "closed_door", "bequan":
			return "ClosedDoor"
		"brew", "craft":
			return "Brew"
		"refine":
			return "Refine"
		"talisman":
			return "Talisman"
		"breakthrough":
			return "Breakthrough"
		"retreatuntilripe", "retreat_until_ripe":
			return "RetreatUntilRipe"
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
		"risk_detail":
		{
			"danger": 0,
			"encounter_chance": 0.0,
			"fight_odds_band": "none",
			"fight_odds_e_qual": -1.0,
			"lethal_chance": 0.0,
			"band_reason_key": "risk.reason.none"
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
	var cd_left: int = (
		maxi(
			0,
			(
				ProgressionEdges.co_duyen_limit(s.gd, s.player.realm_index)
				- int(s.co_duyen_used.get(s.player.realm_index, 0))
			)
		)
		if s.edge
		else 0
	)
	if s.edge and CultivationRules.at_bottleneck(s.player, s.gd) and cd_left > 0:
		chance += (
			float(ProgressionEdges.config(s.gd).player.co_duyen_bottleneck_event_bonus)
			* maxf(0.0, 1.0 + float(sh.total("co_duyen_pct")) / 100.0)
		)
	return clampf(chance, 0.0, 1.0)


static func _focus_known_enemy_e_qual(s: Object, params: Dictionary, deps: Dictionary = {}) -> float:
	if params.has("e_qual"):
		return clampf(float(params["e_qual"]), 0.0, 1.0)
	if params.has("enemy_rating"):
		var rp: float = (
			float((deps["peek_rating"] as Callable).call(s, s.player.to_dict())) if deps.has("peek_rating") else 0.0
		)
		return 1.0 / (1.0 + pow(10.0, clampf(-(rp - float(params["enemy_rating"])) / 400.0, -30.0, 30.0)))
	var eid: String = str(params.get("enemy_id", ""))
	if eid != "" and s.db != null:
		var erec: Dictionary = s.db.peek_record("people", eid)
		if not erec.is_empty() and bool(erec.get("alive", true)):
			var qual: Dictionary = (
				(deps["qualitative_combat_band"] as Callable).call(s, erec, FightRequest.Situation.FORESEEN)
				if deps.has("qualitative_combat_band")
				else {"e_qual": -1.0}
			)
			return float(qual.e_qual)
	return -1.0


static func _known_route_seasons(
	s: Object, from_p: Dictionary, to_p: Dictionary, sh: StatSheet, how: String = "ground", deps: Dictionary = {}
) -> float:
	var tg: TravelGrid = TravelGrid.of(s.gd)
	if tg != null and tg.errors.is_empty() and from_p.has("tile") and to_p.has("tile"):
		var a_tile := Vector2i(int(from_p.tile[0]), int(from_p.tile[1]))
		var b_tile := Vector2i(int(to_p.tile[0]), int(to_p.tile[1]))
		if a_tile == b_tile:
			return 1.0
		var tr: Dictionary = tg.trip(a_tile, b_tile, how, Travel.speed_factor(s.gd, sh.total("travel_speed_pct")))
		return -1.0 if tr.is_empty() else maxf(0.01, float(tr.seasons))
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
			if (
				dist.has(nxt)
				or (
					deps.has("place_known_and_open")
					and not bool((deps["place_known_and_open"] as Callable).call(s, s.db.get_record("places", nxt)))
				)
			):
				continue
			dist[nxt] = int(dist[cur]) + 1
			q.append(nxt)
	return -1.0


# --- Q3b Contextual Onboarding Hints (Rule 10, Formula F7, AC-GL-24) -------------------


## Returns deep-copied metadata for the 8 canonical Q3b contextual onboarding hints, or all 14 hints
## (including the 6 Wave A-C polish hints) when [param include_extended] is true.
static func onboarding_hint_defs(include_extended: bool = false) -> Array:
	if not include_extended:
		return ONBOARDING_HINTS.duplicate(true)
	var out: Array = ONBOARDING_HINTS.duplicate(true)
	out.append_array(WAVE_AC_ONBOARDING_HINTS.duplicate(true))
	return out


## Returns deep-copied metadata for all 14 contextual onboarding hints (8 canonical Q3b + 6 Wave A-C).
static func all_onboarding_hint_defs() -> Array:
	return onboarding_hint_defs(true)


## Evaluates whether the first-use trigger for contextual hint [param hint_id] is active right now
## (guidance-layer.md Rule 10, AC-GL-24; plus 6 Wave A-C polish hints). Pure read-only (0 DB writes, 0 RNG draws, 0 UI imports).
static func onboarding_trigger_active(
	s: Object, hint_id: String, ui_context: Dictionary = {}, deps: Dictionary = {}
) -> bool:
	var open_screen: String = str(ui_context.get("open_screen", ""))
	match hint_id:
		"hint_tooltip_pin":
			return bool(ui_context.get("tooltip_open", false))
		"hint_first_focus_turn":
			return (
				s != null
				and s.player != null
				and bool(ui_context.get("on_map_screen", true))
				and not bool(ui_context.get("focus_taken", false))
			)
		"hint_first_bottleneck":
			return s != null and s.player != null and s.gd != null and CultivationRules.at_bottleneck(s.player, s.gd)
		"hint_first_plant_brew":
			return (
				open_screen in ["field", "alchemy", "abode_field"]
				or bool(ui_context.get("field_or_alchemy_open", false))
			)
		"hint_first_dao_do_point":
			return s != null and s.player != null and s.player.tree_points > 0
		"hint_first_fight_formation":
			return (
				open_screen in ["formations", "diagram_editor", "fight_prep"]
				or bool(ui_context.get("foreseen_fight_open", false))
				or _has_foreseen_pending_combat(s, deps)
			)
		"hint_first_market_auction":
			return (
				open_screen == "market"
				or bool(ui_context.get("market_open", false))
				or _has_announced_or_open_auction(s)
			)
		"hint_first_abode":
			return open_screen == "abode" or bool(ui_context.get("abode_open", false))
		"hint_war_room_scouting_guards":
			return (
				open_screen in ["fight_prep", "war_room"]
				or bool(ui_context.get("war_room_open", false))
				or bool(ui_context.get("fight_prep_open", false))
			)
		"hint_post_fight_autopsy":
			return (
				open_screen in ["fight_result", "fight_autopsy", "fight"]
				or bool(ui_context.get("autopsy_open", false))
				or bool(ui_context.get("post_fight_open", false))
				or bool(ui_context.get("has_recent_fight", false))
			)
		"hint_strategic_map_lenses":
			return (
				open_screen == "map_lenses"
				or bool(ui_context.get("map_lenses_available", false))
				or bool(ui_context.get("map_lens_bar_visible", false))
				or (bool(ui_context.get("on_map_screen", false)) and str(ui_context.get("map_lens", "")) != "")
			)
		"hint_seclusion_wake_toggles":
			return (
				open_screen in ["closed_door", "seclusion", "retreat_setup"]
				or bool(ui_context.get("seclusion_panel_open", false))
				or bool(ui_context.get("seclusion_setup_open", false))
				or bool(ui_context.get("retreat_wake_visible", false))
			)
		"hint_partial_season_time":
			return (
				(s != null and float(s.season_time_used) > 1e-6 and float(s.season_time_used) < 1.0)
				or bool(ui_context.get("partial_season_used", false))
			)
		"hint_abode_herb_fit":
			return (
				open_screen in ["field", "abode_field", "spirit_field"]
				or bool(ui_context.get("abode_herb_fit_low", false))
				or bool(ui_context.get("herb_fit_visible", false))
				or bool(ui_context.get("abode_planting_open", false))
			)
	return false


## Returns deep copies of all contextual onboarding hints whose first-use trigger is currently active.
static func active_onboarding_hints(s: Object, ui_context: Dictionary = {}, deps: Dictionary = {}) -> Array:
	var out: Array = []
	for h in ONBOARDING_HINTS:
		if onboarding_trigger_active(s, str(h.id), ui_context, deps):
			out.append((h as Dictionary).duplicate(true))
	for h2 in WAVE_AC_ONBOARDING_HINTS:
		if onboarding_trigger_active(s, str(h2.id), ui_context, deps):
			out.append((h2 as Dictionary).duplicate(true))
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
			var parsed_sit: int = (
				int((deps["parse_fight_situation"] as Callable).call(sit_str))
				if deps.has("parse_fight_situation")
				else FightRequest.Situation.FORESEEN
			)
			if parsed_sit == FightRequest.Situation.FORESEEN:
				return true
	return false


static func _has_announced_or_open_auction(s: Object) -> bool:
	if s == null or s.db == null or s.gd == null or s.db.count(_MarketAuctions.TABLE) == 0:
		return false
	var now_s: int = s.season_index()
	var ann_w: int = int(_MarketAuctions.config(s.gd).get("auction_announce_seasons", 4))
	for raw_a in s.db.all(_MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var st: String = str((raw_a as Dictionary).get("status", ""))
		if (
			st == "open"
			or (st == "announced" and int((raw_a as Dictionary).get("fire_season", now_s)) - now_s <= ann_w)
		):
			return true
	return false


static func _mission_payment_confidence(
	db: WorldDB, c: Character, sect: Dictionary, is_sect_hq: bool, pay_est: int
) -> Dictionary:
	if db == null or db.count(WorldEconomy.TABLE) == 0:
		return {"confidence": "full", "client_balance": -1.0, "min_pay": pay_est}
	var bal: float = 0.0
	var has_client: bool = false
	if is_sect_hq and not sect.is_empty():
		has_client = true
		bal = float(db.peek_record("sects", str(sect.id)).get("treasury", 0.0))
	else:
		var mkt_sect: String = MoneyLedger.market_sect_of(db, c.location_id)
		if mkt_sect != "":
			has_client = true
			var pool_id: String = "pool:%s" % mkt_sect
			if db.has_record(MoneyLedger.TABLE, pool_id):
				bal = float(db.peek_record(MoneyLedger.TABLE, pool_id).get("balance", 0.0))
	if not has_client:
		return {"confidence": "depleted" if pay_est > 0 else "full", "client_balance": 0.0, "min_pay": 0}
	var avail_lt: int = int(floorf(maxf(0.0, bal)))
	if pay_est <= 0 or avail_lt >= pay_est:
		return {"confidence": "full", "client_balance": bal, "min_pay": pay_est}
	if avail_lt > 0:
		return {"confidence": "partial", "client_balance": bal, "min_pay": avail_lt}
	return {"confidence": "depleted", "client_balance": bal, "min_pay": 0}


static func _projected_seclusion_upkeep(
	s: Object, c: Character, gd: GameData, db: WorldDB, seasons_n: int, _spy: int, _deps: Dictionary = {}
) -> Dictionary:
	if seasons_n <= 0 or c == null or gd == null or db == null:
		return {
			"residence": 0,
			"abode": 0,
			"works": 0,
			"gp": 0,
			"formations": 0,
			"beasts": 0,
			"colonies": 0,
			"total": 0,
			"next_season_upkeep": {},
		}
	var est_all: Dictionary = _MultiRunner.estimate_next_season_upkeep(s, seasons_n)
	var est_1: Dictionary = est_all if seasons_n == 1 else _MultiRunner.estimate_next_season_upkeep(s, 1)
	var residence_lt: int = maxi(0, int(roundf(float(est_all.get("residence_lt", 0.0)))))
	var abode_lt: int = maxi(0, int(roundf(float(est_all.get("abode_lt", 0.0)))))
	var works_only_lt: int = maxi(0, int(roundf(float(est_all.get("works_lt", 0.0)))))
	var gp_lt: int = maxi(0, int(roundf(float(est_all.get("gp_lt", 0.0)))))
	var formations_lt: int = maxi(0, int(roundf(float(est_all.get("formations_lt", 0.0)))))
	var beasts_only_lt: int = maxi(0, int(roundf(float(est_all.get("beasts_lt", 0.0)))))
	var colonies_lt: int = maxi(0, int(roundf(float(est_all.get("colonies_lt", 0.0)))))
	var works_lt: int = works_only_lt + gp_lt
	var beasts_lt: int = beasts_only_lt + colonies_lt
	var total_lt: int = residence_lt + abode_lt + works_lt + formations_lt + beasts_lt
	return {
		"residence": residence_lt,
		"abode": abode_lt,
		"works": works_lt,
		"gp": gp_lt,
		"formations": formations_lt,
		"beasts": beasts_lt,
		"colonies": colonies_lt,
		"total": total_lt,
		"next_season_upkeep": est_1.duplicate(true),
	}


static func _seclusion_threatened_quests(
	s: Object, c: Character, gd: GameData, db: WorldDB, sh: StatSheet, seasons_n: int, deps: Dictionary = {}
) -> Array:
	var out: Array = []
	if s == null or s.quests == null or db == null or c == null:
		return out
	var now_s: int = s.season_index()
	var travel_fn := func(from_pid: String, to_pid: String) -> Dictionary:
		if from_pid == to_pid:
			return {"ok": true, "seasons": 0.0}
		var to_p: Dictionary = db.peek_record("places", to_pid)
		if to_p.is_empty():
			return {"ok": false, "code": "missing_place"}
		if deps.has("place_known_and_open") and not bool((deps["place_known_and_open"] as Callable).call(s, to_p)):
			return {"ok": false, "code": "destination_unavailable"}
		var leg_used: float = float(s.season_time_used) if from_pid == c.location_id else 0.0
		var qr_res: Dictionary = _QuestRules.estimate_travel_seasons_to(
			from_pid, to_pid, gd, db, s.knowledge, leg_used, now_s, c, sh
		)
		if bool(qr_res.get("reachable", false)):
			return {"ok": true, "seasons": float(qr_res.get("total_time", float(qr_res.get("seasons", 0))))}
		return {"ok": false, "code": str(qr_res.get("reason", "unreachable"))}
	for q in s.quests.active_quests(c.id):
		if not (q is Dictionary) or not (q as Dictionary).has("deadline_season"):
			continue
		var qd: Dictionary = q as Dictionary
		var dl_s: int = int(qd.get("deadline_season", now_s))
		var seasons_left: int = dl_s - now_s
		var est_q: Dictionary = _QuestRules.estimate_remaining_seasons(db, c, qd, travel_fn, gd, {}, now_s)
		var rem_s: int = int(est_q.get("total_seasons", 0))
		var expires_during: bool = dl_s <= now_s + seasons_n
		var loses_slack: bool = (seasons_left - seasons_n) < rem_s
		if expires_during or loses_slack:
			out.append(
				{
					"id": str(qd.get("id", "")),
					"name": str(qd.get("name", qd.get("id", ""))),
					"deadline_season": dl_s,
					"seasons_left": maxi(0, seasons_left),
					"remaining_seasons": rem_s,
					"expires_during_run": expires_during,
					"loses_required_slack": loses_slack,
				}
			)
	return out


static func _talisman_focus_preview(
	s: Object, c: Character, gd: GameData, sh: StatSheet, params: Dictionary
) -> Dictionary:
	if s.talismans == null:
		return {"ok": false, "reason_key": "focus.reason.no_talisman_system", "ink": 0, "exp_gain": {}}
	var cfg: Dictionary = s.talismans.config()
	var catalog: Array = Array(cfg.get("talismans", []))
	var max_r: int = maxi(0, gd.realms().size() - 1)
	var has_req_tier: bool = params.has("tier")
	var req_tier: int = clampi(int(params.get("tier", c.realm_index)), 0, max_r)
	var req_tpl: String = str(params.get("template_id", params.get("talisman_id", "")))
	var draw_opts: Dictionary = {"season_time_used": s.season_time_used}
	var skill_lv: int = c.skill_level(s.talismans.skill())
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))

	if req_tpl != "":
		var d_req: Dictionary = s.talismans.def(req_tpl)
		var pv_req: Dictionary = s.talismans.preview_draw(c, sh, req_tpl, req_tier, draw_opts)
		var ink_req: int = int(pv_req.get("ink", s.talismans.ink(req_tpl, req_tier, c, sh) if not d_req.is_empty() else 0))
		var eff_t: int = int(pv_req.get("tier", req_tier))
		return {
			"ok": bool(pv_req.get("ok", false)),
			"reason_key": "" if bool(pv_req.get("ok", false)) else "focus.reason." + str(pv_req.get("code", "cannot_draw")),
			"ink": ink_req,
			"exp_gain": {
				"kind": "range",
				"template_id": req_tpl,
				"template_name": str(d_req.get("name", req_tpl)),
				"tier": eff_t,
				"ink_lt": ink_req,
				"success_pct": float(pv_req.get("success_pct", 0.0)),
				"expected_yield": float(pv_req.get("expected_yield", 0.0)),
				"patterns": c.known_talisman_patterns.size(),
			},
		}

	var unlocked_count: int = 0
	var best_ok_def: Dictionary = {}
	var best_ok_pv: Dictionary = {}
	var fallback_def: Dictionary = {}
	var fallback_pv: Dictionary = {}
	for raw_t in catalog:
		if not (raw_t is Dictionary):
			continue
		var d: Dictionary = raw_t as Dictionary
		var tid: String = str(d.get("id", ""))
		if tid == "":
			continue
		var req_pat: bool = bool(d.get("requires_pattern", false))
		if req_pat and not c.has_talisman_pattern(tid):
			continue
		unlocked_count += 1
		if not best_ok_pv.is_empty():
			continue
		var is_fixed: bool = str(d.get("tier_mode", "scaled")) == "fixed"
		var cand_tier: int = Talismans.resolve_tier(d, req_tier, max_r)
		if not is_fixed and not has_req_tier:
			cand_tier = mini(c.realm_index, max_r)
			while cand_tier > 0:
				var t_lv: int = (
					int(min_lv_by_tier[clampi(cand_tier, 0, min_lv_by_tier.size() - 1)])
					if not min_lv_by_tier.is_empty()
					else 0
				)
				if skill_lv >= maxi(t_lv, int(d.get("min_level", 0))):
					break
				cand_tier -= 1
		var pv: Dictionary = s.talismans.preview_draw(c, sh, tid, cand_tier, draw_opts)
		if bool(pv.get("ok", false)):
			best_ok_def = d
			best_ok_pv = pv
			continue
		if fallback_pv.is_empty():
			var code: String = str(pv.get("code", ""))
			if code != "skill_too_low" and code != "realm_too_low":
				fallback_def = d
				fallback_pv = pv

	if unlocked_count == 0:
		return {
			"ok": false,
			"reason_key": "focus.reason.no_talisman_pattern",
			"ink": 0,
			"exp_gain": {"kind": "range", "tier": req_tier, "unlocked_templates": 0, "patterns": c.known_talisman_patterns.size()},
		}

	var chosen_def: Dictionary = best_ok_def if not best_ok_pv.is_empty() else fallback_def
	var chosen_pv: Dictionary = best_ok_pv if not best_ok_pv.is_empty() else fallback_pv
	if chosen_pv.is_empty() and not catalog.is_empty():
		# All unlocked templates failed skill/realm: quote the first unlocked template's real refusal & ink.
		for raw_t2 in catalog:
			if raw_t2 is Dictionary:
				var d2: Dictionary = raw_t2 as Dictionary
				var tid2: String = str(d2.get("id", ""))
				if tid2 != "" and (not bool(d2.get("requires_pattern", false)) or c.has_talisman_pattern(tid2)):
					chosen_def = d2
					chosen_pv = s.talismans.preview_draw(c, sh, tid2, Talismans.resolve_tier(d2, req_tier, max_r), draw_opts)
					break

	var chosen_id: String = str(chosen_def.get("id", ""))
	var chosen_tier: int = int(chosen_pv.get("tier", req_tier))
	var ink_need: int = int(chosen_pv.get("ink", 0))
	var ok_res: bool = bool(chosen_pv.get("ok", false))
	return {
		"ok": ok_res,
		"reason_key": "" if ok_res else "focus.reason." + str(chosen_pv.get("code", "cannot_draw")),
		"ink": ink_need,
		"exp_gain": {
			"kind": "range",
			"template_id": chosen_id,
			"template_name": str(chosen_def.get("name", chosen_id)),
			"tier": chosen_tier,
			"ink_lt": ink_need,
			"success_pct": float(chosen_pv.get("success_pct", 0.0)),
			"expected_yield": float(chosen_pv.get("expected_yield", 0.0)),
			"unlocked_templates": unlocked_count,
			"patterns": c.known_talisman_patterns.size(),
		},
	}
