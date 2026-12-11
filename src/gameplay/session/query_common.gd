extends RefCounted
## Shared pure-peek icon, visibility, and projection helpers for [GameQuery] and its collaborators.
##
## Holds zero `static var` mutable caches (ADR-0006, AC-GL-30) and zero back-references to
## [GameQuery] or [GameSession].


## Session-scoped ephemeral `ResourceLoader.exists()` memo stored inside non-serialized [member GameSession._read_cache]
## (zero `static var` per ADR-0006 & AC-GL-30).
static func icon_cache(s: Object) -> Dictionary:
	if s == null:
		return {}
	var ic_v: Variant = s._read_cache.get("_icon_exists", null)
	if ic_v is Dictionary:
		return ic_v as Dictionary
	var ic: Dictionary = {}
	s.cache_put("_icon_exists", ic)
	return ic


## Memoized resource existence check using session-scoped [param cache_dict].
static func res_exists(path: String, cache_dict: Dictionary, check_file: bool = false) -> bool:
	var hit: Variant = cache_dict.get(path, null)
	if hit != null:
		return bool(hit)
	var ok: bool = ResourceLoader.exists(path) or (check_file and FileAccess.file_exists(path))
	cache_dict[path] = ok
	return ok


## Safe dictionary coercion helper returning an empty dictionary for non-Dictionary values.
static func as_dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


## True when place record [param p] is visible to the player (not hidden, and known or current location).
static func shown(s: Object, p: Dictionary) -> bool:
	if bool(p.get("hidden", false)):
		return false
	return s.knowledge == null or str(p.id) == str(s.player.location_id) or s.knowledge.knows_place(str(p.id))


## Unique named artifact identifiers currently slotted in [param placed] (`base` + `extra`).
static func equipped_named_ids(db: WorldDB, placed: Dictionary) -> Array:
	if db == null:
		return []
	var seen: Dictionary = {}
	var out: Array = []
	for iid in Array(placed.get("base", [])) + Array(placed.get("extra", [])):
		var rec: Dictionary = db.get_record("items", str(iid))
		var nid: String = str(rec.get("named", ""))
		if nid != "" and not seen.has(nid):
			seen[nid] = true
			out.append(nid)
	return out


## Computes Cave Abode work construction or upgrade pricing for [param id] at [param level] and grade [param g].
static func abode_price(gd: GameData, id: String, level: int, g: int) -> Dictionary:
	var c: Dictionary = MapWorks.cost(gd, id, level)
	c["lt"] = int(round(float(c.lt) * CaveAbode.price_mult(gd, g, level)))
	return c




## Read-only. Current season's focus time spent on timed interactions and remaining focus yield (GDD Rule 4).
## Returns [code]{used, remaining, pct}[/code] as a copy; never mutates session state.
static func season_focus_yield(s: Object) -> Dictionary:
	if s == null:
		return {"used": 0.0, "remaining": 1.0, "pct": 100}
	var used: float = clampf(s.season_time_used, 0.0, 1.0)
	var rem: float = InteractionRules.focus_yield_share(used)
	return {
		"used": used,
		"remaining": rem,
		"pct": int(roundf(rem * 100.0)),
	}


## The painted icon of combat art [param art_id] (assets/icons/arts/art_<slug>.png), or "" when none is installed.
static func art_icon(art_id: String, icon_cache: Dictionary = {}) -> String:
	var slug: String = art_id.strip_edges().replace("-", "_").to_lower()
	if slug == "":
		return ""
	var path: String = "res://assets/icons/arts/art_%s.png" % slug
	if res_exists(path, icon_cache, true):
		return path
	return ""


## Stateless lookup of parent art id for an inline art effect id (`combat_library.json` `arts[aid].effects[].id`).
static func _inline_effect_parent_art(gd: GameData, body: String, record_id: String) -> String:
	var arts: Dictionary = gd.file("combat_library").get("arts", {})
	var fallback: String = ""
	for aid in arts:
		var rec: Variant = arts[aid]
		if not (rec is Dictionary):
			continue
		for ef in Array((rec as Dictionary).get("effects", [])):
			if ef is Dictionary:
				var eid: String = str((ef as Dictionary).get("id", ""))
				if eid == body:
					return str(aid)
				if fallback == "" and eid == record_id:
					fallback = str(aid)
	return fallback


