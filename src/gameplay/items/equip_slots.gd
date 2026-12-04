class_name EquipSlots
extends RefCounted
## Which slot each worn piece sits in (Item Database rule 11, user decision 2026-11-13).
##
## Every slot is free: no piece costs thần thức. Base slots are the same at every realm (`equip.base_slots`: 1 weapon,
## 1 armour, 2 rings, 1 necklace) and take a piece whose role fits (`equip.slot_roles`). Extra slots take any piece; how
## many there are (Formulas D, item slots):
##   extra = extra_slots_by_realm[r] + floor(than_thuc / (artifact_slot_sense_step · ds_ref[r])) + artifact_slots
## with no cap on the thần thức term. A thần thức or `artifact_slots` grant from a piece in an extra slot never counts
## toward the count (no piece opens its own slot); the same grant from a base-slot piece does. The player may pin a
## piece to a slot ([member Character.equip_slots]); an unpinned piece fills a fitting base slot first, then an extra
## slot, in equip order. Extra pieces past the count stay equipped but add nothing.
##
## Usage:
## [codeblock]
## var a: Dictionary = EquipSlots.assign(c, gd, db, sheet)
## a.slot_of[item_id]      # "weapon", "armour", "ring", "necklace" or "extra"
## a.extra                 # extra pieces that have a slot, in equip order
## a.unslotted             # pieces past the extra-slot count: worn, but they add nothing
## a.limit                 # how many extra slots there are
## [/codeblock]

const EXTRA := "extra"

static var _cfg_mutex: Mutex = Mutex.new()
static var _cfg_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_cfg: Dictionary = {}
static var _last_frozen: bool = false


