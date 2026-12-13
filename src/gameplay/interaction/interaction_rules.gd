class_name InteractionRules
extends RefCounted
## Pure static calculation helpers for NPC Interaction & Dialogue (#30) + 19 Trait [code]verb:[/code] hooks.
## Implements Formula A (acceptance score + term breakdown), Formula B (attitude change, gift fall-off, yearly drift),
## Formula C (teaching insight), Formula D (trade band visibility), Formula E (threat check), Formula F (loan cap),
## F7 trait conflict costs, trait [code]verb:[/code] side gating, haggle no-arbitrage clamp, and verb preconditions.
## Every gameplay constant is read from [code]assets/data/npc_interactions.json[/code]; zero side effects.
##
## Usage:
## [codeblock]
## var verb := InteractionRules.verb_def(gd, "teach")
## var res := InteractionRules.acceptance_score(gd, db, verb, player, sheet, npc, 0.0)
## print(res.accept, res.score, res.parts)
## [/codeblock]

## Data file id for interaction verbs and tuning knobs.
const INTERACTIONS_FILE := "npc_interactions"
## Canonical attitude bands in ascending order (GDD Rule 13).
const BAND_ORDER := ["hostile", "cold", "neutral", "warm", "friendly", "close"]
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
## Minimum age required on both sides for any romantic or dual-cultivation verb (Wave 1 P0).
const ROMANCE_MIN_AGE := 18.0
## Golden Core (Kết Đan) realm index threshold for bối phận realm parity checks.
const KET_DAN_REALM_INDEX := 2
## Age threshold above which youthful-visage targets require bối phận realm parity.
const HIGH_REALM_AGE_THRESHOLD := 150.0
## Marital statuses that permanently block courtship (dao_lu / charm).
const STRUCTURAL_MARITAL_BLOCKS := ["married", "vowed", "vowed_widow", "solitary"]
## Marital statuses that permanently block dual cultivation even outside courtship.
const DUAL_CULT_MARITAL_BLOCKS := ["vowed", "vowed_widow", "solitary"]
## High-rank sect leadership titles that are structurally non-romanceable unless explicitly flagged romance_open.
const CLOSED_HIGH_RANKS := ["thai_thuong", "retired_head", "tong_chu"]
## Senior sect ranks bound by a `celibate_elders` sect vow (Quán abbots, elders, and guest elders).
const CELIBATE_ELDER_RANKS := [
	"tong_chu",
	"truong_lao",
	"thai_thuong",
	"pho_tong",
	"pho_tong_chu",
	"retired_head",
	"khach_khanh",
]
## Extra attitude threshold above the `close` floor required for `dao_lu` proposals in `sect_restricted` sects.
const SECT_RESTRICTED_DAO_LU_ATTITUDE_BONUS := 10
## English fallback labels for attitude bands when no [Loc] runtime is injected.
const BAND_EN_LABELS := {
	"hostile": "hostile",
	"cold": "cold",
	"neutral": "neutral",
	"warm": "warm",
	"friendly": "friendly",
	"close": "close",
}
## English fallback templates for structured interaction lock/block reasons when headless or before PO sync.
const REASON_EN_TEMPLATES := {
	"elderly": "Elderly visage.",
	"underage": "Requires both parties to be at least 18 years old.",
	"kin": "Kin cannot enter romantic ties.",
	"su_do": "Master and disciple cannot enter romantic ties.",
	"married": "Already bound to another Dao Companion.",
	"vowed": "Bound by a vow of celibacy.",
	"vowed_widow": "Bound by a vow of fidelity.",
	"solitary": "Walks a solitary path.",
	"celibate_strict": "Bound by a strict celibate sect vow.",
	"celibate_elders": "Senior elders of this sect are bound by a celibate vow.",
	"actor_celibate_strict": "Your sect's strict celibate vow forbids romantic ties.",
	"actor_celibate_elders": "Your senior rank in this sect is bound by a celibate vow.",
	"high_rank_closed": "High-rank elder is not open to romance.",
	"dual_cultivation_requires_dao_lu":
	"Requires Dao Companion bond outside dual-cultivation sects or mutual dual-cultivator peers.",
	"invalid_pair": "Cannot form a Dao Companion bond with this target.",
	"missing_or_dead": "Target is no longer alive.",
	"realm_parity": "Requires closer realm parity (within 1 realm, or Golden Core+ standing).",
	"band_min": "Requires attitude {band}.",
	"band_max": "Requires attitude at most {band}.",
	"sect_restricted_attitude": "Requires attitude {att}+ (sect-restricted elder approval).",
	"met": "Meet {name} first.",
	"realm_above_player": "Requires higher realm than yours.",
	"realm_below_player": "Requires target below your realm.",
	"realm_at_most_player": "Target realm is above yours.",
	"can_teach": "Cannot teach you at your realm.",
	"has_spare_items": "Has no spare items.",
	"not_hostile": "Hostile attitude.",
	"same_sect": "Must belong to the same sect.",
	"npc_in_sect": "Target belongs to no sect.",
	"player_loose": "Requires loose cultivator.",
	"ties_enabled": "Relationships system disabled.",
	"notable_either": "Requires a notable cultivator.",
	"not_notable": "Requires at least one notable cultivator.",
	"target_no_living_master": "Already has a living master.",
	"neither_has_dao_lu": "Already has a living Dao companion.",
	"has_open_obligation": "No open obligation.",
	"settled_place": "Requires a settled place.",
	"has_known_other": "No other known person to ask about.",
	"player_has_giftable": "Requires an unequipped item (rarity {rarity}+).",
	"season_limit": "Season limit reached ({used}/{max}).",
	"cooldown": "Cooldown: {seasons} season(s).",
	"teach_yearly_limit": "Already taught you this year.",
	"mercy_waiting": "A mercy decision is waiting.",
	"event_waiting": "An event is waiting.",
	"not_enough_focus": "Not enough focus time left this season.",
}


## Returns the loaded [code]npc_interactions.json[/code] root Dictionary (or {} if absent).
static func data(gd: GameData) -> Dictionary:
	return gd.file(INTERACTIONS_FILE) if (gd != null and gd.registry.has_file(INTERACTIONS_FILE)) else {}


## Returns the tuning knobs Dictionary from [code]npc_interactions.json["knobs"][/code].
static func knobs(gd: GameData) -> Dictionary:
	return Dictionary(data(gd).get("knobs", {}))


## Returns all verb definition records from [code]npc_interactions.json["verbs"][/code].
static func verbs(gd: GameData) -> Array:
	return Array(data(gd).get("verbs", []))


## Returns the verb record matching [param verb_id], or {} if not found.
static func verb_def(gd: GameData, verb_id: String) -> Dictionary:
	for raw in verbs(gd):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == verb_id:
			return raw as Dictionary
	return {}


## Returns only base verb records (those without a [code]trait_hook[/code]).
static func base_verb_defs(gd: GameData) -> Array:
	return verbs(gd).filter(func(v): return v is Dictionary and str((v as Dictionary).get("trait_hook", "")) == "")


## Returns only trait-hook verb records (those carrying a non-empty [code]trait_hook[/code]).
static func trait_verb_defs(gd: GameData) -> Array:
	return verbs(gd).filter(func(v): return v is Dictionary and str((v as Dictionary).get("trait_hook", "")) != "")


## Rounds halves away from zero (Formula B [code]round_half_up[/code]).
static func round_half_up(x: float) -> int:
	return int(floorf(x + 0.5 + 1e-9)) if x >= 0.0 else -int(floorf(-x + 0.5 + 1e-9))


## Base-2 logarithm clamped above zero to avoid NaN/INF.
static func log2f(x: float) -> float:
	return log(maxf(x, 1e-9)) / log(2.0)


