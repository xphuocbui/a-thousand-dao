class_name WorldGenerator
extends RefCounted
## Generates a fresh random world for each life: regions, places, sects, loose cultivators,
## legendary artifacts, and backfilled history consistent with the present state.

## Calendar year at the end of history (the year play starts).
var current_year: int = 0
var _gd: GameData
var _tree: DaoDoTree
var _db: WorldDB
var _builds: BuildGenerator
var _items: ItemFactory
var _used_names: Dictionary = {}


func _init(gd: GameData, tree: DaoDoTree) -> void:
	_gd = gd
	_tree = tree


## Generates a complete world into a new WorldDB.
func generate(rng: RandomNumberGenerator) -> WorldDB:
	_db = WorldDB.new()
	_builds = BuildGenerator.new(_gd, _tree, _db)
	_items = ItemFactory.new(_gd)
	current_year = int(_gd.world_gen().history.years)
	Ties.set_now(_db, current_year * maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4))))
	_make_geography(rng)
	_make_sects(rng)
	_make_loose_cultivators(rng)
	_simulate_history(rng)
	_place_unique_named(rng)
	WorldLedgers.seed_from_history(_db, _gd)
	return _db


## The database being generated (valid after [method generate]).
func db() -> WorldDB:
	return _db


func _make_geography(rng: RandomNumberGenerator) -> void:
	var wg: Dictionary = _gd.world_gen()
	var names: Dictionary = _gd.names()
	var region_count: int = rng.randi_range(int(wg.regions.min), int(wg.regions.max))
	var region_places: Array = []
	for rname in RngUtils.shuffled(rng, names.regions).slice(0, region_count):
		var rid: String = _db.add("regions", {"name": rname, "places": []})
		var count: int = rng.randi_range(int(wg.places_per_region.min), int(wg.places_per_region.max))
		var ids: Array = []
		for i in count:
			var ptype: Dictionary = _gd.place_type("thanh") if i == 0 else RngUtils.weighted_pick(rng, wg.place_types)
			(
				ids
				. append(
					(
						_db
						. add(
							"places",
							{
								"name": "%s %s" % [_unique_word(rng, names.place_words), ptype.suffix],
								"type": ptype.id,
								"region_id": rid,
								"density": snappedf(RngUtils.range_f(rng, ptype.density), 0.01),
								"danger": int(ptype.danger),
								"market": bool(ptype.market),
								"bounties": bool(ptype.bounties),
								"links": [],
								"sect_id": "",
							}
						)
					)
				)
			)
		_db.get_record("regions", rid)["places"] = ids
		var same: int = int(wg.travel.same_region_seasons)
		for i in ids.size() - 1:
			_link_places(ids[i], ids[i + 1], same)
		for k in int(wg.travel.extra_links_per_region):
			var a: String = RngUtils.pick(rng, ids)
			var b: String = RngUtils.pick(rng, ids)
			if a != b:
				_link_places(a, b, same)
		region_places.append(ids)
	var cross: int = int(wg.travel.cross_region_seasons)
	for i in region_places.size():
		var j: int = (i + 1) % region_places.size()
		if i != j:
			_link_places(region_places[i][0], region_places[j][0], cross)


func _link_places(a: String, b: String, seasons: int) -> void:
	var pa: Dictionary = _db.get_record("places", a)
	var pb: Dictionary = _db.get_record("places", b)
	for l in pa.links:
		if l.to == b:
			return
	pa.links.append({"to": b, "seasons": seasons})
	pb.links.append({"to": a, "seasons": seasons})


