class_name WorldLedgers
extends RefCounted
## Pure headless service owning all `world:w_world_ledgers` mutations and honest Y1200 seeding
## (ADR-0017 Decision 6, ADR-0014 dependency inversion — zero `WorldDB.set_owner()` coupling).
##
## Persists inside `SAVE_VERSION = 3`'s existing `"world"` table under record id `w_world_ledgers`:
## `{id, eras, wars, dynasties, artifacts, next_seq, seeded_history_ids}`.
## `SectPolitics` `world:w_wars` remains the sole operational active war state; `w_world_ledgers.wars`
## is the append-only historical archive.

## WorldDB `"world"` table record id for the unified historical ledgers.
const WORLD_ID := "w_world_ledgers"
## Formula E cap: maximum provenance entries retained per legendary artifact (`[origin] + last(31)`).
const MAX_PROVENANCE_PER_ITEM := 32
## Allowed artifact provenance action kinds.
const VALID_ARTIFACT_ACTIONS := ["forged", "claimed", "inherited", "looted", "lost", "transferred"]
## WorldDB `"world"` record id for operational active sect wars (`SectPolitics`).
const WARS_WORLD_ID := "w_wars"
## WorldDB `"world"` record id for shipped living era chronicle state (`WorldTicker`).
const LIVING_ERAS_WORLD_ID := "w_living_eras"
## DataRegistry stem for authored pre-1200 world history.
const HISTORY_FILE := "world_history"
## DataRegistry stem for Observer Mode configuration (`era_boundaries`).
const OBSERVER_CONFIG_FILE := "observer_mode"
## DataRegistry stem for NPC Agency configuration (`max_provenance_per_item`).
const AGENCY_CONFIG_FILE := "npc_agency"

## Fallback pre-1200 era boundaries when neither `observer_mode.json` nor `world_history.json` supplies them.
const DEFAULT_ERA_BOUNDARIES: Array = [
	{
		"id": "wild_age",
		"from": 0,
		"to": 119,
		"name": "The Wild Age",
		"name_hv": "Hoang Kỷ",
		"name_han": "荒紀",
		"gist": "Hermits and beasts. Cửu Thiều Cung (70) is the only sect.",
	},
	{
		"id": "first_gates",
		"from": 120,
		"to": 339,
		"name": "The Age of First Gates",
		"name_hv": "Khai Môn Kỷ",
		"name_han": "開門紀",
		"gist": "Thiên Xu and the first great sects open their gates; ends with the War of the Nine Shao.",
	},
	{
		"id": "seven_seats",
		"from": 340,
		"to": 509,
		"name": "The Age of Seven Seats",
		"name_hv": "Thất Tọa Kỷ",
		"name_han": "七座紀",
		"gist": "The other great sects are founded; ends with the War of the Pivot.",
	},
	{
		"id": "north_star_compact",
		"from": 510,
		"to": 789,
		"name": "The Age of the North Star Compact",
		"name_hv": "Bắc Thần Kỷ",
		"name_han": "北辰紀",
		"gist": "Thiên Xu enforces the North Star Compact over continental land transfers.",
	},
	{
		"id": "broken_halberds",
		"from": 790,
		"to": 805,
		"name": "The War of Broken Halberds",
		"name_hv": "Chiết Kích Chi Chiến",
		"name_han": "折戟之戰",
		"gist": "Lạc Hà and Thính Vũ break the Compact; the 805 truce renews it.",
	},
	{
		"id": "vein_wars",
		"from": 806,
		"to": 1200,
		"name": "The Age of Vein Wars",
		"name_hv": "Tranh Mạch Kỷ",
		"name_han": "爭脈紀",
		"gist": "Neighbours fight short wars over wild veins near their borders under Thiên Xu arbitration.",
	},
]


static func _infer_current_year(db: WorldDB) -> int:
	if db == null:
		return 1200
	var world_v: Dictionary = db.table_view("world")
	var clock_v: Variant = world_v.get("w_clock", null)
	if clock_v is Dictionary and int((clock_v as Dictionary).get("season", 0)) > 0:
		@warning_ignore("integer_division")
		return int(int((clock_v as Dictionary).get("season", 0)) / 4)
	var meta_v: Variant = world_v.get("w_meta", null)
	if meta_v is Dictionary and int((meta_v as Dictionary).get("year", 0)) > 0:
		return int((meta_v as Dictionary).get("year", 1200))
	var ties_v: Variant = world_v.get("w_ties", null)
	if ties_v is Dictionary and int((ties_v as Dictionary).get("now", 0)) > 0:
		@warning_ignore("integer_division")
		return int(int((ties_v as Dictionary).get("now", 0)) / 4)
	return 1200


