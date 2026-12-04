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
const RISK_BANDS := ["none", "low", "medium", "high", "can_kill"]
const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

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


## Formula F1 Z1a slot capacity from available width [param w_z1a], [param compact], and `ui_hud.json` knobs.
static func z1a_slot_cap(w_z1a: float, compact: bool, hud_cfg: Dictionary = {}) -> int:
	var max_eff: int = int(hud_cfg.get("alerts_shown_max_compact", 4)) if compact else int(hud_cfg.get("alerts_shown_max", 8))
	var icon_w: float = maxf(1.0, float(hud_cfg.get("alert_icon_w", 40.0)))
	var gap: float = maxf(0.0, float(hud_cfg.get("alert_row_gap", 6.0)))
	if w_z1a <= 0.0:
		return 0
	var fit: int = int(floor((w_z1a + gap) / (icon_w + gap)))
	return maxi(0, mini(max_eff, fit))


## Formula F1 Z1a overflow folding (guidance-layer.md Rule 3, F1, AC-GL-29).
## Safe at `slot_cap = 0`: blocking alerts fold into `"+|B| !"` and are never silently dropped.
static func fold_z1a_alerts(sorted_alerts: Array, slot_cap: int) -> Dictionary:
	var cap: int = maxi(0, slot_cap)
	var blocking: Array = []
	var non_blocking: Array = []
	for raw_a in sorted_alerts:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		if str(a.get("group", "opportunity")) == "blocking":
			blocking.append(a)
		else:
			non_blocking.append(a)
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
	var kind: String = str(alert.get("kind", ""))
	if str(alert.get("group", "")) != "blocking" and bool(muted_kinds.get(kind, false)):
		return false
	return true


## Filters [param alerts_list] to currently escalated alerts for HUD Z5 `Check focus` stops.
static func escalated_alerts(alerts_list: Array, ignored_by_id: Dictionary, muted_kinds: Dictionary = {}) -> Array:
	var out: Array = []
	for raw_a in alerts_list:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var ig: int = int(ignored_by_id.get(aid, 0))
		if is_alert_escalated(a, ig, muted_kinds):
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
	var warn_share: float = float(cfg.get("lifespan_warn_share", 0.10))
	var urgent_share: float = float(cfg.get("lifespan_urgent_share", 0.03))
	var urgent_years: float = float(cfg.get("lifespan_urgent_years", 5.0))
	if share <= urgent_share + 1e-9 or left <= urgent_years + 1e-9:
		return "urgent"
	if share <= warn_share + 1e-9:
		return "warn"
	return "none"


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
	if s == null or s.player == null:
		return out
	var c: Character = s.player
	var is_dead: bool = s.life_over or s.playthrough_status == KarmicRules.STATUS_SUCCESSION or s.playthrough_status == KarmicRules.STATUS_ENDED or not c.alive
	if is_dead:
		if s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
			out.append(_g("succession", "urgent", "This life has ended. Choose an heir, rebirth, or end the playthrough.", "succession", "Inspect succession", "blocking", false, {
				"kind": "modal", "title_key": "alert.succession.title", "body_key": "alert.succession.body",
				"icon_key": "succession", "target_window": "succession", "target_subject": "", "escalate_seasons": 0,
			}))
		return out
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file("session_advisor")
	var rem_esc: int = int(cfg.get("reminder_escalate_seasons", 2))
	# Blocking modal alerts in strict GameSession._guard() precedence order (Rule 11, ADR-0016):
	# 1. pending_perk_offer -> 2. pending_way_glimpse -> 3. pending_event -> 4. pending_mercy
	if not s.pending_perk_offer.is_empty():
		var first_perk: String = str(s.pending_perk_offer[0])
		out.append(_g("perk_pick", "urgent", "A Destiny Perk (Thiên mệnh) offer is waiting for your choice.", "commit_perk %s" % first_perk, "Choose your Destiny Perk", "blocking", false, {
			"kind": "modal", "title_key": "alert.perk_pick.title", "body_key": "alert.perk_pick.body",
			"params": {"first_perk": first_perk, "count": s.pending_perk_offer.size()},
			"icon_key": "perk", "target_window": "character", "target_subject": first_perk, "escalate_seasons": 0,
		}))
	if s.has_pending_way_glimpse():
		var offer_arr: Array = Array(s.pending_way_glimpse.get("offer", []))
		var first_way: String = str(offer_arr[0]) if not offer_arr.is_empty() else ""
		out.append(_g("way_glimpse", "urgent", "A Way Glimpse (Ngộ Đạo) offer is waiting for your choice.", "way_pick %s" % first_way, "Choose your Way", "blocking", false, {
			"kind": "modal", "title_key": "alert.way_glimpse.title", "body_key": "alert.way_glimpse.body",
			"params": {"first_way": first_way, "count": offer_arr.size(), "realm": int(s.pending_way_glimpse.get("realm", c.realm_index))},
			"icon_key": "dao", "target_window": "dao_do", "target_subject": first_way, "escalate_seasons": 0,
		}))
	if s.has_pending_event():
		var ev_title: String = str(s.pending_event.get("title", "event"))
		out.append(_g("event", "urgent", "An event is waiting: %s" % ev_title, "event", "Answer the event", "blocking", false, {
			"kind": "modal", "title_key": "alert.event.title", "body_key": "alert.event.body",
			"params": {"title": ev_title},
			"icon_key": "alert_event", "target_window": "event", "target_subject": str(s.pending_event.get("id", "")), "escalate_seasons": 0,
		}))
	if s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_name: String = str(s.db.get_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
		out.append(_g("mercy", "urgent", "Decide the fate of %s (spare or kill)." % m_name, "mercy spare", "Decide fate of %s" % m_name, "blocking", false, {
			"kind": "modal", "title_key": "alert.mercy.title", "body_key": "alert.mercy.body",
			"params": {"target_id": m_tid, "target_name": m_name},
			"icon_key": "mercy", "target_window": "event", "target_subject": m_tid, "escalate_seasons": 0,
		}))
	# Non-blocking pending_tribulation_reward (Rule 11.5): opportunity / goal without suppressing normal actions.
	if not s.pending_tribulation_reward.is_empty():
		out.append(_g("tribulation_reward", "goal", "Heavenly Tribulation survival reward awaits: claim your reward.", "tribulation reward", "Claim Heavenly Tribulation reward", "opportunity", true, {
			"kind": "tribulation", "title_key": "alert.tribulation_reward.title", "body_key": "alert.tribulation_reward.body",
			"icon_key": "tribulation", "target_window": "tribulation", "target_subject": str(s.pending_tribulation_reward.get("step_id", "")), "escalate_seasons": 0,
		}))

	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var left: float = maxf(0.0, life - c.age)
	var bottleneck: bool = CultivationRules.at_bottleneck(c, gd)
	var life_sev: String = lifespan_severity(c.age, life, cfg)
	if life_sev != "none":
		out.append(_g("lifespan", life_sev, "Thọ nguyên: %.1f years left (dies at %d). Only a breakthrough or a life-extending pill adds years." % [left, int(life)], "breakthrough" if bottleneck else "", "", "warning", life_sev != "urgent", {
			"kind": "lifespan", "title_key": "alert.lifespan.title", "body_key": "alert.lifespan.body",
			"params": {"left_y": left, "cap_y": int(life), "severity": life_sev},
			"icon_key": "hourglass", "target_window": "character", "target_subject": "", "escalate_seasons": 0,
		}))
	if c.vitality * 100.0 < float(cfg.khi_huyet_warning_pct):
		var kh_pct: int = int(c.vitality * 100.0)
		out.append(_g("khi_huyet", "warn", "Khí huyết %d%%: you are wounded and weaker in fights. Rest (cultivate) before exploring." % kh_pct, "cul %d" % int(cfg.menu.cultivate_seasons), "Rest and cultivate a year", "warning", true, {
			"kind": "health", "title_key": "alert.khi_huyet.title", "body_key": "alert.khi_huyet.body",
			"params": {"pct": kh_pct},
			"icon_key": "heart", "target_window": "character", "target_subject": "", "escalate_seasons": 0,
		}))
	# Character Stats (#7, AC-CS-50): honor dan_doc_no_penalty & true toxicity_effect_divisor (never raw int(c.dan_doc)).
	if c.dan_doc >= float(cfg.dan_doc_warning) and not sh.has_flag("dan_doc_no_penalty"):
		var tox_div: float = maxf(1.0, float(gd.session().pill.get("toxicity_effect_divisor", 100.0)))
		var cut_pct: int = roundi(clampf(c.dan_doc / tox_div * 100.0, 0.0, 100.0))
		out.append(_g("dan_doc", "warn", "Đan độc %.0f: pills work %d%% worse until it fades." % [c.dan_doc, cut_pct], "", "", "warning", true, {
			"kind": "toxicity", "title_key": "alert.dan_doc.title", "body_key": "alert.dan_doc.body",
			"params": {"dan_doc": c.dan_doc, "cut_pct": cut_pct},
			"icon_key": "pill_tox", "target_window": "character", "target_subject": "", "escalate_seasons": 0,
		}))
	if c.tam_ma >= float(cfg.tam_ma_warning):
		var bl_pct: float = CultivationRules.backlash_chance(c, gd, sh).total
		out.append(_g("tam_ma", "warn", "Tâm ma %.0f: a breakthrough now risks tẩu hỏa nhập ma (%.0f%%)." % [c.tam_ma, bl_pct], "", "", "warning", true, {
			"kind": "heart_demon", "title_key": "alert.tam_ma.title", "body_key": "alert.tam_ma.body",
			"params": {"tam_ma": c.tam_ma, "backlash_pct": bl_pct},
			"icon_key": "heart_demon", "target_window": "character", "target_subject": "", "escalate_seasons": 0,
		}))
	# Character Stats (#7, AC-CS-50): pre-Nascent Soul (Core Formation, r == 2) heart demon warning iff strictly > 20.0.
	if c.realm_index == 2:
		var bt_rules: Dictionary = gd.breakthrough_rules()
		var fail_gain: float = float(bt_rules.get("failure_tam_ma_gain", 15.0))
		var resist_m: float = CharacterRules.resist_factor(gd, sh.total("tam_ma_resist_pct"))
		var projected_tm: float = c.tam_ma + fail_gain * resist_m
		if projected_tm > 20.0 + 1e-9:
			out.append(_g("pre_ns_tam_ma", "warn", "Pre-Nascent Soul heart demon risk: a failed breakthrough raises tâm ma to %.1f (> 20.0)." % projected_tm, "", "", "warning", true, {
				"kind": "heart_demon", "title_key": "alert.pre_ns_tam_ma.title", "body_key": "alert.pre_ns_tam_ma.body",
				"params": {"tam_ma": c.tam_ma, "projected_tam_ma": projected_tm, "threshold": 20.0},
				"icon_key": "heart_demon", "target_window": "character", "target_subject": "tam_ma", "escalate_seasons": 0,
			}))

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
		out.append(_g("tree", "goal", "%d Đạo Đồ point(s) to spend." % c.tree_points, "tree", "Spend %d Đạo Đồ point(s)" % c.tree_points, "opportunity", true, {
			"kind": "dao_do", "title_key": "alert.tree.title", "body_key": "alert.tree.body",
			"params": {"points": c.tree_points},
			"icon_key": "dao_do", "target_window": "dao_do", "target_subject": "", "escalate_seasons": 0,
		}))
	out.append_array(_field_goals(s, c, gd, sh))
	out.append_array(_craft_goals(s, c, gd, sh))
	out.append_array(_gear_goals(s, c, gd, sh))
	out.append_array(_formation_preset_goals(s, c, gd, sh))
	for it in s.db.items_of(c.id):
		if it.kind == "treasure":
			out.append(_g("treasure_" + str(it.id), "goal", "You hold %s. Using it changes your linh căn for good." % it.name, "use %s" % it.id, "Use %s" % it.name, "opportunity", true, {
				"kind": "gear", "title_key": "alert.treasure.title", "body_key": "alert.treasure.body",
				"params": {"item_id": str(it.id), "item_name": str(it.name)},
				"icon_key": "artifact", "target_window": "inventory", "target_subject": str(it.id), "escalate_seasons": 0,
			}))
	out.append_array(_investment_goals(s, c, gd, sh))
	if c.linh_thach < int(cfg.low_linh_thach):
		if can_work_here(s):
			out.append(_g("money", "tip", "Only %d linh thạch. Missions and bounties pay." % c.linh_thach, "mission", "Earn linh thạch (mission / bounty)", "opportunity", true, {
				"kind": "money", "title_key": "alert.money.title", "body_key": "alert.money.body",
				"params": {"linh_thach": c.linh_thach},
				"icon_key": "spirit_stone", "target_window": "quests", "target_subject": "", "escalate_seasons": 0,
			}))
		else:
			var work: String = nearest_work_place(s)
			var hop: String = next_hop(s, c.location_id, work)
			var wname: String = str(s.db.get_record("places", work).get("name", work))
			out.append(_g("money", "tip", "Only %d linh thạch, and no work here. %s has bounties." % [c.linh_thach, wname] if work != "" else "Only %d linh thạch; no bounties anywhere near." % c.linh_thach,
				("go %s" % hop) if hop != "" else "", "Travel toward %s for bounty work" % wname, "opportunity", true, {
					"kind": "money", "title_key": "alert.money.title", "body_key": "alert.money.away_body",
					"params": {"linh_thach": c.linh_thach, "place_id": work, "place_name": wname},
					"icon_key": "spirit_stone", "target_window": "", "target_subject": work, "escalate_seasons": 0,
				}))

	# Formula F1 exact deterministic sort: (G(group), S(severity), reg_index).
	var indexed: Array = []
	for i in out.size():
		indexed.append([out[i], i])
	indexed.sort_custom(func(a, b):
		var ga: int = int(GROUP_ORDER.get(str(a[0].get("group", "opportunity")), 2))
		var gb: int = int(GROUP_ORDER.get(str(b[0].get("group", "opportunity")), 2))
		if ga != gb:
			return ga < gb
		var sa: int = int(SEVERITY_ORDER.get(str(a[0].get("severity", "tip")), 3))
		var sb: int = int(SEVERITY_ORDER.get(str(b[0].get("severity", "tip")), 3))
		if sa != sb:
			return sa < sb
		return int(a[1]) < int(b[1]))
	return indexed.map(func(x): return x[0])


## Pure-peek v2 seasonal companion upkeep summary computed from `creatures_linh_thu.json` and
## `creatures_linh_trung.json` (Spirit Beasts Rule 2; replaces retired v1 `feed_cost` / `feed_lt_by_realm`).
## Returns safe zero defaults on empty rosters or null session/player.
static func companion_seasonal_upkeep(s: GameSession) -> Dictionary:
	var out := {
		"beast_feed_lt": 0,
		"colony_feed_lt": 0,
		"total_feed_lt": 0,
		"colony_diet_value": 0,
	}
	if s == null or s.player == null or s.gd == null or s.db == null:
		return out
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(s.gd, s.db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(s.gd, s.db)
	var b_total: int = 0
	for raw_b in bk.owned(c):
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
		if mode == "dormant" or bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
			continue
		var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
		if mode == "maintain":
			c_total += maxi(0, ck.maintain_feed(c, col) - prepaid)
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
static func _companion_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet, cfg: Dictionary, rem_esc: int = 2) -> Array:
	var out: Array = []
	if s.beasts != null:
		var bcfg: Dictionary = s.beasts.config()
		var max_stage: int = int(bcfg.get("max_stage", 3))
		var loy_warn_default: int = int(cfg.get("beast_loyalty_warning", 40))
		for raw_b in s.beasts.owned(c):
			var b: Dictionary = raw_b as Dictionary
			var bid: String = str(b.get("id", ""))
			var bname: String = str(b.get("nickname", ""))
			if bname == "":
				bname = str(b.get("name", bid if bid != "" else "Linh thú"))
			var inj: int = int(b.get("injured_seasons", 0))
			if inj > 0:
				out.append(_g(
					"beast_injured:" + bid,
					"warn",
					"%s is injured (%d season(s) remaining) and cannot deploy." % [bname, inj],
					"beasts",
					"Check injured %s" % bname,
					"warning",
					true,
					{
						"kind": "companion",
						"title_key": "alert.beast_injured.title",
						"body_key": "alert.beast_injured.body",
						"params": {"beast_id": bid, "name": bname, "seasons": inj},
						"icon_key": "beast_paw",
						"target_window": "beasts",
						"target_subject": bid,
						"escalate_seasons": 0,
					}
				))
			var loy: int = int(b.get("loyalty", 0))
			var cross_realm: bool = int(b.get("realm_index", 0)) > c.realm_index
			var loy_thresh: int = maxi(BeastKeeper.loyalty_min_for(gd, c.realm_index, b), loy_warn_default) if cross_realm else loy_warn_default
			var bill: int = 0 if bool(b.get("hatched_this_season", false)) else s.beasts.beast_feed_season(c, b)
			var unpaid_risk: bool = (bill > 0 and c.linh_thach < bill) or int(b.get("unpaid_seasons", 0)) > 0
			if loy < loy_thresh or unpaid_risk:
				out.append(_g(
					"beast_unfed:" + bid,
					"warn",
					"%s is hungry or restless (loyalty %d); seasonal upkeep %d LT." % [bname, loy, bill],
					"beasts",
					"Tend %s" % bname,
					"warning",
					true,
					{
						"kind": "companion",
						"title_key": "alert.beast_unfed.title",
						"body_key": "alert.beast_unfed.body",
						"params": {"beast_id": bid, "name": bname, "loyalty": loy, "threshold": loy_thresh, "feed_lt": bill},
						"icon_key": "beast_paw",
						"target_window": "beasts",
						"target_subject": bid,
						"escalate_seasons": rem_esc,
					}
				))
			var max_r: int = s.beasts.max_allowed_realm_for(c, bid, b)
			if int(b.get("stage", 0)) >= max_stage and int(b.get("realm_index", 0)) < max_r:
				out.append(_g(
					"beast_advance:" + bid,
					"goal",
					"%s is at peak stage and ready to advance to the next realm." % bname,
					"beasts",
					"Advance %s" % bname,
					"opportunity",
					true,
					{
						"kind": "companion",
						"title_key": "alert.beast_advance.title",
						"body_key": "alert.beast_advance.body",
						"params": {"beast_id": bid, "name": bname, "target_realm": int(b.get("realm_index", 0)) + 1},
						"icon_key": "beast_paw",
						"target_window": "beasts",
						"target_subject": bid,
						"escalate_seasons": 0,
					}
				))
	if s.colonies != null and not c.insect_colonies.is_empty():
		var trim: Dictionary = s.colonies.evaluate_overload_trim(c, sh)
		if bool(trim.get("overloaded", false)):
			var load_v: float = float(trim.get("total_load", 0.0))
			var bud_v: float = float(trim.get("budget", 0.0))
			out.append(_g(
				"swarm_overload",
				"warn",
				"Swarm control overloaded (load %.1f > budget %.1f): trim deployed insects or colonies will trim automatically." % [load_v, bud_v],
				"beasts",
				"Trim deployed swarm",
				"warning",
				true,
				{
					"kind": "companion",
					"title_key": "alert.swarm_overload.title",
					"body_key": "alert.swarm_overload.body",
					"params": {"total_load": load_v, "budget": bud_v},
					"icon_key": "beast_paw",
					"target_window": "beasts",
					"target_subject": "swarm",
					"escalate_seasons": rem_esc,
				}
			))
		var ccfg: Dictionary = s.colonies.config()
		var min_counts: Array = Array(ccfg.get("evolve_min_count", [100, 250, 600, 1500]))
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
			var max_allowed_t: int = mini(max_realm, c.realm_index + 1)
			if cur_t < max_allowed_t and not min_counts.is_empty():
				var min_c: int = int(min_counts[clampi(cur_t, 0, min_counts.size() - 1)])
				if int(col.get("count", 0)) >= min_c:
					out.append(_g(
						"colony_evolve:" + cid,
						"goal",
						"%s has %d insects (>= %d) and is ready for Devouring Evolution." % [cname, int(col.get("count", 0)), min_c],
						"beasts",
						"Evolve %s" % cname,
						"opportunity",
						true,
						{
							"kind": "companion",
							"title_key": "alert.colony_evolve.title",
							"body_key": "alert.colony_evolve.body",
							"params": {"colony_id": cid, "name": cname, "count": int(col.get("count", 0)), "min_count": min_c, "target_tier": cur_t + 1},
							"icon_key": "beast_paw",
							"target_window": "beasts",
							"target_subject": cid,
							"escalate_seasons": 0,
						}
					))
			if bool(col.get("hatched_this_season", false)) or bool(col.get("evolved_this_season", false)):
				continue
			var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))
			if mode == "maintain":
				var due: int = maxi(0, s.colonies.maintain_feed(c, col) - prepaid)
				if c.linh_thach < due:
					out.append(_g(
						"colony_" + cid,
						"warn",
						"%s needs %d LT this season to maintain or risks Hunger Shock." % [cname, due],
						"beasts",
						"Check your companions",
						"warning",
						true,
						{
							"kind": "companion",
							"title_key": "alert.colony_unfed.title",
							"body_key": "alert.colony_unfed.body",
							"params": {"colony_id": cid, "name": cname, "due_lt": due},
							"icon_key": "beast_paw",
							"target_window": "beasts",
							"target_subject": cid,
							"escalate_seasons": rem_esc,
						}
					))
			else:
				var plan: Dictionary = s.colonies.plan_auto_feed(c, col)
				if not bool(plan.get("can_pay", false)):
					out.append(_g(
						"colony_" + cid,
						"warn",
						"%s lacks seasonal diet/stones (%d LT, %d diet value) and risks Hunger Shock." % [cname, int(plan.get("stone_due", 0)), int(plan.get("v_diet_season", 0))],
						"beasts",
						"Check your companions",
						"warning",
						true,
						{
							"kind": "companion",
							"title_key": "alert.colony_unfed.title",
							"body_key": "alert.colony_unfed.body",
							"params": {"colony_id": cid, "name": cname, "due_lt": int(plan.get("stone_due", 0)), "diet_value": int(plan.get("v_diet_season", 0))},
							"icon_key": "beast_paw",
							"target_window": "beasts",
							"target_subject": cid,
							"escalate_seasons": rem_esc,
						}
					))
	return out


