class_name GameData
extends RefCounted
## Typed, indexed access to the game's data files (assets/data/*.json; ADR-0012).
## Every gameplay system receives a GameData instead of reading files itself.
## Design: design/gdd/data-driven-config.md (all balance values live in data).
##
## Usage:
## [codeblock]
## var gd := GameData.load_from("res://assets/data")
## var realm: Dictionary = gd.realm(0)          # Luyện Khí
## var herb: Dictionary = gd.herb("hoa_linh_chi")
## [/codeblock]

const DEFAULT_DIR := "res://assets/data"

## The underlying registry (raw files).
var registry: DataRegistry

var _realm_index: Dictionary = {}
var _herbs: Dictionary = {}
var _recipes: Dictionary = {}
var _materials: Dictionary = {}
var _artifact_bases: Dictionary = {}
var _named_items: Dictionary = {}
var _variants: Dictionary = {}
var _origins: Dictionary = {}
var _archetypes: Dictionary = {}
var _place_types: Dictionary = {}
var _frozen: bool = false


## Loads every data file from [param dir]. Check [member DataRegistry.errors] on the registry.
## Short-circuits [method setup] when [method DataRegistry.load_dir] fails (AC-DC-08).
## Returns a mutable GameData so pre-session mutators can apply overrides before [method freeze].
static func load_from(dir: String = DEFAULT_DIR) -> GameData:
	var reg := DataRegistry.new()
	var gd := GameData.new()
	gd.registry = reg
	if not reg.load_dir(dir):
		return gd
	gd.setup(reg)
	return gd


## Builds the 10 eager ID indexes from an already-loaded registry.
## Clears all prior index maps first (including _realm_index) and skips absent files without warning.
func setup(reg: DataRegistry) -> void:
	if _frozen:
		push_error("GameData: cannot setup() on a frozen GameData")
		return
	registry = reg
	_realm_index = {}
	_herbs = {}
	_recipes = {}
	_materials = {}
	_artifact_bases = {}
	_named_items = {}
	_variants = {}
	_origins = {}
	_archetypes = {}
	_place_types = {}
	if registry == null:
		return
	if registry.has_file("cultivation_realms"):
		var realm_arr: Array = _arr(registry.get_file("cultivation_realms"), "realms")
		for i in realm_arr.size():
			var entry: Variant = realm_arr[i]
			if not (entry is Dictionary) or not (entry as Dictionary).has("id") or (entry as Dictionary)["id"] == null:
				push_warning("GameData.setup: cultivation_realms.realms[%d] is not a Dictionary with 'id'" % i)
				continue
			var rid: Variant = (entry as Dictionary)["id"]
			if _realm_index.has(rid):
				push_warning(
					"GameData.setup: duplicate realm id '%s' (keeping index %d)" % [str(rid), int(_realm_index[rid])]
				)
				continue
			_realm_index[rid] = i
	if registry.has_file("items_herbs"):
		_herbs = _index(registry.get_file("items_herbs").get("herbs", []), "items_herbs.herbs")
	if registry.has_file("items_recipes"):
		_recipes = _index(registry.get_file("items_recipes").get("recipes", []), "items_recipes.recipes")
	if registry.has_file("items_materials"):
		_materials = _index(registry.get_file("items_materials").get("materials", []), "items_materials.materials")
	if registry.has_file("items_artifacts"):
		_artifact_bases = _index(registry.get_file("items_artifacts").get("bases", []), "items_artifacts.bases")
	if registry.has_file("items_named"):
		_named_items = _index(registry.get_file("items_named").get("named", []), "items_named.named")
	if registry.has_file("character_elements"):
		_variants = _index(registry.get_file("character_elements").get("variants", []), "character_elements.variants")
	if registry.has_file("character_attributes"):
		_origins = _index(registry.get_file("character_attributes").get("origins", []), "character_attributes.origins")
	if registry.has_file("world_generation"):
		var wg: Dictionary = registry.get_file("world_generation")
		_archetypes = _index(wg.get("archetypes", []), "world_generation.archetypes")
		_place_types = _index(wg.get("place_types", []), "world_generation.place_types")


