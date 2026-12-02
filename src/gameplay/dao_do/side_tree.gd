class_name SideTree
extends RefCounted
## Đạo Đồ Side-Trees (`m2-gd-007`, ADR-0004): cultivation-technique and tree-bearing item mini-trees
## sharing the single Đạo Đồ point pool (`points_total - open_dao_marks - side_tree_points_spent - way_points_spent`,
## no refunds/respec).
##
## Definitions load strictly through `DataRegistry`/`GameData` (`assets/data/dao_do_side_trees.json`,
## `schema_version: 1`). Never mutates `assets/data/dao_do_map.json`.
## Active modifiers enter `StatSheet.build()` under source `"Side-Tree: <tree> — <node> R<rank>"`.
##
## Usage:
## [codeblock]
## var trees: Array = SideTree.trees_for(character, gd, db)
## var res: Dictionary = SideTree.apply_allocations(character, gd, db, trees[0].tree_id, ["root", "edge_1"])
## var mods: Array = SideTree.collect_mods(character, gd, db)
## [/codeblock]

## Data file stem registered by DataRegistry (`assets/data/dao_do_side_trees.json`).
const DATA_FILE := "dao_do_side_trees"
const KIND_TECHNIQUE := "technique"
const KIND_ITEM := "item"
const TREE_PREFIX_TECH := "tech:"
const TREE_PREFIX_ITEM := "item:"


