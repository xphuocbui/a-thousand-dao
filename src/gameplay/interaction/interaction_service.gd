class_name InteractionService
extends RefCounted
## Stateful orchestrator for NPC Interaction & Dialogue (#30) + all 19 Trait [code]verb:[/code] hooks.
## Executes all 17 base verbs and 19 trait verbs, enforces per-season caps, per-verb cooldowns,
## timed-verb focus tax, loans with strict [MoneyLedger] conservation, [Ties] bonds/obligations,
## non-lethal rated spars, [code]on_talk[/code] authored scenes, and non-LLM [DialogueVoice] replies.
##
## Holds no back-reference to [GameSession] (zero cyclic [RefCounted] references); [GameSession] is
## passed transiently to [method execute].
##
## Usage:
## [codeblock]
## var svc := InteractionService.new(gd, db, builds, items, market, sect_members, resolver, templates, validator, ratings)
## var menu: Array = svc.list_verbs(player, sheet, npc_id, season_now, year_now, 0.0, false, knowledge)
## var res: Dictionary = svc.execute(session, npc_id, "greet")
## [/codeblock]

## WorldDB [code]world[/code] table record id holding open/overdue/repaid loans.
const LOANS_REC := "w_loans"
## WorldDB [code]world[/code] table record id holding scheduled interaction follow-up events.
const FOLLOWUPS_REC := "w_followups"
const _EventEngine := preload("res://src/gameplay/events/event_engine.gd")
const _QuestService := preload("res://src/gameplay/quests/quest_service.gd")
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _items: ItemFactory
var _market: Market
var _sect_members: SectMembers
var _resolver: EventResolver
var _templates: EventTemplateSource
var _validator: EventValidator
var _ratings: RatingService
var _quests: _QuestService
var _combat_service: CombatService


static func _active_l10n_provider(loc: Variant = null) -> Object:
	if loc is Object and loc != null:
		return loc as Object
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object:
			return inst as Object
	return null


func _init(
	gd: GameData,
	db: WorldDB,
	builds: BuildGenerator,
	items: ItemFactory,
	market: Market,
	sect_members: SectMembers,
	resolver: EventResolver,
	templates: EventTemplateSource,
	validator: EventValidator,
	ratings: RatingService = null,
	quests: _QuestService = null
) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_items = items
	_market = market
	_sect_members = sect_members
	_resolver = resolver
	_templates = templates
	_validator = validator
	_ratings = ratings
	_quests = quests


# --- Read-Only Menu Query (ADR-0006 decision 1: never writes) ---------------------------------------------------------


## Returns the grouped, read-only list of verbs for [param npc_id] (never mutates [member _db], [param player],
## or RNG). Filters bond verbs out when [method Ties.enabled] is false (AC-NI-20) and trait verbs by
## [method NpcTraits.available_verbs].
func list_verbs(
	player: Character,
	player_sheet: StatSheet,
	npc_id: String,
	season_now: int,
	year_now: int,
	season_time_used: float,
	event_waiting: bool,
	knowledge: MapKnowledge = null,
	mercy_waiting: bool = false
) -> Array:
	var npc: Dictionary = _db.get_record("people", npc_id)
	if (
		npc.is_empty()
		or not bool(npc.get("alive", false))
		or bool(npc.get("is_player", false))
		or bool(npc.get("is_beast", false))
		or str(npc.get("location_id", "")) != player.location_id
	):
		return []
	var max_per_season: int = int(InteractionRules.knobs(_gd).get("interactions_per_person_per_season", 2))
	var meta: Dictionary = _peek_meta(npc, season_now, year_now)
	var season_count: int = int(meta.season_count)
	var player_rec: Dictionary = _player_dict(player)
	var has_traits: bool = _gd.registry.has_file(NpcTraits.FILE)
	var avail_traits: Array = (
		NpcTraits.available_verbs(_gd, player_rec, npc, InteractionRules.trait_verb_defs(_gd)) if has_traits else []
	)
	var req_ctx := {
		"has_open_obligation": not open_obligations(player.id, npc_id, season_now).is_empty(),
		"has_known_other": not _known_others(player, npc_id).is_empty()
	}
	var sect_st: float = _sect_standing(player, npc)
	var trait_cat: Dictionary = NpcTraits.catalogue(_gd).by_id if has_traits else {}
	var out: Array = []

	for raw_v in InteractionRules.verbs(_gd):
		if not (raw_v is Dictionary):
			continue
		var v: Dictionary = raw_v as Dictionary
		var vid: String = str(v.get("id", ""))
		var grp: String = str(v.get("group", "social"))
		var thook: String = str(v.get("trait_hook", ""))
		if (thook != "" and not avail_traits.has(vid)) or (grp == "bond" and not Ties.enabled(_gd)):
			continue

		var req: Dictionary = InteractionRules.check_requirements(_gd, _db, v, player, npc, req_ctx)
		var greyed: bool = false
		var grey_reason: String = ""
		var grey_reason_items: Array = []
		if not bool(req.ok):
			if (
				not bool(req.get("structural_block", false))
				and bool(v.get("show_greyed_on_req_fail", false))
				and bool(npc.get("met_player", false))
			):
				greyed = true
				grey_reason = str(req.reason)
				grey_reason_items = Array(req.get("reason_items", [])).duplicate(true)
			else:
				continue

		var v_time: float = float(v.get("time", 0.0))
		var cd_left: int = maxi(0, int(Dictionary(meta.get("cooldowns", {})).get(vid, 0)) - season_now)
		var sc: Dictionary = InteractionRules.acceptance_score(
			_gd, _db, v, player, player_sheet, npc, sect_st, _extra_score_mods(vid, player.id, npc), "", season_now
		)
		var always_acc: bool = bool(v.get("always_accept", false))
		var will_acc: bool = true if always_acc else bool(sc.accept)
		var disabled: bool = greyed
		var disabled_reason: String = grey_reason
		var disabled_reason_items: Array = grey_reason_items.duplicate(true)

		if not disabled:
			if not bool(v.get("bypass_season_limit", false)) and season_count >= max_per_season:
				disabled = true
				disabled_reason = "Season limit reached (%d/%d)." % [season_count, max_per_season]
				disabled_reason_items = [
					{"code": "season_limit", "params": {"used": season_count, "max": max_per_season}}
				]
			elif cd_left > 0:
				disabled = true
				disabled_reason = "Cooldown: %d season(s)." % cd_left
				disabled_reason_items = [{"code": "cooldown", "params": {"seasons": cd_left}}]
			elif vid == "teach" and int(meta.get("teach_year", -9999)) == year_now:
				disabled = true
				disabled_reason = "Already taught you this year."
				disabled_reason_items = [{"code": "teach_yearly_limit", "params": {}}]
			elif mercy_waiting:
				disabled = true
				disabled_reason = "A mercy decision is waiting."
				disabled_reason_items = [{"code": "mercy_waiting", "params": {}}]
			elif v_time > 0.0 and event_waiting:
				disabled = true
				disabled_reason = "An event is waiting."
				disabled_reason_items = [{"code": "event_waiting", "params": {}}]
			elif v_time > 0.0 and not InteractionRules.has_focus_time(season_time_used, v_time):
				disabled = true
				disabled_reason = "Not enough focus time left this season."
				disabled_reason_items = [{"code": "not_enough_focus", "params": {}}]

		var loan_max_v: int = InteractionRules.loan_cap(_gd, npc) if vid == "help" else 0
		var wager_max_v: int = InteractionRules.wager_cap(_gd, player, npc) if vid == "wager" else 0
		if (
			(vid == "wager" and wager_max_v <= 0)
			or (
				vid == "trade"
				and (
					InteractionRules.band_rank(InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0))))
					< InteractionRules.band_rank("neutral")
				)
			)
		):
			will_acc = false

		var f7: Dictionary = InteractionRules.f7_trait_conflict(
			_gd, player_rec, Array(v.get("tags", [])), player.heart_demon_used
		)
		var f7_warn: String = (
			"Against trait: +%.0f tâm ma" % float(f7.tam_ma_raw)
			if int(f7.n_against) > 0 and float(f7.tam_ma_raw) > 0.0
			else ""
		)
		var threat_p: float = (
			float(InteractionRules.threat_chance(_gd, _player_win_share(player, player_sheet, npc), npc).p)
			if vid == "threaten"
			else -1.0
		)
		var src_trait: String = str(v.get("source_trait", ""))
		var src_tname: String = (
			str(Dictionary(trait_cat.get(src_trait, {})).get("name", src_trait)) if src_trait != "" else ""
		)

		(
			out
			. append(
				{
					"id": vid,
					"name": str(v.get("name", vid)),
					"name_vi": str(v.get("name_vi", vid)),
					"group": grp,
					"trait_hook": thook,
					"source_trait": src_trait,
					"source_trait_name": src_tname,
					"side": str(v.get("side", "")),
					"time": v_time,
					"cooldown_left": cd_left,
					"shown": true,
					"greyed": greyed,
					"grey_reason": grey_reason,
					"grey_reason_items": grey_reason_items,
					"disabled": disabled,
					"disabled_reason": disabled_reason,
					"disabled_reason_items": disabled_reason_items,
					"reason_items": grey_reason_items if greyed else disabled_reason_items,
					"will_accept": will_acc,
					"always_accept": always_acc,
					"score": float(sc.score),
					"score_parts": sc.parts,
					"confirm": bool(v.get("confirm", false)),
					"param_kind": str(v.get("param_kind", "")),
					"f7_warning": f7_warn,
					"threat_chance": threat_p,
					"loan_max": loan_max_v,
					"wager_max": wager_max_v,
					"options": _verb_options(vid, player, player_sheet, npc, season_now, knowledge),
				}
			)
		)
	# FP-71: dynamically expose "Call in favour" when this NPC owes the player a sworn-sibling favour,
	# gratitude debt, or mercy obligation (uses npc_relationships.json favour_call_seasons cooldown).
	if bool(npc.get("met_player", false)):
		var favours: Array = callable_favours(player.id, npc_id, season_now)
		if not favours.is_empty():
			var cf_cd: int = maxi(0, int(Dictionary(meta.get("cooldowns", {})).get("call_favour", 0)) - season_now)
			var cf_disabled: bool = false
			var cf_reason: String = ""
			var cf_reason_items: Array = []
			if season_count >= max_per_season:
				cf_disabled = true
				cf_reason = "Season limit reached (%d/%d)." % [season_count, max_per_season]
				cf_reason_items = [{"code": "season_limit", "params": {"used": season_count, "max": max_per_season}}]
			elif cf_cd > 0:
				cf_disabled = true
				cf_reason = "Cooldown: %d season(s)." % cf_cd
				cf_reason_items = [{"code": "cooldown", "params": {"seasons": cf_cd}}]
			elif mercy_waiting:
				cf_disabled = true
				cf_reason = "A mercy decision is waiting."
				cf_reason_items = [{"code": "mercy_waiting", "params": {}}]
			out.append(
				{
					"id": "call_favour",
					"name": "Call in favour",
					"name_vi": "Đòi ân tình",
					"group": "favour",
					"trait_hook": "",
					"source_trait": "",
					"source_trait_name": "",
					"side": "",
					"time": 0.0,
					"cooldown_left": cf_cd,
					"shown": true,
					"greyed": false,
					"grey_reason": "",
					"grey_reason_items": [],
					"disabled": cf_disabled,
					"disabled_reason": cf_reason,
					"disabled_reason_items": cf_reason_items,
					"reason_items": cf_reason_items,
					"will_accept": true,
					"always_accept": true,
					"score": 100.0,
					"score_parts": [],
					"confirm": true,
					"param_kind": "call_favour",
					"f7_warning": "",
					"threat_chance": -1.0,
					"loan_max": 0,
					"wager_max": 0,
					"options": _call_favour_options(player, npc, favours),
				}
			)
	return out


## Returns the player's interaction count used this season with [param npc_id] (read-only).
func interactions_used_this_season(npc_id: String, season_now: int) -> int:
	var npc: Dictionary = _db.get_record("people", npc_id)
	return 0 if npc.is_empty() else int(_peek_meta(npc, season_now, 0).season_count)


## Returns all open or overdue obligations the player owes [param npc_id] (loans, favours, gratitude debts).
func open_obligations(player_id: String, npc_id: String, season_now: int) -> Array:
	var out: Array = []
	for loan in loans_of(_db, player_id, npc_id):
		if str(loan.get("status", "")) in ["open", "overdue"]:
			(
				out
				. append(
					{
						"id": "loan:" + str(loan.id),
						"kind": "loan",
						"loan_id": str(loan.id),
						"amount": int(loan.amount),
						"due_season": int(loan.due_season),
						"status": str(loan.status),
						"label":
						(
							"Repay loan (%d linh thạch%s)"
							% [int(loan.amount), ", OVERDUE" if str(loan.status) == "overdue" else ""]
						),
					}
				)
			)
	if Ties.enabled(_gd):
		var rec: Dictionary = _db.tie_between(player_id, npc_id)
		if not rec.is_empty():
			if str(rec.get("favour", "")) == player_id:
				var fcost: int = Ties.favour_cost(_gd, int(_db.get_record("people", npc_id).get("realm_index", 0)))
				out.append(
					{
						"id": "favour",
						"kind": "favour",
						"amount": fcost,
						"label": "Clear sworn sibling favour (%d linh thạch)" % fcost
					}
				)
			var debt: Dictionary = Dictionary(rec.get("debt", {}))
			if (
				not debt.is_empty()
				and str(debt.get("debtor", "")) == player_id
				and Ties.debt_s(Ties.cfg(_gd), rec, season_now) > 0
			):
				out.append(
					{
						"id": "debt",
						"kind": "debt",
						"strength": Ties.debt_s(Ties.cfg(_gd), rec, season_now),
						"label": "Repay debt of gratitude (ân tình)"
					}
				)
	return out


## Returns the configured favour call-in cooldown in seasons from [code]npc_relationships.json[/code]
## ([code]favour_call_seasons[/code], default 4; FP-71).
func favour_call_cooldown_seasons() -> int:
	return maxi(1, int(Ties.cfg(_gd).get("favour_call_seasons", 4)))


## Returns all open favours or gratitude debts [param npc_id] currently owes [param player_id]
## (sworn sibling favour, gratitude debt, or mercy owed; read-only; FP-71).
func callable_favours(player_id: String, npc_id: String, season_now: int) -> Array:
	var out: Array = []
	if _db == null or player_id == "" or npc_id == "":
		return out
	var npc: Dictionary = _db.get_record("people", npc_id)
	if npc.is_empty() or not bool(npc.get("alive", false)):
		return out
	if Ties.enabled(_gd):
		var rec: Dictionary = _db.tie_between(player_id, npc_id)
		if not rec.is_empty():
			if str(rec.get("favour", "")) == npc_id:
				out.append({"id": "favour", "kind": "favour", "label": "Sworn sibling favour owed"})
			var debt: Dictionary = Dictionary(rec.get("debt", {}))
			if (
				not debt.is_empty()
				and str(debt.get("debtor", "")) == npc_id
				and Ties.debt_s(Ties.cfg(_gd), rec, season_now) > 0
			):
				out.append(
					{
						"id": "debt",
						"kind": "debt",
						"strength": Ties.debt_s(Ties.cfg(_gd), rec, season_now),
						"label": "Debt of gratitude (ân tình) owed",
					}
				)
	var flags: Dictionary = InteractionRules.npc_flags(npc)
	if flags.has("spared_by") and not (typeof(flags["spared_by"]) == TYPE_BOOL and not bool(flags["spared_by"])):
		out.append({"id": "spared", "kind": "spared", "label": "Life-sparing mercy owed"})
	return out


func _call_favour_options(player: Character, npc: Dictionary, favours: Array) -> Array:
	var opts: Array = [
		{"id": "insight", "label": "Cultivation guidance (+15% speed next season, -3 tâm ma)"},
		{"id": "trade_boon", "label": "Favoured trade & clan backing (discount + +10 Help/Trade)"},
		{"id": "guide", "label": "Reveal a local route"},
	]
	if str(npc.get("sect_id", "")) != "" and player.sect_id != str(npc.get("sect_id", "")):
		opts.insert(0, {"id": "sect_intro", "label": "Sect introduction (+15 standing)"})
	for opt in opts:
		opt["favours"] = favours
	return opts


func _synthetic_call_favour_verb() -> Dictionary:
	return {
		"id": "call_favour",
		"name": "Call in favour",
		"name_vi": "Đòi ân tình",
		"group": "favour",
		"trait_hook": "",
		"source_trait": "",
		"side": "",
		"time": 0.0,
		"cooldown": favour_call_cooldown_seasons(),
		"always_accept": true,
		"bypass_season_limit": false,
		"confirm": true,
		"param_kind": "call_favour",
		"tags": ["pragmatic"],
		"requirements": [{"type": "met"}],
	}


# --- Stateful Execution -----------------------------------------------------------------------------------------------


