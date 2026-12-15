class_name Advisor
extends RefCounted
## Reads a [GameSession] and says what matters now: dangers (thọ nguyên, khí huyết,
## đan độc, tâm ma), the concrete path to the next breakthrough (which pill, which herbs,
## how many years), unspent Đạo Đồ points, craftable pills, idle pháp bảo, empty plots.
## Read-only: it never changes the session. Any frontend can show the result (the debug
## terminal's menu and HUD today, a Godot HUD later). Thresholds: session_advisor.json.
##
## A goal is {id, severity, text, command, action}: severity is "urgent", "warn", "goal" or
## "tip"; command is a terminal-style command that acts on it ("" when nothing can be done
## now); action is a short label for that command ("Plant Hoàng Tinh Sâm (15 LT)").
## An action is {label, command, group} for a menu.
##
## Usage:
## [codeblock]
## for g in Advisor.goals(session):
##     print("%s: %s" % [g.severity, g.text])
## var odds: Dictionary = Advisor.choice_odds(session, 0)   # {chance (0..1), text, ok, reason}
## [/codeblock]

const SEVERITY_ORDER := {"urgent": 0, "warn": 1, "goal": 2, "tip": 3}
const GROUP_ORDER := {"blocking": 0, "warning": 1, "opportunity": 2}
const _PlantPlan := preload("res://src/gameplay/session/advisor_plant_plan.gd")
const _Focus := preload("res://src/gameplay/session/advisor_focus.gd")
const RISK_BANDS := _Focus.RISK_BANDS
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

const _ALERT_ICON_BY_KIND := {
	"modal": "alert_event",
	"lifespan": "hourglass",
	"health": "heart",
	"toxicity": "pill_tox",
	"heart_demon": "heart_demon",
	"breakthrough": "breakthrough",
	"field": "herb_plot",
	"alchemy": "cauldron",
	"abode": "abode",
	"market_auction": "auction_gavel",
	"claim_box": "claim_box",
	"companion": "beast_paw",
	"formation": "formation",
	"dao_do": "dao_do",
	"dao": "dao",
	"tribulation": "tribulation",
	"sect": "sect",
	"quest": "quest",
	"gear": "artifact",
	"combat": "combat_shield",
	"money": "spirit_stone",
}
const _ALERT_WINDOW_BY_KIND := {
	"modal": "event",
	"lifespan": "character",
	"health": "character",
	"toxicity": "character",
	"heart_demon": "character",
	"breakthrough": "character",
	"combat": "character",
	"technique": "character",
	"field": "field",
	"alchemy": "alchemy",
	"abode": "abode",
	"market_auction": "market",
	"claim_box": "market",
	"companion": "beasts",
	"formation": "formations",
	"dao_do": "dao_do",
	"dao": "dao",
	"tribulation": "tribulation",
	"sect": "sect",
	"quest": "quests",
	"gear": "inventory",
	"money": "quests",
}

## Canonical 8 Q3b contextual onboarding hints (guidance-layer.md Rule 10, Formula F7, AC-GL-24).
const ONBOARDING_HINTS := _Focus.ONBOARDING_HINTS
## Extended 6 Wave A-C contextual onboarding hints (Gameplay Polish R2 `T2-07`, `P2-3`).
const WAVE_AC_ONBOARDING_HINTS := _Focus.WAVE_AC_ONBOARDING_HINTS


## Formula F1 Z1a slot capacity from available width [param w_z1a], [param compact], and `ui_hud.json` knobs.
static func z1a_slot_cap(w_z1a: float, compact: bool, hud_cfg: Dictionary = {}) -> int:
	if w_z1a <= 0.0:
		return 0
	var max_eff: int = (
		int(hud_cfg.get("alerts_shown_max_compact", 4)) if compact else int(hud_cfg.get("alerts_shown_max", 8))
	)
	var icon_w: float = maxf(1.0, float(hud_cfg.get("alert_icon_w", 40.0)))
	var gap: float = maxf(0.0, float(hud_cfg.get("alert_row_gap", 6.0)))
	return maxi(0, mini(max_eff, int(floor((w_z1a + gap) / (icon_w + gap)))))


## Formula F1 Z1a overflow folding (guidance-layer.md Rule 3, F1, AC-GL-29).
## Safe at `slot_cap = 0`: blocking alerts fold into `"+|B| !"` and are never silently dropped.
static func fold_z1a_alerts(sorted_alerts: Array, slot_cap: int) -> Dictionary:
	var cap: int = maxi(0, slot_cap)
	var blocking: Array = []
	var non_blocking: Array = []
	for raw_a in sorted_alerts:
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			(blocking if str(a.get("group", "opportunity")) == "blocking" else non_blocking).append(a)
	var b_cnt: int = blocking.size()
	var n_cnt: int = non_blocking.size()
	var shown_b: int = b_cnt if b_cnt <= cap else maxi(0, cap - 1)
	var n_b: int = b_cnt - shown_b
	var rem: int = maxi(0, cap - shown_b - (1 if n_b > 0 else 0))
	var shown_n: int = n_cnt if n_cnt <= rem else maxi(0, rem - 1)
	var n_nb: int = n_cnt - shown_n
	return {
		"slot_cap": cap,
		"shown_B": shown_b,
		"N_b": n_b,
		"rem": rem,
		"shown_N": shown_n,
		"N_nb": n_nb,
		"shown_blocking": blocking.slice(0, shown_b),
		"shown_non_blocking": non_blocking.slice(0, shown_n),
		"overflow_blocking": blocking.slice(shown_b),
		"overflow_non_blocking": non_blocking.slice(shown_n),
		"blocking_chip": ("+%d !" % n_b) if n_b > 0 else "",
		"non_blocking_chip": ("+%d" % n_nb) if n_nb > 0 else "",
	}


## Formula F1 Z5 `Check focus` escalation predicate (guidance-layer.md Rule 3, F1, AC-GL-23):
## true iff `escalate_seasons > 0`, `ignored_seasons >= escalate_seasons`, and `alert.kind` is not muted.
static func is_alert_escalated(alert: Dictionary, ignored_seasons: int, muted_kinds: Dictionary = {}) -> bool:
	var esc_n: int = int(alert.get("escalate_seasons", 0))
	if esc_n <= 0 or ignored_seasons < esc_n:
		return false
	return str(alert.get("group", "")) == "blocking" or not bool(muted_kinds.get(str(alert.get("kind", "")), false))


## Filters [param alerts_list] to currently escalated alerts for HUD Z5 `Check focus` stops.
static func escalated_alerts(alerts_list: Array, ignored_by_id: Dictionary, muted_kinds: Dictionary = {}) -> Array:
	var out: Array = []
	for raw_a in alerts_list:
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			if is_alert_escalated(a, int(ignored_by_id.get(str(a.get("id", "")), 0)), muted_kinds):
				out.append(a.duplicate(true))
	return out


## Unified lifespan warning severity (guidance-layer.md Rule 3, Formula F4, AC-GL-11):
## returns `"urgent"`, `"warn"`, or `"none"` from `session_advisor.json` thresholds
## (`lifespan_warn_share = 0.10`, `lifespan_urgent_share = 0.03`, `lifespan_urgent_years = 5.0`).
## Degenerate `lifespan_cap <= 0.0` is guarded to `"urgent"` with zero division.
static func lifespan_severity(age: float, lifespan_cap: float, cfg: Dictionary = {}) -> String:
	if lifespan_cap <= 0.0:
		return "urgent"
	var left: float = maxf(0.0, lifespan_cap - age)
	var share: float = left / maxf(1.0, lifespan_cap)
	if (
		share <= float(cfg.get("lifespan_urgent_share", 0.03)) + 1e-9
		or left <= float(cfg.get("lifespan_urgent_years", 5.0)) + 1e-9
	):
		return "urgent"
	if share <= float(cfg.get("lifespan_warn_share", 0.10)) + 1e-9:
		return "warn"
	return "none"


static func _is_observer_session(s: GameSession) -> bool:
	if s == null:
		return false
	if s.has_method("is_observer_mode"):
		return bool(s.call("is_observer_mode"))
	var raw_mode: Variant = s.get("session_mode")
	if raw_mode is String:
		var mode_s: String = str(raw_mode)
		if mode_s in ["POST_DEATH_OBSERVER", "OBSERVER_READONLY", "OBSERVER_GOD"]:
			return true
	return str(s.playthrough_status) == "observer"


## Every goal that applies now, most severe first (compat alias of [method alerts]).
static func goals(s: GameSession) -> Array:
	return alerts(s)