## Market (#20, AC-GL-17): announced staggered Great-Seat/City Auctions (T-4..T), live Open Auctions,
## and unclaimed Place Claim Box lots (`claim:<place_id>:<player_id>`). Never scans Tier-1 shelves for
## breakthrough pills or breakthrough main herbs.
static func _market_alerts(s: GameSession, c: Character, gd: GameData, rem_esc: int = 2) -> Array:
	var out: Array = []
	if s.db == null:
		return out
	var now_s: int = s.season_index()
	var ann_window: int = int(_MarketAuctions.config(gd).get("announce_seasons", 4))
	if s.db.count(_MarketAuctions.TABLE) > 0:
		var seen_auc_places: Dictionary = {}
		for raw_a in s.db.all(_MarketAuctions.TABLE):
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			var status: String = str(auc.get("status", ""))
			if status != "announced" and status != "open":
				continue
			var pid: String = str(auc.get("place_id", ""))
			if pid == "" or seen_auc_places.has(pid):
				continue
			var place: Dictionary = s.db.get_record("places", pid)
			var pname: String = str(place.get("name", pid))
			var fire_s: int = int(auc.get("fire_season", now_s))
			var s_left: int = maxi(0, fire_s - now_s)
			var has_consign: bool = false
			for raw_lot in Array(auc.get("lots", [])):
				if raw_lot is Dictionary and str((raw_lot as Dictionary).get("consignor_id", "")) == c.id:
					has_consign = true
					break
			var watched: bool = bool(auc.get("watched", false)) or pid == c.location_id
			if status == "open":
				seen_auc_places[pid] = true
				out.append(_g(
					"auction_open:" + pid,
					"warn",
					"Auction open now at %s: enter before season end to bid." % pname,
					"market",
					"Visit auction at %s" % pname,
					"opportunity",
					true,
					{
						"kind": "market_auction",
						"title_key": "alert.auction_open.title",
						"body_key": "alert.auction_open.body",
						"params": {"place_id": pid, "place_name": pname, "auction_id": str(auc.get("id", "")), "seasons_left": 0},
						"icon_key": "auction_gavel",
						"target_window": "market",
						"target_subject": pid,
						"escalate_seasons": rem_esc if (has_consign or watched) else 0,
					}
				))
			elif status == "announced" and s_left <= ann_window:
				seen_auc_places[pid] = true
				out.append(_g(
					"auction_soon:" + pid,
					"goal",
					"Auction announced at %s in %d season(s)." % [pname, s_left],
					"market",
					"Inspect auction at %s" % pname,
					"opportunity",
					true,
					{
						"kind": "market_auction",
						"title_key": "alert.auction_soon.title",
						"body_key": "alert.auction_soon.body",
						"params": {"place_id": pid, "place_name": pname, "auction_id": str(auc.get("id", "")), "seasons_left": s_left},
						"icon_key": "auction_gavel",
						"target_window": "market",
						"target_subject": pid,
						"escalate_seasons": rem_esc if (s_left <= 1 and (has_consign or watched)) else 0,
					}
				))
	# Place Claim Box lots: O(1) lookup via WorldDB's secondary claim index instead of scanning all places.
	if s.db.has_claim_items(c.id):
		var claim_map: Dictionary = s.db._claim_by_person.get(c.id, {})
		var prefix: String = _MarketAuctions.CLAIM_OWNER_PREFIX
		var suffix: String = ":" + c.id
		var pref_len: int = prefix.length()
		var suf_len: int = suffix.length()
		var has_loc: bool = false
		var has_home: bool = false
		var other_pids: Array = []
		var seen_pid: Dictionary = {}
		for raw_k in claim_map:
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
			else:
				var pl_rec: Dictionary = s.db.get_record("places", pid_s)
				if bool(pl_rec.get("market", false)):
					other_pids.append(pid_s)
		var claim_places: Array = []
		if has_loc:
			claim_places.append(c.location_id)
		if has_home:
			claim_places.append(c.home_id)
		claim_places.append_array(other_pids)
		for pid in claim_places:
			var pid_s: String = str(pid)
			var claim_owner_id: String = _MarketAuctions.claim_owner(pid_s, c.id)
			var lots: Array = s.db.items_of(claim_owner_id)
			if lots.is_empty():
				continue
			var pname: String = str(s.db.get_record("places", pid_s).get("name", pid_s))
			out.append(_g(
				"claim_box:" + pid_s,
				"goal",
				"%d unclaimed item(s) waiting in your Claim Box at %s." % [lots.size(), pname],
				"market",
				"Collect Claim Box at %s" % pname,
				"opportunity",
				true,
				{
					"kind": "claim_box",
					"title_key": "alert.claim_box.title",
					"body_key": "alert.claim_box.body",
					"params": {"place_id": pid_s, "place_name": pname, "count": lots.size()},
					"icon_key": "claim_box",
					"target_window": "market",
					"target_subject": pid_s,
					"escalate_seasons": 0,
				}
			))
	return out


## Heavenly Tribulation (#22, AC-GL-19b, AC-TK-80, AC-TK-81): previews wave_count, pool threat classes,
## and no-heal rule WITHOUT disclosing the wave draw; warns whenever any slotted art carries escape > 0.
static func _tribulation_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if not TribulationRules.should_trigger(gd, c.realm_index, s.tribulation_enabled):
		return out
	var step: Dictionary = TribulationRules.step_for(gd, c.realm_index)
	if step.is_empty():
		return out
	var step_id: String = str(step.get("id", ""))
	var cfg_tk: Dictionary = TribulationRules.config(gd)
	var wave_count: int = int(step.get("wave_count", cfg_tk.get("wave_count", 3)))
	var threat_set: Dictionary = {}
	for b in TribulationRules.bosses_for_step(gd, step_id):
		if b is Dictionary:
			var mk: String = str((b as Dictionary).get("main_kind", ""))
			if mk != "":
				threat_set[mk] = true
	var threats: Array = threat_set.keys()
	threats.sort()
	out.append(_g(
		"tribulation_ready",
		"warn",
		"Next breakthrough triggers Heavenly Tribulation (%d waves, threats: %s, no healing between waves)." % [wave_count, ", ".join(threats) if not threats.is_empty() else "mixed"],
		"tribulation",
		"Prepare for Heavenly Tribulation",
		"warning",
		true,
		{
			"kind": "tribulation",
			"title_key": "alert.tribulation_ready.title",
			"body_key": "alert.tribulation_ready.body",
			"params": {"step_id": step_id, "wave_count": wave_count, "threats": threats, "no_heal": true},
			"icon_key": "tribulation",
			"target_window": "tribulation",
			"target_subject": step_id,
			"escalate_seasons": 0,
		}
	))
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	if prof != null:
		Diagrams.compile_read(gd, s.db, c, prof, sh)
		if TribulationRules.has_escape_art(prof):
			out.append(_g(
				"tribulation_escape_art",
				"warn",
				"A slotted escape art is armed: fleeing fails Heavenly Tribulation and kills the cultivator.",
				"tribulation",
				"Remove escape art before tribulation",
				"warning",
				true,
				{
					"kind": "tribulation",
					"title_key": "alert.tribulation_escape_art.title",
					"body_key": "alert.tribulation_escape_art.body",
					"params": {"step_id": step_id},
					"icon_key": "tribulation",
					"target_window": "tribulation",
					"target_subject": step_id,
					"escalate_seasons": 0,
				}
			))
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
	var pool_p: float = health_max + s_std + s_body
	var r_fix_pts: float = prof.body_pts * prof.bs_mult + float(prof.resist.get("phys", prof.resist.get(&"phys", 0.0)))
	var b_pts: float = prof.block + prof.body_block * prof.bs_mult
	for w in prof.wards:
		if w != null and w.model == ExtraWardDef.Model.RESERVED:
			r_fix_pts += (float(w.payload.get(&"phys", w.payload.get("phys", 0.0))) + float(w.payload.get(&"all", w.payload.get("all", 0.0)))) * prof.ward_layer
			b_pts += w.block
	var r_fix: float = (r_fix_pts / (100.0 + r_fix_pts)) if r_fix_pts >= 0.0 else (r_fix_pts / 100.0)
	var b_fix: float = b_pts * float(k.block_unit[r]) * prof.stage_mult
	# Standard stream reference hit D_ref = I * 1 s (typical rotation c_rate 1.6 * M_typical = 5.786 * U * d_r; 36.51 at QR).
	var d_ref: float = maxf(1.0, 5.786 * u * d_r)
	var lam_fix: float = maxf(0.02, 1.0 - r_fix - b_fix / d_ref)
	var ehp: float = pool_p / lam_fix
	var ratio: float = ehp / maxf(1e-6, health_max)
	return {
		"ok": true,
		"ehp": ehp,
		"health_max": health_max,
		"ratio": ratio,
		"min_ratio": min_ratio,
		"warn": ratio < min_ratio,
	}


## Computes Physical effective health at 0 linh lực for the session's player (AC-CB-71, AC-GL-19d). Pure read-only.
static func zero_qi_phys_ehp(s: GameSession, sh: StatSheet = null) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"ok": false, "ehp": 0.0, "health_max": 0.0, "ratio": 0.0, "min_ratio": 1.25, "warn": false}
	var eff_sh: StatSheet = sh if sh != null else s.sheet()
	var prof: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, eff_sh)
	return zero_qi_phys_ehp_for_profile(prof, s.gd)