func _make_sects(rng: RandomNumberGenerator) -> void:
	var wg: Dictionary = _gd.world_gen()
	var names: Dictionary = _gd.names()
	var cfg: Dictionary = wg.sects
	var count: int = rng.randi_range(int(cfg.min), int(cfg.max))
	var fallen: int = int(wg.history.get("fallen_sects", 0))
	var candidates: Array = _db.find("places", func(p): return p.type in ["son", "coc", "ho", "dao"])
	if candidates.is_empty():
		candidates = _db.all("places")
	candidates = RngUtils.shuffled(rng, candidates)
	var leader_realm: int = _gd.realm_index(str(wg.npc_builds.leader_realm_min))
	var elder_realm: int = _gd.realm_index(str(wg.npc_builds.elder_realm_min))
	for i in count + fallen:
		var hq: Dictionary = candidates[i % candidates.size()]
		var align: Dictionary = RngUtils.weighted_pick(rng, cfg.alignments)
		var arch: Dictionary = RngUtils.weighted_pick(rng, wg.archetypes)
		var is_fallen: bool = i >= count
		var sid: String = (
			_db
			. add(
				"sects",
				{
					"name": "%s %s" % [_unique_word(rng, names.sect_first), RngUtils.pick(rng, names.sect_suffix)],
					"alignment": align.id,
					"alignment_name": align.name,
					"specialty": arch.id,
					"hq_place_id": hq.id,
					"region_id": hq.region_id,
					"leader_id": "",
					"members": [],
					"status": "fallen" if is_fallen else "active",
					"founded_year": rng.randi_range(0, current_year / 3),
				}
			)
		)
		if is_fallen:
			continue
		if hq.sect_id == "":
			hq["sect_id"] = sid
		var sect: Dictionary = _db.get_record("sects", sid)
		var leader: String = (
			_builds
			. create_person(
				rng,
				{
					"realm_index": rng.randi_range(leader_realm, mini(leader_realm + 1, _gd.realms().size() - 1)),
					"archetype": arch.id,
					"sect_id": sid,
					"sect_rank": "tong_chu",
					"location_id": hq.id,
				}
			)
		)
		sect.leader_id = leader
		sect.members.append(leader)
		var n: int = rng.randi_range(int(cfg.members_min), int(cfg.members_max))
		for k in n:
			var rank: String = "truong_lao" if k < 2 else ("noi_mon" if k < n / 2 else "ngoai_mon")
			var realm: int = (
				rng.randi_range(elder_realm, leader_realm)
				if rank == "truong_lao"
				else (rng.randi_range(0, elder_realm) if rank == "noi_mon" else 0)
			)
			var a: String = arch.id if rng.randf() < float(cfg.member_archetype_share) else ""
			sect.members.append(
				_builds.create_person(
					rng, {"realm_index": realm, "archetype": a, "sect_id": sid, "sect_rank": rank, "location_id": hq.id}
				)
			)


func _make_loose_cultivators(rng: RandomNumberGenerator) -> void:
	var places: Array = _db.all("places")
	var pcfg: Dictionary = _gd.world_gen().people
	for place in places.filter(func(p): return p.type in ["thanh", "tran", "phuong_thi"]):
		for k in rng.randi_range(int(pcfg.townsfolk_per_town.min), int(pcfg.townsfolk_per_town.max)):
			_builds.create_person(
				rng, {"realm_index": rng.randi_range(0, int(pcfg.townsfolk_realm_max)), "location_id": place.id}
			)
	var made: int = _db.find("people", func(p): return p.alive and not p.get("is_beast", false)).size()
	for i in maxi(maxi(int(pcfg.world_cultivators), int(pcfg.world_cultivators_min)) - made, 0):
		var place: Dictionary = RngUtils.pick(rng, places)
		_builds.create_person(
			rng,
			{"archetype": "tan_tu" if rng.randf() < float(pcfg.loose_tan_tu_share) else "", "location_id": place.id}
		)


