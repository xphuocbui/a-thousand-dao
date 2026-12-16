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
var _npc_agency: Dictionary = {}
var _npc_agency_raw_ref: Variant = null
var _npc_emergent_arcs: Dictionary = {}
var _npc_emergent_arcs_raw_ref: Variant = null
var _dynamic_ages: Dictionary = {}
var _dynamic_ages_raw_ref: Variant = null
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
	_npc_agency = {}
	_npc_agency_raw_ref = null
	_npc_emergent_arcs = {}
	_npc_emergent_arcs_raw_ref = null
	_dynamic_ages = {}
	_dynamic_ages_raw_ref = null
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
	if registry.has_file("npc_agency"):
		var raw_ag: Dictionary = registry.get_file("npc_agency")
		_npc_agency = _validate_npc_agency(raw_ag, true)
		_npc_agency_raw_ref = raw_ag
	if registry.has_file("npc_emergent_arcs"):
		var raw_arcs: Dictionary = registry.get_file("npc_emergent_arcs")
		_npc_emergent_arcs = _validate_npc_emergent_arcs(raw_arcs, true)
		_npc_emergent_arcs_raw_ref = raw_arcs
	if registry.has_file("dynamic_ages"):
		var raw_da: Dictionary = registry.get_file("dynamic_ages")
		_dynamic_ages = _validate_dynamic_ages(raw_da, true)
		_dynamic_ages_raw_ref = raw_da


## Recursively freezes the underlying [DataRegistry] and seals all eager ID index maps read-only.
## Idempotent; call at session or worker handoff after pre-session overrides and [method setup].
func freeze() -> void:
	if _frozen:
		return
	if registry != null:
		if registry.has_file("npc_agency"):
			_npc_agency = _validate_npc_agency(registry.get_file("npc_agency"), false)
		if registry.has_file("npc_emergent_arcs"):
			_npc_emergent_arcs = _validate_npc_emergent_arcs(registry.get_file("npc_emergent_arcs"), false)
		if registry.has_file("dynamic_ages"):
			_dynamic_ages = _validate_dynamic_ages(registry.get_file("dynamic_ages"), false)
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
	_freeze_deep(_npc_agency)
	_freeze_deep(_npc_emergent_arcs)
	_freeze_deep(_dynamic_ages)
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


## observer_mode.json content, or {} when absent (graceful fallback for isolated test fixtures).
func observer_mode() -> Dictionary:
	if registry == null or not registry.has_file("observer_mode"):
		return {}
	return file("observer_mode")


## Validated npc_agency.json content (#51), or {} when absent (graceful fallback for isolated test fixtures).
## Clamps tier cadences and numeric tuning knobs within safe bounds without mutating the raw registry entry.
func npc_agency() -> Dictionary:
	if registry == null or not registry.has_file("npc_agency"):
		return {}
	if _frozen:
		return _npc_agency
	var raw_ag: Dictionary = file("npc_agency")
	if is_same(raw_ag, _npc_agency_raw_ref) and not _npc_agency.is_empty():
		return _npc_agency
	_npc_agency = _validate_npc_agency(raw_ag, false)
	_npc_agency_raw_ref = raw_ag
	return _npc_agency


## Validated npc_emergent_arcs.json content (#51 Formulas D/F/G), or {} when absent
## (graceful fallback for isolated test fixtures). Clamps config and mortality bounds
## without mutating the raw registry entry.
func npc_emergent_arcs() -> Dictionary:
	if registry == null or not registry.has_file("npc_emergent_arcs"):
		return {}
	if _frozen:
		return _npc_emergent_arcs
	var raw_arcs: Dictionary = file("npc_emergent_arcs")
	if is_same(raw_arcs, _npc_emergent_arcs_raw_ref) and not _npc_emergent_arcs.is_empty():
		return _npc_emergent_arcs
	_npc_emergent_arcs = _validate_npc_emergent_arcs(raw_arcs, false)
	_npc_emergent_arcs_raw_ref = raw_arcs
	return _npc_emergent_arcs