## Returns the frozen `dao_do_side_trees.json` root dictionary from [param gd], or `{}` if absent.
static func data(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(DATA_FILE):
		return {}
	return gd.file(DATA_FILE)


## Returns one side-tree template dictionary by [param template_id], or `{}` if unknown.
static func template(gd: GameData, template_id: String) -> Dictionary:
	if template_id == "":
		return {}
	var templates: Variant = data(gd).get("templates", {})
	if templates is Dictionary and (templates as Dictionary).has(template_id):
		var t: Variant = (templates as Dictionary)[template_id]
		return t as Dictionary if t is Dictionary else {}
	return {}


## Resolves the template ID for a cultivated technique (`c.techniques[tech_key]`).
static func resolve_tech_template_id(gd: GameData, tech_key: String, def: Dictionary) -> String:
	var root: Dictionary = data(gd)
	if root.is_empty():
		return ""
	var templates: Dictionary = Dictionary(root.get("templates", {}))
	var explicit: String = str(def.get("side_tree_template", ""))
	if explicit != "" and templates.has(explicit):
		return explicit
	var bindings: Dictionary = Dictionary(root.get("tech_bindings", {}))
	var tid: String = str(def.get("tech_id", tech_key))
	if bindings.has(tech_key) and templates.has(str(bindings[tech_key])):
		return str(bindings[tech_key])
	if bindings.has(tid) and templates.has(str(bindings[tid])):
		return str(bindings[tid])
	var tkind: String = str(def.get("tech_kind", "main"))
	if tkind == "body" and templates.has("tech_body"):
		return "tech_body"
	var names: Array = Array(def.get("names", []))
	for raw_el in names:
		var el: String = str(raw_el)
		var cand: String = "tech_" + el
		if templates.has(cand):
			return cand
	return "tech_general" if templates.has("tech_general") else ""


## Resolves the template ID for an item record, or `""` when the item does not bear a side tree.
static func resolve_item_template_id(gd: GameData, item: Dictionary) -> String:
	if item.is_empty() or item.has("destroyed_year"):
		return ""
	var root: Dictionary = data(gd)
	if root.is_empty():
		return ""
	var templates: Dictionary = Dictionary(root.get("templates", {}))
	var explicit: String = str(item.get("side_tree_template", ""))
	if explicit != "" and templates.has(explicit):
		return explicit
	if str(item.get("kind", "")) != "artifact":
		return ""
	var named_id: String = str(item.get("named", ""))
	var item_bindings: Dictionary = Dictionary(root.get("item_bindings", {}))
	if named_id != "" and item_bindings.has(named_id):
		var bound: String = str(item_bindings[named_id])
		if templates.has(bound):
			return bound
	var min_grade: int = int(root.get("min_item_grade_for_tree", 2))
	var grade: int = int(item.get("grade", 0))
	var is_named: bool = named_id != ""
	var named_def: Dictionary = gd.named_item(named_id) if (is_named and gd != null) else {}
	if not is_named and grade < min_grade:
		return ""
	if is_named and grade < 1:
		grade = int(named_def.get("grade", 1))
	var fam_map: Dictionary = Dictionary(root.get("item_family_templates", {}))
	var fam: String = str(item.get("family", named_def.get("family", "")))
	if fam != "" and fam_map.has(fam) and templates.has(str(fam_map[fam])):
		return str(fam_map[fam])
	var base_map: Dictionary = Dictionary(root.get("item_base_templates", {}))
	var base_id: String = str(item.get("base", named_def.get("base", "")))
	if base_id != "" and base_map.has(base_id) and templates.has(str(base_map[base_id])):
		return str(base_map[base_id])
	return "item_vessel" if templates.has("item_vessel") else ""


## Total Đạo Đồ points spent across all side trees on [param c].
static func points_spent_total(c: Character) -> int:
	if c == null:
		return 0
	var total: int = 0
	for tid in c.side_tree_ranks:
		var rm: Variant = c.side_tree_ranks[tid]
		if rm is Dictionary:
			for nid in (rm as Dictionary):
				total += maxi(0, int((rm as Dictionary)[nid]))
	return total


## Total points spent inside one side tree [param tree_id] on [param c].
static func points_spent_in(c: Character, tree_id: String) -> int:
	if c == null or not c.side_tree_ranks.has(tree_id):
		return 0
	var rm: Variant = c.side_tree_ranks[tree_id]
	if not (rm is Dictionary):
		return 0
	var total: int = 0
	for nid in (rm as Dictionary):
		total += maxi(0, int((rm as Dictionary)[nid]))
	return total


## Shared point budget summary for [param c]:
## `unspent == points_total - open_dao_marks - side_tree_points_spent - way_points_spent`.
static func shared_point_budget(c: Character, tree: DaoDoTree = null, gd: GameData = null) -> Dictionary:
	if c == null:
		return {"points_total": 0, "open_dao_marks": 0, "side_tree_points_spent": 0, "way_points_spent": 0, "unspent": 0}
	var start_id: int = tree.start_of_character(c) if tree != null else -1
	var open_marks: int = 0
	for a in c.tree_nodes:
		var nid: int = int(a)
		if start_id >= 0:
			if nid != start_id:
				open_marks += 1
		else:
			open_marks += 1
	if start_id < 0 and not c.tree_nodes.is_empty():
		open_marks = maxi(0, c.tree_nodes.size() - 1)
	var side_spent: int = points_spent_total(c)
	var way_spent: int = DaoWay.points_spent_total(c, gd)
	var unspent: int = maxi(0, c.tree_points)
	var total: int = unspent + open_marks + side_spent + way_spent
	return {
		"points_total": total,
		"open_dao_marks": open_marks,
		"side_tree_points_spent": side_spent,
		"way_points_spent": way_spent,
		"unspent": unspent,
	}


## Deterministic list of every side tree currently held by [param c] (cultivated techniques first,
## then tree-bearing items owned in [param db]). Pure read-only.
static func trees_for(c: Character, gd: GameData, db: WorldDB = null) -> Array:
	var out: Array = []
	if c == null or gd == null or data(gd).is_empty():
		return out
	# 1. Cultivated techniques (main -> second -> aux -> remaining sorted keys)
	var ordered_techs: Array[String] = []
	var seen_techs: Dictionary = {}
	for sk in CongPhap.slotted(c):
		var s: String = str(sk)
		if s != "" and c.techniques.has(s) and not seen_techs.has(s):
			seen_techs[s] = true
			ordered_techs.append(s)
	var rest_techs: Array = c.techniques.keys()
	rest_techs.sort()
	for tk in rest_techs:
		var ks: String = str(tk)
		if not seen_techs.has(ks):
			seen_techs[ks] = true
			ordered_techs.append(ks)
	for tech_key in ordered_techs:
		var entry: Variant = c.techniques.get(tech_key, null)
		if not (entry is Dictionary):
			continue
		var def: Dictionary = Dictionary((entry as Dictionary).get("def", {}))
		var tmpl_id: String = resolve_tech_template_id(gd, tech_key, def)
		var tmpl: Dictionary = template(gd, tmpl_id)
		if tmpl.is_empty():
			continue
		var tree_id: String = TREE_PREFIX_TECH + tech_key
		var slot_label: String = "Main Technique" if c.main_tech == tech_key else (
			"Second Main" if c.second_tech == tech_key else (
				"Auxiliary" if c.aux_tech.has(tech_key) else "Known Technique"))
		var tech_name: String = str(def.get("name", tech_key))
		out.append(_build_tree_descriptor(c, tree_id, KIND_TECHNIQUE, tech_key, tech_name, slot_label,
			true, "", tmpl))

	# 2. Tree-bearing items owned by `c` (equipped first, then sorted by item id)
	if db != null and c.id != "":
		var owned: Array = db.items_of(c.id)
		var equipped_set: Dictionary = {}
		for eid in c.equipped:
			equipped_set[str(eid)] = true
		owned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ea: bool = equipped_set.has(str(a.get("id", "")))
			var eb: bool = equipped_set.has(str(b.get("id", "")))
			if ea != eb:
				return ea
			return str(a.get("id", "")) < str(b.get("id", "")))
		for raw_item in owned:
			if not (raw_item is Dictionary):
				continue
			var item: Dictionary = raw_item as Dictionary
			var tmpl_id: String = resolve_item_template_id(gd, item)
			if tmpl_id == "":
				continue
			var tmpl: Dictionary = template(gd, tmpl_id)
			if tmpl.is_empty():
				continue
			var iid: String = str(item.get("id", ""))
			if iid == "":
				continue
			var tree_id: String = TREE_PREFIX_ITEM + iid
			var item_name: String = str(item.get("name", iid))
			var is_eq: bool = equipped_set.has(iid)
			var slot_label: String = "Equipped Treasure" if is_eq else "Held Treasure"
			out.append(_build_tree_descriptor(c, tree_id, KIND_ITEM, iid, item_name, slot_label,
				true, "", tmpl))
	return out


