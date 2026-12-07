class_name DebugConsoleOps
extends RefCounted
## Gameplay-layer helper for [DebugConsole] so UI code never accesses
## non-allowlisted [GameSession] internals directly (ADR-0006 Decision 4).

const _EventStore := preload("res://src/gameplay/events/event_store.gd")


## Returns [param fallback] if non-null, otherwise [member GameSession.gd].
static func session_data(s: GameSession, fallback: GameData) -> GameData:
	if fallback != null:
		return fallback
	return s.gd if s != null else null


## Returns true when [param s] has an active [member GameSession.player].
static func has_player(s: GameSession) -> bool:
	return s != null and s.player != null


## Returns lightweight player summary fields for debug HUD/showcase DTOs.
static func player_status(s: GameSession) -> Dictionary:
	if s == null or s.player == null:
		return {"has_player": false}
	var p: Character = s.player
	var rlbl: String = ""
	if s.gd != null:
		rlbl = str(GameQuery.player(s).get("realm_label", ""))
	return {
		"has_player": true,
		"name": p.name,
		"realm_label": rlbl,
		"linh_thach": p.linh_thach,
		"realm_index": p.realm_index,
		"stage": p.stage,
	}


## Formats the `state` command summary lines for [param s].
static func state_lines(s: GameSession, gd: GameData) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "error": "No active GameSession or player."}
	var p: Character = s.player
	var sh: StatSheet = s.sheet()
	var life: float = CultivationRules.lifespan(p, gd, sh).total if gd != null else 100.0
	var here_d: Dictionary = GameQuery.here(s)
	var place_name: String = str(here_d.get("name", p.location_id))
	var reg_name: String = str(here_d.get("region_name", ""))
	var realm_lbl: String = (
		str(GameQuery.player(s).get("realm_label", ""))
		if (gd != null and s.gd != null)
		else (gd.realm_label(p.realm_index, p.stage) if gd != null else ("Realm %d" % p.realm_index))
	)

	var arts_list: PackedStringArray = PackedStringArray()
	var wards_list: PackedStringArray = PackedStringArray()
	if gd != null and s.db != null:
		var errs: Array = []
		var prof: FighterProfile = FighterCompiler.compile(p, gd, s.db, sh, [], errs)
		if prof != null:
			for a in prof.arts:
				arts_list.append(str(a.id))
			for w in prof.wards:
				wards_list.append(str(w.id))

	var beast_names: PackedStringArray = PackedStringArray()
	for bid in p.beasts:
		var brec: Dictionary = s.db.peek_record("people", str(bid)) if s.db != null else {}
		beast_names.append(str(brec.get("name", str(bid))))
	for col in p.insect_colonies:
		if col is Dictionary:
			beast_names.append(str((col as Dictionary).get("name", (col as Dictionary).get("species_id", "swarm"))))

	var lines: Array[String] = [
		"Player: %s (%s) · %s (L%d) · Age %.1f/%.0f · Vitality %d%%" % [
			p.name,
			p.id,
			realm_lbl,
			p.level,
			p.age,
			life,
			int(round(p.vitality * 100.0)),
		],
		"Resources: %d linh thạch · Đan độc %.0f · Tâm ma %.0f · Tu vi %.0f/%.0f" % [
			p.linh_thach,
			p.dan_doc,
			p.tam_ma,
			p.tu_vi,
			CultivationRules.level_requirement(p, gd) if gd != null else 0.0,
		],
		"Location: %s (%s)%s" % [
			place_name,
			p.location_id,
			(" · Region: " + reg_name) if reg_name != "" else "",
		],
		"Equipped Arts (%d): %s" % [arts_list.size(), ", ".join(arts_list) if not arts_list.is_empty() else "none"],
		"Active Wards (%d): %s" % [wards_list.size(), ", ".join(wards_list) if not wards_list.is_empty() else "none"],
		"Companions (%d): %s" % [beast_names.size(), ", ".join(beast_names) if not beast_names.is_empty() else "none"],
		"Clock: %s (season #%d) · Cheated: %s" % [s.clock_label(), s.season_index(), str(s.cheated)],
	]
	return {"ok": true, "lines": lines}


