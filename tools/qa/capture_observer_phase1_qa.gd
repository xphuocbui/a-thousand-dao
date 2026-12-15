extends SceneTree
## Phase 1 Run-and-Observe Visual Evidence Capture (`EPIC-OG-01` Story 1.4 / `AC-OG-18`, `AC-NA-16`).
##
## 100% REAL (unmocked, ratings-ON) live visual evidence capture for Observer Mode & World Legends:
## - Ratings stay ON (`combat_rankings.enabled = true`, no `--ratings-off`), stepping real
##   `session.observer_step()` ticks across `observer_rating_stride = 4` so `RatingService` applies
##   real standings & `Rank Δ`.
## - Auto-pause (`obs-03`) uses a REAL `pause_banner` produced by `_collect_observer_auto_pause()`.
## - Supports `en`, `vi`, `en_PSEUDO` (+40% pseudo-locale expansion), and `--reduced-motion=1`.
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_observer_phase1_qa.gd -- --res=720 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_observer_phase1_qa.gd -- --res=1080 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_observer_phase1_qa.gd -- --res=720 --locale=vi
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_observer_phase1_qa.gd -- --res=720 --locale=en_PSEUDO
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_observer_phase1_qa.gd -- --res=720 --locale=en --reduced-motion=1

const OUT_DIR := "res://production/qa/evidence/observer-and-chronicle"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"


func _arg_value(prefix: String, fallback: String) -> String:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a.begins_with(prefix):
				return a.substr(prefix.length())
	return fallback


func _has_flag(flag: String) -> bool:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a == flag or a == flag + "=1" or a == flag + "=true":
				return true
	return false