## Recursively freezes the underlying [DataRegistry] and seals all 10 eager ID index maps read-only.
## Idempotent; call at session or worker handoff after pre-session overrides and [method setup].
func freeze() -> void:
	if _frozen:
		return
	if registry != null:
		registry.freeze()
	for idx in [
		_realm_index,
		_herbs,
		_recipes,
		_materials,
		_artifact_bases,
		_named_items,
		_variants,
		_origins,
		_archetypes,
		_place_types
	]:
		var d: Dictionary = idx
		if not d.is_read_only():
			d.make_read_only()
	_frozen = true


## Returns true after [method freeze] has sealed this GameData.
func is_frozen() -> bool:
	return _frozen


## Raw file content by id.
func file(file_id: String) -> Dictionary:
	if registry == null:
		return {}
	return registry.get_file(file_id)


# --- Realms -------------------------------------------------------------------


## All realms in order (index 0 = Luyện Khí).
func realms() -> Array:
	return _arr(file("cultivation_realms"), "realms")


## Realm record by index, or {} when realms is empty.
func realm(index: int) -> Dictionary:
	var all: Array = realms()
	if all.is_empty():
		return {}
	var entry: Variant = all[clampi(index, 0, all.size() - 1)]
	return entry if entry is Dictionary else {}


## Realm index for an id such as "truc_co"; -1 if unknown.
func realm_index(realm_id: String) -> int:
	return int(_realm_index.get(realm_id, -1))


## Realm index for a display name such as "Trúc Cơ"; -1 if unknown.
func realm_index_by_name(realm_name: String) -> int:
	var all: Array = realms()
	for i in all.size():
		var entry: Variant = all[i]
		if (
			entry is Dictionary
			and (entry as Dictionary).has("name")
			and str((entry as Dictionary)["name"]) == realm_name
		):
			return i
	return -1


## Number of stages in a realm; 0 when realm or stage_names is absent/empty.
func stage_count(realm_idx: int) -> int:
	return _arr(realm(realm_idx), "stage_names").size()


## Ladder constants of cultivation_realms.json.
func ladder() -> Dictionary:
	return _dict(file("cultivation_realms"), "ladder")


## Grid of a stat key (Character Stats rule 15): guaranteed finite > 0.0 (fallback 0.01).
func stat_precision(stat: String) -> float:
	var f: Dictionary = file("character_stat_labels")
	var overrides: Dictionary = _dict(f, "precision_overrides")
	if overrides.has(stat):
		var ov: Variant = overrides[stat]
		if typeof(ov) in [TYPE_INT, TYPE_FLOAT]:
			var fv: float = float(ov)
			if not is_nan(fv) and not is_inf(fv) and fv > 0.0:
				return fv
		return 0.01
	var lbl: Dictionary = _dict(_dict(f, "labels"), stat)
	var unit_v: Variant = lbl.get("unit")
	var unit: String = str(unit_v) if unit_v != null else "flat"
	var by_unit: Dictionary = _dict(f, "precision_by_unit")
	if by_unit.has(unit):
		var uv: Variant = by_unit[unit]
		if typeof(uv) in [TYPE_INT, TYPE_FLOAT]:
			var fv: float = float(uv)
			if not is_nan(fv) and not is_inf(fv) and fv > 0.0:
				return fv
	return 0.01


## Display name such as "Trúc Cơ Trung kỳ", or "" when realm/name/stage_names is absent/empty.
func realm_label(realm_idx: int, stage: int) -> String:
	var r: Dictionary = realm(realm_idx)
	if r.is_empty():
		return ""
	var names: Array = _arr(r, "stage_names")
	if names.is_empty():
		return ""
	var rname: Variant = r.get("name")
	if rname == null:
		return ""
	return "%s %s" % [str(rname), str(names[clampi(stage, 0, names.size() - 1)])]


## Cultivation section of cultivation_realms.json.
func cultivation_rules() -> Dictionary:
	return _dict(file("cultivation_realms"), "cultivation")


## Breakthrough section of cultivation_realms.json.
func breakthrough_rules() -> Dictionary:
	return _dict(file("cultivation_realms"), "breakthrough")


# --- Character ------------------------------------------------------------------


## character_attributes.json content.
func attributes() -> Dictionary:
	return file("character_attributes")


## Ordered list of thiên phú definitions.
func thien_phu_defs() -> Array:
	return _arr(attributes(), "thien_phu")