static func _combat_defence_goals(s: GameSession, _c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	var res: Dictionary = zero_qi_phys_ehp(s, sh)
	if bool(res.get("ok", false)) and bool(res.get("warn", false)):
		var ratio: float = float(res.ratio)
		var min_r: float = float(res.min_ratio)
		out.append(_g(
			"combat_low_zero_qi_ehp",
			"warn",
			"Zero-qi Physical eHP is %.2fx health (below %.2fx): vulnerable if linh lực runs dry." % [ratio, min_r],
			"sheet",
			"Inspect combat defence",
			"warning",
			true,
			{
				"kind": "combat",
				"title_key": "alert.combat_low_zero_qi_ehp.title",
				"body_key": "alert.combat_low_zero_qi_ehp.body",
				"params": {"ratio": ratio, "min_ratio": min_r, "ehp": float(res.ehp), "health_max": float(res.health_max)},
				"icon_key": "combat_shield",
				"target_window": "character",
				"target_subject": "combat",
				"escalate_seasons": 0,
			}
		))
	return out


## Cave Abode (#47, AC-GL-20b): unpaid upkeep (suppressing grade-drop wording and Z5 escalation on Grade-1
## abodes with zero upkept works), fading upkept works (`escalate_seasons = rem_esc`), and pending raises.
static func _abode_alerts(s: GameSession, c: Character, gd: GameData, rem_esc: int = 2) -> Array:
	var out: Array = []
	if c.home_id == "" or s.db == null:
		return out
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	var home_qi: Dictionary = Dictionary(home_p.get("qi", {}))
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
		var eff_lv: int = CaveAbode.eff_level(gd, home_qi, c.id, "w:%s" % wid, int(wrec.get("level", 0)), 0)
		if eff_lv <= 0:
			continue
		active_upkept_count += 1
		var w_unpaid: int = int(wrec.get("unpaid", 0))
		if w_unpaid > 0:
			var wfade: int = int(wdef.get("fade_seasons", 2))
			var s_left: int = maxi(0, wfade - w_unpaid)
			var wname: String = str(wdef.get("name", wid))
			out.append(_g(
				"abode_work_fading:" + wid,
				"warn",
				"%s upkeep unpaid (%d season(s); %d season(s) before fading)." % [wname, w_unpaid, s_left],
				"abode",
				"Check fading work %s" % wname,
				"warning",
				true,
				{
					"kind": "abode",
					"title_key": "alert.abode_work_fading.title",
					"body_key": "alert.abode_work_fading.body",
					"params": {"work_id": wid, "name": wname, "unpaid": w_unpaid, "seasons_before_fade": s_left},
					"icon_key": "abode",
					"target_window": "abode",
					"target_subject": wid,
					"escalate_seasons": rem_esc,
				}
			))
	if CaveAbode.is_abode(rec):
		var unpaid: int = int(rec.get("unpaid", 0))
		if unpaid > 0:
			var fade_n: int = int(CaveAbode.cfg(gd).get("grade_fade_seasons", 4))
			if grade > 1:
				var before_drop: int = maxi(0, fade_n - unpaid)
				out.append(_g(
					"abode_upkeep_unpaid",
					"warn",
					"Cave Abode (grade %d) upkeep unpaid: %d season(s) before grade drop." % [grade, before_drop],
					"abode",
					"Pay abode upkeep",
					"warning",
					true,
					{
						"kind": "abode",
						"title_key": "alert.abode_upkeep_unpaid.title",
						"body_key": "alert.abode_upkeep_unpaid.body",
						"params": {"grade": grade, "unpaid": unpaid, "seasons_before_drop": before_drop, "can_drop_grade": true},
						"icon_key": "abode",
						"target_window": "abode",
						"target_subject": c.home_id,
						"escalate_seasons": rem_esc,
					}
				))
			else:
				# Grade-1 Cave Abode never drops grade (cave-abode.md:40); never escalate with 0 upkept works.
				out.append(_g(
					"abode_upkeep_unpaid",
					"warn",
					"Grade-1 Cave Abode upkeep unpaid (%d season(s)); Grade 1 does not fall." % unpaid,
					"abode",
					"Check abode upkeep",
					"warning",
					true,
					{
						"kind": "abode",
						"title_key": "alert.abode_upkeep_unpaid.title",
						"body_key": "alert.abode_upkeep_unpaid.grade1_body",
						"params": {"grade": 1, "unpaid": unpaid, "can_drop_grade": false, "upkept_works": active_upkept_count},
						"icon_key": "abode",
						"target_window": "abode",
						"target_subject": c.home_id,
						"escalate_seasons": 0,
					}
				))
		var pending_g: int = int(rec.get("pending", 0))
		if pending_g > 0:
			out.append(_g(
				"abode_raise_pending",
				"tip",
				"Cave Abode raise to grade %d completes next season." % pending_g,
				"abode",
				"View Cave Abode",
				"opportunity",
				true,
				{
					"kind": "abode",
					"title_key": "alert.abode_raise_pending.title",
					"body_key": "alert.abode_raise_pending.body",
					"params": {"target_grade": pending_g},
					"icon_key": "abode",
					"target_window": "abode",
					"target_subject": c.home_id,
					"escalate_seasons": 0,
				}
			))
	return out


## The Way (#39, AC-DAO-15, AC-GL-20a): emits `dao_glimpse_unused` heads-up from Foundation Establishment
## (`r >= dao_glimpse_realm_min`) while this realm's glimpse is unused (showing unspent points and noting
## 110–170 nodes / 20 pts to first capstone; absent once used or while a glimpse modal is pending).
static func _dao_way_goals(s: GameSession, c: Character, gd: GameData, _sh: StatSheet) -> Array:
	var out: Array = []
	if c == null or gd == null:
		return out
	if s != null and s.has_pending_way_glimpse():
		return out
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
			glimpses_left = maxi(0, int((raw_g as Dictionary).get(c.realm_index, (raw_g as Dictionary).get(str(c.realm_index), 0))))
		elif gd.registry != null and gd.registry.has_file("dao_ways"):
			var dw: Dictionary = gd.file("dao_ways")
			var per_r: Array = Array(dw.get("glimpses_per_realm", []))
			if c.realm_index < per_r.size():
				var used_g: Variant = c.get("dao_glimpses_used")
				var used_n: int = int((used_g as Dictionary).get(c.realm_index, 0)) if used_g is Dictionary else 0
				glimpses_left = maxi(0, int(per_r[c.realm_index]) - used_n)
	if glimpses_left > 0:
		var unspent: int = maxi(0, c.tree_points)
		var body: String
		if is_avatar_slot:
			body = "Your Avatar's 5th Dao Glimpse is ready (%d unspent pt(s)). Stat lines on your Avatar's Way count at 50%%; a Way graph holds %d–%d nodes (%d pts/node; %d pts to first capstone)." % [
				unspent, n_min, n_max, cost_per, cap_pts
			]
		else:
			body = "This realm's Dao Glimpse is unused (%d unspent pt(s)). A Way graph holds %d–%d nodes (%d pts/node; %d pts to first capstone)." % [
				unspent, n_min, n_max, cost_per, cap_pts
			]
		out.append(_g(
			"dao_glimpse_unused",
			"goal",
			body,
			"",
			"Use Dao Glimpse",
			"opportunity",
			true,
			{
				"kind": "dao",
				"title_key": "alert.dao_glimpse_unused.title",
				"body_key": "alert.dao_glimpse_unused.body",
				"params": {
					"glimpses_left": glimpses_left,
					"realm_index": c.realm_index,
					"is_avatar": is_avatar_slot,
					"unspent_points": unspent,
					"node_min": n_min,
					"node_max": n_max,
					"node_cost": cost_per,
					"first_capstone_pts": cap_pts,
				},
				"icon_key": "dao",
				"target_window": "dao_do",
				"target_subject": "the_way",
				"escalate_seasons": 0,
			}
		))
	return out


## Recommends safe, conservative R8 Pre-Fight Preparation Choice presets for [param c] in [param situation]
## (`"foreseen"`, `"ambush"`, or `"blind"`). Never selects voluntary self-harm (max-HP / lifespan loss) unless
## required by a capstone (e.g. Kiếp Đạo *Walk Into the Storm* forcing >= 1 Trial in Foreseen). Pure read-only.
static func recommend_prep_choices(
	c: Character,
	gd: GameData,
	_db: WorldDB = null,
	situation: String = "foreseen",
	_foe_rec: Dictionary = {}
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
			"hoang_tuyen_depth":
				out[sid] = 0
			"hoang_tuyen_lantern":
				out[sid] = 0
			"thien_vows":
				var free_vows: Array = []
				if c.slotted_talismans.is_empty() and c.slotted_phu_bao.is_empty():
					free_vows.append("no_talismans")
				free_vows.append("no_pills")
				out[sid] = free_vows.slice(0, max_p)
			"thien_dao_rule":
				var rules: Array = ["no_mending"]
				if max_p >= 2:
					rules.append("measured_haste")
				out[sid] = rules.slice(0, max_p)
			"thien_dao_law", "thien_dao_rewrite":
				out[sid] = "cooldown_min"
			"kiep_trials":
				out[sid] = ["no_pills"] if min_p >= 1 else []
			"ti_webs":
				out[sid] = int(spec.get("max", 3))
			"vuc_rules":
				var vrules: Array = ["bright_ground", "heavy_air"]
				if max_p >= 3:
					vrules.append("lords_stacks")
				out[sid] = vrules.slice(0, max_p)
			"hoang_decree":
				var decrees: Array = ["no_haste"]
				if max_p >= 2:
					decrees.append("kneel")
				out[sid] = decrees.slice(0, max_p)
			"ma_sacrifice":
				out[sid] = []
			"luan_hoi_path":
				out[sid] = 0 if str(spec.get("mode", "int_range")) == "int_range" else "0"
			"ky_go_sacrifice":
				out[sid] = -1 if str(spec.get("mode", "int_range")) == "int_range" else "auto"
			"hoa_paint_ground":
				var grounds: Array = ["forest"]
				if max_p >= 2:
					grounds.append("mist_ground")
				out[sid] = grounds.slice(0, max_p)
			_:
				out[sid] = spec.get("default")
	return out


## The Way (#39, AC-DAO-15, AC-DAO-23, AC-GL-20a) node purchase preview: computes exact post-curve
## marginal gain on curved stats (`herb_growth_pct`, `lifespan_years`/`lifespan`, `bonus_curves`),
## warns when `breakthrough_chance` would exceed `q_extras_ceiling_pp`, and flags shared `minor`
## Effect nodes already held via another Way with no stat line as `dao_node_dead_end`. Pure read-only.
static func dao_node_preview(s: GameSession, node_def: Dictionary, prebuilt_sheet: StatSheet = null) -> Dictionary:
	if s == null or s.player == null or s.gd == null or node_def.is_empty():
		return {"ok": false, "available": false, "marginal_gains": [], "dead_end": false, "cap_warning": false, "warning_id": "", "text": ""}
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = prebuilt_sheet if prebuilt_sheet != null else s.sheet()
	var curves: Dictionary = Dictionary(gd.attributes().get("bonus_curves", {}))
	var bt_ceiling: float = float(gd.breakthrough_rules().get("q_extras_ceiling_pp", 10.0))
	var mods: Array = Array(node_def.get("mods", []))
	var w_scale: float = DaoWay.way_stat_scale(c, str(node_def.get("way_id", "")))
	var gains: Array = []
	var cap_warning: bool = false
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
		if (stat == "lifespan_years" or stat == "lifespan") and val > 0.0:
			curved = true
			var life_pos: float = maxf(0.0, c.lifespan_bonus + sh.positive("lifespan_years"))
			marginal = CultivationRules.lifespan_bonus_curved(gd, c.realm_index, life_pos + val) \
				- CultivationRules.lifespan_bonus_curved(gd, c.realm_index, life_pos)
		elif curves.has(stat) and val > 0.0:
			curved = true
			var k_c: float = maxf(1e-6, float(curves[stat]))
			var sig_pos: float = maxf(0.0, sh.positive(stat))
			marginal = k_c * log(1.0 + (sig_pos + val) / k_c) - k_c * log(1.0 + sig_pos / k_c)
		elif stat == "breakthrough_chance" and val > 0.0:
			var cur_extras: float = sh.tree_breakthrough() + sh.other_breakthrough()
			if cur_extras + val > bt_ceiling + 1e-6:
				above_cap = true
				cap_warning = true
				marginal = maxf(0.0, bt_ceiling - cur_extras)
		gains.append({"stat": stat, "raw": val, "marginal": marginal, "curved": curved, "above_cap": above_cap})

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
		var raw_held: Variant = node_def.get("held_effects", null)
		if raw_held is Array:
			for he in raw_held as Array:
				held_effects[str(he)] = true
		var c_effs: Variant = c.get("dao_effects")
		if c_effs is Array:
			for ce in c_effs as Array:
				held_effects[str(ce)] = true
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

	var wid: String = "dao_node_dead_end" if dead_end else (
		"dao_node_cap" if cap_warning else (
			"dao_node_marginal" if gains.any(func(g): return bool(g.curved)) else ""
		)
	)
	var txt: String = ""
	if dead_end:
		if source_way_name != "":
			txt = "Dead-end node: shared minor Effect already held through %s with no stat gain." % source_way_name
		else:
			txt = "Dead-end node: shared minor Effect already held with no stat gain."
	elif cap_warning:
		txt = "Above q-extras ceiling (%.0f pp): excess breakthrough chance will be clamped." % bt_ceiling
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
	}


## Character Stats (#7, AC-CS-50, AC-GL-19c) pre-use pill preview:
## computes true potency cut from `PillEffects` `toxicity_effect_divisor` & `cleanse_potency_floor = 0.25`
## (honoring `dan_doc_no_penalty`, never raw `int(c.dan_doc)`), and distinguishes talent-pill refusal
## `"Base talent already at 100"` vs. `"Max uses spent this life"`. Strictly read-only.
static func pill_preview(s: GameSession, item_id: String) -> Dictionary:
	var empty := {
		"ok": false,
		"refused": true,
		"refuse_reason": "missing_pill",
		"refuse_reason_key": "pill.refuse.missing",
		"warning_id": "",
		"toxicity_warn": false,
		"toxicity_cut_pct": 0.0,
		"potency_mult": 0.0,
		"text": "Pill not found.",
	}
	if s == null or s.player == null or s.gd == null or s.db == null:
		return empty
	var c: Character = s.player
	var gd: GameData = s.gd
	var item: Dictionary = s.db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "pill":
		return empty
	var recipe: Dictionary = gd.recipe(str(item.get("template", "")))
	if recipe.is_empty():
		return empty
	var fx: Dictionary = Dictionary(recipe.get("effect", {}))
	var fx_type: String = str(fx.get("type", ""))
	if fx_type == "breakthrough":
		return {
			"ok": false, "refused": true, "refuse_reason": "breakthrough_pill",
			"refuse_reason_key": "pill.refuse.breakthrough", "warning_id": "",
			"toxicity_warn": false, "toxicity_cut_pct": 0.0, "potency_mult": 1.0,
			"text": "Breakthrough pills are used by the breakthrough action.",
		}
	var max_uses: int = int(fx.get("max_uses", 0))
	var used_n: int = int(c.pill_uses.get(str(item.template), 0))
	if max_uses > 0 and used_n >= max_uses:
		return {
			"ok": false, "refused": true, "refuse_reason": "max_uses_spent",
			"refuse_reason_key": "pill.refuse.max_uses", "warning_id": "talent_pill_refused",
			"toxicity_warn": false, "toxicity_cut_pct": 0.0, "potency_mult": 0.0,
			"text": "Max uses spent this life (%d/%d)." % [used_n, max_uses],
		}
	if fx_type == "stat" and c.base_stat(str(fx.get("stat", ""))) >= 100:
		return {
			"ok": false, "refused": true, "refuse_reason": "base_talent_at_cap",
			"refuse_reason_key": "pill.refuse.talent_cap", "warning_id": "talent_pill_refused",
			"toxicity_warn": false, "toxicity_cut_pct": 0.0, "potency_mult": 0.0,
			"text": "Base talent already at 100.",
		}
	if fx_type == "purity" and c.linh_can.all_at_max():
		return {
			"ok": false, "refused": true, "refuse_reason": "roots_at_max",
			"refuse_reason_key": "pill.refuse.roots_max", "warning_id": "",
			"toxicity_warn": false, "toxicity_cut_pct": 0.0, "potency_mult": 0.0,
			"text": "Every root is already at full purity.",
		}
	var sh: StatSheet = s.sheet()
	var cfg_p: Dictionary = gd.session().pill
	var mult: float = 1.0 + float(item.get("quality", 0)) * float(cfg_p.get("quality_effect_step", 0.25))
	var tox_cut_pct: float = 0.0
	var tox_warn: bool = false
	if c.dan_doc > 0.0 and not sh.has_flag("dan_doc_no_penalty"):
		var floor_c: float = float(gd.attributes().derived.get("cleanse_potency_floor", 0.25)) if fx_type in ["dan_doc", "tam_ma"] else 0.0
		var tox_div: float = maxf(1.0, float(cfg_p.get("toxicity_effect_divisor", 100.0)))
		var tox_mult: float = maxf(1.0 - c.dan_doc / tox_div, floor_c)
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
		"text": ("Đan độc cuts potency by %.0f%% (effective x%.2f)." % [tox_cut_pct, mult]) if tox_warn else ("Effective potency x%.2f." % mult),
	}


## Sects & Missions (#26, AC-GL-20c): join, promotion, seasonal duty reminder, and hostile / embargo threats.
static func _sect_goals(s: GameSession, c: Character) -> Array:
	var out: Array = []
	if s.sect_members == null:
		return out
	if c.sect_id == "":
		var here: Dictionary = s.db.get_record("sects", str(s.db.get_record("places", c.location_id).get("sect_id", "")))
		if not here.is_empty() and bool(s.sect_members.can_join(c, here).ok):
			var join_r: String = s.sect_members.rank_name(str(s.gd.session().sect.join_rank))
			out.append(_g("sect_join", "tip", "%s has its seat here and would take you as an %s." % [here.name, join_r], "join", "Join %s" % here.name, "opportunity", true, {
				"kind": "sect", "title_key": "alert.sect_join.title", "body_key": "alert.sect_join.body",
				"params": {"sect_id": str(here.id), "sect_name": str(here.name), "rank": join_r},
				"icon_key": "sect", "target_window": "sect", "target_subject": str(here.id), "escalate_seasons": 0,
			}))
	else:
		var need: Dictionary = s.sect_members.promotion_needs(c)
		if (need.missing as Array).is_empty():
			var next_r: String = s.sect_members.rank_name(str(need.rank))
			out.append(_g("sect_promote", "goal", "You may be promoted to %s (%d contribution)." % [next_r, int(need.gate.contribution)], "promote", "Seek promotion", "opportunity", true, {
				"kind": "sect", "title_key": "alert.sect_promote.title", "body_key": "alert.sect_promote.body",
				"params": {"sect_id": c.sect_id, "rank": next_r, "contribution": int(need.gate.contribution)},
				"icon_key": "sect", "target_window": "sect", "target_subject": c.sect_id, "escalate_seasons": 0,
			}))
		var my_sect: Dictionary = s.db.get_record("sects", c.sect_id)
		if not my_sect.is_empty() and str(my_sect.get("hq_place_id", "")) == c.location_id:
			out.append(_g("sect_duty", "tip", "Sect duty available at %s: earn contribution and stipend standing." % str(my_sect.get("name", c.sect_id)), "mission", "Perform sect duty", "opportunity", true, {
				"kind": "sect", "title_key": "alert.sect_duty.title", "body_key": "alert.sect_duty.body",
				"params": {"sect_id": c.sect_id, "sect_name": str(my_sect.get("name", c.sect_id))},
				"icon_key": "sect", "target_window": "sect", "target_subject": c.sect_id, "escalate_seasons": 0,
			}))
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
		if sv <= hostile_th + 1e-9:
			var sid: String = str(st_rec.get("sect", ""))
			if sid == "" or warned_sects.has(sid):
				continue
			var sec: Dictionary = s.db.get_record("sects", sid)
			var sname: String = str(sec.get("name", sid))
			warned_sects[sid] = true
			out.append(_g("sect_threat:" + sid, "warn", "%s is hostile toward you (standing %.0f)." % [sname, sv], "", "", "warning", true, {
				"kind": "sect", "title_key": "alert.sect_threat.title", "body_key": "alert.sect_threat.hostile_body",
				"params": {"sect_id": sid, "sect_name": sname, "standing": sv, "reason": "hostile"},
				"icon_key": "sect", "target_window": "sect", "target_subject": sid, "escalate_seasons": 0,
			}))
	if s.market != null:
		for check_pid in [c.location_id, c.home_id]:
			if check_pid == "":
				continue
			var acc: Dictionary = s.market.market_access_check(check_pid, c.sect_id)
			if str(acc.get("reason", "")) == "market_embargoed":
				var pl: Dictionary = s.db.get_record("places", check_pid)
				var holder_sid: String = str(pl.get("sect_id", pl.get("holder", "")))
				if holder_sid == "":
					holder_sid = check_pid
				if not warned_sects.has(holder_sid):
					warned_sects[holder_sid] = true
					var sname: String = str(s.db.get_record("sects", holder_sid).get("name", str(pl.get("name", holder_sid))))
					out.append(_g("sect_threat:" + holder_sid, "warn", "%s has embargoed outsiders at %s." % [sname, str(pl.get("name", check_pid))], "", "", "warning", true, {
						"kind": "sect", "title_key": "alert.sect_threat.title", "body_key": "alert.sect_threat.embargo_body",
						"params": {"sect_id": holder_sid, "sect_name": sname, "place_id": check_pid, "reason": "embargo"},
						"icon_key": "sect", "target_window": "sect", "target_subject": holder_sid, "escalate_seasons": 0,
					}))
	return out