func _simulate_history(rng: RandomNumberGenerator) -> void:
	var h: Dictionary = _gd.world_gen().history
	for sect in _db.all("sects"):
		var founder: String = _db.add(
			"people",
			_dead_person(
				_builds.person_name(rng, "male"),
				rng.randi_range(int(h.founder_realm_range[0]), int(h.founder_realm_range[1])),
				"Khai tông tổ sư",
				int(sect.founded_year) + 200,
				sect.id
			)
		)
		_log(int(sect.founded_year), "sect_founded", {"a": founder, "s1": sect.id, "place": sect.hq_place_id})
	var strong: Array = _db.find("people", func(p): return p.alive and int(p.realm_index) >= 2)
	for i in int(h.legendary_artifacts):
		var holder: Dictionary = RngUtils.pick(rng, strong) if not strong.is_empty() else {}
		var tier: int = int(holder.get("realm_index", 2))
		var art: Dictionary = _items.artifact(rng, tier, rng.randi_range(3, 4))
		art["legendary"] = true
		art["owner_id"] = ""
		var aid: String = _db.add("items", art)
		var year: int = rng.randi_range(current_year / 3, current_year - 1)
		if not holder.is_empty() and rng.randf() < float(h.legend_held_chance):
			_db.give_item(aid, holder.id)
			_log(year, "treasure_found", {"a": holder.id, "item": aid, "place": holder.location_id})
		else:
			var place: Dictionary = RngUtils.pick(rng, _db.all("places"))
			_db.set_owner(art, place.id)
			art["lost"] = true
			var former: String = _db.add(
				"people", _dead_person(_builds.person_name(rng, "male"), tier, "Mất tích", year, "")
			)
			_log(year, "treasure_lost", {"a": former, "item": aid, "place": place.id})
	for sect in _db.find("sects", func(s): return s.status == "fallen"):
		var winners: Array = _db.find("sects", func(s): return s.status == "active")
		if winners.is_empty():
			continue
		var w: Dictionary = RngUtils.pick(rng, winners)
		_log(
			rng.randi_range(int(sect.founded_year) + 10, current_year - 20),
			"sect_war_fall",
			{"s1": w.id, "s2": sect.id, "place": sect.hq_place_id}
		)
	var weights: Array = h.event_weights
	for year in current_year:
		var n: int = (
			int(floor(float(h.events_per_year)))
			+ (1 if rng.randf() < float(h.events_per_year) - floor(float(h.events_per_year)) else 0)
		)
		for k in n:
			_history_event(rng, year, str(RngUtils.weighted_pick(rng, weights).type))
	_sort_events_by_time()


