extends SceneTree
## Phase 4 Story 4.3 Gate 2 — Headless Observer Mode Soak, Census, Narrative Variety,
## Save-Size Byte Budget (Y0 / Y60 / Y100 / Y200), and Performance Profiling Harness
## (`AC-NA-07`, `AC-NA-12`, `AC-NA-15`, `AC-NA-17`).
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . \
##       -s res://tools/qa/phase4_gate2_soak.gd -- \
##       --seed 11 --seasons 800 --ratings on \
##       --save-checkpoints 0,240,400,800 \
##       --out-json res://production/qa/reports/tmp_seed11.json

const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _SessionPersistence := preload("res://src/gameplay/session/session_persistence.gd")
const _Loc := preload("res://src/ui/l10n/loc.gd")
const _ProseComposer := preload("res://src/gameplay/world/prose_composer.gd")

const _RAW_ID_RE_PATTERN := "\\b(?:arc|ruin|lin|war|iv|evt|ev)_[A-Za-z0-9_]+\\b"

const _VI_FORBIDDEN_BARE_PARTICLES := {
	"chợt": true, "bỗng": true, "nay": true, "chính": true, "riêng": true, "tự": true,
	"lại": true, "vừa": true, "sớm": true, "kịp": true, "càng": true, "vẫn": true,
	"đích": true, "thẳng": true, "quyết": true, "lặng": true, "bèn": true, "liền": true,
	"mới": true, "đã": true, "khẽ": true, "đoạn": true, "thoắt": true, "ngầm": true,
	"hẳn": true, "tức": true, "đang": true, "cũng": true,
}

const _LIFE_BEAT_EVENT_TYPES := {
	"arc_stage": true,
	"arc_stage_advance": true,
	"arc_duel": true,
	"arc_climax": true,
	"arc_resolved": true,
	"arc_fallback_resolved": true,
	"milestone_outcome": true,
	"tick_duel_kill": true,
	"tick_breakthrough": true,
	"realm_breakthrough": true,
	"tick_npc_marriage": true,
	"sect_leader_changed": true,
	"sect_succession": true,
	"sect_promotion": true,
	"lineage_founded": true,
	"ruin_delve": true,
	"ruin_formed": true,
}

const _FAMILIES: PackedStringArray = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const _TICK_STEPS: PackedStringArray = [
	"S1",
	"S2_spring",
	"S2_people",
	"S3_sects",
	"S4_admission",
	"S5_duels",
	"S6_map_prod",
	"S6_provinces",
	"S7_economy",
	"S7_money",
	"S8_scripted",
	"S8_cast_life",
	"S8_evergreen",
	"S8_3_agency",
	"S8_natal_sync",
	"S8b_ties",
	"S9_traits",
	"S10_news",
	"S10b_ages",
	"S11_prune",
	"TOTAL",
]


func _init() -> void:
	var uargs: PackedStringArray = OS.get_cmdline_user_args()
	if uargs.has("--release-smoke"):
		quit(run_from_args(uargs))
		return
	var cfg: Dictionary = _parse_args(uargs)
	var exit_code: int = _run(cfg)
	quit(exit_code)


## Entrypoint compatible with `AppBootstrap` (`-- --world-ticker-profile --release-smoke ...`)
## and standalone CLI (`-s res://tools/qa/phase4_gate2_soak.gd -- --release-smoke ...`).
static func run_from_args(args: PackedStringArray) -> int:
	return _run_release_smoke(args)


static func _arg(args: PackedStringArray, key: String, def: String) -> String:
	var i: int = args.find(key)
	if i >= 0 and i + 1 < args.size():
		var v: String = str(args[i + 1])
		if v != "" and not v.begins_with("--"):
			return v
	return def


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var raw_seed: String = _arg(args, "--seed", "11")
	var raw_seasons: String = _arg(args, "--seasons", "800")
	var raw_ratings: String = _arg(args, "--ratings", "on").to_lower()
	var raw_ckpts: String = _arg(args, "--save-checkpoints", "0,240,400,800")
	var ckpts: Dictionary = {}
	if raw_ckpts != "" and raw_ckpts.to_lower() != "none":
		for part in raw_ckpts.split(",", false):
			var s_part: String = part.strip_edges()
			if s_part.is_valid_int():
				ckpts[int(s_part)] = true
	var raw_keep_at: String = _arg(args, "--keep-save-at", "-1")
	var raw_mode: String = _arg(args, "--mode", "observer").to_lower()
	if raw_mode != "mortal":
		raw_mode = "observer"
	var raw_hl_n: String = _arg(args, "--headline-samples", "50")
	return {
		"seed": int(raw_seed) if raw_seed.is_valid_int() else 11,
		"seasons": maxi(1, int(raw_seasons) if raw_seasons.is_valid_int() else 800),
		"mode": raw_mode,
		"headline_samples": maxi(1, int(raw_hl_n) if raw_hl_n.is_valid_int() else 50),
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"save_checkpoints": ckpts,
		"keep_save_at": int(raw_keep_at) if raw_keep_at.is_valid_int() else -1,
		"keep_save_dir": _arg(args, "--keep-save-dir", "user://phase4_gate2_saves"),
		"out_json": _arg(args, "--out-json", ""),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


static func _build_kind() -> String:
	if OS.has_feature("template"):
		return "release_template" if OS.has_feature("release") else "debug_template"
	return "editor_debug"


static func _backend_kind() -> String:
	if WorldSimBackend.force_gdscript or OS.get_environment("WORLD_SIM_FORCE_GDSCRIPT") == "1":
		return "forced_gdscript"
	return "native" if WorldSimBackend.is_native_available() else "gdscript_oracle"


static func _compute_float_stats(vals: Array) -> Dictionary:
	if vals.is_empty():
		return {"n": 0, "mean": 0.0, "p5": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "min": 0.0, "max": 0.0}
	var sorted: Array = vals.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var sum_v: float = 0.0
	for v in sorted:
		sum_v += float(v)
	return {
		"n": n,
		"mean": snappedf(sum_v / float(n), 0.001),
		"p5": snappedf(float(sorted[clampi(int(floorf(0.05 * float(n))), 0, n - 1)]), 0.001),
		"p50": snappedf(float(sorted[clampi(int(floorf(0.50 * float(n))), 0, n - 1)]), 0.001),
		"p95": snappedf(float(sorted[clampi(int(floorf(0.95 * float(n))), 0, n - 1)]), 0.001),
		"p99": snappedf(float(sorted[clampi(int(floorf(0.99 * float(n))), 0, n - 1)]), 0.001),
		"min": snappedf(float(sorted[0]), 0.001),
		"max": snappedf(float(sorted[n - 1]), 0.001),
	}


static func _compute_int_stats(vals: Array) -> Dictionary:
	if vals.is_empty():
		return {"n": 0, "mean": 0.0, "min": 0, "p5": 0, "p50": 0, "p95": 0, "max": 0}
	var sorted: Array = vals.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var sum_v: int = 0
	for v in sorted:
		sum_v += int(v)
	return {
		"n": n,
		"mean": snappedf(float(sum_v) / float(n), 0.01),
		"min": int(sorted[0]),
		"p5": int(sorted[clampi(int(floorf(0.05 * float(n))), 0, n - 1)]),
		"p50": int(sorted[clampi(int(floorf(0.50 * float(n))), 0, n - 1)]),
		"p95": int(sorted[clampi(int(floorf(0.95 * float(n))), 0, n - 1)]),
		"max": int(sorted[n - 1]),
	}


static func _pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


static func _collect_census(gd: GameData, db: WorldDB, cur_year: int) -> Dictionary:
	db.flush_all_ages()
	var realms_n: int = gd.realms().size()
	var counts: Array = []
	counts.resize(realms_n)
	counts.fill(0)
	var living_total: int = 0
	var sect_members_total: int = 0
	var sect_members_at_hq: int = 0
	var post1349_explicit: int = 0
	var post1349_inferred: int = 0

	var hq_by_sid: Dictionary = {}
	var sects_tbl: Dictionary = db.table_view("sects")
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if sv is Dictionary:
			var hq_id: String = str((sv as Dictionary).get("hq_place_id", ""))
			if hq_id != "":
				hq_by_sid[str(raw_sid)] = hq_id

	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		living_total += 1
		var r_idx: int = clampi(int(p.get("realm_index", 0)), 0, realms_n - 1)
		counts[r_idx] = int(counts[r_idx]) + 1
		var sid: String = str(p.get("sect_id", ""))
		if sid != "" and hq_by_sid.has(sid):
			sect_members_total += 1
			if str(p.get("location_id", "")) == str(hq_by_sid[sid]):
				sect_members_at_hq += 1
		if p.has("born_year") and int(p.get("born_year", 0)) >= 1350:
			post1349_explicit += 1
		var eff_born: int = int(p.get("born_year", cur_year - int(floorf(float(p.get("age", 16.0))))))
		if eff_born >= 1350:
			post1349_inferred += 1

	var hq_pct: float = snappedf(100.0 * float(sect_members_at_hq) / float(sect_members_total), 0.1) if sect_members_total > 0 else 0.0
	return {
		"year": cur_year,
		"living_cultivators": living_total,
		"realms": counts,
		"luyen_khi": int(counts[0]) if counts.size() > 0 else 0,
		"truc_co": int(counts[1]) if counts.size() > 1 else 0,
		"ket_dan": int(counts[2]) if counts.size() > 2 else 0,
		"nguyen_anh": int(counts[3]) if counts.size() > 3 else 0,
		"hoa_than": int(counts[4]) if counts.size() > 4 else 0,
		"sect_members_at_hq": sect_members_at_hq,
		"sect_members_total": sect_members_total,
		"hq_member_pct": hq_pct,
		"living_post1349_explicit": post1349_explicit,
		"living_post1349_inferred": post1349_inferred,
		"events_count": db.count("events"),
		"ties_count": db.count("ties"),
		"people_total": db.count("people"),
		"items_count": db.count("items"),
		"active_arcs": (db.npc_arcs().get("active", []) as Array).size(),
	}


static func _pre_tick_mission_est(gd: GameData, db: WorldDB, money: MoneyLedger) -> Dictionary:
	if not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var m_cfg: Dictionary = cfg.money
	var band: Array = m_cfg.pool_band
	var mid_band: float = maxf(1.0, (float(band[0]) + float(band[1])) / 2.0)
	var m_base: float = float(m_cfg.mission_base)
	var m_scale: Array = m_cfg.mission_scale
	var m_scale_max: int = m_scale.size() - 1
	var pay_rl := PackedFloat64Array()
	pay_rl.resize(5)
	for rl in 5:
		pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])

	var markets: Array = WorldEconomy._sorted_markets(db)
	var reg_to_msid: Dictionary = {}
	var pool_pre: Dictionary = {}
	var want_by_msid: Dictionary = {}
	for m in markets:
		var msid: String = str(m.sect_id)
		pool_pre[msid] = money.balance("pool:" + msid)
		want_by_msid[msid] = 0.0
		for rid in m.regions:
			reg_to_msid[str(rid)] = msid

	var pr_map: Dictionary = WorldEconomy.place_region_map(db)
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var rid: String = str(pr_map.get(str(p.get("location_id", "")), ""))
		var msid_v: Variant = reg_to_msid.get(rid)
		if msid_v != null:
			var msid_s: String = str(msid_v)
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			want_by_msid[msid_s] = float(want_by_msid[msid_s]) + pay_rl[rl]

	var mission_est: Dictionary = {}
	for msid in pool_pre:
		var budget: float = float(pool_pre[msid]) / mid_band
		mission_est[msid] = minf(budget, float(want_by_msid.get(msid, 0.0)))
	return mission_est


static func _measure_save_checkpoint(
	gd: GameData,
	tree: DaoDoTree,
	session: GameSession,
	season_num: int,
	seed_v: int,
	keep_store_dir: String = ""
) -> Dictionary:
	var keep_file: bool = keep_store_dir != ""
	var store := SaveStore.new(keep_store_dir if keep_file else "user://phase4_gate2_tmp")
	var slot: String = "gate2_s%d_n%d" % [seed_v, season_num]

	var ts0: int = Time.get_ticks_usec()
	var w_err: int = session.save_to_store(store, slot)
	var save_s: float = float(Time.get_ticks_usec() - ts0) / 1_000_000.0

	var utf8_bytes_store: int = store.last_write_uncompressed_bytes
	var gzip_bytes_store: int = store.last_write_stored_bytes

	var llm_l := LlmService.new(gd)
	llm_l.enabled = false
	var loader := GameSession.new(gd, llm_l, tree)
	loader.ratings_background = false
	var tl0: int = Time.get_ticks_usec()
	var load_res: Dictionary = loader.load_from_store(store, slot)
	var load_s: float = float(Time.get_ticks_usec() - tl0) / 1_000_000.0
	var load_ok: bool = bool(load_res.get("ok", false))
	var active_loaded: int = (loader.db.npc_arcs().get("active", []) as Array).size() if (load_ok and loader.db != null) else -1
	var active_live: int = (session.db.npc_arcs().get("active", []) as Array).size()
	loader._finish_ratings(false)
	if not keep_file:
		store.delete(slot)

	# Section breakdown on exact SAVE_VERSION = 3 serialized JSON.
	var doc: Dictionary = _SessionPersistence.to_dict(session, false)
	var full_json_bytes: int = JSON.stringify(doc, "", false, true).to_utf8_buffer().size()
	var db_d: Dictionary = doc.get("db", {}) as Dictionary if doc.get("db", null) is Dictionary else {}
	var tables: Dictionary = db_d.get("tables", {}) as Dictionary if db_d.get("tables", null) is Dictionary else {}
	var world_tbl: Dictionary = tables.get("world", {}) as Dictionary if tables.get("world", null) is Dictionary else {}

	var b_people: int = JSON.stringify(tables.get("people", {}), "", false, true).to_utf8_buffer().size()
	var b_events: int = JSON.stringify(tables.get("events", {}), "", false, true).to_utf8_buffer().size()
	var b_ties: int = JSON.stringify(tables.get("ties", {}), "", false, true).to_utf8_buffer().size()
	var b_items: int = JSON.stringify(tables.get("items", {}), "", false, true).to_utf8_buffer().size()
	var b_npc_arcs: int = JSON.stringify(world_tbl.get(WorldDB.NPC_ARCS_RECORD_ID, {}), "", false, true).to_utf8_buffer().size()
	var b_ledgers: int = JSON.stringify(world_tbl.get("w_world_ledgers", {}), "", false, true).to_utf8_buffer().size()
	var b_observer: int = JSON.stringify(world_tbl.get(GameSession.OBSERVER_STATE_RECORD_ID, {}), "", false, true).to_utf8_buffer().size()

	var tracked_sum: int = b_people + b_events + b_ties + b_items + b_npc_arcs + b_ledgers + b_observer
	var b_other: int = maxi(0, full_json_bytes - tracked_sum)

	# Also detail top remaining tables in 'other' for transparency.
	var other_detail: Dictionary = {}
	for tname in tables:
		var ts: String = str(tname)
		if ts == "people" or ts == "events" or ts == "ties" or ts == "items" or ts == "world":
			continue
		var tb: int = JSON.stringify(tables[tname], "", false, true).to_utf8_buffer().size()
		if tb >= 10240:
			other_detail[ts] = tb
	var b_world_total: int = JSON.stringify(world_tbl, "", false, true).to_utf8_buffer().size()
	other_detail["world_other"] = maxi(0, b_world_total - (b_npc_arcs + b_ledgers + b_observer))

	var utf8_mib: float = float(full_json_bytes) / 1048576.0
	var gzip_mib: float = float(gzip_bytes_store) / 1048576.0
	return {
		"season": season_num,
		"year": session.year,
		"save_version": int(doc.get("version", -1)),
		"write_ok": w_err == OK,
		"load_ok": load_ok and active_loaded == active_live,
		"active_arcs_live": active_live,
		"active_arcs_loaded": active_loaded,
		"utf8_bytes": full_json_bytes,
		"utf8_mib": snappedf(utf8_mib, 0.001),
		"store_utf8_bytes": utf8_bytes_store,
		"gzip_bytes": gzip_bytes_store,
		"gzip_mib": snappedf(gzip_mib, 0.001),
		"compression_ratio": snappedf(float(full_json_bytes) / maxf(1.0, float(gzip_bytes_store)), 0.01),
		"save_s": snappedf(save_s, 0.001),
		"load_s": snappedf(load_s, 0.001),
		"load_ms": snappedf(load_s * 1000.0, 0.1),
		"pass_utf8_le_25mib": utf8_mib <= 25.0,
		"pass_utf8_le_45mib": utf8_mib <= 45.0,
		"pass_gzip_le_12mib": gzip_mib <= 12.0,
		"pass_load_le_2s": load_s <= 2.0,
		"sections_bytes": {
			"people": b_people,
			"events": b_events,
			"ties": b_ties,
			"items": b_items,
			"w_npc_arcs": b_npc_arcs,
			"w_world_ledgers": b_ledgers,
			"w_observer_state": b_observer,
			"other": b_other,
		},
		"other_detail_bytes": other_detail,
	}