## Active Template Quests (#31): current stage objective/destination, with tight-deadline warning when
## remaining required stage seasons exceed remaining deadline seasons (`escalate_seasons = rem_esc`).
static func _quest_goals(s: GameSession, c: Character, rem_esc: int = 2) -> Array:
	var out: Array = []
	if s.quests == null or s.db == null:
		return out
	var now_s: int = s.season_index()
	for q in s.quests.active_quests(c.id):
		var qid: String = str(q.get("id", ""))
		var qname: String = str(q.get("name", qid))
		var plan_q: Dictionary = Dictionary(q.get("plan", q))
		var stages: Array = Array(plan_q.get("stages", q.get("stages", [])))
		var st_idx: int = clampi(int(q.get("stage", 1)) - 1, 0, maxi(0, stages.size() - 1))
		if stages.is_empty():
			continue
		var cur_st: Dictionary = Dictionary(stages[st_idx])
		var kind: String = str(cur_st.get("kind", ""))
		var seasons_left: int = maxi(0, int(q.get("deadline_season", now_s)) - now_s)
		var rem_s: int = 0
		for i in range(st_idx, stages.size()):
			var si: int = _QuestRules.stage_seasons(s.gd, Dictionary(stages[i]))
			if i == st_idx and str(Dictionary(stages[i]).get("kind", "")) == "mission":
				si = maxi(0, si - int(Dictionary(stages[i]).get("seasons_done", 0)))
			rem_s += si
		var tight: bool = rem_s > seasons_left
		var sev: String = "warn" if tight else "goal"
		var place_id: String = str(cur_st.get("place_id", ""))
		var place_name: String = str(s.db.get_record("places", place_id).get("name", "")) if place_id != "" else ""
		var desc: String = str(cur_st.get("description", kind))
		var text: String = "Quest '%s' (stage %d/%d, %s): %s%s (%d season(s) left)." % [
			qname,
			int(q.get("stage", 1)),
			stages.size(),
			kind,
			desc,
			(" at %s" % place_name) if place_name != "" else "",
			seasons_left,
		]
		if tight:
			text = "Tight deadline! " + text
		var cmd: String = ""
		var action_lbl: String = ""
		if place_id != "" and place_id != c.location_id:
			var hop: String = next_hop(s, c.location_id, place_id)
			if hop != "":
				cmd = "go %s" % hop
				action_lbl = "Travel toward %s for '%s'" % [place_name, qname]
		out.append(_g("quest_" + qid, sev, text, cmd, action_lbl, "warning" if tight else "opportunity", true, {
			"kind": "quest",
			"title_key": "alert.quest.tight_title" if tight else "alert.quest.title",
			"body_key": "alert.quest.body",
			"params": {"quest_id": qid, "name": qname, "stage": int(q.get("stage", 1)), "stages": stages.size(), "seasons_left": seasons_left, "tight": tight},
			"icon_key": "quest",
			"target_window": "quests",
			"target_subject": qid,
			"escalate_seasons": rem_esc if tight else 0,
		}))
	return out


## Warnings from the ladder and techniques: a full bar wasting tu vi, a main method past its
## tier, a next-tier method to buy, and the brews still possible.
static func _ladder_warnings(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	var main: Dictionary = CongPhap.main_entry(c)
	if main.is_empty():
		out.append(_g("technique", "warn", "No main method in the slot: you cultivate crudely. Use 'tech' and 'slot main <row>'.", "tech", "Check your techniques"))
	else:
		var max_realm: int = gd.realm_index(str(CongPhap.tier_of(gd, main.def).max_realm))
		if c.realm_index > max_realm:
			out.append(_g("technique", "warn", "%s stops at %s: speed x0.25 until you change method." % [main.def.name, gd.realm(max_realm).name], "tech", "Check your techniques"))
		elif c.realm_index == max_realm and CultivationRules.at_great_perfection(c, gd):
			out.append(_g("technique", "tip", "%s reaches no further than this realm; find the next tier before you break through." % main.def.name, ""))
	if CultivationRules.at_great_perfection(c, gd):
		var plan: Dictionary = brew_plan(s)
		var p_none: float = pow(1.0 - float(plan.p_brew), float(plan.b))
		out.append(_g("brews", "tip", "%d brew(s) possible this realm; chance of brewing no pill %.0f%%." % [int(plan.b), p_none * 100.0], ""))
	return out


## Cultivation progress: {rate, seasons_to_stage, bottleneck, requirement}. seasons_to_stage
## is -1 at a bình cảnh or when the rate is zero.
static func progress(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var density: float = float(s.db.get_record("places", c.location_id).get("density", 1.0))
	var rate: float = CultivationRules.rate_per_season(c, s.gd, s.db, sh, density, false, s.db.get_record("places", c.location_id).get("qi", {})).total
	var req: float = CultivationRules.level_requirement(c, s.gd)
	var bottleneck: bool = CultivationRules.at_bottleneck(c, s.gd)
	var seasons: int = -1
	if not bottleneck and rate > 0.0:
		seasons = int(ceil(maxf(req - c.tu_vi, 0.0) / rate))
	return {"rate": rate, "seasons_to_stage": seasons, "bottleneck": bottleneck, "requirement": req}


## Breakthrough odds now (best pill held, optional `{use_talisman, burn_life}` opts for Progression Edges #11,
## Cap #22 desperate lift, and Cap #23 lifespan-burn retry preview; AC-GL-19a):
## `{chance, pill, used, breakdown, condition, use_talisman, talisman_applied, burn_life, burn_life_available,
## age_cost_years, retry_chance, combined_chance, cap22_active, cap22_bonus}`. Strictly read-only.
static func breakthrough_odds(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var c: Character = s.player
	if c == null or c.realm_index >= s.gd.realms().size() - 1:
		return {
			"chance": 0.0, "pill": {}, "used": [], "breakdown": null, "condition": {"met": false},
			"use_talisman": false, "talisman_applied": false, "burn_life": false, "burn_life_available": false,
			"age_cost_years": 0.0, "retry_chance": 0.0, "combined_chance": 0.0, "cap22_active": false, "cap22_bonus": 0.0,
		}
	var gd: GameData = s.gd
	var tag: String = str(gd.realm(c.realm_index + 1).entry_requirement.item_tag)
	var pill: Dictionary = best_pill(s, tag)
	var sh: StatSheet = s.sheet()
	var cond: Dictionary = CultivationRules.breakthrough_condition(c, gd, s.local_density(sh))
	var is_pill: bool = not pill.is_empty() and bool(cond.met)
	var rank: int = int(pill.quality) if is_pill else -1
	var want_talisman: bool = true if not opts.has("use_talisman") else bool(opts.get("use_talisman", true))
	var talisman: bool = rank >= 0 and want_talisman and s.talisman_available()
	var b: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, rank, talisman)
	var odds: float = b.total
	var step_used: bool = c.cap_used.has("22") or c.cap_used.has("23")
	var life_left: float = maxf(0.0, CultivationRules.lifespan(c, gd, sh).total - c.age)
	var gate_f: float = CultivationRules.gate_factor(c, gd)
	var tau: float = CultivationRules.talisman_value(gd) * gate_f if talisman else 0.0
	var held: int = int(pill.get("qty", 0)) if is_pill else 0
	var cap22_active: bool = false
	var cap22_bonus: float = 0.0
	if is_pill and c.has_capability(22) and not step_used and life_left < float(gd.capability(22).params.years_left):
		var s_guard: float = CultivationRules.guard_success(c, gd, held, odds - tau)
		var lifted: float = CultivationRules.q_desperate(gd, odds - tau, tau, s_guard) + tau
		cap22_bonus = maxf(0.0, lifted - odds)
		odds = lifted
		cap22_active = true
	var want_burn: bool = bool(opts.get("burn_life", false))
	var age_cost_years: float = 0.0
	var burn_avail: bool = false
	var retry_chance: float = 0.0
	var combined_chance: float = odds
	if want_burn and is_pill and c.has_capability(23) and not step_used and not cap22_active:
		age_cost_years = CultivationRules.burn_cost(c, gd)
		if life_left > age_cost_years:
			burn_avail = true
			var q_no_tal: float = CultivationRules.breakthrough_chance(c, gd, sh, rank, false).total
			var insight_after: float = CultivationRules.failure_insight(gd, c.failed_pills + 1)
			var s_g: float = CultivationRules.guard_success(c, gd, maxi(held - 1, 0), q_no_tal)
			retry_chance = CultivationRules.q_retry(gd, q_no_tal, insight_after, s_g, gate_f)
			combined_chance = clampf(odds + (1.0 - odds) * retry_chance, 0.0, 1.0)
	return {
		"chance": odds,
		"pill": pill,
		"used": ["Phá Cảnh Phù"] if talisman else [],
		"breakdown": b,
		"condition": cond,
		"use_talisman": want_talisman,
		"talisman_applied": talisman,
		"burn_life": want_burn,
		"burn_life_available": burn_avail,
		"age_cost_years": age_cost_years,
		"retry_chance": retry_chance,
		"combined_chance": combined_chance,
		"cap22_active": cap22_active,
		"cap22_bonus": cap22_bonus,
	}


## Backward-compatible thin wrapper over [method plant_plan] preserving `#33`/`#36` fields
## (`b`, `years_first`, `p_brew`, plus additive `b_remaining` and `p_none`). Strictly read-only.
static func brew_plan(s: GameSession) -> Dictionary:
	if s == null or s.player == null or s.gd == null:
		return {"b": 0, "b_remaining": 0, "years_first": 0.0, "p_brew": 0.0, "p_none": 1.0}
	if s.player.realm_index >= s.gd.realms().size() - 1:
		return {"b": 0, "b_remaining": 0, "years_first": 0.0, "p_brew": 0.0, "p_none": 1.0}
	var p: Dictionary = plant_plan(s)
	return {
		"b": int(p.get("b_remaining", 0)),
		"b_remaining": int(p.get("b_remaining", 0)),
		"years_first": float(p.get("years_first", INF)),
		"p_brew": float(p.get("p_brew", 0.0)),
		"p_none": float(p.get("p_none", 1.0)),
	}


## Full Realms (#8) & Guidance Layer (#35) Plant Plan (guidance-layer.md Rule 4, Formula F2 Steps 1-6,
## AC-GL-13, AC-GL-14, W2). Computes live `B_remaining`, `P_none`, staggered multi-plot schedule,
## `plus_one_plot_b`, exact unrolled refill-chain `next_growth_step_pct` inverted through `#7` `k = 10`,
## per-herb home climate `fit_growth`, `Used(k)` plot isolation, `h <= 0` / `n_plots == 0` with `B_held`
## guards, and W2 `seed_rarity_by_realm` + open-home-market gates before emitting `plant_seed` steps.
## Strictly read-only (0 WorldDB writes, 0 session.rng draws, deep-copied payload).
static func plant_plan(s: GameSession, recipe_id: String = "", opts: Dictionary = {}) -> Dictionary:
	var empty := _empty_plant_plan()
	if s == null or s.player == null or s.gd == null or s.db == null:
		return empty
	var ctx: Dictionary = _build_plant_plan_ctx(s, recipe_id, opts)
	var recipe: Dictionary = ctx.recipe
	if recipe.is_empty():
		return empty
	return _solve_plant_plan(s, ctx)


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
	s: GameSession,
	plot_index: int,
	herb_or_item_id: String,
	recipe_id: String = "",
	opts: Dictionary = {}
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "b_manual": 0, "b_plan": 0, "b_remaining": 0, "downgrade": false, "warning": ""}
	var ctx: Dictionary = _build_plant_plan_ctx(s, recipe_id, opts)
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
	s: GameSession,
	per_plot_queues: Array,
	recipe_id: String = "",
	opts: Dictionary = {}
) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"ok": false, "b_manual": 0, "b_plan": 0, "b_remaining": 0, "downgrade": false, "warning": ""}
	var ctx: Dictionary = _build_plant_plan_ctx(s, recipe_id, opts)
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


static func _empty_plant_plan() -> Dictionary:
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


static func _build_plant_plan_ctx(s: GameSession, recipe_id: String, opts: Dictionary) -> Dictionary:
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
	var rate_now: float = maxf(float(progress(s).rate), 1.0)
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
				if _is_main_herb_of(recipe, str(h.template)):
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
static func _live_capacity_k(s: GameSession, ctx: Dictionary, k: int, p_count: int) -> Dictionary:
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
				if reserved_unplanted.has(uh.id) or _is_main_herb_of(recipe, str(uh.template)):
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
static func _count_b_remaining(s: GameSession, ctx: Dictionary, p_count: int) -> Dictionary:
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


static func _solve_plant_plan(s: GameSession, ctx: Dictionary) -> Dictionary:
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
		var ground: Dictionary = herb_ground_for(s, str(uh_id))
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
static func _build_staggered_schedule_and_steps(s: GameSession, ctx: Dictionary, b_rem: int, c_values: Array) -> Dictionary:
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
				if reserved_unplanted.has(uh.id) or _is_main_herb_of(recipe, str(uh.template)):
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
static func _is_main_herb_of(recipe: Dictionary, herb_id: String) -> bool:
	for ing in recipe.get("ingredients", []):
		if Alchemy.is_herb_entry(ing) and str(ing.herb) == herb_id:
			return true
	return false


## The plant plan (Formulas D, GL-B04a): the herb the next free plot should grow. Recipes are filled in
## order, counting herbs held and growing with per-instance greedy reservation (main herbs reserved exclusively
## for main-herb entries; single-element companion herbs before multi-element herbs; each physical herb used
## at most once across all distinct element requirements), so plots rotate into the staggered layout.
## Returns a herb id, or "" when [param recipes] brews are covered.
static func next_plant(s: GameSession, recipe: Dictionary, recipes: int) -> String:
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
				if _is_main_herb_of(recipe, str(h.template)):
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
static func _element_value_owned(s: GameSession, recipe: Dictionary, element: String, exclude_ids: Dictionary = {}) -> float:
	var total: float = 0.0
	for it in s.db.items_of(s.player.id):
		if it.kind != "herb" or exclude_ids.has(str(it.id)) or _is_main_herb_of(recipe, str(it.template)):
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


