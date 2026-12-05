class_name CombatService
extends RefCounted
## Runs fight requests (ADR-0001 decision 5): validates the request, runs one [Fight] on the request's seed and

## Problems with the last request; empty when it ran.
var errors: PackedStringArray = []
var _k: CombatConstants


## [param k] is the combat constants (from [method CombatConstants.from_game_data]).
func _init(k: CombatConstants) -> void:
	_k = k


## Compiles [param c] for a live player/event fight resolved by [CombatService], explicitly including finite
static func compile_live_fighter(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	fight_prep: Dictionary = {},
	report: Array = [],
	compile_errors: Array = []
) -> FighterProfile:
	var live_prep: Dictionary = fight_prep.duplicate(true)
	live_prep["for_ranking"] = false
	live_prep["exclude_consumables"] = false
	return FighterCompiler.compile(c, gd, db, sheet, report, compile_errors, live_prep)


## Runs [param request]. Returns null, with [member errors] naming each problem, for a request the engine cannot run.
func resolve(request: FightRequest) -> FightResult:
	errors = []
	if request.a == null or request.b == null:
		errors.append("a fight request needs two compiled fighters")
	# Combat rule 3 / Edge Cases: a health share of 0 or below or a share above 1 is rejected at the request
	if request.start_health_share <= 0.0 or request.start_health_share > 1.0:
		errors.append("start_health_share %s must be above 0 and at most 1" % str(request.start_health_share))
	if request.start_qi_share < 0.0 or request.start_qi_share > 1.0:
		errors.append("start_qi_share %s must be from 0 to 1" % str(request.start_qi_share))
	if not errors.is_empty():
		return null
	var kept_tags := PackedStringArray()
	var notes: PackedStringArray = []
	for tag in request.ground_tags:  # Combat rules 12, 26 (AC-CB-104): keep the readable kinds, ignore the rest
		var tag_str: String = str(tag)
		if _k.request_tags.has(tag_str):
			if not kept_tags.has(tag_str):
				kept_tags.append(tag_str)
		elif not notes.has("request tag %s ignored (a fight reads no place)" % tag_str):
			notes.append("request tag %s ignored (a fight reads no place)" % tag_str)
	var setup: Dictionary = {
		"no_heal": request.no_heal,
		"tags": kept_tags,
		"start_health_share": request.start_health_share,
		"start_qi_share": request.start_qi_share
	}
	var res: FightResult = FightBackend.run(
		request.a, request.b, _k, request.fight_seed, Fight.Order.COIN, setup, request.log_enabled
	)
	if res == null:
		var msg: String = (
			"CombatService.resolve: FightBackend.run returned null (backend=%s)"
			% FightBackend.kind_name(FightBackend.resolved())
		)
		errors.append(msg)
		push_error(msg)
		return null
	res.notes = notes
	return res


## Classifies a [FightResult] into its F6 companion outcome tier (spirit-beasts.md Rule 10, F6):
static func classify_companion_outcome(res: FightResult, owner_side: String = "a", opts: Dictionary = {}) -> String:
	if res == null:
		return "none"
	if (
		bool(opts.get("is_rating", false))
		or bool(opts.get("is_practice", false))
		or bool(opts.get("is_spar", false))
		or bool(opts.get("skip_f6", false))
	):
		return "none"
	var side: String = owner_side.to_lower()
	var foe_side: String = "b" if side == "a" else "a"
	var owner_winner: FightResult.Winner = FightResult.Winner.A if side == "a" else FightResult.Winner.B
	var owner_end: FighterEnd = res.a_end if side == "a" else res.b_end
	var is_boss: bool = bool(opts.get("is_boss", false)) or bool(opts.get("is_tribulation", false))
	if res.ending == FightResult.Ending.FLIGHT:
		if res.fled_side == foe_side:
			return "clean"
		if res.fled_side == side or res.fled_side == "both":
			return "flee"
		return "clean"
	if res.timed_out or res.ending == FightResult.Ending.DRAW:
		return "draw_time"
	if res.ending == FightResult.Ending.KNOCKOUT:
		if res.winner == owner_winner:
			var wounded: bool = owner_end != null and (owner_end.crossed or owner_end.wound != FighterEnd.Wound.NONE)
			return "narrow_win" if (is_boss or wounded) else "clean"
		return "loss"
	return "draw_time"


