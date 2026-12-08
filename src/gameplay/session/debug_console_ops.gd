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


## Adds (or subtracts, clamped to `>= 0`) Đạo Đồ points ([member Character.tree_points]) for the player on [param s].
## Also reports current Cluster Mastery budget (realm-derived; use `realm <1..5>` to unlock more mastery slots).
static func add_dao_points(s: GameSession, delta: int) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "error": "No active GameSession."}
	var p: Character = s.player
	var before: int = p.tree_points
	var after: int = maxi(0, before + delta)
	p.tree_points = after
	s.cheated = true
	s.sync_player()
	var mastery_budget: int = DaoDoMastery.points_total(p, s.gd) if s.gd != null else 0
	var mastery_spent: int = DaoDoMastery.points_spent(p)
	var mastery_available: int = DaoDoMastery.points_unspent(p, s.gd) if s.gd != null else 0
	var msg: String = (
		"Đạo Đồ points: %d -> %d (available: %d). Mastery budget: %d/%d unspent (realm-derived; use `realm <1..5>` for more)."
		% [before, after, after, mastery_available, mastery_budget]
	)
	return {
		"ok": true,
		"message": msg,
		"before": before,
		"after": after,
		"available": after,
		"mastery_budget": mastery_budget,
		"mastery_spent": mastery_spent,
		"mastery_available": mastery_available,
	}


## Adds (or subtracts, clamped so total >= spent and bonus_mastery_points >= 0) bonus Cluster Mastery
## points ([member Character.bonus_mastery_points]) for the player on [param s].
static func add_mastery_points(s: GameSession, delta: int) -> Dictionary:
	if s == null or s.player == null:
		return {"ok": false, "error": "No active GameSession."}
	var p: Character = s.player
	var before: int = maxi(0, p.bonus_mastery_points)
	var spent: int = DaoDoMastery.points_spent(p)
	var budget_before: int = DaoDoMastery.points_total(p, s.gd) if s.gd != null else before
	var base_budget: int = maxi(0, budget_before - before)
	var min_bonus: int = maxi(0, spent - base_budget)
	var after: int = maxi(min_bonus, before + delta)
	p.bonus_mastery_points = after
	s.cheated = true
	s.sync_player()
	var budget: int = DaoDoMastery.points_total(p, s.gd) if s.gd != null else after
	var available: int = DaoDoMastery.points_unspent(p, s.gd) if s.gd != null else maxi(0, budget - spent)
	var msg: String = (
		"Cluster Mastery bonus: %d -> %d (budget: %d, spent: %d, available: %d)."
		% [before, after, budget, spent, available]
	)
	return {
		"ok": true,
		"message": msg,
		"before": before,
		"after": after,
		"budget": budget,
		"spent": spent,
		"available": available,
	}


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


## Returns the catalog of all Act XI Heavenly Tribulation bosses for `fight tribulation list`.
static func list_tribulation_bosses(s: GameSession, fallback_gd: GameData = null) -> Dictionary:
	var gd: GameData = session_data(s, fallback_gd)
	if gd == null or gd.registry == null:
		return {"ok": false, "error": "GameData unavailable."}
	var raw_bosses: Array = Array(gd.file(TribulationRules.BOSSES_FILE).get("bosses", []))
	var bosses: Array[Dictionary] = []
	var ids: PackedStringArray = PackedStringArray()
	var lines: Array[String] = []
	for raw_b in raw_bosses:
		if not (raw_b is Dictionary):
			continue
		var bd: Dictionary = raw_b as Dictionary
		var bid: String = str(bd.get("id", ""))
		if bid == "":
			continue
		var bname: String = str(bd.get("name", bid))
		var steps: Array = Array(bd.get("steps", []))
		var step_str: String = ", ".join(steps.map(func(x): return str(x))) if not steps.is_empty() else "nguyen_anh_to_hoa_than"
		var mkind: String = str(bd.get("main_kind", ""))
		bosses.append({"id": bid, "name": bname, "steps": steps, "main_kind": mkind})
		ids.append(bid)
		lines.append("  %2d. %-24s %-22s [%s · %s]" % [bosses.size(), bid, bname, step_str, mkind])
	if bosses.is_empty():
		return {"ok": false, "error": "No Heavenly Tribulation bosses found in tribulation_bosses.json."}
	return {"ok": true, "bosses": bosses, "ids": ids, "lines": lines}


## Returns all Heavenly Tribulation boss IDs for console Tab autocomplete.
static func tribulation_boss_ids(s: GameSession, fallback_gd: GameData = null) -> PackedStringArray:
	var res: Dictionary = list_tribulation_bosses(s, fallback_gd)
	if not bool(res.get("ok", false)):
		return PackedStringArray()
	return res.get("ids", PackedStringArray())


