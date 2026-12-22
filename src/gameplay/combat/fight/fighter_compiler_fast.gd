extends RefCounted
## Thread-safe immutable config cache and zero-redundancy hot-path helpers for [FighterCompiler].
## All cached wrapper containers are frozen via [method Dictionary.make_read_only] /
## [method Array.make_read_only] before publication so background compile workers (`OPT-09`)
## can invoke [method FighterCompiler.compile] and [method FighterCompiler.build_swap_baseline]
## concurrently without data races.

const LIBRARY_FILE := "combat_library"
const FREE_SLOT_KINDS := ["artifact_active", "escape", "pill", "feint", "palm"]
const FREE_SLOT_KEYS := [
	"free_slots_artifact_active",
	"free_slots_escape",
	"free_slots_pill",
	"free_slots_feint",
	"free_slots_palm",
]
const _FREE_SLOT_KIND_SET := {
	"artifact_active": true,
	"escape": true,
	"pill": true,
	"feint": true,
	"palm": true,
}
const _MAX_CK_CACHE: int = 64
const _EMPTY_FS_STATE: Dictionary = {}
const _EMPTY_ROLES: Array = []

static var _ck_mutex: Mutex = Mutex.new()
static var _ck_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_ck: Dictionary = {}
static var _last_frozen: bool = false


## Strips an optional `" (...)"` bilingual display suffix without allocating when absent.
static func strip_paren_suffix(raw_ef: Variant) -> String:
	var s: String = raw_ef as String if raw_ef is String else str(raw_ef)
	return s.split(" (")[0] if s.contains(" (") else s


