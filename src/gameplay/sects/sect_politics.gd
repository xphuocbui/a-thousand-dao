class_name SectPolitics
extends RefCounted

## The politics between sects (design/gdd/sects.md rules 3-6, 12-13, 16-18 and States; Formulas F5, F5b, F6, F7, F8,
## F9, F18): each season the dials move toward their need, attitudes between sects move toward their target, pacts and
## feuds form and end, feuds become wars, wars resolve on strength, a won war moves a site, a vassal or a region (the
## map follows through [MapChange]), and vassals' loyalty moves and a Defiant vassal acts. Values are
## sects_members.json's [code]politics[/code] block. Draws come from a stream keyed on the game seed, season and pair,
## so a reload resolves the same.
##
## State: each sect record keeps [code]attitude[/code] {sect id: A}, [code]grudge[/code] {sect id: g},
## [code]relation[/code] {sect id: "peace" | "pact" | "feud" | "war" | "truce"}, [code]truce[/code] {sect id: seasons
## left}, [code]wars[/code] [sect ids], [code]s0[/code] (its strength at the start), [code]state[/code] (Thriving /
## Steady / Strained / Collapsing / Fallen) and, for a vassal, [code]loyalty[/code] and [code]loyalty_state[/code].
## The wars themselves are the world record [code]w_wars[/code].
##
## Usage:
## [codeblock]
## SectPolitics.setup(gd, db)                       # once, at world generation
## var news := SectPolitics.season(gd, db, money, year, season, seed)
## [/codeblock]

const WARS := "w_wars"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _REL_NAMES: PackedStringArray = ["peace", "pact", "feud", "war", "truce"]

static var _att_mat_buf := PackedFloat64Array()
static var _rel_mat_buf := PackedByteArray()
static var _grudge_mat_buf := PackedFloat64Array()
static var _truce_mat_buf := PackedInt32Array()

# The season's map facts, built once by [method _begin] (region adjacency by continent id, and each sect's held
# regions), so the pairwise formulas do not re-read the continent.
static var _adj: Dictionary = {}
static var _adj_gd_id: int = 0
static var _held: Dictionary = {}
static var _for_db: int = 0   # the world the cache was built for: another world rebuilds it
static var _bp: Dictionary = {}   # this season's balance-of-power term toward the strongest great sect {sect id: bp}
static var _pulls: Dictionary = {}   # persistent per-world leader pulls cache: sid -> [leader_id, gained_n, coping_s, health_n, pulls_dict]
static var _season_key: int = 0
static var _seed_s: String = ""
static var _fr: Dictionary = {}   # this season's site friction by pair "<id>|<id>" (F7)
static var _site_v: Dictionary = {}   # continent region id -> its resource sites' base output a season (F7's friction)
static var _site_v_db: int = 0
static var _site_v_nplaces: int = -1
# Precomputed G x G borders and site-friction matrices, rebuilt only when region holders or site_v change.
static var _mat_gd_id: int = 0
static var _mat_db_id: int = 0
static var _mat_holders := PackedStringArray()
static var _mat_valid: bool = false
static var _great_idx: Dictionary = {}   # holder sect id -> matrix index 0.._great_n-1
static var _great_n: int = 0
static var _borders_mat := PackedInt32Array()
static var _fr_mat := PackedFloat64Array()
# Per-season memo for pulls_of() (cleared at end of season(); invalidated on _grant_leader()).
static var _season_pulls: Dictionary = {}
static var _in_season_db: int = 0
## Number of living cultivators killed by war losses during the most recent [method season] call (for S4 intake count).
static var last_war_deaths: int = 0
## Records of living cultivators killed by war losses during the most recent [method season] call (for S2->S7 counters).
static var last_war_dead_recs: Array = []
## Records of any founders who joined a newly founded minor sect during [method season] (for S2->S7 counters).
static var last_founded_founders: Array = []
static var _evictor_registered: bool = false


static func _ensure_evictor_registered() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"SectPolitics", Callable(SectPolitics, "evict_db_cache"))


## Evicts all cached per-WorldDB state for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0:
		return
	if _for_db == db_id:
		_for_db = 0
		_held = {}
		_bp = {}
		_pulls = {}
		_fr = {}
		_season_key = 0
		_seed_s = ""
		_fallen = {}
		last_war_deaths = 0
		last_war_dead_recs = []
		last_founded_founders = []
	if _site_v_db == db_id:
		_site_v_db = 0
		_site_v_nplaces = -1
		_site_v = {}
	if _mat_db_id == db_id:
		_mat_db_id = 0
		_mat_gd_id = 0
		_mat_valid = false
		_mat_holders.clear()
		_great_idx = {}
		_great_n = 0
		_borders_mat.clear()
		_fr_mat.clear()
	if _in_season_db == db_id:
		_in_season_db = 0
		_season_pulls = {}


## Invalidates cached site value and border-matrix caches for [param db].
static func invalidate_site_v(db: WorldDB) -> void:
	var did: int = db.get_instance_id()
	if _site_v_db == did:
		_site_v_nplaces = -1
	if _mat_db_id == did:
		_mat_valid = false


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file("sects_members").get("politics", {})


static func _ck_cfg(gd: GameData) -> Dictionary:
	return _cfg(gd).get("compact_keeper", {})


static func _is_compact_keeper(s: Dictionary) -> bool:
	return str(s.get("doctrine", "")) == "compact_keeper"


static func _begin(gd: GameData, db: WorldDB) -> void:
	_ensure_evictor_registered()
	var new_db: int = db.get_instance_id()
	if _for_db != new_db:
		_for_db = new_db
		_pulls = {}
		_mat_valid = false
	_bp = {}   # set again by season() once the strengths are known
	var gid: int = gd.get_instance_id()
	var adj_rebuilt: bool = false
	if _adj_gd_id != gid or _adj.is_empty() or not is_instance_id_valid(_adj_gd_id) or not is_same(instance_from_id(_adj_gd_id), gd):
		_adj = {}
		for r in gd.file(ContinentData.DATA_FILE).get("regions", []):
			var nbs: Array = []
			for n in r.get("neighbours", []):
				nbs.append(int(n.region))
			_adj[int(r.id)] = nbs
		_adj_gd_id = gid
		adj_rebuilt = true
	var regions: Array = db.all("regions")
	var n_reg: int = regions.size()
	var holders_changed: bool = not _mat_valid or _mat_db_id != new_db or _mat_gd_id != gid or adj_rebuilt or _mat_holders.size() != n_reg
	if not holders_changed:
		for ri in n_reg:
			if str((regions[ri] as Dictionary).get("holder", "")) != _mat_holders[ri]:
				holders_changed = true
				break
	var n_pl: int = db.count("places")
	var need_site_v: bool = _site_v_db != new_db or _site_v_nplaces != n_pl
	if not holders_changed and not need_site_v:
		return
	var cid_of := {}
	if holders_changed:
		_held = {}
		_mat_holders.resize(n_reg)
		for ri in n_reg:
			var r: Dictionary = regions[ri]
			var h: String = str(r.get("holder", ""))
			_mat_holders[ri] = h
			var hdict: Variant = _held.get(h)
			if hdict == null:
				hdict = {}
				_held[h] = hdict
			var rcid: int = int(r.get("continent_id", -1))
			(hdict as Dictionary)[rcid] = true
			if need_site_v:
				cid_of[str(r.id)] = rcid
	elif need_site_v:
		for ri in n_reg:
			var r: Dictionary = regions[ri]
			cid_of[str(r.id)] = int(r.get("continent_id", -1))
	if need_site_v:
		_site_v = {}   # F7's site friction: each region's resource sites, their base output a season in base value, summed
		var unit: Dictionary = gd.file(MapProduction.DATA_FILE).get("unit_value", {})
		for p in db.all("places"):
			var site: Dictionary = p.get("site", {})
			if site.is_empty() or bool(p.get("hidden", false)):
				continue
			var cid: int = int(cid_of.get(str(p.get("region_id", "")), -1))
			_site_v[cid] = float(_site_v.get(cid, 0.0)) + float(site.get("base_output", 0.0)) * float(unit.get(str(site.get("resource", "")), 1.0))
		_site_v_db = new_db
		_site_v_nplaces = n_pl
	_fr = {}
	# Rebuild G x G borders and site-friction matrices for all non-empty region holders
	var holder_ids: Array = []
	for hk in _held:
		var hs: String = str(hk)
		if hs != "":
			holder_ids.append(hs)
	holder_ids.sort()
	var g_n: int = holder_ids.size()
	_great_n = g_n
	_great_idx = {}
	for i in g_n:
		_great_idx[holder_ids[i]] = i
	_borders_mat.resize(g_n * g_n)
	_borders_mat.fill(0)
	_fr_mat.resize(g_n * g_n)
	_fr_mat.fill(0.0)
	var c: Dictionary = _cfg(gd)
	var fr_max: float = float(c.get("fr_max", 0.0))
	var fr_v_half: float = float(c.get("fr_v_half", 0.0))
	for ia in g_n:
		var ha: Dictionary = _held[holder_ids[ia]]
		for ib in range(ia + 1, g_n):
			var hb: Dictionary = _held[holder_ids[ib]]
			var bord_ab: int = 0
			var v_sum: float = 0.0
			for cid in ha:
				var hit_b: bool = false
				for nb in _adj.get(cid, []):
					if hb.has(int(nb)):
						bord_ab += 1
						hit_b = true
				if hit_b:
					v_sum += float(_site_v.get(cid, 0.0))
			var bord_ba: int = 0
			for cid in hb:
				var hit_a: bool = false
				for nb in _adj.get(cid, []):
					if ha.has(int(nb)):
						bord_ba += 1
						hit_a = true
				if hit_a:
					v_sum += float(_site_v.get(cid, 0.0))
			_borders_mat[ia * g_n + ib] = bord_ab
			_borders_mat[ib * g_n + ia] = bord_ba
			if v_sum > 0.0 and fr_v_half > 0.0:
				var fr_v: float = float(roundi(fr_max * (1.0 - pow(2.0, -v_sum / fr_v_half))))
				_fr_mat[ia * g_n + ib] = fr_v
				_fr_mat[ib * g_n + ia] = fr_v
	_mat_gd_id = gid
	_mat_db_id = new_db
	_mat_valid = true


static func _active(db: WorldDB) -> Array:
	var out: Array = []
	for s in db.all("sects"):
		if str(s.get("status", "")) == "active":
			out.append(s)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


static func _greats(db: WorldDB) -> Array:
	var out: Array = []
	for s in _active(db):
		if str(s.get("kind", "")) == "great":
			out.append(s)
	return out


