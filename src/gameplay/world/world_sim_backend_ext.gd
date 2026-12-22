class_name WorldSimBackendExt
extends RefCounted
## Extension wrappers for Wave 5.5 + Wave 6 native C++17 `WorldSimCore` kernels (kept outside
## `world_sim_backend.gd` to honor the file-size ratchet).

const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _MarketEval = preload("res://src/gameplay/economy/market_eval.gd")
const _ItemSets = preload("res://src/gameplay/items/item_sets.gd")
const _EvalCache = preload("res://src/gameplay/economy/auction_eval_cache.gd")

const _RANK_LADDER := ["ngoai_mon", "noi_mon", "truong_lao", "tong_chu"]
const _NATIVE_AUCTION_KINDS := {
	"pill": true,
	"treasure": true,
	"talisman": true,
	"artifact_blueprint": true,
	"talisman_pattern": true,
	"cong_phap": true,
	"storage": true,
	"beast_egg": true,
	"insect_brood": true,
	"diagram_manual": true,
}
const _QUIET_RESET_LEDGER_KINDS := {
	"breakthrough": true,
	"milestone_climax": true,
	"arc_climax": true,
	"relic_forged": true,
	"forged_art": true,
	"relic_claimed": true,
	"lineage_founded": true,
	"betrayal": true,
	"sect_elder": true,
	"widowed": true,
}

const _CTRL_STAT_CODES := {
	"than_hon": 0,
	"than_thuc_pct": 1,
	"artifact_slots": 2,
	"single_artifact": 3,
}
const _SLOT_STAT_KEYS := {
	"bonus_slots": true,
	"artifact_slots": true,
	"single_artifact": true,
}

static var _auc_gd_meta_id: int = 0
static var _auc_gd_meta_frozen: bool = false
static var _auc_gd_meta_srcs: Array = []
static var _auc_gd_meta: Dictionary = {}
static var _auc_cfg: Dictionary = {}
static var _diag_evictor_registered: bool = false
static var _diag_geval_by_db: Dictionary = {}
const _MAX_DIAG_DBS: int = 32


## Evicts cached `diagram_manual` `g_eval` entries owned by [param db_id].
static func evict_diag_db_cache(db_id: int) -> void:
	if db_id != 0:
		_diag_geval_by_db.erase(db_id)


static func _diag_db_bucket(db: WorldDB, create: bool) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit_v: Variant = _diag_geval_by_db.get(db_id, null)
	if hit_v is Dictionary:
		var wr: Variant = (hit_v as Dictionary).get("db_ref", null)
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), db):
			return (hit_v as Dictionary)["map"] as Dictionary
	if not create:
		return {}
	if not _diag_evictor_registered:
		_diag_evictor_registered = true
		WorldDB.register_cache_evictor(&"WorldSimBackendExtDiag", Callable(load(
			"res://src/gameplay/world/world_sim_backend_ext.gd"
		), "evict_diag_db_cache"))
	if _diag_geval_by_db.size() >= _MAX_DIAG_DBS:
		var stale: Array = []
		for k in _diag_geval_by_db:
			var ev: Variant = _diag_geval_by_db[k]
			var wr2: Variant = (ev as Dictionary).get("db_ref", null) if ev is Dictionary else null
			if not (wr2 is WeakRef) or (wr2 as WeakRef).get_ref() == null:
				stale.append(k)
		for k in stale:
			_diag_geval_by_db.erase(k)
		if _diag_geval_by_db.size() >= _MAX_DIAG_DBS:
			_diag_geval_by_db.clear()
	var m: Dictionary = {}
	_diag_geval_by_db[db_id] = {"db_ref": weakref(db), "map": m}
	return m


## Returns cached `nid -> g_eval` map for [param diag_id] across [param affordable] entries whose
## `AuctionEvalCache.diag_eval_sig` still matches (read-only, main-thread guarded).
static func build_diag_geval_map(
	gd: GameData, db: WorldDB, builds: BuildGenerator, diag_id: String, affordable: Array
) -> Dictionary:
	if gd == null or db == null or diag_id == "" or affordable.is_empty() or not _EvalCache.is_main_thread():
		return {}
	var m: Dictionary = _diag_db_bucket(db, false)
	if m.is_empty():
		return {}
	var tid: int = builds.dao_do_tree().get_instance_id() if (builds != null and builds.dao_do_tree() != null) else 0
	var by_nid_v: Variant = m.get("%d|%d|%s" % [gd.get_instance_id(), tid, diag_id], null)
	if not (by_nid_v is Dictionary) or (by_nid_v as Dictionary).is_empty():
		return {}
	var by_nid: Dictionary = by_nid_v as Dictionary
	var out: Dictionary = {}
	for row_v in affordable:
		var row: Array = row_v as Array
		var nid: String = row[1] as String if row[1] is String else str(row[1])
		var cv: Variant = by_nid.get(nid, null)
		if not (cv is Array):
			continue
		var ce: Array = cv as Array
		var cached_sig: Array = ce[0] as Array
		var npc: Dictionary = row[0] as Dictionary
		if (
			int(row[4]) != int(cached_sig[0])
			or int(npc.get("stage", 0)) != int(cached_sig[1])
			or int(npc.get("level", 1)) != int(cached_sig[2])
			or bool(npc.get("is_beast", false)) != bool(cached_sig[3])
		):
			continue
		if _EvalCache._diag_sig_eq(cached_sig, _EvalCache.diag_eval_sig(db, npc)):
			out[nid] = float(ce[1])
	return out


## Records an exact `eval_stage2b` `g_eval` score for `(db, gd, tree, diag_id, nid)` keyed by `diag_eval_sig`.
static func record_diag_geval(
	gd: GameData, db: WorldDB, builds: BuildGenerator, diag_id: String, npc: Dictionary, nid: String, g_eval: float
) -> void:
	if gd == null or db == null or diag_id == "" or nid == "" or npc.is_empty() or not _EvalCache.is_main_thread():
		return
	var m: Dictionary = _diag_db_bucket(db, true)
	var tid: int = builds.dao_do_tree().get_instance_id() if (builds != null and builds.dao_do_tree() != null) else 0
	var dkey: String = "%d|%d|%s" % [gd.get_instance_id(), tid, diag_id]
	var by_nid: Dictionary
	if m.has(dkey):
		by_nid = m[dkey] as Dictionary
	else:
		by_nid = {}
		m[dkey] = by_nid
	if by_nid.size() >= 2048 and not by_nid.has(nid):
		return
	by_nid[nid] = [_EvalCache.diag_eval_sig(db, npc), g_eval]


## Fast C++17 `TieTick` sweep (`mode=0`) / harden (`mode=1`) candidate filter over `touched` PIDs.
## Returns `PackedStringArray` of candidate PIDs, or `null` when unavailable.
static func ties_sweep_and_harden_batch(params: Dictionary) -> Variant:
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"ties_sweep_and_harden_batch"):
		return null
	return core.call(&"ties_sweep_and_harden_batch", params)


## Returns true when [code]WorldSimCore.event_filter_npc_batch[/code] is available in the loaded DLL.
static func has_event_filter_npc_batch() -> bool:
	var core: RefCounted = WorldSimBackend.get_core()
	return core != null and core.has_method(&"event_filter_npc_batch")


## Dispatches [code]WorldSimCore.event_filter_npc_batch[/code] directly.
static func event_filter_npc_batch(params: Dictionary) -> Dictionary:
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"event_filter_npc_batch"):
		return {}
	var res: Variant = core.call(&"event_filter_npc_batch", params)
	return res as Dictionary if res is Dictionary else {}


## Compiles a single leaf condition node for root/player/place/calendar scalar evaluation in C++.
## Returns `[op_code, num_arg, str_or_arr_arg, ck_mask_bits]` or `[]` if non-scalar / unsupported.
static func _compile_scalar_leaf(cond: Dictionary, gd: GameData, negate: bool) -> Array:
	var ct: String = str(cond.get("type", ""))
	if ct == "":
		return []
	var neg_bit: int = 128 if negate else 0
	var sc_root: String = str(cond.get("scope", "root"))
	var is_root: bool = sc_root == "" or sc_root == "root" or sc_root == "player"
	match ct:
		"tam_ma_min":
			if is_root:
				return [1 | neg_bit, float(cond.get("value", 0.0)), "", 0]
		"realm_min":
			if is_root:
				var rv: int = _EventConditions._realm_idx(gd, cond.get("value", 0))
				return [2 | neg_bit, float(rv), "", 0]
		"realm_max":
			if is_root:
				var rv2: int = _EventConditions._realm_idx(gd, cond.get("value", 99))
				return [3 | neg_bit, float(rv2), "", 0]
		"stage_min":
			if is_root:
				return [4 | neg_bit, float(int(cond.get("value", 0))), "", 0]
		"stage_max":
			if is_root:
				return [5 | neg_bit, float(int(cond.get("value", 99))), "", 0]
		"age_min":
			if is_root:
				return [6 | neg_bit, float(cond.get("value", 0.0)), "", 0]
		"age_max":
			if is_root:
				return [7 | neg_bit, float(cond.get("value", 0.0)), "", 0]
		"has_sect":
			if is_root:
				return [8 | neg_bit, 1.0 if bool(cond.get("value", true)) else 0.0, "", 0]
		"sect_rank":
			if is_root:
				return [9 | neg_bit, 0.0, str(cond.get("value", "")), 0]
		"sect_rank_min":
			if is_root:
				return [10 | neg_bit, float(_RANK_LADDER.find(str(cond.get("value", "")))), "", 0]
		"origin":
			if is_root:
				var ov: Variant = cond["values"] if (cond.has("values") and cond["values"] is Array) else cond.get("value", "")
				if ov is Array:
					var psa := PackedStringArray()
					for x in ov as Array:
						psa.append(str(x))
					return [11 | neg_bit, 0.0, psa, 0]
				return [11 | neg_bit, 0.0, str(ov), 0]
		"has_trait":
			if is_root:
				return [12 | neg_bit, 0.0, str(cond.get("trait", cond.get("value", ""))), 0]
		"has_want":
			if is_root:
				return [13 | neg_bit, 1.0 if bool(cond.get("value", true)) else 0.0, "", 1]
		"has_secret":
			var sc_sec: String = str(cond.get("scope", "other"))
			if sc_sec == "root" or sc_sec == "player":
				return [14 | neg_bit, 1.0 if bool(cond.get("value", true)) else 0.0, "", 2]
		"danger_min":
			return [15 | neg_bit, float(int(cond.get("value", 1))), "", 0]
		"danger_max":
			return [16 | neg_bit, float(int(cond.get("value", 4))), "", 0]
		"season_of_year":
			var sv: Variant = cond.get("value", 0)
			if sv is Array:
				var pia := PackedInt32Array()
				for x in sv as Array:
					pia.append(int(x))
				return [17 | neg_bit, 0.0, pia, 0]
			return [17 | neg_bit, float(int(sv)), "", 0]
		"year_min":
			return [18 | neg_bit, float(int(cond.get("value", 0))), "", 0]
		"year_max":
			return [19 | neg_bit, float(int(cond.get("value", 0))), "", 0]
	return []