static func _check_ghost_text(
	ev: Dictionary,
	loc_en: RefCounted,
	loc_vi: RefCounted,
	token_re: RegEx
) -> Array:
	var issues: Array = []
	var eid: String = str(ev.get("id", ""))
	var etype: String = str(ev.get("type", ""))
	var raw_text: String = str(ev.get("text", ""))
	if raw_text.find("[MISSING:") >= 0 or token_re.search(raw_text) != null:
		issues.append({"eid": eid, "type": etype, "locale": "raw", "sample": raw_text.left(140)})

	for pair in [["en", loc_en], ["vi", loc_vi]]:
		var code: String = str(pair[0])
		var loc_inst: RefCounted = pair[1] as RefCounted
		var rendered: String = str(loc_inst.call("render_chronicle", ev))
		if rendered.find("[MISSING:") >= 0 or token_re.search(rendered) != null:
			issues.append({"eid": eid, "type": etype, "locale": code + ":chronicle", "sample": rendered.left(140)})

		var d_v: Variant = ev.get("data", null)
		if d_v is Dictionary:
			var d: Dictionary = d_v as Dictionary
			var tk: String = str(d.get("text_key", "")).strip_edges()
			if tk.begins_with("npc_emergent_arcs."):
				var parts: PackedStringArray = tk.split(".")
				if parts.size() >= 3:
					var tpl: String = str(loc_inst.call("resolve_optional_data", parts[0], parts[1], parts[2]))
					if tpl.is_empty() or tpl.find("[MISSING:") >= 0:
						issues.append({"eid": eid, "type": etype, "locale": code + ":arc_key", "sample": "missing:" + tk})
					else:
						var params_v: Variant = d.get("text_params", {})
						var params: Dictionary = params_v as Dictionary if params_v is Dictionary else {}
						var sub: String = str(loc_inst.call("substitute_tokens", tpl, params))
						if sub.find("[MISSING:") >= 0 or token_re.search(sub) != null:
							issues.append({"eid": eid, "type": etype, "locale": code + ":arc_sub", "sample": sub.left(140)})
	return issues


static func _prefix_stem(text: String, max_words: int = 3) -> String:
	var cleaned: String = (
		text.to_lower()
		.replace(",", " ")
		.replace(";", " ")
		.replace(":", " ")
		.replace("—", " ")
		.replace(".", " ")
		.replace("(", " ")
		.replace(")", " ")
	)
	var raw_words: PackedStringArray = cleaned.split(" ", false)
	var take: PackedStringArray = PackedStringArray()
	for w in raw_words:
		if not w.is_empty():
			take.append(w)
			if take.size() >= max_words:
				break
	return " ".join(take)


static func _shannon_entropy_bits(counts: Dictionary, total: int) -> float:
	if total <= 1:
		return 0.0
	var h: float = 0.0
	for raw_c in counts.values():
		var p: float = float(raw_c) / float(total)
		if p > 0.0:
			h -= p * (log(p) / log(2.0))
	return h


static func _normalized_shannon_entropy(counts: Dictionary, total: int) -> float:
	if total <= 1:
		return 1.0
	var log2_total: float = log(float(total)) / log(2.0)
	if log2_total <= 0.0:
		return 1.0
	return _shannon_entropy_bits(counts, total) / log2_total


static func _measure_prose_corpus(headlines: Array, masked_headlines: Array = []) -> Dictionary:
	var n: int = headlines.size()
	var use_masked: bool = masked_headlines.size() == n and n > 0
	if n <= 1:
		return {
			"n": n,
			"name_masked": use_masked,
			"unique_headlines": n,
			"unique_stems": n,
			"h_headline": 1.0,
			"h_stem": 1.0,
			"h_stem_bits": 0.0,
			"h_stem_evenness": 1.0,
			"h_stem_2500": 1.0,
			"top10_stem_share": 0.0,
			"top10_stem_pct": 0.0,
			"top10_stems": [],
			"exact_dup_share": 0.0,
			"exact_dup_pct": 0.0,
			"pass_entropy_ge_0_85": true,
			"pass_top10_stem_le_0_08": true,
			"pass_exact_dup_le_0_015": true,
		}
	var exact_counts: Dictionary = {}
	var stem_counts: Dictionary = {}
	for i in n:
		var h: String = str(headlines[i])
		exact_counts[h] = int(exact_counts.get(h, 0)) + 1
		var stem_src: String = str(masked_headlines[i]) if use_masked else h
		var stem: String = _prefix_stem(stem_src, 3)
		stem_counts[stem] = int(stem_counts.get(stem, 0)) + 1

	var h_headline: float = _normalized_shannon_entropy(exact_counts, n)
	var h_stem_bits: float = _shannon_entropy_bits(stem_counts, n)
	var h_stem_evenness: float = (
		h_stem_bits / (log(float(stem_counts.size())) / log(2.0))
		if stem_counts.size() > 1
		else 0.0
	)
	var h_stem_2500: float = _normalized_shannon_entropy(stem_counts, n)
	if n > 2500:
		var slice_counts: Dictionary = {}
		for si in 2500:
			var idx_s: int = int(floorf(float(si) * float(n) / 2500.0))
			var s_src: String = str(masked_headlines[idx_s]) if use_masked else str(headlines[idx_s])
			var st: String = _prefix_stem(s_src, 3)
			slice_counts[st] = int(slice_counts.get(st, 0)) + 1
		h_stem_2500 = _normalized_shannon_entropy(slice_counts, 2500)
	var h_stem: float = h_stem_2500

	var stem_pairs: Array = []
	for sk in stem_counts:
		stem_pairs.append({"stem": str(sk), "count": int(stem_counts[sk])})
	stem_pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a["count"])
		var cb: int = int(b["count"])
		if ca != cb:
			return ca > cb
		return str(a["stem"]) < str(b["stem"])
	)
	var top10_sum: int = 0
	var top10_list: Array = []
	for idx in mini(10, stem_pairs.size()):
		var item: Dictionary = stem_pairs[idx] as Dictionary
		top10_sum += int(item["count"])
		top10_list.append({
			"stem": str(item["stem"]),
			"count": int(item["count"]),
			"share_pct": snappedf(100.0 * float(int(item["count"])) / float(n), 0.01),
		})

	var top10_share: float = float(top10_sum) / float(n)
	var dup_share: float = float(n - exact_counts.size()) / float(n)
	return {
		"n": n,
		"name_masked": use_masked,
		"unique_headlines": exact_counts.size(),
		"unique_stems": stem_counts.size(),
		"h_headline": snappedf(h_headline, 0.0001),
		"h_stem": snappedf(h_stem, 0.0001),
		"h_stem_bits": snappedf(h_stem_bits, 0.001),
		"h_stem_evenness": snappedf(h_stem_evenness, 0.0001),
		"h_stem_2500": snappedf(h_stem_2500, 0.0001),
		"top10_stem_share": snappedf(top10_share, 0.0001),
		"top10_stem_pct": snappedf(top10_share * 100.0, 0.01),
		"top10_stems": top10_list,
		"exact_dup_share": snappedf(dup_share, 0.0001),
		"exact_dup_pct": snappedf(dup_share * 100.0, 0.01),
		"pass_entropy_ge_0_85": h_headline >= 0.85 and h_stem >= 0.85 and h_stem_evenness >= 0.85 and stem_counts.size() >= 250,
		"pass_top10_stem_le_0_08": top10_share <= 0.08,
		"pass_exact_dup_le_0_015": dup_share <= 0.015,
	}


static func _check_prose_grammar_lint(
	text: String, locale: String, comp_id: String, ev: Dictionary, db: WorldDB, masked_text: String = ""
) -> String:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return ""
	# 1. Explicit VI bare-particle check (zero broken "Càng <Name>", "Đích <Name>", "Vừa <Name>", etc.).
	# Check the name-masked headline when supplied so legitimate Vietnamese NPC surnames (`Đoạn`, `Lại`, etc.)
	# at sentence start (`<NAME> ...`) are not falsely flagged while genuine bare-particle frames (`Đoạn <NAME>`)
	# are still strictly caught.
	if locale == "vi":
		var lead_src: String = masked_text.strip_edges() if not masked_text.strip_edges().is_empty() else trimmed
		var cleaned: String = lead_src.replace(",", " ").replace(":", " ").replace(";", " ")
		var words: PackedStringArray = cleaned.split(" ", false)
		if not words.is_empty() and _VI_FORBIDDEN_BARE_PARTICLES.has(str(words[0]).to_lower()):
			return "vi_bare_particle:" + str(words[0])
	# 2. Explicit double-location / double-sect check (strictly <= 1 location/sect phrase per headline).
	if comp_id != "ruin_formed" and comp_id != "great_power_shift":
		var data_v: Variant = ev.get("data", null)
		var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		var prose_v: Variant = data_d.get("prose", null)
		var slots: Dictionary = (prose_v as Dictionary).get("slots", {}) as Dictionary if prose_v is Dictionary and (prose_v as Dictionary).get("slots") is Dictionary else {}
		var place_id: String = str(slots.get("place_id", "")).strip_edges()
		if place_id.is_empty():
			var pl_arr: Array = Array(ev.get("places", [])) if ev.get("places") is Array else []
			if not pl_arr.is_empty():
				place_id = str(pl_arr[0]).strip_edges()
		var sect_id: String = str(slots.get("sect_id", data_d.get("sect_id", ""))).strip_edges()
		var place_name: String = str(slots.get("place", "")).strip_edges()
		if place_name.is_empty() and place_id != "" and db != null:
			var prec: Dictionary = db.peek_record("places", place_id)
			place_name = str(prec.get("name", "")).strip_edges()
		var sect_name: String = str(slots.get("sect", "")).strip_edges()
		if sect_name.is_empty() and sect_id != "" and db != null:
			var srec: Dictionary = db.peek_record("sects", sect_id)
			sect_name = str(srec.get("name", "")).strip_edges()
		if place_name.length() >= 3 and trimmed.count(place_name) > 1:
			return "double_place:" + place_name
		if sect_name.length() >= 3 and trimmed.count(sect_name) > 1:
			return "double_sect:" + sect_name
		if (
			place_name.length() >= 3
			and sect_name.length() >= 3
			and place_name != sect_name
			and not place_name.contains(sect_name)
			and not sect_name.contains(place_name)
			and trimmed.contains(place_name)
			and trimmed.contains(sect_name)
		):
			return "double_location_and_sect:%s+%s" % [place_name, sect_name]
	return ""


static func _check_prose_line_hygiene(text: String, token_re: RegEx, raw_id_re: RegEx) -> String:
	if text.strip_edges().is_empty():
		return "empty"
	if text.contains("[MISSING:"):
		return "missing_key"
	if text.contains("{") or text.contains("}") or token_re.search(text) != null:
		return "unfilled_token"
	if raw_id_re.search(text) != null:
		return "raw_id_leak"
	return ""


