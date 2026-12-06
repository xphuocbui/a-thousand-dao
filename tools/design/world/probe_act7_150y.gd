extends SceneTree
## Act VII 150-Year Full Acts I–VII Deep-Weave Probe (Years 1200 -> 1350, seed 101).
##
## Runs a deterministic 150-year (600-season) simulation on seed 101 against the REAL merged
## Acts I–VII live data (`world_scripted_events.json`, `cast_life_events.json`, `events_stories.json`,
## `events_hooks.json`, `quest_templates.json`, `npc_dialogue_lines.json`, `world_place_lore.json`,
## `l10n/{vi,en}/`) and verifies LIVE:
##   1. 240+ `world_scripted_events` fired cleanly (0 missed, 0 skipped_dead, 0 skipped_no_branch)
##      and 16/16 timed arrivals spawned cleanly (valid record, power > 0, portrait WebP, cl_arrived_* flag).
##   2. `CastLifeEngine` cross-act deep weave across all 150+ scenarios (Act IV + Act VI `cl_dw_01..24` + Act VII `cl_a7_*`):
##      - Distinct & fire counts cleanly separated across Act IV, Act VI, and Act VII (`act7_distinct >= 20`)
##      - Courtships `court_01..12` (including next-gen `court_09..12`) progression across Spark / Trial / Vow `dao_lu`
##      - 0 leftover `{tokens}` across all logged cast-life headlines & texts
##   3. Full `DialogueVoice` sanity sweep in BOTH VI (`l10n/vi/`) & EN (`l10n/en/`):
##      - 551+ `person_lines`, 200+ `bond_lines`, 290+ `world_flag_lines`, 240+ `regional_rumours` (12+/region across 20/20 regions)
##      - 0 leftover `{tokens}` across all sweeps
##   4. Full `world_place_lore.json` bilingual coverage: 1,494/1,494 non-empty distinct VI/EN across `look`, `lore`, and `history`.
##   5. Macro invariants:
##      - Y1260 `s1` (Thiên Xu Tông) `state == "thriving"` & `0` wars
##      - 7/7 great sects active across 150y (0 collapsed)
##      - `d_scale_in_band == true` from live `WorldEconomy.TABLE` `"mk_calibration"` (`0.5..3.0`)
##      - `MoneyLedger` `rel |gap| < 1e-11`
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/design/world/probe_act7_150y.gd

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


static func _classify_scenario_bucket(sc_id: String) -> String:
	if sc_id.begins_with("cl_a7_"):
		return "act7"
	if sc_id.begins_with("cl_dw_"):
		var num: int = int(sc_id.substr(6, 2))
		if num >= 1 and num <= 12:
			return "act6_v_reactive"
		if num >= 13 and num <= 18:
			return "act6_sequel_chain"
		if num >= 19 and num <= 24:
			return "act6_cross_gen"
		return "act6_other"
	if sc_id.begins_with("cl_exp_"):
		return "act4_exp"
	if sc_id.begins_with("cl_war_"):
		return "act4_war"
	if sc_id.begins_with("cl_cul_"):
		return "act4_cul"
	if sc_id.begins_with("cl_bnd_"):
		return "act4_bnd"
	return "other"


