extends RefCounted
## Pure Story-preset auto-pause pacing & drought-relief helper (`AC-OG-30`, ADR-0017).
##
## Keeps `game_session.gd` well below its line-count baseline while tightening:
## - `small` (`4`-watched) toward `[7, 14]` pauses per 50y (curbing `great_power_shift`, `duel`, and
##   rapid back-to-back death spikes in Turbulent/Cataclysmic windows while relieving 9y dry spells).
## - `zero` (`0`-watched) above the `>= 2` pauses per 50y floor via 20y drought relief on genuine
##   `great_power_shift` / major `world_catastrophe_or_cycle` triggers (zero synthetic pauses).
## - `large` (`16`-watched) behavior stays identical (`84/84` in `[12, 28]`).


## Resolves the pacing tier (`"zero"`, `"small"`, or `"large"`) from watched count and config.
static func tier_for_watched(w_count: int, wp_all: Dictionary) -> String:
	var zero_max: int = 1
	if wp_all.has("zero") and wp_all["zero"] is Dictionary:
		zero_max = maxi(0, int((wp_all["zero"] as Dictionary).get("max_watched", 1)))
	var small_max: int = 8
	if wp_all.has("small") and wp_all["small"] is Dictionary:
		small_max = maxi(zero_max + 1, int((wp_all["small"] as Dictionary).get("max_watched", 8)))
	if w_count <= zero_max:
		return "zero"
	if w_count <= small_max:
		return "small"
	return "large"


## True when a 0-watched (or drought-starved 4-watched) Story-preset run has experienced a prolonged
## quiet drought and no explicit user override disabled `world_catastrophe_or_cycle`. When `last_pause_s < 0`
## (opening window before the first auto-pause), falls back to [param start_abs_s] if supplied.
## `large` (`16`-watched) never unlocks drought catastrophes.
static func allows_zero_drought_catastrophe(
	is_story_preset: bool,
	raw_prefs: Dictionary,
	w_count: int,
	tkey: String,
	abs_s: int,
	last_pause_s: int,
	story_filters: Dictionary,
	start_abs_s: int = -1
) -> bool:
	if not is_story_preset or tkey != "world_catastrophe_or_cycle":
		return false
	if raw_prefs.has("world_catastrophe_or_cycle"):
		return false
	var wp_all: Dictionary = Dictionary(story_filters.get("watched_pacing", {}))
	var tier_key: String = tier_for_watched(w_count, wp_all)
	if tier_key == "large":
		return false
	var tier_cfg: Dictionary = Dictionary(wp_all.get(tier_key, {}))
	var drought_s: int = 0
	if tier_cfg.has("catastrophe_drought_seasons"):
		drought_s = maxi(0, int(tier_cfg.get("catastrophe_drought_seasons", 0)))
	elif tier_key == "zero":
		drought_s = maxi(0, int(tier_cfg.get("drought_relief_seasons", 80)))
	if drought_s <= 0:
		return false
	var ref_s: int = last_pause_s if last_pause_s >= 0 else start_abs_s
	return ref_s >= 0 and abs_s >= ref_s and (abs_s - ref_s) >= drought_s


