extends RefCounted
## Read-only Artifact Refining (#16) projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")


static func _refining_cache_key(s: Object) -> Array:
	var c: Character = s.player
	var sk: String = s.refinery.skill() if s.refinery != null else "luyen_khi"
	var sk_rec: Dictionary = Dictionary(c.skills.get(sk, {}))
	return [
		s.state_revision,
		s.season_index(),
		c.location_id,
		c.home_id,
		c.realm_index,
		c.linh_thach,
		c.natal_item_id,
		c.natal_seasons,
		c.natal_paused,
		c.known_blueprints.size(),
		c.equipped.size(),
		s.db.items_of(c.id).size(),
		s.season_time_used,
		s.has_pending_event(),
		s.has_pending_mercy(),
		int(sk_rec.get("level", 0)),
		float(sk_rec.get("xp", 0.0)),
		c.capabilities.size(),
	]


## Pure-peek Refining Window workbench snapshot (design/ux/refining-window.md Section 8, ADR-0006).
## Memoized ephemerally in [member GameSession._read_cache] by [member GameSession.state_revision] and returned
## as a deep copy ([method Dictionary.duplicate](true)). Never mutates WorldDB, Character, or RNG.
static func refining_view(s: Object) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
		return {}
	var key: Array = _refining_cache_key(s)
	var cached_v: Variant = s._read_cache.get("refining_view", null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var rf: Refinery = s.refinery
	var rcfg: Dictionary = rf.config()
	var sh: StatSheet = s.sheet()
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var art_icon_fn := func(aid: String) -> String: return _QCommon.art_icon(aid, icon_cache)

	# 1. Context & active Earth-Fire Furnace (Rule 4 pre-guards -> CaveAbode.eff_level)
	var place: Dictionary = db.get_record("places", c.location_id)
	var at_home: bool = c.home_id != "" and c.location_id == c.home_id
	var furn_eff: int = Refinery.furnace_level_eff(gd, db, c)
	var furn_owned_lv: int = 0
	if c.home_id != "":
		var home_p: Dictionary = db.get_record("places", c.home_id)
		var l1_mine: Variant = home_p.get("qi", {}).get("layer1", {}).get(c.id, {})
		if l1_mine is Dictionary:
			var f_ent: Variant = (l1_mine as Dictionary).get(Refinery.FURNACE_WORK_ID, {})
			if f_ent is Dictionary and not bool((f_ent as Dictionary).get("left", false)):
				furn_owned_lv = int((f_ent as Dictionary).get("level", 0))
	var furn_state: String = "none"
	if furn_eff > 0:
		furn_state = "active"
	elif furn_owned_lv > 0:
		furn_state = "dormant" if at_home else "away"
	var furn_bonuses := {
		"rs": float(furn_eff) * float(rcfg.get("furnace_success_per_level", 4.0)),
		"heat": float(furn_eff) * float(rcfg.get("furnace_grade_heat", 0.08)),
		"cut_raw": float(furn_eff) * float(rcfg.get("furnace_fuel_cut_per_level", 0.03)),
	}

	# 2. Seat artifact_forge & W4 Commission status
	var seat_st: Dictionary = rf.seat_commission_status(c, c.location_id)
	var comm_reason: String = str(seat_st.get("refusal_reason", ""))
	var seat_view := {
		"forge_level": int(seat_st.get("forge_level", 0)),
		"seat_max_tier": int(seat_st.get("seat_max_tier", 0)),
		"seat_holder_realm_index": int(seat_st.get("seat_holder_realm_index", 0)),
		"commission_allowed": bool(seat_st.get("allowed", false)),
		"commission_refusal_reason": comm_reason,
		"commission_refusal_key": "" if comm_reason == "" else ("err.refining.commission." + comm_reason),
		"embargo_state": str(seat_st.get("embargo_state", "open")),
		"is_member": bool(seat_st.get("is_member", false)),
		"standing": float(seat_st.get("standing", 0.0)),
		"holder_sect_id": str(seat_st.get("holder_sect_id", "")),
		"controlling_sect_id": str(seat_st.get("controlling_sect_id", "")),
	}

	# 3. Crafter mastery & sheet modifiers
	var sk: String = rf.skill()
	var sk_rec: Dictionary = Dictionary(c.skills.get(sk, {}))
	var lv: int = int(sk_rec.get("level", 0))
	var max_lv: int = int(rcfg.get("max_level", 9))
	var xp: float = float(sk_rec.get("xp", 0.0))
	var xp_next: float = 0.0 if lv >= max_lv else float(rcfg.get("xp_per_level", 100.0)) * float(lv + 1)
	var crafter_view := {
		"realm_index": c.realm_index,
		"linh_thach": c.linh_thach,
		"level": lv,
		"max_level": max_lv,
		"xp": xp,
		"xp_next": xp_next,
		"kim": c.linh_can.purity("kim"),
		"hoa": c.linh_can.purity("hoa"),
		"rs_total": sh.total("refining_success") + float(furn_bonuses.rs),
		"rgc": sh.total("refine_grade_chance"),
		"has_forge_scarred": rf.has_forge_scarred(c),
	}

	# 4. Lock / focus status
	var ev_wait: bool = s.has_pending_event() or s.has_pending_mercy()
	var focus_share: float = InteractionRules.focus_yield_share(s.season_time_used)
	var has_focus: bool = InteractionRules.has_focus_time(s.season_time_used, Refinery.FOCUS_TIME_REQUIRED)
	var blocker_key: String = ""
	if ev_wait:
		blocker_key = "err.refining.event_waiting"
	elif not has_focus:
		blocker_key = "err.refining.insufficient_focus_time"
	var locks_view := {
		"event_waiting": ev_wait,
		"focus_yield_share": focus_share,
		"season_time_used": s.season_time_used,
		"can_timed_action": (not ev_wait) and has_focus,
		"can_free_action": not ev_wait,
		"top_blocker_key": blocker_key,
		"top_blocker_params": {"focus_pct": int(round(focus_share * 100.0))},
	}

	# 5. 22 Artifact Bases
	var bases_out: Array = []
	for raw_b in gd.artifacts_file().get("bases", []):
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var bid: String = str(b.get("id", ""))
		var roles_a: Array = Array(b.get("roles", [])).duplicate()
		var atk_b: float = float(b.get("attack", 0.0))
		var def_b: float = float(b.get("defense", 0.0))
		bases_out.append({
			"id": bid,
			"name": str(b.get("name", bid)),
			"role": str(roles_a[0]) if not roles_a.is_empty() else "",
			"roles": roles_a,
			"icon_path": _QCommon.item_icon({"kind": "artifact", "base": bid}, icon_cache),
			"base_value": int(b.get("base_value", 0)),
			"attack": atk_b,
			"defense": def_b,
			"is_zero_stat": atk_b <= 0.0 and def_b <= 0.0,
		})

	# 6. Repeatable Named Blueprints catalogue
	var bp_min_tiers: Array = Array(rcfg.get("blueprint_min_tier", [0, 0, 1, 2]))
	var bp_min_levels: Array = Array(rcfg.get("blueprint_min_level", [0, 1, 3, 5]))
	var blueprints_out: Array = []
	for raw_n in gd.named_items():
		if not (raw_n is Dictionary):
			continue
		var nt: Dictionary = raw_n as Dictionary
		var nid: String = str(nt.get("id", ""))
		if nid == "" or not s.items.is_craftable_named(nid):
			continue
		var g_idx: int = int(nt.get("grade", 1))
		var b_id: String = str(nt.get("base", ""))
		var b_def: Dictionary = gd.artifact_base(b_id)
		var b_roles: Array = Array(b_def.get("roles", []))
		var b_atk: float = float(b_def.get("attack", 0.0))
		var b_def_v: float = float(b_def.get("defense", 0.0))
		var min_t: int = int(bp_min_tiers[clampi(g_idx, 0, maxi(0, bp_min_tiers.size() - 1))]) if not bp_min_tiers.is_empty() else 0
		var min_l: int = int(bp_min_levels[clampi(g_idx, 0, maxi(0, bp_min_levels.size() - 1))]) if not bp_min_levels.is_empty() else 0
		var sect_hint: String = str(nt.get("sect", ""))
		blueprints_out.append({
			"id": nid,
			"name": str(nt.get("name", nid)),
			"base_id": b_id,
			"role": str(b_roles[0]) if not b_roles.is_empty() else "",
			"icon_path": _QCommon.item_icon({"kind": "artifact", "base": b_id, "named": nid}, icon_cache),
			"base_value": int(b_def.get("base_value", 0)),
			"attack": b_atk,
			"defense": b_def_v,
			"grade": g_idx,
			"element": str(nt.get("element", "")),
			"min_tier": min_t,
			"min_level": min_l,
			"known": c.has_blueprint(nid),
			"is_zero_stat": b_atk <= 0.0 and b_def_v <= 0.0,
			"source_hint_key": ("sect." + sect_hint) if sect_hint != "" else "source.market_or_ruins",
		})

	# 7. Owned Materials, Artifacts, & Blueprint Items (single pass over db.items_of(c.id))
	var placed: Dictionary = EquipSlots.assign(c, gd, db, sh)
	var slot_of: Dictionary = Dictionary(placed.get("slot_of", {}))
	var unslotted_arr: Array = Array(placed.get("unslotted", []))
	var materials_out: Array = []
	var artifacts_out: Array = []
	var blueprint_items_out: Array = []
	var max_tier: int = Array(rcfg.get("difficulty", [40, 60, 75, 85, 90])).size() - 1
	var grades_max: int = maxi(0, Array(gd.artifacts_file().get("grades", [])).size() - 1)

	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if it.has("destroyed_year"):
			continue
		var iid: String = str(it.get("id", ""))
		var kind: String = str(it.get("kind", ""))
		if kind == "material":
			var tpl: String = str(it.get("template", ""))
			var mdef: Dictionary = gd.material(tpl)
			var forbidden: bool = tpl == Refinery.FORBIDDEN_MATERIAL_ID or mdef.is_empty()
			var r_val: int = int(mdef.get("rarity", it.get("rarity", 0)))
			var bv: int = int(mdef.get("base_value", it.get("value", 1)))
			materials_out.append({
				"item_id": iid,
				"template_id": tpl,
				"name": str(it.get("name", mdef.get("name", tpl))),
				"kind": "material",
				"rarity": r_val,
				"element": str(mdef.get("element", it.get("element", ""))),
				"resource_kind": rf.material_resource_kind(tpl) if not mdef.is_empty() else "ore",
				"base_value": bv,
				"qty": int(it.get("qty", 1)),
				"origin_market": str(it.get("origin_market", "")),
				"bound": bool(it.get("bound", false)),
				"reserved": bool(it.get("reserved", false)),
				"icon_path": _QCommon.item_icon(it, icon_cache),
				"eligible": not forbidden,
				"refusal_key": "err.refining.forbidden_material" if tpl == Refinery.FORBIDDEN_MATERIAL_ID else ("" if not forbidden else "err.refining.unknown_material"),
			})
		elif kind == "artifact":
			var b_id: String = str(it.get("base", ""))
			var b_def: Dictionary = gd.artifact_base(b_id)
			var is_zero: bool = float(b_def.get("attack", it.get("attack", 0.0))) <= 0.0 and float(b_def.get("defense", it.get("defense", 0.0))) <= 0.0
			var is_eq: bool = c.equipped.has(iid)
			var is_unslot: bool = is_eq and unslotted_arr.has(iid)
			var active_sl: String = "" if (not is_eq or is_unslot) else str(slot_of.get(iid, ""))
			var is_natal: bool = iid == c.natal_item_id
			var tier_v: int = int(it.get("tier", 0))
			var grade_v: int = int(it.get("grade", 0))
			var named_v: String = str(it.get("named", ""))
			var is_uniq: bool = bool(it.get("unique", false))
			var is_bound: bool = bool(it.get("bound", false))
			var affixes_v: Array = Array(it.get("affixes", [])).duplicate(true)
			var can_tr: bool = (not is_zero) and (not b_def.is_empty()) and tier_v < max_tier and (tier_v + 1) <= c.realm_index
			var is_rolled: bool = named_v == "" and not is_uniq
			var can_ta: bool = is_rolled and (not b_def.is_empty()) and tier_v <= c.realm_index and not affixes_v.is_empty()
			var can_tb: bool = is_rolled and (not b_def.is_empty()) and tier_v <= c.realm_index and grade_v < mini(grades_max, tier_v + 2)
			var can_nat: bool = is_eq and (not is_unslot) and (not is_natal) and (float(it.get("attack", 0.0)) > 0.0 or float(it.get("defense", 0.0)) > 0.0)
			var is_qtoken: bool = bool(it.get("quest_token", false)) or bool(it.get("is_quest_item", false)) or str(it.get("quest_id", "")) != ""
			var req_quest: bool = is_bound and s._is_item_required_by_active_quest(iid, it)
			var can_disc: bool = is_bound and (not is_qtoken) and (not req_quest)
			artifacts_out.append({
				"item_id": iid,
				"template_id": named_v if named_v != "" else b_id,
				"base_id": b_id,
				"name": str(it.get("name", iid)),
				"kind": "artifact",
				"rarity": ItemRarity.of(gd, it),
				"element": str(it.get("element", "")),
				"resource_kind": "",
				"base_value": int(b_def.get("base_value", 0)),
				"value": int(s.items.value_of(it)),
				"qty": 1,
				"origin_market": str(it.get("origin_market", "")),
				"tier": tier_v,
				"grade": grade_v,
				"attack": float(it.get("attack", 0.0)),
				"defense": float(it.get("defense", 0.0)),
				"bound": is_bound,
				"unique": is_uniq,
				"named": named_v,
				"affixes": affixes_v,
				"equipped": is_eq,
				"active_slot": active_sl,
				"is_natal": is_natal,
				"icon_path": _QCommon.item_icon(it, icon_cache),
				"is_zero_stat": is_zero,
				"can_tier_raise": can_tr,
				"can_temper_a": can_ta,
				"can_temper_b": can_tb,
				"can_attune_natal": can_nat,
				"can_discard": can_disc,
				"eligible": can_tr or can_ta or can_tb or can_nat,
				"refusal_key": "err.refining.active_quest_target" if req_quest else ("err.refining.zero_stat_jewellery" if is_zero else ""),
			})
		elif kind == "artifact_blueprint":
			var tpl_bp: String = str(it.get("template", ""))
			var tmpl_d: Dictionary = gd.named_item(tpl_bp)
			var valid_bp: bool = (not tmpl_d.is_empty()) and s.items.is_craftable_named(tpl_bp)
			var known_bp: bool = c.has_blueprint(tpl_bp)
			var rkey: String = ""
			if not valid_bp:
				rkey = "err.refining.removed_template" if tmpl_d.is_empty() else "err.refining.not_craftable"
			elif known_bp:
				rkey = "err.refining.already_known"
			blueprint_items_out.append({
				"item_id": iid,
				"template_id": tpl_bp,
				"name": str(it.get("name", tpl_bp)),
				"grade": int(it.get("grade", 1)),
				"qty": int(it.get("qty", 1)),
				"known": known_bp,
				"valid": valid_bp,
				"refusal_key": rkey,
			})

	materials_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) < int(b.rarity)
		if int(a.base_value) != int(b.base_value):
			return int(a.base_value) < int(b.base_value)
		if str(a.template_id) != str(b.template_id):
			return str(a.template_id) < str(b.template_id)
		if str(a.origin_market) != str(b.origin_market):
			return str(a.origin_market) < str(b.origin_market)
		return str(a.item_id) < str(b.item_id)
	)
	artifacts_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a.is_natal) != bool(b.is_natal):
			return bool(a.is_natal)
		if bool(a.equipped) != bool(b.equipped):
			return bool(a.equipped)
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		if int(a.grade) != int(b.grade):
			return int(a.grade) > int(b.grade)
		return str(a.item_id) < str(b.item_id)
	)

	# 8. Natal Treasure Status & W4 Cap #3 (cap_3_slot_active strictly keyed on natal_item_id != "")
	var now_s: int = Ties.now(db) if db != null else 0
	var nat_eff: int = c.natal_seasons if c.is_player else (c.natal_base_seasons if c.natal_paused else BuildGenerator.natal_seasons_eff(c, now_s))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var natal_card: Dictionary = {}
	if c.natal_item_id != "":
		var nit: Dictionary = db.get_record("items", c.natal_item_id)
		if not nit.is_empty():
			var n_unslotted: bool = unslotted_arr.has(c.natal_item_id)
			var n_slot: String = "" if n_unslotted else str(slot_of.get(c.natal_item_id, ""))
			natal_card = ItemCard.build(gd, nit, {
				"linh_can": c.linh_can,
				"equipped": c.equipped.has(c.natal_item_id),
				"slot": n_slot,
				"unslotted": n_unslotted,
				"is_natal": true,
				"natal_seasons": nat_eff,
				"natal_paused": c.natal_paused,
				"nurtured_years": int(nat_eff / spy),
				"equipped_named_ids": _QCommon.equipped_named_ids(db, placed),
				"value": s.items.value_of(nit),
				"icon": _QCommon.item_icon(nit, icon_cache),
				"art_icon_fn": art_icon_fn,
			})
	var has_cap3: bool = c.has_capability(3)
	var natal_view := {
		"natal_item_id": c.natal_item_id,
		"natal_item_card": natal_card,
		"natal_seasons": nat_eff,
		"natal_paused": c.natal_paused,
		"natal_bonus_pct": 0.0 if c.natal_paused else Refinery.natal_bonus_pct(gd, nat_eff),
		"natal_mult": BuildGenerator.natal_mult(gd, c, now_s),
		"has_single_artifact": sh.has_flag("single_artifact"),
		"has_cap_3": has_cap3,
		"cap_3_slot_active": has_cap3 and c.natal_item_id != "",
	}

	var view := {
		"realm_count": maxi(1, gd.realms().size()),
		"max_realm": maxi(0, gd.realms().size() - 1),
		"context": {
			"place_id": c.location_id,
			"place_name": str(place.get("name", c.location_id)),
			"at_home": at_home,
			"furnace_level_eff": furn_eff,
			"furnace_state": furn_state,
			"bonuses": furn_bonuses,
		},
		"seat": seat_view,
		"crafter": crafter_view,
		"locks": locks_view,
		"bases": bases_out,
		"blueprints": blueprints_out,
		"blueprint_items": blueprint_items_out,
		"materials": materials_out,
		"artifacts": artifacts_out,
		"natal": natal_view,
	}
	s.cache_put("refining_view", {"key": key, "data": view})
	return view.duplicate(true)


