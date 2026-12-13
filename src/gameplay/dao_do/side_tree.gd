class_name SideTree
extends RefCounted
## Đạo Đồ Side-Trees (`m2-gd-007`, ADR-0004): cultivation-technique and tree-bearing item mini-trees

## Data file stem registered by DataRegistry (`assets/data/dao_do_side_trees.json`).
const DATA_FILE := "dao_do_side_trees"
const KIND_TECHNIQUE := "technique"
const KIND_ITEM := "item"
const TREE_PREFIX_TECH := "tech:"
const TREE_PREFIX_ITEM := "item:"
## Reserved positive-int metadata key inside `c.side_tree_ranks[tree_id]` tracking actual free
## Technique Mastery points consumed in that tree (persisted cleanly by `Character.normalize_side_tree_ranks`
## without touching `SAVE_VERSION`; ensures Layer 1–2 shared points are never burned when reaching Layer 3/6).
const META_FREE_SPENT := "__free_spent__"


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
	var base_map: Dictionary = Dictionary(root.get("item_base_templates", {}))
	var base_id: String = str(item.get("base", named_def.get("base", "")))
	var base_tmpl: String = str(base_map.get(base_id, "")) if base_id != "" else ""
	if base_tmpl in ["item_blade", "item_defence"] and templates.has(base_tmpl):
		return base_tmpl
	var fam_map: Dictionary = Dictionary(root.get("item_family_templates", {}))
	var fam: String = str(item.get("family", named_def.get("family", "")))
	if fam != "" and fam_map.has(fam) and templates.has(str(fam_map[fam])):
		return str(fam_map[fam])
	if base_tmpl != "" and templates.has(base_tmpl):
		return base_tmpl
	return "item_vessel" if templates.has("item_vessel") else ""


## Total Đạo Đồ points spent across all side trees on [param c] (node ranks only; excludes metadata keys).
static func points_spent_total(c: Character) -> int:
	if c == null:
		return 0
	var total: int = 0
	for tid in c.side_tree_ranks:
		var rm: Variant = c.side_tree_ranks[tid]
		if rm is Dictionary:
			for nid in rm as Dictionary:
				if str(nid).begins_with("__"):
					continue
				total += maxi(0, int((rm as Dictionary)[nid]))
	return total


## Total points spent inside one side tree [param tree_id] on [param c] (node ranks only).
static func points_spent_in(c: Character, tree_id: String) -> int:
	if c == null or not c.side_tree_ranks.has(tree_id):
		return 0
	var rm: Variant = c.side_tree_ranks[tree_id]
	if not (rm is Dictionary):
		return 0
	var total: int = 0
	for nid in rm as Dictionary:
		if str(nid).begins_with("__"):
			continue
		total += maxi(0, int((rm as Dictionary)[nid]))
	return total


## Actual free Technique Mastery points spent inside [param tree_id] (clamped to `points_spent_in`).
static func free_spent_in(c: Character, tree_id: String) -> int:
	if c == null or not c.side_tree_ranks.has(tree_id):
		return 0
	var rm: Variant = c.side_tree_ranks[tree_id]
	if not (rm is Dictionary):
		return 0
	var raw_free: int = maxi(0, int((rm as Dictionary).get(META_FREE_SPENT, 0)))
	return mini(raw_free, points_spent_in(c, tree_id))