## Returns a thread-safe, read-only compilation config snapshot cached per [GameData] instance.
## Uses an O(1) locked fast path with zero [method GameData.file] calls once [param gd] is frozen.
static func combat_cache_for(gd: GameData) -> Dictionary:
	if gd == null:
		return _EMPTY_FS_STATE
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_ck_mutex.lock()
	if (
		gid == _last_gd_id
		and not _last_ck.is_empty()
		and _last_ck.get("ref") is WeakRef
		and is_same((_last_ck["ref"] as WeakRef).get_ref(), gd)
		and _last_frozen
		and is_frz
	):
		var fast_last: Dictionary = _last_ck
		_ck_mutex.unlock()
		return fast_last
	if is_frz:
		var frz_hit: Variant = _ck_cache.get(gid, null)
		if frz_hit is Dictionary:
			var fhd: Dictionary = frz_hit as Dictionary
			if (
				bool(fhd.get("frozen", false))
				and fhd.get("ref") is WeakRef
				and is_same((fhd["ref"] as WeakRef).get_ref(), gd)
			):
				_last_gd_id = gid
				_last_ck = fhd
				_last_frozen = true
				_ck_mutex.unlock()
				return fhd
	_ck_mutex.unlock()

	var reg: DataRegistry = gd.registry
	var hr: bool = reg != null
	var eng: Dictionary = gd.file("combat_engine") if (hr and reg.has_file("combat_engine")) else {}
	var eff_file: Dictionary = gd.file("combat_effects") if (hr and reg.has_file("combat_effects")) else {}
	var tcfg: Dictionary = gd.tree_config() if (hr and reg.has_file("dao_do_tree")) else {}
	var lib: Dictionary = gd.file(LIBRARY_FILE) if (hr and reg.has_file(LIBRARY_FILE)) else {}
	var has_tal: bool = hr and reg.has_file(Talismans.CONFIG_FILE)
	var tal_cfg: Dictionary = gd.file(Talismans.CONFIG_FILE) if has_tal else {}
	var combat_rules: Dictionary = gd.combat() if (hr and reg.has_file("combat_rules")) else {}
	var attr_file: Dictionary = gd.attributes() if (hr and reg.has_file("character_attributes")) else {}
	var realms_file: Dictionary = gd.file("cultivation_realms") if (hr and reg.has_file("cultivation_realms")) else {}
	var cap_file: Dictionary = gd.file("dao_do_capabilities") if (hr and reg.has_file("dao_do_capabilities")) else {}
	var art_file: Dictionary = gd.artifacts_file() if (hr and reg.has_file("items_artifacts")) else {}
	var has_creatures_b: bool = hr and reg.has_file("creatures_linh_thu")
	var beast_cfg: Dictionary = gd.file("creatures_linh_thu") if has_creatures_b else {}
	var has_creatures_i: bool = hr and reg.has_file("creatures_linh_trung")
	var insect_cfg: Dictionary = gd.file("creatures_linh_trung") if has_creatures_i else {}
	var has_dao_do_map: bool = hr and reg.has_file("dao_do_map")

	_ck_mutex.lock()
	var entry: Variant = _ck_cache.get(gid, null)
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		if (
			ed.get("ref") is WeakRef
			and is_same((ed["ref"] as WeakRef).get_ref(), gd)
			and (not is_frz or bool(ed.get("frozen", false)))
			and is_same(ed.get("reg", null), reg)
			and is_same(ed.get("eng", null), eng)
			and is_same(ed.get("eff", null), eff_file)
			and is_same(ed.get("tcfg", null), tcfg)
			and is_same(ed.get("lib", null), lib)
			and is_same(ed.get("tal", null), tal_cfg)
			and is_same(ed.get("combat_rules", null), combat_rules)
			and is_same(ed.get("attr_file", null), attr_file)
			and is_same(ed.get("realms_file", null), realms_file)
			and is_same(ed.get("cap_file", null), cap_file)
			and is_same(ed.get("art_file", null), art_file)
			and is_same(ed.get("beast_cfg", null), beast_cfg)
			and is_same(ed.get("insect_cfg", null), insect_cfg)
		):
			_last_gd_id = gid
			_last_ck = ed
			_last_frozen = is_frz and bool(ed.get("frozen", false))
			_ck_mutex.unlock()
			return ed
	_ck_mutex.unlock()

	var cm: Dictionary = eng.get("CHARACTER_MODS", {}) if eng.get("CHARACTER_MODS") is Dictionary else {}
	var keys: Array[String] = []
	var key_set: Dictionary = {}
	var passive_v: Variant = cm.get("passive", null)
	if passive_v is Dictionary:
		for k in passive_v as Dictionary:
			var ks: String = k as String if k is String else str(k)
			keys.append(ks)
			key_set[ks] = true
	var static_v: Variant = cm.get("static", null)
	if static_v is Array:
		for k in static_v as Array:
			var ks: String = k as String if k is String else str(k)
			keys.append(ks)
			key_set[ks] = true
	keys.make_read_only()
	key_set.make_read_only()

	var sword_base_set: Dictionary = {}
	var sb_v: Variant = tcfg.get("sword_bases", null)
	if sb_v is Array:
		for sb in sb_v as Array:
			sword_base_set[sb as String if sb is String else str(sb)] = true
	sword_base_set.make_read_only()

	var eff_lib: Dictionary = eff_file.get("effects", {}) if eff_file.get("effects") is Dictionary else {}
	var sheet_from_fx: Dictionary = {}
	var carried_ground_fx: Dictionary = {}
	var free_slot_fx: Dictionary = {}
	for ef_k in eff_lib:
		var ev: Variant = eff_lib[ef_k]
		if not (ev is Dictionary):
			continue
		var ed_f: Dictionary = ev as Dictionary
		if ed_f.get("not_run", false):
			continue
		var ek: String = ef_k as String if ef_k is String else str(ef_k)
		var sf_v: Variant = ed_f.get("sheet_from", null)
		if sf_v is Array and not (sf_v as Array).is_empty():
			sheet_from_fx[ek] = true
		if bool(ed_f.get("carried_ground", false)):
			carried_ground_fx[ek] = true
		var fs_v: Variant = ed_f.get("free_slots", null)
		if fs_v is Dictionary and not (fs_v as Dictionary).is_empty():
			free_slot_fx[ek] = true
	sheet_from_fx.make_read_only()
	carried_ground_fx.make_read_only()
	free_slot_fx.make_read_only()

	var lib_items: Dictionary = lib.get("items", {}) if lib.get("items") is Dictionary else {}
	var item_free_slot_fx: Dictionary = {}
	if not free_slot_fx.is_empty() and not lib_items.is_empty():
		for named_k in lib_items:
			var it_v: Variant = lib_items[named_k]
			if not (it_v is Dictionary):
				continue
			var ief_v: Variant = (it_v as Dictionary).get("effects", null)
			if not (ief_v is Array) or (ief_v as Array).is_empty():
				continue
			var matched: Array = []
			for ief in ief_v as Array:
				var ishort: String = strip_paren_suffix(ief)
				if free_slot_fx.has(ishort):
					matched.append(ishort)
			if not matched.is_empty():
				matched.make_read_only()
				item_free_slot_fx[named_k as String if named_k is String else str(named_k)] = matched
	item_free_slot_fx.make_read_only()

	var base_roles: Dictionary = {}
	var bases_v: Variant = art_file.get("bases", null)
	if bases_v is Array:
		for raw_b in bases_v as Array:
			if raw_b is Dictionary and (raw_b as Dictionary).has("id"):
				var bd: Dictionary = raw_b as Dictionary
				var rv: Variant = bd.get("roles", null)
				if rv is Array:
					base_roles[str(bd["id"])] = rv
	base_roles.make_read_only()

	var cap16_params: Dictionary = {}
	var cap17_params: Dictionary = {}
	var caps_v: Variant = cap_file.get("capabilities", null)
	if caps_v is Array:
		for raw_c in caps_v as Array:
			if not (raw_c is Dictionary):
				continue
			var cd: Dictionary = raw_c as Dictionary
			var cid_v: Variant = cd.get("id", null)
			if cid_v == null or not (typeof(cid_v) in [TYPE_INT, TYPE_FLOAT]):
				continue
			var cid: int = int(cid_v)
			if cid == 16 and cd.get("params") is Dictionary:
				cap16_params = cd["params"] as Dictionary
			elif cid == 17 and cd.get("params") is Dictionary:
				cap17_params = cd["params"] as Dictionary

	var lib_c: Dictionary = lib.get("constants", {}) if lib.get("constants") is Dictionary else {}
	var sbr_v: Variant = lib_c.get("slots_by_realm", null)
	var slots_by_realm := PackedInt32Array()
	if sbr_v is Array:
		var sbr_a: Array = sbr_v as Array
		slots_by_realm.resize(sbr_a.size())
		for si in sbr_a.size():
			slots_by_realm[si] = int(sbr_a[si])
	var eng_k: Dictionary = eng.get("K", {}) if eng.get("K") is Dictionary else {}
	var ladder_d: Dictionary = realms_file.get("ladder", {}) if realms_file.get("ladder") is Dictionary else {}
	var realms_arr: Array = realms_file.get("realms", []) if realms_file.get("realms") is Array else []
	var built := {
		"ref": weakref(gd),
		"frozen": is_frz,
		"reg": reg,
		"eng": eng,
		"eff": eff_file,
		"tcfg": tcfg,
		"lib": lib,
		"tal": tal_cfg,
		"combat_rules": combat_rules,
		"attr_file": attr_file,
		"realms_file": realms_file,
		"cap_file": cap_file,
		"art_file": art_file,
		"beast_cfg": beast_cfg,
		"insect_cfg": insect_cfg,
		"keys": keys,
		"set": key_set,
		"cm": cm,
		"scope_el": cm.get("scope_element", {}) if cm.get("scope_element") is Dictionary else {},
		"elem_type": eng.get("ELEM_TYPE", {}) if eng.get("ELEM_TYPE") is Dictionary else {},
		"eng_k": eng_k,
		"eff_lib": eff_lib,
		"sword_base_set": sword_base_set,
		"sheet_from_fx": sheet_from_fx,
		"carried_ground_fx": carried_ground_fx,
		"free_slot_fx": free_slot_fx,
		"item_free_slot_fx": item_free_slot_fx,
		"typical": lib.get("typical", []) if lib.get("typical") is Array else [],
		"lib_items": lib_items,
		"lib_arts": lib.get("arts", {}) if lib.get("arts") is Dictionary else {},
		"lib_bases": lib.get("bases", {}) if lib.get("bases") is Dictionary else {},
		"lib_tech_effects": lib.get("tech_effects", {}) if lib.get("tech_effects") is Dictionary else {},
		"slots_by_realm": slots_by_realm,
		"w_ref": float(lib_c.get("w_ref", 2.0944)),
		"typical_ws": lib_c.get("typical_ws", []) if lib_c.get("typical_ws") is Array else [],
		"prep_base_pts": tal_cfg.get("prep_base_pts", [12, 16, 20, 25, 30]) if tal_cfg.get("prep_base_pts") is Array else [12, 16, 20, 25, 30],
		"pools_cfg": combat_rules.get("fighter_pools", {}) if combat_rules.get("fighter_pools") is Dictionary else {},
		"gear_cfg": combat_rules.get("fighter_gear", {}) if combat_rules.get("fighter_gear") is Dictionary else {},
		"attr_derived": attr_file.get("derived", {}) if attr_file.get("derived") is Dictionary else {},
		"realms": realms_arr,
		"stage_power_step": float(ladder_d.get("stage_power_step", 0.0)),
		"u_table": eng.get("U", []) if eng.get("U") is Array else [],
		"basic_cd": float(eng_k.get("basic_cooldown", 1.0)),
		"base_roles": base_roles,
		"cap16_params": cap16_params,
		"cap17_params": cap17_params,
		"cap17_max_companions": int(cap17_params.get("max_combat_companions", 1)),
		"has_tal": has_tal,
		"has_creatures_b": has_creatures_b,
		"has_creatures_i": has_creatures_i,
		"has_dao_do_map": has_dao_do_map,
	}
	built.make_read_only()

	_ck_mutex.lock()
	var prev: Variant = _ck_cache.get(gid, null)
	if (
		not is_frz
		and prev is Dictionary
		and bool((prev as Dictionary).get("frozen", false))
		and (prev as Dictionary).get("ref") is WeakRef
		and is_same(((prev as Dictionary)["ref"] as WeakRef).get_ref(), gd)
	):
		var prev_d: Dictionary = prev as Dictionary
		_last_gd_id = gid
		_last_ck = prev_d
		_last_frozen = true
		_ck_mutex.unlock()
		return prev_d
	if _ck_cache.size() >= _MAX_CK_CACHE:
		var dead_ids: Array = []
		for cid in _ck_cache:
			var cv: Variant = _ck_cache[cid]
			if not (cv is Dictionary) or not ((cv as Dictionary).get("ref") is WeakRef) or ((cv as Dictionary)["ref"] as WeakRef).get_ref() == null:
				dead_ids.append(cid)
		for cid in dead_ids:
			_ck_cache.erase(cid)
		if _ck_cache.size() >= _MAX_CK_CACHE:
			_ck_cache.clear()
	_ck_cache[gid] = built
	_last_gd_id = gid
	_last_ck = built
	_last_frozen = is_frz
	_ck_mutex.unlock()
	return built


