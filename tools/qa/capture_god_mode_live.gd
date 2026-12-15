extends SceneTree
## Phase 2 Run-and-Observe Visual Evidence Capture (`EPIC-OG-02` Story 2.3 / `AC-OG-18`, `AC-OG-25`).
##
## 100% REAL (unmocked, ratings-ON, real button-driven decrees & organically earned Journal milestones)
## live visual evidence capture for God Mode (`Thiên Đạo`), Surface 1.3 Consent Modal,
## `POSSESSED_SANDBOX` 720p arbitration (including `MusicPlayer` & `Z6` footer bounds),
## 5-tab `GodModeDrawer`, isolated `ObserverJournalWindow`, `NewsWindow` `[Divine]` filter,
## `en_PSEUDO` (+40%), and `reduced_motion = true` static `2 px` gold rim outline on real button commit.
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_god_mode_live.gd -- --res=720 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_god_mode_live.gd -- --res=720 --locale=vi
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_god_mode_live.gd -- --res=1080 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_god_mode_live.gd -- --res=1080 --locale=vi
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_god_mode_live.gd -- --res=720 --locale=en_PSEUDO
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720 --path . -s res://tools/qa/capture_god_mode_live.gd -- --res=720 --locale=en --reduced-motion=1

const OUT_DIR := "res://production/qa/evidence/god-mode"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const TMP_JOURNAL_FILE := "user://qa_god_mode_capture_journal_tmp.json"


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


func _wait_ms_idle(ms: Control, max_frames: int = 1200) -> bool:
	var waited: int = 0
	var settle: int = 0
	while ms != null and is_instance_valid(ms) and waited < max_frames:
		var busy_now: bool = (
			ms._job_busy()
			or bool(ms._consent_modal_saving)
			or (ms._job != null and ms._job.is_running())
		)
		if busy_now:
			settle = 0
		else:
			settle += 1
			if settle >= 4:
				return true
		await _frames(1)
		waited += 1
	return ms != null and is_instance_valid(ms) and not ms._job_busy()


func _wait_ms_op_done_fast(ms: Control, max_frames: int = 1200) -> bool:
	var waited: int = 0
	while ms != null and is_instance_valid(ms) and waited < max_frames:
		var busy_now: bool = (
			ms._job_busy()
			or bool(ms._consent_modal_saving)
			or (ms._job != null and ms._job.is_running())
		)
		if not busy_now:
			return true
		await _frames(1)
		waited += 1
	return ms != null and is_instance_valid(ms) and not ms._job_busy()


func _cleanup_divine_checkpoints(ms: Control) -> void:
	if ms == null or not is_instance_valid(ms):
		return
	var saves_dir: String = ms._saves_dir()
	var store := SaveStore.new(saves_dir)
	var meta_store := SaveStore.new(saves_dir.path_join("meta"))
	for slot in store.list_slots():
		if str(slot).begins_with("divine_cp_"):
			store.delete(str(slot))
			meta_store.delete(str(slot))


func _save_shot(filename: String, settle_frames: int = 6) -> void:
	if settle_frames > 0:
		await _frames(settle_frames)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print(
		"GOD_QA_SHOT %s -> %s (%dx%d, err=%d)"
		% [filename, abs_out, img.get_width(), img.get_height(), int(err)]
	)


func _everything_auto_pause_prefs() -> Dictionary:
	var prefs: Dictionary = {"spoiler_safe_duels": true}
	for k in ObserverWatchlistPopover.CANONICAL_TRIGGER_KEYS:
		prefs[k] = true
	return prefs


func _pick_notable_npcs(session: GameSession, limit: int = 16) -> Array[Dictionary]:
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


func _pick_underdog_npc(session: GameSession, exclude_ids: Array[String]) -> String:
	var best_id: String = ""
	var best_realm: int = 99
	for raw_p in session.db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", "")).strip_edges()
		if pid == "" or exclude_ids.has(pid):
			continue
		var ri: int = int(p.get("realm_index", 99))
		if ri >= 0 and ri <= 1 and ri < best_realm:
			best_realm = ri
			best_id = pid
			if ri == 0:
				break
	return best_id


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


func _find_settled_place(session: GameSession, fallback_place: String) -> String:
	for pl_v in GameQuery.known_places(session):
		if pl_v is Dictionary:
			var pl: Dictionary = pl_v as Dictionary
			var pl_id: String = str(pl.get("id", "")).strip_edges()
			var kind: String = str(pl.get("kind", "")).strip_edges()
			if pl_id != "" and kind in ["city", "sect_hall", "town", "market", "village"]:
				return pl_id
	for pl_v2 in GameQuery.known_places(session):
		if pl_v2 is Dictionary:
			var pl_id2: String = str((pl_v2 as Dictionary).get("id", "")).strip_edges()
			if pl_id2 != "":
				return pl_id2
	return fallback_place