## Compiles a `cond_kind == 3` condition AST into `[is_exact, clauses, ck_mask_bits]` or `[]`.
## `is_exact == true` iff EVERY sub-condition is compiled (C++ can resolve pass AND emit exact weight).
## `is_exact == false` iff a conservative subset of `all` clauses is compiled (C++ rejects guaranteed-false only).
static func _compile_scalar_cond(cond: Dictionary, gd: GameData) -> Array:
	if cond.is_empty():
		return []
	var ct: String = str(cond.get("type", ""))
	if ct == "all":
		var items_v: Variant = cond.get("items", null)
		if not (items_v is Array):
			return []
		var clauses: Array = []
		var all_exact: bool = true
		var mask_bits: int = 0
		for sub_v in items_v as Array:
			if not (sub_v is Dictionary):
				return []
			var sub_c: Array = _compile_scalar_cond(sub_v as Dictionary, gd)
			if sub_c.is_empty():
				all_exact = false
			else:
				if not bool(sub_c[0]):
					all_exact = false
				clauses.append_array(sub_c[1] as Array)
				mask_bits |= int(sub_c[2])
		return [] if clauses.is_empty() else [all_exact, clauses, mask_bits]
	if ct == "not":
		var sub_n: Variant = cond.get("item", cond.get("cond", null))
		if sub_n is Dictionary:
			var lf_n: Array = _compile_scalar_leaf(sub_n as Dictionary, gd, true)
			if not lf_n.is_empty():
				return [true, [[lf_n[0], lf_n[1], lf_n[2]]], int(lf_n[3])]
		return []
	var lf: Array = _compile_scalar_leaf(cond, gd, false)
	if not lf.is_empty():
		return [true, [[lf[0], lf[1], lf[2]]], int(lf[3])]
	return []


## Ensures cached packed arrays exist on a bucket pack `bpack` and returns its 7-element vector.
## Folds root `tam_ma_min >= 0` directly into `p_rtm` and compiles scalar `cond_kind == 3` ASTs
## into `p_scond` so C++ rejects guaranteed-false candidates and emits exact weights without GDScript AST eval.
static func ensure_bpack_packed(bpack: Dictionary, cand_meta: Array, gd: GameData = null) -> Array:
	if bpack.has("_p_vec"):
		return bpack["_p_vec"] as Array
	if not bpack.has("_p_tids"):
		var n_cm: int = cand_meta.size()
		var p_tids := PackedStringArray(); p_tids.resize(n_cm)
		var p_flags := PackedByteArray(); p_flags.resize(n_cm)
		var p_cds := PackedInt32Array(); p_cds.resize(n_cm)
		var p_rtm := PackedFloat64Array(); p_rtm.resize(n_cm)
		var p_ck := PackedByteArray(); p_ck.resize(n_cm)
		var p_wb := PackedFloat64Array(); p_wb.resize(n_cm)
		var p_scond: Array = []; p_scond.resize(n_cm)
		var any_scond: bool = false
		var ck_mask: int = 0
		for ci in n_cm:
			var cm: Dictionary = cand_meta[ci] as Dictionary
			p_tids[ci] = cm.id as String
			p_flags[ci] = (
				(1 if bool(cm.once_world) else 0) | (2 if bool(cm.once_life) else 0)
				| (4 if bool(cm.cond_want) else 0) | (8 if bool(cm.has_wmods) else 0)
				| (16 if bool(cm.is_co_duyen) else 0)
			)
			p_cds[ci] = int(cm.cd)
			var rtm_v: float = float(cm.req_tam_ma)
			var ckv: int = int(cm.cond_kind)
			if ckv == 3:
				var cond_v: Variant = cm.get("cond", null)
				if cond_v is Dictionary and not (cond_v as Dictionary).is_empty():
					var cd_d: Dictionary = cond_v as Dictionary
					var ctype_s: String = str(cd_d.get("type", ""))
					var cscope_s: String = str(cd_d.get("scope", "root"))
					if ctype_s == "tam_ma_min" and (cscope_s == "" or cscope_s == "root" or cscope_s == "player"):
						var tm_req: float = float(cd_d.get("value", 0.0))
						if tm_req >= 0.0:
							rtm_v = maxf(rtm_v, tm_req)
							ckv = 0
						else:
							p_scond[ci] = [true, [[1, tm_req, ""]]]
							any_scond = true
					else:
						var comp: Array = _compile_scalar_cond(cd_d, gd)
						if not comp.is_empty():
							p_scond[ci] = [bool(comp[0]), comp[1]]
							ck_mask |= int(comp[2])
							any_scond = true
			p_rtm[ci] = rtm_v; p_ck[ci] = ckv; p_wb[ci] = float(cm.w_base)
			if ckv == 1: ck_mask |= 1
			elif ckv == 2: ck_mask |= 2
		bpack["_p_tids"] = p_tids; bpack["_p_flags"] = p_flags; bpack["_p_cds"] = p_cds
		bpack["_p_rtm"] = p_rtm; bpack["_p_ck"] = p_ck; bpack["_p_wb"] = p_wb
		bpack["_p_scond"] = p_scond if any_scond else []
		bpack["_p_ck_mask"] = ck_mask
	var vec: Array = [
		bpack["_p_tids"], bpack["_p_flags"], bpack["_p_cds"], bpack["_p_rtm"],
		bpack["_p_ck"], bpack["_p_wb"], bpack.get("_p_scond", []),
	]
	bpack["_p_vec"] = vec
	return vec


## Prepares and runs ONE native [code]event_filter_npc_batch[/code] call across all pulsed `hit_pids`.
## Returns `{offsets, idxs, weights, tms, valid, bpacks, fw_sz}` or `{}` if unavailable.
static func prepare_npc_event_filter_batch(
	hit_pids: PackedStringArray, ppl_tbl: Dictionary, db: WorldDB, gd: GameData,
	templates: RefCounted, pacing_ctx: Dictionary, abs_season: int, w_unit: float
) -> Dictionary:
	var m: int = hit_pids.size()
	if m <= 0 or pacing_ctx.is_empty() or not has_event_filter_npc_batch():
		return {}
	var places_tbl: Dictionary = db.table_view("places")
	var spy: int = int(gd.cultivation_rules().get("seasons_per_year", 4)) if gd != null else 4
	var npc_bidx := PackedInt32Array(); npc_bidx.resize(m)
	var npc_hw := PackedInt32Array(); npc_hw.resize(m)
	var npc_hs := PackedInt32Array(); npc_hs.resize(m)
	var bpacks: Array = []; bpacks.resize(m)
	var buckets: Array = []
	var bpack_to_idx: Dictionary = {}
	for hi in m:
		npc_bidx[hi] = -1; npc_hw[hi] = -1; npc_hs[hi] = -1
		var npc_v: Variant = ppl_tbl.get(hit_pids[hi])
		if not (npc_v is Dictionary): continue
		var npc_rec: Dictionary = npc_v as Dictionary
		var loc_v: Variant = npc_rec.get("location_id")
		var place_id: String = loc_v as String if loc_v is String else ("" if loc_v == null else str(loc_v))
		var pl_v: Variant = places_tbl.get(place_id) if place_id != "" else null
		var place: Dictionary = pl_v as Dictionary if pl_v is Dictionary else {}
		var sec_v: Variant = npc_rec.get("sect_id")
		var has_sect: bool = (not (sec_v as String).is_empty()) if sec_v is String else (sec_v != null and str(sec_v) != "")
		var realm_idx: int = int(npc_rec.get("realm_index", 0))
		var pt_v: Variant = place.get("type")
		var ptype: String = pt_v as String if pt_v is String else ("" if pt_v == null else str(pt_v))
		var pk_v: Variant = place.get("kind")
		var pkind: String = (
			pk_v as String if (pk_v is String and not (pk_v as String).is_empty())
			else _EventConditions.place_kind_of(place, gd)
		)
		var bpack: Dictionary = templates.call(&"npc_capable_bucket_meta", pkind, ptype, has_sect, realm_idx, true)
		var cand_meta: Array = bpack["items"] as Array
		bpacks[hi] = bpack
		if cand_meta.is_empty(): continue
		var bkey: String = "%s|%s|%d|%d" % [pkind, ptype, 1 if has_sect else 0, realm_idx]
		var bi_v: Variant = bpack_to_idx.get(bkey)
		var bi: int
		if bi_v == null:
			bi = buckets.size(); bpack_to_idx[bkey] = bi
			buckets.append(ensure_bpack_packed(bpack, cand_meta, gd))
		else:
			bi = int(bi_v)
		npc_bidx[hi] = bi
		var ck_m: int = int(bpack["_p_ck_mask"])
		if (ck_m & 1) != 0: npc_hw[hi] = 1 if _EventConditions.has_cast_field(npc_rec, "wants", gd) else 0
		if (ck_m & 2) != 0: npc_hs[hi] = 1 if _EventConditions.has_cast_field(npc_rec, "secret", gd) else 0
	var p_fw: Dictionary = pacing_ctx["fired_world"] as Dictionary
	var res: Dictionary = event_filter_npc_batch({
		"hit_pids": hit_pids, "people_tbl": ppl_tbl, "places_tbl": places_tbl, "spy": spy,
		"npc_bidx": npc_bidx, "npc_hw": npc_hw, "npc_hs": npc_hs,
		"buckets": buckets, "abs_season": abs_season, "w_unit": w_unit,
		"p_fw": p_fw, "p_fl": pacing_ctx["fired_life"] as Dictionary, "p_lf": pacing_ctx["last_fired"] as Dictionary,
	})
	if res.is_empty() or not res.has("offsets"):
		return {}
	res["bpacks"] = bpacks; res["fw_sz"] = p_fw.size()
	return res