## Prioritized alerts and goals obeying [method GameSession._guard] modal precedence and Formula F1
## deterministic sort (`blocking -> warning -> opportunity`, `urgent -> warn -> goal -> tip`, registration order).
## Every alert carries all 13 canonical keys (`id, kind, group, severity, title_key, body_key, params,
## icon_key, target_window, target_subject, snoozable, escalate_seasons, cli_command`) plus backward-compatible
## `text`/`command`/`action` (guidance-layer.md Rules 2, 3, 8, 11; AC-GL-09, AC-GL-11, AC-GL-12, AC-GL-17..20).
## Strictly read-only.
static func alerts(s: GameSession) -> Array:
	var out: Array = []
	if s == null or s.player == null or s.gd == null or s.db == null:
		return out
	var c: Character = s.player
	if (
		s.life_over
		or s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or not c.alive
	):
		if s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
			(
				out
				. append(
					_g(
						"succession",
						"urgent",
						"This life has ended. Choose an heir, rebirth, or end the playthrough.",
						"succession",
						"Inspect succession",
						"blocking",
						false,
						{
							"icon_key": "succession",
							"target_window": "succession",
						}
					)
				)
			)
		return out
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file("session_advisor")
	var rem_esc: int = int(cfg.get("reminder_escalate_seasons", 2))
	# Blocking modal alerts in strict GameSession._guard() precedence order (Rule 11, ADR-0016):
	# 1. pending_perk_offer -> 2. pending_way_glimpse -> 3. pending_event -> 4. pending_mercy
	if not s.pending_perk_offer.is_empty():
		var first_perk: String = str(s.pending_perk_offer[0])
		(
			out
			. append(
				_g(
					"perk_pick",
					"urgent",
					"A Destiny Perk (Thiên mệnh) offer is waiting for your choice.",
					"commit_perk %s" % first_perk,
					"Choose your Destiny Perk",
					"blocking",
					false,
					{
						"params": {"first_perk": first_perk, "count": s.pending_perk_offer.size()},
						"icon_key": "perk",
						"target_window": "character",
						"target_subject": first_perk,
					}
				)
			)
		)
	if s.has_pending_way_glimpse():
		var offer_arr: Array = Array(s.pending_way_glimpse.get("offer", []))
		var first_way: String = str(offer_arr[0]) if not offer_arr.is_empty() else ""
		(
			out
			. append(
				_g(
					"way_glimpse",
					"urgent",
					"A Way Glimpse (Ngộ Đạo) offer is waiting for your choice.",
					"way_pick %s" % first_way,
					"Choose your Way",
					"blocking",
					false,
					{
						"params":
						{
							"first_way": first_way,
							"count": offer_arr.size(),
							"realm": int(s.pending_way_glimpse.get("realm", c.realm_index))
						},
						"icon_key": "dao",
						"target_window": "dao_do",
						"target_subject": first_way,
					}
				)
			)
		)
	if s.has_pending_event():
		var ev_title: String = str(s.pending_event.get("title", "event"))
		(
			out
			. append(
				_g(
					"event",
					"urgent",
					"An event is waiting: %s" % ev_title,
					"event",
					"Answer the event",
					"blocking",
					false,
					{
						"params": {"title": ev_title},
						"target_subject": str(s.pending_event.get("id", "")),
					}
				)
			)
		)
	if s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_name: String = (
			str(s.db.peek_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
		)
		(
			out
			. append(
				_g(
					"mercy",
					"urgent",
					"Decide the fate of %s (spare or kill)." % m_name,
					"mercy spare",
					"Decide fate of %s" % m_name,
					"blocking",
					false,
					{
						"params": {"target_id": m_tid, "target_name": m_name},
						"icon_key": "mercy",
						"target_subject": m_tid,
					}
				)
			)
		)
	# Non-blocking pending_tribulation_reward (Rule 11.5): opportunity / goal without suppressing normal actions.
	if not s.pending_tribulation_reward.is_empty():
		(
			out
			. append(
				_g(
					"tribulation_reward",
					"goal",
					"Heavenly Tribulation survival reward awaits: claim your reward.",
					"tribulation reward",
					"Claim Heavenly Tribulation reward",
					"opportunity",
					true,
					{
						"target_subject": str(s.pending_tribulation_reward.get("step_id", "")),
					}
				)
			)
		)

	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var left: float = maxf(0.0, life - c.age)
	var bottleneck: bool = CultivationRules.at_bottleneck(c, gd)
	var life_sev: String = lifespan_severity(c.age, life, cfg)
	if life_sev != "none":
		(
			out
			. append(
				_g(
					"lifespan",
					life_sev,
					(
						"Thọ nguyên: %.1f years left (dies at %d). Only a breakthrough or a life-extending pill adds years."
						% [left, int(life)]
					),
					"breakthrough" if bottleneck else "",
					"",
					"warning",
					life_sev != "urgent",
					{
						"params": {"left_y": left, "cap_y": int(life), "severity": life_sev},
					}
				)
			)
		)
	if c.vitality * 100.0 < float(cfg.khi_huyet_warning_pct):
		var kh_pct: int = int(c.vitality * 100.0)
		out.append(
			_g(
				"khi_huyet",
				"warn",
				"Khí huyết %d%%: you are wounded and weaker in fights. Rest (cultivate) before exploring." % kh_pct,
				"cul %d" % int(cfg.menu.cultivate_seasons),
				"Rest and cultivate a year",
				"warning",
				true,
				{"params": {"pct": kh_pct}}
			)
		)
	# Character Stats (#7, AC-CS-50): honor dan_doc_no_penalty & true toxicity_effect_divisor (never raw int(c.dan_doc)).
	if c.dan_doc >= float(cfg.dan_doc_warning) and not sh.has_flag("dan_doc_no_penalty"):
		var tox_div: float = maxf(1.0, float(gd.session().pill.get("toxicity_effect_divisor", 100.0)))
		var cut_pct: int = roundi(clampf(c.dan_doc / tox_div * 100.0, 0.0, 100.0))
		out.append(
			_g(
				"dan_doc",
				"warn",
				"Đan độc %.0f: pills work %d%% worse until it fades." % [c.dan_doc, cut_pct],
				"",
				"",
				"warning",
				true,
				{"params": {"dan_doc": c.dan_doc, "cut_pct": cut_pct}}
			)
		)
	if c.tam_ma >= float(cfg.tam_ma_warning):
		var bl_pct: float = CultivationRules.backlash_chance(c, gd, sh).total
		out.append(
			_g(
				"tam_ma",
				"warn",
				"Tâm ma %.0f: a breakthrough now risks tẩu hỏa nhập ma (%.0f%%)." % [c.tam_ma, bl_pct],
				"",
				"",
				"warning",
				true,
				{"params": {"tam_ma": c.tam_ma, "backlash_pct": bl_pct}}
			)
		)
	# Character Stats (#7, AC-CS-50): pre-Nascent Soul heart demon warning iff projected > 20.0.
	var ns_idx: int = gd.realm_index("nguyen_anh")
	if c.realm_index == ((ns_idx - 1) if ns_idx > 0 else 2):
		var fail_gain: float = float(gd.breakthrough_rules().get("failure_tam_ma_gain", 15.0))
		var projected_tm: float = c.tam_ma + fail_gain * CharacterRules.resist_factor(gd, sh.total("tam_ma_resist_pct"))
		if projected_tm > 20.0 + 1e-9:
			(
				out
				. append(
					_g(
						"pre_ns_tam_ma",
						"warn",
						(
							"Pre-Nascent Soul heart demon risk: a failed breakthrough raises tâm ma to %.1f (> 20.0)."
							% projected_tm
						),
						"",
						"",
						"warning",
						true,
						{
							"params": {"tam_ma": c.tam_ma, "projected_tam_ma": projected_tm, "threshold": 20.0},
							"target_subject": "tam_ma",
						}
					)
				)
			)

	out.append_array(_breakthrough_goals(s, c, gd, sh, bottleneck, rem_esc))
	out.append_array(_tribulation_goals(s, c, gd, sh))
	out.append_array(_combat_defence_goals(s, c, gd, sh))
	out.append_array(_ladder_warnings(s, c, gd, sh))
	out.append_array(_market_alerts(s, c, gd, rem_esc))
	out.append_array(_companion_goals(s, c, gd, sh, cfg, rem_esc))
	out.append_array(_abode_alerts(s, c, gd, rem_esc))
	out.append_array(_dao_way_goals(s, c, gd, sh))
	out.append_array(_sect_goals(s, c))
	out.append_array(_quest_goals(s, c, rem_esc))
	if c.tree_points > 0:
		out.append(
			_g(
				"tree",
				"goal",
				"%d Đạo Đồ point(s) to spend." % c.tree_points,
				"tree",
				"Spend %d Đạo Đồ point(s)" % c.tree_points,
				"opportunity",
				true,
				{"params": {"points": c.tree_points}}
			)
		)
	out.append_array(_field_goals(s, c, gd, sh))
	out.append_array(_craft_goals(s, c, gd, sh))
	out.append_array(_gear_goals(s, c, gd, sh))
	out.append_array(_formation_preset_goals(s, c, gd, sh))
	for it in s.db.items_of(c.id):
		if it.kind == "treasure":
			(
				out
				. append(
					_g(
						"treasure_" + str(it.id),
						"goal",
						"You hold %s. Using it changes your linh căn for good." % it.name,
						"use %s" % it.id,
						"Use %s" % it.name,
						"opportunity",
						true,
						{
							"title_key": "alert.treasure.title",
							"body_key": "alert.treasure.body",
							"params": {"item_id": str(it.id), "item_name": str(it.name)},
							"target_subject": str(it.id),
						}
					)
				)
			)
	out.append_array(_investment_goals(s, c, gd, sh))
	if c.linh_thach < int(cfg.low_linh_thach):
		if can_work_here(s):
			out.append(
				_g(
					"money",
					"tip",
					"Only %d linh thạch. Missions and bounties pay." % c.linh_thach,
					"mission",
					"Earn linh thạch (mission / bounty)",
					"opportunity",
					true,
					{"params": {"linh_thach": c.linh_thach}}
				)
			)
		else:
			var work: String = nearest_work_place(s)
			var hop: String = next_hop(s, c.location_id, work)
			var wname: String = str(s.db.get_record("places", work).get("name", work))
			(
				out
				. append(
					_g(
						"money",
						"tip",
						(
							"Only %d linh thạch, and no work here. %s has bounties." % [c.linh_thach, wname]
							if work != ""
							else "Only %d linh thạch; no bounties anywhere near." % c.linh_thach
						),
						("go %s" % hop) if hop != "" else "",
						"Travel toward %s for bounty work" % wname,
						"opportunity",
						true,
						{
							"body_key": "alert.money.away_body",
							"params": {"linh_thach": c.linh_thach, "place_id": work, "place_name": wname},
							"target_window": "",
							"target_subject": work,
						}
					)
				)
			)

	# Formula F1 exact deterministic sort: (G(group), S(severity), reg_index).
	var indexed: Array = []
	for i in out.size():
		indexed.append([out[i], i])
	indexed.sort_custom(
		func(a, b):
			var ga: int = int(GROUP_ORDER.get(str(a[0].get("group", "opportunity")), 2))
			var gb: int = int(GROUP_ORDER.get(str(b[0].get("group", "opportunity")), 2))
			if ga != gb:
				return ga < gb
			var sa: int = int(SEVERITY_ORDER.get(str(a[0].get("severity", "tip")), 3))
			var sb: int = int(SEVERITY_ORDER.get(str(b[0].get("severity", "tip")), 3))
			return sa < sb if sa != sb else int(a[1]) < int(b[1])
	)
	return indexed.map(func(x): return x[0])


## Pure-peek v2 seasonal companion upkeep summary computed from `creatures_linh_thu.json` and
## `creatures_linh_trung.json` (Spirit Beasts Rule 2; replaces retired v1 `feed_cost` / `feed_lt_by_realm`).
## Returns safe zero defaults on empty rosters or null session/player.
static func companion_seasonal_upkeep(s: GameSession) -> Dictionary:
	var out := {"beast_feed_lt": 0, "colony_feed_lt": 0, "total_feed_lt": 0, "colony_diet_value": 0}
	if s == null or s.player == null or s.gd == null or s.db == null:
		return out
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(s.gd, s.db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(s.gd, s.db)
	var b_total: int = 0
	for raw_b in bk.owned_peek(c):
		var b: Dictionary = raw_b as Dictionary
		if not bool(b.get("hatched_this_season", false)):
			b_total += bk.beast_feed_season(c, b)
	var c_total: int = 0
	var c_diet: int = 0
	for raw_col in c.insect_colonies:
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var mode: String = str(col.get("mode", "maintain"))
		if (
			mode == "dormant"
			or bool(col.get("hatched_this_season", false))
			or bool(col.get("evolved_this_season", false))
		):
			continue
		if mode == "maintain":
			c_total += maxi(0, ck.maintain_feed(c, col) - maxi(0, int(col.get("prepaid_feed_lt", 0))))
		else:
			var plan: Dictionary = ck.plan_auto_feed(c, col)
			c_total += int(plan.get("stone_due", 0))
			c_diet += int(plan.get("v_diet_season", 0))
	out["beast_feed_lt"] = b_total
	out["colony_feed_lt"] = c_total
	out["total_feed_lt"] = b_total + c_total
	out["colony_diet_value"] = c_diet
	return out


## v2 Spirit Beasts & Spirit Insects alerts (#19, AC-GL-18; zero v1 feed_cost):
## emits `swarm_overload`, `beast_injured:<id>`, `beast_unfed:<id>`, `beast_advance:<id>`,
## `colony_evolve:<id>`, and `colony_<id>` unpaid shortfalls targeting `"beasts"`.
static func _companion_goals(
	s: GameSession, c: Character, gd: GameData, sh: StatSheet, cfg: Dictionary, rem_esc: int = 2
) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null:
		return out
	if s.beasts != null:
		var max_stage: int = int(s.beasts.config().get("max_stage", 3))
		var loy_warn_default: int = int(cfg.get("beast_loyalty_warning", 40))
		for raw_b in s.beasts.owned_peek(c):
			var b: Dictionary = raw_b as Dictionary
			var bid: String = str(b.get("id", ""))
			var bname: String = str(b.get("nickname", ""))
			if bname == "":
				bname = str(b.get("name", bid if bid != "" else "Linh thú"))
			var inj: int = int(b.get("injured_seasons", 0))
			if inj > 0:
				(
					out
					. append(
						_g(
							"beast_injured:" + bid,
							"warn",
							"%s is injured (%d season(s) remaining) and cannot deploy." % [bname, inj],
							"beasts",
							"Check injured %s" % bname,
							"warning",
							true,
							{
								"params": {"beast_id": bid, "name": bname, "seasons": inj},
							}
						)
					)
				)
			var loy: int = int(b.get("loyalty", 0))
			var loy_thresh: int = (
				maxi(BeastKeeper.loyalty_min_for(gd, c.realm_index, b), loy_warn_default)
				if int(b.get("realm_index", 0)) > c.realm_index
				else loy_warn_default
			)
			var bill: int = 0 if bool(b.get("hatched_this_season", false)) else s.beasts.beast_feed_season(c, b)
			if loy < loy_thresh or (bill > 0 and c.linh_thach < bill) or int(b.get("unpaid_seasons", 0)) > 0:
				(
					out
					. append(
						_g(
							"beast_unfed:" + bid,
							"warn",
							"%s is hungry or restless (loyalty %d); seasonal upkeep %d LT." % [bname, loy, bill],
							"beasts",
							"Tend %s" % bname,
							"warning",
							true,
							{
								"params":
								{
									"beast_id": bid,
									"name": bname,
									"loyalty": loy,
									"threshold": loy_thresh,
									"feed_lt": bill
								},
								"escalate_seasons": rem_esc,
							}
						)
					)
				)
			if (
				int(b.get("stage", 0)) >= max_stage
				and int(b.get("realm_index", 0)) < s.beasts.max_allowed_realm_for(c, bid, b)
			):
				(
					out
					. append(
						_g(
							"beast_advance:" + bid,
							"goal",
							"%s is at peak stage and ready to advance to the next realm." % bname,
							"beasts",
							"Advance %s" % bname,
							"opportunity",
							true,
							{
								"params":
								{"beast_id": bid, "name": bname, "target_realm": int(b.get("realm_index", 0)) + 1},
							}
						)
					)
				)
	if s.colonies != null and not c.insect_colonies.is_empty():
		var trim: Dictionary = s.colonies.evaluate_overload_trim(c, sh)
		if bool(trim.get("overloaded", false)):
			var load_v: float = float(trim.get("total_load", 0.0))
			var bud_v: float = float(trim.get("budget", 0.0))
			(
				out
				. append(
					_g(
						"swarm_overload",
						"warn",
						(
							"Swarm control overloaded (load %.1f > budget %.1f): trim deployed insects or colonies will trim automatically."
							% [load_v, bud_v]
						),
						"beasts",
						"Trim deployed swarm",
						"warning",
						true,
						{
							"params": {"total_load": load_v, "budget": bud_v},
							"target_subject": "swarm",
							"escalate_seasons": rem_esc,
						}
					)
				)
			)
		var min_counts: Array = Array(s.colonies.config().get("evolve_min_count", [100, 250, 600, 1500]))
		var max_realm: int = maxi(0, gd.realms().size() - 1)
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var mode: String = str(col.get("mode", "maintain"))
			if mode == "dormant":
				continue
			var cid: String = str(col.get("id", ""))
			var sid: String = str(col.get("species_id", cid))
			var sdef: Dictionary = s.colonies.species_def(sid)
			var cname: String = str(sdef.get("name_vi", sdef.get("name", sid)))
			var cur_t: int = int(col.get("tier", 0))
			if cur_t < mini(max_realm, c.realm_index + 1) and not min_counts.is_empty():
				var min_c: int = int(min_counts[clampi(cur_t, 0, min_counts.size() - 1)])
				var cnt: int = int(col.get("count", 0))
				if cnt >= min_c:
					(
						out
						. append(
							_g(
								"colony_evolve:" + cid,
								"goal",
								"%s has %d insects (>= %d) and is ready for Devouring Evolution." % [cname, cnt, min_c],
								"beasts",
								"Evolve %s" % cname,
								"opportunity",
								true,
								{
									"params":
									{
										"colony_id": cid,
										"name": cname,
										"count": cnt,
										"min_count": min_c,
										"target_tier": cur_t + 1
									},
								}
							)
						)
					)
			if bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
				continue
			var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
			if mode == "maintain":
				var due: int = maxi(0, s.colonies.maintain_feed(c, col) - prepaid)
				if c.linh_thach < due:
					(
						out
						. append(
							_g(
								"colony_" + cid,
								"warn",
								"%s needs %d LT this season to maintain or risks Hunger Shock." % [cname, due],
								"beasts",
								"Check your companions",
								"warning",
								true,
								{
									"title_key": "alert.colony_unfed.title",
									"body_key": "alert.colony_unfed.body",
									"params": {"colony_id": cid, "name": cname, "due_lt": due},
									"target_subject": cid,
									"escalate_seasons": rem_esc,
								}
							)
						)
					)
			else:
				var plan: Dictionary = s.colonies.plan_auto_feed(c, col)
				if not bool(plan.get("can_pay", false)):
					var due_lt: int = int(plan.get("stone_due", 0))
					var diet_v: int = int(plan.get("v_diet_season", 0))
					(
						out
						. append(
							_g(
								"colony_" + cid,
								"warn",
								(
									"%s lacks seasonal diet/stones (%d LT, %d diet value) and risks Hunger Shock."
									% [cname, due_lt, diet_v]
								),
								"beasts",
								"Check your companions",
								"warning",
								true,
								{
									"title_key": "alert.colony_unfed.title",
									"body_key": "alert.colony_unfed.body",
									"params": {"colony_id": cid, "name": cname, "due_lt": due_lt, "diet_value": diet_v},
									"target_subject": cid,
									"escalate_seasons": rem_esc,
								}
							)
						)
					)
	return out


## Market (#20, AC-GL-17): announced staggered Great-Seat/City Auctions (T-4..T), live Open Auctions,
## and unclaimed Place Claim Box lots (`claim:<place_id>:<player_id>`). Never scans Tier-1 shelves for
## breakthrough pills or breakthrough main herbs.
static func _market_alerts(s: GameSession, c: Character, gd: GameData, rem_esc: int = 2) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null or s.db == null:
		return out
	var now_s: int = s.season_index()
	var ann_window: int = int(_MarketAuctions.config(gd).get("auction_announce_seasons", 4))
	if s.db.count(_MarketAuctions.TABLE) > 0:
		var seen_auc_places: Dictionary = {}
		var sh: StatSheet = null
		for raw_a in s.db.all(_MarketAuctions.TABLE):
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			var status: String = str(auc.get("status", ""))
			var pid: String = str(auc.get("place_id", ""))
			if (status != "announced" and status != "open") or pid == "" or seen_auc_places.has(pid):
				continue
			var pname: String = str(s.db.peek_record("places", pid).get("name", pid))
			var s_left: int = maxi(0, int(auc.get("fire_season", now_s)) - now_s)
			var has_consign: bool = false
			for raw_lot in Array(auc.get("lots", [])):
				if raw_lot is Dictionary and str((raw_lot as Dictionary).get("consignor_id", "")) == c.id:
					has_consign = true
					break
			var is_watched: bool = bool(auc.get("watched", false))
			var watched: bool = is_watched or pid == c.location_id
			var travel_s: int = 0
			if pid != c.location_id:
				if sh == null:
					sh = s.sheet()
				var est_a: Dictionary = Travel.estimate_journey_risk(
					s.db, c, c.location_id, pid, "ground", {"current_abs_season": now_s}, gd, sh, s.knowledge, s.season_time_used
				)
				travel_s = int(est_a.get("arrival_seasons", 1)) if bool(est_a.get("ok", false)) else -1
			var can_reach: bool = (pid == c.location_id) or (travel_s >= 0 and travel_s <= s_left)
			var depart_now: bool = (pid != c.location_id) and (travel_s > 0) and (s_left <= travel_s + 1)
			var watch_pfx: String = "[Watched] " if is_watched else ""
			if status == "open":
				seen_auc_places[pid] = true
				var open_txt: String = (
					"%sAuction open now at %s: enter before season end to bid." % [watch_pfx, pname]
					if pid == c.location_id
					else (
						"%sAuction open now at %s (~%d season(s) travel): enter before season end to bid."
						% [watch_pfx, pname, travel_s]
						if travel_s > 0
						else "%sAuction open now at %s: enter before season end to bid." % [watch_pfx, pname]
					)
				)
				(
					out
					. append(
						_g(
							"auction_open:" + pid,
							"warn",
							open_txt,
							"market",
							"Visit auction at %s" % pname,
							"opportunity",
							true,
							{
								"params":
								{
									"place_id": pid,
									"place_name": pname,
									"auction_id": str(auc.get("id", "")),
									"seasons_left": 0,
									"watched": is_watched,
									"travel_seasons": travel_s,
									"can_reach_in_time": can_reach,
									"depart_now": depart_now,
								},
								"escalate_seasons": rem_esc if (has_consign or watched) else 0,
							}
						)
					)
				)
			elif status == "announced" and (s_left <= ann_window or (is_watched and travel_s > 0 and s_left <= travel_s + 1)):
				seen_auc_places[pid] = true
				var eta_note: String = ""
				if pid != c.location_id and travel_s > 0:
					if travel_s > s_left:
						eta_note = " (travel ~%d season(s) — fast travel needed)" % travel_s
					elif travel_s == s_left:
						eta_note = " (travel ~%d season(s) — depart now)" % travel_s
					else:
						eta_note = " (travel ~%d season(s))" % travel_s
				var urgent_watch: bool = (is_watched or has_consign) and travel_s > 0 and s_left <= travel_s
				var esc_due: bool = (has_consign or watched) and (s_left <= maxi(1, travel_s))
				(
					out
					. append(
						_g(
							"auction_soon:" + pid,
							"warn" if urgent_watch else "goal",
							"%sAuction announced at %s in %d season(s)%s." % [watch_pfx, pname, s_left, eta_note],
							"market",
							"Inspect auction at %s" % pname,
							"warning" if urgent_watch else "opportunity",
							true,
							{
								"params":
								{
									"place_id": pid,
									"place_name": pname,
									"auction_id": str(auc.get("id", "")),
									"seasons_left": s_left,
									"watched": is_watched,
									"travel_seasons": travel_s,
									"can_reach_in_time": can_reach,
									"depart_now": depart_now,
								},
								"escalate_seasons": rem_esc if esc_due else 0,
							}
						)
					)
				)
	# Place Claim Box lots: O(1) lookup via WorldDB's secondary claim index instead of scanning all places.
	if s.db.has_claim_items(c.id):
		var prefix: String = _MarketAuctions.CLAIM_OWNER_PREFIX
		var suffix: String = ":" + c.id
		var pref_len: int = prefix.length()
		var suf_len: int = suffix.length()
		var has_loc: bool = false
		var has_home: bool = false
		var other_pids: Array = []
		var seen_pid: Dictionary = {}
		for raw_k in s.db.claim_buckets_of(c.id):
			var k: String = str(raw_k)
			if not k.begins_with(prefix) or not k.ends_with(suffix) or k.length() <= pref_len + suf_len:
				continue
			var pid_s: String = k.substr(pref_len, k.length() - pref_len - suf_len)
			if pid_s == "" or seen_pid.has(pid_s):
				continue
			seen_pid[pid_s] = true
			if pid_s == c.location_id:
				has_loc = true
			elif pid_s == c.home_id:
				has_home = true
			elif bool(s.db.get_record("places", pid_s).get("market", false)):
				other_pids.append(pid_s)
		var claim_places: Array = []
		if has_loc:
			claim_places.append(c.location_id)
		if has_home:
			claim_places.append(c.home_id)
		claim_places.append_array(other_pids)
		for pid in claim_places:
			var pid_s: String = str(pid)
			var lots: Array = s.db.items_of(_MarketAuctions.claim_owner(pid_s, c.id))
			if lots.is_empty():
				continue
			var pname: String = str(s.db.get_record("places", pid_s).get("name", pid_s))
			(
				out
				. append(
					_g(
						"claim_box:" + pid_s,
						"goal",
						"%d unclaimed item(s) waiting in your Claim Box at %s." % [lots.size(), pname],
						"market",
						"Collect Claim Box at %s" % pname,
						"opportunity",
						true,
						{
							"params": {"place_id": pid_s, "place_name": pname, "count": lots.size()},
						}
					)
				)
			)
	return out


## Heavenly Tribulation (#22, AC-GL-19b, AC-TK-80, AC-TK-81): previews wave_count, pool threat classes,
## and no-heal rule WITHOUT disclosing the wave draw; warns whenever any slotted art carries escape > 0.
static func _tribulation_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null:
		return out
	if not TribulationRules.should_trigger(gd, c.realm_index, s.tribulation_enabled):
		return out
	var step: Dictionary = TribulationRules.step_for(gd, c.realm_index)
	if step.is_empty():
		return out
	var step_id: String = str(step.get("id", ""))
	var wave_count: int = int(step.get("wave_count", TribulationRules.config(gd).get("wave_count", 3)))
	var threat_set: Dictionary = {}
	for b in TribulationRules.bosses_for_step(gd, step_id):
		if b is Dictionary:
			var mk: String = str((b as Dictionary).get("main_kind", ""))
			if mk != "":
				threat_set[mk] = true
	var threats: Array = threat_set.keys()
	threats.sort()
	(
		out
		. append(
			_g(
				"tribulation_ready",
				"warn",
				(
					"Next breakthrough triggers Heavenly Tribulation (%d waves, threats: %s, no healing between waves)."
					% [wave_count, ", ".join(threats) if not threats.is_empty() else "mixed"]
				),
				"tribulation",
				"Prepare for Heavenly Tribulation",
				"warning",
				true,
				{
					"params": {"step_id": step_id, "wave_count": wave_count, "threats": threats, "no_heal": true},
					"target_subject": step_id,
				}
			)
		)
	)
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	if prof != null:
		Diagrams.compile_read(gd, s.db, c, prof, sh)
		if TribulationRules.has_escape_art(prof):
			(
				out
				. append(
					_g(
						"tribulation_escape_art",
						"warn",
						"A slotted escape art is armed: fleeing fails Heavenly Tribulation and kills the cultivator.",
						"tribulation",
						"Remove escape art before tribulation",
						"warning",
						true,
						{
							"params": {"step_id": step_id},
							"target_subject": step_id,
						}
					)
				)
			)
	return out


## Computes Physical effective health at 0 linh lực for a compiled [FighterProfile]
## (Combat Defence & Healing Formulas G at x = 0; AC-CB-71, AC-GL-19d). Pure read-only.
static func zero_qi_phys_ehp_for_profile(prof: FighterProfile, gd: GameData) -> Dictionary:
	var min_ratio: float = float(gd.combat().get("advisor_min_ehp_ratio", 1.25)) if gd != null else 1.25
	if prof == null or gd == null:
		return {"ok": false, "ehp": 0.0, "health_max": 0.0, "ratio": 0.0, "min_ratio": min_ratio, "warn": false}
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	if not k.errors.is_empty():
		return {"ok": false, "ehp": 0.0, "health_max": 0.0, "ratio": 0.0, "min_ratio": min_ratio, "warn": false}
	var r: int = clampi(prof.realm, 0, k.u.size() - 1)
	var u: float = float(k.u[r])
	var d_r: float = float(k.realm_def[r])
	var health_max: float = k.health_units * u * prof.n_body * k.health_mult * d_r
	var qi_base: float = k.qi_units * u * prof.n_qi
	var s_body: float = maxf(0.0, prof.body_shield) * health_max
	var s_std: float = 0.0
	for shd in prof.shields:
		if shd != null and shd.standing:
			var stops_phys: float = float(shd.stops.get("phys", shd.stops.get(&"phys", 1.0)))
			if stops_phys > 0.0:
				s_std += maxf(0.0, shd.size) * qi_base * stops_phys
	var r_fix_pts: float = prof.body_pts * prof.bs_mult + float(prof.resist.get("phys", prof.resist.get(&"phys", 0.0)))
	var b_pts: float = prof.block + prof.body_block * prof.bs_mult
	for w in prof.wards:
		if w != null and w.model == ExtraWardDef.Model.RESERVED:
			r_fix_pts += (
				(
					float(w.payload.get(&"phys", w.payload.get("phys", 0.0)))
					+ float(w.payload.get(&"all", w.payload.get("all", 0.0)))
				)
				* prof.ward_layer
			)
			b_pts += w.block
	var r_fix: float = (r_fix_pts / (100.0 + r_fix_pts)) if r_fix_pts >= 0.0 else (r_fix_pts / 100.0)
	var b_fix: float = b_pts * float(k.block_unit[r]) * prof.stage_mult
	# Standard stream reference hit D_ref = I * 1 s (typical rotation c_rate 1.6 * M_typical = 5.786 * U * d_r; 36.51 at QR).
	var lam_fix: float = maxf(0.02, 1.0 - r_fix - b_fix / maxf(1.0, 5.786 * u * d_r))
	var ehp: float = (health_max + s_std + s_body) / lam_fix
	var ratio: float = ehp / maxf(1e-6, health_max)
	return {
		"ok": true,
		"ehp": ehp,
		"health_max": health_max,
		"ratio": ratio,
		"min_ratio": min_ratio,
		"warn": ratio < min_ratio
	}


## Computes Physical effective health at 0 linh lực for the session's player (AC-CB-71, AC-GL-19d). Pure read-only.
static func zero_qi_phys_ehp(s: GameSession, sh: StatSheet = null) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"ok": false, "ehp": 0.0, "health_max": 0.0, "ratio": 0.0, "min_ratio": 1.25, "warn": false}
	var eff_sh: StatSheet = sh if sh != null else s.sheet()
	return zero_qi_phys_ehp_for_profile(FighterCompiler.compile(s.player, s.gd, s.db, eff_sh), s.gd)


static func _combat_defence_goals(s: GameSession, _c: Character, _gd: GameData, sh: StatSheet) -> Array:
	var res: Dictionary = zero_qi_phys_ehp(s, sh)
	if not bool(res.get("ok", false)) or not bool(res.get("warn", false)):
		return []
	var ratio: float = float(res.ratio)
	var min_r: float = float(res.min_ratio)
	return [
		_g(
			"combat_low_zero_qi_ehp",
			"warn",
			"Zero-qi Physical eHP is %.2fx health (below %.2fx): vulnerable if linh lực runs dry." % [ratio, min_r],
			"sheet",
			"Inspect combat defence",
			"warning",
			true,
			{
				"params":
				{"ratio": ratio, "min_ratio": min_r, "ehp": float(res.ehp), "health_max": float(res.health_max)},
				"target_subject": "combat",
			}
		)
	]


## Cave Abode (#47, AC-GL-20b): unpaid upkeep (suppressing grade-drop wording and Z5 escalation on Grade-1
## abodes with zero upkept works), fading upkept works (`escalate_seasons = rem_esc`), and pending raises.
static func _abode_alerts(s: GameSession, c: Character, gd: GameData, rem_esc: int = 2) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null or c.home_id == "" or s.db == null:
		return out
	var home_qi: Dictionary = Dictionary(s.db.get_record("places", c.home_id).get("qi", {}))
	var rec: Dictionary = CaveAbode.home_rec(home_qi, c.id)
	if rec.is_empty():
		return out
	var grade: int = CaveAbode.grade_of(rec)
	var mine: Dictionary = Dictionary(home_qi.get("layer1", {}).get(c.id, {}))
	var active_upkept_count: int = 0
	for raw_wid in mine.keys():
		var wid: String = str(raw_wid)
		var wrec: Dictionary = Dictionary(mine[raw_wid])
		if bool(wrec.get("left", false)):
			continue
		var wdef: Dictionary = MapWorks.work(gd, wid)
		if str(wdef.get("kind", "")) != "upkept" or str(wrec.get("by", "")) == ProvinceBuildings.BY:
			continue
		if CaveAbode.eff_level(gd, home_qi, c.id, "w:%s" % wid, int(wrec.get("level", 0)), 0) <= 0:
			continue
		active_upkept_count += 1
		var w_unpaid: int = int(wrec.get("unpaid", 0))
		if w_unpaid > 0:
			var s_left: int = maxi(0, int(wdef.get("fade_seasons", 2)) - w_unpaid)
			var wname: String = str(wdef.get("name", wid))
			(
				out
				. append(
					_g(
						"abode_work_fading:" + wid,
						"warn",
						"%s upkeep unpaid (%d season(s); %d season(s) before fading)." % [wname, w_unpaid, s_left],
						"abode",
						"Check fading work %s" % wname,
						"warning",
						true,
						{
							"params":
							{"work_id": wid, "name": wname, "unpaid": w_unpaid, "seasons_before_fade": s_left},
							"escalate_seasons": rem_esc,
						}
					)
				)
			)
	if CaveAbode.is_abode(rec):
		var unpaid: int = int(rec.get("unpaid", 0))
		if unpaid > 0:
			var fade_n: int = int(CaveAbode.cfg(gd).get("grade_fade_seasons", 4))
			if grade > 1:
				var before_drop: int = maxi(0, fade_n - unpaid)
				(
					out
					. append(
						_g(
							"abode_upkeep_unpaid",
							"warn",
							(
								"Cave Abode (grade %d) upkeep unpaid: %d season(s) before grade drop."
								% [grade, before_drop]
							),
							"abode",
							"Pay abode upkeep",
							"warning",
							true,
							{
								"params":
								{
									"grade": grade,
									"unpaid": unpaid,
									"seasons_before_drop": before_drop,
									"can_drop_grade": true
								},
								"target_subject": c.home_id,
								"escalate_seasons": rem_esc,
							}
						)
					)
				)
			else:
				# Grade-1 Cave Abode never drops grade (cave-abode.md:40); never escalate with 0 upkept works.
				(
					out
					. append(
						_g(
							"abode_upkeep_unpaid",
							"warn",
							"Grade-1 Cave Abode upkeep unpaid (%d season(s)); Grade 1 does not fall." % unpaid,
							"abode",
							"Check abode upkeep",
							"warning",
							true,
							{
								"body_key": "alert.abode_upkeep_unpaid.grade1_body",
								"params":
								{
									"grade": 1,
									"unpaid": unpaid,
									"can_drop_grade": false,
									"upkept_works": active_upkept_count
								},
								"target_subject": c.home_id,
							}
						)
					)
				)
		var pending_g: int = int(rec.get("pending", 0))
		if pending_g > 0:
			(
				out
				. append(
					_g(
						"abode_raise_pending",
						"tip",
						"Cave Abode raise to grade %d completes next season." % pending_g,
						"abode",
						"View Cave Abode",
						"opportunity",
						true,
						{
							"params": {"target_grade": pending_g},
							"target_subject": c.home_id,
						}
					)
				)
			)
	return out


## The Way (#39, AC-DAO-15, AC-GL-20a): emits `dao_glimpse_unused` heads-up from Foundation Establishment
## (`r >= dao_glimpse_realm_min`) while this realm's glimpse is unused (showing unspent points and noting
## 110–170 nodes / 20 pts to first capstone; absent once used or while a glimpse modal is pending).
static func _dao_way_goals(s: GameSession, c: Character, gd: GameData, _sh: StatSheet) -> Array:
	if c == null or gd == null or (s != null and s.has_pending_way_glimpse()):
		return []
	var glimpses_left: int = 0
	var is_avatar_slot: bool = false
	var cost_per: int = DaoWay.node_cost(gd)
	var n_min: int = 110
	var n_max: int = 170
	var cap_pts: int = 20
	if gd.registry != null and gd.registry.has_file(DaoWay.DATA_FILE):
		var slot_k: String = DaoWay.glimpse_slot_key(c, gd)
		if slot_k != "":
			var consts: Dictionary = DaoWay.constants(gd)
			glimpses_left = DaoWay.glimpses_per_realm(gd)
			is_avatar_slot = (slot_k == DaoWay.AVATAR_GLIMPSE_KEY)
			n_min = int(consts.get("dao_node_min", 110))
			n_max = int(consts.get("dao_node_max", 170))
			cap_pts = int(consts.get("dao_capstone_depth", 10)) * cost_per
	elif c.realm_index >= 1:
		var raw_g: Variant = c.get("dao_glimpses_left")
		if raw_g is int or raw_g is float:
			glimpses_left = maxi(0, int(raw_g))
		elif raw_g is Dictionary:
			glimpses_left = maxi(
				0, int((raw_g as Dictionary).get(c.realm_index, (raw_g as Dictionary).get(str(c.realm_index), 0)))
			)
		elif gd.registry != null and gd.registry.has_file("dao_ways"):
			var per_r: Array = Array(gd.file("dao_ways").get("glimpses_per_realm", []))
			if c.realm_index < per_r.size():
				var used_g: Variant = c.get("dao_glimpses_used")
				var used_n: int = int((used_g as Dictionary).get(c.realm_index, 0)) if used_g is Dictionary else 0
				glimpses_left = maxi(0, int(per_r[c.realm_index]) - used_n)
	if glimpses_left <= 0:
		return []
	var unspent: int = maxi(0, c.tree_points)
	var lead: String = (
		(
			"Your Avatar's 5th Dao Glimpse is ready (%d unspent pt(s)). Stat lines on your Avatar's Way count at 50%%; a"
			% unspent
		)
		if is_avatar_slot
		else "This realm's Dao Glimpse is unused (%d unspent pt(s)). A" % unspent
	)
	var body: String = (
		"%s Way graph holds %d–%d nodes (%d pts/node; %d pts to first capstone)."
		% [lead, n_min, n_max, cost_per, cap_pts]
	)
	return [
		_g(
			"dao_glimpse_unused",
			"goal",
			body,
			"",
			"Use Dao Glimpse",
			"opportunity",
			true,
			{
				"params":
				{
					"glimpses_left": glimpses_left,
					"realm_index": c.realm_index,
					"is_avatar": is_avatar_slot,
					"unspent_points": unspent,
					"node_min": n_min,
					"node_max": n_max,
					"node_cost": cost_per,
					"first_capstone_pts": cap_pts,
				},
				"target_window": "dao_do",
				"target_subject": "the_way",
			}
		)
	]


## Recommends safe, conservative R8 Pre-Fight Preparation Choice presets for [param c] in [param situation]
## (`"foreseen"`, `"ambush"`, or `"blind"`). Never selects voluntary self-harm (max-HP / lifespan loss) unless
## required by a capstone (e.g. Kiếp Đạo *Walk Into the Storm* forcing >= 1 Trial in Foreseen). Pure read-only.
static func recommend_prep_choices(
	c: Character, gd: GameData, _db: WorldDB = null, situation: String = "foreseen", _foe_rec: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	if c == null or gd == null or c.way_nodes_open.is_empty():
		return out
	var sit: String = situation.strip_edges().to_lower()
	if sit == "":
		sit = "foreseen"
	for raw_spec in DaoWay.available_prep_choices(c, gd, sit):
		var spec: Dictionary = raw_spec as Dictionary
		var sid: String = str(spec.get("id", ""))
		var max_p: int = maxi(1, int(spec.get("max_picks", 1)))
		var min_p: int = maxi(0, int(spec.get("min_picks", 0)))
		match sid:
			"hoang_tuyen_depth", "hoang_tuyen_lantern":
				out[sid] = 0
			"thien_vows":
				var free_vows: Array = (
					(["no_talismans"] if c.slotted_talismans.is_empty() and c.slotted_phu_bao.is_empty() else [])
					+ ["no_pills"]
				)
				out[sid] = free_vows.slice(0, max_p)
			"thien_dao_rule":
				out[sid] = (["no_mending", "measured_haste"] if max_p >= 2 else ["no_mending"]).slice(0, max_p)
			"thien_dao_law", "thien_dao_rewrite":
				out[sid] = "cooldown_min"
			"kiep_trials":
				out[sid] = ["no_pills"] if min_p >= 1 else []
			"ti_webs":
				out[sid] = int(spec.get("max", 3))
			"vuc_rules":
				out[sid] = (
					(["bright_ground", "heavy_air", "lords_stacks"] if max_p >= 3 else ["bright_ground", "heavy_air"])
					. slice(0, max_p)
				)
			"hoang_decree":
				out[sid] = (["no_haste", "kneel"] if max_p >= 2 else ["no_haste"]).slice(0, max_p)
			"ma_sacrifice":
				out[sid] = []
			"luan_hoi_path":
				out[sid] = 0 if str(spec.get("mode", "int_range")) == "int_range" else "0"
			"ky_go_sacrifice":
				out[sid] = -1 if str(spec.get("mode", "int_range")) == "int_range" else "auto"
			"hoa_paint_ground":
				out[sid] = (["forest", "mist_ground"] if max_p >= 2 else ["forest"]).slice(0, max_p)
			_:
				out[sid] = spec.get("default")
	return out


## The Way (#39, AC-DAO-15, AC-DAO-23, AC-GL-20a) node purchase preview: computes exact post-curve
## marginal gain on curved stats (`herb_growth_pct`, `lifespan_years`/`lifespan`, `bonus_curves`),
## Computes marginal curved gains for `lifespan_years` and `bonus_curves` stats, previews smooth C¹
## soft-knee breakthrough `q_extras` gain (`6.0 pp` soft knee + `>10 pp` Tu Vi & Heart Demon backlash
## mitigation), and flags shared `minor` Effect nodes already held via another Way with no stat line as
## `dao_node_dead_end`. Pure read-only.
static func dao_node_preview(s: GameSession, node_def: Dictionary, prebuilt_sheet: StatSheet = null) -> Dictionary:
	if s == null or s.player == null or s.gd == null or node_def.is_empty():
		return {
			"ok": false,
			"available": false,
			"marginal_gains": [],
			"dead_end": false,
			"cap_warning": false,
			"warning_id": "",
			"text": ""
		}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = prebuilt_sheet if prebuilt_sheet != null else s.sheet()
	var curves: Dictionary = Dictionary(gd.attributes().get("bonus_curves", {}))
	var bt_rules: Dictionary = gd.breakthrough_rules()
	var bt_ceiling: float = float(bt_rules.get("q_extras_ceiling_pp", 10.0))
	var bt_knee_frac: float = float(bt_rules.get("q_extras_soft_knee_frac", CultivationRules.EXTRAS_SOFT_KNEE_FRAC))
	var bt_mit_k: float = float(bt_rules.get("overflow_mitigation_k", CultivationRules.OVERFLOW_MITIGATION_K))
	var bt_pill_rank: int = 0
	if c.realm_index < gd.realms().size() - 1 and s.db != null:
		var nxt_req: Variant = gd.realm(c.realm_index + 1).get("entry_requirement")
		if nxt_req is Dictionary and str((nxt_req as Dictionary).get("item_tag", "")) != "":
			var held_p: Dictionary = best_pill(s, str((nxt_req as Dictionary).get("item_tag", "")))
			if not held_p.is_empty():
				bt_pill_rank = int(held_p.get("quality", 0))
	var bt_eb: Dictionary = CultivationRules.breakthrough_extras_breakdown(
		c, gd, sh, bt_pill_rank, s.db, c.location_id
	)
	var bt_knee_pp: float = float(bt_eb.get("soft_knee_pp", bt_knee_frac * bt_ceiling))
	var mods: Array = Array(node_def.get("mods", []))
	var w_scale: float = DaoWay.way_stat_scale(c, str(node_def.get("way_id", "")))
	var gains: Array = []
	var cap_warning: bool = false
	var bt_note: String = ""
	var bt_soft_knee_note: String = ""
	for raw_m in mods:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var stat: String = str(m.get("stat", ""))
		var val: float = float(m.get("value", 0.0)) * w_scale
		if stat == "" or absf(val) <= 1e-9:
			continue
		var marginal: float = val
		var curved: bool = false
		var above_cap: bool = false
		var extra_g: Dictionary = {}
		if (stat == "lifespan_years" or stat == "lifespan") and val > 0.0:
			curved = true
			var life_pos: float = maxf(0.0, c.lifespan_bonus + sh.positive("lifespan_years"))
			marginal = (
				CultivationRules.lifespan_bonus_curved(gd, c.realm_index, life_pos + val)
				- CultivationRules.lifespan_bonus_curved(gd, c.realm_index, life_pos)
			)
		elif curves.has(stat) and val > 0.0:
			curved = true
			var k_c: float = maxf(1e-6, float(curves[stat]))
			var sig_pos: float = maxf(0.0, sh.positive(stat))
			marginal = k_c * log(1.0 + (sig_pos + val) / k_c) - k_c * log(1.0 + sig_pos / k_c)
		elif stat == "breakthrough_chance" and val > 0.0:
			var cur_raw: float = (
				float(bt_eb.get("raw_extras_pp", 0.0))
				if bool(bt_eb.get("is_pill", false))
				else (sh.tree_breakthrough() + sh.other_breakthrough())
			)
			var new_raw: float = cur_raw + val
			var eff_before: float = CultivationRules.soft_knee_extras_pp(cur_raw, bt_ceiling, bt_knee_frac)
			var eff_after: float = CultivationRules.soft_knee_extras_pp(new_raw, bt_ceiling, bt_knee_frac)
			marginal = maxf(0.0, eff_after - eff_before)
			curved = new_raw > bt_knee_pp + 1e-6
			var ov_before: float = maxf(0.0, cur_raw - bt_ceiling)
			var ov_after: float = maxf(0.0, new_raw - bt_ceiling)
			var mit_before: float = CultivationRules.overflow_backlash_mitigation(ov_before, bt_mit_k)
			var mit_after: float = CultivationRules.overflow_backlash_mitigation(ov_after, bt_mit_k)
			var mit_gain_pct: float = maxf(0.0, (mit_after - mit_before) * 100.0)
			extra_g = {
				"soft_knee_pp": bt_knee_pp,
				"ceiling_pp": bt_ceiling,
				"raw_before_pp": cur_raw,
				"raw_after_pp": new_raw,
				"effective_before_pp": eff_before,
				"effective_after_pp": eff_after,
				"overflow_pp": ov_after,
				"backlash_mitigation_pct": mit_after * 100.0,
				"backlash_mitigation_gain_pct": mit_gain_pct,
			}
			if new_raw > bt_ceiling + 1e-6:
				above_cap = true
				cap_warning = true
				bt_note = (
					"Soft-knee past %.1f pp (%.1f -> %.1f raw pp): +%.2f pp breakthrough chance; +%.1f pp overflow past %.0f pp adds -%.1f%% Tu Vi & Heart Demon backlash mitigation (total -%.1f%%)."
					% [bt_knee_pp, cur_raw, new_raw, marginal, ov_after, bt_ceiling, mit_gain_pct, mit_after * 100.0]
				)
			elif curved:
				bt_soft_knee_note = (
					"Soft-knee past %.1f pp (%.1f -> %.1f raw pp): +%.2f pp marginal breakthrough chance (diminishing, uncapped)."
					% [bt_knee_pp, cur_raw, new_raw, marginal]
				)
		var g_entry: Dictionary = {"stat": stat, "raw": val, "marginal": marginal, "curved": curved, "above_cap": above_cap}
		for ek in extra_g.keys():
			g_entry[ek] = extra_g[ek]
		gains.append(g_entry)

	var dead_end: bool = false
	var source_way_id: String = ""
	var source_way_name: String = ""
	var effs: Array = []
	var single_eff: String = str(node_def.get("effect", ""))
	if single_eff != "":
		effs.append(single_eff)
	for raw_e in Array(node_def.get("effects", [])):
		var es: String = str(raw_e)
		if es != "" and not effs.has(es):
			effs.append(es)
	var tier_s: String = str(node_def.get("effect_tier", node_def.get("tier", "")))
	var node_way_id: String = str(node_def.get("way_id", ""))
	if mods.is_empty() and not effs.is_empty() and (tier_s == "minor" or bool(node_def.get("shared_minor", false))):
		var held_effects: Dictionary = {}
		var owner_by_eff: Dictionary = {}
		for src in [node_def.get("held_effects", null), c.get("dao_effects")]:
			if src is Array:
				for he in src as Array:
					held_effects[str(he)] = true
		if gd.registry != null and gd.registry.has_file(DaoWay.DATA_FILE):
			for e_chk in effs:
				var own_d: Dictionary = DaoWay.shared_minor_owner(c, gd, str(e_chk), node_way_id)
				if not own_d.is_empty():
					held_effects[str(e_chk)] = true
					owner_by_eff[str(e_chk)] = own_d
		var all_dup: bool = true
		for e in effs:
			if not held_effects.has(str(e)):
				all_dup = false
				break
			if source_way_id == "" and owner_by_eff.has(str(e)):
				var od: Dictionary = owner_by_eff[str(e)] as Dictionary
				source_way_id = str(od.get("way_id", ""))
				source_way_name = str(od.get("way_name", source_way_id))
		dead_end = all_dup

	var wid: String = (
		"dao_node_dead_end"
		if dead_end
		else (
			"dao_node_cap"
			if cap_warning
			else ("dao_node_marginal" if gains.any(func(g): return bool(g.curved)) else "")
		)
	)
	var txt: String = ""
	if dead_end:
		txt = (
			("Dead-end node: shared minor Effect already held through %s with no stat gain." % source_way_name)
			if source_way_name != ""
			else "Dead-end node: shared minor Effect already held with no stat gain."
		)
	elif cap_warning:
		txt = bt_note
	elif bt_soft_knee_note != "":
		txt = bt_soft_knee_note
	return {
		"ok": true,
		"available": true,
		"node_id": str(node_def.get("id", "")),
		"marginal_gains": gains,
		"dead_end": dead_end,
		"source_way_id": source_way_id,
		"source_way_name": source_way_name,
		"cap_warning": cap_warning,
		"warning_id": wid,
		"text": txt,
		"extras_breakdown": bt_eb,
	}


static func _pill_refusal(
	reason: String, reason_key: String, text: String, warning_id: String = "", potency_mult: float = 0.0
) -> Dictionary:
	return {
		"ok": false,
		"refused": true,
		"refuse_reason": reason,
		"refuse_reason_key": reason_key,
		"warning_id": warning_id,
		"toxicity_warn": false,
		"toxicity_cut_pct": 0.0,
		"potency_mult": potency_mult,
		"text": text,
	}


## Character Stats (#7, AC-CS-50, AC-GL-19c) pre-use pill preview:
## computes true potency cut from `PillEffects` `toxicity_effect_divisor` & `cleanse_potency_floor = 0.25`
## (honoring `dan_doc_no_penalty`, never raw `int(c.dan_doc)`), and distinguishes talent-pill refusal
## `"Base talent already at 100"` vs. `"Max uses spent this life"`. Strictly read-only.
static func pill_preview(s: GameSession, item_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return _pill_refusal("missing_pill", "pill.refuse.missing", "Pill not found.")
	var c: Character = s.player
	var gd: GameData = s.gd
	var item: Dictionary = s.db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "pill":
		return _pill_refusal("missing_pill", "pill.refuse.missing", "Pill not found.")
	var recipe: Dictionary = gd.recipe(str(item.get("template", "")))
	if recipe.is_empty():
		return _pill_refusal("missing_pill", "pill.refuse.missing", "Pill not found.")
	var fx: Dictionary = Dictionary(recipe.get("effect", {}))
	var fx_type: String = str(fx.get("type", ""))
	if fx_type == "breakthrough":
		return _pill_refusal(
			"breakthrough_pill",
			"pill.refuse.breakthrough",
			"Breakthrough pills are used by the breakthrough action.",
			"",
			1.0
		)
	if fx_type == "respec":
		return _pill_refusal(
			"respec_pill",
			"pill.refuse.respec",
			"Respec pills are used when respeccing Đạo Đồ or Way nodes.",
			"",
			1.0
		)
	var max_uses: int = int(fx.get("max_uses", 0))
	var used_n: int = int(c.pill_uses.get(str(item.template), 0))
	if max_uses > 0 and used_n >= max_uses:
		return _pill_refusal(
			"max_uses_spent",
			"pill.refuse.max_uses",
			"Max uses spent this life (%d/%d)." % [used_n, max_uses],
			"talent_pill_refused"
		)
	if fx_type == "stat" and c.base_stat(str(fx.get("stat", ""))) >= 100:
		return _pill_refusal(
			"base_talent_at_cap", "pill.refuse.talent_cap", "Base talent already at 100.", "talent_pill_refused"
		)
	if fx_type == "purity" and c.linh_can.all_at_max():
		return _pill_refusal("roots_at_max", "pill.refuse.roots_max", "Every root is already at full purity.")
	var sh: StatSheet = s.sheet()
	var cfg_p: Dictionary = gd.session().pill
	var mult: float = 1.0 + float(item.get("quality", 0)) * float(cfg_p.get("quality_effect_step", 0.25))
	var tox_cut_pct: float = 0.0
	var tox_warn: bool = false
	if c.dan_doc > 0.0 and not sh.has_flag("dan_doc_no_penalty"):
		var floor_c: float = (
			float(gd.attributes().derived.get("cleanse_potency_floor", 0.25))
			if fx_type in ["dan_doc", "tam_ma"]
			else 0.0
		)
		var tox_mult: float = maxf(
			1.0 - c.dan_doc / maxf(1.0, float(cfg_p.get("toxicity_effect_divisor", 100.0))), floor_c
		)
		mult *= tox_mult
		tox_cut_pct = clampf((1.0 - tox_mult) * 100.0, 0.0, 100.0)
		tox_warn = tox_cut_pct > 1e-6
	mult *= sh.mult("pill_effect_pct")
	var realm_scale: String = str(fx.get("realm_scale", ""))
	if realm_scale != "" and gd.realm_index(realm_scale) < c.realm_index:
		mult *= float(cfg_p.get("realm_scale_penalty", 0.1))
	return {
		"ok": true,
		"refused": false,
		"refuse_reason": "",
		"refuse_reason_key": "",
		"warning_id": "pill_toxicity_cut" if tox_warn else "",
		"toxicity_warn": tox_warn,
		"toxicity_cut_pct": tox_cut_pct,
		"potency_mult": mult,
		"text":
		(
			("Đan độc cuts potency by %.0f%% (effective x%.2f)." % [tox_cut_pct, mult])
			if tox_warn
			else ("Effective potency x%.2f." % mult)
		),
	}


## Sects & Missions (#26, AC-GL-20c): join, promotion, seasonal duty reminder, and hostile / embargo threats.
static func _sect_goals(s: GameSession, c: Character) -> Array:
	var out: Array = []
	if s == null or c == null or s.sect_members == null or s.db == null:
		return out
	if c.sect_id == "":
		var here: Dictionary = s.db.get_record(
			"sects", str(s.db.get_record("places", c.location_id).get("sect_id", ""))
		)
		if not here.is_empty() and bool(s.sect_members.can_join(c, here).ok):
			var join_r: String = s.sect_members.rank_name(str(s.gd.session().sect.join_rank))
			(
				out
				. append(
					_g(
						"sect_join",
						"tip",
						"%s has its seat here and would take you as an %s." % [here.name, join_r],
						"join",
						"Join %s" % here.name,
						"opportunity",
						true,
						{
							"params": {"sect_id": str(here.id), "sect_name": str(here.name), "rank": join_r},
							"target_subject": str(here.id),
						}
					)
				)
			)
	else:
		var need: Dictionary = s.sect_members.promotion_needs(c)
		if (need.missing as Array).is_empty():
			var next_r: String = s.sect_members.rank_name(str(need.rank))
			(
				out
				. append(
					_g(
						"sect_promote",
						"goal",
						"You may be promoted to %s (%d contribution)." % [next_r, int(need.gate.contribution)],
						"promote",
						"Seek promotion",
						"opportunity",
						true,
						{
							"params":
							{"sect_id": c.sect_id, "rank": next_r, "contribution": int(need.gate.contribution)},
							"target_subject": c.sect_id,
						}
					)
				)
			)
		var my_sect: Dictionary = s.db.get_record("sects", c.sect_id)
		if not my_sect.is_empty() and str(my_sect.get("hq_place_id", "")) == c.location_id:
			var sname: String = str(my_sect.get("name", c.sect_id))
			(
				out
				. append(
					_g(
						"sect_duty",
						"tip",
						"Sect duty available at %s: earn contribution and stipend standing." % sname,
						"mission",
						"Perform sect duty",
						"opportunity",
						true,
						{
							"params": {"sect_id": c.sect_id, "sect_name": sname},
							"target_subject": c.sect_id,
						}
					)
				)
			)
	# Hostile standing (<= -30) or Embargo / War threat affecting current market or abode province.
	var warned_sects: Dictionary = {}
	var hostile_th: float = float(s.sect_members.config().get("hostile_threshold", -30.0))
	for raw_st in s.db.all(SectMembers.TABLE):
		if not (raw_st is Dictionary):
			continue
		var st_rec: Dictionary = raw_st as Dictionary
		if str(st_rec.get("person", "")) != c.id:
			continue
		var sv: float = float(st_rec.get("standing", 0.0))
		var sid: String = str(st_rec.get("sect", ""))
		if sv <= hostile_th + 1e-9 and sid != "" and not warned_sects.has(sid):
			var sname: String = str(s.db.get_record("sects", sid).get("name", sid))
			warned_sects[sid] = true
			(
				out
				. append(
					_g(
						"sect_threat:" + sid,
						"warn",
						"%s is hostile toward you (standing %.0f)." % [sname, sv],
						"",
						"",
						"warning",
						true,
						{
							"body_key": "alert.sect_threat.hostile_body",
							"params": {"sect_id": sid, "sect_name": sname, "standing": sv, "reason": "hostile"},
						}
					)
				)
			)
	if s.market != null:
		for check_pid in [c.location_id, c.home_id]:
			if (
				check_pid != ""
				and str(s.market.market_access_check(check_pid, c.sect_id).get("reason", "")) == "market_embargoed"
			):
				var pl: Dictionary = s.db.get_record("places", check_pid)
				var holder_sid: String = str(pl.get("sect_id", pl.get("holder", "")))
				if holder_sid == "":
					holder_sid = check_pid
				if not warned_sects.has(holder_sid):
					warned_sects[holder_sid] = true
					var sname: String = str(
						s.db.get_record("sects", holder_sid).get("name", str(pl.get("name", holder_sid)))
					)
					(
						out
						. append(
							_g(
								"sect_threat:" + holder_sid,
								"warn",
								"%s has embargoed outsiders at %s." % [sname, str(pl.get("name", check_pid))],
								"",
								"",
								"warning",
								true,
								{
									"body_key": "alert.sect_threat.embargo_body",
									"params":
									{
										"sect_id": holder_sid,
										"sect_name": sname,
										"place_id": check_pid,
										"reason": "embargo"
									},
								}
							)
						)
					)
	return out


## Active Template Quests (#31): current stage objective/destination, with travel-aware tight-deadline
## warning (`QuestRules.estimate_remaining_seasons`) and planned multi-year seclusion conflict flag
## (`escalate_seasons = rem_esc`).
static func _quest_goals(s: GameSession, c: Character, rem_esc: int = 2) -> Array:
	var out: Array = []
	if s == null or c == null or s.quests == null or s.db == null or s.gd == null:
		return out
	var now_s: int = s.season_index()
	var sh: StatSheet = s.sheet()
	var spy: int = maxi(1, int(s.gd.cultivation_rules().seasons_per_year))
	var planned_cd_y: int = maxi(1, int(s.gd.file("session_advisor").get("menu", {}).get("closed_door_years", 5)))
	var planned_cd_s: int = planned_cd_y * spy
	if not s._multi_run.is_empty() and str(s._multi_run.get("kind", "")) == "closed_door":
		planned_cd_s = maxi(
			1, int(s._multi_run.get("planned_seasons", planned_cd_s)) - int(s._multi_run.get("elapsed_seasons", 0))
		)
	var travel_fn := func(from_pid: String, to_pid: String) -> Dictionary:
		if from_pid == to_pid:
			return {"ok": true, "seasons": 0.0}
		var to_p: Dictionary = s.db.peek_record("places", to_pid)
		if to_p.is_empty() or not _place_known_and_open(s, to_p):
			return {"ok": false, "code": "destination_unavailable"}
		var leg_used: float = s.season_time_used if from_pid == c.location_id else 0.0
		var qr_res: Dictionary = _QuestRules.estimate_travel_seasons_to(
			from_pid, to_pid, s.gd, s.db, s.knowledge, leg_used, now_s, c, sh
		)
		if bool(qr_res.get("reachable", false)):
			return {"ok": true, "seasons": float(qr_res.get("total_time", float(qr_res.get("seasons", 0))))}
		return {"ok": false, "code": str(qr_res.get("reason", "unreachable"))}
	for q in s.quests.active_quests(c.id):
		var qid: String = str(q.get("id", ""))
		var qname: String = str(q.get("name", qid))
		var plan_q: Dictionary = Dictionary(q.get("plan", q))
		var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
		if stages.is_empty():
			continue
		var st_idx: int = clampi(int(q.get("stage", 1)) - 1, 0, stages.size() - 1)
		var cur_st: Dictionary = Dictionary(stages[st_idx])
		var kind: String = str(cur_st.get("kind", ""))
		var has_dl: bool = q.has("deadline_season")
		var seasons_left: int = maxi(0, int(q.get("deadline_season", now_s)) - now_s)
		var est_q: Dictionary = _QuestRules.estimate_remaining_seasons(s.db, c, q, travel_fn, s.gd, {}, now_s)
		var rem_s: int = int(est_q.get("total_seasons", 0))
		var stage_s: int = int(est_q.get("stage_seasons", 0))
		var travel_s: float = float(est_q.get("travel_seasons", 0.0))
		var travel_s_ceil: int = int(est_q.get("travel_seasons_ceil", 0))
		var reachable: bool = bool(est_q.get("reachable", true))
		var slack_s: int = int(est_q.get("slack_seasons", seasons_left - rem_s))
		var tight: bool = (not reachable) or (not bool(est_q.get("can_meet_deadline", true))) or (rem_s > seasons_left)
		var seclusion_threatened: bool = has_dl and (seasons_left <= planned_cd_s or slack_s < planned_cd_s)
		var max_safe_seclusion_s: int = maxi(0, slack_s)
		var place_id: String = str(cur_st.get("place_id", ""))
		var place_name: String = str(s.db.peek_record("places", place_id).get("name", "")) if place_id != "" else ""
		var travel_note: String = (
			(" — includes ~%d season(s) travel" % travel_s_ceil) if travel_s_ceil > 0 else ""
		)
		var secl_note: String = (
			(" — %dy seclusion would miss deadline" % maxi(1, int(ceil(float(planned_cd_s) / float(spy)))))
			if (seclusion_threatened and not tight)
			else ""
		)
		var text: String = (
			"%sQuest '%s' (stage %d/%d, %s): %s%s (%d season(s) left%s%s)."
			% [
				"Tight deadline! " if tight else "",
				qname,
				int(q.get("stage", 1)),
				stages.size(),
				kind,
				str(cur_st.get("description", kind)),
				(" at %s" % place_name) if place_name != "" else "",
				seasons_left,
				travel_note,
				secl_note,
			]
		)
		var cmd: String = ""
		var action_lbl: String = ""
		if place_id != "" and place_id != c.location_id:
			var hop: String = next_hop(s, c.location_id, place_id)
			if hop != "":
				cmd = "go %s" % hop
				action_lbl = "Travel toward %s for '%s'" % [place_name, qname]
		(
			out
			. append(
				_g(
					"quest_" + qid,
					"warn" if tight else "goal",
					text,
					cmd,
					action_lbl,
					"warning" if tight else "opportunity",
					true,
					{
						"title_key": "alert.quest.tight_title" if tight else "alert.quest.title",
						"body_key": "alert.quest.body",
						"params":
						{
							"quest_id": qid,
							"name": qname,
							"stage": int(q.get("stage", 1)),
							"stages": stages.size(),
							"seasons_left": seasons_left,
							"remaining_seasons": rem_s,
							"stage_seasons": stage_s,
							"travel_seasons": travel_s,
							"travel_seasons_ceil": travel_s_ceil,
							"slack_seasons": slack_s,
							"reachable": reachable,
							"inaccessible_stops": Array(est_q.get("inaccessible_stops", [])),
							"tight": tight,
							"seclusion_threatened": seclusion_threatened,
							"max_safe_seclusion_seasons": max_safe_seclusion_s,
							"planned_seclusion_seasons": planned_cd_s,
						},
						"target_subject": qid,
						"escalate_seasons": rem_esc if tight else 0,
					}
				)
			)
		)
	return out


## Warnings from the ladder and techniques: a full bar wasting tu vi, a main method past its
## tier, a next-tier method to buy, and the brews still possible.
static func _ladder_warnings(s: GameSession, c: Character, gd: GameData, _sh: StatSheet) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null:
		return out
	var main: Dictionary = CongPhap.main_entry(c)
	if main.is_empty():
		out.append(
			_g(
				"technique",
				"warn",
				"No main method in the slot: you cultivate crudely. Use 'tech' and 'slot main <row>'.",
				"tech",
				"Check your techniques"
			)
		)
	else:
		var max_realm: int = gd.realm_index(str(CongPhap.tier_of(gd, main.def).max_realm))
		if c.realm_index > max_realm:
			out.append(
				_g(
					"technique",
					"warn",
					"%s stops at %s: speed x0.25 until you change method." % [main.def.name, gd.realm(max_realm).name],
					"tech",
					"Check your techniques"
				)
			)
		elif c.realm_index == max_realm and CultivationRules.at_great_perfection(c, gd):
			out.append(
				_g(
					"technique",
					"tip",
					(
						"%s reaches no further than this realm; find the next tier before you break through."
						% main.def.name
					),
					""
				)
			)
	if CultivationRules.at_great_perfection(c, gd):
		var plan: Dictionary = brew_plan(s)
		out.append(
			_g(
				"brews",
				"tip",
				(
					"%d brew(s) possible this realm; chance of brewing no pill %.0f%%."
					% [int(plan.b), pow(1.0 - float(plan.p_brew), float(plan.b)) * 100.0]
				),
				""
			)
		)
	return out


## Cultivation progress: {rate, seasons_to_stage, bottleneck, requirement}. seasons_to_stage
## is -1 at a bình cảnh or when the rate is zero. Returns safe neutral defaults when no player is bound.
static func progress(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"rate": 0.0, "seasons_to_stage": -1, "bottleneck": false, "requirement": 0.0}
	var c: Character = s.player
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var rate: float = (
		CultivationRules
		. rate_per_season(
			c,
			s.gd,
			s.db,
			s.sheet(),
			LandQi.effective_base_density(place),
			false,
			place.get("qi", {}),
			c.location_id,
			LandQi.divine_mult(place)
		)
		. total
	)
	var req: float = CultivationRules.level_requirement(c, s.gd)
	var bottleneck: bool = CultivationRules.at_bottleneck(c, s.gd)
	var seasons: int = int(ceil(maxf(req - c.tu_vi, 0.0) / rate)) if (not bottleneck and rate > 0.0) else -1
	return {"rate": rate, "seasons_to_stage": seasons, "bottleneck": bottleneck, "requirement": req}


## Unified pure read-only Breakthrough Attempt Quote (`T1-07`, `Codex P1-04`, `P1-06`, ADR-0006):
## single source of truth shared by Advisor, CharacterWindow, TribulationScreen, and Focus Previews.
## Accepts `opts := {pill_id, use_talisman, burn_life, force_bare, protector_id}` and computes:
## - Selected pill + toggled `use_talisman` (honoring explicit `false` and session override; never hardcoded `true`)
## - Affordable `Tĩnh Thất` Great Project location bonus & fee (passing read-only `s.db`)
## - Co-located `su_do`/`dao_lu` *Hộ Pháp* backlash mitigation (`Ties.breakthrough_protector_bonus`, 0% odds drift)
## - Effective success chance after all modifiers + C^1 soft-knee overflow mitigation
## - Projected post-failure `tam_ma`, `tu_vi` loss, vitality, conditional Qi deviation AFTER failure, and `failure_is_lethal`
## - Cap #23 (*Thiêu Thọ Phá Cảnh*) `burn_life_available`, `burn_life_age_cost`, `lifespan_remaining_after`,
##   `retry_chance`, and `combined_chance`. Strictly read-only (0 DB writes, 0 RNG draws).
## Pure helper computing the projected post-failure breakthrough state on a detached clone of [param c]
## (Codex P1-04 + Opus P3-4). Shared between [method breakthrough_attempt_quote] and execution (Lane R4) so
## protector timing, projected tâm ma, backlash lethality, and Cap #23 `burn_life` retry state match 100%.
## Never mutates [param c] or [param db].
static func project_breakthrough_failure_state(
	c: Character, gd: GameData, db: WorldDB, opts: Dictionary = {}
) -> Dictionary:
	var empty := {
		"sim_character": null,
		"protector": {
			"active": false,
			"protector_id": "",
			"protector_name": "",
			"bond_kind": "",
			"tu_vi_loss": 0.0,
			"tam_ma_gain": 0.0,
			"tu_vi_saved": 0.0,
			"tam_ma_saved": 0.0,
			"breakthrough_chance_delta": 0.0,
		},
		"raw_tu_vi_loss": 0.0,
		"raw_tam_ma_input": 0.0,
		"tu_vi_loss": 0.0,
		"tam_ma_input": 0.0,
		"tam_ma_gained": 0.0,
		"tu_vi_saved": 0.0,
		"tam_ma_saved": 0.0,
		"projected_tu_vi": 0.0,
		"projected_tam_ma": 0.0,
		"projected_vitality": 0.0,
		"vitality_floor": 0.2,
		"backlash_after_fail": null,
		"backlash_after_fail_total": 0.0,
		"backlash_death_threshold": 90.0,
		"lethal_chance_given_fail": 0.0,
		"failure_is_lethal": false,
	}
	if c == null or gd == null:
		return empty
	var sh_v: Variant = opts.get("sheet", null)
	var sh: StatSheet = sh_v as StatSheet if sh_v is StatSheet else StatSheet.build(c, gd, db, opts.get("tree", null))
	var place_id: String = str(opts.get("place_id", c.location_id))
	var is_pill: bool = bool(opts.get("is_pill", true))
	var rank: int = int(opts.get("pill_rank", 0))
	var bt_db: WorldDB = opts.get("bt_db", db) as WorldDB if opts.has("bt_db") else db
	var rules: Dictionary = gd.breakthrough_rules()

	var ov_mit: float = 0.0
	if opts.has("backlash_mitigation_frac"):
		ov_mit = float(opts.get("backlash_mitigation_frac", 0.0)) if is_pill else 0.0
	elif is_pill:
		var ov_pp: float = float(opts.get("overflow_pp", -1.0))
		if ov_pp >= 0.0:
			var mit_k: float = float(rules.get("overflow_mitigation_k", CultivationRules.OVERFLOW_MITIGATION_K))
			ov_mit = CultivationRules.overflow_backlash_mitigation(ov_pp, mit_k)
		else:
			var eb_f: Dictionary = CultivationRules.breakthrough_extras_breakdown(
				c, gd, sh, maxi(0, rank), bt_db, place_id
			)
			ov_mit = float(eb_f.get("backlash_mitigation_frac", 0.0))
	var ov_mult: float = 1.0 - ov_mit

	var gp_bl_mult: float = 1.0
	if opts.has("gp_backlash_mult"):
		gp_bl_mult = float(opts.get("gp_backlash_mult", 1.0))
	elif bt_db != null and bt_db.count(GreatProjects.TABLE) > 0:
		var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, bt_db, c, place_id)
		if bool(gp_bt.get("active", false)):
			gp_bl_mult = float(gp_bt.get("backlash_mult", 1.0))

	var safe: bool = sh.has_flag("safe_failure")
	var raw_tv_loss: float = 0.0 if safe else c.tu_vi * float(rules.failure_tu_vi_loss_pct) * ov_mult
	var safe_mult: float = (
		maxf(0.0, float(ProgressionEdges.config(gd).get("player", {}).get("safe_failure_tam_ma_mult", 0.5)))
		if safe
		else 1.0
	)
	var raw_tm_input: float = float(rules.failure_tam_ma_gain) * safe_mult * gp_bl_mult * ov_mult
	var prot_id_opt: String = str(opts.get("protector_id", "")).strip_edges()
	var apply_prot: bool = bool(opts.get("apply_protector", true))
	var mit_res: Dictionary = (
		Ties.apply_protector_backlash_mitigation(db, c, raw_tv_loss, raw_tm_input, prot_id_opt)
		if (apply_prot and db != null)
		else {
			"active": false,
			"protector_id": "",
			"protector_name": "",
			"bond_kind": "",
			"tu_vi_loss": raw_tv_loss,
			"tam_ma_gain": raw_tm_input,
			"tu_vi_saved": 0.0,
			"tam_ma_saved": 0.0,
			"breakthrough_chance_delta": 0.0,
		}
	)
	var proj_tv_loss: float = float(mit_res.get("tu_vi_loss", raw_tv_loss))
	var mit_tm_input: float = float(mit_res.get("tam_ma_gain", raw_tm_input))

	var sim_c: Character = Character.from_dict(c.to_dict())
	sim_c.is_player = c.is_player
	sim_c.tu_vi = maxf(0.0, sim_c.tu_vi - proj_tv_loss)
	var proj_tm_gained: float = CharacterRules.add_tam_ma(sim_c, gd, sh, mit_tm_input)
	var floor_v: float = float(rules.vitality_floor)
	sim_c.vitality = maxf(sim_c.vitality - float(rules.failure_khi_huyet_loss_frac), floor_v)
	if is_pill:
		var first_q: float = (
			float(opts.get("first_chance", 0.0))
			if opts.has("first_chance")
			else CultivationRules.breakthrough_chance(
				c, gd, sh, rank, bool(opts.get("talisman", false)), bt_db, place_id
			).total
		)
		sim_c.attempt_log.append(first_q)
		sim_c.failed_pills += 1
	else:
		sim_c.bare_attempts += 1

	var bl_after: Breakdown = CultivationRules.backlash_chance(sim_c, gd, sh, bt_db, place_id)
	var death_thresh: float = float(rules.backlash_death_tam_ma_threshold)
	var lethal_given_fail: float = (
		clampf(bl_after.total, 0.0, 100.0) / 100.0
		if sim_c.tam_ma >= death_thresh - 1e-9
		else 0.0
	)
	var failure_is_lethal: bool = lethal_given_fail > 0.0
	return {
		"sim_character": sim_c,
		"protector": mit_res,
		"raw_tu_vi_loss": raw_tv_loss,
		"raw_tam_ma_input": raw_tm_input,
		"tu_vi_loss": proj_tv_loss,
		"tam_ma_input": mit_tm_input,
		"tam_ma_gained": proj_tm_gained,
		"tu_vi_saved": float(mit_res.get("tu_vi_saved", 0.0)),
		"tam_ma_saved": float(mit_res.get("tam_ma_saved", 0.0)),
		"projected_tu_vi": sim_c.tu_vi,
		"projected_tam_ma": sim_c.tam_ma,
		"projected_vitality": sim_c.vitality,
		"vitality_floor": floor_v,
		"backlash_after_fail": bl_after,
		"backlash_after_fail_total": bl_after.total,
		"backlash_death_threshold": death_thresh,
		"lethal_chance_given_fail": lethal_given_fail,
		"failure_is_lethal": failure_is_lethal,
	}


static func breakthrough_attempt_quote(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var c: Character = s.player if s != null else null
	if s == null or c == null or s.gd == null or c.realm_index >= s.gd.realms().size() - 1:
		return {
			"ok": false,
			"at_bottleneck": false,
			"is_pill": false,
			"is_bare": false,
			"chance": 0.0,
			"pill": {},
			"pill_id": "",
			"used": [],
			"breakdown": null,
			"breakdown_dict": {},
			"condition": {"met": false, "text": ""},
			"use_talisman": false,
			"talisman_available": false,
			"talisman_applied": false,
			"talisman_tau": 0.0,
			"gp_pavilion_active": false,
			"gp_pavilion_available": false,
			"gp_pavilion_affordable": false,
			"gp_pavilion_label": "",
			"gp_fee": 0,
			"gp_backlash_mult": 1.0,
			"protector": {
				"active": false,
				"protector_id": "",
				"protector_name": "",
				"bond_kind": "",
				"tu_vi_loss_mult": 1.0,
				"tam_ma_gain_mult": 1.0,
				"breakthrough_chance_delta": 0.0,
			},
			"overflow_pp": 0.0,
			"soft_knee_pp": 0.0,
			"raw_extras_pp": 0.0,
			"effective_extras_pp": 0.0,
			"backlash_mitigation_frac": 0.0,
			"backlash_pre_fail": 0.0,
			"backlash_after_fail": 0.0,
			"backlash_after_fail_breakdown": {},
			"projected_fail_tam_ma": 0.0,
			"projected_fail_tam_ma_gain": 0.0,
			"projected_fail_tu_vi_loss": 0.0,
			"projected_fail_tu_vi": 0.0,
			"projected_fail_vitality": 0.0,
			"backlash_death_threshold": 90.0,
			"failure_is_lethal": false,
			"lethal_chance": 0.0,
			"burn_life": false,
			"burn_life_available": false,
			"burn_life_age_cost": 0.0,
			"age_cost_years": 0.0,
			"lifespan_remaining_before": 0.0,
			"lifespan_remaining_after": 0.0,
			"retry_chance": 0.0,
			"burn_life_combined_chance": 0.0,
			"combined_chance": 0.0,
			"cap22_active": false,
			"cap22_bonus": 0.0,
		}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var next_realm: Dictionary = gd.realm(c.realm_index + 1)
	var item_tag: String = str(Dictionary(next_realm.get("entry_requirement", {})).get("item_tag", ""))
	var force_bare: bool = bool(opts.get("force_bare", false))
	var req_pill_id: String = str(opts.get("pill_id", "")).strip_edges()
	var pill: Dictionary = {}
	if not force_bare:
		if req_pill_id != "" and db != null:
			var cand_p: Dictionary = db.peek_record("items", req_pill_id)
			if (
				not cand_p.is_empty()
				and str(cand_p.get("owner_id", "")) == c.id
				and str(cand_p.get("kind", "")) == "pill"
				and int(cand_p.get("qty", 1)) > 0
				and not bool(cand_p.get("reserved", false))
				and not bool(cand_p.get("consigned", false))
				and cand_p.get("destroyed_year", null) == null
			):
				var rec_p: Dictionary = gd.recipe(str(cand_p.get("template", "")))
				var eff_p: Dictionary = Dictionary(rec_p.get("effect", {}))
				if item_tag == "" or str(eff_p.get("tag", "")) == item_tag or str(cand_p.get("template", "")) == item_tag:
					pill = cand_p.duplicate(true)
		if pill.is_empty() and req_pill_id == "":
			pill = best_pill(s, item_tag).duplicate(true)

	var sh: StatSheet = s.sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(c, gd, s.local_density(sh))
	var is_pill: bool = (not force_bare) and (not pill.is_empty()) and bool(cond.get("met", false))
	var rank: int = int(pill.get("quality", 0)) if is_pill else -1
	var tal_avail: bool = s.talisman_available()
	var want_talisman: bool = (
		bool(opts.get("use_talisman", false))
		if opts.has("use_talisman")
		else (true if s._breakthrough_pha_canh_override == null else bool(s._breakthrough_pha_canh_override))
	)
	var talisman: bool = is_pill and want_talisman and tal_avail

	# Affordable Tĩnh Thất Great Project location bonus & fee (read-only s.db pass).
	var gp_bt: Dictionary = (
		GreatProjects.breakthrough_pavilion_bonus(gd, db, c, c.location_id)
		if db != null
		else {"active": false, "fee": 0, "backlash_mult": 1.0, "label": ""}
	)
	var gp_available: bool = bool(gp_bt.get("active", false))
	var gp_fee: int = int(gp_bt.get("fee", 0)) if gp_available else 0
	var gp_affordable: bool = gp_available and (gp_fee <= 0 or c.linh_thach >= gp_fee)
	var use_gp_bt: bool = gp_affordable
	var bt_db: WorldDB = db if use_gp_bt else null
	var gp_backlash_mult: float = float(gp_bt.get("backlash_mult", 1.0)) if use_gp_bt else 1.0

	var b: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, rank, talisman, bt_db, c.location_id)
	var eb: Dictionary = (
		CultivationRules.breakthrough_extras_breakdown(c, gd, sh, rank, bt_db, c.location_id)
		if is_pill
		else {
			"raw_extras_pp": 0.0,
			"soft_knee_pp": 0.0,
			"effective_extras_pp": 0.0,
			"overflow_pp": 0.0,
			"backlash_mitigation_frac": 0.0,
		}
	)
	var odds: float = b.total
	var step_used: bool = c.cap_used.has("22") or c.cap_used.has("23")
	var life_left: float = maxf(0.0, CultivationRules.lifespan(c, gd, sh).total - c.age)
	var gate_f: float = CultivationRules.gate_factor(c, gd)
	var tau: float = CultivationRules.talisman_value(gd) * gate_f if talisman else 0.0
	var held: int = int(pill.get("qty", 0)) if is_pill else 0
	var cap22_active: bool = false
	var cap22_bonus: float = 0.0
	if is_pill and c.has_capability(22) and not step_used and life_left < float(gd.capability(22).params.years_left):
		var lifted: float = (
			CultivationRules.q_desperate(gd, odds - tau, tau, CultivationRules.guard_success(c, gd, held, odds - tau))
			+ tau
		)
		cap22_bonus = maxf(0.0, lifted - odds)
		odds = lifted
		cap22_active = true

	# Co-located su_do / dao_lu Hộ Pháp protector backlash mitigation (strictly 0% breakthrough_chance_delta).
	var prot_id_opt: String = str(opts.get("protector_id", "")).strip_edges()
	var prot_info: Dictionary = (
		Ties.breakthrough_protector_bonus(db, c, prot_id_opt)
		if db != null
		else {
			"active": false,
			"protector_id": "",
			"protector_name": "",
			"bond_kind": "",
			"tu_vi_loss_mult": 1.0,
			"tam_ma_gain_mult": 1.0,
			"breakthrough_chance_delta": 0.0,
		}
	)

	# Projected post-failure consequences & conditional Qi deviation via unified helper (Codex P1-04 + Opus P3-4).
	var ov_mit: float = float(eb.get("backlash_mitigation_frac", 0.0)) if is_pill else 0.0
	var proj: Dictionary = project_breakthrough_failure_state(
		c,
		gd,
		db,
		{
			"sheet": sh,
			"tree": s.tree,
			"is_pill": is_pill,
			"pill_rank": rank,
			"first_chance": odds,
			"talisman": talisman,
			"backlash_mitigation_frac": ov_mit,
			"gp_backlash_mult": gp_backlash_mult,
			"bt_db": bt_db,
			"place_id": c.location_id,
			"protector_id": prot_id_opt,
			"apply_protector": true,
		}
	)
	var sim_c: Character = proj.get("sim_character") as Character
	var proj_tv_loss: float = float(proj.get("tu_vi_loss", 0.0))
	var proj_tm_gained: float = float(proj.get("tam_ma_gained", 0.0))
	var bl_pre: Breakdown = CultivationRules.backlash_chance(c, gd, sh, bt_db, c.location_id)
	var bl_after: Breakdown = proj.get("backlash_after_fail") as Breakdown
	var death_thresh: float = float(proj.get("backlash_death_threshold", 90.0))
	var lethal_given_fail: float = float(proj.get("lethal_chance_given_fail", 0.0))
	var failure_is_lethal: bool = bool(proj.get("failure_is_lethal", false))
	var lethal_chance: float = (1.0 - odds) * lethal_given_fail

	# Cap #23 (Thiêu Thọ Phá Cảnh): compute retry probability on projected post-failure + post-age-burn state,
	# and never credit lethal failures with a retry (Codex P1-04 + Opus P3-4).
	var want_burn: bool = bool(opts.get("burn_life", false))
	var burn_age_cost: float = 0.0
	var burn_avail: bool = false
	var retry_chance: float = 0.0
	var burn_combined_chance: float = odds
	var life_after_burn: float = life_left
	if is_pill and c.has_capability(23) and not step_used and not cap22_active:
		burn_age_cost = CultivationRules.burn_cost(c, gd)
		life_after_burn = maxf(0.0, life_left - burn_age_cost)
		if life_left > burn_age_cost:
			burn_avail = true
			var retry_c: Character = Character.from_dict(sim_c.to_dict()) if sim_c != null else Character.from_dict(c.to_dict())
			retry_c.is_player = c.is_player
			retry_c.age += burn_age_cost
			var retry_sh: StatSheet = StatSheet.build(retry_c, gd, db, s.tree)
			if not retry_c.aged_old and retry_c.age >= 0.92 * maxf(1.0, CultivationRules.lifespan(retry_c, gd, retry_sh).total):
				retry_c.aged_old = true
				retry_sh = StatSheet.build(retry_c, gd, db, s.tree)
			var q_no_tal: float = (
				CultivationRules.breakthrough_chance(retry_c, gd, retry_sh, rank, false, bt_db, c.location_id).total
			)
			retry_chance = CultivationRules.q_retry(
				gd,
				q_no_tal,
				CultivationRules.failure_insight(gd, retry_c.failed_pills),
				CultivationRules.guard_success(retry_c, gd, maxi(held - 1, 0), q_no_tal),
				CultivationRules.gate_factor(retry_c, gd)
			)
			burn_combined_chance = clampf(
				odds + maxf(0.0, (1.0 - odds) * (1.0 - lethal_given_fail)) * retry_chance,
				0.0,
				1.0
			)
	var eff_combined: float = burn_combined_chance if (want_burn and burn_avail) else odds

	return {
		"ok": true,
		"at_bottleneck": CultivationRules.at_bottleneck(c, gd),
		"is_pill": is_pill,
		"is_bare": not is_pill,
		"chance": odds,
		"pill": pill,
		"pill_id": str(pill.get("id", "")),
		"used": ["Phá Cảnh Phù"] if talisman else [],
		"breakdown": b,
		"breakdown_dict": b.to_dict(),
		"condition": cond.duplicate(true),
		"use_talisman": want_talisman,
		"talisman_available": tal_avail,
		"talisman_applied": talisman,
		"talisman_tau": tau,
		"gp_pavilion_active": use_gp_bt,
		"gp_pavilion_available": gp_available,
		"gp_pavilion_affordable": gp_affordable,
		"gp_pavilion_label": str(gp_bt.get("label", "")) if gp_available else "",
		"gp_fee": gp_fee if use_gp_bt else 0,
		"gp_backlash_mult": gp_backlash_mult,
		"protector": prot_info.duplicate(true),
		"overflow_pp": float(eb.get("overflow_pp", 0.0)),
		"soft_knee_pp": float(eb.get("soft_knee_pp", 0.0)),
		"raw_extras_pp": float(eb.get("raw_extras_pp", 0.0)),
		"effective_extras_pp": float(eb.get("effective_extras_pp", 0.0)),
		"backlash_mitigation_frac": ov_mit,
		"backlash_pre_fail": bl_pre.total,
		"backlash_after_fail": bl_after.total,
		"backlash_after_fail_breakdown": bl_after.to_dict(),
		"projected_fail_tam_ma": sim_c.tam_ma,
		"projected_fail_tam_ma_gain": proj_tm_gained,
		"projected_fail_tu_vi_loss": proj_tv_loss,
		"projected_fail_tu_vi": sim_c.tu_vi,
		"projected_fail_vitality": sim_c.vitality,
		"backlash_death_threshold": death_thresh,
		"failure_is_lethal": failure_is_lethal,
		"lethal_chance": lethal_chance,
		"burn_life": want_burn,
		"burn_life_available": burn_avail,
		"burn_life_age_cost": burn_age_cost,
		"age_cost_years": burn_age_cost if (want_burn or burn_avail) else 0.0,
		"lifespan_remaining_before": life_left,
		"lifespan_remaining_after": life_after_burn,
		"retry_chance": retry_chance,
		"burn_life_combined_chance": burn_combined_chance,
		"combined_chance": eff_combined,
		"cap22_active": cap22_active,
		"cap22_bonus": cap22_bonus,
	}


## Breakthrough odds now (best pill held, optional `{pill_id, use_talisman, burn_life}` opts for Progression Edges #11,
## Cap #22 desperate lift, and Cap #23 lifespan-burn retry preview; AC-GL-19a). Delegates to unified
## [method breakthrough_attempt_quote] for 0% drift across Advisor, CharacterWindow, and TribulationScreen.
## Strictly read-only.
static func breakthrough_odds(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	return breakthrough_attempt_quote(s, opts)


## Backward-compatible thin wrapper over [method plant_plan] preserving `#33`/`#36` fields
## (`b`, `years_first`, `p_brew`, plus additive `b_remaining` and `p_none`). Strictly read-only.
static func brew_plan(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.player.realm_index >= s.gd.realms().size() - 1:
		return {"b": 0, "b_remaining": 0, "years_first": 0.0, "p_brew": 0.0, "p_none": 1.0}
	var p: Dictionary = plant_plan(s)
	var b_rem: int = int(p.get("b_remaining", 0))
	return {
		"b": b_rem,
		"b_remaining": b_rem,
		"years_first": float(p.get("years_first", INF)),
		"p_brew": float(p.get("p_brew", 0.0)),
		"p_none": float(p.get("p_none", 1.0))
	}


## Full Realms (#8) & Guidance Layer (#35) Plant Plan (guidance-layer.md Rule 4, Formula F2 Steps 1-6,
## AC-GL-13, AC-GL-14, W2). Delegates to [AdvisorPlantPlan] while staying strictly read-only.
static func plant_plan(s: GameSession, recipe_id: String = "", opts: Dictionary = {}) -> Dictionary:
	return _PlantPlan.plant_plan(
		s, recipe_id, opts, Callable(Advisor, "progress"), Callable(Advisor, "herb_ground_for")
	)


## Exact Formula F2 Step 6 unrolled refill-chain feasibility and safe inverse of `#7` `k = 10`
## `herb_growth_pct` log curve (guidance-layer.md F2 Step 6, AC-GL-13d).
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
	return _PlantPlan.compute_next_growth_step(
		c_values, b_remaining, w_avail, y_climb_rem, step_gap, h_wood, sigma_pos, sigma_neg, k_hgp
	)


## Single interactive pre-sow downgrade scorer (guidance-layer.md Rule 4.4, Formula F2 Step 5, AC-GL-13b).
## Strictly read-only.
static func evaluate_manual_sow(
	s: GameSession, plot_index: int, herb_or_item_id: String, recipe_id: String = "", opts: Dictionary = {}
) -> Dictionary:
	return _PlantPlan.evaluate_manual_sow(
		s,
		plot_index,
		herb_or_item_id,
		recipe_id,
		opts,
		Callable(Advisor, "progress"),
		Callable(Advisor, "herb_ground_for")
	)


## Full multi-wave manual layout scorer (guidance-layer.md Rule 4.4, Formula F2 Step 5, canh-gioi.md:776, AC-GL-13b).
## Strictly read-only.
static func evaluate_manual_layout(
	s: GameSession, per_plot_queues: Array, recipe_id: String = "", opts: Dictionary = {}
) -> Dictionary:
	return _PlantPlan.evaluate_manual_layout(
		s, per_plot_queues, recipe_id, opts, Callable(Advisor, "progress"), Callable(Advisor, "herb_ground_for")
	)


static func _empty_plant_plan() -> Dictionary:
	return _PlantPlan.empty_plant_plan()


## Whether [param herb_id] is a main herb of [param recipe] (Alchemy rule 11).
static func _is_main_herb_of(recipe: Dictionary, herb_id: String) -> bool:
	return _PlantPlan.is_main_herb_of(recipe, herb_id)


## The plant plan (Formulas D, GL-B04a): the herb the next free plot should grow.
## Returns a herb id, or "" when [param recipes] brews are covered.
static func next_plant(s: GameSession, recipe: Dictionary, recipes: int) -> String:
	return _PlantPlan.next_plant(s, recipe, recipes)


## Single shared event-choice preview helper called by both [method choice_odds] and [method GameQuery.pending_event]
## (guidance-layer.md Rule 5, Formula F3, AC-GL-03, AC-GL-09, AC-GL-15, AC-GL-30, AC-CB-64, W6).
## Strictly read-only (0 DB writes, 0 RNG draws; caches deep copies in ephemeral non-serialized [member GameSession._read_cache]).
static func event_choice_preview(
	s: GameSession, ev: Dictionary, index: int, preset_override: Dictionary = {}
) -> Dictionary:
	var empty_out := {
		"ok": false,
		"reason": "no pending event",
		"chance": -1.0,
		"mode": "none",
		"text": "no check",
		"talismans": [],
		"check_breakdown": {},
		"fight_odds": {}
	}
	if s == null or s.player == null or ev.is_empty():
		return empty_out
	var choices: Array = Array(ev.get("choices", []))
	if index < 0 or index >= choices.size() or not (choices[index] is Dictionary):
		empty_out["reason"] = "invalid choice"
		return empty_out
	var ch: Dictionary = choices[index] as Dictionary
	if bool(ch.get("locked", false)):
		# A locked special branch can never be chosen: skip talismans, odds and trial fights entirely.
		var lk_vi: String = str(ch.get("lock_reason_vi", ""))
		var lk_en: String = str(ch.get("lock_reason_en", ""))
		return {
			"ok": false,
			"reason": EventResolver.pick_reason(lk_vi, lk_en),
			"reason_vi": lk_vi,
			"reason_en": lk_en,
			"chance": -1.0,
			"mode": "locked",
			"text": "locked",
			"talismans": [],
			"check_breakdown": {},
			"fight_odds": {},
			"special_branch": true,
			"locked": true,
		}
	var chk: Dictionary = Dictionary(ch.get("check", {}))
	var ctype: String = str(chk.get("type", "none"))
	var no_heal_flag: bool = bool(chk.get("no_heal", ch.get("no_heal", ev.get("no_heal", false))))
	var choice_label: String = str(ch.get("label", ""))
	var ev_toggles: Dictionary = s._effective_event_toggles_for(index) if ctype == "stat" else {}
	var eff_opts: Dictionary = _build_combat_preview_opts(s, preset_override)
	var eff_no_heal: bool = no_heal_flag or bool(eff_opts.get("no_heal", false))
	eff_opts["no_heal"] = eff_no_heal
	var preset_hash: String = _event_preview_preset_hash(eff_opts, ev_toggles)
	var ev_id: String = str(ev.get("id", ev.get("template_id", ev.get("title", "ev"))))
	var fe_flag: int = 1 if (s.gd != null and bool(s.gd.combat().get("fight_engine", {}).get("enabled", false))) else 0
	var nh_flag: int = 1 if eff_no_heal else 0
	var cache_key: String = "%d|event_choice:%s:%d:%d:%d|%s" % [s.state_revision, ev_id, index, fe_flag, nh_flag, preset_hash]
	if s._read_cache.has(cache_key):
		return (s._read_cache[cache_key] as Dictionary).duplicate(true)

	var sh: StatSheet = s.sheet()
	var ev_kind: String = EventResolver.evade_check_kind(chk, choice_label)
	var is_evade: bool = bool(chk.get("evade", false)) or ev_kind != ""
	var used: Array = Talismans.apply_for_check(s.player, s.gd, s.db, sh, ctype, is_evade, false).duplicate()
	if ctype == "stat" and s.db != null:
		for spec in [
			["than_hanh", EventResolver.is_flee_check(chk, choice_label), "flee_score", "Thần Hành Phù"],
			["an_than", EventResolver.is_hide_check(chk, choice_label), "stealth", "Ẩn Thân Phù"],
		]:
			if (
				bool(ev_toggles.get(spec[0], false))
				and bool(spec[1])
				and Talismans.owned_talisman_qty(s.db, s.player.id, spec[0]) > 0
			):
				var bonus: float = Talismans.event_utility_bonus(s.gd, spec[0])
				if bonus != 0.0:
					sh.add_mod("Phù lục: %s" % spec[3], spec[2], bonus)
				used.append(spec[3])
	var allowed: Dictionary = (
		s.resolver.can_choose(s.player, ev, index) if s.resolver != null else {"ok": true, "reason": ""}
	)
	var is_locked_branch: bool = bool(allowed.get("locked", ch.get("locked", false)))
	var is_special_branch: bool = bool(allowed.get("special_branch", ch.get("special_branch", false)))
	var out := {
		"ok": bool(allowed.get("ok", true)) and not is_locked_branch,
		"reason": str(allowed.get("reason", "")),
		"chance": -1.0,
		"mode": "none",
		"text": "no check",
		"talismans": used.duplicate(),
		"check_breakdown": {},
		"fight_odds": {},
		"preset_hash": preset_hash,
	}
	if is_special_branch:
		out["special_branch"] = true
		out["locked"] = is_locked_branch
		if is_locked_branch:
			var r_vi: String = str(allowed.get("reason_vi", ch.get("lock_reason_vi", "")))
			var r_en: String = str(allowed.get("reason_en", ch.get("lock_reason_en", "")))
			out["reason"] = EventResolver.pick_reason(r_vi, r_en)
			out["reason_vi"] = r_vi
			out["reason_en"] = r_en
		else:
			out["unlock_reason_vi"] = str(allowed.get("unlock_reason_vi", ch.get("unlock_reason_vi", ch.get("lock_reason_vi", ""))))
			out["unlock_reason_en"] = str(allowed.get("unlock_reason_en", ch.get("unlock_reason_en", ch.get("lock_reason_en", ""))))
	match ctype:
		"stat":
			if s.resolver != null:
				var cstat: String = str(chk.get("stat", ""))
				var cdiff: float = float(chk.get("difficulty", 50.0))
				var b_ch: Breakdown = s.resolver.stat_check_chance(s.player, sh, cstat, cdiff, is_evade, ev_kind)
				out["chance"] = b_ch.total
				out["mode"] = "stat"
				var txt: String = (
					"%s %d vs %d" % [_stat_name(s.gd, cstat), int(sh.effective(cstat, s.player)), int(cdiff)]
				)
				if is_evade and sh.total("stealth") > 0.0:
					txt += " + stealth %d" % int(sh.total("stealth"))
				if (ev_kind == "flee" or ev_kind == "evade") and sh.total("flee_score") > 0.0:
					txt += " + flee %d" % int(sh.total("flee_score"))
				out["text"] = txt
				out["check_breakdown"] = {
					"type": "stat",
					"stat": cstat,
					"difficulty": cdiff,
					"evade": is_evade,
					"evade_kind": ev_kind,
					"talismans": used.duplicate(),
					"chance": b_ch.total,
					"steps": b_ch.to_dict().get("steps", []),
					"lines": Array(b_ch.lines()),
				}
		"combat":
			var sit_str: String = str(chk.get("situation", ev.get("situation", "foreseen")))
			var raw_sit: int = _parse_fight_situation(sit_str)
			var gtags: Array = Array(chk.get("ground_tags", ev.get("ground_tags", [])))
			var enemy_id: String = str(chk.get("enemy", ev.get("npc_id", "")))
			var enemy_rec: Dictionary = (
				s.db.peek_record("people", enemy_id) if (s.db != null and enemy_id != "") else {}
			)
			if enemy_id == "" or enemy_rec.is_empty() or not bool(enemy_rec.get("alive", true)):
				out["ok"] = false
				out["mode"] = "unavailable"
				if not is_locked_branch:
					out["reason"] = "Opponent unavailable"
				out["chance"] = -1.0
				out["text"] = "Opponent unavailable"
				out["fight_odds"] = {
					"ok": false,
					"mode": "unavailable",
					"reason": "Opponent unavailable",
					"enemy_id": enemy_id,
					"enemy_name": str(enemy_rec.get("name", enemy_id)),
					"chance": -1.0,
					"samples": 0,
					"talismans": used.duplicate(),
					"player_power": 0.0,
					"enemy_power": 0.0,
					"situation": sit_str,
				}
			else:
				var sits: Dictionary = EventResolver.effective_situations(
					s.player, s.db, raw_sit, gtags, s.player.location_id
				)
				var eff_sit_a: int = int(sits.get("a", raw_sit))
				var eff_sit_b: int = int(sits.get("b", raw_sit))
				var alarm_stepped: bool = bool(sits.get("alarm_stepped", false))
				var p_pow: float = maxf(0.0, float(s.player_power().get("value", 0.0)))
				var e_pow: float = maxf(0.0, float(s.power_of_person(enemy_id).get("value", 0.0)))
				var caution: Dictionary = _enemy_talisman_caution(s, enemy_rec)
				var shared_combat := {
					"alarm_stepped": alarm_stepped,
					"sit_a": eff_sit_a,
					"sit_b": eff_sit_b,
					"no_heal": eff_no_heal,
					"enemy_talisman_caution": bool(caution.caution),
					"enemy_caution_key": str(caution.key),
				}
				var fe_enabled: bool = bool(s.gd.combat().get("fight_engine", {}).get("enabled", false))
				var ran_trials: bool = false
				var mode_fields: Dictionary = {}
				if eff_sit_a == FightRequest.Situation.FORESEEN and fe_enabled and s.resolver != null:
					# Pass raw_sit (NEVER stepped sits.a) so Alarm Array compiles Side A at FORESEEN while
					# keeping Enemy Side B compiled strictly at raw_sit (guidance-layer.md Rule 5, AC-GL-15c).
					var fo: Dictionary = s.resolver.fight_odds(
						s.player, sh, Character.from_dict(enemy_rec.duplicate(true)), raw_sit, gtags, eff_opts
					)
					if bool(fo.get("ran", false)):
						ran_trials = true
						var ch_p: float = float(fo.get("chance", 0.5))
						var ci_hw: float = float(fo.get("ci_half_width", 0.0))
						var samples_n: int = int(fo.get("samples", 24))
						var wins_n: int = int(fo.get("wins", roundi(ch_p * float(samples_n))))
						var disp_pct: String = str(fo.get("display_pct", "%d%%" % roundi(ch_p * 100.0)))
						mode_fields = {
							"mode": "trial_fights",
							"chance": ch_p,
							"ci_half_width": ci_hw,
							"ci_pct": int(fo.get("ci_pct", roundi(ci_hw * 100.0))),
							"wins": wins_n,
							"samples": samples_n,
							"wilson_floor_pct": int(fo.get("wilson_floor_pct", roundi(100.0 / float(samples_n + 1)))),
							"wilson_ceil_pct":
							int(fo.get("wilson_ceil_pct", roundi(100.0 - 100.0 / float(samples_n + 1)))),
							"display_pct": disp_pct,
							"display_key": str(fo.get("display_key", "odds.foreseen.trial")),
							"tooltip_text": str(fo.get("tooltip_text", "")),
							"preset_used": str(fo.get("preset_used", "")),
							"preset_a": Dictionary(fo.get("preset_a", {})).duplicate(true),
							"preset_b": Dictionary(fo.get("preset_b", {})).duplicate(true),
							"seed_odds": int(fo.get("seed_odds", 0)),
						}
						out["text"] = "fight: won %d of %d trial fights (%s)" % [wins_n, samples_n, disp_pct]
				if not ran_trials:
					# AC-GL-15b / AC-CB-64 / W6: 0 trial fights, 0 DB writes, 0 RNG draws -> Qualitative #44 Rating Band.
					var qual: Dictionary = _qualitative_combat_band(s, enemy_rec, eff_sit_a)
					# Ambush/Blind ALWAYS hide player-facing % (chance == -1.0); Foreseen with fight_engine disabled
					# keeps numeric e_qual for Phase B1 compatibility while still emitting zero % in text.
					mode_fields = {
						"mode": "qualitative_band",
						"chance": -1.0 if eff_sit_a != FightRequest.Situation.FORESEEN else float(qual.e_qual),
						"band_key": str(qual.band_key),
						"band_rank": int(qual.band_rank),
						"band_label": str(qual.label),
						"estimated_win_hint": float(qual.e_qual),
						"samples": 0,
						"preset_used": _preview_selected_preset_id(s.player, s.db, eff_sit_a, eff_opts),
					}
					out["text"] = "fight: %s" % str(qual.label)
				out.merge(shared_combat, true)
				out.merge(mode_fields, true)
				var fdict: Dictionary = {
					"ok": true,
					"enemy_id": enemy_id,
					"enemy_name": str(enemy_rec.get("name", enemy_id)),
					"preset_hash": preset_hash,
					"preset_override": not preset_override.is_empty(),
					"talismans": used.duplicate(),
					"player_power": p_pow,
					"enemy_power": e_pow,
					"situation": sit_str,
				}
				fdict.merge(shared_combat, true)
				fdict.merge(mode_fields.duplicate(true), true)
				out["fight_odds"] = fdict
	if not used.is_empty() and str(out.get("mode", "")) != "unavailable":
		out["text"] = str(out["text"]) + " + " + ", ".join(used)
	s.cache_put(cache_key, out.duplicate(true))
	return out


## Odds of one choice of the pending event: delegates directly to [method event_choice_preview].
static func choice_odds(s: GameSession, index: int, preset_override: Dictionary = {}) -> Dictionary:
	return (
		event_choice_preview(null, {}, index, preset_override)
		if s == null
		else event_choice_preview(s, s.pending_event, index, preset_override)
	)


static func _normalize_preset_override(s: GameSession, raw_ov: Dictionary) -> Dictionary:
	var ov: Dictionary = raw_ov.duplicate(true)
	if ov.is_empty() or bool(ov.get("clear", false)):
		return ov
	var has_id_key: bool = ov.has("id") or ov.has("diagram_id")
	var has_rec: bool = (
		ov.has("record")
		and ov["record"] is Dictionary
		and not (ov["record"] as Dictionary).is_empty()
	)
	if not has_id_key and not has_rec and ov.has("lay"):
		var base_p: Dictionary = (
			Diagrams.player_foreseen_preset(s.player).duplicate(true)
			if (s != null and s.player != null)
			else {}
		)
		if base_p.is_empty():
			return {}
		for k in ov:
			var v: Variant = ov[k]
			base_p[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
		if not base_p.has("id") and base_p.has("diagram_id"):
			base_p["id"] = str(base_p.get("diagram_id", ""))
		return base_p
	if not ov.has("id") and ov.has("diagram_id"):
		ov["id"] = str(ov.get("diagram_id", ""))
	return ov


static func _build_combat_preview_opts(s: GameSession, preset_override: Dictionary) -> Dictionary:
	var opts: Dictionary = {"world_seed": s.seed_value, "season_idx": s.season_index()}
	var active_fp: Dictionary = s._fight_prep_talismans if s._fight_prep_talismans is Dictionary else {}
	var eff_fp: Dictionary = {}
	var raw_ba: Variant = active_fp.get("beast_active", null)
	if raw_ba is Dictionary and not (raw_ba as Dictionary).is_empty():
		eff_fp["beast_active"] = (raw_ba as Dictionary).duplicate(true)
	var raw_dep: Variant = active_fp.get("deploy_overrides", null)
	if raw_dep is Dictionary and not (raw_dep as Dictionary).is_empty():
		eff_fp["deploy_overrides"] = (raw_dep as Dictionary).duplicate(true)
	var raw_bp: Variant = active_fp.get("combat_belt_pill", null)
	if raw_bp is Dictionary and not (raw_bp as Dictionary).is_empty():
		eff_fp["combat_belt_pill"] = (raw_bp as Dictionary).duplicate(true)
	var raw_bps: Variant = active_fp.get("combat_belt_pills", null)
	if raw_bps is Array and not (raw_bps as Array).is_empty():
		var bp_list: Array = []
		for bp_v in raw_bps as Array:
			if bp_v is Dictionary and not (bp_v as Dictionary).is_empty():
				bp_list.append((bp_v as Dictionary).duplicate(true))
		if not bp_list.is_empty():
			eff_fp["combat_belt_pills"] = bp_list
			if not eff_fp.has("combat_belt_pill"):
				eff_fp["combat_belt_pill"] = (bp_list[0] as Dictionary).duplicate(true)
	if not eff_fp.is_empty():
		opts["fight_prep"] = eff_fp
	for pair in [
		["offense_prep", "prep_offense_id", "prep_offense_tier"],
		["defense_prep", "prep_defense_id", "prep_defense_tier"]
	]:
		if (
			active_fp.has(pair[0])
			and active_fp[pair[0]] is Dictionary
			and not (active_fp[pair[0]] as Dictionary).is_empty()
		):
			var d: Dictionary = active_fp[pair[0]] as Dictionary
			opts[pair[0]] = d.duplicate(true)
			opts[pair[1]] = str(d.get("item_id", d.get("template", "")))
			opts[pair[2]] = int(d.get("tier", 0))
	opts["phu_bao_armed"] = bool(active_fp.get("phu_bao_armed", false))
	if preset_override.is_empty():
		return opts
	var wrapper_keys := [
		"preset_override",
		"diagram_override",
		"prep_offense_id",
		"prep_defense_id",
		"phu_bao_armed",
		"offense_prep",
		"defense_prep",
		"fight_prep",
		"beast_active",
		"deploy_overrides",
		"combat_belt_pill",
		"combat_belt_pills",
		"no_heal",
		"world_seed",
		"season_idx",
		"samples"
	]
	if not wrapper_keys.any(func(k): return preset_override.has(k)):
		# Direct diagram override dict (`{id, level, placement, lay}` or `{clear: true}`).
		# When carrying `{lay: on}` without a replacement diagram id/record, merge onto active Foreseen preset.
		var norm_direct: Dictionary = _normalize_preset_override(s, preset_override)
		if not norm_direct.is_empty():
			opts["preset_override"] = norm_direct
		return opts
	for ik in ["world_seed", "season_idx", "samples", "prep_offense_tier", "prep_defense_tier"]:
		if preset_override.has(ik):
			opts[ik] = int(preset_override[ik])
	if preset_override.has("preset_override") and preset_override["preset_override"] is Dictionary:
		var norm_po: Dictionary = _normalize_preset_override(s, preset_override["preset_override"] as Dictionary)
		if not norm_po.is_empty():
			opts["preset_override"] = norm_po
	elif preset_override.has("diagram_override") and preset_override["diagram_override"] is Dictionary:
		var norm_do: Dictionary = _normalize_preset_override(s, preset_override["diagram_override"] as Dictionary)
		if not norm_do.is_empty():
			opts["preset_override"] = norm_do
	for sp in [["prep_offense_id", "offense_prep"], ["prep_defense_id", "defense_prep"]]:
		if preset_override.has(sp[0]):
			opts[sp[0]] = str(preset_override[sp[0]])
			opts.erase(sp[1])
		if preset_override.has(sp[1]) and preset_override[sp[1]] is Dictionary:
			opts[sp[1]] = (preset_override[sp[1]] as Dictionary).duplicate(true)
	if preset_override.has("phu_bao_armed"):
		opts["phu_bao_armed"] = bool(preset_override["phu_bao_armed"])
	if preset_override.has("no_heal"):
		opts["no_heal"] = bool(preset_override["no_heal"])
	if preset_override.has("fight_prep") and preset_override["fight_prep"] is Dictionary:
		var merged_fp: Dictionary = Dictionary(opts.get("fight_prep", {})).duplicate(true)
		for fk in (preset_override["fight_prep"] as Dictionary):
			var fv: Variant = (preset_override["fight_prep"] as Dictionary)[fk]
			merged_fp[fk] = fv.duplicate(true) if (fv is Dictionary or fv is Array) else fv
		opts["fight_prep"] = merged_fp
	for ck in ["beast_active", "deploy_overrides"]:
		if preset_override.has(ck) and preset_override[ck] is Dictionary:
			var fp_cur: Dictionary = Dictionary(opts.get("fight_prep", {})).duplicate(true)
			fp_cur[ck] = (preset_override[ck] as Dictionary).duplicate(true)
			opts["fight_prep"] = fp_cur
	if preset_override.has("combat_belt_pill") and preset_override["combat_belt_pill"] is Dictionary:
		var fp_cur_bp: Dictionary = Dictionary(opts.get("fight_prep", {})).duplicate(true)
		var ov_bp: Dictionary = (preset_override["combat_belt_pill"] as Dictionary).duplicate(true)
		if ov_bp.is_empty():
			fp_cur_bp.erase("combat_belt_pill")
		else:
			fp_cur_bp["combat_belt_pill"] = ov_bp
		opts["fight_prep"] = fp_cur_bp
	if preset_override.has("combat_belt_pills") and preset_override["combat_belt_pills"] is Array:
		var fp_cur_bps: Dictionary = Dictionary(opts.get("fight_prep", {})).duplicate(true)
		var ov_bps: Array = []
		for bp_v in preset_override["combat_belt_pills"] as Array:
			if bp_v is Dictionary and not (bp_v as Dictionary).is_empty():
				ov_bps.append((bp_v as Dictionary).duplicate(true))
		if ov_bps.is_empty():
			fp_cur_bps.erase("combat_belt_pills")
			fp_cur_bps.erase("combat_belt_pill")
		else:
			fp_cur_bps["combat_belt_pills"] = ov_bps
			fp_cur_bps["combat_belt_pill"] = (ov_bps[0] as Dictionary).duplicate(true)
		opts["fight_prep"] = fp_cur_bps
	return opts


static func _event_preview_preset_hash(eff_opts: Dictionary, ev_toggles: Dictionary) -> String:
	var tk: String = (
		""
		if ev_toggles.is_empty()
		else (
			"th=%d,at=%d"
			% [1 if bool(ev_toggles.get("than_hanh", false)) else 0, 1 if bool(ev_toggles.get("an_than", false)) else 0]
		)
	)
	var fp_d: Dictionary = Dictionary(eff_opts.get("fight_prep", {}))
	var ba: Dictionary = Dictionary(fp_d.get("beast_active", eff_opts.get("beast_active", {})))
	var dep: Dictionary = Dictionary(fp_d.get("deploy_overrides", eff_opts.get("deploy_overrides", {})))
	var comp_k: String = ""
	if not ba.is_empty() or not dep.is_empty():
		comp_k = "|comp=%s" % JSON.stringify({"ba": ba, "dep": dep}, "", true)
	var bp_norm: Array = []
	var raw_bps_h: Variant = fp_d.get("combat_belt_pills", eff_opts.get("combat_belt_pills", null))
	if raw_bps_h is Array and not (raw_bps_h as Array).is_empty():
		for bp_v in raw_bps_h as Array:
			if bp_v is Dictionary and not (bp_v as Dictionary).is_empty():
				var bd: Dictionary = bp_v as Dictionary
				bp_norm.append(
					{
						"item_id": str(bd.get("item_id", "")),
						"recipe_id": str(bd.get("recipe_id", bd.get("template", ""))),
						"quality": int(bd.get("quality", 0)),
					}
				)
	else:
		var raw_bp_h: Variant = fp_d.get("combat_belt_pill", eff_opts.get("combat_belt_pill", null))
		if raw_bp_h is Dictionary and not (raw_bp_h as Dictionary).is_empty():
			var bd0: Dictionary = raw_bp_h as Dictionary
			bp_norm.append(
				{
					"item_id": str(bd0.get("item_id", "")),
					"recipe_id": str(bd0.get("recipe_id", bd0.get("template", ""))),
					"quality": int(bd0.get("quality", 0)),
				}
			)
	var bp_k: String = "" if bp_norm.is_empty() else ("|bp=%s" % JSON.stringify(bp_norm, "", true))
	var nh_k: String = "|nh=1" if bool(eff_opts.get("no_heal", false)) else ""
	return str(
		RngUtils.stable_hash("prev:%s|%s%s%s%s" % [EventResolver.build_preset_key(eff_opts), tk, comp_k, bp_k, nh_k])
	)


static func _preview_selected_preset_id(c: Character, db: WorldDB, eff_sit_a: int, eff_opts: Dictionary) -> String:
	var pov: Dictionary = (
		Dictionary(eff_opts.get("preset_override", {})) if eff_opts.get("preset_override", null) is Dictionary else {}
	)
	var cands: Array = Diagrams.resolve_preset_candidates(c, db, eff_sit_a, false, pov)
	if cands.is_empty():
		return ""
	var p0: Dictionary = cands[0][0]
	var rec0: Variant = p0.get("record", null)
	return (
		str((rec0 as Dictionary).get("id", ""))
		if (rec0 is Dictionary and not (rec0 as Dictionary).is_empty())
		else str(p0.get("id", ""))
	)


## Non-spoiler W6 qualitative caution check: true strictly when [param enemy_rec] carries a known Phù Bảo
## or non-empty talisman pouch/slotted talismans (never exposes exact charges or runs simulations).
static func _enemy_talisman_caution(s: GameSession, enemy_rec: Dictionary) -> Dictionary:
	if enemy_rec.is_empty():
		return {"caution": false, "key": ""}
	var has_caution: bool = false
	var spb: Variant = enemy_rec.get("slotted_phu_bao", null)
	if spb is Dictionary and str((spb as Dictionary).get("item_id", "")) != "":
		has_caution = true
	if (
		not has_caution
		and enemy_rec.get("slotted_talismans", null) is Array
		and not (enemy_rec.get("slotted_talismans") as Array).is_empty()
	):
		has_caution = true
	if not has_caution:
		var pouch: Variant = enemy_rec.get("talisman_pouch", null)
		if pouch is Array and not (pouch as Array).is_empty():
			has_caution = true
		elif pouch is Dictionary:
			var pd: Dictionary = pouch as Dictionary
			has_caution = (
				not Array(pd.get("slotted_talismans", [])).is_empty()
				or str(Dictionary(pd.get("slotted_phu_bao", {})).get("item_id", "")) != ""
				or not Array(pd.get("items", [])).is_empty()
				or (
					not pd.is_empty()
					and not pd.has("slotted_talismans")
					and not pd.has("slotted_phu_bao")
					and not pd.has("items")
				)
			)
	if not has_caution and s != null and s.db != null:
		var eid: String = str(enemy_rec.get("id", ""))
		if eid != "":
			for it in s.db.items_of(eid):
				if bool(it.get("is_phu_bao", false)) and int(it.get("charges", 1)) > 0:
					has_caution = true
					break
	return {"caution": has_caution, "key": "odds.caution.enemy_talisman" if has_caution else ""}


static func _parse_fight_situation(sit: String) -> int:
	match sit.strip_edges().to_lower():
		"ambush":
			return FightRequest.Situation.AMBUSH
		"blind":
			return FightRequest.Situation.BLIND
	return FightRequest.Situation.FORESEEN


static func _peek_rating(s: GameSession, p_dict: Dictionary) -> float:
	var pid: String = str(p_dict.get("id", ""))
	if s.db != null and pid != "" and not s.db.get_record(RatingService.TABLE, pid).is_empty() and s.ratings != null:
		var pk: Dictionary = s.ratings.peek_person(p_dict)
		return float(pk.get("base", 0.0)) + float(pk.get("offset", 0.0))
	var anchors: Array = Array(s.gd.file("combat_rankings").get("anchors", [0.0]))
	return (
		0.0 if anchors.is_empty() else float(anchors[clampi(int(p_dict.get("realm_index", 0)), 0, anchors.size() - 1)])
	)


## Qualitative #44 Rating Comparison Band (guidance-layer.md Formula F3, AC-CB-64). Pure read-only O(1) peek.
static func _qualitative_combat_band(s: GameSession, enemy_rec: Dictionary, eff_sit_a: int) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"band_key": "even", "band_rank": 2, "label": "Even", "e_qual": 0.5}
	var cp_cfg: Dictionary = Dictionary(s.gd.file("session_advisor").get("combat_preview", {}))
	var bands: Array = Array(cp_cfg.get("combat_bands", [0.15, 0.38, 0.62, 0.85]))
	var dr: float = _peek_rating(s, s.player.to_dict()) - _peek_rating(s, enemy_rec)
	if eff_sit_a == FightRequest.Situation.AMBUSH:
		dr += float(cp_cfg.get("ambush_elo_shift", -120.0))
	elif eff_sit_a == FightRequest.Situation.BLIND:
		dr += float(cp_cfg.get("blind_elo_shift", -200.0))
	var e_qual: float = 1.0 / (1.0 + pow(10.0, clampf(-dr / 400.0, -30.0, 30.0)))
	var tiers := [
		[float(bands[3]) if bands.size() > 3 else 0.85, "overwhelming", 4, "Overwhelming"],
		[float(bands[2]) if bands.size() > 2 else 0.62, "favored", 3, "Favored"],
		[float(bands[1]) if bands.size() > 1 else 0.38, "even", 2, "Even"],
		[float(bands[0]) if bands.size() > 0 else 0.15, "risky", 1, "Risky"],
	]
	for t in tiers:
		if e_qual >= float(t[0]):
			return {"band_key": t[1], "band_rank": t[2], "label": t[3], "e_qual": e_qual}
	return {"band_key": "deadly", "band_rank": 0, "label": "Deadly", "e_qual": e_qual}


## Context menu enforcing [method GameSession._guard] modal precedence (Rule 11, AC-GL-09):
## 1. life_over (STATUS_SUCCESSION vs One-Life) -> 2. pending_perk_offer -> 3. pending_event ->
## 4. pending_mercy -> 5. normal (with non-blocking pending_tribulation_reward surfaced via goals).
static func actions(s: GameSession) -> Array:
	var out: Array = []
	if s == null:
		return [{"label": "Begin a new life", "command": "new", "group": "life"}]
	if s.player == null:
		return [] if _is_observer_session(s) else [{"label": "Begin a new life", "command": "new", "group": "life"}]
	if (
		s.life_over
		or s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or not s.player.alive
	):
		if s.playthrough_status != KarmicRules.STATUS_SUCCESSION:
			return [{"label": "Begin a new life", "command": "new", "group": "life"}]
		out.append({"label": "Inspect succession (heirs & rebirth)", "command": "succession", "group": "life"})
		var added_heirs: int = 0
		for raw_h in Array(s.succession_options().get("heirs", [])):
			if added_heirs >= 3:
				break
			if raw_h is Dictionary:
				var hd: Dictionary = raw_h as Dictionary
				var hid: String = str(hd.get("id", ""))
				if hid != "":
					out.append(
						{
							"label":
							(
								"Heir: %s (%s, %d karma)"
								% [str(hd.get("name", hid)), str(hd.get("relation", "heir")), int(hd.get("cost", 0))]
							),
							"command": "heir %s" % hid,
							"group": "life"
						}
					)
					added_heirs += 1
		if added_heirs == 0:
			out.append({"label": "Continue as an heir", "command": "heir", "group": "life"})
		out.append({"label": "Rebirth in a new body", "command": "rebirth", "group": "life"})
		out.append({"label": "End playthrough", "command": "end_playthrough", "group": "life"})
		return out
	if not s.pending_perk_offer.is_empty():
		for i in s.pending_perk_offer.size():
			var pid: String = str(s.pending_perk_offer[i])
			out.append(
				{
					"label": "Destiny Perk %d: %s" % [i + 1, str(ProgressionEdges.perk(s.gd, pid).get("name", pid))],
					"command": "commit_perk %s" % pid,
					"group": "perk"
				}
			)
		return out
	if s.has_pending_event():
		for i in s.pending_event.choices.size():
			if bool(Dictionary(s.pending_event.choices[i]).get("locked", false)):
				continue  # a locked special branch cannot be chosen
			out.append(
				{"label": str(s.pending_event.choices[i].label), "command": "choose %d" % (i + 1), "group": "event"}
			)
		return out
	if s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_name: String = (
			str(s.db.peek_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
		)
		return [
			{"label": "Spare %s (show mercy)" % m_name, "command": "mercy spare", "group": "mercy"},
			{"label": "Kill %s (end their life)" % m_name, "command": "mercy kill", "group": "mercy"},
		]
	var c: Character = s.player
	var cfg: Dictionary = s.gd.file("session_advisor").menu
	var seen: Dictionary = {}
	for g in alerts(s):
		if g.command == "" or seen.has(g.command) or seen.size() >= int(cfg.max_goal_entries):
			continue
		seen[g.command] = true
		out.append(
			{
				"label": str(g.action) if str(g.action) != "" else _short(g.text, int(cfg.label_max_chars)),
				"command": g.command,
				"group": "goal"
			}
		)
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var std: Array = [
		{"label": "Cultivate 1 year", "command": "cul %d" % int(cfg.cultivate_seasons), "group": "time"},
		{
			"label": "Closed-door %d years" % int(cfg.closed_door_years),
			"command": "bequan %d" % int(cfg.closed_door_years),
			"group": "time"
		},
		{"label": "Explore %s" % place.name, "command": "explore", "group": "time"},
	]
	if can_work_here(s):
		std.append({"label": "Mission / bounty", "command": "mission", "group": "time"})
	std.append({"label": "Travel…", "command": "go", "group": "time"})
	var can_home: bool = c.location_id == c.home_id or c.has_capability(14)
	if can_home:
		std.append({"label": "Herb field", "command": "field", "group": "home"})
	(
		std
		. append_array(
			[
				{"label": "Alchemy…", "command": "craft", "group": "home"},
				{"label": "Refine a pháp bảo…", "command": "refine", "group": "home"},
				{"label": "Draw talismans…", "command": "talisman", "group": "home"},
			]
		)
	)
	if can_home:
		std.append({"label": "Formations (trận pháp)", "command": "formation", "group": "home"})
	if bool(place.get("market", false)):
		std.append({"label": "Market", "command": "market", "group": "place"})
	var people_count: int = 0
	for p in s.db.living_raw():
		if (
			bool(p.get("alive", true))
			and not bool(p.get("is_player", false))
			and not bool(p.get("is_beast", false))
			and str(p.get("location_id", "")) == c.location_id
		):
			people_count += 1
	if people_count > 0:
		std.append({"label": "Talk to someone… (%d here)" % people_count, "command": "talk", "group": "place"})
	if not c.beasts.is_empty() or not c.insect_colonies.is_empty():
		std.append(
			{
				"label": "Linh thú & Linh trùng (%d)" % (c.beasts.size() + c.insect_colonies.size()),
				"command": "beasts",
				"group": "self"
			}
		)
	(
		std
		. append_array(
			[
				{"label": "Đạo Đồ", "command": "tree", "group": "self"},
				{"label": "Character sheet", "command": "sheet", "group": "self"},
				{"label": "Inventory", "command": "inv", "group": "self"},
			]
		)
	)
	for a in std:
		if not seen.has(a.command):
			out.append(a)
	return out


## True when [param p] is known to the player (if [member GameSession.knowledge] exists) and is not a sealed
## secret realm (guidance-layer.md Rule 7, Formula F6, AC-GL-08).
static func _place_known_and_open(s: GameSession, p: Dictionary) -> bool:
	var pid: String = str(p.get("id", ""))
	if pid == "" or (s.knowledge != null and not s.knowledge.knows_place(pid)):
		return false
	if p.has("cycle"):
		var seed_str: String = str(s.db.get_record("world", "w_meta").get("seed", ""))
		if not bool(MapChange.realm_state(p, s.season_index(), seed_str).get("open", false)):
			return false
	return true


## Admissible lower bound on seasons per Euclidean tile across all ground modes of [param tg]
## (used for exact branch-and-bound nearest-place selection on continent TravelGrid).
static func _min_ground_tile_seasons(gd: GameData, tg: TravelGrid) -> float:
	var unit_s: float = tg.min_tile_unit()
	var best: float = unit_s if unit_s > 0.0 else 0.01
	var sp: Dictionary = Dictionary(gd.file("travel_rules").get("speed", {}))
	for v in sp.values():
		if (v is float or v is int) and float(v) > 0.0:
			best = minf(best, 1.0 / float(v))
	return best


static func _nearest_place_via_grid(s: GameSession, here: Dictionary, matches: Array, tie_break_id: bool) -> Dictionary:
	var tg: TravelGrid = TravelGrid.of(s.gd) if s.gd != null else null
	if (
		tg == null
		or not tg.errors.is_empty()
		or not here.has("tile")
		or not (here.tile is Array)
		or (here.tile as Array).size() < 2
	):
		return {"used_grid": false, "place": {}}
	var a_tile := Vector2i(int(here.tile[0]), int(here.tile[1]))
	var sh_grid: StatSheet = s.sheet() if s.player != null else null
	var f: float = Travel.speed_factor(s.gd, sh_grid.total("travel_speed_pct")) if sh_grid != null else 1.0
	var min_s_per_tile: float = _min_ground_tile_seasons(s.gd, tg) / maxf(f, 0.01)
	var cands: Array = []
	for pl in matches:
		if pl.has("tile") and (pl.tile is Array) and (pl.tile as Array).size() >= 2:
			var b_tile := Vector2i(int(pl.tile[0]), int(pl.tile[1]))
			cands.append({"place": pl, "id": str(pl.id), "tile": b_tile, "euclid": Vector2(b_tile - a_tile).length()})
	cands.sort_custom(
		func(x, y):
			return (
				float(x.euclid) < float(y.euclid)
				if not is_equal_approx(float(x.euclid), float(y.euclid))
				else str(x.id) < str(y.id)
			)
	)
	var best_p: Dictionary = {}
	var best_id: String = ""
	var best_seasons: float = INF
	for cand in cands:
		if best_seasons < INF and float(cand.euclid) * min_s_per_tile >= best_seasons - 1e-9:
			break
		var b_tile: Vector2i = cand.tile
		var seasons: float = 0.0
		if b_tile != a_tile:
			var tr: Dictionary = tg.trip(a_tile, b_tile, "ground", f)
			if tr.is_empty():
				continue
			seasons = float(tr.seasons)
		var better: bool = (
			seasons < best_seasons - 1e-9
			or (tie_break_id and is_equal_approx(seasons, best_seasons) and (best_id == "" or str(cand.id) < best_id))
		)
		if better:
			best_seasons = seasons
			best_id = str(cand.id)
			best_p = cand.place
	return {"used_grid": true, "place": best_p}


static func _bfs_nearest_place(s: GameSession, start_id: String, match_pred: Callable) -> Dictionary:
	var seen: Dictionary = {start_id: true}
	var queue: Array = [start_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var pl: Dictionary = s.db.get_record("places", cur)
		if bool(match_pred.call(cur, pl)):
			return pl
		for l in pl.get("links", []):
			var nxt: String = str(l.to)
			if not seen.has(nxt) and _place_known_and_open(s, s.db.get_record("places", nxt)):
				seen[nxt] = true
				queue.append(nxt)
	return {}


## Nearest known, open place where 'mission' finds work, or "" if none is reachable (GL-B05, AC-GL-08).
## Uses [TravelGrid] on continent worlds (exact branch-and-bound by travel seasons) and falls back to
## knowledge- and open-realm-filtered road BFS on off-continent fixtures.
static func nearest_work_place(s: GameSession) -> String:
	if s == null or s.player == null or s.db == null:
		return ""
	var c: Character = s.player
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	var here: Dictionary = s.db.get_record("places", c.location_id)
	var is_work := func(pl: Dictionary) -> bool:
		return (
			bool(pl.get("bounties", false))
			or (not sect.is_empty() and str(sect.get("hq_place_id", "")) == str(pl.get("id", "")))
		)
	var source_places: Array = (
		s.db.all("places")
		if s.knowledge == null
		else s.knowledge.places.keys().map(func(pid): return s.db.get_record("places", str(pid)))
	)
	var matches: Array = []
	for pl in source_places:
		if (
			not pl.is_empty()
			and str(pl.get("id", "")) != c.location_id
			and _place_known_and_open(s, pl)
			and is_work.call(pl)
		):
			matches.append(pl)
	var gres: Dictionary = _nearest_place_via_grid(s, here, matches, true)
	if bool(gres.used_grid):
		return str((gres.place as Dictionary).get("id", ""))
	var found: Dictionary = _bfs_nearest_place(
		s,
		c.location_id,
		func(cur: String, pl: Dictionary) -> bool:
			return cur != c.location_id and _place_known_and_open(s, pl) and is_work.call(pl)
	)
	return str(found.get("id", ""))


## The first destination step from [param from] toward [param to] ("" if unknown, sealed, unreachable, or already there).
## On continent worlds routes directly via [TravelGrid]; off-continent falls back to knowledge-filtered road BFS (GL-B05).
static func next_hop(s: GameSession, from: String, to: String) -> String:
	if s == null or s.db == null or from == to or to == "":
		return ""
	var to_p: Dictionary = s.db.get_record("places", to)
	var from_p: Dictionary = s.db.get_record("places", from)
	if not _place_known_and_open(s, to_p) or from_p.is_empty():
		return ""
	var tg: TravelGrid = TravelGrid.of(s.gd) if s.gd != null else null
	if tg != null and tg.errors.is_empty() and from_p.has("tile") and to_p.has("tile"):
		var a_tile := Vector2i(int(from_p.tile[0]), int(from_p.tile[1]))
		var b_tile := Vector2i(int(to_p.tile[0]), int(to_p.tile[1]))
		if a_tile == b_tile:
			return to
		var sh_hop: StatSheet = s.sheet() if s.player != null else null
		var f: float = Travel.speed_factor(s.gd, sh_hop.total("travel_speed_pct")) if sh_hop != null else 1.0
		return to if not tg.trip(a_tile, b_tile, "ground", f).is_empty() else ""
	# Off-continent fallback: knowledge- & open-realm-filtered road BFS.
	var prev: Dictionary = {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == to:
			break
		for l in s.db.get_record("places", cur).get("links", []):
			var nxt: String = str(l.to)
			if not prev.has(nxt) and _place_known_and_open(s, s.db.get_record("places", nxt)):
				prev[nxt] = cur
				queue.append(nxt)
	if not prev.has(to):
		return ""
	var step: String = to
	while prev[step] != from:
		step = prev[step]
	return step


## True when 'mission' would find work at the player's location.
static func can_work_here(s: GameSession) -> bool:
	if s == null or s.player == null or s.db == null:
		return false
	var c: Character = s.player
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	return bool(place.get("bounties", false)) or (not sect.is_empty() and sect.hq_place_id == c.location_id)


# --- Goal builders ---------------------------------------------------------------------


static func _breakthrough_goals(
	s: GameSession, c: Character, gd: GameData, sh: StatSheet, bottleneck: bool, rem_esc: int = 2
) -> Array:
	if s == null or c == null or gd == null or c.realm_index >= gd.realms().size() - 1:
		return []
	var out: Array = []
	# Progression Edges (#11, AC-GL-19a): co_duyen_left bottleneck nudge for protagonist lives.
	if s.edge and bottleneck:
		var cd_limit: int = ProgressionEdges.co_duyen_limit(gd, c.realm_index)
		var cd_left: int = maxi(0, cd_limit - int(s.co_duyen_used.get(c.realm_index, 0)))
		if cd_left > 0:
			(
				out
				. append(
					_g(
						"co_duyen_nudge",
						"tip",
						"%d / %d fortuitous encounters (cơ duyên) remaining this realm." % [cd_left, cd_limit],
						"explore",
						"Seek fortuitous encounters (cơ duyên)",
						"opportunity",
						true,
						{
							"params": {"left": cd_left, "limit": cd_limit, "realm_index": c.realm_index},
							"icon_key": "co_duyen",
							"target_subject": "co_duyen",
						}
					)
				)
			)
	var next: Dictionary = gd.realm(c.realm_index + 1)
	var tag: String = str(next.entry_requirement.item_tag)
	var pill: Dictionary = best_pill(s, tag)
	var prefix: String = "Bình cảnh! " if bottleneck else "Toward %s: " % next.name
	var sev: String = "urgent" if bottleneck else "goal"
	if not pill.is_empty():
		var chance: float = breakthrough_odds(s).chance * 100.0
		var p_params := {"pill_name": str(pill.name), "next_realm": str(next.name), "chance_pct": chance}
		if bottleneck:
			(
				out
				. append(
					_g(
						"breakthrough",
						"urgent",
						"Bình cảnh reached and you hold %s: break through (%.0f%%)." % [pill.name, chance],
						"breakthrough",
						"Break through to %s (%.0f%%)" % [next.name, chance],
						"warning",
						true,
						{
							"title_key": "alert.breakthrough.ready_title",
							"body_key": "alert.breakthrough.ready_body",
							"params": p_params,
							"target_subject": "breakthrough",
						}
					)
				)
			)
		else:
			(
				out
				. append(
					_g(
						"breakthrough",
						"tip",
						(
							"%s ready for %s (%.0f%% now). Reach the bình cảnh first%s."
							% [pill.name, next.name, chance, _eta(gd, c, progress(s))]
						),
						"",
						"",
						"opportunity",
						true,
						{
							"title_key": "alert.breakthrough.pill_ready_title",
							"body_key": "alert.breakthrough.pill_ready_body",
							"params": p_params,
							"target_subject": "breakthrough",
						}
					)
				)
			)
		return out
	var recipe: Dictionary = recipe_for_tag(gd, tag)
	if recipe.is_empty():
		(
			out
			. append(
				_g(
					"breakthrough",
					sev,
					"%sfind a %s (no known recipe)." % [prefix, tag],
					"",
					"",
					"warning" if bottleneck else "opportunity",
					true,
					{
						"body_key": "alert.breakthrough.no_recipe_body",
						"params": {"tag": tag, "next_realm": str(next.name)},
						"target_window": "alchemy",
					}
				)
			)
		)
		return out
	var parts: Array = []
	var command: String = ""
	var action: String = ""
	var has_ripe_harvest: bool = false
	var plan: Dictionary = s.alchemy.find_ingredients(c, recipe)
	var level: int = c.skill_level(Alchemy.SKILL)
	if level + 1 < int(recipe.min_level):
		parts.append("Đan Đạo %d/%d (craft lesser pills to train)" % [level, int(recipe.min_level)])
	if plan.ok:
		var fuel_cost: int = s.alchemy.fuel(recipe)
		if level + 1 >= int(recipe.min_level):
			if c.linh_thach >= fuel_cost:
				var sc: float = s.alchemy.success_chance(c, sh, recipe).total
				parts.append("craft it now (%.0f%%)" % sc)
				command = "craft %s" % recipe.id
				action = "Craft %s (%.0f%%)" % [recipe.name, sc]
			else:
				parts.append("need %d LT cauldron fuel to craft" % fuel_cost)
	else:
		# Reserve held ripe main herbs exclusively for main-herb entries before companion pools (GL-B04a).
		var reserved: Dictionary = {}
		var ing_list: Array = Array(recipe.get("ingredients", []))
		var statuses: Array = []
		statuses.resize(ing_list.size())
		for want_herb in [true, false]:
			for idx in ing_list.size():
				if Alchemy.is_herb_entry(ing_list[idx]) == want_herb:
					statuses[idx] = ingredient_status(s, c, sh, ing_list[idx], recipe, reserved)
		for st in statuses:
			parts.append(st.text)
			if (
				str(st.get("command", "")).begins_with("harvest ")
				or (bool(st.get("ready", false)) and bool(st.get("at_home_required", false)))
			):
				has_ripe_harvest = true
			if command == "" and st.command != "":
				command = st.command
				action = "%s — for %s" % [st.action, recipe.name]
	var base_chance: float = breakthrough_odds(s).chance * 100.0
	var text: String = "%s%s needs: %s." % [prefix, recipe.name, "; ".join(parts)]
	if bottleneck:
		text += " (Without it: %.0f%%.)" % base_chance
		if command == "":
			command = "breakthrough"
			action = "Attempt the breakthrough without a pill (%.0f%%)" % base_chance
	(
		out
		. append(
			_g(
				"breakthrough",
				sev,
				text,
				command,
				action,
				"warning" if bottleneck else "opportunity",
				true,
				{
					"kind": "field" if has_ripe_harvest else "breakthrough",
					"body_key": "alert.breakthrough.recipe_body",
					"params":
					{
						"recipe_id": str(recipe.id),
						"recipe_name": str(recipe.name),
						"next_realm": str(next.name),
						"bottleneck": bottleneck,
						"base_chance_pct": base_chance,
						"ripe_harvest": has_ripe_harvest
					},
					"icon_key": "herb_plot" if has_ripe_harvest else "breakthrough",
					"target_window": "field" if has_ripe_harvest else "alchemy",
					"target_subject": str(recipe.id),
					"escalate_seasons": rem_esc if has_ripe_harvest else 0,
				}
			)
		)
	)
	return out


## Where one recipe ingredient stands: {text, command, action, ready, have, herb, seed_price, at_home_required, ...}.
## A recipe may need several of a herb, so held, ripening and missing herbs are counted against [code]ing.qty[/code].
## Preserves `have = int(have_e)` (GL-B02), enforces away-from-home Cap #14 symmetry + `#33` Formula 3 `seed_price`
## reporting (GL-B03), and reserves held main/companion herbs without double-counting (GL-B04a).
static func ingredient_status(
	s: GameSession, c: Character, sh: StatSheet, ing: Dictionary, recipe: Dictionary = {}, reserved_ids: Dictionary = {}
) -> Dictionary:
	if s == null or c == null or s.gd == null or s.db == null:
		return {
			"text": "",
			"command": "",
			"action": "",
			"ready": false,
			"have": 0,
			"herb": "",
			"at_home_required": false,
		}
	var gd: GameData = s.gd
	if not Alchemy.is_herb_entry(ing):
		return _element_status(s, c, sh, ing, recipe, reserved_ids)
	var herb_id: String = str(ing.herb)
	var herb: Dictionary = gd.herb(herb_id)
	var hname: String = str(herb.get("name", herb_id))
	var need_age: float = float(ing.min_age)
	var qty: int = int(ing.qty)
	var label: String = "%s ≥%.0fy%s" % [hname, need_age, " x%d" % qty if qty > 1 else ""]
	var can_tend_field_now: bool = (c.location_id == c.home_id) or c.has_capability(14)
	var seed_price: int = int(herb.get("seed_price", 0))
	# Alchemy rule 5: a main herb needs qty herbs of that herb, each at least min_age (no substitution).
	var need_e: float = float(qty)
	var ripe_held: Array = []
	for i in s.db.items_of(c.id):
		if (
			i.kind == "herb"
			and int(i.get("plot", -1)) < 0
			and not reserved_ids.has(str(i.id))
			and i.template == herb_id
			and float(i.age) >= need_age - 1e-9
		):
			ripe_held.append(i)
	ripe_held.sort_custom(
		func(a, b):
			return (
				float(a.age) < float(b.age) or (is_equal_approx(float(a.age), float(b.age)) and str(a.id) < str(b.id))
			)
	)
	var have_e: float = float(ripe_held.size())
	for k in mini(qty, ripe_held.size()):
		reserved_ids[str(ripe_held[k].id)] = true
	var have: int = int(have_e)
	if have_e >= need_e - 1e-9:
		return {
			"text": "%s ✓" % label,
			"command": "",
			"action": "",
			"ready": true,
			"have": have,
			"herb": herb_id,
			"at_home_required": false
		}
	var growing: Array = []
	var planted: Dictionary = s.field.planted(c)
	for p in planted.keys():
		var h: Dictionary = planted[p]
		if h.template != herb_id:
			continue
		if float(h.age) >= need_age:
			return {
				"text":
				"%s ripe in plot %d%s" % [label, int(p), "" if can_tend_field_now else " (return home to harvest)"],
				"command": ("harvest %d" % int(p)) if can_tend_field_now else "",
				"action":
				(
					("Harvest %s (plot %d)" if can_tend_field_now else "Return home to harvest %s (plot %d)")
					% [hname, int(p)]
				),
				"ready": true,
				"have": have,
				"herb": herb_id,
				"at_home_required": not can_tend_field_now,
			}
		growing.append(h)
	if have + growing.size() >= qty:
		var years: float = 0.0
		for h in growing:
			years = maxf(years, s.field.years_until(c, sh, h, need_age))
		return {
			"text": "%s growing (%.1f y left)" % [label, years],
			"command": "",
			"action": "",
			"ready": false,
			"have": have,
			"herb": herb_id,
			"at_home_required": false
		}
	# A young herb in the bag only ages once it is planted.
	var young: Array = s.db.items_of(c.id).filter(
		func(i):
			return (
				i.kind == "herb"
				and int(i.get("plot", -1)) < 0
				and not reserved_ids.has(str(i.id))
				and i.template == herb_id
				and float(i.age) < need_age
			)
	)
	young.sort_custom(func(a, b): return float(a.age) > float(b.age))
	if not young.is_empty():
		var y: Dictionary = young[0]
		var free: bool = s.field.free_plot(c, sh) != -1
		var where: String = (
			"plant it to keep it aging"
			if can_tend_field_now and free
			else ("free a plot and plant it" if can_tend_field_now else "plant it at home")
		)
		return {
			"text": "%s: you hold one aged %.0fy; %s" % [label, float(y.age), where],
			"command": ("plant %s" % y.id) if (can_tend_field_now and free) else "",
			"action": "Plant your %s (%.0fy)" % [hname, float(y.age)],
			"ready": false,
			"have": have,
			"herb": herb_id,
			"seed_price": seed_price,
			"at_home_required": not can_tend_field_now,
		}
	if not growing.is_empty() and s.field.free_plot(c, sh) == -1:
		var total_plots: int = s.field.plot_count(c, sh)
		var used_plots: int = 0
		for p in planted.keys():
			if int(p) >= 0 and int(p) < total_plots:
				used_plots += 1
		var years: float = INF
		for h in growing:
			years = minf(years, s.field.years_until(c, sh, h, need_age))
		return {
			"text":
			(
				"%s growing (%d/%d, %d/%d plots full; %.1f y left)"
				% [label, have + growing.size(), qty, used_plots, total_plots, 0.0 if is_inf(years) else years]
			),
			"command": "",
			"action": "",
			"ready": false,
			"have": have,
			"herb": herb_id,
			"seed_price": seed_price,
			"at_home_required": false,
		}
	var is_bt_recipe: bool = (
		not recipe.is_empty() and str(Dictionary(recipe.get("effect", {})).get("type", "")) == "breakthrough"
	)
	var home_fit: Dictionary = HerbFit.fit(gd, herb, s.db.peek_record("places", c.home_id), s.db)
	var home_fit_val: float = float(home_fit.get("fit", -1.0))
	var poor_home_fit: bool = home_fit_val >= 0.0 and home_fit_val < 0.45
	var at: Dictionary = s.db.peek_record("places", c.location_id)
	# Market (#20, AC-GL-17): never scan Tier-1 market shelves for breakthrough main herbs.
	var sold_here: bool = (
		(not is_bt_recipe)
		and bool(at.get("market", false))
		and s.market.stock(str(at.id)).any(func(i): return i.kind == "herb" and i.template == herb_id)
	)
	var sr_arr: Array = Array(gd.session().field.get("seed_rarity_by_realm", []))
	var max_seed_rarity: int = int(sr_arr[clampi(c.realm_index, 0, sr_arr.size() - 1)]) if not sr_arr.is_empty() else 0
	if not sold_here and (not bool(home_fit.plantable) or poor_home_fit or int(herb.get("rarity", 99)) > max_seed_rarity):
		var ground: Dictionary = herb_ground_for(s, herb_id)
		if not ground.is_empty():
			var fit_reason: String = (
				"it cannot grow at home"
				if not bool(home_fit.plantable)
				else (
					(
						"poor home herb fit (%.0f%% — wait time ~%.1fx longer)"
						% [home_fit_val * 100.0, 1.0 / maxf(home_fit_val, 0.05)]
					)
					if poor_home_fit
					else "no seeds sold"
				)
			)
			return {
				"text": "%s: %s; gather it at %s (a wild herb ground)" % [label, fit_reason, ground.name],
				"command": "explore" if c.location_id == str(ground.id) else "go %s" % ground.id,
				"action": "Gather %s at %s" % [hname, ground.name],
				"ready": false,
				"have": have,
				"herb": herb_id,
				"gather_at": str(ground.id),
				"price": market_price_estimate(s, herb_id),
				"home_fit": home_fit_val,
				"poor_home_fit": poor_home_fit,
			}
	if int(herb.get("rarity", 99)) <= max_seed_rarity and bool(home_fit.plantable):
		var fit_warn: String = (
			(
				" (Warning: poor home herb fit %.0f%% — wait time ~%.1fx longer)"
				% [home_fit_val * 100.0, 1.0 / maxf(home_fit_val, 0.05)]
			)
			if poor_home_fit
			else ""
		)
		return {
			"text": "%s: plant a seed (%d LT)%s" % [label, seed_price, fit_warn],
			"command": ("plant %s" % herb_id) if can_tend_field_now else "",
			"action": "Plant %s (%d LT)" % [hname, seed_price],
			"ready": false,
			"have": have,
			"herb": herb_id,
			"seed_price": seed_price,
			"at_home_required": not can_tend_field_now,
			"home_fit": home_fit_val,
			"poor_home_fit": poor_home_fit,
		}
	# Seeds are not sold or cannot grow at home: for non-breakthrough recipes, check market shelves;
	# breakthrough main herbs are barred from Tier-1 shelves (market.md Rule 4, AC-GL-17).
	if not is_bt_recipe and bool(at.get("market", false)):
		var offers: Array = s.market.stock(at.id).filter(func(i): return i.kind == "herb" and i.template == herb_id)
		offers.sort_custom(func(a, b): return float(a.age) > float(b.age))
		if not offers.is_empty():
			var o: Dictionary = offers[0]
			var price: int = s.market.buy_price(c, sh, o, str(at.id))
			return {
				"text":
				(
					"%s: %d of %d held; this market sells mature ones at %d LT (%d more)"
					% [label, int(have_e), int(need_e), price, int(ceil(need_e - have_e - 1e-9))]
				),
				"command": "buy %s" % o.id if c.linh_thach >= price else "",
				"action": "Buy %s (%d LT)" % [hname, price],
				"ready": false,
				"have": have,
				"herb": herb_id,
				"price": price,
			}
	return {
		"text": "%s: no seeds sold; find one exploring or at auctions" % label,
		"command": "",
		"action": "",
		"ready": false,
		"have": have,
		"herb": herb_id,
		"price": market_price_estimate(s, herb_id)
	}


## An element-value ingredient's status (Alchemy rule 5, GL-B04a): excludes main herbs of [param recipe],
## assigns held herbs greedily (single-element first, highest value first, at most once via [param reserved_ids]),
## and plans the element's basic herb for any remaining shortfall.
static func _element_status(
	s: GameSession, c: Character, sh: StatSheet, ing: Dictionary, recipe: Dictionary = {}, reserved_ids: Dictionary = {}
) -> Dictionary:
	if s == null or c == null or s.gd == null or s.db == null:
		return {"text": "", "command": "", "action": "", "ready": false, "have": 0.0}
	var gd: GameData = s.gd
	var el: String = str(ing.element)
	var need: float = float(ing.value)
	var cands: Array = []
	for i in s.db.items_of(c.id):
		if i.kind != "herb" or int(i.get("plot", -1)) >= 0 or reserved_ids.has(str(i.id)):
			continue
		var tpl: String = str(i.template)
		if not recipe.is_empty() and _is_main_herb_of(recipe, tpl):
			continue
		var els: Array = ItemFactory.herb_elements(gd.herb(tpl))
		if not els.has(el):
			continue
		var val: float = Alchemy.value_at(gd, tpl, float(i.age))
		if val > 0.0:
			cands.append({"id": str(i.id), "el_count": els.size(), "value": val})
	cands.sort_custom(
		func(a, b):
			if int(a.el_count) != int(b.el_count):
				return int(a.el_count) < int(b.el_count)
			return (
				float(a.value) > float(b.value)
				if not is_equal_approx(float(a.value), float(b.value))
				else str(a.id) < str(b.id)
			)
	)
	var have: float = 0.0
	for cand in cands:
		reserved_ids[str(cand.id)] = true
		have += float(cand.value)
		if have >= need - 1e-9:
			break
	var label: String = Alchemy.entry_label(gd, ing)
	if have >= need - 1e-9:
		return {"text": "%s ✓" % label, "command": "", "action": "", "ready": true, "have": have}
	var basic: String = Alchemy.basic_herb(gd, el)
	if basic == "":
		return {
			"text": "%s: %.0f of %.0f held" % [label, have, need],
			"command": "",
			"action": "",
			"ready": false,
			"have": have
		}
	var t: Dictionary = gd.herb(basic)
	var n: int = int(ceil((need - have) / maxf(float(t.get("base_value", 1)), 1e-9) - 1e-9))
	# Already-counted herbs (including held ripe basic herbs) AND any held main herbs of [param recipe]
	# are excluded via [sub_reserved], so [ingredient_status] asks for [maxi(n, 1)] additional basic herbs
	# and never counts a recipe's own main herb toward a companion shortfall (Alchemy rule 11, GL-B04a).
	var sub_reserved: Dictionary = reserved_ids.duplicate()
	if not recipe.is_empty():
		for i in s.db.items_of(c.id):
			if i.kind == "herb" and int(i.get("plot", -1)) < 0 and _is_main_herb_of(recipe, str(i.template)):
				sub_reserved[str(i.id)] = true
	var st: Dictionary = ingredient_status(
		s, c, sh, {"herb": basic, "min_age": float(t.get("mature_years", 1.0)), "qty": maxi(n, 1)}, {}, sub_reserved
	)
	st["text"] = "%s: %.0f of %.0f held; %s" % [label, have, need, str(st.text)]
	st["have"] = have
	return st


## The nearest known, open wild herb ground of [param herb_id] (Travel & Map rule 18, GL-B05, AC-GL-08).
## Uses [TravelGrid] travel time on continent worlds (road-BFS / tile fallback off-continent) and always
## returns a deep copy (`duplicate(true)`), never a live [WorldDB] record.
static func herb_ground_for(s: GameSession, herb_id: String) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.knowledge == null:
		return {}
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	var matches: Array = []
	for pid in s.knowledge.places:
		var p: Dictionary = s.db.get_record("places", str(pid))
		if _place_known_and_open(s, p) and Array(p.get("herb_grounds", [])).any(func(g): return str(g.herb) == herb_id):
			matches.append(p)
	if matches.is_empty():
		return {}
	var gres: Dictionary = _nearest_place_via_grid(s, here, matches, false)
	if bool(gres.used_grid):
		var gp: Dictionary = gres.place
		return gp.duplicate(true) if not gp.is_empty() else {}
	# Off-continent fallback: knowledge-filtered road BFS, else straight-line tile distance.
	var by_id: Dictionary = {}
	for p in matches:
		by_id[str(p.id)] = p
	var bfs_p: Dictionary = _bfs_nearest_place(
		s, s.player.location_id, func(cur: String, _pl: Dictionary) -> bool: return by_id.has(cur)
	)
	if not bfs_p.is_empty():
		return (by_id[str(bfs_p.id)] as Dictionary).duplicate(true)
	var best: Dictionary = {}
	var best_d: int = 1 << 30
	if here.has("tile") and (here.tile is Array) and (here.tile as Array).size() >= 2:
		for p in matches:
			if p.has("tile") and (p.tile is Array) and (p.tile as Array).size() >= 2:
				var d: int = maxi(absi(int(p.tile[0]) - int(here.tile[0])), absi(int(p.tile[1]) - int(here.tile[1])))
				if d < best_d:
					best_d = d
					best = p
	return best.duplicate(true) if not best.is_empty() else {}


## Regional market price estimate for a mature herb (Market #20, AC-GL-17):
## passes explicit regional [param place_id] (defaulting to current market, else nearest known market,
## else current location) into [method Market.buy_price] so distinct regions reflect their local `p_loc`.
static func market_price_estimate(s: GameSession, herb_id: String, place_id: String = "") -> int:
	if s == null or s.player == null or s.gd == null or s.items == null or s.market == null:
		return 0
	var eff_place: String = place_id
	if eff_place == "" and s.db != null:
		if bool(s.db.get_record("places", s.player.location_id).get("market", false)):
			eff_place = s.player.location_id
		else:
			var cands: Array = []
			if s.knowledge != null:
				for pid in s.knowledge.places:
					var pl: Dictionary = s.db.get_record("places", str(pid))
					if _place_known_and_open(s, pl) and bool(pl.get("market", false)):
						cands.append(str(pl.id))
			cands.sort()
			eff_place = str(cands[0]) if not cands.is_empty() else s.player.location_id
	var h: Dictionary = s.items.herb(herb_id, float(s.gd.herb(herb_id).get("mature_years", 1.0)))
	return s.market.buy_price(s.player, s.sheet(), h, eff_place)


static func _field_goals(s: GameSession, c: Character, _gd: GameData, sh: StatSheet) -> Array:
	if s == null or c == null or s.field == null:
		return []
	if c.location_id != c.home_id and not c.has_capability(14):
		return []
	var free: int = s.field.free_plot(c, sh)
	if free == -1:
		return []
	return [
		_g(
			"plot",
			"tip",
			"Plot %d of your linh điền is empty." % free,
			"plant",
			"Plant something (plot %d is empty)" % free,
			"opportunity",
			true,
			{
				"params": {"plot": free},
				"target_subject": str(free),
			}
		)
	]


static func _craft_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	if s == null or c == null or gd == null or s.alchemy == null:
		return []
	var ready: Array = []
	for r in gd.recipes():
		if (
			str(r.effect.type) == "breakthrough"
			or c.skill_level(Alchemy.SKILL) + 1 < int(r.min_level)
			or c.linh_thach < s.alchemy.fuel(r)
		):
			continue
		if s.alchemy.find_ingredients(c, r).ok:
			ready.append(
				{
					"recipe_id": str(r.id),
					"recipe_name": str(r.name),
					"chance_pct": s.alchemy.success_chance(c, sh, r).total,
				}
			)
	if ready.is_empty():
		return []
	if ready.size() == 1:
		var one: Dictionary = ready[0]
		return [
			_g(
				"craft_" + str(one.recipe_id),
				"tip",
				"You can craft %s (%.0f%%)." % [str(one.recipe_name), float(one.chance_pct)],
				"craft %s" % str(one.recipe_id),
				"Craft %s (%.0f%%)" % [str(one.recipe_name), float(one.chance_pct)],
				"opportunity",
				true,
				{
					"title_key": "alert.craft.title",
					"body_key": "alert.craft.body",
					"params": one,
					"target_subject": str(one.recipe_id),
				}
			)
		]
	var preview_names: PackedStringArray = []
	for i in mini(2, ready.size()):
		preview_names.append(str((ready[i] as Dictionary).recipe_name))
	var suffix: String = (", +%d more" % (ready.size() - 2)) if ready.size() > 2 else ""
	var top: Dictionary = ready[0]
	return [
		_g(
			"craft_group",
			"tip",
			"%d pills ready to craft (%s%s)." % [ready.size(), ", ".join(preview_names), suffix],
			"craft %s" % str(top.recipe_id),
			"Craft pills (%d ready)…" % ready.size(),
			"opportunity",
			true,
			{
				"title_key": "alert.craft_group.title",
				"body_key": "alert.craft_group.body",
				"params":
				{
					"count": ready.size(),
					"recipes": ready,
					"top_recipe_id": str(top.recipe_id),
					"top_recipe_name": str(top.recipe_name),
				},
				"target_subject": str(top.recipe_id),
			}
		)
	]


static func _gear_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null or s.db == null:
		return out
	var equip_ready: Array = []
	var natal_cand: Dictionary = {}
	var cf_idx: int = gd.realm_index("ket_dan")
	if cf_idx < 0:
		cf_idx = 2
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) != "artifact":
			continue
		if c.realm_index >= cf_idx and c.natal_item_id == "" and natal_cand.is_empty():
			# Refining (#16, Rule 9, AC-GL-20b): exclude pure 0/0 jewellery (nhan/ngoc_boi with attack <= 0 and defense <= 0).
			var b_id: String = str(it.get("base", it.get("template", "")))
			if (
				(float(it.get("attack", 0.0)) > 0.0 or float(it.get("defense", 0.0)) > 0.0)
				and b_id != "nhan"
				and b_id != "ngoc_boi"
			):
				natal_cand = it
		if c.equipped.has(it.id):
			continue
		var slot: String = EquipSlots.slot_for(c, gd, s.db, sh, it)
		if slot == "":
			continue
		var where: String = "a free extra slot" if slot == EquipSlots.EXTRA else "your empty %s slot" % slot
		equip_ready.append({"item_id": str(it.id), "item_name": str(it.name), "slot": slot, "where": where})
	if equip_ready.size() == 1:
		var one_it: Dictionary = equip_ready[0]
		(
			out
			. append(
				_g(
					"equip_" + str(one_it.item_id),
					"tip",
					"%s is unused and fits %s." % [str(one_it.item_name), str(one_it.where)],
					"equip %s" % str(one_it.item_id),
					"Equip %s" % str(one_it.item_name),
					"opportunity",
					true,
					{
						"title_key": "alert.equip.title",
						"body_key": "alert.equip.body",
						"params": {"item_id": str(one_it.item_id), "item_name": str(one_it.item_name), "slot": str(one_it.slot)},
						"target_subject": str(one_it.item_id),
					}
				)
			)
		)
	elif equip_ready.size() >= 2:
		var eq_names: PackedStringArray = []
		for i in mini(2, equip_ready.size()):
			eq_names.append(str((equip_ready[i] as Dictionary).item_name))
		var eq_suf: String = (", +%d more" % (equip_ready.size() - 2)) if equip_ready.size() > 2 else ""
		var top_eq: Dictionary = equip_ready[0]
		(
			out
			. append(
				_g(
					"equip_group",
					"tip",
					"%d unused artifacts fit open slots (%s%s)." % [equip_ready.size(), ", ".join(eq_names), eq_suf],
					"inv",
					"Equip unused gear (%d)…" % equip_ready.size(),
					"opportunity",
					true,
					{
						"title_key": "alert.equip_group.title",
						"body_key": "alert.equip_group.body",
						"params":
						{
							"count": equip_ready.size(),
							"items": equip_ready,
							"top_item_id": str(top_eq.item_id),
							"top_item_name": str(top_eq.item_name),
						},
						"target_subject": str(top_eq.item_id),
					}
				)
			)
		)
	if not natal_cand.is_empty():
		var nname: String = str(natal_cand.get("name", natal_cand.id))
		(
			out
			. append(
				_g(
					"natal_unattuned",
					"goal",
					"Core Formation reached with no Natal Treasure attuned: %s is eligible." % nname,
					"inv",
					"Attune Natal Treasure (%s)" % nname,
					"opportunity",
					true,
					{
						"params": {"item_id": str(natal_cand.id), "item_name": nname},
						"target_subject": str(natal_cand.id),
					}
				)
			)
		)
	return out


## Q4b Combat Formation Diagram Preset Alerts (guidance-layer.md Rule 6, AC-GL-16):
## emits `formation_preset_unset`, `formation_preset_invalid`, and `formation_preset_fuel_short`.
static func _formation_preset_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null:
		return out
	var foreseen_p: Dictionary = c.diagram_preset_foreseen
	var ambush_p: Dictionary = c.diagram_preset_ambush
	if foreseen_p.is_empty() and ambush_p.is_empty() and not c.diagram.is_empty():
		foreseen_p = c.diagram
	if c.known_diagrams.is_empty() and foreseen_p.is_empty() and ambush_p.is_empty():
		return out
	var sl: Array = gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7])
	var slots: int = (
		(int(sl[clampi(c.realm_index, 0, sl.size() - 1)]) if not sl.is_empty() else 3)
		+ (int(sh.total("bonus_slots")) if sh != null else 0)
	)
	var eff: float = sh.total("reserve_eff_pct") if sh != null else 0.0
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	var other_res: float = 0.0 if prof == null else float(prof.reserved)
	var skill: int = c.skill_level("tran_phap")
	var has_cap15: bool = c.has_capability(15)

	var legal_known: int = 0
	for kd in c.known_diagrams:
		if kd is Dictionary:
			var krec: Dictionary = Diagrams.record_of(gd, str((kd as Dictionary).get("id", "")))
			if (
				not krec.is_empty()
				and bool(
					(
						Diagrams
						. can_set(
							krec,
							slots,
							other_res,
							eff,
							k.reserve_cap,
							Diagrams.level_eff(
								gd,
								maxi(1, int((kd as Dictionary).get("level", 1))),
								skill,
								has_cap15,
								int(krec.get("max_level", 99))
							)
						)
						. ok
					)
				)
			):
				legal_known += 1

	var unset_slots: Array = []
	if foreseen_p.is_empty():
		unset_slots.append("foreseen")
	if ambush_p.is_empty():
		unset_slots.append("ambush")
	if legal_known >= 1 and not unset_slots.is_empty():
		(
			out
			. append(
				_g(
					"formation_preset_unset",
					"tip",
					"Formation diagram preset unset (%s): assign a known combat diagram." % ", ".join(unset_slots),
					"formation",
					"Set combat formation preset",
					"opportunity",
					true,
					{
						"params": {"slots": unset_slots.duplicate(), "legal_known": legal_known},
						"target_subject": str(unset_slots[0]),
					}
				)
			)
		)

	var invalid_notes: Array = []
	var invalid_slots: Array = []
	var foreseen_valid_rec: Dictionary = {}
	var foreseen_valid_leff: int = 1
	for pair in [["foreseen", foreseen_p], ["ambush", ambush_p]]:
		var slot_name: String = str(pair[0])
		var preset: Dictionary = pair[1] as Dictionary
		if preset.is_empty():
			continue
		var pid: String = str(preset.get("id", ""))
		var rec: Dictionary = Dictionary(preset.get("record", {}))
		if rec.is_empty() and pid != "":
			rec = Diagrams.record_of(gd, pid)
		if not Diagrams.is_preset_owned(s.db, c, preset) or rec.is_empty():
			invalid_slots.append(slot_name)
			invalid_notes.append(
				(
					"%s preset (%s) is no longer owned; fights will fall back to the default line"
					% [slot_name, pid if pid != "" else "diagram"]
				)
			)
			continue
		var l_eff: int = Diagrams.level_eff(
			gd, maxi(1, int(preset.get("level", 1))), skill, has_cap15, int(rec.get("max_level", 99))
		)
		var chk: Dictionary = Diagrams.can_set(rec, slots, other_res, eff, k.reserve_cap, l_eff)
		if not bool(chk.ok):
			invalid_slots.append(slot_name)
			invalid_notes.append(
				(
					"%s preset (%s) invalid (%s); fights will fall back to the default line"
					% [slot_name, str(rec.get("name", rec.get("id", ""))), str(chk.reason)]
				)
			)
			continue
		if slot_name == "foreseen":
			foreseen_valid_rec = rec
			foreseen_valid_leff = l_eff

	if not invalid_slots.is_empty():
		(
			out
			. append(
				_g(
					"formation_preset_invalid",
					"warn",
					"; ".join(invalid_notes) + ".",
					"formation",
					"Fix invalid formation preset",
					"warning",
					true,
					{
						"params": {"slots": invalid_slots.duplicate(), "reasons": invalid_notes.duplicate()},
						"target_subject": str(invalid_slots[0]),
					}
				)
			)
		)
	if not foreseen_valid_rec.is_empty() and bool(foreseen_p.get("lay", true)):
		var fuel_need: int = Diagrams.fuel(
			gd,
			Diagrams.open_count(foreseen_valid_rec, foreseen_valid_leff),
			int(foreseen_valid_rec.get("grade", 0)),
			foreseen_valid_leff,
			c.realm_index
		)
		if c.linh_thach < fuel_need:
			(
				out
				. append(
					_g(
						"formation_preset_fuel_short",
						"tip",
						(
							"Foreseen formation %s lay fuel short (%d/%d LT): will be carried at 70%% until you hold %d LT."
							% [
								str(foreseen_valid_rec.get("name", foreseen_valid_rec.get("id", ""))),
								c.linh_thach,
								fuel_need,
								fuel_need
							]
						),
						"formation",
						"Check formation lay fuel",
						"warning",
						true,
						{
							"params":
							{
								"diagram_id": str(foreseen_valid_rec.get("id", "")),
								"have_lt": c.linh_thach,
								"fuel_lt": fuel_need
							},
							"target_subject": "foreseen",
						}
					)
				)
			)
	return out


## Linh thạch with nothing to do: suggest a Cave Abode grade raise (clamped to `top_grade`, skipped when
## raise is pending), an affordable layer-1 MapWorks work or standing formation (honoring Cap #14 remotely
## for formations while keeping `beast_pen` home-bound), an artifact refine, or a talisman craft.
static func _investment_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if s == null or c == null or gd == null or s.db == null:
		return out
	var at_home: bool = c.location_id == c.home_id
	var mult: int = int(gd.file("session_advisor").invest_affordability_mult)
	var home_qi: Dictionary = Dictionary(s.db.get_record("places", c.home_id).get("qi", {}))
	var rec: Dictionary = CaveAbode.home_rec(home_qi, c.id)
	var max_abode_grade: int = 5
	if gd.registry != null and gd.registry.has_file("cave_abode"):
		var sbg: Array = Array(gd.file("cave_abode").get("slots_by_grade", []))
		if not sbg.is_empty():
			max_abode_grade = sbg.size()
	if (
		at_home
		and not rec.is_empty()
		and int(rec.get("pending", 0)) == 0
		and CaveAbode.used(home_qi, c) >= CaveAbode.slots(gd, CaveAbode.grade_of(rec))
		and CaveAbode.grade_of(rec) < max_abode_grade
	):
		var g: int = CaveAbode.grade_of(rec) + 1
		if CaveAbode.is_abode(rec) and g <= CaveAbode.top_grade(gd, c.realm_index):
			var cost: int = CaveAbode.grade_cost(gd, g, c.realm_index)
			if c.linh_thach >= cost * mult:
				var cur_sl: int = CaveAbode.slots(gd, g - 1)
				var nxt_sl: int = CaveAbode.slots(gd, g)
				(
					out
					. append(
						_g(
							"abode_raise",
							"tip",
							"Your abode's %d slots are full: grade %d gives %d for %d LT." % [cur_sl, g, nxt_sl, cost],
							"abode raise",
							"Raise the abode to grade %d (%d LT)" % [g, cost],
							"opportunity",
							true,
							{
								"params":
								{"current_slots": cur_sl, "target_grade": g, "target_slots": nxt_sl, "cost_lt": cost},
								"target_subject": c.home_id,
							}
						)
					)
				)
		elif not CaveAbode.is_abode(rec) and not bool(rec.get("sect", false)):
			(
				out
				. append(
					_g(
						"residence_up",
						"tip",
						(
							"Your residence's %d slots are full: a grade %d residence, or a cave abode of your own, holds more."
							% [CaveAbode.slots(gd, g - 1), g]
						),
						"residence buy %d" % g,
						"Buy a grade %d residence here" % g,
						"opportunity",
						true,
						{
							"params": {"target_grade": g},
							"target_subject": c.home_id,
						}
					)
				)
			)
	if at_home and not home_qi.is_empty() and not rec.is_empty():
		var w_map: Dictionary = Dictionary(MapWorks.cfg(gd).get("works", {}))
		var mine: Dictionary = Dictionary(home_qi.get("layer1", {}).get(c.id, {}))
		var g_now: int = CaveAbode.grade_of(rec)
		for wid in w_map.keys():
			var wdef: Dictionary = Dictionary(w_map[wid])
			if int(wdef.get("layer", 2)) != 1 or str(wdef.get("stat", "")) == "share":
				continue
			var next_lv: int = int(Dictionary(mine.get(wid, {})).get("level", 0)) + 1
			if (
				(int(wdef.get("max", 0)) > 0 and next_lv > int(wdef.get("max", 0)))
				or not bool(CaveAbode.can_raise(gd, home_qi, c, "w:%s" % str(wid), next_lv, 0).ok)
			):
				continue
			var wcost: Dictionary = MapWorks.cost(gd, str(wid), next_lv, -1)
			var wlt: int = int(round(float(wcost.lt) * CaveAbode.price_mult(gd, g_now, next_lv)))
			if int(wcost.materials) == 0 and wlt > 0 and c.linh_thach >= wlt * mult:
				var wname: String = str(wdef.get("name", wid))
				(
					out
					. append(
						_g(
							"abode_work_suggest",
							"tip",
							"%s level %d can be built at your abode for %d LT." % [wname, next_lv, wlt],
							"work build %s" % str(wid),
							"Build %s level %d (%d LT)" % [wname, next_lv, wlt],
							"opportunity",
							true,
							{
								"params": {"work_id": str(wid), "name": wname, "level": next_lv, "cost_lt": wlt},
								"target_subject": str(wid),
							}
						)
					)
				)
				break
	if at_home or c.has_capability(14):
		for f in s.formations.config().formations:
			var ck: Dictionary = s.formations.can_build(c, f.id)
			if ck.ok and c.linh_thach >= int(ck.cost.lt) * mult:
				var lv: int = s.formations.level(c, f.id) + 1
				(
					out
					. append(
						_g(
							"formation_" + str(f.id),
							"tip",
							(
								"%s level %d: %s for %d LT."
								% [
									f.name,
									lv,
									gd.format_mod(str(f.stat), float(f.per_level) * float(lv)),
									int(ck.cost.lt)
								]
							),
							"formation build %s" % f.id,
							"Raise %s to level %d (%d LT)" % [f.name, lv, int(ck.cost.lt)],
							"opportunity",
							true,
							{
								"title_key": "alert.formation_build.title",
								"body_key": "alert.formation_build.body",
								"params":
								{
									"formation_id": str(f.id),
									"name": str(f.name),
									"level": lv,
									"cost_lt": int(ck.cost.lt)
								},
								"target_window": "abode",
								"target_subject": str(f.id),
							}
						)
					)
				)
				break
	var tier: int = c.realm_index
	for b in gd.artifacts_file().bases:
		var rk: Dictionary = s.refinery.check(c, b.id, tier)
		if rk.ok and c.linh_thach >= int(rk.fuel) * mult:
			var tname: String = str(gd.artifact_tier(tier).name)
			(
				out
				. append(
					_g(
						"refine",
						"tip",
						(
							"You can refine a %s (%.0f%%, fuel from %d LT)."
							% [tname, s.refinery.success_chance(c, sh, tier).total, int(rk.fuel)]
						),
						"refine",
						"Refine a %s…" % tname,
						"opportunity",
						true,
						{
							"params": {"tier": tier, "fuel_lt": int(rk.fuel)},
							"target_subject": str(b.id),
						}
					)
				)
			)
			break
	if s.talismans != null:
		var tal_count: int = 0
		for it in s.db.items_of(c.id):
			if str(it.get("kind", "")) == "talisman":
				tal_count += maxi(1, int(it.get("qty", 1)))
		if tal_count == 0:
			var tal_prev: Dictionary = _Focus._talisman_focus_preview(s, c, gd, sh, {})
			var base_ink: int = int(tal_prev.get("ink", 0))
			var unlocked_n: int = int(Dictionary(tal_prev.get("exp_gain", {})).get("unlocked_templates", 0))
			if unlocked_n > 0 and base_ink > 0 and c.linh_thach >= base_ink * mult:
				(
					out
					. append(
						_g(
							"talisman_low",
							"tip",
							"You carry no talismans; draw a talisman (ink from %d LT)." % base_ink,
							"talisman",
							"Draw talismans…",
							"opportunity",
							true,
							{
								"params":
								{
									"count": 0,
									"ink_lt": base_ink,
									"unlocked_templates": unlocked_n,
									"patterns": c.known_talisman_patterns.size()
								},
								"icon_key": "talisman",
								"target_subject": "talisman",
							}
						)
					)
				)
	return out


# --- Helpers ---------------------------------------------------------------------------


## The best-quality pill the player owns with this breakthrough tag, or {}.
static func best_pill(s: GameSession, tag: String) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.gd == null:
		return {}
	var pill: Dictionary = {}
	for it in s.db.items_of(s.player.id):
		if it.kind == "pill" and str(s.gd.recipe(str(it.template)).effect.get("tag", "")) == tag:
			if pill.is_empty() or int(it.quality) > int(pill.quality):
				pill = it
	return pill.duplicate(true)  # a copy, never the live record (ADR-0006 decision 3)


## The recipe whose effect carries [param tag], or {}.
static func recipe_for_tag(gd: GameData, tag: String) -> Dictionary:
	return _PlantPlan.recipe_for_tag(gd, tag)


static func _eta(gd: GameData, c: Character, prog: Dictionary) -> String:
	var levels_left: int = Ladder.band(gd, c.realm_index)[1] - c.level
	return "" if (levels_left <= 0 or int(prog.seasons_to_stage) < 0) else " (%d levels to go)" % levels_left


static func _stat_name(gd: GameData, stat: String) -> String:
	for def in gd.thien_phu_defs():
		if def.id == stat:
			return str(def.name)
	return stat


static func _short(text: String, max_chars: int) -> String:
	var cut: int = text.find(". ")
	var t: String = text if cut == -1 else text.substr(0, cut)
	return t if t.length() <= max_chars else t.substr(0, max_chars - 1) + "…"


static func _g(
	id: String,
	severity: String,
	text: String,
	command: String,
	action: String = "",
	group: String = "",
	snoozable: Variant = null,
	extra: Dictionary = {}
) -> Dictionary:
	var eff_group: String = group if group != "" else ("warning" if severity in ["urgent", "warn"] else "opportunity")
	var base_id: String = id.get_slice(":", 0)
	var def_kind: String = _default_alert_kind(base_id)
	var rec := {
		"id": id,
		"kind": def_kind,
		"group": eff_group,
		"severity": severity,
		"title_key": "alert.%s.title" % base_id,
		"body_key": "alert.%s.body" % base_id,
		"params": {},
		"icon_key": _default_alert_icon(def_kind),
		"target_window": _default_alert_window(def_kind),
		"target_subject": id.substr(base_id.length() + 1) if id.contains(":") else "",
		"snoozable": (eff_group != "blocking") if snoozable == null else bool(snoozable),
		"escalate_seasons": 0,
		"cli_command": command,
		"text": text,
		"command": command,
		"action": action,
	}
	for k in extra.keys():
		rec[k] = extra[k]
	rec["cli_command"] = str(rec.get("cli_command", command))
	rec["command"] = rec["cli_command"]
	return rec


static func _default_alert_kind(base_id: String) -> String:
	if base_id in ["succession", "perk_pick", "way_glimpse", "event", "mercy"]:
		return "modal"
	if base_id == "lifespan":
		return "lifespan"
	if base_id == "khi_huyet":
		return "health"
	if base_id == "dan_doc":
		return "toxicity"
	if base_id in ["tam_ma", "pre_ns_tam_ma"]:
		return "heart_demon"
	if base_id in ["breakthrough", "brews", "co_duyen_nudge"]:
		return "breakthrough"
	if base_id == "plot":
		return "field"
	if base_id.begins_with("craft_"):
		return "alchemy"
	if base_id.begins_with("abode") or base_id == "residence_up":
		return "abode"
	if base_id.begins_with("auction_"):
		return "market_auction"
	if base_id == "claim_box":
		return "claim_box"
	if base_id.begins_with("beast") or base_id.begins_with("colony") or base_id == "swarm_overload":
		return "companion"
	if base_id.begins_with("formation"):
		return "formation"
	if base_id == "tree":
		return "dao_do"
	if base_id.begins_with("dao_"):
		return "dao"
	if base_id.begins_with("tribulation"):
		return "tribulation"
	if base_id.begins_with("sect_"):
		return "sect"
	if base_id.begins_with("quest_"):
		return "quest"
	if (
		base_id.begins_with("equip_")
		or base_id.begins_with("treasure_")
		or base_id in ["natal_unattuned", "refine", "talisman_low"]
	):
		return "gear"
	if base_id == "combat_low_zero_qi_ehp":
		return "combat"
	return "money" if base_id == "money" else "technique"


static func _default_alert_icon(kind: String) -> String:
	return str(_ALERT_ICON_BY_KIND.get(kind, "character"))


static func _default_alert_window(kind: String) -> String:
	return str(_ALERT_WINDOW_BY_KIND.get(kind, ""))


# --- Focus Previews & 5-Tier Risk Bands (Rule 7, Formula F4, AC-GL-22, AC-GL-23) -------


static func _focus_deps() -> Dictionary:
	return {
		"breakthrough_odds": Callable(Advisor, "breakthrough_odds"),
		"can_work_here": Callable(Advisor, "can_work_here"),
		"place_known_and_open": Callable(Advisor, "_place_known_and_open"),
		"peek_rating": Callable(Advisor, "_peek_rating"),
		"qualitative_combat_band": Callable(Advisor, "_qualitative_combat_band"),
		"parse_fight_situation": Callable(Advisor, "_parse_fight_situation"),
	}


## Formula F4 5-tier Focus Risk Band classification (`none / low / medium / high / can_kill`).
static func classify_focus_risk(
	danger: int, encounter_chance: float, e_qual: float = -1.0, lethal_chance: float = 0.0, cfg: Dictionary = {}
) -> Dictionary:
	return _Focus.classify_focus_risk(danger, encounter_chance, e_qual, lethal_chance, cfg)


## Builds a shared read-only snapshot of session state for batch [method focus_preview] evaluation.
static func _build_focus_shared_ctx(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	return _Focus.build_focus_shared_ctx(s, _focus_deps())


## Deterministic, `_read_cache`-memoized, O(1) Focus Preview for any of the 10 legal Season Focuses.
## Strictly read-only: 0 WorldDB writes, 0 session.rng draws, 0 trial fights, 0 secret-tile leaks.
static func focus_preview(s: GameSession, focus: String, params: Dictionary = {}) -> Dictionary:
	return _Focus.focus_preview(s, focus, params, _focus_deps())


static func _focus_preview_impl(s: GameSession, focus: String, params: Dictionary, shared: Dictionary) -> Dictionary:
	return _Focus.focus_preview_impl(s, focus, params, shared, _focus_deps())


static func _focus_params_hash(params: Dictionary) -> String:
	return _Focus.focus_params_hash(params)


# --- Q3b Contextual Onboarding Hints (Rule 10, Formula F7, AC-GL-24) -------------------


## Returns deep-copied metadata for the 8 canonical Q3b contextual onboarding hints, or all 14 hints
## (including the 6 Wave A-C polish hints) when [param include_extended] is true.
static func onboarding_hint_defs(include_extended: bool = false) -> Array:
	return _Focus.onboarding_hint_defs(include_extended)


## Returns deep-copied metadata for all 14 contextual onboarding hints (8 canonical Q3b + 6 Wave A-C).
static func all_onboarding_hint_defs() -> Array:
	return _Focus.all_onboarding_hint_defs()


## Evaluates whether the first-use trigger for contextual hint [param hint_id] is active right now
## (guidance-layer.md Rule 10, AC-GL-24). Pure read-only (0 DB writes, 0 RNG draws, 0 UI imports).
static func onboarding_trigger_active(s: GameSession, hint_id: String, ui_context: Dictionary = {}) -> bool:
	if s != null and s.player == null:
		return false
	return _Focus.onboarding_trigger_active(s, hint_id, ui_context, _focus_deps())


## Returns deep copies of all contextual onboarding hints whose first-use trigger is currently active.
static func active_onboarding_hints(s: GameSession, ui_context: Dictionary = {}) -> Array:
	if s != null and s.player == null:
		return []
	return _Focus.active_onboarding_hints(s, ui_context, _focus_deps())
