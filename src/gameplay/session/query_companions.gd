extends RefCounted
## Read-only Spirit Beasts & Spirit Insects (#19) projections (ADR-0006).
##
## Extracted read-only collaborator behind [GameQuery]. Holds zero `static var` mutable caches
## (ADR-0006, AC-GL-30) and zero back-references to [GameQuery] or [GameSession].

const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _InsectColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")


static func _beasts_cache_key(s: Object) -> Array:
	var c: Character = s.player
	var sk: String = str(s.gd.file("creatures_linh_thu").get("skill", "ngu_thu"))
	var sk_rec: Dictionary = Dictionary(c.skills.get(sk, {}))
	var b_sig: Array = []
	for raw_bid in c.beasts:
		var bid: String = str(raw_bid)
		var rec: Dictionary = s.db.peek_record("people", bid)
		if rec.is_empty():
			b_sig.append([bid, false])
		else:
			b_sig.append([
				bid,
				bool(rec.get("alive", false)),
				int(rec.get("realm_index", 0)),
				int(rec.get("stage", 0)),
				float(rec.get("tu_vi", 0.0)),
				int(rec.get("loyalty", 0)),
				bool(rec.get("is_natal", false)),
				float(rec.get("bond_years", 0.0)),
				int(rec.get("injured_seasons", 0)),
				bool(rec.get("injured_this_season", false)),
				bool(rec.get("hatched_this_season", false)),
				bool(rec.get("active_in_combat", true)),
				str(rec.get("nickname", "")),
				float(rec.get("age", 0.0)),
				float(rec.get("advance_insight_pp", 0.0)),
			])
	var c_sig: Array = []
	for raw_col in c.insect_colonies:
		if raw_col is Dictionary:
			var col: Dictionary = raw_col as Dictionary
			c_sig.append([
				str(col.get("id", "")),
				str(col.get("species_id", "")),
				int(col.get("tier", 0)),
				int(col.get("count", 1)),
				str(col.get("mode", "maintain")),
				int(col.get("deploy_count", 0)),
				int(col.get("breed_target", 0)),
				float(col.get("diet_credit", 0.0)),
				bool(col.get("stone_substitute", false)),
				bool(col.get("sovereign", false)),
				int(col.get("dormant_seasons", 0)),
				int(col.get("prepaid_feed_lt", 0)),
				bool(col.get("hatched_this_season", false)),
				bool(col.get("evolved_this_season", false)),
				bool(col.get("heirloom_locked", false)),
				float(col.get("evolve_insight_pp", 0.0)),
			])
	return [
		s.state_revision,
		s.season_index(),
		c.location_id,
		c.home_id,
		c.realm_index,
		c.stage,
		c.linh_thach,
		c.capabilities.size(),
		c.tree_nodes.size(),
		s.db.items_of(c.id).size(),
		s.season_time_used,
		s.has_pending_event(),
		s.has_pending_mercy(),
		s.playthrough_status,
		s.life_over,
		int(sk_rec.get("level", 0)),
		float(sk_rec.get("xp", 0.0)),
		b_sig,
		c_sig,
	]


## Pure-peek Beasts & Spirit Insects window snapshot (design/ux/beasts-window.md §8, ADR-0006, AC-BW-01/04/10).
## Memoized ephemerally in [member GameSession._read_cache] keyed by [member GameSession.state_revision]
## and returned as a fresh deep copy ([method Dictionary.duplicate](true)). Pre-computes all 7 structured
## `Breakdown.to_dict()` payloads once per refresh so hover frames perform 0 `StatSheet`/`Breakdown` rebuilds.
## When [param subject_id] is non-empty and refers to a dead or S11-compacted beast, resolves safely to
## `{dead: true, id, name, codex_key}` without null dereference (beasts-window.md Open Question 4).
static func beasts(s: Object, subject_id: String = "") -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		if subject_id != "":
			var empty_fb := {"dead": true, "id": subject_id, "name": subject_id, "codex_key": ""}
			return {"dead": true, "id": subject_id, "name": subject_id, "codex_key": "", "subject": empty_fb}
		return {}
	var key: Array = _beasts_cache_key(s)
	var cached_v: Variant = s._read_cache.get("beasts", null)
	var base_view: Dictionary
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		base_view = ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)
	else:
		base_view = _build_beasts_snapshot(s)
		s.cache_put("beasts", {"key": key, "data": base_view})
		base_view = base_view.duplicate(true)

	if subject_id != "":
		for raw_b in Array(base_view.get("beasts", [])):
			if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == subject_id:
				base_view["dead"] = false
				base_view["selected_beast_id"] = subject_id
				base_view["subject"] = (raw_b as Dictionary).duplicate(true)
				return base_view
		var fb: Dictionary = _dead_beast_fallback(s, subject_id)
		base_view["dead"] = true
		base_view["id"] = str(fb.id)
		base_view["name"] = str(fb.name)
		base_view["codex_key"] = str(fb.codex_key)
		base_view["selected_beast_id"] = subject_id
		base_view["subject"] = fb
	return base_view


## Pure-peek resolution for a single beast ID (living owned or dead/S11-compacted; beasts-window.md Open Question 4).
## Returns `{dead: false, ...}` for a living owned beast or `{dead: true, id, name, codex_key}` for a dead/compacted ID.
static func beast_subject(s: Object, beast_id: String) -> Dictionary:
	if beast_id == "":
		return {}
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {"dead": true, "id": beast_id, "name": beast_id, "codex_key": ""}
	var view: Dictionary = beasts(s, beast_id)
	var subj: Variant = view.get("subject", null)
	if subj is Dictionary and not (subj as Dictionary).is_empty():
		return (subj as Dictionary).duplicate(true)
	return _dead_beast_fallback(s, beast_id)


static func _dead_beast_fallback(s: Object, beast_id: String) -> Dictionary:
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var rec: Dictionary = db.peek_record("people", beast_id) if db != null else {}
	var bname: String = ""
	var codex_key: String = ""
	if not rec.is_empty():
		bname = str(rec.get("nickname", ""))
		if bname == "":
			bname = str(rec.get("name", ""))
		var cast_k: String = str(rec.get("cast_key", rec.get("key", "")))
		if cast_k != "":
			codex_key = cast_k
		else:
			var fid: String = BeastKeeper.beast_family_id(gd, rec)
			if fid != "":
				codex_key = "family:" + fid
	if (bname == "" or codex_key == "") and gd != null and gd.registry != null:
		if gd.registry.has_file("world_history"):
			for raw_wb in Array(gd.file("world_history").get("beasts", [])):
				if raw_wb is Dictionary:
					var wb: Dictionary = raw_wb as Dictionary
					var wk: String = str(wb.get("key", ""))
					if wk == beast_id or (codex_key != "" and wk == codex_key):
						if codex_key == "":
							codex_key = wk
						if bname == "":
							bname = str(wb.get("name_hv", wk))
						break
	if bname == "" and db != null:
		for raw_ev in db.all("events"):
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var refs: Variant = ev.get("refs", {})
			if refs is Dictionary and (str((refs as Dictionary).get("b", "")) == beast_id or str((refs as Dictionary).get("beast_id", "")) == beast_id):
				var ev_bname: String = str(ev.get("beast_name", ""))
				if ev_bname != "":
					bname = ev_bname
					break
	if codex_key == "" and s.codex != null and gd != null:
		if s.codex.is_seen(Codex.BOOK_BEASTS, beast_id):
			codex_key = beast_id
			if bname == "":
				for raw_ve in s.codex.visible_entries(Codex.BOOK_BEASTS):
					if raw_ve is Dictionary and str((raw_ve as Dictionary).get("id", "")) == beast_id:
						bname = str((raw_ve as Dictionary).get("title", beast_id))
						break
	if bname == "":
		bname = beast_id
	return {
		"dead": true,
		"id": beast_id,
		"name": bname,
		"codex_key": codex_key,
	}


