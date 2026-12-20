extends SceneTree
## Reusable parameterized screen capture tool for Ten Thousand Daos.
##
## Consolidates the patterns of `tools/qa/capture_*.gd` into one CLI-driven script so
## agents and engineers can capture any screen, window, map lens, full-screen view,
## Observer / God Mode overlay, or custom `.tscn` scene in a single windowed Godot launch,
## while emitting a structured JSONL run log (`tools/qa/run_log.gd`, `ttd.run_log.v1`).
##
## Usage (live screenshots require a Vulkan window — never `--headless`):
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . \
##     -s res://tools/qa/capture_screen.gd -- \
##     --targets=map,character,sect,dao_do,economy,rankings,news,legends,places \
##     --out=production/qa/evidence/smoke --res=1920x1080 --locale=en --seed=7 \
##     --log=reports/runs/capture-smoke.jsonl
##
## Headless-safe inspection & dry-run validation (for CI / agents):
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . \
##     -s res://tools/qa/capture_screen.gd -- --list-targets
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . \
##     -s res://tools/qa/capture_screen.gd -- --dry-run --targets=map,character,sect --res=1280x720

const QaRunLog := preload("res://tools/qa/run_log.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")

const DEFAULT_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const DEFAULT_RES := "1920x1080"
const DEFAULT_LOCALE := "en"
const DEFAULT_SEED := 7
const DEFAULT_WAIT_FRAMES := 8
const DEFAULT_FIGHT_AT_MS := 6000.0
const TMP_JOURNAL_FILE := "user://qa_capture_screen_journal_tmp.json"

## Canonical built-in target registry: key -> description.
const TARGET_CATALOG := {
	"map": "Main map screen HUD (supports map:<lens>, e.g. map:economy_trade, map:goods, map:development)",
	"places": "Places panel overlay on the map screen",
	"character": "Character sheet window (supports character:<section>, e.g. character:combat, character:formation)",
	"inventory": "Inventory window (mortal mode)",
	"sect": "Sect window (player's sect or first active Great Sect)",
	"dao_do": "Dao Do full-screen skill tree (mortal mode)",
	"economy": "Economy window (Continental markets, spreads, auctions)",
	"rankings": "Power Rankings window (pass --ratings-on for live standings)",
	"news": "Chronicle / News window",
	"legends": "World Legends window (supports legends:eras|wars|dynasties|artifacts; alias: world_legends)",
	"quests": "Quests & Journal window (mortal mode)",
	"relationships": "Relationships & Ties window (mortal mode)",
	"beasts": "Spirit Beasts & Insect Swarms window (mortal mode)",
	"market": "Local Market window",
	"provinces": "Province detail window (supports provinces:<id>; alias: province)",
	"codex": "Codex & Achievements window",
	"wiki": "In-game Encyclopedia / Wiki window",
	"abode": "Cave Abode full-screen view (supports abode:alchemy; mortal mode)",
	"refining": "Artifact Refining full-screen view (mortal mode)",
	"talismans": "Talisman Crafting full-screen view (mortal mode)",
	"tribulation": "Thien Kiep Tribulation full-screen view (uses confirm fixture if not ready)",
	"succession": "Succession full-screen view (uses succession fixture if alive)",
	"observer": "Observer Mode map + Clock Bar + Spotlight Strip (auto-enables --observer)",
	"watchlist": "Observer Mode Watchlist popover (auto-enables --observer)",
	"god_mode": "God Mode (Thien Dao) drawer (supports god_mode:sculpt|weave|world|incarnate|ripples; auto-enables --observer)",
	"combat": "Live practice fight FightScreen (seeked to --fight-at-ms; mortal mode)",
	"menu": "Game Menu overlay (supports menu:menu|settings|new_game|save|load)",
	"settings": "Game Settings overlay (alias for menu:settings)",
	"scene": "Root capture of a custom --scene=<res://...> PackedScene",
}

const TARGET_ALIASES := {
	"world_legends": "legends",
	"province": "provinces",
	"fights": "combat",
	"fight": "combat",
	"god": "god_mode",
}

const OBSERVER_ONLY_TARGETS: Array[String] = ["observer", "watchlist", "god_mode"]
const MORTAL_ONLY_TARGETS: Array[String] = [
	"inventory",
	"dao_do",
	"quests",
	"relationships",
	"beasts",
	"abode",
	"refining",
	"talismans",
	"combat",
]
## Targets that imply mortal player context when `--observer` is not explicitly passed.
const MORTAL_CONTEXT_TARGETS: Array[String] = [
	"character",
	"sect",
	"inventory",
	"dao_do",
	"quests",
	"relationships",
	"beasts",
	"abode",
	"refining",
	"talismans",
	"combat",
]

const LENS_ALIASES := {
	"": "",
	"terrain": "",
	"default": "",
	"development": "development",
	"dev": "development",
	"goods": "goods",
	"diplomatic_war": "diplomatic_war",
	"war": "diplomatic_war",
	"market_auctions": "market_auctions",
	"auctions": "market_auctions",
	"qi_danger": "qi_danger",
	"qi": "qi_danger",
	"economy_trade": "economy_trade",
	"economy": "economy_trade",
	"world_happenings": "world_happenings",
	"dramas": "world_happenings",
	"sect_influence": "sect_influence",
	"sects": "sect_influence",
	"realm_power": "realm_power",
	"power": "realm_power",
}

const GOD_TAB_MAP := {
	"": _GodModeDrawer.TAB_SCULPT,
	"sculpt": _GodModeDrawer.TAB_SCULPT,
	"weave": _GodModeDrawer.TAB_WEAVE,
	"world": _GodModeDrawer.TAB_WORLD,
	"incarnate": _GodModeDrawer.TAB_INCARNATE,
	"ripples": _GodModeDrawer.TAB_RIPPLES,
}


func _initialize() -> void:
	_run.call_deferred()


func _collect_user_args() -> PackedStringArray:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if not user_args.is_empty():
		return user_args
	var out := PackedStringArray()
	for a in OS.get_cmdline_args():
		if a.begins_with("--"):
			out.append(a)
	return out