static func _normalize_query_mats(cfg: Dictionary) -> Variant:
	if cfg.has("materials") and cfg["materials"] != null:
		var raw_a: Variant = cfg["materials"]
		if raw_a is Array:
			var out_a: Array = []
			for entry in raw_a as Array:
				if entry is Dictionary:
					var d: Dictionary = entry as Dictionary
					var qty_v: int = int(d.get("take", d.get("qty", 0)))
					if qty_v > 0:
						out_a.append({"id": str(d.get("id", d.get("item_id", ""))), "take": qty_v})
			return out_a
	if cfg.has("mats") and cfg["mats"] != null:
		var raw_m: Variant = cfg["mats"]
		if raw_m is Array:
			var out_m: Array = []
			for entry in raw_m as Array:
				if entry is Dictionary:
					var d: Dictionary = entry as Dictionary
					var qty_v: int = int(d.get("qty", d.get("take", 0)))
					if qty_v > 0:
						out_m.append({"id": str(d.get("item_id", d.get("id", ""))), "take": qty_v})
			return out_m
		elif raw_m is Dictionary:
			var out_d: Array = []
			var mkeys: Array = (raw_m as Dictionary).keys()
			mkeys.sort()
			for k in mkeys:
				var qty_v: int = int((raw_m as Dictionary)[k])
				if qty_v > 0:
					out_d.append({"id": str(k), "take": qty_v})
			return out_d
	return null