static func _build_beasts_snapshot(s: Object) -> Dictionary:
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	var cfg_b: Dictionary = gd.file("creatures_linh_thu")
	var cfg_i: Dictionary = gd.file("creatures_linh_trung")
	var sh: StatSheet = s.sheet()
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var compiled: Dictionary = FighterCompiler.compile_companions(c, gd, db, sh)

	# 1. Capacity & mode flags
	var cap_b_bd: Breakdown = bk.capacity_breakdown(c, sh, s.tree)
	var cap_c_bd: Breakdown = ck.colony_slots_breakdown(c)
	var living_beasts: Array = bk.owned_peek(c)
	var beast_total: int = int(cap_b_bd.total)
	var colony_total: int = int(cap_c_bd.total)
	var has_sg: bool = BeastKeeper.has_spirit_garden(c, gd, sh, s.tree)
	var has_cap16: bool = c.has_capability(16)
	var has_cap17: bool = c.has_capability(17)
	var capacity_view := {
		"beast_used": living_beasts.size(),
		"beast_total": beast_total,
		"colony_used": c.insect_colonies.size(),
		"colony_total": colony_total,
		"over_beast_cap": living_beasts.size() > beast_total,
		"over_colony_cap": c.insect_colonies.size() > colony_total,
		"has_spirit_garden": has_sg,
		"has_cap16": has_cap16,
		"has_cap17": has_cap17,
	}

	# 2. Mastery & Vitality
	var skill_id: String = str(cfg_b.get("skill", "ngu_thu"))
	var sk_rec: Dictionary = Dictionary(c.skills.get(skill_id, {}))
	var mastery_view := {
		"skill_id": skill_id,
		"level": c.skill_level(skill_id),
		"xp": float(sk_rec.get("xp", 0.0)),
		"xp_req": float(cfg_b.get("xp_per_level", 100.0)),
		"max_level": int(cfg_b.get("max_level", 9)),
	}
	var vit_pct: float = sh.total("companion_health_pct")
	var v_mit: float = BeastKeeper.vitality_mitigation(vit_pct)
	var vitality_view := {
		"pct": vit_pct,
		"v_mit": v_mit,
	}
	var vit_bd := Breakdown.new("Companion Vitality / Endurance")
	vit_bd.base("companion_health_pct", vit_pct)
	vit_bd.mul("Endurance mitigation (V_mit)", v_mit)

	# 3. Cave Abode Beast Pen (`home` | `away_active` | `fading` | `dormant` | `none`)
	var pen_view: Dictionary = _beasts_pen_view(gd, db, c)

	# 4. Mount Travel Bonus (Active + Fallback)
	var mount_view: Dictionary = beasts_mount_view(gd, db, c)
	var mount_bd: Breakdown = BeastKeeper.mount_bonus_breakdown(c, gd, db)

	# 5. Swarm Budget & Reverse-Priority Overload Trim
	var budget_bd: Breakdown = ck.swarm_budget_breakdown(c, sh)
	var swarm_metrics: Dictionary = Dictionary(compiled.get("swarm_metrics", {}))
	var trim: Dictionary = Dictionary(swarm_metrics.get("trim", {}))
	if trim.is_empty():
		trim = ck.evaluate_overload_trim(c, sh, {"active_beasts_override": Array(compiled.get("active_beasts", []))})
	var trims_out: Array = []
	for raw_tr in Array(trim.get("trims", [])):
		if not (raw_tr is Dictionary):
			continue
		var tr: Dictionary = raw_tr as Dictionary
		var tr_sid: String = str(tr.get("species_id", ""))
		var tr_sdef: Dictionary = ck.species_def(tr_sid)
		trims_out.append({
			"colony_id": str(tr.get("id", "")),
			"species_id": tr_sid,
			"name": str(tr_sdef.get("name_vi", tr_sdef.get("name", tr_sid))),
			"n_deploy": int(tr.get("before", 0)),
			"n_eff": int(tr.get("after", 0)),
			"zeroed_stump": bool(tr.get("zeroed_stump", false)),
			"load_before": int(tr.get("load_before", 0)),
			"load_after": int(tr.get("load_after", 0)),
		})
	var swarm_budget_view := {
		"budget": int(trim.get("budget", maxi(1, int(budget_bd.total)))),
		"total_load": int(trim.get("raw_total_load", 0)),
		"raw_total_load": int(trim.get("raw_total_load", 0)),
		"post_trim_load": int(trim.get("total_load", 0)),
		"overloaded": bool(trim.get("overloaded", false)),
		"trims": trims_out,
	}

	# Index compiled companion previews by comp_id (`beast:<id>`, `colony:<id>`)
	var comp_by_id: Dictionary = {}
	for raw_comp in Array(compiled.get("companions", [])):
		if raw_comp is Dictionary:
			var cd: Dictionary = raw_comp as Dictionary
			comp_by_id[str(cd.get("comp_id", ""))] = cd
	var compiled_beast_ids: Array = Array(compiled.get("active_beast_ids", []))
	var metrics_by_col_id: Dictionary = Dictionary(swarm_metrics.get("by_id", {}))
	var z_all: float = float(swarm_metrics.get("z_all", 0.0))

	# 6. Pre-compute symmetric Pack Resonance pairs between living active loyal beasts and colonies
	var beast_res_map: Dictionary = {} # beast_id -> Array[colony_id]
	var col_res_map: Dictionary = {}   # colony_id -> Array[beast_id]
	for raw_b in living_beasts:
		var brec: Dictionary = raw_b as Dictionary
		var bid: String = str(brec.get("id", ""))
		beast_res_map[bid] = []
		if not bool(brec.get("active_in_combat", true)):
			continue
		if int(brec.get("loyalty", 0)) < BeastKeeper.loyalty_min_for(gd, c.realm_index, brec):
			continue
		var bel: String = BeastKeeper.beast_primary_element(gd, brec)
		var br: int = int(brec.get("realm_index", 0))
		for raw_col in c.insect_colonies:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			var cid: String = str(col.get("id", ""))
			var sp_el: String = str(ck.species_def(str(col.get("species_id", ""))).get("element", ""))
			if br >= maxi(0, int(col.get("tier", 0)) - 1) and _InsectColonyKeeper.elements_resonate(gd, bel, sp_el):
				(beast_res_map[bid] as Array).append(cid)
				if not col_res_map.has(cid):
					col_res_map[cid] = []
				(col_res_map[cid] as Array).append(bid)

	# 7. Build Spirit Beasts Roster & per-beast Breakdowns
	var max_realm: int = maxi(0, gd.realms().size() - 1)
	var max_stage: int = int(cfg_b.get("max_stage", 3))
	var stage_req: float = maxf(1.0, float(cfg_b.get("stage_req", 100.0)))
	var tend_healthy_min: int = int(cfg_b.get("loyalty", {}).get("tend_healthy_min", 70))
	var cross_beast_count: int = bk.count_cross_realm_beasts(c)
	var ce: Dictionary = gd.file("combat_engine")
	var u_table: Array = Array(ce.get("U", [6.31, 15.85, 39.81, 100.0, 1758.33]))
	var u_owner: float = maxf(1e-9, float(u_table[clampi(c.realm_index, 0, maxi(0, u_table.size() - 1))]))
	var stage_o: float = maxf(1e-9, Ladder.stage_mult(gd, c.stage))
	var cap17_params: Dictionary = gd.capability(17).get("params", {}) if has_cap17 else {}
	var inj_mult_cfg: float = float(cfg_b.get("injured_power_mult", 0.70))

	var beasts_out: Array = []
	var dead_history: Array = []
	var seen_dead: Dictionary = {}
	for raw_id in c.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = db.peek_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)):
			if not seen_dead.has(bid):
				seen_dead[bid] = true
				dead_history.append(_dead_beast_fallback(s, bid))
			continue
		var r_b: int = clampi(int(rec.get("realm_index", 0)), 0, max_realm)
		var st_b: int = clampi(int(rec.get("stage", 0)), 0, max_stage)
		var key_v: String = str(rec.get("key", rec.get("cast_key", "")))
		var is_authored: bool = bool(rec.get("is_authored", false)) or key_v != ""
		var fid: String = BeastKeeper.beast_family_id(gd, rec)
		var fdef: Dictionary = cfg_b.get("beast_families", {}).get(fid, {})
		var elem: String = BeastKeeper.beast_primary_element(gd, rec)
		var dtype: String = BeastKeeper.beast_combat_dtype(gd, rec)
		var btags: Array = BeastKeeper.beast_tags(rec)
		var bname: String = str(rec.get("name", bid))
		var nick: String = str(rec.get("nickname", ""))
		var disp_name: String = nick if nick != "" else bname
		var codex_k: String = key_v if key_v != "" else (("family:" + fid) if fid != "" else "")
		var age_v: float = float(rec.get("age", 0.0))
		var life_v: float = BeastKeeper.beast_lifespan_for(gd, r_b)
		var loy_v: int = int(rec.get("loyalty", 0))
		var loy_min: int = BeastKeeper.loyalty_min_for(gd, c.realm_index, rec)
		var loy_fl: int = bk.loyalty_floor(c, rec)
		var is_natal: bool = bool(rec.get("is_natal", false))
		var bond_y: float = float(rec.get("bond_years", 0.0))
		var natal_pct: float = BeastKeeper.natal_bond_pct(gd, rec)
		var inj_s: int = int(rec.get("injured_seasons", 0))
		var inj_this: bool = bool(rec.get("injured_this_season", false))
		var hatch_this: bool = bool(rec.get("hatched_this_season", false))
		var active_v: bool = bool(rec.get("active_in_combat", true))
		var is_cross: bool = r_b > c.realm_index
		var cross_capped: bool = is_cross and active_v and loy_v >= loy_min and not compiled_beast_ids.has(bid)
		var feed_bill: int = bk.beast_feed_season(c, rec)
		var t_cost: int = bk.tend_cost(c, rec)
		var tv_gain: float = bk.beast_growth_season(c, sh, rec)

		# Advancement readiness & exact blocked reason
		var adv_blocked: String = ""
		var target_r: int = r_b + 1
		if r_b >= max_realm:
			adv_blocked = "max_realm"
		elif inj_s > 0:
			adv_blocked = "beast_injured"
		elif st_b < max_stage:
			adv_blocked = "stage_not_peak"
		elif target_r > bk.max_allowed_realm_for(c, bid, rec):
			adv_blocked = "realm_cap"
		elif target_r > c.realm_index and cross_beast_count >= 1:
			adv_blocked = "cross_realm_beast_cap_reached"
		var adv_ready: bool = adv_blocked == ""
		var adv_fuel: int = bk.advance_fuel(c, target_r) if target_r <= max_realm else 0

		# Per-beast combat preview + structured combat Breakdown
		var comp_entry: Dictionary = Dictionary(comp_by_id.get("beast:" + bid, {}))
		var u_ratio: float = float(u_table[clampi(r_b, 0, maxi(0, u_table.size() - 1))]) / u_owner
		var inj_mult: float = inj_mult_cfg if inj_s > 0 else 1.0
		var hook_scale: float = (sqrt(u_ratio) if is_cross else u_ratio) * inj_mult
		var b_combat_bd: Breakdown = _beast_combat_breakdown(
			gd, cfg_b, c, rec, u_ratio, stage_o, has_cap17, cap17_params, inj_mult, hook_scale
		)
		var b_feed_bd: Breakdown = bk.feed_cost_breakdown(c, rec)
		var b_growth_bd: Breakdown = _beast_growth_breakdown(cfg_b, gd, db, c, sh, rec, tv_gain)
		var b_life_bd := Breakdown.new("Beast lifespan (years)")
		b_life_bd.base("Realm %d beast_lifespan" % r_b, life_v)
		var b_adv_bd: Breakdown = bk.advance_chance(c, sh, bid) if target_r <= max_realm else Breakdown.new("Beast advancement chance").base("Max realm", 0.0)

		var hooks_map: Dictionary = fdef.get("hooks", {})
		var hooks_list: Array = Array(hooks_map.get(elem, hooks_map.get("default", [])))

		beasts_out.append({
			"id": bid,
			"key": key_v,
			"codex_key": codex_k,
			"dead": false,
			"is_authored": is_authored,
			"name": bname,
			"nickname": nick,
			"display_name": disp_name,
			"family_id": fid,
			"family_name": str(fdef.get("name_vi", fdef.get("name", fid))),
			"species": str(rec.get("species", fdef.get("name_vi", fdef.get("name", fid)))),
			"element": elem,
			"dtype": dtype,
			"tags": btags,
			"realm_index": r_b,
			"realm_name": str(gd.realm(r_b).get("name", "")),
			"stage": st_b,
			"stage_label": gd.realm_label(r_b, st_b),
			"tu_vi": float(rec.get("tu_vi", 0.0)),
			"tu_vi_req": stage_req,
			"tu_vi_gain": tv_gain,
			"age": age_v,
			"beast_lifespan": life_v,
			"lifespan_warn": life_v > 0.0 and (life_v - age_v) <= 0.10 * life_v,
			"loyalty": loy_v,
			"loyalty_min": loy_min,
			"loyalty_floor": loy_fl,
			"disobedient": loy_v < loy_min,
			"is_natal": is_natal,
			"bond_years": bond_y,
			"natal_bond_pct": natal_pct,
			"injured_seasons": inj_s,
			"injured_this_season": inj_this,
			"hatched_this_season": hatch_this,
			"active_in_combat": active_v,
			"is_cross_realm": is_cross,
			"cross_realm_active_capped": cross_capped,
			"pack_resonance_with": Array(beast_res_map.get(bid, [])).duplicate(),
			"feed_bill": feed_bill,
			"tend_cost": t_cost,
			"tend_enabled": inj_s > 0 or loy_v < tend_healthy_min,
			"advance_ready": adv_ready,
			"advance_blocked_reason": adv_blocked,
			"advance_insight_pp": float(rec.get("advance_insight_pp", 0.0)),
			"advance_fuel": adv_fuel,
			"combat_preview": {
				"compiled": not comp_entry.is_empty(),
				"c_comp": float(comp_entry.get("c", b_combat_bd.total)),
				"cd": float(comp_entry.get("cd", float(ce.get("K", {}).get("basic_cooldown", 1.0)) / maxf(0.01, 1.0 + natal_pct / 100.0))),
				"dtype": dtype,
				"hook_scale": hook_scale,
			},
			"innate_hook": {
				"family_id": fid,
				"element": elem,
				"hooks_count": hooks_list.size(),
				"hook_scale": hook_scale,
			},
			"portrait_path": _QCommon.beast_portrait_path(rec, icon_cache),
			"breakdowns": {
				"combat": b_combat_bd.to_dict(),
				"feed": b_feed_bd.to_dict(),
				"growth": b_growth_bd.to_dict(),
				"lifespan": b_life_bd.to_dict(),
				"advance_odds": b_adv_bd.to_dict(),
			},
		})

	if s._last_death_natal_beast_id != "" and not seen_dead.has(s._last_death_natal_beast_id):
		var ld_rec: Dictionary = db.peek_record("people", s._last_death_natal_beast_id)
		if ld_rec.is_empty() or not bool(ld_rec.get("alive", false)):
			seen_dead[s._last_death_natal_beast_id] = true
			dead_history.append(_dead_beast_fallback(s, s._last_death_natal_beast_id))

	# 8. Build Spirit Insect Colonies Roster (exact player priority order) & per-colony Breakdowns
	var nref_arr: Array = Array(cfg_i.get("n_ref", [50, 120, 300, 750, 1800]))
	var min_dep_arr: Array = Array(cfg_i.get("n_deploy_min", [5, 12, 30, 75, 180]))
	var evo_min_arr: Array = Array(cfg_i.get("evolve_min_count", [100, 250, 600, 1500]))
	var v_evo_arr: Array = Array(cfg_i.get("v_evolve", [0, 100, 320, 1100, 3800]))
	var credit_cap_mult: float = float(cfg_i.get("diet_credit_cap_mult", 2.0))
	var dormant_grace: int = int(cfg_i.get("dormant_grace_seasons", 8))
	var g_breed_val: float = ck.g_breed(c, sh)
	var n_eff_by_id: Dictionary = Dictionary(trim.get("n_eff_by_id", {}))
	var load_by_id: Dictionary = Dictionary(trim.get("load_by_id", {}))
	var eff_ul_by_id: Dictionary = Dictionary(trim.get("eff_unit_load_by_id", {}))
	var pr_by_id: Dictionary = Dictionary(trim.get("pack_resonance_by_id", {}))

	var colonies_out: Array = []
	for idx in c.insect_colonies.size():
		var raw_col: Variant = c.insect_colonies[idx]
		if not (raw_col is Dictionary):
			continue
		var col: Dictionary = raw_col as Dictionary
		var cid: String = str(col.get("id", ""))
		var sid: String = str(col.get("species_id", ""))
		var sdef: Dictionary = ck.species_def(sid)
		var tier: int = clampi(int(col.get("tier", 0)), 0, max_realm)
		var cnt: int = maxi(1, int(col.get("count", 1)))
		var mode: String = str(col.get("mode", "maintain"))
		var dep: int = clampi(int(col.get("deploy_count", 0)), 0, cnt)
		var n_eff: int = int(n_eff_by_id.get(cid, 0 if mode == "dormant" else dep))
		var ld: int = int(load_by_id.get(cid, 0))
		var pr: bool = bool(pr_by_id.get(cid, not Array(col_res_map.get(cid, [])).is_empty()))
		var eul: float = float(eff_ul_by_id.get(cid, ck.eff_unit_load(c, col, pr)))
		var n_ref: int = int(nref_arr[clampi(tier, 0, maxi(0, nref_arr.size() - 1))])
		var n_dep_min: int = int(min_dep_arr[clampi(tier, 0, maxi(0, min_dep_arr.size() - 1))])
		var h_locked: bool = bool(col.get("heirloom_locked", false)) or tier > c.realm_index + 1
		var h_req_realm: int = maxi(0, tier - 1) if h_locked else 0
		var h_req_name: String = str(gd.realm(h_req_realm).get("name", "")) if h_locked else ""
		var f_bill: int = ck.swarm_feed_season(c, col)
		var m_feed: int = ck.maintain_feed(c, col)
		var v_diet: int = ck.v_diet_season(c, col)
		var hatch_this: bool = bool(col.get("hatched_this_season", false))
		var evo_this: bool = bool(col.get("evolved_this_season", false))
		var prepaid: int = maxi(0, int(col.get("prepaid_feed_lt", 0)))

		var plan: Dictionary = ck.plan_auto_feed(c, col) if mode == "breed" else {}
		var rare_skipped: int = Array(plan.get("skipped_rare_aged", [])).size()
		var cov_state: String = "covered"
		if hatch_this or evo_this:
			cov_state = "waived"
		elif mode == "dormant":
			cov_state = "dormant"
		elif mode == "maintain":
			var m_due: int = maxi(0, m_feed - prepaid)
			cov_state = "covered" if c.linh_thach >= m_due else "shortfall"
		else:
			if bool(plan.get("can_pay", false)):
				cov_state = "stone_substitute" if int(plan.get("sub_cost", 0)) > 0 else "covered"
			else:
				cov_state = "shortfall"

		var target_t: int = tier + 1
		var max_allowed_t: int = mini(max_realm, c.realm_index + 1)
		var ev_min_c: int = int(evo_min_arr[clampi(tier, 0, maxi(0, evo_min_arr.size() - 1))]) if tier < max_realm else 0
		var v_evo: int = int(v_evo_arr[clampi(target_t, 0, maxi(0, v_evo_arr.size() - 1))]) if target_t <= max_realm else 0
		var ev_fuel: int = ck.evolve_fuel(c, target_t) if target_t <= max_realm else 0
		var ev_blocked: String = ""
		if h_locked:
			ev_blocked = "heirloom_locked"
		elif mode == "dormant":
			ev_blocked = "colony_dormant"
		elif tier >= max_allowed_t:
			ev_blocked = "tier_cap"
		elif cnt < ev_min_c:
			ev_blocked = "count_too_low"
		var ev_ready: bool = ev_blocked == ""

		var mrow: Dictionary = Dictionary(metrics_by_col_id.get(cid, {}))
		var comp_entry: Dictionary = Dictionary(comp_by_id.get("colony:" + cid, {}))
		var col_split: float = float(mrow.get("colony_split_mult", 1.0))
		var pay_split: float = float(mrow.get("payload_split_mult", 1.0))
		var pay_scale: float = float(mrow.get("payload_scale", 0.0))
		var pay_active: bool = bool(mrow.get("payload_active", n_eff >= n_dep_min and n_eff > 0))
		var z_i: float = float(mrow.get("z_i", 0.0))
		var share_pct: float = (z_i / z_all * 100.0) if z_all > 1e-9 else 0.0
		var c_combat_bd: Breakdown = _colony_combat_breakdown(cfg_i, c, col, mrow, has_cap17, cap17_params, pr)
		var c_feed_bd: Breakdown = ck.swarm_feed_breakdown(c, col)
		var c_diet_bd: Breakdown = ck.v_diet_breakdown(c, col)
		var c_load_bd: Breakdown = ck.colony_load_breakdown(c, col, dep, Array(compiled.get("active_beasts", [])))
		var c_evo_bd: Breakdown = ck.evolve_chance(c, sh, cid) if target_t <= max_realm else Breakdown.new("Devouring Evolution chance").base("Max tier", 0.0)

		var eff_sum: Array = []
		for raw_h in Array(sdef.get("hooks", [])):
			if raw_h is Dictionary:
				eff_sum.append(str((raw_h as Dictionary).get("slot", "a")))

		colonies_out.append({
			"id": cid,
			"species_id": sid,
			"codex_key": "insect:" + sid,
			"priority_index": idx,
			"name": str(sdef.get("name_vi", sdef.get("name", sid))),
			"name_en": str(sdef.get("name", sid)),
			"element": str(sdef.get("element", "")),
			"dtype": str(sdef.get("dtype", "phys")),
			"tier": tier,
			"tier_realm_name": str(gd.realm(tier).get("name", "")),
			"count": cnt,
			"mode": mode,
			"deploy_count": dep,
			"n_eff": n_eff,
			"load": ld,
			"eff_unit_load": eul,
			"n_ref": n_ref,
			"n_deploy_min": n_dep_min,
			"payload_active": pay_active,
			"colony_split_mult": col_split,
			"payload_split_mult": pay_split,
			"payload_scale": pay_scale,
			"swarm_share_pct": share_pct,
			"combat_preview": {
				"compiled": not comp_entry.is_empty(),
				"c_comp": float(comp_entry.get("c", c_combat_bd.total)),
				"cd": float(comp_entry.get("cd", float(mrow.get("cd_swarm_base", float(ce.get("K", {}).get("basic_cooldown", 1.0)))))),
				"dtype": str(sdef.get("dtype", "phys")),
				"payload_scale": pay_scale,
				"payload_active": pay_active,
			},
			"effects_summary": eff_sum,
			"breed_target": int(col.get("breed_target", 0)),
			"diet_credit": float(col.get("diet_credit", 0.0)),
			"diet_credit_cap": credit_cap_mult * float(v_diet),
			"stone_substitute": bool(col.get("stone_substitute", false)),
			"sovereign": bool(col.get("sovereign", false)),
			"pack_resonance": pr,
			"pack_resonance_with": Array(col_res_map.get(cid, [])).duplicate(),
			"evolve_insight_pp": float(col.get("evolve_insight_pp", 0.0)),
			"dormant_seasons": int(col.get("dormant_seasons", 0)),
			"dormant_grace_seasons": dormant_grace,
			"dormant_protected_by_pen": bool(pen_view.has_active_pen),
			"prepaid_feed_lt": prepaid,
			"hatched_this_season": hatch_this,
			"evolved_this_season": evo_this,
			"heirloom_locked": h_locked,
			"heirloom_req_realm": h_req_realm,
			"heirloom_req_realm_name": h_req_name,
			"feed_bill": f_bill,
			"maintain_feed": m_feed,
			"v_diet_season": v_diet,
			"g_breed": g_breed_val,
			"coverage_state": cov_state,
			"rare_aged_skipped_count": rare_skipped,
			"evolve_ready": ev_ready,
			"evolve_blocked_reason": ev_blocked,
			"evolve_min_count": ev_min_c,
			"v_evolve": v_evo,
			"evolve_fuel": ev_fuel,
			"icon_path": str(sdef.get("icon_path", "")),
			"breakdowns": {
				"combat": c_combat_bd.to_dict(),
				"feed": c_feed_bd.to_dict(),
				"diet": c_diet_bd.to_dict(),
				"load": c_load_bd.to_dict(),
				"evolve_odds": c_evo_bd.to_dict(),
			},
		})

	# 9. Step 13b payment order (`Natal → other beasts → colonies`) + top-level 7 Breakdowns (AC-BW-10)
	var payment_order: Array = []
	var total_feed_lt: int = 0
	var feed_bd := Breakdown.new("Seasonal companion feed (Step 13b)")
	feed_bd.base("Base", 0.0)
	var feed_cut_val: float = bk.feed_cut(c)
	var order_i: int = 0
	for pass_natal in [true, false]:
		for raw_bo in beasts_out:
			var bo: Dictionary = raw_bo as Dictionary
			if bool(bo.is_natal) != pass_natal:
				continue
			var waived: bool = bool(bo.hatched_this_season)
			var bill: int = 0 if waived else int(bo.feed_bill)
			total_feed_lt += bill
			var lbl: String = "%s (%s)" % [str(bo.display_name), "Natal" if pass_natal else "Beast"]
			if waived:
				feed_bd.add("%s [waived]" % lbl, 0.0)
			else:
				feed_bd.add(lbl, float(bill))
			payment_order.append({
				"order_index": order_i,
				"kind": "beast",
				"id": str(bo.id),
				"name": str(bo.display_name),
				"is_natal": pass_natal,
				"mode": "active" if bool(bo.active_in_combat) else "benched",
				"waived": waived,
				"feed_lt": bill,
				"v_diet_season": 0,
			})
			order_i += 1
	for raw_co in colonies_out:
		var co: Dictionary = raw_co as Dictionary
		var waived: bool = bool(co.hatched_this_season) or bool(co.evolved_this_season)
		var mode_c: String = str(co.mode)
		var bill: int = 0
		var v_diet_c: int = 0
		if not waived and mode_c != "dormant":
			var raw_bill: int = int(co.feed_bill) if mode_c == "breed" else int(co.maintain_feed)
			bill = maxi(0, raw_bill - int(co.prepaid_feed_lt))
			if mode_c == "breed":
				v_diet_c = int(co.v_diet_season)
		total_feed_lt += bill
		var lbl_c: String = "%s (%s)" % [str(co.name), mode_c]
		if waived:
			feed_bd.add("%s [waived]" % lbl_c, 0.0)
		elif mode_c == "dormant":
			feed_bd.add("%s [dormant]" % lbl_c, 0.0)
		else:
			feed_bd.add(lbl_c, float(bill))
		payment_order.append({
			"order_index": order_i,
			"kind": "colony",
			"id": str(co.id),
			"name": str(co.name),
			"is_natal": false,
			"mode": mode_c,
			"waived": waived,
			"feed_lt": bill,
			"v_diet_season": v_diet_c,
		})
		order_i += 1
	if feed_cut_val > 0.0:
		feed_bd.add("Asymptotic feed_cut applied (-%.1f%%)" % (feed_cut_val * 100.0), 0.0)

	# Combat summary Breakdown (F3 / F5)
	var combat_bd := Breakdown.new("Companion combat contribution (c_comp)")
	combat_bd.base("Active companions", 0.0)
	for raw_comp in Array(compiled.get("companions", [])):
		if raw_comp is Dictionary:
			var cd: Dictionary = raw_comp as Dictionary
			combat_bd.add("%s (%s)" % [str(cd.get("comp_name", cd.get("comp_id", ""))), str(cd.get("comp_kind", ""))], float(cd.get("c", 0.0)))

	# Swarm Load summary Breakdown
	var swarm_load_bd := Breakdown.new("Swarm control load")
	swarm_load_bd.base("Total deployed load", 0.0)
	for raw_co in colonies_out:
		var co: Dictionary = raw_co as Dictionary
		if int(co.load) > 0:
			swarm_load_bd.add("%s (x%d)" % [str(co.name), int(co.deploy_count)], float(co.load))

	# F2 Odds summary Breakdown (wild taming odds; per-beast advance_odds and per-colony evolve_odds live on rows)
	var f2_bd: Breakdown = bk.tame_chance(c, sh)

	var fshare: float = InteractionRules.focus_yield_share(s.season_time_used)
	var guard_view := {
		"look_only": s.has_pending_event() or s.has_pending_mercy() or s.life_over or s.playthrough_status != KarmicRules.STATUS_ACTIVE or not c.alive,
		"event_waiting": s.has_pending_event() or s.has_pending_mercy(),
		"focus_yield_share": fshare,
		"focus_low": fshare + 1e-6 < 0.50,
		"playthrough_status": str(s.playthrough_status),
		"life_over": bool(s.life_over or not c.alive),
	}

	return {
		"capacity": capacity_view,
		"swarm_budget": swarm_budget_view,
		"mastery": mastery_view,
		"vitality": vitality_view,
		"pen": pen_view,
		"mount": mount_view,
		"guard": guard_view,
		"beasts": beasts_out,
		"colonies": colonies_out,
		"payment_order": payment_order,
		"total_seasonal_feed_lt": total_feed_lt,
		"feed_cut_pct": feed_cut_val * 100.0,
		"overload_notes": Array(compiled.get("overload_notes", [])).duplicate(true),
		"dead_history": dead_history,
		"breakdowns": {
			"capacity": cap_b_bd.to_dict(),
			"colony_capacity": cap_c_bd.to_dict(),
			"swarm_budget": budget_bd.to_dict(),
			"swarm_load": swarm_load_bd.to_dict(),
			"f2_odds": f2_bd.to_dict(),
			"combat": combat_bd.to_dict(),
			"feed": feed_bd.to_dict(),
			"vitality": vit_bd.to_dict(),
			"mount": mount_bd.to_dict(),
		},
	}