static func _as_dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _as_arr(v: Variant) -> Array:
	return v as Array if v is Array else []


static func _row_scope_empty(d: Dictionary) -> bool:
	var sc: Variant = d.get("scope", null)
	return sc == null or (sc is Array and (sc as Array).is_empty())


static func _dict_touches_keys(v: Variant, keys: Dictionary) -> bool:
	if v == null: return false
	var js: String = JSON.stringify(v)
	for k in keys:
		if js.contains(str(k)): return true
	return false


static func _accum_plain_ctrl_rows(rows_v: Variant, key_field: String, out: PackedFloat64Array) -> bool:
	var hit: bool = false
	for r_v in _as_arr(rows_v):
		if not (r_v is Dictionary) or not _row_scope_empty(r_v as Dictionary): continue
		var rd: Dictionary = r_v as Dictionary
		var code: int = int(_CTRL_STAT_CODES.get(str(rd.get(key_field, "")), -1))
		if code >= 0 and float(rd.get("value", 0.0)) != 0.0:
			out[code] += float(rd.get("value", 0.0))
			hit = true
	return hit


static func _f_or_null(gd: GameData, reg: DataRegistry, key: String) -> Variant:
	return gd.file(key) if (reg != null and reg.has_file(key)) else null


## Builds (once per `GameData`, invalidated cleanly on unfrozen fixtures) static element-constituent,
## named-item, artifact-base, slot-safety, exact `EquipSlots.extra_limit`, and appraisal lookup tables
## for native `WorldSimCore` auction kernels.
static func _auction_gd_meta(gd: GameData) -> Dictionary:
	if gd == null: return {}
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	if _auc_gd_meta_id == gid and _auc_gd_meta_frozen and is_frz and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		return _auc_gd_meta
	var reg: DataRegistry = gd.registry
	var art_src: Variant = _f_or_null(gd, reg, "items_artifacts")
	var named_src: Variant = _f_or_null(gd, reg, "items_named")
	var attr_src: Variant = _f_or_null(gd, reg, "character_attributes")
	var realms_src: Variant = _f_or_null(gd, reg, "cultivation_realms")
	var cap_src: Variant = _f_or_null(gd, reg, "dao_do_capabilities")
	var el_src: Variant = _f_or_null(gd, reg, "character_elements")
	var lbl_src: Variant = _f_or_null(gd, reg, "character_stat_labels")
	var dd_map_src: Variant = _f_or_null(gd, reg, DaoDoTree.MAP_FILE)
	var fx_src: Variant = _f_or_null(gd, reg, "combat_effects")
	var tr_src: Variant = _f_or_null(gd, reg, NpcTraits.FILE)
	var sets_src: Variant = _f_or_null(gd, reg, "items_sets")
	var ce_src: Variant = _f_or_null(gd, reg, "character_edges")
	var form_src: Variant = _f_or_null(gd, reg, "crafting_formations")
	var pb_src: Variant = _f_or_null(gd, reg, ProvinceBuildings.FILE)
	var dm_src: Variant = _f_or_null(gd, reg, DaoDoMastery.DATA_FILE)
	var dao_src: Variant = _f_or_null(gd, reg, DaoWay.DATA_FILE)
	var econ_src: Variant = _f_or_null(gd, reg, "economy")
	var bt_src: Variant = _f_or_null(gd, reg, "creatures_linh_thu")
	var lt_src: Variant = _f_or_null(gd, reg, "creatures_linh_trung")
	var srcs: Array = [
		reg, art_src, named_src, attr_src, realms_src, cap_src, el_src, lbl_src, dd_map_src,
		fx_src, tr_src, sets_src, ce_src, form_src, pb_src, dm_src, dao_src, econ_src, bt_src, lt_src,
	]
	if _auc_gd_meta_id == gid and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) and _auc_gd_meta_srcs.size() == srcs.size():
		var same_all: bool = true
		for si in srcs.size():
			if not is_same(_auc_gd_meta_srcs[si], srcs[si]):
				same_all = false; break
		if same_all:
			_auc_gd_meta_frozen = is_frz
			return _auc_gd_meta
	var vc_map: Dictionary = {}
	var all_els: Dictionary = {}
	var lc_cfg: Variant = gd.attributes().get("linh_can", null)
	if lc_cfg is Dictionary and (lc_cfg as Dictionary).get("variant_parents", null) is Dictionary:
		for ek in ((lc_cfg as Dictionary)["variant_parents"] as Dictionary):
			all_els[str(ek)] = true
	for vdef in gd.variant_defs():
		if vdef is Dictionary and str((vdef as Dictionary).get("id", "")) != "":
			all_els[str((vdef as Dictionary)["id"])] = true
	if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
		var vc_f: Variant = gd.file("creatures_linh_thu").get("variant_constituents", null)
		if vc_f is Dictionary:
			for ek2 in vc_f as Dictionary:
				all_els[str(ek2)] = true
	for ek_s in all_els:
		var carr: Array = _MarketEval._variant_constituents(gd, str(ek_s))
		if not carr.is_empty():
			var psa := PackedStringArray()
			for c in carr:
				psa.append(str(c))
			vc_map[str(ek_s)] = psa

	var art_file: Dictionary = gd.artifacts_file()
	var named_cfg_v: Variant = art_file.get("named", null)
	var named_cfg: Dictionary = named_cfg_v as Dictionary if named_cfg_v is Dictionary else {}
	var n_rarity_off: int = int(named_cfg.get("rarity_offset", 1))
	var n_unique_min: int = int(named_cfg.get("unique_rarity_min", 5))
	var named_grades: Dictionary = {}
	var named_base: Dictionary = {}
	var named_scoped_tags: Dictionary = {}
	var named_set_id: Dictionary = {}
	var named_unique: Dictionary = {}
	for nd_v in gd.named_items():
		if not (nd_v is Dictionary):
			continue
		var nd: Dictionary = nd_v as Dictionary
		var nid: String = str(nd.get("id", ""))
		if nid == "":
			continue
		var n_grade: int = int(nd.get("grade", 0))
		named_grades[nid] = n_grade
		if bool(nd.get("unique", false)) or n_grade + n_rarity_off >= n_unique_min:
			named_unique[nid] = true
		var sid_n: String = _ItemSets.set_of(gd, nid)
		if sid_n != "":
			named_set_id[nid] = sid_n
		var bid: String = str(nd.get("base", ""))
		if bid != "":
			named_base[nid] = bid
		var stags := PackedStringArray()
		var mods_v: Variant = nd.get("modifiers", null)
		if mods_v is Array:
			for mv in mods_v as Array:
				if mv is Dictionary:
					var sc_v: Variant = (mv as Dictionary).get("scope", null)
					if sc_v is Array:
						for sv in sc_v as Array:
							var ss: String = str(sv).strip_edges().to_lower()
							if ss != "" and ss != "buff" and ss != "debuff":
								stags.append(ss)
		var fam: String = str(nd.get("family", "")).strip_edges().to_lower()
		if fam != "" and fam != "general":
			stags.append(fam)
		if not stags.is_empty():
			named_scoped_tags[nid] = stags

	var base_roles: Dictionary = {}
	var base_dmg_type: Dictionary = {}
	var base_values: Dictionary = {}
	var bases_v: Variant = art_file.get("bases", null)
	if bases_v is Array:
		for bd_v in bases_v as Array:
			if bd_v is Dictionary:
				var bd: Dictionary = bd_v as Dictionary
				var bid2: String = str(bd.get("id", ""))
				if bid2 == "":
					continue
				base_values[bid2] = float(bd.get("base_value", 1))
				var r_v: Variant = bd.get("roles", null)
				if r_v is Array and not (r_v as Array).is_empty():
					var r_psa := PackedStringArray()
					for rv in r_v as Array:
						r_psa.append(str(rv))
					base_roles[bid2] = r_psa
				var dt_s: String = str(bd.get("damage_type", "")).strip_edges().to_lower()
				if dt_s != "":
					base_dmg_type[bid2] = dt_s
	elif bases_v is Dictionary:
		for bid_k in bases_v as Dictionary:
			var bd2_v: Variant = (bases_v as Dictionary)[bid_k]
			if bd2_v is Dictionary:
				var bd2: Dictionary = bd2_v as Dictionary
				var bid2s: String = str(bid_k)
				base_values[bid2s] = float(bd2.get("base_value", 1))
				var r2_v: Variant = bd2.get("roles", null)
				if r2_v is Array and not (r2_v as Array).is_empty():
					var r2_psa := PackedStringArray()
					for rv2 in r2_v as Array:
						r2_psa.append(str(rv2))
					base_roles[bid2s] = r2_psa
				var dt2_s: String = str(bd2.get("damage_type", "")).strip_edges().to_lower()
				if dt2_s != "":
					base_dmg_type[bid2s] = dt2_s

	var bt_vc_map: Dictionary = {}
	var bt_cfg: Dictionary = (
		gd.file("creatures_linh_thu") if (gd.registry != null and gd.registry.has_file("creatures_linh_thu")) else {}
	)
	var bt_vc_raw: Variant = bt_cfg.get("variant_constituents", null)
	if bt_vc_raw is Dictionary:
		for bt_ek in bt_vc_raw as Dictionary:
			var bt_arr: Variant = (bt_vc_raw as Dictionary)[bt_ek]
			if bt_arr is Array:
				var bt_psa := PackedStringArray()
				for c_bt in bt_arr as Array:
					bt_psa.append(str(c_bt))
				bt_vc_map[str(bt_ek)] = bt_psa

	var eq_cfg: Dictionary = (
		art_file.get("equip", {}) as Dictionary if art_file.get("equip", null) is Dictionary else {}
	)
	var base_slots_d: Dictionary = (
		eq_cfg.get("base_slots", {}) as Dictionary if eq_cfg.get("base_slots", null) is Dictionary else {}
	)
	var base_slot_names := PackedStringArray()
	var base_slot_sizes: Dictionary = {}
	for sn in base_slots_d:
		var sn_s: String = str(sn)
		base_slot_names.append(sn_s)
		base_slot_sizes[sn_s] = int(base_slots_d.get(sn, 0))
	var slot_roles_raw: Dictionary = (
		eq_cfg.get("slot_roles", {}) as Dictionary if eq_cfg.get("slot_roles", null) is Dictionary else {}
	)
	var slot_roles: Dictionary = {}
	for sr_k in slot_roles_raw:
		var sr_v: Variant = slot_roles_raw[sr_k]
		if sr_v is Array:
			var sr_psa := PackedStringArray()
			for rv_s in sr_v as Array:
				sr_psa.append(str(rv_s))
			slot_roles[str(sr_k)] = sr_psa
	var base_slot_role_sets: Array = []
	base_slot_role_sets.resize(base_slot_names.size())
	for bsi in base_slot_names.size():
		var rset: Dictionary = {}
		var b_sr_v: Variant = slot_roles.get(base_slot_names[bsi], null)
		if b_sr_v is PackedStringArray:
			for role_s in b_sr_v as PackedStringArray:
				rset[role_s] = true
		base_slot_role_sets[bsi] = rset

	var attr_d: Dictionary = _as_dict(attr_src)
	var attr_lc: Dictionary = _as_dict(attr_d.get("linh_can", null))
	var derived: Dictionary = _as_dict(attr_d.get("derived", null))
	var el_d: Dictionary = _as_dict(el_src)
	var el_fx: Dictionary = _as_dict(el_d.get("element_effects", null))
	var realms_d: Dictionary = _as_dict(realms_src)
	var realms_arr: Array = _as_arr(realms_d.get("realms", null))
	var ladder_d: Dictionary = _as_dict(realms_d.get("ladder", null))
	var cap2_slots: int = 0; var cap2_tt_pct: float = 0.0; var cap3_slots: int = 0
	var cap16_extra_beasts: int = 2; var cap16_extra_colonies: int = 1
	for c_raw in _as_arr(_as_dict(cap_src).get("capabilities", null)):
		if not (c_raw is Dictionary): continue
		var cd: Dictionary = c_raw as Dictionary
		var cp: Dictionary = _as_dict(cd.get("params", null))
		match int(cd.get("id", -1)):
			2: cap2_slots = int(cp.get("slots", 0)); cap2_tt_pct = float(cp.get("than_thuc_pct", 0.0))
			3: cap3_slots = int(cp.get("slots", 0))
			16: cap16_extra_beasts = int(cp.get("extra_beasts", 2)); cap16_extra_colonies = int(cp.get("extra_colony_slots", 1))
	var realm_tt_mult := PackedFloat64Array(); realm_tt_mult.resize(realms_arr.size())
	for ri in realms_arr.size():
		realm_tt_mult[ri] = float(_as_dict(realms_arr[ri]).get("than_thuc_mult", 1.0))
	var vp_map: Dictionary = {}
	var vp_raw: Dictionary = _as_dict(attr_lc.get("variant_parents", null))
	for vk in vp_raw:
		if vp_raw[vk] is Array:
			var vp_psa := PackedStringArray()
			for pe_v in vp_raw[vk] as Array: vp_psa.append(str(pe_v))
			vp_map[str(vk)] = vp_psa

	var app_cfg: Dictionary = _as_dict(_as_dict(econ_src).get("appraisal", null))
	var sc_arr: Array = Array(app_cfg.get("storage_capacity_by_rarity", [150, 400, 1000, 2500, 6000, 15000]))
	var storage_caps_psa := PackedInt32Array(); storage_caps_psa.resize(sc_arr.size())
	for sci in sc_arr.size(): storage_caps_psa[sci] = int(sc_arr[sci])
	var lt_cfg: Dictionary = _as_dict(lt_src)
	_auc_cfg = {
		"base_cargo_cap": int(app_cfg.get("base_cargo_capacity", 30)),
		"storage_caps": storage_caps_psa,
		"max_beasts_base": int(bt_cfg.get("max_beasts_base", 1)),
		"than_hon_per_extra_beast": maxf(1.0, float(bt_cfg.get("than_hon_per_extra_beast", 40.0))),
		"colony_slots_base": int(lt_cfg.get("colony_slots_base", 1)),
		"colony_slots_per_skill_levels": maxi(1, int(lt_cfg.get("colony_slots_per_skill_levels", 3))),
		"cap16_extra_beasts": cap16_extra_beasts,
		"cap16_extra_colonies": cap16_extra_colonies,
	}

	var esr_arr: Array = _as_arr(eq_cfg.get("extra_slots_by_realm", null))
	if esr_arr.is_empty(): esr_arr = [2, 3, 4, 5, 6]
	var extra_slots_by_realm := PackedInt32Array(); extra_slots_by_realm.resize(esr_arr.size())
	for eri in esr_arr.size(): extra_slots_by_realm[eri] = int(esr_arr[eri])

	var slot_effects: Dictionary = {}; var ctrl_effects: Dictionary = {}
	var fx_lib: Dictionary = _as_dict(_as_dict(fx_src).get("effects", null))
	for ek_fx in fx_lib:
		var ed: Dictionary = _as_dict(fx_lib[ek_fx])
		if ed.is_empty() or ed.get("not_run", false): continue
		var ekey: String = str(ek_fx)
		for ln_v in _as_arr(ed.get("lines", null)):
			if ln_v is Dictionary:
				var ld: Dictionary = ln_v as Dictionary; var lk: String = str(ld.get("key", ""))
				if _SLOT_STAT_KEYS.has(lk): slot_effects[ekey] = true
				if _CTRL_STAT_CODES.has(lk) and _row_scope_empty(ld): ctrl_effects[ekey] = true
		for sfe_v in _as_arr(ed.get("sheet_from", null)):
			if sfe_v is Dictionary:
				var sfk: String = str((sfe_v as Dictionary).get("key", ""))
				if _SLOT_STAT_KEYS.has(sfk): slot_effects[ekey] = true
				if _CTRL_STAT_CODES.has(sfk): ctrl_effects[ekey] = true

	var tree_slot_nodes: Dictionary = {}; var tree_effect_nodes: Dictionary = {}
	var tree_ctrl_nodes: Dictionary = {}; var tree_ctrl_effect_nodes: Dictionary = {}
	for n_v in _as_arr(_as_dict(dd_map_src).get("nodes", null)):
		if not (n_v is Dictionary): continue
		var nd_t: Dictionary = n_v as Dictionary; var tid: int = int(nd_t.get("id", -1))
		var eff_s: String = str(nd_t.get("effect", ""))
		if eff_s != "":
			tree_effect_nodes[tid] = eff_s
			var ef_short: String = eff_s.split(" (")[0] if eff_s.contains(" (") else eff_s
			if slot_effects.has(ef_short): tree_slot_nodes[tid] = true
			if ctrl_effects.has(ef_short): tree_ctrl_effect_nodes[tid] = true
		var mods_a: Array = _as_arr(nd_t.get("mods", null))
		if mods_a.is_empty(): continue
		var parts: PackedStringArray = str(nd_t.get("area", "exact")).split(":")
		var ak: int = 1 if parts[0] == "el" else (2 if parts[0] == "var" else (3 if parts[0] == "border" else (4 if parts[0] == "chaos" else 0)))
		var ctrl_entry: Array = [ak, parts[1] if parts.size() >= 2 else "", parts[2] if parts.size() >= 3 else ""]
		for m_v in mods_a:
			if not (m_v is Dictionary) or not _row_scope_empty(m_v as Dictionary): continue
			var md: Dictionary = m_v as Dictionary; var st_m: String = str(md.get("stat", ""))
			if _SLOT_STAT_KEYS.has(st_m): tree_slot_nodes[tid] = true
			var code_m: int = int(_CTRL_STAT_CODES.get(st_m, -1))
			if code_m >= 0: ctrl_entry.append(code_m); ctrl_entry.append(float(md.get("value", 0.0)))
		if ctrl_entry.size() >= 5: tree_ctrl_nodes[tid] = ctrl_entry

	var trait_slot_ids: Dictionary = {}; var trait_ctrl_mods: Dictionary = {}
	var tr_d: Dictionary = _as_dict(tr_src)
	for tk_kind in NpcTraits.ALL_KINDS:
		var is_tal: bool = tk_kind == "talent"
		for tr_v in _as_arr(tr_d.get(tk_kind, null)):
			if not (tr_v is Dictionary): continue
			var tr_rec: Dictionary = tr_v as Dictionary; var tr_id: String = str(tr_rec.get("id", ""))
			if tr_id == "": continue
			if _dict_touches_keys(tr_rec, _SLOT_STAT_KEYS): trait_slot_ids[tr_id] = true
			if is_tal:
				var tiers_tr: Array = _as_arr(tr_rec.get("tiers", null))
				var t_vecs: Array = []; var any_tal_ctrl: bool = false
				for td_v in tiers_tr:
					var tvec := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
					var td_t: Dictionary = _as_dict(td_v)
					var tal_adds: Dictionary = _as_dict(td_t.get("talent", null))
					for sk_t in tal_adds:
						var sc_t: int = int(_CTRL_STAT_CODES.get(str(sk_t), -1))
						if sc_t >= 0 and float(tal_adds[sk_t]) != 0.0:
							tvec[sc_t] += float(tal_adds[sk_t]); any_tal_ctrl = true
					if _accum_plain_ctrl_rows(td_t.get("rows", null), "stat", tvec): any_tal_ctrl = true
					t_vecs.append(tvec)
				if any_tal_ctrl:
					trait_ctrl_mods["talent:%s:0" % tr_id] = t_vecs[0]
					trait_ctrl_mods["talent:%s" % tr_id] = t_vecs[t_vecs.size() - 1]
					for ti_t in t_vecs.size(): trait_ctrl_mods["talent:%s:%d" % [tr_id, ti_t + 1]] = t_vecs[ti_t]
			else:
				var pvec := PackedFloat64Array([0.0, 0.0, 0.0, 0.0]); var hit_p: bool = false
				for gk in ["boon", "cost", "rows"]:
					if _accum_plain_ctrl_rows(tr_rec.get(gk, null), "stat", pvec): hit_p = true
				if hit_p: trait_ctrl_mods[tr_id] = pvec

	var any_variant_slot: bool = _dict_touches_keys(el_d.get("variants", null), _SLOT_STAT_KEYS)
	var any_variant_ctrl: bool = _dict_touches_keys(el_d.get("variants", null), _CTRL_STAT_CODES)
	var ve_d: Dictionary = _as_dict(el_d.get("variant_effects", null))
	for vk_e in ve_d:
		for vl_v in _as_arr(ve_d[vk_e]):
			if vl_v is Dictionary:
				var vs_e: String = str((vl_v as Dictionary).get("stat", ""))
				if _SLOT_STAT_KEYS.has(vs_e): any_variant_slot = true
				if _CTRL_STAT_CODES.has(vs_e): any_variant_ctrl = true
	var ce_d: Dictionary = _as_dict(ce_src)
	var any_perk_slot: bool = _dict_touches_keys(ce_d.get("perks", null), _SLOT_STAT_KEYS)
	var any_perk_ctrl: bool = _dict_touches_keys(ce_d.get("perks", null), _CTRL_STAT_CODES)
	var any_edge_slot: bool = _dict_touches_keys(ce_d.get("protagonist", null), _SLOT_STAT_KEYS)
	var any_edge_ctrl: bool = _dict_touches_keys(ce_d.get("protagonist", null), _CTRL_STAT_CODES)
	var any_set_slot: bool = false; var any_set_ctrl: bool = false
	for s_v in _as_arr(_as_dict(sets_src).get("sets", null)):
		for b_v in _as_arr(_as_dict(s_v).get("bonuses", null)):
			for lm_v in _as_arr(_as_dict(b_v).get("modifiers", null)):
				if lm_v is Dictionary and _row_scope_empty(lm_v as Dictionary):
					var lk_s: String = str((lm_v as Dictionary).get("key", ""))
					if _SLOT_STAT_KEYS.has(lk_s): any_set_slot = true
					if _CTRL_STAT_CODES.has(lk_s): any_set_ctrl = true
	var form_d: Dictionary = _as_dict(form_src)
	var any_formation_slot: bool = _dict_touches_keys(form_d.get("formations", null), _SLOT_STAT_KEYS)
	var any_formation_ctrl: bool = _dict_touches_keys(form_d.get("formations", null), _CTRL_STAT_CODES)
	var any_hall_slot: bool = false; var any_hall_ctrl: bool = false
	var pb_kinds: Dictionary = _as_dict(_as_dict(pb_src).get("kinds", null))
	for hk in pb_kinds:
		var kd_h: Dictionary = _as_dict(pb_kinds[hk])
		for hf in ["member_stats", "seat_stats"]:
			for sk_h in _as_dict(kd_h.get(hf, null)):
				if _SLOT_STAT_KEYS.has(str(sk_h)): any_hall_slot = true
				if _CTRL_STAT_CODES.has(str(sk_h)): any_hall_ctrl = true
	var any_mastery_ctrl: bool = false
	var dm_groups: Dictionary = _as_dict(_as_dict(dm_src).get("groups", null))
	for gk_m in dm_groups:
		for opt_v in _as_arr(_as_dict(dm_groups[gk_m]).get("options", null)):
			if not (opt_v is Dictionary): continue
			var od_m: Dictionary = opt_v as Dictionary; var ef_m: String = str(od_m.get("effect", ""))
			if ef_m != "" and ctrl_effects.has(ef_m.split(" (")[0] if ef_m.contains(" (") else ef_m): any_mastery_ctrl = true
			for om_r in _as_arr(od_m.get("mods", null)):
				if om_r is Dictionary and _row_scope_empty(om_r as Dictionary) and _CTRL_STAT_CODES.has(str((om_r as Dictionary).get("stat", ""))):
					any_mastery_ctrl = true
	var any_way_ctrl: bool = _dict_touches_keys(dao_src, _CTRL_STAT_CODES)
	# Guard against world_sim_core.cpp checking npc_traits.keys() instead of NpcTraits.held(npc) if ever populated.
	var slot_safe_ok: bool = trait_slot_ids.is_empty()
	var has_exact_extra_cfg: bool = slot_safe_ok and not realm_tt_mult.is_empty()
	var tier_value_scale := PackedFloat64Array()
	var tiers_v: Variant = art_file.get("tiers", null)
	if tiers_v is Array:
		var tiers_a: Array = tiers_v as Array
		tier_value_scale.resize(tiers_a.size())
		for ti in tiers_a.size():
			var tv: Variant = tiers_a[ti]
			tier_value_scale[ti] = float((tv as Dictionary).get("value_scale", 1.0)) if tv is Dictionary else 1.0
	var grade_value_mult := PackedFloat64Array()
	var grades_v: Variant = art_file.get("grades", null)
	if grades_v is Array:
		var grades_a: Array = grades_v as Array
		grade_value_mult.resize(grades_a.size())
		for gi in grades_a.size():
			var gv: Variant = grades_a[gi]
			grade_value_mult[gi] = float((gv as Dictionary).get("value_mult", 1.0)) if gv is Dictionary else 1.0
	var tier2_class_mult := PackedFloat64Array([1.0, 1.2, 1.45])
	for ci in 3:
		tier2_class_mult[ci] = _MarketEval._MarketAppraisal._class_mult(app_cfg, ci)
	var set_piece_bonus: float = float(app_cfg.get("set_piece_bonus", 0.15))

	_auc_gd_meta_id = gid
	_auc_gd_meta_frozen = is_frz
	_auc_gd_meta_srcs = srcs
	_auc_gd_meta = {
		"variant_constituents": vc_map,
		"bt_variant_constituents": bt_vc_map,
		"variant_parents": vp_map,
		"named_grades": named_grades,
		"named_base": named_base,
		"named_scoped_tags": named_scoped_tags,
		"named_set_id": named_set_id,
		"named_unique": named_unique,
		"base_roles": base_roles,
		"base_dmg_type": base_dmg_type,
		"base_values": base_values,
		"tier_value_scale": tier_value_scale,
		"grade_value_mult": grade_value_mult,
		"tier2_class_mult": tier2_class_mult,
		"set_piece_bonus": set_piece_bonus,
		"base_slot_names": base_slot_names,
		"base_slot_sizes": base_slot_sizes,
		"slot_roles": slot_roles,
		"base_slot_role_sets": base_slot_role_sets,
		"extra_slots_by_realm": extra_slots_by_realm if slot_safe_ok else PackedInt32Array(),
		"tree_slot_nodes": tree_slot_nodes,
		"tree_effect_nodes": tree_effect_nodes,
		"tree_ctrl_nodes": tree_ctrl_nodes,
		"tree_ctrl_effect_nodes": tree_ctrl_effect_nodes,
		"effects_loaded": true,
		"trait_slot_ids": trait_slot_ids,
		"trait_ctrl_mods": trait_ctrl_mods,
		"any_variant_slot": any_variant_slot,
		"any_perk_slot": any_perk_slot,
		"any_edge_slot": any_edge_slot,
		"any_set_slot": any_set_slot,
		"any_formation_slot": any_formation_slot,
		"any_hall_slot": any_hall_slot,
		"any_variant_ctrl": any_variant_ctrl,
		"any_perk_ctrl": any_perk_ctrl,
		"any_edge_ctrl": any_edge_ctrl,
		"any_set_ctrl": any_set_ctrl,
		"any_formation_ctrl": any_formation_ctrl,
		"any_hall_ctrl": any_hall_ctrl,
		"any_mastery_ctrl": any_mastery_ctrl,
		"any_way_ctrl": any_way_ctrl,
		"has_slot_safety_meta": slot_safe_ok,
		"has_exact_extra_cfg": has_exact_extra_cfg,
		"sense_ref_talent": float(eq_cfg.get("sense_ref_talent", 45.0)),
		"artifact_slot_sense_step": float(eq_cfg.get("artifact_slot_sense_step", 1.75)),
		"than_thuc_per_than_hon": float(derived.get("than_thuc_per_than_hon", 1.0)),
		"stage_power_step": float(ladder_d.get("stage_power_step", 0.0)),
		"realm_tt_mult": realm_tt_mult,
		"t_min": float(derived.get("effective_talent_min", 1.0)),
		"t_max": float(derived.get("effective_talent_max", 150.0)),
		"cap2_slots": cap2_slots,
		"cap2_than_thuc_pct": cap2_tt_pct,
		"cap3_slots": cap3_slots,
		"unit_than_hon": 1.0 / gd.stat_precision("than_hon"),
		"unit_than_thuc_pct": 1.0 / gd.stat_precision("than_thuc_pct"),
		"unit_artifact_slots": 1.0 / gd.stat_precision("artifact_slots"),
		"tree_scale_base": float(el_fx.get("tree_scale_base", 0.5)),
		"absent_element_tree_scale": float(el_fx.get("absent_element_tree_scale", 0.5)),
	}
	return _auc_gd_meta


