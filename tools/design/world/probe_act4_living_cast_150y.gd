extends SceneTree
## Act IV 150-Year Live Autonomous Cast Life Probe (Years 1200 -> 1350, seed 101).
##
## Runs two deterministic 150-year (600-season) simulations on seed 101 against the REAL merged Act IV
## data (`assets/data/cast_life_events.json`, `npc_dialogue_lines.json`, `l10n/{vi,en}/`, `portraits.json`):
##
## - Pass A (Unintervened Player — Living Autonomous World, 1200 -> 1350):
##     1. Timed & condition-triggered cast arrivals (up to 16/16):
##        - Valid `people` record, `BuildGenerator` stats & non-zero `power`
##        - `PortraitPicker.key_for` resolves to installed `cast/<ck>` WebP
##        - `ties_add` applied & `cl_arrived_<ck>` world flag set
##     2. Autonomous cast scenarios fired:
##        - Counts by category (`expedition`, `sect_war`/`war`, `cultivation`, `bond`) & distinct count
##        - Dynamic ties formed (`friend`, `rival`, `debt`, `enmity`, `ket_nghia`)
##        - Sample VI/EN headlines & zero leftover `{tokens}`
##     3. Authored 3-stage NPC courtship arcs:
##        - Per-arc progression across Stage 1 (Spark), Stage 2 (Trial), Stage 3 (Vow `dao_lu` or `parted`)
##     4. Macro invariants:
##        - `MoneyLedger` `|gap|_max < 1e-6`, `d_scale_in_band == true`, `7/7` great sects active
##
## - Pass B (Player-Agency Guardrail & Live Reactive Dialogue Verification, 1200 -> 1350):
##     1. Live player record with `attitude = 50` on `trieu_xich_ha` (protecting `court_01_dusk_and_storm`)
##        and `cl_player_claimed_bach_ngung_lo` in `EventStore` `"world"` scope (protecting
##        `court_02_frost_and_granite`). Verifies 0 courtship advancement for BOTH protected arcs over
##        150 years while unprotected arcs still advance cleanly!
##     2. Live `DialogueVoice` resolves all 16 new arrival `person_lines` AND all 24 new living-cast
##        `world_flag_lines` in BOTH VI and EN with 0 leftover `{tokens}`.
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/design/world/probe_act4_living_cast_150y.gd

const _WorldSim := preload("res://tools/balance/world_sim.gd")
const _EventStore := preload("res://src/gameplay/events/event_store.gd")


static func _load_json(res_path: String) -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(res_path)
	if txt.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _has_leftover_token(text: String) -> bool:
	return text.contains("{") or text.contains("}")


static func _parse_years_arg(args: PackedStringArray, default_years: int) -> int:
	var n: int = args.size()
	for i in n:
		var a: String = args[i]
		if a.begins_with("--years="):
			return maxi(1, int(a.trim_prefix("--years=")))
		if a == "--years" and i + 1 < n:
			return maxi(1, int(args[i + 1]))
	return default_years


static func _find_person_by_cast_key(db: WorldDB, ck: String) -> Dictionary:
	for p in db.all("people"):
		if str(p.get("cast_key", "")) == ck:
			return p
	return {}