static func _beasts_pen_view(gd: GameData, db: WorldDB, c: Character) -> Dictionary:
	var pen_here: int = BeastKeeper.pen_eff_here(gd, db, c)
	var has_active: bool = BeastKeeper.has_active_pen(gd, db, c)
	var level: int = 0
	var unpaid: int = 0
	var state: String = "none"
	if c.home_id != "":
		var home_p: Dictionary = db.get_record("places", c.home_id)
		var qi: Dictionary = home_p.get("qi", {})
		var hrec: Dictionary = CaveAbode.home_rec(qi, c.id)
		var mine: Variant = qi.get("layer1", {}).get(c.id, {})
		if mine is Dictionary:
			var entry: Variant = (mine as Dictionary).get(BeastKeeper.PEN_WORK_ID, {})
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				var ed: Dictionary = entry as Dictionary
				if not bool(ed.get("left", false)) and int(ed.get("level", 0)) > 0:
					level = int(ed.get("level", 0))
					unpaid = int(ed.get("unpaid", 0))
					var dormant_arr: Array = Array(hrec.get("dormant", []))
					if hrec.is_empty() or dormant_arr.has(BeastKeeper.PEN_KEY):
						state = "dormant"
					elif unpaid > 0 or (CaveAbode.is_abode(hrec) and int(hrec.get("unpaid", 0)) > 0 and CaveAbode.grade_of(hrec) > 1):
						state = "fading"
					elif c.location_id == c.home_id:
						state = "home"
					else:
						state = "away_active"
	return {
		"state": state,
		"level": level,
		"pen_eff_here": pen_here,
		"has_active_pen": has_active,
		"unpaid": unpaid,
	}


