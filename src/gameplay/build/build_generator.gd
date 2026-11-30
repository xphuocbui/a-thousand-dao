class_name BuildGenerator
extends RefCounted
## Generates complete NPC builds with the same rules the player uses: linh căn and
## thiên phú, a công pháp, pháp bảo limited by thần thức, Đạo Đồ points spent
## greedily toward the archetype's focus lands (Đạo Đồ rule 5), and đạo nghệ skills. Every build is
## registered in the WorldDB (person + owned items) and its chiến lực cached.
## Design: game-concept.md (one ruleset for everyone; Dwarf Fortress-style people).
## Data: world_generation.json (archetypes, npc_builds, people).
##
## Usage:
## [codeblock]
## var gen := BuildGenerator.new(gd, tree, db)
## var pid: String = gen.create_person(rng, {"realm_index": 1, "archetype": "kiem_tu"})
## var c := Character.from_dict(db.get_record("people", pid))
## [/codeblock]

var _gd: GameData
var _tree: DaoDoTree
var _db: WorldDB
## The world's seed, salting each person's trait roll (NPC Traits F4); read from the world's w_meta when unset.
var trait_seed: String = ""
var _items: ItemFactory
## Runtime-only per-WorldDB stage-invariant power profile cache: db_id -> {pid: Dictionary}
static var _power_cache_by_db: Dictionary = {}
## Per-GameData list of hall kinds whose member_stats/seat_stats touch any combat-power stat (usually empty).
static var _combat_halls_by_gd: Dictionary = {}
const _COMBAT_STATS := {
	"attack_pct": true, "defense_pct": true, "khi_huyet_pct": true, "linh_luc_pct": true,
	"can_cot": true, "ngo_tinh": true, "than_thuc": true, "than_thuc_pct": true,
}


static func _combat_hall_keys(gd: GameData) -> Array:
	if gd == null:
		return []
	var gid: int = gd.get_instance_id()
	var hit: Variant = _combat_halls_by_gd.get(gid)
	if hit is Array:
		return hit as Array
	var out: Array = []
	var kinds: Dictionary = ProvinceBuildings.cfg(gd).get("kinds", {})
	for k in kinds:
		var kd: Dictionary = kinds[k]
		var touches: bool = false
		for st in kd.get("member_stats", {}):
			if _COMBAT_STATS.has(str(st)):
				touches = true
				break
		if not touches:
			for st in kd.get("seat_stats", {}):
				if _COMBAT_STATS.has(str(st)):
					touches = true
					break
		if touches:
			out.append(str(k))
	_combat_halls_by_gd[gid] = out
	return out


