class_name StatSheet
extends RefCounted
## Aggregates every stat modifier a character has, keeping the source of each one so any total

## Stats a piece applies to itself, not to the sheet. `artifact_slots` from a worn piece is counted by EquipSlots,
const ARTIFACT_LOCAL_STATS := ["artifact_attack_pct", "artifact_defense_pct", "element_affinity_pct", "artifact_slots"]
const _ARTIFACT_LOCAL_SET := {
	"artifact_attack_pct": true, "artifact_defense_pct": true, "element_affinity_pct": true, "artifact_slots": true
}
const _CONTROL_STATS := {"than_thuc_pct": true, "artifact_slots": true, "single_artifact": true, "than_hon": true}
## Modifier kinds that breakthrough_chance treats apart (Realms Formulas C).
const KIND_TREE := "tree"
const KIND_PERK := "perk"
## Modifiers worn pieces put on the sheet (the item-slot count leaves them out: Item Database rule 11).
const KIND_ITEM := "item"
## NPC Relationships rule 15a: a row the hook pass gives from a tie (source `tie`).
const KIND_TIE := "tie"
## NPC Interaction & Dialogue (#30): temporary seasonal buff granted by an interaction (e.g. teaching insight).
const KIND_INTERACTION := "interaction"
## Heavenly Tribulation (#22): lasting stat buff granted on surviving a tribulation (tribulation_tempered).
const KIND_TRIBULATION := "tribulation"
## Template Quests (#31): lasting stat boon granted on completing a Major or Legendary quest.
const KIND_QUEST_BOON := "quest_boon"
## The Way (#39, ADR-0016 Decision 5): Way node stat lines & held Way Effect lines.
const KIND_WAY := "way"

## stat -> Array of {source, value, kind}
var _mods: Dictionary = {}
## Scoped lines, in order: {source, stat, value, kind, scope}
var _scoped: Array = []
var _held_effects: Array = []
var _gd: GameData = null
var _meta: Dictionary = {}
var _units_cache: Dictionary = {}
## Numeric-only fast mode for CombatPower.compute_total (no Breakdown/source strings; exact integer grid sums).
var _numeric: bool = false
## Combat fast mode (build_combat / build_combat_pre_item): tracks both all-source and non-item integer sums
var _combat_mode: bool = false
var _split_item_sums: bool = false
var _no_item_shared: bool = false
var _building: bool = false
var _num_sums: Dictionary = {}
var _num_sums_no_item: Dictionary = {}
var _item_num_sums: Dictionary = {}
var _curve_ceil_keys: Dictionary = {}
var _meta_cc_loaded: bool = false
var _num_pos: Dictionary = {}
var _num_neg: Dictionary = {}
var _t_min: float = 1.0
var _t_max: float = 150.0
var _has_t_bounds: bool = false
## Pre-aggregated non-item scoped sums in integer grid units: scope_key -> int; _scoped_meta: scope_key -> [stat, scope].
var _scoped_sums: Dictionary = {}
var _scoped_meta: Dictionary = {}
var _scoped_built: bool = false
var _scoped_shared: bool = false
var _has_scoped_convert: bool = false
var _cached_control: Variant = null
var _cached_control_arts: Array = []
var _cached_control_eq: Array = []
var _cached_control_slots: Dictionary = {}
var _cached_control_natal: String = ""
static var _units_mutex: Mutex = Mutex.new()
static var _gd_units_cache: Dictionary = {}  # gid -> {reg, src, units, non_fight_labels, ...}
static var _last_gd_id: int = 0
static var _last_meta: Dictionary = {}
static var _last_frozen: bool = false
static var _empty_meta: Dictionary = {}
const _MAX_UNITS_CACHE: int = 64
const _MODE_FULL := 0
const _MODE_NUMERIC := 1
const _MODE_COMBAT_PRE_ITEM := 2


