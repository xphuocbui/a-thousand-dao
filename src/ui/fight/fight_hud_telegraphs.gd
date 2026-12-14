class_name FightHudTelegraphs
extends RefCounted
## Tier 4 Live Combat HUD Telegraphs (Sprint 5 Lane B: E12, E14, E15, E16).
##
## Pure derivation utilities and lightweight custom-drawn widgets for:
## - E12: Calibrated HP/Qi threshold notches & shattering 1-HP Death-Refusal pips.
## - E14: Max-6-slot resource pips, 7-Star Dipper constellation & queued Empower reticles.
## - E15: Jade Composed Stillness halo, dual coexisting Stance banner & Wall/Fuse/Held-Rest pills.
## - E16: Parallel Indigo Soul Integrity bar (with min(HP%, Soul%) parity notch) & Ward-Intent glyphs.

const MAX_TELEGRAPH_SLOTS: int = 6
const COMPOSED_AFTER_MS: float = 2000.0
const HELD_REST_DR_PCT: int = 35
const HELD_REST_DURATION_MS: float = 2000.0

## Death-refusal pip visual states matching FightStatBar.death_refusal_state.
const REFUSAL_NONE: int = 0
const REFUSAL_ARMED: int = 1
const REFUSAL_SPENT: int = 2

## Palette tokens (Carved Rosewood & Brass / Xuan Parchment / Jade / Indigo).
const COL_PILL_BG := Color("#160E09", 0.94)
const COL_BRASS := Color("#C9A25A")
const COL_GOLD_PULSE := Color("#F5C85B")
const COL_JADE := Color("#4FD69A")
const COL_JADE_CB := Color("#56B4E9")
const COL_PRESSING := Color("#E8863A")
const COL_PRESSING_CB := Color("#E69F00")
const COL_INDIGO_SOUL := Color("#5644C4")
const COL_INDIGO_SOUL_CB := Color("#6A5ACD")
const COL_CRIMSON_REST := Color("#B83232")
const COL_CRIMSON_REST_CB := Color("#C85A17")
const COL_WALL_AMBER := Color("#C98A3A")
const COL_FUSE_FLAME := Color("#E65A2B")
const COL_BONE_TEXT := Color("#F6EFE0")
const COL_MUTED_TEXT := Color("#C9B99C")

## Empower-arming arts tracked by E14.
const EMPOWER_ART_IDS: PackedStringArray = [
	"third-price",
	"the-silent-place",
	"assay",
	"black-ice-glaze",
	"five-colour-plumage",
]

## Effect/counter IDs indicating an armed next-hit empower for the E14 arts.
const EMPOWER_EFFECT_TO_ART := {
	"third-price-reveal": "third-price",
	"third-price-mod": "third-price",
	"third_price_hits": "third-price",
	"silent-place-arm": "the-silent-place",
	"silent-place-ignore": "the-silent-place",
	"silent_place": "the-silent-place",
	"assay-none-crit": "assay",
	"assay-sure-crit": "assay",
	"assay_crit": "assay",
	"glaze-hold": "black-ice-glaze",
	"black-ice-glaze": "black-ice-glaze",
	"pl-activate-full": "five-colour-plumage",
	"pl-activate-half": "five-colour-plumage",
	"pl-held-mod-full": "five-colour-plumage",
	"pl-held-mod-half": "five-colour-plumage",
	"pl_armed": "five-colour-plumage",
}

## Known death-refusal (1-HP refuse_down) source identifiers (art, ward, effect, or technique).
const REFUSAL_KEYWORDS: PackedStringArray = [
	"nine-wicks",
	"nine_wicks",
	"nine wicks",
	"grave-silk",
	"grave_silk",
	"grave silk",
	"blood-debt",
	"blood_debt",
	"blood debt",
	"s2a-a11-blood-ward",
	"last-breath",
	"last_breath",
	"last breath",
	"refuse_down",
	"refuse-down",
	"ash-rebirth",
	"last-blossom",
	"nirvana-of-the-red-wall",
	"pawn-the-pearl",
	"the-lamp-stays-lit",
]

## Known pre-cashout counter caps for E14 resource pips.
const COUNTER_CAP_DEFAULTS := {
	"ice": {"cap": 4, "key": "ui.fight_hud.counter_ice", "fallback": "Ice", "color": Color("#7AD7F0")},
	"fold": {"cap": 9, "key": "ui.fight_hud.counter_fold", "fallback": "Fold", "color": Color("#D6DCE5")},
	"folds": {"cap": 9, "key": "ui.fight_hud.counter_fold", "fallback": "Fold", "color": Color("#D6DCE5")},
	"tolls": {"cap": 8, "key": "ui.fight_hud.counter_tolls", "fallback": "Tolls", "color": Color("#E8C468")},
	"toll": {"cap": 8, "key": "ui.fight_hud.counter_tolls", "fallback": "Tolls", "color": Color("#E8C468")},
	"bell_tolls": {"cap": 8, "key": "ui.fight_hud.counter_tolls", "fallback": "Tolls", "color": Color("#E8C468")},
	"tide": {"cap": 4, "key": "ui.fight_hud.counter_tide", "fallback": "Tide", "color": Color("#4A8CE6")},
	"seal": {"cap": 9, "key": "ui.fight_hud.counter_seal", "fallback": "Seal", "color": Color("#FF8A3D")},
	"plumage": {"cap": 5, "key": "ui.fight_hud.counter_plumage", "fallback": "Plumage", "color": Color("#F0B85A")},
	"cloud": {"cap": 5, "key": "ui.fight_hud.counter_cloud", "fallback": "Cloud", "color": Color("#C2B8FF")},
	"clouds": {"cap": 5, "key": "ui.fight_hud.counter_cloud", "fallback": "Cloud", "color": Color("#C2B8FF")},
	"stagnation": {"cap": 6, "key": "ui.fight_hud.counter_stagnation", "fallback": "Stag", "color": Color("#7EC850")},
	"measure": {"cap": 4, "key": "ui.fight_hud.counter_measure", "fallback": "Measure", "color": Color("#E0A86E")},
}

## Known Composed stance art IDs (Sprint 3 E5 + core Composed stances).
const COMPOSED_STANCE_IDS: PackedStringArray = [
	"bark-closes",
	"rooted-form",
	"deep-winter-form",
	"sitting-in-the-snow",
	"empty-green-wets-the-robe",
	"heart-in-the-jade-vessel",
	"hold-the-sand",
	"iron-hide-stance",
	"lotus-seal-ground",
	"pine-against-the-wind",
	"root-in-the-crack",
	"follows-the-wind-into-the-night",
]

## Known legal coexisting stance pairs (Sprint 3 E5) when explicit stance metadata is absent from a recording.
const COEXISTING_STANCE_PAIRS := {
	"bark-closes": ["rooted-form", "iron-hide-stance", "lotus-seal-ground", "root-in-the-crack"],
	"rooted-form": ["bark-closes", "pine-against-the-wind", "iron-hide-stance", "root-in-the-crack"],
	"deep-winter-form": ["sitting-in-the-snow", "heart-in-the-jade-vessel"],
	"sitting-in-the-snow": ["deep-winter-form", "heart-in-the-jade-vessel"],
	"empty-green-wets-the-robe": ["lotus-seal-ground", "follows-the-wind-into-the-night"],
	"hold-the-sand": ["iron-hide-stance", "rooted-form"],
}