## Resolves one held side tree descriptor by [param tree_id], or `{}` if unavailable.
static func tree_for(c: Character, gd: GameData, db: WorldDB, tree_id: String) -> Dictionary:
	for td in trees_for(c, gd, db):
		if str((td as Dictionary).get("tree_id", "")) == tree_id:
			return td as Dictionary
	return {}


static func _build_tree_descriptor(c: Character, tree_id: String, kind: String, source_id: String,
		display_name: String, badge: String, active: bool, inactive_reason: String, tmpl: Dictionary) -> Dictionary:
	var ranks_src: Dictionary = {}
	if c.side_tree_ranks.has(tree_id) and c.side_tree_ranks[tree_id] is Dictionary:
		for k in (c.side_tree_ranks[tree_id] as Dictionary):
			var r: int = maxi(0, int((c.side_tree_ranks[tree_id] as Dictionary)[k]))
			if r > 0:
				ranks_src[str(k)] = r
	var nodes_arr: Array = []
	var max_pts: int = 0
	var spent: int = 0
	for raw_n in Array(tmpl.get("nodes", [])):
		if not (raw_n is Dictionary):
			continue
		var nd: Dictionary = (raw_n as Dictionary).duplicate(true)
		var nid: String = str(nd.get("id", ""))
		var mr: int = maxi(1, int(nd.get("max_rank", 1)))
		var cur: int = mini(mr, int(ranks_src.get(nid, 0)))
		nd["max_rank"] = mr
		nd["rank"] = cur
		max_pts += mr
		spent += cur
		nodes_arr.append(nd)
	return {
		"tree_id": tree_id,
		"kind": kind,
		"source_id": source_id,
		"name": display_name,
		"badge": badge,
		"template_id": str(tmpl.get("id", "")),
		"template_title": str(tmpl.get("title", "")),
		"subtitle": str(tmpl.get("subtitle", "")),
		"element": str(tmpl.get("element", "kim")),
		"active": active,
		"inactive_reason": inactive_reason,
		"ranks": ranks_src,
		"points_spent": spent,
		"max_points": max_pts,
		"nodes": nodes_arr,
	}


## Validates allocating +1 rank to [param node_id] inside [param tree_id] given [param current_ranks].
## Returns `{ok, reason, next_rank, max_rank, node, tree}`.
static func can_allocate_step(c: Character, gd: GameData, db: WorldDB, tree_id: String, node_id: String,
		current_ranks: Dictionary = {}) -> Dictionary:
	if c == null or gd == null:
		return {"ok": false, "reason": "No character or data available."}
	var td: Dictionary = tree_for(c, gd, db, tree_id)
	if td.is_empty():
		return {"ok": false, "reason": "Side tree '%s' is not available on this character." % tree_id}
	var ranks: Dictionary = current_ranks if not current_ranks.is_empty() else Dictionary(td.get("ranks", {}))
	var node_map: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		node_map[str(nd.get("id", ""))] = nd
	if not node_map.has(node_id):
		return {"ok": false, "reason": "Unknown side-tree node '%s'." % node_id}
	var target: Dictionary = node_map[node_id] as Dictionary
	var max_rank: int = maxi(1, int(target.get("max_rank", 1)))
	var cur_rank: int = maxi(0, int(ranks.get(node_id, 0)))
	if cur_rank >= max_rank:
		return {"ok": false, "reason": "Node '%s' is already at maximum rank (%d/%d)." % [str(target.get("name", node_id)), cur_rank, max_rank]}
	var parents: Array = Array(target.get("parents", []))
	if not parents.is_empty():
		var adj_ok: bool = false
		for p in parents:
			if int(ranks.get(str(p), 0)) >= 1:
				adj_ok = true
				break
		if not adj_ok:
			return {"ok": false, "reason": "Node '%s' requires an adjacent parent node first." % str(target.get("name", node_id))}
	return {
		"ok": true,
		"reason": "",
		"next_rank": cur_rank + 1,
		"max_rank": max_rank,
		"node": target,
		"tree": td,
	}