## Executes interaction [param verb_id] between [param session]'s player and [param npc_id] with optional
## [param params]. Returns [code]{ok, accepted, verb_id, npc_id, reply, voice_meta, effect_lines, lines,
## attitude_before, attitude_after, band, season_time_used, scene_started, ...}[/code].
func execute(session: GameSession, npc_id: String, verb_id: String, params: Dictionary = {}) -> Dictionary:
	var player: Character = session.player
	var npc: Dictionary = _db.get_record("people", npc_id)
	if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)):
		return {"ok": false, "lines": ["No living person %s." % npc_id]}
	var npc_name: String = str(npc.get("name", npc_id))
	if str(npc.get("location_id", "")) != player.location_id:
		var allow_remote_overdue_repay: bool = (
			verb_id == "repay" and InteractionRules.npc_flags(npc).has("owes_loan_overdue")
		)
		if not allow_remote_overdue_repay:
			return {"ok": false, "lines": ["%s is not here." % npc_name]}
	if bool(npc.get("is_beast", false)):
		return {"ok": false, "beast": true, "lines": ["%s only growls." % npc_name]}

	var verb: Dictionary = (
		_synthetic_call_favour_verb() if verb_id == "call_favour" else InteractionRules.verb_def(_gd, verb_id)
	)
	if verb.is_empty():
		return {"ok": false, "lines": ["Unknown interaction '%s'." % verb_id]}
	var vname: String = str(verb.name)
	var player_rec: Dictionary = _player_dict(player)
	if not InteractionRules.check_trait_side(_gd, player_rec, npc, verb):
		return {"ok": false, "reason": "trait_hook_locked", "lines": ["Cannot use %s with %s." % [vname, npc_name]]}

	var season_now: int = session.season_index()
	var year_now: int = session.year
	var v_time: float = float(verb.get("time", 0.0))
	if session.has_pending_mercy():
		return {
			"ok": false,
			"reason": "event_waiting",
			"lines": ["A mercy decision is waiting: cannot interact with %s." % npc_name]
		}
	if v_time > 0.0 and session.has_pending_event():
		return {
			"ok": false,
			"reason": "event_waiting",
			"lines": ["An event is waiting: cannot spend season time on %s." % vname]
		}
	if v_time > 0.0 and not InteractionRules.has_focus_time(session.season_time_used, v_time):
		return {
			"ok": false,
			"reason": "insufficient_focus_time",
			"lines":
			[
				(
					"Not enough of the season left for %s (needs %.2f, %.2f left)."
					% [vname, v_time, maxf(0.0, 1.0 - session.season_time_used)]
				)
			]
		}

	var max_per_season: int = int(InteractionRules.knobs(_gd).get("interactions_per_person_per_season", 2))
	var meta: Dictionary = _peek_meta(npc, season_now, year_now)
	if not bool(verb.get("bypass_season_limit", false)) and int(meta.season_count) >= max_per_season:
		return {
			"ok": false,
			"limit_reached": true,
			"reason": "season_limit",
			"lines":
			[
				(
					"%s has no more time for you this season (%d / %d interactions limit)."
					% [npc_name, int(meta.season_count), max_per_season]
				)
			]
		}

	var cd_until: int = int(Dictionary(meta.get("cooldowns", {})).get(verb_id, 0))
	if cd_until > season_now:
		return {
			"ok": false,
			"reason": "cooldown",
			"cooldown_left": cd_until - season_now,
			"lines": ["%s is on cooldown with %s (%d season(s) left)." % [vname, npc_name, cd_until - season_now]]
		}
	if verb_id == "teach" and int(meta.get("teach_year", -9999)) == year_now:
		return {
			"ok": false,
			"reason": "teach_yearly_limit",
			"lines": ["%s has already taught you this year (one lesson per teacher per year)." % npc_name]
		}

	var req_ctx := {
		"has_open_obligation": not open_obligations(player.id, npc_id, season_now).is_empty(),
		"has_known_other": not _known_others(player, npc_id).is_empty()
	}
	var req: Dictionary = InteractionRules.check_requirements(_gd, _db, verb, player, npc, req_ctx)
	if not bool(req.ok):
		var req_items: Array = Array(req.get("reason_items", [])).duplicate(true)
		var l_prov: Object = _active_l10n_provider(params.get("loc", null))
		var loc_reason: String = (
			InteractionRules.localized_reasons(req_items, l_prov) if not req_items.is_empty() else str(req.reason)
		)
		return {
			"ok": false,
			"structural_block": bool(req.get("structural_block", false)),
			"reason": str(req.reason),
			"reason_items": req_items,
			"lines": ["Cannot %s: %s" % [vname, loc_reason]]
		}

	var sh: StatSheet = session.sheet()
	var pr: float = sh.effective("mi_luc", player) - 50.0
	var att_before: int = int(npc.get("attitude", 0))
	var pre_bond_row: String = ""
	if verb_id == "dao_lu":
		var pre_band_b: String = DialogueVoice.attitude_band(_gd, att_before)
		var pre_tone_b: String = DialogueVoice.tone_of(_gd, npc, params.get("raw_lines", null))
		var pre_sen_b: String = DialogueVoice.seniority_of(_gd, _db, npc, player_rec)
		pre_bond_row = DialogueVoice.address_row_id(_db, npc, player_rec, pre_band_b, pre_tone_b, pre_sen_b)
	var effect_lines: Array = []

	# F7: acting against the player's own traits incurs heart demon (never disables the verb, Rule 7 / AC-NI-07).
	var f7: Dictionary = InteractionRules.f7_trait_conflict(
		_gd, player_rec, Array(verb.get("tags", [])), player.heart_demon_used
	)
	var f7_applied: float = 0.0
	if int(f7.n_against) > 0 and float(f7.tam_ma_raw) > 0.0:
		f7_applied = CharacterRules.add_tam_ma(player, _gd, sh, float(f7.tam_ma_raw))
		player.heart_demon_used += float(f7.tam_ma_raw)
		effect_lines.append("Against your trait: tâm ma %+.1f (now %.0f)" % [f7_applied, player.tam_ma])

	var exec_res: Dictionary
	match verb_id:
		"greet":
			exec_res = _exec_greet(session, npc, sh, pr, season_now, year_now, effect_lines)
		"news":
			exec_res = _exec_news(session, npc, verb, sh, season_now, year_now, params, effect_lines)
		"about":
			exec_res = _exec_about(session, npc, verb, sh, season_now, year_now, params, effect_lines)
		"gift":
			exec_res = _exec_gift(session, npc, verb, sh, pr, season_now, year_now, params, effect_lines)
		"work":
			exec_res = _exec_work(session, npc, verb, sh, season_now, year_now, effect_lines)
		"teach":
			exec_res = _exec_teach(session, npc, verb, sh, season_now, year_now, params, effect_lines)
		"help":
			exec_res = _exec_help(session, npc, verb, sh, season_now, year_now, params, effect_lines)
		"trade":
			exec_res = _exec_trade(session, npc, verb, sh, season_now, year_now, params, effect_lines)
		"spar", "challenge":
			exec_res = _exec_spar(session, npc, verb, sh, pr, season_now, year_now, params, effect_lines)
		"threaten":
			exec_res = _exec_threaten(session, npc, verb, sh, season_now, year_now, effect_lines)
		"provoke":
			exec_res = _exec_provoke(session, npc, verb, season_now, year_now, effect_lines)
		"declare_enmity":
			exec_res = _exec_declare_enmity(session, npc, verb, season_now, year_now, effect_lines)
		"companion", "disciple", "brotherhood", "dao_lu", "take_disciple":
			exec_res = _exec_bond(session, npc, verb, sh, pr, season_now, year_now, effect_lines)
		"repay":
			exec_res = _exec_repay(session, npc, verb, pr, season_now, year_now, params, effect_lines)
		"call_favour":
			exec_res = _exec_call_favour(session, npc, verb, sh, pr, season_now, year_now, params, effect_lines)
		_:
			exec_res = _exec_trait_verb(session, npc, verb, sh, pr, season_now, year_now, params, effect_lines)

	if not bool(exec_res.get("ok", true)):
		return exec_res

	var result_key: String = str(
		exec_res.get("result_key", "accept" if bool(exec_res.get("accepted", false)) else "refuse")
	)
	var subs: Dictionary = Dictionary(exec_res.get("subs", {}))
	var raw_lines_v: Variant = params.get("raw_lines", null)
	var voice_opts: Dictionary = (
		Dictionary(params.get("locale_opts", {})).duplicate(false)
		if params.get("locale_opts", null) is Dictionary
		else {}
	)
	var tgt_ck: String = str(exec_res.get("target_cast_key", "")).strip_edges()
	if tgt_ck != "" and not voice_opts.has("target_cast_key"):
		voice_opts["target_cast_key"] = tgt_ck
	if verb_id == "greet" and not bool(exec_res.get("first_meeting", false)):
		if not voice_opts.has("pre_attitude"):
			voice_opts["pre_attitude"] = att_before
		if not voice_opts.has("pre_band"):
			voice_opts["pre_band"] = DialogueVoice.attitude_band(_gd, att_before)
	if verb_id == "dao_lu" and pre_bond_row != "" and not voice_opts.has("pre_bond_row"):
		voice_opts["pre_bond_row"] = pre_bond_row
	var voice_verb_id: String = "help" if verb_id == "call_favour" else verb_id
	var voice: Dictionary = DialogueVoice.pick_line(
		_gd,
		_db,
		npc,
		_player_dict(player),
		voice_verb_id,
		result_key,
		subs,
		session.seed_value,
		season_now,
		raw_lines_v,
		voice_opts
	)
	var att_after: int = int(npc.get("attitude", 0))
	var scene_started: bool = bool(exec_res.get("scene_started", false))
	var lines: Array = [str(exec_res.get("scene_banner", str(voice.text))) if scene_started else str(voice.text)]
	lines.append_array(effect_lines)

	var out := {
		"ok": true,
		"accepted": bool(exec_res.get("accepted", false)),
		"verb_id": verb_id,
		"npc_id": npc_id,
		"result_key": result_key,
		"reply": str(voice.text),
		"voice_meta": voice,
		"effect_lines": effect_lines,
		"lines": lines,
		"attitude_before": att_before,
		"attitude_after": att_after,
		"band": InteractionRules.attitude_band(_gd, att_after),
		"season_time_used": session.season_time_used,
		"scene_started": scene_started,
		"f7_tam_ma": f7_applied,
	}
	for extra_k in exec_res.keys():
		if not out.has(extra_k):
			out[extra_k] = exec_res[extra_k]
	return out


# --- Base Verb Handlers -----------------------------------------------------------------------------------------------


func _exec_greet(
	session: GameSession,
	npc: Dictionary,
	_sh: StatSheet,
	pr: float,
	season_now: int,
	year_now: int,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var was_met: bool = bool(npc.get("met_player", false))
	session.meet(npc)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)

	# AC-NI-12 / AC-QS-43: complete any active visit quest stage naming this NPC (no season action spent).
	var completed_visits: Array = _finish_visit_stages(
		player, npc_id, str(npc.name), session.year, session.season, season_now, effect_lines
	)
	var result_key: String = "accept"
	if not was_met:
		result_key = "first_meeting"
		effect_lines.append(
			(
				"Met %s (attitude %d, %s)."
				% [
					str(npc.name),
					int(npc.get("attitude", 0)),
					InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0)))
				]
			)
		)
		if str(npc.get("cast_key", "")) != "":
			var meet_place: String = _place_name(player.location_id)
			_log_deed(
				session.year,
				session.season,
				"interaction_meet",
				"%s gặp gỡ %s tại %s." % [player.name, str(npc.name), meet_place],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_meet",
					"text_params": {"actor": player.name, "target": str(npc.name), "place": meet_place},
				}
			)
	else:
		var n_greet: int = int(meta.get("greet_year_count", 0))
		_apply_attitude(npc, InteractionRules.greet_delta(_gd, pr, n_greet), effect_lines)
		meta["greet_year_count"] = n_greet + 1

	npc["last_talk_season"] = season_now
	_bump_season_count(meta)

	# Rule 18 / AC-NI-25: fire an eligible authored on_talk scene (greeting gain still applies once).
	var scene := {"started": false, "banner": ""}
	if not session.has_pending_event() and not session.has_pending_mercy():
		var ctx: Dictionary = session.event_context()
		scene = _trigger_scene(
			session, _templates.generate_on_talk(ctx, npc, session.rng), ctx, npc, {}, true, "", effect_lines
		)
		# FP-01: no legacy cast scene -> raise the Event Engine on_talk hook (hook-started stories, on_talk hook
		# templates, hook-keyed follow-ups). At most one authored talk scene per NPC per season, so repeated
		# greetings cannot chain scenes.
		if not bool(scene.started) and int(npc.get("talk_scene_season", -9999)) != season_now:
			scene = _raise_on_talk_hook(session, npc, effect_lines)
	if bool(scene.started) or bool(scene.get("queued", false)):
		npc["talk_scene_season"] = season_now

	return {
		"ok": true,
		"accepted": true,
		"result_key": result_key,
		"first_meeting": not was_met,
		"completed_visits": completed_visits,
		"scene_started": scene.started,
		"scene_banner": scene.banner
	}


## Raises the [code]on_talk[/code] Event Engine hook bound to [param npc] (FP-01) and reports the scene it
## activated as [code]{started, banner}[/code], matching [method _trigger_scene]. A queued or missed hook reports
## [code]started: false[/code].
func _raise_on_talk_hook(session: GameSession, npc: Dictionary, effect_lines: Array) -> Dictionary:
	var npc_id: String = str(npc.get("id", ""))
	var has_cast: bool = str(npc.get("cast_key", "")) != ""
	var has_tie: bool = _db != null and not _db.tie_between(session.player.id, npc_id).is_empty()
	var queue_only: bool = not (has_cast or has_tie)
	var payload := {
		"other_id": npc_id,
		"npc_id": npc_id,
		"person_id": npc_id,
		"place_id": str(session.player.location_id),
		"sect_id": str(npc.get("sect_id", "")),
		# Named cast members and tied NPCs open their talk scene/story immediately on greet; generic NPCs queue
		# their hook so greeting a townsperson never hides their voiced reply or blocks follow-up verbs.
		"queue_only": queue_only,
	}
	var q_before: int = EventStore.get_queue(_db).size() if _db != null else 0
	var banner_lines: Array = session.raise_event_hook("on_talk", payload)
	if banner_lines.is_empty() or not session.has_pending_event():
		var q_after: int = EventStore.get_queue(_db).size() if _db != null else 0
		return {"started": false, "queued": q_after > q_before, "banner": ""}
	var title: String = str(session.pending_event.get("title", ""))
	effect_lines.append("Authored scene triggered: %s" % title)
	return {"started": true, "banner": "*** EVENT: %s ***" % title}