## Builds a real playable Heavenly Tribulation fight DTO against an Act XI boss matching
## [param boss_query] (`"random"`, empty, or exact/prefix/substring match on `id` or `name`).
## Supports an optional `p2` / `phase2` token to start the boss directly in Phase 2 (manifested avatar).
static func build_tribulation_fight(
	s: GameSession, boss_query: String = "random", fallback_gd: GameData = null
) -> Dictionary:
	var gd: GameData = session_data(s, fallback_gd)
	if gd == null or gd.registry == null:
		return {"ok": false, "error": "GameData unavailable."}
	var start_phase: int = 1
	var q_parts: PackedStringArray = PackedStringArray()
	for raw_tok in boss_query.strip_edges().split(" ", false):
		var tl: String = raw_tok.strip_edges().to_lower()
		if tl == "p2" or tl == "phase2" or tl == "phase=2":
			start_phase = 2
		elif tl == "p1" or tl == "phase1" or tl == "phase=1":
			start_phase = 1
		else:
			q_parts.append(raw_tok.strip_edges())
	var clean_query: String = " ".join(q_parts) if not q_parts.is_empty() else "random"
	var raw_bosses: Array = Array(gd.file(TribulationRules.BOSSES_FILE).get("bosses", []))
	var boss_rec: Dictionary = _resolve_tribulation_boss(raw_bosses, clean_query)
	if boss_rec.is_empty():
		var q_clean: String = clean_query.strip_edges()
		if q_clean == "" or q_clean.to_lower() == "random":
			return {"ok": false, "error": "No Heavenly Tribulation bosses available."}
		return {"ok": false, "error": "No tribulation boss matched '%s'. Use `fight tribulation list`." % q_clean}

	var boss_id: String = str(boss_rec.get("id", ""))
	var boss_name: String = str(boss_rec.get("name", boss_id))
	var steps: Array = Array(boss_rec.get("steps", []))
	var step_id: String = str(steps[0]) if not steps.is_empty() else "nguyen_anh_to_hoa_than"
	var step: Dictionary = TribulationRules.step_by_id(gd, step_id)
	var is_step1: bool = (step_id == "ket_dan_to_nguyen_anh")
	var from_realm_id: String = str(step.get("from_realm", "ket_dan" if is_step1 else "nguyen_anh"))
	var to_realm_id: String = str(step.get("to_realm", "nguyen_anh" if is_step1 else "hoa_than"))
	var player_realm_idx: int = maxi(0, gd.realm_index(from_realm_id))
	var dest_realm_idx: int = maxi(0, gd.realm_index(to_realm_id))
	var stage_peak: int = maxi(0, gd.stage_count(player_realm_idx) - 1)

	var a_errs: Array = []
	var a_build: Dictionary = _tribulation_cultivator_build(gd, player_realm_idx, is_step1)
	var a_prof: FighterProfile = FighterCompiler.from_build_file(a_build, gd, [], a_errs)
	if a_prof == null:
		return {"ok": false, "error": "Failed to compile cultivator profile: %s" % "; ".join(a_errs)}

	var b_errs: Array = []
	var m_eff: float = float(boss_rec.get("boss_pool_mult", 1.0))
	var b_prof: FighterProfile = TribulationRunner.compile_boss(boss_rec, dest_realm_idx, m_eff, gd, b_errs)
	if b_prof == null:
		return {"ok": false, "error": "Failed to compile tribulation boss '%s': %s" % [boss_id, "; ".join(b_errs)]}

	var req := FightRequest.new()
	req.a = a_prof
	req.b = b_prof
	req.situation = FightRequest.Situation.FORESEEN
	req.ground_tags = [&"tribulation"]
	req.no_heal = true
	req.fight_seed = RngUtils.stable_hash("debug_tribulation:%s:%d" % [boss_id, s.season_index() if s != null else 0])
	req.log_enabled = true

	var service := CombatService.new(CombatConstants.from_game_data(gd))
	var res: FightResult = service.resolve(req)
	if res == null:
		return {"ok": false, "error": "Combat failed for boss '%s': %s" % [boss_id, "; ".join(service.errors)]}

	var rows: Array = []
	for row in res.log_rows:
		rows.append({
			"kind": FightLogRow.Kind.keys()[row.kind].to_lower(),
			"t_ms": row.t_ms,
			"side": row.side,
			"other": row.other,
			"art": str(row.art_id),
			"hit_kind": str(row.hit_kind),
			"values": Array(row.values),
		})

	var has_p: bool = has_player(s)
	var p_name: String = s.player.name if has_p else "Thanh Huyền Kiếm Tôn"
	var p_portrait: Dictionary = Dictionary(GameQuery.player(s).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = {"sex": "m", "look": "prime", "dress": "loose", "tier": "high", "id": "debug_trib_cultivator"}
	var p_realm_lbl: String = gd.realm_label(player_realm_idx, stage_peak)
	var reg_id: String = str(GameQuery.here(s).get("region_id", "")) if has_p else ""

	var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var a_art_ids: Array[String] = []
	for ap in a_prof.arts:
		a_art_ids.append(str(ap.id))
	var a_diagram: Dictionary = _tribulation_diagram("Seven Stars Array", "Thất Tinh Trận", a_art_ids, lib_arts)
	var side_a: Dictionary = _serialize_tribulation_side(
		a_prof,
		gd,
		p_name,
		p_realm_lbl,
		"Kim · Hỏa · Lôi",
		"Triple Root",
		p_portrait,
		a_diagram,
		["Seven Stars Array · 100%"]
	)

	var b_purity: Dictionary = Dictionary(Dictionary(boss_rec.get("build", {})).get("purity", {}))
	var b_el_parts: PackedStringArray = PackedStringArray()
	for ek in b_purity.keys():
		b_el_parts.append(gd.element_label(str(ek)))
	var b_roots: String = " · ".join(b_el_parts) if not b_el_parts.is_empty() else "Lôi"
	var b_portrait: Dictionary = {"tribulation": boss_id, "phase": start_phase}
	if start_phase >= 2:
		b_portrait["min_phase"] = 2
	var side_b: Dictionary = _serialize_tribulation_side(
		b_prof,
		gd,
		boss_name,
		"Thiên Kiếp · Tầng 1/3",
		b_roots,
		"Thiên Kiếp",
		b_portrait,
		{},
		[]
	)

	return {
		"ok": true,
		"debug_showcase": true,
		"boss_id": boss_id,
		"boss_name": boss_name,
		"step_id": step_id,
		"step_name": str(step.get("name", step_id)),
		"is_tribulation": true,
		"tribulation_wave": 1,
		"tribulation_wave_count": 3,
		"tribulation_phase": start_phase,
		"winner": res.win_code(),
		"ending": FightResult.Ending.keys()[res.ending].to_lower(),
		"seconds": res.seconds,
		"engine_rules": GameQuery.combat_engine_rules(gd),
		"place_continent_id": pick_showcase_place_cid(s),
		"region_id": reg_id,
		"a": side_a,
		"b": side_b,
		"rows": rows,
	}


static func _resolve_tribulation_boss(raw_bosses: Array, boss_query: String) -> Dictionary:
	var pool: Array[Dictionary] = []
	for raw_b in raw_bosses:
		if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) != "":
			pool.append(raw_b as Dictionary)
	if pool.is_empty():
		return {}
	var q: String = boss_query.strip_edges()
	var ql: String = q.to_lower()
	if ql == "" or ql == "random":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		return pool[rng.randi_range(0, pool.size() - 1)]
	for bd in pool:
		if str(bd.get("id", "")).to_lower() == ql:
			return bd
	for bd in pool:
		if str(bd.get("id", "")).to_lower().begins_with(ql):
			return bd
	for bd in pool:
		if str(bd.get("id", "")).to_lower().contains(ql):
			return bd
	for bd in pool:
		if str(bd.get("name", "")).to_lower().contains(ql):
			return bd
	return {}


