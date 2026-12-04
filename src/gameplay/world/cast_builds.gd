class_name CastBuilds
extends RefCounted

## The fixed cast's hand-authored builds (design/gdd/world-generation.md Core Rule 6; user decision 2026-11-20: all
## 54 living builds hand-authored). Authored in design/world/cast_builds.json, exported into world_history.json
## "cast_builds" and checked there by tools/design/world/export_world.py (every id must exist). A build fixes every
## choice NPC Build Generation would roll:
##   root {elements: {id: purity}, variants: {id: purity}}, thien_phu {id: 1-100}, archetype, stage,
##   main {tech: catalogue id, layer}, aux [{tech, layer}], gear [{named: id} | {base, grade, element}],
##   tree {start: element or variant id, targets: [node ids, in order]}, skills {skill id: level}.
## The items' own rolls (affixes) come from a stream keyed on the person alone, so the build is the same in every
## game. The tree's points open the shortest route to each target in order (Đạo Đồ rule 3), and any points left are
## spent by the allocator toward the start's land.
##
## Usage:
## [codeblock]
## var c: Character = CastBuilds.make(gd, tree, db, items, builds, authored, opts)
## [/codeblock]


## Returns the deduplicated Đạo Đồ leftover-points focus list for [param c] given authored [param start_id]
## (npc-builds.md Rule 4c, AC-NB-08): `[start_id] + archetype.tree_focus`, falling back to
## `[c.linh_can.strongest_element()]` when [param start_id] is empty.
static func leftover_focus(gd: GameData, c: Character, start_id: String) -> Array:
	if start_id == "":
		var strongest: String = c.linh_can.strongest_element()
		return [strongest] if strongest != "" else []
	var focus: Array = [start_id]
	for f in gd.archetype(c.archetype).get("tree_focus", []):
		var fs: String = str(f)
		if fs != "" and not focus.has(fs):
			focus.append(fs)
	return focus