## Single shared event-choice preview helper called by both [method choice_odds] and [method GameQuery.pending_event]
## (guidance-layer.md Rule 5, Formula F3, AC-GL-03, AC-GL-09, AC-GL-15, AC-GL-30, AC-CB-64, W6).
## Strictly read-only (0 DB writes, 0 RNG draws; caches deep copies in ephemeral non-serialized [member GameSession._read_cache]).
static func event_choice_preview(s: GameSession, ev: Dictionary, index: int, preset_override: Dictionary = {}) -> Dictionary:
	var empty_out := {
		"ok": false,
		"reason": "no pending event",
		"chance": -1.0,
		"mode": "none",
		"text": "no check",
		"talismans": [],
		"check_breakdown": {},
		"fight_odds": {},
	}
	if s == null or s.player == null or ev.is_empty():
		return empty_out
	var choices: Array = Array(ev.get("choices", []))
	if index < 0 or index >= choices.size() or not (choices[index] is Dictionary):
		empty_out["reason"] = "invalid choice"
		return empty_out
	var ch: Dictionary = choices[index] as Dictionary
	var chk: Dictionary = Dictionary(ch.get("check", {}))
	var ctype: String = str(chk.get("type", "none"))
	var choice_label: String = str(ch.get("label", ""))
	var ev_toggles: Dictionary = s._effective_event_toggles_for(index) if ctype == "stat" else {}
	var eff_opts: Dictionary = _build_combat_preview_opts(s, preset_override)
	var preset_hash: String = _event_preview_preset_hash(eff_opts, ev_toggles)
	var ev_id: String = str(ev.get("id", ev.get("template_id", ev.get("title", "ev"))))
	var fe_flag: int = 1 if (s.gd != null and bool(s.gd.combat().get("fight_engine", {}).get("enabled", false))) else 0
	var cache_key: String = "%d|event_choice:%s:%d:%d|%s" % [s.state_revision, ev_id, index, fe_flag, preset_hash]
	if s._read_cache.has(cache_key):
		return (s._read_cache[cache_key] as Dictionary).duplicate(true)

	var sh: StatSheet = s.sheet()
	var evade_flag: bool = bool(chk.get("evade", false))
	var ev_kind: String = EventResolver.evade_check_kind(chk, choice_label)
	var is_evade: bool = evade_flag or ev_kind != ""
	var used: Array = Talismans.apply_for_check(s.player, s.gd, s.db, sh, ctype, is_evade, false)
	if used.is_empty():
		used = []
	else:
		used = used.duplicate()
	if ctype == "stat" and s.db != null:
		if bool(ev_toggles.get("than_hanh", false)) and EventResolver.is_flee_check(chk, choice_label):
			if Talismans.owned_talisman_qty(s.db, s.player.id, "than_hanh") > 0:
				var bonus_flee: float = Talismans.event_utility_bonus(s.gd, "than_hanh")
				if bonus_flee != 0.0:
					sh.add_mod("Phù lục: Thần Hành Phù", "flee_score", bonus_flee)
				used.append("Thần Hành Phù")
		if bool(ev_toggles.get("an_than", false)) and EventResolver.is_hide_check(chk, choice_label):
			if Talismans.owned_talisman_qty(s.db, s.player.id, "an_than") > 0:
				var bonus_st: float = Talismans.event_utility_bonus(s.gd, "an_than")
				if bonus_st != 0.0:
					sh.add_mod("Phù lục: Ẩn Thân Phù", "stealth", bonus_st)
				used.append("Ẩn Thân Phù")
	var allowed: Dictionary = s.resolver.can_choose(s.player, ev, index) if s.resolver != null else {"ok": true, "reason": ""}
	var out := {
		"ok": bool(allowed.get("ok", true)),
		"reason": str(allowed.get("reason", "")),
		"chance": -1.0,
		"mode": "none",
		"text": "no check",
		"talismans": used.duplicate(),
		"check_breakdown": {},
		"fight_odds": {},
		"preset_hash": preset_hash,
	}
	match ctype:
		"stat":
			if s.resolver != null:
				var cstat: String = str(chk.get("stat", ""))
				var cdiff: float = float(chk.get("difficulty", 50.0))
				var b_ch: Breakdown = s.resolver.stat_check_chance(s.player, sh, cstat, cdiff, is_evade, ev_kind)
				out["chance"] = b_ch.total
				out["mode"] = "stat"
				var txt: String = "%s %d vs %d" % [_stat_name(s.gd, cstat), int(sh.effective(cstat, s.player)), int(cdiff)]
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
					"lines": Array(b_ch.lines()),
				}
		"combat":
			var sit_str: String = str(chk.get("situation", ev.get("situation", "foreseen")))
			var raw_sit: int = _parse_fight_situation(sit_str)
			var gtags: Array = Array(chk.get("ground_tags", ev.get("ground_tags", [])))
			var enemy_id: String = str(chk.get("enemy", ev.get("npc_id", "")))
			var enemy_rec: Dictionary = s.db.get_record("people", enemy_id) if (s.db != null and enemy_id != "") else {}
			if enemy_id == "" or enemy_rec.is_empty() or not bool(enemy_rec.get("alive", true)):
				out["ok"] = false
				out["mode"] = "unavailable"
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
				var sits: Dictionary = EventResolver.effective_situations(s.player, s.db, raw_sit, gtags, s.player.location_id)
				var eff_sit_a: int = int(sits.get("a", raw_sit))
				var eff_sit_b: int = int(sits.get("b", raw_sit))
				var alarm_stepped: bool = bool(sits.get("alarm_stepped", false))
				var p_pow: float = maxf(0.0, float(s.player_power().get("value", 0.0)))
				var e_pow: float = maxf(0.0, float(s.power_of_person(enemy_id).get("value", 0.0)))
				var caution: Dictionary = _enemy_talisman_caution(s, enemy_rec)
				var fe_enabled: bool = bool(s.gd.combat().get("fight_engine", {}).get("enabled", false))
				var ran_trials: bool = false
				if eff_sit_a == FightRequest.Situation.FORESEEN and fe_enabled and s.resolver != null:
					var enemy := Character.from_dict(enemy_rec.duplicate(true))
					# Pass raw_sit (NEVER stepped sits.a) so Alarm Array compiles Side A at FORESEEN while
					# keeping Enemy Side B compiled strictly at raw_sit (guidance-layer.md Rule 5, AC-GL-15c).
					var fo: Dictionary = s.resolver.fight_odds(s.player, sh, enemy, raw_sit, gtags, eff_opts)
					if bool(fo.get("ran", false)):
						ran_trials = true
						var ch_p: float = float(fo.get("chance", 0.5))
						var ci_hw: float = float(fo.get("ci_half_width", 0.0))
						var wins_n: int = int(fo.get("wins", roundi(ch_p * float(fo.get("samples", 24)))))
						var samples_n: int = int(fo.get("samples", 24))
						var disp_pct: String = str(fo.get("display_pct", "%d%%" % roundi(ch_p * 100.0)))
						var preset_used: String = str(fo.get("preset_used", ""))
						out["mode"] = "trial_fights"
						out["chance"] = ch_p
						out["ci_half_width"] = ci_hw
						out["ci_pct"] = int(fo.get("ci_pct", roundi(ci_hw * 100.0)))
						out["wins"] = wins_n
						out["samples"] = samples_n
						out["wilson_floor_pct"] = int(fo.get("wilson_floor_pct", roundi(100.0 / float(samples_n + 1))))
						out["wilson_ceil_pct"] = int(fo.get("wilson_ceil_pct", roundi(100.0 - 100.0 / float(samples_n + 1))))
						out["display_pct"] = disp_pct
						out["display_key"] = str(fo.get("display_key", "odds.foreseen.trial"))
						out["tooltip_text"] = str(fo.get("tooltip_text", ""))
						out["sit_a"] = eff_sit_a
						out["sit_b"] = eff_sit_b
						out["alarm_stepped"] = alarm_stepped
						out["preset_used"] = preset_used
						out["preset_a"] = Dictionary(fo.get("preset_a", {})).duplicate(true)
						out["preset_b"] = Dictionary(fo.get("preset_b", {})).duplicate(true)
						out["seed_odds"] = int(fo.get("seed_odds", 0))
						out["enemy_talisman_caution"] = bool(caution.caution)
						out["enemy_caution_key"] = str(caution.key)
						out["text"] = "fight: won %d of %d trial fights (%s)" % [wins_n, samples_n, disp_pct]
						out["fight_odds"] = {
							"ok": true,
							"mode": "trial_fights",
							"enemy_id": enemy_id,
							"enemy_name": str(enemy_rec.get("name", enemy_id)),
							"chance": ch_p,
							"ci_half_width": ci_hw,
							"ci_pct": int(out["ci_pct"]),
							"wins": wins_n,
							"samples": samples_n,
							"wilson_floor_pct": int(out["wilson_floor_pct"]),
							"wilson_ceil_pct": int(out["wilson_ceil_pct"]),
							"display_pct": disp_pct,
							"display_key": str(out["display_key"]),
							"tooltip_text": str(out["tooltip_text"]),
							"alarm_stepped": alarm_stepped,
							"sit_a": eff_sit_a,
							"sit_b": eff_sit_b,
							"preset_used": preset_used,
							"preset_a": Dictionary(out["preset_a"]).duplicate(true),
							"preset_b": Dictionary(out["preset_b"]).duplicate(true),
							"preset_hash": preset_hash,
							"seed_odds": int(out["seed_odds"]),
							"preset_override": not preset_override.is_empty(),
							"enemy_talisman_caution": bool(caution.caution),
							"enemy_caution_key": str(caution.key),
							"talismans": used.duplicate(),
							"player_power": p_pow,
							"enemy_power": e_pow,
							"situation": sit_str,
						}
				if not ran_trials:
					# AC-GL-15b / AC-CB-64 / W6: 0 trial fights, 0 DB writes, 0 RNG draws -> Qualitative #44 Rating Band.
					var qual: Dictionary = _qualitative_combat_band(s, enemy_rec, eff_sit_a)
					# Ambush/Blind ALWAYS hide player-facing % (chance == -1.0); Foreseen with fight_engine disabled
					# keeps numeric e_qual for Phase B1 compatibility while still emitting zero % in text.
					var exposed_chance: float = -1.0 if eff_sit_a != FightRequest.Situation.FORESEEN else float(qual.e_qual)
					var qual_preset_used: String = _preview_selected_preset_id(s.player, s.db, eff_sit_a, eff_opts)
					out["mode"] = "qualitative_band"
					out["chance"] = exposed_chance
					out["band_key"] = str(qual.band_key)
					out["band_rank"] = int(qual.band_rank)
					out["band_label"] = str(qual.label)
					out["estimated_win_hint"] = float(qual.e_qual)
					out["samples"] = 0
					out["alarm_stepped"] = alarm_stepped
					out["sit_a"] = eff_sit_a
					out["sit_b"] = eff_sit_b
					out["preset_used"] = qual_preset_used
					out["enemy_talisman_caution"] = bool(caution.caution)
					out["enemy_caution_key"] = str(caution.key)
					out["text"] = "fight: %s" % str(qual.label)
					out["fight_odds"] = {
						"ok": true,
						"mode": "qualitative_band",
						"enemy_id": enemy_id,
						"enemy_name": str(enemy_rec.get("name", enemy_id)),
						"chance": exposed_chance,
						"band_key": str(qual.band_key),
						"band_rank": int(qual.band_rank),
						"band_label": str(qual.label),
						"estimated_win_hint": float(qual.e_qual),
						"samples": 0,
						"alarm_stepped": alarm_stepped,
						"sit_a": eff_sit_a,
						"sit_b": eff_sit_b,
						"preset_used": qual_preset_used,
						"preset_hash": preset_hash,
						"preset_override": not preset_override.is_empty(),
						"enemy_talisman_caution": bool(caution.caution),
						"enemy_caution_key": str(caution.key),
						"talismans": used.duplicate(),
						"player_power": p_pow,
						"enemy_power": e_pow,
						"situation": sit_str,
					}
	if not used.is_empty() and str(out.get("mode", "")) != "unavailable":
		out["text"] = str(out["text"]) + " + " + ", ".join(used)
	s.cache_put(cache_key, out.duplicate(true))
	return out


## Odds of one choice of the pending event: delegates directly to [method event_choice_preview].
static func choice_odds(s: GameSession, index: int, preset_override: Dictionary = {}) -> Dictionary:
	if s == null:
		return event_choice_preview(null, {}, index, preset_override)
	return event_choice_preview(s, s.pending_event, index, preset_override)


static func _build_combat_preview_opts(s: GameSession, preset_override: Dictionary) -> Dictionary:
	var opts: Dictionary = {
		"world_seed": s.seed_value,
		"season_idx": s.season_index(),
	}
	var active_fp: Dictionary = s._fight_prep_talismans if s._fight_prep_talismans is Dictionary else {}
	if active_fp.has("offense_prep") and active_fp["offense_prep"] is Dictionary and not (active_fp["offense_prep"] as Dictionary).is_empty():
		var ao: Dictionary = active_fp["offense_prep"] as Dictionary
		opts["offense_prep"] = ao.duplicate(true)
		opts["prep_offense_id"] = str(ao.get("item_id", ao.get("template", "")))
		opts["prep_offense_tier"] = int(ao.get("tier", 0))
	if active_fp.has("defense_prep") and active_fp["defense_prep"] is Dictionary and not (active_fp["defense_prep"] as Dictionary).is_empty():
		var ad: Dictionary = active_fp["defense_prep"] as Dictionary
		opts["defense_prep"] = ad.duplicate(true)
		opts["prep_defense_id"] = str(ad.get("item_id", ad.get("template", "")))
		opts["prep_defense_tier"] = int(ad.get("tier", 0))
	opts["phu_bao_armed"] = bool(active_fp.get("phu_bao_armed", false))
	if preset_override.is_empty():
		return opts
	var is_wrapper: bool = preset_override.has("preset_override") or preset_override.has("diagram_override") \
		or preset_override.has("prep_offense_id") or preset_override.has("prep_defense_id") \
		or preset_override.has("phu_bao_armed") or preset_override.has("offense_prep") \
		or preset_override.has("defense_prep") or preset_override.has("fight_prep") \
		or preset_override.has("world_seed") or preset_override.has("season_idx") or preset_override.has("samples")
	if is_wrapper:
		if preset_override.has("world_seed"):
			opts["world_seed"] = int(preset_override["world_seed"])
		if preset_override.has("season_idx"):
			opts["season_idx"] = int(preset_override["season_idx"])
		if preset_override.has("samples"):
			opts["samples"] = int(preset_override["samples"])
		if preset_override.has("preset_override") and preset_override["preset_override"] is Dictionary:
			opts["preset_override"] = (preset_override["preset_override"] as Dictionary).duplicate(true)
		elif preset_override.has("diagram_override") and preset_override["diagram_override"] is Dictionary:
			opts["preset_override"] = (preset_override["diagram_override"] as Dictionary).duplicate(true)
		if preset_override.has("prep_offense_id"):
			opts["prep_offense_id"] = str(preset_override["prep_offense_id"])
			opts.erase("offense_prep")
		if preset_override.has("prep_offense_tier"):
			opts["prep_offense_tier"] = int(preset_override["prep_offense_tier"])
		if preset_override.has("offense_prep") and preset_override["offense_prep"] is Dictionary:
			opts["offense_prep"] = (preset_override["offense_prep"] as Dictionary).duplicate(true)
		if preset_override.has("prep_defense_id"):
			opts["prep_defense_id"] = str(preset_override["prep_defense_id"])
			opts.erase("defense_prep")
		if preset_override.has("prep_defense_tier"):
			opts["prep_defense_tier"] = int(preset_override["prep_defense_tier"])
		if preset_override.has("defense_prep") and preset_override["defense_prep"] is Dictionary:
			opts["defense_prep"] = (preset_override["defense_prep"] as Dictionary).duplicate(true)
		if preset_override.has("phu_bao_armed"):
			opts["phu_bao_armed"] = bool(preset_override["phu_bao_armed"])
		if preset_override.has("fight_prep") and preset_override["fight_prep"] is Dictionary:
			opts["fight_prep"] = (preset_override["fight_prep"] as Dictionary).duplicate(true)
	else:
		# Direct diagram override dict (`{id, level, placement, lay}` or `{clear: true}`).
		opts["preset_override"] = preset_override.duplicate(true)
	return opts


static func _event_preview_preset_hash(eff_opts: Dictionary, ev_toggles: Dictionary) -> String:
	var pk: String = EventResolver.build_preset_key(eff_opts)
	var tk: String = ""
	if not ev_toggles.is_empty():
		tk = "th=%d,at=%d" % [1 if bool(ev_toggles.get("than_hanh", false)) else 0, 1 if bool(ev_toggles.get("an_than", false)) else 0]
	return str(RngUtils.stable_hash("prev:%s|%s" % [pk, tk]))


static func _preview_selected_preset_id(c: Character, db: WorldDB, eff_sit_a: int, eff_opts: Dictionary) -> String:
	var pov: Dictionary = Dictionary(eff_opts.get("preset_override", {})) if eff_opts.get("preset_override", null) is Dictionary else {}
	var cands: Array = Diagrams.resolve_preset_candidates(c, db, eff_sit_a, false, pov)
	if cands.is_empty():
		return ""
	var p0: Dictionary = cands[0][0]
	var rec0: Variant = p0.get("record", null)
	if rec0 is Dictionary and not (rec0 as Dictionary).is_empty():
		return str((rec0 as Dictionary).get("id", ""))
	return str(p0.get("id", ""))


## Non-spoiler W6 qualitative caution check: true strictly when [param enemy_rec] carries a known Phù Bảo
## or non-empty talisman pouch/slotted talismans (never exposes exact charges or runs simulations).
static func _enemy_talisman_caution(s: GameSession, enemy_rec: Dictionary) -> Dictionary:
	if enemy_rec.is_empty():
		return {"caution": false, "key": ""}
	var has_caution: bool = false
	var spb: Variant = enemy_rec.get("slotted_phu_bao", null)
	if spb is Dictionary and str((spb as Dictionary).get("item_id", "")) != "":
		has_caution = true
	if not has_caution:
		var stals: Variant = enemy_rec.get("slotted_talismans", null)
		if stals is Array and not (stals as Array).is_empty():
			has_caution = true
	if not has_caution:
		var pouch: Variant = enemy_rec.get("talisman_pouch", null)
		if pouch is Array and not (pouch as Array).is_empty():
			has_caution = true
		elif pouch is Dictionary:
			var pd: Dictionary = pouch as Dictionary
			if not Array(pd.get("slotted_talismans", [])).is_empty():
				has_caution = true
			elif str(Dictionary(pd.get("slotted_phu_bao", {})).get("item_id", "")) != "":
				has_caution = true
			elif not Array(pd.get("items", [])).is_empty():
				has_caution = true
			elif not pd.is_empty() and not pd.has("slotted_talismans") and not pd.has("slotted_phu_bao") and not pd.has("items"):
				has_caution = true
	if not has_caution and s != null and s.db != null:
		var eid: String = str(enemy_rec.get("id", ""))
		if eid != "":
			for it in s.db.items_of(eid):
				if bool(it.get("is_phu_bao", false)) and int(it.get("charges", 1)) > 0:
					has_caution = true
					break
	return {
		"caution": has_caution,
		"key": "odds.caution.enemy_talisman" if has_caution else "",
	}


static func _parse_fight_situation(sit: String) -> int:
	match sit.strip_edges().to_lower():
		"ambush":
			return FightRequest.Situation.AMBUSH
		"blind":
			return FightRequest.Situation.BLIND
	return FightRequest.Situation.FORESEEN


static func _peek_rating(s: GameSession, p_dict: Dictionary) -> float:
	var pid: String = str(p_dict.get("id", ""))
	var has_stored: bool = s.db != null and pid != "" and not s.db.get_record(RatingService.TABLE, pid).is_empty()
	if has_stored and s.ratings != null:
		var pk: Dictionary = s.ratings.peek_person(p_dict)
		return float(pk.get("base", 0.0)) + float(pk.get("offset", 0.0))
	var anchors: Array = Array(s.gd.file("combat_rankings").get("anchors", [0.0]))
	if anchors.is_empty():
		return 0.0
	var r: int = clampi(int(p_dict.get("realm_index", 0)), 0, anchors.size() - 1)
	return float(anchors[r])


## Qualitative #44 Rating Comparison Band (guidance-layer.md Formula F3, AC-CB-64). Pure read-only O(1) peek.
static func _qualitative_combat_band(s: GameSession, enemy_rec: Dictionary, eff_sit_a: int) -> Dictionary:
	var cp_cfg: Dictionary = Dictionary(s.gd.file("session_advisor").get("combat_preview", {}))
	var ambush_shift: float = float(cp_cfg.get("ambush_elo_shift", -120.0))
	var blind_shift: float = float(cp_cfg.get("blind_elo_shift", -200.0))
	var bands: Array = Array(cp_cfg.get("combat_bands", [0.15, 0.38, 0.62, 0.85]))
	var rp: float = _peek_rating(s, s.player.to_dict())
	var re: float = _peek_rating(s, enemy_rec)
	var dr: float = rp - re
	if eff_sit_a == FightRequest.Situation.AMBUSH:
		dr += ambush_shift
	elif eff_sit_a == FightRequest.Situation.BLIND:
		dr += blind_shift
	var e_qual: float = 1.0 / (1.0 + pow(10.0, clampf(-dr / 400.0, -30.0, 30.0)))
	var b0: float = float(bands[0]) if bands.size() > 0 else 0.15
	var b1: float = float(bands[1]) if bands.size() > 1 else 0.38
	var b2: float = float(bands[2]) if bands.size() > 2 else 0.62
	var b3: float = float(bands[3]) if bands.size() > 3 else 0.85
	var bkey: String = "deadly"
	var brank: int = 0
	var blabel: String = "Deadly"
	if e_qual >= b3:
		bkey = "overwhelming"
		brank = 4
		blabel = "Overwhelming"
	elif e_qual >= b2:
		bkey = "favored"
		brank = 3
		blabel = "Favored"
	elif e_qual >= b1:
		bkey = "even"
		brank = 2
		blabel = "Even"
	elif e_qual >= b0:
		bkey = "risky"
		brank = 1
		blabel = "Risky"
	return {"band_key": bkey, "band_rank": brank, "label": blabel, "e_qual": e_qual}