static func _cfg(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_cfg_mutex.lock()
	if gid == _last_gd_id and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) and not _last_cfg.is_empty():
		if _last_frozen and is_frz:
			var fast_frz: Dictionary = _last_cfg
			_cfg_mutex.unlock()
			return fast_frz
		var reg_fast: DataRegistry = gd.registry
		var art_chk: Variant = gd.artifacts_file() if (reg_fast != null and reg_fast.has_file("items_artifacts")) else null
		var attr_chk: Variant = gd.attributes() if (reg_fast != null and reg_fast.has_file("character_attributes")) else null
		var realms_chk: Variant = gd.file("cultivation_realms") if (reg_fast != null and reg_fast.has_file("cultivation_realms")) else null
		var cap_chk: Variant = gd.file("dao_do_capabilities") if (reg_fast != null and reg_fast.has_file("dao_do_capabilities")) else null
		if is_same(_last_cfg.reg, reg_fast) and is_same(_last_cfg.art_file, art_chk) \
				and is_same(_last_cfg.get("attr_file", null), attr_chk) \
				and is_same(_last_cfg.get("realms_file", null), realms_chk) \
				and is_same(_last_cfg.get("cap_file", null), cap_chk):
			_last_frozen = is_frz
			var fast: Dictionary = _last_cfg
			_cfg_mutex.unlock()
			return fast
	var reg: DataRegistry = gd.registry
	var art_v: Variant = gd.artifacts_file() if (reg != null and reg.has_file("items_artifacts")) else null
	var attr_v: Variant = gd.attributes() if (reg != null and reg.has_file("character_attributes")) else null
	var realms_v: Variant = gd.file("cultivation_realms") if (reg != null and reg.has_file("cultivation_realms")) else null
	var cap_v: Variant = gd.file("dao_do_capabilities") if (reg != null and reg.has_file("dao_do_capabilities")) else null
	var hit: Variant = _cfg_cache.get(gid)
	if hit is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var hd: Dictionary = hit as Dictionary
		if is_same(hd.reg, reg) and is_same(hd.art_file, art_v) \
				and is_same(hd.get("attr_file", null), attr_v) \
				and is_same(hd.get("realms_file", null), realms_v) \
				and is_same(hd.get("cap_file", null), cap_v):
			_last_gd_id = gid
			_last_cfg = hd
			_last_frozen = is_frz
			_cfg_mutex.unlock()
			return hd
	_cfg_mutex.unlock()

	var art_f: Dictionary = art_v as Dictionary if art_v is Dictionary else {}
	var attr_f: Dictionary = attr_v as Dictionary if attr_v is Dictionary else {}
	var realms_f: Dictionary = realms_v as Dictionary if realms_v is Dictionary else {}
	var cap_f: Dictionary = cap_v as Dictionary if cap_v is Dictionary else {}

	var eq: Dictionary = art_f.get("equip", {})
	var base_slots_d: Dictionary = eq.get("base_slots", {})
	var slot_roles_d: Dictionary = eq.get("slot_roles", {})
	var slot_names := PackedStringArray()
	var slot_caps := PackedInt32Array()
	var slot_index := {}
	var slot_role_sets: Array = []
	var si: int = 0
	for k in base_slots_d:
		var ks: String = str(k)
		slot_names.append(ks)
		slot_caps.append(int(base_slots_d[k]))
		slot_index[ks] = si
		var rset := {}
		for r in Array(slot_roles_d.get(ks, [])):
			rset[str(r)] = true
		slot_role_sets.append(rset)
		si += 1

	var base_slot_mask := {}
	var base_fit_slots := {}
	var n_slots: int = slot_names.size()
	for b_raw in Array(art_f.get("bases", [])):
		if not (b_raw is Dictionary):
			continue
		var bd: Dictionary = b_raw as Dictionary
		var bid: String = str(bd.get("id", ""))
		if bid == "":
			continue
		var broles: Array = Array(bd.get("roles", []))
		var mask: int = 0
		var fits_arr := PackedInt32Array()
		for idx in n_slots:
			var rset: Dictionary = slot_role_sets[idx]
			var matched: bool = false
			for r in broles:
				if rset.has(str(r)):
					matched = true
					break
			if matched:
				if idx < 62:
					mask |= (1 << idx)
				fits_arr.append(idx)
		base_slot_mask[bid] = mask
		base_fit_slots[bid] = fits_arr

	var realms_arr: Array = Array(realms_f.get("realms", []))
	var realm_tt_mult := PackedFloat64Array()
	realm_tt_mult.resize(realms_arr.size())
	for ri in realms_arr.size():
		var rd: Dictionary = realms_arr[ri] as Dictionary
		realm_tt_mult[ri] = float(rd.get("than_thuc_mult", 1.0))

	var per_point: float = float(Dictionary(attr_f.get("derived", {})).get("than_thuc_per_than_hon", 1.0))
	var stage_power_step: float = float(Dictionary(realms_f.get("ladder", {})).get("stage_power_step", 0.0))
	var cap2_slots: int = 0
	var cap3_slots: int = 0
	for c_raw in Array(cap_f.get("capabilities", [])):
		if c_raw is Dictionary:
			var cd: Dictionary = c_raw as Dictionary
			var cid: int = int(cd.get("id", -1))
			if cid == 2:
				cap2_slots = int(Dictionary(cd.get("params", {})).get("slots", 0))
			elif cid == 3:
				cap3_slots = int(Dictionary(cd.get("params", {})).get("slots", 0))

	var out := {
		"reg": reg,
		"art_file": art_v,
		"attr_file": attr_v,
		"realms_file": realms_v,
		"cap_file": cap_v,
		"eq": eq,
		"slot_names": slot_names,
		"slot_caps": slot_caps,
		"slot_index": slot_index,
		"slot_role_sets": slot_role_sets,
		"base_slot_mask": base_slot_mask,
		"base_fit_slots": base_fit_slots,
		"realm_tt_mult": realm_tt_mult,
		"per_point": per_point,
		"stage_power_step": stage_power_step,
		"cap2_slots": cap2_slots,
		"cap3_slots": cap3_slots,
	}
	_cfg_mutex.lock()
	if _cfg_cache.size() >= 16:
		var dead: Array = []
		for k_old in _cfg_cache:
			if not is_instance_id_valid(int(k_old)) or instance_from_id(int(k_old)) == null:
				dead.append(k_old)
		for k_old in dead:
			_cfg_cache.erase(k_old)
		if _cfg_cache.size() >= 16:
			_cfg_cache.clear()
	_cfg_cache[gid] = out
	_last_gd_id = gid
	_last_cfg = out
	_last_frozen = is_frz
	_cfg_mutex.unlock()
	return out