static func _run_sim(gd: GameData, tree: DaoDoTree, years: int, protect_two_arcs: bool) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, "101")
	if not builder.errors.is_empty():
		return {"ok": false, "errors": builder.errors}

	var probe_player_id: String = ""
	if protect_two_arcs:
		var first_place: Dictionary = db.all("places")[0]
		probe_player_id = db.add("people", {
			"name": "Lâm Uyên",
			"gender": "male",
			"age": 20.0,
			"alive": true,
			"realm_index": 2,
			"stage": 0,
			"lifespan": 400.0,
			"sect_id": "",
			"sect_rank": "",
			"location_id": str(first_place.id),
			"is_player": true,
			"linh_thach": 0.0,
			"money": 0.0,
			"met_list": [],
			"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
		})
		var txh: Dictionary = _find_person_by_cast_key(db, "trieu_xich_ha")
		if not txh.is_empty():
			var rec: Dictionary = db.get_record("people", str(txh.id))
			rec["attitude"] = 50
			db.put("people", rec)
		_EventStore.set_flag(db, "world", "cl_player_claimed_bach_ngung_lo", -1, true)

	var ticker: WorldTicker = _WorldSim.wire_ticker(gd, db, tree, false)
	if protect_two_arcs and probe_player_id != "":
		ticker.player = Character.from_dict(db.get_record("people", probe_player_id))
	var money := MoneyLedger.new(db)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var start_year: int = builder.current_year

	var gap_max_abs: float = 0.0
	var gap_max_rel: float = 0.0
	var d_scale_min: float = INF
	var d_scale_max: float = -INF
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var ds_lo: float = float(econ_cfg.get("d_scale_min", 0.5))
	var ds_hi: float = float(econ_cfg.get("d_scale_max", 2.0))
	var d_scale_in_band: bool = true
	var ds_samples: int = 0
	var arrival_ties_on_spawn: Dictionary = {}

	var year: int = start_year
	for y in years:
		for s in spy:
			if protect_two_arcs:
				# Keep attitude=50 maintained on trieu_xich_ha across 150 years
				var txh_cur: Dictionary = _find_person_by_cast_key(db, "trieu_xich_ha")
				if not txh_cur.is_empty() and int(txh_cur.get("attitude", 0)) < 50:
					var rec_t: Dictionary = db.get_record("people", str(txh_cur.id))
					rec_t["attitude"] = 50
					db.put("people", rec_t)
			ticker.tick(rng, year, s)
			# Snapshot ties_add on the exact season each timed arrival spawns (before decades of soft-tie decay / natural death)
			var cl_now: Dictionary = db.get_record("world", CastLifeEngine.WORLD_STATE_ID)
			var arr_now: Dictionary = Dictionary(cl_now.get("arrivals", {}))
			for ack in arr_now.keys():
				var acks: String = str(ack)
				if not arrival_ties_on_spawn.has(acks):
					var apid: String = str(Dictionary(arr_now[ack]).get("person_id", ""))
					arrival_ties_on_spawn[acks] = db.ties_of_any(apid).size() if apid != "" else 0
			var sc: Dictionary = money.season_check()
			var abs_g: float = absf(float(sc.gap))
			gap_max_abs = maxf(gap_max_abs, abs_g)
			gap_max_rel = maxf(gap_max_rel, abs_g / maxf(1.0, absf(float(sc.m_now))))
			var ec: Dictionary = db.get_record("world", "w_economy")
			if ec.has("d_scale"):
				var ds: float = float(ec["d_scale"])
				ds_samples += 1
				d_scale_min = minf(d_scale_min, ds)
				d_scale_max = maxf(d_scale_max, ds)
				if ds < ds_lo - 1e-6 or ds > ds_hi + 1e-6:
					d_scale_in_band = false
		year += 1

	var final_abs_season: int = year * spy
	if ds_samples == 0:
		var cal_ds: float = float(econ_cfg.get("d_scale", 1.0))
		var m_rec: Dictionary = db.get_record("world", "w_econ_meta")
		if m_rec.has("d_scale"):
			cal_ds = float(m_rec["d_scale"])
		d_scale_min = cal_ds
		d_scale_max = cal_ds
		d_scale_in_band = (cal_ds >= ds_lo - 1e-6 and cal_ds <= ds_hi + 1e-6)

	var cle_doc: Dictionary = gd.cast_life_events()
	var cl_state: Dictionary = CastLifeEngine.state(db)
	var arrivals_map: Dictionary = Dictionary(cl_state.get("arrivals", {}))
	var courtships_map: Dictionary = Dictionary(cl_state.get("courtships", {}))
	var sc_hist_map: Dictionary = Dictionary(cl_state.get("scenario_history", {}))

	# 1. Audit timed arrivals
	PortraitPicker.reset()
	var arrivals_total: int = Array(cle_doc.get("timed_arrivals", [])).size()
	var arrivals_fired: int = 0
	var arrivals_missing: Array = []
	var arrivals_issues: Array = []
	var arrivals_details: Array = []
	for ta_v in Array(cle_doc.get("timed_arrivals", [])):
		var ta: Dictionary = ta_v as Dictionary
		var ck: String = str(ta.get("cast_key", ""))
		if not arrivals_map.has(ck):
			var tr: Dictionary = Dictionary(ta.get("trigger", {}))
			var missing_flags: Array = []
			for rf in Array(tr.get("requires_flags", [])):
				if not _EventStore.has_flag(db, "world", str(rf), final_abs_season):
					missing_flags.append(str(rf))
			arrivals_missing.append({"cast_key": ck, "trigger": tr, "missing_flags": missing_flags})
			continue
		arrivals_fired += 1
		var a_info: Dictionary = Dictionary(arrivals_map[ck])
		var pid: String = str(a_info.get("person_id", ""))
		var prec: Dictionary = db.peek_record("people", pid)
		var has_rec: bool = not prec.is_empty()
		var power_val: float = float(prec.get("power", 0.0)) if has_rec else 0.0
		var pkey: String = PortraitPicker.key_for({"cast": ck, "realm": int(prec.get("realm_index", 0)), "age": int(prec.get("age", 20))})
		var ppath: String = "res://assets/portraits/" + pkey + ".webp" if pkey != "" else ""
		var portrait_ok: bool = (pkey == "cast/" + ck and ResourceLoader.exists(ppath))
		var flag_ok: bool = _EventStore.has_flag(db, "world", "cl_arrived_" + ck, final_abs_season)
		var ties_at_spawn: int = int(arrival_ties_on_spawn.get(ck, 0))
		var ties_at_1350: int = db.ties_of_any(pid).size() if has_rec else 0
		var expected_ties: int = Array(ta.get("ties_add", [])).size()
		if not has_rec:
			arrivals_issues.append("%s: missing people record" % ck)
		if power_val <= 0.0:
			arrivals_issues.append("%s: non-positive power (%.2f)" % [ck, power_val])
		if not portrait_ok:
			arrivals_issues.append("%s: portrait key=%s exists=%s" % [ck, pkey, str(ResourceLoader.exists(ppath))])
		if not flag_ok:
			arrivals_issues.append("%s: missing world flag cl_arrived_%s" % [ck, ck])
		if expected_ties > 0 and ties_at_spawn == 0:
			arrivals_issues.append("%s: 0 ties applied at spawn (expected %d)" % [ck, expected_ties])
		arrivals_details.append({
			"cast_key": ck,
			"year": int(a_info.get("year", 0)),
			"season": int(a_info.get("season", 0)),
			"alive_at_1350": bool(prec.get("alive", false)) if has_rec else false,
			"power": snappedf(power_val, 0.1),
			"portrait_key": pkey,
			"ties_at_spawn": ties_at_spawn,
			"ties_at_1350": ties_at_1350,
			"flag_ok": flag_ok,
		})

	# 2. Audit autonomous scenarios fired, dynamic ties formed, and sample VI/EN headlines
	var sc_by_cat: Dictionary = {}
	var sc_total_fires: int = 0
	var sc_distinct_fired: int = 0
	var cl_token_errors: Array = []
	var sample_headlines: Array = []
	var sc_cat_by_id: Dictionary = {}
	for sc_v in Array(cle_doc.get("scenarios", [])):
		var scd: Dictionary = sc_v as Dictionary
		sc_cat_by_id[str(scd.get("id", ""))] = str(scd.get("category", "unknown"))

	for sc_id_k in sc_hist_map.keys():
		var h: Dictionary = Dictionary(sc_hist_map[sc_id_k])
		var fires: int = int(h.get("fires", 0))
		if fires > 0:
			sc_distinct_fired += 1
			sc_total_fires += fires
			var cat: String = str(sc_cat_by_id.get(str(sc_id_k), "unknown"))
			sc_by_cat[cat] = int(sc_by_cat.get(cat, 0)) + fires

	var sc_unfired: Array = []
	for sc_k in sc_cat_by_id.keys():
		var hh: Dictionary = Dictionary(sc_hist_map.get(sc_k, {}))
		if int(hh.get("fires", 0)) <= 0:
			sc_unfired.append(str(sc_k))
	sc_unfired.sort()

	var events_cast_life: int = 0
	var events_courtship: int = 0
	var events_arrival: int = 0
	for ev_rec in db.all("events"):
		var data: Dictionary = Dictionary(ev_rec.get("data", {}))
		if not bool(data.get("cast_life", false)):
			continue
		var h_vi: String = str(data.get("headline_vi", ""))
		var h_en: String = str(data.get("headline_en", ""))
		var t_vi: String = str(data.get("text_vi", ""))
		var t_en: String = str(data.get("text_en", ""))
		for txt in [h_vi, h_en, t_vi, t_en]:
			if _has_leftover_token(txt):
				cl_token_errors.append("leftover token in %s: %s" % [str(data.get("id", "?")), txt])
		if bool(data.get("arrival", false)):
			events_arrival += 1
		elif bool(data.get("courtship", false)):
			events_courtship += 1
		else:
			events_cast_life += 1
			if sample_headlines.size() < 8:
				sample_headlines.append({
					"year": int(ev_rec.get("year", 0)),
					"category": str(data.get("category", "")),
					"scenario_id": str(data.get("scenario_id", "")),
					"outcome_id": str(data.get("outcome_id", "")),
					"vi": h_vi,
					"en": h_en,
				})

	# Count dynamic ties formed with cause.kind in ["cast_life", "cast_courtship", "cast_arrival"]
	# PLUS count total ket_nghia & dao_lu pins across featured cast
	var dyn_ties := {"friend": 0, "rival": 0, "debt": 0, "enmity": 0, "ket_nghia": 0, "dao_lu": 0, "su_do": 0}
	for t_rec in db.all("ties"):
		var soft: Dictionary = Dictionary(t_rec.get("soft", {}))
		if not soft.is_empty():
			var skind: String = str(soft.get("kind", ""))
			if skind == "enmity":
				for holder_k in Dictionary(soft.get("dir", {})).keys():
					var ed: Dictionary = Dictionary(soft.dir[holder_k])
					var ck_str: String = str(Dictionary(ed.get("cause", {})).get("kind", ""))
					if ck_str in ["cast_life", "cast_courtship", "cast_arrival"]:
						dyn_ties["enmity"] = int(dyn_ties["enmity"]) + 1
			else:
				var ck_str: String = str(Dictionary(soft.get("cause", {})).get("kind", ""))
				if ck_str in ["cast_life", "cast_courtship", "cast_arrival"] and dyn_ties.has(skind):
					dyn_ties[skind] = int(dyn_ties[skind]) + 1
		var debt: Dictionary = Dictionary(t_rec.get("debt", {}))
		if not debt.is_empty():
			var dck: String = str(Dictionary(debt.get("cause", {})).get("kind", ""))
			if dck in ["cast_life", "cast_courtship", "cast_arrival"]:
				dyn_ties["debt"] = int(dyn_ties["debt"]) + 1
		var pin: Dictionary = Dictionary(t_rec.get("pin", {}))
		if pin.has("ket_nghia"):
			dyn_ties["ket_nghia"] = int(dyn_ties["ket_nghia"]) + 1
		if pin.has("dao_lu"):
			dyn_ties["dao_lu"] = int(dyn_ties["dao_lu"]) + 1
		if pin.has("su_do"):
			dyn_ties["su_do"] = int(dyn_ties["su_do"]) + 1

	# Also count scenario outcomes that emitted ties_add (even if later faded/overwritten over 150 years!)
	var sc_outcome_map: Dictionary = {}
	for sc_v in Array(cle_doc.get("scenarios", [])):
		var scd: Dictionary = sc_v as Dictionary
		var sid_k: String = str(scd.get("id", ""))
		for ov in Array(scd.get("outcomes", [])):
			var od: Dictionary = ov as Dictionary
			sc_outcome_map["%s|%s" % [sid_k, str(od.get("id", ""))]] = Array(od.get("ties_add", []))

	var emitted_ties := {"friend": 0, "rival": 0, "debt": 0, "enmity": 0, "ket_nghia": 0}
	for ev_rec in db.all("events"):
		var data: Dictionary = Dictionary(ev_rec.get("data", {}))
		if not bool(data.get("cast_life", false)) or bool(data.get("arrival", false)) or bool(data.get("courtship", false)):
			continue
		var okey: String = "%s|%s" % [str(data.get("scenario_id", "")), str(data.get("outcome_id", ""))]
		for td_v in Array(sc_outcome_map.get(okey, [])):
			var tk: String = str((td_v as Dictionary).get("kind", ""))
			if emitted_ties.has(tk):
				emitted_ties[tk] = int(emitted_ties[tk]) + 1

	# 3. Audit courtship arcs
	var arcs_stage1: int = 0
	var arcs_stage2: int = 0
	var arcs_stage3_dao_lu: int = 0
	var arcs_stage3_parted: int = 0
	var arcs_detail: Array = []
	for arc_v in Array(cle_doc.get("courtship_arcs", [])):
		var arc: Dictionary = arc_v as Dictionary
		var aid: String = str(arc.get("id", ""))
		var prog: Dictionary = Dictionary(courtships_map.get(aid, {}))
		var stg: int = int(prog.get("stage", 0))
		var outc: String = str(prog.get("outcome", ""))
		if stg >= 1:
			arcs_stage1 += 1
		if stg >= 2:
			arcs_stage2 += 1
		if stg >= 3 and outc == "dao_lu":
			arcs_stage3_dao_lu += 1
		elif outc == "parted":
			arcs_stage3_parted += 1
		var pa: Dictionary = _find_person_by_cast_key(db, str(arc.get("actor_a", "")))
		var pb: Dictionary = _find_person_by_cast_key(db, str(arc.get("actor_b", "")))
		var has_dl_pin: bool = (not pa.is_empty() and not pb.is_empty() and Ties.has_pin(db, str(pa.id), str(pb.id), "dao_lu"))
		arcs_detail.append({
			"id": aid,
			"actor_a": str(arc.get("actor_a", "")),
			"actor_b": str(arc.get("actor_b", "")),
			"stage": stg,
			"outcome": outc,
			"has_dao_lu_pin": has_dl_pin,
			"alive_a": bool(pa.get("alive", false)) if not pa.is_empty() else false,
			"alive_b": bool(pb.get("alive", false)) if not pb.is_empty() else false,
		})

	# 4. Great sects active
	var great_active: int = 0
	var great_collapsed: Array = []
	for srec in db.all("sects"):
		if str(srec.get("kind", "")) == "great":
			if str(srec.get("status", "active")) == "active":
				great_active += 1
			else:
				great_collapsed.append(str(srec.get("key", srec.get("id", ""))))

	var wall_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	return {
		"ok": true,
		"db": db,
		"player_id": probe_player_id,
		"start_year": start_year,
		"end_year": year,
		"final_abs_season": final_abs_season,
		"wall_s": snappedf(wall_s, 0.1),
		"arrivals": {
			"total": arrivals_total,
			"fired": arrivals_fired,
			"missing": arrivals_missing,
			"issues": arrivals_issues,
			"details": arrivals_details,
		},
		"scenarios": {
			"total_defined": Array(cle_doc.get("scenarios", [])).size(),
			"distinct_fired": sc_distinct_fired,
			"unfired_ids": sc_unfired,
			"total_fires": sc_total_fires,
			"by_category": sc_by_cat,
			"events_logged": {"scenarios": events_cast_life, "courtships": events_courtship, "arrivals": events_arrival},
			"emitted_ties_by_kind": emitted_ties,
			"active_ties_snapshot": dyn_ties,
			"token_errors": cl_token_errors,
			"sample_headlines": sample_headlines,
		},
		"courtships": {
			"total": Array(cle_doc.get("courtship_arcs", [])).size(),
			"reached_stage_1": arcs_stage1,
			"reached_stage_2": arcs_stage2,
			"reached_stage_3_dao_lu": arcs_stage3_dao_lu,
			"reached_parted": arcs_stage3_parted,
			"details": arcs_detail,
		},
		"macro_economy": {
			"money_gap_max_abs": gap_max_abs,
			"money_gap_max_rel": gap_max_rel,
			"d_scale_min": snappedf(d_scale_min, 0.001),
			"d_scale_max": snappedf(d_scale_max, 0.001),
			"d_scale_in_band": d_scale_in_band,
			"great_sects_active": great_active,
			"great_sects_collapsed": great_collapsed,
		},
	}