## Filters Story-preset auto-pause candidates using per-tier spacing and gentle drought relief.
## Relies strictly on persisted `last_pause_s` and `last_trig_s` for save/reload bit-identity.
static func filter_story_matches(
	matches: Array,
	w_count: int,
	abs_s: int,
	last_pause_s: int,
	last_trig_s: Dictionary,
	story_filters: Dictionary
) -> Array:
	if matches.is_empty():
		return matches
	var wp_all: Dictionary = Dictionary(story_filters.get("watched_pacing", {}))
	var tier_key: String = tier_for_watched(w_count, wp_all)
	var tier_cfg: Dictionary = Dictionary(wp_all.get(tier_key, {}))
	var default_min_gap: int = 4 if tier_key == "zero" else (8 if tier_key == "small" else 6)
	var min_gap: int = maxi(0, int(tier_cfg.get("min_pause_gap_seasons", story_filters.get("min_pause_gap_seasons", default_min_gap))))
	var global_min_gap: int = maxi(0, int(tier_cfg.get("global_min_gap_seasons", 5 if tier_key == "large" else 0)))
	var death_gap: int = maxi(0, int(tier_cfg.get("death_gap_seasons", 4 if tier_key != "zero" else 0)))
	var drought_s: int = maxi(0, int(tier_cfg.get("drought_relief_seasons", 0)))
	var drought_global_gap: int = maxi(0, int(tier_cfg.get("drought_global_min_gap_seasons", 4)))
	var drought_per_trig_cap: int = maxi(0, int(tier_cfg.get("drought_per_trigger_gap", 8 if tier_key == "small" else 12)))
	var in_drought: bool = drought_s > 0 and last_pause_s >= 0 and abs_s >= last_pause_s and (abs_s - last_pause_s) >= drought_s
	if in_drought:
		min_gap = mini(min_gap, maxi(0, int(tier_cfg.get("drought_min_pause_gap_seasons", 4))))
		death_gap = mini(death_gap, 2)
	var per_trig_cfg: Dictionary = Dictionary(tier_cfg.get("per_trigger_gap", {}))
	var kept_story: Array = []
	for raw_cm in matches:
		var cm: Dictionary = raw_cm as Dictionary
		var ck_m: String = str(cm.get("trigger_key", ""))
		if ck_m in ["run_until_target_reached", "era_shift", "world_era_change"]:
			kept_story.append(cm)
			continue
		if ck_m == "watched_npc_death":
			var eff_death_global_gap: int = mini(global_min_gap, drought_global_gap) if in_drought else global_min_gap
			if (
				eff_death_global_gap > 0
				and last_pause_s >= 0
				and abs_s > last_pause_s
				and (abs_s - last_pause_s) < eff_death_global_gap
			):
				continue
			if death_gap > 0:
				var last_d: int = int(last_trig_s.get(ck_m, -99999))
				if last_d >= 0 and abs_s > last_d and (abs_s - last_d) < death_gap:
					continue
			kept_story.append(cm)
			continue
		var eff_any_gap: int = maxi(min_gap, mini(global_min_gap, drought_global_gap) if in_drought else global_min_gap)
		if (
			eff_any_gap > 0
			and last_pause_s >= 0
			and abs_s > last_pause_s
			and (abs_s - last_pause_s) < eff_any_gap
		):
			continue
		var per_trig_gap: int = 0
		if per_trig_cfg.has(ck_m):
			per_trig_gap = maxi(0, int(per_trig_cfg[ck_m]))
		elif ck_m == "great_power_shift":
			per_trig_gap = 32 if tier_key == "zero" else (56 if tier_key == "small" else 20)
		elif ck_m == "watched_npc_duel":
			per_trig_gap = 20 if tier_key == "zero" else (36 if tier_key == "small" else 14)
		elif ck_m == "watched_milestone":
			per_trig_gap = 20 if tier_key == "zero" else (22 if tier_key == "small" else 16)
		elif ck_m == "watched_npc_realm_breakthrough":
			per_trig_gap = 16 if tier_key == "zero" else (14 if tier_key == "small" else 10)
		elif ck_m == "watched_betrayal" or ck_m == "watched_npc_arc_climax":
			per_trig_gap = 12 if tier_key == "zero" else (18 if tier_key == "small" else 10)
		if in_drought:
			per_trig_gap = mini(per_trig_gap, drought_per_trig_cap)
		if per_trig_gap > 0:
			var last_t: int = int(last_trig_s.get(ck_m, -99999))
			if last_t >= 0 and abs_s > last_t and (abs_s - last_t) < per_trig_gap:
				continue
		kept_story.append(cm)
	return kept_story