## Native C++17 non-artifact bidder pre-filter, Stage-1/2B appraisal, collector/heir check, and top-K
## finalist selection for `MarketAuctionsBidding.select_lot_finalists` (all 10 non-artifact kinds).
## Returns sorted top-K finalist `Array` (or full native `Dictionary` when [param return_raw] is true),
## or `null` to fall through to GDScript.
static func auction_filter_non_artifact_bidders(
	gd: GameData, db: WorldDB, kind: String, item: Dictionary, affordable: Array,
	already_sorted: bool, k_max: int, reserve: int, v_app: int, lot_max_v_npc: int, v_base_hi: int,
	fodder_base: float, collector_bonus: float, upgrade_cap: float, eval_half: float, prov_cap: float,
	is_prov_clamped: bool, is_max_uses: bool, non_upgrade_can_pass: bool, accept_refiner: bool,
	consignor_sect_id: String, disc_min_r: int, disc_max_r: int, pb_v_by_realm: PackedInt32Array,
	item_tags: Array[String], npc_tags_cache: Variant, is_great_seat: bool = false, return_raw: bool = false,
	diag_g_eval_by_nid: Variant = null
) -> Variant:
	if not _NATIVE_AUCTION_KINDS.has(kind) or gd == null or db == null or not db.is_tie_index_ready():
		return null
	var owner_ix_ready: bool = db.is_owner_index_ready()
	if kind == "storage" and not owner_ix_ready:
		return null
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"auction_filter_non_artifact_bidders"):
		return null
	var gd_meta: Dictionary = _auction_gd_meta(gd)

	var is_pb: bool = bool(item.get("is_phu_bao", false))
	var item_el: String = ""
	var cp_names := PackedStringArray()
	var cp_tier: int = 0
	var cp_tech_id: String = ""
	var cp_kind: String = "main"
	var bp_tpl: String = ""
	var bp_grade: int = 0
	var bp_req_lv: int = 0
	var bp_req_t: int = 0
	var tp_pat_key: String = ""
	var tp_is_pb: bool = false
	var tp_min_r: int = 0
	var tp_min_l: int = 0
	var tp_tdef_empty: bool = false
	var tp_rarity: int = 2
	var pb_tier: int = 0
	var pb_charges: int = 0
	var pb_max_charges: int = 3
	var pill_tpl: String = ""
	var pill_max_u: int = 0
	var pill_eff_is_dict: bool = false
	var tr_tpl: String = ""
	var tr_max_u: int = 0

	if kind == "cong_phap":
		for el_v in Array(item.get("names", [])):
			cp_names.append(str(el_v))
		cp_tier = int(item.get("tier", 0))
		cp_tech_id = str(item.get("tech_id", ""))
		cp_kind = str(item.get("tech_kind", "main"))
	else:
		item_el = str(item.get("sealed_element", item.get("element", ""))) if is_pb else str(item.get("element", ""))
		if not is_pb and item_el == "":
			if kind == "artifact_blueprint":
				item_el = str(gd.named_item(str(item.get("template", ""))).get("element", ""))
			elif kind == "talisman_pattern" and not bool(item.get("is_phu_bao_pattern", false)):
				item_el = str(Talismans.def_of(gd, str(item.get("template_id", item.get("template", "")))).get("element", ""))
		match kind:
			"artifact_blueprint":
				bp_tpl = str(item.get("template", ""))
				bp_grade = int(item.get("grade", 0))
				var req_bp: Array = _MarketEval._refining_bp_req(gd, bp_grade)
				bp_req_lv = int(req_bp[0])
				bp_req_t = int(req_bp[1])
			"talisman_pattern":
				var tid_p: String = str(item.get("template_id", item.get("template", "")))
				tp_is_pb = bool(item.get("is_phu_bao_pattern", false))
				var th_p: int = int(item.get("tier_hint", 2))
				tp_pat_key = tid_p if tid_p != "" else ("phu_bao_t%d" % th_p if tp_is_pb else "")
				tp_rarity = ItemRarity.of(gd, item)
				if tp_is_pb:
					var req_tp: Array = _MarketEval._talisman_pb_req(gd, th_p)
					tp_min_r = int(req_tp[0])
					tp_min_l = int(req_tp[1])
				else:
					var tdef_p: Dictionary = Talismans.def_of(gd, tid_p)
					tp_tdef_empty = tdef_p.is_empty()
					tp_min_l = int(tdef_p.get("min_level", 0)) if not tp_tdef_empty else 0
			"talisman":
				pb_tier = int(item.get("tier", 0))
				pb_charges = int(item.get("charges", 0))
				pb_max_charges = maxi(1, int(item.get("max_charges", 3)))
			"pill":
				pill_tpl = str(item.get("template", ""))
				if is_max_uses:
					var eff_p: Variant = gd.recipe(pill_tpl).get("effect", {})
					pill_eff_is_dict = eff_p is Dictionary
					pill_max_u = int((eff_p as Dictionary).get("max_uses", 0)) if pill_eff_is_dict else 0
			"treasure":
				tr_tpl = str(item.get("template", ""))
				var tr_eff: Variant = gd.treasure(tr_tpl).get("effect", null)
				if tr_eff is Dictionary and (tr_eff as Dictionary).has("max_uses"):
					tr_max_u = int((tr_eff as Dictionary).get("max_uses", 0))

	var tags_psa := PackedStringArray(item_tags)
	var params := {
		"kind": kind,
		"affordable": affordable,
		"already_sorted": already_sorted,
		"tie_ix_ready": true,
		"k_max": k_max,
		"reserve": reserve,
		"v_app": v_app,
		"lot_max_v_npc": lot_max_v_npc,
		"v_base_hi": v_base_hi,
		"fodder_base": fodder_base,
		"collector_bonus": collector_bonus,
		"upgrade_cap": upgrade_cap,
		"eval_half": eval_half,
		"prov_cap": prov_cap,
		"is_prov_clamped": is_prov_clamped,
		"is_max_uses": is_max_uses,
		"non_upgrade_can_pass": non_upgrade_can_pass,
		"npc_trade_banned": Market.is_npc_trade_banned(item),
		"accept_refiner": accept_refiner,
		"consignor_sect_id": consignor_sect_id,
		"disc_min_r": disc_min_r,
		"disc_max_r": disc_max_r,
		"pb_v_by_realm": pb_v_by_realm,
		"item_tags": tags_psa,
		"item_el": item_el,
		"cp_names": cp_names,
		"cp_tier": cp_tier,
		"cp_tech_id": cp_tech_id,
		"cp_kind": cp_kind,
		"bp_tpl": bp_tpl,
		"bp_grade": bp_grade,
		"bp_req_lv": bp_req_lv,
		"bp_req_t": bp_req_t,
		"tp_pat_key": tp_pat_key,
		"tp_is_pb": tp_is_pb,
		"tp_min_r": tp_min_r,
		"tp_min_l": tp_min_l,
		"tp_tdef_empty": tp_tdef_empty,
		"tp_rarity": tp_rarity,
		"pb_is_pb": is_pb,
		"pb_tier": pb_tier,
		"pb_charges": pb_charges,
		"pb_max_charges": pb_max_charges,
		"pill_tpl": pill_tpl,
		"pill_max_u": pill_max_u,
		"pill_eff_is_dict": pill_eff_is_dict,
		"tr_tpl": tr_tpl,
		"tr_max_u": tr_max_u,
		"tie_index": db.tie_index_view(),
		"ties_tbl": db.table_view("ties"),
		"people_tbl": db.table_view("people"),
		"items_tbl": db.table_view("items"),
		"npc_tags_cache": npc_tags_cache,
		"gd_meta": gd_meta,
		"is_great_seat": is_great_seat,
		"owner_ix_ready": owner_ix_ready,
	}
	if kind == "storage":
		params["owner_index"] = db.owner_index_view()
		params["npc_storage_cap_cache"] = {}
		params["storage_cap"] = _MarketEval._storage_capacity_of(gd, item)
		params["base_cargo_cap"] = int(_auc_cfg["base_cargo_cap"])
		params["storage_caps"] = _auc_cfg["storage_caps"] as PackedInt32Array
	elif kind == "beast_egg" or kind == "insect_brood":
		var raw_ctags: Array = Array(item.get("tags", []))
		var comp_tags := PackedStringArray()
		comp_tags.resize(raw_ctags.size())
		for cti in raw_ctags.size():
			comp_tags[cti] = str(raw_ctags[cti])
		params["egg_realm"] = int(item.get("realm_index", 0))
		params["egg_rarity"] = int(item.get("rarity", 1))
		params["brood_tier"] = int(item.get("tier", 0))
		params["brood_species_id"] = str(item.get("species_id", ""))
		params["comp_item_tags"] = comp_tags
		params["max_beasts_base"] = int(_auc_cfg["max_beasts_base"])
		params["than_hon_per_extra_beast"] = float(_auc_cfg["than_hon_per_extra_beast"])
		params["colony_slots_base"] = int(_auc_cfg["colony_slots_base"])
		params["colony_slots_per_skill_levels"] = int(_auc_cfg["colony_slots_per_skill_levels"])
		params["cap16_extra_beasts"] = int(_auc_cfg["cap16_extra_beasts"])
		params["cap16_extra_colonies"] = int(_auc_cfg["cap16_extra_colonies"])
	elif kind == "diagram_manual":
		var raw_did: String = str(item.get("diagram_id", ""))
		var d_rec: Dictionary = _MarketEval._diagram_record_of(gd, raw_did)
		if not d_rec.is_empty():
			params["diag_id"] = raw_did
			params["diag_realm_min"] = int(d_rec.get("realm_min", 0))
			params["diag_skill_min"] = int(d_rec.get("skill_min", 0))
			if diag_g_eval_by_nid is Dictionary and not (diag_g_eval_by_nid as Dictionary).is_empty():
				params["diag_g_eval_by_nid"] = diag_g_eval_by_nid
	var res: Variant = core.call(&"auction_filter_non_artifact_bidders", params)
	if res is Dictionary and bool((res as Dictionary).get("ok", false)):
		var rd: Dictionary = res as Dictionary
		if return_raw:
			return rd
		return null if bool(rd.get("partial", false)) else (rd["entries"] as Array)
	return null