static func _collect_cast_memories_and_bios(
	db: WorldDB, loc_en: RefCounted = null, loc_vi: RefCounted = null
) -> Dictionary:
	var people_tbl: Dictionary = db.table_view("people")
	var sects_tbl: Dictionary = db.table_view("sects")
	var w_led: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var lins_tbl: Dictionary = w_led.get("dao_lineages", {}) as Dictionary if w_led.get("dao_lineages") is Dictionary else {}

	var mem_counts: Array = []
	var kind_counts: Array = []
	var bio_cands: Array = []

	var sorted_pids: Array[String] = []
	for raw_pid in people_tbl:
		sorted_pids.append(str(raw_pid))
	sorted_pids.sort()

	for pid in sorted_pids:
		var pv: Variant = people_tbl.get(pid, null)
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var ck: String = str(p.get("cast_key", "")).strip_edges()
		if ck == "":
			continue
		var lived_age: float = float(p.get("age", 0.0))
		if lived_age < 100.0 and p.has("death_age"):
			lived_age = maxf(lived_age, float(p.get("death_age", 0.0)))
		if lived_age < 100.0 and p.has("born_year") and p.has("dead_year"):
			lived_age = maxf(lived_age, float(int(p.get("dead_year", 0)) - int(p.get("born_year", 0))))
		if lived_age < 100.0:
			continue

		var mems_v: Variant = p.get("memories", [])
		var mems: Array = mems_v as Array if mems_v is Array else []
		var distinct_kinds: Dictionary = {}
		for rm in mems:
			if rm is Dictionary:
				var mk: String = str((rm as Dictionary).get("kind", ""))
				if mk != "":
					distinct_kinds[mk] = true
		mem_counts.append(float(mems.size()))
		kind_counts.append(float(distinct_kinds.size()))

		var has_shift: bool = int(p.get("last_trait_shift_season", -99999)) > -9999
		var has_forged: bool = (
			bool(p.get("milestone_forged", false))
			or str(p.get("milestone_forged_name", "")).strip_edges() != ""
			or (p.get("milestone_forged_parts") is Dictionary and not (p["milestone_forged_parts"] as Dictionary).is_empty())
		)
		var d_lin_id: String = str(p.get("dao_lineage_id", "")).strip_edges()
		var sm_lin_id: String = str(p.get("su_mon_lineage_id", "")).strip_edges()
		var has_lin: bool = d_lin_id != "" or sm_lin_id != ""
		var has_pers: bool = p.get("npc_traits") is Dictionary and not Array((p["npc_traits"] as Dictionary).get("personality", [])).is_empty()
		var score: int = (
			mems.size() * 8
			+ distinct_kinds.size() * 14
			+ (50 if has_shift else 0)
			+ (35 if has_forged else 0)
			+ (45 if has_lin else 0)
			+ (60 if has_pers else 0)
			+ (40 if bool(p.get("alive", false)) else 0)
		)
		bio_cands.append({
			"pid": pid,
			"score": score,
			"lived_age": lived_age,
			"distinct_kinds": distinct_kinds.size(),
		})

	bio_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["score"])
		var sb: int = int(b["score"])
		if sa != sb:
			return sa > sb
		return str(a["pid"]) < str(b["pid"])
	)

	var sample_bios: Array = []
	for bi in mini(3, bio_cands.size()):
		var bpid: String = str((bio_cands[bi] as Dictionary)["pid"])
		var bp: Dictionary = people_tbl[bpid] as Dictionary
		var sid: String = str(bp.get("sect_id", ""))
		var sname: String = str((sects_tbl.get(sid, {}) as Dictionary).get("name", sid)) if sects_tbl.get(sid) is Dictionary else ""
		var d_lin_id2: String = str(bp.get("dao_lineage_id", "")).strip_edges()
		var sm_lin_id2: String = str(bp.get("su_mon_lineage_id", "")).strip_edges()
		var lin_info: Array = []
		for lid in [d_lin_id2, sm_lin_id2]:
			if lid != "" and lins_tbl.get(lid) is Dictionary:
				var ld: Dictionary = lins_tbl[lid] as Dictionary
				lin_info.append({
					"id": lid,
					"name": str(ld.get("name", "")),
					"kind": str(ld.get("kind", "")),
					"renown": int(ld.get("renown", 0)),
					"cult_bonus": float(ld.get("cult_bonus", 0.0)),
					"bt_bonus": float(ld.get("bt_bonus", 0.0)),
				})
		var nt_v: Variant = bp.get("npc_traits", {})
		var pers_traits: Array = Array((nt_v as Dictionary).get("personality", [])) if nt_v is Dictionary else []
		var bio_chronicle: Array = []
		if loc_en != null and loc_vi != null:
			var pev_list: Array = db.events_of(bpid)
			pev_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ya: int = int(a.get("year", 0))
				var yb: int = int(b.get("year", 0))
				if ya != yb:
					return ya < yb
				var sa2: int = int(a.get("season", 0))
				var sb2: int = int(b.get("season", 0))
				if sa2 != sb2:
					return sa2 < sb2
				return str(a.get("id", "")) < str(b.get("id", ""))
			)
			for raw_ev in pev_list:
				if not (raw_ev is Dictionary):
					continue
				var ev_c: Dictionary = raw_ev as Dictionary
				var et_c: String = str(ev_c.get("type", ""))
				if et_c == "milestone_intent" or et_c == "npc_agency":
					continue
				var en_c: String = (
					_ProseComposer.compose_event(loc_en, ev_c, db)
					if _ProseComposer.has_composer_payload(ev_c)
					else str(loc_en.call("render_chronicle", ev_c))
				)
				var vi_c: String = (
					_ProseComposer.compose_event(loc_vi, ev_c, db)
					if _ProseComposer.has_composer_payload(ev_c)
					else str(loc_vi.call("render_chronicle", ev_c))
				)
				if en_c.strip_edges().is_empty() and vi_c.strip_edges().is_empty():
					continue
				bio_chronicle.append({
					"eid": str(ev_c.get("id", "")),
					"year": int(ev_c.get("year", 0)),
					"season": int(ev_c.get("season", 0)),
					"type": et_c,
					"en": en_c,
					"vi": vi_c,
				})
				if bio_chronicle.size() >= 24:
					break
		sample_bios.append({
			"pid": bpid,
			"name": str(bp.get("name", bpid)),
			"cast_key": str(bp.get("cast_key", "")),
			"alive": bool(bp.get("alive", false)),
			"age": snappedf(float((bio_cands[bi] as Dictionary)["lived_age"]), 0.1),
			"realm_index": int(bp.get("realm_index", 0)),
			"sect_name": sname,
			"sect_rank": str(bp.get("sect_rank", "")),
			"personality_traits": pers_traits,
			"last_trait_shift_season": int(bp.get("last_trait_shift_season", -1)),
			"milestone_forged_name": str(bp.get("milestone_forged_name", "")),
			"milestone_forged_parts": (bp["milestone_forged_parts"] as Dictionary).duplicate(true) if bp.get("milestone_forged_parts") is Dictionary else {},
			"milestone_founded_clan": bool(bp.get("milestone_founded_clan", false)),
			"milestone_cult_bonus": snappedf(float(bp.get("milestone_cult_bonus", 0.0)), 0.001),
			"lineages": lin_info,
			"memories_count": Array(bp.get("memories", [])).size(),
			"distinct_memory_kinds": int((bio_cands[bi] as Dictionary)["distinct_kinds"]),
			"memories": Array(bp.get("memories", [])).duplicate(true),
			"chronicle": bio_chronicle,
		})

	var mem_stats: Dictionary = _compute_float_stats(mem_counts)
	var kind_stats: Dictionary = _compute_float_stats(kind_counts)
	return {
		"cast_100y_count": mem_counts.size(),
		"memories_per_npc": mem_stats,
		"distinct_kinds_per_npc": kind_stats,
		"pass_memories_p50_ge_6": float(mem_stats["p50"]) >= 6.0,
		"pass_memories_mean_ge_6": float(mem_stats["mean"]) >= 6.0,
		"pass_distinct_kinds_p50_ge_6": float(kind_stats["p50"]) >= 6.0,
		"pass_distinct_kinds_mean_ge_6": float(kind_stats["mean"]) >= 6.0,
		"sample_biographies": sample_bios,
	}


static func _collect_phase2_telemetry(
	db: WorldDB, end_year: int, max_active_great_sects: int
) -> Dictionary:
	var w_led: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var sects_tbl: Dictionary = db.table_view("sects")
	var places_tbl: Dictionary = db.table_view("places")
	var people_tbl: Dictionary = db.table_view("people")

	var sect_name_of := func(sid: String) -> String:
		if sid == "":
			return ""
		var sv: Variant = sects_tbl.get(sid, null)
		return str((sv as Dictionary).get("name", sid)) if sv is Dictionary else sid

	var place_name_of := func(plid: String) -> String:
		if plid == "":
			return ""
		var pv: Variant = places_tbl.get(plid, null)
		return str((pv as Dictionary).get("name", plid)) if pv is Dictionary else plid

	var person_name_of := func(pid: String) -> String:
		if pid == "":
			return ""
		var pv: Variant = people_tbl.get(pid, null)
		return str((pv as Dictionary).get("name", pid)) if pv is Dictionary else pid

	# 1. Dynamic Ages (`dynamic_eras`)
	var raw_eras: Array = Array(w_led.get("dynamic_eras", []))
	var dyn_eras_out: Array = []
	var distinct_archetypes: Dictionary = {}
	var eras_post_1350: int = 0
	var short_lt_30y: int = 0
	var over_75y: int = 0
	for raw_e in raw_eras:
		if not (raw_e is Dictionary):
			continue
		var de: Dictionary = raw_e as Dictionary
		var aid: String = str(de.get("archetype_id", ""))
		var sy: int = int(de.get("start_year", 0))
		var ey: int = int(de.get("end_year", -1))
		if aid != "":
			distinct_archetypes[aid] = true
		if sy >= 1350:
			eras_post_1350 += 1
		var dur: int = (ey - sy) if ey >= 0 else (end_year - sy)
		if ey >= 0 and dur < 30:
			short_lt_30y += 1
		if dur > 75:
			over_75y += 1
		dyn_eras_out.append({
			"id": str(de.get("id", "")),
			"archetype_id": aid,
			"ordinal": int(de.get("ordinal", 1)),
			"start_year": sy,
			"end_year": ey,
			"duration_years": dur,
			"trigger_reason": str(de.get("trigger_reason", "")),
		})

	# 2. Great Powers & Hegemony (`great_powers`)
	var gp_v: Variant = w_led.get("great_powers", {})
	var gp: Dictionary = gp_v as Dictionary if gp_v is Dictionary else {}
	var raw_ranked: Array = Array(gp.get("ranked", []))
	var top6_out: Array = []
	for raw_r in raw_ranked:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var rsid: String = str(r.get("sect_id", ""))
		top6_out.append({
			"rank": int(r.get("rank", 0)),
			"sect_id": rsid,
			"sect_name": sect_name_of.call(rsid),
			"power_score": snappedf(float(r.get("power_score", 0.0)), 0.01),
			"regions": int(r.get("regions", 0)),
			"members": int(r.get("members", 0)),
			"treasury": snappedf(float(r.get("treasury", 0.0)), 0.01),
		})

	var raw_hist: Array = Array(gp.get("history", []))
	var shifts_out: Array = []
	var shifts_by_kind: Dictionary = {
		"hegemon_change": 0,
		"top6_enter": 0,
		"top6_exit": 0,
		"sect_promoted": 0,
		"sect_demoted": 0,
		"sect_shattered": 0,
	}
	for raw_h in raw_hist:
		if not (raw_h is Dictionary):
			continue
		var h: Dictionary = raw_h as Dictionary
		var hk: String = str(h.get("kind", ""))
		var hsid: String = str(h.get("sect_id", ""))
		var hpsid: String = str(h.get("prev_sect_id", ""))
		shifts_by_kind[hk] = int(shifts_by_kind.get(hk, 0)) + 1
		shifts_out.append({
			"year": int(h.get("year", 0)),
			"kind": hk,
			"sect_id": hsid,
			"sect_name": sect_name_of.call(hsid),
			"prev_sect_id": hpsid,
			"prev_sect_name": sect_name_of.call(hpsid),
			"rank": int(h.get("rank", 0)),
		})
	var heg_id: String = str(gp.get("hegemon_id", ""))
	var heg_ratio: float = snappedf(float(gp.get("hegemony_ratio", 1.0)), 0.0001)

	# 3. Permanent Ruins & Landmarks (`ruins`)
	var raw_ruins: Array = Array(w_led.get("ruins", []))
	var ruins_by_kind: Dictionary = {
		"sect_fall": 0,
		"mega_battle": 0,
		"ht_fall": 0,
		"god_shatter": 0,
	}
	var ruins_by_status: Dictionary = {
		"ruined": 0,
		"scarred_landmark": 0,
	}
	var ruins_map_active: int = 0
	var ruins_out: Array = []
	for raw_u in raw_ruins:
		if not (raw_u is Dictionary):
			continue
		var u: Dictionary = raw_u as Dictionary
		var rk: String = str(u.get("kind", ""))
		var rs: String = str(u.get("status", "ruined"))
		var rpl: String = str(u.get("place_id", ""))
		var rsid2: String = str(u.get("source_sect_id", ""))
		var rpid2: String = str(u.get("source_person_id", ""))
		var ma: bool = bool(u.get("map_active", true))
		ruins_by_kind[rk] = int(ruins_by_kind.get(rk, 0)) + 1
		ruins_by_status[rs] = int(ruins_by_status.get(rs, 0)) + 1
		if ma:
			ruins_map_active += 1
		ruins_out.append({
			"id": str(u.get("id", "")),
			"year": int(u.get("year", 0)),
			"kind": rk,
			"status": rs,
			"place_id": rpl,
			"place_name": place_name_of.call(rpl),
			"source_sect_id": rsid2,
			"source_sect_name": sect_name_of.call(rsid2),
			"source_person_id": rpid2,
			"source_person_name": person_name_of.call(rpid2),
			"delve_count": int(u.get("delve_count", 0)),
			"map_active": ma,
			"market_detached": bool(u.get("market_detached", false)),
		})

	# 4. Historical Annual Series (`annual_series`)
	var ser_v: Variant = w_led.get("annual_series", {})
	var ser: Dictionary = ser_v as Dictionary if ser_v is Dictionary else {}
	var ser_points: int = Array(ser.get("years", [])).size()
	var ser_raw_buf: PackedByteArray = JSON.stringify(ser, "", false, true).to_utf8_buffer()
	var ser_gz_buf: PackedByteArray = ser_raw_buf.compress(FileAccess.COMPRESSION_GZIP)
	var ser_raw_bytes: int = ser_raw_buf.size()
	var ser_gz_bytes: int = ser_gz_buf.size()
	var ser_min_cov: float = INF
	for cv in Array(ser.get("commons_min_cover", [])):
		var fcv: float = float(cv)
		if is_finite(fcv) and fcv >= 0.0:
			ser_min_cov = minf(ser_min_cov, fcv)
	var ser_min_cov_out: float = snappedf(ser_min_cov, 0.001) if ser_min_cov < INF else 0.0

	var active_great_end: int = 0
	for sv in sects_tbl.values():
		if sv is Dictionary and str((sv as Dictionary).get("status", "")) == "active" and str((sv as Dictionary).get("kind", "")) == "great":
			active_great_end += 1
	var max_greats: int = maxi(max_active_great_sects, active_great_end)

	var pass_eras: bool = dyn_eras_out.size() >= 3 and eras_post_1350 >= 1 and short_lt_30y == 0 and over_75y == 0
	var pass_gp: bool = shifts_out.size() >= 2 and max_greats <= 9
	var pass_ruins: bool = ruins_out.size() >= 2
	var pass_series: bool = ser_points >= 200 and ser_gz_bytes < 25600
	return {
		"active_era_id": str(w_led.get("active_era_id", "")),
		"dynamic_eras_total": dyn_eras_out.size(),
		"dynamic_eras_distinct": distinct_archetypes.size(),
		"dynamic_eras_post_1350": eras_post_1350,
		"dynamic_eras_short_lt_30y": short_lt_30y,
		"dynamic_eras_over_75y": over_75y,
		"dynamic_eras": dyn_eras_out,
		"great_power_shifts_total": shifts_out.size(),
		"great_power_shifts_by_kind": shifts_by_kind,
		"great_power_shifts": shifts_out,
		"great_powers_top6": top6_out,
		"hegemon_id": heg_id,
		"hegemon_name": sect_name_of.call(heg_id),
		"hegemony_ratio": heg_ratio,
		"active_great_sects_end": active_great_end,
		"max_active_great_sects": max_greats,
		"permanent_ruins_total": ruins_out.size(),
		"permanent_ruins_map_active": ruins_map_active,
		"permanent_ruins_by_kind": ruins_by_kind,
		"permanent_ruins_by_status": ruins_by_status,
		"permanent_ruins": ruins_out,
		"annual_series_points": ser_points,
		"annual_series_raw_bytes": ser_raw_bytes,
		"annual_series_gz_bytes": ser_gz_bytes,
		"annual_series_commons_min_cover": ser_min_cov_out,
		"pass_dynamic_eras_ge_3": dyn_eras_out.size() >= 3,
		"pass_dynamic_eras_distinct_ge_3": distinct_archetypes.size() >= 3,
		"pass_dynamic_eras_post_1350_ge_1": eras_post_1350 >= 1,
		"pass_dynamic_eras_cadence": short_lt_30y == 0 and over_75y == 0,
		"pass_great_power_shifts_ge_2": shifts_out.size() >= 2,
		"pass_great_sect_cap_le_9": max_greats <= 9,
		"pass_permanent_ruins_ge_2": ruins_out.size() >= 2,
		"pass_annual_series_gz_lt_25600": ser_gz_bytes < 25600,
		"pass_all_phase2_gates": pass_eras and pass_gp and pass_ruins and pass_series,
	}


static func _drain_mortal_pending(session: GameSession) -> void:
	for _ev_i in 12:
		if session.has_pending_mercy():
			session.choose_mercy(false)
		elif session.has_pending_event():
			var ev_d: Dictionary = session.pending_event if session.pending_event is Dictionary else {}
			var ch_arr: Array = Array(ev_d.get("choices", []))
			var resolved: bool = false
			for ci in range(ch_arr.size() - 1, -1, -1):
				var cr: Dictionary = session.choose(ci)
				if bool(cr.get("ok", false)) or not session.has_pending_event():
					resolved = true
					break
			if not resolved:
				for ci in range(maxi(1, ch_arr.size())):
					var cr2: Dictionary = session.choose(ci)
					if bool(cr2.get("ok", false)) or not session.has_pending_event():
						resolved = true
						break
			if not resolved and session.has_pending_event():
				session.pending_event = {}
				session.pending_meta = {}
				break
		else:
			break