func _history_event(rng: RandomNumberGenerator, year: int, type: String) -> void:
	var h: Dictionary = _gd.world_gen().history
	var living: Array = _db.find("people", func(p): return p.alive and not p.get("is_beast", false))
	if living.is_empty():
		return
	var years_ago: float = float(current_year - year)
	match type:
		"breakthrough":
			var cand: Array = living.filter(func(p): return int(p.get("history_realm", 0)) < int(p.realm_index))
			if cand.is_empty():
				return
			var p: Dictionary = RngUtils.pick(rng, cand)
			var r: int = int(p.get("history_realm", 0)) + 1
			if float(p.age) - years_ago < float(_gd.world_gen().people.age_min_by_realm[r]):
				return
			p["history_realm"] = r
			_log(year, "breakthrough", {"a": p.id, "realm": _gd.realm(r).name})
		"death_age":
			var r2: int = _builds.roll_realm(rng)
			var place: Dictionary = RngUtils.pick(rng, _db.all("places"))
			var dead: String = _db.add(
				"people", _dead_person(_builds.person_name(rng, "male"), r2, "Thọ nguyên cạn kiệt", year, "")
			)
			_log(year, "death_age", {"a": dead, "realm": _gd.realm(r2).name, "place": place.id})
		"duel":
			var a: Dictionary = RngUtils.pick(rng, living)
			if float(a.age) - years_ago < 16.0:
				return
			var place2: Dictionary = RngUtils.pick(rng, _db.all("places"))
			if rng.randf() < float(h.duel_kill_chance):
				var r3: int = clampi(int(a.realm_index) - rng.randi_range(0, 1), 0, maxi(0, _gd.realms().size() - 1))
				var victim: String = _db.add(
					"people", _dead_person(_builds.person_name(rng, "male"), r3, "Bị %s chém giết" % a.name, year, "")
				)
				_log(year, "duel_kill", {"a": a.id, "b": victim, "realm": _gd.realm(r3).name, "place": place2.id})
			else:
				var b: Dictionary = RngUtils.pick(rng, living)
				if b.id == a.id or float(b.age) - years_ago < 16.0:
					return
				var first: Dictionary = a if float(a.get("power", 0.0)) >= float(b.get("power", 0.0)) else b
				_log(year, "duel_win", {"a": first.id, "b": (b if first == a else a).id, "place": place2.id})
		"sect_war":
			var active: Array = _db.find("sects", func(s): return s.status == "active")
			if active.size() < 2:
				return
			var pair: Array = RngUtils.shuffled(rng, active).slice(0, 2)
			_log(year, "sect_war", {"s1": pair[0].id, "s2": pair[1].id, "place": pair[1].hq_place_id})
		"treasure_found":
			var finder: Dictionary = RngUtils.pick(rng, living)
			if float(finder.age) - years_ago < 16.0:
				return
			var item: Dictionary = _items.random_material(rng, 4)
			item["owner_id"] = finder.id
			_log(
				year,
				"treasure_found",
				{"a": finder.id, "item": _db.add("items", item), "place": RngUtils.pick(rng, _db.all("places")).id}
			)
		"treasure_lost":
			var art: Dictionary = _items.artifact(rng, rng.randi_range(0, 2), rng.randi_range(1, 3))
			var place4: Dictionary = RngUtils.pick(rng, _db.all("places"))
			art["owner_id"] = place4.id
			art["lost"] = true
			var aid: String = _db.add("items", art)
			var former: String = _db.add(
				"people", _dead_person(_builds.person_name(rng, "male"), int(art.tier), "Mất tích", year, "")
			)
			_log(year, "treasure_lost", {"a": former, "item": aid, "place": place4.id})
		"disciple":
			var masters: Array = living.filter(func(p): return int(p.realm_index) >= 1)
			if masters.is_empty():
				return
			var m: Dictionary = RngUtils.pick(rng, masters)
			var students: Array = living.filter(
				func(p):
					return (
						int(p.realm_index) < int(m.realm_index)
						and p.master_id == ""
						and p.id != m.id
						and str(p.sect_id) == str(m.sect_id)
					)
			)
			if students.is_empty():
				return
			var s: Dictionary = RngUtils.pick(rng, students)
			if float(s.age) - years_ago < 16.0:
				return
			Ties.set_master(
				_gd, _db, str(s.id), str(m.id), year * maxi(1, int(_gd.cultivation_rules().get("seasons_per_year", 4)))
			)
			_log(year, "disciple", {"a": m.id, "b": s.id})
		"betrayal":
			var members: Array = living.filter(func(p): return p.sect_id != "" and p.sect_rank != "tong_chu")
			if members.is_empty():
				return
			var traitor: Dictionary = RngUtils.pick(rng, members)
			var old_sect: Dictionary = _db.get_record("sects", traitor.sect_id)
			var others: Array = _db.find("sects", func(x): return x.status == "active" and x.id != traitor.sect_id)
			old_sect.members.erase(traitor.id)
			if others.is_empty() or rng.randf() < float(h.betrayal_rogue_chance):
				traitor["sect_id"] = ""
				traitor["sect_rank"] = ""
				_log(year, "betrayal_rogue", {"a": traitor.id, "s1": old_sect.id})
			else:
				var ns: Dictionary = RngUtils.pick(rng, others)
				traitor["sect_id"] = ns.id
				traitor["sect_rank"] = "ngoai_mon"
				ns.members.append(traitor.id)
				_log(year, "betrayal", {"a": traitor.id, "s1": old_sect.id, "s2": ns.id})
		"secret_realm":
			var realms: Array = _db.find("places", func(p): return p.type == "bi_canh")
			if realms.is_empty():
				return
			_log(year, "secret_realm", {"a": RngUtils.pick(rng, living).id, "place": RngUtils.pick(rng, realms).id})
		"newcomer":
			var young: Array = living.filter(func(p): return absf(float(p.age) - years_ago - 16.0) < 2.0)
			if young.is_empty():
				return
			var p2: Dictionary = RngUtils.pick(rng, young)
			_log(
				year,
				"newcomer",
				{
					"a": p2.id,
					"place": p2.location_id if p2.location_id != "" else RngUtils.pick(rng, _db.all("places")).id
				}
			)