## Validates an ordered batch [param allocations] (Array of node IDs, each +1 rank) all-or-nothing
## against shared unspent points, parent adjacency, and rank caps. Pure read-only.
static func validate_allocations(c: Character, gd: GameData, db: WorldDB, tree_id: String, allocations: Array) -> Dictionary:
	if c == null or gd == null:
		return {"ok": false, "reason": "No character or data available.", "lines": ["No character or data available."]}
	if allocations.is_empty():
		return {"ok": false, "reason": "No side-tree allocations specified.", "lines": ["No side-tree allocations specified."]}
	var td: Dictionary = tree_for(c, gd, db, tree_id)
	if td.is_empty():
		var msg: String = "Side tree '%s' is not available on this character." % tree_id
		return {"ok": false, "reason": msg, "lines": [msg]}
	var cost: int = allocations.size()
	if cost > c.tree_points:
		var msg: String = "Plan costs %d points; you have %d." % [cost, c.tree_points]
		return {"ok": false, "reason": msg, "lines": [msg]}
	var node_map: Dictionary = {}
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		node_map[str(nd.get("id", ""))] = nd
	var sim_ranks: Dictionary = Dictionary(td.get("ranks", {})).duplicate(true)
	var steps: Array = []
	for raw_nid in allocations:
		var nid: String = str(raw_nid)
		if not node_map.has(nid):
			var msg: String = "Unknown side-tree node '%s'." % nid
			return {"ok": false, "reason": msg, "failed_node": nid, "lines": [msg]}
		var target: Dictionary = node_map[nid] as Dictionary
		var max_rank: int = maxi(1, int(target.get("max_rank", 1)))
		var cur_rank: int = maxi(0, int(sim_ranks.get(nid, 0)))
		if cur_rank >= max_rank:
			var msg: String = "Node '%s' is already at maximum rank (%d/%d)." % [str(target.get("name", nid)), cur_rank, max_rank]
			return {"ok": false, "reason": msg, "failed_node": nid, "lines": [msg]}
		var parents: Array = Array(target.get("parents", []))
		if not parents.is_empty():
			var adj_ok: bool = false
			for p in parents:
				if int(sim_ranks.get(str(p), 0)) >= 1:
					adj_ok = true
					break
			if not adj_ok:
				var msg: String = "Node '%s' requires an adjacent parent node first." % str(target.get("name", nid))
				return {"ok": false, "reason": msg, "failed_node": nid, "lines": [msg]}
		var next_rank: int = cur_rank + 1
		sim_ranks[nid] = next_rank
		steps.append({"node_id": nid, "name": str(target.get("name", nid)), "rank": next_rank, "max_rank": max_rank})
	return {
		"ok": true,
		"reason": "",
		"cost": cost,
		"final_ranks": sim_ranks,
		"steps": steps,
		"tree": td,
	}


## Applies [param allocations] atomically (all-or-nothing) on [param c], deducting from the shared
## Đạo Đồ point pool (`c.tree_points`) with zero refunds/respec.
static func apply_allocations(c: Character, gd: GameData, db: WorldDB, tree_id: String, allocations: Array) -> Dictionary:
	var v: Dictionary = validate_allocations(c, gd, db, tree_id, allocations)
	if not bool(v.get("ok", false)):
		return v
	var cost: int = int(v.get("cost", 0))
	var final_ranks: Dictionary = Dictionary(v.get("final_ranks", {}))
	c.side_tree_ranks[tree_id] = final_ranks.duplicate(true)
	c.tree_points -= cost
	var td: Dictionary = Dictionary(v.get("tree", {}))
	var tname: String = str(td.get("name", tree_id))
	var lines: Array = []
	for st in Array(v.get("steps", [])):
		var sd: Dictionary = st as Dictionary
		lines.append("Side-Tree %s: %s R%d/%d (-1 pt)." % [tname, str(sd.get("name", "")), int(sd.get("rank", 1)), int(sd.get("max_rank", 1))])
	return {
		"ok": true,
		"reason": "",
		"tree_id": tree_id,
		"spent": cost,
		"points_left": c.tree_points,
		"steps": Array(v.get("steps", [])),
		"lines": lines,
	}