## Context menu enforcing [method GameSession._guard] modal precedence (Rule 11, AC-GL-09):
## 1. life_over (STATUS_SUCCESSION vs One-Life) -> 2. pending_perk_offer -> 3. pending_event ->
## 4. pending_mercy -> 5. normal (with non-blocking pending_tribulation_reward surfaced via goals).
static func actions(s: GameSession) -> Array:
	var out: Array = []
	if s == null or s.player == null:
		return [{"label": "Begin a new life", "command": "new", "group": "life"}]
	var is_dead: bool = s.life_over or s.playthrough_status == KarmicRules.STATUS_SUCCESSION or s.playthrough_status == KarmicRules.STATUS_ENDED or not s.player.alive
	if is_dead:
		if s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
			out.append({"label": "Inspect succession (heirs & rebirth)", "command": "succession", "group": "life"})
			var opts: Dictionary = s.succession_options()
			var heirs: Array = Array(opts.get("heirs", []))
			var added_heirs: int = 0
			for raw_h in heirs:
				if added_heirs >= 3:
					break
				if not (raw_h is Dictionary):
					continue
				var hd: Dictionary = raw_h as Dictionary
				var hid: String = str(hd.get("id", ""))
				if hid == "":
					continue
				out.append({
					"label": "Heir: %s (%s, %d karma)" % [str(hd.get("name", hid)), str(hd.get("relation", "heir")), int(hd.get("cost", 0))],
					"command": "heir %s" % hid,
					"group": "life",
				})
				added_heirs += 1
			if added_heirs == 0:
				out.append({"label": "Continue as an heir", "command": "heir", "group": "life"})
			out.append({"label": "Rebirth in a new body", "command": "rebirth", "group": "life"})
			out.append({"label": "End playthrough", "command": "end_playthrough", "group": "life"})
			return out
		return [{"label": "Begin a new life", "command": "new", "group": "life"}]
	if not s.pending_perk_offer.is_empty():
		for i in s.pending_perk_offer.size():
			var pid: String = str(s.pending_perk_offer[i])
			var pdef: Dictionary = ProgressionEdges.perk(s.gd, pid)
			var pname: String = str(pdef.get("name", pid))
			out.append({"label": "Destiny Perk %d: %s" % [i + 1, pname], "command": "commit_perk %s" % pid, "group": "perk"})
		return out
	if s.has_pending_event():
		for i in s.pending_event.choices.size():
			out.append({"label": str(s.pending_event.choices[i].label), "command": "choose %d" % (i + 1), "group": "event"})
		return out
	if s.has_pending_mercy():
		var m_tid: String = str(s.pending_mercy.get("target_id", ""))
		var m_name: String = str(s.db.get_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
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
		out.append({"label": str(g.action) if str(g.action) != "" else _short(g.text, int(cfg.label_max_chars)), "command": g.command, "group": "goal"})
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var std: Array = [
		{"label": "Cultivate 1 year", "command": "cul %d" % int(cfg.cultivate_seasons), "group": "time"},
		{"label": "Closed-door %d years" % int(cfg.closed_door_years), "command": "bequan %d" % int(cfg.closed_door_years), "group": "time"},
		{"label": "Explore %s" % place.name, "command": "explore", "group": "time"},
	]
	if can_work_here(s):
		std.append({"label": "Mission / bounty", "command": "mission", "group": "time"})
	std.append({"label": "Travel…", "command": "go", "group": "time"})
	var can_home: bool = c.location_id == c.home_id or c.has_capability(14)
	if can_home:
		std.append({"label": "Herb field", "command": "field", "group": "home"})
	std.append({"label": "Alchemy…", "command": "craft", "group": "home"})
	std.append({"label": "Refine a pháp bảo…", "command": "refine", "group": "home"})
	std.append({"label": "Draw talismans…", "command": "talisman", "group": "home"})
	if can_home:
		std.append({"label": "Formations (trận pháp)", "command": "formation", "group": "home"})
	if bool(place.get("market", false)):
		std.append({"label": "Market", "command": "market", "group": "place"})
	var people_count: int = 0
	var cur_loc: String = c.location_id
	for p in s.db.living_raw():
		if bool(p.get("alive", true)) and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)) and str(p.get("location_id", "")) == cur_loc:
			people_count += 1
	if people_count > 0:
		std.append({"label": "Talk to someone… (%d here)" % people_count, "command": "talk", "group": "place"})
	if not c.beasts.is_empty() or not c.insect_colonies.is_empty():
		var comp_total: int = c.beasts.size() + c.insect_colonies.size()
		std.append({"label": "Linh thú & Linh trùng (%d)" % comp_total, "command": "beasts", "group": "self"})
	std.append({"label": "Đạo Đồ", "command": "tree", "group": "self"})
	std.append({"label": "Character sheet", "command": "sheet", "group": "self"})
	std.append({"label": "Inventory", "command": "inv", "group": "self"})
	for a in std:
		if not seen.has(a.command):
			out.append(a)
	return out


## True when [param p] is known to the player (if [member GameSession.knowledge] exists) and is not a sealed
## secret realm (guidance-layer.md Rule 7, Formula F6, AC-GL-08).
static func _place_known_and_open(s: GameSession, p: Dictionary) -> bool:
	if p.is_empty():
		return false
	var pid: String = str(p.get("id", ""))
	if pid == "":
		return false
	if s.knowledge != null and not s.knowledge.knows_place(pid):
		return false
	if p.has("cycle"):
		var seed_str: String = str(s.db.get_record("world", "w_meta").get("seed", ""))
		if not bool(MapChange.realm_state(p, s.season_index(), seed_str).get("open", false)):
			return false
	return true


## Admissible lower bound on seasons per Euclidean tile across all ground modes of [param tg]
## (used for exact branch-and-bound nearest-place selection on continent TravelGrid).
static func _min_ground_tile_seasons(gd: GameData, tg: TravelGrid) -> float:
	var best: float = tg._unit if tg._unit > 0.0 else 0.01
	var sp: Dictionary = Dictionary(gd.file("travel_rules").get("speed", {}))
	for k in sp.keys():
		var v: Variant = sp[k]
		if v is float or v is int:
			var fv: float = float(v)
			if fv > 0.0:
				best = minf(best, 1.0 / fv)
	return best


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
		return bool(pl.get("bounties", false)) or (not sect.is_empty() and str(sect.get("hq_place_id", "")) == str(pl.get("id", "")))
	var tg: TravelGrid = TravelGrid.of(s.gd) if s.gd != null else null
	if tg != null and tg.errors.is_empty() and here.has("tile") and (here.tile is Array) and (here.tile as Array).size() >= 2:
		var a_tile := Vector2i(int(here.tile[0]), int(here.tile[1]))
		var f: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))
		var min_s_per_tile: float = _min_ground_tile_seasons(s.gd, tg) / maxf(f, 0.01)
		var cands: Array = []
		var source_places: Array = []
		if s.knowledge != null:
			for pid in s.knowledge.places:
				source_places.append(s.db.get_record("places", str(pid)))
		else:
			source_places = s.db.all("places")
		for pl in source_places:
			if pl.is_empty() or str(pl.get("id", "")) == c.location_id:
				continue
			if not _place_known_and_open(s, pl) or not is_work.call(pl):
				continue
			if not pl.has("tile") or not (pl.tile is Array) or (pl.tile as Array).size() < 2:
				continue
			var b_tile := Vector2i(int(pl.tile[0]), int(pl.tile[1]))
			cands.append({"id": str(pl.id), "tile": b_tile, "euclid": Vector2(b_tile - a_tile).length()})
		cands.sort_custom(func(x, y):
			if not is_equal_approx(float(x.euclid), float(y.euclid)):
				return float(x.euclid) < float(y.euclid)
			return str(x.id) < str(y.id))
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
			if seasons < best_seasons - 1e-9 or (is_equal_approx(seasons, best_seasons) and (best_id == "" or str(cand.id) < best_id)):
				best_seasons = seasons
				best_id = str(cand.id)
		return best_id
	# Off-continent fallback: knowledge- & open-realm-filtered road BFS.
	var seen: Dictionary = {c.location_id: true}
	var queue: Array = [c.location_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		var pl: Dictionary = s.db.get_record("places", cur)
		if cur != c.location_id and _place_known_and_open(s, pl) and is_work.call(pl):
			return cur
		for l in pl.get("links", []):
			var nxt: String = str(l.to)
			if seen.has(nxt):
				continue
			var npl: Dictionary = s.db.get_record("places", nxt)
			if not _place_known_and_open(s, npl):
				continue
			seen[nxt] = true
			queue.append(nxt)
	return ""


## The first destination step from [param from] toward [param to] ("" if unknown, sealed, unreachable, or already there).
## On continent worlds routes directly via [TravelGrid]; off-continent falls back to knowledge-filtered road BFS (GL-B05).
static func next_hop(s: GameSession, from: String, to: String) -> String:
	if s == null or s.db == null or from == to or to == "":
		return ""
	var to_p: Dictionary = s.db.get_record("places", to)
	if not _place_known_and_open(s, to_p):
		return ""
	var from_p: Dictionary = s.db.get_record("places", from)
	if from_p.is_empty():
		return ""
	var tg: TravelGrid = TravelGrid.of(s.gd) if s.gd != null else null
	if tg != null and tg.errors.is_empty() and from_p.has("tile") and to_p.has("tile"):
		var a_tile := Vector2i(int(from_p.tile[0]), int(from_p.tile[1]))
		var b_tile := Vector2i(int(to_p.tile[0]), int(to_p.tile[1]))
		if a_tile == b_tile:
			return to
		var f: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct")) if s.player != null else 1.0
		var tr: Dictionary = tg.trip(a_tile, b_tile, "ground", f)
		return to if not tr.is_empty() else ""
	# Off-continent fallback: knowledge- & open-realm-filtered road BFS.
	var prev: Dictionary = {from: ""}
	var queue: Array = [from]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if cur == to:
			break
		for l in s.db.get_record("places", cur).get("links", []):
			var nxt: String = str(l.to)
			if prev.has(nxt):
				continue
			var npl: Dictionary = s.db.get_record("places", nxt)
			if not _place_known_and_open(s, npl):
				continue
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
	var c: Character = s.player
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var sect: Dictionary = s.db.get_record("sects", c.sect_id)
	return bool(place.get("bounties", false)) or (not sect.is_empty() and sect.hq_place_id == c.location_id)


# --- Goal builders ---------------------------------------------------------------------

static func _breakthrough_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet, bottleneck: bool, rem_esc: int = 2) -> Array:
	if c.realm_index >= gd.realms().size() - 1:
		return []
	var out: Array = []
	# Progression Edges (#11, AC-GL-19a): co_duyen_left bottleneck nudge for protagonist lives.
	if s.edge and bottleneck:
		var cd_limit: int = ProgressionEdges.co_duyen_limit(gd, c.realm_index)
		var cd_used: int = int(s.co_duyen_used.get(c.realm_index, 0))
		var cd_left: int = maxi(0, cd_limit - cd_used)
		if cd_left > 0:
			out.append(_g(
				"co_duyen_nudge",
				"tip",
				"%d / %d fortuitous encounters (cơ duyên) remaining this realm." % [cd_left, cd_limit],
				"explore",
				"Seek fortuitous encounters (cơ duyên)",
				"opportunity",
				true,
				{
					"kind": "breakthrough",
					"title_key": "alert.co_duyen_nudge.title",
					"body_key": "alert.co_duyen_nudge.body",
					"params": {"left": cd_left, "limit": cd_limit, "realm_index": c.realm_index},
					"icon_key": "co_duyen",
					"target_window": "character",
					"target_subject": "co_duyen",
					"escalate_seasons": 0,
				}
			))
	var next: Dictionary = gd.realm(c.realm_index + 1)
	var tag: String = str(next.entry_requirement.item_tag)
	var pill: Dictionary = best_pill(s, tag)
	var prefix: String = "Bình cảnh! " if bottleneck else "Toward %s: " % next.name
	var sev: String = "urgent" if bottleneck else "goal"
	if not pill.is_empty():
		var chance: float = breakthrough_odds(s).chance * 100.0
		if bottleneck:
			out.append(_g("breakthrough", "urgent", "Bình cảnh reached and you hold %s: break through (%.0f%%)." % [pill.name, chance], "breakthrough", "Break through to %s (%.0f%%)" % [next.name, chance], "warning", true, {
				"kind": "breakthrough", "title_key": "alert.breakthrough.ready_title", "body_key": "alert.breakthrough.ready_body",
				"params": {"pill_name": str(pill.name), "next_realm": str(next.name), "chance_pct": chance},
				"icon_key": "breakthrough", "target_window": "character", "target_subject": "breakthrough", "escalate_seasons": 0,
			}))
			return out
		var prog: Dictionary = progress(s)
		out.append(_g("breakthrough", "tip", "%s ready for %s (%.0f%% now). Reach the bình cảnh first%s." % [pill.name, next.name, chance, _eta(gd, c, prog)], "", "", "opportunity", true, {
			"kind": "breakthrough", "title_key": "alert.breakthrough.pill_ready_title", "body_key": "alert.breakthrough.pill_ready_body",
			"params": {"pill_name": str(pill.name), "next_realm": str(next.name), "chance_pct": chance},
			"icon_key": "breakthrough", "target_window": "character", "target_subject": "breakthrough", "escalate_seasons": 0,
		}))
		return out
	var recipe: Dictionary = recipe_for_tag(gd, tag)
	if recipe.is_empty():
		out.append(_g("breakthrough", sev, "%sfind a %s (no known recipe)." % [prefix, tag], "", "", "warning" if bottleneck else "opportunity", true, {
			"kind": "breakthrough", "title_key": "alert.breakthrough.title", "body_key": "alert.breakthrough.no_recipe_body",
			"params": {"tag": tag, "next_realm": str(next.name)},
			"icon_key": "breakthrough", "target_window": "alchemy", "target_subject": "", "escalate_seasons": 0,
		}))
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
		if level + 1 >= int(recipe.min_level) and c.linh_thach >= fuel_cost:
			parts.append("craft it now (%.0f%%)" % s.alchemy.success_chance(c, sh, recipe).total)
			command = "craft %s" % recipe.id
			action = "Craft %s (%.0f%%)" % [recipe.name, s.alchemy.success_chance(c, sh, recipe).total]
		elif level + 1 >= int(recipe.min_level):
			parts.append("need %d LT cauldron fuel to craft" % fuel_cost)
	else:
		# Reserve held ripe main herbs exclusively for main-herb entries before companion pools (GL-B04a).
		var reserved: Dictionary = {}
		var ing_list: Array = Array(recipe.get("ingredients", []))
		var statuses: Array = []
		statuses.resize(ing_list.size())
		for idx in ing_list.size():
			var ing: Dictionary = ing_list[idx]
			if Alchemy.is_herb_entry(ing):
				statuses[idx] = ingredient_status(s, c, sh, ing, recipe, reserved)
		for idx in ing_list.size():
			var ing: Dictionary = ing_list[idx]
			if not Alchemy.is_herb_entry(ing):
				statuses[idx] = ingredient_status(s, c, sh, ing, recipe, reserved)
		for st in statuses:
			parts.append(st.text)
			if str(st.get("command", "")).begins_with("harvest ") or (bool(st.get("ready", false)) and bool(st.get("at_home_required", false))):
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
	out.append(_g("breakthrough", sev, text, command, action, "warning" if bottleneck else "opportunity", true, {
		"kind": "field" if has_ripe_harvest else "breakthrough",
		"title_key": "alert.breakthrough.title",
		"body_key": "alert.breakthrough.recipe_body",
		"params": {"recipe_id": str(recipe.id), "recipe_name": str(recipe.name), "next_realm": str(next.name), "bottleneck": bottleneck, "base_chance_pct": base_chance, "ripe_harvest": has_ripe_harvest},
		"icon_key": "herb_plot" if has_ripe_harvest else "breakthrough",
		"target_window": "field" if has_ripe_harvest else "alchemy",
		"target_subject": str(recipe.id),
		"escalate_seasons": rem_esc if has_ripe_harvest else 0,
	}))
	return out