## Returns or initializes `world:w_world_ledgers`. On legacy v3 loads where `wars` is empty and
## operational `world:w_wars` already holds active wars, seeds those active wars into the archive once.
static func ensure(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var rec_v: Variant = db.table_view("world").get(WORLD_ID, null)
	if rec_v is Dictionary:
		var fast_rec: Dictionary = rec_v as Dictionary
		if (
			fast_rec.has("dao_lineages")
			and fast_rec.has("annual_series")
			and fast_rec.has("great_powers")
			and fast_rec.has("ruins")
			and fast_rec.has("seeded_history_ids")
		):
			return fast_rec
	var rec: Dictionary = db.get_record("world", WORLD_ID)
	var dirty: bool = false
	var inferred_year: int = _infer_current_year(db)
	if rec.is_empty():
		rec = {
			"id": WORLD_ID,
			"eras": [],
			"wars": [],
			"dynasties": {},
			"artifacts": {},
			"dao_lineages": {},
			"dynamic_techniques_count": 0,
			"active_era_id": "great_compact",
			"active_era_start_year": inferred_year,
			"dynamic_eras": [],
			"great_powers": _default_great_powers(),
			"ruins": [],
			"annual_accum": _default_annual_accum(inferred_year),
			"annual_series": _default_annual_series(),
			"next_seq": 1,
			"seeded_history_ids": {},
		}
		dirty = true
	else:
		if str(rec.get("id", "")) != WORLD_ID:
			rec["id"] = WORLD_ID
			dirty = true
		if not (rec.get("eras") is Array):
			rec["eras"] = []
			dirty = true
		if not (rec.get("wars") is Array):
			rec["wars"] = []
			dirty = true
		if not (rec.get("dynasties") is Dictionary):
			rec["dynasties"] = {}
			dirty = true
		if not (rec.get("artifacts") is Dictionary):
			rec["artifacts"] = {}
			dirty = true
		if not (rec.get("dao_lineages") is Dictionary):
			rec["dao_lineages"] = {}
			dirty = true
		if not rec.has("dynamic_techniques_count") or int(rec.get("dynamic_techniques_count", 0)) < 0:
			rec["dynamic_techniques_count"] = maxi(0, int(rec.get("dynamic_techniques_count", 0)))
			dirty = true
		if not (rec.get("active_era_id") is String) or str(rec.get("active_era_id", "")).strip_edges() == "":
			rec["active_era_id"] = "great_compact"
			dirty = true
		if not rec.has("active_era_start_year"):
			rec["active_era_start_year"] = inferred_year
			dirty = true
		if not (rec.get("dynamic_eras") is Array):
			rec["dynamic_eras"] = []
			dirty = true
		if _ensure_great_powers_defaults(rec):
			dirty = true
		if not (rec.get("ruins") is Array):
			rec["ruins"] = []
			dirty = true
		if _ensure_annual_accum_defaults(rec):
			dirty = true
		if _ensure_annual_series_defaults(rec):
			dirty = true
		if int(rec.get("next_seq", 0)) < 1:
			rec["next_seq"] = _recompute_next_seq(rec)
			dirty = true
		if not (rec.get("seeded_history_ids") is Dictionary):
			rec["seeded_history_ids"] = {}
			dirty = true

	var wars_arr: Array = rec["wars"] as Array
	if wars_arr.is_empty() and db.has_record("world", WARS_WORLD_ID):
		var w_rec: Dictionary = db.peek_record("world", WARS_WORLD_ID)
		var seeded_ids: Dictionary = rec["seeded_history_ids"] as Dictionary
		for raw_w in Array(w_rec.get("wars", [])):
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var wid: String = str(w.get("id", "")).strip_edges()
			if wid == "":
				continue
			var src_id: String = "w_wars:" + wid
			if seeded_ids.has(src_id):
				continue
			var aid: String = str(w.get("a", "")).strip_edges()
			var did: String = str(w.get("d", "")).strip_edges()
			var began: Array = Array(w.get("began", []))
			var sy: int = int(began[0]) if began.size() >= 1 else 0
			var ss: int = int(began[1]) if began.size() >= 2 else 0
			var seq: int = _alloc_seq(rec)
			var aname: String = _sect_name(db, aid)
			var dname: String = _sect_name(db, did)
			var ord_n: int = maxi(1, int(w.get("war_ordinal", 1)))
			var ord_name: String = str(w.get("ordinal_name", "")).strip_edges()
			if ord_name == "":
				ord_name = _default_war_name(aname, dname, ord_n)
			var archived: Dictionary = {}
			if aid != "":
				archived[aid] = aname
			if did != "":
				archived[did] = dname
			wars_arr.append({
				"seq": seq,
				"war_id": wid,
				"source_id": src_id,
				"ordinal_name": ord_name,
				"name_hv": str(w.get("name_hv", "")),
				"attacker_id": aid,
				"defender_id": did,
				"attacker_name": aname,
				"defender_name": dname,
				"sides": [[aid] if aid != "" else [], [did] if did != "" else []],
				"start_year": sy,
				"start_season": ss,
				"end_year": -1,
				"end_season": -1,
				"status": "active",
				"outcome": "",
				"treaty_kind": "",
				"casualties": 0,
				"commanders": [],
				"transferred_places": [],
				"key_battles": [],
				"cause_ref": str(w.get("cause_ref", "")),
				"archived_names": archived,
			})
			seeded_ids[src_id] = true
			dirty = true

	if dirty:
		db.put("world", rec)
	return rec


## Honest Y1200 seeding from `assets/data/world_history.json` + data-driven `era_boundaries`
## (from `observer_mode.json` if present, else `world_history.json` `territory.eras`, else safe defaults).
## Fully idempotent by `source_id` so repeated calls never duplicate Y1200 entries.
static func seed_from_history(db: WorldDB, gd: GameData) -> Dictionary:
	var summary := {
		"eras_added": 0,
		"wars_added": 0,
		"dynasties_added": 0,
		"artifact_events_added": 0,
		"total_eras": 0,
		"total_wars": 0,
		"total_dynasties": 0,
		"total_artifacts": 0,
	}
	if db == null:
		return summary
	var rec: Dictionary = ensure(db)
	var hist: Dictionary = (
		gd.file(HISTORY_FILE)
		if (gd != null and gd.registry != null and gd.registry.has_file(HISTORY_FILE))
		else {}
	)
	var start_year: int = int(hist.get("start_year", 1200))
	var max_prov: int = _configured_max_provenance(gd)

	# Build runtime entity crosswalks from live WorldDB.
	var cw: Dictionary = _build_crosswalk(db)
	var sect_by_key: Dictionary = cw["sect_by_key"]
	var person_by_key: Dictionary = cw["person_by_key"]
	var place_by_cid: Dictionary = cw["place_by_cid"]
	var place_by_slot: Dictionary = cw["place_by_slot"]
	var place_by_name: Dictionary = cw["place_by_name"]
	var item_by_named: Dictionary = cw["item_by_named"]
	var item_by_name: Dictionary = cw["item_by_name"]
	var event_by_hist_id: Dictionary = cw["event_by_hist_id"]

	# 1. Seed data-driven pre-1200 Era Boundaries.
	var boundaries: Array = _resolve_era_boundaries(gd, hist)
	var seeded_ids: Dictionary = rec["seeded_history_ids"] as Dictionary
	for i in boundaries.size():
		var raw_b: Variant = boundaries[i]
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var sy: int = int(b.get("start_year", b.get("from", 0)))
		var ey: int = int(b.get("end_year", b.get("to", sy)))
		var bkey: String = str(b.get("id", b.get("key", "%d_%d_%d" % [i, sy, ey]))).strip_edges()
		var src_id: String = "era_boundary:" + bkey
		if seeded_ids.has(src_id):
			continue
		var bname: String = str(b.get("name", b.get("title", bkey)))
		var bname_hv: String = str(b.get("name_hv", bname))
		var gist: String = str(b.get("gist", b.get("text", "")))
		record_era(db, {
			"source_id": src_id,
			"era_id": bkey,
			"kind": "boundary",
			"year": sy,
			"season": 0,
			"start_year": sy,
			"end_year": ey,
			"name": bname,
			"name_hv": bname_hv,
			"name_han": str(b.get("name_han", "")),
			"title": bname_hv if bname_hv != "" else bname,
			"text": gist,
			"text_vi": str(b.get("text_vi", gist)),
			"text_en": str(b.get("text_en", gist)),
			"tier": "boundary",
		})
		summary["eras_added"] = int(summary["eras_added"]) + 1

	# 2. Seed historical events (Years 0..1200) compactly once by source_id without duplicating Y1200 events.
	var headship_year_by_sect_person: Dictionary = {}
	var item_events_by_key: Dictionary = {}
	for raw_ev in Array(hist.get("events", [])):
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var hid: String = str(ev.get("id", "")).strip_edges()
		if hid == "":
			continue
		var ev_year: int = int(ev.get("year", 0))
		var ev_kind: String = str(ev.get("kind", "history")).strip_edges()
		var raw_people: Array = Array(ev.get("people", []))
		var raw_sects: Array = Array(ev.get("sects", []))
		if ev_kind == "headship":
			for sk_v in raw_sects:
				for pk_v in raw_people:
					var hp_key: String = "%s|%s" % [str(sk_v), str(pk_v)]
					headship_year_by_sect_person[hp_key] = ev_year
		var ev_item_key: String = str(ev.get("item", "")).strip_edges()
		if ev_item_key != "":
			if not item_events_by_key.has(ev_item_key):
				item_events_by_key[ev_item_key] = []
			(item_events_by_key[ev_item_key] as Array).append(ev)

		var src_id: String = "hist_event:" + hid
		if seeded_ids.has(src_id):
			continue
		var ppl_ids: Array = []
		for pk_v in raw_people:
			var pk: String = str(pk_v).strip_edges()
			if pk != "":
				ppl_ids.append(str(person_by_key.get(pk, pk)))
		var sect_ids: Array = []
		for sk_v in raw_sects:
			var sk: String = str(sk_v).strip_edges()
			if sk != "":
				sect_ids.append(str(sect_by_key.get(sk, sk)))
		var place_ids: Array = []
		if ev.has("place") and ev.get("place") != null:
			var pcid: int = int(ev.get("place", -1))
			var pl_rt: String = str(place_by_cid.get(pcid, ""))
			if pl_rt != "":
				place_ids.append(pl_rt)
		var linked_eid: String = str(event_by_hist_id.get(hid, ""))
		# Compact storage: text_vi/text_en stay in world_history.json & db.events to preserve <= 25 MiB save cap.
		record_era(db, {
			"source_id": src_id,
			"era_id": hid,
			"kind": ev_kind,
			"year": ev_year,
			"season": 0,
			"start_year": ev_year,
			"end_year": ev_year,
			"people": ppl_ids,
			"sects": sect_ids,
			"places": place_ids,
			"event_id": linked_eid,
			"tier": str(ev.get("tier", "annal")),
			"secret": bool(ev.get("secret", false)),
			"compact": true,
		})
		summary["eras_added"] = int(summary["eras_added"]) + 1

	# 3. Seed historical Wars & Treaties from `territory.wars` + `territory.land_changes`.
	var terr: Dictionary = hist.get("territory", {}) if hist.get("territory") is Dictionary else {}
	var land_by_war: Dictionary = {}
	for raw_lc in Array(terr.get("land_changes", [])):
		if not (raw_lc is Dictionary):
			continue
		var lc: Dictionary = raw_lc as Dictionary
		var wk: String = str(lc.get("war", "")).strip_edges()
		if wk == "":
			continue
		if not land_by_war.has(wk):
			land_by_war[wk] = []
		(land_by_war[wk] as Array).append({
			"year": int(lc.get("year", 0)),
			"region_cid": int(lc.get("land", -1)) if lc.get("land") != null else -1,
			"from_sect": str(sect_by_key.get(str(lc.get("from", "")), str(lc.get("from", "")))) if lc.get("from") != null else "",
			"to_sect": str(sect_by_key.get(str(lc.get("to", "")), str(lc.get("to", "")))) if lc.get("to") != null else "",
			"how": str(lc.get("how", "war")),
		})
	for raw_w in Array(terr.get("wars", [])):
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var wkey: String = str(w.get("key", "")).strip_edges()
		if wkey == "":
			continue
		var src_id: String = "hist_war:" + wkey
		if seeded_ids.has(src_id):
			continue
		var yrs: Array = Array(w.get("years", []))
		var sy: int = int(yrs[0]) if yrs.size() >= 1 else 0
		var ey: int = int(yrs[1]) if yrs.size() >= 2 else sy
		var raw_sides: Array = Array(w.get("sides", []))
		var sides_out: Array = []
		for side_v in raw_sides:
			var s_arr: Array = []
			if side_v is Array:
				for sk_v in side_v as Array:
					var sk: String = str(sk_v).strip_edges()
					if sk != "":
						s_arr.append(str(sect_by_key.get(sk, sk)))
			sides_out.append(s_arr)
		var att_id: String = str(sides_out[0][0]) if (sides_out.size() >= 1 and not (sides_out[0] as Array).is_empty()) else ""
		var def_id: String = str(sides_out[1][0]) if (sides_out.size() >= 2 and not (sides_out[1] as Array).is_empty()) else ""
		record_war(db, {
			"war_id": "hist_" + wkey,
			"source_id": src_id,
			"ordinal_name": str(w.get("name", wkey)),
			"name_hv": str(w.get("name_hv", str(w.get("name", wkey)))),
			"attacker_id": att_id,
			"defender_id": def_id,
			"sides": sides_out,
			"start_year": sy,
			"start_season": 0,
			"end_year": ey,
			"end_season": 0,
			"status": "ended",
			"outcome": str(w.get("outcome", "")),
			"treaty_kind": "historical",
			"transferred_places": Array(land_by_war.get(wkey, [])).duplicate(true),
			"cause_ref": str(w.get("approved_event", "")),
		})
		summary["wars_added"] = int(summary["wars_added"]) + 1

	# 4. Seed Honest Sect Master Dynasties (50 active + 11 fallen sects).
	var hist_people_by_key: Dictionary = {}
	var founders_by_sect: Dictionary = {}
	var last_heads_by_sect: Dictionary = {}
	var retired_by_sect: Dictionary = {}
	for raw_p in Array(hist.get("people", [])):
		if not (raw_p is Dictionary):
			continue
		var hp: Dictionary = raw_p as Dictionary
		var pk: String = str(hp.get("key", "")).strip_edges()
		if pk != "":
			hist_people_by_key[pk] = hp
		var sk: String = str(hp.get("sect", "")).strip_edges()
		if sk == "":
			continue
		var rk: String = str(hp.get("rank", "")).strip_edges()
		if rk == "founder":
			if not founders_by_sect.has(sk):
				founders_by_sect[sk] = []
			(founders_by_sect[sk] as Array).append(hp)
		elif rk == "last_head":
			if not last_heads_by_sect.has(sk):
				last_heads_by_sect[sk] = []
			(last_heads_by_sect[sk] as Array).append(hp)
		elif rk == "retired_head":
			if not retired_by_sect.has(sk):
				retired_by_sect[sk] = []
			(retired_by_sect[sk] as Array).append(hp)

	for raw_s in Array(hist.get("sects", [])):
		if not (raw_s is Dictionary):
			continue
		var hs: Dictionary = raw_s as Dictionary
		var sk: String = str(hs.get("key", "")).strip_edges()
		if sk == "":
			continue
		var sid: String = str(sect_by_key.get(sk, sk))
		var sname: String = str(hs.get("name", sid))
		var founded_yr: int = int(hs.get("founded", 0))
		var cur_leader_key: String = str(hs.get("leader", "")).strip_edges()
		var cur_leader_rt: String = str(person_by_key.get(cur_leader_key, "")) if cur_leader_key != "" else ""
		if cur_leader_rt == "":
			var s_live: Dictionary = db.peek_record("sects", sid)
			cur_leader_rt = str(s_live.get("leader_id", ""))
		var founders: Array = Array(founders_by_sect.get(sk, []))
		var founder_died_yr: int = -1
		var founder_is_current: bool = false
		if not founders.is_empty():
			for f_v in founders:
				var f: Dictionary = f_v as Dictionary
				var fk: String = str(f.get("key", "")).strip_edges()
				var src_f: String = "hist_dynasty:%s:founder:%s" % [sk, fk]
				if fk == cur_leader_key:
					founder_is_current = true
				var f_alive: bool = bool(f.get("alive", false))
				var f_end: int = -1 if f_alive else int(f.get("died", -1))
				if f_end > founder_died_yr:
					founder_died_yr = f_end
				if not seeded_ids.has(src_f):
					record_succession(db, sid, {
						"source_id": src_f,
						"sect_name": sname,
						"leader_id": str(person_by_key.get(fk, fk)),
						"leader_name": str(f.get("name", fk)),
						"start_year": founded_yr,
						"start_season": 0,
						"end_year": f_end,
						"end_season": 0 if f_end >= 0 else -1,
						"end_reason": str(f.get("cause", "died")) if not f_alive else "",
						"role": "founder",
						"skip_close_prev": true,
					})
					summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

		# Honest explicit marker whenever history omits earlier / intermediate sect masters.
		var needs_lost_marker: bool = founders.is_empty() or (not founder_is_current)
		if needs_lost_marker:
			var src_lost: String = "hist_dynasty:%s:lost_lineage" % sk
			if not seeded_ids.has(src_lost):
				var gap_start: int = founder_died_yr if founder_died_yr > founded_yr else founded_yr
				record_succession(db, sid, {
					"source_id": src_lost,
					"sect_name": sname,
					"leader_id": "",
					"leader_name": "",
					"start_year": gap_start,
					"start_season": 0,
					"end_year": -1,
					"end_season": -1,
					"end_reason": "earlier_lineage_lost",
					"role": "lost_lineage",
					"earlier_lineage_lost": true,
					"skip_close_prev": true,
				})
				summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

		for ret_v in Array(retired_by_sect.get(sk, [])):
			var ret: Dictionary = ret_v as Dictionary
			var rk_id: String = str(ret.get("key", "")).strip_edges()
			if rk_id == "" or rk_id == cur_leader_key:
				continue
			var src_ret: String = "hist_dynasty:%s:retired:%s" % [sk, rk_id]
			if seeded_ids.has(src_ret):
				continue
			var ret_start: int = int(headship_year_by_sect_person.get("%s|%s" % [sk, rk_id], maxi(founded_yr, int(ret.get("born", founded_yr)) + 60)))
			var ret_end: int = int(headship_year_by_sect_person.get("%s|%s" % [sk, cur_leader_key], start_year))
			record_succession(db, sid, {
				"source_id": src_ret,
				"sect_name": sname,
				"leader_id": str(person_by_key.get(rk_id, rk_id)),
				"leader_name": str(ret.get("name", rk_id)),
				"start_year": ret_start,
				"start_season": 0,
				"end_year": ret_end,
				"end_season": 0,
				"end_reason": "retired",
				"role": "retired_head",
				"skip_close_prev": true,
			})
			summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

		if not founder_is_current and (cur_leader_key != "" or cur_leader_rt != ""):
			var src_cur: String = "hist_dynasty:%s:current:%s" % [sk, cur_leader_key if cur_leader_key != "" else cur_leader_rt]
			if not seeded_ids.has(src_cur):
				var cur_hp: Dictionary = hist_people_by_key.get(cur_leader_key, {}) as Dictionary
				var cur_name: String = str(cur_hp.get("name", _person_name(db, cur_leader_rt)))
				var cur_start: int = int(headship_year_by_sect_person.get("%s|%s" % [sk, cur_leader_key], start_year))
				record_succession(db, sid, {
					"source_id": src_cur,
					"sect_name": sname,
					"leader_id": cur_leader_rt if cur_leader_rt != "" else cur_leader_key,
					"leader_name": cur_name,
					"start_year": cur_start,
					"start_season": 0,
					"end_year": -1,
					"end_season": -1,
					"end_reason": "",
					"role": "sect_master",
					"skip_close_prev": true,
				})
				summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

	for raw_fs in Array(hist.get("fallen_sects", [])):
		if not (raw_fs is Dictionary):
			continue
		var fs: Dictionary = raw_fs as Dictionary
		var fsk: String = str(fs.get("key", "")).strip_edges()
		if fsk == "":
			continue
		var fsid: String = str(sect_by_key.get(fsk, fsk))
		var fsname: String = str(fs.get("name", fsid))
		var founded_yr: int = int(fs.get("founded", 0))
		var fell_yr: int = int(fs.get("fell", founded_yr))
		var fall_cause: String = str(fs.get("cause", "sect_fallen"))
		var founders: Array = Array(founders_by_sect.get(fsk, []))
		var f_keys: Dictionary = {}
		var founder_died_yr: int = -1
		for f_v in founders:
			var f: Dictionary = f_v as Dictionary
			var fk: String = str(f.get("key", "")).strip_edges()
			f_keys[fk] = true
			var f_end: int = int(f.get("died", fell_yr))
			if f_end > founder_died_yr:
				founder_died_yr = f_end
			var src_f: String = "hist_dynasty:%s:founder:%s" % [fsk, fk]
			if not seeded_ids.has(src_f):
				record_succession(db, fsid, {
					"source_id": src_f,
					"sect_name": fsname,
					"leader_id": str(person_by_key.get(fk, fk)),
					"leader_name": str(f.get("name", fk)),
					"start_year": founded_yr,
					"start_season": 0,
					"end_year": f_end,
					"end_season": 0,
					"end_reason": str(f.get("cause", fall_cause)),
					"role": "founder",
					"skip_close_prev": true,
				})
				summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

		var lh_list: Array = Array(last_heads_by_sect.get(fsk, [])).duplicate()
		var explicit_lh: String = str(fs.get("last_head", "")).strip_edges() if fs.get("last_head") != null else ""
		if explicit_lh != "":
			var found_lh: bool = false
			for x in lh_list:
				if str((x as Dictionary).get("key", "")) == explicit_lh:
					found_lh = true
					break
			if not found_lh and hist_people_by_key.has(explicit_lh):
				lh_list.append(hist_people_by_key[explicit_lh])

		var has_distinct_lh: bool = false
		for lh_v in lh_list:
			var lhk: String = str((lh_v as Dictionary).get("key", "")).strip_edges()
			if lhk != "" and not f_keys.has(lhk):
				has_distinct_lh = true
				break

		if founders.is_empty() or has_distinct_lh or (founder_died_yr >= 0 and founder_died_yr < fell_yr):
			var src_lost: String = "hist_dynasty:%s:lost_lineage" % fsk
			if not seeded_ids.has(src_lost):
				record_succession(db, fsid, {
					"source_id": src_lost,
					"sect_name": fsname,
					"leader_id": "",
					"leader_name": "",
					"start_year": founder_died_yr if founder_died_yr > founded_yr else founded_yr,
					"start_season": 0,
					"end_year": fell_yr,
					"end_season": 0,
					"end_reason": "earlier_lineage_lost",
					"role": "lost_lineage",
					"earlier_lineage_lost": true,
					"skip_close_prev": true,
				})
				summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

		for lh_v in lh_list:
			var lh: Dictionary = lh_v as Dictionary
			var lhk: String = str(lh.get("key", "")).strip_edges()
			if lhk == "" or f_keys.has(lhk):
				continue
			var src_lh: String = "hist_dynasty:%s:last_head:%s" % [fsk, lhk]
			if seeded_ids.has(src_lh):
				continue
			var lh_start: int = int(headship_year_by_sect_person.get("%s|%s" % [fsk, lhk], maxi(founded_yr, int(lh.get("born", founded_yr)) + 50)))
			lh_start = mini(lh_start, fell_yr)
			record_succession(db, fsid, {
				"source_id": src_lh,
				"sect_name": fsname,
				"leader_id": str(person_by_key.get(lhk, lhk)),
				"leader_name": str(lh.get("name", lhk)),
				"start_year": lh_start,
				"start_season": 0,
				"end_year": fell_yr,
				"end_season": 0,
				"end_reason": "sect_fallen",
				"reign_cause_ref": fall_cause,
				"role": "last_head",
				"skip_close_prev": true,
			})
			summary["dynasties_added"] = int(summary["dynasties_added"]) + 1

	# 5. Seed the 34 Legendary Artifact Provenance chains (`forged -> historical beats -> current holder/lost`).
	for raw_leg in Array(hist.get("legendary_items", [])):
		if not (raw_leg is Dictionary):
			continue
		var leg: Dictionary = raw_leg as Dictionary
		var lkey: String = str(leg.get("key", "")).strip_edges()
		if lkey == "":
			continue
		var lname: String = str(leg.get("name", lkey))
		var rt_item: Dictionary = item_by_named.get(lkey, {}) as Dictionary
		if rt_item.is_empty():
			rt_item = item_by_name.get(lname.strip_edges().to_lower(), {}) as Dictionary
		var item_id: String = str(rt_item.get("id", "")) if not rt_item.is_empty() else lkey

		# 5a. Origin (`forged`)
		var src_forged: String = "hist_artifact:%s:forged" % lkey
		if not seeded_ids.has(src_forged):
			var made_by_raw: String = str(leg.get("made_by", "")).strip_edges() if leg.get("made_by") != null else ""
			var maker_pid: String = str(person_by_key.get(made_by_raw, "")) if made_by_raw != "" else ""
			var maker_sid: String = str(sect_by_key.get(made_by_raw, "")) if (made_by_raw != "" and maker_pid == "") else ""
			var maker_pname: String = ""
			if maker_pid != "":
				maker_pname = _person_name(db, maker_pid)
			elif hist_people_by_key.has(made_by_raw):
				maker_pname = str((hist_people_by_key[made_by_raw] as Dictionary).get("name", made_by_raw))
			record_artifact_event(db, item_id, {
				"source_id": src_forged,
				"kind": "forged",
				"year": int(leg.get("made_year", 0)) if leg.get("made_year") != null else 0,
				"season": 0,
				"named_key": lkey,
				"item_name": lname,
				"name_han": str(leg.get("name_han", "")),
				"item_kind": str(leg.get("kind", "artifact")),
				"person_id": maker_pid,
				"person_name": maker_pname,
				"sect_id": maker_sid,
				"sect_name": _sect_name(db, maker_sid) if maker_sid != "" else (made_by_raw if maker_pid == "" else ""),
				"note": str(leg.get("story", "")),
			}, max_prov)
			summary["artifact_events_added"] = int(summary["artifact_events_added"]) + 1

		# 5b. Authored historical item events (excluding redundant item_made).
		var raw_ievs: Array = Array(item_events_by_key.get(lkey, [])).duplicate()
		raw_ievs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ya: int = int(a.get("year", 0))
			var yb: int = int(b.get("year", 0))
			if ya != yb:
				return ya < yb
			return str(a.get("id", "")) < str(b.get("id", ""))
		)
		for iev_v in raw_ievs:
			var iev: Dictionary = iev_v as Dictionary
			var ikind: String = str(iev.get("kind", "")).strip_edges()
			if ikind == "item_made":
				continue
			var ieid: String = str(iev.get("id", "")).strip_edges()
			var src_iev: String = "hist_artifact:%s:ev:%s" % [lkey, ieid]
			if seeded_ids.has(src_iev):
				continue
			var mapped_action: String = _map_history_item_action(ikind)
			var ie_people: Array = Array(iev.get("people", []))
			var ie_sects: Array = Array(iev.get("sects", []))
			var ie_pk: String = str(ie_people[0]) if not ie_people.is_empty() else ""
			var ie_sk: String = str(ie_sects[0]) if not ie_sects.is_empty() else ""
			var ie_pid: String = str(person_by_key.get(ie_pk, ie_pk)) if ie_pk != "" else ""
			var ie_sid: String = str(sect_by_key.get(ie_sk, ie_sk)) if ie_sk != "" else ""
			var ie_pl: String = str(place_by_cid.get(int(iev.get("place", -1)), "")) if iev.get("place") != null else ""
			record_artifact_event(db, item_id, {
				"source_id": src_iev,
				"kind": mapped_action,
				"year": int(iev.get("year", 0)),
				"season": 0,
				"named_key": lkey,
				"item_name": lname,
				"name_han": str(leg.get("name_han", "")),
				"item_kind": str(leg.get("kind", "artifact")),
				"person_id": ie_pid,
				"person_name": _person_name(db, ie_pid) if ie_pid != "" else "",
				"sect_id": ie_sid,
				"sect_name": _sect_name(db, ie_sid) if ie_sid != "" else "",
				"place_id": ie_pl,
				"place_name": _place_name(db, ie_pl) if ie_pl != "" else "",
				"cause_ref": ieid,
				"note": str(iev.get("text_vi", iev.get("text_en", ""))),
			}, max_prov)
			summary["artifact_events_added"] = int(summary["artifact_events_added"]) + 1

		# 5c. Current Y1200 holder or lost site.
		var rt_owner: String = str(rt_item.get("owner_id", "")).strip_edges() if not rt_item.is_empty() else ""
		var leg_status: String = str(leg.get("status", "lost")).strip_edges().to_lower()
		var holder_pid: String = ""
		var holder_name: String = ""
		if rt_owner != "" and db.has_record("people", rt_owner):
			holder_pid = rt_owner
			holder_name = _person_name(db, holder_pid)
		elif leg_status == "held":
			var hkey: String = str(leg.get("holder", "")).strip_edges() if leg.get("holder") != null else ""
			if hkey != "":
				holder_pid = str(person_by_key.get(hkey, hkey))
				if db.has_record("people", holder_pid):
					holder_name = _person_name(db, holder_pid)
				elif hist_people_by_key.has(hkey):
					holder_name = str((hist_people_by_key[hkey] as Dictionary).get("name", hkey))
				else:
					holder_name = hkey

		if holder_pid != "":
			var src_hold: String = "hist_artifact:%s:y1200_holder" % lkey
			if not seeded_ids.has(src_hold):
				var hrec: Dictionary = db.peek_record("people", holder_pid)
				var hplace: String = str(hrec.get("location_id", "")) if not hrec.is_empty() else ""
				record_artifact_event(db, item_id, {
					"source_id": src_hold,
					"kind": "claimed",
					"year": start_year,
					"season": 0,
					"named_key": lkey,
					"item_name": lname,
					"name_han": str(leg.get("name_han", "")),
					"item_kind": str(leg.get("kind", "artifact")),
					"person_id": holder_pid,
					"person_name": holder_name,
					"place_id": hplace,
					"place_name": _place_name(db, hplace) if hplace != "" else "",
					"note": "Held at Year %d" % start_year,
				}, max_prov)
				summary["artifact_events_added"] = int(summary["artifact_events_added"]) + 1
		else:
			var src_lost_it: String = "hist_artifact:%s:y1200_lost" % lkey
			if not seeded_ids.has(src_lost_it):
				var lost_place: String = ""
				if rt_owner != "" and db.has_record("places", rt_owner):
					lost_place = rt_owner
				elif leg.get("place") != null:
					lost_place = str(place_by_cid.get(int(leg.get("place", -1)), ""))
				elif leg.get("slot") != null:
					lost_place = str(place_by_slot.get(str(leg.get("slot", "")).strip_edges(), ""))
				elif leg.get("famous_site") != null:
					lost_place = str(place_by_name.get(str(leg.get("famous_site", "")).strip_edges().to_lower(), ""))
				var lost_place_name: String = (
					_place_name(db, lost_place)
					if lost_place != ""
					else str(leg.get("feature", leg.get("famous_site", "")))
				)
				record_artifact_event(db, item_id, {
					"source_id": src_lost_it,
					"kind": "lost",
					"year": start_year,
					"season": 0,
					"named_key": lkey,
					"item_name": lname,
					"name_han": str(leg.get("name_han", "")),
					"item_kind": str(leg.get("kind", "artifact")),
					"place_id": lost_place,
					"place_name": lost_place_name,
					"note": str(leg.get("story", "")),
				}, max_prov)
				summary["artifact_events_added"] = int(summary["artifact_events_added"]) + 1

	var final_rec: Dictionary = ensure(db)
	summary["total_eras"] = (final_rec["eras"] as Array).size()
	summary["total_wars"] = (final_rec["wars"] as Array).size()
	summary["total_dynasties"] = (final_rec["dynasties"] as Dictionary).size()
	summary["total_artifacts"] = (final_rec["artifacts"] as Dictionary).size()
	return summary