static func _probe_full_dialogue_sweep(
	gd: GameData,
	db: WorldDB,
	final_abs_season: int,
	vi_lines: Dictionary,
	en_lines: Dictionary
) -> Dictionary:
	var first_place: Dictionary = db.all("places")[0]
	var default_place_id: String = str(first_place.id)

	var player_id: String = db.add("people", {
		"name": "Lâm Uyên",
		"gender": "male",
		"age": 26.0,
		"alive": true,
		"realm_index": 2,
		"stage": 0,
		"lifespan": 500.0,
		"sect_id": "",
		"sect_rank": "",
		"location_id": default_place_id,
		"is_player": true,
		"linh_thach": 0.0,
		"money": 0.0,
		"met_list": [],
		"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
	})
	var player: Dictionary = db.get_record("people", player_id)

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

	var person_by_ck: Dictionary = {}
	for p_rec in db.all("people"):
		var ck_s: String = str(p_rec.get("cast_key", ""))
		if ck_s != "" and not person_by_ck.has(ck_s):
			person_by_ck[ck_s] = p_rec

	var vi_opts_pl := {"locale": "vi", "address_mode": "relational", "reactive_context": false}
	var en_opts_pl := {"locale": "en", "address_mode": "vocative_en", "reactive_context": false}
	var vi_opts_rx := {"locale": "vi", "address_mode": "relational"}
	var en_opts_rx := {"locale": "en", "address_mode": "vocative_en"}

	var total_token_errors: int = 0

	# -------------------------------------------------------------------------
	# 1. Sweep ALL 90/90 person_lines (VI + EN across every defined verb/result)
	# -------------------------------------------------------------------------
	var pl_vi_map: Dictionary = Dictionary(vi_lines.get("person_lines", {}))
	var pl_en_map: Dictionary = Dictionary(en_lines.get("person_lines", {}))
	var pl_keys: Array = pl_vi_map.keys()
	pl_keys.sort()

	var pl_vi_ok: int = 0
	var pl_en_ok: int = 0
	var pl_errors: Array = []
	for ck_v in pl_keys:
		var ck: String = str(ck_v)
		var npc: Dictionary = Dictionary(person_by_ck.get(ck, {}))
		if npc.is_empty():
			npc = {
				"id": "stub_pl_" + ck,
				"cast_key": ck,
				"name": ck,
				"gender": "female",
				"alive": true,
				"realm_index": 2,
				"stage": 0,
				"sect_id": "",
				"location_id": default_place_id,
				"attitude": 10,
				"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
			}
		var ok_vi: bool = true
		var ok_en: bool = true
		var vmap_vi: Dictionary = Dictionary(pl_vi_map.get(ck, {}))
		for verb_v in vmap_vi.keys():
			var verb_s: String = str(verb_v)
			var rmap_vi: Dictionary = Dictionary(vmap_vi.get(verb_v, {}))
			for res_v in rmap_vi.keys():
				var res_s: String = str(res_v)
				var rv: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, verb_s, res_s, {}, 101, final_abs_season, vi_lines, vi_opts_pl)
				var re: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, verb_s, res_s, {}, 101, final_abs_season, en_lines, en_opts_pl)
				var tv: String = str(rv.get("text", ""))
				var te: String = str(re.get("text", ""))
				if str(rv.get("key", "")) != "person:" + ck or tv == "" or _has_leftover_token(tv):
					ok_vi = false
					if _has_leftover_token(tv):
						total_token_errors += 1
					pl_errors.append("pl VI fail %s/%s/%s: key=%s text=%s" % [ck, verb_s, res_s, str(rv.get("key", "")), tv])
				if str(re.get("key", "")) != "person:" + ck or te == "" or _has_leftover_token(te):
					ok_en = false
					if _has_leftover_token(te):
						total_token_errors += 1
					pl_errors.append("pl EN fail %s/%s/%s: key=%s text=%s" % [ck, verb_s, res_s, str(re.get("key", "")), te])
		if ok_vi:
			pl_vi_ok += 1
		if ok_en:
			pl_en_ok += 1

	# -------------------------------------------------------------------------
	# 2. Sweep ALL 66/66 bond_lines (VI + EN)
	# -------------------------------------------------------------------------
	var bl_vi_arr: Array = Array(vi_lines.get("bond_lines", []))
	var bl_en_by_id: Dictionary = {}
	for e_v in Array(en_lines.get("bond_lines", [])):
		if e_v is Dictionary:
			bl_en_by_id[str((e_v as Dictionary).get("id", ""))] = e_v

	var bl_vi_ok: int = 0
	var bl_en_ok: int = 0
	var bl_errors: Array = []
	var bl_samples: Array = []

	for b_v in bl_vi_arr:
		var entry: Dictionary = b_v as Dictionary
		var bid: String = str(entry.get("id", ""))
		var tck: String = str(entry.get("target_cast_key", ""))
		var tie_kinds: Array = Array(entry.get("tie_kinds", ["friend"]))
		var tk0: String = str(tie_kinds[0]) if not tie_kinds.is_empty() else "friend"

		var orig_target: Dictionary = Dictionary(person_by_ck.get(tck, {}))
		var b_player_id: String = db.add("people", {
			"name": "Lâm Uyên",
			"gender": "male",
			"age": 26.0,
			"alive": true,
			"realm_index": 2,
			"stage": 0,
			"lifespan": 500.0,
			"sect_id": "",
			"sect_rank": "",
			"location_id": default_place_id,
			"is_player": true,
			"linh_thach": 0.0,
			"money": 0.0,
			"met_list": [],
			"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
		})
		var b_player: Dictionary = db.get_record("people", b_player_id)
		var target_pid: String = db.add("people", {
			"name": str(orig_target.get("name", tck)) if not orig_target.is_empty() else tck,
			"cast_key": tck,
			"gender": str(orig_target.get("gender", "female")) if not orig_target.is_empty() else "female",
			"age": 25.0,
			"alive": true,
			"realm_index": 2,
			"stage": 0,
			"sect_id": str(orig_target.get("sect_id", "")) if not orig_target.is_empty() else "",
			"location_id": default_place_id,
			"attitude": 60,
			"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
		})

		# Establish matching isolated tie between b_player and living target_pid
		if tk0 in Ties.PINNED:
			Ties.add_pinned(gd, db, b_player_id, target_pid, tk0, final_abs_season, true)
		elif tk0 == "master":
			Ties.set_master(gd, db, b_player_id, target_pid, final_abs_season)
		elif tk0 == "disciple":
			Ties.set_master(gd, db, target_pid, b_player_id, final_abs_season)
		elif tk0 in Ties.SOFT:
			Ties.write_soft(gd, db, b_player_id, target_pid, tk0, 60, final_abs_season, {"deed": true})
		elif tk0 == "debt":
			Ties.write_debt(gd, db, b_player_id, target_pid, 60, final_abs_season, {})
		elif tk0 == "feud":
			Ties.write_soft(gd, db, b_player_id, target_pid, "enmity", 60, final_abs_season, {"deed": true})
			var ft_rec: Dictionary = db.tie_between(b_player_id, target_pid)
			if not ft_rec.is_empty():
				ft_rec["feud"] = {"cause": "probe"}
				db.put("ties", ft_rec)
		elif tk0 == "favour":
			Ties.write_soft(gd, db, b_player_id, target_pid, "friend", 40, final_abs_season, {"deed": true})
			var fav_rec: Dictionary = db.tie_between(b_player_id, target_pid)
			if not fav_rec.is_empty():
				fav_rec["favour"] = "probe"
				db.put("ties", fav_rec)

		var ssks: Array = Array(entry.get("speaker_sect_keys", entry.get("sect_keys", [])))
		var rids: Array = Array(entry.get("region_ids", []))
		var verbs: Array = Array(entry.get("verbs", ["greet"]))
		var results: Array = Array(entry.get("results", ["accept"]))
		var spk_sect_id: String = str(sect_by_key.get(str(ssks[0]), "")) if not ssks.is_empty() else ""
		var spk_place_id: String = str(place_by_reg_cid.get(int(rids[0]), default_place_id)) if not rids.is_empty() else default_place_id
		var spk := {
			"id": "probe_bl_spk_" + bid,
			"cast_key": "probe_speaker_distinct",
			"name": "Đồng Môn",
			"gender": "male",
			"age": 30.0,
			"alive": true,
			"realm_index": 1,
			"stage": 0,
			"sect_id": spk_sect_id,
			"location_id": spk_place_id,
			"attitude": 15,
			"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
		}
		var verb_use: String = str(verbs[0]) if not verbs.is_empty() else "greet"
		var res_use: String = str(results[0]) if not results.is_empty() else "accept"

		var single_vi: Dictionary = vi_lines.duplicate(false)
		single_vi["bond_lines"] = [entry]
		var single_en: Dictionary = en_lines.duplicate(false)
		var en_entry: Variant = bl_en_by_id.get(bid, null)
		single_en["bond_lines"] = [en_entry] if en_entry is Dictionary else []

		var r_vi: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, spk, b_player, verb_use, res_use, {}, 101, final_abs_season, single_vi, vi_opts_rx)
		var r_en: Dictionary = DialogueVoice.pick_bond_reaction(gd, db, spk, b_player, verb_use, res_use, {}, 101, final_abs_season, single_en, en_opts_rx)
		var tv: String = str(r_vi.get("text", ""))
		var te: String = str(r_en.get("text", ""))

		if not r_vi.is_empty() and str(r_vi.get("reaction_id", "")) == bid and tv != "" and not _has_leftover_token(tv):
			bl_vi_ok += 1
		else:
			if _has_leftover_token(tv):
				total_token_errors += 1
			bl_errors.append("bl VI fail %s: got=%s" % [bid, str(r_vi)])
		if not r_en.is_empty() and str(r_en.get("reaction_id", "")) == bid and te != "" and not _has_leftover_token(te):
			bl_en_ok += 1
		else:
			if _has_leftover_token(te):
				total_token_errors += 1
			bl_errors.append("bl EN fail %s: got=%s" % [bid, str(r_en)])
		if bl_samples.size() < 4 and bid.begins_with("bl_2") and tv != "" and te != "":
			bl_samples.append({"id": bid, "vi": tv, "en": te})

	# -------------------------------------------------------------------------
	# 3. Sweep ALL 120/120 world_flag_lines (VI + EN)
	# -------------------------------------------------------------------------
	var all_wfl_vi: Array = Array(vi_lines.get("world_flag_lines", []))
	var wfl_en_by_id: Dictionary = {}
	for e_v in Array(en_lines.get("world_flag_lines", [])):
		if e_v is Dictionary:
			wfl_en_by_id[str((e_v as Dictionary).get("id", ""))] = e_v

	var wfl_vi_ok: int = 0
	var wfl_en_ok: int = 0
	var wfl_live_active: int = 0
	var wfl_errors: Array = []

	for entry_v in all_wfl_vi:
		var entry: Dictionary = entry_v as Dictionary
		var wid: String = str(entry.get("id", ""))
		var req_flags: Array = Array(entry.get("requires_flags", []))
		var forb_flags: Array = Array(entry.get("forbidden_flags", []))
		var all_live: bool = not req_flags.is_empty()
		for rf in req_flags:
			if not _EventStore.has_flag(db, "world", str(rf), final_abs_season):
				all_live = false
				break
		if all_live:
			for ff in forb_flags:
				if _EventStore.has_flag(db, "world", str(ff), final_abs_season):
					all_live = false
					break
		if all_live:
			wfl_live_active += 1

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
		var spk_trait: String = "calm"
		if not tones.is_empty():
			var want_tone: String = str(tones[0])
			var tmap: Dictionary = Dictionary(vi_lines.get("tone_by_trait", {}))
			for tk in tmap.keys():
				if str(tmap[tk]) == want_tone:
					spk_trait = str(tk)
					break
		var spk := {
			"id": "probe_wfl_" + wid,
			"name": "Hành Khách",
			"gender": "male",
			"age": 32.0,
			"alive": true,
			"realm_index": 1,
			"stage": 0,
			"sect_id": spk_sect_id,
			"location_id": spk_place_id,
			"attitude": 10,
			"npc_traits": {"personality": [spk_trait], "calling": "", "fate": [], "gained": []},
		}
		var verb_use: String = str(verbs[0]) if not verbs.is_empty() else "greet"
		var res_use: String = str(results[0]) if not results.is_empty() else "accept"

		var single_vi: Dictionary = vi_lines.duplicate(false)
		single_vi["world_flag_lines"] = [entry]
		var single_en: Dictionary = en_lines.duplicate(false)
		var en_entry: Variant = wfl_en_by_id.get(wid, null)
		single_en["world_flag_lines"] = [en_entry] if en_entry is Dictionary else []

		var r_vi: Dictionary = DialogueVoice.pick_world_reaction(gd, db, spk, player, verb_use, res_use, {}, 101, final_abs_season, single_vi, vi_opts_rx)
		var r_en: Dictionary = DialogueVoice.pick_world_reaction(gd, db, spk, player, verb_use, res_use, {}, 101, final_abs_season, single_en, en_opts_rx)
		var tv: String = str(r_vi.get("text", ""))
		var te: String = str(r_en.get("text", ""))

		if not r_vi.is_empty() and str(r_vi.get("reaction_id", "")) == wid and tv != "" and not _has_leftover_token(tv):
			wfl_vi_ok += 1
		else:
			if _has_leftover_token(tv):
				total_token_errors += 1
			wfl_errors.append("wfl VI fail %s: got=%s" % [wid, str(r_vi)])
		if not r_en.is_empty() and str(r_en.get("reaction_id", "")) == wid and te != "" and not _has_leftover_token(te):
			wfl_en_ok += 1
		else:
			if _has_leftover_token(te):
				total_token_errors += 1
			wfl_errors.append("wfl EN fail %s: got=%s" % [wid, str(r_en)])

		for rfs in saved_set:
			_EventStore.clear_flag(db, "world", str(rfs))
		for ffs in saved_cleared:
			_EventStore.set_flag(db, "world", str(ffs), -1, true)

	# -------------------------------------------------------------------------
	# 4. Sweep ALL 80/80 regional_rumours (4/region across 20/20 regions, VI + EN)
	#    + Verify dynamic Act IV/V rumors unlocked live at Y1350!
	# -------------------------------------------------------------------------
	var all_rr_vi: Array = Array(vi_lines.get("regional_rumours", []))
	var rr_en_by_id: Dictionary = {}
	for e_v in Array(en_lines.get("regional_rumours", [])):
		if e_v is Dictionary:
			rr_en_by_id[str((e_v as Dictionary).get("id", ""))] = e_v

	var rr_vi_ok: int = 0
	var rr_en_ok: int = 0
	var rr_by_region: Dictionary = {}
	var rr_dynamic_total: int = 0
	var rr_dynamic_live_at_1350: int = 0
	var rr_dynamic_unmet: Array = []
	var rr_errors: Array = []
	var rr_samples: Array = []

	for r_v in all_rr_vi:
		var entry: Dictionary = r_v as Dictionary
		var rid_str: String = str(entry.get("id", ""))
		var reg_cid: int = int(entry.get("region_id", 0))
		rr_by_region[reg_cid] = int(rr_by_region.get(reg_cid, 0)) + 1

		var req_flags: Array = Array(entry.get("requires_flags", []))
		var forb_flags: Array = Array(entry.get("forbidden_flags", []))
		if not req_flags.is_empty():
			rr_dynamic_total += 1
			var live_ok: bool = true
			for rf in req_flags:
				if not _EventStore.has_flag(db, "world", str(rf), final_abs_season):
					live_ok = false
					rr_dynamic_unmet.append({"id": rid_str, "missing_flag": str(rf)})
			if live_ok:
				rr_dynamic_live_at_1350 += 1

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

		var req_sect: String = str(entry.get("sect_key", ""))
		var spk_sect_id: String = str(sect_by_key.get(req_sect, "")) if req_sect != "" else ""
		var spk_place_id: String = str(place_by_reg_cid.get(reg_cid, default_place_id))
		var spk := {
			"id": "probe_rr_" + rid_str,
			"name": "Lữ Khách",
			"gender": "male",
			"age": 30.0,
			"alive": true,
			"realm_index": 1,
			"stage": 0,
			"sect_id": spk_sect_id,
			"location_id": spk_place_id,
			"attitude": 10,
			"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
		}

		var single_vi: Dictionary = vi_lines.duplicate(false)
		single_vi["regional_rumours"] = [entry]
		var single_en: Dictionary = en_lines.duplicate(false)
		var en_entry: Variant = rr_en_by_id.get(rid_str, null)
		single_en["regional_rumours"] = [en_entry] if en_entry is Dictionary else []

		var r_vi: Dictionary = DialogueVoice.pick_regional_rumour(gd, db, spk, final_abs_season, [], single_vi, 101)
		var r_en: Dictionary = DialogueVoice.pick_regional_rumour(gd, db, spk, final_abs_season, [], single_en, 101)
		var tv: String = str(r_vi.get("text", ""))
		var te: String = str(r_en.get("text", ""))

		if not r_vi.is_empty() and str(r_vi.get("id", "")) == rid_str and tv != "" and not _has_leftover_token(tv):
			rr_vi_ok += 1
		else:
			if _has_leftover_token(tv):
				total_token_errors += 1
			rr_errors.append("rr VI fail %s: got=%s" % [rid_str, str(r_vi)])
		if not r_en.is_empty() and str(r_en.get("id", "")) == rid_str and te != "" and not _has_leftover_token(te):
			rr_en_ok += 1
		else:
			if _has_leftover_token(te):
				total_token_errors += 1
			rr_errors.append("rr EN fail %s: got=%s" % [rid_str, str(r_en)])
		if rr_samples.size() < 4 and rid_str.begins_with("rr_a6_") and not req_flags.is_empty() and tv != "" and te != "":
			rr_samples.append({"id": rid_str, "region_id": reg_cid, "vi": tv, "en": te})

		for rfs in saved_set:
			_EventStore.clear_flag(db, "world", str(rfs))
		for ffs in saved_cleared:
			_EventStore.set_flag(db, "world", str(ffs), -1, true)

	var all_regions_12: bool = (rr_by_region.size() == 20)
	if all_regions_12:
		for rk in rr_by_region.keys():
			if int(rr_by_region[rk]) < 12:
				all_regions_12 = false
				break

	return {
		"person_lines": {
			"total": pl_keys.size(),
			"vi_ok": pl_vi_ok,
			"en_ok": pl_en_ok,
			"errors": pl_errors,
		},
		"bond_lines": {
			"total": bl_vi_arr.size(),
			"vi_ok": bl_vi_ok,
			"en_ok": bl_en_ok,
			"errors": bl_errors,
			"samples": bl_samples,
		},
		"world_flag_lines": {
			"total": all_wfl_vi.size(),
			"live_active_at_1350": wfl_live_active,
			"vi_ok": wfl_vi_ok,
			"en_ok": wfl_en_ok,
			"errors": wfl_errors,
		},
		"regional_rumours": {
			"total": all_rr_vi.size(),
			"regions_covered": rr_by_region.size(),
			"all_20_regions_have_12": all_regions_12,
			"dynamic_total": rr_dynamic_total,
			"dynamic_live_unlocked_at_1350": rr_dynamic_live_at_1350,
			"dynamic_unmet": rr_dynamic_unmet,
			"vi_ok": rr_vi_ok,
			"en_ok": rr_en_ok,
			"errors": rr_errors,
			"samples": rr_samples,
		},
		"leftover_token_errors": total_token_errors,
	}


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

	var vi_lines: Dictionary = _load_json("res://assets/data/l10n/vi/npc_dialogue_lines.json")
	var en_lines: Dictionary = _load_json("res://assets/data/l10n/en/npc_dialogue_lines.json")
	if vi_lines.is_empty() or en_lines.is_empty():
		printerr("FAILED TO LOAD merged npc_dialogue_lines overlays")
		quit(1)
		return

	var tree := DaoDoTree.load_map(gd)
	var uargs: PackedStringArray = OS.get_cmdline_user_args()
	var years: int = _parse_years_arg(uargs, 150)
	var seed_val: int = 101
	for i in uargs.size():
		if uargs[i] == "--seed" and i + 1 < uargs.size():
			seed_val = int(uargs[i + 1])

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, str(seed_val))
	if not builder.errors.is_empty():
		printerr("BUILDER ERRORS: %s" % str(builder.errors))
		quit(1)
		return

	var ticker: WorldTicker = _WorldSim.wire_ticker(gd, db, tree, false)
	var money := MoneyLedger.new(db)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var start_year: int = builder.current_year

	var gap_max_abs: float = 0.0
	var gap_max_rel: float = 0.0
	var cal_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_calibration")
	var cal_d_scale: Dictionary = Dictionary(cal_rec.get("d_scale", {}))
	var d_scale_min: float = INF
	var d_scale_max: float = -INF
	var d_scale_in_band: bool = not cal_d_scale.is_empty()
	for dk in cal_d_scale:
		var dv_val: float = float(cal_d_scale[dk])
		d_scale_min = minf(d_scale_min, dv_val)
		d_scale_max = maxf(d_scale_max, dv_val)
		if dv_val < 0.5 or dv_val > 3.0:
			d_scale_in_band = false
	if d_scale_min == INF:
		d_scale_min = 0.0
	if d_scale_max == -INF:
		d_scale_max = 0.0
	var s1_y1260_snapshot: Dictionary = {}
	var arrival_ties_on_spawn: Dictionary = {}

	var year: int = start_year
	for _y in years:
		for s in spy:
			ticker.tick(rng, year, s)

			# Snapshot arrival ties at spawn season
			var cl_now: Dictionary = db.get_record("world", CastLifeEngine.WORLD_STATE_ID)
			var arr_now: Dictionary = Dictionary(cl_now.get("arrivals", {}))
			for ack in arr_now.keys():
				var acks: String = str(ack)
				if not arrival_ties_on_spawn.has(acks):
					var apid: String = str(Dictionary(arr_now[ack]).get("person_id", ""))
					arrival_ties_on_spawn[acks] = db.ties_of_any(apid).size() if apid != "" else 0

			# MoneyLedger invariant
			var sc: Dictionary = money.season_check()
			var abs_g: float = absf(float(sc.gap))
			gap_max_abs = maxf(gap_max_abs, abs_g)
			gap_max_rel = maxf(gap_max_rel, abs_g / maxf(1.0, absf(float(sc.m_now))))

			# Snapshot s1 (Thiên Xu Tông) at Year 1260 (end of Year 1260)
			if year == 1260 and s == spy - 1:
				var s1: Dictionary = db.peek_record("sects", "s1")
				var wars_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
				var active_wars_list: Array = Array(wars_rec.get("wars", [])) if not wars_rec.is_empty() else []
				var s1_wars_in_table: int = 0
				for w_v in active_wars_list:
					if w_v is Dictionary:
						var wd: Dictionary = w_v as Dictionary
						if str(wd.get("a", "")) == "s1" or str(wd.get("d", "")) == "s1":
							s1_wars_in_table += 1
				s1_y1260_snapshot = {
					"year": year,
					"season": s,
					"key": str(s1.get("key", "")),
					"name": str(s1.get("name", "")),
					"status": str(s1.get("status", "")),
					"state": str(s1.get("state", "")),
					"wars_on_sect": Array(s1.get("wars", [])).size(),
					"wars_in_w_wars": s1_wars_in_table,
					"treasury": snappedf(float(s1.get("treasury", 0.0)), 0.1),
				}
		year += 1

	var final_abs_season: int = year * spy

	# -------------------------------------------------------------------------
	# 1. Audit 168/168 world_scripted_events + 16/16 timed arrivals
	# -------------------------------------------------------------------------
	var all_swe: Array = Array(gd.world_scripted_events().get("events", []))
	var fired_map: Dictionary = ScriptedWorldEvents.fired_events(db)
	var fired_branch: int = 0
	var skipped_dead_ids: Array = []
	var skipped_no_branch_ids: Array = []
	var missed_due_ids: Array = []
	for ev_v in all_swe:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var eid: String = str(ev.get("id", ""))
		if int(ev.get("year", 0)) < start_year + years and not fired_map.has(eid):
			missed_due_ids.append(eid)
		if fired_map.has(eid):
			var outcome: String = str(fired_map[eid])
			if outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD:
				skipped_dead_ids.append(eid)
			elif outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_NO_BRANCH:
				skipped_no_branch_ids.append(eid)
			else:
				fired_branch += 1

	var cle_doc: Dictionary = gd.cast_life_events()
	var cl_state: Dictionary = CastLifeEngine.state(db)
	var arrivals_map: Dictionary = Dictionary(cl_state.get("arrivals", {}))
	var courtships_map: Dictionary = Dictionary(cl_state.get("courtships", {}))
	var sc_hist_map: Dictionary = Dictionary(cl_state.get("scenario_history", {}))

	PortraitPicker.reset()
	var arrivals_total: int = Array(cle_doc.get("timed_arrivals", [])).size()
	var arrivals_fired: int = 0
	var arrivals_issues: Array = []
	for ta_v in Array(cle_doc.get("timed_arrivals", [])):
		var ta: Dictionary = ta_v as Dictionary
		var ck: String = str(ta.get("cast_key", ""))
		if not arrivals_map.has(ck):
			arrivals_issues.append("%s: did not spawn" % ck)
			continue
		arrivals_fired += 1
		var pid: String = str(Dictionary(arrivals_map[ck]).get("person_id", ""))
		var prec: Dictionary = db.peek_record("people", pid)
		if prec.is_empty():
			arrivals_issues.append("%s: missing people record" % ck)
			continue
		if float(prec.get("power", 0.0)) <= 0.0:
			arrivals_issues.append("%s: non-positive power" % ck)
		var pkey: String = PortraitPicker.key_for({"cast": ck, "realm": int(prec.get("realm_index", 0)), "age": int(prec.get("age", 20))})
		if pkey != "cast/" + ck or not ResourceLoader.exists("res://assets/portraits/" + pkey + ".webp"):
			arrivals_issues.append("%s: missing portrait %s" % [ck, pkey])
		if not _EventStore.has_flag(db, "world", "cl_arrived_" + ck, final_abs_season):
			arrivals_issues.append("%s: missing cl_arrived_%s flag" % [ck, ck])

	# -------------------------------------------------------------------------
	# 2. Audit CastLifeEngine scenarios (Act IV vs Act VI vs Act VII) & 12 courtships
	# -------------------------------------------------------------------------
	var sc_total_defined: int = Array(cle_doc.get("scenarios", [])).size()
	var sc_total_fires: int = 0
	var sc_distinct_fired: int = 0
	var act4_distinct: int = 0
	var act4_fires: int = 0
	var act6_distinct: int = 0
	var act6_fires: int = 0
	var act7_distinct: int = 0
	var act7_fires: int = 0
	var fires_by_bucket := {
		"act4_exp": 0, "act4_war": 0, "act4_cul": 0, "act4_bnd": 0,
		"act6_v_reactive": 0, "act6_sequel_chain": 0, "act6_cross_gen": 0,
		"act7": 0,
	}
	var distinct_by_bucket := {
		"act4_exp": 0, "act4_war": 0, "act4_cul": 0, "act4_bnd": 0,
		"act6_v_reactive": 0, "act6_sequel_chain": 0, "act6_cross_gen": 0,
		"act7": 0,
	}
	var act6_fired_ids: Array = []
	var act6_unfired_ids: Array = []
	var act7_fired_ids: Array = []

	for sc_v in Array(cle_doc.get("scenarios", [])):
		var sc_id: String = str((sc_v as Dictionary).get("id", ""))
		var h: Dictionary = Dictionary(sc_hist_map.get(sc_id, {}))
		var fires: int = int(h.get("fires", 0))
		var bkt: String = _classify_scenario_bucket(sc_id)
		if fires > 0:
			sc_distinct_fired += 1
			sc_total_fires += fires
			if fires_by_bucket.has(bkt):
				fires_by_bucket[bkt] = int(fires_by_bucket[bkt]) + fires
				distinct_by_bucket[bkt] = int(distinct_by_bucket[bkt]) + 1
			if sc_id.begins_with("cl_a7_"):
				act7_distinct += 1
				act7_fires += fires
				act7_fired_ids.append(sc_id)
			elif sc_id.begins_with("cl_dw_"):
				act6_distinct += 1
				act6_fires += fires
				act6_fired_ids.append(sc_id)
			else:
				act4_distinct += 1
				act4_fires += fires
		elif sc_id.begins_with("cl_dw_"):
			act6_unfired_ids.append(sc_id)
	act6_fired_ids.sort()
	act6_unfired_ids.sort()
	act7_fired_ids.sort()

	var cl_token_errors: Array = []
	var act6_headline_samples: Array = []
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
		var scid_e: String = str(data.get("scenario_id", ""))
		if scid_e.begins_with("cl_dw_") and act6_headline_samples.size() < 8:
			act6_headline_samples.append({
				"year": int(ev_rec.get("year", 0)),
				"scenario_id": scid_e,
				"outcome_id": str(data.get("outcome_id", "")),
				"vi": h_vi,
				"en": h_en,
			})

	# Courtships 1..12 (and specifically Act VI court_09..12)
	var ct_total: int = Array(cle_doc.get("courtship_arcs", [])).size()
	var ct_s1: int = 0
	var ct_s2: int = 0
	var ct_s3_dao_lu: int = 0
	var ct_s3_parted: int = 0
	var act6_ct_s1: int = 0
	var act6_ct_s2: int = 0
	var act6_ct_s3_dao_lu: int = 0
	var act6_ct_s3_parted: int = 0
	var ct_details: Array = []
	for arc_v in Array(cle_doc.get("courtship_arcs", [])):
		var arc: Dictionary = arc_v as Dictionary
		var aid: String = str(arc.get("id", ""))
		var is_a6: bool = aid.begins_with("court_09") or aid.begins_with("court_10") or aid.begins_with("court_11") or aid.begins_with("court_12")
		var prog: Dictionary = Dictionary(courtships_map.get(aid, {}))
		var stg: int = int(prog.get("stage", 0))
		var outc: String = str(prog.get("outcome", ""))
		if stg >= 1:
			ct_s1 += 1
			if is_a6:
				act6_ct_s1 += 1
		if stg >= 2:
			ct_s2 += 1
			if is_a6:
				act6_ct_s2 += 1
		if stg >= 3 and outc == "dao_lu":
			ct_s3_dao_lu += 1
			if is_a6:
				act6_ct_s3_dao_lu += 1
		elif outc == "parted":
			ct_s3_parted += 1
			if is_a6:
				act6_ct_s3_parted += 1
		var pa: Dictionary = _find_person_by_cast_key(db, str(arc.get("actor_a", "")))
		var pb: Dictionary = _find_person_by_cast_key(db, str(arc.get("actor_b", "")))
		var has_dl_pin: bool = (not pa.is_empty() and not pb.is_empty() and Ties.has_pin(db, str(pa.id), str(pb.id), "dao_lu"))
		ct_details.append({
			"id": aid,
			"act": "VI" if is_a6 else "IV",
			"actor_a": str(arc.get("actor_a", "")),
			"actor_b": str(arc.get("actor_b", "")),
			"stage": stg,
			"outcome": outc,
			"has_dao_lu_pin": has_dl_pin,
		})

	# -------------------------------------------------------------------------
	# 3. Great sects & macro invariants
	# -------------------------------------------------------------------------
	var great_active: int = 0
	var great_collapsed: Array = []
	for srec in db.all("sects"):
		if str(srec.get("kind", "")) == "great":
			if str(srec.get("status", "active")) == "active":
				great_active += 1
			else:
				great_collapsed.append(str(srec.get("key", srec.id)))

	var s1_y1260_ok: bool = (
		not s1_y1260_snapshot.is_empty()
		and int(s1_y1260_snapshot.get("wars_on_sect", -1)) == 0
		and int(s1_y1260_snapshot.get("wars_in_w_wars", -1)) == 0
		and str(s1_y1260_snapshot.get("state", "")) == "thriving"
	)

	# -------------------------------------------------------------------------
	# 4. Full DialogueVoice sanity sweep (551+ person + 200+ bond + 290+ wfl + 240+ rumors)
	# -------------------------------------------------------------------------
	var dv: Dictionary = _probe_full_dialogue_sweep(gd, db, final_abs_season, vi_lines, en_lines)

	var wpl_vi_doc: Dictionary = _load_json("res://assets/data/l10n/vi/world_place_lore.json")
	var wpl_en_doc: Dictionary = _load_json("res://assets/data/l10n/en/world_place_lore.json")
	var wpl_vi_recs: Dictionary = Dictionary(wpl_vi_doc.get("records", {}))
	var wpl_en_recs: Dictionary = Dictionary(wpl_en_doc.get("records", {}))
	var wpl_total: int = wpl_vi_recs.size()
	var wpl_bilingual_look: int = 0
	var wpl_bilingual_lore: int = 0
	var wpl_bilingual_hist: int = 0
	for pid_k in wpl_vi_recs.keys():
		var vr: Dictionary = Dictionary(wpl_vi_recs.get(pid_k, {}))
		var er: Dictionary = Dictionary(wpl_en_recs.get(pid_k, {}))
		var vl: String = str(vr.get("look", "")).strip_edges()
		var el: String = str(er.get("look", "")).strip_edges()
		if vl != "" and el != "" and vl != el:
			wpl_bilingual_look += 1
		var vr_lore: String = str(vr.get("lore", "")).strip_edges()
		var er_lore: String = str(er.get("lore", "")).strip_edges()
		if vr_lore != "" and er_lore != "" and vr_lore != er_lore:
			wpl_bilingual_lore += 1
		var vh: String = str(vr.get("history", "")).strip_edges()
		var eh: String = str(er.get("history", "")).strip_edges()
		if vh != "" and eh != "" and vh != eh:
			wpl_bilingual_hist += 1

	var ok: bool = (
		all_swe.size() >= 240
		and fired_branch == all_swe.size()
		and skipped_dead_ids.is_empty()
		and skipped_no_branch_ids.is_empty()
		and missed_due_ids.is_empty()
		and arrivals_total == 16
		and arrivals_fired == 16
		and arrivals_issues.is_empty()
		and sc_total_defined >= 150
		and act6_distinct > 0
		and act7_distinct >= 20
		and cl_token_errors.is_empty()
		and ct_total == 12
		and act6_ct_s1 > 0
		and int(dv.person_lines.total) >= 551
		and int(dv.person_lines.vi_ok) == int(dv.person_lines.total)
		and int(dv.person_lines.en_ok) == int(dv.person_lines.total)
		and int(dv.bond_lines.total) >= 200
		and int(dv.bond_lines.vi_ok) == int(dv.bond_lines.total)
		and int(dv.bond_lines.en_ok) == int(dv.bond_lines.total)
		and int(dv.world_flag_lines.total) >= 290
		and int(dv.world_flag_lines.vi_ok) == int(dv.world_flag_lines.total)
		and int(dv.world_flag_lines.en_ok) == int(dv.world_flag_lines.total)
		and int(dv.regional_rumours.total) >= 240
		and bool(dv.regional_rumours.all_20_regions_have_12)
		and int(dv.regional_rumours.vi_ok) == int(dv.regional_rumours.total)
		and int(dv.regional_rumours.en_ok) == int(dv.regional_rumours.total)
		and int(dv.regional_rumours.dynamic_live_unlocked_at_1350) > 0
		and int(dv.leftover_token_errors) == 0
		and wpl_total >= 1494
		and wpl_bilingual_look == wpl_total
		and wpl_bilingual_lore == wpl_total
		and wpl_bilingual_hist == wpl_total
		and s1_y1260_ok
		and great_active == 7
		and d_scale_in_band
		and gap_max_rel < 1e-11
	)

	var wall_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	var summary := {
		"verdict": "PASS" if ok else "CONCERNS",
		"wall_s": snappedf(wall_s, 0.1),
		"years": years,
		"place_lore": {
			"total": wpl_total,
			"bilingual_look": wpl_bilingual_look,
			"bilingual_lore": wpl_bilingual_lore,
			"bilingual_history": wpl_bilingual_hist,
		},
		"scripted_events": {
			"total_defined": all_swe.size(),
			"fired_branch": fired_branch,
			"skipped_dead": skipped_dead_ids,
			"skipped_no_branch": skipped_no_branch_ids,
			"missed_due": missed_due_ids,
		},
		"timed_arrivals": {
			"total": arrivals_total,
			"fired": arrivals_fired,
			"issues": arrivals_issues,
		},
		"cast_life_scenarios": {
			"total_defined": sc_total_defined,
			"distinct_fired": sc_distinct_fired,
			"total_fires": sc_total_fires,
			"act4_distinct_fired": act4_distinct,
			"act4_total_fires": act4_fires,
			"act6_distinct_fired": act6_distinct,
			"act6_total_fires": act6_fires,
			"distinct_by_bucket": distinct_by_bucket,
			"fires_by_bucket": fires_by_bucket,
			"act6_fired_ids": act6_fired_ids,
			"act7_distinct_fired": act7_distinct,
			"act7_total_fires": act7_fires,
			"act7_fired_ids": act7_fired_ids,
			"act6_unfired_ids": act6_unfired_ids,
			"token_errors": cl_token_errors,
			"act6_headline_samples": act6_headline_samples,
		},
		"courtships": {
			"total": ct_total,
			"reached_stage_1": ct_s1,
			"reached_stage_2": ct_s2,
			"reached_stage_3_dao_lu": ct_s3_dao_lu,
			"reached_parted": ct_s3_parted,
			"act6_court_09_12_stage_1": act6_ct_s1,
			"act6_court_09_12_stage_2": act6_ct_s2,
			"act6_court_09_12_dao_lu": act6_ct_s3_dao_lu,
			"act6_court_09_12_parted": act6_ct_s3_parted,
			"details": ct_details,
		},
		"dialogue_voice": dv,
		"macro_invariants": {
			"s1_y1260": s1_y1260_snapshot,
			"s1_y1260_ok": s1_y1260_ok,
			"great_sects_active": great_active,
			"great_sects_collapsed": great_collapsed,
			"d_scale_min": snappedf(d_scale_min, 0.001),
			"d_scale_max": snappedf(d_scale_max, 0.001),
			"d_scale_in_band": d_scale_in_band,
			"money_gap_max_abs": gap_max_abs,
			"money_gap_max_rel": gap_max_rel,
		},
	}

	print("=== ACT VII 150-YEAR FULL ACTS I-VII PROBE (seed %d, 1200 -> 1350, %.1fs) ===" % [seed_val, wall_s])
	print("JSON_TELEMETRY:" + JSON.stringify(summary))
	print("PROBE VERDICT: %s" % ("PASS" if ok else "CONCERNS"))
	quit(0 if ok else 1)