static func _gd_meta_for(gd: GameData) -> Dictionary:
	if gd == null:
		_units_mutex.lock()
		if _empty_meta.is_empty():
			var empty_d := {
				"frozen": true, "units": {}, "non_fight_labels": {}, "labels": {}, "t_min": 1.0, "t_max": 150.0,
				"pair_pct": 0.0, "cycle": PackedStringArray(), "hall_lut": {}, "pb_kinds": {},
				"combat_effects": {}, "curve_ceil_keys": {}, "el_effects": {}, "variant_parents": {},
				"bonus_curves": {}, "bonus_ceilings": {}, "items_sets": {}, "has_traits": false,
				"has_creatures": false, "has_talismans": false, "has_attrs": false, "bcs": null,
				"hd": {}, "phu_bao_pen": -30.0, "tree_bt_k": 0.0, "sheet_from_fx": {}, "set_pieces": {},
			}
			for ek in empty_d:
				if empty_d[ek] is Dictionary:
					(empty_d[ek] as Dictionary).make_read_only()
			empty_d.make_read_only()
			_empty_meta = empty_d
		var em_out: Dictionary = _empty_meta
		_units_mutex.unlock()
		return em_out
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_units_mutex.lock()
	if gid == _last_gd_id and _last_frozen and is_frz and not _last_meta.is_empty() and is_same((_last_meta["_wr"] as WeakRef).get_ref(), gd):
		var fast_frz: Dictionary = _last_meta; _units_mutex.unlock(); return fast_frz
	if is_frz:
		var f_entry: Variant = _gd_units_cache.get(gid, null)
		if f_entry is Dictionary and bool((f_entry as Dictionary).get("frozen", false)) and is_same(((f_entry as Dictionary)["_wr"] as WeakRef).get_ref(), gd):
			var fed: Dictionary = f_entry as Dictionary
			_last_gd_id = gid; _last_meta = fed; _last_frozen = true; _units_mutex.unlock(); return fed
	_units_mutex.unlock()
	var reg: DataRegistry = gd.registry
	var hr: bool = reg != null
	var src_v: Variant = gd.file("character_stat_labels") if (hr and reg.has_file("character_stat_labels")) else null
	var attr_v: Variant = gd.attributes() if (hr and reg.has_file("character_attributes")) else null
	var pb_v: Variant = gd.file(ProvinceBuildings.FILE) if (hr and reg.has_file(ProvinceBuildings.FILE)) else null
	var el_v: Variant = gd.elements_file() if (hr and reg.has_file("character_elements")) else null
	var fx_v: Variant = gd.file("combat_effects") if (hr and reg.has_file("combat_effects")) else null
	var is_v: Variant = gd.file("items_sets") if (hr and reg.has_file("items_sets")) else null
	var tal_v: Variant = gd.file(Talismans.CONFIG_FILE) if (hr and reg.has_file(Talismans.CONFIG_FILE)) else null
	var dd_v: Variant = gd.dao_do_config() if (hr and reg.has_file("dao_do_tree")) else null
	_units_mutex.lock()
	var entry: Variant = _gd_units_cache.get(gid, null)
	if entry is Dictionary and is_same(((entry as Dictionary)["_wr"] as WeakRef).get_ref(), gd) and (not is_frz or bool((entry as Dictionary).get("frozen", false))):
		var ed: Dictionary = entry as Dictionary
		if is_same(ed.get("reg", null), reg) and is_same(ed.get("src", null), src_v) and is_same(ed.get("attr_src", null), attr_v) and is_same(ed.get("pb_src", null), pb_v) and is_same(ed.get("el_src", null), el_v) and is_same(ed.get("fx_src", null), fx_v) and is_same(ed.get("is_src", null), is_v) and is_same(ed.get("tal_src", null), tal_v) and is_same(ed.get("dd_src", null), dd_v):
			_last_gd_id = gid; _last_meta = ed; _last_frozen = is_frz and bool(ed.get("frozen", false)); _units_mutex.unlock(); return ed
	_units_mutex.unlock()
	var src: Dictionary = src_v as Dictionary if src_v is Dictionary else {}
	var attr_src: Dictionary = attr_v as Dictionary if attr_v is Dictionary else {}
	var pb_src: Dictionary = pb_v as Dictionary if pb_v is Dictionary else {}
	var el_src: Dictionary = el_v as Dictionary if el_v is Dictionary else {}
	var fx_src: Dictionary = fx_v as Dictionary if fx_v is Dictionary else {}
	var is_src: Dictionary = is_v as Dictionary if is_v is Dictionary else {}
	var tal_src: Dictionary = tal_v as Dictionary if tal_v is Dictionary else {}
	var dd_src: Dictionary = dd_v as Dictionary if dd_v is Dictionary else {}
	var units_dict: Dictionary = {}
	var non_fight_labels: Dictionary = {}
	var labels_v: Variant = src.get("labels", null)
	if labels_v is Dictionary:
		var labels_d: Dictionary = labels_v as Dictionary
		for k in labels_d:
			var ks: String = str(k)
			units_dict[ks] = 1.0 / gd.stat_precision(ks)
			var lv: Variant = labels_d[k]
			if not (lv is Dictionary) or not bool((lv as Dictionary).get("fight_only", false)):
				non_fight_labels[ks] = true
	var overrides_v: Variant = src.get("precision_overrides", null)
	if overrides_v is Dictionary:
		for k in overrides_v as Dictionary:
			var ks: String = str(k)
			units_dict[ks] = 1.0 / gd.stat_precision(ks)
	var derived: Dictionary = attr_src.get("derived", {})
	var lc_attr: Dictionary = attr_src.get("linh_can", {})
	var t_min: float = float(derived.get("effective_talent_min", 1.0))
	var t_max: float = float(derived.get("effective_talent_max", 150.0))
	var pair_pct: float = float(lc_attr.get("pair_bonus_pct", 0.0))
	var raw_cycle: Array = Array(el_src.get("cycle", []))
	var cycle := PackedStringArray()
	cycle.resize(raw_cycle.size())
	for ci in raw_cycle.size():
		cycle[ci] = str(raw_cycle[ci])
	var hall_lut: Dictionary = {}
	var kinds_v: Variant = pb_src.get("kinds", null)
	if kinds_v is Dictionary:
		var kinds_d: Dictionary = kinds_v as Dictionary
		for hk in kinds_d:
			var kd_v: Variant = kinds_d[hk]
			if not (kd_v is Dictionary):
				continue
			var kd: Dictionary = kd_v as Dictionary
			var ms_v: Variant = kd.get("member_stats", null)
			var ss_v: Variant = kd.get("seat_stats", null)
			var m_stats := PackedStringArray()
			var m_vals := PackedFloat64Array()
			if ms_v is Dictionary:
				for st in ms_v as Dictionary:
					m_stats.append(str(st))
					m_vals.append(float((ms_v as Dictionary)[st]))
			var s_stats := PackedStringArray()
			var s_vals := PackedFloat64Array()
			if ss_v is Dictionary:
				for st in ss_v as Dictionary:
					s_stats.append(str(st))
					s_vals.append(float((ss_v as Dictionary)[st]))
			if not m_stats.is_empty() or not s_stats.is_empty():
				var h_row: Array = [m_stats, m_vals, s_stats, s_vals]
				h_row.make_read_only()
				hall_lut[str(hk)] = h_row
	var curves_d: Dictionary = attr_src.get("bonus_curves", {}) if attr_src.get("bonus_curves", null) is Dictionary else {}
	var ceils_d: Dictionary = attr_src.get("bonus_ceilings", {}) if attr_src.get("bonus_ceilings", null) is Dictionary else {}
	var cc_keys: Dictionary = {}
	for ck in curves_d:
		if float(curves_d[ck]) > 0.0:
			cc_keys[str(ck)] = true
	for ck in ceils_d:
		if float(ceils_d[ck]) >= 0.0:
			cc_keys[str(ck)] = true
	var fx_effects: Dictionary = fx_src.get("effects", {}) if fx_src.get("effects") is Dictionary else {}
	var sheet_from_fx: Dictionary = {}
	for ef_k in fx_effects:
		var ev: Variant = fx_effects[ef_k]
		if not (ev is Dictionary) or (ev as Dictionary).get("not_run", false): continue
		var sf_v: Variant = (ev as Dictionary).get("sheet_from", null)
		if sf_v is Array and not (sf_v as Array).is_empty():
			var tuples: Array = []
			for f_raw in sf_v as Array:
				var fd: Dictionary = f_raw as Dictionary
				var t: Array = [fd.from if fd.from is String else str(fd.from), fd.key if fd.key is String else str(fd.key), float(fd.factor)]
				t.make_read_only(); tuples.append(t)
			tuples.make_read_only()
			sheet_from_fx[ef_k as String if ef_k is String else str(ef_k)] = tuples
	var set_pieces: Dictionary = {}
	var sets_raw: Variant = is_src.get("sets", null)
	if sets_raw is Array:
		for s_raw in sets_raw as Array:
			if s_raw is Dictionary and (s_raw as Dictionary).get("pieces") is Array:
				for pc_raw in (s_raw as Dictionary)["pieces"] as Array:
					set_pieces[pc_raw as String if pc_raw is String else str(pc_raw)] = true
	for ro_d in [units_dict, non_fight_labels, hall_lut, cc_keys, sheet_from_fx, set_pieces]:
		(ro_d as Dictionary).make_read_only()
	var pb_cfg_d: Dictionary = tal_src.get("phu_bao", {}) if tal_src.get("phu_bao", null) is Dictionary else {}
	var meta := {
		"_wr": weakref(gd), "frozen": is_frz, "reg": reg, "src": src_v, "attr_src": attr_v, "pb_src": pb_v,
		"el_src": el_v, "fx_src": fx_v, "is_src": is_v, "tal_src": tal_v, "dd_src": dd_v,
		"units": units_dict, "non_fight_labels": non_fight_labels,
		"labels": labels_v as Dictionary if labels_v is Dictionary else {},
		"t_min": t_min, "t_max": t_max, "pair_pct": pair_pct, "cycle": cycle,
		"hall_lut": hall_lut, "pb_kinds": kinds_v as Dictionary if kinds_v is Dictionary else {},
		"combat_effects": fx_effects, "curve_ceil_keys": cc_keys,
		"sheet_from_fx": sheet_from_fx, "set_pieces": set_pieces,
		"el_effects": el_src.get("element_effects", {}),
		"variant_parents": lc_attr.get("variant_parents", {}),
		"bonus_curves": curves_d, "bonus_ceilings": ceils_d, "items_sets": is_src,
		"has_traits": hr and reg.has_file(NpcTraits.FILE),
		"has_creatures": hr and reg.has_file("creatures_linh_thu"),
		"has_talismans": hr and reg.has_file(Talismans.CONFIG_FILE),
		"has_attrs": hr and reg.has_file("character_attributes"),
		"bcs": derived.get("blood_commands_spirit", null),
		"hd": derived.get("heart_demon_strength", {}),
		"phu_bao_pen": float(pb_cfg_d.get("exhaustion_cultivation_speed_pct", -30.0)),
		"tree_bt_k": float(dd_src.get("tree_breakthrough_k", 0.0)),
	}
	meta.make_read_only()
	_units_mutex.lock()
	var prev_e: Variant = _gd_units_cache.get(gid, null)
	if not is_frz and prev_e is Dictionary and bool((prev_e as Dictionary).get("frozen", false)) and is_same(((prev_e as Dictionary)["_wr"] as WeakRef).get_ref(), gd):
		var ped: Dictionary = prev_e as Dictionary
		_last_gd_id = gid; _last_meta = ped; _last_frozen = true; _units_mutex.unlock(); return ped
	if _gd_units_cache.size() >= _MAX_UNITS_CACHE:
		var dead_ids: Array = []
		for cid in _gd_units_cache:
			var cv: Variant = _gd_units_cache[cid]
			if not (cv is Dictionary) or not ((cv as Dictionary).get("_wr") is WeakRef) or ((cv as Dictionary)["_wr"] as WeakRef).get_ref() == null:
				dead_ids.append(cid)
		for cid in dead_ids:
			_gd_units_cache.erase(cid)
		if _gd_units_cache.size() >= _MAX_UNITS_CACHE:
			_gd_units_cache.clear()
	_gd_units_cache[gid] = meta
	_last_gd_id = gid
	_last_meta = meta
	_last_frozen = is_frz
	_units_mutex.unlock()
	return meta


static func _units_map_for(gd: GameData) -> Dictionary:
	return _gd_meta_for(gd).units as Dictionary


## Canonical bucket key for a scoped modifier line preserving exact tag order for engine parity.
static func scope_key(stat: String, scope: Array) -> String:
	var n: int = scope.size()
	if n == 1:
		return stat + "|" + str(scope[0])
	var parts := PackedStringArray()
	parts.resize(n)
	for i in n:
		parts[i] = str(scope[i])
	return stat + "|" + ",".join(parts)


## True iff [member _cached_control] is populated and still matches [param c]'s current equipped state.
func has_valid_cached_control(c: Character) -> bool:
	if not (_cached_control is Dictionary) or c == null or _cached_control_natal != c.natal_item_id:
		return false
	if not (_cached_control_slots.is_empty() and c.equip_slots.is_empty()) and _cached_control_slots != c.equip_slots:
		return false
	return _cached_control_eq == c.equipped