## Returns the attitude band name ("hostile", "cold", "neutral", "warm", "friendly", "close")
## for integer [param attitude] (GDD Rule 13, AC-NI-21).
static func attitude_band(gd: GameData, attitude: int) -> String:
	return DialogueVoice.attitude_band(gd, attitude)


## Returns the ascending rank (0..5) of [param band], or -1 if unknown.
static func band_rank(band: String) -> int:
	return BAND_ORDER.find(band)


## Returns the merged remembered-deed flags Dictionary for [param npc] (reads both [code]flags[/code]
## and [code]interaction_flags[/code] for save compatibility).
static func npc_flags(npc: Dictionary) -> Dictionary:
	var out: Dictionary = Dictionary(npc.get("interaction_flags", {})).duplicate()
	var f: Dictionary = Dictionary(npc.get("flags", {}))
	for k in f.keys():
		out[k] = f[k]
	return out


## Returns the Formula A trait term [code]round(k_tr * log2(m))[/code] (AC-NI-06: -33 at M=0.1, +23 at M=5).
static func trait_term_for_m(gd: GameData, m: float) -> float:
	return roundf(float(knobs(gd).get("k_tr", 10.0)) * log2f(m))


static func _trait_weight_min(gd: GameData, npc: Dictionary, tag: String) -> float:
	if gd == null or not gd.registry.has_file(NpcTraits.FILE):
		return 1.0
	var m: float = NpcTraits.choice_weight(gd, npc, [tag], 1.0)
	return 0.1 if m <= 0.0 else m


## Formula A: computes the deterministic acceptance score and term breakdown for [param verb]
## with [param npc] (GDD Rule 6, AC-NI-05, AC-NI-06).
## Returns [code]{score, accept, parts, m, m_raw, never, delta_r, trait_term}[/code].
static func acceptance_score(
	gd: GameData,
	db: WorldDB,
	verb: Dictionary,
	player: Character,
	player_sheet: StatSheet,
	npc: Dictionary,
	sect_standing: float,
	extra_flag_mods: Dictionary = {},
	sub_kind: String = "",
	season_now: int = -1
) -> Dictionary:
	var k: Dictionary = knobs(gd)
	var b_v: int = int(verb.get("b_v", 0))
	var sub_map: Dictionary = Dictionary(verb.get("sub_b_v", {}))
	if sub_kind != "" and sub_map.has(sub_kind):
		b_v = int(sub_map[sub_kind])
	var att: int = int(npc.get("attitude", 0))
	var mi_luc: float = (
		player_sheet.effective("mi_luc", player) if player_sheet != null else float(player.base_stat("mi_luc"))
	)
	var delta_r: int = int(npc.get("realm_index", 0)) - player.realm_index
	var tags: Array = Array(verb.get("tags", []))
	var m_raw: float = (
		NpcTraits.choice_weight(gd, npc, tags, 1.0)
		if (not tags.is_empty() and gd != null and gd.registry.has_file(NpcTraits.FILE))
		else 1.0
	)
	var is_never: bool = not tags.is_empty() and m_raw <= 0.0
	var m_eff: float = 0.1 if is_never else m_raw
	var tr_term: float = trait_term_for_m(gd, m_eff)
	var never_term: float = float(k.get("never_trait_penalty", -100.0)) if is_never else 0.0
	var att_term: float = float(k.get("k_att", 1.0)) * float(att)
	var pr_term: float = float(k.get("k_pr", 0.25)) * (mi_luc - 50.0)
	var gap_term: float = float(int(verb.get("g_v", 0)) * absi(delta_r))
	var st_eff: float = sect_standing if str(npc.get("sect_id", "")) != "" else 0.0
	var st_term: float = float(k.get("k_st", 0.2)) * st_eff
	var parts: Array = [
		{"key": "base", "label": "Base ask", "value": float(b_v)},
		{"key": "attitude", "label": "Attitude (%+d)" % att, "value": att_term},
		{"key": "presence", "label": "Presence (%.0f)" % mi_luc, "value": pr_term},
		{"key": "realm_gap", "label": "Realm gap (%d)" % absi(delta_r), "value": gap_term},
		{"key": "traits", "label": "Traits (M=%.2f)" % m_eff, "value": tr_term},
	]
	if is_never:
		parts.append({"key": "trait_never", "label": "Trait refusal (never)", "value": never_term})
	if st_term != 0.0:
		parts.append({"key": "standing", "label": "Sect standing (%.0f)" % st_eff, "value": st_term})
	var flags: Dictionary = npc_flags(npc)
	var flag_sum: float = 0.0
	var fmods: Dictionary = Dictionary(verb.get("flag_mods", {}))
	for fk in fmods.keys():
		var fks: String = str(fk)
		var mod_v: float = float(fmods[fk])
		var active: bool = false
		if fks == "dao_lu_tie":
			active = db != null and player != null and Ties.has_pin(db, player.id, str(npc.get("id", "")), "dao_lu")
		elif flags.has(fks):
			var fv: Variant = flags[fks]
			if typeof(fv) == TYPE_BOOL:
				active = bool(fv)
			elif fks == "clan_invoked" and season_now >= 0 and (typeof(fv) == TYPE_INT or typeof(fv) == TYPE_FLOAT):
				active = int(fv) > season_now
			else:
				active = fv != null
		if active and mod_v != 0.0:
			flag_sum += mod_v
			parts.append({"key": "flag:" + fks, "label": "Flag: %s" % fks, "value": mod_v})
	for ek in extra_flag_mods.keys():
		var ev: float = float(extra_flag_mods[ek])
		if ev != 0.0:
			flag_sum += ev
			parts.append({"key": "extra:" + str(ek), "label": str(ek), "value": ev})
	var total: float = float(b_v) + att_term + pr_term + gap_term + tr_term + never_term + st_term + flag_sum
	return {
		"score": total,
		"accept": (not is_never) and total >= 0.0,
		"parts": parts,
		"m": m_eff,
		"m_raw": m_raw,
		"never": is_never,
		"delta_r": delta_r,
		"trait_term": tr_term
	}


## Formula B: computes integer attitude delta from [param base_delta] and presence offset [param pr]
## ([code]eff(mi_luc) - 50[/code]). Positive gains scale with presence and round half up;
## negative losses NEVER scale with presence (AC-NI-10).
static func attitude_delta(gd: GameData, base_delta: float, pr: float) -> int:
	if base_delta <= 0.0:
		return int(roundf(base_delta))
	return round_half_up(base_delta * maxf(0.0, 1.0 + float(knobs(gd).get("k_ch", 0.01)) * pr))


## Formula B: attitude gain from greeting after [param n_greet] prior greetings this year.
static func greet_delta(gd: GameData, pr: float, n_greet: int) -> int:
	return attitude_delta(gd, float(knobs(gd).get("greet_gain", 2.0)) * pow(0.5, float(maxi(0, n_greet))), pr)


## Formula B: attitude gain from a gift of value [param value] to [param npc] after [param n_gift]
## prior gifts this year (AC-NI-09). Returns 0 for worthless gifts ([param value] <= 0).
static func gift_delta(gd: GameData, value: int, npc: Dictionary, pr: float, n_gift: int) -> int:
	if value <= 0:
		return 0
	var w_r: float = float(gd.realm_budget(int(npc.get("realm_index", 0))).get("linh_thach_max", 80))
	var base: float = (
		float(knobs(gd).get("gift_gain", 15.0))
		* (1.0 - exp(-float(value) / maxf(w_r, 1.0)))
		* _trait_weight_min(gd, npc, "greedy")
		* pow(0.5, float(maxi(0, n_gift)))
	)
	return attitude_delta(gd, base, pr)