func _run(cfg: Dictionary) -> int:
	var t_wall0: int = Time.get_ticks_usec()
	var seed_v: int = int(cfg["seed"])
	var seasons: int = int(cfg["seasons"])
	var ratings_on: bool = bool(cfg["ratings_on"])
	var save_ckpts: Dictionary = cfg["save_checkpoints"] as Dictionary

	var gd: GameData = GameData.load_from(str(cfg["data_dir"]))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = ratings_on
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var llm := LlmService.new(gd)
	llm.enabled = false

	var run_mode: String = str(cfg.get("mode", "observer"))
	var hl_sample_cap: int = int(cfg.get("headline_samples", 50))
	var hl_rng := RandomNumberGenerator.new()
	hl_rng.seed = int(RngUtils.stable_hash("gate2_hl_reservoir:%d:%s" % [seed_v, run_mode]))
	var y1350_hl_seen: int = 0
	var mortal_seasons_played: int = 0
	var mortal_successions: int = 0
	var mortal_post_death_observer_seasons: int = 0

	var t_gen0: int = Time.get_ticks_usec()
	var session := GameSession.new(gd, llm, tree)
	session.ratings_background = false
	var init_res: Dictionary = (
		session.new_game(seed_v, {"playthrough_mode": "continue"})
		if run_mode == "mortal"
		else session.new_game(seed_v, {}, null, "observer")
	)
	var worldgen_s: float = float(Time.get_ticks_usec() - t_gen0) / 1_000_000.0
	if not bool(init_res.get("ok", false)):
		printerr("ERROR: new_game %s failed: %s" % [run_mode, str(init_res)])
		return 1

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var l10n_cfg: Dictionary = gd.file("localization") if gd.registry.has_file("localization") else {}
	var loc_en := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_en.bind_game_data(gd)
	loc_en.set_locale("en")
	var loc_vi := _Loc.new(l10n_cfg, TranslationDomain.new())
	loc_vi.bind_game_data(gd)
	loc_vi.set_locale("vi")

	var token_re := RegEx.new()
	token_re.compile("\\{[A-Za-z0-9_]+\\}")
	var raw_id_re := RegEx.new()
	raw_id_re.compile(_RAW_ID_RE_PATTERN)

	# Record Y1200 cast members for early cast survival & watched-cast turn interval (read-only!).
	var initial_cast_ids: Array[String] = []
	var initial_fixed_ids: Array[String] = []
	for raw_p in session.db.living_raw():
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			if bool(pd.get("is_beast", false)):
				continue
			var ck: String = str(pd.get("cast_key", "")).strip_edges()
			if ck != "":
				var pid_c: String = str(pd.get("id", ""))
				initial_cast_ids.append(pid_c)
				if bool(pd.get("fixed", false)):
					initial_fixed_ids.append(pid_c)
	initial_cast_ids.sort()
	initial_fixed_ids.sort()
	var tracked_src: Array[String] = initial_fixed_ids if not initial_fixed_ids.is_empty() else initial_cast_ids
	var tracked_cast_16: Dictionary = {}
	var tracked_cast_turns: Dictionary = {}
	for i in mini(16, tracked_src.size()):
		tracked_cast_16[tracked_src[i]] = true
		tracked_cast_turns[tracked_src[i]] = []
	var all_cast_turns: Dictionary = {}
	for cid_all in initial_cast_ids:
		all_cast_turns[cid_all] = []
	var cast16_beat_types: Dictionary = {}

	# Bootstrap snapshot (Y1200, before tick 0) — copy scalar fields before ticking!
	var boot_arcs_rec: Dictionary = session.db.npc_arcs()
	var boot_active: Array = (boot_arcs_rec.get("active", []) as Array).duplicate(true)
	var boot_active_count: int = boot_active.size()
	var boot_season_admitted: int = int(boot_arcs_rec.get("season_admitted", -1))
	var boot_fam_counts: Dictionary = {}
	for f in _FAMILIES:
		boot_fam_counts[f] = 0

	var arcs_seen: Dictionary = {} # arc_id -> meta
	var distinct_lead_a: Dictionary = {}
	var distinct_leads_any: Dictionary = {}
	var seeded_by_family: Dictionary = {}
	var active_arc_seasons_by_family: Dictionary = {}
	var resolved_by_family: Dictionary = {}
	var arc_climax_by_family: Dictionary = {}
	for f in _FAMILIES:
		seeded_by_family[f] = 0
		active_arc_seasons_by_family[f] = 0
		resolved_by_family[f] = 0
		arc_climax_by_family[f] = 0

	var pair_last_closed_season: Dictionary = {}
	var pair_last_seeded_season: Dictionary = {}
	var pair_repeat_lt40_from_close: int = 0
	var pair_repeat_lt40_from_seed: int = 0
	var pair_repeat_samples: Array = []

	var people_tbl_0: Dictionary = session.db.table_view("people")
	for raw_a in boot_active:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("arc_id", ""))
		var fam: String = str(a.get("family", ""))
		var roles: Dictionary = a.get("roles", {}) as Dictionary
		var la: String = str(roles.get("lead_a", ""))
		var lb: String = str(roles.get("lead_b", ""))
		var ss: int = int(a.get("seeded_season", session.season_index()))
		boot_fam_counts[fam] = int(boot_fam_counts.get(fam, 0)) + 1
		seeded_by_family[fam] = int(seeded_by_family.get(fam, 0)) + 1
		distinct_lead_a[la] = true
		distinct_leads_any[la] = true
		distinct_leads_any[lb] = true
		var pk: String = _pair_key(la, lb)
		pair_last_seeded_season[pk] = ss
		var pa0: Dictionary = people_tbl_0.get(la, {}) as Dictionary if people_tbl_0.get(la, null) is Dictionary else {}
		var pb0: Dictionary = people_tbl_0.get(lb, {}) as Dictionary if people_tbl_0.get(lb, null) is Dictionary else {}
		arcs_seen[aid] = {
			"family": fam,
			"lead_a": la,
			"lead_b": lb,
			"seeded_season": ss,
			"seeded_year": session.year,
			"bootstrap": true,
			"born_a_explicit": int(pa0.get("born_year", -1)),
			"born_b_explicit": int(pb0.get("born_year", -1)),
			"born_a_inferred": int(pa0.get("born_year", session.year - int(floorf(float(pa0.get("age", 16.0)))))),
			"born_b_inferred": int(pb0.get("born_year", session.year - int(floorf(float(pb0.get("age", 16.0)))))),
		}

	var census_samples: Dictionary = {}
	census_samples["Y1200"] = _collect_census(gd, session.db, session.year)
	var save_samples: Dictionary = {}
	if save_ckpts.has(0):
		var keep0: String = str(cfg["keep_save_dir"]) if int(cfg["keep_save_at"]) == 0 else ""
		save_samples["Y0_s0"] = _measure_save_checkpoint(gd, tree, session, 0, seed_v, keep0)

	# Timing accumulators
	var step_samples: Dictionary = {}
	for k in _TICK_STEPS:
		step_samples[k] = []
	var s8_3_eval_ms: Array = []
	var s8_3_travel_ms: Array = []
	var s8_3_coloc_ms: Array = []
	var s8_3_arcs_ms: Array = []
	var s8_3_milestones_ms: Array = []
	var s8_3_total_ms: Array = []
	var obs_step_wall_ms: Array = []
	var milestones_started_total: int = 0
	var milestones_resolved_total: int = 0
	var trait_shifts_total: int = 0
	var prose_corpus_en: Array = []
	var prose_corpus_vi: Array = []
	var prose_masked_en: Array = []
	var prose_masked_vi: Array = []
	var prose_by_comp_id: Dictionary = {}
	var prose_switch_failures: int = 0
	var prose_hygiene_violations: int = 0
	var prose_hygiene_samples: Array = []
	var prose_grammar_lint_violations: int = 0
	var prose_bare_particle_violations: int = 0
	var prose_double_location_violations: int = 0
	var prose_grammar_lint_samples: Array = []
	var y1350_headline_samples: Array = []
	var y1350_comp_sample_counts: Dictionary = {}

	# Arc concurrency & lifecycle accumulators
	var active_counts: Array = []
	var cur_below_60_streak: int = 0
	var max_below_60_streak: int = 0
	var below_60_seasons: int = 0
	var invariant_violations: int = 0
	var resolved_total: int = 0
	var arc_climax_total: int = 0
	var resolved_arc_ids: Dictionary = {}
	var fallback_total: int = 0
	var fallback_by_reason: Dictionary = {
		"actor_died": 0,
		"actor_possessed": 0,
		"player_courting": 0,
		"timeout": 0,
	}
	var arc_duels_total: int = 0
	var agency_duels_total: int = 0
	var agency_deaths_total: int = 0
	var agency_arrivals_total: int = 0
	var agency_encounters_total: int = 0

	# Economy & Ledger accumulators
	var gap_max_abs: float = 0.0
	var gap_gt_1e5_seasons: int = 0
	var pool_min_cover: float = INF
	var pool_below_2s_count: int = 0

	# Ghost text & event counts
	var arc_events_checked: int = 0
	var scripted_events_checked: int = 0
	var cast_life_events_checked: int = 0
	var ghost_text_violations: int = 0
	var ghost_text_samples: Array = []

	# Population bounds across all seasons
	var living_min: int = int(census_samples["Y1200"]["living_cultivators"])
	var living_max: int = living_min
	var na_min: int = int(census_samples["Y1200"]["nguyen_anh"])
	var na_max: int = na_min
	var ht_min: int = int(census_samples["Y1200"]["hoa_than"])
	var ht_max: int = ht_min
	var ht_samples: Array = [ht_min]
	var ht_final: int = ht_min
	var max_active_great_sects: int = 0
	for sv0 in session.db.table_view("sects").values():
		if sv0 is Dictionary and str((sv0 as Dictionary).get("status", "")) == "active" and str((sv0 as Dictionary).get("kind", "")) == "great":
			max_active_great_sects += 1

	# Cast survival snapshots (both all cast_key cultivators and fixed featured cast)
	var cast_survival: Dictionary = {
		"Y1200": {
			"alive": initial_cast_ids.size(),
			"total": initial_cast_ids.size(),
			"pct": 100.0,
			"fixed_alive": initial_fixed_ids.size(),
			"fixed_total": initial_fixed_ids.size(),
			"fixed_pct": 100.0,
		}
	}

	# Post-1349 (Y1350..Y1400) seeded arc stats
	var late_arcs_seeded_total: int = 0
	var late_arcs_lead_a_explicit: int = 0
	var late_arcs_any_explicit: int = 0
	var late_arcs_lead_a_inferred: int = 0
	var late_arcs_any_inferred: int = 0

	# Also track Y1370..Y1400 (once 1350-born cohorts reach age >= 20!)
	var late1370_arcs_seeded_total: int = 0
	var late1370_arcs_lead_a_explicit: int = 0
	var late1370_arcs_any_explicit: int = 0
	var late1370_arcs_lead_a_inferred: int = 0
	var late1370_arcs_any_inferred: int = 0

	var money := MoneyLedger.new(session.db, session.player if run_mode == "mortal" else null)
	print("[Gate2] Starting mode=%s seed=%d seasons=%d ratings=%s backend=%s build=%s (worldgen=%.2fs, bootstrap_arcs=%d)" % [
		run_mode, seed_v, seasons, str(ratings_on), _backend_kind(), _build_kind(), worldgen_s, boot_active.size()
	])

	for s_i in range(1, seasons + 1):
		if run_mode == "mortal" and not session.is_observer_mode():
			_drain_mortal_pending(session)
			if session.life_over:
				var sopts: Dictionary = session.succession_options()
				var heirs: Array = Array(sopts.get("heirs", []))
				var succeeded: bool = false
				if not heirs.is_empty():
					var h0: Variant = heirs[0]
					var hid: String = str((h0 as Dictionary).get("id", (h0 as Dictionary).get("person_id", ""))) if h0 is Dictionary else str(h0)
					if hid != "":
						var sr: Dictionary = session.succeed_heir(hid, {})
						if bool(sr.get("ok", false)):
							succeeded = true
							mortal_successions += 1
				if not succeeded:
					var obs_tr: Dictionary = session.enter_observer_mode("post_death")
					if not bool(obs_tr.get("ok", false)):
						printerr("ERROR: mortal post_death transition failed at s=%d: %s" % [s_i, str(obs_tr)])
						return 1
			money = MoneyLedger.new(session.db, session.player)
		var mission_est: Dictionary = _pre_tick_mission_est(gd, session.db, money)
		var ev_next_before: int = session.db.next_id_of("events")

		var step_prof: Dictionary = {}
		session.ticker.profile_us = step_prof
		var t_obs0: int = Time.get_ticks_usec()
		var step_res: Dictionary
		if run_mode == "mortal" and not session.is_observer_mode():
			var pre_si: int = session.season_index()
			step_res = session.cultivate(1)
			if session.season_index() == pre_si:
				_drain_mortal_pending(session)
				if session.life_over:
					var obs_tr2: Dictionary = session.enter_observer_mode("post_death")
					if bool(obs_tr2.get("ok", false)):
						step_res = session.observer_step("10x", {"preset": "quiet"}, {})
						mortal_post_death_observer_seasons += 1
				else:
					step_res = session.cultivate(1)
					if bool(step_res.get("ok", false)):
						mortal_seasons_played += 1
			else:
				mortal_seasons_played += 1
		else:
			step_res = session.observer_step("10x", {"preset": "quiet"}, {})
			if run_mode == "mortal":
				mortal_post_death_observer_seasons += 1
		var obs_us: int = Time.get_ticks_usec() - t_obs0
		session.ticker.profile_us = null

		if not bool(step_res.get("ok", false)):
			printerr("ERROR: step (%s) failed at s=%d: %s" % [run_mode, s_i, str(step_res)])
			return 1

		obs_step_wall_ms.append(float(obs_us) / 1000.0)
		for k in _TICK_STEPS:
			(step_samples[k] as Array).append(float(int(step_prof.get(k, 0))) / 1000.0)

		var td: Dictionary = session.ticker.last_s8_3_timing
		var ev_ms: float = float(td.get("eval_ms", float(int(step_prof.get("S8_3_eval_us", 0))) / 1000.0))
		var tr_ms: float = float(td.get("travel_ms", float(int(step_prof.get("S8_3_travel_us", 0))) / 1000.0))
		var co_ms: float = float(td.get("coloc_ms", float(int(step_prof.get("S8_3_coloc_us", 0))) / 1000.0))
		var ar_ms: float = float(td.get("arcs_ms", float(int(step_prof.get("S8_3_arcs_us", 0))) / 1000.0))
		var ms_ms: float = float(td.get("milestones_ms", 0.0))
		var tot_s83: float = float(int(step_prof.get("S8_3_agency", 0))) / 1000.0
		if tot_s83 <= 0.0:
			tot_s83 = float(td.get("total_s8_3_ms", ev_ms + tr_ms + co_ms + ar_ms + ms_ms))
		s8_3_eval_ms.append(ev_ms)
		s8_3_travel_ms.append(tr_ms)
		s8_3_coloc_ms.append(co_ms)
		s8_3_arcs_ms.append(ar_ms)
		s8_3_milestones_ms.append(ms_ms)
		s8_3_total_ms.append(tot_s83)

		agency_arrivals_total += int(td.get("arrived_count", 0))
		agency_encounters_total += int(td.get("encounters", 0))
		agency_duels_total += int(td.get("duels", 0))
		agency_deaths_total += int(td.get("deaths", 0))
		milestones_started_total += int(td.get("milestones_started", 0))
		milestones_resolved_total += int(td.get("milestones_resolved", 0))

		# MoneyLedger conservation check every season
		var sc: Dictionary = money.season_check()
		var g_abs: float = absf(float(sc.get("gap", 0.0)))
		gap_max_abs = maxf(gap_max_abs, g_abs)
		if g_abs >= 1e-5:
			gap_gt_1e5_seasons += 1

		# Pool cover check every season
		if not mission_est.is_empty():
			for m in WorldEconomy._sorted_markets(session.db):
				var msid: String = str(m.sect_id)
				var m_cash: float = float(mission_est.get(msid, 0.0))
				if m_cash > 1e-6:
					var cov: float = money.balance("pool:" + msid) / m_cash
					pool_min_cover = minf(pool_min_cover, cov)
					if cov < 2.0 - 1e-6:
						pool_below_2s_count += 1

		# Inspect newly emitted events for arc closures, ghost text, and watched-cast turns.
		var abs_s: int = session.season_index()
		var ev_next_after: int = session.db.next_id_of("events")
		var ev_tbl: Dictionary = session.db.table_view("events")
		for eid_n in range(ev_next_before, ev_next_after):
			var eid: String = "e%d" % eid_n
			var ev_v: Variant = ev_tbl.get(eid, null)
			if not (ev_v is Dictionary):
				continue
			var ev: Dictionary = ev_v as Dictionary
			var etype: String = str(ev.get("type", ""))
			var data_v: Variant = ev.get("data", null)
			var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
			var is_arc_ev: bool = etype.begins_with("arc_")
			var is_swe_ev: bool = str(data_d.get("scripted_event_id", "")) != ""
			var is_cl_ev: bool = bool(data_d.get("cast_life", false))

			if is_arc_ev:
				arc_events_checked += 1
				var rfam: String = str(data_d.get("family", ""))
				if etype == "arc_climax":
					arc_climax_total += 1
					arc_climax_by_family[rfam] = int(arc_climax_by_family.get(rfam, 0)) + 1
				if etype == "arc_resolved" or etype == "arc_climax":
					var r_arc_id: String = str(data_d.get("arc_id", ""))
					if r_arc_id == "" or not resolved_arc_ids.has(r_arc_id):
						if r_arc_id != "":
							resolved_arc_ids[r_arc_id] = true
						resolved_total += 1
						resolved_by_family[rfam] = int(resolved_by_family.get(rfam, 0)) + 1
						var ra: String = str(data_d.get("a", ""))
						var rb: String = str(data_d.get("b", ""))
						if ra != "" and rb != "":
							pair_last_closed_season[_pair_key(ra, rb)] = abs_s
						elif r_arc_id != "" and arcs_seen.has(r_arc_id):
							var meta_r: Dictionary = arcs_seen[r_arc_id] as Dictionary
							pair_last_closed_season[_pair_key(str(meta_r["lead_a"]), str(meta_r["lead_b"]))] = abs_s
				elif etype == "arc_fallback_resolved":
					fallback_total += 1
					var fbr: String = str(data_d.get("fallback_reason", "unknown"))
					fallback_by_reason[fbr] = int(fallback_by_reason.get(fbr, 0)) + 1
					var f_arc_id: String = str(data_d.get("arc_id", ""))
					if arcs_seen.has(f_arc_id):
						var meta_f: Dictionary = arcs_seen[f_arc_id] as Dictionary
						pair_last_closed_season[_pair_key(str(meta_f["lead_a"]), str(meta_f["lead_b"]))] = abs_s
				if etype == "arc_duel" or bool(data_d.get("has_duel", false)):
					arc_duels_total += 1
			if is_swe_ev:
				scripted_events_checked += 1
			if is_cl_ev:
				cast_life_events_checked += 1

			if is_arc_ev or is_swe_ev or is_cl_ev:
				var issues: Array = _check_ghost_text(ev, loc_en, loc_vi, token_re)
				if not issues.is_empty():
					ghost_text_violations += issues.size()
					for iss in issues:
						if ghost_text_samples.size() < 12:
							ghost_text_samples.append(iss)

			if etype == "trait_shift":
				trait_shifts_total += 1
			if _ProseComposer.has_composer_payload(ev):
				var p_meta: Dictionary = data_d.get("prose", {}) as Dictionary if data_d.get("prose") is Dictionary else {}
				var p_cid: String = str(p_meta.get("comp_id", ""))
				prose_by_comp_id[p_cid] = int(prose_by_comp_id.get(p_cid, 0)) + 1
				var en_h: String = _ProseComposer.compose_event(loc_en, ev, session.db)
				var vi_h: String = _ProseComposer.compose_event(loc_vi, ev, session.db)
				var masked_en_h: String = _ProseComposer.mask_event_headline(en_h, loc_en, ev, session.db)
				var masked_vi_h: String = _ProseComposer.mask_event_headline(vi_h, loc_vi, ev, session.db)
				prose_corpus_en.append(en_h)
				prose_corpus_vi.append(vi_h)
				prose_masked_en.append(masked_en_h)
				prose_masked_vi.append(masked_vi_h)
				if en_h == vi_h or en_h.is_empty() or vi_h.is_empty():
					prose_switch_failures += 1
				var en_hyg: String = _check_prose_line_hygiene(en_h, token_re, raw_id_re)
				var vi_hyg: String = _check_prose_line_hygiene(vi_h, token_re, raw_id_re)
				if en_hyg != "":
					prose_hygiene_violations += 1
					if prose_hygiene_samples.size() < 12:
						prose_hygiene_samples.append({"eid": eid, "comp_id": p_cid, "locale": "en", "reason": en_hyg, "text": en_h.left(140)})
				if vi_hyg != "":
					prose_hygiene_violations += 1
					if prose_hygiene_samples.size() < 12:
						prose_hygiene_samples.append({"eid": eid, "comp_id": p_cid, "locale": "vi", "reason": vi_hyg, "text": vi_h.left(140)})
				var en_gl: String = _check_prose_grammar_lint(en_h, "en", p_cid, ev, session.db, masked_en_h)
				var vi_gl: String = _check_prose_grammar_lint(vi_h, "vi", p_cid, ev, session.db, masked_vi_h)
				if en_gl != "":
					prose_grammar_lint_violations += 1
					if en_gl.begins_with("double_"):
						prose_double_location_violations += 1
					if prose_grammar_lint_samples.size() < 12:
						prose_grammar_lint_samples.append({"eid": eid, "comp_id": p_cid, "locale": "en", "reason": en_gl, "text": en_h.left(140)})
				if vi_gl != "":
					prose_grammar_lint_violations += 1
					if vi_gl.begins_with("vi_bare_particle"):
						prose_bare_particle_violations += 1
					elif vi_gl.begins_with("double_"):
						prose_double_location_violations += 1
					if prose_grammar_lint_samples.size() < 12:
						prose_grammar_lint_samples.append({"eid": eid, "comp_id": p_cid, "locale": "vi", "reason": vi_gl, "text": vi_h.left(140)})
				if session.year >= 1350 and p_cid != "milestone_intent":
					y1350_hl_seen += 1
					var hl_entry := {
						"eid": eid,
						"year": session.year,
						"season": session.season,
						"type": etype,
						"comp_id": p_cid,
						"en": en_h,
						"vi": vi_h,
					}
					if y1350_headline_samples.size() < hl_sample_cap:
						y1350_headline_samples.append(hl_entry)
					else:
						var pick_slot: int = hl_rng.randi_range(0, y1350_hl_seen - 1)
						if pick_slot < hl_sample_cap:
							y1350_headline_samples[pick_slot] = hl_entry

			# Read-only watched-cast life-beat tracking (AC-NA-17: arc outcomes, milestone outcomes
			# [excluding silent milestone_intent], major duels [lethal/upset], breakthroughs, marriages, sect office, ruins).
			var is_major_coloc_duel: bool = etype == "coloc_duel" and (bool(data_d.get("lethal", false)) or bool(data_d.get("upset", false)))
			var is_meaningful: bool = (
				(is_swe_ev or is_cl_ev or is_major_coloc_duel or _LIFE_BEAT_EVENT_TYPES.has(etype))
				and etype != "milestone_intent"
				and etype != "arc_seeded"
			)
			if is_meaningful:
				var ppl_v: Variant = ev.get("people", null)
				if ppl_v is Array:
					for raw_pid in ppl_v as Array:
						var pid_s: String = str(raw_pid)
						if tracked_cast_16.has(pid_s):
							cast16_beat_types[etype] = int(cast16_beat_types.get(etype, 0)) + 1
							var arr: Array = tracked_cast_turns[pid_s] as Array
							if arr.is_empty() or int(arr[arr.size() - 1]) != abs_s:
								arr.append(abs_s)
						if all_cast_turns.has(pid_s):
							var arr_all: Array = all_cast_turns[pid_s] as Array
							if arr_all.is_empty() or int(arr_all[arr_all.size() - 1]) != abs_s:
								arr_all.append(abs_s)

		# Inspect w_npc_arcs active array & invariants
		var arcs_rec: Dictionary = session.db.npc_arcs()
		var active_arr: Array = arcs_rec.get("active", []) as Array
		var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
		var cnt: int = active_arr.size()
		active_counts.append(cnt)
		if cnt < 60:
			below_60_seasons += 1
			cur_below_60_streak += 1
			max_below_60_streak = maxi(max_below_60_streak, cur_below_60_streak)
		else:
			cur_below_60_streak = 0
		if cnt > 80:
			invariant_violations += 1

		var seen_actors_s: Dictionary = {}
		var people_tbl: Dictionary = session.db.table_view("people")
		for raw_arc in active_arr:
			if not (raw_arc is Dictionary):
				invariant_violations += 1
				continue
			var arc: Dictionary = raw_arc as Dictionary
			var aid: String = str(arc.get("arc_id", ""))
			var fam: String = str(arc.get("family", ""))
			active_arc_seasons_by_family[fam] = int(active_arc_seasons_by_family.get(fam, 0)) + 1
			var roles: Dictionary = arc.get("roles", {}) as Dictionary
			var la: String = str(roles.get("lead_a", ""))
			var lb: String = str(roles.get("lead_b", ""))
			if seen_actors_s.has(la) or seen_actors_s.has(lb) or not claims.has(la) or not claims.has(lb):
				invariant_violations += 1
			seen_actors_s[la] = aid
			seen_actors_s[lb] = aid

			if not arcs_seen.has(aid):
				var ss_arc: int = int(arc.get("seeded_season", abs_s))
				seeded_by_family[fam] = int(seeded_by_family.get(fam, 0)) + 1
				distinct_lead_a[la] = true
				distinct_leads_any[la] = true
				distinct_leads_any[lb] = true
				var pk: String = _pair_key(la, lb)
				if pair_last_closed_season.has(pk):
					var delta_c: int = ss_arc - int(pair_last_closed_season[pk])
					if delta_c < 40:
						pair_repeat_lt40_from_close += 1
						if pair_repeat_samples.size() < 10:
							pair_repeat_samples.append({"arc_id": aid, "pair": pk, "delta_from_close": delta_c, "season": ss_arc})
				if pair_last_seeded_season.has(pk):
					var delta_s: int = ss_arc - int(pair_last_seeded_season[pk])
					if delta_s < 40:
						pair_repeat_lt40_from_seed += 1
				pair_last_seeded_season[pk] = ss_arc

				# Flush age for just these two leads to get exact inferred birth year
				session.db.sync_age(la)
				session.db.sync_age(lb)
				var pa: Dictionary = people_tbl.get(la, {}) as Dictionary if people_tbl.get(la, null) is Dictionary else {}
				var pb: Dictionary = people_tbl.get(lb, {}) as Dictionary if people_tbl.get(lb, null) is Dictionary else {}
				var born_a_exp: int = int(pa.get("born_year", -1))
				var born_b_exp: int = int(pb.get("born_year", -1))
				var born_a_inf: int = born_a_exp if born_a_exp >= 0 else (session.year - int(floorf(float(pa.get("age", 16.0)))))
				var born_b_inf: int = born_b_exp if born_b_exp >= 0 else (session.year - int(floorf(float(pb.get("age", 16.0)))))
				arcs_seen[aid] = {
					"family": fam,
					"lead_a": la,
					"lead_b": lb,
					"seeded_season": ss_arc,
					"seeded_year": session.year,
					"bootstrap": false,
					"born_a_explicit": born_a_exp,
					"born_b_explicit": born_b_exp,
					"born_a_inferred": born_a_inf,
					"born_b_inferred": born_b_inf,
				}
				if session.year >= 1350:
					late_arcs_seeded_total += 1
					if born_a_exp >= 1350:
						late_arcs_lead_a_explicit += 1
					if born_a_exp >= 1350 or born_b_exp >= 1350:
						late_arcs_any_explicit += 1
					if born_a_inf >= 1350:
						late_arcs_lead_a_inferred += 1
					if born_a_inf >= 1350 or born_b_inf >= 1350:
						late_arcs_any_inferred += 1
				if session.year >= 1370:
					late1370_arcs_seeded_total += 1
					if born_a_exp >= 1350:
						late1370_arcs_lead_a_explicit += 1
					if born_a_exp >= 1350 or born_b_exp >= 1350:
						late1370_arcs_any_explicit += 1
					if born_a_inf >= 1350:
						late1370_arcs_lead_a_inferred += 1
					if born_a_inf >= 1350 or born_b_inf >= 1350:
						late1370_arcs_any_inferred += 1

		# Track active Great Sect cap invariant every season (`<= 9`, AC-DA-05).
		var active_greats_s: int = 0
		for sv_s in session.db.table_view("sects").values():
			if sv_s is Dictionary and str((sv_s as Dictionary).get("status", "")) == "active" and str((sv_s as Dictionary).get("kind", "")) == "great":
				active_greats_s += 1
		max_active_great_sects = maxi(max_active_great_sects, active_greats_s)

		# Sample census bounds annually (every 4 seasons) and at exact milestone seasons
		if s_i % spy == 0:
			var c_yr: Dictionary = _collect_census(gd, session.db, session.year)
			living_min = mini(living_min, int(c_yr["living_cultivators"]))
			living_max = maxi(living_max, int(c_yr["living_cultivators"]))
			na_min = mini(na_min, int(c_yr["nguyen_anh"]))
			na_max = maxi(na_max, int(c_yr["nguyen_anh"]))
			var cur_ht: int = int(c_yr["hoa_than"])
			ht_min = mini(ht_min, cur_ht)
			ht_max = maxi(ht_max, cur_ht)
			ht_final = cur_ht
			ht_samples.append(cur_ht)

			if s_i == 120 or s_i == 240 or s_i == 400 or s_i == 600 or s_i == 700 or s_i == 800 or s_i == seasons:
				var y_key: String = "Y%d" % session.year
				census_samples[y_key] = c_yr
				var cast_alive: int = 0
				for cid in initial_cast_ids:
					var pv_c: Variant = people_tbl.get(cid, null)
					if pv_c is Dictionary and bool((pv_c as Dictionary).get("alive", false)):
						cast_alive += 1
				var fixed_alive: int = 0
				for fid in initial_fixed_ids:
					var pv_f: Variant = people_tbl.get(fid, null)
					if pv_f is Dictionary and bool((pv_f as Dictionary).get("alive", false)):
						fixed_alive += 1
				cast_survival[y_key] = {
					"alive": cast_alive,
					"total": initial_cast_ids.size(),
					"pct": snappedf(100.0 * float(cast_alive) / float(maxi(1, initial_cast_ids.size())), 0.1),
					"fixed_alive": fixed_alive,
					"fixed_total": initial_fixed_ids.size(),
					"fixed_pct": snappedf(100.0 * float(fixed_alive) / float(maxi(1, initial_fixed_ids.size())), 0.1),
				}

		# Save-size & load-time checkpoints
		if save_ckpts.has(s_i):
			var yr_offset: int = int(s_i / spy)
			var ck_key: String = "Y%d_s%d" % [yr_offset, s_i]
			var keep_dir: String = str(cfg["keep_save_dir"]) if int(cfg["keep_save_at"]) == s_i else ""
			save_samples[ck_key] = _measure_save_checkpoint(gd, tree, session, s_i, seed_v, keep_dir)

		if s_i % 40 == 0 or s_i == seasons:
			var avg_tick: float = float(_compute_float_stats(step_samples["TOTAL"])["mean"])
			var avg_s83: float = float(_compute_float_stats(s8_3_total_ms)["mean"])
			var avg_arc: float = float(_compute_float_stats(s8_3_arcs_ms)["mean"])
			print("[Gate2 seed=%d] s=%d/%d (Y%d) | tick_mean=%.1fms | S8.3=%.2fms (arcs=%.2fms) | active_arcs=%d | gap_max=%s | wall=%.1fs" % [
				seed_v, s_i, seasons, session.year, avg_tick, avg_s83, avg_arc, cnt,
				String.num_scientific(gap_max_abs), float(Time.get_ticks_usec() - t_wall0) / 1_000_000.0
			])

	# Compute final active arcs post-1349 share at end of run
	session.db.flush_all_ages()
	var end_active: Array = session.db.npc_arcs().get("active", []) as Array
	var end_people_tbl: Dictionary = session.db.table_view("people")
	var end_active_post1349_lead_a_exp: int = 0
	var end_active_post1349_any_exp: int = 0
	var end_active_post1349_lead_a_inf: int = 0
	var end_active_post1349_any_inf: int = 0
	for raw_a in end_active:
		if not (raw_a is Dictionary):
			continue
		var roles_e: Dictionary = (raw_a as Dictionary).get("roles", {}) as Dictionary
		var la_e: String = str(roles_e.get("lead_a", ""))
		var lb_e: String = str(roles_e.get("lead_b", ""))
		var pa_e: Dictionary = end_people_tbl.get(la_e, {}) as Dictionary if end_people_tbl.get(la_e, null) is Dictionary else {}
		var pb_e: Dictionary = end_people_tbl.get(lb_e, {}) as Dictionary if end_people_tbl.get(lb_e, null) is Dictionary else {}
		var ba_exp: int = int(pa_e.get("born_year", -1))
		var bb_exp: int = int(pb_e.get("born_year", -1))
		var ba_inf: int = ba_exp if ba_exp >= 0 else (session.year - int(floorf(float(pa_e.get("age", 16.0)))))
		var bb_inf: int = bb_exp if bb_exp >= 0 else (session.year - int(floorf(float(pb_e.get("age", 16.0)))))
		if ba_exp >= 1350:
			end_active_post1349_lead_a_exp += 1
		if ba_exp >= 1350 or bb_exp >= 1350:
			end_active_post1349_any_exp += 1
		if ba_inf >= 1350:
			end_active_post1349_lead_a_inf += 1
		if ba_inf >= 1350 or bb_inf >= 1350:
			end_active_post1349_any_inf += 1

	# Compute family shares (both steady-state active arc-seasons and seeded totals)
	var total_arc_seasons: int = 0
	var total_seeded_all: int = 0
	for f in _FAMILIES:
		total_arc_seasons += int(active_arc_seasons_by_family.get(f, 0))
		total_seeded_all += int(seeded_by_family.get(f, 0))
	var fam_active_share: Dictionary = {}
	var fam_seeded_share: Dictionary = {}
	var max_active_fam: String = ""
	var max_active_share: float = 0.0
	var max_seeded_fam: String = ""
	var max_seeded_share: float = 0.0
	for f in _FAMILIES:
		var as_pct: float = 100.0 * float(int(active_arc_seasons_by_family.get(f, 0))) / float(maxi(1, total_arc_seasons))
		var ss_pct: float = 100.0 * float(int(seeded_by_family.get(f, 0))) / float(maxi(1, total_seeded_all))
		fam_active_share[f] = snappedf(as_pct, 0.01)
		fam_seeded_share[f] = snappedf(ss_pct, 0.01)
		if as_pct > max_active_share:
			max_active_share = as_pct
			max_active_fam = f
		if ss_pct > max_seeded_share:
			max_seeded_share = ss_pct
			max_seeded_fam = f

	# Compute watched-cast turn intervals (years) — both tracked_cast_16 and all initial cast.
	var turn_intervals_yr: Array = []
	for cid in tracked_cast_turns:
		var arr: Array = tracked_cast_turns[cid] as Array
		for idx in range(1, arr.size()):
			var diff_s: int = int(arr[idx]) - int(arr[idx - 1])
			if diff_s > 0:
				turn_intervals_yr.append(float(diff_s) / float(spy))
	var turn_interval_stats: Dictionary = _compute_float_stats(turn_intervals_yr)

	var all_cast_intervals_yr: Array = []
	for cid_a in all_cast_turns:
		var arr_a: Array = all_cast_turns[cid_a] as Array
		for idx_a in range(1, arr_a.size()):
			var diff_sa: int = int(arr_a[idx_a]) - int(arr_a[idx_a - 1])
			if diff_sa > 0:
				all_cast_intervals_yr.append(float(diff_sa) / float(spy))
	var all_cast_interval_stats: Dictionary = _compute_float_stats(all_cast_intervals_yr)

	# Phase 1 Hard Gate metrics: arc timeout rate, >=100y cast memories, real 200y ProseComposer corpus (EN & VI), DaoLineages.
	var total_closed_arcs: int = resolved_total + fallback_total
	var timeout_count: int = int(fallback_by_reason.get("timeout", 0))
	var soft_pivot_count: int = int(fallback_by_reason.get("soft_pivot", 0))
	var arc_timeout_rate_pct: float = snappedf(100.0 * float(timeout_count) / float(maxi(1, total_closed_arcs)), 0.02)
	var cast_mem_report: Dictionary = _collect_cast_memories_and_bios(session.db, loc_en, loc_vi)
	var prose_en_stats: Dictionary = _measure_prose_corpus(prose_corpus_en, prose_masked_en)
	var prose_vi_stats: Dictionary = _measure_prose_corpus(prose_corpus_vi, prose_masked_vi)
	var w_led_end: Dictionary = session.db.peek_record("world", WorldLedgers.WORLD_ID)
	var dao_lineages_end: int = (w_led_end.get("dao_lineages", {}) as Dictionary).size() if w_led_end.get("dao_lineages") is Dictionary else 0
	var dyn_tech_end: int = int(w_led_end.get("dynamic_techniques_count", 0))
	var phase2_gates: Dictionary = _collect_phase2_telemetry(session.db, session.year, max_active_great_sects)

	# Compute final state hash (flush SoA cleanly first)
	session.db.to_dict(false)
	var sim_hash: String = WorldTicker.sim_projection_hash(session.db)
	var arcs_hash: String = str(RngUtils.stable_hash(JSON.stringify(session.db.npc_arcs(), "", true, true)))
	session._finish_ratings(false)

	var step_stats: Dictionary = {}
	for k in _TICK_STEPS:
		step_stats[k] = _compute_float_stats(step_samples[k])

	var ht_stats: Dictionary = _compute_int_stats(ht_samples)
	var y1400_ckpt: Dictionary = {}
	if save_samples.has("Y200_s800") and save_samples["Y200_s800"] is Dictionary:
		y1400_ckpt = save_samples["Y200_s800"] as Dictionary
	else:
		var last_ckpt_key: String = "Y%d_s%d" % [int(seasons / spy), seasons]
		if save_samples.has(last_ckpt_key) and save_samples[last_ckpt_key] is Dictionary:
			y1400_ckpt = save_samples[last_ckpt_key] as Dictionary
	var pool_min_snapped: float = snappedf(pool_min_cover, 0.001) if pool_min_cover < INF else 0.0
	var tick_tot_stats: Dictionary = step_stats["TOTAL"] as Dictionary
	var grand_sim_v2_gates := {
		"pool_min_seasons_cover": pool_min_snapped,
		"pool_below_2s_dips": pool_below_2s_count,
		"pass_pool_cover_ge_2s": pool_below_2s_count == 0 and (pool_min_cover >= 2.0 - 1e-6 or pool_min_cover == INF),
		"living_ht": {
			"min": int(ht_stats["min"]),
			"median": int(ht_stats["p50"]),
			"max": int(ht_stats["max"]),
			"final": ht_final,
			"samples": int(ht_stats["n"]),
		},
		"watched_cast_life_beat_interval_yr": {
			"n": int(turn_interval_stats["n"]),
			"p50": float(turn_interval_stats["p50"]),
			"p95": float(turn_interval_stats["p95"]),
			"p99": float(turn_interval_stats["p99"]),
		},
		"y1400_save": {
			"present": not y1400_ckpt.is_empty(),
			"gzip_mib": float(y1400_ckpt.get("gzip_mib", 0.0)),
			"utf8_mib": float(y1400_ckpt.get("utf8_mib", 0.0)),
			"load_ms": float(y1400_ckpt.get("load_ms", snappedf(float(y1400_ckpt.get("load_s", 0.0)) * 1000.0, 0.1))),
			"pass_gzip_le_12mib": not y1400_ckpt.is_empty() and float(y1400_ckpt.get("gzip_mib", 999.0)) <= 12.0,
			"pass_utf8_le_45mib": not y1400_ckpt.is_empty() and float(y1400_ckpt.get("utf8_mib", 999.0)) <= 45.0,
			"pass_load_le_2s": not y1400_ckpt.is_empty() and float(y1400_ckpt.get("load_s", 999.0)) <= 2.0,
		},
		"world_ticker_tick_ms": {
			"mean": float(tick_tot_stats["mean"]),
			"p99": float(tick_tot_stats["p99"]),
		},
		"arc_climax_total": arc_climax_total,
		"phase1_gates": {
			"watched_cast_16_p50_yr": float(turn_interval_stats["p50"]),
			"watched_cast_16_p95_yr": float(turn_interval_stats["p95"]),
			"watched_cast_16_beat_types": cast16_beat_types,
			"all_cast_p50_yr": float(all_cast_interval_stats["p50"]),
			"all_cast_p95_yr": float(all_cast_interval_stats["p95"]),
			"pass_watched_cast_pacing": (
				float(turn_interval_stats["p50"]) >= 3.0
				and float(turn_interval_stats["p50"]) <= 6.0
				and float(turn_interval_stats["p95"]) <= 14.0
			),
			"pass_all_cast_pacing": (
				float(all_cast_interval_stats["p50"]) >= 3.0
				and float(all_cast_interval_stats["p50"]) <= 6.0
				and float(all_cast_interval_stats["p95"]) <= 14.0
			),
			"arc_timeout_count": timeout_count,
			"arc_soft_pivot_count": soft_pivot_count,
			"arc_closed_total": total_closed_arcs,
			"arc_timeout_rate_pct": arc_timeout_rate_pct,
			"pass_arc_timeout_lt_10pct": arc_timeout_rate_pct < 10.0,
			"cast_100y_count": int(cast_mem_report["cast_100y_count"]),
			"cast_100y_memories_p50": float((cast_mem_report["memories_per_npc"] as Dictionary)["p50"]),
			"cast_100y_memories_mean": float((cast_mem_report["memories_per_npc"] as Dictionary)["mean"]),
			"cast_100y_distinct_kinds_p50": float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["p50"]),
			"cast_100y_distinct_kinds_mean": float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["mean"]),
			"pass_memories_ge_6": bool(cast_mem_report["pass_memories_p50_ge_6"]) and bool(cast_mem_report["pass_memories_mean_ge_6"]),
			"pass_distinct_kinds_ge_6": bool(cast_mem_report["pass_distinct_kinds_p50_ge_6"]) and bool(cast_mem_report["pass_distinct_kinds_mean_ge_6"]),
			"prose_total_events": prose_corpus_en.size(),
			"prose_by_comp_id": prose_by_comp_id,
			"prose_en_vi_switch_failures": prose_switch_failures,
			"prose_hygiene_violations": prose_hygiene_violations,
			"prose_hygiene_samples": prose_hygiene_samples,
			"prose_grammar_lint_violations": prose_grammar_lint_violations,
			"prose_bare_particle_violations": prose_bare_particle_violations,
			"prose_double_location_violations": prose_double_location_violations,
			"prose_grammar_lint_samples": prose_grammar_lint_samples,
			"prose_en": prose_en_stats,
			"prose_vi": prose_vi_stats,
			"pass_prose_en": (
				bool(prose_en_stats["pass_entropy_ge_0_85"])
				and bool(prose_en_stats["pass_top10_stem_le_0_08"])
				and bool(prose_en_stats["pass_exact_dup_le_0_015"])
				and prose_switch_failures == 0
				and prose_hygiene_violations == 0
				and prose_grammar_lint_violations == 0
			),
			"pass_prose_vi": (
				bool(prose_vi_stats["pass_entropy_ge_0_85"])
				and bool(prose_vi_stats["pass_top10_stem_le_0_08"])
				and bool(prose_vi_stats["pass_exact_dup_le_0_015"])
				and prose_switch_failures == 0
				and prose_hygiene_violations == 0
				and prose_grammar_lint_violations == 0
			),
			"milestones_started_total": milestones_started_total,
			"milestones_resolved_total": milestones_resolved_total,
			"trait_shifts_total": trait_shifts_total,
			"dao_lineages_end": dao_lineages_end,
			"dynamic_techniques_end": dyn_tech_end,
		},
		"phase2_gates": phase2_gates,
	}

	var wall_s: float = float(Time.get_ticks_usec() - t_wall0) / 1_000_000.0
	var result := {
		"probe": "phase4_gate2_soak",
		"mode": run_mode,
		"mortal_telemetry": {
			"mortal_seasons_played": mortal_seasons_played,
			"mortal_successions": mortal_successions,
			"mortal_post_death_observer_seasons": mortal_post_death_observer_seasons,
		},
		"seed": seed_v,
		"seasons": seasons,
		"start_year": 1200,
		"end_year": session.year,
		"ratings_on": ratings_on,
		"backend": _backend_kind(),
		"build_kind": _build_kind(),
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"worldgen_s": snappedf(worldgen_s, 0.01),
		"wall_s": snappedf(wall_s, 0.01),
		"sim_projection_hash": sim_hash,
		"w_npc_arcs_hash": arcs_hash,
		"grand_sim_v2_gates": grand_sim_v2_gates,
		"performance": {
			"world_ticker_total_ms": step_stats["TOTAL"],
			"observer_step_wall_ms": _compute_float_stats(obs_step_wall_ms),
			"s8_3_agency_ms": _compute_float_stats(s8_3_total_ms),
			"s8_3_eval_ms": _compute_float_stats(s8_3_eval_ms),
			"s8_3_travel_ms": _compute_float_stats(s8_3_travel_ms),
			"s8_3_coloc_ms": _compute_float_stats(s8_3_coloc_ms),
			"s8_3_arcs_ms": _compute_float_stats(s8_3_arcs_ms),
			"s8_3_milestones_ms": _compute_float_stats(s8_3_milestones_ms),
			"step_breakdown_ms": step_stats,
		},
		"arcs_concurrency": {
			"bootstrap_active": boot_active_count,
			"bootstrap_season_admitted": boot_season_admitted,
			"bootstrap_family_counts": boot_fam_counts,
			"active_stats": _compute_int_stats(active_counts),
			"below_60_seasons": below_60_seasons,
			"max_below_60_streak": max_below_60_streak,
			"invariant_violations": invariant_violations,
			"total_arcs_seen": arcs_seen.size(),
			"post_bootstrap_seeded": arcs_seen.size() - boot_active_count,
			"next_arc_seq_end": int(session.db.npc_arcs().get("next_arc_seq", 0)),
			"active_at_end": end_active.size(),
			"resolved_total": resolved_total,
			"resolved_by_family": resolved_by_family,
			"arc_climax_total": arc_climax_total,
			"arc_climax_by_family": arc_climax_by_family,
			"fallback_total": fallback_total,
			"fallback_by_reason": fallback_by_reason,
			"arc_duels_total": arc_duels_total,
			"agency_arrivals_total": agency_arrivals_total,
			"agency_encounters_total": agency_encounters_total,
			"agency_duels_total": agency_duels_total,
			"agency_deaths_total": agency_deaths_total,
		},
		"census": {
			"checkpoints": census_samples,
			"living_min": living_min,
			"living_max": living_max,
			"nguyen_anh_min": na_min,
			"nguyen_anh_max": na_max,
			"hoa_than_min": ht_min,
			"hoa_than_max": ht_max,
			"money_gap_max_abs": gap_max_abs,
			"money_gap_gt_1e5_seasons": gap_gt_1e5_seasons,
			"pool_min_seasons_cover": snappedf(pool_min_cover, 0.001) if pool_min_cover < INF else 0.0,
			"pool_below_2s_count": pool_below_2s_count,
			"ghost_text": {
				"arc_events_checked": arc_events_checked,
				"scripted_events_checked": scripted_events_checked,
				"cast_life_events_checked": cast_life_events_checked,
				"violations": ghost_text_violations,
				"samples": ghost_text_samples,
			},
		},
		"narrative_variety": {
			"distinct_lead_a": distinct_lead_a.size(),
			"distinct_leads_any": distinct_leads_any.size(),
			"seeded_by_family": seeded_by_family,
			"seeded_share_pct_by_family": fam_seeded_share,
			"max_seeded_family": max_seeded_fam,
			"max_seeded_share_pct": snappedf(max_seeded_share, 0.01),
			"active_arc_seasons_by_family": active_arc_seasons_by_family,
			"active_share_pct_by_family": fam_active_share,
			"max_active_family": max_active_fam,
			"max_active_share_pct": snappedf(max_active_share, 0.01),
			"pair_repeat_lt40_from_close": pair_repeat_lt40_from_close,
			"pair_repeat_lt40_from_seed": pair_repeat_lt40_from_seed,
			"pair_repeat_samples": pair_repeat_samples,
			"early_cast_survival": cast_survival,
			"watched_cast_turn_interval_yr": turn_interval_stats,
			"post_1349_Y1350_1400": {
				"arcs_seeded_total": late_arcs_seeded_total,
				"lead_a_explicit_count": late_arcs_lead_a_explicit,
				"lead_a_explicit_pct": snappedf(100.0 * float(late_arcs_lead_a_explicit) / float(maxi(1, late_arcs_seeded_total)), 0.1),
				"any_lead_explicit_count": late_arcs_any_explicit,
				"any_lead_explicit_pct": snappedf(100.0 * float(late_arcs_any_explicit) / float(maxi(1, late_arcs_seeded_total)), 0.1),
				"lead_a_inferred_count": late_arcs_lead_a_inferred,
				"lead_a_inferred_pct": snappedf(100.0 * float(late_arcs_lead_a_inferred) / float(maxi(1, late_arcs_seeded_total)), 0.1),
				"any_lead_inferred_count": late_arcs_any_inferred,
				"any_lead_inferred_pct": snappedf(100.0 * float(late_arcs_any_inferred) / float(maxi(1, late_arcs_seeded_total)), 0.1),
			},
			"post_1349_Y1370_1400": {
				"arcs_seeded_total": late1370_arcs_seeded_total,
				"lead_a_explicit_count": late1370_arcs_lead_a_explicit,
				"lead_a_explicit_pct": snappedf(100.0 * float(late1370_arcs_lead_a_explicit) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
				"any_lead_explicit_count": late1370_arcs_any_explicit,
				"any_lead_explicit_pct": snappedf(100.0 * float(late1370_arcs_any_explicit) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
				"lead_a_inferred_count": late1370_arcs_lead_a_inferred,
				"lead_a_inferred_pct": snappedf(100.0 * float(late1370_arcs_lead_a_inferred) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
				"any_lead_inferred_count": late1370_arcs_any_inferred,
				"any_lead_inferred_pct": snappedf(100.0 * float(late1370_arcs_any_inferred) / float(maxi(1, late1370_arcs_seeded_total)), 0.1),
			},
			"post_1349_active_at_end": {
				"active_total": end_active.size(),
				"lead_a_explicit": end_active_post1349_lead_a_exp,
				"any_lead_explicit": end_active_post1349_any_exp,
				"lead_a_inferred": end_active_post1349_lead_a_inf,
				"any_lead_inferred": end_active_post1349_any_inf,
			},
		},
		"save_checkpoints": save_samples,
		"phase1_samples": {
			"y1350_1400_headlines": y1350_headline_samples,
			"cast_biographies": cast_mem_report["sample_biographies"],
		},
	}

	print("[Gate2 Phase1] seed=%d | cast16 p50=%.2fy p95=%.2fy | all_cast p50=%.2fy p95=%.2fy | timeout=%.2f%% (%d/%d, soft_pivot=%d) | mem100y(n=%d) tot=%.1f/%.2f kinds=%.1f/%.2f | prose(n=%d, hyg=%d, lint=%d, sw=%d) EN(H=%.3f/%.3f top10=%.2f%% dup=%.2f%%) VI(H=%.3f/%.3f top10=%.2f%% dup=%.2f%%) | ms=%d/%d lin=%d" % [
		seed_v,
		float(turn_interval_stats["p50"]),
		float(turn_interval_stats["p95"]),
		float(all_cast_interval_stats["p50"]),
		float(all_cast_interval_stats["p95"]),
		arc_timeout_rate_pct,
		timeout_count,
		total_closed_arcs,
		soft_pivot_count,
		int(cast_mem_report["cast_100y_count"]),
		float((cast_mem_report["memories_per_npc"] as Dictionary)["p50"]),
		float((cast_mem_report["memories_per_npc"] as Dictionary)["mean"]),
		float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["p50"]),
		float((cast_mem_report["distinct_kinds_per_npc"] as Dictionary)["mean"]),
		prose_corpus_en.size(),
		prose_hygiene_violations,
		prose_grammar_lint_violations,
		prose_switch_failures,
		float(prose_en_stats["h_headline"]),
		float(prose_en_stats["h_stem"]),
		float(prose_en_stats["top10_stem_pct"]),
		float(prose_en_stats["exact_dup_pct"]),
		float(prose_vi_stats["h_headline"]),
		float(prose_vi_stats["h_stem"]),
		float(prose_vi_stats["top10_stem_pct"]),
		float(prose_vi_stats["exact_dup_pct"]),
		milestones_started_total,
		milestones_resolved_total,
		dao_lineages_end,
	])

	var p2_eras_str_parts: PackedStringArray = PackedStringArray()
	for raw_pe in Array(phase2_gates["dynamic_eras"]):
		var pe: Dictionary = raw_pe as Dictionary
		var pey: String = str(pe["end_year"]) if int(pe["end_year"]) >= 0 else "open"
		p2_eras_str_parts.append("%s(%d-%s)" % [str(pe["archetype_id"]), int(pe["start_year"]), pey])
	var p2_ruins_k: Dictionary = phase2_gates["permanent_ruins_by_kind"] as Dictionary
	var p2_ruins_s: Dictionary = phase2_gates["permanent_ruins_by_status"] as Dictionary
	var p2_top6_parts: PackedStringArray = PackedStringArray()
	for raw_t6 in Array(phase2_gates["great_powers_top6"]):
		var t6: Dictionary = raw_t6 as Dictionary
		p2_top6_parts.append("#%d:%s(%.0f)" % [int(t6["rank"]), str(t6["sect_id"]), float(t6["power_score"])])
	print("[Gate2 Phase2] seed=%d | eras=%d (distinct=%d, post1350=%d, lt30=%d, gt75=%d) [%s] | gp_shifts=%d (max_greats=%d, heg=%s ratio=%.3f) [%s] | ruins=%d (map=%d | sect_fall=%d mega=%d ht=%d | ruined=%d scarred=%d) | series=%d pts (%d B gz / %d B raw) | pass_all=%s" % [
		seed_v,
		int(phase2_gates["dynamic_eras_total"]),
		int(phase2_gates["dynamic_eras_distinct"]),
		int(phase2_gates["dynamic_eras_post_1350"]),
		int(phase2_gates["dynamic_eras_short_lt_30y"]),
		int(phase2_gates["dynamic_eras_over_75y"]),
		", ".join(p2_eras_str_parts),
		int(phase2_gates["great_power_shifts_total"]),
		int(phase2_gates["max_active_great_sects"]),
		str(phase2_gates["hegemon_id"]) if str(phase2_gates["hegemon_id"]) != "" else "none",
		float(phase2_gates["hegemony_ratio"]),
		", ".join(p2_top6_parts),
		int(phase2_gates["permanent_ruins_total"]),
		int(phase2_gates["permanent_ruins_map_active"]),
		int(p2_ruins_k.get("sect_fall", 0)),
		int(p2_ruins_k.get("mega_battle", 0)),
		int(p2_ruins_k.get("ht_fall", 0)),
		int(p2_ruins_s.get("ruined", 0)),
		int(p2_ruins_s.get("scarred_landmark", 0)),
		int(phase2_gates["annual_series_points"]),
		int(phase2_gates["annual_series_gz_bytes"]),
		int(phase2_gates["annual_series_raw_bytes"]),
		str(phase2_gates["pass_all_phase2_gates"]),
	])

	print("[Gate2 Grand-Sim v2] seed=%d | pool_min=%.3fs (dips=%d) | HT=%d/%d/%d/final=%d | cast_beat_yr p50=%.2f p95=%.2f p99=%.2f | arc_climax=%d | sav=%.2fMiB gz / %.2fMiB utf8 / %.0fms | tick=%.1fms (p99=%.1fms)" % [
		seed_v,
		pool_min_snapped,
		pool_below_2s_count,
		int(ht_stats["min"]),
		int(ht_stats["p50"]),
		int(ht_stats["max"]),
		ht_final,
		float(turn_interval_stats["p50"]),
		float(turn_interval_stats["p95"]),
		float(turn_interval_stats["p99"]),
		arc_climax_total,
		float(y1400_ckpt.get("gzip_mib", 0.0)),
		float(y1400_ckpt.get("utf8_mib", 0.0)),
		float(y1400_ckpt.get("load_ms", 0.0)),
		float(tick_tot_stats["mean"]),
		float(tick_tot_stats["p99"]),
	])

	var out_json: String = str(cfg["out_json"])
	if out_json != "":
		var parent: String = out_json.get_base_dir()
		if parent != "":
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(parent))
		var f := FileAccess.open(out_json, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(result, "  ", true, true))
			f.close()
			print("[Gate2] JSON telemetry written to %s" % out_json)
		else:
			printerr("ERROR: failed to write JSON to %s" % out_json)
			return 1
	else:
		print(JSON.stringify(result))
	return 0


# ==============================================================================
# Gate 5b — Release-Export Smoke (`AC-OG-25`, Release `ADR-0014`, Y1400 Load)
# ==============================================================================


static func _load_gd(data_dir: String, ratings_on: bool, obs_stride: int = -1, obs_budget: int = -1) -> GameData:
	var gd: GameData = GameData.load_from(data_dir)
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return null
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = ratings_on
	if obs_stride > 0 and gd.registry.has_file("observer_mode"):
		var obs_f: Dictionary = gd.file("observer_mode")
		var rat_d: Dictionary = obs_f.get("ratings", {}) as Dictionary
		rat_d["observer_rating_stride"] = obs_stride
		if obs_budget > 0:
			rat_d["observer_season_fight_budget"] = obs_budget
			if obs_budget > int(rat_d.get("budget_max", 20000)):
				rat_d["budget_max"] = obs_budget
			if obs_budget > int(rat_d.get("budget_safe_10x_max", 8000)):
				rat_d["budget_safe_10x_max"] = obs_budget
		obs_f["ratings"] = rat_d
	gd.setup(gd.registry)
	gd.freeze()
	return gd


static func _top_n_living_rated_ids(s: GameSession, n: int) -> Array[String]:
	var scored: Array = []
	var ratings_tbl: Dictionary = s.db.table_view(RatingService.TABLE)
	for p_v in s.db.living():
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		var pid: String = str(p.get("id", ""))
		if pid == "":
			continue
		var rrec_v: Variant = ratings_tbl.get(pid, null)
		var is_prov: bool = true
		var r_val: float = 0.0
		if rrec_v is Dictionary:
			var rrec: Dictionary = rrec_v as Dictionary
			if str(rrec.get("state", "")) == RatingService.GONE:
				continue
			is_prov = str(rrec.get("state", "")) == RatingService.PROVISIONAL
			r_val = float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
		else:
			r_val = s.ratings.ladder.provisional(int(p.get("realm_index", 0)), int(p.get("stage", 0)), s.gd)
		scored.append({"pid": pid, "prov": is_prov, "rating": r_val})
	scored.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: bool = bool(a["prov"])
			var pb: bool = bool(b["prov"])
			if pa != pb:
				return not pa
			var ra: float = float(a["rating"])
			var rb: float = float(b["rating"])
			if not is_equal_approx(ra, rb):
				return ra > rb
			return str(a["pid"]) < str(b["pid"])
	)
	var out: Array[String] = []
	for i in range(mini(n, scored.size())):
		out.append(str((scored[i] as Dictionary)["pid"]))
	return out