## Formats the canonical StatSheet modifier source string for a side-tree node rank:
## `"Side-Tree: <tree> — <node> R<rank>"`.
static func source_name(tree_name: String, node_name: String, rank: int) -> String:
	return "Side-Tree: %s — %s R%d" % [tree_name, node_name, rank]


## Collects all active side-tree modifiers for [param c] in deterministic order:
## Array of `{source, stat, value, scope, kind, tree_kind}`.
## Only trees currently held by [param c] (known technique or owned non-destroyed item) contribute.
static func collect_mods(c: Character, gd: GameData, db: WorldDB = null, kind_filter: String = "") -> Array:
	var out: Array = []
	if c == null or gd == null or c.side_tree_ranks.is_empty() or data(gd).is_empty():
		return out
	var tree_ids: Array = c.side_tree_ranks.keys()
	tree_ids.sort()
	for raw_tid in tree_ids:
		var tid: String = str(raw_tid)
		var ranks_v: Variant = c.side_tree_ranks.get(tid, null)
		if not (ranks_v is Dictionary) or (ranks_v as Dictionary).is_empty():
			continue
		var ranks: Dictionary = ranks_v as Dictionary
		var tkind: String = ""
		var tname: String = ""
		var tmpl_id: String = ""
		if tid.begins_with(TREE_PREFIX_TECH):
			tkind = KIND_TECHNIQUE
			if kind_filter != "" and kind_filter != tkind:
				continue
			var tech_key: String = tid.substr(TREE_PREFIX_TECH.length())
			if not c.techniques.has(tech_key):
				continue
			var entry: Variant = c.techniques.get(tech_key, null)
			if not (entry is Dictionary):
				continue
			var def: Dictionary = Dictionary((entry as Dictionary).get("def", {}))
			tname = str(def.get("name", tech_key))
			tmpl_id = resolve_tech_template_id(gd, tech_key, def)
		elif tid.begins_with(TREE_PREFIX_ITEM):
			tkind = KIND_ITEM
			if kind_filter != "" and kind_filter != tkind:
				continue
			var item_id: String = tid.substr(TREE_PREFIX_ITEM.length())
			if db == null:
				continue
			var item: Dictionary = db.get_record("items", item_id)
			if item.is_empty() or item.has("destroyed_year") or str(item.get("owner_id", "")) != c.id:
				continue
			tname = str(item.get("name", item_id))
			tmpl_id = resolve_item_template_id(gd, item)
		else:
			continue
		var tmpl: Dictionary = template(gd, tmpl_id)
		if tmpl.is_empty():
			continue
		for raw_n in Array(tmpl.get("nodes", [])):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			var nid: String = str(nd.get("id", ""))
			var mr: int = maxi(1, int(nd.get("max_rank", 1)))
			var rk: int = clampi(int(ranks.get(nid, 0)), 0, mr)
			if rk <= 0:
				continue
			var nname: String = str(nd.get("name", nid))
			var src: String = source_name(tname, nname, rk)
			for raw_m in Array(nd.get("mods", [])):
				if not (raw_m is Dictionary):
					continue
				var m: Dictionary = raw_m as Dictionary
				var stat: String = str(m.get("stat", ""))
				if stat == "":
					continue
				var val: float = float(m.get("value", 0.0)) * float(rk)
				if val == 0.0:
					continue
				out.append({
					"source": src,
					"stat": stat,
					"value": val,
					"scope": Array(m.get("scope", [])),
					"kind": StatSheet.KIND_TREE,
					"tree_kind": tkind,
				})
	return out


## Adds all active side-tree modifiers for [param c] straight into [param sheet].
## Zero-cost O(1) fast-exit when `c.side_tree_ranks` is empty (preserves `< 0.5 ms` StatSheet budget).
static func add_mods_to_sheet(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, kind_filter: String = "") -> void:
	if c == null or sheet == null or c.side_tree_ranks.is_empty():
		return
	for m in collect_mods(c, gd, db, kind_filter):
		sheet.add_mod(str(m.source), str(m.stat), float(m.value), str(m.kind), Array(m.scope))