func _exec_news(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if not bool(_accept_score(verb, session.player, sh, npc, season_now).accept):
		_bump_season_count(meta)
		return {"ok": true, "accepted": false, "result_key": "refuse"}
	var shared: Dictionary = _pull_news_item(session, npc, season_now, params)
	if shared.is_empty():
		# AC-NI-08: nothing new -> neither cooldown nor per-season count is spent!
		return {"ok": true, "accepted": true, "nothing_new": true, "result_key": "nothing_new"}
	_bump_season_count(meta, "news", season_now + int(verb.get("cooldown", 1)))
	var rumour_pids: Array[String] = _stamp_rumour_seen_from_news(session, npc, shared, season_now)
	effect_lines.append(str(shared.note))
	return {
		"ok": true,
		"accepted": true,
		"nothing_new": false,
		"news_shared": shared,
		"rumour_seen_pids": rumour_pids,
		"result_key": "accept",
		"subs": {"{rumour}": str(shared.rumour)}
	}


func _exec_about(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var target_id: String = str(params.get("target_id", ""))
	if target_id == "":
		var others: Array = _known_others(player, str(npc.id))
		if not others.is_empty():
			target_id = str(others[0].id)
	var target: Dictionary = _db.get_record("people", target_id)
	if target.is_empty() or target_id == player.id or target_id == str(npc.id):
		return {"ok": false, "lines": ["No known person to ask about."]}
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if not bool(_accept_score(verb, player, sh, npc, season_now).accept):
		_bump_season_count(meta)
		return {"ok": true, "accepted": false, "result_key": "refuse", "subs": {"{target}": str(target.name)}}

	_bump_season_count(meta, "about", season_now + int(verb.get("cooldown", 1)))
	if session.knowledge != null:
		session.knowledge.mark_rumour_seen(target_id, season_now)
	var has_traits: bool = _gd.registry.has_file(NpcTraits.FILE)
	var op: float = NpcTraits.opinion(_gd, _db, npc, target) if has_traits else 0.0
	var info := {
		"id": target_id,
		"name": str(target.name),
		"realm": _gd.realm_label(int(target.get("realm_index", 0)), int(target.get("stage", 0))),
		"sect": str(_db.get_record("sects", str(target.get("sect_id", ""))).get("name", "Tán tu")),
		"place": _place_name(str(target.get("location_id", ""))),
		"traits": NpcTraits.held(target) if has_traits else [],
		"opinion": op,
	}
	effect_lines.append(
		"%s (%s, %s, at %s) — %s's opinion: %+.0f" % [info.name, info.realm, info.sect, info.place, str(npc.name), op]
	)
	return {
		"ok": true,
		"accepted": true,
		"result_key": "accept",
		"about_info": info,
		"target_cast_key": str(target.get("cast_key", "")),
		"subs": {"{target}": info.name}
	}


func _exec_gift(
	session: GameSession,
	npc: Dictionary,
	_verb: Dictionary,
	_sh: StatSheet,
	pr: float,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var stones: int = int(params.get("stones", 0))
	var item_id: String = str(params.get("item_id", ""))
	var val: int = 0
	var label: String = ""

	if item_id != "":
		var vchk: Dictionary = _validate_player_outbound_item(player, item_id, false, true)
		if not bool(vchk.ok):
			return {"ok": false, "reason": str(vchk.reason), "code": str(vchk.code), "lines": [str(vchk.message)]}
		if bool(vchk.get("is_natal", false)) and not bool(params.get("confirm_natal", false)):
			return _natal_confirm_err(
				vchk, "Confirm breaking your Natal Treasure bond to gift %s." % str(vchk.item.get("name", item_id))
			)
		var item: Dictionary = vchk.item
		val = maxi(0, _items.value_of(item))
		label = str(item.get("name", item_id))
		_give_player_item(player, item, item_id, npc_id, true)
	elif stones > 0:
		if player.linh_thach < stones:
			return {"ok": false, "lines": ["Not enough linh thạch (need %d, have %d)." % [stones, player.linh_thach]]}
		val = int(MoneyLedger.new(_db, player).transfer("player", "npc:" + npc_id, float(stones), "gift"))
		label = "%d linh thạch" % val
	elif params.has("stones") and stones == 0:
		label = "món đồ tầm thường"
	else:
		return {"ok": false, "lines": ["Specify stones or item_id to gift."]}

	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	_bump_season_count(meta)
	if val <= 0:
		effect_lines.append("Gift valued at 0: attitude unchanged.")
		return {"ok": true, "accepted": true, "result_key": "worthless", "gift_value": 0, "subs": {"{item}": label}}

	var n_gift: int = int(meta.get("gift_year_count", 0))
	_apply_attitude(npc, InteractionRules.gift_delta(_gd, val, npc, pr, n_gift), effect_lines)
	meta["gift_year_count"] = n_gift + 1
	var w_r: float = float(_gd.realm_budget(int(npc.get("realm_index", 0))).get("linh_thach_max", 80))
	if float(val) >= float(InteractionRules.knobs(_gd).get("notable_gift_share", 0.25)) * w_r:
		set_npc_flag(npc, "gifted_by", year_now)
		_log_deed(
			year_now,
			session.season,
			"interaction_gift",
			"%s tặng %s cho %s." % [player.name, label, str(npc.name)],
			[player.id, npc_id],
			[player.location_id],
			[],
			{
				"value": val,
				"text_key": "history.interaction_gift",
				"text_params": {"actor": player.name, "item": label, "target": str(npc.name)},
			}
		)
	return {"ok": true, "accepted": true, "result_key": "accept", "gift_value": val, "subs": {"{item}": label}}


func _exec_work(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	_finish_visit_stages(player, npc_id, str(npc.name), session.year, session.season, season_now, effect_lines)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if not bool(_accept_score(verb, player, sh, npc, season_now).accept):
		_bump_season_count(meta)
		return {"ok": true, "accepted": false, "result_key": "refuse"}
	var offer: Dictionary = Dictionary(npc.get("quest_offer", {}))
	if not offer.is_empty():
		_bump_season_count(meta, "work", season_now + int(verb.get("cooldown", 1)))
		effect_lines.append("Work accepted: %s" % str(offer.get("title", "task")))
		return {"ok": true, "accepted": true, "quest_offer": offer.duplicate(true), "result_key": "accept"}
	if _quests != null:
		var q_res: Dictionary = _quests.ask_for_work(
			player, sh, npc_id, session.seed_value, season_now, {"place_id": player.location_id}
		)
		if bool(q_res.get("ok", false)) and str(q_res.get("result", "")) == "offered":
			var q_offer: Dictionary = Dictionary(q_res.get("quest", {})).duplicate(true)
			_bump_season_count(meta, "work", season_now + int(verb.get("cooldown", 1)))
			effect_lines.append(
				"Quest offered: %s [%s]" % [str(q_offer.get("name", "commission")), str(q_offer.get("id", ""))]
			)
			return {"ok": true, "accepted": true, "quest_offer": q_offer, "quest": q_offer, "result_key": "accept"}
		return {
			"ok": true,
			"accepted": true,
			"no_work": true,
			"reason": str(q_res.get("reason", "")),
			"result_key": "no_work"
		}
	return {"ok": true, "accepted": true, "no_work": true, "result_key": "no_work"}


func _exec_teach(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if not bool(_accept_score(verb, player, sh, npc, season_now).accept):
		_bump_season_count(meta)
		if InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0))) == "hostile":
			_apply_attitude(npc, -2, effect_lines)
		return {"ok": true, "accepted": false, "result_key": "refuse"}

	var lesson: String = str(params.get("lesson", "insight"))
	var lesson_label: String = ""
	var granted_manual_id: String = ""
	var insight_pct: float = 0.0
	if lesson.begins_with("manual:"):
		var tid: String = lesson.trim_prefix("manual:")
		var picked: Dictionary = {}
		for e in InteractionRules.teachable_manuals(_gd, npc, player):
			if str(e.tech_id) == tid:
				picked = e
				break
		if picked.is_empty():
			return {
				"ok": false,
				"reason": "manual_not_offered",
				"lines": ["%s will not teach technique '%s'." % [str(npc.name), tid]]
			}
		granted_manual_id = _db.add("items", _make_manual_copy(picked.def, player.id))
		lesson_label = str(picked.name)
		effect_lines.append("Received manual copy: %s [%s]" % [lesson_label, granted_manual_id])
	else:
		insight_pct = InteractionRules.teaching_insight_pct(_gd, int(npc.get("realm_index", 0)), player.realm_index)
		_add_buff(player, "Thỉnh giáo: %s" % str(npc.name), "cultivation_speed_pct", insight_pct, season_now + 2)
		lesson_label = "tâm đắc tu luyện (+%d%%)" % int(roundf(insight_pct))
		effect_lines.append("Teaching insight: cultivation speed +%.0f%% next season." % insight_pct)

	_spend_focus_time(session, float(verb.get("time", 0.25)), effect_lines)
	set_npc_flag(npc, "taught", year_now)
	var taught_data: Dictionary = (
		{
			"text_key": "history.interaction_taught_manual",
			"text_params": {"actor": player.name, "lesson": lesson_label, "target": str(npc.name)},
		}
		if granted_manual_id != ""
		else {
			"text_key": "history.interaction_taught_insight",
			"text_params": {"actor": player.name, "pct": int(roundf(insight_pct)), "target": str(npc.name)},
		}
	)
	_log_deed(
		year_now,
		session.season,
		"interaction_taught",
		"%s thỉnh giáo %s từ %s." % [player.name, lesson_label, str(npc.name)],
		[player.id, npc_id],
		[player.location_id],
		[granted_manual_id] if granted_manual_id != "" else [],
		taught_data
	)
	meta["teach_year"] = year_now
	_bump_season_count(meta, "teach", season_now + int(verb.get("cooldown", 4)))
	return {
		"ok": true,
		"accepted": true,
		"result_key": "accept",
		"lesson": lesson,
		"insight_pct": insight_pct,
		"manual_id": granted_manual_id,
		"subs": {"{lesson}": lesson_label}
	}


func _exec_help(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var sub: String = str(params.get("sub", "loan"))
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if sub == "introduction" and (str(npc.get("sect_id", "")) == "" or player.sect_id == str(npc.get("sect_id", ""))):
		return {
			"ok": false,
			"reason": "invalid_introduction",
			"lines": ["%s cannot introduce you to their sect." % str(npc.name)]
		}

	var cap: int = InteractionRules.loan_cap(_gd, npc) if sub == "loan" else 0
	if sub == "loan":
		if cap <= 0:
			_bump_season_count(meta)
			effect_lines.append("%s has nothing to lend." % str(npc.name))
			return {"ok": true, "accepted": false, "reason": "nothing_to_lend", "result_key": "refuse"}
		# Close uncapped multi-NPC 0%-interest loan exploit: cap concurrent active loans and per-lender stacking.
		var max_active_loans: int = maxi(1, int(InteractionRules.knobs(_gd).get("max_active_loans", 2)))
		var active_total: int = 0
		var active_same_lender: int = 0
		for existing_l in loans_of(_db, player.id):
			var lst: String = str(existing_l.get("status", ""))
			if lst == "open" or lst == "overdue":
				active_total += 1
				if str(existing_l.get("lender_id", "")) == npc_id:
					active_same_lender += 1
		if active_same_lender > 0:
			effect_lines.append("You already owe an unpaid loan to %s." % str(npc.name))
			return {"ok": true, "accepted": false, "reason": "already_owes_lender", "result_key": "refuse"}
		if active_total >= max_active_loans:
			effect_lines.append(
				"%s declines: you already carry %d unpaid loans across the jianghu." % [str(npc.name), active_total]
			)
			return {"ok": true, "accepted": false, "reason": "active_loan_cap", "result_key": "refuse"}

	var extra_mods: Dictionary = _extra_score_mods("help", player.id, npc) if sub == "loan" else {}
	if not bool(_accept_score(verb, player, sh, npc, season_now, extra_mods, sub).accept):
		_bump_season_count(meta)
		if InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0))) == "hostile":
			_apply_attitude(npc, -3, effect_lines)
		return {"ok": true, "accepted": false, "result_key": "refuse"}

	var out_extra := {"help_sub": sub}
	match sub:
		"loan":
			var req_amt: int = int(params.get("amount", cap))
			var moved: int = int(
				MoneyLedger.new(_db, player).transfer(
					"npc:" + npc_id, "player", float(clampi(req_amt if req_amt > 0 else cap, 1, cap)), "loan"
				)
			)
			if moved <= 0:
				_bump_season_count(meta)
				return {"ok": true, "accepted": false, "reason": "nothing_to_lend", "result_key": "refuse"}
			var term: int = int(InteractionRules.knobs(_gd).get("loan_term", 8))
			var loan: Dictionary = _add_loan(npc_id, player.id, moved, season_now, season_now + term)
			set_npc_flag(npc, "owes_loan", true)
			_log_deed(
				year_now,
				session.season,
				"interaction_loan",
				"%s vay %d linh thạch từ %s." % [player.name, moved, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"loan_id": loan.id,
					"amount": moved,
					"text_key": "history.interaction_loan",
					"text_params": {"actor": player.name, "amount": moved, "target": str(npc.name)},
				}
			)
			effect_lines.append("Borrowed %d linh thạch from %s (due in %d seasons)." % [moved, str(npc.name), term])
			out_extra["loan"] = loan
			out_extra["subs"] = {"{amount}": str(moved)}
		"guide":
			var revealed: String = _reveal_unknown_place(session, npc)
			if revealed != "":
				effect_lines.append("%s guided you on the route to %s." % [str(npc.name), _place_name(revealed)])
				out_extra["guided_place_id"] = revealed
			else:
				effect_lines.append("%s shared local travel tips." % str(npc.name))
			_log_deed(
				year_now,
				session.season,
				"interaction_guide",
				"%s được %s chỉ đường." % [player.name, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_guide",
					"text_params": {"actor": player.name, "target": str(npc.name)},
				}
			)
		"introduction":
			var sid: String = str(npc.sect_id)
			var gain: float = _sect_members.change_standing(sid, player.id, 10.0)
			var sname: String = str(_db.get_record("sects", sid).get("name", sid))
			effect_lines.append("%s introduced you to %s: standing %+.1f." % [str(npc.name), sname, gain])
			_log_deed(
				year_now,
				session.season,
				"interaction_sect_intro",
				"%s tiến cử %s với %s." % [str(npc.name), player.name, sname],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_sect_intro",
					"text_params": {"actor": player.name, "target": str(npc.name), "sect": sname},
				}
			)
			out_extra["standing_gain"] = gain
		_:
			return {"ok": false, "lines": ["Unknown help kind '%s'." % sub]}

	_bump_season_count(meta, "help", season_now + int(verb.get("cooldown", 2)))
	out_extra["ok"] = true
	out_extra["accepted"] = true
	out_extra["result_key"] = "accept"
	return out_extra


func _exec_trade(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var cur_band: String = InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0)))
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if (
		not bool(_accept_score(verb, player, sh, npc, season_now).accept)
		or InteractionRules.band_rank(cur_band) < InteractionRules.band_rank("neutral")
	):
		_bump_season_count(meta)
		return {"ok": true, "accepted": false, "result_key": "refuse"}

	var offers: Dictionary = npc_trade_and_barter_offers(npc)
	var offer: Dictionary = offers.trade
	var haggled: bool = _is_haggled(npc, season_now)
	var action: String = str(params.get("trade_action", "browse"))
	var trade_out := {"offer": offer, "barter_offer": offers.barter, "haggled": haggled}

	if action == "barter":
		var p_ids: Array = Array(params.get("player_ids", []))
		var n_ids: Array = Array(params.get("npc_ids", []))
		for raw_nid in n_ids:
			var nid_chk: String = str(raw_nid)
			if Market.is_npc_protected_item(npc, nid_chk):
				return {
					"ok": false,
					"reason": "npc_equipped_item",
					"code": "npc_equipped_item",
					"lines": ["%s will not trade equipped or pouch items (#30 Rule 9)." % str(npc.name)]
				}
			var nit_chk: Dictionary = _db.get_record("items", nid_chk)
			if not nit_chk.is_empty() and Market.is_npc_trade_banned(nit_chk):
				return {
					"ok": false,
					"reason": "npc_trade_banned",
					"code": "npc_trade_banned",
					"lines": ["Shelf-protected Rule 18 par manuals cannot be bartered with NPCs."]
				}
		for raw_pid in p_ids:
			var pit_chk: Dictionary = _db.get_record("items", str(raw_pid))
			if not pit_chk.is_empty() and Market.is_npc_trade_banned(pit_chk):
				return {
					"ok": false,
					"reason": "npc_trade_banned",
					"code": "npc_trade_banned",
					"lines": ["Shelf-protected Rule 18 par manuals cannot be bartered with NPCs."]
				}
		var br: Dictionary = _MarketBarter.commit_barter(
			_gd,
			_db,
			player,
			npc_id,
			p_ids,
			n_ids,
			str(params.get("boot_dir", "")),
			int(params.get("boot_amt", 0)),
			year_now,
			session.season,
			session.seed_value,
			params.get("confirmed", true),
			_builds
		)
		if not bool(br.get("ok", false)):
			var fail_out: Dictionary = br.duplicate(true)
			fail_out["lines"] = [str(br.get("message", "Barter refused."))]
			return fail_out
		if (
			_builds != null
			and not Array(br.get("npc_equipped_ids", [])).is_empty()
			and int(npc.get("realm_index", 0)) >= 2
			and str(npc.get("natal_item_id", "")) != ""
		):
			BuildGenerator.sync_natal_pause(_db, _gd, _builds.dao_do_tree(), npc_id, season_now)
		effect_lines.append(str(br.get("message", "Completed Tier-2 Barter with %s." % str(npc.name))))
		trade_out["barter"] = br
		for k_arr in ["given_ids", "received_ids", "npc_equipped_ids", "leak_ids"]:
			trade_out[k_arr] = Array(br.get(k_arr, []))
		trade_out["player_boot"] = int(br.get("player_boot", 0))
		trade_out["npc_boot"] = int(br.get("npc_boot", 0))
	elif action == "buy":
		var item_id: String = str(params.get("item_id", ""))
		if Market.is_npc_protected_item(npc, item_id):
			return {
				"ok": false,
				"reason": "npc_equipped_item",
				"code": "npc_equipped_item",
				"lines": ["%s will not trade equipped or pouch items (#30 Rule 9)." % str(npc.name)]
			}
		var found: Dictionary = {}
		for it in offer.shown:
			if str(it.id) == item_id:
				found = it
				break
		if found.is_empty():
			return {"ok": false, "lines": ["That item is not available for trade."]}
		if Market.is_npc_trade_banned(found):
			return {"ok": false, "reason": "npc_trade_banned", "lines": ["That item cannot be traded."]}
		if _MarketAppraisal.is_non_fungible(_gd, found):
			return {
				"ok": false, "reason": "use_barter_for_tier2", "lines": ["Tier-2 treasures require Direct NPC Barter."]
			}
		var add_w: int = Market.item_weight_unit(_gd, found)
		if add_w > 0 and Market.cargo_weight(_gd, _db, player.id) + add_w > Market.cargo_capacity(_gd, _db, player.id):
			return {
				"ok": false,
				"reason": "cargo_full",
				"code": "cargo_full",
				"lines": ["Not enough carry capacity for %s." % str(found.name)]
			}
		var prices: Dictionary = _market.npc_trade_prices(player, sh, found, player.location_id, haggled)
		var price: int = int(prices.buy)
		if player.linh_thach < price:
			return {
				"ok": false,
				"reason": "insufficient_stones",
				"lines": ["%s costs %d linh thạch; you have %d." % [str(found.name), price, player.linh_thach]]
			}
		MoneyLedger.new(_db, player).transfer("player", "npc:" + npc_id, float(price), "npc_trade")
		var moved_id: String = _transfer_single_item(found, player.id)
		effect_lines.append("Bought %s from %s for %d linh thạch." % [str(found.name), str(npc.name), price])
		trade_out["price"] = price
		trade_out["item_id"] = moved_id
		trade_out["haggle_exempt"] = bool(prices.get("exempt", false))
	elif action == "sell":
		var item_id: String = str(params.get("item_id", ""))
		var vchk: Dictionary = _market.validate_outbound_item(player, player.location_id, item_id, false)
		if not bool(vchk.ok):
			return {"ok": false, "reason": str(vchk.reason), "code": str(vchk.code), "lines": [str(vchk.message)]}
		var item: Dictionary = vchk.item
		if Market.is_npc_trade_banned(item):
			return {
				"ok": false,
				"reason": "npc_trade_banned",
				"code": "npc_trade_banned",
				"lines": ["NPCs cannot acquire shelf-protected Rule 18 par manuals."]
			}
		if _MarketAppraisal.is_non_fungible(_gd, item):
			return {
				"ok": false, "reason": "use_barter_for_tier2", "lines": ["Tier-2 treasures require Direct NPC Barter."]
			}
		if bool(vchk.get("is_natal", false)) and not bool(params.get("confirm_natal", true)):
			return _natal_confirm_err(vchk, "Confirm breaking your Natal Treasure bond to trade %s." % str(item.name))
		var prices: Dictionary = _market.npc_trade_prices(player, sh, item, player.location_id, haggled)
		var price: int = int(prices.sell)
		_db.sync_purse(npc_id)
		if int(floorf(float(npc.get("linh_thach", 0.0)))) < price:
			return {
				"ok": false,
				"reason": "npc_insufficient_stones",
				"lines": ["%s cannot afford %d linh thạch." % [str(npc.name), price]]
			}
		MoneyLedger.new(_db, player).transfer("npc:" + npc_id, "player", float(price), "npc_trade")
		_give_player_item(player, item, item_id, npc_id, false)
		effect_lines.append("Sold %s to %s for %d linh thạch." % [str(item.name), str(npc.name), price])
		trade_out["price"] = price
		trade_out["item_id"] = item_id
		trade_out["haggle_exempt"] = bool(prices.get("exempt", false))

	_bump_season_count(meta)
	trade_out["ok"] = true
	trade_out["accepted"] = true
	trade_out["result_key"] = "accept"
	return trade_out