## Returns the dedicated free Technique Mastery point allowance for [param tree_id] on [param c] (`MP-31`).
## Technique side trees earn `1` free point at layer `>= 3` and `2` free points at layer `>= 6`
## (configured in `dao_do_side_trees.json:free_mastery_allowance`); item side trees return `0`.
static func free_allowance_for_tree(c: Character, gd: GameData, tree_id: String) -> int:
	if c == null or gd == null or not tree_id.begins_with(TREE_PREFIX_TECH):
		return 0
	var tech_key: String = tree_id.substr(TREE_PREFIX_TECH.length())
	if not c.techniques.has(tech_key):
		return 0
	var entry_v: Variant = c.techniques.get(tech_key, null)
	if not (entry_v is Dictionary):
		return 0
	var layer: int = int((entry_v as Dictionary).get("layer", 0))
	var cfg: Dictionary = Dictionary(data(gd).get("free_mastery_allowance", {}))
	if cfg.is_empty():
		return 0
	var max_per: int = maxi(0, int(cfg.get("max_per_tree", 2)))
	var by_layer: Dictionary = Dictionary(cfg.get("by_tech_layer", {}))
	var grant: int = 0
	for raw_k in by_layer:
		var req_layer: int = int(str(raw_k).to_int())
		if req_layer > 0 and layer >= req_layer:
			grant = maxi(grant, int(by_layer[raw_k]))
	return mini(grant, max_per)


## Remaining unused free Technique Mastery points on [param tree_id] for [param c].
static func free_remaining_in(c: Character, gd: GameData, tree_id: String) -> int:
	return maxi(0, free_allowance_for_tree(c, gd, tree_id) - free_spent_in(c, tree_id))


## Number of shared Đạo Đồ points actually paid inside [param tree_id] (excluding free Technique Mastery points).
static func shared_points_spent_in(c: Character, gd: GameData, tree_id: String) -> int:
	var _unused_gd := gd
	return maxi(0, points_spent_in(c, tree_id) - free_spent_in(c, tree_id))


## Total free Technique Mastery points earned across all cultivated techniques on [param c].
static func free_allowance_total(c: Character, gd: GameData) -> int:
	if c == null or gd == null:
		return 0
	var total: int = 0
	for tech_key in c.techniques:
		total += free_allowance_for_tree(c, gd, TREE_PREFIX_TECH + str(tech_key))
	return total


## Total free Technique Mastery points already spent across all side trees on [param c].
static func free_points_spent_total(c: Character, gd: GameData) -> int:
	var _unused_gd := gd
	if c == null:
		return 0
	var total: int = 0
	for raw_tid in c.side_tree_ranks:
		total += free_spent_in(c, str(raw_tid))
	return total


## Shared Đạo Đồ points spent across all side trees on [param c] (total ranks minus free Technique Mastery points).
static func shared_points_spent_total(c: Character, gd: GameData) -> int:
	if c == null:
		return 0
	if gd == null:
		return points_spent_total(c)
	var total: int = 0
	for raw_tid in c.side_tree_ranks:
		total += shared_points_spent_in(c, gd, str(raw_tid))
	return total


## Shared point budget summary for [param c]: `unspent == points_total - open_dao_marks - side_tree_points_spent - way_points_spent`.
static func shared_point_budget(c: Character, tree: DaoDoTree = null, gd: GameData = null) -> Dictionary:
	if c == null:
		return {
			"points_total": 0, "open_dao_marks": 0, "side_tree_points_spent": 0, "way_points_spent": 0, "unspent": 0
		}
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
	var side_spent: int = shared_points_spent_total(c, gd)
	var way_spent: int = DaoWay.points_spent_total(c, gd)
	var unspent: int = maxi(0, c.tree_points)
	var total: int = unspent + open_marks + side_spent + way_spent
	return {
		"points_total": total,
		"open_dao_marks": open_marks,
		"side_tree_points_spent": side_spent,
		"way_points_spent": way_spent,
		"unspent": unspent
	}