## Formula B (yearly drift): moves [param current_att] by [code]yearly_drift_step[/code] (1) toward
## [param opinion_val] (AC-NI-11), clamped to [code]relationship_min..relationship_max[/code].
static func yearly_drift(gd: GameData, current_att: int, opinion_val: float) -> int:
	var k: Dictionary = knobs(gd)
	var step: int = maxi(1, int(k.get("yearly_drift_step", 1)))
	var lo: int = int(k.get("relationship_min", -100))
	var hi: int = int(k.get("relationship_max", 100))
	var diff: int = int(roundf(opinion_val)) - current_att
	return clampi(current_att + (mini(step, absi(diff)) * signi(diff) if diff != 0 else 0), lo, hi)


## Formula C: returns the next-season [code]cultivation_speed_pct[/code] bonus (percentage points, e.g. 20.0)
## from a teacher at [param teacher_realm] instructing a student at [param student_realm] (AC-NI-13).
static func teaching_insight_pct(gd: GameData, teacher_realm: int, student_realm: int) -> float:
	return 100.0 * float(knobs(gd).get("ins_base", 0.10)) * (1.0 + float(maxi(0, teacher_realm - student_realm)))


## Returns true if [param tech_def] is restricted to members of its owning sect (GDD Rule 9, AC-NI-14).
static func is_sect_technique(tech_def: Dictionary) -> bool:
	return (
		bool(tech_def.get("sect_only", false))
		or str(tech_def.get("origin", "")).to_lower() == "sect"
		or str(tech_def.get("sect_id", "")) != ""
		or str(tech_def.get("sect", "")) != ""
		or str(tech_def.get("sect_key", "")) != ""
		or str(tech_def.get("source", "")).begins_with("sect:")
	)


## Returns the list of techniques [param teacher] can copy as a manual lesson for [param player]
## (unlearned by player, usable by player's root per Công Pháp Rule 8, and excluding sect techniques
## unless player shares the teacher's sect — AC-NI-14).
static func teachable_manuals(_gd: GameData, teacher: Dictionary, player: Character) -> Array:
	var out: Array = []
	var techs: Dictionary = Dictionary(teacher.get("techniques", {}))
	var t_sect: String = str(teacher.get("sect_id", ""))
	for key in techs.keys():
		var tid: String = str(key)
		if player.techniques.has(tid) or not (techs[key] is Dictionary):
			continue
		var entry: Dictionary = techs[key]
		var def: Dictionary = Dictionary(entry.get("def", {}))
		if def.is_empty() or not CongPhap.usable(player, def):
			continue
		if is_sect_technique(def):
			var req_sect: String = str(def.get("sect_id", t_sect))
			if req_sect == "" or player.sect_id != req_sect:
				continue
		out.append({"tech_id": tid, "name": str(def.get("name", tid)), "def": def, "layer": int(entry.get("layer", 1))})
	out.sort_custom(func(a, b): return str(a.tech_id) < str(b.tech_id))
	return out


## GDD Rule 9: true when [param teacher] is above [param player]'s realm, or at the same realm
## with at least one teachable technique manual [param player] lacks.
static func can_teach(gd: GameData, teacher: Dictionary, player: Character) -> bool:
	var t_realm: int = int(teacher.get("realm_index", 0))
	return (
		t_realm > player.realm_index
		or (t_realm == player.realm_index and not teachable_manuals(gd, teacher, player).is_empty())
	)


## Formula E: computes threat success probability [code]p = clamp(q + k_th * log2(M_cautious), p_min, p_max)[/code]
## from player win share [param q] and target's cautious trait weight (AC-NI-18).
static func threat_chance(gd: GameData, q: float, npc: Dictionary) -> Dictionary:
	var k: Dictionary = knobs(gd)
	var m_caut: float = _trait_weight_min(gd, npc, "cautious")
	var p: float = clampf(
		q + float(k.get("k_th", 0.10)) * log2f(m_caut),
		float(k.get("threat_p_min", 0.05)),
		float(k.get("threat_p_max", 0.95))
	)
	return {"p": p, "q": q, "m_cautious": m_caut}


## Formula F: maximum spirit stones [param npc] can lend ([code]min(floor(loan_share * W_r), purse)[/code], AC-NI-15).
static func loan_cap(gd: GameData, npc: Dictionary) -> int:
	var w_r: float = float(gd.realm_budget(int(npc.get("realm_index", 0))).get("linh_thach_max", 80))
	return mini(
		int(floorf(float(knobs(gd).get("loan_share", 0.50)) * w_r)),
		maxi(0, int(floorf(float(npc.get("linh_thach", 0.0)))))
	)


## Maximum spirit stones that can be wagered between [param player] and [param npc]
## ([code]min(player_purse, npc_purse, floor(wager_max_share * W_r))[/code]).
static func wager_cap(gd: GameData, player: Character, npc: Dictionary) -> int:
	var w_r: float = float(gd.realm_budget(int(npc.get("realm_index", 0))).get("linh_thach_max", 80))
	return mini(
		mini(maxi(0, player.linh_thach), maxi(0, int(floorf(float(npc.get("linh_thach", 0.0)))))),
		int(floorf(float(knobs(gd).get("wager_max_share", 0.25)) * w_r))
	)


## Applies the [code]haggle[/code] trait verb multipliers with Market F1 universal bounds clamping
## ([param min_buy_floor] >= 0.84x, [param max_sell_ceil] <= 0.792x) and a strict no-arbitrage clamp
## guaranteeing [code]buy > sell[/code]. When [param exempt] is true (on-continent raw goods and
## [code]linh_thach_khoang[/code], market.md Rule 6 / AC-MK-07b), skips haggle multipliers completely.
static func haggle_prices(
	gd: GameData,
	base_buy: int,
	base_sell: int,
	haggled: bool,
	min_buy_floor: int = 1,
	max_sell_ceil: int = -1,
	exempt: bool = false
) -> Dictionary:
	var b: int = maxi(1, base_buy)
	var s: int = maxi(1, base_sell)
	if exempt:
		return {"buy": b, "sell": s}
	if haggled:
		var k: Dictionary = knobs(gd)
		b = maxi(1, int(ceilf(float(base_buy) * float(k.get("haggle_buy_mult", 0.90)) - 1e-6)))
		s = maxi(1, int(floorf(float(base_sell) * float(k.get("haggle_sell_mult", 1.05)) + 1e-6)))
		if min_buy_floor > 1:
			b = maxi(min_buy_floor, b)
		if max_sell_ceil >= 1:
			s = mini(max_sell_ceil, s)
	if s >= b:
		s = maxi(1, b - 1)
		if s >= b:
			b = s + 1
	return {"buy": b, "sell": s}


## Formula D: filters [param npc]'s unequipped spare items by attitude band (AC-NI-16).
## Common spare goods (<= median rarity): [code]neutral[/code]; better (> median): [code]friendly[/code];
## treasures (kind == "treasure" or rarity >= 5): [code]close[/code]. Hostile/cold trade nothing.
## Returns [code]{shown, locked, band, median_rarity}[/code].
static func trade_items_for(gd: GameData, db: WorldDB, npc: Dictionary) -> Dictionary:
	var cur_band: String = attitude_band(gd, int(npc.get("attitude", 0)))
	var cur_rank: int = band_rank(cur_band)
	var tb: Dictionary = Dictionary(
		knobs(gd).get("trade_bands", {"common": "neutral", "better": "friendly", "treasure": "close"})
	)
	var common_b: String = str(tb.get("common", "neutral"))
	var better_b: String = str(tb.get("better", "friendly"))
	var treasure_b: String = str(tb.get("treasure", "close"))
	var npc_id: String = str(npc.get("id", ""))
	if db == null or npc_id == "":
		return {"shown": [], "locked": [], "band": cur_band, "median_rarity": 0.0}
	var equipped: Array = Array(npc.get("equipped", []))
	var spares: Array = []
	var rarities: Array = []
	for it in db.items_of(npc_id):
		if (
			equipped.has(str(it.get("id", "")))
			or bool(it.get("bound", false))
			or bool(it.get("reserved", false))
			or bool(it.get("consigned", false))
			or bool(it.get("shelf_protected", false))
		):
			continue
		if (
			(bool(it.get("is_phu_bao", false)) and int(it.get("charges", 0)) <= 0)
			or (str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0)
		):
			continue
		var r: int = ItemRarity.of(gd, it)
		spares.append({"item": it, "rarity": r})
		rarities.append(r)
	if spares.is_empty():
		return {"shown": [], "locked": [], "band": cur_band, "median_rarity": 0.0}
	rarities.sort()
	var n: int = rarities.size()
	var median: float = (
		float(rarities[n / 2]) if (n % 2 == 1) else (0.5 * (float(rarities[n / 2 - 1]) + float(rarities[n / 2])))
	)
	var shown: Array = []
	var locked: Array = []
	for entry in spares:
		var it: Dictionary = entry.item
		var r: int = int(entry.rarity)
		var need: String = (
			treasure_b
			if (str(it.get("kind", "")) == "treasure" or r >= 5)
			else (better_b if float(r) > median else common_b)
		)
		if cur_rank >= band_rank(need):
			shown.append(it)
		else:
			locked.append({"item": it, "band_needed": need})
	return {"shown": shown, "locked": locked, "band": cur_band, "median_rarity": median}