## The Effect a fight record id belongs to (combat_effects.json): a record id is "eff:<Effect name>" with an optional
## suffix (" phase 2", " (closes)", " closes"), so the longest Effect name it starts with is its Effect. Returns {name,
## rule} plus art_id and art_icon (when non-empty) for inline art effects; an unknown id comes back as its own name
## with no rule.
static func effect_of(gd: GameData, record_id: String) -> Dictionary:
	var body: String = record_id.trim_prefix("eff:")
	var lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var best: String = ""
	for name in lib:
		var n: String = str(name)
		if n.length() > best.length() and (body == n or body.begins_with(n + " ")):
			best = n
	var out: Dictionary = {"name": body, "rule": ""} if best == "" else {"name": best, "rule": str(lib[best].get("rule", ""))}
	var parent_art: String = _inline_effect_parent_art(gd, body, record_id)
	if parent_art != "":
		out["art_id"] = parent_art
		var aicon: String = art_icon(parent_art)
		if aicon != "":
			out["art_icon"] = aicon
	return out


## The painted icon of technique definition [param d] (tools/asset-pipeline/icons/gen_tech_icons.py): its own
## assets/icons/techniques/tech_<tech_id>.png when one was painted for it, else the type's
## tech_<kind>_<element>_<band>.png (kind main / secret / body; element the one it names, "multi" for several; band low
## for Hoàng and Huyền giai, high for Địa and Thiên). "" when neither exists.
static func tech_icon(d: Dictionary, icon_cache: Dictionary = {}) -> String:
	var tid: String = str(d.get("tech_id", d.get("id", ""))).replace("-", "_").to_lower()
	if tid != "":
		var own: String = "res://assets/icons/techniques/tech_%s.png" % tid
		if res_exists(own, icon_cache):
			return own
	var kind: String = str(d.get("tech_kind", "main"))
	var els: Array = Array(d.get("names", d.get("elements", [])))
	var el: String = "body" if kind == "body" else (str(els[0]) if els.size() == 1 else "multi")
	if not el in ["kim", "moc", "thuy", "hoa", "tho", "multi", "body"]:
		el = "multi"
	var band: String = "high" if int(d.get("tier", 0)) >= 2 else "low"
	var path: String = "res://assets/icons/techniques/tech_%s_%s_%s.png" % [kind if kind in ["main", "secret", "body"] else "main", el, band]
	return path if res_exists(path, icon_cache) else ""


## The painted icon of item record [param it] (tools/asset-pipeline/icons/gen_item_icons.py): res:// path of
## assets/icons/items/<kind>_<template>.png (an artifact by its base, or a named legendary one by its own
## named_<id>.png; a công pháp manual by its first element), or "" when the template has none yet.
static func item_icon(it: Dictionary, icon_cache: Dictionary = {}) -> String:
	var k: String = str(it.get("kind", ""))
	var key: String = ""
	match k:
		"artifact":
			key = "artifact_" + str(it.get("base", ""))
			var named_id: String = str(it.get("named", ""))
			if named_id != "":   # a named item's own icon, or none yet: the placeholder, never its base's
				var named: String = "res://assets/icons/items/named_%s.png" % named_id
				return named if res_exists(named, icon_cache) else ""
		"cong_phap":
			if str(it.get("tech_id", "")) != "":
				var ticon: String = tech_icon(it, icon_cache)
				if ticon != "":
					return ticon
			var els: Array = Array(it.get("elements", it.get("names", [])))
			var e: String = str(els[0]).to_lower() if not els.is_empty() else ""
			key = "cong_phap_" + str({"metal": "kim", "wood": "moc", "water": "thuy", "fire": "hoa", "earth": "tho"}.get(e, e))
		"diagram_manual":   # one painted icon for every formation manual (a rolled scroll with a glowing array)
			key = "diagram_manual"
		"talisman":
			var tpl: String = str(it.get("template", ""))
			if bool(it.get("is_phu_bao", false)) or tpl == "phu_bao":
				key = "talisman_phu_bao"
			else:
				key = "talisman_" + tpl
		"talisman_pattern":
			var ptpl: String = str(it.get("template", it.get("template_id", "")))
			if bool(it.get("is_phu_bao_pattern", false)) or ptpl.begins_with("phu_bao") or ptpl.begins_with("pb_"):
				key = "talisman_phu_bao"
			else:
				key = "talisman_" + ptpl
		_:
			key = "%s_%s" % [k, str(it.get("template", ""))]
	var path: String = "res://assets/icons/items/%s.png" % key
	if res_exists(path, icon_cache):
		return path
	return "res://assets/icons/items/cong_phap_.png" if k == "cong_phap" and res_exists("res://assets/icons/items/cong_phap_.png", icon_cache) else ""