static func _custom_roles_fit(roles_arr: Array, rset: Dictionary) -> bool:
	for r in roles_arr:
		if rset.has(str(r)):
			return true
	return false


static func _extra_limit_numeric(c: Character, cfg: Dictionary, sheet: StatSheet, base_pct: float = 0.0) -> int:
	var eq: Dictionary = cfg.eq
	var by_realm: Array = eq.extra_slots_by_realm
	var n: int = int(by_realm[clampi(c.realm_index, 0, by_realm.size() - 1)])
	if sheet != null:
		n += int(sheet.total("artifact_slots"))
		var r_mults: PackedFloat64Array = cfg.realm_tt_mult
		var realm_mult: float = r_mults[clampi(c.realm_index, 0, r_mults.size() - 1)] if not r_mults.is_empty() else 0.0
		var per_pt: float = float(cfg.per_point)
		var step: float = float(eq.artifact_slot_sense_step) * (float(eq.sense_ref_talent) * per_pt * realm_mult)
		if step > 0.0:
			var on_sheet: float = sheet.mult("than_thuc_pct")
			if on_sheet > 0.0:
				var stage_m: float = 1.0 + float(cfg.stage_power_step) * float(clampi(c.stage, 0, Ladder.GREAT_PERFECTION))
				var ds_base: float = sheet.effective("than_hon", c) * per_pt * realm_mult * stage_m
				var pct: float = sheet.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM) + base_pct
				var slot_tt: float = ds_base * maxf(0.0, 1.0 + pct / 100.0)
				n += int(floor(slot_tt / step + 1e-9))
	if not c.capabilities.is_empty():
		if c.has_capability(2):
			n += int(cfg.cap2_slots)
		if c.has_capability(3) and c.natal_item_id != "":
			n += int(cfg.cap3_slots)
	return maxi(n, 0)


## The roles a piece has: a named or rolled record's own `roles`, else its base's. A piece with no base has none,
## so it fits only an extra slot.
static func roles(gd: GameData, art: Dictionary) -> Array:
	if art.has("roles"):
		return art.roles
	return gd.artifact_base(str(art.get("base", ""))).get("roles", [])


## The base slot names, in the order an unpinned piece tries them.
static func base_slot_names(gd: GameData) -> Array:
	return gd.artifacts_file().equip.base_slots.keys()


## How many pieces a base slot holds (2 for rings).
static func base_slot_size(gd: GameData, slot: String) -> int:
	return int(gd.artifacts_file().equip.base_slots.get(slot, 0))


## Total base slot capacity summed across all configured base slots (data-driven, 5 by default:
## 1 weapon, 1 armour, 2 rings, 1 necklace; Item Database rule 11, npc-builds.md Formula F1).
static func base_capacity(gd: GameData) -> int:
	var total: int = 0
	for slot in base_slot_names(gd):
		total += base_slot_size(gd, str(slot))
	return total


