extends RefCounted
## Cohesive save/sidecar row, metadata, autosave/checkpoint ring, and ADR-0007 8-key frontend-block
## coordinator extracted from MapScreen (`ADR-0006`, `ADR-0007`, `ADR-0011`, `ADR-0017`). Pure
## RefCounted helper with no back-pointer to MapScreen.

## Canonical detached Observer playthrough_status string (`ADR-0017` Decision 1.1).
const STATUS_OBSERVER := "observer"
## Localization key for detached Observer save-row realm display (`ADR-0017` / `game-menu.md`).
const OBSERVER_VIEW_LOC_KEY := "ui.menu.observer_view"
## Safe English fallback when `ui.menu.observer_view` is absent in minimal test locales.
const OBSERVER_VIEW_FALLBACK := "Observer View"
## Canonical allowlisted running Observer speeds persisted in `save["frontend"]` (`ADR-0007`).
const OBSERVER_RUN_SPEEDS := ["1x", "4x", "10x"]
## Canonical allowlisted `observer_auto_pause.preset` values (`ADR-0007` / `observer_mode.json`).
const OBSERVER_AUTO_PAUSE_PRESETS := ["quiet", "story", "everything", "custom"]
## Canonical allowlisted `map_traveler_filter` mode values (`ADR-0007` / `ADR-0017`).
const MAP_TRAVELER_FILTERS := ["off", "watched", "arc_leads", "elites"]
## Canonical 10 allowlisted strategic map lens IDs (`ADR-0007` 2026-12-16 Addendum).
const MAP_LENSES := [
	"sect_realms",
	"live_dramas",
	"titans_relics",
	"legacy_ruins",
	"terrain",
	"development",
	"goods",
	"diplomatic_war",
	"market_auctions",
	"qi_danger",
]
## Default Observer launch strategic map lens when unset or invalid (`ADR-0007` 2026-12-16 Addendum).
const DEFAULT_OBSERVER_MAP_LENS := "sect_realms"
## Canonical 15 boolean auto-pause trigger keys with `"story"` defaults (`observer_mode.json` / `ADR-0007`).
const OBSERVER_AUTO_PAUSE_TRIGGER_DEFAULTS := {
	"watched_npc_death": true,
	"watched_npc_duel": true,
	"world_realm_ascension_hoa_than_plus": true,
	"watched_sect_war_or_treaty": true,
	"watched_sect_succession_or_rebellion": true,
	"world_catastrophe_or_cycle": true,
	"watched_betrayal": true,
	"watched_npc_arc_climax": true,
	"watched_milestone": true,
	"watched_npc_realm_breakthrough": true,
	"watched_npc_major_bond": true,
	"watched_arc_stage_advance": false,
	"world_artifact_forged_or_claimed": false,
	"world_era_change": true,
	"run_until_target_reached": true,
	"era_shift": true,
	"great_power_shift": true,
}
## Default rolling ring size for pre-intervention `divine_checkpoint_1..3` saves (`observer_mode.json`).
const DEFAULT_DIVINE_CHECKPOINT_SLOTS := 3


static func _observer_view_label(loc_service: Loc = null) -> String:
	var l: Loc = loc_service if loc_service != null else HudReadouts.default_loc()
	if l != null and l.has_key(OBSERVER_VIEW_LOC_KEY):
		return l.t(OBSERVER_VIEW_LOC_KEY)
	return OBSERVER_VIEW_FALLBACK


static func _coerce_seed_string(raw: Variant) -> String:
	if raw is String:
		return str(raw)
	if DataRegistry.is_json_int(raw):
		return str(int(raw))
	if raw is int:
		return str(raw)
	return ""


## Returns the canonical 15-sub-key default `observer_auto_pause` dictionary (13 boolean triggers +
## `"preset"` + `"spoiler_safe_duels"`), honoring `assets/data/observer_mode.json` when provided.
static func default_observer_auto_pause(observer_cfg: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"preset": "story",
		"spoiler_safe_duels": true,
	}
	for k in OBSERVER_AUTO_PAUSE_TRIGGER_DEFAULTS.keys():
		out[str(k)] = bool(OBSERVER_AUTO_PAUSE_TRIGGER_DEFAULTS[k])
	if observer_cfg.is_empty():
		return out
	var catalog: Variant = observer_cfg.get("auto_pause_catalog", null)
	if catalog is Array:
		for raw_entry in catalog as Array:
			if raw_entry is Dictionary:
				var ed: Dictionary = raw_entry as Dictionary
				var ek: String = str(ed.get("key", ""))
				if OBSERVER_AUTO_PAUSE_TRIGGER_DEFAULTS.has(ek) and ed.get("default_enabled", null) is bool:
					out[ek] = bool(ed["default_enabled"])
	var presets: Variant = observer_cfg.get("presets", null)
	if presets is Dictionary and (presets as Dictionary).get("story", null) is Dictionary:
		var story: Dictionary = (presets as Dictionary)["story"] as Dictionary
		for tk in OBSERVER_AUTO_PAUSE_TRIGGER_DEFAULTS.keys():
			if story.get(tk, null) is bool:
				out[str(tk)] = bool(story[tk])
	return out