## Returns the set `{item_id: true}` of artifacts actively controlled by [param c] via
## `CombatPower.controlled` (identical player & NPC control parity; `Council P0-3`, `Q5E`).
static func _controlled_item_set(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet = null
) -> Dictionary:
	var out: Dictionary = {}
	if c == null or gd == null or db == null or c.equipped.is_empty():
		return out
	var ctrl: Dictionary = {}
	if sheet != null:
		if sheet.has_valid_cached_control(c):
			ctrl = sheet.cached_control() as Dictionary
		else:
			ctrl = CombatPower.controlled(c, gd, db, sheet)
	else:
		var eval_tree: DaoDoTree = null
		if (
			(not c.tree_nodes.is_empty() or not c.dao_do_masteries.is_empty())
			and gd.registry != null
			and gd.registry.has_file(DaoDoTree.MAP_FILE)
		):
			eval_tree = DaoDoTree.load_map(gd)
		var eval_sheet: StatSheet = StatSheet.build_numeric(c, gd, db, eval_tree)
		if eval_sheet.has_valid_cached_control(c):
			ctrl = eval_sheet.cached_control() as Dictionary
		else:
			ctrl = CombatPower.controlled(c, gd, db, eval_sheet)
	for raw_id in Array(ctrl.get("used", [])):
		out[str(raw_id)] = true
	return out


## True iff side tree [param tree_id] is currently active on [param c]'s live loadout (`Council P0-3`, `Q5E`):
## technique side trees require `CongPhap.slotted(c)`, item side trees require ownership + active control.
static func is_tree_active(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, sheet: StatSheet = null
) -> bool:
	if c == null or gd == null or tree_id == "":
		return false
	if tree_id.begins_with(TREE_PREFIX_TECH):
		var tech_key: String = tree_id.substr(TREE_PREFIX_TECH.length())
		return c.techniques.has(tech_key) and CongPhap.slotted(c).has(tech_key)
	if tree_id.begins_with(TREE_PREFIX_ITEM):
		if db == null:
			return false
		var item_id: String = tree_id.substr(TREE_PREFIX_ITEM.length())
		var item: Dictionary = db.get_record("items", item_id)
		if item.is_empty() or item.get("destroyed_year", null) != null or str(item.get("owner_id", "")) != c.id:
			return false
		if not c.equipped.has(item_id):
			return false
		return _controlled_item_set(c, gd, db, sheet).has(item_id)
	return false


## Deterministic list of every side tree currently held by [param c] (cultivated techniques first,
## then tree-bearing items). Active status reflects live slotted techniques & controlled items (`Council P0-3`).
static func trees_for(c: Character, gd: GameData, db: WorldDB = null, sheet: StatSheet = null) -> Array:
	var out: Array = []
	if c == null or gd == null or data(gd).is_empty():
		return out
	# 1. Cultivated techniques (main -> second -> aux -> remaining sorted keys)
	var ordered_techs: Array[String] = []
	var slotted_set: Dictionary = {}
	var seen_techs: Dictionary = {}
	for sk in CongPhap.slotted(c):
		var s: String = str(sk)
		if s != "" and c.techniques.has(s) and not seen_techs.has(s):
			seen_techs[s] = true
			slotted_set[s] = true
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
		var slot_label: String = (
			"Main Technique"
			if c.main_tech == tech_key
			else (
				"Second Main"
				if c.second_tech == tech_key
				else ("Auxiliary" if c.aux_tech.has(tech_key) else "Known Technique")
			)
		)
		var tech_name: String = str(def.get("name", tech_key))
		var tech_active: bool = slotted_set.has(tech_key)
		var tech_inactive_reason: String = "" if tech_active else "Slot this technique to activate its Side-Tree bonuses."
		var td_tech: Dictionary = _build_tree_descriptor(
			c, tree_id, KIND_TECHNIQUE, tech_key, tech_name, slot_label, tech_active, tech_inactive_reason, tmpl
		)
		var free_tot: int = free_allowance_for_tree(c, gd, tree_id)
		var free_rem: int = free_remaining_in(c, gd, tree_id)
		td_tech["free_allowance"] = free_tot
		td_tech["free_remaining"] = free_rem
		out.append(td_tech)
	# 2. Tree-bearing items owned by `c` (equipped first, then sorted by item id)
	if db != null and c.id != "":
		var owned: Array = db.items_of(c.id)
		var equipped_set: Dictionary = {}
		for eid in c.equipped:
			equipped_set[str(eid)] = true
		var controlled_set: Dictionary = _controlled_item_set(c, gd, db, sheet)
		owned.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var ea: bool = equipped_set.has(str(a.get("id", "")))
				var eb: bool = equipped_set.has(str(b.get("id", "")))
				if ea != eb:
					return ea
				return str(a.get("id", "")) < str(b.get("id", ""))
		)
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
			var is_ctrl: bool = controlled_set.has(iid)
			var slot_label: String = (
				"Equipped Treasure"
				if is_ctrl
				else ("Overflow Treasure" if is_eq else "Held Treasure")
			)
			var item_inactive_reason: String = (
				""
				if is_ctrl
				else (
					"Equipped beyond control capacity (overflow); Side-Tree dormant until controlled."
					if is_eq
					else "Equip and control this treasure to activate its Side-Tree bonuses."
				)
			)
			out.append(
				_build_tree_descriptor(
					c, tree_id, KIND_ITEM, iid, item_name, slot_label, is_ctrl, item_inactive_reason, tmpl
				)
			)
	return out