## Resolves [param key] through [Loc] Tier-1 catalog or [code]ui_terms[/code] Tier-2 overlay,
## otherwise falls back cleanly to [param fallback] with `{token}` parameter substitution.
static func tr_hud(loc_override: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		var from_terms: String = l.resolve_optional_data("ui_terms", key, "title")
		if from_terms != "":
			return l.substitute_tokens(from_terms, params) if not params.is_empty() else from_terms
	var out: String = fallback
	for pk in params:
		out = out.replace("{" + str(pk) + "}", str(params[pk]))
	return out


## Derives calibrated HP and Qi threshold notches (`E12`) from explicit overrides or active fighter arts/effects.
## Returns `{ "hp": PackedFloat32Array, "qi": PackedFloat32Array }`.
static func derive_threshold_notches(info: Dictionary, side_state: Dictionary) -> Dictionary:
	var hp_set: Dictionary = {}
	var qi_set: Dictionary = {}

	# 1. Explicit overrides (live snapshot or test fixture)
	for src in [info.get("threshold_notches", {}), side_state.get("threshold_notches", {})]:
		if src is Dictionary:
			var sd: Dictionary = src as Dictionary
			for raw_h in Array(sd.get("hp", [])):
				_add_notch(hp_set, float(raw_h))
			for raw_q in Array(sd.get("qi", [])):
				_add_notch(qi_set, float(raw_q))

	# 2. Auto-detect from fighter arts, wards, techniques, and effects
	var corpus: String = _fighter_corpus(info, side_state)
	if corpus.contains("bell") or corpus.contains("hanging-bells") or corpus.contains("tolls") or corpus.contains("hundred-bell"):
		_add_notch(hp_set, 0.75)
		_add_notch(hp_set, 0.50)
		_add_notch(hp_set, 0.25)
		_add_notch(qi_set, 0.50)
	if corpus.contains("granary") or corpus.contains("blood-debt") or corpus.contains("s2a-a11") or corpus.contains("low-life") or corpus.contains("ash-rebirth"):
		_add_notch(hp_set, 0.50)
		_add_notch(hp_set, 0.40)
		_add_notch(hp_set, 0.20)
	if corpus.contains("tide") or corpus.contains("still-moon") or corpus.contains("deep-lake") or corpus.contains("brimming"):
		_add_notch(hp_set, 0.50)
	if corpus.contains("brimming") or corpus.contains("overflow") or corpus.contains("still-moon") or corpus.contains("deep-lake"):
		_add_notch(qi_set, 0.80)
	if corpus.contains("cloud") and (corpus.contains("bank") or corpus.contains("composed")):
		_add_notch(qi_set, 0.08)

	# 3. Soul-parity builds always care about the 0.50 Broken threshold notch
	if has_soul_presence(info, side_state):
		_add_notch(hp_set, 0.50)

	return {
		"hp": _sorted_notches(hp_set),
		"qi": _sorted_notches(qi_set),
	}


static func _add_notch(bucket: Dictionary, val: float) -> void:
	if val < 0.04 or val > 0.96:
		return
	var key: int = int(round(val * 100.0))
	bucket[key] = float(key) / 100.0


static func _sorted_notches(bucket: Dictionary) -> PackedFloat32Array:
	var keys: Array = bucket.keys()
	keys.sort()
	var out := PackedFloat32Array()
	for k in keys:
		out.append(float(bucket[k]))
	return out


## Derives `1-HP` Death-Refusal pip state (`E12`) for Nine Wicks, Grave-Silk Shroud, Blood-Debt Last Breath, etc.
## Returns `{ "state": int (REFUSAL_NONE/ARMED/SPENT), "source": String, "armed": bool, "spent": bool }`.
static func derive_death_refusal_state(info: Dictionary, side_state: Dictionary) -> Dictionary:
	var expl: Variant = side_state.get("death_refusal", info.get("death_refusal", null))
	if expl is Dictionary and not (expl as Dictionary).is_empty():
		var ed: Dictionary = expl as Dictionary
		var st_i: int = int(ed.get("state", REFUSAL_SPENT if bool(ed.get("spent", false)) else REFUSAL_ARMED))
		if bool(ed.get("spent", false)):
			st_i = REFUSAL_SPENT
		elif bool(ed.get("armed", false)):
			st_i = REFUSAL_ARMED
		return {
			"state": clampi(st_i, REFUSAL_NONE, REFUSAL_SPENT),
			"source": str(ed.get("source", "Death Refusal")),
			"armed": st_i == REFUSAL_ARMED,
			"spent": st_i == REFUSAL_SPENT,
		}

	var source_name: String = ""
	# Search wards, arts, techniques, and effect_info for a refuse_down carrier
	for raw_w in Array(info.get("wards", [])):
		if raw_w is Dictionary:
			var wd: Dictionary = raw_w as Dictionary
			var wid: String = str(wd.get("id", "")).to_lower()
			var wname: String = str(wd.get("name", wid))
			if _matches_refusal(wid) or _matches_refusal(wname.to_lower()):
				source_name = wname if wname != "" else FightLog.humanize_id(wid)
				break
	if source_name == "":
		for raw_a in Array(info.get("arts", [])):
			if raw_a is Dictionary:
				var ad: Dictionary = raw_a as Dictionary
				var aid: String = str(ad.get("id", "")).to_lower()
				var arule: String = str(ad.get("rule", "")).to_lower()
				if _matches_refusal(aid) or arule.contains("refuse") or arule.contains("1 hp"):
					source_name = str(ad.get("name", FightLog.humanize_id(aid)))
					break
	if source_name == "":
		var einfo: Dictionary = info.get("effect_info", {}) if info.get("effect_info") is Dictionary else {}
		for ek in einfo.keys():
			var ek_l: String = str(ek).to_lower()
			var ed2: Dictionary = einfo[ek] as Dictionary if einfo[ek] is Dictionary else {}
			var nm_l: String = str(ed2.get("name", "")).to_lower()
			var rl_l: String = str(ed2.get("rule", "")).to_lower()
			if _matches_refusal(ek_l) or _matches_refusal(nm_l) or rl_l.contains("refuse_down") or rl_l.contains("1 hp"):
				source_name = str(ed2.get("name", FightLog.humanize_id(str(ek))))
				break
	if source_name == "":
		for raw_t in Array(info.get("techniques", [])):
			var ts: String = str(raw_t)
			if _matches_refusal(ts.to_lower()):
				source_name = ts
				break

	var spent: bool = bool(side_state.get("refuse_down_spent", false))
	var fired_effects: Dictionary = side_state.get("effects", {}) if side_state.get("effects") is Dictionary else {}
	for fek in fired_effects.keys():
		var fek_l: String = str(fek).to_lower()
		if _matches_refusal(fek_l):
			if source_name == "":
				source_name = FightLog.humanize_id(str(fek))
			if int(fired_effects[fek]) > 0:
				spent = true
				break

	if source_name == "":
		return {"state": REFUSAL_NONE, "source": "", "armed": false, "spent": false}
	var st_val: int = REFUSAL_SPENT if spent else REFUSAL_ARMED
	return {
		"state": st_val,
		"source": source_name,
		"armed": st_val == REFUSAL_ARMED,
		"spent": st_val == REFUSAL_SPENT,
	}


static func _matches_refusal(s: String) -> bool:
	for kw in REFUSAL_KEYWORDS:
		if s.contains(kw):
			return true
	return false


## Derives the max-6-slot resource telegraph items (`E14`):
## 1) 7-Star Dipper constellation (`the-handle-points-east`),
## 2) Queued Next-Hit Empower reticles (`third-price`, `the-silent-place`, `assay`, `black-ice-glaze`, `five-colour-plumage`),
## 3) Pre-cashout stack/counter fractions (`3/4 Ice`, `8/9 Fold`, `6/8 Tolls`, etc.) pulsing gold at `cap - 1`.
static func derive_telegraph_slots(
	info: Dictionary, side_state: Dictionary, loc_override: Loc = null
) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var counters: Dictionary = side_state.get("counters", {}) if side_state.get("counters") is Dictionary else {}
	var effects: Dictionary = side_state.get("effects", {}) if side_state.get("effects") is Dictionary else {}
	var arts_state: Dictionary = side_state.get("arts", {}) if side_state.get("arts") is Dictionary else {}

	# 1. 7-Star Dipper Constellation (`the-handle-points-east`)
	var has_dipper: bool = _has_art_id(info, "the-handle-points-east") or counters.has("handle") or counters.has("dipper") or side_state.has("dipper_stars")
	for ek in effects.keys():
		if str(ek).begins_with("handle-"):
			has_dipper = true
			break
	if has_dipper:
		var stars: int = 0
		if side_state.has("dipper_stars"):
			stars = int(side_state.get("dipper_stars", 0))
		elif counters.has("handle"):
			stars = int(round(float(counters.get("handle", 0.0))))
		elif counters.has("dipper"):
			stars = int(round(float(counters.get("dipper", 0.0))))
		else:
			var star_hits: int = int(effects.get("handle-star", 0))
			var clears: int = int(effects.get("handle-clear", 0)) + int(effects.get("handle-east-done", 0))
			stars = clampi(star_hits if clears == 0 else (star_hits % 7), 0, 7)
		stars = clampi(stars, 0, 7)
		var lost: bool = bool(side_state.get("dipper_lost", float(counters.get("handle_lost", 0.0)) >= 1.0))
		slots.append({
			"kind": "dipper",
			"key": "dipper",
			"stars": stars,
			"max_stars": 7,
			"lost": lost,
			"east_ready": stars >= 7 and not lost,
			"near_cashout": stars >= 6 and not lost,
			"label": tr_hud(loc_override, "ui.fight_hud.dipper_label", "Dipper {cur}/7", {"cur": stars}),
			"tip": {
				"title": tr_hud(loc_override, "ui.fight_hud.dipper_title", "7-Star Dipper Handle"),
				"fact": "%d / 7 %s" % [stars, tr_hud(loc_override, "ui.fight_hud.dipper_stars", "Stars")],
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.dipper_summary",
					"Each damaging Metal art lights 1 star. At 7 stars, The Handle Points East strikes twice."
				),
			},
		})

	# 2. Queued Next-Hit Empower Reticle Badge
	var empowered_arts: PackedStringArray = PackedStringArray()
	if side_state.has("empower_ready"):
		var raw_emp: Variant = side_state.get("empower_ready")
		if raw_emp is String and str(raw_emp) != "":
			empowered_arts.append(str(raw_emp))
		elif raw_emp is Array:
			for it in raw_emp as Array:
				var s_it: String = str(it).strip_edges()
				if s_it != "" and not empowered_arts.has(s_it):
					empowered_arts.append(s_it)
		elif raw_emp is bool and bool(raw_emp):
			empowered_arts.append("empower")
	for aid in arts_state.keys():
		var ast: Variant = arts_state[aid]
		if ast is Dictionary and bool((ast as Dictionary).get("empowered", false)):
			var s_aid: String = str(aid)
			if not empowered_arts.has(s_aid):
				empowered_arts.append(s_aid)
	for ek2 in EMPOWER_EFFECT_TO_ART.keys():
		var target_art: String = str(EMPOWER_EFFECT_TO_ART[ek2])
		var active_c: bool = float(counters.get(ek2, 0.0)) >= 1.0
		var active_e: bool = int(effects.get(ek2, 0)) > 0 and _spend_effect_not_newer(ek2, target_art, effects)
		if (active_c or active_e) and not empowered_arts.has(target_art):
			empowered_arts.append(target_art)
	if not empowered_arts.is_empty():
		var lead_art: String = empowered_arts[0]
		var art_disp: String = _art_display_name(info, lead_art)
		slots.append({
			"kind": "empower",
			"key": "empower:" + lead_art,
			"art_id": lead_art,
			"art_name": art_disp,
			"count": empowered_arts.size(),
			"label": tr_hud(loc_override, "ui.fight_hud.empower_ready", "Empower Ready"),
			"short_label": tr_hud(loc_override, "ui.fight_hud.empower_short", "Empower"),
			"tip": {
				"title": tr_hud(loc_override, "ui.fight_hud.empower_ready", "Empower Ready"),
				"fact": art_disp if art_disp != "" else tr_hud(loc_override, "ui.fight_hud.next_hit_primed", "Next hit primed"),
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.empower_summary",
					"Queued next-hit empower charge is primed and will discharge on the next qualifying strike."
				),
			},
		})

	# 3. Pre-cashout stack / counter fractions (explicit resource_pips + live counters + buff/debuff cashout stacks)
	var counter_candidates: Array[Dictionary] = []
	var seen_keys: Dictionary = {}

	for raw_pip in Array(side_state.get("resource_pips", [])):
		if not (raw_pip is Dictionary):
			continue
		var pd: Dictionary = raw_pip as Dictionary
		var pk: String = str(pd.get("key", pd.get("id", pd.get("label", "")))).strip_edges().to_lower()
		var cur_v: int = int(round(float(pd.get("cur", pd.get("current", pd.get("value", 0))))))
		var cap_v: int = maxi(1, int(round(float(pd.get("cap", pd.get("max", 1))))))
		var lbl: String = str(pd.get("label", FightLog.humanize_id(pk)))
		if pk == "" or seen_keys.has(pk) or cur_v <= 0:
			continue
		seen_keys[pk] = true
		var col_v: Color = pd.get("color", COL_BRASS) as Color if pd.get("color") is Color else Color.from_string(str(pd.get("color", "#C9A25A")), COL_BRASS)
		counter_candidates.append(_make_counter_slot(pk, lbl, cur_v, cap_v, col_v, loc_override))

	for ck in counters.keys():
		var ckl: String = str(ck).strip_edges().to_lower()
		if ckl in ["handle", "handle_lost", "handle_off", "handle_east", "dipper", "held_rest", "seal_wall", "seal_fuse", "has_lamp_flares"]:
			continue
		if EMPOWER_EFFECT_TO_ART.has(ckl) or seen_keys.has(ckl):
			continue
		var cval: int = int(round(float(counters[ck])))
		if cval <= 0:
			continue
		var meta: Dictionary = COUNTER_CAP_DEFAULTS.get(ckl, {})
		var ccap: int = int(meta.get("cap", max(cval + 1, 5)))
		var clbl: String = tr_hud(loc_override, str(meta.get("key", "")), str(meta.get("fallback", FightLog.humanize_id(str(ck)))))
		var ccol: Color = meta.get("color", COL_BRASS) as Color
		seen_keys[ckl] = true
		counter_candidates.append(_make_counter_slot(ckl, clbl, cval, ccap, ccol, loc_override))

	# Also surface high-priority cashout elemental stacks (e.g., Ice 3/4) when live
	var buffs: Dictionary = side_state.get("buff_totals", {}) if side_state.get("buff_totals") is Dictionary else {}
	var debuffs: Dictionary = side_state.get("debuff_totals", {}) if side_state.get("debuff_totals") is Dictionary else {}
	for el_src in [buffs, debuffs]:
		for elk in el_src.keys():
			var el_l: String = str(elk).to_lower()
			if el_l == "ice" and not seen_keys.has("ice"):
				var n_ice: int = int(round(float((el_src[elk] as Dictionary).get("n", 0.0))))
				if n_ice > 0:
					seen_keys["ice"] = true
					var meta_i: Dictionary = COUNTER_CAP_DEFAULTS["ice"]
					counter_candidates.append(_make_counter_slot(
						"ice",
						tr_hud(loc_override, str(meta_i.key), str(meta_i.fallback)),
						mini(n_ice, 4),
						4,
						meta_i.color as Color,
						loc_override
					))

	# Sort counter candidates: near-cashout / ready first, then highest fill ratio
	counter_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = 2 if bool(a.get("near_cashout", false)) else (1 if bool(a.get("ready", false)) else 0)
		var pb: int = 2 if bool(b.get("near_cashout", false)) else (1 if bool(b.get("ready", false)) else 0)
		if pa != pb:
			return pa > pb
		var ra: float = float(a.get("cur", 0)) / maxf(1.0, float(a.get("cap", 1)))
		var rb: float = float(b.get("cur", 0)) / maxf(1.0, float(b.get("cap", 1)))
		if not is_equal_approx(ra, rb):
			return ra > rb
		return str(a.get("key", "")) < str(b.get("key", ""))
	)

	for cand in counter_candidates:
		if slots.size() >= MAX_TELEGRAPH_SLOTS:
			break
		slots.append(cand)

	if slots.size() > MAX_TELEGRAPH_SLOTS:
		slots.resize(MAX_TELEGRAPH_SLOTS)
	return slots