## Resolves the save directory path, isolating automated/test runs into `<dir>_test`.
static func saves_dir(wcfg: Dictionary, is_test_run: bool) -> String:
	var dir: String = str(wcfg.get("saves", {}).get("dir", "user://saves"))
	return dir + "_test" if is_test_run else dir


## Current data version stamps used to validate save sidecars fail-closed (ADR-0011 §6.3).
static func current_world_versions(gd: GameData) -> Dictionary:
	var has_reg: bool = gd != null and gd.registry != null
	return {
		"map_version":
		(
			str(gd.file(ContinentData.DATA_FILE).get("map_version", ""))
			if (has_reg and gd.registry.has_file(ContinentData.DATA_FILE))
			else ""
		),
		"provinces_version":
		(
			int(gd.file(Provinces.FILE).get("provinces_version", 0))
			if (has_reg and gd.registry.has_file(Provinces.FILE))
			else 0
		),
		"world_data_version":
		(
			int(gd.file("world_history").get("world_data_version", 0))
			if (has_reg and gd.registry.has_file("world_history"))
			else 0
		),
	}


## Returns byte size of [param abs_path], or `-1` when missing or unreadable.
static func file_size_bytes(abs_path: String) -> int:
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		return -1
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return -1
	var sz: int = int(f.get_length())
	f.close()
	return sz


