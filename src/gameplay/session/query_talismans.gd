extends RefCounted
## Read-only Talismans & Phù Bảo (#18) projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")


const _TALISMAN_MATERIAL_HINT_IDS := [
	"yeu_dan",
	"han_ngoc",
	"xich_dong",
	"linh_moc_tam",
	"huyen_hoang_thach",
	"dia_hoa_tinh",
	"loi_kich_moc",
	"tu_kim_sa",
]

const _TALISMAN_MATERIAL_HINTS_META := {
	"yeu_dan": {
		"eligible_tiers": [1, 2],
		"sourcing_hint": "Demon-beast hunts, wild encounters, and regional markets (R2 beast core).",
	},
	"han_ngoc": {
		"eligible_tiers": [1, 2],
		"sourcing_hint": "Cold mountain veins, alpine biomes, and northern markets (R2 Water ore).",
	},
	"xich_dong": {
		"eligible_tiers": [1, 2],
		"sourcing_hint": "Volcanic foothills, highland mines, and trade markets (R2 Fire ore).",
	},
	"linh_moc_tam": {
		"eligible_tiers": [2, 3],
		"sourcing_hint": "Ancient spirit forests, wood-rich wilds, and major city markets (R3 Wood).",
	},
	"huyen_hoang_thach": {
		"eligible_tiers": [2, 3],
		"sourcing_hint": "Deep earth quarries, karst ridges, and sect/city markets (R3 Earth ore).",
	},
	"dia_hoa_tinh": {
		"eligible_tiers": [2, 3],
		"sourcing_hint": "Lava vents, volcanic rifts, and specialty trade goods routes (R3 Fire).",
	},
	"loi_kich_moc": {
		"eligible_tiers": [3, 4],
		"sourcing_hint": "Storm-struck peaks, high-tier expeditions, and auction/sect vaults (R4; excluded from 6,000 LT standard shelves).",
	},
	"tu_kim_sa": {
		"eligible_tiers": [3, 4],
		"sourcing_hint": "Salt flats and desert ore veins, secret realms, and auctions (R4; excluded from 6,000 LT standard shelves).",
	},
}

const _SEALING_STOP_TRIGGERS := [
	"Player Stop latched on Map Z5 (Esc / B)",
	"Blocking world event or decision card requires attention",
	"Lifespan danger or aging threshold reached mid-sealing",
	"Hostile ambush, duel, or severe injury interrupts the workshop",
	"Workshop venue becomes unavailable or abandoned",
	"Escrow integrity or solvency broken before completion",
	"Character death ends the sealing job immediately",
]


static func _talisman_cache_key(s: Object, extra: Array = []) -> Array:
	var c: Character = s.player
	var blk: Dictionary = s.pending_blocker()
	var sj: Variant = c.sealing_job if c != null else null
	var sj_sig: String = ""
	if sj is Dictionary:
		var sjd: Dictionary = sj as Dictionary
		sj_sig = "%d:%s:%d/%d:%d" % [
			int(sjd.get("tier", 0)),
			str(sjd.get("sealed_art_id", "")),
			int(sjd.get("seasons_done", 0)),
			int(sjd.get("seasons_total", 0)),
			int(sjd.get("reserved_ink", 0)),
		]
	var key: Array = [
		s.state_revision,
		s.year,
		s.season_index(),
		int(roundf(s.season_time_used * 1000.0)),
		str(blk.get("kind", "none")),
		c.location_id if c != null else "",
		c.realm_index if c != null else 0,
		c.skill_level("phu_luc") if c != null else 0,
		c.known_talisman_patterns.size() if c != null else 0,
		c.slotted_talismans.size() if c != null else 0,
		str(c.slotted_phu_bao.get("item_id", "")) if (c != null and c.slotted_phu_bao is Dictionary) else "",
		c.linh_thach if c != null else 0,
		c.sealing_exhaustion_seasons if c != null else 0,
		sj_sig,
		not s._multi_run.is_empty(),
		s._multi_stop_latched,
		s._fight_prep_talismans.hash(),
		s._fight_prep_choices.hash(),
		c.prep_choice_presets.hash() if c != null else 0,
		s._travel_talisman_toggles.hash(),
		s._event_talisman_toggles.hash(),
		str(s._breakthrough_pha_canh_override),
	]
	key.append_array(extra)
	return key


static func _talisman_venue_info(s: Object) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var loc_id: String = str(c.location_id)
	var place: Dictionary = db.get_record("places", loc_id)
	var loc_name: String = str(place.get("name", loc_id))
	var altar_eff: int = Talismans.altar_level_eff(gd, db, c)
	var raw_altar_lv: int = 0
	var altar_state: String = "none"
	if c.home_id != "":
		var hp: Dictionary = db.get_record("places", c.home_id)
		var qi: Dictionary = Dictionary(hp.get("qi", {}))
		var ab: Variant = qi.get("abode", null)
		if ab is Dictionary and not (ab as Dictionary).is_empty():
			altar_state = str((ab as Dictionary).get("state", "open"))
		var mine: Variant = qi.get("layer1", {}).get(c.id, {})
		if mine is Dictionary:
			var entry: Variant = (mine as Dictionary).get(Talismans.ALTAR_WORK_ID, {})
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				raw_altar_lv = int((entry as Dictionary).get("level", 0))
				if bool((entry as Dictionary).get("left", false)):
					altar_state = "left"
				elif raw_altar_lv > 0 and altar_state == "none":
					altar_state = "open"
				if raw_altar_lv > 0 and c.location_id == c.home_id and altar_eff < raw_altar_lv and altar_state == "open":
					altar_state = "damaged"
	var hall_bonus: float = Talismans.seat_hall_talisman_success(gd, db, c, sh)
	var altar_per_lv: float = float(cfg.get("altar_success_per_level", 4.0))
	var altar_ink_per_lv: float = float(cfg.get("altar_ink_cut_per_level", 0.03))
	var altar_bonus: float = float(altar_eff) * altar_per_lv
	var altar_yield_k: float = float(cfg.get("altar_yield_k", 10.0))
	var altar_yield_p: float = float(altar_eff) / (float(altar_eff) + altar_yield_k) if altar_eff > 0 else 0.0

	var venue_kind: String = "portable"
	var venue_label: String = "Portable Brush (No Facility)"
	var non_stack_note: String = ""
	if altar_eff > 0 and altar_bonus >= hall_bonus:
		venue_kind = "altar"
		venue_label = "Home Spirit-Brush Altar L%d (+%.0f%% success, -%.0f%% ink)" % [altar_eff, altar_bonus, float(altar_eff) * altar_ink_per_lv * 100.0]
		if hall_bonus > 0.0:
			non_stack_note = "Home Altar and Sect Hall do not stack; using stronger Home Altar (+%.0f%% vs +%.0f%%)." % [altar_bonus, hall_bonus]
	elif hall_bonus > 0.0:
		venue_kind = "hall"
		venue_label = "Sect Talisman Hall (+%.0f%% success)" % hall_bonus
		if altar_eff > 0:
			non_stack_note = "Home Altar and Sect Hall do not stack; using stronger Sect Hall (+%.0f%% vs +%.0f%%)." % [hall_bonus, altar_bonus]
	elif raw_altar_lv > 0 and c.location_id != c.home_id:
		venue_label = "Portable Brush (Home Altar L%d is at your abode)" % raw_altar_lv
	elif raw_altar_lv > 0 and altar_eff == 0:
		venue_label = "Portable Brush (Home Altar %s)" % altar_state

	return {
		"kind": venue_kind,
		"label": venue_label,
		"home_altar_level": raw_altar_lv,
		"altar_level_eff": altar_eff,
		"altar_state": altar_state,
		"altar_bonus_pct": altar_bonus,
		"altar_ink_cut_pct": float(altar_eff) * altar_ink_per_lv * 100.0,
		"altar_yield_chance": altar_yield_p,
		"hall_bonus_pct": hall_bonus,
		"non_stacking_note": non_stack_note,
		"location_id": loc_id,
		"location_name": loc_name,
	}


