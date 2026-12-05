extends SceneTree
## Act V 150-Year Live Geopolitics & World-Eras Probe (Years 1200 -> 1350, seed 101).
##
## Runs a deterministic 150-year (600-season) simulation on seed 101 against the REAL merged
## Act V data & L10n (`world_scripted_events.json`, `events_hooks.json`, `npc_dialogue_lines.json`,
## `l10n/{vi,en}/`) and verifies LIVE:
##   1. 168/168 world_scripted_events fired cleanly (0 missed, 0 skipped_dead, 0 skipped_no_branch).
##   2. Geopolitical mutations fired live:
##      - wars_started > 0 (real w_wars entries opened + CastLifeEngine war scenarios firing alongside)
##      - diplomacy > 0 ("pact" alliances & "feud" rivalries active in sects[].relation)
##      - trade_partnerships > 0 (dual-market shocks applied & expired cleanly)
##      - royal_marriages > 0 (dao_lu pinned + "pact" formed + war ended cleanly)
##      - vassal_loyalty > 0
##   3. World-era mutations fired live:
##      - qi_shifted_places > 0 (MapChange.scar visibly shifted regional qi densities)
##      - projects_started > 0 (real GreatProjects work orders opened in WorldDB)
##      - tech_disseminations > 0 & tech_recipients > 0
##   4. Live DialogueVoice at Y1350:
##      - All 60/60 new Act V world_flag_lines (wfl_61..120) have their requires_flags LIVE at Y1350
##      - All 60/60 resolve in BOTH VI & EN with 0 leftover `{tokens}`.
##   5. Macro invariants:
##      - At Year 1260: s1 (Thiên Xu Tông) has 0 wars and state == "thriving".
##      - Across 150 years: 7/7 great sects active (0 collapsed), d_scale_in_band == true,
##        MoneyLedger rel |gap| < 1e-11.
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/design/world/probe_act5_world_history_150y.gd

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


static func _count_sect_relations_states(db: WorldDB) -> Dictionary:
	var counts := {"pact": 0, "feud": 0, "war": 0, "truce": 0, "peace": 0}
	var seen := {}
	for srec in db.all("sects"):
		var sid: String = str(srec.id)
		var rels: Dictionary = Dictionary(srec.get("relation", {}))
		for oid_v in rels.keys():
			var oid: String = str(oid_v)
			var pair_key: String = "%s|%s" % [sid, oid] if sid < oid else "%s|%s" % [oid, sid]
			if seen.has(pair_key):
				continue
			seen[pair_key] = true
			var rstate: String = str(rels[oid_v])
			if counts.has(rstate):
				counts[rstate] = int(counts[rstate]) + 1
	return counts