## Once at world generation: attitudes start at their target, authored grudges (World Generation rule 7) are loaded,
## every pair starts at peace (or feud where the attitude is already below the feud line), and each great sect's
## starting strength S0 is stored (F9's seat protection).
static func setup(gd: GameData, db: WorldDB, grudges: Array = []) -> void:
	var by_key := {}
	for s in db.all("sects"):
		by_key[str(s.get("key", ""))] = str(s.id)
	_begin(gd, db)
	var sects := _active(db)
	for s in sects:
		s["attitude"] = {}
		s["grudge"] = {}
		s["relation"] = {}
		s["truce"] = {}
		s["wars"] = []
		if str(s.get("kind", "")) == "minor":
			var loy = s.get("loyalty", null)
			s["loyalty"] = 60.0 if loy == null else float(loy)
			s["loyalty_state"] = loyalty_state(gd, float(s.loyalty))
	for g in grudges:
		var a: String = str(by_key.get(str(g.pair[0]), ""))
		var b: String = str(by_key.get(str(g.pair[1]), ""))
		if a == "" or b == "":
			continue
		db.get_record("sects", a).grudge[b] = float(g.g)
		db.get_record("sects", b).grudge[a] = float(g.g)
	var greats: Array = []
	for s in sects:
		if str(s.get("kind", "")) == "great":
			greats.append(s)
	var strength := strengths(gd, db, sects)
	_bp = _season_bp(db, strength, greats)
	_in_season_db = db.get_instance_id()
	_season_pulls = {}
	var c: Dictionary = _cfg(gd)
	var align_same: float = float(c.align_same)
	var align_opposed: float = float(c.align_opposed)
	var b_k: float = float(c.b_k)
	var feud_line: float = float(c.feud_line)
	var g_n: int = _great_n
	var b_mat: PackedInt32Array = _borders_mat
	var f_mat: PackedFloat64Array = _fr_mat
	var n_s: int = sects.size()
	var s_ids := PackedStringArray(); s_ids.resize(n_s)
	var s_align := PackedInt32Array(); s_align.resize(n_s)
	var align_extra := {"chinh": 0, "ma": 1, "trung": 2}
	var s_gidx := PackedInt32Array(); s_gidx.resize(n_s)
	var s_af := PackedFloat64Array(); s_af.resize(n_s)
	var s_ball := PackedFloat64Array(); s_ball.resize(n_s)
	var s_briv := PackedFloat64Array(); s_briv.resize(n_s)
	var s_bopp := PackedFloat64Array(); s_bopp.resize(n_s)
	var s_bfr := PackedFloat64Array(); s_bfr.resize(n_s)
	var s_bp := PackedFloat64Array(); s_bp.resize(n_s)
	for i in n_s:
		var s: Dictionary = sects[i]
		var sid: String = str(s.id)
		s_ids[i] = sid
		var al_s: String = str(s.get("alignment", ""))
		var ac_v: Variant = align_extra.get(al_s)
		if ac_v == null:
			var next_ac: int = align_extra.size()
			align_extra[al_s] = next_ac
			s_align[i] = next_ac
		else:
			s_align[i] = int(ac_v)
		s_gidx[i] = int(_great_idx.get(sid, -1)) if str(s.get("kind", "")) == "great" else -1
		var pl: Dictionary = pulls_of(gd, db, s)
		s_af[i] = float(pl.get("alignment_factor", 1.0))
		s_ball[i] = float(pl.get("bias_from_all", 0.0))
		var bd_d: Dictionary = pl.get("bias_dir", {})
		s_briv[i] = float(bd_d.get("rivals", 0.0))
		s_bopp[i] = float(bd_d.get("opposite", 0.0))
		s_bfr[i] = float(bd_d.get("from_righteous", 0.0))
		s_bp[i] = float(_bp.get(sid, 0.0))
	for i in n_s:
		var s: Dictionary = sects[i]
		var sid: String = s_ids[i]
		var att_d: Dictionary = s.attitude
		var rel_d: Dictionary = s.relation
		var gr_d: Dictionary = s.grudge
		var has_gr: bool = not gr_d.is_empty()
		var ai: int = s_align[i]
		var af_i: float = s_af[i]
		var briv_i: float = s_briv[i]
		var bopp_i: float = s_bopp[i]
		var is_chinh: bool = ai == 0
		var gi: int = s_gidx[i]
		var gi_row: int = gi * g_n
		for j in n_s:
			if i == j:
				continue
			var oid: String = s_ids[j]
			var aj: int = s_align[j]
			var al: float = 0.0
			var opp: bool = (ai == 0 and aj == 1) or (ai == 1 and aj == 0)
			if ai == aj:
				al = align_same
			elif opp:
				al = align_opposed
			al *= af_i
			var bord: int = 0
			var fr_v: float = 0.0
			if gi >= 0:
				var gj: int = s_gidx[j]
				if gj >= 0:
					var cell: int = gi_row + gj
					bord = b_mat[cell]
					fr_v = f_mat[cell]
			var pull: float = s_ball[j]
			if bord > 0:
				pull += briv_i
			if opp:
				pull += bopp_i
			if is_chinh:
				pull += s_bfr[j]
			var g_v: float = float(gr_d.get(oid, 0.0)) if has_gr else 0.0
			var tgt: float = al + b_k * bord + g_v + pull - s_bp[j] - fr_v
			att_d[oid] = tgt
			rel_d[oid] = "feud" if tgt <= feud_line else "peace"
		s["s0"] = float(strength.get(sid, 0.0))
	_in_season_db = 0
	_season_pulls = {}
	_bp = {}
	for g in greats:   # rule 30: how many vassals each territory starts with
		g["minor_start"] = SectEconomy.vassals(db, g).size()
	db.put("world", {"id": WARS, "wars": [], "next": 1})


## The loyalty state of a vassal at [param loy] (States: Loyal 60+, Restless 30-59, Defiant below the break line).
static func loyalty_state(gd: GameData, loy: float) -> String:
	var c: Dictionary = _cfg(gd)
	if loy >= float(c.loyal_line):
		return "loyal"
	if loy >= float(c.break_line):
		return "restless"
	return "defiant"


## F8: every active sect's war strength: mil_mult · Σ members · p_r, plus for a great sect lv · loy_f of each vassal's.
## When [param war_sects] and [param out_war_members] are supplied, also collects warring sects' living members in the
## same single pass over `db.living_raw()`, avoiding a duplicate 5,000-person scan in `_resolve_wars`.
# Collects living non-cast members of one warring sect sorted by (realm_index asc, id asc) using C++ String sort
# per realm bucket (avoids O(N log N) GDScript sort_custom lambda overhead) and prunes dead/departed entries from sect.members.
static func _sorted_war_members(db: WorldDB, sid: String) -> Array:
	var srec: Dictionary = db.get_record("sects", sid)
	var mem_ids: Array = srec.get("members", [])
	var buckets: Array = [[], [], [], [], []]
	var rec_by_id: Dictionary = {}
	if not mem_ids.is_empty():
		var live_ids: Array = []
		var pruned: bool = false
		for pid in mem_ids:
			var spid: String = str(pid)
			var p: Dictionary = db.peek_record("people", spid)
			if p.is_empty() or not bool(p.get("alive", false)) or str(p.get("sect_id", "")) != sid:
				pruned = true
				continue
			live_ids.append(spid)
			if not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)) and not p.has("cast_key"):
				var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
				(buckets[rl] as Array).append(spid)
				rec_by_id[spid] = p
		if pruned:
			srec["members"] = live_ids
	else:
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)) or p.has("cast_key"):
				continue
			if str(p.get("sect_id", "")) == sid:
				var spid: String = str(p.id)
				var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
				(buckets[rl] as Array).append(spid)
				rec_by_id[spid] = p
	var out: Array = []
	for rl in 5:
		var b: Array = buckets[rl]
		if b.is_empty():
			continue
		if b.size() > 1:
			b.sort()   # Native C++ lexicographical String sort
		for spid in b:
			out.append(rec_by_id[spid])
	return out


## Computes relative faction strengths `{sect_id: float}` across active sects in [param db].
static func strengths(gd: GameData, db: WorldDB, active_opt: Variant = null, war_sects: Dictionary = {}, out_war_members: Variant = null, sect_realm_counts: Variant = null) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var p_r_arr: Array = c.p_r
	var p_r := PackedFloat64Array()
	p_r.resize(p_r_arr.size())
	for i in p_r_arr.size():
		p_r[i] = float(p_r_arr[i])
	var pr_max: int = p_r.size() - 1
	var own := {}
	var collect_war: bool = out_war_members is Dictionary and not war_sects.is_empty()
	var wm: Dictionary = out_war_members as Dictionary if collect_war else {}
	if sect_realm_counts is Dictionary:
		var src: Dictionary = sect_realm_counts as Dictionary
		for sid in src:
			var cnt: Array = src[sid]
			var s_val: float = 0.0
			for rl in mini(cnt.size(), p_r.size()):
				var n_r: int = int(cnt[rl])
				if n_r > 0:
					s_val += float(n_r) * p_r[rl]
			own[sid] = s_val
		if collect_war:
			for sid in war_sects:
				var wlist: Array = _sorted_war_members(db, str(sid))
				if not wlist.is_empty():
					wm[str(sid)] = wlist
	else:
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				own[sid] = float(own.get(sid, 0.0)) + p_r[clampi(int(p.get("realm_index", 0)), 0, pr_max)]
				if collect_war and war_sects.has(sid) and not p.has("cast_key"):
					var wl: Variant = wm.get(sid)
					if wl == null:
						wm[sid] = [p]
					else:
						(wl as Array).append(p)
		if collect_war:
			for sid in wm:
				var buckets: Array = [[], [], [], [], []]
				var rbi: Dictionary = {}
				for p in wm[sid] as Array:
					var spid: String = str(p.id)
					(buckets[clampi(int(p.get("realm_index", 0)), 0, 4)] as Array).append(spid)
					rbi[spid] = p
				var sorted_w: Array = []
				for rl in 5:
					var b: Array = buckets[rl]
					if b.size() > 1:
						b.sort()
					for spid in b:
						sorted_w.append(rbi[spid])
				wm[sid] = sorted_w
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var out := {}
	var m_k: float = float(c.m)
	var vassals_by_lord := {}
	var greats: Array = []
	for s in active:
		var sid: String = str(s.id)
		var m: float = 1.0 + m_k * float(s.get("levels", {}).get("military", 0))
		out[sid] = m * float(own.get(sid, 0.0))
		var sk: String = str(s.get("kind", ""))
		if sk == "great":
			greats.append(s)
		elif sk == "minor":
			var lid: String = str(s.get("lord_id", ""))
			if lid != "":
				var vl: Variant = vassals_by_lord.get(lid)
				if vl == null:
					vassals_by_lord[lid] = [s]
				else:
					(vl as Array).append(s)
	var lv_k: float = float(c.lv)
	var loy_f: Dictionary = c.loy_f
	for s in greats:
		var sid: String = str(s.id)
		var levy: float = 0.0
		for v in vassals_by_lord.get(sid, []):
			levy += lv_k * float(loy_f.get(str(v.get("loyalty_state", "loyal")), 0.0)) * float(out.get(str(v.id), 0.0))
		out[sid] = float(out[sid]) + levy
	return out