## Bit-exact equivalent of [method Ladder.stage_mult] reading the pre-cached power step in [param ck].
static func stage_mult_from_ck(ck: Dictionary, stage: int) -> float:
	return pow(1.0 + float(ck.get("stage_power_step", 0.0)), float(clampi(stage, 0, Ladder.GREAT_PERFECTION)))


## Returns true iff any effect name in [param held] declares a non-empty `sheet_from` block.
static func has_sheet_from_effect(held: Array, ck: Dictionary) -> bool:
	if held.is_empty():
		return false
	var sf_fx: Dictionary = ck.get("sheet_from_fx", _EMPTY_FS_STATE) as Dictionary
	if sf_fx.is_empty():
		return false
	for ename in held:
		if sf_fx.has(strip_paren_suffix(ename)):
			return true
	return false


## Returns a bitmask for carried-ground rules (bit 1 = carried_ground, bit 2 = The Sky Is Your Array).
static func carried_ground_flags(held: Array, tech_effects: Array, ck: Dictionary) -> int:
	if held.is_empty() and tech_effects.is_empty():
		return 0
	var cg_fx: Dictionary = ck.get("carried_ground_fx", _EMPTY_FS_STATE) as Dictionary
	var flags: int = 0
	for ename in held:
		var eshort: String = strip_paren_suffix(ename)
		if eshort == "The Sky Is Your Array":
			flags |= 2
		if cg_fx.has(eshort):
			flags |= 1
		if flags == 3:
			return 3
	for ename in tech_effects:
		var eshort: String = strip_paren_suffix(ename)
		if eshort == "The Sky Is Your Array":
			flags |= 2
		if cg_fx.has(eshort):
			flags |= 1
		if flags == 3:
			return 3
	return flags