## Resolves one held side tree descriptor by [param tree_id], or `{}` if unavailable.
static func tree_for(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, sheet: StatSheet = null
) -> Dictionary:
	for td in trees_for(c, gd, db, sheet):
		if str((td as Dictionary).get("tree_id", "")) == tree_id:
			return td as Dictionary
	return {}


static func _build_tree_descriptor(
	c: Character,
	tree_id: String,
	kind: String,
	source_id: String,
	display_name: String,
	badge: String,
	active: bool,
	inactive_reason: String,
	tmpl: Dictionary
) -> Dictionary:
	var ranks_src: Dictionary = {}
	if c.side_tree_ranks.has(tree_id) and c.side_tree_ranks[tree_id] is Dictionary:
		for k in c.side_tree_ranks[tree_id] as Dictionary:
			var ks: String = str(k)
			if ks.begins_with("__"):
				continue
			var r: int = maxi(0, int((c.side_tree_ranks[tree_id] as Dictionary)[k]))
			if r > 0:
				ranks_src[ks] = r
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
static func can_allocate_step(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, node_id: String, current_ranks: Dictionary = {}
) -> Dictionary:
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
		return {
			"ok": false,
			"reason":
			"Node '%s' is already at maximum rank (%d/%d)." % [str(target.get("name", node_id)), cur_rank, max_rank]
		}
	var parents: Array = Array(target.get("parents", []))
	if not parents.is_empty():
		var adj_ok: bool = false
		for p in parents:
			if int(ranks.get(str(p), 0)) >= 1:
				adj_ok = true
				break
		if not adj_ok:
			return {
				"ok": false,
				"reason": "Node '%s' requires an adjacent parent node first." % str(target.get("name", node_id))
			}
	return {"ok": true, "reason": "", "next_rank": cur_rank + 1, "max_rank": max_rank, "node": target, "tree": td}


## Validates an ordered batch [param allocations] (Array of node IDs, each +1 rank) all-or-nothing
static func validate_allocations(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, allocations: Array
) -> Dictionary:
	if c == null or gd == null:
		return {"ok": false, "reason": "No character or data available.", "lines": ["No character or data available."]}
	if allocations.is_empty():
		return {
			"ok": false,
			"reason": "No side-tree allocations specified.",
			"lines": ["No side-tree allocations specified."]
		}
	var td: Dictionary = tree_for(c, gd, db, tree_id)
	if td.is_empty():
		var msg: String = "Side tree '%s' is not available on this character." % tree_id
		return {"ok": false, "reason": msg, "lines": [msg]}
	var total_steps: int = allocations.size()
	var free_rem: int = free_remaining_in(c, gd, tree_id)
	var free_used: int = mini(total_steps, free_rem)
	var shared_cost: int = total_steps - free_used
	if shared_cost > c.tree_points:
		var msg: String = "Plan costs %d shared points (%d free); you have %d." % [shared_cost, free_used, c.tree_points]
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
			var msg: String = (
				"Node '%s' is already at maximum rank (%d/%d)." % [str(target.get("name", nid)), cur_rank, max_rank]
			)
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
		"cost": shared_cost,
		"free_used": free_used,
		"total_ranks": total_steps,
		"final_ranks": sim_ranks,
		"steps": steps,
		"tree": td
	}