## Classifies a completed multi-wave Heavenly Tribulation into its single post-run F6 tier (`narrow_win` on full
static func classify_tribulation_outcome(survived_all_waves: bool, opts: Dictionary = {}) -> String:
	if bool(opts.get("is_preview", false)) or bool(opts.get("skip_f6", false)):
		return "none"
	return "narrow_win" if survived_all_waves else "loss"


## Evaluates F6 `V_mit`, `loss_rate`, and `p_injure` purely from data tables (spirit-beasts.md Formulas F6).
static func compute_f6_rates(
	outcome: String, companion_health_pct: float, beast_cfg: Dictionary, insect_cfg: Dictionary
) -> Dictionary:
	var v_mit: float = 1.0 / maxf(0.25, 1.0 + companion_health_pct / 100.0)
	if outcome == "none" or outcome == "clean":
		return {"outcome": outcome, "v_mit": v_mit, "loss_rate": 0.0, "p_injure": 0.0}
	var base_loss: float = float(insect_cfg.get("base_loss", {}).get(outcome, 0.0))
	var max_loss: float = float(insect_cfg.get("max_loss_rate", 0.60))
	var base_inj: float = float(beast_cfg.get("base_injure", {}).get(outcome, 0.0))
	var max_inj: float = float(beast_cfg.get("max_injure_chance", 0.90))
	return {
		"outcome": outcome,
		"v_mit": v_mit,
		"loss_rate": clampf(base_loss * v_mit, 0.0, max_loss),
		"p_injure": clampf(base_inj * v_mit, 0.0, max_inj)
	}


## F6 swarm attrition loss for one colony: `0` when `loss_rate <= 0`, `count <= 1`, or `n_eff <= 0`;
static func swarm_attrition_loss(count: int, n_eff: int, loss_rate: float) -> int:
	if loss_rate <= 0.0 or count <= 1 or n_eff <= 0:
		return 0
	var raw_lost: int = maxi(1, int(floor(float(n_eff) * loss_rate + 1e-9)))
	var after: int = maxi(1, count - raw_lost)
	return count - after


## Executes post-fight talisman & Phù Bảo settlement for [param c] on [param side_label] ("A" or "B"):
static func settle_talismans(
	db: WorldDB,
	c: Character,
	gd: GameData,
	sheet: StatSheet,
	res: FightResult,
	side_label: String,
	fight_prep: Dictionary,
	rng: RandomNumberGenerator,
	opts: Dictionary = {}
) -> Dictionary:
	if bool(opts.get("is_rating", false)) or bool(opts.get("is_practice", false)) or bool(opts.get("is_spar", false)):
		return {"ok": true, "skipped": true, "deductions": [], "phu_bao_burned": false, "kept_draws": 0}
	return Talismans.settle_post_fight(db, c, gd, sheet, res, side_label, fight_prep, rng)


## Applies post-fight lifespan years burned in [member FightResult.life_costs] to [param c]'s age
static func apply_life_costs(c: Character, res: FightResult, side_label: String = "A", opts: Dictionary = {}) -> float:
	if c == null or res == null:
		return 0.0
	if bool(opts.get("is_rating", false)) or bool(opts.get("is_practice", false)) or bool(opts.get("is_spar", false)):
		return 0.0
	var key: String = side_label.to_upper()
	var years: float = maxf(0.0, float(res.life_costs.get(key, 0.0)))
	if years > 0.0:
		c.age += years
	return years