static func _make_counter_slot(
	key: String, label: String, cur_v: int, cap_v: int, col: Color, loc_override: Loc
) -> Dictionary:
	var near_cashout: bool = cap_v > 1 and cur_v >= cap_v - 1 and cur_v < cap_v
	var ready: bool = cur_v >= cap_v
	var frac_txt: String = "%d/%d %s" % [cur_v, cap_v, label]
	var status_note: String = (
		tr_hud(loc_override, "ui.fight_hud.cashout_imminent", "1 stack from cashout!")
		if near_cashout
		else (
			tr_hud(loc_override, "ui.fight_hud.cashout_ready", "Cashout ready!")
			if ready
			else tr_hud(loc_override, "ui.fight_hud.counter_building", "Building toward cashout")
		)
	)
	return {
		"kind": "counter",
		"key": "counter:" + key,
		"cur": cur_v,
		"cap": cap_v,
		"name": label,
		"label": frac_txt,
		"color": col,
		"near_cashout": near_cashout,
		"ready": ready,
		"pulse_gold": near_cashout or ready,
		"tip": {
			"title": label,
			"fact": "%d / %d · %s" % [cur_v, cap_v, status_note],
			"summary": tr_hud(
				loc_override,
				"ui.fight_hud.counter_summary",
				"Pre-cashout stack tracker. Pulses gold when 1 stack away from cashout."
			),
		},
	}


static func _spend_effect_not_newer(arm_key: String, target_art: String, effects: Dictionary) -> bool:
	var arm_n: int = int(effects.get(arm_key, 0))
	var spend_key: String = ""
	match target_art:
		"third-price":
			spend_key = "third-price-spend"
		"the-silent-place":
			spend_key = "silent-place-spend"
		"assay":
			spend_key = "assay-spend-crit"
		"five-colour-plumage":
			spend_key = "pl-release-full"
	if spend_key == "":
		return arm_n > 0
	return arm_n > int(effects.get(spend_key, 0))


## Derives `E15` Composed Stillness Halo, Dual Coexisting Stances, `[WALL]`/`[FUSE]` mode pill,
## crimson `[HELD REST +35% DR]` pill, and Silence state.
static func derive_stillness_and_modes(
	info: Dictionary, side_state: Dictionary, stances: Array[Dictionary], t_ms: float
) -> Dictionary:
	var hp_zero: bool = side_state.has("hp") and float(side_state.get("hp", 1.0)) <= 0.0
	var down: bool = bool(side_state.get("down", false)) or hp_zero
	var stances_clean: Array[Dictionary] = []
	if side_state.has("active_stances") and side_state.get("active_stances") is Array:
		for raw_st in side_state.get("active_stances") as Array:
			if raw_st is Dictionary:
				stances_clean.append((raw_st as Dictionary).duplicate())
			elif raw_st is String and str(raw_st).strip_edges() != "":
				stances_clean.append({"art_id": str(raw_st), "name": FightLog.humanize_id(str(raw_st)), "held": true})
	else:
		for st_d in stances:
			if st_d is Dictionary and bool(st_d.get("active", true)):
				stances_clean.append(st_d)
	if stances_clean.size() > 2:
		stances_clean.resize(2)

	var stance_composed: bool = false
	for st_i in stances_clean:
		var said: String = str(st_i.get("art_id", "")).to_lower()
		if bool(st_i.get("composed", false)) or COMPOSED_STANCE_IDS.has(said):
			stance_composed = true
			break

	var last_act_ms: float = float(side_state.get("last_act_ms", 0.0))
	var unacted_ms: float = maxf(0.0, t_ms - last_act_ms) if t_ms > 0.0 else 0.0
	var composed_sec: float = float(side_state.get("composed_sec", unacted_ms / 1000.0))
	var rhythm_native: bool = bool(side_state.get("rhythm_native", false))
	var raw_rhythm: String = str(side_state.get("rhythm_state", "")).strip_edges().to_lower()
	var composed: bool = false
	var pressing: bool = false
	var rhythm_state: String = "neutral"
	if not down:
		if rhythm_native:
			# Strictly driven by logged native LK_RHYTHM rows at exact engine timestamps (never a guessed timer).
			rhythm_state = raw_rhythm if raw_rhythm in ["composed", "pressing", "neutral"] else "neutral"
			composed = (rhythm_state == "composed")
			pressing = (rhythm_state == "pressing")
			if composed and side_state.has("rhythm_since_ms"):
				composed_sec = maxf(0.0, (t_ms - float(side_state.get("rhythm_since_ms", t_ms))) / 1000.0)
		elif raw_rhythm == "pressing":
			rhythm_state = "pressing"
			pressing = true
			composed = false
		elif raw_rhythm == "composed":
			rhythm_state = "composed"
			composed = true
			pressing = false
		else:
			if side_state.has("composed"):
				composed = bool(side_state.get("composed", false))
			else:
				composed = stance_composed or (t_ms >= COMPOSED_AFTER_MS and unacted_ms >= COMPOSED_AFTER_MS)
			pressing = bool(side_state.get("pressing", false)) and not composed
			rhythm_state = "composed" if composed else ("pressing" if pressing else "neutral")

	# bind-the-flame [WALL] / [FUSE] mode pill (Sprint 2A E4)
	var bind_mode: String = str(side_state.get("bind_flame_mode", "")).strip_edges().to_lower()
	if bind_mode == "":
		var effects: Dictionary = side_state.get("effects", {}) if side_state.get("effects") is Dictionary else {}
		var counters: Dictionary = side_state.get("counters", {}) if side_state.get("counters") is Dictionary else {}
		if float(counters.get("seal_fuse", 0.0)) >= 1.0 or int(effects.get("bind-the-flame-fuse", 0)) > 0:
			bind_mode = "fuse"
		elif float(counters.get("seal_wall", 0.0)) >= 1.0 or int(effects.get("bind-the-flame-wall", 0)) > 0:
			bind_mode = "wall"
		elif _has_art_id(info, "bind-the-flame"):
			bind_mode = "fuse" if _has_art_id(info, "the-lamp-flares") else "wall"

	# Held Rest (+35% DR) and Silence pills
	var statuses: Dictionary = side_state.get("statuses", {}) if side_state.get("statuses") is Dictionary else {}
	var counters_m: Dictionary = side_state.get("counters", {}) if side_state.get("counters") is Dictionary else {}
	var held_rest: bool = (
		bool(side_state.get("held_rest", false))
		or float(counters_m.get("held_rest", 0.0)) >= 1.0
		or statuses.has("held_rest")
	)
	var silenced: bool = (
		bool(side_state.get("silenced", false))
		or statuses.has("silence")
		or statuses.has("silenced")
	)
	var dr_pct: int = int(side_state.get("held_rest_dr_pct", HELD_REST_DR_PCT))

	return {
		"composed": composed,
		"pressing": pressing,
		"rhythm_state": rhythm_state,
		"rhythm_native": rhythm_native,
		"composed_sec": composed_sec,
		"stances": stances_clean,
		"coexisting": stances_clean.size() >= 2,
		"bind_flame_mode": bind_mode,
		"held_rest": held_rest,
		"held_rest_dr_pct": dr_pct,
		"silenced": silenced,
	}