# Shared border regions between two great sects' territories (F7's borders).
static func _borders(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> int:
	if str(a.get("kind", "")) != "great" or str(b.get("kind", "")) != "great":
		return 0
	if _adj.is_empty() or _for_db != db.get_instance_id() or not _mat_valid:
		_begin(gd, db)
	var ia: Variant = _great_idx.get(str(a.id))
	var ib: Variant = _great_idx.get(str(b.id))
	if ia == null or ib == null:
		return 0
	return _borders_mat[int(ia) * _great_n + int(ib)]


## F7's site friction between great sects [param a] and [param b] (user decision 2026-11-21): round(fr_max · (1 −
## 2^(−V / V_half))), V the base value a season (base output × unit value) of the resource sites in a region either
## holds that borders a region the other holds. The same both ways; 0 for a pair that shares no border or is not two great sects.
static func friction(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary) -> float:
	if str(a.get("kind", "")) != "great" or str(b.get("kind", "")) != "great":
		return 0.0
	if _adj.is_empty() or _for_db != db.get_instance_id() or not _mat_valid:
		_begin(gd, db)
	var ia: Variant = _great_idx.get(str(a.id))
	var ib: Variant = _great_idx.get(str(b.id))
	if ia == null or ib == null:
		return 0.0
	return _fr_mat[int(ia) * _great_n + int(ib)]


## A sect's leader's Sects F15 pulls (NPC Traits), cached across seasons until leader or leader traits change.
static func pulls_of(gd: GameData, db: WorldDB, s: Dictionary) -> Dictionary:
	var sid: String = str(s.get("id", ""))
	var db_id: int = db.get_instance_id()
	if _in_season_db == db_id:
		var sp_hit: Variant = _season_pulls.get(sid)
		if sp_hit != null:
			return sp_hit as Dictionary
	var lid: String = str(s.get("leader_id", ""))
	var same_db: bool = _for_db == db_id
	if same_db:
		var cached: Variant = _pulls.get(sid)
		if cached is Array:
			var ca: Array = cached as Array
			if str(ca[0]) == lid:
				var head: Dictionary = db.peek_record("people", lid) if lid != "" else {}
				var nt: Dictionary = head.get("npc_traits", {})
				var gv: Variant = nt.get("gained", null)
				var gn: int = (gv as Array).size() if gv is Array else 0
				var hv: Variant = nt.get("health", null)
				var hn: int = (hv as Array).size() if hv is Array else (1 if hv is String and str(hv) != "" else 0)
				if int(ca[1]) == gn and int(ca[2]) == hn:
					var res_c: Dictionary = ca[3] as Dictionary
					if _in_season_db == db_id:
						_season_pulls[sid] = res_c
					return res_c
	var p := NpcTraits.leader_pulls(gd, db, s) if gd.registry.has_file(NpcTraits.FILE) else {}
	if same_db:
		var head2: Dictionary = db.peek_record("people", lid) if lid != "" else {}
		var nt2: Dictionary = head2.get("npc_traits", {})
		var gv2: Variant = nt2.get("gained", null)
		var gn2: int = (gv2 as Array).size() if gv2 is Array else 0
		var hv2: Variant = nt2.get("health", null)
		var hn2: int = (hv2 as Array).size() if hv2 is Array else (1 if hv2 is String and str(hv2) != "" else 0)
		_pulls[sid] = [lid, gn2, hn2, p]
	if _in_season_db == db_id:
		_season_pulls[sid] = p
	return p


## F7's target attitude of [param a] toward [param b].
static func attitude_target(gd: GameData, db: WorldDB, a: Dictionary, b: Dictionary, strength: Dictionary) -> float:
	var c: Dictionary = _cfg(gd)
	var al: float = 0.0
	var aa: String = str(a.get("alignment", ""))
	var ba: String = str(b.get("alignment", ""))
	if aa == ba:
		al = float(c.align_same)
	elif (aa == "chinh" and ba == "ma") or (aa == "ma" and ba == "chinh"):
		al = float(c.align_opposed)
	var pact: float = float(c.p_k) if str(a.get("relation", {}).get(str(b.id), "")) == "pact" else 0.0
	var g: float = float(a.get("grudge", {}).get(str(b.id), 0.0))
	# Sects F15: a's leader's alignment factor and bias pulls, and the regard others hold b's leader in (bias_all)
	var pa: Dictionary = pulls_of(gd, db, a)
	var pb: Dictionary = pulls_of(gd, db, b)
	al *= float(pa.get("alignment_factor", 1.0))
	var pull: float = float(pb.get("bias_from_all", 0.0))
	var bord: int = _borders(gd, db, a, b)
	var bd: Dictionary = pa.get("bias_dir", {})
	if bord > 0:   # a rival is a sect a shares a border with (the Cruel head's −10, F7's example)
		pull += float(bd.get("rivals", 0.0))
	if (aa == "chinh" and ba == "ma") or (aa == "ma" and ba == "chinh"):
		pull += float(bd.get("opposite", 0.0))
	if aa == "chinh":
		pull += float(pb.get("bias_dir", {}).get("from_righteous", 0.0))
	return al + float(c.b_k) * bord + pact + g + pull - _balance_of_power(db, b, strength) - friction(gd, db, a, b)


# F7's bp: toward the strongest great sect only, 1 per 10 % its strength exceeds the runner-up's (worked out once a
# season by [method _season_bp]).
static func _balance_of_power(db: WorldDB, b: Dictionary, strength: Dictionary) -> float:
	var did: int = db.get_instance_id()
	if (_in_season_db == did or not _bp.is_empty()) and _for_db == did:
		return float(_bp.get(str(b.id), 0.0))
	return float(_season_bp(db, strength).get(str(b.id), 0.0))


static func _season_bp(db: WorldDB, strength: Dictionary, greats_opt: Variant = null) -> Dictionary:
	var out := {}
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	if greats.size() < 2:
		return out
	var top1_id: String = ""
	var top1_s: float = -INF
	var top2_s: float = -INF
	for s in greats:
		var sid: String = str(s.id)
		var gs: float = float(strength.get(sid, 0.0))
		if gs > top1_s:
			top2_s = top1_s
			top1_s = gs
			top1_id = sid
		elif gs > top2_s:
			top2_s = gs
	if top2_s > 0.0:
		out[top1_id] = floorf((top1_s / top2_s - 1.0) / 0.10)
	return out


## F7's step from [param a_now] toward [param tgt].
static func attitude_step(gd: GameData, a_now: float, tgt: float, speed: Dictionary = {}) -> float:
	var d: float = tgt - a_now
	if absf(d) < 1e-9:
		return a_now
	# Sects F15's attitude speed: a leader's pull multiplies k_a toward hostility or toward friendship
	var k: float = float(_cfg(gd).k_a) * absf(d) * float(speed.get("hostile" if d < 0.0 else "friendly", 1.0))
	var stp: float = minf(5.0, minf(absf(d), maxf(1.0, float(roundi(k)) if k >= 0.0 else 1.0)))
	return a_now + signf(d) * stp


## One season of politics (States' steps 3, 5 and 6). Returns the ids of events logged.
static func season(gd: GameData, db: WorldDB, money: MoneyLedger, year: int, season_i: int, game_seed: String, sect_realm_counts: Variant = null) -> Array:
	last_war_deaths = 0
	last_war_dead_recs = []
	last_founded_founders = []
	var news: Array = []
	if not db.has_record("world", WARS):
		return news
	_begin(gd, db)
	_season_key = MapChange.abs_season(year, season_i)
	_seed_s = game_seed
	var active: Array = _active(db)
	var greats: Array = []
	for s in active:
		if str(s.get("kind", "")) == "great":
			greats.append(s)
		var head_id: String = str(s.get("leader_id", ""))
		var head: Dictionary = db.peek_record("people", head_id) if head_id != "" else {}
		if not head.is_empty():
			var nt: Dictionary = head.get("npc_traits", {})
			if not nt.is_empty():
				var had_g: int = (nt.get("gained") as Array).size() if nt.get("gained") is Array else 0
				var had_c: bool = nt.get("coping") is Dictionary and not (nt.get("coping") as Dictionary).is_empty()
				NpcTraits.fade(head, _season_key)
				var now_g: int = (nt.get("gained") as Array).size() if nt.get("gained") is Array else 0
				var now_c: bool = nt.get("coping") is Dictionary and not (nt.get("coping") as Dictionary).is_empty()
				if now_g != had_g or now_c != had_c:
					db.mark_s2_dirty(head_id)
	var wars_rec: Dictionary = db.get_record("world", WARS)
	var pre_war_sects := {}
	for w in wars_rec.get("wars", []):
		pre_war_sects[str(w.a)] = true
		pre_war_sects[str(w.d)] = true
	var pre_war_members: Dictionary = {}
	var strength := strengths(gd, db, active, pre_war_sects, pre_war_members, sect_realm_counts)
	_bp = _season_bp(db, strength, greats)
	_in_season_db = db.get_instance_id()
	_season_pulls = {}
	_set_states(gd, db, active)
	_set_dials(gd, db, strength, active, greats)
	news.append_array(_attitudes(gd, db, strength, year, season_i, active))
	_decay_compact_breach(gd, greats)
	var declared: Array = _declare_wars(gd, db, strength, year, season_i, greats)
	news.append_array(declared)
	if not declared.is_empty():
		for w in wars_rec.get("wars", []):
			for wsid in [str(w.a), str(w.d)]:
				if not pre_war_members.has(wsid):
					var wlist: Array = _sorted_war_members(db, wsid)
					if not wlist.is_empty():
						pre_war_members[wsid] = wlist
	news.append_array(_resolve_wars(gd, db, money, strength, year, season_i, game_seed, pre_war_members))
	news.append_array(_loyalty(gd, db, strength, year, season_i, active, greats))
	news.append_array(_found_sects(gd, db, money, year, season_i, game_seed, active, greats))
	_in_season_db = 0
	_season_pulls = {}
	return news


# Rule 30: in a great sect's territory that holds fewer minor sects than it started with, a strong loose cultivator may
# found one (a keyed chance a season): the seat is the territory's densest unclaimed place, the founder heads it and
# pays its starting treasury from their own purse (at most what they hold), and it becomes the great sect's vassal.
static func _found_sects(gd: GameData, db: WorldDB, money: MoneyLedger, year: int, season_i: int, game_seed: String, active_opt: Variant = null, greats_opt: Variant = null) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	var vassal_counts := {}
	for s in active:
		if str(s.get("kind", "")) == "minor":
			var lid: String = str(s.get("lord_id", ""))
			if lid != "":
				vassal_counts[lid] = int(vassal_counts.get(lid, 0)) + 1
	for g in greats:
		if int(vassal_counts.get(str(g.id), 0)) >= int(g.get("minor_start", 0)):
			continue
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("%s:found:%s:%d" % [game_seed, str(g.id), MapChange.abs_season(year, season_i)])
		if r.randf() >= float(c.found_chance):
			continue
		var regions := {}
		for reg in db.all("regions"):
			if str(reg.get("holder", "")) == str(g.id):
				regions[str(reg.id)] = true
		var place_region := {}
		var best_place: Dictionary = {}
		var best_d: float = -1.0
		for p in db.all("places"):
			place_region[str(p.id)] = str(p.get("region_id", ""))
			if not regions.has(str(p.get("region_id", ""))) or bool(p.get("hidden", false)) or str(p.get("sect_id", "")) != "":
				continue
			if not str(p.get("kind", "")) in ["village", "town", "peak", "gorge", "forest", "lake", "island"]:
				continue
			var dens: float = float(p.get("qi", {}).get("land_density", p.get("density", 1.0)))
			if dens > best_d:
				best_d = dens
				best_place = p
		if best_place.is_empty():
			continue
		var founder: Dictionary = {}
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)) or str(p.get("sect_id", "")) != "":
				continue
			if int(p.get("realm_index", 0)) < int(c.found_realm_min) or not regions.has(str(place_region.get(str(p.get("location_id", "")), ""))):
				continue
			if founder.is_empty() or int(p.realm_index) > int(founder.realm_index) or (int(p.realm_index) == int(founder.realm_index) and str(p.id) < str(founder.id)):
				founder = p
		if founder.is_empty():
			continue
		var names: Dictionary = gd.file("world_names")
		var taken := {}
		for s in db.all("sects"):
			taken[str(s.name)] = true
		var nm: String = ""
		for i in 20:
			nm = "%s %s" % [RngUtils.pick(r, names.sect_first), RngUtils.pick(r, names.sect_suffix)]
			if not taken.has(nm):
				break
		var lv: Dictionary = Dictionary(c.found_levels).duplicate()
		var rec := {"name": nm, "key": "founded_%d_%d_%s" % [year, season_i, str(g.id)], "kind": "minor", "alignment": str(g.get("alignment", "trung")),
			"specialty": "", "hq_place_id": str(best_place.id), "region_id": str(best_place.get("region_id", "")), "leader_id": str(founder.id),
			"members": [str(founder.id)], "status": "active", "founded_year": year, "levels": lv, "treasury": 0.0, "lord_id": str(g.id),
			"loyalty": 60.0, "loyalty_state": "loyal", "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
			"dials": Dictionary(gd.file("sects_members").get("default_dials", {})).duplicate()}
		var sid: String = db.add("sects", rec)
		var inv := {}
		var spend := {}
		for tr in SectEconomy.TRACKS:
			inv[tr] = SectEconomy.total_cost(gd, tr, float(lv.get(tr, 0)))
			spend[tr] = 0.0
		rec["invested"] = inv
		rec["spend"] = spend
		money.transfer("npc:%s" % founder.id, "sect:%s" % sid, float(c.found_treasury), "sect_founding")
		founder["sect_id"] = sid
		founder["sect_rank"] = str(gd.world_gen().sects.rank_ladder[-1])
		db.put("people", founder)
		last_founded_founders.append(founder)
		best_place["sect_id"] = sid
		best_place["holder"] = sid
		ProvinceBuildings.invalidate_bills(db)
		news.append(db.log_event(year, season_i, "sect_founded_new", "%s lập %s tại %s, quy phục %s." % [founder.get("name", founder.id), nm, best_place.name, g.name],
			[str(founder.id), sid, str(g.id)], [str(best_place.id)], []))
	return news