## Appends an era / timeline record to `w_world_ledgers.eras` (idempotent when `source_id` is set).
static func record_era(db: WorldDB, entry: Dictionary) -> Dictionary:
	if db == null:
		return {}
	var rec: Dictionary = ensure(db)
	var seeded_ids: Dictionary = rec["seeded_history_ids"] as Dictionary
	var eras_arr: Array = rec["eras"] as Array
	var source_id: String = str(entry.get("source_id", "")).strip_edges()
	if source_id != "" and seeded_ids.has(source_id):
		for existing_v in eras_arr:
			if existing_v is Dictionary and str((existing_v as Dictionary).get("source_id", "")) == source_id:
				return (existing_v as Dictionary).duplicate(true)
	var seq: int = _alloc_seq(rec)
	var yr: int = int(entry.get("year", entry.get("start_year", 0)))
	var sy: int = int(entry.get("start_year", yr))
	var ey: int = int(entry.get("end_year", yr))
	var people: Array = _str_array(entry.get("people", []))
	var sects: Array = _str_array(entry.get("sects", []))
	var places: Array = _str_array(entry.get("places", []))
	var compact: bool = bool(entry.get("compact", false))
	var era_id: String = str(entry.get("era_id", "")).strip_edges()
	if era_id == "":
		era_id = "era_%d" % seq
	var row: Dictionary = {
		"seq": seq,
		"era_id": era_id,
		"source_id": source_id,
		"kind": str(entry.get("kind", "era")).strip_edges(),
		"year": yr,
		"season": int(entry.get("season", 0)),
		"start_year": sy,
		"end_year": ey,
		"people": people,
		"sects": sects,
		"places": places,
		"event_id": str(entry.get("event_id", "")).strip_edges(),
		"tier": str(entry.get("tier", "")).strip_edges(),
	}
	if bool(entry.get("secret", false)):
		row["secret"] = true
	var cause_ref: String = str(entry.get("cause_ref", "")).strip_edges()
	if cause_ref != "":
		row["cause_ref"] = cause_ref
	if not compact:
		var nm: String = str(entry.get("name", ""))
		var nm_hv: String = str(entry.get("name_hv", nm))
		var title: String = str(entry.get("title", nm_hv if nm_hv != "" else nm))
		var txt: String = str(entry.get("text", entry.get("gist", "")))
		row["name"] = nm
		row["name_hv"] = nm_hv
		row["name_han"] = str(entry.get("name_han", ""))
		row["title"] = title
		row["text"] = txt
		row["text_vi"] = str(entry.get("text_vi", txt))
		row["text_en"] = str(entry.get("text_en", txt))
		var archived: Dictionary = (
			(entry.get("archived_names") as Dictionary).duplicate(true)
			if entry.get("archived_names") is Dictionary
			else {}
		)
		_enrich_archived_names(db, archived, people, sects, places)
		if not archived.is_empty():
			row["archived_names"] = archived
	if bool(entry.get("mark_milestone", false)):
		for pid in people:
			_set_milestone_flag(db, str(pid))
	eras_arr.append(row)
	if source_id != "":
		seeded_ids[source_id] = true
	db.put("world", rec)
	return row.duplicate(true)