static func _probe_act4_dialogue(
	gd: GameData,
	db: WorldDB,
	player_id: String,
	final_abs_season: int,
	vi_lines: Dictionary,
	en_lines: Dictionary
) -> Dictionary:
	var player: Dictionary = db.get_record("people", player_id)
	var cle_doc: Dictionary = gd.cast_life_events()
	var vi_opts_pl := {"locale": "vi", "address_mode": "relational", "reactive_context": false}
	var en_opts_pl := {"locale": "en", "address_mode": "vocative_en", "reactive_context": false}
	var vi_opts_rx := {"locale": "vi", "address_mode": "relational"}
	var en_opts_rx := {"locale": "en", "address_mode": "vocative_en"}

	# 1. Verify all 16 arrival person_lines in VI and EN (greet + news)
	var pl_vi_ok: int = 0
	var pl_en_ok: int = 0
	var pl_errors: Array = []
	var pl_samples: Array = []
	for ta_v in Array(cle_doc.get("timed_arrivals", [])):
		var ta: Dictionary = ta_v as Dictionary
		var ck: String = str(ta.get("cast_key", ""))
		var npc: Dictionary = _find_person_by_cast_key(db, ck)
		if npc.is_empty():
			# Synthesize minimal living speaker stub if character died or did not arrive
			npc = {
				"id": "stub_" + ck,
				"cast_key": ck,
				"name": str(ta.get("name", ck)),
				"gender": str(ta.get("gender", "female")),
				"alive": true,
				"realm_index": 1,
				"stage": 0,
				"sect_id": "",
				"attitude": 10,
				"npc_traits": {"personality": ["calm"]},
			}
		var ok_vi: bool = true
		var ok_en: bool = true
		var sample_vi: String = ""
		var sample_en: String = ""
		for verb in ["greet", "news"]:
			var rv: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, verb, "accept", {}, 101, final_abs_season, vi_lines, vi_opts_pl)
			var re: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, verb, "accept", {}, 101, final_abs_season, en_lines, en_opts_pl)
			var tv: String = str(rv.get("text", ""))
			var te: String = str(re.get("text", ""))
			if str(rv.get("key", "")) != "person:" + ck or tv == "" or _has_leftover_token(tv):
				ok_vi = false
				pl_errors.append("person_line VI fail %s/%s: key=%s text=%s" % [ck, verb, str(rv.get("key", "")), tv])
			if str(re.get("key", "")) != "person:" + ck or te == "" or _has_leftover_token(te):
				ok_en = false
				pl_errors.append("person_line EN fail %s/%s: key=%s text=%s" % [ck, verb, str(re.get("key", "")), te])
			if verb == "greet":
				sample_vi = tv
				sample_en = te
		if ok_vi:
			pl_vi_ok += 1
		if ok_en:
			pl_en_ok += 1
		if pl_samples.size() < 3 and ok_vi and ok_en:
			pl_samples.append({"cast_key": ck, "vi": sample_vi, "en": sample_en})

	# 2. Verify all 24 Act IV world_flag_lines (`wfl_a4_*` / `wfl_cl_*` / any line added beyond index 36)
	var all_wfl_vi: Array = Array(vi_lines.get("world_flag_lines", []))
	var all_wfl_en: Array = Array(en_lines.get("world_flag_lines", []))
	var act4_wfl_vi: Array = all_wfl_vi.slice(36) if all_wfl_vi.size() > 36 else []
	var act4_wfl_en_by_id: Dictionary = {}
	for e_v in all_wfl_en:
		if e_v is Dictionary:
			act4_wfl_en_by_id[str((e_v as Dictionary).get("id", ""))] = e_v

	# Build sect lookup & region place lookup for matching speakers
	var sect_by_key: Dictionary = {}
	for srec in db.all("sects"):
		var sk: String = str(srec.get("key", ""))
		if sk != "":
			sect_by_key[sk] = str(srec.id)
	var place_by_reg_cid: Dictionary = {}
	for prec in db.all("places"):
		var rid_s: String = str(prec.get("region_id", ""))
		if rid_s != "":
			var rrec: Dictionary = db.peek_record("regions", rid_s)
			var rcid: int = int(rrec.get("continent_id", 0)) if not rrec.is_empty() else 0
			if rcid > 0 and not place_by_reg_cid.has(rcid):
				place_by_reg_cid[rcid] = str(prec.id)
	var default_place_id: String = str(db.all("places")[0].id)

	var wfl_vi_ok: int = 0
	var wfl_en_ok: int = 0
	var wfl_live_active: int = 0
	var wfl_errors: Array = []
	var wfl_samples: Array = []

	for entry_v in act4_wfl_vi:
		var entry: Dictionary = entry_v as Dictionary
		var wid: String = str(entry.get("id", ""))
		var req_flags: Array = Array(entry.get("requires_flags", []))
		var forb_flags: Array = Array(entry.get("forbidden_flags", []))
		var all_live_before: bool = true
		for rf in req_flags:
			if not _EventStore.has_flag(db, "world", str(rf), final_abs_season):
				all_live_before = false
				break
		if all_live_before and not req_flags.is_empty():
			wfl_live_active += 1

		# Temporarily ensure entry's flags are satisfied on db so we test DialogueVoice resolution of ALL 24 lines
		var saved_set: Array = []
		var saved_cleared: Array = []
		for rf in req_flags:
			var rfs: String = str(rf)
			if not _EventStore.has_flag(db, "world", rfs, final_abs_season):
				_EventStore.set_flag(db, "world", rfs, -1, true)
				saved_set.append(rfs)
		for ff in forb_flags:
			var ffs: String = str(ff)
			if _EventStore.has_flag(db, "world", ffs, final_abs_season):
				_EventStore.clear_flag(db, "world", ffs)
				saved_cleared.append(ffs)

		var sks: Array = Array(entry.get("sect_keys", []))
		var rids: Array = Array(entry.get("region_ids", []))
		var tones: Array = Array(entry.get("tones", []))
		var verbs: Array = Array(entry.get("verbs", ["greet"]))
		var results: Array = Array(entry.get("results", ["accept"]))
		var spk_sect_id: String = str(sect_by_key.get(str(sks[0]), "")) if not sks.is_empty() else ""
		var spk_place_id: String = str(place_by_reg_cid.get(int(rids[0]), default_place_id)) if not rids.is_empty() else default_place_id
		var spk_pers: String = "calm"
		if not tones.is_empty():
			var t0: String = str(tones[0])
			if t0 == "warm":
				spk_pers = "kind"
			elif t0 == "cold":
				spk_pers = "cold"
			elif t0 == "proud":
				spk_pers = "proud"
			elif t0 == "wary":
				spk_pers = "cautious"
		var spk := {
			"id": "probe_wfl_" + wid,
			"name": "Hành Khách",
			"gender": "male",
			"age": 30.0,
			"alive": true,
			"realm_index": 1,
			"stage": 0,
			"sect_id": spk_sect_id,
			"location_id": spk_place_id,
			"attitude": 10,
			"npc_traits": {"personality": [spk_pers], "calling": "", "fate": [], "gained": []},
		}
		var verb_use: String = str(verbs[0]) if not verbs.is_empty() else "greet"
		var res_use: String = str(results[0]) if not results.is_empty() else "accept"

		# Isolate just this entry in lines_doc for deterministic exact-line verification via DialogueVoice.pick_world_reaction
		var single_vi: Dictionary = vi_lines.duplicate(false)
		single_vi["world_flag_lines"] = [entry]
		var single_en: Dictionary = en_lines.duplicate(false)
		var en_entry: Variant = act4_wfl_en_by_id.get(wid, null)
		single_en["world_flag_lines"] = [en_entry] if en_entry is Dictionary else []

		var r_vi: Dictionary = DialogueVoice.pick_world_reaction(gd, db, spk, player, verb_use, res_use, {}, 101, final_abs_season, single_vi, vi_opts_rx)
		var r_en: Dictionary = DialogueVoice.pick_world_reaction(gd, db, spk, player, verb_use, res_use, {}, 101, final_abs_season, single_en, en_opts_rx)
		var tv: String = str(r_vi.get("text", ""))
		var te: String = str(r_en.get("text", ""))

		if not r_vi.is_empty() and str(r_vi.get("reaction_id", "")) == wid and tv != "" and not _has_leftover_token(tv):
			wfl_vi_ok += 1
		else:
			wfl_errors.append("wfl VI fail %s: got=%s" % [wid, str(r_vi)])
		if not r_en.is_empty() and str(r_en.get("reaction_id", "")) == wid and te != "" and not _has_leftover_token(te):
			wfl_en_ok += 1
		else:
			wfl_errors.append("wfl EN fail %s: got=%s" % [wid, str(r_en)])
		if wfl_samples.size() < 4 and tv != "" and te != "":
			wfl_samples.append({"id": wid, "vi": tv, "en": te})

		for rfs in saved_set:
			_EventStore.clear_flag(db, "world", str(rfs))
		for ffs in saved_cleared:
			_EventStore.set_flag(db, "world", str(ffs), -1, true)

	return {
		"arrival_person_lines_total": Array(cle_doc.get("timed_arrivals", [])).size(),
		"arrival_person_lines_vi_ok": pl_vi_ok,
		"arrival_person_lines_en_ok": pl_en_ok,
		"arrival_person_lines_errors": pl_errors,
		"arrival_person_lines_samples": pl_samples,
		"living_cast_wfl_total": act4_wfl_vi.size(),
		"living_cast_wfl_live_active_at_1350": wfl_live_active,
		"living_cast_wfl_vi_ok": wfl_vi_ok,
		"living_cast_wfl_en_ok": wfl_en_ok,
		"living_cast_wfl_errors": wfl_errors,
		"living_cast_wfl_samples": wfl_samples,
	}