static func _db_power_cache(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var db_id: int = db.get_instance_id()
	var sub: Variant = _power_cache_by_db.get(db_id)
	if sub == null:
		sub = {}
		_power_cache_by_db[db_id] = sub
	return sub as Dictionary


func _init(gd: GameData, tree: DaoDoTree, db: WorldDB) -> void:
	_gd = gd
	_tree = tree
	_db = db
	_items = ItemFactory.new(gd)


## Creates and registers a person. Options (all optional):
## realm_index, stage, archetype, sect_id, sect_rank, location_id, birthplace,
## linh_can (LinhCan or Dictionary), land (province land dict for LinhCan.roll),
## name, gender, is_beast, age, created_by, id, master_id. Returns the person id.
## The key of person [param pid]'s trait roll: the world's seed and the id.
func trait_key(pid: String) -> String:
	if trait_seed == "" and _db != null:
		trait_seed = str(_db.get_record("world", "w_meta").get("seed", ""))
	return pid if trait_seed == "" else "%s:%s" % [trait_seed, pid]


func create_person(rng: RandomNumberGenerator, opts: Dictionary = {}) -> String:
	var wg: Dictionary = _gd.world_gen()
	var people_cfg: Dictionary = wg.people
	var c := Character.new()
	c.is_beast = bool(opts.get("is_beast", false))
	c.realm_index = clampi(int(opts.get("realm_index", roll_realm(rng))), 0, _gd.realms().size() - 1)
	c.stage = clampi(int(opts.get("stage", rng.randi_range(0, _gd.stage_count(c.realm_index) - 1))), 0, _gd.stage_count(c.realm_index) - 1)
	c.level = Ladder.stage_first_level(_gd, c.realm_index, c.stage)
	c.level_peak = c.level
	c.tu_vi = 0.0
	var arch_id: String = str(opts.get("archetype", ""))
	if arch_id == "" or _gd.archetype(arch_id).is_empty():
		arch_id = str(RngUtils.weighted_pick(rng, wg.archetypes).id)
	c.archetype = "yeu_thu" if c.is_beast else arch_id
	c.gender = str(opts.get("gender", "female" if rng.randf() < float(people_cfg.female_chance) else "male"))
	c.name = str(opts.get("name", beast_name(rng) if c.is_beast else person_name(rng, c.gender)))
	c.thien_phu = CharacterFactory.roll_thien_phu(_gd, rng)
	if opts.has("linh_can"):
		var raw_lc: Variant = opts["linh_can"]
		if raw_lc is LinhCan:
			c.linh_can = LinhCan.from_dict((raw_lc as LinhCan).to_dict())
		elif raw_lc is Dictionary:
			c.linh_can = LinhCan.from_dict(raw_lc)
		else:
			c.linh_can = LinhCan.roll(_gd, rng, opts.get("land", {}))
	else:
		c.linh_can = LinhCan.roll(_gd, rng, opts.get("land", {}))
	if not c.is_beast:
		arch_id = _fit_archetype(rng, arch_id, c.linh_can)
		c.archetype = arch_id
	var lifespan: float = float(_gd.realm(c.realm_index).lifespan)
	var min_age: float = float(people_cfg.age_min_by_realm[c.realm_index])
	c.age = float(opts.get("age", rng.randf_range(min_age, maxf(min_age + 1.0, lifespan * float(people_cfg.age_max_lifespan_frac)))))
	c.sect_id = str(opts.get("sect_id", ""))
	c.sect_rank = str(opts.get("sect_rank", ""))
	c.location_id = str(opts.get("location_id", ""))
	if not c.is_beast:
		var traits: Array = RngUtils.shuffled(rng, _gd.names().traits).slice(0, int(people_cfg.traits_per_person))
		c.traits = traits.map(func(t): return t.id)
		ProgressionEdges.assign_npc_edges(c, _gd, rng)

	c.id = str(opts.get("id", ""))   # a person whose id was reserved earlier (WorldBuilder's cast)
	c.master_id = str(opts.get("master_id", ""))   # Sects rule 20a: a master given at joining
	var q0: Array = ProgressionEdges.config(_gd).npc.get("fate_start_share", [])
	if not c.is_beast and c.stage == _gd.stage_count(c.realm_index) - 1 and c.realm_index < q0.size():
		# World Generation fate0: a person starting at a gate has rolled its fate already, at a mature gate's share
		c.bt_fate = {"realm": c.realm_index, "ok": rng.randf() < float(q0[c.realm_index])}
	var birthplace: String = str(opts.get("birthplace", ""))
	var created_by: String = str(opts.get("created_by", "worldgen"))
	var stub := {"id": c.id, "alive": true, "is_beast": c.is_beast, "is_player": c.is_player}
	var pid: String = _db.add("people", stub)
	c.id = pid
	var defer_tp: bool = bool(opts.get("defer_traits_and_power", false))
	if not defer_tp and not c.is_beast and _gd.registry.has_file(NpcTraits.FILE):   # NPC Traits F4 & F4b, keyed on the world and the id
		var lean: Array = []   # NPC Traits F5: a master known at creation leans the roll toward the master's personality
		if c.master_id != "":
			lean = _db.get_record("people", c.master_id).get("npc_traits", {}).get("personality", [])
		var bp_kind: String = str(_db.get_record("places", birthplace).get("kind", "")) if birthplace != "" else ""
		var roll_opts := {
			"realm_index": c.realm_index,
			"linh_can": c.linh_can,
			"birthplace_kind": bp_kind,
			"parents": Array(opts.get("parent_traits", [])),
			"now": Ties.now(_db),
		}
		if opts.has("family_kind"):
			roll_opts["family_kind"] = str(opts.family_kind)
		c.npc_traits = NpcTraits.roll(_gd, trait_key(pid), str(arch_id), c.sect_id != "", lean, c.thien_phu, roll_opts)
	if not c.is_beast:
		_equip_build(c, rng, arch_id)
		_allocate_tree(c, rng, arch_id)
		_train_skills(c, rng, arch_id)
	var fresh: Dictionary = c.to_dict()
	fresh["created_by"] = created_by
	if birthplace != "":
		fresh["birthplace"] = birthplace
	fresh["power"] = 0.0 if defer_tp else _power_and_cache(c, fresh)
	_db.put("people", fresh)
	if c.master_id != "":   # NPC Relationships rule 2: the tie and master_id together
		Ties.set_master(_gd, _db, pid, c.master_id, Ties.now(_db))
	return pid


## Finalizes traits and combat power once for a seasonal newcomer created with `defer_traits_and_power: true`.
func finalize_newcomer(rec: Dictionary, master_id: String = "") -> void:
	var pid: String = str(rec.id)
	if not bool(rec.get("is_beast", false)) and _gd.registry.has_file(NpcTraits.FILE) and not rec.has("cast_key"):
		var lean: Array = []
		if master_id != "":
			lean = _db.get_record("people", master_id).get("npc_traits", {}).get("personality", [])
		var bp_id: String = str(rec.get("birthplace", ""))
		var bp_kind: String = str(_db.get_record("places", bp_id).get("kind", "")) if bp_id != "" else ""
		var parents: Array = []
		var par_id: String = str(rec.get("parent_id", ""))
		if par_id != "":
			var par: Dictionary = _db.get_record("people", par_id)
			if not par.is_empty():
				parents.append(par.get("npc_traits", {}))
		var roll_opts := {
			"realm_index": int(rec.get("realm_index", 0)),
			"linh_can": rec.get("linh_can", {}),
			"birthplace_kind": bp_kind,
			"parents": parents,
			"now": Ties.now(_db),
		}
		rec["npc_traits"] = NpcTraits.roll(_gd, trait_key(pid), str(rec.get("archetype", "")), str(rec.get("sect_id", "")) != "", lean, rec.get("thien_phu", {}), roll_opts)
	refresh_power(pid)


func _power_fp_matches(cd: Dictionary, rec: Dictionary) -> bool:
	if int(cd.ri) != int(rec.get("realm_index", 0)):
		return false
	var sid: String = str(rec.get("sect_id", ""))
	if str(cd.sid) != sid:
		return false
	if str(cd.loc) != str(rec.get("location_id", "")):
		return false
	var eq_v: Variant = rec.get("equipped")
	var eq_n: int = (eq_v as Array).size() if eq_v is Array else 0
	if int(cd.eq_n) != eq_n:
		return false
	if eq_n > 0 and str(cd.eq0) != str((eq_v as Array)[0]):
		return false
	var tn_v: Variant = rec.get("tree_nodes")
	if int(cd.tn_n) != ((tn_v as Array).size() if tn_v is Array else 0):
		return false
	var tr_v: Variant = rec.get("tie_rows")
	var ctr_n: int = 0
	if tr_v is Array and not (tr_v as Array).is_empty():
		for r in tr_v as Array:
			if _COMBAT_STATS.has(str((r as Dictionary).get("stat", ""))):
				ctr_n += 1
	if int(cd.tr_n) != ctr_n:
		return false
	var nt_v: Variant = rec.get("npc_traits")
	var gained_n: int = 0
	var health_n: int = 0
	var pers0: String = ""
	if nt_v is Dictionary:
		var nt: Dictionary = nt_v as Dictionary
		var gv: Variant = nt.get("gained")
		if gv is Array:
			gained_n = (gv as Array).size()
		var hv: Variant = nt.get("health")
		if hv is Array:
			health_n = (hv as Array).size()
		elif hv is String and str(hv) != "":
			health_n = 1
		var pv: Variant = nt.get("personality")
		if pv is Array and not (pv as Array).is_empty():
			pers0 = str((pv as Array)[0])
	if int(cd.gn) != gained_n or int(cd.hn) != health_n or str(cd.p0) != pers0:
		return false
	var cap_v: Variant = rec.get("capabilities")
	if int(cd.cap_n) != ((cap_v as Array).size() if cap_v is Array else 0):
		return false
	var tech_v: Variant = rec.get("techniques")
	if int(cd.tech_n) != ((tech_v as Dictionary).size() if tech_v is Dictionary else 0):
		return false
	var tb_v: Variant = rec.get("tribulation_buffs")
	if int(cd.tb_n) != ((tb_v as Array).size() if tb_v is Array else 0):
		return false
	var qb_v: Variant = rec.get("quest_boons")
	if int(cd.qb_n) != ((qb_v as Array).size() if qb_v is Array else 0):
		return false
	var ib_v: Variant = rec.get("interaction_buffs")
	if int(cd.ib_n) != ((ib_v as Array).size() if ib_v is Array else 0):
		return false
	var ch_keys: Array = _combat_hall_keys(_gd)
	if ch_keys.is_empty():
		return true
	var hsum: int = 0
	if sid != "" and _db != null:
		var s: Dictionary = _db.get_record("sects", sid)
		var halls_v: Variant = s.get("halls")
		if halls_v is Dictionary:
			for k in ch_keys:
				hsum += int((halls_v as Dictionary).get(k, 0))
	return int(cd.hsum) == hsum


func _make_power_entry(rec: Dictionary, prof: Dictionary, cap_mult: float) -> Dictionary:
	var sid: String = str(rec.get("sect_id", ""))
	var hsum: int = 0
	var ch_keys: Array = _combat_hall_keys(_gd)
	if not ch_keys.is_empty() and sid != "" and _db != null:
		var s: Dictionary = _db.get_record("sects", sid)
		var halls_v: Variant = s.get("halls")
		if halls_v is Dictionary:
			for k in ch_keys:
				hsum += int((halls_v as Dictionary).get(k, 0))
	var eq_v: Variant = rec.get("equipped")
	var eq_n: int = (eq_v as Array).size() if eq_v is Array else 0
	var nt_v: Variant = rec.get("npc_traits")
	var gained_n: int = 0
	var health_n: int = 0
	var pers0: String = ""
	if nt_v is Dictionary:
		var nt: Dictionary = nt_v as Dictionary
		var gv: Variant = nt.get("gained")
		if gv is Array:
			gained_n = (gv as Array).size()
		var hv: Variant = nt.get("health")
		if hv is Array:
			health_n = (hv as Array).size()
		elif hv is String and str(hv) != "":
			health_n = 1
		var pv: Variant = nt.get("personality")
		if pv is Array and not (pv as Array).is_empty():
			pers0 = str((pv as Array)[0])
	var tn_v: Variant = rec.get("tree_nodes")
	var tr_v: Variant = rec.get("tie_rows")
	var ctr_n: int = 0
	if tr_v is Array and not (tr_v as Array).is_empty():
		for r in tr_v as Array:
			if _COMBAT_STATS.has(str((r as Dictionary).get("stat", ""))):
				ctr_n += 1
	var cap_v: Variant = rec.get("capabilities")
	var tech_v: Variant = rec.get("techniques")
	var tb_v: Variant = rec.get("tribulation_buffs")
	var qb_v: Variant = rec.get("quest_boons")
	var ib_v: Variant = rec.get("interaction_buffs")
	return {
		"ri": int(rec.get("realm_index", 0)),
		"sid": sid,
		"loc": str(rec.get("location_id", "")),
		"hsum": hsum,
		"eq_n": eq_n,
		"eq0": str((eq_v as Array)[0]) if eq_n > 0 else "",
		"tn_n": (tn_v as Array).size() if tn_v is Array else 0,
		"tr_n": ctr_n,
		"gn": gained_n,
		"hn": health_n,
		"p0": pers0,
		"cap_n": (cap_v as Array).size() if cap_v is Array else 0,
		"tech_n": (tech_v as Dictionary).size() if tech_v is Dictionary else 0,
		"tb_n": (tb_v as Array).size() if tb_v is Array else 0,
		"qb_n": (qb_v as Array).size() if qb_v is Array else 0,
		"ib_n": (ib_v as Array).size() if ib_v is Array else 0,
		"prof": prof,
		"cap_mult": cap_mult,
	}


func _power_and_cache(c: Character, rec: Dictionary) -> float:
	var sheet := StatSheet.build_numeric(c, _gd, _db, _tree)
	var res: Dictionary = CombatPower.compute_total_with_profile(c, _gd, _db, sheet)
	var cap_mult: float = 1.0
	if not c.is_player:
		for id in c.capabilities:
			var fx: Dictionary = _gd.capability(int(id)).get("npc_effect", {})
			if str(fx.get("type", "")) == "chien_luc_mult":
				cap_mult *= float(fx.value)
	var prof: Dictionary = res.profile
	if not prof.is_empty() and c.id != "" and _db != null:
		_db_power_cache(_db)[c.id] = _make_power_entry(rec, prof, cap_mult)
	return float(res.total) * cap_mult


## Recomputes and caches chiến lực for a person record.
func refresh_power(person_id: String) -> float:
	var rec: Dictionary = _db.get_record("people", person_id)
	if rec.is_empty():
		return 0.0
	var pcache: Dictionary = _db_power_cache(_db)
	var cached: Variant = pcache.get(person_id)
	if cached is Dictionary:
		var cd: Dictionary = cached as Dictionary
		if _power_fp_matches(cd, rec):
			var p_fast: float = CombatPower.eval_profile(cd.prof, int(rec.get("realm_index", 0)), int(rec.get("stage", 0)), float(rec.get("vitality", 1.0)), bool(rec.get("is_beast", false)), _gd) * float(cd.cap_mult)
			rec["power"] = p_fast
			return p_fast
	var c := Character.from_dict(rec)
	var p: float = _power_and_cache(c, rec)
	rec["power"] = p
	return p


## The stat sheet of [param c] with its Đạo Đồ allocations (chiến lực and fights read the same sheet).
func sheet_of(c: Character) -> StatSheet:
	return StatSheet.build(c, _gd, _db, _tree)


## Chiến lực of a character under the shared rules.
func power_of(c: Character) -> float:
	var sheet := StatSheet.build_numeric(c, _gd, _db, _tree)
	var power: float = CombatPower.compute_total(c, _gd, _db, sheet)
	# An NPC's capabilities act through their simplified npc_effect (Formulas G).
	for id in c.capabilities:
		var fx: Dictionary = _gd.capability(int(id)).get("npc_effect", {})
		if str(fx.get("type", "")) == "chien_luc_mult" and not c.is_player:
			power *= float(fx.value)
	return power


## An archetype never changes a root (linh-can.md rule 15). An NPC whose root lacks its
## archetype's elements usually switches to one that fits, and may keep it anyway.
func _fit_archetype(rng: RandomNumberGenerator, arch_id: String, lc: LinhCan) -> String:
	var fits := func(a: Dictionary) -> bool:
		for e in a.get("elements", []):
			if not lc.has(e):
				return false
		return true
	if fits.call(_gd.archetype(arch_id)) or rng.randf() < float(_gd.world_gen().npc_builds.archetype_keep_chance):
		return arch_id
	var options: Array = _gd.world_gen().archetypes.filter(fits)
	return arch_id if options.is_empty() else str(RngUtils.weighted_pick(rng, options).id)


## Realm index rolled from world_generation.json's distribution.
func roll_realm(rng: RandomNumberGenerator) -> int:
	var dist: Array = _gd.world_gen().realm_distribution
	return _gd.realm_index(str(RngUtils.weighted_pick(rng, dist).realm))


## Total Đạo Đồ points a cultivator at this realm/stage has earned (Realms rule 12: an
## NPC's level is the first level of its stage).
func tree_points_for(realm_index: int, stage: int) -> int:
	return Ladder.points_total(_gd, Ladder.stage_first_level(_gd, realm_index, stage))


## Random Hán-Việt person name.
func person_name(rng: RandomNumberGenerator, gender: String) -> String:
	var n: Dictionary = _gd.names()
	var given: Array = n.given_female if gender == "female" else n.given_male
	return "%s %s" % [RngUtils.pick(rng, n.surnames), RngUtils.pick(rng, given)]


## Random demon-beast name.
func beast_name(rng: RandomNumberGenerator) -> String:
	var b: Dictionary = _gd.combat().beast
	return "%s %s" % [RngUtils.pick(rng, b.name_prefixes), RngUtils.pick(rng, b.name_bases)]


func _equip_build(c: Character, rng: RandomNumberGenerator, arch_id: String) -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var arch: Dictionary = _gd.archetype(arch_id)
	# Công pháp matching the strongest element(s).
	var lib: float = float(ProvinceBuildings.kind(_gd, "scripture_pavilion").get("tier_per_level", 0.0)) * ProvinceBuildings.sect_hall(_db, c.sect_id, "scripture_pavilion")   # provinces Stage 4
	var tier: int = clampi(int(float(c.realm_index) * float(cfg.cong_phap_tier_per_realm) + rng.randf() + lib), 0, 3)
	var elems: Array = [c.linh_can.strongest_element()]
	var cp: Dictionary = _items.cong_phap(rng, tier, elems)
	cp["owner_id"] = c.id
	_db.add("items", cp)
	CongPhap.learn(c, cp)
	c.main_tech = str(cp.tech_id)
	# NPC Build Generation sets layers to fit the realm (cong-phap.md rule 19).
	c.techniques[c.main_tech]["layer"] = mini(3 * (c.realm_index + 1), int(cp.layers))
	# Auxiliary slots (rule 6; AC-CP-42: at most 2): secret arts of the NPC's own elements, or body techniques for
	# body cultivators, at the same tier roll and layer rule as the main method (2026-11-14: generation filled none)
	var n_aux: int = mini(int(cfg.get("aux_techniques_by_realm", [0])[mini(c.realm_index, cfg.get("aux_techniques_by_realm", [0]).size() - 1)]), c.aux_tech.size())
	var own: Array = c.linh_can.elements.keys()
	for i in n_aux:
		var body: bool = Array(cfg.get("aux_body_archetypes", [])).has(arch_id)
		var t_aux: int = clampi(int(float(c.realm_index) * float(cfg.cong_phap_tier_per_realm) + rng.randf() + lib), 0, 3)
		var names: Array = [] if body or own.is_empty() else [str(RngUtils.pick(rng, own))]
		var kind_aux: String = "body" if body else "secret"
		var aux: Dictionary = _items.cong_phap(rng, t_aux, names, "", {"kind": kind_aux})
		# an authored template already known: a few more picks, then a generated common of the top common tier
		for attempt in 3:
			if aux.is_empty() or not c.techniques.has(str(aux.tech_id)):
				break
			aux = _items.cong_phap(rng, t_aux, names, "", {"kind": kind_aux})
		if not aux.is_empty() and c.techniques.has(str(aux.tech_id)):
			aux = _items.cong_phap(rng, int(_gd.cong_phap_file().commons_tiers[-1]), names, "", {"kind": kind_aux})
		if aux.is_empty() or c.techniques.has(str(aux.tech_id)):
			continue
		aux["owner_id"] = c.id
		_db.add("items", aux)
		CongPhap.learn(c, aux)
		c.aux_tech[i] = str(aux.tech_id)
		c.techniques[str(aux.tech_id)]["layer"] = mini(3 * (c.realm_index + 1), int(aux.layers))
	# Pháp bảo, equipped while a slot is free (item-database.md rule 11).
	var count: int = mini(int(cfg.artifacts_base) + c.realm_index * int(cfg.artifacts_per_realm), int(cfg.artifacts_max))
	var bases: Array = arch.get("artifact_bases", [])
	var sheet: StatSheet = null
	var base_slots: Dictionary = _gd.artifacts_file().equip.base_slots
	var base_names: Array = base_slots.keys()
	var used_base := {}
	for i in count:
		var base_id: String = str(RngUtils.pick(rng, bases)) if not bases.is_empty() else ""
		var grade: int = _items.roll_grade(rng, mini(1 + c.realm_index, 4))
		var elem: String = c.linh_can.strongest_element() if rng.randf() < float(cfg.artifact_root_element_chance) else "none"
		var art: Dictionary = _items.artifact(rng, c.realm_index, grade, elem, base_id)
		art["owner_id"] = c.id
		var aid: String = _db.add("items", art)
		var slot: String = ""
		for bslot in base_names:
			var bsn: String = str(bslot)
			if int(used_base.get(bsn, 0)) < int(base_slots[bslot]) and EquipSlots.fits(_gd, art, bsn):
				slot = bsn
				used_base[bsn] = int(used_base.get(bsn, 0)) + 1
				break
		if slot == "":
			if sheet == null:
				sheet = StatSheet.build_numeric(c, _gd, _db, _tree)
			slot = EquipSlots.slot_for(c, _gd, _db, sheet, art)
		if slot == "":
			continue
		c.equipped.append(aid)
		c.equip_slots[aid] = slot


func _allocate_tree(c: Character, rng: RandomNumberGenerator, arch_id: String) -> void:
	var start: int = _tree.npc_start(c.linh_can, _gd)
	c.tree_nodes = [start] if start >= 0 else []
	c.tree_points = tree_points_for(c.realm_index, c.stage)
	if c.tree_points <= 0:
		return
	var focus: Array = _gd.archetype(arch_id).get("tree_focus", []).duplicate()
	if focus.is_empty():
		focus = [c.linh_can.strongest_element()]
	allocate(c, rng, focus)


## Đạo Đồ rule 5 (Computational budget): spends [param c]'s points greedily from its open nodes. Every reachable
## node is scored once when first seen: its kind's `tree_kind_scores` entry, times `tree_focus_weight` when it lies in
## a land of [param focus] (or a road grants it), plus a random term drawn once. Opening a node adds only its new
## neighbours, so each point is one pop. A gated node behind a closed Chaos gate is parked and joins the ranking when
## roads open the gate; a capability notable below `cap_realm_min` is never taken. [param stats] gets the counts
## {pushes, pops, scans} (AC-KMD-55: no rescan of the frontier per point).
func allocate(c: Character, rng: RandomNumberGenerator, focus: Array, stats: Dictionary = {}) -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var scores: Dictionary = cfg.tree_kind_scores
	var focus_w: float = float(cfg.tree_focus_weight)
	var rmin: int = int(_gd.tree_config().cap_realm_min)
	var st := {"gate": _tree.gate_open(c.linh_can, _gd)}   # a lambda captures locals by value: shared state
	var ranked: Array = []
	var parked: Array = []
	var seen: Dictionary = {}
	stats["pushes"] = 0
	stats["pops"] = 0
	stats["scans"] = 0
	for a in c.tree_nodes:
		seen[int(a)] = true
	var push := func(id: int, s: float) -> void:
		var at: int = ranked.bsearch_custom([s, id], func(x, y): return float(x[0]) < float(y[0]))
		ranked.insert(at, [s, id])
		stats.pushes = int(stats.pushes) + 1
	var see := func(id: int) -> void:
		for nb in _tree.neighbors(id):
			if seen.has(nb):
				continue
			seen[nb] = true
			var nd: Dictionary = _tree.node(nb)
			if c.realm_index < rmin and int(nd.get("cap", 0)) > 0:
				continue
			var s: float = float(scores.get(str(nd.kind), 1.0))
			var ids: Array = Array(nd.get("area_ids", [])) + Array(nd.get("grants", {}).keys())
			for f in focus:
				if ids.has(f):
					s *= focus_w
					break
			s += rng.randf() * 0.5
			if bool(nd.gated) and not bool(st.gate):
				parked.append([s, nb])
			else:
				push.call(nb, s)
	for a in c.tree_nodes.duplicate():
		see.call(int(a))
	while c.tree_points > 0 and not ranked.is_empty():
		var best: int = ranked.pop_back()[1]
		stats.pops = int(stats.pops) + 1
		_tree.open_node(c, best, _gd)
		if not bool(st.gate) and _tree.node(best).has("grants") and _tree.gate_open(c.linh_can, _gd):
			st.gate = true
			for p in parked:
				push.call(int(p[1]), float(p[0]))
			parked.clear()
		see.call(best)


func _train_skills(c: Character, rng: RandomNumberGenerator, arch_id: String) -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var skill: String = str(cfg.archetype_skills.get(arch_id, ""))
	if skill == "":
		return
	var level: int = clampi(int(cfg.skill_level_base) + c.realm_index * int(cfg.skill_level_per_realm) + rng.randi_range(0, 1), 1, 9)
	c.skills[skill] = {"level": level, "xp": 0.0}