## Native C++17 Stage-1 artifact bidder filter, sort, and fast free-base-slot check for
## `MarketAuctionsBidding.select_stage2a_finalists`. Returns result `Dictionary` on hit, or `null`
## to fall through to GDScript.
static func auction_filter_artifact_stage1(
	gd: GameData, db: WorldDB, item: Dictionary, item_tags: Array, affordable: Array,
	k_max: int, require_tier: bool, require_nonneg_fit: bool, check_slots: bool, npc_tags_cache: Variant
) -> Variant:
	if gd == null or db == null or item.is_empty():
		return null
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"auction_filter_artifact_stage1"):
		return null
	var item_named_id: String = str(item.get("named", ""))
	var item_set_id: String = _ItemSets.set_of(gd, item_named_id) if item_named_id != "" else ""
	var owner_ix_ready: bool = db.is_owner_index_ready()
	if item_set_id != "" and not owner_ix_ready:
		return null
	var is_pb: bool = bool(item.get("is_phu_bao", false))
	var item_el: String = str(item.get("sealed_element", item.get("element", ""))) if is_pb else str(item.get("element", ""))
	var roles_v: Variant = item.get("roles", null)
	var roles_arr: Array = (
		roles_v as Array if roles_v is Array else Array(gd.artifact_base(str(item.get("base", ""))).get("roles", []))
	)
	var item_roles := PackedStringArray()
	item_roles.resize(roles_arr.size())
	for ri in roles_arr.size():
		item_roles[ri] = str(roles_arr[ri])
	var tags_psa := PackedStringArray()
	tags_psa.resize(item_tags.size())
	for ti in item_tags.size():
		tags_psa[ti] = str(item_tags[ti])
	var params := {
		"affordable": affordable,
		"k_max": k_max,
		"item_tier": int(item.get("tier", 0)),
		"item_grade": int(item.get("grade", 0)),
		"item_id": str(item.get("id", "")),
		"item_el": item_el,
		"item_named_id": item_named_id,
		"item_unique": _MarketEval._is_item_unique(gd, item),
		"item_set_id": item_set_id,
		"item_tags": tags_psa,
		"item_roles": item_roles,
		"npc_trade_banned": Market.is_npc_trade_banned(item),
		"require_tier": require_tier,
		"require_nonneg_fit": require_nonneg_fit,
		"check_slots": check_slots,
		"owner_ix_ready": owner_ix_ready,
		"owner_index": db.owner_index_view() if (owner_ix_ready and item_set_id != "") else {},
		"items_tbl": db.table_view("items"),
		"people_tbl": db.table_view("people"),
		"npc_tags_cache": npc_tags_cache,
		"gd_meta": _auction_gd_meta(gd),
	}
	var res: Variant = core.call(&"auction_filter_artifact_stage1", params)
	if res is Dictionary and bool((res as Dictionary).get("ok", false)):
		return res as Dictionary
	return null


