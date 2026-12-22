class_name NpcEventFastPath
extends RefCounted
## Pure-GDScript fast-path helpers for `S8_event_engine` (`EventEngine`, `EventTemplateSource`).
## 1) Pre-validated static/budget_frac NPC template normalization bypassing `EventValidator.normalize()`.
## 2) Incremental `_kn_ev_recs` known-event cache (avoids `ev_idx.keys()` and full Spring rebuilds).
## 3) Persistent WeakRef-keyed sect-roster cache preserving ascending `_npc_ord[pid]` order.
## Zero `WorldDB._*` private accesses, zero gameplay mutations, zero RNG draws.

const _MAX_GD_ENTRIES := 8
const _MAX_DB_ENTRIES := 16
const _MAX_TAIL_EVENTS := 4096
const _MAX_SECT_DELTA := 16
const _EMPTY_ARR: Array = []
static var _EMPTY_I32: PackedInt32Array = PackedInt32Array()
static var _EMPTY_U8: PackedByteArray = PackedByteArray()
const _COMBAT_FALLBACK_CHECK := {"type": "stat", "stat": "can_cot", "difficulty": 50.0}

const _FAST_FX_STATIC := {
	"khi_huyet_loss_pct": true,
	"tam_ma": true,
	"dan_doc": true,
	"relationship": true,
	"sect_standing": true,
	"sect_loyalty": true,
	"sect_attitude": true,
	"set_flag": true,
	"schedule_followup": true,
	"herb": true,
	"material": true,
	"artifact": true,
	"cong_phap": true,
	"insect_brood": true,
}

static var _evictor_reg: bool = false
static var _norm_cache_by_gd: Dictionary = {}
static var _last_norm_gd_id: int = 0
static var _last_norm_gd_wr: WeakRef = null
static var _last_norm_gd_frozen: bool = false
static var _last_norm_st: Dictionary = {}
static var _kn_cache_by_db: Dictionary = {}
static var _sect_cache_by_db: Dictionary = {}


static func _ensure_evictor() -> void:
	if not _evictor_reg:
		_evictor_reg = true
		WorldDB.register_cache_evictor(&"NpcEventFastPath", Callable(NpcEventFastPath, "evict_db_cache"))


## Evicts cached per-WorldDB entries for [param db_id] (or all entries when `< 0`).
static func evict_db_cache(db_id: int = -1) -> void:
	if db_id < 0:
		_kn_cache_by_db.clear()
		_sect_cache_by_db.clear()
		return
	_kn_cache_by_db.erase(db_id)
	_sect_cache_by_db.erase(db_id)


static func _prune_weak_cache(cache: Dictionary, cap: int) -> void:
	if cache.size() < cap:
		return
	var dead: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary):
			dead.append(k)
		else:
			var wr_v: Variant = (ev as Dictionary).get("obj_ref", null)
			if not (wr_v is WeakRef) or (wr_v as WeakRef).get_ref() == null:
				dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= cap:
		cache.clear()