static func _tribulation_cultivator_build(gd: GameData, realm_idx: int, is_step1: bool) -> Dictionary:
	var stage_peak: int = maxi(0, gd.stage_count(realm_idx) - 1)
	var sm: float = Ladder.stage_mult(gd, stage_peak)
	return {
		"name": "Debug_KetDan_Peak" if is_step1 else "Debug_NguyenAnh_Peak",
		"realm": realm_idx,
		"stage_mult": sm,
		"layers": [420, 180, 95, 55, 18] if is_step1 else [500, 220, 115, 65, 22],
		"n_body": 1.15 if is_step1 else 1.12,
		"n_qi": 1.25 if is_step1 else 1.22,
		"ward": {"ws_base": 240.0 if is_step1 else 290.0, "block": 28.0 if is_step1 else 30.0},
		"body": {
			"block": 20.0 if is_step1 else 22.0,
			"resistance": 36.0 if is_step1 else 40.0,
			"shield": 0.30 if is_step1 else 0.32,
			"layers": [50, 30, 0, 0] if is_step1 else [60, 40, 0, 0],
		},
		"purity": {"metal": 70.0, "fire": 70.0, "thunder": 65.0},
		"divine_sense": 3.5 if is_step1 else 4.0,
		"life": {"dao_tam": 78.0, "than_hon": 75.0 if is_step1 else 80.0, "can_cot": 70.0 if is_step1 else 75.0},
		"modifiers": [
			{"key": "khi_huyet_pct", "value": 80.0 if is_step1 else 110.0},
			{"key": "linh_luc_pct", "value": 80.0 if is_step1 else 120.0},
			{"key": "defense_pct", "value": 60.0 if is_step1 else 80.0},
			{"key": "soul_res_pct", "value": 40.0 if is_step1 else 42.0},
			{"key": "resist_pct", "value": 36.0 if is_step1 else 42.0},
			{"key": "crit_chance_pct", "value": 10.0},
			{"key": "resist_pen_pct", "value": 12.0 if is_step1 else 16.0},
		],
		"items": ["body-mountain-gate-shield"],
		"arts": [
			{"lib": "iron-spark"},
			{"lib": "anvil-blow"},
			{"lib": "a-thousand-sleeves"},
			{"lib": "ash-rebirth"},
		],
	}