static func _add_fs_entry(rem_slots: Dictionary, totals: Dictionary, kind: String, cnt: int, min_cd: float) -> void:
	if cnt <= 0:
		return
	totals[kind] = int(totals.get(kind, 0)) + cnt
	var arr: Array = rem_slots[kind] as Array if rem_slots.has(kind) else []
	if not rem_slots.has(kind):
		rem_slots[kind] = arr
	for _i in cnt:
		arr.append(min_cd)


static func _collect_base_fs_eff(
	eff_lib: Dictionary, free_slot_fx: Dictionary, seen_eff: Dictionary, raw_ef: Variant, entries: Array
) -> void:
	var eshort: String = strip_paren_suffix(raw_ef)
	if eshort == "" or seen_eff.has(eshort) or not free_slot_fx.has(eshort):
		return
	seen_eff[eshort] = true
	var ed: Dictionary = eff_lib[eshort] as Dictionary
	var fsd: Dictionary = ed["free_slots"] as Dictionary
	var min_cd: float = float(ed.get("free_slots_min_cd", 0.0))
	for fk in fsd:
		var fks: String = fk as String if fk is String else str(fk)
		if _FREE_SLOT_KIND_SET.has(fks):
			var cnt: int = int(fsd[fk])
			if cnt > 0:
				entries.append([fks, cnt, min_cd])