## Where one recipe ingredient stands: {text, command, action, ready, have, herb, seed_price, at_home_required, ...}.
## A recipe may need several of a herb, so held, ripening and missing herbs are counted against [code]ing.qty[/code].
## Preserves `have = int(have_e)` (GL-B02), enforces away-from-home Cap #14 symmetry + `#33` Formula 3 `seed_price`
## reporting (GL-B03), and reserves held main/companion herbs without double-counting (GL-B04a).
static func ingredient_status(s: GameSession, c: Character, sh: StatSheet, ing: Dictionary, recipe: Dictionary = {}, reserved_ids: Dictionary = {}) -> Dictionary:
	var gd: GameData = s.gd
	if not Alchemy.is_herb_entry(ing):
		return _element_status(s, c, sh, ing, recipe, reserved_ids)
	var herb_id: String = str(ing.herb)
	var herb: Dictionary = gd.herb(herb_id)
	var need_age: float = float(ing.min_age)
	var qty: int = int(ing.qty)
	var label: String = "%s ≥%.0fy%s" % [herb.get("name", herb_id), need_age, " x%d" % qty if qty > 1 else ""]
	var can_tend_field_now: bool = (c.location_id == c.home_id) or c.has_capability(14)
	var seed_price: int = int(herb.get("seed_price", 0))
	# Alchemy rule 5: a main herb needs qty herbs of that herb, each at least min_age (no substitution).
	var need_e: float = float(qty)
	var ripe_held: Array = []
	for i in s.db.items_of(c.id):
		if i.kind == "herb" and int(i.get("plot", -1)) < 0 and not reserved_ids.has(str(i.id)) and i.template == herb_id and float(i.age) >= need_age - 1e-9:
			ripe_held.append(i)
	ripe_held.sort_custom(func(a, b): return float(a.age) < float(b.age) or (is_equal_approx(float(a.age), float(b.age)) and str(a.id) < str(b.id)))
	var have_e: float = float(ripe_held.size())
	for k in mini(qty, ripe_held.size()):
		reserved_ids[str(ripe_held[k].id)] = true
	var have: int = int(have_e)
	if have_e >= need_e - 1e-9:
		return {"text": "%s ✓" % label, "command": "", "action": "", "ready": true, "have": have, "herb": herb_id, "at_home_required": false}
	var growing: Array = []
	var planted: Dictionary = s.field.planted(c)
	for p in planted.keys():
		var h: Dictionary = planted[p]
		if h.template != herb_id:
			continue
		if float(h.age) >= need_age:
			return {
				"text": "%s ripe in plot %d%s" % [label, int(p), "" if can_tend_field_now else " (return home to harvest)"],
				"command": ("harvest %d" % int(p)) if can_tend_field_now else "",
				"action": ("Harvest %s (plot %d)" % [herb.get("name", herb_id), int(p)]) if can_tend_field_now else ("Return home to harvest %s (plot %d)" % [herb.get("name", herb_id), int(p)]),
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
		return {"text": "%s growing (%.1f y left)" % [label, years], "command": "", "action": "", "ready": false, "have": have, "herb": herb_id, "at_home_required": false}
	# A young herb in the bag only ages once it is planted.
	var young: Array = s.db.items_of(c.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0 and not reserved_ids.has(str(i.id)) and i.template == herb_id and float(i.age) < need_age)
	young.sort_custom(func(a, b): return float(a.age) > float(b.age))
	if not young.is_empty():
		var y: Dictionary = young[0]
		var free: bool = s.field.free_plot(c, sh) != -1
		var where: String = "plant it to keep it aging" if can_tend_field_now and free else ("free a plot and plant it" if can_tend_field_now else "plant it at home")
		return {
			"text": "%s: you hold one aged %.0fy; %s" % [label, float(y.age), where],
			"command": ("plant %s" % y.id) if (can_tend_field_now and free) else "",
			"action": "Plant your %s (%.0fy)" % [herb.get("name", herb_id), float(y.age)],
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
		if is_inf(years):
			years = 0.0
		return {
			"text": "%s growing (%d/%d, %d/%d plots full; %.1f y left)" % [label, have + growing.size(), qty, used_plots, total_plots, years],
			"command": "",
			"action": "",
			"ready": false,
			"have": have,
			"herb": herb_id,
			"seed_price": seed_price,
			"at_home_required": false,
		}
	var is_bt_recipe: bool = not recipe.is_empty() and str(Dictionary(recipe.get("effect", {})).get("type", "")) == "breakthrough"
	var home_fit: Dictionary = HerbFit.fit(gd, herb, s.db.get_record("places", c.home_id))
	var at: Dictionary = s.db.get_record("places", c.location_id)
	# Market (#20, AC-GL-17): never scan Tier-1 market shelves for breakthrough main herbs.
	var sold_here: bool = (not is_bt_recipe) and bool(at.get("market", false)) and s.market.stock(str(at.id)).any(func(i): return i.kind == "herb" and i.template == herb_id)
	if not sold_here and (not bool(home_fit.plantable) or int(herb.get("rarity", 99)) > int(gd.session().field.seed_rarity_by_realm[c.realm_index])):
		var ground: Dictionary = herb_ground_for(s, herb_id)
		if not ground.is_empty():
			var here: bool = c.location_id == str(ground.id)
			return {"text": "%s: %s; gather it at %s (a wild herb ground)" % [label, "it cannot grow at home" if not bool(home_fit.plantable) else "no seeds sold", ground.name],
				"command": "explore" if here else "go %s" % ground.id, "action": "Gather %s at %s" % [herb.get("name", herb_id), ground.name],
				"ready": false, "have": have, "herb": herb_id, "gather_at": str(ground.id), "price": market_price_estimate(s, herb_id)}
	if int(herb.get("rarity", 99)) <= int(gd.session().field.seed_rarity_by_realm[c.realm_index]) and bool(home_fit.plantable):
		return {
			"text": "%s: plant a seed (%d LT)" % [label, seed_price],
			"command": ("plant %s" % herb_id) if can_tend_field_now else "",
			"action": "Plant %s (%d LT)" % [herb.get("name", herb_id), seed_price],
			"ready": false,
			"have": have,
			"herb": herb_id,
			"seed_price": seed_price,
			"at_home_required": not can_tend_field_now,
		}
	# Seeds are not sold or cannot grow at home: for non-breakthrough recipes, check market shelves;
	# breakthrough main herbs are barred from Tier-1 shelves (market.md Rule 4, AC-GL-17).
	if not is_bt_recipe:
		var place: Dictionary = s.db.get_record("places", c.location_id)
		if bool(place.get("market", false)):
			var offers: Array = s.market.stock(place.id).filter(func(i): return i.kind == "herb" and i.template == herb_id)
			offers.sort_custom(func(a, b): return float(a.age) > float(b.age))
			if not offers.is_empty():
				var o: Dictionary = offers[0]
				var price: int = s.market.buy_price(c, sh, o, str(place.id))
				var short: int = int(ceil(need_e - have_e - 1e-9))
				return {"text": "%s: %d of %d held; this market sells mature ones at %d LT (%d more)" % [label, int(have_e), int(need_e), price, short],
					"command": "buy %s" % o.id if c.linh_thach >= price else "", "action": "Buy %s (%d LT)" % [herb.get("name", herb_id), price],
					"ready": false, "have": have, "herb": herb_id, "price": price}
	var est: int = market_price_estimate(s, herb_id)
	return {"text": "%s: no seeds sold; find one exploring or at auctions" % label, "command": "", "action": "", "ready": false, "have": have, "herb": herb_id, "price": est}


## An element-value ingredient's status (Alchemy rule 5, GL-B04a): excludes main herbs of [param recipe],
## assigns held herbs greedily (single-element first, highest value first, at most once via [param reserved_ids]),
## and plans the element's basic herb for any remaining shortfall.
static func _element_status(s: GameSession, c: Character, sh: StatSheet, ing: Dictionary, recipe: Dictionary = {}, reserved_ids: Dictionary = {}) -> Dictionary:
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
		var hdef: Dictionary = gd.herb(tpl)
		var els: Array = ItemFactory.herb_elements(hdef)
		if not els.has(el):
			continue
		var val: float = Alchemy.value_at(gd, tpl, float(i.age))
		if val <= 0.0:
			continue
		cands.append({"id": str(i.id), "el_count": els.size(), "value": val})
	cands.sort_custom(func(a, b):
		if int(a.el_count) != int(b.el_count):
			return int(a.el_count) < int(b.el_count)
		if not is_equal_approx(float(a.value), float(b.value)):
			return float(a.value) > float(b.value)
		return str(a.id) < str(b.id))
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
		return {"text": "%s: %.0f of %.0f held" % [label, have, need], "command": "", "action": "", "ready": false, "have": have}
	var t: Dictionary = gd.herb(basic)
	var mature: float = float(t.get("mature_years", 1.0))
	var n: int = int(ceil((need - have) / maxf(float(t.get("base_value", 1)), 1e-9) - 1e-9))
	# Already-counted herbs (including held ripe basic herbs) AND any held main herbs of [param recipe]
	# are excluded via [sub_reserved], so [ingredient_status] asks for [maxi(n, 1)] additional basic herbs
	# and never counts a recipe's own main herb toward a companion shortfall (Alchemy rule 11, GL-B04a).
	var sub_reserved: Dictionary = reserved_ids.duplicate()
	if not recipe.is_empty():
		for i in s.db.items_of(c.id):
			if i.kind == "herb" and int(i.get("plot", -1)) < 0 and _is_main_herb_of(recipe, str(i.template)):
				sub_reserved[str(i.id)] = true
	var st: Dictionary = ingredient_status(s, c, sh, {"herb": basic, "min_age": mature, "qty": maxi(n, 1)}, {}, sub_reserved)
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
		if not _place_known_and_open(s, p):
			continue
		if not Array(p.get("herb_grounds", [])).any(func(g): return str(g.herb) == herb_id):
			continue
		matches.append(p)
	if matches.is_empty():
		return {}
	var tg: TravelGrid = TravelGrid.of(s.gd) if s.gd != null else null
	if tg != null and tg.errors.is_empty() and here.has("tile") and (here.tile is Array) and (here.tile as Array).size() >= 2:
		var a_tile := Vector2i(int(here.tile[0]), int(here.tile[1]))
		var f: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))
		var min_s_per_tile: float = _min_ground_tile_seasons(s.gd, tg) / maxf(f, 0.01)
		var cands: Array = []
		for p in matches:
			if not p.has("tile") or not (p.tile is Array) or (p.tile as Array).size() < 2:
				continue
			var b_tile := Vector2i(int(p.tile[0]), int(p.tile[1]))
			cands.append({"place": p, "id": str(p.id), "tile": b_tile, "euclid": Vector2(b_tile - a_tile).length()})
		cands.sort_custom(func(x, y):
			if not is_equal_approx(float(x.euclid), float(y.euclid)):
				return float(x.euclid) < float(y.euclid)
			return str(x.id) < str(y.id))
		var best_p: Dictionary = {}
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
			if seasons < best_seasons - 1e-9:
				best_seasons = seasons
				best_p = cand.place
		return best_p.duplicate(true) if not best_p.is_empty() else {}
	# Off-continent fallback: knowledge-filtered road BFS, else straight-line tile distance.
	var by_id: Dictionary = {}
	for p in matches:
		by_id[str(p.id)] = p
	var seen: Dictionary = {s.player.location_id: true}
	var queue: Array = [s.player.location_id]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		if by_id.has(cur):
			return (by_id[cur] as Dictionary).duplicate(true)
		for l in s.db.get_record("places", cur).get("links", []):
			var nxt: String = str(l.to)
			if seen.has(nxt):
				continue
			var npl: Dictionary = s.db.get_record("places", nxt)
			if not _place_known_and_open(s, npl):
				continue
			seen[nxt] = true
			queue.append(nxt)
	var best: Dictionary = {}
	var best_d: int = 1 << 30
	if here.has("tile") and (here.tile is Array) and (here.tile as Array).size() >= 2:
		for p in matches:
			if not p.has("tile") or not (p.tile is Array) or (p.tile as Array).size() < 2:
				continue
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
		var here: Dictionary = s.db.get_record("places", s.player.location_id)
		if bool(here.get("market", false)):
			eff_place = s.player.location_id
		else:
			var best_m: String = ""
			var cands: Array = []
			if s.knowledge != null:
				for pid in s.knowledge.places:
					var pl: Dictionary = s.db.get_record("places", str(pid))
					if _place_known_and_open(s, pl) and bool(pl.get("market", false)):
						cands.append(str(pl.id))
			if not cands.is_empty():
				cands.sort()
				best_m = str(cands[0])
			eff_place = best_m if best_m != "" else s.player.location_id
	var h: Dictionary = s.items.herb(herb_id, float(s.gd.herb(herb_id).get("mature_years", 1.0)))
	return s.market.buy_price(s.player, s.sheet(), h, eff_place)


static func _field_goals(s: GameSession, c: Character, _gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	if c.location_id != c.home_id and not c.has_capability(14):
		return out
	var free: int = s.field.free_plot(c, sh)
	if free != -1:
		out.append(_g("plot", "tip", "Plot %d of your linh điền is empty." % free, "plant", "Plant something (plot %d is empty)" % free, "opportunity", true, {
			"kind": "field", "title_key": "alert.plot.title", "body_key": "alert.plot.body",
			"params": {"plot": free},
			"icon_key": "herb_plot", "target_window": "field", "target_subject": str(free), "escalate_seasons": 0,
		}))
	return out


static func _craft_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	for r in gd.recipes():
		if str(r.effect.type) == "breakthrough":
			continue
		if c.skill_level(Alchemy.SKILL) + 1 < int(r.min_level):
			continue
		if c.linh_thach < s.alchemy.fuel(r):
			continue
		if s.alchemy.find_ingredients(c, r).ok:
			var chance_p: float = s.alchemy.success_chance(c, sh, r).total
			out.append(_g("craft_" + str(r.id), "tip", "You can craft %s (%.0f%%)." % [r.name, chance_p], "craft %s" % r.id, "Craft %s (%.0f%%)" % [r.name, chance_p], "opportunity", true, {
				"kind": "alchemy", "title_key": "alert.craft.title", "body_key": "alert.craft.body",
				"params": {"recipe_id": str(r.id), "recipe_name": str(r.name), "chance_pct": chance_p},
				"icon_key": "cauldron", "target_window": "alchemy", "target_subject": str(r.id), "escalate_seasons": 0,
			}))
	return out


static func _gear_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	var natal_cand: Dictionary = {}
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) != "artifact":
			continue
		if c.realm_index >= 2 and c.natal_item_id == "" and natal_cand.is_empty():
			# Refining (#16, Rule 9, AC-GL-20b): exclude pure 0/0 jewellery (nhan/ngoc_boi with attack <= 0 and defense <= 0).
			var atk: float = float(it.get("attack", 0.0))
			var def_v: float = float(it.get("defense", 0.0))
			var b_id: String = str(it.get("base", it.get("template", "")))
			if (atk > 0.0 or def_v > 0.0) and b_id != "nhan" and b_id != "ngoc_boi":
				natal_cand = it
		if c.equipped.has(it.id):
			continue
		var slot: String = EquipSlots.slot_for(c, gd, s.db, sh, it)
		if slot == "":
			continue
		var where: String = "a free extra slot" if slot == EquipSlots.EXTRA else "your empty %s slot" % slot
		out.append(_g("equip_" + str(it.id), "tip", "%s is unused and fits %s." % [it.name, where], "equip %s" % it.id, "Equip %s" % it.name, "opportunity", true, {
			"kind": "gear", "title_key": "alert.equip.title", "body_key": "alert.equip.body",
			"params": {"item_id": str(it.id), "item_name": str(it.name), "slot": slot},
			"icon_key": "artifact", "target_window": "inventory", "target_subject": str(it.id), "escalate_seasons": 0,
		}))
	if not natal_cand.is_empty():
		out.append(_g(
			"natal_unattuned",
			"goal",
			"Core Formation reached with no Natal Treasure attuned: %s is eligible." % str(natal_cand.get("name", natal_cand.id)),
			"inv",
			"Attune Natal Treasure (%s)" % str(natal_cand.get("name", natal_cand.id)),
			"opportunity",
			true,
			{
				"kind": "gear",
				"title_key": "alert.natal_unattuned.title",
				"body_key": "alert.natal_unattuned.body",
				"params": {"item_id": str(natal_cand.id), "item_name": str(natal_cand.get("name", natal_cand.id))},
				"icon_key": "artifact",
				"target_window": "inventory",
				"target_subject": str(natal_cand.id),
				"escalate_seasons": 0,
			}
		))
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
	var slots: int = int(sl[clampi(c.realm_index, 0, sl.size() - 1)]) + (int(sh.total("bonus_slots")) if sh != null else 0)
	var eff: float = sh.total("reserve_eff_pct") if sh != null else 0.0
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var prof: FighterProfile = FighterCompiler.compile(c, gd, s.db, sh)
	var other_res: float = 0.0 if prof == null else float(prof.reserved)
	var skill: int = c.skill_level("tran_phap")
	var has_cap15: bool = c.has_capability(15)

	var legal_known: int = 0
	for kd in c.known_diagrams:
		if not (kd is Dictionary):
			continue
		var krec: Dictionary = Diagrams.record_of(gd, str((kd as Dictionary).get("id", "")))
		if krec.is_empty():
			continue
		var kl_eff: int = Diagrams.level_eff(gd, maxi(1, int((kd as Dictionary).get("level", 1))), skill, has_cap15, int(krec.get("max_level", 99)))
		if bool(Diagrams.can_set(krec, slots, other_res, eff, k.reserve_cap, kl_eff).ok):
			legal_known += 1

	var unset_slots: Array = []
	if foreseen_p.is_empty():
		unset_slots.append("foreseen")
	if ambush_p.is_empty():
		unset_slots.append("ambush")
	if legal_known >= 1 and not unset_slots.is_empty():
		out.append(_g(
			"formation_preset_unset",
			"tip",
			"Formation diagram preset unset (%s): assign a known combat diagram." % ", ".join(unset_slots),
			"formation",
			"Set combat formation preset",
			"opportunity",
			true,
			{
				"kind": "formation",
				"title_key": "alert.formation_preset_unset.title",
				"body_key": "alert.formation_preset_unset.body",
				"params": {"slots": unset_slots.duplicate(), "legal_known": legal_known},
				"target_window": "formations",
				"target_subject": str(unset_slots[0]),
			}
		))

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
			invalid_notes.append("%s preset (%s) is no longer owned; fights will fall back to the default line" % [slot_name, pid if pid != "" else "diagram"])
			continue
		var l_eff: int = Diagrams.level_eff(gd, maxi(1, int(preset.get("level", 1))), skill, has_cap15, int(rec.get("max_level", 99)))
		var chk: Dictionary = Diagrams.can_set(rec, slots, other_res, eff, k.reserve_cap, l_eff)
		if not bool(chk.ok):
			invalid_slots.append(slot_name)
			invalid_notes.append("%s preset (%s) invalid (%s); fights will fall back to the default line" % [slot_name, str(rec.get("name", rec.get("id", ""))), str(chk.reason)])
			continue
		if slot_name == "foreseen":
			foreseen_valid_rec = rec
			foreseen_valid_leff = l_eff

	if not invalid_slots.is_empty():
		out.append(_g(
			"formation_preset_invalid",
			"warn",
			"; ".join(invalid_notes) + ".",
			"formation",
			"Fix invalid formation preset",
			"warning",
			true,
			{
				"kind": "formation",
				"title_key": "alert.formation_preset_invalid.title",
				"body_key": "alert.formation_preset_invalid.body",
				"params": {"slots": invalid_slots.duplicate(), "reasons": invalid_notes.duplicate()},
				"target_window": "formations",
				"target_subject": str(invalid_slots[0]),
			}
		))

	if not foreseen_valid_rec.is_empty() and bool(foreseen_p.get("lay", true)):
		var open_n: int = Diagrams.open_count(foreseen_valid_rec, foreseen_valid_leff)
		var fuel_need: int = Diagrams.fuel(gd, open_n, int(foreseen_valid_rec.get("grade", 0)), foreseen_valid_leff, c.realm_index)
		if c.linh_thach < fuel_need:
			out.append(_g(
				"formation_preset_fuel_short",
				"tip",
				"Foreseen formation %s lay fuel short (%d/%d LT): will be carried at 70%% until you hold %d LT." % [
					str(foreseen_valid_rec.get("name", foreseen_valid_rec.get("id", ""))),
					c.linh_thach,
					fuel_need,
					fuel_need,
				],
				"formation",
				"Check formation lay fuel",
				"warning",
				true,
				{
					"kind": "formation",
					"title_key": "alert.formation_preset_fuel_short.title",
					"body_key": "alert.formation_preset_fuel_short.body",
					"params": {
						"diagram_id": str(foreseen_valid_rec.get("id", "")),
						"have_lt": c.linh_thach,
						"fuel_lt": fuel_need,
					},
					"target_window": "formations",
					"target_subject": "foreseen",
				}
			))
	return out