## Pure-peek mount speed summary for owned living Spirit Beasts with the `mount` tag.
static func beasts_mount_view(gd: GameData, db: WorldDB, c: Character) -> Dictionary:
	var cfg: Dictionary = gd.file("creatures_linh_thu")
	var table: Array = Array(cfg.get("mount_travel_speed_pct", [15, 25, 35, 45, 55]))
	var mounts: Array = []
	if not table.is_empty():
		for raw_id in c.beasts:
			var bid: String = str(raw_id)
			var rec: Dictionary = db.peek_record("people", bid)
			if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
				continue
			if not BeastKeeper.beast_tags(rec).has("mount"):
				continue
			if int(rec.get("injured_seasons", 0)) > 0:
				continue
			if int(rec.get("loyalty", 0)) < BeastKeeper.loyalty_min_for(gd, c.realm_index, rec):
				continue
			var r_b: int = clampi(int(rec.get("realm_index", 0)), 0, table.size() - 1)
			var disp: String = str(rec.get("nickname", ""))
			if disp == "":
				disp = str(rec.get("name", bid))
			mounts.append({
				"id": bid,
				"name": disp,
				"realm_index": r_b,
				"stage": int(rec.get("stage", 0)),
				"bonus_pct": int(roundf(float(table[r_b]))),
			})
	mounts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.bonus_pct) != int(b.bonus_pct):
			return int(a.bonus_pct) > int(b.bonus_pct)
		if int(a.realm_index) != int(b.realm_index):
			return int(a.realm_index) > int(b.realm_index)
		if int(a.stage) != int(b.stage):
			return int(a.stage) > int(b.stage)
		return str(a.id) < str(b.id))
	var active_m: Dictionary = mounts[0] if mounts.size() >= 1 else {}
	var fallback_m: Dictionary = mounts[1] if mounts.size() >= 2 else {}
	return {
		"active_id": str(active_m.get("id", "")),
		"active_name": str(active_m.get("name", "")),
		"bonus_pct": int(active_m.get("bonus_pct", 0)),
		"fallback_id": str(fallback_m.get("id", "")),
		"fallback_name": str(fallback_m.get("name", "")),
		"fallback_pct": int(fallback_m.get("bonus_pct", 0)),
	}