## Appends a war to the historical archive `w_world_ledgers.wars`, or updates an existing war matched
## by `war_id` (or `source_id`) on treaty, end, casualties, commanders, key battles, or territory transfer.
## Keeps operational `world:w_wars` completely untouched.
static func record_war(db: WorldDB, entry: Dictionary) -> Dictionary:
	if db == null:
		return {}
	var rec: Dictionary = ensure(db)
	var wars_arr: Array = rec["wars"] as Array
	var seeded_ids: Dictionary = rec["seeded_history_ids"] as Dictionary
	var war_id: String = str(entry.get("war_id", entry.get("id", ""))).strip_edges()
	var source_id: String = str(entry.get("source_id", "")).strip_edges()

	# Check for existing war entry to update in place (treaty / end / territory transfer / battles).
	var existing_idx: int = -1
	for i in wars_arr.size():
		if not (wars_arr[i] is Dictionary):
			continue
		var w: Dictionary = wars_arr[i] as Dictionary
		if war_id != "" and str(w.get("war_id", "")) == war_id:
			existing_idx = i
			break
		if source_id != "" and str(w.get("source_id", "")) == source_id:
			existing_idx = i
			break

	if existing_idx >= 0:
		var target: Dictionary = wars_arr[existing_idx] as Dictionary
		var ord_upd: String = str(entry.get("ordinal_name", "")).strip_edges()
		if ord_upd != "":
			target["ordinal_name"] = ord_upd
		var nhv_upd: String = str(entry.get("name_hv", "")).strip_edges()
		if nhv_upd != "":
			target["name_hv"] = nhv_upd
		if entry.has("end_year") and int(entry.get("end_year", -1)) >= 0:
			target["end_year"] = int(entry.get("end_year", -1))
		if entry.has("end_season") and int(entry.get("end_season", -1)) >= 0:
			target["end_season"] = int(entry.get("end_season", -1))
		var out_upd: String = str(entry.get("outcome", "")).strip_edges()
		if out_upd != "":
			target["outcome"] = out_upd
		var treaty_upd: String = str(entry.get("treaty_kind", "")).strip_edges()
		if treaty_upd != "":
			target["treaty_kind"] = treaty_upd
		var status_upd: String = str(entry.get("status", "")).strip_edges()
		if status_upd != "":
			target["status"] = status_upd
		elif int(target.get("end_year", -1)) >= 0 or out_upd != "" or treaty_upd != "":
			target["status"] = "ended"
		if entry.has("casualties"):
			var cas_in: int = maxi(0, int(entry.get("casualties", 0)))
			if bool(entry.get("add_casualties", false)):
				target["casualties"] = int(target.get("casualties", 0)) + cas_in
			else:
				target["casualties"] = maxi(int(target.get("casualties", 0)), cas_in)
		var cmd_arr: Array = Array(target.get("commanders", []))
		for c_v in _str_array(entry.get("commanders", [])):
			var cid: String = str(c_v)
			if cid != "" and not cmd_arr.has(cid):
				cmd_arr.append(cid)
			_set_milestone_flag(db, cid)
		target["commanders"] = cmd_arr
		var tp_arr: Array = Array(target.get("transferred_places", []))
		for tp_v in Array(entry.get("transferred_places", [])):
			_append_unique_variant(tp_arr, tp_v)
		target["transferred_places"] = tp_arr
		var kb_arr: Array = Array(target.get("key_battles", []))
		for kb_v in Array(entry.get("key_battles", [])):
			_append_unique_variant(kb_arr, kb_v)
		target["key_battles"] = kb_arr
		var cref_upd: String = str(entry.get("cause_ref", "")).strip_edges()
		if cref_upd != "" and str(target.get("cause_ref", "")) == "":
			target["cause_ref"] = cref_upd
		var archived: Dictionary = target.get("archived_names", {}) as Dictionary if target.get("archived_names") is Dictionary else {}
		_enrich_archived_names(db, archived, cmd_arr, [str(target.get("attacker_id", "")), str(target.get("defender_id", ""))], [])
		target["archived_names"] = archived
		db.put("world", rec)
		return target.duplicate(true)

	# Append new war record.
	var seq: int = _alloc_seq(rec)
	if war_id == "":
		war_id = "war_led_%d" % seq
	var aid: String = str(entry.get("attacker_id", entry.get("a", ""))).strip_edges()
	var did: String = str(entry.get("defender_id", entry.get("d", ""))).strip_edges()
	var aname: String = str(entry.get("attacker_name", "")).strip_edges()
	if aname == "" and aid != "":
		aname = _sect_name(db, aid)
	var dname: String = str(entry.get("defender_name", "")).strip_edges()
	if dname == "" and did != "":
		dname = _sect_name(db, did)
	var sides: Array = []
	if entry.get("sides") is Array and not (entry.get("sides") as Array).is_empty():
		sides = (entry.get("sides") as Array).duplicate(true)
	else:
		sides = [[aid] if aid != "" else [], [did] if did != "" else []]
	var ord_name: String = str(entry.get("ordinal_name", entry.get("name", ""))).strip_edges()
	if ord_name == "":
		ord_name = _default_war_name(aname, dname, maxi(1, int(entry.get("war_ordinal", 1))))
	var sy: int = int(entry.get("start_year", entry.get("year", 0)))
	var ss: int = int(entry.get("start_season", entry.get("season", 0)))
	var ey: int = int(entry.get("end_year", -1))
	var es: int = int(entry.get("end_season", -1))
	var outcome: String = str(entry.get("outcome", "")).strip_edges()
	var treaty: String = str(entry.get("treaty_kind", "")).strip_edges()
	var st: String = str(entry.get("status", "")).strip_edges()
	if st == "":
		st = "ended" if (ey >= 0 or outcome != "" or treaty != "") else "active"
	var cmds: Array = _str_array(entry.get("commanders", []))
	for cid in cmds:
		_set_milestone_flag(db, str(cid))
	var tplaces: Array = []
	for tp_v in Array(entry.get("transferred_places", [])):
		_append_unique_variant(tplaces, tp_v)
	var kbattles: Array = []
	for kb_v in Array(entry.get("key_battles", [])):
		_append_unique_variant(kbattles, kb_v)
	var archived_new: Dictionary = (
		(entry.get("archived_names") as Dictionary).duplicate(true)
		if entry.get("archived_names") is Dictionary
		else {}
	)
	var side_sects: Array = [aid, did]
	for s_grp in sides:
		if s_grp is Array:
			for s_id_v in s_grp as Array:
				side_sects.append(str(s_id_v))
	_enrich_archived_names(db, archived_new, cmds, side_sects, [])
	var war_row := {
		"seq": seq,
		"war_id": war_id,
		"source_id": source_id,
		"ordinal_name": ord_name,
		"name_hv": str(entry.get("name_hv", ord_name)),
		"attacker_id": aid,
		"defender_id": did,
		"attacker_name": aname,
		"defender_name": dname,
		"sides": sides,
		"start_year": sy,
		"start_season": ss,
		"end_year": ey,
		"end_season": es,
		"status": st,
		"outcome": outcome,
		"treaty_kind": treaty,
		"casualties": maxi(0, int(entry.get("casualties", 0))),
		"commanders": cmds,
		"transferred_places": tplaces,
		"key_battles": kbattles,
		"cause_ref": str(entry.get("cause_ref", "")).strip_edges(),
		"archived_names": archived_new,
	}
	wars_arr.append(war_row)
	if source_id != "":
		seeded_ids[source_id] = true
	db.put("world", rec)
	return war_row.duplicate(true)