## Returns true if two stance art IDs can legally coexist (Sprint 3 E5).
static func stances_can_coexist(art_a: String, art_b: String, info: Dictionary = {}) -> bool:
	var a: String = art_a.strip_edges().to_lower()
	var b: String = art_b.strip_edges().to_lower()
	if a == "" or b == "" or a == b:
		return false
	# Check explicit stance metadata on info if present
	var st_meta: Variant = info.get("stances", {})
	if st_meta is Dictionary:
		for pair in [[a, b], [b, a]]:
			var rec: Variant = (st_meta as Dictionary).get(pair[0], null)
			if rec is Dictionary:
				var rd: Dictionary = rec as Dictionary
				if bool(rd.get("coexists_any", false)):
					return true
				var cw: Variant = rd.get("coexists_with", [])
				if cw is Array and (cw as Array).has(pair[1]):
					return true
	if COEXISTING_STANCE_PAIRS.has(a) and (COEXISTING_STANCE_PAIRS[a] as Array).has(b):
		return true
	if COEXISTING_STANCE_PAIRS.has(b) and (COEXISTING_STANCE_PAIRS[b] as Array).has(a):
		return true
	return false


## Returns true if this side has a Soul art or has taken Soul bar damage.
static func has_soul_presence(info: Dictionary, side_state: Dictionary) -> bool:
	if bool(info.get("has_soul_art", false)) or bool(side_state.get("dealt_soul", false)):
		return true
	if float(side_state.get("soul_share", 1.0)) < 0.999:
		return true
	for raw_a in Array(info.get("arts", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			if (
				str(ad.get("dtype", "")).to_lower() == "soul"
				or str(ad.get("element", "")).to_lower() == "soul"
				or float(ad.get("soul_pct", 0.0)) > 0.0
			):
				return true
	return false


## Derives `E16` Dual-Track HP / Soul bar data including `min(HP%, Soul%)` parity notch (Sprint 1 0.3).
static func derive_soul_track(
	info: Dictionary,
	side_state: Dictionary,
	foe_info: Dictionary,
	foe_state: Dictionary,
	cur_hp: float,
	max_hp: float
) -> Dictionary:
	var any_soul: bool = has_soul_presence(info, side_state) or has_soul_presence(foe_info, foe_state)
	var soul_share: float = clampf(float(side_state.get("soul_share", 1.0)), 0.0, 1.0)
	var safe_max: float = maxf(1.0, max_hp)
	var hp_share: float = clampf(cur_hp / safe_max, 0.0, 1.0)
	var parity_share: float = minf(hp_share, soul_share)
	var soul_max: float = float(info.get("soul_max", safe_max))
	var soul_cur: float = soul_share * soul_max
	return {
		"visible": any_soul,
		"soul_share": soul_share,
		"soul_cur": soul_cur,
		"soul_max": soul_max,
		"hp_share": hp_share,
		"parity_share": parity_share,
	}


## Classifies any Ward (including all 15 Sprint 2A Wards) into an unmistakable Ward-Intent badge (`E16`).
## Returns `{ "intent", "glyph", "short_tag", "label", "summary", "color" }`.
static func classify_ward_intent(
	ward: Dictionary, loc_override: Loc = null, colourblind: bool = false
) -> Dictionary:
	var wid: String = str(ward.get("id", "")).strip_edges().to_lower()
	var wname: String = str(ward.get("name", "")).strip_edges().to_lower()
	var model: String = str(ward.get("model", "")).strip_edges().to_lower()
	var explicit_intent: String = str(ward.get("intent", ward.get("ward_intent", ""))).strip_edges().to_lower()
	var hay: String = wid + " " + wname

	var intent: String = explicit_intent
	if intent == "":
		if hay.contains("canopy") or hay.contains("parasol") or wid == "s2a-a6-spirit-parasol-canopy":
			intent = "canopy"
		elif (
			hay.contains("thorn")
			or hay.contains("reflect")
			or hay.contains("parry")
			or hay.contains("mirror")
			or hay.contains("counter")
			or wid in ["s2a-a3-counter-thorns-shell", "s2a-a5-dipper-parry-ward", "s2a-a14-storm-screen-ward"]
		):
			intent = "reflect"
		elif model == "reserved" or hay.contains("reserved") or hay.contains("cornerstone") or wid == "s2a-a4-cornerstone-reserved-ward":
			intent = "reserved"
		elif model == "drain" or hay.contains("drain") or hay.contains("frost-veil") or wid in ["s2a-a1-pear-blossom-ward", "s2a-a9-silence-ward"]:
			intent = "drain"
		elif model == "cast" or hay.contains("cast") or hay.contains("simmer") or wid in ["s2a-a2-simmer-lid-cast-ward", "s2a-a11-blood-ward"]:
			intent = "cast"
		elif model == "per_hit":
			intent = "reflect"
		else:
			intent = "cast" if model == "shield" and float(ward.get("cooldown", 0.0)) > 0.0 else "drain"

	match intent:
		"canopy":
			return {
				"intent": "canopy",
				"glyph": "canopy",
				"short_tag": tr_hud(loc_override, "ui.fight_hud.ward_canopy_short", "CANOPY"),
				"label": tr_hud(loc_override, "ui.fight_hud.ward_canopy_label", "Canopy · Break Me!"),
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.ward_canopy_summary",
					"Break-payoff Canopy Ward: shattering this barrier triggers a counter-tide or mist burst."
				),
				"color": Color("#56B4E9") if colourblind else Color("#4AD6C8"),
			}
		"reflect", "thorns":
			return {
				"intent": "reflect",
				"glyph": "reflect",
				"short_tag": tr_hud(loc_override, "ui.fight_hud.ward_reflect_short", "REFLECT"),
				"label": tr_hud(loc_override, "ui.fight_hud.ward_reflect_label", "Reflect · Thorns"),
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.ward_reflect_summary",
					"Reactive Thorns / Mirror Ward: punishes incoming hits with reflected damage or parries."
				),
				"color": Color("#E69F00") if colourblind else Color("#E86A58"),
			}
		"reserved":
			return {
				"intent": "reserved",
				"glyph": "reserved",
				"short_tag": tr_hud(loc_override, "ui.fight_hud.ward_reserved_short", "RESERVE"),
				"label": tr_hud(loc_override, "ui.fight_hud.ward_reserved_label", "Reserved Anchor"),
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.ward_reserved_summary",
					"Reserved-Linh-Lực Anchor Ward: locks a slice of maximum Linh Lực for standing Frame-0 protection."
				),
				"color": Color("#D8A648"),
			}
		"drain":
			return {
				"intent": "drain",
				"glyph": "drain",
				"short_tag": tr_hud(loc_override, "ui.fight_hud.ward_drain_short", "DRAIN"),
				"label": tr_hud(loc_override, "ui.fight_hud.ward_drain_label", "Drain Veil"),
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.ward_drain_summary",
					"Continuous Drain Ward: draws Linh Lực per second to maintain steady elemental resistance."
				),
				"color": Color("#56B4E9") if colourblind else Color("#7AD7F0"),
			}
		_:
			return {
				"intent": "cast",
				"glyph": "cast",
				"short_tag": tr_hud(loc_override, "ui.fight_hud.ward_cast_short", "CAST"),
				"label": tr_hud(loc_override, "ui.fight_hud.ward_cast_label", "Cast Ward"),
				"summary": tr_hud(
					loc_override,
					"ui.fight_hud.ward_cast_summary",
					"Timed Cast Ward: cycles on cooldown to raise a burst barrier or reactive trigger window."
				),
				"color": Color("#4FD69A") if not colourblind else Color("#2B7BBA"),
			}


## Detects noteworthy Sprint 5 HUD telegraph transitions between [param prev_state] and
## [param cur_state] (each formatted like `col.hud_telegraph_state`), returning an ordered
## array of [CombatSfxMixer] mechanic cue keys:
## - `"death_refusal_trigger"` when `death_refusal.state` transitions `REFUSAL_ARMED -> REFUSAL_SPENT`.
## - `"dipper_7"` when a 7-Star Dipper slot transitions from `< 7` stars to `7/7` (`east_ready`).
static func detect_telegraph_transitions(prev_state: Dictionary, cur_state: Dictionary) -> Array[String]:
	var cues: Array[String] = []
	if prev_state.is_empty() or cur_state.is_empty():
		return cues

	var prev_ref_v: Variant = prev_state.get("death_refusal", null)
	var cur_ref_v: Variant = cur_state.get("death_refusal", null)
	if prev_ref_v is Dictionary and cur_ref_v is Dictionary:
		var prev_ref_st: int = int((prev_ref_v as Dictionary).get("state", REFUSAL_NONE))
		var cur_ref_st: int = int((cur_ref_v as Dictionary).get("state", REFUSAL_NONE))
		if prev_ref_st == REFUSAL_ARMED and cur_ref_st == REFUSAL_SPENT:
			cues.append("death_refusal_trigger")

	var prev_dip: Dictionary = _find_dipper_slot(prev_state)
	var cur_dip: Dictionary = _find_dipper_slot(cur_state)
	if not prev_dip.is_empty() and not cur_dip.is_empty():
		var prev_stars: int = int(prev_dip.get("stars", 0))
		var prev_east: bool = bool(prev_dip.get("east_ready", false))
		var cur_stars: int = int(cur_dip.get("stars", 0))
		var cur_east: bool = bool(cur_dip.get("east_ready", false))
		if not prev_east and prev_stars < 7 and cur_stars >= 7 and cur_east:
			cues.append("dipper_7")

	return cues