## NPC Traits F7: computes heart-demon and standing costs when [param player_rec] acts against
## their own traits on a verb carrying [param tags] (GDD Rule 7, AC-NI-07).
## Returns [code]{n_with, n_against, tam_ma_raw, standing_pen, cost_mult}[/code].
static func f7_trait_conflict(gd: GameData, player_rec: Dictionary, tags: Array, heart_demon_used: float) -> Dictionary:
	if tags.is_empty() or gd == null or not gd.registry.has_file(NpcTraits.FILE):
		return {"n_with": 0, "n_against": 0, "tam_ma_raw": 0.0, "standing_pen": 0, "cost_mult": 1.0}
	var al: Dictionary = NpcTraits.choice_alignment(gd, player_rec, tags)
	var n_with: int = int(al.get("with", 0))
	var n_against: int = int(al.get("against", 0))
	var k: Dictionary = knobs(gd)
	return {
		"n_with": n_with,
		"n_against": n_against,
		"tam_ma_raw":
		minf(
			float(k.get("f7_tm_a", 2.0)) * float(n_against),
			maxf(0.0, float(k.get("f7_tm_cap", 6.0)) - maxf(0.0, heart_demon_used))
		),
		"standing_pen": int(k.get("f7_st_a", 3)) * n_against,
		"cost_mult":
		pow(
			1.0 - float(k.get("f7_in_char_discount", 0.10)), float(mini(n_with, int(k.get("f7_in_char_max_traits", 2))))
		),
	}


## Returns true if [param verb] is unlocked by trait [code]verb:[/code] side gating ([code]self[/code],
## [code]other[/code], or [code]either[/code]); always true for base verbs (empty [code]trait_hook[/code]).
static func check_trait_side(gd: GameData, player_rec: Dictionary, npc_rec: Dictionary, verb: Dictionary) -> bool:
	if str(verb.get("trait_hook", "")) == "":
		return true
	if gd == null or not gd.registry.has_file(NpcTraits.FILE):
		return false
	return NpcTraits.available_verbs(gd, player_rec, npc_rec, [verb]).has(str(verb.get("id", "")))


## Returns the remaining focus yield fraction [code]clamp(1.0 - season_time_used, 0.0, 1.0)[/code] (GDD Rule 4).
static func focus_yield_share(season_time_used: float) -> float:
	return clampf(1.0 - season_time_used, 0.0, 1.0)


## Returns true if enough focus time remains this season to execute a verb costing [param verb_time] (GDD Rule 4).
static func has_focus_time(season_time_used: float, verb_time: float) -> bool:
	return verb_time <= 0.0 or (1.0 - season_time_used) + 1e-6 >= verb_time


## Returns true if [param pid] currently has a living [code]dao_lu[/code] tie in [param db].
static func has_living_dao_lu(db: WorldDB, pid: String) -> bool:
	return Ties.dao_lu_of(db, pid) != ""


## Returns true if [param pid] currently has a living [code]dao_lu[/code] tie with someone other than [param exclude_id].
static func has_living_dao_lu_other_than(db: WorldDB, pid: String, exclude_id: String) -> bool:
	var partner: String = Ties.dao_lu_of(db, pid)
	return partner != "" and partner != exclude_id


## Returns true if [param a_id] and [param b_id] share a [code]kin[/code] tie or parent/child link.
static func shares_kin_relation(
	db: WorldDB, a_id: String, a_rec: Dictionary, b_id: String, b_rec: Dictionary
) -> bool:
	if a_id == "" or b_id == "" or a_id == b_id:
		return false
	if db != null:
		if Ties.has_pin(db, a_id, b_id, "kin"):
			return true
		if db.children_of(a_id).has(b_id) or db.children_of(b_id).has(a_id):
			return true
	if str(a_rec.get("parent_id", "")) == b_id or str(b_rec.get("parent_id", "")) == a_id:
		return true
	return false


## Returns true if [param a_id] and [param b_id] share an active [code]su_do[/code] (master-disciple) relationship
## in either direction (via [Ties] pin or [code]master_id[/code]).
static func shares_su_do_relation(
	db: WorldDB, a_id: String, a_rec: Dictionary, b_id: String, b_rec: Dictionary
) -> bool:
	if a_id == "" or b_id == "" or a_id == b_id:
		return false
	if db != null:
		if Ties.has_pin(db, a_id, b_id, "su_do"):
			return true
		if Ties.master_of(db, a_id) == b_id or Ties.master_of(db, b_id) == a_id:
			return true
	if str(a_rec.get("master_id", "")) == b_id or str(b_rec.get("master_id", "")) == a_id:
		return true
	return false


static func _person_has_trait(rec: Dictionary, trait_id: String) -> bool:
	if rec.is_empty() or trait_id == "":
		return false
	if NpcTraits.held(rec).has(trait_id):
		return true
	var traits_arr: Variant = rec.get("traits", null)
	if traits_arr is Array and (traits_arr as Array).has(trait_id):
		return true
	return false


static func _actor_record(db: WorldDB, actor: Variant) -> Dictionary:
	var rec: Dictionary = {}
	if actor is Character:
		var c := actor as Character
		rec = c.to_dict()
		if db != null and c.id != "":
			var db_rec: Dictionary = db.peek_record("people", c.id)
			for k in [
				"parent_id",
				"master_id",
				"marital_status",
				"visual_age_band",
				"sect_id",
				"sect_rank",
				"authored_rank",
				"rank",
			]:
				if not rec.has(k) and db_rec.has(k):
					rec[k] = db_rec[k]
	elif actor is Dictionary:
		rec = (actor as Dictionary).duplicate(false)
		var aid: String = str(rec.get("id", ""))
		if db != null and aid != "":
			var db_rec: Dictionary = db.peek_record("people", aid)
			for k in [
				"parent_id",
				"master_id",
				"marital_status",
				"visual_age_band",
				"age",
				"realm_index",
				"sect_id",
				"sect_rank",
				"authored_rank",
				"rank",
				"npc_traits",
			]:
				if not rec.has(k) and db_rec.has(k):
					rec[k] = db_rec[k]
	return rec


static func _append_unique(arr: Array, val: String) -> void:
	if val != "" and not arr.has(val):
		arr.append(val)


static func _append_reason_item(items: Array, code: String, params: Dictionary = {}) -> void:
	if code == "":
		return
	for raw in items:
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			if str(d.get("code", "")) == code and Dictionary(d.get("params", {})) == params:
				return
	items.append({"code": code, "params": params.duplicate(true)})


