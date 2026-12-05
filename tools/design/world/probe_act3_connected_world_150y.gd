extends SceneTree
## Act III 150-Year Live Systemic-Ripple & Connected-Dialogue Verification Probe (Years 1200 -> 1350, seed 101).
##
## Runs two deterministic 150-year (600-season) simulations on seed 101 against the REAL merged Act III data & L10n:
## - Pass A (Unintervened Baseline, 1200 -> 1350): 0 player flags; verifies 108/108 scripted events,
##   MoneyLedger |gap|_max < 1e-6, d_scale in band, 7/7 great sects active, and live DialogueVoice VI+EN.
## - Pass B (Player-Agency Systemic-Ripple Run, 1200 -> 1350): enables one non-conflicting authored
##   intervention branch per ripple-bearing event; verifies LIVE across 150 years:
##     1. 108/108 world_scripted_events fired cleanly (0 missed_due, 0 skipped_no_branch).
##     2. sect_relations mutations fired (> 0) and sects[].attitude visibly diverged vs Pass A.
##     3. market_shock mutations fired (> 0), event_shocks applied & expired past expires_season,
##        AND MoneyLedger |gap|_max < 1e-6 held across all 600 seasons.
##     4. place_scar mutations fired (> 0) with real MapChange.scar records on places.
##     5. Live DialogueVoice against REAL merged assets/data/npc_dialogue_lines.json (VI) AND
##        assets/data/l10n/en/npc_dialogue_lines.json (EN):
##        - pick_world_reaction(...) returns live, token-clean VI & EN reactions to active world flags
##        - pick_bond_reaction(...) returns live, token-clean VI & EN reactions for dao_lu/friend/rival
##          with iconic cast (+ self-gossip guard)
##        - pick_regional_rumour(...) returns live, token-clean VI & EN rumors across ALL 20/20 regions
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/design/world/probe_act3_connected_world_150y.gd

const _WorldSim := preload("res://tools/balance/world_sim.gd")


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


static func _branch_has_ripple(br: Dictionary) -> bool:
	var mut: Dictionary = Dictionary(br.get("mutations", {}))
	var sr: Variant = mut.get("sect_relations", null)
	var ms: Variant = mut.get("market_shock", null)
	var rp: Variant = mut.get("reveal_places", null)
	var ps: Variant = mut.get("place_scar", null)
	if sr is Array and not (sr as Array).is_empty():
		return true
	if (ms is Array and not (ms as Array).is_empty()) or (ms is Dictionary and not (ms as Dictionary).is_empty()):
		return true
	if rp is Array and not (rp as Array).is_empty():
		return true
	if (ps is Array and not (ps as Array).is_empty()) or (ps is Dictionary and not (ps as Dictionary).is_empty()):
		return true
	return false


static func _seed_agency_flags(db: WorldDB, gd: GameData) -> Dictionary:
	var chosen_flags: Dictionary = {}
	var forbidden_set: Dictionary = {}
	var targeted_events: int = 0
	for ev_v in Array(gd.world_scripted_events().get("events", [])):
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		for br_v in Array(ev.get("branches", [])):
			if not (br_v is Dictionary):
				continue
			var br: Dictionary = br_v as Dictionary
			if not _branch_has_ripple(br):
				continue
			var reqs: Array = Array(br.get("requires_flags", []))
			if reqs.is_empty():
				continue
			var forbs: Array = Array(br.get("forbidden_flags", []))
			var conflict: bool = false
			for rf_v in reqs:
				var rf: String = str(rf_v).strip_edges()
				if rf != "" and forbidden_set.has(rf):
					conflict = true
					break
			for ff_v in forbs:
				var ff: String = str(ff_v).strip_edges()
				if ff != "" and chosen_flags.has(ff):
					conflict = true
					break
			if conflict:
				continue
			for rf_v in reqs:
				var rf: String = str(rf_v).strip_edges()
				if rf != "":
					chosen_flags[rf] = true
			for ff_v in forbs:
				var ff: String = str(ff_v).strip_edges()
				if ff != "":
					forbidden_set[ff] = true
			targeted_events += 1
			break
	for fl in chosen_flags.keys():
		ScriptedWorldEvents.set_world_flag(db, str(fl), true)
	return {"flags_set": chosen_flags.size(), "targeted_events": targeted_events}