func _exec_spar(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	pr: float,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var vid: String = str(verb.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if not bool(_accept_score(verb, player, sh, npc, season_now).accept):
		if session != null and session.has_method(&"clear_fight_prep"):
			session.clear_fight_prep()
		_bump_season_count(meta)
		_apply_refuse_effects(npc, verb, effect_lines)
		return {"ok": true, "accepted": false, "result_key": "refuse"}

	var fx: Dictionary = _first_effect(verb, "run_spar")
	var vit_loss: float = (
		(float(_gd.session().mission.injury_khi_huyet_loss_pct) / 100.0)
		* float(fx.get("loss_share", InteractionRules.knobs(_gd).get("spar_loss_share", 0.50)))
	)
	var vit_floor: float = float(_gd.breakthrough_rules().vitality_floor)
	var enemy: Character = Character.from_dict(npc)
	var enemy_sheet: StatSheet = _builds.sheet_of(enemy)
	var player_won: bool = false
	var rated: bool = false
	var fight_res: FightResult = null
	var spar_fight_view: Dictionary = {}
	var belt_pill_used: Dictionary = {}

	var fp_a: Dictionary = (
		session._effective_fight_prep("foreseen")
		if (session != null and session.has_method(&"_effective_fight_prep"))
		else {}
	)
	if params.get("fight_prep", null) is Dictionary:
		for fk in (params["fight_prep"] as Dictionary).keys():
			fp_a[fk] = (params["fight_prep"] as Dictionary)[fk]
	fp_a["situation"] = "foreseen"
	if session != null and session.resolver != null and session.resolver.has_method(&"_compile_fight_prep_for"):
		fp_a = Dictionary(
			session.resolver.call(&"_compile_fight_prep_for", player, FightRequest.Situation.FORESEEN, {"fight_prep": fp_a})
		)

	if bool(_gd.combat().get("fight_engine", {}).get("enabled", false)):
		var errors: Array = []
		var req := FightRequest.new()
		req.situation = FightRequest.Situation.FORESEEN
		req.a = FighterCompiler.compile(player, _gd, _db, sh, [], errors, fp_a)
		req.b = FighterCompiler.compile(enemy, _gd, _db, enemy_sheet, [], errors, {"situation": "foreseen"})
		if req.a != null and req.b != null:
			var fuel_due: Array = []
			var diag_a: Dictionary = Diagrams.compile_for_info(_gd, _db, player, req.a, sh, req.situation, -1, fuel_due)
			var diag_b: Dictionary = Diagrams.compile_for_info(_gd, _db, enemy, req.b, enemy_sheet, req.situation, -1, fuel_due)
			req.fight_seed = (
				_ratings.event_fight_seed(player.id, npc_id, session.seed_value, season_now)
				if _ratings != null and _ratings.enabled()
				else session.rng.randi()
			)
			req.log_enabled = true
			if _combat_service == null:
				_combat_service = CombatService.new(CombatConstants.from_game_data(_gd))
			fight_res = _combat_service.resolve(req)
			if fight_res != null:
				# Non-real spar/challenge: intentionally do NOT write back Character.fight_meters (Playing Past the Break).
				for due in fuel_due:
					Diagrams.pay_fuel(_db, due[0], int(due[1]))
				if session != null and session.resolver != null and session.resolver.has_method(&"_settle_combat_belt_pill"):
					belt_pill_used = Dictionary(
						session.resolver.call(&"_settle_combat_belt_pill", player, sh, fight_res, fp_a)
					)
				var spar_snap := {
					"result": fight_res,
					"a_char": player,
					"b_char": enemy,
					"a_profile": req.a,
					"b_profile": req.b,
					"a_sheet": sh,
					"b_sheet": enemy_sheet,
					"fight_prep_a": fp_a.duplicate(true),
					"diagram_a": diag_a.duplicate(true),
					"diagram_b": diag_b.duplicate(true),
					"situation": "foreseen",
					"situation_raw": "foreseen",
					"blind": false,
					"names": [player.name, enemy.name],
					"belt_pill_used": belt_pill_used.duplicate(true),
				}
				spar_fight_view = GameQuery.fight_view_from_snapshot(session, spar_snap)
				var code: String = fight_res.win_code()
				player_won = (code == "A")
				if _ratings != null and _ratings.enabled():
					_ratings.apply_fight(
						_ratings.ensure(player), _ratings.refresh_person(npc), {"A": 1.0, "B": 0.0}.get(code, 0.5)
					)
					rated = true
	if session != null and session.has_method(&"clear_fight_prep"):
		session.clear_fight_prep()

	if fight_res == null:
		var duel: Dictionary = CombatPower.duel(
			CombatPower.compute(player, _gd, _db, sh).total,
			_builds.power_of(enemy),
			sh.effective("khi_van", player),
			float(enemy.base_stat("khi_van")),
			_gd,
			session.rng
		)
		player_won = bool(duel.win)
		if _ratings != null and _ratings.enabled():
			_ratings.apply_fight(_ratings.ensure(player), _ratings.refresh_person(npc), 1.0 if player_won else 0.0)
			rated = true

	# AC-NI-17: non-lethal (neither dies); loser takes spar_loss_share (0.5) of normal vitality loss.
	if player_won:
		npc["vitality"] = maxf(float(npc.get("vitality", 1.0)) - vit_loss, vit_floor)
	else:
		player.vitality = maxf(player.vitality - vit_loss, vit_floor)
	player.alive = true
	npc["alive"] = true

	var held: Array = _held_traits(npc)
	var att_base: float = float(fx.get("default_att", 2))
	if held.has("brave") or held.has("warlike") or held.has("duel_seeker"):
		att_base = float(fx.get("martial_att", 4))
	elif held.has("arrogant") and player_won and fx.has("arrogant_loss_att"):
		att_base = float(fx.get("arrogant_loss_att", -5))
	_apply_attitude(npc, InteractionRules.attitude_delta(_gd, att_base, pr), effect_lines)
	_spend_focus_time(session, float(verb.get("time", 0.10)), effect_lines)
	set_npc_flag(npc, "challenged" if vid == "challenge" else "sparred", year_now)
	var bout_key: String = (
		("history.interaction_challenge_win" if player_won else "history.interaction_challenge_lose")
		if vid == "challenge"
		else ("history.interaction_spar_win" if player_won else "history.interaction_spar_lose")
	)
	_log_deed(
		year_now,
		session.season,
		"interaction_" + vid,
		(
			"%s %s với %s (%s)."
			% [
				player.name,
				"giao đấu" if vid == "challenge" else "luận bàn",
				str(npc.name),
				"thắng" if player_won else "thua"
			]
		),
		[player.id, npc_id],
		[player.location_id],
		[],
		{
			"win": player_won,
			"text_key": bout_key,
			"text_params": {"actor": player.name, "target": str(npc.name)},
		}
	)
	_bump_season_count(meta, vid, season_now + int(verb.get("cooldown", 2)))
	var spar_line: String = ""
	var ui_dom: TranslationDomain = TranslationServer.get_or_add_domain(&"game_ui")
	if ui_dom != null:
		var raw_bout: String = String(ui_dom.translate(StringName(bout_key)))
		if raw_bout != "" and raw_bout != bout_key:
			spar_line = raw_bout.replace("{actor}", player.name).replace("{target}", str(npc.name))
	if spar_line == "":
		var is_vi: bool = TranslationServer.get_locale().to_lower().begins_with("vi")
		spar_line = (
			"%s %s với %s (%s)."
			% [
				player.name,
				"giao đấu" if vid == "challenge" else "luận bàn",
				str(npc.name),
				"thắng" if player_won else "thua",
			]
			if is_vi
			else "%s %s %s (%s)."
			% [
				player.name,
				"challenged" if vid == "challenge" else "sparred with",
				str(npc.name),
				"victory" if player_won else "defeat",
			]
		)
	effect_lines.append(spar_line)
	var spar_out := {
		"ok": true,
		"accepted": true,
		"result_key": "win" if player_won else "lose",
		"spar_result":
		{
			"win": player_won,
			"non_lethal": true,
			"situation": "foreseen",
			"loser_vitality_loss": vit_loss,
			"rated": rated
		}
	}
	if bool(spar_fight_view.get("ok", false)):
		spar_out["fight_view"] = spar_fight_view
	if not belt_pill_used.is_empty():
		spar_out["belt_pill_used"] = belt_pill_used
	return spar_out


func _exec_threaten(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	season_now: int,
	year_now: int,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	var fx: Dictionary = _first_effect(verb, "run_threat")
	var tc: Dictionary = InteractionRules.threat_chance(_gd, _player_win_share(player, sh, npc), npc)
	var succeeded: bool = session.rng.randf() < float(tc.p)

	set_npc_flag(npc, "threatened_by", year_now)
	_bump_season_count(meta, "threaten", season_now + int(verb.get("cooldown", 2)))

	if succeeded:
		_db.sync_purse(npc_id)
		var w_r: float = float(_gd.realm_budget(int(npc.get("realm_index", 0))).get("linh_thach_max", 80))
		var demand: int = mini(
			int(floorf(float(fx.get("yield_share", 0.25)) * w_r)),
			maxi(0, int(floorf(float(npc.get("linh_thach", 0.0)))))
		)
		var moved: int = (
			int(MoneyLedger.new(_db, player).transfer("npc:" + npc_id, "player", float(demand), "threat"))
			if demand > 0
			else 0
		)
		_apply_attitude(npc, int(fx.get("success_att", -25)), effect_lines)
		if Ties.enabled(_gd):
			TieTick.enqueue(
				_db,
				{
					"kind": "soft",
					"holder": npc_id,
					"other": player.id,
					"sk": "enmity",
					"delta": int(fx.get("enmity_gain", 20)),
					"deed": true,
					"cause": {"kind": "threaten"}
				}
			)
		_log_deed(
			year_now,
			session.season,
			"interaction_threaten",
			"%s uy hiếp %s đoạt %d linh thạch." % [player.name, str(npc.name), moved],
			[player.id, npc_id],
			[player.location_id],
			[],
			{
				"amount": moved,
				"text_key": "history.interaction_threaten",
				"text_params": {"actor": player.name, "target": str(npc.name), "amount": moved},
			}
		)
		effect_lines.append("Threat succeeded (%.0f%% odds): took %d linh thạch." % [float(tc.p) * 100.0, moved])
		return {
			"ok": true,
			"accepted": true,
			"result_key": "accept",
			"threat_chance": float(tc.p),
			"yielded": moved,
			"subs": {"{amount}": str(moved)}
		}

	_apply_attitude(npc, int(fx.get("fail_att", -15)), effect_lines)
	_log_deed(
		year_now,
		session.season,
		"interaction_threaten_fail",
		"%s uy hiếp %s bất thành." % [player.name, str(npc.name)],
		[player.id, npc_id],
		[player.location_id],
		[],
		{
			"text_key": "history.interaction_threaten_fail",
			"text_params": {"actor": player.name, "target": str(npc.name)},
		}
	)
	var held: Array = _held_traits(npc)
	var agg_w: float = (
		NpcTraits.choice_weight(_gd, npc, ["aggressive", "bold"], 1.0) if _gd.registry.has_file(NpcTraits.FILE) else 1.0
	)
	var ambushes: bool = (
		held.has("brave")
		or held.has("wrathful")
		or held.has("warlike")
		or agg_w >= float(fx.get("ambush_weight_min", 1.5))
	)
	var scene := {"started": false, "banner": ""}
	if ambushes and not session.has_pending_event() and not session.has_pending_mercy():
		var ctx: Dictionary = session.event_context()
		scene = _trigger_scene(
			session,
			_templates.generate_for_npc(ctx, npc, session.rng, str(fx.get("ambush_template", "threat_ambush"))),
			ctx,
			npc,
			{"situation": "ambush"},
			false,
			"%s retaliates with an ambush!" % str(npc.name),
			effect_lines
		)
	return {
		"ok": true,
		"accepted": false,
		"result_key": "ambush" if scene.started else "refuse",
		"threat_chance": float(tc.p),
		"scene_started": scene.started,
		"scene_banner": scene.banner
	}


func _exec_provoke(
	session: GameSession, npc: Dictionary, verb: Dictionary, season_now: int, year_now: int, effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	var fx: Dictionary = _first_effect(verb, "open_provoke")

	_apply_attitude(npc, -20, effect_lines)
	var place: Dictionary = _db.get_record("places", player.location_id)
	if str(npc.get("sect_id", "")) != "" and str(place.get("sect_id", "")) == str(npc.sect_id):
		var drop: float = _sect_members.change_standing(
			str(npc.sect_id), player.id, float(fx.get("sect_seat_standing", -10.0))
		)
		effect_lines.append("Provocation on sect grounds: standing %+.1f." % drop)

	var ctx: Dictionary = session.event_context()
	var scene: Dictionary = _trigger_scene(
		session,
		_templates.generate_for_npc(ctx, npc, session.rng, str(fx.get("template", "provoke_duel"))),
		ctx,
		npc,
		{"situation": "foreseen", "mercy_choice": true},
		false,
		"Foreseen duel opened with %s (mercy choice on win)." % str(npc.name),
		effect_lines
	)
	var prov_place: String = _place_name(player.location_id)
	_log_deed(
		year_now,
		session.season,
		"interaction_provoke",
		"%s khiêu khích %s tại %s." % [player.name, str(npc.name), prov_place],
		[player.id, npc_id],
		[player.location_id],
		[],
		{
			"text_key": "history.interaction_provoke",
			"text_params": {"actor": player.name, "target": str(npc.name), "place": prov_place},
		}
	)
	_bump_season_count(meta, "provoke", season_now + int(verb.get("cooldown", 2)))
	return {
		"ok": true,
		"accepted": true,
		"result_key": "accept",
		"scene_started": scene.started,
		"scene_banner": scene.banner
	}


func _exec_declare_enmity(
	session: GameSession, npc: Dictionary, verb: Dictionary, season_now: int, year_now: int, effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	var strength: int = int(_first_effect(verb, "declare_enmity").get("strength", 30))
	if Ties.enabled(_gd):
		var cause := {"deed": true, "cause": {"kind": "declare_enmity"}}
		Ties.write_soft(_gd, _db, player.id, npc_id, "enmity", strength, season_now, cause)
		Ties.write_soft(_gd, _db, npc_id, player.id, "enmity", strength, season_now, cause)
	_apply_attitude(npc, -30, effect_lines)
	_log_deed(
		year_now,
		session.season,
		"interaction_enmity",
		"%s tuyệt giao với %s." % [player.name, str(npc.name)],
		[player.id, npc_id],
		[player.location_id],
		[],
		{
			"text_key": "history.interaction_enmity",
			"text_params": {"actor": player.name, "target": str(npc.name)},
		}
	)
	_bump_season_count(meta, "declare_enmity", season_now + int(verb.get("cooldown", 4)))
	effect_lines.append("Declared enmity (+%d both ways) with %s." % [strength, str(npc.name)])
	return {"ok": true, "accepted": true, "result_key": "accept"}


func _exec_bond(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	pr: float,
	season_now: int,
	year_now: int,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var vid: String = str(verb.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	if not bool(_accept_score(verb, player, sh, npc, season_now).accept):
		_bump_season_count(meta)
		return {"ok": true, "accepted": false, "result_key": "refuse"}

	var bond_kind: String = str(_first_effect(verb, "form_bond").get("bond", ""))
	var res: Dictionary = {"ok": false, "reason": "unknown bond"}
	match bond_kind:
		"companion", "ket_nghia":
			res = Ties.add_pinned(_gd, _db, player.id, npc_id, bond_kind, season_now)
		"su_do":
			res = Ties.set_master(_gd, _db, npc_id, player.id, season_now)
			_db.mark_hook_dirty(npc_id)
			_db.mark_hook_dirty(player.id)
		"dao_lu":
			res = Ties.pin_dao_lu(_gd, _db, player.id, npc_id, season_now, false)
			if bool(res.get("ok", false)):
				player.marital_status = "married"
				_db.mark_hook_dirty(player.id)
				_db.mark_hook_dirty(npc_id)

	if not bool(res.get("ok", false)):
		return {
			"ok": false,
			"reason": str(res.get("reason", "bond failed")),
			"lines": ["Cannot form bond: %s" % str(res.get("reason", ""))]
		}
	for eff in Array(verb.get("accept_effects", [])):
		if eff is Dictionary and str((eff as Dictionary).get("type", "")) == "attitude":
			_apply_attitude(
				npc, InteractionRules.attitude_delta(_gd, float((eff as Dictionary).get("amount", 0)), pr), effect_lines
			)
	var bond_tkey: String = "history.interaction_bond"
	if bond_kind in ["companion", "ket_nghia", "su_do", "dao_lu"]:
		bond_tkey = "history.interaction_bond_" + bond_kind
	_log_deed(
		year_now,
		session.season,
		"interaction_bond_" + bond_kind,
		"%s kết %s với %s." % [player.name, bond_kind, str(npc.name)],
		[player.id, npc_id],
		[player.location_id],
		[],
		{
			"bond_kind": bond_kind,
			"text_key": bond_tkey,
			"text_params": {"actor": player.name, "target": str(npc.name)},
		}
	)
	_bump_season_count(meta, vid, season_now + int(verb.get("cooldown", 4)))
	effect_lines.append("Formed %s bond with %s." % [bond_kind, str(npc.name)])
	return {"ok": true, "accepted": true, "bond": bond_kind, "result_key": "accept"}


func _exec_repay(
	session: GameSession,
	npc: Dictionary,
	_verb: Dictionary,
	pr: float,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var obls: Array = open_obligations(player.id, npc_id, season_now)
	if obls.is_empty():
		return {"ok": false, "lines": ["No open obligation to %s." % str(npc.name)]}
	var want: String = str(params.get("obligation_id", ""))
	var picked: Dictionary = obls[0]
	if want != "":
		for o in obls:
			if str(o.id) == want or str(o.get("loan_id", "")) == want:
				picked = o
				break

	match str(picked.kind):
		"loan":
			var loan: Dictionary = _find_loan(str(picked.loan_id))
			var amt: int = int(loan.amount)
			if player.linh_thach < amt:
				return {
					"ok": false, "lines": ["Need %d linh thạch to repay loan (have %d)." % [amt, player.linh_thach]]
				}
			MoneyLedger.new(_db, player).transfer("player", "npc:" + npc_id, float(amt), "loan_repay")
			loan["status"] = "repaid"
			_cancel_loan_followups(_db, str(loan.get("id", "")))
			# Close same-season borrow-and-repay attitude-farm exploit: require min holding period & per-lender cooldown.
			var min_hold: int = maxi(1, int(InteractionRules.knobs(_gd).get("loan_min_hold_seasons", 1)))
			var held_seasons: int = season_now - int(loan.get("taken_season", season_now))
			var meta_r: Dictionary = _ensure_meta(npc, season_now, year_now)
			var repay_cd_until: int = int(meta_r.get("loan_repay_att_cd", -999999))
			if season_now < int(loan.due_season) and held_seasons >= min_hold and season_now >= repay_cd_until:
				_apply_attitude(
					npc,
					InteractionRules.attitude_delta(
						_gd, float(InteractionRules.knobs(_gd).get("loan_early_repay_att", 5)), pr
					),
					effect_lines
				)
				meta_r["loan_repay_att_cd"] = season_now + 4
			_refresh_loan_flags(_db, player.id, npc_id)
			_log_deed(
				year_now,
				session.season,
				"interaction_repay",
				"%s trả nợ %d linh thạch cho %s." % [player.name, amt, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"repay_kind": "loan",
					"amount": amt,
					"text_key": "history.interaction_repay_loan",
					"text_params": {"actor": player.name, "amount": amt, "target": str(npc.name)},
				}
			)
			effect_lines.append("Repaid loan of %d linh thạch to %s." % [amt, str(npc.name)])
		"favour":
			var fcost: int = int(picked.amount)
			if player.linh_thach < fcost:
				return {
					"ok": false, "lines": ["Need %d linh thạch to clear favour (have %d)." % [fcost, player.linh_thach]]
				}
			MoneyLedger.player_pay(_db, player, "", fcost, "favour_repay")
			var rec: Dictionary = _db.tie_between(player.id, npc_id)
			if not rec.is_empty():
				rec["favour"] = ""
				_db.put(Ties.TABLE, rec)
			_log_deed(
				year_now,
				session.season,
				"interaction_repay",
				"%s hoàn ân cho %s." % [player.name, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"repay_kind": "favour",
					"text_key": "history.interaction_repay_favour",
					"text_params": {"actor": player.name, "target": str(npc.name)},
				}
			)
			effect_lines.append("Cleared favour with %s (%d linh thạch)." % [str(npc.name), fcost])
		"debt":
			var rec: Dictionary = _db.tie_between(player.id, npc_id)
			if not rec.is_empty() and not Dictionary(rec.get("debt", {})).is_empty():
				Ties.end_part(_db, rec, "debt", "repaid", season_now, rec.debt.get("cause", {}))
				rec["debt"] = {}
				_db.put(Ties.TABLE, rec)
			_log_deed(
				year_now,
				session.season,
				"interaction_repay",
				"%s trả ân tình cho %s." % [player.name, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"repay_kind": "debt",
					"text_key": "history.interaction_repay_debt",
					"text_params": {"actor": player.name, "target": str(npc.name)},
				}
			)
			effect_lines.append("Repaid gratitude debt to %s." % str(npc.name))
	return {"ok": true, "accepted": true, "repaid": picked, "result_key": "accept"}


func _exec_call_favour(
	session: GameSession,
	npc: Dictionary,
	_verb: Dictionary,
	_sh: StatSheet,
	pr: float,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var favours: Array = callable_favours(player.id, npc_id, season_now)
	if favours.is_empty():
		return {"ok": false, "reason": "no_callable_favour", "lines": ["%s owes you no favour." % str(npc.name)]}
	var want_fav: String = str(params.get("favour_id", ""))
	var picked: Dictionary = favours[0]
	if want_fav != "":
		for fv in favours:
			if str(fv.get("id", "")) == want_fav or str(fv.get("kind", "")) == want_fav:
				picked = fv
				break
	var call_cd: int = favour_call_cooldown_seasons()
	var boon: String = str(params.get("boon", ""))
	if boon == "":
		boon = (
			"sect_intro"
			if (str(npc.get("sect_id", "")) != "" and player.sect_id != str(npc.get("sect_id", "")))
			else "insight"
		)
	var out_extra: Dictionary = {"favour_called": picked, "boon": boon, "favour_call_seasons": call_cd}
	match boon:
		"sect_intro":
			var sid: String = str(npc.get("sect_id", ""))
			if sid == "" or player.sect_id == sid or _sect_members == null:
				return {
					"ok": false,
					"reason": "invalid_introduction",
					"lines": ["%s cannot introduce you to their sect." % str(npc.name)],
				}
			var gain: float = _sect_members.change_standing(sid, player.id, 15.0)
			var sname: String = str(_db.get_record("sects", sid).get("name", sid))
			effect_lines.append("Called in favour: %s vouched for you in %s (standing %+.1f)." % [str(npc.name), sname, gain])
			out_extra["standing_gain"] = gain
		"trade_boon":
			set_npc_flag(npc, "haggled_season", season_now)
			set_npc_flag(npc, "clan_invoked", season_now + call_cd)
			effect_lines.append(
				"Called in favour: %s grants favoured trade pricing and clan backing for %d seasons."
				% [str(npc.name), call_cd]
			)
		"guide":
			var revealed: String = _reveal_unknown_place(session, npc)
			if revealed != "":
				effect_lines.append("Called in favour: %s marked the route to %s." % [str(npc.name), _place_name(revealed)])
				out_extra["guided_place_id"] = revealed
			else:
				_add_buff(player, _call_favour_buff_title(str(npc.name)), "cultivation_speed_pct", 10.0, season_now + 2)
				effect_lines.append("Called in favour: %s shared hard-won travel notes (+10%% cultivation speed next season)." % str(npc.name))
		_:
			boon = "insight"
			out_extra["boon"] = boon
			_add_buff(player, _call_favour_buff_title(str(npc.name)), "cultivation_speed_pct", 15.0, season_now + 2)
			player.tam_ma = maxf(0.0, player.tam_ma - 3.0)
			effect_lines.append(
				"Called in favour: %s shared secluded cultivation insight (+15%% speed next season, tâm ma -3)."
				% str(npc.name)
			)

	# Settle the consumed favour / debt / mercy obligation.
	match str(picked.get("kind", "")):
		"favour":
			var rec: Dictionary = _db.tie_between(player.id, npc_id)
			if not rec.is_empty():
				rec["favour"] = ""
				rec["favour_called_season"] = season_now
				_db.put(Ties.TABLE, rec)
		"debt":
			var rec: Dictionary = _db.tie_between(player.id, npc_id)
			if not rec.is_empty() and not Dictionary(rec.get("debt", {})).is_empty():
				Ties.end_part(_db, rec, "debt", "called_in", season_now, Dictionary(rec.debt).get("cause", {}))
				rec["debt"] = {}
				rec["favour_called_season"] = season_now
				_db.put(Ties.TABLE, rec)
		"spared":
			clear_npc_flag(npc, "spared_by")

	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)
	_bump_season_count(meta, "call_favour", season_now + call_cd)
	_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 2.0, pr), effect_lines, false)
	# Calling in a life-sparing debt on a spared enemy has neutral clan face dynamics (0 ripple);
	# voluntary favours and gratitude debts keep the +6 clan goodwill ripple.
	if str(picked.get("kind", "")) != "spared":
		_ripple_clan_attitude(npc, 6, effect_lines)
	_log_deed(
		year_now,
		session.season,
		"interaction_call_favour",
		"%s đòi ân tình từ %s." % [player.name, str(npc.name)],
		[player.id, npc_id],
		[player.location_id],
		[],
		{
			"boon": boon,
			"favour_kind": str(picked.get("kind", "")),
			"text_key": "history.interaction_call_favour",
			"text_params": {"actor": player.name, "target": str(npc.name)},
		}
	)
	out_extra["ok"] = true
	out_extra["accepted"] = true
	out_extra["result_key"] = "accept"
	return out_extra


# --- 19 Trait verb: Hook Handlers -------------------------------------------------------------------------------------


func _exec_trait_verb(
	session: GameSession,
	npc: Dictionary,
	verb: Dictionary,
	sh: StatSheet,
	pr: float,
	season_now: int,
	year_now: int,
	params: Dictionary,
	effect_lines: Array
) -> Dictionary:
	var player: Character = session.player
	var npc_id: String = str(npc.id)
	var vid: String = str(verb.id)
	var meta: Dictionary = _ensure_meta(npc, season_now, year_now)

	# Pre-check wager purse before score.
	if vid == "wager" and InteractionRules.wager_cap(_gd, player, npc) <= 0:
		_bump_season_count(meta)
		effect_lines.append("Nothing to wager (empty purse).")
		return {"ok": true, "accepted": false, "reason": "nothing_to_wager", "result_key": "refuse"}

	if not bool(_accept_score(verb, player, sh, npc, season_now).accept):
		_bump_season_count(meta)
		_apply_refuse_effects(npc, verb, effect_lines)
		var refuse_subs: Dictionary = {}
		if vid == "trade_curio":
			var req_item_id: String = str(params.get("item_id", ""))
			var ref_curio: Dictionary = _pick_curio(player, req_item_id, true)
			if ref_curio.is_empty() and req_item_id != "":
				var raw_it: Dictionary = _db.get_record("items", req_item_id)
				if not raw_it.is_empty() and str(raw_it.get("owner_id", "")) == player.id:
					ref_curio = raw_it
			if not ref_curio.is_empty():
				refuse_subs["{item}"] = str(ref_curio.get("name", str(ref_curio.get("id", ""))))
		return {"ok": true, "accepted": false, "result_key": "refuse", "subs": refuse_subs}

	var p_held: Array = _held_traits(_player_dict(player))
	var n_held: Array = _held_traits(npc)
	var delta_r: int = int(npc.get("realm_index", 0)) - player.realm_index
	var subs: Dictionary = {}
	var out_extra: Dictionary = {}
	var result_key: String = "accept"

	match vid:
		"invoke_clan":
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 8.0, pr), effect_lines)
			set_npc_flag(npc, "clan_invoked", season_now + 4)
			effect_lines.append("Clan name invoked (+10 on Help/Trade with %s for 1 year)." % str(npc.name))
		"command_mortals":
			var shared: Dictionary = _pull_news_item(session, npc, season_now)
			_stamp_rumour_seen_from_news(session, npc, shared, season_now)
			var rum: String = str(
				shared.get("rumour", "tình hình quanh %s tạm yên ổn" % _place_name(player.location_id))
			)
			subs["{rumour}"] = rum
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 2.0, pr), effect_lines)
			effect_lines.append("Mortal retainers report: %s" % rum)
		"haggle":
			set_npc_flag(npc, "haggled_season", season_now)
			effect_lines.append(
				"Haggled with %s: better trade prices this season (no-arbitrage clamped)." % str(npc.name)
			)
		"charm":
			_apply_attitude(
				npc,
				InteractionRules.attitude_delta(
					_gd, 4.0 + 2.0 * float(maxi(0, _talent_tier(player, "comely") - 1)), pr
				),
				effect_lines
			)
			set_npc_flag(npc, "charmed", year_now)
		"tempt":
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 10.0, pr), effect_lines)
			set_npc_flag(npc, "tempted", year_now)
			if Ties.enabled(_gd):
				TieTick.enqueue(
					_db,
					{
						"kind": "soft",
						"holder": npc_id,
						"other": player.id,
						"sk": "friend",
						"delta": 15,
						"cause": {"kind": "tempt"}
					}
				)
			_log_deed(
				year_now,
				session.season,
				"interaction_tempt",
				"%s dụ dỗ %s theo ma đạo." % [player.name, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_tempt",
					"text_params": {"actor": player.name, "target": str(npc.name)},
				}
			)
		"exhort":
			player.tam_ma = maxf(0.0, player.tam_ma - 3.0)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 6.0, pr), effect_lines)
			if Ties.enabled(_gd):
				Ties.write_soft(_gd, _db, npc_id, player.id, "enmity", -15, season_now, {"cause": {"kind": "exhort"}})
			effect_lines.append("Exhorted on the Dharma: tâm ma -3 (now %.0f)." % player.tam_ma)
		"propose_dual_cultivation":
			var is_spouse: bool = Ties.enabled(_gd) and Ties.has_pin(_db, player.id, npc_id, "dao_lu")
			var pct: float = 20.0 if (is_spouse or n_held.has("dual_cultivator")) else 15.0
			_add_buff(player, "Song tu: %s" % str(npc.name), "cultivation_speed_pct", pct, season_now + 2)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 6.0, pr), effect_lines)
			_spend_focus_time(session, float(verb.get("time", 0.25)), effect_lines)
			if not is_spouse and player.sect_id != "" and _db != null:
				var p_sect: Dictionary = _db.peek_record("sects", player.sect_id)
				if str(p_sect.get("alignment", "")).strip_edges().to_lower() == "chinh":
					var pen: float = float(InteractionRules.knobs(_gd).get("dual_cultivation_scandal_standing", -8.0))
					if _sect_members != null and pen != 0.0:
						var st_delta: float = _sect_members.change_standing(player.sect_id, player.id, pen)
						var sect_name: String = str(p_sect.get("name", player.sect_id))
						var delta_str: String = "%+.1f" % st_delta
						var fb_key: String = "ui.interact.scandal_standing_loss"
						var fb_params: Dictionary = {
							"sect": sect_name,
							"delta": delta_str,
							"delta_value": st_delta,
						}
						out_extra["scandal_standing_delta"] = st_delta
						out_extra["feedback_key"] = fb_key
						out_extra["feedback_params"] = fb_params
						var fb_items: Array = Array(out_extra.get("feedback_items", []))
						fb_items.append({"key": fb_key, "params": fb_params})
						out_extra["feedback_items"] = fb_items
						var l_prov: Object = _active_l10n_provider(params.get("loc", null))
						var scandal_line: String = (
							str(l_prov.call(&"t", fb_key, fb_params))
							if (l_prov != null and l_prov.has_method(&"has_key") and bool(l_prov.call(&"has_key", fb_key)))
							else ("Righteous sect scandal (%s): sect standing %s." % [sect_name, delta_str])
						)
						effect_lines.append(scandal_line)
			_log_deed(
				year_now,
				session.season,
				"interaction_dual_cultivation",
				"%s song tu cùng %s." % [player.name, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_dual_cultivation",
					"text_params": {"actor": player.name, "target": str(npc.name)},
				}
			)
			effect_lines.append("Dual cultivation: cultivation speed +%.0f%% next season." % pct)
		"counsel":
			var drop: float = 4.0 + float(maxi(0, delta_r)) * 2.0
			player.tam_ma = maxf(0.0, player.tam_ma - drop)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 3.0, pr), effect_lines)
			_spend_focus_time(session, float(verb.get("time", 0.10)), effect_lines)
			_log_deed(
				year_now,
				session.season,
				"interaction_counsel",
				"%s cầu khai thị từ %s." % [player.name, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_counsel",
					"text_params": {"actor": player.name, "target": str(npc.name)},
				}
			)
			effect_lines.append("Spiritual counsel: tâm ma -%.0f (now %.0f)." % [drop, player.tam_ma])
		"counsel_deviation":
			_add_buff(player, "Phòng tẩu hỏa: %s" % str(npc.name), "qi_deviation_pct", -10.0, season_now + 2)
			player.tam_ma = maxf(0.0, player.tam_ma - 3.0)
			set_npc_flag(npc, "counseled_deviation", year_now)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 3.0, pr), effect_lines)
			_spend_focus_time(session, float(verb.get("time", 0.10)), effect_lines)
			effect_lines.append("Deviation counsel: qi_deviation_pct -10%% next season, tâm ma -3.")
		"ask_history":
			var hist: Dictionary = _pull_history_lore(session, npc)
			if hist.is_empty():
				return {"ok": true, "accepted": true, "nothing_new": true, "result_key": "nothing_new"}
			_stamp_rumour_seen_from_history(session, npc, hist, season_now)
			subs["{rumour}"] = str(hist.summary)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 2.0, pr), effect_lines)
			effect_lines.append("History shared: %s" % str(hist.summary))
			out_extra["history_shared"] = hist
		"share_tea":
			var syn_tea: bool = (
				(p_held.has("tea_master") and n_held.has("tea_master")) or n_held.has("calm") or p_held.has("calm")
			)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 8.0 if syn_tea else 5.0, pr), effect_lines)
			player.tam_ma = maxf(0.0, player.tam_ma - 2.0)
			effect_lines.append("Shared spirit tea: tâm ma -2 (now %.0f)." % player.tam_ma)
		"exchange_poems":
			var syn_poem: bool = (
				(p_held.has("poet") or p_held.has("scholar_family"))
				and (n_held.has("poet") or n_held.has("scholar_family"))
			)
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 8.0 if syn_poem else 5.0, pr), effect_lines)
			if (
				Ties.enabled(_gd)
				and (
					InteractionRules.band_rank(InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0))))
					>= InteractionRules.band_rank("friendly")
				)
			):
				TieTick.enqueue(
					_db,
					{
						"kind": "soft",
						"holder": npc_id,
						"other": player.id,
						"sk": "friend",
						"delta": 10,
						"cause": {"kind": "exchange_poems"}
					}
				)
		"play_for":
			var drop_q: float = 3.0 if delta_r > 0 else 2.0
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 5.0, pr), effect_lines)
			player.tam_ma = maxf(0.0, player.tam_ma - drop_q)
			effect_lines.append("Played guqin: tâm ma -%.0f (now %.0f)." % [drop_q, player.tam_ma])
		"play_go":
			var syn_go: bool = p_held.has("go_player") and (n_held.has("go_player") or n_held.has("strategist"))
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 9.0 if syn_go else 6.0, pr), effect_lines)
			_add_buff(player, "Đánh cờ vây: %s" % str(npc.name), "cultivation_speed_pct", 5.0, season_now + 2)
			_spend_focus_time(session, float(verb.get("time", 0.10)), effect_lines)
			effect_lines.append("Game of Go: cultivation speed +5%% next season.")
		"trade_curio":
			var item_id: String = str(params.get("item_id", ""))
			var curio: Dictionary = {}
			if item_id != "":
				var vchk_c: Dictionary = _validate_player_outbound_item(player, item_id, true, true)
				if not bool(vchk_c.ok):
					return {
						"ok": false,
						"reason": str(vchk_c.reason),
						"code": str(vchk_c.code),
						"lines": [str(vchk_c.message)]
					}
				if bool(vchk_c.get("is_natal", false)) and not bool(params.get("confirm_natal", false)):
					return _natal_confirm_err(
						vchk_c,
						"Confirm breaking your Natal Treasure bond to trade %s." % str(vchk_c.item.get("name", item_id))
					)
				curio = vchk_c.item
			else:
				curio = _pick_curio(player, "")
			if curio.is_empty():
				return {"ok": false, "lines": ["No eligible curio (rarity 2+) to trade."]}
			var cid: String = str(curio.id)
			var cname: String = str(curio.get("name", cid))
			_give_player_item(player, curio, cid, npc_id, true)
			if Ties.enabled(_gd):
				Ties.write_debt(_gd, _db, npc_id, player.id, 30, season_now, {"cause": {"kind": "trade_curio"}})
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 8.0, pr), effect_lines)
			_log_deed(
				year_now,
				session.season,
				"interaction_trade_curio",
				"%s tặng kỳ vật %s cho %s đổi lấy ân tình." % [player.name, cname, str(npc.name)],
				[player.id, npc_id],
				[player.location_id],
				[],
				{
					"text_key": "history.interaction_trade_curio",
					"text_params": {"actor": player.name, "item": cname, "target": str(npc.name)},
				}
			)
			subs["{item}"] = cname
			effect_lines.append("Traded curio %s: %s now owes you a debt of gratitude." % [cname, str(npc.name)])
		"wager":
			var cap: int = InteractionRules.wager_cap(_gd, player, npc)
			var req_stake: int = int(params.get("stake", cap))
			var stake: int = clampi(req_stake if req_stake > 0 else cap, 1, cap)
			var p_win: float = clampf(
				(
					0.5
					+ (
						(
							sh.effective("khi_van", player)
							- float(Dictionary(npc.get("thien_phu", {})).get("khi_van", 50))
						)
						* 0.004
					)
				),
				0.25,
				0.75
			)
			var won: bool = session.rng.randf() < p_win
			var ledger := MoneyLedger.new(_db, player)
			var moved: int = int(
				ledger.transfer(
					"npc:" + npc_id if won else "player", "player" if won else "npc:" + npc_id, float(stake), "wager"
				)
			)
			result_key = "win" if won else "lose"
			_apply_attitude(
				npc,
				InteractionRules.attitude_delta(_gd, float(-3 if won and n_held.has("greedy") else 3), pr),
				effect_lines
			)
			effect_lines.append(
				(
					"%s wager %s %s: %s%d linh thạch."
					% ["Won" if won else "Lost", "against" if won else "to", str(npc.name), "+" if won else "-", moved]
				)
			)
			subs["{amount}"] = str(moved)
			out_extra["wager_win"] = won
			out_extra["wager_amount"] = moved
		"drink_with":
			var syn_dr: bool = (p_held.has("drinker") and n_held.has("drinker")) or n_held.has("gregarious")
			_apply_attitude(npc, InteractionRules.attitude_delta(_gd, 10.0 if syn_dr else 6.0, pr), effect_lines)
			var rum_d: String = "chuyện trà dư tửu hậu quanh %s" % _place_name(player.location_id)
			if session.knowledge != null and session.rng.randf() < 0.50:
				var leaked: Dictionary = _pull_news_item(session, npc, season_now)
				if not leaked.is_empty():
					_stamp_rumour_seen_from_news(session, npc, leaked, season_now)
					rum_d = str(leaked.rumour)
					effect_lines.append("Over wine, %s let slip: %s" % [str(npc.name), str(leaked.note)])
			subs["{rumour}"] = rum_d

	_bump_season_count(meta, vid, season_now + int(verb.get("cooldown", 2)))
	out_extra["ok"] = true
	out_extra["accepted"] = true
	out_extra["result_key"] = result_key
	out_extra["subs"] = subs
	return out_extra