## Total uncapped Rule 11 runtime equip capacity for [param c] (player and NPC alike;
## `base_capacity(gd) + extra_limit`, never capped by `world_generation.json:npc_builds.artifacts_max`;
## closes `#13` OQ `#26`, npc-builds.md Rule 4d & Formula F1). Under `single_artifact`, base slots
## count normally and at most 1 extra slot counts.
static func runtime_capacity(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> int:
	var a: Dictionary = assign(c, gd, db, sheet)
	var extra_cap: int = int(a.limit)
	if sheet != null and sheet.has_flag("single_artifact"):
		extra_cap = mini(extra_cap, 1)
	return base_capacity(gd) + extra_cap


## Whether a piece may sit in [param slot]: an extra slot takes any piece, a base slot only a fitting role.
static func fits(gd: GameData, art: Dictionary, slot: String) -> bool:
	if slot == EXTRA:
		return true
	var allowed: Array = gd.artifacts_file().equip.slot_roles.get(slot, [])
	for r in roles(gd, art):
		if allowed.has(r):
			return true
	return false


## The realm's reference thần thức, ds_ref[r] (Combat Defence & Healing Formulas D): the reference talent × thần thức
## per point × the realm's thần thức multiplier (45 / 135 / 450 / 1,350 / 4,500).
static func sense_ref(c: Character, gd: GameData) -> float:
	var eq: Dictionary = gd.artifacts_file().equip
	return float(eq.sense_ref_talent) * float(gd.attributes().derived.than_thuc_per_than_hon) \
		* float(gd.realm(c.realm_index).than_thuc_mult)


## The thần thức one further extra slot takes: artifact_slot_sense_step × ds_ref[r].
static func sense_step(c: Character, gd: GameData) -> float:
	return float(gd.artifacts_file().equip.artifact_slot_sense_step) * sense_ref(c, gd)


## Thần thức as the slot count reads it: the sheet's, less any `than_thuc_pct` worn pieces put on the sheet, plus
## [param base_pct] (the `than_thuc_pct` of pieces in base slots).
static func slot_than_thuc(c: Character, gd: GameData, sheet: StatSheet, base_pct: float = 0.0) -> float:
	var ds: float = CharacterRules.than_thuc(c, gd, sheet).total
	var on_sheet: float = sheet.mult("than_thuc_pct")
	if on_sheet <= 0.0:
		return 0.0
	var pct: float = sheet.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM) + base_pct
	return ds / on_sheet * maxf(0.0, 1.0 + pct / 100.0)


## Extra slots: by realm, plus one per full sense step of thần thức (no cap), plus `artifact_slots` on [param sheet]
## (the sheet never carries the stat from worn pieces; see [method assign]), plus Capability #2 unconditionally and
## Capability #3 (Treasure Nurtured Within) strictly when attuned ([code]c.natal_item_id != ""[/code], active or paused; W4).
static func extra_limit(c: Character, gd: GameData, sheet: StatSheet, base_pct: float = 0.0) -> int:
	var by_realm: Array = gd.artifacts_file().equip.extra_slots_by_realm
	var n: int = int(by_realm[clampi(c.realm_index, 0, by_realm.size() - 1)])
	if sheet != null:
		n += int(sheet.total("artifact_slots"))
		var step: float = sense_step(c, gd)
		if step > 0.0:
			n += int(floor(slot_than_thuc(c, gd, sheet, base_pct) / step + 1e-9))
	if c.has_capability(2):
		n += int(gd.capability(2).params.get("slots", 0))
	if c.has_capability(3) and c.natal_item_id != "":
		n += int(gd.capability(3).params.get("slots", 0))
	return maxi(n, 0)