## Resolves the painted portrait path for a Spirit Beast record [param rec]: returns an explicit
## [code]portrait_path[/code] when set and present, else the authored cast portrait
## [code]res://assets/portraits/cast/<cast_key>.webp[/code] (from [code]cast_key[/code] or
## [code]key[/code]). Returns [code]""[/code] for unpainted/wild beasts so callers preserve
## [PlaceholderArt] stripes.
static func beast_portrait_path(rec: Dictionary, icon_cache: Dictionary = {}) -> String:
	var explicit_path: String = str(rec.get("portrait_path", ""))
	if explicit_path != "" and res_exists(explicit_path, icon_cache):
		return explicit_path
	var ck: String = str(rec.get("cast_key", ""))
	if ck == "":
		ck = str(rec.get("key", ""))
	if ck != "":
		var p: String = "res://assets/portraits/cast/%s.webp" % ck
		if res_exists(p, icon_cache):
			return p
	return ""


const PORTRAIT_YOUNG_MAX_AGE := 24.0
const PORTRAIT_OLD_LIFESPAN_FRAC := 0.92
const CANON_OLD_CAST := {
	"mac_quy_khu": true,
	"thoi_khinh_hong": true,
	"ngu_tran_bac": true,
	# Verified CL >= 5 living human cast whose P0 portrait is already canonically elderly (49 keys):
	"lu_tan_ha": true,
	"bo_toa_tuyet": true,
	"bo_tan_chieu": true,
	"ha_thinh_tung": true,
	"su_ngung_mac": true,
	"tong_toa_van": true,
	"uy_dan_duong": true,
	"phi_thoa_y": true,
	"thai_le_tuyet": true,
	"chung_tan_huong": true,
	"nhiem_thanh_lam": true,
	"diem_tu_to": true,
	"dong_hong_lo": true,
	"mai_le_tuyen": true,
	"tuong_bach_luyen": true,
	"ham_tan_chung": true,
	"khau_thien_tu": true,
	"lang_mac_khanh": true,
	"mai_thu_dien": true,
	"mao_khai_dan": true,
	"phung_xich_kim": true,
	"quy_thu_luy": true,
	"ta_cuu_duong": true,
	"tieu_thua_am": true,
	"tuong_lau_thanh": true,
	"can_tung_han": true,
	"ha_tinh_can": true,
	"phan_co_dang": true,
	"ta_thanh_thuoc": true,
	"muc_tiem_uyen": true,
	"bang_lanh_toi": true,
	"bao_nham_tinh": true,
	"bao_thu_xuong": true,
	"boc_tram_chu": true,
	"cat_chau_nuong": true,
	"cu_thuy_bach": true,
	"duong_kho_chi": true,
	"tiet_han_mai": true,
	"uong_muc_dich": true,
	"quan_hoai_son": true,
	"diem_hai_tao": true,
	"kien_muc_hai": true,
	"tong_thoi_kim": true,
	"boc_thu_chung": true,
	"khong_duong_quy": true,
	"quach_tiep_van": true,
	"su_truong_ngam": true,
	"tat_hanh_vu": true,
	"tram_tich_duong": true,
	# Newly audited Stage 4C + CL>=5 living human cast whose P0 portrait is already elderly (56 keys):
	"co_da_lan": true,
	"tham_bac_than": true,
	"le_tieu_hon": true,
	"do_tinh_ha": true,
	"hang_da_boi": true,
	"nhiep_co_tan": true,
	"tan_thien_ly": true,
	"nhac_hoa_bi": true,
	"khong_da_hanh": true,
	"tra_ham_tuyen": true,
	"luc_ke_dien": true,
	"ngo_bat_tan": true,
	"tu_binh_quyen": true,
	"giai_bach_bo": true,
	"khuyet_van_ha": true,
	"nham_do_han": true,
	"on_trong_luong": true,
	"phi_nhan_tam": true,
	"pho_am_huong": true,
	"tang_mong_kien": true,
	"thoi_duong_giac": true,
	"bao_te_hai": true,
	"kha_thuy_cung": true,
	"lang_dap_tuyet": true,
	"pham_thu_dien": true,
	"tang_bach_thong": true,
	"uc_diep_thanh": true,
	"lu_doc_dieu": true,
	"quan_vu_thanh": true,
	"bac_hai_am": true,
	"cu_luc_truc": true,
	"diep_to_quyen": true,
	"doan_thanh_lang": true,
	"hau_bach_chu": true,
	"hinh_thu_tinh": true,
	"khoai_thiet_ung": true,
	"la_trac_thach": true,
	"luc_thanh_sam": true,
	"nhiep_co_dang": true,
	"nhiep_tan_sa": true,
	"on_thu_dang": true,
	"su_hoanh_duc": true,
	"ta_khac_thach": true,
	"thien_thua_cu": true,
	"tu_khong_hac_nien": true,
	"ve_van_co": true,
	"yen_hoi_do": true,
	"yen_thu_hong": true,
	"nghieu_vong_kinh": true,
	"bo_hanh_lam": true,
	"diem_lac_nhan": true,
	"do_suong_nhi": true,
	"hinh_trong_son": true,
	"ho_truong_pham": true,
	"sai_mo_kiem": true,
	"thieu_ngan_hong": true,
}