## Native C++17 Special Cast relational lull-breaker & launch candidate scan (with bit-exact GDScript fallback).
## Returns `{ok, remaining_launch, rel_pids, rel_kinds, rel_partners, rel_in_arc, blocked_proteges_by_master}`.
static func milestone_scan_lull_and_launch(
	db: WorldDB, to_launch: Array[String], people_tbl: Dictionary, sects_tbl: Dictionary,
	active_arc_pids: Dictionary, chosen_kinds: Dictionary, season_abs: int,
	compute_blocked_proteges: bool, use_bucket_cache: bool, cast_ll_cache: Dictionary
) -> Dictionary:
	var core: RefCounted = WorldSimBackend.get_core()
	if core != null and core.has_method(&"milestone_scan_lull_and_launch"):
		var has_tie_ix: bool = db.is_tie_index_ready()
		var has_inh_ix: bool = db.is_inheritance_index_ready()
		var res: Variant = core.call(&"milestone_scan_lull_and_launch", {
			"to_launch": PackedStringArray(to_launch),
			"people_tbl": people_tbl,
			"sects_tbl": sects_tbl,
			"active_arc_pids": active_arc_pids,
			"chosen_kinds": chosen_kinds,
			"has_tie_index": has_tie_ix,
			"tie_index": db.tie_index_view() if has_tie_ix else {},
			"ties_tbl": db.table_view("ties") if has_tie_ix else {},
			"has_inh_index": has_inh_ix,
			"inh_by_sect": db.inheritance_by_sect_view() if has_inh_ix else {},
			"season_abs": season_abs,
			"compute_blocked_proteges": compute_blocked_proteges,
		})
		if res is Dictionary and bool((res as Dictionary).get("ok", false)):
			return res as Dictionary
	return _milestone_scan_lull_and_launch_gd(
		to_launch, people_tbl, active_arc_pids, chosen_kinds, season_abs, use_bucket_cache, cast_ll_cache
	)