## Places every equipped piece. Pinned base pieces go first, then the rest in equip order; base-slot pieces may add
## `artifact_slots` and `than_thuc_pct` toward the count, extra pieces never do, and extra pieces past the count are
## unslotted. When [member Character.natal_item_id] sits in the extra-slot pool, it is prioritized at index 0
## ([code]slots.extra[0][/code]) whenever [code]limit >= 1[/code] (Artifact Refining rule 9).
## Returns {slot_of, base, extra, unslotted, limit}.
static func assign(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	var free: Dictionary = {}
	for slot in base_slot_names(gd):
		free[slot] = base_slot_size(gd, slot)
	var slot_of: Dictionary = {}
	var arts: Dictionary = {}
	for item_id in c.equipped:
		var art: Dictionary = db.get_record("items", item_id) if db != null else {}
		if not art.is_empty():
			arts[item_id] = art
	# Pinned base pieces first, so an earlier unpinned piece never takes a slot the player chose.
	for item_id in c.equipped:
		if not arts.has(item_id):
			continue
		var want: String = str(c.equip_slots.get(item_id, ""))
		if want != "" and want != EXTRA and int(free.get(want, 0)) > 0 and fits(gd, arts[item_id], want):
			slot_of[item_id] = want
			free[want] -= 1
	for item_id in c.equipped:
		if not arts.has(item_id) or slot_of.has(item_id):
			continue
		slot_of[item_id] = EXTRA
		if str(c.equip_slots.get(item_id, "")) == EXTRA:
			continue
		for slot in base_slot_names(gd):
			if int(free[slot]) > 0 and fits(gd, arts[item_id], slot):
				slot_of[item_id] = slot
				free[slot] -= 1
				break
	var base: Array = []
	var bonus: int = 0
	var base_pct: float = 0.0
	for item_id in c.equipped:
		if slot_of.get(item_id, EXTRA) != EXTRA:
			base.append(item_id)
			bonus += int(ItemStats.total(arts[item_id], "artifact_slots"))
			base_pct += ItemStats.total(arts[item_id], "than_thuc_pct")
	var limit: int = maxi(0, extra_limit(c, gd, sheet, base_pct) + bonus)
	var extra_pool: Array = []
	for item_id in c.equipped:
		if slot_of.get(item_id, "") != EXTRA:
			continue
		if c.natal_item_id != "" and str(item_id) == c.natal_item_id:
			extra_pool.push_front(item_id)
		else:
			extra_pool.append(item_id)
	var extra: Array = []
	var unslotted: Array = []
	for item_id in extra_pool:
		if extra.size() < limit:
			extra.append(item_id)
		else:
			unslotted.append(item_id)
	return {"slot_of": slot_of, "base": base, "extra": extra, "unslotted": unslotted, "limit": limit}


## Fast numeric-only slot assignment with 100% parity to [method assign]: caches `base_slots`/`slot_roles`
## per [GameData], avoids [method CharacterRules.than_thuc] `Breakdown.new()` allocations, and sums base-slot
## `artifact_slots` / `than_thuc_pct` in a single pass without [method ItemStats.lines] allocations.
## Returns {slot_of, base, extra, unslotted, limit}.
static func assign_numeric(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	return assign_numeric_with_arts(c, gd, db, sheet, null)


static func _pick_free_base_slot(art: Dictionary, free: PackedInt32Array, n_slots: int,
		slot_role_sets: Array, base_fit_slots: Dictionary) -> int:
	if art.has("roles"):
		var r_arr: Array = art.roles as Array
		for si in n_slots:
			if free[si] > 0 and _custom_roles_fit(r_arr, slot_role_sets[si] as Dictionary):
				free[si] -= 1
				return si
		return -1
	var b_v: Variant = art.get("base")
	if b_v != null:
		var fits_v: Variant = base_fit_slots.get(b_v if b_v is String else str(b_v))
		if fits_v != null:
			for si in fits_v as PackedInt32Array:
				if free[si] > 0:
					free[si] -= 1
					return si
	return -1


static func _base_slot_bonuses(art: Dictionary) -> Vector2:
	var bonus_f: float = 0.0
	var pct_f: float = 0.0
	var aff_v: Variant = art.get("affixes")
	if aff_v is Array and not (aff_v as Array).is_empty():
		for a in aff_v as Array:
			var ad: Dictionary = a as Dictionary
			var sc: Variant = ad.get("scope")
			if sc == null or (sc is Array and (sc as Array).is_empty()):
				var st: String = ad.stat if ad.stat is String else str(ad.stat)
				if st == "artifact_slots":
					bonus_f += float(ad.value)
				elif st == "than_thuc_pct":
					pct_f += float(ad.value)
	var mod_v: Variant = art.get("modifiers")
	if mod_v is Array and not (mod_v as Array).is_empty():
		for m in mod_v as Array:
			var md: Dictionary = m as Dictionary
			var sc: Variant = md.get("scope")
			if sc == null or (sc is Array and (sc as Array).is_empty()):
				var st: String = md.key if md.key is String else str(md.key)
				if st == "artifact_slots":
					bonus_f += float(md.value)
				elif st == "than_thuc_pct":
					pct_f += float(md.value)
	return Vector2(bonus_f, pct_f)


static func _finish_numeric_assign(c: Character, cfg: Dictionary, sheet: StatSheet,
		slot_of: Dictionary, base: Array, extra_pool: Array, bonus: int, base_pct: float) -> Dictionary:
	var limit: int = maxi(0, _extra_limit_numeric(c, cfg, sheet, base_pct) + bonus)
	if extra_pool.size() <= limit:
		return {"slot_of": slot_of, "base": base, "extra": extra_pool, "unslotted": [], "limit": limit}
	return {
		"slot_of": slot_of,
		"base": base,
		"extra": extra_pool.slice(0, limit),
		"unslotted": extra_pool.slice(limit),
		"limit": limit,
	}


## Same as [method assign_numeric], optionally populating [param out_arts_by_id] (`item_id -> item Dictionary`)
## so callers (`CombatPower` / `StatSheet`) avoid redundant [method WorldDB.get_record] lookups.
static func assign_numeric_with_arts(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, out_arts_by_id: Variant) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var eq_ids: Array = c.equipped
	if eq_ids.is_empty() or db == null:
		return {"slot_of": {}, "base": [], "extra": [], "unslotted": [], "limit": _extra_limit_numeric(c, cfg, sheet, 0.0)}

	var slot_names: PackedStringArray = cfg.slot_names
	var slot_caps: PackedInt32Array = cfg.slot_caps
	var n_slots: int = slot_names.size()
	var free := slot_caps.duplicate()
	var slot_role_sets: Array = cfg.slot_role_sets
	var base_fit_slots: Dictionary = cfg.base_fit_slots
	var save_arts: bool = out_arts_by_id is Dictionary
	var arts_out: Dictionary = out_arts_by_id as Dictionary if save_arts else {}
	var pins: Dictionary = c.equip_slots
	var natal_id: String = c.natal_item_id

	# Fast single-pass path when no pieces are pinned (99.9% of NPCs): zero intermediate arrays!
	if pins.is_empty():
		var slot_of := {}
		var base: Array = []
		var extra_pool: Array = []
		var bonus: int = 0
		var base_pct: float = 0.0
		for item_id in eq_ids:
			var art: Dictionary = db.get_record("items", item_id)
			if art.is_empty():
				continue
			if save_arts:
				arts_out[item_id] = art
			var picked: int = _pick_free_base_slot(art, free, n_slots, slot_role_sets, base_fit_slots)
			if picked >= 0:
				slot_of[item_id] = slot_names[picked]
				base.append(item_id)
				var bp: Vector2 = _base_slot_bonuses(art)
				bonus += int(bp.x)
				base_pct += bp.y
			else:
				slot_of[item_id] = EXTRA
				if natal_id != "" and str(item_id) == natal_id:
					extra_pool.push_front(item_id)
				else:
					extra_pool.append(item_id)
		return _finish_numeric_assign(c, cfg, sheet, slot_of, base, extra_pool, bonus, base_pct)

	var slot_index: Dictionary = cfg.slot_index
	var base_slot_mask: Dictionary = cfg.base_slot_mask
	var valid_ids: Array = []
	var valid_arts: Array = []
	for item_id in eq_ids:
		var art: Dictionary = db.get_record("items", item_id)
		if not art.is_empty():
			valid_ids.append(item_id)
			valid_arts.append(art)
			if save_arts:
				arts_out[item_id] = art

	var n_valid: int = valid_ids.size()
	if n_valid == 0:
		return {"slot_of": {}, "base": [], "extra": [], "unslotted": [], "limit": _extra_limit_numeric(c, cfg, sheet, 0.0)}

	var assigned := PackedInt32Array()
	assigned.resize(n_valid)
	assigned.fill(-2)   # -2 = unassigned, -1 = EXTRA, >= 0 = base slot index

	for i in n_valid:
		var want_v: Variant = pins.get(valid_ids[i])
		if want_v == null:
			continue
		var want: String = want_v if want_v is String else str(want_v)
		if want == "" or want == EXTRA:
			continue
		var wi_v: Variant = slot_index.get(want)
		if wi_v == null:
			continue
		var wi: int = int(wi_v)
		if free[wi] <= 0:
			continue
		var art: Dictionary = valid_arts[i] as Dictionary
		var ok: bool = false
		if art.has("roles"):
			ok = _custom_roles_fit(art.roles as Array, slot_role_sets[wi] as Dictionary)
		elif wi < 62:
			var b_id: String = str(art.get("base", ""))
			ok = (int(base_slot_mask.get(b_id, 0)) & (1 << wi)) != 0
		else:
			var fits_v: Variant = base_fit_slots.get(str(art.get("base", "")))
			ok = fits_v != null and (fits_v as PackedInt32Array).has(wi)
		if ok:
			assigned[i] = wi
			free[wi] -= 1

	for i in n_valid:
		if assigned[i] != -2:
			continue
		var want_v: Variant = pins.get(valid_ids[i])
		if want_v != null and str(want_v) == EXTRA:
			assigned[i] = -1
			continue
		assigned[i] = _pick_free_base_slot(valid_arts[i] as Dictionary, free, n_slots, slot_role_sets, base_fit_slots)

	var slot_of := {}
	var base: Array = []
	var extra_pool: Array = []
	var bonus: int = 0
	var base_pct: float = 0.0
	for i in n_valid:
		var item_id: Variant = valid_ids[i]
		var si: int = assigned[i]
		if si >= 0:
			slot_of[item_id] = slot_names[si]
			base.append(item_id)
			var bp: Vector2 = _base_slot_bonuses(valid_arts[i] as Dictionary)
			bonus += int(bp.x)
			base_pct += bp.y
		else:
			slot_of[item_id] = EXTRA
			if natal_id != "" and str(item_id) == natal_id:
				extra_pool.push_front(item_id)
			else:
				extra_pool.append(item_id)

	return _finish_numeric_assign(c, cfg, sheet, slot_of, base, extra_pool, bonus, base_pct)


## The slot a new piece would take: [param wanted] if it fits and is free, else (when [param wanted] is empty) the
## first fitting free base slot, then an extra slot. When [param respect_single_artifact] is true, caps extra slots
## at 1 whenever [param sheet] carries the `single_artifact` keystone (used by NPC runtime equipping; npc-builds.md
## Rule 4d). Returns "" when nothing fits.
static func slot_for(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, art: Dictionary, wanted: String = "", respect_single_artifact: bool = false) -> String:
	var a: Dictionary = assign(c, gd, db, sheet)
	var used: Dictionary = {}
	for item_id in a.base:
		var s: String = a.slot_of[item_id]
		used[s] = int(used.get(s, 0)) + 1
	var extra_cap: int = int(a.limit)
	if respect_single_artifact and sheet != null and sheet.has_flag("single_artifact"):
		extra_cap = mini(extra_cap, 1)
	var extra_free: bool = a.extra.size() + a.unslotted.size() < extra_cap
	if wanted != "":
		if wanted == EXTRA:
			return EXTRA if extra_free else ""
		if not base_slot_names(gd).has(wanted) or not fits(gd, art, wanted):
			return ""
		return wanted if int(used.get(wanted, 0)) < base_slot_size(gd, wanted) else ""
	for slot in base_slot_names(gd):
		if int(used.get(slot, 0)) < base_slot_size(gd, slot) and fits(gd, art, slot):
			return slot
	return EXTRA if extra_free else ""


## The thần thức at which the next extra slot opens (for the equip panel and the Advisor).
static func next_slot_than_thuc(c: Character, gd: GameData, sheet: StatSheet) -> float:
	var step: float = sense_step(c, gd)
	var now: float = slot_than_thuc(c, gd, sheet)
	return (floor(now / step + 1e-9) + 1.0) * step if step > 0.0 else INF