## Applies [param allocations] atomically (all-or-nothing) on [param c], consuming any dedicated
## free Technique Mastery allowance first and deducting the remainder from the shared pool.
static func apply_allocations(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, allocations: Array
) -> Dictionary:
	var v: Dictionary = validate_allocations(c, gd, db, tree_id, allocations)
	if not bool(v.get("ok", false)):
		return v
	var cost: int = int(v.get("cost", 0))
	var free_used: int = int(v.get("free_used", 0))
	var prev_free: int = free_spent_in(c, tree_id)
	var final_ranks: Dictionary = Dictionary(v.get("final_ranks", {})).duplicate(true)
	var new_free: int = prev_free + free_used
	if new_free > 0:
		final_ranks[META_FREE_SPENT] = new_free
	else:
		final_ranks.erase(META_FREE_SPENT)
	c.side_tree_ranks[tree_id] = final_ranks
	c.tree_points -= cost
	var td: Dictionary = Dictionary(v.get("tree", {}))
	var tname: String = str(td.get("name", tree_id))
	var lines: Array = []
	var free_left_for_msg: int = free_used
	for st in Array(v.get("steps", [])):
		var sd: Dictionary = st as Dictionary
		var pt_lbl: String = "free mastery pt" if free_left_for_msg > 0 else "-1 pt"
		if free_left_for_msg > 0:
			free_left_for_msg -= 1
		lines.append(
			(
				"Side-Tree %s: %s R%d/%d (%s)."
				% [tname, str(sd.get("name", "")), int(sd.get("rank", 1)), int(sd.get("max_rank", 1)), pt_lbl]
			)
		)
	return {
		"ok": true,
		"reason": "",
		"tree_id": tree_id,
		"spent": cost,
		"free_spent": free_used,
		"points_left": c.tree_points,
		"free_remaining": free_remaining_in(c, gd, tree_id),
		"steps": Array(v.get("steps", [])),
		"lines": lines
	}


## Returns the Linh Thạch cost to unallocate one Side-Tree rank at [param c]'s realm (`MP-16`).
static func respec_cost_lt(c: Character, gd: GameData) -> int:
	return DaoDoTree.respec_cost_lt(c, gd)