static func _beast_combat_breakdown(
	gd: GameData,
	cfg_b: Dictionary,
	c: Character,
	rec: Dictionary,
	u_ratio: float,
	stage_o: float,
	has_cap17: bool,
	cap17_params: Dictionary,
	inj_mult: float,
	hook_scale: float
) -> Breakdown:
	var base_share: float = float(cfg_b.get("beast_base_share", 0.35))
	var stage_b: float = Ladder.stage_mult(gd, int(rec.get("stage", 0)))
	var is_natal: bool = bool(rec.get("is_natal", false))
	var natal_pct: float = BeastKeeper.natal_bond_pct(gd, rec)
	var cap17_natal: float = float(cap17_params.get("natal_bonus_pct", 20.0)) if (has_cap17 and is_natal) else 0.0
	var loy: float = float(rec.get("loyalty", 0))
	var loy_mult: float = 0.85 + 0.15 * clampf((loy - 30.0) / 70.0, 0.0, 1.0)
	var b := Breakdown.new("Beast combat share (F3)")
	b.base("Base share", base_share)
	if has_cap17:
		b.mul("Beast Soul Union (#17)", float(cap17_params.get("share_mult", 2.0)))
	b.mul("Realm ratio (U_b / U_owner)", u_ratio)
	b.mul("Stage ratio", stage_b / stage_o)
	if natal_pct + cap17_natal > 0.0:
		b.add_pct("Natal bond + #17 bonus", natal_pct + cap17_natal)
	b.mul("Loyalty factor", loy_mult)
	if inj_mult < 1.0:
		b.mul("Injured (-30%)", inj_mult)
	b.add("Innate hook scale (%.2fx)" % hook_scale, 0.0)
	return b


