extends SceneTree
## 70/150-Year Live Scripted World Verification Probe (Years 1200 -> 1200+years, seed 101).
##
## Verifies:
## 1. All due world_scripted_events.json events fire cleanly across N years with 0 errors.
## 2. Young Seeds (16) AND Existing Young Cast (18) advance realms and switch PortraitPicker.key_for
##    from <key> -> <key>__p1 -> <key>__p2.
## 3. Macro economy conservation (|gap|_max, d_scale_in_band, 0 collapsing great sects).
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/design/world/probe_scripted_world_70y.gd
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/design/world/probe_scripted_world_70y.gd -- --years=150

const _WorldSim := preload("res://tools/balance/world_sim.gd")

const YOUNG_SEED_KEYS := [
	"bach_ngung_lo",
	"tham_chieu_anh",
	"khuong_truc_kiem",
	"do_thanh_tieu",
	"trieu_xich_ha",
	"han_truy_phong",
	"chuong_vu_cam",
	"sam_man_dang",
	"lac_dong_minh",
	"du_nguyet_giam",
	"vuong_kim_tri",
	"diep_suong_ngai",
	"phan_kinh_dao",
	"cu_van_do",
	"ninh_da_dang",
	"dinh_pha_son",
]

const EXISTING_YOUNG_KEYS := [
	"ho_tieu_dam",
	"sa_kinh_nhi",
	"to_mo_van",
	"do_tieu_lien",
	"ta_quy_yen",
	"ly_khe_thu",
	"kha_thanh_mieu",
	"du_chuc_nhi",
	"banh_tieu_dien",
	"nguy_minh_giam",
	"doan_thuong_hi",
	"mac_kinh_trap",
	"nhieu_ha_loi",
	"chau_tieu_dam",
	"nghiem_to_to",
	"me_dien_nhi",
	"phu_lien_kieu",
	"trinh_van_thanh",
]


static func _parse_years_arg(args: PackedStringArray, default_years: int) -> int:
	var n: int = args.size()
	for i in n:
		var a: String = args[i]
		if a.begins_with("--years="):
			return maxi(1, int(a.trim_prefix("--years=")))
		if a == "--years" and i + 1 < n:
			return maxi(1, int(args[i + 1]))
	return default_years