func _collect_live_pause_banner(session: GameSession, target_steps: int) -> Dictionary:
	var all_ap: Dictionary = _everything_auto_pause_prefs()
	var real_pause_banner: Dictionary = {}
	for _step_i in target_steps:
		var sr: Dictionary = session.observer_step("1x", all_ap, {})
		if bool(sr.get("pause_triggered", false)):
			var pb: Dictionary = Dictionary(sr.get("pause_banner", {}))
			var pb_rows: Array = Array(pb.get("rows", []))
			if not pb_rows.is_empty():
				if real_pause_banner.is_empty() or pb_rows.size() > Array(real_pause_banner.get("rows", [])).size():
					real_pause_banner = pb
	if real_pause_banner.is_empty():
		_expand_watches_for_live_pause(session)
		for _extra_i in 24:
			var sr2: Dictionary = session.observer_step("1x", all_ap, {})
			if bool(sr2.get("pause_triggered", false)):
				var pb2: Dictionary = Dictionary(sr2.get("pause_banner", {}))
				if not Array(pb2.get("rows", [])).is_empty():
					real_pause_banner = pb2
					break
	return real_pause_banner


func _fmt_rect(r: Rect2) -> String:
	return "(x=%.1f, y=%.1f, w=%.1f, h=%.1f, end_x=%.1f, end_y=%.1f)" % [
		r.position.x, r.position.y, r.size.x, r.size.y, r.end.x, r.end.y
	]


## Enacts grant_stones strictly via GodModeDrawer's real BtnGrantStones button -> MapScreen handler.
func _enact_grant_stones_via_button(
	ms: Control, pid: String, amount: int, accept_consent: bool, fast_wait: bool = false
) -> bool:
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		printerr("GOD_QA_ERR GodModeDrawer is null")
		return false
	drawer._target_npc_id = pid
	drawer._stones_amount = amount
	drawer._fold_states["sculpt_stones"] = false
	ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", pid)
	drawer._stones_amount = amount
	drawer._rebuild_active_tab()
	await _frames(3)
	var btn_grant: Button = drawer.find_child("BtnGrantStones", true, false) as Button
	if btn_grant == null or btn_grant.disabled:
		printerr("GOD_QA_ERR BtnGrantStones missing or disabled for pid=%s" % pid)
		return false
	btn_grant.pressed.emit()
	if accept_consent:
		await _frames(3)
		if not ms._is_sandbox_consent_open() or ms._sandbox_consent_accept_btn == null:
			printerr("GOD_QA_ERR SandboxConsentModal did not open on BtnGrantStones in OBSERVER_READONLY")
			return false
		ms._sandbox_consent_accept_btn.pressed.emit()
		await _wait_ms_idle(ms)
	elif fast_wait:
		await _frames(1)
		await _wait_ms_op_done_fast(ms)
	else:
		await _wait_ms_idle(ms)
	return true


## Enacts shift_land_qi strictly via GodModeDrawer's real BtnApplyQi button -> MapScreen handler.
func _enact_shift_land_qi_via_button(
	ms: Control, place_id: String, qi_mult: float, accept_consent: bool = false
) -> bool:
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		printerr("GOD_QA_ERR GodModeDrawer is null")
		return false
	drawer._target_place_id = place_id
	drawer._qi_mult = qi_mult
	drawer._fold_states["world_qi"] = false
	ms._open_god_drawer(_GodModeDrawer.TAB_WORLD, "place", place_id)
	drawer._qi_mult = qi_mult
	drawer._rebuild_active_tab()
	await _frames(3)
	var btn_qi: Button = drawer.find_child("BtnApplyQi", true, false) as Button
	if btn_qi == null or btn_qi.disabled:
		printerr("GOD_QA_ERR BtnApplyQi missing or disabled for place=%s" % place_id)
		return false
	btn_qi.pressed.emit()
	if accept_consent:
		await _frames(3)
		if not ms._is_sandbox_consent_open() or ms._sandbox_consent_accept_btn == null:
			printerr("GOD_QA_ERR SandboxConsentModal did not open on BtnApplyQi in OBSERVER_READONLY")
			return false
		ms._sandbox_consent_accept_btn.pressed.emit()
		await _wait_ms_idle(ms)
	else:
		await _wait_ms_idle(ms)
	return true


