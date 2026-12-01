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
		var authored_traits: Dictionary = p.get("traits", {})
		c.npc_traits = NpcTraits.from_authored(gd, authored_traits, year * 4)
		var tmp_rec := {"npc_traits": c.npc_traits}
		NpcTraits.grant_authored(gd, tmp_rec, Array(authored_traits.get("gained", [])), year * 4)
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
	# Step 1d: Peak-stage mature fate roll on isolated game_seed-mixed stream (Rule 4b, AC-NB-07).
	# Authored p.fates[r] takes precedence over fate_start_share[r] with 0 RNG draws (PE-B05, AC-PE-19).
	var q0: Array = ProgressionEdges.config(gd).npc.get("fate_start_share", [])
	if c.stage == gd.stage_count(c.realm_index) - 1 and c.realm_index < gd.realms().size() - 1:
		var af: Variant = ProgressionEdges.authored_fate(p, c.realm_index)
		if af != null:
			c.bt_fate = {"realm": c.realm_index, "ok": bool(af), "authored": true}
		elif c.realm_index < q0.size():
			var fate_rng := RandomNumberGenerator.new()
			fate_rng.seed = RngUtils.stable_hash("%s:cast_fate:%s" % [game_seed, str(p.key)])
			c.bt_fate = {"realm": c.realm_index, "ok": fate_rng.randf() < float(q0[c.realm_index])}
	var rec: Dictionary = c.to_dict()
	rec["created_by"] = "cast"
	if p.has("fates") and p.fates != null:
		rec["fates"] = p.fates.duplicate(true) if (p.fates is Dictionary or p.fates is Array) else p.fates
	db.put("people", rec)
	# Step 2: Cultivation techniques
	var main: Dictionary = b.get("main", {})
	_learn(gd, db, items, c, str(main.get("tech", "")), int(main.get("layer", 1)), true)
	var aux: Array = b.get("aux", [])
	for i in mini(aux.size(), c.aux_tech.size()):
		var id: String = _learn(gd, db, items, c, str(aux[i].get("tech", "")), int(aux[i].get("layer", 1)), false)
		if id != "":
			c.aux_tech[i] = id
	# Step 3: Đạo Đồ (strictly BEFORE gear equipping so tree than_thuc_pct, artifact_slots, and Caps #2/#3 are live)
	var tb: Dictionary = b.get("tree", {})
	var start_id: String = str(tb.get("start", ""))
	var start: int = int(tree.starts.get(start_id, -1)) if start_id != "" else tree.npc_start(c.linh_can, gd)
	if start < 0:
		start = tree.npc_start(c.linh_can, gd)
	c.tree_nodes = [start] if start >= 0 else []
	c.tree_points = builds.tree_points_for(c.realm_index, c.stage)
	for target in tb.get("targets", []):
		if c.tree_points <= 0:
			break
		var tid: int = int(target)
		var tnd: Dictionary = tree.node(tid)
		if tnd.is_empty():
			continue
		if BuildGenerator.is_effect_npc_forbidden(gd, str(tnd.get("effect", ""))):
			continue
		if BuildGenerator.is_cap_incompatible(gd, c, int(tnd.get("cap", 0))):
			continue
		var path: Array = tree.path_to(c, gd, tid)
		var path_blocked: bool = false
		for pnid in path:
			var pnd: Dictionary = tree.node(int(pnid))
			if BuildGenerator.is_effect_npc_forbidden(gd, str(pnd.get("effect", ""))) \
					or BuildGenerator.is_cap_incompatible(gd, c, int(pnd.get("cap", 0))):
				path_blocked = true
				break
		if path_blocked:
			continue
		for nid in path:
			if c.tree_points <= 0:
				break
			var nnd: Dictionary = tree.node(int(nid))
			if BuildGenerator.is_cap_incompatible(gd, c, int(nnd.get("cap", 0))):
				break
			tree.open_node(c, int(nid), gd)
	if c.tree_points > 0:
		# Wall-clock budget disabled (0.0) for deterministic cast/export/CI builds (ADR-0014, Rule 5c).
		builds.allocate(c, rng, leftover_focus(gd, c, start_id), {}, 0.0)
	# Step 4: Gear (fresh StatSheet now includes Đạo Đồ + traits + techniques)
	var sheet := StatSheet.build(c, gd, db, tree)
	for g in b.get("gear", []):
		var art: Dictionary
		if g.has("named"):
			var tpl: Dictionary = gd.named_item(str(g.named))
			if BuildGenerator.is_record_npc_forbidden(gd, tpl):
				continue
			art = items.named_artifact(str(g.named), c.realm_index, db, year)
		else:
			art = items.artifact(rng, c.realm_index, int(g.get("grade", 1)), str(g.get("element", "none")), str(g.get("base", "")))
		if art.is_empty() or BuildGenerator.is_record_npc_forbidden(gd, art):
			continue
		art["owner_id"] = c.id
		var aid: String = db.add("items", art)
		var slot: String = EquipSlots.slot_for(c, gd, db, sheet, art)
		if slot != "":
			c.equipped.append(aid)
			c.equip_slots[aid] = slot
	# Step 5: Craft mastery skills
	for sk in b.get("skills", {}):
		c.skills[str(sk)] = {"level": int(b.skills[sk]), "xp": 0.0}
	var fresh: Dictionary = c.to_dict()
	fresh["created_by"] = "cast"
	if p.has("fates") and p.fates != null:
		fresh["fates"] = p.fates.duplicate(true) if (p.fates is Dictionary or p.fates is Array) else p.fates
	fresh["power"] = builds.power_of(c)
	db.put("people", fresh)
	return c


## Technique ids a build named that the catalogue lacks, in order (ADR-0009 decision 8; tests read it).
static var unknown_ids: Array = []
static var _tpl_cache: Dictionary = {}


static func _templates(gd: GameData) -> Dictionary:
	var key: int = gd.get_instance_id()
	if _tpl_cache.has(key):
		return _tpl_cache[key]
	var by_id: Dictionary = {}
	for t in gd.cong_phap_file().get("templates", []):
		var tid: String = str(t.id)
		if not by_id.has(tid):
			by_id[tid] = t
	_tpl_cache[key] = by_id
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