func _set_cached_control(c: Character, ctrl: Dictionary, used_arts: Array = []) -> void:
	_cached_control = ctrl
	_cached_control_arts = used_arts
	_cached_control_eq = c.equipped.duplicate()
	_cached_control_slots = {} if c.equip_slots.is_empty() else c.equip_slots.duplicate()
	_cached_control_natal = c.natal_item_id


## Returns true iff this sheet runs in numeric-only accumulator mode (`build_numeric` / `build_combat`).
func is_numeric_mode() -> bool:
	return _numeric


## Returns true iff this sheet runs in fast combat mode (`build_combat` / `build_combat_pre_item`).
func is_combat_mode() -> bool:
	return _combat_mode


## Returns true while a build pipeline is actively populating this sheet.
func is_building() -> bool:
	return _building


## Returns true iff item sums are tracked separately from pre-item sums (`build_combat` / `clone_and_apply_items`).
func splits_item_sums() -> bool:
	return _split_item_sums


## Returns the integer-grid quantization multiplier (`1 / precision`) for [param stat].
func units_for(stat: String) -> float:
	return _units(stat)


## Returns the cached stat-to-unit dictionary for this sheet's [GameData].
func units_table() -> Dictionary:
	return _units_cache


## Returns the cached [method CombatPower.controlled] dictionary if set, or null.
func cached_control() -> Variant:
	return _cached_control


## Returns the cached controlled item record array paired with [method cached_control].
func cached_control_arts() -> Array:
	return _cached_control_arts


## Returns the held effect names recorded during tree, mastery, and Way phases.
func held_effects_list() -> Array:
	return _held_effects


## Public typed sink for adding a single plain modifier in either numeric or full Breakdown mode.
func add_numeric_mod(stat: String, value: float) -> void:
	if _numeric:
		add_mod_num(stat, value)
	else:
		add_mod("", stat, value)


## Public batch sink for adding parallel [param stats] and [param vals] arrays (optionally scaled by [param scale]).
func add_numeric_packed(stats: PackedStringArray, vals: PackedFloat64Array, scale: float = 1.0) -> void:
	add_numeric_slice(stats, vals, 0, stats.size(), scale)


## Public batch sink for adding a contiguous slice `[lo, hi)` of parallel [param stats] and [param vals]
func add_numeric_slice(
	stats: PackedStringArray, vals: PackedFloat64Array, lo: int, hi: int, scale: float = 1.0
) -> void:
	if _numeric and _building and not _split_item_sums:
		var sums: Dictionary = _num_sums
		var ucache: Dictionary = _units_cache
		var gd_ref: GameData = _gd
		var check_cc: bool = not _meta_cc_loaded or not _curve_ceil_keys.is_empty()
		for i in range(lo, hi):
			var st: String = stats[i]
			var u_v: Variant = ucache.get(st)
			var u: float = (
				float(u_v) if u_v != null else ((1.0 / gd_ref.stat_precision(st)) if gd_ref != null else 100.0)
			)
			var q: int = int(floorf(vals[i] * scale * u + 1e-6))
			sums[st] = int(sums.get(st, 0)) + q
			if check_cc:
				_track_numeric_sign(st, q)
	elif _numeric:
		for i in range(lo, hi):
			add_mod_num(stats[i], vals[i] * scale)
	else:
		for i in range(lo, hi):
			add_mod("", stats[i], vals[i] * scale)


## Public batch sink for pre-quantized integer sums indexed into [param stat_names].
func add_quantized_plain_sums(
	stat_names: PackedStringArray,
	stat_idx_list: PackedInt32Array,
	q_sums: PackedInt64Array,
	units_arr: PackedFloat64Array = PackedFloat64Array()
) -> void:
	var sums: Dictionary = _num_sums
	var ucache: Dictionary = _units_cache
	var fill_units: bool = not units_arr.is_empty()
	var split: bool = _split_item_sums
	var no_item_sums: Dictionary = _num_sums_no_item
	var check_cc: bool = not _meta_cc_loaded or not _curve_ceil_keys.is_empty()
	for i in stat_idx_list.size():
		var sidx: int = stat_idx_list[i]
		var st: String = stat_names[sidx]
		var q: int = q_sums[i]
		sums[st] = int(sums.get(st, 0)) + q
		if split:
			no_item_sums[st] = int(no_item_sums.get(st, 0)) + q
		if check_cc:
			_track_numeric_sign(st, q)
		if fill_units and not ucache.has(st):
			if ucache.is_read_only():
				ucache = ucache.duplicate()
				_units_cache = ucache
			ucache[st] = units_arr[sidx]


## Public typed sink for adding a scoped modifier (routes to combat scoped sums in combat mode, or [method add_mod] in full mode).
func add_scoped_combat_mod(stat: String, value: float, scope: Array) -> void:
	if _combat_mode:
		_add_scoped_combat(stat, value, scope)
	elif not _numeric:
		add_mod("", stat, value, "", scope)


## Returns true iff [param stat] has a configured bonus curve or bonus ceiling in [GameData].
func is_curved_or_capped(stat: String) -> bool:
	if _curve_ceil_keys.has(stat):
		return true
	return not _meta_cc_loaded and _gd != null and (_curve(stat) > 0.0 or _ceiling(stat) >= 0.0)


func _merge_held_effects(raw_fx: Array) -> Array:
	if raw_fx.is_empty():
		return []
	var added: Array = []
	if not _held_effects.is_empty():
		_held_effects = _held_effects.duplicate()
	for fname in raw_fx:
		if not _held_effects.has(fname):
			_held_effects.append(fname)
			added.append(fname)
	return added


func _apply_effect_static_lines(fx_lib: Dictionary, fx_names: Array, src_fmt: String, kind: String, mode: int) -> void:
	for ename in fx_names:
		var es: String = ename if ename is String else str(ename)
		var e: Dictionary = fx_lib.get(es.split(" (")[0] if es.contains(" (") else es, {})
		if e.is_empty() or e.get("not_run"):
			continue
		for ln in e.get("lines", []):
			var sc: Variant = ln.get("scope", null)
			var st: String = ln.key if ln.key is String else str(ln.key)
			var val: float = float(ln.value)
			if mode == _MODE_FULL:
				add_mod(src_fmt % es, st, val, kind, Array(sc) if sc != null else [])
			elif sc == null or (sc is Array and (sc as Array).is_empty()):
				add_mod_num(st, val)
			elif mode == _MODE_COMBAT_PRE_ITEM:
				add_scoped_combat_mod(st, val, sc as Array)


## Returns true iff this sheet carries at least one scoped modifier for [param stat] (O(1) for `"convert_pct"`).
func has_scoped_stat(stat: String) -> bool:
	if stat == "convert_pct":
		return _has_scoped_convert
	for m in scoped_lines():
		if str(m.stat) == stat:
			return true
	return false


static func _append_combat_kv(out: Array, key_s: String, v: float) -> void:
	if key_s == "art_cost_pct" and absf(v) > 95.0:
		var rem: float = v
		while absf(rem) > 95.0:
			var chunk: float = 95.0 if rem > 0.0 else -95.0
			out.append({"key": key_s, "value": chunk})
			rem -= chunk
		if absf(rem) > 1e-12: out.append({"key": key_s, "value": rem})
	else:
		out.append({"key": key_s, "value": v})


## Appends non-zero non-item combat modifier lines in exact [param combat_keys] order directly into [param out]
## (bit-exact IEEE-754 match to looping [method total_except_kind] with [constant KIND_ITEM] and chunking `art_cost_pct`).
func append_non_item_combat_lines(combat_keys: Array[String], out: Array) -> void:
	if _combat_mode:
		var sums: Dictionary = _num_sums_no_item if _split_item_sums else _num_sums
		if sums.is_empty(): return
		var ucache: Dictionary = _units_cache
		var gd_ref: GameData = _gd
		for key_s: String in combat_keys:
			var nv: Variant = sums.get(key_s)
			if nv == null or int(nv) == 0: continue
			var u_v: Variant = ucache.get(key_s)
			var u: float = float(u_v) if u_v != null else ((1.0 / gd_ref.stat_precision(key_s)) if gd_ref != null else 100.0)
			_append_combat_kv(out, key_s, float(int(nv)) / u)
		return
	for key_s: String in combat_keys:
		var v: float = total_except_kind(key_s, KIND_ITEM)
		if v != 0.0: _append_combat_kv(out, key_s, v)