## Pure off-thread-safe save-row builder (ADR-0011 §6.3): reads only sidecars (`meta/<slot>.json`),
## applies an explicit typed allowlist, detects stale sidecars via `save_mtime` and `save_size`,
## fails closed when required version stamps are omitted or mismatched, and mirrors
## `GameSession.load_dict()`'s dedicated v2 300-level ladder refusal key.
static func build_save_rows(saves_dir_path: String, versions: Dictionary) -> Array:
	var rows: Array = []
	var store := SaveStore.new(saves_dir_path)
	var meta := SaveStore.new(saves_dir_path.path_join("meta"))
	var map_now: String = str(versions.get("map_version", ""))
	var prov_now: int = int(versions.get("provinces_version", 0))
	var wdv_now: int = int(versions.get("world_data_version", 0))
	const NO_DETAILS := "ui.map.no_details_for_this_file_an_older_save"
	for slot in store.list_slots():
		var abs_save: String = ProjectSettings.globalize_path(saves_dir_path.path_join(slot + ".json"))
		if not FileAccess.file_exists(abs_save):
			abs_save = store.describe_path(slot)
		var actual_mtime: int = int(FileAccess.get_modified_time(abs_save)) if FileAccess.file_exists(abs_save) else 0
		var actual_size: int = file_size_bytes(abs_save)
		var row := {
			"slot": slot,
			"name": slot,
			"date": "",
			"realm": "",
			"time": "",
			"ok": true,
			"reason": "",
			"reason_key": "",
			"reason_params": {},
			"unix": actual_mtime,
			"playthrough_mode": "",
			"playthrough_status": "",
			"seed": "",
			"sandbox_mode": false,
			"divine_checkpoint": is_divine_checkpoint_slot(slot),
		}
		var m: Variant = meta.read(slot)
		if not (m is Dictionary):
			row["reason_key"] = NO_DETAILS
			rows.append(row)
			continue
		var md: Dictionary = m as Dictionary
		if md.has("save_mtime") or md.has("save_size"):
			var sm_v: Variant = md.get("save_mtime", null)
			var ss_v: Variant = md.get("save_size", null)
			if not (
				DataRegistry.is_json_int(sm_v)
				and DataRegistry.is_json_int(ss_v)
				and int(sm_v) == actual_mtime
				and actual_size >= 0
				and int(ss_v) == actual_size
			):
				row["reason_key"] = NO_DETAILS
				rows.append(row)
				continue
		if md.get("name") is String and str(md["name"]).strip_edges() != "":
			row["name"] = str(md["name"])
		for sk in ["date", "realm", "time"]:
			if md.get(sk) is String:
				row[sk] = str(md[sk])
		if DataRegistry.is_json_int(md.get("year", null)) and DataRegistry.is_json_int(md.get("season", null)):
			row["year"] = int(md["year"])
			row["season"] = int(md["season"])
		if DataRegistry.is_json_int(md.get("realm_index", null)) and DataRegistry.is_json_int(md.get("stage", null)):
			row["realm_index"] = int(md["realm_index"])
			row["stage"] = int(md["stage"])
		if DataRegistry.is_json_int(md.get("unix", null)):
			row["unix"] = int(md["unix"])
		var pm: Variant = md.get("playthrough_mode", null)
		if pm is String and str(pm) in [KarmicRules.MODE_ONE_LIFE, KarmicRules.MODE_CONTINUE]:
			row["playthrough_mode"] = str(pm)
		var ps: Variant = md.get("playthrough_status", null)
		if (
			ps is String
			and str(ps)
			in [KarmicRules.STATUS_ACTIVE, KarmicRules.STATUS_SUCCESSION, KarmicRules.STATUS_ENDED, STATUS_OBSERVER]
		):
			row["playthrough_status"] = str(ps)
		var seed_v: Variant = md.get("seed", null)
		var seed_str: String = _coerce_seed_string(seed_v)
		if seed_str != "":
			row["seed"] = seed_str
		if md.get("sandbox_mode", null) is bool:
			row["sandbox_mode"] = bool(md["sandbox_mode"])
		if md.get("divine_checkpoint", null) is bool:
			row["divine_checkpoint"] = bool(md["divine_checkpoint"]) or is_divine_checkpoint_slot(slot)
		var ver_v: Variant = md.get("version", null)
		var bad_key: String = ""
		if not DataRegistry.is_json_int(ver_v):
			bad_key = "ui.map.made_by_another_version_of_the_game_it_canno"
		elif int(ver_v) == 2:
			bad_key = "ui.map.this_save_uses_the_old_300_level_ladder_and"
		elif not GameSession.SAVE_VERSIONS_READ.has(int(ver_v)):
			bad_key = "ui.map.made_by_another_version_of_the_game_it_canno"
		elif (
			map_now != "" and (not (md.get("map_version", null) is String) or str(md.get("map_version", "")) != map_now)
		):
			bad_key = "ui.map.made_on_another_map_version_it_cannot_be_loa"
		elif (
			prov_now > 0
			and (
				not DataRegistry.is_json_int(md.get("provinces_version", null))
				or int(md.get("provinces_version", 0)) != prov_now
			)
		):
			bad_key = "ui.map.made_on_another_provinces_version_it_cannot"
		elif (
			wdv_now > 0
			and (
				not DataRegistry.is_json_int(md.get("world_data_version", null))
				or int(md.get("world_data_version", 0)) != wdv_now
			)
		):
			bad_key = "ui.map.made_on_another_world_data_version_it_cannot"
		if bad_key != "":
			row["ok"] = false
			row["reason_key"] = bad_key
		rows.append(row)
	rows.sort_custom(func(a, b): return int(a.get("unix", 0)) > int(b.get("unix", 0)))
	return rows


## Main-thread post-pass resolving pure l10n keys returned by [method build_save_rows] via injected [Loc].
static func localize_save_rows(rows: Array, loc_service: Loc) -> Array:
	var out: Array = []
	for item in rows:
		if item is Dictionary:
			var row: Dictionary = (item as Dictionary).duplicate(true)
			if loc_service != null:
				var rk: String = str(row.get("reason_key", "")).strip_edges()
				if rk != "":
					row["reason"] = loc_service.t(rk, Dictionary(row.get("reason_params", {})))
			out.append(row)
		else:
			out.append(item)
	return out


## Deletes save [param slot] via `SaveStore.delete()` and removes its paired `meta/<slot>.json`
## sidecar (ADR-0011 §6.2, AC-SL-29).
static func delete_save_slot(saves_dir_path: String, slot: String) -> int:
	var err: int = SaveStore.new(saves_dir_path).delete(slot)
	var meta_dir: String = saves_dir_path.path_join("meta")
	SaveStore.new(meta_dir).delete(slot)
	var abs_raw_meta: String = ProjectSettings.globalize_path(meta_dir.path_join(slot + ".json"))
	if FileAccess.file_exists(abs_raw_meta):
		DirAccess.remove_absolute(abs_raw_meta)
	return err