static func _profile_observer_run(
	gd: GameData,
	tree: DaoDoTree,
	pre_db: WorldDB,
	seed_v: int,
	warmup: int,
	seasons: int,
	bg_ratings: bool
) -> Dictionary:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var session := GameSession.new(gd, llm, tree)
	session.ratings_background = bg_ratings
	var t_init0: int = Time.get_ticks_usec()
	var init_res: Dictionary = session.new_game_with_world(seed_v, {}, pre_db, "observer")
	var init_s: float = float(Time.get_ticks_usec() - t_init0) / 1_000_000.0
	if not bool(init_res.get("ok", false)):
		return {"ok": false, "error": str(init_res)}

	for _w in warmup:
		var wres: Dictionary = session.observer_step("10x", {"preset": "quiet"}, {})
		if not bool(wres.get("ok", false)):
			session._finish_ratings(false)
			return {"ok": false, "error": "warmup_fail: " + str(wres)}

	var step_samples: Dictionary = {}
	for k in _TICK_STEPS:
		step_samples[k] = []
	var s8_3_eval_ms: Array = []
	var s8_3_travel_ms: Array = []
	var s8_3_coloc_ms: Array = []
	var s8_3_arcs_ms: Array = []
	var s8_3_total_ms: Array = []
	var obs_wall_ms: Array = []

	var t_bench0: int = Time.get_ticks_usec()
	for s_i in seasons:
		var prof: Dictionary = {}
		session.ticker.profile_us = prof
		var ts0: int = Time.get_ticks_usec()
		var res: Dictionary = session.observer_step("10x", {"preset": "quiet"}, {})
		var step_us: int = Time.get_ticks_usec() - ts0
		session.ticker.profile_us = null
		if not bool(res.get("ok", false)):
			session._finish_ratings(false)
			return {"ok": false, "error": "step_fail_%d: %s" % [s_i, str(res)]}
		obs_wall_ms.append(float(step_us) / 1000.0)
		for k in _TICK_STEPS:
			(step_samples[k] as Array).append(float(int(prof.get(k, 0))) / 1000.0)
		var td: Dictionary = session.ticker.last_s8_3_timing
		var ev_ms: float = float(td.get("eval_ms", float(int(prof.get("S8_3_eval_us", 0))) / 1000.0))
		var tr_ms: float = float(td.get("travel_ms", float(int(prof.get("S8_3_travel_us", 0))) / 1000.0))
		var co_ms: float = float(td.get("coloc_ms", float(int(prof.get("S8_3_coloc_us", 0))) / 1000.0))
		var ar_ms: float = float(td.get("arcs_ms", float(int(prof.get("S8_3_arcs_us", 0))) / 1000.0))
		var tot_s83: float = float(int(prof.get("S8_3_agency", 0))) / 1000.0
		if tot_s83 <= 0.0:
			tot_s83 = float(td.get("total_s8_3_ms", ev_ms + tr_ms + co_ms + ar_ms))
		s8_3_eval_ms.append(ev_ms)
		s8_3_travel_ms.append(tr_ms)
		s8_3_coloc_ms.append(co_ms)
		s8_3_arcs_ms.append(ar_ms)
		s8_3_total_ms.append(tot_s83)
	var bench_s: float = maxf(0.0001, float(Time.get_ticks_usec() - t_bench0) / 1_000_000.0)
	var seasons_per_s: float = float(seasons) / bench_s

	var top50: Array[String] = _top_n_living_rated_ids(session, 50) if session.ratings_on() else ([] as Array[String])
	var active_end: int = (session.db.npc_arcs().get("active", []) as Array).size()
	var end_year: int = session.year
	session._finish_ratings(false)

	var step_stats: Dictionary = {}
	for k in _TICK_STEPS:
		step_stats[k] = _compute_float_stats(step_samples[k])

	return {
		"ok": true,
		"ratings_on": session.ratings_on(),
		"ratings_background": bg_ratings,
		"warmup": warmup,
		"seasons": seasons,
		"end_year": end_year,
		"active_arcs_end": active_end,
		"init_s": snappedf(init_s, 0.001),
		"bench_wall_s": snappedf(bench_s, 0.001),
		"seasons_per_s": snappedf(seasons_per_s, 0.02),
		"observer_step_wall_ms": _compute_float_stats(obs_wall_ms),
		"world_ticker_total_ms": step_stats["TOTAL"],
		"s8_3_agency_ms": _compute_float_stats(s8_3_total_ms),
		"s8_3_eval_ms": _compute_float_stats(s8_3_eval_ms),
		"s8_3_travel_ms": _compute_float_stats(s8_3_travel_ms),
		"s8_3_coloc_ms": _compute_float_stats(s8_3_coloc_ms),
		"s8_3_arcs_ms": _compute_float_stats(s8_3_arcs_ms),
		"step_breakdown_ms": step_stats,
		"top50": top50,
	}