func _apply_effect_sheet_from(fx_lib: Dictionary, fx_names: Array, src_fmt: String, kind: String, mode: int) -> void:
	if mode != _MODE_FULL and _meta.has("sheet_from_fx"):
		var sf_map: Dictionary = _meta["sheet_from_fx"] as Dictionary
		if sf_map.is_empty():
			return
		for ename in fx_names:
			var es: String = ename if ename is String else str(ename)
			var tuples_v: Variant = sf_map.get(es.split(" (")[0] if es.contains(" (") else es, null)
			if tuples_v == null:
				continue
			for t_raw in tuples_v as Array:
				var t: Array = t_raw as Array
				add_mod_num(t[1] as String, total(t[0] as String) * float(t[2]))
		return
	for ename in fx_names:
		var es: String = ename if ename is String else str(ename)
		var e: Dictionary = fx_lib.get(es.split(" (")[0] if es.contains(" (") else es, {})
		if e.is_empty() or e.get("not_run"):
			continue
		for f in e.get("sheet_from", []):
			var val: float = total(f.from if f.from is String else str(f.from)) * float(f.factor)
			var fk: String = f.key if f.key is String else str(f.key)
			if mode == _MODE_FULL:
				add_mod(src_fmt % es, fk, val, kind)
			else:
				add_mod_num(fk, val)


static func _run_phases(
	sheet: StatSheet, c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree, edge_override: Variant, mode: int
) -> void:
	sheet._gd = gd
	sheet._building = true
	sheet._numeric = (mode != _MODE_FULL)
	sheet._combat_mode = (mode == _MODE_COMBAT_PRE_ITEM)
	var meta: Dictionary = _gd_meta_for(gd)
	sheet._meta = meta
	if gd != null:
		sheet._units_cache = meta.units as Dictionary
		sheet._curve_ceil_keys = meta.curve_ceil_keys as Dictionary
		sheet._meta_cc_loaded = true
		sheet._t_min = float(meta.t_min)
		sheet._t_max = float(meta.t_max)
		sheet._has_t_bounds = true
	# Phase 1: Roots (LinhCan), Đạo Đồ, Side-Trees, Cluster Mastery, The Way
	if mode == _MODE_FULL:
		var pair_pct: float = float(meta.pair_pct)
		for pair in c.linh_can.generating_pairs(gd):
			sheet.add_mod(
				"Tương sinh: %s → %s" % [gd.element_name(pair.from), gd.element_name(pair.to)],
				"cultivation_speed_pct",
				pair_pct
			)
	else:
		var els: Dictionary = c.linh_can.elements
		if els.size() >= 2:
			var cycle: PackedStringArray = meta.cycle
			var clen: int = cycle.size()
			var pair_count: int = 0
			for ci in clen:
				if els.has(cycle[ci]) and els.has(cycle[(ci + 1) % clen]):
					pair_count += 1
			if pair_count > 0:
				var u_cs: float = sheet._units("cultivation_speed_pct")
				var q_pair: int = int(floorf(float(meta.pair_pct) * u_cs + 1e-6))
				var pq: int = pair_count * q_pair
				sheet._num_sums["cultivation_speed_pct"] = int(sheet._num_sums.get("cultivation_speed_pct", 0)) + pq
				sheet._track_numeric_sign("cultivation_speed_pct", pq)
	if not c.linh_can.variants.is_empty():
		for def in gd.variant_defs():
			if c.linh_can.variants.has(def.id):
				for line in c.linh_can.variant_lines(gd, str(def.id)):
					if mode == _MODE_FULL:
						sheet.add_mod("Biến dị: %s" % def.name, str(line.stat), float(line.value))
					else:
						sheet.add_mod_num(str(line.stat), float(line.value))
	var fx_lib: Dictionary = meta.combat_effects as Dictionary
	var held_fx: Array = []
	if tree != null and not c.tree_nodes.is_empty():
		if mode == _MODE_FULL:
			tree.add_mods_to_sheet(c, gd, sheet)
		elif mode == _MODE_NUMERIC:
			tree.add_mods_numeric(c, gd, sheet)
		else:
			sheet._add_tree_mods_combat(c, gd, tree)
		held_fx = tree.held_effects(c)
		sheet._held_effects = held_fx
		if not held_fx.is_empty():
			sheet._apply_effect_static_lines(fx_lib, held_fx, "Đạo Đồ: %s", KIND_TREE, mode)
	if not c.side_tree_ranks.is_empty():
		SideTree.add_mods_to_sheet(c, gd, db, sheet, SideTree.KIND_TECHNIQUE)
	var mastery_fx: Array = []
	if not c.dao_do_masteries.is_empty() and tree != null:
		if mode == _MODE_FULL:
			DaoDoMastery.add_mods_to_sheet(c, gd, tree, sheet)
		elif mode == _MODE_NUMERIC:
			DaoDoMastery.add_mods_numeric(c, gd, tree, sheet)
		else:
			DaoDoMastery.add_mods_combat(c, gd, tree, sheet)
		mastery_fx = sheet._merge_held_effects(DaoDoMastery.held_effects(c, gd))
		if not mastery_fx.is_empty():
			sheet._apply_effect_static_lines(fx_lib, mastery_fx, "Đạo Đồ Mastery: %s", KIND_TREE, mode)
	var way_fx: Array = []
	if not c.way_nodes_open.is_empty():
		if mode == _MODE_FULL:
			DaoWay.add_mods_to_sheet(c, gd, sheet)
		elif mode == _MODE_NUMERIC:
			DaoWay.add_mods_numeric(c, gd, sheet)
		else:
			DaoWay.add_mods_combat(c, gd, sheet)
		way_fx = sheet._merge_held_effects(DaoWay.held_effects(c, gd))
		if not way_fx.is_empty():
			sheet._apply_effect_static_lines(fx_lib, way_fx, "The Way: %s", KIND_WAY, mode)
	# Phase 2: Progression Edges (Perks & Protagonist edge)
	if not c.perks.is_empty():
		ProgressionEdges.add_perk_mods(c, gd, sheet)
	var edge_on: bool = c.has_edge if edge_override == null else bool(edge_override)
	if edge_on:
		ProgressionEdges.add_protagonist_mods(c, gd, sheet)
	# Phase 3: Abode / Formations
	if not c.formations.is_empty():
		Formations.add_mods(c, gd, sheet, db)
	# Phase 4: Traits & Tribulation
	if not c.npc_traits.is_empty() and bool(meta.has_traits):
		if mode == _MODE_FULL:
			sheet._add_trait_mods(c)
		else:
			NpcTraits.add_mods_numeric(gd, c.npc_traits, sheet, c.linh_can)
	if not c.tribulation_buffs.is_empty():
		sheet._add_tribulation_mods(c)
	# Phase 5: Techniques (CongPhap)
	if not c.techniques.is_empty() and (c.main_tech != "" or not c.aux_tech.is_empty()):
		var eff_cc: float = sheet.effective("can_cot", c)
		var eff_nt: float = sheet.effective("ngo_tinh", c)
		if mode == _MODE_FULL:
			for line in CongPhap.bonus_lines(c, gd, eff_cc, eff_nt):
				sheet.add_mod(line.source, line.stat, line.value)
		else:
			CongPhap.add_bonus_mods_numeric(c, gd, eff_cc, eff_nt, sheet)
	# Phase 6: Capabilities, Ties, Quests, Interactions, Sect Halls
	if not c.capabilities.is_empty():
		sheet._add_capability_mods(c)
	if not c.tie_rows.is_empty():
		if mode == _MODE_FULL:
			sheet._add_tie_mods(c)
		else:
			for row in c.tie_rows:
				sheet.add_mod_num(str(row.stat), float(row.value))
	if not c.quest_boons.is_empty():
		sheet._add_quest_boon_mods(c)
	if not c.interaction_buffs.is_empty():
		sheet._add_interaction_buff_mods(c)
	if db != null and c.sect_id != "":
		if mode == _MODE_FULL:
			sheet._add_hall_mods(c, db)
		else:
			sheet._add_hall_mods_numeric(c, db, meta.hall_lut as Dictionary)
	# Combat pre-item mode stops before Phase 7 (worn artifacts), taking Mount & Sealing Exhaustion into no_item sums.
	if mode == _MODE_COMBAT_PRE_ITEM:
		if db != null and not c.beasts.is_empty():
			sheet._add_mount_mod(c, db)
		if c.sealing_exhaustion_seasons > 0:
			sheet._add_sealing_exhaustion_mod(c)
		sheet._num_sums_no_item = sheet._num_sums
		sheet._no_item_shared = true
		sheet._split_item_sums = true
		return
	# Phase 7: Controlled Worn Artifacts & Sets
	if db != null and not c.equipped.is_empty():
		if mode == _MODE_NUMERIC:
			sheet._apply_items_numeric(c, gd, db, true)
		else:
			var labels: Dictionary = meta.labels as Dictionary
			var ctrl: Dictionary = CombatPower.controlled(c, gd, db, sheet)
			sheet._set_cached_control(c, ctrl)
			var used: Array = ctrl.used
			if not used.is_empty():
				sheet._add_set_lines(gd, db, used, labels)
				for item_id in used:
					var art: Dictionary = db.get_record("items", item_id)
					for line in ItemStats.lines(art):
						if (
							not _ARTIFACT_LOCAL_SET.has(line.stat)
							and labels.has(line.stat)
							and not labels[line.stat].get("fight_only", false)
						):
							sheet.add_mod("Pháp bảo: %s" % art.get("name", "?"), line.stat, line.value, KIND_ITEM)
				if not c.side_tree_ranks.is_empty():
					SideTree.add_mods_to_sheet(c, gd, db, sheet, SideTree.KIND_ITEM)
	# Phase 8: Mount, Sealing Exhaustion, and post-item sheet_from Effects
	if db != null and not c.beasts.is_empty():
		sheet._add_mount_mod(c, db)
	if c.sealing_exhaustion_seasons > 0:
		sheet._add_sealing_exhaustion_mod(c)
	if not held_fx.is_empty():
		sheet._apply_effect_sheet_from(fx_lib, held_fx, "Đạo Đồ: %s", KIND_TREE, mode)
	if not way_fx.is_empty():
		sheet._apply_effect_sheet_from(fx_lib, way_fx, "The Way: %s", KIND_WAY, mode)
	if not mastery_fx.is_empty():
		sheet._apply_effect_sheet_from(fx_lib, mastery_fx, "Đạo Đồ Mastery: %s", KIND_TREE, mode)
	sheet._building = false