static func _beast_growth_breakdown(
	cfg_b: Dictionary,
	gd: GameData,
	db: WorldDB,
	c: Character,
	sh: StatSheet,
	rec: Dictionary,
	final_gain: float
) -> Breakdown:
	var raw_base: Variant = cfg_b.get("beast_base_tu_vi", 10.0)
	var base_tv: float = 10.0
	if raw_base is Array and not (raw_base as Array).is_empty():
		var arr: Array = raw_base as Array
		base_tv = float(arr[clampi(int(rec.get("realm_index", 0)), 0, arr.size() - 1)])
	else:
		base_tv = float(raw_base)
	var lv: int = c.skill_level(str(cfg_b.get("skill", "ngu_thu")))
	var moc: float = maxf(0.0, c.linh_can.purity("moc"))
	var pen: int = BeastKeeper.pen_eff_here(gd, db, c)
	var vit: float = maxf(0.0, sh.total("companion_health_pct")) if sh != null else 0.0
	var pct_sum: float = 0.0
	pct_sum += float(lv) * float(cfg_b.get("growth_per_skill_level", 0.10)) * 100.0
	pct_sum += moc * float(cfg_b.get("growth_per_moc_purity", 0.003)) * 100.0
	pct_sum += float(pen) * float(cfg_b.get("growth_per_pen_level", 0.12)) * 100.0
	pct_sum += vit * float(cfg_b.get("growth_per_vitality_pct", 0.005)) * 100.0
	var b := Breakdown.new("Seasonal beast growth (tu vi)")
	b.base("Base tu vi / season", base_tv)
	if pct_sum > 0.0:
		b.add_pct("Skill + Wood + Pen + Vitality", pct_sum)
	if absf(final_gain - b.total) > 1e-6:
		b.add("Adjustment", final_gain - b.total)
	return b