## Appends a chronological sect master tenure to `w_world_ledgers.dynasties[sect_id]`.
## Supports same-year successions (ordered strictly by `(start_year, start_season, seq)`),
## fallen sects (`end_reason = "sect_fallen"` or `close_only = true`), and explicit
## `"earlier_lineage_lost": true` markers. Sets `has_ledger_or_biography_milestone = true` on leaders.
static func record_succession(db: WorldDB, sect_id: String, entry: Dictionary) -> Dictionary:
	if db == null:
		return {}
	var sid: String = sect_id.strip_edges()
	if sid == "":
		return {}
	var rec: Dictionary = ensure(db)
	var dyn: Dictionary = rec["dynasties"] as Dictionary
	var seeded_ids: Dictionary = rec["seeded_history_ids"] as Dictionary
	var source_id: String = str(entry.get("source_id", "")).strip_edges()
	if not (dyn.get(sid) is Array):
		dyn[sid] = []
	var list: Array = dyn[sid] as Array
	if source_id != "" and seeded_ids.has(source_id):
		for existing_v in list:
			if existing_v is Dictionary and str((existing_v as Dictionary).get("source_id", "")) == source_id:
				return (existing_v as Dictionary).duplicate(true)

	var is_lost_marker: bool = bool(entry.get("earlier_lineage_lost", false))
	var skip_close_prev: bool = bool(entry.get("skip_close_prev", false))
	var close_only: bool = bool(entry.get("close_only", false))
	var leader_id: String = str(entry.get("leader_id", "")).strip_edges()
	var start_year: int = int(entry.get("start_year", entry.get("year", 0)))
	var start_season: int = int(entry.get("start_season", entry.get("season", 0)))

	# Close the previous open reign when a new live succession (or sect fall closure) occurs.
	if not is_lost_marker and not skip_close_prev and not list.is_empty():
		for idx in range(list.size() - 1, -1, -1):
			if not (list[idx] is Dictionary):
				continue
			var prev: Dictionary = list[idx] as Dictionary
			if bool(prev.get("earlier_lineage_lost", false)):
				continue
			if int(prev.get("end_year", -1)) < 0:
				if close_only or str(prev.get("leader_id", "")) != leader_id or leader_id == "":
					prev["end_year"] = int(entry.get("end_year", start_year)) if close_only else start_year
					prev["end_season"] = int(entry.get("end_season", start_season)) if close_only else start_season
					if str(prev.get("end_reason", "")) == "":
						prev["end_reason"] = str(entry.get("prev_end_reason", entry.get("end_reason", "succession"))).strip_edges()
						if str(prev.get("end_reason", "")) == "":
							prev["end_reason"] = "sect_fallen" if close_only else "succession"
					var cref_prev: String = str(entry.get("reign_cause_ref", entry.get("cause_ref", ""))).strip_edges()
					if cref_prev != "" and str(prev.get("end_cause_ref", "")) == "":
						prev["end_cause_ref"] = cref_prev
					if close_only:
						db.put("world", rec)
						return prev.duplicate(true)
			break

	var seq: int = _alloc_seq(rec)
	var sect_name: String = str(entry.get("sect_name", "")).strip_edges()
	if sect_name == "":
		sect_name = _sect_name(db, sid)
	var leader_name: String = str(entry.get("leader_name", "")).strip_edges()
	if leader_name == "" and leader_id != "":
		leader_name = _person_name(db, leader_id)
	var end_year: int = int(entry.get("end_year", -1))
	var end_season: int = int(entry.get("end_season", -1))
	var end_reason: String = str(entry.get("end_reason", "")).strip_edges()
	if is_lost_marker and end_reason == "":
		end_reason = "earlier_lineage_lost"
	var role_str: String = str(entry.get("role", "lost_lineage" if is_lost_marker else "sect_master")).strip_edges()
	var row := {
		"seq": seq,
		"sect_id": sid,
		"sect_name": sect_name,
		"leader_id": leader_id,
		"leader_name": leader_name,
		"start_year": start_year,
		"start_season": start_season,
		"end_year": end_year,
		"end_season": end_season,
		"end_reason": end_reason,
		"reign_cause_ref": str(entry.get("reign_cause_ref", entry.get("cause_ref", ""))).strip_edges(),
		"role": role_str,
		"earlier_lineage_lost": is_lost_marker,
		"source_id": source_id,
	}
	if leader_id != "":
		_set_milestone_flag(db, leader_id)
	list.append(row)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a.get("start_year", 0))
		var yb: int = int(b.get("start_year", 0))
		if ya != yb:
			return ya < yb
		var sa: int = int(a.get("start_season", 0))
		var sb: int = int(b.get("start_season", 0))
		if sa != sb:
			return sa < sb
		return int(a.get("seq", 0)) < int(b.get("seq", 0))
	)
	if source_id != "":
		seeded_ids[source_id] = true
	db.put("world", rec)
	return row.duplicate(true)