## Fast numeric-only StatSheet for CombatPower / BuildGenerator.power_of (exact integer-grid totals,
static func build_numeric(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree = null) -> StatSheet:
	var sheet := StatSheet.new()
	_run_phases(sheet, c, gd, db, tree, null, _MODE_NUMERIC)
	return sheet


## Fast combat-oriented StatSheet for [FighterCompiler] & [Diagrams.panel_payload]:
static func build_combat(
	c: Character, gd: GameData, db: WorldDB = null, tree: DaoDoTree = null, edge_override: Variant = null
) -> StatSheet:
	var sheet := StatSheet.new()
	_run_phases(sheet, c, gd, db, tree, edge_override, _MODE_COMBAT_PRE_ITEM)
	sheet._apply_items_and_post_combat(c, gd, db)
	sheet._building = false
	return sheet


## Pre-item combat StatSheet snapshot (all Đạo Đồ, Công Pháp, traits, perks, capabilities, halls, ties,
static func build_combat_pre_item(
	c: Character, gd: GameData, db: WorldDB = null, tree: DaoDoTree = null, edge_override: Variant = null
) -> StatSheet:
	var sheet := StatSheet.new()
	_run_phases(sheet, c, gd, db, tree, edge_override, _MODE_COMBAT_PRE_ITEM)
	sheet.scoped_lines()  # materialize once so all clones share the immutable sorted array
	sheet._scoped.make_read_only()
	sheet._building = false
	return sheet


## Clones a pre-item combat StatSheet and applies [param c]'s equipped items and post-item `sheet_from`
func clone_and_apply_items(c: Character, gd: GameData, db: WorldDB) -> StatSheet:
	var copy := StatSheet.new()
	copy._gd = _gd
	copy._meta = _meta
	copy._units_cache = _units_cache
	copy._t_min = _t_min
	copy._t_max = _t_max
	copy._has_t_bounds = _has_t_bounds
	copy._numeric = true
	copy._combat_mode = true
	copy._split_item_sums = true
	copy._building = true
	copy._num_sums = _num_sums.duplicate()
	copy._num_sums_no_item = copy._num_sums if _no_item_shared else _num_sums_no_item.duplicate()
	copy._no_item_shared = _no_item_shared
	copy._curve_ceil_keys = _curve_ceil_keys
	copy._meta_cc_loaded = _meta_cc_loaded
	if not _num_pos.is_empty():
		copy._num_pos = _num_pos.duplicate()
	if not _num_neg.is_empty():
		copy._num_neg = _num_neg.duplicate()
	copy._held_effects = _held_effects
	copy._scoped = _scoped
	copy._scoped_sums = _scoped_sums
	copy._scoped_meta = _scoped_meta
	copy._scoped_built = _scoped_built
	copy._scoped_shared = true
	copy._has_scoped_convert = _has_scoped_convert
	copy._apply_items_and_post_combat(c, gd, db)
	copy._building = false
	return copy


func _apply_items_numeric(c: Character, gd: GameData, db: WorldDB, track_item_sums: bool) -> void:
	var non_fight: Dictionary = _meta.non_fight_labels as Dictionary
	var ctrl_pair: Array = CombatPower.controlled_with_arts(c, gd, db, self)
	var ctrl: Dictionary = ctrl_pair[0] as Dictionary
	var used_arts: Array = ctrl_pair[1] as Array
	_set_cached_control(c, ctrl, used_arts)
	if used_arts.is_empty():
		return
	var need_ni_dup: bool = not track_item_sums and _no_item_shared
	var worn: Dictionary = {}
	var sums: Dictionary = _num_sums
	var isums: Dictionary = _item_num_sums
	var ucache: Dictionary = _units_cache
	var check_cc: bool = not _curve_ceil_keys.is_empty() or not _meta_cc_loaded
	for raw_art in used_arts:
		var art: Dictionary = raw_art as Dictionary
		var named_v: Variant = art.get("named")
		if named_v is String and (named_v as String) != "":
			worn[named_v as String] = true
		for field_pair in [["affixes", "stat"], ["modifiers", "key"]]:
			var list_v: Variant = art.get(field_pair[0])
			if not (list_v is Array) or (list_v as Array).is_empty(): continue
			var key_field: String = field_pair[1]
			for item_row in list_v as Array:
				var rd: Dictionary = item_row as Dictionary
				var sc: Variant = rd.get("scope")
				if sc != null and not (sc is Array and (sc as Array).is_empty()): continue
				var raw_st: Variant = rd[key_field]
				var lst: String = raw_st if raw_st is String else str(raw_st)
				if _ARTIFACT_LOCAL_SET.has(lst) or not non_fight.has(lst): continue
				if need_ni_dup:
					_num_sums_no_item = sums.duplicate(); _no_item_shared = false; need_ni_dup = false
				var u_v: Variant = ucache.get(lst)
				var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(lst))
				var q: int = int(floorf(float(rd.value) * u + 1e-6))
				sums[lst] = int(sums.get(lst, 0)) + q
				if track_item_sums: isums[lst] = int(isums.get(lst, 0)) + q
				if check_cc and q != 0: _track_numeric_sign(lst, q)
	if not worn.is_empty():
		_add_set_lines_numeric(gd, worn, non_fight, track_item_sums)
	if not c.side_tree_ranks.is_empty():
		SideTree.add_mods_to_sheet(c, gd, db, self, SideTree.KIND_ITEM)


func _apply_items_and_post_combat(c: Character, gd: GameData, db: WorldDB) -> void:
	if db != null and not c.equipped.is_empty():
		_apply_items_numeric(c, gd, db, false)
	if not _held_effects.is_empty():
		_apply_effect_sheet_from(_meta.combat_effects as Dictionary, _held_effects, "", "", _MODE_COMBAT_PRE_ITEM)


func _add_tree_mods_combat(c: Character, gd: GameData, tree: DaoDoTree) -> void:
	if c.tree_nodes.is_empty():
		return
	var scales: Dictionary = {}
	var lc: LinhCan = c.linh_can
	var fx: Dictionary = _meta.el_effects as Dictionary
	var parents: Dictionary = _meta.variant_parents as Dictionary
	var gate_checked: bool = false
	var gate: bool = false
	var nodes_map: Dictionary = tree.nodes
	var sums: Dictionary = _num_sums
	var ucache: Dictionary = _units_cache
	var s_sums: Dictionary = _scoped_sums
	var s_meta: Dictionary = _scoped_meta
	for a in c.tree_nodes:
		var nd_v: Variant = nodes_map.get(int(a))
		if nd_v == null:
			continue
		var nd: Dictionary = nd_v as Dictionary
		if not nd.has("mods"):
			continue
		var mods_arr: Array = nd.mods
		if mods_arr.is_empty():
			continue
		var ak: String = str(nd.get("area", "exact"))
		var scale: float
		if scales.has(ak):
			scale = float(scales[ak])
		else:
			if int(nd.get("area_kind", DaoDoTree.AREA_EXACT)) == DaoDoTree.AREA_CHAOS and not gate_checked:
				gate = tree.gate_open(lc, gd)
				gate_checked = true
			scale = tree.node_scale_for(nd, lc, gd, fx, parents, gate)
			scales[ak] = scale
		for m in mods_arr:
			var st: String = m.stat if m.stat is String else str(m.stat)
			var u_v: Variant = ucache.get(st)
			var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
			var q: int = int(floorf(float(m.value) * scale * u + 1e-6))
			var sc: Variant = m.get("scope", null)
			if sc == null or (sc is Array and (sc as Array).is_empty()):
				sums[st] = int(sums.get(st, 0)) + q
				_track_numeric_sign(st, q)
			elif q != 0:
				var sc_arr: Array = sc as Array
				if st == "convert_pct":
					_has_scoped_convert = true
				var sk: String = scope_key(st, sc_arr)
				if s_sums.has(sk):
					s_sums[sk] = int(s_sums[sk]) + q
				else:
					s_sums[sk] = q
					s_meta[sk] = [st, sc_arr]
				_scoped_built = false