func _normalize_locale(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s.to_lower() == "en_pseudo" or s == Loc.PSEUDO_LOCALE:
		return Loc.PSEUDO_LOCALE
	return s.to_lower()


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _save_shot(filename: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print(
		"OBSERVER_QA_SHOT %s -> %s (%dx%d, err=%d)"
		% [filename, abs_out, img.get_width(), img.get_height(), int(err)]
	)


func _everything_auto_pause_prefs() -> Dictionary:
	var prefs: Dictionary = {"spoiler_safe_duels": true}
	for k in ObserverWatchlistPopover.CANONICAL_TRIGGER_KEYS:
		prefs[k] = true
	return prefs


func _pick_notable_npcs(session: GameSession, limit: int = 12) -> Array[Dictionary]:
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


func _pick_richest_biography_npc(session: GameSession, candidates: Array[Dictionary]) -> String:
	var best_pid: String = ""
	var best_score: int = -1
	var pool: Array[Dictionary] = candidates.duplicate()
	var extra_checked: int = 0
	for raw_p in session.db.living_raw():
		if extra_checked >= 80:
			break
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var has_fam: bool = (
			not Array(p.get("parents", [])).is_empty()
			or not Array(p.get("children", [])).is_empty()
			or str(p.get("master_id", "")) != ""
			or not Array(p.get("disciples", [])).is_empty()
		)
		if has_fam:
			pool.append(p)
			extra_checked += 1

	var seen: Dictionary = {}
	for p in pool:
		var pid: String = str(p.get("id", "")).strip_edges()
		if pid == "" or seen.has(pid):
			continue
		seen[pid] = true
		var bio: Dictionary = GameQuery.biography(session, pid, {"page": 1, "page_size": 25})
		var ev_n: int = int(bio.get("total", Array(bio.get("events", [])).size()))
		var ch_n: int = Array(bio.get("chapters", [])).size()
		var lin: Dictionary = Dictionary(bio.get("lineage", {}))
		var lin_n: int = (
			Array(lin.get("parents", [])).size()
			+ Array(lin.get("children", [])).size()
			+ Array(lin.get("masters", [])).size()
			+ Array(lin.get("disciples", [])).size()
		)
		var score: int = ev_n * 3 + ch_n * 8 + lin_n * 12 + int(p.get("realm_index", 0)) * 2
		if score > best_score:
			best_score = score
			best_pid = pid
	if best_pid == "" and not candidates.is_empty():
		best_pid = str(candidates[0].get("id", ""))
	return best_pid


func _pick_best_real_rankings_subject(session: GameSession, gd: GameData) -> Dictionary:
	var best_subj: String = "1"
	var best_score: int = -1
	var best_rows: int = 0
	var best_deltas: int = 0
	var subjects: Array[String] = ["1", "0", "2", "3", "top"]
	for subj in subjects:
		if subj != "top" and int(subj) >= gd.realms().size():
			continue
		var rv: Dictionary = GameQuery.rankings(session, subj)
		if not bool(rv.get("on", false)):
			continue
		var rows: Array = Array(rv.get("rows", []))
		if rows.is_empty():
			continue
		var delta_n: int = 0
		var has_prev_n: int = 0
		for row_v in rows:
			if row_v is Dictionary:
				var rd: Dictionary = row_v as Dictionary
				if bool(rd.get("has_prev", false)):
					has_prev_n += 1
				if int(rd.get("move", 0)) != 0:
					delta_n += 1
		var score: int = delta_n * 100 + has_prev_n * 10 + mini(rows.size(), 30)
		if score > best_score:
			best_score = score
			best_subj = subj
			best_rows = rows.size()
			best_deltas = delta_n
	return {
		"subject": best_subj,
		"rows": best_rows,
		"nonzero_deltas": best_deltas,
		"score": best_score,
	}


func _expand_watches_for_live_pause(session: GameSession) -> void:
	var watched_sects_n: int = 0
	for sec in session.db.all("sects"):
		if watched_sects_n >= 8:
			break
		if sec is Dictionary and str(sec.get("id", "")) != "":
			if str(sec.get("kind", "")) == "great" or watched_sects_n < 6:
				session.observer_set_watch("sect", str(sec.get("id", "")), true, 2)
				watched_sects_n += 1
	var active_npcs: Array[Dictionary] = _pick_notable_npcs(session, 28)
	for npc in active_npcs:
		var pid: String = str(npc.get("id", ""))
		if pid != "":
			session.observer_set_watch("npc", pid, true, 2)


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "720").strip_edges().to_lower()
	var locale_code: String = _normalize_locale(_arg_value("--locale=", "en"))
	var reduced_motion: bool = _has_flag("--reduced-motion")
	var seed_v: int = int(_arg_value("--seed=", "19"))
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("OBSERVER_QA_ERR GameData load errors: %s" % str(gd.registry.errors if (gd != null and gd.registry != null) else ["null GameData"]))
		quit(1)
		return
	# Ratings remain ON (no combat_rankings.enabled override, no --ratings-off).
	gd.freeze()

	var session := GameSession.new(gd, null)
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
	if not bool(boot_r.get("ok", false)) or not session.is_observer_mode():
		printerr("OBSERVER_QA_ERR failed to boot Observer session: %s" % str(boot_r))
		session.shutdown()
		quit(1)
		return
	if not session.ratings_on():
		printerr("OBSERVER_QA_ERR ratings_on() is false; expected real ratings-ON run")
		session.shutdown()
		quit(1)
		return

	# Watch 4 notable living cultivators and 1 sect so Spotlight (4/4) & Watchlist are live.
	var notable: Array[Dictionary] = _pick_notable_npcs(session, 12)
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
		for sec in session.db.all("sects"):
			if sec is Dictionary and str(sec.get("kind", "")) == "great" and str(sec.get("id", "")) != "":
				watched_sect = str(sec.get("id", ""))
				session.observer_set_watch("sect", watched_sect, true, 2)
				break

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	var ms_args: PackedStringArray = ["--windowed-run", "--locale=" + locale_code]
	if locale_code == Loc.PSEUDO_LOCALE:
		ms_args.append("--dev-locales")
	ms._args = ms_args
	ms.gd = gd
	ms.session = session
	ms.open_title_on_boot = false
	ms.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = Vector2i(int(vp_size.x), int(vp_size.y))
	root.add_child(ms)
	await _frames(4)

	if reduced_motion and ms._settings != null:
		ms._settings.set_value("reduced_motion", true)
		ms._apply_settings()
		ms._apply_accessibility(true, false)
		await _frames(3)

	# Step real world-only seasons with ratings ON (`observer_rating_stride = 4`).
	# Boot batch (season S0) applies on step 2; stride-4 batch (season S0+4) applies on step 6
	# so both standings AND real Rank Δ (`move` / `has_prev`) are populated by RatingService.
	var all_ap: Dictionary = _everything_auto_pause_prefs()
	var target_steps: int = 6 if (locale_code == "en" and not reduced_motion) else 2
	var real_pause_banner: Dictionary = {}
	var applied_batches_seen: Dictionary = {}
	for step_i in target_steps:
		var sr: Dictionary = session.observer_step("1x", all_ap, {})
		var rf_step: Dictionary = Dictionary(sr.get("rating_freshness", {}))
		var app_s: int = int(rf_step.get("applied_season", -1))
		if app_s >= 0:
			applied_batches_seen[app_s] = true
		if bool(sr.get("pause_triggered", false)):
			var pb: Dictionary = Dictionary(sr.get("pause_banner", {}))
			var pb_rows: Array = Array(pb.get("rows", []))
			if not pb_rows.is_empty():
				if real_pause_banner.is_empty() or pb_rows.size() > Array(real_pause_banner.get("rows", [])).size():
					real_pause_banner = pb
	var rf_now: Dictionary = session.observer_refresh_ratings()
	print(
		"OBSERVER_QA_RATINGS_LIVE ratings_on=%s stride=%d applied_season=%d freshness='%s' batches_applied=%d season=%d"
		% [
			str(rf_now.get("ratings_on", false)),
			int(rf_now.get("observer_rating_stride", 0)),
			int(rf_now.get("applied_season", -1)),
			str(rf_now.get("freshness_label", "")),
			applied_batches_seen.size(),
			int(rf_now.get("current_season", -1)),
		]
	)

	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	await _frames(6)
	print(
		"OBSERVER_QA_LAYOUT root=%s vp=%s ms=%s scale=%.2f locale=%s reduced_motion=%s"
		% [
			str(root.size),
			str(ms.get_viewport_rect().size),
			str(ms.size),
			root.content_scale_factor,
			ms.loc.active_locale() if ms.loc != null else "",
			str(reduced_motion),
		]
	)

	if res_tag == "720" and locale_code == "en" and reduced_motion:
		# Shot 10 (720p EN reduced_motion): Observer Mode HUD with reduced_motion enabled
		await _save_shot("obs-10-observer-720p-reduced-motion.png")

	elif res_tag == "720" and locale_code == "en":
		# Shot 1 (720p EN): Observer Map + Z1 ObserverClockBar + Z3 ObserverSpotlightStrip (1x4) + Z2 dock
		await _save_shot("obs-01-clock-and-spotlight-720p-en.png")

		# Shot 2 (720p EN): Watchlist Popover open clamped above Z4 with compact icon buttons & full names
		ms._toggle_observer_watchlist()
		await _save_shot("obs-02-watchlist-popover-720p-en.png")
		ms._toggle_observer_watchlist()
		await _frames(3)

		# Shot 3 (720p EN): 100% REAL SeasonPauseBanner produced by _collect_observer_auto_pause()
		if real_pause_banner.is_empty():
			_expand_watches_for_live_pause(session)
			for extra_i in 24:
				var sr2: Dictionary = session.observer_step("1x", all_ap, {})
				if bool(sr2.get("pause_triggered", false)):
					var pb2: Dictionary = Dictionary(sr2.get("pause_banner", {}))
					if not Array(pb2.get("rows", [])).is_empty():
						real_pause_banner = pb2
						break
		if real_pause_banner.is_empty():
			printerr("OBSERVER_QA_ERR no real auto-pause triggered within stepped seasons")
			ms._reap_shutdown_jobs(true)
			ms.free()
			session.shutdown()
			quit(1)
			return
		var trig_keys: Array[String] = []
		for row_v in Array(real_pause_banner.get("rows", [])):
			if row_v is Dictionary:
				trig_keys.append(str((row_v as Dictionary).get("trigger_key", "")))
		print(
			"OBSERVER_QA_REAL_PAUSE date='%s' rows=%d total=%d triggers=%s"
			% [
				str(real_pause_banner.get("date_label", "")),
				Array(real_pause_banner.get("rows", [])).size(),
				int(real_pause_banner.get("total_matches", 0)),
				str(trig_keys),
			]
		)
		ms._refresh()
		ms._sync_observer_chrome()
		ms._on_observer_auto_paused(real_pause_banner)
		await _save_shot("obs-03-pause-banner-720p-en.png")
		if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
			ms._season_pause_banner.call(&"hide_banner")
		ms._layout_observer_hud()
		await _frames(3)

		# Shot 8 (720p EN): GameMenu New Game separated Play Style (Mortal | Observer), mortal modes hidden
		ms._open_menu("new_game", ms._menu_button, false)
		ms._menu.set_start_mode("observer")
		ms._menu.fit_height(float(vp_size.y))
		await _save_shot("obs-08-game-menu-observer-720p-en.png")
		ms._menu.close_menu()
		await _frames(2)

	elif res_tag == "1080" and locale_code == "en":
		# Shot 1 (1080p EN): Observer Map + Z1 ObserverClockBar + Z3 ObserverSpotlightStrip (2x2 wide)
		await _save_shot("obs-01-clock-and-spotlight-1080p-en.png")

		# Shot 4 (1080p EN): WorldLegendsWindow (62% width, 1-row tabs, Newest-first Era Timeline, WCAG links)
		ms._toggle_world_legends(ms._observer_clock_bar, "eras")
		await _save_shot("obs-04-world-legends-1080p-en.png")
		ms._toggle_world_legends(ms._observer_clock_bar, "eras")
		await _frames(3)

		# Shot 5 (1080p EN): CharacterWindow Life Biography (collapsed Lineage Tree, Bio above fold, Watch + Follow)
		var bio_pid: String = _pick_richest_biography_npc(session, notable)
		ms._open_person(bio_pid, ms._map)
		await _save_shot("obs-05-character-bio-1080p-en.png")
		ms._win.close_panel()
		await _frames(3)

		# Shot 6 (1080p EN): RankingsWindow with 100% REAL ratings-ON standings & Rank Δ
		var best_rk: Dictionary = _pick_best_real_rankings_subject(session, gd)
		if int(best_rk.get("rows", 0)) <= 0:
			# Step up to 4 more seasons if a rating batch hasn't populated rows yet.
			for _extra_r in 4:
				session.observer_step("1x", {}, {})
				best_rk = _pick_best_real_rankings_subject(session, gd)
				if int(best_rk.get("rows", 0)) > 0:
					break
		var rk_subj: String = str(best_rk.get("subject", "1"))
		print(
			"OBSERVER_QA_REAL_RANKINGS subject='%s' rows=%d nonzero_deltas=%d"
			% [rk_subj, int(best_rk.get("rows", 0)), int(best_rk.get("nonzero_deltas", 0))]
		)
		ms._open_window("rankings", rk_subj, "", null)
		await _frames(3)
		var rk_win: RankingsWindow = ms._win.window("rankings") as RankingsWindow
		if rk_win == null or not bool(rk_win.view.get("on", false)) or Array(rk_win.view.get("rows", [])).is_empty():
			printerr("OBSERVER_QA_ERR live RankingsWindow has no real rows (on=%s)" % str(rk_win.view.get("on", false) if rk_win != null else false))
			ms._reap_shutdown_jobs(true)
			ms.free()
			session.shutdown()
			quit(1)
			return
		rk_win.sync_observer_from_session(session)
		await _save_shot("obs-06-rankings-observer-1080p-en.png")
		ms._win.close_panel()
		await _frames(3)

		# Shot 11 (1080p EN): Observer EconomyWindow showing continental spreads & World M, zero player-only buttons
		ms._open_window("economy", "", "", null)
		await _frames(3)
		var ew: EconomyWindow = ms._win.window("economy") as EconomyWindow
		if ew != null:
			ew.set_tab("arbitrage")
			await _frames(3)
		await _save_shot("obs-11-observer-economy-1080p-en.png")
		ms._win.close_panel()
		await _frames(2)

	elif res_tag == "720" and locale_code == "vi":
		# Shot 7 (720p VI): Observer Mode map in Vietnamese locale
		await _save_shot("obs-07-observer-map-720p-vi.png")

	elif res_tag == "720" and locale_code == Loc.PSEUDO_LOCALE:
		# Shot 9 (720p en_PSEUDO): +40% pseudo-locale expansion check
		if ms.loc == null or ms.loc.active_locale() != Loc.PSEUDO_LOCALE:
			printerr("OBSERVER_QA_ERR expected active_locale=en_PSEUDO, got '%s'" % (ms.loc.active_locale() if ms.loc != null else "null"))
			ms._reap_shutdown_jobs(true)
			ms.free()
			session.shutdown()
			quit(1)
			return
		await _save_shot("obs-09-observer-720p-en-pseudo.png")

	# Clean shutdown: stop observer clock, cancel/join TurnController, free MapScreen, shutdown session.
	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if ms.get_parent() != null:
		ms.get_parent().remove_child(ms)
	ms.free()
	session.shutdown()
	await _frames(2)
	print("OBSERVER_QA_DONE res=%s locale=%s reduced_motion=%s" % [res_tag, locale_code, str(reduced_motion)])
	quit(0)