## Formula E pure retention helper: orders [param events] by immutable `seq` and retains at most
## [param cap] entries (`[origin] + last(cap - 1)` when an origin `"forged"` entry exists; else `last(cap)`).
## Cleanly handles 0, 1, 32, 33, and no-origin cases.
static func retain_provenance(events: Array, cap: int = MAX_PROVENANCE_PER_ITEM) -> Array:
	var limit: int = maxi(1, cap)
	if events.is_empty():
		return []
	var ordered: Array = []
	for raw in events:
		if raw is Dictionary:
			ordered.append((raw as Dictionary).duplicate(true))
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("seq", 0)) < int(b.get("seq", 0))
	)
	if ordered.size() <= limit:
		return ordered
	var origin_idx: int = -1
	for i in ordered.size():
		if str((ordered[i] as Dictionary).get("kind", "")).strip_edges().to_lower() == "forged":
			origin_idx = i
			break
	if origin_idx < 0:
		return ordered.slice(ordered.size() - limit)
	var origin: Dictionary = ordered[origin_idx] as Dictionary
	if limit == 1:
		return [origin]
	var rest: Array = []
	for i in ordered.size():
		if i != origin_idx:
			rest.append(ordered[i])
	var tail_count: int = limit - 1
	var tail: Array = rest.slice(maxi(0, rest.size() - tail_count))
	var out: Array = [origin]
	out.append_array(tail)
	return out