## Precomputes item-independent free-slot entries and seen-effect set from [param held] and [param tech_effects].
static func precompute_base_free_slots(ck: Dictionary, held: Array, tech_effects: Array) -> Dictionary:
	var free_slot_fx: Dictionary = ck.get("free_slot_fx", _EMPTY_FS_STATE) as Dictionary
	if free_slot_fx.is_empty() or (held.is_empty() and tech_effects.is_empty()):
		return _EMPTY_FS_STATE
	var eff_lib: Dictionary = ck.get("eff_lib", _EMPTY_FS_STATE) as Dictionary
	var seen_eff: Dictionary = {}
	var entries: Array = []
	for raw_ef in held:
		_collect_base_fs_eff(eff_lib, free_slot_fx, seen_eff, raw_ef, entries)
	for raw_ef in tech_effects:
		_collect_base_fs_eff(eff_lib, free_slot_fx, seen_eff, raw_ef, entries)
	if entries.is_empty():
		return _EMPTY_FS_STATE
	seen_eff.make_read_only()
	entries.make_read_only()
	var out := {"seen_eff": seen_eff, "entries": entries}
	out.make_read_only()
	return out


## Computes free-slot budgets using pre-indexed `free_slot_fx` / `item_free_slot_fx` (zero dict alloc when empty).
static func compute_free_slot_state(
	ck: Dictionary,
	sheet: StatSheet,
	held: Array,
	tech_effects: Array,
	db: WorldDB,
	used_ids: Array,
	items_tbl_in: Dictionary,
	base_fs_in: Dictionary = {}
) -> Dictionary:
	var rem_slots: Dictionary = {}
	var totals: Dictionary = {}
	if sheet != null:
		for fi in FREE_SLOT_KINDS.size():
			var fv: int = int(roundf(sheet.total(FREE_SLOT_KEYS[fi])))
			if fv > 0:
				_add_fs_entry(rem_slots, totals, FREE_SLOT_KINDS[fi], fv, 0.0)
	var free_slot_fx: Dictionary = ck.get("free_slot_fx", _EMPTY_FS_STATE) as Dictionary
	if not free_slot_fx.is_empty():
		var eff_lib: Dictionary = ck.get("eff_lib", _EMPTY_FS_STATE) as Dictionary
		var seen_eff: Dictionary = {}
		var base_seen_ro: bool = false
		if not base_fs_in.is_empty():
			var base_entries: Array = base_fs_in["entries"] as Array
			for ent in base_entries:
				var ea: Array = ent as Array
				_add_fs_entry(rem_slots, totals, ea[0] as String, int(ea[1]), float(ea[2]))
			seen_eff = base_fs_in["seen_eff"] as Dictionary
			base_seen_ro = true
		elif not held.is_empty() or not tech_effects.is_empty():
			for raw_ef in held:
				var eshort: String = strip_paren_suffix(raw_ef)
				if eshort != "" and not seen_eff.has(eshort) and free_slot_fx.has(eshort):
					seen_eff[eshort] = true
					var ed: Dictionary = eff_lib[eshort] as Dictionary
					var fsd: Dictionary = ed["free_slots"] as Dictionary
					var min_cd: float = float(ed.get("free_slots_min_cd", 0.0))
					for fk in fsd:
						var fks: String = fk as String if fk is String else str(fk)
						if _FREE_SLOT_KIND_SET.has(fks):
							_add_fs_entry(rem_slots, totals, fks, int(fsd[fk]), min_cd)
			for raw_ef in tech_effects:
				var eshort: String = strip_paren_suffix(raw_ef)
				if eshort != "" and not seen_eff.has(eshort) and free_slot_fx.has(eshort):
					seen_eff[eshort] = true
					var ed: Dictionary = eff_lib[eshort] as Dictionary
					var fsd: Dictionary = ed["free_slots"] as Dictionary
					var min_cd: float = float(ed.get("free_slots_min_cd", 0.0))
					for fk in fsd:
						var fks: String = fk as String if fk is String else str(fk)
						if _FREE_SLOT_KIND_SET.has(fks):
							_add_fs_entry(rem_slots, totals, fks, int(fsd[fk]), min_cd)
		var item_fs_fx: Dictionary = ck.get("item_free_slot_fx", _EMPTY_FS_STATE) as Dictionary
		if not item_fs_fx.is_empty() and not used_ids.is_empty() and (db != null or not items_tbl_in.is_empty()):
			var itbl: Dictionary = items_tbl_in if not items_tbl_in.is_empty() else db.table_view("items")
			for iid in used_ids:
				var rv: Variant = itbl.get(iid, null)
				if not (rv is Dictionary):
					continue
				var named_v: Variant = (rv as Dictionary).get("named", "")
				var named: String = named_v as String if named_v is String else str(named_v)
				if named == "":
					continue
				var matched_v: Variant = item_fs_fx.get(named, null)
				if matched_v == null:
					continue
				for ishort in matched_v as Array:
					var ek: String = ishort as String
					if seen_eff.has(ek):
						continue
					if base_seen_ro:
						seen_eff = seen_eff.duplicate()
						base_seen_ro = false
					seen_eff[ek] = true
					var ed_i: Dictionary = eff_lib[ek] as Dictionary
					var fsd_i: Dictionary = ed_i["free_slots"] as Dictionary
					var min_cd_i: float = float(ed_i.get("free_slots_min_cd", 0.0))
					for fk in fsd_i:
						var fks: String = fk as String if fk is String else str(fk)
						if _FREE_SLOT_KIND_SET.has(fks):
							_add_fs_entry(rem_slots, totals, fks, int(fsd_i[fk]), min_cd_i)
	if totals.is_empty():
		return _EMPTY_FS_STATE
	for fk_sort in rem_slots:
		(rem_slots[fk_sort] as Array).sort()
	return {"rem_slots": rem_slots, "totals": totals}