## Enacts non-lethal force_duel strictly via GodModeDrawer's real BtnLaunchDuel button -> MapScreen handler,
## then closes the auto-launched spectator replay screen cleanly.
func _enact_force_duel_via_button(ms: Control, a_id: String, b_id: String) -> bool:
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		printerr("GOD_QA_ERR GodModeDrawer is null")
		return false
	drawer._fighter_a_id = a_id
	drawer._fighter_b_id = b_id
	drawer._duel_lethal = false
	drawer._fold_states["weave_duel"] = false
	ms._open_god_drawer(_GodModeDrawer.TAB_WEAVE, "npc", a_id)
	drawer._fighter_a_id = a_id
	drawer._fighter_b_id = b_id
	drawer._duel_lethal = false
	drawer._rebuild_active_tab()
	await _frames(3)
	var btn_duel: Button = drawer.find_child("BtnLaunchDuel", true, false) as Button
	if btn_duel == null or btn_duel.disabled:
		printerr("GOD_QA_ERR BtnLaunchDuel missing or disabled for %s vs %s" % [a_id, b_id])
		return false
	btn_duel.pressed.emit()
	await _wait_ms_idle(ms)
	if ms._fight != null and ms._fight.visible:
		ms._fight.close_screen()
		await _wait_ms_idle(ms)
	return true


## Enacts possess_npc strictly via GodModeDrawer's real BtnPossessCultivator -> BtnConfirmCommit buttons.
func _enact_possess_via_button(ms: Control, pid: String) -> bool:
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		printerr("GOD_QA_ERR GodModeDrawer is null")
		return false
	ms._open_god_drawer(_GodModeDrawer.TAB_INCARNATE, "npc", pid)
	await _frames(3)
	var btn_poss: Button = drawer.find_child("BtnPossessCultivator", true, false) as Button
	if btn_poss == null or btn_poss.disabled:
		printerr("GOD_QA_ERR BtnPossessCultivator missing or disabled for pid=%s" % pid)
		return false
	btn_poss.pressed.emit()
	await _frames(2)
	var btn_confirm: Button = drawer.find_child("BtnConfirmCommit", true, false) as Button
	if btn_confirm == null or btn_confirm.disabled:
		printerr("GOD_QA_ERR BtnConfirmCommit missing or disabled for possess pid=%s" % pid)
		return false
	btn_confirm.pressed.emit()
	await _wait_ms_idle(ms)
	return ms.session.session_mode() == "POSSESSED_SANDBOX"