## Records an artifact provenance event (`forged|claimed|inherited|looted|lost|transferred`) in
## `w_world_ledgers.artifacts[item_id]`, enforcing Formula E `max_provenance_per_item = 32`
## (`[origin] + last(31)` ordered by immutable `seq`) and setting `has_ledger_or_biography_milestone = true`
## on referenced holders.
static func record_artifact_event(
	db: WorldDB, item_id: String, entry: Dictionary, max_entries: int = MAX_PROVENANCE_PER_ITEM
) -> Dictionary:
	if db == null:
		return {}
	var iid: String = item_id.strip_edges()
	if iid == "":
		return {}
	var rec: Dictionary = ensure(db)
	var artifacts: Dictionary = rec["artifacts"] as Dictionary
	var seeded_ids: Dictionary = rec["seeded_history_ids"] as Dictionary
	var source_id: String = str(entry.get("source_id", "")).strip_edges()

	var it_live: Dictionary = db.peek_record("items", iid)
	if not (artifacts.get(iid) is Dictionary):
		artifacts[iid] = {
			"item_id": iid,
			"named_key": str(entry.get("named_key", it_live.get("named", ""))).strip_edges(),
			"name": str(entry.get("item_name", entry.get("name", it_live.get("name", iid)))),
			"name_han": str(entry.get("name_han", it_live.get("name_han", ""))),
			"kind": str(entry.get("item_kind", it_live.get("kind", "artifact"))),
			"events": [],
		}
	var art: Dictionary = artifacts[iid] as Dictionary
	if not (art.get("events") is Array):
		art["events"] = []
	if str(art.get("name", "")) == "" or str(art.get("name", "")) == iid:
		var cand_name: String = str(entry.get("item_name", entry.get("name", it_live.get("name", iid))))
		if cand_name != "":
			art["name"] = cand_name
	if str(art.get("named_key", "")) == "":
		art["named_key"] = str(entry.get("named_key", it_live.get("named", ""))).strip_edges()
	if str(art.get("name_han", "")) == "" and str(entry.get("name_han", "")) != "":
		art["name_han"] = str(entry.get("name_han", ""))

	if source_id != "" and seeded_ids.has(source_id):
		for existing_v in art["events"] as Array:
			if existing_v is Dictionary and str((existing_v as Dictionary).get("source_id", "")) == source_id:
				return (existing_v as Dictionary).duplicate(true)

	var action: String = str(entry.get("kind", entry.get("action", "transferred"))).strip_edges().to_lower()
	if not (action in VALID_ARTIFACT_ACTIONS):
		action = "transferred"
	var seq: int = _alloc_seq(rec)
	var person_id: String = str(entry.get("person_id", entry.get("holder_id", ""))).strip_edges()
	var person_name: String = str(entry.get("person_name", "")).strip_edges()
	if person_name == "" and person_id != "":
		person_name = _person_name(db, person_id)
	var from_pid: String = str(entry.get("from_person_id", "")).strip_edges()
	var from_pname: String = str(entry.get("from_person_name", "")).strip_edges()
	if from_pname == "" and from_pid != "":
		from_pname = _person_name(db, from_pid)
	var sect_id: String = str(entry.get("sect_id", "")).strip_edges()
	var sect_name: String = str(entry.get("sect_name", "")).strip_edges()
	if sect_name == "" and sect_id != "":
		sect_name = _sect_name(db, sect_id)
	var place_id: String = str(entry.get("place_id", "")).strip_edges()
	var place_name: String = str(entry.get("place_name", "")).strip_edges()
	if place_name == "" and place_id != "":
		place_name = _place_name(db, place_id)

	var ev := {
		"seq": seq,
		"year": int(entry.get("year", 0)),
		"season": int(entry.get("season", 0)),
		"kind": action,
		"person_id": person_id,
		"person_name": person_name,
		"from_person_id": from_pid,
		"from_person_name": from_pname,
		"sect_id": sect_id,
		"sect_name": sect_name,
		"place_id": place_id,
		"place_name": place_name,
		"cause_ref": str(entry.get("cause_ref", "")).strip_edges(),
		"note": str(entry.get("note", entry.get("text", ""))),
		"source_id": source_id,
	}
	if person_id != "":
		_set_milestone_flag(db, person_id)
	if from_pid != "":
		_set_milestone_flag(db, from_pid)

	var raw_events: Array = (art["events"] as Array).duplicate()
	raw_events.append(ev)
	var cap: int = clampi(max_entries if max_entries > 0 else MAX_PROVENANCE_PER_ITEM, 1, 64)
	art["events"] = retain_provenance(raw_events, cap)
	if source_id != "":
		seeded_ids[source_id] = true
	db.put("world", rec)
	return ev.duplicate(true)