func _init() -> void:
	var t0: int = Time.get_ticks_msec()
	var gd := GameData.load_from("res://assets/data")
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		quit(1)
		return
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = false
	gd.setup(gd.registry)
	gd.freeze()

	var tree := DaoDoTree.load_map(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, "101")
	if not builder.errors.is_empty():
		for e in builder.errors:
			printerr("BUILDER ERROR: " + str(e))
		quit(1)
		return

	var ticker: WorldTicker = _WorldSim.wire_ticker(gd, db, tree, false)
	var money := MoneyLedger.new(db)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var start_year: int = builder.current_year
	var years: int = _parse_years_arg(OS.get_cmdline_user_args(), 70)

	var all_tracked_keys: Array = []
	for ck in YOUNG_SEED_KEYS:
		all_tracked_keys.append(ck)
	for ck in EXISTING_YOUNG_KEYS:
		all_tracked_keys.append(ck)

	# Track cast_key -> person id
	var tracked_pid: Dictionary = {}
	for p in db.all("people"):
		var ck: String = str(p.get("cast_key", ""))
		if ck in all_tracked_keys:
			tracked_pid[ck] = str(p.id)

	PortraitPicker.reset()

	# Snapshot initial Young Seed & Existing Young Cast states & portraits
	var trace: Dictionary = {}
	for ck in all_tracked_keys:
		var pid: String = str(tracked_pid.get(ck, ""))
		var prec: Dictionary = db.get_record("people", pid) if pid != "" else {}
		var sect: Dictionary = db.get_record("sects", str(prec.get("sect_id", ""))) if not prec.is_empty() else {}
		var pkey0: String = PortraitPicker.key_for(GameQuery.portrait_fields(gd, prec, sect)) if not prec.is_empty() else ""
		trace[ck] = {
			"pid": pid,
			"start_realm": int(prec.get("realm_index", -1)),
			"start_age": int(prec.get("age", -1)),
			"start_portrait": pkey0,
			"portraits_seen": [pkey0] if pkey0 != "" else [],
			"max_realm": int(prec.get("realm_index", -1)),
		}

	var gap_max_abs: float = 0.0
	var d_scale_min: float = INF
	var d_scale_max: float = -INF
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var ds_lo: float = float(econ_cfg.get("d_scale_min", 0.5))
	var ds_hi: float = float(econ_cfg.get("d_scale_max", 2.0))
	var d_scale_in_band: bool = true
	var ds_samples: int = 0

	var year: int = start_year
	for y in years:
		for s in spy:
			ticker.tick(rng, year, s)
			var sc: Dictionary = money.season_check()
			gap_max_abs = maxf(gap_max_abs, absf(float(sc.gap)))
			# Observe d_scale across economy state if present
			var ec: Dictionary = db.get_record("world", "w_economy")
			if ec.has("d_scale"):
				var ds: float = float(ec["d_scale"])
				ds_samples += 1
				d_scale_min = minf(d_scale_min, ds)
				d_scale_max = maxf(d_scale_max, ds)
				if ds < ds_lo - 1e-6 or ds > ds_hi + 1e-6:
					d_scale_in_band = false
		# Sample tracked cast portraits annually
		for ck in all_tracked_keys:
			var tr: Dictionary = trace[ck]
			var pid: String = str(tr.pid)
			if pid == "":
				continue
			var prec: Dictionary = db.get_record("people", pid)
			if prec.is_empty() or not bool(prec.get("alive", false)):
				continue
			var ri: int = int(prec.get("realm_index", 0))
			tr.max_realm = maxi(int(tr.max_realm), ri)
			var sect: Dictionary = db.get_record("sects", str(prec.get("sect_id", "")))
			var pk: String = PortraitPicker.key_for(GameQuery.portrait_fields(gd, prec, sect))
			if pk != "" and not (tr.portraits_seen as Array).has(pk):
				(tr.portraits_seen as Array).append(pk)
		year += 1

	# Final snapshot of both cohorts
	var seed_p1: int = 0
	var seed_p2: int = 0
	var seed_adv: int = 0
	for ck in YOUNG_SEED_KEYS:
		var tr: Dictionary = trace[ck]
		var pid: String = str(tr.pid)
		var prec: Dictionary = db.get_record("people", pid) if pid != "" else {}
		tr["end_alive"] = bool(prec.get("alive", false))
		tr["end_realm"] = int(prec.get("realm_index", -1))
		tr["end_age"] = int(prec.get("age", -1))
		var seen: Array = tr.portraits_seen as Array
		if seen.has("cast/" + ck + "__p1"):
			seed_p1 += 1
		if seen.has("cast/" + ck + "__p2"):
			seed_p2 += 1
		if int(tr.max_realm) > int(tr.start_realm):
			seed_adv += 1

	var ex_p1: int = 0
	var ex_p2: int = 0
	var ex_adv: int = 0
	for ck in EXISTING_YOUNG_KEYS:
		var tr: Dictionary = trace[ck]
		var pid: String = str(tr.pid)
		var prec: Dictionary = db.get_record("people", pid) if pid != "" else {}
		tr["end_alive"] = bool(prec.get("alive", false))
		tr["end_realm"] = int(prec.get("realm_index", -1))
		tr["end_age"] = int(prec.get("age", -1))
		var seen: Array = tr.portraits_seen as Array
		if seen.has("cast/" + ck + "__p1"):
			ex_p1 += 1
		if seen.has("cast/" + ck + "__p2"):
			ex_p2 += 1
		if int(tr.max_realm) > int(tr.start_realm):
			ex_adv += 1

	# Scripted world events tally
	var all_swe: Array = Array(gd.world_scripted_events().get("events", []))
	var fired_map: Dictionary = ScriptedWorldEvents.fired_events(db)
	var due_count: int = 0
	var fired_branch: int = 0
	var skipped_dead: int = 0
	var skipped_no_branch: int = 0
	var missed_due: Array = []
	for ev_v in all_swe:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var eid: String = str(ev.get("id", ""))
		var ey: int = int(ev.get("year", 0))
		if ey < start_year + years:
			due_count += 1
			if not fired_map.has(eid):
				missed_due.append(eid)
		if fired_map.has(eid):
			var outcome: String = str(fired_map[eid])
			if outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD:
				skipped_dead += 1
			elif outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_NO_BRANCH:
				skipped_no_branch += 1
			else:
				fired_branch += 1

	# Great sects solvency & living count
	var great_active: int = 0
	var great_collapsed: Array = []
	var active_sects: int = 0
	for srec in db.all("sects"):
		if str(srec.get("status", "active")) == "active":
			active_sects += 1
		if str(srec.get("kind", "")) == "great":
			if str(srec.get("status", "active")) == "active":
				great_active += 1
			else:
				great_collapsed.append(str(srec.get("key", srec.get("id", ""))))
	var living_cult: int = 0
	for p in db.living_raw():
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			living_cult += 1

	var wall_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	print("=== %d-YEAR SCRIPTED WORLD PROBE (seed 101, %d -> %d, %.1fs) ===" % [years, start_year, year, wall_s])
	print("Scripted events: total=%d | due=%d | fired_branch=%d | skipped_dead=%d | skipped_no_branch=%d | missed_due=%d" % [
		all_swe.size(), due_count, fired_branch, skipped_dead, skipped_no_branch, missed_due.size()])
	if not missed_due.is_empty():
		print("  MISSED DUE: %s" % str(missed_due))
	print("Young Seeds (%d): advanced_realm=%d | saw __p1=%d | saw __p2=%d" % [
		YOUNG_SEED_KEYS.size(), seed_adv, seed_p1, seed_p2])
	for ck in YOUNG_SEED_KEYS:
		var tr: Dictionary = trace[ck]
		print("  %-18s R%d->R%d (max R%d) age %d->%d alive=%s portraits=%s" % [
			ck, int(tr.start_realm), int(tr.end_realm), int(tr.max_realm),
			int(tr.start_age), int(tr.end_age), str(tr.end_alive), str(tr.portraits_seen)])
	print("Existing Young Cast (%d): advanced_realm=%d | saw __p1=%d | saw __p2=%d" % [
		EXISTING_YOUNG_KEYS.size(), ex_adv, ex_p1, ex_p2])
	for ck in EXISTING_YOUNG_KEYS:
		var tr: Dictionary = trace[ck]
		print("  %-18s R%d->R%d (max R%d) age %d->%d alive=%s portraits=%s" % [
			ck, int(tr.start_realm), int(tr.end_realm), int(tr.max_realm),
			int(tr.start_age), int(tr.end_age), str(tr.end_alive), str(tr.portraits_seen)])
	var cal_ds: float = float(econ_cfg.get("d_scale", 1.0))
	if ds_samples == 0:
		var m_rec: Dictionary = db.get_record("world", "w_econ_meta")
		if m_rec.has("d_scale"):
			cal_ds = float(m_rec["d_scale"])
		d_scale_min = cal_ds
		d_scale_max = cal_ds
		d_scale_in_band = (cal_ds >= ds_lo - 1e-6 and cal_ds <= ds_hi + 1e-6)
	print("Macro economy: |gap|_max=%s | d_scale=[%.3f, %.3f] (band=[%.2f, %.2f]) in_band=%s | living=%d | sects_active=%d | great_sects_active=%d collapsed=%s" % [
		String.num_scientific(gap_max_abs), d_scale_min, d_scale_max, ds_lo, ds_hi, str(d_scale_in_band), living_cult, active_sects, great_active, str(great_collapsed)])

	var ok: bool = (
		missed_due.is_empty()
		and skipped_no_branch == 0
		and fired_branch > 0
		and seed_p1 > 0
		and seed_p2 > 0
		and ex_p1 > 0
		and ex_p2 > 0
		and gap_max_abs < 1e-6
		and d_scale_in_band
		and great_collapsed.is_empty()
	)
	print("PROBE VERDICT: %s" % ("PASS" if ok else "CONCERNS"))
	quit(0 if ok else 1)