static func _talisman_payload_summary(d: Dictionary, eff_tier: int, gd: GameData, tp_pct: float) -> String:
	var cat: String = str(d.get("category", ""))
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	if cat == "slotted_combat":
		var aspec: Dictionary = Dictionary(d.get("art_spec", {}))
		var akind: String = str(aspec.get("kind", "attack"))
		if akind == "attack":
			var c_art: float = float(aspec.get("c_art", 2.6))
			var cd: float = float(aspec.get("cooldown", 3.0))
			return "0-Qi Fire Strike (c=%.1f, T%d anchor, %.1fs CD)" % [c_art, eff_tier, cd]
		if akind == "cast_ward":
			var s_tal: float = float(aspec.get("s_tal", 4.5))
			var dur: float = float(aspec.get("duration", 4.0))
			return "0-Qi Shield Ward (S=%.1f W4_tal, %.0fs duration, T%d anchor)" % [s_tal, dur, eff_tier]
		if akind == "cleanse":
			var cc: int = int(aspec.get("cleanse_curses", 1))
			var cs: int = int(roundf(float(aspec.get("cleanse_share", 0.5)) * 100.0))
			return "0-Qi Cleanse (%d curse + %d%% debuffs, fixed)" % [cc, cs]
		return str(d.get("desc", ""))
	if cat == "fight_prep":
		var fp: Dictionary = Dictionary(d.get("fight_payload", {}))
		var base_arr: Array = Array(cfg.get("prep_base_pts", [12, 16, 20, 25, 30]))
		var base_pts: float = float(base_arr[clampi(eff_tier, 0, base_arr.size() - 1)])
		var mult: float = maxf(0.5, 1.0 + tp_pct / 100.0)
		var eff_pts: float = base_pts * mult
		var layer: String = str(fp.get("target_layer", "L4"))
		var scope_s: String = ", ".join(PackedStringArray(Array(fp.get("scope", []))))
		return "Fight-Start Opt-In: +%.1f%% %s (%s)" % [eff_pts, layer, scope_s]
	if cat == "world_utility":
		var tid: String = str(d.get("id", ""))
		if tid == "than_hanh":
			return "Dual-Use: +%d Flee on Event OR 0-Qi Combat Escape (e=0.55)" % int(cfg.get("than_hanh_event_bonus", 20))
		if tid == "an_than":
			return "+%d Stealth on Event OR 0.50x Travel Hazard (first %d seasons)" % [
				int(cfg.get("an_than_stealth_bonus", 25)),
				int(cfg.get("conceal_max_seasons", 3)),
			]
		if tid == "suc_dia":
			return "+%d%% Non-Teleport Travel Speed (up to %.1f seasons)" % [
				int(cfg.get("suc_dia_travel_speed_pct", 100)),
				float(cfg.get("suc_dia_max_seasons", 2.0)),
			]
		return str(d.get("desc", ""))
	if cat == "breakthrough":
		return "+%d pp Pill Breakthrough Chance (1 per realm step; default ON first try)" % int(d.get("value", 5))
	return str(d.get("desc", ""))


static func _talisman_material_rows(s: Object) -> Array:
	var c: Character = s.player
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var items_f := ItemFactory.new(gd)
	var rows: Array = []
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var kind: String = str(it.get("kind", ""))
		if kind != "material" and kind != "herb":
			continue
		if bool(it.get("reserved", false)) or bool(it.get("bound", false)):
			continue
		if kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		var qty: int = int(it.get("qty", 1))
		if qty <= 0:
			continue
		var tpl: String = str(it.get("template", ""))
		var is_forbidden: bool = (kind == "material" and tpl == Talismans.FORBIDDEN_MATERIAL_ID)
		var elem_s: String = ""
		var elems: Array = []
		var raw_r: int = 1
		var base_v: int = 1
		var rk: String = ""
		if kind == "material":
			var mdef: Dictionary = gd.material(tpl)
			elem_s = str(mdef.get("element", ""))
			if elem_s != "":
				elems = [elem_s]
			raw_r = int(mdef.get("rarity", 1))
			base_v = maxi(1, int(mdef.get("base_value", it.get("value", 1))))
			rk = str(mdef.get("resource_kind", ""))
		else:
			var hdef: Dictionary = gd.herb(tpl)
			elems = ItemFactory.herb_elements(hdef)
			elem_s = str(elems[0]) if not elems.is_empty() else ""
			raw_r = int(hdef.get("rarity", 1))
			base_v = maxi(1, items_f.value_of(it))
			rk = "herb"
		var item_r: int = ItemRarity.of(gd, it)
		rows.append({
			"id": str(it.get("id", "")),
			"template": tpl,
			"name": str(it.get("name", tpl)),
			"kind": kind,
			"element": elem_s,
			"element_name": gd.element_name(elem_s) if elem_s != "" else "",
			"elements": elems.duplicate(),
			"rarity": raw_r,
			"item_rarity": item_r,
			"base_value": base_v,
			"value": base_v,
			"qty": qty,
			"origin_market": str(it.get("origin_market", "")),
			"resource_kind": rk,
			"is_forbidden": is_forbidden,
			"ineligible_reason": "forbidden_material" if is_forbidden else "",
			"icon_path": _QCommon.item_icon(it, icon_cache),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.is_forbidden) != bool(b.is_forbidden):
			return not bool(a.is_forbidden)
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) < int(b.rarity)
		if int(a.base_value) != int(b.base_value):
			return int(a.base_value) < int(b.base_value)
		return str(a.id) < str(b.id))
	return rows