## Validates all ADR-0007 `"frontend"` keys independently with per-field typed guards (4 mortal
## keys + canonical Observer/Map keys, including the 17-sub-key `observer_auto_pause` allowlist
## with `era_shift` & `great_power_shift` and the 10-lens `observer_map_lens` defaulting to
## `"sect_realms"`) so missing or malformed payloads never crash on the main thread or deadlock `GameMenu`.
static func parse_frontend_block(block: Variant, observer_cfg: Dictionary = {}) -> Dictionary:
	var default_ap: Dictionary = default_observer_auto_pause(observer_cfg)
	var out := {
		"has_pins": false,
		"outliner_pins": [],
		"focus_baselines": {},
		"once_per_bottleneck": false,
		"once_per_lifespan": false,
		"observer_last_run_speed": "1x",
		"observer_auto_pause": default_ap,
		"observer_drawer_open": false,
		"map_traveler_filter": {"mortal": "off", "observer": "watched"},
		"observer_map_lens": DEFAULT_OBSERVER_MAP_LENS,
	}
	if not (block is Dictionary):
		return out
	var d: Dictionary = block as Dictionary
	if d.has("outliner_pins") and d.get("outliner_pins") is Array:
		out["has_pins"] = true
		out["outliner_pins"] = (d.get("outliner_pins") as Array).duplicate(true)
	var raw_fb: Variant = d.get("focus_baselines", null)
	if raw_fb is Dictionary:
		var clean_fb: Dictionary = {}
		for k in raw_fb as Dictionary:
			var v: Variant = (raw_fb as Dictionary)[k]
			if k is String and (v is String or v is Dictionary or v is int or v is float or v is bool):
				clean_fb[str(k)] = (v as Dictionary).duplicate(true) if v is Dictionary else v
		out["focus_baselines"] = clean_fb
	for bk in ["once_per_bottleneck", "once_per_lifespan"]:
		if d.get(bk, null) is bool:
			out[bk] = bool(d[bk])
	var raw_speed: Variant = d.get("observer_last_run_speed", null)
	if raw_speed is String and str(raw_speed) in OBSERVER_RUN_SPEEDS:
		out["observer_last_run_speed"] = str(raw_speed)
	var raw_ap: Variant = d.get("observer_auto_pause", null)
	if raw_ap is Dictionary:
		var ap_in: Dictionary = raw_ap as Dictionary
		var clean_ap: Dictionary = default_ap.duplicate(true)
		var raw_preset: Variant = ap_in.get("preset", null)
		if raw_preset is String and str(raw_preset) in OBSERVER_AUTO_PAUSE_PRESETS:
			clean_ap["preset"] = str(raw_preset)
		if str(clean_ap["preset"]) == "quiet":
			clean_ap["great_power_shift"] = false
			clean_ap["watched_betrayal"] = false
			clean_ap["watched_milestone"] = false
		if ap_in.get("spoiler_safe_duels", null) is bool:
			clean_ap["spoiler_safe_duels"] = bool(ap_in["spoiler_safe_duels"])
		for tk in OBSERVER_AUTO_PAUSE_TRIGGER_DEFAULTS.keys():
			if ap_in.get(tk, null) is bool:
				clean_ap[str(tk)] = bool(ap_in[tk])
		out["observer_auto_pause"] = clean_ap
	if d.get("observer_drawer_open", null) is bool:
		out["observer_drawer_open"] = bool(d["observer_drawer_open"])
	var raw_tf: Variant = d.get("map_traveler_filter", null)
	if raw_tf is Dictionary:
		var tf_in: Dictionary = raw_tf as Dictionary
		var clean_tf: Dictionary = {"mortal": "off", "observer": "watched"}
		var m_val: Variant = tf_in.get("mortal", null)
		if m_val is String and str(m_val) in MAP_TRAVELER_FILTERS:
			clean_tf["mortal"] = str(m_val)
		var o_val: Variant = tf_in.get("observer", null)
		if o_val is String and str(o_val) in MAP_TRAVELER_FILTERS:
			clean_tf["observer"] = str(o_val)
		out["map_traveler_filter"] = clean_tf
	var raw_lens: Variant = d.get("observer_map_lens", d.get("map_lens", null))
	if raw_lens is String and str(raw_lens) in MAP_LENSES:
		out["observer_map_lens"] = str(raw_lens)
	return out