static func _person_ranks(rec: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key in ["authored_rank", "sect_rank", "rank"]:
		var rk: String = str(rec.get(key, "")).strip_edges().to_lower()
		if rk != "" and not out.has(rk):
			out.append(rk)
	return out


static func _has_any_rank(ranks: Array[String], rank_set: Array) -> bool:
	for rk in ranks:
		if rk in rank_set:
			return true
	return false


static func _celibacy_block_code(policy: String, rank_or_ranks: Variant) -> String:
	if policy == "celibate_strict":
		return "celibate_strict"
	if policy == "celibate_elders":
		if rank_or_ranks is Array:
			for rk in rank_or_ranks as Array:
				if str(rk).strip_edges().to_lower() in CELIBATE_ELDER_RANKS:
					return "celibate_elders"
		elif str(rank_or_ranks).strip_edges().to_lower() in CELIBATE_ELDER_RANKS:
			return "celibate_elders"
	return ""


## Resolves an attitude band id ([code]hostile..close[/code]) into the active locale via [param loc]
## ([code]ui.interact.band.<band>[/code]), falling back to English when [param loc] is null or uncatalogued.
static func localized_band(band: String, loc: Variant = null) -> String:
	var key_slug: String = band.strip_edges().to_lower()
	if key_slug == "":
		return ""
	var po_key: String = "ui.interact.band." + key_slug
	if loc is Object and (loc as Object).has_method(&"has_key") and bool((loc as Object).call(&"has_key", po_key)):
		return str((loc as Object).call(&"t", po_key))
	return str(BAND_EN_LABELS.get(key_slug, band))


## Resolves a structured interaction reason item ([code]{code, params}[/code]) through [param loc]
## ([code]ui.interact.reason.<code>[/code]), falling back to clean English when [param loc] is null.
static func localized_reason(item: Dictionary, loc: Variant = null) -> String:
	var code: String = str(item.get("code", "")).strip_edges()
	if code == "":
		return str(item.get("fallback", ""))
	var raw_params: Dictionary = (
		Dictionary(item.get("params", {})).duplicate(true) if item.get("params", null) is Dictionary else {}
	)
	if raw_params.has("band"):
		raw_params["band"] = localized_band(str(raw_params["band"]), loc)
	var po_key: String = "ui.interact.reason." + code
	if loc is Object and (loc as Object).has_method(&"has_key") and bool((loc as Object).call(&"has_key", po_key)):
		return str((loc as Object).call(&"t", po_key, raw_params))
	var tpl: String = str(REASON_EN_TEMPLATES.get(code, str(item.get("fallback", code))))
	for pk in raw_params.keys():
		tpl = tpl.replace("{%s}" % str(pk), str(raw_params[pk]))
	return tpl


## Resolves and joins an array of structured [code]reason_items[/code] via [method localized_reason].
static func localized_reasons(items: Array, loc: Variant = null) -> String:
	var parts: Array = []
	for raw_it in items:
		if raw_it is Dictionary:
			var txt: String = localized_reason(raw_it as Dictionary, loc)
			if txt != "" and not parts.has(txt):
				parts.append(txt)
	return "; ".join(parts)


static func _band_min_attitude(gd: GameData, band_name: String, default_floor: int = 60) -> int:
	if gd != null:
		var bands: Variant = knobs(gd).get("attitude_bands", null)
		if bands is Array:
			for raw_b in bands as Array:
				if raw_b is Array and (raw_b as Array).size() >= 2 and str((raw_b as Array)[1]) == band_name:
					return int((raw_b as Array)[0])
	return default_floor


## Unified romance & dual-cultivation eligibility gate distinguishing permanent structural blocks
## ([code]structural_block == true[/code] -> verb MUST be hidden, never shown greyed-out) from
## attainable gates ([code]band_min[/code], [code]realm_parity[/code] -> verb may be shown greyed-out
## with a clear tooltip).
##
## [param mode] is one of [code]"dao_lu"[/code] (default), [code]"charm"[/code], or
## [code]"propose_dual_cultivation"[/code]. Returns
## [code]{eligible, structural_block, structural_codes, structural_reasons, attainable_codes, attainable_reasons, reason_items, structural_reason_items, attainable_reason_items, are_spouses, reason}[/code].
static func is_romance_eligible(
	gd: GameData, db: WorldDB, actor: Variant, target: Dictionary, mode: String = "dao_lu"
) -> Dictionary:
	var s_codes: Array = []
	var s_reasons: Array = []
	var s_items: Array = []
	var a_codes: Array = []
	var a_reasons: Array = []
	var a_items: Array = []

	var actor_rec: Dictionary = _actor_record(db, actor)
	var actor_id: String = str(actor_rec.get("id", ""))
	var target_id: String = str(target.get("id", ""))
	var actor_age: float = float(actor_rec.get("age", ROMANCE_MIN_AGE))
	var target_age: float = float(target.get("age", ROMANCE_MIN_AGE))
	var actor_realm: int = int(actor_rec.get("realm_index", 0))
	var target_realm: int = int(target.get("realm_index", 0))
	var romance_open: bool = bool(target.get("romance_open", false))
	var target_ranks: Array[String] = _person_ranks(target)
	var target_marital: String = str(target.get("marital_status", "single")).strip_edges().to_lower()
	if target_marital == "":
		target_marital = "single"
	var actor_marital: String = str(actor_rec.get("marital_status", "single")).strip_edges().to_lower()
	if actor_marital == "":
		actor_marital = "single"

	var target_sect_id: String = str(target.get("sect_id", ""))
	var target_sect: Dictionary = (
		db.peek_record("sects", target_sect_id) if (db != null and target_sect_id != "") else {}
	)
	var target_policy: String = str(target_sect.get("marriage_policy", "open")).strip_edges().to_lower()
	if target_policy == "":
		target_policy = "open"
	var target_cel_code: String = _celibacy_block_code(target_policy, target_ranks)

	var actor_sect_id: String = str(actor_rec.get("sect_id", ""))
	var actor_ranks: Array[String] = _person_ranks(actor_rec)
	var actor_sect: Dictionary = (
		db.peek_record("sects", actor_sect_id) if (db != null and actor_sect_id != "") else {}
	)
	var actor_policy: String = str(actor_sect.get("marriage_policy", "open")).strip_edges().to_lower()
	if actor_policy == "":
		actor_policy = "open"
	var actor_cel_code: String = _celibacy_block_code(actor_policy, actor_ranks)

	var are_spouses: bool = (
		db != null
		and actor_id != ""
		and target_id != ""
		and Ties.has_pin(db, actor_id, target_id, "dao_lu")
		and bool(target.get("alive", true))
	)

	# --- Permanent Structural Blocks (MUST HIDE verb completely) ---
	if _QCommon.is_elderly_visage(gd, target):
		_append_unique(s_codes, "elderly")
		_append_unique(s_reasons, "Elderly visage.")
		_append_reason_item(s_items, "elderly")
	if actor_age < ROMANCE_MIN_AGE or target_age < ROMANCE_MIN_AGE:
		_append_unique(s_codes, "underage")
		_append_unique(s_reasons, "Requires both parties to be at least 18 years old.")
		_append_reason_item(s_items, "underage")
	if shares_kin_relation(db, actor_id, actor_rec, target_id, target):
		_append_unique(s_codes, "kin")
		_append_unique(s_reasons, "Kin cannot enter romantic ties.")
		_append_reason_item(s_items, "kin")
	if shares_su_do_relation(db, actor_id, actor_rec, target_id, target):
		_append_unique(s_codes, "su_do")
		_append_unique(s_reasons, "Master and disciple cannot enter romantic ties.")
		_append_reason_item(s_items, "su_do")

	if mode == "propose_dual_cultivation":
		if target_marital in DUAL_CULT_MARITAL_BLOCKS or actor_marital in DUAL_CULT_MARITAL_BLOCKS:
			var vow_code: String = target_marital if target_marital in DUAL_CULT_MARITAL_BLOCKS else actor_marital
			_append_unique(s_codes, vow_code)
			_append_unique(s_reasons, "Bound by a vow or solitary path.")
			_append_reason_item(s_items, vow_code)
		if (
			has_living_dao_lu_other_than(db, target_id, actor_id)
			or has_living_dao_lu_other_than(db, actor_id, target_id)
			or ((target_marital == "married" or actor_marital == "married") and not are_spouses)
		):
			_append_unique(s_codes, "married")
			_append_unique(s_reasons, "Already bound to another Dao Companion.")
			_append_reason_item(s_items, "married")
		if target_cel_code != "" and not romance_open and not are_spouses:
			_append_unique(s_codes, target_cel_code)
			_append_unique(
				s_reasons,
				(
					"Bound by a strict celibate sect vow."
					if target_cel_code == "celibate_strict"
					else "Senior elders of this sect are bound by a celibate vow."
				)
			)
			_append_reason_item(s_items, target_cel_code)
		if actor_cel_code != "" and not are_spouses:
			_append_unique(s_codes, actor_cel_code)
			_append_unique(
				s_reasons,
				(
					"Your sect's strict celibate vow forbids romantic ties."
					if actor_cel_code == "celibate_strict"
					else "Your senior rank in this sect is bound by a celibate vow."
				)
			)
			_append_reason_item(
				s_items, "actor_celibate_strict" if actor_cel_code == "celibate_strict" else "actor_celibate_elders"
			)
		if not are_spouses:
			if _has_any_rank(target_ranks, CLOSED_HIGH_RANKS) and not romance_open:
				_append_unique(s_codes, "high_rank_closed")
				_append_unique(s_reasons, "High-rank elder is not open to romance.")
				_append_reason_item(s_items, "high_rank_closed")
			var sect_allows: bool = target_policy == "dual_cultivation"
			var mutual_trait: bool = (
				_person_has_trait(actor_rec, "dual_cultivator") and _person_has_trait(target, "dual_cultivator")
			)
			if not sect_allows and not mutual_trait:
				_append_unique(s_codes, "dual_cultivation_requires_dao_lu")
				_append_unique(
					s_reasons,
					"Requires Dao Companion bond outside dual-cultivation sects or mutual dual-cultivator peers."
				)
				_append_reason_item(s_items, "dual_cultivation_requires_dao_lu")
	else:
		# dao_lu & charm
		if (
			target_marital in STRUCTURAL_MARITAL_BLOCKS
			or actor_marital in STRUCTURAL_MARITAL_BLOCKS
			or has_living_dao_lu(db, target_id)
			or has_living_dao_lu(db, actor_id)
		):
			var m_code: String = (
				target_marital
				if target_marital in STRUCTURAL_MARITAL_BLOCKS
				else (actor_marital if actor_marital in STRUCTURAL_MARITAL_BLOCKS else "married")
			)
			_append_unique(s_codes, m_code)
			_append_unique(s_reasons, "Already bound by marriage or vow.")
			_append_reason_item(s_items, m_code)
		if target_cel_code != "" and not romance_open:
			_append_unique(s_codes, target_cel_code)
			_append_unique(
				s_reasons,
				(
					"Bound by a strict celibate sect vow."
					if target_cel_code == "celibate_strict"
					else "Senior elders of this sect are bound by a celibate vow."
				)
			)
			_append_reason_item(s_items, target_cel_code)
		if actor_cel_code != "":
			_append_unique(s_codes, actor_cel_code)
			_append_unique(
				s_reasons,
				(
					"Your sect's strict celibate vow forbids romantic ties."
					if actor_cel_code == "celibate_strict"
					else "Your senior rank in this sect is bound by a celibate vow."
				)
			)
			_append_reason_item(
				s_items, "actor_celibate_strict" if actor_cel_code == "celibate_strict" else "actor_celibate_elders"
			)
		if _has_any_rank(target_ranks, CLOSED_HIGH_RANKS) and not romance_open:
			_append_unique(s_codes, "high_rank_closed")
			_append_unique(s_reasons, "High-rank elder is not open to romance.")
			_append_reason_item(s_items, "high_rank_closed")

	# --- Attainable Gates (CAN show greyed-out with clear tooltip) ---
	var check_parity: bool = not (mode == "propose_dual_cultivation" and are_spouses)
	if check_parity and (target_realm >= KET_DAN_REALM_INDEX or target_age >= HIGH_REALM_AGE_THRESHOLD):
		var parity_ok: bool = (
			absi(actor_realm - target_realm) <= 1
			or (romance_open and actor_realm >= KET_DAN_REALM_INDEX and target_realm >= KET_DAN_REALM_INDEX)
		)
		if not parity_ok:
			_append_unique(a_codes, "realm_parity")
			_append_unique(a_reasons, "Requires closer realm parity (within 1 realm, or Golden Core+ standing).")
			_append_reason_item(a_items, "realm_parity")

	var target_att: int = int(target.get("attitude", 0))
	var cur_band: String = attitude_band(gd, target_att) if gd != null else "neutral"
	if mode == "propose_dual_cultivation":
		var need_b: String = "friendly" if are_spouses else "close"
		if band_rank(cur_band) < band_rank(need_b):
			_append_unique(a_codes, "band_min")
			_append_unique(a_reasons, "Requires attitude %s." % need_b)
			_append_reason_item(a_items, "band_min", {"band": need_b})
	elif mode == "dao_lu":
		if band_rank(cur_band) < band_rank("close"):
			_append_unique(a_codes, "band_min")
			_append_unique(a_reasons, "Requires attitude close.")
			_append_reason_item(a_items, "band_min", {"band": "close"})
		if target_policy == "sect_restricted" or actor_policy == "sect_restricted":
			var close_floor: int = _band_min_attitude(gd, "close", 60)
			var bonus_att: int = int(
				knobs(gd).get("sect_restricted_dao_lu_attitude_bonus", SECT_RESTRICTED_DAO_LU_ATTITUDE_BONUS)
			)
			var req_att: int = close_floor + bonus_att
			if target_att < req_att:
				_append_unique(a_codes, "sect_restricted_attitude")
				_append_unique(a_reasons, "Requires attitude %d+ (sect-restricted elder approval)." % req_att)
				_append_reason_item(a_items, "sect_restricted_attitude", {"att": req_att})

	var is_struct: bool = not s_codes.is_empty()
	var is_elig: bool = (not is_struct) and a_codes.is_empty()
	var primary_reason: String = "; ".join(s_reasons) if is_struct else "; ".join(a_reasons)
	var primary_items: Array = s_items if is_struct else a_items
	return {
		"eligible": is_elig,
		"structural_block": is_struct,
		"structural_codes": s_codes,
		"structural_reasons": s_reasons,
		"structural_reason_items": s_items,
		"attainable_codes": a_codes,
		"attainable_reasons": a_reasons,
		"attainable_reason_items": a_items,
		"reason_items": primary_items,
		"are_spouses": are_spouses,
		"reason": primary_reason,
	}


## Shared event-side Dao Companion pair gate wrapping [method is_romance_eligible].
## Handles an existing identical living spouse pair idempotently
## ([code]{already_spouses: true, eligible: true, structural_block: false}[/code]).
## When [param require_attainable] is false (authored story arcs), structural blocks
## (age < 18 on either side, kin, su_do, competing living spouse, vows, strict/elder celibacy,
## elderly visage, closed high rank) STILL block unconditionally.
static func can_pair_dao_lu_in_event(
	gd: GameData, db: WorldDB, actor_id: String, target_id: String, require_attainable: bool = true
) -> Dictionary:
	if db == null or actor_id == "" or target_id == "" or actor_id == target_id:
		var inv_items: Array = [{"code": "invalid_pair", "params": {}}]
		return {
			"eligible": false,
			"already_spouses": false,
			"structural_block": true,
			"structural_codes": ["invalid_pair"],
			"structural_reasons": [localized_reason(inv_items[0])],
			"attainable_codes": [],
			"attainable_reasons": [],
			"reason_items": inv_items,
			"reason": localized_reason(inv_items[0]),
		}
	var actor_rec: Dictionary = db.peek_record("people", actor_id)
	var target_rec: Dictionary = db.peek_record("people", target_id)
	if (
		actor_rec.is_empty()
		or target_rec.is_empty()
		or not bool(actor_rec.get("alive", true))
		or not bool(target_rec.get("alive", true))
	):
		var dead_items: Array = [{"code": "missing_or_dead", "params": {}}]
		return {
			"eligible": false,
			"already_spouses": false,
			"structural_block": true,
			"structural_codes": ["missing_or_dead"],
			"structural_reasons": [localized_reason(dead_items[0])],
			"attainable_codes": [],
			"attainable_reasons": [],
			"reason_items": dead_items,
			"reason": localized_reason(dead_items[0]),
		}
	var actor_age: float = float(actor_rec.get("age", ROMANCE_MIN_AGE))
	var target_age: float = float(target_rec.get("age", ROMANCE_MIN_AGE))
	var already_spouses: bool = (
		Ties.has_pin(db, actor_id, target_id, "dao_lu")
		and actor_age >= ROMANCE_MIN_AGE
		and target_age >= ROMANCE_MIN_AGE
		and not shares_kin_relation(db, actor_id, actor_rec, target_id, target_rec)
		and not shares_su_do_relation(db, actor_id, actor_rec, target_id, target_rec)
	)
	if already_spouses:
		return {
			"eligible": true,
			"already_spouses": true,
			"structural_block": false,
			"structural_codes": [],
			"structural_reasons": [],
			"attainable_codes": [],
			"attainable_reasons": [],
			"reason_items": [],
			"reason": "",
		}
	var rel: Dictionary = is_romance_eligible(gd, db, actor_rec, target_rec, "dao_lu")
	var s_codes: Array = Array(rel.get("structural_codes", [])).duplicate()
	var s_reasons: Array = Array(rel.get("structural_reasons", [])).duplicate()
	var s_items: Array = Array(rel.get("structural_reason_items", [])).duplicate(true)
	# For NPC-NPC event pairs, enforce target-side structural rules (elderly visage, closed high rank) symmetrically.
	if not bool(actor_rec.get("is_player", false)) and not bool(target_rec.get("is_player", false)):
		var rev: Dictionary = is_romance_eligible(gd, db, target_rec, actor_rec, "dao_lu")
		for c_code in Array(rev.get("structural_codes", [])):
			_append_unique(s_codes, str(c_code))
		for c_rsn in Array(rev.get("structural_reasons", [])):
			_append_unique(s_reasons, str(c_rsn))
		for c_it in Array(rev.get("structural_reason_items", [])):
			if c_it is Dictionary:
				_append_reason_item(
					s_items, str((c_it as Dictionary).get("code", "")), Dictionary((c_it as Dictionary).get("params", {}))
				)
	var a_codes: Array = Array(rel.get("attainable_codes", [])).duplicate()
	var a_reasons: Array = Array(rel.get("attainable_reasons", [])).duplicate()
	var a_items: Array = Array(rel.get("attainable_reason_items", [])).duplicate(true)
	var is_struct: bool = not s_codes.is_empty()
	var is_elig: bool = (not is_struct) and (a_codes.is_empty() if require_attainable else true)
	var out_items: Array = s_items if is_struct else (a_items if require_attainable else [])
	var out_reason: String = (
		"; ".join(s_reasons) if is_struct else ("; ".join(a_reasons) if require_attainable else "")
	)
	return {
		"eligible": is_elig,
		"already_spouses": false,
		"structural_block": is_struct,
		"structural_codes": s_codes,
		"structural_reasons": s_reasons,
		"attainable_codes": a_codes,
		"attainable_reasons": a_reasons,
		"reason_items": out_items,
		"reason": out_reason,
	}


## Evaluates every precondition in [param verb]["requirements"] against [param player] and [param npc].
## Optional [param ctx] may provide precomputed [code]has_open_obligation[/code] and [code]has_known_other[/code].
## Distinguishes permanent structural blocks ([code]structural_block: true[/code] -> hide verb) from
## attainable gates ([code]structural_block: false[/code] -> may show greyed-out tooltip).
## Returns [code]{ok, structural_block, structural_reasons, attainable_reasons, reasons, reason_items, structural_reason_items, attainable_reason_items, reason}[/code].
static func check_requirements(
	gd: GameData, db: WorldDB, verb: Dictionary, player: Character, npc: Dictionary, ctx: Dictionary = {}
) -> Dictionary:
	var reasons: Array = []
	var s_reasons: Array = []
	var a_reasons: Array = []
	var reason_items: Array = []
	var s_items: Array = []
	var a_items: Array = []
	var structural_block: bool = false
	var npc_id: String = str(npc.get("id", ""))
	var band: String = attitude_band(gd, int(npc.get("attitude", 0)))
	for raw_req in Array(verb.get("requirements", [])):
		if not (raw_req is Dictionary):
			continue
		var req: Dictionary = raw_req as Dictionary
		match str(req.get("type", "")):
			"met":
				if not bool(npc.get("met_player", false)):
					var m_name: String = str(npc.get("name", "them"))
					var m_msg: String = "Meet %s first." % m_name
					_append_unique(reasons, m_msg)
					_append_unique(a_reasons, m_msg)
					_append_reason_item(reason_items, "met", {"name": m_name})
					_append_reason_item(a_items, "met", {"name": m_name})
			"realm_above_player":
				if int(npc.get("realm_index", 0)) <= player.realm_index:
					_append_unique(reasons, "Requires higher realm than yours.")
					_append_unique(a_reasons, "Requires higher realm than yours.")
					_append_reason_item(reason_items, "realm_above_player")
					_append_reason_item(a_items, "realm_above_player")
			"realm_below_player":
				if int(npc.get("realm_index", 0)) >= player.realm_index:
					_append_unique(reasons, "Requires target below your realm.")
					_append_unique(a_reasons, "Requires target below your realm.")
					_append_reason_item(reason_items, "realm_below_player")
					_append_reason_item(a_items, "realm_below_player")
			"realm_at_most_player":
				if int(npc.get("realm_index", 0)) > player.realm_index:
					_append_unique(reasons, "Target realm is above yours.")
					_append_unique(a_reasons, "Target realm is above yours.")
					_append_reason_item(reason_items, "realm_at_most_player")
					_append_reason_item(a_items, "realm_at_most_player")
			"can_teach":
				if not can_teach(gd, npc, player):
					_append_unique(reasons, "Cannot teach you at your realm.")
					_append_unique(a_reasons, "Cannot teach you at your realm.")
					_append_reason_item(reason_items, "can_teach")
					_append_reason_item(a_items, "can_teach")
			"has_spare_items":
				var tr: Dictionary = trade_items_for(gd, db, npc)
				if Array(tr.shown).is_empty() and Array(tr.locked).is_empty():
					_append_unique(reasons, "Has no spare items.")
					_append_unique(a_reasons, "Has no spare items.")
					_append_reason_item(reason_items, "has_spare_items")
					_append_reason_item(a_items, "has_spare_items")
			"band_min":
				var need_b: String = str(req.get("band", "neutral"))
				if band_rank(band) < band_rank(need_b):
					var b_msg: String = "Requires attitude %s." % need_b
					_append_unique(reasons, b_msg)
					_append_unique(a_reasons, b_msg)
					_append_reason_item(reason_items, "band_min", {"band": need_b})
					_append_reason_item(a_items, "band_min", {"band": need_b})
			"band_max":
				var max_b: String = str(req.get("band", "close"))
				if band_rank(band) > band_rank(max_b):
					var bm_msg: String = "Requires attitude at most %s." % max_b
					_append_unique(reasons, bm_msg)
					_append_unique(a_reasons, bm_msg)
					_append_reason_item(reason_items, "band_max", {"band": max_b})
					_append_reason_item(a_items, "band_max", {"band": max_b})
			"not_hostile":
				if band == "hostile":
					_append_unique(reasons, "Hostile attitude.")
					_append_unique(a_reasons, "Hostile attitude.")
					_append_reason_item(reason_items, "not_hostile")
					_append_reason_item(a_items, "not_hostile")
			"same_sect":
				if player.sect_id == "" or player.sect_id != str(npc.get("sect_id", "")):
					_append_unique(reasons, "Must belong to the same sect.")
					_append_unique(a_reasons, "Must belong to the same sect.")
					_append_reason_item(reason_items, "same_sect")
					_append_reason_item(a_items, "same_sect")
			"npc_in_sect":
				if str(npc.get("sect_id", "")) == "":
					_append_unique(reasons, "Target belongs to no sect.")
					_append_unique(a_reasons, "Target belongs to no sect.")
					_append_reason_item(reason_items, "npc_in_sect")
					_append_reason_item(a_items, "npc_in_sect")
			"player_loose":
				if player.sect_id != "":
					_append_unique(reasons, "Requires loose cultivator.")
					_append_unique(a_reasons, "Requires loose cultivator.")
					_append_reason_item(reason_items, "player_loose")
					_append_reason_item(a_items, "player_loose")
			"ties_enabled":
				if not Ties.enabled(gd):
					structural_block = true
					_append_unique(reasons, "Relationships system disabled.")
					_append_unique(s_reasons, "Relationships system disabled.")
					_append_reason_item(reason_items, "ties_enabled")
					_append_reason_item(s_items, "ties_enabled")
			"notable_either":
				if db == null or not (Ties.notable(gd, db, player.id) or Ties.notable(gd, db, npc_id)):
					_append_unique(reasons, "Requires a notable cultivator.")
					_append_unique(a_reasons, "Requires a notable cultivator.")
					_append_reason_item(reason_items, "notable_either")
					_append_reason_item(a_items, "notable_either")
			"target_no_living_master":
				if db != null and Ties.master_of(db, npc_id) != "":
					_append_unique(reasons, "Already has a living master.")
					_append_unique(a_reasons, "Already has a living master.")
					_append_reason_item(reason_items, "target_no_living_master")
					_append_reason_item(a_items, "target_no_living_master")
			"neither_has_dao_lu":
				if has_living_dao_lu(db, player.id) or has_living_dao_lu(db, npc_id):
					structural_block = true
					_append_unique(reasons, "Already has a living Dao companion.")
					_append_unique(s_reasons, "Already has a living Dao companion.")
					_append_reason_item(reason_items, "neither_has_dao_lu")
					_append_reason_item(s_items, "neither_has_dao_lu")
			"romance_eligible":
				var r_mode: String = str(req.get("mode", "dao_lu"))
				var rel: Dictionary = is_romance_eligible(gd, db, player, npc, r_mode)
				if bool(rel.structural_block):
					structural_block = true
					for sr in Array(rel.structural_reasons):
						_append_unique(reasons, str(sr))
						_append_unique(s_reasons, str(sr))
					for sit in Array(rel.get("structural_reason_items", [])):
						if sit is Dictionary:
							var sd: Dictionary = sit as Dictionary
							_append_reason_item(reason_items, str(sd.get("code", "")), Dictionary(sd.get("params", {})))
							_append_reason_item(s_items, str(sd.get("code", "")), Dictionary(sd.get("params", {})))
				for ar in Array(rel.attainable_reasons):
					_append_unique(reasons, str(ar))
					_append_unique(a_reasons, str(ar))
				for ait in Array(rel.get("attainable_reason_items", [])):
					if ait is Dictionary:
						var ad: Dictionary = ait as Dictionary
						_append_reason_item(reason_items, str(ad.get("code", "")), Dictionary(ad.get("params", {})))
						_append_reason_item(a_items, str(ad.get("code", "")), Dictionary(ad.get("params", {})))
			"dual_cultivation_eligible":
				var drel: Dictionary = is_romance_eligible(gd, db, player, npc, "propose_dual_cultivation")
				if bool(drel.structural_block):
					structural_block = true
					for sr in Array(drel.structural_reasons):
						_append_unique(reasons, str(sr))
						_append_unique(s_reasons, str(sr))
					for sit in Array(drel.get("structural_reason_items", [])):
						if sit is Dictionary:
							var sd: Dictionary = sit as Dictionary
							_append_reason_item(reason_items, str(sd.get("code", "")), Dictionary(sd.get("params", {})))
							_append_reason_item(s_items, str(sd.get("code", "")), Dictionary(sd.get("params", {})))
				for ar in Array(drel.attainable_reasons):
					_append_unique(reasons, str(ar))
					_append_unique(a_reasons, str(ar))
				for ait in Array(drel.get("attainable_reason_items", [])):
					if ait is Dictionary:
						var ad: Dictionary = ait as Dictionary
						_append_reason_item(reason_items, str(ad.get("code", "")), Dictionary(ad.get("params", {})))
						_append_reason_item(a_items, str(ad.get("code", "")), Dictionary(ad.get("params", {})))
			"has_open_obligation":
				if not bool(ctx.get("has_open_obligation", false)):
					_append_unique(reasons, "No open obligation.")
					_append_unique(a_reasons, "No open obligation.")
					_append_reason_item(reason_items, "has_open_obligation")
					_append_reason_item(a_items, "has_open_obligation")
			"settled_place":
				if not _is_settled_place(gd, db, player.location_id):
					_append_unique(reasons, "Requires a settled place.")
					_append_unique(a_reasons, "Requires a settled place.")
					_append_reason_item(reason_items, "settled_place")
					_append_reason_item(a_items, "settled_place")
			"has_known_other":
				if not bool(ctx.get("has_known_other", false)):
					_append_unique(reasons, "No other known person to ask about.")
					_append_unique(a_reasons, "No other known person to ask about.")
					_append_reason_item(reason_items, "has_known_other")
					_append_reason_item(a_items, "has_known_other")
			"player_has_giftable":
				var rmin: int = int(req.get("rarity_min", 1))
				if not _player_has_spare_item(gd, db, player, rmin):
					var g_msg: String = "Requires an unequipped item (rarity %d+)." % rmin
					_append_unique(reasons, g_msg)
					_append_unique(a_reasons, g_msg)
					_append_reason_item(reason_items, "player_has_giftable", {"rarity": rmin})
					_append_reason_item(a_items, "player_has_giftable", {"rarity": rmin})
	return {
		"ok": reasons.is_empty(),
		"structural_block": structural_block,
		"structural_reasons": s_reasons,
		"structural_reason_items": s_items,
		"attainable_reasons": a_reasons,
		"attainable_reason_items": a_items,
		"reasons": reasons,
		"reason_items": reason_items,
		"reason": "; ".join(reasons),
	}


static func _is_settled_place(gd: GameData, db: WorldDB, place_id: String) -> bool:
	if db == null or place_id == "":
		return false
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return false
	var settled_kinds: Array = Array(gd.world_gen().get("continent", {}).get("settled_kinds", []))
	if not settled_kinds.is_empty() and settled_kinds.has(str(place.get("kind", ""))):
		return true
	return (
		str(place.get("type", "")) in ["thanh", "tran", "tong_mon", "phuong_thi"]
		or bool(place.get("market", false))
		or bool(place.get("bounties", false))
	)


static func _player_has_spare_item(gd: GameData, db: WorldDB, player: Character, rarity_min: int) -> bool:
	if db == null or player == null:
		return false
	for it in db.items_of(player.id):
		if (
			player.equipped.has(str(it.get("id", "")))
			or bool(it.get("bound", false))
			or bool(it.get("reserved", false))
			or bool(it.get("consigned", false))
		):
			continue
		if str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		if ItemRarity.of(gd, it) >= rarity_min:
			return true
	return false