## Validates whether dropping 1 rank of [param node_id] in [param tree_id] preserves root-to-node
## DAG connectivity for every remaining allocated node (BFS from root nodes; `MP-16`).
static func can_unallocate_step(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, node_id: String
) -> Dictionary:
	if c == null or gd == null:
		return {"ok": false, "reason": "No character or data available.", "reason_code": "no_context", "cost_lt": 0}
	var td: Dictionary = tree_for(c, gd, db, tree_id)
	if td.is_empty():
		return {"ok": false, "reason": "Side tree '%s' is not available." % tree_id, "reason_code": "unknown_tree", "cost_lt": 0}
	var ranks: Dictionary = Dictionary(td.get("ranks", {})).duplicate(true)
	var cur_rank: int = maxi(0, int(ranks.get(node_id, 0)))
	if cur_rank <= 0:
		return {"ok": false, "reason": "Node '%s' has no allocated ranks." % node_id, "reason_code": "not_allocated", "cost_lt": 0}
	var node_map: Dictionary = {}
	var children_map: Dictionary = {}
	var roots: Array[String] = []
	for raw_n in Array(td.get("nodes", [])):
		var nd: Dictionary = raw_n as Dictionary
		var nid: String = str(nd.get("id", ""))
		node_map[nid] = nd
		var ps: Array = Array(nd.get("parents", []))
		if ps.is_empty():
			roots.append(nid)
		for p in ps:
			var ps_id: String = str(p)
			if not children_map.has(ps_id):
				children_map[ps_id] = []
			(children_map[ps_id] as Array).append(nid)
	if not node_map.has(node_id):
		return {"ok": false, "reason": "Unknown side-tree node '%s'." % node_id, "reason_code": "unknown_node", "cost_lt": 0}
	# Dropping rank > 1 -> rank - 1 keeps node allocated, so connectivity is always preserved.
	if cur_rank == 1:
		var remain: Dictionary = {}
		for k in ranks:
			var ks: String = str(k)
			if ks != node_id and int(ranks[k]) >= 1:
				remain[ks] = true
		if not remain.is_empty():
			var visited: Dictionary = {}
			var queue: Array[String] = []
			for rid in roots:
				if remain.has(rid) and not visited.has(rid):
					visited[rid] = true
					queue.append(rid)
			var qh: int = 0
			while qh < queue.size():
				var cur: String = queue[qh]
				qh += 1
				for raw_ch in Array(children_map.get(cur, [])):
					var ch: String = str(raw_ch)
					if remain.has(ch) and not visited.has(ch):
						visited[ch] = true
						queue.append(ch)
			var disconnected: int = remain.size() - visited.size()
			if disconnected > 0:
				return {
					"ok": false,
					"reason": "Unallocating '%s' would disconnect %d downstream side-tree node(s)." % [node_id, disconnected],
					"reason_code": "would_disconnect",
					"disconnected": disconnected,
					"cost_lt": 0
				}
	var refunds_shared: bool = shared_points_spent_in(c, gd, tree_id) > 0
	var fee_lt: int = respec_cost_lt(c, gd) if refunds_shared else 0
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"cost_lt": fee_lt,
		"refunds_shared": refunds_shared,
		"next_rank": cur_rank - 1,
		"node": node_map[node_id],
		"tree": td
	}