## Builds the person [param p] (a world_history people row) with build [param b] into [param db] under id
## [param pid], at [param location] in sect [param sect_id] with [param rank], using [param game_seed] only for
## isolated per-life peak-stage fate rolls (`<seed>:cast_fate:<key>`). Returns the Character.
static func make(gd: GameData, tree: DaoDoTree, db: WorldDB, items: ItemFactory, builds: BuildGenerator, p: Dictionary,
		b: Dictionary, pid: String, sect_id: String, rank: String, location: String, year: int,
		game_seed: String = "") -> Character:
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("cast_build:" + str(p.key))
	var c := Character.new()
	c.id = pid
	c.name = str(p.name)
	c.gender = "female" if str(p.sex) == "F" else "male"
	c.realm_index = maxi(gd.realm_index(str(p.realm)), 0)
	c.stage = clampi(int(b.get("stage", 0)), 0, gd.stage_count(c.realm_index) - 1)
	c.level = Ladder.stage_first_level(gd, c.realm_index, c.stage)
	c.level_peak = c.level
	c.age = float(year - int(p.born))
	c.archetype = str(b.get("archetype", "tan_tu"))
	c.sect_id = sect_id
	c.sect_rank = rank
	c.location_id = location
	# Step 1a: Thiên phú — preserve authored keys verbatim; deterministically backfill missing keys via cast_tp:<key>.
	var authored_tp: Dictionary = b.get("thien_phu", {})
	var tp_rng := RandomNumberGenerator.new()
	tp_rng.seed = RngUtils.stable_hash("cast_tp:%s" % str(p.key))
	var rolled_tp: Dictionary = CharacterFactory.roll_thien_phu(gd, tp_rng)
	for def in gd.thien_phu_defs():
		var tk: String = str(def.id)
		if authored_tp.has(tk):
			c.thien_phu[tk] = int(authored_tp[tk])
		else:
			c.thien_phu[tk] = int(rolled_tp.get(tk, 50))
	var root: Dictionary = b.get("root", {})
	c.linh_can.elements = {}
	for e in root.get("elements", {}):
		c.linh_can.elements[str(e)] = float(root.elements[e])
	c.linh_can.variants = {}
	for v in root.get("variants", {}):
		c.linh_can.variants[str(v)] = float(root.variants[v])
	c.linh_can.recompute_derived(gd)
	# Step 1b: Authored NPC traits initialized in Step 1 (Rule 2a, 4b) so upbringing & skills read live traits.
	if gd.registry.has_file(NpcTraits.FILE):
		var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
		var authored_traits: Dictionary = p.get("traits", {})
		c.npc_traits = NpcTraits.from_authored(gd, authored_traits, year * spy)
		var tmp_rec := {"npc_traits": c.npc_traits}
		NpcTraits.grant_authored(gd, tmp_rec, Array(authored_traits.get("gained", [])), year * spy)
		c.npc_traits = tmp_rec.npc_traits
	# Step 1c: Authored-only perks & rich_family background derivation from upbringing (Rule 4b, AC-NB-07).
	c.perks = []
	for pk in b.get("perks", []):
		var pks: String = str(pk)
		if pks != "" and not c.perks.has(pks):
			c.perks.append(pks)
	if b.has("background"):
		c.background = str(b.get("background", ""))
	else:
		var rich_up: Array = Array(gd.world_gen().get("npc_builds", {}).get("rich_family_upbringings", []))
		var up_id: String = str(c.npc_traits.get("upbringing", ""))
		if up_id != "" and rich_up.has(up_id):
			c.background = "rich_family"
	# Step 1d: Peak-stage & mature-age Year-0 cast fate roll on isolated game_seed-mixed stream (Rule 4b, AC-NB-07).
	# Authored p.fates[r] takes precedence over fate_start_share[r] with 0 RNG draws (PE-B05, AC-PE-19).
	# Mature-age cast (age > age_min[r] + T_stage[r]) pre-roll fate_start_share[r] without altering authored stage/build.
	# Optional authored `bt_fate_chance` (in build or person record) overrides fate_start_share[r] cleanly on the same stream.
	var people_cfg: Dictionary = gd.world_gen().get("people", {})
	var age_mins: Array = people_cfg.get("age_min_by_realm", [])
	var min_age: float = float(age_mins[c.realm_index]) if c.realm_index < age_mins.size() else 0.0
	var is_mature_cast: bool = c.age > min_age + BuildGenerator.realm_climb_years(gd, c.realm_index)
	var is_peak_stage: bool = c.stage == gd.stage_count(c.realm_index) - 1
	var custom_q_raw: Variant = b.get("bt_fate_chance", p.get("bt_fate_chance", null))
	var custom_q: float = float(custom_q_raw) if custom_q_raw != null else -1.0
	var q0: Array = ProgressionEdges.config(gd).npc.get("fate_start_share", [])
	if (is_peak_stage or is_mature_cast) and c.realm_index < gd.realms().size() - 1:
		var af: Variant = ProgressionEdges.authored_fate(p, c.realm_index)
		if af != null:
			c.bt_fate = {"realm": c.realm_index, "ok": bool(af), "authored": true}
		elif custom_q >= 0.0 or c.realm_index < q0.size():
			var q_eff: float = clampf(custom_q, 0.0, 1.0) if custom_q >= 0.0 else float(q0[c.realm_index])
			var fate_rng := RandomNumberGenerator.new()
			fate_rng.seed = RngUtils.stable_hash("%s:cast_fate:%s" % [game_seed, str(p.key)])
			c.bt_fate = {"realm": c.realm_index, "ok": fate_rng.randf() < q_eff}
	# Step 2: Cultivation techniques
	var main: Dictionary = b.get("main", {})
	_learn(gd, db, items, c, str(main.get("tech", "")), int(main.get("layer", 1)), true)
	var aux: Array = b.get("aux", [])
	for i in mini(aux.size(), c.aux_tech.size()):
		var id: String = _learn(gd, db, items, c, str(aux[i].get("tech", "")), int(aux[i].get("layer", 1)), false)
		if id != "":
			c.aux_tech[i] = id
	# Step 2b: Authored & Core Formation+ deterministic cast Way assignment (dao.md Rule 11, Formulas D3).
	# Uses constant seed "cast" (not game_seed) so every cast elder's Way & build_sig are seed-independent (AC-PR-58).
	if not c.is_player:
		var raw_canon: Variant = b.get("canonical_dao", p.get("canonical_dao", ""))
		if raw_canon != null:
			c.canonical_dao = str(raw_canon).strip_edges()
		var raw_facet: Variant = b.get("dao_facet", p.get("dao_facet", ""))
		if raw_facet != null:
			c.dao_facet = str(raw_facet).strip_edges()
		var raw_scripted: Variant = b.get("scripted_dao", p.get("scripted_dao", null))
		if raw_scripted is Dictionary and not (raw_scripted as Dictionary).is_empty():
			c.scripted_dao = Character.normalize_scripted_dao(raw_scripted)
		var fallback_alpha: String = str(b.get("alpha_way_id", p.get("alpha_way_id", ""))).strip_edges()
		if b.has("ways_unlocked") or p.has("ways_unlocked"):
			var raw_wu: Variant = b["ways_unlocked"] if b.has("ways_unlocked") else p["ways_unlocked"]
			var norm_wu: Array = Character.normalize_ways_unlocked(raw_wu)
			var resolved_wu: Array = []
			var seen_wu: Dictionary = {}
			for wid_v in norm_wu:
				var live_id: String = DaoWay.resolve_live_way_id(gd, str(wid_v), fallback_alpha)
				if live_id != "" and not seen_wu.has(live_id):
					seen_wu[live_id] = true
					resolved_wu.append(live_id)
			if not resolved_wu.is_empty() and c.canonical_dao != "":
				var live_canon: String = DaoWay.resolve_live_way_id(gd, c.canonical_dao, "")
				if live_canon != "":
					resolved_wu = [live_canon]
			c.ways_unlocked = resolved_wu
			if not c.ways_unlocked.is_empty():
				DaoWay.log_npc_way_fact(db, gd, c.id, c.name, c.location_id, c.realm_index, str(c.ways_unlocked[0]), year, 0)
		elif c.realm_index >= 2 and c.scripted_dao.is_empty() and bool(b.get("roll_dao_way", true)):
			DaoWay.npc_roll_way(c, gd, db, "cast", null, year, 0)
	# Step 3: Đạo Đồ (strictly BEFORE gear equipping so tree than_thuc_pct, artifact_slots, and Caps #2/#3 are live)
	var tb: Dictionary = b.get("tree", {})
	var start_id: String = str(tb.get("start", ""))
	var start: int = int(tree.starts.get(start_id, -1)) if start_id != "" else tree.npc_start(c.linh_can, gd)
	if start < 0:
		start = tree.npc_start(c.linh_can, gd)
	c.tree_nodes = [start] if start >= 0 else []
	var pts_total: int = builds.tree_points_for(c.realm_index, c.stage)
	var split: Dictionary = DaoWay.npc_point_split(c, gd, pts_total)
	c.tree_points = int(split.map_points)
	var exception: String = str(p.get("exception", ""))
	BuildGenerator.open_tree_targets(c, gd, tree, Array(tb.get("targets", [])))
	if c.tree_points > 0 and sect_id != "" and not BuildGenerator.is_lineage_exempt(c, exception):
		var srec: Dictionary = db.get_record("sects", sect_id)
		var lin_v: Variant = srec.get("lineage", null)
		if lin_v is Dictionary:
			var route: Array = Array((lin_v as Dictionary).get("tree_route", []))
			if not route.is_empty():
				BuildGenerator.open_tree_targets(c, gd, tree, route)
	if c.tree_points > 0:
		# Wall-clock budget disabled (0.0) for deterministic cast/export/CI builds (ADR-0014, Rule 5c).
		builds.allocate(c, rng, leftover_focus(gd, c, start_id), {}, 0.0)
	# Step 4: Gear (base-slot fast path + lazy combat pre-item StatSheet; AC-NB-18 QR 1-worn / 2nd-held)
	var nb_cfg: Dictionary = gd.world_gen().get("npc_builds", {})
	var qr_equip_cap: int = mini(int(nb_cfg.get("artifacts_base", 1)), int(nb_cfg.get("artifacts_max", 3)))
	var eq_cfg: Dictionary = gd.artifacts_file().equip
	var base_slots: Dictionary = eq_cfg.base_slots
	var slot_roles: Dictionary = eq_cfg.slot_roles
	var base_names: Array = base_slots.keys()
	var by_realm: Array = eq_cfg.extra_slots_by_realm
	var realm_extra: int = int(by_realm[clampi(c.realm_index, 0, by_realm.size() - 1)])
	var no_neg_slots: bool = not bool(BuildGenerator.gd_slot_risks(gd)["has_neg"]) and BuildGenerator.tree_slot_flags(tree)[1].is_empty()
	var extra_used: int = 0
	var used_base := {}
	var pre_sheet: StatSheet = null
	for g in b.get("gear", []):
		var art: Dictionary = _make_gear_item(gd, db, items, rng, c, g, year)
		if art.is_empty():
			continue
		art["owner_id"] = c.id
		var aid: String = db.add("items", art)
		# Item Database rule 22e / npc-builds.md Rule 4d (AC-NB-18): Qi Refining cast equip at most n_start(0) == 1
		# piece at world start; extra pieces remain in WorldDB as unequipped Held inventory until FE breakthrough.
		if c.realm_index == 0 and c.equipped.size() >= qr_equip_cap:
			continue
		var slot: String = ""
		for bslot in base_names:
			var bsn: String = str(bslot)
			if int(used_base.get(bsn, 0)) < int(base_slots[bslot]) and BuildGenerator.art_fits_base_slot(gd, slot_roles, art, bsn):
				slot = bsn
				used_base[bsn] = int(used_base.get(bsn, 0)) + 1
				break
		if slot == "":
			if no_neg_slots and extra_used < realm_extra:
				slot = EquipSlots.EXTRA
			else:
				if pre_sheet == null:
					pre_sheet = StatSheet.build_combat_pre_item(c, gd, db, tree)
				slot = EquipSlots.slot_for(c, gd, db, pre_sheet, art)
		if slot != "":
			if slot == EquipSlots.EXTRA:
				extra_used += 1
			c.equipped.append(aid)
			c.equip_slots[aid] = slot
	for hg in b.get("held_gear", []):
		var hart: Dictionary = _make_gear_item(gd, db, items, rng, c, hg, year)
		if hart.is_empty():
			continue
		hart["owner_id"] = c.id
		db.add("items", hart)
	# Step 5: Craft mastery skills + authored cast craft-calling backfill (Rule 8, AC-NB-16)
	for sk in b.get("skills", {}):
		c.skills[str(sk)] = {"level": int(b.skills[sk]), "xp": 0.0}
	var calling_map: Dictionary = nb_cfg.get("calling_skills", BuildGenerator.default_calling_skills())
	var lv_base: int = int(nb_cfg.get("skill_level_base", 1))
	var lv_min: int = int(nb_cfg.get("skill_level_min", 1))
	var lv_max: int = maxi(lv_min, int(nb_cfg.get("skill_level_max", 9)))
	var floor_lv: int = clampi(lv_base + c.realm_index, lv_min, lv_max)
	var calling_id: String = str(c.npc_traits.get("calling", ""))
	var call_sk: String = str(calling_map.get(calling_id, ""))
	if call_sk != "" and c.skill_level(call_sk) < floor_lv:
		c.skills[call_sk] = {"level": floor_lv, "xp": 0.0}
	# Step 6: High-realm Core Formation+ Natal Treasure attunement (Rule 7, F5, AC-NB-15)
	# and Phase B4 flag-gated Combat Formation Diagram (#17) + Talisman Pouch (#18) (Rules 9a-b, AC-NB-21..22)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var now_s: int = Ties.now(db) if db.has_record("world", "w_clock") else year * spy
	BuildGenerator.attune_npc_natal(c, gd, db, tree, now_s, false, pre_sheet)
	var post_sheet: StatSheet = null
	var authored_diag: Variant = b.get("diagram", null)
	if authored_diag is Dictionary and not (authored_diag as Dictionary).is_empty():
		c.diagram = (authored_diag as Dictionary).duplicate(true)
	elif gd.registry != null and gd.registry.has_file(Diagrams.FILE) and bool(Diagrams.cfg(gd).get("npc_use", false)):
		post_sheet = pre_sheet.clone_and_apply_items(c, gd, db) if pre_sheet != null else StatSheet.build_combat(c, gd, db, tree)
		c.diagram = BuildGenerator.select_npc_diagram(c, gd, db, post_sheet, tree)
	BuildGenerator.populate_talisman_pouch(c, gd, db, items, game_seed, false)
	var fresh: Dictionary = c.to_dict()
	fresh["created_by"] = "cast"
	if exception != "":
		fresh["exception"] = exception
	if p.has("fates") and p.fates != null:
		fresh["fates"] = p.fates.duplicate(true) if (p.fates is Dictionary or p.fates is Array) else p.fates
	if post_sheet == null and pre_sheet != null:
		post_sheet = pre_sheet.clone_and_apply_items(c, gd, db)
	fresh["power"] = builds.power_and_cache(c, fresh, post_sheet)
	db.put("people", fresh)
	return c