static func _talisman_origin_markets(db: WorldDB, picked_materials: Array, picked_catalyst: Dictionary) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	for entry in picked_materials:
		if entry is Dictionary:
			var iid: String = str((entry as Dictionary).get("id", ""))
			var rec: Dictionary = db.get_record("items", iid) if iid != "" else {}
			var om: String = str(rec.get("origin_market", (entry as Dictionary).get("origin_market", "")))
			if om != "" and not seen.has(om):
				seen[om] = true
				out.append(om)
	if not picked_catalyst.is_empty():
		var cid: String = str(picked_catalyst.get("id", ""))
		var crec: Dictionary = db.get_record("items", cid) if cid != "" else {}
		var com: String = str(crec.get("origin_market", picked_catalyst.get("origin_market", "")))
		if com != "" and not seen.has(com):
			seen[com] = true
			out.append(com)
	return out


static func _talisman_known_arts_partition(s: Object) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var lib_arts: Dictionary = {}
	if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
		lib_arts = Dictionary(gd.file("combat_library").get("arts", {}))
	var pb_cfg: Dictionary = gd.file(Talismans.CONFIG_FILE).get("phu_bao", {})
	var c_base: float = float(pb_cfg.get("c_pb_base", 2.8))
	var c_slope: float = float(pb_cfg.get("c_pb_slope", 0.25))
	var c_min: float = float(pb_cfg.get("c_pb_min", 3.0))
	var c_max: float = float(pb_cfg.get("c_pb_max", 4.5))
	var whitelisted: Array = []
	var excluded: Array = []
	var seen_ids: Dictionary = {}
	if c != null:
		for tk in c.techniques:
			var td_v: Variant = c.techniques[tk]
			if not (td_v is Dictionary):
				continue
			var td: Dictionary = td_v as Dictionary
			var layer: int = int(td.get("layer", 1))
			var def_d: Dictionary = td.get("def", {}) as Dictionary if td.get("def", null) is Dictionary else {}
			var tech_name: String = str(def_d.get("name", td.get("name", str(tk))))
			var ab_list: Array = Array(def_d.get("abilities", td.get("abilities", [])))
			for ab in ab_list:
				if not (ab is Dictionary):
					continue
				var abd: Dictionary = ab as Dictionary
				if layer < int(abd.get("unlock_layer", 1)):
					continue
				var aid: String = str(abd.get("ability_id", abd.get("id", "")))
				if aid == "" or seen_ids.has(aid):
					continue
				seen_ids[aid] = true
				var art_def: Dictionary = {}
				if lib_arts.has(aid) and lib_arts[aid] is Dictionary:
					art_def = (lib_arts[aid] as Dictionary).duplicate(true)
				else:
					art_def = abd.duplicate(true)
				if str(art_def.get("id", "")) == "":
					art_def["id"] = aid
				var art_name: String = str(art_def.get("name", abd.get("name", aid)))
				var chk: Dictionary = Talismans.is_sealable_art(art_def)
				var sealed_el: String = Talismans.art_sealed_element(gd, art_def)
				var c_art: float = float(art_def.get("c_art", art_def.get("c", 0.0)))
				if bool(chk.ok):
					var c_pb: float = clampf(c_base + c_slope * c_art, c_min, c_max)
					whitelisted.append({
						"id": aid,
						"name": art_name,
						"element": sealed_el,
						"element_name": gd.element_name(sealed_el) if sealed_el != "" else "Elementless",
						"c_art": c_art,
						"c_pb": c_pb,
						"technique_id": str(tk),
						"technique_name": tech_name,
					})
				else:
					excluded.append({
						"id": aid,
						"name": art_name,
						"element": sealed_el,
						"reason_key": str(chk.get("reason_key", "")),
						"reason": str(chk.get("reason", "Not eligible for Phù Bảo sealing.")),
						"technique_id": str(tk),
						"technique_name": tech_name,
					})
	whitelisted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a.c_art), float(b.c_art)):
			return float(a.c_art) > float(b.c_art)
		return str(a.id) < str(b.id))
	excluded.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.id) < str(b.id))
	return {"whitelisted": whitelisted, "excluded": excluded}