func _add_scoped_combat(stat: String, value: float, scope: Array) -> void:
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	if q == 0:
		return
	if stat == "convert_pct":
		_has_scoped_convert = true
	if _scoped_shared:
		_scoped_sums = _scoped_sums.duplicate()
		_scoped_meta = _scoped_meta.duplicate()
		_scoped_shared = false
	var sk: String = scope_key(stat, scope)
	if _scoped_sums.has(sk):
		_scoped_sums[sk] = int(_scoped_sums[sk]) + q
	else:
		_scoped_sums[sk] = q
		_scoped_meta[sk] = [stat, scope.duplicate()]
	_scoped_built = false


func _track_numeric_sign(stat: String, q: int) -> void:
	if q == 0:
		return
	if not _curve_ceil_keys.has(stat):
		if _meta_cc_loaded or _gd == null or (_curve(stat) <= 0.0 and _ceiling(stat) < 0.0):
			return
	if q > 0:
		_num_pos[stat] = int(_num_pos.get(stat, 0)) + q
	else:
		_num_neg[stat] = int(_num_neg.get(stat, 0)) + q


func _add_item_mod_num(stat: String, value: float) -> void:
	if _no_item_shared:
		_num_sums_no_item = _num_sums.duplicate()
		_no_item_shared = false
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	_num_sums[stat] = int(_num_sums.get(stat, 0)) + q
	_track_numeric_sign(stat, q)


func _add_item_mod_num_numeric(stat: String, value: float) -> void:
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	_num_sums[stat] = int(_num_sums.get(stat, 0)) + q
	_item_num_sums[stat] = int(_item_num_sums.get(stat, 0)) + q
	_track_numeric_sign(stat, q)
	if not _building and _CONTROL_STATS.has(stat):
		_cached_control = null


func _add_set_lines_numeric(gd: GameData, worn: Dictionary, non_fight: Dictionary, track_item_sums: bool = true) -> void:
	if _meta.has("set_pieces"):
		var sp: Dictionary = _meta["set_pieces"] as Dictionary
		if sp.is_empty():
			return
		var any_in_set: bool = false
		for wk in worn:
			if sp.has(wk):
				any_in_set = true
				break
		if not any_in_set:
			return
	var data: Dictionary = _meta.items_sets as Dictionary if not _meta.is_empty() else gd.file("items_sets")
	var sets_v: Variant = data.get("sets")
	if not (sets_v is Array) or (sets_v as Array).is_empty():
		return
	var need: int = int(Dictionary(data.get("constants", {})).get("set_bonus_min_pieces", 2))
	for s in sets_v as Array:
		var sd: Dictionary = s as Dictionary
		var n: int = 0
		for pc in sd.pieces:
			if worn.has(str(pc)):
				n += 1
		if n < need:
			continue
		for b in sd.get("bonuses", []):
			var bd: Dictionary = b as Dictionary
			if n < int(bd.get("pieces", need)):
				continue
			for line in bd.get("modifiers", []):
				var ld: Dictionary = line as Dictionary
				var sc: Variant = ld.get("scope", null)
				if sc != null and sc is Array and not (sc as Array).is_empty():
					continue
				var stat: String = ld.key if ld.key is String else str(ld.key)
				if non_fight.has(stat):
					if track_item_sums:
						_add_item_mod_num_numeric(stat, float(ld.value))
					else:
						_add_item_mod_num(stat, float(ld.value))


## Fast integer-grid accumulator for numeric-only sheets (identical quantization to add_mod + _sum).
func add_mod_num(stat: String, value: float) -> void:
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	_num_sums[stat] = int(_num_sums.get(stat, 0)) + q
	if _split_item_sums and not _no_item_shared:
		_num_sums_no_item[stat] = int(_num_sums_no_item.get(stat, 0)) + q
	_track_numeric_sign(stat, q)
	if not _building and _CONTROL_STATS.has(stat):
		_cached_control = null


## Collects all modifiers for [param c]. [param db] resolves item ids; [param tree] may be null.
static func build(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree, edge_override: Variant = null) -> StatSheet:
	var sheet := StatSheet.new()
	_run_phases(sheet, c, gd, db, tree, edge_override, _MODE_FULL)
	return sheet


## Item Database rule 22 (2026-11-26): each set's modifiers while set_bonus_min_pieces distinct pieces of it are
func _add_set_lines(gd: GameData, db: WorldDB, used: Array, labels: Dictionary) -> void:
	var worn := {}
	for item_id in used:
		var named: String = str(db.get_record("items", item_id).get("named", ""))
		if named != "":
			worn[named] = true
	if worn.is_empty():
		return
	var data: Dictionary = _meta.items_sets as Dictionary if not _meta.is_empty() else gd.file("items_sets")
	if data.get("sets", []).is_empty():
		return
	var need: int = int(data.get("constants", {}).get("set_bonus_min_pieces", 2))
	for s in data.sets:
		var n: int = 0
		for pc in s.pieces:
			if worn.has(str(pc)):
				n += 1
		if n < need:
			continue
		var src: String = "Bộ: %s (%d/%d)" % [str(s.get("name", s.id)), n, s.pieces.size()]
		for b in s.get("bonuses", []):
			if n < int(b.get("pieces", need)):
				continue
			for line in b.get("modifiers", []):
				var stat: String = str(line.key)
				if labels.has(stat) and not labels[stat].get("fight_only", false):
					add_mod(src, stat, float(line.value), KIND_ITEM, Array(line.get("scope", [])))


## NPC Traits rule 5: each held trait's stat rows (a personality trait's or calling's boon and cost; a fate-given or
func _add_hall_mods_numeric(c: Character, db: WorldDB, hall_lut: Dictionary) -> void:
	if c.sect_id == "":
		return
	var s: Dictionary = db.get_record("sects", c.sect_id)
	if s.is_empty():
		return
	var halls_v: Variant = s.get("halls")
	if not (halls_v is Dictionary) or (halls_v as Dictionary).is_empty():
		return
	var halls: Dictionary = halls_v as Dictionary
	var at_seat: bool = c.location_id == str(s.get("hq_place_id", ""))
	for k in halls:
		var entry_v: Variant = hall_lut.get(k if k is String else str(k))
		if entry_v == null:
			continue
		var entry: Array = entry_v as Array
		var lv: float = float(halls[k])
		var m_stats: PackedStringArray = entry[0]
		add_numeric_slice(m_stats, entry[1] as PackedFloat64Array, 0, m_stats.size(), lv)
		if at_seat:
			var s_stats: PackedStringArray = entry[2]
			add_numeric_slice(s_stats, entry[3] as PackedFloat64Array, 0, s_stats.size(), lv)


func _add_hall_mods(c: Character, db: WorldDB) -> void:
	if _numeric:
		_add_hall_mods_numeric(c, db, _gd_meta_for(_gd).hall_lut as Dictionary)
		return
	if c.sect_id == "":
		return
	var s: Dictionary = db.get_record("sects", c.sect_id)
	if s.is_empty():
		return
	var halls: Dictionary = s.get("halls", {})
	if halls.is_empty():
		return
	var at_seat: bool = c.location_id == str(s.get("hq_place_id", ""))
	var kinds: Dictionary = _meta.pb_kinds as Dictionary if not _meta.is_empty() else _gd.file(ProvinceBuildings.FILE).get("kinds", {})
	for k in halls:
		var ks: String = str(k)
		var kd: Dictionary = kinds.get(ks, {})
		var lv: float = float(halls[k])
		var src: String = "Sect hall: %s" % str(kd.get("name_vi", kd.get("name", ks)))
		var ms_v: Variant = kd.get("member_stats")
		if ms_v is Dictionary:
			var ms: Dictionary = ms_v as Dictionary
			for stat in ms:
				add_mod(src, str(stat), float(ms[stat]) * lv)
		if at_seat:
			var ss_v: Variant = kd.get("seat_stats")
			if ss_v is Dictionary:
				var ss: Dictionary = ss_v as Dictionary
				for stat in ss:
					add_mod(src, str(stat), float(ss[stat]) * lv)