# --- Season / Yearly / Death Lifecycle Hooks --------------------------------------------------------------------------

static var _dirty_interaction_seeded: Dictionary = {}  # db_id -> true
static var _dirty_interaction_ids: Dictionary = {}  # db_id -> {pid: true}
static var _open_loans_seeded: Dictionary = {}  # db_id -> int (items.size() when synced)
static var _open_loans_cache: Dictionary = {}  # db_id -> Array of open loan dicts
static var _active_loans_seeded: Dictionary = {}  # db_id -> int (items.size() when synced)
static var _active_loans_cache: Dictionary = {}  # db_id -> Array of open/overdue loan dicts


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	for d in [
		_dirty_interaction_seeded,
		_dirty_interaction_ids,
		_open_loans_seeded,
		_open_loans_cache,
		_active_loans_seeded,
		_active_loans_cache
	]:
		d.erase(db_id)


static func _get_cached_loans(
	seeded: Dictionary, cache: Dictionary, db_id: int, items: Array, include_overdue: bool
) -> Array:
	var n: int = items.size()
	if seeded.has(db_id) and int(seeded[db_id]) == n:
		return cache[db_id] as Array
	var out: Array = []
	for raw_loan in items:
		if raw_loan is Dictionary:
			var st: String = str((raw_loan as Dictionary).get("status", ""))
			if st == "open" or (include_overdue and st == "overdue"):
				out.append(raw_loan)
	cache[db_id] = out
	seeded[db_id] = n
	return out