static func _live_entry(cache: Dictionary, key: int, obj: Object) -> Dictionary:
	var ev: Variant = cache.get(key, null)
	if ev is Dictionary:
		var entry: Dictionary = ev as Dictionary
		var wr_v: Variant = entry.get("obj_ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), obj):
			return entry
	return {}


static func _clamp_text(v: Variant, max_chars: int) -> String:
	if v == null:
		return ""
	var s: String = v as String if v is String else str(v)
	if s.is_empty():
		return ""
	var tr: String = s.strip_edges()
	return tr.substr(0, max_chars) if tr.length() > max_chars else tr


static func _gd_norm_bucket(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	if _last_norm_gd_frozen and gid == _last_norm_gd_id and _last_norm_gd_wr != null and is_same(_last_norm_gd_wr.get_ref(), gd):
		return _last_norm_st
	var cfg: Dictionary = gd.budgets()
	var st: Dictionary = _live_entry(_norm_cache_by_gd, gid, gd)
	if not st.is_empty() and is_same(st["cfg_ref"], cfg):
		if gd.is_frozen():
			_last_norm_gd_id = gid; _last_norm_gd_wr = st["obj_ref"] as WeakRef; _last_norm_gd_frozen = true; _last_norm_st = st
		return st
	_prune_weak_cache(_norm_cache_by_gd, _MAX_GD_ENTRIES)
	var allowed_fx := {}
	for t in Array(cfg.get("allowed_effect_types", [])):
		allowed_fx[str(t)] = true
	var player_only := {}
	for t in Array(cfg.get("player_only_effects", [])):
		player_only[str(t)] = true
	var allowed_tags := {}
	for t in Array(cfg.get("allowed_choice_tags", [])):
		allowed_tags[str(t)] = true
	var allowed_stats := {}
	for t in Array(cfg.get("allowed_check_stats", [])):
		allowed_stats[str(t)] = true
	var co_duyen := {}
	for t in Array(cfg.get("co_duyen_effects", [])):
		co_duyen[str(t)] = true
	st = {
		"obj_ref": weakref(gd),
		"cfg_ref": cfg,
		"cfg": cfg,
		"allowed_fx": allowed_fx,
		"player_only": player_only,
		"allowed_tags": allowed_tags,
		"allowed_stats": allowed_stats,
		"co_duyen": co_duyen,
		"by_tid": {},
	}
	_norm_cache_by_gd[gid] = st
	if gd.is_frozen():
		_last_norm_gd_id = gid; _last_norm_gd_wr = st["obj_ref"] as WeakRef; _last_norm_gd_frozen = true; _last_norm_st = st
	return st


static func _filter_choice_tags(raw: Variant, allowed_tags: Dictionary) -> Array:
	if not (raw is Array) or (raw as Array).is_empty():
		return []
	var out: Array = []
	var check_allowed: bool = not allowed_tags.is_empty()
	for tag in raw as Array:
		var ts: String = tag if tag is String else str(tag)
		if not check_allowed or allowed_tags.has(ts):
			out.append(ts)
	return out


static func _valid_element(gd: GameData, v: Variant) -> String:
	var s: String = v as String if v is String else ("" if v == null else str(v))
	return s if (s != "" and not gd.element(s).is_empty()) else ""


static func _compile_effects(
	raw: Variant,
	gd: GameData,
	st: Dictionary,
	b: Dictionary,
	max_fx: int,
	max_name: int,
	def_art_off: int,
	def_cp_off: int
) -> Dictionary:
	if raw == null:
		return {"ok": true, "base": _EMPTY_ARR, "dyn": _EMPTY_ARR, "has_lt": false}
	if not (raw is Array):
		return {"ok": false}
	var raw_arr: Array = raw as Array
	if raw_arr.is_empty():
		return {"ok": true, "base": _EMPTY_ARR, "dyn": _EMPTY_ARR, "has_lt": false}
	if raw_arr.size() > max_fx:
		return {"ok": false}
	var allowed_fx: Dictionary = st["allowed_fx"] as Dictionary
	var player_only: Dictionary = st["player_only"] as Dictionary
	var co_duyen: Dictionary = st["co_duyen"] as Dictionary
	var base: Array = []
	var dyn: Array = []
	var has_lt: bool = false
	for i in raw_arr.size():
		var fx_v: Variant = raw_arr[i]
		if not (fx_v is Dictionary):
			return {"ok": false}
		var fxd: Dictionary = fx_v as Dictionary
		var t: String = str(fxd.get("type", ""))
		if not allowed_fx.has(t) or player_only.has(t) or co_duyen.has(t):
			return {"ok": false}
		if fxd.has("amount_range"):
			return {"ok": false}
		if t == "linh_thach" or t == "tu_vi":
			var is_tv: bool = (t == "tu_vi")
			if not is_tv:
				has_lt = true
			var opt_k := {}
			if not is_tv:
				for ok_name in ["source", "npc", "sect"]:
					if fxd.has(ok_name):
						var ok_s: String = str(fxd[ok_name])
						if ok_s != "":
							opt_k[ok_name] = ok_s
			var has_bf: bool = fxd.has("budget_frac")
			var bf_ok: bool = true
			var val0: float = 0.0
			var val1: float = 0.0
			if has_bf:
				var bf_v: Variant = fxd["budget_frac"]
				if bf_v is Array and (bf_v as Array).size() >= 2 and not fxd.has("amount"):
					val0 = float((bf_v as Array)[0])
					val1 = float((bf_v as Array)[1])
					for fk in fxd:
						var fks: String = fk if fk is String else str(fk)
						if fks != "type" and fks != "budget_frac" and fks != "source" and fks != "npc" and fks != "sect":
							bf_ok = false
							break
				else:
					bf_ok = false
			else:
				val0 = float(fxd.get("amount", 0.0))
			base.append({"type": t, "amount": 0.0})
			dyn.append([i, is_tv, opt_k, has_bf, val0, val1, bf_ok])
			continue
		if not _FAST_FX_STATIC.has(t) or fxd.has("budget_frac"):
			return {"ok": false}
		var e := {"type": t}
		match t:
			"khi_huyet_loss_pct":
				e["amount"] = clampf(float(fxd.get("amount", 0)), 0.0, float(b.khi_huyet_loss_pct_max))
			"tam_ma":
				e["amount"] = clampf(float(fxd.get("amount", 0)), -float(b.tam_ma_max), float(b.tam_ma_max))
			"dan_doc":
				e["amount"] = clampf(float(fxd.get("amount", 0)), -float(b.dan_doc_max), float(b.dan_doc_max))
			"relationship":
				e["amount"] = roundf(clampf(float(fxd.get("amount", 0)), -float(b.relationship_max), float(b.relationship_max)))
				e["npc"] = str(fxd.get("npc", "event_npc"))
			"sect_standing":
				e["amount"] = clampf(float(fxd.get("amount", 0)), -30.0, 30.0)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"sect_loyalty":
				e["amount"] = clampf(float(fxd.get("amount", 0)), -30.0, 30.0)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
			"sect_attitude":
				e["amount"] = clampf(float(fxd.get("amount", 0)), -30.0, 30.0)
				if fxd.has("sect"):
					e["sect"] = str(fxd.sect)
				if fxd.has("other_sect"):
					e["other_sect"] = str(fxd.other_sect)
			"set_flag":
				e["scope"] = str(fxd.get("scope", "root"))
				e["flag"] = str(fxd.get("flag", ""))
				e["value"] = fxd.get("value", true)
				e["expires_seasons"] = int(fxd.get("expires_seasons", -1))
			"schedule_followup":
				e["event_id"] = str(fxd.get("event_id", ""))
				e["target_root"] = str(fxd.get("target_root", "root"))
				var ds_v: Variant = fxd.get("delay_seasons", [2, 4])
				e["delay_seasons"] = (ds_v as Array).duplicate(true) if ds_v is Array else ds_v
				var p_cfg: Variant = (st["cfg"] as Dictionary).get("pacing")
				var def_wait: int = int((p_cfg as Dictionary).get("default_wait_seasons", 4)) if p_cfg is Dictionary else 4
				e["wait_seasons"] = int(fxd.get("wait_seasons", def_wait))
				if fxd.has("hook"):
					e["hook"] = str(fxd.hook)
				if fxd.has("hook_place_id"):
					e["hook_place_id"] = str(fxd.hook_place_id)
				if fxd.has("scopes") and fxd.scopes is Dictionary:
					e["scopes"] = (fxd.scopes as Dictionary).duplicate(true)
			"herb":
				e["element"] = _valid_element(gd, fxd.get("element", ""))
				var hs: String = str(fxd.get("herb", ""))
				e["herb"] = hs if (hs != "" and not gd.herb(hs).is_empty()) else ""
				var age_max: float = float(b.herb_age_max)
				if fxd.has("age_range"):
					var ar_v: Variant = fxd.age_range
					if not (ar_v is Array) or (ar_v as Array).size() < 2:
						return {"ok": false}
					var ar: Array = ar_v as Array
					e["age_range"] = [clampf(float(ar[0]), 0.0, age_max), clampf(float(ar[1]), 0.0, age_max)]
				else:
					var age_v: float = clampf(float(fxd.get("age", 5.0)), 0.0, age_max)
					e["age_range"] = [age_v, age_v]
				var h_cap: int = mini(6, int(b.herb_rarity_max))
				e["rarity_max"] = clampi(int(fxd.get("rarity_max", h_cap)), 1, h_cap)
			"material":
				e["element"] = _valid_element(gd, fxd.get("element", ""))
				var ms: String = str(fxd.get("material", ""))
				e["material"] = ms if (ms != "" and not gd.material(ms).is_empty()) else ""
				var m_cap: int = mini(6, int(b.material_rarity_max))
				e["rarity_max"] = clampi(int(fxd.get("rarity_max", m_cap)), 1, m_cap)
			"artifact":
				e["element"] = _valid_element(gd, fxd.get("element", ""))
				e["name"] = _clamp_text(fxd.get("name", ""), max_name)
				var g_cap: int = mini(5, int(b.artifact_grade_max))
				var g_def: int = int(b.artifact_grade_max) + def_art_off
				e["grade"] = clampi(int(fxd.get("grade", g_def + int(fxd.get("grade_offset", 0)))), 0, g_cap)
			"cong_phap":
				e["element"] = _valid_element(gd, fxd.get("element", ""))
				e["name"] = _clamp_text(fxd.get("name", ""), max_name)
				var t_cap: int = mini(4, int(b.cong_phap_tier_max))
				var t_def: int = int(b.cong_phap_tier_max) + def_cp_off
				e["tier"] = clampi(int(fxd.get("tier", t_def + int(fxd.get("tier_offset", 0)))), 0, t_cap)
			"insect_brood":
				pass
			_:
				return {"ok": false}
		base.append(e)
	return {"ok": true, "base": base, "dyn": dyn, "has_lt": has_lt}


static func _npc_sub_mask(s: String) -> int:
	if not s.contains("{"): return 0
	var m: int = 0
	if s.contains("{root}"): m |= 1
	if s.contains("{player}"): m |= 2
	if s.contains("{other}"): m |= 4
	if s.contains("{npc}"): m |= 8
	if s.contains("{place}"): m |= 16
	if s.contains("{sect}"): m |= 32
	if s.contains("{region}") or s.contains("realm}") or s.contains("history}") or s.contains("{story_name}"): m |= 64
	return m


static func _compile_text_parts(s: String, mask: int) -> Array:
	if mask == 0 or (mask & 64) != 0: return _EMPTY_ARR
	var parts: Array = []; var toks := PackedByteArray(); var pos: int = 0
	while true:
		var oi: int = s.find("{", pos)
		if oi < 0: parts.append(s.substr(pos)); break
		var ci: int = s.find("}", oi + 1)
		if ci < 0: return _EMPTY_ARR
		var tok: String = s.substr(oi, ci - oi + 1)
		var tid: int = 0 if (tok == "{root}" or tok == "{player}") else (1 if (tok == "{other}" or tok == "{npc}") else (2 if tok == "{place}" else (3 if tok == "{sect}" else -1)))
		if tid < 0: return _EMPTY_ARR
		parts.append(s.substr(pos, oi - pos)); toks.append(tid); pos = ci + 1
	return [parts, toks]


static func _render_text_parts(plan: Array, ctx: Dictionary, npc: Dictionary) -> String:
	var parts: Array = plan[0] as Array; var toks: PackedByteArray = plan[1] as PackedByteArray
	var out: String = parts[0] as String; var root_n: String = ""; var got_r: bool = false; var npc_n: String = ""; var got_n: bool = false
	for i in toks.size():
		var tid: int = toks[i]
		if tid == 0:
			if not got_r:
				var pl_v: Variant = ctx.get("player"); var rv: Variant = (pl_v as Dictionary).get("name") if pl_v is Dictionary else null
				root_n = rv as String if rv is String else ("" if rv == null else str(rv)); got_r = true
			out += root_n
		elif tid == 1:
			if not got_n:
				var nv: Variant = npc.get("name")
				npc_n = nv as String if nv is String else ("" if nv == null else str(nv)); got_n = true
			out += npc_n
		elif tid == 2:
			var lc_v: Variant = ctx.get("place"); var lv: Variant = (lc_v as Dictionary).get("name") if lc_v is Dictionary else null
			out += lv as String if lv is String else ("" if lv == null else str(lv))
		else:
			var sc_v: Variant = ctx.get("sect"); var sv: Variant = (sc_v as Dictionary).get("name") if sc_v is Dictionary else null
			out += sv as String if sv is String else ("" if sv == null else str(sv))
		out += parts[i + 1] as String
	return out


static func _render_npc_text_masked(text: String, mask: int, ctx: Dictionary, npc: Dictionary) -> String:
	var out: String = text
	if (mask & 3) != 0:
		var pl_v: Variant = ctx.get("player"); var rv: Variant = (pl_v as Dictionary).get("name") if pl_v is Dictionary else null
		var root_name: String = rv as String if rv is String else ("" if rv == null else str(rv))
		if (mask & 1) != 0: out = out.replace("{root}", root_name)
		if (mask & 2) != 0: out = out.replace("{player}", root_name)
	if (mask & 12) != 0:
		var nv: Variant = npc.get("name")
		var npc_name: String = nv as String if nv is String else ("" if nv == null else str(nv))
		if (mask & 4) != 0: out = out.replace("{other}", npc_name)
		if (mask & 8) != 0: out = out.replace("{npc}", npc_name)
	if (mask & 16) != 0:
		var lc_v: Variant = ctx.get("place"); var lv: Variant = (lc_v as Dictionary).get("name") if lc_v is Dictionary else null
		out = out.replace("{place}", lv as String if lv is String else ("" if lv == null else str(lv)))
	if (mask & 32) != 0:
		var sc_v: Variant = ctx.get("sect"); var sv: Variant = (sc_v as Dictionary).get("name") if sc_v is Dictionary else null
		out = out.replace("{sect}", sv as String if sv is String else ("" if sv == null else str(sv)))
	return out


static func _resolve_combat_check(
	cs: Dictionary, npc_id: String, raw_sit: String, raw_gt: Variant, raw_nh: bool, raw_ma: bool, db: WorldDB
) -> Dictionary:
	var enemy_id: String = npc_id
	if int(cs["enemy_mode"]) == 2:
		var raw_enemy: String = str(cs["raw_enemy"])
		if db != null and db.has_record("people", raw_enemy): enemy_id = raw_enemy
	if enemy_id == "": return _COMBAT_FALLBACK_CHECK
	var gt_raw: Variant = cs["gt"] if bool(cs["has_gt"]) else raw_gt
	return {
		"type": "combat", "enemy": enemy_id,
		"situation": str(cs["sit"]) if bool(cs["has_sit"]) else raw_sit,
		"ground_tags": (gt_raw as Array).duplicate() if (gt_raw is Array and not (gt_raw as Array).is_empty()) else [],
		"no_heal": bool(cs["nh"]) if bool(cs["has_nh"]) else raw_nh,
		"mercy_allowed": bool(cs["ma"]) if bool(cs["has_ma"]) else raw_ma,
	}


static func _lookup_tpl_base(tpl_rec: Dictionary, tid: String, gd: GameData, st: Dictionary) -> Dictionary:
	var by_tid: Dictionary = st["by_tid"] as Dictionary
	var hit_v: Variant = by_tid.get(tid)
	if hit_v is Dictionary and is_same((hit_v as Dictionary)["tpl_ref"], tpl_rec):
		return hit_v as Dictionary
	var base_e: Dictionary = _compile_tpl_base(tpl_rec, tid, gd, st)
	by_tid[tid] = base_e
	return base_e


static func _make_event_dict(
	eb: Dictionary, title: String, text_s: String, log_s: String, npc_id: String,
	place_id: String, sect_id: String, rgt_v: Variant, out_choices: Array
) -> Dictionary:
	var ev: Dictionary = eb.duplicate()
	ev["title"] = title; ev["text"] = text_s; ev["log"] = log_s
	ev["npc_id"] = npc_id; ev["place_id"] = place_id; ev["sect_id"] = sect_id
	ev["ground_tags"] = (rgt_v as Array).duplicate() if (rgt_v is Array and not (rgt_v as Array).is_empty()) else []
	ev["choices"] = out_choices
	return ev


static func _wrap_outcome(base_o: Dictionary, effs: Array) -> Dictionary:
	var o: Dictionary = base_o.duplicate()
	o["effects"] = effs
	return o


static func _compile_tpl_base(tpl: Dictionary, tid: String, gd: GameData, st: Dictionary) -> Dictionary:
	var cfg: Dictionary = st["cfg"] as Dictionary
	var wmv: Variant = tpl.get("weight_mods", null)
	if wmv is Array and not (wmv as Array).is_empty():
		return {"tpl_ref": tpl, "ok": false}
	if not (tpl.get("title", "") is String) or not (tpl.get("log", "") is String):
		return {"tpl_ref": tpl, "ok": false}
	var tv: Variant = tpl.get("text", "")
	if not (tv is String):
		return {"tpl_ref": tpl, "ok": false}
	var title_str: String = tpl.get("title", "") as String
	var log_str: String = tpl.get("log", "") as String
	if title_str.strip_edges().is_empty() or (tv as String).strip_edges().is_empty():
		return {"tpl_ref": tpl, "ok": false}
	var t_tags_v: Variant = tpl.get("tags", null)
	if t_tags_v is Array and (t_tags_v as Array).has("co_duyen"):
		return {"tpl_ref": tpl, "ok": false}
	var ch_v: Variant = tpl.get("choices", null)
	if not (ch_v is Array):
		return {"tpl_ref": tpl, "ok": false}
	var ch_arr: Array = ch_v as Array
	var min_ch: int = int(cfg.min_choices)
	var max_ch: int = int(cfg.max_choices)
	if ch_arr.size() < min_ch or ch_arr.size() > max_ch:
		return {"tpl_ref": tpl, "ok": false}
	var allowed_stats: Dictionary = st["allowed_stats"] as Dictionary
	var allowed_tags: Dictionary = st["allowed_tags"] as Dictionary
	var diff_cfg: Dictionary = cfg.difficulty
	var diff_min: float = float(diff_cfg.min)
	var diff_max: float = float(diff_cfg.max)
	var checks: Array = []
	var tags_list: Array = []
	checks.resize(ch_arr.size())
	tags_list.resize(ch_arr.size())
	var has_combat: bool = false
	for ci in ch_arr.size():
		var c_v: Variant = ch_arr[ci]
		if not (c_v is Dictionary):
			return {"tpl_ref": tpl, "ok": false}
		var cd: Dictionary = c_v as Dictionary
		var sc_v: Variant = cd.get("show_conditions", null)
		if sc_v is Dictionary and not (sc_v as Dictionary).is_empty():
			return {"tpl_ref": tpl, "ok": false}
		if bool(cd.get("visible_when_locked", false)):
			return {"tpl_ref": tpl, "ok": false}
		var chk_v: Variant = cd.get("check", null)
		if chk_v == null:
			checks[ci] = {"type": "none"}
		elif chk_v is Dictionary:
			var chkd: Dictionary = chk_v as Dictionary
			var ctype: String = str(chkd.get("type", "none"))
			if ctype == "none":
				checks[ci] = {"type": "none"}
			elif ctype == "stat":
				var sk: String = str(chkd.get("stat", ""))
				if not allowed_stats.has(sk):
					return {"tpl_ref": tpl, "ok": false}
				checks[ci] = {
					"type": "stat",
					"stat": sk,
					"difficulty": clampf(float(chkd.get("difficulty", 50)), diff_min, diff_max),
					"evade": bool(chkd.get("evade", false)),
				}
			elif ctype == "combat":
				var raw_enemy: String = str(chkd.get("enemy", ""))
				var emode: int = 0 if (raw_enemy == "" or raw_enemy == "event_npc") else (1 if raw_enemy == "other" else 2)
				var has_sit: bool = chkd.has("situation")
				var has_gt: bool = chkd.has("ground_tags")
				var has_nh: bool = chkd.has("no_heal")
				var has_ma: bool = chkd.has("mercy_allowed")
				has_combat = true
				checks[ci] = {
					"type": "combat",
					"raw_enemy": raw_enemy,
					"enemy_mode": emode,
					"has_sit": has_sit,
					"sit": str(chkd["situation"]) if has_sit else "",
					"has_gt": has_gt,
					"gt": chkd["ground_tags"] if has_gt else null,
					"has_nh": has_nh,
					"nh": bool(chkd["no_heal"]) if has_nh else false,
					"has_ma": has_ma,
					"ma": bool(chkd["mercy_allowed"]) if has_ma else false,
				}
			else:
				return {"tpl_ref": tpl, "ok": false}
		else:
			return {"tpl_ref": tpl, "ok": false}
		tags_list[ci] = _filter_choice_tags(cd.get("tags"), allowed_tags)
	var pacing_v: Variant = cfg.get("pacing")
	var def_cd: int = int((pacing_v as Dictionary).get("default_cooldown_seasons", 8)) if pacing_v is Dictionary else 8
	var once_b: bool = bool(tpl.get("once", false))
	var hook_s: String = str(tpl.get("hook", ""))
	var story_id_s: String = str(tpl.get("story_id", ""))
	var title_mask: int = _npc_sub_mask(title_str)
	var log_mask: int = _npc_sub_mask(log_str)
	var max_title: int = int(cfg.max_title_chars)
	var max_text: int = int(cfg.max_text_chars)
	var build_ok: bool = story_id_s == "" and ((title_mask & 64) == 0) and ((log_mask & 64) == 0)
	return {
		"tpl_ref": tpl,
		"ok": true,
		"build_ok": build_ok,
		"has_combat": has_combat,
		"title_str": title_str,
		"title_mask": title_mask,
		"title_clamped": _clamp_text(title_str, max_title) if title_mask == 0 else "",
		"title_parts": _compile_text_parts(title_str, title_mask),
		"log_str": log_str,
		"log_mask": log_mask,
		"log_clamped": _clamp_text(log_str, max_text) if log_mask == 0 else "",
		"log_parts": _compile_text_parts(log_str, log_mask),
		"raw_gt": tpl.get("ground_tags", null),
		"n_ch": ch_arr.size(),
		"checks": checks,
		"tags_list": tags_list,
		"max_title": max_title,
		"max_text": max_text,
		"max_name": int(cfg.max_name_chars),
		"max_fx": int(cfg.max_effects_per_outcome),
		"def_art_off": int(cfg.default_artifact_grade_offset),
		"def_cp_off": int(cfg.default_cong_phap_tier_offset),
		"ev_base": {
			"title": "", "text": "", "log": "", "npc_id": "", "place_id": "", "sect_id": "",
			"source": "template:%s" % tid, "template_id": tid, "source_domain": "",
			"kind": str(tpl.get("kind", "hook" if hook_s != "" else "pulse")),
			"hook": hook_s, "story_id": story_id_s, "story_instance_id": "", "story_anchor_id": "",
			"story_name": "", "story_stage": "", "chain_id": "", "followup_of": "",
			"illustration": str(tpl.get("illustration", "")), "situation": str(tpl.get("situation", "")),
			"ground_tags": _EMPTY_ARR, "no_heal": bool(tpl.get("no_heal", false)),
			"mercy_choice": bool(tpl.get("mercy_choice", false)), "once": once_b,
			"once_per_life": bool(tpl.get("once_per_life", once_b)),
			"once_per_world": bool(tpl.get("once_per_world", false)),
			"cooldown_seasons": int(tpl.get("cooldown_seasons", def_cd)),
			"requires_edge": bool(tpl.get("requires_edge", false)),
			"npc_capable": bool(tpl.get("npc_capable", false)),
			"newsworthy": bool(tpl.get("newsworthy", false)), "choices": _EMPTY_ARR,
		},
		"by_realm": {},
		"gd_ref": weakref(gd),
	}


static func _slots_bf_ok(slots: Array) -> bool:
	for s_v in slots:
		if not bool((s_v as Array)[6]):
			return false
	return true


static func _compile_realm_meta(base_e: Dictionary, tpl: Dictionary, realm_idx: int, gd: GameData, st: Dictionary) -> Dictionary:
	var by_realm: Dictionary = base_e["by_realm"] as Dictionary
	var hit: Variant = by_realm.get(realm_idx)
	if hit is Dictionary:
		return hit as Dictionary
	var b: Dictionary = gd.realm_budget(realm_idx)
	var max_fx: int = int(base_e["max_fx"])
	var max_name: int = int(base_e["max_name"])
	var def_art_off: int = int(base_e["def_art_off"])
	var def_cp_off: int = int(base_e["def_cp_off"])
	var ch_arr: Array = tpl["choices"] as Array
	var checks: Array = base_e["checks"] as Array
	var tags_list: Array = base_e["tags_list"] as Array
	var n_ch: int = ch_arr.size()
	var static_choices: Array = []
	var dyn_choices: Array = []
	static_choices.resize(n_ch)
	dyn_choices.resize(n_ch)
	var any_dyn: bool = false
	var has_combat: bool = bool(base_e["has_combat"])
	var bf_ok: bool = true
	var free_guaranteed: bool = false
	var has_lt_loss_check: bool = false
	for ci in n_ch:
		var cd: Dictionary = ch_arr[ci] as Dictionary
		var suc_src: Dictionary = cd.get("success", {}) as Dictionary if cd.get("success") is Dictionary else {}
		var fail_src: Dictionary = cd.get("failure", suc_src) as Dictionary if cd.get("failure", suc_src) is Dictionary else {}
		var c_alw: Dictionary = _compile_effects(cd.get("always"), gd, st, b, max_fx, max_name, def_art_off, def_cp_off)
		if not bool(c_alw["ok"]):
			var bad_a := {"ok": false}
			by_realm[realm_idx] = bad_a
			return bad_a
		var c_suc: Dictionary = _compile_effects(suc_src.get("effects"), gd, st, b, max_fx, max_name, def_art_off, def_cp_off)
		if not bool(c_suc["ok"]):
			var bad_s := {"ok": false}
			by_realm[realm_idx] = bad_s
			return bad_s
		var c_fail: Dictionary = _compile_effects(fail_src.get("effects"), gd, st, b, max_fx, max_name, def_art_off, def_cp_off)
		if not bool(c_fail["ok"]):
			var bad_f := {"ok": false}
			by_realm[realm_idx] = bad_f
			return bad_f
		if not bool(c_alw["has_lt"]):
			free_guaranteed = true
		else:
			has_lt_loss_check = true
		var suc_out := {
			"text": "",
			"empty_text": "",
			"hidden": bool(suc_src.get("hidden", false)),
			"deadly": bool(suc_src.get("deadly", false)),
			"effects": c_suc["base"] as Array,
		}
		var fail_out := {
			"text": "",
			"empty_text": "",
			"hidden": bool(fail_src.get("hidden", false)),
			"deadly": bool(fail_src.get("deadly", false)),
			"effects": c_fail["base"] as Array,
		}
		var ch_out := {
			"orig_idx": ci,
			"label": "",
			"tags": tags_list[ci] as Array,
			"trait_badge": "",
			"check": checks[ci] as Dictionary,
			"always": c_alw["base"] as Array,
			"success": suc_out,
			"failure": fail_out,
		}
		var sc_v: Variant = cd.get("show_conditions")
		if sc_v is Dictionary:
			ch_out["show_conditions"] = {}
		var alw_dyn: Array = c_alw["dyn"] as Array
		var suc_dyn: Array = c_suc["dyn"] as Array
		var fail_dyn: Array = c_fail["dyn"] as Array
		if bf_ok and (not _slots_bf_ok(alw_dyn) or not _slots_bf_ok(suc_dyn) or not _slots_bf_ok(fail_dyn)):
			bf_ok = false
		var chk_d: Dictionary = checks[ci] as Dictionary
		var ch_has_combat: bool = str(chk_d["type"]) == "combat"
		var ch_has_dyn: bool = not alw_dyn.is_empty() or not suc_dyn.is_empty() or not fail_dyn.is_empty()
		if ch_has_dyn:
			any_dyn = true
		static_choices[ci] = ch_out
		dyn_choices[ci] = {
			"ch": ch_out,
			"has_dyn": ch_has_dyn,
			"has_combat": ch_has_combat,
			"alw_base": c_alw["base"] as Array,
			"alw_dyn": alw_dyn,
			"has_lt": bool(c_alw["has_lt"]),
			"suc_out": suc_out,
			"suc_base": c_suc["base"] as Array,
			"suc_dyn": suc_dyn,
			"fail_out": fail_out,
			"fail_base": c_fail["base"] as Array,
			"fail_dyn": fail_dyn,
		}
	if not any_dyn and not free_guaranteed:
		var bad_free := {"ok": false}
		by_realm[realm_idx] = bad_free
		return bad_free
	var rm := {
		"ok": true,
		"pure_static": not any_dyn and not has_combat,
		"has_combat": has_combat,
		"bf_ok": bf_ok,
		"choices": static_choices,
		"dyn_choices": dyn_choices,
		"free_guaranteed": free_guaranteed,
		"check_free": has_lt_loss_check,
		"lt_loss_max": float(b.linh_thach_loss_max),
	}
	by_realm[realm_idx] = rm
	return rm


static func _materialize_bf_effects(
	base_arr: Array, dyn_slots: Array, rng: RandomNumberGenerator, lt_loss_max: float, lt_max: float, tv_max: float
) -> Array:
	var out: Array = base_arr.duplicate()
	for slot_v in dyn_slots:
		var slot: Array = slot_v as Array
		var is_tv: bool = slot[1]
		var raw_amt: float = roundf(rng.randf_range(slot[4], slot[5]) * (tv_max if is_tv else lt_max)) if slot[3] else slot[4]
		var clamped: float = roundf(clampf(raw_amt, 0.0, tv_max)) if is_tv else roundf(clampf(raw_amt, -lt_loss_max, lt_max))
		var e: Dictionary = {"type": "tu_vi" if is_tv else "linh_thach", "amount": clamped}
		var opt_k: Dictionary = slot[2] as Dictionary
		if not opt_k.is_empty():
			for ok_key in opt_k:
				e[ok_key] = opt_k[ok_key]
		out[slot[0]] = e
	return out


## Exact zero-allocation first-pick weighted selection matching `RngUtils.weighted_index` bit-for-bit.
## Returns `-2` if any weight is negative (needs GDScript eval) or non-finite, `-1` if no positive weight.
static func pick_prefiltered_fast(f_ws: PackedFloat64Array, s0: int, s1: int, rng: RandomNumberGenerator) -> int:
	var total: float = 0.0; var last_pos: int = -1
	for fi in range(s0, s1):
		var raw: float = f_ws[fi]
		if raw < 0.0 or not is_finite(raw): return -2
		if raw > 0.0: total += raw; last_pos = fi
	if total <= 0.0 or not is_finite(total) or last_pos < 0: return -1
	var roll: float = rng.randf() * total
	for fi in range(s0, s1):
		var w: float = f_ws[fi]
		if w > 0.0:
			roll -= w
			if roll < 0.0: return fi
	return last_pos


## Builds and normalizes an NPC-mode event directly from [param tpl_rec] in a single pass,
## bypassing `EventTemplateSource.fill_template` and `EventValidator.normalize` allocations.
## Returns `{}` without touching [param rng] when any fast-path precondition is not met.
static func try_build_npc_event(
	tpl_rec: Dictionary, ctx: Dictionary, npc_id: String, rng: RandomNumberGenerator, gd: GameData, db: WorldDB,
	people_tbl: Dictionary = {}
) -> Dictionary:
	if tpl_rec.is_empty() or gd == null: return {}
	var cid_v: Variant = ctx.get("chain_id"); var fof_v: Variant = ctx.get("followup_of")
	if (cid_v != null and cid_v != "") or (fof_v != null and fof_v != ""): return {}
	var tid_v: Variant = tpl_rec.get("id")
	var tid: String = tid_v as String if tid_v is String else ("" if tid_v == null else str(tid_v))
	if tid == "": return {}
	var st: Dictionary = _gd_norm_bucket(gd)
	var base_e: Dictionary = _lookup_tpl_base(tpl_rec, tid, gd, st)
	if not base_e["ok"] or not base_e["build_ok"]: return {}
	var pl_v: Variant = ctx.get("player")
	var realm_idx: int = int((pl_v as Dictionary).get("realm_index", 0)) if pl_v is Dictionary else 0
	var rm: Dictionary = _compile_realm_meta(base_e, tpl_rec, realm_idx, gd, st)
	if not rm["ok"] or not rm["bf_ok"] or not rm["free_guaranteed"]: return {}
	var b_v: Variant = ctx.get("budget")
	var pure_s: bool = rm["pure_static"]
	if not pure_s and (not (b_v is Dictionary) or not (b_v as Dictionary).has("linh_thach_max") or not (b_v as Dictionary).has("tu_vi_max")):
		return {}
	var tmask: int = base_e["title_mask"]; var lmask: int = base_e["log_mask"]
	var npc_d: Dictionary = {}
	if npc_id != "" and (((tmask | lmask) & 12) != 0):
		var np_v: Variant = people_tbl.get(npc_id) if not people_tbl.is_empty() else (db.peek_record("people", npc_id) if db != null else null)
		if np_v is Dictionary: npc_d = np_v as Dictionary
	var tplan: Array = base_e["title_parts"] as Array
	var title: String = base_e["title_clamped"] as String if tmask == 0 else _clamp_text(_render_text_parts(tplan, ctx, npc_d) if not tplan.is_empty() else _render_npc_text_masked(base_e["title_str"] as String, tmask, ctx, npc_d), base_e["max_title"])
	if title == "": return {}
	var lplan: Array = base_e["log_parts"] as Array
	var log_s: String = base_e["log_clamped"] as String if lmask == 0 else _clamp_text(_render_text_parts(lplan, ctx, npc_d) if not lplan.is_empty() else _render_npc_text_masked(base_e["log_str"] as String, lmask, ctx, npc_d), base_e["max_text"])
	var eb: Dictionary = base_e["ev_base"] as Dictionary
	var out_choices: Array
	if pure_s:
		out_choices = rm["choices"] as Array
	else:
		var b_ctx: Dictionary = b_v as Dictionary
		var lt_max: float = float(b_ctx["linh_thach_max"]); var tv_max: float = float(b_ctx["tu_vi_max"])
		var lt_loss_max: float = rm["lt_loss_max"]
		var dyn_choices: Array = rm["dyn_choices"] as Array
		var tpl_gt: Variant = base_e["raw_gt"]
		out_choices = (rm["choices"] as Array).duplicate()
		for ci in int(base_e["n_ch"]):
			var dc: Dictionary = dyn_choices[ci] as Dictionary
			var ch_has_dyn: bool = dc["has_dyn"]; var ch_has_combat: bool = dc["has_combat"]
			if not ch_has_dyn and not ch_has_combat: continue
			var ch_new: Dictionary = (dc["ch"] as Dictionary).duplicate()
			if ch_has_combat: ch_new["check"] = _resolve_combat_check(ch_new["check"] as Dictionary, npc_id, eb["situation"] as String, tpl_gt, eb["no_heal"], eb["mercy_choice"], db)
			var alw_dyn: Array = dc["alw_dyn"] as Array
			if not alw_dyn.is_empty(): ch_new["always"] = _materialize_bf_effects(dc["alw_base"] as Array, alw_dyn, rng, lt_loss_max, lt_max, tv_max)
			var suc_dyn: Array = dc["suc_dyn"] as Array
			if not suc_dyn.is_empty(): ch_new["success"] = _wrap_outcome(dc["suc_out"] as Dictionary, _materialize_bf_effects(dc["suc_base"] as Array, suc_dyn, rng, lt_loss_max, lt_max, tv_max))
			var fail_dyn: Array = dc["fail_dyn"] as Array
			if not fail_dyn.is_empty(): ch_new["failure"] = _wrap_outcome(dc["fail_out"] as Dictionary, _materialize_bf_effects(dc["fail_base"] as Array, fail_dyn, rng, lt_loss_max, lt_max, tv_max))
			out_choices[ci] = ch_new
	var place_v: Variant = ctx.get("place"); var sect_v: Variant = ctx.get("sect")
	var pid_v: Variant = (place_v as Dictionary).get("id") if place_v is Dictionary else null
	var sid_v: Variant = (sect_v as Dictionary).get("id") if sect_v is Dictionary else null
	return _make_event_dict(
		eb, title, "_", log_s, npc_id,
		pid_v as String if pid_v is String else ("" if pid_v == null else str(pid_v)),
		sid_v as String if sid_v is String else ("" if sid_v == null else str(sid_v)),
		base_e["raw_gt"], out_choices
	)


static func _materialize_dyn_effects(
	raw_arr: Variant, base_arr: Array, dyn_slots: Array, lt_loss_max: float, lt_max: float, tv_max: float
) -> Variant:
	if not (raw_arr is Array):
		return null
	var ra: Array = raw_arr as Array
	if ra.size() != base_arr.size():
		return null
	var out: Array = base_arr.duplicate()
	for slot_v in dyn_slots:
		var slot: Array = slot_v as Array
		var idx: int = int(slot[0])
		var is_tv: bool = bool(slot[1])
		var rfx_v: Variant = ra[idx]
		if not (rfx_v is Dictionary):
			return null
		var rfx: Dictionary = rfx_v as Dictionary
		var exp_t: String = "tu_vi" if is_tv else "linh_thach"
		if str(rfx.get("type", "")) != exp_t:
			return null
		var raw_amt: float = float(rfx.get("amount", 0.0))
		var clamped: float = roundf(clampf(raw_amt, 0.0, tv_max)) if is_tv else roundf(clampf(raw_amt, -lt_loss_max, lt_max))
		var e: Dictionary = {"type": exp_t, "amount": clamped}
		var opt_k: Dictionary = slot[2] as Dictionary
		if not opt_k.is_empty():
			for ok_key in opt_k:
				e[ok_key] = opt_k[ok_key]
		out[idx] = e
	return out


## Attempts fast pre-validated normalization for an NPC-mode event produced by
## `EventTemplateSource.fill_template(..., npc_mode=true)`. Returns `{}` to fall back verbatim
## to `EventValidator.normalize()` for any non-static, custom, conditional, or invalid event.
static func try_normalize_npc_event(
	raw_ev: Dictionary, tpl_rec: Dictionary, ctx: Dictionary, gd: GameData, db: WorldDB, source: String
) -> Dictionary:
	if raw_ev.is_empty() or tpl_rec.is_empty() or gd == null:
		return {}
	var tid: String = str(raw_ev.get("template_id", raw_ev.get("id", "")))
	if tid == "" or tid != str(tpl_rec.get("id", "")) or source != ("template:%s" % tid):
		return {}
	if (
		str(raw_ev.get("chain_id", "")) != ""
		or str(raw_ev.get("source_domain", "")) != ""
		or str(raw_ev.get("story_id", "")) != ""
		or str(raw_ev.get("story_instance_id", "")) != ""
		or str(raw_ev.get("story_anchor_id", "")) != ""
		or str(raw_ev.get("story_name", "")) != ""
		or str(raw_ev.get("story_stage", "")) != ""
		or str(raw_ev.get("followup_of", "")) != ""
		or int(raw_ev.get("rarity_bonus", 0)) != 0
		or raw_ev.has("max_effects_override")
		or raw_ev.has("subs")
		or raw_ev.has("text_variant_idx")
		or raw_ev.has("title_variant_idx")
	):
		return {}
	var npc_v: Variant = raw_ev.get("npc", null)
	var npc_id: String = ""
	if npc_v != null:
		if not (npc_v is Dictionary):
			return {}
		var npcd: Dictionary = npc_v as Dictionary
		if npcd.has("existing_id") or npcd.has("new") or not npcd.has("id_resolved"):
			return {}
		npc_id = str(npcd["id_resolved"])
	var st: Dictionary = _gd_norm_bucket(gd)
	var base_e: Dictionary = _lookup_tpl_base(tpl_rec, tid, gd, st)
	if not bool(base_e["ok"]):
		return {}
	var title: String = _clamp_text(raw_ev.get("title", ""), int(base_e["max_title"]))
	var text_s: String = _clamp_text(raw_ev.get("text", ""), int(base_e["max_text"]))
	if title == "" or text_s == "":
		return {}
	var raw_ch_v: Variant = raw_ev.get("choices")
	var n_ch: int = int(base_e["n_ch"])
	if not (raw_ch_v is Array) or (raw_ch_v as Array).size() != n_ch:
		return {}
	var pl_v: Variant = ctx.get("player")
	var realm_idx: int = int((pl_v as Dictionary).get("realm_index", 0)) if pl_v is Dictionary else 0
	var rm: Dictionary = _compile_realm_meta(base_e, tpl_rec, realm_idx, gd, st)
	if not bool(rm["ok"]):
		return {}
	var out_choices: Array
	if bool(rm["pure_static"]):
		out_choices = rm["choices"] as Array
	else:
		var raw_ch: Array = raw_ch_v as Array
		var b_v: Variant = ctx.get("budget")
		if not (b_v is Dictionary):
			return {}
		var b_ctx: Dictionary = b_v as Dictionary
		var lt_max: float = float(b_ctx.linh_thach_max)
		var tv_max: float = float(b_ctx.tu_vi_max)
		var lt_loss_max: float = float(rm["lt_loss_max"])
		var dyn_choices: Array = rm["dyn_choices"] as Array
		var free_ok: bool = bool(rm["free_guaranteed"])
		var raw_sit: String = str(raw_ev.get("situation", "foreseen"))
		var raw_gt: Variant = raw_ev.get("ground_tags")
		var raw_nh: bool = bool(raw_ev.get("no_heal", false))
		var raw_ma: bool = bool(raw_ev.get("mercy_choice", false))
		out_choices = []
		out_choices.resize(n_ch)
		for ci in n_ch:
			var dc: Dictionary = dyn_choices[ci] as Dictionary
			var ch_has_dyn: bool = bool(dc["has_dyn"])
			var ch_has_combat: bool = bool(dc["has_combat"])
			if not ch_has_dyn and not ch_has_combat:
				out_choices[ci] = dc["ch"] as Dictionary
				continue
			var rch_v: Variant = raw_ch[ci]
			if not (rch_v is Dictionary):
				return {}
			var rch: Dictionary = rch_v as Dictionary
			var base_ch: Dictionary = dc["ch"] as Dictionary
			var chk_out: Dictionary = (
				_resolve_combat_check(base_ch["check"] as Dictionary, npc_id, raw_sit, raw_gt, raw_nh, raw_ma, db)
				if ch_has_combat else (base_ch["check"] as Dictionary)
			)
			var alw_dyn: Array = dc["alw_dyn"] as Array
			var alw_arr: Array
			if alw_dyn.is_empty():
				alw_arr = dc["alw_base"] as Array
			else:
				var m_alw: Variant = _materialize_dyn_effects(rch.get("always"), dc["alw_base"] as Array, alw_dyn, lt_loss_max, lt_max, tv_max)
				if m_alw == null:
					return {}
				alw_arr = m_alw as Array
				if not free_ok:
					var has_cost: bool = false
					for afx in alw_arr:
						var afxd: Dictionary = afx as Dictionary
						if str(afxd["type"]) == "linh_thach" and float(afxd["amount"]) < 0.0:
							has_cost = true
							break
					if not has_cost:
						free_ok = true
			var suc_dyn: Array = dc["suc_dyn"] as Array
			var suc_out: Dictionary
			if suc_dyn.is_empty():
				suc_out = dc["suc_out"] as Dictionary
			else:
				var rsuc_v: Variant = rch.get("success")
				if not (rsuc_v is Dictionary):
					return {}
				var m_suc: Variant = _materialize_dyn_effects((rsuc_v as Dictionary).get("effects"), dc["suc_base"] as Array, suc_dyn, lt_loss_max, lt_max, tv_max)
				if m_suc == null:
					return {}
				suc_out = _wrap_outcome(dc["suc_out"] as Dictionary, m_suc as Array)
			var fail_dyn: Array = dc["fail_dyn"] as Array
			var fail_out: Dictionary
			if fail_dyn.is_empty():
				fail_out = dc["fail_out"] as Dictionary
			else:
				var rsuc_fb: Variant = rch.get("success")
				var rfail_v: Variant = rch.get("failure", rsuc_fb)
				if not (rfail_v is Dictionary):
					return {}
				var m_fail: Variant = _materialize_dyn_effects((rfail_v as Dictionary).get("effects"), dc["fail_base"] as Array, fail_dyn, lt_loss_max, lt_max, tv_max)
				if m_fail == null:
					return {}
				fail_out = _wrap_outcome(dc["fail_out"] as Dictionary, m_fail as Array)
			var ch_new := {"orig_idx": ci, "label": "", "tags": base_ch["tags"], "trait_badge": "", "check": chk_out, "always": alw_arr, "success": suc_out, "failure": fail_out}
			if base_ch.has("show_conditions"): ch_new["show_conditions"] = {}
			out_choices[ci] = ch_new
		if not free_ok: return {}
	var place_v: Variant = ctx.get("place")
	var sect_id: String = str(raw_ev.get("sect_id", ""))
	if sect_id == "":
		var sect_v: Variant = ctx.get("sect")
		if sect_v is Dictionary: sect_id = str((sect_v as Dictionary).get("id", ""))
	return _make_event_dict(
		base_e["ev_base"] as Dictionary, title, text_s,
		_clamp_text(raw_ev.get("log", ""), int(base_e["max_text"])), npc_id,
		str((place_v as Dictionary).get("id", "")) if place_v is Dictionary else "",
		sect_id, raw_ev.get("ground_tags"), out_choices
	)


static func _patch_sect_delta(
	sorted: Array, sorted_ords: PackedInt32Array, delta: Dictionary, ord_map: Dictionary, ord_next: int
) -> Array:
	var new_sorted: Array = sorted.duplicate()
	var new_ords: PackedInt32Array = sorted_ords.duplicate()
	var cur_ord_next: int = ord_next
	var to_add: Array = []
	for pid_k in delta:
		var d: Array = delta[pid_k] as Array
		var net: int = int(d[0])
		if net < -1 or net > 1:
			return []
		var pid: String = pid_k as String
		if net == 0:
			if is_same(d[1], d[2]):
				continue
			var ov_r: Variant = ord_map.get(pid)
			if ov_r == null:
				return []
			var oi_r: int = int(ov_r)
			var idx_r: int = _bsearch_ord(new_ords, oi_r)
			if idx_r < 0 or str((new_sorted[idx_r] as Dictionary)["id"]) != pid:
				return []
			new_sorted[idx_r] = d[2]
		elif net == -1:
			var ov_d: Variant = ord_map.get(pid)
			if ov_d == null:
				return []
			var oi_d: int = int(ov_d)
			var idx_d: int = _bsearch_ord(new_ords, oi_d)
			if idx_d < 0 or str((new_sorted[idx_d] as Dictionary)["id"]) != pid:
				return []
			new_sorted.remove_at(idx_d)
			new_ords.remove_at(idx_d)
		else:
			to_add.append([pid, d[2]])
	for item_v in to_add:
		var item: Array = item_v as Array
		var apid: String = item[0] as String
		var ov_a: Variant = ord_map.get(apid)
		var oi_a: int
		var assigned_new: bool = false
		if ov_a == null:
			oi_a = cur_ord_next
			cur_ord_next += 1
			ord_map[apid] = oi_a
			assigned_new = true
		else:
			oi_a = int(ov_a)
		var n_cur: int = new_ords.size()
		if n_cur == 0 or oi_a > new_ords[n_cur - 1]:
			new_sorted.append(item[1])
			new_ords.append(oi_a)
		else:
			var lo: int = 0
			var hi: int = n_cur
			while lo < hi:
				var mid: int = (lo + hi) >> 1
				if new_ords[mid] < oi_a:
					lo = mid + 1
				else:
					hi = mid
			if lo < n_cur and new_ords[lo] == oi_a:
				if assigned_new:
					ord_map.erase(apid)
				return []
			new_sorted.insert(lo, item[1])
			new_ords.insert(lo, oi_a)
	return [new_sorted, new_ords, cur_ord_next]


static func _bsearch_ord(ords: PackedInt32Array, target: int) -> int:
	var lo: int = 0
	var hi: int = ords.size() - 1
	while lo <= hi:
		var mid: int = (lo + hi) >> 1
		var v: int = ords[mid]
		if v == target:
			return mid
		elif v < target:
			lo = mid + 1
		else:
			hi = mid - 1
	return -1


static func _sect_delta_add(delta: Dictionary, pid: String, old_rec: Variant, new_rec: Variant, step: int) -> void:
	var dv: Variant = delta.get(pid)
	if dv == null:
		delta[pid] = [step, old_rec, new_rec]
		return
	var d: Array = dv as Array
	d[0] = int(d[0]) + step
	if step < 0:
		d[1] = old_rec
	else:
		d[2] = new_rec


## Persistent WeakRef-keyed sect-roster lookup returning `[sorted_members, next_ord_next, sorted_ords]`
## sorted in ascending [param ord_map] order. Validates pointer identity & eligibility in one pass
## and incrementally patches small roster deltas without full re-sorting.
static func season_sect_members(db: WorldDB, sect_id: String, ord_map: Dictionary, ord_next: int) -> Array:
	_ensure_evictor()
	var db_id: int = db.get_instance_id()
	var inh_view: Dictionary = db.inheritance_by_sect_view()
	var st: Dictionary = _live_entry(_sect_cache_by_db, db_id, db)
	if st.is_empty():
		_prune_weak_cache(_sect_cache_by_db, _MAX_DB_ENTRIES)
		st = {"obj_ref": weakref(db), "inh_ref": inh_view, "ord_ref": ord_map, "by_sect": {}}
		_sect_cache_by_db[db_id] = st
	elif not is_same(st["inh_ref"], inh_view) or not is_same(st["ord_ref"], ord_map):
		st["inh_ref"] = inh_view
		st["ord_ref"] = ord_map
		st["by_sect"] = {}
	var by_sect: Dictionary = st["by_sect"] as Dictionary
	var bv: Variant = inh_view.get(sect_id)
	var barr: Array = bv as Array if bv is Array else _EMPTY_ARR
	var bn: int = barr.size()
	var pl_id: String = db.player_id()
	var pl: Dictionary = db.peek_record("people", pl_id) if pl_id != "" else {}
	var pl_in: bool = (
		not pl.is_empty()
		and bool(pl.get("alive", false))
		and not bool(pl.get("is_beast", false))
		and pl.get("sect_id") == sect_id
	)
	var entry_v: Variant = by_sect.get(sect_id)
	if entry_v is Dictionary:
		var entry: Dictionary = entry_v as Dictionary
		if (
			pl_in == bool(entry["pl_in"])
			and pl_id == str(entry["pl_id"])
			and (not pl_in or is_same(pl, entry["pl_ref"]))
		):
			var snap: Array = entry["snap"] as Array
			var old_bn: int = snap.size()
			if absi(bn - old_bn) <= _MAX_SECT_DELTA:
				var snap_elig: PackedByteArray = entry["snap_elig"] as PackedByteArray
				var common_n: int = bn if bn < old_bn else old_bn
				var delta: Variant = null
				var changed_idxs: Array = []
				var too_big: bool = false
				for i in common_n:
					var p: Dictionary = barr[i]
					var old_p: Dictionary = snap[i]
					var same_p: bool = is_same(p, old_p)
					var el_now: int = 1 if (p["alive"] and p.get("sect_id") == sect_id and not p.get("is_beast")) else 0
					var el_old: int = snap_elig[i]
					if same_p and el_now == el_old:
						continue
					if delta == null:
						delta = {}
					var dd: Dictionary = delta as Dictionary
					if el_old == 1:
						var opid_v: Variant = old_p["id"]
						_sect_delta_add(dd, opid_v as String if opid_v is String else str(opid_v), old_p, null, -1)
					if el_now == 1:
						var pid_v: Variant = p["id"]
						_sect_delta_add(dd, pid_v as String if pid_v is String else str(pid_v), null, p, 1)
					changed_idxs.append([i, p, el_now])
					if dd.size() > _MAX_SECT_DELTA:
						too_big = true
						break
				if not too_big:
					if bn > old_bn:
						for i in range(old_bn, bn):
							var p_a: Dictionary = barr[i]
							if p_a["alive"] and p_a.get("sect_id") == sect_id and not p_a.get("is_beast"):
								if delta == null:
									delta = {}
								var paid_v: Variant = p_a["id"]
								_sect_delta_add(delta as Dictionary, paid_v as String if paid_v is String else str(paid_v), null, p_a, 1)
								changed_idxs.append([i, p_a, 1])
							else:
								changed_idxs.append([i, p_a, 0])
					elif bn < old_bn:
						for i in range(bn, old_bn):
							if snap_elig[i] == 1:
								var op_r: Dictionary = snap[i]
								if delta == null:
									delta = {}
								var orid_v: Variant = op_r["id"]
								_sect_delta_add(delta as Dictionary, orid_v as String if orid_v is String else str(orid_v), op_r, null, -1)
					if delta == null and bn == old_bn:
						return [entry["sorted"] as Array, ord_next, entry["sorted_ords"] as PackedInt32Array]
					var dd_ok: bool = delta == null or not (pl_in and (delta as Dictionary).has(pl_id))
					if dd_ok and (delta == null or (delta as Dictionary).size() <= _MAX_SECT_DELTA):
						var patched: Array = (
							[entry["sorted"] as Array, entry["sorted_ords"] as PackedInt32Array, ord_next]
							if delta == null
							else _patch_sect_delta(
								entry["sorted"] as Array, entry["sorted_ords"] as PackedInt32Array,
								delta as Dictionary, ord_map, ord_next
							)
						)
						if not patched.is_empty():
							if bn != old_bn or not changed_idxs.is_empty():
								entry["snap_elig"] = _EMPTY_U8
								if bn != old_bn:
									snap.resize(bn); snap_elig.resize(bn)
								for ch_v in changed_idxs:
									var ch: Array = ch_v as Array
									var cidx: int = ch[0]
									snap[cidx] = ch[1]; snap_elig[cidx] = ch[2]
								entry["snap_elig"] = snap_elig
							entry["sorted"] = patched[0]
							entry["sorted_ords"] = patched[1]
							return [patched[0] as Array, int(patched[2]), patched[1] as PackedInt32Array]
	var raw: Array = []
	var packed := PackedInt64Array()
	var snap_new: Array = []
	var snap_elig_new := PackedByteArray()
	if bn > 0:
		raw.resize(bn)
		packed.resize(bn)
		snap_new.resize(bn)
		snap_elig_new.resize(bn)
	var cnt: int = 0
	var cur_ord_next: int = ord_next
	for i in bn:
		var p: Dictionary = barr[i]
		snap_new[i] = p
		if p["alive"] and not p.get("is_beast") and p.get("sect_id") == sect_id:
			snap_elig_new[i] = 1
			var pid: Variant = p["id"]
			var ov: Variant = ord_map.get(pid)
			var oi: int
			if ov == null:
				oi = cur_ord_next
				cur_ord_next += 1
				ord_map[pid] = oi
			else:
				oi = int(ov)
			raw[cnt] = p
			packed[cnt] = (oi << 24) | cnt
			cnt += 1
		else:
			snap_elig_new[i] = 0
	if cnt != bn:
		raw.resize(cnt)
		packed.resize(cnt)
	if pl_in:
		var ov_p: Variant = ord_map.get(pl_id)
		var oi_p: int
		if ov_p == null:
			oi_p = cur_ord_next
			cur_ord_next += 1
			ord_map[pl_id] = oi_p
		else:
			oi_p = int(ov_p)
		var idx_p: int = raw.size()
		raw.append(pl)
		packed.append((oi_p << 24) | idx_p)
	var rn: int = raw.size()
	var sorted: Array
	var sorted_ords := PackedInt32Array()
	if rn == 0:
		sorted = raw
	elif rn == 1:
		sorted = raw
		sorted_ords.resize(1)
		sorted_ords[0] = packed[0] >> 24
	else:
		packed.sort()
		sorted = []
		sorted.resize(rn)
		sorted_ords.resize(rn)
		for i in rn:
			var pk: int = packed[i]
			sorted[i] = raw[pk & 0xFFFFFF]
			sorted_ords[i] = pk >> 24
	by_sect[sect_id] = {
		"sorted": sorted,
		"sorted_ords": sorted_ords,
		"snap": snap_new,
		"snap_elig": snap_elig_new,
		"pl_id": pl_id,
		"pl_in": pl_in,
		"pl_ref": pl if pl_in else null,
	}
	return [sorted, cur_ord_next, sorted_ords]


static func _merge_known_pending(
	recs: Array, ords: PackedInt32Array, pend_pk: PackedInt64Array, pend_recs: Array
) -> PackedInt32Array:
	var k_new: int = pend_recs.size()
	if k_new == 0: return ords
	if k_new > 1: pend_pk.sort()
	var old_n: int = recs.size()
	if old_n == 0 or (pend_pk[0] >> 24) > ords[old_n - 1]:
		recs.resize(old_n + k_new); ords.resize(old_n + k_new)
		for j in k_new:
			var pk: int = pend_pk[j]
			recs[old_n + j] = pend_recs[pk & 0xFFFFFF]; ords[old_n + j] = pk >> 24
		return ords
	if k_new == 1:
		var oi1: int = pend_pk[0] >> 24
		var lo: int = 0; var hi: int = old_n
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if ords[mid] < oi1: lo = mid + 1
			else: hi = mid
		recs.insert(lo, pend_recs[0]); ords.insert(lo, oi1)
		return ords
	recs.resize(old_n + k_new); ords.resize(old_n + k_new)
	var ia: int = old_n - 1; var ib: int = k_new - 1; var iw: int = old_n + k_new - 1
	var pb_ord: int = pend_pk[ib] >> 24
	while ib >= 0:
		if ia >= 0 and ords[ia] > pb_ord:
			recs[iw] = recs[ia]; ords[iw] = ords[ia]; ia -= 1
		else:
			recs[iw] = pend_recs[pend_pk[ib] & 0xFFFFFF]; ords[iw] = pb_ord; ib -= 1
			if ib >= 0: pb_ord = pend_pk[ib] >> 24
		iw -= 1
	return ords


static func _rebuild_known_event_recs(
	st: Dictionary,
	ev_tbl: Dictionary,
	ev_idx: Dictionary,
	living_d: Dictionary,
	ord_map: Dictionary,
	ord_next: int,
	cur_total: int,
	cur_next_id: int,
	cur_diff: int,
	cur_idx_size: int
) -> Array:
	var raw: Array = []
	var packed := PackedInt64Array()
	var kset := {}
	var cur_ord_next: int = ord_next
	for k in ev_idx:
		var p_v: Variant = living_d.get(k)
		if p_v == null:
			continue
		var p: Dictionary = p_v as Dictionary
		if not p["alive"] or p.get("is_beast"):
			continue
		var eb: Variant = ev_idx[k]
		if eb is Array and not (eb as Array).is_empty():
			kset[k] = true
			var ov: Variant = ord_map.get(k)
			var oi: int
			if ov == null:
				oi = cur_ord_next
				cur_ord_next += 1
				ord_map[k] = oi
			else:
				oi = int(ov)
			packed.append((oi << 24) | raw.size())
			raw.append(p)
	var n_s: int = raw.size()
	var sorted: Array = []
	var ords := PackedInt32Array()
	if n_s > 0:
		packed.sort()
		sorted.resize(n_s)
		ords.resize(n_s)
		for i in n_s:
			var pk: int = packed[i]
			sorted[i] = raw[pk & 0xFFFFFF]
			ords[i] = pk >> 24
	st["ev_tbl_ref"] = ev_tbl
	st["ev_idx_ref"] = ev_idx
	st["living_ref"] = living_d
	st["ord_map_ref"] = ord_map
	st["ev_total"] = cur_total
	st["ev_next_id"] = cur_next_id
	st["ev_diff"] = cur_diff
	st["ev_idx_size"] = cur_idx_size
	st["recs"] = sorted
	st["ords"] = ords
	st["kset"] = kset
	return [sorted, kset, cur_ord_next]


## Incrementally maintains living event-bearing NPCs in exact ascending [param ord_map] order.
## Returns `[recs, kset, next_ord_next]`. Avoids `ev_idx.keys()` on non-Spring ticks and avoids
## full rebuilds during Spring pruning by validating existing `recs` against `ev_idx` directly
## and scanning only newly allocated `"e<n>"` event records in `[prev_next_id, cur_next_id)`.
static func sync_known_event_recs(db: WorldDB, ord_map: Dictionary, ord_next: int) -> Array:
	_ensure_evictor()
	var db_id: int = db.get_instance_id()
	var ev_tbl: Dictionary = db.table_view("events")
	var cur_total: int = ev_tbl.size()
	var cur_next_id: int = db.next_id_of("events")
	var cur_diff: int = cur_next_id - cur_total
	var ev_idx: Dictionary = db.event_index_view()
	var cur_idx_size: int = ev_idx.size()
	var living_d: Dictionary = db.living_table_view()
	var st: Dictionary = _live_entry(_kn_cache_by_db, db_id, db)
	if st.is_empty():
		_prune_weak_cache(_kn_cache_by_db, _MAX_DB_ENTRIES)
		st = {"obj_ref": weakref(db)}
		_kn_cache_by_db[db_id] = st
		return _rebuild_known_event_recs(
			st, ev_tbl, ev_idx, living_d, ord_map, ord_next, cur_total, cur_next_id, cur_diff, cur_idx_size
		)
	var prev_next_id: int = int(st["ev_next_id"])
	var prev_diff: int = int(st["ev_diff"])
	var prev_idx_size: int = int(st["ev_idx_size"])
	if (
		not is_same(st["ev_tbl_ref"], ev_tbl)
		or not is_same(st["ev_idx_ref"], ev_idx)
		or not is_same(st["living_ref"], living_d)
		or not is_same(st["ord_map_ref"], ord_map)
		or cur_next_id < prev_next_id
		or cur_diff < prev_diff
		or cur_idx_size <= 128
		or prev_idx_size < 0
		or (cur_next_id - prev_next_id) > _MAX_TAIL_EVENTS
	):
		return _rebuild_known_event_recs(
			st, ev_tbl, ev_idx, living_d, ord_map, ord_next, cur_total, cur_next_id, cur_diff, cur_idx_size
		)
	var recs: Array = st["recs"] as Array
	var ords: PackedInt32Array = st["ords"] as PackedInt32Array
	st["ords"] = _EMPTY_I32
	var kset: Dictionary = st["kset"] as Dictionary
	var pruned: bool = cur_diff != prev_diff
	var w: int = 0
	var n_r: int = recs.size()
	if not pruned:
		for i in n_r:
			var p: Dictionary = recs[i]
			if p["alive"]:
				if w != i: recs[w] = p; ords[w] = ords[i]
				w += 1
			else:
				kset.erase(p["id"])
	else:
		for i in n_r:
			var p: Dictionary = recs[i]
			if p["alive"]:
				var pid: Variant = p["id"]
				var eb: Variant = ev_idx.get(pid)
				if eb is Array and not (eb as Array).is_empty() and not p.get("is_beast"):
					if w != i: recs[w] = p; ords[w] = ords[i]
					w += 1
				else:
					kset.erase(pid)
			else:
				kset.erase(p["id"])
	if w != n_r:
		recs.resize(w); ords.resize(w)
	var cur_ord_next: int = ord_next
	if cur_next_id > prev_next_id:
		var pend_pk := PackedInt64Array()
		var pend_recs: Array = []
		for n in range(prev_next_id, cur_next_id):
			var ev_v: Variant = ev_tbl.get("e" + str(n))
			if not (ev_v is Dictionary):
				if not pruned:
					return _rebuild_known_event_recs(
						st, ev_tbl, ev_idx, living_d, ord_map, ord_next, cur_total, cur_next_id, cur_diff, cur_idx_size
					)
				continue
			var ppl_v: Variant = (ev_v as Dictionary).get("people", null)
			if not (ppl_v is Array):
				continue
			for raw_pid in ppl_v as Array:
				if raw_pid == null or (raw_pid is String and kset.has(raw_pid)):
					continue
				var k: String = raw_pid as String if raw_pid is String else str(raw_pid)
				if k == "" or kset.has(k):
					continue
				var p_v: Variant = living_d.get(k)
				if p_v == null:
					continue
				var p: Dictionary = p_v as Dictionary
				if not p.get("alive") or p.get("is_beast"):
					continue
				var eb: Variant = ev_idx.get(k)
				if not (eb is Array) or (eb as Array).is_empty():
					continue
				kset[k] = true
				var ov: Variant = ord_map.get(k)
				var oi: int
				if ov == null:
					oi = cur_ord_next; cur_ord_next += 1; ord_map[k] = oi
				else:
					oi = int(ov)
				pend_pk.append((oi << 24) | pend_recs.size())
				pend_recs.append(p)
		if not pend_recs.is_empty():
			ords = _merge_known_pending(recs, ords, pend_pk, pend_recs)
	st["ev_total"] = cur_total
	st["ev_next_id"] = cur_next_id
	st["ev_diff"] = cur_diff
	st["ev_idx_size"] = cur_idx_size
	st["ords"] = ords
	return [recs, kset, cur_ord_next]