# States: Thriving (treasury >= R, no track fell lately), Strained (cannot cover next season's stipends), Collapsing
# (Strained 4 seasons in a row), else Steady.
static func _set_states(gd: GameData, db: WorldDB, active_opt: Variant = null) -> void:
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var rm: float = float(gd.file(WorldEconomy.FILE).money.reserve_mult)
	var collapse_s: int = int(_cfg(gd).collapse_seasons)
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	for s in active:
		var sid: String = str(s.id)
		var st_v: float = float(stip.get(sid, 0.0))
		var cost: float = st_v + float(s.get("cash_costs", 0.0))
		var tr: float = float(s.get("treasury", 0.0))
		var fell: bool = false
		var tt: Dictionary = s.get("track_trouble", {})
		for k in tt:
			if int(tt[k]) > 0:
				fell = true
				break
		var st: String = "steady"
		if tr < st_v:
			var sf: int = int(s.get("strained_for", 0)) + 1
			s["strained_for"] = sf
			st = "collapsing" if sf >= collapse_s else "strained"
		else:
			s["strained_for"] = 0
			if tr >= rm * cost and not fell:
				st = "thriving"
		s["state"] = st


# F6: each dial moves one step toward clamp(2 + needs + pulls, 0, 4) (pulls wait for NPC Traits #42).
static func _set_dials(gd: GameData, db: WorldDB, strength: Dictionary, active_opt: Variant = null, greats_opt: Variant = null) -> void:
	var c: Dictionary = _cfg(gd)
	var ck_cfg: Dictionary = _ck_cfg(gd)
	var ck_exp_max: int = clampi(int(ck_cfg.get("expansion_max", 1)), 0, 4)
	var bold_abs: float = float(c.get("bold_abs_sum", 3))
	var bold_extra: int = int(c.get("bold_extra_step", 1))
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	var dial_keys := ["tax", "expansion", "openness", "war_readiness", "recruitment"]
	var g_n: int = _great_n
	for s in active:
		var is_ck: bool = _is_compact_keeper(s)
		var dials_v: Variant = s.get("dials")
		var dials: Dictionary = dials_v as Dictionary if dials_v is Dictionary else {}
		var st: String = str(s.get("state", "steady"))
		var wv: Variant = s.get("wars")
		var at_war: bool = wv is Array and not (wv as Array).is_empty()
		var feuds: int = 0
		var s_rel: Dictionary = s.get("relation", {})
		for rk in s_rel:
			if s_rel[rk] == "feud":
				feuds += 1
		var n_tax: int = 0
		var n_exp: int = 0
		var n_open: int = 0
		var n_war: int = feuds
		if st == "strained" or st == "collapsing":
			n_tax += 2
			n_open -= 1
		elif st == "thriving":
			n_tax -= 1
		if at_war:
			n_open -= 1
			n_war += 2
			n_exp -= 2
		if st == "thriving" and str(s.get("kind", "")) == "great" and not is_ck:
			var sid: String = str(s.id)
			var ss: float = float(strength.get(sid, 0.0))
			var gi_s_v: Variant = _great_idx.get(sid)
			if gi_s_v != null:
				var gi_s_row: int = int(gi_s_v) * g_n
				for o in greats:
					var oid: String = str(o.id)
					if oid != sid and float(strength.get(oid, 0.0)) * 1.5 < ss:
						var gi_o_v: Variant = _great_idx.get(oid)
						if gi_o_v != null and _borders_mat[gi_s_row + int(gi_o_v)] > 0:
							n_exp += 1
							break
		var pl: Dictionary = pulls_of(gd, db, s)
		var bold: bool = (bool(pl.get("bold", false)) or float(pl.get("abs_sum", 0.0)) >= bold_abs) and not bool(pl.get("never_bold", false))
		var fickle_i: int = -1
		var fickle_v: int = 0
		if bool(pl.get("fickle", false)):   # a seeded drift of one dial a season
			var fr := RandomNumberGenerator.new()
			fr.seed = RngUtils.stable_hash("fickle:%s:%s:%d" % [_seed_s, str(s.id), _season_key])
			fickle_i = fr.randi() % 5
			fickle_v = fr.randi_range(-1, 1)
		var needs_halved: bool = bool(pl.get("needs_halved", false))
		var pl_dials: Dictionary = pl.get("dials", {})
		var pl_thriving: Dictionary = pl.get("dial_when_thriving", {}) if st == "thriving" else {}
		var has_pl_thriv: bool = not pl_thriving.is_empty()
		var max_step: int = 1 + (bold_extra if bold else 0)
		for di in 5:
			var d: String = dial_keys[di]
			var raw_nd: int = n_tax if di == 0 else (n_exp if di == 1 else (n_open if di == 2 else (n_war if di == 3 else 0)))
			var nd: int = clampi(raw_nd, -2, 2)
			if needs_halved:
				nd = int(nd / 2)
			var pull: float = float(pl_dials.get(d, 0.0))
			if has_pl_thriv:
				pull += float(pl_thriving.get(d, 0.0))
			if di == fickle_i:
				pull += fickle_v
			var cap_hi: int = ck_exp_max if (is_ck and di == 1) else 4
			var tgt: int = clampi(2 + nd + int(round(pull)), 0, cap_hi)
			var cur: int = int(dials.get(d, 2))
			var step: int = mini(absi(tgt - cur), max_step)
			var nv: int = cur + signi(tgt - cur) * step
			if is_ck and di == 1:
				nv = mini(nv, ck_exp_max)
			if nv != cur or not dials.has(d):
				dials[d] = nv
		if dials_v == null:
			s["dials"] = dials