static func _is_special_cast_gd(p: Dictionary) -> bool:
	if bool(p.get("is_special_cast", false)) or bool(p.get("fixed", false)):
		return true
	var ck_v: Variant = p.get("cast_key", "")
	return ck_v is String and not (ck_v as String).strip_edges().is_empty()


static func _cast_quiet_seasons_gd(p: Dictionary, pid: String, season_abs: int, use_cache: bool, ll_cache: Dictionary) -> int:
	var ll_v: Variant = p.get("life_ledger", null)
	var has_ll: bool = ll_v is Array and not (ll_v as Array).is_empty()
	var ll_n: int = (ll_v as Array).size() if has_ll else 0
	var ll_t: Variant = (ll_v as Array)[ll_n - 1] if has_ll else null
	var ll_h: Variant = (ll_v as Array)[0] if has_ll else null
	if use_cache:
		var cv: Variant = ll_cache.get(pid, null)
		if cv is Array:
			var ce: Array = cv as Array
			if is_same(ce[0], ll_v) and int(ce[1]) == ll_n and is_same(ce[2], ll_t) and is_same(ce[3], ll_h):
				return maxi(0, season_abs - int(ce[4]))
	var last_s: int = maxi(4800, int(p.get("born_year", 1200)) * 4)
	if has_ll:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary and _QUIET_RESET_LEDGER_KINDS.has(str((raw_e as Dictionary).get("kind", ""))):
				var es: int = int((raw_e as Dictionary).get("y", 0)) * 4 + int((raw_e as Dictionary).get("sn", 0))
				if es > last_s:
					last_s = es
	if use_cache:
		ll_cache[pid] = [ll_v, ll_n, ll_t, ll_h, last_s]
	return maxi(0, season_abs - last_s)


static func _has_mem_kind_gd(p: Dictionary, want_a: String, want_b: String = "") -> bool:
	var mems_v: Variant = p.get("memories", null)
	if not (mems_v is Array):
		return false
	for raw_m in mems_v as Array:
		if raw_m is Dictionary:
			var mk: String = str((raw_m as Dictionary).get("kind", "")).strip_edges().to_lower()
			if mk == want_a or (want_b != "" and mk == want_b):
				return true
	return false