static func _tick_person_interaction_fields(p: Dictionary, abs_season: int) -> bool:
	var still_active: bool = false
	var buffs: Variant = p.get("interaction_buffs", null)
	if buffs is Array and not (buffs as Array).is_empty():
		var kept: Array = (buffs as Array).filter(
			func(b): return b is Dictionary and int((b as Dictionary).get("expires_season", 0)) > abs_season
		)
		p["interaction_buffs"] = kept
		still_active = not kept.is_empty()
	if float(p.get("season_time_used", 0.0)) > 0.0:
		p["season_time_used"] = 0.0
	if float(p.get("heart_demon_used", 0.0)) > 0.0:
		p["heart_demon_used"] = 0.0
	return still_active


## Processes season-boundary interaction housekeeping: marks overdue loans (dropping lender attitude by
## [code]loan_overdue[/code] and scheduling [code]loan_collection[/code] follow-ups — AC-NI-15), and prunes
## expired temporary [code]interaction_buffs[/code] on stored person records. Returns logged WorldDB event ids.
static func tick_world_season(
	gd: GameData, db: WorldDB, abs_season: int, year_now: int, season_in_year: int, player_id_opt: String = ""
) -> Array:
	var news: Array = []
	if db == null or gd == null or not gd.registry.has_file(InteractionRules.INTERACTIONS_FILE):
		return news
	var k: Dictionary = InteractionRules.knobs(gd)
	var overdue_pen: int = int(k.get("loan_overdue", 30))
	var lo: int = int(k.get("relationship_min", -100))
	var hi: int = int(k.get("relationship_max", 100))
	var db_id: int = db.get_instance_id()
	var rec: Dictionary = db.get_record("world", LOANS_REC)
	if not rec.is_empty():
		var items: Array = Array(rec.get("items", []))
		if not items.is_empty():
			var active_loans: Array = _get_cached_loans(_active_loans_seeded, _active_loans_cache, db_id, items, true)
			if not active_loans.is_empty():
				var next_active: Array = []
				var next_open: Array = []
				for raw_loan in active_loans:
					var loan: Dictionary = raw_loan as Dictionary
					var st: String = str(loan.get("status", ""))
					if st != "open" and st != "overdue":
						continue
					var lender_id: String = str(loan.get("lender_id", ""))
					var borrower_id: String = str(loan.get("borrower_id", ""))
					var lender: Dictionary = db.get_record("people", lender_id)
					var borrower: Dictionary = db.get_record("people", borrower_id)
					var lender_dead: bool = lender.is_empty() or not bool(lender.get("alive", false))
					var borrower_dead: bool = borrower.is_empty() or not bool(borrower.get("alive", false))
					if lender_dead or borrower_dead:
						loan["status"] = "written_off"
						loan["written_off_reason"] = "lender_died" if lender_dead else "borrower_died"
						_refresh_loan_flags(db, borrower_id, lender_id)
						_cancel_loan_followups(db, str(loan.get("id", "")))
						var wo_amt: int = int(loan.get("amount", 0))
						var wo_bname: String = str(borrower.get("name", borrower_id))
						var wo_lname: String = str(lender.get("name", lender_id))
						news.append(
							db.log_event(
								year_now,
								season_in_year,
								"loan_written_off",
								"Khoản vay %d linh thạch được xóa sổ do có người tử nạn." % wo_amt,
								[lender_id, borrower_id],
								[],
								[],
								{
									"loan_id": str(loan.get("id", "")),
									"amount": wo_amt,
									"text_key": "history.loan_written_off",
									"text_params": {"amount": wo_amt, "borrower": wo_bname, "lender": wo_lname},
								}
							)
						)
						continue
					if st == "overdue":
						next_active.append(loan)
						continue
					if abs_season < int(loan.get("due_season", 0)):
						next_open.append(loan)
						next_active.append(loan)
						continue
					loan["status"] = "overdue"
					lender["attitude"] = clampi(int(lender.get("attitude", 0)) - overdue_pen, lo, hi)
					set_npc_flag(lender, "owes_loan", true)
					set_npc_flag(lender, "owes_loan_overdue", true)
					var amt: int = int(loan.get("amount", 0))
					var lid: String = str(loan.get("id", ""))
					if not bool(loan.get("follow_up_scheduled", false)):
						loan["follow_up_scheduled"] = true
						schedule_followup(
							db,
							{
								"template_id": "loan_collection",
								"npc_id": lender_id,
								"due_season": abs_season,
								"loan_id": lid,
								"meta": {"amount": amt}
							}
						)
					var borrower_nm: String = str(borrower.get("name", borrower_id))
					var lender_nm: String = str(lender.get("name", lender_id))
					news.append(
						db.log_event(
							year_now,
							season_in_year,
							"loan_overdue",
							"Khoản vay %d linh thạch của %s với %s đã quá hạn." % [amt, borrower_nm, lender_nm],
							[borrower_id, lender_id],
							[],
							[],
							{
								"loan_id": lid,
								"amount": amt,
								"text_key": "history.loan_overdue",
								"text_params": {"amount": amt, "borrower": borrower_nm, "lender": lender_nm},
							}
						)
					)
					next_active.append(loan)
				_active_loans_cache[db_id] = next_active
				_active_loans_seeded[db_id] = items.size()
				_open_loans_cache[db_id] = next_open
				_open_loans_seeded[db_id] = items.size()

	# Expire temporary interaction buffs on stored records (O(k) at world scale; full scan for small test DBs).
	if db.count("people") <= 250 or not _dirty_interaction_seeded.has(db_id):
		var dirty: Dictionary = {}
		for p in db.living_raw():
			if _tick_person_interaction_fields(p, abs_season):
				dirty[str(p.id)] = true
		_dirty_interaction_ids[db_id] = dirty
		_dirty_interaction_seeded[db_id] = true
	else:
		var dirty: Dictionary = _dirty_interaction_ids.get(db_id, {})
		if player_id_opt != "":
			var pl_rec: Dictionary = db.get_record("people", player_id_opt)
			if not pl_rec.is_empty() and _tick_person_interaction_fields(pl_rec, abs_season):
				dirty[player_id_opt] = true
		if not dirty.is_empty():
			var next_dirty: Dictionary = {}
			for pid in dirty:
				if pid == player_id_opt:
					continue
				var prec: Dictionary = db.get_record("people", str(pid))
				if not prec.is_empty() and _tick_person_interaction_fields(prec, abs_season):
					next_dirty[pid] = true
			if player_id_opt != "" and dirty.has(player_id_opt):
				next_dirty[player_id_opt] = true
			_dirty_interaction_ids[db_id] = next_dirty
	return news


## Alias matching the technical blueprint name [code]tick_loans[/code].
static func tick_loans(
	gd: GameData, db: WorldDB, _player: Character, season_now: int, year_now: int, season_in_year: int
) -> Array:
	return tick_world_season(gd, db, season_now, year_now, season_in_year)


## Writes off any open/overdue loan where [param dead_id] is lender or borrower (GDD Edge Cases, #46 Rule 13:
## loans never pass to heirs; purses are untouched).
static func on_npc_death(db: WorldDB, dead_id: String, year_now: int, season_in_year: int) -> void:
	if db == null or dead_id == "":
		return
	var rec: Dictionary = db.get_record("world", LOANS_REC)
	var items: Array = Array(rec.get("items", [])) if not rec.is_empty() else []
	if items.is_empty():
		return
	var db_id: int = db.get_instance_id()
	var active_loans: Array = _get_cached_loans(_active_loans_seeded, _active_loans_cache, db_id, items, true)
	if active_loans.is_empty():
		return
	var next_active: Array = []
	for raw_loan in active_loans:
		var loan: Dictionary = raw_loan as Dictionary
		var st: String = str(loan.get("status", ""))
		if st != "open" and st != "overdue":
			continue
		var lid: String = str(loan.get("lender_id", ""))
		var bid: String = str(loan.get("borrower_id", ""))
		if lid == dead_id or bid == dead_id:
			loan["status"] = "written_off"
			loan["written_off_reason"] = "lender_died" if lid == dead_id else "borrower_died"
			_refresh_loan_flags(db, bid, lid)
			_cancel_loan_followups(db, str(loan.get("id", "")))
			var wo_amt: int = int(loan.get("amount", 0))
			var wo_bname: String = str(db.peek_record("people", bid).get("name", bid))
			var wo_lname: String = str(db.peek_record("people", lid).get("name", lid))
			db.log_event(
				year_now,
				season_in_year,
				"loan_written_off",
				"Khoản vay %d linh thạch được xóa sổ do có người tử nạn." % wo_amt,
				[lid, bid],
				[],
				[],
				{
					"loan_id": str(loan.get("id", "")),
					"amount": wo_amt,
					"text_key": "history.loan_written_off",
					"text_params": {"amount": wo_amt, "borrower": wo_bname, "lender": wo_lname},
				}
			)
		else:
			next_active.append(loan)
	_active_loans_cache[db_id] = next_active
	if _open_loans_cache.has(db_id):
		var next_open_death: Array = []
		for raw_ol in next_active:
			if str((raw_ol as Dictionary).get("status", "")) == "open":
				next_open_death.append(raw_ol)
		_open_loans_cache[db_id] = next_open_death


## Writes off the player's open loans on death without touching lenders' purses (GDD Edge Cases).
static func on_player_death(db: WorldDB, player_id: String, year_now: int, season_in_year: int) -> void:
	on_npc_death(db, player_id, year_now, season_in_year)


## Formula B yearly drift: moves every met living NPC's attitude 1 point toward their computed opinion
## of [param player_rec] (AC-NI-11).
static func yearly_attitude_drift(gd: GameData, db: WorldDB, player_rec: Dictionary) -> void:
	if gd == null or db == null or player_rec.is_empty() or not gd.registry.has_file(NpcTraits.FILE):
		return
	for p in db.living():
		if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)) or not bool(p.get("met_player", false)):
			continue
		p["attitude"] = InteractionRules.yearly_drift(
			gd, int(p.get("attitude", 0)), NpcTraits.opinion(gd, db, p, player_rec)
		)


## Returns all loan records in [param db] filtered by optional [param borrower_id] and [param lender_id].
static func loans_of(db: WorldDB, borrower_id: String = "", lender_id: String = "") -> Array:
	var rec: Dictionary = db.get_record("world", LOANS_REC) if db != null else {}
	if rec.is_empty():
		return []
	var out: Array = []
	for raw in Array(rec.get("items", [])):
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		if (
			(borrower_id == "" or str(d.get("borrower_id", "")) == borrower_id)
			and (lender_id == "" or str(d.get("lender_id", "")) == lender_id)
		):
			out.append(d)
	return out


## Schedules a follow-up interaction event (e.g. [code]loan_collection[/code]) in [constant FOLLOWUPS_REC].
static func schedule_followup(db: WorldDB, entry: Dictionary) -> void:
	var rec: Dictionary = db.get_record("world", FOLLOWUPS_REC)
	if rec.is_empty():
		rec = {"id": FOLLOWUPS_REC, "items": []}
		db.add("world", rec)
	(rec.items as Array).append(entry.duplicate(true))


## Cancels any pending follow-up entries tied to [param loan_id] (e.g. written-off or repaid loans).
static func _cancel_loan_followups(db: WorldDB, loan_id: String) -> void:
	if db == null or loan_id == "":
		return
	var rec: Dictionary = db.get_record("world", FOLLOWUPS_REC)
	if rec.is_empty():
		return
	var items: Array = Array(rec.get("items", []))
	if items.is_empty():
		return
	var kept: Array = []
	for raw_fu in items:
		if raw_fu is Dictionary and str((raw_fu as Dictionary).get("loan_id", "")) == loan_id:
			continue
		kept.append(raw_fu)
	if kept.size() != items.size():
		rec["items"] = kept


## Pops and returns the first due follow-up event ([code]due_season <= season_now[/code]) whose NPC is alive
## (and, for [code]loan_collection[/code], whose loan is still active with both parties living), or {} if none is due.
static func pop_due_followup(db: WorldDB, season_now: int) -> Dictionary:
	var rec: Dictionary = db.get_record("world", FOLLOWUPS_REC) if db != null else {}
	if rec.is_empty():
		return {}
	var items: Array = Array(rec.get("items", []))
	for i in items.size():
		var fu: Dictionary = items[i]
		if int(fu.get("due_season", 0)) <= season_now:
			items.remove_at(i)
			rec["items"] = items
			var npc: Dictionary = db.get_record("people", str(fu.get("npc_id", "")))
			if npc.is_empty() or not bool(npc.get("alive", false)):
				return pop_due_followup(db, season_now)
			if str(fu.get("template_id", "")) == "loan_collection" or str(fu.get("loan_id", "")) != "":
				var fid: String = str(fu.get("loan_id", ""))
				if fid != "":
					var loan_valid: bool = false
					for loan in loans_of(db):
						if str(loan.get("id", "")) == fid:
							var lst: String = str(loan.get("status", ""))
							if lst == "open" or lst == "overdue":
								var br: Dictionary = db.get_record("people", str(loan.get("borrower_id", "")))
								var lr: Dictionary = db.get_record("people", str(loan.get("lender_id", "")))
								loan_valid = (
									not br.is_empty()
									and bool(br.get("alive", false))
									and not lr.is_empty()
									and bool(lr.get("alive", false))
								)
							break
					if not loan_valid:
						return pop_due_followup(db, season_now)
			return fu
	return {}


## Marks open/overdue loans between [param borrower_id] and [param lender_id] as repaid (used when
## the player pays during a [code]loan_collection[/code] event).
static func mark_loans_repaid(db: WorldDB, borrower_id: String, lender_id: String) -> void:
	for loan in loans_of(db, borrower_id, lender_id):
		if str(loan.get("status", "")) in ["open", "overdue"]:
			loan["status"] = "repaid"
			_cancel_loan_followups(db, str(loan.get("id", "")))
	_refresh_loan_flags(db, borrower_id, lender_id)


## Builds the immediate 2-choice post-win mercy follow-up event for [code]provoke_duel[/code] (AC-NI-19).
static func build_mercy_event(
	db: WorldDB, player: Character, npc_id: String, place_id: String, year_now: int
) -> Dictionary:
	var npc_name: String = str(db.get_record("people", npc_id).get("name", npc_id))
	return {
		"title": "Định đoạt sinh tử",
		"text": "%s đã gục xuống trước mũi binh khí của ngươi. Ngươi sẽ tha mạng hay kết liễu đối phương?" % npc_name,
		"npc_id": npc_id,
		"place_id": place_id,
		"source": "interaction:mercy_choice",
		"choices":
		[
			{
				"label": "Tha mạng cho %s (Mercy)" % npc_name,
				"check": {"type": "none"},
				"always": [],
				"success":
				{
					"text": "Ngươi thu binh khí, giữ lại một mạng cho %s." % npc_name,
					"effects":
					[
						{"type": "set_npc_flag", "npc": "event_npc", "flag": "spared_by", "value": year_now},
						{"type": "relationship", "npc": "event_npc", "amount": 10},
					]
				},
				"failure": {"text": "", "effects": []},
			},
			{
				"label": "Kết liễu %s (Kill)" % npc_name,
				"check": {"type": "none"},
				"always": [],
				"success":
				{
					"text": "Ngươi tung đòn cuối cùng, kết liễu %s ngay tại chỗ." % npc_name,
					"effects":
					[
						{"type": "kill_npc", "npc": "event_npc", "cause": "Tử chiến dưới tay %s" % player.name},
					]
				},
				"failure": {"text": "", "effects": []},
			},
		],
	}


## Sets remembered flag [param flag_name] to [param value] on [param npc], mirroring into
## [code]interaction_flags[/code] if present.
static func set_npc_flag(npc: Dictionary, flag_name: String, value: Variant) -> void:
	var fl: Dictionary = Dictionary(npc.get("flags", {}))
	fl[flag_name] = value
	npc["flags"] = fl
	if npc.has("interaction_flags"):
		var ifl: Dictionary = Dictionary(npc.get("interaction_flags", {}))
		ifl[flag_name] = value
		npc["interaction_flags"] = ifl


## Clears remembered flag [param flag_name] from [param npc].
static func clear_npc_flag(npc: Dictionary, flag_name: String) -> void:
	for k in ["flags", "interaction_flags"]:
		if npc.has(k) and npc[k] is Dictionary:
			(npc[k] as Dictionary).erase(flag_name)


# --- Internal Helpers -------------------------------------------------------------------------------------------------


static func _peek_meta(npc: Dictionary, season_now: int, year_now: int) -> Dictionary:
	var raw: Dictionary = Dictionary(npc.get("interact_meta", {}))
	var same_year: bool = int(raw.get("year", -9999)) == year_now
	return {
		"season": season_now,
		"season_count": int(raw.get("season_count", 0)) if int(raw.get("season", -9999)) == season_now else 0,
		"cooldowns": Dictionary(raw.get("cooldowns", {})),
		"year": year_now,
		"greet_year_count": int(raw.get("greet_year_count", 0)) if same_year else 0,
		"gift_year_count": int(raw.get("gift_year_count", 0)) if same_year else 0,
		"teach_year": int(raw.get("teach_year", -9999)),
	}


static func _ensure_meta(npc: Dictionary, season_now: int, year_now: int) -> Dictionary:
	var m: Dictionary = _peek_meta(npc, season_now, year_now)
	m["cooldowns"] = Dictionary(m.cooldowns).duplicate()
	npc["interact_meta"] = m
	return m


static func _set_cooldown(meta: Dictionary, verb_id: String, until_season: int) -> void:
	var cds: Dictionary = Dictionary(meta.get("cooldowns", {}))
	cds[verb_id] = until_season
	meta["cooldowns"] = cds


static func _bump_season_count(meta: Dictionary, cd_verb: String = "", cd_until: int = -1) -> void:
	meta["season_count"] = int(meta.season_count) + 1
	if cd_verb != "" and cd_until >= 0:
		_set_cooldown(meta, cd_verb, cd_until)


static func _natal_confirm_err(vchk: Dictionary, msg: String) -> Dictionary:
	return {
		"ok": false,
		"needs_confirm": true,
		"reason": "natal_confirm_required",
		"code": "natal_confirm_required",
		"natal_seasons": int(vchk.get("natal_seasons", 0)),
		"lines": [msg]
	}


static func _call_favour_buff_title(npc_name: String) -> String:
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object and (inst as Object).has_method(&"t"):
			var tr_s: String = str((inst as Object).call(&"t", "ui.char.call_favour.buff_title", {"npc": npc_name}))
			if not tr_s.is_empty() and not tr_s.begins_with("[MISSING:") and tr_s != "ui.char.call_favour.buff_title":
				return tr_s
	var ui_dom: TranslationDomain = TranslationServer.get_or_add_domain(&"game_ui")
	if ui_dom != null:
		var raw: String = String(ui_dom.translate(&"ui.char.call_favour.buff_title"))
		if not raw.is_empty() and raw != "ui.char.call_favour.buff_title":
			return raw.replace("{npc}", npc_name)
	return (
		"Called Favour: %s" % npc_name
		if TranslationServer.get_locale().to_lower().begins_with("en")
		else "Đòi ân tình: %s" % npc_name
	)


static func _add_buff(player: Character, source: String, stat: String, value: float, expires_season: int) -> void:
	player.interaction_buffs.append({"source": source, "stat": stat, "value": value, "expires_season": expires_season})