## @deprecated Presentation helper relocated to [code]LocaleFormat.grade_name()[/code] (ADR-0010 / ADR-0012 #1 OQ #4).
## Kept as a thin backward-compatible wrapper for #36 Debug Terminal and legacy headless tests.
## Grade band name for a 1-100 value ("Hạ" .. "Thiên"); "" when empty or NaN.
func grade_name(value: float) -> String:
	if is_nan(value):
		return ""
	var bands: Array = _arr(attributes(), "grade_bands")
	for band in bands:
		if not (band is Dictionary):
			continue
		var bd: Dictionary = band
		var max_v: Variant = bd.get("max")
		if max_v != null and typeof(max_v) in [TYPE_INT, TYPE_FLOAT] and value <= float(max_v):
			var bname: Variant = bd.get("name")
			return str(bname) if bname != null else ""
	if not bands.is_empty() and bands[-1] is Dictionary:
		var last: Dictionary = bands[-1]
		var lname: Variant = last.get("name")
		return str(lname) if lname != null else ""
	return ""


## Treasure definition by id (items_treasures.json), or {}.
func treasure(treasure_id: String) -> Dictionary:
	for t in _arr(file("items_treasures"), "treasures"):
		if t is Dictionary and (t as Dictionary).has("id") and str((t as Dictionary)["id"]) == treasure_id:
			return t
	return {}


## @deprecated Presentation helper relocated to [code]LocaleFormat.stat_name()[/code] (ADR-0010 / ADR-0012 #1 OQ #4).
## Kept as a thin backward-compatible wrapper for #36 Debug Terminal and legacy headless tests.
## Readable name of a modifier stat key ("cultivation_speed_pct" -> "tu luyện speed").
func stat_name(stat: String) -> String:
	for def in thien_phu_defs():
		if def is Dictionary and (def as Dictionary).has("id") and str((def as Dictionary)["id"]) == stat:
			var dname: Variant = (def as Dictionary).get("name")
			return str(dname) if dname != null else stat
	var lbl: Dictionary = _dict(_dict(file("character_stat_labels"), "labels"), stat)
	var lname: Variant = lbl.get("name")
	return str(lname) if lname != null else stat


## @deprecated Presentation helper relocated to [code]LocaleFormat.format_mod()[/code] (ADR-0010 / ADR-0012 #1 OQ #4).
## Kept as a thin backward-compatible wrapper for #36 Debug Terminal and legacy headless tests;
## Game UI must route strictly through [code]loc.fmt.format_mod()[/code] (retiring hardcoded "%s years %s").
func format_mod(stat: String, value: float) -> String:
	var label: Dictionary = _dict(_dict(file("character_stat_labels"), "labels"), stat)
	var nm: String = stat_name(stat)
	var unit_v: Variant = label.get("unit")
	var unit: String = str(unit_v) if unit_v != null else "flat"
	match unit:
		"flag":
			return nm
		"pct":
			return "%s%% %s" % [_signed(value), nm]
		"years":
			return "%s years %s" % [_signed(value), nm]
	return "%s %s" % [_signed(value), nm]


func _signed(v: float) -> String:
	if is_nan(v) or is_inf(v):
		return str(v)
	if absf(v) < 1e15 and absf(v - roundf(v)) <= 1e-6:
		return "%+d" % int(roundf(v))
	return "%+.1f" % v if absf(v) >= 1.0 else "%+.2f" % v


## Origin record by id ("tan_tu", "tong_mon", "gia_toc").
func origin(origin_id: String) -> Dictionary:
	return _dict(_origins, origin_id)


## All origins.
func origins() -> Array:
	return _arr(attributes(), "origins")


## character_elements.json content.
func elements_file() -> Dictionary:
	return file("character_elements")


## Base element ids in tương sinh cycle order.
func element_cycle() -> Array:
	return _arr(elements_file(), "cycle")


## Element record ("kim", "moc", ...).
func element(element_id: String) -> Dictionary:
	return _dict(_dict(elements_file(), "elements"), element_id)


## @deprecated Presentation helper relocated to [code]LocaleFormat.element_name()[/code] (ADR-0010 / ADR-0012 #1 OQ #4).
## Kept as a thin backward-compatible wrapper for #36 Debug Terminal and legacy headless tests.
## Data (Vietnamese) name of an element or variant id; used as stat sheet sources.
func element_name(element_id: String) -> String:
	var e: Dictionary = element(element_id)
	if not e.is_empty():
		var en: Variant = e.get("name")
		return str(en) if en != null else element_id
	var v: Dictionary = variant(element_id)
	var vn: Variant = v.get("name")
	return str(vn) if vn != null else element_id