## Triggers an event template or story by [param ev_id] on [param s].
static func trigger_event_or_story(s: GameSession, ev_id: String) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "error": "No active GameSession."}
	if s.templates == null or s.validator == null:
		return {"ok": false, "error": "Event services unavailable on session."}
	var ctx: Dictionary = s.event_context()
	var dbg_rng := RandomNumberGenerator.new()
	dbg_rng.seed = RngUtils.stable_hash("debug_event:%s:%d" % [ev_id, s.season_index()])

	# 1. Check Story ID first
	var st_def: Dictionary = s.templates.get_story(ev_id)
	if not st_def.is_empty():
		var stages: Array = Array(st_def.get("stages", []))
		var first_ev_id: String = ""
		if not stages.is_empty() and stages[0] is Dictionary:
			var st0: Dictionary = stages[0] as Dictionary
			first_ev_id = str(st0.get("event_id", st0.get("id", "")))
		var story_rec: Dictionary = {}
		if s.event_engine != null:
			var started: Dictionary = s.event_engine.start_story(
				ev_id, s.player.id, {}, s.year, s.season, false, -1, s.player, s.sheet()
			)
			if bool(started.get("ok", false)) and started.get("story") is Dictionary:
				story_rec = started.story as Dictionary
		if first_ev_id != "":
			var st_tpl: Dictionary = s.templates.get_template(first_ev_id)
			if not st_tpl.is_empty():
				var filled_st: Dictionary = _fill_and_normalize(s, st_tpl, ctx, dbg_rng, story_rec)
				if not filled_st.is_empty():
					s.pending_event = filled_st
					s.pending_meta = {"source": "debug_console", "warnings": [], "llm_error": ""}
					s.cheated = true
					s.sync_player()
					return {"ok": true, "kind": "story", "title": str(filled_st.get("title", st_def.get("name", ev_id)))}
		return {"ok": false, "error": "Story '%s' could not materialize its opening event ('%s')." % [ev_id, first_ev_id]}

	# 2. Check Event Template ID
	var tpl: Dictionary = s.templates.get_template(ev_id)
	if tpl.is_empty():
		return {"ok": false, "error": "No event template or story found with id '%s'. Use `event list [query]`." % ev_id}
	var norm_ev: Dictionary = _fill_and_normalize(s, tpl, ctx, dbg_rng, {})
	if norm_ev.is_empty():
		return {"ok": false, "error": "Failed to materialize event template '%s'." % ev_id}
	s.pending_event = norm_ev
	s.pending_meta = {"source": "debug_console", "warnings": [], "llm_error": ""}
	s.cheated = true
	s.sync_player()
	return {"ok": true, "kind": "event", "title": str(norm_ev.get("title", ev_id))}


static func _fill_and_normalize(
	s: GameSession, tpl: Dictionary, ctx: Dictionary, rng: RandomNumberGenerator, story_rec: Dictionary
) -> Dictionary:
	var npc_id: String = s.templates.bind_other_scope(tpl, ctx, rng, str(ctx.get("bound_npc_id", "")))
	if npc_id == "!":
		npc_id = ""
	var npc_rec: Dictionary = s.db.peek_record("people", npc_id) if (s.db != null and npc_id != "") else {}
	var env: Dictionary = s.templates.env_from_ctx(ctx, npc_rec, story_rec)
	var raw_ev: Dictionary = s.templates.fill_template(tpl, ctx, npc_id, rng, {}, story_rec, env)
	if raw_ev.is_empty():
		return {}
	var bound_env: Dictionary = s.templates.env_for_filled(ctx, raw_ev, env)
	var norm: Dictionary = s.validator.normalize(
		raw_ev, ctx, rng, str(raw_ev.get("source", "debug_console")),
		{"chain_id": str(story_rec.get("chain_id", "")), "env": bound_env}
	)
	if bool(norm.get("ok", false)) and norm.get("event") is Dictionary:
		return (norm.event as Dictionary).duplicate(true)
	return raw_ev