static func _find_dipper_slot(tele_state: Dictionary) -> Dictionary:
	var slots_v: Variant = tele_state.get("slots", null)
	if slots_v is Array:
		for raw_sl in slots_v as Array:
			if raw_sl is Dictionary and str((raw_sl as Dictionary).get("kind", "")) == "dipper":
				return raw_sl as Dictionary
	return {}


static func _has_art_id(info: Dictionary, art_id: String) -> bool:
	for raw_a in Array(info.get("arts", [])):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("id", "")) == art_id:
			return true
	return false


static func _art_display_name(info: Dictionary, art_id: String) -> String:
	for raw_a in Array(info.get("arts", [])):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("id", "")) == art_id:
			var nm: String = str((raw_a as Dictionary).get("name", "")).strip_edges()
			if nm != "":
				var paren: int = nm.find(" (")
				return nm.left(paren) if paren > 0 else nm
	return FightLog.humanize_id(art_id)


static func _fighter_corpus(info: Dictionary, side_state: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for raw_a in Array(info.get("arts", [])):
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			parts.append(str(ad.get("id", "")))
			parts.append(str(ad.get("name", "")))
			parts.append(str(ad.get("rule", "")))
	for raw_w in Array(info.get("wards", [])):
		if raw_w is Dictionary:
			var wd: Dictionary = raw_w as Dictionary
			parts.append(str(wd.get("id", "")))
			parts.append(str(wd.get("name", "")))
	var einfo: Dictionary = info.get("effect_info", {}) if info.get("effect_info") is Dictionary else {}
	for ek in einfo.keys():
		parts.append(str(ek))
		if einfo[ek] is Dictionary:
			parts.append(str((einfo[ek] as Dictionary).get("name", "")))
	for raw_t in Array(info.get("techniques", [])):
		parts.append(str(raw_t))
	var counters: Dictionary = side_state.get("counters", {}) if side_state.get("counters") is Dictionary else {}
	for ck in counters.keys():
		parts.append(str(ck))
	return " ".join(parts).to_lower()


# --- Custom Lightweight Drawn HUD Widgets (E14, E16) --------------------------------------------


## Custom-drawn 7-Star Dipper Constellation badge (`E14`): draws 7 connected star pips (1..7)
## in a compact Big Dipper silhouette alongside a numeric count (`5/7`).
class DipperBadge extends Control:
	var stars: int = 0
	var lost: bool = false
	var compact: bool = false
	var colourblind: bool = false

	# Normalized 7-star Big Dipper bowl + handle coordinates in [0..1] x [0..1]
	const STAR_PTS: Array[Vector2] = [
		Vector2(0.06, 0.28),
		Vector2(0.22, 0.22),
		Vector2(0.38, 0.34),
		Vector2(0.54, 0.44),
		Vector2(0.70, 0.30),
		Vector2(0.84, 0.72),
		Vector2(0.66, 0.80),
	]

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(96.0, 20.0)

	func configure_dipper(p_stars: int, p_lost: bool, p_compact: bool, p_cb: bool) -> void:
		stars = clampi(p_stars, 0, 7)
		lost = p_lost
		compact = p_compact
		colourblind = p_cb
		custom_minimum_size = Vector2(78.0 if compact else 98.0, 16.0 if compact else 20.0)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var east: bool = stars >= 7 and not lost
		var rim_col: Color = COL_GOLD_PULSE if east else (Color("#A87E4A") if lost else (COL_JADE_CB if colourblind else COL_JADE))
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_PILL_BG
		sb.border_color = rim_col
		sb.set_border_width_all(1 if not east else 2)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, r)

		var font: Font = get_theme_default_font()
		var fs: int = 10 if compact else 11
		var count_txt: String = "%d/7" % stars
		var tw: float = font.get_string_size(count_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else 18.0
		var map_w: float = maxf(34.0, r.size.x - tw - 14.0)
		var map_r := Rect2(Vector2(5.0, 2.5), Vector2(map_w, maxf(10.0, r.size.y - 5.0)))

		var pts: PackedVector2Array = PackedVector2Array()
		for p in STAR_PTS:
			pts.append(Vector2(map_r.position.x + p.x * map_r.size.x, map_r.position.y + p.y * map_r.size.y))
		# Draw subtle constellation lines between consecutive stars
		for i in range(pts.size() - 1):
			var lit_seg: bool = (i + 1) < stars and not lost
			var lcol: Color = Color(rim_col, 0.72 if lit_seg else 0.24)
			draw_line(pts[i], pts[i + 1], lcol, 1.0)
		# Draw 7 star nodes
		for i in pts.size():
			var lit: bool = i < stars and not lost
			var sc: Color = COL_GOLD_PULSE if (lit and (i == 6 or east)) else (rim_col if lit else Color("#4C4238", 0.75))
			var rad: float = 2.4 if lit else 1.5
			if lit:
				draw_circle(pts[i], rad + 1.3, Color(sc, 0.28))
			draw_circle(pts[i], rad, sc)

		if font != null:
			var tx: float = r.size.x - tw - 5.0
			var ty: float = (r.size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
			draw_string(font, Vector2(tx, ty), count_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_GOLD_PULSE if east else COL_BONE_TEXT)


## Custom-drawn Queued Next-Hit Empower Reticle badge (`E14`): crisp vector crosshair diamond + label.
class EmpowerReticleBadge extends Control:
	var label_text: String = "Empower Ready"
	var compact: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(96.0, 20.0)

	func configure_empower(p_label: String, p_compact: bool) -> void:
		label_text = p_label
		compact = p_compact
		_refit()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_THEME_CHANGED:
			_refit()

	func _refit() -> void:
		var font: Font = get_theme_default_font()
		var fs: int = 10 if compact else 11
		var tw: float = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else float(label_text.length()) * 6.8
		tw = maxf(tw, float(label_text.length()) * (6.2 if compact else 6.6))
		custom_minimum_size = Vector2(clampf(tw + 26.0, 68.0, 160.0), 16.0 if compact else 20.0)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#241709", 0.96)
		sb.border_color = COL_GOLD_PULSE
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, r)

		# Crisp gold crosshair reticle icon on the left
		var c := Vector2(10.0, r.size.y * 0.5)
		draw_arc(c, 5.0, 0.0, TAU, 16, COL_GOLD_PULSE, 1.3)
		draw_line(c + Vector2(-7.0, 0.0), c + Vector2(-3.0, 0.0), COL_GOLD_PULSE, 1.2)
		draw_line(c + Vector2(3.0, 0.0), c + Vector2(7.0, 0.0), COL_GOLD_PULSE, 1.2)
		draw_line(c + Vector2(0.0, -7.0), c + Vector2(0.0, -3.0), COL_GOLD_PULSE, 1.2)
		draw_line(c + Vector2(0.0, 3.0), c + Vector2(0.0, 7.0), COL_GOLD_PULSE, 1.2)
		draw_circle(c, 1.8, Color("#FFF3C4"))

		var font: Font = get_theme_default_font()
		if font != null:
			var fs: int = 10 if compact else 11
			var ty: float = (r.size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
			draw_string(font, Vector2(20.0, ty), label_text, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, r.size.x - 24.0), fs, Color("#FFF2C6"))


## Custom-drawn Pre-Cashout Counter Pip badge (`E14`): fraction label + bottom progress track + gold pulse rim at `cap - 1`.
class CounterPipBadge extends Control:
	var label_text: String = ""
	var cur_val: int = 0
	var cap_val: int = 1
	var accent: Color = COL_BRASS
	var pulse_gold: bool = false
	var compact: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(58.0, 20.0)

	func configure_counter(p_label: String, p_cur: int, p_cap: int, p_accent: Color, p_pulse: bool, p_compact: bool) -> void:
		label_text = p_label
		cur_val = p_cur
		cap_val = maxi(1, p_cap)
		accent = p_accent
		pulse_gold = p_pulse
		compact = p_compact
		_refit()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_THEME_CHANGED:
			_refit()

	func _refit() -> void:
		var font: Font = get_theme_default_font()
		var fs: int = 10 if compact else 11
		var tw: float = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else float(label_text.length()) * 6.8
		tw = maxf(tw, float(label_text.length()) * (6.2 if compact else 6.6))
		custom_minimum_size = Vector2(clampf(tw + 16.0, 48.0, 128.0), 16.0 if compact else 20.0)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var rim: Color = COL_GOLD_PULSE if pulse_gold else Color(accent, 0.85)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#24190C", 0.95) if pulse_gold else COL_PILL_BG
		sb.border_color = rim
		sb.set_border_width_all(2 if pulse_gold else 1)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, r)

		# Subtle bottom fill track showing progress to cashout
		var track := Rect2(Vector2(3.0, r.size.y - 3.5), Vector2(maxf(4.0, r.size.x - 6.0), 2.0))
		draw_rect(track, Color(0.06, 0.04, 0.03, 0.85))
		var share: float = clampf(float(cur_val) / float(cap_val), 0.0, 1.0)
		draw_rect(Rect2(track.position, Vector2(track.size.x * share, track.size.y)), COL_GOLD_PULSE if pulse_gold else accent)

		var font: Font = get_theme_default_font()
		if font != null:
			var fs: int = 10 if compact else 11
			var ty: float = (r.size.y - 1.5 + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
			draw_string(font, Vector2(6.0, ty), label_text, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, r.size.x - 10.0), fs, Color("#FFF2C6") if pulse_gold else COL_BONE_TEXT)