## @deprecated Presentation helper relocated to [code]LocaleFormat.element_display()[/code] (ADR-0010 / ADR-0012 #1 OQ #4).
## Kept as a thin backward-compatible wrapper for #36 Debug Terminal and legacy headless tests;
## Game UI must route strictly through [code]loc.fmt.element_display()[/code] (retiring "[Hỏa]" brackets).
func element_label(element_id: String) -> String:
	var e: Dictionary = element(element_id)
	if e.is_empty():
		e = variant(element_id)
	if e.is_empty():
		return element_id
	var nm_v: Variant = e.get("name")
	var en_v: Variant = e.get("name_en")
	if nm_v == null and en_v == null:
		return element_id
	var nm: String = str(nm_v) if nm_v != null else str(en_v)
	var en: String = str(en_v) if en_v != null else nm
	return "%s [%s]" % [en, nm]


## Element effect constants (element_effects block).
func element_effects() -> Dictionary:
	return _dict(elements_file(), "element_effects")


## All variant root definitions, in catalogue (roll) order.
func variant_defs() -> Array:
	return _arr(elements_file(), "variants")


## Variant root definition by id ({} for anything else, such as a relocated mutation).
func variant(variant_id: String) -> Dictionary:
	return _dict(_variants, variant_id)


## Per-purity stat lines of a variant: [{stat, per_purity}].
func variant_effects(variant_id: String) -> Array:
	return _arr(_dict(elements_file(), "variant_effects"), variant_id)


# --- Items ------------------------------------------------------------------------


## Herb template by id.
func herb(herb_id: String) -> Dictionary:
	return _dict(_herbs, herb_id)


## All herb templates.
func herbs() -> Array:
	return _arr(file("items_herbs"), "herbs")


## Recipe by id.
func recipe(recipe_id: String) -> Dictionary:
	return _dict(_recipes, recipe_id)


## All recipes.
func recipes() -> Array:
	return _arr(file("items_recipes"), "recipes")


## Material template by id.
func material(material_id: String) -> Dictionary:
	return _dict(_materials, material_id)


## All material templates.
func materials() -> Array:
	return _arr(file("items_materials"), "materials")


## Artifact base by id ("phi_kiem", ...).
func artifact_base(base_id: String) -> Dictionary:
	return _dict(_artifact_bases, base_id)


## items_artifacts.json content.
func artifacts_file() -> Dictionary:
	return file("items_artifacts")


## Named-item template by id (items_named.json, generated from the design catalogue; Item Database rule 20).
func named_item(named_id: String) -> Dictionary:
	return _dict(_named_items, named_id)


## Every named-item template.
func named_items() -> Array:
	return _arr(file("items_named"), "named")


## Artifact grade by rank 0..4, or {} when grades is empty.
func artifact_grade(rank: int) -> Dictionary:
	var grades: Array = _arr(artifacts_file(), "grades")
	if grades.is_empty():
		return {}
	var entry: Variant = grades[clampi(rank, 0, grades.size() - 1)]
	return entry if entry is Dictionary else {}


## Artifact tier (Pháp khí, Pháp bảo, ...) for a realm index, or {} when tiers is empty.
func artifact_tier(realm_idx: int) -> Dictionary:
	var tiers: Array = _arr(artifacts_file(), "tiers")
	if tiers.is_empty():
		return {}
	var entry: Variant = tiers[clampi(realm_idx, 0, tiers.size() - 1)]
	return entry if entry is Dictionary else {}


## items_cong_phap.json content.
func cong_phap_file() -> Dictionary:
	return file("items_cong_phap")


## Công pháp tier by rank 0..3 (Hoàng .. Thiên), or {} when tiers is empty.
func cong_phap_tier(rank: int) -> Dictionary:
	var tiers: Array = _arr(cong_phap_file(), "tiers")
	if tiers.is_empty():
		return {}
	var entry: Variant = tiers[clampi(rank, 0, tiers.size() - 1)]
	return entry if entry is Dictionary else {}