# F7: attitudes move; pacts form at A >= pact line both ways, feuds start at A <= feud line one way and end at A >=
# feud_end; a truce counts down.
static func _attitudes(gd: GameData, db: WorldDB, strength: Dictionary, year: int, season_i: int, active_opt: Variant = null) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var sects: Array = active_opt as Array if active_opt is Array else _active(db)
	var n: int = sects.size()
	if n == 0:
		return news
	var align_same: float = float(c.align_same)
	var align_opposed: float = float(c.align_opposed)
	var p_k: float = float(c.p_k)
	var b_k: float = float(c.b_k)
	var k_a: float = float(c.k_a)
	var pact_line_def: float = float(c.pact_line)
	var pact_drop: float = pact_line_def - float(c.pact_hysteresis)
	var feud_line: float = float(c.feud_line)
	var feud_end: float = float(c.feud_end)
	var ck_hostile_mult: float = maxf(0.0, float(_ck_cfg(gd).get("peacekeeper_hostile_mult", 1.0)))
	if _adj.is_empty() or _for_db != db.get_instance_id() or not _mat_valid:
		_begin(gd, db)
	var g_n: int = _great_n
	var b_mat: PackedInt32Array = _borders_mat
	var f_mat: PackedFloat64Array = _fr_mat

	# Pre-extract per-sect properties once (n ~= 61) instead of inside the n*(n-1) loop (~3,660 pairs)
	var ids := PackedStringArray()
	var align_code := PackedInt32Array()   # 0=chinh, 1=ma, 2=trung, 3+=other unique strings
	var align_extra := {"chinh": 0, "ma": 1, "trung": 2}
	var great_gidx := PackedInt32Array()   # -1 if not great or no regions, else 0..g_n-1
	var align_factors := PackedFloat64Array()
	var bias_all := PackedFloat64Array()
	var bias_rivals := PackedFloat64Array()
	var bias_opp := PackedFloat64Array()
	var bias_from_right := PackedFloat64Array()
	var spd_hostile := PackedFloat64Array()
	var spd_friendly := PackedFloat64Array()
	var bp_vals := PackedFloat64Array()
	var pact_lines := PackedFloat64Array()
	var s_atts: Array = []
	var s_rels: Array = []
	ids.resize(n)
	align_code.resize(n)
	great_gidx.resize(n)
	align_factors.resize(n)
	bias_all.resize(n)
	bias_rivals.resize(n)
	bias_opp.resize(n)
	bias_from_right.resize(n)
	spd_hostile.resize(n)
	spd_friendly.resize(n)
	bp_vals.resize(n)
	pact_lines.resize(n)
	for i in n:
		var s: Dictionary = sects[i]
		var sid: String = str(s.id)
		ids[i] = sid
		var al_s: String = str(s.get("alignment", ""))
		var ac_v: Variant = align_extra.get(al_s)
		if ac_v == null:
			var next_ac: int = align_extra.size()
			align_extra[al_s] = next_ac
			align_code[i] = next_ac
		else:
			align_code[i] = int(ac_v)
		if str(s.get("kind", "")) == "great":
			great_gidx[i] = int(_great_idx.get(sid, -1))
		else:
			great_gidx[i] = -1
		var pl: Dictionary = pulls_of(gd, db, s)
		align_factors[i] = float(pl.get("alignment_factor", 1.0))
		bias_all[i] = float(pl.get("bias_from_all", 0.0))
		var bd: Dictionary = pl.get("bias_dir", {})
		bias_rivals[i] = float(bd.get("rivals", 0.0))
		bias_opp[i] = float(bd.get("opposite", 0.0))
		bias_from_right[i] = float(bd.get("from_righteous", 0.0))
		var spd: Dictionary = pl.get("attitude_speed", {})
		var sh_val: float = float(spd.get("hostile", 1.0))
		if _is_compact_keeper(s):
			sh_val *= ck_hostile_mult
		spd_hostile[i] = sh_val
		spd_friendly[i] = float(spd.get("friendly", 1.0))
		bp_vals[i] = float(_bp.get(sid, 0.0))
		var pline: float = float(pl.get("pact_line", pact_line_def))
		pact_lines[i] = pact_line_def if pline == INF else pline
		s_atts.append(s.attitude)
		s_rels.append(s.get("relation", {}))

	# Native C++17 dense N x N matrix drift + sparse relation transition fast path.
	if _WorldSimBackend.is_native_available():
		var nn: int = n * n
		if _att_mat_buf.size() != nn:
			_att_mat_buf.resize(nn)
		if _rel_mat_buf.size() != nn:
			_rel_mat_buf.resize(nn)
		var has_any_grudge: bool = false
		var has_any_truce: bool = false
		for i in n:
			var s: Dictionary = sects[i]
			var sg_v: Variant = s.get("grudge")
			if sg_v is Dictionary and not (sg_v as Dictionary).is_empty():
				has_any_grudge = true
			var st_v: Variant = s.get("truce")
			if st_v is Dictionary and not (st_v as Dictionary).is_empty():
				has_any_truce = true
			var s_att: Dictionary = s_atts[i]
			var s_rel: Dictionary = s_rels[i]
			var row_off: int = i * n
			for j in n:
				if j == i:
					continue
				var oid: String = ids[j]
				var slot: int = row_off + j
				var av: Variant = s_att.get(oid)
				_att_mat_buf[slot] = float(av) if av != null else 0.0
				var rv: Variant = s_rel.get(oid)
				if rv == null or rv == "peace":
					_rel_mat_buf[slot] = 0
				elif rv == "pact":
					_rel_mat_buf[slot] = 1
				elif rv == "feud":
					_rel_mat_buf[slot] = 2
				elif rv == "war":
					_rel_mat_buf[slot] = 3
				elif rv == "truce":
					_rel_mat_buf[slot] = 4
				else:
					_rel_mat_buf[slot] = 0
		var grudge_arg: PackedFloat64Array
		var truce_arg: PackedInt32Array
		if has_any_grudge or has_any_truce:
			var id_to_idx: Dictionary = {}
			for i in n:
				id_to_idx[ids[i]] = i
			if has_any_grudge:
				if _grudge_mat_buf.size() != nn:
					_grudge_mat_buf.resize(nn)
				_grudge_mat_buf.fill(0.0)
				for i in n:
					var sg_v: Variant = (sects[i] as Dictionary).get("grudge")
					if sg_v is Dictionary and not (sg_v as Dictionary).is_empty():
						var row_off: int = i * n
						var sg_d: Dictionary = sg_v as Dictionary
						for oid in sg_d:
							var j_v: Variant = id_to_idx.get(oid)
							if j_v != null:
								_grudge_mat_buf[row_off + int(j_v)] = float(sg_d[oid])
				grudge_arg = _grudge_mat_buf
			else:
				grudge_arg = PackedFloat64Array()
			if has_any_truce:
				if _truce_mat_buf.size() != nn:
					_truce_mat_buf.resize(nn)
				_truce_mat_buf.fill(0)
				for i in n:
					var st_v: Variant = (sects[i] as Dictionary).get("truce")
					if st_v is Dictionary and not (st_v as Dictionary).is_empty():
						var row_off: int = i * n
						var st_d: Dictionary = st_v as Dictionary
						for oid in st_d:
							var j_v: Variant = id_to_idx.get(oid)
							if j_v != null:
								_truce_mat_buf[row_off + int(j_v)] = int(st_d[oid])
				truce_arg = _truce_mat_buf
			else:
				truce_arg = PackedInt32Array()
		else:
			grudge_arg = PackedFloat64Array()
			truce_arg = PackedInt32Array()

		var sect_params := {
			"n": n,
			"g_n": g_n,
			"align_code": align_code,
			"great_gidx": great_gidx,
			"align_factors": align_factors,
			"bias_all": bias_all,
			"bias_rivals": bias_rivals,
			"bias_opp": bias_opp,
			"bias_from_right": bias_from_right,
			"spd_hostile": spd_hostile,
			"spd_friendly": spd_friendly,
			"bp_vals": bp_vals,
			"pact_lines": pact_lines,
			"borders_mat": b_mat,
			"fr_mat": f_mat,
			"att_mat": _att_mat_buf,
			"rel_mat": _rel_mat_buf,
			"grudge_mat": grudge_arg,
			"truce_mat": truce_arg,
			"align_same": align_same,
			"align_opposed": align_opposed,
			"p_k": p_k,
			"b_k": b_k,
			"k_a": k_a,
			"pact_drop": pact_drop,
			"feud_line": feud_line,
			"feud_end": feud_end,
			"grudge_fade": float(c.grudge_fade),
			"is_spring": season_i == 0,
		}
		var res: Dictionary = _WorldSimBackend.step_sect_attitudes(sect_params)
		if not res.is_empty():
			var ci_arr: PackedInt32Array = res.att_changed_i
			var cj_arr: PackedInt32Array = res.att_changed_j
			var cv_arr: PackedFloat64Array = res.att_changed_val
			for k in ci_arr.size():
				(s_atts[ci_arr[k]] as Dictionary)[ids[cj_arr[k]]] = cv_arr[k]
			if season_i == 0 and has_any_grudge:
				var g_fade: float = float(c.grudge_fade)
				for s in sects:
					var sg: Dictionary = s.get("grudge", {})
					for oid in sg.keys():
						sg[oid] = minf(0.0, float(sg[oid]) + g_fade)
			var tri_arr: PackedInt32Array = res.truce_i
			var trj_arr: PackedInt32Array = res.truce_j
			var trl_arr: PackedInt32Array = res.truce_left
			for k in tri_arr.size():
				var ii: int = tri_arr[k]
				var jj: int = trj_arr[k]
				var left: int = trl_arr[k]
				(sects[ii] as Dictionary).truce[ids[jj]] = left
				(sects[jj] as Dictionary).truce[ids[ii]] = left
			var t_i: PackedInt32Array = res.trans_i
			var t_j: PackedInt32Array = res.trans_j
			var t_rel: PackedByteArray = res.trans_new_rel
			var t_news: PackedByteArray = res.trans_news_kind
			for k in t_i.size():
				var ii: int = t_i[k]
				var jj: int = t_j[k]
				var a: Dictionary = sects[ii]
				var b: Dictionary = sects[jj]
				_set_relation(a, b, _REL_NAMES[t_rel[k]])
				var nk: int = t_news[k]
				if nk == 1:
					news.append(db.log_event(year, season_i, "sect_pact", "%s và %s kết minh ước." % [a.name, b.name], [ids[ii], ids[jj]], [], []))
				elif nk == 2:
					news.append(db.log_event(year, season_i, "sect_feud", "%s và %s trở mặt thành thù." % [a.name, b.name], [ids[ii], ids[jj]], [], []))
			return news

	for i in n:
		var s: Dictionary = sects[i]
		var ac_i: int = align_code[i]
		var af_i: float = align_factors[i]
		var br_i: float = bias_rivals[i]
		var bo_i: float = bias_opp[i]
		var sh_i: float = spd_hostile[i]
		var sf_i: float = spd_friendly[i]
		var gi_i: int = great_gidx[i]
		var gi_row: int = gi_i * g_n
		var is_chinh_i: bool = ac_i == 0
		var s_rel: Dictionary = s_rels[i]
		var s_grudge: Dictionary = s.get("grudge", {})
		var s_truce: Dictionary = s.get("truce", {})
		var has_truce: bool = not s_truce.is_empty()
		var has_grudge: bool = not s_grudge.is_empty()
		var has_pact: bool = false
		for rk in s_rel:
			if s_rel[rk] == "pact":
				has_pact = true
				break
		var s_att: Dictionary = s_atts[i]
		var al_same_scaled: float = align_same * af_i
		var al_opp_scaled: float = align_opposed * af_i
		for j in n:
			if j == i:
				continue
			var oid: String = ids[j]
			var tgt: float = 0.0
			if not has_truce or int(s_truce.get(oid, 0)) <= 0:
				var ac_j: int = align_code[j]
				var al: float = 0.0
				var pull: float = bias_all[j]
				if ac_i == ac_j:
					al = al_same_scaled
				elif (ac_i == 0 and ac_j == 1) or (ac_i == 1 and ac_j == 0):
					al = al_opp_scaled
					pull += bo_i
				if is_chinh_i:
					pull += bias_from_right[j]
				var bord: int = 0
				var fric: float = 0.0
				if gi_i >= 0:
					var gi_j: int = great_gidx[j]
					if gi_j >= 0:
						var mslot: int = gi_row + gi_j
						bord = b_mat[mslot]
						if bord > 0:
							pull += br_i
							fric = f_mat[mslot]
				var pact: float = p_k if (has_pact and s_rel.get(oid) == "pact") else 0.0
				var g_val: float = float(s_grudge.get(oid, 0.0)) if has_grudge else 0.0
				tgt = al + b_k * bord + pact + g_val + pull - bp_vals[j] - fric
			var a_now: float = float(s_att.get(oid, 0.0))
			var d: float = tgt - a_now
			if d > 1e-9:
				var k_val: float = k_a * d * sf_i
				var stp: float = minf(5.0, minf(d, maxf(1.0, float(roundi(k_val)))))
				s_att[oid] = a_now + stp
			elif d < -1e-9:
				var ad: float = -d
				var k_val: float = k_a * ad * sh_i
				var stp: float = minf(5.0, minf(ad, maxf(1.0, float(roundi(k_val)))))
				s_att[oid] = a_now - stp
	if season_i == 0:   # authored grudges fade toward 0 by grudge_fade a year
		var g_fade: float = float(c.grudge_fade)
		for s in sects:
			var sg: Dictionary = s.get("grudge", {})
			for oid in sg.keys():
				sg[oid] = minf(0.0, float(sg[oid]) + g_fade)
	for i in n:
		var a: Dictionary = sects[i]
		var aid: String = ids[i]
		var a_rel: Dictionary = s_rels[i]
		var a_att: Dictionary = s_atts[i]
		var la: float = pact_lines[i]
		for j in range(i + 1, n):
			var bid: String = ids[j]
			var rel: String = str(a_rel.get(bid, "peace"))
			if rel == "truce":
				var b: Dictionary = sects[j]
				var left: int = int(a.truce.get(bid, 0)) - 1
				a.truce[bid] = left
				b.truce[aid] = left
				if left <= 0:
					_set_relation(a, b, "peace")
				continue
			if rel == "war":
				continue
			var ab: float = float(a_att.get(bid, 0.0))
			var ba: float = float((s_atts[j] as Dictionary).get(aid, 0.0))
			var line: float = minf(la, pact_lines[j])
			if rel == "peace":
				if ab >= line and ba >= line:
					var b: Dictionary = sects[j]
					_set_relation(a, b, "pact")
					news.append(db.log_event(year, season_i, "sect_pact", "%s và %s kết minh ước." % [a.name, b.name], [aid, bid], [], []))
				elif ab <= feud_line or ba <= feud_line:
					var b: Dictionary = sects[j]
					_set_relation(a, b, "feud")
					news.append(db.log_event(year, season_i, "sect_feud", "%s và %s trở mặt thành thù." % [a.name, b.name], [aid, bid], [], []))
			elif rel == "pact":
				if ab < pact_drop or ba < pact_drop:
					_set_relation(a, sects[j], "peace")
				elif ab <= feud_line or ba <= feud_line:
					var b: Dictionary = sects[j]
					_set_relation(a, b, "feud")
					news.append(db.log_event(year, season_i, "sect_feud", "%s và %s trở mặt thành thù." % [a.name, b.name], [aid, bid], [], []))
			elif rel == "feud":
				if ab >= feud_end and ba >= feud_end:
					_set_relation(a, sects[j], "peace")
	return news


static func _set_relation(a: Dictionary, b: Dictionary, rel: String) -> void:
	a.relation[str(b.id)] = rel
	b.relation[str(a.id)] = rel


# Slowly decays compact_breach on peaceful Great Sects each season.
static func _decay_compact_breach(gd: GameData, greats: Array) -> void:
	var decay: float = maxf(0.0, float(_ck_cfg(gd).get("breach_decay_peace", 0.0)))
	if decay <= 0.0:
		return
	for s in greats:
		var br: float = float(s.get("compact_breach", 0.0))
		if br <= 0.0:
			continue
		var sw: Variant = s.get("wars")
		if sw is Array and not (sw as Array).is_empty():
			continue
		s["compact_breach"] = maxf(0.0, br - decay)