func _add_tie_mods(c: Character) -> void:
	var label := {"master": "sư phụ", "dao_lu": "đạo lữ"}
	for row in c.tie_rows:
		add_mod(
			"Quan hệ: %s" % label.get(str(row.get("source", "")), str(row.get("source", ""))),
			str(row.stat),
			float(row.value),
			KIND_TIE
		)


## Template Quests (#31): applies lasting stat boons stored in [member Character.quest_boons]
func _add_quest_boon_mods(c: Character) -> void:
	for raw in c.quest_boons:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var title: String = str(row.get("title", row.get("quest_id", "Ủy thác")))
		var src: String = title if title.begins_with("Ủy thác:") else ("Ủy thác: %s" % title)
		for m in Array(row.get("mods", [])):
			if m is Dictionary:
				var st: String = str((m as Dictionary).get("stat", ""))
				var val: float = float((m as Dictionary).get("value", 0.0))
				if st != "" and val != 0.0:
					add_mod(src, st, val, KIND_QUEST_BOON)


## NPC Interaction & Dialogue (#30): applies active temporary seasonal buffs stored in [member Character.interaction_buffs].
func _add_interaction_buff_mods(c: Character) -> void:
	for raw in c.interaction_buffs:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var st: String = str(row.get("stat", ""))
		var val: float = float(row.get("value", 0.0))
		if st != "" and val != 0.0:
			add_mod(str(row.get("source", "Giao tế")), st, val, KIND_INTERACTION)


## Heavenly Tribulation (#22): applies lasting buffs (e.g. tribulation_tempered, 60 W) stored in
func _add_tribulation_mods(c: Character) -> void:
	for raw in c.tribulation_buffs:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var src: String = str(row.get("source", "tribulation_tempered"))
		for m in Array(row.get("mods", [])):
			if m is Dictionary:
				var st: String = str((m as Dictionary).get("stat", ""))
				var val: float = float((m as Dictionary).get("value", 0.0))
				if st != "" and val != 0.0:
					add_mod(src, st, val, KIND_TRIBULATION)


func _add_trait_mods(c: Character) -> void:
	if c.npc_traits.is_empty() or not _gd.registry.has_file(NpcTraits.FILE):
		return
	for row in NpcTraits.stat_rows(_gd, {"npc_traits": c.npc_traits}, c.linh_can):
		add_mod(str(row.source), str(row.stat), float(row.value), "", Array(row.get("scope", [])))