func _audit_and_print_arbitration_rects(ms: Control, tag: String, vp_size: Vector2) -> int:
	var zones: Array = []
	var add_zone := func(zname: String, ctl: Control) -> void:
		if ctl != null and is_instance_valid(ctl) and ctl.is_visible_in_tree():
			var r: Rect2 = ctl.get_global_rect()
			zones.append([zname, r])
			print("GOD_QA_RECT [%s] %s = %s" % [tag, zname, _fmt_rect(r)])
		else:
			print("GOD_QA_RECT [%s] %s = HIDDEN" % [tag, zname])

	add_zone.call("Z1", ms._z1)
	add_zone.call("Z1_Cartouche", ms._cartouche)
	add_zone.call("Z1SandboxMenuBtn", ms._z1_sandbox_menu_btn)
	add_zone.call("ObserverClockBar", ms._observer_clock_bar)
	add_zone.call("MusicPlayer", ms._music_player)
	add_zone.call("Z1a_PauseBanner", ms._season_pause_banner)
	add_zone.call("Z2", ms._z2_box)
	add_zone.call("Z3", ms._z3)
	add_zone.call("Z4", ms._z4)
	add_zone.call("Z5", ms._z5)
	if ms._win != null and ms._win.is_visible_in_tree():
		add_zone.call("Z6_WindowHost", ms._win)
	elif ms._world_legends_win != null and ms._world_legends_win.is_visible_in_tree():
		add_zone.call("Z6_WorldLegends", ms._world_legends_win)
	add_zone.call("GodModeDrawer", ms._god_drawer)

	# Print Z1 Option A compact fold & Z2 1-col slim rail diagnostics
	var bp_w: float = ms._box_power.get_global_rect().size.x if (ms._box_power != null and ms._box_power.is_visible_in_tree()) else -1.0
	var br_w: float = ms._box_renown.get_global_rect().size.x if (ms._box_renown != null and ms._box_renown.is_visible_in_tree()) else -1.0
	var sb_r: Rect2 = ms._z1_sandbox_menu_btn.get_global_rect() if (ms._z1_sandbox_menu_btn != null and ms._z1_sandbox_menu_btn.is_visible_in_tree()) else Rect2()
	var menu_r: Rect2 = ms._menu_button.get_global_rect() if (ms._menu_button != null and ms._menu_button.is_visible_in_tree()) else Rect2()
	var z2_cols: int = ms._z2_box.columns if ms._z2_box != null else -1
	var z2_sep: int = ms._z2_box.get_theme_constant(&"v_separation") if ms._z2_box != null else -1
	var z2_btn_h: float = -1.0
	for k in ms._win_buttons:
		var wb: Button = ms._win_buttons[k] as Button
		if wb != null and wb.visible and wb.is_visible_in_tree():
			z2_btn_h = wb.size.y
			break
	print(
		"GOD_QA_Z1_Z2_CHECK [%s] vp=%s box_power_w=%.1f box_renown_w=%.1f sandbox_btn=%s menu_end_x=%.1f z2_cols=%d z2_btn_h=%.1f z2_sep=%d"
		% [tag, str(vp_size), bp_w, br_w, _fmt_rect(sb_r), menu_r.end.x, z2_cols, z2_btn_h, z2_sep]
	)
	if ms._z1_bar != null and is_instance_valid(ms._z1_bar) and ms._z1_bar.is_visible_in_tree():
		var bar_vis: Array = []
		for ch in ms._z1_bar.get_children():
			if ch is Control:
				var c := ch as Control
				if c.visible and c.is_visible_in_tree() and c.size.x > 0.5 and c.size.y > 0.5 and c.get_class() != "Control":
					bar_vis.append([c.name, c.get_global_rect()])
		for bi in bar_vis.size():
			var bna: String = str(bar_vis[bi][0])
			var bra: Rect2 = bar_vis[bi][1] as Rect2
			for bj in range(bi + 1, bar_vis.size()):
				var bnb: String = str(bar_vis[bj][0])
				var brb: Rect2 = bar_vis[bj][1] as Rect2
				var binter: Rect2 = bra.intersection(brb)
				if binter.size.x > 0.5 and binter.size.y > 0.5:
					print("GOD_QA_Z1BAR_OVERLAP [%s] %s vs %s -> overlap=(%.1f x %.1f px) a=%s b=%s" % [tag, bna, bnb, binter.size.x, binter.size.y, _fmt_rect(bra), _fmt_rect(brb)])

	var topbar_children := ["Z1_Cartouche", "Z1SandboxMenuBtn", "ObserverClockBar", "MusicPlayer"]
	var overlap_count: int = 0
	var checked_pairs: int = 0
	for i in zones.size():
		var na: String = str(zones[i][0])
		var ra: Rect2 = zones[i][1] as Rect2
		for j in range(i + 1, zones.size()):
			var nb: String = str(zones[j][0])
			var rb: Rect2 = zones[j][1] as Rect2
			# Z1 is the full-width topbar backdrop hosting Z1_Cartouche, Z1SandboxMenuBtn, ObserverClockBar, and docked MusicPlayer.
			if (na == "Z1" and topbar_children.has(nb)) or (nb == "Z1" and topbar_children.has(na)):
				continue
			checked_pairs += 1
			var inter: Rect2 = ra.intersection(rb)
			var ox: float = maxf(0.0, inter.size.x)
			var oy: float = maxf(0.0, inter.size.y)
			var is_ov: bool = ox > 0.5 and oy > 0.5
			if is_ov:
				overlap_count += 1
				print(
					"GOD_QA_OVERLAP_FAIL [%s] %s vs %s -> overlap=(%.1f x %.1f px) inter=%s"
					% [tag, na, nb, ox, oy, _fmt_rect(inter)]
				)

	# Verify Z6 CharacterWindow footer buttons strictly inside Z6 bounds
	if ms._win != null and ms._win.is_visible_in_tree() and ms._win.current_kind() == "character":
		var z6r: Rect2 = ms._win.get_global_rect()
		var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
		if cw != null and is_instance_valid(cw):
			var footer_ok: bool = true
			for fname in ["ObserverFollowBtn", "ObserverWatchBtn", "ObserverInterveneBtn", "ObserverPossessBtn"]:
				var fb: Control = cw.find_child(fname, true, false) as Control
				if fb == null or not fb.is_visible_in_tree():
					print("GOD_QA_Z6_FOOTER_FAIL [%s] %s = MISSING/HIDDEN" % [tag, fname])
					footer_ok = false
					overlap_count += 1
				else:
					var fbr: Rect2 = fb.get_global_rect()
					var inside: bool = (
						fbr.position.x >= z6r.position.x - 1.0
						and fbr.position.y >= z6r.position.y - 1.0
						and fbr.end.x <= z6r.end.x + 1.0
						and fbr.end.y <= z6r.end.y + 1.0
					)
					print("GOD_QA_Z6_FOOTER [%s] %s = %s inside_z6=%s" % [tag, fname, _fmt_rect(fbr), str(inside)])
					if not inside:
						footer_ok = false
						overlap_count += 1
			print("GOD_QA_Z6_FOOTER_SUMMARY [%s] all_inside_z6=%s" % [tag, str(footer_ok)])

	print("GOD_QA_OVERLAP_SUMMARY [%s] zones=%d checked_pairs=%d overlapping_pairs=%d" % [tag, zones.size(), checked_pairs, overlap_count])
	return overlap_count


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "720").strip_edges().to_lower()
	var locale_code: String = _normalize_locale(_arg_value("--locale=", "en"))
	var reduced_motion: bool = _has_flag("--reduced-motion")
	var seed_v: int = int(_arg_value("--seed=", "19"))
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	# Remove any leftover temporary QA journal file before starting
	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("GOD_QA_ERR GameData load errors: %s" % str(gd.registry.errors if (gd != null and gd.registry != null) else ["null GameData"]))
		quit(1)
		return
	gd.freeze()

	var session := GameSession.new(gd, null)
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
	if not bool(boot_r.get("ok", false)) or not session.is_observer_mode():
		printerr("GOD_QA_ERR failed to boot Observer session: %s" % str(boot_r))
		session.shutdown()
		quit(1)
		return

	# Watch 4 notable living cultivators and 1 Great Sect
	var notable: Array[Dictionary] = _pick_notable_npcs(session, 16)
	var npc_a: String = str(notable[0].get("id", "")) if notable.size() >= 1 else ""
	var npc_b: String = str(notable[1].get("id", "")) if notable.size() >= 2 else ""
	var possess_pid: String = str(notable[2].get("id", "")) if notable.size() >= 3 else npc_b
	var underdog_pid: String = _pick_underdog_npc(session, [npc_a, npc_b, possess_pid])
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
	var fallback_pl: String = str(notable[0].get("location_id", "")) if not notable.is_empty() else ""
	var target_place_id: String = _find_settled_place(session, fallback_pl)

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	var ms_args: PackedStringArray = [
		"--windowed-run",
		"--locale=" + locale_code,
		"--observer-journal-file=" + TMP_JOURNAL_FILE,
	]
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

	# Step real world-only seasons with ratings ON so standings & real auto-pause banners exist
	var need_pause_banner: bool = (res_tag == "720" and (locale_code == "en" or locale_code == "vi") and not reduced_motion)
	var step_count: int = 6 if (res_tag == "1080" and locale_code == "en") else 2
	var real_pause_banner: Dictionary = {}
	if need_pause_banner:
		real_pause_banner = _collect_live_pause_banner(session, 4)
	else:
		for _si in step_count:
			session.observer_step("1x", {}, {})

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
		"GOD_QA_LAYOUT root=%s vp=%s ms=%s scale=%.2f locale=%s reduced_motion=%s"
		% [
			str(root.size),
			str(ms.get_viewport_rect().size),
			str(ms.size),
			root.content_scale_factor,
			ms.loc.active_locale() if ms.loc != null else "",
			str(reduced_motion),
		]
	)

	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer

	# --- 720p EN (non-reduced-motion): god-01, god-09, god-02 ---
	if res_tag == "720" and locale_code == "en" and not reduced_motion:
		# Shot 1: god-01-consent-modal-720p-en.png
		# Open read-only GodModeDrawer in OBSERVER_READONLY and click real BtnGrantStones to trigger SandboxConsentModal
		drawer._target_npc_id = npc_a
		drawer._stones_amount = 10000
		drawer._fold_states["sculpt_stones"] = false
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
		drawer._stones_amount = 10000
		drawer._rebuild_active_tab()
		await _frames(3)
		var btn_grant_ro: Button = drawer.find_child("BtnGrantStones", true, false) as Button
		if btn_grant_ro != null:
			btn_grant_ro.pressed.emit()
		await _frames(4)
		if ms._sandbox_consent_modal != null and is_instance_valid(ms._sandbox_consent_modal):
			var mr: Rect2 = ms._sandbox_consent_modal.get_global_rect()
			print("GOD_QA_RECT [god-01] SandboxConsentModal = %s (max_h=%.1f)" % [_fmt_rect(mr), vp_size.y - 24.0])
		else:
			printerr("GOD_QA_ERR SandboxConsentModal did not open in god-01")
		await _save_shot("god-01-consent-modal-720p-en.png")

		# Accept consent via real BtnConsentAccept -> enables sandbox AND runs pending grant_stones decree!
		if ms._sandbox_consent_accept_btn != null and is_instance_valid(ms._sandbox_consent_accept_btn):
			ms._sandbox_consent_accept_btn.pressed.emit()
			await _wait_ms_idle(ms)
		print("GOD_QA_CONSENT_ACCEPTED sandbox=%s iv_count=%d" % [str(session.is_sandbox_mode()), int(session.observer_state().get("intervention_count", 0))])

		# Enact real button-driven decrees to organically earn Journal milestones:
		# - grant_stones on underdog (realm <= 1) -> anointed_underdog
		# - shift_land_qi -> shifted_dragon_vein
		# - force_duel -> spectated_duel (via auto-launched spectator replay)
		if underdog_pid != "":
			await _enact_grant_stones_via_button(ms, underdog_pid, 10000, false)
		await _enact_shift_land_qi_via_button(ms, target_place_id, 3.0, false)
		await _enact_force_duel_via_button(ms, npc_a, npc_b)
		print("GOD_QA_OPS_720_EN iv_count=%d reply=%s" % [int(session.observer_state().get("intervention_count", 0)), drawer._reply_lbl.text if drawer._reply_lbl != null else ""])

		# Shot 9: god-09-journal-window-720p-en.png (Opened via real drawer [Journal] button, organically earned milestones)
		if drawer._btn_journal != null:
			drawer._btn_journal.pressed.emit()
		else:
			ms._on_god_drawer_open_journal_requested()
		await _frames(4)
		if ms._journal_win != null and ms._journal_win.is_visible_in_tree():
			var jr: Rect2 = ms._journal_win.get_global_rect()
			var fb_c: Control = ms._journal_win.find_child("FooterBar", true, false) as Control
			var bc_c: Control = ms._journal_win.find_child("BtnCloseFooter", true, false) as Control
			var fb_r: Rect2 = fb_c.get_global_rect() if fb_c != null else Rect2()
			var bc_r: Rect2 = bc_c.get_global_rect() if bc_c != null else Rect2()
			var unlocked_ids: Array[String] = []
			var jstore: Object = ms._ensure_journal_store()
			if jstore != null and jstore.has_method(&"list_catalog"):
				for item in Array(jstore.call(&"list_catalog")):
					if item is Dictionary and bool((item as Dictionary).get("unlocked", false)):
						unlocked_ids.append(str((item as Dictionary).get("id", "")))
			print(
				"GOD_QA_RECT [god-09] ObserverJournalWindow = %s FooterBar = %s BtnCloseFooter = %s unlocked(%d)=%s"
				% [_fmt_rect(jr), _fmt_rect(fb_r), _fmt_rect(bc_r), unlocked_ids.size(), str(unlocked_ids)]
			)
		await _save_shot("god-09-journal-window-720p-en.png")
		if ms._journal_win != null and ms._journal_win._btn_close_footer != null:
			ms._journal_win._btn_close_footer.pressed.emit()
		elif ms._journal_win != null:
			ms._journal_win.close_dialog()
		await _frames(3)

		# Shot 2: god-02-topbar-720p-arbitration-en.png (Button-driven possess into POSSESSED_SANDBOX 720p arbitration)
		var poss_ok_en: bool = await _enact_possess_via_button(ms, possess_pid)
		print("GOD_QA_POSSESS_EN ok=%s mode=%s" % [str(poss_ok_en), session.session_mode()])
		ms._open_person(npc_a, ms._map)
		await _frames(2)
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
		await _frames(2)
		ms._sync_observer_chrome()
		ms._layout_right_rail()
		ms._layout_observer_hud()
		ms._layout_bottom_toolbar()
		if not real_pause_banner.is_empty():
			ms._on_observer_auto_paused(real_pause_banner)
		await _frames(4)
		_audit_and_print_arbitration_rects(ms, "god-02-en", vp_size)
		await _save_shot("god-02-topbar-720p-arbitration-en.png", 4)

	# --- 720p VI: god-03 ---
	elif res_tag == "720" and locale_code == "vi":
		await _enact_grant_stones_via_button(ms, npc_a, 10000, true)
		await _enact_shift_land_qi_via_button(ms, target_place_id, 3.0, false)
		var poss_ok_vi: bool = await _enact_possess_via_button(ms, possess_pid)
		print("GOD_QA_POSSESS_VI ok=%s mode=%s" % [str(poss_ok_vi), session.session_mode()])
		ms._open_person(npc_a, ms._map)
		await _frames(2)
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
		await _frames(2)
		ms._sync_observer_chrome()
		ms._layout_right_rail()
		ms._layout_observer_hud()
		ms._layout_bottom_toolbar()
		if not real_pause_banner.is_empty():
			ms._on_observer_auto_paused(real_pause_banner)
		await _frames(4)
		_audit_and_print_arbitration_rects(ms, "god-03-vi", vp_size)
		await _save_shot("god-03-topbar-720p-arbitration-vi.png", 4)

	# --- 1080p EN: god-04, god-05, god-07, god-08, god-10 ---
	elif res_tag == "1080" and locale_code == "en":
		await _enact_grant_stones_via_button(ms, npc_a, 10000, true)
		await _enact_shift_land_qi_via_button(ms, target_place_id, 3.0, false)
		await _enact_force_duel_via_button(ms, npc_a, npc_b)
		print("GOD_QA_OPS_1080_EN iv_count=%d reply=%s" % [int(session.observer_state().get("intervention_count", 0)), drawer._reply_lbl.text if drawer._reply_lbl != null else ""])

		drawer._target_npc_id = npc_a
		drawer._fighter_a_id = npc_a
		drawer._fighter_b_id = npc_b
		drawer._target_place_id = target_place_id
		drawer._sect_a_id = watched_sect
		drawer._stones_amount = 10000
		drawer._qi_mult = 3.0

		# Shot 4: god-04-drawer-sculpt-1080p-en.png
		drawer._fold_states["sculpt_stones"] = false
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
		drawer._stones_amount = 10000
		drawer._rebuild_active_tab()
		await _frames(3)
		print("GOD_QA_RECT [god-04] GodModeDrawer = %s reply=%s" % [_fmt_rect(drawer.get_global_rect()), drawer._reply_lbl.text if drawer._reply_lbl != null else ""])
		await _save_shot("god-04-drawer-sculpt-1080p-en.png")

		# Shot 5: god-05-drawer-weave-duel-odds-1080p-en.png
		drawer._fighter_a_id = npc_a
		drawer._fighter_b_id = npc_b
		drawer._fold_states["weave_duel"] = false
		drawer._tab_buttons[_GodModeDrawer.TAB_WEAVE].pressed.emit()
		await _frames(3)
		print("GOD_QA_RECT [god-05] GodModeDrawer = %s" % _fmt_rect(drawer.get_global_rect()))
		await _save_shot("god-05-drawer-weave-duel-odds-1080p-en.png")

		# Shot 7: god-07-drawer-incarnate-compare-1080p-en.png
		drawer._target_npc_id = npc_a
		drawer._tab_buttons[_GodModeDrawer.TAB_INCARNATE].pressed.emit()
		await _frames(3)
		var hcard: Control = drawer.find_child("HostComparisonCard", true, false) as Control
		print("GOD_QA_RECT [god-07] GodModeDrawer = %s HostComparisonCard = %s" % [_fmt_rect(drawer.get_global_rect()), _fmt_rect(hcard.get_global_rect()) if hcard != null else "MISSING"])
		await _save_shot("god-07-drawer-incarnate-compare-1080p-en.png")

		# Shot 8: god-08-drawer-ripples-1080p-en.png (with expanded downstream ripple)
		drawer._tab_buttons[_GodModeDrawer.TAB_RIPPLES].pressed.emit()
		await _frames(3)
		for b_node in drawer.find_children("BtnRipplesExpand_*", "Button", true, false):
			if b_node is Button and (b_node as Button).is_visible_in_tree():
				(b_node as Button).pressed.emit()
				break
		await _frames(3)
		var view_links: Array[Node] = drawer.find_children("BtnViewTarget_*", "Button", true, false)
		var filt_btn: Control = drawer.find_child("BtnRipplesFilter", true, false) as Control
		print(
			"GOD_QA_RECT [god-08] GodModeDrawer = %s view_links=%d filter_btn=%s"
			% [_fmt_rect(drawer.get_global_rect()), view_links.size(), _fmt_rect(filt_btn.get_global_rect()) if filt_btn != null else "MISSING"]
		)
		await _save_shot("god-08-drawer-ripples-1080p-en.png")

		# Shot 10: god-10-news-divine-filter-1080p-en.png (NewsWindow with sandbox-only [Divine] filter active)
		ms._close_god_drawer()
		await _frames(2)
		ms._open_window("news", "", "", null)
		await _frames(3)
		var nw: NewsWindow = ms._win.window("news") as NewsWindow
		if nw != null:
			var div_btn: Button = nw.find_child("Filter_divine", true, false) as Button
			if div_btn != null:
				div_btn.pressed.emit()
			else:
				printerr("GOD_QA_ERR Filter_divine not found in NewsWindow")
		await _frames(3)
		print("GOD_QA_RECT [god-10] Z6_NewsWindow = %s" % _fmt_rect(ms._win.get_global_rect()))
		await _save_shot("god-10-news-divine-filter-1080p-en.png")
		ms._win.close_panel()
		await _frames(2)

	# --- 1080p VI: god-06 ---
	elif res_tag == "1080" and locale_code == "vi":
		# Real button-driven shift_land_qi in Vietnamese -> localized VI Reply Strip + [Thiên Đạo] vs [Tự Do] pills + resolved {eff}
		await _enact_shift_land_qi_via_button(ms, target_place_id, 3.0, true)
		drawer._target_place_id = target_place_id
		drawer._sect_a_id = watched_sect
		drawer._qi_mult = 3.0
		drawer._fold_states["world_qi"] = false
		drawer._rebuild_active_tab()
		await _frames(3)
		print(
			"GOD_QA_RECT [god-06] GodModeDrawer = %s reply=%s"
			% [_fmt_rect(drawer.get_global_rect()), drawer._reply_lbl.text if drawer._reply_lbl != null else ""]
		)
		await _save_shot("god-06-drawer-world-qi-1080p-vi.png")

	# --- 720p en_PSEUDO: god-11 ---
	elif res_tag == "720" and locale_code == Loc.PSEUDO_LOCALE:
		if ms.loc == null or ms.loc.active_locale() != Loc.PSEUDO_LOCALE:
			printerr("GOD_QA_ERR expected active_locale=en_PSEUDO, got '%s'" % (ms.loc.active_locale() if ms.loc != null else "null"))
			ms._reap_shutdown_jobs(true)
			ms.free()
			session.shutdown()
			quit(1)
			return
		# Real button-driven grant_stones in en_PSEUDO -> genuine pseudo-localized Reply Strip
		await _enact_grant_stones_via_button(ms, npc_a, 10000, true)
		drawer._target_npc_id = npc_a
		drawer._fold_states["sculpt_stones"] = false
		drawer._rebuild_active_tab()
		await _frames(3)
		var dr_ps: Rect2 = drawer.get_global_rect()
		var z2_ps: Rect2 = ms._z2_box.get_global_rect() if (ms._z2_box != null and ms._z2_box.is_visible_in_tree()) else Rect2()
		var inter_ps: Rect2 = dr_ps.intersection(z2_ps)
		print(
			"GOD_QA_RECT [god-11] GodModeDrawer = %s Z2 = %s overlap=(%.1f x %.1f px) reply=%s"
			% [_fmt_rect(dr_ps), _fmt_rect(z2_ps), maxf(0.0, inter_ps.size.x), maxf(0.0, inter_ps.size.y), drawer._reply_lbl.text if drawer._reply_lbl != null else ""]
		)
		await _save_shot("god-11-drawer-pseudo-720p.png")

	# --- 720p EN reduced_motion: god-12 ---
	elif res_tag == "720" and locale_code == "en" and reduced_motion:
		# First enter sandbox via real consent + grant_stones
		await _enact_grant_stones_via_button(ms, npc_a, 10000, true)
		# Wait briefly for any first-commit VFX to finish, then trigger a fresh REAL BtnGrantStones commit
		# so MapScreen._on_god_mode_op_done genuinely spawns the 800 ms static 2 px #C9A25A gold rim + real localized Reply Strip!
		await _frames(60)
		await _enact_grant_stones_via_button(ms, npc_a, 10000, false, true)
		var rip_node: Node = ms._god_drawer.get_node_or_null(NonCombatVfxFx.NAME_DIVINE_RIPPLE)
		var sb_w: int = -1
		var is_rm_meta: bool = false
		if rip_node is Panel:
			var sb: StyleBox = (rip_node as Panel).get_theme_stylebox(&"panel")
			if sb is StyleBoxFlat:
				sb_w = (sb as StyleBoxFlat).border_width_left
			is_rm_meta = bool(rip_node.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, false))
		print(
			"GOD_QA_REDUCED_RIPPLE node=%s border_px=%d reduced_meta=%s reply=%s"
			% [str(rip_node != null), sb_w, str(is_rm_meta), drawer._reply_lbl.text if drawer._reply_lbl != null else ""]
		)
		# Capture immediately (1 frame << 800 ms duration) so the genuine static 2 px gold rim is clearly rendered
		await _save_shot("god-12-reduced-motion-ripple-720p.png", 1)

	# Clean shutdown
	_cleanup_divine_checkpoints(ms)
	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if ms.get_parent() != null:
		ms.get_parent().remove_child(ms)
	ms.free()
	session.shutdown()
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)
	await _frames(2)
	print("GOD_QA_DONE res=%s locale=%s reduced_motion=%s" % [res_tag, locale_code, str(reduced_motion)])
	quit(0)