# Active Compact Enforcement (Option P1): when an aggressor Great Sect crosses compact_intervene_breach or is actively
# winning a conquest war against a weaker Great Sect, a thriving/steady compact_keeper at peace with sufficient strength
# advantage declares a zero-land-grab compact_enforce war to impose truce and fine.
static func _maybe_compact_enforce(
	gd: GameData,
	db: WorldDB,
	rec: Dictionary,
	keeper: Dictionary,
	greats: Array,
	strength: Dictionary,
	year: int,
	season_i: int
) -> Array:
	var st: String = str(keeper.get("state", "steady"))
	if st != "thriving" and st != "steady":
		return []
	var ck_cfg: Dictionary = _ck_cfg(gd)
	var intervene_breach: float = float(ck_cfg.get("compact_intervene_breach", 2.0))
	var active_ws_min: int = int(ck_cfg.get("compact_intervene_active_ws", 15))
	var intervene_odds: float = float(ck_cfg.get("compact_intervene_odds", 1.15))
	var enforce_thr: int = maxi(1, int(ck_cfg.get("compact_enforce_threshold", 36)))
	var kid: String = str(keeper.id)
	var sk: float = float(strength.get(kid, 0.0))
	if sk <= 0.0:
		return []
	var great_set: Dictionary = {}
	for g in greats:
		great_set[str(g.id)] = true
	var active_conquerors: Dictionary = {}
	for w in rec.get("wars", []):
		if bool(w.get("_forced_truce", false)):
			continue
		var gk: String = str(w.get("goal", {}).get("kind", ""))
		if gk != "site" and gk != "vassal" and gk != "region":
			continue
		var wa: String = str(w.a)
		var wd: String = str(w.d)
		if great_set.has(wa) and great_set.has(wd) and float(strength.get(wd, 0.0)) < float(strength.get(wa, 0.0)) and int(w.get("ws", 0)) >= active_ws_min:
			active_conquerors[wa] = true
	var best: Dictionary = {}
	var best_breach: float = -1.0
	var best_act: bool = false
	var best_so: float = INF
	var k_rel: Dictionary = keeper.get("relation", {})
	for o in greats:
		var oid: String = str(o.id)
		if oid == kid or _is_compact_keeper(o):
			continue
		var rel_ko: String = str(k_rel.get(oid, "peace"))
		var rel_ok: String = str(o.get("relation", {}).get(kid, "peace"))
		if rel_ko == "war" or rel_ko == "truce" or rel_ok == "war" or rel_ok == "truce":
			continue
		var br: float = float(o.get("compact_breach", 0.0))
		var is_act: bool = active_conquerors.has(oid)
		if br < intervene_breach and not is_act:
			continue
		var so: float = float(strength.get(oid, 0.0))
		for p in greats:
			var pid: String = str(p.id)
			if pid != oid and pid != kid and str(o.get("relation", {}).get(pid, "")) == "pact":
				so += float(strength.get(pid, 0.0))
		if sk / maxf(so, 1e-9) < intervene_odds:
			continue
		var better: bool = best.is_empty() \
			or br > best_breach + 1e-9 \
			or (absf(br - best_breach) <= 1e-9 and is_act and not best_act) \
			or (absf(br - best_breach) <= 1e-9 and is_act == best_act and so < best_so - 1e-9) \
			or (absf(br - best_breach) <= 1e-9 and is_act == best_act and absf(so - best_so) <= 1e-9 and oid < str(best.id))
		if better:
			best = o
			best_breach = br
			best_act = is_act
			best_so = so
	if best.is_empty():
		return []
	var bid: String = str(best.id)
	var goal := {"kind": "compact_enforce", "id": bid, "name": str(best.name), "threshold": enforce_thr}
	var war := {"id": "war%d" % int(rec.next), "a": kid, "d": bid, "goal": goal, "ws": 0, "w_a": 0.0,
		"w_d": 0.0, "seasons": 0, "began": [year, season_i]}
	rec.next = int(rec.next) + 1
	rec.wars.append(war)
	keeper.wars.append(bid)
	best.wars.append(kid)
	_set_relation(keeper, best, "war")
	return [db.log_event(year, season_i, "sect_war", "%s xuất quân trừng phạt %s để giữ minh ước." % [keeper.name, best.name],
		[kid, bid], [], [], {"war": war.id, "goal": goal})]


# F7 / F18: a great sect in a feud declares war when War readiness >= 3 and its strength over the target's (with the
# target's defence-pact partners) is at least war_odds' (lowered by Expansion above 2); it names a goal by Expansion.
static func _declare_wars(gd: GameData, db: WorldDB, strength: Dictionary, year: int, season_i: int, greats_opt: Variant = null) -> Array:
	var c: Dictionary = _cfg(gd)
	var ck_cfg: Dictionary = _ck_cfg(gd)
	var no_conq: bool = bool(ck_cfg.get("no_conquest_wars", true))
	var breach_decl: float = maxf(0.0, float(ck_cfg.get("breach_on_declare_weaker", 1.0)))
	var news: Array = []
	var rec: Dictionary = db.get_record("world", WARS)
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	for s in greats:
		var sw: Variant = s.get("wars")
		if sw is Array and not (sw as Array).is_empty():
			continue
		var st: String = str(s.get("state", "steady"))
		if st == "strained" or st == "collapsing":
			continue
		if _is_compact_keeper(s):
			news.append_array(_maybe_compact_enforce(gd, db, rec, s, greats, strength, year, season_i))
			if no_conq or (s.get("wars") is Array and not (s.get("wars") as Array).is_empty()):
				continue
		if int(s.dials.get("war_readiness", 2)) < int(c.war_readiness_min):
			continue
		var base_odds: float = float(pulls_of(gd, db, s).get("war_odds", c.war_odds))   # Sects F15: the leader's replaces it
		var odds: float = maxf(float(c.war_odds_min), base_odds - float(c.war_odds_step) * maxf(0.0, float(s.dials.get("expansion", 2)) - 2.0))
		var best: Dictionary = {}
		var best_s: float = INF
		for o in greats:
			var oid: String = str(o.id)
			if str(s.relation.get(oid, "")) != "feud" or _borders(gd, db, s, o) == 0:
				continue
			var so: float = float(strength.get(oid, 0.0))
			for p in greats:
				if str(p.id) != oid and str(p.id) != str(s.id) and str(o.relation.get(str(p.id), "")) == "pact":
					so += float(strength.get(str(p.id), 0.0))
			if float(strength.get(str(s.id), 0.0)) / maxf(so, 1e-9) >= odds and so < best_s:
				best_s = so
				best = o
		if best.is_empty():
			continue
		var goal := _goal(gd, db, s, best, strength)
		if goal.is_empty():
			continue
		var war := {"id": "war%d" % int(rec.next), "a": str(s.id), "d": str(best.id), "goal": goal, "ws": 0, "w_a": 0.0,
			"w_d": 0.0, "seasons": 0, "began": [year, season_i]}
		rec.next = int(rec.next) + 1
		rec.wars.append(war)
		s.wars.append(str(best.id))
		best.wars.append(str(s.id))
		_set_relation(s, best, "war")
		if breach_decl > 0.0 and str(goal.kind) in ["site", "vassal", "region"] and float(strength.get(str(best.id), 0.0)) < float(strength.get(str(s.id), 0.0)):
			s["compact_breach"] = float(s.get("compact_breach", 0.0)) + breach_decl
		news.append(db.log_event(year, season_i, "sect_war", "%s tuyên chiến với %s, nhắm %s." % [s.name, best.name, str(goal.name)],
			[str(s.id), str(best.id)], [], [], {"war": war.id, "goal": goal}))
	return news


# F18: the goal by Expansion: a border site (0-1), a border vassal (2-3, else a site), a border region (4, its seat
# region only under F9's protection rule; else a vassal or a site). {kind, id, name, threshold} or {}.
static func _goal(gd: GameData, db: WorldDB, a: Dictionary, d: Dictionary, strength: Dictionary) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var exp_d: int = int(a.dials.get("expansion", 2))
	var border := _border_regions(gd, db, a, d)
	if exp_d >= 4 and not border.is_empty():
		var seat_rid: String = str(d.get("region_id", ""))
		for rid in border:
			if rid != seat_rid or float(strength.get(str(d.id), 0.0)) < 0.5 * float(d.get("s0", 0.0)):
				return {"kind": "region", "id": rid, "name": str(db.get_record("regions", rid).name), "threshold": int(c.goal_thresholds.region)}
	if exp_d >= 2:
		for v in SectEconomy.vassals(db, d):
			if border.has(str(v.get("region_id", ""))):
				return {"kind": "vassal", "id": str(v.id), "name": str(v.name), "threshold": int(c.goal_thresholds.vassal)}
	var best: Dictionary = {}
	var best_v: float = -1.0
	var unit: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	for p in db.all("places"):
		if not border.has(str(p.get("region_id", ""))) or str(p.get("holder", "")) != str(d.id) or not p.has("site"):
			continue
		var v: float = float(p.site.get("last_output", 0.0)) * float(unit.get(str(p.site.get("resource", "")), 1))
		if v > best_v:
			best_v = v
			best = p
	if best.is_empty():
		return {}
	return {"kind": "site", "id": str(best.id), "name": str(best.name), "threshold": int(c.goal_thresholds.site)}


# The defender's regions that border the attacker's territory.
static func _border_regions(gd: GameData, db: WorldDB, a: Dictionary, d: Dictionary) -> Array:
	if _adj.is_empty() or _for_db != db.get_instance_id():
		_begin(gd, db)
	var held_a: Dictionary = _held.get(str(a.id), {})
	var out: Array = []
	for r in db.all("regions"):
		if str(r.get("holder", "")) != str(d.id):
			continue
		for nb in _adj.get(int(r.continent_id), []):
			if held_a.has(int(nb)):
				out.append(str(r.id))
				break
	out.sort()
	return out