## Picks a living NPC id matching [param query] (or `"random"`).
static func pick_npc_id(s: GameSession, query: String) -> String:
	if s == null or s.db == null or s.player == null:
		return ""
	var q: String = query.strip_edges()
	var ql: String = q.to_lower()
	if ql == "" or ql == "random":
		var local_people: Array = GameQuery.people_at(s, s.player.location_id)
		if not local_people.is_empty():
			return str(Dictionary(local_people[0]).get("id", ""))
		for raw_p in s.db.living_raw():
			if raw_p is Dictionary:
				var pd: Dictionary = raw_p as Dictionary
				if bool(pd.get("alive", true)) and not bool(pd.get("is_player", false)) and not bool(pd.get("is_beast", false)):
					return str(pd.get("id", ""))
		return ""
	var exact: Dictionary = s.db.peek_record("people", q)
	if not exact.is_empty() and bool(exact.get("alive", true)) and not bool(exact.get("is_player", false)):
		return str(exact.get("id", ""))
	for raw_p in s.db.living_raw():
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			if not bool(pd.get("alive", true)) or bool(pd.get("is_player", false)):
				continue
			if str(pd.get("id", "")).to_lower() == ql or str(pd.get("name", "")).to_lower().contains(ql):
				return str(pd.get("id", ""))
	return ""


## Updates the player's cultivation realm and stage on [param s].
static func set_realm(s: GameSession, gd: GameData, realm_idx: int, stage: int) -> Dictionary:
	if s == null or s.player == null or gd == null:
		return {"ok": false, "error": "No active GameSession."}
	var p: Character = s.player
	var old_lbl: String = gd.realm_label(p.realm_index, p.stage)
	var old_peak: int = p.level_peak
	var new_level: int = Ladder.stage_first_level(gd, realm_idx, stage)
	p.realm_index = realm_idx
	p.stage = stage
	p.level = new_level
	if new_level > p.level_peak:
		var pts_before: int = Ladder.points_total(gd, old_peak)
		var pts_after: int = Ladder.points_total(gd, new_level)
		p.tree_points += maxi(0, pts_after - pts_before)
		p.level_peak = new_level
	p.tu_vi = 0.0
	p.bare_attempts = 0
	p.failed_pills = 0
	p.talisman_used = false
	s.cheated = true
	s.sync_player()
	return {"ok": true, "old_lbl": old_lbl, "new_lbl": gd.realm_label(p.realm_index, p.stage), "level": p.level}


## Sets or adds spirit stones (linh thạch) for the player on [param s].
static func set_stones(s: GameSession, val: int, is_delta: bool) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "error": "No active GameSession."}
	var prev: int = s.player.linh_thach
	if is_delta:
		s.player.linh_thach = maxi(0, prev + val)
	else:
		s.player.linh_thach = maxi(0, val)
	s.cheated = true
	s.sync_player()
	return {"ok": true, "prev": prev, "cur": s.player.linh_thach}


## Restores the player's vitality, poisons, demons, sealing exhaustion, and lifespan if near expiry.
static func heal_player(s: GameSession, gd: GameData) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "error": "No active GameSession."}
	var p: Character = s.player
	p.vitality = 1.0
	p.dan_doc = 0.0
	p.tam_ma = 0.0
	p.sealing_exhaustion_seasons = 0
	var life_max: float = CultivationRules.lifespan(p, gd, s.sheet()).total if gd != null else 100.0
	if life_max > 0.0 and (life_max - p.age) < life_max * 0.25:
		p.lifespan_bonus += ceilf(life_max * 0.5)
		life_max = CultivationRules.lifespan(p, gd, s.sheet()).total if gd != null else life_max
	s.cheated = true
	s.sync_player()
	return {"ok": true, "name": p.name, "age": p.age, "life_max": life_max}


## Lists places matching [param query] from [param s]'s database.
static func list_places(s: GameSession, query: String, max_rows: int) -> Dictionary:
	if s == null or s.player == null or s.db == null:
		return {"ok": false, "error": "No active GameSession."}
	var places: Array = s.db.all("places")
	var reg_names: Dictionary = {}
	for reg in s.db.all("regions"):
		reg_names[str(reg.get("id", ""))] = str(reg.get("name", ""))
	var rows_out: Array[String] = []
	for raw_p in places:
		if not (raw_p is Dictionary):
			continue
		var pl: Dictionary = raw_p as Dictionary
		var pid: String = str(pl.get("id", ""))
		var pname: String = str(pl.get("name", ""))
		var rname: String = str(reg_names.get(str(pl.get("region_id", "")), ""))
		var cid_s: String = str(pl.get("continent_id", ""))
		if query == "" or pid.to_lower().contains(query) or pname.to_lower().contains(query) or rname.to_lower().contains(query) or cid_s == query:
			rows_out.append("  %-8s %-26s [%s]" % [pid, pname, rname])
	if rows_out.is_empty():
		return {"ok": true, "empty": true, "query": query}
	var shown: Array[String] = rows_out.slice(0, mini(rows_out.size(), max_rows))
	return {"ok": true, "empty": false, "total": rows_out.size(), "shown": shown}