static func _colony_combat_breakdown(
	cfg_i: Dictionary,
	_c: Character,
	col: Dictionary,
	mrow: Dictionary,
	has_cap17: bool,
	cap17_params: Dictionary,
	pack_res: bool
) -> Breakdown:
	var b := Breakdown.new("Swarm combat share (F5)")
	if mrow.is_empty():
		b.base("Not deployed", 0.0)
		return b
	b.base("Base swarm share", float(cfg_i.get("c_swarm_base", 0.45)))
	if has_cap17:
		b.mul("Beast Soul Union (#17)", float(cap17_params.get("share_mult", 2.0)))
	b.mul("Realm ratio (U_t / U_owner)", float(mrow.get("u_ratio", 1.0)))
	b.mul("Swarm size curve (S_N)", float(mrow.get("s_n", 1.0)))
	var col_split: float = float(mrow.get("colony_split_mult", 1.0))
	if col_split < 1.0 - 1e-6:
		b.mul("Share-weighted colony split", col_split)
	if bool(col.get("sovereign", false)):
		b.mul("Swarm Sovereign", float(cfg_i.get("sovereign_power_mult", 1.15)))
	var pay_scale: float = float(mrow.get("payload_scale", 0.0))
	var pay_note: String = "Payload scale %.2fx%s" % [pay_scale, " (Pack Res)" if pack_res else ""]
	b.add(pay_note, 0.0)
	return b