## Pure-peek Talisman Workshop root snapshot (`design/ux/talisman-screen.md §2–§6`, AC-1).
## Deep-copied via `duplicate(true)`, memoized only in non-serialized `GameSession._read_cache`,
## leaves `to_dict()` and `rng.state` byte-identical.
static func talismans(s: Object) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_slot: String = "talismans:root"
	var key: Array = _talisman_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var pb_cfg: Dictionary = Dictionary(cfg.get("phu_bao", {}))
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var skill_id: String = str(cfg.get("skill", "phu_luc"))
	var cur_lv: int = c.skill_level(skill_id)
	var max_lv: int = int(cfg.get("max_level", 9))
	var xp_per: int = int(cfg.get("xp_per_level", 100))
	var sk_rec: Variant = c.skills.get(skill_id, null)
	var cur_xp: int = int(floor(float((sk_rec as Dictionary).get("xp", 0.0)))) if sk_rec is Dictionary else 0
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))

	var fy: Dictionary = _QCommon.season_focus_yield(s)
	var blk: Dictionary = s.pending_blocker().duplicate(true)
	var look_only: bool = str(blk.get("kind", "none")) != "none"
	var life_ended: bool = (
		s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or not c.alive
	)

	# Index owned pattern items in bag
	var bag_patterns: Dictionary = {}
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) != "talisman_pattern":
			continue
		var pid: String = str(it.get("pattern_id", it.get("template", "")))
		if pid != "" and not bag_patterns.has(pid):
			bag_patterns[pid] = {
				"item_id": str(it.get("id", "")),
				"qty": maxi(1, int(it.get("qty", 1))),
				"name": str(it.get("name", pid)),
			}

	var templates_out: Array = []
	var pattern_entries: Array = []
	var r_cnt: int = maxi(1, gd.realms().size())
	var max_realm: int = r_cnt - 1
	var pattern_seen: Dictionary = {}
	for raw_d in Array(cfg.get("talismans", [])):
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var tid: String = str(d.get("id", ""))
		var is_fixed: bool = str(d.get("tier_mode", "scaled")) == "fixed"
		var fixed_t: int = int(d.get("fixed_tier", 0)) if is_fixed else -1
		var max_t: int = fixed_t if is_fixed else mini(max_realm, c.realm_index)
		var def_t: int = fixed_t if is_fixed else clampi(c.realm_index, 0, max_realm)
		var owned_by_tier: Dictionary = {}
		var owned_total: int = 0
		if is_fixed:
			var qf: int = Talismans.owned_talisman_qty(db, c.id, tid, fixed_t)
			owned_by_tier[fixed_t] = qf
			owned_total = qf
		else:
			for t_idx in range(r_cnt):
				var qt: int = Talismans.owned_talisman_qty(db, c.id, tid, t_idx)
				if qt > 0:
					owned_by_tier[t_idx] = qt
					owned_total += qt
		var req_pat: bool = bool(d.get("requires_pattern", false))
		var pat_known: bool = (not req_pat) or c.has_talisman_pattern(tid)
		var min_lv: int = int(d.get("min_level", 0))
		var lock_reason: String = ""
		if req_pat and not pat_known:
			lock_reason = "Requires learning pattern first."
		elif cur_lv < min_lv:
			lock_reason = "Requires Way of Talismans L%d." % min_lv
		elif is_fixed and fixed_t > c.realm_index:
			lock_reason = "Requires %s realm." % str(gd.realm(fixed_t).get("name", "Realm %d" % fixed_t))
		var elem_s: String = str(d.get("element", ""))
		templates_out.append({
			"id": tid,
			"name": str(d.get("name", tid)),
			"name_en": str(d.get("name_en", d.get("name", tid))),
			"category": str(d.get("category", "slotted_combat")),
			"use": str(d.get("use", "")),
			"dual_use_combat": bool(d.get("dual_use_combat", false)),
			"element": elem_s,
			"element_name": gd.element_name(elem_s) if elem_s != "" else "Elementless",
			"tier_mode": str(d.get("tier_mode", "scaled")),
			"fixed_tier": fixed_t,
			"min_level": min_lv,
			"tier_min_levels": min_lv_by_tier.duplicate(),
			"requires_pattern": req_pat,
			"pattern_known": pat_known,
			"pattern_in_bag_id": str(bag_patterns.get(tid, {}).get("item_id", "")),
			"difficulty": int(d.get("difficulty", 45)),
			"yield_base": int(d.get("yield_base", 1)),
			"allow_bonus_yield": bool(d.get("allow_bonus_yield", true)),
			"base_value": int(d.get("base_value", 4)),
			"market_shelved": bool(d.get("market_shelved", true)),
			"desc": str(d.get("desc", "")),
			"owned_total": owned_total,
			"owned_by_tier": owned_by_tier,
			"default_tier": def_t,
			"max_tier": max_t,
			"unlocked": lock_reason == "",
			"lock_reason": lock_reason,
			"icon_path": _QCommon.item_icon({"kind": "talisman", "template": tid}, icon_cache),
			"art_spec": Dictionary(d.get("art_spec", {})).duplicate(true),
			"fight_payload": Dictionary(d.get("fight_payload", {})).duplicate(true),
			"utility_spec": Dictionary(d.get("utility_spec", {})).duplicate(true),
		})
		if req_pat:
			pattern_seen[tid] = true
			var bag_info: Dictionary = Dictionary(bag_patterns.get(tid, {}))
			var status: String = "known" if c.has_talisman_pattern(tid) else ("in_bag" if not bag_info.is_empty() else "codex_only")
			pattern_entries.append({
				"id": tid,
				"name": "%s Pattern" % str(d.get("name", tid)),
				"kind": "slip",
				"target_id": tid,
				"tier": fixed_t if is_fixed else 0,
				"rarity": clampi((fixed_t if is_fixed else 2) + 1, 1, 6),
				"status": status,
				"item_id": str(bag_info.get("item_id", "")),
				"qty": int(bag_info.get("qty", 0)),
				"desc": str(d.get("desc", "")),
				"sourcing_hint": "Sect pavilions, high-tier auctions, and ruin vaults.",
			})

	var pb_rarities: Array = Array(cfg.get("phu_bao_pattern_rarities", [4, 5, 6]))
	var pb_tier_names := {2: "Core Formation (T2)", 3: "Nascent Soul (T3)", 4: "Deity Transformation (T4)"}
	var pb_max_t: int = maxi(2, max_realm)
	for t_pb in range(2, pb_max_t + 1):
		var idx: int = t_pb - 2
		var pid_pb: String = "phu_bao_t%d" % t_pb
		pattern_seen[pid_pb] = true
		var is_known_pb: bool = c.has_talisman_pattern(pid_pb) or c.has_talisman_pattern("pb_t%d" % t_pb) or c.has_talisman_pattern("phu_bao")
		var bag_pb: Dictionary = Dictionary(bag_patterns.get(pid_pb, bag_patterns.get("pb_t%d" % t_pb, {})))
		var st_pb: String = "known" if is_known_pb else ("in_bag" if not bag_pb.is_empty() else "codex_only")
		var pb_fallback_lbl: String = "%s (T%d)" % [str(gd.realm(t_pb).get("name_en", gd.realm(t_pb).get("name", "T%d" % t_pb))), t_pb]
		pattern_entries.append({
			"id": pid_pb,
			"name": "Talisman Treasure Seal Pattern — %s" % str(pb_tier_names.get(t_pb, pb_fallback_lbl)),
			"kind": "phu_bao",
			"target_id": pid_pb,
			"tier": t_pb,
			"rarity": int(pb_rarities[idx]) if idx < pb_rarities.size() else (t_pb + 2),
			"status": st_pb,
			"item_id": str(bag_pb.get("item_id", "")),
			"qty": int(bag_pb.get("qty", 0)),
			"desc": "Unlocks sealing a direct-hit combat art into a 3-charge Tier %d Talisman Treasure." % t_pb,
			"sourcing_hint": "Sect Talisman Hall vaults, grand auctions, and Core Formation+ ruins.",
		})

	var known_pat_count: int = 0
	for pe in pattern_entries:
		if str((pe as Dictionary).get("status", "")) == "known":
			known_pat_count += 1

	var life_bd: Breakdown = CultivationRules.lifespan(c, gd, sh)
	var out := {
		"realm_count": r_cnt,
		"max_realm": max_realm,
		"venue": _talisman_venue_info(s),
		"skill": {
			"id": skill_id,
			"level": cur_lv,
			"max_level": max_lv,
			"xp": cur_xp,
			"next_xp": xp_per,
			"xp_per_level": xp_per,
		},
		"stats": {
			"than_hon": sh.effective("than_hon", c),
			"thuy_purity": c.linh_can.purity("thuy") if c.linh_can != null else 0.0,
			"khi_van": sh.effective("khi_van", c),
			"talisman_power_pct": sh.total("talisman_power_pct"),
			"has_calligrapher": s.talismans.has_calligrapher(c) if s.talismans != null else false,
		},
		"exhaustion_seasons": c.sealing_exhaustion_seasons,
		"exhaustion_penalty_pct": int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30)),
		"focus_yield_share": float(fy.remaining),
		"focus_yield_pct": int(fy.pct),
		"focus_low": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"stones": c.linh_thach,
		"realm_index": c.realm_index,
		"realm_name": str(gd.realm(c.realm_index).get("name", "Realm %d" % c.realm_index)),
		"age": c.age,
		"lifespan": life_bd.total,
		"year": s.year,
		"season_index": s.season_index(),
		"blocker": blk,
		"look_only": look_only,
		"read_only": look_only or life_ended,
		"sealing_job": sealing_job(s),
		"templates": templates_out,
		"patterns": {
			"known_count": known_pat_count,
			"total_count": pattern_entries.size(),
			"entries": pattern_entries,
		},
		"materials": _talisman_material_rows(s),
		"pouch": talisman_pouch(s),
		"material_hints": talisman_material_hints(s),
		"r4_shelf_cap_lt": 6000,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek live preview for drawing a normal talisman slip batch (`design/ux/talisman-screen.md §2–§3`, AC-1).