## Pure read-only fast set `{person_id: true}` of all person IDs cited by `world:w_world_ledgers`
## (eras, wars commanders, dynasty leaders, and artifact provenance holders) for S11 compaction retention.
static func referenced_person_ids(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null or not db.has_record("world", WORLD_ID):
		return out
	var rec: Dictionary = db.peek_record("world", WORLD_ID)
	if rec.is_empty():
		return out
	for raw_e in Array(rec.get("eras", [])):
		if raw_e is Dictionary:
			for pid_v in Array((raw_e as Dictionary).get("people", [])):
				var pid: String = str(pid_v).strip_edges()
				if pid != "":
					out[pid] = true
	for raw_w in Array(rec.get("wars", [])):
		if raw_w is Dictionary:
			for pid_v in Array((raw_w as Dictionary).get("commanders", [])):
				var pid: String = str(pid_v).strip_edges()
				if pid != "":
					out[pid] = true
	var dyn: Variant = rec.get("dynasties", null)
	if dyn is Dictionary:
		for sid in (dyn as Dictionary):
			var tenures: Variant = (dyn as Dictionary)[sid]
			if tenures is Array:
				for raw_t in tenures as Array:
					if raw_t is Dictionary:
						var lid: String = str((raw_t as Dictionary).get("leader_id", "")).strip_edges()
						if lid != "":
							out[lid] = true
	var arts: Variant = rec.get("artifacts", null)
	if arts is Dictionary:
		for iid in (arts as Dictionary):
			var a_v: Variant = (arts as Dictionary)[iid]
			if a_v is Dictionary:
				for raw_ev in Array((a_v as Dictionary).get("events", [])):
					if raw_ev is Dictionary:
						var evd: Dictionary = raw_ev as Dictionary
						var pid: String = str(evd.get("person_id", "")).strip_edges()
						if pid != "":
							out[pid] = true
						var fpid: String = str(evd.get("from_person_id", "")).strip_edges()
						if fpid != "":
							out[fpid] = true
	var lins: Variant = rec.get("dao_lineages", null)
	if lins is Dictionary:
		for lid in (lins as Dictionary):
			var lv: Variant = (lins as Dictionary)[lid]
			if lv is Dictionary:
				var ld: Dictionary = lv as Dictionary
				var fid: String = str(ld.get("founder_id", "")).strip_edges()
				if fid != "":
					out[fid] = true
				var hid: String = str(ld.get("heir_id", "")).strip_edges()
				if hid != "":
					out[hid] = true
	for raw_r in Array(rec.get("ruins", [])):
		if raw_r is Dictionary:
			var spid: String = str((raw_r as Dictionary).get("source_person_id", "")).strip_edges()
			if spid != "":
				out[spid] = true
	return out


## Allocates and returns a monotonically increasing sequence number on [param rec] (`w_world_ledgers`).
static func alloc_seq(rec: Dictionary) -> int:
	return _alloc_seq(rec)


static func _default_great_powers() -> Dictionary:
	return {
		"ranked": [],
		"streaks": {},
		"hegemon_id": "",
		"hegemony_ratio": 1.0,
		"history": [],
	}


static func _default_annual_accum(start_year: int = 1200) -> Dictionary:
	return {
		"year": start_year,
		"births": 0,
		"deaths_nat": 0,
		"deaths_viol": 0,
		"gdp_turnover": 0.0,
		"auction_vol": 0.0,
		"commons_min_cover": -1.0,
		"high_bt_4s": 0,
	}


static func _default_annual_series() -> Dictionary:
	return {
		"years": [],
		"living_pop": [],
		"realm_counts": [],
		"births": [],
		"deaths_nat": [],
		"deaths_viol": [],
		"money_supply": [],
		"gdp_turnover": [],
		"avg_price_idx": [],
		"commons_min_cover": [],
		"auction_vol": [],
		"active_wars": [],
		"active_arcs": [],
		"era_ids": [],
		"top_sects": [],
		"resolution_years": [],
	}


static func _ensure_great_powers_defaults(rec: Dictionary) -> bool:
	var dirty: bool = false
	if not (rec.get("great_powers") is Dictionary):
		rec["great_powers"] = _default_great_powers()
		return true
	var gp: Dictionary = rec["great_powers"] as Dictionary
	if not (gp.get("ranked") is Array):
		gp["ranked"] = []
		dirty = true
	if not (gp.get("streaks") is Dictionary):
		gp["streaks"] = {}
		dirty = true
	if not (gp.get("hegemon_id") is String):
		gp["hegemon_id"] = ""
		dirty = true
	if not gp.has("hegemony_ratio"):
		gp["hegemony_ratio"] = 1.0
		dirty = true
	if not (gp.get("history") is Array):
		gp["history"] = []
		dirty = true
	return dirty


static func _ensure_annual_accum_defaults(rec: Dictionary) -> bool:
	var dirty: bool = false
	if not (rec.get("annual_accum") is Dictionary):
		rec["annual_accum"] = _default_annual_accum(int(rec.get("active_era_start_year", 1200)))
		return true
	var acc: Dictionary = rec["annual_accum"] as Dictionary
	var def: Dictionary = _default_annual_accum(int(rec.get("active_era_start_year", 1200)))
	for k in def:
		if not acc.has(k):
			acc[k] = def[k]
			dirty = true
	return dirty


static func _ensure_annual_series_defaults(rec: Dictionary) -> bool:
	var dirty: bool = false
	if not (rec.get("annual_series") is Dictionary):
		rec["annual_series"] = _default_annual_series()
		return true
	var ser: Dictionary = rec["annual_series"] as Dictionary
	var def: Dictionary = _default_annual_series()
	for k in def:
		if not (ser.get(k) is Array):
			ser[k] = []
			dirty = true
	return dirty


# --- Internal Helpers -------------------------------------------------------------


static func _alloc_seq(rec: Dictionary) -> int:
	var seq: int = maxi(1, int(rec.get("next_seq", 1)))
	rec["next_seq"] = seq + 1
	return seq


static func _recompute_next_seq(rec: Dictionary) -> int:
	var hi: int = 0
	for raw_e in Array(rec.get("eras", [])):
		if raw_e is Dictionary:
			hi = maxi(hi, int((raw_e as Dictionary).get("seq", 0)))
	for raw_w in Array(rec.get("wars", [])):
		if raw_w is Dictionary:
			hi = maxi(hi, int((raw_w as Dictionary).get("seq", 0)))
	var dyn: Variant = rec.get("dynasties", null)
	if dyn is Dictionary:
		for sid in (dyn as Dictionary):
			var arr: Variant = (dyn as Dictionary)[sid]
			if arr is Array:
				for raw_t in arr as Array:
					if raw_t is Dictionary:
						hi = maxi(hi, int((raw_t as Dictionary).get("seq", 0)))
	var arts: Variant = rec.get("artifacts", null)
	if arts is Dictionary:
		for iid in (arts as Dictionary):
			var a_v: Variant = (arts as Dictionary)[iid]
			if a_v is Dictionary:
				for raw_ev in Array((a_v as Dictionary).get("events", [])):
					if raw_ev is Dictionary:
						hi = maxi(hi, int((raw_ev as Dictionary).get("seq", 0)))
	return hi + 1


static func _set_milestone_flag(db: WorldDB, pid: String) -> void:
	if db == null or pid == "" or not db.has_record("people", pid):
		return
	if db.has_method(&"set_person_flag_raw"):
		db.call(&"set_person_flag_raw", pid, "has_ledger_or_biography_milestone", true)
		return
	var p: Dictionary = db.peek_record("people", pid)
	if not p.is_empty() and not bool(p.get("has_ledger_or_biography_milestone", false)):
		p["has_ledger_or_biography_milestone"] = true


static func _configured_max_provenance(gd: GameData) -> int:
	if gd != null and gd.registry != null and gd.registry.has_file(AGENCY_CONFIG_FILE):
		var cfg: Dictionary = gd.file(AGENCY_CONFIG_FILE)
		return clampi(int(cfg.get("max_provenance_per_item", MAX_PROVENANCE_PER_ITEM)), 8, 64)
	return MAX_PROVENANCE_PER_ITEM


static func _resolve_era_boundaries(gd: GameData, hist: Dictionary) -> Array:
	if gd != null and gd.registry != null and gd.registry.has_file(OBSERVER_CONFIG_FILE):
		var obs_cfg: Dictionary = gd.file(OBSERVER_CONFIG_FILE)
		var eb: Variant = obs_cfg.get("era_boundaries", null)
		if eb is Array and not (eb as Array).is_empty():
			return eb as Array
	var terr: Variant = hist.get("territory", null)
	if terr is Dictionary:
		var h_eras: Variant = (terr as Dictionary).get("eras", null)
		if h_eras is Array and not (h_eras as Array).is_empty():
			return h_eras as Array
	return DEFAULT_ERA_BOUNDARIES


static func _build_crosswalk(db: WorldDB) -> Dictionary:
	var sect_by_key: Dictionary = {}
	for raw_s in db.table_view("sects").values():
		if raw_s is Dictionary:
			var s: Dictionary = raw_s as Dictionary
			var sid: String = str(s.get("id", ""))
			var sk: String = str(s.get("key", "")).strip_edges()
			if sk != "" and sid != "":
				sect_by_key[sk] = sid
	var person_by_key: Dictionary = {}
	for raw_p in db.table_view("people").values():
		if raw_p is Dictionary:
			var p: Dictionary = raw_p as Dictionary
			var pid: String = str(p.get("id", ""))
			var ck: String = str(p.get("cast_key", p.get("key", ""))).strip_edges()
			if ck != "" and pid != "":
				person_by_key[ck] = pid
	var place_by_cid: Dictionary = {}
	var place_by_slot: Dictionary = {}
	var place_by_name: Dictionary = {}
	for raw_pl in db.table_view("places").values():
		if raw_pl is Dictionary:
			var pl: Dictionary = raw_pl as Dictionary
			var plid: String = str(pl.get("id", ""))
			if plid == "":
				continue
			if pl.has("continent_id"):
				place_by_cid[int(pl.get("continent_id", -1))] = plid
			var sl: String = str(pl.get("slot", "")).strip_edges()
			if sl != "" and not place_by_slot.has(sl):
				place_by_slot[sl] = plid
			var pln: String = str(pl.get("name", "")).strip_edges().to_lower()
			if pln != "" and not place_by_name.has(pln):
				place_by_name[pln] = plid
	var item_by_named: Dictionary = {}
	var item_by_name: Dictionary = {}
	for raw_it in db.table_view("items").values():
		if raw_it is Dictionary:
			var it: Dictionary = raw_it as Dictionary
			var nk: String = str(it.get("named", "")).strip_edges()
			if nk != "" and not item_by_named.has(nk):
				item_by_named[nk] = it
			var inm: String = str(it.get("name", "")).strip_edges().to_lower()
			if inm != "" and not item_by_name.has(inm):
				item_by_name[inm] = it
	var event_by_hist_id: Dictionary = {}
	for raw_ev in db.table_view("events").values():
		if raw_ev is Dictionary:
			var ev: Dictionary = raw_ev as Dictionary
			var evd: Variant = ev.get("data", null)
			if evd is Dictionary and bool((evd as Dictionary).get("authored", false)):
				var hid: String = str((evd as Dictionary).get("id", "")).strip_edges()
				if hid != "" and not event_by_hist_id.has(hid):
					event_by_hist_id[hid] = str(ev.get("id", ""))
	return {
		"sect_by_key": sect_by_key,
		"person_by_key": person_by_key,
		"place_by_cid": place_by_cid,
		"place_by_slot": place_by_slot,
		"place_by_name": place_by_name,
		"item_by_named": item_by_named,
		"item_by_name": item_by_name,
		"event_by_hist_id": event_by_hist_id,
	}


static func _map_history_item_action(ev_kind: String) -> String:
	match ev_kind:
		"item_made", "forge":
			return "forged"
		"item_found", "claim", "discovery":
			return "claimed"
		"item_passed", "grant", "gift":
			return "inherited"
		"item_taken", "raid":
			return "looted"
		"item_lost", "loss":
			return "lost"
		_:
			return "transferred"


static func _person_name(db: WorldDB, pid: String) -> String:
	if db == null or pid == "":
		return pid
	var rec: Dictionary = db.peek_record("people", pid)
	return str(rec.get("name", pid)) if not rec.is_empty() else pid


static func _sect_name(db: WorldDB, sid: String) -> String:
	if db == null or sid == "":
		return sid
	var rec: Dictionary = db.peek_record("sects", sid)
	return str(rec.get("name", sid)) if not rec.is_empty() else sid


static func _place_name(db: WorldDB, plid: String) -> String:
	if db == null or plid == "":
		return plid
	var rec: Dictionary = db.peek_record("places", plid)
	return str(rec.get("name", plid)) if not rec.is_empty() else plid


static func _default_war_name(aname: String, dname: String, ordinal: int) -> String:
	var a_lbl: String = aname if aname != "" else "Unknown"
	var d_lbl: String = dname if dname != "" else "Unknown"
	if ordinal <= 1:
		return "%s – %s War" % [a_lbl, d_lbl]
	return "%s – %s War #%d" % [a_lbl, d_lbl, ordinal]


static func _str_array(raw: Variant) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	var seen: Dictionary = {}
	for v in raw as Array:
		var s: String = str(v).strip_edges()
		if s != "" and not seen.has(s):
			seen[s] = true
			out.append(s)
	return out


static func _append_unique_variant(dst: Array, item: Variant) -> void:
	if item == null:
		return
	var copy_v: Variant = (item as Dictionary).duplicate(true) if item is Dictionary else (
		(item as Array).duplicate(true) if item is Array else item
	)
	var key_s: String = JSON.stringify(copy_v) if (copy_v is Dictionary or copy_v is Array) else str(copy_v)
	for existing in dst:
		var ex_s: String = JSON.stringify(existing) if (existing is Dictionary or existing is Array) else str(existing)
		if ex_s == key_s:
			return
	dst.append(copy_v)


static func _enrich_archived_names(
	db: WorldDB, archived: Dictionary, people: Array, sects: Array, places: Array
) -> void:
	if db == null:
		return
	for pid_v in people:
		var pid: String = str(pid_v).strip_edges()
		if pid != "" and not archived.has(pid) and db.has_record("people", pid):
			archived[pid] = _person_name(db, pid)
	for sid_v in sects:
		var sid: String = str(sid_v).strip_edges()
		if sid != "" and not archived.has(sid) and db.has_record("sects", sid):
			archived[sid] = _sect_name(db, sid)
	for plid_v in places:
		var plid: String = str(plid_v).strip_edges()
		if plid != "" and not archived.has(plid) and db.has_record("places", plid):
			archived[plid] = _place_name(db, plid)