func _place_unique_named(rng: RandomNumberGenerator) -> void:
	var cfg: Dictionary = _gd.artifacts_file().named
	var h: Dictionary = _gd.world_gen().history
	var candidates: Array = _db.find(
		"people",
		func(p):
			return (
				p.alive
				and not p.get("is_beast", false)
				and not p.get("is_player", false)
				and int(p.realm_index) >= int(cfg.holder_realm_min)
			)
	)
	for t in _gd.named_items():
		if not _items.is_unique(str(t.id)):
			continue
		var holder: Dictionary = {}
		if not candidates.is_empty() and rng.randf() < float(h.legend_held_chance):
			holder = RngUtils.pick(rng, candidates)
			candidates.erase(holder)
		var tier: int = (
			int(holder.realm_index)
			if not holder.is_empty()
			else rng.randi_range(int(cfg.holder_realm_min), _gd.realms().size() - 1)
		)
		var art: Dictionary = _items.named_artifact(str(t.id), tier, _db, current_year)
		if art.is_empty():
			continue
		var aid: String = _db.add("items", art)
		var year: int = rng.randi_range(int(current_year / 3.0), current_year - 1)
		if not holder.is_empty():
			_db.set_owner(art, holder.id)
			_equip_held(holder, aid)
			_log(year, "treasure_found", {"a": holder.id, "item": aid, "place": holder.location_id})
		else:
			var place: Dictionary = RngUtils.pick(rng, _db.all("places"))
			_db.set_owner(art, place.id)
			art["lost"] = true
			var former: String = _db.add(
				"people", _dead_person(_builds.person_name(rng, "male"), tier, "Mất tích", year, "")
			)
			_log(year, "treasure_lost", {"a": former, "item": aid, "place": place.id})
	_sort_events_by_time()


func _equip_held(holder: Dictionary, item_id: String) -> void:
	var c := Character.from_dict(holder)
	var slot: String = EquipSlots.slot_for(
		c, _gd, _db, StatSheet.build(c, _gd, _db, _tree), _db.get_record("items", item_id)
	)
	if slot == "":
		return
	holder["equipped"] = Array(holder.get("equipped", [])) + [item_id]
	var slots: Dictionary = holder.get("equip_slots", {})
	slots[item_id] = slot
	holder["equip_slots"] = slots
	_builds.refresh_power(holder.id)


func _dead_person(person_name: String, realm_index: int, cause: String, death_year: int, sect_id: String) -> Dictionary:
	var c := Character.new()
	c.name = person_name
	c.alive = false
	c.realm_index = clampi(realm_index, 0, _gd.realms().size() - 1)
	c.death_cause = cause
	c.sect_id = sect_id
	var rec: Dictionary = c.to_dict()
	rec["death_year"] = death_year
	rec["created_by"] = "history"
	return rec


func _log(year: int, type: String, refs: Dictionary) -> void:
	var text: String = str(_gd.world_gen().history.texts.get(type, type))
	var people: Array = []
	var places: Array = []
	var items: Array = []
	for key in refs.keys():
		var v: String = str(refs[key])
		var rec: Dictionary = _db.lookup(v)
		text = text.replace("{%s}" % key, str(rec.get("name", v)) if not rec.is_empty() else v)
		match _db.table_of(v):
			"people", "sects":
				people.append(v)
			"places":
				places.append(v)
			"items":
				items.append(v)
	_db.log_event(year, 0, type, text, people, places, items, {"refs": refs})


func _sort_events_by_time() -> void:
	var events: Array = _db.all("events")
	events.sort_custom(func(a, b): return int(a.year) < int(b.year))
	var dump: Dictionary = _db.to_dict()
	dump.tables["events"] = {}
	dump.next_id["events"] = 1
	var fresh: WorldDB = WorldDB.from_dict(dump)
	for e in events:
		fresh.log_event(int(e.year), int(e.season), str(e.type), str(e.text), e.people, e.places, e.items, e.data)
	_db = fresh


func _unique_word(rng: RandomNumberGenerator, words: Array) -> String:
	for attempt in 20:
		var w: String = RngUtils.pick(rng, words)
		if not _used_names.has(w):
			_used_names[w] = true
			return w
	return RngUtils.pick(rng, words)