## Linh thạch with nothing to do: suggest a Cave Abode grade raise (clamped to `top_grade`, skipped when
## raise is pending), an affordable layer-1 MapWorks work or standing formation (honoring Cap #14 remotely
## for formations while keeping `beast_pen` home-bound), an artifact refine, or a talisman craft.
static func _investment_goals(s: GameSession, c: Character, gd: GameData, sh: StatSheet) -> Array:
	var out: Array = []
	var at_home: bool = c.location_id == c.home_id
	var can_remote_home: bool = at_home or c.has_capability(14)
	var mult: int = int(gd.file("session_advisor").invest_affordability_mult)
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	var home_qi: Dictionary = Dictionary(home_p.get("qi", {}))
	var rec: Dictionary = CaveAbode.home_rec(home_qi, c.id)
	if at_home and not rec.is_empty() and int(rec.get("pending", 0)) == 0 and CaveAbode.used(home_qi, c) >= CaveAbode.slots(gd, CaveAbode.grade_of(rec)) and CaveAbode.grade_of(rec) < 5:
		var g: int = CaveAbode.grade_of(rec) + 1
		if CaveAbode.is_abode(rec) and g <= CaveAbode.top_grade(gd, c.realm_index):
			var cost: int = CaveAbode.grade_cost(gd, g, c.realm_index)
			if c.linh_thach >= cost * mult:
				out.append(_g("abode_raise", "tip", "Your abode's %d slots are full: grade %d gives %d for %d LT." % [CaveAbode.slots(gd, g - 1), g, CaveAbode.slots(gd, g), cost],
					"abode raise", "Raise the abode to grade %d (%d LT)" % [g, cost], "opportunity", true, {
						"kind": "abode", "title_key": "alert.abode_raise.title", "body_key": "alert.abode_raise.body",
						"params": {"current_slots": CaveAbode.slots(gd, g - 1), "target_grade": g, "target_slots": CaveAbode.slots(gd, g), "cost_lt": cost},
						"icon_key": "abode", "target_window": "abode", "target_subject": c.home_id, "escalate_seasons": 0,
					}))
		elif not CaveAbode.is_abode(rec) and not bool(rec.get("sect", false)):
			out.append(_g("residence_up", "tip", "Your residence's %d slots are full: a grade %d residence, or a cave abode of your own, holds more." % [CaveAbode.slots(gd, g - 1), g],
				"residence buy %d" % g, "Buy a grade %d residence here" % g, "opportunity", true, {
					"kind": "abode", "title_key": "alert.residence_up.title", "body_key": "alert.residence_up.body",
					"params": {"target_grade": g},
					"icon_key": "abode", "target_window": "abode", "target_subject": c.home_id, "escalate_seasons": 0,
				}))
	if at_home and not home_qi.is_empty() and not rec.is_empty():
		var w_map: Dictionary = Dictionary(MapWorks.cfg(gd).get("works", {}))
		var mine: Dictionary = Dictionary(home_qi.get("layer1", {}).get(c.id, {}))
		var g_now: int = CaveAbode.grade_of(rec)
		for wid in w_map.keys():
			var wdef: Dictionary = Dictionary(w_map[wid])
			if int(wdef.get("layer", 2)) != 1 or str(wdef.get("stat", "")) == "share":
				continue
			var next_lv: int = int(Dictionary(mine.get(wid, {})).get("level", 0)) + 1
			if int(wdef.get("max", 0)) > 0 and next_lv > int(wdef.get("max", 0)):
				continue
			if not bool(CaveAbode.can_raise(gd, home_qi, c, "w:%s" % str(wid), next_lv, 0).ok):
				continue
			var wcost: Dictionary = MapWorks.cost(gd, str(wid), next_lv, -1)
			var wlt: int = int(round(float(wcost.lt) * CaveAbode.price_mult(gd, g_now, next_lv)))
			if int(wcost.materials) == 0 and wlt > 0 and c.linh_thach >= wlt * mult:
				out.append(_g("abode_work_suggest", "tip", "%s level %d can be built at your abode for %d LT." % [str(wdef.get("name", wid)), next_lv, wlt],
					"work build %s" % str(wid), "Build %s level %d (%d LT)" % [str(wdef.get("name", wid)), next_lv, wlt], "opportunity", true, {
						"kind": "abode", "title_key": "alert.abode_work_suggest.title", "body_key": "alert.abode_work_suggest.body",
						"params": {"work_id": str(wid), "name": str(wdef.get("name", wid)), "level": next_lv, "cost_lt": wlt},
						"icon_key": "abode", "target_window": "abode", "target_subject": str(wid), "escalate_seasons": 0,
					}))
				break
	if can_remote_home:
		for f in s.formations.config().formations:
			var ck: Dictionary = s.formations.can_build(c, f.id)
			if ck.ok and c.linh_thach >= int(ck.cost.lt) * mult:
				var lv: int = s.formations.level(c, f.id) + 1
				out.append(_g("formation_" + str(f.id), "tip", "%s level %d: %s for %d LT." % [f.name, lv, gd.format_mod(str(f.stat), float(f.per_level) * float(lv)), int(ck.cost.lt)],
					"formation build %s" % f.id, "Raise %s to level %d (%d LT)" % [f.name, lv, int(ck.cost.lt)], "opportunity", true, {
						"kind": "formation", "title_key": "alert.formation_build.title", "body_key": "alert.formation_build.body",
						"params": {"formation_id": str(f.id), "name": str(f.name), "level": lv, "cost_lt": int(ck.cost.lt)},
						"icon_key": "formation", "target_window": "abode", "target_subject": str(f.id), "escalate_seasons": 0,
					}))
				break
	var tier: int = c.realm_index
	for b in gd.artifacts_file().bases:
		var rk: Dictionary = s.refinery.check(c, b.id, tier)
		if rk.ok and c.linh_thach >= int(rk.fuel) * mult:
			out.append(_g("refine", "tip", "You can refine a %s (%.0f%%, fuel from %d LT)." % [gd.artifact_tier(tier).name, s.refinery.success_chance(c, sh, tier).total, int(rk.fuel)],
				"refine", "Refine a %s…" % gd.artifact_tier(tier).name, "opportunity", true, {
					"kind": "gear", "title_key": "alert.refine.title", "body_key": "alert.refine.body",
					"params": {"tier": tier, "fuel_lt": int(rk.fuel)},
					"icon_key": "artifact", "target_window": "inventory", "target_subject": str(b.id), "escalate_seasons": 0,
				}))
			break
	if s.talismans != null:
		var tal_count: int = 0
		for it in s.db.items_of(c.id):
			if str(it.get("kind", "")) == "talisman":
				tal_count += maxi(1, int(it.get("qty", 1)))
		if tal_count == 0 and not c.known_talisman_patterns.is_empty():
			var base_ink: int = int(s.talismans.config().get("base_ink_by_tier", [10, 30, 100, 300, 1000])[clampi(tier, 0, 4)])
			if c.linh_thach >= base_ink * mult:
				out.append(_g("talisman_low", "tip", "You carry no talismans; draw a talisman from your known patterns.",
					"talisman", "Draw talismans…", "opportunity", true, {
						"kind": "gear", "title_key": "alert.talisman_low.title", "body_key": "alert.talisman_low.body",
						"params": {"count": 0, "patterns": c.known_talisman_patterns.size()},
						"icon_key": "talisman", "target_window": "inventory", "target_subject": "talisman", "escalate_seasons": 0,
					}))
	return out


# --- Helpers ---------------------------------------------------------------------------

## The best-quality pill the player owns with this breakthrough tag, or {}.
static func best_pill(s: GameSession, tag: String) -> Dictionary:
	var pill: Dictionary = {}
	for it in s.db.items_of(s.player.id):
		if it.kind == "pill" and str(s.gd.recipe(str(it.template)).effect.get("tag", "")) == tag:
			if pill.is_empty() or int(it.quality) > int(pill.quality):
				pill = it
	return pill.duplicate(true)   # a copy, never the live record (ADR-0006 decision 3)


## The recipe whose effect carries [param tag], or {}.
static func recipe_for_tag(gd: GameData, tag: String) -> Dictionary:
	for r in gd.recipes():
		if str(r.effect.get("tag", "")) == tag:
			return r
	return {}


static func _eta(gd: GameData, c: Character, prog: Dictionary) -> String:
	var levels_left: int = Ladder.band(gd, c.realm_index)[1] - c.level
	if levels_left <= 0 or int(prog.seasons_to_stage) < 0:
		return ""
	return " (%d levels to go)" % levels_left


static func _stat_name(gd: GameData, stat: String) -> String:
	for def in gd.thien_phu_defs():
		if def.id == stat:
			return str(def.name)
	return stat


static func _short(text: String, max_chars: int) -> String:
	var cut: int = text.find(". ")
	var t: String = text if cut == -1 else text.substr(0, cut)
	return t if t.length() <= max_chars else t.substr(0, max_chars - 1) + "…"


static func _g(id: String, severity: String, text: String, command: String, action: String = "", group: String = "", snoozable: Variant = null, extra: Dictionary = {}) -> Dictionary:
	var eff_group: String = group
	if eff_group == "":
		eff_group = "warning" if severity in ["urgent", "warn"] else "opportunity"
	var eff_snooze: bool = (eff_group != "blocking") if snoozable == null else bool(snoozable)
	var base_id: String = id.get_slice(":", 0)
	var def_kind: String = _default_alert_kind(base_id)
	var def_icon: String = _default_alert_icon(def_kind)
	var def_win: String = _default_alert_window(def_kind)
	var rec := {
		"id": id,
		"kind": def_kind,
		"group": eff_group,
		"severity": severity,
		"title_key": "alert.%s.title" % base_id,
		"body_key": "alert.%s.body" % base_id,
		"params": {},
		"icon_key": def_icon,
		"target_window": def_win,
		"target_subject": id.substr(base_id.length() + 1) if id.contains(":") else "",
		"snoozable": eff_snooze,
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
	if base_id in ["succession", "perk_pick", "event", "mercy"]:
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
	if base_id.begins_with("equip_") or base_id.begins_with("treasure_") or base_id in ["natal_unattuned", "refine", "talisman_low"]:
		return "gear"
	if base_id == "combat_low_zero_qi_ehp":
		return "combat"
	if base_id == "money":
		return "money"
	return "technique"


static func _default_alert_icon(kind: String) -> String:
	match kind:
		"modal": return "alert_event"
		"lifespan": return "hourglass"
		"health": return "heart"
		"toxicity": return "pill_tox"
		"heart_demon": return "heart_demon"
		"breakthrough": return "breakthrough"
		"field": return "herb_plot"
		"alchemy": return "cauldron"
		"abode": return "abode"
		"market_auction": return "auction_gavel"
		"claim_box": return "claim_box"
		"companion": return "beast_paw"
		"formation": return "formation"
		"dao_do": return "dao_do"
		"dao": return "dao"
		"tribulation": return "tribulation"
		"sect": return "sect"
		"quest": return "quest"
		"gear": return "artifact"
		"combat": return "combat_shield"
		"money": return "spirit_stone"
		_: return "character"


static func _default_alert_window(kind: String) -> String:
	match kind:
		"modal": return "event"
		"lifespan", "health", "toxicity", "heart_demon", "breakthrough", "combat", "technique": return "character"
		"field": return "field"
		"alchemy": return "alchemy"
		"abode": return "abode"
		"market_auction", "claim_box": return "market"
		"companion": return "beasts"
		"formation": return "formations"
		"dao_do": return "dao_do"
		"dao": return "dao"
		"tribulation": return "tribulation"
		"sect": return "sect"
		"quest": return "quests"
		"gear": return "inventory"
		"money": return "quests"
		_: return ""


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
static func _build_focus_shared_ctx(s: GameSession) -> Dictionary:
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
static func focus_preview(s: GameSession, focus: String, params: Dictionary = {}) -> Dictionary:
	return _focus_preview_impl(s, focus, params, {})


static func _focus_preview_impl(s: GameSession, focus: String, params: Dictionary, shared: Dictionary) -> Dictionary:
	var canonical: String = _canonical_focus_name(focus)
	if s == null or s.player == null or s.gd == null or s.db == null:
		return _empty_focus_preview(canonical, params, "focus.reason.no_game")
	var p_hash: String = _focus_params_hash(params)
	var cache_key: String = "%d|focus:%s|%s" % [s.state_revision, canonical, p_hash]
	if s._read_cache.has(cache_key):
		return (s._read_cache[cache_key] as Dictionary).duplicate(true)

	var ctx: Dictionary = shared if not shared.is_empty() else _build_focus_shared_ctx(s)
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
	var e_qual_eff: float = _focus_known_enemy_e_qual(s, params)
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
			if not can_work_here(s):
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
			elif not _place_known_and_open(s, dest_p):
				can_ok = false
				reason_key = "focus.reason.destination_unavailable"
			else:
				var route_s: float = _known_route_seasons(s, here, dest_p, sh, how)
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
				recipe = recipe_for_tag(gd, str(gd.realm(c.realm_index + 1).entry_requirement.item_tag))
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
				var t_tier: int = clampi(int(params.get("tier", c.realm_index)), 0, 4)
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
			var bt_odds: Dictionary = breakthrough_odds(s, params)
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


static func _focus_params_hash(params: Dictionary) -> String:
	if params.is_empty():
		return "0"
	var keys: Array = params.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k in keys:
		parts.append("%s=%s" % [str(k), str(params[k])])
	return str(RngUtils.stable_hash("fp:" + "|".join(parts)))


static func _focus_pulse_chance(s: GameSession, place: Dictionary, sh: StatSheet, bonus: float) -> float:
	var cfg: Dictionary = s.gd.event_templates().random_event_chance
	var chance: float = float(cfg.base) + float(cfg.per_danger) * float(place.get("danger", 1)) + bonus
	var cd_left: int = maxi(0, ProgressionEdges.co_duyen_limit(s.gd, s.player.realm_index) - int(s.co_duyen_used.get(s.player.realm_index, 0))) if s.edge else 0
	if s.edge and CultivationRules.at_bottleneck(s.player, s.gd) and cd_left > 0:
		chance += float(ProgressionEdges.config(s.gd).player.co_duyen_bottleneck_event_bonus) * maxf(0.0, 1.0 + float(sh.total("co_duyen_pct")) / 100.0)
	return clampf(chance, 0.0, 1.0)


static func _focus_known_enemy_e_qual(s: GameSession, params: Dictionary) -> float:
	if params.has("e_qual"):
		return clampf(float(params["e_qual"]), 0.0, 1.0)
	if params.has("enemy_rating"):
		var rp: float = _peek_rating(s, s.player.to_dict())
		var dr: float = rp - float(params["enemy_rating"])
		return 1.0 / (1.0 + pow(10.0, clampf(-dr / 400.0, -30.0, 30.0)))
	var eid: String = str(params.get("enemy_id", ""))
	if eid != "" and s.db != null:
		var erec: Dictionary = s.db.get_record("people", eid)
		if not erec.is_empty() and bool(erec.get("alive", true)):
			var qual: Dictionary = _qualitative_combat_band(s, erec, FightRequest.Situation.FORESEEN)
			return float(qual.e_qual)
	return -1.0


static func _known_route_seasons(s: GameSession, from_p: Dictionary, to_p: Dictionary, sh: StatSheet, how: String = "ground") -> float:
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
			if not _place_known_and_open(s, s.db.get_record("places", nxt)):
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
static func onboarding_trigger_active(s: GameSession, hint_id: String, ui_context: Dictionary = {}) -> bool:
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
			return _has_foreseen_pending_combat(s)
		"hint_first_market_auction":
			if open_screen == "market" or bool(ui_context.get("market_open", false)):
				return true
			return _has_announced_or_open_auction(s)
		"hint_first_abode":
			return open_screen == "abode" or bool(ui_context.get("abode_open", false))
	return false


## Returns deep copies of all contextual onboarding hints whose first-use trigger is currently active.
static func active_onboarding_hints(s: GameSession, ui_context: Dictionary = {}) -> Array:
	var out: Array = []
	for h in ONBOARDING_HINTS:
		var hid: String = str(h.id)
		if onboarding_trigger_active(s, hid, ui_context):
			out.append((h as Dictionary).duplicate(true))
	return out


static func _has_foreseen_pending_combat(s: GameSession) -> bool:
	if s == null or not s.has_pending_event():
		return false
	for raw_ch in Array(s.pending_event.get("choices", [])):
		if not (raw_ch is Dictionary):
			continue
		var chk: Dictionary = Dictionary((raw_ch as Dictionary).get("check", {}))
		if str(chk.get("type", "")) == "combat":
			var sit_str: String = str(chk.get("situation", s.pending_event.get("situation", "foreseen")))
			if _parse_fight_situation(sit_str) == FightRequest.Situation.FORESEEN:
				return true
	return false


static func _has_announced_or_open_auction(s: GameSession) -> bool:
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