## Classifies a native `LK_MISS` / `pay()` slot-hold reason into a compact localized badge tag,
## full label, and high-contrast accent colour. Returns `{code, tag, label, color}`.
static func classify_hold_reason(
	reason: String, loc_override: Loc = null, colourblind: bool = false
) -> Dictionary:
	var r: String = reason.strip_edges().to_lower()
	match r:
		"oom", "no_qi", "low_qi", "qi", "no_qi_or_hp":
			return {
				"code": "oom",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_oom", "OOM"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_oom_full", "Out of Spiritual Power"),
				"color": Color("#56B4E9") if colourblind else Color("#5C9CE6"),
			}
		"guard", "ai_guard", "guard_false":
			return {
				"code": "guard",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_guard", "Guard"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_guard_full", "Guard Condition Unmet"),
				"color": Color("#E69F00") if colourblind else Color("#D8A648"),
			}
		"silenced", "silence", "curse_blocked", "suppressed":
			return {
				"code": "silenced",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_silenced", "Silenced"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_silenced_full", "Silenced or Suppressed"),
				"color": Color("#D55E00") if colourblind else Color("#D64B4B"),
			}
		"soul_locked", "soul_lock":
			return {
				"code": "soul_locked",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_soul_lock", "Soul Lock"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_soul_lock_full", "Soul Locked"),
				"color": COL_INDIGO_SOUL_CB if colourblind else Color("#8A76F0"),
			}
		"sealed_qi", "qi_sealed":
			return {
				"code": "sealed_qi",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_sealed_qi", "Sealed Qi"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_sealed_qi_full", "Spiritual Power Sealed"),
				"color": Color("#CC79A7") if colourblind else Color("#B56AE6"),
			}
		"pool_empty", "empty_pool", "no_pool":
			return {
				"code": "pool_empty",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_pool_empty", "Pool Empty"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_pool_empty_full", "Resource Pool Exhausted"),
				"color": Color("#56B4E9") if colourblind else Color("#6B9AC4"),
			}
		"held_rest", "held":
			return {
				"code": "held",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_held", "Held"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_held_full", "Held in Rest"),
				"color": COL_WALL_AMBER,
			}
		"stock_empty", "out_of_stock":
			return {
				"code": "stock_empty",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_empty", "Empty"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_empty_full", "Stock Exhausted"),
				"color": Color("#8E7B60"),
			}
		"no_hp", "hp", "blood", "low_hp":
			return {
				"code": "no_hp",
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_no_hp", "Low HP"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_no_hp_full", "Insufficient Vitality"),
				"color": Color("#D55E00") if colourblind else Color("#C9524C"),
			}
		"channeling", "stopped", "hesitated":
			return {
				"code": r,
				"tag": tr_hud(loc_override, "ui.fight_hud.hold_busy", "Busy"),
				"label": tr_hud(loc_override, "ui.fight_hud.hold_busy_full", "Channeling or Interrupted"),
				"color": Color("#9E9689"),
			}
		_:
			if r == "":
				return {"code": "", "tag": "", "label": "", "color": COL_BRASS}
			var hum: String = FightLog.humanize_id(r)
			return {"code": r, "tag": hum.left(10), "label": hum, "color": COL_BRASS}


## Extracts deterministic Act-Transition Ribbon events (`qi_exhausted`, `ward_broken`, `fatigue_onset`)
## sorted by timestamp (ms) from a fight DTO and its rows.
## Creates a layer-aware ward/shield tracker seeded from a fighter's serialized [param info] and [param qi_base].
## Shared by [method derive_act_transitions] and [method FightScreen._compute_ward_state] so stacked cast wards
## (`sh:<bar_id>`), standing shield recharges (`standing:<bar_id>`), and talisman wards never overwrite each other
## or produce contradictory HUD totals vs timeline `ward_broken` markers (Codex NEW-P2-01).
static func new_ward_layer_tracker(
	info: Dictionary, qi_base: float, fallback_ward_id: String = ""
) -> Dictionary:
	var stack: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var standing_seq: int = 1

	# 1. Seed standing / initial wards from info["wards"], preserving distinct inner->outer order.
	var ward_shield_sum: float = 0.0
	for raw_w in Array(info.get("wards", [])):
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wid: String = str(wd.get("id", "")).strip_edges()
		var sh_sz: float = maxf(0.0, float(wd.get("shield", 0.0)))
		if sh_sz > 0.0 and sh_sz <= 5.0 and qi_base > 0.0:
			sh_sz *= qi_base
		if wid == "" and sh_sz <= 0.0:
			continue
		if wid != "" and seen_ids.has(wid):
			continue
		if wid != "":
			seen_ids[wid] = true
		var w_model: String = str(wd.get("model", "")).strip_edges().to_lower()
		var is_sh: bool = sh_sz > 0.0 or w_model == "shield"
		var is_cast_ward: bool = w_model == "cast"
		var bar_key: String = "ward:" + (wid if wid != "" else fallback_ward_id)
		if is_sh and not is_cast_ward:
			bar_key = "standing:%d" % standing_seq
			standing_seq += 1
		if not is_cast_ward:
			ward_shield_sum += sh_sz
		stack.append({
			"bar_key": bar_key,
			"ward_id": wid if wid != "" else fallback_ward_id,
			"model": w_model,
			"max": 0.0 if is_cast_ward else sh_sz,
			"cur": 0.0 if is_cast_ward else sh_sz,
			"until": -1.0,
			"is_shield": is_sh,
			"is_standing": is_sh and not is_cast_ward,
			"is_talisman": false,
			"active": not is_cast_ward,
		})

	# 2. Seed initial non-body shields from info["shields"] when not already accounted for by wards.
	var info_shield_sum: float = 0.0
	var extra_shields: Array[Dictionary] = []
	for raw_sh in Array(info.get("shields", [])):
		if raw_sh is Dictionary and not bool((raw_sh as Dictionary).get("body", false)):
			var shd: Dictionary = raw_sh as Dictionary
			var sz: float = maxf(0.0, float(shd.get("size", 0.0)))
			if sz > 0.0 and sz <= 5.0 and qi_base > 0.0:
				sz *= qi_base
			if sz > 0.0:
				info_shield_sum += sz
				extra_shields.append({"def": shd, "size": sz})
	if info_shield_sum > ward_shield_sum + 0.01:
		var delta_sh: float = info_shield_sum - ward_shield_sum
		var assigned_existing: bool = false
		if ward_shield_sum <= 0.0:
			for entry in stack:
				if bool(entry["is_shield"]) and float(entry["max"]) <= 0.0 and bool(entry["active"]):
					entry["max"] = delta_sh
					entry["cur"] = delta_sh
					entry["is_standing"] = true
					if not str(entry.get("bar_key", "")).begins_with("standing:"):
						entry["bar_key"] = "standing:%d" % standing_seq
						standing_seq += 1
					assigned_existing = true
					break
		if not assigned_existing:
			if ward_shield_sum <= 0.0 and extra_shields.size() > 1:
				for ex in extra_shields:
					var shd_e: Dictionary = ex["def"] as Dictionary
					var sz_e: float = float(ex["size"])
					var sh_id_e: String = str(shd_e.get("id", shd_e.get("ward_id", fallback_ward_id))).strip_edges()
					stack.append({
						"bar_key": "standing:%d" % standing_seq,
						"ward_id": sh_id_e if sh_id_e != "" else fallback_ward_id,
						"model": "shield",
						"max": sz_e,
						"cur": sz_e,
						"until": -1.0,
						"is_shield": true,
						"is_standing": true,
						"is_talisman": false,
						"active": true,
					})
					standing_seq += 1
			else:
				var first_def: Dictionary = (extra_shields[0]["def"] as Dictionary) if not extra_shields.is_empty() else {}
				var sh_id: String = str(first_def.get("id", first_def.get("ward_id", fallback_ward_id))).strip_edges()
				stack.append({
					"bar_key": "standing:%d" % standing_seq,
					"ward_id": sh_id if sh_id != "" else fallback_ward_id,
					"model": "shield",
					"max": delta_sh,
					"cur": delta_sh,
					"until": -1.0,
					"is_shield": true,
					"is_standing": true,
					"is_talisman": false,
					"active": true,
				})
				standing_seq += 1

	return {
		"stack": stack,
		"total_ward_max": maxf(ward_shield_sum, info_shield_sum),
		"ward_broken_all": false,
		"last_ward_id": fallback_ward_id,
		"fallback_ward_id": fallback_ward_id,
	}


## Expires any timed shield layers (`until >= 0.0`) whose deadline has passed at [param now_ms].
static func ward_tracker_expire(tracker: Dictionary, now_ms: float) -> void:
	var stack: Array = tracker.get("stack", [])
	for raw_l in stack:
		var layer: Dictionary = raw_l as Dictionary
		if not bool(layer.get("active", false)):
			continue
		var u_ms: float = float(layer.get("until", -1.0))
		if u_ms >= 0.0 and now_ms >= u_ms:
			layer["cur"] = 0.0
			layer["active"] = false


## Returns total currently active shield HP across all tracked layers.
static func ward_tracker_total_shield(tracker: Dictionary) -> float:
	var total: float = 0.0
	for raw_l in tracker.get("stack", []):
		var layer: Dictionary = raw_l as Dictionary
		if bool(layer.get("active", false)) and float(layer.get("max", 0.0)) > 0.0:
			total += maxf(0.0, float(layer.get("cur", 0.0)))
	return total


## Drains [param soak_amt] from active shield layers in FIFO insertion order
## (matching C++ `defence_path.hpp`: standing shields initialized first drain before cast shields).
## Returns `true` when total active shield drops from `> 0.0001` to `<= 0.0001` (shield break).
static func ward_tracker_drain(tracker: Dictionary, soak_amt: float) -> bool:
	if soak_amt <= 0.0:
		return false
	var before_tot: float = ward_tracker_total_shield(tracker)
	if before_tot <= 0.0001:
		return false
	var stack: Array = tracker.get("stack", [])
	var rem: float = soak_amt
	for idx in stack.size():
		if rem <= 0.0001:
			break
		var layer: Dictionary = stack[idx] as Dictionary
		if not bool(layer.get("active", false)):
			continue
		if float(layer.get("max", 0.0)) > 0.0 and float(layer.get("cur", 0.0)) > 0.0:
			var cur_v: float = float(layer["cur"])
			var taken: float = minf(cur_v, rem)
			layer["cur"] = maxf(0.0, cur_v - taken)
			rem -= taken
			if float(layer["cur"]) <= 0.0001:
				layer["cur"] = 0.0
				layer["active"] = false
	var after_tot: float = ward_tracker_total_shield(tracker)
	return after_tot <= 0.0001