## Returns deep-copied Breakdown dicts (`to_dict()`), smart-default vs manual inputs, surplus/Origin/R4/focus
## warnings, XP gains, and purse `before -> after`. Zero WorldDB/Character/RNG mutation.
static func talisman_preview(s: Object, req: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.talismans == null:
		return {"ok": false, "code": "no_game", "reason": "No active game session."}
	var template_id: String = str(req.get("template_id", req.get("talisman_id", "")))
	var tier: int = int(req.get("tier", -1))
	var cache_slot: String = "talisman_preview:%s:%d:%d" % [template_id, tier, req.hash()]
	var key: Array = _talisman_cache_key(s, [template_id, tier, req.hash()])
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var d: Dictionary = s.talismans.def(template_id)
	var blk: Dictionary = s.pending_blocker()
	var fy: Dictionary = _QCommon.season_focus_yield(s)
	var opts: Dictionary = {
		"season_time_used": s.season_time_used,
		"look_only": str(blk.get("kind", "none")) != "none",
	}
	var explicit_inputs: bool = false
	for k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids", "current_market", "altar_level_eff", "seat_hall_success"]:
		if req.has(k):
			opts[k] = req[k]
			if k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids"]:
				explicit_inputs = true
	if req.has("tier"):
		opts["tier"] = tier

	var pv: Dictionary = s.talismans.preview_draw(c, sh, template_id, tier, opts)
	var eff_tier: int = int(pv.get("tier", 0))
	var min_rs: Array = Array(cfg.get("min_rarity", [1, 2, 3, 4, 4]))
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])
	var cur_lv: int = c.skill_level(s.talismans.skill())
	var ink_req: int = int(pv.get("ink", 0))
	var callig: bool = bool(pv.get("calligrapher", false))
	var fail_ref: int = int(floor(float(ink_req) * float(cfg.get("calligrapher_fail_refund", 0.5)))) if callig else 0
	var succ_bd_v: Variant = pv.get("success_breakdown", null)
	var succ_bd_dict: Dictionary = (succ_bd_v as Breakdown).to_dict() if succ_bd_v is Breakdown else {}
	var ink_bd_v: Variant = pv.get("ink_breakdown", null)
	var ink_bd_dict: Dictionary = (ink_bd_v as Breakdown).to_dict() if ink_bd_v is Breakdown else {}
	var picked_mats: Array = Array(pv.get("materials", [])).duplicate(true)
	var picked_cat: Dictionary = Dictionary(pv.get("catalyst", {})).duplicate(true)
	var origin_markets: Array = _talisman_origin_markets(db, picked_mats, picked_cat)
	var raw_warns: Array = Array(pv.get("warnings", [])).duplicate(true)
	var origin_split_warn: bool = origin_markets.size() >= 2
	if not origin_split_warn:
		for w in raw_warns:
			var ws: String = str(w).to_lower()
			if ws.find("origin") != -1 or ws.find("mixed") != -1:
				origin_split_warn = true
				break
	var v_req: int = int(pv.get("v_req", 0))
	var elem_s: String = str(d.get("element", ""))
	var requires_cat: bool = (elem_s != "")
	var v_cat_req: int = maxi(1, int(ceil(0.20 * float(v_req) - 1e-6))) if requires_cat and v_req > 0 else 0

	var out := {
		"ok": bool(pv.get("ok", false)),
		"code": str(pv.get("code", "")),
		"reason": str(pv.get("reason", "")),
		"template_id": template_id,
		"template_name": str(d.get("name", template_id)),
		"tier": eff_tier,
		"min_rarity": min_r,
		"element": elem_s,
		"element_name": gd.element_name(elem_s) if elem_s != "" else "Elementless",
		"requires_catalyst": requires_cat,
		"smart_default_used": not explicit_inputs,
		"success_pct": float(pv.get("success_pct", 0.0)),
		"p_draw": float(pv.get("p_draw", 0.0)),
		"success_breakdown": succ_bd_dict,
		"ink": ink_req,
		"ink_fail_refund": fail_ref,
		"ink_breakdown": ink_bd_dict,
		"stones_before": c.linh_thach,
		"stones_after": maxi(0, c.linh_thach - ink_req),
		"materials": picked_mats,
		"catalyst": picked_cat,
		"v_struct": int(pv.get("v_struct", 0)),
		"v_req": v_req,
		"v_cat": int(pv.get("v_cat", 0)),
		"v_cat_req": v_cat_req,
		"surplus_lt": int(pv.get("surplus", 0)),
		"origin_market": str(pv.get("origin_market", "")),
		"origin_markets": origin_markets,
		"origin_split_warn": origin_split_warn,
		"r4_shelf_cap_warn": min_r >= 4,
		"focus_low_warn": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"focus_yield_pct": int(fy.pct),
		"yield_base": int(pv.get("yield_base", 0)),
		"allow_bonus_yield": bool(pv.get("allow_bonus_yield", true)),
		"expected_yield": float(pv.get("expected_yield", 0.0)),
		"altar_level_eff": int(pv.get("altar_level_eff", 0)),
		"p_altar": float(pv.get("p_altar", 0.0)),
		"p_crit": float(pv.get("p_crit", 0.0)),
		"calligrapher": callig,
		"xp_success": s.talismans.xp_for_draw(d, eff_tier, true, cur_lv, false) if not d.is_empty() else 0,
		"xp_fail": s.talismans.xp_for_draw(d, eff_tier, false, cur_lv, false) if not d.is_empty() else 0,
		"payload_summary": _talisman_payload_summary(d, eff_tier, gd, sh.total("talisman_power_pct")) if not d.is_empty() else "",
		"warnings": raw_warns,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek preview for Tab 3 Phù Bảo sealing & Z7 `Confirm Seal` modal (`design/ux/talisman-screen.md §4–§5`, AC-1).
## Evaluates all 3 unlock gates, partitions known arts via `Talismans.is_sealable_art()`, computes `c_pb`, `M_pb`,
## `sealed_l4_pts`, `gap = 0..2` risk rows, lifespan `before -> after`, and all 7 stop triggers.
static func phu_bao_seal_preview(s: Object, req: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.talismans == null:
		return {"ok": false, "code": "no_game", "reason": "No active game session.", "unlocked": false}
	var cache_slot: String = "phu_bao_seal_preview:%d" % req.hash()
	var key: Array = _talisman_cache_key(s, [req.hash()])
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var pb_cfg: Dictionary = Dictionary(cfg.get("phu_bao", {}))
	var min_realm: int = int(pb_cfg.get("min_realm", 2))
	var min_pb_lv: int = int(pb_cfg.get("min_level", 5))
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))
	var min_rs: Array = Array(cfg.get("min_rarity", [1, 2, 3, 4, 4]))

	var eff_tier: int = clampi(int(req.get("tier", clampi(c.realm_index, min_realm, 4))), min_realm, 4)
	var cur_lv: int = c.skill_level(s.talismans.skill())
	var req_lv: int = maxi(min_pb_lv, int(min_lv_by_tier[clampi(eff_tier, 0, min_lv_by_tier.size() - 1)]))
	var has_any_pb_pat: bool = false
	for t_cand in [2, 3, 4]:
		if c.has_talisman_pattern("phu_bao_t%d" % t_cand) or c.has_talisman_pattern("pb_t%d" % t_cand) or c.has_talisman_pattern("phu_bao"):
			has_any_pb_pat = true
			break
	var has_tier_pat: bool = c.has_talisman_pattern("phu_bao_t%d" % eff_tier) or c.has_talisman_pattern("pb_t%d" % eff_tier) or c.has_talisman_pattern("phu_bao")

	var realm_ok: bool = c.realm_index >= min_realm
	var skill_ok: bool = cur_lv >= min_pb_lv
	var gates := {
		"realm_ok": realm_ok,
		"realm_current": c.realm_index,
		"realm_required": min_realm,
		"realm_label": "Core Formation or higher (%s)" % str(gd.realm(min_realm).get("name", "Realm %d" % min_realm)),
		"skill_ok": skill_ok,
		"skill_tier_ok": cur_lv >= req_lv,
		"skill_current": cur_lv,
		"skill_required": min_pb_lv,
		"skill_tier_required": req_lv,
		"pattern_any_ok": has_any_pb_pat,
		"pattern_tier_ok": has_tier_pat,
		"exhaustion_ok": c.sealing_exhaustion_seasons == 0,
		"exhaustion_seasons": c.sealing_exhaustion_seasons,
		"no_active_job": c.sealing_job == null,
	}
	var unlocked: bool = realm_ok

	var arts_part: Dictionary = _talisman_known_arts_partition(s)
	var whitelisted: Array = Array(arts_part.whitelisted)
	var excluded: Array = Array(arts_part.excluded)
	var art_id: String = str(req.get("art_id", req.get("sealed_art_id", "")))
	if art_id == "" and not whitelisted.is_empty():
		art_id = str((whitelisted[0] as Dictionary).get("id", ""))

	var blk: Dictionary = s.pending_blocker()
	var opts: Dictionary = {
		"season_time_used": s.season_time_used,
		"look_only": str(blk.get("kind", "none")) != "none",
	}
	var explicit_inputs: bool = false
	for k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids", "pattern_id", "art_def"]:
		if req.has(k):
			opts[k] = req[k]
			if k in ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids"]:
				explicit_inputs = true

	var pv: Dictionary = s.talismans.preview_seal_phu_bao(c, sh, eff_tier, art_id, opts)
	var succ_bd_v: Variant = pv.get("success_breakdown", null)
	var succ_bd_dict: Dictionary = (succ_bd_v as Breakdown).to_dict() if succ_bd_v is Breakdown else {}
	var picked_mats: Array = Array(pv.get("materials", [])).duplicate(true)
	var picked_cat: Dictionary = Dictionary(pv.get("catalyst", {})).duplicate(true)
	var origin_markets: Array = _talisman_origin_markets(db, picked_mats, picked_cat)
	var origin_split_warn: bool = origin_markets.size() >= 2
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])

	var art_def: Dictionary = Dictionary(s.talismans.resolve_known_art(c, art_id, opts).get("art_def", {}))
	var sealed_el: String = str(pv.get("sealed_element", ""))
	var l4_pts: int = int(pv.get("sealed_l4_pts", 0))
	var synth_item := {
		"id": "preview_phu_bao",
		"is_phu_bao": true,
		"tier": eff_tier,
		"charges": int(pb_cfg.get("charges", 3)),
		"sealed_art_id": art_id,
		"sealed_element": sealed_el,
		"sealed_l4_pts": l4_pts,
	}
	var spec_own: Dictionary = Talismans.compile_phu_bao_spec(synth_item, c, sh, gd, {"sealed_art_def": art_def})
	var c_pb: float = float(spec_own.get("c_pb", 3.0))
	var m_pb: float = float(spec_own.get("M_pb", 45.0))
	var gap_rows: Array = []
	for g_val in [0, 1, 2]:
		var mock_wielder := Character.new()
		mock_wielder.realm_index = maxi(0, eff_tier - g_val)
		mock_wielder.skills[s.talismans.skill()] = {"level": cur_lv, "xp": 0.0}
		var gspec: Dictionary = Talismans.compile_phu_bao_spec(synth_item, mock_wielder, sh, gd, {"sealed_art_def": art_def})
		gap_rows.append({
			"gap": g_val,
			"wielder_realm_index": mock_wielder.realm_index,
			"wielder_realm_name": str(gd.realm(mock_wielder.realm_index).get("name", "Realm %d" % mock_wielder.realm_index)),
			"windup_s": float(gspec.get("windup_ms", 0)) / 1000.0,
			"qi_share_pct": float(gspec.get("qi_share", 0.0)) * 100.0,
			"blood_ratio_pct": float(gspec.get("blood_ratio", 0.50)) * 100.0,
		})

	var seasons_req: int = int(pv.get("seasons", 2))
	var ink_pb: int = int(pv.get("ink", 0))
	var life_total: float = CultivationRules.lifespan(c, gd, sh).total
	var age_after: float = c.age + float(seasons_req) / 4.0
	var ends_year: int = s.year + int(floor(float(s.season_index() + seasons_req) / 4.0))
	var art_name: String = str(art_def.get("name", art_id))
	var fy: Dictionary = _QCommon.season_focus_yield(s)

	var out := {
		"ok": bool(pv.get("ok", false)),
		"code": str(pv.get("code", "")),
		"reason": str(pv.get("reason", "")),
		"unlocked": unlocked,
		"gates": gates,
		"tier": eff_tier,
		"min_rarity": min_r,
		"sealed_art_id": art_id,
		"sealed_art_name": art_name,
		"sealed_element": sealed_el,
		"sealed_element_name": gd.element_name(sealed_el) if sealed_el != "" else "Elementless",
		"pattern_id": str(pv.get("pattern_id", "")),
		"seasons": seasons_req,
		"ink": ink_pb,
		"v_req": int(pv.get("v_req", 0)),
		"v_struct": int(pv.get("v_struct", 0)),
		"v_cat": int(pv.get("v_cat", 0)),
		"v_cat_req": maxi(1, int(ceil(0.20 * float(int(pv.get("v_req", 0))) - 1e-6))) if sealed_el != "" else 0,
		"surplus_lt": int(pv.get("surplus", 0)),
		"materials": picked_mats,
		"catalyst": picked_cat,
		"smart_default_used": not explicit_inputs,
		"origin_market": str(pv.get("origin_market", "")),
		"origin_markets": origin_markets,
		"origin_split_warn": origin_split_warn,
		"r4_shelf_cap_warn": min_r >= 4,
		"focus_low_warn": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"focus_yield_pct": int(fy.pct),
		"success_pct": float(pv.get("success_pct", 0.0)),
		"p_draw": float(pv.get("p_draw", 0.0)),
		"success_breakdown": succ_bd_dict,
		"c_pb": c_pb,
		"m_pb": m_pb,
		"sealed_l4_pts": l4_pts,
		"charges": int(pb_cfg.get("charges", 3)),
		"uses_per_fight": int(pb_cfg.get("uses_per_fight", 1)),
		"v_q0": int(pv.get("v_q0", 0)),
		"xp_success": s.talismans.xp_for_draw({}, eff_tier, true, cur_lv, true),
		"xp_fail": s.talismans.xp_for_draw({}, eff_tier, false, cur_lv, true),
		"exhaustion_success": int(pv.get("exhaustion_success", 4)),
		"exhaustion_fail": int(pv.get("exhaustion_fail", 2)),
		"exhaustion_penalty_pct": int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30)),
		"stones_before": c.linh_thach,
		"stones_after": maxi(0, c.linh_thach - ink_pb),
		"age_before": c.age,
		"age_after": age_after,
		"lifespan_before": life_total,
		"lifespan_after": life_total,
		"ends_year": ends_year,
		"gap_risk_table": gap_rows,
		"stop_triggers": Array(_SEALING_STOP_TRIGGERS).duplicate(),
		"whitelisted_arts": whitelisted,
		"excluded_arts": excluded,
		"warnings": Array(pv.get("warnings", [])).duplicate(true),
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek active Phù Bảo sealing job snapshot (`null` when idle, or enriched 8-field Dict).
## Deep-copied; leaves `to_dict()` and `rng.state` byte-identical.
static func sealing_job(s: Object) -> Variant:
	if s == null or s.player == null or s.player.sealing_job == null:
		return null
	if not (s.player.sealing_job is Dictionary):
		return null
	var raw: Dictionary = (s.player.sealing_job as Dictionary).duplicate(true)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var total_s: int = maxi(1, int(raw.get("seasons_total", 2)))
	var done_s: int = clampi(int(raw.get("seasons_done", 0)), 0, total_s)
	var art_id: String = str(raw.get("sealed_art_id", ""))
	var art_name: String = art_id
	if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
		var lib_arts: Dictionary = Dictionary(gd.file("combat_library").get("arts", {}))
		if lib_arts.has(art_id) and lib_arts[art_id] is Dictionary:
			art_name = str((lib_arts[art_id] as Dictionary).get("name", art_id))
	var sealed_el: String = str(raw.get("sealed_element", ""))
	var item_details: Array = []
	for raw_id in Array(raw.get("reserved_items", [])):
		var iid: String = str(raw_id)
		var rec: Dictionary = db.get_record("items", iid) if db != null else {}
		item_details.append({
			"id": iid,
			"name": str(rec.get("name", iid)),
			"qty": int(rec.get("qty", 1)),
			"rarity": ItemRarity.of(gd, rec) if (gd != null and not rec.is_empty()) else 1,
		})
	var multi_run: Dictionary = s._multi_run if s._multi_run is Dictionary else {}
	var multi_attached: bool = (not multi_run.is_empty()) and str(multi_run.get("kind", "")) == "seal_phu_bao"
	var blk: Dictionary = s.pending_blocker()
	raw["total_seasons"] = total_s
	raw["elapsed_seasons"] = done_s
	raw["current_season_num"] = mini(total_s, done_s + 1)
	raw["remaining_seasons"] = maxi(0, total_s - done_s)
	raw["sealed_art_name"] = art_name
	raw["sealed_element_name"] = gd.element_name(sealed_el) if (gd != null and sealed_el != "") else "Elementless"
	raw["reserved_item_details"] = item_details
	raw["multi_attached"] = multi_attached
	raw["paused"] = (not multi_attached) or bool(multi_run.get("paused", false))
	raw["stop_latched"] = s._multi_stop_latched
	raw["stop_reason"] = str(multi_run.get("stop_reason", ""))
	raw["can_continue"] = str(blk.get("kind", "none")) == "none" and done_s < total_s
	raw["can_cancel"] = str(blk.get("kind", "none")) == "none"
	return raw.duplicate(true)