static func _pad_grade_probs(probs: PackedFloat64Array) -> Array:
	var out: Array = []
	for i in 5:
		out.append(float(probs[i]) if i < probs.size() else 0.0)
	return out


## Pure-peek live Refining preview for any RefiningWindow configuration [param cfg]
## (design/ux/refining-window.md Section 8, ADR-0006, ADR-0002).
## Never mutates WorldDB, Character, or RNG; returns a deep copy ([method Dictionary.duplicate](true)).
static func refining_preview(s: Object, cfg: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
		return {"ok": false, "code": "unavailable", "refusal_key": "err.refining.unavailable", "reason": "session unavailable"}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var rf: Refinery = s.refinery
	var rcfg: Dictionary = rf.config()
	var sh: StatSheet = s.sheet()

	var op: String = str(cfg.get("op", Refinery.OP_CUSTOM)).strip_edges().to_lower()
	if op == "temper_reroll":
		op = Refinery.OP_TEMPER_A
	elif op == "temper_elevate" or op == "elevate_grade":
		op = Refinery.OP_TEMPER_B
	elif op == "commission_tier_raise":
		op = Refinery.OP_COMMISSION

	var ev_wait: bool = s.has_pending_event() or s.has_pending_mercy()
	var seat_st: Dictionary = rf.seat_commission_status(c, c.location_id)
	var comm_reason: String = str(seat_st.get("refusal_reason", ""))
	var furn_eff: int = Refinery.furnace_level_eff(gd, db, c)
	var hoa: float = c.linh_can.purity("hoa")
	var rgc: float = sh.total("refine_grade_chance")
	var scarred: bool = rf.has_forge_scarred(c)
	var max_tier: int = Array(rcfg.get("difficulty", [40, 60, 75, 85, 90])).size() - 1

	var mats_norm: Variant = _normalize_query_mats(cfg)
	var check_opts: Dictionary = {
		"event_waiting": s.has_pending_event(),
		"pending_mercy": s.has_pending_mercy(),
		"season_time_used": s.season_time_used,
		"furnace_level_eff": furn_eff,
		"refine_grade_chance": rgc,
		"forge_scarred": scarred,
	}
	if mats_norm != null:
		check_opts["materials"] = mats_norm
	if cfg.has("tie_break_elem"):
		check_opts["tie_break_elem"] = str(cfg["tie_break_elem"])
	if cfg.has("variant_elem"):
		check_opts["variant_elem"] = str(cfg["variant_elem"])
	if cfg.has("lock_affix_id"):
		check_opts["lock_affix_id"] = str(cfg["lock_affix_id"])
	if cfg.has("lock_index"):
		check_opts["lock_index"] = int(cfg["lock_index"])
	if cfg.has("current_market"):
		check_opts["current_market"] = str(cfg["current_market"])

	var out := {
		"ok": false,
		"code": "",
		"refusal_key": "",
		"refusal_params": {},
		"reason": "",
		"op": op,
		"tier": 0,
		"p_refine": 0.0,
		"p_breakdown": {},
		"v_struct": 0,
		"v_cat": 0,
		"v_req": 0,
		"min_rarity": 1,
		"rho": 0.0,
		"rho_bonus_pp": 0.0,
		"base_elem": "",
		"element": "",
		"tied_elems": [],
		"eligible_variants": [],
		"origin_market": "",
		"grade_cap": 0,
		"grade_probs": [0.0, 0.0, 0.0, 0.0, 0.0],
		"p_crit": 0.0,
		"affix_weights": {},
		"diff": {},
		"fuel_total": 0,
		"fuel_burn_craft": 0,
		"fuel_commission_fee": 0,
		"fuel_payee": "",
		"fuel_payee_cause": "burn_craft",
		"fuel_payee_label": "burn_craft",
		"fuel_breakdown": {
			"hoa_purity": hoa,
			"furnace_level_eff": furn_eff,
			"fuel_cut": rf.fuel_cut(hoa, furn_eff),
		},
		"unbound_fuel": 0,
		"personal_fuel": 0,
		"xp_success": 0.0,
		"xp_fail": 0.0,
		"commission_allowed": bool(seat_st.get("allowed", false)),
		"commission_refusal_key": "" if comm_reason == "" else ("err.refining.commission." + comm_reason),
		"embargo_state": str(seat_st.get("embargo_state", "open")),
		"advisories": [],
		"confirm_reasons": [],
	}

	if op == "attune_natal":
		var iid: String = str(cfg.get("item_id", ""))
		var ck: Dictionary = rf.check_attune_natal(c, iid, sh, check_opts)
		out["ok"] = bool(ck.ok)
		out["code"] = str(ck.get("code", ""))
		out["reason"] = str(ck.get("reason", ""))
		out["refusal_key"] = "" if bool(ck.ok) else ("err.refining." + str(ck.get("code", "invalid")))
		out["p_refine"] = 1.0
		if bool(ck.ok) and bool(ck.get("switching", false)):
			(out["confirm_reasons"] as Array).append("natal_switch_reset")
		return out.duplicate(true)

	# Determine target tier, base_id, grade, and run authoritative Refinery check
	var tier: int = clampi(int(cfg.get("tier", c.realm_index)), 0, max_tier)
	var base_id: String = str(cfg.get("base_id", ""))
	var named_id: String = str(cfg.get("named_id", ""))
	var item_id: String = str(cfg.get("item_id", ""))
	var grade: int = 0
	var target_elem: String = ""
	var bound_mode: bool = false
	if cfg.has("bound"):
		bound_mode = bool(cfg["bound"])
	elif cfg.has("bound_mode"):
		var bm: Variant = cfg["bound_mode"]
		bound_mode = bool(bm) if bm is bool else (str(bm).strip_edges().to_lower() in ["personal", "bound", "true", "1"])

	var item_rec: Dictionary = db.get_record("items", item_id) if item_id != "" else {}
	var ck: Dictionary = {}

	if op == Refinery.OP_CUSTOM:
		check_opts["op"] = Refinery.OP_CUSTOM
		check_opts["bound"] = bound_mode
		ck = rf.check(c, base_id, tier, sh, check_opts)
		var bdef: Dictionary = gd.artifact_base(base_id)
		if not bdef.is_empty() and float(bdef.get("attack", 0.0)) <= 0.0 and float(bdef.get("defense", 0.0)) <= 0.0 and tier > 2:
			(out["advisories"] as Array).append("advisory.refining.zero_stat_jewellery_high_tier")
		if bound_mode:
			(out["advisories"] as Array).append("advisory.refining.personal_bound_no_deliver_gift")
			(out["confirm_reasons"] as Array).append("bind_on_forge")
	elif op == Refinery.OP_NAMED:
		var tmpl: Dictionary = gd.named_item(named_id)
		base_id = str(tmpl.get("base", ""))
		grade = int(tmpl.get("grade", 1))
		target_elem = str(tmpl.get("element", ""))
		ck = rf.check_named(c, named_id, tier, sh, check_opts)
		(out["confirm_reasons"] as Array).append("bind_on_forge")
		var bdef_n: Dictionary = gd.artifact_base(base_id)
		var bp_mins: Array = Array(rcfg.get("blueprint_min_tier", [0, 0, 1, 2]))
		var min_t_bp: int = int(bp_mins[clampi(grade, 0, maxi(0, bp_mins.size() - 1))]) if not bp_mins.is_empty() else 0
		if not bdef_n.is_empty() and float(bdef_n.get("attack", 0.0)) <= 0.0 and float(bdef_n.get("defense", 0.0)) <= 0.0 and tier > min_t_bp:
			(out["advisories"] as Array).append("advisory.refining.zero_stat_jewellery_high_tier")
	elif op == Refinery.OP_TIER_RAISE:
		if not item_rec.is_empty():
			base_id = str(item_rec.get("base", ""))
			grade = int(item_rec.get("grade", 0))
			target_elem = str(item_rec.get("element", ""))
			tier = mini(max_tier, int(item_rec.get("tier", 0)) + 1)
		ck = rf.check_tier_raise(c, item_id, sh, check_opts)
		(out["confirm_reasons"] as Array).append("bind_on_reforge")
	elif op == Refinery.OP_COMMISSION:
		if not item_rec.is_empty():
			base_id = str(item_rec.get("base", ""))
			grade = int(item_rec.get("grade", 0))
			target_elem = str(item_rec.get("element", ""))
			tier = mini(max_tier, int(item_rec.get("tier", 0)) + 1)
		ck = rf.check_commission(c, item_id, sh, check_opts)
		(out["confirm_reasons"] as Array).append("bind_on_reforge")
	elif op == Refinery.OP_TEMPER_A or op == Refinery.OP_TEMPER_B:
		if not item_rec.is_empty():
			base_id = str(item_rec.get("base", ""))
			grade = int(item_rec.get("grade", 0))
			target_elem = str(item_rec.get("element", ""))
			tier = clampi(int(item_rec.get("tier", 0)), 0, max_tier)
		ck = rf.check_temper(c, item_id, op, sh, check_opts)
		if op == Refinery.OP_TEMPER_B:
			(out["confirm_reasons"] as Array).append("bind_on_reforge")
	else:
		out["code"] = "invalid_op"
		out["refusal_key"] = "err.refining.invalid_op"
		out["reason"] = "unknown refining operation '%s'" % op
		return out.duplicate(true)

	# Populate baseline requirements & material stats even when check fails (zero divide-by-zero / NaN)
	var min_r: int = int(Array(rcfg.get("min_rarity", [1, 2, 3, 4, 4]))[tier])
	var v_req: int = rf.required_v_struct(tier, op, grade)
	out["tier"] = tier
	out["min_rarity"] = min_r
	out["v_req"] = v_req

	var units_for_stats: Array = []
	if bool(ck.ok) and ck.has("materials"):
		units_for_stats = Array(ck.materials)
	elif mats_norm is Array:
		units_for_stats = mats_norm as Array

	var v_struct: int = int(ck.get("v_struct", 0))
	var v_cat: int = int(ck.get("v_cat", 0))
	var avg_r: float = float(ck.get("avg_rarity", float(min_r)))
	var rho: float = float(ck.get("rho", 0.0))
	if not bool(ck.ok) and not units_for_stats.is_empty():
		var analysis_fb: Dictionary = rf.analyze_structural_materials(units_for_stats, min_r)
		v_struct = int(analysis_fb.v_struct)
		var r_sum: float = 0.0
		for en in Array(analysis_fb.entries):
			var md_fb: Dictionary = gd.material(str((en as Dictionary).get("template", "")))
			r_sum += float((en as Dictionary).get("value", 0)) * float(md_fb.get("rarity", min_r))
		if v_struct > 0:
			avg_r = r_sum / float(v_struct)
			rho = float(v_struct) / float(maxi(1, v_req))
		for u_fb in units_for_stats:
			var it_fb: Dictionary = db.get_record("items", str((u_fb as Dictionary).get("id", "")))
			var md_c: Dictionary = gd.material(str(it_fb.get("template", "")))
			if not md_c.is_empty() and int(md_c.get("rarity", 0)) < min_r:
				v_cat += int((u_fb as Dictionary).get("take", 0)) * maxi(1, int(md_c.get("base_value", 1)))
	out["v_struct"] = v_struct
	out["v_cat"] = v_cat
	out["rho"] = rho
	var eff_rho: float = maxf(1.0, rho) if v_struct >= v_req and v_req > 0 else 1.0
	out["rho_bonus_pp"] = rf.rho_bonus_pp(op, eff_rho)

	# Success chance Breakdown (always computed cleanly)
	var chance_bd: Breakdown
	if op == Refinery.OP_COMMISSION:
		var flv: int = int(seat_st.get("forge_level", 0))
		chance_bd = rf.commission_success_chance(tier, flv, eff_rho)
	else:
		chance_bd = rf.success_chance(c, sh, tier, {
			"op": op,
			"grade": grade,
			"rho": eff_rho,
			"furnace_level_eff": furn_eff,
		})
	out["p_refine"] = chance_bd.total / 100.0
	out["p_breakdown"] = chance_bd.to_dict()

	# Grade cap / probabilities / crit / element / affix weights / origin_market
	var cap: int = int(ck.get("grade_cap", rf.grade_cap(tier, c.skill_level(rf.skill()), avg_r, rgc)))
	out["grade_cap"] = cap
	if op == Refinery.OP_CUSTOM:
		var heat_s: float = rf.grade_heat(tier, eff_rho, avg_r, rgc, furn_eff)
		var probs: PackedFloat64Array = rf.grade_probs_pre_crit(cap, heat_s, scarred)
		out["grade_probs"] = _pad_grade_probs(probs)
		out["p_crit"] = rf.crit_chance(c, sh)
		if not units_for_stats.is_empty() and v_struct > 0:
			var an_c: Dictionary = rf.analyze_structural_materials(units_for_stats, min_r)
			var el_c: Dictionary = rf.resolve_custom_element(c, an_c.elem_values, an_c.elem_shares, check_opts)
			out["element"] = str(el_c.get("element", ""))
			out["base_elem"] = str(el_c.get("tied_elements", [""])[0]) if not Array(el_c.get("tied_elements", [])).is_empty() else ""
			out["tied_elems"] = Array(el_c.get("tied_elements", [])).duplicate()
			out["eligible_variants"] = Array(el_c.get("eligible_variants", [])).duplicate()
			out["affix_weights"] = rf.compute_affix_weights(base_id, str(el_c.get("element", "")), units_for_stats, min_r)
			out["origin_market"] = rf.origin_market_of_structural(c, units_for_stats, min_r, str(cfg.get("current_market", "")))
		else:
			out["eligible_variants"] = []
	elif op == Refinery.OP_NAMED:
		out["element"] = target_elem
		out["base_elem"] = target_elem
		if not units_for_stats.is_empty() and v_struct > 0:
			out["origin_market"] = rf.origin_market_of_structural(c, units_for_stats, min_r, str(cfg.get("current_market", "")))
	elif op == Refinery.OP_TEMPER_A or op == Refinery.OP_TEMPER_B:
		out["element"] = target_elem
		out["base_elem"] = target_elem
		if bool(ck.ok) and ck.has("affix_weights"):
			out["affix_weights"] = Dictionary(ck.affix_weights).duplicate(true)
	else:
		out["element"] = target_elem
		out["base_elem"] = target_elem

	# Fuel & Ledger Split
	if not gd.artifact_base(base_id).is_empty():
		if op == Refinery.OP_CUSTOM:
			var u_fuel: int = rf.custom_fuel_from_inputs(base_id, tier, false, c.skill_level(rf.skill()), avg_r, eff_rho, hoa, furn_eff, rgc, scarred)
			var p_fuel: int = rf.custom_fuel_from_inputs(base_id, tier, true, c.skill_level(rf.skill()), avg_r, eff_rho, hoa, furn_eff, rgc, scarred)
			out["unbound_fuel"] = u_fuel
			out["personal_fuel"] = p_fuel
			var chosen_f: int = p_fuel if bound_mode else u_fuel
			out["fuel_total"] = chosen_f
			out["fuel_burn_craft"] = chosen_f
		elif op == Refinery.OP_NAMED:
			var nf: int = rf.named_fuel_from_inputs(base_id, tier, grade, hoa, furn_eff)
			out["fuel_total"] = nf
			out["fuel_burn_craft"] = nf
		elif op == Refinery.OP_TIER_RAISE:
			var from_t: int = int(item_rec.get("tier", maxi(0, tier - 1)))
			var trf: int = rf.tier_raise_fuel_from_inputs(base_id, from_t, grade, hoa, furn_eff, eff_rho)
			out["fuel_total"] = trf
			out["fuel_burn_craft"] = trf
		elif op == Refinery.OP_COMMISSION:
			var from_tc: int = int(item_rec.get("tier", maxi(0, tier - 1)))
			var split: Dictionary = rf.commission_fuel_breakdown(base_id, from_tc, grade)
			var payee_info: Dictionary = rf.commission_fee_payee(c, c.location_id)
			out["fuel_total"] = int(split.total)
			out["fuel_burn_craft"] = int(split.base)
			out["fuel_commission_fee"] = int(split.fee)
			out["fuel_payee"] = str(payee_info.payee)
			out["fuel_payee_cause"] = str(payee_info.cause)
			out["fuel_payee_label"] = str(payee_info.label)
			out["fuel_breakdown"]["fuel_cut"] = 0.0
		elif op == Refinery.OP_TEMPER_A:
			var locked_a: bool = str(cfg.get("lock_affix_id", "")) != "" or int(cfg.get("lock_index", -1)) >= 0
			var taf: int = rf.temper_a_fuel_from_inputs(base_id, tier, grade, locked_a, scarred, hoa, furn_eff)
			out["fuel_total"] = taf
			out["fuel_burn_craft"] = taf
		elif op == Refinery.OP_TEMPER_B:
			var tbf: int = rf.temper_b_fuel_from_inputs(base_id, tier, grade, hoa, furn_eff, eff_rho)
			out["fuel_total"] = tbf
			out["fuel_burn_craft"] = tbf

	# Before/after diff for upgrades & named preview
	if not item_rec.is_empty() and (op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION or op == Refinery.OP_TEMPER_B):
		var before_d := {
			"tier": int(item_rec.get("tier", 0)),
			"grade": int(item_rec.get("grade", 0)),
			"attack": float(item_rec.get("attack", 0.0)),
			"defense": float(item_rec.get("defense", 0.0)),
			"value": int(s.items.value_of(item_rec)),
			"bound": bool(item_rec.get("bound", false)),
		}
		var sim_it: Dictionary = item_rec.duplicate(true)
		if op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION:
			sim_it["tier"] = mini(max_tier, int(sim_it.get("tier", 0)) + 1)
		else:
			sim_it["grade"] = mini(maxi(0, Array(gd.artifacts_file().get("grades", [])).size() - 1), int(sim_it.get("grade", 0)) + 1)
		sim_it["bound"] = true
		s.items.recompute_artifact_stats(sim_it)
		out["diff"] = {
			"before": before_d,
			"after": {
				"tier": int(sim_it.get("tier", 0)),
				"grade": int(sim_it.get("grade", 0)),
				"attack": float(sim_it.get("attack", 0.0)),
				"defense": float(sim_it.get("defense", 0.0)),
				"value": int(s.items.value_of(sim_it)),
				"bound": true,
			},
		}

	# XP preview
	var xp_base_arr: Array = Array(rcfg.get("xp_base", [40, 80, 140, 220, 320]))
	var op_mult: float = float(Dictionary(rcfg.get("op_xp_mult", {})).get(op, 1.0))
	var xp_succ: float = float(xp_base_arr[clampi(tier, 0, maxi(0, xp_base_arr.size() - 1))]) * op_mult
	out["xp_success"] = xp_succ
	out["xp_fail"] = xp_succ * float(rcfg.get("fail_xp_fraction", 0.5))

	out["ok"] = bool(ck.ok) and not ev_wait
	out["code"] = str(ck.get("code", ""))
	out["reason"] = str(ck.get("reason", ""))
	out["refusal_key"] = "" if bool(out["ok"]) else ("err.refining." + (str(ck.get("code", "")) if str(ck.get("code", "")) != "" else "invalid"))
	return out.duplicate(true)


## Pure-peek two-stage minimal-overshoot knapsack auto-fill helper for RefiningWindow
## (design/ux/refining-window.md Section 9, ADR-0006, ADR-0002).
## Never mutates WorldDB, Character, or RNG; returns a deep copy ([method Dictionary.duplicate](true)).
static func refining_autofill(s: Object, cfg: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.refinery == null:
		return {"ok": false, "mats": [], "units": [], "v_struct": 0, "v_cat": 0, "v_req": 0, "overshoot": 0, "max_rarity": 0, "missing": "session unavailable", "catalyst_added": false}
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var rf: Refinery = s.refinery
	var rcfg: Dictionary = rf.config()
	var max_tier: int = Array(rcfg.get("difficulty", [40, 60, 75, 85, 90])).size() - 1

	var op: String = str(cfg.get("op", Refinery.OP_CUSTOM)).strip_edges().to_lower()
	if op == "temper_reroll":
		op = Refinery.OP_TEMPER_A
	elif op == "temper_elevate" or op == "elevate_grade":
		op = Refinery.OP_TEMPER_B
	elif op == "commission_tier_raise":
		op = Refinery.OP_COMMISSION

	var tier: int = clampi(int(cfg.get("tier", c.realm_index)), 0, max_tier)
	var grade: int = int(cfg.get("grade", 0))
	var req_elem: String = str(cfg.get("required_element", ""))
	var named_id: String = str(cfg.get("named_id", ""))
	var item_id: String = str(cfg.get("item_id", ""))
	if op == Refinery.OP_NAMED and named_id != "":
		var nt: Dictionary = gd.named_item(named_id)
		if not nt.is_empty():
			grade = int(nt.get("grade", grade))
			if req_elem == "":
				req_elem = str(nt.get("element", ""))
	elif item_id != "":
		var it: Dictionary = db.get_record("items", item_id)
		if not it.is_empty():
			grade = int(it.get("grade", grade))
			if op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION:
				tier = mini(max_tier, int(it.get("tier", 0)) + 1)
				if req_elem == "":
					req_elem = str(it.get("element", ""))
			else:
				tier = clampi(int(it.get("tier", 0)), 0, max_tier)

	var v_req: int = int(cfg["v_req"]) if cfg.has("v_req") and int(cfg["v_req"]) >= 0 else rf.required_v_struct(tier, op, grade)
	var min_r: int = int(cfg["min_rarity"]) if cfg.has("min_rarity") and int(cfg["min_rarity"]) >= 0 else int(Array(rcfg.get("min_rarity", [1, 2, 3, 4, 4]))[tier])

	var picked: Dictionary = rf.pick_materials(c, tier, v_req, min_r)
	if not bool(picked.ok):
		return {
			"ok": false,
			"mats": [],
			"units": [],
			"v_struct": 0,
			"v_cat": 0,
			"v_req": v_req,
			"overshoot": 0,
			"max_rarity": 0,
			"missing": str(picked.get("missing", "")),
			"catalyst_added": false,
		}

	var units: Array = Array(picked.units).duplicate(true)
	var v_cat: int = 0
	var catalyst_added: bool = false
	var missing_msg: String = ""
	var ok_final: bool = true
	if (op == Refinery.OP_NAMED or op == Refinery.OP_TIER_RAISE or op == Refinery.OP_COMMISSION) and req_elem != "":
		if not bool(rf.validate_element_catalyst(req_elem, units).ok):
			var cat_id: String = rf._pick_catalyst_stack(c, req_elem, units)
			if cat_id != "":
				units.append({"id": cat_id, "take": 1})
				catalyst_added = true
				var cat_it: Dictionary = db.get_record("items", cat_id)
				var cat_def: Dictionary = gd.material(str(cat_it.get("template", "")))
				if not cat_def.is_empty() and int(cat_def.get("rarity", 0)) < min_r:
					v_cat += maxi(1, int(cat_def.get("base_value", 1)))
			else:
				ok_final = false
				missing_msg = str(rf.validate_element_catalyst(req_elem, units).get("reason", "missing element catalyst"))

	var mats_out: Array = []
	for u in units:
		var ud: Dictionary = u as Dictionary
		mats_out.append({
			"item_id": str(ud.get("id", "")),
			"id": str(ud.get("id", "")),
			"qty": int(ud.get("take", 0)),
			"take": int(ud.get("take", 0)),
		})
	return {
		"ok": ok_final,
		"mats": mats_out,
		"units": units,
		"v_struct": int(picked.v_struct),
		"v_cat": v_cat,
		"v_req": int(picked.v_req),
		"overshoot": int(picked.overshoot),
		"max_rarity": int(picked.max_rarity),
		"missing": missing_msg,
		"catalyst_added": catalyst_added,
	}.duplicate(true)