static func _run_sim(gd: GameData, tree: DaoDoTree, years: int, seed_agency: bool) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, "101")
	if not builder.errors.is_empty():
		return {"ok": false, "errors": builder.errors}

	var agency_info := {"flags_set": 0, "targeted_events": 0}
	if seed_agency:
		agency_info = _seed_agency_flags(db, gd)

	var init_sect_att: Dictionary = {}
	for srec in db.all("sects"):
		init_sect_att[str(srec.id)] = Dictionary(srec.get("attitude", {})).duplicate(true)

	var init_scar_count: int = 0
	for prec in db.all("places"):
		init_scar_count += Array(prec.get("scars", [])).size()

	var ticker: WorldTicker = _WorldSim.wire_ticker(gd, db, tree, false)
	var money := MoneyLedger.new(db)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var start_year: int = builder.current_year

	var gap_max_abs: float = 0.0
	var d_scale_min: float = INF
	var d_scale_max: float = -INF
	var econ_cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var ds_lo: float = float(econ_cfg.get("d_scale_min", 0.5))
	var ds_hi: float = float(econ_cfg.get("d_scale_max", 2.0))
	var d_scale_in_band: bool = true
	var ds_samples: int = 0
	var seasons_with_active_shocks: int = 0
	var max_concurrent_active_shocks: int = 0

	var year: int = start_year
	for y in years:
		for s in spy:
			var abs_s: int = year * spy + s
			ticker.tick(rng, year, s)
			var sc: Dictionary = money.season_check()
			gap_max_abs = maxf(gap_max_abs, absf(float(sc.gap)))
			var ec: Dictionary = db.get_record("world", "w_economy")
			if ec.has("d_scale"):
				var ds: float = float(ec["d_scale"])
				ds_samples += 1
				d_scale_min = minf(d_scale_min, ds)
				d_scale_max = maxf(d_scale_max, ds)
				if ds < ds_lo - 1e-6 or ds > ds_hi + 1e-6:
					d_scale_in_band = false
			var active_now: int = 0
			for mk in db.all(WorldEconomy.TABLE):
				for sh_v in Array(mk.get("event_shocks", [])):
					if sh_v is Dictionary and int((sh_v as Dictionary).get("expires_season", -1)) > abs_s:
						active_now += 1
			if active_now > 0:
				seasons_with_active_shocks += 1
				max_concurrent_active_shocks = maxi(max_concurrent_active_shocks, active_now)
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

	# Ripple counts from logged scripted events
	var ripple_events_logged: int = 0
	var total_sr_muts: int = 0
	var total_ms_muts: int = 0
	var total_rp_muts: int = 0
	var total_ps_muts: int = 0
	for ev_rec in db.all("events"):
		var data: Dictionary = Dictionary(ev_rec.get("data", {}))
		if not bool(data.get("scripted", false)):
			continue
		var r_v: Variant = data.get("ripples", null)
		if r_v is Dictionary:
			var rd: Dictionary = r_v as Dictionary
			ripple_events_logged += 1
			total_sr_muts += int(rd.get("sect_relations", 0))
			total_ms_muts += int(rd.get("market_shocks", 0))
			total_rp_muts += int(rd.get("revealed_places", 0))
			total_ps_muts += int(rd.get("scarred_places", 0))

	# Snapshot final sect attitudes keyed by sect_key
	var final_sect_att_by_key: Dictionary = {}
	var sid_to_key: Dictionary = {}
	for srec in db.all("sects"):
		sid_to_key[str(srec.id)] = str(srec.get("key", srec.id))
	var att_pairs_moved_vs_1200: int = 0
	for srec in db.all("sects"):
		var sid: String = str(srec.id)
		var sk: String = str(sid_to_key[sid])
		var before_att: Dictionary = Dictionary(init_sect_att.get(sid, {}))
		var after_att: Dictionary = Dictionary(srec.get("attitude", {}))
		var keyed: Dictionary = {}
		for oid in after_att.keys():
			var ok_s: String = str(sid_to_key.get(str(oid), str(oid)))
			keyed[ok_s] = float(after_att[oid])
			if absf(float(after_att[oid]) - float(before_att.get(oid, 0.0))) > 1e-6:
				att_pairs_moved_vs_1200 += 1
		final_sect_att_by_key[sk] = keyed

	# Market shock records & expiration telemetry
	var total_market_shock_records: int = 0
	var expired_market_shocks: int = 0
	var still_active_market_shocks: int = 0
	var markets_with_shocks: int = 0
	for mk in db.all(WorldEconomy.TABLE):
		var shs: Array = Array(mk.get("event_shocks", []))
		if not shs.is_empty():
			markets_with_shocks += 1
		for sh_v in shs:
			if sh_v is Dictionary:
				total_market_shock_records += 1
				if int((sh_v as Dictionary).get("expires_season", -1)) <= final_abs_season:
					expired_market_shocks += 1
				else:
					still_active_market_shocks += 1

	# Place scars telemetry
	var final_scar_count: int = 0
	var scripted_scar_places: Array = []
	for prec in db.all("places"):
		var scars: Array = Array(prec.get("scars", []))
		final_scar_count += scars.size()
		for sc_v in scars:
			if sc_v is Dictionary:
				scripted_scar_places.append({
					"place": str(prec.get("name", prec.id)),
					"cid": int(prec.get("continent_id", 0)),
					"cause": str((sc_v as Dictionary).get("cause", "")),
					"density": snappedf(float((sc_v as Dictionary).get("density", 0.0)), 0.001),
				})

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
		"start_year": start_year,
		"end_year": year,
		"final_abs_season": final_abs_season,
		"wall_s": snappedf(wall_s, 0.1),
		"agency": agency_info,
		"final_sect_att_by_key": final_sect_att_by_key,
		"scripted_events": {
			"total": all_swe.size(),
			"due": due_count,
			"fired_branch": fired_branch,
			"skipped_dead": skipped_dead,
			"skipped_no_branch": skipped_no_branch,
			"missed_due": missed_due.size(),
		},
		"systemic_ripples": {
			"ripple_events_logged": ripple_events_logged,
			"sect_relations_fired": total_sr_muts,
			"sect_attitude_pairs_moved_vs_1200": att_pairs_moved_vs_1200,
			"market_shocks_fired": total_ms_muts,
			"market_shock_records_total": total_market_shock_records,
			"markets_with_shocks": markets_with_shocks,
			"seasons_with_active_shocks": seasons_with_active_shocks,
			"max_concurrent_active_shocks": max_concurrent_active_shocks,
			"market_shocks_expired_by_1350": expired_market_shocks,
			"market_shocks_active_at_1350": still_active_market_shocks,
			"reveal_places_fired": total_rp_muts,
			"place_scars_fired": total_ps_muts,
			"place_scars_before": init_scar_count,
			"place_scars_after": final_scar_count,
			"scripted_place_scars_applied": scripted_scar_places.size(),
			"scripted_place_scars_sample": scripted_scar_places.slice(0, 5),
		},
		"macro_economy": {
			"money_gap_max_abs": gap_max_abs,
			"d_scale_min": snappedf(d_scale_min, 0.001),
			"d_scale_max": snappedf(d_scale_max, 0.001),
			"d_scale_in_band": d_scale_in_band,
			"great_sects_active": great_active,
			"great_sects_collapsed": great_collapsed,
		},
	}