## Pure-peek table of the 8 R2–R4 prerequisite crafting materials with live owned quantities
## and biome/market sourcing hints (`design/ux/talisman-screen.md §3.3`, AC-1).
static func talisman_material_hints(s: Object) -> Array:
	if s == null or s.gd == null:
		return []
	var cache_slot: String = "talisman_material_hints"
	var key: Array = _talisman_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Array).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var owned_by_tpl: Dictionary = {}
	if db != null and c != null:
		for raw_it in db.items_of(c.id):
			if not (raw_it is Dictionary):
				continue
			var it: Dictionary = raw_it as Dictionary
			if str(it.get("kind", "")) != "material":
				continue
			if bool(it.get("reserved", false)) or bool(it.get("bound", false)):
				continue
			var tpl: String = str(it.get("template", ""))
			owned_by_tpl[tpl] = int(owned_by_tpl.get(tpl, 0)) + maxi(0, int(it.get("qty", 1)))

	var out: Array = []
	for mid in _TALISMAN_MATERIAL_HINT_IDS:
		var mdef: Dictionary = gd.material(mid)
		var meta: Dictionary = Dictionary(_TALISMAN_MATERIAL_HINTS_META.get(mid, {}))
		var elem_s: String = str(mdef.get("element", ""))
		var rar: int = int(mdef.get("rarity", 2))
		out.append({
			"id": mid,
			"name": str(mdef.get("name", mid)),
			"rarity": rar,
			"element": elem_s,
			"element_name": gd.element_name(elem_s) if elem_s != "" else "Elementless",
			"base_value": int(mdef.get("base_value", 0)),
			"resource_kind": str(mdef.get("resource_kind", "")),
			"owned_qty": int(owned_by_tpl.get(mid, 0)),
			"eligible_tiers": Array(meta.get("eligible_tiers", [])).duplicate(),
			"sourcing_hint": str(meta.get("sourcing_hint", "")),
			"r4_shelf_excluded": rar >= 4,
			"forbidden_note": "linh_thach_khoang is always excluded from talisman crafting.",
		})
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek snapshot of the player's combat talisman pouch, Phù Bảo slot, held fight-prep and
## utility slips, and active transient toggles (`design/ux/talisman-screen.md §3.6`, AC-1).
static func talisman_pouch(s: Object, prep_choices_fn: Callable = Callable()) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_slot: String = "talisman_pouch"
	var key: Array = _talisman_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var stock_cap: int = Talismans.fight_stock_cap(sh, gd)
	var slot_cap: int = int(sh.total("talisman_slots"))
	if slot_cap <= 0:
		slot_cap = 2 + int(c.realm_index >= 2)
	var slotted_combat: Array = []
	for raw_st in c.slotted_talismans:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = (raw_st as Dictionary).duplicate(true)
		var tpl: String = str(st.get("template", ""))
		var t_tier: int = int(st.get("tier", 0))
		var tdef: Dictionary = Talismans.def_of(gd, tpl)
		var qty: int = Talismans.owned_talisman_qty(db, c.id, tpl, t_tier)
		st["name"] = str(tdef.get("name", tpl))
		st["owned_qty"] = qty
		st["uses_per_fight"] = mini(qty, stock_cap)
		st["category"] = str(tdef.get("category", "slotted_combat"))
		st["element"] = str(tdef.get("element", ""))
		st["icon_path"] = _QCommon.item_icon({"kind": "talisman", "template": tpl}, icon_cache)
		slotted_combat.append(st)

	var pb_out: Dictionary = {}
	var run_pb_charges: int = 0
	if c.slotted_phu_bao is Dictionary and not c.slotted_phu_bao.is_empty():
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var pb_rec: Dictionary = db.get_record("items", pb_id) if pb_id != "" else {}
		if not pb_rec.is_empty():
			var charges: int = int(pb_rec.get("charges", 0))
			run_pb_charges = charges
			var spec: Dictionary = Talismans.compile_phu_bao_spec(pb_rec, c, sh, gd, {
				"phu_bao_armed": bool(s._fight_prep_talismans.get("phu_bao_armed", false)),
			})
			var pb_tier: int = int(pb_rec.get("tier", 2))
			pb_out = {
				"item_id": pb_id,
				"name": str(pb_rec.get("name", "Talisman Treasure")),
				"tier": pb_tier,
				"charges": charges,
				"max_charges": int(pb_rec.get("max_charges", 3)),
				"sealed_art_id": str(pb_rec.get("sealed_art_id", "")),
				"sealed_element": str(pb_rec.get("sealed_element", "")),
				"gap": maxi(0, pb_tier - c.realm_index),
				"windup_s": float(spec.get("windup_ms", 0)) / 1000.0,
				"qi_share_pct": float(spec.get("qi_share", 0.0)) * 100.0,
				"blood_ratio_pct": float(spec.get("blood_ratio", 0.50)) * 100.0,
				"blind_auto_arm": bool(pb_rec.get("blind_auto_arm", true)),
				"safety_latch_armed": bool(s._fight_prep_talismans.get("phu_bao_armed", false)),
				"guard_spec": Array(c.slotted_phu_bao.get("guard_spec", [])).duplicate(true),
				"icon_path": _QCommon.item_icon(pb_rec, icon_cache),
			}

	var held_prep: Array = []
	var held_util: Array = []
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	for raw_d in Array(cfg.get("talismans", [])):
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var tid: String = str(d.get("id", ""))
		var cat: String = str(d.get("category", ""))
		if cat == "fight_prep":
			var r_cnt_fp: int = maxi(1, gd.realms().size())
			for t_idx in range(r_cnt_fp):
				var q: int = Talismans.owned_talisman_qty(db, c.id, tid, t_idx)
				if q > 0:
					held_prep.append({
						"template": tid,
						"name": str(d.get("name", tid)),
						"use": str(d.get("use", "")),
						"tier": t_idx,
						"qty": q,
					})
		elif cat in ["world_utility", "breakthrough"]:
			var qu: int = Talismans.owned_talisman_qty(db, c.id, tid)
			if qu > 0:
				held_util.append({
					"template": tid,
					"name": str(d.get("name", tid)),
					"category": cat,
					"use": str(d.get("use", "")),
					"qty": qu,
				})

	var out := {
		"slotted_combat": slotted_combat,
		"slot_cap": slot_cap,
		"free_slots_talisman": maxi(0, slot_cap - slotted_combat.size()),
		"fight_stock_cap": stock_cap,
		"slotted_phu_bao": pb_out,
		"run_pb_charges": run_pb_charges,
		"held_prep": held_prep,
		"held_utilities": held_util,
		"breakthrough_used_this_step": c.talisman_used_this_breakthrough,
		"fight_prep": s._fight_prep_talismans.duplicate(true),
		"dao_prep_choices": prep_choices_fn.call(s, "foreseen") if prep_choices_fn.is_valid() else {"situation": "foreseen", "choices": []},
		"utility_toggles": {
			"breakthrough_override": s._breakthrough_pha_canh_override,
			"event": s._event_talisman_toggles.duplicate(true),
			"travel": s._travel_talisman_toggles.duplicate(true),
		},
		"has_slotted_shield_ward": s._player_has_slotted_shield_ward(),
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)