## Phase 8 post-item `sheet_from` lines of held Đạo Đồ Effects (ADR-0004 decision 3).
func _add_tree_effect_from_list(held_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	_apply_effect_sheet_from(lib, held_fx, "Đạo Đồ: %s", KIND_TREE, _MODE_FULL)


## Capabilities hosted by this sheet: #2, #4, #13, #17, and #25 (rules 17-18; talismans.md Rule 7; spirit-beasts.md Rule 11).
func _add_capability_mods(c: Character) -> void:
	if c.has_capability(2):
		add_mod("Thần Thức Phân Hóa", "than_thuc_pct", float(_gd.capability(2).params.than_thuc_pct))
	if c.has_capability(4):
		var cap4_vit: int = 300
		var cap4_atk: float = -20.0
		var bcs: Variant = _meta.bcs if not _meta.is_empty() else ((_gd.attributes().get("derived", {}) as Dictionary).get("blood_commands_spirit", null) if (_gd != null and _gd.registry != null and _gd.registry.has_file("character_attributes")) else null)
		if bcs is Dictionary:
			cap4_vit = int((bcs as Dictionary).get("vitality_threshold", 300))
			cap4_atk = float((bcs as Dictionary).get("attack_pct", -20.0))
		if int(roundf(c.vitality * 1000.0)) < cap4_vit:
			add_mod("Huyết Ngự Linh", "attack_pct", cap4_atk)
	if c.has_capability(13):
		var cap13: Dictionary = _gd.capability(13)
		var keep_pts: float = float(cap13.get("params", {}).get("talisman_keep_pct", 30.0))
		add_mod(str(cap13.get("name", "Phù Lục Bất Tận")), "talisman_keep_pct", keep_pts)
	if c.has_capability(17):
		var cap17: Dictionary = _gd.capability(17)
		var slot_delta: float = float(cap17.get("params", {}).get("bonus_slots", -1.0))
		add_mod(str(cap17.get("name", "Thú Hồn Hợp Thể")), "bonus_slots", slot_delta)
	if c.has_capability(25):
		var hd: Dictionary = _meta.hd as Dictionary if not _meta.is_empty() else _gd.attributes().derived.heart_demon_strength
		add_mod("Tâm Ma Hóa Lực", "qi_deviation_pct", float(hd.deviation_pct))
		if c.tam_ma > float(hd.threshold):
			add_mod("Tâm Ma Hóa Lực", "attack_pct", c.tam_ma / float(hd.divisor))


## Spirit Beasts Rule 6 (AC-SB-06): non-stacking travel_speed_pct from the single highest living
func _add_mount_mod(c: Character, db: WorldDB) -> void:
	if _gd == null or not (bool(_meta.has_creatures) if not _meta.is_empty() else (_gd.registry != null and _gd.registry.has_file("creatures_linh_thu"))):
		return
	var best: Dictionary = BeastKeeper.best_mount(c, _gd, db)
	if not best.is_empty() and float(best.bonus_pct) > 0.0:
		add_mod("Tọa kỵ: %s" % str(best.name), "travel_speed_pct", float(best.bonus_pct))


## Talismans Rule 5d (AC-TL-12a): active Sealing Exhaustion penalty on `cultivation_speed_pct`
func _add_sealing_exhaustion_mod(c: Character) -> void:
	if c == null or c.sealing_exhaustion_seasons <= 0:
		return
	var pen: float = float(_meta.phu_bao_pen) if not _meta.is_empty() else -30.0
	if _meta.is_empty() and _gd != null and _gd.registry != null and _gd.registry.has_file(Talismans.CONFIG_FILE):
		pen = float(_gd.file(Talismans.CONFIG_FILE).get("phu_bao", {}).get("exhaustion_cultivation_speed_pct", -30.0))
	if pen != 0.0:
		add_mod("Sealing Exhaustion (%d seasons)" % c.sealing_exhaustion_seasons, "cultivation_speed_pct", pen)


## Adds one modifier, quantized to its key's grid. [param kind] marks tree or perk sources. A non-empty
func add_mod(source: String, stat: String, value: float, kind: String = "", scope: Array = []) -> void:
	if _combat_mode:
		if not scope.is_empty():
			if kind != KIND_ITEM:
				_add_scoped_combat(stat, value, scope)
			return
		if kind == KIND_ITEM and _split_item_sums:
			_add_item_mod_num(stat, value)
			if not _building and _CONTROL_STATS.has(stat):
				_cached_control = null
		else:
			add_mod_num(stat, value)
		return
	if _numeric:
		if scope.is_empty():
			if kind == KIND_ITEM:
				_add_item_mod_num_numeric(stat, value)
			else:
				add_mod_num(stat, value)
		return
	if not _building and _CONTROL_STATS.has(stat):
		_cached_control = null
	if not scope.is_empty():
		if stat == "convert_pct":
			_has_scoped_convert = true
		_scoped.append(
			{"source": source, "stat": stat, "value": _quantize(stat, value), "kind": kind, "scope": scope.duplicate()}
		)
		return
	if not _mods.has(stat):
		_mods[stat] = []
	_mods[stat].append({"source": source, "value": _quantize(stat, value), "kind": kind})


## Total of a stat, after any cap or ceiling that applies to it.
func total(stat: String) -> float:
	if _numeric:
		if stat == "stealth" and has_held_effect(DaoDoTree.EFFECT_SUN_NEVER_SETS):
			return 0.0
		var nv: Variant = _num_sums.get(stat)
		if nv == null:
			return 0.0
		var u_v: Variant = _units_cache.get(stat)
		var u: float = float(u_v) if u_v != null else (_units(stat))
		if is_curved_or_capped(stat):
			var total_q: int = int(nv)
			var pos_q: int = int(_num_pos.get(stat, 0))
			var neg_q: int = int(_num_neg.get(stat, 0))
			var untracked: int = total_q - (pos_q + neg_q)
			if untracked > 0:
				pos_q += untracked
			elif untracked < 0:
				neg_q += untracked
			var pos_val: float = float(pos_q) / u
			var neg_val: float = float(neg_q) / u
			var k: float = _curve(stat)
			if k > 0.0:
				return (k * log(1.0 + pos_val / k) if pos_val > 0.0 else 0.0) + neg_val
			var ceiling: float = _ceiling(stat)
			if ceiling >= 0.0:
				return minf(pos_val, ceiling) + neg_val
		return float(int(nv)) / u
	if stat == "stealth" and has_held_effect(DaoDoTree.EFFECT_SUN_NEVER_SETS):
		return 0.0
	var list: Variant = _mods.get(stat)
	if list == null:
		return 0.0
	var arr: Array = list as Array
	if arr.is_empty():
		return 0.0
	if stat == "breakthrough_chance":
		return tree_breakthrough() + other_breakthrough() + perk_breakthrough()
	var k: float = _curve(stat)
	if k > 0.0:
		var pos: float = positive(stat)
		return (k * log(1.0 + pos / k) if pos > 0.0 else 0.0) + negative(stat)
	var ceiling: float = _ceiling(stat)
	if ceiling >= 0.0:
		return minf(positive(stat), ceiling) + negative(stat)
	var units: float = _units(stat)
	var t: int = 0
	for m in arr:
		t += int(roundf(float(m.value) * units))
	return float(t) / units


## max(0, 1 + total / 100): the single multiplier of a _pct key.
func mult(stat: String) -> float:
	return maxf(0.0, 1.0 + total(stat) / 100.0)


func _sum_mods(stat: String, pred: Callable) -> float:
	var list: Variant = _mods.get(stat)
	if list == null:
		return 0.0
	var units: float = _units(stat)
	var t: int = 0
	for m in list as Array:
		if pred.call(m):
			t += int(roundf(float(m.value) * units))
	return float(t) / units


## A stat's total without the modifiers of one kind (no ceiling applied).
func total_except_kind(stat: String, kind: String) -> float:
	if _combat_mode and kind == KIND_ITEM:
		var nv: Variant = _num_sums_no_item.get(stat) if _split_item_sums else _num_sums.get(stat)
		return 0.0 if nv == null else float(int(nv)) / _units(stat)
	if _numeric and kind == KIND_ITEM:
		var nv2: Variant = _num_sums.get(stat)
		return 0.0 if nv2 == null else float(int(nv2) - int(_item_num_sums.get(stat, 0))) / _units(stat)
	return _sum_mods(stat, func(m: Dictionary) -> bool: return str(m.kind) != kind)


## Sum of a stat's positive modifiers.
func positive(stat: String) -> float:
	return _sum_mods(stat, func(m: Dictionary) -> bool: return float(m.value) > 0.0)


## Sum of a stat's negative modifiers.
func negative(stat: String) -> float:
	return _sum_mods(stat, func(m: Dictionary) -> bool: return float(m.value) < 0.0)


## The tree's share of breakthrough_chance on its curve (percentage points): k * ln(1 + raw / k), Đạo Đồ Formulas F.
func tree_breakthrough() -> float:
	var raw: float = tree_breakthrough_raw()
	if _gd == null or raw <= 0.0:
		return raw
	var k: float = float(_meta.tree_bt_k) if not _meta.is_empty() else float(_gd.dao_do_config().tree_breakthrough_k)
	return k * log(1.0 + raw / k)


## The tree's summed breakthrough_chance before the curve (percentage points).
func tree_breakthrough_raw() -> float:
	return _sum_mods("breakthrough_chance", func(m: Dictionary) -> bool: return str(m.kind) == KIND_TREE)


## Every scoped line, in the order added: {source, stat, value, kind, scope}.
func scoped_lines() -> Array:
	if _combat_mode and not _scoped_built:
		if _scoped_sums.is_empty():
			_scoped_built = true
			return _scoped
		var keys: Array = _scoped_sums.keys()
		keys.sort()
		var out: Array = []
		for sk in keys:
			var q: int = int(_scoped_sums[sk])
			if q == 0:
				continue
			var meta: Array = _scoped_meta[sk]
			var st: String = meta[0]
			out.append({"source": "", "stat": st, "value": float(q) / _units(st), "kind": "", "scope": meta[1]})
		_scoped = out
		_scoped_built = true
	return _scoped


## Scoped lines of one stat.
func scoped(stat: String) -> Array:
	var out: Array = []
	for m in scoped_lines():
		if str(m.stat) == stat:
			out.append(m)
	return out


## Destiny perks' share of breakthrough_chance (percentage points).
func perk_breakthrough() -> float:
	return _sum_mods("breakthrough_chance", func(m: Dictionary) -> bool: return str(m.kind) == KIND_PERK)


## Everything else on breakthrough_chance (percentage points).
func other_breakthrough() -> float:
	return _sum_mods(
		"breakthrough_chance", func(m: Dictionary) -> bool: return str(m.kind) != KIND_TREE and str(m.kind) != KIND_PERK
	)


## Individual modifiers for a stat.
func sources(stat: String) -> Array:
	return _mods.get(stat, [])


## Itemized [Breakdown] of every modifier contributing to [param stat] on this sheet.
func explain(stat: String, label: String = "") -> Breakdown:
	var title: String = label if label != "" else (_gd.stat_name(stat) if _gd != null else stat)
	var b := Breakdown.new(title)
	b.base("Base", 0.0)
	for m in sources(stat):
		b.add(str(m.source), float(m.value))
	if stat == "stealth" and has_held_effect(DaoDoTree.EFFECT_SUN_NEVER_SETS):
		b.clamp_to(0.0, 0.0, "Đạo Đồ: Sun That Never Sets (Bất Lạc Nhật)", "ceil")
	return b


## True if any source grants a positive flag-style stat (e.g. "single_artifact").
func has_flag(stat: String) -> bool:
	return total(stat) > 0.0


## True iff this sheet recorded a held Đạo Đồ keystone/crown Effect whose base name matches
func has_held_effect(effect_name: String) -> bool:
	for ename in _held_effects:
		var s: String = ename if ename is String else str(ename)
		if s == effect_name or (s.contains(" (") and s.split(" (")[0] == effect_name):
			return true
	return false


## Every stat key that has at least one modifier.
func stat_keys() -> Array:
	var keys: Array = _num_sums.keys() if _numeric else _mods.keys()
	keys.sort()
	return keys


## Effective thiên phú: base value plus flat bonuses from the sheet, clamped.
func effective(thien_phu_id: String, c: Character) -> float:
	if _has_t_bounds:
		return clampf(float(c.base_stat(thien_phu_id)) + total(thien_phu_id), _t_min, _t_max)
	return clampf(float(c.base_stat(thien_phu_id)) + total(thien_phu_id), _talent_min(), _talent_max())


## Breakdown of an effective thiên phú.
func explain_thien_phu(thien_phu_id: String, c: Character, label: String) -> Breakdown:
	var b := Breakdown.new(label)
	b.base("Thiên phú (innate)", float(c.base_stat(thien_phu_id)))
	for m in sources(thien_phu_id):
		b.add(m.source, float(m.value))
	b.clamp_to(_talent_min(), _talent_max())
	return b


## The curve or ceiling line for a key, or "" when nothing is curved or clamped.
func clamp_note(stat: String) -> String:
	var k: float = _curve(stat)
	if k > 0.0 and positive(stat) > 0.0:
		return "%s %.1f, curved to %.1f (k %.0f)" % [stat, positive(stat), k * log(1.0 + positive(stat) / k), k]
	var ceiling: float = _ceiling(stat)
	if ceiling >= 0.0 and positive(stat) > ceiling:
		return "%s %.1f, ceiling %.1f" % [stat, positive(stat), ceiling]
	return ""


## The bonus-curve scale k of a key (bonus_curves), or 0 when the key is not curved.
func _curve(stat: String) -> float:
	if not _meta.is_empty():
		return float((_meta.bonus_curves as Dictionary).get(stat, 0.0))
	if _gd == null:
		return 0.0
	return float(_gd.attributes().get("bonus_curves", {}).get(stat, 0.0))


func _ceiling(stat: String) -> float:
	if not _meta.is_empty():
		return float((_meta.bonus_ceilings as Dictionary).get(stat, -1.0))
	if _gd == null:
		return -1.0
	return float(_gd.attributes().bonus_ceilings.get(stat, -1.0))


func _talent_min() -> float:
	return float(_gd.attributes().derived.effective_talent_min) if _gd != null else 1.0


func _talent_max() -> float:
	return float(_gd.attributes().derived.effective_talent_max) if _gd != null else 150.0


func _quantize(stat: String, value: float) -> float:
	var units: float = _units(stat)
	return floorf(value * units + 1e-6) / units


func _units(stat: String) -> float:
	if _gd == null:
		return 100.0
	var cached: Variant = _units_cache.get(stat)
	if cached != null:
		return float(cached)
	return 1.0 / _gd.stat_precision(stat)