## Unallocates 1 connectivity-safe rank from [param node_id] in [param tree_id] (`MP-16`).
## Refunds `+1` to `c.tree_points` when the rank was paid from the shared pool (charging scaled
## Linh Thạch via `MoneyLedger.player_pay(..., "burn_respec")` or 1 *Tẩy Mạch Đan*), or frees
## a free Technique Mastery slot at `0` cost when only free allowance points are spent in the tree.
static func unallocate_node(
	c: Character, gd: GameData, db: WorldDB, tree_id: String, node_id: String, use_pill: bool = false
) -> Dictionary:
	var chk: Dictionary = can_unallocate_step(c, gd, db, tree_id, node_id)
	if not bool(chk.get("ok", false)):
		return chk
	var fee_lt: int = int(chk.get("cost_lt", 0))
	var refunds_shared: bool = bool(chk.get("refunds_shared", false))
	var paid_with_pill: bool = false
	if refunds_shared:
		if use_pill:
			if not DaoDoTree._consume_respec_pill(c, db):
				return {
					"ok": false,
					"reason": "No unreserved Tẩy Mạch Đan available for respec.",
					"reason_code": "no_respec_pill",
					"cost_lt": fee_lt
				}
			paid_with_pill = true
			fee_lt = 0
		elif fee_lt > 0:
			if c.linh_thach < fee_lt:
				return {
					"ok": false,
					"reason": "Unallocating this side-tree rank costs %d linh thạch; you have %d." % [fee_lt, c.linh_thach],
					"reason_code": "insufficient_linh_thach",
					"cost_lt": fee_lt
				}
			if db != null:
				MoneyLedger.player_pay(db, c, "", float(fee_lt), "burn_respec")
			else:
				c.linh_thach -= fee_lt
	var ranks_now: Dictionary = {}
	if c.side_tree_ranks.has(tree_id) and c.side_tree_ranks[tree_id] is Dictionary:
		ranks_now = (c.side_tree_ranks[tree_id] as Dictionary).duplicate(true)
	var next_rank: int = int(chk.get("next_rank", 0))
	if next_rank <= 0:
		ranks_now.erase(node_id)
	else:
		ranks_now[node_id] = next_rank
	if not refunds_shared:
		var prev_free: int = maxi(0, int(ranks_now.get(META_FREE_SPENT, 0)))
		if prev_free > 1:
			ranks_now[META_FREE_SPENT] = prev_free - 1
		else:
			ranks_now.erase(META_FREE_SPENT)
	var has_any_rank: bool = false
	for rk_k in ranks_now:
		if not str(rk_k).begins_with("__") and int(ranks_now[rk_k]) > 0:
			has_any_rank = true
			break
	if not has_any_rank:
		c.side_tree_ranks.erase(tree_id)
	else:
		c.side_tree_ranks[tree_id] = ranks_now
	if refunds_shared:
		c.tree_points += 1
	var td: Dictionary = Dictionary(chk.get("tree", {}))
	var nd: Dictionary = Dictionary(chk.get("node", {}))
	var line: String = (
		"Side-Tree %s: unallocated %s to R%d (+1 pt)." % [str(td.get("name", tree_id)), str(nd.get("name", node_id)), next_rank]
		if refunds_shared
		else "Side-Tree %s: unallocated %s to R%d (free mastery pt returned)." % [str(td.get("name", tree_id)), str(nd.get("name", node_id)), next_rank]
	)
	return {
		"ok": true,
		"reason": "",
		"reason_code": "",
		"tree_id": tree_id,
		"node_id": node_id,
		"next_rank": next_rank,
		"refunded_shared": refunds_shared,
		"cost_lt": fee_lt,
		"paid_with_pill": paid_with_pill,
		"points_left": c.tree_points,
		"free_remaining": free_remaining_in(c, gd, tree_id),
		"lines": [line]
	}


## Permanently refunds an item side tree on permanent ownership loss (sale, transfer, gift, destruction;
## `Council P0-3`, `Q5E`). Erases `c.side_tree_ranks["item:<item_id>"]` and returns its exact shared Đạo Đồ
## points to `c.tree_points` once, idempotently. Never called on temporary unequip!
static func refund_item_tree(c: Character, item_id: String) -> Dictionary:
	var clean_id: String = item_id.strip_edges()
	if clean_id.begins_with(TREE_PREFIX_ITEM):
		clean_id = clean_id.substr(TREE_PREFIX_ITEM.length())
	var tid: String = TREE_PREFIX_ITEM + clean_id if clean_id != "" else ""
	if c == null or tid == "" or not c.side_tree_ranks.has(tid):
		return {"refunded_points": 0, "tree_id": tid, "removed": false}
	var refunded: int = shared_points_spent_in(c, null, tid)
	c.side_tree_ranks.erase(tid)
	if refunded > 0:
		c.tree_points += refunded
	return {"refunded_points": refunded, "tree_id": tid, "removed": true}