static func _serialize_tribulation_side(
	prof: FighterProfile,
	gd: GameData,
	display_name: String,
	realm_lbl: String,
	roots_str: String,
	roots_grade: String,
	portrait: Dictionary,
	diagram: Dictionary,
	diagram_lines: Array
) -> Dictionary:
	var lib: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
	var arts: Array = []
	var effect_info: Dictionary = {}
	for e in prof.effects:
		effect_info[str(e.id)] = GameQuery.effect_of(gd, str(e.id))
	for x in prof.arts:
		var aid: String = str(x.id)
		var rec: Dictionary = lib.get(aid, {}) if lib.get(aid) is Dictionary else {}
		var aname: String = str(rec.get("name", aid))
		arts.append({
			"id": aid,
			"name": aname,
			"rule": str(rec.get("rule", "")),
			"cd": x.cd,
			"cost": x.cost,
			"element": str(x.element),
			"dtype": str(x.dtype),
			"charges": x.charges,
			"steps": x.steps.size(),
			"empower": x.empower.size(),
			"heal": x.heal,
			"pool": str(x.pool),
			"statuses": x.statuses.map(func(st): return st.id),
		})
		for ef in Array(rec.get("effects", [])):
			if ef is Dictionary and str((ef as Dictionary).get("id", "")) != "":
				var eid: String = str((ef as Dictionary).get("id", ""))
				var einfo: Dictionary = effect_info.get(eid, GameQuery.effect_of(gd, eid))
				einfo["art_id"] = aid
				effect_info[eid] = einfo
	var wards: Array = prof.wards.map(
		func(w):
			return {
				"id": w.id,
				"model": ExtraWardDef.Model.keys()[w.model].to_lower(),
				"cost": w.cost,
				"drain": w.drain,
				"cooldown": w.cooldown,
				"up": w.up,
				"shield": w.shield,
				"block": w.block,
				"evade": w.evade,
			}
	)
	var shields: Array = prof.shields.map(
		func(sh): return {"size": sh.size, "body": sh.body, "standing": sh.standing, "pieces": sh.pieces}
	)
	return {
		"name": display_name,
		"realm": realm_lbl,
		"roots": roots_str,
		"roots_grade": roots_grade,
		"portrait": portrait,
		"diagram": diagram,
		"diagram_lines": diagram_lines,
		"arts": arts,
		"companions": [],
		"wards": wards,
		"shields": shields,
		"body_shield": prof.body_shield,
		"block": prof.block,
		"evade": prof.evade,
		"crit": prof.crit,
		"reserved": prof.reserved,
		"feeds": prof.feeds.duplicate(true),
		"effects": prof.effects.map(func(e): return e.id),
		"effect_info": effect_info,
		"items": [],
		"slotted_combat": [],
		"slotted_phu_bao": {},
		"sheet": {
			"ward_pts": prof.ward_pts,
			"ward_layer": prof.ward_layer,
			"drain": prof.drain,
			"resist": prof.resist.duplicate(),
			"soul_res": prof.soul_res,
			"divine_sense": prof.divine_sense,
			"crit_mult": prof.crit_mult,
			"hregen": prof.hregen,
			"healing": prof.healing,
			"power": "",
		},
	}


static func _tribulation_diagram(
	name_en: String, name_vi: String, art_ids: Array[String], lib: Dictionary
) -> Dictionary:
	var nodes: Array = []
	for i in art_ids.size():
		var aid: String = art_ids[i]
		var rec: Dictionary = lib.get(aid, {}) if lib.get(aid) is Dictionary else {}
		nodes.append({
			"n": i + 1,
			"polarity": "+" if (i % 2 == 0) else "-",
			"words": "",
			"pos": [float(i), 0.0],
			"open": true,
			"unlock": 1,
			"slot": i,
			"art": aid,
			"art_name": str(rec.get("name", aid)),
			"icon": "",
		})
	return {
		"name": name_en,
		"name_vi": name_vi,
		"idea": "Tribulation Playtest",
		"share": 1.0,
		"laid": true,
		"nodes": nodes,
		"links": [],
		"figure": [],
	}