func _give_player_item(
	player: Character, item: Dictionary, item_id: String, npc_id: String, sync_talisman: bool
) -> void:
	_transfer_single_item(item, npc_id)
	if str(item.get("owner_id", "")) != player.id:
		_outbound_market().clear_natal_on_voluntary_outbound(player, item_id)
		if sync_talisman and str(item.get("kind", "")) == "talisman":
			Talismans.sync_slotted_loadout(_db, player, [item_id])


func _finish_visit_stages(
	player: Character,
	npc_id: String,
	npc_name: String,
	year_now: int,
	season_in_year: int,
	season_now: int,
	effect_lines: Array
) -> Array:
	var completed: Array = _complete_visits(player, npc_id, effect_lines, npc_name)
	if _quests != null:
		for qv in _quests.on_greet_npc(player, npc_id, year_now, season_in_year, {"season_idx": season_now}):
			if qv is Dictionary and bool((qv as Dictionary).get("ok", false)):
				var qrec: Dictionary = Dictionary((qv as Dictionary).get("quest", {}))
				var qid: String = str(qrec.get("id", (qv as Dictionary).get("quest_id", "")))
				if qid != "" and not completed.has(qid):
					completed.append(qid)
				effect_lines.append("Completed visit stage for '%s' (%s)." % [str(qrec.get("name", qid)), npc_name])
	return completed


func _trigger_scene(
	session: GameSession,
	raw_ev: Dictionary,
	ctx: Dictionary,
	npc: Dictionary,
	extra_fields: Dictionary,
	mark_once: bool,
	effect_msg: String,
	effect_lines: Array
) -> Dictionary:
	if raw_ev.is_empty():
		return {"started": false, "banner": ""}
	var norm: Dictionary = _validator.normalize(
		raw_ev, ctx, session.rng, str(raw_ev.source), {"env": _templates.env_from_ctx(ctx, npc)}
	)
	if not bool(norm.ok):
		return {"started": false, "banner": ""}
	for ek in extra_fields:
		norm.event[ek] = extra_fields[ek]
	session.pending_event = norm.event
	session.pending_meta = {"source": str(norm.event.source), "warnings": norm.warnings, "llm_error": ""}
	if mark_once and bool(raw_ev.get("once", false)):
		var seen: Array = Array(npc.get("seen_scenes", []))
		var tid: String = str(raw_ev.get("template_id", ""))
		if tid != "" and not seen.has(tid):
			seen.append(tid)
			npc["seen_scenes"] = seen
	var title: String = str(norm.event.title)
	effect_lines.append("Authored scene triggered: %s" % title if effect_msg == "" else effect_msg)
	return {"started": true, "banner": "*** EVENT: %s ***" % title}


func _accept_score(
	verb: Dictionary,
	player: Character,
	sh: StatSheet,
	npc: Dictionary,
	season_now: int,
	extra_mods: Dictionary = {},
	sub: String = ""
) -> Dictionary:
	return InteractionRules.acceptance_score(
		_gd, _db, verb, player, sh, npc, _sect_standing(player, npc), extra_mods, sub, season_now
	)


func _held_traits(rec: Dictionary) -> Array:
	return NpcTraits.held(rec) if _gd.registry.has_file(NpcTraits.FILE) else []


func _player_dict(player: Character) -> Dictionary:
	return player.to_dict()


func _sect_standing(player: Character, npc: Dictionary) -> float:
	var sid: String = str(npc.get("sect_id", ""))
	return 0.0 if sid == "" or _sect_members == null else _sect_members.standing(sid, player.id)


func _place_name(place_id: String) -> String:
	return "nơi này" if place_id == "" or _db == null else str(_db.get_record("places", place_id).get("name", place_id))


func _clan_ripple_cfg() -> Dictionary:
	if _gd == null:
		return {}
	var raw: Variant = InteractionRules.data(_gd).get("clan_ripple", null)
	return raw as Dictionary if raw is Dictionary else {}


func _apply_attitude(npc: Dictionary, delta: int, effect_lines: Array, propagate_clan: bool = true) -> void:
	var k: Dictionary = InteractionRules.knobs(_gd)
	var after: int = clampi(
		int(npc.get("attitude", 0)) + delta, int(k.get("relationship_min", -100)), int(k.get("relationship_max", 100))
	)
	npc["attitude"] = after
	if delta != 0:
		effect_lines.append(
			(
				"%s's attitude %+d (now %d, %s)."
				% [str(npc.name), delta, after, InteractionRules.attitude_band(_gd, after)]
			)
		)
		var min_abs_delta: float = float(_clan_ripple_cfg().get("min_abs_delta", 6.0))
		if propagate_clan and float(absi(delta)) >= min_abs_delta:
			_ripple_clan_attitude(npc, delta, effect_lines)


## Propagates a modest attitude ripple across living đạo lữ spouse, living kin of [param npc] linked via
## [Ties] ([code]"dao_lu"[/code] / [code]"kin"[/code] pin) or [Families] parent/child records (FP-71),
## and living same-[code]clan_id[/code] clan members via the lazy [WorldDB] clan index.
## Returns the total number of spouse/kin/clan records updated.
func _ripple_clan_attitude(npc: Dictionary, base_delta: int, effect_lines: Array) -> int:
	if _db == null or npc.is_empty():
		return 0
	var cr_cfg: Dictionary = _clan_ripple_cfg()
	var clan_share: float = float(cr_cfg.get("share", 0.25))
	var max_recips: int = maxi(1, int(cr_cfg.get("max_recipients", 6)))
	var ripple: int = clampi(int(roundf(float(base_delta) * 0.35)), -10, 10)
	var spouse_ripple: int = clampi(int(roundf(float(base_delta) * 0.5)), -12, 12)
	var clan_ripple: int = clampi(int(roundf(float(base_delta) * clan_share)), -8, 8)
	if clan_ripple == 0 and ripple != 0:
		clan_ripple = signi(base_delta)
	if ripple == 0 and spouse_ripple == 0 and clan_ripple == 0:
		return 0
	var npc_id: String = str(npc.get("id", ""))
	if npc_id == "":
		return 0
	var spouse_id: String = ""
	var kin_ids: Array = []
	var clan_ids: Array = []
	var seen := {npc_id: true}
	var ties_on: bool = Ties.enabled(_gd)
	if ties_on:
		var dl_id: String = Ties.dao_lu_of(_db, npc_id)
		if dl_id != "" and not seen.has(dl_id):
			seen[dl_id] = true
			spouse_id = dl_id
		for raw_t in _db.ties_of(npc_id):
			if not (raw_t is Dictionary):
				continue
			var trec: Dictionary = raw_t as Dictionary
			var a_id: String = str(trec.get("a", ""))
			var b_id: String = str(trec.get("b", ""))
			var other_id: String = b_id if a_id == npc_id else a_id
			if other_id == "" or seen.has(other_id):
				continue
			if Ties.has_pin(_db, npc_id, other_id, "dao_lu") and spouse_id == "":
				seen[other_id] = true
				spouse_id = other_id
			elif Ties.has_pin(_db, npc_id, other_id, "kin"):
				seen[other_id] = true
				kin_ids.append(other_id)
	var par_id: String = str(npc.get("parent_id", ""))
	if par_id != "" and not seen.has(par_id):
		seen[par_id] = true
		kin_ids.append(par_id)
	var co_par_id: String = str(npc.get("co_parent_id", ""))
	if co_par_id != "" and not seen.has(co_par_id):
		seen[co_par_id] = true
		kin_ids.append(co_par_id)
	for child_v in _db.all_children_of(npc_id):
		var cid: String = str(child_v)
		if cid != "" and not seen.has(cid):
			seen[cid] = true
			kin_ids.append(cid)
	var npc_clan: String = str(npc.get("clan_id", "")).strip_edges().to_lower()
	if npc_clan != "":
		for pid in _db.clan_members_of(npc_clan):
			if pid == "" or seen.has(pid):
				continue
			seen[pid] = true
			clan_ids.append(pid)
	if spouse_id == "" and kin_ids.is_empty() and clan_ids.is_empty():
		return 0
	var k: Dictionary = InteractionRules.knobs(_gd)
	var lo: int = int(k.get("relationship_min", -100))
	var hi: int = int(k.get("relationship_max", 100))
	var touched: int = 0
	if spouse_id != "" and spouse_ripple != 0:
		var sp_rec: Dictionary = _db.get_record("people", spouse_id)
		if (
			not sp_rec.is_empty()
			and bool(sp_rec.get("alive", false))
			and not bool(sp_rec.get("is_player", false))
			and not bool(sp_rec.get("is_beast", false))
		):
			var before_sp: int = int(sp_rec.get("attitude", 0))
			var after_sp: int = clampi(before_sp + spouse_ripple, lo, hi)
			if after_sp != before_sp:
				sp_rec["attitude"] = after_sp
				_db.put("people", sp_rec)
				touched += 1
				effect_lines.append("Dao Companion attitude ripple: %s shifted %+d." % [str(sp_rec.get("name", spouse_id)), spouse_ripple])
	kin_ids.sort()
	var kin_touched: int = 0
	if ripple != 0:
		for kid in kin_ids:
			if kin_touched >= max_recips:
				break
			var krec: Dictionary = _db.get_record("people", str(kid))
			if (
				krec.is_empty()
				or not bool(krec.get("alive", false))
				or bool(krec.get("is_player", false))
				or bool(krec.get("is_beast", false))
			):
				continue
			var before_k: int = int(krec.get("attitude", 0))
			var after_k: int = clampi(before_k + ripple, lo, hi)
			if after_k != before_k:
				krec["attitude"] = after_k
				_db.put("people", krec)
				kin_touched += 1
				touched += 1
	if kin_touched > 0:
		effect_lines.append("Clan attitude ripple: %d kin member(s) shifted %+d." % [kin_touched, ripple])
	var clan_touched: int = 0
	if clan_ripple != 0 and not clan_ids.is_empty():
		var season_now: int = Ties.now(_db)
		var npc_att_now: int = int(npc.get("attitude", 0))
		var clan_tie_score := {}
		var clan_hash := {}
		for clid_v in clan_ids:
			var clid_s: String = str(clid_v)
			clan_tie_score[clid_s] = (
				absf(Ties.tie_value(_gd, _db, npc_id, clid_s, season_now)) if ties_on else 0.0
			)
			clan_hash[clid_s] = int(
				RngUtils.stable_hash("%s:%s:%d:%d:%d" % [npc_id, clid_s, season_now, base_delta, npc_att_now])
			)
		clan_ids.sort_custom(
			func(a_v: Variant, b_v: Variant) -> bool:
				var a_s: String = str(a_v)
				var b_s: String = str(b_v)
				var ta: float = float(clan_tie_score.get(a_s, 0.0))
				var tb: float = float(clan_tie_score.get(b_s, 0.0))
				if not is_equal_approx(ta, tb):
					return ta > tb
				var ha: int = int(clan_hash.get(a_s, 0))
				var hb: int = int(clan_hash.get(b_s, 0))
				if ha != hb:
					return ha < hb
				return a_s < b_s
		)
		for clid in clan_ids:
			if clan_touched >= max_recips:
				break
			var crec: Dictionary = _db.get_record("people", str(clid))
			if (
				crec.is_empty()
				or not bool(crec.get("alive", false))
				or bool(crec.get("is_player", false))
				or bool(crec.get("is_beast", false))
			):
				continue
			var before_c: int = int(crec.get("attitude", 0))
			var after_c: int = clampi(before_c + clan_ripple, lo, hi)
			if after_c != before_c:
				crec["attitude"] = after_c
				_db.put("people", crec)
				clan_touched += 1
				touched += 1
	if clan_touched > 0:
		effect_lines.append("Clan house ripple: %d same-clan member(s) shifted %+d." % [clan_touched, clan_ripple])
	return touched


func _apply_refuse_effects(npc: Dictionary, verb: Dictionary, effect_lines: Array) -> void:
	var n_held: Array = _held_traits(npc)
	for raw_fx in Array(verb.get("refuse_effects", [])):
		if not (raw_fx is Dictionary):
			continue
		var fx: Dictionary = raw_fx as Dictionary
		match str(fx.get("type", "")):
			"attitude":
				if (
					bool(fx.get("when_hostile_only", false))
					and InteractionRules.attitude_band(_gd, int(npc.get("attitude", 0))) != "hostile"
				):
					continue
				var amt: int = int(fx.get("amount", 0))
				if (
					fx.has("righteous_amount")
					and (n_held.has("temple_raised") or n_held.has("devout") or n_held.has("just"))
				):
					amt = int(fx.righteous_amount)
				elif fx.has("demonic_amount") and n_held.has("demonic_path"):
					amt = int(fx.demonic_amount)
				_apply_attitude(npc, amt, effect_lines)
			"set_flag":
				var fn: String = str(fx.get("flag", ""))
				if fn != "":
					set_npc_flag(npc, fn, true)


func _spend_focus_time(session: GameSession, amount: float, effect_lines: Array) -> void:
	if amount <= 0.0:
		return
	session.season_time_used = clampf(session.season_time_used + amount, 0.0, 1.0)
	session.player.season_time_used = session.season_time_used
	effect_lines.append(
		(
			"Spent %.2f season (focus yield now %d%%)."
			% [amount, int(roundf(InteractionRules.focus_yield_share(session.season_time_used) * 100.0))]
		)
	)


func _complete_visits(player: Character, npc_id: String, effect_lines: Array, npc_name: String) -> Array:
	var done: Array = []
	for raw_v in player.active_visits:
		if raw_v is Dictionary:
			var v: Dictionary = raw_v as Dictionary
			if str(v.get("npc_id", "")) == npc_id and not bool(v.get("completed", false)):
				v["completed"] = true
				done.append(str(v.get("quest_id", "")))
				effect_lines.append("Visit stage completed: met %s." % npc_name)
	return done


func _first_effect(verb: Dictionary, eff_type: String) -> Dictionary:
	for raw in Array(verb.get("accept_effects", [])):
		if raw is Dictionary and str((raw as Dictionary).get("type", "")) == eff_type:
			return raw as Dictionary
	return {}


func _is_haggled(npc: Dictionary, season_now: int) -> bool:
	var flags: Dictionary = InteractionRules.npc_flags(npc)
	return flags.has("haggled_season") and int(flags.get("haggled_season", -9999)) == season_now


func _talent_tier(player: Character, talent_id: String) -> int:
	for entry in Array(Dictionary(player.npc_traits).get("talent", [])):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == talent_id:
			return clampi(int((entry as Dictionary).get("tier", 1)), 1, 3)
		if str(entry) == talent_id:
			return 1
	return 1


func _known_others(player: Character, exclude_npc_id: String) -> Array:
	var seen := {}
	var out: Array = []
	for pid in player.met_list:
		var s: String = str(pid)
		if s == "" or s == player.id or s == exclude_npc_id or seen.has(s):
			continue
		var rec: Dictionary = _db.get_record("people", s)
		if not rec.is_empty() and bool(rec.get("alive", false)) and not bool(rec.get("is_beast", false)):
			seen[s] = true
			out.append(rec)
	for p in _db.living():
		var s: String = str(p.id)
		if (
			s != player.id
			and s != exclude_npc_id
			and not seen.has(s)
			and not bool(p.get("is_beast", false))
			and bool(p.get("met_player", false))
		):
			seen[s] = true
			out.append(p)
	return out


func _extra_score_mods(verb_id: String, player_id: String, npc: Dictionary) -> Dictionary:
	if verb_id == "help":
		var npc_id: String = str(npc.get("id", ""))
		for loan in loans_of(_db, player_id):
			if (
				str(loan.get("status", "")) == "overdue"
				and str(loan.get("lender_id", "")) != npc_id
				and _npc_knows_lender(npc, _db.get_record("people", str(loan.lender_id)))
			):
				return {"Unpaid overdue loan": -30.0}
	return {}


func _npc_knows_lender(npc: Dictionary, lender: Dictionary) -> bool:
	if lender.is_empty():
		return false
	for k in ["sect_id", "location_id"]:
		var v: String = str(npc.get(k, ""))
		if v != "" and v == str(lender.get(k, "")):
			return true
	return Ties.enabled(_gd) and not _db.tie_between(str(npc.id), str(lender.id)).is_empty()


func _player_win_share(player: Character, sh: StatSheet, npc: Dictionary) -> float:
	var enemy: Character = Character.from_dict(npc)
	if _resolver != null and bool(_gd.combat().get("fight_engine", {}).get("enabled", false)):
		var odds: Dictionary = _resolver.fight_odds(player, sh, enemy)
		if bool(odds.get("ran", false)):
			return float(odds.chance)
	var mine: float = CombatPower.compute(player, _gd, _db, sh).total
	return clampf(mine / maxf(mine + maxf(1.0, _builds.power_of(enemy)), 1.0), 0.05, 0.95)


func _reveal_unknown_place(session: GameSession, npc: Dictionary) -> String:
	if session.knowledge == null:
		return ""
	var k: MapKnowledge = session.knowledge
	var candidates: Array = []
	for pid in Array(npc.get("known_places", [])) + Array(npc.get("visited", [])):
		var s: String = str(pid)
		if s != "" and not candidates.has(s):
			candidates.append(s)
	for pid in candidates:
		var p: Dictionary = _db.get_record("places", str(pid))
		if not p.is_empty() and not bool(p.get("hidden", false)) and not k.knows_place(str(pid)):
			k.places[str(pid)] = true
			return str(pid)
	var reg_id: String = str(
		_db.get_record("places", str(npc.get("location_id", session.player.location_id))).get("region_id", "")
	)
	if reg_id != "":
		for p in _db.all("places"):
			if (
				str(p.get("region_id", "")) == reg_id
				and not bool(p.get("hidden", false))
				and not k.knows_place(str(p.id))
			):
				k.places[str(p.id)] = true
				return str(p.id)
	return ""


func _reveal_place_by_cid(session: GameSession, place_cid: int) -> String:
	if place_cid <= 0 or session.knowledge == null or _db == null:
		return ""
	for p in _db.all("places"):
		var pd: Dictionary = p as Dictionary
		if pd.has("continent_id") and pd["continent_id"] != null and int(pd["continent_id"]) == place_cid:
			var pid: String = str(pd.get("id", ""))
			if pid != "" and not bool(pd.get("hidden", false)) and not session.knowledge.knows_place(pid):
				session.knowledge.places[pid] = true
				return pid
			return ""
	return ""