static func _probe_act5_dialogue(
	gd: GameData,
	db: WorldDB,
	final_abs_season: int,
	vi_lines: Dictionary,
	en_lines: Dictionary
) -> Dictionary:
	var first_place: Dictionary = db.all("places")[0]
	var player_id: String = db.add("people", {
		"name": "Lâm Uyên",
		"gender": "male",
		"age": 24.0,
		"alive": true,
		"realm_index": 2,
		"stage": 0,
		"lifespan": 500.0,
		"sect_id": "",
		"sect_rank": "",
		"location_id": str(first_place.id),
		"is_player": true,
		"linh_thach": 0.0,
		"money": 0.0,
		"met_list": [],
		"npc_traits": {"personality": ["calm"], "calling": "", "fate": [], "gained": []},
	})
	var player: Dictionary = db.get_record("people", player_id)

	var all_wfl_vi: Array = Array(vi_lines.get("world_flag_lines", []))
	var all_wfl_en: Array = Array(en_lines.get("world_flag_lines", []))
	var act5_wfl_vi: Array = all_wfl_vi.slice(60) if all_wfl_vi.size() > 60 else []
	var act5_wfl_en_by_id: Dictionary = {}
	for e_v in all_wfl_en:
		if e_v is Dictionary:
			act5_wfl_en_by_id[str((e_v as Dictionary).get("id", ""))] = e_v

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
	var default_place_id: String = str(first_place.id)

	var vi_opts_rx := {"locale": "vi", "address_mode": "relational"}
	var en_opts_rx := {"locale": "en", "address_mode": "vocative_en"}

	var wfl_vi_ok: int = 0
	var wfl_en_ok: int = 0
	var wfl_live_active: int = 0
	var wfl_missing_live_flags: Array = []
	var wfl_errors: Array = []
	var wfl_samples: Array = []

	for entry_v in act5_wfl_vi:
		var entry: Dictionary = entry_v as Dictionary
		var wid: String = str(entry.get("id", ""))
		var req_flags: Array = Array(entry.get("requires_flags", []))
		var all_live: bool = not req_flags.is_empty()
		for rf in req_flags:
			if not _EventStore.has_flag(db, "world", str(rf), final_abs_season):
				all_live = false
				wfl_missing_live_flags.append({"id": wid, "missing_flag": str(rf)})
		if all_live:
			wfl_live_active += 1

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
			"id": "probe_a5_wfl_" + wid,
			"name": "Hành Khách",
			"gender": "male",
			"age": 32.0,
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

		var single_vi: Dictionary = vi_lines.duplicate(false)
		single_vi["world_flag_lines"] = [entry]
		var single_en: Dictionary = en_lines.duplicate(false)
		var en_entry: Variant = act5_wfl_en_by_id.get(wid, null)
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
		if wfl_samples.size() < 6 and tv != "" and te != "":
			wfl_samples.append({"id": wid, "vi": tv, "en": te})

	return {
		"act5_wfl_total": act5_wfl_vi.size(),
		"act5_wfl_live_flags_active_at_1350": wfl_live_active,
		"act5_wfl_missing_live_flags": wfl_missing_live_flags,
		"act5_wfl_vi_ok": wfl_vi_ok,
		"act5_wfl_en_ok": wfl_en_ok,
		"act5_wfl_errors": wfl_errors,
		"act5_wfl_samples": wfl_samples,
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

	var vi_lines: Dictionary = _load_json("res://assets/data/npc_dialogue_lines.json")
	var en_lines: Dictionary = _load_json("res://assets/data/l10n/en/npc_dialogue_lines.json")
	if vi_lines.is_empty() or en_lines.is_empty():
		printerr("FAILED TO LOAD merged npc_dialogue_lines overlays")
		quit(1)
		return

	var tree := DaoDoTree.load_map(gd)
	var years: int = _parse_years_arg(OS.get_cmdline_user_args(), 150)

	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, "101")
	if not builder.errors.is_empty():
		printerr("BUILDER ERRORS: %s" % str(builder.errors))
		quit(1)
		return

	var init_scar_count: int = 0
	for prec in db.all("places"):
		init_scar_count += Array(prec.get("scars", [])).size()
	var init_gp_count: int = db.all(GreatProjects.TABLE).size()

	var ticker: WorldTicker = _WorldSim.wire_ticker(gd, db, tree, false)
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

	var seen_war_ids: Dictionary = {}
	var peak_concurrent_wars: int = 0
	var peak_pact_pairs: int = 0
	var peak_feud_pairs: int = 0
	var s1_y1260_snapshot: Dictionary = {}
	var seasons_with_active_shocks: int = 0
	var marriage_live_snapshots: Dictionary = {}
	var marriage_pairs := {
		"swe_geo_19_verdant_pine_dynastic_wedding": ["dam_thanh_giang", "huong_van_chu", "tung_dao", "thuy_vi"],
		"swe_geo_20_sunset_phoenix_alliance_marriage": ["lu_tan_chu", "chuc_hieu_nghi", "lac_ha", "phuong_minh"],
		"swe_geo_21_glacier_moon_noble_union": ["lieu_ngu_ca", "lam_ham_suong", "bang_tam", "ham_nguyet"],
		"swe_geo_22_grand_century_alliance_wedding": ["trinh_hi_quang", "hach_anh_ha", "phuong_minh", "lac_ha"],
	}

	var year: int = start_year
	for _y in years:
		for s in spy:
			var abs_s: int = year * spy + s
			ticker.tick(rng, year, s)

			# MoneyLedger invariant
			var sc: Dictionary = money.season_check()
			var abs_g: float = absf(float(sc.gap))
			gap_max_abs = maxf(gap_max_abs, abs_g)
			gap_max_rel = maxf(gap_max_rel, abs_g / maxf(1.0, absf(float(sc.m_now))))

			# d_scale band invariant
			var ec: Dictionary = db.get_record("world", "w_economy")
			if ec.has("d_scale"):
				var ds: float = float(ec["d_scale"])
				ds_samples += 1
				d_scale_min = minf(d_scale_min, ds)
				d_scale_max = maxf(d_scale_max, ds)
				if ds < ds_lo - 1e-6 or ds > ds_hi + 1e-6:
					d_scale_in_band = false

			# Track wars in w_wars (canonical key: `wars`, fields: `id`, `a`, `d`, `goal`, `started`)
			var wars_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
			var active_wars_list: Array = Array(wars_rec.get("wars", [])) if not wars_rec.is_empty() else []
			peak_concurrent_wars = maxi(peak_concurrent_wars, active_wars_list.size())
			for w_v in active_wars_list:
				if w_v is Dictionary:
					var wd: Dictionary = w_v as Dictionary
					var wid_k: String = str(wd.get("id", "%s_%s_%s" % [str(wd.get("a", "")), str(wd.get("d", "")), str(year)]))
					if not seen_war_ids.has(wid_k):
						seen_war_ids[wid_k] = {
							"attacker": str(wd.get("a", "")),
							"defender": str(wd.get("d", "")),
							"start_year": int(wd.get("year", year)),
							"goal": str(Dictionary(wd.get("goal", {})).get("kind", "")),
						}

			# Track peak pact/feud pairs once per year (season 3)
			if s == spy - 1:
				var rel_counts: Dictionary = _count_sect_relations_states(db)
				peak_pact_pairs = maxi(peak_pact_pairs, int(rel_counts.get("pact", 0)))
				peak_feud_pairs = maxi(peak_feud_pairs, int(rel_counts.get("feud", 0)))

			# Track active market shocks
			var active_sh: int = 0
			for mk in db.all(WorldEconomy.TABLE):
				for sh_v in Array(mk.get("event_shocks", [])):
					if sh_v is Dictionary and int((sh_v as Dictionary).get("expires_season", -1)) > abs_s:
						active_sh += 1
			if active_sh > 0:
				seasons_with_active_shocks += 1

			# Snapshot royal marriage outcomes on the exact season each fires
			var fired_now: Dictionary = ScriptedWorldEvents.fired_events(db)
			for mev_id in marriage_pairs.keys():
				if fired_now.has(mev_id) and not marriage_live_snapshots.has(mev_id):
					var mp: Array = marriage_pairs[mev_id]
					var pa: Dictionary = _find_person_by_cast_key(db, str(mp[0]))
					var pb: Dictionary = _find_person_by_cast_key(db, str(mp[1]))
					var pin_ok: bool = (not pa.is_empty() and not pb.is_empty() and Ties.has_pin(db, str(pa.id), str(pb.id), "dao_lu"))
					marriage_live_snapshots[mev_id] = {
						"year": year,
						"outcome": str(fired_now[mev_id]),
						"spouse_a": str(mp[0]),
						"spouse_b": str(mp[1]),
						"alive_a": bool(pa.get("alive", false)) if not pa.is_empty() else false,
						"alive_b": bool(pb.get("alive", false)) if not pb.is_empty() else false,
						"dao_lu_pinned": pin_ok,
					}

			# Snapshot s1 (Thiên Xu Tông) at Year 1260 (end of Year 1260)
			if year == 1260 and s == spy - 1:
				var s1: Dictionary = db.peek_record("sects", "s1")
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
	if ds_samples == 0:
		var cal_ds: float = float(econ_cfg.get("d_scale", 1.0))
		var m_rec: Dictionary = db.get_record("world", "w_econ_meta")
		if m_rec.has("d_scale"):
			cal_ds = float(m_rec["d_scale"])
		d_scale_min = cal_ds
		d_scale_max = cal_ds
		d_scale_in_band = (cal_ds >= ds_lo - 1e-6 and cal_ds <= ds_hi + 1e-6)

	# 1. Audit all 168 world_scripted_events
	var all_swe: Array = Array(gd.world_scripted_events().get("events", []))
	var fired_map: Dictionary = ScriptedWorldEvents.fired_events(db)
	var due_count: int = 0
	var fired_branch: int = 0
	var skipped_dead_ids: Array = []
	var skipped_no_branch_ids: Array = []
	var missed_due_ids: Array = []
	var act5_geo_fired: int = 0
	var act5_era_fired: int = 0
	var act5_phen_fired: int = 0
	for ev_v in all_swe:
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var eid: String = str(ev.get("id", ""))
		var ey: int = int(ev.get("year", 0))
		if ey < start_year + years:
			due_count += 1
			if not fired_map.has(eid):
				missed_due_ids.append(eid)
		if fired_map.has(eid):
			var outcome: String = str(fired_map[eid])
			if outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD:
				skipped_dead_ids.append(eid)
			elif outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_NO_BRANCH:
				skipped_no_branch_ids.append(eid)
			else:
				fired_branch += 1
				if eid.begins_with("swe_geo_"):
					act5_geo_fired += 1
				elif eid.begins_with("swe_era_"):
					act5_era_fired += 1
				elif eid.begins_with("swe_phen_"):
					act5_phen_fired += 1

	# 2. Aggregate geopolitics, world_eras, ripples from logged events
	var geo_totals := {
		"diplomacy": 0,
		"wars_started": 0,
		"wars_ended": 0,
		"trade_partnerships": 0,
		"royal_marriages": 0,
		"vassal_loyalty": 0,
	}
	var era_totals := {
		"qi_shifted_places": 0,
		"projects_started": 0,
		"tech_disseminations": 0,
		"tech_recipients": 0,
	}
	var ripple_totals := {
		"sect_relations": 0,
		"market_shocks": 0,
		"revealed_places": 0,
		"scarred_places": 0,
	}
	var cast_life_war_scenarios: int = 0
	var cast_life_total_scenarios: int = 0
	for ev_rec in db.all("events"):
		var data: Dictionary = Dictionary(ev_rec.get("data", {}))
		if bool(data.get("scripted", false)) and not bool(data.get("cast_life", false)):
			var g_v: Variant = data.get("geopolitics", null)
			if g_v is Dictionary:
				for k in geo_totals.keys():
					geo_totals[k] = int(geo_totals[k]) + int((g_v as Dictionary).get(k, 0))
			var e_v: Variant = data.get("world_eras", null)
			if e_v is Dictionary:
				for k in era_totals.keys():
					era_totals[k] = int(era_totals[k]) + int((e_v as Dictionary).get(k, 0))
			var r_v: Variant = data.get("ripples", null)
			if r_v is Dictionary:
				for k in ripple_totals.keys():
					ripple_totals[k] = int(ripple_totals[k]) + int((r_v as Dictionary).get(k, 0))
		if bool(data.get("cast_life", false)) and not bool(data.get("arrival", false)) and not bool(data.get("courtship", false)):
			cast_life_total_scenarios += 1
			var cat: String = str(data.get("category", ""))
			if cat == "war" or cat == "sect_war":
				cast_life_war_scenarios += 1

	# 3. Live world state tallies at Y1350
	var final_rel_counts: Dictionary = _count_sect_relations_states(db)
	var final_scar_count: int = 0
	var era_scar_samples: Array = []
	for prec in db.all("places"):
		var scars: Array = Array(prec.get("scars", []))
		final_scar_count += scars.size()
		for sc_v in scars:
			if sc_v is Dictionary and era_scar_samples.size() < 6:
				var cstr: String = str((sc_v as Dictionary).get("cause", ""))
				if cstr.contains("Golden Age") or cstr.contains("Drought") or cstr.contains("Qi") or cstr.contains("Thiên") or cstr.contains("Vạn Thú"):
					era_scar_samples.append({
						"place": str(prec.get("name", prec.id)),
						"year": int((sc_v as Dictionary).get("year", 0)),
						"d_density": snappedf(float((sc_v as Dictionary).get("density", 0.0)), 0.001),
						"cause": cstr,
					})

	var total_market_shocks: int = 0
	var expired_market_shocks: int = 0
	for mk in db.all(WorldEconomy.TABLE):
		for sh_v in Array(mk.get("event_shocks", [])):
			if sh_v is Dictionary:
				total_market_shocks += 1
				if int((sh_v as Dictionary).get("expires_season", -1)) <= final_abs_season:
					expired_market_shocks += 1

	var gp_all: Array = db.all(GreatProjects.TABLE)
	var gp_kinds_count: Dictionary = {}
	for gp_rec in gp_all:
		var gk: String = str((gp_rec as Dictionary).get("kind", "unknown"))
		gp_kinds_count[gk] = int(gp_kinds_count.get(gk, 0)) + 1

	var great_active: int = 0
	var great_collapsed: Array = []
	for srec in db.all("sects"):
		if str(srec.get("kind", "")) == "great":
			if str(srec.get("status", "active")) == "active":
				great_active += 1
			else:
				great_collapsed.append(str(srec.get("key", srec.id)))

	var marriages_dao_lu_pinned: int = 0
	for mv in marriage_live_snapshots.values():
		if bool((mv as Dictionary).get("dao_lu_pinned", false)):
			marriages_dao_lu_pinned += 1

	# 4. Live DialogueVoice verification of all 60 new Act V world_flag_lines (wfl_61..120)
	var dv: Dictionary = _probe_act5_dialogue(gd, db, final_abs_season, vi_lines, en_lines)

	var s1_y1260_ok: bool = (
		not s1_y1260_snapshot.is_empty()
		and int(s1_y1260_snapshot.get("wars_on_sect", -1)) == 0
		and int(s1_y1260_snapshot.get("wars_in_w_wars", -1)) == 0
		and str(s1_y1260_snapshot.get("state", "")) == "thriving"
	)

	var ok: bool = (
		all_swe.size() == 168
		and fired_branch == 168
		and skipped_dead_ids.is_empty()
		and skipped_no_branch_ids.is_empty()
		and missed_due_ids.is_empty()
		and int(geo_totals.wars_started) > 0
		and int(geo_totals.diplomacy) > 0
		and int(geo_totals.trade_partnerships) > 0
		and int(geo_totals.royal_marriages) > 0
		and marriages_dao_lu_pinned > 0
		and int(geo_totals.vassal_loyalty) > 0
		and int(era_totals.qi_shifted_places) > 0
		and int(era_totals.projects_started) > 0
		and int(era_totals.tech_disseminations) > 0
		and int(era_totals.tech_recipients) > 0
		and int(dv.act5_wfl_total) == 60
		and int(dv.act5_wfl_live_flags_active_at_1350) == 60
		and int(dv.act5_wfl_vi_ok) == 60
		and int(dv.act5_wfl_en_ok) == 60
		and (dv.act5_wfl_errors as Array).is_empty()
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
		"scripted_events": {
			"total_defined": all_swe.size(),
			"due": due_count,
			"fired_branch": fired_branch,
			"act5_geo_fired": act5_geo_fired,
			"act5_era_fired": act5_era_fired,
			"act5_phen_fired": act5_phen_fired,
			"skipped_dead": skipped_dead_ids,
			"skipped_no_branch": skipped_no_branch_ids,
			"missed_due": missed_due_ids,
		},
		"geopolitics": {
			"mutations": geo_totals,
			"distinct_wars_seen_in_w_wars": seen_war_ids.size(),
			"peak_concurrent_wars": peak_concurrent_wars,
			"cast_life_war_scenarios": cast_life_war_scenarios,
			"cast_life_total_scenarios": cast_life_total_scenarios,
			"peak_pact_pairs": peak_pact_pairs,
			"peak_feud_pairs": peak_feud_pairs,
			"final_sect_relations_y1350": final_rel_counts,
			"marriages_dao_lu_pinned": marriages_dao_lu_pinned,
			"royal_marriage_details": marriage_live_snapshots,
		},
		"world_eras": {
			"mutations": era_totals,
			"ripples": ripple_totals,
			"place_scars_before": init_scar_count,
			"place_scars_after": final_scar_count,
			"era_scar_samples": era_scar_samples,
			"great_projects_before": init_gp_count,
			"great_projects_after": gp_all.size(),
			"great_projects_by_kind": gp_kinds_count,
			"market_shocks_total": total_market_shocks,
			"market_shocks_expired": expired_market_shocks,
			"seasons_with_active_shocks": seasons_with_active_shocks,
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

	print("=== ACT V 150-YEAR GEOPOLITICS & WORLD-ERAS PROBE (seed 101, 1200 -> 1350, %.1fs) ===" % wall_s)
	print("JSON_TELEMETRY:" + JSON.stringify(summary))
	print("PROBE VERDICT: %s" % ("PASS" if ok else "CONCERNS"))
	quit(0 if ok else 1)