## Công pháp tier rank by id ("hoang" -> 0); -1 if unknown (AC-DC-19).
func cong_phap_tier_rank(tier_id: String) -> int:
	var tiers: Array = _arr(cong_phap_file(), "tiers")
	for t in tiers:
		if t is Dictionary and (t as Dictionary).has("id") and str((t as Dictionary)["id"]) == tier_id:
			var r: Variant = (t as Dictionary).get("rank")
			return int(r) if r != null and typeof(r) in [TYPE_INT, TYPE_FLOAT] else -1
	return -1


# --- World ------------------------------------------------------------------------


## world_generation.json content.
func world_gen() -> Dictionary:
	return file("world_generation")


## world_names.json content.
func names() -> Dictionary:
	return file("world_names")


## world_scripted_events.json content, or {} when absent (graceful fallback for isolated test fixtures).
func world_scripted_events() -> Dictionary:
	if registry == null or not registry.has_file("world_scripted_events"):
		return {}
	return file("world_scripted_events")


## cast_life_events.json content, or {} when absent (graceful fallback for isolated test fixtures).
func cast_life_events() -> Dictionary:
	if registry == null or not registry.has_file("cast_life_events"):
		return {}
	return file("cast_life_events")


## Archetype by id.
func archetype(archetype_id: String) -> Dictionary:
	return _dict(_archetypes, archetype_id)


## Place type by id.
func place_type(type_id: String) -> Dictionary:
	return _dict(_place_types, type_id)


# --- Other files --------------------------------------------------------------


## dao_do_tree.json content.
func tree_config() -> Dictionary:
	return file("dao_do_tree")


## dao_do_tree.json content (alias read by the stat sheet).
func dao_do_config() -> Dictionary:
	return file("dao_do_tree")


## dao_do_masteries.json content, or {} when absent (graceful fallback for isolated test fixtures).
func dao_do_masteries() -> Dictionary:
	if registry == null or not registry.has_file("dao_do_masteries"):
		return {}
	return file("dao_do_masteries")


## The capability catalogue, in id order.
func capabilities() -> Array:
	return _arr(file("dao_do_capabilities"), "capabilities")


## The capability with [param capability_id], or {}.
func capability(capability_id: int) -> Dictionary:
	for c in capabilities():
		if c is Dictionary and (c as Dictionary).has("id"):
			var cid: Variant = (c as Dictionary)["id"]
			if cid != null and typeof(cid) in [TYPE_INT, TYPE_FLOAT] and int(cid) == capability_id:
				return c
	return {}


## The authored technique template with [param template_id], or {}.
func tech_template(template_id: String) -> Dictionary:
	for t in _arr(cong_phap_file(), "templates"):
		if t is Dictionary and (t as Dictionary).has("id") and str((t as Dictionary)["id"]) == template_id:
			return t
	return {}


## combat_rules.json content.
func combat() -> Dictionary:
	return file("combat_rules")


## session_actions.json content.
func session() -> Dictionary:
	return file("session_actions")


## events_budgets.json content.
func budgets() -> Dictionary:
	return file("events_budgets")


## Budget block for a realm index, or {} when realm/id/budgets is absent.
func realm_budget(realm_idx: int) -> Dictionary:
	var r: Dictionary = realm(realm_idx)
	if r.is_empty() or not r.has("id") or r["id"] == null:
		return {}
	return _dict(_dict(budgets(), "per_realm"), str(r["id"]))


## events_templates.json content.
func event_templates() -> Dictionary:
	return file("events_templates")


## events_prompts.json content.
func prompts() -> Dictionary:
	return file("events_prompts")


## services_llm.json content.
func llm_settings() -> Dictionary:
	return file("services_llm")


static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key)
	return v if v is Dictionary else {}


static func _arr(d: Dictionary, key: String) -> Array:
	var v: Variant = d.get(key)
	return v if v is Array else []


static func _index(items_v: Variant, label: String = "") -> Dictionary:
	var out: Dictionary = {}
	if not (items_v is Array):
		return out
	var items: Array = items_v
	for i in items.size():
		var item: Variant = items[i]
		if not (item is Dictionary) or not (item as Dictionary).has("id") or (item as Dictionary)["id"] == null:
			push_warning("GameData._index(%s): element %d is not a Dictionary with 'id'" % [label, i])
			continue
		var id: Variant = (item as Dictionary)["id"]
		if out.has(id):
			push_warning("GameData._index(%s): duplicate id '%s' (keeping first entry)" % [label, str(id)])
			continue
		out[id] = item
	return out