func _parse_config(raw_args: PackedStringArray) -> Dictionary:
	var cfg: Dictionary = {
		"scene": DEFAULT_SCENE_PATH,
		"targets_raw": "",
		"targets": [],
		"out": "",
		"res_raw": DEFAULT_RES,
		"res": Vector2i(1920, 1080),
		"locale": DEFAULT_LOCALE,
		"seed": DEFAULT_SEED,
		"wait_frames": DEFAULT_WAIT_FRAMES,
		"lens": "",
		"observer": false,
		"ratings_on": false,
		"fresh_world": false,
		"reduced_motion": false,
		"animate": false,
		"fight_at_ms": DEFAULT_FIGHT_AT_MS,
		"extra_args": PackedStringArray(),
		"log_path": "",
		"list_targets": false,
		"dry_run": false,
		"help": false,
		"errors": [],
	}

	var i: int = 0
	while i < raw_args.size():
		var tok: String = raw_args[i]
		var eq: int = tok.find("=")
		var key: String = tok.substr(0, eq) if eq > 0 else tok
		var has_eq: bool = eq > 0
		var val: String = tok.substr(eq + 1) if has_eq else ""

		# Support space-separated `--flag value` for value-taking options.
		# `--extra-args` explicitly consumes its next token even when that value starts with `--`.
		var needs_val: bool = key in [
			"--scene",
			"--targets",
			"--out",
			"--res",
			"--locale",
			"--seed",
			"--wait-frames",
			"--lens",
			"--fight-at-ms",
			"--extra-args",
			"--log",
		]
		if key == "--extra-args" and not has_eq:
			if i + 1 < raw_args.size():
				i += 1
				val = raw_args[i]
			else:
				(cfg["errors"] as Array).append("--extra-args requires a value")
		elif needs_val and not has_eq and i + 1 < raw_args.size() and not raw_args[i + 1].begins_with("--"):
			i += 1
			val = raw_args[i]

		match key:
			"--help", "-h":
				cfg["help"] = true
			"--list-targets":
				cfg["list_targets"] = true
			"--dry-run":
				cfg["dry_run"] = true
			"--scene":
				cfg["scene"] = val.strip_edges()
			"--targets":
				cfg["targets_raw"] = val.strip_edges()
			"--out":
				cfg["out"] = val.strip_edges()
			"--res":
				cfg["res_raw"] = val.strip_edges()
			"--locale":
				cfg["locale"] = _normalize_locale(val)
			"--seed":
				if val.is_valid_int():
					cfg["seed"] = int(val)
				else:
					(cfg["errors"] as Array).append("invalid --seed value: '%s' (expected integer)" % val)
			"--wait-frames":
				if val.is_valid_int() and int(val) >= 0:
					cfg["wait_frames"] = int(val)
				else:
					(cfg["errors"] as Array).append("invalid --wait-frames value: '%s' (expected integer >= 0)" % val)
			"--lens":
				var norm_lens: String = val.strip_edges().to_lower()
				if LENS_ALIASES.has(norm_lens):
					cfg["lens"] = str(LENS_ALIASES[norm_lens])
				else:
					(cfg["errors"] as Array).append("unknown --lens value: '%s'" % val)
			"--observer":
				cfg["observer"] = _parse_bool_flag(val, true)
			"--ratings-on":
				cfg["ratings_on"] = _parse_bool_flag(val, true)
			"--ratings-off":
				cfg["ratings_on"] = false
			"--fresh-world":
				cfg["fresh_world"] = _parse_bool_flag(val, true)
			"--reduced-motion":
				cfg["reduced_motion"] = _parse_bool_flag(val, true)
			"--animate":
				cfg["animate"] = _parse_bool_flag(val, true)
			"--fight-at-ms":
				if val.is_valid_float() and float(val) >= 0.0:
					cfg["fight_at_ms"] = float(val)
				else:
					(cfg["errors"] as Array).append("invalid --fight-at-ms value: '%s'" % val)
			"--extra-args":
				var extra_arr: PackedStringArray = cfg["extra_args"] as PackedStringArray
				for part in _split_extra_args(val):
					extra_arr.append(part)
				cfg["extra_args"] = extra_arr
			"--log":
				cfg["log_path"] = val.strip_edges()
			_:
				# Forward standard game flags (e.g. --cb, --dev-locales, --ui-scale=100) into MapScreen._args.
				if tok.begins_with("--"):
					var extra_arr2: PackedStringArray = cfg["extra_args"] as PackedStringArray
					extra_arr2.append(tok)
					cfg["extra_args"] = extra_arr2
		i += 1

	# Resolution parsing (`1920x1080`, `1280x720`, or shorthand `1080` / `720`).
	var res_parsed: Vector2i = _parse_resolution(str(cfg["res_raw"]))
	if res_parsed.x <= 0 or res_parsed.y <= 0:
		(cfg["errors"] as Array).append("invalid --res value: '%s' (expected WxH, e.g. 1920x1080)" % str(cfg["res_raw"]))
	else:
		cfg["res"] = res_parsed

	# Default output directory.
	if str(cfg["out"]) == "":
		cfg["out"] = "production/qa/evidence/capture-" + QaRunLog.compact_utc_stamp()

	# Scene check.
	var scene_p: String = str(cfg["scene"])
	if scene_p == "":
		cfg["scene"] = DEFAULT_SCENE_PATH
		scene_p = DEFAULT_SCENE_PATH
	if not ResourceLoader.exists(scene_p):
		(cfg["errors"] as Array).append("scene not found: '%s'" % scene_p)

	# Target list parsing & validation.
	var is_default_map: bool = scene_p == DEFAULT_SCENE_PATH
	var raw_t: String = str(cfg["targets_raw"])
	if raw_t == "":
		raw_t = "map" if is_default_map else "scene"
	var parsed_targets: Array[Dictionary] = []
	for item in raw_t.split(",", false):
		var spec: String = item.strip_edges()
		if spec == "":
			continue
		var colon: int = spec.find(":")
		var raw_key: String = (spec.substr(0, colon) if colon > 0 else spec).strip_edges().to_lower()
		var sub: String = (spec.substr(colon + 1) if colon > 0 else "").strip_edges().to_lower()
		var canon_key: String = str(TARGET_ALIASES.get(raw_key, raw_key))
		if not TARGET_CATALOG.has(canon_key):
			(cfg["errors"] as Array).append(
				"unknown target '%s' (run --list-targets to see supported targets)" % spec
			)
			continue
		if canon_key == "map" and sub != "" and not LENS_ALIASES.has(sub):
			(cfg["errors"] as Array).append("unknown map lens '%s' in target '%s'" % [sub, spec])
			continue
		if canon_key == "god_mode" and sub != "" and not GOD_TAB_MAP.has(sub):
			(cfg["errors"] as Array).append(
				"unknown god_mode tab '%s' (valid: sculpt, weave, world, incarnate, ripples)" % sub
			)
			continue
		parsed_targets.append({
			"raw": spec,
			"key": canon_key,
			"sub": sub,
		})
	if parsed_targets.is_empty() and (cfg["errors"] as Array).is_empty():
		(cfg["errors"] as Array).append("no valid targets specified")
	cfg["targets"] = parsed_targets

	# Validate mortal vs observer target compatibility; never silently mix modes.
	var obs_keys: Array[String] = []
	var mortal_only_keys: Array[String] = []
	var mortal_ctx_keys: Array[String] = []
	for td in parsed_targets:
		var k: String = str(td["key"])
		if OBSERVER_ONLY_TARGETS.has(k) and not obs_keys.has(k):
			obs_keys.append(k)
		if MORTAL_ONLY_TARGETS.has(k) and not mortal_only_keys.has(k):
			mortal_only_keys.append(k)
		if MORTAL_CONTEXT_TARGETS.has(k) and not mortal_ctx_keys.has(k):
			mortal_ctx_keys.append(k)

	var has_obs_target: bool = not obs_keys.is_empty()
	var has_mortal_target: bool = not mortal_ctx_keys.is_empty()
	if bool(cfg["observer"]):
		if not mortal_only_keys.is_empty():
			(cfg["errors"] as Array).append(
				"mortal-only target(s) [%s] cannot be captured with --observer; split mortal and --observer captures into separate runs"
				% ", ".join(mortal_only_keys)
			)
	elif has_obs_target and has_mortal_target:
		(cfg["errors"] as Array).append(
			"mixed observer-only target(s) [%s] and mortal target(s) [%s] in one run without --observer; split mortal vs observer captures into separate runs"
			% [", ".join(obs_keys), ", ".join(mortal_ctx_keys)]
		)
	elif has_obs_target:
		cfg["observer"] = true

	cfg["has_obs_target"] = has_obs_target
	cfg["has_mortal_target"] = has_mortal_target
	return cfg