# F9: each war resolves a season: the score moves on strength and fortune, both sides lose members and weariness
# grows, the war costs half the stipends (to the commons), the goal falls at its threshold, the attack fails at the
# mirror threshold, and weariness ends it in a truce or a concession.
static func _resolve_wars(gd: GameData, db: WorldDB, money: MoneyLedger, strength: Dictionary, year: int, season_i: int, game_seed: String, pre_members: Variant = null) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var rec: Dictionary = db.get_record("world", WARS)
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var still: Array = []
	_fallen = {}
	var members: Dictionary = {}
	if pre_members is Dictionary:
		members = pre_members as Dictionary
	elif not rec.wars.is_empty():
		var war_sects := {}
		for w in rec.wars:
			war_sects[str(w.a)] = true
			war_sects[str(w.d)] = true
		members = _members_by_sect(db, war_sects)
	var cur_wars: Array = rec.wars.duplicate()
	for w in cur_wars:
		if bool(w.get("_forced_truce", false)):
			continue
		var a: Dictionary = db.get_record("sects", str(w.a))
		var d: Dictionary = db.get_record("sects", str(w.d))
		if a.is_empty() or d.is_empty() or str(a.get("status", "")) != "active" or str(d.get("status", "")) != "active":
			_end_war(db, w, a, d, "peace", 0)
			continue
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("%s:war:%s:%d" % [game_seed, str(w.id), MapChange.abs_season(year, season_i)])
		var ea: float = r.randf_range(float(c.fortune[0]), float(c.fortune[1]))
		var ed: float = r.randf_range(float(c.fortune[0]), float(c.fortune[1]))
		var sa: float = float(strength.get(str(a.id), 0.0))
		var sd: float = float(strength.get(str(d.id), 0.0))
		var def_mult: float = war_defense_mult(gd, db, w, d)
		var ta: float = sa * ea
		var td: float = sd * def_mult * ed
		var dws: int = roundi(20.0 * (ta - td) / maxf(ta + td, 1e-9))
		w.ws = int(w.ws) + dws
		w.seasons = int(w.seasons) + 1
		var la: float = float(c.loss_k) * sd / maxf(sa + sd, 1e-9)
		var ld: float = float(c.loss_k) * sa / maxf(sa + sd, 1e-9)
		news.append_array(_war_losses(gd, db, money, a, la, year, season_i, members.get(str(a.id), [])))
		news.append_array(_war_losses(gd, db, money, d, ld, year, season_i, members.get(str(d.id), [])))
		# F9's weariness; a Callous head takes half the weariness from losses (F15)
		var ha: float = 0.5 if bool(pulls_of(gd, db, a).get("half_loss_weariness", false)) else 1.0
		var hd: float = 0.5 if bool(pulls_of(gd, db, d).get("half_loss_weariness", false)) else 1.0
		var w_base: float = float(c.get("weariness_base", 1.0))
		var w_loss_k: float = float(c.get("weariness_loss_k", 50.0))
		var w_score_k: float = float(c.get("weariness_score_k", 0.5))
		w.w_a = float(w.w_a) + w_base + w_loss_k * la * ha + maxf(0.0, -dws) * w_score_k
		w.w_d = float(w.w_d) + w_base + w_loss_k * ld * hd + maxf(0.0, dws) * w_score_k
		for s in [a, d]:   # war cost: half the stipends, paid to the market's commons (suppliers and hired hands)
			var ms: String = str(s.id) if str(s.get("kind", "")) == "great" else str(s.get("lord_id", ""))
			money.transfer("sect:%s" % s.id, "pool:%s" % ms, float(c.war_cost) * float(stip.get(str(s.id), 0.0)), "war_cost")
			if int(w.seasons) % int(c.military_drop_every) == 0:
				if not (str(w.goal.kind) == "compact_enforce" and _is_compact_keeper(s)):
					_drop_level(gd, s, "military")
		var thr: int = int(w.goal.threshold)
		# Sects F15: each side's weariness limit is 40 plus its leader's pulls
		var lim_a: float = float(c.weariness_limit) + float(pulls_of(gd, db, a).get("weariness", 0.0))
		var lim_d: float = float(c.weariness_limit) + float(pulls_of(gd, db, d).get("weariness", 0.0))
		# Compassionate accepts a truce 10 earlier (F15): the truce-only part of the pull
		var tr_a: float = lim_a + float(pulls_of(gd, db, a).get("weariness_truce", 0.0))
		var tr_d: float = lim_d + float(pulls_of(gd, db, d).get("weariness_truce", 0.0))
		var end := ""
		if int(w.ws) >= thr:
			end = "won"
		elif int(w.ws) <= -thr:
			end = "failed"
		elif int(w.ws) > 0 and float(w.w_a) >= tr_a:
			end = "truce"
		elif int(w.ws) < 0 and float(w.w_d) >= tr_d:
			end = "truce"
		elif int(w.ws) > 0 and float(w.w_d) >= lim_d and absi(int(w.ws)) * 2 >= thr:
			end = "won"
		elif int(w.ws) < 0 and float(w.w_a) >= lim_a and absi(int(w.ws)) * 2 >= thr:
			end = "failed"
		if end == "":
			still.append(w)
			continue
		news.append_array(_conclude(gd, db, money, w, a, d, end, year, season_i))
	rec.wars = still.filter(func(x): return not bool(x.get("_forced_truce", false)))
	_drop_fallen_items(db)
	return news


## Resolves the defended region id for war [param w] (`region`, `site`, or `vassal` goal; fallback defender's seat region).
static func _war_target_region_id(db: WorldDB, w: Dictionary, d: Dictionary) -> String:
	var g: Dictionary = w.get("goal", {})
	var gkind: String = str(g.get("kind", ""))
	var gid: String = str(g.get("id", ""))
	if gkind == "region" and gid != "":
		return gid
	if gkind == "site" and gid != "":
		var pl: Dictionary = db.peek_record("places", gid)
		var rid_p: String = str(pl.get("region_id", ""))
		if rid_p != "":
			return rid_p
	if gkind == "vassal" and gid != "":
		var vs: Dictionary = db.peek_record("sects", gid)
		var rid_v: String = str(vs.get("region_id", ""))
		if rid_v != "":
			return rid_v
	return str(d.get("region_id", ""))


## Formula F8 defender multiplier for war [param w]: `def_seat` (`1.20`) in defender's seat region or `1.00`
## in non-seat regions, plus `max` completed `ho_thanh_dai_tran` `A_cap(M=0.08, c_a=0.5)` in the defended region (`AC-GP-28`).
static func war_defense_mult(gd: GameData, db: WorldDB, w: Dictionary, d: Dictionary) -> float:
	var c: Dictionary = _cfg(gd)
	var is_seat: bool = _defends_seat(db, w, d)
	var base_seat: float = float(c.def_seat)
	if db == null or db.count(GreatProjects.TABLE) == 0:
		return base_seat if is_seat else 1.0
	var target_rid: String = _war_target_region_id(db, w, d)
	return float(GreatProjects.region_defense_bonus(gd, db, target_rid, is_seat, base_seat).def_mult)


static func _defends_seat(db: WorldDB, w: Dictionary, d: Dictionary) -> bool:
	return str(w.goal.kind) == "region" and str(w.goal.id) == str(d.get("region_id", ""))


# F9's losses: a share of the members, lowest realm first (the cast is spared); the dead's purses go to the sect's
# treasury and their few items are left Lost on the field (a war death names no heir: Inheritance's search over every
# person was too slow for a season of battles), and the record says why. [param members] are the sect's living members,
# sorted lowest realm first, built once a season.
static func _war_losses(gd: GameData, db: WorldDB, money: MoneyLedger, s: Dictionary, share: float, year: int, season_i: int, members: Array = []) -> Array:
	var alive: Array = members.filter(func(p): return bool(p.get("alive", false)))
	var n: int = int(floor(share * alive.size()))
	for i in mini(n, alive.size()):
		var p: Dictionary = alive[i]
		var pid: String = str(p.id)
		MarketAuctions.on_person_death(db, pid, null)
		db.sync_purse(pid)
		p["estate_at_death"] = float(p.get("linh_thach", 0.0))
		WorldMoney.settle_death(gd, db, money, p, "")
		p["alive"] = false
		db.mark_dead(pid)
		p["death_cause"] = "Tử trận"
		p["death_year"] = year
		db.release_npc_beasts(p)
		BuildGenerator.clear_natal_bond(p)
		p["equipped"] = []
		p["equip_slots"] = {}
		db.put("people", p)
		InteractionService.on_npc_death(db, pid, year, season_i)
		TieTick.enqueue(db, {"kind": "death", "dead": pid, "killer": "", "known": false, "cause": "war",
			"place": str(p.get("location_id", ""))})   # NPC Relationships rule 13: no one killer is known
		_fallen[pid] = str(p.get("location_id", ""))
		Inheritance.settle_sect_leader(gd, db, p)
		last_war_deaths += 1
		last_war_dead_recs.append(p)
	return []


# The season's war dead {person id: place}: their items are left Lost where they fell, in one pass over the items.
static var _fallen: Dictionary = {}


static func _drop_fallen_items(db: WorldDB) -> void:
	if _fallen.is_empty():
		return
	for pid in _fallen:
		var loc: String = str(_fallen[pid])
		for item in db.items_of(str(pid)):
			db.set_owner(item, loc)
			db.mark_lost(item)
	_fallen = {}


# Each warring sect's living members (not the player, beasts or the cast), lowest realm first, for the season's war losses.
static func _members_by_sect(db: WorldDB, only_sects: Dictionary = {}) -> Dictionary:
	var out := {}
	var filter_sects: bool = not only_sects.is_empty()
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)) or p.has("cast_key"):
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid == "" or (filter_sects and not only_sects.has(sid)):
			continue
		var list: Variant = out.get(sid)
		if list == null:
			out[sid] = [p]
		else:
			(list as Array).append(p)
	for sid in out:
		out[sid].sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			var rx: int = int(x.get("realm_index", 0))
			var ry: int = int(y.get("realm_index", 0))
			return rx < ry or (rx == ry and str(x.id) < str(y.id)))
	return out


static func _drop_level(gd: GameData, s: Dictionary, track: String) -> void:
	if not s.has("invested"):
		return
	var lv: int = int(floor(SectEconomy.level_of(gd, track, float(s.invested.get(track, 0.0))) + 1e-9))
	s.invested[track] = SectEconomy.total_cost(gd, track, maxi(0, lv - 1))
	SectEconomy._refresh_levels(gd, s)