func _init() -> void:
	var t_all: int = Time.get_ticks_msec()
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

	if gd.cast_life_events().is_empty():
		printerr("FAILED TO LOAD assets/data/cast_life_events.json via GameData.cast_life_events()")
		quit(1)
		return

	var vi_lines: Dictionary = _load_json("res://assets/data/npc_dialogue_lines.json")
	var en_lines: Dictionary = _load_json("res://assets/data/l10n/en/npc_dialogue_lines.json")
	if vi_lines.is_empty() or en_lines.is_empty():
		printerr("FAILED TO LOAD merged npc_dialogue_lines overlays")
		quit(1)
		return

	var tree := DaoDoTree.load_map(gd)
	var years: int = _parse_years_arg(OS.get_cmdline_user_args(), 150)

	# Pass A: Unintervened 150-year autonomous living cast run
	var pass_a: Dictionary = _run_sim(gd, tree, years, false)
	if not bool(pass_a.get("ok", false)):
		printerr("PASS A BUILDER ERRORS: %s" % str(pass_a.get("errors", [])))
		quit(1)
		return

	# Pass B: Player-Agency guardrail run (attitude=50 on trieu_xich_ha + cl_player_claimed_bach_ngung_lo)
	var pass_b: Dictionary = _run_sim(gd, tree, years, true)
	if not bool(pass_b.get("ok", false)):
		printerr("PASS B BUILDER ERRORS: %s" % str(pass_b.get("errors", [])))
		quit(1)
		return

	# Check protected arcs in Pass B had 0 advancement while unprotected arcs still advanced
	var protected_stages := {}
	var unprotected_advanced: int = 0
	for ad_v in Array(pass_b.courtships.details):
		var ad: Dictionary = ad_v as Dictionary
		var aid: String = str(ad.id)
		var stg: int = int(ad.stage)
		if aid == "court_01_dusk_and_storm" or aid == "court_02_frost_and_granite":
			protected_stages[aid] = stg
		elif stg > 0:
			unprotected_advanced += 1
	var guardrail_ok: bool = (
		int(protected_stages.get("court_01_dusk_and_storm", -1)) == 0
		and int(protected_stages.get("court_02_frost_and_granite", -1)) == 0
		and unprotected_advanced > 0
	)

	# Live DialogueVoice verification on Pass B world
	var dv_b: Dictionary = _probe_act4_dialogue(
		gd,
		pass_b.db as WorldDB,
		str(pass_b.player_id),
		int(pass_b.final_abs_season),
		vi_lines,
		en_lines
	)

	var arr_a: Dictionary = pass_a.arrivals
	var sc_a: Dictionary = pass_a.scenarios
	var ct_a: Dictionary = pass_a.courtships
	var econ_a: Dictionary = pass_a.macro_economy
	var econ_b: Dictionary = pass_b.macro_economy

	var ok: bool = (
		int(arr_a.fired) >= 14
		and (arr_a.issues as Array).is_empty()
		and int(sc_a.total_fires) > 0
		and (sc_a.token_errors as Array).is_empty()
		and int(ct_a.reached_stage_1) > 0
		and (int(ct_a.reached_stage_3_dao_lu) + int(ct_a.reached_parted)) > 0
		and float(econ_a.money_gap_max_abs) < 1e-6
		and bool(econ_a.d_scale_in_band)
		and int(econ_a.great_sects_active) == 7
		and float(econ_b.money_gap_max_rel) < 1e-12
		and bool(econ_b.d_scale_in_band)
		and int(econ_b.great_sects_active) == 7
		and guardrail_ok
		and int(dv_b.arrival_person_lines_vi_ok) == 16
		and int(dv_b.arrival_person_lines_en_ok) == 16
		and (dv_b.arrival_person_lines_errors as Array).is_empty()
		and int(dv_b.living_cast_wfl_vi_ok) == 24
		and int(dv_b.living_cast_wfl_en_ok) == 24
		and (dv_b.living_cast_wfl_errors as Array).is_empty()
	)

	var total_wall_s: float = float(Time.get_ticks_msec() - t_all) / 1000.0
	var summary := {
		"verdict": "PASS" if ok else "CONCERNS",
		"total_wall_s": snappedf(total_wall_s, 0.1),
		"years": years,
		"pass_a_autonomous": {
			"wall_s": pass_a.wall_s,
			"arrivals": arr_a,
			"scenarios": sc_a,
			"courtships": ct_a,
			"macro_economy": econ_a,
		},
		"pass_b_guardrail_and_dialogue": {
			"wall_s": pass_b.wall_s,
			"protected_arc_stages": protected_stages,
			"unprotected_arcs_advanced": unprotected_advanced,
			"guardrail_ok": guardrail_ok,
			"courtships": pass_b.courtships,
			"macro_economy": econ_b,
			"dialogue_voice": dv_b,
		},
	}

	print("=== ACT IV 150-YEAR AUTONOMOUS CAST LIFE PROBE (seed 101, 1200 -> 1350, %.1fs) ===" % total_wall_s)
	print("JSON_TELEMETRY:" + JSON.stringify(summary))
	print("PROBE VERDICT: %s" % ("PASS" if ok else "CONCERNS"))
	quit(0 if ok else 1)