## Applies a single combat log [param r] to [param tracker] for [param side] (`"A"` or `"B"`).
## Returns `true` when this row caused a ward/shield break on [param side].
static func ward_tracker_apply_row(
	tracker: Dictionary, r: Dictionary, side: String, skip_hit_if_defend_ts: Dictionary = {}
) -> bool:
	var row_t: float = float(r.get("t_ms", 0.0))
	ward_tracker_expire(tracker, row_t)
	var kind: String = str(r.get("kind", "")).to_lower()
	var r_side: String = str(r.get("side", "")).to_upper()
	var vals: Array = Array(r.get("values", []))
	var raw_art_s: String = str(r.get("art", "")).strip_edges()
	var raw_art_low: String = raw_art_s.to_lower()
	var stack: Array = tracker.get("stack", [])
	var fallback_ward_id: String = str(tracker.get("fallback_ward_id", ""))
	var is_effect_ward_raise: bool = (
		kind == "effect" and (raw_art_low == "ward_raise" or raw_art_low.begins_with("ward_raise:"))
	)

	if (kind in ["tal_ward", "ward_raise"] or is_effect_ward_raise) and r_side == side:
		var tag: String = raw_art_s
		if is_effect_ward_raise:
			tag = raw_art_s.substr(11).strip_edges() if raw_art_low.begins_with("ward_raise:") else ""
		var tag_low: String = tag.to_lower()
		var add_sz: float = maxf(0.0, float(r.get("amount", float(vals[0]) if vals.size() > 0 else 0.0)))
		var until_w: float = float(vals[1]) if vals.size() >= 2 and float(vals[1]) > 0.0 else -1.0
		var bar_id_v: int = int(round(float(vals[2]))) if vals.size() >= 3 and float(vals[2]) > 0.0 else -1
		var cap_v: float = maxf(0.0, float(vals[3])) if vals.size() >= 4 and float(vals[3]) > 0.0 else 0.0

		var is_standing_row: bool = is_effect_ward_raise and (
			tag_low == "standing" or tag_low.begins_with("standing:")
		)
		var is_sh_bar_row: bool = is_effect_ward_raise and tag_low.begins_with("sh:")
		var is_tal: bool = (
			(not is_effect_ward_raise)
			and ((kind == "tal_ward") or tag_low.begins_with("tal:") or tag_low.contains("kim_cuong"))
		)

		var bar_key: String = ""
		var display_wid: String = fallback_ward_id
		var found_idx: int = -1

		if is_standing_row:
			bar_key = (
				tag_low
				if tag_low.begins_with("standing:")
				else ("standing:%d" % bar_id_v if bar_id_v > 0 else "standing:1")
			)
			for idx in stack.size():
				if str((stack[idx] as Dictionary).get("bar_key", "")) == bar_key:
					found_idx = idx
					break
			if found_idx < 0 and bar_id_v <= 1:
				for idx in stack.size():
					var cand: Dictionary = stack[idx] as Dictionary
					if bool(cand.get("is_standing", false)) and bool(cand.get("is_shield", false)):
						found_idx = idx
						break
		elif is_sh_bar_row:
			bar_key = tag_low
			for idx in stack.size():
				if str((stack[idx] as Dictionary).get("bar_key", "")) == bar_key:
					found_idx = idx
					break
		else:
			if tag == "" and kind == "tal_ward":
				tag = "kim_cuong"
				tag_low = "kim_cuong"
			if tag != "":
				display_wid = tag
				tracker["last_ward_id"] = tag
				bar_key = ("tal:" + tag) if is_tal else ("named:" + tag)
				for idx in stack.size():
					var cand_n: Dictionary = stack[idx] as Dictionary
					if str(cand_n.get("bar_key", "")) == bar_key or str(cand_n.get("ward_id", "")) == tag:
						found_idx = idx
						break
			elif until_w >= 0.0:
				# Legacy untagged cast ward_raise: never overwrite an active standing shield.
				bar_key = "sh:legacy_cast"
				for idx in range(stack.size() - 1, -1, -1):
					var cand_c: Dictionary = stack[idx] as Dictionary
					if str(cand_c.get("bar_key", "")) == bar_key:
						found_idx = idx
						break
				if found_idx < 0:
					for idx in range(stack.size() - 1, -1, -1):
						var cand_i: Dictionary = stack[idx] as Dictionary
						if (
							bool(cand_i.get("is_shield", false))
							and not bool(cand_i.get("is_talisman", false))
							and not bool(cand_i.get("active", false))
						):
							found_idx = idx
							break
			else:
				# Legacy untagged standing recharge.
				bar_key = "standing:1"
				for idx in stack.size():
					var cand_s: Dictionary = stack[idx] as Dictionary
					if bool(cand_s.get("is_standing", false)) and bool(cand_s.get("is_shield", false)):
						found_idx = idx
						break
				if found_idx < 0:
					for idx in range(stack.size() - 1, -1, -1):
						var cand_g: Dictionary = stack[idx] as Dictionary
						if bool(cand_g.get("is_shield", false)) and not bool(cand_g.get("is_talisman", false)):
							found_idx = idx
							break

		if found_idx >= 0:
			var existing: Dictionary = stack[found_idx] as Dictionary
			if is_standing_row:
				var cap_s: float = maxf(float(existing.get("max", 0.0)), maxf(cap_v, add_sz))
				existing["max"] = cap_s
				existing["cur"] = minf(cap_s, add_sz) if cap_s > 0.0 else add_sz
				existing["until"] = -1.0
				existing["is_shield"] = true
				existing["is_standing"] = true
				existing["active"] = float(existing["cur"]) > 0.0001
			else:
				stack.remove_at(found_idx)
				if add_sz > 0.0:
					if is_tal or is_sh_bar_row or until_w >= 0.0:
						var cap_r: float = maxf(float(existing.get("max", 0.0)), maxf(cap_v, add_sz))
						existing["max"] = cap_r
						existing["cur"] = add_sz
					else:
						var cap_e: float = maxf(float(existing.get("max", 0.0)), maxf(cap_v, add_sz))
						existing["max"] = cap_e
						existing["cur"] = minf(cap_e, float(existing.get("cur", 0.0)) + add_sz)
					existing["is_shield"] = true
				elif float(existing.get("max", 0.0)) > 0.0:
					existing["cur"] = float(existing["max"])
				existing["until"] = until_w
				existing["active"] = true
				existing["is_talisman"] = bool(existing.get("is_talisman", false)) or is_tal
				stack.append(existing)
		else:
			var init_max: float = maxf(add_sz, cap_v)
			stack.append({
				"bar_key": bar_key if bar_key != "" else ("ward:" + display_wid),
				"ward_id": display_wid if display_wid != "" else fallback_ward_id,
				"model": "shield" if init_max > 0.0 else "resist",
				"max": init_max,
				"cur": add_sz,
				"until": -1.0 if is_standing_row else until_w,
				"is_shield": init_max > 0.0,
				"is_standing": is_standing_row,
				"is_talisman": is_tal,
				"active": init_max <= 0.0 or add_sz > 0.0001,
			})

		var active_max_sum: float = 0.0
		for raw_l in stack:
			var lyr: Dictionary = raw_l as Dictionary
			if bool(lyr.get("active", false)) and float(lyr.get("max", 0.0)) > 0.0:
				active_max_sum += float(lyr["max"])
		tracker["total_ward_max"] = maxf(float(tracker.get("total_ward_max", 0.0)), active_max_sum)
		tracker["ward_broken_all"] = false
		return false

	if kind in ["ward_break", "ward_shatter"] and r_side == side:
		var b_art: String = raw_art_s
		var broke_idx: int = -1
		if b_art != "":
			for idx in range(stack.size() - 1, -1, -1):
				var cl: Dictionary = stack[idx] as Dictionary
				if bool(cl.get("active", false)) and (
					str(cl.get("ward_id", "")) == b_art or str(cl.get("bar_key", "")) == b_art
				):
					broke_idx = idx
					break
		if broke_idx < 0:
			for idx in range(stack.size() - 1, -1, -1):
				if bool((stack[idx] as Dictionary).get("active", false)):
					broke_idx = idx
					break
		if broke_idx >= 0:
			(stack[broke_idx] as Dictionary)["cur"] = 0.0
			(stack[broke_idx] as Dictionary)["active"] = false
		else:
			tracker["ward_broken_all"] = true
		return true

	if kind == "ward_absorb" and r_side == side:
		var soak_a: float = maxf(0.0, float(r.get("amount", float(vals[0]) if vals.size() > 0 else 0.0)))
		return ward_tracker_drain(tracker, soak_a)

	if kind == "defend" and r_side == side:
		var soak_d: float = maxf(0.0, float(r.get("ward_sh", 0.0)))
		return ward_tracker_drain(tracker, soak_d)

	if kind == "hit":
		var other_s: String = str(r.get("other", "")).to_upper()
		var tgt: String = other_s if other_s in ["A", "B"] else ("B" if r_side == "A" else "A")
		if tgt == side:
			var tm_k: int = int(round(row_t))
			if skip_hit_if_defend_ts.is_empty() or not skip_hit_if_defend_ts.has(tm_k):
				var sh_soak: float = 0.0
				if r.has("ward_sh"):
					sh_soak = maxf(0.0, float(r.get("ward_sh", 0.0)))
				elif vals.size() >= 2:
					sh_soak = maxf(0.0, float(vals[0]) - float(vals[1]))
				return ward_tracker_drain(tracker, sh_soak)

	return false