## What a portrait is chosen from ([PortraitPicker], user decision 2026-11-24 "Set + special characters"),
## from raw data alone: [param p] a person record (or the player's [code]to_dict[/code]), [param sect]
## their sect record ([code]{}[/code] when loose). Returns a fresh Dictionary copy.
static func portrait_fields(gd: GameData, p: Dictionary, sect: Dictionary) -> Dictionary:
	var cast_key: String = str(p.get("cast_key", ""))
	var ri: int = int(p.get("realm_index", 0))
	var lifespan: float = maxf(1.0, float(gd.realm(ri).get("lifespan", 120.0)))
	var age: float = float(p.get("age", 16.0))
	var frac: float = age / lifespan
	var ao_v: Variant = p.get("aged_old", false)
	var aged_old: bool = (
		(ao_v is bool and (ao_v as bool))
		or CANON_OLD_CAST.has(cast_key)
		or frac >= PORTRAIT_OLD_LIFESPAN_FRAC
	)
	var look: String = "elder" if aged_old else ("youth" if age < PORTRAIT_YOUNG_MAX_AGE else "prime")
	var base_stage: int = 0
	if cast_key != "":
		if CANON_OLD_CAST.has(cast_key):
			base_stage = 2
		elif p.has("born_year"):
			base_stage = 0 if (1200 - int(p.get("born_year", 1184))) < int(PORTRAIT_YOUNG_MAX_AGE) else 1
	var dress: String = (
		"loose"
		if sect.is_empty()
		else (
			str(sect.get("key", ""))
			if str(sect.get("kind", "")) == "great"
			else "minor_" + str(sect.get("alignment", "trung"))
		)
	)
	var alive_v: Variant = p.get("alive", true)
	var alive_b: bool = true if alive_v == null else (alive_v is bool and (alive_v as bool))
	return {
		"id": str(p.get("id", "")),
		"cast": cast_key,
		"sex": "f" if str(p.get("gender", "male")) == "female" else "m",
		"look": look,
		"dress": dress,
		"tier": "high" if ri >= 2 else "low",
		"alive": alive_b,
		"realm": ri,
		"age": int(age),
		"lifespan_frac": frac,
		"aged_old": aged_old,
		"base_stage": base_stage,
	}


## Pure-peek [method portrait_fields] for person record [param p] using [param s]'s [GameData] and [WorldDB].
static func portrait_of(s: Object, p: Dictionary) -> Dictionary:
	if s == null or s.gd == null or s.db == null:
		return {}
	var sid: String = str(p.get("sect_id", ""))
	var sect: Dictionary = s.db.peek_record("sects", sid) if sid != "" else {}
	return portrait_fields(s.gd, p, sect)