## Builds a clean, deep-copied ADR-0007 `"frontend"` snapshot on the main thread before
## dispatching an off-thread save job (`ADR-0007` 2026-12-14 & 2026-12-16 amendments).
static func build_frontend_snapshot(
	outliner_pins: Array,
	focus_baselines: Dictionary,
	once_per_bottleneck: bool,
	once_per_lifespan: bool,
	observer_prefs: Dictionary = {},
	observer_cfg: Dictionary = {}
) -> Dictionary:
	var raw := {
		"outliner_pins": outliner_pins,
		"focus_baselines": focus_baselines,
		"once_per_bottleneck": once_per_bottleneck,
		"once_per_lifespan": once_per_lifespan,
		"observer_last_run_speed": observer_prefs.get("observer_last_run_speed", "1x"),
		"observer_auto_pause": observer_prefs.get("observer_auto_pause", {}),
		"observer_drawer_open": observer_prefs.get("observer_drawer_open", false),
		"map_traveler_filter": observer_prefs.get("map_traveler_filter", {}),
		"observer_map_lens": observer_prefs.get("observer_map_lens", observer_prefs.get("map_lens", DEFAULT_OBSERVER_MAP_LENS)),
	}
	var parsed: Dictionary = parse_frontend_block(raw, observer_cfg)
	parsed.erase("has_pins")
	return parsed


## Clears only the 3 life-scoped mortal `"frontend"` keys on Continue-mode succession while
## preserving `outliner_pins` and all 4 canonical Observer/Map keys (`ADR-0007` 2026-12-14).
static func clear_frontend_life_block(block: Variant, observer_cfg: Dictionary = {}) -> Dictionary:
	var clean: Dictionary = parse_frontend_block(block, observer_cfg)
	clean.erase("has_pins")
	clean["focus_baselines"] = {}
	clean["once_per_bottleneck"] = false
	clean["once_per_lifespan"] = false
	return clean


static func _next_ring_slot(saves_dir_path: String, prefix: String, ring_size: int, last_index: int) -> Dictionary:
	var k: int = maxi(1, ring_size)
	if last_index >= 1 and last_index <= k:
		var next_idx: int = (last_index % k) + 1
		return {"index": next_idx, "slot": "%s%d" % [prefix, next_idx]}
	var meta_store := SaveStore.new(saves_dir_path.path_join("meta"))
	var oldest_idx: int = 1
	var oldest_ts: int = 9223372036854775807
	for idx in range(1, k + 1):
		var candidate: String = "%s%d" % [prefix, idx]
		var abs_path: String = ProjectSettings.globalize_path(saves_dir_path.path_join(candidate + ".json"))
		if not FileAccess.file_exists(abs_path):
			return {"index": idx, "slot": candidate}
		var ts: int = int(FileAccess.get_modified_time(abs_path))
		var m: Variant = meta_store.read(candidate)
		if m is Dictionary and DataRegistry.is_json_int((m as Dictionary).get("unix", null)):
			ts = int((m as Dictionary)["unix"])
		if ts < oldest_ts:
			oldest_ts = ts
			oldest_idx = idx
	return {"index": oldest_idx, "slot": "%s%d" % [prefix, oldest_idx]}


## Picks the next rotating autosave slot in `autosave_1..autosave_<ring_size>`, recycling the oldest
## autosave slot once full and NEVER targeting player-named manual slots (ADR-0011 §6.1, AC-SL-29).
static func next_autosave_slot(saves_dir_path: String, ring_size: int, last_index: int = 0) -> Dictionary:
	return _next_ring_slot(saves_dir_path, "autosave_", ring_size, last_index)


## Returns a portable `user://...` (or `res://...`) virtual save path for [param slot] under
## [param saves_dir_path], NEVER leaking an OS absolute path or username into persisted metadata.
static func virtual_save_path(saves_dir_path: String, slot: String) -> String:
	var clean_slot: String = SaveStore.normalize_slot(slot)
	var clean_dir: String = saves_dir_path.strip_edges()
	if (
		clean_dir == ""
		or (not clean_dir.begins_with("user://") and not clean_dir.begins_with("res://"))
		or clean_dir.contains("..")
	):
		clean_dir = "user://saves"
	return clean_dir.path_join(clean_slot + ".json")