## Bit-exact equivalent of [method FighterCompiler.pool_sizes] using cached tables in [param ck].
static func pool_sizes_from_ck(
	c: Character, gd: GameData, ck: Dictionary, sheet: StatSheet, r: int, stage_m: float
) -> Dictionary:
	var cfg: Dictionary = ck["pools_cfg"] as Dictionary
	var d: Dictionary = ck["attr_derived"] as Dictionary
	var realms: Array = ck["realms"] as Array
	var max_r: int = realms.size() - 1
	var realm: Dictionary = realms[clampi(c.realm_index, 0, max_r)] as Dictionary
	var ref_realm: Dictionary = realms[clampi(r, 0, max_r)] as Dictionary
	var per: float = float(d.khi_huyet_per_can_cot)
	var body: float = maxf(1.0, sheet.effective("can_cot", c) * per * float(realm.khi_huyet_mult) * stage_m)
	var qi: float = float(realm.linh_luc_base) * stage_m * CongPhap.tech_power(c, gd, sheet.effective("ngo_tinh", c))
	if c.has_capability(4):
		var conv: float = float(d.linh_luc_conversion) * CharacterRules.khi_huyet_max(c, gd, sheet).total
		var pct_mult: float = sheet.mult("linh_luc_pct")
		qi += conv / pct_mult if pct_mult > 0.0 else 0.0
	var ref_body: float = float(cfg.ref_talent) * per * float(ref_realm.khi_huyet_mult)
	var ref_qi: float = float(ref_realm.linh_luc_base) * float(cfg.ref_tech_power)
	return {
		"n_body": clampf(body / ref_body, float(cfg.n_min), float(cfg.n_max)),
		"n_qi": clampf(qi / ref_qi, float(cfg.n_min), float(cfg.n_max)),
	}