static func _make_gear_item(gd: GameData, db: WorldDB, items: ItemFactory, rng: RandomNumberGenerator, c: Character, g: Variant, year: int) -> Dictionary:
	if not (g is Dictionary):
		return {}
	var gd_entry: Dictionary = g as Dictionary
	var art: Dictionary
	if gd_entry.has("named"):
		var tpl: Dictionary = gd.named_item(str(gd_entry.named))
		if BuildGenerator.is_record_npc_forbidden(gd, tpl):
			return {}
		art = items.named_artifact(str(gd_entry.named), c.realm_index, db, year)
	else:
		art = items.artifact(rng, c.realm_index, int(gd_entry.get("grade", 1)), str(gd_entry.get("element", "none")), str(gd_entry.get("base", "")))
	if art.is_empty() or BuildGenerator.is_record_npc_forbidden(gd, art):
		return {}
	return art


## Technique ids a build named that the catalogue lacks, in order (ADR-0009 decision 8; tests read it).
static var unknown_ids: Array = []
static var _tpl_cache: Dictionary = {}


static func _templates(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var key: int = gd.get_instance_id()
	var cp_file: Dictionary = gd.cong_phap_file()
	var hit: Variant = _tpl_cache.get(key, null)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(key) and is_same(instance_from_id(key), gd) and is_same(hd.get("src", null), cp_file):
			return hd["by_id"] as Dictionary
	var by_id: Dictionary = {}
	for t in cp_file.get("templates", []):
		var tid: String = str(t.id)
		if not by_id.has(tid):
			by_id[tid] = t
	if _tpl_cache.size() >= 64:
		var dead: Array = []
		for cid in _tpl_cache:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_tpl_cache.erase(cid)
		if _tpl_cache.size() >= 64:
			_tpl_cache.clear()
	_tpl_cache[key] = {"src": cp_file, "by_id": by_id}
	return by_id


static func _learn(gd: GameData, db: WorldDB, items: ItemFactory, c: Character, tech_id: String, layer: int, is_main: bool) -> String:
	if tech_id == "":
		return ""
	var t: Dictionary = _templates(gd).get(tech_id, {})
	if not t.is_empty():
		var cp: Dictionary = items.manual_from_template(t)
		cp["owner_id"] = c.id
		db.add("items", cp)
		CongPhap.learn(c, cp)
		var id: String = str(cp.tech_id)
		c.techniques[id]["layer"] = clampi(layer, 1, int(cp.layers))
		if is_main:
			c.main_tech = id
		return id
	# ADR-0009 decision 8: an unknown id is reported, never dropped silently
	unknown_ids.append(tech_id)
	push_warning("CastBuilds: technique %s is not in the catalogue; %s learns nothing in its place" % [tech_id, c.name])
	return ""