# The end of a war: the goal moves on a win (the map follows), a failed attack costs the attacker a Military level and
# the defender's goodwill; every end is an 8-season truce.
static func _conclude(gd: GameData, db: WorldDB, money: MoneyLedger, w: Dictionary, a: Dictionary, d: Dictionary, end: String, year: int, season_i: int) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	if end == "won":
		var gkind: String = str(w.goal.kind)
		if gkind == "compact_enforce":
			var wars_rec: Dictionary = db.get_record("world", WARS)
			var any_forced: bool = false
			for ow in wars_rec.get("wars", []):
				if str(ow.id) == str(w.id) or bool(ow.get("_forced_truce", false)):
					continue
				if str(ow.a) != str(d.id):
					continue
				var okind: String = str(ow.get("goal", {}).get("kind", ""))
				if okind != "site" and okind != "vassal" and okind != "region":
					continue
				ow["_forced_truce"] = true
				any_forced = true
				var vic: Dictionary = db.get_record("sects", str(ow.d))
				_end_war(db, ow, d, vic, "truce", int(c.truce_seasons))
				if not vic.is_empty():
					news.append(db.log_event(year, season_i, "sect_truce", "%s buộc %s và %s đình chiến." % [a.name, d.name, vic.name],
						[str(a.id), str(d.id), str(vic.id)], [], [], {"war": ow.id}))
			if any_forced and wars_rec.has("wars"):
				wars_rec.wars = Array(wars_rec.wars).filter(func(x): return not bool(x.get("_forced_truce", false)))
			var ck_cfg: Dictionary = _ck_cfg(gd)
			var fine_share: float = clampf(float(ck_cfg.get("compact_fine_share", 0.2)), 0.0, 1.0)
			var d_tr: float = maxf(0.0, float(d.get("treasury", 0.0)))
			var fine_amt: float = clampf(d_tr * fine_share, 0.0, d_tr)
			var fine_paid: float = 0.0
			if fine_amt > 0.0 and money != null:
				fine_paid = money.transfer("sect:%s" % str(d.id), "sect:%s" % str(a.id), fine_amt, "compact_fine")
			d["compact_breach"] = 0.0
			var ev_txt: String = ("%s thắng %s, buộc đình chiến và nộp phạt %.0f linh thạch theo minh ước." % [a.name, d.name, fine_paid]) if fine_paid > 0.0 else ("%s thắng %s, buộc đình chiến theo minh ước." % [a.name, d.name])
			news.append(db.log_event(year, season_i, "sect_war_won", ev_txt, [str(a.id), str(d.id)], [], [], {"war": w.id, "goal": w.goal, "compact_fine": fine_paid}))
		else:
			match gkind:
				"site":
					MapChange.transfer(db, str(w.goal.id), str(a.id), year, season_i, "chiến thắng")
					var p: Dictionary = db.get_record("places", str(w.goal.id))
					if p.has("site"):
						p.site["spoils"] = int(c.spoils_seasons)
				"region":
					MapChange.transfer(db, str(w.goal.id), str(a.id), year, season_i, "chiến thắng")
					_begin(gd, db)
					news.append_array(_check_fall(gd, db, money, d, a, year, season_i))
				"vassal":
					var v: Dictionary = db.get_record("sects", str(w.goal.id))
					if not v.is_empty():
						v["lord_id"] = str(a.id)
						v["loyalty"] = float(c.new_lord_loyalty)
						v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
				"rebellion":   # the rebel wins its freedom: it takes the backer (or the bordering great sect that likes it best) as lord
					var nl: String = str(w.get("backer", ""))
					if nl == "":
						var best: float = -INF
						for b in _greats(db):
							if str(b.id) != str(d.id) and float(b.attitude.get(str(a.id), 0.0)) > best:
								best = float(b.attitude.get(str(a.id), 0.0))
								nl = str(b.id)
					a["lord_id"] = nl
					a["loyalty"] = float(c.new_lord_loyalty)
					a["loyalty_state"] = loyalty_state(gd, float(a.loyalty))
			if str(a.get("kind", "")) == "great" and (gkind == "site" or gkind == "vassal" or gkind == "region"):
				var win_map: Dictionary = _ck_cfg(gd).get("breach_on_conquest_win", {})
				var b_add: float = maxf(0.0, float(win_map.get(gkind, 0.0)))
				if b_add > 0.0:
					a["compact_breach"] = float(a.get("compact_breach", 0.0)) + b_add
			news.append(db.log_event(year, season_i, "sect_war_won", "%s thắng %s, đoạt %s." % [a.name, d.name, str(w.goal.name)], [str(a.id), str(d.id)], [], [], {"war": w.id}))
		_grant_leader(gd, db, a, "battle_hardened", year, season_i)   # NPC Traits: the trigger war_victory
		_grant_leader(gd, db, d, "shaken", year, season_i)           # and rout
	elif end == "failed" and str(w.goal.kind) == "rebellion":   # the lord wins: the rebel returns Restless
		a["loyalty"] = float(c.rebel_loyalty_after)
		a["loyalty_state"] = loyalty_state(gd, float(a.loyalty))
		news.append(db.log_event(year, season_i, "rebellion_crushed", "%s dẹp yên cuộc nổi dậy của %s." % [d.name, a.name], [str(a.id), str(d.id)], [], [], {"war": w.id}))
	elif end == "failed":
		_drop_level(gd, a, "military")
		_grant_leader(gd, db, a, "shaken", year, season_i)
		_grant_leader(gd, db, d, "battle_hardened", year, season_i)
		d.attitude[str(a.id)] = float(d.attitude.get(str(a.id), 0.0)) - float(c.failed_attitude)
		news.append(db.log_event(year, season_i, "sect_war_failed", "%s đánh %s không thành." % [a.name, d.name], [str(a.id), str(d.id)], [], [], {"war": w.id}))
	else:
		news.append(db.log_event(year, season_i, "sect_truce", "%s và %s đình chiến." % [a.name, d.name], [str(a.id), str(d.id)], [], [], {"war": w.id}))
	_end_war(db, w, a, d, "truce", int(c.truce_seasons))
	return news


# NPC Traits rule 11: a war's outcome grants its leader a gained trait (the leader's pulls change from next season).
static func _grant_leader(gd: GameData, db: WorldDB, s: Dictionary, id: String, year: int, season_i: int) -> void:
	if not gd.registry.has_file(NpcTraits.FILE):
		return
	var head: Dictionary = db.get_record("people", str(s.get("leader_id", "")))
	if not head.is_empty() and bool(head.get("alive", false)):
		NpcTraits.grant(gd, head, id, MapChange.abs_season(year, season_i))
		_season_pulls.erase(str(s.get("id", "")))


static func _end_war(_db: WorldDB, w: Dictionary, a: Dictionary, d: Dictionary, rel: String, truce: int) -> void:
	if a.is_empty() or d.is_empty():
		return
	a.wars.erase(str(d.id))
	d.wars.erase(str(a.id))
	_set_relation(a, d, rel)
	a.truce[str(d.id)] = truce
	d.truce[str(a.id)] = truce


# Rule 17: a great sect with no region left falls: half its treasury to the victor, the rest to the lost stash, its
# vassals to the victor.
static func _check_fall(gd: GameData, db: WorldDB, money: MoneyLedger, d: Dictionary, victor: Dictionary, year: int, season_i: int) -> Array:
	if db.find("regions", func(r): return str(r.get("holder", "")) == str(d.id)).size() > 0:
		return []
	money.transfer("sect:%s" % d.id, "sect:%s" % victor.id, 0.5 * money.balance("sect:%s" % d.id), "spoils")
	money.transfer("sect:%s" % d.id, "stash:%s" % victor.id, money.balance("sect:%s" % d.id), "spoils")
	for v in SectEconomy.vassals(db, d):
		v["lord_id"] = str(victor.id)
	d["status"] = "fallen"
	ProvinceBuildings.invalidate_bills(db)
	return [db.log_event(year, season_i, "sect_fallen", "%s diệt vong." % d.name, [str(d.id), str(victor.id)], [], [])]


# F5 and F5b: vassals' loyalty moves; a Defiant vassal seeks a new lord or pays late (a rebellion waits for its war
# rules: Open Question in the plan).
static func _loyalty(gd: GameData, db: WorldDB, strength: Dictionary, year: int, season_i: int, active_opt: Variant = null, greats_opt: Variant = null) -> Array:
	var c: Dictionary = _cfg(gd)
	var news: Array = []
	var active: Array = active_opt as Array if active_opt is Array else _active(db)
	var greats: Array = []
	var minors: Array = []
	if greats_opt is Array:
		greats = greats_opt as Array
		for s in active:
			if str(s.get("kind", "")) == "minor":
				minors.append(s)
	else:
		for s in active:
			if str(s.get("kind", "")) == "great":
				greats.append(s)
			elif str(s.get("kind", "")) == "minor":
				minors.append(s)
	# Precompute top-1 and top-2 great sect strengths for O(1) max-other-great threat lookup
	var top1_id: String = ""
	var top1_s: float = 0.0
	var top2_s: float = 0.0
	for g in greats:
		var gid: String = str(g.id)
		var gs: float = float(strength.get(gid, 0.0))
		if gs > top1_s:
			top2_s = top1_s
			top1_s = gs
			top1_id = gid
		elif gs > top2_s:
			top2_s = gs
	var k_tax: float = float(c.k_tax)
	var k_prot: float = float(c.k_prot)
	var k_rest: float = float(c.k_rest)
	var k_refuse: float = float(c.k_refuse)
	var inv_ln2: float = 1.0 / log(2.0)
	for v in minors:
		var lid: String = str(v.get("lord_id", ""))
		var lord: Dictionary = db.get_record("sects", lid)
		if lord.is_empty() or str(lord.get("status", "")) != "active":
			continue
		var tax: int = int(lord.get("dials", {}).get("tax", 2))
		var threat: float = top2_s if lid == top1_id else top1_s
		var prot: float = clampf(log(maxf(float(strength.get(lid, 0.0)), 1e-9) / maxf(threat, 1e-9)) * inv_ln2, -1.0, 1.0)
		var loy: float = float(v.get("loyalty", 60.0))
		loy += k_tax * (2 - tax) + k_prot * prot + k_rest * (60.0 - loy)
		loy += float(pulls_of(gd, db, v).get("loyalty", 0.0)) + float(pulls_of(gd, db, lord).get("loyalty", 0.0))   # both leaders' pulls (F5)
		var lw: Variant = lord.get("wars")
		if lw is Array and not (lw as Array).is_empty() and str(v.get("loyalty_state", "")) == "defiant":
			loy -= k_refuse   # rule 5: a Defiant vassal refuses its lord's levy
		v["loyalty"] = clampf(loy, 0.0, 100.0)
		v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
		var vw: Variant = v.get("wars")
		if str(v.loyalty_state) != "defiant" or (vw is Array and (vw as Array).has(lid)):
			continue
		for b in greats:   # F5b check 1: a bordering great sect that likes the vassal and not its lord
			if str(b.id) == lid:
				continue
			if float(b.attitude.get(str(v.id), 0.0)) >= float(c.seek_attitude) and float(b.attitude.get(lid, 0.0)) <= 0.0:
				v["lord_id"] = str(b.id)
				v["loyalty"] = float(c.new_lord_loyalty)
				v["loyalty_state"] = loyalty_state(gd, float(v.loyalty))
				lord.attitude[str(b.id)] = float(lord.attitude.get(str(b.id), 0.0)) - float(c.seek_lord_attitude)
				news.append(db.log_event(year, season_i, "vassal_new_lord", "%s bỏ %s, quy phục %s." % [v.name, lord.name, b.name], [str(v.id), lid, str(b.id)], [], []))
				break
		if str(v.get("lord_id", "")) != lid:
			continue
		news.append_array(_maybe_rebel(gd, db, v, lord, strength, year, season_i, greats))
	return news


# F5b check 2: a Defiant vassal rebels when its strength with a backer's, over the lord's strength spread over its wars
# (the rebellion counted), reaches rebel_odds; the rebellion is a war of the vassal on its lord for its freedom.
static func _maybe_rebel(gd: GameData, db: WorldDB, v: Dictionary, lord: Dictionary, strength: Dictionary, year: int, season_i: int, greats_opt: Variant = null) -> Array:
	var c: Dictionary = _cfg(gd)
	var backer: Dictionary = {}
	var s_b: float = 0.0
	var greats: Array = greats_opt as Array if greats_opt is Array else _greats(db)
	for b in greats:
		if str(b.id) == str(lord.id):
			continue
		if float(b.attitude.get(str(v.id), 0.0)) >= float(c.backer_attitude) and float(b.attitude.get(str(lord.id), 0.0)) <= -float(c.backer_attitude):
			if float(strength.get(str(b.id), 0.0)) > s_b:
				s_b = float(strength.get(str(b.id), 0.0))
				backer = b
	var lw2: Variant = lord.get("wars")
	var lw_n: int = (lw2 as Array).size() if lw2 is Array else 0
	var spare: float = float(strength.get(str(lord.id), 0.0)) / float(lw_n + 1)
	var odds: float = float(pulls_of(gd, db, v).get("rebel_odds", c.rebel_odds))   # the vassal head's replaces it (F15)
	if (float(strength.get(str(v.id), 0.0)) + s_b) / maxf(spare, 1e-9) < odds:
		return []
	var rec: Dictionary = db.get_record("world", WARS)
	var war := {"id": "war%d" % int(rec.next), "a": str(v.id), "d": str(lord.id), "backer": str(backer.get("id", "")),
		"goal": {"kind": "rebellion", "id": str(v.id), "name": str(v.name), "threshold": int(c.goal_thresholds.vassal)},
		"ws": 0, "w_a": 0.0, "w_d": 0.0, "seasons": 0, "began": [year, season_i]}
	rec.next = int(rec.next) + 1
	rec.wars.append(war)
	v.wars.append(str(lord.id))
	lord.wars.append(str(v.id))
	v["loyalty_state"] = "rebelling"
	_set_relation(v, lord, "war")
	_grant_leader(gd, db, lord, "embittered", year, season_i)   # NPC Traits: the lord's head is betrayed
	return [db.log_event(year, season_i, "vassal_rebellion", "%s nổi dậy chống %s." % [v.name, lord.name], [str(v.id), str(lord.id)], [], [], {"war": war.id})]