static func _milestone_scan_lull_and_launch_gd(
	to_launch: Array[String], people_tbl: Dictionary, active_arc_pids: Dictionary,
	chosen_kinds: Dictionary, season_abs: int, use_bucket_cache: bool, cast_ll_cache: Dictionary
) -> Dictionary:
	var has_active_arcs: bool = not active_arc_pids.is_empty()
	var remaining := PackedStringArray()
	var rel_pids := PackedStringArray()
	var rel_kinds := PackedStringArray()
	var rel_partners := PackedStringArray()
	var rel_in_arc := PackedByteArray()
	var rel_rng := RandomNumberGenerator.new()
	for lpid_r in to_launch:
		var lp_v: Variant = people_tbl.get(lpid_r, null)
		if not (lp_v is Dictionary):
			remaining.append(lpid_r); continue
		var lp: Dictionary = lp_v as Dictionary
		if not _is_special_cast_gd(lp):
			remaining.append(lpid_r); continue
		var ag_lv: Variant = lp.get("agent", null)
		var in_arc_l: bool = (has_active_arcs and active_arc_pids.has(lpid_r)) or (ag_lv is Dictionary and str((ag_lv as Dictionary).get("arc_id", "")) != "")
		var ck_rel: String = str(chosen_kinds.get(lpid_r, ""))
		var is_generic_solo: bool = ck_rel == "" or ck_rel == "seclusion_trial" or ck_rel == "pilgrimage_holy_peak" or ck_rel == "alchemy_grand_concoction" or ck_rel == "ruin_pilgrimage"
		var want_rel: bool = false
		if in_arc_l or is_generic_solo:
			var quiet_sc_l: int = _cast_quiet_seasons_gd(lp, lpid_r, season_abs, use_bucket_cache, cast_ll_cache)
			if in_arc_l and quiet_sc_l >= 72:
				want_rel = true
			elif not in_arc_l and is_generic_solo:
				var keep_for_distinct: bool = quiet_sc_l < 72 and (
					(ck_rel == "ruin_pilgrimage" and not _has_mem_kind_gd(lp, "ruin_pilgrimage"))
					or (ck_rel == "seclusion_trial" and not _has_mem_kind_gd(lp, "seclusion_insight", "tribulation_scar"))
					or (ck_rel == "alchemy_grand_concoction" and not _has_mem_kind_gd(lp, "alchemy_mastery"))
					or (ck_rel == "pilgrimage_holy_peak" and not _has_mem_kind_gd(lp, "holy_pilgrimage"))
				)
				if not keep_for_distinct:
					rel_rng.seed = RngUtils.stable_hash("rel_lull_gate:" + lpid_r + ":" + str(season_abs))
					want_rel = rel_rng.randf() < (0.85 if quiet_sc_l >= 56 else 0.72)
		if want_rel:
			rel_pids.append(lpid_r)
			rel_kinds.append("__need_gd_fallback__")
			rel_partners.append("")
			rel_in_arc.append(1 if in_arc_l else 0)
			continue
		if in_arc_l:
			continue
		remaining.append(lpid_r)
	return {
		"ok": true,
		"remaining_launch": remaining,
		"rel_pids": rel_pids,
		"rel_kinds": rel_kinds,
		"rel_partners": rel_partners,
		"rel_in_arc": rel_in_arc,
		"blocked_proteges_by_master": {},
		"gd_fallback": true,
	}


## Streaming C++17 canonical SHA-256 matching [method GameSession.compute_dict_state_hash].
## Returns `""` when native kernel is unavailable or GDScript fallback is forced.
static func canonical_sha256(v: Variant, strip_top_frontend: bool = false) -> String:
	var core: RefCounted = WorldSimBackend.get_core()
	if core == null or not core.has_method(&"canonical_sha256"):
		return ""
	var res: Variant = core.call(&"canonical_sha256", v, strip_top_frontend)
	return res as String if res is String else ""


const _HOUSE_CATS_FAST: Array[String] = [
	"artifact",
	"phu_bao",
	"artifact_blueprint",
	"diagram_manual",
	"talisman_pattern",
	"storage",
	"beast_egg",
	"insect_brood",
	"treasure",
]
const _PB_ELEMS_FAST: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]


## Spawns a House lot item using pre-fetched [param gv_specs] and auction [param cfg] to avoid
## per-lot `gd.file(WorldEconomy.FILE)` and `grand_venue_for_place` scans while keeping exact RNG draws.
static func spawn_house_lot_cached(
	_gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_gs: bool,
	gv_specs: Array[String], cfg: Dictionary, pools: Dictionary
) -> Dictionary:
	var raw_w: Variant = cfg.get("house_category_weights", null)
	var wmap: Dictionary = raw_w as Dictionary if raw_w is Dictionary else {}
	var cat: String = ""
	if not gv_specs.is_empty():
		var bias: float = clampf(float(cfg.get("grand_venue_specialty_bias", 0.60)), 0.0, 1.0)
		if arng.randf() < bias:
			var scats: Array[String] = []
			var sws: Array[float] = []
			var stot: float = 0.0
			for sc in gv_specs:
				var m: String = ""
				if _HOUSE_CATS_FAST.has(sc):
					m = sc
				elif sc == "pill":
					m = "max_uses_pill"
				elif sc == "herb":
					m = "max_uses_pill" if arng.randf() < 0.6 else "storage"
				elif sc == "ore":
					m = "artifact_blueprint" if arng.randf() < 0.5 else "artifact"
				if m == "":
					continue
				var w: float = maxf(8.0, float(wmap.get(m, 15.0)))
				scats.append(m)
				sws.append(w)
				stot += w
			if stot > 0.0:
				var u: float = arng.randf() * stot
				var acc: float = 0.0
				cat = scats[scats.size() - 1]
				for i in scats.size():
					acc += sws[i]
					if u < acc:
						cat = scats[i]
						break
	if cat == "":
		if not wmap.is_empty():
			var cats: Array[String] = []
			var ws: Array[float] = []
			var tot: float = 0.0
			for hc in _HOUSE_CATS_FAST:
				var hw: float = maxf(0.0, float(wmap.get(hc, 0.0)))
				if hw > 0.0:
					cats.append(hc)
					ws.append(hw)
					tot += hw
			if tot > 0.0:
				var u2: float = arng.randf() * tot
				var acc2: float = 0.0
				cat = cats[cats.size() - 1]
				for i in cats.size():
					acc2 += ws[i]
					if u2 < acc2:
						cat = cats[i]
						break
		if cat == "":
			cat = _HOUSE_CATS_FAST[arng.randi_range(0, _HOUSE_CATS_FAST.size() - 1)]
	match cat:
		"max_uses_pill":
			var pc: Array = pools.get("max_uses_pills", []) as Array
			if pc.is_empty():
				return items.storage(arng.randi_range(3, 5) if is_gs else 3)
			return items.pill(str(pc[arng.randi_range(0, pc.size() - 1)]), 1, 1)
		"artifact":
			return items.artifact(
				arng,
				arng.randi_range(2, 4) if is_gs else arng.randi_range(2, 3),
				arng.randi_range(2, 3) if is_gs else 2
			)
		"phu_bao":
			var pt: int = arng.randi_range(2, 3) if is_gs else 2
			var el: String = _PB_ELEMS_FAST[arng.randi_range(0, 4)]
			var tpl: String = "phu_bao_t%d" % pt
			return items.phu_bao(pt, tpl, el, -1, "", {"template": tpl, "name": "Phù Bảo T%d (%s)" % [pt, el]})
		"artifact_blueprint":
			var bps: Array = (pools.get("bp_g23", []) if is_gs else pools.get("bp_g2", [])) as Array
			if bps.is_empty():
				return items.artifact(arng, 2, 2)
			return items.artifact_blueprint(str(bps[arng.randi_range(0, bps.size() - 1)]), 1)
		"diagram_manual":
			var dms: Array = (pools.get("dm_g23", []) if is_gs else pools.get("dm_g2", [])) as Array
			if is_gs:
				var dm4: Array = pools.get("dm_g4", []) as Array
				if not dm4.is_empty() and arng.randf() < 0.20:
					return items.diagram_manual(str(dm4[arng.randi_range(0, dm4.size() - 1)]))
			if dms.is_empty():
				return items.artifact(arng, 2, 2)
			return items.diagram_manual(str(dms[arng.randi_range(0, dms.size() - 1)]))
		"talisman_pattern":
			var ptp: int = 3 if (is_gs and arng.randf() < 0.4) else 2
			return items.talisman_pattern("phu_bao_t%d" % ptp, ptp, true)
		"storage":
			return items.storage(arng.randi_range(3, 5) if is_gs else arng.randi_range(3, 4))
		"beast_egg":
			var fams: Array = pools.get("beast_fams", []) as Array
			if fams.is_empty():
				return items.storage(3)
			return items.beast_egg(
				str(fams[arng.randi_range(0, fams.size() - 1)]), arng.randi_range(3, 4) if is_gs else 3
			)
		"insect_brood":
			var sps: Array = pools.get("insect_sps", []) as Array
			if sps.is_empty():
				return items.storage(3)
			return items.insect_brood(str(sps[arng.randi_range(0, sps.size() - 1)]), 1)
		"treasure":
			var trs: Array = (pools.get("treasures_gs", []) if is_gs else pools.get("treasures_city", [])) as Array
			if trs.is_empty():
				return items.artifact(arng, 2, 2)
			return items.treasure(str(trs[arng.randi_range(0, trs.size() - 1)]))
	return items.artifact(arng, 2, 2)