static func _probe_dialogue_voice(gd: GameData, db: WorldDB, final_abs_season: int, vi_lines: Dictionary, en_l10n_lines: Dictionary) -> Dictionary:
	var sect_by_key: Dictionary = {}
	for srec in db.all("sects"):
		var sk: String = str(srec.get("key", ""))
		if sk != "":
			sect_by_key[sk] = str(srec.id)

	var cast_by_key: Dictionary = {}
	var npcs_by_sect_key: Dictionary = {}
	for p in db.all("people"):
		var ck: String = str(p.get("cast_key", "")).strip_edges()
		if ck != "" and not cast_by_key.has(ck):
			cast_by_key[ck] = p
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)):
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				var srec: Dictionary = db.peek_record("sects", sid)
				var sk: String = str(srec.get("key", ""))
				if sk != "":
					if not npcs_by_sect_key.has(sk):
						npcs_by_sect_key[sk] = []
					(npcs_by_sect_key[sk] as Array).append(p)

	var first_place: Dictionary = db.all("places")[0]
	var probe_player_id: String = db.add("people", {
		"name": "Lâm Uyên",
		"gender": "male",
		"age": 35.0,
		"alive": true,
		"realm_index": 2,
		"stage": 0,
		"sect_id": "",
		"sect_rank": "",
		"location_id": str(first_place.id),
		"is_player": true,
		"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
	})
	var probe_player: Dictionary = db.get_record("people", probe_player_id)

	var vi_opts := {"locale": "vi", "address_mode": "relational"}
	var en_opts := {"locale": "en", "address_mode": "vocative_en"}

	# 1. pick_world_reaction across live active world flags in VI and EN
	var wfl_vi_hits: Dictionary = {}
	var wfl_en_hits: Dictionary = {}
	var wfl_token_errors: Array = []
	var wfl_samples: Array = []
	var test_speakers: Array = []
	for sk in sect_by_key.keys():
		var arr: Array = Array(npcs_by_sect_key.get(sk, []))
		if not arr.is_empty():
			test_speakers.append(arr[0])

	var region_place: Dictionary = {}
	for prec in db.all("places"):
		var rid_str: String = str(prec.get("region_id", "")).strip_edges()
		if rid_str != "":
			var rrec: Dictionary = db.peek_record("regions", rid_str)
			var rcid: int = int(rrec.get("continent_id", 0)) if not rrec.is_empty() else 0
			if rcid > 0 and not region_place.has(rcid):
				region_place[rcid] = prec

	for spk in test_speakers:
		for verb in ["greet", "news"]:
			var r_vi: Dictionary = DialogueVoice.pick_world_reaction(gd, db, spk, probe_player, verb, "accept", {}, 101, final_abs_season, vi_lines, vi_opts)
			var r_en: Dictionary = DialogueVoice.pick_world_reaction(gd, db, spk, probe_player, verb, "accept", {}, 101, final_abs_season, en_l10n_lines, en_opts)
			if not r_vi.is_empty():
				var rid_v: String = str(r_vi.get("reaction_id", ""))
				var txt_v: String = str(r_vi.get("text", ""))
				wfl_vi_hits[rid_v] = txt_v
				if _has_leftover_token(txt_v):
					wfl_token_errors.append("wfl VI leftover token in %s: %s" % [rid_v, txt_v])
			if not r_en.is_empty():
				var rid_e: String = str(r_en.get("reaction_id", ""))
				var txt_e: String = str(r_en.get("text", ""))
				wfl_en_hits[rid_e] = txt_e
				if _has_leftover_token(txt_e):
					wfl_token_errors.append("wfl EN leftover token in %s: %s" % [rid_e, txt_e])
			if not r_vi.is_empty() and not r_en.is_empty() and wfl_samples.size() < 4:
				var rid_s: String = str(r_vi.get("reaction_id", ""))
				var dup: bool = false
				for ex in wfl_samples:
					if str(ex.id) == rid_s:
						dup = true
						break
				if not dup:
					wfl_samples.append({"id": rid_s, "vi": str(r_vi.text), "en": str(r_en.text)})

	# 2. pick_bond_reaction for dao_lu, friend, rival + self-gossip guard
	var bond_entries: Array = Array(vi_lines.get("bond_lines", []))
	var bond_targets_by_kind: Dictionary = {}
	for be_v in bond_entries:
		if not (be_v is Dictionary):
			continue
		var be: Dictionary = be_v as Dictionary
		var tck: String = str(be.get("target_cast_key", ""))
		if not cast_by_key.has(tck):
			continue
		var tkinds: Array = Array(be.get("tie_kinds", []))
		for wanted in ["dao_lu", "friend", "rival"]:
			if tkinds.has(wanted) and not bond_targets_by_kind.has(wanted):
				var ssects: Array = Array(be.get("speaker_sect_keys", []))
				var speaker: Dictionary = {}
				if ssects.is_empty():
					for spk in test_speakers:
						if str(spk.get("cast_key", "")) != tck:
							speaker = spk
							break
				else:
					for ssk in ssects:
						for spk in Array(npcs_by_sect_key.get(str(ssk), [])):
							if str(spk.get("cast_key", "")) != tck:
								speaker = spk
								break
						if not speaker.is_empty():
							break
				if not speaker.is_empty():
					bond_targets_by_kind[wanted] = {"entry": be, "target": cast_by_key[tck], "speaker": speaker}

	var bond_results: Dictionary = {}
	var bond_token_errors: Array = []
	var self_gossip_guard_ok: bool = true
	for wanted in ["dao_lu", "friend", "rival"]:
		if not bond_targets_by_kind.has(wanted):
			bond_results[wanted] = {"ok": false, "reason": "no_candidate"}
			continue
		var cfg: Dictionary = bond_targets_by_kind[wanted]
		var target_rec: Dictionary = cfg.target
		var tpid: String = str(target_rec.id)
		var tck: String = str(target_rec.get("cast_key", ""))
		var spk: Dictionary = cfg.speaker
		if wanted == "dao_lu":
			Ties.add_pinned(gd, db, probe_player_id, tpid, "dao_lu", final_abs_season, true)
		else:
			Ties.write_soft(gd, db, probe_player_id, tpid, wanted, 60, final_abs_season, {"cause": {"kind": "probe"}})
		var be_verbs: Array = Array((cfg.entry as Dictionary).get("verbs", ["greet"]))
		var v_use: String = str(be_verbs[0]) if not be_verbs.is_empty() else "greet"
		var b_opts_vi: Dictionary = vi_opts.duplicate()
		b_opts_vi["target_cast_key"] = tck
		var b_opts_en: Dictionary = en_opts.duplicate()
		b_opts_en["target_cast_key"] = tck
		var r_vi: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, spk, probe_player, v_use, "accept", {}, 101, final_abs_season, vi_lines, b_opts_vi)
		var r_en: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, spk, probe_player, v_use, "accept", {}, 101, final_abs_season, en_l10n_lines, b_opts_en)
		var self_vi: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, target_rec, probe_player, v_use, "accept", {}, 101, final_abs_season, vi_lines, b_opts_vi)
		if not self_vi.is_empty():
			self_gossip_guard_ok = false
		var vi_txt: String = str(r_vi.get("text", ""))
		var en_txt: String = str(r_en.get("text", ""))
		if _has_leftover_token(vi_txt):
			bond_token_errors.append("bond %s VI leftover token: %s" % [wanted, vi_txt])
		if _has_leftover_token(en_txt):
			bond_token_errors.append("bond %s EN leftover token: %s" % [wanted, en_txt])
		bond_results[wanted] = {
			"ok": (not r_vi.is_empty() and not r_en.is_empty() and not _has_leftover_token(vi_txt) and not _has_leftover_token(en_txt)),
			"target_cast_key": tck,
			"reaction_id": str(r_vi.get("reaction_id", "")),
			"vi": vi_txt,
			"en": en_txt,
		}

	# 3. pick_regional_rumour across ALL 20/20 continent regions in BOTH VI and EN
	var rr_vi_regions_hit: int = 0
	var rr_en_regions_hit: int = 0
	var rr_missing_vi: Array = []
	var rr_missing_en: Array = []
	var rr_token_errors: Array = []
	var rr_samples: Array = []
	var region_cids: Array = region_place.keys()
	region_cids.sort()
	for rcid_v in region_cids:
		var rcid: int = int(rcid_v)
		var pl: Dictionary = region_place[rcid]
		var loc_npc := {
			"id": "probe_reg_npc_%d" % rcid,
			"name": "Hành Khách %d" % rcid,
			"gender": "male",
			"age": 30.0,
			"alive": true,
			"realm_index": 1,
			"stage": 0,
			"sect_id": "",
			"location_id": str(pl.id),
			"attitude": 10,
			"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
		}
		var rr_vi: Dictionary = DialogueVoice.pick_regional_rumour(gd, db, loc_npc, final_abs_season, [], vi_lines, 101)
		var rr_en: Dictionary = DialogueVoice.pick_regional_rumour(gd, db, loc_npc, final_abs_season, [], en_l10n_lines, 101)
		if not rr_vi.is_empty() and str(rr_vi.get("text", "")) != "":
			rr_vi_regions_hit += 1
			if _has_leftover_token(str(rr_vi.text)):
				rr_token_errors.append("rr VI reg %d leftover token: %s" % [rcid, str(rr_vi.text)])
		else:
			rr_missing_vi.append(rcid)
		if not rr_en.is_empty() and str(rr_en.get("text", "")) != "":
			rr_en_regions_hit += 1
			if _has_leftover_token(str(rr_en.text)):
				rr_token_errors.append("rr EN reg %d leftover token: %s" % [rcid, str(rr_en.text)])
		else:
			rr_missing_en.append(rcid)
		if rr_samples.size() < 3 and not rr_vi.is_empty() and not rr_en.is_empty():
			rr_samples.append({"region_id": rcid, "id": str(rr_vi.id), "vi": str(rr_vi.text), "en": str(rr_en.text)})

	return {
		"world_flag_reactions_vi_distinct": wfl_vi_hits.size(),
		"world_flag_reactions_en_distinct": wfl_en_hits.size(),
		"world_flag_token_errors": wfl_token_errors,
		"world_flag_samples": wfl_samples,
		"bond_reactions": bond_results,
		"bond_self_gossip_guard_ok": self_gossip_guard_ok,
		"bond_token_errors": bond_token_errors,
		"regional_rumours_regions_total": region_cids.size(),
		"regional_rumours_vi_regions_hit": rr_vi_regions_hit,
		"regional_rumours_en_regions_hit": rr_en_regions_hit,
		"regional_rumours_missing_vi": rr_missing_vi,
		"regional_rumours_missing_en": rr_missing_en,
		"regional_rumours_token_errors": rr_token_errors,
		"regional_rumours_samples": rr_samples,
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

	var vi_lines: Dictionary = _load_json("res://assets/data/npc_dialogue_lines.json")
	var en_l10n_lines: Dictionary = _load_json("res://assets/data/l10n/en/npc_dialogue_lines.json")
	if vi_lines.is_empty() or en_l10n_lines.is_empty():
		printerr("FAILED TO LOAD merged npc_dialogue_lines overlays")
		quit(1)
		return

	var tree := DaoDoTree.load_map(gd)
	var years: int = _parse_years_arg(OS.get_cmdline_user_args(), 150)

	# Pass A: Unintervened 150-year baseline (0 player flags)
	var pass_a: Dictionary = _run_sim(gd, tree, years, false)
	if not bool(pass_a.get("ok", false)):
		printerr("PASS A BUILDER ERRORS: %s" % str(pass_a.get("errors", [])))
		quit(1)
		return

	# Pass B: Player-Agency 150-year systemic-ripple run (non-conflicting ripple branches enabled)
	var pass_b: Dictionary = _run_sim(gd, tree, years, true)
	if not bool(pass_b.get("ok", false)):
		printerr("PASS B BUILDER ERRORS: %s" % str(pass_b.get("errors", [])))
		quit(1)
		return

	# Compare sect attitudes between Pass B (ripples active) and Pass A (baseline)
	var att_a: Dictionary = pass_a.final_sect_att_by_key
	var att_b: Dictionary = pass_b.final_sect_att_by_key
	var att_diverged_pairs: int = 0
	var att_max_divergence: float = 0.0
	var att_divergence_samples: Array = []
	for sk in att_b.keys():
		var map_b: Dictionary = Dictionary(att_b[sk])
		var map_a: Dictionary = Dictionary(att_a.get(sk, {}))
		for ok_s in map_b.keys():
			var vb: float = float(map_b[ok_s])
			var va: float = float(map_a.get(ok_s, 0.0))
			var diff: float = vb - va
			if absf(diff) > 1e-6:
				att_diverged_pairs += 1
				att_max_divergence = maxf(att_max_divergence, absf(diff))
				if att_divergence_samples.size() < 8:
					att_divergence_samples.append("%s<->%s: base=%.1f -> agency=%.1f (%+.1f)" % [str(sk), str(ok_s), va, vb, diff])

	# Live DialogueVoice verification on Pass B (live 150-year world with active flags)
	var dv_b: Dictionary = _probe_dialogue_voice(gd, pass_b.db as WorldDB, int(pass_b.final_abs_season), vi_lines, en_l10n_lines)

	var bond_all_ok: bool = true
	for k in ["dao_lu", "friend", "rival"]:
		if not bool(Dictionary(Dictionary(dv_b.bond_reactions).get(k, {})).get("ok", false)):
			bond_all_ok = false

	var swe_a: Dictionary = pass_a.scripted_events
	var swe_b: Dictionary = pass_b.scripted_events
	var econ_a: Dictionary = pass_a.macro_economy
	var econ_b: Dictionary = pass_b.macro_economy
	var rip_a: Dictionary = pass_a.systemic_ripples
	var rip_b: Dictionary = pass_b.systemic_ripples

	var ok: bool = (
		int(swe_a.missed_due) == 0 and int(swe_a.skipped_no_branch) == 0 and int(swe_a.due) == 108
		and int(swe_b.missed_due) == 0 and int(swe_b.skipped_no_branch) == 0 and int(swe_b.due) == 108
		and float(econ_a.money_gap_max_abs) < 1e-6 and bool(econ_a.d_scale_in_band) and (econ_a.great_sects_collapsed as Array).is_empty()
		and float(econ_b.money_gap_max_abs) < 1e-6 and bool(econ_b.d_scale_in_band) and (econ_b.great_sects_collapsed as Array).is_empty()
		and int(rip_a.sect_relations_fired) > 0
		and int(rip_a.market_shocks_fired) > 0
		and int(rip_a.place_scars_fired) > 0
		and int(rip_b.sect_relations_fired) > 0
		and att_diverged_pairs > 0
		and int(rip_b.market_shocks_fired) > 0
		and int(rip_b.market_shock_records_total) > 0
		and int(rip_b.market_shocks_expired_by_1350) > 0
		and int(rip_b.place_scars_fired) > 0
		and int(rip_b.scripted_place_scars_applied) > 0
		and int(dv_b.world_flag_reactions_vi_distinct) > 0
		and int(dv_b.world_flag_reactions_en_distinct) > 0
		and (dv_b.world_flag_token_errors as Array).is_empty()
		and bond_all_ok
		and bool(dv_b.bond_self_gossip_guard_ok)
		and (dv_b.bond_token_errors as Array).is_empty()
		and int(dv_b.regional_rumours_vi_regions_hit) == 20
		and int(dv_b.regional_rumours_en_regions_hit) == 20
		and (dv_b.regional_rumours_token_errors as Array).is_empty()
	)

	var total_wall_s: float = float(Time.get_ticks_msec() - t_all) / 1000.0
	var summary := {
		"verdict": "PASS" if ok else "CONCERNS",
		"total_wall_s": snappedf(total_wall_s, 0.1),
		"years": years,
		"pass_a_baseline": {
			"wall_s": pass_a.wall_s,
			"scripted_events": swe_a,
			"systemic_ripples": rip_a,
			"macro_economy": econ_a,
		},
		"pass_b_player_agency_ripples": {
			"wall_s": pass_b.wall_s,
			"agency": pass_b.agency,
			"scripted_events": swe_b,
			"systemic_ripples": rip_b,
			"sect_attitude_divergence_vs_baseline": {
				"pairs_diverged": att_diverged_pairs,
				"max_abs_divergence": snappedf(att_max_divergence, 0.1),
				"samples": att_divergence_samples,
			},
			"macro_economy": econ_b,
		},
		"dialogue_voice_live": dv_b,
	}

	print("=== ACT III 150-YEAR CONNECTED-WORLD PROBE (seed 101, 1200 -> 1350, %.1fs) ===" % total_wall_s)
	print("JSON_TELEMETRY:" + JSON.stringify(summary))
	print("PROBE VERDICT: %s" % ("PASS" if ok else "CONCERNS"))
	quit(0 if ok else 1)