## Picks the next rotating pre-intervention God-Mode checkpoint slot in
## `divine_checkpoint_<scope>_1 -> 2 -> 3 -> 1` (or legacy `divine_checkpoint_1..3` when
## [param world_scope] is empty) based on [param observer_state]'s `divine_checkpoints` ring
## (`ADR-0017` §6.2). Respects the wall-time throttle [param min_interval_sec] (default `120` s)
## unless [param force_first] is true or no checkpoint exists yet; returns `""` when throttled.
static func next_divine_checkpoint_slot(
	observer_state: Dictionary,
	now_unix: int = -1,
	min_interval_sec: int = 120,
	force_first: bool = false,
	world_scope: String = ""
) -> String:
	var clean_scope: String = TextNorm.safe_slot_stem(world_scope.strip_edges(), 28) if world_scope.strip_edges() != "" else ""
	var prefix: String = ("divine_checkpoint_%s_" % clean_scope) if clean_scope != "" else "divine_checkpoint_"
	var raw_cps: Variant = observer_state.get("divine_checkpoints", [])
	var cps: Array[Dictionary] = []
	if raw_cps is Array:
		for raw_entry in raw_cps as Array:
			if raw_entry is Dictionary:
				cps.append(raw_entry as Dictionary)
	if cps.is_empty():
		return "%s1" % prefix
	var latest: Dictionary = cps[cps.size() - 1]
	var latest_unix: int = int(latest.get("unix", 0))
	for entry in cps:
		var eu: int = int(entry.get("unix", 0))
		if eu >= latest_unix:
			latest_unix = eu
			latest = entry
	var ts_now: int = now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var interval: int = maxi(0, min_interval_sec)
	if not force_first and interval > 0 and latest_unix > 0 and (ts_now - latest_unix) < interval:
		return ""
	var latest_slot: String = str(latest.get("slot", "")).strip_edges().to_lower()
	var lower_prefix: String = prefix.to_lower()
	if latest_slot.begins_with(lower_prefix):
		var suffix: String = latest_slot.substr(lower_prefix.length())
		if suffix.is_valid_int():
			var idx: int = int(suffix)
			if idx >= 1 and idx <= DEFAULT_DIVINE_CHECKPOINT_SLOTS:
				var next_idx: int = (idx % DEFAULT_DIVINE_CHECKPOINT_SLOTS) + 1
				return "%s%d" % [prefix, next_idx]
	return "%s1" % prefix


## Returns the canonical 1-click quick-branch save slot name (`"sandbox_branch_Y<year>S<season>"`).
static func quick_branch_save_slot(year: int, season: int) -> String:
	return "sandbox_branch_Y%dS%d" % [year, maxi(0, season)]


## True when [param slot] is a rolling autosave slot (`autosave_1..K` or legacy `autosave`).
static func is_autosave_slot(slot: String) -> bool:
	var s: String = slot.strip_edges().to_lower()
	return s == "autosave" or s.begins_with("autosave_")


## True when [param slot] is a rolling pre-intervention God-Mode checkpoint (`divine_checkpoint_1..3`).
static func is_divine_checkpoint_slot(slot: String) -> bool:
	return slot.strip_edges().to_lower().begins_with("divine_checkpoint_")


## Builds a safe, disambiguated quick-branch save slot stem (`sandbox_branch_<year>_<season>`)
## without overwriting existing manual slots (`ADR-0017` / Master Plan §1).
static func quick_branch_slot_name(
	year: int, season: int, existing_slots: PackedStringArray = PackedStringArray()
) -> String:
	var raw: String = "sandbox_branch_%d_%d" % [year, maxi(0, season)]
	if existing_slots.is_empty():
		return TextNorm.safe_slot_stem(raw, TextNorm.DEFAULT_SLOT_MAX_BYTES)
	return disambiguate_slot(raw, existing_slots, TextNorm.DEFAULT_SLOT_MAX_BYTES)


## Formats the localized default save name for detached Observer saves (`player == null`) without
## dereferencing a player character (`design/ux/game-menu.md` Save page).
static func default_observer_save_name(year: int, season: int, loc_service: Loc = null) -> String:
	var l: Loc = loc_service if loc_service != null else HudReadouts.default_loc()
	var date_s: String = (
		l.fmt.format_date(year, season, false) if (l != null and l.fmt != null) else ("Year %d" % year)
	)
	if l != null and l.has_key("ui.menu.observer_default_save_name"):
		return l.t("ui.menu.observer_default_save_name", {"date": date_s})
	return "Observer, %s" % date_s


static func _trim_utf8_bytes(s: String, max_bytes: int) -> String:
	if max_bytes <= 0 or s.is_empty():
		return ""
	if s.to_utf8_buffer().size() <= max_bytes:
		return s
	var out_len: int = 0
	var used_bytes: int = 0
	for i in s.length():
		var ch_bytes: int = s.substr(i, 1).to_utf8_buffer().size()
		if used_bytes + ch_bytes > max_bytes:
			break
		used_bytes += ch_bytes
		out_len = i + 1
	return s.substr(0, out_len)