## Validated dynamic_ages.json content (#52), or {} when absent (graceful fallback for isolated test fixtures).
## Clamps era cadence, modifier bounds (`<= 0.20`), Great Power caps, ruin caps, and series bounds.
func dynamic_ages() -> Dictionary:
	if registry == null or not registry.has_file("dynamic_ages"):
		return {}
	if _frozen:
		return _dynamic_ages
	var raw_da: Dictionary = file("dynamic_ages")
	if is_same(raw_da, _dynamic_ages_raw_ref) and not _dynamic_ages.is_empty():
		return _dynamic_ages
	_dynamic_ages = _validate_dynamic_ages(raw_da, false)
	_dynamic_ages_raw_ref = raw_da
	return _dynamic_ages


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


const _NPC_AGENCY_REQUIRED_KEYS: PackedStringArray = [
	"version",
	"tier_cadence",
	"tier_cadence_bounds",
	"npc_agency_keep_years",
	"demote_idle_seasons",
	"max_npc_travel_seasons",
	"max_coloc_shortlist",
	"max_coloc_encounters_per_place",
	"upset_chance_threshold",
	"ambition_reveal_attitude",
	"rumour_window_seasons",
	"coloc_encounter_chance",
	"senior_and_core_ranks",
	"ambitions",
]

const _NPC_AGENCY_DEFAULT_CADENCE := {"0": 1, "1": 3, "2": 10}
const _NPC_AGENCY_DEFAULT_BOUNDS := {"0": [1, 1], "1": [2, 4], "2": [8, 12]}
const _NPC_AGENCY_DEFAULT_RANKS: PackedStringArray = [
	"tong_chu",
	"truong_lao",
	"thai_thuong",
	"pho_tong",
	"pho_tong_chu",
	"retired_head",
	"khach_khanh",
	"chan_truyen",
	"chap_su",
]


static func _freeze_deep(v: Variant) -> void:
	if v is Dictionary:
		var d: Dictionary = v as Dictionary
		for k in d:
			_freeze_deep(d[k])
		if not d.is_read_only():
			d.make_read_only()
	elif v is Array:
		var a: Array = v as Array
		for item in a:
			_freeze_deep(item)
		if not a.is_read_only():
			a.make_read_only()


static func _validate_int_range(
	d: Dictionary, key: String, default_val: int, lo: int, hi: int, warn: bool, label: String = "GameData.npc_agency"
) -> int:
	if not d.has(key):
		return default_val
	var raw_v: Variant = d[key]
	if typeof(raw_v) not in [TYPE_INT, TYPE_FLOAT]:
		if warn:
			push_warning("%s: '%s' is non-numeric; defaulting to %d" % [label, key, default_val])
		return default_val
	var fv: float = float(raw_v)
	if is_nan(fv) or is_inf(fv):
		if warn:
			push_warning("%s: '%s' is non-finite; defaulting to %d" % [label, key, default_val])
		return default_val
	var iv: int = int(roundf(fv))
	var clamped: int = clampi(iv, lo, hi)
	if clamped != iv and warn:
		push_warning(
			"%s: '%s'=%d out of [%d, %d]; clamped to %d" % [label, key, iv, lo, hi, clamped]
		)
	return clamped


static func _validate_float_range(
	d: Dictionary, key: String, default_val: float, lo: float, hi: float, warn: bool, label: String = "GameData.npc_agency"
) -> float:
	if not d.has(key):
		return default_val
	var raw_v: Variant = d[key]
	if typeof(raw_v) not in [TYPE_INT, TYPE_FLOAT]:
		if warn:
			push_warning("%s: '%s' is non-numeric; defaulting to %.3f" % [label, key, default_val])
		return default_val
	var fv: float = float(raw_v)
	if is_nan(fv) or is_inf(fv):
		if warn:
			push_warning("%s: '%s' is non-finite; defaulting to %.3f" % [label, key, default_val])
		return default_val
	var clamped: float = clampf(fv, lo, hi)
	if not is_equal_approx(clamped, fv) and warn:
		push_warning(
			"%s: '%s'=%.4f out of [%.2f, %.2f]; clamped to %.4f"
			% [label, key, fv, lo, hi, clamped]
		)
	return clamped


