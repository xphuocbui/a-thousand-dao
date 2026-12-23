class_name EventResolver
extends RefCounted
## Resolves a normalized event choice with engine rules only: pays "always" costs, rolls

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _EventBudget = preload("res://src/gameplay/events/event_budget.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _items: ItemFactory
var _alchemy: Alchemy
## Set by the session: Callable(kind: String) -> String, unseals a cluster and returns its line.
var unseal_fn: Callable
## Runs real fights when combat_rules.json fight_engine.enabled is on (ADR-0001 step 4); made on first use.
var _service: CombatService
## The last event fight, with its timeline log (the debug terminal's `fightlog`), or null; its two sides' names.
var last_fight: FightResult
var last_fight_names: Array = []
## Monotonic counter incremented every time [method fight_check] runs a real fight (MP-01).
var last_fight_seq: int = 0
## Self-contained live fight snapshot for [GameQuery] / [FightScreen] replay serialization (MP-01).
var last_fight_meta: Dictionary = {}
## Metadata of the last resolved event outcome for locale-aware presentation (Phase D P1-3).
var last_resolve_meta: Dictionary = {}
## Metadata of the last fight request passed to Combat (situation per side, ground_tags, no_heal, alarm_stepped).
var last_fight_request: Dictionary = {}
## Power Rankings rule 12: when set and enabled, a fight against a rated NPC moves both offsets at once (Formulas D).
var ratings: RatingService
## Callable() -> [game seed, season key] for Power Rankings' keyed event-fight seeds (rule 13); set by GameSession.
var rating_clock: Callable
## Formations rule 11: the last event fight's diagram Breakdown lines (both sides).
var last_diagram_lines: Array = []
## Optional callback [code]Callable(npc_id: String, cause: String) -> void[/code] set by GameSession
var kill_npc_fn: Callable
## Optional [GameSession] reference or [code]Callable[/code] used by [code]ascend_upper_realm[/code]
## so Lv 110 Ascension hooks always route through [method GameSession.attempt_ascension] (Codex #05).
var session_ref: Variant = null
var ascension_fn: Callable = Callable()
var _cached_cfg: Dictionary = {}
var _player_only_set: Dictionary = {}
var _tmp_npc_rng: RandomNumberGenerator = null
var _treasure_opts_checked: bool = false
var _treasure_has_opts: bool = false


func _ensure_cfg_sets(cfg: Dictionary) -> void:
	if is_same(_cached_cfg, cfg):
		return
	_cached_cfg = cfg
	_player_only_set = {}
	for t in Array(cfg.get("player_only_effects", [])):
		_player_only_set[str(t)] = true


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_items = items
	_alchemy = Alchemy.new(gd, db, items)


## Picks the VI or EN requirement text for the active locale (VI when the locale starts with "vi"),
## falling back to whichever text is non-empty.
static func pick_reason(vi: String, en: String) -> String:
	var want_vi: bool = TranslationServer.get_locale().to_lower().replace("-", "_").begins_with("vi")
	if want_vi:
		return vi if vi != "" else en
	return en if en != "" else vi


## Formats the post-fight Combat Belt Pill outcome clause using the active UI translation domain
## (`ui.fight.belt_pill_outcome`), with clean locale-pure fallback when headless/unit tests omit UI catalogs.
static func format_belt_pill_outcome(pill_name: String, dan_doc: float) -> String:
	if dan_doc > 0.0:
		var tox_str: String = "%.1f" % dan_doc
		var key := &"ui.fight.belt_pill_outcome"
		var dom: TranslationDomain = TranslationServer.get_or_add_domain(&"game_ui")
		if dom != null:
			var translated: String = String(dom.translate(key))
			if translated != "" and translated != String(key):
				var filled: String = translated.replace("{p0}", pill_name).replace("{p1}", tox_str)
				return filled if filled.begins_with(";") else ("; " + filled)
		return pick_reason(
			"; dùng đan đai %s (+%s đan độc)" % [pill_name, tox_str],
			"; belt pill %s (+%s pill toxicity)" % [pill_name, tox_str]
		)
	return pick_reason(
		"; dùng đan đai %s" % pill_name,
		"; belt pill %s" % pill_name
	)


## Returns true if [param fx] is a Dao Companion pin/marriage effect (`tie_add`/`tie_strengthen` with
## `kind == "dao_lu"`, or explicit `pin_dao_lu`/`add_dao_lu`/`marry` effect types).
static func _is_dao_lu_pin_effect(fx: Variant) -> bool:
	if not (fx is Dictionary):
		return false
	var d: Dictionary = fx as Dictionary
	var ft: String = str(d.get("type", ""))
	if ft in ["pin_dao_lu", "add_dao_lu", "marry"]:
		return true
	if ft in ["tie_add", "tie_strengthen"] and str(d.get("kind", "")) == "dao_lu":
		return true
	return false


static func _collect_dao_lu_effects(effects: Array) -> Array:
	var out: Array = []
	for fx in effects:
		if _is_dao_lu_pin_effect(fx):
			out.append(fx as Dictionary)
	return out


static func _collect_choice_dao_lu_effects(choice: Dictionary) -> Array:
	var out: Array = []
	var av: Variant = choice.get("always", [])
	if av is Array:
		out.append_array(_collect_dao_lu_effects(av as Array))
	for br in ["success", "failure"]:
		var bv: Variant = choice.get(br, null)
		if bv is Dictionary:
			var ev: Variant = (bv as Dictionary).get("effects", [])
			if ev is Array:
				out.append_array(_collect_dao_lu_effects(ev as Array))
	return out


static func _event_requires_attainable_dao_lu(event: Dictionary, fx: Dictionary) -> bool:
	if fx.has("require_attainable"):
		return bool(fx.get("require_attainable", true))
	if event.has("require_attainable"):
		return bool(event.get("require_attainable", true))
	var is_story_ev: bool = str(event.get("kind", "")) == "story" or str(event.get("story_id", "")) != ""
	return not is_story_ev


func _check_dao_lu_effects_for_player(c: Character, event: Dictionary, fxs: Array) -> Dictionary:
	var dl_fxs: Array = _collect_dao_lu_effects(fxs)
	if dl_fxs.is_empty():
		return {"ok": true, "blocked": false, "pairs": []}
	var pairs: Array = []
	for dl_fx in dl_fxs:
		var fx: Dictionary = dl_fx as Dictionary
		var other_id: String = _resolve_npc_target(str(fx.get("npc", "event_npc")), event)
		if c == null or _db == null or other_id == "" or other_id == c.id:
			var inv_it: Array = [{"code": "invalid_pair", "params": {}}]
			return {
				"ok": false,
				"blocked": true,
				"structural_block": true,
				"reason": InteractionRules.localized_reason(inv_it[0]),
				"reason_items": inv_it,
				"target_id": other_id,
			}
		if c.age < InteractionRules.ROMANCE_MIN_AGE:
			var ua_it: Array = [{"code": "underage", "params": {}}]
			return {
				"ok": false,
				"blocked": true,
				"structural_block": true,
				"reason": InteractionRules.localized_reason(ua_it[0]),
				"reason_items": ua_it,
				"target_id": other_id,
			}
		var req_att: bool = _event_requires_attainable_dao_lu(event, fx)
		var elig: Dictionary
		var has_db_player: bool = c.id != "" and not _db.peek_record("people", c.id).is_empty()
		if has_db_player:
			elig = InteractionRules.can_pair_dao_lu_in_event(_gd, _db, c.id, other_id, req_att)
			# Also guard against unsynced in-memory player vow/marriage state.
			if bool(elig.get("eligible", false)) and not bool(elig.get("already_spouses", false)):
				var mem_ms: String = c.marital_status.strip_edges().to_lower()
				if mem_ms in InteractionRules.STRUCTURAL_MARITAL_BLOCKS:
					var ms_it: Array = [{"code": mem_ms, "params": {}}]
					return {
						"ok": false,
						"blocked": true,
						"structural_block": true,
						"reason": InteractionRules.localized_reason(ms_it[0]),
						"reason_items": ms_it,
						"target_id": other_id,
					}
		else:
			var other_rec: Dictionary = _db.peek_record("people", other_id)
			if other_rec.is_empty() or not bool(other_rec.get("alive", true)):
				var dead_it: Array = [{"code": "missing_or_dead", "params": {}}]
				return {
					"ok": false,
					"blocked": true,
					"structural_block": true,
					"reason": InteractionRules.localized_reason(dead_it[0]),
					"reason_items": dead_it,
					"target_id": other_id,
				}
			var rel: Dictionary = InteractionRules.is_romance_eligible(_gd, _db, c, other_rec, "dao_lu")
			var is_st: bool = bool(rel.get("structural_block", false))
			var a_codes: Array = Array(rel.get("attainable_codes", []))
			var is_el: bool = (not is_st) and (a_codes.is_empty() if req_att else true)
			elig = {
				"eligible": is_el,
				"already_spouses": false,
				"structural_block": is_st,
				"reason_items":
				Array(rel.get("structural_reason_items", []))
				if is_st
				else (Array(rel.get("attainable_reason_items", [])) if req_att else []),
				"reason": str(rel.get("reason", "")) if (is_st or req_att) else "",
			}
		if not bool(elig.get("eligible", false)):
			return {
				"ok": false,
				"blocked": true,
				"structural_block": bool(elig.get("structural_block", false)),
				"reason": str(elig.get("reason", "")),
				"reason_items": Array(elig.get("reason_items", [])).duplicate(true),
				"target_id": other_id,
			}
		pairs.append(
			{
				"other_id": other_id,
				"fx": fx,
				"already_spouses": bool(elig.get("already_spouses", false)),
			}
		)
	return {"ok": true, "blocked": false, "pairs": pairs}


func _commit_dao_lu_effects_for_player(
	c: Character, event: Dictionary, fxs: Array, now_season: int, rctx: Dictionary
) -> Dictionary:
	var chk: Dictionary = _check_dao_lu_effects_for_player(c, event, fxs)
	if not bool(chk.get("ok", false)):
		return chk
	var pairs: Array = Array(chk.get("pairs", []))
	if pairs.is_empty():
		return {"ok": true, "blocked": false}
	var pre: Dictionary = (
		rctx.get("dao_lu_precommitted", {}) as Dictionary if rctx.get("dao_lu_precommitted", null) is Dictionary else {}
	)
	var is_story_ev: bool = str(event.get("kind", "")) == "story" or str(event.get("story_id", "")) != ""
	for pair_v in pairs:
		var pair: Dictionary = pair_v as Dictionary
		var other_id: String = str(pair.other_id)
		var fx: Dictionary = pair.fx as Dictionary
		if pre.has(other_id):
			continue
		if not Ties.enabled(_gd):
			continue
		var is_authored: bool = bool(fx.get("authored", is_story_ev))
		var pin_opts := {
			"allow_taboo": bool(fx.get("allow_taboo", false)),
			"allow_vow_override": bool(fx.get("allow_vow_override", false)),
		}
		var pin_res: Dictionary = Ties.pin_dao_lu(_gd, _db, c.id, other_id, now_season, is_authored, pin_opts)
		if not bool(pin_res.get("ok", false)):
			var err_code: String = str(pin_res.get("code", "invalid_pair"))
			var err_items: Array = [{"code": err_code, "params": {}}]
			return {
				"ok": false,
				"blocked": true,
				"structural_block": true,
				"reason": str(pin_res.get("reason", InteractionRules.localized_reason(err_items[0]))),
				"reason_items": err_items,
				"target_id": other_id,
			}
		c.marital_status = "married"
		_db.mark_hook_dirty(c.id)
		_db.mark_hook_dirty(other_id)
		pre[other_id] = pin_res
	rctx["dao_lu_precommitted"] = pre
	return {"ok": true, "blocked": false}


func _blocked_dao_lu_result(
	event: Dictionary, choice: Dictionary, index: int, blk: Dictionary, warnings: Array
) -> Dictionary:
	var ev_tid: String = str(event.get("template_id", ""))
	var ev_dom: String = str(event.get("source_domain", ""))
	var orig_ci: int = int(choice.get("orig_idx", index))
	var ev_subs: Dictionary = (
		Dictionary(event.get("subs", {})).duplicate(true)
		if event.get("subs", null) is Dictionary
		else {}
	)
	var b_reason: String = str(blk.get("reason", ""))
	var b_items: Array = Array(blk.get("reason_items", [])).duplicate(true)
	last_resolve_meta = {
		"ok": false,
		"blocked": true,
		"dao_lu_blocked": true,
		"error": "dao_lu_blocked",
		"reason": b_reason,
		"reason_items": b_items,
		"template_id": ev_tid,
		"source_domain": ev_dom,
		"choice_index": index,
		"orig_choice_index": orig_ci,
		"success": false,
		"paid": 0,
		"budget_empty": false,
		"used_empty_text": false,
		"outcome_text": "",
		"choice_label": str(choice.get("label", "")),
		"subs": ev_subs,
	}
	return {
		"ok": false,
		"success": false,
		"locked": false,
		"blocked": true,
		"dao_lu_blocked": true,
		"structural_block": bool(blk.get("structural_block", false)),
		"error": "dao_lu_blocked",
		"reason": b_reason,
		"reason_items": b_items,
		"lines": [],
		"items": [],
		"died": false,
		"ascended": false,
		"check_line": "",
		"outcome_text": "",
		"mercy_npc_id": "",
		"mercy_pending": false,
		"mercy_target_id": "",
		"tame_offer": {},
		"tame_pending": false,
		"tame_result": {},
		"warnings": warnings,
		"paid": 0,
		"budget_empty": false,
		"co_duyen_granted": false,
		"scheduled_followups": [],
		"story_actions": [],
		"uncovered_chronicles": [],
		"dao_glimpse": {},
		"events": [],
		"talisman_used": [],
		"talisman_unslotted": [],
		"template_id": ev_tid,
		"source_domain": ev_dom,
		"choice_index": index,
		"orig_choice_index": orig_ci,
		"used_empty_text": false,
		"subs": ev_subs,
	}


func _commit_dao_lu_effects_for_npc(
	pid: String, other_id: String, event: Dictionary, fxs: Array, abs_season: int, precommitted: Dictionary
) -> Dictionary:
	var dl_fxs: Array = _collect_dao_lu_effects(fxs)
	if dl_fxs.is_empty():
		return {"ok": true, "blocked": false}
	var is_story_ev: bool = str(event.get("kind", "")) == "story" or str(event.get("story_id", "")) != ""
	for dl_fx in dl_fxs:
		var fx: Dictionary = dl_fx as Dictionary
		var req_att: bool = _event_requires_attainable_dao_lu(event, fx)
		var elig: Dictionary = InteractionRules.can_pair_dao_lu_in_event(_gd, _db, pid, other_id, req_att)
		if not bool(elig.get("eligible", false)):
			return {
				"ok": false,
				"blocked": true,
				"structural_block": bool(elig.get("structural_block", false)),
				"reason": str(elig.get("reason", "")),
				"reason_items": Array(elig.get("reason_items", [])).duplicate(true),
			}
		if not Ties.enabled(_gd) or precommitted.has(other_id):
			continue
		var is_authored: bool = bool(fx.get("authored", is_story_ev))
		var pin_opts := {
			"allow_taboo": bool(fx.get("allow_taboo", false)),
			"allow_vow_override": bool(fx.get("allow_vow_override", false)),
		}
		var pin_res: Dictionary = Ties.pin_dao_lu(_gd, _db, pid, other_id, abs_season, is_authored, pin_opts)
		if not bool(pin_res.get("ok", false)):
			return {
				"ok": false,
				"blocked": true,
				"structural_block": true,
				"reason": str(pin_res.get("reason", "")),
				"reason_items": [{"code": str(pin_res.get("code", "invalid_pair")), "params": {}}],
			}
		_db.mark_hook_dirty(pid)
		_db.mark_hook_dirty(other_id)
		precommitted[other_id] = pin_res
	return {"ok": true, "blocked": false}


## True if the player can choose option [param index] (not locked and can afford its "always" costs).
## Returns [code]{ok, reason, ...}[/code] plus special-branch metadata when present.
func can_choose(c: Character, event: Dictionary, index: int) -> Dictionary:
	var choices: Array = Array(event.get("choices", []))
	if index < 0 or index >= choices.size():
		return {"ok": false, "reason": "choose 1..%d" % choices.size()}
	var ch: Dictionary = choices[index] as Dictionary if choices[index] is Dictionary else {}
	var is_special: bool = bool(ch.get("special_branch", false))
	var r_vi: String = str(ch.get("lock_reason_vi", ""))
	var r_en: String = str(ch.get("lock_reason_en", ""))
	# Bare "unlocked" phrase (no "Requires" label); falls back to the lock reason for explicit hints.
	var u_vi: String = str(ch.get("unlock_reason_vi", r_vi))
	var u_en: String = str(ch.get("unlock_reason_en", r_en))
	if bool(ch.get("locked", false)):
		return {
			"ok": false,
			"locked": true,
			"special_branch": true,
			"reason": pick_reason(r_vi, r_en),
			"reason_vi": r_vi,
			"reason_en": r_en,
		}
	for fx in Array(ch.get("always", [])):
		if fx.type == "linh_thach" and float(fx.amount) < 0.0 and c.linh_thach < int(-float(fx.amount)):
			var res_cost := {
				"ok": false,
				"reason": "needs %d linh thạch (you have %d)" % [int(-float(fx.amount)), c.linh_thach],
			}
			if is_special:
				res_cost["special_branch"] = true
				res_cost["locked"] = false
				res_cost["unlock_reason_vi"] = u_vi
				res_cost["unlock_reason_en"] = u_en
			return res_cost
	var dl_fxs: Array = _collect_choice_dao_lu_effects(ch)
	if not dl_fxs.is_empty():
		var dl_chk: Dictionary = _check_dao_lu_effects_for_player(c, event, dl_fxs)
		if not bool(dl_chk.get("ok", false)):
			var res_dl := {
				"ok": false,
				"blocked": true,
				"dao_lu_blocked": true,
				"structural_block": bool(dl_chk.get("structural_block", false)),
				"reason": str(dl_chk.get("reason", "")),
				"reason_items": Array(dl_chk.get("reason_items", [])).duplicate(true),
			}
			if is_special:
				res_dl["special_branch"] = true
				res_dl["locked"] = false
				res_dl["unlock_reason_vi"] = u_vi
				res_dl["unlock_reason_en"] = u_en
			return res_dl
	if is_special:
		return {
			"ok": true,
			"reason": "",
			"locked": false,
			"special_branch": true,
			"unlock_reason_vi": u_vi,
			"unlock_reason_en": u_en,
		}
	return {"ok": true, "reason": ""}


## Pure read-only preview of all choices on [param event], returning an array of
## [code]{ok, pct, chance, reason, ...}[/code] dicts suitable for UI display.
func preview_choices(c: Character, sheet: StatSheet, event: Dictionary) -> Array:
	var choices: Array = Array(event.get("choices", []))
	var out: Array = []
	for i in choices.size():
		var ch: Dictionary = choices[i] as Dictionary if choices[i] is Dictionary else {}
		var allowed: Dictionary = can_choose(c, event, i)
		var is_locked: bool = bool(allowed.get("locked", ch.get("locked", false)))
		var is_special: bool = bool(allowed.get("special_branch", ch.get("special_branch", false)))
		var entry := {
			"ok": bool(allowed.get("ok", true)),
			"pct": -1,
			"chance": -1.0,
			"reason": str(allowed.get("reason", "")),
			"text": "",
		}
		if is_locked:
			var r_vi: String = str(allowed.get("reason_vi", ch.get("lock_reason_vi", "")))
			var r_en: String = str(allowed.get("reason_en", ch.get("lock_reason_en", "")))
			entry["ok"] = false
			entry["locked"] = true
			entry["special_branch"] = true
			entry["reason"] = pick_reason(r_vi, r_en)
			entry["reason_vi"] = r_vi
			entry["reason_en"] = r_en
			out.append(entry)
			continue
		if is_special:
			entry["special_branch"] = true
			entry["locked"] = false
			entry["unlock_reason_vi"] = str(allowed.get("unlock_reason_vi", ch.get("unlock_reason_vi", ch.get("lock_reason_vi", ""))))
			entry["unlock_reason_en"] = str(allowed.get("unlock_reason_en", ch.get("unlock_reason_en", ch.get("lock_reason_en", ""))))
		var chk: Dictionary = Dictionary(ch.get("check", {}))
		var ctype: String = str(chk.get("type", "none"))
		if ctype == "stat" and c != null:
			var lbl: String = str(ch.get("label", ""))
			var ev_kind: String = evade_check_kind(chk, lbl)
			var is_ev: bool = bool(chk.get("evade", false)) or ev_kind != ""
			var bd: Breakdown = stat_check_chance(c, sheet, str(chk.get("stat", "")), float(chk.get("difficulty", 50.0)), is_ev, ev_kind)
			entry["chance"] = bd.total
			entry["pct"] = roundi(bd.total * 100.0)
			entry["text"] = "%s %d vs %d" % [str(chk.get("stat", "")), int(sheet.effective(str(chk.get("stat", "")), c) if sheet != null else c.base_stat(str(chk.get("stat", "")))), int(float(chk.get("difficulty", 50.0)))]
		out.append(entry)
	return out


## Classifies a stat check into `"flee"`, `"hide"`, `"evade"` (generic evade), or `""` (non-evade).
static func evade_check_kind(check: Dictionary, choice_label: String = "") -> String:
	if str(check.get("type", "none")) != "stat":
		return ""
	var explicit: String = (
		str(check.get("evade_kind", check.get("check_kind", check.get("kind", "")))).strip_edges().to_lower()
	)
	if explicit in ["flee", "escape", "run"]:
		return "flee"
	if explicit in ["hide", "sneak", "stealth", "conceal"]:
		return "hide"
	if bool(check.get("flee", false)):
		return "flee"
	if bool(check.get("hide", false)) or bool(check.get("sneak", false)) or bool(check.get("stealth", false)):
		return "hide"
	if bool(check.get("evade", false)):
		var folded: String = TextNorm.fold(choice_label).to_lower()
		for kw in ["an minh", "lan tranh", "lang le", "len ", " len", "hide", "sneak", "stealth", "conceal"]:
			if folded.contains(kw):
				return "hide"
		for kw in ["bo chay", "chay", "thoat", "flee", "escape", "run"]:
			if folded.contains(kw):
				return "flee"
		return "evade"
	return ""


## True when [param check] accepts opt-in Swift-Step Talisman (`than_hanh`, `+20` `flee_score`).
static func is_flee_check(check: Dictionary, choice_label: String = "") -> bool:
	var k: String = evade_check_kind(check, choice_label)
	return k == "flee" or k == "evade"


## True when [param check] accepts opt-in Concealment Talisman (`an_than`, `+25` `stealth`).
static func is_hide_check(check: Dictionary, choice_label: String = "") -> bool:
	var k: String = evade_check_kind(check, choice_label)
	return k == "hide" or k == "evade"


## Chance (0..1) of passing a stat check, as a breakdown. [param evade] adds stealth
func stat_check_chance(
	c: Character, sheet: StatSheet, stat: String, difficulty: float, evade: bool = false, evade_kind: String = ""
) -> Breakdown:
	var cfg: Dictionary = _gd.budgets().check
	var v: float = sheet.effective(stat, c) if sheet != null else float(c.base_stat(stat))
	var kv: float = sheet.effective("khi_van", c) if sheet != null else float(c.base_stat("khi_van"))
	var eff_kind: String = evade_kind.strip_edges().to_lower()
	if eff_kind == "" and evade:
		eff_kind = "evade"
	var b := Breakdown.new("Check chance")
	b.base("Base", float(cfg.base))
	b.add("%s %d vs difficulty %d" % [stat, int(v), int(difficulty)], (v - difficulty) * float(cfg.per_point))
	if stat != "khi_van":
		b.add("Khí vận %d" % int(kv), (kv - float(cfg.khi_van_neutral)) * float(cfg.khi_van_per_point))
	if (evade or eff_kind == "hide" or eff_kind == "evade") and sheet != null and sheet.total("stealth") != 0.0:
		b.add(
			"Stealth %d (evading)" % int(sheet.total("stealth")),
			sheet.total("stealth") * float(cfg.get("stealth_per_point", 0.0))
		)
	if (eff_kind == "flee" or eff_kind == "evade") and sheet != null and sheet.total("flee_score") != 0.0:
		var flee_per_pt: float = float(cfg.get("flee_per_point", cfg.get("per_point", 0.01)))
		b.add("Flee score %d (fleeing)" % int(sheet.total("flee_score")), sheet.total("flee_score") * flee_per_pt)
	b.clamp_to(float(cfg.min), float(cfg.max))
	return b


## Computes effective per-side combat situations for [param c] at [param place_id] given [param raw_situation]
static func effective_situations(
	c: Character, db: WorldDB, raw_situation: int, ground_tags: Array, place_id: String = ""
) -> Dictionary:
	var sit_a: int = raw_situation
	var sit_b: int = raw_situation
	var stepped: bool = false
	var eff_place: String = place_id if place_id != "" else (c.location_id if c != null else "")
	var at_abode: bool = c != null and c.home_id != "" and eff_place != "" and eff_place == c.home_id
	if not at_abode:
		for tg in ground_tags:
			if str(tg) == "own_abode":
				at_abode = true
				break
	if at_abode and c != null and has_active_alarm_array(c, db, eff_place):
		if sit_a == FightRequest.Situation.BLIND:
			sit_a = FightRequest.Situation.AMBUSH
			stepped = true
		elif sit_a == FightRequest.Situation.AMBUSH:
			sit_a = FightRequest.Situation.FORESEEN
			stepped = true
	return {"a": sit_a, "b": sit_b, "alarm_stepped": stepped}


## True when [param c] holds an active (non-dormant, `CaveAbode.eff_level > 0`) Alarm Array at [param place_id].
static func has_active_alarm_array(c: Character, db: WorldDB, place_id: String) -> bool:
	if c == null:
		return false
	var place: Dictionary = db.get_record("places", place_id) if (db != null and place_id != "") else {}
	var qi: Dictionary = Dictionary(place.get("qi", {}))
	var l1: Dictionary = Dictionary(Dictionary(qi.get("layer1", {})).get(c.id, {}))
	for fid in ["canh_gioi_tran", "alarm_array"]:
		var f_lv: int = int(c.formations.get(fid, 0))
		if f_lv > 0 and CaveAbode.eff_level(null, qi, c.id, "f:" + fid, f_lv, 0) > 0:
			return true
		var w_lv: int = int(l1.get(fid, 0))
		if w_lv > 0 and CaveAbode.eff_level(null, qi, c.id, "w:" + fid, w_lv, 0) > 0:
			return true
	if bool(Dictionary(qi.get("abode", {})).get("alarm_array", false)):
		return true
	if db != null and _EventStore.has_flag(db, c.id, "alarm_array", 0):
		return true
	return false


## Resolves a choice for a player character.
func resolve(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, event: Dictionary, index: int, opts: Dictionary = {}
) -> Dictionary:
	var ev_choices: Array = Array(event.get("choices", []))
	if index < 0 or index >= ev_choices.size() or not (ev_choices[index] is Dictionary):
		return {
			"ok": false,
			"success": false,
			"locked": false,
			"error": "invalid_choice_index",
			"reason": "choose 1..%d" % ev_choices.size(),
			"lines": [],
			"items": [],
			"died": false,
			"check_line": "",
			"outcome_text": "",
			"mercy_npc_id": "",
			"mercy_pending": false,
			"mercy_target_id": "",
			"tame_offer": {},
			"tame_pending": false,
			"tame_result": {},
			"warnings": ["refused invalid choice index %d" % index],
			"paid": 0,
			"budget_empty": false,
			"co_duyen_granted": false,
			"scheduled_followups": [],
			"story_actions": [],
			"uncovered_chronicles": [],
			"dao_glimpse": {},
			"events": [],
			"talisman_used": [],
			"talisman_unslotted": [],
		}
	var choice: Dictionary = ev_choices[index] as Dictionary
	if bool(choice.get("locked", false)):
		var r_vi: String = str(choice.get("lock_reason_vi", ""))
		var r_en: String = str(choice.get("lock_reason_en", ""))
		return {
			"ok": false,
			"success": false,
			"locked": true,
			"error": "locked_special_branch",
			"reason": pick_reason(r_vi, r_en),
			"reason_vi": r_vi,
			"reason_en": r_en,
			"lines": [],
			"items": [],
			"died": false,
			"check_line": "",
			"outcome_text": "",
			"mercy_npc_id": "",
			"mercy_pending": false,
			"mercy_target_id": "",
			"tame_offer": {},
			"tame_pending": false,
			"tame_result": {},
			"warnings": ["refused locked special branch choice %d" % index],
			"paid": 0,
			"budget_empty": false,
			"co_duyen_granted": false,
			"scheduled_followups": [],
			"story_actions": [],
			"uncovered_chronicles": [],
			"dao_glimpse": {},
			"events": [],
			"talisman_used": [],
			"talisman_unslotted": [],
		}
	var lines: Array = []
	var items: Array = []
	var warnings: Array = []
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	var year: int = int(opts.get("year", 0))
	var season: int = int(opts.get("season", 0))
	if year == 0 and _db != null and _db.has_record("world", "w_meta"):
		var now_t: int = Ties.now(_db)
		if now_t > 0:
			year = now_t / spy
			season = now_t % spy
	var now_season: int = int(opts.get("now_season", year * spy + season))
	var rctx := {
		"year": year,
		"season": season,
		"now_season": now_season,
		"warnings": warnings,
		"paid": 0,
		"had_zero_grant": false,
		"co_duyen_granted": false,
		"ascended": false,
		"ascension_routed": false,
		"ascension_requires_tribulation": false,
		"ascension_failed": false,
		"ascension_result": {},
		"scheduled_followups": [],
		"story_actions": [],
		"uncovered_chronicles": [],
		"dao_glimpse": {},
		"events": [],
		"game_seed": str(opts.get("game_seed", _game_seed())),
		"map_knowledge": opts.get("map_knowledge", null),
		"story_start_fn": opts.get("story_start_fn", Callable()),
		"story_stage_fn": opts.get("story_stage_fn", Callable()),
		"story_end_fn": opts.get("story_end_fn", Callable()),
		"session": opts.get("session", session_ref),
		"ascension_fn": opts.get("ascension_fn", ascension_fn),
		"tribulation_enabled": opts.get("tribulation_enabled", null),
		"dao_lu_precommitted": {},
	}
	# P0-1 / P1-1: Revalidate any Dao Companion oath choice BEFORE running `choice.always` or checks,
	# so blocked choices cannot set story flags, pay costs, roll checks, or celebrate an oath.
	var choice_dl_fxs: Array = _collect_choice_dao_lu_effects(choice)
	if not choice_dl_fxs.is_empty():
		var pre_dl_chk: Dictionary = _check_dao_lu_effects_for_player(c, event, choice_dl_fxs)
		if not bool(pre_dl_chk.get("ok", false)):
			warnings.append("blocked dao_lu choice %d: %s" % [index, str(pre_dl_chk.get("reason", ""))])
			return _blocked_dao_lu_result(event, choice, index, pre_dl_chk, warnings)
	var always_dl_commit: Dictionary = _commit_dao_lu_effects_for_player(
		c, event, Array(choice.get("always", [])), now_season, rctx
	)
	if not bool(always_dl_commit.get("ok", false)):
		warnings.append("blocked dao_lu always choice %d: %s" % [index, str(always_dl_commit.get("reason", ""))])
		return _blocked_dao_lu_result(event, choice, index, always_dl_commit, warnings)
	for fx in Array(choice.get("always", [])):
		var always_line: String = _apply(c, sheet, rng, event, fx, items, rctx)
		_mark_co_duyen_if_granted(fx, always_line, rctx)
		lines.append(always_line)
	var tame_offer: Dictionary = {}
	var tame_pending: bool = false
	var tame_result: Dictionary = {}
	var success: bool = true
	var check_line: String = ""
	var chk: Dictionary = Dictionary(choice.get("check", {"type": "none"}))
	var chk_type: String = str(chk.get("type", "none"))
	var choice_label: String = str(choice.get("label", ""))
	var ev_kind: String = evade_check_kind(chk, choice_label)
	var talisman_used: Array = []
	var talisman_unslotted: Array = []
	var ev_toggles: Dictionary = Dictionary(opts.get("event_talisman_toggles", opts.get("utility_talisman", {})))
	if chk_type == "stat" and not ev_toggles.is_empty():
		if bool(ev_toggles.get("than_hanh", false)) and is_flee_check(chk, choice_label):
			if Talismans.owned_talisman_qty(_db, c.id, "than_hanh") > 0:
				var bonus_flee: float = Talismans.event_utility_bonus(_gd, "than_hanh")
				if sheet != null and bonus_flee != 0.0:
					sheet.add_mod("Phù lục: Thần Hành Phù", "flee_score", bonus_flee)
				var cr_th: Dictionary = Talismans.consume_utility(c, _gd, _db, sheet, rng, "than_hanh")
				if bool(cr_th.get("used", false)):
					talisman_used.append(cr_th)
					talisman_unslotted.append_array(Array(cr_th.get("auto_unslotted", [])))
					lines.append("used %s%s" % [str(cr_th.name), " (preserved)" if bool(cr_th.kept) else ""])
		if bool(ev_toggles.get("an_than", false)) and is_hide_check(chk, choice_label):
			if Talismans.owned_talisman_qty(_db, c.id, "an_than") > 0:
				var bonus_st: float = Talismans.event_utility_bonus(_gd, "an_than")
				if sheet != null and bonus_st != 0.0:
					sheet.add_mod("Phù lục: Ẩn Thân Phù", "stealth", bonus_st)
				var cr_at: Dictionary = Talismans.consume_utility(c, _gd, _db, sheet, rng, "an_than")
				if bool(cr_at.get("used", false)):
					talisman_used.append(cr_at)
					talisman_unslotted.append_array(Array(cr_at.get("auto_unslotted", [])))
					lines.append("used %s%s" % [str(cr_at.name), " (preserved)" if bool(cr_at.kept) else ""])
	match chk_type:
		"stat":
			var is_ev: bool = bool(chk.get("evade", false)) or ev_kind != ""
			var chance: float = stat_check_chance(c, sheet, str(chk.get("stat", "")), float(chk.get("difficulty", 0.0)), is_ev, ev_kind).total
			var roll: float = rng.randf()
			success = roll < chance
			check_line = (
				"%s check: %.0f%% chance, roll %.0f -> %s"
				% [str(chk.get("stat", "")), chance * 100.0, roll * 100.0, "SUCCESS" if success else "FAILURE"]
			)
			if not success and c.has_capability(19) and not c.cap_used.has("19"):
				c.cap_used["19"] = true
				roll = rng.randf()
				success = roll < chance
				check_line += (
					"; Khí Vận Chi Tử rerolls %.0f -> %s" % [roll * 100.0, "SUCCESS" if success else "FAILURE"]
				)
		"combat":
			var enemy_rec: Dictionary = _db.get_record("people", str(chk.get("enemy", "")))
			var enemy := Character.from_dict(enemy_rec)
			var sit: int = _parse_situation(str(chk.get("situation", event.get("situation", "foreseen"))))
			var gtags: Array = Array(chk.get("ground_tags", event.get("ground_tags", [])))
			var no_heal: bool = bool(chk.get("no_heal", event.get("no_heal", false)))
			var fprep: Dictionary = Dictionary(opts.get("fight_prep", {}))
			var pov: Dictionary = Dictionary(opts.get("preset_override", {}))
			var ev_place_id: String = str(event.get("place_id", ""))
			var fought: Dictionary = fight_check(c, sheet, enemy, rng, sit, gtags, no_heal, fprep, pov, ev_place_id)
			if fought.ran:
				success = fought.win
				check_line = fought.line
			else:
				var mine: float = CombatPower.compute(c, _gd, _db, sheet).total
				var theirs: float = _builds.power_of(enemy)
				var duel: Dictionary = CombatPower.duel(
					mine, theirs, sheet.effective("khi_van", c), float(enemy.base_stat("khi_van")), _gd, rng
				)
				success = duel.win
				check_line = (
					"Combat: chiến lực %.0f vs %s %.0f -> %.0f%% chance, roll %.0f -> %s"
					% [
						mine,
						enemy.name,
						theirs,
						duel.chance * 100.0,
						duel.roll * 100.0,
						"VICTORY" if success else "DEFEAT"
					]
				)
				if str(fought.line) != "":
					check_line += " (%s)" % fought.line
			if success and not enemy.is_beast and c.has_capability(9):
				var p9: Dictionary = _gd.capability(9).params
				var drained: Dictionary = CultivationRules.add_tu_vi(
					c, _gd, float(p9.stage_frac) * CultivationRules.stage_cost(c, _gd)
				)
				CharacterRules.add_tam_ma(c, _gd, sheet, float(p9.tam_ma))
				lines.append("Hấp Tinh Đại Pháp: tu vi +%.0f" % (float(drained.gained) - float(drained.wasted)))
			if success and enemy.is_beast:
				var tame_ctx: Dictionary = {
					"year": year,
					"season_index": now_season,
					"event_id": str(event.get("id", event.get("template_id", "")))
				}
				if opts.has("game_seed"):
					tame_ctx["game_seed"] = int(opts.game_seed)
				if opts.has("tree"):
					tame_ctx["tree"] = opts.tree
				tame_offer = build_tame_offer(c, sheet, str(chk.get("enemy", "")), tame_ctx)
				if bool(opts.get("opt_in_tame", false)):
					tame_pending = bool(tame_offer.get("eligible", false))
					if not tame_pending and str(tame_offer.get("message", "")) != "":
						lines.append(str(tame_offer.message))
				else:
					tame_result = BeastKeeper.new(_gd, _db).try_tame(c, sheet, rng, str(chk.get("enemy", "")), tame_ctx)
					if str(tame_result.get("message", "")) != "":
						lines.append(str(tame_result.message))
	if check_line != "":
		lines.push_front(check_line)
	var outcome: Dictionary = Dictionary(choice.get("success", {})) if success else Dictionary(choice.get("failure", {}))
	# P0-1 / P1-1: Atomically revalidate and commit any Dao Companion pin BEFORE running rewards,
	# relationship bonuses, story flags, or story_end effects.
	var outcome_fxs: Array = Array(outcome.get("effects", []))
	var dl_commit: Dictionary = _commit_dao_lu_effects_for_player(c, event, outcome_fxs, now_season, rctx)
	if not bool(dl_commit.get("ok", false)):
		warnings.append("blocked dao_lu outcome choice %d: %s" % [index, str(dl_commit.get("reason", ""))])
		return _blocked_dao_lu_result(event, choice, index, dl_commit, warnings)
	var has_build_piece_fx: bool = false
	for fx in outcome_fxs:
		if fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece":
			has_build_piece_fx = true
		var out_line: String = _apply(c, sheet, rng, event, fx, items, rctx)
		_mark_co_duyen_if_granted(fx, out_line, rctx)
		lines.append(out_line)
	if not has_build_piece_fx and outcome.get("build_piece", null) is Dictionary:
		var bp_fx: Dictionary = _normalize_build_piece_fx(outcome["build_piece"] as Dictionary)
		var bp_line: String = _apply(c, sheet, rng, event, bp_fx, items, rctx)
		if bp_line != "":
			lines.append(bp_line)
	var raw_otext: String = str(outcome.get("text", ""))
	var used_empty_text: bool = bool(rctx.had_zero_grant) and str(outcome.get("empty_text", "")).strip_edges() != ""
	if used_empty_text:
		raw_otext = str(outcome.get("empty_text", ""))
	var outcome_text: String = raw_otext.replace("{paid}", str(int(rctx.paid)))
	var ev_tid: String = str(event.get("template_id", ""))
	var ev_dom: String = str(event.get("source_domain", ""))
	var orig_ci: int = int(choice.get("orig_idx", index))
	var ev_subs: Dictionary = (
		Dictionary(event.get("subs", {})).duplicate(true)
		if event.get("subs", null) is Dictionary
		else {}
	)
	last_resolve_meta = {
		"template_id": ev_tid,
		"source_domain": ev_dom,
		"choice_index": index,
		"orig_choice_index": orig_ci,
		"success": success,
		"paid": int(rctx.paid),
		"budget_empty": bool(rctx.had_zero_grant),
		"used_empty_text": used_empty_text,
		"outcome_text": outcome_text,
		"choice_label": str(choice.get("label", "")),
		"subs": ev_subs,
	}
	var mercy_npc_id: String = ""
	if success and chk_type == "combat" and (bool(chk.get("mercy_allowed", false)) or _has_mercy_choice(event)):
		var target_id: String = str(chk.get("enemy", ""))
		var target_rec: Dictionary = _db.get_record("people", target_id)
		if (
			not target_rec.is_empty()
			and bool(target_rec.get("alive", false))
			and not bool(target_rec.get("is_beast", false))
		):
			mercy_npc_id = target_id
	var died: bool = false
	var ascended: bool = bool(rctx.get("ascended", false))
	if ascended:
		c.alive = false
		c.death_cause = "ascended"
		died = true
	elif c.vitality <= 0.0 and bool(_gd.session().death.khi_huyet_zero_dies):
		if c.has_capability(5) and not c.cap_used.has("5"):
			c.cap_used["5"] = true
			c.vitality = float(_gd.breakthrough_rules().vitality_floor)
			CultivationRules.lose_stage(c, _gd)
			lines.append("Linh Hồn Xuất Khiếu: your soul slips free; you live, one stage lower.")
		else:
			c.alive = false
			c.death_cause = "Tử nạn: %s" % event.title
			died = true
	return {
		"ok": true,
		"success": success,
		"lines": lines.filter(func(l): return l != ""),
		"items": items,
		"died": died,
		"ascended": ascended,
		"ascension_routed": bool(rctx.get("ascension_routed", false)),
		"ascension_requires_tribulation": bool(rctx.get("ascension_requires_tribulation", false)),
		"ascension_result": Dictionary(rctx.get("ascension_result", {})),
		"check_line": check_line,
		"outcome_text": outcome_text,
		"mercy_npc_id": mercy_npc_id,
		"mercy_pending": mercy_npc_id != "",
		"mercy_target_id": mercy_npc_id,
		"tame_offer": tame_offer,
		"tame_pending": tame_pending,
		"tame_result": tame_result,
		"warnings": warnings,
		"paid": int(rctx.paid),
		"budget_empty": bool(rctx.had_zero_grant),
		"co_duyen_granted": bool(rctx.get("co_duyen_granted", false)),
		"scheduled_followups": rctx.scheduled_followups,
		"story_actions": rctx.story_actions,
		"uncovered_chronicles": rctx.uncovered_chronicles,
		"dao_glimpse": rctx.dao_glimpse,
		"events": rctx.events,
		"talisman_used": talisman_used,
		"talisman_unslotted": talisman_unslotted,
		"template_id": ev_tid,
		"source_domain": ev_dom,
		"choice_index": index,
		"orig_choice_index": orig_ci,
		"used_empty_text": used_empty_text,
		"subs": ev_subs,
	}


## Builds a pure-peek post-combat wild-beast tame offer (AC-BW-14, spirit-beasts.md Rule 6) without drawing RNG.
func build_tame_offer(c: Character, sheet: StatSheet, beast_id: String, ctx: Dictionary = {}) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	if (
		rec.is_empty()
		or not bool(rec.get("is_beast", false))
		or not bool(rec.get("alive", false))
		or str(rec.get("owner_id", "")) != ""
	):
		return {"eligible": false, "beast_id": beast_id, "reason": "not_eligible", "message": ""}
	var bk := BeastKeeper.new(_gd, _db)
	var bname: String = str(rec.get("name", beast_id))
	var realm_idx: int = int(rec.get("realm_index", 0))
	var tree: DaoDoTree = ctx.get("tree", null) as DaoDoTree
	var slots_used: int = bk.owned(c).size()
	var slots_max: int = bk.beast_slots_total(c, sheet, tree)
	var cb: Breakdown = bk.tame_chance(c, sheet, beast_id)
	if realm_idx > c.realm_index:
		return {
			"eligible": false,
			"beast_id": beast_id,
			"name": bname,
			"realm_index": realm_idx,
			"chance": cb.total,
			"chance_breakdown": cb.to_dict(),
			"slots_used": slots_used,
			"slots_max": slots_max,
			"reason": "realm_too_high",
			"message": "%s is beyond your realm and cannot be tamed." % bname,
		}
	if slots_used >= slots_max:
		return {
			"eligible": false,
			"beast_id": beast_id,
			"name": bname,
			"realm_index": realm_idx,
			"chance": cb.total,
			"chance_breakdown": cb.to_dict(),
			"slots_used": slots_used,
			"slots_max": slots_max,
			"reason": "slots_full",
			"message": "%s flees; you cannot keep more linh thú (limit %d)." % [bname, slots_max],
		}
	return {
		"eligible": true,
		"beast_id": beast_id,
		"name": bname,
		"realm_index": realm_idx,
		"chance": cb.total,
		"chance_breakdown": cb.to_dict(),
		"slots_used": slots_used,
		"slots_max": slots_max,
		"has_cap17": c.has_capability(17),
		"reason": "",
		"message": "%s is subdued — attempt to tame (%.0f%%)?" % [bname, cb.total * 100.0],
	}


## Resolves the player's opt-in post-combat wild-beast tame decision: [param attempt] == false lets the beast flee with 0 RNG draws; true delegates to [method BeastKeeper.try_tame].
func resolve_tame_decision(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, beast_id: String, attempt: bool, ctx: Dictionary = {}
) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", beast_id)
	var bname: String = str(rec.get("name", beast_id))
	if not attempt:
		return {
			"ok": true,
			"tamed": false,
			"skipped": true,
			"draws": 0,
			"beast_id": beast_id,
			"message": "You let %s slip back into the wild." % bname
		}
	return BeastKeeper.new(_gd, _db).try_tame(c, sheet, rng, beast_id, ctx)


## Applies the player's post-duel cultivator Mercy decision (Rule 17, AC-EV-30): [param kill] == false spares the foe and sets [code]spared_by[/code] = [param c].id;
func resolve_mercy(c: Character, target_id: String, kill: bool, year: int = 0, season: int = 0) -> Dictionary:
	var rec: Dictionary = _db.get_record("people", target_id)
	if rec.is_empty() or not bool(rec.get("alive", false)):
		return {"ok": false, "killed": false, "target_id": target_id, "lines": ["Đối thủ không còn sống."]}
	if not kill:
		_EventStore.set_flag(_db, target_id, "spared_by", -1, c.id)
		var fl: Dictionary = Dictionary(rec.get("flags", {}))
		fl["spared_by"] = c.id
		rec["flags"] = fl
		var target_name: String = str(rec.get("name", target_id))
		var line: String = "%s tha mạng cho %s." % [c.name, target_name]
		var spare_params := {
			"actor_id": c.id,
			"actor_name": c.name,
			"target_id": target_id,
			"target_name": target_name,
			"place_id": c.location_id,
			"year": year,
			"season": season
		}
		var spare_eid: String = (
			_db
			. log_event(
				year,
				season,
				"mercy_spare",
				line,
				[c.id, target_id],
				[c.location_id],
				[],
				{
					"spared_by": c.id,
					"text_key": "history.mercy_spare",
					"text_params": spare_params,
				}
			)
		)
		_attach_chronicle_meta(spare_eid, "history.mercy_spare", spare_params)
		return {"ok": true, "killed": false, "target_id": target_id, "lines": [line]}
	var cause: String = "Bị %s kết liễu" % c.name
	if kill_npc_fn.is_valid():
		kill_npc_fn.call(target_id, cause)
	else:
		rec["alive"] = false
		_db.mark_dead(target_id)
		rec["death_cause"] = cause
		rec["death_year"] = year
		_db.put("people", rec)
		if not bool(rec.get("is_beast", false)):
			Families.apply_widow_transition(_gd, _db, rec)
		var k_target_name: String = str(rec.get("name", target_id))
		var kill_params := {
			"actor_id": c.id,
			"actor_name": c.name,
			"target_id": target_id,
			"target_name": k_target_name,
			"place_id": c.location_id,
			"year": year,
			"season": season
		}
		var kill_eid: String = (
			_db
			. log_event(
				year,
				season,
				"mercy_kill",
				"%s kết liễu %s." % [c.name, k_target_name],
				[c.id, target_id],
				[c.location_id],
				[],
				{
					"killer": c.id,
					"text_key": "history.mercy_kill",
					"text_params": kill_params,
				}
			)
		)
		_attach_chronicle_meta(kill_eid, "history.mercy_kill", kill_params)
	return {
		"ok": true,
		"killed": true,
		"target_id": target_id,
		"lines": ["%s kết liễu %s." % [c.name, str(rec.get("name", target_id))]]
	}


## Canonical string name for a [enum FightRequest.Situation] integer.
static func situation_name(sit: int) -> String:
	match sit:
		FightRequest.Situation.AMBUSH:
			return "ambush"
		FightRequest.Situation.BLIND:
			return "blind"
	return "foreseen"


## Builds a deterministic canonical preset/Fight-Preparation key from [param opts] covering `preset_override`,
static func build_preset_key(opts: Dictionary) -> String:
	if opts.is_empty():
		return ""
	var ov_raw: Variant = opts.get("preset_override", {})
	var ov_norm: Dictionary = {}
	if ov_raw is Dictionary and not (ov_raw as Dictionary).is_empty():
		var ovd: Dictionary = ov_raw as Dictionary
		if bool(ovd.get("clear", false)):
			ov_norm = {"clear": true}
		else:
			var pl: Array = []
			for x in Array(ovd.get("placement", [])):
				pl.append(str(x) if x != null else "")
			ov_norm = {
				"id": str(ovd.get("id", "")),
				"level": int(ovd.get("level", 1)),
				"placement": pl,
				"lay": bool(ovd.get("lay", true))
			}
			if ovd.has("record") and ovd["record"] is Dictionary:
				ov_norm["record_id"] = str((ovd["record"] as Dictionary).get("id", ""))
	var fp: Dictionary = Dictionary(opts.get("fight_prep", {}))
	var off_id: String = str(opts.get("prep_offense_id", "")).strip_edges()
	var off_tier: int = int(opts.get("prep_offense_tier", -1))
	var off_dict: Variant = opts.get("offense_prep", fp.get("offense_prep", {}))
	if off_dict is Dictionary and not (off_dict as Dictionary).is_empty():
		var od: Dictionary = off_dict as Dictionary
		if off_id == "":
			off_id = str(od.get("item_id", od.get("template", od.get("id", "")))).strip_edges()
		if off_tier < 0 and od.has("tier"):
			off_tier = int(od.get("tier", 0))
	var def_id: String = str(opts.get("prep_defense_id", "")).strip_edges()
	var def_tier: int = int(opts.get("prep_defense_tier", -1))
	var def_dict: Variant = opts.get("defense_prep", fp.get("defense_prep", {}))
	if def_dict is Dictionary and not (def_dict as Dictionary).is_empty():
		var dd: Dictionary = def_dict as Dictionary
		if def_id == "":
			def_id = str(dd.get("item_id", dd.get("template", dd.get("id", "")))).strip_edges()
		if def_tier < 0 and dd.has("tier"):
			def_tier = int(dd.get("tier", 0))
	var pb_armed: bool = bool(opts.get("phu_bao_armed", fp.get("phu_bao_armed", false)))
	if ov_norm.is_empty() and off_id == "" and def_id == "" and not pb_armed:
		return ""
	var payload := {"ov": ov_norm, "off": off_id, "off_t": off_tier, "def": def_id, "def_t": def_tier, "pb": pb_armed}
	return JSON.stringify(payload, "", true)


## Formats F3 Foreseen trial-fight statistics (guidance-layer.md Formula F3, AC-GL-15a):
static func format_trial_odds(wins: int, samples: int) -> Dictionary:
	var n: int = maxi(1, samples)
	var w: int = clampi(wins, 0, n)
	var p_hat: float = float(w) / float(n)
	var variance_term: float = maxf(0.0, p_hat * (1.0 - p_hat) / float(n))
	var ci_hw: float = 0.0 if (w == 0 or w == n) else clampf(1.96 * sqrt(variance_term), 0.0, 0.50)
	if is_nan(ci_hw) or is_inf(ci_hw):
		ci_hw = 0.0
	var floor_pct: int = roundi(100.0 / float(n + 1))
	var ceil_pct: int = roundi(100.0 - 100.0 / float(n + 1))
	var ci_pct: int = roundi(ci_hw * 100.0)
	var display_pct: String = ""
	var tooltip: String = ""
	if w == 0:
		display_pct = "<%d%%" % floor_pct
		tooltip = "%s (%d/%d trials)" % [display_pct, w, n]
	elif w == n:
		display_pct = ">%d%%" % ceil_pct
		tooltip = "%s (%d/%d trials)" % [display_pct, w, n]
	else:
		display_pct = "%d%%" % roundi(p_hat * 100.0)
		tooltip = "%s (±%d%%, %d/%d trials)" % [display_pct, ci_pct, w, n]
	return {
		"chance": p_hat,
		"ci_half_width": ci_hw,
		"ci_pct": ci_pct,
		"wins": w,
		"samples": n,
		"wilson_floor_pct": floor_pct,
		"wilson_ceil_pct": ceil_pct,
		"display_pct": display_pct,
		"tooltip_text": tooltip,
	}


func _resolve_prep_entry(c: Character, raw_id: String, raw_tier: int, explicit_dict: Variant) -> Dictionary:
	var max_t: int = maxi(0, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else 4
	if explicit_dict is Dictionary and not (explicit_dict as Dictionary).is_empty():
		var ed: Dictionary = explicit_dict as Dictionary
		var tpl_e: String = str(ed.get("template", ed.get("id", ""))).strip_edges()
		if tpl_e != "":
			return {"template": tpl_e, "tier": clampi(int(ed.get("tier", 0)), 0, max_t)}
	var s_id: String = raw_id.strip_edges()
	if s_id == "":
		return {}
	if _db != null and _db.has_record("items", s_id):
		var it: Dictionary = _db.get_record("items", s_id)
		if str(it.get("owner_id", "")) == c.id and str(it.get("kind", "")) == "talisman":
			var it_tpl: String = str(it.get("template", ""))
			if it_tpl != "":
				return {"template": it_tpl, "tier": clampi(int(it.get("tier", 0)), 0, max_t)}
	var tier_eff: int = raw_tier
	if tier_eff < 0 and _db != null:
		var best_t: int = -1
		for it in _db.items_of(c.id):
			if (
				str(it.get("kind", "")) == "talisman"
				and not bool(it.get("is_phu_bao", false))
				and not bool(it.get("reserved", false))
				and int(it.get("qty", 0)) > 0
			):
				if str(it.get("template", "")) == s_id:
					var ti: int = int(it.get("tier", 0))
					if ti <= c.realm_index and ti > best_t:
						best_t = ti
		tier_eff = best_t if best_t >= 0 else 0
	return {"template": s_id, "tier": clampi(tier_eff, 0, max_t)}


func _compile_fight_prep_for(c: Character, sit_int: int, opts: Dictionary) -> Dictionary:
	var fp: Dictionary = Dictionary(opts.get("fight_prep", {})).duplicate(true)
	fp["situation"] = situation_name(sit_int)
	if sit_int != FightRequest.Situation.FORESEEN:
		fp.erase("beast_active")
		fp.erase("deploy_overrides")
	if opts.has("phu_bao_armed"):
		fp["phu_bao_armed"] = bool(opts["phu_bao_armed"])
	var off_entry: Dictionary = _resolve_prep_entry(
		c,
		str(opts.get("prep_offense_id", "")),
		int(opts.get("prep_offense_tier", -1)),
		opts.get("offense_prep", fp.get("offense_prep", {}))
	)
	if not off_entry.is_empty():
		fp["offense_prep"] = off_entry
	else:
		fp.erase("offense_prep")
	var def_entry: Dictionary = _resolve_prep_entry(
		c,
		str(opts.get("prep_defense_id", "")),
		int(opts.get("prep_defense_tier", -1)),
		opts.get("defense_prep", fp.get("defense_prep", {}))
	)
	if not def_entry.is_empty():
		fp["defense_prep"] = def_entry
	else:
		fp.erase("defense_prep")
	if _gd != null and _gd.registry != null and _gd.registry.has_file(Talismans.CONFIG_FILE):
		var has_sh: bool = FighterCompiler.has_slotted_shield_ward(c, _gd, _db, fp)
		var chk: Dictionary = Talismans.validate_fight_prep(_db, c, _gd, fp, has_sh)
		if not bool(chk.get("ok", true)):
			# Drop only invalid prep slot(s) so preview/resolution never crashes on unowned/gated overrides.
			if fp.has("offense_prep"):
				var chk_o: Dictionary = Talismans.validate_fight_prep(
					_db, c, _gd, {"situation": fp.situation, "offense_prep": fp.offense_prep}, has_sh
				)
				if not bool(chk_o.get("ok", true)):
					fp.erase("offense_prep")
			if fp.has("defense_prep"):
				var chk_d: Dictionary = Talismans.validate_fight_prep(
					_db, c, _gd, {"situation": fp.situation, "defense_prep": fp.defense_prep}, has_sh
				)
				if not bool(chk_d.get("ok", true)):
					fp.erase("defense_prep")
	return fp


## True when [method fight_check] produced a new real fight after [param seq_before] (MP-01).
func has_last_fight_since(seq_before: int) -> bool:
	return last_fight != null and last_fight_seq > seq_before


## Returns the self-contained snapshot of the last live fight run by [method fight_check], or `{}` if none (MP-01).
func last_fight_snapshot() -> Dictionary:
	return last_fight_meta if last_fight != null else {}


## Pure static inspection of whether choice [param index] on [param event] triggers a live combat check,
## computing the effective player-side situation (including Alarm Array stepping at the player's abode:
## Blind -> Ambush, Ambush -> Foreseen; `Codex #10`).
static func effective_choice_situation(c: Character, db: WorldDB, event: Dictionary, index: int) -> Dictionary:
	var choices: Array = Array(event.get("choices", []))
	if index < 0 or index >= choices.size() or not (choices[index] is Dictionary):
		return {
			"is_combat": false,
			"enemy_id": "",
			"situation": "foreseen",
			"situation_raw": "foreseen",
			"ground_tags": [],
			"no_heal": false,
			"skip_prep": true,
			"alarm_stepped": false,
		}
	var ch: Dictionary = choices[index] as Dictionary
	var chk: Dictionary = Dictionary(ch.get("check", {}))
	if not (str(chk.get("type", "")) in ["combat", "fight"]):
		return {
			"is_combat": false,
			"enemy_id": "",
			"situation": "foreseen",
			"situation_raw": "foreseen",
			"ground_tags": [],
			"no_heal": false,
			"skip_prep": true,
			"alarm_stepped": false,
		}
	var raw_sit_s: String = str(chk.get("situation", event.get("situation", "foreseen")))
	var raw_sit: int = _parse_situation(raw_sit_s)
	var gtags: Array = Array(chk.get("ground_tags", event.get("ground_tags", [])))
	var no_heal: bool = bool(chk.get("no_heal", event.get("no_heal", false)))
	var place_id: String = str(event.get("place_id", c.location_id if c != null else ""))
	var sits: Dictionary = effective_situations(c, db, raw_sit, gtags, place_id)
	var eff_sit_s: String = situation_name(int(sits.a))
	return {
		"is_combat": true,
		"enemy_id": str(chk.get("enemy", event.get("npc_id", ""))),
		"situation": eff_sit_s,
		"situation_raw": situation_name(raw_sit),
		"ground_tags": gtags.duplicate(),
		"no_heal": no_heal,
		"skip_prep": int(sits.a) == FightRequest.Situation.BLIND,
		"alarm_stepped": bool(sits.get("alarm_stepped", false)),
	}


## Pure read-only inspection of whether choice [param index] on [param event] triggers a live combat check,
## including Alarm Array situation stepping and whether Fight Preparation should be skipped (`Blind`) (MP-01).
func inspect_combat_choice(c: Character, event: Dictionary, index: int) -> Dictionary:
	return effective_choice_situation(c, _db, event, index)


## Consumes armed Combat Belt Pill(s) and applies post-fight `dan_doc` ONLY for triggers that actually fired (MP-30 / FP-14).
func _settle_combat_belt_pill(c: Character, sheet: StatSheet, r: FightResult, fp_a: Dictionary) -> Dictionary:
	if c == null or r == null or fp_a.is_empty():
		return {}
	if bool(fp_a.get("for_ranking", false)) or bool(fp_a.get("exclude_consumables", false)):
		return {}
	var raw_multi: Variant = fp_a.get("combat_belt_pills", null)
	var raw_bp: Variant = fp_a.get("combat_belt_pill", null)
	var armed_entries: Array = []
	if raw_multi is Array and not (raw_multi as Array).is_empty():
		for entry in raw_multi as Array:
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				armed_entries.append(entry)
	elif raw_bp is Dictionary and not (raw_bp as Dictionary).is_empty():
		armed_entries.append(raw_bp)
	if armed_entries.is_empty():
		return {}
	var triggered_rids: Array = []
	for row in r.log_rows:
		if row != null and row.side == "A" and str(row.art_id).begins_with("combat_belt:"):
			var raw_rid: String = str(row.art_id).substr("combat_belt:".length())
			var hash_pos: int = raw_rid.find("#")
			if hash_pos >= 0:
				raw_rid = raw_rid.substr(0, hash_pos)
			if raw_rid != "":
				triggered_rids.append(raw_rid)
	if triggered_rids.is_empty():
		return {}
	# FP-14: Nine Furnaces closing ("Fight pills inflict 50% more pill toxicity").
	var dd_mult: float = 1.0
	if _gd != null:
		for wef in DaoWay.held_effects(c, _gd):
			if str(wef).split(" (")[0] == "Nine Furnaces":
				dd_mult = 1.5
				break
	var total_dd: float = 0.0
	var pills_used: Array = []
	var first_rid: String = ""
	var first_consumed_id: String = ""
	var first_name: String = ""
	for triggered_rid_v in triggered_rids:
		var triggered_rid: String = str(triggered_rid_v)
		var pref_item_id: String = ""
		for a_entry in armed_entries:
			var ad: Dictionary = a_entry as Dictionary
			var arid: String = str(ad.get("recipe_id", ad.get("template", ""))).strip_edges()
			if arid == "" or arid == triggered_rid:
				pref_item_id = str(ad.get("item_id", "")).strip_edges()
				if pref_item_id != "":
					break
		var consumed_id: String = ""
		var pill_name: String = str(_gd.recipe(triggered_rid).get("name", triggered_rid))
		if _db != null:
			var target_rec: Dictionary = {}
			if pref_item_id != "":
				var rec: Dictionary = _db.get_record("items", pref_item_id)
				if (
					not rec.is_empty()
					and str(rec.get("owner_id", "")) == c.id
					and str(rec.get("kind", "")) == "pill"
					and str(rec.get("template", "")) == triggered_rid
					and not bool(rec.get("reserved", false))
					and int(rec.get("qty", 0)) > 0
				):
					target_rec = rec
			if target_rec.is_empty():
				var best_q: int = -1
				for raw_it in _db.items_of(c.id):
					if not (raw_it is Dictionary):
						continue
					var it: Dictionary = raw_it as Dictionary
					if (
						str(it.get("kind", "")) == "pill"
						and str(it.get("template", "")) == triggered_rid
						and not bool(it.get("reserved", false))
						and int(it.get("qty", 0)) > 0
					):
						var iq: int = int(it.get("quality", 0))
						if iq > best_q:
							best_q = iq
							target_rec = it
			if not target_rec.is_empty():
				consumed_id = str(target_rec.get("id", ""))
				pill_name = str(target_rec.get("name", pill_name))
				var cur_qty: int = int(target_rec.get("qty", 1))
				if cur_qty <= 1:
					_db.remove("items", consumed_id)
				else:
					target_rec["qty"] = cur_qty - 1
		var cb: Dictionary = FighterCompiler.combat_belt_recipe_spec(_gd, triggered_rid)
		var dd_base: float = float(cb.get("dan_doc", 0)) * dd_mult
		var dd_applied: float = CharacterRules.add_dan_doc(c, _gd, sheet, dd_base) if dd_base > 0.0 else 0.0
		total_dd += dd_applied
		if first_rid == "":
			first_rid = triggered_rid
			first_consumed_id = consumed_id
			first_name = pill_name
		pills_used.append(
			{
				"recipe_id": triggered_rid,
				"item_id": consumed_id,
				"name": pill_name,
				"dan_doc": dd_applied,
			}
		)
	return {
		"used": true,
		"recipe_id": first_rid,
		"item_id": first_consumed_id,
		"name": first_name,
		"dan_doc": total_dd,
		"count": pills_used.size(),
		"pills_used": pills_used,
	}


## The fight engine's combat check (ADR-0001 step 4; Event Engine Rule 17, AC-EV-29, AC-EV-31):
func fight_check(
	c: Character,
	sheet: StatSheet,
	enemy: Character,
	rng: RandomNumberGenerator,
	situation: int = FightRequest.Situation.FORESEEN,
	ground_tags: Array = [],
	no_heal: bool = false,
	fight_prep: Dictionary = {},
	preset_override: Dictionary = {},
	place_id: String = ""
) -> Dictionary:
	var eff_place: String = place_id if place_id != "" else (c.location_id if c != null else "")
	var sits: Dictionary = effective_situations(c, _db, situation, ground_tags, eff_place)
	last_fight_request = {
		"situation_raw": situation,
		"situation_a": int(sits.a),
		"situation_b": int(sits.b),
		"ground_tags": ground_tags.duplicate(),
		"no_heal": no_heal,
		"alarm_stepped": bool(sits.alarm_stepped),
	}
	if not bool(_gd.combat().get("fight_engine", {}).get("enabled", false)):
		return {"ran": false, "win": false, "line": ""}
	var errors: Array = []
	var req := FightRequest.new()
	req.situation = int(sits.a) as FightRequest.Situation
	var typed_tags: Array[StringName] = []
	for tg in ground_tags:
		typed_tags.append(StringName(str(tg)))
	req.ground_tags = typed_tags
	req.no_heal = no_heal
	var fp_a: Dictionary = _compile_fight_prep_for(c, int(sits.a), {"fight_prep": fight_prep})
	var fp_b: Dictionary = {"situation": situation_name(int(sits.b))}
	req.a = FighterCompiler.compile(c, _gd, _db, sheet, [], errors, fp_a)
	var enemy_sheet: StatSheet = _builds.sheet_of(enemy)
	req.b = FighterCompiler.compile(enemy, _gd, _db, enemy_sheet, [], errors, fp_b)  # with its Đạo Đồ
	if req.a == null or req.b == null:
		return {"ran": false, "win": false, "line": "fight engine could not compile: %s" % "; ".join(errors)}
	# Codex R02: snapshot compiled deployed beasts & colony n_eff while fight_prep overrides are still live.
	var comp_a: Dictionary = {}
	if c != null and (not c.beasts.is_empty() or not c.insect_colonies.is_empty()):
		comp_a = FighterCompiler.compile_companions(c, _gd, _db, sheet, fp_a)
	var comp_b: Dictionary = {}
	if enemy != null and (not enemy.beasts.is_empty() or not enemy.insect_colonies.is_empty()):
		comp_b = FighterCompiler.compile_companions(enemy, _gd, _db, enemy_sheet, fp_b)
	# Formations rules 1-12: each side's combat diagram compiles under that side's effective situation (AC-EV-31, AC-GL-15c)
	var fuel_due: Array = []  # Formations rule 9: the lay fuel is paid only once the fight has run
	var diag_a: Dictionary = Diagrams.compile_for_info(
		_gd, _db, c, req.a, sheet, int(sits.a), -1, fuel_due, preset_override
	)
	var diag_b: Dictionary = Diagrams.compile_for_info(_gd, _db, enemy, req.b, enemy_sheet, int(sits.b), -1, fuel_due)
	last_diagram_lines = Array(diag_a.lines) + Array(diag_b.lines)
	last_fight_request["diagram_a"] = {
		"id": str(diag_a.get("id", "")),
		"applied": bool(diag_a.get("applied", false)),
		"laid": bool(diag_a.get("laid", false)),
		"share": float(diag_a.get("share", 1.0)),
		"fuel": int(diag_a.get("fuel", 0)),
	}
	last_fight_request["diagram_b"] = {
		"id": str(diag_b.get("id", "")),
		"applied": bool(diag_b.get("applied", false)),
		"laid": bool(diag_b.get("laid", false)),
		"share": float(diag_b.get("share", 1.0)),
		"fuel": int(diag_b.get("fuel", 0)),
	}
	var rated: bool = (
		ratings != null
		and ratings.enabled()
		and enemy.id != ""
		and _db.has_record("people", enemy.id)
		and rating_clock.is_valid()
	)
	if rated:  # Power Rankings rule 13 / ADR-0003 decision 4: a rated pair fight takes a keyed seed, no session draw
		var clock: Array = rating_clock.call()
		req.fight_seed = ratings.event_fight_seed(c.id, enemy.id, int(clock[0]), int(clock[1]))
	else:
		req.fight_seed = rng.randi()
	req.log_enabled = true  # event fights are rare; the terminal prints the log
	if _service == null:
		_service = CombatService.new(CombatConstants.from_game_data(_gd))
	var r: FightResult = _service.resolve(req)
	if r == null:
		return {"ran": false, "win": false, "line": "fight engine refused the fight: %s" % "; ".join(_service.errors)}
	if r.a_end != null and not r.a_end.meters.is_empty():
		c.save_fight_meters(r.a_end.meters)
	if r.b_end != null and not r.b_end.meters.is_empty() and enemy.id != "" and _db != null:
		enemy.save_fight_meters(r.b_end.meters)
		var erec: Dictionary = _db.get_record("people", enemy.id)
		if not erec.is_empty():
			erec["fight_meters"] = enemy.fight_meters.duplicate()
	for due in fuel_due:
		Diagrams.pay_fuel(_db, due[0], int(due[1]))
	# Effects GDD AC-EF-39 (Burning Lifespan #2893): headless Fight never mutates Character.age;
	# caller applies reported FightResult.life_costs after resolution on win and loss alike.
	var burned_a: float = CombatService.apply_life_costs(c, r, "A")
	var burned_b: float = CombatService.apply_life_costs(enemy, r, "B")
	if burned_b > 0.0 and enemy.id != "" and _db != null:
		var erec_lc: Dictionary = _db.get_record("people", enemy.id)
		if not erec_lc.is_empty():
			erec_lc["age"] = enemy.age
	var belt_pill_used: Dictionary = _settle_combat_belt_pill(c, sheet, r, fp_a)
	# Codex R01: real event & quest fights settle fired normal talismans, prep talismans, and Phù Bảo charges
	# ONCE per eligible side via CombatService.settle_talismans (trial/preview/practice/spar/rating exempt).
	var is_exempt_fight: bool = (
		bool(fp_a.get("for_ranking", false))
		or bool(fp_a.get("exclude_consumables", false))
		or bool(fp_a.get("is_rating", false))
		or bool(fp_a.get("is_practice", false))
		or bool(fp_a.get("is_spar", false))
	)
	var settle_opts := {
		"is_rating": bool(fp_a.get("is_rating", fp_a.get("for_ranking", false))),
		"is_practice": bool(fp_a.get("is_practice", false)),
		"is_spar": bool(fp_a.get("is_spar", false)),
	}
	var tal_settle_a: Dictionary = {}
	var tal_settle_b: Dictionary = {}
	if not is_exempt_fight and _db != null and _gd != null:
		var tal_rng_a: RandomNumberGenerator = RngUtils.keyed_rng(
			"talisman_settle:%d:A:%s" % [req.fight_seed, c.id]
		)
		tal_settle_a = CombatService.settle_talismans(_db, c, _gd, sheet, r, "A", fp_a, tal_rng_a, settle_opts)
		if c.id != "":
			var prec_tal: Dictionary = _db.get_record("people", c.id)
			if not prec_tal.is_empty():
				prec_tal["slotted_talismans"] = c.slotted_talismans.duplicate(true)
				prec_tal["slotted_phu_bao"] = c.slotted_phu_bao.duplicate(true)
		if enemy != null and enemy.id != "":
			var tal_rng_b: RandomNumberGenerator = RngUtils.keyed_rng(
				"talisman_settle:%d:B:%s" % [req.fight_seed, enemy.id]
			)
			tal_settle_b = CombatService.settle_talismans(
				_db, enemy, _gd, enemy_sheet, r, "B", fp_b, tal_rng_b, settle_opts
			)
			var erec_tal: Dictionary = _db.get_record("people", enemy.id)
			if not erec_tal.is_empty():
				erec_tal["slotted_talismans"] = enemy.slotted_talismans.duplicate(true)
				erec_tal["slotted_phu_bao"] = enemy.slotted_phu_bao.duplicate(true)
	# Codex R02: real event & quest fights apply F6 post-fight Spirit Beast injury & Spirit Insect swarm attrition
	# ONCE using compiled deployed beast/colony counts (spirit-beasts.md F6; spars/practice/ratings/previews exempt).
	var comp_outcomes_a: Dictionary = {}
	var comp_outcomes_b: Dictionary = {}
	if not is_exempt_fight and _db != null and _gd != null:
		var need_comp_a: bool = c != null and (not c.beasts.is_empty() or not c.insect_colonies.is_empty())
		var need_comp_b: bool = enemy != null and (not enemy.beasts.is_empty() or not enemy.insect_colonies.is_empty())
		if need_comp_a or need_comp_b:
			var bk := BeastKeeper.new(_gd, _db)
			var gseed_i: int = int(_game_seed())
			if need_comp_a:
				var ctx_a := {
					"owner_side": "a",
					"active_beast_ids": Array(comp_a.get("active_beast_ids", [])),
					"n_eff_by_id": Dictionary(comp_a.get("n_eff_by_id", {})),
					"fight_prep": fp_a,
					"game_seed": gseed_i,
					"fight_seed": req.fight_seed,
					"is_rating": bool(settle_opts.is_rating),
					"is_practice": bool(settle_opts.is_practice),
					"is_spar": bool(settle_opts.is_spar),
					"skip_f6": bool(fp_a.get("skip_f6", false)),
					"is_boss": bool(fp_a.get("is_boss", false)),
				}
				comp_outcomes_a = bk.apply_post_fight_outcomes(c, sheet, r, ctx_a)
				if c.id != "":
					var prec_c: Dictionary = _db.get_record("people", c.id)
					if not prec_c.is_empty():
						prec_c["insect_colonies"] = c.insect_colonies.duplicate(true)
			if need_comp_b:
				var ctx_b := {
					"owner_side": "b",
					"active_beast_ids": Array(comp_b.get("active_beast_ids", [])),
					"n_eff_by_id": Dictionary(comp_b.get("n_eff_by_id", {})),
					"fight_prep": fp_b,
					"game_seed": gseed_i,
					"fight_seed": req.fight_seed,
					"is_rating": bool(settle_opts.is_rating),
					"is_practice": bool(settle_opts.is_practice),
					"is_spar": bool(settle_opts.is_spar),
					"skip_f6": bool(fp_b.get("skip_f6", false)),
					"is_boss": bool(fp_b.get("is_boss", false)),
				}
				comp_outcomes_b = bk.apply_post_fight_outcomes(enemy, enemy_sheet, r, ctx_b)
				if enemy.id != "":
					var erec_c: Dictionary = _db.get_record("people", enemy.id)
					if not erec_c.is_empty():
						erec_c["insect_colonies"] = enemy.insect_colonies.duplicate(true)
	last_fight = r
	last_fight_names = [c.name, enemy.name]
	last_fight_seq += 1
	last_fight_meta = {
		"seq": last_fight_seq,
		"result": r,
		"a_char": c,
		"b_char": enemy,
		"a_profile": req.a,
		"b_profile": req.b,
		"a_sheet": sheet,
		"b_sheet": enemy_sheet,
		"fight_prep_a": fp_a.duplicate(true),
		"diagram_a": diag_a.duplicate(true),
		"diagram_b": diag_b.duplicate(true),
		"situation": situation_name(int(sits.a)),
		"situation_raw": situation_name(situation),
		"blind": int(sits.a) == FightRequest.Situation.BLIND,
		"names": [c.name, enemy.name],
		"belt_pill_used": belt_pill_used.duplicate(true),
		"talisman_settlement_a": tal_settle_a.duplicate(true),
		"talisman_settlement_b": tal_settle_b.duplicate(true),
		"companion_outcomes_a": comp_outcomes_a.duplicate(true),
		"companion_outcomes_b": comp_outcomes_b.duplicate(true),
	}
	var code: String = r.win_code()
	if rated:
		var score: float = {"A": 1.0, "B": 0.0}.get(code, 0.5)
		ratings.apply_fight(ratings.ensure(c), ratings.refresh_person(_db.get_record("people", enemy.id)), score)
	var word: String = str(
		(
			{
				"A": "VICTORY",
				"B": "DEFEAT",
				"flight": "FLIGHT",
				"draw": "DRAW (a failure)",
				"time": "TIME LIMIT (a failure)"
			}
			. get(code, code.to_upper())
		)
	)
	var burn_note: String = ("; burned %.1f years of lifespan" % burned_a) if burned_a > 0.0 else ""
	var belt_note: String = ""
	if bool(belt_pill_used.get("used", false)):
		var dd_v: float = float(belt_pill_used.get("dan_doc", 0.0))
		belt_note = format_belt_pill_outcome(str(belt_pill_used.get("name", "")), dd_v)
	return {
		"ran": true,
		"win": code == "A",
		"code": code,
		"ending": r.ending,
		"life_costs": r.life_costs.duplicate(),
		"life_cost_a": burned_a,
		"life_cost_b": burned_b,
		"belt_pill_used": belt_pill_used,
		"talisman_settlement_a": tal_settle_a,
		"talisman_settlement_b": tal_settle_b,
		"companion_outcomes_a": comp_outcomes_a,
		"companion_outcomes_b": comp_outcomes_b,
		"fight_seq": last_fight_seq,
		"line": "Combat: fight against %s, %.1f s -> %s%s%s" % [enemy.name, r.seconds, word, burn_note, belt_note],
	}


## The fight engine's keyed deterministic odds preview for [param c] against [param enemy]
func fight_odds(
	c: Character,
	sheet: StatSheet,
	enemy: Character,
	raw_sit: int = FightRequest.Situation.FORESEEN,
	ground_tags: Array = [],
	opts: Dictionary = {}
) -> Dictionary:
	var fe: Dictionary = _gd.combat().get("fight_engine", {})
	if not bool(fe.get("enabled", false)):
		return {"ran": false, "chance": 0.0, "samples": 0}
	var sits: Dictionary = effective_situations(c, _db, raw_sit, ground_tags, c.location_id)
	var sit_a: int = int(sits.a)
	var sit_b: int = int(sits.b)
	var fp_a: Dictionary = _compile_fight_prep_for(c, sit_a, opts)
	var fp_b: Dictionary = {"situation": situation_name(sit_b)}
	var a: FighterProfile = FighterCompiler.compile(c, _gd, _db, sheet, [], [], fp_a)
	var enemy_sheet: StatSheet = _builds.sheet_of(enemy)
	var b: FighterProfile = FighterCompiler.compile(enemy, _gd, _db, enemy_sheet, [], [], fp_b)
	if a == null or b == null:
		return {"ran": false, "chance": 0.0, "samples": 0}
	var pov: Dictionary = (
		Dictionary(opts.get("preset_override", {})) if opts.get("preset_override", null) is Dictionary else {}
	)
	var diag_a: Dictionary = Diagrams.compile_for_info(_gd, _db, c, a, sheet, sit_a, -1, [], pov)
	var diag_b: Dictionary = Diagrams.compile_for_info(_gd, _db, enemy, b, enemy_sheet, sit_b, -1, [])
	if _service == null:
		_service = CombatService.new(CombatConstants.from_game_data(_gd))
	var world_seed: int = int(opts.get("world_seed", 0))
	var season_idx: int = int(opts.get("season_idx", 0))
	if not opts.has("world_seed") and not opts.has("season_idx") and rating_clock.is_valid():
		var clk: Array = rating_clock.call()
		if clk.size() >= 2:
			world_seed = int(clk[0])
			season_idx = int(clk[1])
	var preset_key: String = build_preset_key(opts)
	var seed_odds: int = RngUtils.stable_hash(
		"odds:%d:%d:%s:%s:%d:%d:%s" % [world_seed, season_idx, c.id, enemy.id, sit_a, sit_b, preset_key]
	)
	var keyed := RandomNumberGenerator.new()
	keyed.seed = seed_odds
	var n: int = maxi(1, int(opts.get("samples", fe.get("odds_samples", 24))))
	var typed_tags: Array[StringName] = []
	for tg in ground_tags:
		typed_tags.append(StringName(str(tg)))
	var no_heal: bool = bool(opts.get("no_heal", false))
	var choice_opt_v: Variant = opts.get("choice", null)
	if not no_heal and choice_opt_v is Dictionary:
		var ch_opt: Dictionary = choice_opt_v as Dictionary
		var chk_opt: Dictionary = (
			Dictionary(ch_opt.get("check", {})) if ch_opt.get("check", null) is Dictionary else {}
		)
		no_heal = bool(chk_opt.get("no_heal", ch_opt.get("no_heal", false)))
	var event_opt_v: Variant = opts.get("event", null)
	if not no_heal and event_opt_v is Dictionary:
		no_heal = bool((event_opt_v as Dictionary).get("no_heal", false))
	var wins := 0
	for i in n:
		var req := FightRequest.new()
		req.situation = sit_a as FightRequest.Situation
		req.ground_tags = typed_tags
		req.no_heal = no_heal
		req.a = a
		req.b = b
		req.fight_seed = keyed.randi()
		req.log_enabled = false
		var r: FightResult = _service.resolve(req)
		if r != null and r.win_code() == "A":
			wins += 1
	var fmt: Dictionary = format_trial_odds(wins, n)
	return {
		"ran": true,
		"chance": float(fmt.chance),
		"ci_half_width": float(fmt.ci_half_width),
		"ci_pct": int(fmt.ci_pct),
		"wins": int(fmt.wins),
		"samples": int(fmt.samples),
		"wilson_floor_pct": int(fmt.wilson_floor_pct),
		"wilson_ceil_pct": int(fmt.wilson_ceil_pct),
		"display_pct": str(fmt.display_pct),
		"tooltip_text": str(fmt.tooltip_text),
		"display_key": "odds.foreseen.trial",
		"sit_a": sit_a,
		"sit_b": sit_b,
		"alarm_stepped": bool(sits.alarm_stepped),
		"preset_used": str(diag_a.get("id", "")),
		"preset_a":
		{
			"id": str(diag_a.get("id", "")),
			"applied": bool(diag_a.get("applied", false)),
			"laid": bool(diag_a.get("laid", false)),
			"share": float(diag_a.get("share", 1.0)),
			"fuel": int(diag_a.get("fuel", 0)),
		},
		"preset_b":
		{
			"id": str(diag_b.get("id", "")),
			"applied": bool(diag_b.get("applied", false)),
			"laid": bool(diag_b.get("laid", false)),
			"share": float(diag_b.get("share", 1.0)),
			"fuel": int(diag_b.get("fuel", 0)),
		},
		"seed_odds": seed_odds,
		"preset_key": preset_key,
		"no_heal": no_heal,
	}


## Resolves an NPC-capable event off-screen for [param npc_rec] (Rules 19-20, AC-EV-33..37).
func resolve_npc(
	npc_rec: Dictionary,
	event: Dictionary,
	year: int,
	season: int,
	game_seed: int,
	ratings_svc: RatingService = null,
	player_id: String = "",
	met_set_opt: Variant = null
) -> Dictionary:
	var cfg: Dictionary = _gd.budgets()
	_ensure_cfg_sets(cfg)
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	var abs_season: int = year * spy + season
	var pid: String = str(npc_rec.get("id", ""))
	var eid: String = str(event.get("template_id", event.get("id", "npc_ev")))
	var choices_v: Variant = event.get("choices")
	if not (choices_v is Array) or (choices_v as Array).is_empty():
		return {"ok": false, "choice_index": -1, "event_log_id": ""}
	var choices: Array = choices_v as Array
	# Filter affordable choices for the NPC.
	_db.sync_purse(pid)
	var purse: float = float(npc_rec.get("linh_thach", 0.0))
	var pick_list: Array = []
	var index_map: PackedInt32Array = PackedInt32Array()
	var n_ch: int = choices.size()
	for i in n_ch:
		var ch: Dictionary = choices[i] as Dictionary
		if bool(ch.get("locked", false)):
			continue
		var can_pay: bool = true
		var alw_v: Variant = ch.get("always")
		if alw_v is Array and not (alw_v as Array).is_empty():
			for fx in alw_v as Array:
				var fxd: Dictionary = fx as Dictionary
				if str(fxd.get("type", "")) == "linh_thach" and float(fxd.get("amount", 0.0)) < 0.0:
					if purse < -float(fxd.get("amount", 0.0)):
						can_pay = false
						break
		if can_pay:
			var t_v: Variant = ch.get("tags")
			pick_list.append({"base": float(ch.get("base", 1.0)), "tags": t_v as Array if t_v is Array else []})
			index_map.append(i)
	if pick_list.is_empty():
		for i in n_ch:
			var ch_fb: Dictionary = choices[i] as Dictionary
			if bool(ch_fb.get("locked", false)):
				continue
			var t0_v: Variant = ch_fb.get("tags")
			pick_list.append({"base": 1.0, "tags": t0_v as Array if t0_v is Array else []})
			index_map.append(i)
			break
	if pick_list.is_empty():
		return {"ok": false, "choice_index": -1, "event_log_id": ""}
	var picked_local: int = NpcTraits.pick_choice(_gd, npc_rec, pick_list, eid, abs_season, game_seed)
	var choice_idx: int = index_map[clampi(picked_local, 0, index_map.size() - 1)]
	var choice: Dictionary = choices[choice_idx] as Dictionary
	if _tmp_npc_rng == null:
		_tmp_npc_rng = RandomNumberGenerator.new()
	var keyed_rng: RandomNumberGenerator = _tmp_npc_rng
	keyed_rng.seed = RngUtils.stable_hash("npc_ev:%d:%s:%d:%s" % [game_seed, pid, abs_season, eid])
	var scheduled_followups: Array = []
	var warnings: Array = []
	var npc_other_id: String = str(event.get("npc_id", ""))
	var npc_dl_precommitted: Dictionary = {}
	var ch_always_v: Variant = choice.get("always")
	if ch_always_v is Array and not (ch_always_v as Array).is_empty():
		var alw_commit: Dictionary = _commit_dao_lu_effects_for_npc(
			pid, npc_other_id, event, ch_always_v as Array, abs_season, npc_dl_precommitted
		)
		if not bool(alw_commit.get("ok", false)):
			warnings.append("npc_mode blocked dao_lu always: %s" % str(alw_commit.get("reason", "")))
			return {
				"ok": false,
				"blocked": true,
				"dao_lu_blocked": true,
				"choice_index": choice_idx,
				"success": false,
				"event_log_id": "",
				"reaches_news": false,
				"scheduled_followups": [],
				"warnings": warnings,
				"reason": str(alw_commit.get("reason", "")),
				"reason_items": Array(alw_commit.get("reason_items", [])).duplicate(true),
			}
		for fx in ch_always_v as Array:
			if _is_dao_lu_pin_effect(fx) and npc_dl_precommitted.has(npc_other_id):
				continue
			_apply_npc_effect(
				npc_rec,
				event,
				fx as Dictionary,
				keyed_rng,
				abs_season,
				_player_only_set,
				player_id,
				scheduled_followups,
				warnings
			)
	var success: bool = true
	var chk_v: Variant = choice.get("check")
	if chk_v is Dictionary:
		var chk: Dictionary = chk_v as Dictionary
		var chk_t: String = str(chk.get("type", "none"))
		if chk_t == "stat":
			var stat_k: String = str(chk.get("stat", "khi_van"))
			var tp_v: Variant = npc_rec.get("thien_phu")
			var tp: Dictionary = tp_v as Dictionary if tp_v is Dictionary else {}
			var sv: float = float(tp.get(stat_k, 50.0))
			var kv: float = float(tp.get("khi_van", 50.0))
			var cc: Dictionary = cfg.check
			var chance: float = float(cc.base) + (sv - float(chk.get("difficulty", 50.0))) * float(cc.per_point)
			if stat_k != "khi_van":
				chance += (kv - float(cc.khi_van_neutral)) * float(cc.khi_van_per_point)
			chance = clampf(chance, float(cc.min), float(cc.max))
			success = keyed_rng.randf() < chance
		elif chk_t == "combat":
			var enemy_id: String = str(chk.get("enemy", event.get("npc_id", "")))
			var enemy_rec: Dictionary = _db.get_record("people", enemy_id)
			if not enemy_rec.is_empty():
				var rs: RatingService = ratings_svc if ratings_svc != null else ratings
				if rs != null and rs.enabled():
					success = bool(rs.world_fight(npc_rec, enemy_rec, keyed_rng).win)
				else:
					var pa: float = float(npc_rec.get("power", 1.0))
					var pb: float = float(enemy_rec.get("power", 1.0))
					var tpa_v: Variant = npc_rec.get("thien_phu")
					var tpb_v: Variant = enemy_rec.get("thien_phu")
					var ka: float = float((tpa_v as Dictionary).get("khi_van", 50.0)) if tpa_v is Dictionary else 50.0
					var kb: float = float((tpb_v as Dictionary).get("khi_van", 50.0)) if tpb_v is Dictionary else 50.0
					success = bool(CombatPower.duel(pa, pb, ka, kb, _gd, keyed_rng).win)
	var out_v: Variant = choice.get("success") if success else choice.get("failure", choice.get("success"))
	if out_v is Dictionary:
		var fx_v: Variant = (out_v as Dictionary).get("effects")
		if fx_v is Array and not (fx_v as Array).is_empty():
			var out_commit: Dictionary = _commit_dao_lu_effects_for_npc(
				pid, npc_other_id, event, fx_v as Array, abs_season, npc_dl_precommitted
			)
			if not bool(out_commit.get("ok", false)):
				warnings.append("npc_mode blocked dao_lu outcome: %s" % str(out_commit.get("reason", "")))
				return {
					"ok": false,
					"blocked": true,
					"dao_lu_blocked": true,
					"choice_index": choice_idx,
					"success": false,
					"event_log_id": "",
					"reaches_news": false,
					"scheduled_followups": [],
					"warnings": warnings,
					"reason": str(out_commit.get("reason", "")),
					"reason_items": Array(out_commit.get("reason_items", [])).duplicate(true),
				}
			for fx in fx_v as Array:
				if _is_dao_lu_pin_effect(fx) and npc_dl_precommitted.has(npc_other_id):
					continue
				_apply_npc_effect(
					npc_rec,
					event,
					fx as Dictionary,
					keyed_rng,
					abs_season,
					_player_only_set,
					player_id,
					scheduled_followups,
					warnings
				)
	# Write one WorldDB record using the event's log line (Rule 20, Rule 22, AC-EV-36, AC-EV-40).
	var other_id: String = str(event.get("npc_id", ""))
	var people: Array = [pid, other_id] if (other_id != "" and other_id != pid) else [pid]
	var place_id: String = str(event.get("place_id", npc_rec.get("location_id", "")))
	var places: Array = [place_id] if place_id != "" else []
	var log_text: String = str(event.get("log", "")).strip_edges()
	if log_text == "":
		log_text = "%s: %s." % [str(npc_rec.get("name", pid)), str(event.get("title", eid))]
	var is_newsworthy: bool = bool(event.get("newsworthy", false))
	var reaches_news: bool = is_newsworthy or _player_knows_any(people, player_id, met_set_opt)
	var npc_ev_params := {
		"actor_id": pid,
		"actor_name": str(npc_rec.get("name", pid)),
		"target_id": other_id,
		"place_id": place_id,
		"template_id": eid,
		"title": str(event.get("title", eid)),
		"choice_index": choice_idx,
		"success": success,
		"year": year,
		"season": season,
	}
	var ev_data := {
		"template_id": eid,
		"npc_event": true,
		"newsworthy": is_newsworthy,
		"news": reaches_news,
		"choice_index": choice_idx,
		"success": success,
		"text_key": "history.npc_event",
		"text_params": npc_ev_params,
	}
	var log_id: String = _db.log_event_owned(year, season, "npc_event", log_text, people, places, [], ev_data)
	var ev_rec: Dictionary = _db.peek_record("events", log_id)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = "history.npc_event"; ev_rec["text_params"] = npc_ev_params.duplicate()
	return {"ok": true, "choice_index": choice_idx, "success": success, "event_log_id": log_id,
		"reaches_news": reaches_news, "scheduled_followups": scheduled_followups, "warnings": warnings}


func _apply(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	event: Dictionary,
	fx: Dictionary,
	items: Array,
	rctx: Dictionary = {}
) -> String:
	var warnings: Array = Array(rctx.get("warnings", []))
	var chain_id: String = str(event.get("chain_id", ""))
	var now_season: int = int(rctx.get("now_season", 0))
	var year: int = int(rctx.get("year", 0))
	var season: int = int(rctx.get("season", 0))
	var ftype: String = str(fx.type)
	# Enforce chain/story item count cap (Formulas C, AC-EV-24)
	if (
		chain_id != ""
		and (
			Array(
				_gd.budgets().get(
					"item_effect_types", ["herb", "material", "artifact", "cong_phap", "pill", "talisman", "treasure"]
				)
			)
			. has(ftype)
		)
	):
		if not _EventBudget.try_spend_item(_db, chain_id, warnings):
			return ""
	match ftype:
		"linh_thach":
			var req_amt: int = int(roundf(float(fx.amount)))
			var amt: int = req_amt
			if amt > 0 and chain_id != "":
				var ev_cap: float = float(_EventBudget.event_ceiling(_gd, c, sheet).linh_thach)
				amt = int(floorf(_EventBudget.spend_scalar(_db, chain_id, "linh_thach", float(amt), ev_cap, warnings)))
				if amt <= 0:
					rctx["had_zero_grant"] = true
					return ""
			var payee: String = _money_holder(str(fx.get("source", "")), c, event, fx, amt)
			if amt < 0:
				amt = -MoneyLedger.player_pay(_db, c, payee, mini(-amt, c.linh_thach), "event")
			else:
				if payee.begins_with("pool:") and _db.count(WorldEconomy.TABLE) > 0:
					amt = _take_from_pool_or_stash_player(c, payee.substr(5), float(amt), "event")
				else:
					amt = MoneyLedger.player_take(_db, c, payee, amt, "event")
				rctx["paid"] = int(rctx.get("paid", 0)) + amt
				if req_amt > 0 and amt <= 0:
					rctx["had_zero_grant"] = true
					return ""
			return "linh thạch %+d (now %d)" % [amt, c.linh_thach]
		"tu_vi":
			var req_tv: float = float(fx.amount)
			var tv_amt: float = req_tv
			if tv_amt > 0.0 and chain_id != "":
				var tv_cap: float = float(_EventBudget.event_ceiling(_gd, c, sheet).tu_vi)
				tv_amt = _EventBudget.spend_scalar(_db, chain_id, "tu_vi", tv_amt, tv_cap, warnings)
				if tv_amt <= 0.0:
					rctx["had_zero_grant"] = true
					return ""
			var res: Dictionary = CultivationRules.add_tu_vi(c, _gd, tv_amt)
			return (
				"tu vi +%.0f%s"
				% [
					tv_amt,
					(" (+%d stage(s), +%d Đạo Đồ points)" % [res.stages, res.tree_points]) if res.stages > 0 else ""
				]
			)
		"khi_huyet_loss_pct":
			c.vitality = c.vitality - float(fx.amount) / 100.0
			return "khí huyết -%.0f%% (now %d%%)" % [float(fx.amount), int(maxf(c.vitality, 0.0) * 100.0)]
		"tam_ma":
			var applied: float = CharacterRules.add_tam_ma(c, _gd, sheet, float(fx.amount))
			return "tâm ma %+.1f (now %.0f)" % [applied, c.tam_ma]
		"dan_doc":
			var applied2: float = CharacterRules.add_dan_doc(c, _gd, sheet, float(fx.amount))
			return "đan độc %+.1f (now %.0f)" % [applied2, c.dan_doc]
		"relationship":
			var npc_id: String = _resolve_npc_target(str(fx.get("npc", "event_npc")), event)
			var rec: Dictionary = _db.get_record("people", npc_id)
			if rec.is_empty():
				return ""
			var cfg: Dictionary = _gd.session().talk
			var st: float = (
				SectMembers.new(_gd, _db).standing(str(rec.get("sect_id", "")), c.id)
				if str(rec.get("sect_id", "")) != ""
				else 0.0
			)
			NpcTraits.first_meeting(_gd, _db, rec, c.to_dict(), st, int(cfg.hostile_threshold))
			rec["attitude"] = clampi(
				int(rec.get("attitude", 0)) + int(fx.amount), int(cfg.relationship_min), int(cfg.relationship_max)
			)
			return "%s's attitude %+d (now %d)" % [rec.name, int(fx.amount), int(rec.attitude)]
		"tie_add", "tie_strengthen", "tie_weaken", "tie_end", "pin_dao_lu", "add_dao_lu", "marry":
			var other: String = _resolve_npc_target(str(fx.get("npc", "event_npc")), event)
			if other == "" or not Ties.enabled(_gd):
				return ""
			var kind: String = "dao_lu" if ftype in ["pin_dao_lu", "add_dao_lu", "marry"] else str(fx.get("kind", "friend"))
			var holder: String = c.id if str(fx.get("holder", "npc")) == "player" else other
			var to: String = other if holder == c.id else c.id
			var d: int = int(fx.get("delta", 20))
			if ftype == "tie_weaken":
				d = -absi(d)
			var cause := {"kind": "event", "event_id": str(event.get("id", event.get("template_id", "")))}
			if ftype == "tie_end":
				TieTick.enqueue(_db, {"kind": "end", "a": holder, "b": to, "reason": str(fx.get("reason", "parted"))})
				return "a tie ends"
			if kind == "debt":
				TieTick.enqueue(_db, {"kind": "debt", "debtor": holder, "creditor": to, "delta": d, "cause": cause})
			elif kind in Ties.PINNED:
				if kind == "dao_lu":
					var pre_map: Dictionary = (
						rctx.get("dao_lu_precommitted", {}) as Dictionary
						if rctx.get("dao_lu_precommitted", null) is Dictionary
						else {}
					)
					if pre_map.has(other):
						var pre_res: Dictionary = Dictionary(pre_map[other])
						return "dao_lu (already spouses)" if bool(pre_res.get("already_spouses", false)) else "dao_lu confirmed"
					var dl_c: Dictionary = _commit_dao_lu_effects_for_player(c, event, [fx], now_season, rctx)
					if not bool(dl_c.get("ok", false)):
						return ""
					var after_map: Dictionary = (
						rctx.get("dao_lu_precommitted", {}) as Dictionary
						if rctx.get("dao_lu_precommitted", null) is Dictionary
						else {}
					)
					var after_res: Dictionary = Dictionary(after_map.get(other, {}))
					return "dao_lu (already spouses)" if bool(after_res.get("already_spouses", false)) else "dao_lu confirmed"
				else:
					TieTick.enqueue(
						_db,
						{
							"kind": "pinned",
							"a": holder,
							"b": to,
							"pk": kind,
							"authored": bool(fx.get("authored", false))
						}
					)
			else:
				TieTick.enqueue(
					_db, {"kind": "soft", "holder": holder, "other": to, "sk": kind, "delta": d, "cause": cause}
				)
			return "%s %+d (at the season's end)" % [kind, d]
		"insight":
			if c.realm_index == _gd.realm_index("nguyen_anh") and not c.has_insight:
				c.has_insight = true
				if bool(event.get("requires_edge", false)):
					rctx["co_duyen_granted"] = true
				return "breakthrough insight gained"
			return ""
		"unseal_sealed", "unseal_open":
			return str(unseal_fn.call(ftype.trim_prefix("unseal_"))) if unseal_fn.is_valid() else ""
		"tree_point":
			c.tree_points += int(fx.amount)
			return "+%d Đạo Đồ point(s)" % int(fx.amount)
		"herb":
			var h: Dictionary
			if str(fx.get("herb", "")) != "":
				h = _items.herb(fx.herb, RngUtils.range_f(rng, fx.age_range))
			else:
				h = _items.random_herb(rng, int(fx.rarity_max), fx.age_range, str(fx.get("element", "")))
			return _give(c, h, items)
		"material":
			var m: Dictionary = (
				_items.material(fx.material, 1)
				if str(fx.get("material", "")) != ""
				else _items.random_material(rng, int(fx.rarity_max), str(fx.get("element", "")))
			)
			return _give(c, m, items)
		"artifact":
			var a: Dictionary = _items.artifact(
				rng, c.realm_index, int(fx.grade), str(fx.get("element", "")), "", str(fx.get("name", ""))
			)
			return _give(c, a, items)
		"cong_phap":
			var mcfg: Dictionary = Diagrams.teaching(_gd).get("manual", {})
			var keyed: RandomNumberGenerator = RngUtils.keyed_rng(
				"diagram_manual:%s:%s:%d" % [_game_seed(), c.id, _db.count("items")]
			)
			if keyed.randf() < float(mcfg.get("from_cong_phap_chance", 0.0)):
				var did: String = Diagrams.manual_pick(_gd, keyed, c.realm_index)
				if did != "":
					return _give(c, _items.diagram_manual(did), items)
			var elems: Array = [fx.element] if str(fx.get("element", "")) != "" else []
			var cp: Dictionary = _items.cong_phap(
				rng, int(fx.tier), elems, str(fx.get("name", "")), {"root": c.linh_can}
			)
			return _give(c, cp, items)
		"talisman":
			var tal_id: String = str(fx.get("talisman", fx.get("talisman_id", ""))).strip_edges()
			if tal_id == "" and fx.has("rarity_max"):
				var t_seed: String = (
					"talisman_pick:%s:%s:%d:%d:%d"
					% [
						str(event.get("template_id", event.get("id", ""))),
						c.id,
						int(fx.get("rarity_max", 1)),
						year,
						season,
					]
				)
				tal_id = EventValidator.pick_talisman_for_rarity(_gd, int(fx.get("rarity_max", 1)), t_seed)
			if tal_id == "" or Talismans.def_of(_gd, tal_id).is_empty():
				return ""
			var tal_qty: int = clampi(int(fx.get("qty", fx.get("count", 1))), 1, 2)
			var tal: Dictionary = _items.talisman(tal_id, tal_qty)
			return _give(c, tal, items)
		"beast_egg":
			var fam_id: String = str(fx.get("family_id", fx.get("family", "")))
			if fam_id == "":
				fam_id = _first_catalog_entry_id("creatures_linh_thu", "beast_families")
			if fam_id == "":
				return ""
			return _give(c, _items.beast_egg(fam_id, int(fx.get("rarity", 1)), Dictionary(fx.get("opts", {}))), items)
		"insect_brood":
			var sp_id: String = str(fx.get("species_id", fx.get("species", "")))
			if sp_id == "":
				sp_id = _first_catalog_entry_id("creatures_linh_trung", "species")
			if sp_id == "":
				return ""
			return _give(c, _items.insect_brood(sp_id, int(fx.get("tier", 0)), Dictionary(fx.get("opts", {}))), items)
		"breakthrough_pill":
			if c.realm_index >= _gd.realms().size() - 1:
				return ""
			var recipe: Dictionary = Advisor.recipe_for_tag(
				_gd, str(_gd.realm(c.realm_index + 1).entry_requirement.item_tag)
			)
			if recipe.is_empty():
				return ""
			var bp: String = _alchemy.add_pills(c, str(recipe.id), 0, 1)
			items.append(bp)
			return "gained %s" % recipe.name
		"plan_herb":
			if c.realm_index >= _gd.realms().size() - 1:
				return ""
			var r2: Dictionary = Advisor.recipe_for_tag(
				_gd, str(_gd.realm(c.realm_index + 1).entry_requirement.item_tag)
			)
			for ing in r2.get("ingredients", []):
				if not Alchemy.is_herb_entry(ing):
					var el: String = str(ing.element)
					var held: float = 0.0
					for i in _db.items_of(c.id):
						if i.kind == "herb" and ItemFactory.herb_elements(_gd.herb(str(i.template))).has(el):
							held += Alchemy.value_at(_gd, str(i.template), float(i.age))
					if held < float(ing.value) - 1e-9:
						var basic: String = Alchemy.basic_herb(_gd, el)
						if basic != "":
							var age: float = float(_gd.herb(basic).get("mature_years", 1.0))
							var age_cap: float = float(
								ProgressionEdges.config(_gd).get("player", {}).get("plan_herb_age_search_cap", 500.0)
							)
							while Alchemy.value_at(_gd, basic, age) < float(ing.value) - held - 1e-9 and age < age_cap:
								age += 1.0
							return _give(c, _items.herb(basic, age), items)
					continue
				var have_n: int = 0
				for i in _db.items_of(c.id):
					if i.kind == "herb" and i.template == ing.herb and float(i.age) >= float(ing.min_age) - 1e-9:
						have_n += 1
				if have_n < int(ing.qty):
					return _give(c, _items.herb(str(ing.herb), float(ing.min_age) + 1.0), items)
			return ""
		"treasure":
			var tid_tr: String = str(fx.treasure)
			if tid_tr == "dao_slip":
				var wid_tr: String = str(fx.get("way_id", "")).strip_edges()
				var tr_item: Dictionary = _make_treasure_item(tid_tr, {"way_id": wid_tr} if wid_tr != "" else {})
				return _give(c, tr_item, items)
			return _give(c, _items.treasure(tid_tr), items)
		"pill":
			var pid: String = _alchemy.add_pills(c, str(fx.recipe), 0, 1)
			items.append(pid)
			return "gained %s" % _gd.recipe(fx.recipe).name
		"set_flag":
			var sid: String = _resolve_scope_id(str(fx.get("scope", "root")), c, event)
			var fname: String = str(fx.get("flag", ""))
			if fname == "":
				return ""
			var exp_dur: int = int(fx.get("expires_seasons", -1))
			var exp_s: int = (now_season + exp_dur) if exp_dur >= 0 else -1
			_EventStore.set_flag(_db, sid, fname, exp_s, fx.get("value", true))
			var prec: Dictionary = _db.get_record("people", sid)
			if not prec.is_empty():
				var fl: Dictionary = Dictionary(prec.get("flags", {}))
				fl[fname] = fx.get("value", true)
				prec["flags"] = fl
			return "flag %s set" % fname
		"clear_flag":
			var sid_c: String = _resolve_scope_id(str(fx.get("scope", "root")), c, event)
			var fname_c: String = str(fx.get("flag", ""))
			if fname_c == "":
				return ""
			_EventStore.clear_flag(_db, sid_c, fname_c)
			var prec_c: Dictionary = _db.get_record("people", sid_c)
			if not prec_c.is_empty() and prec_c.has("flags") and prec_c.flags is Dictionary:
				(prec_c.flags as Dictionary).erase(fname_c)
			return "flag %s cleared" % fname_c
		"var_add", "var_set":
			var sid_v: String = _resolve_scope_id(str(fx.get("scope", "root")), c, event)
			var vname: String = str(fx.get("var", ""))
			if vname == "":
				return ""
			var bounds: Array = _var_bounds(str(fx.get("scope", "root")), vname, event, fx)
			var new_v: int = 0
			if ftype == "var_add":
				new_v = _EventStore.add_var(
					_db, sid_v, vname, int(fx.get("amount", 0)), int(bounds[0]), int(bounds[1]), warnings
				)
			else:
				new_v = _EventStore.set_var(
					_db, sid_v, vname, int(fx.get("value", 0)), int(bounds[0]), int(bounds[1]), warnings
				)
			if str(fx.get("scope", "")) == "story" and sid_v != "":
				var srec: Dictionary = _EventStore.get_story(_db, sid_v)
				if not srec.is_empty():
					var svars: Dictionary = Dictionary(srec.get("variables", {}))
					svars[vname] = new_v
					srec["variables"] = svars
					_EventStore.put_story(_db, srec)
			return "%s = %d" % [vname, new_v]
		"schedule_followup":
			var fu_ev: String = str(fx.get("event_id", ""))
			if fu_ev == "":
				return ""
			var target_root_key: String = str(fx.get("target_root", "root"))
			var fu_root: String = (
				c.id
				if target_root_key in ["root", "player", ""]
				else (str(event.get("npc_id", c.id)) if target_root_key in ["other", "npc"] else target_root_key)
			)
			var delay: int = _roll_delay(rng, fx.get("delay_seasons", [2, 4]))
			var fu_chain: String = chain_id
			if fu_chain == "" and fu_root == c.id:
				var cb_cfg: Dictionary = _gd.budgets().get("chain_budgets", {})
				fu_chain = _EventBudget.create_chain(
					_db, _gd, c, sheet, float(cb_cfg.get("m_chain", 1.5)), int(cb_cfg.get("chain_items_max", 2))
				)
				event["chain_id"] = fu_chain
			var fu_scopes: Dictionary = Dictionary(fx.get("scopes", {})).duplicate(true)
			if not fu_scopes.has("other") and str(event.get("npc_id", "")) != "":
				fu_scopes["other"] = str(event.get("npc_id", ""))
			var fu_rec := {
				"event_id": fu_ev,
				"root_id": fu_root,
				"scheduled_at": now_season,
				"due_season": now_season + delay,
				"wait_seasons":
				int(fx.get("wait_seasons", _gd.budgets().get("pacing", {}).get("default_wait_seasons", 4))),
				"hook": str(fx.get("hook", "")),
				"hook_place_id": str(fx.get("hook_place_id", "")),
				"chain_id": fu_chain,
				"story_instance_id": str(event.get("story_instance_id", "")),
				"followup_of": str(event.get("title", event.get("template_id", ""))),
				"scopes": fu_scopes,
			}
			var fid: String = _EventStore.add_followup(_db, fu_rec)
			rctx.scheduled_followups.append(fid)
			return "follow-up scheduled"
		"story_start":
			var st_id: String = str(fx.get("story_id", ""))
			if st_id == "":
				return ""
			var sfn: Callable = rctx.get("story_start_fn", Callable())
			var st_scopes: Dictionary = Dictionary(fx.get("scopes", {})).duplicate(true)
			if not st_scopes.has("other") and str(event.get("npc_id", "")) != "":
				st_scopes["other"] = str(event.npc_id)
			var sr: Dictionary = (
				sfn.call(st_id, c.id, st_scopes, year, season, c, sheet)
				if sfn.is_valid()
				else _direct_start_story(st_id, c, sheet, st_scopes, year, season, warnings)
			)
			rctx.story_actions.append({"action": "start", "story_id": st_id, "result": sr})
			if bool(sr.get("ok", false)):
				return "story started: %s" % str(Dictionary(sr.get("story", {})).get("name", st_id))
			if str(sr.get("warning", "")) != "":
				warnings.append(str(sr.warning))
			return ""
		"story_stage":
			var sinst: String = str(event.get("story_instance_id", ""))
			if sinst == "" and str(fx.get("story_id", "")) != "":
				for srec in _EventStore.active_stories(_db, c.id, true):
					if str(srec.get("story_id", "")) == str(fx.story_id):
						sinst = str(srec.id)
						break
			var next_st: String = str(fx.get("stage", ""))
			if sinst == "" or next_st == "":
				return ""
			var stfn: Callable = rctx.get("story_stage_fn", Callable())
			var sres: Dictionary = (
				stfn.call(sinst, next_st, year, season) if stfn.is_valid() else _direct_advance_story(sinst, next_st)
			)
			rctx.story_actions.append({"action": "stage", "story_instance_id": sinst, "stage": next_st, "result": sres})
			return "story advanced: %s" % next_st
		"story_end":
			var sinst_e: String = str(event.get("story_instance_id", ""))
			if sinst_e == "" and str(fx.get("story_id", "")) != "":
				for srec in _EventStore.active_stories(_db, c.id, true):
					if str(srec.get("story_id", "")) == str(fx.story_id):
						sinst_e = str(srec.id)
						break
			if sinst_e == "":
				return ""
			var status_e: String = str(fx.get("status", "done"))
			var efn: Callable = rctx.get("story_end_fn", Callable())
			var eres: Dictionary = (
				efn.call(sinst_e, status_e, year, season, true)
				if efn.is_valid()
				else _direct_end_story(sinst_e, status_e, year, season)
			)
			rctx.story_actions.append(
				{"action": "end", "story_instance_id": sinst_e, "status": status_e, "result": eres}
			)
			return "story ended (%s)" % status_e
		"grant_trait":
			var target_id: String = _resolve_scope_id(str(fx.get("scope", "root")), c, event)
			var prec: Dictionary = _db.get_record("people", target_id)
			if prec.is_empty() and target_id == c.id:
				prec = {"id": c.id, "npc_traits": c.npc_traits}
			var tid: String = str(fx.get("trait", ""))
			if prec.is_empty() or tid == "" or not _gd.registry.has_file(NpcTraits.FILE):
				return ""
			var cat: Dictionary = NpcTraits.catalogue(_gd)
			var tkind: String = str(cat.kind.get(tid, ""))
			var gres: String = "refused"
			if tkind == "gained":
				gres = NpcTraits.grant(_gd, prec, tid, now_season, str(fx.get("target", "")))
			elif tkind in ["path", "lifestyle", "health", "coping"]:
				gres = NpcTraits.grant_v2(_gd, prec, tid, now_season)
			if target_id == c.id:
				c.npc_traits = Dictionary(prec.get("npc_traits", {})).duplicate(true)
			return ("trait %s (%s)" % [tid, gres]) if gres != "refused" else ""
		"remove_trait":
			var target_id_r: String = _resolve_scope_id(str(fx.get("scope", "root")), c, event)
			var prec_r: Dictionary = _db.get_record("people", target_id_r)
			if prec_r.is_empty() and target_id_r == c.id:
				prec_r = {"id": c.id, "npc_traits": c.npc_traits}
			var tid_r: String = str(fx.get("trait", ""))
			if prec_r.is_empty() or tid_r == "" or not _gd.registry.has_file(NpcTraits.FILE):
				return ""
			var removed: bool = _remove_any_trait(prec_r, tid_r)
			if target_id_r == c.id:
				c.npc_traits = Dictionary(prec_r.get("npc_traits", {})).duplicate(true)
			return ("trait %s removed" % tid_r) if removed else ""
		"trait_trigger":
			var target_id_tr: String = _resolve_scope_id(str(fx.get("scope", "root")), c, event)
			var prec_tr: Dictionary = _db.get_record("people", target_id_tr)
			if prec_tr.is_empty() and target_id_tr == c.id:
				prec_tr = {"id": c.id, "npc_traits": c.npc_traits}
			var trig: String = str(fx.get("trigger", fx.get("id", "")))
			if prec_tr.is_empty() or trig == "" or not _gd.registry.has_file(NpcTraits.FILE):
				return ""
			var granted_id: String = _apply_trait_trigger(prec_tr, trig, now_season)
			if target_id_tr == c.id:
				c.npc_traits = Dictionary(prec_tr.get("npc_traits", {})).duplicate(true)
			return ("trait trigger %s -> %s" % [trig, granted_id]) if granted_id != "" else ""
		"sect_standing":
			var sid_s: String = _resolve_sect_id(str(fx.get("sect", "")), c, event)
			if sid_s == "":
				return ""
			var sm := SectMembers.new(_gd, _db)
			var d_st: float = sm.change_standing(sid_s, c.id, float(fx.get("amount", 0.0)))
			var sname: String = str(_db.get_record("sects", sid_s).get("name", sid_s))
			return "%s standing %+.1f" % [sname, d_st]
		"sect_loyalty":
			var sid_l: String = _resolve_sect_id(str(fx.get("sect", "")), c, event)
			var srec_l: Dictionary = _db.get_record("sects", sid_l)
			if srec_l.is_empty():
				return ""
			var loy: float = clampf(float(srec_l.get("loyalty", 60.0)) + float(fx.get("amount", 0.0)), 0.0, 100.0)
			srec_l["loyalty"] = loy
			srec_l["loyalty_state"] = SectPolitics.loyalty_state(_gd, loy)
			return "%s loyalty %.0f (%s)" % [str(srec_l.get("name", sid_l)), loy, str(srec_l.loyalty_state)]
		"sect_attitude":
			var sid_a: String = _resolve_sect_id(str(fx.get("sect", "")), c, event)
			var raw_b: String = str(fx.get("other_sect", "")).strip_edges()
			var sid_b: String = ""
			if raw_b != "":
				sid_b = _resolve_sect_id(raw_b, c, event)
				var sb_rec: Dictionary = _db.get_record("sects", sid_b)
				if sb_rec.is_empty() or (str(sb_rec.get("id", "")) != raw_b and str(sb_rec.get("key", "")) != raw_b):
					sid_b = ""
			else:
				var npc_r: Dictionary = _db.get_record("people", str(event.get("npc_id", "")))
				sid_b = str(npc_r.get("sect_id", ""))
			var sa: Dictionary = _db.get_record("sects", sid_a)
			if sa.is_empty() or sid_b == "" or sid_a == sid_b:
				return ""
			var att_d: Dictionary = Dictionary(sa.get("attitude", {}))
			att_d[sid_b] = clampf(float(att_d.get(sid_b, 0.0)) + float(fx.get("amount", 0.0)), -100.0, 100.0)
			sa["attitude"] = att_d
			return "sect attitude %+.0f" % float(fx.get("amount", 0.0))
		"market_shock":
			var m_sect: String = str(fx.get("sect", ""))
			if m_sect == "":
				m_sect = MoneyLedger.market_sect_of(_db, str(c.location_id))
			var mk: Dictionary = (
				_db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(m_sect)) if m_sect != "" else {}
			)
			if mk.is_empty():
				return ""
			var gk: String = str(fx.get("good_kind", fx.get("class_id", "herb")))
			var delta: float = float(fx.get("delta", 0.2))
			var dur: int = int(fx.get("duration_seasons", 2))
			var eco_cfg: Dictionary = _gd.file(WorldEconomy.FILE).get("classes", {})
			var p_min_map: Dictionary = Dictionary(eco_cfg.get("p_min", {}))
			var p_max_map: Dictionary = Dictionary(eco_cfg.get("p_max", {}))
			var hit_count: int = 0
			for bucket_key in ["classes", "crafted"]:
				var bucket: Variant = mk.get(bucket_key, null)
				if not (bucket is Dictionary):
					continue
				for cid in bucket as Dictionary:
					var cl: Dictionary = (bucket as Dictionary)[cid] as Dictionary
					var cl_kind: String = str(cl.get("kind", ""))
					if str(cid) == gk or cl_kind == gk:
						var pk: String = cl_kind if cl_kind != "" else gk
						var p_min: float = float(p_min_map.get(pk, p_min_map.get(gk, 0.5)))
						var p_max: float = float(p_max_map.get(pk, p_max_map.get(gk, 3.0)))
						cl["p"] = clampf(float(cl.get("p", 1.0)) * (1.0 + delta), p_min, p_max)
						hit_count += 1
			if hit_count <= 0:
				return ""
			var shocks: Array = Array(mk.get("event_shocks", []))
			shocks.append({"kind": gk, "delta": delta, "expires_season": now_season + dur})
			mk["event_shocks"] = shocks
			return "market shock %s (%+.0f%%)" % [gk, delta * 100.0]
		"clue":
			var reg_id: String = str(fx.get("region_id", ""))
			if reg_id == "":
				reg_id = str(_db.get_record("places", str(c.location_id)).get("region_id", ""))
			var mk_know: Variant = rctx.get("map_knowledge", null)
			if mk_know is MapKnowledge:
				var line_r: String = Discovery.rumour(_gd, _db, mk_know as MapKnowledge, rng, reg_id)
				if line_r != "":
					return line_r.strip_edges()
			var ckind: String = str(fx.get("kind", "rumour"))
			var clue_rec := {"kind": ckind, "region_id": reg_id, "slot": str(fx.get("slot", "")), "season": now_season}
			_EventStore.set_flag(_db, c.id, "clue:%s:%d" % [ckind, now_season], -1, clue_rec)
			return "clue gained (%s)" % ckind
		"reveal_place":
			var target_pl: String = str(fx.get("place_id", ""))
			var slot_k: String = str(fx.get("slot", ""))
			if target_pl == "" and slot_k != "":
				var led: Dictionary = Discovery.ledger(_db)
				target_pl = str(Dictionary(led.get(slot_k, {})).get("place_id", ""))
			if target_pl == "":
				for p in _db.all("places"):
					if bool(p.get("hidden", false)):
						target_pl = str(p.id)
						break
			var pl_rec: Dictionary = _db.get_record("places", target_pl)
			if pl_rec.is_empty():
				return ""
			var was_hidden: bool = bool(pl_rec.get("hidden", false))
			pl_rec["hidden"] = false
			if was_hidden:
				_db.put("places", pl_rec)
				MapProduction.invalidate_settle_grid(_db)
				WorldSimBackend.invalidate_geo_cache(_db)
			var mk_know2: Variant = rctx.get("map_knowledge", null)
			if mk_know2 is MapKnowledge:
				(mk_know2 as MapKnowledge).places[target_pl] = true
			return "place revealed: %s" % str(pl_rec.get("name", target_pl))
		"scar":
			var sc_pl: String = str(fx.get("place_id", event.get("place_id", c.location_id)))
			var sc_rec: Dictionary = _db.get_record("places", sc_pl) if sc_pl != "" else {}
			if sc_rec.is_empty() or not sc_rec.has("density"):
				return ""
			var cause_s: String = str(fx.get("cause", event.get("title", "biến cố")))
			var ok_sc: bool = MapChange.scar(
				_db, sc_pl, float(fx.get("d_density", -0.05)), Dictionary(fx.get("push", {})), year, season, cause_s
			)
			return "land scarred" if ok_sc else ""
		"uncover_chronicle":
			var cid: String = str(fx.get("chronicle_id", ""))
			var unc: Dictionary = uncover_chronicle_in_db(_db, cid)
			if bool(unc.get("ok", false)):
				rctx.uncovered_chronicles.append(cid)
				return (
					("chronicle uncovered: %s" % cid)
					if bool(unc.get("changed", false))
					else ("chronicle known: %s" % cid)
				)
			return ""
		"quest_boon":
			var boon_qid: String = str(fx.get("quest_id", event.get("story_id", ""))).strip_edges()
			var boon := {
				"quest_id": boon_qid,
				"title": str(fx.get("title", event.get("title", "Ủy thác"))),
				"mods": Array(fx.get("mods", [])).duplicate(true),
			}
			var already_held: bool = false
			if "quest_boons" in c:
				var qboons: Array = c.get("quest_boons")
				if boon_qid != "":
					for existing_b in qboons:
						if (
							existing_b is Dictionary
							and str((existing_b as Dictionary).get("quest_id", "")).strip_edges() == boon_qid
						):
							already_held = true
							break
				if not already_held:
					qboons.append(boon)
			else:
				var boon_flag: String = "quest_boon:%s" % boon_qid
				if boon_qid != "" and _EventStore.has_flag(_db, c.id, boon_flag, now_season):
					already_held = true
				else:
					_EventStore.set_flag(_db, c.id, boon_flag, -1, boon)
			if already_held:
				return "quest boon already held: %s" % str(boon.title)
			var tp_add: int = int(fx.get("tree_points", 0))
			if tp_add > 0:
				c.tree_points += tp_add
			return "quest boon gained: %s" % str(boon.title)
		"access":
			var akey: String = str(fx.get("key", fx.get("target", fx.get("place_id", ""))))
			if akey == "":
				return ""
			var aexp_d: int = int(fx.get("expires_seasons", -1))
			var aexp: int = (now_season + aexp_d) if aexp_d >= 0 else -1
			_EventStore.set_flag(_db, c.id, "access:" + akey, aexp, true)
			return "access granted: %s" % akey
		"set_npc_flag":
			var target_id_n: String = _resolve_npc_target(str(fx.get("npc", "event_npc")), event)
			var rec_n: Dictionary = _db.get_record("people", target_id_n)
			if rec_n.is_empty():
				return ""
			var flag_name: String = str(fx.get("flag", ""))
			if flag_name != "":
				_EventStore.set_flag(_db, target_id_n, flag_name, -1, fx.get("value", true))
				var fl_n: Dictionary = Dictionary(rec_n.get("flags", {}))
				fl_n[flag_name] = fx.get("value", true)
				rec_n["flags"] = fl_n
				if rec_n.has("interaction_flags"):
					var ifl: Dictionary = Dictionary(rec_n.get("interaction_flags", {}))
					ifl[flag_name] = fx.get("value", true)
					rec_n["interaction_flags"] = ifl
				return "%s remembers: %s" % [str(rec_n.get("name", target_id_n)), flag_name]
			return ""
		"kill_npc":
			var ktarget: String = _resolve_npc_target(str(fx.get("npc", "event_npc")), event)
			var krec: Dictionary = _db.get_record("people", ktarget)
			if krec.is_empty() or not bool(krec.get("alive", false)):
				return ""
			if kill_npc_fn.is_valid():
				kill_npc_fn.call(ktarget, str(fx.get("cause", "Tử chiến")))
			else:
				krec["alive"] = false
				krec["death_cause"] = str(fx.get("cause", "Tử chiến"))
			return "%s was slain." % str(krec.get("name", ktarget))
		"dao_glimpse":
			var slot_key: String = DaoWay.glimpse_slot_key(c, _gd)
			if slot_key == "":
				warnings.append("dao_glimpse refused: realm %d ineligible or allowance already used" % c.realm_index)
				return ""
			var offer_bonus: int = maxi(0, int(fx.get("offer_bonus", 0)))
			var seed_str: String = str(rctx.get("game_seed", _game_seed()))
			var pref_ways: Array = (
				Array(fx.get("preferred_ways", [])) if fx.get("preferred_ways", null) is Array else []
			)
			var pref_cat: String = str(fx.get("preferred_category", "")).strip_edges()
			var offer_ids: Array = DaoWay.roll_glimpse_offer(
				c, _gd, seed_str, offer_bonus, pref_ways, pref_cat, slot_key, _db
			)
			if offer_ids.is_empty():
				# AC-DAO-17: |E| == 0 skips cleanly without consuming the realm's allowance.
				warnings.append("dao_glimpse skipped: no eligible Ways remaining")
				return ""
			var src_ev: String = str(event.get("template_id", event.get("id", event.get("source", ""))))
			var glimpse_payload := {"realm": c.realm_index, "offer": offer_ids, "source_event": src_ev}
			if slot_key == DaoWay.AVATAR_GLIMPSE_KEY:
				glimpse_payload["slot_key"] = DaoWay.AVATAR_GLIMPSE_KEY
			rctx["dao_glimpse"] = glimpse_payload
			var ev_out := {
				"kind": "dao_glimpse", "realm": c.realm_index, "offer": offer_ids.duplicate(), "source_event": src_ev
			}
			if slot_key == DaoWay.AVATAR_GLIMPSE_KEY:
				ev_out["slot_key"] = DaoWay.AVATAR_GLIMPSE_KEY
			rctx.events.append(ev_out)
			var offer_names: Array = []
			for wid in offer_ids:
				offer_names.append(str(DaoWay.way(_gd, str(wid)).get("name", wid)))
			return "Glimpse of The Way (Ngộ Đạo): %s" % ", ".join(offer_names)
		"npc_dao_awaken":
			var target_scope: String = str(fx.get("scope", "other")).strip_edges()
			if target_scope == "":
				target_scope = "other"
			var target_pid: String = _resolve_scope_id(target_scope, c, event)
			if target_pid == "" and target_scope in ["other", "npc"]:
				target_pid = str(Dictionary(event.get("scopes", {})).get("other", ""))
			if target_pid == "" and fx.has("npc") and str(fx.npc) != "event_npc":
				target_pid = str(fx.npc)
			if target_pid == "" and str(fx.get("cast_key", "")) != "" and _db != null:
				var by_ck: Dictionary = _EventConditions._person_by_cast_key(_db, str(fx.cast_key))
				target_pid = str(by_ck.get("id", ""))
			if target_pid == "" or _db == null:
				return ""
			var npc_rec_da: Dictionary = _db.get_record("people", target_pid)
			if npc_rec_da.is_empty() or not bool(npc_rec_da.get("alive", false)):
				return ""
			var awakened_id: String = DaoWay.try_awaken_scripted_rec(npc_rec_da, _gd, _db, year, season, true)
			if awakened_id == "":
				return ""
			_db.put("people", npc_rec_da)
			_db.mark_hook_dirty(target_pid)
			if _builds != null:
				_builds.refresh_power(target_pid)
			else:
				BuildGenerator.erase_db_power_cache(_db, target_pid)
			var w_dict: Dictionary = DaoWay.way(_gd, awakened_id)
			var w_name: String = str(w_dict.get("name", awakened_id))
			var npc_name: String = str(npc_rec_da.get("name", target_pid))
			return "%s awakens The Way: %s." % [npc_name, w_name]
		"build_piece":
			return _apply_build_piece(c, sheet, rng, event, fx, items, rctx)
		"ascend_upper_realm":
			return _apply_ascend_upper_realm(c, event, rctx)
	return ""


func _apply_ascend_upper_realm(c: Character, event: Dictionary, rctx: Dictionary) -> String:
	var year: int = int(rctx.get("year", 0))
	var season: int = int(rctx.get("season", 0))
	var src_ev: String = str(event.get("template_id", event.get("id", event.get("source", ""))))
	var sess: Variant = rctx.get("session", session_ref)
	var asc_fn_v: Variant = rctx.get("ascension_fn", ascension_fn)
	# Codex #05 / WB-P0-01: route Ascension through session.attempt_ascension() (or explicit ascension_fn)
	# only when no pending event would deadlock _guard(true). Otherwise return ascension_requires_tribulation = true
	# when tribulation is enabled so GameSession.choose() clears pending_event first and launches attempt_ascension().
	var sess_has_pending: bool = (
		sess != null
		and is_instance_valid(sess)
		and sess.has_method("has_pending_event")
		and bool(sess.call("has_pending_event"))
	)
	if sess != null and is_instance_valid(sess) and sess.has_method("attempt_ascension") and not sess_has_pending:
		var ares_v: Variant = sess.call("attempt_ascension")
		return _finalize_routed_ascension(c, event, rctx, ares_v, year, season)
	if asc_fn_v is Callable and (asc_fn_v as Callable).is_valid():
		var ares_fn: Variant = (asc_fn_v as Callable).call()
		return _finalize_routed_ascension(c, event, rctx, ares_fn, year, season)
	# Determine whether Heavenly Tribulation is enabled for this Ascension attempt.
	var explicit_trib: Variant = rctx.get("tribulation_enabled", null)
	var trib_on: bool
	if explicit_trib != null:
		trib_on = bool(explicit_trib)
	elif sess != null and is_instance_valid(sess) and "tribulation_enabled" in sess:
		trib_on = bool(sess.get("tribulation_enabled"))
	else:
		trib_on = TribulationRules.is_enabled(_gd)
	var is_pinnacle_hook: bool = (
		src_ev == "ev_hook_pinnacle_hoa_than_110" or src_ev == "ev_hook_pinnacle_ascend_revisit"
	)
	var requires_trib_gate: bool = (
		trib_on
		and (
			is_pinnacle_hook
			or TribulationRules.can_attempt_ascension(c, _gd)
		)
	)
	if requires_trib_gate:
		rctx["ascended"] = false
		rctx["ascension_requires_tribulation"] = true
		rctx.events.append(
			{
				"kind": "ascension_tribulation_required",
				"step_id": TribulationRules.ASCENSION_STEP_ID,
				"source_event": src_ev,
			}
		)
		return pick_reason(
			"Cửu Thiên Phi Thăng Kiếp chưa vượt qua — hãy khởi động Nghi Thức Phi Thăng để ứng kiếp 4 tầng!",
			"The 4-wave Ascension Tribulation has not been passed — initiate the Ascension Ritual to face it!"
		)
	return _complete_direct_ascension_ritual(c, event, rctx, year, season)


func _finalize_routed_ascension(
	c: Character, event: Dictionary, rctx: Dictionary, raw_res: Variant, year: int, season: int
) -> String:
	rctx["ascension_routed"] = true
	var res: Dictionary = raw_res as Dictionary if raw_res is Dictionary else {}
	rctx["ascension_result"] = res.duplicate(true)
	var did_ascend: bool = bool(res.get("ascended", false))
	if did_ascend:
		# Ensure milestone & chronicle record exist without duplicating if attempt_ascension() already logged them.
		var already_logged: bool = false
		if _db != null and c.id != "":
			for ev_rec in _db.events_of(c.id):
				if str((ev_rec as Dictionary).get("type", "")) == "player_ascended":
					already_logged = true
					break
		if already_logged:
			c.player_milestones["ascended_upper_realm"] = true
			rctx["ascended"] = true
			return pick_reason(
				"%s vượt qua Cửu Thiên Phi Thăng Kiếp, phi thăng Thượng Giới!" % c.name,
				"%s survived the Ascension Tribulation and ascended to the Upper Realm!" % c.name
			)
		return _complete_direct_ascension_ritual(c, event, rctx, year, season)
	rctx["ascended"] = false
	if bool(res.get("died", false)) or (res.has("survived") and not bool(res.get("survived", true))):
		rctx["ascension_failed"] = true
	var res_lines: Array = Array(res.get("lines", []))
	if not res_lines.is_empty():
		return str(res_lines[res_lines.size() - 1])
	var fail_reason: String = str(res.get("reason", res.get("fail_reason", "")))
	if fail_reason != "":
		return fail_reason
	return pick_reason(
		"Nghi thức Phi Thăng chưa hoàn tất trước Cửu Thiên Phi Thăng Kiếp.",
		"The Ascension Ritual did not complete the Ascension Tribulation."
	)


func _complete_direct_ascension_ritual(
	c: Character, event: Dictionary, rctx: Dictionary, year: int, season: int
) -> String:
	c.player_milestones["ascended_upper_realm"] = true
	if _db != null and c.id != "":
		var p_asc: Dictionary = _db.get_record("people", c.id)
		if not p_asc.is_empty():
			var pm_asc: Dictionary = Dictionary(p_asc.get("player_milestones", {})).duplicate(true)
			pm_asc["ascended_upper_realm"] = true
			p_asc["player_milestones"] = pm_asc
			_db.put("people", p_asc)
	var asc_place_id: String = str(event.get("place_id", c.location_id))
	var asc_place_rec: Dictionary = (
		_db.get_record("places", asc_place_id) if (_db != null and asc_place_id != "") else {}
	)
	var asc_place_name: String = (
		str(asc_place_rec.get("name", asc_place_id)) if not asc_place_rec.is_empty() else asc_place_id
	)
	if asc_place_name == "":
		asc_place_name = "Cửu Châu"
	var asc_params := {
		"actor": c.name,
		"actor_id": c.id,
		"place": asc_place_name,
		"place_id": asc_place_id,
		"year": year,
		"season": season,
	}
	var asc_text: String = (
		"Năm %d, %s phá toái hư không phía trên %s, phi thăng Thượng Giới trong ánh hào quang vạn trượng."
		% [year, c.name, asc_place_name]
	)
	if _db != null:
		var asc_eid: String = _db.log_event(
			year,
			season,
			"player_ascended",
			asc_text,
			[c.id] if c.id != "" else [],
			[asc_place_id] if asc_place_id != "" else [],
			[],
			{
				"news": true,
				"newsworthy": true,
				"ascended": true,
				"text_key": "history.player_ascended",
				"text_params": asc_params,
			}
		)
		_attach_chronicle_meta(asc_eid, "history.player_ascended", asc_params)
	rctx["ascended"] = true
	return pick_reason(
		"%s phá toái hư không, phi thăng Thượng Giới!" % c.name,
		"%s shattered the mortal firmament and ascended to the Upper Realm!" % c.name
	)


static func _normalize_build_piece_fx(spec: Dictionary) -> Dictionary:
	return {
		"type": "build_piece",
		"pool": str(spec.get("pool", "named")).strip_edges().to_lower(),
		"tag_bias": bool(spec.get("tag_bias", true)),
		"rarity_offset": int(spec.get("rarity_offset", 0)),
	}


const _BP_ELEMENT_ALIASES := {
	"kim": "metal",
	"metal": "kim",
	"moc": "wood",
	"wood": "moc",
	"thuy": "water",
	"water": "thuy",
	"hoa": "fire",
	"fire": "hoa",
	"tho": "earth",
	"earth": "tho",
	"loi": "thunder",
	"thunder": "loi",
	"lightning": "loi",
	"bang": "ice",
	"ice": "bang",
	"phong": "wind",
	"wind": "phong",
	"am": "dark",
	"dark": "am",
	"quang": "light",
	"light": "quang",
	"huyet": "blood",
	"blood": "huyet",
	"hu_khong": "void",
	"void": "hu_khong",
	"hon_don": "chaos",
	"chaos": "hon_don",
}
const _BP_VI_ELEMENTS := {
	"kim": true,
	"moc": true,
	"thuy": true,
	"hoa": true,
	"tho": true,
	"loi": true,
	"bang": true,
	"phong": true,
	"am": true,
	"quang": true,
	"huyet": true,
	"hu_khong": true,
	"hon_don": true,
}


## Opus GP-07 / Q5C: deterministic, duplicate-safe combat build-piece reward handler.
## Reads the player's top scoped build tags via [method StatSheet.scoped_lines] and element roots to weight
## eligible catalogue items ([code]named[/code], [code]set_piece[/code], [code]cong_phap[/code],
## [code]diagram_manual[/code]) bounded by realm tier & template weight, skipping owned uniques/manuals.
func _apply_build_piece(
	c: Character,
	sheet: StatSheet,
	_rng: RandomNumberGenerator,
	event: Dictionary,
	fx: Dictionary,
	items: Array,
	rctx: Dictionary
) -> String:
	if c == null or _gd == null or _db == null or _items == null:
		return ""
	var pool: String = str(fx.get("pool", "named")).strip_edges().to_lower()
	if not (pool in ["named", "set_piece", "cong_phap", "diagram_manual"]):
		pool = "named"
	var tag_bias: bool = bool(fx.get("tag_bias", true))
	var rarity_offset: int = int(fx.get("rarity_offset", 0))
	var year: int = int(rctx.get("year", 0))
	var season: int = int(rctx.get("season", 0))
	var ev_key: String = str(event.get("template_id", event.get("id", "bp")))
	var keyed: RandomNumberGenerator = RngUtils.keyed_rng(
		"build_piece:%s:%s:%s:%s:%d:%d:%d:%d"
		% [str(rctx.get("game_seed", _game_seed())), c.id, ev_key, pool, year, season, rarity_offset, _db.count("items")]
	)
	var signals: Dictionary = _extract_build_piece_signals(c, sheet)
	var granted: Dictionary = {}
	match pool:
		"named", "set_piece":
			granted = _pick_build_piece_named(c, signals, pool, tag_bias, rarity_offset, keyed, year)
			if granted.is_empty() and pool == "set_piece":
				granted = _pick_build_piece_named(c, signals, "named", tag_bias, rarity_offset, keyed, year)
			if granted.is_empty():
				granted = _pick_build_piece_cong_phap(c, signals, tag_bias, rarity_offset, keyed)
		"cong_phap":
			granted = _pick_build_piece_cong_phap(c, signals, tag_bias, rarity_offset, keyed)
		"diagram_manual":
			granted = _pick_build_piece_diagram_manual(c, signals, tag_bias, rarity_offset, keyed)
			if granted.is_empty():
				granted = _pick_build_piece_named(c, signals, "set_piece", tag_bias, rarity_offset, keyed, year)
			if granted.is_empty():
				granted = _pick_build_piece_cong_phap(c, signals, tag_bias, rarity_offset, keyed)
	if granted.is_empty():
		return ""
	return _give(c, granted, items)


func _extract_build_piece_signals(c: Character, sheet: StatSheet) -> Dictionary:
	var tags: Dictionary = {}
	var elems: Dictionary = {}
	if sheet != null:
		for raw_line in sheet.scoped_lines():
			if not (raw_line is Dictionary):
				continue
			var ld: Dictionary = raw_line as Dictionary
			var mag: float = maxf(1.0, absf(float(ld.get("value", 0.0))))
			for raw_sc in Array(ld.get("scope", [])):
				var sc: String = str(raw_sc).strip_edges().to_lower()
				if sc == "":
					continue
				tags[sc] = float(tags.get(sc, 0.0)) + mag
				if _BP_ELEMENT_ALIASES.has(sc):
					var alias_el: String = str(_BP_ELEMENT_ALIASES[sc])
					tags[alias_el] = float(tags.get(alias_el, 0.0)) + mag * 0.9
					var vi_el: String = sc if _BP_VI_ELEMENTS.has(sc) else alias_el
					elems[vi_el] = float(elems.get(vi_el, 0.0)) + mag
	if c != null and c.linh_can != null:
		for root_dict in [c.linh_can.elements, c.linh_can.variants]:
			if not (root_dict is Dictionary):
				continue
			for raw_el in (root_dict as Dictionary):
				var el_s: String = str(raw_el).strip_edges().to_lower()
				var purity: float = float((root_dict as Dictionary)[raw_el])
				if el_s == "" or purity <= 0.0:
					continue
				var root_w: float = maxf(1.0, purity / 20.0)
				tags[el_s] = float(tags.get(el_s, 0.0)) + root_w
				if _BP_ELEMENT_ALIASES.has(el_s):
					var al_r: String = str(_BP_ELEMENT_ALIASES[el_s])
					tags[al_r] = float(tags.get(al_r, 0.0)) + root_w * 0.9
					var vi_r: String = el_s if _BP_VI_ELEMENTS.has(el_s) else al_r
					elems[vi_r] = float(elems.get(vi_r, 0.0)) + root_w
				elif _BP_VI_ELEMENTS.has(el_s):
					elems[el_s] = float(elems.get(el_s, 0.0)) + root_w
	var top_tags: Array[String] = _sorted_weight_keys(tags)
	var top_elems: Array[String] = _sorted_weight_keys(elems)
	return {"tags": tags, "elements": elems, "top_tags": top_tags, "top_elements": top_elems}


static func _sorted_weight_keys(wmap: Dictionary) -> Array[String]:
	var keys: Array = wmap.keys()
	keys.sort_custom(
		func(a, b):
			var wa: float = float(wmap[a])
			var wb: float = float(wmap[b])
			if not is_equal_approx(wa, wb):
				return wa > wb
			return str(a) < str(b)
	)
	var out: Array[String] = []
	for k in keys:
		out.append(str(k))
	return out


func _owned_named_ids(c: Character) -> Dictionary:
	var owned: Dictionary = {}
	if _db == null or c == null or c.id == "":
		return owned
	for it in _db.items_of(c.id):
		if not (it is Dictionary):
			continue
		var itd: Dictionary = it as Dictionary
		var nid: String = str(itd.get("named", itd.get("named_id", ""))).strip_edges()
		if nid != "":
			owned[nid] = true
	return owned


func _pick_build_piece_named(
	c: Character,
	signals: Dictionary,
	pool: String,
	tag_bias: bool,
	rarity_offset: int,
	keyed: RandomNumberGenerator,
	year: int
) -> Dictionary:
	if _gd == null or _gd.registry == null or not _gd.registry.has_file("items_named"):
		return {}
	var named_list: Array = Array(_gd.file("items_named").get("named", []))
	if named_list.is_empty():
		return {}
	var owned: Dictionary = _owned_named_ids(c)
	var piece_to_set: Dictionary = {}
	var set_scopes: Dictionary = {}
	var owned_sets: Dictionary = {}
	if _gd.registry.has_file("items_sets"):
		for raw_s in Array(_gd.file("items_sets").get("sets", [])):
			if not (raw_s is Dictionary):
				continue
			var sd: Dictionary = raw_s as Dictionary
			var sid: String = str(sd.get("id", ""))
			var scopes_s: Dictionary = {}
			for raw_b in Array(sd.get("bonuses", [])):
				if raw_b is Dictionary:
					for raw_m in Array((raw_b as Dictionary).get("modifiers", [])):
						if raw_m is Dictionary:
							for sc in Array((raw_m as Dictionary).get("scope", [])):
								var scs: String = str(sc).strip_edges().to_lower()
								if scs != "":
									scopes_s[scs] = true
			set_scopes[sid] = scopes_s
			for raw_p in Array(sd.get("pieces", [])):
				var pid: String = str(raw_p).strip_edges()
				if pid == "":
					continue
				piece_to_set[pid] = sid
				if owned.has(pid):
					owned_sets[sid] = true
	var b: Dictionary = _gd.realm_budget(c.realm_index)
	var grade_cap: int = clampi(int(b.get("artifact_grade_max", c.realm_index + 2)) + rarity_offset, 1, 4)
	var grade_floor: int = clampi(maxi(1, grade_cap - 1), 1, grade_cap)
	var sig_tags: Dictionary = Dictionary(signals.get("tags", {}))
	var sig_elems: Dictionary = Dictionary(signals.get("elements", {}))
	var primary_cands: Array = []
	var fallback_cands: Array = []
	for raw_it in named_list:
		if not (raw_it is Dictionary):
			continue
		var itd: Dictionary = raw_it as Dictionary
		var nid: String = str(itd.get("id", "")).strip_edges()
		if nid == "" or owned.has(nid):
			continue
		if pool == "set_piece" and not piece_to_set.has(nid):
			continue
		var gr: int = int(itd.get("grade", 1))
		if gr > grade_cap:
			continue
		if not _items.named_available(_db, nid, year):
			continue
		var w: float = 1.0 + 0.25 * float(maxi(0, gr - 1))
		var sid_p: String = str(piece_to_set.get(nid, ""))
		if sid_p != "" and owned_sets.has(sid_p):
			w *= 3.0
		if tag_bias and (not sig_tags.is_empty() or not sig_elems.is_empty()):
			var overlap: float = 0.0
			var seen_it_tags: Dictionary = {}
			var it_el: String = str(itd.get("element", "")).strip_edges().to_lower()
			if it_el != "":
				seen_it_tags[it_el] = true
			var it_fam: String = str(itd.get("family", "")).strip_edges().to_lower()
			if it_fam != "":
				seen_it_tags[it_fam] = true
			var it_base: String = str(itd.get("base", "")).strip_edges().to_lower()
			if it_base != "":
				seen_it_tags[it_base] = true
			for raw_m in Array(itd.get("modifiers", [])):
				if raw_m is Dictionary:
					for sc in Array((raw_m as Dictionary).get("scope", [])):
						var scs: String = str(sc).strip_edges().to_lower()
						if scs != "":
							seen_it_tags[scs] = true
			if sid_p != "" and set_scopes.has(sid_p):
				for scs in Dictionary(set_scopes[sid_p]):
					seen_it_tags[str(scs)] = true
			for tk in seen_it_tags:
				if sig_tags.has(tk):
					overlap += 1.0 + minf(2.0, float(sig_tags[tk]) / 20.0)
				elif sig_elems.has(tk):
					overlap += 1.5
			if overlap > 0.0:
				w *= (1.0 + 2.5 * overlap)
		var entry := {"id": nid, "weight": w}
		if gr >= grade_floor:
			primary_cands.append(entry)
		else:
			fallback_cands.append(entry)
	var chosen_pool: Array = primary_cands if not primary_cands.is_empty() else fallback_cands
	if chosen_pool.is_empty():
		return {}
	chosen_pool.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var picked: Dictionary = RngUtils.weighted_pick(keyed, chosen_pool)
	if picked.is_empty():
		return {}
	return _items.named_artifact(str(picked.id), c.realm_index, _db, year)


func _known_or_held_cong_phap_ids(c: Character) -> Dictionary:
	var owned: Dictionary = {}
	if c == null:
		return owned
	for raw_tk in c.techniques:
		var tks: String = str(raw_tk).strip_edges()
		if tks != "":
			owned[tks] = true
		var ent_v: Variant = c.techniques[raw_tk]
		if ent_v is Dictionary:
			var def_v: Variant = (ent_v as Dictionary).get("def", null)
			if def_v is Dictionary:
				var dtid: String = str((def_v as Dictionary).get("tech_id", "")).strip_edges()
				if dtid != "":
					owned[dtid] = true
	if _db != null and c.id != "":
		for it in _db.items_of(c.id):
			if not (it is Dictionary):
				continue
			var itd: Dictionary = it as Dictionary
			if str(itd.get("kind", "")) != "cong_phap":
				continue
			var tid: String = str(itd.get("tech_id", "")).strip_edges()
			if tid != "":
				owned[tid] = true
	return owned


func _pick_build_piece_cong_phap(
	c: Character, signals: Dictionary, tag_bias: bool, rarity_offset: int, keyed: RandomNumberGenerator
) -> Dictionary:
	if _gd == null or _items == null:
		return {}
	var cp_file: Dictionary = _gd.cong_phap_file()
	var templates: Array = Array(cp_file.get("templates", []))
	var b: Dictionary = _gd.realm_budget(c.realm_index)
	var max_tier_idx: int = maxi(0, Array(cp_file.get("tiers", [])).size() - 1)
	var tier_cap: int = clampi(
		int(b.get("cong_phap_tier_max", mini(c.realm_index + 1, max_tier_idx))) + rarity_offset,
		0,
		max_tier_idx
	)
	var known_or_held: Dictionary = _known_or_held_cong_phap_ids(c)
	var sig_tags: Dictionary = Dictionary(signals.get("tags", {}))
	var sig_elems: Dictionary = Dictionary(signals.get("elements", {}))
	# Walk downward from tier_cap to 0 so exhausted top tiers cleanly fall back to lower tiers,
	# skipping any manual the player already knows or holds in inventory/equipment.
	for t_rank in range(tier_cap, -1, -1):
		var usable_cands: Array = []
		var other_cands: Array = []
		for raw_tpl in templates:
			if not (raw_tpl is Dictionary):
				continue
			var tpl: Dictionary = raw_tpl as Dictionary
			if int(tpl.get("tier", -1)) != t_rank:
				continue
			var tid: String = str(tpl.get("id", "")).strip_edges()
			if tid == "" or known_or_held.has(tid):
				continue
			var names: Array = Array(tpl.get("names", []))
			var is_usable: bool = names.is_empty()
			if not is_usable and c.linh_can != null:
				for raw_n in names:
					if c.linh_can.has(str(raw_n)):
						is_usable = true
						break
			var w: float = 1.25 if str(tpl.get("tech_kind", "")) == "main" else 1.0
			if tag_bias and (not sig_elems.is_empty() or not sig_tags.is_empty()):
				var overlap: float = 0.0
				for raw_n in names:
					var ns: String = str(raw_n).strip_edges().to_lower()
					if sig_elems.has(ns):
						overlap += 1.5 + minf(2.0, float(sig_elems[ns]) / 20.0)
					elif sig_tags.has(ns):
						overlap += 1.0 + minf(2.0, float(sig_tags[ns]) / 20.0)
				if overlap > 0.0:
					w *= (1.0 + 2.5 * overlap)
			var entry := {"id": tid, "tpl": tpl, "weight": w}
			if is_usable:
				usable_cands.append(entry)
			else:
				other_cands.append(entry)
		var pool: Array = usable_cands if not usable_cands.is_empty() else other_cands
		if not pool.is_empty():
			pool.sort_custom(func(a, b_it): return str(a.id) < str(b_it.id))
			var picked: Dictionary = RngUtils.weighted_pick(keyed, pool)
			if not picked.is_empty() and picked.get("tpl", null) is Dictionary:
				return _items.manual_from_template(picked["tpl"] as Dictionary)
	return {}


func _pick_build_piece_diagram_manual(
	c: Character, signals: Dictionary, tag_bias: bool, rarity_offset: int, keyed: RandomNumberGenerator
) -> Dictionary:
	if _gd == null or _gd.registry == null or not _gd.registry.has_file("crafting_diagrams"):
		return {}
	var known: Dictionary = {}
	for kd in c.known_diagrams:
		if kd is Dictionary:
			var did_k: String = str((kd as Dictionary).get("id", "")).strip_edges()
			if did_k != "":
				known[did_k] = true
	for it in _db.items_of(c.id):
		if it is Dictionary and str((it as Dictionary).get("kind", "")) == "diagram_manual":
			var did_m: String = str((it as Dictionary).get("diagram_id", "")).strip_edges()
			if did_m != "":
				known[did_m] = true
	var max_realm: int = c.realm_index + maxi(0, rarity_offset)
	var max_grade: int = clampi(c.realm_index + 1 + rarity_offset, 0, 4)
	var sig_tags: Dictionary = Dictionary(signals.get("tags", {}))
	var cands: Array = []
	for raw_d in Array(_gd.file("crafting_diagrams").get("diagrams", [])):
		if not (raw_d is Dictionary):
			continue
		var dd: Dictionary = raw_d as Dictionary
		var did: String = str(dd.get("id", "")).strip_edges()
		if did == "" or known.has(did):
			continue
		var rmin: int = int(dd.get("realm_min", 0))
		var gr: int = int(dd.get("grade", 0))
		if rmin > max_realm or gr > max_grade:
			continue
		var w: float = 1.0 + 0.4 * float(gr)
		if tag_bias and not sig_tags.is_empty():
			var blob: String = (
				"%s %s %s" % [str(dd.get("name", "")), str(dd.get("idea", "")), str(dd.get("origin", ""))]
			).to_lower()
			var hits: int = 0
			for tk in sig_tags:
				var tks: String = str(tk)
				if tks.length() >= 3 and blob.contains(tks):
					hits += 1
			if hits > 0:
				w *= (1.0 + 1.5 * float(hits))
		cands.append({"id": did, "weight": w})
	if cands.is_empty():
		return {}
	cands.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var picked: Dictionary = RngUtils.weighted_pick(keyed, cands)
	if picked.is_empty():
		return {}
	return _items.diagram_manual(str(picked.id))


## Static idempotent hidden-chronicle uncovering helper shared by [EventResolver] and [EventEngine]
static func uncover_chronicle_in_db(db: WorldDB, chronicle_id: String) -> Dictionary:
	if db == null or chronicle_id == "":
		return {"ok": false, "changed": false, "event_id": "", "text": ""}
	for e in db.all("events"):
		var data: Dictionary = Dictionary(e.get("data", {}))
		if str(data.get("id", "")) != chronicle_id:
			continue
		var is_hidden: bool = (
			str(e.get("type", "")) == "hidden"
			or bool(data.get("secret", false))
			or str(data.get("tier", "")) == "hidden"
		)
		if not is_hidden:
			return {"ok": true, "changed": false, "event_id": str(e.id), "text": str(e.get("text", ""))}
		data["secret"] = false
		data["tier"] = str(data.get("uncover_tier", "annal"))
		data["uncovered"] = true
		e["data"] = data
		e["type"] = str(data.get("story_kind", "tale"))
		return {"ok": true, "changed": true, "event_id": str(e.id), "text": str(e.get("text", ""))}
	return {"ok": false, "changed": false, "event_id": "", "text": ""}


func _apply_npc_effect(
	npc_rec: Dictionary,
	event: Dictionary,
	fx: Dictionary,
	rng: RandomNumberGenerator,
	abs_season: int,
	player_only: Variant,
	player_id: String,
	scheduled_followups: Array,
	warnings: Array
) -> void:
	var ftype: String = str(fx.get("type", ""))
	var po_key: String = ftype if ftype != "talisman" else ("talisman:" + str(fx.get("talisman", "")))
	if ftype == "dao_glimpse" or ftype == "ascend_upper_realm" or ftype == "build_piece":
		warnings.append("npc_mode skipped player-only effect '%s'" % po_key)
		return
	if player_only is Dictionary:
		var po_d: Dictionary = player_only as Dictionary
		if po_d.has(ftype) or po_d.has(po_key):
			warnings.append("npc_mode skipped player-only effect '%s'" % po_key)
			return
	elif player_only is Array:
		var po_a: Array = player_only as Array
		if po_a.has(ftype) or po_a.has(po_key):
			warnings.append("npc_mode skipped player-only effect '%s'" % po_key)
			return
	var pid: String = str(npc_rec.get("id", ""))
	var other_id: String = str(event.get("npc_id", ""))
	match ftype:
		"linh_thach":
			var amt: float = float(fx.get("amount", 0.0))
			if is_zero_approx(amt) or _db.count(WorldEconomy.TABLE) == 0:
				return
			var m_sect: String = MoneyLedger.market_sect_of(_db, str(npc_rec.get("location_id", "")))
			var src: String = str(fx.get("source", "commons"))
			var counter: String = _npc_money_counterparty(src, m_sect, npc_rec, other_id)
			if counter == "" or counter.ends_with(":"):
				return
			var ledger := MoneyLedger.new(_db)
			if amt > 0.0:
				if counter.begins_with("pool:"):
					var pool_sid: String = counter.substr(5)
					var floor_bal: float = MoneyLedger.pool_reserve_floor_of(_db, pool_sid)
					var paid_p: float = ledger.transfer_above_floor(
						counter, "npc:%s" % pid, amt, floor_bal, "npc_event"
					)
					var rem_p: float = maxf(0.0, amt - paid_p)
					if rem_p > 0.0 and floor_bal > 0.0:
						ledger.transfer("stash:%s" % pool_sid, "npc:%s" % pid, rem_p, "npc_event")
				else:
					ledger.transfer(counter, "npc:%s" % pid, amt, "npc_event")
			else:
				ledger.transfer("npc:%s" % pid, counter, -amt, "npc_event")
		"tu_vi":
			var cur_tv: float = float(npc_rec.get("tu_vi", 0.0))
			npc_rec["tu_vi"] = cur_tv + maxf(0.0, float(fx.get("amount", 0.0)))
		"material":
			if _items != null and _db != null and pid != "":
				var mat_id: String = str(fx.get("material", "")).strip_edges()
				var m_item: Dictionary = (
					_items.material(mat_id, 1)
					if mat_id != ""
					else _items.random_material(rng, int(fx.get("rarity_max", 2)), str(fx.get("element", "")))
				)
				if not m_item.is_empty():
					m_item["owner_id"] = pid
					_db.add("items", m_item)
		"khi_huyet_loss_pct":
			var v: float = float(npc_rec.get("vitality", 1.0)) - float(fx.get("amount", 0.0)) / 100.0
			npc_rec["vitality"] = maxf(0.1, v)  # off-screen NPC pulses wound but don't bypass ticker death accounting
		"tam_ma":
			npc_rec["tam_ma"] = clampf(float(npc_rec.get("tam_ma", 0.0)) + float(fx.get("amount", 0.0)), 0.0, 100.0)
		"dan_doc":
			npc_rec["dan_doc"] = clampf(float(npc_rec.get("dan_doc", 0.0)) + float(fx.get("amount", 0.0)), 0.0, 100.0)
		"relationship":
			if other_id != "" and Ties.enabled(_gd):
				var delta_r: int = int(fx.get("amount", 0))
				var sk: String = "friend" if delta_r >= 0 else "enmity"
				TieTick.enqueue(
					_db,
					{
						"kind": "soft",
						"holder": pid,
						"other": other_id,
						"sk": sk,
						"delta": absi(delta_r),
						"cause": {"kind": "npc_event"}
					}
				)
		"tie_add", "tie_strengthen", "tie_weaken", "tie_end", "pin_dao_lu", "add_dao_lu", "marry":
			if other_id == "" or not Ties.enabled(_gd):
				return
			var kind: String = "dao_lu" if ftype in ["pin_dao_lu", "add_dao_lu", "marry"] else str(fx.get("kind", "friend"))
			var d: int = int(fx.get("delta", 20))
			if ftype == "tie_weaken":
				d = -absi(d)
			if ftype == "tie_end":
				TieTick.enqueue(
					_db, {"kind": "end", "a": pid, "b": other_id, "reason": str(fx.get("reason", "parted"))}
				)
			elif kind == "debt":
				TieTick.enqueue(
					_db,
					{"kind": "debt", "debtor": pid, "creditor": other_id, "delta": d, "cause": {"kind": "npc_event"}}
				)
			elif kind in Ties.PINNED:
				if kind == "dao_lu":
					var npc_pre: Dictionary = {}
					_commit_dao_lu_effects_for_npc(pid, other_id, event, [fx], abs_season, npc_pre)
				else:
					TieTick.enqueue(_db, {"kind": "pinned", "a": pid, "b": other_id, "pk": kind, "authored": false})
			else:
				TieTick.enqueue(
					_db,
					{
						"kind": "soft",
						"holder": pid,
						"other": other_id,
						"sk": kind,
						"delta": d,
						"cause": {"kind": "npc_event"}
					}
				)
		"set_flag":
			var sid: String = _npc_scope_id(fx, pid, other_id)
			if sid != "":
				var dur: int = int(fx.get("expires_seasons", -1))
				_EventStore.set_flag(
					_db, sid, str(fx.get("flag", "")), (abs_season + dur) if dur >= 0 else -1, fx.get("value", true)
				)
		"clear_flag":
			var sid_c: String = _npc_scope_id(fx, pid, other_id)
			if sid_c != "":
				_EventStore.clear_flag(_db, sid_c, str(fx.get("flag", "")))
		"var_add":
			_EventStore.add_var(
				_db,
				_npc_scope_id(fx, pid, other_id),
				str(fx.get("var", "")),
				int(fx.get("amount", 0)),
				int(fx.get("min", -999999)),
				int(fx.get("max", 999999)),
				warnings
			)
		"var_set":
			_EventStore.set_var(
				_db,
				_npc_scope_id(fx, pid, other_id),
				str(fx.get("var", "")),
				int(fx.get("value", 0)),
				int(fx.get("min", -999999)),
				int(fx.get("max", 999999)),
				warnings
			)
		"grant_trait":
			var tid: String = str(fx.get("trait", ""))
			if tid != "" and _gd.registry.has_file(NpcTraits.FILE):
				var cat: Dictionary = NpcTraits.catalogue(_gd)
				var tk: String = str(cat.kind.get(tid, ""))
				if tk == "gained":
					NpcTraits.grant(_gd, npc_rec, tid, abs_season)
				elif tk in ["path", "lifestyle", "health", "coping"]:
					NpcTraits.grant_v2(_gd, npc_rec, tid, abs_season)
		"remove_trait":
			_remove_any_trait(npc_rec, str(fx.get("trait", "")))
		"sect_standing":
			var sid_s: String = str(npc_rec.get("sect_id", ""))
			if sid_s != "":
				SectMembers.new(_gd, _db).change_standing(sid_s, pid, float(fx.get("amount", 0.0)))
		"schedule_followup":
			var fu_ev: String = str(fx.get("event_id", ""))
			if fu_ev == "":
				return
			var tr_key: String = str(fx.get("target_root", "root"))
			var fu_root: String = pid
			if tr_key == "player":
				fu_root = player_id if player_id != "" else _find_player_id()
			elif tr_key in ["other", "npc"]:
				fu_root = other_id
			elif tr_key != "root" and tr_key != "":
				fu_root = tr_key
			if fu_root == "":
				return
			var delay: int = _roll_delay(rng, fx.get("delay_seasons", [2, 4]))
			var fu_scopes: Dictionary = Dictionary(fx.get("scopes", {})).duplicate(true)
			if tr_key == "player" and not fu_scopes.has("other"):
				fu_scopes["other"] = pid  # the NPC who triggered the follow-up for the player
			var fu_rec := {
				"event_id": fu_ev,
				"root_id": fu_root,
				"scheduled_at": abs_season,
				"due_season": abs_season + delay,
				"wait_seasons":
				int(fx.get("wait_seasons", _gd.budgets().get("pacing", {}).get("default_wait_seasons", 4))),
				"hook": str(fx.get("hook", "")),
				"hook_place_id": str(fx.get("hook_place_id", "")),
				"chain_id": "",
				"followup_of": str(event.get("title", event.get("template_id", ""))),
				"scopes": fu_scopes,
			}
			var fid: String = _EventStore.add_followup(_db, fu_rec)
			scheduled_followups.append(fid)
		"npc_dao_awaken":
			var sc_da: String = str(fx.get("scope", "other")).strip_edges()
			if sc_da == "":
				sc_da = "other"
			var target_pid_da: String = pid if sc_da == "root" else (other_id if sc_da in ["other", "npc"] else sc_da)
			if target_pid_da == "" and str(fx.get("cast_key", "")) != "" and _db != null:
				var by_ck_da: Dictionary = _EventConditions._person_by_cast_key(_db, str(fx.cast_key))
				target_pid_da = str(by_ck_da.get("id", ""))
			if target_pid_da == "" or _db == null:
				return
			var target_rec_da: Dictionary = npc_rec if target_pid_da == pid else _db.get_record("people", target_pid_da)
			if target_rec_da.is_empty() or not bool(target_rec_da.get("alive", false)):
				return
			var spy_da: int = maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
			var yr_da: int = abs_season / spy_da if abs_season > 0 else 0
			var sn_da: int = abs_season % spy_da if abs_season > 0 else 0
			var aw_da: String = DaoWay.try_awaken_scripted_rec(target_rec_da, _gd, _db, yr_da, sn_da, true)
			if aw_da != "":
				_db.put("people", target_rec_da)
				_db.mark_hook_dirty(target_pid_da)
				if _builds != null:
					_builds.refresh_power(target_pid_da)
				else:
					BuildGenerator.erase_db_power_cache(_db, target_pid_da)


func _first_catalog_entry_id(file_key: String, field_key: String) -> String:
	var cfg: Dictionary = _gd.file(file_key) if _gd.registry.has_file(file_key) else {}
	var coll: Variant = cfg.get(field_key, {})
	if coll is Dictionary and not (coll as Dictionary).is_empty():
		return str((coll as Dictionary).keys()[0])
	if coll is Array and not (coll as Array).is_empty() and (coll as Array)[0] is Dictionary:
		return str(((coll as Array)[0] as Dictionary).get("id", ""))
	return ""


static func _npc_scope_id(fx: Dictionary, pid: String, other_id: String) -> String:
	var sc: String = str(fx.get("scope", "root"))
	return pid if sc == "root" else (other_id if sc in ["other", "npc"] else ("world" if sc == "world" else sc))


func _mark_co_duyen_if_granted(fx: Dictionary, line: String, rctx: Dictionary) -> void:
	if line == "":
		return
	var ftype: String = str(fx.get("type", ""))
	var key: String = ftype if ftype != "talisman" else ("talisman:" + str(fx.get("talisman", "")))
	if Array(_gd.budgets().get("co_duyen_effects", [])).has(key):
		rctx["co_duyen_granted"] = true


func _take_from_pool_or_stash_player(c: Character, m_sect: String, amount: float, cause: String) -> int:
	if m_sect == "" or not is_finite(amount) or amount <= 0.0:
		return 0
	var ledger := MoneyLedger.new(_db, c)
	var floor_bal: float = MoneyLedger.pool_reserve_floor_of(_db, m_sect)
	var paid_pool: int = int(
		ledger.transfer_above_floor("pool:%s" % m_sect, MoneyLedger.PLAYER, amount, floor_bal, cause)
	)
	var rem: float = maxf(0.0, amount - float(paid_pool))
	var paid_stash: int = 0
	if rem > 0.0 and floor_bal > 0.0:
		paid_stash = int(ledger.transfer("stash:%s" % m_sect, MoneyLedger.PLAYER, rem, cause))
	return paid_pool + paid_stash


func _money_holder(source: String, c: Character, event: Dictionary, fx: Dictionary, amt: int) -> String:
	if amt < 0 and str(event.get("source", "")) == "template:loan_collection" and str(event.get("npc_id", "")) != "":
		return "npc:%s" % str(event.npc_id)
	var m_sect: String = MoneyLedger.market_sect_of(_db, str(c.location_id))
	match source:
		"stash":
			return "stash:%s" % m_sect
		"sect":
			var sid: String = _resolve_sect_id(str(fx.get("sect", "")), c, event)
			return "sect:%s" % sid
		"victim", "other_purse":
			var target: String = _resolve_npc_target(str(fx.get("npc", "event_npc")), event)
			return "npc:%s" % target
		_:
			return "pool:%s" % m_sect


func _npc_money_counterparty(source: String, m_sect: String, npc_rec: Dictionary, other_id: String) -> String:
	match source:
		"stash":
			return "stash:%s" % m_sect
		"sect":
			var sid: String = str(npc_rec.get("sect_id", ""))
			return ("sect:%s" % sid) if sid != "" else ("pool:%s" % m_sect)
		"victim", "other_purse":
			return ("npc:%s" % other_id) if other_id != "" else ("pool:%s" % m_sect)
		_:
			return "pool:%s" % m_sect


static func _resolve_npc_target(target_key: String, event: Dictionary) -> String:
	match target_key:
		"", "event_npc", "npc":
			return str(event.get("npc_id", ""))
		"other":
			var anchor: String = str(event.get("story_anchor_id", ""))
			return anchor if anchor != "" else str(event.get("npc_id", ""))
	return target_key


func _resolve_scope_id(scope: String, c: Character, event: Dictionary) -> String:
	match scope:
		"root", "player", "":
			return c.id
		"npc":
			return str(event.get("npc_id", ""))
		"other":
			var anchor: String = str(event.get("story_anchor_id", ""))
			return anchor if anchor != "" else str(event.get("npc_id", ""))
		"place":
			return str(event.get("place_id", c.location_id))
		"sect":
			return _resolve_sect_id("", c, event)
		"story":
			return str(event.get("story_instance_id", event.get("story_id", "")))
		"world":
			return "world"
	return scope


func _resolve_sect_id(explicit: String, c: Character, event: Dictionary) -> String:
	if explicit != "":
		if _db.has_record("sects", explicit):
			return explicit
		for s in _db.all("sects"):
			if str(s.get("key", "")) == explicit:
				return str(s.id)
	if str(event.get("sect_id", "")) != "":
		return str(event.sect_id)
	if c.sect_id != "":
		return c.sect_id
	var pl: Dictionary = _db.get_record("places", str(event.get("place_id", c.location_id)))
	return str(pl.get("sect_id", pl.get("holder", "")))


func _var_bounds(scope: String, vname: String, event: Dictionary, fx: Dictionary) -> Array:
	if fx.has("min") or fx.has("max"):
		return [int(fx.get("min", -2147483648)), int(fx.get("max", 2147483647))]
	if scope == "story":
		var sid: String = str(event.get("story_id", ""))
		if sid != "":
			for st in Array(_gd.file("events_stories").get("stories", [])):
				if st is Dictionary and str((st as Dictionary).get("id", "")) == sid:
					var vdef: Dictionary = Dictionary(
						Dictionary((st as Dictionary).get("variables", {})).get(vname, {})
					)
					if not vdef.is_empty():
						return [int(vdef.get("min", -2147483648)), int(vdef.get("max", 2147483647))]
	return [-2147483648, 2147483647]


func _roll_delay(rng: RandomNumberGenerator, raw_delay: Variant) -> int:
	if raw_delay is Array:
		var arr: Array = raw_delay as Array
		if arr.size() >= 2:
			return rng.randi_range(int(arr[0]), int(arr[1]))
		if arr.size() == 1:
			return int(arr[0])
		return 1
	return maxi(0, int(raw_delay))


func _remove_any_trait(prec: Dictionary, tid: String) -> bool:
	var cat: Dictionary = NpcTraits.catalogue(_gd)
	var tk: String = str(cat.kind.get(tid, ""))
	if tk == "gained":
		var nt: Dictionary = Dictionary(prec.get("npc_traits", {}))
		var g: Array = Array(nt.get("gained", []))
		var before: int = g.size()
		nt["gained"] = g.filter(func(e): return (str(e.get("id", "")) if e is Dictionary else str(e)) != tid)
		prec["npc_traits"] = nt
		return Array(nt.gained).size() < before
	if tk in ["path", "lifestyle", "health", "coping"]:
		return NpcTraits.remove_v2(_gd, prec, tid)
	return false


func _apply_trait_trigger(prec: Dictionary, trigger_id: String, now_season: int) -> String:
	var cat: Dictionary = NpcTraits.catalogue(_gd)
	var f: Dictionary = cat.file
	for k in ["gained", "coping"]:
		for t in Array(f.get(k, [])):
			if not (t is Dictionary):
				continue
			var td: Dictionary = t as Dictionary
			var tr_raw: Variant = td.get("trigger", td.get("triggers", ""))
			var hit: bool = false
			if tr_raw is Array:
				hit = (tr_raw as Array).has(trigger_id)
			else:
				hit = str(tr_raw) == trigger_id
			if hit:
				var tid: String = str(td.id)
				if k == "gained":
					NpcTraits.grant(_gd, prec, tid, now_season)
				else:
					NpcTraits.grant_v2(_gd, prec, tid, now_season)
				return tid
	return ""


func _direct_start_story(
	story_id: String, c: Character, sheet: StatSheet, scopes: Dictionary, year: int, season: int, warnings: Array
) -> Dictionary:
	var st_def: Dictionary = {}
	for st in Array(_gd.file("events_stories").get("stories", [])):
		if st is Dictionary and str((st as Dictionary).get("id", "")) == story_id:
			st_def = st as Dictionary
			break
	if st_def.is_empty():
		return {"ok": false, "reason": "unknown_story", "warning": "unknown story '%s'" % story_id}
	if bool(st_def.get("once_per_world", false)) and _EventStore.has_world_story_started(_db, story_id):
		return {
			"ok": false, "reason": "once_per_world", "warning": "story '%s' already started in this world" % story_id
		}
	var max_st: int = int(_gd.budgets().get("pacing", {}).get("stories_active_max_player", 3))
	var active: Array = _EventStore.active_stories(_db, c.id, false)
	if active.size() >= max_st:
		if not bool(st_def.get("priority", false)):
			var w: String = "story '%s' refused: active story cap %d reached" % [story_id, max_st]
			warnings.append(w)
			return {"ok": false, "reason": "story_cap_full", "warning": w}
		var displaced: bool = false
		for old_st in active:
			if not bool(old_st.get("priority", false)):
				_direct_end_story(str(old_st.id), "timed_out", year, season)
				displaced = true
				break
		if not displaced:
			var w2: String = "priority story '%s' refused: all active stories are priority" % story_id
			warnings.append(w2)
			return {"ok": false, "reason": "all_priority", "warning": w2}
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	var abs_s: int = year * spy + season
	var mult: float = float(st_def.get("budget_mult", 1.5))
	var imax: int = int(st_def.get("items_max", 2))
	var ch_id: String = _EventBudget.create_chain(_db, _gd, c, sheet, mult, imax)
	var stages: Array = Array(st_def.get("stages", []))
	var first_stage: String = str(stages[0].get("id", "")) if not stages.is_empty() else ""
	var init_vars := {}
	for vk in Dictionary(st_def.get("variables", {})):
		var vd: Dictionary = Dictionary(st_def.variables[vk])
		init_vars[str(vk)] = int(vd.get("init", 0))
	var rec := {
		"story_id": story_id,
		"name": str(st_def.get("name", story_id)),
		"root_id": c.id,
		"status": "active",
		"is_quest": false,
		"priority": bool(st_def.get("priority", false)),
		"stage": first_stage,
		"stage_fired": "",
		"started_season": abs_s,
		"timeout_seasons": int(st_def.get("timeout_seasons", 24)),
		"chain_id": ch_id,
		"scopes": scopes.duplicate(true),
		"variables": init_vars,
	}
	var inst_id: String = _EventStore.add_story(_db, rec)
	for vk in init_vars:
		var vd: Dictionary = Dictionary(st_def.variables[vk])
		_EventStore.set_var(
			_db, inst_id, str(vk), int(init_vars[vk]), int(vd.get("min", -2147483648)), int(vd.get("max", 2147483647))
		)
	return {"ok": true, "story": rec}


func _direct_advance_story(story_instance_id: String, next_stage: String) -> Dictionary:
	var rec: Dictionary = _EventStore.get_story(_db, story_instance_id)
	if rec.is_empty() or str(rec.get("status", "")) != "active":
		return {"ok": false}
	rec["stage"] = next_stage
	rec["stage_fired"] = ""
	_EventStore.put_story(_db, rec)
	return {"ok": true, "story": rec}


func _direct_end_story(story_instance_id: String, status: String, year: int, season: int) -> Dictionary:
	var rec: Dictionary = _EventStore.get_story(_db, story_instance_id)
	if rec.is_empty():
		return {"ok": false}
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	rec["status"] = status
	rec["ended_season"] = year * spy + season
	_EventStore.put_story(_db, rec)
	var st_def: Dictionary = {}
	for st in Array(_gd.file("events_stories").get("stories", [])):
		if st is Dictionary and str((st as Dictionary).get("id", "")) == str(rec.get("story_id", "")):
			st_def = st as Dictionary
			break
	var lk: String = "log_done" if status == "done" else ("log_timeout" if status == "timed_out" else "log_failed")
	var raw_log: String = str(st_def.get(lk, "Câu chuyện '%s' kết thúc (%s)." % [str(rec.get("name", "")), status]))
	var root_rec: Dictionary = _db.get_record("people", str(rec.get("root_id", "")))
	var rendered: String = _EventConditions.render_text(
		raw_log,
		{
			"player": str(root_rec.get("name", "")),
			"root": str(root_rec.get("name", "")),
			"story_name": str(rec.get("name", ""))
		}
	)
	var story_params := {
		"actor_id": str(rec.get("root_id", "")),
		"actor_name": str(root_rec.get("name", "")),
		"story_id": str(rec.get("story_id", "")),
		"story_name": str(rec.get("name", "")),
		"status": status,
		"year": year,
		"season": season,
	}
	var log_id: String = (
		_db
		. log_event(
			year,
			season,
			"story_end",
			rendered,
			[str(rec.get("root_id", ""))],
			[],
			[],
			{
				"story_id": str(rec.get("story_id", "")),
				"story_instance_id": story_instance_id,
				"status": status,
				"text_key": "history.story_end",
				"text_params": story_params,
			}
		)
	)
	_attach_chronicle_meta(log_id, "history.story_end", story_params)
	return {"ok": true, "story": rec, "event_id": log_id}


func _attach_chronicle_meta(event_id: String, text_key: String, text_params: Dictionary) -> void:
	if _db == null or event_id.is_empty():
		return
	var ev_rec: Dictionary = _db.get_record("events", event_id)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = text_key
		ev_rec["text_params"] = text_params.duplicate(true)


func _player_knows_any(person_ids: Array, player_id: String, met_set_opt: Variant = null) -> bool:
	if met_set_opt is Dictionary:
		var mset: Dictionary = met_set_opt as Dictionary
		for id_v in person_ids:
			var s: String = str(id_v)
			if s == "" or s == player_id:
				continue
			if mset.has(s):
				return true
			var rec: Dictionary = _db.get_record("people", s)
			if bool(rec.get("met_player", false)) or int(rec.get("attitude", 0)) != 0:
				return true
		return false
	var pid: String = player_id if player_id != "" else _find_player_id()
	var pl_rec: Dictionary = _db.get_record("people", pid) if pid != "" else {}
	var met_list: Array = Array(pl_rec.get("met_list", []))
	for id_v in person_ids:
		var s: String = str(id_v)
		if s == "" or s == pid:
			continue
		if met_list.has(s):
			return true
		var rec: Dictionary = _db.get_record("people", s)
		if bool(rec.get("met_player", false)) or int(rec.get("attitude", 0)) != 0:
			return true
	return false


func _find_player_id() -> String:
	if _db == null:
		return ""
	for p in _db.living():
		if bool(p.get("is_player", false)):
			return str(p.id)
	return ""


static func _parse_situation(name: String) -> int:
	match name.strip_edges().to_lower():
		"ambush":
			return FightRequest.Situation.AMBUSH
		"blind":
			return FightRequest.Situation.BLIND
	return FightRequest.Situation.FORESEEN


func _has_mercy_choice(event: Dictionary) -> bool:
	if bool(event.get("mercy_choice", false)):
		return true
	var src: String = str(event.get("source", ""))
	if src.begins_with("template:") and _gd != null:
		var tid: String = src.trim_prefix("template:")
		for t in _gd.event_templates().get("templates", []):
			if t is Dictionary and str((t as Dictionary).get("id", "")) == tid:
				return bool((t as Dictionary).get("mercy_choice", false))
	return false


func _treasure_accepts_opts() -> bool:
	if _treasure_opts_checked:
		return _treasure_has_opts
	_treasure_opts_checked = true
	if _items != null:
		for m in _items.get_method_list():
			if m is Dictionary and str((m as Dictionary).get("name", "")) == "treasure":
				_treasure_has_opts = Array((m as Dictionary).get("args", [])).size() >= 2
				break
	return _treasure_has_opts


func _make_treasure_item(treasure_id: String, opts: Dictionary) -> Dictionary:
	if opts.is_empty():
		return _items.treasure(treasure_id)
	if _treasure_accepts_opts():
		var item_v: Variant = _items.call("treasure", treasure_id, opts)
		if item_v is Dictionary:
			return item_v as Dictionary
	var fallback: Dictionary = _items.treasure(treasure_id)
	for k in opts:
		if not fallback.has(k):
			fallback[k] = opts[k]
	return fallback


func _give(c: Character, item: Dictionary, items: Array) -> String:
	item["owner_id"] = c.id
	var iid: String = _db.add("items", item)
	items.append(iid)
	return "gained %s [%s]" % [_items.describe(item), iid]


func _game_seed() -> String:
	if rating_clock.is_valid():
		var clock: Array = rating_clock.call()
		if not clock.is_empty():
			return str(clock[0])
	if _db != null and _db.has_record("world", "w_meta"):
		return str(_db.get_record("world", "w_meta").get("seed", ""))
	return "0"