## Teleports the player on [param s] to a place or province matching [param target].
static func teleport_player(s: GameSession, target: String) -> Dictionary:
	if s == null or s.player == null or s.db == null:
		return {"ok": false, "error": "No active GameSession."}
	var dest: Dictionary = _resolve_place_or_province(s, target)
	if dest.is_empty():
		return {"ok": false, "error": "No place or province matched '%s'. Use `tp list [query]`." % target}
	var dest_id: String = str(dest.get("id", ""))
	var dest_name: String = str(dest.get("name", dest_id))
	s.player.location_id = dest_id
	if not s.player.visited.has(dest_id):
		s.player.visited.append(dest_id)
	if s.knowledge != null:
		s.knowledge.places[dest_id] = true
		s.knowledge.signposts(s.db, dest_id)
	s.cheated = true
	s.sync_player()
	return {"ok": true, "dest_id": dest_id, "dest_name": dest_name}


static func _resolve_place_or_province(s: GameSession, target: String) -> Dictionary:
	var exact: Dictionary = s.db.peek_record("places", target)
	if not exact.is_empty():
		return exact
	var tl: String = target.to_lower()
	var prov_num: int = -1
	if tl.begins_with("p") and tl.substr(1).is_valid_int():
		prov_num = tl.substr(1).to_int()
	elif tl.is_valid_int():
		prov_num = tl.to_int()
	if prov_num >= 0:
		for raw_p in s.db.all("places"):
			if raw_p is Dictionary and int((raw_p as Dictionary).get("continent_id", -1)) == prov_num:
				return raw_p as Dictionary
		var pv: Dictionary = GameQuery.province(s, prov_num)
		if not pv.is_empty():
			var pids: Dictionary = Dictionary(pv.get("place_ids", {}))
			if not pids.is_empty():
				var first_pid: String = str(pids.values()[0])
				var pl_rec: Dictionary = s.db.peek_record("places", first_pid)
				if not pl_rec.is_empty():
					return pl_rec
	for raw_p in s.db.all("places"):
		if raw_p is Dictionary:
			var pl: Dictionary = raw_p as Dictionary
			if str(pl.get("name", "")).to_lower().contains(tl):
				return pl
	return {}


## Executes `flag` subcommands (`list`, `get`, `set`, `clear`) on [param s].
static func flag_op(
	s: GameSession, sub: String, raw_key: String, parsed_val: Variant, max_rows: int
) -> Dictionary:
	if s == null or s.player == null or s.db == null:
		return {"ok": false, "error": "No active GameSession."}
	var now_s: int = s.season_index()
	match sub:
		"list":
			var lines: Array[String] = []
			var recs: Array = _EventStore._all_recs(s.db, _EventStore.TABLE_FLAGS)
			for raw_r in recs:
				if raw_r is Dictionary:
					var rd: Dictionary = raw_r as Dictionary
					if str(rd.get("kind", "")) == "flag":
						var exp: int = int(rd.get("expires_season", -1))
						if exp < 0 or now_s < exp:
							lines.append("  %s:%s = %s" % [str(rd.get("scope_id", "world")), str(rd.get("name", "")), str(rd.get("value", true))])
			for ik in s.player.interaction_flags.keys():
				lines.append("  player_interaction:%s = %s" % [str(ik), str(s.player.interaction_flags[ik])])
			return {"ok": true, "kind": "info", "lines": lines.slice(0, mini(lines.size(), max_rows)), "total": lines.size()}
		"get":
			var parsed: Dictionary = _parse_flag_key(s, raw_key)
			var scope_id: String = str(parsed.scope_id)
			var fname: String = str(parsed.name)
			var found: bool = _EventStore.has_flag(s.db, scope_id, fname, now_s)
			var val: Variant = _EventStore.get_flag(s.db, scope_id, fname, now_s, null)
			if not found and not bool(parsed.explicit_scope):
				found = _EventStore.has_flag(s.db, "world", fname, now_s)
				if found:
					scope_id = "world"
					val = _EventStore.get_flag(s.db, "world", fname, now_s, null)
			return {"ok": true, "kind": "info", "found": found, "scope_id": scope_id, "name": fname, "val": val}
		"set":
			var parsed_s: Dictionary = _parse_flag_key(s, raw_key)
			_EventStore.set_flag(s.db, str(parsed_s.scope_id), str(parsed_s.name), -1, parsed_val)
			s.cheated = true
			s.sync_player()
			return {"ok": true, "kind": "ok", "scope_id": str(parsed_s.scope_id), "name": str(parsed_s.name), "val": parsed_val}
		"clear":
			var parsed_c: Dictionary = _parse_flag_key(s, raw_key)
			_EventStore.clear_flag(s.db, str(parsed_c.scope_id), str(parsed_c.name))
			if not bool(parsed_c.explicit_scope):
				_EventStore.clear_flag(s.db, "world", str(parsed_c.name))
				s.player.interaction_flags.erase(str(parsed_c.name))
			s.sync_player()
			return {"ok": true, "kind": "ok"}
	return {"ok": false, "error": "Unknown flag subcommand '%s'. Use list, get, set, or clear." % sub}