static func _validate_npc_agency(raw: Dictionary, warn: bool) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	if warn:
		for req_k in _NPC_AGENCY_REQUIRED_KEYS:
			if not out.has(req_k):
				push_warning("GameData.npc_agency: missing required key '%s' (applying safe default)" % req_k)

	out["version"] = _validate_int_range(out, "version", 1, 1, 999, warn)

	# 1) Validate tier_cadence_bounds (each tier bounded inside Formula A's [1, 12]).
	var raw_bounds_v: Variant = out.get("tier_cadence_bounds", null)
	var raw_bounds: Dictionary = raw_bounds_v as Dictionary if raw_bounds_v is Dictionary else {}
	var norm_bounds: Dictionary = {}
	for t_key in ["0", "1", "2"]:
		var def_pair: Array = _NPC_AGENCY_DEFAULT_BOUNDS[t_key] as Array
		var lo: int = int(def_pair[0])
		var hi: int = int(def_pair[1])
		var pair_v: Variant = raw_bounds.get(t_key, raw_bounds.get(int(t_key), null))
		if pair_v is Array and (pair_v as Array).size() >= 2:
			var pa: Array = pair_v as Array
			if typeof(pa[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(pa[1]) in [TYPE_INT, TYPE_FLOAT]:
				var f0: float = float(pa[0])
				var f1: float = float(pa[1])
				if not is_nan(f0) and not is_inf(f0) and not is_nan(f1) and not is_inf(f1):
					var c_lo: int = clampi(int(roundf(f0)), 1, 12)
					var c_hi: int = clampi(int(roundf(f1)), c_lo, 12)
					lo = c_lo
					hi = c_hi
				elif warn:
					push_warning("GameData.npc_agency: non-finite tier_cadence_bounds['%s']; using default" % t_key)
			elif warn:
				push_warning("GameData.npc_agency: non-numeric tier_cadence_bounds['%s']; using default" % t_key)
		elif raw_bounds.has(t_key) and warn:
			push_warning("GameData.npc_agency: malformed tier_cadence_bounds['%s']; using default" % t_key)
		norm_bounds[t_key] = [lo, hi]
	out["tier_cadence_bounds"] = norm_bounds

	# 2) Validate and clamp tier_cadence against tier_cadence_bounds.
	var raw_cad_v: Variant = out.get("tier_cadence", null)
	var raw_cad: Dictionary = raw_cad_v as Dictionary if raw_cad_v is Dictionary else {}
	var norm_cad: Dictionary = {}
	for t_key in ["0", "1", "2"]:
		var b_pair: Array = norm_bounds[t_key] as Array
		var lo: int = int(b_pair[0])
		var hi: int = int(b_pair[1])
		var def_c: int = clampi(int(_NPC_AGENCY_DEFAULT_CADENCE[t_key]), lo, hi)
		var cv: Variant = raw_cad.get(t_key, raw_cad.get(int(t_key), null))
		if cv == null or typeof(cv) not in [TYPE_INT, TYPE_FLOAT]:
			if warn and raw_cad.has(t_key):
				push_warning("GameData.npc_agency: invalid tier_cadence['%s']; defaulting to %d" % [t_key, def_c])
			norm_cad[t_key] = def_c
		else:
			var fc: float = float(cv)
			if is_nan(fc) or is_inf(fc):
				if warn:
					push_warning("GameData.npc_agency: non-finite tier_cadence['%s']; defaulting to %d" % [t_key, def_c])
				norm_cad[t_key] = def_c
			else:
				var ic: int = int(roundf(fc))
				var clamped_c: int = clampi(ic, lo, hi)
				if clamped_c != ic and warn:
					push_warning(
						"GameData.npc_agency: tier_cadence['%s']=%d out of [%d, %d]; clamped to %d"
						% [t_key, ic, lo, hi, clamped_c]
					)
				norm_cad[t_key] = clamped_c
	out["tier_cadence"] = norm_cad

	# 3) Validate scalar numeric tuning knobs against #51 GDD ranges.
	out["npc_agency_keep_years"] = _validate_int_range(out, "npc_agency_keep_years", 10, 1, 100, warn)
	out["demote_idle_seasons"] = _validate_int_range(out, "demote_idle_seasons", 80, 40, 200, warn)
	out["max_npc_travel_seasons"] = _validate_int_range(out, "max_npc_travel_seasons", 12, 1, 24, warn)
	out["max_coloc_shortlist"] = _validate_int_range(out, "max_coloc_shortlist", 16, 8, 32, warn)
	out["max_coloc_encounters_per_place"] = _validate_int_range(
		out, "max_coloc_encounters_per_place", 3, 1, 6, warn
	)
	out["upset_chance_threshold"] = _validate_float_range(out, "upset_chance_threshold", 0.35, 0.20, 0.45, warn)
	out["ambition_reveal_attitude"] = _validate_int_range(out, "ambition_reveal_attitude", 30, -100, 100, warn)
	out["rumour_window_seasons"] = _validate_int_range(out, "rumour_window_seasons", 8, 1, 40, warn)
	out["coloc_encounter_chance"] = _validate_float_range(out, "coloc_encounter_chance", 0.32, 0.0, 1.0, warn)
	out["mortal_agency_scale"] = _validate_float_range(out, "mortal_agency_scale", 1.0, 0.0, 2.0, warn)

	# 4) Validate senior_and_core_ranks list.
	var raw_ranks_v: Variant = out.get("senior_and_core_ranks", null)
	var norm_ranks: Array = []
	if raw_ranks_v is Array:
		var seen_ranks: Dictionary = {}
		for r_item in raw_ranks_v as Array:
			var r_s: String = str(r_item).strip_edges()
			if r_s != "" and not seen_ranks.has(r_s):
				seen_ranks[r_s] = true
				norm_ranks.append(r_s)
	if norm_ranks.is_empty():
		for def_r in _NPC_AGENCY_DEFAULT_RANKS:
			norm_ranks.append(def_r)
	out["senior_and_core_ranks"] = norm_ranks

	# 5) Validate ambitions entries (Formula B weights, cooldowns, realm bounds, trait_weights).
	var raw_ambs_v: Variant = out.get("ambitions", null)
	var norm_ambs: Array = []
	if raw_ambs_v is Array:
		var seen_ids: Dictionary = {}
		for i in (raw_ambs_v as Array).size():
			var entry_v: Variant = (raw_ambs_v as Array)[i]
			if not (entry_v is Dictionary):
				if warn:
					push_warning("GameData.npc_agency: ambitions[%d] is not a Dictionary (skipped)" % i)
				continue
			var entry: Dictionary = (entry_v as Dictionary).duplicate(true)
			var aid: String = str(entry.get("id", "")).strip_edges()
			if aid == "":
				if warn:
					push_warning("GameData.npc_agency: ambitions[%d] missing 'id' (skipped)" % i)
				continue
			if seen_ids.has(aid):
				if warn:
					push_warning("GameData.npc_agency: duplicate ambition id '%s' (keeping first)" % aid)
				continue
			seen_ids[aid] = true
			entry["id"] = aid
			entry["base_weight"] = _validate_float_range(entry, "base_weight", 1.0, 0.0, 10.0, warn)
			entry["cooldown_seasons"] = _validate_int_range(entry, "cooldown_seasons", 6, 0, 40, warn)
			entry["ttl_seasons"] = _validate_int_range(entry, "ttl_seasons", 8, 1, 40, warn)
			entry["requires_travel"] = bool(entry.get("requires_travel", false))
			var r_min: int = _validate_int_range(entry, "realm_min", 0, 0, 4, warn)
			var r_max: int = _validate_int_range(entry, "realm_max", 4, r_min, 4, warn)
			entry["realm_min"] = r_min
			entry["realm_max"] = r_max
			var hk: String = str(entry.get("hook_kind", "none")).strip_edges()
			entry["hook_kind"] = hk if hk != "" else "none"
			var tk: String = str(entry.get("title_key", "")).strip_edges()
			entry["title_key"] = tk if tk != "" else ("npc_agency.%s.name" % aid)
			var dk: String = str(entry.get("desc_key", "")).strip_edges()
			entry["desc_key"] = dk if dk != "" else ("npc_agency.%s.desc" % aid)
			var tw_raw: Variant = entry.get("trait_weights", null)
			var tw_norm: Dictionary = {}
			if tw_raw is Dictionary:
				for t_k in (tw_raw as Dictionary):
					var t_name: String = str(t_k).strip_edges()
					var t_val: Variant = (tw_raw as Dictionary)[t_k]
					if t_name != "" and typeof(t_val) in [TYPE_INT, TYPE_FLOAT]:
						var tf: float = float(t_val)
						if not is_nan(tf) and not is_inf(tf):
							tw_norm[t_name] = clampf(tf, -2.0, 2.0)
			entry["trait_weights"] = tw_norm
			norm_ambs.append(entry)
	out["ambitions"] = norm_ambs

	return out


const _NPC_ARCS_DEFAULT_STAGE_COOLDOWNS := {"1": 2, "2": 2, "3": 2, "4": 2}
const _NPC_ARCS_DEFAULT_BASE_ADVANCE := {"1": 0.45, "2": 0.40, "3": 0.35, "4": 0.60}
const _NPC_ARCS_DEFAULT_REALM_ESCAPE := {"0": 0.0, "1": 0.10, "2": 0.22, "3": 0.35, "4": 0.45}
const _NPC_ARCS_DEFAULT_BASE_FATAL := {
	"duel": 0.12,
	"vendetta_ambush": 0.28,
	"secret_realm_trap": 0.18,
	"war_front": 0.15,
	"extreme_execution": 0.50,
}


static func _validate_npc_emergent_arcs(raw: Dictionary, warn: bool) -> Dictionary:
	const LBL := "GameData.npc_emergent_arcs"
	var out: Dictionary = raw.duplicate(true)
	out["version"] = _validate_int_range(out, "version", 1, 1, 999, warn, LBL)

	var cfg_v: Variant = out.get("config", null)
	var cfg: Dictionary = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	if warn and not (cfg_v is Dictionary):
		push_warning("%s: missing 'config' dictionary (applying safe defaults)" % LBL)

	var hard_max: int = _validate_int_range(cfg, "arc_hard_max", 80, 10, 200, warn, LBL)
	cfg["arc_hard_max"] = hard_max
	cfg["arc_target"] = _validate_int_range(cfg, "arc_target", 70, 1, hard_max, warn, LBL)
	cfg["arc_band_min"] = _validate_int_range(cfg, "arc_band_min", 60, 0, int(cfg["arc_target"]), warn, LBL)
	cfg["max_new_arcs_per_season"] = _validate_int_range(cfg, "max_new_arcs_per_season", 6, 1, 20, warn, LBL)
	cfg["arc_warmup_cap"] = _validate_int_range(cfg, "arc_warmup_cap", 10, 1, 30, warn, LBL)
	cfg["warmup_seasons"] = _validate_int_range(cfg, "warmup_seasons", 10, 1, 40, warn, LBL)
	cfg["bootstrap_count"] = _validate_int_range(cfg, "bootstrap_count", 60, 0, hard_max, warn, LBL)
	cfg["stage_max_seasons"] = _validate_int_range(cfg, "stage_max_seasons", 12, 4, 40, warn, LBL)
	cfg["pair_arc_cooldown_seasons"] = _validate_int_range(cfg, "pair_arc_cooldown_seasons", 40, 4, 200, warn, LBL)
	cfg["recent_closed_cap"] = _validate_int_range(cfg, "recent_closed_cap", 64, 16, 256, warn, LBL)
	cfg["stage_cooldown_default"] = _validate_int_range(cfg, "stage_cooldown_default", 2, 0, 12, warn, LBL)
	cfg["urgency_per_season"] = _validate_float_range(cfg, "urgency_per_season", 0.10, 0.01, 0.50, warn, LBL)
	cfg["advance_floor"] = _validate_float_range(cfg, "advance_floor", 0.15, 0.05, 0.50, warn, LBL)
	cfg["advance_cap"] = _validate_float_range(cfg, "advance_cap", 1.0, float(cfg["advance_floor"]), 1.0, warn, LBL)
	cfg["family_share_min_mult"] = _validate_float_range(cfg, "family_share_min_mult", 0.5, 0.1, 1.0, warn, LBL)
	cfg["family_share_max_mult"] = _validate_float_range(cfg, "family_share_max_mult", 2.0, 1.0, 5.0, warn, LBL)
	cfg["family_share_floor"] = _validate_float_range(cfg, "family_share_floor", 0.02, 0.005, 0.25, warn, LBL)
	cfg["max_family_share"] = _validate_float_range(cfg, "max_family_share", 0.25, 0.125, 0.50, warn, LBL)

	var sc_raw: Dictionary = cfg.get("stage_cooldowns", {}) as Dictionary if cfg.get("stage_cooldowns") is Dictionary else {}
	var sc_norm: Dictionary = {}
	for sk in ["1", "2", "3", "4"]:
		sc_norm[sk] = _validate_int_range(sc_raw, sk, int(_NPC_ARCS_DEFAULT_STAGE_COOLDOWNS[sk]), 0, 12, warn, LBL)
	cfg["stage_cooldowns"] = sc_norm

	var ba_raw: Dictionary = cfg.get("base_advance", {}) as Dictionary if cfg.get("base_advance") is Dictionary else {}
	var ba_norm: Dictionary = {}
	for sk in ["1", "2", "3", "4"]:
		ba_norm[sk] = _validate_float_range(ba_raw, sk, float(_NPC_ARCS_DEFAULT_BASE_ADVANCE[sk]), 0.05, 1.0, warn, LBL)
	cfg["base_advance"] = ba_norm

	var mort_v: Variant = cfg.get("mortality", null)
	var mort: Dictionary = (mort_v as Dictionary).duplicate(true) if mort_v is Dictionary else {}
	mort["escape_floor"] = _validate_float_range(mort, "escape_floor", -0.30, -0.50, 0.0, warn, LBL)
	mort["escape_cap"] = _validate_float_range(mort, "escape_cap", 0.85, 0.50, 0.95, warn, LBL)
	mort["fatal_floor"] = _validate_float_range(mort, "fatal_floor", 0.02, 0.01, 0.20, warn, LBL)
	mort["fatal_cap"] = _validate_float_range(mort, "fatal_cap", 0.65, float(mort["fatal_floor"]), 0.95, warn, LBL)
	mort["cast_early_buffer_max"] = _validate_float_range(mort, "cast_early_buffer_max", 0.30, 0.0, 0.50, warn, LBL)
	mort["cast_early_buffer_end_year"] = _validate_int_range(mort, "cast_early_buffer_end_year", 1230, 1200, 1400, warn, LBL)
	mort["cast_early_buffer_span_years"] = _validate_float_range(mort, "cast_early_buffer_span_years", 30.0, 1.0, 200.0, warn, LBL)
	mort["talisman_bonus"] = _validate_float_range(mort, "talisman_bonus", 0.25, 0.0, 0.50, warn, LBL)
	mort["cautious_bonus"] = _validate_float_range(mort, "cautious_bonus", 0.15, 0.0, 0.40, warn, LBL)
	mort["reckless_penalty"] = _validate_float_range(mort, "reckless_penalty", -0.15, -0.40, 0.0, warn, LBL)
	mort["severe_injury_penalty"] = _validate_float_range(mort, "severe_injury_penalty", -0.15, -0.40, 0.0, warn, LBL)

	var re_raw: Dictionary = mort.get("realm_escape", {}) as Dictionary if mort.get("realm_escape") is Dictionary else {}
	var re_norm: Dictionary = {}
	for rk in ["0", "1", "2", "3", "4"]:
		re_norm[rk] = _validate_float_range(re_raw, rk, float(_NPC_ARCS_DEFAULT_REALM_ESCAPE[rk]), 0.0, 0.85, warn, LBL)
	mort["realm_escape"] = re_norm

	var bf_raw: Dictionary = mort.get("base_fatal", {}) as Dictionary if mort.get("base_fatal") is Dictionary else {}
	var bf_norm: Dictionary = {}
	for ck in _NPC_ARCS_DEFAULT_BASE_FATAL:
		bf_norm[ck] = _validate_float_range(bf_raw, str(ck), float(_NPC_ARCS_DEFAULT_BASE_FATAL[ck]), 0.01, 1.0, warn, LBL)
	for extra_k in bf_raw:
		var ks: String = str(extra_k).strip_edges()
		if ks != "" and not bf_norm.has(ks):
			bf_norm[ks] = _validate_float_range(bf_raw, ks, 0.15, 0.01, 1.0, warn, LBL)
	mort["base_fatal"] = bf_norm
	cfg["mortality"] = mort
	out["config"] = cfg

	var raw_fams_v: Variant = out.get("families", null)
	var norm_fams: Array = []
	if raw_fams_v is Array:
		var seen_fids: Dictionary = {}
		for i in (raw_fams_v as Array).size():
			var fv: Variant = (raw_fams_v as Array)[i]
			if not (fv is Dictionary):
				if warn:
					push_warning("%s: families[%d] is not a Dictionary (skipped)" % [LBL, i])
				continue
			var fam: Dictionary = (fv as Dictionary).duplicate(true)
			var fid: String = str(fam.get("id", "")).strip_edges()
			if fid == "" or seen_fids.has(fid):
				if warn:
					push_warning("%s: families[%d] missing or duplicate id '%s' (skipped)" % [LBL, i, fid])
				continue
			seen_fids[fid] = true
			fam["id"] = fid
			fam["base_weight"] = _validate_float_range(fam, "base_weight", 1.0, 0.1, 5.0, warn, LBL)
			fam["target_share"] = _validate_float_range(fam, "target_share", 0.125, 0.05, 0.25, warn, LBL)
			fam["min_realm"] = _validate_int_range(fam, "min_realm", 0, 0, 4, warn, LBL)
			fam["is_romance"] = bool(fam.get("is_romance", false))
			fam["respects_celibate"] = bool(fam.get("respects_celibate", false))
			if not (fam.get("variants") is Array):
				fam["variants"] = []
			norm_fams.append(fam)
	out["families"] = norm_fams

	return out


static func _validate_dynamic_ages(raw: Dictionary, warn: bool) -> Dictionary:
	const LBL := "GameData.dynamic_ages"
	var out: Dictionary = raw.duplicate(true)
	out["version"] = _validate_int_range(out, "version", 1, 1, 999, warn, LBL)
	var init_era: String = str(out.get("initial_era_id", "great_compact")).strip_edges()
	if init_era == "":
		init_era = "great_compact"
	out["initial_era_id"] = init_era
	var min_y: int = _validate_int_range(out, "era_min_years", 30, 20, 50, warn, LBL)
	var soft_y: int = _validate_int_range(out, "era_soft_min_years", 35, min_y, 60, warn, LBL)
	var max_y: int = _validate_int_range(out, "era_max_years", 75, maxi(soft_y + 1, 50), 120, warn, LBL)
	out["era_min_years"] = min_y
	out["era_soft_min_years"] = soft_y
	out["era_max_years"] = max_y
	out["era_margin_hi"] = _validate_float_range(out, "era_margin_hi", 0.30, 0.0, 0.60, warn, LBL)
	out["era_margin_lo"] = _validate_float_range(out, "era_margin_lo", 0.05, 0.0, float(out["era_margin_hi"]), warn, LBL)
	out["era_score_floor"] = _validate_float_range(out, "era_score_floor", 0.45, 0.20, 0.80, warn, LBL)
	out["era_repeat_penalty"] = _validate_float_range(out, "era_repeat_penalty", 0.65, 0.30, 1.0, warn, LBL)
	var mod_cap: float = _validate_float_range(out, "era_modifier_cap", 0.20, 0.05, 0.20, warn, LBL)
	out["era_modifier_cap"] = mod_cap
	out["gdp_baseline"] = _validate_float_range(out, "gdp_baseline", 250000.0, 1000.0, 1e9, warn, LBL)
	out["auc_baseline"] = _validate_float_range(out, "auc_baseline", 50000.0, 1000.0, 1e9, warn, LBL)
	out["great_power_slots"] = _validate_int_range(out, "great_power_slots", 6, 4, 8, warn, LBL)
	out["great_sect_global_cap"] = _validate_int_range(out, "great_sect_global_cap", 9, 7, 12, warn, LBL)
	out["promote_score_ratio"] = _validate_float_range(out, "promote_score_ratio", 0.50, 0.35, 1.20, warn, LBL)
	out["promote_score_floor"] = _validate_float_range(out, "promote_score_floor", 1800.0, 100.0, 1e6, warn, LBL)
	out["promote_sustain_years"] = _validate_int_range(out, "promote_sustain_years", 3, 1, 10, warn, LBL)
	out["demote_score_ratio"] = _validate_float_range(out, "demote_score_ratio", 0.35, 0.10, 0.80, warn, LBL)
	out["demote_sustain_years"] = _validate_int_range(out, "demote_sustain_years", 5, 1, 10, warn, LBL)
	out["hegemony_ratio_threshold"] = _validate_float_range(out, "hegemony_ratio_threshold", 1.50, 1.25, 2.00, warn, LBL)
	out["coalition_friction_slope"] = _validate_float_range(out, "coalition_friction_slope", 40.0, 10.0, 80.0, warn, LBL)
	out["coalition_friction_cap"] = _validate_int_range(out, "coalition_friction_cap", 35, 10, 50, warn, LBL)
	out["coalition_pact_bonus"] = _validate_float_range(out, "coalition_pact_bonus", 15.0, 0.0, 30.0, warn, LBL)
	out["ruin_map_cap"] = _validate_int_range(out, "ruin_map_cap", 64, 16, 128, warn, LBL)
	out["ruin_ledger_cap"] = _validate_int_range(out, "ruin_ledger_cap", 128, int(out["ruin_map_cap"]), 256, warn, LBL)
	out["ruin_megabattle_casualties"] = _validate_int_range(out, "ruin_megabattle_casualties", 30, 15, 100, warn, LBL)
	out["ruin_megabattle_high_realm_casualties"] = _validate_int_range(out, "ruin_megabattle_high_realm_casualties", 2, 1, 10, warn, LBL)
	out["ruin_delve_cap"] = _validate_float_range(out, "ruin_delve_cap", 2500.0, 100.0, 50000.0, warn, LBL)
	out["ruin_pool_salvage_cap"] = _validate_float_range(out, "ruin_pool_salvage_cap", 300.0, 10.0, 5000.0, warn, LBL)
	out["min_active_markets"] = _validate_int_range(out, "min_active_markets", 1, 1, 16, warn, LBL)
	out["dao_lineage_cap"] = _validate_int_range(out, "dao_lineage_cap", 128, 32, 256, warn, LBL)
	out["lineage_cult_bonus_cap"] = _validate_float_range(out, "lineage_cult_bonus_cap", 0.08, 0.0, 0.08, warn, LBL)
	out["lineage_bt_bonus_cap"] = _validate_float_range(out, "lineage_bt_bonus_cap", 0.03, 0.0, 0.03, warn, LBL)
	out["annual_series_recent_annual_years"] = _validate_int_range(out, "annual_series_recent_annual_years", 200, 100, 250, warn, LBL)
	out["annual_series_max_points"] = _validate_int_range(out, "annual_series_max_points", 250, 200, 300, warn, LBL)
	out["annual_series_max_gz_bytes"] = _validate_int_range(out, "annual_series_max_gz_bytes", 25600, 4096, 35840, warn, LBL)

	var raw_pw: Dictionary = out.get("power_weights", {}) as Dictionary if out.get("power_weights") is Dictionary else {}
	var pw_norm: Dictionary = {
		"w_realms": _validate_float_range(raw_pw, "w_realms", 1.0, 0.1, 10.0, warn, LBL),
		"w_treasury": _validate_float_range(raw_pw, "w_treasury", 2.0, 0.1, 10.0, warn, LBL),
		"w_territory": _validate_float_range(raw_pw, "w_territory", 1.6, 0.1, 10.0, warn, LBL),
		"w_prestige": _validate_float_range(raw_pw, "w_prestige", 1.25, 0.1, 10.0, warn, LBL),
		"p_r": [1, 8, 60, 400, 3000],
	}
	if raw_pw.get("p_r") is Array and (raw_pw["p_r"] as Array).size() >= 5:
		var pr_out: Array = []
		for i in 5:
			pr_out.append(maxi(1, int((raw_pw["p_r"] as Array)[i])))
		pw_norm["p_r"] = pr_out
	out["power_weights"] = pw_norm

	var lo_m: float = 1.0 - mod_cap
	var hi_m: float = 1.0 + mod_cap
	var arch_by_id: Dictionary = {}
	var norm_archs: Array = []
	var raw_archs_v: Variant = out.get("archetypes", null)
	if raw_archs_v is Array:
		for raw_a in raw_archs_v as Array:
			if not (raw_a is Dictionary):
				continue
			var ad: Dictionary = (raw_a as Dictionary).duplicate(true)
			var aid: String = str(ad.get("id", "")).strip_edges()
			if aid == "" or arch_by_id.has(aid):
				continue
			var mods_raw: Dictionary = ad.get("modifiers", {}) as Dictionary if ad.get("modifiers") is Dictionary else {}
			var mods_norm: Dictionary = {}
			for mk in mods_raw:
				var mks: String = str(mk).strip_edges()
				if mks != "":
					mods_norm[mks] = _validate_float_range(mods_raw, mks, 1.0, lo_m, hi_m, warn, LBL)
			ad["id"] = aid
			ad["modifiers"] = mods_norm
			arch_by_id[aid] = ad
			norm_archs.append(ad)
	out["archetypes"] = norm_archs
	out["archetypes_by_id"] = arch_by_id
	return out