## Auto-disambiguates [param raw_name] against [param existing_slots] case-insensitively using
## `_2`, `_3`, ... while trimming the base stem by UTF-8 byte length so the final slot stays <= `max_bytes`
## UTF-8 bytes and satisfies `TextNorm.safe_slot_stem()` (ADR-0011 §6.4 Quit & Save contract).
static func disambiguate_slot(
	raw_name: String, existing_slots: PackedStringArray, max_bytes: int = TextNorm.DEFAULT_SLOT_MAX_BYTES
) -> String:
	var cap: int = maxi(TextNorm.MIN_SLOT_MAX_BYTES, max_bytes)
	var base: String = TextNorm.safe_slot_stem(raw_name, cap)
	var taken: Dictionary = {}
	for s in existing_slots:
		taken[str(s).to_lower()] = true
	if not taken.has(base.to_lower()):
		return base
	var n: int = 2
	while true:
		var suffix: String = "_%d" % n
		var max_base_bytes: int = maxi(1, cap - suffix.to_utf8_buffer().size())
		var trimmed: String = _trim_utf8_bytes(base, max_base_bytes).rstrip("_")
		if trimmed.is_empty():
			trimmed = _trim_utf8_bytes(TextNorm.DEFAULT_SLOT_STEM, max_base_bytes).rstrip("_")
			if trimmed.is_empty():
				trimmed = "s"
		var candidate: String = TextNorm.safe_slot_stem(trimmed + suffix, cap)
		if not taken.has(candidate.to_lower()):
			return candidate
		n += 1
	return base


## Captures the pre-job main-thread request dictionary (19-field W8 sidecar display metadata,
## versions, and 8-key ADR-0007 `"frontend"` block) before dispatching an off-thread save worker.
static func build_save_request(
	session: GameSession,
	saves_dir_path: String,
	slot: String,
	display_name: String,
	is_autosave: bool,
	frontend_block: Dictionary,
	versions: Dictionary,
	loc_service: Loc = null
) -> Dictionary:
	var clock: Dictionary = GameQuery.clock(session)
	var pt_meta: Dictionary = GameQuery.playthrough_meta(session)
	var snap: Dictionary = StateSnapshot.take(session)
	var s_obj: Object = session
	var pt_status: String = str(pt_meta.get("playthrough_status", KarmicRules.STATUS_ACTIVE))
	var is_obs: bool = pt_status == STATUS_OBSERVER
	if not is_obs and s_obj != null and s_obj.has_method(&"is_observer_mode") and bool(s_obj.call(&"is_observer_mode")):
		is_obs = true
		pt_status = STATUS_OBSERVER
	var sandbox_mode: bool = bool(pt_meta.get("sandbox_mode", false))
	if not sandbox_mode and s_obj != null and s_obj.has_method(&"is_sandbox_mode"):
		sandbox_mode = bool(s_obj.call(&"is_sandbox_mode"))
	var realm_label: String = (
		_observer_view_label(loc_service)
		if is_obs
		else str(GameQuery.player(session).get("realm_label", ""))
	)
	var realm_idx: int = -1 if is_obs else int(snap.get("realm_index", 0))
	var stage_val: int = -1 if is_obs else int(snap.get("stage", 0))
	var year_val: int = int(clock.get("year", snap.get("year", 0)))
	var season_val: int = int(clock.get("season", snap.get("season", 0)))
	var clean_display_name: String = display_name
	if clean_display_name.strip_edges() == "":
		clean_display_name = default_observer_save_name(year_val, season_val, loc_service) if is_obs else slot
	var date_label: String = str(clock.get("label", ""))
	if date_label.strip_edges() == "" and loc_service != null and loc_service.fmt != null:
		date_label = loc_service.fmt.format_date(year_val, season_val, false)
	var seed_str: String = _coerce_seed_string(GameQuery.world_seed(session))
	return {
		"saves_dir": saves_dir_path,
		"slot": slot,
		"name": clean_display_name,
		"autosave": is_autosave,
		"frontend": frontend_block,
		"versions": versions,
		"sidecar_meta":
		{
			"name": clean_display_name,
			"date": date_label,
			"realm": realm_label,
			"year": year_val,
			"season": season_val,
			"realm_index": realm_idx,
			"stage": stage_val,
			"playthrough_mode": str(pt_meta.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)),
			"playthrough_status": pt_status,
			"seed": seed_str,
			"sandbox_mode": sandbox_mode,
		},
	}