static func _run_release_smoke(args: PackedStringArray) -> int:
	var mode: String = _arg(args, "--smoke-mode", "all").to_lower()
	var raw_seed: String = _arg(args, "--seed", "11")
	var seed_v: int = int(raw_seed) if raw_seed.is_valid_int() else 11
	var raw_seasons: String = _arg(args, "--seasons", "40")
	var seasons: int = maxi(1, int(raw_seasons) if raw_seasons.is_valid_int() else 40)
	var raw_warmup: String = _arg(args, "--warmup", "4")
	var warmup: int = maxi(0, int(raw_warmup) if raw_warmup.is_valid_int() else 4)
	var data_dir: String = _arg(args, "--data-dir", GameData.DEFAULT_DIR)
	var save_dir: String = _arg(args, "--save-dir", "user://phase4_gate2_saves")
	var save_slot: String = _arg(args, "--save-slot", "gate2_s11_n800")
	var out_json: String = _arg(args, "--out-json", "")

	var out := {
		"probe": "phase4_gate5b_release_smoke",
		"mode": mode,
		"seed": seed_v,
		"seasons": seasons,
		"warmup": warmup,
		"build_kind": _build_kind(),
		"backend": _backend_kind(),
		"fight_core_native": ClassDB.class_exists(&"FightCore") or ClassDB.class_exists(&"FightCoreNative"),
		"godot_version": str(Engine.get_version_info().get("string", "")),
	}

	var gd_on: GameData = _load_gd(data_dir, true, 4, -1)
	if gd_on == null:
		return 1
	var tree: DaoDoTree = DaoDoTree.load_map(gd_on)

	print("[Gate5b] Start mode=%s seed=%d build=%s world_backend=%s fight_native=%s" % [
		mode, seed_v, str(out["build_kind"]), str(out["backend"]), str(out["fight_core_native"])
	])

	var base_snap: Dictionary = {}
	if mode == "all" or mode == "perf" or mode == "ac_og_25":
		var t_wg0: int = Time.get_ticks_usec()
		var rng_wg := RandomNumberGenerator.new()
		rng_wg.seed = seed_v
		var builder := WorldBuilder.new(gd_on, tree)
		var base_db: WorldDB = builder.generate(rng_wg, str(seed_v))
		var wg_s: float = float(Time.get_ticks_usec() - t_wg0) / 1_000_000.0
		base_snap = base_db.to_dict(false)
		out["worldgen_s"] = snappedf(wg_s, 0.01)
		print("[Gate5b] Generated base world seed=%d in %.2fs (living=%d)" % [seed_v, wg_s, base_db.living().size()])

	if mode == "all" or mode == "perf":
		# 1. Observer 10x Ratings-ON (warmup=4, 40s, stride=4, budget=6000, multi-worker ratings_background=true)
		var db_on: WorldDB = WorldDB.from_dict(base_snap, true, false)
		var res_on: Dictionary = _profile_observer_run(gd_on, tree, db_on, seed_v, warmup, seasons, true)
		if not bool(res_on.get("ok", false)):
			printerr("[Gate5b] ERROR perf ratings=on: " + str(res_on))
			return 1
		var res_on_clean: Dictionary = res_on.duplicate(true)
		res_on_clean.erase("top50")
		out["perf_observer_ratings_on"] = res_on_clean
		print("[Gate5b] Observer ratings=on (%ds, warmup=%d, bg=true): %.2f seasons/s | S8.3=%.2fms | tick=%.1fms (p99=%.1fms)" % [
			seasons, warmup, float(res_on["seasons_per_s"]),
			float((res_on["s8_3_agency_ms"] as Dictionary)["mean"]),
			float((res_on["world_ticker_total_ms"] as Dictionary)["mean"]),
			float((res_on["world_ticker_total_ms"] as Dictionary)["p99"]),
		])

		# 2. Observer 10x Ratings-OFF (warmup=4, 40s)
		var gd_off: GameData = _load_gd(data_dir, false)
		if gd_off == null:
			return 1
		var db_off: WorldDB = WorldDB.from_dict(base_snap, true, false)
		var res_off: Dictionary = _profile_observer_run(gd_off, tree, db_off, seed_v, warmup, seasons, false)
		if not bool(res_off.get("ok", false)):
			printerr("[Gate5b] ERROR perf ratings=off: " + str(res_off))
			return 1
		var res_off_clean: Dictionary = res_off.duplicate(true)
		res_off_clean.erase("top50")
		out["perf_observer_ratings_off"] = res_off_clean
		print("[Gate5b] Observer ratings=off (%ds, warmup=%d): %.2f seasons/s | S8.3=%.2fms | tick=%.1fms (p99=%.1fms)" % [
			seasons, warmup, float(res_off["seasons_per_s"]),
			float((res_off["s8_3_agency_ms"] as Dictionary)["mean"]),
			float((res_off["world_ticker_total_ms"] as Dictionary)["mean"]),
			float((res_off["world_ticker_total_ms"] as Dictionary)["p99"]),
		])

	if mode == "all" or mode == "ac_og_25":
		# 3. AC-OG-25 Ranking-Quality Benchmark (40s from Y1200, warmup=0, Seed 11 full world):
		#    Observer default (stride=4, budget=6000) vs Reference (stride=1, budget=60000) + Rising Contender (<=2 strides)
		var db_obs: WorldDB = WorldDB.from_dict(base_snap, true, false)
		var res_obs: Dictionary = _profile_observer_run(gd_on, tree, db_obs, seed_v, 0, seasons, true)
		if not bool(res_obs.get("ok", false)):
			printerr("[Gate5b] ERROR ac_og_25 obs: " + str(res_obs))
			return 1
		var top50_obs: Array = res_obs.get("top50", []) as Array

		var gd_ref: GameData = _load_gd(data_dir, true, 1, 60000)
		if gd_ref == null:
			return 1
		var db_ref: WorldDB = WorldDB.from_dict(base_snap, true, false)
		var res_ref: Dictionary = _profile_observer_run(gd_ref, tree, db_ref, seed_v, 0, seasons, true)
		if not bool(res_ref.get("ok", false)):
			printerr("[Gate5b] ERROR ac_og_25 ref: " + str(res_ref))
			return 1
		var top50_ref: Array = res_ref.get("top50", []) as Array

		var ref_set: Dictionary = {}
		for pid in top50_ref:
			ref_set[str(pid)] = true
		var overlap: int = 0
		for pid in top50_obs:
			if ref_set.has(str(pid)):
				overlap += 1

		# Rising contender test on 3rd independent clone (stride=4, budget=6000, bg=true)
		var db_c: WorldDB = WorldDB.from_dict(base_snap, true, false)
		var llm_c := LlmService.new(gd_on)
		llm_c.enabled = false
		var s_c := GameSession.new(gd_on, llm_c, tree)
		s_c.ratings_background = true
		var init_c: Dictionary = s_c.new_game_with_world(seed_v, {}, db_c, "observer")
		if not bool(init_c.get("ok", false)):
			printerr("[Gate5b] ERROR ac_og_25 contender init: " + str(init_c))
			return 1
		var top50_pre: Array[String] = _top_n_living_rated_ids(s_c, 50)
		var pre_set: Dictionary = {}
		for pid in top50_pre:
			pre_set[pid] = true
		var contender_pid: String = ""
		for p_v in s_c.db.living():
			if p_v is Dictionary:
				var pd: Dictionary = p_v as Dictionary
				var pid_c: String = str(pd.get("id", ""))
				if pid_c != "" and not pre_set.has(pid_c) and not bool(pd.get("is_beast", false)) and int(pd.get("realm_index", 0)) <= 1:
					contender_pid = pid_c
					break
		var cur_r: int = int(s_c.db.peek_record("people", contender_pid).get("realm_index", 0))
		var max_r: int = gd_on.realms().size() - 1
		for next_r in range(cur_r + 1, max_r + 1):
			var crec: Dictionary = s_c.db.get_record("people", contender_pid)
			crec["realm_index"] = next_r
			crec["stage"] = 0
			var band: Array = Ladder.band(gd_on, next_r)
			crec["level"] = int(band[0]) if not band.is_empty() else next_r * 10 + 1
			crec["age"] = 45.0
			s_c.db.put("people", crec)
			s_c.builds.on_breakthrough(contender_pid, str(s_c.seed_value), s_c.season_index())
		var final_crec: Dictionary = s_c.db.get_record("people", contender_pid)
		var top_band: Array = Ladder.band(gd_on, max_r)
		final_crec["level"] = int(top_band[1]) if top_band.size() >= 2 else int(final_crec.get("level", 50))
		final_crec["stage"] = Ladder.stage_of_level(gd_on, int(final_crec["level"]))
		final_crec["age"] = 45.0
		s_c.db.put("people", final_crec)

		var entered_season: int = -1
		var entered_strides: int = -1
		for step_s in range(1, 9):
			var st_r: Dictionary = s_c.observer_step("10x", {"preset": "quiet"}, {})
			if not bool(st_r.get("ok", false)):
				s_c._finish_ratings(false)
				return 1
			var top_now: Array[String] = _top_n_living_rated_ids(s_c, 50)
			var rrec_c: Dictionary = s_c.db.peek_record(RatingService.TABLE, contender_pid)
			if top_now.has(contender_pid) and str(rrec_c.get("state", "")) == RatingService.RATED:
				entered_season = step_s
				entered_strides = int(ceilf(float(step_s) / 4.0))
				break
		s_c._finish_ratings(false)

		out["ac_og_25"] = {
			"observer_40s_wall_s": res_obs["bench_wall_s"],
			"observer_seasons_per_s": res_obs["seasons_per_s"],
			"pass_throughput_ge_4_5": float(res_obs["seasons_per_s"]) >= 4.5,
			"reference_40s_wall_s": res_ref["bench_wall_s"],
			"reference_seasons_per_s": res_ref["seasons_per_s"],
			"top50_overlap": overlap,
			"top50_size": 50,
			"pass_overlap_ge_42": overlap >= 42,
			"contender_pid": contender_pid,
			"contender_entered_season": entered_season,
			"contender_entered_strides": entered_strides,
			"pass_contender_le_2_strides": entered_season > 0 and entered_strides <= 2,
		}
		print("[Gate5b] AC-OG-25: throughput=%.2f s/s (wall=%.2fs) | overlap=%d/50 | contender=%s entered s=%d (%d/2 strides)" % [
			float(res_obs["seasons_per_s"]), float(res_obs["bench_wall_s"]),
			overlap, contender_pid, entered_season, entered_strides
		])

	if mode == "all" or mode == "load":
		# 4. Release-Build Y1400 (200y) Save Load Time (3 trials: cold + 2 warm)
		var store := SaveStore.new(save_dir)
		var trials: Array = []
		var load_meta: Dictionary = {}
		for t_i in range(3):
			var llm_l := LlmService.new(gd_on)
			llm_l.enabled = false
			var loader := GameSession.new(gd_on, llm_l, tree)
			loader.ratings_background = false
			var tl0: int = Time.get_ticks_usec()
			var lres: Dictionary = loader.load_from_store(store, save_slot)
			var ls: float = float(Time.get_ticks_usec() - tl0) / 1_000_000.0
			var lok: bool = bool(lres.get("ok", false))
			if t_i == 0 and lok and loader.db != null:
				load_meta = {
					"year": loader.year,
					"season": loader.season,
					"mode": loader.mode,
					"living_cultivators": _collect_census(gd_on, loader.db, loader.year)["living_cultivators"],
					"events_count": loader.db.count("events"),
					"people_total": loader.db.count("people"),
					"items_count": loader.db.count("items"),
					"active_arcs": (loader.db.npc_arcs().get("active", []) as Array).size(),
				}
			loader._finish_ratings(false)
			trials.append({"trial": t_i + 1, "ok": lok, "load_s": snappedf(ls, 0.001), "error": "" if lok else str(lres)})
			print("[Gate5b] Load Y1400 trial %d: ok=%s load_s=%.3fs" % [t_i + 1, str(lok), ls])
		var load_vals: Array = []
		for tr in trials:
			if bool((tr as Dictionary)["ok"]):
				load_vals.append(float((tr as Dictionary)["load_s"]))
		out["release_y1400_load"] = {
			"save_dir": save_dir,
			"save_slot": save_slot,
			"trials": trials,
			"stats_s": _compute_float_stats(load_vals),
			"meta": load_meta,
		}

	if out_json != "":
		var parent: String = out_json.get_base_dir()
		if parent != "":
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(parent))
		var f := FileAccess.open(out_json, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(out, "  ", true, true))
			f.close()
			print("[Gate5b] JSON written to %s" % out_json)
		else:
			printerr("ERROR: failed to write Gate5b JSON to %s" % out_json)
			return 1
	else:
		print(JSON.stringify(out))
	return 0