static func _parse_flag_key(s: GameSession, raw_key: String) -> Dictionary:
	var colon: int = raw_key.find(":")
	if colon > 0:
		var sc: String = raw_key.substr(0, colon).strip_edges()
		var nm: String = raw_key.substr(colon + 1).strip_edges()
		if sc == "player":
			sc = s.player.id
		return {"scope_id": sc, "name": nm, "explicit_scope": true}
	return {"scope_id": s.player.id, "name": raw_key.strip_edges(), "explicit_scope": false}


## Spawns [param count] copies of [param item_id] into the player's inventory on [param s].
static func spawn_item(s: GameSession, gd: GameData, item_id: String, count: int) -> Dictionary:
	if s == null or s.player == null or s.db == null or s.items == null:
		return {"ok": false, "error": "No active GameSession."}
	var created: Dictionary = _spawn_item_raw(s, gd, item_id, count)
	if created.is_empty():
		return {"ok": false, "error": "Unknown item '%s'. Use `give_item list [query]`." % item_id}
	s.cheated = true
	s.sync_player()
	return {"ok": true, "name": str(created.get("name", item_id))}


static func _spawn_item_raw(s: GameSession, gd: GameData, item_id: String, count: int) -> Dictionary:
	var pid: String = s.player.id
	if not gd.herb(item_id).is_empty():
		var hdef: Dictionary = gd.herb(item_id)
		var age: float = maxf(1.0, float(hdef.get("mature_years", 10.0)))
		var last_h: Dictionary = {}
		for _i in count:
			var h: Dictionary = s.items.herb(item_id, age)
			h["owner_id"] = pid
			s.db.add("items", h)
			last_h = h
		return last_h
	if not gd.recipe(item_id).is_empty():
		var p: Dictionary = s.items.pill(item_id, 2, count)
		p["owner_id"] = pid
		s.db.add("items", p)
		return p
	if not gd.material(item_id).is_empty():
		var m: Dictionary = s.items.material(item_id, count)
		m["owner_id"] = pid
		s.db.add("items", m)
		return m
	if not gd.treasure(item_id).is_empty():
		var last_tr: Dictionary = {}
		for _i in count:
			var tr: Dictionary = s.items.treasure(item_id, {"owner_id": pid})
			tr["owner_id"] = pid
			s.db.add("items", tr)
			last_tr = tr
		return last_tr
	if not Talismans.def_of(gd, item_id).is_empty():
		var tl: Dictionary = s.items.talisman(item_id, count, s.player.realm_index)
		tl["owner_id"] = pid
		s.db.add("items", tl)
		return tl
	if not gd.named_item(item_id).is_empty():
		var last_a: Dictionary = {}
		for _i in count:
			var na: Dictionary = s.items.named_artifact(item_id, s.player.realm_index, null, s.year)
			if na.is_empty():
				return {}
			na["owner_id"] = pid
			s.db.add("items", na)
			last_a = na
		return last_a
	return {}


## Picks a valid continent art id for showcase fight backgrounds.
static func pick_showcase_place_cid(s: GameSession) -> int:
	if s != null and s.player != null:
		var here_d: Dictionary = GameQuery.here(s)
		var cid: int = int(here_d.get("continent_id", -1))
		if cid > 0 and ResourceLoader.exists("res://assets/art/places/%d.webp" % cid):
			return cid
	for cand in [1, 10, 100]:
		if ResourceLoader.exists("res://assets/art/places/%d.webp" % cand):
			return cand
	return 1