## Pure-peek material picker pool for Beast Advancement (`target_kind == "beast"`) or
## Devouring Evolution (`target_kind == "colony"`), memoized ephemerally in
## [member GameSession._read_cache] keyed by [member GameSession.state_revision] (beasts-window.md §8, AC-BW-04/08).
## Returns a deep copy (`duplicate(true)`), leaves `to_dict()` and `rng` byte-identical,
## computes exact `herb_credit`, `preview_success_count`/`preview_fail_count`, `p_sovereign`,
## and per-item `eligible` / `ineligible_reason`.
static func companion_materials(s: Object, target_kind: String, target_id: String) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var cache_slot: String = "companion_materials:%s:%s" % [target_kind, target_id]
	var key: Array = _beasts_cache_key(s)
	var cached_v: Variant = s._read_cache.get(cache_slot, null)
	if cached_v is Dictionary and (cached_v as Dictionary).get("key", null) == key:
		return ((cached_v as Dictionary)["data"] as Dictionary).duplicate(true)

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var bk: BeastKeeper = s.beasts if s.beasts != null else BeastKeeper.new(gd, db)
	var ck: _InsectColonyKeeper = s.colonies if s.colonies != null else _InsectColonyKeeper.new(gd, db)
	var sh: StatSheet = s.sheet()
	var items_f := ItemFactory.new(gd)
	var bt_herbs: Array = Market.breakthrough_main_herbs(gd)
	var max_realm: int = maxi(0, gd.realms().size() - 1)

	var target_value: int = 0
	var min_rarity: int = 0
	var needs_beast_catalyst: bool = false
	var fuel_lt: int = 0
	var odds_breakdown: Dictionary = {}
	var preview_success_count: int = 1
	var preview_fail_count: int = 1
	var p_sovereign: float = 0.0
	var already_sovereign: bool = false

	var allowed_els: Dictionary = {}
	var diet_mats: Array = []
	var diet_herb_els: Array = []

	if target_kind == "beast":
		var rec: Dictionary = db.peek_record("people", target_id)
		if rec.is_empty() or not bool(rec.get("is_beast", false)) or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id or not c.beasts.has(target_id):
			return {"ok": false, "reason": "not_owned", "target_kind": target_kind, "target_id": target_id, "items": []}
		var cfg_b: Dictionary = gd.file("creatures_linh_thu")
		var target_r: int = mini(max_realm, int(rec.get("realm_index", 0)) + 1)
		var v_core_arr: Array = Array(cfg_b.get("v_core", [0, 80, 240, 800, 2800]))
		var min_r_arr: Array = Array(cfg_b.get("min_rarity", [0, 2, 3, 4, 5]))
		target_value = int(v_core_arr[clampi(target_r, 0, maxi(0, v_core_arr.size() - 1))])
		min_rarity = int(min_r_arr[clampi(target_r, 0, maxi(0, min_r_arr.size() - 1))])
		needs_beast_catalyst = true
		fuel_lt = bk.advance_fuel(c, target_r)
		odds_breakdown = bk.advance_chance(c, sh, target_id).to_dict()
		allowed_els = BeastKeeper.allowed_advance_elements(gd, rec)
	elif target_kind == "colony":
		var col: Dictionary = ck.find_colony(c, target_id)
		if col.is_empty():
			return {"ok": false, "reason": "not_found", "target_kind": target_kind, "target_id": target_id, "items": []}
		var cfg_i: Dictionary = gd.file("creatures_linh_trung")
		var target_t: int = mini(max_realm, int(col.get("tier", 0)) + 1)
		var v_arr: Array = Array(cfg_i.get("v_evolve", [0, 100, 320, 1100, 3800]))
		var min_r_arr: Array = Array(cfg_i.get("min_rarity", [0, 2, 3, 4, 5]))
		target_value = int(v_arr[clampi(target_t, 0, maxi(0, v_arr.size() - 1))])
		min_rarity = int(min_r_arr[clampi(target_t, 0, maxi(0, min_r_arr.size() - 1))])
		needs_beast_catalyst = false
		fuel_lt = ck.evolve_fuel(c, target_t)
		odds_breakdown = ck.evolve_chance(c, sh, target_id).to_dict()
		var cur_count: int = maxi(1, int(col.get("count", 1)))
		var dev_ratio: float = float(cfg_i.get("devour_ratio", 0.80))
		var surv_floor: int = int(cfg_i.get("devour_survivor_floor", 10))
		preview_success_count = maxi(surv_floor, int(floor(float(cur_count) * (1.0 - dev_ratio) + 1e-9)))
		var fail_ratio: float = float(cfg_i.get("evolve_fail_cull_ratio", 0.40))
		preview_fail_count = maxi(1, int(floor(float(cur_count) * (1.0 - fail_ratio) + 1e-9)))
		already_sovereign = bool(col.get("sovereign", false))
		p_sovereign = 0.0 if already_sovereign else ck.sovereign_chance(c, sh, target_t)
		var sdef: Dictionary = ck.species_def(str(col.get("species_id", "")))
		var diet: Dictionary = sdef.get("diet", {})
		diet_mats = Array(diet.get("materials", []))
		diet_herb_els = Array(diet.get("herb_elements", []))
	else:
		return {"ok": false, "reason": "invalid_target_kind", "target_kind": target_kind, "target_id": target_id, "items": []}

	var items_out: Array = []
	for raw_it in db.items_of(c.id):
		var it: Dictionary = raw_it as Dictionary
		var kind: String = str(it.get("kind", ""))
		if kind != "material" and kind != "herb":
			continue
		var iid: String = str(it.get("id", ""))
		var tpl: String = str(it.get("template", ""))
		var item_r: int = ItemRarity.of(gd, it)
		var held_v: int = items_f.value_of(it)
		var qty: int = maxi(1, int(it.get("qty", 1)))
		var elem_s: String = ""
		var elems: Array = []
		var rk: String = ""
		var raw_rarity: int = 0
		var credit_v: int = 1
		var is_catalyst: bool = false
		var ineligible_reason: String = ""

		if kind == "material":
			var mdef: Dictionary = gd.material(tpl)
			elem_s = str(mdef.get("element", ""))
			if elem_s != "":
				elems = [elem_s]
			rk = str(mdef.get("resource_kind", ""))
			raw_rarity = int(mdef.get("rarity", 0))
			credit_v = maxi(1, int(mdef.get("base_value", it.get("value", 1))))
			is_catalyst = (rk == "beast")
			if bool(it.get("bound", false)):
				ineligible_reason = "bound_item"
			elif bool(it.get("reserved", false)):
				ineligible_reason = "reserved_item"
			elif tpl == BeastKeeper.FORBIDDEN_MATERIAL_ID:
				ineligible_reason = "forbidden_material"
			elif mdef.is_empty():
				ineligible_reason = "unknown_material"
			elif item_r < min_rarity:
				ineligible_reason = "low_rarity"
			elif target_kind == "beast":
				if not is_catalyst and (elem_s == "" or not allowed_els.has(elem_s)):
					ineligible_reason = "element_mismatch"
			else:
				if not diet_mats.has(tpl):
					ineligible_reason = "diet_mismatch"
		else:
			var hdef: Dictionary = gd.herb(tpl)
			elems = ItemFactory.herb_elements(hdef)
			elem_s = str(elems[0]) if not elems.is_empty() else ""
			raw_rarity = int(hdef.get("rarity", 0))
			credit_v = BeastKeeper.herb_credit(gd, it)
			if bool(it.get("bound", false)):
				ineligible_reason = "bound_item"
			elif bool(it.get("reserved", false)):
				ineligible_reason = "reserved_item"
			elif int(it.get("plot", -1)) >= 0:
				ineligible_reason = "planted_herb"
			elif bt_herbs.has(tpl):
				ineligible_reason = "breakthrough_herb"
			elif hdef.is_empty():
				ineligible_reason = "unknown_herb"
			elif item_r < min_rarity:
				ineligible_reason = "low_rarity"
			elif target_kind == "beast":
				var el_ok: bool = false
				for he in elems:
					if allowed_els.has(str(he)):
						el_ok = true
						break
				if not el_ok:
					ineligible_reason = "element_mismatch"
			else:
				var diet_ok: bool = false
				for he in elems:
					if diet_herb_els.has(str(he)):
						diet_ok = true
						break
				if not diet_ok:
					ineligible_reason = "diet_mismatch"

		var row := {
			"id": iid,
			"template": tpl,
			"name": str(it.get("name", tpl)),
			"kind": kind,
			"element": elem_s,
			"elements": elems.duplicate(),
			"resource_kind": rk,
			"rarity": raw_rarity,
			"item_rarity": item_r,
			"credit_value": credit_v,
			"herb_credit": credit_v if kind == "herb" else 0,
			"held_value": held_v,
			"qty": qty,
			"age": float(it.get("age", 0.0)),
			"is_beast_catalyst": is_catalyst,
			"eligible": ineligible_reason == "",
			"ineligible_reason": ineligible_reason,
		}
		items_out.append(row)

	items_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ea: bool = bool(a.eligible)
		var eb: bool = bool(b.eligible)
		if ea != eb:
			return ea
		if int(a.credit_value) != int(b.credit_value):
			return int(a.credit_value) > int(b.credit_value)
		return str(a.id) < str(b.id))

	var out := {
		"ok": true,
		"target_kind": target_kind,
		"target_id": target_id,
		"target_value": target_value,
		"min_rarity": min_rarity,
		"needs_beast_catalyst": needs_beast_catalyst,
		"fuel_lt": fuel_lt,
		"odds_breakdown": odds_breakdown,
		"items": items_out,
		"preview_success_count": preview_success_count,
		"preview_fail_count": preview_fail_count,
		"p_sovereign": p_sovereign,
		"already_sovereign": already_sovereign,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)