## Idempotent reconciliation helper (`Council P0-3`, `Q5E`): scans `c.side_tree_ranks` for any `"item:<id>"`
## whose item no longer exists in [param db], was destroyed (`destroyed_year != null`), or has
## `owner_id != c.id`. Erases every orphaned key and returns the exact shared points to `c.tree_points` once.
static func reconcile_orphaned_item_trees(c: Character, db: WorldDB) -> Dictionary:
	var out := {"refunded_trees": 0, "refunded_points": 0, "removed_tree_ids": []}
	if c == null or db == null or c.side_tree_ranks.is_empty():
		return out
	var tids: Array = c.side_tree_ranks.keys()
	tids.sort()
	var removed_ids: Array[String] = []
	var total_pts: int = 0
	for raw_tid in tids:
		var tid: String = str(raw_tid)
		if not tid.begins_with(TREE_PREFIX_ITEM):
			continue
		var iid: String = tid.substr(TREE_PREFIX_ITEM.length())
		var item: Dictionary = db.get_record("items", iid) if iid != "" else {}
		var owner_s: String = str(item.get("owner_id", ""))
		var in_player_escrow: bool = (
			(bool(item.get("consigned", false)) and str(item.get("consignor_id", "")) == c.id)
			or (owner_s.begins_with("claim:") and owner_s.ends_with(":" + c.id))
		)
		var orphaned: bool = (
			item.is_empty()
			or item.get("destroyed_year", null) != null
			or (owner_s != c.id and not in_player_escrow)
		)
		if orphaned:
			var r: Dictionary = refund_item_tree(c, iid)
			if bool(r.get("removed", false)):
				removed_ids.append(tid)
				total_pts += int(r.get("refunded_points", 0))
	out["refunded_trees"] = removed_ids.size()
	out["refunded_points"] = total_pts
	out["removed_tree_ids"] = removed_ids
	return out


## Formats the canonical StatSheet modifier source string for a side-tree node rank:
static func source_name(tree_name: String, node_name: String, rank: int) -> String:
	return "Side-Tree: %s — %s R%d" % [tree_name, node_name, rank]


## Collects all active side-tree modifiers for [param c] in deterministic order: Array of `{source, stat, value, scope, kind, tree_kind}`.
## Active-Loadout Gate (`Council P0-3`, `Q5E`):
## - Technique side trees apply ONLY when actively slotted (`CongPhap.slotted(c)`).
## - Item side trees apply ONLY when owned, intact, and actively controlled (`CombatPower.controlled`).
## Temporary unequip/unslot preserves `c.side_tree_ranks` allocations cleanly without refunding.
static func collect_mods(
	c: Character, gd: GameData, db: WorldDB = null, kind_filter: String = "", sheet: StatSheet = null
) -> Array:
	var out: Array = []
	if c == null or gd == null or c.side_tree_ranks.is_empty() or data(gd).is_empty():
		return out
	var slotted_set: Dictionary = {}
	var slotted_built: bool = false
	var controlled_set: Dictionary = {}
	var controlled_built: bool = false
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
			if not slotted_built:
				for sk in CongPhap.slotted(c):
					var s_k: String = str(sk)
					if s_k != "":
						slotted_set[s_k] = true
				slotted_built = true
			if not slotted_set.has(tech_key):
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
			if db == null or c.equipped.is_empty() or not c.equipped.has(item_id):
				continue
			var item: Dictionary = db.get_record("items", item_id)
			if item.is_empty() or item.get("destroyed_year", null) != null or str(item.get("owner_id", "")) != c.id:
				continue
			if not controlled_built:
				controlled_set = _controlled_item_set(c, gd, db, sheet)
				controlled_built = true
			if not controlled_set.has(item_id):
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
				out.append(
					{
						"source": src,
						"stat": stat,
						"value": val,
						"scope": Array(m.get("scope", [])),
						"kind": StatSheet.KIND_ITEM if tkind == KIND_ITEM else StatSheet.KIND_TREE,
						"tree_kind": tkind
					}
				)
	return out


## Adds all active side-tree modifiers for [param c] straight into [param sheet].
static func add_mods_to_sheet(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, kind_filter: String = ""
) -> void:
	if c == null or sheet == null or c.side_tree_ranks.is_empty():
		return
	for m in collect_mods(c, gd, db, kind_filter, sheet):
		sheet.add_mod(str(m.source), str(m.stat), float(m.value), str(m.kind), Array(m.scope))