## Single-pass bit-exact computation of gear L3 (`layer2`), `ward`, `body`, and cached `roles_by_id`
## using pre-cached realm/gear config tables in [param ck].
static func gear_layer_and_defence_from_ck(
	c: Character,
	gd: GameData,
	ck: Dictionary,
	n_body_eff: float,
	typical_ward: Dictionary,
	art_nums: Array,
	items_tbl: Dictionary,
	stage_m: float
) -> Dictionary:
	var cfg: Dictionary = ck["gear_cfg"] as Dictionary
	var realms: Array = ck["realms"] as Array
	var realm: Dictionary = realms[clampi(c.realm_index, 0, realms.size() - 1)] as Dictionary
	var unit: float = float(realm.power_base) * sqrt(maxf(1e-9, stage_m))
	var base_roles: Dictionary = ck["base_roles"] as Dictionary
	var atk := 0.0
	var a_w := 0.0
	var a_b := 0.0
	var roles_by_id: Dictionary = {}
	for n in art_nums:
		var nd: Dictionary = n as Dictionary
		atk += float(nd.attack)
		var iid: String = nd.id if nd.id is String else str(nd.id)
		var rv: Variant = items_tbl.get(iid, null)
		var roles: Array
		if rv is Dictionary and (rv as Dictionary).has("roles"):
			roles = (rv as Dictionary)["roles"] as Array
		else:
			var base_s: String = (
				str((rv as Dictionary).get("base", ""))
				if rv is Dictionary
				else (nd.base if nd.base is String else str(nd.base))
			)
			var br_v: Variant = base_roles.get(base_s, null)
			roles = br_v as Array if br_v is Array else gd.artifact_base(base_s).get("roles", _EMPTY_ROLES)
		roles_by_id[iid] = roles
		if roles.has("body_gear"):
			a_b += float(nd.defense) / unit
		else:
			a_w += float(nd.defense) / unit
	var layers: Array = Array(typical_ward.get("layers", [40, 40, 20, 10])).duplicate()
	layers[1] = 100.0 * float(cfg.layer_gear_scale) * a_w
	var ws: float = 100.0 * float(cfg.ward_gear_scale) * a_w
	var ward := {
		"ws_base": ws,
		"we": ws,
		"layers": layers,
		"block": float(cfg.flesh_block) * n_body_eff + float(cfg.gear_block) * minf(a_w, 1.0),
	}
	var body := {}
	if a_b > 0.0:
		body = {
			"layers": [0.0, 100.0 * float(cfg.layer_gear_scale) * a_b, 0.0, 0.0],
			"block": float(cfg.gear_block) * a_b,
		}
	return {
		"layer2": 100.0 * atk / unit,
		"ward": ward,
		"body": body,
		"roles_by_id": roles_by_id,
	}