## Derives narrative act transitions (`qi_exhausted`, `ward_break`, `fatigue`, etc.) from a fight result and log rows.
static func derive_act_transitions(fight: Dictionary, rows: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var autopsy: Dictionary = Dictionary(fight.get("autopsy_summary", fight.get("autopsy", {})))
	for side in ["A", "B"]:
		var side_l: String = side.to_lower()
		var aut_s: Dictionary = Dictionary(autopsy.get(side_l, {}))
		var end_s: Dictionary = Dictionary(fight.get(side_l + "_end", {}))
		var dry_ms: int = int(aut_s.get("dry_at_ms", end_s.get("dry_at_ms", -1)))
		if side == "A" and dry_ms < 0 and autopsy.has("dry_at_ms"):
			dry_ms = int(autopsy.get("dry_at_ms", -1))
		if dry_ms >= 0:
			out.append({
				"kind": "qi_exhausted",
				"side": side,
				"t_ms": float(dry_ms),
			})
	var fatigue_seen: bool = false
	var ward_break_seen := {"A": -99999.0, "B": -99999.0}
	var max_pulse_qi := {"A": 0.0, "B": 0.0}
	for raw_p in rows:
		if raw_p is Dictionary and str((raw_p as Dictionary).get("kind", "")).to_lower() == "pulse":
			var ps: String = str((raw_p as Dictionary).get("side", "")).to_upper()
			var pvals: Array = Array((raw_p as Dictionary).get("values", []))
			if ps in ["A", "B"] and pvals.size() >= 2:
				max_pulse_qi[ps] = maxf(float(max_pulse_qi[ps]), maxf(0.0, float(pvals[1])))
	var trackers := {}
	for side_s in ["A", "B"]:
		var side_sl: String = side_s.to_lower()
		var info_s: Dictionary = Dictionary(fight.get(side_sl, {}))
		var end_s: Dictionary = Dictionary(fight.get(side_sl + "_end", {}))
		var qi_base: float = float(end_s.get("linh_luc_base", end_s.get("qi_base", 0.0)))
		if qi_base <= 0.0:
			qi_base = float(max_pulse_qi[side_s])
		trackers[side_s] = new_ward_layer_tracker(info_s, qi_base)
	var defend_ts := {"A": {}, "B": {}}
	for raw_d in rows:
		if raw_d is Dictionary and str((raw_d as Dictionary).get("kind", "")).to_lower() == "defend":
			var ds: String = str((raw_d as Dictionary).get("side", "")).to_upper()
			if ds in ["A", "B"]:
				(defend_ts[ds] as Dictionary)[int(round(float((raw_d as Dictionary).get("t_ms", 0.0))))] = true
	var record_ward_break := func(w_side: String, w_tm: float) -> void:
		if not (w_side in ["A", "B"]):
			return
		if w_tm - float(ward_break_seen[w_side]) > 250.0:
			ward_break_seen[w_side] = w_tm
			out.append({
				"kind": "ward_broken",
				"side": w_side,
				"t_ms": w_tm,
			})
	for raw_r in rows:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var kind: String = str(r.get("kind", "")).to_lower()
		var side: String = str(r.get("side", "A")).to_upper()
		var tm: float = float(r.get("t_ms", 0.0))
		for s_chk in ["A", "B"]:
			if ward_tracker_apply_row(trackers[s_chk] as Dictionary, r, s_chk, defend_ts[s_chk] as Dictionary):
				record_ward_break.call(s_chk, tm)
		if kind == "fatigue" and not fatigue_seen:
			fatigue_seen = true
			out.append({
				"kind": "fatigue_onset",
				"side": side if side in ["A", "B"] else "A",
				"t_ms": tm,
			})
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ta: float = float(a.get("t_ms", 0.0))
			var tb: float = float(b.get("t_ms", 0.0))
			if not is_equal_approx(ta, tb):
				return ta < tb
			return str(a.get("kind", "")) < str(b.get("kind", ""))
	)
	return out


## Brief, high-contrast Act-Transition Ribbon banner (`Qi Exhausted`, `Ward Broken`, `Fatigue Onset`)
## mounted inside `CalligraphyRibbonLayer` (zero raw emojis, strictly <= 56 px tall so 720p stays clean).
class ActTransitionRibbon extends PanelContainer:
	var kind: String = ""
	var side: String = ""
	var title_text: String = ""
	var subtitle_text: String = ""
	var accent: Color = COL_BRASS

	var _title_lbl: Label = null
	var _sub_lbl: Label = null
	var _icon_rect: TextureRect = null

	func _init() -> void:
		name = "ActTransitionRibbon"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var row := HBoxContainer.new()
		row.name = "ActRibbonRow"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", 8)
		add_child(row)
		_icon_rect = TextureRect.new()
		_icon_rect.name = "ActRibbonIcon"
		_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon_rect.custom_minimum_size = Vector2(18, 18)
		_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(_icon_rect)
		var col := VBoxContainer.new()
		col.name = "ActRibbonTextCol"
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override(&"separation", 1)
		row.add_child(col)
		_title_lbl = Label.new()
		_title_lbl.name = "ActRibbonTitle"
		_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(_title_lbl)
		_sub_lbl = Label.new()
		_sub_lbl.name = "ActRibbonSubtitle"
		_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(_sub_lbl)

	func configure_ribbon(
		p_kind: String,
		p_side: String,
		p_title: String,
		p_subtitle: String,
		p_accent: Color,
		p_icon: Texture2D = null,
		p_compact: bool = false
	) -> void:
		kind = p_kind
		side = p_side
		title_text = p_title
		subtitle_text = p_subtitle
		accent = p_accent
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#140C08", 0.94)
		sb.border_color = p_accent
		sb.border_width_top = 2
		sb.border_width_bottom = 2
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 14 if not p_compact else 10
		sb.content_margin_right = 14 if not p_compact else 10
		sb.content_margin_top = 4 if not p_compact else 3
		sb.content_margin_bottom = 4 if not p_compact else 3
		add_theme_stylebox_override(&"panel", sb)
		_icon_rect.texture = p_icon
		_icon_rect.visible = p_icon != null
		_title_lbl.text = p_title
		_title_lbl.add_theme_font_size_override(&"font_size", 12 if p_compact else 14)
		_title_lbl.add_theme_color_override(&"font_color", p_accent.lightened(0.35))
		_sub_lbl.text = p_subtitle
		_sub_lbl.visible = p_subtitle != ""
		_sub_lbl.add_theme_font_size_override(&"font_size", 10 if p_compact else 11)
		_sub_lbl.add_theme_color_override(&"font_color", COL_BONE_TEXT)


## Custom-drawn Ward-Intent Glyph + Tag Badge (`E16`): renders unmistakable Canopy (*Break Me!*),
## Reflect/Thorns, Drain, Cast, or Reserved vector icons cleanly at any resolution.
class WardIntentBadge extends Control:
	var glyph: String = "cast"
	var tag_text: String = "CAST"
	var accent: Color = COL_BRASS
	var compact: bool = false
	var icon_only: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(56.0, 18.0)

	func configure_intent(p_glyph: String, p_tag: String, p_accent: Color, p_compact: bool = false, p_icon_only: bool = false) -> void:
		glyph = p_glyph
		tag_text = p_tag
		accent = p_accent
		compact = p_compact
		icon_only = p_icon_only
		_refit()
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_THEME_CHANGED:
			_refit()

	func _refit() -> void:
		if icon_only:
			var sz: float = 16.0 if compact else 18.0
			custom_minimum_size = Vector2(sz, sz)
		else:
			var font: Font = get_theme_default_font()
			var fs: int = 9 if compact else 10
			var tw: float = font.get_string_size(tag_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else float(tag_text.length()) * 6.8
			tw = maxf(tw, float(tag_text.length()) * (6.2 if compact else 6.5))
			custom_minimum_size = Vector2(clampf(tw + 26.0, 54.0, 152.0), 16.0 if compact else 18.0)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#140D09", 0.94)
		sb.border_color = accent
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(3)
		draw_style_box(sb, r)

		var c := Vector2(r.size.x * 0.5 if icon_only else 9.0, r.size.y * 0.5)
		_draw_intent_glyph(c, 5.0 if compact else 5.5)

		if not icon_only:
			var font: Font = get_theme_default_font()
			if font != null:
				var fs: int = 9 if compact else 10
				var ty: float = (r.size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
				draw_string(font, Vector2(17.0, ty), tag_text, HORIZONTAL_ALIGNMENT_LEFT, maxf(10.0, r.size.x - 19.0), fs, COL_BONE_TEXT)

	func _draw_intent_glyph(c: Vector2, rad: float) -> void:
		match glyph:
			"canopy":
				# Umbrella dome + glowing crack line (*Break Me!*)
				draw_arc(c + Vector2(0.0, 1.5), rad, PI, TAU, 12, accent, 1.6)
				draw_line(c + Vector2(-rad, 1.5), c + Vector2(rad, 1.5), accent, 1.2)
				draw_polyline(PackedVector2Array([
					c + Vector2(0.5, -rad + 0.5),
					c + Vector2(-1.5, 0.5),
					c + Vector2(1.5, 2.5),
					c + Vector2(-0.5, rad),
				]), COL_GOLD_PULSE, 1.3)
			"reflect":
				# Twin outward counter-thorn chevrons
				draw_polyline(PackedVector2Array([
					c + Vector2(-1.0, -rad),
					c + Vector2(-rad, 0.0),
					c + Vector2(-1.0, rad),
				]), accent, 1.6)
				draw_polyline(PackedVector2Array([
					c + Vector2(1.0, -rad),
					c + Vector2(rad, 0.0),
					c + Vector2(1.0, rad),
				]), accent, 1.6)
				draw_circle(c, 1.5, COL_GOLD_PULSE)
			"drain":
				# Frost/jade teardrop siphon
				var drop := PackedVector2Array([
					c + Vector2(0.0, -rad),
					c + Vector2(rad * 0.72, rad * 0.3),
					c + Vector2(0.0, rad),
					c + Vector2(-rad * 0.72, rad * 0.3),
				])
				draw_colored_polygon(drop, accent)
			"reserved":
				# Cornerstone anchor lock square + inner diamond
				var sq := Rect2(c - Vector2(rad * 0.72, rad * 0.72), Vector2(rad * 1.44, rad * 1.44))
				draw_rect(sq, accent, false, 1.5)
				draw_rect(sq.grow(-2.0), Color(accent, 0.65))
			_:
				# Cast diamond spark
				var dia := PackedVector2Array([
					c + Vector2(0.0, -rad),
					c + Vector2(rad * 0.85, 0.0),
					c + Vector2(0.0, rad),
					c + Vector2(-rad * 0.85, 0.0),
				])
				draw_colored_polygon(dia, Color(accent, 0.88))
				draw_polyline(dia + PackedVector2Array([dia[0]]), Color("#FFF2C6"), 1.0)