## Worker-thread save routine: serializes `session.to_dict(false)`, attaches the pre-captured
## 8-key `"frontend"` snapshot, writes `<slot>.json` and the 19-field `meta/<slot>.json` sidecar,
## and rebuilds save rows.
static func execute_save_job(session: GameSession, req: Dictionary) -> Dictionary:
	var saves_dir_path: String = str(req.get("saves_dir", "user://saves"))
	var actual_slot: String = SaveStore.normalize_slot(str(req.get("slot", "save")))
	var display_name: String = str(req.get("name", actual_slot))
	var versions: Dictionary = Dictionary(req.get("versions", {}))
	var out: Dictionary = session.to_dict(false)
	if not out.has("db"):
		return {
			"ok": false,
			"err": ERR_INVALID_DATA,
			"meta_err": OK,
			"slot": actual_slot,
			"name": display_name,
			"autosave": bool(req.get("autosave", false)),
			"rows": build_save_rows(saves_dir_path, versions)
		}
	var is_divine_cp_req: bool = bool(req.get("divine_checkpoint", false))
	var cp_state_hash: String = GameSession.compute_dict_state_hash(out) if is_divine_cp_req else ""
	var sm_pre: Dictionary = Dictionary(req.get("sidecar_meta", {}))
	var is_sandbox_save: bool = bool(sm_pre.get("sandbox_mode", false))
	var frontend_snap: Variant = req.get("frontend", null)
	if frontend_snap is Dictionary:
		var merged_fe: Dictionary = (frontend_snap as Dictionary).duplicate(true)
		var parsed_fe: Dictionary = parse_frontend_block(frontend_snap)
		merged_fe["observer_last_run_speed"] = parsed_fe["observer_last_run_speed"]
		merged_fe["observer_auto_pause"] = parsed_fe["observer_auto_pause"]
		merged_fe["observer_drawer_open"] = bool(parsed_fe["observer_drawer_open"]) and is_sandbox_save
		merged_fe["map_traveler_filter"] = parsed_fe["map_traveler_filter"]
		merged_fe["observer_map_lens"] = parsed_fe["observer_map_lens"]
		out["frontend"] = merged_fe
	var store := SaveStore.new(saves_dir_path)
	var err: int = store.write(actual_slot, out)
	var meta_err: int = OK
	if err == OK:
		var abs_save: String = store.describe_path(actual_slot)
		var sm: Dictionary = Dictionary(req.get("sidecar_meta", {}))
		var pt_status: String = str(sm.get("playthrough_status", KarmicRules.STATUS_ACTIVE))
		var is_obs: bool = pt_status == STATUS_OBSERVER
		var realm_label: String = str(sm.get("realm", ""))
		if is_obs and realm_label.strip_edges() == "":
			realm_label = _observer_view_label(null)
		var seed_str: String = _coerce_seed_string(out.get("seed", sm.get("seed", "")))
		var sidecar := {
			"name": display_name,
			"date": str(sm.get("date", "")),
			"realm": realm_label,
			"year": int(sm.get("year", 0)),
			"season": int(sm.get("season", 0)),
			"realm_index": -1 if is_obs else int(sm.get("realm_index", 0)),
			"stage": -1 if is_obs else int(sm.get("stage", 0)),
			"time": Time.get_datetime_string_from_system(false, true),
			"unix": int(Time.get_unix_time_from_system()),
			"playthrough_mode": str(sm.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)),
			"playthrough_status": pt_status,
			"version": int(out.get("version", 0)),
			"map_version": str(versions.get("map_version", "")),
			"provinces_version": int(versions.get("provinces_version", 0)),
			"world_data_version": int(versions.get("world_data_version", 0)),
			"save_mtime": int(FileAccess.get_modified_time(abs_save)) if FileAccess.file_exists(abs_save) else 0,
			"save_size": file_size_bytes(abs_save),
			"seed": seed_str,
			"sandbox_mode": bool(sm.get("sandbox_mode", false)),
		}
		meta_err = SaveStore.new(saves_dir_path.path_join("meta")).write(actual_slot, sidecar)
	return {
		"ok": err == OK,
		"err": err,
		"meta_err": meta_err,
		"slot": actual_slot,
		"path": virtual_save_path(saves_dir_path, actual_slot),
		"state_hash": cp_state_hash,
		"name": display_name,
		"autosave": bool(req.get("autosave", false)),
		"rows": build_save_rows(saves_dir_path, versions)
	}