## Computes build counts (`empty_extra_slots`, `carried_sword`, `sword_count`, `weapon_count`, `root_elements`)
## reusing pre-cached `sword_base_set`, `base_roles`, and optional [param roles_by_id] from gear evaluation.
static func tree_counts_from_ck(
	c: Character,
	gd: GameData,
	db: WorldDB,
	control: Dictionary,
	items_tbl_in: Dictionary,
	ck: Dictionary,
	roles_by_id: Dictionary = {}
) -> Dictionary:
	var swords := 0
	var weapons := 0
	var sword_base_set: Dictionary = ck["sword_base_set"] as Dictionary
	var base_roles: Dictionary = ck["base_roles"] as Dictionary
	var itbl: Dictionary = items_tbl_in if not items_tbl_in.is_empty() else (db.table_view("items") if db != null else _EMPTY_FS_STATE)
	for item_id in control.get("used", _EMPTY_ROLES):
		var rv: Variant = itbl.get(item_id, null)
		if not (rv is Dictionary):
			continue
		var rec: Dictionary = rv as Dictionary
		var bv: Variant = rec.get("base", "")
		var base_s: String = bv as String if bv is String else str(bv)
		if sword_base_set.has(base_s):
			swords += 1
		var iid: String = item_id as String if item_id is String else str(item_id)
		var r_cached: Variant = roles_by_id.get(iid, null)
		var roles: Array
		if r_cached is Array:
			roles = r_cached as Array
		elif rec.has("roles"):
			roles = rec["roles"] as Array
		else:
			var br_v: Variant = base_roles.get(base_s, null)
			roles = br_v as Array if br_v is Array else gd.artifact_base(base_s).get("roles", _EMPTY_ROLES)
		if roles.has("weapon") or str(rec.get("role", "")) == "weapon":
			weapons += 1
	return {
		"empty_extra_slots": maxi(0, int(control.get("limit", 0)) - int(control.get("extra_used", 0))),
		"carried_sword": swords,
		"sword_count": swords,
		"weapon_count": weapons,
		"root_elements": c.linh_can.base_count(),
	}


## Populates Lane B3b fighter tags and `life` readables without per-call temporary key arrays.
static func character_tags_and_life(c: Character, sheet: StatSheet) -> Dictionary:
	const LIFE_SKILLS := ["dan_dao", "luyen_khi", "linh_thuc", "phu_luc", "tran_phap", "ngu_thu"]
	const LIFE_STATS := [
		"travel_speed_pct", "pill_effect_pct", "herb_growth_pct",
		"alchemy_success", "refining_success", "dan_doc_resist_pct",
	]
	var tags: Array = ["creature"] if c.is_beast else []
	var flags := 0
	if c.npc_traits is Dictionary and not c.npc_traits.is_empty():
		for tv in c.npc_traits.values():
			if tv is Array:
				for raw_t in tv as Array:
					var tl: String = (raw_t as String if raw_t is String else str(raw_t)).to_lower()
					if tl == "":
						continue
					if (flags & 1) == 0 and tl.contains("demon"):
						flags |= 1
						tags.append("demonic")
					if (flags & 2) == 0 and tl.contains("ghost"):
						flags |= 2
						tags.append("ghost")
					if (flags & 4) == 0 and (tl.contains("undead") or tl.contains("corpse")):
						flags |= 4
						tags.append("undead")
			elif tv is String or tv is StringName:
				var tl2: String = str(tv).to_lower()
				if tl2 != "":
					if (flags & 1) == 0 and tl2.contains("demon"):
						flags |= 1
						tags.append("demonic")
					if (flags & 2) == 0 and tl2.contains("ghost"):
						flags |= 2
						tags.append("ghost")
					if (flags & 4) == 0 and (tl2.contains("undead") or tl2.contains("corpse")):
						flags |= 4
						tags.append("undead")
	var dao_tam: float = sheet.effective("dao_tam", c) if sheet != null else float(c.base_stat("dao_tam"))
	var life := {"dao_tam": dao_tam, "dan_doc": float(c.dan_doc), "age_years": float(c.age)}
	if not c.skills.is_empty():
		for sid in LIFE_SKILLS:
			var slv: int = c.skill_level(sid)
			if slv > 0:
				life["skill." + sid] = float(slv)
	if sheet != null:
		for st_key in LIFE_STATS:
			var sv: float = sheet.total(st_key)
			if not is_zero_approx(sv):
				life["skill." + st_key] = sv
	return {"tags": tags, "life": life}