func _pull_news_item(session: GameSession, npc: Dictionary, season_now: int, params: Dictionary = {}) -> Dictionary:
	# 1. An unknown place the NPC knows.
	var pid: String = _reveal_unknown_place(session, npc)
	if pid != "":
		var pname: String = _place_name(pid)
		return {
			"kind": "place",
			"place_id": pid,
			"rumour": "địa danh %s ở gần đây rất đáng lưu ý" % pname,
			"note": "Learned of place: %s." % pname
		}
	if session.knowledge != null:
		for raw_c in Array(npc.get("clues", [])):
			if not (raw_c is Dictionary):
				continue
			var c: Dictionary = raw_c as Dictionary
			var slot: String = str(c.get("slot", ""))
			if slot != "" and not session.knowledge.clues.any(func(x): return str(x.get("slot", "")) == slot):
				var copy_c: Dictionary = c.duplicate(true)
				copy_c["heard_from"] = str(npc.id)
				session.knowledge.clues.append(copy_c)
				if bool(copy_c.get("false", false)) and NpcTraits.held(npc).has("deceitful"):
					set_npc_flag(npc, "passed_false_clue", true)
				return {
					"kind": "clue",
					"slot": slot,
					"rumour": "một manh mối bí ẩn trong vùng",
					"note": "Learned a clue from %s." % str(npc.name)
				}
	# 3. A recent WorldDB event (4 seasons for local/sect events; 8 seasons continent-wide for scripted world events).
	var seen_ev: Array = Array(npc.get("shared_news_events", []))
	var spyr: int = int(_gd.cultivation_rules().seasons_per_year)
	var npc_place: String = str(npc.get("location_id", ""))
	var npc_sect: String = str(npc.get("sect_id", ""))
	var locale_opts: Dictionary = (
		Dictionary(params.get("locale_opts", {})) if params.get("locale_opts", null) is Dictionary else {}
	)
	var prefer_en: bool = str(locale_opts.get("locale", "")).begins_with("en")
	var all_ev: Array = _db.all("events")
	for i in range(all_ev.size() - 1, -1, -1):
		var ev: Dictionary = all_ev[i]
		var eid: String = str(ev.get("id", ""))
		if eid == "" or seen_ev.has(eid) or _EventEngine.is_hidden_chronicle(ev):
			continue
		var ev_abs: int = int(ev.get("year", 0)) * spyr + int(ev.get("season", 0))
		var edata: Dictionary = Dictionary(ev.get("data", {}))
		var is_scripted: bool = bool(edata.get("scripted", false))
		var max_age: int = 8 if is_scripted else 4
		if season_now - ev_abs > max_age or ev_abs > season_now:
			continue
		var etype: String = str(ev.get("type", ""))
		if etype.begins_with("interaction_") or etype == "player_born":
			continue
		var relevant: bool = (
			is_scripted
			or Array(ev.get("places", [])).has(npc_place)
			or (npc_sect != "" and Array(ev.get("people", [])).has(npc_sect))
		)
		if not relevant:
			continue
		var raw_txt: String = ""
		if is_scripted:
			if prefer_en:
				raw_txt = str(edata.get("headline_en", edata.get("text_en", ""))).strip_edges()
			if raw_txt == "":
				raw_txt = str(edata.get("headline_vi", "")).strip_edges()
		if raw_txt == "":
			raw_txt = str(ev.get("text", "")).strip_edges()
		if raw_txt != "":
			seen_ev.append(eid)
			npc["shared_news_events"] = seen_ev
			var txt: String = raw_txt.trim_suffix(".")
			return {
				"kind": "event",
				"event_id": eid,
				"scripted": is_scripted,
				"rumour": txt,
				"note": "News: %s." % txt,
			}
	# 4. Unshared authored regional rumour (tracks shared_regional_rumours; reveals non-hidden place_cid).
	var seen_rr: Array = Array(npc.get("shared_regional_rumours", []))
	var raw_lines_v: Variant = params.get("raw_lines", null)
	var rr: Dictionary = DialogueVoice.pick_regional_rumour(
		_gd, _db, npc, season_now, seen_rr, raw_lines_v, session.seed_value
	)
	if not rr.is_empty():
		var rrid: String = str(rr.get("id", "")).strip_edges()
		if rrid != "":
			seen_rr.append(rrid)
			npc["shared_regional_rumours"] = seen_rr
		var revealed_pid: String = ""
		var pcid: int = int(rr.get("place_cid", 0))
		if pcid > 0:
			revealed_pid = _reveal_place_by_cid(session, pcid)
		var rtxt: String = str(rr.get("text", "")).strip_edges().trim_suffix(".")
		var note_s: String = "Rumour: %s." % rtxt
		if revealed_pid != "":
			note_s += " (Marked %s on map.)" % _place_name(revealed_pid)
		return {
			"kind": "regional_rumour",
			"rumour_id": rrid,
			"story_id": str(rr.get("story_id", "")),
			"place_cid": pcid,
			"place_id": revealed_pid,
			"rumour": rtxt,
			"note": note_s,
		}
	return {}


func _pull_history_lore(session: GameSession, npc: Dictionary) -> Dictionary:
	var seen: Array = Array(npc.get("shared_history_events", []))
	var lines: Array = []
	var event_ids: Array[String] = []
	var npc_sect: String = str(npc.get("sect_id", ""))
	var npc_place: String = str(npc.get("location_id", ""))
	var npc_id: String = str(npc.id)
	var all_ev: Array = _db.all("events")
	for i in range(all_ev.size() - 1, -1, -1):
		var ev: Dictionary = all_ev[i]
		var eid: String = str(ev.get("id", ""))
		var txt: String = str(ev.get("text", "")).strip_edges()
		if eid == "" or seen.has(eid) or _EventEngine.is_hidden_chronicle(ev) or txt == "":
			continue
		if (
			Array(ev.get("people", [])).has(npc_id)
			or (npc_sect != "" and Array(ev.get("people", [])).has(npc_sect))
			or Array(ev.get("places", [])).has(npc_place)
		):
			seen.append(eid)
			event_ids.append(eid)
			lines.append(txt.trim_suffix("."))
			if lines.size() >= 2:
				break
	if not lines.is_empty():
		npc["shared_history_events"] = seen
		return {"kind": "events", "event_ids": event_ids, "lines": lines, "summary": "; ".join(lines)}
	var pid: String = _reveal_unknown_place(session, npc)
	return (
		{"kind": "place", "place_id": pid, "summary": "di tích cổ %s từng xuất hiện trong sử sách" % _place_name(pid)}
		if pid != ""
		else {}
	)


func _stamp_one_rumour_pid(
	session: GameSession, pid: String, season_now: int, stamped: Dictionary, out: Array[String]
) -> void:
	var clean_pid: String = pid.strip_edges()
	if clean_pid == "" or stamped.has(clean_pid):
		return
	if session.player != null and clean_pid == str(session.player.id):
		return
	var rec: Dictionary = _db.peek_record("people", clean_pid)
	if rec.is_empty() or not bool(rec.get("alive", false)) or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
		return
	session.knowledge.mark_rumour_seen(clean_pid, season_now)
	stamped[clean_pid] = true
	out.append(clean_pid)


func _stamp_rumour_seen_from_news(
	session: GameSession, npc: Dictionary, shared: Dictionary, season_now: int
) -> Array[String]:
	var out: Array[String] = []
	if session == null or session.knowledge == null or _db == null:
		return out
	var stamped: Dictionary = {}
	var npc_id: String = str(npc.get("id", "")).strip_edges()
	var npc_place: String = str(npc.get("location_id", "")).strip_edges()
	_stamp_one_rumour_pid(session, npc_id, season_now, stamped, out)
	# 1. Subjects named in a shared WorldDB news event.
	if str(shared.get("kind", "")) == "event":
		var eid: String = str(shared.get("event_id", "")).strip_edges()
		if eid != "":
			var ev: Dictionary = _db.peek_record("events", eid)
			for raw_p in Array(ev.get("people", [])):
				_stamp_one_rumour_pid(session, str(raw_p), season_now, stamped, out)
	# 2. Spoken-to NPC's direct ties (master, disciples, spouse, friends, rivals).
	if npc_id != "":
		for raw_tie in _db.ties_of(npc_id):
			if not (raw_tie is Dictionary):
				continue
			var trec: Dictionary = raw_tie as Dictionary
			var a_id: String = str(trec.get("a", ""))
			var b_id: String = str(trec.get("b", ""))
			var other_id: String = b_id if a_id == npc_id else a_id
			_stamp_one_rumour_pid(session, other_id, season_now, stamped, out)
	# 3. Active travelers departing from, passing through, or heading to the current place.
	if npc_place != "":
		var people_tbl: Dictionary = _db.table_view("people")
		for tid in NpcTravelResolver.active_traveler_ids(_db):
			var raw_tr: Variant = people_tbl.get(tid, null)
			if not (raw_tr is Dictionary):
				continue
			var tr_rec: Dictionary = raw_tr as Dictionary
			var ag_v: Variant = tr_rec.get("agent", null)
			if not (ag_v is Dictionary):
				continue
			var tv: Variant = (ag_v as Dictionary).get("travel", null)
			if not (tv is Dictionary):
				continue
			var tr: Dictionary = tv as Dictionary
			if (
				str(tr.get("origin_id", "")) == npc_place
				or str(tr.get("dest_id", "")) == npc_place
				or str(tr.get("route_step_id", "")) == npc_place
			):
				_stamp_one_rumour_pid(session, tid, season_now, stamped, out)
		# 4. Co-located NPCs carrying active agency or notable status at the current place.
		for raw_loc_p in _db.living():
			if not (raw_loc_p is Dictionary):
				continue
			var lp: Dictionary = raw_loc_p as Dictionary
			if str(lp.get("location_id", "")) != npc_place:
				continue
			if (
				lp.has("agent")
				or str(lp.get("sect_rank", "")) != ""
				or int(lp.get("realm_index", 0)) >= 2
			):
				_stamp_one_rumour_pid(session, str(lp.get("id", "")), season_now, stamped, out)
	return out


func _stamp_rumour_seen_from_history(
	session: GameSession, npc: Dictionary, hist: Dictionary, season_now: int
) -> Array[String]:
	var out: Array[String] = []
	if session == null or session.knowledge == null or _db == null:
		return out
	var stamped: Dictionary = {}
	_stamp_one_rumour_pid(session, str(npc.get("id", "")), season_now, stamped, out)
	for raw_eid in Array(hist.get("event_ids", [])):
		var eid: String = str(raw_eid).strip_edges()
		if eid == "":
			continue
		var ev: Dictionary = _db.peek_record("events", eid)
		for raw_p in Array(ev.get("people", [])):
			_stamp_one_rumour_pid(session, str(raw_p), season_now, stamped, out)
	return out


func _outbound_market() -> Market:
	if _market == null:
		_market = Market.new(_gd, _db, _items)
	return _market


func _validate_player_outbound_item(
	player: Character, item_id: String, require_rarity2: bool, allow_natal: bool
) -> Dictionary:
	var vchk: Dictionary = _outbound_market().validate_npc_outbound(player, player.location_id, item_id)
	if not bool(vchk.ok):
		return vchk
	var it: Dictionary = vchk.item
	if require_rarity2 and ItemRarity.of(_gd, it) < 2:
		return {
			"ok": false,
			"reason": "rarity_too_low",
			"code": "rarity_too_low",
			"message": "Curio must be rarity 2 or higher.",
			"item": it
		}
	if not allow_natal and bool(vchk.get("is_natal", false)):
		return {
			"ok": false,
			"reason": "natal_confirm_required",
			"code": "natal_confirm_required",
			"message": "Confirm breaking your Natal Treasure bond first.",
			"item": it,
			"is_natal": true,
			"natal_seasons": int(vchk.get("natal_seasons", 0))
		}
	return vchk


func _pick_curio(player: Character, item_id: String, allow_natal: bool = false) -> Dictionary:
	if item_id != "":
		var v: Dictionary = _validate_player_outbound_item(player, item_id, true, allow_natal)
		return v.item if bool(v.ok) else {}
	for it in _db.items_of(player.id):
		if bool(_validate_player_outbound_item(player, str(it.get("id", "")), true, false).ok):
			return it
	return {}


func _transfer_single_item(item: Dictionary, new_owner_id: String) -> String:
	if int(item.get("qty", 1)) > 1:
		item["qty"] = int(item.qty) - 1
		var copy: Dictionary = item.duplicate(true)
		copy.erase("id")
		copy["qty"] = 1
		copy["owner_id"] = new_owner_id
		return _db.add("items", copy)
	_db.give_item(str(item.id), new_owner_id)
	return str(item.id)


func _make_manual_copy(def: Dictionary, owner_id: String) -> Dictionary:
	var tier_rank: int = int(def.get("tier", 0))
	var tier_rec: Dictionary = _gd.cong_phap_tier(tier_rank)
	return {
		"kind": "cong_phap",
		"name": str(def.get("name", "Bí tịch")),
		"tech_id": str(def.get("tech_id", "")),
		"tier": tier_rank,
		"tier_name": str(tier_rec.get("name", "")),
		"tech_kind": str(def.get("tech_kind", "main")),
		"names": Array(def.get("names", [])).duplicate(),
		"layers": int(def.get("layers", int(tier_rec.get("layers", 3)))),
		"bonuses": Array(def.get("bonuses", [])).duplicate(true),
		"passives": Array(def.get("passives", [])).duplicate(true),
		"effects": Array(def.get("effects", [])).duplicate(true),
		"abilities": Array(def.get("abilities", [])).duplicate(true),
		"seal_clusters": Array(def.get("seal_clusters", [])).duplicate(),
		"origin": str(def.get("origin", "copied")),
		"value": int(tier_rec.get("value", 50)),
		"owner_id": owner_id,
	}


func _add_loan(lender_id: String, borrower_id: String, amount: int, taken_season: int, due_season: int) -> Dictionary:
	var rec: Dictionary = _db.get_record("world", LOANS_REC)
	if rec.is_empty():
		rec = {"id": LOANS_REC, "next_id": 1, "items": []}
		_db.add("world", rec)
	var lid: int = int(rec.get("next_id", Array(rec.items).size() + 1))
	rec["next_id"] = lid + 1
	var loan := {
		"id": "loan_%d" % lid,
		"lender_id": lender_id,
		"borrower_id": borrower_id,
		"amount": amount,
		"taken_season": taken_season,
		"due_season": due_season,
		"status": "open",
		"follow_up_scheduled": false
	}
	var items: Array = rec.items as Array
	items.append(loan)
	var db_id: int = _db.get_instance_id()
	var n: int = items.size()
	for pair in [[_open_loans_seeded, _open_loans_cache], [_active_loans_seeded, _active_loans_cache]]:
		if pair[0].has(db_id) and int(pair[0][db_id]) == n - 1:
			(pair[1][db_id] as Array).append(loan)
			pair[0][db_id] = n
	return loan


## Session-callable wrapper for dispatching a living disciple (`su_do`) on a regional errand via `Ties.errand()`.
func dispatch_disciple_errand(
	player: Character, disciple_id: String, rng: RandomNumberGenerator, season_now: int
) -> Dictionary:
	return Ties.dispatch_disciple_errand(_gd, _db, player, disciple_id, rng, season_now)


## Session-callable wrapper for calling a living sworn sibling (`ket_nghia`) for emergency aid via `Ties.p_help()`.
func call_sworn_sibling_help(
	player: Character, sibling_id: String, rng: RandomNumberGenerator, season_now: int, opts: Dictionary = {}
) -> Dictionary:
	return Ties.call_sworn_sibling_help(_gd, _db, player, sibling_id, rng, season_now, opts)


func _find_loan(loan_id: String) -> Dictionary:
	for loan in loans_of(_db):
		if str(loan.get("id", "")) == loan_id:
			return loan
	return {}


static func _refresh_loan_flags(db: WorldDB, borrower_id: String, lender_id: String) -> void:
	var lender: Dictionary = db.get_record("people", lender_id)
	if lender.is_empty():
		return
	var any_open: bool = false
	var any_overdue: bool = false
	for loan in loans_of(db, borrower_id, lender_id):
		var st: String = str(loan.get("status", ""))
		any_open = any_open or st == "open" or st == "overdue"
		any_overdue = any_overdue or st == "overdue"
	if not any_open:
		clear_npc_flag(lender, "owes_loan")
	if not any_overdue:
		clear_npc_flag(lender, "owes_loan_overdue")


func _log_deed(
	year_now: int,
	season_in_year: int,
	kind: String,
	text: String,
	people: Array,
	places: Array,
	items: Array = [],
	data: Dictionary = {}
) -> String:
	return _db.log_event(year_now, season_in_year, kind, text, people, places, items, data)


func _verb_options(
	verb_id: String,
	player: Character,
	player_sheet: StatSheet,
	npc: Dictionary,
	season_now: int,
	_knowledge: MapKnowledge
) -> Array:
	match verb_id:
		"about":
			return _known_others(player, str(npc.id)).map(func(p): return {"id": str(p.id), "name": str(p.name)})
		"gift":
			var giftable: Array = []
			for it in _db.items_of(player.id):
				var iid_g: String = str(it.get("id", ""))
				var vg: Dictionary = _validate_player_outbound_item(player, iid_g, false, true)
				if bool(vg.ok):
					giftable.append(
						{
							"id": iid_g,
							"name": str(it.name),
							"value": _items.value_of(it),
							"is_natal": bool(vg.get("is_natal", false))
						}
					)
			return giftable
		"teach":
			var opts: Array = [
				{
					"id": "insight",
					"label":
					(
						"Insight (+%d%% cultivation speed next season)"
						% int(
							roundf(
								InteractionRules.teaching_insight_pct(
									_gd, int(npc.get("realm_index", 0)), player.realm_index
								)
							)
						)
					)
				}
			]
			for m in InteractionRules.teachable_manuals(_gd, npc, player):
				opts.append(
					{"id": "manual:" + str(m.tech_id), "label": "Manual: %s" % str(m.name), "tech_id": str(m.tech_id)}
				)
			return opts
		"help":
			var opts_h: Array = [
				{"id": "loan", "label": "Loan (max %d linh thạch)" % InteractionRules.loan_cap(_gd, npc)},
				{"id": "guide", "label": "Guide"}
			]
			if str(npc.get("sect_id", "")) != "" and player.sect_id != str(npc.get("sect_id", "")):
				opts_h.append({"id": "introduction", "label": "Sect introduction"})
			return opts_h
		"repay":
			return open_obligations(player.id, str(npc.id), season_now)
		"trade_curio":
			var curios: Array = []
			for it in _db.items_of(player.id):
				var iid_c: String = str(it.get("id", ""))
				if bool(_validate_player_outbound_item(player, iid_c, true, false).ok):
					curios.append({"id": iid_c, "name": str(it.name), "rarity": ItemRarity.of(_gd, it)})
			return curios
		"trade":
			var offer: Dictionary = Market.filter_npc_trade_offer(npc, InteractionRules.trade_items_for(_gd, _db, npc))
			var hag: bool = _is_haggled(npc, season_now)
			var rows: Array = []
			for it in offer.shown:
				rows.append(
					{
						"id": str(it.id),
						"name": str(it.name),
						"price": int(_market.npc_trade_prices(player, player_sheet, it, player.location_id, hag).buy),
						"locked": false
					}
				)
			for lk in offer.locked:
				rows.append(
					{
						"id": str(lk.item.id),
						"name": str(lk.item.name),
						"locked": true,
						"band_needed": str(lk.band_needed)
					}
				)
			return rows
	return []


## Returns `#30` Rule 9 / `#20` Rule 5 filtered Tier-1 trade and Tier-2 Barter catalogs for [param npc],
## guaranteeing `0` `c.equipped`, `0` `c.talisman_pouch`, and `0` `shelf_protected: true` items appear.
func npc_trade_and_barter_offers(npc: Dictionary) -> Dictionary:
	return {
		"trade": Market.filter_npc_trade_offer(npc, InteractionRules.trade_items_for(_gd, _db, npc)),
		"barter": Market.filter_npc_barter_offer(npc, _MarketBarter.npc_barter_items(_gd, _db, npc)),
	}