static func _parse_bool_flag(val: String, default_when_empty: bool) -> bool:
	var s: String = val.strip_edges().to_lower()
	if s == "":
		return default_when_empty
	return s in ["1", "true", "yes", "on"]


static func _parse_resolution(raw: String) -> Vector2i:
	var s: String = raw.strip_edges().to_lower()
	if s == "1080" or s == "1080p":
		return Vector2i(1920, 1080)
	if s == "720" or s == "720p":
		return Vector2i(1280, 720)
	if s == "1440" or s == "1440p":
		return Vector2i(2560, 1440)
	var parts: PackedStringArray = s.split("x")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i.ZERO


static func _normalize_locale(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return DEFAULT_LOCALE
	if s.to_lower() == "en_pseudo":
		return "en_PSEUDO"
	return s.to_lower()


## Shell-like splitter for `--extra-args` supporting spaces, commas, and single/double-quoted tokens.
static func _split_extra_args(raw: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur: String = ""
	var quote: String = ""
	var escaped: bool = false
	var n: int = raw.length()
	for i in n:
		var ch: String = raw.substr(i, 1)
		if escaped:
			cur += ch
			escaped = false
			continue
		if quote != "":
			if ch == "\\" and quote == '"':
				escaped = true
			elif ch == quote:
				quote = ""
			else:
				cur += ch
			continue
		if ch == '"' or ch == "'":
			quote = ch
		elif ch == " " or ch == "\t" or ch == "\n" or ch == "\r" or ch == ",":
			if cur != "":
				out.append(cur)
				cur = ""
		else:
			cur += ch
	if cur != "":
		out.append(cur)
	return out


func _print_help() -> void:
	print("Usage: godot --windowed --resolution WxH --path . -s res://tools/qa/capture_screen.gd -- [options]")
	print("")
	print("Options:")
	print("  --scene=<res://...>      Scene to capture (default: %s)" % DEFAULT_SCENE_PATH)
	print("  --targets=<a,b,c>        Comma-separated target keys (default: map)")
	print("  --out=<dir>              Output directory (default: production/qa/evidence/capture-<ts>)")
	print("  --res=<WxH>              Viewport size, e.g. 1920x1080 or 1280x720 (default: %s)" % DEFAULT_RES)
	print("  --locale=<en|vi|en_PSEUDO> Active locale (default: %s)" % DEFAULT_LOCALE)
	print("  --seed=<int>             Deterministic world seed (default: %d)" % DEFAULT_SEED)
	print("  --wait-frames=<N>        Frames to settle before capturing each shot (default: %d)" % DEFAULT_WAIT_FRAMES)
	print("  --lens=<mode>            Map lens applied to 'map' target (e.g. economy_trade, goods, development)")
	print("  --observer               Boot in Observer Mode (auto-enabled for observer/watchlist/god_mode targets)")
	print("  --ratings-on             Keep Power Rankings fights enabled (default: off for fast capture)")
	print("  --fresh-world            Bypass the cached test world and generate a fresh world")
	print("  --reduced-motion         Enable reduced_motion accessibility mode")
	print("  --animate                Keep UI entrance/exit fade animations active (default: instant motion for deterministic shots)")
	print("  --fight-at-ms=<float>    Fight replay seek time in ms for 'combat' target (default: 6000)")
	print("  --extra-args=<flags>     Extra flags forwarded into MapScreen._args (e.g. '--cb --dev-locales')")
	print("  --log=<path.jsonl>       Write structured JSONL run log (ttd.run_log.v1)")
	print("  --list-targets           Print all supported target keys and exit 0 (headless-safe)")
	print("  --dry-run                Validate args and emit planned captures as JSONL without rendering (headless-safe)")


func _print_targets() -> void:
	print("Supported capture targets (schema=%s):" % QaRunLog.SCHEMA_VERSION)
	var keys: Array = TARGET_CATALOG.keys()
	keys.sort()
	for k in keys:
		print("  %-14s %s" % [str(k), str(TARGET_CATALOG[k])])
	print("")
	print("Aliases:")
	var akeys: Array = TARGET_ALIASES.keys()
	akeys.sort()
	for ak in akeys:
		print("  %-14s -> %s" % [str(ak), str(TARGET_ALIASES[ak])])
	print("")
	print("Map lenses (--lens=<mode> or map:<lens>):")
	print("  terrain, development, goods, economy_trade, diplomatic_war, world_happenings, sect_influence, realm_power, market_auctions, qi_danger")


func _shot_filename(index: int, target_spec: Dictionary, cfg: Dictionary) -> String:
	var key: String = str(target_spec["key"])
	var sub: String = str(target_spec["sub"])
	var slug: String = key
	if sub != "":
		slug += "_" + sub
	elif key == "map" and str(cfg["lens"]) != "":
		slug += "_" + str(cfg["lens"])
	slug = QaRunLog.sanitize_slug(slug, "shot")
	return "%02d_%s.png" % [index, slug]


func _shot_rel_path(out_dir: String, filename: String) -> String:
	var clean_dir: String = out_dir.trim_suffix("/").trim_suffix("\\")
	if clean_dir == "":
		return filename
	return clean_dir + "/" + filename


func _frames(n: int) -> void:
	for _i in maxi(0, n):
		await process_frame


## Waits [param wait_frames] rendered frames and measures mean frame time & FPS across them.
func _settle_and_measure(wait_frames: int) -> Dictionary:
	var n: int = maxi(1, wait_frames)
	var t0: int = Time.get_ticks_usec()
	for _i in n:
		await process_frame
	var elapsed_usec: int = maxi(1, Time.get_ticks_usec() - t0)
	var mean_ms: float = float(elapsed_usec) / float(n) / 1000.0
	var measured_fps: float = 1000.0 / maxf(0.001, mean_ms)
	return {
		"frame_time_ms": mean_ms,
		"fps": measured_fps,
		"engine_fps": float(Engine.get_frames_per_second()),
	}


func _compute_world_cache_path(seed_v: int, observer_mode: bool, ratings_off: bool) -> String:
	var dir := DirAccess.open("res://assets/data")
	if dir == null:
		return ""
	var sig: int = 0
	for f in dir.get_files():
		if f.ends_with(".json"):
			sig = hash(str(sig) + f + str(FileAccess.get_modified_time("res://assets/data/" + f)))
	var prefix: String = "user://world_cache_obs" if observer_mode else "user://world_cache"
	return "%s_%d_%x_r%d.json" % [prefix, seed_v, sig & 0xFFFFFFFF, 0 if ratings_off else 1]


func _boot_session(gd: GameData, cfg: Dictionary, log: QaRunLog) -> GameSession:
	var seed_v: int = int(cfg["seed"])
	var observer_mode: bool = bool(cfg["observer"])
	var ratings_off: bool = not bool(cfg["ratings_on"])
	var fresh_world: bool = bool(cfg["fresh_world"])
	var locale_code: String = str(cfg["locale"])

	var llm := LlmService.new(gd)
	llm.enabled = false
	if locale_code != "":
		llm.sync_language(locale_code)

	var session := GameSession.new(gd, llm)
	var cache_path: String = _compute_world_cache_path(seed_v, observer_mode, ratings_off)
	var t0: int = Time.get_ticks_msec()

	if cache_path != "" and not fresh_world and FileAccess.file_exists(cache_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(cache_path))
		if parsed is Dictionary and (parsed as Dictionary).has("save"):
			var loaded: Dictionary = session.load_dict((parsed as Dictionary)["save"], true)
			if bool(loaded.get("ok", false)):
				log.step("boot_world", "ok", Time.get_ticks_msec() - t0, {
					"source": "cache",
					"cache_path": cache_path,
					"seed": seed_v,
					"observer": observer_mode,
					"ratings_on": not ratings_off,
				})
				print("CAPTURE_SCREEN world loaded from cache: %s" % cache_path)
				return session

	var boot_r: Dictionary = (
		session.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
		if observer_mode
		else session.new_game(seed_v, {"mode": "roll", "name": "Vô Danh", "gender": "male", "origin": "tan_tu"})
	)
	if not bool(boot_r.get("ok", false)):
		log.error("failed to boot GameSession: %s" % str(boot_r), {"seed": seed_v, "observer": observer_mode})
		session.shutdown()
		return null

	if observer_mode:
		_seed_observer_watches(session)

	if cache_path != "":
		var fh := FileAccess.open(cache_path, FileAccess.WRITE)
		if fh != null:
			var _ok: bool = fh.store_string(
				JSON.stringify({"save": session.to_dict(false), "lines": boot_r.get("lines", [])})
			)
			fh.close()
			print("CAPTURE_SCREEN world saved to cache: %s" % cache_path)

	log.step("boot_world", "ok", Time.get_ticks_msec() - t0, {
		"source": "fresh",
		"cache_path": cache_path,
		"seed": seed_v,
		"observer": observer_mode,
		"ratings_on": not ratings_off,
	})
	return session


func _seed_observer_watches(session: GameSession) -> void:
	var notable: Array[Dictionary] = _pick_notable_npcs(session, 8)
	var watched_sect: String = ""
	for idx in mini(4, notable.size()):
		var pid: String = str(notable[idx].get("id", ""))
		if pid != "":
			session.observer_set_watch("npc", pid, true, 2 if idx < 2 else 1)
		if watched_sect == "":
			var sid: String = str(notable[idx].get("sect_id", ""))
			if sid != "":
				watched_sect = sid
				session.observer_set_watch("sect", sid, true, 2)
	if watched_sect == "":
		var first_sect: String = _pick_active_sect_id(session)
		if first_sect != "":
			session.observer_set_watch("sect", first_sect, true, 2)


func _pick_notable_npcs(session: GameSession, limit: int = 8) -> Array[Dictionary]:
	var living: Array[Dictionary] = []
	for raw_p in session.db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		living.append(p)
	living.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ar: int = int(a.get("realm_index", 0))
			var br: int = int(b.get("realm_index", 0))
			if ar != br:
				return ar > br
			var al: int = int(a.get("level", 0))
			var bl: int = int(b.get("level", 0))
			if al != bl:
				return al > bl
			return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var out: Array[Dictionary] = []
	for i in mini(limit, living.size()):
		out.append(living[i])
	return out


func _pick_first_living_npc_id(session: GameSession) -> String:
	var notable: Array[Dictionary] = _pick_notable_npcs(session, 4)
	if not notable.is_empty():
		return str(notable[0].get("id", ""))
	return ""


func _pick_active_sect_id(session: GameSession) -> String:
	var fallback: String = ""
	for raw_s in session.db.all("sects"):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var sid: String = str(s.get("id", "")).strip_edges()
		if sid == "" or str(s.get("status", "active")) != "active":
			continue
		if str(s.get("kind", "")) == "great":
			return sid
		if fallback == "":
			fallback = sid
	return fallback


func _pick_settlement_province_id(session: GameSession) -> String:
	var provs: Array = GameQuery.provinces(session)
	for pr_v in provs:
		if pr_v is Dictionary:
			var pr: Dictionary = pr_v as Dictionary
			if str(pr.get("kind", "")) == "settlement" and int(pr.get("id", 0)) > 0:
				return str(int(pr.get("id", 1)))
	if not provs.is_empty() and provs[0] is Dictionary:
		return str(maxi(1, int((provs[0] as Dictionary).get("id", 1))))
	return "1"


func _pick_practice_opponent_id(ms: Control, session: GameSession) -> String:
	var here_people: Array = GameQuery.people_at(session, ms._here_id())
	for raw_p in here_people:
		if raw_p is Dictionary:
			var pid: String = str((raw_p as Dictionary).get("id", "")).strip_edges()
			if pid != "":
				return pid
	var player_id: String = str(GameQuery.player(session).get("id", ""))
	for npc in _pick_notable_npcs(session, 12):
		var nid: String = str(npc.get("id", "")).strip_edges()
		if nid != "" and nid != player_id:
			return nid
	return ""


func _reset_map_screen_overlays(ms: Control) -> void:
	if ms == null or not is_instance_valid(ms):
		return
	if ms._tips != null:
		ms._tips.close_all()
	if ms._menu != null and ms._menu.visible:
		ms._menu.close_menu()
	if ms._fight != null and ms._fight.visible:
		ms._fight.close_screen()
	if ms._full != null and ms._full.visible:
		ms._close_full()
	if ms._win != null and ms._win.visible:
		ms._win.close_panel()
	if ms._places != null and ms._places.visible:
		ms._places.close_panel()
	if ms._panel != null and ms._panel.visible:
		ms._panel.close_panel()
	if ms._centre != null and ms._centre.visible:
		ms._centre.hide_window()
	if ms._god_drawer != null and ms._god_drawer.is_visible_in_tree():
		ms._close_god_drawer()
	if ms._world_legends_win != null and ms._world_legends_win.is_visible_in_tree():
		ms._toggle_world_legends(ms._observer_clock_bar, "eras")
	if ms._observer_watchlist != null and ms._observer_watchlist.is_visible_in_tree():
		ms._toggle_observer_watchlist(false)


func _open_target_on_map_screen(
	ms: Control,
	session: GameSession,
	target_spec: Dictionary,
	cfg: Dictionary,
	log: QaRunLog
) -> Dictionary:
	var key: String = str(target_spec["key"])
	var sub: String = str(target_spec["sub"])
	var is_obs: bool = session.is_observer_mode()
	var meta: Dictionary = {"target_key": key, "target_sub": sub}

	_reset_map_screen_overlays(ms)
	await _frames(2)

	match key:
		"map":
			var lens: String = str(LENS_ALIASES.get(sub, "")) if sub != "" else str(cfg["lens"])
			ms._set_province_mode(lens)
			ms._map.zoom_fit()
			ms._refresh()
			if is_obs:
				ms._sync_observer_chrome()
				ms._layout_observer_hud()
			meta["lens"] = lens if lens != "" else "terrain"
			return {"ok": true, "meta": meta}

		"observer":
			if not is_obs:
				return {"ok": false, "reason": "target 'observer' requires --observer mode"}
			var obs_lens: String = str(LENS_ALIASES.get(sub, "")) if sub != "" else str(cfg["lens"])
			ms._set_province_mode(obs_lens)
			ms._map.zoom_fit()
			ms._refresh()
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			meta["lens"] = obs_lens if obs_lens != "" else "terrain"
			return {"ok": true, "meta": meta}

		"places":
			ms._toggle_places(ms._places_button)
			return {"ok": true, "meta": meta}

		"character":
			if is_obs:
				var npc_id: String = _pick_first_living_npc_id(session)
				if npc_id == "":
					return {"ok": false, "reason": "no living NPC found for observer character target"}
				ms._open_person(npc_id, ms._map)
				meta["subject"] = npc_id
			else:
				var ok_c: bool = ms._open_window("character", "", sub, ms._end_turn)
				if not ok_c:
					return {"ok": false, "reason": "failed to open character window"}
			return {"ok": true, "meta": meta}

		"sect":
			var sect_subj: String = sub
			if sect_subj == "":
				var cur_sect: Dictionary = GameQuery.sect(session, "")
				if cur_sect.is_empty():
					sect_subj = _pick_active_sect_id(session)
			var ok_s: bool = ms._open_window("sect", sect_subj, "", ms._end_turn)
			meta["subject"] = sect_subj
			if not ok_s:
				return {"ok": false, "reason": "failed to open sect window (subject='%s')" % sect_subj}
			return {"ok": true, "meta": meta}

		"provinces":
			var prov_subj: String = sub if (sub != "" and sub.is_valid_int()) else _pick_settlement_province_id(session)
			var ok_p: bool = ms._open_window("provinces", prov_subj, "", ms._map)
			meta["subject"] = prov_subj
			if not ok_p:
				return {"ok": false, "reason": "failed to open provinces window (id='%s')" % prov_subj}
			return {"ok": true, "meta": meta}

		"market":
			var place_id: String = ms._here_id()
			if place_id == "":
				var known: Array = GameQuery.known_places(session)
				if not known.is_empty() and known[0] is Dictionary:
					place_id = str((known[0] as Dictionary).get("id", ""))
			var ok_m: bool = ms._open_window("market", place_id, sub, ms._end_turn)
			meta["subject"] = place_id
			if not ok_m:
				return {"ok": false, "reason": "failed to open market window (place='%s')" % place_id}
			return {"ok": true, "meta": meta}

		"legends":
			var tab_id: String = sub if sub != "" else "eras"
			ms._toggle_world_legends(ms._observer_clock_bar if is_obs else ms._menu_button, tab_id)
			meta["tab"] = tab_id
			return {"ok": true, "meta": meta}

		"inventory", "economy", "rankings", "news", "quests", "relationships", "beasts", "codex", "wiki":
			if is_obs and MORTAL_ONLY_TARGETS.has(key):
				log.warning("target '%s' requires mortal mode (skipping in --observer run)" % key, {"target": key})
				return {"ok": false, "skip": true, "reason": "mortal-only target in observer mode"}
			var ok_w: bool = ms._open_window(key, sub, "", ms._end_turn)
			if not ok_w:
				return {"ok": false, "reason": "failed to open window '%s'" % key}
			return {"ok": true, "meta": meta}

		"dao_do", "abode", "refining", "talismans":
			if is_obs:
				log.warning("target '%s' requires mortal mode (skipping in --observer run)" % key, {"target": key})
				return {"ok": false, "skip": true, "reason": "mortal-only target in observer mode"}
			ms._open_full(key, "", sub)
			if ms._full == null or not ms._full.visible:
				return {"ok": false, "reason": "failed to open full-screen view '%s'" % key}
			return {"ok": true, "meta": meta}

		"tribulation":
			ms._open_full("tribulation", "confirm")
			if ms._full == null or not ms._full.visible:
				ms._open_full_fixture("tribulation", ms._tribulation_confirm_fixture())
				meta["fixture_fallback"] = true
			return {"ok": true, "meta": meta}

		"succession":
			ms._open_full("succession")
			if ms._full == null or not ms._full.visible:
				ms._open_full_fixture("succession", ms._succession_fixture())
				meta["fixture_fallback"] = true
			return {"ok": true, "meta": meta}

		"watchlist":
			if not is_obs:
				log.warning("target 'watchlist' requires --observer mode", {"target": key})
				return {"ok": false, "skip": true, "reason": "observer-only target in mortal mode"}
			ms._toggle_observer_watchlist(false)
			return {"ok": true, "meta": meta}

		"god_mode":
			if not is_obs:
				log.warning("target 'god_mode' requires --observer mode", {"target": key})
				return {"ok": false, "skip": true, "reason": "observer-only target in mortal mode"}
			var tab_idx: int = int(GOD_TAB_MAP.get(sub, _GodModeDrawer.TAB_SCULPT))
			var npc_id: String = _pick_first_living_npc_id(session)
			ms._open_god_drawer(tab_idx, "npc", npc_id)
			meta["tab"] = sub if sub != "" else "sculpt"
			meta["subject"] = npc_id
			return {"ok": true, "meta": meta}

		"combat":
			if is_obs:
				log.warning("target 'combat' uses mortal practice_fight (skipping in --observer run)", {"target": key})
				return {"ok": false, "skip": true, "reason": "mortal-only target in observer mode"}
			var opp_id: String = _pick_practice_opponent_id(ms, session)
			if opp_id == "":
				return {"ok": false, "reason": "no opponent found for practice fight"}
			ms._open_practice_fight(opp_id)
			await _frames(3)
			if ms._fight == null or not ms._fight.visible:
				return {"ok": false, "reason": "FightScreen did not open for opponent '%s'" % opp_id}
			var seek_ms: float = float(cfg["fight_at_ms"])
			if ms._fight.has_method(&"_seek"):
				ms._fight.call(&"_seek", seek_ms)
			meta["opponent_id"] = opp_id
			meta["fight_at_ms"] = seek_ms
			return {"ok": true, "meta": meta}

		"menu", "settings":
			var page: String = "settings" if key == "settings" else (sub if sub != "" else "menu")
			ms._open_menu(page, ms._menu_button, false)
			meta["page"] = page
			return {"ok": true, "meta": meta}

	return {"ok": false, "reason": "unhandled target key '%s'" % key}


func _capture_viewport_png(
	out_dir: String,
	filename: String,
	wait_frames: int
) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var timing: Dictionary = await _settle_and_measure(wait_frames)
	await RenderingServer.frame_post_draw
	var rel_path: String = _shot_rel_path(out_dir, filename)
	var abs_path: String = QaRunLog.resolve_path(rel_path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var tex: ViewportTexture = root.get_viewport().get_texture()
	if tex == null:
		return {
			"ok": false,
			"error": "viewport texture is null (are you running under --headless?)",
			"rel_path": rel_path,
			"abs_path": abs_path,
			"duration_ms": Time.get_ticks_msec() - t0,
		}
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return {
			"ok": false,
			"error": "viewport returned an empty image",
			"rel_path": rel_path,
			"abs_path": abs_path,
			"duration_ms": Time.get_ticks_msec() - t0,
		}
	var save_err: Error = img.save_png(abs_path)
	return {
		"ok": save_err == OK,
		"error": "" if save_err == OK else ("Image.save_png failed with Error %d" % int(save_err)),
		"rel_path": rel_path,
		"abs_path": abs_path,
		"width": img.get_width(),
		"height": img.get_height(),
		"duration_ms": Time.get_ticks_msec() - t0,
		"fps": float(timing["fps"]),
		"frame_time_ms": float(timing["frame_time_ms"]),
	}


func _run_dry_run(cfg: Dictionary, log: QaRunLog) -> void:
	var vp_size: Vector2i = cfg["res"] as Vector2i
	var targets: Array = cfg["targets"] as Array
	var out_dir: String = str(cfg["out"])
	log.start({
		"scene": str(cfg["scene"]),
		"resolution": "%dx%d" % [vp_size.x, vp_size.y],
		"locale": str(cfg["locale"]),
		"seed": int(cfg["seed"]),
		"wait_frames": int(cfg["wait_frames"]),
		"observer": bool(cfg["observer"]),
		"ratings_on": bool(cfg["ratings_on"]),
		"fresh_world": bool(cfg["fresh_world"]),
		"animate": bool(cfg["animate"]),
		"extra_args": Array(cfg["extra_args"]),
		"out_dir": out_dir,
		"dry_run": true,
	}, "dry_run")

	var errors: Array = cfg["errors"] as Array
	for err_msg in errors:
		log.error(str(err_msg))

	if errors.is_empty():
		var idx: int = 1
		for td_v in targets:
			var td: Dictionary = td_v as Dictionary
			var fname: String = _shot_filename(idx, td, cfg)
			var rel_path: String = _shot_rel_path(out_dir, fname)
			log.shot(
				str(td["raw"]),
				rel_path,
				vp_size.x,
				vp_size.y,
				0,
				-1.0,
				-1.0,
				"dry_run",
				{
					"scene": str(cfg["scene"]),
					"locale": str(cfg["locale"]),
					"mode": "observer" if bool(cfg["observer"]) else ("scene" if str(cfg["scene"]) != DEFAULT_SCENE_PATH else "mortal"),
				}
			)
			idx += 1

	var exit_code: int = 0 if errors.is_empty() else 1
	log.finish("dry_run" if exit_code == 0 else "fail", exit_code)
	quit(exit_code)


func _run_custom_scene(cfg: Dictionary, log: QaRunLog) -> void:
	var scene_path: String = str(cfg["scene"])
	var vp_size: Vector2i = cfg["res"] as Vector2i
	var out_dir: String = str(cfg["out"])
	var wait_frames: int = int(cfg["wait_frames"])

	var t_load: int = Time.get_ticks_msec()
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		log.error("failed to load PackedScene '%s'" % scene_path)
		log.finish("fail", 1)
		quit(1)
		return

	var inst: Node = packed.instantiate()
	if inst == null:
		log.error("failed to instantiate PackedScene '%s'" % scene_path)
		log.finish("fail", 1)
		quit(1)
		return

	if inst is Control:
		(inst as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = vp_size
	root.add_child(inst)
	log.step("load_scene", "ok", Time.get_ticks_msec() - t_load, {"scene": scene_path})

	var targets: Array = cfg["targets"] as Array
	var idx: int = 1
	for td_v in targets:
		var td: Dictionary = td_v as Dictionary
		var fname: String = _shot_filename(idx, td, cfg)
		var cap: Dictionary = await _capture_viewport_png(out_dir, fname, wait_frames)
		if bool(cap.get("ok", false)):
			log.shot(
				str(td["raw"]),
				str(cap["rel_path"]),
				int(cap["width"]),
				int(cap["height"]),
				int(cap["duration_ms"]),
				float(cap["fps"]),
				float(cap["frame_time_ms"]),
				"pass",
				{"scene": scene_path, "locale": str(cfg["locale"]), "mode": "scene"}
			)
			print("CAPTURE_SHOT %s -> %s (%dx%d, %d ms)" % [
				str(td["raw"]), str(cap["abs_path"]), int(cap["width"]), int(cap["height"]), int(cap["duration_ms"])
			])
		else:
			var err_s: String = str(cap.get("error", "capture failed"))
			log.error(err_s, {"target": str(td["raw"])})
			log.shot(str(td["raw"]), str(cap.get("rel_path", "")), 0, 0, int(cap.get("duration_ms", 0)), -1.0, -1.0, "fail")
		idx += 1

	if is_instance_valid(inst):
		if inst.get_parent() != null:
			inst.get_parent().remove_child(inst)
		inst.free()
	WindowUiHelpers.force_instant_motion = false
	var exit_code: int = 0 if (log.error_count == 0 and log.failed_shot_count == 0) else 1
	log.finish("pass" if exit_code == 0 else "fail", exit_code)
	quit(exit_code)


func _cleanup_tmp_journal() -> void:
	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)


func _run() -> void:
	var raw_args: PackedStringArray = _collect_user_args()
	var cfg: Dictionary = _parse_config(raw_args)

	if bool(cfg["help"]):
		_print_help()
		quit(0)
		return

	if bool(cfg["list_targets"]):
		_print_targets()
		quit(0)
		return

	var is_dry_run: bool = bool(cfg["dry_run"])
	var log := QaRunLog.new("capture_screen", str(cfg["log_path"]), is_dry_run, "", is_dry_run)

	if is_dry_run:
		_run_dry_run(cfg, log)
		return

	var vp_size: Vector2i = cfg["res"] as Vector2i
	var out_dir: String = str(cfg["out"])
	var locale_code: String = str(cfg["locale"])
	var wait_frames: int = int(cfg["wait_frames"])

	log.start({
		"scene": str(cfg["scene"]),
		"resolution": "%dx%d" % [vp_size.x, vp_size.y],
		"locale": locale_code,
		"seed": int(cfg["seed"]),
		"wait_frames": wait_frames,
		"observer": bool(cfg["observer"]),
		"ratings_on": bool(cfg["ratings_on"]),
		"fresh_world": bool(cfg["fresh_world"]),
		"reduced_motion": bool(cfg["reduced_motion"]),
		"animate": bool(cfg["animate"]),
		"extra_args": Array(cfg["extra_args"]),
		"out_dir": out_dir,
	})

	var cfg_errors: Array = cfg["errors"] as Array
	if not cfg_errors.is_empty():
		for err_s in cfg_errors:
			printerr("CAPTURE_SCREEN_ERR %s" % str(err_s))
			log.error(str(err_s))
		log.finish("fail", 1)
		quit(1)
		return

	# Guard against --headless dummy renderer for live captures (memory/batch-test-windows.md).
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		var msg: String = (
			"live screenshots require a Vulkan window (omit --headless and pass --windowed --resolution %dx%d); "
			+ "use --list-targets or --dry-run under --headless"
		) % [vp_size.x, vp_size.y]
		printerr("CAPTURE_SCREEN_ERR %s" % msg)
		log.error(msg)
		log.finish("fail", 2)
		quit(2)
		return

	# Force instant UI motion by default so live Vulkan shots never catch translucent/mid-fade windows.
	WindowUiHelpers.force_instant_motion = not bool(cfg["animate"])

	if str(cfg["scene"]) != DEFAULT_SCENE_PATH:
		await _run_custom_scene(cfg, log)
		return

	# Clean any leftover temp QA journal file.
	_cleanup_tmp_journal()

	var t_gd: int = Time.get_ticks_msec()
	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		var gd_err: String = "GameData load errors: %s" % str(
			gd.registry.errors if (gd != null and gd.registry != null) else ["null GameData"]
		)
		printerr("CAPTURE_SCREEN_ERR %s" % gd_err)
		log.error(gd_err)
		WindowUiHelpers.force_instant_motion = false
		_cleanup_tmp_journal()
		log.finish("fail", 1)
		quit(1)
		return

	if not bool(cfg["ratings_on"]):
		var rankings: Dictionary = gd.file("combat_rankings")
		if rankings.has("enabled"):
			rankings["enabled"] = false
	gd.freeze()
	log.step("load_gamedata", "ok", Time.get_ticks_msec() - t_gd)

	var session: GameSession = _boot_session(gd, cfg, log)
	if session == null:
		WindowUiHelpers.force_instant_motion = false
		_cleanup_tmp_journal()
		log.finish("fail", 1)
		quit(1)
		return

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene_res: PackedScene = load(DEFAULT_SCENE_PATH) as PackedScene
	if scene_res == null:
		log.error("failed to load MapScreen scene: %s" % DEFAULT_SCENE_PATH)
		session.shutdown()
		WindowUiHelpers.force_instant_motion = false
		_cleanup_tmp_journal()
		log.finish("fail", 1)
		quit(1)
		return

	var ms: Control = scene_res.instantiate() as Control
	var ms_args := PackedStringArray([
		"--windowed-run",
		"--locale=" + locale_code,
		"--observer-journal-file=" + TMP_JOURNAL_FILE,
	])
	if locale_code == "en_PSEUDO":
		ms_args.append("--dev-locales")
	if bool(cfg["ratings_on"]):
		ms_args.append("--ratings-on")
	else:
		ms_args.append("--ratings-off")
	for extra in (cfg["extra_args"] as PackedStringArray):
		ms_args.append(extra)

	ms._args = ms_args
	ms.gd = gd
	ms.session = session
	ms.open_title_on_boot = false
	ms.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = vp_size
	root.add_child(ms)
	await _frames(4)

	if bool(cfg["reduced_motion"]) and ms._settings != null:
		ms._settings.set_value("reduced_motion", true)
		ms._apply_settings()
		ms._apply_accessibility(true, false)
		await _frames(2)

	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()
	ms._refresh()
	if session.is_observer_mode():
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	await _frames(6)

	# Dismiss any opening centre card/tooltips so baseline shots are clean.
	if ms._centre != null and ms._centre.visible:
		ms._centre.hide_window()
	if ms._tips != null:
		ms._tips.close_all()

	var targets: Array = cfg["targets"] as Array
	var shot_idx: int = 1
	for td_v in targets:
		var td: Dictionary = td_v as Dictionary
		var target_raw: String = str(td["raw"])
		var t_shot: int = Time.get_ticks_msec()
		var open_res: Dictionary = await _open_target_on_map_screen(ms, session, td, cfg, log)
		if not bool(open_res.get("ok", false)):
			var reason: String = str(open_res.get("reason", "failed to open target"))
			var is_skip: bool = bool(open_res.get("skip", false))
			if is_skip:
				log.shot(target_raw, "", 0, 0, Time.get_ticks_msec() - t_shot, -1.0, -1.0, "skip", {"reason": reason})
			else:
				printerr("CAPTURE_SCREEN_ERR target '%s': %s" % [target_raw, reason])
				log.error("target '%s': %s" % [target_raw, reason], {"target": target_raw})
				log.shot(target_raw, "", 0, 0, Time.get_ticks_msec() - t_shot, -1.0, -1.0, "fail", {"reason": reason})
			shot_idx += 1
			continue

		var fname: String = _shot_filename(shot_idx, td, cfg)
		var cap: Dictionary = await _capture_viewport_png(out_dir, fname, wait_frames)
		var extra_meta: Dictionary = Dictionary(open_res.get("meta", {})).duplicate(true)
		extra_meta["locale"] = ms.loc.active_locale() if ms.loc != null else locale_code
		extra_meta["mode"] = "observer" if session.is_observer_mode() else "mortal"
		extra_meta["resolution"] = "%dx%d" % [vp_size.x, vp_size.y]

		if bool(cap.get("ok", false)):
			log.shot(
				target_raw,
				str(cap["rel_path"]),
				int(cap["width"]),
				int(cap["height"]),
				Time.get_ticks_msec() - t_shot,
				float(cap["fps"]),
				float(cap["frame_time_ms"]),
				"pass",
				extra_meta
			)
			print(
				"CAPTURE_SHOT [%d/%d] %s -> %s (%dx%d, %.1f fps, %d ms)"
				% [
					shot_idx,
					targets.size(),
					target_raw,
					str(cap["abs_path"]),
					int(cap["width"]),
					int(cap["height"]),
					float(cap["fps"]),
					Time.get_ticks_msec() - t_shot,
				]
			)
		else:
			var cap_err: String = str(cap.get("error", "capture failed"))
			printerr("CAPTURE_SCREEN_ERR shot '%s': %s" % [target_raw, cap_err])
			log.error(cap_err, {"target": target_raw})
			log.shot(target_raw, str(cap.get("rel_path", "")), 0, 0, Time.get_ticks_msec() - t_shot, -1.0, -1.0, "fail", extra_meta)
		shot_idx += 1

	# Clean teardown (stop observer clock, join TurnController, free MapScreen, shutdown session).
	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if ms.get_parent() != null:
		ms.get_parent().remove_child(ms)
	ms.free()
	session.shutdown()
	WindowUiHelpers.force_instant_motion = false
	_cleanup_tmp_journal()
	await _frames(2)

	var exit_code: int = 0 if (log.error_count == 0 and log.failed_shot_count == 0) else 1
	log.finish("pass" if exit_code == 0 else "fail", exit_code)
	print(
		"CAPTURE_SCREEN_DONE shots=%d failed=%d warnings=%d errors=%d"
		% [log.shot_count, log.failed_shot_count, log.warning_count, log.error_count]
	)
	quit(exit_code)
